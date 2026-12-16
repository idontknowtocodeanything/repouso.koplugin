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
    if rel:find('[:%*%?"<>|\\]') then return false end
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
    for item in tostring(xml or ""):gmatch("<[%w:]*response[%s>].-</[%w:]*response>") do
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
        if p ~= "" and (p == rel or p:sub(1, #rel + 1) == rel .. "/" or rel:sub(1, #p + 1) == p .. "/") then return true end
    end
    return false
end
Vault.inExtra = inExtra

--- Lista o cofre no servidor (pasta por pasta, Depth 1). Devolve
--- { [rel] = { sig, size } } ou nil, erro.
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
    local queue, seen, n_dirs = { "" }, { [""] = true }, 0
    while #queue > 0 do
        local rel_dir = table.remove(queue, 1)
        n_dirs = n_dirs + 1
        -- 7.3: prazo total (sincronização fora do processo separado)
        if c.deadline and os.time() > c.deadline then return nil, "tempo esgotado ao listar o cofre" end
        if n_dirs > Vault.MAX_DIRS then return nil, "pastas demais no cofre (mais de " .. Vault.MAX_DIRS .. ")" end
        local url = Vault.url(c.address, c.folder, rel_dir, true)
        local text, err, code = http.request(url, { method = "PROPFIND", accept = "application/xml",
            headers = authHeaders(c.user, c.pass, { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }),
            body = PROPFIND_BODY, timeout = Vault.TIMEOUT })
        if not text then return nil, httpError(rel_dir == "" and "pasta do cofre" or rel_dir, err, code) end
        for _, e in ipairs(Vault.parsePropfind(text)) do
            -- o caminho relativo ao cofre
            local rel
            if base_path == "" then rel = e.path
            elseif e.path == base_path then rel = ""
            elseif e.path:sub(1, #base_path + 1) == base_path .. "/" then rel = e.path:sub(#base_path + 2) end
            if rel and rel ~= "" and rel ~= rel_dir then
                if only then
                    -- uma nota só: nada de subpastas, nada de outras notas
                    -- (7.0.3: só as pastas do TaskNotes, se houver)
                    if e.dir and not seen[rel] and (towardExtra(c, rel) or towardOnly(rel)) then
                        seen[rel] = true
                        queue[#queue + 1] = rel
                    elseif not e.dir and rel ~= only and inExtra(c, rel) and Vault.wanted(rel) then
                        n_files = n_files + 1
                        if n_files > Vault.MAX_FILES then return nil, "arquivos demais no cofre (mais de " .. Vault.MAX_FILES .. ")" end
                        files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true }
                            or { sig = Vault.sig(e), size = e.size }
                    end
                    if not e.dir and rel == only then
                        n_files = n_files + 1
                        files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true }
                            or { sig = Vault.sig(e), size = e.size }
                    end
                elseif e.dir then
                    if not seen[rel] and wantedDir(rel) then
                        seen[rel] = true
                        queue[#queue + 1] = rel
                    end
                elseif Vault.wanted(rel) then
                    n_files = n_files + 1
                    if n_files > Vault.MAX_FILES then return nil, "arquivos demais no cofre (mais de " .. Vault.MAX_FILES .. ")" end
                    -- grande demais: fica de fora, mas conta como existente (não apaga a cópia)
                    files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true }
                        or { sig = Vault.sig(e), size = e.size }
                end
            end
        end
    end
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

local function mkdirs(path)
    local acc = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
    end
end

--- Grava `data` em `path` (arquivo temporário e troca: nunca fica pela metade).
local function writeFile(path, data)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    f:close()
    if not ok then os.remove(tmp); return false end
    os.remove(path)
    return os.rename(tmp, path) and true or false
end

--- Guardado da última sincronização: { files = { [rel] = { sig, lmtime, lsize } } }.
function Vault.loadManifest(path)
    local ok, t = pcall(dofile, path)
    if ok and type(t) == "table" and type(t.files) == "table" then return t end
    return { files = {} }
end

function Vault.saveManifest(path, m)
    local rows = {}
    for rel, e in pairs(m.files or {}) do
        rows[#rows + 1] = string.format("[%q]={sig=%q,lmtime=%d,lsize=%d},", rel, tostring(e.sig or ""),
            tonumber(e.lmtime) or 0, tonumber(e.lsize) or 0)
    end
    table.sort(rows)
    return writeFile(path, "return {key=" .. string.format("%q", tostring(m.key or "")) .. ",files={\n"
        .. table.concat(rows, "\n") .. "\n}}\n")
end

--- "pasta/nota.md" → "pasta/nota (Kindle).md" (sem repetir um nome que já existe).
function Vault.conflictName(rel, exists)
    local stem = rel:gsub("%.md$", "")
    local name = stem .. " (Kindle).md"
    local i = 2
    while exists and exists(name) do
        name = string.format("%s (Kindle %d).md", stem, i)
        i = i + 1
    end
    return name
end

--- 7.0.4: as notas excluídas no Kindle que ainda faltam sair do servidor
--- (um arquivo com a lista: o Kindle grava, a sincronização tira).
function Vault.loadDeletes(path)
    local ok, t = pcall(dofile, path)
    local out = {}
    if ok and type(t) == "table" then
        for _, rel in ipairs(t) do if type(rel) == "string" and rel ~= "" then out[#out + 1] = rel end end
    end
    return out
end

local function saveDeletes(path, list)
    if #list == 0 then os.remove(path); return true end
    local rows = {}
    for _, rel in ipairs(list) do rows[#rows + 1] = string.format("%q,", rel) end
    return writeFile(path, "return {\n" .. table.concat(rows, "\n") .. "\n}\n")
end

--- Põe uma nota na lista (sem repetir).
function Vault.queueDelete(path, rel)
    local list = Vault.loadDeletes(path)
    for _, r in ipairs(list) do if r == rel then return true end end
    list[#list + 1] = rel
    return saveDeletes(path, list)
end

--- Tira da lista as já resolvidas (relê: o Kindle pode ter posto outra).
function Vault.dropDeletes(path, done)
    local keep = {}
    for _, rel in ipairs(Vault.loadDeletes(path)) do if not done[rel] then keep[#keep + 1] = rel end end
    return saveDeletes(path, keep)
end

--- 7.0.4: a raiz do cofre no servidor: a pasta com ".obsidian", a escolhida
--- ou uma acima dela (até 6 níveis). Devolve a raiz ("/Obsidian/Cofre") e o
--- caminho da pasta escolhida dentro dela ("Diário" ou ""), ou nil.
function Vault.findRoot(c, http)
    local folder = trim(c.folder)
    local inner = ""
    for _ = 1, 6 do
        local text = http.request(Vault.url(c.address, folder, "", true), { method = "PROPFIND", accept = "application/xml",
            headers = authHeaders(c.user, c.pass, { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }),
            body = PROPFIND_BODY, timeout = Vault.TIMEOUT })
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
     manifest (arquivo do guardado) }. Devolve { down, up, removed,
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
    local res = { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {} }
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
    local function abs(rel) return c.dir .. "/" .. rel end
    local function note(rel, e) res.errors[#res.errors + 1] = rel .. ": " .. tostring(e) end
    local function record(rel, sig)
        local a = lfs.attributes(abs(rel))
        known[rel] = { sig = sig, lmtime = a and a.modification or 0, lsize = a and a.size or 0 }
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
        local body, e, code = http.request(Vault.url(c.address, c.folder, rel), {
            headers = authHeaders(c.user, c.pass), timeout = Vault.TIMEOUT })
        if not body then note(rel, httpError("baixar", e, code)); return false end
        if not writeFile(abs(rel), body) then note(rel, "não deu para gravar no Kindle"); return false end
        record(rel, sig)
        res.down = res.down + 1
        return true
    end
    local function upload(rel, to_rel)
        to_rel = to_rel or rel
        local data = readAll(abs(rel))
        if not data then note(rel, "não deu para ler no Kindle"); return false end
        ensureRemoteDirs(to_rel)
        local body, e, code, headers = http.request(Vault.url(c.address, c.folder, to_rel), { method = "PUT",
            headers = authHeaders(c.user, c.pass, { ["Content-Type"] = "text/markdown; charset=utf-8" }),
            body = data, ok_codes = { 201, 204 }, timeout = Vault.TIMEOUT })
        if not body then note(to_rel, httpError("enviar", e, code)); return false end
        local etag = headers and (headers.etag or headers.ETag)
        local sig = etag and Vault.sig({ etag = etag }) or nil
        if not sig then
            -- sem ETag na resposta: pergunta a versão ao servidor
            local t = http.request(Vault.url(c.address, c.folder, to_rel), { method = "PROPFIND", accept = "application/xml",
                headers = authHeaders(c.user, c.pass, { Depth = "0", ["Content-Type"] = "application/xml; charset=utf-8" }),
                body = PROPFIND_BODY, timeout = Vault.TIMEOUT })
            local list = t and Vault.parsePropfind(t)
            sig = list and list[1] and Vault.sig(list[1]) or nil
        end
        if to_rel == rel then record(rel, sig) end
        res.up = res.up + 1
        return true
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
                    if os.remove(abs(rel)) then res.removed = res.removed + 1 end
                    known[rel] = nil
                else
                    upload(rel) -- novo no Kindle (ou mudou aqui depois de apagado lá)
                end
            elseif r and l then
                if not m then
                    -- os dois lados já tinham: iguais, só anota; diferentes, guarda os dois
                    local body = http.request(Vault.url(c.address, c.folder, rel), {
                        headers = authHeaders(c.user, c.pass), timeout = Vault.TIMEOUT })
                    if body and body == readAll(abs(rel)) then
                        record(rel, r.sig)
                    elseif body then
                        local alt = Vault.conflictName(rel, function(n) return remote[n] or loc[n] end)
                        if upload(rel, alt) then
                            if writeFile(abs(alt), readAll(abs(rel)) or "") then record(alt, nil) end
                            if writeFile(abs(rel), body) then record(rel, r.sig); res.down = res.down + 1 end
                            res.conflicts = res.conflicts + 1
                        end
                    else
                        note(rel, "não deu para comparar")
                    end
                elseif r_changed and l_changed then
                    local alt = Vault.conflictName(rel, function(n) return remote[n] or loc[n] end)
                    if upload(rel, alt) then
                        local mine = readAll(abs(rel))
                        if mine and writeFile(abs(alt), mine) then record(alt, nil) end
                        download(rel, r.sig)
                        res.conflicts = res.conflicts + 1
                    end
                elseif r_changed then
                    download(rel, r.sig)
                elseif l_changed then
                    upload(rel)
                end
            elseif m then
                known[rel] = nil -- sumiu dos dois lados
            end
        end)
        if not ok then note(rel, e) end
        local n = res.down + res.up + res.removed
        if n - ops >= Vault.SAVE_EVERY and c.manifest then
            ops = n
            man.key, man.files = key, known
            Vault.saveManifest(c.manifest, man)
        end
    end
    -- arquivos novos guardados sem versão do servidor (conflitos): a próxima conta como igual
    for rel, e in pairs(known) do
        if e.sig == nil and remote[rel] == nil then
            -- subiu agora; a próxima listagem traz a versão
            known[rel] = nil
        end
    end
    man.key, man.files = key, known
    if c.manifest then Vault.saveManifest(c.manifest, man) end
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
        bits[#bits + 1] = res.conflicts == 1 and "1 com as duas versões (Kindle)" or (res.conflicts .. " com as duas versões (Kindle)")
    end
    if #res.errors > 0 then bits[#bits + 1] = #res.errors == 1 and "1 erro" or (#res.errors .. " erros") end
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
    local body, err, code = http.request(Vault.url(c.address, c.folder, rel), {
        headers = authHeaders(c.user, c.pass), timeout = c.timeout or Vault.TIMEOUT })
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
    local body, err, code = http.request(Vault.url(c.address, c.folder, rel), { method = "DELETE",
        headers = authHeaders(c.user, c.pass), ok_codes = { 200, 202, 204, 404 }, timeout = c.timeout or Vault.TIMEOUT })
    if not body and code ~= 404 then return nil, httpError("excluir", err, code) end
    if dir then os.remove(dir .. "/" .. rel) end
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
