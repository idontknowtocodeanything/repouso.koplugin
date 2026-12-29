-- 7.9: handwritten notes (and Ink Away notebooks) on the Notes page, editing Mindwtr
-- tasks, the open book on screens without a cover and the Bookshelf card in
-- low cells (list mode).
local T = require("testlib")
require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Dashboard = require("main")
local V = require("repouso_view")
local HN = require("repouso_handnote")
local HNotes = require("repouso_handnote_notes")
local Mindwtr = require("repouso_mindwtr")
local HttpClient = require("repouso_http")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v790"
os.execute("rm -rf '" .. root .. "'")
os.execute("mkdir -p '" .. root .. "/ia'")
plug:setSetting("ics_dir", root)

local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    for _, k in ipairs({ "widget", "child" }) do if type(w[k]) == "table" then texts(w[k], acc, seen) end end
    return acc
end

T.suite("7.9: notas à mão na lista da página Notas")
local dir = root .. "/maos"
local p = HN.new(300, 400)
HN.begin(p, 20, 20, 4); HN.extend(p, 200, 200); HN.finish(p)
T.ok(HN.save(dir, "2026-03-01-090000", p), "uma página do caderno do Repouso")
-- an Ink Away notebook (its format: a data-only "return { ... }")
local book = root .. "/ia/Repouso.inkaway"
local f = io.open(book, "w")
f:write('return {w=1000,h=1400,kind="notebook",pages={',
    '{modified=1,ops={{kind="ink",width=4,pts={10,10,300,300}}}},',
    '{modified=5,ops={{kind="ink",width=6,pts={100,100,900,1200},color={0,0,0}},',
    '{kind="shape",shape="rect",width=3,pts={50,50,400,300}},{kind="erase",width=20,pts={500,500,520,520}}}}}}')
f:close()
plug:setSetting("handnote_inkaway_path", book)
local items = HNotes.items(plug)
T.eq(#items, 2, "a página do Repouso e o caderno do Ink Away")
local kinds = {}
for _, it in ipairs(items) do kinds[it.hand] = it end
T.ok(kinds.repouso and kinds.repouso.rel == "hand:2026-03-01-090000", "rel hand:<id>")
T.ok(kinds.inkaway and kinds.inkaway.rel == "ink:" .. book, "rel ink:<caminho>")
T.ok(HNotes.isHand("hand:x") and HNotes.isHand("ink:/a") and not HNotes.isHand("Nota.md"), "isHand")
local merged = HNotes.merge({ { rel = "a.md", mtime = 1, pinned = true }, { rel = "b.md", mtime = os.time() + 99 } }, items, false, 3)
T.eq(merged[1].rel, "a.md", "a fixada continua em cima")
T.eq(#merged, 3, "o teto da lista vale")

T.suite("7.9: o caderno do Ink Away lido sem executar código")
local evil = root .. "/ia/mau.inkaway"
f = io.open(evil, "w"); f:write('return { w = 10, h = 10, x = os.execute("touch ' .. root .. '/pwned") }'); f:close()
T.eq(HNotes.loadInkAway(evil), nil, "um arquivo com código não é lido")
T.ok(io.open(root .. "/pwned") == nil, "e nada rodou")
local data = HNotes.loadInkAway(book)
T.ok(data and data.w == 1000, "o caderno bom é lido")
local page, ni, nt = HNotes.newestPage(data)
T.ok(ni == 2 and nt == 2 and page.modified == 5, "a página mais nova (pela data)")
local bb = HNotes.renderInkAway(page, 1000, 1400, 200, 280, false)
T.ok(bb and bb:getWidth() <= 200 and bb:getHeight() <= 280, "desenhada no tamanho pedido")
local crop = HNotes.renderInkAway(data.pages[1], 1000, 1400, 500, 700, true)
T.ok(crop and crop:getWidth() < 400 and crop:getHeight() < 400, "no bloqueio: só a parte escrita, sem esticar")
T.eq(HNotes.renderInkAway({ ops = {} }, 10, 10, 10, 10), nil, "página vazia: nada")

T.suite("7.9: a página Notas mostra a nota à mão")
local VN = require("repouso_vaultnotes")
plug:setSetting("obsidian_vault", nil)
VN.setView("hand:2026-03-01-090000")
local d = VN.pageData(plug)
local seen_hand = false
for _, it in ipairs(d.list or {}) do if it.hand then seen_hand = true end end
T.ok(seen_hand, "as notas à mão entram na lista")
T.ok(d.note and d.note.hand == "repouso" and d.note.rel == "hand:2026-03-01-090000", "a escolhida vai para a área de leitura")
local f9 = { sf = require("ui/font"):getFace("cfont", 12), rf = require("ui/font"):getFace("cfont", 14), af = require("ui/font"):getFace("cfont", 14) }
local okv, vw, vh = pcall(V.handnoteViewport, d.note, 400, 500, f9)
T.ok(okv and vw and vh and vh <= 500, "a área de leitura desenha a página (" .. tostring(okv and vh or vw) .. ")")
local ctxn = plug:buildContext("standby")
ctxn.pages, ctxn.page, ctxn.notes = V.PAGES, "notes", d
local page_view = V.build(ctxn)
local tap
for _, h in ipairs(page_view.repouso_hits or {}) do
    if h.action and h.action.note == "hand:2026-03-01-090000" then tap = true end
end
T.ok(tap, "tocar na página abre a nota à mão")
local bb1 = HNotes.preview(plug, "hand:2026-03-01-090000", 300, 300)
local bb2 = HNotes.preview(plug, "hand:2026-03-01-090000", 300, 300)
T.ok(bb1 and rawequal(bb1, bb2), "a imagem fica na memória enquanto a página não muda")
T.ok(HNotes.preview(plug, "ink:" .. book, 300, 400) ~= nil, "o caderno do Ink Away também")
T.eq(HNotes.preview(plug, "hand:../../etc", 300, 300), nil, "id estranho: nada")
do -- 7.18: the image does not stay in memory after closing the panel; on low memory, Ink Away is not drawn
    local released, real = 0, HNotes.release
    HNotes.release = function() released = released + 1; real() end
    plug:showStandby()
    local before = released
    plug.standby_screen:onCloseWidget()
    HNotes.release = real
    T.eq(released, before + 1, "fechar o painel solta a imagem da nota")
    local D = package.loaded["repouso_main"]
    D.low_memory = true
    T.eq(HNotes.preview(plug, "ink:" .. book, 310, 400), nil, "pouca memória: sem a imagem do Ink Away")
    D.low_memory = nil
end
HNotes.release()

T.suite("7.9: o bloqueio usa a página nova do caderno do Ink Away")
local HL = Dashboard.HandnoteLock
local now = os.time()
require("libs/libkoreader-lfs").touch(book, now + 60, now + 60)
local c = HL.newest(dir, true, plug)
T.ok(c and c.kind == "notebook" and c.path == book, "o caderno mais novo que a página")
T.ok(HL.newest(dir, false, plug).kind == "repouso", "sem o Ink Away no bloqueio: a do Repouso")

T.suite("7.9: editar tarefa do Mindwtr (só os campos dela)")
local DOC = [[{"version":3,"tasks":[
 {"id":"t1","title":"Comprar pão","status":"next","dueDate":"2026-01-05T09:30","startTime":"2026-01-02","rev":2,"updatedAt":"x"},
 {"id":"t2","title":"Feita","status":"done","updatedAt":"x"}
],"projects":[]}]]
local NOW = 1797562800
local out = {}
local new, why = Mindwtr.editInText(DOC, "t1", { title = "Comprar pão integral", due = "2026-01-09", start = "", description = "linha 1\nlinha 2" }, NOW, out)
T.ok(new ~= nil, "muda (" .. tostring(why) .. ")")
local dd = HttpClient.decodeJSON(new)
local t1 = dd and dd.tasks[1]
T.eq(t1 and t1.title, "Comprar pão integral", "o nome")
T.eq(t1 and t1.dueDate, "2026-01-09T09:30", "o prazo muda de dia e a hora fica")
T.eq(t1 and t1.startTime, nil, "o início sai")
T.eq(t1 and t1.description, "linha 1\nlinha 2", "a descrição com quebra de linha")
T.eq(t1 and t1.rev, 3, "rev sobe")
T.eq(dd and dd.tasks[2].title, "Feita", "a outra tarefa fica igual")
local _, check = Mindwtr.editOp("t1", { title = "Comprar pão integral", due = "2026-01-09", start = "" }, NOW)
local edit2 = Mindwtr.editOp("t1", { title = "Comprar pão integral", due = "2026-01-09", start = "" }, NOW)
local new2 = edit2(DOC)
T.ok(new2 and select(2, Mindwtr.editOp("t1", { title = "Comprar pão integral" }, NOW)) ~= nil, "par edit/check")
local e3, c3 = Mindwtr.editOp("t1", { due = "2026-02-01" }, NOW)
local n3 = e3(DOC)
T.ok(c3(HttpClient.decodeJSON(n3)), "a conferência aceita o que foi gravado")
T.ok(not c3(HttpClient.decodeJSON(DOC)), "e recusa o arquivo antigo")
T.ok(check ~= nil, "check existe")
T.eq(select(2, Mindwtr.editInText(DOC, "t1", { title = "  " }, NOW)), "sem título", "nome vazio não vale")
T.eq(select(2, Mindwtr.editInText(DOC, "t2", { title = "x" }, NOW)), "já feita", "tarefa feita não muda")
T.eq(select(2, Mindwtr.editInText(DOC, "t1", {}, NOW)), "nada a mudar", "nada para mudar")
T.eq(Mindwtr.editFields({ due = "amanhã" }).due, "", "data estranha vira 'sem data'")

T.suite("7.9: a edição sem Wi-Fi vai para a fila (uma por tarefa)")
local Queue = require("repouso_mwqueue")
plug:setSetting("mindwtr_queue", nil)
T.ok(Queue.pushEdit(plug, "t1", "Comprar", { title = "A" }), "na fila")
T.ok(Queue.pushEdit(plug, "t1", "Comprar", { due = "2026-01-09" }), "a segunda junta")
local q = Queue.list(plug)
T.eq(#q, 1, "uma só")
T.ok(q[1].fields.title == "A" and q[1].fields.due == "2026-01-09", "os campos das duas")
T.eq(Queue.pending(plug, "t1"), nil, "a edição não bloqueia Feita/Amanhã")
T.eq(Queue.edits(plug, "t1").title, "A", "a janela abre com o que espera envio")
plug:setSetting("mindwtr_queue", nil)
local Panels = require("repouso_panels")
T.ok(type(Panels.editTask) == "function", "a janela de edição carregou")
local diff = Panels.taskEditDiff({ title = "a", due = "", start = "", description = "" }, { title = "a", due = "2026-01-01", start = "", description = "" })
T.ok(diff and diff.due == "2026-01-01" and diff.title == nil, "só o que mudou é gravado")
T.eq(Panels.taskEditDiff({ title = "a" }, { title = "a" }), nil, "nada mudou: nada")

T.suite("7.9: o livro aberto nas telas sem capa")
local function lockCtx(tpl, extra)
    local ctx = { mode = "screensaver", template = tpl, lock_hint = "Deslize para desbloquear", today = {}, calendars = {}, events = {},
        open_book = { title = "Um Livro Inventado", percent = 0.42, file = "/livros/x.epub" } }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return ctx
end
local okf, foot = pcall(V.lockFooterBook, lockCtx("minimal"), 560)
local ft = okf and table.concat(texts(foot), "|") or tostring(foot)
T.ok(ft:find("Um Livro Inventado", 1, true) and ft:find("42%", 1, true), "título e progresso acima do rodapé")
T.ok(ft:find("desbloquear", 1, true) ~= nil, "o rodapé continua")
local okc, fc = pcall(V.lockFooterBook, lockCtx("cover"), 560)
T.ok(okc and not table.concat(texts(fc), "|"):find("Um Livro Inventado", 1, true), "com capa: não repete")
local oks, fs = pcall(V.lockFooterBook, lockCtx("sheet", { sheet_book = { title = "Um Livro Inventado" } }), 560)
T.ok(oks and not table.concat(texts(fs), "|"):find("Um Livro Inventado", 1, true), "o Dia com a faixa do livro: não repete")
T.ok(plug:getSetting("lock_open_book") ~= false, "ligado de início")

T.suite("7.9: cartão do Bookshelf em célula baixa (modo lista)")
local BS = require("repouso_bookshelf")
local spec = assert(loadfile("bookshelf_modules/repouso_today.lua"))("bookshelf_modules")
local real_sum = BS.summary
BS.summary = function() return { date = "terça", temp = "12°", desc = "Nublado",
    events = { { time = "09:00", title = "Compromisso", day = "" }, total = 3 }, tasks = { "Uma tarefa", total = 1 } } end
local fake = setmetatable({}, { __index = Dashboard })
local Font = require("ui/font")
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    sc = function(sv) return function(x) return math.max(1, math.floor(x * (sv or 100) / 100 + 0.5)) end end,
    face = function(size, sv) return Font:getFace("cfont", math.floor(size * (sv or 100) / 100)) end,
    plugin = function() return fake end,
}
local okl, low = pcall(spec.render, { width = 560, scale = 100, height = 40, shape = "wide", card = {} })
local lt = okl and table.concat(texts(low), "|") or tostring(low)
T.ok(okl and low:getSize().h <= 40, "cabe na altura (" .. tostring(okl and low:getSize().h) .. ")")
T.ok(lt:find("Compromisso", 1, true) and lt:find("12°", 1, true) and lt:find("+2", 1, true), "numa linha: " .. lt)
package.loaded["lib/bookshelf_module_kit"] = nil
BS.summary = real_sum

T.suite("7.9: aba Mais em grupos")
plug.hasSources = function() return true end -- 7.24: with nothing configured, it is the guided setup
local okm, more = pcall(plug.showPanelMore, plug, nil)
plug.hasSources = nil
T.ok(okm and more, "abre")
local rows = more and more.buttons or {}
T.eq(more and more.title, "Mais", "título curto")
T.eq(rows[1] and rows[1][1].text, "Atualizar agora", "7.10: atualizar primeiro")
for _, r in ipairs(rows) do for _, b in ipairs(r) do T.ok(b.text ~= "Nota à mão", "7.26.1: escrever é na aba Notas") end end
T.eq(#rows, 3, "7.26.1: três linhas, em pares")
T.ok(rows[2] and rows[2][1].text == "Receitas ›" and rows[2][2].text:find("^Jogos") ~= nil, "7.26: Receitas e Jogos na mesma linha")
T.ok(rows[#rows] and #rows[#rows] == 2 and rows[#rows][2].text == "Ajustes do painel" and not rows[#rows - 1][1].text:find("Sudoku", 1, true), "7.26: embaixo, só os ajustes")
T.eq(rows[3][1].text, "Modelos ›", "7.32: os dois modelos num botão")
do -- 7.17: the layout list opened from More goes back window by window and shows the Today page
    local UIManager = require("ui/uimanager")
    local shown, o_show = nil, UIManager.show
    UIManager.show = function(_, w) shown = w end
    local scr = { page = "notes", render = function() end }
    local keep, mode = plug.standby_screen, plug:currentMode("panel")
    plug.standby_screen = scr
    local pop = require("repouso_panels").showModePicker(plug, scr, "panel")
    T.ok(pop and pop.buttons[1].text == "‹ Modelos", "‹ Modelos")
    pop.buttons[1].callback(); T.eq(shown.title, "Modelos", "volta para Modelos")
    T.eq(shown.buttons[1].text, "‹ Mais", "‹ Mais")
    shown.buttons[1].callback(); T.eq(shown.title, "Mais", "volta para Mais")
    plug.standby_screen, UIManager.show = keep, o_show
    if mode then plug:applyMode(mode, nil, "panel") end
end

T.suite("7.9: toque direto na folha (sem esperar o gesto)")
local Raw = require("repouso_handnote_raw")
local gd = { contacts = {} }
function gd:getContact(s) return self.contacts[s] end
function gd:feedEvent(tevs) self.got = tevs end
function gd:dropContacts() self.dropped = true end
local orig_feed = gd.feedEvent
local log = {}
local owner = {
    rawCanOwn = function(_, x, y) return y > 100 end,
    rawDown = function(_, x, y) log[#log + 1] = "down " .. x .. "," .. y end,
    rawMove = function(_, x, y) log[#log + 1] = "move " .. x .. "," .. y end,
    rawUp = function(_, cancel) log[#log + 1] = cancel and "cancel" or "up" end,
    rawFlush = function() end,
    rawUndo = function() log[#log + 1] = "undo" end,
}
local r = Raw.install(owner, { input = { gesture_detector = gd } }, nil)
T.ok(r and gd.feedEvent ~= orig_feed, "liga no detector de gestos")
local function tv(ms) return { sec = math.floor(ms / 1000), usec = (ms % 1000) * 1000 } end
gd:feedEvent({ { slot = 0, id = 1, x = 50, y = 200, timev = tv(1000) } })
T.eq(#gd.got, 0, "o dedo na folha não vai para os gestos")
T.eq(#log, 0, "espera um pouco antes de desenhar (pode ser um toque de dois dedos)")
gd:feedEvent({ { slot = 0, id = 1, x = 52, y = 201, timev = tv(1010) } })
T.eq(#log, 0, "um tremido não começa")
gd:feedEvent({ { slot = 0, id = 1, x = 60, y = 210, timev = tv(1020) } })
T.eq(log[1], "down 50,200", "começa onde o dedo pousou")
T.ok(log[#log] == "move 60,210", "com os pontos por onde passou")
gd:feedEvent({ { slot = 0, id = -1, timev = tv(1030) } })
T.eq(log[#log], "up", "o dedo sai: o traço termina")
T.eq(#gd.got, 0, "e a saída também não vira gesto")
log = {}
gd:feedEvent({ { slot = 0, id = 2, x = 50, y = 50, timev = tv(2000) } })
T.eq(#gd.got, 1, "na barra: vai para os gestos")
gd:feedEvent({ { slot = 0, id = -1, timev = tv(2010) } })
gd:feedEvent({ { slot = 0, id = 3, x = 100, y = 300, timev = tv(3000) } })
gd:feedEvent({ { slot = 0, id = 3, x = 100, y = 300, timev = tv(3080) } })
T.eq(#log, 0, "7.10: parado, espera (pode ser a palma)")
gd:feedEvent({ { slot = 0, id = -1, timev = tv(3200) } })
T.eq(log[1], "down 100,300", "um toque curto: um ponto")
log = {}
gd:feedEvent({ { slot = 0, id = 4, x = 100, y = 300, timev = tv(4000) } })
gd:feedEvent({ { slot = 1, id = 5, x = 300, y = 300, timev = tv(4010) } })
T.eq(#log, 0, "dois dedos logo: nada desenhado")
gd:feedEvent({ { slot = 0, id = -1, timev = tv(4100) }, { slot = 1, id = -1, timev = tv(4100) } })
T.eq(table.concat(log, "|"), "undo", "os dois saem: desfazer (e só)")
owner.rawCanOwn = function() error("falha de teste") end
gd:feedEvent({ { slot = 0, id = 6, x = 100, y = 300, timev = tv(5000) } })
T.ok(r.off and #gd.got == 1, "um erro desliga o toque direto e os gestos continuam")
Raw.uninstall(r)
T.ok(gd.feedEvent == orig_feed and gd.dropContacts ~= nil, "desliga ao fechar o caderno")

T.suite("7.9.1: um botão destacado por vez, e o nome comprido com letra menor")
local NUI = require("repouso_handnote_ui")
local ns = NUI.NoteScreen:new{ plugin = plug }
local function lit()
    local on = {}
    for _, b in ipairs(ns.buttons) do if b.tool and ns:toolActive(b) then on[#on + 1] = b.tool end end
    return table.concat(on, ",")
end
ns.panel = nil
T.eq(lit(), "pen", "sem folha aberta: a ferramenta em uso")
for _, kind in ipairs({ "settings", "file", "pen" }) do
    ns.panel = nil
    ns:togglePanel(kind)
    T.eq(lit(), kind, "folha " .. kind .. ": só o botão dela")
end
ns.panel = nil
local old_gap = plug:getSetting("handnote_gap")
plug:setSetting("handnote_gap", 2) -- 7.28: line spacing only shows for those who already changed it
ns:togglePanel("settings")
plug:setSetting("handnote_gap", old_gap)
local TWm = require("ui/widget/textwidget")
local o_new, o_size, faces = TWm.new, TWm.getSize, {}
TWm.new = function(self, o) local w = o_new(self, o); if o.max_width then faces[o.text] = o.face end; return w end
TWm.getSize = function(self) return { w = self.text == "Quadriculada" and 9999 or 1, h = 10 } end
local okp, perr = pcall(ns.paintPanel, ns)
TWm.new, TWm.getSize = o_new, o_size
T.ok(okp, "a folha desenha " .. tostring(perr))
T.ok(rawequal(faces["Quadriculada"], ns.f_label_small), "o que não cabe: letra menor")
T.ok(rawequal(faces["Lisa"], ns.f_label_small), "e a linha inteira acompanha")
T.ok(rawequal(faces["Largo"], ns.f_label), "a linha que cabe: a letra de sempre")
