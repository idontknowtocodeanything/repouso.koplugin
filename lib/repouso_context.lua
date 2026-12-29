--[[--
Sections per mode and the assembly of each screen's data (6.1: moved out of main.lua).
Loaded by main.lua: require("repouso_context")(Dashboard, P).
]]
return function(Dashboard, P)
local CalendarStore = P.CalendarStore
local DashboardView = P.DashboardView
local Device = P.Device
local Extras = P.Extras
local Mindwtr = P.Mindwtr
local RSS = P.RSS
local T = P.T
local Weather = P.Weather
local loadSettings = P.loadSettings
local logger = P.logger
local function getCover(...) return Dashboard._getCover(...) end
local function pruneCovers(...) return Dashboard._pruneCovers(...) end
--[[ Sections per mode. The general option (show_weather etc.) enables the feature; each
     mode can hide the section: the panel (opened by you) and the sleep
     screen (Kindle locked) show different things.
     6.3: the lists "What appears on the panel / on the sleep screen" are the
     only place to turn on and off: the general option follows both (on if
     some screen shows it) and applies to all sleep screen layouts.
     `panel_only`/`lock_only`: exists on only one of the screens. ]]
Dashboard.SECTIONS = {
    { key = "weather", master = "show_weather", text = "Clima" },
    { key = "agenda", master = "show_agenda", text = "Agenda" },
    { key = "week", master = "show_week_strip", needs = { "show_agenda" }, text = "Faixa da semana", lock_off = true },
    { key = "tasks", master = "mindwtr_today_line", needs = { "show_today_line" }, text = "Tarefas do dia (Mindwtr)" },
    { key = "books", master = "show_books", text = "Livros (Lendo agora e próximas)" },
    -- 6.6.5: statistics stay on the panel; on the sleep screen, only if you turn them on
    { key = "stats", master = "show_stats", text = "Estatísticas de leitura", lock_off = true },
    {
        key = "week_goal",
        master = "show_week_goal",
        needs = { "show_stats" },
        goal = true,
        text = "Meta da semana",
        panel_off = true,
    },
    { key = "year_goal", yearly = true, text = "Meta do ano (livros)" },
    { key = "quote", master = "show_quote", text = "Grifo do dia" }, -- 7.3: glossary
    {
        key = "cards",
        master = "reading_cards",
        needs = { "show_stats" },
        text = "Cartões de leitura",
        panel_only = true,
    },
    { key = "xray", master = "lock_xray", text = "Personagens do capítulo (X-Ray)", lock_only = true },
    -- 7.7; 7.10: also on the panel
    { key = "handnote", master = "lock_handnote", text = "Nota à mão (a página mais nova)" },
    { key = "almanac", text = "Sol, lua, estação e feriado (no Dia)" }, -- 7.8: Day band
    {
        key = "plugins",
        master = "show_plugins_line",
        text = "Dos seus plugins",
        panel_only = true,
    },
}
Dashboard.FONT_SCALES = { small = 0.9, medium = 1, large = 1.12 }
-- 7.3: the window scale reads the setting the first time (window opened by
-- gesture, with the panel never opened); changing the font in the menu stores it again
do
    local okS, Style = pcall(require, "repouso_style")
    if okS and type(Style) == "table" then
        Style.source = function() return Dashboard.FONT_SCALES[Dashboard.getSetting(Dashboard, "font_size")] end
    end
end
-- 7.22: a task completed or postponed in the queue already leaves the lists
Mindwtr.queue = function() return Dashboard.getSetting(Dashboard, "mindwtr_queue") end
local SECTION_BY_KEY = {}
for _, s in ipairs(Dashboard.SECTIONS) do SECTION_BY_KEY[s.key] = s end
local function hiddenKey(mode) return mode == "screensaver" and "hide_on_lock" or "hide_on_panel" end

--- Is the section on in general (in its own menu, with what it needs)?
function Dashboard:sectionEnabled(key)
    local s = SECTION_BY_KEY[key]
    if not s then return false end
    if s.master and not self:getSetting(s.master) then return false end
    for _, k in ipairs(s.needs or {}) do
        if not self:getSetting(k) then return false end
    end
    if s.goal and (tonumber(self:getSetting("daily_goal_min")) or 0) <= 0 then return false end
    if s.yearly and not self:effectiveYearGoal() then return false end
    return true
end

function Dashboard:hiddenIn(mode, key, now)
    local h
    -- (7.26: in Automatic, the parts of the layout in turn)
    h = mode == "screensaver" and self._lock_over and self._lock_over.hide_on_lock
        or loadSettings():readSetting(hiddenKey(mode))
    local v
    if type(h) == "table" then v = h[key] end
    if v == true or v == false then return v end
    local s = SECTION_BY_KEY[key]
    return (s and (mode == "screensaver" and s.lock_off or mode ~= "screensaver" and s.panel_off)) and true or false
end

function Dashboard:shows(mode, key, now)
    if not self:sectionEnabled(key) or self:hiddenIn(mode, key, now) then return false end
    local s = SECTION_BY_KEY[key]
    if s and ((s.panel_only and mode == "screensaver") or (s.lock_only and mode ~= "screensaver")) then return false end
    return true
end

function Dashboard:setHiddenIn(mode, key, hidden)
    local h = {}
    for k, v in pairs(self:getSetting(hiddenKey(mode)) or {}) do h[k] = v end
    h[key] = hidden and true or false -- explicit: applies even where the default is to hide
    self:setSetting(hiddenKey(mode), h)
end

--- 6.6.8: task groups the panel (Today page) does not show.
Dashboard.TASK_GROUPS = {
    { key = "focus", text = "Foco" }, { key = "today", text = "Para hoje" },
    { key = "inbox", text = "Caixa de entrada" }, { key = "next", text = "Próximas ações" },
    { key = "later", text = "Próximos prazos" },
}
function Dashboard:panelTaskGroupShown(key)
    local h = self:getSetting("panel_task_groups_hidden")
    return not (type(h) == "table" and h[key])
end
function Dashboard:setPanelTaskGroupShown(key, on)
    local h = {}
    for k, v in pairs(self:getSetting("panel_task_groups_hidden") or {}) do h[k] = v end
    h[key] = (not on) and true or nil
    self:setSetting("panel_task_groups_hidden", next(h) and h or nil)
end
--- Copy of the selection without the groups hidden on the panel (the original stays intact).
function Dashboard:panelTaskGroups(sel)
    -- (the groups in Settings are Mindwtr's)
    if type(sel) ~= "table" or sel.source == "tasknotes" then return sel end
    local h = self:getSetting("panel_task_groups_hidden")
    if type(h) ~= "table" or next(h) == nil then return sel end
    local out = {}
    for k, v in pairs(sel) do out[k] = h[k] and {} or v end
    return out
end

--- 7.11: today and tomorrow for the desk clock: calendars and tasks with a time,
--- from what is already stored (no network), as on the panel.
function Dashboard:standEvents(now)
    local urls, labels = self:calendarUrls()
    local events = self:dropSyncedEvents(CalendarStore.upcoming(self:icsDir(), urls, 1, now, labels))
    return self:withTaskEvents(self:filterCalendars(events, now), now, CalendarStore.horizon(now, 1), now)
end

function Dashboard:buildContext(mode)
    local now = os.time()
    local dir = self:icsDir()
    local urls, labels = self:calendarUrls()
    local days = self:getSetting("days_ahead")

    local show_agenda = self:shows(mode, "agenda", now)
    local events = {}
    local hint
    if show_agenda then
        local ok, res = pcall(CalendarStore.upcoming, dir, urls, days, now, labels)
        if ok then events = self:dropSyncedEvents(res) else logger.warn("Repouso: calendário:", res) end
        events = self:filterCalendars(events, now)
        if #events == 0 and not CalendarStore.hasSources(dir, urls) then
            -- 7.3: the path comes from the paths table (repouso_menu.lua)
            hint = string.format(T("Nenhum calendário ainda. Ligue um em %s."), Dashboard.menuPath("calendar"))
        end
    end

    -- 5.7: panel with tasks featured (only with a task source)
    local task_focus = mode == "standby" and self:getSetting("panel_focus") == "tasks"
        and self:shows(mode, "tasks", now) and self:tasksSource() ~= nil
    local task_sel_cache
    local function taskSelection()
        if task_sel_cache ~= nil then return task_sel_cache or nil end
        task_sel_cache = false
        local sl, src = self:taskSel(now, true)
        if not sl or sl.missing then return nil end
        if src == "tasknotes" then task_sel_cache = sl; return sl end -- already comes with the dates
        -- protected: a strange task file does not bring down the panel
        local oks, sel = pcall(function()
            for _, group in ipairs({
                sl.focus or {},
                sl.today or {},
                sl.inbox or {},
                sl.next or {},
                sl.later or {},
                sl.waiting or {},
            }) do
                for _, it in ipairs(group) do
                    local okd, d = pcall(Mindwtr.dueLabel, it, now)
                    it.due_text = okd and d or nil
                end
            end
            for _, it in ipairs(sl.upcoming or {}) do
                it.due_text = "→ " .. require("repouso_view").dayLabel(it.start_ts, now)
            end
            return sl
        end)
        if not (oks and type(sel) == "table") then
            if not oks then logger.warn("Repouso: tarefas do painel:", sel) end
            return nil
        end
        task_sel_cache = mode == "standby" and self:panelTaskGroups(sel) or sel
        return task_sel_cache
    end
    -- agenda: today's summary, reminder and "today only" on the sleep screen
    local today_line, today_event, tasks_line, tasks_late, reminder, agenda_scale
    local checklist_line, checklist_task, checklist_short, checklist_step, side_tasks
    if show_agenda and #events > 0 then
        if self:getSetting("show_today_line") then today_line, today_event = Extras.Agenda.todayLine(events, now) end
        if mode == "standby" then
            reminder = Extras.Agenda.reminder(events, now, self:getSetting("reminder_min"))
        end
    end
    -- holidays and due tasks enter the agenda after the summary (they do not count as events)
    if show_agenda then
        local to = CalendarStore.horizon(now, days)
        events = self:withHolidays(events, now, to)
        events = self:withTaskEvents(events, now, to, now)
        -- Mindwtr task with a time: the same reminder as events
        if mode == "standby" and not reminder and self:getSetting("task_reminder") then
            local tasks_only = {}
            for _, e in ipairs(events) do if e.is_task and not e.all_day then tasks_only[#tasks_only + 1] = e end end
            local okr, _, tev = pcall(Extras.Agenda.reminder, tasks_only, now, self:getSetting("reminder_min"))
            if okr and tev then
                reminder = string.format(
                    T("Em %d min · Tarefa: %s"),
                    math.max(1, math.ceil((tev.start - now) / 60)),
                    tev.summary or ""
                )
            end
        end
    end
    local week_strip = (show_agenda and self:shows(mode, "week", now)) and (function()
        local ok, ws = pcall(DashboardView.weekStrip, events, now)
        return ok and ws or nil
    end)() or nil
    if show_agenda and #events > 0 then
        if mode == "screensaver" and self:getSetting("screensaver_today_only") then
            events = Extras.Agenda.today(events, now)
            agenda_scale = 1.2
        end
    end
    -- tasks in today's summary (only reads the cache; no network here)
    if self:getSetting("show_today_line") and self:shows(mode, "tasks", now) and self:tasksSource() then
        local sel, src, fetched = self:taskSel(now)
        -- its own line, shaped as a button: tapping opens the tasks window
        local okl, tline, late = pcall(Mindwtr.todayText, sel)
        if okl then tasks_line, tasks_late = tline, late end
        -- beside the weather, below the clock: today's tasks by name
        -- 7.0.2: on the sleep screen, that of its mode
        local side = self:getSetting("side_tasks")
        if mode == "screensaver" and self:getSetting("lock_side_tasks") ~= nil then
            side = self:getSetting("lock_side_tasks")
        end
        if sel and side ~= false and not task_focus then
            if mode == "standby" then sel = self:panelTaskGroups(sel) end
            side_tasks = {}
            local seen = {}
            for k, grp in ipairs(Dashboard.taskGroups(sel)) do
                -- 7.28: how many are today's (the first ones) and their total, for the sleep screen
                if k == 3 then side_tasks.today, side_tasks.count = #side_tasks, sel.count_today end
                for _, it in ipairs(grp) do
                    if #side_tasks >= 6 then break end
                    if not seen[it.order or it] then
                        seen[it.order or it] = true
                        side_tasks[#side_tasks + 1] = it
                    end
                end
            end
            if #side_tasks == 0 then side_tasks = nil end
        end
        if tasks_line and src == "mindwtr" and self:getSetting("mindwtr_checklist_line") then
            local okc, line, item, short, step = pcall(Mindwtr.checklistLine, dir, sel, fetched)
            if okc then checklist_line, checklist_task, checklist_short, checklist_step = line, item, short, step end
        end
        -- featured tasks: the list is already in the middle of the panel
        if task_focus then tasks_line, tasks_late = nil, nil end
    end

    -- 5.7: Reading layout: the current book and statistics even with these
    -- sections hidden on the sleep screen (they are the layout's subject)
    -- 7.0.4: on the panel, Cover, Almanac and Calm use their layout on the Today page
    local lock_tpl = mode == "screensaver" and self:lockTemplate(now) or nil
    if mode == "standby" then lock_tpl = self:panelTemplate(now) end
    local reading_tpl = lock_tpl == "reading"
    local current, exclude = self:currentAndExclude()
    local plugins_book = current
    local plugins_short, plugins_action
    local books = {}
    local show_books = self:shows(mode, "books")
    if show_books then
        -- on the sleep screen does not recompute (slow): uses the last list
        books = self:suggestions(mode == "screensaver", exclude)
    elseif not reading_tpl then
        current = nil
    end
    pruneCovers(books, current, self.ui and self.ui.document and self.ui.document.file)

    local stats
    -- 6.3: the sleep screen list also applies to the Reading layout
    local show_stats = self:shows(mode, "stats")
    if show_stats then
        local opts = self:statsOpts(mode, current)
        local key = tostring(opts.md5) .. ":" .. tostring(opts.page) .. ":" .. tostring(opts.cards)
        local cache = self._stats_cache
        if cache and cache.key == key and os.time() - cache.at < 120 then
            stats = cache.stats
        else
            local oks, st = pcall(Extras.Stats.get, opts)
            if oks then stats = st end
            -- the memory-only result (light lock) is no good for the panel
            if not opts.cache_only then self._stats_cache = { key = key, at = os.time(), stats = stats } end
        end
        if current and stats and stats.left_secs then
            local dur = Extras.Stats.formatDuration(stats.left_secs)
            current.left_text = string.format(T("faltam ~%s"), dur)
            -- 6.0.3: the calculation, for the book window (long press)
            Dashboard._pace_info = { file = current.file, left_secs = stats.left_secs, page_secs = stats.page_secs }
        end
        -- 6.0.2: the book's reading time and days, counted as in SimpleUI
        if current and stats and (tonumber(stats.book_secs) or 0) >= 60 then
            local bd = tonumber(stats.book_days) or 0
            current.read_text = string.format(T("%s lidos"), Extras.Stats.formatDuration(stats.book_secs))
                .. (bd > 0 and (" · " .. (bd == 1 and T("em 1 dia") or string.format(T("em %d dias"), bd))) or "")
        end
    end

    -- 6.0.2: the chapter the reader is in (the space beside the cover)
    if current and current.page and self:isReading(mode == "screensaver") then
        local okc, title, left, num = pcall(self.chapterInfo, self, current.page)
        if okc and title then
            current.chapter_text, current.chapter_left, current.chapter_num = title, left, num
            Dashboard._chapter_memo =
                { file = current.file, page = current.page, title = title, left = left, num = num }
        end
    end
    -- 6.6.6: outside the book, the chapter and last highlight saved while reading
    if current then
        pcall(Dashboard.applyReadingMemo, current)
        if not self:shows(mode, "quote") then current.last_highlight = nil end
    end

    local quote
    if self:shows(mode, "quote") or lock_tpl == "quote" then
        local okq, q = pcall(self.todayQuote, self, false, now, mode == "screensaver")
        if okq then quote = q end
    end


    local travel = self:getSetting("travel_mode")
    local show_weather = self:shows(mode, "weather", now) and not travel
    -- 6.3: the Almanac's sunrise and sunset come from the forecast: it is read
    -- even with the weather off the sleep screen (the weather line is not)
    local tpl_weather = (lock_tpl == "almanac" or lock_tpl == "sheet" and self:shows(mode, "almanac", now))
            and not travel
            and self:sectionEnabled("weather")
            and self:getSetting("almanac_sun") ~= false
        or false
    local weather, weather_hint
    -- 7.4: on the panel, layout without the weather block: a short line in the date
    local inline_weather = mode == "standby" and not show_weather and not travel and self:sectionEnabled("weather")
        and self:getSetting("weather_lat") and self:getSetting("weather_inline") ~= false
    local weather_inline
    if inline_weather then
        local okw, w = pcall(Weather.load, dir)
        local cur = okw and type(w) == "table" and w.current
        if type(cur) == "table" and cur.temp then
            local okd, desc = pcall(Weather.describe, cur.code, true)
            weather_inline = string.format("%d°", math.floor(cur.temp + 0.5))
                .. ((okd and desc and desc ~= "") and (" · " .. desc) or "")
        end
    end
    if show_weather or tpl_weather then
        if not self:getSetting("weather_lat") then
            weather_hint = string.format(T("Defina a cidade em %s."), Dashboard.menuPath("city"))
        else
            local okw, w = pcall(Weather.load, dir)
            weather = okw and w or nil
        end
    end
    local lock_slow_flag
    local xray_people, xray_where
    do
        local ok, l, w = pcall(self.xrayPeopleFor, self, mode, lock_tpl)
        if ok and l then xray_people, xray_where = l, w end
    end
    -- 6.6: outside a book, the characters' space (Reading and Almanac)
    -- shows the next suggested reads (the list is already in memory)
    local aside
    if not xray_people and mode == "screensaver" and (lock_tpl == "reading" or lock_tpl == "almanac")
        and not self:isReading(true) and self:shows("screensaver", "xray") then
        local oka, list = pcall(function()
            local src = (#books > 0) and books or self:suggestions(true, exclude)
            local out = {}
            for _, b in ipairs(type(src) == "table" and src or {}) do
                if type(b) == "table" and b.title and b.file ~= (current and current.file) then
                    out[#out + 1] = { name = tostring(b.title), desc = b.author_text, file = b.file }
                    if #out >= 3 then break end
                end
            end
            return out
        end)
        if oka and type(list) == "table" and #list > 0 then aside = { label = "PRÓXIMAS LEITURAS", list = list } end
    end
    local weather_alert = weather and (function()
        local ok, a = pcall(self.weatherAlert, self, weather, now)
        return ok and a or nil
    end)()

    local fresh_text, fresh_at
    if mode == "standby" then
        local okf, txt, at = pcall(self.freshText, self, now)
        if okf then fresh_text, fresh_at = txt, at end
    end
    local ctx = {
        mode = mode,
        now = now,
        show_weather = show_weather,
        weather_inline = weather_inline,
        travel_mode = travel,
        week_strip = week_strip,
        -- 5.7.2: panel with tasks featured: without the "Week" bar (it is reading)
        week_goal = self:shows(mode, "week_goal", now) and not task_focus and (function()
            local ok, wg = pcall(self.weekGoal, self, now); return ok and wg or nil end)() or nil,
        year_goal = self:shows(mode, "year_goal", now) and (function()
            local ok, yg = pcall(self.yearGoal, self, now, mode ~= "screensaver")
            return ok and yg or nil
        end)() or nil,
        lock_text = mode == "standby" and (function()
            local ok, t, slow = pcall(self.lockText, self)
            if ok and t then lock_slow_flag = slow; return t end
        end)() or nil,
        lock_slow = lock_slow_flag, -- (the table fields are evaluated in order)
        weather = weather,
        -- 6.6.6: the next hours (temperature and rain) beside the cover
        reading_tonight = (reading_tpl and weather) and (function()
            local ok, label, txt = pcall(Weather.tonightText, weather, now)
            return ok and label and { label = label, text = txt } or nil end)() or nil,
        weather_hint = weather_hint,
        weather_alert = weather_alert,
        weather_city = self:getSetting("weather_city"),
        forecast_days = self:getSetting("forecast_days"),
        show_agenda = show_agenda,
        -- panel without agenda (hidden on the panel): tasks take the middle
        fill_tasks = (mode == "standby" and not show_agenda and not task_focus)
            and self:shows(mode, "tasks", now) and taskSelection() or nil,
        task_focus = task_focus and taskSelection() or nil,
        task_groups_filtered = (
            mode == "standby" and self:tasksSource() ~= "tasknotes" and next(self:getSetting("panel_task_groups_hidden") or {}) ~= nil
        ) or nil,
        show_books = show_books,
        section_order = (mode == "screensaver" and self:getSetting("lock_section_order") ~= "same")
            and self:getSetting("lock_section_order") or self:getSetting("section_order"),
        events = events,
        calendar_empty_hint = hint,
        menu_path = Dashboard.menuPath, -- 7.3: on-screen hints quote the setting's path
        calendar_tags = self:getSetting("show_calendar_tags") and (CalendarStore.calendar_count or 0) > 1,
        days_ahead = days,
        max_events = self:getSetting("max_events"),
        show_location = self:getSetting("show_location"),
        books = books,
        current_book = current,
        stats = stats,
        reading_cards = (mode == "standby" and show_stats and stats and self:shows(mode, "cards")
            and not task_focus) and true or nil,
        weather_graph = self:getSetting("weather_graph") and true or nil,
        quote = quote,
        quote_lines = math.max(2, math.min(4, math.floor(tonumber(self:getSetting("quote_lines")) or 4))),
        quote_show_book = self:getSetting("quote_show_book") ~= false,
        xray_people = xray_people,
        -- 7.7: the newest handwritten note (already in memory; at lock, no disk)
        -- 7.10: on the panel too (awake: the image is made here, if the page changed)
        handnote = (lock_tpl == "handnote" or self:shows(mode, "handnote", now)) and Dashboard.lockHandnote and (
            function()
                if mode == "screensaver" then return Dashboard.lockHandnote() end
                local ok, hn = pcall(self.panelHandnote, self)
                return ok and hn or nil
        end)() or nil,
        xray_where = xray_where,
        aside = aside,
        -- 6.6.5: on the panel, the week's reading as bars (instead of the cards)
        reading_week = (reading_tpl or (mode == "standby" and self:getSetting("panel_stats_style") ~= "cards"))
            and stats and Dashboard.weekFromStats(stats, now) or nil,
        cards_style = self:getSetting("panel_stats_style") == "cards" and "cards" or "bars",
        dark = self:isDarkRender(),
        settings_rev = Dashboard.settings_rev or 0,
        -- 5.8: tight memory at lock does not remove covers: only the ones already
        -- prepared go in there (nothing is decoded), and shrinking one of them needs little
        -- with low memory, only the sleep screen, and only with covers already ready
        show_covers = self:getSetting("show_covers") and (mode == "screensaver" or not Dashboard.low_memory),
        continue_reading = mode == "standby" and not self:isReading() or nil,
        -- 6.6.6: in the Reading layout (outside Time to read), tomorrow's first
        -- appointment goes beside the cover, at any time
        tomorrow_text = (mode == "screensaver" and self:sectionEnabled("agenda")
            and ((self:getSetting("show_tomorrow") and self:eveningLock(now)) or reading_tpl))
            and (function()
            local ok, t = pcall(self.tomorrowText, self, now); return ok and t or nil end)() or nil,
        battery_days = (mode == "screensaver" and self:getSetting("show_battery_days")) and (function()
            local ok, n = pcall(function()
                return Dashboard.batteryDays(self:getSetting("battery_log"), Device:getPowerDevice():getCapacity())
            end)
            return ok and n or nil end)() or nil,
        fresh_text = fresh_text,
        fresh_at = fresh_at, -- 7.32: when it is from (the weather block does not repeat the time)
        getCover = getCover,
        show_battery = self:getSetting("show_battery"),
        show_icons = self:getSetting("show_icons"),
        today_line = today_line,
        today_event = today_event,
        tasks_line = tasks_line,
        -- 6.5: "From your plugins" (panel only; never reads anything at lock)
        plugins_line = (mode == "standby" and self:shows(mode, "plugins", now)) and (function()
            local ok, line, short = pcall(function()
                local Plugins = require("repouso_plugins")
                local data = Plugins.summary(self, plugins_book, now)
                -- 7.24: the TaskNotes ones are already on the tasks line (or list)
                if (tasks_line or task_focus) and self:tasksSource() == "tasknotes" then
                    data = setmetatable({ tasknotes = false }, { __index = data })
                end
                local oka, act = pcall(Plugins.lineAction, self, data)
                plugins_action = oka and act or nil
                return Plugins.line(data), Plugins.line(data, true)
            end)
            if not ok then logger.warn("Repouso: dos seus plugins:", line) end
            plugins_short = ok and short or nil
            return ok and line or nil
        end)() or nil,
        side_tasks = side_tasks,
        -- 7.0.2: the settings of the Week and Tasks pages
        week_page_strip = self:getSetting("week_page_strip") ~= false,
        tasks_page_projects = self:getSetting("tasks_page_projects") ~= false,
        -- battery saving: the panel clock advances every 5 minutes (noted below the date)
        clock_approx = (mode == "standby" and self:batterySaverOn()) or nil,
        footer_lift = tonumber(self:getSetting("footer_lift")) or 0,
        footer_gap = tonumber(self:getSetting("footer_gap")) or 1,
        checklist_line = checklist_line,
        checklist_task = checklist_task,
        checklist_short = checklist_short,
        checklist_step = checklist_step,
        tasks_late = tasks_late,
        stale_text = (function() local ok, t = pcall(self.staleText, self, now); return ok and t or nil end)(),
        update_text = (mode == "standby" and self:getSetting("update_check")) and (function()
            local ok, v = pcall(self.pendingUpdate, self)
            return ok and v and ("nova versão " .. v) or nil
        end)() or nil,
        reminder = reminder,
        agenda_scale = agenda_scale or (task_focus and 1.1) or nil,
        daily_goal_min = show_stats and self:getSetting("daily_goal_min") or 0,
        clock_size = self:getSetting("clock_size"),
        font_scale = Dashboard.FONT_SCALES[self:getSetting("font_size")] or 1,
        template = lock_tpl,
        -- 7.3: the lock time stays only in the footer ("Bloqueado às 21:47 · …")
        lock_hint = (mode == "screensaver" and self:getSetting("lock_hint") ~= false)
            and Dashboard.unlockHint(now, self:getSetting("locked_clock")) or nil,
        -- on the open panel, the current time (not "locked at")
        locked_clock = mode == "standby" and "clock" or self:getSetting("locked_clock"),
        clock_bold = self:getSetting("clock_bold"),
        -- 7.6.0: Folha: numbered tasks (from the Mindwtr cache, like today's summary)
        sheet_tasks = lock_tpl == "sheet"
                and self:shows(mode, "tasks", now)
                and (function()
                    local sl, src = self:taskSel(now)
                    if not sl then return nil end
                    local out, total = {}, 0
                    -- 7.10: up to 12, and each group with its name (not everything is "For today")
                    for k, grp in ipairs(Dashboard.taskGroups(sl)) do
                        for _, it in ipairs(grp) do
                            total = total + 1
                            if #out < 12 then
                                out[#out + 1] = it
                                out.group = out.group or {}
                                out.group[#out] = k > 3 and "Caixa de entrada"
                                    or k > 2 and (src == "tasknotes" and "Próximas datas" or "Próximas ações")
                                    or "Para hoje"
                            end
                        end
                    end
                    out.total = total -- 7.8: for the "+N"
                    return #out > 0 and out or nil
        end)() or nil,
        -- 7.6.0: clock style
        clock_style = self:getSetting("clock_style"),
        -- 7.8: the Day bands that come from enabled sections (the book; the highlight comes in ctx.quote)
        -- 7.9: the open book, on one line, in sleep screen layouts without a cover
        open_book = mode == "screensaver" and self:getSetting("lock_open_book") ~= false and plugins_book or nil,
        sheet_book = lock_tpl == "sheet" and self:shows(mode, "books", now) and not (mode == "standby" and (
            Dashboard.MODE_BY_KEY.sheet or {}
        ).panel_no_book_band) and current or nil,
        countdowns = self:getSetting("countdown_show") ~= false
                and (function() -- 7.6.5: computed on the spot, no disk
                    local okc, list = pcall(
                        function()
                            return require("repouso_countdown").upcoming(
                                self:getSetting("countdown_list"),
                                now,
                                3,
                                require("repouso_i18n").T
                            )
                        end
                    )
            return okc and #list > 0 and list or nil
        end)()
    or nil,
month = {
    week_start = self:getSetting("month_week_start"),
    week_numbers = self:getSetting("month_week_numbers"),
},
        -- 6.2: options of the sleep screen layouts
        agenda_focus = (mode == "screensaver" and self:getSetting("lock_agenda_focus")) and true or nil,
        -- 6.3: the weather on the sleep screen shows in all layouts, in each
        -- one's format (in the simple ones, a discreet line)
        weather_line = (show_weather and Dashboard.WEATHER_LINE_TPL[lock_tpl]) and true or nil,
        -- 7.0.5: news headlines in the Almanac (option; at lock, from memory only)
        news_headlines = ((lock_tpl == "almanac" or lock_tpl == "sheet" and self:shows(mode, "almanac", now))
            and self:getSetting("almanac_news") ~= false
            and self:newsConfigured()) and (function()
            local want = {}
            for _, t in
                ipairs(
                    type(self:getSetting("news_groups")) == "table" and self:getSetting("news_groups")
                        or {}
                )
            do
                want[t] = true
            end
            local okh, h =
                pcall(RSS.headlines, self:icsDir(), want, 3, require("repouso_safe").locking == true)
            if okh then return h end
            logger.warn("Repouso: manchetes:", h)
        end)() or nil,
        almanac = (lock_tpl == "almanac" or lock_tpl == "sheet" and self:shows(mode, "almanac", now)) and (function()
            local ok, a = pcall(self.almanacOptions, self, now, events, show_weather, mode)
            if ok then return a end
            logger.warn("Repouso: almanaque:", a)
        end)() or nil,
    }
    ctx.plugins_short = plugins_short -- 6.5: computed together with plugins_line
    ctx.plugins_action = plugins_action
    return ctx
end

--- 6.2: layouts that can get the discreet weather line.
Dashboard.WEATHER_LINE_TPL = { reading = true, cover = true, minimal = true, quote = true }

--- 6.2: what the Almanac shows, and the next holiday (today or within the
--- next 60 days): the agenda's (includes feriados.txt) or the computed one.
--- Arithmetic only: no disk or network.
function Dashboard:almanacOptions(now, events, with_weather, mode)
    mode = mode or "screensaver"
    local function on(key) return self:getSetting(key) ~= false end
    -- 6.3: weather, agenda, highlight, books and characters follow the sleep
    -- screen list; here, only what belongs to the Almanac (sun, season and holiday)
    local a = {
        weather = with_weather and true or false,
        sun = on("almanac_sun"),
        moon = on("almanac_moon"),
        -- 6.6: season of the year (instead of the moon), by the weather city's hemisphere
        season = on("almanac_season") and tonumber(self:getSetting("weather_lat")) ~= nil,
        south = (tonumber(self:getSetting("weather_lat")) or 0) < 0,
        agenda = self:shows(mode, "agenda", now),
        quote = true,
        cover = self:shows(mode, "books", now),
    }
    if on("almanac_holiday") and self:getSetting("show_holidays") then
        local t = os.date("*t", now)
        local sod = os.time{ year = t.year, month = t.month, day = t.day, hour = 0 }
        local best
        for _, e in ipairs(events or {}) do
            if e.is_holiday and e.start and e.start >= sod and (not best or e.start < best.start) then
                best = { name = e.summary, start = e.start }
            end
        end
        local okh, Holidays = pcall(require, "repouso_holidays")
        if okh and Holidays then
            local okl, list =
                pcall(Holidays.between, sod, sod + 60 * 86400,
                    { state = self:getSetting("holiday_state"), custom = Holidays.loadCustom(self:icsDir()) })
            for _, h in ipairs(okl and list or {}) do
                if h.start >= sod and (not best or h.start < best.start) then
                    best = { name = h.summary, start = h.start }
                end
            end
        end
        if best then
            local bt = os.date("*t", best.start)
            local bday = os.time{ year = bt.year, month = bt.month, day = bt.day, hour = 12 }
            best.days = math.floor((bday - (sod + 12 * 3600)) / 86400 + 0.5)
            a.holiday = best
        end
    end
    return a
end

--- 5.7: the week's bars from the stored statistics
--- (week_secs, the last is today), without opening the database. nil without the 7 days.
function Dashboard.weekFromStats(stats, now)
    local w = stats and stats.week_secs
    if type(w) ~= "table" or #w ~= 7 then return nil end
    local t = os.date("*t", now or os.time())
    t.hour, t.min, t.sec = 12, 0, 0
    local noon = os.time(t)
    local res = { days = {}, total = 0, best = 0 }
    for i = 1, 7 do
        local secs = tonumber(w[i]) or 0
        local d = os.date("*t", noon - (7 - i) * 86400)
        d.hour, d.min, d.sec = 0, 0, 0
        res.days[i] = { day = os.time(d), secs = secs }
        res.total = res.total + secs
        if secs > res.best then res.best = secs end
    end
    return res
end


--- Data only for the panel's Week, Tasks, Notes and News pages.
function Dashboard:pageData(ctx, page, now)
    if page == "week" then
        local events = {}
        if self:sectionEnabled("agenda") then
            local urls, labels = self:calendarUrls()
            local ok, res = pcall(CalendarStore.upcoming, self:icsDir(), urls, 14, now, labels)
            if ok then events = self:dropSyncedEvents(res) end
            events = self:filterCalendars(events, now)
            events = self:withHolidays(events, now, now + 14 * 86400)
            events = self:withTaskEvents(events, now, now + 14 * 86400, now)
        end
        ctx.events = events
        -- 6.0.1: the week's reading is left for the sleep screen (Reading
        -- layout); the panel's Week page is agenda only
    elseif page == "tasks" then
        -- 7.0.3: tasks come from Mindwtr or TaskNotes (Obsidian): the one
        -- chosen in the page's Settings; with no choice, Mindwtr if
        -- configured, otherwise TaskNotes
        local sel, src = self:taskSel(now, true)
        ctx.has_vault = (self:getSetting("obsidian_vault") or "") ~= "" or nil
        if src == "tasknotes" then
            ctx.task_list = sel
            ctx.task_source = "tasknotes"
        elseif src == "mindwtr" then
            sel = sel or { focus = {}, today = {}, next = {}, inbox = {} }
            for _, group in ipairs({
                sel.focus,
                sel.today,
                sel.inbox or {},
                sel.next,
                sel.later or {},
                sel.waiting or {},
            }) do
                for _, it in ipairs(group) do
                    it.due_text = Mindwtr.dueLabel(it, now)
                end
            end
            -- 7.5.5: upcoming: the day it starts ("→ Tomorrow · 14:00")
            pcall(function()
                local when = require("repouso_panels").whenLabel
                for _, it in ipairs(sel.upcoming or {}) do
                    it.due_text = "→ " .. when(it.start_ts, it.start_has_time, now)
                end
            end)
            -- 6.0.2: + New without Wi-Fi already appears in the Inbox
            local okq, queued = pcall(function() return require("repouso_panels").pendingInbox(self) end)
            if okq and queued and #queued > 0 then
                sel.inbox = sel.inbox or {}
                for i = #queued, 1, -1 do
                    queued[i].due_text = T("esperando o Wi-Fi")
                    table.insert(sel.inbox, 1, queued[i])
                end
            end
            local okp, projects = pcall(Mindwtr.loadProjects, self:icsDir())
            sel.projects = {}
            for _, pr in ipairs(okp and projects or {}) do
                if (pr.open or 0) > 0 or (pr.total or 0) > (pr.done or 0) then sel.projects[#sel.projects + 1] = pr end
            end
            ctx.task_list = sel
        end
    elseif page == "notes" then
        -- 6.6.1: the Obsidian notes and the other plugins
        ctx.notes = require("repouso_vaultnotes").pageData(self, now)
    elseif page == "news" then
        local data = RSS.load(self:icsDir())
        local want = {}
        for _, t in
            ipairs(type(self:getSetting("news_groups")) == "table" and self:getSetting("news_groups") or {})
        do
            want[t] = true
        end
        local list = {}
        local okr, read = pcall(function() return require("repouso_panels").newsReadSet(self) end)
        read = okr and read or {}
        local unread = 0
        for _, it in ipairs(data and data.items or {}) do
            if want[it.group] then
                it.read = read[RSS.newsKey(it)] or nil
                if not it.read then unread = unread + 1 end
                if #list < 30 then
                    local when = it.time
                            and (it.time > now - 86400 and RSS.ago(it.time, now) or os.date("%d/%m", it.time))
                        or nil
                    it.meta = (it.feed or "") .. (when and (" · " .. when) or "")
                    list[#list + 1] = it
                end
            end
        end
        ctx.news_items = list
        -- 6.4: "3 new · updated 21:10", discreet at the top of the page
        if #list > 0 then
            local bits = { unread == 0 and T("todas lidas") or unread == 1 and T("1 nova")
                or string.format(T("%d novas"), unread) }
            local upd = require("repouso_popup").updatedText(data.fetched_at, now)
            -- 7.25: the same time is already at the top of the screen
            local on_top = upd == ctx.fresh_text and not (ctx.stale_text or ctx.update_text or ctx.lock_text)
            if upd and not on_top then bits[#bits + 1] = upd end
            ctx.news_status = table.concat(bits, " · ")
        end
        if #list == 0 then
            local okg, groups = pcall(require("repouso_rss").groups, self:icsDir())
            if okg and #(groups or {}) == 0 then
                ctx.news_hint = require("repouso_panels").newsNoFeeds()
                ctx.news_action = { T("Adicionar endereço ›"), "news_feed" }
            elseif not self:newsConfigured() then
                ctx.news_hint = T("Escolha os grupos de feeds para ver as manchetes aqui.")
                ctx.news_action = { T("Escolher os grupos ›"), "news_groups" }
            else
                ctx.news_hint = T("Nenhuma notícia guardada ainda. Conecte o Wi-Fi e toque em Atualizar.")
                ctx.news_action = { T("Atualizar"), { news_refresh = true } }
            end
        end
    end
end

end
