--[[--
7.22.1: Mais › Jogos: o Sudoku e a Tabela de Schulte do Repouso (7.23) e os
jogos instalados como plugins do KOReader. "Escolher os jogos" abre o catálogo
(repouso_gamecat_ui.lua); "Mostrar na lista" marca quais instalados aparecem.

Os plugins não são alterados: o Repouso lê os que estão ligados, pede a cada
jogo o item de menu que ele mesmo registra e mostra esses itens no menu do
KOReader, por cima do painel. Nada roda fora do toque.
]]
local Games = {}

-- no nome da pasta ou no nome do plugin
local NAMES = {
    "game", "jogo", "juego", "doku", "chess", "xadrez", "crossword", "cruzadas", "2048", "solitaire", "mahjong",
    "nonogram", "sokoban", "wordle", "wordsearch", "gomoku", "minesweeper", "checkers", "backgammon", "tetris",
    "puzzle", "hangman", "yahtzee", "kakuro", "othello", "reversi", "frotz", "schulte", "inkmate",
}
-- o nome exato da pasta: jogos cuja descrição não diz que são um jogo
local EXACT = {}
for w in ([[
    anagram awale boggle bridges cardstation cave codewords connect4 defuser detective dice dominosa dotsandboxes
    doubleornothing estimation fillomino futoshiki galaxies go hanoi havannah hex heyawake hidato hitori kenken
    letterhive letterpyramid lightsout lightup lits mastermind masyu mazeguide memory mentalmath morris mosaic
    mysteryface navalduel netwalk norinori numberlink numletters nurikabe partyquestions poker24 quiz rippleeffect
    shikaku signpost skyscraper slitherlink spellingbee spotdiff starbattle stealthsubs suguru tapa tatami tracks
    tsumego undercover wordladder
    solitaire boardgames game2048 sokoban checkers nonogram wordsearch slidepuzzle merchant
]]):gmatch("%S+") do EXACT[w] = true end
-- palavra inteira na descrição
local WORDS = { "game", "games", "puzzle", "puzzles", "jogo", "jogos", "juego", "juegos", "solitaire", "chess",
    "interactive fiction" }
-- falam de jogos, mas não são um
local NOT_GAMES = { "controller", "gamepad", "pluginmanager", "tracker", "counter", "aidoku", "score sheet", "scoresheet" }

local function lower(s) return type(s) == "string" and s:lower() or "" end

--- Este plugin é um jogo? `name`: o nome da pasta, sem ".koplugin".
function Games.isGame(name, fullname, description)
    if EXACT[lower(name)] then return true end
    local id, desc = lower(name) .. " " .. lower(fullname), lower(description)
    for _, w in ipairs(NOT_GAMES) do
        if id:find(w, 1, true) or desc:find(w, 1, true) then return false end
    end
    for _, w in ipairs(NAMES) do if id:find(w, 1, true) then return true end end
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
local function plugins(plugin)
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

--- Os itens de menu que abrem alguma coisa, dos que este plugin registra.
local function entries(name, mod)
    local menu, out = {}, {}
    pcall(mod.addToMainMenu, mod, menu) -- um jogo com defeito não esconde os outros
    for _, it in pairs(menu) do
        local text = type(it) == "table" and label(it)
        if text and (it.callback or it.callback_func or it.sub_item_table or it.sub_item_table_func) then
            local copy = {}
            for k, v in pairs(it) do copy[k] = v end
            copy.separator = nil
            if type(it.callback) == "function" then
                copy.callback = require("repouso_safe").wrap("jogo", it.callback)
            end
            out[#out + 1] = { key = text:lower() .. "\0" .. tostring(name), item = copy, text = text }
        end
    end
    return out
end

--- O nome do catálogo: quem instalou "Paciência" procura "Paciência", não
--- "Solitaire". Só quando o plugin tem um item só.
local function catalogName(name, mine)
    if #mine ~= 1 then return end
    for _, e in ipairs(require("repouso_gamecat").LIST) do
        if e.folder == name then
            local text = require("repouso_i18n").T(e.name)
            mine[1].text, mine[1].item.text, mine[1].item.text_func = text, text, nil
            mine[1].key = text:lower() .. "\0" .. name
        end
    end
end

local function byKey(a, b) return a.key < b.key end

--- Os itens dos jogos ligados e os outros plugins que dá para acrescentar
--- ({ name, text, on }), por ordem de nome. `loaded`: os plugins (nome da
--- pasta → módulo). A sua escolha (games_picked) vale mais que o palpite.
function Games.items(plugin, loaded)
    local picked = plugin.getSetting and plugin:getSetting("games_picked")
    picked = type(picked) == "table" and picked or {}
    local found, rest = {}, {}
    for name, mod in pairs(loaded or plugins(plugin)) do
        if mod ~= plugin and type(mod) == "table" and type(mod.addToMainMenu) == "function" and not OWN[name] then
            local on = picked[name]
            if on == nil then on = Games.isGame(name, mod.fullname, mod.description) end
            local mine = entries(name, mod)
            pcall(catalogName, name, mine)
            if on then for _, e in ipairs(mine) do found[#found + 1] = e end end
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
    return out, rest
end

--- "Mostrar na lista": uma caixa por plugin instalado.
local function chooser(plugin, rest)
    local T = require("repouso_i18n").T
    local rows = {}
    for i, r in ipairs(rest) do
        rows[i] = { text = r.text, keep_menu_open = true, checked_func = function() return r.on end,
            callback = function()
                r.on = not r.on
                local p = plugin:getSetting("games_picked")
                p = type(p) == "table" and p or {}
                p[r.name] = r.on
                plugin:setSetting("games_picked", p)
            end }
    end
    return { text = T("Mostrar na lista"), sub_item_table = rows }
end

--- 7.23: os dois do Repouso, com proteção.
function Games.own(plugin)
    local T, out = require("repouso_i18n").T, {}
    for i, g in ipairs({ { "sudoku", "Sudoku" }, { "schulte", "Tabela de Schulte" } }) do
        out[i] = { text = T(g[2]), callback = require("repouso_safe").wrap("jogo", function(menu)
            if menu and menu.closeMenu then menu:closeMenu() end
            return require("repouso_games_ui").open(plugin, g[1])
        end) }
    end
    return out
end

--- Abre a lista de jogos: os do Repouso, os instalados, o catálogo e, com o
--- Storefront ligado, o caminho para baixar outros.
function Games.show(plugin, loaded)
    local T = require("repouso_i18n").T
    loaded = loaded or plugins(plugin)
    local items = Games.own(plugin)
    items[#items].separator = true
    local found, rest = Games.items(plugin, loaded)
    for _, it in ipairs(found) do items[#items + 1] = it end
    items[#items].separator = true
    items[#items + 1] = { text = T("Escolher os jogos"), callback = require("repouso_safe").wrap("catálogo de jogos", function(menu)
        if menu and menu.closeMenu then menu:closeMenu() end
        return require("repouso_gamecat_ui").open(plugin)
    end) }
    if rest[1] then items[#items + 1] = chooser(plugin, rest) end
    local store = loaded.storefront
    local open = type(store) == "table" and type(store.addToMainMenu) == "function" and entries("storefront", store)[1]
    if open then
        open.item.text, open.item.text_func = T("Baixar outros jogos (Storefront)"), nil
        items[#items + 1] = open.item
    end
    items.icon = "appbar.tools"
    return plugin:menuOverPanel(items, "jogos")
end

return Games
