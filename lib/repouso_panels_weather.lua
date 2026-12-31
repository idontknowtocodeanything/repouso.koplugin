--[[--
Weather and battery windows (6.1: moved out of repouso_panels.lua).
Loaded by repouso_panels.lua: require("repouso_panels_weather")(Panels, P).
]]
return function(Panels, P)
local CenterContainer = P.CenterContainer
local DashboardView = P.DashboardView
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local Popup = P.Popup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local WD_SHORT = P.WD_SHORT
local bar = P.bar
local bold = P.bold
local colors = P.colors
local dayDiff = P.dayDiff
local deg = P.deg
local hline = P.hline
local logger = P.logger
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text
---------------------------------------------------------------------------
-- Weather
---------------------------------------------------------------------------
function Panels.weatherContent(plugin, w, c, data, now)
    now = now or os.time()
    local Weather = require("repouso_weather")
    local g = VerticalGroup:new{ align = "left" }
    if not data then
        table.insert(g, TextBoxWidget:new{ bgcolor = c.bg,
            text = plugin:getSetting("weather_lat")
                and T("Ainda não há previsão. Conecte o Wi-Fi e toque em Atualizar.")
                or T("Escolha a cidade para ver o clima aqui."),
            face = regular(0.028), width = w, fgcolor = c.muted })
        return g
    end
    local cur = data.current or {}
    local today
    for _, d in ipairs(data.daily or {}) do
        if dayDiff(d.date, now) == 0 then today = d end
    end

    -- current block: large icon | temperature + condition + details
    local big = math.floor(w * 0.2)
    local gap = Size.span.horizontal_default * 2
    local icon = DashboardView.icon(Weather.icon(cur.code, Weather.isNight(data, now)), big)
    local right_w = w - (icon and (big + gap * 2) or 0)
    local temp = text(not cur.temp and cur.range or deg(cur.temp), bold(cur.range and 0.055 or 0.075), c.text)
    local desc = text(Weather.describe(cur.code), bold(0.03), c.text)
    local col = VerticalGroup:new{ align = "left" }
    if desc:getSize().w <= right_w - temp:getSize().w - gap then
        col[1] = HorizontalGroup:new{ align = "center", temp, HorizontalSpan:new{ width = gap }, desc }
    else -- 7.20: in a narrow column, the condition on the line below
        desc:free()
        col[1], col[2] = temp, text(Weather.describe(cur.code), bold(0.03), c.text, right_w)
    end
    local l1, l2 = {}, {}
    if today then
        if not cur.range then -- (otherwise, it is already in the highlight)
            table.insert(l1, T("mín ") .. deg(today.tmin))
            table.insert(l1, T("máx ") .. deg(today.tmax))
        end
        if today.pop then table.insert(l1, string.format(T("chuva %d%%"), today.pop)) end
        if today.rain_mm and today.rain_mm >= 1 then
            table.insert(l1, string.format("%d mm", math.floor(today.rain_mm + 0.5)))
        end
    end
    local rain_at = Weather.rainText(data, now)
    if cur.feels then table.insert(l2, T("sensação ") .. deg(cur.feels)) end
    if cur.humidity then table.insert(l2, string.format(T("umidade %d%%"), math.floor(cur.humidity + 0.5))) end
    if cur.wind then table.insert(l2, string.format(T("vento %d km/h"), math.floor(cur.wind + 0.5))) end
    local alert
    if plugin and plugin.getSetting and plugin:getSetting("weather_alerts") then
        alert = Weather.alert(data, now, plugin:getSetting("alert_hot"), plugin:getSetting("alert_cold"))
    end
    local rise, set = Weather.sunTimes(data, now)
    local l3 = rise and set and string.format(T("sol %s às %s"), os.date("%H:%M", rise), os.date("%H:%M", set)) or nil
    if today and today.uv then
        local uv = string.format("UV %d (%s)", math.floor(today.uv + 0.5), T(Weather.uvLevel(today.uv)))
        l3 = l3 and (l3 .. " · " .. uv) or uv
    end
    for _, l in ipairs{ l1, l2 } do
        local line
        for i, part in ipairs(l) do -- what does not fit on the line moves to the next
            local longer = line and line .. " · " .. part or part
            local tw = text(longer, regular(0.027), c.muted)
            if line and tw:getSize().w > right_w then
                table.insert(col, text(line, regular(0.027), c.muted, right_w))
                longer = part
            end
            tw:free()
            line = longer
            if i == #l then table.insert(col, text(line, regular(0.027), c.muted, right_w)) end
        end
    end
    if alert then table.insert(col, text(alert, bold(0.027), c.text, right_w)) end
    if rain_at then table.insert(col, text(rain_at, bold(0.027), c.text, right_w)) end
    if l3 then table.insert(col, text(l3, regular(0.027), c.muted, right_w)) end
    local block = HorizontalGroup:new{ align = "center" }
    if icon then
        table.insert(block, icon)
        table.insert(block, HorizontalSpan:new{ width = gap * 2 })
    end
    table.insert(block, col)
    table.insert(g, block)
    table.insert(g, hline(w, c))
    -- next hours: every 2 hours, one column per hour (only with a new forecast)
    local hours = Weather.nextHours(data, now, 6, 2)
    if #hours >= 3 then
        local col_w = math.floor(w / #hours)
        local hf, tf = regular(0.024), bold(0.026)
        local isz = math.floor(hf.size * 1.8)
        local cols = HorizontalGroup:new{ align = "top" }
        for _, h in ipairs(hours) do
            local hcol = VerticalGroup:new{ align = "center",
                text(os.date("%H", h.time) .. "h", hf, c.muted, col_w) }
            local ic = h.code and DashboardView.icon(Weather.icon(h.code, Weather.isNight(data, h.time)), isz)
            table.insert(hcol, ic or VerticalSpan:new{ width = isz })
            table.insert(hcol, text(deg(h.temp), tf, c.text, col_w))
            table.insert(hcol, text(h.pop and string.format("%d%%", h.pop) or "–", hf, c.muted, col_w))
            table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = hcol:getSize().h }, hcol })
        end
        -- the title in the same piece: never alone at the end of the page
        table.insert(g, VerticalGroup:new{ align = "left", sectionLabel(T("PRÓXIMAS HORAS"), w, c), cols })
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(g, hline(w, c))
    end
    -- chart of the next 24 h: temperature (dots) and rain chance (bars)
    local okg, graph = pcall(Panels.hourGraph, data, now, w, c)
    if okg and graph then
        g.graph_at = #g + 1
        table.insert(g, graph)
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(g, hline(w, c))
    elseif not okg then
        logger.warn("Repouso: gráfico do clima:", graph)
    end
    -- the title in the same piece as the first day: never alone at the end of the page
    local days = VerticalGroup:new{ align = "left", sectionLabel(T("PRÓXIMOS DIAS"), w, c) }
    table.insert(g, days)
    g.days_at = #g -- (and graph_at) where the landscape desk clock splits into two columns

    -- one line per day: day | icon | condition | drop + rain | high / low
    local row_face, small = regular(0.028), regular(0.024)
    local icon_s = math.floor(row_face.size * 1.9)
    local row_h = icon_s + Size.span.vertical_default * 2
    -- 7.31: day and temperature columns are as wide as their content: the rest goes to the condition
    local function widest(t, f)
        local x = text(t, f, c.text)
        local z = x:getSize().w
        x:free()
        return z
    end
    local day_w = math.max(math.floor(w * (w < 480 and 0.2 or 0.17)), widest(T("Amanhã"), row_face) + gap, widest(T("Hoje"), bold(0.028)) + gap)
    local temp_w = math.min(math.floor(w * 0.23), widest("-00° / -00°", bold(0.028)))
    local rain_w = math.floor(w * 0.17)
    local desc_w = w - day_w - icon_s - gap - rain_w - temp_w
    local n = 0
    for _, d in ipairs(data.daily or {}) do
        local diff = dayDiff(d.date, now)
        if diff >= 0 then
            n = n + 1
            local dt = os.date("*t", d.date)
            local label = diff == 0 and T("Hoje") or diff == 1 and T("Amanhã")
                or string.format("%s %d", WD_SHORT[dt.wday], dt.day)
            local drop = DashboardView.icon("gota", math.floor(small.size * 1.2))
            local rain = HorizontalGroup:new{ align = "center" }
            if drop then table.insert(rain, drop); table.insert(rain, HorizontalSpan:new{ width = 3 }) end
            table.insert(rain, text(d.pop and string.format("%d%%", d.pop) or "–", row_face, c.text))
            local temps = HorizontalGroup:new{ align = "center",
                text(deg(d.tmax), bold(0.028), c.text), text(" / " .. deg(d.tmin), row_face, c.muted) }
            local ic = DashboardView.icon(Weather.icon(d.code), icon_s) or HorizontalSpan:new{ width = icon_s }
            if n > 1 then
                table.insert(g, LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.bg })
            end
            table.insert(n > 1 and g or days, HorizontalGroup:new{ align = "center",
                LeftContainer:new{ dimen = Geom:new{ w = day_w, h = row_h },
                    text(label, diff == 0 and bold(0.028) or row_face, c.text, day_w) },
                CenterContainer:new{ dimen = Geom:new{ w = icon_s, h = row_h }, ic },
                HorizontalSpan:new{ width = gap },
                LeftContainer:new{ dimen = Geom:new{ w = desc_w, h = row_h },
                    desc_w >= 110 and text(Weather.describe(d.code, true), row_face, c.muted, desc_w)
                        or HorizontalSpan:new{ width = 1 } }, -- too narrow: the icon is enough
                LeftContainer:new{ dimen = Geom:new{ w = rain_w, h = row_h }, rain },
                RightContainer:new{ dimen = Geom:new{ w = temp_w, h = row_h }, temps },
            })
        end
    end
    return g
end

--- Chart of the next 24 hours (nil without the hourly forecast).
function Panels.hourGraph(data, now, w, c)
    local Weather = require("repouso_weather")
    local pts, lo, hi = Weather.graphPoints(data, now or os.time(), 24)
    if #pts < 12 then return nil end
    local g = VerticalGroup:new{ align = "left" }
    local lf = regular(0.022)
    -- label and legend on the same line (fits on the 1st page of the window)
    local head = sectionLabel(T("PRÓXIMAS 24 HORAS"), w, c)
    local legend = text(string.format(T("%s a %s · barras: chuva"), deg(lo), deg(hi)), lf, c.muted, math.floor(w * 0.5))
    table.insert(g, OverlapGroup:new{ dimen = Geom:new{ w = w, h = head:getSize().h }, head,
        RightContainer:new{ dimen = Geom:new{ w = w, h = head:getSize().h }, legend } })
    local col_w = math.floor(w / #pts)
    local temp_h = math.floor(w * 0.11)
    local rain_h = math.floor(w * 0.06)
    local dot = math.max(4, math.floor(col_w * 0.45))
    local cols = HorizontalGroup:new{ align = "top" }
    for _, p in ipairs(pts) do
        local y = math.floor((1 - p.t) * (temp_h - dot) + 0.5)
        local bh = math.floor(rain_h * math.max(0, math.min(100, p.pop)) / 100 + 0.5)
        local col = VerticalGroup:new{ align = "center",
            VerticalSpan:new{ width = y },
            LineWidget:new{ dimen = Geom:new{ w = dot, h = dot }, background = c.text },
            VerticalSpan:new{ width = temp_h - dot - y + Size.span.vertical_default },
            VerticalSpan:new{ width = rain_h - bh },
        }
        if bh > 0 then
            table.insert(
                col,
                LineWidget:new{ dimen = Geom:new{ w = math.max(2, col_w - 2), h = bh }, background = c.muted }
            )
        end
        table.insert(col, LineWidget:new{ dimen = Geom:new{ w = col_w, h = Size.line.thin }, background = c.line })
        table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    table.insert(g, cols)
    -- hours below, every 6
    local labels = HorizontalGroup:new{ align = "top" }
    local i = 1
    while i <= #pts do
        local span = math.min(6, #pts - i + 1)
        table.insert(labels, LeftContainer:new{ dimen = Geom:new{ w = col_w * span, h = math.floor(lf.size * 1.5) },
            text(os.date("%H", pts[i].time) .. "h", lf, c.muted, col_w * span) })
        i = i + 6
    end
    table.insert(g, labels)
    return g
end

function Panels.showWeather(plugin)
    local Weather = require("repouso_weather")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local data = Weather.load(plugin:icsDir())
    local sub = {}
    if plugin:getSetting("weather_city") then table.insert(sub, plugin:getSetting("weather_city")) end
    local upd = data and Popup.updatedText(data.fetched_at)
    if upd then table.insert(sub, upd) end
    if data and data.source == "pirate" then table.insert(sub, "Pirate Weather") end
    local content = Panels.weatherContent(plugin, w, c, data)
    if content.graph_at then -- 7.24: the days before the chart (which brings its rule and spacing)
        local at = content.graph_at
        local graph, space, rule = content[at], content[at + 1], content[at + 2]
        for _ = 1, 3 do table.remove(content, at) end
        for _, x in ipairs({ space, rule, graph }) do content[#content + 1] = x end
    end
    local popup
    popup = Popup:new{
        title = T("Clima"),
        subtitle = table.concat(sub, " · "),
        colors = c,
        daily = true,
        fixed = true,
        pages = Popup.paginate(content, Popup.fixedBodyHeight(), w, true),
        buttons = {
            -- 7.26: no city, the page button, which opens the search
            plugin:getSetting("weather_lat")
                and { text = T("Atualizar"), enabled = plugin:weatherConfigured(), close = true, callback = function()
                    plugin:downloadInteractive(false, true, function() Panels.showWeather(plugin) end)
                end }
                or { text = T("Escolher ›"), close = true, callback = function() plugin:runSetup("city") end },
        },
    }
    UIManager:show(popup)
    return popup
end


--- 5.3: battery level per day: label, bar and percentage.
function Panels.batteryBars(w, c, daily)
    local f = regular(0.022)
    local label_w = math.floor(w * 0.16)
    local pct_w = math.floor(w * 0.14)
    local bar_w = w - label_w - pct_w - Size.span.horizontal_default * 2
    local group = VerticalGroup:new{ align = "left" }
    table.insert(group, text(T("NÍVEL POR DIA"), bold(0.022), c.muted, w))
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    for _, d in ipairs(daily) do
        local row = HorizontalGroup:new{ align = "center",
            text(d.day, f, c.muted, label_w),
            HorizontalSpan:new{ width = Size.span.horizontal_default },
            bar(bar_w, (tonumber(d.cap) or 0) / 100, c),
            HorizontalSpan:new{ width = Size.span.horizontal_default },
            text(
                string.format("%d%%", tonumber(d.cap) or 0),
                f,
                (tonumber(d.cap) or 0) < 15 and c.text or c.muted,
                pct_w
            ),
        }
        table.insert(group, row)
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    end
    return group
end

--- 7.34.2: what used the battery since the last charge: one row each for the open
--- panel, the lock and the rest (time, level spent and per hour). `rows` = the lines of
--- batteryLines with `kind`, `secs` and `drop`.
Panels.BATTERY_KINDS = { panel = "Painel aberto", locked = "Bloqueado", use = "Outro uso" }
function Panels.batteryUse(w, c, rows)
    local Stats = require("repouso_extras").Stats
    local head, f = regular(0.023), regular(0.026)
    local widths = { 0, math.floor(w * 0.24), math.floor(w * 0.17), math.floor(w * 0.21) }
    widths[1] = w - widths[2] - widths[3] - widths[4]
    local function line(cells, fnt, color)
        local g = HorizontalGroup:new{ align = "center" }
        for i, s in ipairs(cells) do
            local t = text(s, fnt, color, widths[i] - (i > 1 and Size.span.horizontal_default or 0))
            local dimen = Geom:new{ w = widths[i], h = t:getSize().h }
            g[i] = (i == 1 and LeftContainer or RightContainer):new{ dimen = dimen, t }
        end
        return g
    end
    local group = VerticalGroup:new{ align = "left",
        line({ T("Desde a recarga"), T("tempo"), T("gasto"), T("por hora") }, head, c.muted) }
    for _, r in ipairs(rows) do
        local secs, drop = tonumber(r.secs) or 0, tonumber(r.drop) or 0
        group[#group + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
        group[#group + 1] = line({
            T(Panels.BATTERY_KINDS[r.kind]),
            Stats.formatDuration(secs),
            string.format("%d%%", math.floor(drop + 0.5)),
            -- a few minutes say nothing about an hour
            secs >= 1800 and string.format("%.1f%%", drop / (secs / 3600)) or "–",
        }, f, c.text)
    end
    return group
end

--- 5.1: battery window (forecast, pace, panel consumption, per day).
function Panels.showBattery(plugin)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, lines = pcall(plugin.batteryLines, plugin)
    local items, use = {}, {}
    for _, ln in ipairs(ok and lines or {}) do
        if Panels.BATTERY_KINDS[ln.kind] and tonumber(ln.secs) then use[#use + 1] = ln end
    end
    for i, ln in ipairs(ok and lines or {}) do
        local skip
        if #use > 0 and ln == use[1] then
            -- 7.34.2: the three measures together, in the place of the first
            table.insert(items, Panels.batteryUse(w, c, use))
        elseif Panels.BATTERY_KINDS[ln.kind] and tonumber(ln.secs) then
            skip = true
        elseif ln.daily then
            -- 5.3: one bar per day, like SimpleUI's cards
            local okb, chart = pcall(Panels.batteryBars, w, c, ln.daily)
            if okb and chart then
                table.insert(items, chart)
            else
                table.insert(
                    items,
                    TextBoxWidget:new{
                        bgcolor = c.bg,
                        face = regular(0.023),
                        width = w,
                        fgcolor = c.muted,
                        text = ln.text,
                    }
                )
            end
        else
            local f = i == 1 and bold(0.032) or regular(0.026)
            table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = f, width = w,
                fgcolor = ln.muted and c.muted or c.text, text = ln.text })
        end
        if not skip then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
    end
    local popup
    popup = Popup:new{
        title = T("Bateria"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = {}, -- 7.3: closes by ×, tapping outside or with Back
    }
    UIManager:show(popup)
    return popup
end

end
