--[[--
Notícias (RSS/Atom): manchetes dos grupos de feeds escolhidos.

A lista de feeds vem do plugin RSS Reader (rssreader_local_defaults.lua,
os feeds locais dele), para não ter duas listas; sem ele, de
repouso/feeds.txt. Baixa só com o Wi-Fi já ligado (ou no "atualizar" do
usuário) e guarda as manchetes em repouso/.cache/news.txt: a janela de
notícias funciona sem internet.
]]

local lfs = require("libs/libkoreader-lfs")
local HttpClient = require("repouso_http")

local RSS = {}

RSS.PER_FEED = 6          -- manchetes guardadas por feed
RSS.MAX_ITEMS = 150       -- no total
RSS.MAX_BYTES = 600 * 1024 -- de cada resposta, no máximo
RSS.STALE_SECS = 3 * 3600 -- atualização automática no máximo a cada 3 h

---------------------------------------------------------------------------
-- Lista de feeds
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

--- Pasta do plugin RSS Reader (ou nil).
function RSS.readerDir()
    local cands = { dataDir() .. "/plugins/rssreader.koplugin" }
    local okc, cwd = pcall(lfs.currentdir)
    if okc and cwd then table.insert(cands, cwd .. "/plugins/rssreader.koplugin") end
    for _, d in ipairs(cands) do
        if lfs.attributes(d, "mode") == "directory" then return d end
    end
    return nil
end

--- Caminho do arquivo de feeds do RSS Reader (ou nil).
function RSS.readerFeedsFile()
    local d = RSS.readerDir()
    local p = d and (d .. "/rssreader_local_defaults.lua")
    return isFile(p) and p or nil
end

--- Lê a tabela do RSS Reader num ambiente vazio (sem acesso a nada).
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

--- Grupos da tabela do RSS Reader: { { title, feeds = { {title, url} } } }.
function RSS.groupsFromReader(t)
    local groups = {}
    if type(t) ~= "table" or type(t.accounts) ~= "table" then return groups end
    local names = {}
    for name in pairs(t.accounts) do table.insert(names, tostring(name)) end
    table.sort(names)
    for _, name in ipairs(names) do
        local acc = t.accounts[name]
        for _, g in ipairs(type(acc) == "table" and type(acc.groups) == "table" and acc.groups or {}) do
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

--- feeds.txt: "# Grupo" abre um grupo; cada linha "Título | URL" ou só a URL.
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
                if not cur then cur = { title = "Feeds", feeds = {} }; table.insert(groups, cur) end
                table.insert(cur.feeds, { title = (title and title ~= "") and title or url:match("^https?://([^/]+)"), url = url })
            end
        end
    end
    local out = {}
    for _, g in ipairs(groups) do if #g.feeds > 0 then table.insert(out, g) end end
    return out
end

--- Todos os grupos disponíveis e de onde vieram ("rssreader" | "arquivo").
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

--- Feeds dos grupos escolhidos (lista de títulos).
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
-- Leitura do XML
---------------------------------------------------------------------------
local ENT = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ", hellip = "…",
    mdash = "—", ndash = "–", lsquo = "‘", rsquo = "’", ldquo = "“", rdquo = "”", laquo = "«", raquo = "»",
    aacute = "á", eacute = "é", iacute = "í", oacute = "ó", uacute = "ú", atilde = "ã", otilde = "õ",
    acirc = "â", ecirc = "ê", ocirc = "ô", agrave = "à", ccedil = "ç", Aacute = "Á", Eacute = "É",
    Iacute = "Í", Oacute = "Ó", Uacute = "Ú", Atilde = "Ã", Otilde = "Õ", Ccedil = "Ç", uuml = "ü" }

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
    s = s:gsub("&(%a+);", function(n) return ENT[n] or ("&" .. n .. ";") end)
    return s
end

--- Texto puro: sem CDATA, sem tags, com entidades decodificadas.
function RSS.plain(s)
    s = tostring(s or "")
    s = s:gsub("<!%[CDATA%[(.-)%]%]>", "%1")
    -- conteúdo HTML vem escapado (&lt;p&gt;): decodifica antes de tirar as tags
    if s:find("&lt;", 1, true) then s = decode(s) end
    s = s:gsub("<script.-</script>", " "):gsub("<style.-</style>", " ")
    s = s:gsub("<br%s*/?>", "\n"):gsub("</p>", "\n")
    s = s:gsub("<[^>]*>", " ")
    s = decode(s)
    s = s:gsub("[ \t\r]+", " "):gsub(" *\n *", "\n"):gsub("\n\n+", "\n")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local MONTHS = { jan = 1, feb = 2, mar = 3, apr = 4, may = 5, jun = 6, jul = 7, aug = 8, sep = 9, oct = 10, nov = 11, dec = 12 }

-- segundos a somar a um os.time() de campos UTC para virar UTC de verdade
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

--- Data RFC 822 ("Sat, 12 Dec 2026 10:20:00 -0300") ou ISO 8601 → epoch.
function RSS.parseDate(s)
    s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local d, mon, y, h, mi, sec, z = s:match("(%d%d?)%s+(%a%a%a)%a*%s+(%d%d%d%d)%s+(%d%d?):(%d%d):?(%d*)%s*(%S*)")
    if d then
        local mo = MONTHS[mon:lower()]
        if not mo then return nil end
        local t = fromUTC(tonumber(y), mo, tonumber(d), tonumber(h), tonumber(mi), tonumber(sec) or 0)
        return t and (t - zoneSecs(z)) or nil
    end
    local Y, M, D, H, MI, S, Z = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)[T ](%d%d):(%d%d):?(%d*)[%.%d]*(.*)$")
    if Y then
        local t = fromUTC(tonumber(Y), tonumber(M), tonumber(D), tonumber(H), tonumber(MI), tonumber(S) or 0)
        return t and (t - zoneSecs(Z)) or nil
    end
    local Y2, M2, D2 = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if Y2 then return fromUTC(tonumber(Y2), tonumber(M2), tonumber(D2), 12, 0, 0) end
    return nil
end

local function tag(block, name)
    local v = block:match("<" .. name .. "[^>]*>(.-)</" .. name .. ">")
    return v
end

--- Itens de um feed RSS 2.0, RSS 1.0 ou Atom: { {title, link, time, summary} }.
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
            link = b:match("<link[^>]-rel=[\"']alternate[\"'][^>]-href=[\"']([^\"']+)")
                or b:match("<link[^>]-href=[\"']([^\"']+)")
        else
            link = RSS.plain(tag(b, "link") or "")
            if link == "" then link = RSS.plain(tag(b, "guid") or "") end
        end
        local date = tag(b, "pubDate") or tag(b, "dc:date") or tag(b, "updated") or tag(b, "published")
        local summary = tag(b, "description") or tag(b, "summary") or tag(b, "content:encoded") or tag(b, "content") or ""
        summary = RSS.plain(summary)
        if #summary > 600 then summary = summary:sub(1, 600):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…" end
        if title ~= "" then
            table.insert(items, { title = title, link = (link and link:match("^https?://")) and decode(link) or nil,
                time = RSS.parseDate(RSS.plain(date or "")), summary = summary ~= "" and summary or nil })
        end
    end
    return items
end

---------------------------------------------------------------------------
-- Cache em disco (texto, uma manchete por linha)
---------------------------------------------------------------------------
function RSS.cachePath(dir) return dir .. "/.cache/news.txt" end

local function esc(s) return (tostring(s or ""):gsub("\\", "\\\\"):gsub("\t", " "):gsub("\n", "\\n")) end
local function unesc(s) return (s:gsub("\\(.)", function(c) return c == "n" and "\n" or c end)) end

function RSS.serialize(data)
    local out = { "repouso-news\t1\t" .. tostring(data.fetched_at or 0) }
    for _, it in ipairs(data.items or {}) do
        table.insert(out, table.concat({ esc(it.group), esc(it.feed), tostring(it.time or ""), esc(it.title),
            esc(it.link), esc(it.summary) }, "\t"))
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
                    summary = f[6] and f[6] ~= "" and unesc(f[6]) or nil })
            end
        end
    end
    return data
end

--- Manchetes guardadas (relê só se o arquivo mudou). { fetched_at, items }.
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

---------------------------------------------------------------------------
-- Download
---------------------------------------------------------------------------
RSS.TIMEOUT = { 10, 20 } -- segundos: entre blocos e total, por feed

local function begin(dir, now)
    local old = RSS.load(dir)
    local by_feed = {}
    for _, it in ipairs(old and old.items or {}) do
        local k = it.group .. "\0" .. it.feed
        by_feed[k] = by_feed[k] or {}
        table.insert(by_feed[k], it)
    end
    return { dir = dir, now = now or os.time(), old = old, by_feed = by_feed, items = {}, errors = {}, n_ok = 0 }
end

local function fetchOne(st, fd, http)
    local ok, text, err = pcall(http.get, fd.url,
        "application/rss+xml, application/atom+xml, application/xml, text/xml, */*", nil, nil, RSS.TIMEOUT)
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
        for _, it in ipairs(list) do
            it.group, it.feed = fd.group, fd.title
            table.insert(st.items, it)
        end
    else
        table.insert(st.errors, fd.title .. ": " .. why)
        -- feed fora do ar: fica com as manchetes da vez anterior
        for _, it in ipairs(st.by_feed[fd.group .. "\0" .. fd.title] or {}) do table.insert(st.items, it) end
    end
end

local function finish(st)
    local items = st.items
    -- mais novas primeiro; sem data, no fim (na ordem do feed)
    for i, it in ipairs(items) do it._i = i end
    table.sort(items, function(a, b)
        if (a.time ~= nil) ~= (b.time ~= nil) then return a.time ~= nil end
        if a.time and b.time and a.time ~= b.time then return a.time > b.time end
        return a._i < b._i
    end)
    while #items > RSS.MAX_ITEMS do table.remove(items) end
    for _, it in ipairs(items) do it._i = nil end
    if st.n_ok > 0 or #items > 0 then
        lfs.mkdir(st.dir .. "/.cache")
        local tmp = RSS.cachePath(st.dir) .. ".tmp"
        local f = io.open(tmp, "wb")
        if f then
            f:write(RSS.serialize({ fetched_at = st.n_ok > 0 and st.now or (st.old and st.old.fetched_at or 0), items = items }))
            f:close()
            os.rename(tmp, RSS.cachePath(st.dir))
        else
            table.insert(st.errors, "não foi possível gravar as notícias")
        end
        RSS.invalidate()
    end
    collectgarbage("collect")
    return st.n_ok, st.errors
end

--- Baixa os feeds e grava o cache. Devolve n_ok, erros ({ "Feed: motivo" }).
--- Com `schedule` (fn → agenda fn para depois), baixa um feed por vez e
--- devolve o resultado em `done(n_ok, erros)`: a tela não trava entre um
--- feed e outro.
function RSS.fetch(dir, feeds, http, now, schedule, done)
    http = http or HttpClient
    local st = begin(dir, now)
    feeds = feeds or {}
    if not schedule then
        for _, fd in ipairs(feeds) do fetchOne(st, fd, http) end
        return finish(st)
    end
    local i = 0
    local function step()
        i = i + 1
        if i > #feeds then
            local okf, n, errs = pcall(finish, st)
            if done then done(okf and n or 0, okf and errs or { tostring(n) }) end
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
    if d < 3600 then return string.format("há %d min", math.max(1, math.floor(d / 60))) end
    if d < 86400 then return string.format("há %d h", math.floor(d / 3600)) end
    if d < 2 * 86400 then return "ontem" end
    return os.date("%d-%m", t)
end

---------------------------------------------------------------------------
-- Ler o artigo inteiro pelo RSS Reader (baixa, limpa e abre no KOReader)
---------------------------------------------------------------------------
function RSS.readerApi()
    local api = package.loaded["rssreader_external_api"]
    if type(api) == "table" then return api end
    local d = RSS.readerDir()
    if not d or not isFile(d .. "/rssreader_external_api.lua") then return nil end
    -- o KOReader costuma deixar a pasta de cada plugin no package.path; se
    -- não deixou, acrescenta (o RSS Reader carrega os módulos dele depois)
    if not (package.searchpath and package.searchpath("rssreader_external_api", package.path)) then
        package.path = d .. "/?.lua;" .. package.path
    end
    local ok, mod = pcall(require, "rssreader_external_api")
    if ok and type(mod) == "table" and mod.openSanitized then
        local oka, avail = pcall(mod.isAvailable)
        if oka and avail then return mod end
    end
    return nil
end

return RSS
