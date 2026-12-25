--[[--
7.26: the note text on the handwritten sheet. The note is a single page: what was
typed with the keyboard appears on top, as in the note, and the pen writes on the
sheet right below. The text is only drawn: it does not become a stroke nor does the eraser
remove it; a tap on it opens the keyboard.

The ink is stored from the end of the text (the top of the sheet). The text may
grow or shrink: the ink moves along and never changes place on the sheet. A
long text shows only its end, and never takes the place of existing ink;
the old sheet, written from top to bottom, opens as it always did.
]]
local Blitbuffer = require("ffi/blitbuffer")
local HN = require("repouso_handnote")

local MAX_ABOVE, MAX_BELOW, SQUEEZED = 0.45, 0.25, 0.3 -- sheet parts
local MAX_BYTES = 3000 -- more than this doesn't fit; measuring is costly

return function(NoteScreen)

--- The text above and below this sheet, without the properties and title.
function NoteScreen:noteText()
    local VN, HT = require("repouso_vaultnotes"), require("repouso_handtext")
    local rel = self.note.rel
    local raw = VN.readEnd(self.note.sc.dir, rel)
    if not raw then return "", "" end
    return HT.around(require("repouso_panels").untitled(VN.body(raw), rel), self.id)
end

-- a piece of up to `n` bytes, from the end or start, at a line (or word) break
local function piece(md, n, from_end)
    if #md <= n then return md, false end
    if from_end then
        local s = md:sub(-n)
        local cut = s:sub(1, math.floor(n / 2)):find("\n", 1, true) or s:find("%s") or 0
        s = s:sub(cut + 1):gsub("^[\128-\191]+", "")
        local _, fences = ("\n" .. md:sub(1, #md - #s)):gsub("\n%s*```", "")
        return (fences % 2 == 1 and "```\n" or "") .. s, true
    end
    local s = md:sub(1, n)
    return s:sub(1, s:match(".*()\n", math.floor(n / 2)) or s:match(".*()%s") or n):gsub("[\192-\255][\128-\191]*$", ""), true
end

--- Draw `md` in an image of up to `room` height: its end (`from_end`) or
--- start, in whole blocks. nil if nothing fits.
function NoteScreen:textImage(md, room, from_end)
    md = md:gsub("\r", ""):gsub("^%s*\n", ""):gsub("%s+$", "")
    if md == "" or room < 3 * self.m then return nil end
    local Panels = require("repouso_panels")
    local m, W = self.m, self.L.canvas.w
    local w = math.min(W - 2 * m, require("repouso_popup").contentWidth(true))
    local c = self.c
    local function build(t) return Panels.markdownItems(w, c, t, { empty = false, max_h = math.max(room, 40) }) end
    local function free(items) for _, it in ipairs(items) do pcall(function() (it.widget or it):free() end) end end
    local more = build("…")
    local more_h = (more[1].widget or more[1]):getSize().h
    local n = MAX_BYTES
    for _ = 1, 8 do
        local part, cut = piece(md, n, from_end)
        local items = build(part)
        local hs, all = {}, 0
        for i, it in ipairs(items) do hs[i] = (it.widget or it):getSize().h; all = all + hs[i] end
        local a, b, used = 1, #items, all + 2 * m
        if cut then used = used + more_h end
        while used > room and a <= b do
            if not cut then cut, used = true, used + more_h end
            if from_end then used = used - hs[a]; a = a + 1 else used = used - hs[b]; b = b - 1 end
        end
        if a <= b then
            local bb = Blitbuffer.new(W, used, Blitbuffer.TYPE_BB8)
            bb:fill(c.bg)
            local x, y = math.floor((W - w) / 2), m
            local function put(it, h) (it.widget or it):paintTo(bb, x, y); y = y + h end
            if cut and from_end then put(more[1], more_h) end
            for i = a, b do put(items[i], hs[i]) end
            if cut and not from_end then put(more[1], more_h) end
            free(items); free(more)
            return bb
        end
        free(items)
        -- not even the last block fit: a smaller piece of it
        n = math.floor(math.min(n, #md) * 0.6)
        if n < 24 then break end
    end
    free(more)
    return nil
end

--- Put the note text on this sheet; what remains is the pen's (self.canvas).
--- true: the pen's sheet changed.
function NoteScreen:placeText()
    self:dropText()
    local base, before = self.L.canvas, self.canvas
    self.canvas = base
    if self.note and self.page then
        local ok, err = pcall(function()
            local above, below = self:noteText()
            local mx, my = HN.extent(self.page)
            -- what the ink leaves free: on a sheet written to the bottom, the usual text stays in place
            local free = base.h - my - 1
            -- the ink doesn't fit even the whole sheet (landscape): it goes scaled, and the text follows
            local small = self.page.scale or mx >= base.w or my >= base.h
            local t = { above = self:textImage(above, math.floor(small and base.h * SQUEEZED
                or math.min(base.h * MAX_ABOVE, free)), true) }
            self.text = t
            t.top = t.above and t.above:getHeight() or 0
            t.below = not small and self:textImage(below, math.floor(math.min(base.h * MAX_BELOW, free - t.top)), false)
                or nil
            local bottom = t.below and t.below:getHeight() or 0
            self.canvas = { x = base.x, y = base.y + t.top, w = base.w, h = base.h - t.top - bottom }
        end)
        if not ok then
            require("logger").warn("Repouso: texto na folha:", tostring(err))
            self:dropText()
            self.canvas = base
        end
    end
    return before ~= self.canvas
end

function NoteScreen:dropText()
    local t = self.text
    self.text = nil
    if t and t.above then t.above:free() end
    if t and t.below then t.below:free() end
end

function NoteScreen:paintText()
    local t, base, cv = self.text, self.L.canvas, self.canvas
    if t and t.above then self.frame:blitFrom(t.above, base.x, base.y, 0, 0, base.w, t.top) end
    if t and t.below then self.frame:blitFrom(t.below, base.x, cv.y + cv.h, 0, 0, base.w, t.below:getHeight()) end
end

--- Is the tap at `p` on the text?
function NoteScreen:textHit(p)
    local b, cv = self.L.canvas, self.canvas
    if not self.text or p.x < b.x or p.x >= b.x + b.w or p.y < b.y or p.y >= b.y + b.h then return false end
    return p.y < cv.y or p.y >= cv.y + cv.h
end

--- Can you switch to the keyboard from here? A loose sheet with ink becomes a note; that of
--- a note, if the note belongs to the place (Locais or Obsidian) open now.
function NoteScreen:canType()
    if self.stand or not self.plugin then return false end
    if not self.note then return not HN.empty(self.page) end
    local sc = require("repouso_vaultnotes").scope(self.plugin)
    return sc ~= nil and sc.dir == self.note.sc.dir
end

--- The keyboard, on the same note: close the sheet and edit the text; then, the note.
function NoteScreen:typeHere()
    if not self:canType() then self:rebuild(); return self:refresh("ui") end
    local VN, Panels = require("repouso_vaultnotes"), require("repouso_panels")
    local plugin, sc, rel = self.plugin, self.note.sc, self.note.rel
    local back = self.done or function() Panels.showNote(plugin, rel) end
    self.done = function()
        local small = VN.editable(sc.dir, rel)
        Panels[small and "noteEdit" or "noteAppend"](plugin, rel, back)
    end
    return self:onClose()
end

end
