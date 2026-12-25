--[[--
Off-hours lock preparation: caches, postponements and scheduling.
Loaded by main.lua (mixin).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local CalendarStore = P.CalendarStore
local Extras = P.Extras
local Log = P.Log
local Mindwtr = P.Mindwtr
local RSS = P.RSS
local UIManager = P.UIManager
local Weather = P.Weather
local logger = P.logger

--[[ Precompute: scanning the book folder and highlights takes a few seconds
     on a Kindle. We do it right after opening/waking/closing a book,
     so the sleep screen only reads what is already ready. ]]
--- 5.4: a single place to "forget what was computed" (refresh all,
--- import settings). The next use rereads the files; warmCaches
--- prepares again outside the lock.
function Dashboard.invalidateCaches()
    Dashboard._prep = nil
    BookAdvisor.invalidate()
    Dashboard._tbr_memo = nil
    CalendarStore.invalidate()
    Weather.invalidate()
    pcall(Extras.Highlight.invalidate)
    Mindwtr.invalidate()
    pcall(RSS.invalidate)
end

--- Precompute with activity record (5.5: if KOReader closes midway,
--- the next start knows Repouso was preparing the lock).
--- 5.6: before a preparation: paused in this session (KOReader closed in
--- the middle of one last time) or another plugin busy / low memory?
--- Busy: tries again in 2 minutes, up to 5 times; then gives up until the
--- next trigger (open/close book, wake). true = do not prepare now.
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

--[[ 7.28: waking just to see the time does not redo the preparation. It holds for up to 10 min, if
     nothing the lock uses changed. In doubt (nil), prepares. ]]
Dashboard.PREP_SECS = 600

--- What the preparation read, as a text to compare (a few file dates).
--- nil: there is something that cannot be checked without reading everything.
function Dashboard:prepSign(now)
    local d = Dashboard.diag
    if Dashboard.low_memory or Dashboard.quiet_session or self:getSetting("safe_screensaver") then return nil end
    if d.minimal or d.last_error or d.snapshot_error or #(d.lock_misses or {}) > 0 then return nil end
    if self:tasksSource() == "tasknotes" then return nil end -- tasks are vault notes
    local lfs = require("libs/libkoreader-lfs")
    local dir = self:icsDir()
    local out = {}
    local function add(v) out[#out + 1] = tostring(v) end
    local function mtime(path) add(lfs.attributes(path, "modification")) end
    -- the time: Day changes at 20:00 and at midnight
    add(os.date("%Y-%m-%d %H", now))
    add(Dashboard.settings_rev)
    add(require("repouso_safe").gen)
    -- the folder date changes with a new or replaced file (also from the separate process)
    mtime(dir)
    mtime(CalendarStore.cacheDir(dir))
    for _, name in ipairs({ "calendarios.txt", "feriados.txt" }) do mtime(dir .. "/" .. name) end
    if self:shows("screensaver", "handnote") or self:currentLockTemplate() == "handnote" then
        local HL = Dashboard.HandnoteLock
        if self:getSetting("handnote_lock_inkaway") ~= false and HL.inkAwayRoot() then return nil end
        mtime(dir .. "/maos")
        add(HL.rev)
    end
    if self:isReading(true) then
        local doc = self.ui and self.ui.document
        if not (doc and doc.file) then return nil end
        add(doc.file)
        local percent, page, pages = BookAdvisor.position(self.ui)
        add(percent); add(page); add(pages)
        local ann = self.ui.annotation and self.ui.annotation.annotations
        if type(ann) == "table" then
            add(#ann)
            local best = Extras.Highlight.latest(ann)
            add(type(best) == "table" and best.text or best)
        end
        local x = Dashboard.xrayModule(self.ui) -- the original or the offline one
        local people = x and x.characters
        add(type(people) == "table" and #people)
    else
        local memo = BookAdvisor._current_memo
        local file = memo and memo.meta and memo.meta.file
        if file then add(file); add(BookAdvisor.getStatus(file)) end
        if self:getSetting("next_source") ~= "algo" then
            add(table.concat((P.TbrList.get(self:getSetting("tbr_collection"))), "\n"))
        end
    end
    return table.concat(out, "\31")
end

--- Is the last preparation still good? At the end, assembles the data of each layout that may show
--- as the lock would, from memory only: if any is missing, prepares.
function Dashboard:prepStillGood(now)
    now = now or os.time()
    local p, Safe = Dashboard._prep, require("repouso_safe")
    if not p or Safe.locking or now < p.at or now - p.at >= Dashboard.PREP_SECS then return false end
    local ok, sign = pcall(self.prepSign, self, now)
    if not ok or not sign or sign ~= p.sign then return false end
    local light, misses = Dashboard.lock_light, Safe.lock_misses
    Dashboard.lock_light = self:isReading(true) or nil
    Safe.locking, Safe.lock_misses = true, nil
    local okc, ctx = pcall(self.lockSnapshotContext, self)
    local missed = Safe.lock_misses
    Safe.locking, Safe.lock_misses, Dashboard.lock_light = false, misses, light
    self._auto_key = nil
    if not okc or missed then return false end
    local okv, ready = pcall(self.lockCoversReady, self, ctx)
    return okv and ready or false
end

function Dashboard:_warmCaches()
    if self._closed then return end
    Dashboard._prep = nil
    -- rereads the "to read" list here (outside the lock): collections may have changed
    Dashboard._tbr_memo = nil
    pcall(Dashboard.relieveMemory)
    local ok, err = pcall(function()
        pcall(self.taskSel, self, os.time()) -- 7.24: from the chosen source
        -- calendars: expands the day's repeats now, not at lock time
        if self:getSetting("show_agenda") then
            local urls, labels = self:calendarUrls()
            CalendarStore.upcoming(self:icsDir(), urls, self:getSetting("days_ahead"), os.time(), labels)
            -- 1-day agenda with "Tomorrow" at night: also prepares the 2 days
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
        -- 5.3.1: day statistics (the day's 1st query scans 400 days of the
        -- reading database): here, not on the day's first lock
        -- 7.28: a single query: while reading, it is the book's (warmReading, below); outside
        -- a book, already with what the sleep screen shows
        if self:getSetting("show_stats") ~= false and not self:isReading(true) then
            local opts = {}
            if self:shows("screensaver", "stats") then
                opts = self:statsOpts("screensaver", (self:currentAndExclude()))
            end
            pcall(Extras.Stats.get, opts)
        end
    end)
    -- 5.4.2: reading: book statistics and current cover ready for the lock
    pcall(self.warmReading, self)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
    pcall(require, "repouso_popup") -- 7.24: the lock asks about open windows: already read from disk
    -- 6.0: and the lock snapshot (everything the sleep screen will read)
    local oks, ctx = pcall(self.prepareLockSnapshot, self)
    if ok and oks and ctx then
        local at = os.time()
        local okg, sign = pcall(self.prepSign, self, at)
        Dashboard._prep = okg and sign and { at = at, sign = sign } or nil
    end
end


--[[ 4.6.1: the automatic lock "rehearsal" (4.5.0) was removed. It built the
     whole sleep screen offscreen right after closing a book,
     together with SimpleUI's home screen, and on the Kindle Basic 3 that closed
     KOReader. The first lock builds the screen on the spot again; the
     precompute above (suggestions, agenda, passage) remains. ]]

--- 7.24: a lock preparation is scheduled: the Memory Conductor does not hold it back
--- (repouso_memory.lua).
local function expected(secs)
    Dashboard._prep_until = math.max(Dashboard._prep_until or 0, os.time() + secs + 30)
end

--- `wake`: on wake; does not redo what is still good. Other requests always prepare
--- (and, if the Kindle is locked first, the next wake prepares).
function Dashboard:scheduleWarm(secs, wake)
    if not wake then Dashboard._prep = nil end
    expected(secs or 5)
    if self._warm_fn then UIManager:unschedule(self._warm_fn) end
    self._warm_fn = function() self._warm_fn = nil; Dashboard.whenIdle(function()
        -- closed or locked while waiting: the next scheduling redoes it
        if self._closed or Dashboard._suspended then return end
        if wake and self:prepStillGood() then return end
        self:warmCaches()
    end) end
    UIManager:scheduleIn(secs or 5, self._warm_fn)
end

-- On closing a book the reader instance disappears: uses whichever is alive afterwards.
function Dashboard.scheduleWarmAny(secs)
    Dashboard._prep = nil
    expected(secs or 3)
    UIManager:scheduleIn(secs or 3, function()
        Dashboard.whenIdle(function()
            local p = Dashboard.findInstance()
            if p and not Dashboard._suspended then p:warmCaches() end
        end)
    end)
end
end
