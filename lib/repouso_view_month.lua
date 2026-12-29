--[[--
7.6.5: Month layout, the EinkDashboard calendar in the Sheet drawing: the month
name in bold and the year in grey, today's date, the month grid (today
filled, days with appointments with a dot, neighbouring months' days in
grey), and below, in bands, the next appointments and the countdown.
The week starts on Sunday or Monday; the week
numbers are optional. No disk and no network: uses what is already in the context.
Also the Sheet's countdown band (DashboardView.countdownBand).
Loaded by repouso_view.lua: require("repouso_view_month")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local Widget = P.Widget
local face = P.face
local fsize = P.fsize
local Style = require("repouso_style")
local hitbox = P.hitbox
local startOfDay = P.startOfDay

local function names(kind)
    local ok, I18n = pcall(require, "repouso_i18n")
    return ok and I18n.names(kind) or {}
end

local function text(s, f, color, width)
    return TextWidget:new{ text = s, face = f, fgcolor = color, max_width = width }
end

local function rule(width)
    return LineWidget:new{ dimen = Geom:new{ w = width, h = math.max(1, Size.line.medium or 2) }, background = C.TEXT }
end

local function label(s, width)
    return DashboardView.capsLabel(T(s), width)
end

--- ISO week (1..53) of day y-m-d.
local function isoWeek(y, m, d)
    local t = os.time{ year = y, month = m, day = d, hour = 12 }
    local wd = (tonumber(os.date("%w", t)) + 6) % 7 -- mon = 0
    local thu = t + (3 - wd) * 86400
    local ty = tonumber(os.date("%Y", thu))
    local jan1 = os.time{ year = ty, month = 1, day = 1, hour = 12 }
    return math.floor(math.floor((thu - jan1) / 86400 + 0.5) / 7) + 1 -- 7.32: rounded, a day can have 23 h
end
DashboardView.isoWeek = isoWeek

--- The weeks of the month: { { {y,m,d,inside}, ... 7 }, ... } (5 or 6 rows).
local function monthWeeks(year, month, monday)
    local first = os.time{ year = year, month = month, day = 1, hour = 12 }
    local wd = tonumber(os.date("%w", first)) -- sun = 0
    local lead = monday and (wd + 6) % 7 or wd
    local start = first - lead * 86400
    local weeks = {}
    for w = 0, 5 do
        local row = {}
        for k = 0, 6 do
            local t = os.date("*t", start + (w * 7 + k) * 86400)
            row[#row + 1] = { y = t.year, m = t.month, d = t.day, inside = t.month == month }
        end
        if w >= 4 and not row[1].inside then break end
        weeks[#weeks + 1] = row
    end
    return weeks
end
DashboardView.monthWeeks = monthWeeks

local function dayKey(y, m, d) return y * 10000 + m * 100 + d end

--- The days with appointments (events and holidays of the context).
local function busyDays(events, since)
    local out = {}
    for _, e in ipairs(events or {}) do
        if e.start then
            local a = math.max(startOfDay(e.start), since or 0) -- 7.32: one begun months ago still counts
            local b = startOfDay(math.max(e.start, (e.finish or e.start) - 1))
            local t = a
            for _ = 1, 62 do
                local x = os.date("*t", t)
                out[dayKey(x.year, x.month, x.day)] = true
                if t >= b then break end
                t = startOfDay(t + 36 * 3600)
            end
        end
    end
    return out
end
DashboardView.busyDays = busyDays

-- the grid, drawn directly (a single piece, without dozens of widgets)
local Grid = Widget:extend{}
function Grid:getSize() return self.dimen end
function Grid:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local cw, rh, hh, lw = self.cell_w, self.row_h, self.head_h, self.week_w
    local function center(s, f, color, cx, cy, w, h)
        local tw = TextWidget:new{ text = s, face = f, fgcolor = color }
        local sz = tw:getSize()
        tw:paintTo(bb, cx + math.floor((w - sz.w) / 2), cy + math.floor((h - sz.h) / 2))
        tw:free()
    end
    for k, n in ipairs(self.heads) do center(n, self.head_face, C.MUTED, x + lw + (k - 1) * cw, y, cw, hh) end
    bb:paintRect(x, y + hh - 1, self.dimen.w, 1, C.MUTED)
    for r, row in ipairs(self.weeks) do
        local ry = y + hh + (r - 1) * rh
        if lw > 0 then
            local c = row[1]
            local ref = self.monday and c or row[2]
            center(tostring(isoWeek(ref.y, ref.m, ref.d)), self.week_face, C.MUTED, x, ry, lw, rh)
        end
        for k, c in ipairs(row) do
            local cx = x + lw + (k - 1) * cw
            local key = dayKey(c.y, c.m, c.d)
            local today = key == self.today
            local box = math.floor(math.min(cw, rh) * 0.82)
            local bx, by = cx + math.floor((cw - box) / 2), ry + math.floor((rh - box) / 2)
            if today then bb:paintRect(bx, by, box, box, C.TEXT) end
            local color = today and C.BG or (c.inside and C.TEXT or C.SUBTLE)
            center(tostring(c.d), (today or c.inside) and self.day_bold or self.day_face, color, cx, ry, cw, rh)
            if self.busy[key] and c.inside then
                local dot = math.max(3, math.floor(box * 0.09))
                bb:paintRect(
                    cx + math.floor((cw - dot) / 2),
                    by + box - dot - math.floor(box * 0.06),
                    dot,
                    dot,
                    today and C.BG or C.TEXT
                )
            end
        end
    end
end

--- Countdown band: "Viagem" in bold | "faltam 8 dias" in grey.
function DashboardView.countdownBand(ctx, width, max_rows)
    local list = ctx.countdowns
    if type(list) ~= "table" or #list == 0 then return nil end
    local g = VerticalGroup:new{ align = "left", label("CONTAGEM REGRESSIVA", width) }
    local tf, df = face(C.FACE_BOLD, fsize(0.030, 10)), face(C.FACE_REGULAR, fsize(0.028, 10))
    local Countdown = require("repouso_countdown")
    for i, it in ipairs(list) do
        if i > (max_rows or 3) then break end
        local right = text(Countdown.phrase(it.days, T), df, C.MUTED, math.floor(width * 0.45))
        local rw = right:getSize().w
        local left = text(it.title, tf, C.TEXT, width - rw - Size.span.horizontal_default)
        local h = math.max(left:getSize().h, right:getSize().h)
        g[#g + 1] = OverlapGroup:new{ dimen = Geom:new{ w = width, h = h },
            LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
            RightContainer:new{ dimen = Geom:new{ w = width, h = h }, right } }
    end
    return g
end

-- next appointments: "ter 23  09:00  Reunião"
local function upcoming(ctx, width, max_h)
    local g = VerticalGroup:new{ align = "left", label("PRÓXIMOS", width) }
    local ef, tf = face(C.FACE_REGULAR, fsize(0.028, 10)), face(C.FACE_REGULAR, fsize(0.024, 9))
    -- 7.8: the date column measures without the trailing space (which TextWidget cuts)
    -- and the gap between it and the title is a real space
    local lw = 0
    for _, n in ipairs(names("WEEKDAYS_SHORT")) do
        local probe = TextWidget:new{ text = n .. " 00  00:00", face = tf }
        lw = math.max(lw, probe:getSize().w)
        probe:free()
    end
    local gap = P.Size.span.horizontal_default * 2
    local used, shown, any = DashboardView.heightOf(g), 0, false
    local wd = names("WEEKDAYS_SHORT")
    for _, e in ipairs(ctx.events or {}) do
        if e.start and (e.finish or e.start) >= ctx.now - 60 then
            any = true
            local t = math.max(e.start, startOfDay(ctx.now))
            local d = os.date("*t", t)
            local when =
                string.format("%s %d  %s", wd[d.wday] or "", d.day, e.all_day and "" or os.date("%H:%M", e.start))
            local h = math.floor(ef.size * 1.6)
            if used + h > max_h then break end
            g[#g + 1] = P.HorizontalGroup:new{ align = "center",
                LeftContainer:new{ dimen = Geom:new{ w = lw, h = h }, text(when, tf, C.TEXT, lw) },
                P.HorizontalSpan:new{ width = gap },
                text(e.summary or "", ef, C.TEXT, width - lw - gap) }
            used, shown = used + h, shown + 1
            if shown >= 5 then break end
        end
    end
    if shown == 0 and any then g:free(); return nil end -- there are events, but they did not fit
    if shown == 0 then
        local empty = text(T("Nada na agenda."), ef, C.MUTED, width)
        if used + empty:getSize().h > max_h then g:free(); return nil end
        g[#g + 1] = empty
    end
    return hitbox(g, { week = true })
end

function DashboardView._buildMonthTemplate(ctx, width, height)
    local now = ctx.now
    local m = ctx.month or {}
    local t = os.date("*t", now)
    local pad = Size.span.vertical_large * 2
    local sep = 2 * pad + math.max(1, Size.line.medium or 2)
    local g = VerticalGroup:new{ align = "left" }
    -- top: "Dezembro" | "2026"; the date and time below
    local mo = names("MONTHS")[t.month] or ""
    mo = mo:sub(1, 1):upper() .. mo:sub(2)
    local title = text(mo, face(C.FACE_BOLD, fsize(0.060, 18)), C.TEXT, math.floor(width * 0.7))
    local year = text(tostring(t.year), face(C.FACE_REGULAR, fsize(0.040, 13)), C.MUTED, math.floor(width * 0.3))
    local th = math.max(title:getSize().h, year:getSize().h)
    g[#g + 1] = OverlapGroup:new{ dimen = Geom:new{ w = width, h = th },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = th }, title },
        RightContainer:new{ dimen = Geom:new{ w = width, h = th }, year } }
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    local sub = DashboardView.formatLongDate(now)
    if ctx.mode ~= "screensaver" or is_clock then sub = sub .. " · " .. os.date("%H:%M", now)
    elseif locked then sub = sub .. " · " .. locked end
    local cur = type(ctx.weather) == "table" and ctx.weather.current
    if cur and cur.temp then -- the weather on one line, next to the date
        local okd, desc = pcall(function() return require("repouso_weather").describe(cur.code) end)
        sub = sub
            .. " · "
            .. string.format("%d°", math.floor(cur.temp + 0.5))
            .. (okd and desc and desc ~= "" and (" " .. desc) or "")
    end
    g[#g + 1] = hitbox(text(sub, face(C.FACE_REGULAR, fsize(0.028, 10)), C.MUTED, width), { month = true })
    g[#g + 1] = VerticalSpan:new{ width = pad }
    g[#g + 1] = rule(width)
    g[#g + 1] = VerticalSpan:new{ width = pad }
    -- the grid
    local monday = m.week_start == "mon"
    local weeks = monthWeeks(t.year, t.month, monday)
    local heads = {}
    local short = names("WEEKDAYS_SHORT")
    for k = 0, 6 do heads[#heads + 1] = short[(monday and (k + 1) % 7 or k) + 1] or "" end
    local week_w = m.week_numbers and math.floor(width * 0.08) or 0
    local cell_w = math.floor((width - week_w) / 7)
    local head_h = math.floor(fsize(0.022, 8) * 2)
    local bottom_min = math.floor(height * 0.24) -- what is left for the appointments
    local rh = math.floor((height - DashboardView.heightOf(g) - head_h - sep - bottom_min) / #weeks)
    rh = math.max(math.floor(fsize(0.03, 10) * 1.6), math.min(rh, math.floor(cell_w * 1.05)))
    local grid = Grid:new{ dimen = Geom:new{ w = week_w + cell_w * 7, h = head_h + rh * #weeks },
        weeks = weeks, heads = heads, monday = monday, cell_w = cell_w, row_h = rh, head_h = head_h, week_w = week_w,
        today = dayKey(t.year, t.month, t.day), busy = busyDays(ctx.events, startOfDay(ctx.now - 40 * 86400)),
        head_face = face(C.FACE_REGULAR, fsize(0.022, 8)), week_face = face(C.FACE_REGULAR, fsize(0.020, 8)),
        day_face = face(C.FACE_REGULAR, math.max(Style.minFont(), math.floor(rh * 0.38))),
        day_bold = face(C.FACE_BOLD, math.max(Style.minFont(), math.floor(rh * 0.38))) }
    g[#g + 1] = hitbox(CenterContainer:new{ dimen = Geom:new{ w = width, h = grid.dimen.h }, grid }, { month = true })
    -- below: countdown and next ones, each between rules, whatever fits
    local function add(w)
        if not w then return end
        g[#g + 1] = VerticalSpan:new{ width = pad }
        g[#g + 1] = rule(width)
        g[#g + 1] = VerticalSpan:new{ width = pad }
        g[#g + 1] = w
    end
    local cd = DashboardView.countdownBand(ctx, width, (ctx.events and #ctx.events > 0) and 1 or 2)
    if cd and DashboardView.heightOf(g) + sep + cd:getSize().h > height then cd:free(); cd = nil end
    add(cd)
    if ctx.show_agenda ~= false then
        local room = height - DashboardView.heightOf(g) - sep
        if room > fsize(0.03, 10) * 3 then add(upcoming(ctx, width, room)) end
    end
    return LeftContainer:new{
        dimen = Geom:new{ w = width, h = height },
        VerticalGroup:new{
            align = "left",
            g,
            VerticalSpan:new{ width = math.max(0, height - DashboardView.heightOf(g)) },
        },
    }
end
end
