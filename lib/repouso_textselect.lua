--[[--
7.14.1: select text in Repouso readings (news and notes) as in
KOReader: hold and drag, the passage is marked in the text itself and a small
menu opens near it. A tap outside unmarks.

Each paragraph is a KOReader TextBoxWidget (https://github.com/koreader/koreader)
and it is what finds the words and draws the mark; here the selection just passes from one
paragraph to the next and only what changed is redrawn.
]]
local Select = {}

--- The text boxes of the visible page, top to bottom.
local function boxesOf(page)
    local out = {}
    local function walk(w, depth)
        if type(w) ~= "table" or depth > 6 then return end
        if type(w.updateHighlight) == "function" and w.vertical_string_list then
            if w.dimen and w.dimen.x and w.dimen.h and w.dimen.h > 0 then out[#out + 1] = w end
            return
        end
        for _, x in ipairs(w) do walk(x, depth + 1) end
    end
    walk(page, 0)
    table.sort(out, function(a, b)
        if a.dimen.y ~= b.dimen.y then return a.dimen.y < b.dimen.y end
        return a.dimen.x < b.dimen.x
    end)
    return out
end

local function inside(b, pos)
    local d = b.dimen
    return pos.x >= d.x and pos.x < d.x + d.w and pos.y >= d.y and pos.y < d.y + d.h
end

--- The point inside the box (the finger may leave it while dragging).
local function pointIn(b, pos)
    local d = b.dimen
    local p = { x = math.max(0, math.min(d.w - 1, pos.x - d.x)), y = math.max(1, math.min(d.h - 1, pos.y - d.y)) }
    -- without xtext, right of the line end KOReader finds no word
    -- at all: the line's last one applies
    if not b.use_xtext and b.line_height_px then
        local line = b.vertical_string_list[math.min(
            #b.vertical_string_list,
            math.ceil(p.y / b.line_height_px) + (b.virtual_line_num or 1) - 1
        )]
        if line and type(line.width) == "number" and line.width > 0 then p.x = math.min(p.x, line.width - 1) end
    end
    return p
end

--- Redoes a box's mark and requests only that piece of the screen.
local function redraw(popup, b)
    if type(b._updateLayout) ~= "function" then return end
    local dark = popup.colors and popup.colors.dark
    -- black background: darkening does not show; lighten
    if dark then
        local rects = b.highlight_rects
        b.highlight_rects = nil
        b:_updateLayout(false)
        b.highlight_rects = rects
        for _, r in ipairs(rects or {}) do
            if b._bb and b._bb.lightenRect then b._bb:lightenRect(r.x, r.y, r.w, r.h, 0.35) end
        end
    else
        b:_updateLayout(false)
    end
    require("ui/uimanager"):setDirty(popup, function() return "ui", b.dimen end)
end

local function mark(popup, b, from, to)
    b.highlight_text_selection = true
    b.hold_start_pos, b.hold_end_pos = from, to
    if b:updateHighlight() then redraw(popup, b) end
end

local function update(popup, sel, pos)
    local list, last = sel.boxes, sel.first
    if inside(list[sel.first], pos) then last = sel.first
    else
        for i, b in ipairs(list) do if pos.y >= b.dimen.y then last = i end end
        if pos.y < list[1].dimen.y then last = 1 end
    end
    local a, z = math.min(sel.first, last), math.max(sel.first, last)
    for i, b in ipairs(list) do
        if i < a or i > z then
            if b.hold_start_pos then mark(popup, b, nil, nil) end
        else
            local d = b.dimen
            local head, tail = pointIn(b, { x = d.x, y = d.y }), pointIn(b, { x = d.x + d.w, y = d.y + d.h })
            local from, to
            if a == z then from, to = pointIn(b, sel.pos), pointIn(b, pos)
            elseif i == sel.first then from, to = pointIn(b, sel.pos), last > i and tail or head
            elseif i == last then from, to = pointIn(b, pos), sel.first < i and head or tail
            else from, to = head, tail end
            mark(popup, b, from, to)
        end
    end
end

--- The finger held: starts, if there is text there.
function Select.start(popup, page, pos)
    Select.clear(popup)
    local list = boxesOf(page)
    for i, b in ipairs(list) do
        if inside(b, pos) then
            popup._selection = { boxes = list, first = i, pos = { x = pos.x, y = pos.y } }
            update(popup, popup._selection, pos)
            return true
        end
    end
    return false
end

function Select.pan(popup, pos)
    local sel = popup._selection
    if sel and not sel.done then update(popup, sel, pos) end
end

--- Released: the marked text (paragraphs as lines) or nil.
function Select.finish(popup, pos)
    local sel = popup._selection
    if not sel or sel.done then return nil end
    if pos then update(popup, sel, pos) end
    sel.done = true
    local parts = {}
    for _, b in ipairs(sel.boxes) do
        local i, j = b.highlight_start_idx, b.highlight_end_idx
        if b.hold_start_pos and i and j then
            local t
            if b._xtext then t = b._xtext:getText(i, j)
            elseif type(b.charlist) == "table" then t = table.concat(b.charlist, "", i, j) end
            if type(t) == "string" and t:match("%S") then parts[#parts + 1] = t end
        end
    end
    if #parts == 0 then Select.clear(popup); return nil end
    return table.concat(parts, "\n")
end

--- Unmarks (only marked boxes are redrawn).
function Select.clear(popup)
    local sel = popup._selection
    popup._selection = nil
    if not sel then return end
    for _, b in ipairs(sel.boxes) do
        if b.hold_start_pos then pcall(mark, popup, b, nil, nil) end
    end
end

--- From top to bottom of what is marked, on screen.
function Select.extent(popup)
    local y0, y1
    for _, b in ipairs(popup._selection and popup._selection.boxes or {}) do
        for _, r in ipairs(b.hold_start_pos and b.highlight_rects or {}) do
            local top = b.dimen.y + r.y
            y0, y1 = math.min(y0 or top, top), math.max(y1 or 0, top + r.h)
        end
    end
    return y0, y1
end

--- The menu, two actions per row, below the passage (or above; lacking room, in the
--- middle). `actions`: { text, callback }.
function Select.menu(popup, actions)
    local ButtonDialog = require("ui/widget/buttondialog")
    local UIManager = require("ui/uimanager")
    local Safe = require("repouso_safe")
    local Screen = require("device").screen
    local y0, y1 = Select.extent(popup)
    local dialog
    local rows = { {} }
    for _, a in ipairs(actions) do
        if #rows[#rows] == 2 then rows[#rows + 1] = {} end
        table.insert(rows[#rows], { text = a.text, callback = Safe.wrap("seleção › " .. a.text, function()
            UIManager:close(dialog)
            Select.clear(popup)
            a.callback(popup)
        end) })
    end
    dialog = ButtonDialog:new{
        buttons = require("repouso_popup").tall(rows),
        modal = true, -- the reading is too: without this the menu would open behind it
        anchor = function()
            if not y0 then return end
            local pad = math.floor(Screen:getHeight() * 0.008)
            local h = dialog:getContentSize().h + 2 * pad
            local x = math.floor((Screen:getWidth() - dialog:getContentSize().w) / 2)
            if y1 + h <= Screen:getHeight() then return { x = x, y = y1 + pad, w = 0, h = 0 }, true end
            if h <= y0 then return { x = x, y = y0 - pad, w = 0, h = 0 } end
        end,
        tap_close_callback = function() Select.clear(popup) end,
    }
    popup._select_dialog = dialog
    UIManager:show(dialog)
    return dialog
end

return Select
