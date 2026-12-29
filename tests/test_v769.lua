-- 7.6.9: handwritten notes and task rows with the height of a touch target.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local HN = require("repouso_handnote")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = (os.getenv("TESTDIR") or "/tmp") .. "/v769"
os.execute("rm -rf '" .. root .. "'")
plug:setSetting("ics_dir", root)

T.suite("7.6.9: traços")
local p = HN.new(500, 600)
local s = HN.begin(p, 10.4, 20.6, 4)
T.ok(s and s[1] == 10 and s[2] == 21, "começo arredondado")
T.ok(HN.extend(p, 11, 21) == nil, "dedo quase parado não entra")
local x0, y0, x1, y1 = HN.extend(p, 40, 60)
T.ok(x0 == 10 and y0 == 21 and x1 == 40 and y1 == 60, "trecho novo para desenhar")
HN.extend(p, 900, -5)
T.ok(s[5] == 499 and s[6] == 0, "fora da folha fica na borda")
HN.finish(p)
T.ok(p.cur == nil and #p.strokes == 1, "traço terminado")
HN.begin(p, 300, 300, 2); HN.extend(p, 350, 300); HN.finish(p)
T.eq(HN.eraseArea(p, 325, 302, 40), 1, "a borracha tira o traço tocado")
T.eq(#p.strokes, 1, "o outro fica")
HN.begin(p, 5, 5, 7); HN.finish(p)
T.eq(#p.strokes, 2, "um toque vira um ponto")

T.suite("7.6.9: arquivo")
local txt = HN.serialize(p)
T.ok(txt:match("^repouso%-tinta 1 500 600\n"), "cabeçalho")
local q = HN.deserialize(txt)
T.eq(HN.serialize(q), txt, "ida e volta iguais")
local half = HN.deserialize(txt, 250, 300)
T.ok(half.strokes[1][1] == 5 and half.w == 250, "outro tamanho de tela: ajusta")
T.ok(HN.deserialize("lixo") == nil and HN.deserialize(nil) == nil, "arquivo estranho: nada")
T.eq(HN.idLabel("2026-12-22-213005"), "22/12 · 21:30", "nome da página")
T.eq(HN.newId(os.time({ year = 2026, month = 12, day = 22, hour = 21, min = 30, sec = 5 }), { ["2026-12-22-213005"] = true }), "2026-12-22-213005-2", "nome repetido ganha número")
local dir = root .. "/maos"
T.ok(HN.save(dir, "2026-12-22-213005", p), "grava")
T.ok(HN.save(dir, "2026-12-21-080000", q), "grava outra")
T.eq(table.concat(HN.list(dir), ","), "2026-12-21-080000,2026-12-22-213005", "lista em ordem")
T.eq(#HN.load(dir, "2026-12-22-213005").strokes, 2, "lê de volta")
os.remove(HN.path(dir, "2026-12-21-080000"))
local bb = require("ffi/blitbuffer").new(10, 10)
HN.drawSegment(bb, 0, 0, 0, 0, 40, 0, 4, 0)
T.ok(bb.rects >= 20, "o trecho é pintado sem buracos (" .. bb.rects .. ")")

T.suite("7.6.9: tarefas fáceis de tocar")
local V = require("repouso_view")
pcall(V.build, { mode = "standby", now = os.time(), events = {}, books = {} })
local ff = { rf = { size = 20 }, hf = { size = 20 }, sf = { size = 16 } }
local tall = V.taskRowHeight()
local row = V.noteRow({ text = "○ Comprar pão", task = "open", line = 3 }, ff, 400)
T.ok(row:getSize().h >= tall, "na página Notas: " .. row:getSize().h .. " ≥ " .. tall)
local plain = V.noteRow({ text = "Parágrafo" }, ff, 400)
T.ok(plain:getSize().h < tall, "parágrafo não cresce")
V.bands = false
T.ok(V.noteRow({ text = "○ Comprar pão", task = "open", line = 3 }, ff, 400):getSize().h >= tall, "sem faixas também")
V.bands = true
local Panels = require("repouso_panels")
local items = Panels.markdownItems(400, { bg = 0, text = 1, muted = 2, line = 3 }, "- [ ] Ligar\n- [x] Feito", { on_task = function() end })
local ok_h = 0
for _, it in ipairs(items) do
    local w = it.widget or it
    if w.tap_callback and w:getSize().h >= tall then ok_h = ok_h + 1 end
end
T.eq(ok_h, 2, "na janela da nota também")

T.suite("7.6.9: com o Ink Away")
T.ok(plug:inkAway() == nil, "sem o Ink Away: nada")
local calls = {}
local IA = { name = "inkaway" }
function IA:onInkAwayOpen() calls[#calls + 1] = "open"; return true end
function IA:onInkAwayLibrary() calls[#calls + 1] = "library"; return true end
local ia = setmetatable({}, { __index = IA })
plug.ui = plug.ui or {}
plug.ui.inkaway_folder = ia
T.ok(plug:inkAway() == ia, "achado pelo nome, mesmo noutra pasta")
plug:openHandnote()
T.eq(table.concat(calls, ","), "open", "sem openCanvas, pela ação pública dele")
plug.ui.inkaway_folder = nil
plug:setSetting("ics_dir", nil)
