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
    local prev_last = self:getSetting("news_last")
    self:setSetting("news_last", os.time()) -- não começa de novo enquanto baixa
    local HttpClient = require("repouso_http")
    local ok, err = pcall(RSS.fetch, self:icsDir(), feeds, nil, nil, function(fn)
        -- 5.3.1: pedido de segundo plano (desiste na hora com a rede caída)
        UIManager:scheduleIn(0.5, function() Dashboard.whenIdle(function()
            -- 7.0.7: bloqueou ou o Wi-Fi caiu no meio: para aqui e tenta de
            -- novo na próxima atualização (sem pedidos que só iam falhar)
            if Dashboard._suspended or (Dashboard.offline and Dashboard.offline()) then
                Dashboard._news_running = nil
                self:setSetting("news_last", prev_last)
                Log.add("info", "notícias: parou (" .. (Dashboard._suspended and "Kindle bloqueado" or "sem Wi-Fi") .. ")")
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
        local okp, full = pcall(HttpClient.inBackground, Dashboard.AUTO_TIMEOUT, RSS.prefetchOne, self:icsDir(), list[i])
        if okp and full then got = got + 1 end
        UIManager:scheduleIn(2, function() Dashboard.whenIdle(step) end)
    end
    step()
    return #list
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

end
