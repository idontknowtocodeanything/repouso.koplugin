--[[--
Extra data of the Repouso screen:
  * Stats      — time read today, day streak and time left in the current
                 book, from the database of KOReader's Statistics plugin
  * Highlight  — one highlighted passage a day, taken from books in the history

Everything is optional and fault tolerant: without the database, highlights or dates,
the function returns nil and the section does not appear.
]]

local logger = require("logger")
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local DAY = 86400

local function startOfDay(t)
    local d = os.date("*t", t or os.time())
    d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
    return os.time(d)
end

local function dayKey(t) return os.date("%Y-%m-%d", t or os.time()) end

---------------------------------------------------------------------------
-- Reading statistics
---------------------------------------------------------------------------
local Stats = { _cache = nil, _cache_key = nil, _books = {} }

function Stats.dbPath()
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok then return nil end
    return DataStorage:getSettingsDir() .. "/statistics.sqlite3"
end

local function openDb(path)
    path = path or Stats.dbPath()
    if not path then return nil end
    local f = io.open(path, "rb")
    if not f then return nil end
    f:close()
    local ok, SQ3 = pcall(require, "lua-ljsqlite3/init")
    if not ok or type(SQ3) ~= "table" then return nil end
    local ok2, conn = pcall(SQ3.open, path, "ro")
    if not ok2 or not conn then
        ok2, conn = pcall(SQ3.open, path)
    end
    if ok2 and conn then return conn end
    return nil
end

local function n(v)
    v = tonumber(v)
    return v or 0
end

-- Streak of consecutive days with reading, from today (or yesterday, if
-- there was no reading today yet). `days` = set { ["AAAA-MM-DD"] = true }.
function Stats.streak(days, now)
    now = now or os.time()
    local t = startOfDay(now) + 12 * 3600 -- noon avoids DST edges
    if not days[dayKey(t)] then t = t - DAY end
    local count = 0
    while days[dayKey(t)] do
        count = count + 1
        t = t - DAY
    end
    return count
end

--- 6.0.2: the Statistics plugin's time limit per page ("maximum time
--- per page"; 120 s when unchanged), the same SimpleUI uses.
function Stats.maxSecPerPage()
    local s = G_reader_settings and G_reader_settings.readSetting and G_reader_settings:readSetting("statistics")
    local v = type(s) == "table" and tonumber(s.max_sec)
    return (v and v > 0) and v or 120
end

--- Time left as in SimpleUI: average per page (with the per-page
--- limit) × book pages × remaining fraction. Without the database average, the
--- open book's from the Statistics plugin. nil if there is not enough.
local function leftFrom(b, opts)
    local pages = tonumber(opts.pages)
    local percent = tonumber(opts.percent)
    if not percent and tonumber(opts.page) and pages and pages > 0 then percent = opts.page / pages end
    if not (pages and pages > 0 and percent) then return nil end
    local avg = b and tonumber(b.avg_time)
    if not (avg and avg > 0) then avg = tonumber(opts.live_avg) end
    if not (avg and avg > 0) then return nil end
    local secs = math.floor(avg * pages * (1 - math.max(0, math.min(1, percent))))
    -- 6.0.3: also the average per page used (to explain the calculation)
    if secs > 0 then return secs, avg end
    return nil
end

--- 6.0.2: "frozen" days of SimpleUI's streak (the feature that protects
--- the streak on a day without reading), so the streak matches in both.
--- Read only: uses the loaded SimpleUI or reads its settings
--- file, writing nothing. Empty without SimpleUI or in "real days only" mode.
function Stats.simpleUIFrozen()
    local SF = package.loaded["infra/stats/sui_stats_streak"]
    if type(SF) == "table" and type(SF.getFrozenDatesInRange) == "function" then
        local ok, list = pcall(SF.getFrozenDatesInRange, nil, nil)
        if ok and type(list) == "table" then return list end
    end
    local out = {}
    pcall(function()
        local DataStorage = require("datastorage")
        local path = DataStorage:getSettingsDir() .. "/simpleui/sui_settings.lua"
        local f = io.open(path, "rb")
        if not f then return end
        f:close()
        local st = require("luasettings"):open(path)
        if st:readSetting("simpleui_streak_mode") == "real" then return end
        for _, d in ipairs(type(st:readSetting("simpleui_streak_frozen_dates")) == "table"
                and st:readSetting("simpleui_streak_frozen_dates") or {}) do
            if type(d) == "string" and d:match("^%d%d%d%d%-%d%d%-%d%d$") then out[#out + 1] = d end
        end
    end)
    return out
end

--- 7.28: a result with the book also serves whoever did not ask for the book.
local function withoutBook(c)
    local res = {}
    for key, v in pairs(c) do res[key] = v end
    res.left_secs, res.book_days, res.book_secs, res.page_secs = nil, nil, nil, nil
    return res
end

--- Only what is already in memory (no database). nil if nothing was computed today.
function Stats.fromCache(opts, day)
    local c = Stats._cache
    local k = Stats._cache_key
    if not c or type(k) ~= "string" or k:sub(1, #day + 1) ~= day .. "|" then return nil end
    local res = withoutBook(c)
    if opts.md5 then
        local md5 = tostring(opts.md5):gsub("[^%x]", "")
        local b = Stats._books and Stats._books[md5]
        res.left_secs, res.page_secs = leftFrom(b, opts)
        res.book_days, res.book_secs = b and b.days, b and b.secs
    end
    res.from_cache = true
    return res
end

--- 7.28: seconds read in the 7 days and the time of the count, if read from the database
--- less than 10 min ago (nil: Stats.week is needed).
function Stats.weekTotal(now)
    local c, at = Stats._cache, Stats._cache_at
    if not Stats._cache_key or type(c) ~= "table" or type(c.week_secs) ~= "table" or not at or Stats._cache_db then return nil end
    if now < at or now - at >= 600 or dayKey(now) ~= dayKey(at) then return nil end
    local total = 0
    for _, secs in ipairs(c.week_secs) do total = total + secs end
    return total, at
end

--- 6.0.2: the book's seconds per page as in SimpleUI: the sum of each
--- page's time (at most `cap` per page) divided by the pages read, in
--- KOReader's page_stat view (pages in the book's current count). nil without
--- reading of the book.
function Stats.bookAvgTime(conn, md5, cap)
    md5 = tostring(md5 or ""):gsub("[^%x]", "")
    if md5 == "" then return nil end
    local id = tonumber(conn:rowexec(string.format("SELECT id FROM book WHERE md5 = '%s'", md5)))
    if not id then return nil end
    local function q(tbl)
        local pages, capped, days, secs = conn:rowexec(string.format(
            "SELECT count(*), sum(min(dur, %d)), count(DISTINCT date(first, 'unixepoch', 'localtime')), sum(dur)"
            .. " FROM (SELECT page, sum(duration) AS dur, min(start_time) AS first FROM %s"
            .. " WHERE id_book = %d GROUP BY page)", math.floor(cap or 120), tbl, id))
        return tonumber(pages) or 0, tonumber(capped) or 0, tonumber(days) or 0, tonumber(secs) or 0
    end
    -- old databases without the view: pages as they were recorded
    local ok, pages, capped, days, secs = pcall(q, "page_stat")
    if not ok then pages, capped, days, secs = q("page_stat_data") end
    -- days and time read in the book, like SimpleUI's ("12 days", "8 h read")
    local extra = { days = days, secs = secs }
    if pages > 0 and capped > 0 then return capped / pages, extra end
    return nil, extra
end

--[[--
Reads the statistics. `md5` (optional) = current book's partial_md5_checksum,
`page`/`pages` to estimate the time left.
Returns { today_secs, streak, left_secs } or nil.
]]
function Stats.get(opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local day = dayKey(now)
    local key = table.concat({ day, math.floor(now / 600), tostring(opts.md5), tostring(opts.page),
        tostring(opts.percent), tostring(opts.cards) }, "|")
    if Stats._cache_key == key then return Stats._cache end
    -- 7.28: same hour, now with the book: the non-book part is good (without opening the database)
    local base = table.concat({ day, math.floor(now / 600), tostring(opts.cards) }, "|")
    if not opts.md5 and Stats._cache and Stats._cache_key and Stats._cache_base == base and Stats._cache_db == opts.db_path then
        return withoutBook(Stats._cache)
    end
    -- 5.4.2: lock with a book open: does NOT open the database (the statistics
    -- plugin and others write to it on lock). Uses the day's last
    -- result, computed with the device awake, and redoes only the "~ left"
    -- for the current page with the book total already stored.
    if opts.cache_only then
        local r = Stats.fromCache(opts, day)
        if not r then require("repouso_safe").lockMiss("estatísticas") end
        return r
    end
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    -- What changes only once a day (days with reading, sum of the previous
    -- 2 weeks) and each book's total are kept: at lock there remains
    -- one short query (today's time), instead of scanning 400 days.
    if not Stats._day or Stats._day.key ~= day or Stats._day.db ~= opts.db_path then
        Stats._day, Stats._books = nil, {}
    end
    local res = {}
    local ok, err = pcall(function()
        local today = startOfDay(now)
        res.today_secs = n(conn:rowexec(string.format(
            "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d", today)))
        local d = Stats._day
        if not d then
            -- 6.0.2: like SimpleUI: the whole history, only records with
            -- reading time, plus its streak's frozen days
            local rows = conn:exec(string.format(
                "SELECT DISTINCT date(start_time, 'unixepoch', 'localtime') FROM page_stat_data"
                .. " WHERE duration > 0 AND start_time < %d", today))
            local days = {}
            if rows and rows[1] then
                for _, dd in ipairs(rows[1]) do days[tostring(dd)] = true end
            end
            local before = n(conn:rowexec(string.format(
                "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
                today - 14 * DAY, today)))
            local before7 = n(conn:rowexec(string.format(
                "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
                today - 6 * DAY, today)))
            -- 5.7: minutes of each of the previous 6 days (the bars of the
            -- Reading screen): one query per day, never at lock
            local prev = {}
            local first = today - 6 * DAY
            local wrows = conn:exec(string.format(
                "SELECT date(start_time, 'unixepoch', 'localtime'), sum(duration) FROM page_stat_data"
                .. " WHERE start_time >= %d AND start_time < %d GROUP BY 1", first, today))
            local by_day = {}
            if wrows and wrows[1] then
                for i, dd in ipairs(wrows[1]) do by_day[tostring(dd)] = n(wrows[2] and wrows[2][i]) end
            end
            for i = 0, 5 do prev[#prev + 1] = by_day[dayKey(first + i * DAY + 12 * 3600)] or 0 end
            d = { key = day, db = opts.db_path, days = days, before = before, before7 = before7, prev = prev }
            Stats._day = d
        end
        local days = {}
        for k in pairs(d.days) do days[k] = true end
        if res.today_secs > 0 then days[day] = true end
        -- SimpleUI's frozen days: read every time (it spends one over
        -- the day), from its memory or file, never at lock
        local frozen = {}
        local okf, fl = pcall(Stats.simpleUIFrozen)
        for _, k in ipairs(okf and fl or {}) do
            if not days[k] then days[k] = true; frozen[k] = true end
        end
        Stats._frozen = frozen
        res.streak = Stats.streak(days, now)
        -- panel cards: today's pages, average of the last 7 days (today
        -- included) and which of these 7 days had reading (the last is today)
        -- (pages only on the panel: at lock there remains a single query)
        if opts.cards then
            -- 6.0.2: like SimpleUI, only pages with reading time
            res.today_pages = n(conn:rowexec(string.format(
                "SELECT count(*) FROM (SELECT DISTINCT id_book, page FROM page_stat_data"
                .. " WHERE start_time >= %d AND duration > 0)", today)))
        end
        res.avg7_secs = math.floor(((d.before7 or 0) + res.today_secs) / 7)
        -- 5.7: seconds of each of the last 7 days (the last is today)
        if type(d.prev) == "table" and #d.prev == 6 then
            res.week_secs = {}
            for i = 1, 6 do res.week_secs[i] = d.prev[i] end
            res.week_secs[7] = res.today_secs
        end
        res.week_days, res.week_frozen = {}, {}
        for i = 6, 0, -1 do
            local k = dayKey(today + 12 * 3600 - i * DAY)
            local fz = frozen[k] == true
            res.week_days[#res.week_days + 1] = days[k] == true and not fz
            res.week_frozen[#res.week_frozen + 1] = fz
        end
        -- pace: daily average of the last 2 weeks (Daily average card)
        res.avg_daily_secs = math.floor((d.before + res.today_secs) / 14)
        if opts.md5 and opts.pages then
            local md5 = tostring(opts.md5):gsub("[^%x]", "")
            local b = Stats._books[md5]
            local cap = Stats.maxSecPerPage()
            if not b or now - b.at > 1800 or b.cap ~= cap then
                local avg, extra = Stats.bookAvgTime(conn, md5, cap)
                b = { at = now, cap = cap, avg_time = avg, days = extra and extra.days, secs = extra and extra.secs }
                Stats._books[md5] = b
            end
            res.left_secs, res.page_secs = leftFrom(b, opts)
            res.book_days, res.book_secs = b.days, b.secs
        end
    end)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("Repouso: estatísticas:", err)
        return nil
    end
    Stats._cache, Stats._cache_key = res, key
    Stats._cache_base, Stats._cache_db, Stats._cache_at = base, opts.db_path, now
    return res
end

--- Minutes read on each of the last 7 days (the last is today):
--- { days = { { day = epoch, secs = n }, ... }, total, best } or nil.
function Stats.week(opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    local res
    local ok, err = pcall(function()
        local first = startOfDay(now) - 6 * DAY
        local rows = conn:exec(string.format(
            "SELECT date(start_time, 'unixepoch', 'localtime'), sum(duration) FROM page_stat_data"
            .. " WHERE start_time >= %d GROUP BY 1", first))
        local by_day = {}
        if rows and rows[1] then
            for i, d in ipairs(rows[1]) do by_day[tostring(d)] = n(rows[2] and rows[2][i]) end
        end
        res = { days = {}, total = 0, best = 0 }
        for i = 0, 6 do
            local t = startOfDay(first + i * DAY + 12 * 3600)
            local secs = by_day[dayKey(t)] or 0
            res.days[#res.days + 1] = { day = t, secs = secs }
            res.total = res.total + secs
            if secs > res.best then res.best = secs end
        end
    end)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("Repouso: semana de leitura:", err)
        return nil
    end
    return res
end

--- Today's reading, book by book: { total, pages, first, last,
--- books = { { title, authors, secs, pages }, ... } } (the 8 with most time) or nil.
function Stats.today(opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    local res
    local ok, err = pcall(function()
        local today = startOfDay(now)
        local rows = conn:exec(string.format(
            "SELECT b.title, b.authors, sum(p.duration), count(DISTINCT CASE WHEN p.duration > 0 THEN p.page END),"
            .. " min(p.start_time), max(p.start_time + p.duration)"
            .. " FROM page_stat_data p JOIN book b ON b.id = p.id_book WHERE p.start_time >= %d"
            .. " GROUP BY p.id_book ORDER BY 3 DESC", today))
        res = { total = 0, pages = 0, books = {} }
        local list = rows and rows[1] or {}
        for i = 1, #list do
            local secs, pages = n(rows[3] and rows[3][i]), n(rows[4] and rows[4][i])
            local first, last = n(rows[5] and rows[5][i]), n(rows[6] and rows[6][i])
            res.total, res.pages = res.total + secs, res.pages + pages
            if first > 0 and (not res.first or first < res.first) then res.first = first end
            if last > 0 and (not res.last or last > res.last) then res.last = last end
            if #res.books < 8 then
                local title = tostring(list[i] or "")
                res.books[#res.books + 1] = { title = title ~= "" and title or "?",
                    authors = rows[2] and rows[2][i] and tostring(rows[2][i]) or nil, secs = secs, pages = pages }
            end
        end
    end)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("Repouso: leitura de hoje:", err)
        return nil
    end
    return res
end

--- Streak: current, the longest in history and the days with reading
--- (set { ["AAAA-MM-DD"] = true }), from what Stats.get already read. nil without data.
function Stats.streaks(now)
    now = now or os.time()
    local d = Stats._day
    if not d or not d.days then return nil end
    local days, frozen = {}, {}
    for k in pairs(d.days) do days[k] = true end
    if Stats._cache and (Stats._cache.today_secs or 0) > 0 then days[dayKey(now)] = true end
    for k in pairs(Stats._frozen or {}) do
        if not days[k] then days[k] = true; frozen[k] = true end
    end
    -- 6.0.2: the longest of all history (SimpleUI's frozen days included)
    local list = {}
    for k in pairs(days) do list[#list + 1] = k end
    table.sort(list)
    local best, run, prev = 0, 0, nil
    for _, k in ipairs(list) do
        local y, mo, dd = k:match("^(%d+)-(%d+)-(%d+)$")
        local back = y
            and dayKey(os.time { year = tonumber(y), month = tonumber(mo), day = tonumber(dd), hour = 12 } - DAY)
        if prev and back == prev then
            run = run + 1
        else
            run = 1
        end
        if run > best then best = run end
        prev = k
    end
    local last30 = 0
    for i = 0, 29 do
        local k = dayKey(startOfDay(now) + 12 * 3600 - i * DAY)
        if days[k] and not frozen[k] then last30 = last30 + 1 end
    end
    return { current = Stats.streak(days, now), best = best, last30 = last30, days = days, frozen = frozen }
end
Stats.dayKey = dayKey

--- How much is left for the daily goal: "faltam 12 min para a meta",
--- "falta 1 min para a meta", "meta de 30 min cumprida"; nil without a goal.
--- `short` = without "para a meta" (fits on a card).
function Stats.goalLeft(today_secs, goal_min, short)
    goal_min = tonumber(goal_min) or 0
    if goal_min <= 0 then return nil end
    local left = goal_min * 60 - math.floor(today_secs or 0)
    if left <= 0 then
        return short and T("meta cumprida") or string.format(T("meta de %d min cumprida"), goal_min)
    end
    local mins = math.ceil(left / 60)
    local txt
    if mins >= 60 then
        txt = string.format(T("faltam %s"), Stats.formatDuration(mins * 60))
    elseif mins == 1 then
        txt = T("falta 1 min")
    else
        txt = string.format(T("faltam %d min"), mins)
    end
    return short and txt or (txt .. T(" para a meta"))
end

--- "1 h 25 min", "40 min", "< 1 min".
function Stats.formatDuration(secs)
    secs = math.floor(secs or 0)
    if secs < 60 then return "< 1 min" end
    local h = math.floor(secs / 3600)
    local m = math.floor((secs % 3600) / 60)
    if h == 0 then return string.format("%d min", m) end
    if m == 0 or h >= 10 then return string.format("%d h", h) end
    return string.format("%d h %02d", h, m)
end

---------------------------------------------------------------------------
-- Highlighted passage of the day
---------------------------------------------------------------------------
local Highlight = { _day = nil, _value = nil }

local function cleanText(t)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #t < 25 or #t > 320 then return nil end
    return t
end

--- Highlighted texts stored in a book's .sdr.
function Highlight.fromDocSettings(ds)
    local out = {}
    local ann = ds:readSetting("annotations")
    if type(ann) == "table" then
        for _, a in ipairs(ann) do
            -- annotations with `pos0` are highlights; the others are bookmarks
            if type(a) == "table" and (a.pos0 or a.drawer) then
                local t = cleanText(a.text)
                if t then table.insert(out, t) end
            end
        end
    end
    if #out == 0 then
        local hl = ds:readSetting("highlight")
        if type(hl) == "table" then
            for _, page in pairs(hl) do
                if type(page) == "table" then
                    for _, h in ipairs(page) do
                        local t = type(h) == "table" and cleanText(h.text)
                        if t then table.insert(out, t) end
                    end
                end
            end
        end
    end
    return out
end

--[[--
Picks the passage of the day among the books in the history.
`history` = { {file=...}, ... }, `getMeta(file)` → { title, author_text }.
Returns { text, title, author } or nil. Cached until midnight.
]]
--- `opts` (5.3): only_file = only that book's highlights (if none: all
--- recent ones); skip = how many "another highlight" were already asked today.
function Highlight.today(history, getMeta, dailyPick, force, opts)
    opts = opts or {}
    local today = dayKey() .. "|" .. tostring(opts.only_file or "") .. "|" .. tostring(tonumber(opts.skip) or 0)
        .. (opts.rotate and "|r" or "")
    if not force and Highlight._day == today then return Highlight._value end
    -- 5.3.1: at lock only what is already ready. Looking for highlights opens
    -- up to 25 book settings files: with a book open (low
    -- memory) this delayed or froze the lock. Uses the last highlight
    -- chosen; the precompute on wake chooses today's.
    if opts.cached_only then
        Highlight.missed = (Highlight.missed or 0) + 1
        return Highlight._value
    end
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return nil end
    local pool = {}
    for i, h in ipairs(history or {}) do
        if i > 25 then break end
        local okd, ds = pcall(DocSettings.open, DocSettings, h.file)
        if okd and ds then
            local okh, texts = pcall(Highlight.fromDocSettings, ds)
            if okh then
                for _, t in ipairs(texts) do table.insert(pool, { text = t, file = h.file }) end
            end
            if ds.close then pcall(ds.close, ds) end
        end
    end
    if opts.only_file then
        local mine = {}
        for _, p in ipairs(pool) do if p.file == opts.only_file then mine[#mine + 1] = p end end
        if #mine > 0 then pool = mine end
    end
    local pick = dailyPick(pool, 7)
    local skip = tonumber(opts.skip) or 0
    if pick and skip > 0 and #pool > 1 then
        local at = 1
        for i, p in ipairs(pool) do if p == pick then at = i break end end
        pick = pool[((at - 1 + skip) % #pool) + 1]
    end
    local value
    if pick then
        local meta = getMeta and getMeta(pick.file) or {}
        value = { text = pick.text, title = meta.title, author = meta.author_text, file = pick.file }
    end
    Highlight._day, Highlight._value = today, value
    -- 6.2: with rotation on, the day's list stays ready in memory (up to
    -- 60 passages, with title and author) to swap highlights without opening books
    Highlight._pool, Highlight._rot = nil, 0
    if opts.rotate and value and #pool > 1 then
        local keep, metas = {}, {}
        local start = 1
        for i, p in ipairs(pool) do
            if p == pick then start = i end
        end
        for k = 0, math.min(#pool, 60) - 1 do
            local p = pool[((start - 1 + k) % #pool) + 1]
            if not metas[p.file] then
                local okm, m = pcall(function() return getMeta and getMeta(p.file) or {} end)
                metas[p.file] = okm and type(m) == "table" and m or {}
            end
            local m = metas[p.file]
            keep[#keep + 1] = { text = p.text, title = m.title, author = m.author_text, file = p.file }
        end
        Highlight._pool = keep
    end
    return value
end

--- 6.2: rotation. The next passage of the day's list (the first is the day's).
--- Memory only, no disk: without the list, or on another day, nothing changes.
function Highlight.advance(now)
    local pool = Highlight._pool
    if type(pool) ~= "table" or #pool < 2 or not Highlight._day then return Highlight._value end
    -- the list is from another day: the precompute chooses today's passage
    if Highlight._day:sub(1, #dayKey(now)) ~= dayKey(now) then return Highlight._value end
    Highlight._rot = ((Highlight._rot or 0) + 1) % #pool
    local p = pool[Highlight._rot + 1]
    Highlight._value = { text = p.text, title = p.title, author = p.author, file = p.file }
    return Highlight._value
end

function Highlight.invalidate() Highlight._day = nil; Highlight._pool = nil end

--[[ 6.6.6: a book's last highlight (for the space beside the cover).
`annotations` is KOReader's list (the in-memory one, with the book open, or the
.sdr one); the most recent by date counts (`datetime_updated` or `datetime`,
"AAAA-MM-DD HH:MM:SS"), or the last in the list if none has a date.
Returns { text, page } or nil. ]]
function Highlight.latest(annotations, legacy)
    local best, best_dt
    local function consider(a, any)
        if type(a) ~= "table" or not (any or a.pos0 or a.drawer) or type(a.text) ~= "string" then return end
        local t = a.text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
        if #t < 3 then return end
        local dt = type(a.datetime_updated) == "string" and a.datetime_updated
            or type(a.datetime) == "string" and a.datetime or ""
        if not best or dt >= best_dt then
            best, best_dt = { text = t, page = tonumber(a.pageno) or tonumber(a.page) }, dt
        end
    end
    for _, a in ipairs(type(annotations) == "table" and annotations or {}) do consider(a) end
    if not best and type(legacy) == "table" then
        for _, page in pairs(legacy) do
            if type(page) == "table" then for _, h in ipairs(page) do
                consider(h, true)
            end end
        end
    end
    if best and #best.text > 1200 then best.text = best.text:sub(1, 1200):gsub("[\192-\255][\128-\191]*$", "") end
    return best
end

--- The book's last highlight stored in the .sdr (without the book open).
function Highlight.latestOfFile(file)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok or type(file) ~= "string" then return nil end
    local okd, ds = pcall(DocSettings.open, DocSettings, file)
    if not okd or not ds then return nil end
    local okh, best = pcall(function()
        return Highlight.latest(ds:readSetting("annotations"), ds:readSetting("highlight"))
    end)
    if ds.close then pcall(ds.close, ds) end
    return okh and best or nil
end

---------------------------------------------------------------------------
-- Agenda: day summary, reminder and "today only" filter
---------------------------------------------------------------------------
local Agenda = {}

--- Today's events not yet over.
function Agenda.today(events, now)
    now = now or os.time()
    local d = os.date("*t", now)
    local tomorrow = os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 }
    local out = {}
    for _, e in ipairs(events or {}) do
        if e.start < tomorrow and math.max(e.finish or e.start, e.start + 1) > now then
            out[#out + 1] = e
        end
    end
    return out
end

--- "3 events today · next 14:00 Meeting" (nil without events today) and the appointment it refers to.
function Agenda.todayLine(events, now)
    now = now or os.time()
    local list = Agenda.today(events, now)
    if #list == 0 then return nil end
    local count = #list == 1 and T("1 evento hoje") or string.format(T("%d eventos hoje"), #list)
    local nxt
    for _, e in ipairs(list) do
        if not e.all_day and e.start >= now then nxt = e break end
    end
    if not nxt then
        for _, e in ipairs(list) do
            if not e.all_day then
                local left = (e.finish or 0) - now
                local ends = ""
                if left > 0 and left <= 3600 then
                    ends = string.format(T(" (termina em %d min)"), math.max(1, math.ceil(left / 60)))
                elseif left > 3600 then
                    ends = T(" (até ") .. os.date("%H:%M", e.finish) .. ")"
                end
                return string.format(T("%s · agora: %s%s"), count, e.summary or "", ends), e
            end
        end
        return count .. T(" (dia todo)"), list[1]
    end
    return string.format(T("%s · próximo %s %s"), count, os.date("%H:%M", nxt.start), nxt.summary or ""), nxt
end

--- Reminder of a timed event that starts within `minutes` minutes.
function Agenda.reminder(events, now, minutes)
    now = now or os.time()
    minutes = tonumber(minutes) or 15
    if minutes <= 0 then return nil end
    for _, e in ipairs(events or {}) do
        if not e.all_day and e.start >= now and e.start - now <= minutes * 60 then
            local m = math.max(1, math.ceil((e.start - now) / 60))
            local txt = string.format(T("Em %d min · %s"), m, e.summary or "")
            if e.location and e.location ~= "" then txt = txt .. " · " .. e.location end
            return txt, e
        end
    end
    return nil
end

return { Stats = Stats, Highlight = Highlight, Agenda = Agenda }
