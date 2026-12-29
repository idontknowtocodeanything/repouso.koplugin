--[[--
Visual construction of the Dashboard.

Aesthetics aligned with SimpleUI: white background, KOReader's Noto Sans
typography, section labels in small caps, thin separators, cards with
rounded corners and lots of white space. All in shades of gray designed
for e-ink (Kindle Basic 3: 600×800, 167 ppi).

DashboardView.build(ctx) returns a full-screen widget, without touch
events, so it can be used both inside the ScreenSaverWidget and inside
the interactive panel (DashboardScreen). The touchable areas (books,
agenda) are in `widget.repouso_hits`: each one stores, when painted,
the rectangle it occupies on screen.
]]

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Widget = require("ui/widget/widget")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local RawTextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local Screen = Device.screen
-- translations (English and Spanish); without the file, the text stays in Portuguese
local T, I18n
do
    local ok, mod = pcall(require, "repouso_i18n")
    I18n = ok and type(mod) == "table" and mod or nil
    T = I18n and I18n.T or function(s) return s end
end

local DashboardView = {}

local WEEKDAYS = { "domingo", "segunda-feira", "terça-feira", "quarta-feira",
                   "quinta-feira", "sexta-feira", "sábado" }
local WEEKDAYS_SHORT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
local MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
                 "agosto", "setembro", "outubro", "novembro", "dezembro" }
local MONTHS_SHORT = { "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago",
                       "set", "out", "nov", "dez" }

-- Hierarchy in three levels of gray (8-bit values; 0x00 = black):
--   COLOR_TEXT   emphasis: clock, temperature, times, events, titles
--   COLOR_MUTED  support: date, section labels, days, author, weather details
--   COLOR_SUBTLE discreet: top bar, update, rain, reason, notices
-- On the Kindle Basic 3 e-ink, light grays in small text are hard to read:
-- the support levels are quite dark (0x22 and 0x30); the top bar uses the
-- middle level, almost black, in slightly larger text.
local function gray(v, fallback)
    local ok, c = pcall(function() return Blitbuffer.Color8(v) end)
    return ok and c or fallback
end
local COLOR_TEXT, COLOR_MUTED, COLOR_SUBTLE, COLOR_LINE, COLOR_CARD, COLOR_PLACEHOLDER, COLOR_BG

-- KOReader's TextBoxWidget draws in its own buffer painted white (default
-- bgcolor). In the dark theme this becomes a white block behind the text:
-- every multi-line text gets the theme background.
-- 5.6: never `cor == nil`: KOReader's color is cdata, and its comparison
-- (__eq) reads the other side as a color; against nil it breaks the whole screen
-- ("blitbuffer.lua:601: attempt to index local 'color'").
local TextBoxWidget = { new = function(_, args)
    if not args.bgcolor then args.bgcolor = COLOR_BG end
    return RawTextBoxWidget:new(args)
end }

-- Palettes. The dark one is the light one mirrored (same contrasts on black).
-- In the "follow night mode" theme we use the light one: KOReader inverts the
-- whole screen and the covers (ImageWidget) are un-inverted by it.
local dark_render = false -- is the plugin drawing the dark theme?
-- 5.4: the same colors in a table, so the parts in other files
-- (repouso_view_*.lua) read the current palette, not the one at load time
local C = {}
DashboardView.C = C
DashboardView.icons_enabled = true
local function applyPalette(dark)
    dark_render = dark and true or false
    if dark then
        COLOR_BG = Blitbuffer.COLOR_BLACK
        COLOR_TEXT = Blitbuffer.COLOR_WHITE
        COLOR_MUTED = gray(0xE6, Blitbuffer.COLOR_LIGHT_GRAY)
        COLOR_SUBTLE = gray(0xD6, Blitbuffer.COLOR_LIGHT_GRAY)
        COLOR_LINE = gray(0x77, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_CARD = Blitbuffer.COLOR_BLACK
        COLOR_PLACEHOLDER = gray(0x33, Blitbuffer.COLOR_DARK_GRAY)
        C.SECONDARY = gray(0xAA, Blitbuffer.COLOR_LIGHT_GRAY)
    else
        COLOR_BG = Blitbuffer.COLOR_WHITE
        COLOR_TEXT = Blitbuffer.COLOR_BLACK
        COLOR_MUTED = Blitbuffer.COLOR_BLACK -- SimpleUI: secondary text also in black
        COLOR_SUBTLE = gray(0x30, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_LINE = gray(0x99, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_CARD = Blitbuffer.COLOR_WHITE
        COLOR_PLACEHOLDER = Blitbuffer.COLOR_LIGHT_GRAY
        -- 7.8: the gray of secondary text that is visible on e-ink (0x30 comes out black)
        C.SECONDARY = gray(0x66, Blitbuffer.COLOR_DARK_GRAY)
    end
    C.BG, C.TEXT, C.MUTED, C.SUBTLE = COLOR_BG, COLOR_TEXT, COLOR_MUTED, COLOR_SUBTLE
    C.LINE, C.CARD, C.PLACEHOLDER, C.dark = COLOR_LINE, COLOR_CARD, COLOR_PLACEHOLDER, dark_render
end
applyPalette(false)

--- Theme colors (so the popups follow the same palette).
function DashboardView.palette(dark)
    applyPalette(dark)
    return { bg = COLOR_BG, text = COLOR_TEXT, muted = COLOR_MUTED, subtle = COLOR_SUBTLE,
             line = COLOR_LINE, secondary = C.SECONDARY, card = COLOR_CARD, placeholder = COLOR_PLACEHOLDER, dark = dark }
end

-- Plugin folder (for the icons in icons/)
local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."
DashboardView.PLUGIN_DIR = PLUGIN_DIR

--- Plugin SVG icon (icons/<name>.svg), square with side `size`.
function DashboardView.icon(name, size)
    if not DashboardView.icons_enabled then return nil end
    local ok, IconWidget = pcall(require, "ui/widget/iconwidget")
    if not ok then return nil end
    local okw, w = pcall(IconWidget.new, IconWidget, {
        file = PLUGIN_DIR .. "/icons/" .. name .. ".svg",
        width = size, height = size,
        -- no alpha channel: the icon is drawn on a solid background (simpler
        -- and safer path on the dithered sleep screen)
        invert = dark_render or nil, -- dark theme drawn by the plugin
    })
    return okw and w or nil
end

-- KOReader default faces (the same used by SimpleUI and the menus)
-- Fonts: KOReader's interface font, when it has a real bold (regular and
-- bold are from the same family, as in SimpleUI); otherwise NotoSans for
-- both. Resolved on each build (the font can change in the menu).
local FACE_REGULAR = "NotoSans-Regular.ttf"
local FACE_BOLD = "NotoSans-Bold.ttf"
C.FACE_REGULAR, C.FACE_BOLD = FACE_REGULAR, FACE_BOLD
local serif_ok
function DashboardView.hasSerif()
    if serif_ok == nil then
        serif_ok = false
        pcall(function()
            local dir = require("fontlist").fontdir
            for _, n in ipairs({ "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf" }) do
                local f = io.open(dir .. "/" .. n, "rb") or io.open(dir .. "/noto/" .. n, "rb")
                if not f then return end
                f:close()
            end
            serif_ok = true
        end)
    end
    return serif_ok
end
function DashboardView.resolveFonts()
    local reg, bold
    pcall(function()
        reg = Font.fontmap and Font.fontmap.cfont
        bold = reg and Font.bold_font_variant and Font.bold_font_variant[reg]
    end)
    -- 7.6.0: serif font (Noto Serif, which ships with KOReader), as in EinkDashboard
    local fam = DashboardView.font_family
    pcall(function()
        local D = package.loaded["repouso_main"]
        local st = type(D) == "table" and D._store and D._store()
        if not st then return end
        if fam == nil then fam = st:readSetting("font_family") end
        -- 7.6.3: titles in bands (7.16: no menu entry)
        DashboardView.bands = st:readSetting("band_titles") ~= false
        -- 7.6.7: each module of the EinkDashboard design can be turned off
        DashboardView.einkNotes = st:readSetting("eink_notes") ~= false
        DashboardView.einkHighlight = st:readSetting("eink_highlight") ~= false
    end)
    if (fam or "serif") == "serif" and DashboardView.hasSerif() then
        reg, bold = "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf"
    end
    if type(reg) == "string" and type(bold) == "string" then
        FACE_REGULAR, FACE_BOLD = reg, bold
    else
        FACE_REGULAR, FACE_BOLD = "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
    end
    C.FACE_REGULAR, C.FACE_BOLD = FACE_REGULAR, FACE_BOLD
    return FACE_REGULAR, FACE_BOLD
end

local function face(name, size)
    return Font:getFace(name, size)
end

-- Font size (KOReader pt) proportional to the shorter side of the screen.
-- font size chosen in the menu (small 0.9 · medium 1 · large 1.12)
-- 7.3: the math is in repouso_style.lua (the same as the windows)
DashboardView.font_scale = 1
local Style = require("repouso_style")
local function fsize(ratio, min)
    return Style.fsize(ratio, min, DashboardView.font_scale)
end
--- 7.24: a one-line TextWidget; if it exceeds `o.max_width`, the font
--- shrinks until it fits (at least 12), before cutting the end.
local function fitLine(o, name, ratio, min)
    local size = fsize(ratio, min)
    while true do
        o.face = face(name, size)
        local probe = TextWidget:new{ text = o.text, face = o.face, bold = o.bold }
        local over = probe:getSize().w > o.max_width
        probe:free()
        if not over or size <= 12 then return TextWidget:new(o) end
        size = size - 1
    end
end
--- 7.8: the five sizes of the design (label, body, title, number, clock)
function DashboardView.tsize(kind)
    local t = Style.TYPE[kind] or Style.TYPE.body
    return fsize(t[1], t[2])
end

-- Touchable area: passes everything to the child and records where it was painted.
local HitBox = WidgetContainer:extend{ action = nil }
function HitBox:getSize() return self[1]:getSize() end
function HitBox:_mark(x, y)
    local s = self[1]:getSize()
    self.hit = { x = x, y = y, w = s.w, h = s.h }
    if self.up then self.hit.y, self.hit.h = y - self.up, s.h + self.up + (self.down or self.up) end
    if self.to_top then self.hit.y, self.hit.h = 0, y + s.h end -- 7.31: the top line: up to the screen edge
end
function HitBox:paintTo(bb, x, y)
    self:_mark(x, y)
    self[1]:paintTo(bb, x, y)
end
function HitBox:paintAt(x, y) -- used by the preview renderer
    self:_mark(x, y)
    if self[1].paintAt then self[1]:paintAt(x, y) end
end

-- Marks of bands that change on their own (clock, reminder, today's summary):
-- they store where they were drawn and the text, so the panel
-- updates on e-ink only the band that changed when the rest is the same
local Mark = WidgetContainer:extend{ rect = nil, mark_id = nil, mark_text = nil, mark_extra = nil }
function Mark:getSize() return self[1]:getSize() end
function Mark:paintTo(bb, x, y)
    local s = self[1]:getSize()
    self.rect = { x = x, y = y, w = s.w, h = s.h }
    self[1]:paintTo(bb, x, y)
end
function Mark:paintAt(x, y)
    local s = self[1]:getSize()
    self.rect = { x = x, y = y, w = s.w, h = s.h }
    if self[1].paintAt then self[1]:paintAt(x, y) end
end
local current_marks

local function mark(id, widget, text, extra)
    if not current_marks then return widget end
    local m = Mark:new{ mark_id = id, mark_text = text, mark_extra = extra, widget }
    current_marks[id] = m
    return m
end

--- Signature of what is on screen, minus the marked bands (only their names
--- and the clock size go in): agenda texts, books, weather and
--- bar. Same from one minute to the next = only the marked bands changed.
function DashboardView.signature(widget, ctx)
    local parts, seen = {}, {}
    local function walk(w, depth)
        if type(w) ~= "table" or seen[w] or depth > 40 then return end
        seen[w] = true
        if w.mark_id then
            parts[#parts + 1] = "@" .. w.mark_id .. ":" .. tostring(w.mark_extra)
            return
        end
        if type(w.text) == "string" then parts[#parts + 1] = w.text end
        if type(w.file) == "string" then parts[#parts + 1] = w.file end -- icons (day/night)
        for _, c in ipairs(w) do walk(c, depth + 1) end
    end
    walk(widget, 0)
    parts[#parts + 1] = tostring(ctx and ctx.dark)
    parts[#parts + 1] = tostring(ctx and ctx.settings_rev)
    -- 7.10: the page changed (the image has no text)
    parts[#parts + 1] = tostring(ctx and ctx.handnote and ctx.handnote.rev)
    return table.concat(parts, "\1")
end

local current_hits -- list filled during build()
local function hitbox(widget, action)
    if not current_hits then return widget end
    local box = HitBox:new{ action = action, widget }
    table.insert(current_hits, box)
    return box
end

--- 7.31: the smallest tap row of the Today tab.
function DashboardView.rowMin() return Style.px(48) end
--- 7.31: on the Today tab, a tappable label ("AGENDA · HOJE   Semana ›"): with the gap of
--- `above` px above it, the area has at least rowMin(); the shortfall is padding below.
function DashboardView.tapLabel(w, above, action)
    local pad = DashboardView.rowMin() - above - w:getSize().h
    if pad > 0 then w = VerticalGroup:new{ align = "left", w, VerticalSpan:new{ width = pad } } end
    local box = hitbox(w, action)
    if box ~= w then box.up, box.down = above, 0 end
    return box
end

local function startOfDay(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    d.isdst = nil
    return os.time(d)
end

function DashboardView.formatLongDate(t)
    if I18n and I18n.lang ~= "pt" then return I18n.longDate(t) end
    local d = os.date("*t", t)
    return string.format("%s, %d de %s", WEEKDAYS[d.wday], d.day, MONTHS[d.month])
end

--- 7.26: the date on a line `width` px wide, never cut: in full; if it doesn't fit,
--- "qui, 24 de dezembro".
function DashboardView.fitLongDate(t, f, width)
    local long = DashboardView.formatLongDate(t)
    local probe = TextWidget:new{ text = long, face = f }
    local over = probe:getSize().w > width
    probe:free()
    if not over then return long end
    local short = I18n and I18n.lang ~= "pt" and I18n.names("WEEKDAYS_SHORT") or WEEKDAYS_SHORT
    return short[os.date("*t", t).wday] .. long:sub((long:find(",", 1, true)))
end

--- 7.0.6: "quinta-feira" (in the screen language).
function DashboardView.weekdayName(t)
    local wday = os.date("*t", t).wday
    if I18n and I18n.lang ~= "pt" and I18n.names then
        local ok, names = pcall(I18n.names, "WEEKDAYS")
        if ok and type(names) == "table" and names[wday] then return names[wday] end
    end
    return WEEKDAYS[wday]
end

function DashboardView.dayLabel(t, now)
    local today = startOfDay(now)
    local day = startOfDay(t)
    local diff = math.floor((day - today) / 86400 + 0.5)
    if diff <= 0 then return T("Hoje") end
    if diff == 1 then return T("Amanhã") end
    local d = os.date("*t", t)
    if I18n and I18n.lang ~= "pt" then
        local wd, mo = I18n.names("WEEKDAYS_SHORT")[d.wday], I18n.names("MONTHS_SHORT")[d.month]
        if I18n.lang == "en" then return string.format("%s, %s %d", wd, mo, d.day) end
        return string.format("%s, %d %s", wd, d.day, mo)
    end
    return string.format("%s, %d %s", WEEKDAYS_SHORT[d.wday], d.day, MONTHS_SHORT[d.month])
end

-- Labels as in SimpleUI: only the first letter capitalized ("Próximas leituras"),
-- in bold and in the text color. The stored texts stay in uppercase.
local LOWER_ACC = { ["Á"] = "á", ["À"] = "à", ["Â"] = "â", ["Ã"] = "ã", ["É"] = "é", ["Ê"] = "ê", ["Í"] = "í",
    ["Ó"] = "ó", ["Ô"] = "ô", ["Õ"] = "õ", ["Ú"] = "ú", ["Ç"] = "ç", ["Ñ"] = "ñ", ["Ü"] = "ü" }
local UPPER_ACC = {}
for up, low in pairs(LOWER_ACC) do UPPER_ACC[low] = up end
function DashboardView.sentence(s)
    s = tostring(s or "")
    if s:find("%l") then return s end -- already has lowercase: leave as is
    s = s:lower():gsub("\195[\128-\159]", function(c) return LOWER_ACC[c] or c end)
    local first, rest = s:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
    if not first then return s end
    first = UPPER_ACC[first] or first:upper()
    s = first .. rest
    if I18n and I18n.lang == "en" then -- 7.31: "Mon, Dec 14": in English, day and month are capitalized
        for _, n in ipairs(I18n.names("MONTHS_SHORT")) do s = s:gsub("%f[%a]" .. n:lower() .. "( %d)", n .. "%1") end
        for _, n in ipairs(I18n.names("WEEKDAYS_SHORT")) do s = s:gsub("%f[%a]" .. n:lower() .. ", ", n .. ", ") end
    end
    return s
end

--- Spaced uppercase label, like SimpleUI's "caps" style
--- ("LENDO AGORA"): one letter per TextWidget with a gap after each
--- one (TextWidget has no letter spacing). If it doesn't fit, plain text.
function DashboardView.trackedText(text, f, color, max_width)
    local up = DashboardView.upper(text)
    local track = math.max(1, math.floor(f.size * 0.10))
    local chars = {}
    for ch in up:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    if #chars > 0 and #chars <= 40 then
        local group = HorizontalGroup:new{ align = "center" }
        for i, ch in ipairs(chars) do
            group[#group + 1] = TextWidget:new{ text = ch, face = f, fgcolor = color, padding = 0 }
            if i < #chars then group[#group + 1] = HorizontalSpan:new{ width = track } end
        end
        if not max_width or group:getSize().w <= max_width then
            group.text = up -- the whole text, for search and tests
            return group
        end
        group:free()
    end
    return TextWidget:new{ text = up, face = f, fgcolor = color, max_width = max_width }
end

--- 7.6.3: titles in bands (the Folha and EinkDashboard design): a full-width
--- rule and, below, the small spaced label in gray.
--- `DashboardView.bands = false` goes back to the old titles (bold, no rule).
DashboardView.bands = true
DashboardView.einkNotes, DashboardView.einkHighlight = true, true
--- 7.18: `thin` = thin gray rule, between groups of the same list (same height).
function DashboardView.bandWrap(label, width, rule_color, thin)
    local full = math.max(1, Size.line.medium or 2)
    local h = thin and math.min(full, Size.line.thin or 1) or full
    local VG = VerticalGroup:new{ align = "left",
        LineWidget:new{ dimen = Geom:new{ w = width, h = h }, background = thin and C.LINE or rule_color },
        VerticalSpan:new{ width = Size.span.vertical_default + full - h },
        label }
    return VG
end

local function sectionLabel(text, width, right_text, thin)
    local bands = DashboardView.bands ~= false
    local f = bands and face(FACE_REGULAR, DashboardView.tsize("label")) or face(FACE_BOLD, fsize(0.021, 8))
    -- with the rule, the label padding shrinks: total height stays as before
    local hs = bands and fsize(0.020, 8) or f.size -- 7.9.2: the font grew; the height did not
    local h = math.floor(hs * 2.0)
    if bands then
        h = math.max(math.floor(hs * 1.4), h - math.max(1, Size.line.medium or 2) - Size.span.vertical_default)
    end
    local left = DashboardView.trackedText(text, f, bands and (C.SECONDARY or COLOR_MUTED) or COLOR_TEXT, width)
    if not right_text or right_text == "" then
        local w = LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left }
        return bands and DashboardView.bandWrap(w, width, COLOR_TEXT, thin) or w
    end
    if bands then
        local inner = OverlapGroup:new{
            dimen = Geom:new{ w = width, h = h },
            LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
            RightContainer:new{ dimen = Geom:new{ w = width, h = h },
                TextWidget:new{ text = right_text, face = face(FACE_BOLD, fsize(0.024, 8)), fgcolor = COLOR_TEXT,
                    max_width = math.max(10, width - left:getSize().w - Size.span.horizontal_default * 2) } },
        }
        return DashboardView.bandWrap(inner, width, COLOR_TEXT, thin)
    end
    local lw = left:getSize().w
    local gap = Size.span.horizontal_default * 2
    return OverlapGroup:new{
        dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
        RightContainer:new{
            dimen = Geom:new{ w = width, h = h },
            TextWidget:new{
                text = right_text,
                face = face(FACE_BOLD, fsize(0.024, 8)),
                fgcolor = COLOR_TEXT,
                max_width = math.max(10, width - lw - gap),
            },
        },
    }
end

DashboardView.sectionLabel = sectionLabel -- 7.6.3: for the tests

--- 7.9.2: the small spaced label ("AGENDA"), a single one on all screens.
function DashboardView.capsLabel(text, width)
    return DashboardView.trackedText(
        text,
        face(FACE_REGULAR, DashboardView.tsize("label")),
        C.SECONDARY or COLOR_MUTED,
        width
    )
end

--- 7.6.7: the height of a group that will still grow. KOReader stores the
--- size (and children positions) on the first measure; a child added
--- later has no position and painting breaks. Measure and forget the measure.
function DashboardView.heightOf(g)
    local h = g:getSize().h
    if g.resetLayout then g:resetLayout() end
    return h
end

-- Between blocks, only space (SimpleUI: modules separated by padding, no rules)
local function noop() end
local function cachedSection(ctx, name, key, fn)
    local cache = ctx.section_cache
    if not cache or not current_hits then return fn() end
    local id = name .. "\0" .. key
    local e = cache[id]
    if e then
        e.used = true
        -- old positions are not valid: they are recorded again when the block is painted
        -- (a reused block that does not appear leaves no stale touch area)
        for _, hb in ipairs(e.hits) do hb.hit = nil; table.insert(current_hits, hb) end
        for mid, m in pairs(e.marks) do m.rect = nil; current_marks[mid] = m end
        return e.widget
    end
    local h0 = #current_hits
    local before = {}
    for mid in pairs(current_marks) do before[mid] = true end
    local w = fn()
    if type(w) ~= "table" then return w end
    local hits, marks = {}, {}
    for i = h0 + 1, #current_hits do hits[#hits + 1] = current_hits[i] end
    for mid, m in pairs(current_marks) do if not before[mid] then marks[mid] = m end end
    local real_free = w.free
    w.free = noop
    cache[id] = { widget = w, hits = hits, marks = marks, used = true,
        release = function() if real_free then pcall(real_free, w) end end }
    return w
end

--- Before building: nothing is in use.
function DashboardView.beginCache(cache)
    for _, e in pairs(cache or {}) do e.used = false end
end

--- After building (and freeing the previous screen): release what was not used.
--- `all` = release everything (screen closing).
function DashboardView.sweepCache(cache, all)
    for id, e in pairs(cache or {}) do
        if all or not e.used then
            cache[id] = nil
            e.release()
        end
    end
end

---------------------------------------------------------------------------
-- Page assembly
---------------------------------------------------------------------------
--[[--
ctx = {
    mode = "screensaver" | "standby",
    now = os.time(),
    events = { occurrences },
    books = { suggestions },
    current_book, stats, quote,
    getCover = function(file) -> Blitbuffer|nil,
    show_covers, show_battery, show_location, clock_bold, calendar_tags,
    show_agenda, show_books (nil = true), section_order = "agenda" | "books",
    clock_size = "small"|"medium"|"large",
    locked_clock = "lock"|"none"|"clock" (screensaver mode only),
    days_ahead, max_events, calendar_empty_hint,
}
]]
--- Safety net: erases the stored measures of all groups in the
--- tree. KOReader measures a group once and stores each child's
--- position; a child added after the measure had no position and painting
--- closed KOReader ("horizontalgroup.lua:51"). With the measures erased,
--- painting measures again with all children.
function DashboardView.relayout(w, seen, depth)
    seen, depth = seen or {}, depth or 0
    if type(w) ~= "table" or seen[w] or depth > 60 then return w end
    seen[w] = true
    if type(w.resetLayout) == "function" and w._offsets ~= nil then pcall(w.resetLayout, w) end
    for _, child in ipairs(w) do
        if type(child) == "table" then DashboardView.relayout(child, seen, depth + 1) end
    end
    return w
end

function DashboardView.build(ctx)
    applyPalette(ctx.dark)
    pcall(DashboardView.resolveFonts)
    DashboardView.icons_enabled = ctx.show_icons ~= false
    local fs = tonumber(ctx.font_scale)
    DashboardView.font_scale = (fs and fs >= 0.8 and fs <= 1.3) and fs or 1
    Style.setScale(DashboardView.font_scale) -- 7.3: windows opened later follow
    current_hits = {}
    current_marks = {}
    local hits, marks = current_hits, current_marks
    local ok_build, result = pcall(DashboardView._build, ctx)
    current_hits, current_marks = nil, nil
    if not ok_build then error(result, 0) end
    result.repouso_hits = hits
    result.repouso_marks = marks
    result.repouso_clock = marks.clock
    pcall(DashboardView.relayout, result)
    local oks, sig = pcall(DashboardView.signature, result, ctx)
    result.repouso_sig = oks and sig or nil
    return result
end

function DashboardView._build(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, foot_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    -- 7.0.4: in the panel, the Today page of the Cover, Almanac and Calm modes uses
    -- their layout (tabs below, in place of the lock screen footer)
    local panel_tpl = ctx.mode == "standby"
        and (ctx.page or "today") == "today"
        and (
            ctx.template == "cover"
            or ctx.template == "quote"
            or ctx.template == "almanac"
            or ctx.template == "sheet"
            or ctx.template == "month"
            or ctx.template == "handnote"
        )
    if
        panel_tpl
        or (
            ctx.mode == "screensaver"
            and (
                ctx.template == "minimal"
                or ctx.template == "cover"
                or ctx.template == "quote"
                or ctx.template == "reading"
                or ctx.template == "almanac"
                or ctx.template == "sheet"
                or ctx.template == "month"
                or ctx.template == "handnote"
            )
        )
    then
        local content
        local footer
        local okf, f
        if panel_tpl then
            if ctx.pages then okf, f = pcall(DashboardView.pageDots, ctx, width) end
        else
            -- 7.9: with the book open
            okf, f = pcall(DashboardView.lockFooterBook or DashboardView.lockFooter, ctx, width)
        end
        if okf and f then footer = f elseif okf == false then logger.warn("Repouso: rodapé:", f) end
        if panel_tpl and footer then foot_gap = DashboardView.tabGap(footer, foot_gap) end -- 7.3
        local foot_h = footer and (footer:getSize().h + foot_gap) or 0
        -- 6.4: the same top bar in all layouts (Reading and
        -- Almanac build their own, identical, along with the rest)
        local own_bar = ctx.template == "reading" or ctx.template == "almanac"
        local bar_h = 0
        if not own_bar then
            local okb, probe = pcall(DashboardView.lockBar, ctx, width)
            if okb and probe then
                bar_h = probe:getSize().h + Size.span.vertical_large
                if probe.free then probe:free() end
            end
        end
        foot_h = foot_h + bar_h
        local shown = ctx.template
        if ctx.template == "cover" then
            local ok, res = pcall(DashboardView._buildCoverTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo capa:", res) end
        end
        if ctx.template == "quote" then
            -- no highlight yet: falls back to minimal
            -- 7.6.7: with titles in bands, in the Folha design
            local build = DashboardView.bands ~= false
                    and DashboardView.einkHighlight ~= false
                    and DashboardView._buildHighlightTemplate
                or DashboardView._buildQuoteTemplate
            local ok, res = pcall(build, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo grifo:", res) end
        end
        if ctx.template == "reading" and DashboardView._buildReadingTemplate then
            local ok, res = pcall(DashboardView._buildReadingTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo leitura:", res) end
        end
        if ctx.template == "almanac" and DashboardView._buildAlmanacTemplate then
            local ok, res = pcall(DashboardView._buildAlmanacTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo almanaque:", res) end
        end
        if ctx.template == "sheet" and DashboardView._buildSheetTemplate then
            local ok, res = pcall(DashboardView._buildSheetTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo folha:", res) end
        end
        if ctx.template == "month" and DashboardView._buildMonthTemplate then -- 7.6.5
            local ok, res = pcall(DashboardView._buildMonthTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo mês:", res) end
        end
        if ctx.template == "handnote" and DashboardView._buildHandnoteTemplate then -- 7.7
            local ok, res = pcall(DashboardView._buildHandnoteTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo nota à mão:", res) end
        end
        if not content then shown = "minimal" end
        content = content or DashboardView._buildMinimalTemplate(ctx, width, height - foot_h)
        local bar
        if bar_h > 0 then
            local okb, b = pcall(DashboardView.lockBar, ctx, width, shown)
            if okb and b then bar = b else logger.warn("Repouso: barra de cima:", b) end
        end
        if footer or bar then
            local g = VerticalGroup:new{ align = "center" }
            if bar then
                table.insert(g, bar)
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
            end
            table.insert(g, LeftContainer:new{ dimen = Geom:new{ w = width, h = height - foot_h }, content })
            if footer then
                table.insert(g, VerticalSpan:new{ width = foot_h - bar_h - footer:getSize().h })
                table.insert(g, footer)
            end
            content = g
        end
        return DashboardView._screenFrame(content, sw, sh, margin, margin_b, width, height)
    end
    if ctx.mode == "standby" and ctx.page and DashboardView._PAGE_BUILDERS[ctx.page] then
        return DashboardView._screenFrame(
            DashboardView._buildPage(ctx, width, height),
            sw,
            sh,
            margin,
            margin_b,
            width,
            height
        )
    end
    return DashboardView._buildFull(ctx)
end

-- 5.4: weather, sleep screen and panel pages in their own files
-- (this one had 2,600 lines). Colors and fonts come from DashboardView.C.
do
    local P = {
        C = C, CenterContainer = CenterContainer, Device = Device, FrameContainer = FrameContainer,
        Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan, I18n = I18n,
        LeftContainer = LeftContainer, LineWidget = LineWidget, OverlapGroup = OverlapGroup,
        RightContainer = RightContainer, Screen = Screen, Size = Size, T = T, TextBoxWidget = TextBoxWidget,
        TextWidget = TextWidget, VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, Widget = Widget,
        applyPalette = applyPalette, face = face, fsize = fsize, fitLine = fitLine, hitbox = hitbox, logger = logger, mark = mark,
        sectionLabel = sectionLabel, startOfDay = startOfDay, cachedSection = cachedSection,
    }
    -- 6.1: the new parts first (they put into P what the others use)
    for _, name in ipairs({
        "repouso_view_top",
        "repouso_view_agenda",
        "repouso_view_books",
        "repouso_view_quote",
        "repouso_view_weather",
        "repouso_view_lock",
        "repouso_view_pages",
        "repouso_view_tabs", -- 7.34
        "repouso_view_notes",
        "repouso_view_reading",
        "repouso_view_almanac",
        "repouso_view_sheet",
        "repouso_view_month",
        "repouso_view_noterow",
        "repouso_view_highlight",
        "repouso_view_handnote",
        "repouso_view_full",
    }) do
        local ok, err = pcall(function() require(name)(DashboardView, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return DashboardView
