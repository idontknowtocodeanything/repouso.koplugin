--[[--
Reading windows: week, today, streak and month.
Loaded by repouso_panels.lua: require("repouso_panels_reading")(Panels, P).
]]
return function(Panels, P)
local CenterContainer = P.CenterContainer
local DashboardView = P.DashboardView
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local MONTHS = P.MONTHS
local Popup = P.Popup
local Size = P.Size
local T = P.T
local TapRow = P.TapRow
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local bar = P.bar
local bold = P.bold
local colors = P.colors
local regular = P.regular
local startOfDay = P.startOfDay
local text = P.text

function Panels.readingWeekItems(w, c, week, goal_min, finished)
    local Stats = require("repouso_extras").Stats
    local items = {}
    if not week then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco.") })
        return items
    end
    goal_min = tonumber(goal_min) or 0
    local total = week.total or 0
    local function dur(s) return (s or 0) >= 60 and Stats.formatDuration(s) or "0 min" end
    -- 6.0.1: large numbers (like the cards) and the vertical bars of the
    -- sleep screen's Reading layout, instead of horizontal bars
    local third
    if goal_min > 0 then
        local hit = 0
        for _, d in ipairs(week.days or {}) do if (d.secs or 0) >= goal_min * 60 then hit = hit + 1 end end
        third = { value = string.format(T("%d de 7"), hit), label = string.format(T("dias com %d min"), goal_min) }
    else
        third = { value = dur(week.best), label = T("melhor dia") }
    end
    table.insert(items, Panels.statTiles(w, c, {
        { value = dur(total), label = T("na semana") },
        { value = dur(math.floor(total / 7)), label = T("média por dia") },
        third,
    }))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    local okb, bars = pcall(DashboardView.readingBars,
        { reading_week = week, daily_goal_min = goal_min, now = os.time() }, w, math.floor(w * 0.25))
    if okb and bars then
        table.insert(items, bars)
    else
        if not okb then require("logger").warn("Repouso: barras da semana:", bars) end
        table.insert(items, text(total > 0 and string.format(T("%s na semana"), Stats.formatDuration(total))
            or T("Nenhuma leitura nos últimos 7 dias."), regular(0.026), c.text, w))
    end
    if goal_min > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(
            items,
            text(
                T("tracejado: a meta do dia"),
                regular(0.022),
                c.muted,
                w
            )
        )
    end
    if finished and #finished > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(
            items,
            text(
                #finished == 1 and T("1 livro terminado este mês") or string.format(T("%d livros terminados este mês"), #finished),
                bold(0.026),
                c.text,
                w
            )
        )
        for i, title in ipairs(finished) do
            if i > 8 then
                table.insert(items, text(string.format(T("… e mais %d"), #finished - 8), regular(0.026), c.muted, w))
                break
            end
            table.insert(items, text("· " .. title, regular(0.024), c.text, w))
        end
    end
    return items
end

function Panels.showReadingWeek(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, week = pcall(Stats.week)
    local okf, finished = pcall(function() return require("repouso_bookadvisor").finishedThisMonth(os.time()) end)
    local calendar = require("repouso_plugins").calendar(plugin) -- 7.29
    local popup = Popup:new{
        title = T("Leitura da semana"),
        subtitle = T("últimos 7 dias"),
        colors = c,
        daily = true,
        fixed = true,
        pages = Popup.paginate(Panels.readingWeekItems(w, c, ok and week or nil,
            plugin:getSetting("show_stats") and plugin:getSetting("daily_goal_min") or 0,
            okf and finished or nil), Popup.fixedBodyHeight(), w, true),
        -- 7.3: closes with ×, tapping outside or with Back
        buttons = { calendar and { text = T("Calendário"), close = true, callback = calendar } or nil },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Reading cards: each opens its window
---------------------------------------------------------------------------

--- Large numbers side by side, with the caption below (like the panel cards).
-- tiles = { { value = "39 min", label = "lido hoje" }, ... }
function Panels.statTiles(w, c, tiles)
    local n = math.max(1, #tiles)
    local col = math.floor(w / n)
    local vf, lf = bold(0.040), regular(0.022)
    local cells = {}
    for _, t in ipairs(tiles) do
        local vh = math.floor(vf.size * 1.45)
        local lh = math.floor(lf.size * 1.5)
        cells[#cells + 1] = VerticalGroup:new{ align = "left",
            LeftContainer:new{ dimen = Geom:new{ w = col, h = vh }, text(t.value or "—", vf, c.text, col - 6) },
            LeftContainer:new{ dimen = Geom:new{ w = col, h = lh }, text(t.label or "", lf, c.muted, col - 6) },
        }
    end
    return HorizontalGroup:new(cells)
end

local function hm(t) return os.date("%H:%M", t) end

--- Items of the "Today's reading" window.
function Panels.readingTodayItems(w, c, today, goal_min, streak)
    local Stats = require("repouso_extras").Stats
    local items = {}
    if not today then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco.") })
        return items
    end
    local total = today.total or 0
    table.insert(items, Panels.statTiles(w, c, {
        { value = total > 0 and Stats.formatDuration(total) or "0 min", label = T("lido hoje") },
        { value = tostring(today.pages or 0), label = (today.pages == 1) and T("página") or T("páginas") },
        { value = tostring(streak or 0), label = (streak == 1) and T("dia seguido") or T("dias seguidos") },
    }))
    goal_min = tonumber(goal_min) or 0
    if goal_min > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        local done = total >= goal_min * 60
        local left = math.max(0, goal_min * 60 - total)
        table.insert(items, text(done and string.format(T("Meta de %d min cumprida"), goal_min)
            or string.format(T("Faltam %s para a meta de %d min"), Stats.formatDuration(left), goal_min),
            bold(0.024), c.text, w))
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(items, bar(w, total / (goal_min * 60), c))
    end
    if today.first and today.last and total > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(
            items,
            text(
                string.format(T("primeira leitura às %s · última às %s"), hm(today.first), hm(today.last)),
                regular(0.022),
                c.muted,
                w
            )
        )
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    if #(today.books or {}) == 0 then
        table.insert(items, text(T("Nenhum livro aberto hoje ainda."), regular(0.026), c.muted, w))
        return items
    end
    table.insert(items, P.sectionLabel(DashboardView.upper(T("Livros de hoje")), w, c))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    local tf, mf = bold(0.026), regular(0.022)
    -- 6.0.1: each book with a bar of time read (the largest is that of the book
    -- most read today), in the style of the panel's progress bars
    local most = 0
    for _, b in ipairs(today.books) do most = math.max(most, b.secs or 0) end
    for _, b in ipairs(today.books) do
        local meta = Stats.formatDuration(b.secs or 0)
        if (b.pages or 0) > 0 then
            meta = meta .. " · " .. string.format((b.pages == 1) and T("%d página") or T("%d páginas"), b.pages)
        end
        table.insert(items, text(b.title, tf, c.text, w))
        table.insert(
            items,
            text(
                b.authors and b.authors ~= "" and (b.authors:gsub("\n.*", "") .. " · " .. meta) or meta,
                mf,
                c.muted,
                w
            )
        )
        if most > 0 then
            table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(items, bar(w, (b.secs or 0) / most, c))
        end
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    end
    return items
end

function Panels.showReadingToday(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, today = pcall(Stats.today)
    local okg, st = pcall(Stats.get, { cards = true })
    local popup = Popup:new{
        title = T("Leitura de hoje"),
        subtitle = DashboardView.formatLongDate(os.time()),
        colors = c,
        daily = true,
        fixed = true,
        pages = Popup.paginate(Panels.readingTodayItems(w, c, ok and today or nil,
            plugin:getSetting("show_stats") and plugin:getSetting("daily_goal_min") or 0,
            okg and st and st.streak or 0), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Leitura da semana"), callback = function() Panels.showReadingWeek(plugin) end, close = true },
        },
    }
    UIManager:show(popup)
    return popup
end

--- Items of the "Streak" window: numbers and the last 5 weeks as dots.
function Panels.streakItems(w, c, info, now)
    local Stats = require("repouso_extras").Stats
    now = now or os.time()
    local items = {}
    if not info then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco.") })
        return items
    end
    local function days(nn) return nn == 1 and T("1 dia") or string.format(T("%d dias"), nn) end
    table.insert(items, Panels.statTiles(w, c, {
        { value = days(info.current or 0), label = T("sequência atual") },
        { value = days(info.best or 0), label = T("a maior") },
        { value = string.format("%d/30", info.last30 or 0), label = T("dias com leitura") },
    }))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    table.insert(items, P.sectionLabel(DashboardView.upper(T("Últimas 5 semanas")), w, c))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    -- 7-column grid (Sun to Sat), the last row ends in today's week
    local col = math.floor(w / 7)
    local hf = bold(0.020)
    local head = {}
    for _, l in ipairs(require("repouso_i18n").weekLetters()) do
        head[#head + 1] = CenterContainer:new{
            dimen = Geom:new{ w = col, h = math.floor(hf.size * 1.8) },
            text(l, hf, c.muted),
        }
    end
    table.insert(items, HorizontalGroup:new(head))
    local today0 = startOfDay(now) + 12 * 3600
    local wday = tonumber(os.date("%w", today0))
    local start = today0 - (wday + 28) * 86400
    local dot = math.max(8, math.floor(col * 0.42))
    local cell_h = math.floor(dot * 1.7)
    local any_frozen = false
    for wk = 0, 4 do
        local cells = {}
        for d = 0, 6 do
            local t = start + (wk * 7 + d) * 86400
            local inner
            if t > today0 + 3600 then
                inner = HorizontalSpan:new{ width = 1 } -- days still to come
            else
                local key = Stats.dayKey(t)
                local read = info.days[key] == true
                local is_today = math.abs(t - today0) < 3600
                if info.frozen and info.frozen[key] then
                    -- 6.0.2: day frozen in SimpleUI: counts in the streak, hollow
                    any_frozen = true
                    inner = DashboardView.ring(dot, c.text, c.bg)
                else
                    -- 7.24: without reading, a small dot (before, only a lighter grey)
                    local d1 = read and dot or math.max(3, math.floor(dot * 0.3))
                    inner = CenterContainer:new{ dimen = Geom:new{ w = dot, h = dot }, DashboardView.pill(d1, d1, c.text) }
                end
                if is_today then
                    inner = FrameContainer:new{ bordersize = math.max(1, Size.border.thin), color = c.text, padding = 2,
                        margin = 0, radius = math.floor(dot / 2) + 3, background = c.bg, inner }
                end
            end
            cells[#cells + 1] = CenterContainer:new{ dimen = Geom:new{ w = col, h = cell_h }, inner }
        end
        table.insert(items, HorizontalGroup:new(cells))
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(items, text(T("ponto grande = dia com leitura · contorno = hoje"), regular(0.020), c.muted, w))
    if any_frozen then
        table.insert(
            items,
            text(T("vazado = dia congelado no SimpleUI (conta na sequência)"), regular(0.020), c.muted, w)
        )
    end
    return items
end

function Panels.showStreak(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    pcall(Stats.get, { cards = true }) -- ensures the days with reading in memory
    local ok, info = pcall(Stats.streaks)
    local popup = Popup:new{
        title = T("Sequência"),
        subtitle = T("dias seguidos com leitura"),
        colors = c,
        daily = true,
        fixed = true,
        pages = Popup.paginate(Panels.streakItems(w, c, ok and info or nil), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Leitura da semana"), callback = function() Panels.showReadingWeek(plugin) end, close = true },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- The month in a small calendar (tap on the clock)
---------------------------------------------------------------------------

--- 7.32: last on the Agenda list, the repeats that only appear on their first date (by name, up to 3).
function Panels.withPartialRepeats(w, c, items)
    local list = require("repouso_calendarstore").partial_repeats or {}
    if #list == 0 then return items end
    local names = table.concat(list, ", ", 1, math.min(3, #list)) .. (#list > 3 and "…" or "")
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.024), width = w, fgcolor = c.muted,
        text = (#list == 1 and T("1 evento repetido pode estar incompleto: ")
            or string.format(T("%d eventos repetidos podem estar incompletos: "), #list)) .. names })
    return items
end

--- Data of month `offset` (0 = this one): { year, month, first, days, first_wday, marks = { [day] = n } }.
function Panels.monthData(events, now, offset)
    local t = os.date("*t", now)
    local y, m = t.year, t.month + (offset or 0)
    while m > 12 do m = m - 12; y = y + 1 end
    while m < 1 do m = m + 12; y = y - 1 end
    local first = os.time{ year = y, month = m, day = 1, hour = 12 }
    local days = tonumber(os.date("*t", os.time{ year = y, month = m + 1, day = 0, hour = 12 }).day)
    local marks = {}
    for _, e in ipairs(events or {}) do
        -- each day the event occupies (multi-day events mark all of them)
        local last = math.max(e.finish or e.start, e.start + 1) - 1
        local d = os.date("*t", math.max(e.start, startOfDay(first))) -- 7.32: also one begun months ago
        d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
        for _ = 1, 40 do
            local tt = os.time(d)
            if startOfDay(tt) > last then break end
            if d.year == y and d.month == m then marks[d.day] = (marks[d.day] or 0) + 1 end
            d = os.date("*t", tt + 86400)
            d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
        end
    end
    return { year = y, month = m, first = first, days = days,
        first_wday = tonumber(os.date("%w", first)), marks = marks,
        today = (t.year == y and t.month == m) and t.day or nil,
        title = (MONTHS[m]:gsub("^%l", string.upper)) .. " " .. y }
end

function Panels.monthItems(w, c, md, on_day)
    local items = {}
    local col = math.floor(w / 7)
    local big = md.cell_h and 0.036 or 0.028 -- 7.20: `cell_h`: on the desk clock, the whole height
    local hf, df, bf = bold(0.022), regular(big), bold(big)
    local cell_h = math.max(math.floor(df.size * 2.4), Popup.touchRow(), md.cell_h or 0)
    local head = HorizontalGroup:new{ align = "center" }
    for _, l in ipairs(require("repouso_i18n").weekLetters()) do
        table.insert(
            head,
            CenterContainer:new{ dimen = Geom:new{ w = col, h = math.floor(hf.size * 2) }, text(l, hf, c.muted) }
        )
    end
    table.insert(items, head)
    local row = HorizontalGroup:new{ align = "center" }
    for _ = 1, md.first_wday do table.insert(row, HorizontalSpan:new{ width = col }) end
    local filled = md.first_wday
    for day = 1, md.days do
        local has = md.marks[day]
        local past = md.today and day < md.today
        local is_today = md.today == day
        local num = text(tostring(day), (has or is_today) and bf or df,
            is_today and c.bg or (past and c.muted or c.text))
        local dot = text(has and "•" or " ", bf, is_today and c.bg or c.text)
        local inner = VerticalGroup:new{ align = "center", num,
            CenterContainer:new{ dimen = Geom:new{ w = col, h = math.floor(dot:getSize().h * 0.6) }, dot } }
        local cell = CenterContainer:new{ dimen = Geom:new{ w = col, h = cell_h }, inner }
        if is_today then
            cell = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.text,
                radius = Size.radius.default, cell }
        elseif md.selected == day then -- 7.20: the day chosen on the desk clock
            local b = Size.border.thin
            cell[1], cell.dimen = inner, Geom:new{ w = col - 2 * b, h = cell_h - 2 * b }
            cell = FrameContainer:new{ bordersize = b, margin = 0, padding = 0, background = c.bg, color = c.text,
                radius = Size.radius.default, cell }
        end
        if has and on_day then
            table.insert(row, TapRow:new{ callback = function() on_day(day) end, cell })
        else
            table.insert(row, cell)
        end
        filled = filled + 1
        if filled % 7 == 0 then
            table.insert(items, row)
            row = HorizontalGroup:new{ align = "center" }
        end
    end
    if filled % 7 ~= 0 then table.insert(items, row) end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(
        items,
        TextBoxWidget:new{
            bgcolor = c.bg,
            text = T("• dias com evento (de hoje em diante) · toque num dia para ver"),
            face = regular(0.022),
            width = w,
            fgcolor = c.muted,
        }
    )
    return items
end

function Panels.showMonth(plugin, offset)
    offset = math.max(0, math.min(12, offset or 0))
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local md0 = Panels.monthData({}, now, offset)
    local from = math.max(startOfDay(now), startOfDay(md0.first))
    local to = os.time{ year = md0.year, month = md0.month + 1, day = 1, hour = 0 } - 1
    local events = {}
    if to > from then
        local ok, ev = pcall(plugin.eventsBetween, plugin, from, to)
        if ok and ev then events = ev end
    end
    local md = Panels.monthData(events, now, offset)
    local popup
    popup = Popup:new{
        title = md.title,
        colors = c,
        daily = true,
        fixed = true,
        pages = Popup.paginate(Panels.monthItems(w, c, md, function(day)
            UIManager:close(popup)
            local d0 = os.time{ year = md.year, month = md.month, day = day, hour = 0 }
            -- 7.18: the same window as the week band (items open on tap)
            Panels.showDay(
                plugin,
                d0,
                { text = "‹ " .. md.title, callback = function() Panels.showMonth(plugin, offset) end }
            )
        end),
        Popup.fixedBodyHeight(),
        w,
        true
    ),
        buttons = (function()
            local b = {}
            if offset > 0 then
                b[#b + 1] = {
                    text = T("‹ Anterior"),
                    close = true,
                    callback = function() Panels.showMonth(plugin, offset - 1) end,
                }
            end
            if offset < 12 then
                b[#b + 1] = {
                    text = T("Próximo ›"),
                    close = true,
                    callback = function() Panels.showMonth(plugin, offset + 1) end,
                }
            end
            -- the 7 days as a list, without tapping day by day
            b[#b + 1] = { text = T("Semana"), close = true, callback = function()
                Panels.showAgenda(plugin, nil, { days = 7, title = T("Semana"),
                    back = { text = T("‹ Mês"), callback = function() Panels.showMonth(plugin, offset) end } })
            end }
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

end
