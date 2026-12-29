--[[--
7.22.1: More › Games: Repouso's Sudoku and Schulte Table (7.23) and the
games installed as KOReader plugins. "Mostrar na lista" marks which ones
appear. 7.31: no catalog of its own: with Storefront on, a button opens it.

The plugins are not changed: Repouso reads those enabled, asks each
game for the menu item it registers itself and opens through it. Nothing runs outside the tap.
7.24: the list is Repouso's (repouso_gamelist.lua); the last game opened comes
first in it. 7.34: the list may also be a tab of the panel (repouso_tabs.lua).
]]
local Games = {}

-- Repouso's ones: type and name
local MINE = { { "sudoku", "Sudoku" }, { "schulte", "Tabela de Schulte" } }

-- in the folder name or the plugin name
local NAMES = {
    "game", "jogo", "juego", "doku", "chess", "xadrez", "crossword", "cruzadas", "2048", "solitaire", "mahjong",
    "nonogram", "sokoban", "wordle", "wordsearch", "gomoku", "minesweeper", "checkers", "backgammon", "tetris",
    "puzzle", "hangman", "yahtzee", "kakuro", "othello", "reversi", "frotz", "schulte", "inkmate",
    "battleship", "adarkroom",
}
-- the exact folder name: games whose description does not say they are a game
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
-- whole word in the description
local WORDS = { "game", "games", "puzzle", "puzzles", "jogo", "jogos", "juego", "juegos", "solitaire", "chess", "sudoku", "weiqi",
    "interactive fiction" }
-- talk about games, but are not one
local NOT_GAMES = { "controller", "gamepad", "pluginmanager", "tracker", "counter", "aidoku", "score sheet", "scoresheet",
    "dashboard", "skeleton", "chesscourse", "chessboard", "randomizer" }

local function lower(s) return type(s) == "string" and s:lower() or "" end

--- Is this plugin a game? `name`: the folder name, without ".koplugin".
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

-- those that come with KOReader and the home screens: never a game to add
local OWN = {}
for w in ([[
    archiveviewer autodim autofrontlight autostandby autosuspend autoturn autowarmth batterystat bookshortcuts calibre
    cloudstorage coverbrowser coverimage docsettingtweak exporter externalkeyboard gestures hello hotkeys httpinspector
    japanese keepalive kosync movetoarchive newsdownloader opds patchmanagement perceptionexpander profiles
    qrclipboard readtimer SSH statistics systemstat terminal texteditor timesync vocabbuilder wallabag bookshelf
    simpleui storefront repouso
]]):gmatch("%S+") do OWN[w] = true end

--- The enabled plugins: { folder name → module }. KOReader empties its
--- list when closing a book or the library, even when the other screen is already open;
--- those registered on the open screen fill it in.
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

-- ---------------------------------------------------------- the last game
-- { own = type } or { name = folder, text = the name in the list }
local LAST = "games_last"

--- A game was really opened. Stays in memory and goes to disk with the next
--- write (setSoft): losing this does not matter.
local function played(plugin, d)
    if type(plugin) ~= "table" or not plugin.setSoft then return end
    local old = plugin:getSetting(LAST)
    if type(old) == "table" and old.own == d.own and old.name == d.name and old.text == d.text then return end
    plugin:setSoft(LAST, d)
end

--- The item that starts the game: itself or, in a submenu, the first that opens something.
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

-- `copy` records the game on open; with a submenu, its first item that opens something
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

-- known games (up to 7.30, installed from here): folder → name in the person's language
local KNOWN = { solitaire = "Paciência", boardgames = "Jogos de tabuleiro", game2048 = "2048", sokoban = "Sokoban",
    checkers = "Damas", nonogram = "Nonograma", wordsearch = "Caça-palavras",
    slidepuzzle = "Quebra-cabeça de deslizar", merchant = "Mercador" }

--- 7.31.2: a plugin whose menu item says only "Games" looks like our own "Jogos" button:
--- its full name goes in place or, failing that, the folder's.
local GENERIC = { game = true, games = true, jogo = true, jogos = true, juego = true, juegos = true }
local function generic(s) return GENERIC[(lower(s):gsub("[%s%p›…]+", ""))] or false end
local function shownName(name, text, fullname)
    if not generic(text) then return text end
    local T = require("repouso_i18n").T
    if KNOWN[name] then return T(KNOWN[name]) end
    if type(fullname) == "string" and fullname:find("%w") and not generic(fullname) then return fullname end
    local folder = tostring(name):gsub("[_%-%.]+", " ")
    if generic(folder) then return T("Outros jogos") end
    return folder:sub(1, 1):upper() .. folder:sub(2)
end

--- The menu items that open something, among those this plugin registers.
local function entries(name, mod, plugin)
    local menu, out = {}, {}
    pcall(mod.addToMainMenu, mod, menu) -- a broken game does not hide the others
    for _, it in pairs(menu) do
        local text = type(it) == "table" and label(it)
        if text and (it.callback or it.callback_func or it.sub_item_table or it.sub_item_table_func) then
            local copy = {}
            for k, v in pairs(it) do copy[k] = v end
            copy.separator, copy.folder = nil, name
            local d = { name = name, text = text }
            track(plugin, copy, d)
            local shown = shownName(name, text, mod.fullname)
            if shown ~= text then text, copy.text, copy.text_func = shown, shown, nil end
            out[#out + 1] = { key = text:lower() .. "\0" .. tostring(name), item = copy, text = text, last = d }
        end
    end
    return out
end

--- "Paciência", not "Solitaire". Only when the plugin has a single item.
local function knownName(name, mine)
    if #mine ~= 1 or not KNOWN[name] then return end
    local text = require("repouso_i18n").T(KNOWN[name])
    mine[1].text, mine[1].item.text, mine[1].item.text_func = text, text, nil
    mine[1].last.text = text
    mine[1].key = text:lower() .. "\0" .. name
end

local function byKey(a, b) return a.key < b.key end

-- does this plugin appear in the list? Your choice counts more than the guess
local function listed(plugin, name, mod)
    if mod == plugin or type(mod) ~= "table" or type(mod.addToMainMenu) ~= "function" or OWN[name] then return nil end
    local picked = plugin.getSetting and plugin:getSetting("games_picked")
    local on
    if type(picked) == "table" then on = picked[name] end
    if on == nil then on = Games.isGame(name, mod.fullname, mod.description) end
    return on
end

--- The items of enabled games and the other plugins that can be added
--- ({ name, text, on }), in name order. `loaded`: the plugins (folder
--- name → module). `last`: the last game opened, taken out of order (comes back
--- third) to go in front. `brief`: only those in the list; the others are not even asked.
function Games.items(plugin, loaded, last, brief)
    local found, rest, front = {}, {}, nil
    for name, mod in pairs(loaded or Games.loaded(plugin)) do
        local on = listed(plugin, name, mod)
        if on or on == false and not brief then
            local mine = entries(name, mod, plugin)
            pcall(knownName, name, mine)
            for _, e in ipairs(on and mine or {}) do
                if last and not front and last.name == name and last.text == e.last.text then front = e.item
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

--- "Mostrar na lista": each installed plugin toggles on and off.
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

--- 7.23: Repouso's two, with protection.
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

-- what the KOReader menu would pass to whoever it calls
local function quiet() return { closeMenu = function() end, updateItems = function() end } end

--- Starts this item's game; without a clear start, its submenu in KOReader.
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

-- the drawing by what the folder name contains ("=name": only the whole name)…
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
-- … or, failing that, by what the description says
local SAYS = { { "chess", "boardgames" }, { "word game", "wordsearch" }, { "word guessing", "wordsearch" },
    { "card game", "solitaire" }, { "card decision game", "solitaire" }, { "sudoku", "numeros" } }

--- The drawing of an installed game (icons/jogo_*.svg).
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

--- 7.31: opens Storefront through the item it puts in the KOReader menu; nil without it.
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

--- What the list shows: { text, draw, open, key } per game (last opened, Repouso's,
--- installed ones), the plugins to choose, whether there is a last one and Storefront.
function Games.model(plugin, loaded, brief)
    loaded = loaded or Games.loaded(plugin)
    local out, last = {}, lastOf(plugin)
    local found, rest, front = Games.items(plugin, loaded, last, brief)
    local function row(it)
        return { key = it.folder .. ":" .. (label(it) or ""), text = label(it), draw = Games.drawing(it.folder, loaded[it.folder].description), open = function() return open(plugin, it) end }
    end
    if front then out[1] = row(front) end
    for i, it in ipairs(Games.own(plugin)) do
        local mine = last and last.own == MINE[i][1]
        front = front or mine
        table.insert(out, mine and 1 or #out + 1, { key = "repouso:" .. MINE[i][1], text = it.text, draw = "numeros", open = function() return it.callback(quiet()) end })
    end
    for _, it in ipairs(found) do out[#out + 1] = row(it) end
    return out, choices(plugin, rest), front and true or false, Games.store(plugin, loaded)
end

--- 7.34: a game tapped on the Games tab (`key`: from Games.model); gone from there, the list.
function Games.play(plugin, key)
    local ok, list = pcall(Games.model, plugin, nil, true)
    if not ok then list = Games.model(plugin, {}, true) end -- a plugin spoiled the list: ours still open
    for _, g in ipairs(list) do
        if g.key == key then return require("repouso_safe").call("jogo", g.open) end
    end
    return Games.show(plugin)
end

--- Opens the game list (repouso_gamelist.lua). `picking`: straight on "Mostrar na lista".
function Games.show(plugin, loaded, picking)
    return require("repouso_gamelist").open(plugin, function() return Games.model(plugin, loaded) end, picking)
end

return Games
