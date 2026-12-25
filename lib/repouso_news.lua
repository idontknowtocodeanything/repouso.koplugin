--[[--
News: feeds, update (now and little by little) and full texts to read offline.
Loaded by main.lua: require("repouso_news")(Dashboard, shared).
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

--- What's new in the installed version (NOVIDADES.md).
function Dashboard:showNews()
    local text = Updater.localChanges()
    if not text then
        UIManager:show(InfoMessage:new{ text = T("Arquivo de novidades não encontrado.") })
        return
    end
    local TextViewer = require("ui/widget/textviewer")
    UIManager:show(TextViewer:new{ title = T("Novidades do Repouso"), text = text:gsub("\r", "") })
end

--- News: feeds of the chosen groups (empty list = off).
--- 7.25: a single limit, in days (0 = never delete): for headlines that already
--- left the feed and for those still in it. With no choice, 3 and 14, as
--- before; the old "Guardar notícias por" (`news_keep_days`) applies until changed.
function Dashboard:newsAge()
    local n = tonumber(self:getSetting("news_max_age"))
    if n and n >= 0 then return n, n end
    local keep = math.max(1, tonumber(self:getSetting("news_keep_days")) or 3)
    return keep, math.max(keep, 14)
end

--- The limit, applied before each download and each cleanup.
function Dashboard:applyNewsKeep()
    local keep, age = self:newsAge()
    RSS.keep_days = keep > 0 and keep or math.huge -- 0 = never delete
    -- 7.1: automatic cleanup (per feed and by age)
    RSS.per_feed_max = tonumber(self:getSetting("news_per_feed")) or 20
    RSS.max_age_days = age
end

--- 7.1: after-wake tasks (with the Kindle awake and idle):
--- saves the panel usage noted on lock (7.0.7) and, once a day,
--- cleans old news without using the network.
function Dashboard:afterWake(now)
    pcall(Log.flushPending) -- 7.1: the log entry that waited for the Kindle to wake
    pcall(self.recordBattery, self)
    local save = Dashboard._battery_save
    Dashboard._battery_save = nil
    if save then pcall(save) end
    pcall(self.pruneNews, self, now)
    -- note drafts forgotten for more than 30 days (once a day)
    local day = os.date("%Y-%m-%d", now or os.time())
    if Dashboard._drafts_pruned ~= day and not Safe.locking then
        Dashboard._drafts_pruned = day
        pcall(function() require("repouso_notedraft").prune(now) end)
    end
end

--- 7.1: daily news cleanup: those past the per-feed limit or
--- age, texts without a story and the "read" marks of stories that already
--- left. Only writes if something left. Returns the summary (or nil if done today).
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
    return require("repouso_safe").since(self:getSetting("news_last"), now) >= RSS.STALE_SECS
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

--- Downloads news now (the user asked). Returns the summary line and whether there was an error.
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

--- Automatic update: one feed at a time, pausing between them and waiting
--- for the user to stop interacting (Dashboard.whenIdle), so the screen doesn't freeze.
function Dashboard:fetchNewsInBackground()
    if Dashboard._news_running then return end
    local feeds = self:newsFeeds()
    if #feeds == 0 then return end
    CalendarStore.ensureDir(self:icsDir())
    Dashboard._news_running = true
    self:applyNewsKeep()
    local prev_last = self:getSetting("news_last")
    self:setSoft("news_last", os.time()) -- doesn't start again while downloading
    local HttpClient = require("repouso_http")
    local ok, err = pcall(RSS.fetch, self:icsDir(), feeds, nil, nil, function(fn)
        -- 5.3.1: background request (gives up at once with the network down)
        UIManager:scheduleIn(0.5, function() Dashboard.whenIdle(function()
            -- 7.0.7: locked or Wi-Fi dropped midway: stop here and try
            -- again on the next update (no requests that would only fail)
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
        -- with Wi-Fi still on: the full text of new headlines, little by little
        UIManager:scheduleIn(3, function() Dashboard.whenIdle(function() pcall(self.prefetchNews, self) end) end)
    end)
    if not ok then
        Dashboard._news_running = nil
        Log.add("aviso", "notícias: " .. tostring(err))
    end
end

--- Downloads little by little the full text of new stories (up to
--- `news_prefetch_max` at a time), to read offline later. Only with
--- Wi-Fi already connected; stops if the Kindle locks, a book opens,
--- battery saving turns on or Wi-Fi drops.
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
    -- 7.3: all at once in the separate process (before, one by one here on
    -- screen: up to 15 s frozen per story while the panel was in use)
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

--- News "Update": turns Wi-Fi on if needed and downloads only the news.
function Dashboard:refreshNewsInteractive(done)
    local was_on = wifiOn()
    local run = function()
        -- 7.3: through the usual update (news in the separate process, with
        -- the message that shows the step and cancels); before, here on screen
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
