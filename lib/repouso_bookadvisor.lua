--[[--
Next book suggestions for the Dashboard.

Sources (all optional and protected by pcall, to work across several
KOReader versions):
  * Reading history (readhistory)
  * Book status saved in the sidecar (.sdr): reading / complete / abandoned
  * Collections / Favorites (readcollection)
  * Metadata and covers from the Cover Browser cache (coverbrowser →
    bookinfomanager), the same cache SimpleUI uses for covers
  * Limited scan of the books folder

Suggestion order:
  1. Next volume of a series you read
  2. Another book by an author you read
  3. Unread books from your collections/favorites
  4. New in the library (most recent)
  5. Pick of the day (draw stable during the day)
]]

local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T = require("repouso_i18n").T

local BookAdvisor = {
    -- module-level cache: survives the FileManager <-> Reader switch
    _cache = nil,
    _cache_time = 0,
    _cache_key = nil,
}

local CACHE_TTL = 6 * 3600

local FALLBACK_EXT = {
    epub = true, pdf = true, mobi = true, azw = true, azw3 = true, fb2 = true,
    djvu = true, cbz = true, cbr = true, txt = true, docx = true, rtf = true,
    html = true, htm = true, kepub = true, prc = true, chm = true, doc = true,
}

-- "/a//b/" -> "/a/b": avoids the same book with two different paths
local function normPath(p)
    if type(p) ~= "string" then return p end
    p = p:gsub("/+", "/")
    if #p > 1 then p = p:gsub("/$", "") end
    return p
end
BookAdvisor.normPath = normPath

local function fileExists(path)
    return path and lfs.attributes(path, "mode") == "file"
end

local function lower(s)
    return s and s:lower() or nil
end

local function isBook(path)
    local ok, DocumentRegistry = pcall(require, "document/documentregistry")
    if ok and DocumentRegistry and DocumentRegistry.hasProvider then
        local ok2, has = pcall(DocumentRegistry.hasProvider, DocumentRegistry, path)
        if ok2 then return has end
    end
    local ext = path:match("%.([^%.]+)$")
    return ext and FALLBACK_EXT[ext:lower()] or false
end

--- Reading status: "new", "reading", "complete" or "abandoned".
function BookAdvisor.getStatus(file)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return "new" end
    if DocSettings.hasSidecarFile then
        local ok2, has = pcall(DocSettings.hasSidecarFile, DocSettings, file)
        if ok2 and not has then return "new" end
    end
    local ok3, ds = pcall(DocSettings.open, DocSettings, file)
    if not ok3 or not ds then return "new" end
    local summary = ds:readSetting("summary")
    local status = summary and summary.status
    if status == "complete" or status == "abandoned" or status == "reading" then
        return status
    end
    if ds:readSetting("percent_finished") or ds:readSetting("last_xpointer")
        or ds:readSetting("last_page") then
        return "reading"
    end
    return "new"
end

local function getBookInfoManager()
    local ok, BIM = pcall(require, "bookinfomanager")
    if ok and type(BIM) == "table" and BIM.getBookInfo then return BIM end
    return nil
end

local function titleFromFilename(file)
    local name = file:match("([^/]+)$") or file
    name = name:gsub("%.[^%.]+$", ""):gsub("_", " ")
    local author, title = name:match("^(.-)%s+%-%s+(.+)$")
    if author and title then return title, author end
    return name, nil
end

--- Basic metadata: title, authors (list), series, series_index, has_cover.
function BookAdvisor.getMeta(file)
    local meta = { file = file }
    local BIM = getBookInfoManager()
    if BIM then
        local ok, info = pcall(BIM.getBookInfo, BIM, file, false)
        if ok and info then
            meta.title = info.title
            if info.authors then
                meta.authors = {}
                for a in tostring(info.authors):gmatch("[^\n]+") do
                    table.insert(meta.authors, a)
                end
            end
            meta.series = info.series
            meta.series_index = tonumber(info.series_index)
            meta.has_cover = info.has_cover and not info.ignore_cover
        end
    end
    if not meta.title or meta.title == "" then
        local t, a = titleFromFilename(file)
        meta.title = t
        if not meta.authors and a then meta.authors = { a } end
    end
    meta.author_text = meta.authors and table.concat(meta.authors, ", ") or nil
    meta.series_text = BookAdvisor.seriesText(meta)
    return meta
end

-- Known size of each series (highest number seen or how many of its books are
-- in the library), updated on each suggestion computation.
BookAdvisor._series_total = {}

local function fmtIndex(i)
    return (tostring(i):gsub("%.0$", ""))
end

--- "3 de 5 · Série X" (or "nº 3 · Série X" without the total; nil outside a series).
function BookAdvisor.seriesText(meta)
    if type(meta) ~= "table" or type(meta.series) ~= "string" or meta.series == "" then return nil end
    local idx = tonumber(meta.series_index)
    if not idx or idx <= 0 or idx >= 10000 then return meta.series end
    local total = BookAdvisor._series_total[lower(meta.series)]
    if total and total > idx then
        return string.format("%s de %s · %s", fmtIndex(idx), fmtIndex(total), meta.series)
    end
    return string.format("nº %s · %s", fmtIndex(idx), meta.series)
end

--- Folder where Calibre (wireless) delivers books (nil if never used).
function BookAdvisor.calibreInbox()
    if not G_reader_settings or not G_reader_settings.readSetting then return nil end
    local ok, dir = pcall(G_reader_settings.readSetting, G_reader_settings, "inbox_dir")
    if ok and type(dir) == "string" and dir ~= "" and lfs.attributes(dir, "mode") == "directory" then
        return normPath(dir)
    end
    return nil
end

--- Cover (Blitbuffer) from the coverbrowser cache; the caller becomes the owner.
function BookAdvisor.getCover(file)
    local BIM = getBookInfoManager()
    if not BIM then return nil end
    local ok, info = pcall(BIM.getBookInfo, BIM, file, true)
    if ok and info and info.has_cover and info.cover_bb and not info.ignore_cover then
        return info.cover_bb
    end
    return nil
end

local function scanDir(root, max_files, max_depth)
    local found = {}
    local function walk(dir, depth)
        if #found >= max_files or depth > max_depth then return end
        local ok, iter, dir_obj = pcall(lfs.dir, dir)
        if not ok then return end
        for entry in iter, dir_obj do
            if #found >= max_files then break end
            if entry ~= "." and entry ~= ".." and entry:sub(1, 1) ~= "." then
                local path = dir .. "/" .. entry
                local mode = lfs.attributes(path, "mode")
                if mode == "directory" then
                    if not entry:match("%.sdr$") then walk(path, depth + 1) end
                elseif mode == "file" and isBook(path) then
                    table.insert(found, {
                        file = path,
                        mtime = lfs.attributes(path, "modification") or 0,
                    })
                end
            end
        end
    end
    walk(normPath(root), 0)
    return found
end

local function collectionFiles()
    local files = {}
    local ok, ReadCollection = pcall(require, "readcollection")
    if not ok or type(ReadCollection) ~= "table" then return files end
    if type(ReadCollection.coll) == "table" then
        -- new API (2024+): coll[name][file] = { file=, order= }
        for _, coll in pairs(ReadCollection.coll) do
            if type(coll) == "table" then
                for file in pairs(coll) do files[file] = true end
            end
        end
    elseif ReadCollection.prepareList then
        -- old API: only "favorites"
        local ok2, list = pcall(ReadCollection.prepareList, ReadCollection, "favorites")
        if ok2 and type(list) == "table" then
            for _, item in ipairs(list) do
                if item.file then files[item.file] = true end
            end
        end
    end
    return files
end

local function historyEntries(limit)
    local out = {}
    local ok, ReadHistory = pcall(require, "readhistory")
    if not ok or type(ReadHistory) ~= "table" or type(ReadHistory.hist) ~= "table" then
        return out
    end
    for _, item in ipairs(ReadHistory.hist) do
        if item.file and fileExists(item.file) then
            table.insert(out, { file = item.file, time = item.time or 0 })
            if #out >= limit then break end
        end
    end
    return out
end

--- History entries whose file still exists: { {file, time}, ... }.
BookAdvisor.history = historyEntries

--[[ Books finished in the month: opened this month (history) and marked as
     "finished" in the sidecar dated this month. Only looks at what was opened
     in the month, to avoid opening hundreds of sidecars on the Kindle. ]]
function BookAdvisor.finishedThisMonth(now, history)
    now = now or os.time()
    local t = os.date("*t", now)
    local month_start = os.time{ year = t.year, month = t.month, day = 1, hour = 0 }
    local ym = os.date("%Y-%m", now)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return {} end
    local out = {}
    for i, item in ipairs(history or historyEntries(200)) do
        if i > 200 then break end
        if (item.time or 0) >= month_start then
            local ok2, ds = pcall(DocSettings.open, DocSettings, item.file)
            local summary = ok2 and ds and ds:readSetting("summary")
            if type(summary) == "table" and summary.status == "complete"
                and tostring(summary.modified or ""):sub(1, 7) == ym then
                local okm, meta = pcall(BookAdvisor.getMeta, item.file)
                out[#out + 1] = okm and meta.title or (item.file:match("([^/]+)$") or item.file)
            end
        end
    end
    return out
end

--[[ Books finished in the year: opened this year (history, up to 400) and
     marked as "finished" dated this year. ]]
function BookAdvisor.finishedThisYear(now, history)
    now = now or os.time()
    local t = os.date("*t", now)
    local year_start = os.time{ year = t.year, month = 1, day = 1, hour = 0 }
    local y = os.date("%Y", now)
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return 0 end
    local n = 0
    for i, item in ipairs(history or historyEntries(400)) do
        if i > 400 then break end
        if (item.time or 0) >= year_start then
            local ok2, ds = pcall(DocSettings.open, DocSettings, item.file)
            local summary = ok2 and ds and ds:readSetting("summary")
            if type(summary) == "table" and summary.status == "complete"
                and tostring(summary.modified or ""):sub(1, 4) == y then
                n = n + 1
            end
        end
    end
    return n
end

-- Deterministic pseudo-random generator (does not touch global math.random).
local function dailyPick(list, salt)
    if #list == 0 then return nil end
    local t = os.date("*t")
    local seed = math.floor(os.time{ year = t.year, month = t.month, day = t.day, hour = 12 } / 86400) + (salt or 0)
    -- 7.32: the old product did not fit a double and lost its last bits: with an even
    -- number of passages, half or more never came up. This one is exact,
    -- and counts days one by one ("20261231" jumps at each month)
    seed = (seed * 48271) % 2147483647
    return list[(seed % #list) + 1]
end

--- Choice stable during the day (changes at midnight).
BookAdvisor.dailyPick = dailyPick

local function num(v) return type(v) == "number" and v or nil end

--[[--
Current book: the open document (if any) or the most recent one in history
still being read. Returns { file, title, author_text, percent (0..1), page,
pages, last_read } or nil.
]]
local function uiPosition(ui)
    local percent, page, pages
    local ok_t, total = pcall(function() return ui.document:getPageCount() end)
    local cur
    local ok1, c1 = pcall(function() return ui:getCurrentPage() end)
    if ok1 and num(c1) then
        cur = c1
    else
        local ok2, c2 = pcall(function() return ui.document:getCurrentPage() end)
        if ok2 and num(c2) then cur = c2 end
    end
    if ok_t and num(total) and total > 0 and cur then
        page, pages = cur, total
        percent = cur / total
    end
    -- 6.0.2: the percentage of KOReader's footer (the one that goes into
    -- percent_finished and SimpleUI shows): accounts for hidden flows
    local okf, fp = pcall(function() return ui.view.footer.percent_finished end)
    if okf and num(fp) and fp >= 0 and fp <= 1 then percent = fp end
    -- 6.0.2: reference pages (logical number, that of the printed book),
    -- like SimpleUI: only to show "p. X de Y"; percentage, time and
    -- chapter follow the screen pages (those the statistics count)
    local label, last_label
    pcall(function()
        local pm = ui.pagemap
        if pm and pm:wantsPageLabels() then
            label, last_label = pm:getCurrentPageLabel(true), pm:getLastPageLabel(true)
        end
    end)
    if type(label) ~= "string" or label == "" or type(last_label) ~= "string" or last_label == "" then
        label, last_label = nil, nil
    end
    return percent, page, pages, label, last_label
end

BookAdvisor.position = uiPosition

local function copyMeta(m)
    local c = {}
    for k, v in pairs(m) do c[k] = v end
    return c
end

function BookAdvisor.current(ui)
    -- 6.0: on lock, the current book prepared while the device is awake
    -- (no history, book settings or cover database); while reading,
    -- only the page comes from the reader (memory)
    local Safe = require("repouso_safe")
    local open_file = ui and ui.document and ui.document.file or false
    local memo = BookAdvisor._current_memo
    if Safe.locking and memo and memo.open_file == open_file then
        if not memo.meta then return nil end
        local m = copyMeta(memo.meta)
        if open_file then
            local percent, page, pages, label, last_label = uiPosition(ui)
            if percent then
                m.percent, m.page, m.pages = math.max(0, math.min(1, percent)), page, pages
                m.page_label, m.pages_label = label, last_label
            end
            m.last_read = os.time()
        end
        return m
    end
    Safe.lockMiss("livro atual")
    local meta = BookAdvisor._current(ui)
    BookAdvisor._current_memo = { open_file = open_file, meta = meta and copyMeta(meta) or false }
    return meta
end

function BookAdvisor._current(ui)
    local file, percent, page, pages, last_read, label, last_label
    if ui and ui.document and ui.document.file then
        file = ui.document.file
        last_read = os.time()
        percent, page, pages, label, last_label = uiPosition(ui)
        if not percent and ui.doc_settings then
            local ok3, pf = pcall(function() return ui.doc_settings:readSetting("percent_finished") end)
            if ok3 then percent = num(pf) end
        end
    else
        for _, h in ipairs(historyEntries(10)) do
            if BookAdvisor.getStatus(h.file) == "reading" then
                file, last_read = h.file, h.time
                break
            end
        end
        if not file then return nil end
        local ok, DocSettings = pcall(require, "docsettings")
        if ok then
            local ok2, ds = pcall(DocSettings.open, DocSettings, file)
            if ok2 and ds then
                percent = num(ds:readSetting("percent_finished"))
                pages = num(ds:readSetting("doc_pages"))
            end
        end
        -- 6.0.2: without doc_pages, the BookInfoManager pages (like SimpleUI)
        if not pages then
            local BIM = getBookInfoManager()
            local okb, info = pcall(function() return BIM and BIM:getBookInfo(file, false) end)
            if okb and type(info) == "table" and num(info.pages) and info.pages > 0 then pages = info.pages end
        end
        if percent and pages then page = math.max(1, math.floor(percent * pages + 0.5)) end
    end
    local meta = BookAdvisor.getMeta(file)
    meta.percent = percent and math.max(0, math.min(1, percent)) or nil
    meta.page, meta.pages, meta.last_read = page, pages, last_read
    meta.page_label, meta.pages_label = label, last_label
    return meta
end

--[[--
Computes suggestions.
opts = {
    home_dir = "/mnt/us/documents",
    count = 3,
    exclude = { [current_file] = true },
    max_scan = 400,
}
Returns a list of { file, title, author_text, reason, ... }.
]]
function BookAdvisor.suggest(opts)
    opts = opts or {}
    local count = opts.count or 3
    local key = table.concat({ opts.home_dir or "", count, opts.max_scan or 400,
        opts.source or "auto", table.concat(opts.tbr or {}, "\n") }, "|")
    local now = os.time()
    if BookAdvisor._cache and BookAdvisor._cache_key == key
        and require("repouso_safe").since(BookAdvisor._cache_time, now) < CACHE_TTL then
        return BookAdvisor._filter(BookAdvisor._cache, opts.exclude, count)
    end
    -- on the sleep screen the last computed list counts, even if old:
    -- scanning the books folder at lock time makes locking slow
    if opts.allow_stale and BookAdvisor._last and BookAdvisor._last_key == key then
        return BookAdvisor._filter(BookAdvisor._last, opts.exclude, count)
    end
    -- 5.3.1: on lock NEVER scan the folder (with a book open and little
    -- memory this froze the Kindle): the last list, even from another
    -- configuration, or none. The precompute on wake redoes the list.
    if opts.never_compute then
        BookAdvisor.missed = (BookAdvisor.missed or 0) + 1
        return BookAdvisor._last and BookAdvisor._filter(BookAdvisor._last, opts.exclude, count) or {}
    end

    local ok, result = pcall(BookAdvisor._compute, opts)
    if not ok then
        logger.warn("Repouso: falha ao calcular sugestões:", result)
        result = {}
    end
    BookAdvisor._cache = result
    BookAdvisor._cache_time = now
    BookAdvisor._cache_key = key
    BookAdvisor._last, BookAdvisor._last_key = result, key
    return BookAdvisor._filter(result, opts.exclude, count)
end

function BookAdvisor._filter(list, exclude, count)
    local out = {}
    for _, s in ipairs(list) do
        -- 6.0: on lock the list was already checked while the device was awake
        if not (exclude and (exclude[s.file] or exclude[normPath(s.file)]))
            and (require("repouso_safe").locking or fileExists(s.file)) then
            table.insert(out, s)
            if #out >= count then break end
        end
    end
    return out
end

--- Marks the suggestions as stale (the last list stays available for
--- `allow_stale` until the next computation).
function BookAdvisor.invalidate()
    BookAdvisor._cache = nil
    BookAdvisor._cache_time = 0
end

function BookAdvisor._compute(opts)
    -- computes a few more than requested, for the exclusion filter
    local want = (opts.count or 3) + 2
    local history = historyEntries(30)
    local opened = {}
    for _, h in ipairs(history) do opened[normPath(h.file)] = true end

    -- candidates: never opened files
    local candidates = {}
    local seen = {}
    local function addCandidate(file, mtime)
        file = normPath(file)
        if seen[file] or opened[file] then return end
        seen[file] = true
        if BookAdvisor.getStatus(file) ~= "new" then return end
        table.insert(candidates, { file = file, mtime = mtime or lfs.attributes(file, "modification") or 0 })
    end

    local in_collection = collectionFiles()
    for file in pairs(in_collection) do
        if fileExists(file) then addCandidate(file) end
    end
    if opts.home_dir and lfs.attributes(opts.home_dir, "mode") == "directory" then
        for _, f in ipairs(scanDir(opts.home_dir, opts.max_scan or 400, 4)) do
            addCandidate(f.file, f.mtime)
        end
    end

    -- candidate metadata
    for _, c in ipairs(candidates) do
        local m = BookAdvisor.getMeta(c.file)
        for k, v in pairs(m) do c[k] = v end
    end

    -- reader taste: series and authors read recently
    local read_series, read_authors = {}, {}
    for i, h in ipairs(history) do
        if i > 15 then break end
        local m = BookAdvisor.getMeta(h.file)
        local status = BookAdvisor.getStatus(h.file)
        if status ~= "abandoned" then
            if m.series and m.series ~= "" then
                local s = lower(m.series)
                local idx = m.series_index or 0
                if not read_series[s] or idx > read_series[s].index then
                    read_series[s] =
                        { index = idx, name = m.series, rank = (read_series[s] and read_series[s].rank) or i }
                end
            end
            for _, a in ipairs(m.authors or {}) do
                read_authors[lower(a)] = read_authors[lower(a)] or i
            end
        end
    end

    -- series size (what the library and history know)
    local known = {}
    local function know(m)
        if type(m.series) ~= "string" or m.series == "" then return end
        local s = lower(m.series)
        local k = known[s] or { n = 0, max = 0, files = {} }
        known[s] = k
        local f = normPath(m.file or "")
        if not k.files[f] then k.files[f] = true; k.n = k.n + 1 end
        local idx = tonumber(m.series_index)
        if idx and idx > k.max and idx < 10000 then k.max = idx end
    end
    for _, c in ipairs(candidates) do know(c) end
    for i, h in ipairs(history) do
        if i > 15 then break end
        know(BookAdvisor.getMeta(h.file))
    end
    local totals = {}
    for s, k in pairs(known) do totals[s] = math.max(k.n, math.floor(k.max)) end
    BookAdvisor._series_total = totals
    for _, c in ipairs(candidates) do c.series_text = BookAdvisor.seriesText(c) end

    local picked, out = {}, {}
    local function pick(c, reason)
        local key = normPath(c.file)
        if picked[key] or #out >= want then return end
        picked[key] = true
        c.reason = reason
        table.insert(out, c)
    end

    -- 0. "Quero ler" list (SimpleUI / collection), in list order
    if opts.source ~= "algo" then
        for _, tbr_file in ipairs(opts.tbr or {}) do
            local file = normPath(tbr_file)
            if fileExists(file) then
                local st = BookAdvisor.getStatus(file)
                if st ~= "complete" and st ~= "abandoned" then
                    local c = BookAdvisor.getMeta(file)
                    c.mtime = lfs.attributes(file, "modification") or 0
                    pick(c, T("Quero ler"))
                end
            end
        end
        if opts.source == "tbr" then return out end
    end

    -- 1. next volume of the series
    local series_best = {}
    for _, c in ipairs(candidates) do
        local s = lower(c.series)
        local r = s and read_series[s]
        if r then
            local idx = c.series_index or math.huge
            if idx > r.index then
                local best = series_best[s]
                if not best or idx < (best.series_index or math.huge) then
                    series_best[s] = c
                end
            end
        end
    end
    local nexts = {}
    for _, c in pairs(series_best) do nexts[#nexts + 1] = c end
    -- the most recently read series first (stable order)
    table.sort(nexts, function(a, b)
        local ra, rb = read_series[lower(a.series)], read_series[lower(b.series)]
        if (ra.rank or 99) ~= (rb.rank or 99) then return (ra.rank or 99) < (rb.rank or 99) end
        return tostring(a.file) < tostring(b.file)
    end)
    for _, c in ipairs(nexts) do
        pick(c, c.series_text and (T("Próximo da série") .. ": " .. c.series_text) or T("Próximo da série"))
    end

    -- 1b. arrived from Calibre (wireless) in the last 7 days
    local inbox = BookAdvisor.calibreInbox()
    if inbox then
        local now = os.time()
        local arrived = {}
        for _, c in ipairs(candidates) do
            if c.file:sub(1, #inbox + 1) == inbox .. "/" and (c.mtime or 0) > now - 7 * 86400
                and (c.mtime or 0) <= now + 86400 then
                arrived[#arrived + 1] = c
            end
        end
        table.sort(arrived, function(a, b) return a.mtime > b.mtime end)
        if arrived[1] then
            pick(arrived[1], #arrived >= 2 and string.format(T("Chegaram %d do Calibre"), #arrived)
                or T("Chegou do Calibre"))
        end
    end

    -- 2. same author (prioritizes most recently read authors)
    local by_author = {}
    for _, c in ipairs(candidates) do
        local best_rank
        for _, a in ipairs(c.authors or {}) do
            local rank = read_authors[lower(a)]
            if rank and (not best_rank or rank < best_rank) then best_rank = rank end
        end
        if best_rank then table.insert(by_author, { c = c, rank = best_rank }) end
    end
    table.sort(by_author, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.c.mtime > b.c.mtime
    end)
    for _, e in ipairs(by_author) do
        if #out >= 2 then break end -- does not let one author dominate the panel
        pick(e.c, T("Mesmo autor"))
    end

    -- 3. collections / favorites
    for _, c in ipairs(candidates) do
        if in_collection[c.file] then pick(c, T("Da sua coleção")) end
    end

    -- 4. new in the library
    local recent = {}
    for _, c in ipairs(candidates) do table.insert(recent, c) end
    table.sort(recent, function(a, b) return a.mtime > b.mtime end)
    if recent[1] then pick(recent[1], T("Novo na biblioteca")) end

    -- 5. pick of the day among the rest
    local rest = {}
    for _, c in ipairs(candidates) do
        if not picked[normPath(c.file)] then table.insert(rest, c) end
    end
    local salt = 0
    while #out < want and #rest > 0 do
        local c = dailyPick(rest, salt)
        pick(c, T("Escolha do dia"))
        for i, r in ipairs(rest) do
            if r == c then table.remove(rest, i) break end
        end
        salt = salt + 7
    end
    -- fills with the most recent ones, if still short
    for _, c in ipairs(recent) do pick(c, T("Novo na biblioteca")) end

    return out
end

return BookAdvisor
