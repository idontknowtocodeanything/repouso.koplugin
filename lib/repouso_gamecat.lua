--[[--
7.23: catálogo de jogos de outros repositórios (sem telas; ver
repouso_gamecat_ui.lua). O Repouso não traz esses jogos: cada um é baixado do
repositório de origem, no toque em Instalar, sempre no mesmo commit (`sha`) e só
se os arquivos forem os que foram conferidos (`sum`).

`folder`: nome da pasta em plugins/, sem ".koplugin". `subdir`: pasta do plugin
dentro do repositório. `shot`: a imagem do jogo que o repositório tem.
]]
local Cat = {}

Cat.LIST = {
    { folder = "solitaire", repo = "Lalocaballero/solitaire.koplugin", sha = "9f95960e917a886dbb427f6a1a62d1b6624810f4",
        sum = "d0e2dc29dd94fcb6e008b07621c97187fd733e8f1c8f8644a5482e35bbc5548b", name = "Paciência", desc = "Paciência clássica (Klondike), de uma ou três cartas.",
        author = "Lalocaballero", licence = "MIT", kb = 66, shot = "screenshots/game_board.png" },
    { folder = "boardgames", repo = "KitanaCode/boardgames.koplugin", sha = "08776d93005ec87c0ab9ba2352fc2e596a08f276",
        sum = "7a1cc17c77770b32c0231f0ad09b7f04d22fb9537e76c5183cba27d86f372f34", name = "Jogos de tabuleiro", desc = "Seis jogos: xadrez, damas, velha, batalha naval e mais.",
        author = "KitanaCode", licence = "MIT", kb = 1068, shot = "screenshots/chess.png" },
    { folder = "game2048", repo = "stefan-misik/game2048.koplugin", sha = "f5fff380e18f27ed4c1211272e4973b9bddb6932",
        sum = "eb8af296d77fe3535ff332523ba0835642818fcef7fa121b8188a1e91082561c", name = "2048", desc = "Junte os números iguais até chegar a 2048.", subdir = "game2048.koplugin",
        author = "Stefan Misik", licence = "MIT", kb = 29, shot = "assets/preview.webp" },
    { folder = "sokoban", repo = "kbarni/sokoban.koplugin", sha = "2938b86f9f83fd4b6b0b493ca5b106f47103327c",
        sum = "eb384282e3d4c4b91b032b6ab073f634c699cc9735198e1dc30dacb181e4f87f", name = "Sokoban", desc = "Empurre as caixas até os lugares marcados.",
        author = "kbarni", licence = "GPL-3.0", kb = 154, shot = "sokoban_screenshot.png" },
    { folder = "checkers", repo = "kbarni/checkers.koplugin", sha = "84ee312322313200332fff4bf7648690828e603a",
        sum = "68e6632406006a8a88c5b04256b43a123bfe3aca9ef655c50442c7b937ae9238", name = "Damas", desc = "Damas contra o aparelho ou a dois.",
        author = "kbarni", licence = "GPL-3.0", kb = 86, shot = "checkers_screenshot.png" },
    { folder = "nonogram", repo = "omer-faruq/nonogram.koplugin", sha = "f4d44bc05b17b3649dfdb078b0b91081aaa9afcb",
        sum = "327079d16a29fef920ce4b863d7a4975f296cb76e515c3895a8ed69f6359fdde", name = "Nonograma", desc = "Pinte as casas pelos números e descubra a figura.",
        author = "omer-faruq", licence = "GPL-3.0", kb = 36 },
    { folder = "wordsearch", repo = "omer-faruq/wordsearch.koplugin", sha = "13ea8ea6456bc1b8bb20c808dbf359a897aa7c36",
        sum = "61a536a257e1c1b6bf6475b507f63f9b30839295d2d09bced880fe3520110e4a", name = "Caça-palavras", desc = "Ache as palavras escondidas, em inglês ou francês.",
        author = "omer-faruq", licence = "GPL-3.0", kb = 76 },
    { folder = "slidepuzzle", repo = "omer-faruq/slidepuzzle.koplugin", sha = "3b9805dc342596ca62cb53cc4fc70766638e8a8a",
        sum = "4c095a4affc990b9466ada2ed311d6dc23ef68519f17737b494c0df93d16e5ff", name = "Quebra-cabeça de deslizar", desc = "Deslize as peças e ponha os números em ordem.",
        author = "omer-faruq", licence = "GPL-3.0", kb = 37 },
    { folder = "merchant", repo = "omer-faruq/merchant.koplugin", sha = "874524526f8057ef953f81c7e6072c3ed1d23426",
        sum = "32d5a9b4ac25f3005a2709ece4952b4e727d7eda492fd64aa986690cf09ee6c3", name = "Mercador", desc = "Compre barato, venda caro e fique rico em 30 dias.",
        author = "omer-faruq", licence = "AGPL-3.0", kb = 59 },
}

Cat.MAX_ZIP = 4 * 1024 * 1024
Cat.MAX_FILES, Cat.MAX_BYTES = 300, 6 * 1024 * 1024
Cat.MAX_SHOT = 400 * 1024
Cat.TMP = ".repouso-tmp" -- não termina em .koplugin: o KOReader não carrega

-- o que a pessoa lê quando não dá certo (o detalhe vai para o registro)
Cat.ERR = {
    net = "Não deu para baixar. Confira o Wi-Fi e tente de novo.",
    file = "O jogo baixado não é o esperado, e nada foi instalado.",
    disk = "Não deu para gravar no aparelho, e nada foi instalado. Veja se há espaço livre.",
    cert = require("repouso_tls").GITHUB_TEXT,
    have = "Este jogo já está instalado.",
}

Cat.fresh = {} -- instalados desde que o KOReader abriu: falta reiniciar

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."

local function netWhy(err) return err == Cat.ERR.cert and "cert" or "net" end
local function getLfs(d) return d and d.lfs or require("libs/libkoreader-lfs") end
local function dataDir() return require("datastorage"):getDataDir() end

--- Onde instalar: ao lado do Repouso; se ele não está numa pasta "plugins", na
--- dos dados do KOReader (as duas que o KOReader lê).
function Cat.pluginsDir(own)
    own = (own or PLUGIN_DIR):gsub("/+$", "")
    return own:match("^(.*/plugins)/+[^/]+$") or own:match("^(plugins)/+[^/]+$") or dataDir() .. "/plugins"
end

--- A pasta do jogo existe (instalado por aqui ou de outro jeito)?
function Cat.installed(folder, deps)
    local lfs = getLfs(deps)
    for _, dir in ipairs(deps and deps.dir and { deps.dir } or { Cat.pluginsDir(), "plugins", dataDir() .. "/plugins" }) do
        if lfs.attributes(dir .. "/" .. folder .. ".koplugin", "mode") then return true end
    end
    return false
end

local function mkdirs(lfs, path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local parent = path:match("^(.+)/[^/]+$")
    if parent then mkdirs(lfs, parent) end
    return lfs.mkdir(path)
end

local function rmTree(lfs, path)
    if (lfs.symlinkattributes or lfs.attributes)(path, "mode") ~= "directory" then os.remove(path); return end
    for name in lfs.dir(path) do
        if name ~= "." and name ~= ".." then rmTree(lfs, path .. "/" .. name) end
    end
    lfs.rmdir(path)
end

local function put(path, data)
    local f = io.open(path, "wb")
    if not f then return false end
    local ok = f:write(data) and require("repouso_safe").syncFile(f)
    return f:close() and ok and true or false
end

--- Caminho de um item do zip sem a pasta do topo: (caminho, topo), ou nil se
--- ele poderia sair da pasta do jogo.
function Cat.safePath(path)
    if type(path) ~= "string" or path:find('[%z\1-\31\\:*?"<>|]') or path:sub(1, 1) == "/" then return nil end
    for part in path:gmatch("[^/]*") do if part == ".." or part == "." then return nil end end
    if path:find("//", 1, true) then return nil end
    local top, rel = path:match("^([^/]+)/(.*)$")
    return rel, top
end

--- O nome do arquivo na pasta do jogo, ou nil para o que ele não usa.
local function wanted(entry, rel)
    if rel:match("^%.") or rel:match("/%.") or rel == entry.shot then return nil end
    if entry.subdir then
        if rel:match("^LICENSE[^/]*$") then return rel end -- a licença fica na raiz do repositório
        local sub = entry.subdir .. "/"
        if rel:sub(1, #sub) ~= sub then return nil end
        rel = rel:sub(#sub + 1)
    end
    local dir = rel:match("^([^/]+)/")
    if dir == "tests" or dir == "spec" or dir == "screenshots" then return nil end
    return rel
end

--- Um resumo de todos os arquivos (nome e conteúdo).
function Cat.digest(files)
    local sha256 = require("ffi/sha2").sha256
    local names, out = {}, {}
    for n in pairs(files) do names[#names + 1] = n end
    table.sort(names)
    for i, n in ipairs(names) do out[i] = n .. "\0" .. sha256(files[n]) .. "\n" end
    return sha256(table.concat(out))
end

--- Lê e confere o zip. Devolve { nome → conteúdo }, ou nil e o motivo.
function Cat.unpack(entry, zip, archiver)
    local arc = (archiver or require("ffi/archiver")).Reader:new()
    if not arc:open(zip) then return nil, "zip ilegível" end
    local files, count, bytes, top, why = {}, 0, 0, nil, nil
    for e in arc:iterate() do
        local rel, root = Cat.safePath(e.path)
        if not rel then why = "caminho recusado: " .. tostring(e.path); break end
        top = top or root
        if root ~= top then why = "mais de uma pasta no zip"; break end
        if e.mode ~= "file" and e.mode ~= "directory" then why = "atalho no zip: " .. rel; break end
        count, bytes = count + 1, bytes + (tonumber(e.size) or 0)
        if count > Cat.MAX_FILES or bytes > Cat.MAX_BYTES then why = "zip grande demais"; break end
        local name = e.mode == "file" and wanted(entry, rel)
        if name then
            local data = arc:extractToMemory(e.path)
            if not data then why = "não deu para ler " .. rel; break end
            if name:match("%.lua$") then
                local ok, err = loadstring(data, "@" .. name)
                if not ok or data:byte(1) == 27 then why = "Lua inválido: " .. tostring(err or name); break end
            end
            files[name] = data
        end
    end
    why = why or arc.err
    pcall(arc.close, arc)
    if not why and not (files["main.lua"] and files["_meta.lua"]) then why = "falta main.lua ou _meta.lua" end
    if not why then
        local sum = Cat.digest(files)
        if sum ~= entry.sum then why = "conteúdo diferente do conferido: " .. sum end
    end
    if why then return nil, why end
    return files
end

--- Apaga o resto de uma instalação interrompida.
function Cat.clean(deps)
    local lfs, dir = getLfs(deps), deps and deps.dir or Cat.pluginsDir()
    for _, e in ipairs(Cat.LIST) do
        local tmp = dir .. "/" .. e.folder .. ".koplugin" .. Cat.TMP
        if lfs.attributes(tmp, "mode") then rmTree(lfs, tmp) end
    end
end

local function store(files, dir, folder, lfs)
    local final = dir .. "/" .. folder .. ".koplugin"
    local tmp = final .. Cat.TMP
    if lfs.attributes(tmp, "mode") then rmTree(lfs, tmp) end
    local dirs = { [dir] = true, [tmp] = true }
    local ok = mkdirs(lfs, dir) and lfs.mkdir(tmp)
    if ok then
        for name, data in pairs(files) do
            local path = tmp .. "/" .. name
            local sub = path:match("^(.*)/[^/]+$")
            ok = mkdirs(lfs, sub) and put(path, data)
            if not ok then break end
            dirs[sub] = true
        end
    end
    if ok then
        require("repouso_safe").syncDirs(dirs)
        -- uma pasta que apareceu no meio do caminho nunca é trocada
        ok = not lfs.attributes(final, "mode") and os.rename(tmp, final)
    end
    if not ok then rmTree(lfs, tmp); return false end
    require("repouso_safe").syncDirs({ [dir] = true })
    return true
end

--- Baixa e instala. Devolve true, ou nil, o motivo (chave de Cat.ERR) e o detalhe.
--- `deps` (testes): http, archiver, lfs, dir, cache.
function Cat.install(entry, deps)
    deps = deps or {}
    local lfs, dir = getLfs(deps), deps.dir or Cat.pluginsDir()
    if Cat.installed(entry.folder, deps) then return nil, "have" end
    pcall(Cat.clean, deps)
    local cache = deps.cache or dataDir() .. "/cache"
    local body, err = (deps.http or require("repouso_http")).request(
        "https://codeload.github.com/" .. entry.repo .. "/zip/" .. entry.sha,
        { max_body = Cat.MAX_ZIP, timeout = { 15, 90 } })
    if type(body) ~= "string" or body == "" then return nil, netWhy(err), tostring(err) end
    local zip = cache .. "/repouso-jogo.zip"
    if not (mkdirs(lfs, cache) and put(zip, body)) then os.remove(zip); return nil, "disk", zip end
    body = nil -- luacheck: ignore
    local okp, files, why = pcall(Cat.unpack, entry, zip, deps.archiver)
    os.remove(zip)
    if not okp then files, why = nil, files end
    if not files then return nil, "file", tostring(why) end
    local oks, done = pcall(store, files, dir, entry.folder, lfs)
    if not (oks and done) then
        pcall(Cat.clean, deps)
        return nil, "disk", tostring(done)
    end
    -- as damas copiam as peças para icons/ dos dados, e o KOReader só procura
    -- ali se a pasta já existe quando ele abre
    pcall(mkdirs, lfs, (deps.data or dataDir()) .. "/icons")
    Cat.fresh[entry.folder] = true
    return true
end

--- Onde fica guardada a imagem do jogo; o commit no nome: outra versão, outro arquivo.
function Cat.shotPath(entry, cache)
    return cache .. "/jogo_" .. entry.folder .. "_" .. entry.sha:sub(1, 7) .. entry.shot:match("%.%w+$")
end

--- A imagem do jogo, da cópia guardada ou baixada agora (só ela). Devolve o
--- caminho, ou nil, o motivo e o detalhe. Ficam só as imagens do catálogo atual.
function Cat.fetchShot(entry, cache, deps)
    deps = deps or {}
    local lfs, path = getLfs(deps), Cat.shotPath(entry, cache)
    if lfs.attributes(path, "mode") == "file" then return path end
    local body, err = (deps.http or require("repouso_http")).request(
        "https://raw.githubusercontent.com/" .. entry.repo .. "/" .. entry.sha .. "/" .. entry.shot,
        { max_body = Cat.MAX_SHOT, timeout = { 10, 40 } })
    if type(body) ~= "string" or body == "" then return nil, netWhy(err), tostring(err) end
    if not mkdirs(lfs, cache) then return nil, "net", cache end
    local keep = {}
    for _, e in ipairs(Cat.LIST) do if e.shot then keep[Cat.shotPath(e, cache):match("[^/]+$")] = true end end
    local old = {}
    for name in lfs.dir(cache) do if name:match("^jogo_") and not keep[name] then old[#old + 1] = name end end
    for _, name in ipairs(old) do os.remove(cache .. "/" .. name) end
    if not put(path, body) then os.remove(path); return nil, "net", path end
    return path
end

return Cat
