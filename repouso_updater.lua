--[[--
Atualização do próprio plugin a partir do repositório no GitHub.

- check(): lê o `_meta.lua` do commit atual do ramo principal e compara com a
  versão instalada.
- install(): baixa os arquivos do plugin (lista vinda da árvore do repositório),
  grava tudo numa pasta temporária e só então substitui os arquivos instalados.
  Testes, prévias e a configuração do GitHub não são baixados.

Os calendários e as configurações ficam fora da pasta do plugin
(`koreader/repouso/` e `settings/repouso.lua`) e não são tocados.
]]

local Updater = {
    REPO = "idontknowtocodeanything/repouso.koplugin",
    BRANCH = "main",
}

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")) or "."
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

local function writeFile(path, data)
    local f, err = io.open(path, "wb")
    if not f then return nil, err end
    f:write(data)
    f:close()
    return true
end

function Updater.installed(dir)
    return Updater.parseVersion(readFile((dir or PLUGIN_DIR) .. "/_meta.lua"))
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
    if path:match("^icons/[%w_%-]+%.svg$") then return true end
    if path:match("^exemplo/[%w_%-%.]+$") then return true end
    return path == "README.md" or path == "NOVIDADES.md"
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
    if more > 0 then out[#out + 1] = string.format("… e mais %d", more) end
    return table.concat(out, "\n")
end

--- Baixa o NOVIDADES.md do GitHub e devolve as novidades depois de `installed`
--- (a janela do aviso tem páginas: cabem todas, sem cortar os itens).
function Updater.changes(installed, http, ref)
    http = http or require("repouso_http")
    local text = http.get(ref and Updater.rawUrl("NOVIDADES.md", ref) or (Updater.rawUrl("NOVIDADES.md") .. "?t=" .. os.time()))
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

--- Lista de arquivos do plugin no ramo principal.
function Updater.fileList(http, ref)
    http = http or require("repouso_http")
    local url = string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1", Updater.REPO, ref or Updater.BRANCH)
    local text, err = http.get(url, "application/vnd.github+json")
    if not text then return nil, err end
    local data = http.decodeJSON(text)
    if type(data) ~= "table" or type(data.tree) ~= "table" then return nil, "resposta inválida do GitHub" end
    local files = {}
    for _, e in ipairs(data.tree) do
        if e.type == "blob" and type(e.path) == "string" and Updater.wanted(e.path) then
            table.insert(files, e.path)
        end
    end
    table.sort(files)
    return files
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
                elseif mode == "directory" and not sub and (name == "icons" or name == "exemplo") then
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
Updater._rmTree = rmTree

--- Copia os arquivos `files` de `from` para `to` (main.lua por último).
--- Arquivos .lua que não compilam param a cópia antes de mexer em `to`.
local function copyFiles(lfs, files, from, to, check)
    local list = {}
    for _, f in ipairs(files) do list[#list + 1] = f end
    table.sort(list, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    if check then
        for _, f in ipairs(list) do
            local data = readFile(from .. "/" .. f)
            if not data then return nil, f .. ": não encontrado" end
            if f:match("%.lua$") and loadstring and not loadstring(data, f) then return nil, f .. ": arquivo inválido" end
        end
    end
    for _, f in ipairs(list) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, to .. "/" .. sub) end
        local data = readFile(from .. "/" .. f)
        if not data then return nil, f .. ": não encontrado" end
        local ok, we = writeFile(to .. "/" .. f, data)
        if not ok then return nil, f .. ": " .. tostring(we) end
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
    local n, err = copyFiles(lfs, files, dir, tmp, false)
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
        if f:match("%.lua$") and loadstring and not loadstring(data, f) then return nil, f .. ": arquivo inválido" end
    end
    local swap = dir .. "/" .. Updater.BACKUP .. ".voltar"
    rmTree(lfs, swap)
    local okr, rerr = os.rename(saved, swap)
    if not okr then return nil, tostring(rerr) end
    -- a atual vira a "anterior"; se não der, desfaz e para
    local okb, berr = Updater.backup(dir, lfs)
    if not okb then os.rename(swap, saved); return nil, "não deu para guardar a versão atual: " .. tostring(berr) end
    local n, cerr = copyFiles(lfs, files, swap, dir, false)
    rmTree(lfs, swap)
    if not n then return nil, cerr end
    return version, n
end

--- Baixa e instala. Retorna (versão instalada, nº de arquivos) ou (nil, erro).
function Updater.install(http, dir, lfs)
    http = http or require("repouso_http")
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    -- tudo do mesmo commit: lista e arquivos nunca de versões diferentes
    local ref = Updater.headSha(http)
    local files, err = Updater.fileList(http, ref)
    if not files then return nil, err end
    local has_meta, has_main = false, false
    for _, f in ipairs(files) do
        if f == "_meta.lua" then has_meta = true end
        if f == "main.lua" then has_main = true end
    end
    if not (has_meta and has_main) then return nil, "o repositório não parece conter o plugin" end

    -- 1) baixa tudo para uma pasta temporária
    local tmp = dir .. "/.update"
    mkdirs(lfs, tmp)
    local got = {}
    for _, f in ipairs(files) do
        local data, e = http.get(Updater.rawUrl(f, ref))
        if not data then return nil, f .. ": " .. tostring(e) end
        if f:match("%.lua$") and loadstring and not loadstring(data, f) then
            return nil, f .. ": arquivo inválido"
        end
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, tmp .. "/" .. sub) end
        local ok, we = writeFile(tmp .. "/" .. f, data)
        if not ok then return nil, tostring(we) end
        got[#got + 1] = f
    end
    local version = Updater.parseVersion(readFile(tmp .. "/_meta.lua"))
    if not version then return nil, "_meta.lua baixado sem versão" end
    -- guarda a versão atual para poder voltar (se falhar, instala mesmo assim)
    pcall(Updater.backup, dir, lfs)

    -- 2) substitui os arquivos instalados (main.lua por último)
    table.sort(got, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    for _, f in ipairs(got) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, dir .. "/" .. sub) end
        local data = readFile(tmp .. "/" .. f)
        local ok, we = writeFile(dir .. "/" .. f, data)
        if not ok then return nil, f .. ": " .. tostring(we) end
        os.remove(tmp .. "/" .. f)
    end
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
    return version, #got
end

return Updater
