--[[--
News (RSS/Atom): headlines from the chosen feed groups.

The feed list comes from the RSS Reader plugin (rssreader_local_defaults.lua,
its local feeds), so there are not two lists; without it, from
repouso/feeds.txt. Downloads only with Wi-Fi already on (or on the user's
"refresh") and keeps headlines in repouso/.cache/news.txt: the news
window works without internet.
]]

local lfs = require("libs/libkoreader-lfs")
local HttpClient = require("repouso_http")
local Safe = require("repouso_safe")

local RSS = {}

RSS.PER_FEED = 6          -- headlines kept per feed
RSS.MAX_ITEMS = 300       -- in total (with those kept from previous days)
RSS.MAX_BYTES = 600 * 1024 -- from each response, at most
RSS.STALE_SECS = 3 * 3600 -- automatic update at most every 3 h
RSS.keep_days = 3         -- headlines that left the feed are kept for this many days
RSS.MAX_BODY = 40 * 1024  -- full text of a news item, at most
RSS.FULL_ENOUGH = 1500    -- feed text of this size already counts as full
RSS.MAX_PAGE = 300 * 1024 -- of a news item's page, at most (to find the text)
RSS.MAX_FIGURES = 6        -- 7.4: pictures per item (only the address; the image stays in memory)
RSS.MAX_FIGURE_BYTES = 1536 * 1024 -- a picture larger than this is not downloaded
-- 7.1: automatic cleanup (idea from QuickRSS and E-Ink Feeder, see the README)
RSS.per_feed_max = 20     -- at most, per feed (the newest)
RSS.max_age_days = 14     -- news dated older than this is removed (0 = never)
RSS.KEEP_MIN = 3          -- the 3 newest of each feed stay, even if old

---------------------------------------------------------------------------
-- Feed list
---------------------------------------------------------------------------
local function dataDir()
    local ok, DataStorage = pcall(require, "datastorage")
    if ok and DataStorage and DataStorage.getDataDir then
        local okd, d = pcall(DataStorage.getDataDir, DataStorage)
        if okd then return d end
    end
    return "."
end

local function isFile(p) return p and lfs.attributes(p, "mode") == "file" end

--- Folder of the RSS Reader plugin (or nil).
function RSS.readerDir()
    local cands = { dataDir() .. "/plugins/rssreader.koplugin" }
    local okc, cwd = pcall(lfs.currentdir)
    if okc and cwd then table.insert(cands, cwd .. "/plugins/rssreader.koplugin") end
    for _, d in ipairs(cands) do
        if lfs.attributes(d, "mode") == "directory" then return d end
    end
    return nil
end

--- Path of the RSS Reader feeds file (or nil).
function RSS.readerFeedsFile()
    local d = RSS.readerDir()
    local p = d and (d .. "/rssreader_local_defaults.lua")
    return isFile(p) and p or nil
end

--- Reads the RSS Reader table in an empty environment (no access to anything).
local function loadLuaTable(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local src = f:read("*a")
    f:close()
    if not src or #src > 512 * 1024 then return nil end
    local chunk = loadstring(src, "=feeds")
    if not chunk then return nil end
    setfenv(chunk, {})
    local ok, t = pcall(chunk)
    return ok and type(t) == "table" and t or nil
end

--- Groups of the RSS Reader table: { { title, feeds = { {title, url} } } }.
function RSS.groupsFromReader(t)
    local groups = {}
    if type(t) ~= "table" or type(t.accounts) ~= "table" then return groups end
    local names = {}
    for name in pairs(t.accounts) do table.insert(names, tostring(name)) end
    table.sort(names)
    for _, name in ipairs(names) do
        local acc = t.accounts[name]
        local all = {}
        for _, g in ipairs(type(acc) == "table" and type(acc.groups) == "table" and acc.groups or {}) do
            all[#all + 1] = g
        end
        -- 7.24: feeds outside groups, in a group with the account name
        if type(acc) == "table" and type(acc.feeds) == "table" then
            all[#all + 1] = { title = name, feeds = acc.feeds }
        end
        for _, g in ipairs(all) do
            if type(g) == "table" then
                local grp = { title = tostring(g.title or "Feeds"), feeds = {} }
                for _, fd in ipairs(type(g.feeds) == "table" and g.feeds or {}) do
                    if type(fd) == "table" and type(fd.url) == "string" and fd.url:match("^https?://") then
                        table.insert(grp.feeds, { title = tostring(fd.title or fd.url), url = fd.url })
                    end
                end
                if #grp.feeds > 0 then table.insert(groups, grp) end
            end
        end
    end
    return groups
end

--- feeds.txt: "# Grupo" opens a group; each line "Título | URL" or just the URL.
function RSS.groupsFromText(s)
    local groups, cur = {}, nil
    for raw in ((s or "") .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("\r$", ""):gsub("^%s+", ""):gsub("%s+$", "")
        local head = line:match("^#%s*(.+)$")
        if head then
            cur = { title = head, feeds = {} }
            table.insert(groups, cur)
        elseif line ~= "" then
            local title, url = line:match("^(.-)%s*|%s*(https?://%S+)$")
            url = url or line:match("^(https?://%S+)$")
            if url then
                if not cur then
                    cur = { title = "Feeds", feeds = {} }
                    table.insert(groups, cur)
                end
                table.insert(
                    cur.feeds,
                    { title = (title and title ~= "") and title or url:match("^https?://([^/]+)"), url = url }
                )
            end
        end
    end
    local out = {}
    for _, g in ipairs(groups) do if #g.feeds > 0 then table.insert(out, g) end end
    return out
end

--- All available groups and where they came from ("rssreader" | "arquivo").
function RSS.groups(dir)
    local p = RSS.readerFeedsFile()
    if p then
        local g = RSS.groupsFromReader(loadLuaTable(p))
        if #g > 0 then return g, "rssreader" end
    end
    local txt = dir and (dir .. "/feeds.txt")
    if isFile(txt) then
        local f = io.open(txt, "rb")
        local s = f and f:read("*a")
        if f then f:close() end
        local g = RSS.groupsFromText(s)
        if #g > 0 then return g, "arquivo" end
    end
    return {}, nil
end

--- 7.30: puts an address at the end of feeds.txt, without touching what is there. Returns the
--- group it went into, or nil and "url" | "arquivo".
function RSS.addFeed(dir, url)
    url = tostring(url or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^%a+://", string.lower)
    if not url:match("^https?://%w[^%s/]*%S*$") then return nil, "url" end
    local function groupOf(text)
        for _, g in ipairs(RSS.groupsFromText(text)) do
            for _, fd in ipairs(g.feeds) do if fd.url == url then return g.title end end
        end
    end
    local path, old = dir .. "/feeds.txt", ""
    if lfs.attributes(path, "mode") then
        local f = io.open(path, "rb")
        old = f and f:read("*a")
        if f then f:close() end
        if not old then return nil, "arquivo" end -- could not read: do not overwrite
    end
    local had = groupOf(old)
    if had then return had end
    local new = old .. ((old == "" or old:sub(-1) == "\n") and "" or "\n")
        .. (#RSS.groupsFromText(old) == 0 and "# Feeds\n" or "") .. url .. "\n"
    if not Safe.writeFile(path, new) then return nil, "arquivo" end
    return groupOf(new)
end

--- Feeds of the chosen groups (list of titles).
function RSS.selectedFeeds(groups, chosen)
    local want = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do want[t] = true end
    local out = {}
    for _, g in ipairs(groups or {}) do
        if want[g.title] then
            for _, fd in ipairs(g.feeds) do table.insert(out, { group = g.title, title = fd.title, url = fd.url }) end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- XML reading
---------------------------------------------------------------------------
local ENT = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ", hellip = "…",
    mdash = "—", ndash = "–", lsquo = "‘", rsquo = "’", ldquo = "“", rdquo = "”", laquo = "«", raquo = "»",
    aacute = "á", eacute = "é", iacute = "í", oacute = "ó", uacute = "ú", atilde = "ã", otilde = "õ",
    acirc = "â", ecirc = "ê", ocirc = "ô", agrave = "à", ccedil = "ç", Aacute = "Á", Eacute = "É",
    Iacute = "Í", Oacute = "Ó", Uacute = "Ú", Atilde = "Ã", Otilde = "Õ", Ccedil = "Ç", uuml = "ü",
    -- 7.26: what shows up in the recipes
    deg = "°", ordm = "º", ordf = "ª", frac12 = "½", frac14 = "¼", frac34 = "¾", times = "×", middot = "·",
    bull = "•", ntilde = "ñ", Ntilde = "Ñ", Acirc = "Â", Ecirc = "Ê", Ocirc = "Ô", Agrave = "À", iexcl = "¡",
    iquest = "¿" }

local function utf8char(n)
    n = tonumber(n)
    if not n or n < 0 or n > 0x10FFFF then return "" end
    if n < 0x80 then return string.char(n) end
    if n < 0x800 then return string.char(0xC0 + math.floor(n / 64), 0x80 + n % 64) end
    if n < 0x10000 then
        return string.char(0xE0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
    end
    return string.char(0xF0 + math.floor(n / 262144), 0x80 + math.floor(n / 4096) % 64,
        0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
end

local function decode(s)
    s = s:gsub("&#[xX](%x+);", function(h) return utf8char(tonumber(h, 16)) end)
    s = s:gsub("&#(%d+);", utf8char)
    s = s:gsub("&(%a%w*);", function(n) return ENT[n] or ("&" .. n .. ";") end)
    return s
end
RSS.decode = decode

--- Replaces each span from `open` (pattern) to `close` (text) with `with`
--- (text, or a function of the whole span and its inside). No closing, stop: a
--- Lua "<.->" would restart the search at every opening and freeze the screen.
local function swap(s, open, close, with)
    local out, pos = {}, 1
    while true do
        local a, e = s:find(open, pos)
        local c, b
        if a then c, b = s:find(close, e + 1, true) end
        if not c then break end
        out[#out + 1] = s:sub(pos, a - 1)
        out[#out + 1] = type(with) == "function" and with(s:sub(a, b), s:sub(e + 1, c - 1)) or with
        pos = b + 1
    end
    if pos == 1 then return s end
    out[#out + 1] = s:sub(pos)
    return table.concat(out)
end
local function noCdata(s) return swap(s, "<!%[CDATA%[", "]]>", function(_, inner) return inner end) end

--- Plain text: no CDATA, no tags, with entities decoded.
function RSS.plain(s)
    s = tostring(s or "")
    s = noCdata(s)
    -- HTML content comes escaped (&lt;p&gt;): decode before stripping tags
    if s:find("&lt;", 1, true) then s = decode(s) end
    s = swap(swap(s, "<script", "</script>", " "), "<style", "</style>", " ")
    s = s:gsub("<br%s*/?>", "\n"):gsub("</p>", "\n")
    s = swap(s, "<", ">", " ")
    s = decode(s)
    s = s:gsub("[ \t\r]+", " "):gsub(" *\n *", "\n"):gsub("\n\n+", "\n")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local MONTHS =
    { jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12 }

-- seconds to add to an os.time() of UTC fields to get true UTC
local function utcOffset(t)
    local l = os.date("*t", t)
    local u = os.date("!*t", t)
    l.isdst = false
    return os.difftime(os.time(l), os.time(u))
end

local function fromUTC(y, mo, d, h, mi, s)
    local t = os.time{ year = y, month = mo, day = d, hour = h, min = mi, sec = s or 0, isdst = false }
    if not t then return nil end
    return t + utcOffset(t)
end

local function zoneSecs(z)
    if not z or z == "" or z == "Z" or z == "GMT" or z == "UT" or z == "UTC" then return 0 end
    local sign, hh, mm = z:match("^([%+%-])(%d%d):?(%d%d)$")
    if sign then
        local v = tonumber(hh) * 3600 + tonumber(mm) * 60
        return sign == "+" and v or -v
    end
    local US = { EST = -5, EDT = -4, CST = -6, CDT = -5, MST = -7, MDT = -6, PST = -8, PDT = -7 }
    return (US[z] or 0) * 3600
end

--- RFC 822 ("Sat, 12 Dec 2026 10:20:00 -0300") or ISO 8601 date → epoch.
function RSS.parseDate(s)
    s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local d, mon, y, h, mi, sec, z = s:match("(%d%d?)%s+(%a%a%a)%a*%s+(%d%d%d%d)%s+(%d%d?):(%d%d):?(%d*)%s*(%S*)")
    if d then
        local mo = MONTHS[mon:lower()]
        if not mo then return nil end
        local t = fromUTC(tonumber(y), mo, tonumber(d), tonumber(h), tonumber(mi), tonumber(sec) or 0)
        return t and (t - zoneSecs(z)) or nil
    end
    local Y, M, D, H, MI, S, Z = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T ](%d%d):(%d%d):?(%d*)[%.%d]*%s*(.*)$")
    if Y then
        local t = fromUTC(tonumber(Y), tonumber(M), tonumber(D), tonumber(H), tonumber(MI), tonumber(S) or 0)
        return t and (t - zoneSecs(Z)) or nil
    end
    local Y2, M2, D2 = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if Y2 then return fromUTC(tonumber(Y2), tonumber(M2), tonumber(D2), 12, 0, 0) end
    return nil
end

-- cuts at `n` bytes without splitting a UTF-8 character
local function cut(s, n)
    return (s:sub(1, n):gsub("[\192-\255][\128-\191]*$", "")) .. "…"
end

--- File name of a news item's full text (by the link).
function RSS.key(s)
    s = tostring(s or "")
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return string.format("%08x%03x", h, #s % 4096)
end

local function tag(block, name)
    local s = block:find("<" .. name, 1, true)
    local e = s and block:find(">", s, true)
    local c = e and block:find("</" .. name .. ">", e + 1, true)
    return c and block:sub(e + 1, c - 1) or nil
end

--- The first whole `name` tag ("<img ...>"), or nil.
local function openTag(s, name)
    local a = s:find("<" .. name, 1, true)
    local b = a and s:find(">", a, true)
    return b and s:sub(a, b) or nil
end

--- Link of an Atom item: rel="alternate" or, without it, the first one.
local function atomLink(b)
    local first, pos = nil, 1
    while true do
        local a = b:find("<link", pos, true)
        local e = a and b:find(">", a, true)
        if not e then return first end
        local t = b:sub(a, math.min(e, a + 4096))
        local alt = t:match("rel=[\"']alternate[\"'].-href=[\"']([^\"']+)")
        if alt then return alt end
        first = first or t:match("href=[\"']([^\"']+)")
        pos = e + 1
    end
end

--- Items of an RSS 2.0, RSS 1.0 or Atom feed: { {title, link, time, summary} }.
function RSS.parse(xml, limit)
    local items = {}
    if type(xml) ~= "string" then return items end
    limit = limit or RSS.PER_FEED
    local atom = not xml:find("<item[%s>]") and xml:find("<entry[%s>]")
    local open, close = atom and "<entry[%s>]" or "<item[%s>]", atom and "</entry>" or "</item>"
    local pos = 1
    while #items < limit do
        local s = xml:find(open, pos)
        if not s then break end
        local e = xml:find(close, s, true)
        if not e then break end
        local b = xml:sub(s, e)
        pos = e + #close
        local title = RSS.plain(tag(b, "title") or "")
        local link
        if atom then
            link = atomLink(b)
        else
            link = RSS.plain(tag(b, "link") or "")
            if link == "" then link = RSS.plain(tag(b, "guid") or "") end
        end
        local date = tag(b, "pubDate") or tag(b, "dc:date") or tag(b, "updated") or tag(b, "published")
        local desc = tag(b, "description") or tag(b, "summary")
        local full = tag(b, "content:encoded") or tag(b, "content")
        -- full text: the feed's whole content, when it brings it
        -- 7.4.1: the feed's pictures too (full content in the feed itself)
        local raw = noCdata(tostring(full or desc or ""))
        if raw:find("&lt;", 1, true) then raw = decode(raw) end
        local body = RSS.plain(RSS.figures(raw))
        if #body > RSS.MAX_BODY then body = cut(body, RSS.MAX_BODY) end
        local summary = RSS.plain(desc or full or "")
        if #summary > 600 then summary = cut(summary, 600) end
        if title ~= "" then
            link = (link and link:match("^https?://")) and decode(link) or nil
            table.insert(items, { title = title, link = link,
                time = RSS.parseDate(RSS.plain(date or "")), summary = summary ~= "" and summary or nil,
                body = body ~= "" and body or nil,
                key = RSS.key(link or (title .. "|" .. tostring(date))) })
        end
    end
    return items
end

---------------------------------------------------------------------------
-- Disk cache (text, one headline per line)
---------------------------------------------------------------------------
function RSS.cachePath(dir) return dir .. "/.cache/news.txt" end

local function esc(s) return (tostring(s or ""):gsub("\\", "\\\\"):gsub("\t", " "):gsub("\n", "\\n")) end
local function unesc(s) return (s:gsub("\\(.)", function(c) return c == "n" and "\n" or c end)) end

function RSS.serialize(data)
    local out = { "repouso-news\t1\t" .. tostring(data.fetched_at or 0) }
    for _, it in ipairs(data.items or {}) do
        table.insert(out, table.concat({ esc(it.group), esc(it.feed), tostring(it.time or ""), esc(it.title),
            esc(it.link), esc(it.summary), esc(it.key) }, "\t"))
    end
    return table.concat(out, "\n") .. "\n"
end

function RSS.deserialize(s)
    if type(s) ~= "string" then return nil end
    local head = s:match("^repouso%-news\t1\t(%d+)")
    if not head then return nil end
    local data = { fetched_at = tonumber(head), items = {} }
    local first = true
    for line in s:gmatch("([^\n]*)\n") do
        if first then first = false
        elseif line ~= "" then
            local f = {}
            for field in (line .. "\t"):gmatch("([^\t]*)\t") do table.insert(f, field) end
            if #f >= 4 and f[4] ~= "" then
                table.insert(data.items, { group = unesc(f[1]), feed = unesc(f[2]), time = tonumber(f[3]),
                    title = unesc(f[4]), link = f[5] and f[5] ~= "" and unesc(f[5]) or nil,
                    summary = f[6] and f[6] ~= "" and unesc(f[6]) or nil,
                    key = f[7] and f[7] ~= "" and unesc(f[7]) or nil })
            end
        end
    end
    return data
end

--- Stored headlines (rereads only if the file changed). { fetched_at, items }.
function RSS.load(dir)
    local path = RSS.cachePath(dir)
    local attr = lfs.attributes(path)
    if not attr or attr.mode ~= "file" then RSS._data, RSS._sig = nil, nil; return nil end
    local sig = tostring(attr.modification) .. ":" .. tostring(attr.size)
    if sig ~= RSS._sig then
        local f = io.open(path, "rb")
        local s = f and f:read("*a")
        if f then f:close() end
        RSS._data, RSS._sig = RSS.deserialize(s), sig
    end
    return RSS._data
end

function RSS.invalidate() RSS._data, RSS._sig = nil, nil end

--- 7.0.5: the most recent headlines of the chosen groups (`groups`:
--- { [name] = true }), for the Almanac: { {title, feed, time} } or nil.
--- `memory_only` (on lock): only what is already in memory, without touching disk.
function RSS.headlines(dir, groups, n, memory_only)
    local data
    if memory_only then data = RSS._data else data = RSS.load(dir) end
    if type(data) ~= "table" or type(data.items) ~= "table" or type(groups) ~= "table" then return nil end
    local list = {}
    for _, it in ipairs(data.items) do
        if groups[it.group] and type(it.title) == "string" and it.title:match("%S") then list[#list + 1] = it end
    end
    if #list == 0 then return nil end
    -- newest first (undated ones last, in feed order)
    for i, it in ipairs(list) do it._i = i end
    table.sort(list, function(a, b)
        if (a.time ~= nil) ~= (b.time ~= nil) then return a.time ~= nil end
        if a.time and b.time and a.time ~= b.time then return a.time > b.time end
        return a._i < b._i
    end)
    local out = {}
    for i = 1, math.min(n or 3, #list) do
        local it = list[i]
        out[i] = { title = it.title, feed = it.feed, time = it.time, item = it }
    end
    return out
end

--- Folder of the full texts (one file per news item).
function RSS.bodyDir(dir) return dir .. "/.cache/news" end
local function bodyPath(dir, key) return RSS.bodyDir(dir) .. "/" .. key .. ".txt" end

local function writeBody(dir, key, text)
    lfs.mkdir(dir .. "/.cache")
    lfs.mkdir(RSS.bodyDir(dir))
    return Safe.writeFile(bodyPath(dir, key), text)
end

--- Stored full text of a news item (or nil).
function RSS.loadBody(dir, it)
    if not (it and it.key) then return nil end
    local f = io.open(bodyPath(dir, it.key), "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s ~= "" and s or nil
end

local WANT = { p = true, h2 = true, h3 = true, blockquote = true, li = true }

local function imgSrc(tagtxt)
    for _, at in ipairs({ "data%-src", "data%-lazy%-src", "data%-original", "src" }) do
        local v = tagtxt:match("%s" .. at .. "=[\"']([^\"']+)")
        if v and not v:match("^data:") then return v end
    end
    return tagtxt:match("%ssrcset=[\"']([^\"'%s,]+)")
end

local function okSrc(src)
    if type(src) ~= "string" then return nil end
    src = src:gsub("&amp;", "&")
    if src:match("^//") then src = "https:" .. src end
    if not src:match("^https?://[^%s]+$") then return nil end
    local low = src:lower()
    -- icons, logos, tracking pixels: not pictures of the news item
    if low:match("%.svg") or low:match("%.gif") or low:match("logo") or low:match("icon")
        or low:match("avatar") or low:match("sprite") or low:match("pixel") or low:match("feedburner") then
        return nil
    end
    return src
end

--- 7.4: pictures become a line "⟦img address caption⟧" (only the
--- address: the image is downloaded to memory when you tap it,
--- never stored). Caption: <figcaption> or the alt text (as
--- Deckle does). 7.4.1: also a loose <img> (many sites and feeds do not use
--- <figure>), without icons or small images. At most RSS.MAX_FIGURES.
function RSS.figures(html)
    local figs = 0
    local function line(src, cap)
        cap = RSS.plain(cap or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):gsub("⟧", "")
        if #cap > 200 then cap = cut(cap, 200) end
        figs = figs + 1
        return "</p><p>⟦img " .. src .. (cap ~= "" and (" " .. cap) or "") .. "⟧</p>"
    end
    html = swap(html, "<figure[%s>]", "</figure>", function(fig)
        if figs >= RSS.MAX_FIGURES then return " " end
        local img = openTag(fig, "img") or openTag(fig, "source") or ""
        local src = okSrc(imgSrc(img))
        if not src then return " " end
        return line(src, tag(fig, "figcaption") or img:match('%salt="([^"]*)"'))
    end)
    html = swap(html, "<img", ">", function(img)
        if figs >= RSS.MAX_FIGURES then return " " end
        local wd = tonumber(img:match("%swidth=[\"']?(%d+)") or "")
        local ht = tonumber(img:match("%sheight=[\"']?(%d+)") or "")
        if (wd and wd < 200) or (ht and ht < 120) then return " " end
        local src = okSrc(imgSrc(img))
        if not src then return " " end
        return line(src, img:match('%salt="([^"]*)"'))
    end)
    return html
end

--- Article text in a news page: the paragraphs of <article>
--- (or <main>, or the page), without menus, footers and scripts. nil if no
--- text that looks like an article is found. Reads at most RSS.MAX_PAGE and looks for
--- each closing tag only in the next 16 KB: a malformed page does not freeze.
function RSS.extractArticle(html)
    if type(html) ~= "string" or html == "" then return nil end
    if #html > RSS.MAX_PAGE then html = html:sub(1, RSS.MAX_PAGE) end
    html = swap(html, "<!%-%-", "-->", "")
    html = RSS.figures(html)
    for _, t in ipairs({
        "script", "style", "noscript", "nav", "header", "footer", "aside", "form", "svg", "iframe",
    }) do
        html = swap(html, "<" .. t .. "[%s>]", "</" .. t .. ">", " ")
    end
    -- the largest <article>; without it, <main>; without it, the whole page
    local best
    swap(html, "<article[%s>]", "</article>", function(a)
        if not best or #a > #best then best = a end
        return ""
    end)
    if not best then
        swap(html, "<main[%s>]", "</main>", function(a) best = best or a; return "" end)
    end
    if not best then
        local a = html:find("<body", 1, true)
        local b = a and html:find(">", a, true)
        best = b and html:sub(b + 1) or html
    end
    local paras, total, pos = {}, 0, 1
    -- next closing of each tag, searched only forward: the page
    -- is read once (no closing, no searching again)
    local next_close = {}
    local low = best:lower()
    while true do
        local s1, e1, name = low:find("<(%a[%w]*)[%s>/]", pos)
        if not s1 then break end
        pos = e1 + 1
        if WANT[name] then
            local open_end = low:find(">", e1, true)
            if not open_end then break end
            local tag_close = "</" .. name .. ">"
            local nc = next_close[name]
            if nc == nil or (nc ~= false and nc <= open_end) then
                nc = low:find(tag_close, open_end + 1, true) or false
                next_close[name] = nc
            end
            if nc and nc - open_end <= 16384 then
                local txt = RSS.plain(best:sub(open_end + 1, nc - 1)):gsub("\n", " ")
                local fig = txt:sub(1, 6) == "⟦img"
                local keep = fig or (name == "h2" or name == "h3") and #txt > 3 or #txt >= 40
                if keep then
                    table.insert(paras, txt)
                    if not fig then total = total + #txt end
                    if total > RSS.MAX_BODY then break end
                end
                pos = nc + #tag_close
            end
        end
    end
    if total < 400 then return nil end
    local out = table.concat(paras, "\n")
    if #out > RSS.MAX_BODY then out = cut(out, RSS.MAX_BODY) end
    return out
end

--- 7.31: whoever writes an internet feed does not get to choose home network addresses
--- for the Kindle to open (the router). A feed already at home works as before.
--- Returns the check of each connection (HttpClient `peer`) for this item.
function RSS.peerFor(dir, it)
    local home
    return function(ip)
        if not HttpClient.privateIp(ip) then return true end
        if home == nil then
            home = false
            for _, g in ipairs(it and RSS.groups(dir) or {}) do
                for _, fd in ipairs(g.title == it.group and g.feeds or {}) do
                    if fd.title == it.feed then home = home or HttpClient.isHome(fd.url) end
                end
            end
        end
        return home
    end
end

--- Full text of a news item, at the time it is opened: the stored one
--- (from the feed) if already full; else downloads that item's page (only
--- it) and stores the article. Returns text, full? (false = only the summary).
--- timeout (optional): { between blocks, total } in seconds; when reading
--- (6.4) it is shorter than that of background downloads.
function RSS.fullText(dir, it, http, timeout)
    local body = RSS.loadBody(dir, it) or (it and it.summary)
    if (body and #body >= RSS.FULL_ENOUGH) or not (it and it.link) or (it and it.tried) then
        return body, body ~= nil and #body >= RSS.FULL_ENOUGH
    end
    http = http or HttpClient
    local ok, html = pcall(http.get, it.link, "text/html,application/xhtml+xml", nil, nil, timeout or RSS.TIMEOUT,
        RSS.peerFor(dir, it))
    it.tried = true
    if ok and html then
        local oke, t = pcall(RSS.extractArticle, html)
        if oke and t and #t > #(body or "") then
            if it.key then writeBody(dir, it.key, t) end
            collectgarbage("collect")
            return t, true
        end
    end
    collectgarbage("collect")
    return body, false
end

--- News that does not yet have its full text stored (newest
--- first), to download gradually with Wi-Fi already on. Each one is
--- tried at most once per session (a page that refuses is not retried).
RSS._prefetch_tried = {}
function RSS.prefetchList(dir, limit)
    local data = RSS.load(dir)
    local out = {}
    for _, it in ipairs(data and data.items or {}) do
        if #out >= (limit or 8) then break end
        if it.link and it.key and not it.tried and not RSS._prefetch_tried[it.key]
            and #(it.summary or "") < RSS.FULL_ENOUGH then
            local body = RSS.loadBody(dir, it)
            if not body or #body < RSS.FULL_ENOUGH then out[#out + 1] = it end
        end
    end
    return out
end

--- Downloads the full text of a news item in the list (to read later without
--- internet). true if it stored the full text.
function RSS.prefetchOne(dir, it, http)
    if not (it and it.key) then return false end
    RSS._prefetch_tried[it.key] = true
    local ok, _, full = pcall(RSS.fullText, dir, it, http)
    return ok and full == true
end

---------------------------------------------------------------------------
-- Download
---------------------------------------------------------------------------
RSS.TIMEOUT = { 10, 20 } -- seconds: between blocks and total, per feed
RSS.READ_TIMEOUT = { 6, 12 } -- 6.4: opening a news item with you waiting

local function begin(dir, now)
    local old = RSS.load(dir)
    local by_feed = {}
    for _, it in ipairs(old and old.items or {}) do
        local k = (it.group or "") .. "\0" .. (it.feed or "")
        by_feed[k] = by_feed[k] or {}
        table.insert(by_feed[k], it)
    end
    return { dir = dir, now = now or os.time(), old = old, by_feed = by_feed, items = {}, errors = {}, n_ok = 0,
        validators = RSS.readValidators(dir), new_validators = {}, unchanged = 0 }
end

--- 7.1: validators of each feed (ETag / Last-Modified), one per line:
--- "url<TAB>etag<TAB>last-modified". With them, an unchanged feed
--- answers 304 and does not send the file again.
function RSS.validatorsPath(dir) return dir .. "/.cache/news-validators.txt" end
function RSS.readValidators(dir)
    local out = {}
    local f = io.open(RSS.validatorsPath(dir), "rb")
    if not f then return out end
    for line in f:lines() do
        local url, etag, lm = line:match("^([^\t]+)\t([^\t]*)\t?([^\t]*)$")
        if url and (etag ~= "" or lm ~= "") then
            out[url] = { etag = etag ~= "" and etag or nil, lm = lm ~= "" and lm or nil }
        end
    end
    f:close()
    return out
end
local function writeValidators(dir, v)
    local lines = {}
    for url, x in pairs(v) do
        if not url:find("[\t\n]") then lines[#lines + 1] = url .. "\t" .. (x.etag or "") .. "\t" .. (x.lm or "") end
    end
    table.sort(lines)
    local p = RSS.validatorsPath(dir)
    if #lines == 0 then os.remove(p); return end
    local text = table.concat(lines, "\n") .. "\n"
    local f = io.open(p, "rb")
    local cur = f and f:read("*a")
    if f then f:close() end
    if cur == text then return end
    Safe.writeFile(p, text)
end

local function fetchOne(st, fd, http)
    local old_items = st.by_feed[(fd.group or "") .. "\0" .. (fd.title or "")]
    -- 7.1: only ask "changed?" if last time's headlines are stored
    local hdr = old_items and #old_items > 0 and HttpClient.conditionalHeaders(st.validators[fd.url]) or nil
    local home -- 7.31: the feed itself is not sent from the internet to the home network either
    local ok, text, err, code, headers = pcall(http.get, fd.url,
        "application/rss+xml, application/atom+xml, application/xml, text/xml, */*", nil, hdr, RSS.TIMEOUT, function(ip)
            local private = HttpClient.privateIp(ip)
            if home == nil then home = private end
            return home or not private
        end)
    if ok and code == 304 and hdr then
        st.n_ok = st.n_ok + 1
        st.unchanged = st.unchanged + 1
        st.new_validators[fd.url] = st.validators[fd.url]
        for _, it in ipairs(old_items) do table.insert(st.items, it) end
        return
    end
    local list, why
    if ok and text then
        if #text > RSS.MAX_BYTES then text = text:sub(1, RSS.MAX_BYTES) end
        local okp, l = pcall(RSS.parse, text, RSS.PER_FEED)
        if okp and #l > 0 then list = l else why = okp and "nenhuma notícia no feed" or tostring(l) end
    else
        why = tostring(ok and err or text)
    end
    if list then
        st.n_ok = st.n_ok + 1
        st.new_validators[fd.url] = HttpClient.validatorsOf(headers)
        for _, it in ipairs(list) do
            it.group, it.feed = fd.group, fd.title
            -- the feed text goes to disk right away (does not stay in memory)
            if it.key and it.body and it.body ~= "" and not isFile(bodyPath(st.dir, it.key)) then
                pcall(writeBody, st.dir, it.key, it.body)
            end
            it.body = nil
            table.insert(st.items, it)
        end
    else
        st.new_validators[fd.url] = st.validators[fd.url] -- feed down: keep the earlier ones
        table.insert(st.errors, tostring(fd.title or fd.url) .. ": " .. why)
        -- feed down: keeps last time's headlines
        for _, it in ipairs(old_items or {}) do table.insert(st.items, it) end
    end
end

--- Adds to the new headlines last time's ones that left the feed, if still
--- within retention (news date; without a date, download date).
function RSS.keepOld(items, old, now, days)
    if not old or not old.items or (days or 0) <= 0 then return items end
    local seen = {}
    local function id(it) return it.key or it.link or ((it.feed or "") .. "\0" .. (it.title or "")) end
    for _, it in ipairs(items) do seen[id(it)] = true end
    local cutoff = now - days * 86400
    for _, it in ipairs(old.items) do
        local k = id(it)
        if not seen[k] and (it.time or old.fetched_at or 0) >= cutoff then
            seen[k] = true
            items[#items + 1] = it
        end
    end
    return items
end

local function finish(st)
    local items = st.items
    if st.n_ok > 0 then
        local okk, merged = pcall(RSS.keepOld, items, st.old, st.now, RSS.keep_days)
        if okk then items = merged end
    end
    items = RSS.cleanup(items, st.now)
    RSS.removeOrphans(st.dir, items)
    RSS.last_unchanged = st.unchanged
    if st.n_ok > 0 or #items > 0 then
        lfs.mkdir(st.dir .. "/.cache")
        local at = st.n_ok > 0 and st.now or (st.old and st.old.fetched_at or 0)
        if Safe.writeFile(RSS.cachePath(st.dir), RSS.serialize({ fetched_at = at, items = items })) then
            pcall(writeValidators, st.dir, st.new_validators)
        else
            table.insert(st.errors, "não foi possível gravar as notícias")
        end
        RSS.invalidate()
    end
    collectgarbage("collect")
    return st.n_ok, st.errors
end

--- 7.1: automatic cleanup. Sorts (newest first; undated at the end,
--- in feed order), leaves at most `RSS.per_feed_max` per feed, removes those
--- older than `RSS.max_age_days` (the `RSS.KEEP_MIN` newest of each
--- feed always stay, so a stalled feed does not vanish) and cuts at MAX_ITEMS.
--- Returns the list and how many were removed.
function RSS.cleanup(items, now)
    items = items or {}
    local before = #items
    now = now or os.time()
    for i, it in ipairs(items) do it._i = i end
    table.sort(items, function(a, b)
        if (a.time ~= nil) ~= (b.time ~= nil) then return a.time ~= nil end
        if a.time and b.time and a.time ~= b.time then return a.time > b.time end
        return a._i < b._i
    end)
    local per = tonumber(RSS.per_feed_max) or 0
    local age = tonumber(RSS.max_age_days) or 0
    local cutoff = age > 0 and (now - age * 86400) or nil
    local count, out = {}, {}
    for _, it in ipairs(items) do
        local k = (it.group or "") .. "\0" .. (it.feed or "")
        local n = (count[k] or 0) + 1
        local too_many = per > 0 and n > per
        local too_old = cutoff and it.time and it.time < cutoff and n > RSS.KEEP_MIN
        if not too_many and not too_old and #out < RSS.MAX_ITEMS then
            count[k] = n
            out[#out + 1] = it
        end
        it._i = nil
    end
    return out, before - #out
end

--- 7.1: deletes stored texts of news that left the list and the
--- leftovers of interrupted writes (.tmp). Returns how many it deleted.
function RSS.removeOrphans(dir, items)
    local keep = {}
    for _, it in ipairs(items or {}) do
        if it.key then keep[it.key .. ".txt"] = true end
        it.body = nil
    end
    local n = 0
    local okd, iter, dobj = pcall(lfs.dir, RSS.bodyDir(dir))
    if okd then
        for name in iter, dobj do
            if (name:match("%.txt$") and not keep[name]) or name:match("%.tmp$") then
                if os.remove(RSS.bodyDir(dir) .. "/" .. name) then n = n + 1 end
            end
        end
    end
    local tmp = RSS.cachePath(dir) .. ".tmp"
    if isFile(tmp) then os.remove(tmp) end
    return n
end

--- 7.1: the same cleanup without network (once a day, with the Kindle awake):
--- rewrites the list only if something was removed. Returns { items = n, files = n, keys = set }.
function RSS.prune(dir, now)
    local data = RSS.load(dir)
    if type(data) ~= "table" or type(data.items) ~= "table" then
        return { items = 0, files = RSS.removeOrphans(dir, {}) }
    end
    local items = {}
    for i, it in ipairs(data.items) do items[i] = it end
    local kept, removed = RSS.cleanup(items, now)
    local files = RSS.removeOrphans(dir, kept)
    if removed > 0 then
        Safe.writeFile(RSS.cachePath(dir), RSS.serialize({ fetched_at = data.fetched_at, items = kept }))
        RSS.invalidate()
    end
    local keys = {}
    for _, it in ipairs(kept) do keys[RSS.newsKey(it)] = true end
    return { items = removed, files = files, keys = keys }
end

--- Downloads the feeds and writes the cache. Returns n_ok, errors ({ "Feed: reason" })
--- With `schedule` (fn → schedules fn for later), downloads one feed at a time and
--- returns the result in `done(n_ok, errors)`: the screen does not freeze between one
--- feed and the next.
function RSS.fetch(dir, feeds, http, now, schedule, done)
    http = http or HttpClient
    local st = begin(dir, now)
    feeds = feeds or {}
    -- 5.3.1: at the 1st bad-network failure, do not try the other feeds (each
    -- would hold the screen until timeout)
    local mark = HttpClient.mark()
    local function giveUp(from)
        local left = #feeds - from + 1
        if left > 0 then
            table.insert(st.errors, string.format("%d feed(s) não tentado(s): %s", left, HttpClient.WEAK_TEXT))
        end
    end
    if not schedule then
        for k, fd in ipairs(feeds) do
            if HttpClient.failedSince(mark) then giveUp(k); break end
            fetchOne(st, fd, http)
        end
        return finish(st)
    end
    local i = 0
    local function step()
        i = i + 1
        if i <= #feeds and HttpClient.failedSince(mark) then
            giveUp(i)
            i = #feeds + 1
        end
        if i > #feeds then
            local okf, n, errs, pend = pcall(finish, st)
            if done then done(okf and n or 0, okf and errs or { tostring(n) }, okf and pend or {}) end
            return
        end
        fetchOne(st, feeds[i], http)
        schedule(step)
    end
    schedule(step)
end

--- "há 5 min", "há 3 h", "ontem", "12-12".
function RSS.ago(t, now)
    if not t then return nil end
    now = now or os.time()
    local d = now - t
    if d < 0 then d = 0 end
    local T = require("repouso_i18n").T -- 7.26: also in the chosen language
    if d < 3600 then return string.format(T("há %d min"), math.max(1, math.floor(d / 60))) end
    if d < 86400 then return string.format(T("há %d h"), math.floor(d / 3600)) end
    -- 7.32: by the calendar: 40 h ago may be the day before yesterday
    local today = os.date("*t", now)
    local noon = os.time{ year = today.year, month = today.month, day = today.day - 1, hour = 12 }
    if os.date("%Y%m%d", t) == os.date("%Y%m%d", noon) then return T("ontem") end
    return os.date("%d/%m", t)
end

---------------------------------------------------------------------------
-- Read the whole article through RSS Reader (downloads, cleans and opens in KOReader)
---------------------------------------------------------------------------
--- Key of a news item to mark as read (no \0: it goes to the settings).
function RSS.newsKey(it)
    if type(it) ~= "table" then return "" end
    return it.key or it.link or ((it.feed or "") .. " | " .. (it.title or ""))
end

return RSS
