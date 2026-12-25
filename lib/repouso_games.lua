--[[--
7.22.1: Mais › Jogos: o Sudoku e a Tabela de Schulte do Repouso (7.23) e os
jogos instalados como plugins do KOReader. "Mostrar na lista" marca quais
aparecem. 7.31: sem catálogo próprio: com o Storefront ligado, um botão o abre.

Os plugins não são alterados: o Repouso lê os que estão ligados, pede a cada
jogo o item de menu que ele mesmo registra e abre por ele. Nada roda fora do toque.
7.24: a lista é do Repouso (repouso_gamelist.lua); o último jogo aberto vem
primeiro nela e tem um botão em Mais.
]]
local Games = {}

-- os do Repouso: tipo e nome
local MINE = { { "sudoku", "Sudoku" }, { "schulte", "Tabela de Schulte" } }

-- no nome da pasta ou no nome do plugin
local NAMES = {
    "game", "jogo", "juego", "doku", "chess", "xadrez", "crossword", "cruzadas", "2048", "solitaire", "mahjong",
    "nonogram", "sokoban", "wordle", "wordsearch", "gomoku", "minesweeper", "checkers", "backgammon", "tetris",
    "puzzle", "hangman", "yahtzee", "kakuro", "othello", "reversi", "frotz", "schulte", "inkmate",
    "battleship", "adarkroom",
}
-- o nome exato da pasta: jogos cuja descrição não diz que são um jogo
local EXACT = {}
for w in ([[
    anagram awale boggle bridges cardstation cave codewords connect4 defuser detective dice dominosa dotsandboxes
    doubleornothing estimation fillomino futoshiki galaxies go hanoi havannah hex heyawake hidato hitori kenken
    letterhive letterpyramid lightsout lightup lits mastermind masyu mazeguide memory mentalmath morris mosaic
    mysteryface navalduel netwalk norinori numberlink numletters nurikabe partyquestions poker24 quiz rippleeffect
    shikaku signpost skyscraper slitherlink spellingbee spotdiff starbattle stealthsubs suguru tapa tatami tracks
    tsumego undercover wordladder connections pictionary vnds square boggleparty
    numbrix
    solitaire boardgames game2048 sokoban checkers nonogram wordsearch slidepuzzle merchant
]]):gmatch("%S+") do EXACT[w] = true end
-- palavra inteira na descrição
local WORDS = { "game", "games", "puzzle", "puzzles", "jogo", "jogos", "juego", "juegos", "solitaire", "chess", "sudoku", "weiqi",
    "interactive fiction" }
-- falam de jogos, mas não são um
local NOT_GAMES = { "controller", "gamepad", "pluginmanager", "tracker", "counter", "aidoku", "score sheet", "scoresheet",
    "dashboard", "skeleton", "chesscourse", "chessboard", "randomizer" }

local function lower(s) return type(s) == "string" and s:lower() or "" end

--- Este plugin é um jogo? `name`: o nome da pasta, sem ".koplugin".
function Games.isGame(name, fullname, description)
    if EXACT[lower(name)] then return true end
    local id, desc = lower(name) .. " " .. lower(fullname), lower(description)
    for _, w in ipairs(NOT_GAMES) do if id:find(w, 1, true) then return false end end
    for _, w in ipairs(NAMES) do if id:find(w, 1, true) then return true end end
    for _, w in ipairs(NOT_GAMES) do if desc:find(w, 1, true) then return false end end
    for _, w in ipairs(WORDS) do if desc:find("%f[%w]" .. w .. "%f[%W]") then return true end end
    return false
end

local function label(item)
    local t = item.text
    if type(item.text_func) == "function" then
        local ok, s = pcall(item.text_func)
        t = ok and s or t
    end
    return type(t) == "string" and t or nil
end

-- os que vêm com o KOReader e as telas de início: nunca são um jogo a acrescentar
local OWN = {}
for w in ([[
    archiveviewer autodim autofrontlight autostandby autosuspend autoturn autowarmth batterystat bookshortcuts calibre
    cloudstorage coverbrowser coverimage docsettingtweak exporter externalkeyboard gestures hello hotkeys httpinspector
    japanese keepalive kosync movetoarchive newsdownloader opds patchmanagement perceptionexpander profiles
    qrclipboard readtimer SSH statistics systemstat terminal texteditor timesync vocabbuilder wallabag bookshelf
    simpleui storefront repouso
]]):gmatch("%S+") do OWN[w] = true end

--- Os plugins ligados: { nome da pasta → módulo }. O KOReader esvazia a lista
--- dele ao fechar um livro ou a biblioteca, mesmo quando a outra tela já abriu;
--- os que se registraram na tela aberta completam.
function Games.loaded(plugin)
    local out = {}
    local ok, Loader = pcall(require, "pluginloader")
    for name, mod in pairs(ok and type(Loader) == "table" and Loader.loaded_plugins or {}) do out[name] = mod end
    local ui = type(plugin.ui) == "table" and plugin.ui or {}
    local menu = type(ui.menu) == "table" and ui.menu.registered_widgets
    for _, list in ipairs({ menu or {}, ui }) do
        for _, mod in ipairs(list) do
            local path = type(mod) == "table" and mod.path
            local name = type(path) == "string" and path:match("([^/]+)%.koplugin/*$")
            if name and not out[name] then out[name] = mod end
        end
    end
    return out
end

-- ---------------------------------------------------------- o último jogo
-- { own = tipo } ou { name = pasta, text = o nome na lista }
local LAST = "games_last"

--- Um jogo foi mesmo aberto. Fica na memória e vai para o disco com a próxima
--- gravação (setSoft): perder isto não faz falta.
local function played(plugin, d)
    if type(plugin) ~= "table" or not plugin.setSoft then return end
    local old = plugin:getSetting(LAST)
    if type(old) == "table" and old.own == d.own and old.name == d.name and old.text == d.text then return end
    plugin:setSoft(LAST, d)
end

--- O item que começa o jogo: ele mesmo ou, num submenu, o primeiro que abre algo.
local function starter(it)
    if type(it.callback) == "function" then return it end
    local sub = it.sub_item_table
    if type(it.sub_item_table_func) == "function" then sub = it.sub_item_table_func() end
    for _, x in ipairs(type(sub) == "table" and sub or {}) do
        if type(x) == "table" and type(x.callback) == "function" and not (x.checked_func or x.checked or x.keep_menu_open) then
            return x
        end
    end
end

-- `copy` anota o jogo ao abrir; com submenu, o primeiro item dele que abre algo
local function track(plugin, copy, d)
    local wrap = require("repouso_safe").wrap
    if type(copy.callback) == "function" then
        local f = copy.callback
        copy.callback = wrap("jogo", function(...) played(plugin, d); return f(...) end)
        return
    end
    local make, list = copy.sub_item_table_func, copy.sub_item_table
    if not (make or list) then return end
    copy.sub_item_table = nil
    copy.sub_item_table_func = function(...)
        local sub = list
        if make then sub = make(...) end
        local first = type(sub) == "table" and starter({ sub_item_table = sub })
        if not first then return sub end
        local out = {}
        for k, x in pairs(sub) do
            if x == first then
                x = {}
                for n, v in pairs(first) do x[n] = v end
                x.callback = function(...) played(plugin, d); return first.callback(...) end
            end
            out[k] = x
        end
        return out
    end
end

--- Os itens de menu que abrem alguma coisa, dos que este plugin registra.
local function entries(name, mod, plugin)
    local menu, out = {}, {}
    pcall(mod.addToMainMenu, mod, menu) -- um jogo com defeito não esconde os outros
    for _, it in pairs(menu) do
        local text = type(it) == "table" and label(it)
        if text and (it.callback or it.callback_func or it.sub_item_table or it.sub_item_table_func) then
            local copy = {}
            for k, v in pairs(it) do copy[k] = v end
            copy.separator, copy.folder = nil, name
            local d = { name = name, text = text }
            if plugin then track(plugin, copy, d)
            elseif type(it.callback) == "function" then
                copy.callback = require("repouso_safe").wrap("jogo", it.callback)
            end
            out[#out + 1] = { key = text:lower() .. "\0" .. tostring(name), item = copy, text = text, last = d }
        end
    end
    return out
end

-- jogos conhecidos (até a 7.30, instalados daqui): pasta → nome no idioma da pessoa
local KNOWN = { solitaire = "Paciência", boardgames = "Jogos de tabuleiro", game2048 = "2048", sokoban = "Sokoban",
    checkers = "Damas", nonogram = "Nonograma", wordsearch = "Caça-palavras",
    slidepuzzle = "Quebra-cabeça de deslizar", merchant = "Mercador" }

--- "Paciência", e não "Solitaire". Só quando o plugin tem um item só.
local function knownName(name, mine)
    if #mine ~= 1 or not KNOWN[name] then return end
    local text = require("repouso_i18n").T(KNOWN[name])
    mine[1].text, mine[1].item.text, mine[1].item.text_func = text, text, nil
    mine[1].last.text = text
    mine[1].key = text:lower() .. "\0" .. name
end

local function byKey(a, b) return a.key < b.key end

-- este plugin aparece na lista? A sua escolha vale mais que o palpite
local function listed(plugin, name, mod)
    if mod == plugin or type(mod) ~= "table" or type(mod.addToMainMenu) ~= "function" or OWN[name] then return nil end
    local picked = plugin.getSetting and plugin:getSetting("games_picked")
    local on
    if type(picked) == "table" then on = picked[name] end
    if on == nil then on = Games.isGame(name, mod.fullname, mod.description) end
    return on
end

--- Os itens dos jogos ligados e os outros plugins que dá para acrescentar
--- ({ name, text, on }), por ordem de nome. `loaded`: os plugins (nome da
--- pasta → módulo). `last`: o último jogo aberto, que sai da ordem (volta em
--- terceiro) para ir na frente.
function Games.items(plugin, loaded, last)
    local found, rest, front = {}, {}, nil
    for name, mod in pairs(loaded or Games.loaded(plugin)) do
        local on = listed(plugin, name, mod)
        if on ~= nil then
            local mine = entries(name, mod, plugin)
            pcall(knownName, name, mine)
            for _, e in ipairs(on and mine or {}) do
                if last and not front and last.name == name and last.text == e.text then front = e.item
                else found[#found + 1] = e end
            end
            if mine[1] then
                table.sort(mine, byKey)
                rest[#rest + 1] = { key = mine[1].key, name = name, text = mine[1].text, on = on }
            end
        end
    end
    table.sort(found, byKey)
    table.sort(rest, byKey)
    local out = {}
    for i, f in ipairs(found) do out[i] = f.item end
    return out, rest, front
end

--- "Mostrar na lista": cada plugin instalado liga e desliga.
local function choices(plugin, rest)
    for _, r in ipairs(rest) do
        r.toggle = function()
            r.on = not r.on
            local p = plugin:getSetting("games_picked")
            p = type(p) == "table" and p or {}
            p[r.name] = r.on
            plugin:setSetting("games_picked", p)
        end
    end
    return rest
end

--- 7.23: os dois do Repouso, com proteção.
function Games.own(plugin)
    local T, out = require("repouso_i18n").T, {}
    for i, g in ipairs(MINE) do
        out[i] = { text = T(g[2]), callback = require("repouso_safe").wrap("jogo", function(menu)
            if menu and menu.closeMenu then menu:closeMenu() end
            played(plugin, { own = g[1] })
            return require("repouso_games_ui").open(plugin, g[1])
        end) }
    end
    return out
end

local function lastOf(plugin)
    local d = plugin.getSetting and plugin:getSetting(LAST)
    return type(d) == "table" and d or nil
end

-- o que o menu do KOReader passaria a quem ele chama
local function quiet() return { closeMenu = function() end, updateItems = function() end } end

--- O botão de Mais: o nome do último jogo e a função que o abre; nil: nenhum
--- ainda, ou ele foi desligado, apagado ou tirado da lista. Só olha o que já
--- está na memória; os menus dos jogos ficam para o toque.
function Games.last(plugin, loaded)
    local d = lastOf(plugin)
    if not d then return nil end
    for i, g in ipairs(MINE) do
        if d.own == g[1] then return require("repouso_i18n").T(g[2]), Games.own(plugin)[i].callback end
    end
    if type(d.name) ~= "string" or type(d.text) ~= "string" then return nil end
    local mod = (loaded or Games.loaded(plugin))[d.name]
    if not listed(plugin, d.name, mod) then return nil end
    return d.text, function()
        local mine = entries(d.name, mod)
        pcall(knownName, d.name, mine)
        table.sort(mine, byKey)
        local it = mine[1]
        for _, e in ipairs(mine) do if e.text == d.text then it = e end end
        local ok, go = pcall(starter, it and it.item or {})
        if not (ok and go) then return Games.show(plugin, loaded) end -- o jogo mudou: a lista
        return go.callback(quiet())
    end
end

--- Começa o jogo deste item; sem um começo claro, o submenu dele no KOReader.
local function open(plugin, it)
    local ok, go = pcall(starter, it)
    if ok and go then return go.callback(quiet()) end
    if type(it.callback_func) == "function" then return it.callback_func()(quiet()) end
    local sub = it.sub_item_table
    if type(it.sub_item_table_func) == "function" then sub = it.sub_item_table_func() end
    if type(sub) ~= "table" then return end
    sub.icon, sub.max_per_page, sub.row_h = "appbar.tools", 12, 56
    return plugin:menuOverPanel(sub, "jogos")
end

-- o desenho pelo que o nome da pasta contém ("=nome": só o nome inteiro)…
local DRAW = {
    { "game2048", "2048" }, { "nonogram", "nonogram" }, { "sokoban", "sokoban" }, { "checkers", "checkers" },
    { "slidepuzzle", "slide" },
    { "boardgames", [[chess mahjong gomoku battleship navalduel backgammon othello reversi boardgames inkmate connect4
        dotsandboxes =hex =ygame =go goreader havannah tsumego awale morris yahtzee farkle dice pickomino pegsolitaire]] },
    { "wordsearch", "word boggle letter anagram spellingbee cryptogram hangman taboo categories vocabulo" },
    { "solitaire", "solitaire poker cardstation fireworks =memory" },
    { "numeros", [[doku kakuro hidato numbrix numberlink fillomino sumpuzzle rippleeffect minesweeper kenken
        futoshiki suguru skyscraper mentalmath hitori binairo schulte shikaku signpost dominosa tatami]] },
}
-- … ou, sem isso, pelo que a descrição diz
local SAYS = { { "chess", "boardgames" }, { "word game", "wordsearch" }, { "word guessing", "wordsearch" },
    { "card game", "solitaire" }, { "card decision game", "solitaire" }, { "sudoku", "numeros" } }

--- O desenho de um jogo instalado (icons/jogo_*.svg).
function Games.drawing(name, description)
    if KNOWN[name] then return name end
    local folder, desc = lower(name), lower(description)
    for _, d in ipairs(DRAW) do
        for w in d[2]:gmatch("%S+") do
            if w == "=" .. folder or folder:find(w, 1, true) then return d[1] end
        end
    end
    for _, d in ipairs(SAYS) do if desc:find("%f[%w]" .. d[1]) then return d[2] end end
    return "outros"
end

--- 7.31: abre o Storefront pelo item que ele põe no menu do KOReader; nil sem ele.
function Games.store(plugin, loaded)
    local mod = (loaded or Games.loaded(plugin)).storefront
    if type(mod) ~= "table" or type(mod.addToMainMenu) ~= "function" then return nil end
    return function()
        local menu = {}
        pcall(mod.addToMainMenu, mod, menu)
        for _, it in pairs(menu) do
            if type(it) == "table" and type(it.callback) == "function" and pcall(it.callback) then return true end
        end
        require("ui/uimanager"):show(require("ui/widget/infomessage"):new{ text = require("repouso_i18n").T("Não deu para abrir o Storefront.") })
    end
end

--- O que a lista mostra: { text, draw, open } por jogo (o último aberto, os do
--- Repouso, os instalados), os plugins a escolher, se há um último e o Storefront.
function Games.model(plugin, loaded)
    loaded = loaded or Games.loaded(plugin)
    local out, last = {}, lastOf(plugin)
    local found, rest, front = Games.items(plugin, loaded, last)
    local function row(it)
        return { text = label(it), draw = Games.drawing(it.folder, loaded[it.folder].description), open = function() return open(plugin, it) end }
    end
    if front then out[1] = row(front) end
    for i, it in ipairs(Games.own(plugin)) do
        local mine = last and last.own == MINE[i][1]
        front = front or mine
        table.insert(out, mine and 1 or #out + 1, { text = it.text, draw = "numeros", open = function() return it.callback(quiet()) end })
    end
    for _, it in ipairs(found) do out[#out + 1] = row(it) end
    return out, choices(plugin, rest), front and true or false, Games.store(plugin, loaded)
end

--- Abre a lista de jogos (repouso_gamelist.lua).
function Games.show(plugin, loaded)
    return require("repouso_gamelist").open(plugin, function() return Games.model(plugin, loaded) end)
end

return Games
