--[[--
Settings from old versions: what changes once on update.
Loaded by main.lua (mixin).
]]
return function(Dashboard, P)
local Log = P.Log
local Updater = P.Updater
local loadSettings = P.loadSettings

-- options that were removed (3.7.0 "Fora da leitura"): deleted once
local REMOVED_KEYS = { "open_on_close", "open_on_resume", "open_on_start", "screensaver_not_reading",
    "countdowns", "countdown_days", -- the countdown was removed in 4.0.2
    "mindwtr_write" } -- 4.5.0: read-only tasks (mark as done was removed)

--- New version: safe mode turned on by itself (after a failure) is
--- turned off once, so the fixed version shows the full screen.
--- The one turned on by hand in the menu ("manual") stays as is.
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
    Dashboard.saveStore(st)
    return cleared
end

--[[ 6.0: settings migrated once. `settings_version` says how far
the file has been converted; each step runs only once per install and
new installs start at the current version. Before, conversions ran
every time KOReader opened. ]]
Dashboard.SETTINGS_VERSION = 19
Dashboard._store = function() return loadSettings() end -- (for the tests)

--- Converts the settings file to the current version. Returns the
--- version found (0 = before 6.0) or nil if already up to date.
function Dashboard.migrateSettings()
    local st = loadSettings()
    local from = tonumber(st:readSetting("settings_version")) or 0
    if from >= Dashboard.SETTINGS_VERSION then
        local ok, bad = pcall(Dashboard.lockNoteMismatch, st)
        if ok and bad then pcall(Dashboard.hideLockNote, st); Dashboard.saveStore(st) end
        return nil
    end
    -- 7.25: the morning summary starts off; those who already used it keep it
    -- (checked before the other steps, which also write)
    if st:readSetting("morning_summary") == nil then
        local used = from > 0
        for k in pairs(st.data or {}) do used = used or k ~= "safe_checked_version" end
        if used then st:saveSetting("morning_summary", true) end
        -- 7.27: only a new install starts on Automatic
        Dashboard._pending_smart = not used or nil
    end
    if from < 6 then
        -- existing users (stored settings, no chosen language, from
        -- before 4.0) stay in Portuguese; a new install follows KOReader
        if st:readSetting("language") == nil then
            for k in pairs(st.data or {}) do
                if k ~= "safe_checked_version" then st:saveSetting("language", "pt"); break end
            end
        end
        -- options removed in old versions
        for _, k in ipairs(REMOVED_KEYS) do st:delSetting(k) end
    end
    -- 6.0.1: the reading week left the panel's Week page
    if from < 7 then st:delSetting("week_bars") end
    if from < 8 then Dashboard.migrateOptions63(st) end
    if from < 9 then Dashboard.migrateOptions66(st) end
    -- 6.6.5: statistics leave the sleep screen (they stay on the panel);
    -- whoever wants them turns them on again in Sleep screen, Reading statistics
    if from < 10 then
        local h = st:readSetting("hide_on_lock")
        h = type(h) == "table" and h or {}
        h.stats = true
        st:saveSetting("hide_on_lock", h)
    end
    -- 7.0: the modes. Existing users get the mode closest to what they saw
    -- (and their settings); a new install starts on Complete.
    if from < 11 and st:readSetting("mode") == nil then
        Dashboard._pending_mode = Dashboard.guessMode(function(k) return st:readSetting(k) end)
    end
    -- 7.0.2: one mode for each screen (the earlier one applies to both)
    if from < 12 then pcall(Dashboard.migrateModes, st) end
    if from >= 11 and from < 16 then pcall(Dashboard.migrateLater, st, from) end
    -- 7.24: Ink Away is found again; existing Repouso users stay
    -- on the notebook they saw (switch in Handwritten notes, Use Ink Away)
    if from >= 6 and from < 18 and st:readSetting("handnote_app") == nil then
        st:saveSetting("handnote_app", "repouso")
    end
    pcall(Dashboard.dropOptions716, st) -- 7.16: the removed options; 7.24: the handwritten note key
    st:saveSetting("settings_version", Dashboard.SETTINGS_VERSION)
    Dashboard.saveStore(st)
    pcall(function()
        Log.info(string.format("configurações convertidas da versão %d para a %d", from, Dashboard.SETTINGS_VERSION))
    end)
    return from
end

--[[ 6.3: duplicate options removed; what each did moves to the single
     place (the "What appears…" lists):
     - Calm screen → goals, statistics and tasks off the sleep screen
       (and battery in days off);
     - "At night, only book and reading" was removed (7.16); "first appointment
       tomorrow" stays, at night;
     - the Reading layout showed characters without the option: users of the
       layout keep "Characters" on;
     - one-line weather, full-screen cover and the Almanac's weather, agenda
       and highlight lines: now follow the list (and Cover is always large). ]]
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
        -- the old default showed "Amanhã: …" at night
        if st:readSetting("show_tomorrow") == nil then st:saveSetting("show_tomorrow", true) end
    end
    if st:readSetting("lock_template") == "reading" then st:saveSetting("lock_xray", true) end
    for _, k in ipairs({ "lock_calm", "lock_by_time", "lock_night_from", "lock_night_to", "lock_weather_line",
        "cover_full", "almanac_weather", "almanac_agenda", "almanac_quote" }) do
        st:delSetting(k)
    end
end

--[[ 6.6: - the Almanac's moon line became the season line (whoever had
       turned off the moon has the season off);
     - unlocking closes the sleep screen at once (new default): the old 8 s
       to tap an item made unlocking slow. Whoever chose
       another time (5 or 15 s) keeps it. ]]
function Dashboard.migrateOptions66(st)
    if st:readSetting("almanac_moon") == false then st:saveSetting("almanac_season", false) end
    st:delSetting("almanac_moon")
    if tonumber(st:readSetting("lock_tap_secs")) == 8 then st:delSetting("lock_tap_secs") end
    st:delSetting("lock_tpl_undo") -- the suggested combination left the menu
end
end
