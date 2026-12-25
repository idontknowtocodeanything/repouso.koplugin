--[[--
7.10: see the sheet up close (zoom) and move it, as in Ink Away
(https://github.com/EmirErtorer/ink-away.koplugin, docs/FEATURES.md, "Zoom" and
"Gestures"; no code copied). The magnifier in the page bar shows the
buttons in the sheet corner: Mover, +, the percentage (back to 100%) and −. With
direct touch, two fingers too: together they move, spreading or pinching zooms.

self.z: the zoom (1 to 4). self.vx, self.vy: the visible sheet corner, in screen
px already zoomed. On the page the stroke always keeps the 100% position.
While the finger moves, a snapshot of the sheet moves (cheap); the strokes are
redrawn only once, at the end.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local HN = require("repouso_handnote")
local Tools = require("repouso_handnote_tools")

local STEPS = { 1, 1.5, 2, 3, 4 }
local PAN_PACE = 0.12 -- s between two screen refreshes while the finger moves

return function(NoteScreen)

local function clamp(v, lo, hi) return v < lo and lo or v > hi and hi or v end
local function round(v) return math.floor(v + 0.5) end

--- 100%, not moved (new page, sheet of another size).
function NoteScreen:resetView()
    self.z, self.vx, self.vy = 1, 0, 0
    self:panDone()
    if self.tool == "hand" then self:leaveHand() end
    self:viewChanged()
end

function NoteScreen:viewChanged()
    local cv = self.canvas
    self.vx = clamp(round(self.vx), 0, math.max(0, math.floor(cv.w * self.z) - cv.w))
    self.vy = clamp(round(self.vy), 0, math.max(0, math.floor(cv.h * self.z) - cv.h))
    if self.page then
        self.page.fine = self.z > 1 or nil
        self.page.step = self.z > 1 and math.max(0.5, HN.MIN_STEP / self.z) or nil
    end
end

--- A screen point on the page (at 100%), without leaving the visible sheet.
function NoteScreen:toPage(pos)
    local cv = self.canvas
    return (clamp(pos.x - cv.x, 0, cv.w - 1) + self.vx) / self.z, (clamp(pos.y - cv.y, 0, cv.h - 1) + self.vy) / self.z
end
--- And back: from the page to the visible sheet.
function NoteScreen:toCanvas(x, y) return x * self.z - self.vx, y * self.z - self.vy end

--- Zoom `z`, with screen point (sx, sy) held still (without it, the sheet middle).
function NoteScreen:setZoom(z, sx, sy)
    z = clamp(z, STEPS[1], STEPS[#STEPS])
    if z < 1.08 then z = 1 end
    if z == self.z then return false end
    local cv = self.canvas
    local ax, ay = (sx or cv.x + cv.w / 2) - cv.x, (sy or cv.y + cv.h / 2) - cv.y
    local k = z / self.z
    self.vx, self.vy, self.z = (self.vx + ax) * k - ax, (self.vy + ay) * k - ay, z
    self:viewChanged()
    if z == 1 and self.tool == "hand" then self:leaveHand() end
    return true
end

function NoteScreen:zoomStep(dir)
    local z = self.z
    if dir > 0 then for _, s in ipairs(STEPS) do if s > z + 0.05 then return self:setZoom(s) end end
    else for i = #STEPS, 1, -1 do if STEPS[i] < z - 0.05 then return self:setZoom(STEPS[i]) end end end
    return false
end

-- the Mover button: tap, move with one finger; tap again, the previous tool returns
function NoteScreen:toggleHand()
    if self.tool == "hand" then return self:leaveHand() end
    if self.z <= 1 then return end
    self.tool_before, self.tool = self.tool, "hand"
end
function NoteScreen:leaveHand() self.tool, self.tool_before = self.tool_before or "pen", nil end

-- ---------------------------------------------------------------- moving
--- The sheet moves (dx, dy) on screen, along with the finger.
function NoteScreen:panBy(dx, dy)
    local ox, oy = self.vx, self.vy
    self.vx, self.vy = self.vx - dx, self.vy - dy
    self:viewChanged()
    if self.vx == ox and self.vy == oy then return end
    local cv = self.canvas
    if not self.pan then
        local shot = Blitbuffer.new(cv.w, cv.h, Blitbuffer.TYPE_BB8)
        shot:blitFrom(self.frame, 0, 0, cv.x, cv.y, cv.w, cv.h)
        self.pan = { shot = shot, x = ox, y = oy }
    end
    if self.pan.wait then self.pan.late = true else self:panShow() end
end

function NoteScreen:panShow()
    local cv, pan, bb = self.canvas, self.pan, self.frame
    local dx, dy = pan.x - self.vx, pan.y - self.vy
    bb:paintRect(cv.x, cv.y, cv.w, cv.h, self.c.bg)
    local w, h = cv.w - math.abs(dx), cv.h - math.abs(dy)
    if w > 0 and h > 0 then
        bb:blitFrom(pan.shot, cv.x + math.max(0, dx), cv.y + math.max(0, dy), math.max(0, -dx), math.max(0, -dy), w, h)
    end
    self:paintStrip()
    self:refresh("fast", Geom:new{ x = cv.x, y = cv.y, w = cv.w, h = cv.h })
    pan.wait, pan.late = true, nil
    self._pan_cb = self._pan_cb or function()
        if not self.pan then return end
        self.pan.wait = nil
        if self.pan.late then self:panShow() end
    end
    UIManager:scheduleIn(PAN_PACE, self._pan_cb)
end

--- The finger left: drop the snapshot. true if the sheet moved.
function NoteScreen:panDone()
    if self._pan_cb then UIManager:unschedule(self._pan_cb) end
    local pan = self.pan
    self.pan, self.hand_at = nil, nil
    if pan and pan.shot then pan.shot:free() end
    return pan ~= nil
end

function NoteScreen:handMove(pos)
    local at = self.hand_at
    self.hand_at = { x = pos.x, y = pos.y }
    if at then self:panBy(pos.x - at.x, pos.y - at.y) end
end

-- two fingers (only with direct touch): together they move; spreading or pinching, zoom
-- all at once, at the end (like Ink Away: less e-ink ghosting)
local function middle(ax, ay, bx, by)
    return (ax + bx) / 2, (ay + by) / 2, math.max(1, math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2))
end
function NoteScreen:rawPinchStart(ax, ay, bx, by)
    local x, y, d = middle(ax, ay, bx, by)
    self.pinch = { x = x, y = y, d = d, px = x, py = y, k = 1 }
end
function NoteScreen:rawPinch(ax, ay, bx, by)
    local p = self.pinch
    if not p then return end
    local x, y, d = middle(ax, ay, bx, by)
    p.k = d / p.d
    if math.abs(p.k - 1) > 0.18 then p.zoom = true end
    if not p.zoom then self:panBy(x - p.px, y - p.py) end
    p.px, p.py = x, y
end
function NoteScreen:rawPinchEnd()
    local p = self.pinch
    self.pinch = nil
    local moved = self:panDone()
    if p and p.zoom and self:setZoom(self.z * p.k, p.px, p.py) then
        self.strip_on = true
        self:rebuild(); self:refresh("ui")
    elseif moved then self:repaintBox() end
end

-- ---------------------------------------------------------------- the corner buttons
--- The zoom buttons, at the top right of the sheet (away from the writing hand).
function NoteScreen:stripBox()
    if not self.strip_on then return nil end
    local cv, b = self.canvas, self.touch
    local x, y = cv.x + cv.w - b - 1, cv.y + 1
    local box = { x = x, y = y, w = b, h = 4 * b, cells = {} }
    for i, a in ipairs({ { hand = true }, { zoom_in = true }, { zoom_fit = true }, { zoom_out = true } }) do
        box.cells[i] = { x = x, y = y + (i - 1) * b, w = b, h = b, action = a }
    end
    return box
end

function NoteScreen:zoomLabel() return string.format("%d%%", round(self.z * 100)) end

function NoteScreen:paintStrip()
    local box = self:stripBox()
    if self.strip_bb then -- already drawn: just put them back over the stroke
        if box then self.frame:blitFrom(self.strip_bb, box.x, box.y, 0, 0, box.w, box.h) end
        return
    end
    if not box then return end
    local bb, c = self.frame, self.c
    local line, bw, r = c.line or c.muted, Size.border.button or 2, Size.radius.window
    bb:paintRect(box.x, box.y, box.w, box.h, c.bg)
    for i, cell in ipairs(box.cells) do
        local a = cell.action
        local on = a.hand and self.tool == "hand"
        local off = (a.zoom_in and self.z >= STEPS[#STEPS]) or (not a.zoom_in and self.z <= 1)
        local fg = on and c.bg or off and line or c.text
        if on then bb:paintRoundedRect(cell.x + 4, cell.y + 4, cell.w - 8, cell.h - 8, c.text, r) end
        if a.hand then
            Tools.icon(bb, "hand", cell.x + cell.w / 2, cell.y + cell.h / 2, cell.h * 0.5, fg, on)
        elseif a.zoom_fit then
            self.centered(bb, self:zoomLabel(), self.f_cell_on, c.text, cell.x + 2, cell.y, cell.w - 4, cell.h)
        else
            self.centered(bb, a.zoom_in and "+" or "−", self.f_btn, fg, cell.x, cell.y, cell.w, cell.h)
        end
        if i > 1 then bb:paintRect(cell.x + 8, cell.y, cell.w - 16, Size.line.thin, line) end
    end
    bb:paintBorder(box.x, box.y, box.w, box.h, bw, c.text, r)
    self.strip_bb = Blitbuffer.new(box.w, box.h, Blitbuffer.TYPE_BB8)
    self.strip_bb:blitFrom(bb, 0, 0, box.x, box.y, box.w, box.h)
end

function NoteScreen:dropStrip()
    if self.strip_bb then self.strip_bb:free(); self.strip_bb = nil end
end

--- The corner button at `p`, if any.
function NoteScreen:stripHit(p)
    local box = not self.panel and self:stripBox()
    if not box or p.x < box.x or p.x >= box.x + box.w or p.y < box.y or p.y >= box.y + box.h then return nil end
    return box.cells[math.min(#box.cells, math.floor((p.y - box.y) / self.touch) + 1)]
end

--- The actions of the magnifier and corner buttons. true if it was one of them.
function NoteScreen:pressView(a)
    if a.zoom_bar then
        self.strip_on = not self.strip_on or nil
        if not self.strip_on and self.tool == "hand" then self:leaveHand() end
    elseif a.hand then self:toggleHand()
    elseif a.zoom_in then self:zoomStep(1)
    elseif a.zoom_out then self:zoomStep(-1)
    elseif a.zoom_fit then self:setZoom(1)
    else return false end
    return true
end

end
