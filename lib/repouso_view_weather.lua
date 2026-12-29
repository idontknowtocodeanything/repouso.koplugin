--[[--
Panel: weather block (now, next days' forecast and hourly chart).
Loaded by repouso_view.lua: require("repouso_view_weather")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local startOfDay = P.startOfDay

local function deg(v)
    if not v then return "--°" end
    return string.format("%d°", math.floor(v + 0.5))
end

local function weatherUpdatedLabel(fetched_at, now)
    if not fetched_at then return "" end
    if startOfDay(fetched_at) == startOfDay(now) then
        return os.date("%H:%M", fetched_at)
    end
    return os.date("%d/%m/%Y %H:%M", fetched_at)
end

local function centeredLine(text, f, color, col_w)
    local t = TextWidget:new{ text = text, face = f, fgcolor = color or C.TEXT, max_width = col_w }
    return CenterContainer:new{ dimen = Geom:new{ w = col_w, h = math.floor(f.size * 1.45) }, t }
end

-- "dom" → "Dom" (labels with first letter capitalized, as in SimpleUI)
local function capFirst(s)
    return (s:gsub("^%l", string.upper))
end

local function forecastColumn(day, label, col_w)
    local Weather = require("repouso_weather")
    local small = face(C.FACE_REGULAR, fsize(0.022, 8))
    local bold = face(C.FACE_BOLD, fsize(0.022, 8))
    local group = VerticalGroup:new{ align = "center", centeredLine(label, bold, C.MUTED, col_w) }
    -- small icon instead of the condition name (which got cut in narrow columns);
    -- without icons, the short text returns
    local isz = math.floor(bold.size * 1.8)
    local icon = DashboardView.icon(Weather.icon(day.code), isz)
    if icon then
        table.insert(
            group,
            CenterContainer:new{ dimen = Geom:new{ w = col_w, h = isz + Size.span.vertical_default }, icon }
        )
    else
        table.insert(group, centeredLine(Weather.describe(day.code, true), small, C.MUTED, col_w))
    end
    -- 6.0.3: high in bold and low lighter, without the slash between
    local mx = TextWidget:new{ text = deg(day.tmax), face = bold, fgcolor = C.TEXT }
    local mn = TextWidget:new{ text = " " .. deg(day.tmin), face = small, fgcolor = C.SUBTLE }
    local th = math.floor(bold.size * 1.45)
    table.insert(group, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = th },
        HorizontalGroup:new{ align = "center", mx, mn } })
    if day.pop then
        -- drop + "65%" instead of "chuva 65%" (was tight in 3 columns)
        local gsz = math.floor(small.size * 0.95)
        local drop = DashboardView.icon("gota", gsz)
        if drop then
            table.insert(group, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = th },
                HorizontalGroup:new{ align = "center", drop,
                    TextWidget:new{ text = string.format(" %d%%", day.pop), face = small, fgcolor = C.SUBTLE } } })
        else
            table.insert(group, centeredLine(string.format(T("chuva %d%%"), day.pop), small, C.SUBTLE, col_w))
        end
    end
    return group
end

local function buildWeatherPanel(ctx, width)
    local small = face(C.FACE_REGULAR, fsize(0.022, 8))
    local group = VerticalGroup:new{ align = "left" }
    local w = ctx.weather

    -- header line: WEATHER · city · time of last update
    local sub = {}
    if ctx.weather_city and ctx.weather_city ~= "" then table.insert(sub, ctx.weather_city) end
    -- 7.32: on the panel, the time only if the one at the top of the screen does not cover this data
    local top = ctx.mode ~= "screensaver" and (ctx.stale_text and 0
        or not (ctx.update_text or ctx.lock_text) and (ctx.fresh_at or 0) > 0 and ctx.fresh_at) or nil
    if w and not (top and (w.fetched_at or 0) + 60 >= top) then
        table.insert(sub, weatherUpdatedLabel(w.fetched_at, ctx.now))
    end
    local bands = DashboardView.bands ~= false -- 7.6.3: gray label like the others
    local label = DashboardView.trackedText(
        T("CLIMA"),
        face(bands and C.FACE_REGULAR or C.FACE_BOLD, bands and DashboardView.tsize("label") or fsize(0.020, 8)),
        bands and (C.SECONDARY or C.MUTED) or C.TEXT
    )
    local hrow = HorizontalGroup:new{ align = "center", label }
    if #sub > 0 then
        local room = math.max(10, width - label:getSize().w)
        local function where(t, max) return TextWidget:new{ text = "  " .. t, face = small, fgcolor = C.SUBTLE, max_width = max } end
        local x = where(table.concat(sub, " · "))
        -- 7.31: did not fit: the time goes (the top of the screen shows it), not the end of the text
        if x:getSize().w > room then x:free(); x = where(sub[1], room) end
        table.insert(hrow, x)
    end
    table.insert(group, hrow)

    if not w then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        -- 7.3 (Q5): no city, on the panel: the button that chooses
        if ctx.weather_hint and ctx.mode ~= "screensaver" then
            table.insert(group, DashboardView.emptyState(ctx, T("Escolha a cidade para ver o clima aqui."),
                { { T("Escolher ›"), "city" } }, width, face(C.FACE_REGULAR, fsize(0.024, 8))))
            return group
        end
        table.insert(group, TextBoxWidget:new{
            text = ctx.weather_hint or T("Sem previsão ainda. Conecte o Wi-Fi e atualize."),
            face = face(C.FACE_REGULAR, fsize(0.024, 8)),
            width = width, fgcolor = C.SUBTLE,
        })
        return group
    end
    local Weather = require("repouso_weather")
    local cur = w.current or {}
    local today = startOfDay(ctx.now)
    local today_fc, days = nil, {}
    for _, d in ipairs(w.daily or {}) do
        local sd = startOfDay(d.date)
        if sd == today then
            today_fc = d
        elseif sd > today and #days < (ctx.forecast_days or 3) then
            table.insert(days, d)
        end
    end

    -- 1st line: icon + current temperature on the left; today's high and low on the right
    local gap = Size.span.horizontal_default * 2
    local size, temp = 0.08
    while true do
        temp = TextWidget:new{ text = not cur.temp and cur.range or deg(cur.temp),
            face = face(C.FACE_BOLD, fsize(size, 12)), fgcolor = C.TEXT }
        -- 7.24: high and low in place of the current one: in the font that fits beside the icon
        if cur.temp or size <= 0.03 or temp:getSize().w + gap + temp:getSize().h * 0.72 <= width then break end
        temp:free()
        size = size - 0.005
    end
    local icon_size = math.floor(temp:getSize().h * 0.72)
    local icon = DashboardView.icon(Weather.icon(cur.code, Weather.isNight(ctx.weather, ctx.now)), icon_size)
    local left = HorizontalGroup:new{ align = "center" }
    if icon then
        table.insert(left, icon)
        table.insert(left, HorizontalSpan:new{ width = gap })
    end
    table.insert(left, temp)
    local minmax_inline = false
    local row_h = left:getSize().h
    local top_row = left
    if today_fc and today_fc.tmax and not cur.range then
        local mm_face = face(C.FACE_REGULAR, fsize(0.023, 8))
        local mm_bold = face(C.FACE_BOLD, fsize(0.023, 8))
        local function mmLine(lbl, v)
            return HorizontalGroup:new{ align = "center",
                TextWidget:new{ text = lbl .. " ", face = mm_face, fgcolor = C.MUTED },
                TextWidget:new{ text = deg(v), face = mm_bold, fgcolor = C.TEXT } }
        end
        local mm = VerticalGroup:new{
            align = "right",
            mmLine(T("máx"), today_fc.tmax),
            mmLine(T("mín"), today_fc.tmin),
        }
        if left:getSize().w + gap + mm:getSize().w <= width then
            minmax_inline = true
            row_h = math.max(row_h, mm:getSize().h)
            top_row = OverlapGroup:new{
                dimen = Geom:new{ w = width, h = row_h },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = row_h }, left },
                RightContainer:new{ dimen = Geom:new{ w = width, h = row_h }, mm },
            }
        end
    end
    table.insert(group, top_row)

    -- 2nd: the condition, in bold, full width (up to 2 lines)
    local desc_face = face(C.FACE_BOLD, fsize(0.025, 8))
    local desc_text = Weather.describe(cur.code)
    if desc_text ~= "" then
        table.insert(group, TextBoxWidget:new{
            text = desc_text, face = desc_face, width = width, fgcolor = C.TEXT, alignment = "left",
        })
    end

    -- details in short lines: rain and humidity; feels-like and wind
    local lines = {}
    if not minmax_inline and not cur.range and today_fc and today_fc.tmax then
        table.insert(lines, { deg(today_fc.tmax) .. " / " .. deg(today_fc.tmin) })
    end
    -- 1st line: rain (expected time in the next 12 h, or the day's chance and volume)
    -- 2nd: feels-like and humidity (wind is in the weather window)
    local l1, l2 = {}, {}
    local rain_at = Weather.rainText and Weather.rainText(w, ctx.now)
    if rain_at then
        table.insert(l1, rain_at)
    elseif today_fc and today_fc.pop then
        table.insert(l1, string.format(T("chuva %d%%"), today_fc.pop))
        if today_fc.rain_mm and today_fc.rain_mm >= 1 then
            table.insert(l1, string.format("%d mm", math.floor(today_fc.rain_mm + 0.5)))
        end
    end
    -- heat/cold warning (or very high UV) takes the place of feels-like and humidity
    local alert = ctx.weather_alert
    if not alert then
        if cur.feels then table.insert(l2, T("sensação ") .. deg(cur.feels)) end
        if cur.humidity then table.insert(l2, string.format(T("umidade %d%%"), math.floor(cur.humidity + 0.5))) end
    end
    table.insert(lines, l1)
    table.insert(lines, l2)
    for _, l in ipairs(lines) do
        if #l > 0 then
            table.insert(group, P.fitLine({ text = table.concat(l, " · "), fgcolor = C.MUTED, max_width = width },
                C.FACE_REGULAR, 0.022, 8))
        end
    end
    if alert then
        table.insert(group, TextWidget:new{
            text = alert, face = face(C.FACE_BOLD, fsize(0.022, 8)), fgcolor = C.TEXT, max_width = width,
        })
    end

    -- chart of the next 12 hours in place of the next days (if there is
    -- an hourly forecast)
    if ctx.weather_graph then
        local okg, graph = pcall(DashboardView.miniHourGraph, ctx, width)
        if okg and graph then
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default * 2 })
            table.insert(group, graph)
            return group
        end
    end
    -- next days' forecast (only the columns that fit comfortably), under a rule
    local probe = TextWidget:new{ text = "99° 99°", face = face(C.FACE_BOLD, fsize(0.022, 8)) }
    local min_col = probe:getSize().w + Size.span.horizontal_default * 2
    probe:free()
    local n = math.min(#days, math.max(0, math.floor(width / min_col)))
    if n > 0 then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.LINE })
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        local col_w = math.floor(width / n)
        local cols = HorizontalGroup:new{ align = "top" }
        for i = 1, n do
            local d = days[i]
            local lbl = capFirst(DashboardView.dayLabel(d.date, ctx.now):match("^[^,]+"))
            table.insert(cols, forecastColumn(d, lbl, col_w))
        end
        table.insert(group, cols)
    end
    return group
end

--- Small chart of the next 12 hours for the weather block: one dot per
--- hour at the temperature's height and, below, rain chance bars.
--- nil without the hourly forecast (then the next days stay).
function DashboardView.miniHourGraph(ctx, width)
    local Weather = require("repouso_weather")
    local okp, pts = pcall(Weather.graphPoints, ctx.weather, ctx.now, 12)
    if not okp or not pts or #pts < 8 then return nil end
    local small = face(C.FACE_REGULAR, fsize(0.020, 8))
    local bold_s = face(C.FACE_BOLD, fsize(0.020, 8))
    local line_h = math.floor(small.size * 1.4)
    local g = VerticalGroup:new{ align = "left" }
    local maxpop = 0
    for _, p in ipairs(pts) do maxpop = math.max(maxpop, p.pop or 0) end
    -- measures the parts before building the group (KOReader stores the group's
    -- measures the first time: a child added later broke the painting)
    local h1 = TextWidget:new{ text = T("próximas 12 h") .. "  ", face = small, fgcolor = C.SUBTLE }
    local head_w = h1:getSize().w
    local head = HorizontalGroup:new{ align = "center", h1 }
    -- 7.32: only when no line above already says when it rains, and how likely
    if maxpop > 0 and not (Weather.rainText and Weather.rainText(ctx.weather, ctx.now)) then
        -- 5.4.3: no cutting in the middle ("chuva até…"): the long form, the short one
        -- ("chuva 63%") or nothing, whichever fits whole
        for _, fmt in ipairs({ T("chuva até %d%%"), T("chuva %d%%") }) do
            local rw = TextWidget:new{ text = string.format(fmt, maxpop), face = small, fgcolor = C.SUBTLE }
            if head_w + rw:getSize().w <= width then
                table.insert(head, rw)
                break
            end
            rw:free()
        end
    end
    table.insert(g, LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, head })
    table.insert(g, VerticalSpan:new{ width = 3 })
    local col_w = math.floor(width / #pts)
    local temp_h = math.max(14, math.floor(width * 0.13))
    local rain_h = math.max(8, math.floor(width * 0.08))
    local dot = math.max(4, math.floor(col_w * 0.42))
    local cols = HorizontalGroup:new{ align = "top" }
    for _, p in ipairs(pts) do
        local y = math.floor((1 - p.t) * (temp_h - dot) + 0.5)
        local bh = math.floor(rain_h * math.max(0, math.min(100, p.pop or 0)) / 100 + 0.5)
        local col = VerticalGroup:new{ align = "center",
            VerticalSpan:new{ width = y },
            DashboardView.pill(dot, dot, C.TEXT),
            VerticalSpan:new{ width = temp_h - dot - y + 2 },
            VerticalSpan:new{ width = rain_h - bh },
        }
        if bh > 0 then
            table.insert(
                col,
                LineWidget:new{ dimen = Geom:new{ w = math.max(2, col_w - 3), h = bh }, background = C.MUTED }
            )
        end
        table.insert(col, LineWidget:new{ dimen = Geom:new{ w = col_w, h = Size.line.thin }, background = C.LINE })
        table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    table.insert(g, cols)
    -- 6.0.3: labels every 3 h (or 4, if it does not fit) with the temperature in
    -- bold above the time: the chart reads without guessing the scale
    local probe = TextWidget:new{ text = "00h ", face = small }
    local step = (col_w * 3 >= probe:getSize().w) and 3 or 4
    probe:free()
    local labels = HorizontalGroup:new{ align = "top" }
    local air = require("repouso_style").px(4)
    local i = 1
    while i <= #pts do
        local span = math.min(step, #pts - i + 1)
        local lw = col_w * span
        table.insert(labels, LeftContainer:new{ dimen = Geom:new{ w = lw, h = line_h * 2 },
            VerticalGroup:new{ align = "left",
                VerticalSpan:new{ width = air }, -- 7.31: away from the bars and close to the time, at the same height
                TextWidget:new{ text = deg(pts[i].temp), face = bold_s, fgcolor = C.TEXT, max_width = lw },
                VerticalSpan:new{ width = -air },
                TextWidget:new{
                    text = os.date("%H", pts[i].time) .. "h",
                    face = small,
                    fgcolor = C.SUBTLE,
                    max_width = lw,
                },
            },
        }
    )
        i = i + step
    end
    table.insert(g, labels)
    return g
end

DashboardView._buildWeatherPanel = buildWeatherPanel

end
