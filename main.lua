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

local DEFAULTS = require("repouso_defaults")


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
    mindwtr_queue = "table", never_suggest = "table", news_groups = "table",
    news_read = "table", news_saved = "table", quote_skip = "table", hide_on_panel = "table",
    hide_on_lock = "table", mindwtr_cloud = "table", obsidian_cloud = "table",
    cache_trim_at = "number", last_update_check = "number", last_update_try = "number",
    news_keep_days = "number", news_last = "number", news_per_feed = "number", news_max_age = "number", panel_clock_step = "number", year_goal = "number", weather_lat = "number",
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
    local v = loadSettings():readSetting(key) -- 7.5.1: Obsidian desligado = sem cofre nem servidor
    if (key == "obsidian_vault" or key == "obsidian_cloud") and loadSettings():readSetting("obsidian_off") then return nil end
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
    Dashboard._soft_dirty = nil -- 7.1: o que estava pendente foi junto
    -- 6.6.7: qualquer ajuste muda a assinatura do painel (a tela toda é
    -- atualizada, não só a faixa do relógio)
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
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

--- 6.6: o servidor do cofre do Obsidian ({ name, address }, ou nil).
function Dashboard:vaultCloudRef()
    local ref = self:getSetting("obsidian_cloud")
    if type(ref) == "table" and type(ref.address) == "string" and ref.address:match("^https?://") then
        return ref
    end
end

--- Tudo que a sincronização do cofre precisa (ou nil, erro). Usuário e senha
--- vêm do Armazenamento em nuvem do KOReader, na hora.
function Dashboard:vaultSource()
    local ref = self:vaultCloudRef()
    if not ref then return nil, "servidor do cofre não definido" end
    local dir = self:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then return nil, "pasta do cofre no Kindle não definida" end
    local srv = Mindwtr.findCloud(ref, Mindwtr.cloudServers())
    if not srv then
        return nil, "o servidor \"" .. tostring(ref.name or ref.address)
            .. "\" não está mais no Armazenamento em nuvem do KOReader"
    end
    -- 6.6.1: uma nota só (o nome dela dentro da pasta), ou a pasta inteira
    local only = self:getSetting("obsidian_note")
    if type(only) ~= "string" or only == "" then only = nil end
    return { address = srv.address, user = srv.username, pass = srv.password,
        folder = self:getSetting("obsidian_remote") or srv.folder, dir = dir, only = only,
        -- 7.0.3: com uma nota só, as tarefas do TaskNotes vêm junto
        extra = only and require("repouso_tasknotes").syncDirs(dir) or nil,
        manifest = self:icsDir() .. "/obsidian-sync.lua", deletes = self:vaultDeletesPath() }
end

function Dashboard:vaultDeletesPath() return self:icsDir() .. "/obsidian-deletes.lua" end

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
Dashboard.SETTINGS_VERSION = 13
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
    if from < 8 then Dashboard.migrateOptions63(st) end
    if from < 9 then Dashboard.migrateOptions66(st) end
    -- 6.6.5: as estatísticas saem da tela de descanso (ficam no painel);
    -- quem quiser as liga de novo em Tela de descanso, Estatísticas de leitura
    if from < 10 then
        local h = st:readSetting("hide_on_lock")
        h = type(h) == "table" and h or {}
        h.stats = true
        st:saveSetting("hide_on_lock", h)
    end
    -- 7.0: os modos. Quem já usava ganha o modo mais parecido com o que via
    -- (e os ajustes dele); instalação nova começa no Completo.
    if from < 11 and st:readSetting("mode") == nil then
        Dashboard._pending_mode = Dashboard.guessMode(function(k) return st:readSetting(k) end)
    end
    -- 7.0.2: um modo para cada tela (o de antes vale nas duas)
    if from < 12 then pcall(Dashboard.migrateModes, st) end
    if from >= 11 and from < 13 then pcall(Dashboard.migrateWeather74, st) end
    st:saveSetting("settings_version", Dashboard.SETTINGS_VERSION)
    pcall(st.flush, st)
    pcall(function()
        Log.info(string.format("configurações convertidas da versão %d para a %d", from, Dashboard.SETTINGS_VERSION))
    end)
    return from
end

--[[ 6.3: opções repetidas saíram; o que cada uma fazia passa para o lugar
     único (as listas "O que aparece…" e o modelo por horário):
     - Tela calma → metas, estatísticas e tarefas fora da tela de descanso
       (e a bateria em dias desligada);
     - "À noite, só livro e leitura" → modelo Leitura na Noite e na Madrugada
       (o "primeiro compromisso de amanhã" continua, à noite);
     - o modelo Leitura mostrava os personagens sem a opção: quem usa o
       modelo fica com "Personagens" ligado;
     - clima numa linha, capa em tela cheia e as linhas clima, agenda e
       grifo do Almanaque: agora seguem a lista (e a Capa é sempre grande). ]]
function Dashboard.migrateOptions63(st)
    local function hide(key)
        local h = st:readSetting("hide_on_lock")
        h = type(h) == "table" and h or {}
        h[key] = true
        st:saveSetting("hide_on_lock", h)
    end
    if st:readSetting("lock_calm") == true then
        for _, k in ipairs({ "stats", "week_goal", "year_goal", "tasks" }) do hide(k) end
        st:saveSetting("show_battery_days", false)
    end
    if st:readSetting("lock_by_time") == true then
        st:saveSetting("lock_template_by_time", true)
        for _, band in ipairs({ "lock_tpl_evening", "lock_tpl_late" }) do
            if st:readSetting(band) == nil then st:saveSetting(band, "reading") end
        end
        -- o padrão antigo mostrava "Amanhã: …" à noite
        if st:readSetting("show_tomorrow") == nil then st:saveSetting("show_tomorrow", true) end
    end
    local uses_reading = st:readSetting("lock_template") == "reading"
    if st:readSetting("lock_template_by_time") then
        for _, band in ipairs({ "late", "morning", "afternoon", "evening" }) do
            if st:readSetting("lock_tpl_" .. band) == "reading" then uses_reading = true end
        end
    end
    if uses_reading then st:saveSetting("lock_xray", true) end
    for _, k in ipairs({ "lock_calm", "lock_by_time", "lock_night_from", "lock_night_to", "lock_weather_line",
        "cover_full", "almanac_weather", "almanac_agenda", "almanac_quote" }) do
        st:delSetting(k)
    end
end

--[[ 6.6: - a linha da lua do Almanaque virou a da estação (quem tinha
       desligado a lua fica com a estação desligada);
     - desbloquear fecha a tela de descanso na hora (padrão novo): os 8 s
       antigos para tocar num item deixavam o desbloqueio lento. Quem escolheu
       outro tempo (5 ou 15 s) continua com ele. ]]
function Dashboard.migrateOptions66(st)
    if st:readSetting("almanac_moon") == false then st:saveSetting("almanac_season", false) end
    st:delSetting("almanac_moon")
    if tonumber(st:readSetting("lock_tap_secs")) == 8 then st:delSetting("lock_tap_secs") end
    st:delSetting("lock_tpl_undo") -- a combinação sugerida saiu do menu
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
    if Dashboard._pending_mode then
        local m = Dashboard._pending_mode
        Dashboard._pending_mode = nil
        pcall(self.applyMode, self, m)
    end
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
    pcall(Dashboard.flushSoft, true) -- 7.1: carimbos pendentes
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
    Dashboard.patchScreensaver(); pcall(self.hideJornal, self)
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
function Dashboard:onPowerOff() require("repouso_bg").cancelAll("desligando"); pcall(Dashboard.flushSoft, true) end
Dashboard.onReboot = Dashboard.onPowerOff
function Dashboard:onSuspend()
    Dashboard._suspended = true -- downloads automáticos em andamento param na próxima etapa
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
function Dashboard:onShowRepousoReading() require("repouso_panels").showReadingWeek(self); return true end
function Dashboard:onShowRepousoBook() self:showCurrentBook(); return true end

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
    -- (a instância do leitor pode ter fechado até lá: aí não faz nada)
    -- 20 s: tempo de o Wi-Fi reconectar de verdade depois de acordar
    UIManager:scheduleIn(20, function() Dashboard.whenIdle(function()
        if not self._closed then
            pcall(self.afterWake, self) -- bateria, limpeza do dia (repouso_news)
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
            if Dashboard.agendaDays(self, 2) ~= tonumber(self:getSetting("days_ahead"))
                and (self:getSetting("show_tomorrow") or self:usesReadingTemplate()) then
                CalendarStore.upcoming(self:icsDir(), urls, 2, os.time(), labels)
            end
        end
        self:suggestions(false)
        pcall(self.yearGoal, self, os.time(), true)
        if self:lockWantsQuote() then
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
-- capas e sugestões: repouso_data.lua; X-Ray: repouso_xray.lua; dados da tela: repouso_context.lua
local scaled_cache = {}
mixin("repouso_data", { BookAdvisor = BookAdvisor, Device = Device, Extras = Extras, Safe = Safe, TbrList = TbrList,
    cover_cache = cover_cache, scaled_cache = scaled_cache, logger = logger })
mixin("repouso_xray", { T = T, UIManager = UIManager })
mixin("repouso_context", { CalendarStore = CalendarStore, DashboardView = DashboardView, Device = Device, Extras = Extras,
    Mindwtr = Mindwtr, RSS = RSS, T = T, Weather = Weather, loadSettings = loadSettings, logger = logger })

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
    pcall(self.syncAutoMode, self) -- 7.0: Automático: o modo desta parte do dia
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
                            "repouso_events", "repouso_reading", "repouso_checks", "repouso_actions", "repouso_modes" }) do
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
