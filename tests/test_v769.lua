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
T.eq(HN.eraseAt(p, 325, 302), 1, "a borracha tira o traço tocado")
T.eq(#p.strokes, 1, "o outro fica")
T.ok(HN.undo(p) and #p.strokes == 2, "desfaz a borrachada")
T.ok(HN.undo(p) and #p.strokes == 1, "desfaz o traço")
T.ok(HN.redo(p) and #p.strokes == 2, "refaz o traço")
T.ok(HN.redo(p) and #p.strokes == 1, "refaz a borrachada")
T.ok(not HN.redo(p), "nada mais a refazer")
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
HN.delete(dir, "2026-12-21-080000")
T.eq(#HN.list(dir), 1, "apaga")
local bb = require("ffi/blitbuffer").new(10, 10)
HN.drawSegment(bb, 0, 0, 0, 0, 40, 0, 4, 0)
T.ok(bb.rects >= 20, "o trecho é pintado sem buracos (" .. bb.rects .. ")")
bb.rects = 0
HN.drawPaper(bb, 0, 0, 400, 400, "grid", 40, 0)
T.eq(bb.rects, 18, "quadriculado: 9 linhas e 9 colunas")

T.suite("7.6.9: a tela")
local UI = require("repouso_handnote_ui")
local scr = UI.NoteScreen:new{ plugin = plug, isLoose = function() return false end }
T.ok(scr.ges_events.PanNote and scr.ges_events.TapNote, "ouve o dedo")
T.ok(scr.btn_h >= 52 and scr.nav_h >= 52, "botões grandes (" .. scr.btn_h .. ")")
T.eq(scr.index, 1, "abre na última página")
local cv = scr.canvas
local n0 = #scr.page.strokes
scr:onTouchNote(nil, { pos = { x = cv.x + 200, y = cv.y + 300 } })
scr:onPanNote(nil, { pos = { x = cv.x + 260, y = cv.y + 340 } })
scr:onPanReleaseNote()
T.eq(#scr.page.strokes, n0 + 1, "desenha um traço")
T.ok(scr.dirty, "a página mudou")
local function btn(kind, v)
    if scr.panel then
        for _, it in ipairs(scr.panel.items) do
            for _, c in ipairs(it.cells or { it }) do
                if c.action and c.action[kind] ~= nil and (v == nil or c.action[kind] == v) then return c end
            end
        end
    end
    for _, b in ipairs(scr.buttons) do if b.action[kind] then return b end end
end
local tap = function(kind, v) local b = btn(kind, v); scr:onTapNote(nil, { pos = { x = b.x + 2, y = b.y + 2 } }) end
tap("pen")
T.ok(scr.panel and scr.panel.kind == "pen", "7.7: a caneta já escolhida, o toque abre a espessura")
tap("set_size", 4)
T.ok(scr.panel and scr.panel.kind == "pen", "7.9: o tamanho muda com a folha aberta (para ver)")
T.eq(scr.size, 4, "caneta grossa")
T.eq(plug:getSetting("handnote_size"), 4, "o tamanho fica guardado")
tap("set_pen", "pencil")
T.ok(scr.panel == nil and scr.pen_kind == "pencil", "escolher a caneta fecha a folha")
tap("pen"); tap("set_pen", "fine")
tap("undo")
T.eq(#scr.page.strokes, n0, "desfaz")
tap("redo")
tap("new")
T.ok(scr.index == nil and HN.empty(scr.page), "página nova")
T.eq(#HN.list(dir), 1, "a de antes foi gravada")
local f = io.open(dir .. "/2026-12-22-213005.png", "rb")
T.ok(f ~= nil, "com a imagem PNG ao lado"); if f then f:close() end
tap("new")
T.ok(scr.index == nil, "nova de novo não cria página vazia")
scr:onTouchNote(nil, { pos = { x = cv.x + 10, y = cv.y + 10 } }); scr:onPanReleaseNote()
tap("prev")
T.eq(#HN.list(dir), 2, "trocar de página grava a nova")
T.ok(scr.index ~= nil, "volta a uma página gravada")
-- (the new page is named after local time: the order changes with the time zone)
for i, id in ipairs(scr.ids) do if id == "2026-12-22-213005" then scr:openPage(i) end end
T.eq(scr.id, "2026-12-22-213005", "abre a página escolhida")
tap("eraser")
T.ok(scr.erasing, "borracha ligada")
scr:onTouchNote(nil, { pos = { x = cv.x + 230, y = cv.y + 320 } }); scr:onPanReleaseNote()
T.eq(#scr.page.strokes, n0, "a borracha apaga o traço")
tap("close")
T.eq(#HN.load(dir, "2026-12-22-213005").strokes, n0, "fechar grava")
scr:onCloseWidget()
T.ok(scr.frame == nil, "a imagem da tela é liberada")
T.ok(type(plug.openHandnote) == "function" and plug.onRepousoHandnote, "abre pelo menu e por gesto")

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
plug:openHandnote(true)
T.eq(table.concat(calls, ","), "open,library", "abre a folha e a biblioteca do Ink Away")
plug:setSetting("handnote_app", "repouso")
local mine = plug:openHandnote()
T.ok(#calls == 2 and type(mine) == "table" and mine.name == "repouso_handnote", "escolhido o do Repouso: abre o caderno leve")
plug:setSetting("handnote_app", nil)
function IA:onInkAwayOpen() error("quebrou") end
local fb = plug:openHandnote()
T.ok(type(fb) == "table" and fb.name == "repouso_handnote", "o Ink Away falhou: abre o caderno do Repouso")
plug.ui.inkaway_folder = nil
plug:setSetting("ics_dir", nil)
