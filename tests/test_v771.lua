-- 7.7.1: fixes from the stability, memory and battery review of handwritten notes.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local HN = require("repouso_handnote")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v771"
os.execute("rm -rf '" .. root .. "' '" .. TESTDIR .. "/ink away'")
plug:setSetting("ics_dir", root)
local HL = Dashboard.HandnoteLock
local dir = root .. "/maos"

T.suite("7.7.1: disco cheio não destrói a página")
local p = HN.new(300, 300)
HN.begin(p, 10, 10, 4); HN.extend(p, 100, 100); HN.finish(p)
T.ok(HN.save(dir, "2026-01-01-100000", p), "grava")
local good = io.open(HN.path(dir, "2026-01-01-100000"), "rb"):read("*a")
local o_open = io.open
io.open = function(path, mode) -- luacheck: ignore
    local f = o_open(path, mode)
    if f and tostring(path):match("%.tmp$") then
        return setmetatable({}, { __index = function(_, k)
            if k == "close" then return function() f:close(); return nil, "No space left on device" end end
            return function(_, ...) return f[k](f, ...) end
        end })
    end
    return f
end
HN.begin(p, 50, 50, 4); HN.extend(p, 200, 60); HN.finish(p)
local saved = HN.save(dir, "2026-01-01-100000", p)
io.open = o_open -- luacheck: ignore
T.ok(saved == false, "o close falhou: não grava")
T.eq(io.open(HN.path(dir, "2026-01-01-100000"), "rb"):read("*a"), good, "a página boa continua lá")

T.suite("7.7.1: desfazer com teto e a borracha por gesto")
local q = HN.new(400, 400)
for i = 1, 250 do HN.begin(q, i, 10, 2); HN.finish(q) end
T.ok(#q.ops <= HN.MAX_OPS, "traços: no máximo " .. HN.MAX_OPS .. " passos")
for _ = 1, 50 do HN.redo(q) end
local e = HN.new(400, 400)
for i = 1, 5 do HN.begin(e, 20 * i, 100, 2); HN.extend(e, 20 * i, 200); HN.finish(e) end
local g = {}
for i = 1, 5 do HN.eraseAt(e, 20 * i, 150, 5, g) end
T.eq(#e.strokes, 0, "um gesto apagou os cinco")
T.ok(HN.undo(e) and #e.strokes == 5, "um desfazer volta o gesto inteiro")
T.ok(HN.redo(e) and #e.strokes == 0, "e o refazer apaga de novo")
HN.undo(e)
T.eq(e.strokes[1][1], 20, "na ordem de antes")
for _ = 1, 300 do HN.eraseAt(e, 999, 999, 1) end
HN.clear(e); for _ = 1, 300 do HN.undo(e); HN.redo(e) end
T.ok(#e.ops <= HN.MAX_OPS, "refazer não passa do teto")
local big = HN.new(600, 800)
local o_total = HN.MAX_TOTAL
HN.MAX_TOTAL = 100
for i = 1, 50 do if HN.begin(big, i, i, 2) then for k = 1, 10 do HN.extend(big, i + k * 3, i) end; HN.finish(big) end end
local pts = 0
for _, s in ipairs(big.strokes) do pts = pts + #s / 2 end
T.ok(pts <= 100, "teto de pontos na página (" .. pts .. ")")
local back = HN.deserialize(HN.serialize(big))
T.ok(back and #back.strokes > 0, "e ao abrir também")
HN.MAX_TOTAL = o_total

T.suite("7.7.1: a nota no bloqueio sem esticar")
local tall = HN.new(500, 500)
HN.begin(tall, 0, 0, 2); HN.extend(tall, 499, 499); HN.finish(tall)
HN.save(dir, "2026-01-02-100000", tall)
Dashboard._lock_handnote = nil
local o_box = HL.box
HL.box = function() return 1000, 1000, 600, 800 end
plug:prepareLockHandnote(true)
local hn = Dashboard._lock_handnote
T.ok(hn and hn.bb and math.abs(hn.bb.w - hn.bb.h) <= 2, "quadrado continua quadrado (" .. (hn and hn.bb and hn.bb.w .. "×" .. hn.bb.h or "?") .. ")")
HL.box = o_box
-- the newest is the one changed last, not the one created last
os.execute("touch -d '2026-01-01 00:00' '" .. HN.path(dir, "2026-01-02-100000") .. "'")
os.execute("touch '" .. HN.path(dir, "2026-01-01-100000") .. "'")
local c = HL.newest(dir, false)
T.eq(c and c.id, "2026-01-01-100000", "a última editada")
Dashboard.low_memory = true
plug:prepareLockHandnote(true)
T.ok(Dashboard._lock_handnote == nil, "memória curta: solta a imagem")
Dashboard.low_memory = nil

T.suite("7.7.1: PNG grande nem abre")
local png = root .. "/grande.png"
local f = io.open(png, "wb")
local function u32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
f:write("\137PNG\r\n\26\n" .. u32(13) .. "IHDR" .. u32(5000) .. u32(4000) .. string.rep("\0", 20)); f:close()
local w, h = HL.pngSize(png)
T.ok(w == 5000 and h == 4000, "lê só o cabeçalho")
T.ok(HL.loadImage(png, 500, 500) == nil, "20 milhões de pixels: não abre")
T.ok(HL.pngSize(root .. "/nada.png") == nil, "arquivo ausente: nil")

T.suite("7.7.1: caderno: gravação leve, falha avisada")
local UI = require("repouso_handnote_ui")
local scr = UI.NoteScreen:new{ plugin = plug }
local cv = scr.canvas
scr:onTouchNote(nil, { pos = { x = cv.x + 30, y = cv.y + 30 } }); scr:onPanNote(nil, { pos = { x = cv.x + 90, y = cv.y + 40 } }); scr:onPanReleaseNote()
local pngp = HN.path(scr.dir, scr.id, ".png")
os.remove(pngp)
scr:onSuspend()
T.ok(io.open(HN.path(scr.dir, scr.id), "rb") ~= nil, "antes de dormir: grava a tinta")
T.ok(io.open(pngp, "rb") == nil, "e deixa a imagem para depois")
T.ok(scr.png_pending ~= nil, "marcada para exportar")
scr:onCloseWidget()
T.ok(scr.png_pending == nil, "ao fechar, a imagem sai")
local scr2 = UI.NoteScreen:new{ plugin = plug }
scr2:onTouchNote(nil, { pos = { x = cv.x + 30, y = cv.y + 200 } }); scr2:onPanNote(nil, { pos = { x = cv.x + 90, y = cv.y + 210 } }); scr2:onPanReleaseNote()
local o_save = HN.save
HN.save = function() return false end
T.ok(scr2:savePage() == false, "não gravou")
T.ok(scr2.dirty == true, "continua por gravar")
T.ok(scr2.warned_save, "e avisa")
HN.save = o_save
T.ok(scr2:savePage() and not scr2.dirty, "na próxima, grava")
scr2:onCloseWidget()

T.suite("7.7.1: Ink Away")
local calls = {}
local IA = { name = "inkaway" }
function IA:onInkAwayOpen() calls[#calls + 1] = "open" end
function IA:onInkAwayLibrary() calls[#calls + 1] = "library" end
function IA:openCanvas(_, path) calls[#calls + 1] = "canvas " .. tostring(path and path:match("[^/]+$")) end -- opens and returns nil
local nb = root .. "/Repouso"
os.execute("mkdir -p '" .. nb .. "'")
local fh = io.open(nb .. "/Antigo.inkaway", "wb"); fh:write("x"); fh:close()
plug._inkaway_repouso_dir = nb
plug.ui.ia = IA
plug:setSetting("handnote_inkaway_path", nil)
plug:openHandnote()
T.eq(table.concat(calls, ","), "canvas Antigo.inkaway", "acha o caderno que já existe, e não abre duas vezes")
T.ok(tostring(plug:getSetting("handnote_inkaway_path")):match("Antigo"), "e lembra dele")
calls = {}
plug:openHandnote()
T.eq(table.concat(calls, ","), "canvas Antigo.inkaway", "abriu sem devolver a tela: não abre o Ink Away de novo")
plug:setSetting("handnote_app", "repouso")
local scr3 = UI.NoteScreen:new{ plugin = plug }
calls = {}
scr3:press({ inkaway = true })
local UIManager = require("ui/uimanager")
if UIManager.runTicks then UIManager:runTicks() end
plug:setSetting("handnote_app", nil)
plug.ui.ia = nil
plug._inkaway_repouso_dir = nil
plug:setSetting("handnote_inkaway_path", nil)
local src = io.open("lib/repouso_handnote_ui.lua"):read("*a")
T.ok(src:find("pcall(ia.onInkAwayLibrary, ia)", 1, true) ~= nil, "Biblioteca do Ink Away abre a biblioteca dele")

T.suite("7.7.1: cartões do Bookshelf protegidos")
for _, m in ipairs({ "lib/repouso_cards.lua" }) do
    local s = io.open(m):read("*a")
    T.ok(s:find("pcall(Kit.plugin, dir)", 1, true) ~= nil, m .. ": Kit.plugin com pcall")
end
local ss = io.open("lib/repouso_screen.lua"):read("*a")
T.ok(ss:find("if self:isCovered() then self._render_stale = true return end", 1, true) ~= nil, "painel coberto não redesenha a cada 30 min")
os.execute("rm -rf '" .. root .. "'")
