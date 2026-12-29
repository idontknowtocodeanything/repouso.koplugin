-- 7.26: what the audit found in the single-page note, the paused Pomodoro and the cards.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local UIManager = require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "notes_space", "handnote_notes", "panel_task_groups_hidden" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7260a"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos = VN.localDir(plug), root .. "/maos"
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close(); Nav.invalidate() end
local function get(p) local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return s end
local show0, close0, tick0 = UIManager.show, UIManager.close, UIManager.nextTick
UIManager.show = function() end
UIManager.close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end
UIManager.nextTick = function() end
T.suite("7.26: auditoria: texto ao lado da folha (Obsidian)")
local A, B = "2026-05-01-080000", "2026-05-02-080000"
local function emb(id) return "![[" .. id .. ".png]]" end
local p = HN.new(500, 500); HN.begin(p, 30, 30, 3); HN.extend(p, 90, 120); HN.finish(p)
for _, line in ipairs({ emb(A) .. " a receita", "- " .. emb(A), "> ver " .. emb("Anexos/" .. A) .. " aqui", emb(A) .. emb(B) }) do
    os.execute("rm -f '" .. maos .. "'/*"); plug:setSetting(HT.KEY, nil)
    HN.save(maos, A, p)
    put(dir .. "/Lado.md", "# Lado\n\nantes\n\n" .. line .. "\n")
    HT.learn(plug, VN.scope(plug), "Lado.md")
    T.eq(get(dir .. "/Lado.md"), "# Lado\n\nantes\n\n" .. line .. "\n", "e a nota fica como estava")
    T.ok(#HN.list(maos) == 1 and #HT.loose(plug) == 0, "sem folha nova nem solta")
end
T.eq(HT.ids("![[mapa.png]] e ![[" .. A .. ".pdf]]")[1], nil, "outra imagem não é folha")
local cut, n = HT.without("a\n- " .. emb(A) .. " legenda\nb " .. emb(B) .. "\n", { [A] = true })
T.ok(cut == "a\n-  legenda\nb " .. emb(B) .. "\n" and n == 1, "apagada a folha, o texto do lado fica")
T.eq((HT.split("a\n\n" .. emb(A) .. " legenda\n")), "a\n\n" .. emb(A) .. " legenda\n", "e em Editar a linha aparece: tem texto seu")

T.suite("7.26: auditoria: nota enorme e .base")
put(dir .. "/Grande.md", "# G\n\n" .. ("palavra ação\n\n"):rep(40000) .. "FIM DA NOTA\n\n" .. emb(A) .. "\n")
T.ok(#VN.readEnd(dir, "Grande.md") < 600 * 1024 and VN.readEnd(dir, "Grande.md"):find("FIM DA NOTA", 1, true), "mais de 512 KB: só o fim")
T.eq(VN.readEnd(dir, "Lado.md"), get(dir .. "/Lado.md"), "a nota comum, inteira")
T.eq(VN.readEnd(dir, "Nenhuma.md"), nil, "sem a nota, nada")
local DV = require("repouso_view")
local function hand(rel)
    local got
    local r0 = DV.actionRow
    DV.actionRow = function(a, w) for _, x in ipairs(a) do if x[1] == "Nota à mão" then got = x[2] end end return r0(a, w) end
    DV._buildNotesPage({ notes = { configured = true, space = "local", mode = "note", list = {},
        note = { rel = rel, name = "x", blocks = {} } }, mode = "standby", now = os.time() }, 560, 700)
    DV.actionRow = r0
    return got
end
T.ok(hand("Nota.md").note_draw, "7.34.1: Nota à mão é uma folha nova, também com uma nota mostrada")
T.ok(hand("Tabela.base").note_draw, "numa .base (tabela do Obsidian), o caderno: nada é escrito nela")

T.suite("7.26: auditoria: o Pomodoro parado não segura a tela de onde saiu")
local Focus = require("repouso_standfocus")
do
    local scr = { plugin = { getSetting = function() end, setSetting = function() end } }
    Focus.start(scr, false); Focus.toggle(scr); Focus.leave(scr)
    T.ok(Focus.kept, "parado: espera a volta")
end
collectgarbage(); collectgarbage()
T.eq(Focus.kept.from.plugin, nil, "a tela antiga sai da memória")
local back = { plugin = plug }
Focus.back(back)
T.ok(Focus.held(back) and back.focus.last == nil, "e ele volta parado")

T.suite("7.26: auditoria: o cartão Tarefas muda com o que mostra")
local D, MW = require("repouso_cards_data"), require("repouso_mindwtr")
local load0, src0 = MW.load, plug.tasksSource
local list = { { title = "Regar", status = "next" } }
MW.load = function() return list, os.time() end
plug.tasksSource = function() return "mindwtr" end
plug:setSetting("panel_task_groups_hidden", { next = true })
D.reset(); local sig = D.signature(plug, "tasks")
list = { { title = "Podar", status = "next" } }
D.reset(); T.ok(D.signature(plug, "tasks") ~= sig, "também num grupo escondido da página Hoje")
D.reset(); T.eq(#D.allTasks(plug, os.time()), 0, "que o cartão Repouso continua sem mostrar")
MW.load, plug.tasksSource = load0, src0
D.reset()

UIManager.show, UIManager.close, UIManager.nextTick = show0, close0, tick0
VN.view, VN._local_made = {}, nil
HT.release()
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
Nav.invalidate(); require("repouso_plugins").invalidate()
