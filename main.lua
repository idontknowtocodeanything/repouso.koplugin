--[[--
Repouso — painel (dashboard) para KOReader, pensado para o Kindle Basic 3.

Nome único ("repouso") para não ser confundido pela loja de plugins com
outros "dashboard.koplugin" e receber atualizações de outro repositório.

* Relógio 24h com data em português
* Próximos eventos de calendários .ics (arquivos locais e/ou URLs)
* Sugestões de próximas leituras (série, autor, coleções, novidades)
* Clima atual e previsão (Open-Meteo, sem chave; ou Pirate Weather, com chave)

Dois modos:
  1. Tela de descanso: substitui a imagem de suspensão do KOReader.
  2. Painel: tela cheia com o aparelho acordado, relógio ao vivo.

Compatibilidade com o SimpleUI:
  * não altera o FileManager, a home, a barra inferior nem a barra superior
    (o SimpleUI continua dono dessas telas)
  * ações "Repouso" registradas no Dispatcher → pode ser usada em gestos e
    em qualquer atalho que aceite ações do KOReader
  * capas vêm do mesmo cache do Navegador de capas que o SimpleUI usa
  * API em PluginShare.repouso para outros plugins/patches
]]

do -- 7.22.1: os módulos ficam em lib/ (veja carregar.lua)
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
-- notícias e notas só carregam quando usadas (nada disso roda ao abrir o KOReader)
-- (gravar num campo também vai para o módulo: antes `RSS.keep_days = 7`
-- ficava só neste atalho e o prazo de guarda escolhido no menu era ignorado)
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


local settings -- LuaSettings compartilhado entre instâncias (FM e Leitor)
local function loadSettings()
    if not settings then
        settings = require("repouso_store").wrap(LuaSettings:open(DataStorage:getSettingsDir() .. "/repouso.lua"))
    end
    return settings
end

-- Cache de capas (Blitbuffers) dos livros sugeridos
local cover_cache = {}

local Safe = require("repouso_safe")

local Dashboard = WidgetContainer:extend{
    name = "repouso",
    is_doc_only = false,
}

--- Partes do plugin em arquivos próprios (repouso_sync, repouso_diag...):
--- recebem o Dashboard e o que precisam daqui. Se uma faltar (instalação
--- incompleta), o resto do plugin carrega e o diagnóstico diz qual faltou.
local function mixin(name, shared)
    local ok, err = pcall(function() require(name)(Dashboard, shared) end)
    if not ok then
        logger.warn("Repouso:", name, "não carregou:", err)
        Dashboard._missing_parts = (Dashboard._missing_parts or "") .. name .. ".lua: " .. tostring(err) .. "\n"
    end
end

---------------------------------------------------------------------------
-- Configurações
---------------------------------------------------------------------------
Dashboard.DEFAULTS = DEFAULTS

-- 5.4: tipo esperado das configurações sem padrão (as com padrão usam o tipo dele)
local SETTING_TYPES = {
    battery_log = "table", battery_panel = "table", calendar_rules = "table", known_calendars = "table",
    mindwtr_queue = "table", never_suggest = "table", news_groups = "table", news_read = "table",
    news_saved = "table", quote_skip = "table", hide_on_panel = "table", hide_on_lock = "table",
    mindwtr_cloud = "table", focus_today = "table", games_last = "table", page_order = "table", recipes_sort = "string", recipe_angle = "number", bookshelf_cards_off = "table", obsidian_cloud = "table", cache_trim_at = "number", last_update_check = "number",
    last_update_try = "number", news_last = "number", news_per_feed = "number", news_max_age = "number",
    panel_clock_step = "number", year_goal = "number", weather_lat = "number", settings_version = "number",
    weather_lon = "number",
    hide_words = "string", news_save_dir = "string", pirate_key = "string", ics_dir = "string",
    books_dir = "string", tbr_collection = "string", weather_city = "string",
    -- 7.31: um arquivo importado ou editado à mão deixava o painel sem abrir
    panel_task_groups_hidden = "table", countdown_list = "table", skip_today = "table", stand_power = "table",
    notes_pinned = "table", notes_recent = "table", games_picked = "table", recipes_inbox = "table",
    recipe_progress = "table", holiday_state = "string", update_available = "string", vault_text = "string",
    tls_text = "string", obsidian_vault = "string", obsidian_remote = "string", obsidian_note = "string",
    mindwtr_url = "string", mindwtr_folder = "string", mindwtr_user = "string", mindwtr_pass = "string",
    handnote_inkaway_path = "string", vault_last = "number", handnote_gap = "number",
}
Dashboard.SETTING_TYPES = SETTING_TYPES

--- Configuração guardada, ou o padrão. Um valor de tipo errado (arquivo
--- editado à mão, importado ou de outra versão) vale como ausente; número
--- guardado como texto ("30") é convertido.
function Dashboard:getSetting(key)
    local v = loadSettings():readSetting(key) -- 7.5.1: Obsidian desligado = sem cofre nem servidor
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

--- 7.28: toda gravação dos ajustes passa por aqui (repouso_store.lua).
function Dashboard.saveStore(st) return require("repouso_store").save(Dashboard, st) end

function Dashboard:setSetting(key, value)
    local st = loadSettings()
    -- 7.30: o mesmo valor não vai ao cartão de novo. Uma tabela sempre vai (pode
    -- ter mudado por dentro), e o que ficou pendente ou não gravou também
    local same = type(value) ~= "table" and st:readSetting(key) == value and not Dashboard._soft_dirty
    if value == nil then
        st:delSetting(key)
    else
        st:saveSetting(key, value)
    end
    if not same then Dashboard.saveStore(st) end -- 7.1: o que estava pendente vai junto
    -- 6.6.7: qualquer ajuste muda a assinatura do painel (a tela toda é
    -- atualizada, não só a faixa do relógio)
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
end

-- servidores, calendários e pastas: repouso_sources.lua
mixin(
    "repouso_sources",
    { CalendarStore = CalendarStore, DataStorage = DataStorage, Device = Device, Mindwtr = Mindwtr }
)

---------------------------------------------------------------------------
-- Ciclo de vida
---------------------------------------------------------------------------
-- configurações de versões antigas: repouso_migrate.lua
mixin("repouso_migrate", { Log = Log, Updater = Updater, loadSettings = loadSettings })

--- Idioma das telas (o escolhido, ou o do KOReader).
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
    if Dashboard._pending_smart then -- 7.27: instalação nova
        Dashboard._pending_smart = nil
        pcall(self.applyMode, self, "smart", nil, "lock")
    end
    pcall(Dashboard.resetSafeModeOnUpdate)
    pcall(Dashboard.applyLanguage)
    pcall(CalendarStore.ensureDir, self:icsDir())
    pcall(function() require("repouso_tls").file = self:icsDir() .. "/certificados.txt" end) -- 7.21
    if not Log.dir then
        Log.setDir(self:icsDir())
        pcall(function() require("repouso_recipe_server").sweep() end) -- 7.26: a regra do firewall que uma queda deixou
        pcall(function()
            local model = Device.model or (Device.getDeviceModel and Device:getDeviceModel()) or "?"
            local avail = Dashboard.memAvailableKB and Dashboard.memAvailableKB()
            Log.info("início: Repouso " .. tostring(Updater.installed() or "?") .. " · " .. tostring(model)
                .. (Dashboard.noFramework() and " · sem framework" or "")
                .. (avail and string.format(" · %d MB livres", math.floor(avail / 1024)) or "")
                .. (self:getSetting("safe_screensaver") and " · modo seguro ligado" or ""))
        end)
    end
    -- 5.5: o KOReader fechou no meio de um preparo do Repouso? (uma vez por sessão)
    if not Dashboard._activity_checked and type(self.checkLastActivity) == "function" then
        Dashboard._activity_checked = true
        local okc, closed = pcall(self.checkLastActivity, self)
        -- 5.6: fechou no meio de um preparo do Repouso: nesta sessão nada de
        -- preparos em segundo plano (a tela de descanso funciona igual)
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
    -- ao abrir o KOReader com internet: avisa de versão nova (uma vez por sessão)
    if not Dashboard._start_notice then
        Dashboard._start_notice = true
        self:scheduleUpdateNotice(15)
        -- 5.4.3: ao abrir NÃO confere o serviço do framework: o KOReader
        -- acabou de criá-lo, e registrar um segundo com o mesmo nome no mesmo
        -- processo pode derrubar o KOReader. Só ao acordar (onResume).
        if Dashboard.noFramework() and Device.isKindle and Device:isKindle() and not self:getSetting("nofw_warned") then
            self:setSetting("nofw_warned", true)
            UIManager:scheduleIn(4, function() pcall(Dashboard.warnNoFramework) end)
        end
    end
    Dashboard.patchScreensaver()
    -- outros plugins (ex.: SimpleUI, carregado depois por ordem alfabética)
    -- podem interceptar a tela de descanso por cima da nossa: reaplica
    -- depois que todos os plugins terminaram de carregar
    UIManager:nextTick(function()
        pcall(Dashboard.patchScreensaver)
        pcall(function() require("repouso_memory").conductor() end)
        -- ações rápidas do SimpleUI (Repouso, Agenda, Clima)
        local SUI = require("repouso_simpleui")
        local function reg() return SUI.register(function() return Dashboard.findInstance() end) end
        local ok, n = pcall(reg)
        -- se o SimpleUI ainda não carregou o módulo, tenta de novo um pouco depois
        if not (ok and n > 0) then UIManager:scheduleIn(3, function() pcall(reg) end) end
    end)
    -- prepara sugestões e o trecho do dia com folga, longe da hora de bloquear
    self:scheduleWarm(8)

    local PluginShare = require("pluginshare")
    PluginShare.repouso = {
        -- abre o painel
        show = function() if Dashboard.current then Dashboard.current:showStandby() end end,
        -- devolve o widget de tela cheia (mode = "standby" | "screensaver")
        build = function(mode) return Dashboard.current and Dashboard.current:buildView(mode) end,
        -- dados crus, para quem quiser montar o próprio módulo/visual
        getEvents = function() return Dashboard.current and Dashboard.current:buildContext("standby").events end,
        getSuggestions = function() return Dashboard.current and Dashboard.current:buildContext("standby").books end,
        getWeather = function() return Dashboard.current and Weather.load(Dashboard.current:icsDir()) end,
    }
end

function Dashboard:onCloseWidget()
    self._closed = true
    pcall(Dashboard.flushSoft, true) -- 7.1: carimbos pendentes
    self:cancelWake()
    -- solta o pré-cálculo agendado: não segura o leitor fechado na memória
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

-- Momentos em que garantimos ficar por cima de outras interceptações
function Dashboard:onReaderReady()
    Dashboard.markBusy(8) -- o leitor ainda está paginando
    Dashboard.current = self
    Dashboard.patchScreensaver(); pcall(self.hideJornal, self)
    -- 5.4.2: o primeiro bloqueio com o livro já encontra tudo pronto
    Dashboard._warm_reading_at = nil
    self:onPageUpdate()
    -- 5.8: a capa do bloqueio, uma vez por livro, com o leitor já parado
    pcall(self.scheduleLockCover, self)
end
function Dashboard:onFlushSettings() Dashboard.patchScreensaver() end
-- 5.9: desligar ou reiniciar o aparelho encerra os downloads em andamento
-- (o processo separado não fica sozinho gravando arquivos)
function Dashboard:onPowerOff() require("repouso_bg").cancelAll("desligando"); pcall(Dashboard.flushSoft, true) end
Dashboard.onReboot = Dashboard.onPowerOff
-- 7.24: outro plugin pede memória ("soft" ou "critical"; ex.: o Memory Conductor do Storefront)
function Dashboard:onMemoryReclaim(level)
    Dashboard._prep = nil -- 7.28: o que foi solto pede um preparo novo
    require("repouso_memory").reclaim(level)
end
function Dashboard:onSuspend()
    Dashboard._suspended = true -- downloads automáticos em andamento param na próxima etapa
    self:cancelWake()
    Log.asleep = true -- 7.1: o registro espera acordar para ir ao disco
    -- painel aberto ao bloquear: o tempo dormindo não conta como painel
    if Dashboard._panel_open then pcall(self.panelBattery, self, "suspend") end
    Dashboard.patchScreensaver()
    pcall(Dashboard.releaseFrameworkFlag)
end

--- Instância viva do plugin: a atual, ou a do leitor / biblioteca abertos.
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

--- 7.24: os nomes das ações, no idioma escolhido.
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
    -- 6.1: leitura da semana e o livro em leitura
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

-- Livro terminado/fechado: as sugestões mudam
function Dashboard:onCloseDocument()
    -- 6.6.6: capítulo e último grifo guardados antes de o livro fechar
    pcall(self.rememberReading, self); pcall(self.hideJornal, self, true)
    BookAdvisor.invalidate(); Dashboard.scheduleWarmAny(3)
    -- livro fechado: a atualização automática adiada durante a leitura acontece agora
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

--[[ Trabalho em segundo plano (download, sugestões) trava a tela por alguns
     segundos num Kindle. Enquanto o usuário interage (acabou de acordar,
     está abrindo um livro), esse trabalho espera. ]]
Dashboard.busy_until, Dashboard.BUSY_MAX = 0, 60
function Dashboard.markBusy(secs)
    Dashboard.busy_until = math.max(Dashboard.busy_until, os.time() + (secs or 15))
end
function Dashboard.whenIdle(fn)
    local wait = Dashboard.busy_until - os.time()
    -- 7.31: mais que isso é a hora do Kindle que voltou (a espera durava até ela alcançar)
    if wait > Dashboard.BUSY_MAX then Dashboard.busy_until, wait = 0, 0 end
    if wait > 0 then
        UIManager:scheduleIn(wait + 1, function() Dashboard.whenIdle(fn) end)
    else
        Safe.background("tarefa em segundo plano", fn)
    end
end

function Dashboard:onResume()
    Dashboard._suspended = nil
    Log.asleep = nil
    Dashboard.lock_light = nil; pcall(Dashboard.logWake)
    if self.standby_screen and not self.standby_screen.static then pcall(self.panelBattery, self, "open") end
    -- sem framework: o Kindle derrubou o serviço "framework iniciado" ao
    -- dormir; sem ele o próximo bloqueio não chega ao KOReader
    if Dashboard.noFramework() then
        UIManager:scheduleIn(1, function() pcall(Dashboard.checkFrameworkFlag) end)
    end
    -- o primeiro toque depois de acordar (ex.: abrir um livro) vem antes
    Dashboard.markBusy(10)
    -- 6.2: grifo em rodízio: o próximo bloqueio mostra outro trecho (só memória)
    pcall(self.rotateQuote, self)
    self:scheduleWake()
    pcall(self.scheduleLockCover, self) -- 7.26.1: bloqueou antes de a capa ficar pronta
    self:scheduleWarm(6, true)
end

--- 7.28: o trabalho de depois de acordar, um só por vez. Bloqueou antes: não roda, e
--- o próximo acordar marca de novo (a fila, os dados velhos e a bateria esperam).
--- 20 s: tempo de o Wi-Fi reconectar de verdade depois de acordar.
Dashboard.WAKE_SECS = 20
function Dashboard:cancelWake()
    if self._wake_fn then UIManager:unschedule(self._wake_fn) end
    self._wake_fn, self._wake_mark = nil, nil
end
function Dashboard:scheduleWake()
    self:cancelWake()
    local mark = {} -- (o whenIdle pode esperar mais: a vez antiga não vale)
    self._wake_mark = mark
    self._wake_fn = function()
        self._wake_fn = nil
        Dashboard.whenIdle(function()
            if self._closed or Dashboard._suspended or self._wake_mark ~= mark then return end
            self._wake_mark = nil
            pcall(self.afterWake, self) -- bateria, limpeza do dia (repouso_news)
            self:autoRefresh()
            self:sendLeftover()
        end)
    end
    UIManager:scheduleIn(Dashboard.WAKE_SECS, self._wake_fn)
end

-- preparo do bloqueio (caches): repouso_warm.lua
mixin("repouso_warm", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Extras = Extras, Log = Log, Mindwtr = Mindwtr,
    RSS = RSS, UIManager = UIManager, Weather = Weather, logger = logger, TbrList = TbrList,
})

--- 7.22: bloqueou antes de a fila do Mindwtr sair e o Wi-Fi não caiu: vai agora.
function Dashboard:sendLeftover()
    local Queue = require("repouso_mwqueue")
    if #Queue.ready(self) == 0 or not self:mindwtrConfigured() then return end
    local Panels = require("repouso_panels")
    if Panels.isOnline() then Panels.sendSoon(self) end
end

function Dashboard:onNetworkConnected()
    UIManager:scheduleIn(2, function() Dashboard.whenIdle(function()
        if self._closed then return end
        -- 5.3.1: rede nova: a falha de antes não vale mais
        local HttpClient = require("repouso_http")
        HttpClient.markUp()
        if Dashboard._suspended then return end -- 7.28: bloqueado, nada de rede: vai ao acordar
        -- 5.2: primeiro o que ficou na fila do Mindwtr sem Wi-Fi (7.3: no
        -- processo separado, pela etapa das tarefas; antes era aqui na tela)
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

--- 5.2: envia ao Mindwtr o que ficou na fila (Feita, Amanhã, + Nova sem Wi-Fi).
--- Só com Wi-Fi conectado e o Kindle acordado; uma vez por vez.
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
    -- 5.4: a janela Tarefas mostra quando a fila não conseguiu enviar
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
-- Dados
---------------------------------------------------------------------------
-- capas e sugestões: repouso_data.lua; X-Ray: repouso_xray.lua; dados da tela: repouso_context.lua
local scaled_cache = {}
mixin("repouso_data", { BookAdvisor = BookAdvisor, Device = Device, Extras = Extras, Safe = Safe, TbrList = TbrList,
    cover_cache = cover_cache, scaled_cache = scaled_cache, logger = logger })
mixin("repouso_xray", { T = T, UIManager = UIManager })
mixin("repouso_handnote_lock", {}) -- 7.7: notas à mão no bloqueio
mixin("repouso_context", {
    CalendarStore = CalendarStore, DashboardView = DashboardView, Device = Device, Extras = Extras,
    Mindwtr = Mindwtr, RSS = RSS, T = T, Weather = Weather, loadSettings = loadSettings, logger = logger,
})

--- KOReader iniciado sem o framework do Kindle ("KOReader (no framework)"
--- no KUAL): mais memória livre; o registro e o diagnóstico mostram.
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

--- Aviso (uma vez só) sobre o modo sem framework.
function Dashboard.warnNoFramework()
    Log.info("aviso: KOReader sem framework")
    UIManager:show(InfoMessage:new{ text = Dashboard.NOFW_WARNING, timeout = 15 })
end

--- Como sair da tela de descanso, pela configuração do KOReader
--- (Proteção de tela › Manter a tela de descanso).
function Dashboard.unlockHint()
    local delay
    pcall(function() delay = G_reader_settings:readSetting("screensaver_delay") end)
    if delay == "tap" then return T("Bloqueado · toque na tela para voltar") end
    if delay == "gesture" then return T("Bloqueado · faça o gesto de saída para voltar") end
    -- 6.1: com a janela de toque ao acordar, dá para abrir um item logo depois
    local plugin = Dashboard.findInstance and Dashboard.findInstance()
    if plugin and plugin:getSetting("tap_actions") and (tonumber(plugin:getSetting("lock_tap_secs")) or 0) > 0
        and (delay == nil or delay == "disable") then
        return T("Bloqueado · aperte o botão de ligar e toque num item")
    end
    return T("Bloqueado · aperte o botão de ligar para voltar")
end

--- "bloqueio 0,6 s" / "bloqueio lento: 2,4 s" (ou nil).
function Dashboard:lockText()
    local ms = Dashboard.diag.timing_ms
    if not ms then return nil end
    local slow = ms >= (tonumber(self:getSetting("lock_slow_ms")) or 2000)
    local show = self:getSetting("show_lock_time")
    -- o aviso automático de bloqueio lento some depois de 3 horas
    if slow and not show and os.time() - (Dashboard.diag.timing_at or 0) > 3 * 3600 then return nil end
    if not slow and not show then return nil end
    local secs = string.format("%.1f", ms / 1000):gsub("%.", ",")
    return (slow and "bloqueio lento: " or "bloqueio ") .. secs .. " s", slow
end

function Dashboard:buildView(mode, opts)
    local ctx = self:buildContext(mode)
    ctx.section_cache = opts and opts.section_cache or nil
    if mode == "standby" then
        ctx.pages = DashboardView.pagesIn(self:getSetting("page_order"))
        local page = opts and opts.page or "today"
        if page ~= "today" then
            ctx.page = page
            local ok, err = pcall(self.pageData, self, ctx, page, ctx.now)
            if not ok then logger.warn("Repouso: página " .. tostring(page) .. ":", err) end
        end
    end
    return DashboardView.build(ctx)
end

local function isConnected()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return false end
    local ok2, connected = pcall(NetworkMgr.isConnected, NetworkMgr)
    return ok2 and connected
end

--- O Wi-Fi está ligado? (nil: não dá para saber)
local function wifiOn()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok or type(NetworkMgr) ~= "table" or not NetworkMgr.isWifiOn then return nil end
    local ok2, on = pcall(NetworkMgr.isWifiOn, NetworkMgr)
    if not ok2 then return nil end
    return on and true or false
end
Dashboard.wifiOn = wifiOn

-- atualização do plugin e downloads: repouso_sync.lua
mixin("repouso_sync", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Extras = Extras, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, RSS = RSS, Safe = Safe, UIManager = UIManager, Updater = Updater,
    Weather = Weather, isConnected = isConnected, logger = logger,
})

---------------------------------------------------------------------------
-- Telas
---------------------------------------------------------------------------
function Dashboard:showStandby(origin, page)
    if self.standby_screen then return end
    -- passos no registro (gravados na hora): se o KOReader fechar, a última
    -- linha diz onde parou
    local t0 = Dashboard.nowMs and Dashboard.nowMs() or 0
    pcall(function()
        local okm, mem = pcall(Dashboard.memoryText)
        Log.info("painel: abrindo" .. (origin and (" (" .. origin .. ")") or "")
            .. (self.ui and self.ui.document and " · livro aberto" or " · biblioteca")
            .. (okm and mem and (" · " .. tostring(mem)) or ""))
    end)
    -- com pouca memória livre (ex.: a tela inicial do SimpleUI aberta com as
    -- capas dela), libera as capas guardadas antes de montar
    pcall(Dashboard.relieveMemory)
    local DashboardScreen = require("repouso_screen")
    self.standby_screen = DashboardScreen:new{ plugin = self, page = page }
    pcall(function() Log.info(string.format("painel: montado em %d ms", math.floor(Dashboard.nowMs() - t0))) end)
    UIManager:show(self.standby_screen, "full")
    -- primeira tela da manhã: resumo do dia por cima (uma vez por dia)
    local morning = false
    local okm, shown = pcall(self.maybeMorning, self)
    if okm then morning = shown end
    -- com o resumo aberto, o aviso de versão espera um pouco mais
    self:scheduleUpdateNotice(morning and 20 or 3)
end

-- 5.4: o resto do painel, por assunto, em arquivos próprios (antes tudo
-- aqui, com 2.700 linhas). Todos recebem as mesmas peças.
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
mixin("repouso_autolock", {}) -- 7.26: a tela de descanso Automática (depois de context e modes)

-- tela de descanso: repouso_lock.lua. Se não carregar, o Kindle bloqueia com a
-- imagem do KOReader e o resto do plugin continua funcionando.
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

-- diagnóstico, relatório e memória: repouso_diag.lua
mixin("repouso_diag", {
    CalendarStore = CalendarStore, Device = Device, InfoMessage = InfoMessage, Log = Log, Safe = Safe,
    UIManager = UIManager, cover_cache = cover_cache, scaled_cache = scaled_cache,
})

-- ajudantes do menu (números, opções, pastas, cidade): repouso_settings.lua
mixin("repouso_settings", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather,
})

---------------------------------------------------------------------------
-- 3.5: resumo da manhã (primeira tela do dia, entre 5 h e 11 h)
---------------------------------------------------------------------------
-- exportar e importar as configurações: repouso_export.lua
mixin("repouso_export", {
    BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage,
    Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather,
    loadSettings = loadSettings,
})

-- o menu fica em repouso_menu.lua; se faltar (instalação manual incompleta),
-- o plugin continua funcionando e o menu explica como resolver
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

-- Eventos do KOReader protegidos: um erro aqui vira aviso, não fecha o programa.
for _, name in ipairs({
    "onReaderReady", "onFlushSettings", "onSuspend", "onCloseDocument", "onEndOfBook", "onPageUpdate",
    "onResume", "onNetworkConnected", "onCloseWidget", "onDispatcherRegisterActions", "onPowerOff", "onReboot",
    "onMemoryReclaim",
}) do
    local fn = Dashboard[name]
    if type(fn) == "function" then
        -- 5.9: eventos que todos os plugins recebem: o Repouso nunca os
        -- consome (devolver true pararia o evento antes dos outros plugins)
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

-- 5.9: nome próprio para os módulos do Repouso acharem o plugin. O KOReader
-- carrega o main.lua de cada plugin com dofile, então "main" não é o
-- Repouso (e pode ser o módulo de outro plugin que use esse nome).
package.loaded["repouso_main"] = Dashboard

return Dashboard
