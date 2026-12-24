--[[--
7.22.1: Mais › Jogos: os jogos instalados como plugins do KOReader.

O Repouso não traz jogos nem altera os plugins: lê os que estão ligados,
pede a cada jogo o item de menu que ele mesmo registra e mostra esses itens
no menu do KOReader, por cima do painel. Nada fica guardado e nada roda fora
do toque.
]]
local Games = {}

-- no nome da pasta ou no nome do plugin
local NAMES = {
    "game", "jogo", "juego", "doku", "chess", "xadrez", "crossword", "cruzadas", "2048", "solitaire", "mahjong",
    "nonogram", "sokoban", "wordle", "wordsearch", "gomoku", "minesweeper", "checkers", "backgammon", "tetris",
    "puzzle", "hangman", "yahtzee", "kakuro", "othello", "reversi", "frotz", "schulte", "inkmate",
}
-- palavra inteira na descrição
local WORDS = { "game", "games", "puzzle", "puzzles", "jogo", "jogos", "juego", "juegos", "solitaire", "chess",
    "interactive fiction" }
-- falam de jogos, mas não são um
local NOT_GAMES = { "controller", "gamepad", "pluginmanager", "tracker", "counter", "aidoku", "score sheet", "scoresheet" }

local function lower(s) return type(s) == "string" and s:lower() or "" end

--- Este plugin é um jogo? `name`: o nome da pasta, sem ".koplugin".
function Games.isGame(name, fullname, description)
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

--- Os itens de menu dos jogos ligados, por ordem de nome. `loaded`: os
--- plugins do KOReader (nome da pasta → módulo).
function Games.items(plugin, loaded)
    if not loaded then
        local ok, Loader = pcall(require, "pluginloader")
        loaded = ok and type(Loader) == "table" and Loader.loaded_plugins or {}
    end
    local Safe = require("repouso_safe")
    local found = {}
    for name, mod in pairs(loaded) do
        if mod ~= plugin and type(mod) == "table" and type(mod.addToMainMenu) == "function"
                and Games.isGame(name, mod.fullname, mod.description) then
            local menu = {}
            pcall(mod.addToMainMenu, mod, menu) -- um jogo com defeito não esconde os outros
            for _, it in pairs(menu) do
                local text = type(it) == "table" and label(it)
                if text and (it.callback or it.callback_func or it.sub_item_table or it.sub_item_table_func) then
                    local copy = {}
                    for k, v in pairs(it) do copy[k] = v end
                    copy.separator = nil
                    if type(it.callback) == "function" then copy.callback = Safe.wrap("jogo", it.callback) end
                    found[#found + 1] = { key = text:lower() .. "\0" .. tostring(name), item = copy }
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.key < b.key end)
    local out = {}
    for i, f in ipairs(found) do out[i] = f.item end
    return out
end

--- Abre a lista de jogos (com um só, também: ele pode ter submenu).
function Games.show(plugin, loaded)
    local items = Games.items(plugin, loaded)
    if #items == 0 then
        local T = require("repouso_i18n").T
        local msg = require("ui/widget/infomessage"):new{
            text = T("Nenhum jogo ligado nos plugins do KOReader. Instale um, reinicie o KOReader e ele aparece aqui."),
        }
        require("ui/uimanager"):show(msg)
        return msg
    end
    items.icon = "appbar.tools"
    return plugin:menuOverPanel(items, "jogos")
end

return Games
