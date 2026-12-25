--[[--
Atualização do próprio plugin a partir do repositório no GitHub.

- check(): lê o `_meta.lua` do commit atual do ramo principal e compara com a
  versão instalada.
- install(): baixa os arquivos do plugin que mudaram (lista vinda da árvore do
  repositório), grava tudo numa pasta temporária e só então substitui os instalados.
  Testes, prévias e a configuração do GitHub não são baixados.

Os calendários e as configurações ficam fora da pasta do plugin
(`koreader/repouso/` e `settings/repouso.lua`) e não são tocados.
]]

local Updater = {
    REPO = "idontknowtocodeanything/repouso.koplugin",
    BRANCH = "main",
    READY = ".pronto", -- marca em .update: tudo baixado, a troca pode começar
}

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."
Updater.PLUGIN_DIR = PLUGIN_DIR

--- Versão declarada num texto de `_meta.lua` ("2.2.0").
function Updater.parseVersion(text)
    if type(text) ~= "string" then return nil end
    return text:match('version%s*=%s*"([%d%.]+)"')
end

--- Compara "2.10.0" com "2.9.1": -1, 0 ou 1.
function Updater.compare(a, b)
    local function parts(v)
        local t = {}
        for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
        return t
    end
    local pa, pb = parts(a), parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

--- 6.6.1: na troca dos arquivos do plugin, cada um vai para o cartão antes de
--- trocar o nome, e as pastas no fim (ver Safe.syncFile). As pastas são as que
--- têm `files` (caminhos relativos a `dir`).
function Updater.flush(dir, files)
    local dirs = { [dir] = true }
    for _, f in ipairs(files or {}) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then dirs[dir .. "/" .. sub] = true end
    end
    local ok, n = pcall(function() return require("repouso_safe").syncDirs(dirs) end)
    return ok and n or 0
end

--- 5.4.1: grava num arquivo ao lado e troca pelo nome certo (os.rename é
--- atômico na mesma pasta). Se o KOReader cair no meio, o arquivo antigo
--- continua inteiro, nunca fica cortado.
--- 6.6.1: `durable`: grava no cartão antes de trocar o nome (ver Updater.flush).
local function writeFile(path, data, durable)
    local tmp = path .. ".novo"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    local okw, werr = f:write(data)
    local Safe = durable and require("repouso_safe")
    if okw and Safe and Safe.syncFile then okw = Safe.syncFile(f) end
    local okc = f:close()
    if not okw or not okc then os.remove(tmp); return nil, tostring(werr or "falha ao gravar") end
    local ok, rerr = os.rename(tmp, path)
    if not ok then os.remove(tmp); return nil, tostring(rerr) end
    return true
end

--- 7.28: a do plugin aberto fica na memória até a próxima troca de arquivos (applyStaged).
local version_read
function Updater.installed(dir)
    if dir and dir ~= PLUGIN_DIR then return Updater.parseVersion(readFile(dir .. "/_meta.lua")) end
    version_read = version_read or Updater.parseVersion(readFile(PLUGIN_DIR .. "/_meta.lua"))
    return version_read
end

--- Endereço de um arquivo no GitHub. `ref`: o commit (padrão: o ramo principal).
--- Pelo commit o endereço nunca muda, e o cache do GitHub não mistura versões.
function Updater.rawUrl(path, ref)
    return string.format("https://raw.githubusercontent.com/%s/%s/%s", Updater.REPO, ref or Updater.BRANCH, path)
end

--- Commit atual do ramo principal (40 caracteres hexadecimais) ou (nil, erro).
--- O cache do raw.githubusercontent.com leva até 5 min para ver uma versão
--- nova e ignora "?t=": baixar pelo commit garante arquivos todos da mesma versão.
function Updater.headSha(http)
    http = http or require("repouso_http")
    local url = string.format("https://api.github.com/repos/%s/commits/%s", Updater.REPO, Updater.BRANCH)
    local text, err = http.get(url, "application/vnd.github.sha")
    local sha = type(text) == "string" and text:match("^%s*(%x+)%s*$")
    if sha and #sha == 40 then return sha:lower() end
    return nil, err or "commit não encontrado"
end

--- Arquivos que fazem parte do plugin instalado.
function Updater.wanted(path)
    if path:match("^%.") or path:match("/%.") then return false end
    if path:match("^tests/") or path:match("^docs/") then return false end
    if path:match("^[%w_%-]+%.lua$") then return true end
    if path:match("^lib/[%w_%-]+%.lua$") then return true end -- 7.22.1
    if path:match("^icons/[%w_%-]+%.svg$") then return true end
    -- 7.6.1: o cartão do Repouso para o Bookshelf
    if path:match("^bookshelf_modules/[%w_%-]+%.lua$") then return true end
    if path:match("^exemplo/[%w_%-%.]+$") then return true end
    return path == "README.md" or path == "NOVIDADES.md" or path == "LICENSE"
end

--- Novidades das versões depois de `installed`, a partir de um NOVIDADES.md
--- ("## 3.0.0" seguido de itens "- ..."). Texto curto (até `max_items`) ou nil.
--- Corta um item longo numa palavra inteira, sem partir letras acentuadas.
function Updater.shorten(item, max_len)
    if not max_len or max_len <= 0 or #item <= max_len then return item end
    local cut = item:sub(1, max_len)
    cut = cut:gsub("[\192-\255][\128-\191]*$", "") -- caractere UTF-8 incompleto no fim
    local at_word = cut:match("^(.*%S)%s+%S*$")
    if at_word and #at_word >= max_len * 0.6 then cut = at_word end
    cut = cut:gsub("[%s,;:%.%-–(]+$", "")
    return cut .. "…"
end

function Updater.changesSince(text, installed, max_items, max_len)
    if type(text) ~= "string" then return nil end
    max_items = max_items or 12
    max_len = max_len or 160
    local out, n, current, more = {}, 0, nil, 0
    for line in text:gmatch("[^\n]+") do
        local v = line:match("^##%s*v?([%d%.]+)")
        if v then
            current = Updater.compare(v, installed) > 0 and v or nil
            if current then out[#out + 1] = "Versão " .. v .. ":" end
        elseif current then
            local item = line:match("^%s*[-*]%s+(.+)")
            if item then
                if n < max_items then
                    item = item:gsub("`", ""):gsub("%*%*", "") -- sem marcas de Markdown na tela
                    out[#out + 1] = "• " .. Updater.shorten(item, max_len)
                    n = n + 1
                else
                    more = more + 1
                end
            end
        end
    end
    if n == 0 then return nil end
    if more > 0 then out[#out + 1] = string.format(require("repouso_i18n").T("… e mais %d"), more) end
    return table.concat(out, "\n")
end

--- Baixa o NOVIDADES.md do GitHub e devolve as novidades depois de `installed`
--- (a janela do aviso tem páginas: cabem todas, sem cortar os itens).
function Updater.changes(installed, http, ref)
    http = http or require("repouso_http")
    local text = http.get(
        ref and Updater.rawUrl("NOVIDADES.md", ref) or (Updater.rawUrl("NOVIDADES.md") .. "?t=" .. os.time())
    )
    return Updater.changesSince(text, installed, 40, 0)
end

--- Novidades da versão instalada (NOVIDADES.md local), para o menu.
function Updater.localChanges()
    return readFile(PLUGIN_DIR .. "/NOVIDADES.md")
end

--- Versão disponível no GitHub. Retorna (versão, erro, commit).
--- Pelo commit atual (sempre fresco); se a API do GitHub não responder, pelo ramo.
function Updater.check(http)
    http = http or require("repouso_http")
    local sha = Updater.headSha(http)
    local text, err
    if sha then text, err = http.get(Updater.rawUrl("_meta.lua", sha)) end
    if not text then
        sha = nil
        text, err = http.get(Updater.rawUrl("_meta.lua") .. "?t=" .. os.time())
    end
    if not text then return nil, err end
    local v = Updater.parseVersion(text)
    if not v then return nil, "versão não encontrada" end
    return v, nil, sha
end

--- 7.30: o `sha` que a árvore do GitHub dá a um arquivo (o do git), ou nil: sem
--- o ffi/sha2 do KOReader, ou com um que não faz a conta certa.
local EMPTY_SHA = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391" -- o de um arquivo vazio
function Updater.blobSha(data)
    local ok, sum = pcall(function() return require("ffi/sha2").sha1("blob " .. #data .. "\0" .. data) end)
    return ok and type(sum) == "string" and sum:lower() or nil
end

--- `path` tem o conteúdo que a árvore diz? (o tamanho primeiro: evita ler)
local function matches(lfs, path, blob)
    if not blob or lfs.attributes(path, "size") ~= blob.size then return false end
    local data = readFile(path)
    return data ~= nil and Updater.blobSha(data) == blob.sha
end

--- Lista de arquivos do plugin no ramo principal. 7.30: o 3º valor é o sha e o
--- tamanho de cada um, ou nil se a árvore veio cortada ou sem eles.
function Updater.fileList(http, ref)
    http = http or require("repouso_http")
    local url =
        string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1", Updater.REPO, ref or Updater.BRANCH)
    local text, err = http.get(url, "application/vnd.github+json")
    if not text then return nil, err end
    local data = http.decodeJSON(text)
    if type(data) ~= "table" or type(data.tree) ~= "table" then return nil, "resposta inválida do GitHub" end
    local files, blobs = {}, data.truncated ~= true and {} or nil
    for _, e in ipairs(data.tree) do
        if e.type == "blob" and type(e.path) == "string" and Updater.wanted(e.path) then
            table.insert(files, e.path)
            local sha = type(e.sha) == "string" and e.sha:match("^%x+$")
            if sha and #sha == 40 and tonumber(e.size) then
                if blobs then blobs[e.path] = { sha = sha:lower(), size = tonumber(e.size) } end
            else
                blobs = nil
            end
        end
    end
    table.sort(files)
    return files, nil, blobs
end

--- 7.22: arquivos da versão instalada que não estão no Kindle (uma versão
--- antiga atualizada não trazia as pastas novas). Só quando a do GitHub é a
--- mesma; nil: não deu para saber.
function Updater.missing(http, dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local remote, _, sha = Updater.check(http)
    if not (remote and sha and remote == Updater.installed(dir)) then return nil end
    local files = Updater.fileList(http, sha)
    if not files then return nil end
    local have, out = {}, {}
    for _, f in ipairs(Updater.localFiles(dir, lfs)) do have[f] = true end
    for _, f in ipairs(files) do if not have[f] then out[#out + 1] = f end end
    return out
end

local function mkdirs(lfs, path)
    local acc = ""
    for part in path:gmatch("[^/]+") do
        acc = acc == "" and (path:sub(1, 1) == "/" and "/" .. part or part) or (acc .. "/" .. part)
        if not lfs.attributes(acc, "mode") then lfs.mkdir(acc) end
    end
end

---------------------------------------------------------------------------
-- 5.2: versão anterior. Antes de instalar, os arquivos atuais vão para
-- `.anterior` (pasta oculta: o KOReader não carrega). "Voltar à versão
-- anterior" troca as duas de lugar, e dá para voltar de novo.
---------------------------------------------------------------------------
Updater.BACKUP = ".anterior"

--- Arquivos do plugin que estão instalados em `dir` (mesmas regras do download).
function Updater.localFiles(dir, lfs)
    local out = {}
    local function scan(sub)
        local base = sub and (dir .. "/" .. sub) or dir
        local ok, iter, state = pcall(lfs.dir, base)
        if not ok then return end
        for name in iter, state do
            if name ~= "." and name ~= ".." then
                local rel = sub and (sub .. "/" .. name) or name
                local mode = lfs.attributes(base .. "/" .. name, "mode")
                if mode == "file" and Updater.wanted(rel) then
                    out[#out + 1] = rel
                elseif
                    mode == "directory"
                    and not sub
                    and (name == "lib" or name == "icons" or name == "exemplo" or name == "bookshelf_modules")
                then
                    scan(name)
                end
            end
        end
    end
    scan(nil)
    table.sort(out)
    return out
end

local function rmTree(lfs, path)
    if lfs.attributes(path, "mode") ~= "directory" then os.remove(path); return end
    for name in lfs.dir(path) do
        if name ~= "." and name ~= ".." then rmTree(lfs, path .. "/" .. name) end
    end
    pcall(lfs.rmdir, path)
end

--- Apaga a pasta temporária: a marca e o main.lua primeiro. Interrompida com
--- o main.lua lá e o _meta.lua já fora, pareceria uma troca começada
--- (ver finishPending) e o resto de um download seria instalado.
local function dropStaged(lfs, tmp)
    os.remove(tmp .. "/" .. Updater.READY)
    os.remove(tmp .. "/main.lua")
    rmTree(lfs, tmp)
end

--- Copia os arquivos `files` de `from` para `to` (main.lua por último).
local function copyFiles(lfs, files, from, to)
    local list = {}
    for _, f in ipairs(files) do list[#list + 1] = f end
    table.sort(list, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    for _, f in ipairs(list) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, to .. "/" .. sub) end
        local data = readFile(from .. "/" .. f)
        if not data then return nil, f .. ": não encontrado" end
        -- 6.6.1: igual ao que já está lá: não grava de novo
        if readFile(to .. "/" .. f) ~= data then
            local ok, we = writeFile(to .. "/" .. f, data)
            if not ok then return nil, f .. ": " .. tostring(we) end
        end
    end
    return #list
end

--- Guarda a versão instalada em `.anterior` (substitui a cópia antiga só
--- depois que a nova ficou completa).
function Updater.backup(dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local files = Updater.localFiles(dir, lfs)
    local has_main = false
    for _, f in ipairs(files) do if f == "main.lua" then has_main = true end end
    if not has_main then return nil, "nada instalado para guardar" end
    local tmp = dir .. "/" .. Updater.BACKUP .. ".novo"
    rmTree(lfs, tmp)
    mkdirs(lfs, tmp)
    local n, err = copyFiles(lfs, files, dir, tmp)
    if not n then rmTree(lfs, tmp); return nil, err end
    local final = dir .. "/" .. Updater.BACKUP
    rmTree(lfs, final)
    local ok, rerr = os.rename(tmp, final)
    if not ok then rmTree(lfs, tmp); return nil, tostring(rerr) end
    return n
end

--- Versão guardada em `.anterior`, ou nil.
function Updater.backupVersion(dir)
    return Updater.parseVersion(readFile((dir or PLUGIN_DIR) .. "/" .. Updater.BACKUP .. "/_meta.lua"))
end

--- Volta à versão guardada. A atual vai para `.anterior` (dá para voltar
--- de novo). Retorna (versão restaurada, nº de arquivos) ou (nil, erro).
function Updater.restore(dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local saved = dir .. "/" .. Updater.BACKUP
    local version = Updater.backupVersion(dir)
    if not version then return nil, "não há versão anterior guardada" end
    local files = Updater.localFiles(saved, lfs)
    local has_main = false
    for _, f in ipairs(files) do if f == "main.lua" then has_main = true end end
    if not has_main then return nil, "a cópia guardada está incompleta" end
    -- confere a cópia antes de mexer em qualquer coisa
    for _, f in ipairs(files) do
        local data = readFile(saved .. "/" .. f)
        if not data then return nil, f .. ": não encontrado" end
        if f:match("%.lua$") and loadstring and not (data:find("%S") and loadstring(data, f)) then
            return nil, f .. ": arquivo inválido"
        end
    end
    -- 7.18: pela mesma troca da atualização (.update e a marca): interrompida,
    -- a próxima abertura termina, em vez de ficar metade de cada versão
    local swap = dir .. "/.update"
    dropStaged(lfs, swap)
    local okr, rerr = os.rename(saved, swap)
    if not okr then return nil, tostring(rerr) end
    -- a atual vira a "anterior"; se não der, desfaz e para
    local okb, berr = Updater.backup(dir, lfs)
    if not okb then os.rename(swap, saved); return nil, "não deu para guardar a versão atual: " .. tostring(berr) end
    local current = Updater.localFiles(dir, lfs)
    if not writeFile(swap .. "/" .. Updater.READY, table.concat(files, "\n"), true) then
        rmTree(lfs, saved)
        os.rename(swap, saved)
        return nil, "não consegui gravar na pasta do plugin"
    end
    local okc, n = Updater.applyStaged(dir, lfs, files)
    if not okc then return nil, n end
    -- 7.2: módulos que só a versão atual tinha saem da pasta (seguem
    -- guardados em `.anterior`); só arquivos do próprio plugin
    local keep = {}
    for _, f in ipairs(files) do keep[f] = true end
    for _, f in ipairs(current) do
        if
            not keep[f]
            and (
                f:match("^repouso_[%w_]+%.lua$")
                or f:match("^lib/repouso_[%w_]+%.lua$")
                or f:match("^icons/[%w_%-]+%.svg$")
                or f:match("^bookshelf_modules/[%w_%-]+%.lua$")
            )
        then
            os.remove(dir .. "/" .. f)
        end
    end
    pcall(lfs.rmdir, dir .. "/lib") -- vazia, se a versão guardada não a usa
    return version, n
end

---------------------------------------------------------------------------
-- 7.30: GitHub ocupado (429, 5xx) ou conexão que caiu: até 3 tentativas por
-- pedido, com espera, e no máximo RETRY_TOTAL segundos perdidos ao todo.
---------------------------------------------------------------------------
Updater.TRIES, Updater.WAITS, Updater.RETRY_TOTAL = 3, { 5, 15 }, 90
Updater.LOCKED = "Kindle bloqueado"
local BAD_DATA = "conteúdo diferente do esperado"

function Updater.sleep(secs)
    local ok, fu = pcall(require, "ffi/util")
    if ok and type(fu) == "table" and fu.sleep then fu.sleep(secs) else require("socket").sleep(secs) end
end

--- Vale tentar de novo? Um certificado recusado ou um 404 não mudam em segundos.
local function transient(err, code)
    err = tostring(err)
    code = tonumber(code) or tonumber(err:match("HTTP (%d+)"))
    if code then return code == 429 or code >= 500 end
    local Http = require("repouso_http")
    return not (err:find("ertificad", 1, true) or err == Http.TOO_BIG or err == Http.REFUSED)
end

--- `Retry-After` em segundos (a forma com data não é usada).
local function retryAfter(headers)
    for k, v in pairs(type(headers) == "table" and headers or {}) do
        if tostring(k):lower() == "retry-after" then return tonumber(v) end
    end
end

--- O `http` com novas tentativas. `opts`: sleep(s), stop() (parar agora?),
--- waiting(on, busy) (começou ou terminou uma espera; busy: é o GitHub).
--- get(url, accept, good): good(corpo) = false: chegou estragado.
local function patient(http, opts)
    local spent = 0
    local function get(url, accept, good)
        local waited, err, code, headers
        local function done(...)
            if waited and opts.waiting then pcall(opts.waiting, false) end
            return ...
        end
        for try = 1, Updater.TRIES do
            if opts.stop and opts.stop() then return done(nil, Updater.LOCKED) end
            local t0 = os.time()
            local data
            data, err, code, headers = http.get(url, accept)
            if data and (not good or good(data)) then return done(data) end
            if data then err, code, headers = BAD_DATA, nil, nil end
            spent = spent + math.max(0, os.time() - t0)
            local wait = math.max(1, retryAfter(headers) or Updater.WAITS[try] or 15)
            -- o GitHub pediu mais do que dá para esperar: insistir antes só piora
            if try == Updater.TRIES or not transient(err, code) or spent + wait > Updater.RETRY_TOTAL then break end
            waited, spent = true, spent + wait
            if opts.waiting then pcall(opts.waiting, true, tostring(code or err):find("%d%d%d") ~= nil) end
            ;(opts.sleep or Updater.sleep)(wait)
        end
        return done(nil, err, code, headers)
    end
    return { get = get, decodeJSON = http.decodeJSON }
end

--- O que uma tentativa interrompida deixou em `.update`: fica só o que tem o
--- hash certo. O _meta.lua nunca sai antes do main.lua (ver finishPending).
--- Devolve { caminho → true } do que serve.
local function keepStaged(lfs, tmp, need, blobs)
    os.remove(tmp .. "/" .. Updater.READY)
    local kept = {}
    if not matches(lfs, tmp .. "/_meta.lua", blobs["_meta.lua"]) then os.remove(tmp .. "/main.lua") end
    local function walk(rel)
        local names = {}
        for name in lfs.dir(tmp .. rel) do if name ~= "." and name ~= ".." then names[#names + 1] = name end end
        for _, name in ipairs(names) do
            local r = rel .. "/" .. name
            local path = r:sub(2)
            if lfs.attributes(tmp .. r, "mode") == "directory" then
                walk(r)
                pcall(lfs.rmdir, tmp .. r) -- só sai se ficou vazia
            elseif need[path] and matches(lfs, tmp .. r, blobs[path]) then
                kept[path] = true
            elseif path ~= "_meta.lua" then
                os.remove(tmp .. r)
            end
        end
    end
    if lfs.attributes(tmp, "mode") == "directory" then walk("") end
    return kept
end

--- Baixa e instala. Retorna (versão instalada, nº de arquivos) ou (nil, erro,
--- nº de arquivos já baixados que a próxima tentativa aproveita).
--- 7.30: com o sha de cada arquivo na árvore, baixa só os que faltam ou estão
--- diferentes, e confere o que chegou; sem ele, baixa todos. `opts`: ver patient.
function Updater.install(http, dir, lfs, opts)
    opts = opts or {}
    http = patient(http or require("repouso_http"), opts)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local tmp = dir .. "/.update"
    -- uma troca que parou no meio (cartão cheio) termina antes: sem a marca dela,
    -- ficariam arquivos de duas versões
    if lfs.attributes(tmp .. "/" .. Updater.READY, "mode") == "file" then
        local n, perr = Updater.finishPending(dir, lfs)
        if not n and perr then return nil, perr end
    end
    -- tudo do mesmo commit: lista e arquivos nunca de versões diferentes
    local ref = Updater.headSha(http)
    local files, err, blobs = Updater.fileList(http, ref)
    if not files then return nil, err end
    local has_meta, has_main = false, false
    for _, f in ipairs(files) do
        if f == "_meta.lua" then has_meta = true end
        if f == "main.lua" then has_main = true end
    end
    if not (has_meta and has_main) then return nil, "o repositório não parece conter o plugin" end
    if blobs and Updater.blobSha("") ~= EMPTY_SHA then blobs = nil end

    -- 1) baixa para uma pasta temporária (os arquivos instalados não são tocados)
    local need, list = {}, {}
    for i, f in ipairs(files) do
        if not blobs or f == "_meta.lua" or not matches(lfs, dir .. "/" .. f, blobs[f]) then
            need[f] = true
            list[#list + 1] = f
        end
        if i % 16 == 0 then collectgarbage("collect") end
    end
    -- o _meta.lua primeiro e o main.lua por último: ver finishPending
    local function rank(f) return f == "_meta.lua" and 0 or f == "main.lua" and 2 or 1 end
    table.sort(list, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        return a < b
    end)
    local kept = {}
    if blobs then kept = keepStaged(lfs, tmp, need, blobs) else dropStaged(lfs, tmp) end
    mkdirs(lfs, tmp)
    local got = {}
    local function fail(why) return nil, why, blobs and #got or 0 end
    for i, f in ipairs(list) do
        if not kept[f] then
            local blob = blobs and blobs[f]
            local data, e = http.get(Updater.rawUrl(f, ref), nil,
                blob and function(d) return #d == blob.size and Updater.blobSha(d) == blob.sha end)
            if not data then return fail(f .. ": " .. tostring(e)) end
            if f:match("%.lua$") and loadstring and not (data:find("%S") and loadstring(data, f)) then
                return fail(f .. ": arquivo inválido")
            end
            local sub = f:match("^(.*)/[^/]+$")
            if sub then mkdirs(lfs, tmp .. "/" .. sub) end
            -- no cartão já aqui: a marca só vale se o que ela promete está gravado
            local ok, we = writeFile(tmp .. "/" .. f, data, true)
            if not ok or lfs.attributes(tmp .. "/" .. f, "size") ~= #data then
                dropStaged(lfs, tmp) -- cartão cheio: não segura o espaço
                return nil, "não consegui gravar " .. f .. ": " .. tostring(we)
            end
            -- 5.4.1: cada download (HTTPS) deixa lixo na memória; no Kindle,
            -- dezenas seguidas sem recolher podiam fechar o KOReader
            data = nil -- luacheck: ignore
            if i % 4 == 0 then collectgarbage("collect") else collectgarbage("step", 0) end
        end
        got[#got + 1] = f
    end
    collectgarbage("collect")
    local version = Updater.parseVersion(readFile(tmp .. "/_meta.lua"))
    if not version then return nil, "_meta.lua baixado sem versão" end
    if opts.stop and opts.stop() then return fail(Updater.LOCKED) end
    -- guarda a versão atual para poder voltar (se falhar, instala mesmo assim).
    -- 7.30: a mesma versão por cima não toma o lugar da anterior guardada
    local saved = Updater.backupVersion(dir)
    if not saved or saved == version or Updater.installed(dir) ~= version then pcall(Updater.backup, dir, lfs) end

    -- 2) marca "tudo baixado": se o KOReader cair durante a troca, a próxima
    --    abertura termina a troca (Updater.finishPending) em vez de deixar
    --    arquivos de duas versões misturados
    Updater.flush(tmp, got)
    local okr = writeFile(tmp .. "/" .. Updater.READY, table.concat(got, "\n"), true)
    if not okr then
        dropStaged(lfs, tmp)
        return nil, "não consegui gravar na pasta do plugin"
    end
    local ok, n_or_err = Updater.applyStaged(dir, lfs, got)
    if not ok then return nil, n_or_err end
    return version, #got
end

--- 7.30: uma troca começou e não terminou? (termina ao abrir o KOReader)
function Updater.halfway(dir, lfs)
    lfs = lfs or require("libs/libkoreader-lfs")
    return lfs.attributes((dir or PLUGIN_DIR) .. "/.update/" .. Updater.READY, "mode") == "file"
end

--- Troca os arquivos instalados pelos de `.update` (main.lua por último) e
--- apaga a pasta temporária. `got`: lista dos arquivos a trocar.
--- Devolve (true, nº de arquivos, nº que mudaram de fato).
function Updater.applyStaged(dir, lfs, got)
    version_read = nil
    local tmp = dir .. "/.update"
    table.sort(got, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    local changed = 0
    for _, f in ipairs(got) do
        local data = readFile(tmp .. "/" .. f)
        if data then
            -- 6.6.1: um arquivo igual ao instalado não é gravado de novo
            -- (menos escrita no cartão; a troca termina mais depressa)
            if readFile(dir .. "/" .. f) ~= data then
                local sub = f:match("^(.*)/[^/]+$")
                if sub then mkdirs(lfs, dir .. "/" .. sub) end
                local ok, we = writeFile(dir .. "/" .. f, data, true)
                if not ok then return nil, f .. ": " .. tostring(we) end
                changed = changed + 1
            end
        end
    end
    -- os baixados só saem depois que as pastas do plugin estão no cartão
    Updater.flush(dir, got)
    for _, f in ipairs(got) do os.remove(tmp .. "/" .. f) end
    os.remove(tmp .. "/" .. Updater.READY)
    Updater.cleanTmp(dir, lfs, got)
    return true, #got, changed
end

function Updater.cleanTmp(dir, lfs, got)
    local tmp = dir .. "/.update"
    -- apaga a pasta temporária (as subpastas primeiro)
    local dirs = {}
    for _, f in ipairs(got) do
        local sub = f:match("^(.*)/[^/]+$")
        while sub do
            dirs[sub] = true
            sub = sub:match("^(.*)/[^/]+$")
        end
    end
    local list = {}
    for d in pairs(dirs) do list[#list + 1] = d end
    table.sort(list, function(a, b) return #a > #b end)
    for _, d in ipairs(list) do pcall(lfs.rmdir, tmp .. "/" .. d) end
    pcall(lfs.rmdir, tmp)
end

--- 7.10.2: arquivos que saíram do plugin. A atualização só troca e cria: sem
--- isto, o cartão da vida continuaria aparecendo no Bookshelf.
Updater.RETIRED = { "repouso_lifecal.lua", "repouso_view_life.lua", "bookshelf_modules/repouso_life.lua",
    "repouso_games_ui.lua", "repouso_sudoku.lua", "repouso_schulte.lua", "repouso_ri.lua", -- 7.16 (os jogos voltaram na 7.23, em lib/)
    "lib/repouso_gamecat.lua", "lib/repouso_gamecat_ui.lua", "lib/repouso_gamestore.lua", "lib/repouso_graph.lua",
    "lib/repouso_query.lua", "lib/repouso_query_base.lua", "lib/repouso_handnote_layers.lua", -- 7.31
    "icons/hn_barra.svg" } -- 7.22: saiu na 7.21, ficou nos Kindles
function Updater.removeRetired(dir)
    for _, f in ipairs(Updater.RETIRED) do os.remove((dir or PLUGIN_DIR) .. "/" .. f) end
end

--- 5.4.1: termina uma troca de arquivos interrompida (o KOReader caiu no
--- meio da atualização). Roda ao carregar o plugin. Só age quando a troca já
--- tinha começado:
--- - marca `.update/.pronto` (5.4.1 em diante): tudo foi baixado e conferido;
--- - sem a marca (atualização feita pela 5.3.1 ou anterior): `main.lua` ainda
---   em `.update` e `_meta.lua` não (ele é dos primeiros a ser trocados e o
---   main.lua o último). Numa queda durante o download, `_meta.lua` ainda está
---   lá e nada é feito: os arquivos instalados não foram tocados.
--- Todo .lua que falta trocar precisa compilar. Devolve quantos trocou, ou nil
--- (e o erro, se a troca parou no meio).
function Updater.finishPending(dir, lfs)
    dir = dir or PLUGIN_DIR
    local tmp = dir .. "/.update"
    local has = function(f) local h = io.open(tmp .. "/" .. f, "rb"); if h then h:close(); return true end end
    local marked = has(Updater.READY)
    if not marked and not (has("main.lua") and not has("_meta.lua")) then return nil end
    lfs = lfs or require("libs/libkoreader-lfs")
    local files = {}
    local function walk(rel)
        local path = rel == "" and tmp or (tmp .. "/" .. rel)
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." and name ~= Updater.READY and not name:match("%.novo$") then
                local r = rel == "" and name or (rel .. "/" .. name)
                local mode = lfs.attributes(tmp .. "/" .. r, "mode")
                if mode == "directory" then walk(r) elseif mode == "file" then files[#files + 1] = r end
            end
        end
    end
    walk("")
    for _, f in ipairs(files) do
        if f:match("%.lua$") and loadstring then
            local data = readFile(tmp .. "/" .. f)
            -- vazio também compila: é um arquivo que não chegou ao cartão
            if not (data and data:find("%S") and loadstring(data, f)) then return nil end
        end
    end
    local ok, err = Updater.applyStaged(dir, lfs, files)
    if not ok then return nil, err end
    return #files
end

--- 7.22.1: os módulos passaram da raiz para lib/. Os da arrumação que o main.lua
--- instalado não usa saem (o main.lua é o último a ser trocado: vale o que ele
--- diz). O repouso_updater.lua por último: interrompida, a próxima termina.
function Updater.tidy(dir, lfs)
    dir = dir or PLUGIN_DIR
    if not (readFile(dir .. "/repouso_updater.lua") and readFile(dir .. "/lib/repouso_updater.lua")) then return 0 end
    local main = readFile(dir .. "/main.lua")
    if not main or not main:find("%S") then return 0 end
    lfs = lfs or require("libs/libkoreader-lfs")
    local base = main:find("carregar.lua", 1, true) and dir or (dir .. "/lib")
    local names = {}
    for name in lfs.dir(base) do
        if name:match("^repouso_[%w_]+%.lua$") and name ~= "repouso_updater.lua" then names[#names + 1] = name end
    end
    names[#names + 1] = "repouso_updater.lua"
    for _, name in ipairs(names) do os.remove(base .. "/" .. name) end
    if base ~= dir then pcall(lfs.rmdir, base) end
    return #names
end

-- ao carregar (antes do resto do plugin usar os arquivos): termina uma troca
-- interrompida; um erro aqui nunca impede o plugin de abrir
do
    pcall(Updater.removeRetired)
    local ok, n = pcall(Updater.finishPending)
    if ok and n then Updater.finished_pending = n end
    pcall(Updater.tidy)
end

return Updater
