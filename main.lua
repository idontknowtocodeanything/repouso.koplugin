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
    news_justify = false,       -- leitura das notícias: texto justificado
    news_save_comment = true,   -- 5.3: Salvar pede um comentário opcional
    news_prefetch = true,       -- baixa aos poucos o texto completo das manchetes novas (Wi-Fi já ligado)
    news_prefetch_max = 8,      -- ... até tantas por vez
    news_spacing = "normal",    -- leitura das notícias: "compact" | "normal" | "wide"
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
    quote_source = "recent",    -- grifo do dia: "recent" (livros recentes) | "current" (só o livro atual)
    lock_template_by_time = false, -- 5.3: modelo da tela de descanso conforme a hora
    lock_template = "full",     -- tela de descanso: "full" (completa) | "cover" (capa) | "minimal" | "quote" (grifo do dia)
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
    -- painel aberto ao bloquear: o tempo dormindo não conta como painel
    if Dashboard._panel_open then pcall(self.panelBattery, self, "close") end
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
    if self.standby_screen and not self.standby_screen.static then pcall(self.panelBattery, self, "open") end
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
        if self:getSetting("show_quote") or self:usesLockTemplate("quote") then
            self:todayQuote()
        end
        -- 5.3.1: estatísticas do dia (a 1ª consulta do dia varre 400 dias do
        -- banco de leitura): aqui, não no primeiro bloqueio do dia
        if self:getSetting("show_stats") ~= false then pcall(Extras.Stats.get, {}) end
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
        if self._closed then return end
        -- 5.3.1: rede nova: a falha de antes não vale mais
        local HttpClient = require("repouso_http")
        HttpClient.markUp()
        -- 5.2: primeiro o que ficou na fila do Mindwtr sem Wi-Fi
        pcall(HttpClient.inBackground, nil, self.flushMindwtrQueue, self)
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
    local ok, sent, dropped, err = pcall(Queue.flush, self, http)
    Dashboard._mw_flushing = nil
    if not ok then sent, dropped, err = 0, 0, tostring(sent) end
    local left = #Queue.list(self)
    Dashboard.diag.mindwtr_queue = string.format("fila do Mindwtr: %d enviada(s), %d descartada(s), %d esperando%s",
        sent, dropped, left, err and (" (" .. tostring(err) .. ")") or "")
    Log.add(err and "aviso" or "info", Dashboard.diag.mindwtr_queue)
    if sent > 0 and self.standby_screen and self.standby_screen.render then
        pcall(self.standby_screen.render, self.standby_screen)
        UIManager:setDirty(self.standby_screen, "ui")
    end
    return sent, dropped, err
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
        elseif allow_stale then
            -- 5.3.1: no bloqueio não lê coleções nem as configurações do SimpleUI
            tbr = memo and memo.files or {}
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
        never_compute = allow_stale,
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

--- 5.3: modelo da tela de descanso conforme a hora (faixas fixas). Cada
--- faixa sem escolha usa o modelo principal.
Dashboard.LOCK_BANDS = {
    { key = "late", from = 0, to = 5, name = "Madrugada (0 às 5 h)" },
    { key = "morning", from = 5, to = 12, name = "Manhã (5 às 12 h)" },
    { key = "afternoon", from = 12, to = 18, name = "Tarde (12 às 18 h)" },
    { key = "evening", from = 18, to = 24, name = "Noite (18 às 24 h)" },
}
Dashboard.LOCK_TEMPLATES = { full = true, cover = true, minimal = true, quote = true }

function Dashboard.lockBand(now)
    local h = os.date("*t", now or os.time()).hour
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        if h >= b.from and h < b.to then return b end
    end
    return Dashboard.LOCK_BANDS[1]
end

function Dashboard:lockTemplate(now)
    local base = self:getSetting("lock_template")
    if not Dashboard.LOCK_TEMPLATES[base] then base = "full" end
    if not self:getSetting("lock_template_by_time") then return base end
    local v = self:getSetting("lock_tpl_" .. Dashboard.lockBand(now).key)
    return Dashboard.LOCK_TEMPLATES[v] and v or base
end

--- 5.3.1: combinação sugerida de modelos por horário. Manhã e tarde ficam
--- "a de cima" (completa); madrugada mínima (bloqueio mais rápido) e noite
--- com o grifo do dia. Guarda o que havia antes para poder desfazer.
Dashboard.SUGGESTED_LOCK = {
    { "lock_template", "full" }, { "lock_template_by_time", true },
    { "lock_tpl_late", "minimal" }, { "lock_tpl_morning", nil },
    { "lock_tpl_afternoon", nil }, { "lock_tpl_evening", "quote" },
}
local NIL = "__nada__"

function Dashboard:usingSuggestedLock()
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local cur = self:getSetting(kv[1])
        if kv[1] == "lock_template" and cur == nil then cur = "full" end
        if cur ~= kv[2] then return false end
    end
    return true
end

function Dashboard:applySuggestedLock()
    if self:usingSuggestedLock() then return false end
    local undo = {}
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local cur = self:getSetting(kv[1])
        undo[kv[1]] = cur == nil and NIL or cur
    end
    self:setSetting("lock_tpl_undo", undo)
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do self:setSetting(kv[1], kv[2]) end
    return true
end

function Dashboard:undoSuggestedLock()
    local undo = self:getSetting("lock_tpl_undo")
    if type(undo) ~= "table" then return false end
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local v = undo[kv[1]]
        if v == NIL then v = nil end
        self:setSetting(kv[1], v)
    end
    self:setSetting("lock_tpl_undo", nil)
    return true
end

--- 5.3: grifo do dia com a origem escolhida e os "outro grifo" de hoje.
function Dashboard:quoteOptions(now)
    local opts = {}
    if self:getSetting("quote_source") == "current" then
        local okh, hist = pcall(BookAdvisor.history, 1)
        opts.only_file = okh and hist and hist[1] and hist[1].file or nil
    end
    local sk = self:getSetting("quote_skip")
    if type(sk) == "table" and sk.day == os.date("%Y-%m-%d", now or os.time()) then opts.skip = tonumber(sk.n) or 0 end
    return opts
end

--- `cached_only` (bloqueio): não procura grifos, só usa o que já foi escolhido.
function Dashboard:todayQuote(force, now, cached_only)
    local opts = self:quoteOptions(now)
    opts.cached_only = cached_only and not force or nil
    return Extras.Highlight.today(BookAdvisor.history(30), BookAdvisor.getMeta, BookAdvisor.dailyPick, force, opts)
end

--- Toque no trecho do dia (painel): o próximo grifo. Vale até a meia-noite.
function Dashboard:nextQuote(now)
    local day = os.date("%Y-%m-%d", now or os.time())
    local sk = self:getSetting("quote_skip")
    local n = (type(sk) == "table" and sk.day == day) and (tonumber(sk.n) or 0) or 0
    self:setSetting("quote_skip", { day = day, n = n + 1 })
    return n + 1
end

--- Algum horário usa este modelo? (para preparar o grifo antes do bloqueio)
function Dashboard:usesLockTemplate(name)
    if self:getSetting("lock_template") == name then return true end
    if not self:getSetting("lock_template_by_time") then return false end
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        if self:getSetting("lock_tpl_" .. b.key) == name then return true end
    end
    return false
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
    if self:shows(mode, "quote") or (mode == "screensaver" and self:lockTemplate(now) == "quote") then
        local okq, q = pcall(self.todayQuote, self, false, now, mode == "screensaver")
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
        -- economia de bateria: o relógio do painel anda de 5 em 5 minutos (avisado embaixo da data)
        clock_approx = (mode == "standby" and self:batterySaverOn()) or nil,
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
        template = mode == "screensaver" and self:lockTemplate(now) or nil,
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
        local okr, read = pcall(function() return require("repouso_panels").newsReadSet(self) end)
        read = okr and read or {}
        for _, it in ipairs(data and data.items or {}) do
            if want[it.group] then
                it.read = read[RSS.newsKey(it)] or nil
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
    local HttpClient = require("repouso_http")
    local ok, err = pcall(RSS.fetch, self:icsDir(), feeds, nil, nil, function(fn)
        -- 5.3.1: pedido de segundo plano (desiste na hora com a rede caída)
        UIManager:scheduleIn(0.5, function() Dashboard.whenIdle(function()
            local okb, e = pcall(HttpClient.inBackground, Dashboard.AUTO_TIMEOUT, fn)
            if not okb then
                Dashboard._news_running = nil
                Log.add("aviso", "notícias: " .. tostring(e))
            end
        end) end)
    end, function(n, errors)
        Dashboard._news_running = nil
        local line, failed = self:newsSummary(n, errors, #feeds)
        Log.add(failed and "aviso" or "info", "atualização automática: " .. line)
        -- com o Wi-Fi ainda ligado: o texto completo das manchetes novas, aos poucos
        UIManager:scheduleIn(3, function() Dashboard.whenIdle(function() pcall(self.prefetchNews, self) end) end)
    end)
    if not ok then
        Dashboard._news_running = nil
        Log.add("aviso", "notícias: " .. tostring(err))
    end
end

--- Baixa aos poucos o texto completo das notícias novas (até
--- `news_prefetch_max` por vez), para ler depois sem internet. Só com o
--- Wi-Fi já conectado; para se o Kindle bloquear, um livro abrir, a
--- economia de bateria ligar ou o Wi-Fi cair.
function Dashboard:prefetchNews()
    if Dashboard._prefetching or self:getSetting("news_prefetch") == false then return 0 end
    if not self:newsConfigured() or self:getSetting("travel_mode") then return 0 end
    local list = RSS.prefetchList(self:icsDir(), tonumber(self:getSetting("news_prefetch_max")) or 8)
    if #list == 0 then return 0 end
    Dashboard._prefetching = true
    local i, got = 0, 0
    local function stop(why)
        Dashboard._prefetching = nil
        local tried = why and (i - 1) or #list
        Dashboard.diag.news_prefetch = string.format("%d de %d texto(s) completos baixados", got, tried)
            .. (why and (" (parou: " .. why .. ")") or "")
        Log.add("info", "notícias: " .. Dashboard.diag.news_prefetch)
    end
    local function step()
        i = i + 1
        if i > #list then return stop() end
        if Dashboard._suspended then return stop("Kindle bloqueado") end
        if self:isReading() then return stop("livro aberto") end
        if self:batterySaverOn() then return stop("economia de bateria") end
        if not isConnected() then return stop("sem Wi-Fi") end
        local HttpClient = require("repouso_http")
        if HttpClient.isDown() then return stop(HttpClient.WEAK_TEXT) end
        local okp, full = pcall(HttpClient.inBackground, Dashboard.AUTO_TIMEOUT, RSS.prefetchOne, self:icsDir(), list[i])
        if okp and full then got = got + 1 end
        UIManager:scheduleIn(2, function() Dashboard.whenIdle(step) end)
    end
    step()
    return #list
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
    -- recarregou: o consumo do painel também recomeça
    if charging and self:getSetting("battery_panel") then self:setSetting("battery_panel", nil) end
    local before = self:getSetting("battery_log")
    local log = Dashboard.addBatterySample(before, now or os.time(), cap, charging)
    if #log ~= #(before or {}) or (log[#log] or {})[1] ~= ((before or {})[#(before or {})] or {})[1] then
        self:setSetting("battery_log", #log > 0 and log or nil)
    end
end

--- 5.1: consumo do painel. Ao abrir, guarda a bateria; ao fechar, soma o
--- tempo aberto e a queda (só fora da tomada). Zera ao recarregar.
function Dashboard:panelBattery(event, now)
    now = now or os.time()
    local ok, cap, charging = pcall(function()
        local powerd = Device:getPowerDevice()
        return powerd:getCapacity(), powerd.isCharging and powerd:isCharging() or false
    end)
    if not ok or type(cap) ~= "number" then return end
    if event == "open" then
        Dashboard._panel_open = { t = now, cap = cap, charging = charging }
        return
    end
    local o = Dashboard._panel_open
    Dashboard._panel_open = nil
    if not o or o.charging or charging then return end
    local secs = now - o.t
    -- subiu (ligou na tomada no meio) ou durou quase nada: não conta
    if secs < 60 or secs > 7 * 86400 or cap > o.cap + 2 then return end
    local acc = self:getSetting("battery_panel")
    acc = type(acc) == "table" and acc or {}
    self:setSetting("battery_panel", {
        secs = (tonumber(acc.secs) or 0) + secs,
        drop = (tonumber(acc.drop) or 0) + math.max(0, o.cap - cap),
        n = (tonumber(acc.n) or 0) + 1,
    })
end

local function plural(n, one, many) return n == 1 and one or many end

--- Texto da janela da bateria (linhas { text, muted }). Sem nada do aparelho:
--- tudo vem dos argumentos, para poder testar.
--- Nível ao fim de cada dia (até os últimos `max` dias): { {day = "13-12", cap = 64}, ... }.
function Dashboard.batteryDaily(log, max)
    local by_day, order = {}, {}
    for _, smp in ipairs(type(log) == "table" and log or {}) do
        if type(smp) == "table" and tonumber(smp[1]) and tonumber(smp[2]) then
            local d = os.date("%d-%m", smp[1])
            if not by_day[d] then order[#order + 1] = d end
            by_day[d] = smp[2]
        end
    end
    local out = {}
    for i = math.max(1, #order - (max or 7) + 1), #order do out[#out + 1] = { day = order[i], cap = by_day[order[i]] } end
    return out
end

function Dashboard.batteryReport(log, cap, charging, panel, saver, saver_active)
    local out = {}
    local function add(t, muted) out[#out + 1] = { text = t, muted = muted } end
    if type(cap) == "number" then
        add(string.format(T("Bateria %d%%"), cap) .. " · " .. (charging and T("na tomada") or T("fora da tomada")))
    end
    log = type(log) == "table" and log or {}
    local days = not charging and Dashboard.batteryDays(log, cap) or nil
    if charging then
        add(T("Carregando: a previsão recomeça quando sair da tomada."), true)
    elseif days then
        add(string.format(T("Dura ainda cerca de %d %s."), days, plural(days, T("dia"), T("dias"))))
    else
        add(T("Ainda sem dados para prever: precisa de 12 h fora da tomada e 2% de queda."), true)
    end
    if #log >= 2 then
        local first, last = log[1], log[#log]
        local span = last[1] - first[1]
        if span >= 12 * 3600 and first[2] > last[2] then
            local per_day = (first[2] - last[2]) / (span / 86400)
            add(string.format(T("Ritmo desde a última recarga: %.1f%% por dia (de %d%% para %d%% em %.1f dias)."),
                per_day, first[2], last[2], span / 86400))
        end
    end
    panel = type(panel) == "table" and panel or nil
    local secs = panel and tonumber(panel.secs) or 0
    if secs >= 600 then
        local drop = tonumber(panel.drop) or 0
        local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
        add(string.format(T("Painel aberto desde a última recarga: %d h %02d min, gastou %d%% (cerca de %.1f%% por hora)."),
            h, m, drop, drop / (secs / 3600)))
        -- 5.3: gasta muito? sugere a economia (só se ela não está ligada)
        if not saver_active and secs >= 3600 and drop / (secs / 3600) >= 2 then
            add(T("O painel está gastando bastante: ligue a economia de bateria (menu do Repouso › Economia de bateria)."))
        end
    else
        add(T("Consumo do painel: aparece depois de 10 minutos de painel aberto fora da tomada."), true)
    end
    if saver then add(saver, true) end
    -- nível ao fim de cada dia (as últimas amostras de até 7 dias)
    local daily = Dashboard.batteryDaily(log, 7)
    if #daily >= 2 then
        local parts = {}
        for _, d in ipairs(daily) do parts[#parts + 1] = string.format("%s: %d%%", d.day, d.cap) end
        out[#out + 1] = { text = T("Por dia: ") .. table.concat(parts, " · "), muted = true, daily = daily }
    end
    return out
end

function Dashboard:batteryLines()
    local cap, charging
    pcall(function()
        local powerd = Device:getPowerDevice()
        cap = powerd:getCapacity()
        charging = powerd.isCharging and powerd:isCharging() or false
    end)
    local m = self:getSetting("battery_saver")
    local saver = T("Economia de bateria: ") .. (self:batterySaverOn() and T("ligada agora")
        or m == "off" and T("desligada")
        or m == "on" and T("ligada")
        or string.format(T("automática (liga com até %d%%)"), tonumber(self:getSetting("battery_saver_below")) or 20))
    return Dashboard.batteryReport(self:getSetting("battery_log"), cap, charging, self:getSetting("battery_panel"), saver,
        self:batterySaverOn() or m == "on")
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

-- atualização do plugin e downloads: repouso_sync.lua
mixin("repouso_sync", { BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Extras = Extras, InfoMessage = InfoMessage, Log = Log, Mindwtr = Mindwtr, RSS = RSS, Safe = Safe, UIManager = UIManager, Updater = Updater, Weather = Weather, isConnected = isConnected, logger = logger })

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
            local ok, text, err, code, resp_headers
            if http.request then
                ok, text, err, code, resp_headers = pcall(http.request, url, { accept = "application/json", headers = headers })
            else
                ok, text, err, code = pcall(http.get, url, "application/json", 0, headers)
            end
            if not ok then text, err = nil, text end
            if text then
                local data = http.decodeJSON(text)
                text = nil -- luacheck: ignore
                local n = type(data) == "table" and type(data.tasks) == "table" and #data.tasks
                if n then line(true, string.format("Mindwtr: data.json lido (%d tarefa(s) no total)", n))
                else line(false, "Mindwtr", "mindwtr", "resposta não é o data.json do Mindwtr") end
                data = nil -- luacheck: ignore
                collectgarbage("collect")
                -- 5.2: Feita, Amanhã e + Nova vão conseguir gravar? (sem gravar nada)
                if n and http.request then
                    local okw, lines_w = pcall(Dashboard.mindwtrWriteCheck, http, url, headers, resp_headers)
                    for _, l in ipairs(okw and lines_w or {}) do lines[#lines + 1] = l end
                end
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

--- 5.2: o servidor do Mindwtr aceita gravar? Pergunta com OPTIONS (não
--- grava nada) e confere o ETag, que protege contra gravar por cima.
function Dashboard.mindwtrWriteCheck(http, url, auth, get_headers)
    local out = {}
    local _, _, code, h = http.request(url, { method = "OPTIONS", headers = auth, ok_codes = { 200, 204 } })
    local allow = h and (h.allow or h.Allow)
    if type(allow) == "string" and allow ~= "" then
        if allow:upper():find("PUT", 1, true) then
            out[#out + 1] = "✓ Mindwtr: o servidor aceita gravação (Feita, Amanhã e + Nova)"
        else
            out[#out + 1] = "✗ Mindwtr: o servidor não aceita gravação nessa pasta (só leitura): Feita, Amanhã e + Nova não vão funcionar"
        end
    elseif code == 401 or code == 403 then
        out[#out + 1] = "✗ Mindwtr: usuário sem permissão para gravar"
    else
        out[#out + 1] = "· Mindwtr: o servidor não diz se aceita gravação; Feita, Amanhã e + Nova avisam se não der"
    end
    local etag = get_headers and (get_headers.etag or get_headers.ETag or get_headers.Etag)
    if etag then
        out[#out + 1] = "✓ Mindwtr: gravação protegida contra mudanças feitas ao mesmo tempo (ETag)"
    else
        out[#out + 1] = "· Mindwtr: o servidor não manda ETag; evite marcar tarefas no Kindle enquanto o Mindwtr sincroniza"
    end
    return out
end

--- 5.2: o que não depende de rede: pasta das notícias salvas e grifos.
function Dashboard:testLocal()
    local lines = {}
    local okS, Saved = pcall(require, "repouso_saved")
    if okS then
        local ok, dir, err = pcall(Saved.writable, self)
        if ok and dir then
            lines[#lines + 1] = "✓ Notícias salvas: a pasta aceita gravar (" .. (dir:match("([^/]+)$") or dir) .. ")"
        else
            lines[#lines + 1] = "✗ Notícias salvas: " .. tostring(ok and err or dir)
        end
    end
    if self:usesLockTemplate("quote") or self:getSetting("show_quote") then
        local okq, q = pcall(self.todayQuote, self)
        if okq and q and q.text then
            local snip = q.text
            if #snip > 60 then snip = snip:sub(1, 60):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
            lines[#lines + 1] = "✓ Grifo do dia: “" .. snip .. "”"
        else
            lines[#lines + 1] = "· Grifo do dia: nenhum grifo nos livros recentes; a tela de descanso mostra a Mínima"
        end
    end
    local okU, prev = pcall(Updater.backupVersion)
    prev = okU and prev or nil
    lines[#lines + 1] = prev and ("✓ Versão anterior guardada: " .. prev .. " (dá para voltar sem internet)")
        or "· Versão anterior: será guardada na próxima atualização"
    return lines
end

function Dashboard:testSetupInteractive()
    local run = function()
        local msg = InfoMessage:new{ text = "Testando calendários, tarefas, clima e pastas…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local ok, lines = pcall(self.testSetup, self)
        if ok then
            local okl, extra = pcall(self.testLocal, self)
            for _, l in ipairs(okl and extra or {}) do lines[#lines + 1] = l end
        end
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
        elseif action.quote then
            -- 5.3: toque no trecho do dia: o próximo grifo (até a meia-noite)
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

-- diagnóstico, relatório e memória: repouso_diag.lua
mixin("repouso_diag", { CalendarStore = CalendarStore, Device = Device, InfoMessage = InfoMessage, Log = Log, Safe = Safe, UIManager = UIManager, cover_cache = cover_cache, scaled_cache = scaled_cache })

-- ajudantes do menu (números, opções, pastas, cidade): repouso_settings.lua
mixin("repouso_settings", { BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage, Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather })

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

-- exportar e importar as configurações: repouso_export.lua
mixin("repouso_export", { BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, DEFAULTS = DEFAULTS, InfoMessage = InfoMessage, Log = Log, Mindwtr = Mindwtr, Safe = Safe, UIManager = UIManager, Weather = Weather, loadSettings = loadSettings })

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
