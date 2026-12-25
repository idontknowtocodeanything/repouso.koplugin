--[[--
7.6.7: your highlights in the Sheet (and EinkDashboard) design, with
band titles on:
* Highlight of the day layout: at the top the spaced day, the date and time (or
  "bloqueado às") and the weather on a line; then, between rules, the label
  "GRIFO DO DIA", the large excerpt left-aligned and, below, the book in bold
  and the author in grey;
* highlight block on the panel and Full screen: the excerpt in black and book
  · author below, on the left (before, grey, with the source pushed right);
* highlight band in the Sheet, when there is space left.
No disk and no network: uses ctx.quote, which comes ready.
Loaded by repouso_view.lua: require("repouso_view_highlight")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox

local function rule(width)
    return LineWidget:new{ dimen = Geom:new{ w = width, h = math.max(1, Size.line.medium or 2) }, background = C.TEXT }
end
local function line(s, f, color, width)
    return TextWidget:new{ text = s, face = f, fgcolor = color, max_width = width }
end
local function label(s, width) return DashboardView.capsLabel(T(s), width) end

--- Book and author, each on its own line ({ title, author }), short.
function DashboardView.highlightSource(q)
    if type(q) ~= "table" then return nil, nil end
    local src = DashboardView.quoteSource(q) -- "— Título, Autor" (already shortened)
    src = src:gsub("^— ", "")
    local title = tostring(q.title or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local author = tostring(q.author or ""):match("^%s*([^\n;&]+)") or ""
    author = author:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if title ~= "" then title = src:sub(1, #src - (author ~= "" and #author + 2 or 0)) end
    if title == "" then title = nil end
    if author == "" then author = nil end
    return title, author
end

--- 7.28: on the sleep screen, a highlight from the book the same screen already names (`book`) goes without
--- title and author below. Returns the context to build the highlight.
function DashboardView.quoteOnce(ctx, book)
    local q = ctx.quote
    if ctx.mode ~= "screensaver" or type(q) ~= "table" or type(book) ~= "table" then return ctx end
    local same
    if q.file and book.file then same = q.file == book.file else same = (q.title or "") ~= "" and q.title == book.title end
    return same and setmetatable({ quote_show_book = false }, { __index = ctx }) or ctx
end

-- book in bold and author in grey on one line (for the band, which is short)
local function sourceLine(q, width, bf, rf)
    local title, author = DashboardView.highlightSource(q)
    if not (title or author) then return nil end
    local tw = title and line(title, bf, C.TEXT, author and math.floor(width * 0.6) or width)
    local hg = P.HorizontalGroup:new{ align = "center", tw }
    if author then
        local rest = width - (tw and tw:getSize().w or 0)
        hg[#hg + 1] = line((tw and " · " or "") .. author, rf, C.MUTED, math.max(10, rest))
    end
    return hg
end

-- book in bold and author in grey, on the left
local function sourceBlock(q, width, bf, rf)
    local title, author = DashboardView.highlightSource(q)
    if not (title or author) then return nil end
    local g = VerticalGroup:new{ align = "left" }
    if title then g[#g + 1] = line(title, bf, C.TEXT, width) end
    if author then g[#g + 1] = line(author, rf, C.MUTED, width) end
    return g
end

--- The highlight band (panel, Full, Sheet): label, excerpt and source.
--- nil if it does not fit in `max_h` (the whole highlight or nothing, if `whole`).
function DashboardView.highlightBand(ctx, width, max_h, max_lines, lab, whole)
    local q = ctx.quote
    local text = q and q.text and DashboardView.quoteText(q.text)
    if not text then return nil end
    local qf = face(C.FACE_REGULAR, fsize(0.025, 9))
    local bf, rf = face(C.FACE_BOLD, fsize(0.022, 8)), face(C.FACE_REGULAR, fsize(0.022, 8))
    local g = VerticalGroup:new{ align = "left", label(lab or "GRIFO DO DIA", width) }
    local src = ctx.quote_show_book ~= false and sourceLine(q, width, bf, rf) or nil
    local lh = math.floor(qf.size * 1.3 + 0.5)
    local fixed = DashboardView.heightOf(g) + (src and (src:getSize().h + Size.span.vertical_default) or 0)
    local lines = math.min(max_lines or ctx.quote_lines or 4, math.floor((max_h - fixed) / lh))
    if lines < 2 then g:free(); if src then src:free() end return nil end
    local box = TextBoxWidget:new{ text = text, face = qf, width = width, fgcolor = C.TEXT, alignment = "left",
        height = lh * lines, height_overflow_show_ellipsis = true }
    local ok, n = pcall(function() return box:getAllLineCount() end)
    if whole and (not ok or type(n) ~= "number" or n > lines) then
        box:free()
        g:free()
        if src then src:free() end
        return nil
    end
    if ok and type(n) == "number" and n > 0 and n < lines then
        box:free()
        box = TextBoxWidget:new{
            text = text,
            face = qf,
            width = width,
            fgcolor = C.TEXT,
            alignment = "left",
            height = lh * n,
        }
    end
    g[#g + 1] = box
    if src then
        g[#g + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
        g[#g + 1] = src
    end
    if ctx.mode == "standby" then return hitbox(g, { quote = true }) end
    return g
end

--- Highlight of the day layout in bands.
function DashboardView._buildHighlightTemplate(ctx, width, height)
    local q = ctx.quote
    local text = q and q.text and DashboardView.quoteText(q.text)
    if not text then return nil end
    local now = ctx.now
    local pad = Size.span.vertical_large * 2
    local g = VerticalGroup:new{ align = "left" }
    -- top: spaced day | date and time (or "bloqueado às") | weather
    local wd = DashboardView.formatLongDate(now)
    local comma = wd:find(",")
    local day = comma and wd:sub(1, comma - 1) or wd
    local rest = comma and wd:sub(comma + 2) or ""
    g[#g + 1] = DashboardView.trackedText(day, face(C.FACE_REGULAR, fsize(0.028, 10)), C.TEXT, width)
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    local when = rest
    if ctx.mode ~= "screensaver" or is_clock then when = when .. " · " .. os.date("%H:%M", now)
    elseif locked then when = when .. " · " .. locked end
    g[#g + 1] = line(when, face(C.FACE_BOLD, fsize(0.036, 12)), C.TEXT, width)
    if ctx.weather_line and DashboardView.weatherLine then
        local okw, wl = pcall(DashboardView.weatherLine, ctx, width, false)
        if okw and wl then g[#g + 1] = wl end
    end
    g[#g + 1] = VerticalSpan:new{ width = pad }
    g[#g + 1] = rule(width)
    g[#g + 1] = VerticalSpan:new{ width = pad }
    g[#g + 1] = label("GRIFO DO DIA", width)
    g[#g + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
    -- below: book and author, and "amanhã" if any
    local bf, rf = face(C.FACE_BOLD, fsize(0.030, 10)), face(C.FACE_REGULAR, fsize(0.026, 9))
    local src = ctx.quote_show_book ~= false and sourceBlock(q, width, bf, rf) or nil
    local tail = VerticalGroup:new{ align = "left" }
    if src then
        tail[#tail + 1] = rule(width)
        tail[#tail + 1] = VerticalSpan:new{ width = pad }
        tail[#tail + 1] = src
    end
    if ctx.tomorrow_text then
        tail[#tail + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
        tail[#tail + 1] = line(ctx.tomorrow_text, face(C.FACE_REGULAR, fsize(0.024, 9)), C.MUTED, width)
    end
    local avail = height - DashboardView.heightOf(g) - tail:getSize().h - pad * 2
    if avail < 40 then g:free(); tail:free(); return nil end
    -- the excerpt: the largest font in which it fits whole, left-aligned
    local box
    for _, r in ipairs(DashboardView.QUOTE_SIZES or { 0.046, 0.040, 0.035, 0.031, 0.028 }) do
        local b = TextBoxWidget:new{
            text = text,
            face = face(C.FACE_REGULAR, fsize(r, 10)),
            width = width,
            alignment = "left",
            fgcolor = C.TEXT,
        }
        if b:getSize().h <= avail then
            box = b
            break
        end
        b:free()
    end
    if not box then
        local qf = face(C.FACE_REGULAR, fsize(0.028, 10))
        local lh = math.floor(qf.size * 1.3 + 0.5)
        box = TextBoxWidget:new{ text = text, face = qf, width = width, alignment = "left", fgcolor = C.TEXT,
            height = lh * math.max(1, math.floor(avail / lh)), height_overflow_show_ellipsis = true }
    end
    -- the excerpt in the middle of the leftover, near the label (above), like a page
    g[#g + 1] = LeftContainer:new{ dimen = Geom:new{ w = width, h = avail }, box }
    g[#g + 1] = VerticalSpan:new{ width = pad }
    g[#g + 1] = tail
    return LeftContainer:new{
        dimen = Geom:new{ w = width, h = height },
        VerticalGroup:new{ align = "left", VerticalSpan:new{ width = 0 }, g },
    }
end
end
