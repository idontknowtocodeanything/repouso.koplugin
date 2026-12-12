--[[--
Atualização do próprio plugin a partir do repositório no GitHub.

- check(): lê o `_meta.lua` do ramo principal e compara com a versão instalada.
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

function Updater.rawUrl(path)
    return string.format("https://raw.githubusercontent.com/%s/%s/%s", Updater.REPO, Updater.BRANCH, path)
end

--- Arquivos que fazem parte do plugin instalado.
function Updater.wanted(path)
    if path:match("^%.") or path:match("/%.") then return false end
    if path:match("^tests/") or path:match("^docs/") then return false end
    if path:match("^[%w_%-]+%.lua$") then return true end
    if path:match("^icons/[%w_%-]+%.svg$") then return true end
    if path:match("^exemplo/[%w_%-%.]+$") then return true end
    return path == "README.md"
end

--- Versão disponível no GitHub. Retorna (versão, erro).
function Updater.check(http)
    http = http or require("repouso_http")
    -- o parâmetro evita uma cópia antiga em cache
    local text, err = http.get(Updater.rawUrl("_meta.lua") .. "?t=" .. os.time())
    if not text then return nil, err end
    local v = Updater.parseVersion(text)
    if not v then return nil, "versão não encontrada" end
    return v
end

--- Lista de arquivos do plugin no ramo principal.
function Updater.fileList(http)
    http = http or require("repouso_http")
    local url = string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1", Updater.REPO, Updater.BRANCH)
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

--- Baixa e instala. Retorna (versão instalada, nº de arquivos) ou (nil, erro).
function Updater.install(http, dir, lfs)
    http = http or require("repouso_http")
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local files, err = Updater.fileList(http)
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
        local data, e = http.get(Updater.rawUrl(f))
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
    return version, #got
end

return Updater
