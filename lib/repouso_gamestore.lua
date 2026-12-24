--[[--
7.24: os jogos do catálogo do Storefront, para Mais › Jogos › Escolher os jogos.
Só lê o arquivo que o Storefront já tem no aparelho (a cópia que ele atualiza
ou, sem ela, a que vem com ele): nada é baixado aqui. Quem instala é o próprio
Storefront, que anota o jogo e depois o atualiza.
]]
local Games = require("repouso_games")
local Store = {
    MAX_FILE = 12 * 1024 * 1024, -- em dezembro de 2026 tinha 3 MB
    MAX_GAMES = 500,
}

local function lower(s) return type(s) == "string" and s:lower() or "" end

--- O Storefront ligado, ou nil.
function Store.find(plugin, loaded)
    local mod = (loaded or Games.loaded(plugin)).storefront
    return type(mod) == "table" and mod or nil
end

-- ---------------------------------------------------------------- o arquivo
local function read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local size = f:seek("end")
    local text
    if size and size > 0 and size <= Store.MAX_FILE then
        f:seek("set", 0)
        text = f:read("*a")
    end
    f:close()
    return text
end

-- quando o catálogo foi feito; a cópia semeada do pacote guarda a mesma data
local function stamp(text) return tonumber(text:match('"generated_timestamp"%s*:%s*(%d+)')) or 0 end

local function decode(text)
    local data = require("repouso_http").decodeJSON(text)
    local list = type(data) == "table" and (data.repos or data.plugins)
    return type(list) == "table" and #list > 0 and list or nil
end

-- a cópia que o Storefront atualiza e o catálogo que vem com ele
local function paths(mod, data_dir)
    return data_dir .. "/cache/Storefront/storefront_plugins.json",
        type(mod.path) == "string" and (mod.path:gsub("/+$", "")) .. "/catalog.json" or nil
end

--- Os repositórios do catálogo mais novo que se deixa ler, ou nil.
function Store.repos(mod, data_dir)
    local cached, bundled = paths(mod, data_dir)
    local texts, own = { read(cached) }, bundled and read(bundled)
    if own then
        if texts[1] and stamp(own) <= stamp(texts[1]) then texts[2] = own else table.insert(texts, 1, own) end
    end
    for i = 1, 2 do
        local list = texts[i] and decode(texts[i])
        if list then return list end
    end
end

-- ------------------------------------------------------------- os jogos dele
--- Texto de fora, numa linha: sem controles, sem os sinais que trocam a ordem
--- das letras e sem passar de `max` letras.
local function clean(s, max)
    if type(s) ~= "string" then return "" end
    s = s:sub(1, 4 * max):gsub("[%z\1-\32\127]+", " ")
    local out, n = {}, 0
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local b, len = ch:byte(), #ch
        local want = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
        local hidden = ch:find("^\226\128[\139-\143\168-\174]") or ch:find("^\226\129[\160-\175]") or ch == "\239\187\191"
        if len == want and not hidden then
            n = n + 1
            if n > max then out[#out + 1] = "…"; break end
            out[#out + 1] = ch
        end
    end
    return (table.concat(out):gsub("^ +", ""):gsub(" +$", ""))
end
Store.clean = clean

--- "lightsout.koplugin" → "Lights Out", quando a descrição diz assim; senão "Lightsout".
function Store.title(folder, desc)
    local key = folder:lower():gsub("[^%w]", "")
    local words = {}
    for w in desc:gmatch("[%w]+") do words[#words + 1] = w end
    for i = 1, #words do
        local joined = ""
        for j = i, math.min(i + 3, #words) do
            joined = joined .. words[j]:lower()
            if j > i and joined == key then
                for k = i, j do words[k] = words[k]:gsub("^%l", string.upper) end
                return table.concat(words, " ", i, j)
            end
        end
    end
    local s = folder:gsub("^[Kk][Oo][Rr]eader[-_]", ""):gsub("[-_][Kk][Oo][Rr]eader$", ""):gsub("[-_][Kk][Oo][Pp]lugin$", ""):gsub("[-_]+", " "):gsub("^ +", "")
    if s == "" then s = folder end
    if not s:find("[aeiouyAEIOUY%d]") then return s:upper() end
    return (s:gsub("^%l", string.upper))
end

-- o tipo: o que o nome da pasta contém ("=nome": só o nome inteiro)
local KINDS = {
    { "board", [[chess mahjong gomoku battleship navalduel checkers backgammon othello reversi boardgames inkmate connect4
        dotsandboxes =hex =ygame =go goreader havannah tsumego awale morris yahtzee farkle dice pickomino pegsolitaire]] },
    { "word", "word boggle letter anagram spellingbee cryptogram hangman taboo categories vocabulo" },
    { "card", "solitaire poker cardstation fireworks =memory" },
    { "number", [[doku kakuro hidato numbrix numberlink fillomino sumpuzzle rippleeffect minesweeper 2048 nonogram kenken
        futoshiki suguru skyscraper mentalmath hitori binairo schulte shikaku signpost dominosa tatami]] },
}
-- ou, sem isso, o que a descrição diz
local SAYS = { { "chess", "board" }, { "word game", "word" }, { "word guessing", "word" }, { "card game", "card" },
    { "card decision game", "card" }, { "sudoku", "number" } }
Store.KINDS = { "board", "number", "word", "card", "other" } -- a ordem na tela

--- O tipo de um jogo, dos nossos ou do Storefront: um de Store.KINDS.
function Store.kind(e)
    local folder, desc = e.folder:lower(), e.store and lower(e.desc) or ""
    for _, k in ipairs(KINDS) do
        for w in k[2]:gmatch("%S+") do
            if w == "=" .. folder or folder:find(w, 1, true) then return k[1] end
        end
    end
    for _, d in ipairs(SAYS) do if desc:find("%f[%w]" .. d[1]) then return d[2] end end
    return "other"
end

-- o desenho: o do próprio jogo, se é um dos nossos, ou o do tipo
local DRAW = { { "2048", "game2048" }, { "nonogram", "nonogram" }, { "sokoban", "sokoban" }, { "checkers", "checkers" }, { "slide", "slidepuzzle" } }
Store.KIND_DRAW = { board = "boardgames", number = "numeros", word = "wordsearch", card = "solitaire", other = "outros" }
function Store.drawing(e)
    for _, d in ipairs(DRAW) do if e.folder:lower():find(d[1], 1, true) then return d[2] end end
    return Store.KIND_DRAW[Store.kind(e)]
end

-- um repositório do catálogo como um jogo da nossa lista, ou nil
local function game(r)
    if type(r) ~= "table" then return nil end
    local owner, name = r.owner, r.name
    if type(owner) == "table" then owner = owner.login end
    -- o que vai para o endereço e para o nome da pasta
    if type(owner) ~= "string" or not owner:find("^[%w][%w%-]*$") or #owner > 39 then return nil end
    if type(name) ~= "string" or not name:find("^[%w_][%w%._%-]*$") or #name > 100 or name:find("..", 1, true) then return nil end
    local folder = name:gsub("%.[Kk][Oo][Pp]lugin$", "")
    local desc = clean(r.description, 240)
    if desc:lower():gsub("^koreader plugin: *", ""):gsub("%.koplugin$", "") == folder:lower() then desc = "" end -- não diz nada
    if folder == "" or not Games.isGame(folder, nil, desc) then return nil end
    local data = type(r.data) == "table" and r.data or r
    local branch = data.default_branch
    local pushed = type(data.pushed_at) == "string" and data.pushed_at:match("^%d%d%d%d%-%d%d%-%d%d")
    local e = { store = true, folder = folder, repo = owner .. "/" .. name, owner = owner, repo_name = name,
        name = Store.title(folder, desc), desc = desc, author = owner, pushed = pushed or nil,
        stars = math.max(0, math.floor(tonumber(r.stars) or tonumber(r.stargazers_count) or 0)),
        id = tonumber(r.repo_id) or tonumber(r.id),
        branch = type(branch) == "string" and branch:find("^[%w][%w%._%-/]*$") and branch or nil }
    e.draw = Store.drawing(e)
    return e
end

-- ------------------------------------------------- a lista já filtrada
-- O catálogo inteiro (2,5 MB) levaria cerca de um segundo no Kindle a cada
-- abertura. Os jogos dele ficam num arquivo pequeno, que vale enquanto os dois
-- catálogos e estas regras não mudam. Na leitura, tudo é conferido de novo.
local LIB = debug.getinfo(1, "S").source:match("^@(.*/)[^/]*$") or "lib/"
local function key(mod, data_dir)
    local lfs, out = require("libs/libkoreader-lfs"), { "1" }
    local cached, bundled = paths(mod, data_dir)
    for _, p in ipairs({ LIB .. "repouso_games.lua", LIB .. "repouso_gamestore.lua", cached, bundled }) do
        local a = lfs.attributes(p)
        out[#out + 1] = a and a.modification .. ":" .. a.size or "-"
    end
    return table.concat(out, " ")
end

local function load(path, id)
    local text = read(path)
    if not text or text:sub(1, #id + 1) ~= id .. "\n" then return nil end
    local out = {}
    for line in text:sub(#id + 2):gmatch("[^\n]+") do
        local owner, name, stars, rid, branch, pushed, desc = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
        out[#out + 1] = owner and { owner = owner, name = name, stars = stars, id = rid, default_branch = branch, pushed_at = pushed, description = desc }
    end
    return out[1] and out or nil
end

local function save(path, id, list)
    local out = { id }
    for _, g in ipairs(list) do
        out[#out + 1] = table.concat({ g.owner, g.repo_name, g.stars, g.id or "", g.branch or "", g.pushed or "", g.desc }, "\t")
    end
    require("repouso_safe").writeFile(path, table.concat(out, "\n") .. "\n")
end

local function games(repos)
    local out, seen = {}, {}
    for _, r in ipairs(repos) do
        local ok, g = pcall(game, r)
        local k = ok and g and g.repo:lower()
        if k and not seen[k] then
            seen[k] = true
            out[#out + 1] = g
        end
    end
    table.sort(out, function(a, b)
        if a.stars ~= b.stars then return a.stars > b.stars end
        return a.repo:lower() < b.repo:lower()
    end)
    for i = #out, Store.MAX_GAMES + 1, -1 do out[i] = nil end
    return out
end

--- Os jogos do catálogo, do mais ao menos estrelado, sem os de `skip`
--- (repo em minúsculas → true), e as datas destes: repo → "2026-03-09".
--- nil: não há catálogo que se leia.
function Store.list(mod, skip, data_dir)
    data_dir = data_dir or require("datastorage"):getDataDir()
    local path, id = data_dir .. "/cache/repouso-jogos.txt", key(mod, data_dir)
    local few = load(path, id)
    local list = few and games(few)
    if not (list and list[1]) then
        local repos = Store.repos(mod, data_dir)
        if not repos then return nil end
        list = games(repos)
        if list[1] then pcall(save, path, id, list) end
    end
    local out, dates = {}, {}
    for _, g in ipairs(list) do
        local repo = g.repo:lower()
        if skip and skip[repo] then dates[repo] = g.pushed else out[#out + 1] = g end
    end
    return out, dates
end

-- ------------------------------------------------------------ ordem e busca
Store.ORDERS = { "stars", "date", "name" } -- a ordem na tela (o catálogo não diz quando um jogo entrou nele)

-- comparável: minúsculas e sem acento (noutro alfabeto, como está)
local function plain(s)
    local n = require("repouso_mindwtr").normTitle(s)
    return n ~= "" and n or s:lower()
end

--- Os jogos de `all` na ordem pedida, só os do tipo `kind` e os que têm `query`
--- no nome ou na descrição. "stars" é a ordem em que `all` já está.
--- `name(e)`, `desc(e)`, `date(e)`: como a tela os mostra.
function Store.view(all, v, name, desc, date)
    local out, keys, query = {}, {}, v.query and plain(v.query) or ""
    for _, e in ipairs(all) do
        local n = plain(name(e))
        if (not v.kind or Store.kind(e) == v.kind) and (query == "" or n:find(query, 1, true)
            or e.folder:lower():find(query, 1, true) or plain(desc(e)):find(query, 1, true)) then
            out[#out + 1] = e
            keys[e] = { n = n, d = date(e) or "", i = #out }
        end
    end
    if v.order == "date" or v.order == "name" then
        table.sort(out, function(a, b)
            local x, y = keys[a], keys[b]
            if v.order == "date" and x.d ~= y.d then return x.d > y.d end
            if x.n ~= y.n then return x.n < y.n end
            return x.i < y.i
        end)
    end
    return out
end

-- --------------------------------------------------------------- instalados
--- O que o Storefront anotou: pasta (sem ".koplugin", minúsculas) → repositório
--- em minúsculas, e o contrário.
function Store.records()
    local dirs, repos = {}, {}
    pcall(function()
        for dir, r in pairs(package.loaded.storefront_installs.list()) do
            dir = type(r) == "table" and type(r.dirname) == "string" and r.dirname or dir
            if type(r) == "table" and type(r.owner) == "string" and type(r.repo) == "string" and type(dir) == "string" then
                dir = dir:gsub("%.koplugin$", "")
                local repo = lower(r.owner .. "/" .. r.repo)
                dirs[lower(dir)], repos[repo] = repo, dir
            end
        end
    end)
    return dirs, repos
end

--- Pede ao Storefront que instale. Ele mostra o andamento, os erros e a
--- pergunta de reiniciar. false: este Storefront não tem essa função.
function Store.install(mod, e)
    if type(mod.promptPluginInstallOptions) ~= "function" then return false end
    mod.pending_install_context = nil -- não é a atualização de outro plugin
    local repo = { kind = "plugin", owner = e.owner, name = e.repo_name, full_name = e.repo, description = e.desc,
        default_branch = e.branch, repo_id = e.id, id = e.id, stars = e.stars }
    local ok, err = pcall(mod.promptPluginInstallOptions, mod, repo, nil, true)
    if not ok then
        pcall(function() require("repouso_log").add("aviso", "storefront: " .. tostring(err)) end)
    end
    return ok
end

--- Abre o próprio Storefront, pelo item de menu dele.
function Store.open(mod)
    local menu = {}
    pcall(mod.addToMainMenu, mod, menu)
    for _, it in pairs(menu) do
        if type(it) == "table" and type(it.callback) == "function" then return (pcall(it.callback)) end
    end
    return false
end

return Store
