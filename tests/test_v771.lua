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

T.suite("7.7.1: cartões do Bookshelf protegidos")
for _, m in ipairs({ "lib/repouso_cards.lua" }) do
    local s = io.open(m):read("*a")
    T.ok(s:find("pcall(Kit.plugin, dir)", 1, true) ~= nil, m .. ": Kit.plugin com pcall")
end
local ss = io.open("lib/repouso_screen.lua"):read("*a")
T.ok(ss:find("if self:isCovered() then self._render_stale = true return end", 1, true) ~= nil, "painel coberto não redesenha a cada 30 min")
os.execute("rm -rf '" .. root .. "'")
