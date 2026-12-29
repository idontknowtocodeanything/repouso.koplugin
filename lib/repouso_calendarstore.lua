--[[--
Loads .ics calendars from a local folder and from URLs (downloaded to cache).

Default folder: <koreader>/repouso/   (on the Kindle: /mnt/us/koreader/repouso/)
  * any *.ics file placed there is read
  * URLs (https://, http://, webcal://, caldav https://) are downloaded to repouso/.cache/
]]

local HttpClient = require("repouso_http")
local CalDav = require("repouso_caldav")
local IcsParser = require("repouso_icsparser")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local CalendarStore = {
    _events = nil,      -- raw events already parsed
    _signature = nil,   -- detects changes in files
}

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

-- 7.34: a calendar cut on the way (servers that do not say the size) has no END:VCALENDAR
local function whole(data)
    local tail = data:sub(-400):gsub("[%s%z\239\187\191]+$", ""):upper()
    return tail:sub(-13) == "END:VCALENDAR"
end

local function writeFile(path, data)
    return require("repouso_safe").writeFile(path, data) -- atomic: never leaves a truncated .ics
end

local function mkdirp(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local parent = path:match("^(.*)/[^/]+/?$")
    if parent and parent ~= "" then mkdirp(parent) end
    return lfs.mkdir(path)
end

function CalendarStore.cacheDir(dir)
    return dir .. "/.cache"
end

function CalendarStore.cacheFileFor(dir, url)
    -- stable name from the URL (simple hash, no dependencies)
    local h = 5381
    for i = 1, #url do
        h = (h * 33 + url:byte(i)) % 4294967296
    end
    return string.format("%s/url_%08x.ics", CalendarStore.cacheDir(dir), h)
end

--[[ Cache cleanup: deletes copies of calendars whose URLs left the list
     (and unchanged for 7 days, to be safe) and .tmp files forgotten for
     more than 1 hour. Returns (files deleted, bytes freed). ]]
function CalendarStore.trimCache(dir, urls, now)
    now = now or os.time()
    local cache = CalendarStore.cacheDir(dir)
    if lfs.attributes(cache, "mode") ~= "directory" then return 0, 0 end
    local keep = {}
    for _, u in ipairs(urls or {}) do keep[CalendarStore.cacheFileFor(dir, u):match("[^/]+$")] = true end
    local victims = {}
    for entry in lfs.dir(cache) do
        local path = cache .. "/" .. entry
        local attr = lfs.attributes(path)
        if attr and attr.mode == "file" then
            local age = now - (attr.modification or now)
            if
                (
                    (entry:match("^url_%x+%.ics$") or entry:match("^url_%x+%.ics%.meta$"))
                    and not keep[entry:gsub("%.meta$", "")]
                    and age > 7 * 86400
                ) or (entry:match("%.tmp$") and age > 3600)
                or entry:match("^jogo_%w+_%x+%.%w+$") -- 7.31: the images of the game catalog, which was removed
            then
                victims[#victims + 1] = { path = path, size = attr.size or 0 }
            end
        end
    end
    local n, bytes = 0, 0
    for _, v in ipairs(victims) do
        if os.remove(v.path) then n, bytes = n + 1, bytes + v.size end
    end
    return n, bytes
end

--- Cache size: (bytes, files).
function CalendarStore.cacheSize(dir)
    local cache = CalendarStore.cacheDir(dir)
    if lfs.attributes(cache, "mode") ~= "directory" then return 0, 0 end
    local bytes, n = 0, 0
    for entry in lfs.dir(cache) do
        local attr = lfs.attributes(cache .. "/" .. entry)
        if attr and attr.mode == "file" then bytes, n = bytes + (attr.size or 0), n + 1 end
    end
    return bytes, n
end

--- URLs listed in <dir>/calendarios.txt (one per line; # = comment).
--- Makes it easy to paste long URLs (e.g. Google's secret address) via USB.
--- Labels: "Trabalho | https://..." or a comment "# Trabalho" right above the URL.
--- Returns (url_list, labels[url]).
local urls_memo = {}
local function readFileUrls(path)
    local urls, labels = {}, {}
    local f = io.open(path, "rb")
    if not f then return urls, labels end
    local pending
    for raw in f:lines() do
        local line = raw:gsub("^\239\187\191", ""):gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line == "" then
            pending = nil
        elseif line:sub(1, 1) == "#" then
            local c = line:gsub("^#+%s*", "")
            -- only short comments become labels (not instruction sentences)
            if c ~= "" and #c <= 24 and not c:find("://", 1, true) then pending = c else pending = nil end
        else
            local label, url = line:match("^(.-)%s*|%s*(.-)$")
            if not url or url == "" then label, url = nil, line end
            if label == "" then label = nil end
            local cd = CalDav.normalize(url)
            if cd then url = cd end
            if url:match("^https?://") or url:match("^webcal://") or CalDav.isCalDav(url) then
                table.insert(urls, url)
                labels[url] = label or pending
            end
            pending = nil
        end
    end
    f:close()
    return urls, labels
end

-- copies: the receiver can modify them without spoiling the memory
local function copyUrls()
    local urls, labels = {}, {}
    for i, u in ipairs(urls_memo.urls or {}) do urls[i] = u end
    for k, v in pairs(urls_memo.labels or {}) do labels[k] = v end
    return urls, labels
end

-- The file is read every minute by the panel: only reread when it changes.
function CalendarStore.fileUrls(dir)
    local path = dir .. "/calendarios.txt"
    -- 6.0: on the lock, the last read
    local Safe = require("repouso_safe")
    if not (Safe.locking and urls_memo.path == path and Safe.unchanged(path, urls_memo.gen)) then
        Safe.lockMiss("lista de calendários")
        local gen = Safe.gen
        local a = lfs.attributes(path)
        if not a then urls_memo = { path = path, gen = gen, urls = {}, labels = {} }; return {}, {} end
        local sig = path .. ":" .. tostring(a.modification) .. ":" .. tostring(a.size)
        if urls_memo.sig ~= sig then
            local urls, labels = readFileUrls(path)
            urls_memo = { path = path, sig = sig, urls = urls, labels = labels }
        end
        urls_memo.path, urls_memo.gen = path, gen
    end
    return copyUrls()
end

--- Short, safe name of a URL for messages (without the secret path).
function CalendarStore.describeUrl(url, labels)
    if labels and labels[url] then return labels[url] end
    local host = (url:match("^[%a%+]+://([^/?#]+)") or "?"):gsub("^.*@", "") -- without user:password@
    return host .. "/…"
end

function CalendarStore.ensureDir(dir)
    mkdirp(dir)
    mkdirp(CalendarStore.cacheDir(dir))
end

-- List of {path, name} of all .ics to read.
local function sources(dir, urls, labels)
    local list = {}
    if lfs.attributes(dir, "mode") == "directory" then
        for entry in lfs.dir(dir) do
            if entry:lower():match("%.ics$") and entry:sub(1, 1) ~= "." then
                table.insert(list, { path = dir .. "/" .. entry, file_name = (entry:gsub("%.[iI][cC][sS]$", "")) })
            end
        end
    end
    for _, url in ipairs(urls or {}) do
        local path = CalendarStore.cacheFileFor(dir, url)
        if lfs.attributes(path, "mode") == "file" then
            table.insert(list, { path = path, label = labels and labels[url], url = true,
                name = (labels and labels[url]) or nil })
        end
    end
    table.sort(list, function(a, b) return a.path < b.path end)
    return list
end

--- Occurrences between any two instants (e.g. week view).
local memo = {}
local function memoized(key, fn)
    key = tostring(CalendarStore._signature) .. "#" .. key
    local hit = memo[key]
    if not hit then
        hit = fn()
        local n = 0
        for _ in pairs(memo) do n = n + 1 end
        if n > 12 then memo = {} end -- day change, another range
        memo[key] = hit
    end
    -- shallow copy: the receiver can reorder/remove without spoiling the memory
    local copy = {}
    for i, v in ipairs(hit) do copy[i] = v end
    return copy
end

function CalendarStore.between(dir, urls, from, to, labels)
    CalendarStore.upcoming(dir, urls, 0, from, labels)
    return memoized("between:" .. from .. ":" .. to, function()
        return IcsParser.occurrences(CalendarStore._events or {}, from, to)
    end)
end

local function sourceKey(dir, urls)
    return tostring(dir) .. "\n" .. table.concat(urls or {}, "\n")
end

--- 6.0: on the lock, events already read for these sources will do.
local function trusted(dir, urls)
    local Safe = require("repouso_safe")
    if not (Safe.locking and CalendarStore._events ~= nil and CalendarStore._source_key == sourceKey(dir, urls)) then
        return false
    end
    -- a calendar downloaded here after the read: read again
    for _, url in ipairs(urls or {}) do
        if not Safe.unchanged(CalendarStore.cacheFileFor(dir, url), CalendarStore._source_gen) then return false end
    end
    return true
end

function CalendarStore.hasSources(dir, urls)
    if trusted(dir, urls) then return (CalendarStore._source_count or 0) > 0 end
    return #sources(dir, urls) > 0
end

--- 7.32: the last second of "N days ahead": today plus N whole days, for timed and all-day alike.
function CalendarStore.horizon(now, days)
    local d = os.date("*t", now or os.time())
    return os.time{ year = d.year, month = d.month, day = d.day + (tonumber(days) or 7) + 1, hour = 0 } - 1
end

--- Occurrences between now (start of day) and N days ahead.
function CalendarStore.upcoming(dir, urls, days_ahead, now, labels)
    if trusted(dir, urls) then return CalendarStore._occurrences(days_ahead, now) end
    local Safe = require("repouso_safe")
    Safe.lockMiss("calendários")
    local gen = Safe.gen
    local list = sources(dir, urls, labels)
    local sig = {}
    for _, s in ipairs(list) do
        local a = lfs.attributes(s.path) or {}
        table.insert(sig, s.path .. ":" .. tostring(a.modification) .. ":" .. tostring(a.size))
    end
    for _, s in ipairs(list) do table.insert(sig, tostring(s.name)) end
    sig = table.concat(sig, "|")
    if sig ~= CalendarStore._signature or not CalendarStore._events then
        local events, names = {}, {}
        local unsupported, partial, told = 0, {}, {}
        local today = os.date("%Y%m%d", now or os.time())
        for _, s in ipairs(list) do
            local ok, parsed, meta = pcall(IcsParser.parse, readFile(s.path))
            if ok then
                unsupported = unsupported + ((meta and meta.unsupported) or 0)
                -- label: the one in calendarios.txt, else X-WR-CALNAME, else the file
                local name = s.name or (meta and meta.name) or s.file_name or "Calendário"
                names[name] = true
                for _, ev in ipairs(parsed) do
                    ev.calendar = name
                    -- 7.32: by name, those that may still repeat (the Agenda window says so)
                    local r = ev.rrule
                    if r and r.unsupported and ev.status ~= "CANCELLED" and not told[ev.summary or ""]
                        and not (r.until_raw and r.until_raw:sub(1, 8) < today) then
                        told[ev.summary or ""] = true
                        partial[#partial + 1] = ev.summary or "(sem título)"
                    end
                    table.insert(events, ev)
                end
            else
                logger.warn("Repouso: erro ao ler", s.path, parsed)
            end
        end
        local n = 0
        for _ in pairs(names) do n = n + 1 end
        -- only what can still appear: single events already past are dropped
        local okp, kept = pcall(IcsParser.dropPast, events, (now or os.time()) - 2 * 86400)
        if okp then events = kept end
        CalendarStore._events = events
        CalendarStore._signature = sig
        CalendarStore.calendar_count = n
        CalendarStore.unsupported_count, CalendarStore.partial_repeats = unsupported, partial
    end
    CalendarStore._source_key, CalendarStore._source_gen = sourceKey(dir, urls), gen
    CalendarStore._source_count = #list
    return CalendarStore._occurrences(days_ahead, now)
end

--- Occurrences of the events already read, from today up to `days_ahead` days.
function CalendarStore._occurrences(days_ahead, now)
    now = now or os.time()
    local d = os.date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    d.isdst = nil
    -- from now on: finished events disappear, ongoing ones stay
    -- expand the whole day once and filter what has ended at each call
    local day_start = os.time(d)
    local to = CalendarStore.horizon(now, days_ahead)
    local all = memoized("upcoming:" .. day_start .. ":" .. to, function()
        return IcsParser.occurrences(CalendarStore._events, day_start, to)
    end)
    local out = {}
    for _, o in ipairs(all) do
        -- same criterion as the parser: ends after now
        if math.max(o.finish or o.start, o.start + 1) > now then
            out[#out + 1] = o
        end
    end
    return out
end

function CalendarStore.invalidate()
    memo = {}
    CalendarStore._events = nil
    CalendarStore._signature = nil
    CalendarStore._source_key, CalendarStore._source_count = nil, nil
    CalendarStore.calendar_count = nil
end

---------------------------------------------------------------------------
-- Download
---------------------------------------------------------------------------
--- Downloads all URLs. Returns (successes, error_list).
function CalendarStore.downloadAll(dir, urls, labels)
    CalendarStore.ensureDir(dir)
    local okc, errors, wrote = 0, {}, false
    for _, url in ipairs(urls or {}) do
        local real = url:gsub("^webcal://", "https://")
        local ok, data, err, headers, meta
        if CalDav.isCalDav(url) then
            -- CalDAV: user and password from Cloud storage; only a date window
            local srv = CalDav.findServer(url, (CalendarStore.cloudServers or function()
                return require("repouso_mindwtr").cloudServers() end)())
            if not srv then
                ok, data, err =
                    true, nil, "cadastre este servidor no Armazenamento em nuvem do KOReader (usuário e senha)"
            else
                local now = os.time()
                ok, data, err = pcall(CalDav.fetch, url, srv, now - 14 * 86400, now + 400 * 86400)
            end
        else
            -- 7.1: with the calendar already stored, ask only if it changed (304 = same)
            local cache = CalendarStore.cacheFileFor(dir, url)
            -- (one stored cut by an older version is asked for again, whole)
            local have = lfs.attributes(cache, "mode") == "file" and whole(readFile(cache) or "")
            local hdr = have and HttpClient.conditionalHeaders(HttpClient.readValidators(cache .. ".meta")) or nil
            local code
            ok, data, err, code, headers = pcall(HttpClient.get, real, "text/calendar, */*", nil, hdr)
            if ok and code == 304 and have then
                CalendarStore.unchanged = (CalendarStore.unchanged or 0) + 1
                okc = okc + 1
                goto continue
            end
            meta = cache .. ".meta"
        end
        local calendar = ok and data and data:find("BEGIN:VCALENDAR", 1, true)
        if calendar and not whole(data) then
            calendar, data, err = false, nil, "closed" -- as when the connection drops midway: the good file stays
        end
        if calendar then
            -- 7.32: servers without ETag/Last-Modified send the whole file every
            -- time: identical to the stored copy, same as a 304 (no write, no reparse)
            local path = CalendarStore.cacheFileFor(dir, url)
            local same = readFile(path) == data
            if same then CalendarStore.unchanged = (CalendarStore.unchanged or 0) + 1 end
            if same or writeFile(path, data) then
                okc = okc + 1
                wrote = wrote or not same
                -- only after the calendar is on disk: otherwise a 304 would keep the old one forever
                if meta then pcall(HttpClient.writeValidators, meta, HttpClient.validatorsOf(headers)) end
            else
                table.insert(errors, CalendarStore.describeUrl(url, labels) .. ": não foi possível gravar o cache")
            end
        else
            local msg = (not ok and tostring(data)) or err or "resposta não é um calendário"
            -- don't show/log the whole URL: it is secret
            table.insert(errors, CalendarStore.describeUrl(url, labels) .. ": " .. msg)
            logger.warn("Repouso: falha ao baixar", CalendarStore.describeUrl(url, labels), msg)
        end
        ::continue::
    end
    if wrote then CalendarStore.invalidate() end
    return okc, errors
end

function CalendarStore.removeCache(dir, url)
    os.remove(CalendarStore.cacheFileFor(dir, url))
    CalendarStore.invalidate()
end

return CalendarStore
