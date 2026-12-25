--[[--
7.20: handwritten notes on the desk clock: the usual notebook (repouso_handnote_ui.lua:
pen, eraser, undo, pages, saving and Ink Away) with the time on top. Only the time band,
the page it opens on (today's or a new one) and the orientation change here:
in landscape, the image is stored already rotated; KOReader's rotation does not change.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local TextWidget = require("ui/widget/textwidget")
local Size = require("ui/size")
local Focus = require("repouso_standfocus")
local Tools = require("repouso_handnote_tools")
local NoteScreen = require("repouso_handnote_ui").NoteScreen

local Note = NoteScreen:extend{ name = "repouso_standnote", stand = nil }
Note.BLINKS, Note.BLINK_SECS = 4, 0.8
local function T(s) return require("repouso_i18n").T(s) end

function Note:init()
    self.angle = self.stand:angle()
    self.unfolded = false
    NoteScreen.init(self)
end

-- today's page, if the last one is and fits without shrinking; else a new one (old ones stay as they are)
function Note:firstPage()
    local last = self.ids[#self.ids]
    return last and last:sub(1, 10) == os.date("%Y-%m-%d") and #self.ids or nil
end
function Note:openPage(i)
    NoteScreen.openPage(self, i)
    local first = not self.opened
    self.opened = true
    if first and self.index and self.page.scale then NoteScreen.openPage(self, nil) end
end

function Note:isDark() return self.stand:isDarkTheme() end -- not that of the instant it flashes

-- the bar starts collapsed here, without changing the notebook's choice
function Note:get(k)
    if k == "handnote_fold" then return not self.unfolded end
    if k == "handnote_bar" then return "top" end
    return NoteScreen.get(self, k)
end
function Note:set(k, v)
    if k == "handnote_fold" then self.unfolded = not v; return end
    if k ~= "handnote_bar" then NoteScreen.set(self, k, v) end
end

-- ---------------------------------------------------------------- orientation
function Note:layout()
    self.screen = self.screen or self.dimen
    local s = self.screen
    self.dimen = self.angle ~= 0 and Geom:new{ x = 0, y = 0, w = s.h, h = s.w } or s
    self.head_h = math.floor(math.min(s.w, s.h) * 0.15)
    NoteScreen.layout(self)
end
function Note:setGestures()
    NoteScreen.setGestures(self)
    -- whole screen: the tap functions are what separate the sheet from the buttons
    for _, g in pairs(self.ges_events or {}) do g[1].range = self.screen end
end
function Note:getSize() return self.screen end
function Note:newFrame(W, H)
    if self.angle == 0 then return Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8) end
    local bb = Blitbuffer.new(H, W, Blitbuffer.TYPE_BB8)
    bb:setRotation(self.angle == 90 and 3 or 1)
    return bb
end
function Note:paintTo(bb, x, y)
    local f = self.frame
    if not f then return end
    local r = f:getRotation()
    f:setRotation(0)
    bb:blitFrom(f, x, y, 0, 0, self.screen.w, self.screen.h)
    f:setRotation(r)
end
function Note:refresh(mode, r)
    if r and self.angle ~= 0 then
        local W, H = self.dimen.w, self.dimen.h
        r = self.angle == 90 and Geom:new{ x = r.y, y = W - r.x - r.w, w = r.h, h = r.w }
            or Geom:new{ x = H - r.y - r.h, y = r.x, w = r.h, h = r.w }
    end
    UIManager:setDirty(self, function() return mode or "ui", r or self.screen end)
end
--- A screen point on the image (repouso_handnote_raw.lua uses it too).
function Note:view(x, y)
    if self.angle == 90 then return self.dimen.w - 1 - y, x end
    if self.angle == 270 then return y, self.dimen.h - 1 - x end
    return x, y
end
-- the direction of a quick stroke (without direct touch), on the image
local COMPASS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }
function Note:turn(d)
    if self.angle == 0 then return d end
    for i, k in ipairs(COMPASS) do
        if k == d then return COMPASS[(i - 1 + (self.angle == 90 and 2 or 6)) % 8 + 1] end
    end
    return d
end
for _, k in ipairs({ "Tap", "Touch", "Pan", "HoldPan", "PanRelease", "HoldRelease", "Swipe", "Hold", "TwoTap" }) do
    local name = "on" .. k .. "Note"
    Note[name] = function(self, arg, ges)
        if ges and ges.pos then
            local x, y = self:view(ges.pos.x, ges.pos.y)
            local cv = self.canvas
            if k == "Touch" and not self.panel and (x < cv.x or y < cv.y or x >= cv.x + cv.w or y >= cv.y + cv.h) then
                self.closing_touch, self.touch_at = true, nil -- outside the sheet, no stroke starts
                return
            end
            ges = setmetatable({ pos = { x = x, y = y }, direction = self:turn(ges.direction) }, { __index = ges })
        end
        return NoteScreen[name](self, arg, ges)
    end
end

-- ------------------------------------------------------------ time band
function Note:paintHead()
    local bb, c, h, W, m = self.frame, self.c, self.head_h, self.dimen.w, self.m
    bb:paintRect(0, 0, W, h, c.bg)
    local function put(t, name, size, color, x, cy, w)
        local tw = TextWidget:new{ text = t, face = Font:getFace(name, size), fgcolor = color, max_width = w }
        local z = tw:getSize()
        tw:paintTo(bb, x, math.floor(cy - z.h / 2))
        tw:free()
        return z.w
    end
    local V, focus = require("repouso_view"), self.stand.focus
    local b = self.back
    local at = m
    at = at + put(os.date("%H:%M"), self.bold, math.floor(h * 0.62), c.text, at, h / 2) + 2 * m
    local small = V.formatLongDate(os.time())
    if Focus.running(self.stand) then
        small = string.format("%s · %d min", focus.step == "focus" and T("Foco") or T("Pausa"), Focus.left(self.stand))
        if Focus.held(self.stand) then small = small .. " · " .. T("tempo parado") end
    elseif focus then small = T("A pausa terminou") end
    put(small, self.reg, math.floor(h * 0.24), c.text, at, h / 2, b.x - at - m)
    bb:paintBorder(b.x, b.y, b.w, b.h, Size.border.button or 2, c.text, Size.radius.window)
    self.centered(bb, b.label, self.f_btn, c.text, b.x, b.y, b.w, b.h)
    bb:paintRect(m, h, W - 2 * m, Size.line.thin, c.line or c.muted)
    if self.head_inv then bb:invertRect(0, 0, W, h) end
end

function Note:showHead()
    self:paintHead()
    self:refresh("ui", Geom:new{ x = 0, y = 0, w = self.dimen.w, h = self.head_h })
end

--- Every minute, called by the clock: only the band. In the middle of a stroke, waits.
--- `turned`: a Pomodoro stage ended; the band flashes, and the sheet stays free.
function Note:clockTick(turned)
    if turned then self:blinkHead() end
    if self.page and (self.page.cur or self.shape_drag) then self.head_late = true; return end
    self.head_late = nil
    self:showHead()
end

function Note:blinkHead()
    self:stopBlink()
    local n = 0
    self._blink_cb = function()
        n = n + 1
        self.head_inv = n <= Note.BLINKS and n % 2 == 1 or nil
        if n <= Note.BLINKS then UIManager:scheduleIn(Note.BLINK_SECS, self._blink_cb) else self._blink_cb = nil end
        require("repouso_safe").background("nota no relógio de mesa", self.clockTick, self)
    end
    UIManager:scheduleIn(Note.BLINK_SECS, self._blink_cb)
end
function Note:stopBlink()
    if self._blink_cb then UIManager:unschedule(self._blink_cb) end
    self._blink_cb, self.head_inv = nil, nil
end
function Note:stopTimers()
    NoteScreen.stopTimers(self)
    self:stopBlink()
end
function Note:endStroke()
    NoteScreen.endStroke(self)
    if self.head_late then self:clockTick() end
end
function Note:onCloseWidget()
    NoteScreen.onCloseWidget(self)
    self.stand.over = nil
    if not self.stand.closed then self.stand:changed(); self.stand:scheduleTick() end
end

-- ------------------------------------------------------------ erasing the page
-- the question, in the image itself (a KOReader window would always come upright)
function Note:confirmDelete()
    self.panel = Tools.panelBox(self.L, "confirm", { { head = T("Apagar esta página?"), cells = {
        { label = T("Apagar"), action = { drop = true } },
        { label = T("Cancelar"), action = { keep = true } },
    } } }, self.dimen.w, self.dimen.h, self.m, self.touch)
    self:rebuild(); self:refresh("ui")
end
function Note:press(a, from_panel)
    if not (a.drop or a.keep) then return NoteScreen.press(self, a, from_panel) end
    self.panel = nil
    if a.keep then self:rebuild(); return self:refresh("ui") end
    local at = self.index
    self:dropPage()
    self:openPage(#self.ids > 0 and math.min(at or #self.ids, #self.ids) or nil)
    self:refresh("full")
end

function Note.open(stand)
    local ok, scr = pcall(function()
        pcall(function() stand.plugin.HandnoteLock.pullInk(stand.plugin) end) -- what changed in Ink Away
        return Note:new{ plugin = stand.plugin, stand = stand }
    end)
    if not ok then
        require("logger").warn("Repouso: nota no relógio de mesa:", scr)
        return stand:changed()
    end
    stand.over = scr
    UIManager:show(scr, "full")
    return scr
end

return Note
