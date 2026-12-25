--[[--
6.6: o cofre do Obsidian sincronizado por WebDAV (ex.: Koofr).

O Kindle guarda uma cópia do cofre numa pasta (a do "Cofre do Obsidian") e a
mantém igual à pasta do servidor, nos dois sentidos:

- o que mudou no servidor (no computador ou no celular) desce para o Kindle;
- o que mudou no Kindle (as notícias salvas pelo Repouso, notas do Tomedown)
  sobe para o servidor;
- mudou dos dois lados desde a última vez: as duas versões ficam (a do
  Kindle vira "nome (Kindle).md") — nada se perde;
- apagado no servidor e intocado no Kindle: sai do Kindle também; apagado no
  Kindle por fora do Repouso: volta do servidor (excluir pelo Repouso entra na fila e sai do servidor).

Só arquivos Markdown (.md) e as configurações das notas diárias
(.obsidian/daily-notes.json) e do TaskNotes (.obsidian/plugins/tasknotes/
data.json, 7.0.3); pastas ocultas (.trash, .git…) ficam de fora.
6.6.1: dá para sincronizar uma pasta do cofre ou uma nota só (`c.only`, o
nome da nota dentro de `c.folder`): as anotações feitas no Kindle (página
Notas do painel) sobem, e o que mudou no Obsidian desce.
O servidor vem do Armazenamento em nuvem do KOReader (usuário e senha ficam
lá, nunca nas configurações do Repouso). Roda no processo separado da
atualização, nunca no bloqueio.
]]
local lfs = require("libs/libkoreader-lfs")
local Safe = require("repouso_safe")
local T = require("repouso_i18n").T

local Vault = {
    MAX_FILES = 3000,          -- arquivos no cofre (acima disso para e avisa)
    MAX_DIRS = 400,            -- pastas percorridas no servidor
    MAX_FILE = 2 * 1024 * 1024, -- arquivos maiores ficam de fora
    TIMEOUT = { 8, 30 },
    CONFIG = ".obsidian/daily-notes.json",
    -- 7.0.3: a configuração do TaskNotes (pasta das tarefas, campos, status)
    CONFIGS = { [".obsidian/daily-notes.json"] = true, [".obsidian/plugins/tasknotes/data.json"] = true },
    BUDGET = 240,              -- segundos por vez (o resto fica para a próxima)
    SAVE_EVERY = 25,           -- grava o guardado a cada N arquivos baixados/enviados
}

local function dirOf(path) return path:match("^(.*)/[^/]*$") or "." end

local function trim(s) return (tostring(s or ""):gsub("^/+", ""):gsub("/+$", "")) end

local function urlDecode(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function encodePath(p)
    return (tostring(p or ""):gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end))
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
local function xmlUnescape(s)
    return (s:gsub("&(#?)(%w+);", function(num, name)
        if num == "#" then
            local n = tonumber(name) or tonumber(name:match("^x(%x+)$") or "", 16)
            return (n and n < 128) and string.char(n) or nil
        end
        return ENTITIES[name]
    end))
end

--- URL de um caminho relativo dentro da pasta do cofre no servidor.
function Vault.url(address, folder, rel, is_dir)
    local base = tostring(address or ""):gsub("/+$", "")
    local parts = {}
    for _, p in ipairs({ trim(folder), trim(rel) }) do
        if p ~= "" then parts[#parts + 1] = encodePath(p) end
    end
    local u = base .. "/" .. table.concat(parts, "/")
    if is_dir and not u:match("/$") then u = u .. "/" end
    return u
end

--- Entra na cópia? (.md fora de pastas ocultas, ou a configuração das notas diárias)
function Vault.wanted(rel)
    if Vault.CONFIGS[rel] then return true end
    if not rel:lower():match("%.md$") then return false end
    -- o cartão do Kindle (FAT32) não aceita estes caracteres no nome
    if rel:find('[%c:%*%?"<>|\\]') then return false end -- (7.31: um \0 cortaria a extensão)
    for part in rel:gmatch("[^/]+") do
        if part:sub(1, 1) == "." then return false end
    end
    return true
end

--- Pasta que vale percorrer (rel sem barras; "" = a raiz do cofre).
local function wantedDir(rel)
    if rel == ".obsidian" or rel == ".obsidian/plugins" or rel == ".obsidian/plugins/tasknotes" then return true end
    for part in rel:gmatch("[^/]+") do
        if part:sub(1, 1) == "." then return false end
    end
    return true
end

local PROPFIND_BODY = '<?xml version="1.0" encoding="utf-8"?>'
    .. '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontenttype/><d:getetag/>'
    .. '<d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>'

--- 7.0.6: a resposta é de uma pasta? O Koofr (e outros servidores em Go)
--- escrevem `<D:collection xmlns:D="DAV:"/>`, com atributo, que a busca
--- antiga não pegava: as pastas viravam "arquivos que não são notas" e a
--- sincronização nunca entrava nelas (nem na do TaskNotes).
function Vault.isCollection(item, href)
    item = tostring(item or "")
    local rt = item:match("<[%w:]*resourcetype[^>]*>(.-)</[%w:]*resourcetype>")
    if rt and rt:find("<[%w:]*collection[%s/>]") then return true end
    if not rt and item:find("<[%w:]*collection[%s/>]") then return true end
    local ct = item:match("<[%w:]*getcontenttype[^>]*>%s*(.-)%s*</[%w:]*getcontenttype>")
    if ct and ct:lower():find("directory", 1, true) then return true end
    -- arquivo nunca tem barra no fim do endereço; pasta costuma ter
    if tostring(href or ""):match("/%s*$") then return true end
    return false
end

--- Resposta do PROPFIND → lista de { path (decodificado, sem barras nas
--- pontas), dir, etag, mod, size }.
function Vault.parsePropfind(xml)
    local out = {}
    for item in require("repouso_http").blocks(xml, "<[%w:]*response[%s>]", "</[%w:]*response>") do
        local href = item:match("<[%w:]*href[^>]*>%s*(.-)%s*</[%w:]*href>")
        if href then
            href = urlDecode(xmlUnescape(href))
            local path = trim(href:match("^%a+://[^/]*(.*)$") or href)
            local dir = Vault.isCollection(item, href)
            local function prop(name)
                local v = item:match("<[%w:]*" .. name .. "[^>]*>%s*(.-)%s*</[%w:]*" .. name .. ">")
                return v and v ~= "" and xmlUnescape(v) or nil
            end
            out[#out + 1] = { path = path, dir = dir and true or false, etag = prop("getetag"),
                mod = prop("getlastmodified"), size = tonumber(prop("getcontentlength")) }
        end
    end
    return out
end

--- Assinatura de uma versão no servidor (ETag; sem ele, data + tamanho).
function Vault.sig(e)
    if type(e) ~= "table" then return nil end
    if e.etag then return (tostring(e.etag):gsub('^W/', ''):gsub('"', '')) end
    return tostring(e.mod or "") .. "|" .. tostring(e.size or "")
end

local function authHeaders(user, pass, extra)
    local h = {}
    for k, v in pairs(extra or {}) do h[k] = v end
    if user and user ~= "" then
        h.Authorization = require("repouso_http").basicAuth(user, pass).Authorization
    end
    return h
end

local function httpError(what, err, code)
    if code == 401 or code == 403 then return "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
    if code == 404 then return what .. ": não encontrado no servidor" end
    return what .. ": " .. tostring(err)
end

--- 7.0.3: com uma nota só, as pastas que vêm junto (`c.extra`: a pasta das
--- tarefas do TaskNotes e a configuração dele). O caminho está nelas?
local function inExtra(c, rel)
    for _, p in ipairs(c.extra or {}) do
        p = trim(p)
        if p ~= "" and rel:sub(1, #p + 1) == p .. "/" then return true end
    end
    return false
end
--- A pasta leva até uma delas (ou está dentro)?
local function towardExtra(c, rel)
    for _, p in ipairs(c.extra or {}) do
        p = trim(p)
        if p ~= "" and (p == rel or p:sub(1, #rel + 1) == rel .. "/" or rel:sub(1, #p + 1) == p .. "/") then
            return true
        end
    end
    return false
end
Vault.inExtra = inExtra

local function mkdirs(path)
    local acc = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
    end
end

--- Grava `data` em `path` (arquivo temporário e troca: nunca fica pela metade).
--- 7.19: o arquivo vai para o cartão antes de trocar o nome; a pasta, quem
--- chama pede depois (Safe.syncDirs). `loose`: pode se perder numa queda.
local function writeFile(path, data, loose)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    if ok and not loose and Safe.syncFile then ok = Safe.syncFile(f) end
    local okc = f:close() -- com o disco cheio, quem falha é o close
    if not ok or not okc then os.remove(tmp); return false end
    -- a troca de nome substitui de uma vez. 7.31: recusada, o arquivo de antes fica
    if os.rename(tmp, path) then return true end
    os.remove(tmp)
    return false
end

--- 7.5: GET com uma segunda tentativa, mais paciente, quando a conexão cai
--- no meio ("wantread", tempo esgotado): erros HTTP (404, 401…) não repetem.
Vault.RETRY_TIMEOUT = { 15, 90 }
function Vault.getRetry(c, rel, http, timeout)
    local url = Vault.url(c.address, c.folder, rel)
    local body, err, code =
        http.request(url, { headers = authHeaders(c.user, c.pass), timeout = timeout or Vault.TIMEOUT })
    if body or code then return body, err, code end
    local left = c.deadline and (c.deadline - os.time()) or 999
    if left < 10 then return body, err, code end
    return http.request(url, { headers = authHeaders(c.user, c.pass),
        timeout = { Vault.RETRY_TIMEOUT[1], math.min(Vault.RETRY_TIMEOUT[2], left) } })
end

--- 7.5: servidores que recusaram "Depth: infinity" nesta sessão.
Vault._no_infinity = {}
Vault.LIST_CACHE_SECS = 15 * 60

--- 7.5: listagem em partes. Quando o prazo acaba no meio, as pastas já
--- listadas ficam guardadas (por 15 min) e a próxima rodada continua dali.
local function loadListCache(path, key, now)
    if not path then return nil end
    local ok, t = pcall(dofile, path)
    if not ok or type(t) ~= "table" or t.key ~= key or type(t.dirs) ~= "table" then return nil end
    if not tonumber(t.at) or now - t.at > Vault.LIST_CACHE_SECS or t.at > now + 60 then return nil end
    return t
end

local function saveListCache(path, key, at, dirs)
    if not path then return end
    local out = { "return {key=" .. string.format("%q", key) .. ",at=" .. math.floor(at) .. ",dirs={" }
    for rel_dir, list in pairs(dirs) do
        out[#out + 1] = "[" .. string.format("%q", rel_dir) .. "]={"
        for _, e in ipairs(list) do
            out[#out + 1] = string.format("{path=%q,dir=%s,etag=%s,mod=%s,size=%s},", e.path, tostring(e.dir == true),
                e.etag and string.format("%q", e.etag) or "nil", e.mod and string.format("%q", e.mod) or "nil",
                tonumber(e.size) and tostring(math.floor(e.size)) or "nil")
        end
        out[#out + 1] = "},"
    end
    out[#out + 1] = "}}\n"
    writeFile(path, table.concat(out, "\n"), true)
end

local NOT_DAV = "o servidor não respondeu como WebDAV"

--- Lista o cofre no servidor. Devolve { [rel] = { sig, size } } ou nil, erro.
--- 7.5: primeiro tenta o cofre inteiro numa consulta só ("Depth: infinity");
--- se o servidor recusar (ou só devolver um nível), segue pasta por pasta
--- (Depth 1). Prazo vencido no meio: guarda o que já listou e continua na
--- próxima rodada (nada que não foi listado é tratado como apagado: sem a
--- lista completa a sincronização não segue).
function Vault.listRemote(c, http)
    local files, n_files = {}, 0
    local base_path = trim((Vault.url(c.address, c.folder, "", true)):match("^%a+://[^/]*(.*)$") or "")
    base_path = trim(urlDecode(base_path))
    local only = c.only and trim(c.only) or nil
    -- 7.0.4: a nota pode estar numa subpasta do cofre ("Diário/Kindle.md")
    local only_dir = only and only:match("^(.*)/[^/]*$") or nil
    local function towardOnly(rel)
        return only_dir ~= nil and (only_dir == rel or only_dir:sub(1, #rel + 1) == rel .. "/")
    end
    local now = os.time()
    local cache_path = c.list_cache or (c.manifest and (c.manifest .. ".lista"))
    local cache_key = tostring(c.address) .. "|" .. trim(c.folder) .. "|" .. tostring(only or "")
        .. "|" .. table.concat(c.extra or {}, ";")
    local cache = loadListCache(cache_path, cache_key, now)
    local done_dirs = cache and cache.dirs or {}
    local cache_at = cache and cache.at or now
    local queue, seen, n_dirs = { "" }, { [""] = true }, 0
    local function relOf(path)
        if base_path == "" then return path end
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
        return nil
    end
    local function parentOf(rel) return rel:match("^(.*)/[^/]*$") or "" end
    -- uma entrada da resposta: pasta (entra na fila) ou arquivo (na lista)
    local function consider(e, rel)
        if not rel or rel == "" or not seen[parentOf(rel)] then return nil end
        if only then
            -- uma nota só: nada de subpastas, nada de outras notas
            -- (7.0.3: só as pastas do TaskNotes, se houver)
            if e.dir then
                if not seen[rel] and (towardExtra(c, rel) or towardOnly(rel)) then
                    seen[rel] = true
                    return "dir"
                end
            elseif (rel == only) or (inExtra(c, rel) and Vault.wanted(rel)) then
                n_files = n_files + 1
                if n_files > Vault.MAX_FILES then return "full" end
                files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true } or { sig = Vault.sig(e), size = e.size }
            end
        elseif e.dir then
            if not seen[rel] and wantedDir(rel) then
                seen[rel] = true
                return "dir"
            end
        elseif Vault.wanted(rel) then
            n_files = n_files + 1
            if n_files > Vault.MAX_FILES then return "full" end
            -- grande demais: fica de fora, mas conta como existente (não apaga a cópia)
            files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true } or { sig = Vault.sig(e), size = e.size }
        end
        return nil
    end
    local full_err = function() return nil, "arquivos demais no cofre (mais de " .. Vault.MAX_FILES .. ")" end
    -- 1) o cofre inteiro numa consulta (sem cache em andamento)
    -- (uma nota só: segue o caminho até ela, sem pedir o cofre inteiro)
    if
        not cache
        and not only
        and not Vault._no_infinity[tostring(c.address)]
        and not (c.deadline and now > c.deadline)
    then
        local left = c.deadline and math.max(10, c.deadline - now) or 120
        local text, _, code = http.request(Vault.url(c.address, c.folder, "", true), {
            method = "PROPFIND",
            accept = "application/xml",
            headers = authHeaders(
                c.user,
                c.pass,
                { Depth = "infinity", ["Content-Type"] = "application/xml; charset=utf-8" }
            ),
            body = PROPFIND_BODY,
            timeout = { Vault.TIMEOUT[1], math.min(120, left) },
        })
        if code == 401 then return nil, httpError("pasta do cofre", nil, code) end
        if not text then
            -- recusado (403, 400, 501…) ou lento demais: pasta por pasta
            Vault._no_infinity[tostring(c.address)] = true
        else
            local entries = Vault.parsePropfind(text)
            -- pais antes dos filhos
            for _, e in ipairs(entries) do e.rel = relOf(e.path) end
            table.sort(entries, function(x, y)
                local dx, dy = select(2, (x.rel or ""):gsub("/", "")), select(2, (y.rel or ""):gsub("/", ""))
                if dx ~= dy then return dx < dy end
                return (x.rel or "") < (y.rel or "")
            end)
            local has_child = {}
            local root_seen = false
            for _, e in ipairs(entries) do
                if e.rel == "" then root_seen = true
                elseif e.rel then has_child[parentOf(e.rel)] = true end
            end
            if root_seen then
                n_dirs = 1
                queue = {}
                local dirs = {}
                for _, e in ipairs(entries) do
                    local r = consider(e, e.rel)
                    if r == "full" then return full_err() end
                    if r == "dir" then dirs[#dirs + 1] = e.rel end
                end
                -- pasta sem nada dentro na resposta: vazia, ou o servidor só
                -- devolveu um nível; essas são pedidas uma a uma (Depth 1)
                for _, d in ipairs(dirs) do
                    if not has_child[d] then queue[#queue + 1] = d end
                end
            end
        end
    end
    -- 2) pasta por pasta
    local partial = false
    while #queue > 0 do
        local rel_dir = table.remove(queue, 1)
        n_dirs = n_dirs + 1
        if n_dirs > Vault.MAX_DIRS then return nil, "pastas demais no cofre (mais de " .. Vault.MAX_DIRS .. ")" end
        local entries = done_dirs[rel_dir]
        if not entries then
            -- 7.3: prazo total (sincronização fora do processo separado)
            if c.deadline and os.time() > c.deadline then partial = true; break end
            local url = Vault.url(c.address, c.folder, rel_dir, true)
            local text, err, code = http.request(url, {
                method = "PROPFIND",
                accept = "application/xml",
                headers = authHeaders(
                    c.user,
                    c.pass,
                    { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
                ),
                body = PROPFIND_BODY,
                timeout = Vault.TIMEOUT,
            })
            if not text then
                if next(done_dirs) then saveListCache(cache_path, cache_key, cache_at, done_dirs) end
                return nil, httpError(rel_dir == "" and "pasta do cofre" or rel_dir, err, code)
            end
            entries = Vault.parsePropfind(text)
            -- a lista sempre traz a própria pasta; sem nada deste endereço, não é
            -- o cofre (a página de entrada de um Wi-Fi público, um redirecionamento):
            -- parar, para não parecer que ele foi apagado
            local ours = false
            for _, e in ipairs(entries) do ours = ours or relOf(e.path) ~= nil end
            if not ours then return nil, NOT_DAV end
            done_dirs[rel_dir] = entries
        end
        for _, e in ipairs(entries) do
            local rel = relOf(e.path)
            if rel and rel ~= rel_dir then
                local r = consider(e, rel)
                if r == "full" then return full_err() end
                if r == "dir" then queue[#queue + 1] = rel end
            end
        end
    end
    if partial then
        local listed = 0
        for _ in pairs(done_dirs) do listed = listed + 1 end
        saveListCache(cache_path, cache_key, cache_at, done_dirs)
        if listed == 0 then return nil, "tempo esgotado ao listar o cofre" end
        return nil,
            string.format(
                "tempo esgotado ao listar o cofre (%d pastas listadas; continua daí na próxima sincronização)",
                listed
            )
    end
    if cache_path then os.remove(cache_path) end
    return files
end

--- Os arquivos da cópia no Kindle: { [rel] = { mtime, size } }.
function Vault.listLocal(dir)
    local files, n = {}, 0
    local full = false -- 7.3: passou do limite: para o percurso inteiro (antes só a pasta)
    local function walk(abs, rel)
        local ok, iter, state = pcall(lfs.dir, abs)
        if not ok then return end
        for name in iter, state do
            if full then return end
            if name ~= "." and name ~= ".." then
                local r = rel == "" and name or (rel .. "/" .. name)
                local a = abs .. "/" .. name
                local attr = lfs.attributes(a)
                if attr and attr.mode == "directory" then
                    if wantedDir(r) then walk(a, r) end
                elseif attr and attr.mode == "file" and Vault.wanted(r) and (attr.size or 0) <= Vault.MAX_FILE then
                    n = n + 1
                    if n > Vault.MAX_FILES then full = true; return end
                    files[r] = { mtime = attr.modification, size = attr.size }
                end
            end
        end
    end
    walk(dir, "")
    return files, full
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

--- Guardado da última sincronização: { files = { [rel] = { sig, lmtime, lsize } } }.
function Vault.loadManifest(path)
    local ok, t = pcall(dofile, path)
    if not (ok and type(t) == "table" and type(t.files) == "table") then return { files = {} } end
    local files = {} -- 7.31: a linha estragada conta como nota nova: compara, não apaga
    for rel, e in pairs(t.files) do
        if type(rel) == "string" and type(e) == "table" then
            files[rel] = { sig = tostring(e.sig or ""), lmtime = tonumber(e.lmtime) or 0, lsize = tonumber(e.lsize) or 0 }
        end
    end
    return { key = t.key, gone = tonumber(t.gone), files = files }
end

function Vault.saveManifest(path, m)
    local rows = {}
    for rel, e in pairs(m.files or {}) do
        rows[#rows + 1] = string.format("[%q]={sig=%q,lmtime=%d,lsize=%d},", rel, tostring(e.sig or ""),
            tonumber(e.lmtime) or 0, tonumber(e.lsize) or 0)
    end
    table.sort(rows)
    local gone = tonumber(m.gone) and string.format(",gone=%d", m.gone) or "" -- 7.24: sumiram do servidor
    local ok = writeFile(path, "return {key=" .. string.format("%q", tostring(m.key or "")) .. gone .. ",files={\n"
        .. table.concat(rows, "\n") .. "\n}}\n")
    pcall(Safe.syncDirs, { [dirOf(path)] = true })
    return ok
end

--- 7.19: quando o Kindle ligou (segundos), ou 0 sem essa informação.
function Vault.bootTime()
    return tonumber((readAll("/proc/stat") or ""):match("btime (%d+)")) or 0
end

--- 7.19: um texto que uma queda de energia estragou: vazio ou com um trecho
--- de zeros (nota de verdade não tem).
function Vault.isDamaged(text) return text == "" or text:find("\0\0\0\0", 1, true) ~= nil end

--- "pasta/nota.md" → "pasta/nota (Kindle).md" (sem repetir um nome que já existe).
function Vault.conflictName(rel, exists)
    local stem, ext = rel:match("^(.*[^/])(%.[%w]+)$")
    if not stem then stem, ext = rel, ".md" end
    local name = stem .. " (Kindle)" .. ext
    local i = 2
    while exists and exists(name) do
        name = string.format("%s (Kindle %d)%s", stem, i, ext)
        i = i + 1
    end
    return name
end

-- as listas do Kindle para o servidor (excluídas, renomeadas) e as imagens das folhas à mão
require("repouso_vaultqueue")(Vault, { writeFile = writeFile, readAll = readAll, trim = trim, httpError = httpError,
    authHeaders = authHeaders })

--- 7.0.4: a raiz do cofre no servidor: a pasta com ".obsidian", a escolhida
--- ou uma acima dela (até 6 níveis). Devolve a raiz ("/Obsidian/Cofre") e o
--- caminho da pasta escolhida dentro dela ("Diário" ou ""), ou nil.
function Vault.findRoot(c, http)
    local folder = trim(c.folder)
    local inner = ""
    for _ = 1, 6 do
        local text = http.request(Vault.url(c.address, folder, "", true), {
            method = "PROPFIND",
            accept = "application/xml",
            headers = authHeaders(
                c.user,
                c.pass,
                { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
            ),
            body = PROPFIND_BODY,
            timeout = Vault.TIMEOUT,
        })
        if not text then return nil end
        for _, e in ipairs(Vault.parsePropfind(text)) do
            if e.dir and e.path:match("([^/]+)$") == ".obsidian" then return "/" .. folder, inner end
        end
        if folder == "" then return nil end
        local parent, name = folder:match("^(.*)/([^/]+)$")
        if not parent then parent, name = "", folder end
        inner = inner == "" and name or (name .. "/" .. inner)
        folder = parent
    end
    return nil
end

--- 7.0.4: com uma nota só fora da raiz do cofre, passa a sincronizar a
--- partir da raiz: `c.folder` e `c.only` mudam e a cópia da nota no Kindle
--- vai para o caminho novo. `checked`: a última combinação já conferida
--- (não pergunta ao servidor de novo). Devolve nil (nada a fazer) ou
--- { checked, folder, only } (folder nil: a pasta já é a raiz ou não há raiz).
function Vault.adoptRoot(c, checked, http)
    if not (c and c.only and c.address) then return nil end
    local key = tostring(c.address) .. "|" .. trim(c.folder) .. "|" .. trim(c.only)
    if checked == key then return nil end
    local root, inner = Vault.findRoot(c, http or require("repouso_http"))
    if not root or inner == "" then return { checked = key } end
    local only = inner .. "/" .. trim(c.only)
    local old, new = c.dir .. "/" .. trim(c.only), c.dir .. "/" .. only
    if lfs.attributes(old, "mode") == "file" and not lfs.attributes(new, "mode") then
        mkdirs(new:match("^(.*)/[^/]*$"))
        os.rename(old, new)
    end
    c.folder, c.only = root, only
    return { checked = tostring(c.address) .. "|" .. trim(root) .. "|" .. only, folder = root, only = only }
end

--[[ Sincroniza. c = { address, user, pass, folder, dir (a cópia no Kindle),
     manifest (arquivo do guardado), deletes, renames (as listas do Kindle) }. Devolve { down, up, removed,
     conflicts, errors = { … } } ou nil, erro. ]]
function Vault.sync(c, http)
    http = http or require("repouso_http")
    if not (c and c.address and c.dir) then return nil, "cofre ou servidor não definido" end
    local only = c.only and trim(c.only) or nil
    if only and not only:lower():match("%.md$") then
        return nil, "a nota escolhida precisa ser um arquivo .md"
    end
    if only and not Vault.wanted(only) then
        return nil, "o nome da nota tem caracteres que o Kindle não aceita (: * ? \" < > |)"
    end
    mkdirs(c.dir)
    local remote, err = Vault.listRemote(c, http)
    if not remote then return nil, err end
    local man = Vault.loadManifest(c.manifest)
    local key = tostring(c.address) .. "|" .. trim(c.folder) .. (only and ("|" .. only) or "")
    -- outro servidor ou outra pasta: começa do zero (nada é apagado)
    if man.key ~= key then man = { key = key, files = {} } end
    local known = man.files
    -- 7.31: os .base (até a 7.30, também copiados) não são mais da sincronização:
    -- sair do guardado não é exclusão, e nada muda aqui nem no servidor
    for rel in pairs(known) do if not Vault.wanted(rel) then known[rel] = nil end end
    local res = { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {} }
    local held = Vault.heldBack(man, remote, c, only)
    res.held = held
    -- 7.0.4: notas excluídas no Kindle saem do servidor (só se lá continuam
    -- como na última sincronização; mudou lá: a versão de lá volta)
    local pend = c.deletes and Vault.loadDeletes(c.deletes) or {}
    local waiting = {} -- exclusões que falharam agora: ficam fora desta rodada (não voltam ao Kindle)
    if #pend > 0 then
        local done = {}
        for _, rel in ipairs(pend) do
            local r, m = remote[rel], known[rel]
            if c.deadline and os.time() > c.deadline then
                waiting[rel] = true -- 7.3: sem tempo: fica para a próxima
            elseif lfs.attributes(c.dir .. "/" .. rel, "mode") then
                done[rel] = true -- voltou a existir no Kindle: fica
            elseif not r and held then
                waiting[rel] = true
            elseif not r then
                known[rel] = nil; done[rel] = true
            elseif m and not r.skip and r.sig == m.sig then
                local body, e, code = http.request(Vault.url(c.address, c.folder, rel), { method = "DELETE",
                    headers = authHeaders(c.user, c.pass), ok_codes = { 200, 202, 204, 404 }, timeout = Vault.TIMEOUT })
                if body or code == 404 then
                    remote[rel], known[rel] = nil, nil
                    res.deleted = res.deleted + 1
                    done[rel] = true
                else
                    res.errors[#res.errors + 1] = rel .. ": " .. httpError("excluir", e, code)
                    waiting[rel] = true
                end
            else
                done[rel] = true -- mudou no servidor: a versão de lá volta
            end
        end
        Vault.dropDeletes(c.deletes, done)
    end
    local loc
    if only then
        -- uma nota só: o resto da pasta no Kindle não é da sincronização
        local a = lfs.attributes(c.dir .. "/" .. only)
        loc = {}
        if a and a.mode == "file" and (a.size or 0) <= Vault.MAX_FILE then
            loc[only] = { mtime = a.modification, size = a.size }
        end
        -- 7.0.3: e as pastas do TaskNotes
        if c.extra and #c.extra > 0 then
            for rel, e in pairs(Vault.listLocal(c.dir)) do
                if inExtra(c, rel) then loc[rel] = e end
            end
        end
    else
        loc = Vault.listLocal(c.dir)
    end
    -- 7.3: excluída no Kindle enquanto a cópia era lida: não baixa de novo
    -- (sai do servidor na próxima rodada)
    if c.deletes then
        for _, rel in ipairs(Vault.loadDeletes(c.deletes)) do
            if not loc[rel] then waiting[rel] = true end
        end
    end
    -- 7.24: notas renomeadas no Kindle: o nome antigo não volta ao Kindle e só
    -- sai do servidor no fim, com a nota nova lá. Mudou lá: ficam as duas
    -- (lido depois da cópia: a troca feita agora já está anotada)
    local moved, moved_done = {}, {}
    for _, e in ipairs(c.renames and Vault.loadRenames(c.renames) or {}) do
        local r, m = remote[e.from], known[e.from]
        if loc[e.from] then
            -- o nome antigo existe (outra nota, ou a troca não chegou a acontecer)
            if os.time() - e.at > 300 or e.at > os.time() then moved_done[e.from] = e.to end
        elseif not r then
            if not held then known[e.from] = nil; moved_done[e.from] = e.to end
        elseif not loc[e.to] and not lfs.attributes(c.dir .. "/" .. e.to, "mode") then
            moved_done[e.from] = e.to -- a nova sumiu do Kindle: a do servidor volta
        else
            local same = m and not r.skip and r.sig == m.sig
            if not same and not r.skip then
                local there = Vault.getRetry(c, e.from, http)
                if not there then waiting[e.from] = true -- sem resposta: fica para a próxima
                elseif there == readAll(c.dir .. "/" .. e.to) then same = true
                else moved_done[e.from] = e.to end
            end
            if r.skip and not same then moved_done[e.from] = e.to end
            if same then
                waiting[e.from] = true
                moved[#moved + 1] = { from = e.from, to = e.to, sig = r.sig }
                -- ainda não está lá: vai (de novo); nunca conta como apagada no servidor
                if not remote[e.to] then known[e.to] = nil end
            end
        end
    end
    local function abs(rel) return c.dir .. "/" .. rel end
    local function note(rel, e) res.errors[#res.errors + 1] = rel .. ": " .. tostring(e) end
    local function record(rel, sig, a)
        a = a or lfs.attributes(abs(rel))
        known[rel] = { sig = sig, lmtime = a and a.modification or 0, lsize = a and a.size or 0 }
    end
    -- 7.19: pastas mexidas desde o último guardado. Elas vão para o cartão antes
    -- dele: o guardado nunca diz que está em dia uma nota que a queda desfez
    local dirty = {}
    local function commit()
        pcall(Safe.syncDirs, dirty)
        dirty = {}
        man.key, man.files = key, known
        if c.manifest then Vault.saveManifest(c.manifest, man) end
    end
    -- mudou no Kindle depois da lista (a pessoa gravou durante a sincronização)?
    local function touched(rel)
        local a, l = lfs.attributes(abs(rel)), loc[rel]
        local same = (not a and not l) or (a and l and a.modification == l.mtime and a.size == l.size)
        if not same then note(rel, "mudou no Kindle agora; fica para a próxima") end
        return not same
    end
    local function place(rel, body, sig)
        if touched(rel) then return false end
        if not writeFile(abs(rel), body) then note(rel, "não deu para gravar no Kindle"); return false end
        dirty[dirOf(abs(rel))] = true
        record(rel, sig)
        res.down = res.down + 1
        -- 7.24: a que chegou com uma folha à mão no texto (o Kindle aprende de quem ela é)
        if body:find("![[", 1, true) then res.hand = res.hand or {}; table.insert(res.hand, rel) end
        return true
    end
    local dirs_made = {}
    local function ensureRemoteDirs(rel)
        local acc = ""
        for part in (rel:match("^(.*)/[^/]*$") or ""):gmatch("[^/]+") do
            acc = acc == "" and part or (acc .. "/" .. part)
            if not dirs_made[acc] then
                http.request(Vault.url(c.address, c.folder, acc, true), { method = "MKCOL",
                    headers = authHeaders(c.user, c.pass), ok_codes = { 201, 301, 405 }, timeout = Vault.TIMEOUT })
                dirs_made[acc] = true
            end
        end
    end
    local function download(rel, sig)
        local body, e, code = Vault.getRetry(c, rel, http)
        if not body then note(rel, httpError("baixar", e, code)); return false end
        return place(rel, body, sig)
    end
    local function remoteSig(rel)
        local t = http.request(Vault.url(c.address, c.folder, rel), { method = "PROPFIND", accept = "application/xml",
            headers = authHeaders(c.user, c.pass, { Depth = "0", ["Content-Type"] = "application/xml; charset=utf-8" }),
            body = PROPFIND_BODY, timeout = Vault.TIMEOUT })
        local name = rel:match("[^/]+$")
        for _, e in ipairs(t and Vault.parsePropfind(t) or {}) do
            if not e.dir and e.path:match("[^/]+$") == name then return Vault.sig(e), e.etag end
        end
        return nil
    end
    -- `want`: 7.24: a ETag da versão que se quer trocar; o servidor recusa (412) se já é outra
    local function upload(rel, to_rel, want)
        to_rel = to_rel or rel
        if want and not want:match('^"[^"]*"$') then want = nil end -- fraca (W/) ou sem aspas: não serve para isso
        local a = lfs.attributes(abs(rel)) -- antes de ler: o que for gravado durante o envio sobe na próxima
        local data = readAll(abs(rel))
        if not data then note(rel, "não deu para ler no Kindle"); return false end
        ensureRemoteDirs(to_rel)
        local function put(match)
            return http.request(Vault.url(c.address, c.folder, to_rel), { method = "PUT",
                headers = authHeaders(c.user, c.pass, { ["Content-Type"] = "text/markdown; charset=utf-8",
                    ["If-Match"] = match }),
                body = data, ok_codes = { 201, 204 }, timeout = Vault.TIMEOUT })
        end
        local body, e, code, headers = put(want)
        if code == 412 and want then
            local _, now = remoteSig(to_rel)
            if now ~= want then note(to_rel, "mudou no servidor agora; fica para a próxima"); return false end
            body, e, code, headers = put() -- a versão é a mesma: é o servidor que não sabe comparar
        end
        if not body then note(to_rel, httpError("enviar", e, code)); return false end
        local etag = headers and (headers.etag or headers.ETag)
        local sig = etag and Vault.sig({ etag = etag }) or nil
        if not sig then
            -- sem ETag na resposta: pergunta a versão ao servidor
            sig = remoteSig(to_rel)
        end
        if to_rel == rel then record(rel, sig, a) end
        res.up = res.up + 1
        return true
    end
    -- os dois lados podem ter mudado: iguais, só anota; diferentes, guarda os
    -- dois (a do Kindle vira "nome (Kindle).md"). Vazia no Kindle: fica a do servidor
    local function keepBoth(rel, r)
        local body = Vault.getRetry(c, rel, http)
        local mine = readAll(abs(rel))
        if not body or not mine then note(rel, "não deu para comparar"); return end
        if body == mine then record(rel, r.sig); return end
        if mine == "" then place(rel, body, r.sig); return end
        local alt = Vault.conflictName(rel, function(n) return remote[n] or loc[n] end)
        if not upload(rel, alt) then return end
        if writeFile(abs(alt), mine) then
            dirty[dirOf(abs(alt))] = true
            record(alt, nil)
        end
        place(rel, body, r.sig)
        res.conflicts = res.conflicts + 1
    end
    -- 7.19: a mudança no Kindle pode ser uma nota cortada por uma queda? Estragada,
    -- ou gravada antes de o Kindle ligar e igual só ao começo da do servidor
    local boot = Vault.bootTime()
    local function maybeCut(rel, l, m)
        local mine = readAll(abs(rel)) or ""
        if Vault.isDamaged(mine) then return true end
        if #mine >= m.lsize or l.mtime >= boot then return false end
        local body = Vault.getRetry(c, rel, http)
        return not body or body:sub(1, #mine) == mine
    end
    -- todos os caminhos, em ordem (o resultado não depende da ordem do servidor)
    local all, seen = {}, {}
    for _, t in ipairs({ remote, loc, known }) do
        for rel in pairs(t) do
            if not seen[rel] then seen[rel] = true; all[#all + 1] = rel end
        end
    end
    table.sort(all)
    local t0, ops = os.time(), 0
    local budget = c.budget or Vault.BUDGET
    for _, rel in ipairs(all) do
        -- primeira cópia grande: para no tempo e guarda o que já fez
        if os.time() - t0 > budget or (c.deadline and os.time() > c.deadline) then res.partial = true; break end
        local r, l, m = remote[rel], loc[rel], known[rel]
        if (r and r.skip) or waiting[rel] then r, l, m = nil, nil, nil end
        local r_changed = r and (not m or r.sig ~= m.sig)
        local l_changed = l and (not m or l.mtime ~= m.lmtime or l.size ~= m.lsize)
        local ok, e = pcall(function()
            if r and not l then
                download(rel, r.sig) -- novo no servidor, ou apagado no Kindle: volta
            elseif l and not r then
                if m and not l_changed then
                    -- apagado no servidor e intocado aqui: sai daqui também
                    if held or touched(rel) then return end
                    if os.remove(abs(rel)) then res.removed = res.removed + 1 end
                    dirty[dirOf(abs(rel))] = true
                    known[rel] = nil
                elseif l.size == 0 then
                    known[rel] = nil -- 7.19: vazia (nova ou cortada): nada a enviar
                else
                    upload(rel) -- novo no Kindle (ou mudou aqui depois de apagado lá)
                end
            elseif r and l then
                if not m or (r_changed and l_changed) then
                    keepBoth(rel, r)
                elseif r_changed then
                    download(rel, r.sig)
                elseif l_changed and maybeCut(rel, l, m) then
                    keepBoth(rel, r)
                elseif l_changed then
                    -- a lista pode ter minutos: mudou lá nesse meio-tempo, a próxima
                    -- rodada guarda as duas versões (enviar agora apagaria a de lá)
                    local now_sig, etag = remoteSig(rel)
                    if now_sig and now_sig ~= r.sig then note(rel, "mudou no servidor agora; fica para a próxima")
                    else upload(rel, nil, etag) end
                end
            elseif m then
                known[rel] = nil -- sumiu dos dois lados
            end
        end)
        if not ok then note(rel, e) end
        local n = res.down + res.up + res.removed
        if n - ops >= Vault.SAVE_EVERY and c.manifest then
            ops = n
            commit()
        end
    end
    -- 7.24: o nome antigo das renomeadas sai do servidor, com a nova já lá
    local function settle(e)
        local m, a = known[e.to], lfs.attributes(abs(e.to))
        if not (m and m.sig and a and a.modification == m.lmtime and a.size == m.lsize) then return end
        -- mudou lá enquanto isto rodava, ou sem resposta: decide na próxima
        local now_sig = remoteSig(e.from)
        if not now_sig or not remoteSig(e.to) then return end
        if now_sig ~= e.sig and Vault.getRetry(c, e.from, http) ~= readAll(abs(e.to)) then return end
        -- uma queda daqui até o fim: a nova conta como não enviada, e vai de novo
        known[e.to] = nil
        commit()
        local body, err2, code = http.request(Vault.url(c.address, c.folder, e.from), { method = "DELETE",
            headers = authHeaders(c.user, c.pass), ok_codes = { 200, 202, 204, 404 }, timeout = Vault.TIMEOUT })
        if not body and code ~= 404 then
            known[e.to] = m
            note(e.from, httpError("excluir", err2, code))
            return
        end
        known[e.from] = nil
        moved_done[e.from] = e.to
        -- um servidor que não separa maiúsculas tirou as duas: a nova sobe de novo
        if remoteSig(e.to) then known[e.to] = m else upload(e.to) end
    end
    for _, e in ipairs(moved) do
        if res.partial or (c.deadline and os.time() > c.deadline) then res.partial = true; break end
        local ok, e2 = pcall(settle, e)
        if not ok then note(e.from, e2) end
    end
    -- arquivos novos guardados sem versão do servidor (conflitos): a próxima conta como igual
    for rel, e in pairs(known) do
        if e.sig == nil and remote[rel] == nil then
            -- subiu agora; a próxima listagem traz a versão
            known[rel] = nil
        end
    end
    commit()
    if c.renames then Vault.dropRenames(c.renames, moved_done) end
    return res
end

--- "Cofre: 3 baixadas, 1 enviada" (ou "em dia").
function Vault.summary(res)
    if type(res) ~= "table" then return nil end
    local bits = {}
    if res.down > 0 then bits[#bits + 1] = res.down == 1 and "1 nota baixada" or (res.down .. " notas baixadas") end
    if res.up > 0 then bits[#bits + 1] = res.up == 1 and "1 enviada" or (res.up .. " enviadas") end
    if res.removed > 0 then bits[#bits + 1] = res.removed == 1 and "1 removida" or (res.removed .. " removidas") end
    if (res.deleted or 0) > 0 then
        bits[#bits + 1] = res.deleted == 1 and "1 excluída no servidor" or (res.deleted .. " excluídas no servidor")
    end
    if res.conflicts > 0 then
        bits[#bits + 1] = res.conflicts == 1 and "1 com as duas versões (Kindle)"
            or (res.conflicts .. " com as duas versões (Kindle)")
    end
    if #res.errors > 0 then bits[#bits + 1] = #res.errors == 1 and "1 erro" or (#res.errors .. " erros") end
    if res.held then
        bits[#bits + 1] = string.format(T("notas que sumiram do servidor (%d) ficaram no Kindle: se continuar assim, "
            .. "saem numa sincronização daqui a uma hora"), res.held)
    end
    if res.partial then bits[#bits + 1] = "continua na próxima" end
    return #bits > 0 and table.concat(bits, ", ") or "em dia"
end

--- 7.0.2: o navegador do cofre (só leitura, pasta por pasta). Lista uma pasta
--- do cofre no servidor: { dirs = { nomes }, notes = { {name, rel, size, mod} },
--- others = n } (ocultas de fora, ordem alfabética), ou nil, erro.
function Vault.listDir(c, rel_dir, http)
    rel_dir = trim(rel_dir)
    local base_path = trim(urlDecode(trim((Vault.url(c.address, c.folder, "", true)):match("^%a+://[^/]*(.*)$") or "")))
    local text, err, code = http.request(Vault.url(c.address, c.folder, rel_dir, true), { method = "PROPFIND",
        accept = "application/xml",
        headers = authHeaders(c.user, c.pass, { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }),
        body = PROPFIND_BODY, timeout = c.timeout or Vault.TIMEOUT })
    if not text then return nil, httpError(rel_dir == "" and "pasta do cofre" or rel_dir, err, code) end
    local out = { dirs = {}, notes = {}, others = 0 }
    local seen = {}
    for _, e in ipairs(Vault.parsePropfind(text)) do
        local rel
        if base_path == "" then rel = e.path
        elseif e.path == base_path then rel = ""
        elseif e.path:sub(1, #base_path + 1) == base_path .. "/" then rel = e.path:sub(#base_path + 2) end
        local name = rel and rel ~= "" and rel ~= rel_dir and rel:match("([^/]+)$")
        -- só o que está direto nesta pasta (nada de "../" vindo do servidor)
        if name and rel ~= (rel_dir == "" and name or (rel_dir .. "/" .. name)) then name = nil end
        if name and not seen[rel] and name:sub(1, 1) ~= "." then
            seen[rel] = true
            if e.dir then out.dirs[#out.dirs + 1] = name
            elseif name:lower():match("%.md$") then
                out.notes[#out.notes + 1] = { name = name, rel = rel, size = e.size, mod = e.mod }
            else out.others = out.others + 1 end
        end
    end
    local function lower(a, b) return a:lower() < b:lower() end
    table.sort(out.dirs, lower)
    table.sort(out.notes, function(a, b) return lower(a.name, b.name) end)
    return out
end

--- 7.0.2: o texto de uma nota do servidor (só leitura), ou nil, erro.
function Vault.fetch(c, rel, http)
    local body, err, code = Vault.getRetry(c, rel, http, c.timeout)
    if not body then return nil, httpError(rel, err, code) end
    if #body > Vault.MAX_FILE then return nil, "nota grande demais para mostrar" end
    return body
end

--- 7.1: exclui uma nota no servidor agora (navegador do cofre). Se ela tem
--- cópia no Kindle (`dir`), a cópia sai também, e o guardado (`manifest`)
--- esquece a nota. true, ou nil, erro (aí nada muda no Kindle).
function Vault.remove(c, rel, http, dir, manifest)
    http = http or require("repouso_http")
    rel = trim(rel)
    if rel == "" or not rel:lower():match("%.md$") then return nil, "só notas (.md) podem ser excluídas" end
    local body, err, code = http.request(Vault.url(c.address, c.folder, rel), {
        method = "DELETE",
        headers = authHeaders(c.user, c.pass),
        ok_codes = { 200, 202, 204, 404 },
        timeout = c.timeout or Vault.TIMEOUT,
    })
    if not body and code ~= 404 then return nil, httpError("excluir", err, code) end
    if dir then
        os.remove(dir .. "/" .. rel)
        pcall(Safe.syncDirs, { [dirOf(dir .. "/" .. rel)] = true })
    end
    if manifest then
        local man = Vault.loadManifest(manifest)
        if man.files and man.files[rel] then
            man.files[rel] = nil
            Vault.saveManifest(manifest, man)
        end
    end
    return true
end

return Vault
