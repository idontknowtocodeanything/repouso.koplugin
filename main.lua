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

local DataStorage = require("datastorage")
local Device = require("device")
local Dispatcher = require("dispatcher")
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
local RSS = setmetatable({}, { __index = function(_, k) return require("repouso_rss")[k] end })
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local DEFAULTS = {
    screensaver_enabled = true,
    ics_dir = nil,              -- nil = <koreader>/repouso
    ics_urls = {},
    days_ahead = 7,
    max_events = 8,
    show_location = true,
    auto_refresh_hours = 6,
    last_fetch = 0,
    books_dir = nil,            -- nil = pasta inicial (home) do KOReader
    book_count = 3,
    show_covers = true,
    show_current = true,        -- widget "Lendo agora"
    next_source = "auto",       -- "auto" (Quero ler + sugestões) | "tbr" (só Quero ler) | "algo"
    tbr_collection = nil,       -- nil = detectar (SimpleUI / coleção "Quero ler")
    theme = "auto",             -- "auto" (segue o modo noturno) | "light" | "dark" | "sun" | "night_hours"
    night_from = 21,            -- tema escuro em horário fixo: início
    night_to = 7,               -- ... e fim
    max_scan = 400,
    keep_awake = "charging",    -- "never" | "charging" | "always"
    full_refresh_every = 15,    -- minutos
    clock_size = "medium",
    clock_bold = true,
    show_battery = true,
    show_weather = true,
    weather_city = nil,         -- nome exibido
    weather_lat = nil,
    weather_lon = nil,
    weather_refresh_hours = 2,
    weather_provider = "auto",  -- "auto" (Pirate Weather se houver chave) | "openmeteo" | "pirate"
    pirate_key = nil,           -- digitada no Kindle; ou em repouso/pirateweather.txt
    forecast_days = 3,          -- colunas de previsão (dias seguintes a hoje)
    -- seções
    show_agenda = true,
    show_books = true,
    section_order = "agenda",   -- "agenda" (agenda em cima) | "books" (livros em cima)
    show_stats = true,          -- tempo lido hoje / sequência / tempo restante
    show_quote = true,          -- trecho grifado do dia
    show_calendar_tags = true,  -- etiqueta do calendário em cada evento
    tap_actions = true,         -- tocar em livro abre; tocar na agenda mostra a semana
    update_check = true,        -- procurar nova versão do plugin (1x por dia, com Wi-Fi)
    show_icons = true,          -- ícones do clima
    daily_goal_min = 30,        -- meta diária de leitura (0 = desligada)
    show_today_line = true,     -- "3 eventos hoje · próximo 14:00 ..." sob a data
    reminder_min = 15,          -- lembrete antes de eventos (painel; 0 = desligado)
    screensaver_today_only = false, -- tela de descanso: só a agenda de hoje, letras maiores
    show_pace = true,           -- "termina em ~N dias" no livro atual
    reading_cards = true,       -- painel: cartões Hoje / Média diária / Sequência
    weather_graph = true,       -- bloco do clima: gráfico das próximas 12 h no lugar dos dias
    week_bars = true,           -- página Semana: minutos lidos em cada dia, em barras
    -- tarefas do Mindwtr (sincronização WebDAV, só leitura)
    mindwtr_cloud = nil,        -- servidor do Armazenamento em nuvem: { name, address } (sem senha)
    mindwtr_folder = nil,       -- pasta do Mindwtr nesse servidor ("/mindwtr")
    mindwtr_url = nil,          -- configuração manual: pasta WebDAV do Mindwtr (ou endereço do data.json)
    mindwtr_user = nil,
    mindwtr_pass = nil,
    mindwtr_today_line = true,  -- "2 tarefas para hoje" no resumo de hoje
    mindwtr_in_agenda = true,   -- tarefas com prazo também aparecem na agenda
    mindwtr_checklist_line = true, -- itens pendentes da lista da tarefa em foco, sob as tarefas
    show_holidays = true,       -- feriados nacionais na agenda (calculados, sem rede)
    rain_reminder = true,       -- "leve guarda-chuva" no lembrete de evento com local
    locked_clock = "lock",      -- tela de descanso: "lock" (bloqueado às), "none" (sem hora), "clock"
    weather_alerts = true,      -- aviso de calor/frio (e UV muito alto) no lugar de sensação e umidade
    alert_hot = 35,
    alert_cold = 8,
    partial_clock = true,       -- painel: a cada minuto atualiza só a faixa do relógio
    battery_saver = "auto",     -- painel: "off" | "on" | "auto" (fora da tomada e com pouca bateria)
    battery_saver_below = 20,   -- "auto": liga com a bateria em até N %
    news_font = 3,              -- letra da leitura das notícias (índice em Panels.NEWS_FONTS)
    focus_mode = false,         -- modo foco de leitura (esconde agenda e tarefas no horário)
    focus_from = 20,
    focus_to = 23,
    mindwtr_last = 0,           -- último download bem-sucedido
    -- 3.5
    morning_summary = true,     -- resumo do dia na primeira tela da manhã
    show_week_goal = true,      -- tela de descanso: leitura da semana contra a meta
    travel_mode = false,        -- sem clima e sem downloads automáticos
    calendar_marker = "name",   -- "name" (nome do calendário) | "symbol" (●, ◆, ▲…)
    show_lock_time = false,     -- tempo do último bloqueio no canto do painel
    lock_slow_ms = 2000,        -- acima disso, o aviso aparece mesmo desligado
    -- 3.7
    show_week_strip = true,     -- painel: os 7 dias com um ponto onde há evento
    side_tasks = true,          -- tarefas de hoje (nome) ao lado do clima, embaixo do relógio
    footer_lift = 0,            -- rodapé: subir em passos de 2% da altura (0–5)
    footer_gap = 1,             -- espaço entre o conteúdo e o rodapé: 0 pequeno, 1 médio, 2 grande
    task_reminder = true,       -- lembrete "Em 10 min" também para tarefas com hora
    hide_words = nil,           -- texto: palavras que escondem eventos da tela ("aniversário, …")
    hide_on_panel = nil,        -- { weather = true, ... }: seções escondidas só no painel
    hide_on_lock = nil,         -- ... e só na tela de descanso (bloqueado)
    auto_restart = true,        -- depois de atualizar, reinicia sozinho se estiver no painel
    -- 3.9
    lock_section_order = "same", -- tela de descanso: "same" (como no painel) | "agenda" | "books"
    lock_by_time = false,       -- à noite, a tela de descanso mostra só livro e leitura
    lock_night_from = 21,
    lock_night_to = 6,
    -- 3.10
    hide_declined = true,       -- esconde convites que você recusou
    show_tomorrow = true,       -- à noite, na tela de descanso: "Amanhã: 08:00 Reunião"
    show_battery_days = true,   -- "~12 dias" ao lado da bateria na tela de descanso
    battery_log = nil,          -- { {t, cap}, ... } amostras ao acordar (fora da tomada)
    -- 4.0
    lock_template = "full",     -- tela de descanso: "full" (completa) | "cover" (capa) | "minimal"
    font_size = "medium",       -- "small" | "medium" | "large"
    year_goal = 0,              -- livros por ano (0 = sem meta)
    lock_hint = true,           -- 4.8: tela de descanso com o rodapé "Bloqueado · como voltar"
    reading_insights = true,    -- 4.7: usa o Reading Insights (se instalado): janela, meta e contagem do ano
    panel_pages = true,         -- painel com páginas: Hoje, Semana, Tarefas
    language = "auto",          -- "auto" (o do KOReader) | "pt" | "en" | "es"
}

local lfs = require("libs/libkoreader-lfs")

local settings -- LuaSettings compartilhado entre instâncias (FM e Leitor)
local function loadSettings()
    if not settings then
        settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/repouso.lua")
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

---------------------------------------------------------------------------
-- Configurações
---------------------------------------------------------------------------
function Dashboard:getSetting(key)
    local v = loadSettings():readSetting(key)
    if v == nil then
        v = DEFAULTS[key]
        if type(v) == "table" then v = {} end
    end
    return v
end

function Dashboard:setSetting(key, value)
    if value == nil then
        loadSettings():delSetting(key)
    else
        loadSettings():saveSetting(key, value)
    end
    settings:flush()
end

--- Servidor escolhido no Armazenamento em nuvem do KOReader (ou nil).
function Dashboard:mindwtrCloudRef()
    local ref = self:getSetting("mindwtr_cloud")
    if type(ref) == "table" and type(ref.address) == "string" and ref.address:match("^https?://") then
        return ref
    end
end

function Dashboard:mindwtrConfigured()
    if self:mindwtrCloudRef() then return true end
    local u = self:getSetting("mindwtr_url")
    return type(u) == "string" and u:match("^https?://") ~= nil
end

--- Endereço, usuário e senha para baixar as tarefas (ou nil, erro).
--- Com um servidor do Armazenamento em nuvem, usuário e senha são lidos de lá
--- na hora: trocar a senha no KOReader vale também para o Repouso.
function Dashboard:mindwtrSource()
    local ref = self:mindwtrCloudRef()
    if ref then
        local srv = Mindwtr.findCloud(ref, Mindwtr.cloudServers())
        if not srv then
            return nil, "o servidor \"" .. tostring(ref.name or ref.address)
                .. "\" não está mais no Armazenamento em nuvem do KOReader"
        end
        return Mindwtr.joinUrl(srv.address, self:getSetting("mindwtr_folder") or srv.folder), srv.username, srv.password
    end
    local u = self:getSetting("mindwtr_url")
    if type(u) ~= "string" or not u:match("^https?://") then return nil, "endereço WebDAV não definido" end
    return u, self:getSetting("mindwtr_user"), self:getSetting("mindwtr_pass")
end

function Dashboard:icsDir()
    return self:getSetting("ics_dir") or (DataStorage:getDataDir() .. "/repouso")
end

--- Todas as URLs: as do menu + as do arquivo calendarios.txt (sem repetir).
function Dashboard:calendarUrls()
    local all, seen = {}, {}
    local from_file, labels = {}, {}
    local ok, file_urls, file_labels = pcall(CalendarStore.fileUrls, self:icsDir())
    if ok then from_file, labels = file_urls, file_labels or {} end
    self._cal_labels = labels
    for _, list in ipairs{ self:getSetting("ics_urls"), from_file } do
        for _, u in ipairs(list) do
            if not seen[u] then
                seen[u] = true
                table.insert(all, u)
            end
        end
    end
    return all, labels
end

function Dashboard:booksDir()
    local dir = self:getSetting("books_dir")
    if dir then return dir end
    dir = G_reader_settings and G_reader_settings:readSetting("home_dir")
    if dir then return dir end
    local ok, fmu = pcall(require, "apps/filemanager/filemanagerutil")
    if ok and fmu.getDefaultDir then return fmu.getDefaultDir() end
    return Device.home_dir or "/mnt/us/documents"
end

---------------------------------------------------------------------------
-- Ciclo de vida
---------------------------------------------------------------------------
-- opções que saíram (3.7.0 "Fora da leitura"): apagadas uma vez
local REMOVED_KEYS = { "open_on_close", "open_on_resume", "open_on_start", "screensaver_not_reading",
    "countdowns", "countdown_days", -- a contagem regressiva saiu na 4.0.2
    "mindwtr_write" } -- 4.5.0: tarefas só leitura (marcar como feita saiu)

--- Versão nova: o modo seguro ligado sozinho (depois de uma falha) é
--- desligado uma vez, para a versão corrigida mostrar a tela completa.
--- O ligado à mão no menu ("manual") fica como está.
function Dashboard.resetSafeModeOnUpdate()
    local st = loadSettings()
    local ver = tostring(Updater.installed() or "?")
    if st:readSetting("safe_checked_version") == ver then return false end
    st:saveSetting("safe_checked_version", ver)
    local safe = st:readSetting("safe_screensaver")
    local cleared = false
    if safe and safe ~= "manual" then
        st:delSetting("safe_screensaver")
        cleared = true
    end
    pcall(st.flush, st)
    return cleared
end

function Dashboard.cleanRemovedSettings()
    local st = loadSettings()
    local n = 0
    for _, k in ipairs(REMOVED_KEYS) do
        if st:readSetting(k) ~= nil then st:delSetting(k); n = n + 1 end
    end
    if n > 0 then st:flush() end
    return n
end

--- Idioma das telas. Quem já usava o plugin antes da 4.0 continua em
--- português (mesmo com o KOReader em inglês); instalações novas seguem o KOReader.
function Dashboard.applyLanguage()
    local s = loadSettings()
    if s:readSetting("language") == nil then
        local had = false
        for k in pairs(s.data or {}) do if k ~= "language" then had = true; break end end
        if had then s:saveSetting("language", "pt"); pcall(s.flush, s) end
    end
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and I18n then I18n.setLanguage(Dashboard.getSetting(Dashboard, "language")) end
end

function Dashboard:init()
    pcall(function() logger.info("Repouso: versão", Updater.installed() or "?") end)
    loadSettings()
    pcall(Dashboard.cleanRemovedSettings)
    pcall(Dashboard.resetSafeModeOnUpdate)
    pcall(Dashboard.applyLanguage)
    pcall(CalendarStore.ensureDir, self:icsDir())
    if not Log.dir then
        Log.setDir(self:icsDir())
        pcall(function()
            local model = Device.model or (Device.getDeviceModel and Device:getDeviceModel()) or "?"
            local avail = Dashboard.memAvailableKB and Dashboard.memAvailableKB()
            Log.info("início: Repouso " .. tostring(Updater.installed() or "?") .. " · " .. tostring(model)
                .. (Dashboard.noFramework() and " · sem framework" or "")
                .. (avail and string.format(" · %d MB livres", math.floor(avail / 1024)) or "")
                .. (self:getSetting("safe_screensaver") and " · modo seguro ligado" or ""))
        end)
    end
    self:onDispatcherRegisterActions()
    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end
    Dashboard.current = self
    -- ao abrir o KOReader com internet: avisa de versão nova (uma vez por sessão)
    if not Dashboard._start_notice then
        Dashboard._start_notice = true
        self:scheduleUpdateNotice(15)
        if Dashboard.noFramework() then
            UIManager:scheduleIn(3, function() pcall(Dashboard.keepFrameworkFlag) end)
        end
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
    -- solta o pré-cálculo agendado: não segura o leitor fechado na memória
    if self._warm_fn then pcall(UIManager.unschedule, UIManager, self._warm_fn); self._warm_fn = nil end
    if Dashboard.current == self then Dashboard.current = nil end
end

-- Momentos em que garantimos ficar por cima de outras interceptações
function Dashboard:onReaderReady()
    Dashboard.markBusy(8) -- o leitor ainda está paginando
    Dashboard.current = self
    Dashboard.patchScreensaver()
end
function Dashboard:onFlushSettings() Dashboard.patchScreensaver() end
function Dashboard:onSuspend()
    Dashboard._suspended = true -- downloads automáticos em andamento param na próxima etapa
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

function Dashboard:onDispatcherRegisterActions()
    Dispatcher:registerAction("repouso_show", {
        category = "none",
        event = "ShowRepouso",
        title = "Repouso: painel",
        general = true,
    })
    Dispatcher:registerAction("repouso_agenda", {
        category = "none", event = "ShowRepousoAgenda", title = "Repouso: agenda (14 dias)", general = true,
    })
    Dispatcher:registerAction("repouso_weather", {
        category = "none", event = "ShowRepousoWeather", title = "Repouso: previsão do tempo", general = true,
    })
    Dispatcher:registerAction("repouso_news", {
        category = "none", event = "ShowRepousoNews", title = "Repouso: notícias (RSS)", general = true,
    })
    Dispatcher:registerAction("repouso_tasks", {
        category = "none", event = "ShowRepousoTasks", title = "Repouso: tarefas do Mindwtr", general = true,
    })
    Dispatcher:registerAction("repouso_refresh", {
        category = "none",
        event = "RefreshRepouso",
        title = "Repouso: atualizar calendários e clima",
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
function Dashboard:onShowRepousoTasks() require("repouso_panels").showTasks(self); return true end

function Dashboard:onRefreshRepouso()
    self:refreshAll(false)
    return true
end

-- Livro terminado/fechado: as sugestões mudam
function Dashboard:onCloseDocument()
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
Dashboard.busy_until = 0
function Dashboard.markBusy(secs)
    Dashboard.busy_until = math.max(Dashboard.busy_until, os.time() + (secs or 15))
end
function Dashboard.whenIdle(fn)
    local wait = Dashboard.busy_until - os.time()
    if wait > 0 then
        UIManager:scheduleIn(wait + 1, function() Dashboard.whenIdle(fn) end)
    else
        Safe.background("tarefa em segundo plano", fn)
    end
end

function Dashboard:onResume()
    Dashboard._suspended = nil
    -- sem framework: o Kindle derrubou o serviço "framework iniciado" ao
    -- dormir; sem ele o próximo bloqueio não chega ao KOReader
    if Dashboard.noFramework() then
        UIManager:scheduleIn(1, function() pcall(Dashboard.keepFrameworkFlag) end)
    end
    -- o primeiro toque depois de acordar (ex.: abrir um livro) vem antes
    Dashboard.markBusy(10)
    -- (a instância do leitor pode ter fechado até lá: aí não faz nada)
    -- 20 s: tempo de o Wi-Fi reconectar de verdade depois de acordar
    UIManager:scheduleIn(20, function() Dashboard.whenIdle(function()
        if not self._closed then
            pcall(self.recordBattery, self)
            self:autoRefresh()
        end
    end) end)
    self:scheduleWarm(6)
end

--[[ Pré-cálculo: varrer a pasta de livros e os grifos leva alguns segundos
     num Kindle. Fazemos isso logo depois de abrir/acordar/fechar um livro,
     para que a tela de descanso só leia o que já está pronto. ]]
function Dashboard:warmCaches()
    if self._closed then return end
    -- relê a lista "para ler" aqui (fora do bloqueio): coleções podem ter mudado
    Dashboard._tbr_memo = nil
    pcall(Dashboard.relieveMemory)
    local ok, err = pcall(function()
        if self:mindwtrConfigured() then pcall(Mindwtr.load, self:icsDir()) end
        -- calendários: expande as repetições do dia agora, não na hora de bloquear
        if self:getSetting("show_agenda") then
            local urls, labels = self:calendarUrls()
            CalendarStore.upcoming(self:icsDir(), urls, self:getSetting("days_ahead"), os.time(), labels)
            -- agenda de 1 dia com "Amanhã" à noite: prepara também os 2 dias
            if Dashboard.agendaDays(self, 2) ~= tonumber(self:getSetting("days_ahead")) and self:getSetting("lock_by_time") then
                CalendarStore.upcoming(self:icsDir(), urls, 2, os.time(), labels)
            end
        end
        self:suggestions(false)
        pcall(self.yearGoal, self, os.time(), true)
        if self:getSetting("show_quote") then
            Extras.Highlight.today(BookAdvisor.history(30), BookAdvisor.getMeta, BookAdvisor.dailyPick)
        end
    end)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
end

--[[ 4.6.1: o "ensaio" automático do bloqueio (4.5.0) saiu. Ele montava a
     tela de descanso inteira fora da tela logo depois de fechar um livro,
     junto com a tela inicial do SimpleUI, e no Kindle Basic 3 isso fechava
     o KOReader. O primeiro bloqueio volta a montar a tela na hora; o
     pré-cálculo acima (sugestões, agenda, trecho) continua. ]]

function Dashboard:scheduleWarm(secs)
    if self._warm_fn then UIManager:unschedule(self._warm_fn) end
    self._warm_fn = function() self._warm_fn = nil; Dashboard.whenIdle(function() self:warmCaches() end) end
    UIManager:scheduleIn(secs or 5, self._warm_fn)
end

-- Ao fechar o livro a instância do leitor some: usa a que estiver viva depois.
function Dashboard.scheduleWarmAny(secs)
    UIManager:scheduleIn(secs or 3, function()
        Dashboard.whenIdle(function()
            local p = Dashboard.findInstance()
            if p then p:warmCaches() end
        end)
    end)
end

function Dashboard:onNetworkConnected()
    UIManager:scheduleIn(2, function() Dashboard.whenIdle(function()
        if not self._closed then self:autoRefresh() end
    end) end)
end

---------------------------------------------------------------------------
-- Dados
---------------------------------------------------------------------------
-- Capas já reduzidas ao tamanho da tela, por livro e tamanho: o painel
-- é montada a cada minuto e reduzir cada capa de novo custa no Kindle.
local scaled_cache = {}

--- Tamanho que cabe em w×h mantendo a proporção; um dos lados fica exato.
local function fitSize(bw, bh, w, h)
    if w / bw <= h / bh then
        return w, math.max(1, math.min(h, math.floor(bh * w / bw + 0.5)))
    end
    return math.max(1, math.min(w, math.floor(bw * h / bh + 0.5))), h
end
Dashboard._fitSize = fitSize

local function getCover(file, w, h)
    local c = cover_cache[file]
    if c == nil then
        c = BookAdvisor.getCover(file) or false
        cover_cache[file] = c
    end
    if not c or not w or not h then return c or nil end
    local key = file .. "|" .. w .. "x" .. h
    local sc = scaled_cache[key]
    if sc and sc.src == c then return sc.bb end
    local ok, scaled = pcall(function()
        local bw, bh = c:getWidth(), c:getHeight()
        local nw, nh = fitSize(bw, bh, w, h)
        if nw == bw and nh == bh then return c end
        local RenderImage = require("ui/renderimage")
        -- false: NÃO liberar a original. Sem ele o KOReader liberava a capa
        -- guardada no cache, e a próxima redução (outro tamanho, outra página
        -- do painel, tela de descanso) lia memória já liberada: capa listrada.
        return RenderImage:scaleBlitBuffer(c, nw, nh, false)
    end)
    if not ok or not scaled then return c end
    scaled_cache[key] = { src = c, bb = scaled }
    return scaled
end


-- Tira do cache as capas que saíram da tela. NUNCA chama bb:free(): uma tela
-- ainda aberta (tela de descanso, pré-visualização, painel) pode
-- estar usando a imagem, e pintar uma imagem já liberada derruba o KOReader
-- sem mensagem. As capas do BookInfoManager são liberadas pelo coletor de
-- lixo (setAllocated(1)) quando nenhum widget as usa mais.
local function pruneCovers(books, current)
    local keep = {}
    for _, b in ipairs(books) do keep[b.file] = true end
    if current and current.file then keep[current.file] = true end
    for file in pairs(cover_cache) do
        if not keep[file] then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if not keep[key:match("^(.*)|[^|]*$")] then scaled_cache[key] = nil end
    end
end

-- Arquivos a excluir das sugestões e o livro atual.
--- Livros que o usuário pediu para não sugerir (hoje / nunca).
function Dashboard:skippedBooks()
    local out = {}
    for f in pairs(self:getSetting("never_suggest") or {}) do out[f] = true end
    local today = self:getSetting("skip_today")
    if type(today) == "table" and today.day == os.date("%Y-%m-%d") then
        for _, f in ipairs(today.files or {}) do out[f] = true end
    end
    return out
end

function Dashboard:skipBook(file, forever)
    if forever then
        local never = self:getSetting("never_suggest") or {}
        never[file] = true
        self:setSetting("never_suggest", never)
    else
        local day = os.date("%Y-%m-%d")
        local today = self:getSetting("skip_today")
        if type(today) ~= "table" or today.day ~= day then today = { day = day, files = {} } end
        table.insert(today.files, file)
        self:setSetting("skip_today", today)
    end
    -- a lista nova é calculada em segundo plano, sem travar a tela
    BookAdvisor.invalidate()
    self:scheduleWarm(2)
end

function Dashboard:clearNeverSuggest()
    self:setSetting("never_suggest", nil)
    BookAdvisor.invalidate()
end

function Dashboard:currentAndExclude()
    local exclude = self:skippedBooks()
    if self.ui and self.ui.document and self.ui.document.file then
        exclude[self.ui.document.file] = true
    end
    local current
    if self:getSetting("show_current") then
        local okc, cur = pcall(BookAdvisor.current, self.ui)
        if okc and cur then
            current = cur
            exclude[cur.file] = true
        elseif not okc then
            logger.warn("Repouso: livro atual:", cur)
        end
    end
    return current, exclude
end

--- Sugestões de leitura. `allow_stale`: aceita a última lista calculada.
function Dashboard:suggestions(allow_stale, exclude)
    if not exclude then
        local _
        _, exclude = self:currentAndExclude()
    end
    local tbr = {}
    if self:getSetting("next_source") ~= "algo" then
        -- no bloqueio reaproveita a lista lida há pouco (evita ler coleções
        -- e configurações de outros plugins na hora de mostrar a tela)
        local coll = self:getSetting("tbr_collection")
        local memo = Dashboard._tbr_memo
        -- no painel (a cada minuto) também: ler as configurações do
        -- SimpleUI e as coleções toda hora custa; 10 min de folga bastam
        if memo and memo.coll == coll and os.time() - memo.at < (allow_stale and 1800 or 600) then
            tbr = memo.files
        else
            local okt, files = pcall(TbrList.get, coll)
            if okt and files then tbr = files end
            Dashboard._tbr_memo = { coll = coll, at = os.time(), files = tbr }
        end
    end
    return BookAdvisor.suggest{
        home_dir = self:booksDir(),
        count = self:getSetting("book_count"),
        exclude = exclude,
        max_scan = self:getSetting("max_scan"),
        source = self:getSetting("next_source"),
        tbr = tbr,
        allow_stale = allow_stale,
    }
end

-- partial_md5_checksum do livro (para achar o livro no banco de estatísticas)
local function bookMd5(ui, file)
    if ui and ui.doc_settings and ui.document and ui.document.file == file then
        local ok, v = pcall(ui.doc_settings.readSetting, ui.doc_settings, "partial_md5_checksum")
        if ok and v then return v end
    end
    local ok, DocSettings = pcall(require, "docsettings")
    if ok then
        local ok2, ds = pcall(DocSettings.open, DocSettings, file)
        if ok2 and ds then
            local v = ds:readSetting("partial_md5_checksum")
            if v then return v end
        end
    end
    local okU, util = pcall(require, "util")
    if okU and util.partialMD5 then
        local ok3, v = pcall(util.partialMD5, file)
        if ok3 then return v end
    end
    return nil
end

--[[ Seções por modo. A opção geral (show_weather etc.) liga o recurso; cada
     modo pode esconder a seção: o painel (aberto por você) e a tela de
     descanso (Kindle bloqueado) mostram coisas diferentes. ]]
Dashboard.SECTIONS = {
    { key = "weather", master = "show_weather", text = "Clima" },
    { key = "agenda", master = "show_agenda", text = "Agenda" },
    { key = "week", master = "show_week_strip", needs = { "show_agenda" }, text = "Faixa da semana", lock_off = true },
    { key = "tasks", master = "mindwtr_today_line", needs = { "show_today_line" }, text = "Tarefas do dia (Mindwtr)" },
    { key = "books", master = "show_books", text = "Livros (Lendo agora e próximas)" },
    { key = "stats", master = "show_stats", text = "Estatísticas de leitura" },
    { key = "week_goal", master = "show_week_goal", needs = { "show_stats" }, goal = true, text = "Meta da semana", panel_off = true },
    { key = "year_goal", yearly = true, text = "Meta do ano (livros)" },
    { key = "quote", master = "show_quote", text = "Trecho grifado do dia" },
}
Dashboard.FONT_SCALES = { small = 0.9, medium = 1, large = 1.12 }
local SECTION_BY_KEY = {}
for _, s in ipairs(Dashboard.SECTIONS) do SECTION_BY_KEY[s.key] = s end
-- à noite (opção "tela de descanso pela hora"): só o livro e a leitura
local NIGHT_HIDDEN = { weather = true, agenda = true, week = true, tasks = true }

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
    if s.yearly and not self:effectiveYearGoal(os.date("*t").year) then return false end
    return true
end

function Dashboard:hiddenIn(mode, key)
    local h = loadSettings():readSetting(hiddenKey(mode))
    local v
    if type(h) == "table" then v = h[key] end
    if v == true or v == false then return v end
    local s = SECTION_BY_KEY[key]
    return (s and (mode == "screensaver" and s.lock_off or mode ~= "screensaver" and s.panel_off)) and true or false
end

function Dashboard:nightLock(now)
    if not self:getSetting("lock_by_time") then return false end
    local from, to = tonumber(self:getSetting("lock_night_from")) or 21, tonumber(self:getSetting("lock_night_to")) or 6
    local h = os.date("*t", now or os.time()).hour
    if from > to then return h >= from or h < to end
    return h >= from and h < to
end

function Dashboard:shows(mode, key, now)
    if not self:sectionEnabled(key) or self:hiddenIn(mode, key) then return false end
    if mode == "screensaver" and NIGHT_HIDDEN[key] and self:nightLock(now) then return false end
    return true
end

function Dashboard:setHiddenIn(mode, key, hidden)
    local h = {}
    for k, v in pairs(loadSettings():readSetting(hiddenKey(mode)) or {}) do h[k] = v end
    h[key] = hidden and true or false -- explícito: vale mesmo onde o padrão é esconder
    self:setSetting(hiddenKey(mode), h)
end

function Dashboard:buildContext(mode)
    local now = os.time()
    local dir = self:icsDir()
    local urls, labels = self:calendarUrls()
    local days = self:getSetting("days_ahead")

    -- modo foco de leitura: no horário escolhido, só relógio, clima e livros
    local focus = self:inFocusTime(now)
    local show_agenda = self:shows(mode, "agenda", now) and not focus
    local events = {}
    local hint
    if show_agenda then
        local ok, res = pcall(CalendarStore.upcoming, dir, urls, days, now, labels)
        if ok then events = self:dropSyncedEvents(res) else logger.warn("Repouso: calendário:", res) end
        events = self:filterCalendars(events, now)
        if #events == 0 and not CalendarStore.hasSources(dir, urls) then
            hint = "Coloque arquivos .ics em " .. dir .. " ou adicione uma URL em Repouso › Agenda e tarefas › Calendário (ou use a Configuração guiada)."
        end
    end

    -- agenda: resumo de hoje, lembrete e "só hoje" na tela de descanso
    local today_line, tasks_line, tasks_late, checklist_line, checklist_task, reminder, agenda_scale
    local side_tasks
    if show_agenda and #events > 0 then
        if self:getSetting("show_today_line") then today_line = Extras.Agenda.todayLine(events, now) end
        if mode == "standby" then
            local rev
            reminder, rev = Extras.Agenda.reminder(events, now, self:getSetting("reminder_min"))
            local okr, extra = pcall(self.rainReminder, self, rev, now)
            if okr and extra then reminder = reminder .. extra end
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
                reminder = string.format("Em %d min · Tarefa: %s", math.max(1, math.ceil((tev.start - now) / 60)), tev.summary or "")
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
    -- tarefas do Mindwtr no resumo de hoje (só lê o cache; nada de rede aqui)
    if not focus and self:getSetting("show_today_line") and self:shows(mode, "tasks", now) and self:mindwtrConfigured() then
        local okt, tasks, fetched = pcall(Mindwtr.load, dir)
        local sel = okt and tasks and Mindwtr.select(tasks, now) or nil
        -- linha própria, em forma de botão: o toque abre a janela de tarefas
        tasks_line, tasks_late = Mindwtr.todayText(sel)
        -- ao lado do clima, embaixo do relógio: as tarefas de hoje pelo nome
        if sel and self:getSetting("side_tasks") ~= false then
            side_tasks = {}
            local seen = {}
            for _, grp in ipairs({ sel.focus or {}, sel.today or {}, sel.next or {} }) do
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
        if tasks_line and self:getSetting("mindwtr_checklist_line") then
            local okc, line, item = pcall(Mindwtr.checklistLine, dir, sel, fetched)
            if okc then checklist_line, checklist_task = line, item end
        end
    end

    local current, exclude = self:currentAndExclude()
    local books = {}
    local show_books = self:shows(mode, "books")
    if show_books then
        -- na tela de descanso não recalcula (lento): usa a última lista
        books = self:suggestions(mode == "screensaver", exclude)
    else
        current = nil
    end
    pruneCovers(books, current)

    local stats
    local show_stats = self:shows(mode, "stats")
    if show_stats then
        local opts = { cards = (mode == "standby" and self:getSetting("reading_cards")) and true or nil }
        if current and current.page and current.pages then
            opts.md5 = bookMd5(self.ui, current.file)
            opts.page, opts.pages = current.page, current.pages
        end
        local key = tostring(opts.md5) .. ":" .. tostring(opts.page) .. ":" .. tostring(opts.cards)
        local cache = self._stats_cache
        if cache and cache.key == key and os.time() - cache.at < 120 then
            stats = cache.stats
        else
            local oks, st = pcall(Extras.Stats.get, opts)
            if oks then stats = st end
            self._stats_cache = { key = key, at = os.time(), stats = stats }
        end
        if current and stats and stats.left_secs then
            current.left_text = "faltam ~" .. Extras.Stats.formatDuration(stats.left_secs)
            local days_left = self:getSetting("show_pace") and Extras.Stats.daysToFinish(stats.left_secs, stats.avg_daily_secs)
            if days_left then
                current.left_text = "~" .. Extras.Stats.formatDuration(stats.left_secs)
                    .. (days_left == 1 and " · acaba hoje" or string.format(" · %d dias", days_left))
            end
        end
    end

    local quote
    if self:shows(mode, "quote") then
        local okq, q = pcall(Extras.Highlight.today, BookAdvisor.history(30), BookAdvisor.getMeta, BookAdvisor.dailyPick)
        if okq then quote = q end
    end


    local travel = self:getSetting("travel_mode")
    local show_weather = self:shows(mode, "weather", now) and not travel
    local weather, weather_hint
    if show_weather then
        if not self:getSetting("weather_lat") then
            weather_hint = "Defina sua cidade em Repouso › Clima."
        else
            local okw, w = pcall(Weather.load, dir)
            weather = okw and w or nil
        end
    end
    local lock_slow_flag
    local weather_alert = weather and (function()
        local ok, a = pcall(self.weatherAlert, self, weather, now)
        return ok and a or nil
    end)()

    return {
        mode = mode,
        now = now,
        show_weather = show_weather,
        travel_mode = travel,
        week_strip = week_strip,
        week_goal = self:shows(mode, "week_goal", now) and (function()
            local ok, wg = pcall(self.weekGoal, self, now); return ok and wg or nil end)() or nil,
        year_goal = self:shows(mode, "year_goal", now) and (function()
            local ok, yg = pcall(self.yearGoal, self, now, mode ~= "screensaver"); return ok and yg or nil end)() or nil,
        calendar_symbols = self:getSetting("calendar_marker") == "symbol" and (function()
            local names = {}
            for n in pairs(self:getSetting("known_calendars") or {}) do names[n] = true end
            for _, e in ipairs(events) do if e.calendar then names[e.calendar] = true end end
            return Dashboard.calendarSymbols(names)
        end)() or nil,
        lock_text = mode == "standby" and (function()
            local ok, t, slow = pcall(self.lockText, self)
            if ok and t then lock_slow_flag = slow; return t end
        end)() or nil,
        lock_slow = lock_slow_flag, -- (os campos da tabela são avaliados em ordem)
        weather = weather,
        weather_hint = weather_hint,
        weather_alert = weather_alert,
        weather_city = self:getSetting("weather_city"),
        forecast_days = self:getSetting("forecast_days"),
        show_agenda = show_agenda,
        -- painel sem agenda (escondida no painel): as tarefas ocupam o meio
        fill_tasks = (mode == "standby" and not show_agenda and not focus) and (function()
            if not (self:mindwtrConfigured() and self:shows(mode, "tasks", now)) then return nil end
            local okt, tasks = pcall(Mindwtr.load, dir)
            if not (okt and tasks) then return nil end
            local sel = Mindwtr.select(tasks, now)
            pcall(Mindwtr.selectMore, tasks, sel, now)
            for _, group in ipairs({ sel.focus, sel.today, sel.next, sel.later or {}, sel.waiting or {} }) do
                for _, it in ipairs(group) do it.due_text = Mindwtr.dueLabel(it, now) end
            end
            return sel
        end)() or nil,
        focus_mode = focus,
        show_books = show_books,
        section_order = (mode == "screensaver" and self:getSetting("lock_section_order") ~= "same")
            and self:getSetting("lock_section_order") or self:getSetting("section_order"),
        events = events,
        calendar_empty_hint = hint,
        calendar_tags = self:getSetting("show_calendar_tags") and (CalendarStore.calendar_count or 0) > 1,
        days_ahead = days,
        max_events = self:getSetting("max_events"),
        show_location = self:getSetting("show_location"),
        books = books,
        current_book = current,
        stats = stats,
        reading_cards = (mode == "standby" and show_stats and stats and self:getSetting("reading_cards")) and true or nil,
        weather_graph = self:getSetting("weather_graph") and true or nil,
        quote = quote,
        dark = self:isDarkRender(),
        show_covers = self:getSetting("show_covers") and not Dashboard.low_memory,
        continue_reading = mode == "standby" and not self:isReading() or nil,
        tomorrow_text = (mode == "screensaver" and self:getSetting("show_tomorrow") and self:nightLock(now)
            and self:sectionEnabled("agenda")) and (function()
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
        tasks_line = tasks_line,
        side_tasks = side_tasks,
        footer_lift = tonumber(self:getSetting("footer_lift")) or 0,
        footer_gap = tonumber(self:getSetting("footer_gap")) or 1,
        checklist_line = checklist_line,
        checklist_task = checklist_task,
        tasks_late = tasks_late,
        stale_text = (function() local ok, t = pcall(self.staleText, self, now); return ok and t or nil end)(),
        update_text = (mode == "standby" and self:getSetting("update_check")) and (function()
            local ok, v = pcall(self.pendingUpdate, self)
            return ok and v and ("nova versão " .. v) or nil
        end)() or nil,
        reminder = reminder,
        agenda_scale = agenda_scale,
        daily_goal_min = show_stats and self:getSetting("daily_goal_min") or 0,
        clock_size = self:getSetting("clock_size"),
        font_scale = Dashboard.FONT_SCALES[self:getSetting("font_size")] or 1,
        template = mode == "screensaver" and self:getSetting("lock_template") or nil,
        lock_hint = (mode == "screensaver" and self:getSetting("lock_hint") ~= false) and Dashboard.unlockHint() or nil,
        locked_clock = self:getSetting("locked_clock"),
        clock_bold = self:getSetting("clock_bold"),
    }
end

--- KOReader iniciado sem o framework do Kindle ("KOReader (no framework)"
--- no KUAL): mais memória livre; o registro e o diagnóstico mostram.
function Dashboard.noFramework()
    return os.getenv("STOP_FRAMEWORK") == "yes"
end

Dashboard.NOFW_WARNING = "KOReader aberto sem o framework do Kindle.\n\n"
    .. "Nesse modo, nos Kindles com firmware 5.x, o Kindle desliga ao dormir o serviço que avisa o KOReader do bloqueio. "
    .. "O Repouso o recria a cada vez que o Kindle acorda, para a tela de descanso e o botão de ligar continuarem funcionando.\n\n"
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
    return T("Bloqueado · aperte o botão de ligar para voltar")
end

--- O dashboard deve ser desenhado com cores invertidas?
--- "auto": não (o modo noturno do KOReader já inverte a tela inteira).
--- "dark": sim, a menos que o modo noturno já esteja invertendo.
--- "light": só se o modo noturno estiver ligado (inversão dupla = claro).
--- O tema escuro deveria estar ligado agora? (temas automáticos)
function Dashboard:wantsDark(now)
    now = now or os.time()
    local theme = self:getSetting("theme")
    if theme == "dark" then return true end
    if theme == "night_hours" or theme == "sun" then
        local from, to = tonumber(self:getSetting("night_from")) or 21, tonumber(self:getSetting("night_to")) or 7
        if theme == "sun" then
            local okw, data = pcall(Weather.load, self:icsDir())
            local rise, set = Weather.sunTimes(okw and data or nil, now)
            if rise and set then return now < rise or now >= set end
            from, to = 18, 6 -- sem previsão em cache: horário aproximado
        end
        local h = os.date("*t", now).hour
        if from > to then return h >= from or h < to end
        return h >= from and h < to
    end
    return false
end

function Dashboard:isDarkRender()
    local theme = self:getSetting("theme")
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    if theme == "auto" or theme == nil then return false end
    if theme == "light" then return night end
    -- escuro (fixo ou automático): se o modo noturno do KOReader já inverte
    -- a tela, o plugin desenha claro para o resultado continuar escuro
    local want = self:wantsDark()
    return want ~= night
end

---------------------------------------------------------------------------
-- 3.5: meta da semana, símbolos, tempo do bloqueio
---------------------------------------------------------------------------
--- Leitura dos últimos 7 dias contra 7× a meta diária (guardada por 10 min).
function Dashboard:weekGoal(now)
    local goal = tonumber(self:getSetting("daily_goal_min")) or 0
    if goal <= 0 or not self:getSetting("show_stats") or not self:getSetting("show_week_goal") then return nil end
    local c = Dashboard._week_cache
    if not (c and now - c.at < 600 and now >= c.at and c.goal == goal) then
        local ok, wk = pcall(Extras.Stats.week, {})
        c = { at = now, goal = goal, secs = ok and wk and tonumber(wk.total) or nil }
        Dashboard._week_cache = c
    end
    if not c.secs then return nil end
    return { secs = c.secs, goal_secs = goal * 60 * 7 }
end

local SYMBOLS = { "●", "◆", "▲", "■", "★", "○", "◇", "△", "□", "☆" }
--- { [calendário] = símbolo }, em ordem alfabética (estável entre os dias).
function Dashboard.calendarSymbols(names)
    local list, seen = {}, {}
    for n in pairs(names or {}) do
        if type(n) == "string" and n ~= "" and not seen[n] then seen[n] = true; list[#list + 1] = n end
    end
    table.sort(list)
    local map = {}
    for i, n in ipairs(list) do map[n] = SYMBOLS[(i - 1) % #SYMBOLS + 1] end
    return map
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

--- Meta de livros do ano: a do Repouso; em 0, a do Reading Insights (se ligado).
-- Devolve meta, origem ("repouso" | "ri") ou nil sem meta.
function Dashboard:effectiveYearGoal(year)
    local goal = tonumber(self:getSetting("year_goal")) or 0
    if goal > 0 then return goal, "repouso" end
    if self:getSetting("reading_insights") ~= false then
        local ok, g = pcall(function() return require("repouso_ri").yearGoal(year) end)
        if ok and g then return g, "ri" end
    end
    return nil
end

--- Livros terminados no ano contra a meta (contados fora do bloqueio, 1×/hora).
function Dashboard:yearGoal(now, compute)
    local year = os.date("*t", now).year
    local goal = self:effectiveYearGoal(year)
    if not goal then return nil end
    local c = Dashboard._year_cache
    local fresh = c and c.year == year and now >= c.at and now - c.at < 3600
    if not fresh and compute then
        -- com o Reading Insights, o mesmo número que ele mostra (cache dele, só leitura)
        local ok, n
        if self:getSetting("reading_insights") ~= false then
            ok, n = pcall(function() return require("repouso_ri").finishedCount(year) end)
            if not (ok and tonumber(n)) then ok, n = nil, nil end
        end
        if not ok then ok, n = pcall(BookAdvisor.finishedThisYear, now) end
        c = { at = now, year = year, done = ok and tonumber(n) or (c and c.year == year and c.done) or 0 }
        Dashboard._year_cache = c
    end
    if not (c and c.year == year) then return nil end
    return { year = year, done = c.done, goal = goal }
end


--- Dados só das páginas Semana, Tarefas e Leitura do painel.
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
        -- semana de leitura em barras (uma consulta ao banco de estatísticas)
        if self:getSetting("show_stats") and self:getSetting("week_bars") then
            local okw, wk = pcall(Extras.Stats.week, {})
            ctx.reading_week = okw and wk or nil
        end
    elseif page == "tasks" then
        if self:mindwtrConfigured() then
            local okt, tasks = pcall(Mindwtr.load, self:icsDir())
            local sel = okt and tasks and Mindwtr.select(tasks, now) or { focus = {}, today = {}, next = {} }
            if okt and tasks then pcall(Mindwtr.selectMore, tasks, sel, now) end
            for _, group in ipairs({ sel.focus, sel.today, sel.next, sel.later or {}, sel.waiting or {} }) do
                for _, it in ipairs(group) do it.due_text = Mindwtr.dueLabel(it, now) end
            end
            local okp, projects = pcall(Mindwtr.loadProjects, self:icsDir())
            sel.projects = {}
            for _, pr in ipairs(okp and projects or {}) do
                if (pr.open or 0) > 0 or (pr.total or 0) > (pr.done or 0) then sel.projects[#sel.projects + 1] = pr end
            end
            ctx.task_list = sel
        end
    elseif page == "news" then
        local data = RSS.load(self:icsDir())
        local want = {}
        for _, t in ipairs(type(self:getSetting("news_groups")) == "table" and self:getSetting("news_groups") or {}) do want[t] = true end
        local list = {}
        for _, it in ipairs(data and data.items or {}) do
            if want[it.group] then
                local when = it.time and (it.time > now - 86400 and RSS.ago(it.time, now) or os.date("%d/%m", it.time)) or nil
                it.meta = (it.feed or "") .. (when and (" · " .. when) or "")
                list[#list + 1] = it
                if #list >= 30 then break end
            end
        end
        ctx.news_items = list
        if #list == 0 then
            ctx.news_hint = not self:newsConfigured()
                and T("Escolha os grupos de feeds em Notícias › Grupos para ver as manchetes aqui.")
                or T("Nenhuma notícia guardada ainda. Conecte o Wi-Fi e toque em Atualizar.")
        end
    end
end

function Dashboard:buildView(mode, opts)
    local ctx = self:buildContext(mode)
    ctx.section_cache = opts and opts.section_cache or nil
    if mode == "standby" and self:getSetting("panel_pages") ~= false then
        ctx.pages = DashboardView.PAGES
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

--- Economia de bateria do painel ligada agora? "on" sempre; "auto" fora da
--- tomada e com a bateria em até `battery_saver_below` % (0 % = medida
--- desconhecida, como no emulador: não liga).
function Dashboard:batterySaverOn()
    local mode = self:getSetting("battery_saver")
    if mode == "on" then return true end
    if mode ~= "auto" then return false end
    local okp, pd = pcall(function() return Device:getPowerDevice() end)
    if not (okp and pd) then return false end
    local okc, charging = pcall(pd.isCharging, pd)
    if okc and charging then return false end
    local okb, cap = pcall(pd.getCapacity, pd)
    local limit = tonumber(self:getSetting("battery_saver_below")) or 20
    return (okb and type(cap) == "number" and cap > 0 and cap <= limit) and true or false
end

--- Com a economia ligada, desliga o Wi-Fi que o Repouso ligou só para baixar
--- (was_on = false: estava desligado antes). Não mexe num Wi-Fi que você ligou.
function Dashboard:saverWifiOff(was_on)
    if was_on ~= false or not self:batterySaverOn() then return false end
    UIManager:scheduleIn(2, function()
        if Dashboard._news_running or Dashboard._suspended then return end
        if not wifiOn() then return end
        local ok, NetworkMgr = pcall(require, "ui/network/manager")
        if ok and NetworkMgr.disableWifi then
            local okd = pcall(NetworkMgr.disableWifi, NetworkMgr)
            if okd then
                Dashboard.diag.saver_wifi_off = (Dashboard.diag.saver_wifi_off or 0) + 1
                Log.add("info", "economia de bateria: Wi-Fi desligado depois de baixar")
            end
        end
    end)
    return true
end

--- Chave do Pirate Weather a usar agora (menu ou arquivo), ou nil (Open-Meteo).
function Dashboard:pirateKey()
    if self:getSetting("weather_provider") == "openmeteo" then return nil end
    local k = Weather.cleanKey(self:getSetting("pirate_key"))
    if k then return k end
    local ok, fk = pcall(Weather.keyFromFile, self:icsDir())
    return ok and fk or nil
end

---------------------------------------------------------------------------
-- Configuração guiada: uma janela com os 4 passos e o estado de cada um.
-- Cada passo abre o diálogo de sempre; ao terminar, a janela volta.
---------------------------------------------------------------------------
function Dashboard:wizardText()
    local mark = function(ok) return ok and "✓" or "○" end
    local city = self:getSetting("weather_city")
    local n_cal = #self:calendarUrls()
    local ref = self:mindwtrCloudRef()
    local lines = {
        "Toque num passo para configurar. Dá para pular qualquer um.",
        "",
        string.format("%s 1. Cidade do clima: %s", mark(city), city or "não definida"),
        string.format("%s 2. Calendários: %s", mark(n_cal > 0),
            n_cal > 0 and (n_cal == 1 and "1 calendário" or (n_cal .. " calendários")) or "nenhum"),
        string.format("%s 3. Tarefas do Mindwtr: %s", mark(self:mindwtrConfigured()),
            ref and tostring(ref.name or ref.address) or (self:mindwtrConfigured() and "configuração manual" or "não configuradas")),
        string.format("%s 4. Fonte do clima: %s", mark(true), self:weatherSourceText()),
    }
    return table.concat(lines, "\n")
end

-- A janela só volta depois de um passo começado nela (e por até 10 min):
-- fechada sem "Pronto", ela não reaparece quando você mexe no menu.
local WIZARD_RETURN_SECS = 600

function Dashboard:startWizard()
    local ButtonDialog = require("ui/widget/buttondialog")
    self._wizard_active = true
    self._wizard_step_at = nil
    local dialog
    local function step(fn)
        return function()
            UIManager:close(dialog)
            self._wizard_step_at = os.time()
            Safe.call("configuração guiada", fn)
        end
    end
    dialog = ButtonDialog:new{
        title = "Configuração guiada\n\n" .. self:wizardText(),
        title_align = "left",
        -- tocar fora ou voltar: encerra
        tap_close_callback = function() self._wizard_active = false; self._wizard_step_at = nil end,
        buttons = Safe.buttons({
            { { text = "1. Cidade do clima", callback = step(function() self:cityDialog() end) } },
            { { text = "2. Calendário do Google (URL)", callback = step(function() self:addUrlDialog() end) } },
            { { text = "3. Tarefas do Mindwtr", callback = step(function() self:chooseMindwtrServer() end) } },
            { { text = "4. Fonte do clima", callback = step(function() self:wizardWeatherSource() end) } },
            { { text = "Pronto", callback = function()
                self._wizard_active, self._wizard_step_at = false, nil
                self:setSetting("wizard_done", true)
                UIManager:close(dialog)
            end } },
        }, "Configuração guiada"),
    }
    UIManager:show(dialog)
end

--- Volta para a configuração guiada depois de um passo (se ela estava aberta).
function Dashboard:wizardNext()
    local at = self._wizard_step_at
    if not (self._wizard_active and at and os.time() - at <= WIZARD_RETURN_SECS) then
        self._wizard_active, self._wizard_step_at = false, nil
        return
    end
    self._wizard_step_at = nil
    UIManager:scheduleIn(0.6, function()
        if self._wizard_active and not self._closed then Safe.call("configuração guiada", function() self:startWizard() end) end
    end)
end

function Dashboard:wizardWeatherSource()
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local function pick(value)
        return function()
            UIManager:close(dialog)
            self:setSetting("weather_provider", value)
            self:wizardNext()
        end
    end
    dialog = ButtonDialog:new{
        title = "Fonte do clima\n\nOpen-Meteo funciona sem chave. Pirate Weather precisa de uma chave gratuita (pirateweather.net); se ele falhar, o clima vem do Open-Meteo.",
        title_align = "left",
        tap_close_callback = function() self._wizard_active = false; self._wizard_step_at = nil end,
        buttons = Safe.buttons({
            { { text = "Automática (Pirate Weather se houver chave)", callback = pick("auto") } },
            { { text = "Open-Meteo", callback = pick("openmeteo") } },
            { { text = "Pirate Weather", callback = pick("pirate") } },
            { { text = "Digitar chave do Pirate Weather…", callback = function()
                UIManager:close(dialog)
                self:pirateKeyDialog()
            end } },
            { { text = "‹ Voltar", callback = function()
                UIManager:close(dialog)
                self:wizardNext()
            end } },
        }, "Fonte do clima"),
    }
    UIManager:show(dialog)
end

--- Novidades da versão instalada (NOVIDADES.md).
function Dashboard:showNews()
    local text = Updater.localChanges()
    if not text then
        UIManager:show(InfoMessage:new{ text = "Arquivo de novidades não encontrado." })
        return
    end
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = "Novidades do Repouso", text = text:gsub("\r", "") })
end

--- Diálogo da chave do Pirate Weather (nunca mostra a chave salva).
function Dashboard:pirateKeyDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Chave do Pirate Weather",
        input = "",
        input_hint = self:getSetting("pirate_key") and "chave salva (digite para trocar)" or "chave gratuita de pirateweather.net",
        text_type = "password",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Apagar", callback = function()
                UIManager:close(dialog)
                self:setSetting("pirate_key", nil)
                if touchmenu then touchmenu:updateItems() end
            end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local k = Weather.cleanKey(dialog:getInputText())
                UIManager:close(dialog)
                if not k then
                    UIManager:show(InfoMessage:new{ text = "Chave inválida: use só letras, números, - e _." })
                    return
                end
                self:setSetting("pirate_key", k)
                Log.info("clima: chave do Pirate Weather salva")
                if touchmenu then touchmenu:updateItems() end
                self:wizardNext()
            end },
        }}, "Janela chave do Pirate Weather"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Dashboard:weatherSourceText()
    local p = self:getSetting("weather_provider")
    if p == "openmeteo" then return "Open-Meteo" end
    if self:pirateKey() then return "Pirate Weather" end
    return p == "pirate" and "Pirate Weather (sem chave: Open-Meteo)" or "Open-Meteo"
end

function Dashboard:weatherConfigured()
    return self:getSetting("show_weather") and self:getSetting("weather_lat") ~= nil
end

--- Notícias: feeds dos grupos escolhidos (lista vazia = desligado).
--- Prazo de guarda das notícias (menu), aplicado antes de cada download.
function Dashboard:applyNewsKeep()
    local d = tonumber(self:getSetting("news_keep_days"))
    RSS.keep_days = d or 3
end

function Dashboard:newsFeeds()
    local ok, groups = pcall(RSS.groups, self:icsDir())
    if not ok then return {} end
    return RSS.selectedFeeds(groups, self:getSetting("news_groups"))
end
function Dashboard:newsConfigured()
    local g = self:getSetting("news_groups")
    return type(g) == "table" and #g > 0
end
function Dashboard:newsStale(now)
    return os.difftime(now or os.time(), tonumber(self:getSetting("news_last")) or 0) >= RSS.STALE_SECS
end

function Dashboard:newsSummary(n, errors, total)
    local line = string.format("Notícias: %d de %d feed(s).", n, total)
    if #errors > 0 then
        Dashboard.diag.news_error = Dashboard.explainError(errors[1], "news")
        line = line .. " " .. Dashboard.diag.news_error .. (#errors > 1 and string.format(" (+%d)", #errors - 1) or "")
    else
        Dashboard.diag.news_error = nil
    end
    return line, #errors > 0 and n == 0
end

--- Baixa as notícias agora (o usuário pediu). Devolve a linha do resumo e se houve erro.
function Dashboard:fetchNews()
    local feeds = self:newsFeeds()
    if #feeds == 0 then return nil end
    CalendarStore.ensureDir(self:icsDir())
    self:applyNewsKeep()
    local okf, n, errors = pcall(RSS.fetch, self:icsDir(), feeds)
    if not okf then return "Notícias: " .. tostring(n), true end
    self:setSetting("news_last", os.time())
    return self:newsSummary(n, errors, #feeds)
end

--- Atualização automática: um feed por vez, com pausa entre eles e esperando
--- o usuário parar de mexer (Dashboard.whenIdle), para a tela não travar.
function Dashboard:fetchNewsInBackground()
    if Dashboard._news_running then return end
    local feeds = self:newsFeeds()
    if #feeds == 0 then return end
    CalendarStore.ensureDir(self:icsDir())
    Dashboard._news_running = true
    self:applyNewsKeep()
    self:setSetting("news_last", os.time()) -- não começa de novo enquanto baixa
    local ok, err = pcall(RSS.fetch, self:icsDir(), feeds, nil, nil, function(fn)
        UIManager:scheduleIn(0.5, function() Dashboard.whenIdle(fn) end)
    end, function(n, errors)
        Dashboard._news_running = nil
        local line, failed = self:newsSummary(n, errors, #feeds)
        Log.add(failed and "aviso" or "info", "atualização automática: " .. line)
    end)
    if not ok then
        Dashboard._news_running = nil
        Log.add("aviso", "notícias: " .. tostring(err))
    end
end

-- O que está desatualizado? (calendários, clima)
--- "atualizado há 7 h" quando o dado mais velho (calendários por URL, clima,
--- tarefas) passou do limite: o dobro do intervalo automático, no mínimo 6 h.
--- À noite, na tela de descanso: o primeiro compromisso do próximo dia.
--- Depois da meia-noite (antes do meio-dia) o "próximo dia" é hoje.
--- Dias a expandir: os da agenda (para usar o mesmo cache), no mínimo `min`.
function Dashboard.agendaDays(self, min)
    return math.max(min or 1, tonumber(self:getSetting("days_ahead")) or 7)
end

function Dashboard:tomorrowText(now)
    now = now or os.time()
    local d = os.date("*t", now)
    local label = d.hour < 12 and "Hoje" or "Amanhã"
    d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
    local day_start = os.time(d)
    if label == "Amanhã" then
        local t = os.date("*t", day_start + 36 * 3600)
        t.hour, t.min, t.sec, t.isdst = 0, 0, 0, nil
        day_start = os.time(t)
    end
    local nd = os.date("*t", day_start + 36 * 3600)
    nd.hour, nd.min, nd.sec, nd.isdst = 0, 0, 0, nil
    local day_end = os.time(nd)
    local urls, labels = self:calendarUrls()
    -- os mesmos dias da agenda: reaproveita as repetições já expandidas (na
    -- hora de bloquear, expandir de novo deixaria o bloqueio lento)
    local ok, evs = pcall(CalendarStore.upcoming, self:icsDir(), urls, Dashboard.agendaDays(self, 2), now, labels)
    if not ok then return nil end
    evs = self:filterCalendars(self:dropSyncedEvents(evs), now)
    local timed, allday
    for _, e in ipairs(evs) do
        if e.start >= day_start and e.start < day_end then
            if e.all_day then allday = allday or e
            elseif e.start >= now and not timed then timed = e end
        elseif e.all_day and e.start < day_start and (e.finish or 0) > day_start then
            allday = allday or e
        end
    end
    label = T(label)
    if timed then return string.format("%s: %s %s", label, os.date("%H:%M", timed.start), timed.summary or "") end
    if allday then return string.format("%s: %s", label, allday.summary or "") end
    return label .. T(": agenda livre")
end

--- Amostras de bateria ao acordar (fora da tomada). Recarregou: recomeça.
function Dashboard.addBatterySample(log, now, cap, charging)
    log = type(log) == "table" and log or {}
    if charging then return {} end
    local last = log[#log]
    -- subiu mais que o ruído do sensor (±1–2%): recarregou, recomeça
    if last and cap > last[2] + 2 then log = {} ; last = nil end
    if last and now - last[1] < 3600 then return log end
    log[#log + 1] = { now, cap }
    while #log > 30 do table.remove(log, 1) end
    return log
end

--- Quantos dias a bateria ainda dura, pelo ritmo desde a última recarga.
--- Precisa de pelo menos 12 h e 2% de queda; nil se não dá para saber.
function Dashboard.batteryDays(log, cap)
    if type(log) ~= "table" or #log < 2 or not cap then return nil end
    local first, last = log[1], log[#log]
    local span, drop = last[1] - first[1], first[2] - last[2]
    if span < 12 * 3600 or drop < 2 then return nil end
    local per_day = drop / (span / 86400)
    local days = math.floor(cap / per_day + 0.5)
    if days < 1 then return nil end
    return math.min(days, 99)
end

function Dashboard:recordBattery(now)
    local powerd = Device:getPowerDevice()
    if not powerd then return end
    local cap = powerd:getCapacity()
    local charging = powerd.isCharging and powerd:isCharging() or false
    if type(cap) ~= "number" then return end
    local before = self:getSetting("battery_log")
    local log = Dashboard.addBatterySample(before, now or os.time(), cap, charging)
    if #log ~= #(before or {}) or (log[#log] or {})[1] ~= ((before or {})[#(before or {})] or {})[1] then
        self:setSetting("battery_log", #log > 0 and log or nil)
    end
end

--- Toque longo no relógio do painel: claro ↔ escuro (fixo; o automático
--- volta em Tela e aparência › Aparência).
function Dashboard:toggleTheme()
    -- o que se vê: o desenho do plugin, invertido de novo pelo modo noturno
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    local visible_dark = self:isDarkRender() ~= night
    self:setSetting("theme", visible_dark and "light" or "dark")
    return not visible_dark
end

--- "atualizado 21:10" (ou "atualizado 10/12"): o dado mais velho entre
--- calendários por URL, tarefas e clima. nil sem nada que venha da rede.
function Dashboard:freshText(now)
    now = now or os.time()
    local oldest
    local function consider(t)
        t = tonumber(t) or 0
        if not oldest or t < oldest then oldest = t end
    end
    if #self:calendarUrls() > 0 then consider(self:getSetting("last_fetch")) end
    if self:mindwtrConfigured() then consider(self:getSetting("mindwtr_last")) end
    if self:weatherConfigured() and not self:getSetting("travel_mode") then
        local age = Weather.age(self:icsDir())
        consider(age == math.huge and 0 or (now - age))
    end
    if not oldest then return nil end
    if oldest <= 0 then return T("atualizar agora") end
    if os.date("%Y-%m-%d", oldest) == os.date("%Y-%m-%d", now) then
        return T("atualizado ") .. os.date("%H:%M", oldest)
    end
    return T("atualizado ") .. os.date("%d/%m", oldest)
end

function Dashboard:staleText(now)
    now = now or os.time()
    if self:getSetting("travel_mode") then return nil end
    local oldest
    local function consider(t)
        t = tonumber(t) or 0
        if not oldest or t < oldest then oldest = t end
    end
    if #self:calendarUrls() > 0 then consider(self:getSetting("last_fetch")) end
    if self:mindwtrConfigured() then consider(self:getSetting("mindwtr_last")) end
    if self:weatherConfigured() then
        local age = Weather.age(self:icsDir())
        consider(age == math.huge and 0 or (now - age))
    end
    if not oldest then return nil end
    local hours = tonumber(self:getSetting("auto_refresh_hours")) or 0
    local limit = math.max(6 * 3600, 2 * hours * 3600)
    local age = now - oldest
    if age < limit then return nil end
    if oldest <= 0 then return "não atualizado" end
    local h = math.floor(age / 3600)
    if h < 48 then return string.format("atualizado há %d h", h) end
    return string.format("atualizado há %d dias", math.floor(h / 24))
end

function Dashboard:staleParts()
    local cal, wea = false, false
    local hours = tonumber(self:getSetting("auto_refresh_hours")) or 0
    if #self:calendarUrls() > 0 and hours > 0
        and os.time() - (self:getSetting("last_fetch") or 0) >= hours * 3600 then
        cal = true
    end
    if self:mindwtrConfigured() and hours > 0
        and os.time() - (self:getSetting("mindwtr_last") or 0) >= hours * 3600 then
        cal = true
    end
    local whours = tonumber(self:getSetting("weather_refresh_hours")) or 0
    if self:weatherConfigured() and whours > 0 and Weather.age(self:icsDir()) >= whours * 3600 then
        wea = true
    end
    return cal, wea
end

---------------------------------------------------------------------------
-- Atualização do plugin
---------------------------------------------------------------------------
function Dashboard:installedVersion()
    return Updater.installed() or "?"
end

--- Versão nova já encontrada (e ainda não instalada), ou nil.
function Dashboard:pendingUpdate()
    local v = self:getSetting("update_available")
    if v and Updater.compare(v, self:installedVersion()) > 0 then return v end
    return nil
end

--- Procura nova versão. interactive = mensagem com o resultado.
--- opts.notify: mostra o aviso mesmo que esta versão já tenha sido avisada
--- (ao abrir o plugin), mas só uma vez por sessão do KOReader.
function Dashboard:checkUpdate(interactive, done_cb, opts)
    opts = opts or {}
    local function run()
        local msg
        if interactive then
            msg = InfoMessage:new{ text = "Procurando atualização…" }
            UIManager:show(msg)
            UIManager:forceRePaint()
        end
        local ok, remote, err, sha = pcall(Updater.check)
        if msg then UIManager:close(msg) end
        if not ok then remote, err = nil, remote end
        -- só conta como verificado se deu certo; se falhou, tenta de novo em 2 h
        self:setSetting("last_update_try", os.time())
        if remote then self:setSetting("last_update_check", os.time()) end
        local installed = self:installedVersion()
        if remote then
            self:setSetting("update_available", remote)
        end
        if remote and Updater.compare(remote, installed) > 0 then
            local again = opts.notify and Dashboard._update_shown ~= remote
            if interactive or again or self:getSetting("update_notified") ~= remote then
                self:setSetting("update_notified", remote)
                Dashboard._update_shown = remote
                local okc, notes = pcall(Updater.changes, installed, nil, sha)
                self:offerUpdate(remote, installed, okc and notes or nil)
            end
        elseif interactive then
            UIManager:show(InfoMessage:new{ text = remote
                and string.format("O Repouso está atualizado (versão %s).", installed)
                or ("Não foi possível verificar:\n" .. tostring(err)) })
        end
        if done_cb then done_cb(remote) end
    end
    if interactive then
        local okn, NetworkMgr = pcall(require, "ui/network/manager")
        if okn and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
    else
        run()
    end
end

--- Alerta de nova versão, com botão para atualizar agora.
function Dashboard:offerUpdate(remote, installed, notes)
    local ok, err = pcall(require("repouso_panels").showUpdate, self, remote, installed or self:installedVersion(), notes,
        function() self:installUpdate() end)
    if not ok then
        -- reserva: o aviso simples de antes, sem a lista de novidades
        logger.warn("Repouso: janela de atualização:", err)
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = string.format("Nova versão do Repouso disponível: %s\n(instalada: %s)\n\nAtualizar agora? Calendários e configurações são mantidos.",
                remote, installed or self:installedVersion()),
            ok_text = "Atualizar",
            cancel_text = "Depois",
            ok_callback = function() self:installUpdate() end,
        })
    end
end

function Dashboard:installUpdate()
    local function run()
        local msg = InfoMessage:new{ text = "Baixando a nova versão do Repouso…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local ok, version, count = pcall(Updater.install)
        UIManager:close(msg)
        if not ok or not version then
            local err = ok and count or version
            Dashboard.diag.last_error = "atualização: " .. tostring(err)
            UIManager:show(InfoMessage:new{ text = "A atualização falhou e nada foi alterado.\n\n" .. tostring(err) })
            return
        end
        self:setSetting("update_available", version)
        local text = string.format("Repouso atualizado para a versão %s (%d arquivos).\nReinicie o KOReader para usar a nova versão.", version, count)
        if self:getSetting("auto_restart") and self.standby_screen and UIManager.restartKOReader then
            self:offerRestart(text, 60)
        elseif UIManager.askForRestart then
            UIManager:askForRestart(text)
        else
            UIManager:show(InfoMessage:new{ text = text })
        end
    end
    local okn, NetworkMgr = pcall(require, "ui/network/manager")
    if okn and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
end

--- No painel (ninguém lendo): reinicia sozinho em `secs`, a menos
--- que a pessoa toque em "Depois" ou feche a janela.
function Dashboard:offerRestart(text, secs)
    local ConfirmBox = require("ui/widget/confirmbox")
    local closed = false
    local box = ConfirmBox:new{
        text = text .. string.format("\n\nReiniciando sozinho em %d segundos.", secs),
        ok_text = "Reiniciar agora",
        cancel_text = "Depois",
        ok_callback = function() UIManager:restartKOReader() end,
    }
    local orig_close = box.onCloseWidget
    box.onCloseWidget = function(w, ...)
        closed = true
        if orig_close then return orig_close(w, ...) end
    end
    UIManager:show(box)
    UIManager:scheduleIn(secs, function()
        if closed or self:isReading() or not self.standby_screen then return end
        Log.info("atualização: reiniciando sozinho no painel")
        UIManager:close(box)
        UIManager:restartKOReader()
    end)
    return box
end

--[[ Ao abrir o plugin (painel, início do KOReader) com internet:
     avisa da versão nova, uma vez por sessão. Já sabendo de uma versão nova,
     mostra o aviso (com as novidades); senão, verifica se faz mais de 1 hora. ]]
--- Há um livro aberto na tela (e não a tela do Repouso por cima)?
function Dashboard:isReading()
    if self.standby_screen then return false end
    local ok, ReaderUI = pcall(require, "apps/reader/readerui")
    local inst = ok and type(ReaderUI) == "table" and ReaderUI.instance
    return inst and inst.document ~= nil or false
end

function Dashboard:notifyUpdateOnOpen()
    if not self:getSetting("update_check") or not isConnected() then return false end
    if self:getSetting("travel_mode") then return false end
    -- lendo: não interrompe; avisa quando o livro for fechado
    if self:isReading() then
        Dashboard._update_deferred = true
        return false
    end
    Dashboard._update_deferred = nil
    local pending = self:pendingUpdate()
    if pending then
        if Dashboard._update_shown == pending then return false end
    elseif os.time() - (self:getSetting("last_update_try") or 0) < 3600 then
        return false
    end
    self:checkUpdate(false, nil, { notify = true })
    return true
end

--- Há uma janela do usuário aberta (resumo da manhã, clima, menu…)?
function Dashboard:popupOpen()
    local ok, top = pcall(function() return UIManager:getTopmostVisibleWidget() end)
    if not ok or not top then return false end
    return top ~= self.standby_screen and top.name ~= "repouso_screen" and top.covers_fullscreen ~= true
end

function Dashboard:scheduleUpdateNotice(delay, tries)
    tries = tries or 0
    UIManager:scheduleIn(delay or 3, function()
        Dashboard.whenIdle(function()
            if self._closed then return end
            -- não abre por cima de outra janela: espera ela fechar (até ~10 min)
            if tries < 20 and self:popupOpen() then
                self:scheduleUpdateNotice(30, tries + 1)
                return
            end
            Safe.background("aviso de atualização", self.notifyUpdateOnOpen, self)
        end)
    end)
end

--- Verificação automática: 1x por dia, só com Wi-Fi já conectado.
function Dashboard:maybeCheckUpdate()
    if not self:getSetting("update_check") or not isConnected() then return end
    if self:getSetting("travel_mode") then return end
    local now = os.time()
    if now - (self:getSetting("last_update_check") or 0) < 20 * 3600 then return end
    if now - (self:getSetting("last_update_try") or 0) < 2 * 3600 then return end
    pcall(self.checkUpdate, self, false)
end

--- Atualização silenciosa: só se o Wi-Fi já estiver conectado.
function Dashboard:autoRefresh(done_cb)
    -- modo viagem: nada de downloads automáticos (o toque longo ainda atualiza)
    if self:getSetting("travel_mode") then
        if done_cb then done_cb() end
        return
    end
    -- lendo: nada de rede em segundo plano (logo depois de acordar o Wi-Fi
    -- diz "conectado" antes de funcionar, e cada pedido prendia a tela).
    -- Atualiza ao fechar o livro ou ao abrir o painel.
    if self:isReading() then
        Dashboard.diag.refresh_skipped = os.time()
        if done_cb then done_cb() end
        return
    end
    UIManager:scheduleIn(5, function() Safe.background("verificar atualização", self.maybeCheckUpdate, self) end)
    local cal, wea = self:staleParts()
    local news = self:newsConfigured() and self:newsStale()
    if (cal or wea or news) and isConnected() then
        self:download(true, cal, wea, done_cb, news)
    elseif done_cb then
        done_cb()
    end
end

-- O que fazer para cada tipo de erro (o mais específico primeiro)
local FIXES = {
    { "chave do Pirate Weather recusada", "confira a chave em Clima › Fonte" },
    { "limite de consultas", "aumente o intervalo em Clima › Atualização automática" },
    { "usuário ou senha", "confira o usuário e a senha em Armazenamento em nuvem" },
    { "cidade não definida", "escolha a cidade em Repouso › Clima › Cidade" },
    { "endereço WebDAV não definido", "escolha o servidor em Repouso › Agenda e tarefas › Tarefas (Mindwtr)" },
    { "HTTP 40[13]", { calendar = "a URL secreta pode ter mudado: copie de novo nas configurações do Google Agenda",
        default = "acesso recusado pelo servidor" } },
    { "HTTP 404", { mindwtr = "confira a pasta do Mindwtr (precisa ter o data.json)",
        default = "o endereço não existe mais: confira a URL" } },
    { "HTTP 429", "muitas consultas: tente mais tarde" },
    { "HTTP 5%d%d", "servidor fora do ar: tente mais tarde" },
    { "[Tt]imeout", "conexão lenta: chegue mais perto do roteador e tente de novo" },
    { "[Cc]ertificate", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "[Hh]andshake", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "host not found", "sem internet: confira o Wi-Fi" },
    { "[Nn]ame or service not known", "sem internet: confira o Wi-Fi" },
    { "[Nn]etwork is unreachable", "sem internet: confira o Wi-Fi" },
    { "[Cc]onnection refused", "o servidor recusou a conexão: confira o endereço" },
    { "falha de rede", "sem internet: confira o Wi-Fi" },
    { "não foi possível gravar", "o Kindle pode estar sem espaço: apague arquivos que não usa" },
}

--- Acrescenta ao erro o que o usuário pode fazer ("… → confira o Wi-Fi").
--- `kind`: "calendar" | "mindwtr" | "weather".
function Dashboard.explainError(err, kind)
    err = tostring(err or "")
    for _, f in ipairs(FIXES) do
        if err:find(f[1]) then
            local fix = f[2]
            if type(fix) == "table" then fix = fix[kind] or fix.default end
            if fix and not err:find(fix, 1, true) then return err .. " → " .. fix end
            return err
        end
    end
    return err
end

--- Limpa o cache no máximo uma vez por dia (depois de baixar os calendários).
function Dashboard:trimCacheDaily(urls, now)
    now = now or os.time()
    local last = tonumber(self:getSetting("cache_trim_at")) or 0
    if now - last < 86400 and now >= last then return end
    self:setSetting("cache_trim_at", now)
    local ok, n, bytes = pcall(CalendarStore.trimCache, self:icsDir(), urls, now)
    if not ok then
        logger.warn("Repouso: limpeza do cache:", n)
    elseif n > 0 then
        Log.add("info", string.format("cache: %d arquivo(s) antigo(s) apagado(s) (%d KB)", n, math.floor(bytes / 1024)))
    end
end

function Dashboard:download(silent, do_cal, do_weather, done_cb, do_news)
    local urls = self:calendarUrls()
    local msg
    if not silent then
        msg = InfoMessage:new{ text = "Atualizando…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
    end
    local lines, has_error = {}, false
    -- cada parte é uma etapa: no automático elas rodam uma por vez, com a tela
    -- respondendo entre elas (antes era tudo de uma vez e a tela congelava)
    local jobs = {}
    if do_cal and #urls > 0 then
        for i, url in ipairs(urls) do
            jobs[#jobs + 1] = function()
                local okc, errors = CalendarStore.downloadAll(self:icsDir(), { url }, self._cal_labels)
                self._dl_cal_ok = (self._dl_cal_ok or 0) + okc
                for _, e in ipairs(errors) do
                    table.insert(lines, Dashboard.explainError(e, "calendar"))
                    has_error = true
                end
                if i == #urls then
                    if (self._dl_cal_ok or 0) > 0 then self:setSetting("last_fetch", os.time()) end
                    self:trimCacheDaily(urls)
                    table.insert(lines, 1, string.format("Calendários: %d de %d atualizado(s).", self._dl_cal_ok or 0, #urls))
                    self._dl_cal_ok = nil
                end
            end
        end
    end
    if do_cal and self:mindwtrConfigured() then
        jobs[#jobs + 1] = function()
            CalendarStore.ensureDir(self:icsDir())
            local okm, n
            local src_url, src_user, src_pass = self:mindwtrSource()
            if src_url then
                okm, n = Mindwtr.fetch(self:icsDir(), src_url, src_user, src_pass)
                -- o data.json decodificado pode ser grande: devolve a memória já
                collectgarbage("collect")
            else
                okm, n = nil, src_user
            end
            if okm then
                self:setSetting("mindwtr_last", os.time())
                Dashboard.diag.mindwtr_error = nil
                table.insert(lines, string.format("Tarefas do Mindwtr: %d ativa(s).", n or 0))
            else
                Dashboard.diag.mindwtr_error = Dashboard.explainError(n, "mindwtr")
                table.insert(lines, "Tarefas do Mindwtr: " .. Dashboard.diag.mindwtr_error)
                has_error = true
            end
        end
    end
    if do_weather and self:weatherConfigured() then
        jobs[#jobs + 1] = function()
            CalendarStore.ensureDir(self:icsDir())
            local ok, err = Weather.fetch(self:icsDir(), self:getSetting("weather_lat"), self:getSetting("weather_lon"),
                { key = self:pirateKey() })
            if ok then
                table.insert(lines, err and ("Clima atualizado (" .. Dashboard.explainError(err, "weather") .. ").") or "Clima atualizado.")
                if err then has_error = true end
            else
                table.insert(lines, "Clima: " .. Dashboard.explainError(err, "weather"))
                has_error = true
            end
        end
    end
    -- notícias: no "atualizar" do usuário sempre (agora); no automático, a
    -- cada 3 h e aos poucos, em segundo plano
    if (do_news or (do_cal and (not silent or self:newsStale()))) and self:newsConfigured() then
        jobs[#jobs + 1] = function()
            if silent then
                self:fetchNewsInBackground()
            else
                local line, err = self:fetchNews()
                if line then table.insert(lines, line) end
                if err then has_error = true end
            end
        end
    end
    local function finish(stopped)
        if msg then UIManager:close(msg) end
        if stopped then
            table.insert(lines, "interrompida (" .. stopped .. ")")
        end
        if #lines > 0 then
            Log.add(has_error and "aviso" or "info", (silent and "atualização automática: " or "atualização: ") .. table.concat(lines, " "))
        end
        if not silent then
            if #lines == 0 then
                table.insert(lines, "Nada para atualizar: adicione um calendário, defina a cidade ou o WebDAV do Mindwtr.")
            end
            UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n"), timeout = (not has_error) and 3 or nil })
        end
        if done_cb then done_cb() end
    end
    if not silent then
        for _, job in ipairs(jobs) do
            local ok, err = pcall(job)
            if not ok then table.insert(lines, tostring(err)); has_error = true end
        end
        return finish()
    end
    -- automático: tempos curtos, uma etapa por vez; para se o Kindle for
    -- bloqueado ou um livro for aberto no meio
    -- marca no registro (gravada na hora): se a tela congelar, mostra que foi aqui
    Log.info(string.format("atualização automática: começando (%d etapa(s))", #jobs))
    local i = 0
    local function step()
        i = i + 1
        if i > #jobs then return finish() end
        if Dashboard._suspended then return finish("Kindle bloqueado") end
        if self:isReading() then return finish("livro aberto") end
        local HttpClient = require("repouso_http")
        HttpClient.default_timeout = Dashboard.AUTO_TIMEOUT
        local ok, err = pcall(jobs[i])
        HttpClient.default_timeout = nil
        if not ok then table.insert(lines, tostring(err)); has_error = true end
        UIManager:scheduleIn(1, function() Dashboard.whenIdle(step) end)
    end
    step()
end
-- atualização automática: até 6 s parado (link morto falha logo) e 30 s no total por pedido
Dashboard.AUTO_TIMEOUT = { 6, 30 }

--- Recalcula sugestões e baixa calendários + clima.
--- Interativo: liga o Wi-Fi se preciso. Silencioso: só se já conectado.
function Dashboard:refreshAll(silent, done_cb)
    BookAdvisor.invalidate()
    Dashboard._tbr_memo = nil
    CalendarStore.invalidate()
    Weather.invalidate()
    Extras.Highlight.invalidate()
    self:scheduleWarm(1)
    Mindwtr.invalidate()
    RSS.invalidate()
    local need_net = #self:calendarUrls() > 0 or self:weatherConfigured() or self:mindwtrConfigured() or self:newsConfigured()
    if not need_net or (silent and not isConnected()) then
        if done_cb then done_cb() end
        return
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(function() Safe.background("download", self.download, self, silent, true, true, done_cb) end)
    else
        self:download(silent, true, true, done_cb)
    end
end

---------------------------------------------------------------------------
-- Telas
---------------------------------------------------------------------------
function Dashboard:showStandby(origin)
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
    self.standby_screen = DashboardScreen:new{ plugin = self }
    pcall(function() Log.info(string.format("painel: montado em %d ms", math.floor(Dashboard.nowMs() - t0))) end)
    UIManager:show(self.standby_screen, "full")
    -- primeira tela da manhã: resumo do dia por cima (uma vez por dia)
    local morning = false
    local okm, shown = pcall(self.maybeMorning, self)
    if okm then morning = shown end
    -- com o resumo aberto, o aviso de versão espera um pouco mais
    self:scheduleUpdateNotice(morning and 20 or 3)
end

--- Abre um livro (a partir do painel ou da tela de descanso).
function Dashboard:openBook(file)
    Dashboard.diag.last_tap = "abrir " .. tostring(file and file:match("[^/]+$"))
    if not file or lfs.attributes(file, "mode") ~= "file" then
        UIManager:show(InfoMessage:new{ text = "Livro não encontrado:\n" .. tostring(file) })
        return
    end
    Dashboard.markBusy(20)
    local ok, err = pcall(function()
        local ReaderUI = require("apps/reader/readerui")
        local reader = ReaderUI.instance
        if reader and reader.document then
            if reader.document.file == file then return end -- já está aberto
            if reader.switchDocument then
                reader:switchDocument(file)
                return
            end
            reader:onClose()
        end
        ReaderUI:showReader(file)
    end)
    if not ok then
        Dashboard.diag.last_error = "abrir livro: " .. tostring(err)
        logger.warn("Repouso: erro ao abrir livro", err)
        UIManager:show(InfoMessage:new{ text = "Não foi possível abrir o livro:\n" .. tostring(err) })
    end
end

--- Eventos entre dois instantes.
function Dashboard:eventsBetween(from, to)
    local urls, labels = self:calendarUrls()
    local ok, events = pcall(CalendarStore.between, self:icsDir(), urls, from, to, labels)
    if not ok then
        logger.warn("Repouso: agenda:", events)
        events = {}
    end
    events = self:dropSyncedEvents(events)
    if self:getSetting("hide_declined") then events = Dashboard.dropDeclined(events) end
    return self:withTaskEvents(self:withHolidays(events, from, to), from, to)
end

--- Modo foco de leitura: agora está no horário escolhido?
function Dashboard:inFocusTime(now)
    if not self:getSetting("focus_mode") then return false end
    local from, to = tonumber(self:getSetting("focus_from")) or 20, tonumber(self:getSetting("focus_to")) or 23
    -- início igual ao fim não é "o dia todo": seria a tela sem agenda para sempre
    if from == to then return false end
    local h = os.date("*t", now or os.time()).hour
    if from > to then return h >= from or h < to end
    return h >= from and h < to
end

--[[ Regras por calendário só para o painel (a janela da agenda
     continua mostrando tudo): "weekdays" esconde no sábado e no domingo,
     "hide" nunca mostra. Os nomes vistos ficam guardados para o menu. ]]
--- Palavras do menu, já comparáveis (minúsculas, sem acento).
function Dashboard:hideWords()
    local out = {}
    for w in tostring(self:getSetting("hide_words") or ""):gmatch("[^,;\n]+") do
        local n = Mindwtr.normTitle(w)
        if n ~= "" then out[#out + 1] = n end
    end
    return out
end

--- Tira da tela os eventos cujo título tem alguma das palavras.
function Dashboard.hideByWords(events, words)
    if not words or #words == 0 then return events end
    local kept = {}
    for _, e in ipairs(events) do
        local t = " " .. Mindwtr.normTitle(e.summary) .. " "
        local hide = false
        for _, w in ipairs(words) do
            if t:find(w, 1, true) then hide = true; break end
        end
        if not hide then kept[#kept + 1] = e end
    end
    return kept
end

--- Convites que você recusou (Google Agenda: o calendário principal traz a
--- resposta de cada convidado; o seu e-mail é o nome do calendário).
function Dashboard.dropDeclined(events)
    local out = {}
    for _, e in ipairs(events or {}) do
        if not e.declined then out[#out + 1] = e end
    end
    return out
end

function Dashboard:filterCalendars(events, now)
    local ok, out = pcall(function()
        local known = self:getSetting("known_calendars") or {}
        local changed = false
        for _, e in ipairs(events) do
            local c = e.calendar
            if type(c) == "string" and c ~= "" and not known[c] then
                local n = 0
                for _ in pairs(known) do n = n + 1 end
                if n < 30 then known[c] = true; changed = true end
            end
        end
        if changed then self:setSetting("known_calendars", known) end
        events = Dashboard.hideByWords(events, self:hideWords())
        if self:getSetting("hide_declined") then events = Dashboard.dropDeclined(events) end
        local rules = self:getSetting("calendar_rules")
        if type(rules) ~= "table" or next(rules) == nil then return events end
        local wday = os.date("*t", now).wday
        local weekend = wday == 1 or wday == 7
        local kept = {}
        for _, e in ipairs(events) do
            local r = e.calendar and rules[e.calendar]
            if not (r == "hide" or (r == "weekdays" and weekend)) then kept[#kept + 1] = e end
        end
        return kept
    end)
    if not ok then
        logger.warn("Repouso: filtro de calendários:", out)
        return events
    end
    return out
end

function Dashboard:calendarRulesMenu()
    local known = self:getSetting("known_calendars") or {}
    local names = {}
    for name in pairs(known) do names[#names + 1] = name end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    if #names == 0 then
        return { { text = "Nenhum calendário visto ainda (atualize com Wi-Fi)", enabled = false } }
    end
    local WORDS = { weekdays = "só em dias úteis", hide = "escondido" }
    local function setRule(name, value)
        local rules = self:getSetting("calendar_rules") or {}
        rules[name] = value
        self:setSetting("calendar_rules", rules)
    end
    local function getRule(name)
        local rules = self:getSetting("calendar_rules") or {}
        return rules[name]
    end
    local items = {}
    for _, name in ipairs(names) do
        items[#items + 1] = {
            text_func = function()
                local r = getRule(name)
                return name .. (r and (" — " .. WORDS[r]) or "")
            end,
            sub_item_table = {
                { text = "Sempre mostrar", radio = true, checked_func = function() return getRule(name) == nil end,
                  callback = function() setRule(name, nil) end },
                { text = "Esconder no fim de semana", radio = true, checked_func = function() return getRule(name) == "weekdays" end,
                  callback = function() setRule(name, "weekdays") end },
                { text = "Nunca mostrar na tela", radio = true, checked_func = function() return getRule(name) == "hide" end,
                  callback = function() setRule(name, "hide") end },
            },
        }
    end
    items[#items].separator = true
    items[#items + 1] = {
        text = "Esquecer calendários vistos",
        keep_menu_open = true,
        callback = function()
            self:setSetting("known_calendars", nil)
            UIManager:show(InfoMessage:new{ text = "Lista limpa. Ela se refaz na próxima vez que a tela for montada.", timeout = 3 })
        end,
    }
    return items
end

--- Aviso de calor/frio da previsão em cache; sem ele, UV muito alto (≥ 8).
function Dashboard:weatherAlert(data, now)
    if not self:getSetting("weather_alerts") then return nil end
    return Weather.alert(data, now, self:getSetting("alert_hot"), self:getSetting("alert_cold"))
        or Weather.uvText(data, now, 8)
end

--- Submenu Feriados: liga/desliga, estado e o arquivo feriados.txt.
function Dashboard:holidayMenu()
    local Holidays = require("repouso_holidays")
    local states = {
        {
            text = "Nenhum (só nacionais)",
            radio = true,
            checked_func = function() return self:getSetting("holiday_state") == nil end,
            callback = function() self:setSetting("holiday_state", nil) end,
        },
    }
    for _, uf in ipairs(Holidays.states()) do
        states[#states + 1] = {
            text = uf,
            radio = true,
            checked_func = function() return self:getSetting("holiday_state") == uf end,
            callback = function() self:setSetting("holiday_state", uf) end,
        }
    end
    return {
        (function()
            local item = self:toggle("show_holidays")
            item.text = "Mostrar feriados na agenda"
            item.help_text = "Feriados do Brasil calculados no próprio Kindle (inclui Carnaval, Sexta-feira Santa e Corpus Christi). Se o calendário já traz o feriado, ele não aparece duas vezes."
            return item
        end)(),
        {
            text_func = function()
                local uf = self:getSetting("holiday_state")
                return "Estado: " .. (uf or "nenhum")
            end,
            enabled_func = function() return self:getSetting("show_holidays") and true or false end,
            help_text = "Acrescenta os feriados estaduais de data fixa. A lista é de melhor esforço: confira com o calendário oficial do seu estado e use o arquivo feriados.txt para o que faltar.",
            sub_item_table = states,
        },
        {
            text_func = function()
                local n = #Holidays.loadCustom(self:icsDir())
                return n > 0 and ("Feriados do arquivo: " .. n) or "Feriados do arquivo (feriados.txt)"
            end,
            keep_menu_open = true,
            callback = function()
                UIManager:show(InfoMessage:new{
                    text = "Para feriados da sua cidade, crie o arquivo\n" .. self:icsDir() .. "/feriados.txt\n\n"
                        .. "Uma data por linha:\n23/03 Aniversário da cidade\n15/08/2027 Ponte do feriado\n\n"
                        .. "DD/MM vale todo ano; DD/MM/AAAA só naquele ano. Linhas com # são ignoradas.",
                })
            end,
        },
    }
end

--- Acrescenta os feriados nacionais do período (sem repetir os do calendário).
function Dashboard:withHolidays(events, from, to)
    if not self:getSetting("show_holidays") then return events end
    local ok, merged = pcall(function()
        local Holidays = require("repouso_holidays")
        local opts = { state = self:getSetting("holiday_state"), custom = Holidays.loadCustom(self:icsDir()) }
        local list = Holidays.missing(Holidays.between(from, to, opts), events, Mindwtr.normTitle)
        return Mindwtr.mergeEvents(events, list)
    end)
    if not ok then
        logger.warn("Repouso: feriados:", merged)
        return events
    end
    return merged
end

--- " · chuva às 15h, leve guarda-chuva" para o lembrete de um evento com
--- local, se a previsão em cache indica chuva até o fim do evento.
function Dashboard:rainReminder(ev, now)
    if not (ev and ev.location and ev.location ~= "" and self:getSetting("rain_reminder")) then return nil end
    if not self:getSetting("show_weather") then return nil end
    local data = Weather.load(self:icsDir())
    if not data then return nil end
    local finish = math.max(ev.finish or 0, ev.start + 3600)
    local hours = math.ceil((finish - now) / 3600)
    local t = Weather.nextRain(data, now, 50, math.max(1, hours))
    if not t or t > finish then return nil end
    return " · leve guarda-chuva"
end

--- Tira os eventos do calendário que são tarefas do Mindwtr sincronizadas
--- com o Google Agenda: a tarefa (do Mindwtr) é a que aparece.
function Dashboard:dropSyncedEvents(events)
    if not (events and #events > 0 and self:getSetting("mindwtr_in_agenda") and self:mindwtrConfigured()) then
        return events
    end
    local ok, res = pcall(function()
        local tasks = Mindwtr.load(self:icsDir())
        return tasks and Mindwtr.dropSynced(events, tasks) or events
    end)
    if not ok then
        logger.warn("Repouso: tarefas sincronizadas:", res)
        return events
    end
    return res
end

--- Acrescenta as tarefas do Mindwtr com prazo no período (só lê o cache).
function Dashboard:withTaskEvents(events, from, to, now)
    if not (self:getSetting("mindwtr_in_agenda") and self:mindwtrConfigured()) then return events end
    local ok, merged = pcall(function()
        local tasks = Mindwtr.load(self:icsDir())
        if not tasks then return events end
        return Mindwtr.mergeEvents(events, Mindwtr.dueEvents(tasks, from, to, now or os.time()))
    end)
    if not ok then
        logger.warn("Repouso: tarefas na agenda:", merged)
        return events
    end
    return merged
end

--- Baixa calendário e/ou clima ligando o Wi-Fi se preciso; depois chama done.
--[[ Testar configuração: consulta cada fonte na rede e diz o que está certo,
     sem gravar nada no cache (a tela continua com os dados de antes).
     Nunca mostra as URLs (as do Google Agenda são secretas). Devolve linhas. ]]
function Dashboard:testSetup(http)
    http = http or require("repouso_http")
    local lines = {}
    local function line(ok, txt, kind, err)
        lines[#lines + 1] = (ok and "✓ " or "✗ ") .. txt .. (err and (": " .. Dashboard.explainError(err, kind)) or "")
    end
    -- calendários
    local urls, labels = self:calendarUrls()
    if #urls == 0 then
        lines[#lines + 1] = "· Calendários: nenhuma URL (arquivos .ics locais não precisam de rede)"
    end
    for i, u in ipairs(urls) do
        if i > 10 then lines[#lines + 1] = string.format("· e mais %d calendário(s) não testado(s)", #urls - 10) break end
        local name = (labels and labels[u]) or ("Calendário " .. i .. " (" .. ((u:match("^%a+://([^/?#]+)")) or "?") .. ")")
        local ok, text, err = pcall(http.get, u, "text/calendar")
        if not ok then text, err = nil, text end
        if text and text:find("BEGIN:VCALENDAR", 1, true) then
            local n = 0
            for _ in text:gmatch("BEGIN:VEVENT") do n = n + 1 end
            line(true, string.format("%s: %d evento(s) no arquivo", name, n))
        elseif text then
            line(false, name, "calendar", "a resposta não é um calendário (confira se é o endereço secreto no formato iCal)")
        else
            line(false, name, "calendar", err or "falha de rede")
        end
        text = nil -- luacheck: ignore
        collectgarbage("collect")
    end
    -- tarefas
    if self:mindwtrConfigured() then
        local src, user, pass = self:mindwtrSource()
        if not src then
            line(false, "Mindwtr", "mindwtr", user)
        else
            local url = Mindwtr.dataUrl(src)
            local headers = (user and user ~= "") and http.basicAuth(user, pass) or nil
            local ok, text, err, code = pcall(http.get, url, "application/json", 0, headers)
            if not ok then text, err = nil, text end
            if text then
                local data = http.decodeJSON(text)
                text = nil -- luacheck: ignore
                local n = type(data) == "table" and type(data.tasks) == "table" and #data.tasks
                if n then line(true, string.format("Mindwtr: data.json lido (%d tarefa(s) no total)", n))
                else line(false, "Mindwtr", "mindwtr", "resposta não é o data.json do Mindwtr") end
                data = nil -- luacheck: ignore
                collectgarbage("collect")
            elseif code == 401 or code == 403 then
                line(false, "Mindwtr", "mindwtr", "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")")
            else
                line(false, "Mindwtr", "mindwtr", err or "falha de rede")
            end
        end
    else
        lines[#lines + 1] = "· Mindwtr: não configurado"
    end
    -- clima
    local lat, lon = self:getSetting("weather_lat"), self:getSetting("weather_lon")
    if not (self:getSetting("show_weather") and lat and lon) then
        lines[#lines + 1] = "· Clima: cidade não definida ou clima desligado"
    else
        local key = self:pirateKey()
        if key then
            local ok, text, err, code = pcall(http.get, Weather.pirateUrl(key, lat, lon), "application/json")
            if not ok then text, err = nil, text end
            if text and Weather.parse(text, os.time()) then
                line(true, "Pirate Weather: chave aceita")
            elseif code == 401 or code == 403 then
                line(false, "Pirate Weather", "weather", "chave do Pirate Weather recusada")
            elseif code == 429 then
                line(false, "Pirate Weather", "weather", "limite de consultas do Pirate Weather atingido")
            else
                local msg = tostring(text and "resposta inválida" or err or "falha de rede")
                line(false, "Pirate Weather", "weather", (msg:gsub(key:gsub("%p", "%%%0"), "…")))
            end
        end
        local ok, text, err = pcall(http.get, Weather.forecastUrl(lat, lon), "application/json")
        if not ok then text, err = nil, text end
        if text and Weather.parse(text, os.time()) then
            line(true, "Open-Meteo: previsão recebida" .. (key and " (reserva)" or ""))
        else
            line(false, "Open-Meteo", "weather", text and "resposta inválida" or err or "falha de rede")
        end
    end
    return lines
end

function Dashboard:testSetupInteractive()
    local run = function()
        local msg = InfoMessage:new{ text = "Testando calendários, tarefas e clima…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local ok, lines = pcall(self.testSetup, self)
        UIManager:close(msg)
        local text = ok and table.concat(lines, "\n") or ("Erro no teste: " .. tostring(lines))
        Log.add("info", "teste de configuração: " .. text:gsub("\n", " | "))
        UIManager:show(require("ui/widget/textviewer"):new{ title = "Testar configuração", text = text })
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("teste", run)) else Safe.call("teste", run) end
end

--- "Atualizar" das notícias: liga o Wi-Fi se preciso e baixa só as notícias.
function Dashboard:refreshNewsInteractive(done)
    local was_on = wifiOn()
    local run = function()
        local msg = InfoMessage:new{ text = "Baixando notícias…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local line, err = self:fetchNews()
        UIManager:close(msg)
        if line then Log.add(err and "aviso" or "info", "atualização: " .. line) end
        if err and line then UIManager:show(InfoMessage:new{ text = line }) end
        self:saverWifiOff(was_on)
        if done then done() end
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("notícias", run)) else Safe.call("notícias", run) end
end

function Dashboard:downloadInteractive(do_cal, do_weather, done)
    local was_on = wifiOn()
    local run = function()
        self:download(false, do_cal, do_weather, function()
            self:saverWifiOff(was_on)
            if done then done() end
        end)
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
end

-- Popups
function Dashboard:showWeatherPopup() return require("repouso_panels").showWeather(self) end
function Dashboard:showAgendaPopup() return require("repouso_panels").showAgenda(self) end
Dashboard.showWeek = Dashboard.showAgendaPopup

--- Executa a ação de uma área tocada (livro, agenda, clima).
function Dashboard:runAction(action)
    if type(action) ~= "table" then return end
    local ok, err = pcall(function()
        if action.open then self:openBook(action.open)
        elseif action.tasks then require("repouso_panels").showTasks(self)
        elseif action.projects then require("repouso_panels").showProjects(self)
        elseif action.reading then
            -- cada cartão abre a sua janela: Hoje, Média diária (semana), Sequência.
            -- Com o Reading Insights instalado, a janela equivalente dele; senão
            -- (ou se falhar), a do Repouso.
            local kind = type(action.reading) == "string" and action.reading or "week"
            local RI_POPUP = { today = "ReadingInsightsPopup", week = "ReadingHeatmapPopup", streak = "ReadingStreakPopup",
                year = "ReadingShelfPopup" }
            local opened = false
            if self:getSetting("reading_insights") ~= false then
                local okr, res = pcall(function() return require("repouso_ri").open(self.ui, RI_POPUP[kind]) end)
                opened = okr and res == true
            end
            if not opened then
                local Panels = require("repouso_panels")
                if kind == "today" then Panels.showReadingToday(self)
                elseif kind == "streak" then Panels.showStreak(self)
                else Panels.showReadingWeek(self) end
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
            -- sem Wi-Fi (recusou ligar, ou não há rede): diz que os dados continuam os mesmos
            UIManager:scheduleIn(45, function()
                if finished or isConnected() then return end
                if scr and self.standby_screen ~= scr then return end -- já saiu do painel
                local okf, ft = pcall(self.freshText, self)
                UIManager:show(InfoMessage:new{
                    text = "Sem internet: " .. ((okf and ft) and ft:gsub("^atualizado", "dados de") or "nada foi atualizado") .. ".",
                    timeout = 4 })
            end)
        elseif action.diagnostic then UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
        elseif action.event then require("repouso_panels").showEvent(self, action.event)
        elseif action.task then
            local _, fetched = Mindwtr.load(self:icsDir())
            require("repouso_panels").showTaskDetails(self, action.task, fetched)
        elseif action.news_item then require("repouso_panels").showNewsItem(self, action.news_item)
        elseif action.news then require("repouso_panels").showNews(self)
        elseif action.week then self:showAgendaPopup()
        elseif action.weather then self:showWeatherPopup() end
    end)
    if not ok then
        Dashboard.diag.last_error = "toque: " .. tostring(err)
        logger.warn("Repouso: erro no toque", err)
        UIManager:show(InfoMessage:new{ text = "Erro:\n" .. tostring(err) })
    end
end

--- Área tocável sob um ponto (a menor, se houver sobreposição).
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
    return best
end



-- tela de descanso: repouso_lock.lua. Se não carregar, o Kindle bloqueia com a
-- imagem do KOReader e o resto do plugin continua funcionando.
do
    local ok, err = pcall(function() require("repouso_lock")(Dashboard) end)
    if not ok then
        logger.warn("Repouso: tela de descanso não carregou:", err)
        Dashboard.diag = Dashboard.diag or {}
        Dashboard.diag.last_error = "repouso_lock.lua: " .. tostring(err)
        Dashboard.patchScreensaver = function() end
        Dashboard.lockTestInteractive = function()
            UIManager:show(InfoMessage:new{ text = "A tela de descanso não carregou: reinstale o plugin.\n\n" .. tostring(err) })
        end
        Dashboard._lock_error = tostring(err)
    end
end

--- Janela com as últimas linhas do registro do plugin.
-- Configurações que entram no relatório (nada de endereços, senhas ou local)
local REPORT_KEYS = { "screensaver_enabled", "theme", "night_from", "night_to", "keep_awake",
    "full_refresh_every", "battery_saver", "battery_saver_below", "news_font", "clock_size", "show_battery", "show_agenda", "days_ahead", "max_events",
    "auto_refresh_hours", "show_today_line", "reminder_min", "screensaver_today_only", "show_calendar_tags",
    "show_weather", "weather_provider", "weather_refresh_hours", "forecast_days", "show_icons", "show_books", "book_count",
    "show_covers", "show_current", "next_source", "max_scan", "section_order", "show_stats", "show_pace",
    "daily_goal_min", "show_quote", "tap_actions", "update_check", "mindwtr_today_line", "mindwtr_in_agenda" }

--- Tira de um texto o que não deve sair do Kindle: endereços viram só o servidor.
function Dashboard.redact(text)
    text = tostring(text or "")
    text = text:gsub("(%a+://)[^%s/]*@", "%1") -- usuário:senha@ em URLs
    text = text:gsub("(%a+://[^%s/?#]+)[^%s]*", "%1/…")
    return text
end

--- Texto do relatório: versão, aparelho, memória, configurações, diagnóstico e registro.
function Dashboard:reportText()
    local out = {}
    local function add(l) out[#out + 1] = l end
    add("Relatório do Repouso " .. tostring(self:installedVersion()) .. " · " .. os.date("%d-%m-%Y %H:%M"))
    local okm, model = pcall(function() return Device.model end)
    add("Aparelho: " .. tostring(okm and model or "?"))
    local okv, ver = pcall(function() return require("version"):getCurrentRevision() end)
    if okv and ver then add("KOReader: " .. tostring(ver)) end
    add(string.format("Memória Lua: %.1f MB", collectgarbage("count") / 1024))
    local okb, bat = pcall(function() return Device:getPowerDevice():getCapacity() end)
    if okb and bat then add("Bateria: " .. tostring(bat) .. "%") end
    add("")
    add("== Configurações")
    for _, k in ipairs(REPORT_KEYS) do add(k .. " = " .. tostring(self:getSetting(k))) end
    add("calendários por URL = " .. #self:calendarUrls())
    add("clima configurado = " .. tostring(self:weatherConfigured()))
    add("fonte do clima = " .. self:weatherSourceText())
    add("Mindwtr = " .. (self:mindwtrCloudRef() and "servidor do KOReader"
        or (self:mindwtrConfigured() and "configuração manual" or "desligado")))
    add("")
    add("== Diagnóstico")
    local okd, diag = pcall(self.diagnosticText, self)
    add(okd and diag or ("erro ao montar o diagnóstico: " .. tostring(diag)))
    add("")
    add("== Registro (mais recente por último)")
    for _, l in ipairs(Log.tail(Log.MAX_LINES)) do add(l) end
    local text = Dashboard.redact(table.concat(out, "\n"))
    local city = self:getSetting("weather_city")
    if type(city) == "string" and #city >= 3 then
        local esc = city:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        text = text:gsub(esc, "(cidade)")
    end
    return text .. "\n"
end

--- Grava o relatório em <pasta do Repouso>/repouso-relatorio.txt (para mandar por USB).
function Dashboard:saveReport()
    local dir = self:icsDir()
    CalendarStore.ensureDir(dir)
    local path = dir .. "/repouso-relatorio.txt"
    local ok = Safe.writeFile(path, self:reportText())
    Log.info(ok and "relatório salvo" or "relatório: falha ao gravar")
    UIManager:show(InfoMessage:new{
        text = ok and ("Relatório salvo em:\n" .. path .. "\n\nLigue o Kindle no computador pelo USB e copie o arquivo.")
            or "Não foi possível gravar o relatório.",
    })
    return ok, path
end

function Dashboard:showLog()
    local lines = Log.tail(80)
    local text = #lines > 0 and table.concat(lines, "\n") or "O registro está vazio."
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok then
        UIManager:show(InfoMessage:new{ text = text })
        return
    end
    local viewer
    viewer = TextViewer:new{
        title = "Registro do Repouso",
        text = text,
        justified = false,
        buttons_table = Safe.buttons({{
            { text = "Apagar registro", callback = function()
                UIManager:close(viewer)
                Log.clear()
                Log.info("registro apagado pelo usuário")
            end },
            { text = "Salvar relatório", callback = function()
                UIManager:close(viewer)
                self:saveReport()
            end },
            { text = "Fechar", callback = function() UIManager:close(viewer) end },
        }}, "Registro"),
    }
    UIManager:show(viewer)
    -- mostra o fim (os eventos mais recentes)
    pcall(function() if viewer.scroll_text_w and viewer.scroll_text_w.scrollToBottom then viewer.scroll_text_w:scrollToBottom() end end)
end

--- "112 MB livres de 256 MB · plugin 1,4 MB" (ou só a parte do Lua, fora do Linux).
--- Memória disponível em kB (MemAvailable, ou livre + buffers + cache).
function Dashboard.memAvailableKB(meminfo)
    local text = meminfo
    if not text then
        local f = io.open("/proc/meminfo", "r")
        if f then text = f:read("*a"); f:close() end
    end
    if not text then return nil end
    local avail = tonumber(text:match("MemAvailable:%s*(%d+)"))
    if avail then return avail end
    local free = tonumber(text:match("MemFree:%s*(%d+)"))
    if not free then return nil end
    return free + (tonumber(text:match("Buffers:%s*(%d+)")) or 0) + (tonumber(text:match("\nCached:%s*(%d+)")) or 0)
end

--- Pouca memória: solta as capas guardadas (o coletor de lixo libera as que
--- nenhuma tela usa) e recolhe o lixo do Lua. true se precisou agir.
--- Limite de "pouca memória": 3% da RAM (entre 12 e 40 MB; 25 MB sem saber).
function Dashboard.memoryLimitMB(meminfo)
    local total = meminfo and tonumber(meminfo:match("MemTotal:%s*(%d+)"))
    if not total then return 25 end
    return math.max(12, math.min(40, math.floor(total / 1024 * 0.03 + 0.5)))
end

function Dashboard.relieveMemory(meminfo, limit_mb, now)
    if not meminfo then
        local f = io.open("/proc/meminfo", "r")
        if f then meminfo = f:read("*a"); f:close() end
    end
    local avail = Dashboard.memAvailableKB(meminfo)
    limit_mb = limit_mb or Dashboard.memoryLimitMB(meminfo)
    now = now or os.time()
    if not avail then return false end
    if avail / 1024 >= limit_mb then
        -- memória voltou (com folga): capas de novo
        if Dashboard.low_memory and avail / 1024 >= limit_mb + 10 then
            Dashboard.low_memory = nil
            Log.info("memória recuperada: capas de volta")
        end
        return false
    end
    -- já liberou há pouco e não adiantou: para de decodificar capas (sem vaivém)
    if Dashboard._relieved_at and now - Dashboard._relieved_at < 1800 then
        if not Dashboard.low_memory then
            Dashboard.low_memory = true
            Log.warn("memória continua baixa: telas sem capas até ela voltar")
        end
        for k in pairs(cover_cache) do cover_cache[k] = nil end
        for k in pairs(scaled_cache) do scaled_cache[k] = nil end
        return false
    end
    Dashboard._relieved_at = now
    for k in pairs(cover_cache) do cover_cache[k] = nil end
    for k in pairs(scaled_cache) do scaled_cache[k] = nil end
    collectgarbage("collect")
    Dashboard.diag.memory_relief = (Dashboard.diag.memory_relief or 0) + 1
    if not Dashboard._mem_logged then
        Dashboard._mem_logged = true
        Log.warn(string.format("pouca memória (%d MB livres): capas guardadas liberadas", math.floor(avail / 1024)))
    end
    return true
end

function Dashboard.memoryText(meminfo)
    local text = meminfo
    if not text then
        local f = io.open("/proc/meminfo", "r")
        if f then text = f:read("*a"); f:close() end
    end
    local parts = {}
    if text then
        local total = tonumber(text:match("MemTotal:%s*(%d+)"))
        local avail = tonumber(text:match("MemAvailable:%s*(%d+)"))
        if not avail then
            local free, buf, cached = tonumber(text:match("MemFree:%s*(%d+)")), tonumber(text:match("Buffers:%s*(%d+)")),
                tonumber(text:match("\nCached:%s*(%d+)"))
            if free then avail = free + (buf or 0) + (cached or 0) end
        end
        if total and avail then
            parts[#parts + 1] = string.format("%d MB livres de %d MB", math.floor(avail / 1024), math.floor(total / 1024))
        end
    end
    parts[#parts + 1] = string.format("Lua %.1f MB", collectgarbage("count") / 1024):gsub("%.", ",")
    return table.concat(parts, " · ")
end

--- Uma linha no topo do diagnóstico: "tudo certo" ou o que precisa de atenção.
function Dashboard:diagnosticSummary()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    local d = Dashboard.diag
    local issues = {}
    local function add(t) issues[#issues + 1] = t end
    if Dashboard._lock_error then add("a tela de descanso não carregou: reinstale o plugin") end
    if self:getSetting("screensaver_enabled") then
        if ok and Screensaver.show ~= Dashboard._wrapper then add("outro plugin está por cima da tela de descanso") end
        local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
        if delay == "gesture" then add("desbloqueio com gesto não é compatível") end
    end
    if d.safe_mode then add("modo seguro ligado (o aparelho reiniciou no bloqueio)") end
    if d.minimal then add("o último bloqueio usou a tela de emergência") end
    if d.last_result and tostring(d.last_result):find("erro", 1, true) then add("o último bloqueio falhou") end
    local slow = tonumber(self:getSetting("lock_slow_ms")) or 2000
    if d.timing_ms and d.timing_ms > slow then add(string.format("bloqueio lento (%.1f s)", d.timing_ms / 1000):gsub("%.", ",", 1)) end
    local okst, stale = pcall(self.staleText, self)
    if okst and stale then add("dados " .. stale) end
    if d.mindwtr_error then add("erro nas tarefas do Mindwtr") end
    if Dashboard.low_memory then add("pouca memória (capas desligadas)") end
    if #issues == 0 then return "Resumo: tudo certo" end
    return "Resumo: " .. table.concat(issues, "; ")
end

function Dashboard:diagnosticText()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    local d = Dashboard.diag
    local lines = {}
    do
        local oks, sum = pcall(self.diagnosticSummary, self)
        table.insert(lines, oks and sum or "Resumo: indisponível")
        table.insert(lines, "")
    end
    table.insert(lines, "Interceptação: " .. ((ok and Screensaver.show == Dashboard._wrapper)
        and "ativa (por cima de outros plugins)" or "outro plugin está por cima"))
    table.insert(lines, "Tela de descanso no menu: " .. (self:getSetting("screensaver_enabled") and "ligada" or "desligada"))
    table.insert(lines, "Preparo do KOReader (capa em tamanho real): "
        .. ((ok and Screensaver.setup == Dashboard._setup_wrapper) and "pulado quando o Repouso assume" or "não interceptado"))
    if Dashboard.noFramework() then
        local st = Dashboard.kaf_state or {}
        table.insert(lines, "KOReader: sem framework · serviço do bloqueio: " .. tostring(st.last or "não conferido")
            .. (st.count and string.format(" (recriado %dx)", st.count) or ""))
    else
        table.insert(lines, "KOReader: com o framework do Kindle")
    end
    do
        local okb, on = pcall(self.batterySaverOn, self)
        local pc = d.panel_counts
        table.insert(lines, "Economia de bateria: " .. tostring(self:getSetting("battery_saver"))
            .. ((okb and on) and " (ligada agora)" or " (desligada agora)")
            .. (pc and string.format(" · painel: %d montagens, %d completas, %d parciais, %d só relógio, %d puladas",
                pc.renders or 0, pc.full or 0, pc.ui or 0, pc.partial or 0, pc.skipped or 0) or "")
            .. (d.saver_wifi_off and string.format(" · Wi-Fi desligado %dx", d.saver_wifi_off) or ""))
    end
    local ss_type = G_reader_settings and G_reader_settings:readSetting("screensaver_type")
    table.insert(lines, "Tipo da tela de descanso do KOReader: " .. tostring(ss_type or "padrão")
        .. (ss_type == "disable" and " (\"manter a tela como está\": troque por \"capa do livro\")" or ""))
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    table.insert(lines, "Desbloqueio do KOReader: " .. tostring(delay or "padrão")
        .. (delay == "gesture" and " (incompatível: use outro)" or ""))
    local SUI = package.loaded["repouso_simpleui"]
    table.insert(lines, "Ações rápidas do SimpleUI: " .. ((SUI and (SUI.registered or 0) > 0)
        and string.format("%d registradas", SUI.registered) or "SimpleUI não encontrado"))
    if d.safe_mode then
        table.insert(lines, "Modo seguro: a suspensão anterior parou em \"" .. d.safe_mode
            .. "\" (o aparelho reiniciou?). A tela foi mostrada sem ícones e sem capas.")
    end
    if d.last_call then
        table.insert(lines, string.format("Última suspensão: %s (%s)", os.date("%d-%m-%Y %H:%M", d.last_call), d.where or "?"))
        table.insert(lines, "Resultado: " .. tostring(d.last_result))
        if d.timing then table.insert(lines, "Tempo para mostrar: " .. d.timing) end
    else
        table.insert(lines, "Última suspensão: o Repouso não foi chamado desde que o KOReader abriu")
    end
    if d.last_tap then table.insert(lines, "Último toque: " .. d.last_tap) end
    if d.last_error then table.insert(lines, "Último erro: " .. d.last_error) end
    if self:mindwtrConfigured() then
        local last = self:getSetting("mindwtr_last") or 0
        table.insert(lines, "Tarefas do Mindwtr: " .. (d.mindwtr_error and ("erro: " .. d.mindwtr_error)
            or (last > 0 and ("atualizadas " .. os.date("%d-%m-%Y %H:%M", last)) or "ainda não baixadas")))
    end
    if self:newsConfigured() then
        local last = tonumber(self:getSetting("news_last")) or 0
        table.insert(lines, "Notícias: " .. (d.news_error and ("erro: " .. d.news_error)
            or (last > 0 and ("atualizadas " .. os.date("%d-%m-%Y %H:%M", last)) or "ainda não baixadas")))
    end
    local okv, kover = pcall(function() return require("version"):getCurrentRevision() end)
    table.insert(lines, "KOReader: " .. tostring(okv and kover or "?") .. " · Repouso " .. self:installedVersion())
    local okm, mem = pcall(Dashboard.memoryText)
    if okm and mem then table.insert(lines, "Memória: " .. mem) end
    local okz, bytes, files = pcall(CalendarStore.cacheSize, self:icsDir())
    if okz then
        local un = CalendarStore.unsupported_count or 0
        if un > 0 then
            table.insert(lines, string.format("Calendários: %d evento(s) com repetição que o plugin não expande (aparecem só na primeira data)", un))
        end
        table.insert(lines, string.format("Cache: %d arquivo(s), %s", files,
            bytes >= 1048576 and string.format("%.1f MB", bytes / 1048576) or string.format("%d KB", math.ceil(bytes / 1024))))
    end
    table.insert(lines, "Registro: Repouso › Atualização e ajuda › Registro do Repouso")
    return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Menu
---------------------------------------------------------------------------
function Dashboard:spin(touchmenu, key, title, min, max, step, info)
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        title_text = title,
        info_text = info,
        value = self:getSetting(key),
        value_min = min,
        value_max = max,
        value_step = step or 1,
        value_hold_step = (step or 1) * 5,
        default_value = DEFAULTS[key],
        ok_text = "Salvar",
        callback = function(spin)
            self:setSetting(key, spin.value)
            BookAdvisor.invalidate()
            if touchmenu then touchmenu:updateItems() end
        end,
    })
end

--- Submenu "O que aparece no painel / na tela de descanso".
function Dashboard:sectionsMenu(mode, title, extra)
    local items = {}
    for _, s in ipairs(Dashboard.SECTIONS) do
        items[#items + 1] = {
            text = s.text,
            enabled_func = function() return self:sectionEnabled(s.key) end,
            checked_func = function() return self:shows(mode, s.key) end,
            callback = function()
                self:setHiddenIn(mode, s.key, not self:hiddenIn(mode, s.key))
                BookAdvisor.invalidate()
            end,
        }
    end
    local item = {
        text = title,
        help_text = mode == "screensaver"
            and "O que a tela de descanso mostra com o Kindle bloqueado. Uma seção cinza está desligada para os dois: ligue no menu dela (Tarefas do dia precisa também de Agenda e tarefas › Resumo de hoje sob a data; Meta da semana, da meta diária)."
            or "O que o painel mostra quando você o abre (menu, gesto ou ação rápida do SimpleUI). Uma seção cinza está desligada para os dois: ligue no menu dela (Tarefas do dia precisa também de Agenda e tarefas › Resumo de hoje sob a data; Meta da semana, da meta diária).",
        sub_item_table = items,
    }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

function Dashboard:toggle(key)
    return {
        checked_func = function() return self:getSetting(key) and true or false end,
        callback = function()
            self:setSetting(key, not self:getSetting(key))
            BookAdvisor.invalidate()
            Dashboard._year_cache = nil -- meta/contagem do ano podem mudar de origem
        end,
    }
end


function Dashboard:addUrlDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "URL do calendário (.ics)",
        input = "",
        input_hint = "https://calendar.google.com/…/basic.ics",
        description = "Google Agenda: Configurações › Agenda › Endereço secreto no formato iCal.\nCalDAV (Nextcloud, Fastmail…): escreva \"caldav \" antes do endereço do calendário; usuário e senha vêm do servidor de mesmo endereço no Armazenamento em nuvem.",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Adicionar", is_enter_default = true, callback = function()
                local url = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                local CalDav = require("repouso_caldav")
                url = CalDav.normalize(url) or url
                if not url:match("^https?://") and not url:match("^webcal://") and not CalDav.isCalDav(url) then
                    UIManager:show(InfoMessage:new{ text = "A URL deve começar com https://, http://, webcal:// ou \"caldav https://\"" })
                    return
                end
                if CalDav.isCalDav(url) and not CalDav.findServer(url, Mindwtr.cloudServers()) then
                    UIManager:show(InfoMessage:new{ text = "Adicionado. Falta cadastrar o servidor (endereço, usuário e senha) em Armazenamento em nuvem do KOReader, como WebDAV, com o mesmo endereço do calendário." })
                end
                local urls = self:getSetting("ics_urls")
                table.insert(urls, url)
                self:setSetting("ics_urls", urls)
                self:setSetting("last_fetch", 0)
                if touchmenu then touchmenu:updateItems() end
                self:refreshAll(false)
                self:wizardNext()
            end },
        }}, "Janela ".."URL do calendário (.ics)"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Dashboard:urlItems()
    local items = {}
    for i, url in ipairs(self:getSetting("ics_urls")) do
        table.insert(items, {
            text = url,
            keep_menu_open = true,
            callback = function(touchmenu)
                local ConfirmBox = require("ui/widget/confirmbox")
                UIManager:show(ConfirmBox:new{
                    text = "Remover este calendário?\n\n" .. url,
                    ok_text = "Remover",
                    ok_callback = function()
                        local urls = self:getSetting("ics_urls")
                        table.remove(urls, i)
                        self:setSetting("ics_urls", urls)
                        CalendarStore.removeCache(self:icsDir(), url)
                        if touchmenu then touchmenu:backToUpperMenu() end
                    end,
                })
            end,
        })
    end
    local ok, file_urls, labels = pcall(CalendarStore.fileUrls, self:icsDir())
    local in_menu = {}
    for _, u in ipairs(self:getSetting("ics_urls")) do in_menu[u] = true end
    for _, url in ipairs(ok and file_urls or {}) do
        if not in_menu[url] then
            local label = labels and labels[url]
            table.insert(items, { text = "(calendarios.txt) " .. (label and (label .. " — ") or "") .. url, enabled = false })
        end
    end
    if #items == 0 then
        table.insert(items, { text = "Nenhuma URL cadastrada", enabled = false })
    end
    return items
end

function Dashboard:radio(key, value, text)
    return {
        text = text,
        radio = true,
        checked_func = function() return self:getSetting(key) == value end,
        callback = function() self:setSetting(key, value) end,
    }
end

function Dashboard:setCity(result, touchmenu)
    self:setSetting("weather_city", result.name)
    self:setSetting("weather_lat", result.lat)
    self:setSetting("weather_lon", result.lon)
    Weather.invalidate()
    os.remove(Weather.cachePath(self:icsDir()))
    if touchmenu then touchmenu:updateItems() end
    self:download(false, false, true)
    self:wizardNext()
end

function Dashboard:cityDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Cidade para o clima",
        input = self:getSetting("weather_city") or "",
        input_hint = "São Paulo",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Buscar", is_enter_default = true, callback = function()
                local name = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                if name == "" then return end
                local function search()
                    local results, err = Weather.geocode(name)
                    if not results then
                        UIManager:show(InfoMessage:new{ text = "Erro na busca: " .. tostring(err) })
                        return
                    end
                    if #results == 0 then
                        UIManager:show(InfoMessage:new{ text = "Nenhuma cidade encontrada para \"" .. name .. "\"." })
                        return
                    end
                    local ButtonDialog = require("ui/widget/buttondialog")
                    local chooser
                    local buttons = {}
                    for _, r in ipairs(results) do
                        table.insert(buttons, {{ text = r.label, callback = function()
                            UIManager:close(chooser)
                            self:setCity(r, touchmenu)
                        end }})
                    end
                    table.insert(buttons, {{ text = "Cancelar", callback = function() UIManager:close(chooser) end }})
                    chooser = ButtonDialog:new{ title = "Escolha a cidade", buttons = buttons }
                    UIManager:show(chooser)
                end
                local ok, NetworkMgr = pcall(require, "ui/network/manager")
                if ok and NetworkMgr.runWhenOnline then
                    NetworkMgr:runWhenOnline(Safe.wrap("busca da cidade", search))
                else
                    search()
                end
            end },
        }}, "Janela ".."Cidade para o clima"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Janela de texto para uma configuração (endereço, usuário, senha).
function Dashboard:textSettingDialog(key, title, hint, is_password, touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local current = self:getSetting(key)
    dialog = InputDialog:new{
        title = title,
        input = (not is_password and type(current) == "string") and current or "",
        input_hint = hint,
        text_type = is_password and "password" or nil,
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Apagar", callback = function()
                UIManager:close(dialog)
                self:setSetting(key, nil)
                Mindwtr.invalidate()
                if touchmenu then touchmenu:updateItems() end
            end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local v = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                if key == "mindwtr_url" and v ~= "" and not v:match("^https?://") then
                    UIManager:show(InfoMessage:new{ text = "O endereço deve começar com https:// (ou http://)." })
                    return
                end
                self:setSetting(key, v ~= "" and v or nil)
                self:setSetting("mindwtr_last", 0) -- baixa de novo na próxima atualização
                if touchmenu then touchmenu:updateItems() end
            end },
        }}, "Janela " .. title),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Liga o Mindwtr a um servidor do Armazenamento em nuvem e a uma pasta dele.
function Dashboard:useMindwtrCloud(srv, folder, touchmenu)
    self:setSetting("mindwtr_cloud", { name = srv.name, address = srv.address })
    self:setSetting("mindwtr_folder", Mindwtr.normFolder(folder))
    self:setSetting("mindwtr_last", 0) -- baixa de novo na próxima atualização
    Dashboard.diag.mindwtr_error = nil
    Mindwtr.invalidate()
    Log.info("Mindwtr: servidor do Armazenamento em nuvem escolhido")
    if touchmenu then touchmenu:updateItems() end
    self:wizardNext()
    UIManager:show(InfoMessage:new{
        text = "Tarefas ligadas a " .. srv.name .. " · " .. Mindwtr.normFolder(folder)
            .. ".\n\nToque em \"Atualizar tarefas agora\" para baixar.",
        timeout = 4,
    })
end

--- Digitar o caminho da pasta (quando a listagem do servidor não funciona).
function Dashboard:mindwtrFolderDialog(srv, folder, touchmenu, note)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Pasta do Mindwtr em " .. srv.name,
        description = note,
        input = Mindwtr.normFolder(folder),
        input_hint = "/mindwtr",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Usar", is_enter_default = true, callback = function()
                local v = dialog:getInputText() or ""
                UIManager:close(dialog)
                self:useMindwtrCloud(srv, v, touchmenu)
            end },
        }}, "Janela pasta do Mindwtr"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local FOLDERS_PER_PAGE = 8

--- Navega pelas pastas do servidor (PROPFIND, só leitura).
function Dashboard:browseMindwtrFolder(srv, folder, touchmenu, page)
    folder = Mindwtr.normFolder(folder)
    page = page or 1
    local folders, has_data, has_enc = Mindwtr.listFolder(srv.address, srv.username, srv.password, folder)
    if not folders then
        Log.warn("Mindwtr: listagem de pastas falhou: " .. tostring(has_data))
        self:mindwtrFolderDialog(srv, folder, touchmenu,
            "Não foi possível listar as pastas (" .. tostring(has_data) .. "). Digite o caminho.")
        return
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local chooser
    local function go(fn) return function() UIManager:close(chooser); fn() end end
    local buttons = {}
    table.insert(buttons, {{ text = (has_data and "✓ " or "") .. "Usar esta pasta", callback = go(function()
        self:useMindwtrCloud(srv, folder, touchmenu)
    end) }})
    if folder ~= "/" then
        local parent = folder:match("^(.*)/[^/]+$")
        table.insert(buttons, {{ text = "‹ Pasta acima", callback = go(function()
            self:browseMindwtrFolder(srv, parent, touchmenu)
        end) }})
    end
    local pages = math.max(1, math.ceil(#folders / FOLDERS_PER_PAGE))
    if page > pages then page = pages end
    for i = (page - 1) * FOLDERS_PER_PAGE + 1, math.min(#folders, page * FOLDERS_PER_PAGE) do
        local name = folders[i]
        table.insert(buttons, {{ text = name .. "/", callback = go(function()
            self:browseMindwtrFolder(srv, (folder == "/" and "" or folder) .. "/" .. name, touchmenu)
        end) }})
    end
    if pages > 1 then
        local row = {}
        if page > 1 then
            table.insert(row, { text = "‹ Anteriores", callback = go(function()
                self:browseMindwtrFolder(srv, folder, touchmenu, page - 1)
            end) })
        end
        if page < pages then
            table.insert(row, { text = "Próximas ›", callback = go(function()
                self:browseMindwtrFolder(srv, folder, touchmenu, page + 1)
            end) })
        end
        table.insert(buttons, row)
    end
    table.insert(buttons, {
        { text = "Digitar caminho…", callback = go(function() self:mindwtrFolderDialog(srv, folder, touchmenu) end) },
        { text = "Cancelar", callback = function() UIManager:close(chooser) end },
    })
    local status = has_data and "data.json do Mindwtr encontrado aqui"
        or (has_enc and "aqui há data.enc.json: desligue a criptografia da sincronização no Mindwtr")
        or "sem data.json nesta pasta"
    chooser = ButtonDialog:new{
        title = srv.name .. " · " .. folder
            .. (pages > 1 and string.format(" (%d/%d)", page, pages) or "") .. "\n" .. status,
        buttons = Safe.buttons(buttons, "Pastas do WebDAV"),
    }
    UIManager:show(chooser)
end

--- Escolhe um servidor WebDAV já cadastrado no Armazenamento em nuvem do KOReader.
function Dashboard:chooseMindwtrServer(touchmenu)
    local servers = Mindwtr.cloudServers()
    local ref = self:mindwtrCloudRef()
    if #servers == 0 and not ref then
        UIManager:show(InfoMessage:new{
            text = "Nenhum servidor WebDAV no Armazenamento em nuvem do KOReader.\n\n"
                .. "Cadastre em Ferramentas › Armazenamento em nuvem › + › WebDAV, "
                .. "ou use \"Configurar à mão\".",
        })
        return
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local chooser
    local buttons = {}
    for _, srv in ipairs(servers) do
        local host = srv.address:match("^%a+://([^/]+)") or srv.address
        local mark = (ref and Mindwtr.findCloud(ref, { srv })) and "✓ " or ""
        table.insert(buttons, {{ text = mark .. srv.name .. " (" .. host .. ")", callback = function()
            UIManager:close(chooser)
            local start = (ref and Mindwtr.findCloud(ref, { srv }) and self:getSetting("mindwtr_folder")) or srv.folder
            local browse = Safe.wrap("pastas do WebDAV", function() self:browseMindwtrFolder(srv, start, touchmenu) end)
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(browse) else browse() end
        end }})
    end
    if ref then
        table.insert(buttons, {{ text = "Não usar servidor do KOReader (configurar à mão)", callback = function()
            UIManager:close(chooser)
            self:setSetting("mindwtr_cloud", nil)
            self:setSetting("mindwtr_folder", nil)
            self:setSetting("mindwtr_last", 0)
            Mindwtr.invalidate()
            if touchmenu then touchmenu:updateItems() end
        end }})
    end
    table.insert(buttons, {{ text = "Cancelar", callback = function() UIManager:close(chooser) end }})
    chooser = ButtonDialog:new{
        title = "Servidor WebDAV do Mindwtr\n(Armazenamento em nuvem do KOReader)",
        buttons = Safe.buttons(buttons, "Servidores WebDAV"),
    }
    UIManager:show(chooser)
end

function Dashboard:coordsDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local lat, lon = self:getSetting("weather_lat"), self:getSetting("weather_lon")
    dialog = InputDialog:new{
        title = "Coordenadas (latitude, longitude)",
        input = lat and string.format("%.4f, %.4f", lat, lon) or "",
        input_hint = "-23.5505, -46.6333",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local text = dialog:getInputText() or ""
                local a, b = text:match("^%s*(%-?[%d%.]+)%s*[,;%s]%s*(%-?[%d%.]+)%s*$")
                a, b = tonumber(a), tonumber(b)
                UIManager:close(dialog)
                if not a or not b or math.abs(a) > 90 or math.abs(b) > 180 then
                    UIManager:show(InfoMessage:new{ text = "Coordenadas inválidas. Use: -23.5505, -46.6333" })
                    return
                end
                self:setCity({ name = string.format("%.2f, %.2f", a, b), lat = a, lon = b }, touchmenu)
            end },
        }}, "Janela ".."Coordenadas (latitude, longitude)"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Dashboard:editHideWords(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Esconder eventos com estas palavras",
        description = "Separe com vírgulas. Maiúsculas e acentos não importam.",
        input = self:getSetting("hide_words") or "",
        input_hint = "aniversário, folga",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local txt = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                self:setSetting("hide_words", txt ~= "" and txt:sub(1, 1000) or nil)
                if touchmenu then touchmenu:updateItems() end
            end },
        }}, "Janela esconder eventos"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

---------------------------------------------------------------------------
-- 3.5: resumo da manhã (primeira tela do dia, entre 5 h e 11 h)
---------------------------------------------------------------------------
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
            evs = self:withHolidays(evs, sod, sod + 86400 - 1)
            data.events = Extras.Agenda.today(evs, now)
        end
    end
    if self:mindwtrConfigured() then
        local okt, tasks = pcall(Mindwtr.load, self:icsDir())
        local sel = okt and tasks and Mindwtr.select(tasks, now) or nil
        if sel then
            for _, group in ipairs({ sel.focus, sel.today }) do
                for _, it in ipairs(group or {}) do data.tasks[#data.tasks + 1] = it end
            end
        end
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

--- Aparece só uma vez por dia, de manhã, no painel.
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

---------------------------------------------------------------------------
-- 3.5: exportar e importar as configurações
---------------------------------------------------------------------------
-- O que vai para o arquivo: preferências, cidade, calendários e regras.
-- Não vão: senhas, estado interno (últimos downloads, avisos já mostrados).
local EXPORT_EXTRA = { "ics_dir", "books_dir", "tbr_collection", "weather_city", "weather_lat", "weather_lon",
    "pirate_key", "mindwtr_cloud", "mindwtr_folder", "mindwtr_url", "mindwtr_user",
    "holiday_state", "never_suggest", "calendar_rules", "hide_words", "hide_on_panel", "hide_on_lock" }
local EXPORT_SKIP = { last_fetch = true, mindwtr_last = true, mindwtr_pass = true, battery_log = true }

function Dashboard.exportKeys()
    local keys, seen = {}, {}
    for k in pairs(DEFAULTS) do if not EXPORT_SKIP[k] and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for _, k in ipairs(EXPORT_EXTRA) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    table.sort(keys)
    return keys
end

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do
        local key = type(k) == "number" and ("[" .. k .. "]") or string.format("[%q]", k)
        parts[#parts + 1] = indent .. "    " .. key .. " = " .. serialize(v[k], indent .. "    ") .. ","
    end
    if #parts == 0 then return "{}" end
    return "{\n" .. table.concat(parts, "\n") .. "\n" .. indent .. "}"
end
Dashboard._serialize = serialize

function Dashboard:exportPath() return self:icsDir() .. "/repouso-config.lua" end

function Dashboard:exportSettings()
    local data = {}
    for _, k in ipairs(Dashboard.exportKeys()) do
        local v = loadSettings():readSetting(k)
        if v ~= nil then data[k] = v end
    end
    CalendarStore.ensureDir(self:icsDir())
    local text = "-- Configurações do Repouso (" .. os.date("%d-%m-%Y %H:%M") .. ").\n"
        .. "-- Pode ter endereços secretos de calendário e a chave do clima: não compartilhe.\n"
        .. "return " .. serialize(data) .. "\n"
    if not Safe.writeFile(self:exportPath(), text) then return nil, "não foi possível gravar" end
    local n = 0
    for _ in pairs(data) do n = n + 1 end
    return n
end

--- Lê o arquivo exportado (sem executar nada além de uma tabela). Tabela ou nil, erro.
function Dashboard.readExport(text)
    if type(text) ~= "string" or text == "" then return nil, "arquivo vazio" end
    if #text > 200000 then return nil, "arquivo grande demais" end
    local fn, err = loadstring(text, "repouso-config")
    if not fn then return nil, "arquivo com erro: " .. tostring(err) end
    setfenv(fn, {})
    local ok, data = pcall(fn)
    if not ok or type(data) ~= "table" then return nil, "o arquivo não tem as configurações" end
    return data
end

function Dashboard:importSettings(text)
    local data, err = Dashboard.readExport(text)
    if not data then return nil, err end
    local allowed = {}
    for _, k in ipairs(Dashboard.exportKeys()) do allowed[k] = true end
    local n = 0
    for k, v in pairs(data) do
        local def = DEFAULTS[k]
        local tv = type(v)
        if allowed[k] and (tv == "string" or tv == "number" or tv == "boolean" or tv == "table")
            and (def == nil or type(def) == tv) then
            self:setSetting(k, v)
            n = n + 1
        end
    end
    BookAdvisor.invalidate()
    CalendarStore.invalidate()
    Weather.invalidate()
    Mindwtr.invalidate()
    Dashboard._tbr_memo = nil
    return n
end

function Dashboard:exportInteractive()
    local n, err = self:exportSettings()
    if not n then
        UIManager:show(InfoMessage:new{ text = "Não foi possível exportar: " .. tostring(err) })
        return
    end
    Log.info("configurações exportadas (" .. n .. " itens)")
    UIManager:show(InfoMessage:new{ text = string.format(
        "%d configurações salvas em\n%s\n\nGuarde o arquivo pelo USB. Ele pode ter endereços secretos de calendário e a chave do clima: não compartilhe. Senhas não vão para o arquivo.",
        n, self:exportPath()) })
end

function Dashboard:importInteractive()
    local path = self:exportPath()
    local f = io.open(path, "r")
    if not f then
        UIManager:show(InfoMessage:new{ text = "Coloque o arquivo repouso-config.lua em\n" .. self:icsDir() .. "\ne tente de novo." })
        return
    end
    local text = f:read("*a"); f:close()
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = "Trocar as configurações atuais pelas do arquivo repouso-config.lua?",
        ok_text = "Importar",
        ok_callback = function()
            local n, err = self:importSettings(text)
            if not n then
                UIManager:show(InfoMessage:new{ text = "Não foi possível importar: " .. tostring(err) })
                return
            end
            Log.info("configurações importadas (" .. n .. " itens)")
            UIManager:show(InfoMessage:new{ text = string.format("%d configurações importadas.", n) })
        end,
    })
end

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
                    { text = "Menu incompleto: reinstale o plugin", keep_menu_open = true, callback = function()
                        UIManager:show(InfoMessage:new{ text = "O arquivo repouso_menu.lua não carregou. Copie de novo a pasta repouso.koplugin inteira.\n\n" .. tostring(Dashboard._menu_error) })
                    end },
                },
            }
        end
    end
end

-- Eventos do KOReader protegidos: um erro aqui vira aviso, não fecha o programa.
for _, name in ipairs({ "onReaderReady", "onFlushSettings", "onSuspend", "onCloseDocument", "onEndOfBook",
                         "onResume", "onNetworkConnected", "onCloseWidget", "onDispatcherRegisterActions" }) do
    local fn = Dashboard[name]
    if type(fn) == "function" then
        Dashboard[name] = function(...) return Safe.quiet("evento " .. name, fn, ...) end
    end
end
for _, name in ipairs({ "onShowRepouso", "onShowRepousoAgenda", "onShowRepousoWeather", "onShowRepousoTasks", "onShowRepousoNews", "onRefreshRepouso" }) do
    Dashboard[name] = Safe.wrap("ação " .. name, Dashboard[name])
end

return Dashboard
