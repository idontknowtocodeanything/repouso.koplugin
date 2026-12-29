--[[--
7.12: what each Repouso card shows in Bookshelf: the data (only from what
is already stored: no network), each one's settings and what a tap opens. The
drawing, the same for all: repouso_cards.lua.
]]
local Cards = require("repouso_cards")
local Touch = require("repouso_cards_touch")
local T = Cards.T
local D = {}

local DAY = 86400
local function noon(t)
    local d = os.date("*t", t)
    return os.time { year = d.year, month = d.month, day = d.day, hour = 12 }
end
--- How many days from today to `t`.
local function daysTo(t, now) return math.floor((noon(t) - noon(now)) / DAY + 0.5) end

local WD_PT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
local function weekday(t)
    local ok, I18n = pcall(require, "repouso_i18n")
    local names = ok
            and type(I18n) == "table"
            and I18n.lang
            and I18n.lang ~= "pt"
            and I18n.names
            and I18n.names("WEEKDAYS_SHORT")
        or WD_PT
    return names[os.date("*t", t).wday]
end
local function dayName(t, now)
    local n = daysTo(t, now)
    return n <= 0 and T("Hoje") or n == 1 and T("Amanhã") or (weekday(t) .. os.date(" %d", t))
end

-- Bookshelf draws a card several times in a row: the data stays in
-- memory for a minute.
local memo = {}
local function cached(plugin, key, now, fn)
    local at = math.floor(now / 60) .. ":" .. tostring(plugin.settings_rev or "") .. ":" .. tostring(plugin)
    local m = memo[key]
    if m and m.at == at then return m.v end
    -- with the Kindle locking, no disk access
    local okS, Safe = pcall(require, "repouso_safe")
    if okS and Safe and Safe.locking then return m and m.v or nil end
    local v = fn()
    memo[key] = { at = at, v = v }
    return v
end
function D.reset() memo = {} end

-- ---------------------------------------------------------------- taps
local function panel(plugin, page) return plugin:showStandby("Bookshelf", page) end
local function panels() return require("repouso_panels") end
local TAP = { key = "tap", label = "Ao tocar" }
local function tapField(values) return { key = TAP.key, label = TAP.label, values = values, default = values[1][1] } end
local COUNT = {
    key = "count",
    label = "Itens",
    default = 0,
    values = { { 0, "o que couber" }, { 1, "1" }, { 2, "2" }, { 3, "3" }, { 5, "5" }, { 8, "8" } },
}
-- 7.25: "o painel" left the taps (Repouso and Contagem already open it): only for the
-- card that had it chosen
local PANEL = { "panel", "o painel", retired = true }
local function onOff(key, label, default)
    return { key = key, label = label, default = default, values = { { true, "sim" }, { false, "não" } } }
end

--- 7.26: a toggle that only appears on the card that has it off.
local function onlyOff(key, label)
    local f = onOff(key, label, true)
    f.values[2].retired = true
    return f
end

--- 7.25: "Detalhes" instead of several toggles (`old`, the previous keys).
local function details(old, default)
    local f = onOff("details", "Detalhes", default)
    f.old = old
    return f
end

-- ---------------------------------------------------------------- data
--- 7.26: a timed appointment that already started ("Agora", as on the panel).
local function going(e, now) return not e.all_day and e.start <= now and (e.finish or e.start) > now end
--- 7.26: on each day, timed ones first, then all-day ones and due dates.
local function byDay(list, now)
    local day, kind, at = {}, {}, {}
    for i, e in ipairs(list) do
        at[e], day[e] = i, math.max(0, daysTo(e.start, now))
        kind[e] = not e.all_day and 1 or e.is_task and 3 or 2
    end
    table.sort(list, function(a, b)
        if day[a] ~= day[b] then return day[a] < day[b] end
        if kind[a] ~= kind[b] then return kind[a] < kind[b] end
        if kind[a] == 1 and a.start ~= b.start then return a.start < b.start end
        return at[a] < at[b]
    end)
    return list
end
--- 7.26: the same as on the Week page: calendars, holidays and, with `due`, the
--- tasks with a date (the Repouso card already lists them under TAREFAS).
local function events(plugin, now, days, due)
    return cached(plugin, "events" .. days .. (due and "+" or ""), now, function()
        local urls, labels = plugin:calendarUrls()
        local evs = require("repouso_calendarstore").upcoming(plugin:icsDir(), urls, days - 1, now, labels) or {}
        evs = plugin:filterCalendars(plugin:dropSyncedEvents(evs), now)
        local d = os.date("*t", now)
        local to = os.time{ year = d.year, month = d.month, day = d.day + days, hour = 0 } - 1
        evs = plugin:withHolidays(evs, now, to)
        if due then evs = plugin:withTaskEvents(evs, now, to, now) end
        local out = {}
        for _, e in ipairs(evs) do
            if e.start and (e.finish or e.start) >= now and daysTo(e.start, now) < days then out[#out + 1] = e end
        end
        return byDay(out, now)
    end) or {}
end
--- 7.26: today's, for the Repouso card (repouso_bookshelf.lua).
function D.todayEvents(plugin, now) return events(plugin, now, 1) end

local function tasks(plugin, now)
    return cached(plugin, "tasks", now, function()
        local sel, src = plugin:taskSel(now)
        return src and (sel or {}) or { off = true }
    end) or {}
end

local function weather(plugin)
    if plugin:sectionEnabled("weather") == false then return nil end
    return require("repouso_weather").load(plugin:icsDir())
end

local function deg(v) return v and string.format("%d°", math.floor(v + 0.5)) or nil end

-- ------------------------------------------------------------- lines
local function eventRow(e, now, with_day, opts)
    local lead = e.all_day and T(e.is_task and "Prazo" or "Dia todo") or going(e, now) and T("Agora")
        or os.date("%H:%M", math.max(e.start, 0))
    if with_day and daysTo(e.start, now) > 0 then
        lead = dayName(e.start, now) .. (e.all_day and not e.is_task and "" or " " .. lead)
    end
    local note = {}
    if opts.finish and e.finish and not e.all_day and e.finish > e.start then
        note[1] = string.format(T("até %s"), os.date("%H:%M", e.finish))
    end
    if opts.place and type(e.location) == "string" and e.location:match("%S") then
        note[#note + 1] = (e.location:gsub("%s+", " "))
    end
    if opts.calendar and type(e.calendar) == "string" and e.calendar ~= "" then
        note[#note + 1] = (e.is_task or e.is_holiday) and T(e.calendar) or e.calendar
    end
    return {
        tap = Touch.event(e),
        lead = lead,
        text = (e.summary or ""):gsub("%s+", " "),
        note = #note > 0 and table.concat(note, " · ") or nil,
    }
end

local function taskRow(k, it, opts)
    local note = {}
    if opts.due then
        -- 7.26: the due date as on the Tasks page ("hoje 14:00", "atrasada · 20/12")
        if it.due then note[1] = require("repouso_mindwtr").dueLabel(it)
        elseif it.due_text then note[1] = (it.overdue and T("atrasada · ") or "") .. T(it.due_text) end
    end
    -- 7.34: overdue from another year: in a narrow card, only the date, whole (the bold says it is late)
    local due, date = note[1], it.overdue and note[1] and note[1]:match("%d+/%d+/%d%d%d%d$")
    if opts.project and type(it.project) == "string" and it.project ~= "" then note[#note + 1] = it.project end
    return {
        tap = Touch.task(it),
        lead = k .. ".",
        strong = true,
        late = opts.due and it.overdue or nil,
        text = (it.title or ""):gsub("%s+", " "),
        note = #note > 0 and table.concat(note, " · ") or nil,
        due = date and due, date = date,
    }
end

local function pickTasks(sel, scope)
    -- (in TaskNotes, next ones are those dated after today)
    local groups = scope == "focus" and { sel.focus } or scope == "today" and { sel.focus, sel.today }
        or { sel.focus, sel.today, sel.source == "tasknotes" and sel.later or sel.next }
    local out = {}
    for i = 1, 3 do for _, it in ipairs(groups[i] or {}) do out[#out + 1] = it end end
    return out
end
--- 7.16: today's tasks (focus and for today), also for the desk clock.
function D.todayTasks(plugin, now) return pickTasks(tasks(plugin, now), "today") end
--- 7.24: all of the card's, from the same source as the Tasks page; 7.26: without the groups
--- hidden in "Tarefas na página Hoje".
function D.allTasks(plugin, now)
    local sel = tasks(plugin, now)
    return pickTasks(plugin.panelTaskGroups and plugin:panelTaskGroups(sel) or sel, "all")
end

--- 7.33: the event or the task of a tapped row, in what is stored now.
function D.findEvent(plugin, id)
    for _, e in ipairs(events(plugin, os.time(), 7, true)) do if Touch.event(e) == id then return e end end
end
function D.findTask(plugin, id)
    local list, title = pickTasks(tasks(plugin, os.time()), "all"), id:match("^t:%d+:(.*)$")
    for _, it in ipairs(list) do if Touch.task(it) == id then return it end end
    -- (Mindwtr) the list was downloaded again: the same title, in another place
    for _, it in ipairs(title and list or {}) do if not it.tasknote and it.title == title then return it end end
end

-- ================================================================ Agenda
local function agendaModel(evs, E, now, opts)
    local sections, first = {}, evs[1]
    -- with height, one group per day; without it, the day goes with the time
    local by_day = E.rows >= 7 and evs[#evs] and daysTo(evs[#evs].start, now) > 0
    local cur
    for _, e in ipairs(evs) do
        local d = by_day and dayName(e.start, now) or nil
        if not cur or cur.day ~= d then
            cur = { day = d, label = d and d:upper():gsub("ã", "Ã"):gsub("á", "Á") or nil, rows = {}, align = true }
            sections[#sections + 1] = cur
        end
        cur.rows[#cur.rows + 1] = eventRow(e, now, not by_day, opts)
    end
    local m = { kicker = T("Agenda"), sections = sections, counted = true, empty = T("Nada na agenda"),
        big = "0", word = T("na agenda"), alt = T("Agenda"), line = { T("Nada na agenda") } }
    if first then
        local r = eventRow(first, now, true, {})
        local n = daysTo(first.start, now)
        m.big = first.all_day and dayName(first.start, now) or going(first, now) and T("Agora")
            or os.date("%H:%M", first.start)
        m.word, m.alt = n <= 0 and r.text or dayName(first.start, now), T("Hoje")
        -- 7.33: the minimum cell: the time and the start of the title; another day stays
        m.name, m.day = r.text, n > 0 and not first.all_day and dayName(first.start, now) or nil
        m.line = {}
        for i = 1, math.min(3, #evs) do
            local x = eventRow(evs[i], now, true, {})
            m.line[i] = x.lead .. " " .. x.text
        end
        m.more = #evs - #m.line
    end
    return m
end
-- 7.25: end time, place and calendar in a single setting
local AGENDA_MORE = details({ "finish", "place", "calendar" }, false)
local function agendaOpts(ctx)
    local o = {}
    for _, k in ipairs(AGENDA_MORE.old) do o[k] = Cards.part(ctx, AGENDA_MORE, k) end
    return o
end
D.agenda = {
    items = true,
    title = "Agenda",
    summary = "Os próximos compromissos, os feriados e as tarefas com prazo. Funciona sem rede.",
    category = "time",
    fields = {
        COUNT,
        {
            key = "days",
            label = "Dias",
            default = 3,
            values = { { 1, "só hoje" }, { 2, "hoje e amanhã" }, { 3, "3 dias" }, { 7, "7 dias" } },
        },
        AGENDA_MORE,
        tapField { { "week", "a Semana no painel" }, { "agenda", "a janela da agenda" }, PANEL },
    },
    model = function(plugin, ctx, E, now)
        return agendaModel(events(plugin, now, tonumber(Cards.opt(ctx, "days", 3)) or 3, true), E, now, agendaOpts(ctx))
    end,
    sample = function(E)
        local n = noon(os.time())
        return agendaModel({
            { start = n - 3 * 3600, summary = T("Reunião") },
            { start = n + 7200, summary = T("Biblioteca") },
            { start = n + DAY, summary = T("Almoço") },
        }, E, n - 5 * 3600, {})
    end,
    tap = function(plugin, ctx)
        local t = Cards.opt(ctx, "tap", "week")
        if t == "agenda" then return plugin:showAgendaPopup() end
        return panel(plugin, t == "week" and "week" or nil)
    end,
}

-- =============================================================== Tasks
local function tasksModel(list, E, opts, off)
    local rows = {}
    for k, it in ipairs(list) do
        rows[k] = taskRow(k, it, opts)
    end
    local m = {
        kicker = T("Tarefas"),
        big = tostring(#list),
        word = T(#list == 1 and "tarefa" or "tarefas"),
        empty = off and T("Configure as tarefas no painel do Repouso") or T("Nenhuma tarefa pendente"),
        sections = { { rows = rows } },
        line = {},
    }
    for i = 1, math.min(3, #rows) do
        m.line[i] = i .. ". " .. rows[i].text
    end
    m.more = #list - #m.line
    return m
end
D.tasks = {
    items = true,
    title = "Tarefas",
    summary = "As tarefas em foco, para hoje e as próximas, do Mindwtr ou do TaskNotes. Funciona sem rede.",
    category = "time",
    fields = {
        COUNT,
        {
            key = "scope",
            label = "Quais",
            default = "all",
            values = { { "all", "foco, hoje e próximas" }, { "today", "foco e hoje" }, { "focus", "só o foco" } },
        },
        onOff("due", "O prazo", true),
        onOff("project", "O projeto", false),
        tapField {
            { "page", "as Tarefas no painel" },
            { "window", "a janela das tarefas" },
            { "done", "marcar como feita" },
            { "new", "uma tarefa nova" },
            PANEL,
        },
    },
    model = function(plugin, ctx, E, now)
        local sel = tasks(plugin, now)
        return tasksModel(pickTasks(sel, Cards.opt(ctx, "scope", "all")), E,
            { due = Cards.opt(ctx, "due", true), project = Cards.opt(ctx, "project", false) }, sel.off)
    end,
    sample = function(E)
        return tasksModel(
            { { title = T("Devolver os livros") }, { title = T("Regar as plantas") }, { title = T("Comprar café") } },
            E,
            {}
        )
    end,
    tap = function(plugin, ctx)
        local t = Cards.opt(ctx, "tap", "page")
        if t == "new" then return plugin:runAction({ new_task = true }) end
        if t == "done" then
            local list = pickTasks(tasks(plugin, os.time()), Cards.opt(ctx, "scope", "all"))
            if #list > 0 then return D.tasks.choose(plugin, list) end
        end
        if t == "window" then return plugin:openTasks() end
        return panel(plugin, t ~= "panel" and "tasks" or nil)
    end,
}

--- 7.15: which task to mark: a wide row for each (the card's are
--- narrow for a finger). 7.22: once marked, it can be undone. 7.33.1: more tasks than rows:
--- "mais N tarefas ›" shows the next ones in the same window. `from`: the first one shown.
function D.tasks.choose(plugin, list, from)
    from = from or 1
    local UIManager, Popup = require("ui/uimanager"), require("repouso_popup")
    -- the tasks of a page: with the title and the two last rows, they fit in the height
    local page = math.min(7, math.floor(require("device").screen:getHeight() * 0.9 / Popup.touchRow()) - 3)
    page = math.max(1, page)
    -- (the row that would say "mais 1 tarefa" shows that task)
    local last = #list - from <= page and #list or from + page - 1
    local dlg
    local function mark(it)
        -- 7.26: the same "Feita ✓" as the panel, with Undo, also in TaskNotes; one that
        -- cannot be completed from here opens its window
        local done = panels().doneAction(plugin, it)
        if done then return done() end
        if it.tasknote then return panels().showTaskNote(plugin, it.tasknote, false) end
        return panels().showTaskDetails(plugin, it)
    end
    local function go(at) return function() UIManager:close(dlg); D.tasks.choose(plugin, list, at) end end
    local buttons = {}
    for i = from, last do
        local it = list[i]
        buttons[#buttons + 1] = {
            {
                text = "○  " .. ((it.title or ""):gsub("%s+", " ")),
                align = "left",
                avoid_text_truncation = false,
                callback = require("repouso_safe").wrap("cartão: marcar tarefa", function()
                    UIManager:close(dlg)
                    mark(it)
                end),
            },
        }
    end
    if last < #list then
        buttons[#buttons + 1] = { { text = string.format(T("mais %d tarefas"), #list - last) .. " ›", callback = go(last + 1) } }
    end
    local close = { text = T("Fechar"), callback = function() UIManager:close(dlg) end }
    buttons[#buttons + 1] = from > 1 and { { text = T("‹ Anteriores"), callback = go(from - page) }, close } or { close }
    dlg = Popup.dialog(plugin, { title = T("Marcar como feita"), title_align = "center", buttons = buttons })
    UIManager:show(dlg)
    return dlg
end

-- ================================================================= Weather
--- 7.33: the smallest icon of a day, 1.6 times the letter of the temperatures.
local function dayIcon(E, s) return math.ceil(E.lineH(13, false, s) * 1.35) end
local function dayTexts(E, s, r) return E.lineH(12, true, s) + 2 * E.lineH(13, false, s) + (r and E.lineH(12, false, s) or 0) end
--- The least height of the days side by side.
local function dayH(E, s) return dayTexts(E, s) + dayIcon(E, s) end
--- The days side by side: name, icon, high and low.
local function dayColumns(days, rain)
    return function(E, w, h, h_ref)
        local W = E.W
        if #days == 0 then return nil end
        local ref = E.ref
        local function texts(s, r) return dayTexts(E, s, r) end
        local col = E.measure("00%", 14, true, ref) + E.gap(16, ref)
        local n = math.min(#days, math.max(1, math.floor(w / col)))
        local small = dayIcon(E, ref)
        if n < 2 or (h_ref and texts(ref) + small > h_ref) then return nil end
        local tall_rain = rain and (not h_ref or texts(ref, true) + small <= h_ref)
        local g = W.HG:new{ align = "top" }
        local cw = math.floor(w / n)
        -- the icon takes what the numbers leave; the rest separates the lines
        local ih = math.min(E.lineH(26, true), cw - 4)
        if h then ih = math.max(8, math.min(ih, h - texts(E.s, tall_rain))) end
        if ih < dayIcon(E, E.s) - 1 then E.cuts = E.cuts + 1 end -- a larger font would take the icons' place
        local gap = 0
        if E.spread and h then
            ih = math.max(ih, math.min(math.floor(cw * 0.62), h - texts(E.s, tall_rain)))
            gap = math.max(
                0,
                math.min(E.lineH(13), math.floor((h - texts(E.s, tall_rain) - ih) / (tall_rain and 4 or 3)))
            )
        end
        for i = 1, n do
            local d = days[i]
            local c = W.VG:new{ align = "center", E.text(d.day, 12, E.muted, true, cw) }
            local function add(x) if gap > 0 then c[#c + 1] = W.VS:new{ width = gap } end c[#c + 1] = x end
            add(d.icon and E.icon(d.icon, ih) or W.VS:new{ width = ih })
            add(E.text(d.max or "–", 13, E.ink, true, cw))
            add(E.text(d.min or "–", 13, E.muted, false, cw))
            if tall_rain then add(E.text(d.rain or " ", 12, E.muted, false, cw)) end
            g[#g + 1] = W.Center:new{ dimen = W.Geom:new{ w = cw, h = c:getSize().h }, c }
        end
        return g
    end
end
local function weatherModel(cur, days, E, opts)
    local m = { kicker = opts.place, empty = T("Sem previsão guardada"), big = "–", word = T("clima"), line = {} }
    if not cur and #days == 0 then m.kicker = T("Clima"); m.line = { m.empty }; return m end
    if not cur then opts.what = "days" end
    local today = days[1] or {}
    local temp = cur and cur.temp or today.max
    m.big, m.word, m.icon = temp or "–", cur and cur.short or today.day or "", cur and cur.icon or today.icon
    m.alt = T("clima")
    m.line[1] = (temp or "") .. (cur and cur.desc and cur.desc ~= "" and " " .. cur.desc or "")
    if today.max and today.min then m.line[2] = today.max .. " / " .. today.min end
    if cur and cur.rain then m.line[3] = cur.rain end
    m.fixed = #m.line -- (parts of the same forecast: no count when one does not fit)
    if opts.what == "days" then m.icon = nil; m.kicker = m.kicker or T("Clima")
    else
        m.value = temp
        m.sub, m.sub_short = cur and cur.desc or nil, cur and cur.short or nil
        if not m.kicker then m.kicker = T("Agora") end
        if cur and temp then m.low = { temp .. ((cur.short or "") ~= "" and " · " .. cur.short or ""), temp } end
    end
    if opts.what ~= "now" then
        -- "the next days" starts today; with the current one beside it, too: the high and low
        m.extra, m.extra_h = dayColumns(days, opts.rain), dayH
        local rows = {}
        for i, d in ipairs(days) do
            rows[i] = {
                lead = d.day,
                text = (d.max or "–") .. " / " .. (d.min or "–"),
                note = opts.rain and d.rain and T("chuva") .. " " .. d.rain or nil,
            }
        end
        m.sections, m.uncounted = { { rows = rows, near = true } }, true
        if opts.what == "days" then
            m.line, m.fixed = {}, nil
            for i = 1, math.min(5, #rows) do
                m.line[i] = rows[i].lead .. " " .. rows[i].text
            end
        end
    elseif cur and cur.rain then
        m.sections = { { rows = { { text = cur.rain } } } }
    end
    if E.narrow or #days < 2 then m.extra, m.extra_h = nil, nil end
    return m
end
D.weather = {
    title = "Clima do Repouso",
    summary = "O tempo agora e os próximos dias, da previsão que o Repouso já baixou. Funciona sem rede.",
    category = "time",
    fields = {
        {
            key = "what",
            label = "Mostrar",
            default = "both",
            values = { { "both", "agora e os próximos dias" }, { "now", "só agora" }, { "days", "só os dias" } },
        },
        { key = "days", label = "Dias", default = 5, values = { { 3, "3" }, { 5, "5" }, { 7, "7" } } },
        onOff("rain", "A chance de chuva", true),
        tapField{ { "window", "a janela do clima" }, PANEL } },
    model = function(plugin, ctx, E, now)
        local data = weather(plugin)
        local We = require("repouso_weather")
        local cur, days = nil, {}
        local max = tonumber(Cards.opt(ctx, "days", E.free_h and 3 or 5)) or 5
        if data then
            local c = data.current -- (old: Weather.load already swapped it for this hour's forecast, or removed it)
            if c and c.temp then
                local okr, rain = pcall(We.rainText, data, now)
                cur = {
                    temp = deg(c.temp),
                    desc = We.describe(c.code),
                    short = We.describe(c.code, true),
                    icon = We.icon(c.code, We.isNight(data, now)),
                    rain = okr and type(rain) == "string" and rain ~= "" and rain or nil,
                }
            end
            for _, d in ipairs(data.daily or {}) do
                if d.date and daysTo(d.date, now) >= 0 and #days < max then
                    days[#days + 1] = {
                        day = daysTo(d.date, now) == 0 and T("hoje") or weekday(d.date),
                        icon = We.icon(d.code),
                        max = deg(d.tmax),
                        min = deg(d.tmin),
                        -- 7.24: low chance does not appear: "0%" alone did not say of what
                        rain = d.pop and d.pop >= 10 and string.format("%d%%", math.floor(d.pop + 0.5)) or nil,
                    }
                end
            end
        end
        return weatherModel(
            cur,
            days,
            E,
            { what = Cards.opt(ctx, "what", "both"), rain = Cards.opt(ctx, "rain", true) }
        )
    end,
    sample = function(E)
        local days = {}
        for i, d in ipairs({
            { "sol", 27, 18, 0 },
            { "parcial", 26, 17, 10 },
            { "chuva", 21, 16, 80 },
            { "nublado", 22, 15, 30 },
            { "sol", 25, 16, 0 },
        }) do
            days[i] = {
                day = i == 1 and T("hoje") or weekday(os.time() + (i - 1) * DAY),
                icon = d[1],
                max = d[2] .. "°",
                min = d[3] .. "°",
                rain = d[4] >= 10 and d[4] .. "%" or nil,
            }
        end
        return weatherModel(
            { temp = "24°", desc = T("Céu limpo"), short = T("Céu limpo"), icon = "sol" },
            days,
            E,
            { rain = true }
        )
    end,
    tap = function(plugin, ctx)
        if Cards.opt(ctx, "tap", "window") == "window" then return plugin:showWeatherPopup() end
        return panel(plugin)
    end,
}

-- ============================================================== News
local function newsModel(list, total, E, opts, now, off)
    local rows, RSS = {}, require("repouso_rss")
    for i, it in ipairs(list) do
        local note = {}
        if opts.feed and it.feed and it.feed ~= "" then note[1] = it.feed end
        if opts.age and it.time then note[#note + 1] = RSS.ago(it.time, now) end
        rows[i] = { text = it.title:gsub("%s+", " "), note = #note > 0 and table.concat(note, " · ") or nil, tap = it.tap }
    end
    local m = {
        kicker = T("Notícias"),
        big = tostring(total),
        word = T(total == 1 and "notícia" or "notícias"),
        alt = T("Notícias"),
        empty = off and T("Escolha os grupos de notícias no Repouso") or T("Nenhuma notícia nova"),
        sections = { { rows = rows, total = total, wrap = true } },
        line = {},
    }
    for i = 1, math.min(2, #rows) do
        m.line[i] = rows[i].text
    end
    m.more = total - #m.line
    return m
end
local NEWS_MORE = details({ "feed", "age" }, true) -- 7.25: where it comes from and how long ago
D.news = {
    items = true,
    title = "Notícias",
    summary = "As manchetes que o Repouso já baixou dos seus feeds. Funciona sem rede.",
    category = "fun",
    fields = {
        COUNT,
        onOff("unread", "Só as não lidas", true),
        NEWS_MORE,
        tapField { { "window", "as notícias" }, PANEL },
    },
    model = function(plugin, ctx, E, now)
        local unread = Cards.opt(ctx, "unread", true)
        local r = cached(plugin, "news" .. tostring(unread), now, function()
            local shown = panels().newsShown(plugin)
            local list = {}
            for i, it in ipairs(shown and shown.items or {}) do
                if type(it.title) == "string" and it.title:match("%S") and not (unread and it.read) then
                    list[#list + 1] = { title = it.title, feed = it.feed, time = it.time, i = i, tap = Touch.news(it) }
                end
            end
            table.sort(list, function(a, b)
                if (a.time or 0) ~= (b.time or 0) then return (a.time or 0) > (b.time or 0) end
                return a.i < b.i
            end)
            local total = #list
            for i = #list, 31, -1 do list[i] = nil end
            return { list = list, total = total }
        end) or { list = {}, total = 0 }
        return newsModel(
            r.list,
            r.total,
            E,
            { feed = Cards.part(ctx, NEWS_MORE, "feed"), age = Cards.part(ctx, NEWS_MORE, "age") },
            now,
            plugin.newsConfigured and not plugin:newsConfigured()
        )
    end,
    sample = function(E)
        return newsModel({
            { title = T("Uma manchete de exemplo, das que o Repouso já baixou"), feed = "Jornal" },
            { title = T("Outra manchete de exemplo"), feed = "Revista" },
        }, 2, E, { feed = true }, os.time())
    end,
    tap = function(plugin, ctx)
        if Cards.opt(ctx, "tap", "window") == "window" then return panels().showNews(plugin) end
        return panel(plugin)
    end,
}

-- ================================================================= Dates
--- 7.26: "Hoje", "Amanhã" or "8 dias", as on the panel.
local function inDays(n)
    return n == 0 and T("Hoje") or n == 1 and T("Amanhã") or string.format(T("%d dias"), n)
end
local function datesModel(list, now)
    local rows = {}
    for i, it in ipairs(list) do
        rows[i] = {
            lead = inDays(it.days),
            strong = true,
            text = it.title,
            note = it.days > 0 and os.date("%d/%m", noon(now) + it.days * DAY) or nil,
        }
    end
    local m = {
        kicker = T("Contagem regressiva"),
        empty = T("Nenhuma data"),
        empty_hint = T("Toque para cadastrar"),
        big = "–",
        word = T("datas"),
        line = {},
        sections = {},
    }
    local a = list[1]
    if not a then m.line = { m.empty, m.empty_hint }; return m end
    m.big = a.days == 0 and T("Hoje") or tostring(a.days)
    m.word = a.days == 0 and a.title or T(a.days == 1 and "dia" or "dias")
    -- the nearest highlighted; the others below, or beside
    m.kicker = a.title
    m.value = inDays(a.days)
    m.long, m.name = m.value, a.title
    m.sub = a.days > 0 and os.date("%d/%m", noon(now) + a.days * DAY) or nil
    -- 7.24: days before the name: in a narrow spot, it is the name that gets cut
    m.line[1] = m.value .. " · " .. a.title
    if list[2] then m.line[2] = rows[2].lead .. " · " .. list[2].title end
    m.more = #list - #m.line
    m.low = { m.line[1] }
    m.menu = 2 -- (in the start menu, with the highlight, three)
    table.remove(rows, 1)
    if #rows > 0 then m.sections = { { label = T("DEPOIS"), rows = rows } } end
    m.empty = nil
    return m
end
local function comingDates(plugin, now)
    return require("repouso_countdown").upcoming(plugin:getSetting("countdown_list"), now, 20, T)
end
D.dates = {
    title = "Contagem regressiva do Repouso",
    summary = "Quantos dias faltam para as datas cadastradas no Repouso. Funciona sem rede.",
    category = "time",
    fields = { COUNT, tapField { { "panel", "o painel" }, { "week", "a Semana no painel" } } },
    model = function(plugin, _, _, now) return datesModel(comingDates(plugin, now), now) end,
    sample = function()
        local C = require("repouso_countdown")
        local list = {}
        for i, x in ipairs({ { T("Viagem"), 8 }, { T("Aniversário"), 21 }, { T("Férias"), 40 } }) do
            list[i] = { title = x[1], days = x[2], text = x[1] .. " · " .. C.phrase(x[2], T) }
        end
        return datesModel(list, os.time())
    end,
    tap = function(plugin, ctx)
        -- 7.33: with nothing to show, straight to the window that adds a date
        if #comingDates(plugin, os.time()) == 0 then return plugin:editCountdown(nil, Cards.settle) end
        return panel(plugin, Cards.opt(ctx, "tap", "panel") == "week" and "week" or nil)
    end,
}

-- Handwritten note, Pinned note and Shortcuts: repouso_cards_notes.lua
require("repouso_cards_notes")(D, {
    COUNT = COUNT, Cards = Cards, T = T, cached = cached, onOff = onOff, panel = panel, panels = panels,
    tapField = tapField, PANEL = PANEL,
})

-- ============================================================== Repouso
D.today = {
    items = true,
    title = "Repouso",
    summary = "O dia do Repouso: clima, agenda e tarefas. Funciona sem rede.",
    category = "time",
    fields = {
        COUNT,
        -- 7.26: a single thing already has its own card (Weather, Agenda, Tasks)
        onlyOff("weather", "O clima"),
        onlyOff("agenda", "A agenda"),
        onlyOff("tasks", "As tarefas"),
        {
            key = "order",
            label = "Primeiro",
            default = "agenda",
            values = { { "agenda", "a agenda" }, { "tasks", "as tarefas" } },
        },
        tapField { { "panel", "o painel" }, { "week", "a Semana no painel" }, { "tasks", "as Tarefas no painel" } },
    },
    build = function(d, ctx, E)
        local now = os.time()
        local evs, tks =
            { label = T("AGENDA"), rows = {}, total = d.events.total, tell = true, tap = "week" },
            { label = T("TAREFAS"), rows = {}, total = d.tasks.total, tell = true, tap = "tasks" }
        if Cards.opt(ctx, "agenda", true) then
            for i, e in ipairs(d.events) do
                evs.rows[i] = { lead = e.time ~= "" and T(e.time) or T("Dia todo"), text = e.title or "", tap = e.tap }
            end
        end
        if Cards.opt(ctx, "tasks", true) then
            local taps = d.tasks.taps or {}
            for i, t in ipairs(d.tasks) do tks.rows[i] = { lead = i .. ".", strong = true, text = t, tap = taps[i] } end
        end
        local show_w = Cards.opt(ctx, "weather", true)
        local date = d.date or ""
        local m = {
            kicker = date,
            menu_each = 2, counted = true, -- 7.33.1: what neither AGENDA nor TAREFAS tells goes after the date
            value = show_w and d.temp or nil,
            value_tap = show_w and d.temp and "weather" or nil,
            sub = show_w and d.desc or nil,
            sub_short = d.short,
            icon = show_w and d.icon or nil,
            big = tostring(os.date("*t", now).day),
            word = weekday(now) .. (show_w and d.temp and " " .. d.temp or ""),
            empty = T("Nada pendente para hoje"),
            sections = Cards.opt(ctx, "order", "agenda") == "tasks" and { tks, evs } or { evs, tks },
        }
        m.kickers = { date, date:match(",%s*(.+)$") or date, os.date("%d/%m", now) }
        if m.value then -- 7.24: in a low cell, the temperature goes in the title
            m.low = {}
            for i, t in ipairs(m.kickers) do m.low[i] = t .. " · " .. m.value end
        end
        -- 7.12.1: only one thing fits in the minimum cell: the one that comes first
        local first = m.sections[1].rows[1] and m.sections[1] or nil
        if E.level == "min" then
            local on_a, on_t = Cards.opt(ctx, "agenda", true), Cards.opt(ctx, "tasks", true)
            if #tks.rows > 0 and (first == tks or not on_a) then
                local n = d.tasks.total or #tks.rows
                m.big, m.word, m.icon = tostring(n), T(n == 1 and "tarefa" or "tarefas"), nil
            elseif #evs.rows > 0 and not on_t then
                local e = d.events[1]
                m.big, m.word, m.icon =
                    e.time ~= "" and T(e.time) or tostring(d.events.total or #evs.rows),
                    e.time ~= "" and e.title or T("na agenda"),
                    nil
                m.name = e.time ~= "" and e.title or nil
            end
        end
        -- without the weather, the day is the highlight of the wide card
        if E.wide and not m.value then
            m.kicker, m.kickers, m.value, m.sub =
                date:match("^(.-),") or date, nil, date:match(",%s*(.+)$") or date, nil
        end
        -- on one line: without the weekday ("quarta-feira, 23 de dezembro")
        m.line = { date:match(",%s*(.+)$") or date }
        if m.value and show_w and d.temp then m.line[2] = d.temp end
        -- 7.12.1: in a narrow strip, the day does not take the agenda's and tasks' place
        if E.level == "line" and E.cols < 36 and #evs.rows + #tks.rows > 0 then m.line = {} end
        m.fixed = #m.line
        local more = 0
        for _, sec in ipairs(m.sections) do
            local r = sec.rows[1]
            if r then m.line[#m.line + 1] = (r.lead:gsub("%s+$", "")) .. " " .. r.text end
            if #sec.rows > 0 then more = more + (sec.total or #sec.rows) - 1 end
        end
        if #m.line == m.fixed then m.line[#m.line + 1] = m.empty; m.fixed = #m.line end
        m.more = more
        return m
    end,
    model = function(plugin, ctx, E) return D.today.build(require("repouso_bookshelf").summary(plugin), ctx, E) end,
    sample = function(E)
        return D.today.build({
            date = require("repouso_view").formatLongDate(os.time()),
            temp = "24°",
            desc = T("Parcialmente nublado"),
            icon = "parcial",
            events = { { time = "09:00", title = T("Reunião") } },
            tasks = { T("Devolver os livros") },
        }, {}, E)
    end,
    tap = function(plugin, ctx)
        local t = Cards.opt(ctx, "tap", "panel")
        return panel(plugin, t ~= "panel" and t or nil)
    end,
}

--- What a card shows, summed up in a text: changes when it needs to be
--- drawn again.
function D.signature(plugin, key)
    local now = os.time()
    if key == "today" then
        local d = require("repouso_bookshelf").summary(plugin, now)
        local out = { d.date or "", d.temp or "", tostring(d.events.total), tostring(d.tasks.total) }
        for _, e in ipairs(d.events) do out[#out + 1] = e.time .. e.title end
        for _, t in ipairs(d.tasks) do out[#out + 1] = t end
        return table.concat(out, "|")
    elseif key == "agenda" then
        local out = { os.date("%d", now) }
        for _, e in ipairs(events(plugin, now, 7, true)) do
            out[#out + 1] = table.concat({ e.start, e.finish or "", e.summary or "", tostring(e.location or ""),
                tostring(e.calendar or ""), going(e, now) and "!" or "" }, " ")
        end
        return table.concat(out, "|")
    elseif key == "tasks" then
        -- 7.26: all, also those of groups hidden in Today (the card shows them); the day: "hoje", "atrasada"
        local out = { os.date("%d", now) }
        for _, t in ipairs(pickTasks(tasks(plugin, now), "all")) do
            out[#out + 1] = table.concat({ t.title or "", tostring(t.due_text or t.due or ""), t.overdue and "!" or "",
                tostring(t.project or "") }, " ")
        end
        return table.concat(out, "|")
    elseif key == "weather" then
        local w = weather(plugin)
        return tostring(w and w.fetched_at)
            .. os.date("%d", now)
            .. (w and w.current and tostring(w.current.temp) .. " " .. tostring(w.current.code) or "")
    elseif key == "news" then
        local s = require("repouso_rss").load(plugin:icsDir())
        -- (the read list has a limit: when full, only the last changes)
        local read, groups = plugin:getSetting("news_read"), plugin:getSetting("news_groups")
        read = type(read) == "table" and read or {}
        -- 7.26: and how many there are: the period or per-feed limit changed on the panel
        -- 7.34: and the hour: "há 2 h", "ontem"
        return table.concat({ os.date("%d%H", now), tostring(s and s.fetched_at), s and s.items and #s.items or 0, #read, tostring(read[1] or ""), tostring(read[#read] or ""),
            type(groups) == "table" and table.concat(groups, ",") or "" }, "|")
    elseif key == "dates" then
        local out = { os.date("%d", now) }
        for _, it in ipairs(comingDates(plugin, now)) do out[#out + 1] = it.days .. " " .. it.title end
        return table.concat(out, "|")
    end
    return os.date("%d", now)
end

--- The cards, in menu order.
D.ORDER = { "today", "agenda", "tasks", "weather", "news", "dates", "note", "pin", "shortcuts" }

return D
