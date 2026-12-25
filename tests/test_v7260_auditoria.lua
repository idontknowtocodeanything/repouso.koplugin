-- 7.26: o que a auditoria achou na nota de uma página só, no Pomodoro parado e nos cartões.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local UI, UIManager = require("repouso_handnote_ui"), require("ui/uimanager")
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
local function open(rel) return UI.open(plug, { note = { sc = VN.scope(plug), rel = rel } }) end
local function draw(s, y0, y1)
    local cv = s.canvas
    s:startStroke({ x = cv.x + 30, y = cv.y + y0 }); s:moveTo({ x = cv.x + 160, y = cv.y + y1 }); s:endStroke()
end

T.suite("7.26: auditoria: a folha escrita até o pé")
for name, body in pairs({ Curta = "Comprar pão.\n", Media = ("Uma linha.\n\n"):rep(6) }) do
    put(dir .. "/" .. name .. ".md", "# " .. name .. "\n\n" .. body)
    local s = open(name .. ".md")
    local top = s.text.top
    draw(s, 20, s.canvas.h - 1); s:onClose()
    for i = 1, 3 do
        s = open(name .. ".md")
        T.ok(top > 0 and s.text.top == top and not s.page.scale, name .. " " .. i .. ": o texto continua em cima, sem perder linha")
        draw(s, 20, s.canvas.h - 1); s:onClose()
    end
end

T.suite("7.26: auditoria: texto ao lado da folha (Obsidian)")
local A, B = "2026-05-01-080000", "2026-05-02-080000"
local function emb(id) return "![[" .. id .. ".png]]" end
local p = HN.new(500, 500); HN.begin(p, 30, 30, 3); HN.extend(p, 90, 120); HN.finish(p)
for _, line in ipairs({ emb(A) .. " a receita", "- " .. emb(A), "> ver " .. emb("Anexos/" .. A) .. " aqui", emb(A) .. emb(B) }) do
    os.execute("rm -f '" .. maos .. "'/*"); plug:setSetting(HT.KEY, nil)
    HN.save(maos, A, p)
    put(dir .. "/Lado.md", "# Lado\n\nantes\n\n" .. line .. "\n")
    local s = open("Lado.md")
    T.ok(s.id == A and s.index == 1, line .. ": À mão abre a mesma folha")
    draw(s, 20, 60); s:onClose()
    T.eq(get(dir .. "/Lado.md"), "# Lado\n\nantes\n\n" .. line .. "\n", "e a nota fica como estava")
    T.ok(#HN.list(maos) == 1 and #HT.loose(plug) == 0, "sem folha nova nem solta")
end
T.eq(HT.ids("![[mapa.png]] e ![[" .. A .. ".pdf]]")[1], nil, "outra imagem não é folha")
local cut, n = HT.without("a\n- " .. emb(A) .. " legenda\nb " .. emb(B) .. "\n", { [A] = true })
T.ok(cut == "a\n-  legenda\nb " .. emb(B) .. "\n" and n == 1, "apagada a folha, o texto do lado fica")
T.eq((HT.split("a\n\n" .. emb(A) .. " legenda\n")), "a\n\n" .. emb(A) .. " legenda\n", "e em Editar a linha aparece: tem texto seu")
T.eq((HT.around("x\n" .. emb(A) .. " legenda", A)), "x\n legenda", "na folha, só o texto")

T.suite("7.26: auditoria: nota enorme e .base")
put(dir .. "/Grande.md", "# G\n\n" .. ("palavra ação\n\n"):rep(40000) .. "FIM DA NOTA\n\n" .. emb(A) .. "\n")
HN.save(maos, A, p); plug:setSetting(HT.KEY, nil)
local s = open("Grande.md")
T.ok(s.id == A and s:noteText():match("FIM DA NOTA%s*$"), "mais de 512 KB: a folha mostra o fim da nota")
T.ok(#s:noteText() < 20000, "sem ler tudo")
s:onClose()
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
T.eq(hand("Nota.md").note_hand, "Nota.md", "À mão é a da nota mostrada")
T.ok(hand("Tabela.base").note_draw and not hand("Tabela.base").note_hand, "numa .base (tabela do Obsidian), o caderno: nada é escrito nela")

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
