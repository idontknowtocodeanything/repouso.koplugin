--[[--
7.22: "Feita: Regar as plantas  [Desfazer]": uma faixa no pé da tela, por
alguns segundos, no lugar da pergunta antes de concluir ou adiar. Um toque
fora dela a fecha e segue para o que está embaixo.
No relógio de mesa a faixa é desenhada por ele, para girar junto; ali também
saem os avisos curtos do Repouso quando ele está em paisagem.
]]
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
require("repouso_compat")

-- BUTTON: altura do botão; SECS: tempo na tela (menos que Queue.HOLD: enquanto
-- a faixa está ali, dá para desfazer)
local Undo = { SECS = 20, BUTTON = 54 }

local function T(s) return require("repouso_i18n").T(s) end

--- A faixa para uma tela de `w` por `h`: o widget, onde fica e onde está o botão.
local function build(w, h, c, text, button, up)
    local V = require("repouso_view")
    local reg, bold = V.resolveFonts()
    local short = math.min(w, h)
    local pad, b = math.floor(short * 0.025), Size.border.window
    local bw_out = math.min(w - 2 * math.floor(short * 0.05), math.floor(short * 1.1))
    local inner = bw_out - 2 * (pad + b)
    local face = Font:getFace(reg, math.floor(short * 0.034))
    local line, btn_w, btn = HorizontalGroup:new{ align = "center" }, 0, nil
    if button then
        local tw = TextWidget:new{ text = button, face = Font:getFace(bold, math.floor(short * 0.034)),
            fgcolor = c.text }
        btn_w = tw:getSize().w + 2 * pad
        btn = FrameContainer:new{ bordersize = Size.border.thin, margin = 0, padding = 0, color = c.text,
            background = c.bg, radius = Size.radius.window, CenterContainer:new{
                dimen = Geom:new{ w = btn_w - 2 * Size.border.thin, h = Undo.BUTTON - 2 * Size.border.thin }, tw } }
    end
    local text_w = inner - (btn and btn_w + pad or 0)
    local body = TextBoxWidget:new{ text = text, face = face, width = text_w, fgcolor = c.text, bgcolor = c.bg }
    local row_h = math.max(body:getSize().h, Undo.BUTTON)
    line[1] = LeftContainer:new{ dimen = Geom:new{ w = text_w, h = row_h }, body }
    if btn then line[2], line[3] = HorizontalSpan:new{ width = pad }, btn end
    local g = FrameContainer:new{ bordersize = b, margin = 0, padding = pad, color = c.text, background = c.bg,
        radius = Size.radius.window, line }
    local box = Geom:new{ w = bw_out, h = row_h + 2 * (pad + b) }
    box.x, box.y = math.floor((w - box.w) / 2), h - box.h - up
    -- o canto direito inteiro da faixa vale como botão
    local hit = btn and Geom:new{ x = box.x + box.w - btn_w - 2 * pad - b, y = box.y,
        w = btn_w + 2 * pad + b, h = box.h }
    return g, box, hit
end

local function inside(r, x, y) return r and x >= r.x and y >= r.y and x < r.x + r.w and y < r.y + r.h end

-- ------------------------------------------------------- fora do relógio
local Bar = InputContainer:extend{ name = "repouso_undo", modal = true } -- modal: por cima da janela aberta

function Bar:init()
    local Screen = Device.screen
    local W, H = Screen:getWidth(), Screen:getHeight()
    -- acima das abas do painel
    self[1], self.dimen, self.hit = build(W, H, self.colors, self.text, self.button, require("repouso_style").px(114))
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self._end = function() self:finish() end
end
function Bar:getSize() return self.dimen end
function Bar:paintTo(bb) self[1]:paintTo(bb, self.dimen.x, self.dimen.y) end
function Bar:onShow()
    UIManager:scheduleIn(Undo.SECS, self._end)
    UIManager:setDirty(self, "ui", self.dimen)
    return true
end
function Bar:finish()
    UIManager:unschedule(self._end)
    if self.done then return end
    self.done = true
    if Undo.bar == self then Undo.bar = nil end
    UIManager:close(self, "ui", self.dimen)
end
Bar.onClose = function(self) self:finish(); return true end
Bar.onSuspend = function(self) self:finish() end
function Bar:onCloseWidget()
    UIManager:unschedule(self._end)
    if self[1] and self[1].free then pcall(self[1].free, self[1]) end
end
function Bar:onGesture(ev)
    local pos = ev and ev.pos
    if pos and inside(self.dimen, pos.x, pos.y) then
        if ev.ges == "tap" then
            self:finish()
            if inside(self.hit, pos.x, pos.y) then require("repouso_safe").call("desfazer", self.fn) end
        end
        return true
    end
    -- fora: a faixa sai e o toque segue para a tela de baixo
    self:finish()
    UIManager:nextTick(function() UIManager:handleInputEvent(require("ui/event"):new("Gesture", ev)) end)
    return true
end

--- Mostra `text` com o botão Desfazer, que chama `fn`.
function Undo.show(plugin, text, fn)
    if Undo.bar then Undo.bar:finish() end
    local scr = plugin.stand_screen
    if scr and not scr.closed and not scr.over and not require("repouso_popup").anyOpen() then
        return Undo.inClock(scr, text, Undo.SECS, T("Desfazer"), fn)
    end
    local V = require("repouso_view")
    local bar = Bar:new{ colors = V.palette(plugin:isDarkRender()), text = text, button = T("Desfazer"), fn = fn }
    Undo.bar = bar
    UIManager:show(bar, "ui", bar.dimen)
    return bar
end

-- ------------------------------------------------------ no relógio de mesa
--- Põe a faixa no relógio `scr` por `secs` segundos.
function Undo.inClock(scr, text, secs, button, fn)
    Undo.leaveClock(scr)
    local n = { text = text, button = button, fn = fn }
    scr.notice = n
    scr._notice_end = function()
        if scr.closed or scr.notice ~= n then return end
        Undo.leaveClock(scr)
        if not scr.over then UIManager:setDirty(scr, "ui", n.box and scr:toScreen(n.box)) end
    end
    UIManager:scheduleIn(secs, scr._notice_end)
    UIManager:setDirty(scr, "ui")
    return n
end

function Undo.leaveClock(scr)
    if scr._notice_end then UIManager:unschedule(scr._notice_end) end
    scr._notice_end, scr.notice = nil, nil
end

function Undo.paintClock(scr, bb, x, y)
    local n = scr.notice
    if not n then return end
    local c = require("repouso_view").palette(scr:isDark())
    local g
    local up = math.floor(math.min(scr.view_w, scr.view_h) * 0.03)
    g, n.box, n.hit = build(scr.view_w, scr.view_h, c, n.text, n.button, up)
    g:paintTo(bb, x + n.box.x, y + n.box.y)
    if g.free then g:free() end
end

--- O toque caiu na faixa? Fecha (e desfaz, no botão). true: era dela.
function Undo.tapClock(scr, px, py)
    local n = scr.notice
    if not (n and inside(n.box, px, py)) then return false end
    Undo.leaveClock(scr)
    if n.fn and inside(n.hit, px, py) then n.fn() end
    scr:changed("ui")
    return true
end

return Undo
