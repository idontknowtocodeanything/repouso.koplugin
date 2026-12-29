--[[--
iCalendar (RFC 5545) parser for Repouso.

Supports:
  * VEVENT with DTSTART/DTEND/DURATION, SUMMARY, LOCATION, UID, STATUS
  * all-day dates (VALUE=DATE), "floating" times, UTC (Z suffix) and TZID
  * VTIMEZONE (STANDARD/DAYLIGHT with RRULE or RDATE) to convert TZID;
    without VTIMEZONE, uses a built-in table (Brazil, UTC, US, Europe) and,
    if the zone is unknown, the device time
  * RRULE: FREQ=DAILY/WEEKLY/MONTHLY/YEARLY, INTERVAL, COUNT, UNTIL, WKST,
    BYDAY (with ordinals: 2TU, -1FR), BYMONTHDAY (including negatives),
    BYMONTH, BYYEARDAY, BYSETPOS
  * RDATE, EXDATE and RECURRENCE-ID (extra, cancelled and changed occurrences)
  * X-WR-CALNAME (calendar name)

Date math uses civil calendar day numbers, without os.time, so as not to
suffer from daylight saving time. No KOReader dependencies: runs on
any Lua 5.1/LuaJIT.
]]

local IcsParser = {}

local DAY_SECS = 86400
local WEEKDAYS = { SU = 1, MO = 2, TU = 3, WE = 4, TH = 5, FR = 6, SA = 7 }
local floor = math.floor

---------------------------------------------------------------------------
-- Civil calendar (Howard Hinnant's algorithms)
---------------------------------------------------------------------------
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = floor(y / 400)
    local yoe = y - era * 400
    local mp = m > 2 and m - 3 or m + 9
    local doy = floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

local function civilFromDays(z)
    z = z + 719468
    local era = floor(z / 146097)
    local doe = z - era * 146097
    local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
    local mp = floor((5 * doy + 2) / 153)
    local d = doy - floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    if m <= 2 then y = y + 1 end
    return y, m, d
end

-- 1 = Sunday ... 7 = Saturday (like os.date("*t").wday). 1970-01-01 = Thursday.
local function weekday(dn)
    return (dn + 4) % 7 + 1
end

local function daysInMonth(y, m)
    if m == 12 then return 31 end
    return daysFromCivil(y, m + 1, 1) - daysFromCivil(y, m, 1)
end

IcsParser.daysFromCivil = daysFromCivil
IcsParser.civilFromDays = civilFromDays
IcsParser.weekday = weekday

-- Epoch of a device-local wall-clock time.
local function localEpoch(dn, secs)
    local y, m, d = civilFromDays(dn)
    local h = floor(secs / 3600)
    local mi = floor((secs % 3600) / 60)
    return os.time{ year = y, month = m, day = d, hour = h, min = mi, sec = secs % 60, isdst = nil }
end

---------------------------------------------------------------------------
-- Time zones
---------------------------------------------------------------------------
-- Zones without daylight saving time (fixed offset, in seconds).
local FIXED = {
    ["UTC"] = 0, ["GMT"] = 0, ["Etc/UTC"] = 0, ["Etc/GMT"] = 0, ["Z"] = 0,
    ["America/Sao_Paulo"] = -10800, ["America/Bahia"] = -10800,
    ["America/Fortaleza"] = -10800, ["America/Recife"] = -10800,
    ["America/Belem"] = -10800, ["America/Maceio"] = -10800,
    ["America/Araguaina"] = -10800, ["America/Santarem"] = -10800,
    ["America/Argentina/Buenos_Aires"] = -10800, ["America/Buenos_Aires"] = -10800,
    ["America/Montevideo"] = -10800,
    ["America/Manaus"] = -14400, ["America/Cuiaba"] = -14400,
    ["America/Campo_Grande"] = -14400, ["America/Porto_Velho"] = -14400,
    ["America/Boa_Vista"] = -14400, ["America/La_Paz"] = -14400,
    ["America/Rio_Branco"] = -18000, ["America/Eirunepe"] = -18000,
    ["America/Bogota"] = -18000, ["America/Lima"] = -18000,
    ["America/Noronha"] = -7200,
    ["Asia/Tokyo"] = 32400, ["Asia/Shanghai"] = 28800, ["Asia/Kolkata"] = 19800,
    -- Windows names (Outlook/Exchange)
    ["E. South America Standard Time"] = -10800,
    ["SA Eastern Standard Time"] = -10800,
    ["Central Brazilian Standard Time"] = -14400,
    ["SA Western Standard Time"] = -14400,
    ["UTC Standard Time"] = 0, ["Greenwich Standard Time"] = 0,
}

-- Zones with daylight saving time, current rules.
-- eu: last Sunday of March 01:00 UTC to last Sunday of October 01:00 UTC
-- us: 2nd Sunday of March 02:00 local to 1st Sunday of November 02:00 local
local DST = {
    ["Europe/Lisbon"] = { 0, "eu" }, ["Europe/London"] = { 0, "eu" },
    ["Europe/Dublin"] = { 0, "eu" },
    ["Europe/Madrid"] = { 3600, "eu" }, ["Europe/Paris"] = { 3600, "eu" },
    ["Europe/Berlin"] = { 3600, "eu" }, ["Europe/Rome"] = { 3600, "eu" },
    ["Europe/Amsterdam"] = { 3600, "eu" }, ["Europe/Brussels"] = { 3600, "eu" },
    ["Europe/Vienna"] = { 3600, "eu" }, ["Europe/Zurich"] = { 3600, "eu" },
    ["Europe/Stockholm"] = { 3600, "eu" }, ["Europe/Copenhagen"] = { 3600, "eu" },
    ["Europe/Oslo"] = { 3600, "eu" }, ["Europe/Prague"] = { 3600, "eu" },
    ["Europe/Warsaw"] = { 3600, "eu" }, ["Europe/Athens"] = { 7200, "eu" },
    ["America/New_York"] = { -18000, "us" }, ["America/Toronto"] = { -18000, "us" },
    ["America/Chicago"] = { -21600, "us" }, ["America/Denver"] = { -25200, "us" },
    ["America/Los_Angeles"] = { -28800, "us" },
    ["Eastern Standard Time"] = { -18000, "us" },
    ["Pacific Standard Time"] = { -28800, "us" },
    ["GMT Standard Time"] = { 0, "eu" }, -- Outlook's name for London and Lisbon
    ["W. Europe Standard Time"] = { 3600, "eu" },
    ["Romance Standard Time"] = { 3600, "eu" },
}

-- Day (civil number) of the nth weekday `wd` in the month (n<0 counts from the end).
local function nthWeekday(y, m, wd, n)
    if n > 0 then
        local first = daysFromCivil(y, m, 1)
        local delta = (wd - weekday(first)) % 7
        return first + delta + (n - 1) * 7
    else
        local last = daysFromCivil(y, m, daysInMonth(y, m))
        local delta = (weekday(last) - wd) % 7
        return last - delta + (n + 1) * 7
    end
end

-- Offset (s) of a built-in zone for a wall-clock time (dn, secs).
local function builtinOffset(tzid, dn, secs)
    if FIXED[tzid] then return FIXED[tzid] end
    local rule = DST[tzid]
    if not rule then return nil end
    local std, kind = rule[1], rule[2]
    local y = civilFromDays(dn)
    local wall = dn * DAY_SECS + secs
    local on, off
    if kind == "eu" then
        -- transitions at 01:00 UTC, converted to local wall clock
        on = nthWeekday(y, 3, 1, -1) * DAY_SECS + 3600 + std
        off = nthWeekday(y, 10, 1, -1) * DAY_SECS + 3600 + std + 3600
    else
        on = nthWeekday(y, 3, 1, 2) * DAY_SECS + 7200
        off = nthWeekday(y, 11, 1, 1) * DAY_SECS + 7200 + 3600
    end
    if wall >= on and wall < off then return std + 3600 end
    return std
end

local function parseOffset(v)
    if not v then return nil end
    local sign, h, m, s = v:match("^([%+%-])(%d%d)(%d%d)(%d*)")
    if not sign then return nil end
    local r = tonumber(h) * 3600 + tonumber(m) * 60 + (tonumber(s) or 0)
    return sign == "-" and -r or r
end

---------------------------------------------------------------------------
-- Date/time values
---------------------------------------------------------------------------
--[[
A parsed date/time is a table:
  dn    civil day number (wall clock)
  secs  seconds since midnight (0 on all-day dates)
  kind  "date" (all day), "utc", "tz" (with tzid) or "float" (local time)
  tzid  when kind == "tz"
]]
local function parseValue(value, params)
    if not value then return nil end
    params = params or {}
    local y, m, d = value:match("^%s*(%d%d%d%d)(%d%d)(%d%d)")
    if not y then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local H, M, S, z = value:match("T(%d%d)(%d%d)(%d%d)(Z?)")
    local dt = { dn = daysFromCivil(y, m, d), secs = 0 }
    if H == nil or (params.VALUE and params.VALUE:upper() == "DATE") then
        dt.kind = "date"
    else
        dt.secs = tonumber(H) * 3600 + tonumber(M) * 60 + tonumber(S)
        if z == "Z" then
            dt.kind = "utc"
        elseif params.TZID and params.TZID ~= "" then
            dt.kind = "tz"
            dt.tzid = params.TZID:gsub("^/", "")
        else
            dt.kind = "float"
        end
    end
    return dt
end

-- Offset of a parsed VTIMEZONE for a wall-clock time.
local expandRule -- defined below
local function vtimezoneOffset(tz, dn, secs)
    local wall = dn * DAY_SECS + secs
    local y = civilFromDays(dn)
    local best_t, best_off
    local earliest_t, earliest_from
    for _, sub in ipairs(tz) do
        local onsets = {}
        if sub.start then
            local s0 = sub.start.dn * DAY_SECS + sub.start.secs
            if not earliest_t or s0 < earliest_t then
                earliest_t, earliest_from = s0, sub.from or sub.to
            end
            if sub.rrule then
                local from_dn = daysFromCivil(y - 1, 1, 1)
                local to_dn = daysFromCivil(y, 12, 31)
                local untilFn
                local u = sub.rrule.until_raw and parseValue(sub.rrule.until_raw, {})
                if u then untilFn = function(odn) return odn > u.dn end end
                expandRule(sub.rrule, sub.start, from_dn, to_dn, function(odn)
                    table.insert(onsets, odn * DAY_SECS + sub.start.secs)
                end, 100, untilFn)
            else
                table.insert(onsets, s0)
            end
        end
        for _, r in ipairs(sub.rdates or {}) do
            table.insert(onsets, r.dn * DAY_SECS + r.secs)
        end
        for _, t in ipairs(onsets) do
            if t <= wall and (not best_t or t > best_t) then
                best_t, best_off = t, sub.to
            end
        end
    end
    if best_off then return best_off end
    return earliest_from
end

-- Converts a date/time to epoch. `zones` = the file's VTIMEZONEs.
local function toEpoch(dt, zones)
    if dt.kind == "utc" then
        return dt.dn * DAY_SECS + dt.secs
    elseif dt.kind == "tz" then
        local off
        local tz = zones and zones[dt.tzid]
        if tz then off = vtimezoneOffset(tz, dt.dn, dt.secs) end
        if not off then off = builtinOffset(dt.tzid, dt.dn, dt.secs) end
        if off then return dt.dn * DAY_SECS + dt.secs - off end
    end
    return localEpoch(dt.dn, dt.secs)
end

IcsParser.toEpoch = toEpoch
IcsParser.parseValue = parseValue

--- Compatibility: {time=<epoch>, all_day=<bool>}.
function IcsParser.parseDateTime(value, params)
    local dt = parseValue(value, params)
    if not dt then return nil end
    return { time = toEpoch(dt), all_day = dt.kind == "date" }
end

local function unescape(s)
    -- in one pass: "\\n" in the file is a backslash and an n, not a line break
    return (s:gsub("\\([nN,;\\])", function(c) return (c == "n" or c == "N") and "\n" or c end))
end

local function oneLine(s)
    -- 7.31: "%s*\n%s*" restarted at every space: 100 KB of spaces froze the Kindle
    return (s:gsub("%s+", function(w) return w:find("\n", 1, true) and " " or nil end))
end

local function parseDuration(v)
    if not v then return nil end
    local sign = 1
    if v:match("^%s*%-") then sign = -1 end
    local secs = 0
    local datepart = v:match("P([^T]*)") or ""
    local w = datepart:match("(%d+)W"); if w then secs = secs + tonumber(w) * 7 * DAY_SECS end
    local d = datepart:match("(%d+)D"); if d then secs = secs + tonumber(d) * DAY_SECS end
    local timepart = v:match("T(.*)$") or ""
    local h = timepart:match("(%d+)H"); if h then secs = secs + tonumber(h) * 3600 end
    local mi = timepart:match("(%d+)M"); if mi then secs = secs + tonumber(mi) * 60 end
    local s = timepart:match("(%d+)S"); if s then secs = secs + tonumber(s) end
    return sign * secs
end

-- Splits a line "NAME;P1=a;P2=b:value" into name, params, value.
local function splitLine(line)
    local in_quotes = false
    local colon
    for i = 1, #line do
        local c = line:sub(i, i)
        if c == '"' then in_quotes = not in_quotes
        elseif c == ":" and not in_quotes then colon = i break end
    end
    if not colon then return nil end
    local head, value = line:sub(1, colon - 1), line:sub(colon + 1)
    local name, rest = head:match("^([^;]+)(.*)$")
    if not name then return nil end
    local params = {}
    for k, v in rest:gmatch(";([^=;]+)=([^;]*)") do
        params[k:upper()] = v:gsub('"', "")
    end
    return name:upper(), params, value
end

local function intList(s, lo, hi)
    if not s then return nil end
    local list = {}
    for raw in s:gmatch("[%+%-]?%d+") do
        local n = tonumber(raw)
        if n and n ~= 0 and math.abs(n) >= lo and math.abs(n) <= hi then
            table.insert(list, n)
        end
    end
    return #list > 0 and list or nil
end

local function parseRRule(v)
    local r = {}
    for k, val in v:gmatch("([^;=]+)=([^;]+)") do r[k:upper()] = val end
    local freq = r.FREQ and r.FREQ:upper()
    if freq ~= "DAILY" and freq ~= "WEEKLY" and freq ~= "MONTHLY" and freq ~= "YEARLY" then
        return { unsupported = true, until_raw = r.UNTIL }
    end
    local rule = {
        freq = freq,
        interval = math.max(1, tonumber(r.INTERVAL) or 1),
        count = tonumber(r.COUNT),
        until_raw = r.UNTIL,
        wkst = WEEKDAYS[(r.WKST or "MO"):upper()] or 2,
        bymonth = intList(r.BYMONTH, 1, 12),
        bymonthday = intList(r.BYMONTHDAY, 1, 31),
        byyearday = intList(r.BYYEARDAY, 1, 366),
        bysetpos = intList(r.BYSETPOS, 1, 366),
    }
    -- BYWEEKNO, BYHOUR and the like are not supported: instead of generating wrong
    -- dates, the event shows only the first occurrence.
    if r.BYWEEKNO or r.BYHOUR or r.BYMINUTE or r.BYSECOND then
        rule.unsupported = true
        rule.clock = not r.BYWEEKNO and { r.BYHOUR, r.BYMINUTE, r.BYSECOND } or nil
    end
    if r.BYDAY then
        rule.byday = {}
        for sign, num, code in r.BYDAY:gmatch("([%+%-]?)(%d*)(%a%a)") do
            local wd = WEEKDAYS[code:upper()]
            if wd then
                local n = tonumber(num)
                if n and sign == "-" then n = -n end
                table.insert(rule.byday, { wd = wd, n = n })
            end
        end
        if #rule.byday == 0 then rule.byday = nil end
    end
    return rule
end

IcsParser.parseRRule = parseRRule

---------------------------------------------------------------------------
-- RRULE expansion (in civil day numbers)
---------------------------------------------------------------------------
local function contains(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

local function monthDayMatches(list, y, m, d)
    local dim = daysInMonth(y, m)
    for _, md in ipairs(list) do
        if md > 0 and md == d then return true end
        if md < 0 and dim + md + 1 == d then return true end
    end
    return false
end

local function weekdayMatches(byday, dn)
    local wd = weekday(dn)
    for _, b in ipairs(byday) do
        if b.wd == wd then return true end
    end
    return false
end

-- Days of the month matching BYDAY (with ordinals relative to the month).
local function monthByDay(byday, y, m)
    local out = {}
    local first = daysFromCivil(y, m, 1)
    local dim = daysInMonth(y, m)
    for _, b in ipairs(byday) do
        if b.n then
            local dn = nthWeekday(y, m, b.wd, b.n)
            if dn >= first and dn < first + dim then out[dn] = true end
        else
            local dn = first + (b.wd - weekday(first)) % 7
            while dn < first + dim do
                out[dn] = true
                dn = dn + 7
            end
        end
    end
    return out
end

-- Days of the year matching BYDAY (ordinals relative to the year).
local function yearByDay(byday, y)
    local out = {}
    local first = daysFromCivil(y, 1, 1)
    local last = daysFromCivil(y, 12, 31)
    for _, b in ipairs(byday) do
        if b.n then
            local dn
            if b.n > 0 then
                dn = first + (b.wd - weekday(first)) % 7 + (b.n - 1) * 7
            else
                dn = last - (weekday(last) - b.wd) % 7 + (b.n + 1) * 7
            end
            if dn >= first and dn <= last then out[dn] = true end
        else
            local dn = first + (b.wd - weekday(first)) % 7
            while dn <= last do out[dn] = true; dn = dn + 7 end
        end
    end
    return out
end

local function sortedKeys(set)
    local list = {}
    for k in pairs(set) do table.insert(list, k) end
    table.sort(list)
    return list
end

local function applySetPos(list, setpos)
    if not setpos then return list end
    local out, seen = {}, {}
    for _, p in ipairs(setpos) do
        local idx = p > 0 and p or #list + p + 1
        local v = list[idx]
        if v and not seen[v] then seen[v] = true; table.insert(out, v) end
    end
    table.sort(out)
    return out
end

-- Candidates of a month for MONTHLY/YEARLY rules.
local function monthCandidates(rule, y, m, start_d)
    local set = {}
    if rule.byday then
        set = monthByDay(rule.byday, y, m)
        if rule.bymonthday then
            for dn in pairs(set) do
                local _, _, d = civilFromDays(dn)
                if not monthDayMatches(rule.bymonthday, y, m, d) then set[dn] = nil end
            end
        end
    elseif rule.bymonthday then
        local dim = daysInMonth(y, m)
        for _, md in ipairs(rule.bymonthday) do
            local d = md > 0 and md or dim + md + 1
            if d >= 1 and d <= dim then set[daysFromCivil(y, m, d)] = true end
        end
    else
        if start_d <= daysInMonth(y, m) then set[daysFromCivil(y, m, start_d)] = true end
    end
    return set
end

-- Sorted list of days (dn) of period `p` (index from DTSTART).
local function periodDays(rule, start, p)
    local sy, sm, sd = civilFromDays(start.dn)
    local list
    if rule.freq == "DAILY" then
        local dn = start.dn + p * rule.interval
        local y, m, d = civilFromDays(dn)
        local ok = true
        if rule.bymonth and not contains(rule.bymonth, m) then ok = false end
        if ok and rule.bymonthday and not monthDayMatches(rule.bymonthday, y, m, d) then ok = false end
        if ok and rule.byday and not weekdayMatches(rule.byday, dn) then ok = false end
        list = ok and { dn } or {}
    elseif rule.freq == "WEEKLY" then
        -- week containing DTSTART, aligned to WKST
        local week0 = start.dn - (weekday(start.dn) - rule.wkst) % 7
        local ws = week0 + p * 7 * rule.interval
        list = {}
        for k = 0, 6 do
            local dn = ws + k
            local ok
            if rule.byday then ok = weekdayMatches(rule.byday, dn)
            else ok = weekday(dn) == weekday(start.dn) end
            if ok and rule.bymonth then
                local _, m = civilFromDays(dn)
                ok = contains(rule.bymonth, m)
            end
            if ok then table.insert(list, dn) end
        end
    elseif rule.freq == "MONTHLY" then
        local mi = (sm - 1) + p * rule.interval
        local y, m = sy + floor(mi / 12), mi % 12 + 1
        if rule.bymonth and not contains(rule.bymonth, m) then
            list = {}
        else
            list = sortedKeys(monthCandidates(rule, y, m, sd))
        end
    else -- YEARLY
        local y = sy + p * rule.interval
        local set = {}
        if rule.byyearday then
            local first = daysFromCivil(y, 1, 1)
            local ylen = daysFromCivil(y + 1, 1, 1) - first
            for _, yd in ipairs(rule.byyearday) do
                local idx = yd > 0 and yd - 1 or ylen + yd
                if idx >= 0 and idx < ylen then set[first + idx] = true end
            end
        elseif rule.byday and not rule.bymonth and not rule.bymonthday then
            set = yearByDay(rule.byday, y)
        else
            local months = rule.bymonth or { sm }
            for _, m in ipairs(months) do
                for dn in pairs(monthCandidates(rule, y, m, sd)) do set[dn] = true end
            end
        end
        list = sortedKeys(set)
    end
    return applySetPos(list, rule.bysetpos)
end

--[[
Walks the occurrences (in civil days) of `rule` from `start`,
calling `emit(dn)` for each up to `to_dn` (inclusive). The first
occurrence is always DTSTART (RFC 5545). `untilFn(dn)` says whether the day is past
UNTIL. `max_periods` limits the work on very old rules.
]]
expandRule = function(rule, start, from_dn, to_dn, emit, max_periods, untilFn)
    local count = rule.count or math.huge
    local produced = 1
    if not untilFn or not untilFn(start.dn) then
        emit(start.dn)
    else
        return
    end
    if produced >= count then return end
    -- without COUNT, can jump straight to near `from_dn`
    local p0 = 0
    if not rule.count and from_dn > start.dn then
        local step
        if rule.freq == "DAILY" then step = rule.interval
        elseif rule.freq == "WEEKLY" then step = 7 * rule.interval
        elseif rule.freq == "MONTHLY" then step = 31 * rule.interval
        else step = 366 * rule.interval end
        p0 = math.max(0, floor((from_dn - start.dn) / step) - 1)
    end
    max_periods = max_periods or 50000
    for p = p0, p0 + max_periods do
        local days = periodDays(rule, start, p)
        local stop = false
        for _, dn in ipairs(days) do
            if dn > start.dn then
                if dn > to_dn or (untilFn and untilFn(dn)) then stop = true break end
                produced = produced + 1
                emit(dn)
                if produced >= count then return end
            end
        end
        if stop then return end
        -- period already starts after `to_dn`
        if #days == 0 then
            local ref
            if rule.freq == "DAILY" then ref = start.dn + p * rule.interval
            elseif rule.freq == "WEEKLY" then ref = start.dn + (p * 7 - 6) * rule.interval
            elseif rule.freq == "MONTHLY" then ref = start.dn + (p - 1) * 28 * rule.interval
            else ref = start.dn + (p - 1) * 365 * rule.interval end
            if ref > to_dn then return end
        end
    end
end

IcsParser.expandRule = expandRule

---------------------------------------------------------------------------
-- File reading
---------------------------------------------------------------------------
--- Reads the text of an .ics. Returns (events, meta) — meta.name = X-WR-CALNAME.
function IcsParser.parse(text, calendar_name)
    local events, meta = {}, {}
    if not text or text == "" then return events, meta end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    -- "unfolding": lines starting with space/tab continue the previous one
    text = text:gsub("\n[ \t]", "")

    local zones = {}
    local stack = {}
    local ev, tz, sub
    for line in text:gmatch("[^\n]+") do
        local name, params, value = splitLine(line)
        if name == "BEGIN" then
            local comp = value:upper():gsub("%s", "")
            table.insert(stack, comp)
            if comp == "VEVENT" then
                ev = { exdates = {}, rdates = {}, calendar = calendar_name }
            elseif comp == "VTIMEZONE" then
                tz = {}
            elseif tz and (comp == "STANDARD" or comp == "DAYLIGHT") then
                sub = { rdates = {} }
            end
        elseif name == "END" then
            local comp = value:upper():gsub("%s", "")
            if comp == "VEVENT" and ev then
                if ev.start then table.insert(events, ev) end
                ev = nil
            elseif comp == "VTIMEZONE" and tz then
                if tz.id then zones[tz.id] = tz end
                tz = nil
            elseif (comp == "STANDARD" or comp == "DAYLIGHT") and sub and tz then
                table.insert(tz, sub)
                sub = nil
            end
            table.remove(stack)
        elseif name and sub then
            if name == "DTSTART" then sub.start = parseValue(value, {})
            elseif name == "TZOFFSETTO" then sub.to = parseOffset(value)
            elseif name == "TZOFFSETFROM" then sub.from = parseOffset(value)
            elseif name == "RRULE" then
                local r = parseRRule(value)
                if not r.unsupported then sub.rrule = r end
            elseif name == "RDATE" then
                for item in value:gmatch("[^,]+") do
                    local dt = parseValue(item, {})
                    if dt then table.insert(sub.rdates, dt) end
                end
            end
        elseif name and tz then
            if name == "TZID" then tz.id = value:gsub("^/", "") end
        elseif name and ev and stack[#stack] == "VEVENT" then
            if name == "SUMMARY" then
                ev.summary = oneLine(unescape(value))
            elseif name == "LOCATION" then
                ev.location = oneLine(unescape(value))
            elseif name == "DESCRIPTION" then
                ev.description = unescape(value)
            elseif name == "UID" then
                ev.uid = value
            elseif name == "DTSTART" then
                ev.start = parseValue(value, params)
            elseif name == "DTEND" then
                ev.finish = parseValue(value, params)
            elseif name == "DURATION" then
                ev.duration = parseDuration(value)
            elseif name == "RRULE" then
                ev.rrule = parseRRule(value)
            elseif name == "RDATE" then
                for item in value:gmatch("[^,]+") do
                    local dt = parseValue(item, params)
                    if dt then table.insert(ev.rdates, dt) end
                end
            elseif name == "EXDATE" then
                for item in value:gmatch("[^,]+") do
                    local dt = parseValue(item, params)
                    if dt then table.insert(ev.exdates, dt) end
                end
            elseif name == "RECURRENCE-ID" then
                ev.recurrence_id = parseValue(value, params)
            elseif name == "STATUS" then
                ev.status = value:upper()
            elseif name == "ATTENDEE" then
                -- who declined the invite (to hide those the owner declined)
                local ps = params.PARTSTAT
                local mail = value:match("^[Mm][Aa][Ii][Ll][Tt][Oo]:(.+)$")
                if mail and ps and ps:upper() == "DECLINED" then
                    ev.declined_by = ev.declined_by or {}
                    ev.declined_by[mail:lower():gsub("%s", "")] = true
                end
            end
        elseif name == "X-WR-CALNAME" and #stack == 1 then
            meta.name = oneLine(unescape(value))
        end
    end
    -- calendar owner: in Google, the primary calendar has the email as its name
    local owner = meta.name and meta.name:lower():match("^%s*([^@%s]+@[^@%s]+%.[^@%s]+)%s*$")
    meta.owner = owner
    -- converts everything to epoch now that the file's zones are known
    for _, e in ipairs(events) do
        e.zones = zones
        if owner and e.declined_by and e.declined_by[owner] then e.declined = true end
        e.declined_by = nil
        local exset = {}
        for _, x in ipairs(e.exdates) do
            if x.kind == "date" or e.start.kind == "date" then
                exset["d" .. x.dn] = true
            else
                -- date outside what the device represents: no time, no exception
                local t = toEpoch(x, zones)
                if t then exset[t] = true end
            end
        end
        e.exdates = exset
        if e.recurrence_id then
            e.recurrence_epoch = e.start.kind == "date" and ("d" .. e.recurrence_id.dn)
                or toEpoch(e.recurrence_id, zones)
        end
    end
    meta.zones = zones
    -- recurrences the plugin cannot expand (BYWEEKNO, hourly...): the
    -- event appears only on the first date; the diagnostics count how many
    local unsupported = 0
    for _, e in ipairs(events) do
        -- 7.32: BYHOUR=9;BYMINUTE=0 on a 9:00 event only repeats what DTSTART says
        local at = e.rrule and e.rrule.clock
        if at and e.start.kind ~= "date" then
            local secs, same = e.start.secs, true
            for i, v in pairs({ floor(secs / 3600), floor(secs / 60) % 60, secs % 60 }) do
                if at[i] and tonumber(at[i]) ~= v then same = false end
            end
            if same then e.rrule.unsupported = nil end
        end
        if e.rrule and e.rrule.unsupported then unsupported = unsupported + 1 end
    end
    meta.unsupported = unsupported
    return events, meta
end

---------------------------------------------------------------------------
-- Occurrences
---------------------------------------------------------------------------
local function occurrenceKey(ev, dt)
    if ev.start.kind == "date" then return "d" .. dt.dn end
    return toEpoch(dt, ev.zones)
end

-- Event duration: days (all day) or seconds.
local function eventLength(ev)
    local zones = ev.zones
    if ev.start.kind == "date" then
        if ev.finish then return math.max(1, ev.finish.dn - ev.start.dn), true end
        if ev.duration then return math.max(1, floor(ev.duration / DAY_SECS + 0.5)), true end
        return 1, true
    end
    if ev.finish then
        return math.max(0, toEpoch(ev.finish, zones) - toEpoch(ev.start, zones)), false
    end
    return ev.duration or 0, false
end

local function expand(ev, from, to, out, overridden)
    local zones = ev.zones
    local all_day = ev.start.kind == "date"
    local length = eventLength(ev)
    local function emitAt(dt)
        local key = occurrenceKey(ev, dt)
        if ev.exdates[key] or ev.exdates["d" .. dt.dn] then return end -- also an EXDATE with only the date
        if overridden and overridden[key] then return end
        local s, f
        if all_day then
            s = localEpoch(dt.dn, 0)
            f = localEpoch(dt.dn + length, 0)
        else
            s = toEpoch(dt, zones)
            f = s + length
        end
        if math.max(f, s + 1) > from and s <= to then
            table.insert(out, {
                summary = ev.summary or "(sem título)",
                location = ev.location,
                description = ev.description,
                calendar = ev.calendar,
                uid = ev.uid,
                start = s,
                finish = f,
                all_day = all_day,
                declined = ev.declined,
            })
        end
    end

    -- extra dates (RDATE) count with or without RRULE
    for _, r in ipairs(ev.rdates) do
        emitAt({
            dn = r.dn,
            secs = all_day and 0 or r.secs,
            kind = r.kind == "date" and ev.start.kind or r.kind,
            tzid = r.tzid or ev.start.tzid,
        })
    end

    local rule = ev.rrule
    if not rule or rule.unsupported then
        emitAt(ev.start)
        return
    end

    -- window in civil days (with 2 days' slack because of time zones)
    local fy, fm, fd = os.date("*t", from).year, os.date("*t", from).month, os.date("*t", from).day
    local from_dn = daysFromCivil(fy, fm, fd) - (all_day and length or math.ceil(length / DAY_SECS)) - 2
    local td = os.date("*t", to)
    local to_dn = daysFromCivil(td.year, td.month, td.day) + 2

    local untilFn
    if rule.until_raw then
        local u = parseValue(rule.until_raw, {})
        if u then
            if all_day or u.kind == "date" then
                untilFn = function(dn) return dn > u.dn end
            else
                if u.kind == "float" then
                    u.kind, u.tzid = ev.start.kind, ev.start.tzid
                end
                local limit = toEpoch(u, zones)
                untilFn = function(dn)
                    return toEpoch(
                        { dn = dn, secs = ev.start.secs, kind = ev.start.kind, tzid = ev.start.tzid },
                        zones
                    ) > limit
                end
            end
        end
    end

    expandRule(rule, ev.start, from_dn, to_dn, function(dn)
        if dn >= from_dn then
            emitAt({ dn = dn, secs = ev.start.secs, kind = ev.start.kind, tzid = ev.start.tzid })
        end
    end, nil, untilFn)
end

--[[--
Removes from the list single events that ended before `before`.
With years of history (Google export), this frees memory and makes
the daily expansion much shorter. Always kept: recurring events, those
with extra dates (RDATE) and changed instances (RECURRENCE-ID), which may
hide a future occurrence.
]]
function IcsParser.dropPast(events, before)
    local out = {}
    local far = before + 400 * 366 * DAY_SECS
    for _, ev in ipairs(events) do
        local keep = true
        if not ev.recurrence_id and not (ev.rrule and not ev.rrule.unsupported)
            and #(ev.rdates or {}) == 0 and ev.start then
            local tmp = {}
            local ok = pcall(expand, ev, before, far, tmp, nil)
            keep = not ok or #tmp > 0
        end
        if keep then out[#out + 1] = ev end
    end
    return out
end

--- Expands a list of raw events into occurrences in [from, to].
function IcsParser.occurrences(events, from, to)
    local out = {}
    -- RECURRENCE-ID: changed instances replace the original occurrence
    local overrides = {}
    for _, ev in ipairs(events) do
        if ev.recurrence_epoch and ev.uid then
            overrides[ev.uid] = overrides[ev.uid] or {}
            overrides[ev.uid][ev.recurrence_epoch] = true
        end
    end
    for _, ev in ipairs(events) do
        if ev.status ~= "CANCELLED" then
            local ov = (not ev.recurrence_id and ev.uid) and overrides[ev.uid] or nil
            local ok, err = pcall(expand, ev, from, to, out, ov)
            if not ok and IcsParser.debug then print("expand:", err) end
        end
    end
    table.sort(out, function(a, b)
        if a.start ~= b.start then return a.start < b.start end
        if a.all_day ~= b.all_day then return a.all_day end
        return (a.summary or "") < (b.summary or "")
    end)
    -- removes exact duplicates (the same event in two calendars)
    local dedup, seen = {}, {}
    for _, o in ipairs(out) do
        local k = (o.uid or o.summary) .. "@" .. o.start
        if not seen[k] then seen[k] = true; table.insert(dedup, o) end
    end
    return dedup
end

return IcsParser
