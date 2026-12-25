--[[--
Seções por modo e a montagem dos dados de cada tela (6.1: saíram do main.lua).
Carregado por main.lua: require("repouso_context")(Dashboard, P).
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
--[[ Seções por modo. A opção geral (show_weather etc.) liga o recurso; cada
     modo pode esconder a seção: o painel (aberto por você) e a tela de
     descanso (Kindle bloqueado) mostram coisas diferentes.
     6.3: as listas "O que aparece no painel / na tela de descanso" são o
     único lugar de ligar e desligar: a opção geral segue as duas (ligada se
     alguma tela mostra) e vale para todos os modelos da tela de descanso.
     `panel_only`/`lock_only`: só existe numa das telas. ]]
Dashboard.SECTIONS = {
    { key = "weather", master = "show_weather", text = "Clima" },
    { key = "agenda", master = "show_agenda", text = "Agenda" },
    { key = "week", master = "show_week_strip", needs = { "show_agenda" }, text = "Faixa da semana", lock_off = true },
    { key = "tasks", master = "mindwtr_today_line", needs = { "show_today_line" }, text = "Tarefas do dia (Mindwtr)" },
    { key = "books", master = "show_books", text = "Livros (Lendo agora e próximas)" },
    -- 6.6.5: as estatísticas ficam no painel; na tela de descanso, só se você ligar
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
    { key = "quote", master = "show_quote", text = "Grifo do dia" }, -- 7.3: glossário
    {
        key = "cards",
        master = "reading_cards",
        needs = { "show_stats" },
        text = "Cartões de leitura",
        panel_only = true,
    },
    { key = "xray", master = "lock_xray", text = "Personagens do capítulo (X-Ray)", lock_only = true },
    -- 7.7; 7.10: também no painel
    { key = "handnote", master = "lock_handnote", text = "Nota à mão (a página mais nova)" },
    { key = "almanac", text = "Sol, lua, estação e feriado (no Dia)" }, -- 7.8: faixa do Dia
    {
        key = "plugins",
        master = "show_plugins_line",
        text = "Dos seus plugins",
        panel_only = true,
    },
}
Dashboard.FONT_SCALES = { small = 0.9, medium = 1, large = 1.12 }
-- 7.3: a escala das janelas lê o ajuste na primeira vez (janela aberta por
-- gesto, com o painel nunca aberto); mudar a letra no menu guarda de novo
do
    local okS, Style = pcall(require, "repouso_style")
    if okS and type(Style) == "table" then
        Style.source = function() return Dashboard.FONT_SCALES[Dashboard.getSetting(Dashboard, "font_size")] end
    end
end
-- 7.22: uma tarefa concluída ou adiada na fila já sai das listas
Mindwtr.queue = function() return Dashboard.getSetting(Dashboard, "mindwtr_queue") end
local SECTION_BY_KEY = {}
for _, s in ipairs(Dashboard.SECTIONS) do SECTION_BY_KEY[s.key] = s end
local function hiddenKey(mode) return mode == "screensaver" and "hide_on_lock" or "hide_on_panel" end

--- A seção está ligada no geral (no menu dela, com o que ela precisa)?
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
    -- (7.26: na Automática, as partes do modelo da vez)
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
    h[key] = hidden and true or false -- explícito: vale mesmo onde o padrão é esconder
    self:setSetting(hiddenKey(mode), h)
end

--- 6.6.8: grupos de tarefas que o painel (página Hoje) não mostra.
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
--- Cópia da seleção sem os grupos escondidos no painel (a original fica intacta).
function Dashboard:panelTaskGroups(sel)
    -- (os grupos dos Ajustes são os do Mindwtr)
    if type(sel) ~= "table" or sel.source == "tasknotes" then return sel end
    local h = self:getSetting("panel_task_groups_hidden")
    if type(h) ~= "table" or next(h) == nil then return sel end
    local out = {}
    for k, v in pairs(sel) do out[k] = h[k] and {} or v end
    return out
end

--- 7.11: hoje e amanhã para o relógio de mesa: calendários e tarefas com hora,
--- do que já está guardado (sem rede), como no painel.
function Dashboard:standEvents(now)
    local urls, labels = self:calendarUrls()
    local events = self:dropSyncedEvents(CalendarStore.upcoming(self:icsDir(), urls, 2, now, labels))
    return self:withTaskEvents(self:filterCalendars(events, now), now, now + 2 * 86400, now)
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
            -- 7.3: o caminho vem da tabela de caminhos (repouso_menu.lua)
            hint = "Coloque arquivos .ics em "
                .. dir
                .. " ou adicione uma URL em "
                .. Dashboard.menuPath("calendar", true)
                .. " (ou use a Configuração guiada)."
        end
    end

    -- 5.7: painel com as tarefas em destaque (só com uma fonte de tarefas)
    local task_focus = mode == "standby" and self:getSetting("panel_focus") == "tasks"
        and self:shows(mode, "tasks", now) and self:tasksSource() ~= nil
    local task_sel_cache
    local function taskSelection()
        if task_sel_cache ~= nil then return task_sel_cache or nil end
        task_sel_cache = false
        local sl, src = self:taskSel(now, true)
        if not sl or sl.missing then return nil end
        if src == "tasknotes" then task_sel_cache = sl; return sl end -- já vem com as datas
        -- protegido: um arquivo de tarefas estranho não derruba o painel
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
    -- agenda: resumo de hoje, lembrete e "só hoje" na tela de descanso
    local today_line, today_event, tasks_line, tasks_late, reminder, agenda_scale
    local checklist_line, checklist_task, checklist_short, checklist_step, side_tasks
    if show_agenda and #events > 0 then
        if self:getSetting("show_today_line") then today_line, today_event = Extras.Agenda.todayLine(events, now) end
        if mode == "standby" then
            reminder = Extras.Agenda.reminder(events, now, self:getSetting("reminder_min"))
        end
    end
    -- feriados e tarefas com prazo entram na agenda depois do resumo (não contam como eventos)
    if show_agenda then
        local to = now + (tonumber(days) or 7) * 86400
        events = self:withHolidays(events, now, to)
        events = self:withTaskEvents(events, now, to, now)
        -- tarefa do Mindwtr com hora: o mesmo lembrete dos eventos
        if mode == "standby" and not reminder and self:getSetting("task_reminder") then
            local tasks_only = {}
            for _, e in ipairs(events) do if e.is_task and not e.all_day then tasks_only[#tasks_only + 1] = e end end
            local okr, _, tev = pcall(Extras.Agenda.reminder, tasks_only, now, self:getSetting("reminder_min"))
            if okr and tev then
                reminder = string.format(
                    "Em %d min · Tarefa: %s",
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
    -- tarefas no resumo de hoje (só lê o cache; nada de rede aqui)
    if self:getSetting("show_today_line") and self:shows(mode, "tasks", now) and self:tasksSource() then
        local sel, src, fetched = self:taskSel(now)
        -- linha própria, em forma de botão: o toque abre a janela de tarefas
        local okl, tline, late = pcall(Mindwtr.todayText, sel)
        if okl then tasks_line, tasks_late = tline, late end
        -- ao lado do clima, embaixo do relógio: as tarefas de hoje pelo nome
        -- 7.0.2: na tela de descanso, o do modo dela
        local side = self:getSetting("side_tasks")
        if mode == "screensaver" and self:getSetting("lock_side_tasks") ~= nil then
            side = self:getSetting("lock_side_tasks")
        end
        if sel and side ~= false and not task_focus then
            if mode == "standby" then sel = self:panelTaskGroups(sel) end
            side_tasks = {}
            local seen = {}
            for k, grp in ipairs(Dashboard.taskGroups(sel)) do
                -- 7.28: quantas são de hoje (as primeiras) e o total delas, para a tela de descanso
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
        -- tarefas em destaque: a lista já está no meio do painel
        if task_focus then tasks_line, tasks_late = nil, nil end
    end

    -- 5.7: modelo Leitura: o livro atual e as estatísticas mesmo com essas
    -- seções escondidas na tela de descanso (são o assunto do modelo)
    -- 7.0.4: no painel, Capa, Almanaque e Calmo usam o modelo deles na página Hoje
    local lock_tpl = mode == "screensaver" and self:lockTemplate(now) or nil
    if mode == "standby" then lock_tpl = self:panelTemplate(now) end
    local reading_tpl = lock_tpl == "reading"
    local current, exclude = self:currentAndExclude()
    local plugins_book = current
    local plugins_short, plugins_action
    local books = {}
    local show_books = self:shows(mode, "books")
    if show_books then
        -- na tela de descanso não recalcula (lento): usa a última lista
        books = self:suggestions(mode == "screensaver", exclude)
    elseif not reading_tpl then
        current = nil
    end
    pruneCovers(books, current, self.ui and self.ui.document and self.ui.document.file)

    local stats
    -- 6.3: a lista da tela de descanso vale também para o modelo Leitura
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
            -- o resultado só da memória (bloqueio leve) não serve ao painel
            if not opts.cache_only then self._stats_cache = { key = key, at = os.time(), stats = stats } end
        end
        if current and stats and stats.left_secs then
            local dur = Extras.Stats.formatDuration(stats.left_secs)
            current.left_text = string.format(T("faltam ~%s"), dur)
            -- 6.0.3: a conta, para a janela do livro (toque longo)
            Dashboard._pace_info = { file = current.file, left_secs = stats.left_secs, page_secs = stats.page_secs }
        end
        -- 6.0.2: tempo e dias de leitura do livro, contados como no SimpleUI
        if current and stats and (tonumber(stats.book_secs) or 0) >= 60 then
            local bd = tonumber(stats.book_days) or 0
            current.read_text = string.format(T("%s lidos"), Extras.Stats.formatDuration(stats.book_secs))
                .. (bd > 0 and (" · " .. (bd == 1 and T("em 1 dia") or string.format(T("em %d dias"), bd))) or "")
        end
    end

    -- 6.0.2: o capítulo em que o leitor está (o espaço ao lado da capa)
    if current and current.page and self:isReading(mode == "screensaver") then
        local okc, title, left, num = pcall(self.chapterInfo, self, current.page)
        if okc and title then
            current.chapter_text, current.chapter_left, current.chapter_num = title, left, num
            Dashboard._chapter_memo =
                { file = current.file, page = current.page, title = title, left = left, num = num }
        end
    end
    -- 6.6.6: fora do livro, o capítulo e o último grifo guardados ao ler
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
    -- 6.3: o nascer e o pôr do sol do Almanaque vêm da previsão: ela é lida
    -- mesmo com o clima fora da tela de descanso (a linha do clima, não)
    local tpl_weather = (lock_tpl == "almanac" or lock_tpl == "sheet" and self:shows(mode, "almanac", now))
            and not travel
            and self:sectionEnabled("weather")
            and self:getSetting("almanac_sun") ~= false
        or false
    local weather, weather_hint
    -- 7.4: no painel, modelo sem o bloco do clima: uma linha curta na data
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
    -- 6.6: fora de um livro, o espaço dos personagens (Leitura e Almanaque)
    -- mostra as próximas leituras sugeridas (a lista já está na memória)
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

    local ctx = {
        mode = mode,
        now = now,
        show_weather = show_weather,
        weather_inline = weather_inline,
        travel_mode = travel,
        week_strip = week_strip,
        -- 5.7.2: painel com as tarefas em destaque: sem a barra "Semana" (é leitura)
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
        lock_slow = lock_slow_flag, -- (os campos da tabela são avaliados em ordem)
        weather = weather,
        -- 6.6.6: as próximas horas (temperatura e chuva) ao lado da capa
        reading_tonight = (reading_tpl and weather) and (function()
            local ok, label, txt = pcall(Weather.tonightText, weather, now)
            return ok and label and { label = label, text = txt } or nil end)() or nil,
        weather_hint = weather_hint,
        weather_alert = weather_alert,
        weather_city = self:getSetting("weather_city"),
        forecast_days = self:getSetting("forecast_days"),
        show_agenda = show_agenda,
        -- painel sem agenda (escondida no painel): as tarefas ocupam o meio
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
        menu_path = Dashboard.menuPath, -- 7.3: dicas da tela citam o caminho do ajuste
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
        -- 7.7: a nota à mão mais nova (já na memória; no bloqueio, sem disco)
        -- 7.10: no painel também (acordado: a imagem é feita aqui, se a página mudou)
        handnote = (lock_tpl == "handnote" or self:shows(mode, "handnote", now)) and Dashboard.lockHandnote and (
            function()
                if mode == "screensaver" then return Dashboard.lockHandnote() end
                local ok, hn = pcall(self.panelHandnote, self)
                return ok and hn or nil
        end)() or nil,
        xray_where = xray_where,
        aside = aside,
        -- 6.6.5: no painel, a leitura da semana em barras (no lugar dos cartões)
        reading_week = (reading_tpl or (mode == "standby" and self:getSetting("panel_stats_style") ~= "cards"))
            and stats and Dashboard.weekFromStats(stats, now) or nil,
        cards_style = self:getSetting("panel_stats_style") == "cards" and "cards" or "bars",
        dark = self:isDarkRender(),
        settings_rev = Dashboard.settings_rev or 0,
        -- 5.8: memória apertada no bloqueio não tira as capas: lá só entram as
        -- já preparadas (nada é decodificado), e reduzir uma delas pede pouco
        -- com pouca memória, só a tela de descanso, e só com capas já prontas
        show_covers = self:getSetting("show_covers") and (mode == "screensaver" or not Dashboard.low_memory),
        continue_reading = mode == "standby" and not self:isReading() or nil,
        -- 6.6.6: no modelo Leitura (fora da Hora de ler), o primeiro compromisso
        -- de amanhã vai ao lado da capa, a qualquer hora
        tomorrow_text = (mode == "screensaver" and self:sectionEnabled("agenda")
            and ((self:getSetting("show_tomorrow") and self:eveningLock(now)) or reading_tpl))
            and (function()
            local ok, t = pcall(self.tomorrowText, self, now); return ok and t or nil end)() or nil,
        battery_days = (mode == "screensaver" and self:getSetting("show_battery_days")) and (function()
            local ok, n = pcall(function()
                return Dashboard.batteryDays(self:getSetting("battery_log"), Device:getPowerDevice():getCapacity())
            end)
            return ok and n or nil end)() or nil,
        fresh_text = mode == "standby" and (function()
            local ok, t = pcall(self.freshText, self, now); return ok and t or nil end)() or nil,
        getCover = getCover,
        show_battery = self:getSetting("show_battery"),
        show_icons = self:getSetting("show_icons"),
        today_line = today_line,
        today_event = today_event,
        tasks_line = tasks_line,
        -- 6.5: "Dos seus plugins" (só no painel; nunca lê nada no bloqueio)
        plugins_line = (mode == "standby" and self:shows(mode, "plugins", now)) and (function()
            local ok, line, short = pcall(function()
                local Plugins = require("repouso_plugins")
                local data = Plugins.summary(self, plugins_book, now)
                -- 7.24: as do TaskNotes já estão na linha (ou na lista) de tarefas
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
        -- 7.0.2: os ajustes das páginas Semana e Tarefas
        week_page_strip = self:getSetting("week_page_strip") ~= false,
        tasks_page_projects = self:getSetting("tasks_page_projects") ~= false,
        -- economia de bateria: o relógio do painel anda de 5 em 5 minutos (avisado embaixo da data)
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
        -- 7.3: a hora do bloqueio fica só no rodapé ("Bloqueado às 21:47 · …")
        lock_hint = (mode == "screensaver" and self:getSetting("lock_hint") ~= false)
            and Dashboard.unlockHint(now, self:getSetting("locked_clock")) or nil,
        -- no painel aberto, a hora de agora (não "bloqueado às")
        locked_clock = mode == "standby" and "clock" or self:getSetting("locked_clock"),
        clock_bold = self:getSetting("clock_bold"),
        -- 7.6.0: Folha: as tarefas numeradas (do cache do Mindwtr, como o resumo de hoje)
        sheet_tasks = lock_tpl == "sheet"
                and self:shows(mode, "tasks", now)
                and (function()
                    local sl, src = self:taskSel(now)
                    if not sl then return nil end
                    local out, total = {}, 0
                    -- 7.10: até 12, e cada grupo com o seu nome (nem tudo é "Para hoje")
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
                    out.total = total -- 7.8: para o "+N"
                    return #out > 0 and out or nil
        end)() or nil,
        -- 7.6.0: estilo do relógio
        clock_style = self:getSetting("clock_style"),
        -- 7.8: as faixas do Dia que vêm de seções ligadas (o livro; o grifo já vem em ctx.quote)
        -- 7.9: o livro aberto, numa linha, nos modelos da tela de descanso sem capa
        open_book = mode == "screensaver" and self:getSetting("lock_open_book") ~= false and plugins_book or nil,
        sheet_book = lock_tpl == "sheet" and self:shows(mode, "books", now) and not (mode == "standby" and (
            Dashboard.MODE_BY_KEY.sheet or {}
        ).panel_no_book_band) and current or nil,
        countdowns = self:getSetting("countdown_show") ~= false
                and (function() -- 7.6.5: conta na hora, sem disco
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
        -- 6.2: opções dos modelos da tela de descanso
        agenda_focus = (mode == "screensaver" and self:getSetting("lock_agenda_focus")) and true or nil,
        -- 6.3: o clima na tela de descanso aparece em todos os modelos, no
        -- formato de cada um (nos simples, uma linha discreta)
        weather_line = (show_weather and Dashboard.WEATHER_LINE_TPL[lock_tpl]) and true or nil,
        -- 7.0.5: manchetes das notícias no Almanaque (opção; no bloqueio, só da memória)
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
    ctx.plugins_short = plugins_short -- 6.5: calculada junto com plugins_line
    ctx.plugins_action = plugins_action
    return ctx
end

--- 6.2: modelos que podem ganhar a linha discreta do clima.
Dashboard.WEATHER_LINE_TPL = { reading = true, cover = true, minimal = true, quote = true }

--- 6.2: o que o Almanaque mostra, e o próximo feriado (hoje ou nos
--- próximos 60 dias): o da agenda (inclui o feriados.txt) ou o calculado.
--- Só contas: nada de disco nem rede.
function Dashboard:almanacOptions(now, events, with_weather, mode)
    mode = mode or "screensaver"
    local function on(key) return self:getSetting(key) ~= false end
    -- 6.3: clima, agenda, grifo, livros e personagens seguem a lista da tela
    -- de descanso; aqui, só o que é do Almanaque (sol, estação e feriado)
    local a = {
        weather = with_weather and true or false,
        sun = on("almanac_sun"),
        moon = on("almanac_moon"),
        -- 6.6: estação do ano (no lugar da lua), pelo hemisfério da cidade do clima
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
                pcall(Holidays.between, sod, sod + 60 * 86400, { state = self:getSetting("holiday_state") })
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

--- 5.7: as barras da semana a partir das estatísticas guardadas
--- (week_secs, o último é hoje), sem abrir o banco. nil sem os 7 dias.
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


--- Dados só das páginas Semana, Tarefas, Notas e Notícias do painel.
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
        -- 6.0.1: a leitura da semana fica para a tela de descanso (modelo
        -- Leitura); a página Semana do painel é só da agenda
    elseif page == "tasks" then
        -- 7.0.3: as tarefas vêm do Mindwtr ou do TaskNotes (Obsidian): o
        -- escolhido nos Ajustes da página; sem escolha, o Mindwtr se estiver
        -- configurado, senão o TaskNotes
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
            -- 7.5.5: por vir: o dia em que começa ("→ Amanhã · 14:00")
            pcall(function()
                local when = require("repouso_panels").whenLabel
                for _, it in ipairs(sel.upcoming or {}) do
                    it.due_text = "→ " .. when(it.start_ts, it.start_has_time, now)
                end
            end)
            -- 6.0.2: + Nova sem Wi-Fi já aparece na Caixa de entrada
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
        -- 6.6.1: as anotações do Obsidian e os outros plugins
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
        -- 6.4: "3 novas · atualizado 21:10", discreto no alto da página
        if #list > 0 then
            local bits = { unread == 0 and T("todas lidas") or unread == 1 and T("1 nova")
                or string.format(T("%d novas"), unread) }
            local upd = require("repouso_popup").updatedText(data.fetched_at, now)
            -- 7.25: a mesma hora já está no alto da tela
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
