--[==[--
7.3: Repouso's measures in one place (plan 7.3, section 2.3).

The numbers are for 600×800 at 167 dpi; `Style.px` converts to the device
screen. Text follows the screen's short side and the scale chosen in the menu
(small 0.9 · medium 1 · large 1.12), on all screens, windows included.

    local Style = require("repouso_style")
    Style.fsize(0.026)          -- text size (KOReader pt)
    Style.px(Style.TOUCH_MIN)   -- 54 px on the device screen
]==]

local Device = require("device")
local Screen = Device.screen

local Style = {
    TOUCH_MIN = 54,   -- 7.3: minimum touch target (tappable area)
    TAB_H = 64,       -- 7.3: tab bar height
    MIN_FONT = 12,    -- 7.27: the smallest text (600×800 px), also in small text
    RULE = 3,         -- 7.3: current tab marker and notice rule
    DIVIDER = 1,      -- 7.3: divider
    GRAY_LINE = 0x88, -- 7.3: gray of lines (16-tone grid)
    SIZES = { hero = 42, title = 22, lead = 18, body = 16, detail = 14, label = 13 },
    -- 7.3: the same as Dashboard.FONT_SCALES (repouso_context.lua)
    SCALES = { small = 0.9, medium = 1, large = 1.12 },
}

local current     -- stored scale (number) or nil
Style.source = nil -- 7.3: function that reads the scale from settings (set by the plugin)

local function valid(v)
    if type(v) == "string" then v = Style.SCALES[v] end
    v = tonumber(v)
    if v and v >= 0.8 and v <= 1.3 then return v end
    return nil
end

--- 7.3: stores the text scale ("small"/"medium"/"large" or the number).
--- Without a value (nil), reads from settings again next time.
--- 7.8: the screens' text scale (fraction of the width, minimum in px):
--- ~14, 18, 24, 48 and 100 px on a 600 px Kindle.
Style.TYPE = {
    label = { 0.024, 9 }, body = { 0.030, 10 }, body_lock = { 0.036, 12 }, title = { 0.040, 13 },
    big = { 0.080, 22 }, clock = { 0.17, 34 },
}

function Style.setScale(v)
    current = valid(v)
    return current
end

--- 7.3: text scale; reads settings once if nobody stored it yet (the
--- tasks window opened by gesture, with the panel never opened).
function Style.scale()
    if current then return current end
    if type(Style.source) == "function" then
        local ok, v = pcall(Style.source)
        current = ok and valid(v) or nil
    end
    return current or 1
end

local function shortSide()
    return math.min(Screen:getWidth(), Screen:getHeight())
end

--- 7.3: 600×800 px at 167 dpi → device screen px.
function Style.px(n)
    n = tonumber(n) or 0
    if Screen.scaleBySize then
        local ok, v = pcall(Screen.scaleBySize, Screen, n)
        if ok and tonumber(v) then return math.floor(v + 0.5) end
    end
    return math.floor(n * shortSide() / 600 + 0.5)
end

local function scaled(ratio, scale)
    local base = shortSide() * 100 / Screen:scaleBySize(100) -- 7.24: by 100: scaleBySize rounds up
    return math.floor(base * ratio * (tonumber(scale) or Style.scale()) + 0.5)
end

--- 7.27: MIN_FONT on this screen, in KOReader pt.
function Style.minFont() return scaled(Style.MIN_FONT / 600, 1) end

--- 7.3: text size proportional to the screen's short side, at the chosen
--- scale. `scale` forces another scale (only for those that have their own).
--- 7.27: never less than minFont(), even with a smaller `min`.
function Style.fsize(ratio, min, scale)
    return math.max(Style.minFont(), min or 8, scaled(ratio, scale))
end

--- 7.27: a space that follows the text (not text: without its minimum).
function Style.gap(ratio, min, scale)
    return math.max(min or 1, scaled(ratio, scale))
end

--- 7.3: tappable area of at least TOUCH_MIN (screen px).
function Style.touchMin()
    return Style.px(Style.TOUCH_MIN)
end

--- 7.3: touch slack. Without an exact hit, rectangle `r` grows to
--- TOUCH_MIN (centered, vertically and horizontally). Returns the distance²
--- from the tap to the center if the point falls in the enlarged area, or nil.
function Style.nearDistance(r, pos, m)
    if not (r and pos and r.x and r.y and r.w and r.h) then return nil end
    m = m or Style.touchMin()
    local cx, cy = r.x + r.w / 2, r.y + r.h / 2
    local hw, hh = math.max(r.w, m) / 2, math.max(r.h, m) / 2
    if pos.x >= cx - hw and pos.x < cx + hw and pos.y >= cy - hh and pos.y < cy + hh then
        return (pos.x - cx) ^ 2 + (pos.y - cy) ^ 2
    end
    return nil
end

--- 7.3: is the point inside the rectangle (exact tap)?
function Style.inside(r, pos)
    return r and pos and r.x and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h
end

return Style
