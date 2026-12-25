--[[--
Appearance: sleep screen layouts, highlight of the day, night and dark theme.
Loaded by main.lua: require("repouso_looks")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Extras = shared.Extras
local Weather = shared.Weather

--- The parts of the day (fixed ranges).
Dashboard.LOCK_BANDS = {
    { key = "late", from = 0, to = 5, name = "Madrugada (0 às 5 h)" },
    { key = "morning", from = 5, to = 12, name = "Manhã (5 às 12 h)" },
    { key = "afternoon", from = 12, to = 18, name = "Tarde (12 às 18 h)" },
    { key = "evening", from = 18, to = 24, name = "Noite (18 às 24 h)" },
}

Dashboard.LOCK_TEMPLATES = {
    full = true,
    cover = true,
    minimal = true,
    quote = true,
    reading = true,
    almanac = true,
    sheet = true,
    month = true,
    handnote = true,
}

function Dashboard.lockBand(now)
    local h = os.date("*t", now or os.time()).hour
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        if h >= b.from and h < b.to then return b end
    end
    return Dashboard.LOCK_BANDS[1]
end

function Dashboard:lockTemplate()
    -- (7.8: Almanac mode became the Day in bands; the "almanac" layout stays
    -- valid for those who save it directly, but no mode picks it anymore)
    local base = self:getSetting("lock_template")
    if not Dashboard.LOCK_TEMPLATES[base] then base = "full" end
    return base
end

--- 5.7: is the Reading layout in use?
function Dashboard:usesReadingTemplate()
    return self:usesLockTemplate("reading") or self:currentMode("lock") == "smart" and self:autoBook() == "reading"
end

--- 5.3: highlight of the day with the chosen source and today's "another highlight".
function Dashboard:quoteOptions(now)
    local opts = {}
    if self:getSetting("quote_source") == "current" then
        local okh, hist = pcall(BookAdvisor.history, 1)
        opts.only_file = okh and hist and hist[1] and hist[1].file or nil
    end
    local sk = self:getSetting("quote_skip")
    if type(sk) == "table" and sk.day == os.date("%Y-%m-%d", now or os.time()) then opts.skip = tonumber(sk.n) or 0 end
    -- 6.2: rotation (the day's list is ready to swap on each lock)
    if self:getSetting("quote_rotate") then opts.rotate = true end
    return opts
end

--- `cached_only` (lock): does not look for highlights, only uses what was already chosen.
function Dashboard:todayQuote(force, now, cached_only)
    local opts = self:quoteOptions(now)
    opts.cached_only = cached_only and not force or nil
    -- only what is already ready: does not even check the history
    local history = opts.cached_only and {} or BookAdvisor.history(30)
    return Extras.Highlight.today(history, BookAdvisor.getMeta, BookAdvisor.dailyPick, force, opts)
end

--- Tap on the excerpt of the day (panel): the next highlight. Lasts until midnight.
function Dashboard:nextQuote(now)
    local day = os.date("%Y-%m-%d", now or os.time())
    local sk = self:getSetting("quote_skip")
    local n = (type(sk) == "table" and sk.day == day) and (tonumber(sk.n) or 0) or 0
    self:setSetting("quote_skip", { day = day, n = n + 1 })
    return n + 1
end

--- 6.2: will the sleep screen show the highlight (does some layout use it)?
function Dashboard:lockWantsQuote()
    return (self:getSetting("show_quote") or self:usesLockTemplate("quote")) and true or false
end

--- 6.2: highlight rotation: on wake, the next excerpt of the day's list
--- (memory only). The next lock already shows the new one.
function Dashboard:rotateQuote(now)
    if not self:getSetting("quote_rotate") then return nil end
    return Extras.Highlight.advance(now or os.time())
end

--- Is this layout in use? (to prepare the highlight before locking)
function Dashboard:usesLockTemplate(name) return self:getSetting("lock_template") == name end

--- 6.3: night (18:00 to 5:00, the Noite and Madrugada bands): when "the first
--- appointment of tomorrow" appears.
function Dashboard:eveningLock(now)
    local key = Dashboard.lockBand(now).key
    return key == "evening" or key == "late"
end

--- Should the dashboard be drawn with inverted colors?
--- "auto": no (KOReader's night mode already inverts the whole screen).
--- "dark": yes, unless night mode is already inverting.
--- "light": only if night mode is on (double inversion = light).
--- Should the dark theme be on now? (automatic themes)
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
            from, to = 18, 6 -- no cached forecast: approximate time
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
    -- dark (fixed or automatic): if KOReader's night mode already inverts
    -- the screen, the plugin draws light so the result stays dark
    local want = self:wantsDark()
    return want ~= night
end

---------------------------------------------------------------------------
-- 3.5: week goal, symbols, lock time
---------------------------------------------------------------------------

--- Long press on the panel clock: light ↔ dark (fixed; automatic
--- returns in Theme).
function Dashboard:toggleTheme()
    -- what is seen: the plugin drawing, inverted again by night mode
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    local visible_dark = self:isDarkRender() ~= night
    self:setSetting("theme", visible_dark and "light" or "dark")
    return not visible_dark
end

end
