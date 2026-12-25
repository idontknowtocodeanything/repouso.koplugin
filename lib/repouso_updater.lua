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

--- Lista de arquivos do plugin no ramo principal.
function Updater.fileList(http, ref)
    http = http or require("repouso_http")
    local url =
        string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1", Updater.REPO, ref or Updater.BRANCH)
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

    -- 1) baixa tudo para uma pasta temporária (uma tentativa anterior
    --    interrompida é descartada: os arquivos instalados não foram tocados)
    local tmp = dir .. "/.update"
    dropStaged(lfs, tmp)
    mkdirs(lfs, tmp)
    local got = {}
    for i, f in ipairs(files) do
        local data, e = http.get(Updater.rawUrl(f, ref))
        if not data then return nil, f .. ": " .. tostring(e) end
        if f:match("%.lua$") and loadstring and not (data:find("%S") and loadstring(data, f)) then
            return nil, f .. ": arquivo inválido"
        end
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, tmp .. "/" .. sub) end
        -- no cartão já aqui: a marca só vale se o que ela promete está gravado
        local ok, we = writeFile(tmp .. "/" .. f, data, true)
        if not ok then return nil, tostring(we) end
        got[#got + 1] = f
        -- 5.4.1: cada download (HTTPS) deixa lixo na memória; no Kindle,
        -- dezenas seguidas sem recolher podiam fechar o KOReader
        data = nil -- luacheck: ignore
        if i % 4 == 0 then collectgarbage("collect") else collectgarbage("step", 0) end
    end
    collectgarbage("collect")
    local version = Updater.parseVersion(readFile(tmp .. "/_meta.lua"))
    if not version then return nil, "_meta.lua baixado sem versão" end
    -- guarda a versão atual para poder voltar (se falhar, instala mesmo assim)
    pcall(Updater.backup, dir, lfs)

    -- 2) marca "tudo baixado": se o KOReader cair durante a troca, a próxima
    --    abertura termina a troca (Updater.finishPending) em vez de deixar
    --    arquivos de duas versões misturados
    Updater.flush(tmp, got)
    local okr = writeFile(tmp .. "/" .. Updater.READY, table.concat(got, "\n"), true)
    if not okr then return nil, "não consegui gravar na pasta do plugin" end
    local ok, n_or_err = Updater.applyStaged(dir, lfs, got)
    if not ok then return nil, n_or_err end
    return version, #got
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
--- Todo .lua que falta trocar precisa compilar. Devolve quantos trocou ou nil.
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
    local ok = Updater.applyStaged(dir, lfs, files)
    return ok and #files or nil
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
