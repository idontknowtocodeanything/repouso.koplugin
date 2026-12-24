-- 7.23: estabilidade: o segundo Sudoku da mesma tela também fica guardado; nota
-- com "..." no nome; nota apagada com o caderno aberto; imagem cortada; o tempo
-- dos desenhos no envio.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav, UI = require("repouso_vaultnotes"), require("repouso_vaultnav"), require("repouso_handnote_ui")
local Panels, UIManager = require("repouso_panels"), require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "handnote_notes",
    "handnote_app", "sudoku_save", "sudoku_level", "sudoku_best_easy" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local shown = {}
local show0, close0, tick0 = UIManager.show, UIManager.close, UIManager.nextTick
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end
UIManager.nextTick = function() end

T.suite("7.23: estabilidade: Sudoku")
local scr = require("repouso_games_ui").open(plug, "sudoku")
for i = 1, 81 do scr.game.values[i] = scr.game.solution[i] end
scr:won()
scr:onClose()
T.eq(plug:getSetting("sudoku_save"), nil, "terminado: nada a guardar")
scr = require("repouso_games_ui").open(plug, "sudoku")
for i = 1, 81 do scr.game.values[i] = scr.game.solution[i] end
scr:won()
scr:chooseLevel()
shown[#shown].buttons[1][1].callback() -- Fácil
scr:onSuspend()
T.ok(type(plug:getSetting("sudoku_save")) == "table", "Novo depois de resolver: o jogo novo fica guardado")
scr:onClose()

T.suite("7.23: estabilidade: nota e folhas")
local root = TESTDIR .. "/v7230estab"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas' '" .. root .. "/cofre'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos, cofre = VN.localDir(plug), root .. "/maos", root .. "/cofre"
local sc = VN.scope(plug)
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close(); Nav.invalidate() end
local function get(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function ink(p) HN.begin(p, 40, 40, 4); HN.extend(p, 200, 160); HN.finish(p) end
local function sheet(id) local p = HN.new(400, 500); ink(p); assert(HN.save(maos, id, p)); return id end
local A = sheet("2026-05-01-080000")

put(dir .. "/E agora... o quê.md", "# E agora\n")
T.ok(HT.write(plug, sc, "E agora... o quê.md", { A }), "nota com reticências no nome")
T.eq(#HT.loose(plug), 0, "a folha é dela")
HT.drop(plug, A)
T.eq(#HT.ids(get(dir .. "/E agora... o quê.md")), 0, "e apagar a folha tira a linha")
T.eq(HT.noteOf(plug, "local:a/../../b.md"), nil, "fora da pasta, não")

local function open(rel) local s = UI.open(plug, { note = { sc = sc, rel = rel } }); ink(s.page); s.dirty = true; return s end
put(dir .. "/Horta.md", "# Horta\n")
local s = open("Horta.md")
os.remove(dir .. "/Horta.md") -- a sincronização apagou (ou mudou o nome)
s:savePage(true)
local id = s.id
T.ok(not lfs.attributes(dir .. "/Horta.md"), "nota apagada com o caderno aberto: não volta vazia")
T.ok(lfs.attributes(HN.path(maos, id)), "a tinta fica")
local n = #shown
s:onClose()
T.ok(table.concat(HT.loose(plug), ","):find(id, 1, true) and #shown == n + 1, "solta na lista, com o aviso")
s = open("Nova.md")
s:savePage(true)
T.eq(#HT.ids(get(dir .. "/Nova.md")), 1, "a que ainda não existia é criada")
os.remove(dir .. "/Nova.md")
s:press({ new = true }); ink(s.page); s.dirty = true; s:savePage(true)
T.ok(not lfs.attributes(dir .. "/Nova.md"), "e, apagada depois, também não volta")
s:onClose()

T.suite("7.23: estabilidade: o envio dos desenhos")
plug:setSetting("obsidian_vault", cofre)
local vsc = VN.scope(plug, { vault = true })
put(cofre .. "/Mapa.md", "# Mapa\n")
T.ok(HT.write(plug, vsc, "Mapa.md", { A }), "folha numa nota do cofre")
local png = HN.path(maos, A, ".png")
local whole = "\137PNG\r\n\26\n...IEND\174\66\96\130"
local real, made = UI.exportPNG, 0
UI.exportPNG = function(_, p) made = made + 1; put(p, whole); return true end
put(png, "\137PNG\r\n\26\ncortad")
T.eq(#HT.images(plug), 1, "a imagem cortada (queda, disco cheio) é feita de novo")
T.ok(made == 1 and get(png) == whole, "inteira")
HT.images(plug)
T.eq(made, 1, "e a inteira fica como está")
UI.exportPNG = function(_, p) put(p, "\137PNG"); return true end
put(png, "")
T.eq(#HT.images(plug), 0, "sem conseguir fazer: não vai pela metade")
UI.exportPNG = real

plug:setSetting("handnote_notes", nil)
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
UIManager.show, UIManager.close, UIManager.nextTick = show0, close0, tick0
VN._local_made = nil
VN.view = {}
HT.release()
