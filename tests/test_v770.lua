-- 7.7: handwritten notes on the sleep screen, Ink Away, button on the Notes page and the
-- Bookshelf card that said nothing when it failed.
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
local ia = base .. "/ink away"
os.execute("mkdir -p '" .. ia .. "/exports'")
do -- 7.11.1: the folder chosen in Ink Away
    local lib = root .. "/minha biblioteca"
    os.execute("mkdir -p '" .. lib .. "/Repouso'")
    local o_read, chosen = G_reader_settings.readSetting, lib
    G_reader_settings.readSetting = function(s, k, d) -- luacheck: ignore
        if k == "inkaway_library_dir" then return chosen end
        return o_read(s, k, d)
    end
    T.eq(plug:inkAwayRepousoDir(), lib .. "/Repouso", "a página Notas também olha essa pasta")
    chosen = root .. "/sumiu"
    T.eq(HL.inkAwayLibrary(), ia, "a pasta escolhida não existe mais: a padrão")
    G_reader_settings.readSetting = o_read -- luacheck: ignore
    os.execute("rm -rf '" .. lib .. "'")
end
-- an Ink Away export newer than the Repouso page
local ex = ia .. "/exports/painel.png"
local f = io.open(ex, "wb"); f:write("\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\2\88\0\0\3\32" .. string.rep("\0", 8)); f:close() -- 600×800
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
