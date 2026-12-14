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
    panel_focus = "normal",     -- 5.7: "tasks" = painel com as tarefas em destaque (sem os livros)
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
    quote_lines = 4,            -- 5.5: trecho do dia com até N linhas (2, 3 ou 4)
    quote_show_book = true,     -- 5.5: o livro e o autor embaixo do trecho
    auto_quiet = true,          -- 5.6: queda no meio de um preparo: pausa os preparos até reiniciar
    lock_xray = false,          -- 5.6: personagens do capítulo (X-Ray) na tela de descanso
    lock_template_by_time = false, -- 5.3: modelo da tela de descanso conforme a hora
    lock_template = "full",     -- tela de descanso: "full" (completa) | "cover" (capa) | "minimal" | "quote" (grifo do dia)
    font_size = "medium",       -- "small" | "medium" | "large"
    year_goal = 0,              -- livros por ano (0 = sem meta)
    lock_hint = true,           -- 4.8: tela de descanso com o rodapé "Bloqueado · como voltar"
    reading_insights = true,    -- 4.7: usa o Reading Insights (se instalado): janela, meta e contagem do ano
    panel_pages = true,         -- painel com páginas: Hoje, Semana, Tarefas
    language = "auto",          -- "auto" (o do KOReader) | "pt" | "en" | "es"
}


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
Dashboard.DEFAULTS = DEFAULTS

-- 5.4: tipo esperado das configurações sem padrão (as com padrão usam o tipo dele)
local SETTING_TYPES = {
    battery_log = "table", battery_panel = "table", calendar_rules = "table", known_calendars = "table",
    lock_tpl_undo = "table", mindwtr_queue = "table", never_suggest = "table", news_groups = "table",
    news_read = "table", news_saved = "table", quote_skip = "table", hide_on_panel = "table",
    hide_on_lock = "table", mindwtr_cloud = "table",
    cache_trim_at = "number", last_update_check = "number", last_update_try = "number",
    news_keep_days = "number", news_last = "number", year_goal = "number", weather_lat = "number",
    settings_version = "number",
    weather_lon = "number",
    hide_words = "string", news_save_dir = "string", pirate_key = "string", ics_dir = "string",
    books_dir = "string", tbr_collection = "string", weather_city = "string",
}
Dashboard.SETTING_TYPES = SETTING_TYPES

--- Configuração guardada, ou o padrão. Um valor de tipo errado (arquivo
--- editado à mão, importado ou de outra versão) vale como ausente; número
--- guardado como texto ("30") é convertido.
function Dashboard:getSetting(key)
    local v = loadSettings():readSetting(key)
    if v ~= nil then
        local def = DEFAULTS[key]
        local want = (def ~= nil and type(def)) or SETTING_TYPES[key]
        if want and type(v) ~= want then
            v = (want == "number" and tonumber(v)) or nil
        end
    end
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

--[[ 6.0: configurações migradas uma vez. `settings_version` diz até onde
o arquivo já foi convertido; cada passo roda uma só vez por instalação e
instalações novas começam na versão atual. Antes, as conversões rodavam a
cada abertura do KOReader. ]]
Dashboard.SETTINGS_VERSION = 7
Dashboard._store = function() return loadSettings() end -- (para os testes)

--- Converte o arquivo de configurações até a versão atual. Devolve a
--- versão encontrada (0 = anterior à 6.0) ou nil se já estava em dia.
function Dashboard.migrateSettings()
    local st = loadSettings()
    local from = tonumber(st:readSetting("settings_version")) or 0
    if from >= Dashboard.SETTINGS_VERSION then return nil end
    if from < 6 then
        -- quem já usava (configurações guardadas, sem idioma escolhido, de
        -- antes da 4.0) continua em português; instalação nova segue o KOReader
        if st:readSetting("language") == nil then
            for k in pairs(st.data or {}) do
                if k ~= "safe_checked_version" then st:saveSetting("language", "pt"); break end
            end
        end
        -- opções que saíram em versões antigas
        for _, k in ipairs(REMOVED_KEYS) do st:delSetting(k) end
    end
    -- 6.0.1: a semana de leitura saiu da página Semana do painel
    if from < 7 then st:delSetting("week_bars") end
    st:saveSetting("settings_version", Dashboard.SETTINGS_VERSION)
    pcall(st.flush, st)
    pcall(function()
        Log.info(string.format("configurações convertidas da versão %d para a %d", from, Dashboard.SETTINGS_VERSION))
    end)
    return from
end

--- Idioma das telas (o escolhido, ou o do KOReader).
function Dashboard.applyLanguage()
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and I18n then I18n.setLanguage(Dashboard.getSetting(Dashboard, "language")) end
end

function Dashboard:init()
    pcall(function() logger.info("Repouso: versão", Updater.installed() or "?") end)
    if Updater.finished_pending and not Dashboard._pending_logged then
        Dashboard._pending_logged = true
        Log.warn(string.format("atualização interrompida terminada ao abrir: %d arquivo(s) trocados", Updater.finished_pending))
    end
    loadSettings()
    pcall(Dashboard.migrateSettings)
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
    -- 5.5: o KOReader fechou no meio de um preparo do Repouso? (uma vez por sessão)
    if not Dashboard._activity_checked and type(self.checkLastActivity) == "function" then
        Dashboard._activity_checked = true
        local okc, closed = pcall(self.checkLastActivity, self)
        -- 5.6: fechou no meio de um preparo do Repouso: nesta sessão nada de
        -- preparos em segundo plano (a tela de descanso funciona igual)
        if okc and type(closed) == "table" and self:getSetting("auto_quiet") ~= false then
            Dashboard.quiet_session = closed.name
            Dashboard.diag.quiet_session = closed
            Log.warn("preparos pausados até reiniciar o KOReader: ele fechou durante \"" .. tostring(closed.name) .. "\"")
        end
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
    if self._warm_reading_fn then pcall(UIManager.unschedule, UIManager, self._warm_reading_fn); self._warm_reading_fn = nil end
    for _, k in ipairs({ "_defer_caches_fn", "_defer_reading_fn", "_xray_chap_fn", "_lock_cover_fn" }) do
        if self[k] then pcall(UIManager.unschedule, UIManager, self[k]); self[k] = nil end
    end
    if Dashboard.current == self then Dashboard.current = nil end
end

-- Momentos em que garantimos ficar por cima de outras interceptações
function Dashboard:onReaderReady()
    Dashboard.markBusy(8) -- o leitor ainda está paginando
    Dashboard.current = self
    Dashboard.patchScreensaver()
    -- 5.4.2: o primeiro bloqueio com o livro já encontra tudo pronto
    Dashboard._warm_reading_at = nil
    self:onPageUpdate()
    -- 5.8: a capa do bloqueio, uma vez por livro, com o leitor já parado
    if not self._lock_cover_fn then
        self._lock_cover_fn = function()
            self._lock_cover_fn = nil
            Dashboard.whenIdle(function()
                if Dashboard.quiet_session or Dashboard._suspended or self._closed then return end
                pcall(self.prepareLockCover, self)
            end)
        end
        UIManager:scheduleIn(10, self._lock_cover_fn)
    end
end
function Dashboard:onFlushSettings() Dashboard.patchScreensaver() end
-- 5.9: desligar ou reiniciar o aparelho encerra os downloads em andamento
-- (o processo separado não fica sozinho gravando arquivos)
function Dashboard:onPowerOff() require("repouso_bg").cancelAll("desligando") end
Dashboard.onReboot = Dashboard.onPowerOff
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
    Dispatcher:registerAction("repouso_new_task", {
        category = "none", event = "RepousoNewTask", title = "Repouso: nova tarefa no Mindwtr", general = true,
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
function Dashboard:onRepousoNewTask() require("repouso_panels").newTask(self); return true end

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
    Dashboard.lock_light = nil
    if self.standby_screen and not self.standby_screen.static then pcall(self.panelBattery, self, "open") end
    -- sem framework: o Kindle derrubou o serviço "framework iniciado" ao
    -- dormir; sem ele o próximo bloqueio não chega ao KOReader
    if Dashboard.noFramework() then
        UIManager:scheduleIn(1, function() pcall(Dashboard.checkFrameworkFlag) end)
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
--- 5.4: um lugar só para "esquecer o que foi calculado" (atualizar tudo,
--- importar configurações). O próximo uso relê dos arquivos; warmCaches
--- prepara de novo fora do bloqueio.
function Dashboard.invalidateCaches()
    BookAdvisor.invalidate()
    Dashboard._tbr_memo = nil
    CalendarStore.invalidate()
    Weather.invalidate()
    pcall(Extras.Highlight.invalidate)
    Mindwtr.invalidate()
    pcall(RSS.invalidate)
end

--- Pré-cálculo com registro de atividade (5.5: se o KOReader fechar no meio,
--- a próxima abertura sabe que o Repouso estava preparando o bloqueio).
--- 5.6: antes de um preparo: pausado nesta sessão (o KOReader fechou no
--- meio de um preparo da vez passada) ou outro plugin ocupado / memória curta?
--- Ocupado: tenta de novo em 2 minutos, até 5 vezes; depois desiste até o
--- próximo gatilho (abrir/fechar livro, acordar). true = não preparar agora.
Dashboard.DEFER_SECS, Dashboard.DEFER_MAX = 120, 5
function Dashboard:holdWarm(kind)
    if Dashboard.quiet_session then return true end
    local okb, reason = pcall(Dashboard.othersBusy, self.ui)
    if not okb then reason = nil end
    local key = "_defer_" .. kind
    if not reason then self[key .. "_n"] = nil; return false end
    local n = (self[key .. "_n"] or 0) + 1
    local d = Dashboard.diag
    d.warm_deferred = { reason = reason, at = os.time(), n = (d.warm_deferred and d.warm_deferred.n or 0) + 1 }
    if n > Dashboard.DEFER_MAX then
        self[key .. "_n"] = nil
        Log.info("preparo deixado para depois (" .. reason .. ")")
        return true
    end
    self[key .. "_n"] = n
    pcall(logger.info, "Repouso: preparo adiado:", reason)
    if not self[key .. "_fn"] then
        self[key .. "_fn"] = function()
            self[key .. "_fn"] = nil
            Dashboard.whenIdle(function()
                if self._closed or Dashboard._suspended then return end
                if kind == "caches" then self:warmCaches() else self:warmReading() end
            end)
        end
        UIManager:scheduleIn(Dashboard.DEFER_SECS, self[key .. "_fn"])
    end
    return true
end

function Dashboard:warmCaches()
    if self._closed then return end
    if self:holdWarm("caches") then return end
    if type(self.withActivity) ~= "function" then return self:_warmCaches() end
    return self:withActivity("preparo do bloqueio", self._warmCaches, self)
end

function Dashboard:_warmCaches()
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
    -- 5.4.2: lendo: estatísticas do livro e capa atual prontos para o bloqueio
    pcall(self.warmReading, self)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
    -- 6.0: e o retrato do bloqueio (tudo o que a tela de descanso vai ler)
    pcall(self.prepareLockSnapshot, self)
end


--[[ 4.6.1: o "ensaio" automático do bloqueio (4.5.0) saiu. Ele montava a
     tela de descanso inteira fora da tela logo depois de fechar um livro,
     junto com a tela inicial do SimpleUI, e no Kindle Basic 3 isso fechava
     o KOReader. O primeiro bloqueio volta a montar a tela na hora; o
     pré-cálculo acima (sugestões, agenda, trecho) continua. ]]

function Dashboard:scheduleWarm(secs)
    if self._warm_fn then UIManager:unschedule(self._warm_fn) end
    self._warm_fn = function() self._warm_fn = nil; Dashboard.whenIdle(function()
        -- fechou ou bloqueou enquanto esperava: o próximo agendamento refaz
        if self._closed or Dashboard._suspended then return end
        self:warmCaches()
    end) end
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
    -- 5.4: a janela Tarefas mostra quando a fila não conseguiu enviar
    Dashboard.diag.mindwtr_queue_error = (err and left > 0) and tostring(err) or nil
    Dashboard.diag.mindwtr_queue_dropped = dropped > 0 and dropped or nil
    if sent > 0 and not Dashboard._child and self.standby_screen and self.standby_screen.render then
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

--[[ 5.8: capa do livro aberto para o bloqueio. Pequena (cabe em qualquer
     tela do Repouso), preparada uma vez por livro com o aparelho acordado e
     guardada fora do cache das capas: limpezas de memória e o painel não a
     descartam. Antes o bloqueio com o livro aberto só achava a capa se o
     preparo da leitura tivesse rodado (adiado com memória apertada ou o
     X-Ray ocupado) e se o painel não a tivesse tirado do cache: na prática
     a tela Leitura saía sem capa. Sem a capa no cache do KOReader, usa a
     do próprio documento (como a tela de descanso do KOReader). ]]
Dashboard._lock_cover = nil

--- Tamanho máximo da capa guardada para o bloqueio (proporcional à tela).
function Dashboard.lockCoverBox()
    local w, h = 600, 800
    pcall(function() w, h = Device.screen:getWidth(), Device.screen:getHeight() end)
    local short, long = math.min(w, h), math.max(w, h)
    return math.floor(short * 0.6), math.floor(long * 0.7)
end

--- Reduz `bb` para caber em w×h (a original é liberada). Devolve a nova.
local function shrinkOwned(bb, w, h)
    local okd, bw, bh = pcall(function() return bb:getWidth(), bb:getHeight() end)
    if not okd or not bw or bw < 1 or bh < 1 then pcall(bb.free, bb); return nil end
    if bw <= w and bh <= h then return bb end
    local nw, nh = fitSize(bw, bh, w, h)
    local ok, small = pcall(function()
        return require("ui/renderimage"):scaleBlitBuffer(bb, nw, nh, true)
    end)
    if ok and small then return small end
    pcall(bb.free, bb)
    return nil
end

--- A capa do documento aberto (como a tela de descanso do KOReader).
local function documentCover(ui)
    local doc = ui and ui.document
    if not (doc and type(doc.getCoverPageImage) == "function") then return nil end
    local ok, bb = pcall(doc.getCoverPageImage, doc)
    if ok and bb then return bb end
    return nil
end

function Dashboard:prepareLockCover()
    if self._closed or Dashboard._suspended or not self:isReading() then return nil end
    if self:getSetting("show_covers") == false or self:getSetting("show_current") == false then return nil end
    if Dashboard.low_memory then return nil end
    local file = self.ui.document.file
    local lc = Dashboard._lock_cover
    if lc and lc.file == file then return lc.bb or nil end
    local bb
    pcall(function() bb = BookAdvisor.getCover(file) end)
    if not bb then bb = documentCover(self.ui) end
    if bb then
        local bw, bh = Dashboard.lockCoverBox()
        bb = shrinkOwned(bb, bw, bh)
    end
    Dashboard._lock_cover = { file = file, bb = bb or false }
    return bb
end

--- A capa preparada para o bloqueio, se for deste livro (nunca decodifica).
function Dashboard.lockCover(file)
    local lc = Dashboard._lock_cover
    if lc and lc.bb and lc.file == file then return lc.bb end
    return nil
end

local function getCover(file, w, h)
    local c = cover_cache[file]
    -- 5.8: a capa pequena do livro aberto, preparada para o bloqueio
    if not c then c = Dashboard.lockCover(file) or c end
    -- 5.4.2: bloqueio com livro aberto: só capas já decodificadas com o
    -- aparelho acordado (decodificar abre o banco de capas e pede memória)
    -- 5.8: pouca memória: também só o que já está pronto
    if c == nil and (Dashboard.lock_light or Dashboard.low_memory) then return nil end
    if c == nil then
        Safe.lockMiss("capas")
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
local function pruneCovers(books, current, open_file)
    local keep = {}
    for _, b in ipairs(books) do keep[b.file] = true end
    if current and current.file then keep[current.file] = true end
    -- 5.8: a capa do livro aberto fica, mesmo com os livros escondidos
    if open_file then keep[open_file] = true end
    for file in pairs(cover_cache) do
        if not keep[file] then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if not keep[key:match("^(.*)|[^|]*$")] then scaled_cache[key] = nil end
    end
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
-- 6.0: guardado por livro (não muda); no bloqueio, só o guardado
local md5_memo = {}
local function bookMd5(ui, file)
    if not file then return nil end
    if md5_memo[file] ~= nil then return md5_memo[file] or nil end
    if ui and ui.doc_settings and ui.document and ui.document.file == file then
        local ok, v = pcall(ui.doc_settings.readSetting, ui.doc_settings, "partial_md5_checksum")
        if ok and v then md5_memo[file] = v; return v end
    end
    if Safe.locking then Safe.lockMiss("identificação do livro"); return nil end
    local v = Dashboard._bookMd5Disk(file)
    md5_memo[file] = v or false
    return v
end

function Dashboard._bookMd5Disk(file)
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

--- Opções das estatísticas para `mode` e o livro atual. 5.4.2: na tela de
--- descanso com um livro aberto, só o que já está na memória (sem banco).
function Dashboard:statsOpts(mode, current)
    local opts = { cards = (mode == "standby" and self:getSetting("reading_cards")) and true or nil }
    if current and current.pages and (current.page or current.percent) then
        opts.md5 = bookMd5(self.ui, current.file)
        opts.page, opts.pages, opts.percent = current.page, current.pages, current.percent
        -- 6.0.2: como o SimpleUI, sem a média do banco vale a do plugin
        -- Estatísticas do livro aberto (memória)
        local ok, avg = pcall(function()
            local ui = self.ui
            if ui and ui.document and ui.document.file == current.file and ui.statistics then
                return tonumber(ui.statistics.avg_time)
            end
        end)
        if ok and avg and avg > 0 then opts.live_avg = avg end
    end
    -- 6.0: o bloqueio nunca abre o banco de estatísticas: usa o resultado
    -- preparado com o aparelho acordado
    if mode == "screensaver" and (Dashboard.lock_light or Safe.locking) then opts.cache_only = true end
    return opts
end

--- 5.4.2: lendo, prepara com o aparelho acordado o que o bloqueio vai usar:
--- estatísticas do livro (consulta ao banco aqui, não ao bloquear) e a capa
--- do livro atual já decodificada. Leve: não varre a biblioteca.
function Dashboard:warmReading()
    if self._closed or Dashboard._suspended or not self:isReading() then return end
    -- chamado de dentro do preparo do bloqueio: esse já conferiu
    if (Dashboard._activity_depth or 0) == 0 and self:holdWarm("reading") then return end
    if type(self.withActivity) ~= "function" then return self:_warmReading() end
    return self:withActivity("preparo da leitura", self._warmReading, self)
end

function Dashboard:_warmReading()
    Dashboard._warm_reading_at = os.time()
    local okc, cur = pcall(BookAdvisor.current, self.ui)
    if not okc then cur = nil end
    if self:getSetting("show_stats") ~= false then
        local okb, opts = pcall(self.statsOpts, self, "screensaver", cur)
        if okb then
            opts.cache_only = nil
            pcall(Extras.Stats.get, opts)
        end
    end
    if cur and cur.file and self:getSetting("show_current") ~= false and self:getSetting("show_covers") ~= false
        and not Dashboard.low_memory then
        pcall(getCover, cur.file)
    end
    pcall(self.prepareLockCover, self)
    -- 5.6: personagens do capítulo (X-Ray), prontos antes do bloqueio
    if self:getSetting("lock_xray") or self:usesReadingTemplate() then pcall(self.prepareXrayPeople, self) end
end

--[[ 6.0: retrato do bloqueio. Com o aparelho acordado e parado, lê tudo o
que a tela de descanso vai usar (agenda, feriados, tarefas, clima,
estatísticas, personagens e capas), do mesmo jeito que o bloqueio faria. No
bloqueio o Repouso só usa a memória (Safe.locking): sem disco, sem banco de
estatísticas, sem banco de capas. ]]
function Dashboard:prepareLockSnapshot()
    if self._closed or Dashboard._suspended or Safe.locking then return end
    if not self:getSetting("screensaver_enabled") then return end
    local reading = self:isReading()
    local saved = Dashboard.lock_light
    Dashboard.lock_light = reading or nil -- como o bloqueio vai estar
    local ok, ctx = pcall(self.buildContext, self, "screensaver")
    Dashboard.lock_light = saved
    if not ok then
        logger.warn("Repouso: retrato do bloqueio:", ctx)
        Dashboard.diag.snapshot_error = tostring(ctx)
        return
    end
    Dashboard.diag.snapshot_error = nil
    -- sem livro aberto o bloqueio mostra as capas das sugestões: decodifica
    -- agora (lendo, a do livro aberto já é preparada à parte)
    if ctx.show_covers and not reading and not Dashboard.low_memory then
        for _, b in ipairs(ctx.books or {}) do
            if b.file then pcall(getCover, b.file) end
        end
        if ctx.current_book and ctx.current_book.file then pcall(getCover, ctx.current_book.file) end
    end
    Dashboard._snapshot_at = os.time()
    return ctx
end

--- 5.6: até 3 personagens do capítulo atual, pelo próprio X-Ray (só o que
--- ele já mostraria nesta posição: nada de spoiler). Roda acordado, no
--- preparo da leitura; o bloqueio só lê a lista pronta. Sem o X-Ray, ou sem
--- as funções de spoiler dele, não mostra nada.
local function shortDesc(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if text == "" then return nil end
    local first = text:match("^(.-[%.!?])%s") or text
    return first
end
--- 5.7: por que não há personagens (só no Diagnóstico; 5.7.1: na tela,
--- sem personagens a seção some).
Dashboard.XRAY_HINTS = {
    no_plugin = "Instale e ative o plugin X-Ray para ver aqui os personagens do capítulo.",
    old_plugin = "Esta versão do X-Ray não informa o que já apareceu no livro; atualize o X-Ray.",
    no_data = "O X-Ray ainda não analisou este livro. Abra o X-Ray e gere a análise.",
    none_yet = "Nenhum personagem apareceu até este ponto do livro.",
}

--- Corta um texto em `n` caracteres (UTF-8 inteiro), com "…" no fim.
function Dashboard.cutText(t, n)
    local chars = {}
    for ch in tostring(t):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = ch
        if #chars > n then break end
    end
    if #chars <= n then return table.concat(chars) end
    return (table.concat(chars, "", 1, n - 1):gsub(" $", "")) .. "…"
end

local function xrayStatus(key, n)
    Dashboard._xray_status = { key = key, n = n, at = os.time() }
end

function Dashboard:prepareXrayPeople()
    Dashboard._xray_people = nil
    if not self:isReading() then return nil end
    local file = self.ui.document and self.ui.document.file
    if not file then return nil end
    Dashboard._xray_status_file = file
    local x = self.ui and self.ui.xray
    if type(x) ~= "table" then xrayStatus("no_plugin"); return nil end
    if type(x.isEntityVisibleAtCurrentPosition) ~= "function" or type(x.resolveEntityState) ~= "function" then
        xrayStatus("old_plugin"); return nil
    end
    if type(x.characters) ~= "table" or #x.characters == 0 then xrayStatus("no_data"); return nil end
    local okp, page = pcall(function() return x:getCurrentDocPage() end)
    page = okp and tonumber(page) or nil
    local okc, chap = pcall(function() return x:getCurrentChapterIndex(page) end)
    chap = okc and tonumber(chap) or nil
    -- 5.7.1: o capítulo desta lista (a troca de capítulo refaz)
    Dashboard._xray_chap_key = self:xrayChapterKey(page) or Dashboard._xray_chap_key
    local cands = {}
    for i, c in ipairs(x.characters) do
        if i > 400 then break end
        if type(c) == "table" and type(c.name) == "string" and c.name ~= "" then
            local okv, vis = pcall(x.isEntityVisibleAtCurrentPosition, x, c, chap, page)
            if okv and vis then
                local oks, role, _, desc = pcall(x.resolveEntityState, x, c, chap, page)
                if oks then
                    -- o capítulo mais recente (até o atual) em que ele mudou
                    local score = 0
                    for _, list in ipairs({ c.states, c.history }) do
                        if type(list) == "table" then
                            for _, st in ipairs(list) do
                                local ch = type(st) == "table" and tonumber(st.chapter_index or st.chapter)
                                if ch and (not chap or ch <= chap) and ch > score then score = ch end
                            end
                        end
                    end
                    cands[#cands + 1] = { name = c.name, desc = shortDesc(desc) or shortDesc(role),
                        score = score, order = i }
                end
            end
        end
    end
    table.sort(cands, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.order < b.order
    end)
    local list = {}
    for i = 1, math.min(4, #cands) do list[i] = { name = cands[i].name, desc = cands[i].desc } end
    if #list == 0 then xrayStatus("none_yet", 0); return nil end
    xrayStatus("ok", #list)
    -- onde o leitor está: o título do capítulo (curto), pelo sumário do KOReader
    local where
    pcall(function()
        local t = self.ui.toc and page and self.ui.toc:getTocTitleByPage(page)
        if type(t) == "string" then
            t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
            -- 6.0.2: capítulo que no sumário é só um número ("1", "12.",
            -- "IV"): "cap. 1", senão o número fica solto ao lado do rótulo
            local num = t:match("^(%d+)%.?$") or Dashboard.romanNumeral(t:match("^([IVXLCDMivxlcdm]+)%.?$"))
            if num then t = string.format(T("cap. %s"), num) end
            if #t > 0 then where = Dashboard.cutText(t, 22) end
        end
    end)
    Dashboard._xray_people = { file = file, page = page, list = list, where = where }
    return list
end

--- 6.0.2: título do capítulo da página `page` e quantas páginas faltam nele.
--- Só com o sumário já montado pelo KOReader (memória): nunca o monta, nem
--- no bloqueio. Título só com número vira "cap. N".
function Dashboard:chapterInfo(page)
    local toc = self.ui and self.ui.toc
    if not (toc and type(toc.toc) == "table" and #toc.toc > 0 and tonumber(page)) then return nil end
    local t = toc:getTocTitleByPage(page)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if t == "" then return nil end
    local num = t:match("^(%d+)%.?$") or Dashboard.romanNumeral(t:match("^([IVXLCDMivxlcdm]+)%.?$"))
    if num then t = string.format(T("cap. %s"), num) end
    local left
    if type(toc.getChapterPagesLeft) == "function" then
        local okl, l = pcall(toc.getChapterPagesLeft, toc, page)
        if okl and tonumber(l) and l >= 0 then left = math.floor(l) end
    end
    return t, left, num
end

--- 6.0.2: o texto em maiúsculas se for um numeral romano válido ("iv" →
--- "IV"); nil para palavras com as mesmas letras ("Mil", "Civil", "Lid").
function Dashboard.romanNumeral(s)
    if type(s) ~= "string" or s == "" or #s > 12 then return nil end
    local up = s:upper()
    if not (s == up or s == s:lower()) then return nil end
    -- em minúsculas, só i v x l (o "iv", "xii" dos livros): "mix", "di" e
    -- "mil" são palavras
    if s ~= up and s:find("[cdm]") then return nil end
    local vals = { I = 1, V = 5, X = 10, L = 50, C = 100, D = 500, M = 1000 }
    local n = 0
    for i = 1, #up do
        local v, nx = vals[up:sub(i, i)], vals[up:sub(i + 1, i + 1)]
        if nx and nx > v then n = n - v else n = n + v end
    end
    if n <= 0 or n > 3999 then return nil end
    local out, m = {}, n
    for _, p in ipairs({ { 1000, "M" }, { 900, "CM" }, { 500, "D" }, { 400, "CD" }, { 100, "C" }, { 90, "XC" },
            { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }) do
        while m >= p[1] do out[#out + 1] = p[2]; m = m - p[1] end
    end
    return table.concat(out) == up and up or nil
end

--- A lista pronta vale para o livro aberto agora (nunca a de outro livro).
function Dashboard:xrayPeopleFor(mode, template)
    if mode ~= "screensaver" or not self:isReading() then return nil end
    if not (self:getSetting("lock_xray") or template == "reading") then return nil end
    local p = Dashboard._xray_people
    local file = self.ui and self.ui.document and self.ui.document.file
    if not p or not file or p.file ~= file then return nil end
    return p.list, p.where
end



--- 5.7.1: chave "arquivo#capítulo" pelo sumário do KOReader (nil sem sumário).
function Dashboard:xrayChapterKey(pageno)
    local file = self.ui and self.ui.document and self.ui.document.file
    local toc = self.ui and self.ui.toc
    if not (file and toc and type(toc.getTocIndexByPage) == "function" and tonumber(pageno)) then return nil end
    local ok, idx = pcall(toc.getTocIndexByPage, toc, tonumber(pageno))
    if not ok or not idx then return nil end
    return file .. "#" .. tostring(idx)
end

--- 5.7.1: ao entrar num capítulo novo, refaz só a lista de personagens
--- (não o preparo inteiro), 5 s depois e com o leitor parado. Com o X-Ray
--- ou a memória ocupados, ou com os preparos pausados, deixa para a
--- próxima virada de página.
function Dashboard:checkXrayChapter(pageno)
    if self._xray_chap_fn or Dashboard.quiet_session then return end
    if not (self:getSetting("lock_xray") or self:usesReadingTemplate()) then return end
    local key = self:xrayChapterKey(pageno)
    if not key or key == Dashboard._xray_chap_key then return end
    self._xray_chap_fn = function()
        self._xray_chap_fn = nil
        if Dashboard._suspended or self._closed then return end
        Dashboard.whenIdle(function()
            if Dashboard._suspended or self._closed or not self:isReading() then return end
            local okb, busy = pcall(Dashboard.othersBusy, self.ui)
            if okb and busy then return end
            -- marcado antes: sem X-Ray, não tenta de novo a cada página
            Dashboard._xray_chap_key = key
            pcall(self.prepareXrayPeople, self)
        end)
    end
    UIManager:scheduleIn(5, self._xray_chap_fn)
end

--- Virar páginas: refaz o preparo do bloqueio no máximo a cada 10 minutos,
--- quando o leitor fica parado (nunca no meio de uma virada).
function Dashboard:onPageUpdate(pageno)
    if Dashboard._suspended or self._closed then return end
    -- 5.7.1: capítulo novo: os personagens do X-Ray acompanham
    pcall(self.checkXrayChapter, self, pageno)
    if self._warm_reading_fn then return end
    if os.time() - (Dashboard._warm_reading_at or 0) < 600 then return end
    self._warm_reading_fn = function()
        self._warm_reading_fn = nil
        Dashboard.whenIdle(function() self:warmReading() end)
    end
    UIManager:scheduleIn(15, self._warm_reading_fn)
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

function Dashboard:shows(mode, key, now)
    if not self:sectionEnabled(key) or self:hiddenIn(mode, key) then return false end
    if mode == "screensaver" and NIGHT_HIDDEN[key] and self:nightLock(now) then return false end
    return true
end

function Dashboard:setHiddenIn(mode, key, hidden)
    local h = {}
    for k, v in pairs(self:getSetting(hiddenKey(mode)) or {}) do h[k] = v end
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

    -- 5.7: painel com as tarefas em destaque (só com o Mindwtr configurado)
    local task_focus = mode == "standby" and not focus and self:getSetting("panel_focus") == "tasks"
        and self:mindwtrConfigured()
    local task_sel_cache
    local function taskSelection()
        if task_sel_cache ~= nil then return task_sel_cache or nil end
        task_sel_cache = false
        if not self:mindwtrConfigured() then return nil end
        local okt, tasks = pcall(Mindwtr.load, dir)
        if not (okt and tasks) then return nil end
        -- protegido: um arquivo de tarefas estranho não derruba o painel
        local oks, sel = pcall(function()
            local sl = Mindwtr.select(tasks, now)
            pcall(Mindwtr.selectMore, tasks, sl, now)
            for _, group in ipairs({ sl.focus or {}, sl.today or {}, sl.inbox or {}, sl.next or {}, sl.later or {}, sl.waiting or {} }) do
                for _, it in ipairs(group) do
                    local okd, d = pcall(Mindwtr.dueLabel, it, now)
                    it.due_text = okd and d or nil
                end
            end
            return sl
        end)
        if not (oks and type(sel) == "table") then
            if not oks then logger.warn("Repouso: tarefas do painel:", sel) end
            return nil
        end
        task_sel_cache = sel
        return sel
    end
    -- agenda: resumo de hoje, lembrete e "só hoje" na tela de descanso
    local today_line, tasks_line, tasks_late, checklist_line, checklist_task, checklist_short, reminder, agenda_scale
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
        local sel
        if okt and tasks then
            local oks, sl = pcall(Mindwtr.select, tasks, now)
            if oks then sel = sl else logger.warn("Repouso: tarefas de hoje:", sl) end
        end
        -- linha própria, em forma de botão: o toque abre a janela de tarefas
        local okl, tline, late = pcall(Mindwtr.todayText, sel)
        if okl then tasks_line, tasks_late = tline, late end
        -- ao lado do clima, embaixo do relógio: as tarefas de hoje pelo nome
        if sel and self:getSetting("side_tasks") ~= false and not task_focus then
            side_tasks = {}
            local seen = {}
            for _, grp in ipairs({ sel.focus or {}, sel.today or {}, sel.next or {}, sel.inbox or {} }) do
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
            local okc, line, item, short = pcall(Mindwtr.checklistLine, dir, sel, fetched)
            if okc then checklist_line, checklist_task, checklist_short = line, item, short end
        end
        -- tarefas em destaque: a lista já está no meio do painel
        if task_focus then tasks_line, tasks_late = nil, nil end
    end

    -- 5.7: modelo Leitura: o livro atual e as estatísticas mesmo com essas
    -- seções escondidas na tela de descanso (são o assunto do modelo)
    local lock_tpl = mode == "screensaver" and self:lockTemplate(now) or nil
    local reading_tpl = lock_tpl == "reading"
    local current, exclude = self:currentAndExclude()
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
    local show_stats = self:shows(mode, "stats") or (reading_tpl and self:sectionEnabled("stats"))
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
            local days_left = self:getSetting("show_pace") and Extras.Stats.daysToFinish(stats.left_secs, stats.avg_daily_secs)
            if days_left then
                -- 6.0.3: diz de onde vêm os dias ("no seu ritmo"); onde não
                -- couber, a forma curta. A conta inteira fica nos detalhes do livro.
                if days_left == 1 then
                    current.left_variants = { string.format(T("faltam ~%s · dá para terminar hoje"), dur),
                        string.format(T("~%s · termina hoje"), dur) }
                else
                    current.left_variants = { string.format(T("faltam ~%s · ~%d dias no seu ritmo"), dur, days_left),
                        string.format(T("~%s · ~%d dias no seu ritmo"), dur, days_left),
                        string.format(T("~%s · ~%d dias"), dur, days_left) }
                end
                current.left_text = current.left_variants[1]
            end
            -- 6.0.3: a conta, para a janela do livro (toque longo)
            Dashboard._pace_info = { file = current.file, left_secs = stats.left_secs, page_secs = stats.page_secs,
                avg_daily_secs = stats.avg_daily_secs, days_left = days_left }
        end
        -- 6.0.2: tempo e dias de leitura do livro, contados como no SimpleUI
        if current and stats and (tonumber(stats.book_secs) or 0) >= 60 then
            local bd = tonumber(stats.book_days) or 0
            current.read_text = string.format(T("%s lidos"), Extras.Stats.formatDuration(stats.book_secs))
                .. (bd > 0 and (" · " .. (bd == 1 and T("em 1 dia") or string.format(T("em %d dias"), bd))) or "")
        end
    end

    -- 6.0.2: o capítulo em que o leitor está (o espaço ao lado da capa)
    if current and current.page and self:isReading() then
        local okc, title, left, num = pcall(self.chapterInfo, self, current.page)
        if okc and title then current.chapter_text, current.chapter_left, current.chapter_num = title, left, num end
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
    local xray_people, xray_where
    do
        local ok, l, w = pcall(self.xrayPeopleFor, self, mode, lock_tpl)
        if ok and l then xray_people, xray_where = l, w end
    end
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
        -- 5.7.2: painel com as tarefas em destaque: sem a barra "Semana" (é leitura)
        week_goal = self:shows(mode, "week_goal", now) and not task_focus and (function()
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
        fill_tasks = (mode == "standby" and not show_agenda and not focus and not task_focus)
            and self:shows(mode, "tasks", now) and taskSelection() or nil,
        task_focus = task_focus and taskSelection() or nil,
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
        reading_cards = (mode == "standby" and show_stats and stats and self:getSetting("reading_cards")
            and not task_focus) and true or nil,
        weather_graph = self:getSetting("weather_graph") and true or nil,
        quote = quote,
        quote_lines = math.max(2, math.min(4, math.floor(tonumber(self:getSetting("quote_lines")) or 4))),
        quote_show_book = self:getSetting("quote_show_book") ~= false,
        xray_people = xray_people,
        xray_where = xray_where,
        reading_week = reading_tpl and stats and Dashboard.weekFromStats(stats, now) or nil,
        dark = self:isDarkRender(),
        -- 5.8: memória apertada no bloqueio não tira as capas: lá só entram as
        -- já preparadas (nada é decodificado), e reduzir uma delas pede pouco
        -- com pouca memória, só a tela de descanso, e só com capas já prontas
        show_covers = self:getSetting("show_covers") and (mode == "screensaver" or not Dashboard.low_memory),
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
        checklist_short = checklist_short,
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
        template = mode == "screensaver" and self:lockTemplate(now) or nil,
        lock_hint = (mode == "screensaver" and self:getSetting("lock_hint") ~= false) and Dashboard.unlockHint() or nil,
        locked_clock = self:getSetting("locked_clock"),
        clock_bold = self:getSetting("clock_bold"),
    }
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
        -- 6.0.1: a leitura da semana fica para a tela de descanso (modelo
        -- Leitura); a página Semana do painel é só da agenda
    elseif page == "tasks" then
        if self:mindwtrConfigured() then
            local okt, tasks = pcall(Mindwtr.load, self:icsDir())
            local sel = okt and tasks and Mindwtr.select(tasks, now) or { focus = {}, today = {}, next = {}, inbox = {} }
            if okt and tasks then pcall(Mindwtr.selectMore, tasks, sel, now) end
            for _, group in ipairs({ sel.focus, sel.today, sel.inbox or {}, sel.next, sel.later or {}, sel.waiting or {} }) do
                for _, it in ipairs(group) do it.due_text = Mindwtr.dueLabel(it, now) end
            end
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

-- 5.4: o resto do painel, por assunto, em arquivos próprios (antes tudo
-- aqui, com 2.700 linhas). Todos recebem as mesmas peças.
do
    local parts = { BookAdvisor = BookAdvisor, CalendarStore = CalendarStore, Device = Device, Extras = Extras, InfoMessage = InfoMessage, Log = Log, Mindwtr = Mindwtr, RSS = RSS, Safe = Safe, T = T, UIManager = UIManager, Updater = Updater, Weather = Weather, isConnected = isConnected, logger = logger, wifiOn = wifiOn }
    for _, name in ipairs({ "repouso_battery", "repouso_looks", "repouso_news", "repouso_wizard",
                            "repouso_events", "repouso_reading", "repouso_checks", "repouso_actions" }) do
        mixin(name, parts)
    end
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
for _, name in ipairs({ "onReaderReady", "onFlushSettings", "onSuspend", "onCloseDocument", "onEndOfBook", "onPageUpdate",
                         "onResume", "onNetworkConnected", "onCloseWidget", "onDispatcherRegisterActions",
                         "onPowerOff", "onReboot" }) do
    local fn = Dashboard[name]
    if type(fn) == "function" then
        -- 5.9: eventos que todos os plugins recebem: o Repouso nunca os
        -- consome (devolver true pararia o evento antes dos outros plugins)
        Dashboard[name] = function(...) Safe.quiet("evento " .. name, fn, ...); return nil end
    end
end
for _, name in ipairs({ "onShowRepouso", "onShowRepousoAgenda", "onShowRepousoWeather", "onShowRepousoTasks", "onRepousoNewTask", "onShowRepousoNews", "onRefreshRepouso" }) do
    Dashboard[name] = Safe.wrap("ação " .. name, Dashboard[name])
end

-- 5.9: nome próprio para os módulos do Repouso acharem o plugin. O KOReader
-- carrega o main.lua de cada plugin com dofile, então "main" não é o
-- Repouso (e pode ser o módulo de outro plugin que use esse nome).
package.loaded["repouso_main"] = Dashboard

return Dashboard
