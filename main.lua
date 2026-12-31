--[[--
Repouso — panel (dashboard) for KOReader, designed for the Kindle Basic 3.

Unique name ("repouso") so the plugin store does not confuse it with
other "dashboard.koplugin" and receive updates from another repository.

* 24h clock with date in Portuguese
* Upcoming events from .ics calendars (local files and/or URLs)
* Next-read suggestions (series, author, collections, new additions)
* Current weather and forecast (Open-Meteo, no key; or Pirate Weather, with key)

Two modes:
  1. Sleep screen: replaces KOReader's suspend image.
  2. Panel: full screen with the device awake, live clock.

SimpleUI compatibility:
  * does not change the FileManager, the home, the bottom bar or the top bar
    (SimpleUI still owns those screens)
  * "Repouso" actions registered in Dispatcher → usable in gestures and
    in any shortcut that accepts KOReader actions
  * covers come from the same Cover browser cache SimpleUI uses
  * API in PluginShare.repouso for other plugins/patches
]]

do -- 7.22.1: the modules live in lib/ (see carregar.lua)
    local dir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
    local Load = dofile(dir .. "/carregar.lua")
    Load.install()
    local previous = Load.bridge()
    if previous then return previous end
end

local DataStorage = require("datastorage")
local Device = require("device")
local KODispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local LuaSettings = require("luasettings")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local BookAdvisor = require("repouso_bookadvisor")
local TbrList = require("repouso_tbr")
local CalendarStore = require("repouso_calendarstore")
local DashboardView = require("repouso_view")
local Weather = require("repouso_weather")
local Extras = require("repouso_extras")
local Updater = require("repouso_updater")
local Mindwtr = require("repouso_mindwtr")
local Log = require("repouso_log")
-- news and notes only load when used (none of this runs when KOReader opens)
-- (writing a field also goes to the module: before, `RSS.keep_days = 7`
-- stayed only on this shortcut and the retention chosen in the menu was ignored)
local RSS = setmetatable({}, {
    __index = function(_, k) return require("repouso_rss")[k] end,
    __newindex = function(_, k, v) require("repouso_rss")[k] = v end,
})
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local DEFAULTS = require("repouso_defaults")


local settings -- LuaSettings shared between instances (FM and Reader)
local function loadSettings()
    if not settings then
        settings = require("repouso_store").wrap(LuaSettings:open(DataStorage:getSettingsDir() .. "/repouso.lua"))
    end
    return settings
end

-- Cache of covers (Blitbuffers) of suggested books
local cover_cache = {}

local Safe = require("repouso_safe")

local Dashboard = WidgetContainer:extend{
    name = "repouso",
    is_doc_only = false,
}

--- Parts of the plugin in their own files (repouso_sync, repouso_diag...):
--- they receive the Dashboard and what they need from here. If one is missing (incomplete
--- install), the rest of the plugin loads and the diagnostics say which is missing.
local function mixin(name, shared)
    local ok, err = pcall(function() require(name)(Dashboard, shared) end)
    if not ok then
        logger.warn("Repouso:", name, "não carregou:", err)
        Dashboard._missing_parts = (Dashboard._missing_parts or "") .. name .. ".lua: " .. tostring(err) .. "\n"
    end
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
Dashboard.DEFAULTS = DEFAULTS

-- 5.4: expected type of settings without a default (those with one use its type)
local SETTING_TYPES = {
    battery_log = "table", battery_panel = "table", battery_usage = "table", calendar_rules = "table", known_calendars = "table",
    mindwtr_queue = "table", never_suggest = "table", news_groups = "table", news_read = "table",
    news_saved = "table", quote_skip = "table", hide_on_panel = "table", hide_on_lock = "table",
    mindwtr_cloud = "table", focus_today = "table", games_last = "table", page_order = "table", page_extra = "table", recipes_sort = "string", recipe_angle = "number", bookshelf_cards_off = "table", obsidian_cloud = "table", cache_trim_at = "number", last_update_check = "number",
    last_update_try = "number", news_last = "number", news_per_feed = "number", news_max_age = "number",
    panel_clock_step = "number", year_goal = "number", weather_lat = "number", settings_version = "number",
    weather_lon = "number",
    hide_words = "string", news_save_dir = "string", pirate_key = "string", ics_dir = "string",
    books_dir = "string", tbr_collection = "string", weather_city = "string",
    -- 7.31: an imported or hand-edited file left the panel unable to open
    panel_task_groups_hidden = "table", countdown_list = "table", skip_today = "table", stand_power = "table",
    notes_pinned = "table", notes_recent = "table", games_picked = "table", recipes_inbox = "table",
    recipe_progress = "table", holiday_state = "string", update_available = "string", vault_text = "string",
    tls_text = "string", obsidian_vault = "string", obsidian_remote = "string", obsidian_note = "string",
    mindwtr_url = "string", mindwtr_folder = "string", mindwtr_user = "string", mindwtr_pass = "string",
    handnote_inkaway_path = "string", vault_last = "number",
}
Dashboard.SETTING_TYPES = SETTING_TYPES

--- Stored setting, or the default. A value of the wrong type (file
--- edited by hand, imported or from another version) counts as absent; a number
--- stored as text ("30") is converted.
function Dashboard:getSetting(key)
    local v = loadSettings():readSetting(key) -- 7.5.1: Obsidian off = no vault and no server
    if (key == "obsidian_vault" or key == "obsidian_cloud") and loadSettings():readSetting("obsidian_off") then
        return nil
    end
    if v ~= nil then
        local def = DEFAULTS[key]
        local want = (def ~= nil and type(def)) or SETTING_TYPES[key]
        if want and type(v) ~= want then v = (want == "number" and tonumber(v)) or nil end
    end
    if v == nil then
        v = DEFAULTS[key]
        if type(v) == "table" then v = {} end
    end
    return v
end

--- 7.28: every settings write goes through here (repouso_store.lua).
function Dashboard.saveStore(st) return require("repouso_store").save(Dashboard, st) end

--- Returns false when it did not get to storage (it stays valid in memory).
function Dashboard:setSetting(key, value)
    local st = loadSettings()
    -- 7.30: the same value does not go to storage again. A table always goes (it may
    -- have changed inside), and so does what was pending or failed to save
    local same = type(value) ~= "table" and st:readSetting(key) == value and not Dashboard._soft_dirty
    if value == nil then
        st:delSetting(key)
    else
        st:saveSetting(key, value)
    end
    local saved = same or Dashboard.saveStore(st) -- 7.1: what was pending goes along
    -- 6.6.7: any setting changes the panel signature (the whole screen is
    -- refreshed, not just the clock band)
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
    return saved -- false: only in memory, for now
end

-- servers, calendars and folders: repouso_sources.lua
mixin(
    "repouso_sources",
    { CalendarStore = CalendarStore, DataStorage = DataStorage, Device = Device, Mindwtr = Mindwtr }
)

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
-- settings from old versions: repouso_migrate.lua
mixin("repouso_migrate", { Log = Log, Updater = Updater, loadSettings = loadSettings })

--- Screen language (the chosen one, or KOReader's).
function Dashboard.applyLanguage()
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and I18n then I18n.setLanguage(Dashboard.getSetting(Dashboard, "language")) end
end

function Dashboard:init()
    pcall(function() logger.info("Repouso: versão", Updater.installed() or "?") end)
    if Updater.finished_pending and not Dashboard._pending_logged then
        Dashboard._pending_logged = true
        Log.warn(
            string.format(
                "atualização interrompida terminada ao abrir: %d arquivo(s) trocados",
                Updater.finished_pending
            )
        )
    end
    loadSettings()
    pcall(Dashboard.migrateSettings)
    if Dashboard._pending_mode then
        local m = Dashboard._pending_mode
        Dashboard._pending_mode = nil
        pcall(self.applyMode, self, m)
    end
    if Dashboard._pending_smart then -- 7.27: new install
        Dashboard._pending_smart = nil
        pcall(self.applyMode, self, "smart", nil, "lock")
    end
    pcall(Dashboard.resetSafeModeOnUpdate)
    pcall(Dashboard.applyLanguage)
    pcall(CalendarStore.ensureDir, self:icsDir())
    pcall(function() require("repouso_tls").file = self:icsDir() .. "/certificados.txt" end) -- 7.21
    if not Log.dir then
        Log.setDir(self:icsDir())
        pcall(function() require("repouso_recipe_server").sweep() end) -- 7.26: the firewall rule a crash left behind
        pcall(function()
            local model = Device.model or (Device.getDeviceModel and Device:getDeviceModel()) or "?"
            local avail = Dashboard.memAvailableKB and Dashboard.memAvailableKB()
            Log.info("início: Repouso " .. tostring(Updater.installed() or "?") .. " · " .. tostring(model)
                .. (Dashboard.noFramework() and " · sem framework" or "")
                .. " · " .. (Dashboard.uptimeText() or "?")
                .. (avail and string.format(" · %d MB livres", math.floor(avail / 1024)) or "")
                .. (self:getSetting("safe_screensaver") and " · modo seguro ligado" or ""))
        end)
    end
    if not Dashboard._usage_now then pcall(self.startUsage, self) end -- 7.34.2: once per session
    -- 5.5: did KOReader close in the middle of a Repouso preparation? (once per session)
    if not Dashboard._activity_checked and type(self.checkLastActivity) == "function" then
        Dashboard._activity_checked = true
        local okc, closed = pcall(self.checkLastActivity, self)
        -- 5.6: closed in the middle of a Repouso preparation: no background
        -- preparations this session (the sleep screen works the same)
        if okc and type(closed) == "table" and self:getSetting("auto_quiet") ~= false then
            Dashboard.quiet_session = closed.name
            Dashboard.diag.quiet_session = closed
            Log.warn("preparos pausados até reiniciar o KOReader: ele fechou durante \""
                .. tostring(closed.name) .. "\"")
        end
    end
    self:onDispatcherRegisterActions()
    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end
    Dashboard.current = self; pcall(function() require("repouso_shelffill").install(self) end)
    -- when KOReader opens with internet: tells of a new version (once per session)
    if not Dashboard._start_notice then
        Dashboard._start_notice = true
        self:scheduleUpdateNotice(15)
        -- 5.4.3: on open do NOT check the framework service: KOReader
        -- has just created it, and registering a second one with the same name in the same
        -- process can crash KOReader. Only on wake (onResume).
        if Dashboard.noFramework() and Device.isKindle and Device:isKindle() and not self:getSetting("nofw_warned") then
            self:setSetting("nofw_warned", true)
            UIManager:scheduleIn(4, function() pcall(Dashboard.warnNoFramework) end)
        end
    end
    Dashboard.patchScreensaver(); pcall(Dashboard.watchSleep)
    -- other plugins (e.g. SimpleUI, loaded later by alphabetical order)
    -- may intercept the sleep screen over ours: reapply
    -- after all plugins have finished loading
    UIManager:nextTick(function()
        pcall(Dashboard.patchScreensaver)
        pcall(function() require("repouso_memory").conductor() end)
        -- SimpleUI quick actions (Repouso, Agenda, Weather)
        local SUI = require("repouso_simpleui")
        local function reg() return SUI.register(function() return Dashboard.findInstance() end) end
        local ok, n = pcall(reg)
        -- if SimpleUI has not loaded the module yet, try again a bit later
        if not (ok and n > 0) then UIManager:scheduleIn(3, function() pcall(reg) end) end
    end)
    -- prepares suggestions and the day's excerpt early, well away from lock time
    self:scheduleWarm(8)

    local PluginShare = require("pluginshare")
    PluginShare.repouso = {
        -- opens the panel
        show = function() if Dashboard.current then Dashboard.current:showStandby() end end,
        -- returns the full-screen widget (mode = "standby" | "screensaver")
        build = function(mode) return Dashboard.current and Dashboard.current:buildView(mode) end,
        -- raw data, for those who want to build their own module/visual
        getEvents = function() return Dashboard.current and Dashboard.current:buildContext("standby").events end,
        getSuggestions = function() return Dashboard.current and Dashboard.current:buildContext("standby").books end,
        getWeather = function() return Dashboard.current and Weather.load(Dashboard.current:icsDir()) end,
    }
end

function Dashboard:onCloseWidget()
    self._closed = true
    pcall(Dashboard.flushSoft, true) -- 7.1: pending stamps
    self:cancelWake()
    -- releases the scheduled precomputation: does not hold the closed reader in memory
    if self._warm_fn then
        pcall(UIManager.unschedule, UIManager, self._warm_fn)
        self._warm_fn = nil
    end
    if self._warm_reading_fn then
        pcall(UIManager.unschedule, UIManager, self._warm_reading_fn)
        self._warm_reading_fn = nil
    end
    for _, k in ipairs({ "_defer_caches_fn", "_defer_reading_fn", "_xray_chap_fn", "_lock_cover_fn", "_ia_watch" }) do
        if self[k] then pcall(UIManager.unschedule, UIManager, self[k]); self[k] = nil end
    end
    if Dashboard.current == self then Dashboard.current = nil end
end

-- Moments when we make sure to stay on top of other interceptions
function Dashboard:onReaderReady()
    Dashboard.markBusy(8) -- the reader is still paginating
    Dashboard.current = self
    Dashboard.patchScreensaver(); pcall(self.hideJornal, self)
    -- 5.4.2: the first lock with the book already finds everything ready
    Dashboard._warm_reading_at = nil
    self:onPageUpdate()
    -- 5.8: the lock cover, once per book, with the reader already idle
    pcall(self.scheduleLockCover, self)
end
function Dashboard:onFlushSettings() Dashboard.patchScreensaver() end
-- 5.9: powering off or restarting the device ends running downloads
-- (the separate process is not left alone writing files)
function Dashboard:onPowerOff() require("repouso_bg").cancelAll("desligando"); self:onExit() end
Dashboard.onReboot = Dashboard.onPowerOff
-- 7.24: another plugin asks for memory ("soft" or "critical"; e.g. Storefront's Memory Conductor)
function Dashboard:onMemoryReclaim(level)
    Dashboard._prep = nil -- 7.28: what was released asks for a new preparation
    require("repouso_memory").reclaim(level)
end
function Dashboard:onSuspend()
    Dashboard._suspended = true -- running automatic downloads stop at the next step
    pcall(Dashboard.sleepTold, "lock")
    self:cancelWake(); pcall(Dashboard.keepLockScreen)
    Log.asleep = true -- 7.1: the log waits for wake to go to disk
    -- panel open on lock: time asleep does not count as panel time
    if Dashboard._panel_open then pcall(self.panelBattery, self, "suspend") end
    pcall(self.usageTurn, self, "locked"); pcall(self.suspendWifi, self) -- 7.34.2: memory and two lipc settings
    Dashboard.patchScreensaver()
    pcall(Dashboard.releaseFrameworkFlag)
end

--- Live plugin instance: the current one, or that of the open reader / library.
function Dashboard.findInstance()
    local cur = Dashboard.current
    if cur and not cur._closed then return cur end
    for _, mod in ipairs{ "apps/reader/readerui", "apps/filemanager/filemanager" } do
        local ok, App = pcall(require, mod)
        local inst = ok and type(App) == "table" and App.instance
        local plugin = inst and inst.repouso
        if type(plugin) == "table" and not plugin._closed then return plugin end
    end
    return cur
end

--- 7.24: the action names, in the chosen language.
local Dispatcher = { registerAction = function(_, id, def)
    def.title = T(def.title)
    return KODispatcher:registerAction(id, def)
end }

function Dashboard:onDispatcherRegisterActions()
    Dispatcher:registerAction(
        "repouso_show",
        { category = "none", event = "ShowRepouso", title = "Repouso: painel", general = true }
    )
    Dispatcher:registerAction(
        "repouso_handnote",
        { category = "none", event = "RepousoHandnote", title = "Repouso: nota à mão", general = true }
    ) -- 7.6.9
    Dispatcher:registerAction(
        "repouso_stand",
        { category = "none", event = "RepousoStand", title = "Repouso: relógio de mesa", general = true }
    ) -- 7.10
    Dispatcher:registerAction(
        "repouso_games",
        { category = "none", event = "RepousoGames", title = "Repouso: jogos", general = true }
    ) -- 7.24
    Dispatcher:registerAction(
        "repouso_recipes",
        { category = "none", event = "RepousoRecipes", title = "Repouso: receitas", general = true }
    ) -- 7.26
    Dispatcher:registerAction("repouso_notes", {
        category = "none", event = "ShowRepousoNotes", title = "Repouso: notas", general = true,
    }) -- 7.24
    Dispatcher:registerAction("repouso_agenda", {
        category = "none", event = "ShowRepousoAgenda", title = "Repouso: agenda", general = true,
    })
    Dispatcher:registerAction("repouso_weather", {
        category = "none", event = "ShowRepousoWeather", title = "Repouso: clima", general = true,
    })
    Dispatcher:registerAction("repouso_news", {
        category = "none", event = "ShowRepousoNews", title = "Repouso: notícias", general = true,
    })
    Dispatcher:registerAction("repouso_tasks", {
        category = "none", event = "ShowRepousoTasks", title = "Repouso: tarefas", general = true,
    })
    Dispatcher:registerAction("repouso_new_task", {
        category = "none", event = "RepousoNewTask", title = "Repouso: nova tarefa", general = true,
    })
    -- 6.1: the week's reading and the book being read
    Dispatcher:registerAction("repouso_reading", {
        category = "none", event = "ShowRepousoReading", title = "Repouso: leitura da semana", general = true,
    })
    Dispatcher:registerAction("repouso_book", {
        category = "none", event = "ShowRepousoBook", title = "Repouso: livro em leitura", general = true,
    })
    Dispatcher:registerAction("repouso_refresh", {
        category = "none",
        event = "RefreshRepouso",
        title = "Repouso: atualizar tudo",
        general = true,
    })
end

function Dashboard:onShowRepouso()
    self:showStandby()
    return true
end

function Dashboard:onShowRepousoAgenda() self:showAgendaPopup(); return true end
function Dashboard:onShowRepousoWeather() self:showWeatherPopup(); return true end
function Dashboard:onShowRepousoNews() require("repouso_panels").showNews(self); return true end
function Dashboard:onShowRepousoTasks() self:openTasks(); return true end
function Dashboard:onRepousoNewTask() self:newTask(); return true end
function Dashboard:onShowRepousoNotes() self:openPage("notes"); return true end
function Dashboard:onShowRepousoReading() require("repouso_panels").showReadingWeek(self); return true end
function Dashboard:onShowRepousoBook() self:showCurrentBook(); return true end
function Dashboard:onRepousoHandnote() self:openHandnote(); return true end
function Dashboard:onRepousoStand() self:openStand(); return true end
function Dashboard:onRepousoGames() self:openGames(); return true end
function Dashboard:onRepousoRecipes() self:openRecipes(); return true end

function Dashboard:onRefreshRepouso()
    self:refreshAll(false)
    return true
end

-- Book finished/closed: suggestions change
function Dashboard:onCloseDocument()
    -- 6.6.6: chapter and last highlight saved before the book closes
    pcall(self.rememberReading, self); pcall(self.hideJornal, self, true)
    BookAdvisor.invalidate(); Dashboard.scheduleWarmAny(3)
    -- book closed: the automatic update postponed during reading happens now
    UIManager:scheduleIn(8, function() Dashboard.whenIdle(function()
        local p = Dashboard.findInstance()
        if p and not p._closed and not Dashboard._suspended then pcall(p.autoRefresh, p) end
    end) end)
    if Dashboard._update_deferred then
        Dashboard._update_deferred = nil
        local inst = Dashboard.findInstance()
        if inst and inst.scheduleUpdateNotice then inst:scheduleUpdateNotice(4) end
    end
end
function Dashboard:onEndOfBook() BookAdvisor.invalidate(); self:scheduleWarm(3) end

--[[ Background work (download, suggestions) freezes the screen for a few
     seconds on a Kindle. While the user is interacting (just woke it,
     is opening a book), that work waits. ]]
Dashboard.busy_until, Dashboard.BUSY_MAX = 0, 60
function Dashboard.markBusy(secs)
    Dashboard.busy_until = math.max(Dashboard.busy_until, os.time() + (secs or 15))
end
function Dashboard.whenIdle(fn)
    pcall(Dashboard.sleepCheck)
    local wait = Dashboard.busy_until - os.time()
    -- 7.31: more than this is the Kindle time that came back (the wait lasted until it caught up)
    if wait > Dashboard.BUSY_MAX then Dashboard.busy_until, wait = 0, 0 end
    if wait > 0 then
        UIManager:scheduleIn(wait + 1, function() Dashboard.whenIdle(fn) end)
    else
        Safe.background("tarefa em segundo plano", fn)
    end
end

function Dashboard:onResume()
    Dashboard._suspended = nil
    Log.asleep = nil; pcall(Dashboard.sleepTold, "wake")
    Dashboard.lock_light = nil; pcall(Dashboard.logWake)
    pcall(self.usageTurn, self, "use")
    if self.standby_screen and not self.standby_screen.static then pcall(self.panelBattery, self, "open") end
    -- no framework: the Kindle dropped the "framework started" service on
    -- going to sleep; without it the next lock does not reach KOReader
    if Dashboard.noFramework() then
        UIManager:scheduleIn(1, function() pcall(Dashboard.checkFrameworkFlag) end)
    end
    -- the first touch after waking (e.g. opening a book) comes first
    Dashboard.markBusy(10)
    -- 6.2: rotating highlight: the next lock shows another excerpt (memory only)
    pcall(self.rotateQuote, self)
    self:scheduleWake()
    pcall(self.scheduleLockCover, self) -- 7.26.1: locked before the cover was ready
    self:scheduleWarm(6, true)
end

--- 7.28: the after-wake work, only one at a time. Locked first: it does not run, and
--- the next wake schedules it again (the queue, stale data and battery wait).
--- 20 s: time for Wi-Fi to really reconnect after waking.
Dashboard.WAKE_SECS = 20
function Dashboard:cancelWake()
    if self._wake_fn then UIManager:unschedule(self._wake_fn) end
    self._wake_fn, self._wake_mark = nil, nil
end
function Dashboard:scheduleWake()
    self:cancelWake()
    local mark = {} -- (whenIdle may wait longer: the old turn does not count)
    self._wake_mark = mark
    self._wake_fn = function()
        self._wake_fn = nil
        Dashboard.whenIdle(function()
            if self._closed or Dashboard._suspended or self._wake_mark ~= mark then return end
            self._wake_mark = nil
            pcall(self.afterWake, self) -- battery, daily cleanup (repouso_news)
            self:autoRefresh()
            self:sendLeftover()
        end)
    end
    UIManager:scheduleIn(Dashboard.WAKE_SECS, self._wake_fn)
end

-- lock preparation (caches): repouso_warm.lua
mixin("repouso_warm", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Extras = Extras, Log = Log, Mindwtr = Mindwtr,
    RSS = RSS, UIManager = UIManager, Weather = Weather, logger = logger, TbrList = TbrList,
})

--- 7.22: locked before the Mindwtr queue went out and Wi-Fi did not drop: send now.
function Dashboard:sendLeftover()
    local Queue = require("repouso_mwqueue")
    if #Queue.ready(self) == 0 or not self:mindwtrConfigured() then return end
    local Panels = require("repouso_panels")
    if Panels.isOnline() then Panels.sendSoon(self) end
end

function Dashboard:onNetworkConnected()
    require("repouso_wifi").connected()
    UIManager:scheduleIn(2, function() Dashboard.whenIdle(function()
        if self._closed then return end
        -- 5.3.1: new network: the earlier failure no longer counts
        local HttpClient = require("repouso_http")
        HttpClient.markUp()
        if Dashboard._suspended then return end -- 7.28: locked, no network: goes on wake
        -- 5.2: first what stayed in the Mindwtr queue without Wi-Fi (7.3: in the
        -- separate process, by the tasks step; before it was here on screen)
        local okq, q = pcall(function() return require("repouso_mwqueue").list(self) end)
        if okq and type(q) == "table" and #q > 0 and self:mindwtrConfigured() then
            Safe.background("fila do Mindwtr", self.download, self, true, "mindwtr", false, function()
                if not self._closed then self:autoRefresh() end
            end)
            return
        end
        self:autoRefresh()
    end) end)
end

--- 5.2: sends Mindwtr what was queued (Done, Tomorrow, + New without Wi-Fi).
--- Only with Wi-Fi connected and the Kindle awake; once at a time.
function Dashboard:flushMindwtrQueue(http)
    local Queue = require("repouso_mwqueue")
    if Dashboard._mw_flushing or Dashboard._suspended or #Queue.list(self) == 0 then return nil end
    local okn, NM = pcall(require, "ui/network/manager")
    local online = okn and NM.isConnected and select(2, pcall(NM.isConnected, NM))
    if not self:mindwtrConfigured() or not online then return nil end
    Dashboard._mw_flushing = true
    local ok, sent, dropped, err, note = pcall(Queue.flush, self, http)
    Dashboard._mw_flushing = nil
    if not ok then sent, dropped, err, note = 0, 0, tostring(sent), nil end
    local left = #Queue.list(self)
    Dashboard.diag.mindwtr_queue = string.format("fila do Mindwtr: %d enviada(s), %d descartada(s), %d esperando%s",
        sent, dropped, left, err and (" (" .. tostring(err) .. ")") or "")
    Log.add(err and "aviso" or "info", Dashboard.diag.mindwtr_queue)
    -- 5.4: the Tasks window shows when the queue failed to send
    Dashboard.diag.mindwtr_queue_error = (err and left > 0) and tostring(err) or nil
    Dashboard.diag.mindwtr_queue_dropped = dropped > 0 and dropped or nil
    Queue.notice(note)
    if sent > 0 and not Dashboard._child and self.standby_screen and self.standby_screen.render then
        pcall(self.standby_screen.render, self.standby_screen)
        UIManager:setDirty(self.standby_screen, "ui")
    end
    return sent, dropped, err
end

---------------------------------------------------------------------------
-- Data
---------------------------------------------------------------------------
-- covers and suggestions: repouso_data.lua; X-Ray: repouso_xray.lua; screen data: repouso_context.lua
local scaled_cache = {}
mixin("repouso_data", { BookAdvisor = BookAdvisor, Device = Device, Extras = Extras, Safe = Safe, TbrList = TbrList,
    cover_cache = cover_cache, scaled_cache = scaled_cache, logger = logger })
mixin("repouso_xray", { T = T, UIManager = UIManager })
mixin("repouso_inkaway", {}) -- 7.34.1: handwriting, in Ink Away
mixin("repouso_handnote_lock", {}) -- 7.7: handwritten notes on the lock screen
mixin("repouso_context", {
    CalendarStore = CalendarStore, DashboardView = DashboardView, Device = Device, Extras = Extras,
    Mindwtr = Mindwtr, RSS = RSS, T = T, Weather = Weather, loadSettings = loadSettings, logger = logger,
})

--- KOReader started without the Kindle framework ("KOReader (no framework)"
--- in KUAL): more free memory; the log and diagnostics show it.
function Dashboard.noFramework()
    return os.getenv("STOP_FRAMEWORK") == "yes"
end

Dashboard.NOFW_WARNING = "KOReader aberto sem o framework do Kindle.\n\n"
    .. "Nesse modo, nos Kindles com firmware 5.x, o Kindle desliga ao dormir o serviço que avisa o KOReader do "
    .. "bloqueio. "
    .. "O Repouso o recria a cada vez que o Kindle acorda, para a tela de descanso e o botão de ligar continuarem "
    .. "funcionando.\n\n"
    .. "Se ainda travar, abra pelo item \"KOReader\" do KUAL (sem \"no framework\") e mande o registro do Repouso.\n\n"
    .. "Este aviso aparece só uma vez."

--- Notice (once only) about no-framework mode.
function Dashboard.warnNoFramework()
    Log.info("aviso: KOReader sem framework")
    UIManager:show(InfoMessage:new{ text = Dashboard.NOFW_WARNING, timeout = 15 })
end

--- How to leave the sleep screen, per KOReader's setting
--- (Screensaver › Keep the sleep screen).
function Dashboard.unlockHint()
    local delay
    pcall(function() delay = G_reader_settings:readSetting("screensaver_delay") end)
    if delay == "tap" then return T("Bloqueado · toque na tela para voltar") end
    if delay == "gesture" then return T("Bloqueado · faça o gesto de saída para voltar") end
    -- 6.1: with the touch window on wake, an item can be opened right after
    local plugin = Dashboard.findInstance and Dashboard.findInstance()
    if plugin and plugin:getSetting("tap_actions") and (tonumber(plugin:getSetting("lock_tap_secs")) or 0) > 0
        and (delay == nil or delay == "disable") then
        return T("Bloqueado · aperte o botão de ligar e toque num item")
    end
    return T("Bloqueado · aperte o botão de ligar para voltar")
end

--- "bloqueio 0,6 s" / "bloqueio lento: 2,4 s" (or nil).
function Dashboard:lockText()
    local ms = Dashboard.diag.timing_ms
    if not ms then return nil end
    local slow = ms >= (tonumber(self:getSetting("lock_slow_ms")) or 2000)
    local show = self:getSetting("show_lock_time")
    -- the automatic slow-lock notice goes away after 3 hours
    if slow and not show and os.time() - (Dashboard.diag.timing_at or 0) > 3 * 3600 then return nil end
    if not slow and not show then return nil end
    local secs = string.format("%.1f", ms / 1000):gsub("%.", ",")
    return (slow and "bloqueio lento: " or "bloqueio ") .. secs .. " s", slow
end

function Dashboard:buildView(mode, opts)
    local ctx = self:buildContext(mode)
    ctx.section_cache = opts and opts.section_cache or nil
    if mode == "standby" then
        ctx.pages = DashboardView.pagesIn(self:getSetting("page_order"), self:getSetting("page_extra"))
        local page = opts and opts.page or "today"
        if page ~= "today" then
            ctx.page = page
            local ok, err = pcall(self.pageData, self, ctx, page, ctx.now)
            if not ok then logger.warn("Repouso: página " .. tostring(page) .. ":", err) end
            -- 7.34: Recipes and Games: read only here, when shown
            local tabs = opts and opts.tabs
            local okt, data = pcall(function() return require("repouso_tabs").data(self, page, tabs) end)
            if not okt then logger.warn("Repouso: página " .. tostring(page) .. ":", data) end
            ctx.tab_data, ctx.tab_page = { [page] = okt and data or nil }, tabs and tabs.page or 1
        end
    end
    local view = DashboardView.build(ctx)
    -- the page of the list that was really drawn (it may have become shorter)
    if opts and opts.tabs then opts.tabs.page = tonumber(ctx.tab_page) or 1 end
    return view
end

local function isConnected()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return false end
    local ok2, connected = pcall(NetworkMgr.isConnected, NetworkMgr)
    return ok2 and connected
end

--- Is Wi-Fi on? (nil: cannot tell)
local function wifiOn()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok or type(NetworkMgr) ~= "table" or not NetworkMgr.isWifiOn then return nil end
    local ok2, on = pcall(NetworkMgr.isWifiOn, NetworkMgr)
    if not ok2 then return nil end
    return on and true or false
end
Dashboard.wifiOn = wifiOn

-- plugin update and downloads: repouso_sync.lua
mixin("repouso_sync", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Extras = Extras, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, RSS = RSS, Safe = Safe, UIManager = UIManager, Updater = Updater,
    Weather = Weather, isConnected = isConnected, logger = logger,
})

---------------------------------------------------------------------------
-- Screens
---------------------------------------------------------------------------
function Dashboard:showStandby(origin, page)
    if self.standby_screen then return end
    -- steps in the log (written at once): if KOReader closes, the last
    -- line says where it stopped
    local t0 = Dashboard.nowMs and Dashboard.nowMs() or 0
    pcall(function()
        local okm, mem = pcall(Dashboard.memoryText)
        Log.info("painel: abrindo" .. (origin and (" (" .. origin .. ")") or "")
            .. (self.ui and self.ui.document and " · livro aberto" or " · biblioteca")
            .. (okm and mem and (" · " .. tostring(mem)) or ""))
    end)
    -- with little free memory (e.g. SimpleUI's home screen open with its
    -- covers), frees the stored covers before building
    pcall(Dashboard.relieveMemory)
    local DashboardScreen = require("repouso_screen")
    self.standby_screen = DashboardScreen:new{ plugin = self, page = page }
    pcall(function() Log.info(string.format("painel: montado em %d ms", math.floor(Dashboard.nowMs() - t0))) end)
    UIManager:show(self.standby_screen, "full")
    self:scheduleUpdateNotice(3)
end

-- 5.4: the rest of the panel, by subject, in its own files (before, all
-- here, 2,700 lines). All receive the same pieces.
do
    local parts = {
        BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Device = Device, Extras = Extras,
        InfoMessage = InfoMessage, Log = Log, Mindwtr = Mindwtr, RSS = RSS, Safe = Safe, T = T,
        UIManager = UIManager, Updater = Updater, Weather = Weather, isConnected = isConnected,
        logger = logger, wifiOn = wifiOn,
    }
    for _, name in ipairs({
        "repouso_battery", "repouso_looks", "repouso_news", "repouso_wizard", "repouso_events", "repouso_reading",
        "repouso_checks", "repouso_actions", "repouso_modes",
    }) do
        mixin(name, parts)
    end
end
mixin("repouso_autolock", {}) -- 7.26: the Automatic sleep screen (after context and modes)

-- sleep screen: repouso_lock.lua. If it does not load, the Kindle locks with
-- KOReader's image and the rest of the plugin keeps working.
do
    local ok, err = pcall(function() require("repouso_lock")(Dashboard) end)
    if not ok then
        logger.warn("Repouso: tela de descanso não carregou:", err)
        Dashboard.diag = Dashboard.diag or {}
        Dashboard.diag.last_error = "repouso_lock.lua: " .. tostring(err)
        Dashboard.patchScreensaver = function() end
        Dashboard._lock_error = tostring(err)
    end
end

-- diagnostics, report and memory: repouso_diag.lua
mixin("repouso_diag", {
    CalendarStore = CalendarStore, Device = Device, InfoMessage = InfoMessage, Log = Log, Safe = Safe,
    UIManager = UIManager, cover_cache = cover_cache, scaled_cache = scaled_cache,
})

-- menu helpers (numbers, options, folders, city): repouso_settings.lua
mixin("repouso_settings", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather,
})

-- export and import settings: repouso_export.lua
mixin("repouso_export", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather,
    loadSettings = loadSettings,
})

-- the menu is in repouso_menu.lua; if missing (incomplete manual install),
-- the plugin keeps working and the menu explains how to fix it
Dashboard._menu_error = nil
do
    local ok, err = pcall(function() require("repouso_menu")(Dashboard) end)
    if not ok then
        Dashboard._menu_error = tostring(err)
        logger.warn("Repouso: menu não carregou:", err)
        function Dashboard:addToMainMenu(menu_items)
            menu_items.repouso = {
                text = "Repouso (dashboard)",
                sub_item_table = {
                    { text = "Abrir o painel", callback = function() self:showStandby() end },
                    {
                        text = "Menu incompleto: reinstale o plugin",
                        keep_menu_open = true,
                        callback = function()
                            UIManager:show(InfoMessage:new{
                                text = "O arquivo repouso_menu.lua não carregou. Copie de novo a pasta "
                                    .. "repouso.koplugin inteira.\n\n"
                                    .. tostring(Dashboard._menu_error),
                            })
                        end,
                    },
                },
            }
        end
    end
end

-- Protected KOReader events: an error here becomes a notice, does not close the program.
for _, name in ipairs({
    "onReaderReady", "onFlushSettings", "onSuspend", "onCloseDocument", "onEndOfBook", "onPageUpdate",
    "onResume", "onNetworkConnected", "onCloseWidget", "onDispatcherRegisterActions", "onPowerOff", "onReboot",
    "onMemoryReclaim",
}) do
    local fn = Dashboard[name]
    if type(fn) == "function" then
        -- 5.9: events all plugins receive: Repouso never consumes
        -- them (returning true would stop the event before other plugins)
        Dashboard[name] = function(...)
            Safe.quiet("evento " .. name, fn, ...)
            return nil
        end
    end
end
for _, name in ipairs({
    "onShowRepouso", "onShowRepousoAgenda", "onShowRepousoWeather", "onShowRepousoTasks", "onRepousoNewTask",
    "onShowRepousoNews", "onRefreshRepouso", "onShowRepousoReading", "onShowRepousoBook", "onShowRepousoNotes",
    "onRepousoHandnote", "onRepousoStand", "onRepousoGames", "onRepousoRecipes",
}) do
    Dashboard[name] = Safe.wrap("ação " .. name, Dashboard[name])
end

-- 5.9: own name for Repouso modules to find the plugin. KOReader
-- loads each plugin's main.lua with dofile, so "main" is not
-- Repouso (and may be another plugin's module using that name).
package.loaded["repouso_main"] = Dashboard

return Dashboard
