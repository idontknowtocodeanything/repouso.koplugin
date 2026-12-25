--[[--
Actions: taps on screen areas, windows (weather, agenda), user-requested update and the morning summary.
Loaded by main.lua: require("repouso_actions")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local Extras = shared.Extras
local InfoMessage = shared.InfoMessage
local Mindwtr = shared.Mindwtr
local Safe = shared.Safe
local T = shared.T
local UIManager = shared.UIManager
local Weather = shared.Weather
local isConnected = shared.isConnected
local logger = shared.logger
local wifiOn = shared.wifiOn

function Dashboard:downloadInteractive(do_cal, do_weather, done)
    local was_on = wifiOn()
    local run = function()
        self:download(false, do_cal, do_weather, function()
            self:saverWifiOff(was_on)
            if done then done() end
        end)
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run))
    else
        Safe.call("sem Wi-Fi", run)
    end
end

-- Popups
function Dashboard:showWeatherPopup() return require("repouso_panels").showWeather(self) end

--- 7.26: `first`: the window opens on its page ("mais N ›" of the panel).
function Dashboard:showAgendaPopup(first)
    return require("repouso_panels").showAgenda(self, nil, first and { first = first })
end

--- 6.6.1: redraws the open panel (e.g. after taking a note).
function Dashboard:refreshPanel()
    local scr = self.standby_screen
    -- 7.9.2: never with the Kindle locked (it would read disk and paint underneath)
    if Dashboard._suspended or require("repouso_safe").locking then return end
    if scr and scr.render then
        pcall(scr.render, scr)
        UIManager:setDirty(scr, "ui")
        return -- on close, the panel notifies the cards
    end
    -- 7.24: without the panel (notebook opened by a Bookshelf card): the cards
    local Cards = package.loaded["repouso_cards"]
    if type(Cards) == "table" and Cards.settle then
        Cards.touched = self
        UIManager:nextTick(function() pcall(Cards.settle) end)
    end
end

--- 7.24: a panel page: opens the panel on it or, if open, goes to it.
function Dashboard:openPage(page, origin)
    local scr = self.standby_screen
    if scr and scr.goPage then return scr:goPage(page) end
    return self:showStandby(origin or "gesto", page)
end

--- 7.24: the tasks, from the chosen source: the Mindwtr window or the TaskNotes page.
--- 7.26: `first`: the window opens on its page.
function Dashboard:openTasks(first)
    local src = self:tasksSource()
    if src == "mindwtr" then return require("repouso_panels").showTasks(self, nil, first) end
    if src and first then return require("repouso_panels").showTaskNotes(self, nil, first) end
    if src then return self:openPage("tasks") end
    return self:noTasksSource()
end

--- 7.24: a new task, in the same source.
function Dashboard:newTask()
    local src = self:tasksSource()
    if src == "mindwtr" then return require("repouso_panels").newTask(self) end
    if src then return require("repouso_panels").newTaskNote(self) end
    return self:noTasksSource()
end

--- 7.26: no source yet: the window with the buttons that connect one.
function Dashboard:noTasksSource() return require("repouso_panels").showTasks(self) end

--- 7.0.3: where tasks come from: "mindwtr", "tasknotes" or nil (none).
--- 7.24: the ONLY answer, for all screens (Tasks page, Today, agenda,
--- morning summary, lock, desk clock and cards): whoever shows tasks
--- uses taskSel or datedTasks, just below, and never reads a source directly.
function Dashboard:tasksSource()
    local want = self:getSetting("tasks_source")
    local key = table.concat({ tostring(want), tostring(self:getSetting("obsidian_vault")),
        tostring(self:mindwtrConfigured()) }, "|")
    -- 7.28: one answer per build (see TaskNotes.once, at the end of this file)
    local TN = package.loaded["repouso_tasknotes"]
    local asked = type(TN) == "table" and TN.asked or nil
    if asked and asked.key == key then return asked.src end
    local memo = Dashboard._tasks_source
    -- on lock, the last answer, without looking at the vault
    if Safe.locking and memo and memo.key == key then return memo.src end
    local function tasknotes()
        local vault = self:getSetting("obsidian_vault")
        if type(vault) ~= "string" or vault == "" then return false end
        local ok, cfg = pcall(function() return require("repouso_tasknotes").config(vault) end)
        if not ok then return false end
        local lfs = require("libs/libkoreader-lfs")
        local root = cfg.tasksFolder ~= "" and (vault .. "/" .. cfg.tasksFolder) or vault
        return cfg.found or lfs.attributes(root, "mode") == "directory"
    end
    -- 7.0.4: if TaskNotes is chosen, it applies even before the tasks folder
    -- arrives (the page says to sync); on automatic, TaskNotes
    -- found in the vault comes before Mindwtr
    local vault = self:getSetting("obsidian_vault")
    if want == "tasknotes" then return (type(vault) == "string" and vault ~= "") and "tasknotes" or nil end
    if want == "mindwtr" then return self:mindwtrConfigured() and "mindwtr" or nil end
    if type(vault) == "string" and vault ~= "" then Safe.lockMiss("origem das tarefas") end
    local src = tasknotes() and "tasknotes" or self:mindwtrConfigured() and "mindwtr" or nil
    Dashboard._tasks_source = { key = key, src = src }
    if asked then asked.key, asked.src = key, src end
    return src
end

--- 7.24: tasks in groups (focus, today, next, inbox; `more`: also
--- later, waiting, upcoming), from the chosen source and what is already stored.
--- Returns sel (or nil: no data), the source and when they were downloaded.
function Dashboard:taskSel(now, more)
    local src = self:tasksSource()
    if src == "tasknotes" then
        local ok, sel = pcall(require("repouso_tasknotes").pageSel, self:getSetting("obsidian_vault"), now)
        if not ok then logger.warn("Repouso: tarefas do TaskNotes:", sel) end
        return ok and sel or nil, src
    elseif src == "mindwtr" then
        local ok, tasks, fetched = pcall(Mindwtr.load, self:icsDir())
        if not (ok and tasks) then return nil, src end
        local oks, sel = pcall(Mindwtr.select, tasks, now)
        if not oks then logger.warn("Repouso: tarefas:", sel); return nil, src end
        if more then pcall(Mindwtr.selectMore, tasks, sel, now) end
        return sel, src, fetched
    end
end

--- 7.24: the groups of a short list, in order: in focus, today, the
--- next ones (in TaskNotes, those dated after today) and the inbox.
function Dashboard.taskGroups(sel)
    return { sel.focus or {}, sel.today or {}, (sel.source == "tasknotes" and sel.later or sel.next) or {},
        sel.inbox or {} }
end

--- 7.24: dated tasks: `tasks` ({ title, due }) to find duplicates
--- in the agenda, and `between(from, to, now)`, them as events.
function Dashboard:datedTasks(now)
    local src = self:tasksSource()
    if src == "tasknotes" then
        local list = require("repouso_tasknotes").dated(self:getSetting("obsidian_vault"), now)
        return list, function(from, to)
            local evs = Mindwtr.dueEvents(list, from, to, now)
            for _, e in ipairs(evs) do e.task = list[e.task.order].item end
            return evs
        end
    elseif src == "mindwtr" then
        local list = Mindwtr.load(self:icsDir())
        return list, list and function(from, to) return Mindwtr.dueEvents(list, from, to, now) end
    end
end

--- 7.24: with tasks in the vault, the list the lock uses is also up to date.
local function vaultTasks(self)
    if self:tasksSource() == "tasknotes" then pcall(self.taskSel, self, os.time()) end
end

--- 6.6.1: a vault note changed on the Kindle: the panel shows it now and, with
--- Wi-Fi on, it uploads to the server in the background (without Wi-Fi, it
--- uploads on the next sync).
function Dashboard:vaultChanged()
    vaultTasks(self)
    self:refreshPanel()
    if not self:vaultCloudRef() or not isConnected() then return end
    if Dashboard.vaultBusy() then Dashboard._vault_again = true; return end
    Dashboard._vault_force = true
    -- 7.3: on the next turn (the requesting window has closed and the screen responded)
    UIManager:nextTick(function()
        Safe.background("cofre do Obsidian", self.download, self, true, "vault", false, function()
            pcall(function() require("repouso_vaultnav").invalidate() end)
            vaultTasks(self)
            self:refreshPanel()
        end)
    end)
end

--- 6.6.1: "Sincronizar" of the Notes page (turns Wi-Fi on if needed).
function Dashboard:syncVaultNow()
    if not self:vaultCloudRef() then return end
    local was_on = wifiOn()
    local run = function()
        self:download(false, "vault", false, function()
            self:saverWifiOff(was_on)
            pcall(function() require("repouso_vaultnav").invalidate() end) -- 7.2: the browser rereads the copy
            vaultTasks(self)
            self:refreshPanel()
        end)
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("cofre com Wi-Fi", run))
    else
        Safe.call("cofre", run)
    end
end

--- Runs the action of a tapped area (book, agenda, weather).
--[==[ 7.3 (Q5): empty state buttons open the right dialog, with the
     panel open underneath (on close, the panel is redrawn). ]==]
function Dashboard:runSetup(what)
    if what == "calendar" then self:addUrlDialog()
    elseif what == "city" then self:cityDialog()
    elseif what == "mindwtr" then self:chooseMindwtrServer()
    elseif what == "vault" then self:chooseVaultDir()
    elseif what == "news_groups" then require("repouso_panels").showNewsGroups(self)
    elseif what == "news_feed" then require("repouso_panels").addFeedDialog(self)
    elseif what == "tasknotes" then
        self:setSetting("tasks_source", "tasknotes")
        local vault = self:getSetting("obsidian_vault")
        if type(vault) ~= "string" or vault == "" then self:chooseVaultDir() else self:refreshPanel() end
    end
end

function Dashboard:runAction(action)
    if type(action) ~= "table" then return end
    local ok, err = pcall(function()
        if action.open then self:openBook(action.open)
        elseif action.tasks then self:openTasks(action.first)
        elseif action.new_task then self:newTask()
        elseif action.projects then require("repouso_panels").showProjects(self)
        elseif action.plugins then require("repouso_panels").showPlugins(self)
        -- 6.6.1: Notes page (Obsidian notes)
        elseif action.note and require("repouso_handnote_notes").isHand(action.note) then
            -- 7.9: the handwritten note opens in the notebook (or in Ink Away)
            local rel = action.note
            require("repouso_safe").call(
                "nota à mão",
                function() return require("repouso_handnote_notes").open(self, rel) end
            )
        elseif action.note then
            require("repouso_panels").showNote(self, action.note)
        -- 7.0: Notes page reading area: choose the note, change the excerpt
        elseif action.note_pick then
            require("repouso_vaultnotes").setView(action.note_pick)
            self:refreshPanel()
        -- 7.22.1: Pin below the note; the visible note stays the same
        elseif action.note_pin then
            local VN, rel = require("repouso_vaultnotes"), action.note_pin
            local list, on = require("repouso_vaultnav").togglePin(self:getSetting("notes_pinned"), rel)
            self:setSetting("notes_pinned", #list > 0 and list or nil)
            if VN.view.rel ~= rel then VN.setView(rel) end
            self:refreshPanel()
            pcall(
                require("repouso_popup").brief,
                on and T("Fixada no alto da página Notas") or T("Não está mais fixada")
            )
        elseif action.note_page then
            local np = action.note_page
            require("repouso_vaultnotes").setView(np.rel, np.page, np.mtime)
            self:refreshPanel()
        -- 7.0.2: edit the reading area note (note too large: Append
        -- at the end); 7.3: by long press on the text (tap turns the page)
        elseif action.note_edit then
            local VN = require("repouso_vaultnotes")
            local sc = VN.scope(self)
            local P = require("repouso_panels")
            if sc and VN.editable(sc.dir, action.note_edit) then P.noteEdit(self, action.note_edit)
            else P.noteAppend(self, action.note_edit) end
        -- 7.2: task checkbox in the reading area: checks or unchecks and saves
        elseif action.note_task then
            local VN = require("repouso_vaultnotes")
            local sc = VN.scope(self)
            local t = action.note_task
            local okt, done = nil, nil
            if sc then okt, done = VN.toggleTask(sc.dir, t.rel, t.line) end
            local Popup = require("repouso_popup")
            if okt then
                pcall(Popup.brief, done and T("Tarefa feita ✓") or T("Tarefa reaberta"))
                pcall(function() require("repouso_vaultnav").invalidate() end)
                if self.vaultChanged then self:vaultChanged() else self:refreshPanel() end
            else
                pcall(Popup.brief, T("Não deu para marcar: a nota mudou. Abra de novo."))
                self:refreshPanel()
            end
        elseif action.note_add then require("repouso_panels").noteAppend(self, action.note_add)
        elseif action.note_new then require("repouso_panels").noteNew(self)
        elseif action.note_hand then require("repouso_panels").noteHand(self, action.note_hand) -- 7.26
        elseif action.note_draw then -- 7.26.1: always here: Ink Away would open its single notebook, on the last page
            Safe.call("nota à mão", function() return require("repouso_handnote_ui").open(self) end)
        elseif action.handnote then self:openHandnote() -- 7.7
        -- 7.2: the daily note (vault or local), created if missing
        elseif action.note_daily then require("repouso_panels").openDaily(self)
        elseif action.vault_sync then self:syncVaultNow()
        -- 7.2: the vault in the Kindle copy, without Wi-Fi (the server is inside)
        elseif action.vault_browse then
            local Panels = require("repouso_panels")
            if action.vault_browse == "local" then Panels.showLocalNotes(self) else Panels.showVaultLocal(self) end
        -- 7.0.2: the whole vault on the server, folder by folder
        elseif action.vault_remote then require("repouso_panels").showVault(self)
        elseif action.reading then
            -- each card opens its window: Today, Daily average (week), Streak
            local kind = type(action.reading) == "string" and action.reading or "week"
            local Panels = require("repouso_panels")
            if kind == "today" then Panels.showReadingToday(self)
            elseif kind == "streak" then Panels.showStreak(self)
            else Panels.showReadingWeek(self) end
        elseif action.quote then
            -- 5.3: tap on the excerpt of the day: the next highlight (until midnight)
            self:nextQuote()
            if self.standby_screen and self.standby_screen.render then
                self.standby_screen:render()
                UIManager:setDirty(self.standby_screen, "ui")
            end
        elseif action.update then self:checkUpdate(true)
        elseif action.month then require("repouso_panels").showMonth(self, 0)
        elseif action.refresh then
            local scr = self.standby_screen
            local finished = false
            self:refreshAll(false, function()
                finished = true
                if scr and self.standby_screen == scr and scr.render then
                    scr:render()
                    UIManager:setDirty(scr, "full")
                end
            end)
            -- no Wi-Fi (refused to turn on, or no network): says the data is still the same
            UIManager:scheduleIn(45, function()
                if finished or Dashboard._suspended or isConnected() then return end
                if scr and self.standby_screen ~= scr then return end -- already left the panel
                local okf, ft = pcall(self.freshText, self)
                UIManager:show(InfoMessage:new{
                    text = T("Sem internet: ") .. ((okf and ft) and ft:gsub("^atualizado", "dados de") or T(
                        "nada foi atualizado"
                    )) .. ".",
                    timeout = 4,
                })
            end)
        elseif action.diagnostic then UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
        elseif action.event then require("repouso_panels").showEvent(self, action.event.whole or action.event)
        elseif action.task and action.task.tasknote then
            require("repouso_panels").showTaskNote(self, action.task.tasknote, false)
        elseif action.task and action.task.pending then
            UIManager:show(InfoMessage:new{ timeout = 8,
                text = T("Guardada: vai para a Caixa de entrada do Mindwtr quando o Wi-Fi conectar.") })
        elseif action.task then
            local _, fetched = Mindwtr.load(self:icsDir())
            require("repouso_panels").showTaskDetails(self, action.task, fetched)
        elseif action.news_item then require("repouso_panels").showNewsItem(self, action.news_item)
        elseif action.news then require("repouso_panels").showNews(self)
        elseif action.news_digest then
            local P = require("repouso_panels")
            local shown = P.newsShown(self)
            if shown and #shown.items > 0 then P.openDigest(self, shown) else P.showNews(self) end
        elseif action.news_refresh then
            if self:newsConfigured() then self:refreshNewsInteractive(function() pcall(self.refreshPanel, self) end)
            else require("repouso_panels").showNews(self) end
        elseif action.battery then require("repouso_panels").showBattery(self)
        elseif action.week then self:showAgendaPopup(action.first)
        elseif action.weather then self:showWeatherPopup()
        elseif action.setup then self:runSetup(action.setup)
        elseif action.week_day then require("repouso_panels").showDay(self, action.week_day)
        elseif action.notes_space then
            -- 7.4: Local ↔ Obsidian on the Notes page
            if self:getSetting("notes_space") ~= action.notes_space then
                self:setSetting("notes_space", action.notes_space)
                self:refreshPanel()
            end
        elseif action.notes_sort then
            -- 7.3.3: order of the Notes page list (recent ↔ name)
            self:setSetting("notes_sort", self:getSetting("notes_sort") == "name" and "recent" or "name")
            self:refreshPanel()
        end
    end)
    if not ok then
        Dashboard.diag.last_error = "toque: " .. tostring(err)
        logger.warn("Repouso: erro no toque", err)
        pcall(function() require("repouso_log").add("erro", "toque: " .. tostring(err)) end)
        UIManager:show(InfoMessage:new{ text = T("Repouso: algo deu errado, mas nada foi perdido.") .. "\n\n"
            .. T("Detalhes em Repouso › Atualização e ajuda › Testes e diagnóstico › Ver diagnóstico."), timeout = 14 })
    end
end

--- Touchable area under a point (the smallest, if overlapping).
--- 7.3: without an exact hit, the area enlarged to 52 px (repouso_style)
--- with the nearest center counts; the exact tap still wins.
function Dashboard.hitAt(hits, pos)
    if not hits or not pos then return nil end
    local best, best_area
    for _, box in ipairs(hits) do
        local r = box.hit
        if r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h then
            local area = r.w * r.h
            if not best_area or area < best_area then best, best_area = box.action, area end
        end
    end
    if best then return best end
    local Style = require("repouso_style")
    local m = Style.touchMin()
    local near, near_d
    for _, box in ipairs(hits) do
        local d = Style.nearDistance(box.hit, pos, m)
        if d and (not near_d or d < near_d) then near, near_d = box.action, d end
    end
    return near
end

function Dashboard:morningData(now)
    now = now or os.time()
    local data = { now = now, events = {}, tasks = {} }
    if self:shows("standby", "agenda") then
        local urls, labels = self:calendarUrls()
        local ok, evs = pcall(CalendarStore.upcoming, self:icsDir(), urls, Dashboard.agendaDays(self, 1), now, labels)
        if ok then
            evs = self:filterCalendars(self:dropSyncedEvents(evs), now)
            local d = os.date("*t", now); d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
            local sod = os.time(d)
            evs = self:withHolidays(evs, sod, os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 } - 1)
            data.events = Extras.Agenda.today(evs, now)
        end
    end
    local sel = self:taskSel(now)
    for _, group in ipairs(sel and { sel.focus or {}, sel.today or {} } or {}) do
        for _, it in ipairs(group) do data.tasks[#data.tasks + 1] = it end
    end
    if self:shows("standby", "weather") and not self:getSetting("travel_mode") then
        local okw, w = pcall(Weather.load, self:icsDir())
        if okw and w then
            for _, day in ipairs(w.daily or {}) do
                if os.date("%Y-%m-%d", day.date) == os.date("%Y-%m-%d", now) then data.today = day end
            end
            local okr, rain = pcall(Weather.rainText, w, now)
            data.rain = okr and rain or nil
        end
    end
    return data
end

--- Appears only once a day, in the morning, on the panel.
function Dashboard:maybeMorning(now)
    now = now or os.time()
    if not self:getSetting("morning_summary") then return false end
    local h = os.date("*t", now).hour
    if h < 5 or h >= 11 then return false end
    local today = os.date("%Y-%m-%d", now)
    if self:getSetting("morning_shown_day") == today then return false end
    self:setSetting("morning_shown_day", today)
    local ok, err = pcall(require("repouso_panels").showMorning, self, self:morningData(now))
    if not ok then logger.warn("Repouso: resumo da manhã:", err) end
    return ok
end

-- 7.24: each screen looks at the tasks folder (TaskNotes) only once
for _, name in ipairs({ "buildView", "buildContext", "pageData", "standEvents", "eventsBetween", "morningData" }) do
    local fn = Dashboard[name]
    if fn then Dashboard[name] = function(...) return require("repouso_tasknotes").once(fn, ...) end end
end

end
