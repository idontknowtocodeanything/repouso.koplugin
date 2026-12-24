-- 7.22.1: a nota do dia sem o Obsidian: nas notas locais (só no Kindle), na
-- seção aberta quando há cofre, e as tarefas dela na linha do painel.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local Panels, Plugins, VN = require("repouso_panels"), require("repouso_plugins"), require("repouso_vaultnotes")
local UIManager = require("ui/uimanager")
local root = TESTDIR .. "/v7221"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/base' '" .. root .. "/cofre/.obsidian'")
local old = {}
for _, k in ipairs({ "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned" }) do old[k] = plug:getSetting(k) end
local keep = { show = UIManager.show, made = VN._local_made, view = VN.view }
local shown = {}
UIManager.show = function(_, w) shown[#shown + 1] = w end
VN._local_made = nil
plug:setSetting("ics_dir", root .. "/base")
for _, k in ipairs({ "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned" }) do plug:setSetting(k, nil) end

local function put(path, s) local f = assert(io.open(path, "wb")); f:write(s); f:close() end
local function get(path) local f = io.open(path, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function isFile(p) return lfs.attributes(p, "mode") == "file" end
local day = os.date("%Y-%m-%d")
local here = plug:icsDir():gsub("/+$", "") .. "/notas/" .. day .. ".md"

-- sem cofre
T.ok(not isFile(here), "ainda sem a nota de hoje")
T.ok(Panels.openDaily(plug), "sem cofre: a nota do dia abre")
T.ok(isFile(here), "e fica nas notas locais")
T.ok((get(here) or ""):find("# " .. os.date("%d/%m/%Y"), 1, true), "com a data no título")
T.eq(plug:getSetting("notes_space"), nil, "sem trocar de seção")
put(here, get(here) .. "\n- [ ] Regar as plantas\n- [x] Pão\n")
T.ok(Panels.openDaily(plug), "abre de novo")
T.ok(get(here):find("Regar as plantas", 1, true), "sem apagar o que já estava escrito")

-- a linha do painel e a janela
Plugins.invalidate()
local data = Plugins.summary(plug, nil, os.time())
T.ok(data.daily and data.daily.is_local and #data.daily.open == 1 and data.daily.done == 1, "as tarefas da nota local")
T.eq(Plugins.line(data), "Nota do dia: 1 tarefa", "a linha do painel")
T.ok(VN.toggleTask(plug:icsDir():gsub("/+$", "") .. "/notas", day .. ".md",
    select(2, get(here):match("^(.-)%- %[ %]"):gsub("\n", "")) + 1), "marca a tarefa")
T.eq(#Plugins.summary(plug, nil, os.time()).daily.open, 0, "a linha muda na hora")

-- com o Obsidian desligado, o cofre escolhido antes não muda
plug:setSetting("obsidian_vault", root .. "/cofre"); plug:setSetting("obsidian_off", true)
os.remove(here)
T.ok(Panels.openDaily(plug) and isFile(here), "Obsidian desligado: a nota local")
T.ok(not isFile(root .. "/cofre/" .. day .. ".md"), "e nada no cofre")

-- com cofre: a seção aberta decide
plug:setSetting("obsidian_off", nil); plug:setSetting("notes_space", "local")
os.remove(here)
T.ok(Panels.openDaily(plug) and isFile(here), "em Locais: a nota local")
T.eq(plug:getSetting("notes_space"), "local", "e continua em Locais")
T.ok(not isFile(root .. "/cofre/" .. day .. ".md"), "o cofre fica como estava")
plug:setSetting("notes_space", "vault")
put(root .. "/cofre/.obsidian/daily-notes.json", '{"folder":"Dias","format":"DD-MM-YYYY"}')
T.ok(Panels.openDaily(plug), "em Obsidian: abre")
T.ok(isFile(root .. "/cofre/Dias/" .. os.date("%d-%m-%Y") .. ".md"), "com a pasta e o nome das Notas diárias")
Plugins.invalidate()
data = Plugins.summary(plug, nil, os.time())
T.ok(data.daily and not data.daily.is_local, "com a nota do cofre, vale a do cofre")

-- Fixar embaixo da nota
plug:setSetting("notes_space", "local"); plug:setSetting("notes_pinned", nil)
local ldir = plug:icsDir():gsub("/+$", "") .. "/notas/"
put(ldir .. "Alfa.md", "# Alfa\n\num\n"); put(ldir .. "Beta.md", "# Beta\n\ndois\n")
require("repouso_vaultnav").invalidate()
local Screen, V = require("repouso_screen"), require("repouso_view")
T.ok(Screen.alwaysTap({ note_pin = "Alfa.md" }), "funciona com os toques nas áreas desligados")
plug:runAction({ note_pin = "Alfa.md" })
T.eq(table.concat(plug:getSetting("notes_pinned") or {}, ","), "Alfa.md", "um toque fixa")
local pd = VN.pageData(plug, os.time())
T.ok(pd.list[1].rel == "Alfa.md" and pd.list[1].pinned, "a fixada vai para o alto")
T.ok(pd.note.rel == "Alfa.md" and pd.note.pinned and pd.note.can_pin, "e continua à vista")
plug:runAction({ note_pin = "Alfa.md" })
T.eq(plug:getSetting("notes_pinned"), nil, "outro toque desafixa")
T.eq(VN.pageData(plug, os.time()).note.rel, "Alfa.md", "a nota à vista não muda")
VN.setView("Alfa.md", 3, 7); plug:runAction({ note_pin = "Alfa.md" })
T.eq(VN.view.page, 3, "nem a página dela")
plug:setSetting("notes_pinned", nil)
T.ok(V.noteViewport ~= nil, "a área de leitura existe")

-- Mais › Jogos
local Games = require("repouso_games")
for _, g in ipairs({ { "sudoku" }, { "game2048" }, { "frotz", "Interactive Fiction" }, { "tents", "Tents", "Logic puzzle: no touching" },
    { "textadventure", nil, "Play interactive fiction" } }) do
    T.ok(Games.isGame(g[1], g[2], g[3]), g[1] .. " é um jogo")
end
for _, g in ipairs({ { "kindlebtcontroller", nil, "Bluetooth game controllers" }, { "aidoku" }, { "simpleui", "SimpleUI", "A clean UI" },
    { "gamification_tracker", nil, "x" }, { "bookshelf", "Bookshelf", "Shelves" }, { "statistics" } }) do
    T.ok(not Games.isGame(g[1], g[2], g[3]), g[1] .. " não é um jogo")
end
local played = 0
local function game(items) return { addToMainMenu = function(_, m) for k, v in pairs(items) do m[k] = v end end } end
local loaded = {
    sudoku = game({ sudoku = { text = "Sudoku", separator = true, callback = function() played = played + 1 end } }),
    chess = game({ chess = { text_func = function() return "Chess" end, sub_item_table_func = function() return {} end } }),
    solitaire = { addToMainMenu = function() error("defeito") end },
    kakuro = { addToMainMenu = function(_, m) m.k = { text = "Sem ação" } end },
    simpleui = game({ s = { text = "SimpleUI", callback = function() end } }),
    mahjong = {},
}
local list = Games.items(plug, loaded)
T.eq(#list, 2, "só os jogos que abrem; um com defeito não esconde os outros")
T.ok(list[1].text_func and list[2].text == "Sudoku" and list[2].separator == nil, "por ordem de nome")
list[2].callback()
T.eq(played, 1, "o toque abre o jogo")
local over
plug.menuOverPanel = function(_, items, name) over = { items, name }; return over end
Games.show(plug, loaded)
T.ok(over and #over[1] == 6 and over[1][5].callback and over[1][6].sub_item_table and over[1].icon and over[2] == "jogos", "a lista abre por cima do painel")
over = nil
Games.show(plug, {})
T.ok(over and #over[1] == 3, "sem jogos instalados: os dois do Repouso e o catálogo (7.23)")
plug.menuOverPanel = nil
local dlg, has = plug:showPanelMore(nil), false
for _, r in ipairs(dlg.buttons) do for _, b in ipairs(r) do if (b.text or ""):find("Jogos", 1, true) then has = true end end end
T.ok(has, "o botão fica em Mais")

UIManager.show, VN._local_made, VN.view = keep.show, keep.made, keep.view
for _, k in ipairs({ "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned" }) do plug:setSetting(k, old[k]) end
Plugins.invalidate()
