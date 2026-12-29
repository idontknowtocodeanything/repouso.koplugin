--[[--
7.33: tapping an item of a Bookshelf card opens that item. The drawing
(repouso_cards.lua) marks its rows, its titles and the weather with `mark`; here the
finished card is measured, with the same arithmetic KOReader paints it with, and the
regions go to Bookshelf (ctx.set_tap_regions). A region only holds a text that names
the item: on the tap it is looked up again in what is stored, and if it is gone the
tap is the card's usual one.
]]
local Touch = {}

--- The least height of a row's region: 48 px on a 167 ppi Kindle.
function Touch.least()
    local ok, dpi = pcall(function() return require("device").screen:getDPI() end)
    return math.max(48, math.floor(48 * (ok and tonumber(dpi) or 167) / 167 + 0.5))
end

-- ---------------------------------------------------------------- names
function Touch.event(e) return "e:" .. tostring(e.start) .. ":" .. tostring(e.summary) end
--- TaskNotes: the file; Mindwtr: the place in the list and the title (the stored list has no id).
function Touch.task(it) return "t:" .. tostring(it.order) .. ":" .. tostring(it.title) end
function Touch.news(it) return "n:" .. require("repouso_rss").newsKey(it) end

--- Marks a widget: `id` (nil: only marks where the one above ends), the width of
--- its column and what it is ("row", "title" or "area").
function Touch.mark(widget, id, w, kind)
    widget._tap = { id = id, w = w, kind = kind }
    return widget
end

-- ---------------------------------------------------------------- measuring
--- Where each marked widget is, as VerticalGroup, HorizontalGroup, LeftContainer and
--- CenterContainer paint their children.
local function find(widget, x, y, out)
    local size, t = widget:getSize(), rawget(widget, "_tap")
    if t then
        local last = out[#out]
        if last and t.id and last.id == t.id and last.x == x then last.y1 = y + size.h; return end -- value and complement
        out[#out + 1] = { id = t.id, kind = t.kind, x = x, w = t.w or size.w, y0 = y, y1 = y + size.h }
        return
    end
    local class = getmetatable(widget)
    if class == require("ui/widget/verticalgroup") then
        for _, c in ipairs(widget) do
            local s = c:getSize()
            find(c, widget.align == "center" and x + math.floor((size.w - s.w) / 2) or x, y, out)
            y = y + s.h
        end
    elseif class == require("ui/widget/horizontalgroup") then
        for _, c in ipairs(widget) do
            local s = c:getSize()
            find(c, x, widget.align == "center" and y + math.floor((size.h - s.h) / 2) or y, out)
            x = x + s.w
        end
    elseif widget[1] and widget.dimen then
        local s = widget[1]:getSize()
        local center = class == require("ui/widget/container/centercontainer")
        find(widget[1], center and x + math.floor((widget.dimen.w - s.w) / 2) or x,
            y + math.floor((widget.dimen.h - s.h) / 2), out)
    end
end

--- The regions of a finished card. A row goes down to the next one, and the last one into
--- the edge of the card, which takes the tap too (Bookshelf keeps 8 px and a border around
--- the drawing). Without 48 px it is none. What a row has beyond that, up to its
--- spacing, goes to the title or the last row below it, if they are short.
function Touch.regions(widget)
    local all, out, least = {}, {}, Touch.least()
    find(widget, 0, 0, all)
    local size, edge = widget:getSize(), math.floor(least / 6)
    table.sort(all, function(a, b) if a.y0 ~= b.y0 then return a.y0 < b.y0 end return a.x < b.x end)
    for _, b in ipairs(all) do
        for _, o in ipairs(all) do
            if o ~= b and o.y0 >= b.y1 and o.x < b.x + b.w and b.x < o.x + o.w
                and not (b.below and b.below.y0 <= o.y0) then b.below = o end
        end
        b.bottom = b.below and b.below.y0 or math.min(size.h + edge, math.max(b.y1, b.y0 + least))
    end
    for _, b in ipairs(all) do
        local top, o = b.y0 - (b.up or 0), b.below
        local short = o and o.id and least - (o.bottom - o.y0) or 0
        if o and o.kind == "title" then short = o.id and least - (o.y1 - o.y0) or 0 end
        if short > 0 then
            local spare = math.min(b.bottom - b.y1, b.bottom - top - least)
            -- (a row too short to be tapped leaves its spacing to the title)
            if o.kind == "title" and b.bottom - top < least then spare = b.bottom - b.y1 end
            o.up = math.max(0, math.min(spare, short))
            b.bottom = b.bottom - o.up
        end
        if b.id and (b.kind ~= "row" or b.bottom - top >= least) then
            local x0 = b.x <= 0 and -edge or b.x
            local x1 = b.x + b.w >= size.w and size.w + edge or b.x + b.w
            out[#out + 1] = { id = b.id, x = x0, y = top, w = x1 - x0, h = b.bottom - top }
        end
    end
    return out
end

--- Hands Bookshelf the regions of the drawing it is about to receive.
function Touch.declare(ctx, widget)
    if ctx.preview or type(ctx.set_tap_regions) ~= "function" then return widget end
    local ok, regions = pcall(Touch.regions, widget)
    ctx.set_tap_regions(ok and regions or {})
    return widget
end

-- ---------------------------------------------------------------- tap
local function news(plugin, id)
    local shown = require("repouso_panels").newsShown(plugin)
    for _, it in ipairs(shown and shown.items or {}) do if Touch.news(it) == id then return it end end
end

--- Opens what was tapped in card `key`; false: it is the card's usual tap.
function Touch.open(plugin, key, ctx)
    local id = ctx.tapped_region
    if type(id) ~= "string" then return false end
    local P, D = require("repouso_panels"), require("repouso_cards_data")
    if id == "weather" then plugin:showWeatherPopup(); return true end
    if id == "week" or id == "tasks" then plugin:showStandby("Bookshelf", id); return true end
    local kind = id:sub(1, 2)
    -- "marcar como feita" chosen: its window, never a task marked by the tap itself
    if kind == "t:" and key == "tasks" and require("repouso_cards").opt(ctx, "tap") == "done" then return false end
    D.reset() -- what is stored now, not a minute ago
    local ok, it = pcall(kind == "e:" and D.findEvent or kind == "t:" and D.findTask or kind == "n:" and news
        or function() end, plugin, id)
    if not (ok and it) then return false end
    if kind == "n:" then P.showNewsItem(plugin, it)
    else P.showEvent(plugin, kind == "t:" and { is_task = true, task = it } or it) end
    return true
end

return Touch
