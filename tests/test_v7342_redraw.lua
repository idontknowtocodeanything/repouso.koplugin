-- 7.34.2 (battery): the panel refreshes the e-ink only when a pixel changes, and only the
-- rows that changed, on every tab; the battery window shows the three measures in a table.
local T = require("testlib")
local S = require("stubs")
local ffi = require("ffi")
require("main")
local Device = require("device")
local UIManager = require("ui/uimanager")
local Blitbuffer = require("ffi/blitbuffer")
local InputContainer = require("ui/widget/container/inputcontainer")
local DashboardScreen = require("repouso_screen")

-- a small real screen: 8 bits, a stride wider than the line (like the Kindle's)
local W, H, STRIDE = 60, 80, 64
local rotation, alive = 0, 0
local function newbb()
    alive = alive + 1
    local bb = { w = W, h = H, stride = STRIDE, data = ffi.new("uint8_t[?]", STRIDE * H) }
    function bb.getType() return 1 end
    function bb.getBpp() return 8 end
    function bb.getRotation() return rotation end
    function bb.getInverse() return 0 end
    function bb.setRotation() end
    function bb.setInverse() end
    function bb.free() alive = alive - 1 end
    function bb.blitFrom(b, src) ffi.copy(b.data, src.data, STRIDE * H) end
    return bb
end
local real_new, real_bb, real_dirty, real_paint = Blitbuffer.new, Device.screen.bb, UIManager.setDirty, InputContainer.paintTo
Blitbuffer.new = newbb
Device.screen.bb = newbb()
InputContainer.paintTo = function(self, bb) self[1]:paintTo(bb) end
local refreshes = {}
UIManager.setDirty = function(_, w, mode)
    local rect
    w:paintTo(Device.screen.bb, 0, 0) -- KOReader paints first and asks for the band later
    if type(mode) == "function" then mode, rect = mode() end
    refreshes[#refreshes + 1] = { mode = mode, rect = rect }
end

local rows, paints = {}, 0 -- what the page shows: [row] = tone
local cfg = { partial_clock = true }
local plug = { getSetting = function(_, k) return cfg[k] end, isDarkRender = function() return false end,
    whenIdle = function() end, diag = {} }
local covered = false
local function screen()
    local s = setmetatable({ plugin = plug, ticks = 0, minutes = 0, _step = 1, page = "week", mode = "standby", _dark = false,
        dimen = { w = W, h = H }, isCovered = function() return covered end, scheduleTick = function() end,
        updateKeepAwake = function() end, _painted_once = true }, { __index = DashboardScreen })
    s.render = function(self)
        if self.dropFrame then self:dropFrame() end
        self._built = true
        self[1] = { repouso_marks = {}, repouso_hits = { { action = "x" } }, paintTo = function(v, bb)
            paints = paints + 1
            v.repouso_hits[1].hit = { x = 0, y = 0, w = 5, h = 5 }
            for y = 0, H - 1 do ffi.fill(bb.data + y * STRIDE, W, rows[y] or 255) end
        end }
    end
    plug.standby_screen = s
    s:render()
    s[1]:paintTo(Device.screen.bb)
    s._built, refreshes = nil, {}
    return s
end
local function last() return refreshes[#refreshes] end

T.suite("7.34.2: sem mudança, nenhum refresh")
local s = screen()
for _ = 1, 60 do s:onTick() end
T.eq(#refreshes, 0, "uma hora parada: zero refresh")
T.eq(s.counts.same, 60, "e o contador diz por quê")
T.ok(s[1].repouso_hits[1].hit, "os toques da tela nova já têm lugar")
T.eq(s._frame, nil, "nenhuma cópia da tela sobra")
T.eq(alive, 1, "tudo foi solto")

T.suite("7.34.2: só a faixa que mudou, sem relógio na aba")
s = screen()
rows[20], rows[25] = 0, 0
paints = 0
s:onTick()
T.eq(#refreshes, 1, "um refresh")
T.eq(last().mode, "ui", "sem piscar")
T.ok(last().rect and last().rect.y == 16 and last().rect.h == 14 and last().rect.w == W, "da linha 16 à 29, na largura toda")
T.eq(paints, 1, "a tela pronta é aproveitada: desenha uma vez")
T.eq(Device.screen.bb.data[20 * STRIDE], 0, "e chega à tela")
T.eq(alive, 1, "a cópia foi solta")
s:onTick()
T.eq(#refreshes, 1, "no minuto seguinte, nada mudou")
rows[0], rows[H - 1] = 0, 0
s:onTick()
T.ok(last().rect.y == 0 and last().rect.h == H, "nas bordas, a faixa não sai da tela")

T.suite("7.34.2: a limpeza do KOReader espera a próxima mudança")
s = screen()
for _ = 1, 20 do s:onTick() end
T.eq(#refreshes, 0, "15 min sem mudar: a vez fica guardada")
rows[40] = 0
s:onTick()
T.ok(#refreshes == 1 and last().mode == "partial" and not last().rect, "mudou: tela toda, contada pelo KOReader")
rows[41] = 0
s:onTick()
T.ok(last().mode == "ui" and last().rect, "depois, volta à faixa")

T.suite("7.34.2: janela por cima, tela virada, ajuste e dados novos")
s = screen()
covered = true
s:onTick()
covered = false
s:onTick()
T.ok(#refreshes == 1 and last().mode == "ui" and not last().rect, "depois de uma janela: a tela toda, uma vez")
s:onTick()
T.eq(#refreshes, 1, "e descansa de novo")
cfg.partial_clock = false
rows[42] = 0
s:onTick()
T.ok(#refreshes == 2 and not last().rect, "faixa desligada nos ajustes: tela toda")
s:onTick()
T.eq(#refreshes, 2, "mas nada sem mudança")
cfg.partial_clock, rotation = true, 1
s:onTick()
T.eq(#refreshes, 2, "tela virada: também descansa")
rows[43] = 0
s:onTick()
T.ok(#refreshes == 3 and not last().rect, "tela virada: a mudança vai na tela toda")
rotation = 0
s:onNewData(true)
T.eq(#refreshes, 3, "dados novos iguais na tela: nada")
rows[44] = 0
s:onNewData(true)
T.ok(#refreshes == 4 and last().rect, "dados novos: só a faixa")
Blitbuffer.new = function() error("sem memória") end
s:onTick()
T.ok(#refreshes == 5 and not last().rect, "sem poder comparar: tela toda, nunca velha")

Blitbuffer.new, Device.screen.bb, UIManager.setDirty, InputContainer.paintTo = real_new, real_bb, real_dirty, real_paint
plug.standby_screen = nil

T.suite("7.34.2: janela Bateria")
local Panels = require("repouso_panels")
local function textsOf(w, out)
    out = out or {}
    if type(w) == "table" then
        if type(w.text) == "string" then out[#out + 1] = w.text end
        for _, c in ipairs(w) do textsOf(c, out) end
    end
    return out
end
local colors = { text = 0, muted = 1, bg = 2 }
T.ok(type(Panels.batteryUse) == "function", "a tabela existe")
local list = table.concat(textsOf(Panels.batteryUse and Panels.batteryUse(500, colors, {
    { kind = "panel", secs = 9 * 3600 + 1500, drop = 13 }, { kind = "locked", secs = 62 * 3600, drop = 48 },
    { kind = "use", secs = 900, drop = 1 } }) or {}), "|")
T.eq(list, "Desde a recarga|tempo|gasto|por hora|Painel aberto|9 h 25|13%|1.4%|Bloqueado|62 h|48%|0.8%|Outro uso|15 min|1%|–",
    "tempo, gasto e ritmo; menos de meia hora não diz ritmo")
local use, calls = Panels.batteryUse, {}
Panels.batteryUse = function(w, c, r) calls[#calls + 1] = #r return use(w, c, r) end
local Main = require("main")
local win = Panels.showBattery(setmetatable({ batteryLines = function() return {
    { text = "Bateria 30%" }, { kind = "panel", secs = 7200, drop = 3, text = "solta" }, { kind = "locked", secs = 7200, drop = 1, text = "solta" },
    { kind = "use", text = "sem medida ainda" } } end }, { __index = Main }))
T.ok(win and #calls == 1 and calls[1] == 2, "uma tabela só, com as medidas que há")
Panels.batteryUse = use
UIManager:close(win)
S.shown = {}
