--[[--
The finger in the notebook: direct touch, stroke, eraser, shapes and gestures
(split from repouso_handnote_ui.lua, which loads it).
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local HN = require("repouso_handnote")
local Tools = require("repouso_handnote_tools")
local Raw = require("repouso_handnote_raw")
local Screen = Device.screen

return function(NoteScreen)

-- ---------------------------------------------------------------- direct touch
local function inside(r, p) return p.x >= r.x and p.x < r.x + r.w and p.y >= r.y and p.y < r.y + r.h end

function NoteScreen:installRaw()
    self.raw_supported = (Device.input and Device.input.gesture_detector and true) or false
    if not self.raw_wanted or self.raw then return end
    local ok, r = pcall(Raw.install, self, Device, Screen)
    self.raw = ok and r or nil
end

function NoteScreen:uninstallRaw()
    if self.raw then pcall(Raw.uninstall, self.raw); self.raw = nil end
end

--- Is the contact at (x, y) for the sheet? (outside the sheet, on the collapsed
--- button or with a settings sheet open, it is left for gestures)
function NoteScreen:rawCanOwn(x, y)
    if self.panel or not self.frame then return false end
    local p = { x = x, y = y }
    if not inside(self.canvas, p) or self:stripHit(p) then return false end
    -- only with the notebook in front
    local ok, top = pcall(function() return UIManager:getTopmostVisibleWidget() end)
    if ok and top and top ~= self and not top.toast then return false end
    return true
end
function NoteScreen:rawDown(x, y) self:startStroke({ x = x, y = y }) end
function NoteScreen:rawMove(x, y) self:moveTo({ x = x, y = y }) end
-- 7.10: it was the hand, not the finger: what it did vanishes (ink, shape or eraser)
function NoteScreen:cancelStroke()
    local p, d = self.page, self.shape_drag
    if d then d.x1, d.y1 = d.x0, d.y0
    elseif p and p.cur then HN.cancel(p); self:repaintBox()
    elseif p and self.erase_group and self.erase_group.op and p.ops[#p.ops] == self.erase_group.op then
        HN.undo(p)
        p.redo[#p.redo] = nil
    end
end
function NoteScreen:rawUp(cancel)
    if cancel then self:cancelStroke() end
    self:endStroke()
    -- 7.9.2: direct touch generates no gestures, and the Kindle thought nobody
    -- was touching it: notify (at most every 30 s) so it does not sleep mid-writing
    local now = os.time()
    if not self._awake_at or now - self._awake_at >= 30 then
        self._awake_at = now
        pcall(function() UIManager.event_hook:execute("InputEvent") end)
    end
end
function NoteScreen:rawFlush() self:flushDirty() end
function NoteScreen:rawUndo() self:press({ undo = true }) end

-- ---------------------------------------------------------------- stroke
-- joins the frame's pieces in a single rectangle (one refresh per frame);
-- in px of the visible sheet
function NoteScreen:markDirty(x0, y0, x1, y1, pad)
    local cv = self.canvas
    local rx0, ry0 =
        math.floor(math.max(cv.x, cv.x + math.min(x0, x1) - pad)),
        math.floor(math.max(cv.y, cv.y + math.min(y0, y1) - pad))
    local rx1, ry1 =
        math.ceil(math.min(cv.x + cv.w, cv.x + math.max(x0, x1) + pad)),
        math.ceil(math.min(cv.y + cv.h, cv.y + math.max(y0, y1) + pad))
    if rx1 <= rx0 or ry1 <= ry0 then return end
    local d = self.pending_rect
    if d then
        d[1], d[2], d[3], d[4] =
            math.min(d[1], rx0), math.min(d[2], ry0), math.max(d[3], rx1), math.max(d[4], ry1)
    else
        self.pending_rect = { rx0, ry0, rx1, ry1 }
    end
    local b = self.stroke_box
    if b then
        b[1], b[2], b[3], b[4] =
            math.min(b[1], rx0), math.min(b[2], ry0), math.max(b[3], rx1), math.max(b[4], ry1)
    else
        self.stroke_box = { rx0, ry0, rx1, ry1 }
    end
    if self:gestureDraws() then self:flushDirty() end
end

function NoteScreen:flushDirty()
    local d = self.pending_rect
    if not d then return end
    self.pending_rect = nil
    local st = self.strip_on and self:stripBox()
    if st and d[3] > st.x and d[2] < st.y + st.h then self:paintStrip() end -- the corner buttons stay on top
    self:refresh("fast", Geom:new{ x = d[1], y = d[2], w = d[3] - d[1], h = d[4] - d[2] })
end

-- end of stroke: that piece in grayscale (e-ink fast mode only has
-- black and white, and left paper and pencil jagged)
function NoteScreen:settleBox()
    local b = self.stroke_box
    self.stroke_box = nil
    if not b then return end
    self:flushDirty()
    self:refresh("ui", Geom:new{ x = b[1], y = b[2], w = b[3] - b[1], h = b[4] - b[2] })
end

-- 7.9.2: the grays only when the hand rests (like Ink Away, 0.8 s)
function NoteScreen:settleLater()
    self._settle_cb = self._settle_cb or function()
        if self.page and (self.page.cur or self.shape_drag) then return end -- the end of the stroke marks again
        require("repouso_safe").background("nota à mão", self.settleBox, self) -- 7.32: an error in a timer closes KOReader
    end
    UIManager:unschedule(self._settle_cb)
    UIManager:scheduleIn(0.8, self._settle_cb)
end

-- 7.9.2: 4 s without writing: the page goes to disk (a crash does not lose the note)
function NoteScreen:saveLater()
    if not self.dirty then return end
    self._save_cb = self._save_cb or function()
        if self.page and (self.page.cur or self.shape_drag) then return end
        self.since_save = 0
        require("repouso_safe").background("nota à mão", self.savePage, self, true)
    end
    UIManager:unschedule(self._save_cb)
    UIManager:scheduleIn(4, self._save_cb)
end

function NoteScreen:repaintBox()
    self:paintCanvas()
    self:paintStrip()
    local cv = self.canvas
    self:refresh("ui", Geom:new{ x = cv.x, y = cv.y, w = cv.w, h = cv.h })
end

function NoteScreen:startStroke(pos)
    if self.panel then return end -- with a sheet open, a tap only closes it
    if self.tool == "hand" then return self:handMove(pos) end
    if self.tool == "eraser" then return self:eraseAt(pos) end
    local x, y = self:toPage(pos)
    if self.tool == "shapes" then return self:shapeStart(x, y) end
    local w, g, tip, under = HN.penStyle(self.pen_kind, self.size)
    local s = HN.begin(self.page, x, y, w, g, tip, under)
    if not s then return end
    self.dirty = true
    self.sx, self.sy = x, y
    self.live = { w = w, color = (g > 0) and self.tone(g) or self.ink, sq = tip == "s", under = under }
    self:drawPiece(s[1], s[2], s[1], s[2])
    self:armHold()
end

-- paints a part of the image and marks that piece of the screen
function NoteScreen:drawPiece(x0, y0, x1, y1)
    local lv = self.live or { w = HN.penStyle(self.pen_kind, self.size), color = self.ink }
    local bb = self:canvasTarget()
    local w = math.max(1, math.floor(lv.w * self.z + 0.5))
    x0, y0 = self:toCanvas(x0, y0)
    x1, y1 = self:toCanvas(x1, y1)
    HN.drawSegment(bb, 0, 0, x0, y0, x1, y1, w, lv.color, lv.sq)
    self:markDirty(x0, y0, x1, y1, w + 2)
end

function NoteScreen:moveTo(pos)
    if self.panel then return end
    if self.tool == "hand" then return self:handMove(pos) end
    if self.tool == "eraser" then return self:eraseAt(pos) end
    local x, y = self:toPage(pos)
    if self.tool == "shapes" then return self:shapeMove(x, y) end
    if not self.page.cur then return self:startStroke(pos) end
    -- 7.9: the stabilizer (moving average): the finger's tremor goes, the handwriting stays
    local a = Tools.STAB[self.stab] or 1
    self.sx = (self.sx or x) + (x - (self.sx or x)) * a
    self.sy = (self.sy or y) + (y - (self.sy or y)) * a
    self.rx, self.ry = x, y
    local x0, y0, x1, y1 = HN.extend(self.page, self.sx, self.sy)
    if x0 then self:drawPiece(x0, y0, x1, y1); self:armHold() end
end

-- 7.9: "hold to straighten" (Ink Away): still at the end, the line goes straight
function NoteScreen:armHold()
    if not self.straighten or self.tool ~= "pen" then return end
    -- the tremor of a still finger does not restart the wait
    local s, a, still = self.page.cur, self.hold_at, 7 / self.z
    if #s > 2 and a and math.abs(s[#s - 1] - a[1]) <= still and math.abs(s[#s] - a[2]) <= still then return end
    self.hold_at = { s[#s - 1], s[#s] }
    self._hold_cb = self._hold_cb or function()
        local cur = self.page and self.page.cur
        if cur and HN.straighten(cur, 90 / self.z) then
            self.straightened = true
            self:repaintBox()
        end
    end
    UIManager:unschedule(self._hold_cb)
    UIManager:scheduleIn(0.7, self._hold_cb)
end

function NoteScreen:endStroke()
    if self._hold_cb then UIManager:unschedule(self._hold_cb) end
    if self.shape_drag then return self:shapeEnd() end
    if self.tool == "hand" and not self.pinch then
        if self:panDone() then self:repaintBox() end
        return
    end
    if self.page and self.page.cur then
        -- the point where the finger left (the stabilizer lags a bit behind)
        if self.rx and not self.straightened then
            local x0, y0, x1, y1 = HN.extend(self.page, self.rx, self.ry)
            if x0 then self:drawPiece(x0, y0, x1, y1) end
        end
        local under = self.live and self.live.under
        HN.finish(self.page)
        -- every 20 strokes, the page goes to disk (a crash does not lose everything)
        self.since_save = (self.since_save or 0) + 1
        if self.since_save >= 20 then self.since_save = 0; self:savePage(true) end
        local b = under and self.stroke_box
        if b then -- the highlighter goes under the ink
            self:paintCanvas(b[1] - self.canvas.x, b[2] - self.canvas.y, b[3] - b[1], b[4] - b[2])
            self:paintStrip()
        end
        self:settleLater()
    end
    self:saveLater()
    self.rx, self.ry, self.live, self.straightened = nil, nil, nil, nil
    self.ex, self.ey = nil, nil
    self.erase_group = nil -- 7.7.1: the next eraser gesture is another undo step
    if self.erase_pending then
        self.erase_pending = nil
        self:repaintBox()
    end
end

-- 7.9.2: the eraser path turns white at once; the paper returns at the end of the gesture
function NoteScreen:eraseWipe(x0, y0, x1, y1, r)
    local cv, bb = self.canvas, self.frame
    x0, y0 = self:toCanvas(x0, y0)
    x1, y1 = self:toCanvas(x1, y1)
    r = r * self.z
    local ax, ay = math.max(0, math.min(x0, x1) - r), math.max(0, math.min(y0, y1) - r)
    local bx, by = math.min(cv.w, math.max(x0, x1) + r), math.min(cv.h, math.max(y0, y1) + r)
    if bx > ax and by > ay then
        bb:paintRect(
            math.floor(cv.x + ax),
            math.floor(cv.y + ay),
            math.floor(bx - ax),
            math.floor(by - ay),
            self.c.bg
        )
    end
    self:markDirty(ax, ay, bx, by, 0)
end

function NoteScreen:eraseAt(pos)
    local x, y = self:toPage(pos)
    self.erase_group = self.erase_group or {}
    local r = (Tools.ERASERS[self.eraser] or HN.ERASER) / self.z -- with zoom, erases finer
    -- 7.9.2: from the previous point to here, without skipping (a fast finger left gaps)
    local x0, y0 = self.ex or x, self.ey or y
    self.ex, self.ey = x, y
    local steps = math.max(1, math.ceil(math.max(math.abs(x - x0), math.abs(y - y0)) / r))
    local n = 0
    for k = 1, steps do
        local px, py = x0 + (x - x0) * k / steps, y0 + (y - y0) * k / steps
        n = n + (self.eraser_mode == "area" and HN.eraseArea(self.page, px, py, r, self.erase_group)
            or HN.eraseAt(self.page, px, py, r, self.erase_group))
    end
    if n > 0 then
        self.dirty = true
        self.erase_pending = true
        self:eraseWipe(x0, y0, x, y, r)
        -- the sheet is redrawn at the end of the gesture (a single redraw)
    end
end

-- ---------------------------------------------------------------- shapes
function NoteScreen:shapeStart(x, y)
    local cv = self.canvas
    local snap = Blitbuffer.new(cv.w, cv.h, Blitbuffer.TYPE_BB8)
    snap:blitFrom(self.frame, 0, 0, cv.x, cv.y, cv.w, cv.h)
    self.shape_drag = { x0 = x, y0 = y, x1 = x, y1 = y, snap = snap }
end

function NoteScreen:shapePts(d) return HN.shapePoints(self.shape, d.x0, d.y0, d.x1, d.y1) end

function NoteScreen:shapeMove(x, y)
    local d = self.shape_drag
    if not d then return self:shapeStart(x, y) end
    local cv, w = self.canvas, HN.penStyle(self.pen_kind, self.size)
    w = math.max(1, math.floor(w * self.z + 0.5))
    local pad = math.ceil(w + 30 * self.z)
    -- restores the previous piece (without the old shape) and draws the new one
    local x0, y0 = self:toCanvas(d.x0, d.y0)
    local px, py = self:toCanvas(d.x1, d.y1)
    local bx0, by0 =
        math.max(0, math.floor(math.min(x0, px) - pad)), math.max(0, math.floor(math.min(y0, py) - pad))
    local bx1, by1 =
        math.min(cv.w, math.ceil(math.max(x0, px) + pad)), math.min(cv.h, math.ceil(math.max(y0, py) + pad))
    self.frame:blitFrom(d.snap, cv.x + bx0, cv.y + by0, bx0, by0, bx1 - bx0, by1 - by0)
    self:markDirty(bx0, by0, bx1, by1, 0)
    d.x1, d.y1 = x, y
    local pts, bb = self:shapePts(d), self:canvasTarget()
    for k = 1, #pts - 3, 2 do
        local ax, ay = self:toCanvas(pts[k], pts[k + 1])
        local zx, zy = self:toCanvas(pts[k + 2], pts[k + 3])
        HN.drawSegment(bb, 0, 0, ax, ay, zx, zy, w, self.ink)
    end
    px, py = self:toCanvas(x, y)
    self:markDirty(math.min(x0, px), math.min(y0, py), math.max(x0, px), math.max(y0, py), pad)
end

function NoteScreen:shapeEnd()
    local d = self.shape_drag
    self.shape_drag = nil
    if d.snap then d.snap:free() end
    if math.abs(d.x1 - d.x0) + math.abs(d.y1 - d.y0) >= 6 / self.z then
        if HN.addShape(self.page, self:shapePts(d), HN.penStyle(self.pen_kind, self.size)) then self.dirty = true end
    end
    self.stroke_box = nil
    self:repaintBox()
end

-- ---------------------------------------------------------------- gestures
local function guarded(self, fn, ...)
    local ok, err = pcall(fn, self, ...)
    if not ok then require("logger").warn("Repouso: nota à mão:", err) end
    return true
end

-- 7.9.2: with direct touch on, only it lays ink (two fingers leave no dot).
-- Without it, the stroke only starts when the finger moves, holds or leaves.
function NoteScreen:gestureDraws() return not (self.raw and not self.raw.off) end
function NoteScreen:beginPending()
    local p = self.touch_at
    self.touch_at = nil
    if p then self:startStroke(p) end
end
local function gestureMove(self, pos)
    if not self:gestureDraws() or self.closing_touch then return end
    self:beginPending()
    self:moveTo(pos)
end
function NoteScreen:onTouchNote(_, ges)
    return guarded(self, function()
        local pn = self.panel
        if pn and not inside(pn, ges.pos) then -- tapping the sheet closes the settings sheet; the next stroke already writes
            self.panel, self.closing_touch = nil, true
            self:rebuild(); self:refresh("ui")
            return
        end
        self.closing_touch = self:stripHit(ges.pos) and true or nil
        if self.closing_touch then return end
        if self:gestureDraws() and not pn then self.touch_at = ges.pos end
    end)
end
function NoteScreen:onPanNote(_, ges) return guarded(self, gestureMove, ges.pos) end
function NoteScreen:onHoldPanNote(_, ges) return guarded(self, gestureMove, ges.pos) end
function NoteScreen:onPanReleaseNote() return guarded(self, function() self:beginPending(); self:endStroke() end) end
function NoteScreen:onHoldNote() return true end -- a still finger continues the stroke
function NoteScreen:onHoldReleaseNote(_, ges)
    -- 7.9.2: a long press on a button counts as a tap
    if ges and ges.pos and (self.panel or not inside(self.canvas, ges.pos) or self:stripHit(ges.pos)) then
        return self:onTapNote(nil, ges)
end
return guarded(self, function()
    self:beginPending()
    self:endStroke()
end)
end
function NoteScreen:onTwoTapNote()
return guarded(self, function()
    self.touch_at = nil
    self:press({ undo = true })
end)
end

-- a quick line arrives as a "swipe" (without direct touch): becomes a straight stroke
local DIRS = {
    north = { 0, -1 },
    south = { 0, 1 },
    east = { 1, 0 },
    west = { -1, 0 },
    northeast = { 0.7071, -0.7071 },
    northwest = { -0.7071, -0.7071 },
    southeast = { 0.7071, 0.7071 },
    southwest = { -0.7071, 0.7071 },
}
function NoteScreen:onSwipeNote(_, ges)
    return guarded(self, function()
        if not self:gestureDraws() or self.closing_touch then return end
        local d = DIRS[ges.direction]
        self:beginPending()
        if self.page.cur then
            if d and ges.distance then
                local sx, sy = self:toCanvas(self.page.cur[1], self.page.cur[2])
                self:moveTo({
                    x = self.canvas.x + sx + d[1] * ges.distance,
                    y = self.canvas.y + sy + d[2] * ges.distance,
                })
            end
            self:endStroke()
            return
        end
        if not (d and ges.pos and ges.distance) then return end
        self:startStroke(ges.pos)
        self:moveTo({ x = ges.pos.x + d[1] * ges.distance, y = ges.pos.y + d[2] * ges.distance })
        self:endStroke()
    end)
end

function NoteScreen:onTapNote(_, ges)
    return guarded(self, function()
        local p = ges.pos
        if self.panel then
            local pn = self.panel
            for _, it in ipairs(pn.items) do
                for _, cell in ipairs(it.cells or {}) do
                    if inside(cell, p) then return self:press(cell.action, true) end
                end
                if not it.cells and inside(it, p) then return self:press(it.action, true) end
            end
            if inside(pn, p) then return end
            -- outside the sheet: closes; on a toolbar button, it counts too
            self.panel = nil
            local hit
            for _, b in ipairs(self.buttons) do if inside(b, p) then hit = b end end
            self:rebuild(); self:refresh("ui")
            if hit and hit.tool ~= pn.kind then return self:press(hit.action) end
            return
        end
        for _, b in ipairs(self.buttons) do
            if inside(b, p) then return self:press(b.action) end
        end
        if self:textHit(p) then return self:press({ type_note = true }) end
        local cell = self:stripHit(p)
        if cell then self.closing_touch, self.touch_at = nil, nil; return self:press(cell.action) end
        if inside(self.canvas, p) then
            -- a tap is a dot ("touch" already drew it); with the eraser, erases
            if self.closing_touch then self.closing_touch = nil; return end
            self:beginPending()
            self:endStroke()
        end
    end)
end
end
