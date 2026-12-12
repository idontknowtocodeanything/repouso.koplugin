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

local Blitbuffer = require("ffi/blitbuffer")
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
    focus_mode = false,         -- modo foco de leitura (esconde agenda e tarefas no horário)
    focus_from = 20,
    focus_to = 23,
    mindwtr_last = 0,           -- último download bem-sucedido
    -- 3.5
    countdowns = nil,           -- texto: "DD/MM/AAAA Nome" por linha (também repouso/contagem.txt)
    countdown_days = 90,        -- mostra a contagem quando faltam até N dias (0 = sempre)
    morning_summary = true,     -- resumo do dia na primeira tela da manhã
    show_week_goal = true,      -- tela de descanso: leitura da semana contra a meta
    travel_mode = false,        -- sem clima e sem downloads automáticos
    calendar_marker = "name",   -- "name" (nome do calendário) | "symbol" (●, ◆, ▲…)
    show_lock_time = false,     -- tempo do último bloqueio no canto do painel
    lock_slow_ms = 2000,        -- acima disso, o aviso aparece mesmo desligado
    -- 3.7
    show_week_strip = true,     -- painel: os 7 dias com um ponto onde há evento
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
}

local lfs = require("libs/libkoreader-lfs")

local function copyFile(from, to)
    local fi = io.open(from, "rb")
    if not fi then return false end
    local data = fi:read("*a")
    fi:close()
    local fo = io.open(to, "wb")
    if not fo then return false end
    fo:write(data)
    fo:close()
    return true
end

--[[ Migração da versão que se chamava "dashboard.koplugin":
     settings/dashboard.lua -> settings/repouso.lua
     koreader/dashboard/ (calendarios.txt, *.ics, .cache) -> koreader/repouso/
     Só migra se o arquivo antigo tiver chaves deste plugin (outro plugin
     "dashboard" pode usar o mesmo nome de arquivo). ]]
local OUR_KEYS = { "ics_urls", "next_source", "show_current", "book_count", "weather_lat", "keep_awake" }
local function migrateFromDashboard()
    local sdir = DataStorage:getSettingsDir()
    local new_settings = sdir .. "/repouso.lua"
    local old_settings = sdir .. "/dashboard.lua"
    if lfs.attributes(new_settings, "mode") ~= "file" and lfs.attributes(old_settings, "mode") == "file" then
        local ok, old = pcall(LuaSettings.open, LuaSettings, old_settings)
        if ok and old and type(old.data) == "table" then
            local ours = false
            for _, k in ipairs(OUR_KEYS) do
                if old.data[k] ~= nil then ours = true break end
            end
            if ours then
                copyFile(old_settings, new_settings)
                logger.info("Repouso: configurações migradas de dashboard.lua")
            end
        end
    end
    local ddir = DataStorage:getDataDir()
    local old_dir, new_dir = ddir .. "/dashboard", ddir .. "/repouso"
    if lfs.attributes(old_dir, "mode") == "directory" and lfs.attributes(new_dir, "mode") ~= "directory" then
        lfs.mkdir(new_dir)
        lfs.mkdir(new_dir .. "/.cache")
        for _, sub in ipairs{ "", "/.cache" } do
            local ok, iter, obj = pcall(lfs.dir, old_dir .. sub)
            if ok then
                for entry in iter, obj do
                    local e = entry:lower()
                    if e == "calendarios.txt" or e:match("%.ics$") or e == "weather.json" then
                        copyFile(old_dir .. sub .. "/" .. entry, new_dir .. sub .. "/" .. entry)
                    end
                end
            end
        end
        logger.info("Repouso: calendários migrados de koreader/dashboard/")
    end
end

local settings -- LuaSettings compartilhado entre instâncias (FM e Leitor)
local function loadSettings()
    if not settings then
        pcall(migrateFromDashboard)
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
local REMOVED_KEYS = { "open_on_close", "open_on_resume", "open_on_start", "screensaver_not_reading" }

function Dashboard.cleanRemovedSettings()
    local st = loadSettings()
    local n = 0
    for _, k in ipairs(REMOVED_KEYS) do
        if st:readSetting(k) ~= nil then st:delSetting(k); n = n + 1 end
    end
    if n > 0 then st:flush() end
    return n
end

function Dashboard:init()
    pcall(function() logger.info("Repouso: versão", Updater.installed() or "?") end)
    loadSettings()
    pcall(Dashboard.cleanRemovedSettings)
    pcall(CalendarStore.ensureDir, self:icsDir())
    if not Log.dir then
        Log.setDir(self:icsDir())
        pcall(function()
            local model = Device.model or (Device.getDeviceModel and Device:getDeviceModel()) or "?"
            Log.info("início: Repouso " .. tostring(Updater.installed() or "?") .. " · " .. tostring(model)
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
    end
    Dashboard.patchScreensaver()
    -- outros plugins (ex.: SimpleUI, carregado depois por ordem alfabética)
    -- podem interceptar a tela de descanso por cima da nossa: reaplica
    -- depois que todos os plugins terminaram de carregar
    UIManager:nextTick(function()
        pcall(Dashboard.patchScreensaver)
        -- ações rápidas do SimpleUI (Repouso, Agenda, Clima)
        local SUI = require("repouso_simpleui")
        local function reg() return SUI.register(function() return Dashboard.current end) end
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
    if Dashboard.current == self then Dashboard.current = nil end
end

-- Momentos em que garantimos ficar por cima de outras interceptações
function Dashboard:onReaderReady()
    Dashboard.markBusy(8) -- o leitor ainda está paginando
    Dashboard.current = self
    Dashboard.patchScreensaver()
end
function Dashboard:onFlushSettings() Dashboard.patchScreensaver() end
function Dashboard:onSuspend() Dashboard.patchScreensaver() end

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
function Dashboard:onShowRepousoTasks() require("repouso_panels").showTasks(self); return true end

function Dashboard:onRefreshRepouso()
    self:refreshAll(false)
    return true
end

-- Livro terminado/fechado: as sugestões mudam
function Dashboard:onCloseDocument()
    BookAdvisor.invalidate(); Dashboard.scheduleWarmAny(3)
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
    -- o primeiro toque depois de acordar (ex.: abrir um livro) vem antes
    Dashboard.markBusy(10)
    -- (a instância do leitor pode ter fechado até lá: aí não faz nada)
    UIManager:scheduleIn(3, function() Dashboard.whenIdle(function()
        if not self._closed then self:autoRefresh() end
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
        end
        self:suggestions(false)
        if self:getSetting("show_quote") then
            Extras.Highlight.today(BookAdvisor.history(30), BookAdvisor.getMeta, BookAdvisor.dailyPick)
        end
    end)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
end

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
        return RenderImage:scaleBlitBuffer(c, nw, nh)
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
    { key = "countdown", text = "Contagem regressiva" },
    { key = "tasks", master = "mindwtr_today_line", needs = { "show_today_line" }, text = "Tarefas do dia (Mindwtr)" },
    { key = "books", master = "show_books", text = "Livros (Lendo agora e próximas)" },
    { key = "stats", master = "show_stats", text = "Estatísticas de leitura" },
    { key = "week_goal", master = "show_week_goal", needs = { "show_stats" }, goal = true, text = "Meta da semana", panel_off = true },
    { key = "quote", master = "show_quote", text = "Trecho grifado do dia" },
}
local SECTION_BY_KEY = {}
for _, s in ipairs(Dashboard.SECTIONS) do SECTION_BY_KEY[s.key] = s end
-- à noite (opção "tela de descanso pela hora"): só o livro e a leitura
local NIGHT_HIDDEN = { weather = true, agenda = true, week = true, countdown = true, tasks = true }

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
        local opts = {}
        if current and current.page and current.pages then
            opts.md5 = bookMd5(self.ui, current.file)
            opts.page, opts.pages = current.page, current.pages
        end
        local key = tostring(opts.md5) .. ":" .. tostring(opts.page)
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
        countdown_text = self:shows(mode, "countdown", now) and (function()
            local ok, t = pcall(self.countdownText, self, now); return ok and t or nil end)() or nil,
        week_goal = self:shows(mode, "week_goal", now) and (function()
            local ok, wg = pcall(self.weekGoal, self, now); return ok and wg or nil end)() or nil,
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
        quote = quote,
        dark = self:isDarkRender(),
        show_covers = self:getSetting("show_covers") and not Dashboard.low_memory,
        continue_reading = mode == "standby" and not self:isReading() or nil,
        fresh_text = mode == "standby" and (function()
            local ok, t = pcall(self.freshText, self, now); return ok and t or nil end)() or nil,
        getCover = getCover,
        show_battery = self:getSetting("show_battery"),
        show_icons = self:getSetting("show_icons"),
        today_line = today_line,
        tasks_line = tasks_line,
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
        locked_clock = self:getSetting("locked_clock"),
        clock_bold = self:getSetting("clock_bold"),
    }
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
-- 3.5: contagem regressiva, meta da semana, símbolos, tempo do bloqueio
---------------------------------------------------------------------------
--- Contagens do menu e do arquivo repouso/contagem.txt (lido só quando muda).
local countdown_memo = {}
function Dashboard:countdownList()
    local Countdown = Extras.Countdown
    local list = Countdown.parse(self:getSetting("countdowns") or "")
    local path = self:icsDir() .. "/contagem.txt"
    local a = lfs.attributes(path)
    if a then
        local sig = path .. ":" .. tostring(a.modification) .. ":" .. tostring(a.size)
        if countdown_memo.sig ~= sig then
            local f = io.open(path, "r")
            local text = f and f:read("*a") or ""
            if f then f:close() end
            countdown_memo = { sig = sig, list = Countdown.parse(text:sub(1, 20000)) }
        end
        for _, it in ipairs(countdown_memo.list) do list[#list + 1] = it end
    end
    return list
end

function Dashboard:countdownText(now)
    local within = tonumber(self:getSetting("countdown_days")) or 90
    return Extras.Countdown.nearestText(self:countdownList(), now, within > 0 and within or nil)
end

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

function Dashboard:buildView(mode, opts)
    local ctx = self:buildContext(mode)
    ctx.section_cache = opts and opts.section_cache or nil
    return DashboardView.build(ctx)
end

local function isConnected()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return false end
    local ok2, connected = pcall(NetworkMgr.isConnected, NetworkMgr)
    return ok2 and connected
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

-- O que está desatualizado? (calendários, clima)
--- "atualizado há 7 h" quando o dado mais velho (calendários por URL, clima,
--- tarefas) passou do limite: o dobro do intervalo automático, no mínimo 6 h.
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
    if oldest <= 0 then return "atualizar agora" end
    if os.date("%Y-%m-%d", oldest) == os.date("%Y-%m-%d", now) then
        return "atualizado " .. os.date("%H:%M", oldest)
    end
    return "atualizado " .. os.date("%d/%m", oldest)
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
    UIManager:scheduleIn(5, function() Safe.background("verificar atualização", self.maybeCheckUpdate, self) end)
    local cal, wea = self:staleParts()
    if (cal or wea) and isConnected() then
        self:download(true, cal, wea, done_cb)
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

function Dashboard:download(silent, do_cal, do_weather, done_cb)
    local urls = self:calendarUrls()
    local msg
    if not silent then
        msg = InfoMessage:new{ text = "Atualizando…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
    end
    local lines, has_error = {}, false
    if do_cal and #urls > 0 then
        local okc, errors = CalendarStore.downloadAll(self:icsDir(), urls, self._cal_labels)
        if okc > 0 then self:setSetting("last_fetch", os.time()) end
        self:trimCacheDaily(urls)
        table.insert(lines, string.format("Calendários: %d de %d atualizado(s).", okc, #urls))
        for _, e in ipairs(errors) do
            table.insert(lines, Dashboard.explainError(e, "calendar"))
            has_error = true
        end
    end
    if do_cal and self:mindwtrConfigured() then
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
    if do_weather and self:weatherConfigured() then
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
    if msg then UIManager:close(msg) end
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
    local need_net = #self:calendarUrls() > 0 or self:weatherConfigured() or self:mindwtrConfigured()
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
function Dashboard:showStandby()
    if self.standby_screen then return end
    local DashboardScreen = require("repouso_screen")
    self.standby_screen = DashboardScreen:new{ plugin = self }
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
    return self:withTaskEvents(self:withHolidays(self:dropSyncedEvents(events), from, to), from, to)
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

function Dashboard:downloadInteractive(do_cal, do_weather, done)
    local run = function() self:download(false, do_cal, do_weather, done) end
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
        elseif action.reading then require("repouso_panels").showReadingWeek(self)
        elseif action.update then self:checkUpdate(true)
        elseif action.countdown then self:showCountdowns()
        elseif action.month then require("repouso_panels").showMonth(self, 0)
        elseif action.refresh then
            local scr = self.standby_screen
            self:refreshAll(false, function()
                if scr and self.standby_screen == scr and scr.render then
                    scr:render()
                    UIManager:setDirty(scr, "full")
                end
            end)
        elseif action.diagnostic then UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
        elseif action.event then require("repouso_panels").showEvent(self, action.event)
        elseif action.task then
            local _, fetched = Mindwtr.load(self:icsDir())
            require("repouso_panels").showTaskDetails(self, action.task, fetched)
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



---------------------------------------------------------------------------
-- Marcas da suspensão: cada etapa da tela de descanso grava onde está.
-- Se o aparelho reiniciar no meio, a próxima suspensão vê a etapa
-- incompleta e usa o modo seguro (sem ícones e sem capas).
---------------------------------------------------------------------------
function Dashboard:stepFile()
    return CalendarStore.cacheDir(self:icsDir()) .. "/suspensao.txt"
end

function Dashboard:markStep(step)
    pcall(function()
        -- as pastas só precisam ser criadas uma vez por sessão
        if not Dashboard._step_dir_ok then
            CalendarStore.ensureDir(self:icsDir())
            lfs.mkdir(CalendarStore.cacheDir(self:icsDir()))
            Dashboard._step_dir_ok = true
        end
        local f = io.open(self:stepFile(), "w")
        if f then f:write(step); f:close() end
    end)
end

--- Etapa em que a última suspensão parou, se não terminou ("ok").
function Dashboard:unfinishedStep()
    local f = io.open(self:stepFile(), "r")
    if not f then return nil end
    local step = f:read("*l")
    f:close()
    if step and step ~= "" and step ~= "ok" then return step end
    return nil
end

-- Relógio em milissegundos para medir o bloqueio (tempo real, não de CPU).
local function nowMs()
    local ok, socket = pcall(require, "socket")
    if ok and type(socket) == "table" and socket.gettime then return socket.gettime() * 1000 end
    return os.clock() * 1000
end
Dashboard.nowMs = nowMs

--[[--
Pinta a tela uma única vez numa imagem fora da tela. Um erro aparece aqui,
antes de mostrar qualquer coisa; e a imagem pronta é o que vai para a tela,
em vez de pintar tudo de novo (antes a tela era desenhada duas vezes).
]]
function Dashboard.prepaint(view, bg)
    local Screen = Device.screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    local bb = Blitbuffer.new(w, h, Screen.bb and Screen.bb:getType() or nil)
    local ok, err = pcall(function()
        bb:fill(bg or Blitbuffer.COLOR_WHITE)
        view:paintTo(bb, 0, 0)
    end)
    if not ok then bb:free(); error(err, 0) end
    local Widget = require("ui/widget/widget")
    local Geom = require("ui/geometry")
    local pw = Widget:new{ dimen = Geom:new{ x = 0, y = 0, w = w, h = h }, bb = bb,
        repouso_hits = view.repouso_hits }
    function pw:getSize() return self.dimen end
    function pw:paintTo(target, x, y)
        if not self.bb then return end
        self.dimen.x, self.dimen.y = x, y
        target:blitFrom(self.bb, x, y, 0, 0, self.dimen.w, self.dimen.h)
    end
    function pw:free()
        if self.bb then self.bb:free(); self.bb = nil end
    end
    pw.onCloseWidget = pw.free
    return pw
end

function Dashboard:showAsScreensaver(ss)
    local ScreenSaverWidget = require("ui/widget/screensaverwidget")
    local t0 = nowMs()
    local timing = {}
    Dashboard.diag.timing, Dashboard.diag.timing_ms = nil, nil
    local function lap(name)
        local t = nowMs()
        table.insert(timing, { name, t - (timing.last or t0) })
        timing.last = t
    end
    local unfinished = self:unfinishedStep()
    if unfinished then
        -- fica ligado até ser desligado no menu
        self:setSetting("safe_screensaver", unfinished)
        logger.warn("Repouso: a última suspensão parou em", unfinished, "- usando modo seguro")
        Log.warn("a última suspensão parou em \"" .. tostring(unfinished) .. "\": modo seguro ligado")
    end
    unfinished = self:getSetting("safe_screensaver")
    Dashboard.diag.safe_mode = unfinished or nil
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local function simpleView()
        local ctx = self:buildContext("screensaver")
        ctx.current_book, ctx.show_covers, ctx.show_icons = nil, false, false
        return DashboardView.build(ctx)
    end
    -- último recurso antes da imagem do KOReader: data, hora do bloqueio e bateria
    local function minimalPaint(err)
        Dashboard.diag.last_error = tostring(err)
        Dashboard.diag.minimal = true
        Log.warn("bloqueio: versão simples também falhou, usando a de emergência: " .. tostring(err))
        self:markStep("montando (emergência)")
        local cap
        pcall(function() local pd = Device:getPowerDevice(); cap = pd and pd:getCapacity() end)
        bg = Blitbuffer.COLOR_WHITE
        local v = DashboardView.buildMinimal(os.time(), cap)
        lap("emergência")
        return v, Dashboard.prepaint(v, bg)
    end
    local function simpleOrMinimal()
        local ok, v, p = pcall(function()
            local sv = simpleView()
            return sv, Dashboard.prepaint(sv, bg)
        end)
        if ok then return v, p end
        return minimalPaint(v)
    end
    Dashboard.diag.minimal = nil
    self:markStep("montando")
    local view, painted
    if unfinished then
        view, painted = simpleOrMinimal()
        lap("montagem e desenho")
    else
        local ok, err = pcall(function()
            local ctx = self:buildContext("screensaver")
            lap("dados")
            view = DashboardView.build(ctx)
            lap("montagem")
            painted = Dashboard.prepaint(view, bg)
            lap("desenho")
        end)
        if not ok then
            -- segunda tentativa, mínima: sem livro atual, capas e ícones
            Dashboard.diag.last_error = tostring(err)
            logger.warn("Repouso: erro ao montar a tela de descanso, tentando versão simples:", err)
            Log.warn("bloqueio: erro ao montar, usando a versão simples: " .. tostring(err))
            self:markStep("montando (simples)")
            view, painted = simpleOrMinimal()
            lap("versão simples")
        end
    end
    Device.screen_saver_mode = true
    self:markStep("exibindo")
    ss.screensaver_widget = ScreenSaverWidget:new{
        widget = painted,
        background = bg,
        covers_fullscreen = true,
    }
    ss.screensaver_widget.modal = true
    ss.screensaver_widget.dithered = true
    -- tocar num livro / na agenda / no clima ao desbloquear já abre o item
    if self:getSetting("tap_actions") then
        local widget, plugin = ss.screensaver_widget, self
        local orig_tap = widget.onTap
        widget.onTap = function(w, arg, ges)
            -- descobrir a área tocada é protegido; desbloquear acontece sempre
            local okh, action = pcall(Dashboard.hitAt, view.repouso_hits, ges and ges.pos)
            if not okh then action = nil end
            Dashboard.diag.last_tap = action and "tela de descanso: área tocada" or "tela de descanso: fora das áreas"
            local r = orig_tap and orig_tap(w, arg, ges)
            if action then
                -- logo depois que a proteção fechar (sem espera fixa)
                if action.open then Dashboard.markBusy(20) end
                UIManager:nextTick(function() Safe.call("toque na tela de descanso", plugin.runAction, plugin, action) end)
            end
            return r ~= false
        end
    end
    UIManager:show(ss.screensaver_widget, "full")
    -- garante que a tela seja pintada antes de o aparelho dormir
    pcall(UIManager.forceRePaint, UIManager)
    lap("tela")
    self:markStep("ok")
    Dashboard.diag.timing_ms = nowMs() - t0
    Dashboard.diag.timing_at = os.time()
    Dashboard.diag.timing = Dashboard.timingText(timing, Dashboard.diag.timing_ms)
end

--- Monta a tela de descanso fora da tela e mede, sem bloquear o aparelho.
function Dashboard:lockTest()
    local t0 = nowMs()
    local timing, last = {}, t0
    local function lap(name) local t = nowMs(); timing[#timing + 1] = { name, t - last }; last = t end
    local ctx = self:buildContext("screensaver")
    lap("dados")
    local view = DashboardView.build(ctx)
    lap("montagem")
    local painted = Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
    lap("desenho")
    pcall(painted.free, painted)
    if view.free then pcall(view.free, view) end
    return Dashboard.timingText(timing, nowMs() - t0)
end

function Dashboard:lockTestInteractive()
    local ok, res = pcall(self.lockTest, self)
    local text
    if ok then
        text = "Tela de descanso montada em " .. res
            .. ".\n\nAo bloquear de verdade soma-se a atualização da tela (cerca de meio segundo no e-ink)."
        Log.info("teste do bloqueio: " .. res)
    else
        text = "Erro ao montar a tela de descanso:\n" .. tostring(res)
    end
    UIManager:show(InfoMessage:new{ text = text })
end

--- "bloqueio: 420 ms (dados 120 · montagem 90 · desenho 60 · tela 150)"
function Dashboard.timingText(timing, total)
    local parts = {}
    for _, p in ipairs(timing) do
        table.insert(parts, string.format("%s %d", p[1], math.floor(p[2] + 0.5)))
    end
    return string.format("%d ms (%s)", math.floor(total + 0.5), table.concat(parts, " · "))
end

-- Diagnóstico da última suspensão (exibido no menu)
Dashboard.diag = { last_call = nil, last_result = nil, last_error = nil, where = nil }

--[[--
Envolve Screensaver.show e garante que o nosso invólucro seja o mais externo.
Se outro plugin envolver depois de nós, envolvemos de novo por cima: o nosso
trata a suspensão e só repassa para os demais quando estiver desligado.
]]
function Dashboard.patchScreensaver()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    if not ok or type(Screensaver) ~= "table" or type(Screensaver.show) ~= "function" then return end
    if Screensaver.show == Dashboard._wrapper then return end
    local inner = Screensaver.show
    local wrapper
    wrapper = function(ss, ...)
        -- um invólucro nosso mais externo já decidiu repassar: este só repassa
        if ss._repouso_passthrough then
            return inner(ss, ...)
        end
        local diag = Dashboard.diag
        diag.last_call = os.time()
        local plugin = Dashboard.findInstance()
        diag.where = plugin and plugin.ui and plugin.ui.document and "livro aberto" or "biblioteca"
        -- "desbloquear com gesto" depende do widget de bloqueio do KOReader:
        -- nesse caso preservamos o comportamento original.
        local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
        if not plugin then
            diag.last_result = "plugin não encontrado: proteção padrão"
        elseif not plugin:getSetting("screensaver_enabled") then
            diag.last_result = "desligada no menu: proteção padrão"
        elseif delay == "gesture" then
            diag.last_result = "modo \"desbloquear com gesto\": proteção padrão"
        else
            local ok2, err = pcall(plugin.showAsScreensaver, plugin, ss)
            if ok2 then
                diag.last_result = diag.minimal and "tela de emergência exibida (a normal falhou)" or "tela de repouso exibida"
                Log.info("bloqueio (" .. diag.where .. "): tela de repouso"
                    .. (diag.safe_mode and " em modo seguro" or "")
                    .. (diag.timing and (" em " .. diag.timing) or ""))
                return
            end
            diag.last_error = tostring(err)
            diag.last_result = "erro: proteção padrão"
            Log.err("bloqueio: falhou, usando a proteção padrão: " .. tostring(err))
            logger.warn("Repouso: falha na tela de descanso, usando a padrão:", err)
            ss.screensaver_widget = nil
        end
        ss._repouso_passthrough = true
        local ok3, r1, r2 = pcall(inner, ss, ...)
        ss._repouso_passthrough = nil
        if not ok3 then error(r1, 0) end
        return r1, r2
    end
    Dashboard._wrapper = wrapper
    Screensaver.show = wrapper
end

--- Janela com as últimas linhas do registro do plugin.
-- Configurações que entram no relatório (nada de endereços, senhas ou local)
local REPORT_KEYS = { "screensaver_enabled", "theme", "night_from", "night_to", "keep_awake",
    "full_refresh_every", "clock_size", "show_battery", "show_agenda", "days_ahead", "max_events",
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
function Dashboard.relieveMemory(meminfo, limit_mb, now)
    local avail = Dashboard.memAvailableKB(meminfo)
    limit_mb = limit_mb or 25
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
    local okv, kover = pcall(function() return require("version"):getCurrentRevision() end)
    table.insert(lines, "KOReader: " .. tostring(okv and kover or "?") .. " · Repouso " .. self:installedVersion())
    local okm, mem = pcall(Dashboard.memoryText)
    if okm and mem then table.insert(lines, "Memória: " .. mem) end
    local okz, bytes, files = pcall(CalendarStore.cacheSize, self:icsDir())
    if okz then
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
        end,
    }
end

local function withText(item, text, extra)
    item.text = text
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

function Dashboard:addUrlDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "URL do calendário (.ics)",
        input = "",
        input_hint = "https://calendar.google.com/…/basic.ics",
        description = "Google Agenda: Configurações › Agenda › Endereço secreto no formato iCal.",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Adicionar", is_enter_default = true, callback = function()
                local url = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                if not url:match("^https?://") and not url:match("^webcal://") then
                    UIManager:show(InfoMessage:new{ text = "A URL deve começar com https://, http:// ou webcal://" })
                    return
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

---------------------------------------------------------------------------
-- 3.5: contagem regressiva (menu e janela)
---------------------------------------------------------------------------
function Dashboard:countdownLines(now)
    now = now or os.time()
    local out = {}
    for _, u in ipairs(Extras.Countdown.upcoming(self:countdownList(), now)) do
        local t = Extras.Countdown.dateOf(u.item, now)
        out[#out + 1] = string.format("%s  (%s)", Extras.Countdown.text(u.item, now), os.date("%d-%m-%Y", t))
    end
    return out
end

function Dashboard:showCountdowns()
    local lines = self:countdownLines()
    local text = #lines > 0 and table.concat(lines, "\n")
        or "Nenhuma contagem. Crie em Repouso › Agenda e tarefas › Contagem regressiva."
    UIManager:show(InfoMessage:new{ text = text })
end

--- Contagens criadas pelo menu (sem as do arquivo contagem.txt).
function Dashboard:countdownItems()
    return Extras.Countdown.parse(self:getSetting("countdowns") or "")
end

function Dashboard:saveCountdownItems(items)
    local lines = {}
    for _, it in ipairs(items) do lines[#lines + 1] = Extras.Countdown.format(it) end
    self:setSetting("countdowns", #lines > 0 and table.concat(lines, "\n") or nil)
end

--- Acrescenta uma contagem (`year` nil = todo ano). true ou nil, motivo.
function Dashboard:addCountdown(day, month, year, name)
    name = tostring(name or ""):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil, "falta o nome" end
    local probe = Extras.Countdown.parse(Extras.Countdown.format({ day = day, month = month, year = year, name = name }))
    if #probe ~= 1 then return nil, "data inválida" end
    if not Extras.Countdown.daysTo(probe[1], os.time()) then return nil, "essa data já passou" end
    local items = self:countdownItems()
    for _, it in ipairs(items) do
        if it.day == day and it.month == month and it.year == year and it.name == name then return true end
    end
    if #items >= 30 then return nil, "limite de 30 contagens" end
    items[#items + 1] = probe[1]
    self:saveCountdownItems(items)
    Log.info("contagem criada")
    return true
end

function Dashboard:removeCountdown(index)
    local items = self:countdownItems()
    if not items[index] then return false end
    table.remove(items, index)
    self:saveCountdownItems(items)
    return true
end

-- Remonta o submenu aberto (itens criados/apagados aparecem na hora).
function Dashboard:refreshCountdownMenu(tm)
    if not tm then return end
    local ok = pcall(function()
        local list = tm.item_table
        local fresh = self:countdownMenu()
        for i = #list, 1, -1 do list[i] = nil end
        for i, it in ipairs(fresh) do list[i] = it end
        tm:updateItems()
    end)
    if not ok then pcall(tm.closeMenu, tm) end
end

--- Pede o nome e se repete todo ano, depois salva.
function Dashboard:askCountdownName(day, month, year, tm, default_name)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local function save(yearly)
        local name = dialog:getInputText()
        UIManager:close(dialog)
        local ok, err = self:addCountdown(day, month, (not yearly) and year or nil, name)
        if not ok then
            UIManager:show(InfoMessage:new{ text = "Não foi possível criar a contagem: " .. tostring(err) .. "." })
            return
        end
        self:refreshCountdownMenu(tm)
    end
    dialog = InputDialog:new{
        title = string.format("Contagem até %02d/%02d/%04d", day, month, year),
        input = default_name or "",
        input_hint = "Viagem, prova, aniversário…",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Todo ano", callback = function() save(true) end },
            { text = "Salvar", is_enter_default = true, callback = function() save(false) end },
        }}, "Janela nome da contagem"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Nova contagem: escolhe a data nas rodinhas e depois o nome.
function Dashboard:newCountdown(tm)
    local t = os.date("*t", os.time() + 30 * 86400)
    local ok = pcall(function()
        local DateTimeWidget = require("ui/widget/datetimewidget")
        UIManager:show(DateTimeWidget:new{
            is_date = true, -- versões antigas do KOReader
            year = t.year, month = t.month, day = t.day,
            title_text = "Data da contagem",
            ok_text = "Próximo",
            callback = function(time)
                local y, m, d = tonumber(time and time.year), tonumber(time and time.month), tonumber(time and time.day)
                if not (y and m and d) then
                    UIManager:show(InfoMessage:new{ text = "Não foi possível ler a data." })
                    return
                end
                self:askCountdownName(d, m, y, tm)
            end,
        })
    end)
    if not ok then
        -- sem o seletor de data: digita "DD/MM/AAAA Nome"
        local InputDialog = require("ui/widget/inputdialog")
        local dialog
        dialog = InputDialog:new{
            title = "Nova contagem",
            input_hint = "20/01/2027 Viagem",
            buttons = Safe.buttons({{
                { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
                { text = "Salvar", is_enter_default = true, callback = function()
                    local it = Extras.Countdown.parse(dialog:getInputText())[1]
                    UIManager:close(dialog)
                    local done, err = false, "formato"
                    if it then done, err = self:addCountdown(it.day, it.month, it.year, it.name) end
                    if not done then
                        UIManager:show(InfoMessage:new{ text = "Use DD/MM/AAAA Nome (" .. tostring(err or "formato") .. ")." })
                    else
                        self:refreshCountdownMenu(tm)
                    end
                end },
            }}, "Janela nova contagem"),
        }
        UIManager:show(dialog)
        dialog:onShowKeyboard()
    end
end

--- Contagem a partir de um evento da agenda ("Contar os dias").
function Dashboard:countdownFromEvent(e)
    if not e or not e.start then return nil, "evento sem data" end
    local t = os.date("*t", e.start)
    local ok, err = self:addCountdown(t.day, t.month, t.year, e.summary or "Evento")
    if ok then
        UIManager:show(InfoMessage:new{ text = "Contagem criada: " .. tostring(Extras.Countdown.text(
            { day = t.day, month = t.month, year = t.year, name = e.summary or "Evento" }, os.time())), timeout = 3 })
    else
        UIManager:show(InfoMessage:new{ text = "Não foi possível criar a contagem: " .. tostring(err) .. "." })
    end
    return ok, err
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

function Dashboard:countdownMenu()
    local function within(n, txt) return self:radio("countdown_days", n, txt) end
    local now = os.time()
    local menu = {
        {
            text = "Nova contagem…",
            keep_menu_open = true,
            help_text = "Escolha a data e dê um nome. Também dá para criar a partir de um evento: abra o evento na agenda e toque em \"Contar os dias\".",
            callback = function(tm) self:newCountdown(tm) end,
            separator = true,
        },
    }
    for i, it in ipairs(self:countdownItems()) do
        local txt = Extras.Countdown.text(it, now) or (it.name .. " · já passou")
        menu[#menu + 1] = {
            text = txt .. (it.year and "" or " · todo ano"),
            keep_menu_open = true,
            callback = function(tm)
                local ConfirmBox = require("ui/widget/confirmbox")
                UIManager:show(ConfirmBox:new{
                    text = "Apagar a contagem \"" .. it.name .. "\"?",
                    ok_text = "Apagar",
                    ok_callback = function()
                        self:removeCountdown(i)
                        self:refreshCountdownMenu(tm)
                    end,
                })
            end,
        }
    end
    local from_file = #self:countdownList() - #self:countdownItems()
    if from_file > 0 then
        menu[#menu + 1] = {
            text = string.format("%d do arquivo contagem.txt", from_file),
            enabled_func = function() return false end,
            callback = function() end,
        }
    end
    menu[#menu].separator = true
    table.insert(menu, within(30, "Mostrar quando faltar até 30 dias"))
    table.insert(menu, within(90, "Mostrar quando faltar até 90 dias"))
    table.insert(menu, within(365, "Mostrar quando faltar até 1 ano"))
    table.insert(menu, within(0, "Mostrar sempre a próxima"))
    return menu
end

---------------------------------------------------------------------------
-- 3.5: resumo da manhã (primeira tela do dia, entre 5 h e 11 h)
---------------------------------------------------------------------------
function Dashboard:morningData(now)
    now = now or os.time()
    local data = { now = now, events = {}, tasks = {} }
    if self:shows("standby", "agenda") then
        local urls, labels = self:calendarUrls()
        local ok, evs = pcall(CalendarStore.upcoming, self:icsDir(), urls, 1, now, labels)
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
    local okc, cd = pcall(self.countdownText, self, now)
    data.countdown = okc and cd or nil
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
    "pirate_key", "mindwtr_cloud", "mindwtr_folder", "mindwtr_url", "mindwtr_user", "countdowns",
    "holiday_state", "never_suggest", "calendar_rules", "hide_words", "hide_on_panel", "hide_on_lock" }
local EXPORT_SKIP = { last_fetch = true, mindwtr_last = true, mindwtr_pass = true }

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

function Dashboard:addToMainMenu(menu_items)
    menu_items.repouso = {
        text = "Repouso (dashboard)",
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = "Abrir o painel",
                callback = function(touchmenu)
                    if touchmenu then touchmenu:closeMenu() end
                    self:showStandby()
                end,
            },
            {
                text = "Configuração guiada…",
                help_text = "Cidade, calendários, tarefas do Mindwtr e fonte do clima, um passo de cada vez.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:startWizard()
                end,
                separator = true,
            },
            {
                text = "Ver agenda (14 dias)",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showAgendaPopup()
                end,
            },
            {
                text = "Ver tarefas",
                enabled_func = function() return self:mindwtrConfigured() end,
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showTasks(self)
                end,
            },
            {
                text = "Ver previsão do tempo",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showWeatherPopup()
                end,
            },
            {
                text = "Leitura da semana",
                help_text = "Minutos lidos em cada um dos últimos 7 dias, total e média (plugin Estatísticas do KOReader). Também abre ao tocar nas estatísticas, no alto da tela.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showReadingWeek(self)
                end,
            },
            withText(self:toggle("travel_mode"), "Modo viagem", {
                help_text = "Sem clima e sem downloads automáticos (calendários, tarefas, atualização do plugin): a tela mostra relógio, agenda e livros com o que já está guardado, e a bateria dura mais longe do Wi-Fi. Um toque longo no painel ainda atualiza tudo.",
                separator = true,
            }),
            {
                text = "Agenda e tarefas",
                sub_item_table = {
                    {
                        text = "Calendário",
                        sub_item_table = {
                            {
                                text = "Atualizar agora",
                                keep_menu_open = true,
                                callback = function()
                                    local ok, NetworkMgr = pcall(require, "ui/network/manager")
                                    local run = function() self:download(false, true, false) end
                                    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
                                end,
                            },
                            {
                                text = "Adicionar URL…",
                                keep_menu_open = true,
                                callback = function(touchmenu) self:addUrlDialog(touchmenu) end,
                            },
                            {
                                text_func = function()
                                    return string.format("URLs de calendário (%d)", #self:calendarUrls())
                                end,
                                sub_item_table_func = function() return self:urlItems() end,
                            },
                            {
                                text = "Pasta de arquivos .ics",
                                keep_menu_open = true,
                                callback = function()
                                    UIManager:show(InfoMessage:new{
                                        text = "Copie arquivos .ics para:\n\n" .. self:icsDir()
                                            .. "\n\nNo Kindle via USB: koreader/repouso/"
                                            .. "\n\nPara URLs (ex.: endereço secreto do Google Agenda), crie "
                                            .. "calendarios.txt nessa pasta com uma URL por linha.",
                                    })
                                end,
                                separator = true,
                            },
                            {
                                text_func = function() return string.format("Dias à frente: %d", self:getSetting("days_ahead")) end,
                                keep_menu_open = true,
                                callback = function(tm) self:spin(tm, "days_ahead", "Dias à frente", 1, 60) end,
                            },
                            {
                                text_func = function() return string.format("Máximo de eventos: %d", self:getSetting("max_events")) end,
                                keep_menu_open = true,
                                callback = function(tm) self:spin(tm, "max_events", "Máximo de eventos", 1, 20) end,
                            },
                            {
                                text_func = function()
                                    local h = self:getSetting("auto_refresh_hours")
                                    return h > 0 and string.format("Atualização automática: %d h", h)
                                        or "Atualização automática: desligada"
                                end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:spin(tm, "auto_refresh_hours", "Atualizar a cada (horas)", 0, 48, 1,
                                        "Só baixa quando o Wi-Fi já está conectado. 0 = desligado.")
                                end,
                            },
                            withText(self:toggle("show_location"), "Mostrar local do evento"),
                            withText(self:toggle("show_today_line"), "Resumo de hoje sob a data", {
                                help_text = "Uma linha com quantos eventos há hoje e qual é o próximo: \"3 eventos hoje · próximo 14:00 Reunião\". Toque nela para abrir a agenda.",
                            }),
                            {
                                text_func = function()
                                    local m = tonumber(self:getSetting("reminder_min")) or 0
                                    return m > 0 and string.format("Lembrete antes do evento: %d min", m) or "Lembrete antes do evento: desligado"
                                end,
                                help_text = "No painel, uma faixa no topo avisa quando um evento com horário vai começar.",
                                sub_item_table = {
                                    self:radio("reminder_min", 0, "Desligado"),
                                    self:radio("reminder_min", 5, "5 min"),
                                    self:radio("reminder_min", 15, "15 min"),
                                    self:radio("reminder_min", 30, "30 min"),
                                    self:radio("reminder_min", 60, "1 hora"),
                                },
                            },
                            withText(self:toggle("task_reminder"), "Lembrete também para tarefas com hora", {
                                help_text = "Tarefas do Mindwtr com prazo e horário ganham a mesma faixa: \"Em 10 min · Tarefa: Ligar para o banco\". Eventos da agenda têm preferência.",
                            }),
                            withText(self:toggle("show_week_strip"), "Faixa da semana sob a data", {
                                help_text = "No painel, os próximos 7 dias com um ponto nos dias que têm evento. Toque para abrir a agenda.",
                            }),
                            withText(self:toggle("screensaver_today_only"), "Tela de descanso: só a agenda de hoje", {
                                help_text = "Ao bloquear, mostra só os eventos de hoje, com letras maiores.",
                            }),
                        },
                    },
                    {
                        text = "Tarefas (Mindwtr)",
                        sub_item_table = {
                            {
                                text = "Ver tarefas",
                                enabled_func = function() return self:mindwtrConfigured() end,
                                help_text = "Toque numa tarefa para ver a descrição, a lista de itens, contextos, etiquetas e prioridade.",
                                callback = function(tm)
                                    if tm then tm:closeMenu() end
                                    require("repouso_panels").showTasks(self)
                                end,
                                separator = true,
                            },
                            {
                                text_func = function()
                                    local ref = self:mindwtrCloudRef()
                                    if ref then
                                        return "Servidor: " .. tostring(ref.name or ref.address) .. " · " .. tostring(self:getSetting("mindwtr_folder") or "/")
                                    end
                                    return "Servidor do KOReader…"
                                end,
                                keep_menu_open = true,
                                help_text = "Usa um servidor WebDAV já cadastrado em Ferramentas › Armazenamento em nuvem e deixa você navegar até a pasta do Mindwtr. Usuário e senha continuam só no Armazenamento em nuvem.",
                                callback = function(tm) self:chooseMindwtrServer(tm) end,
                            },
                            {
                                text = "Configurar à mão",
                                enabled_func = function() return not self:mindwtrCloudRef() end,
                                help_text = "Sem o Armazenamento em nuvem: digite a pasta WebDAV, o usuário e a senha. Ignorado quando há um servidor do KOReader escolhido.",
                                separator = true,
                                sub_item_table = {
                                    {
                                        text_func = function()
                                            local u = self:getSetting("mindwtr_url")
                                            return (type(u) == "string" and u ~= "") and ("Pasta WebDAV: " .. u) or "Pasta WebDAV…"
                                        end,
                                        keep_menu_open = true,
                                        help_text = "A mesma pasta WebDAV configurada na sincronização do Mindwtr (o plugin lê <pasta>/data.json). Só leitura: o Kindle nunca altera suas tarefas.",
                                        callback = function(tm)
                                            self:textSettingDialog("mindwtr_url", "Pasta WebDAV do Mindwtr", "https://servidor/remote.php/dav/files/voce/mindwtr", false, tm)
                                        end,
                                    },
                                    {
                                        text_func = function()
                                            local u = self:getSetting("mindwtr_user")
                                            return (type(u) == "string" and u ~= "") and ("Usuário: " .. u) or "Usuário…"
                                        end,
                                        keep_menu_open = true,
                                        callback = function(tm) self:textSettingDialog("mindwtr_user", "Usuário do WebDAV", "", false, tm) end,
                                    },
                                    {
                                        text_func = function()
                                            local p = self:getSetting("mindwtr_pass")
                                            return (type(p) == "string" and p ~= "") and "Senha: ••••••" or "Senha…"
                                        end,
                                        keep_menu_open = true,
                                        help_text = "Use uma senha de aplicativo do seu servidor WebDAV, se ele oferecer. Ela fica gravada no Kindle, em koreader/settings/repouso.lua.",
                                        callback = function(tm) self:textSettingDialog("mindwtr_pass", "Senha do WebDAV", "", true, tm) end,
                                    },
                                },
                            },
                            withText(self:toggle("mindwtr_in_agenda"), "Tarefas com prazo na agenda", {
                                help_text = "As tarefas com prazo hoje ou nos próximos dias aparecem na agenda, com a etiqueta \"Tarefa\". As atrasadas ficam só na janela de tarefas.",
                            }),
                            {
                                text = "Ver projetos",
                                enabled_func = function() return self:mindwtrConfigured() end,
                                help_text = "Cada projeto ativo com quantas tarefas já foram feitas; toque num projeto para ver o que falta.",
                                callback = function(tm)
                                    if tm then tm:closeMenu() end
                                    require("repouso_panels").showProjects(self)
                                end,
                            },
                            withText(self:toggle("mindwtr_checklist_line"), "Lista da tarefa em foco na tela", {
                                help_text = "Sob \"N tarefas para hoje\", os itens que faltam da lista (checklist) da tarefa em foco — ou da primeira para hoje: \"Lista 2 de 5: Leite · Pão\".",
                            }),
                            withText(self:toggle("mindwtr_today_line"), "Mostrar no resumo de hoje", {
                                help_text = "Acrescenta \"2 tarefas para hoje\" (foco e prazos de hoje) à linha sob a data.",
                            }),
                            {
                                text = "Atualizar tarefas agora",
                                enabled_func = function() return self:mindwtrConfigured() end,
                                keep_menu_open = true,
                                callback = function() self:downloadInteractive(true, false) end,
                            },
                        },
                    },
                    {
                        text = "Calendários na tela",
                        help_text = "Escolha, para cada calendário, se aparece sempre, só em dias úteis ou nunca no painel e na tela de descanso. A janela \"Ver agenda\" continua mostrando tudo.",
                        sub_item_table_func = function() return self:calendarRulesMenu() end,
                    },
                    {
                        text = "Feriados",
                        sub_item_table_func = function() return self:holidayMenu() end,
                    },
                    {
                        text_func = function()
                            local n = #self:hideWords()
                            return n > 0 and string.format("Esconder eventos por palavra (%d)", n) or "Esconder eventos por palavra"
                        end,
                        keep_menu_open = true,
                        help_text = "Eventos cujo título tem uma destas palavras somem do painel e da tela de descanso (ex.: aniversário, folga). A janela \"Ver agenda\" continua mostrando tudo.",
                        callback = function(tm) self:editHideWords(tm) end,
                    },
                    {
                        text = "Contagem regressiva",
                        help_text = "\"Viagem · faltam 12 dias\" sob a data, no painel e na tela de descanso. Crie com \"Nova contagem…\" (data e nome) ou abrindo um evento na agenda e tocando em \"Contar os dias\". Toque numa contagem do menu para apagar.",
                        sub_item_table_func = function() return self:countdownMenu() end,
                    },
                    {
                        text_func = function()
                            return "Calendário de cada evento: " .. (self:getSetting("calendar_marker") == "symbol" and "símbolo" or "nome")
                        end,
                        help_text = "Com mais de um calendário, cada evento mostra à direita o nome do calendário ou um símbolo (● ◆ ▲ …), que ocupa menos espaço. Com símbolos, a legenda aparece ao lado de AGENDA.",
                        sub_item_table = {
                            self:radio("calendar_marker", "name", "Nome do calendário"),
                            self:radio("calendar_marker", "symbol", "Símbolo (● ◆ ▲ …)"),
                        },
                    },
                    withText(self:toggle("rain_reminder"), "Guarda-chuva no lembrete", {
                        help_text = "Se um evento com local vai começar e a previsão indica chuva até o fim dele, o lembrete termina com \"leve guarda-chuva\".",
                    }),
                },
            },
            {
                text = "Clima",
                sub_item_table = {
                    {
                        text = "Ver previsão do tempo",
                        callback = function(tm)
                            if tm then tm:closeMenu() end
                            self:showWeatherPopup()
                        end,
                        separator = true,
                    },
                    withText(self:toggle("show_weather"), "Mostrar clima"),
                    withText(self:toggle("show_icons"), "Ícones do clima"),
                    {
                        text = "Aviso de calor e frio",
                        help_text = "Quando a previsão passa dos limites, a linha \"sensação · umidade\" do painel vira um aviso em negrito (\"Calor forte hoje: até 36°\", \"Frio amanhã cedo: 6°\"). Sem aviso de temperatura, mostra UV muito alto (8 ou mais).",
                        sub_item_table = {
                            withText(self:toggle("weather_alerts"), "Mostrar avisos", { separator = true }),
                            self:radio("alert_hot", 30, "Calor a partir de 30°"),
                            self:radio("alert_hot", 32, "Calor a partir de 32°"),
                            self:radio("alert_hot", 35, "Calor a partir de 35°"),
                            withText(self:radio("alert_hot", 38, "Calor a partir de 38°"), "Calor a partir de 38°", { separator = true }),
                            self:radio("alert_cold", 5, "Frio a partir de 5°"),
                            self:radio("alert_cold", 8, "Frio a partir de 8°"),
                            self:radio("alert_cold", 10, "Frio a partir de 10°"),
                            self:radio("alert_cold", 12, "Frio a partir de 12°"),
                        },
                    },
                    {
                        text_func = function()
                            return "Cidade: " .. (self:getSetting("weather_city") or "não definida")
                        end,
                        keep_menu_open = true,
                        callback = function(tm) self:cityDialog(tm) end,
                    },
                    {
                        text = "Coordenadas manuais…",
                        keep_menu_open = true,
                        callback = function(tm) self:coordsDialog(tm) end,
                    },
                    {
                        text_func = function() return "Fonte: " .. self:weatherSourceText() end,
                        sub_item_table = {
                            self:radio("weather_provider", "auto", "Automática (Pirate Weather se houver chave)"),
                            self:radio("weather_provider", "openmeteo", "Open-Meteo (sem chave)"),
                            self:radio("weather_provider", "pirate", "Pirate Weather"),
                            {
                                text_func = function()
                                    if self:getSetting("pirate_key") then return "Chave do Pirate Weather: salva" end
                                    local ok, fk = pcall(Weather.keyFromFile, self:icsDir())
                                    return (ok and fk) and "Chave do Pirate Weather: no arquivo" or "Chave do Pirate Weather…"
                                end,
                                help_text = "Chave gratuita em pirateweather.net. Também pode ficar na primeira linha de repouso/pirateweather.txt. Se o Pirate Weather falhar, o clima vem do Open-Meteo.",
                                keep_menu_open = true,
                                separator = true,
                                callback = function(tm) self:pirateKeyDialog(tm) end,
                            },
                        },
                    },
                    {
                        text = "Atualizar agora",
                        keep_menu_open = true,
                        enabled_func = function() return self:weatherConfigured() end,
                        callback = function()
                            local ok, NetworkMgr = pcall(require, "ui/network/manager")
                            local run = function() self:download(false, false, true) end
                            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
                        end,
                        separator = true,
                    },
                    {
                        text_func = function()
                            local h = self:getSetting("weather_refresh_hours")
                            return h > 0 and string.format("Atualização automática: %d h", h)
                                or "Atualização automática: desligada"
                        end,
                        keep_menu_open = true,
                        callback = function(tm)
                            self:spin(tm, "weather_refresh_hours", "Atualizar clima a cada (horas)", 0, 24, 1,
                                "Só baixa quando o Wi-Fi já está conectado. 0 = desligado.")
                        end,
                    },
                    {
                        text_func = function() return string.format("Dias de previsão: %d", self:getSetting("forecast_days")) end,
                        keep_menu_open = true,
                        callback = function(tm) self:spin(tm, "forecast_days", "Dias de previsão (além de hoje)", 0, 4, 1,
                            "Colunas que não couberem na tela são omitidas.") end,
                    },
                },
            },
            {
                text = "Livros e leitura",
                sub_item_table = {
                    {
                        text = "Próximas leituras",
                        sub_item_table = {
                            {
                                text_func = function()
                                    local n = 0
                                    for _ in pairs(self:getSetting("never_suggest") or {}) do n = n + 1 end
                                    return n > 0 and string.format("Voltar a sugerir os %d livro(s) marcados \"Nunca\"", n)
                                        or "Nenhum livro marcado \"Nunca\""
                                end,
                                help_text = "No painel, toque longo numa capa abre os detalhes do livro, com \"Hoje não\" e \"Nunca\".",
                                enabled_func = function() return next(self:getSetting("never_suggest") or {}) ~= nil end,
                                keep_menu_open = true,
                                callback = function(tm) self:clearNeverSuggest(); if tm then tm:updateItems() end end,
                                separator = true,
                            },
                            {
                                text_func = function() return string.format("Quantidade: %d", self:getSetting("book_count")) end,
                                keep_menu_open = true,
                                callback = function(tm) self:spin(tm, "book_count", "Sugestões de livros", 1, 5) end,
                            },
                            {
                                text = "Fonte das próximas leituras",
                                sub_item_table = {
                                    self:radio("next_source", "auto", "Lista \"Quero ler\" + sugestões"),
                                    self:radio("next_source", "tbr", "Só a lista \"Quero ler\""),
                                    withText(self:radio("next_source", "algo", "Só sugestões automáticas"),
                                        "Só sugestões automáticas", { separator = true }),
                                    {
                                        text_func = function()
                                            local files, label = TbrList.get(self:getSetting("tbr_collection"))
                                            if not label then return "Lista \"Quero ler\": não encontrada" end
                                            return string.format("Lista: %s (%d)", label, #files)
                                        end,
                                        keep_menu_open = true,
                                        callback = function()
                                            local files, label = TbrList.get(self:getSetting("tbr_collection"))
                                            local text
                                            if label then
                                                local names = {}
                                                for i, f in ipairs(files) do
                                                    if i > 8 then table.insert(names, "…") break end
                                                    table.insert(names, (f:match("([^/]+)$") or f))
                                                end
                                                text = label .. "\n\n" .. table.concat(names, "\n")
                                            else
                                                text = "Nenhuma lista \"Quero ler\" encontrada.\n\n"
                                                    .. "Crie uma coleção chamada \"Quero ler\" (ou \"To Be Read\") "
                                                    .. "ou escolha uma coleção abaixo."
                                            end
                                            UIManager:show(InfoMessage:new{ text = text })
                                        end,
                                    },
                                    {
                                        text = "Escolher coleção…",
                                        sub_item_table_func = function()
                                            local items = {
                                                {
                                                    text = "Detectar automaticamente (SimpleUI)",
                                                    radio = true,
                                                    checked_func = function() return self:getSetting("tbr_collection") == nil end,
                                                    callback = function()
                                                        self:setSetting("tbr_collection", nil)
                                                        BookAdvisor.invalidate()
                                                    end,
                                                    separator = true,
                                                },
                                            }
                                            for _, name in ipairs(TbrList.collectionNames()) do
                                                table.insert(items, {
                                                    text = name == "favorites" and "Favoritos" or name,
                                                    radio = true,
                                                    checked_func = function() return self:getSetting("tbr_collection") == name end,
                                                    callback = function()
                                                        self:setSetting("tbr_collection", name)
                                                        BookAdvisor.invalidate()
                                                    end,
                                                })
                                            end
                                            return items
                                        end,
                                    },
                                },
                            },
                            withText(self:toggle("show_current"), "Mostrar livro atual (Lendo agora)", {
                                help_text = "Mostra o livro aberto, ou o último em leitura, com a barra de progresso.",
                            }),
                            withText(self:toggle("show_covers"), "Mostrar capas", {
                                help_text = "Usa o cache do Navegador de capas (o mesmo do SimpleUI). Livros sem capa no cache aparecem com o título.",
                            }),
                            {
                                text_func = function() return "Pasta de livros: " .. self:booksDir() end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    local PathChooser = require("ui/widget/pathchooser")
                                    UIManager:show(PathChooser:new{
                                        select_directory = true,
                                        select_file = false,
                                        path = self:booksDir(),
                                        onConfirm = function(path)
                                            self:setSetting("books_dir", path)
                                            BookAdvisor.invalidate()
                                            if tm then tm:updateItems() end
                                        end,
                                    })
                                end,
                            },
                            {
                                text = "Usar a pasta inicial do KOReader",
                                enabled_func = function() return self:getSetting("books_dir") ~= nil end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:setSetting("books_dir", nil)
                                    BookAdvisor.invalidate()
                                    if tm then tm:updateItems() end
                                end,
                            },
                            {
                                text = "Recalcular sugestões",
                                keep_menu_open = true,
                                callback = function()
                                    BookAdvisor.invalidate()
                                    UIManager:show(InfoMessage:new{ text = "Sugestões serão recalculadas.", timeout = 2 })
                                end,
                            },
                        },
                    },
                    {
                    text_func = function()
                        if not self:getSetting("focus_mode") then return "Modo foco de leitura: desligado" end
                        local from, to = tonumber(self:getSetting("focus_from")) or 20, tonumber(self:getSetting("focus_to")) or 23
                        if from == to then return string.format("Modo foco de leitura: início e fim às %02d h (sem efeito)", from) end
                        return string.format("Modo foco de leitura: %02d h às %02d h", from, to)
                    end,
                    help_text = "No horário escolhido, a tela mostra só o relógio, o clima e os livros: sem agenda e sem tarefas. No alto aparece \"Hora de ler\".",
                    sub_item_table = {
                        withText(self:toggle("focus_mode"), "Ligado", { separator = true }),
                        self:radio("focus_from", 19, "Começa às 19 h"),
                        self:radio("focus_from", 20, "Começa às 20 h"),
                        self:radio("focus_from", 21, "Começa às 21 h"),
                        withText(self:radio("focus_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                        self:radio("focus_to", 22, "Termina às 22 h"),
                        self:radio("focus_to", 23, "Termina às 23 h"),
                        self:radio("focus_to", 0, "Termina à meia-noite"),
                        self:radio("focus_to", 1, "Termina à 1 h"),
                    },
                },
                },
            },
            {
                text = "Tela e aparência",
                sub_item_table = {
                    {
                        text = "Seções e widgets",
                        sub_item_table = {
                            self:sectionsMenu("standby", "O que aparece no painel"),
                            self:sectionsMenu("screensaver", "O que aparece na tela de descanso", { separator = true }),
                            withText(self:toggle("show_agenda"), "Agenda"),
                            withText(self:toggle("show_books"), "Livros (Lendo agora e próximas)"),
                            withText(self:toggle("show_quote"), "Trecho grifado do dia", {
                                help_text = "Um grifo por dia, escolhido entre os livros do histórico.",
                            }),
                            withText(self:toggle("show_stats"), "Estatísticas de leitura", {
                                help_text = "Tempo lido hoje, dias seguidos de leitura e tempo restante do livro atual. Usa o banco do plugin Estatísticas do KOReader.",
                            }),
                            {
                                text_func = function()
                                    local g = tonumber(self:getSetting("daily_goal_min")) or 0
                                    return g > 0 and string.format("Meta diária de leitura: %d min", g) or "Meta diária de leitura: desligada"
                                end,
                                sub_item_table = {
                                    self:radio("daily_goal_min", 0, "Desligada"),
                                    self:radio("daily_goal_min", 15, "15 min"),
                                    self:radio("daily_goal_min", 30, "30 min"),
                                    self:radio("daily_goal_min", 45, "45 min"),
                                    self:radio("daily_goal_min", 60, "1 hora"),
                                },
                            },
                            withText(self:toggle("show_pace"), "Previsão de término do livro", {
                                help_text = "No livro atual: em quantos dias você termina, pela média de leitura das últimas duas semanas.",
                            }),
                            withText(self:toggle("show_calendar_tags"), "Etiqueta do calendário nos eventos", {
                                help_text = "Com mais de um calendário, mostra de qual veio cada evento. O nome vem do comentário acima da URL no calendarios.txt (ex.: # Trabalho) ou do próprio calendário.",
                                separator = true,
                            }),
                            self:radio("section_order", "agenda", "Ordem: agenda em cima"),
                            withText(self:radio("section_order", "books", "Ordem: livros em cima"), "Ordem: livros em cima", { separator = true }),
                            withText(self:toggle("tap_actions"), "Toques na tela", {
                                help_text = "Vale para o painel e para a tela de descanso: tocar num livro abre o livro; na agenda ou no clima abre a janela correspondente; em outro lugar fecha.",
                            }),
                        },
                    },
                    {
                        text = "Aparência",
                        sub_item_table = {
                            self:radio("theme", "auto", "Tema: seguir o modo noturno"),
                            self:radio("theme", "light", "Tema: sempre claro"),
                            self:radio("theme", "dark", "Tema: sempre escuro"),
                            withText(self:radio("theme", "sun", "Tema: escuro do pôr ao nascer do sol"), "Tema: escuro do pôr ao nascer do sol", {
                                help_text = "Usa os horários do sol da previsão do tempo (precisa da cidade em Clima). Sem previsão, escurece das 18h às 6h.",
                            }),
                            withText(self:radio("theme", "night_hours", "Tema: escuro em horário fixo"), "Tema: escuro em horário fixo", {
                                help_text = "Escuro entre o início e o fim escolhidos abaixo.",
                            }),
                            {
                                text_func = function()
                                    return string.format("Horário escuro: %02d h às %02d h",
                                        tonumber(self:getSetting("night_from")) or 21, tonumber(self:getSetting("night_to")) or 7)
                                end,
                                enabled_func = function() return self:getSetting("theme") == "night_hours" end,
                                separator = true,
                                sub_item_table = {
                                    self:radio("night_from", 19, "Começa às 19 h"),
                                    self:radio("night_from", 20, "Começa às 20 h"),
                                    self:radio("night_from", 21, "Começa às 21 h"),
                                    withText(self:radio("night_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                                    self:radio("night_to", 6, "Termina às 6 h"),
                                    self:radio("night_to", 7, "Termina às 7 h"),
                                    self:radio("night_to", 8, "Termina às 8 h"),
                                },
                            },
                            self:radio("clock_size", "small", "Relógio pequeno"),
                            self:radio("clock_size", "medium", "Relógio médio"),
                            withText(self:radio("clock_size", "large", "Relógio grande"), "Relógio grande", { separator = true }),
                            withText(self:toggle("clock_bold"), "Relógio em negrito"),
                            withText(self:toggle("show_battery"), "Mostrar bateria"),
                        },
                    },
                    {
                        text = "Tela de descanso",
                        help_text = "A tela que aparece quando o Kindle bloqueia. As seções ficam em Seções e widgets › O que aparece na tela de descanso.",
                        sub_item_table = {
                            withText(self:toggle("screensaver_enabled"), "Usar como tela de descanso", {
                                help_text = "Quando o Kindle bloqueia, mostra a tela de descanso do Repouso no lugar da imagem do KOReader. Desligado, volta a imagem do KOReader.",
                                separator = true,
                            }),
                            {
                                text_func = function()
                                    local v = self:getSetting("locked_clock")
                                    return "Hora na tela de descanso: " .. (v == "clock" and "relógio" or v == "none" and "sem hora" or "bloqueado às")
                                end,
                                help_text = "Com o Kindle bloqueado, o aparelho dorme e a tela não muda: um relógio grande ficaria parado na hora do bloqueio. \"Bloqueado às\" mostra a data em destaque e \"bloqueado às 21:47\" numa linha discreta. No painel o relógio continua andando.",
                                sub_item_table = {
                                    self:radio("locked_clock", "lock", "Data e \"bloqueado às 21:47\" (recomendado)"),
                                    self:radio("locked_clock", "none", "Só a data"),
                                    self:radio("locked_clock", "clock", "Relógio grande (fica parado)"),
                                },
                            },
                            withText(self:toggle("show_week_goal"), "Meta da semana", {
                                help_text = "Com a meta diária ligada, \"Semana: 3 h 10 de 3 h 30\" com uma barrinha (últimos 7 dias contra 7 vezes a meta). De início só na tela de descanso; escolha onde em Seções e widgets.",
                                separator = true,
                            }),
                            self:radio("lock_section_order", "same", "Ordem: igual à do painel"),
                            self:radio("lock_section_order", "agenda", "Ordem: agenda em cima"),
                            withText(self:radio("lock_section_order", "books", "Ordem: livros em cima"), "Ordem: livros em cima", { separator = true }),
                            withText(self:toggle("lock_by_time"), "À noite, só livro e leitura", {
                                help_text = "No horário escolhido abaixo, a tela de descanso esconde clima, agenda, faixa da semana, contagem e tarefas: fica o livro, as estatísticas, a meta e o trecho do dia. De dia, tudo o que você escolheu.",
                            }),
                            {
                                text_func = function()
                                    return string.format("Noite: das %d h às %d h", tonumber(self:getSetting("lock_night_from")) or 21, tonumber(self:getSetting("lock_night_to")) or 6)
                                end,
                                enabled_func = function() return self:getSetting("lock_by_time") and true or false end,
                                sub_item_table = {
                                    self:radio("lock_night_from", 19, "Começa às 19 h"),
                                    self:radio("lock_night_from", 20, "Começa às 20 h"),
                                    self:radio("lock_night_from", 21, "Começa às 21 h"),
                                    withText(self:radio("lock_night_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                                    self:radio("lock_night_to", 5, "Termina às 5 h"),
                                    self:radio("lock_night_to", 6, "Termina às 6 h"),
                                    self:radio("lock_night_to", 7, "Termina às 7 h"),
                                },
                            },
                        },
                    },
                    {
                        text = "Painel",
                        sub_item_table = {
                            self:radio("keep_awake", "never", "Deixar suspender normalmente"),
                            self:radio("keep_awake", "charging", "Manter acordado só carregando"),
                            withText(self:radio("keep_awake", "always", "Manter sempre acordado"), "Manter sempre acordado", { separator = true }),
                            withText(self:toggle("morning_summary"), "Resumo da manhã", {
                                help_text = "A primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra por cima os eventos, as tarefas e o tempo de hoje em letras grandes. Toque para fechar.",
                            }),
                            withText(self:toggle("show_lock_time"), "Tempo do bloqueio no canto", {
                                help_text = "Mostra no canto de cima quanto a última tela de bloqueio levou para aparecer. Se passar de 2 segundos, o aviso aparece mesmo desligado (toque nele para ver o diagnóstico).",
                            }),
                            withText(self:toggle("partial_clock"), "Atualizar só o relógio a cada minuto", {
                                help_text = "Quando só os números da hora mudam, o e-ink atualiza apenas a faixa do relógio: menos piscadas e menos bateria. Agenda, clima e livros novos redesenham a tela toda.",
                            }),
                            {
                                text_func = function()
                                    local n = self:getSetting("full_refresh_every")
                                    return n > 0 and string.format("Refresh completo a cada %d min", n)
                                        or "Refresh completo: desligado"
                                end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:spin(tm, "full_refresh_every", "Refresh completo (minutos)", 0, 120, 1,
                                        "Limpa o efeito fantasma do e-ink. 0 = nunca.")
                                end,
                            },
                        },
                    },
                },
            },
            {
                text = "Atualização e ajuda",
                sub_item_table = {
                    {
                        text_func = function()
                            local v = self:pendingUpdate()
                            return v and string.format("Atualizar plugin (%s disponível)", v) or "Atualizar plugin"
                        end,
                        sub_item_table = {
                            {
                                text_func = function()
                                    local v = self:pendingUpdate()
                                    return v and string.format("Instalar versão %s agora", v) or "Procurar atualização agora"
                                end,
                                callback = function(tm)
                                    if tm then tm:closeMenu() end
                                    if self:pendingUpdate() then self:installUpdate() else self:checkUpdate(true) end
                                end,
                            },
                            withText(self:toggle("auto_restart"), "Reiniciar sozinho depois de atualizar", {
                                help_text = "Se a atualização terminar com o painel aberto, o KOReader reinicia sozinho em 60 segundos (toque em Depois para cancelar). Com um livro aberto, só pergunta.",
                            }),
                            withText(self:toggle("update_check"), "Avisar quando houver nova versão", {
                                help_text = "Uma vez por dia, com o Wi-Fi já conectado, o plugin verifica se há versão nova no GitHub e mostra um aviso com o botão Atualizar.",
                            }),
                            {
                                text_func = function()
                                    local last = self:getSetting("last_update_check")
                                    return string.format("Instalada: %s%s", self:installedVersion(),
                                        last and (" · verificado " .. os.date("%d-%m-%Y %H:%M", last)) or "")
                                end,
                                enabled_func = function() return false end,
                                callback = function() end,
                            },
                        },
                    },
                    {
                    text = "Novidades desta versão",
                    keep_menu_open = true,
                    callback = function() self:showNews() end,
                },
                    {
                        text = "Pré-visualizar tela de descanso",
                        callback = function(touchmenu)
                            if touchmenu then touchmenu:closeMenu() end
                            local ok, err = pcall(function()
                                local DashboardScreen = require("repouso_screen")
                                self.standby_screen = DashboardScreen:new{ plugin = self, mode = "screensaver", static = true }
                                UIManager:show(self.standby_screen, "full")
                            end)
                            if not ok then
                                UIManager:show(InfoMessage:new{ text = "Erro ao montar a tela:\n\n" .. tostring(err) })
                            end
                        end,
                    },
                    {
                        text = "Testar a velocidade do bloqueio",
                        keep_menu_open = true,
                        help_text = "Monta a tela de descanso fora da tela e mostra quanto tempo cada etapa levou, sem bloquear o aparelho.",
                        callback = function() self:lockTestInteractive() end,
                    },
                    {
                        text = "Exportar configurações",
                        keep_menu_open = true,
                        help_text = "Salva as configurações em repouso/repouso-config.lua, para reinstalar ou trocar de Kindle. Senhas não vão para o arquivo.",
                        callback = function() self:exportInteractive() end,
                    },
                    {
                        text = "Importar configurações",
                        keep_menu_open = true,
                        help_text = "Lê repouso/repouso-config.lua (gerado por Exportar) e troca as configurações atuais pelas do arquivo.",
                        callback = function() self:importInteractive() end,
                    },
                    {
                        text = "Testar configuração",
                        keep_menu_open = true,
                        help_text = "Liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima, dizendo o que funciona (✓) e o que precisa de ajuste (✗). Não muda os dados da tela.",
                        callback = function() self:testSetupInteractive() end,
                    },
                    {
                        text = "Diagnóstico da tela de descanso",
                        keep_menu_open = true,
                        callback = function()
                            Dashboard.patchScreensaver()
                            UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
                        end,
                    },
                    {
                        text = "Registro do Repouso",
                        keep_menu_open = true,
                        help_text = "Últimos eventos do plugin (início, bloqueios, atualizações e erros). Fica em koreader/repouso/.cache/repouso.log: mande esse arquivo junto com o crash.log se algo der errado.",
                        callback = function() self:showLog() end,
                    },
                    {
                        text = "Salvar relatório para enviar",
                        keep_menu_open = true,
                        help_text = "Grava versão, aparelho, memória, configurações, diagnóstico e registro em koreader/repouso/repouso-relatorio.txt. Endereços de calendário e do WebDAV aparecem só com o nome do servidor; senhas e a cidade não entram.",
                        callback = function() self:saveReport() end,
                    },
                    {
                        text_func = function()
                            local s = self:getSetting("safe_screensaver")
                            return s and ("Modo seguro da tela de descanso (parou em: " .. tostring(s) .. ")")
                                or "Modo seguro da tela de descanso"
                        end,
                        checked_func = function() return self:getSetting("safe_screensaver") and true or false end,
                        help_text = "Mostra a tela de descanso sem ícones e sem capas. Liga sozinho se o aparelho reiniciar durante o bloqueio.",
                        callback = function()
                            self:setSetting("safe_screensaver", (not self:getSetting("safe_screensaver")) and "manual" or nil)
                        end,
                    },
                },
            },
        },
    }
    Safe.menu(menu_items.repouso.sub_item_table, "Menu Repouso")
end

-- Eventos do KOReader protegidos: um erro aqui vira aviso, não fecha o programa.
for _, name in ipairs({ "onReaderReady", "onFlushSettings", "onSuspend", "onCloseDocument", "onEndOfBook",
                         "onResume", "onNetworkConnected", "onCloseWidget", "onDispatcherRegisterActions" }) do
    local fn = Dashboard[name]
    if type(fn) == "function" then
        Dashboard[name] = function(...) return Safe.quiet("evento " .. name, fn, ...) end
    end
end
for _, name in ipairs({ "onShowRepouso", "onShowRepousoAgenda", "onShowRepousoWeather", "onShowRepousoTasks", "onRefreshRepouso" }) do
    Dashboard[name] = Safe.wrap("ação " .. name, Dashboard[name])
end

return Dashboard
