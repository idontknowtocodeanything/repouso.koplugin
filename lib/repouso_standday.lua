--[[--
7.16: what the desk clock (repouso_stand.lua) shows and does in addition, all
optional: the Day band (today's appointments and tasks), the column beside the
stacked time, landscape, and Night mode (dark, time only, low light).
No network or own timer: runs on the clock's same minute.
]]
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

-- ROW: minimum row height with the clock in landscape; MORE: the sign that the
-- date and weather open something (7.21)
local Day = { EVENTS = 3, TASKS = 5, ROW = 48, MORE = " ›" }

local function T(s) return require("repouso_i18n").T(s) end
local function warn(what, err) require("logger").warn("Repouso: relógio de mesa, " .. what .. ":", err) end
local function clean(s) return type(s) == "string" and (s:gsub("%s+", " "):gsub("^ ", "")) or "" end

-- ----------------------------------------------------------------- taps
--- 7.17: a row that opens something: when painted, records where it is (in image
--- positions, already rotated if so).
local Hit = WidgetContainer:extend{}
function Hit:getSize() return self[1]:getSize() end
function Hit:paintTo(bb, x, y)
    local pad = self.hit.pad or 0
    self.hit.x, self.hit.y, self.hit.h = x, y - pad, self[1]:getSize().h + 2 * pad
    self[1]:paintTo(bb, x, y)
end
-- `item`: { event = e }, { task = it }, { month = data } or { weather = texto }; full row width `w` counts.
-- `pad`: how much of the gap above and below also belongs to the row
local function tappable(p, item, w, widget, pad)
    if not (p.hits and item) then return widget end
    local hit = { item = item, w = w, pad = pad }
    p.hits[#p.hits + 1] = hit
    return Hit:new{ hit = hit, widget }
end

--- The item at the tapped point (nearest row, with some slack for the finger) and
--- the distance from its start.
function Day.itemAt(scr, px, py)
    local slack = math.floor(math.min(scr.view_w, scr.view_h) * 0.025)
    local best, dist, dx
    for _, h in ipairs(scr._hits or {}) do
        if h.y and px >= h.x - slack and px < h.x + h.w + slack then
            local d = math.max(h.y - py, py - (h.y + h.h), 0)
            if d <= slack and (not dist or d < dist or d == dist and px >= h.x and px < h.x + h.w) then
                best, dist, dx = h.item, d, px - h.x
            end
        end
    end
    return best, dx
end

--- Opens the task or appointment window. It may change what the clock
--- shows: for the next few minutes it rereads what is stored.
function Day.open(scr, item)
    scr._reread = scr.minutes + 10
    local P = require("repouso_panels")
    if item.event then return P.showEvent(scr.plugin, item.event) end
    if item.month then return P.showMonth(scr.plugin) end
    if item.weather then return P.showWeather(scr.plugin) end
    local it = item.task
    if it.tasknote then return P.showTaskNote(scr.plugin, it.tasknote, false) end
    local _, fetched = require("repouso_mindwtr").load(scr.plugin:icsDir())
    return P.showTaskDetails(scr.plugin, it, fetched)
end

-- ---------------------------------------------------------------- numbers
-- the top and bottom of digits in each font, as fractions of its size
local spans = {}
local function digitSpan(name)
    if spans[name] then return spans[name][1], spans[name][2] end
    local up, down = 0.74, 0.02 -- unable to measure
    pcall(function()
        local face, t, b = Font:getFace(name, 100), 0, 0
        local RenderText = require("ui/rendertext")
        for ch = 48, 57 do
            local g = RenderText:getGlyph(face, ch)
            t, b = math.max(t, g.t), math.max(b, g.bb:getHeight() - g.t)
        end
        if t > 0 then up, down = t / face.size, b / face.size end
    end)
    spans[name] = { up, down }
    return up, down
end

--- Digits without the line's top and bottom blank (forced height only works
--- with KOReader's new text drawing; without it, the ordinary line).
function Day.digits(text, name, size, color)
    local face = Font:getFace(name, size)
    if TextWidget.use_xtext == false then return TextWidget:new{ text = text, face = face, fgcolor = color } end
    local up, down = digitSpan(name)
    local px, air = face.size or size, math.ceil(size * 0.02)
    local base = math.ceil(px * up) + air
    return TextWidget:new{ text = text, face = face, fgcolor = color,
        forced_baseline = base, forced_height = base + math.ceil(px * down) + air }
end

-- ------------------------------------------------------------- night mode
--- Is it night now? `from` and `to` are hours; the period may cross midnight.
function Day.isNight(scr, now)
    if scr:get("stand_night") ~= true then return false end
    local from, to = tonumber(scr:get("stand_night_from")) or 22, tonumber(scr:get("stand_night_to")) or 7
    local h = os.date("*t", now or os.time()).hour
    if from == to then return false end
    if from < to then return h >= from and h < to end
    return h >= from or h < to
end

local function powerd()
    if not (Device.hasFrontlight and Device:hasFrontlight()) then return nil end
    return Device:getPowerDevice()
end
local function level(p) return tonumber(p:frontlightIntensity()) or 0 end
local function target(scr, p)
    return math.max(1, p.fl_min or 0, math.min(p.fl_max or 24, tonumber(scr:get("stand_night_light")) or 2))
end

--- 0 turns off without losing the level KOReader keeps to turn on again.
local function apply(p, want)
    if level(p) == want then return end
    if want > 0 then p:setIntensity(want) else p:turnOffFrontlight() end
end

--- The light goes back to what it was, if still at the level the clock set.
function Day.restoreLight(scr)
    local l = scr._light
    scr._light = nil
    if not (l and l.set) then return end
    local ok, err = pcall(function()
        local p = powerd()
        if not p or level(p) ~= l.set then return end
        apply(p, l.prev)
        if l.prev == 0 then p.fl_intensity = l.mem end
    end)
    if not ok then warn("luz", err) end
end

--- 7.17: with night mode on, the light is off by day and at the chosen level
--- at night. It is changed once at each switch: whoever changes the light later
--- rules until the next switch.
function Day.checkLight(scr)
    if scr:get("stand_night") ~= true then return Day.restoreLight(scr) end
    local ok, err = pcall(function()
        local p = powerd()
        if not p then return end
        local night, cur, l = Day.isNight(scr), level(p), scr._light
        local want = night and target(scr, p) or 0
        local prev, mem = cur, p.fl_intensity
        if l then
            -- in the same period, only the level changed in the menu
            if l.night == night and (l.want == want or cur ~= l.set) then return end
            if cur == l.set then prev, mem = l.prev, l.mem end
        end
        scr._light = { night = night, want = want }
        apply(p, want)
        scr._light = { night = night, want = want, prev = prev, mem = mem, set = level(p) }
    end)
    if not ok then warn("luz", err) end
end

--- The second page of the clock menu.
function Day.menuRows(scr)
    local on = scr:get("stand_night") == true
    local from, to = tonumber(scr:get("stand_night_from")) or 22, tonumber(scr:get("stand_night_to")) or 7
    local function set(k, v) return function() scr.plugin:setSetting(k, v) end end
    -- "−  the value  +"
    local function stepper(id, text, minus, plus)
        return {
            { id = id .. "-", text = "−", fn = minus, mode = "ui" },
            { id = id, text = text, label = true, wide = 3 },
            { id = id .. "+", text = "+", fn = plus, mode = "ui" },
        }
    end
    local function hour(key, v, other, by)
        local n = (v + by) % 24
        if n == other then n = (n + by) % 24 end -- from an hour to itself there is no night
        return set(key, n)
    end
    local out = { { text = T("‹ Voltar"), back = true }, { text = T("Fechar"), close = true } }
    local rows = {
        {
            { text = T("Noite desligada"), on = not on, fn = set("stand_night", false) },
            { text = T("Noite ligada"), on = on, fn = set("stand_night", true) },
        },
    }
    if not on then rows[2] = out; return rows end -- 7.24: the rest only applies with night on
    rows[2] = stepper(
        "from",
        string.format(T("Começa às %02d:00"), from),
        hour("stand_night_from", from, to, -1),
        hour("stand_night_from", from, to, 1)
    )
    rows[3] = stepper(
        "to",
        string.format(T("Termina às %02d:00"), to),
        hour("stand_night_to", to, from, -1),
        hour("stand_night_to", to, from, 1)
    )
    local ok, p = pcall(powerd)
    if ok and p then
        local v = target(scr, p)
        rows[#rows + 1] = stepper(
            "light",
            string.format(T("Luz à noite: nível %d"), v),
            set("stand_night_light", math.max(1, p.fl_min or 0, v - 1)),
            set("stand_night_light", math.min(p.fl_max or 24, v + 1))
        )
        rows[#rows + 1] = { { id = "day", text = T("De dia, a luz fica apagada"), label = true } }
    end
    rows[#rows + 1] = { { id = "step", text = T("À noite, a hora anda de 5 em 5 minutos"), label = true } } -- 7.24
    rows[#rows + 1] = out
    return rows
end

-- ------------------------------------------------------------ day band
--- Today's tasks (the same as the Tasks card), reread every `every`
--- minutes.
local function tasks(scr, now, every)
    if scr._tasks_at and scr.minutes - scr._tasks_at < every then return scr._tasks end
    scr._tasks_at, scr._tasks = scr.minutes, nil
    local ok, err = pcall(function()
        if not scr.plugin:sectionEnabled("tasks") then return end
        local out = {}
        for _, it in ipairs(require("repouso_cards_data").todayTasks(scr.plugin, now)) do
            local title = type(it) == "table" and clean(it.title) or ""
            if title ~= "" then out[#out + 1] = { title = title, task = it } end
        end
        scr._tasks = out
    end)
    if not ok then warn("tarefas", err) end
    return scr._tasks
end

--- 7.23: today's tasks to choose in Pomodoro: focused ones (★) first.
--- nil: could not read.
function Day.pickTasks(scr, now, every)
    local list = tasks(scr, now, every)
    if not list then return nil end
    local out = {}
    for _, focused in ipairs({ true, false }) do
        for _, x in ipairs(list) do
            if (x.task.focused and true or false) == focused then out[#out + 1] = x end
        end
    end
    return out
end

--- What the band shows: { events = { { lead, text, now, event } }, tasks = { { title, task } } }.
--- First what is happening, then what is coming, up to the end of tomorrow.
function Day.model(scr, now, every)
    local t = os.date("*t", now)
    local today = os.time{ year = t.year, month = t.month, day = t.day, hour = 0 }
    local tomorrow = os.time{ year = t.year, month = t.month, day = t.day + 1, hour = 0 }
    local limit = os.time{ year = t.year, month = t.month, day = t.day + 2, hour = 0 }
    local list, timed = {}, {}
    for i, e in ipairs(scr:events(now) or {}) do
        local start, finish = e.start, tonumber(e.finish)
        local going = start <= now and finish and finish > now
        if start < limit and (start > now or going or e.all_day and not finish and start >= today) then
            local x = { i = i, start = start, text = clean(e.summary), event = e }
            local next_day = start >= tomorrow
            if e.all_day then
                x.lead = next_day and T("Amanhã") or e.is_task and T("Prazo") or T("Dia todo") -- 7.31: as on the other screens
                x.order = next_day and 4 or 2
            elseif going then
                x.now, x.order = true, 0
                local till = finish <= tomorrow and string.format(T("até %s"), os.date("%H:%M", finish)) or nil
                x.lead = T("Agora") .. (till and " · " .. till or "")
                x.short = till or T("Agora")
            else
                x.lead = (next_day and T("Amanhã") .. " " or "") .. os.date("%H:%M", start)
                x.day, x.hour = next_day and T("Amanhã") or nil, os.date("%H:%M", start)
                x.order = next_day and 3 or 1
            end
            if x.text ~= "" then list[#list + 1] = x end
            if e.is_task then timed[x.text] = true end
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.start ~= b.start then return a.start < b.start end
        return a.i < b.i
    end)
    local m = { events = {}, tasks = {} }
    for i = 1, math.min(Day.EVENTS, #list) do m.events[i] = list[i] end
    -- a task with a time is already in the appointments
    for _, x in ipairs(tasks(scr, now, every) or {}) do if not timed[x.title] then m.tasks[#m.tasks + 1] = x end end
    return m
end

--- Everything written, to know whether it changed.
local function sigOf(m)
    local s = {}
    for _, e in ipairs(m.events) do s[#s + 1] = e.lead .. " " .. e.text end
    s[#s + 1] = "|"
    for _, x in ipairs(m.tasks) do s[#s + 1] = x.title end
    return table.concat(s, "\n")
end

local function text(p, t, k, name, color, max_w)
    return TextWidget:new{
        text = t,
        face = Font:getFace(name, math.floor(p.short * k)),
        fgcolor = color,
        max_width = max_w,
    }
end
-- shrinks until it fits, before cutting
local function fitText(p, t, k, kmin, name, color, max_w)
    while k > kmin do
        local w = text(p, t, k, name, color)
        if w:getSize().w <= max_w then return w end
        w:free()
        k = k - 0.002
    end
    return text(p, t, kmin, name, color, max_w)
end
local function rule(p, w)
    return LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.medium or 1 }, background = p.c.line }
end
local function span(h) return VerticalSpan:new{ width = h } end

--- 7.29: the time column: the widest of the marks, up to 35% of `w`. nil: a title that
--- would fit whole would be cut, and each row keeps its own width.
local function leadWidth(p, s, n, w)
    local sp, col, most = math.floor(p.short * 0.018), 0, w
    local function wide(t, k, name)
        local x = text(p, t, k, name)
        local z = x:getSize().w
        x:free()
        return z
    end
    for i = 1, n do
        local r = s.rows[i]
        if not r.now or p.one then
            local lead = wide(r.short or r.hour or r.lead, p.k, p.bold) + sp
                + (r.day and wide(r.day, p.k_small, p.reg) + sp or 0)
            local room = w - wide(r.text, p.k_small, r.now and p.bold or p.reg)
            if lead <= math.floor(w * 0.35) then col = math.max(col, lead) end
            if room >= lead then most = math.min(most, room) end
        end
    end
    return col <= most and col or nil
end

--- The rows of a section with its label, at width `w`; `align`: times in a column.
local function section(p, s, n, w, gap, align)
    local col = align and not s.tasks and leadWidth(p, s, n, w)
    local pad = math.floor(gap / 2)
    local g = VerticalGroup:new{ align = "left", rule(p, w), span(p.pad), s.label(w) }
    for i = 1, n do
        local r = s.rows[i]
        g[#g + 1] = span(gap)
        if s.tasks then
            local z = p.row_h
            local side = math.floor(p.short * 0.026)
            local box = FrameContainer:new{
                bordersize = 2,
                color = p.c.muted,
                background = p.c.bg,
                margin = 0,
                padding = 0,
                radius = 2,
                CenterContainer:new{ dimen = Geom:new{ w = side, h = side }, span(1) },
            }
            local lead = side + 4 + math.floor(p.short * 0.02)
            g[#g + 1] = tappable(
                p,
                { task = r.task },
                w,
                HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{ dimen = Geom:new{ w = lead, h = z }, box },
                    text(p, r.title, p.k, p.reg, p.c.text, w - lead),
                },
                pad
            )
        elseif r.now and not p.one then
            g[#g + 1] = tappable(p, { event = r.event }, w, VerticalGroup:new{ align = "left",
                text(p, r.lead, p.k_small, p.reg, p.c.text, w), text(p, r.text, p.k, p.bold, p.c.text, w) }, pad)
        else
            local sp = math.floor(p.short * 0.018)
            local line, used = HorizontalGroup:new{ align = "center" }, 0
            local function add(x)
                line[#line + 1] = x
                line[#line + 1] = HorizontalSpan:new{ width = sp }
                used = used + x:getSize().w + sp
            end
            if r.day then add(text(p, r.day, p.k_small, p.reg, p.c.text, math.floor(w * 0.35))) end
            add(text(p, r.short or r.hour or r.lead, p.k, p.bold, p.c.text, math.floor(w * 0.35)))
            if col and used < col then
                line[#line + 1] = HorizontalSpan:new{ width = col - used }
                used = col
            end
            line[#line + 1] = fitText(p, r.text, p.k, p.k_small, r.now and p.bold or p.reg, p.c.text, w - used)
            g[#g + 1] = tappable(p, { event = r.event }, w, line, pad)
        end
    end
    return g
end

--- The band up to `max_h` high: `cols` = 2, appointments and tasks side by
--- side; `loose`, rows spread a bit into what is left; `row`, the minimum
--- height of each row with its gap. Returns the widget and height (nil: no fit).
function Day.strip(p, m, w, max_h, cols, loose, row)
    p.one = row ~= nil -- 7.22: landscape, a single row for what is happening: tomorrow still fits
    p.k, p.k_small, p.pad = 0.042, 0.036, math.floor(p.short * 0.012)
    local probe, small = text(p, "Ag", p.k, p.bold), text(p, "Ag", p.k_small, p.reg)
    p.row_h, p.small_h = probe:getSize().h, small:getSize().h
    probe:free(); small:free()
    local gap = math.max(math.floor(p.short * 0.006), (row or 0) - p.row_h)
    if #m.events == 0 and #m.tasks == 0 then
        local h = p.row_h + 2 * math.floor(p.short * 0.04)
        if h > max_h then return nil end
        return VerticalGroup:new{
            align = "left",
            rule(p, w),
            CenterContainer:new{
                dimen = Geom:new{ w = w, h = h - (Size.line.medium or 1) },
                text(p, T("Nada marcado para hoje"), p.k, p.reg, p.c.muted, w),
            },
        },
            h
    end
    local list = {}
    local function add(name, rows, is_task)
        if #rows == 0 then return end
        local s = { rows = rows, tasks = is_task, n = #rows }
        s.label = function(lw)
            return p.V.trackedText(T(name), Font:getFace(p.reg, math.floor(p.short * 0.036)), p.c.muted, lw)
        end
        local l = s.label(w)
        s.label_h = l:getSize().h
        l:free()
        list[#list + 1] = s
    end
    add("Agenda", m.events)
    add("Tarefas", m.tasks, true)
    if list[2] then
        list[2].n = math.min(list[2].n, Day.TASKS)
    elseif list[1].tasks then
        list[1].n = math.min(list[1].n, Day.TASKS + 2)
    end
    if #list < 2 then cols = 1 end
    local between = math.floor(p.short * 0.022)
    local function height(s, g)
        local h = (Size.line.medium or 1) + p.pad + s.label_h
        for i = 1, s.n do h = h + g + p.row_h + (s.rows[i].now and not p.one and p.small_h or 0) end
        return h
    end
    local function total(g)
        local a, b = height(list[1], g), list[2] and height(list[2], g) or 0
        if cols == 2 then return math.max(a, b) end
        return a + (b > 0 and b + between or 0)
    end
    -- what doesn't fit goes: first from the longer list, tasks last
    while total(gap) > max_h do
        local a, b = list[1], list[2]
        local ha, hb = height(a, gap), b and height(b, gap) or 0
        local big = b and (cols == 2 and hb > ha or cols ~= 2 and b.n >= a.n) and b or a
        if big.n <= 1 and b then big = a.n > 1 and a or b.n > 1 and b or big end
        if big.n > 1 then big.n = big.n - 1
        elseif b then list[2], cols = nil, 1
        else return nil end
    end
    local h = total(gap)
    if loose then
        local rows = list[1].n + (list[2] and list[2].n or 0)
        gap = gap + math.max(0, math.min(math.floor(p.short * 0.024), math.floor((max_h - h) / rows)))
        h = total(gap)
    end
    if cols == 2 then
        local mid = math.floor(p.short * 0.05)
        local cw = math.floor((w - mid) / 2)
        return HorizontalGroup:new{
            align = "top",
            section(p, list[1], list[1].n, cw, gap),
            HorizontalSpan:new{ width = w - 2 * cw },
            section(p, list[2], list[2].n, cw, gap),
        },
            h
    end
    local g = VerticalGroup:new{ align = "left", section(p, list[1], list[1].n, w, gap, true) }
    if list[2] then
        g[2] = span(between)
        g[3] = section(p, list[2], list[2].n, w, gap)
    end
    return g, h
end

--- Landscape, with stacked time: the column beside it, `w` by `h`: the
--- date, the day band (`m`) or next appointment, the weather and battery.
function Day.side(p, w, h, d)
    local weekday, date = d.date:match("^(.-), (.+)$")
    weekday, date = weekday or d.date, date or ""
    local gap = math.floor(p.short * 0.022)
    local function foot(kw, kc)
        local g = VerticalGroup:new{ align = "left" }
        if d.weather then g[#g + 1] = fitText(p, d.weather .. Day.MORE, kw, 0.036, p.bold, p.c.text, w) end
        local low = {}
        if d.city ~= "" then low[1] = d.city end
        if d.battery then low[#low + 1] = d.battery end
        if #low > 0 then g[#g + 1] = fitText(p, table.concat(low, " · "), kc, 0.036, p.reg, p.c.muted, w) end
        return g[1] and tappable(p, d.weather and { weather = d.weather, city = d.city }, w, g) or nil
    end
    local g = VerticalGroup:new{ align = "left" }
    if d.model then
        local head = fitText(p, d.date .. Day.MORE, 0.044, 0.036, p.reg, p.c.muted, w - d.btn)
        local tail = foot(0.042, 0.036)
        local used = head:getSize().h + gap + (tail and tail:getSize().h + 2 * gap + (Size.line.medium or 1) or 0)
        local strip, sh = Day.strip(p, d.model, w, h - used, 1, true, Day.ROW)
        g[#g + 1] = tappable(p, { month = d.date }, w, head)
        g[#g + 1] = span(gap)
        if strip then g[#g + 1] = strip end
        if tail then
            g[#g + 1] = span(gap + math.max(0, h - used - (sh or 0))) -- the weather at the bottom of the column
            g[#g + 1] = rule(p, w)
            g[#g + 1] = span(gap)
            g[#g + 1] = tail
        end
    else
        local head = VerticalGroup:new{ align = "left",
            fitText(p, weekday:sub(1, 1):upper() .. weekday:sub(2) .. (date == "" and Day.MORE or ""), 0.085, 0.05,
                p.bold, p.c.text, w - d.btn) }
        if date ~= "" then head[2] = fitText(p, date .. Day.MORE, 0.055, 0.036, p.reg, p.c.text, w) end
        g[#g + 1] = tappable(p, { month = d.date }, w, head)
        local tail = foot(0.05, 0.042)
        if tail then
            for _, x in ipairs({ span(gap), rule(p, w), span(gap), tail }) do g[#g + 1] = x end
        end
        if d.next then
            local lead, title = d.next:match("^(.-) · (.+)$")
            for _, x in ipairs({ span(gap), rule(p, w), span(gap) }) do
                g[#g + 1] = x
            end
            local two =
                VerticalGroup:new{ align = "left", fitText(p, lead or d.next, 0.05, 0.036, p.bold, p.c.text, w) }
            if title then two[2] = fitText(p, title, 0.05, 0.036, p.reg, p.c.text, w) end
            g[#g + 1] = tappable(p, d.next_event and { event = d.next_event }, w, two)
        end
    end
    return LeftContainer:new{ dimen = Geom:new{ w = w, h = h }, g }
end

Day.sigOf, Day.tappable = sigOf, tappable
return Day
