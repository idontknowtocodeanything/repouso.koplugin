-- 7.7: notas à mão na tela de descanso, Ink Away, botão na página Notas e o
-- cartão do Bookshelf que dizia nada ao falhar.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local HN = require("repouso_handnote")
local V = require("repouso_view")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local base = TESTDIR
local root = base .. "/v770"
os.execute("rm -rf '" .. root .. "' '" .. base .. "/ink away'")
plug:setSetting("ics_dir", root)
local HL = Dashboard.HandnoteLock
local dir = root .. "/maos"

T.suite("7.7: a imagem da página")
local p = HN.new(600, 800)
HN.begin(p, 100, 100, 4); HN.extend(p, 300, 150); HN.finish(p)
local bb = HL.thumb(p, 552, 560)
T.ok(bb ~= nil, "página com traço: imagem")
T.ok(bb.w < 600 and bb.h < 200, "só a parte escrita (" .. bb.w .. "×" .. bb.h .. ")")
T.ok(bb.rects > 0, "os traços foram desenhados")
T.ok(HL.thumb(HN.new(600, 800), 100, 100) == nil, "página vazia: nada")
local big = HN.new(600, 800)
HN.begin(big, 0, 0, 2); HN.extend(big, 599, 799); HN.finish(big)
local b2 = HL.thumb(big, 300, 200)
T.ok(b2.w <= 300 and b2.h <= 200, "reduz para caber")

T.suite("7.7: preparada antes do bloqueio")
Dashboard._lock_handnote = nil
T.ok(plug:prepareLockHandnote() == nil, "sem página nenhuma: nada")
HN.save(dir, "2026-12-22-213005", p)
local hn = plug:prepareLockHandnote()
T.ok(hn and hn.bb and hn.kind == "repouso", "a página mais nova fica na memória")
T.eq(hn.label, "22/12/2026", "com a data da página")
T.ok(plug:prepareLockHandnote() == hn, "a mesma página: não refaz")
local Safe = require("repouso_safe")
Safe.locking = true
Dashboard._lock_handnote = nil
T.ok(plug:prepareLockHandnote() == nil, "no bloqueio não lê o disco")
Safe.locking = false
plug:prepareLockHandnote()
local cs = plug:buildContext("screensaver")
T.ok(cs.handnote and cs.handnote.bb, "o bloqueio recebe a imagem (da memória)")
T.ok(plug:buildContext("standby").handnote == nil, "o painel não")
plug:setSetting("lock_handnote", false)
T.ok(plug:buildContext("screensaver").handnote == nil, "desligada: não aparece")
plug:setSetting("lock_handnote", nil)

T.suite("7.7: no desenho")
local band = V.handnoteBand({ handnote = hn }, 552, 400)
T.ok(band ~= nil, "a faixa do Completo cabe")
T.ok(V.handnoteBand({ handnote = hn }, 552, 10) == nil, "sem lugar: fica de fora")
local ctx = plug:buildContext("screensaver")
ctx.template = "handnote"
local ok, built = pcall(V.build, ctx)
T.ok(ok and built, "o modelo Nota à mão monta")
local tpl = V._buildHandnoteTemplate(ctx, 552, 700)
T.ok(tpl ~= nil, "com a página grande")
ctx.handnote = nil
T.ok(V._buildHandnoteTemplate(ctx, 552, 700) == nil, "sem nota: cai no mínimo")
local ok2 = pcall(V.build, ctx)
T.ok(ok2, "e o bloqueio monta assim mesmo")
ctx = plug:buildContext("screensaver")
ctx.template = "full"
T.ok(pcall(V.build, ctx), "o Completo monta com a faixa")

T.suite("7.7: modo Nota à mão")
local M
for _, m in ipairs(plug.MODES) do if m.key == "handnote" then M = m end end
T.ok(M and M.set.lock_template == "handnote", "modo com o modelo próprio")
plug:applyMode("handnote", "lock")
T.eq(plug:lockTemplate(), "handnote", "escolhido: a tela de descanso usa o modelo")
T.ok(plug:shows("screensaver", "handnote"), "e a seção")
plug:applyMode("full", "lock")
T.ok(plug:shows("screensaver", "handnote"), "o Completo também mostra")
T.ok(not plug:shows("standby", "handnote"), "só na tela de descanso")

T.suite("7.7: Ink Away")
T.ok(HL.inkAwayRoot() == nil, "sem a pasta \"ink away\": nada")
T.ok(not HL.copyToInkAway(HN.path(dir, "x", ".png"), "x"), "nem cópia")
local ia = base .. "/ink away"
os.execute("mkdir -p '" .. ia .. "/exports'")
local png = HN.path(dir, "2026-12-22-213005", ".png")
local f = io.open(png, "wb"); f:write("PNG"); f:close()
T.ok(HL.copyToInkAway(png, "2026-12-22-213005"), "cópia para a biblioteca do Ink Away")
local g = io.open(ia .. "/Repouso/2026-12-22-213005.png", "rb")
T.ok(g ~= nil, "na pasta Repouso dela"); if g then g:close() end
T.ok(not HL.copyToInkAway(png, "y", false), "opção desligada: não copia")
HL.removeFromInkAway("2026-12-22-213005")
T.ok(io.open(ia .. "/Repouso/2026-12-22-213005.png", "rb") == nil, "apagada a página, sai de lá também")
do -- 7.11.1: as páginas antigas também vão, a pedido; e a pasta escolhida no Ink Away
    local d2 = root .. "/antigas"
    os.execute("rm -rf '" .. d2 .. "'; mkdir -p '" .. d2 .. "'")
    local function ink(id)
        local pg = HN.new(100, 100); HN.begin(pg, 10, 10, 3, 0); HN.extend(pg, 40, 40); HN.finish(pg); HN.save(d2, id, pg)
    end
    ink("2026-01-02-101010"); ink("2026-01-03-101010"); ink("2026-01-04-101010")
    local old = io.open(HN.path(d2, "2026-01-02-101010", ".png"), "wb"); old:write("PRONTA"); old:close()
    local drawn = 0
    local function render(_, p)
        drawn = drawn + 1
        if p:find("01-04", 1, true) then return false end
        local o = io.open(p, "wb"); o:write("FEITA"); o:close(); return true
    end
    local r = HL.sendAll(d2, render)
    T.ok(r.sent == 2 and r.failed == 1 and r.same == 0 and drawn == 2, "vai a que tem imagem e a que não tinha; a falha é contada")
    T.eq(r.dir, ia .. "/Repouso", "diz a pasta")
    r = HL.sendAll(d2, render)
    T.ok(r.sent == 0 and r.same == 2, "de novo: não repete")
    local lib = root .. "/minha biblioteca"
    os.execute("mkdir -p '" .. lib .. "'")
    local o_read, chosen = G_reader_settings.readSetting, lib
    G_reader_settings.readSetting = function(s, k, d) -- luacheck: ignore
        if k == "inkaway_library_dir" then return chosen end
        return o_read(s, k, d)
    end
    T.eq(HL.sendAll(d2, render).sent, 2, "outra pasta escolhida no Ink Away: vai para ela")
    T.ok(io.open(lib .. "/Repouso/2026-01-03-101010.png", "rb") ~= nil, "e está lá")
    T.eq(plug:inkAwayRepousoDir(), lib .. "/Repouso", "a página Notas também olha essa pasta")
    chosen = root .. "/sumiu"
    T.eq(HL.inkAwayLibrary(), ia, "a pasta escolhida não existe mais: a padrão")
    G_reader_settings.readSetting = o_read -- luacheck: ignore
    local shown; local UIM = require("ui/uimanager"); local o_show = UIM.show
    UIM.show = function(_, w) shown = w.text end
    local res = plug:sendHandnotes(); UIM.show = o_show
    T.ok(res and type(shown) == "string" and #shown > 10, "o menu mostra o resultado")
    os.execute("rm -rf '" .. ia .. "/Repouso' '" .. d2 .. "' '" .. lib .. "'")
end
-- uma exportação do Ink Away mais nova que a página do Repouso
local ex = ia .. "/exports/painel.png"
f = io.open(ex, "wb"); f:write("\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\2\88\0\0\3\32" .. string.rep("\0", 8)); f:close() -- 600×800
local lfs = require("libs/libkoreader-lfs")
if lfs.touch then lfs.touch(ex, os.time() + 3600, os.time() + 3600) end
local c = HL.newest(dir, true)
T.eq(c and c.kind, "inkaway", "a imagem exportada do Ink Away, se for a mais nova")
T.eq(HL.newest(dir, false).kind, "repouso", "opção desligada: só o caderno do Repouso")
package.loaded["ui/renderimage"] = {
    renderImageFile = function() return require("ffi/blitbuffer").new(1200, 900) end,
    scaleBlitBuffer = function(_, b, w, h) return require("ffi/blitbuffer").new(w, h) end,
}
local hn2 = plug:prepareLockHandnote(true)
T.ok(hn2 and hn2.kind == "inkaway" and hn2.bb.w <= 552, "a imagem do Ink Away, reduzida, vai para o bloqueio")
package.loaded["ui/renderimage"] = nil
os.execute("rm -rf '" .. ia .. "'")

T.suite("7.7: a barra no arranjo do Ink Away")
local UI = require("repouso_handnote_ui")
local scr = UI.NoteScreen:new{ plugin = plug }
local tools = {}
for _, b in ipairs(scr.buttons) do if b.tool then tools[#tools + 1] = b.tool end end
T.eq(table.concat(tools, " "), "pen eraser shapes undo redo settings file close", "7.9: a barra do Ink Away (7.28: sem Páginas num desenho solto)")
local topb = scr.buttons[1]
T.ok(topb.y + topb.h <= scr.canvas.y, "a barra fica em cima da folha")
local navb
for _, b in ipairs(scr.buttons) do if b.action.next then navb = b end end
T.ok(navb.y >= scr.canvas.y + scr.canvas.h, "as páginas ficam embaixo")
for _, b in ipairs(scr.buttons) do if b.h < 52 or b.w < 52 then T.ok(false, "alvo pequeno: " .. tostring(b.label)) end end
local function btn(kind, v)
    if scr.panel then
        for _, it in ipairs(scr.panel.items) do
            for _, cl in ipairs(it.cells or { it }) do
                if cl.action and cl.action[kind] ~= nil and (v == nil or cl.action[kind] == v) then return cl end
            end
        end
    end
    for _, b in ipairs(scr.buttons) do if b.action[kind] then return b end end
end
local function tap(kind, v) local b = btn(kind, v); scr:onTapNote(nil, { pos = { x = b.x + 2, y = b.y + 2 } }) end
local cvs = scr.canvas
scr:onTouchNote(nil, { pos = { x = cvs.x + 50, y = cvs.y + 50 } }); scr:onPanNote(nil, { pos = { x = cvs.x + 120, y = cvs.y + 60 } }); scr:onPanReleaseNote()
local n1 = #scr.page.strokes
tap("eraser")
T.ok(scr.erasing and not scr.panel, "1º toque na borracha: escolhe")
tap("eraser")
T.ok(scr.panel and scr.panel.kind == "eraser", "2º toque: os ajustes dela")
tap("set_eraser", 3)
T.eq(scr.eraser, 3, "borracha grande")
T.eq(plug:getSetting("handnote_eraser"), 3, "fica guardada")
tap("clear")
T.eq(#scr.page.strokes, 0, "apagar a página toda")
tap("undo")
T.eq(#scr.page.strokes, n1, "e dá para desfazer")
tap("settings")
local papers = 0
for _, it in ipairs(scr.panel and scr.panel.items or {}) do for _, cl in ipairs(it.cells or {}) do if cl.action.set_paper then papers = papers + 1 end end end
T.eq(papers, 4, "a folha: quatro papéis")
local before = #scr.page.strokes
scr:onTouchNote(nil, { pos = { x = cvs.x + 300, y = cvs.y + 560 } }); scr:onPanReleaseNote()
T.eq(#scr.page.strokes, before, "com o painel aberto, o toque na folha não risca")
scr:onTapNote(nil, { pos = { x = cvs.x + 300, y = cvs.y + 560 } })
T.ok(scr.panel == nil, "e fecha o painel")
tap("settings"); tap("set_paper", "grid")
T.eq(scr.paper, "grid", "folha quadriculada")
scr.panel = nil
tap("file")
T.ok(btn("duplicate") and btn("delete") and btn("export"), "arquivo: duplicar, apagar, imagem")
scr.panel = nil
tap("pen")
T.ok(scr.panel == nil and not scr.erasing, "outra ferramenta: fecha o painel e escolhe a caneta")
tap("pen")
T.ok(scr.panel and scr.panel.kind == "pen", "de novo: a espessura")
T.ok(scr.panel.items[1].sample == HN.penStyle("fine", scr.size), "a caneta mostra a espessura de verdade")
scr.panel = nil
scr:rebuild()
T.ok(scr.frame.rects > 50, "barra com ícones desenhada")
scr:onCloseWidget()

T.suite("7.7: o caderno do Repouso dentro do Ink Away")
local calls = {}
local view = { nb_style = "lines" }
function view:libraryDir() return base .. "/iabib" end
function view:newNotebook(style, d) calls[#calls + 1] = "new " .. style .. " " .. d:match("[^/]+$"); self.doc_path = d .. "/Caderno.inkaway" end
local IA = { name = "inkaway" }
function IA:onInkAwayOpen() calls[#calls + 1] = "open" end
function IA:onInkAwayLibrary() calls[#calls + 1] = "library" end
function IA:openCanvas(lib, path) calls[#calls + 1] = "canvas " .. tostring(path and path:match("[^/]+$")); return view end
os.execute("mkdir -p '" .. base .. "/iabib'")
plug.ui = plug.ui or {}
plug.ui.ia = setmetatable({}, { __index = IA })
plug:setSetting("handnote_inkaway_path", nil)
plug:openHandnote()
T.eq(table.concat(calls, ","), "canvas nil,new lines Repouso", "1ª vez: cria o caderno na pasta Repouso do Ink Away")
T.ok(tostring(plug:getSetting("handnote_inkaway_path")):match("Repouso/Caderno%.inkaway$"), "e lembra onde ficou")
local fh = io.open(plug:getSetting("handnote_inkaway_path"), "wb"); fh:write("x"); fh:close()
calls = {}
plug:openHandnote()
T.eq(table.concat(calls, ","), "canvas Caderno.inkaway", "depois: reabre o mesmo caderno")
plug:setSetting("handnote_inkaway_notebook", false)
calls = {}
plug:openHandnote()
T.eq(table.concat(calls, ","), "canvas nil", "opção desligada: o Ink Away onde parou")
plug:setSetting("handnote_inkaway_notebook", nil)
IA.openCanvas = nil
calls = {}
plug:openHandnote()
T.eq(table.concat(calls, ","), "open", "Ink Away sem essas funções: abre do jeito comum")
plug.ui.ia = nil
plug:setSetting("handnote_inkaway_path", nil)
os.execute("rm -rf '" .. base .. "/iabib'")

T.suite("7.7: botão na página Notas")
local src = io.open("lib/repouso_view_notes.lua"):read("*a")
T.ok(src:find('{ note_draw = true }', 1, true) ~= nil, "a página Notas tem o botão À mão")
local opened = false
local real = plug.openHandnote
plug.openHandnote = function() opened = true end
plug:runAction({ handnote = true })
T.ok(opened, "o botão abre o caderno")
plug.openHandnote = real

T.suite("7.7: cartão do Bookshelf")
local BS = require("repouso_bookshelf")
package.loaded["lib/bookshelf_module_kit"] = nil
local okb, why = BS.setOnHomeShelf(true)
T.ok(not okb and why == "absent", "sem o Bookshelf: diz que não está carregado")
package.loaded["lib/bookshelf_module_kit"] = {}
okb, why = BS.setOnHomeShelf(true)
T.ok(not okb and why == "old", "Bookshelf antigo: diz para atualizar")
package.loaded["lib/bookshelf_module_kit"] = { setOnHomeShelf = function() return false end }
okb, why = BS.setOnHomeShelf(true)
T.ok(not okb and why == "refused", "sem prateleira de livros: explica")
package.loaded["lib/bookshelf_module_kit"] = { setOnHomeShelf = function() error("x") end }
okb, why = BS.setOnHomeShelf(true)
T.ok(not okb and why == "error", "erro: anotado")
local on = false
package.loaded["lib/bookshelf_module_kit"] = { setOnHomeShelf = function(_, v) on = v; return true end,
    onHomeShelf = function() return on end }
T.ok(BS.setOnHomeShelf(true) and BS.onHomeShelf(), "funcionando: o cartão vai para a prateleira")
for _, k in pairs({ "absent", "old", "refused", "error" }) do T.ok(type(BS.WHY[k]) == "string", "aviso para " .. k) end
package.loaded["lib/bookshelf_module_kit"] = nil
os.execute("rm -rf '" .. root .. "'")
plug:setSetting("ics_dir", nil)
