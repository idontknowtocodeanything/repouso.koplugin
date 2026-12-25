--[[--
Notícias: feeds, atualização (agora e aos poucos) e textos completos para ler sem internet.
Carregado por main.lua: require("repouso_news")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local RSS = shared.RSS
local Safe = shared.Safe
local UIManager = shared.UIManager
local Updater = shared.Updater
local isConnected = shared.isConnected
local wifiOn = shared.wifiOn
local T = require("repouso_i18n").T

--- Novidades da versão instalada (NOVIDADES.md).
function Dashboard:showNews()
    local text = Updater.localChanges()
    if not text then
        UIManager:show(InfoMessage:new{ text = T("Arquivo de novidades não encontrado.") })
        return
    end
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = "Novidades do Repouso", text = text:gsub("\r", "") })
end

--- Notícias: feeds dos grupos escolhidos (lista vazia = desligado).
--- 7.25: um prazo só, em dias (0 = nunca apagar): o das manchetes que já
--- saíram do feed e o das que ainda estão nele. Sem escolha, 3 e 14, como
--- antes; o "Guardar notícias por" antigo (`news_keep_days`) vale até a troca.
function Dashboard:newsAge()
    local n = tonumber(self:getSetting("news_max_age"))
    if n and n >= 0 then return n, n end
    local keep = math.max(1, tonumber(self:getSetting("news_keep_days")) or 3)
    return keep, math.max(keep, 14)
end

--- O prazo, aplicado antes de cada download e de cada limpeza.
function Dashboard:applyNewsKeep()
    local keep, age = self:newsAge()
    RSS.keep_days = keep > 0 and keep or math.huge -- 0 = nunca apagar
    -- 7.1: limpeza automática (por feed e por idade)
    RSS.per_feed_max = tonumber(self:getSetting("news_per_feed")) or 20
    RSS.max_age_days = age
end

--- 7.1: tarefas de depois de acordar (com o Kindle acordado e parado):
--- grava o consumo do painel anotado no bloqueio (7.0.7) e, uma vez por dia,
--- limpa as notícias velhas sem usar a rede.
function Dashboard:afterWake(now)
    pcall(Log.flushPending) -- 7.1: o registro que esperou o Kindle acordar
    pcall(self.recordBattery, self)
    local save = Dashboard._battery_save
    Dashboard._battery_save = nil
    if save then pcall(save) end
    pcall(self.pruneNews, self, now)
    -- rascunhos de notas esquecidos há mais de 30 dias (uma vez por dia)
    local day = os.date("%Y-%m-%d", now or os.time())
    if Dashboard._drafts_pruned ~= day and not Safe.locking then
        Dashboard._drafts_pruned = day
        pcall(function() require("repouso_notedraft").prune(now) end)
    end
end

--- 7.1: limpeza diária das notícias: as que passaram do limite por feed ou
--- da idade, os textos sem notícia e as marcas de "lida" de notícias que já
--- saíram. Só grava se algo saiu. Devolve o resumo (ou nil se já foi hoje).
function Dashboard:pruneNews(now, force)
    if require("repouso_safe").locking or Dashboard._suspended then return nil end
    now = now or os.time()
    local day = os.date("%Y-%m-%d", now)
    if not force and Dashboard._news_pruned == day then return nil end
    Dashboard._news_pruned = day
    if Dashboard._news_running or not self:newsConfigured() then return nil end
    self:applyNewsKeep()
    local res = RSS.prune(self:icsDir(), now)
    res.read = 0
    local read = self:getSetting("news_read")
    if res.keys and type(read) == "table" and #read > 0 then
        local list = {}
        for _, k in ipairs(read) do if res.keys[k] then list[#list + 1] = k end end
        res.read = #read - #list
        if res.read > 0 then self:setSetting("news_read", #list > 0 and list or nil) end
    end
    if res.items > 0 or res.files > 0 or res.read > 0 then
        Log.add(
            "info",
            string.format(
                "notícias: limpeza (%d manchete(s), %d texto(s), %d marca(s) de lida)",
                res.items,
                res.files,
                res.read
            )
        )
    end
    return res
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
    local line = string.format(T("Notícias: %d de %d feed(s)."), n, total)
    if #errors > 0 then
        Dashboard.diag.news_error = Dashboard.explainError(errors[1], "news")
        line = line .. " " .. Dashboard.explainError(errors[1], "news", "show") .. (#errors > 1 and string.format(" (+%d)", #errors - 1) or "")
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
    if not okf then return T("Notícias") .. ": " .. Dashboard.explainError(n, "news", "show"), true end
    self:setSoft("news_last", os.time())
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
    local prev_last = self:getSetting("news_last")
    self:setSoft("news_last", os.time()) -- não começa de novo enquanto baixa
    local HttpClient = require("repouso_http")
    local ok, err = pcall(RSS.fetch, self:icsDir(), feeds, nil, nil, function(fn)
        -- 5.3.1: pedido de segundo plano (desiste na hora com a rede caída)
        UIManager:scheduleIn(0.5, function() Dashboard.whenIdle(function()
            -- 7.0.7: bloqueou ou o Wi-Fi caiu no meio: para aqui e tenta de
            -- novo na próxima atualização (sem pedidos que só iam falhar)
            if Dashboard._suspended or (Dashboard.offline and Dashboard.offline()) then
                Dashboard._news_running = nil
                self:setSoft("news_last", prev_last)
                Log.add(
                    "info",
                    "notícias: parou ("
                        .. (Dashboard._suspended and "Kindle bloqueado" or "sem Wi-Fi")
                        .. ")"
                )
                return
            end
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
        if not self:canDoExtraNetwork() then return stop("economia de bateria") end
        if not isConnected() then return stop("sem Wi-Fi") end
        local HttpClient = require("repouso_http")
        if HttpClient.isDown() then return stop(HttpClient.WEAK_TEXT) end
        local okp, full =
            pcall(HttpClient.inBackground, Dashboard.AUTO_TIMEOUT, RSS.prefetchOne, self:icsDir(), list[i])
        if okp and full then got = got + 1 end
        UIManager:scheduleIn(2, function() Dashboard.whenIdle(step) end)
    end
    -- 7.3: todos de uma vez no processo separado (antes, um a um aqui na
    -- tela: até 15 s parada por notícia enquanto o painel estava em uso)
    if self:getSetting("bg_downloads") ~= false and isConnected() then
        local dir = self:icsDir()
        local h = require("repouso_bg").run("textos completos", function()
            local HttpClient = require("repouso_http")
            HttpClient.background, HttpClient.default_timeout = true, Dashboard.AUTO_TIMEOUT
            local n = 0
            for _, it in ipairs(list) do
                if HttpClient.isDown() then break end
                local okp, full = pcall(RSS.prefetchOne, dir, it)
                if okp and full then n = n + 1 end
            end
            return { got = n }
        end, function(okb, res)
            got = (okb and type(res) == "table" and tonumber(res.got)) or 0
            i = #list + 1
            pcall(function() Dashboard.invalidateCaches() end)
            stop(not okb and tostring(res) or nil)
        end, #list * 20 + 15, { still = function()
            if self:isReading() then return false, "livro aberto" end
            return isConnected(), "sem Wi-Fi"
        end })
        if h then return #list end
    end
    step()
    return #list
end

--- "Atualizar" das notícias: liga o Wi-Fi se preciso e baixa só as notícias.
function Dashboard:refreshNewsInteractive(done)
    local was_on = wifiOn()
    local run = function()
        -- 7.3: pela atualização de sempre (notícias no processo separado, com
        -- a mensagem que mostra a etapa e cancela); antes, aqui na tela
        if self:getSetting("bg_downloads") ~= false and require("repouso_bg").available() then
            self:download(false, false, false, function()
                self:saverWifiOff(was_on)
                if done then done() end
            end, true)
            return
        end
        local msg = InfoMessage:new{ text = T("Baixando notícias…") }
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
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("notícias", run))
    else
        Safe.call("notícias", run)
    end
end
end
