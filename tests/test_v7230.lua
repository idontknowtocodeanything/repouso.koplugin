-- 7.23: mais jogos reconhecidos e escolhidos à mão, o alfinete, a data das
-- notas e as ligações sem o Obsidian.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local VN, Nav, Games = require("repouso_vaultnotes"), require("repouso_vaultnav"), require("repouso_games")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned", "games_picked" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k) end

T.suite("7.23: jogos")
for _, n in ipairs({ "boggle", "hex", "connect4", "nurikabe", "anagram", "schultetable", "sudokuplus", "go" }) do
    T.ok(Games.isGame(n), n .. " é um jogo")
end
for _, n in ipairs({ "googledrive", "hexeditor", "dicttonote", "quickcalc", "usbtablet", "memobook" }) do
    T.ok(not Games.isGame(n), n .. " não é um jogo")
end
plug:setSetting("games_picked", nil)
local function mod(name, text, path)
    return { path = path, addToMainMenu = function(_, m) m[name] = { text = text, callback = function() end } end }
end
local function names(l) local o = {}; for i, it in ipairs(l) do o[i] = it.text end return table.concat(o, ",") end
local set = { boggle = mod("b", "Boggle"), relogio = mod("r", "Relógio"), calibre = mod("c", "Calibre") }
local list, rest = Games.items(plug, set)
T.eq(names(list), "Boggle", "o reconhecido entra")
T.eq(names(rest), "Boggle,Relógio", "os outros podem ser escolhidos; os do KOReader, não")
local over = Games.show(plug, set)
T.eq(over.buttons[2].label .. "," .. over.buttons[3].label, "Escolher os jogos ›,Mostrar na lista ›", "os botões")
over:press("pick")
T.ok(over.rest[1].on and not over.rest[2].on, "marcados os da lista")
for i = 1, 2 do over:onTapCat(nil, { pos = { x = 60, y = over.rows[i].y + 9 } }) end
T.ok(not over.rest[1].on and over.rest[2].on, "o toque marca e desmarca")
over:onBack()
T.ok(not over.picking and #over.items == 3 and over.items[3].text == "Relógio", "Voltar: à lista, já com a escolha")
T.eq(names((Games.items(plug, set))), "Relógio", "a sua escolha vale mais que o palpite")
plug:setSetting("games_picked", nil)
over = Games.show(plug, { relogio = set.relogio })
T.ok(#over.items == 2 and over.buttons[3].action == "pick", "nenhum reconhecido: dá para escolher")
-- o KOReader esvaziou a lista dele: os registrados no menu e na tela completam
local Loader = package.loaded["pluginloader"]
package.loaded["pluginloader"] = { loaded_plugins = {} }
local ui = plug.ui
plug.ui = { menu = { registered_widgets = { mod("h", "Hex", "plugins/hex.koplugin") } }, mod("s", "Sudoku", "/mnt/us/koreader/plugins/sudoku.koplugin"), { path = 3 }, 7 }
T.eq(names((Games.items(plug))), "Hex,Sudoku", "lista vazia do KOReader: os jogos aparecem igual")
plug.ui, package.loaded["pluginloader"] = ui, Loader

T.suite("7.23: a data das notas")
T.eq(VN.shown("2026-12-24"), "24/12/2026", "a nota do dia")
T.eq(VN.shown("Anotação 24-12-2026 2"), "Anotação 24/12/2026 2", "a sem título")
T.eq(VN.shown("Livro 1984-85 e 12-2026"), "Livro 1984-85 e 12-2026", "o que não é data fica")
local HN, HNotes = require("repouso_handnote"), require("repouso_handnote_notes")
T.eq(HN.idDate("2026-12-22-213005"), "22/12/2026", "a nota à mão")

T.suite("7.23: notas locais: ligar e desenhar")
local root = TESTDIR .. "/v7230"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas'")
for _, k in ipairs(KEYS) do plug:setSetting(k, nil) end
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
local list0 = HN.list
HN.list = function() return { "2026-12-21-080000", "2026-12-22-080000", "2026-12-22-213005" } end
local hand = {}
for _, it in ipairs(HNotes.items(plug, os.time())) do hand[it.id or ""] = it.name .. "|" .. it.when end
HN.list = list0
T.eq(hand["2026-12-21-080000"], "À mão|21/12/2026", "o nome sem repetir a data")
T.eq(hand["2026-12-22-213005"], "À mão 2|22/12/2026", "a segunda do mesmo dia")
local dir = VN.localDir(plug)
local function put(n, s) local f = assert(io.open(dir .. "/" .. n, "wb")); f:write(s); f:close() end
local function get(n) local f = assert(io.open(dir .. "/" .. n, "rb")); local s = f:read("*a"); f:close(); return s end
put("Ideia.md", "# Ideia\n\num\n"); put("Outra.md", "# Outra\n\ndois\n"); put("2026-12-24.md", "# 24/12/2026\n")
Nav.invalidate(); VN._local_made = nil
local data = VN.pageData(plug, os.time())
for _, it in ipairs(data.list) do T.ok(it.when:match("^%d%d/%d%d/%d%d%d%d$"), it.name .. ": dd/mm/aaaa") end
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local show, shown = UIManager.show, {}
UIManager.show = function(_, w) shown[#shown + 1] = w end
local function top() return shown[#shown] end
local function button(p, t) for _, b in ipairs(Popup.allActions(p.buttons)) do if b.text == t then return b end end end
local function texts(p)
    local o = {}
    local function walk(w, d)
        if type(w) ~= "table" or d > 14 then return end
        if type(w.text) == "string" then o[#o + 1] = w.text end
        for _, x in ipairs(w) do walk(x, d + 1) end
    end
    walk(p.pages, 0)
    return table.concat(o, "\n")
end
local function tapOn(p, t)
    local function walk(w, d)
        if type(w) ~= "table" or d > 14 then return end
        if w.tap_callback and texts({ pages = w }):find(t, 1, true) then return w.tap_callback end
        for _, x in ipairs(w) do local f = walk(x, d + 1); if f then return f end end
    end
    local f = walk(p.pages, 0)
    if f then f() end
    return f ~= nil
end
local np = Panels.showNote(plug, "2026-12-24.md")
T.eq(np.title, "24/12/2026", "a janela da nota do dia, com a data como se lê")
T.ok(not texts(np):find("24/12/2026", 1, true), "o título não se repete no corpo")
put("Lista.md", "# Lista\n\n- [ ] pão\n"); Nav.invalidate()
np = Panels.showNote(plug, "Lista.md")
T.ok(texts(np):find("pão", 1, true) and not texts(np):find("Lista", 1, true), "idem numa lista")
tapOn(np, "pão")
T.eq(get("Lista.md"), "# Lista\n\n- [x] pão\n", "e a caixa marca a linha certa")
os.remove(dir .. "/Lista.md"); Nav.invalidate()
local backs = 0
local lp = Panels.noteLinks(plug, "Ideia.md", function() backs = backs + 1 end)
T.ok(button(lp, "+ Ligação") and #Popup.allActions(lp.buttons) == 2, "Ligar e Voltar, sem grafo")
T.ok(not texts(lp):find("Procurar as notas", 1, true), "as que levam a esta já aparecem")
button(lp, "+ Ligação").callback()
T.ok(texts(top()):find("24/12/2026", 1, true) and not texts(top()):find("Ideia", 1, true), "as outras notas, com a data como se lê")
T.ok(tapOn(top(), "Outra"), "um toque liga")
T.eq(get("Ideia.md"), "# Ideia\n\num\n\n[[Outra]]\n", "a ligação vai para o fim")
T.ok(texts(top()):find("Outra", 1, true) and not button(top(), "Grafo"), "a janela volta com ela; nas notas locais, sem Grafo")
button(top(), "Desfazer").callback()
T.eq(get("Ideia.md"), "# Ideia\n\num\n", "Desfazer: a nota volta a ser como era")
T.ok(not button(top(), "Desfazer"), "e o botão sai")
button(top(), "+ Ligação").callback(); tapOn(top(), "Outra")
put("Ideia.md", get("Ideia.md") .. "mais\n")
lp = Panels.noteLinks(plug, "Ideia.md", function() end)
T.ok(not button(lp, "Desfazer"), "a nota mudou depois: nada a desfazer")
button(lp, "+ Ligação").callback()
T.ok(not texts(top()):find("Outra", 1, true), "a já ligada sai da lista")
button(top(), "‹ Voltar").callback()
Nav.invalidate()
lp = Panels.noteLinks(plug, "Outra.md", function() end)
T.ok(texts(lp):find("Ideia", 1, true) and not button(lp, "Grafo"), "do outro lado, a nota que leva a esta")
local mais = {}
for _, b in ipairs(Popup.allActions(Panels.showNote(plug, "Ideia.md").buttons)) do mais[b.text] = true end
T.ok(mais["Ligações"] and not mais["Grafo"], "nem em Mais…")

T.suite("7.23: grafo do cofre: os nomes")
local Graph = require("repouso_graph")
T.ok(Graph.crosses(0, 0, 100, 100, { x = 40, y = 40, w = 20, h = 20 }), "a linha passa pelo nome")
T.ok(not Graph.crosses(0, 0, 100, 100, { x = 60, y = 0, w = 30, h = 20 }), "a linha passa ao lado")
T.ok(not Graph.crosses(0, 0, 10, 10, { x = 40, y = 40, w = 20, h = 20 }), "a linha acaba antes")
local lay = { w = 200, h = 200, cx = 100, cy = 100, nodes = {} }
local n = { id = "a", x = 100, y = 100, r = 8, depth = 0 }
lay.nodes.a, lay.nodes.b = n, { id = "b", x = 100, y = 190, r = 4, depth = 1 }
local spot = Graph.labelSpot(lay, { { a = "a", b = "b" } }, n, { w = 60, h = 14 }, {}, {})
T.ok(spot and spot.y + spot.h < 100, "o nome vai para o lado livre")
T.eq(Graph.labelSpot(lay, {}, n, { w = 60, h = 14 }, { { x = 0, y = 0, w = 200, h = 200 } }, {}), nil, "sem lugar livre: sem nome")

T.suite("7.23: Pomodoro: uma tarefa ou nenhuma")
local Focus, Day = require("repouso_standfocus"), require("repouso_standday")
local list = {}
for i = 1, 7 do list[i] = { title = "Tarefa " .. i, task = { id = "t" .. i, focused = i == 3 or nil } } end
local pick0 = Day.pickTasks
Day.pickTasks = function() return list end
local scr = { plugin = plug }
Focus.tap(scr)
T.ok(scr.menu.focus == "pick" and not scr.focus, "o tomate mostra as tarefas de hoje")
local rows = Focus.cardRows(scr)
T.eq(#rows, 1 + Focus.PICK + 2, "cinco por vez, Outras e a linha de baixo")
T.eq(rows[4][1].text, "Tarefa 3", "na ordem que vem")
scr.menu = rows[7][1].page; rows = Focus.cardRows(scr)
T.eq(rows[2][1].text, "Tarefa 6", "Outras tarefas")
T.eq(rows[4][1].page.from, 1, "e volta ao começo")
rows[3][1].fn()
T.ok(Focus.running(scr) and scr.focus.task.title == "Tarefa 7", "um toque escolhe e começa")
Focus.tap(scr); T.eq(scr.menu.focus, "stop", "correndo: pergunta antes de parar")
scr.focus.step = "wait"; Focus.start(scr); T.eq(scr.focus.task.title, "Tarefa 7", "o foco seguinte segue na mesma")
scr.focus.step = "wait"; scr.menu = { focus = true }; rows = Focus.cardRows(scr)
T.eq(rows[#rows - 1][1].text, "Trocar a tarefa ›", "no fim da pausa, dá para trocar")
scr.menu = rows[#rows - 1][1].page; rows = Focus.cardRows(scr)
T.ok(rows[#rows][2].page and not rows[#rows][2].close, "Cancelar volta ao cartão")
rows[#rows][1].fn(); T.ok(Focus.running(scr) and scr.focus.task == nil, "Só o tempo: nenhuma tarefa")
Focus.stop(scr); list = {}; scr.menu = nil
Focus.tap(scr); T.ok(Focus.running(scr) and not scr.menu, "sem tarefas hoje, começa direto")
Day.pickTasks = pick0
T.eq(lfs.attributes("icons/tomate.svg", "mode"), "file", "o tomate")

T.suite("7.23: o alfinete")
for _, f in ipairs({ "pin", "pin_on" }) do T.eq(lfs.attributes("icons/" .. f .. ".svg", "mode"), "file", f .. ".svg") end
local V = require("repouso_view")
local icon, asked = V.icon, {}
V.icon = function(name) asked[#asked + 1] = name end
VN.setView("Outra.md"); plug:setSetting("notes_pinned", { "Outra.md" })
local pd = VN.pageData(plug, os.time())
T.ok(pd.note.pinned and pd.note.can_pin, "a nota à vista está fixada")
plug:applyMode("full", nil, "panel")
pcall(plug.showStandby, plug, "menu", "notes")
local all = table.concat(asked, " ")
T.ok(all:find("pin_on", 1, true), "o alfinete cheio na fixada")
V.icon = icon
UIManager.show, VN.view, VN._local_made = show, {}, nil
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
Nav.invalidate(); require("repouso_plugins").invalidate()
T.ok(S ~= nil, "fim")
