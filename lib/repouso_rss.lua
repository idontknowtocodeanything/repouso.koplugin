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
local Safe = require("repouso_safe")

local RSS = {}

RSS.PER_FEED = 6          -- manchetes guardadas por feed
RSS.MAX_ITEMS = 300       -- no total (com as guardadas dos dias anteriores)
RSS.MAX_BYTES = 600 * 1024 -- de cada resposta, no máximo
RSS.STALE_SECS = 3 * 3600 -- atualização automática no máximo a cada 3 h
RSS.keep_days = 3         -- manchetes que saíram do feed ficam guardadas por esses dias
RSS.MAX_BODY = 40 * 1024  -- texto completo de uma notícia, no máximo
RSS.FULL_ENOUGH = 1500    -- texto do feed com isso já conta como completo
RSS.MAX_PAGE = 300 * 1024 -- da página de uma notícia, no máximo (para achar o texto)
RSS.MAX_FIGURES = 6        -- 7.4: figuras por notícia (só o endereço; a imagem fica na memória)
RSS.MAX_FIGURE_BYTES = 1536 * 1024 -- uma figura maior que isso não é baixada
-- 7.1: limpeza automática (ideia do QuickRSS e do E-Ink Feeder, veja o README)
RSS.per_feed_max = 20     -- no máximo, por feed (as mais novas)
RSS.max_age_days = 14     -- notícia com data mais antiga que isso sai (0 = nunca)
RSS.KEEP_MIN = 3          -- as 3 mais novas de cada feed ficam, mesmo antigas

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
        local all = {}
        for _, g in ipairs(type(acc) == "table" and type(acc.groups) == "table" and acc.groups or {}) do
            all[#all + 1] = g
        end
        -- 7.24: os feeds fora dos grupos, num grupo com o nome da conta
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

--- 7.30: põe um endereço no fim de feeds.txt, sem tocar no que há lá. Devolve o
--- grupo em que ele ficou, ou nil e "url" | "arquivo".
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
        if not old then return nil, "arquivo" end -- não deu para ler: não grava por cima
    end
    local had = groupOf(old)
    if had then return had end
    local new = old .. ((old == "" or old:sub(-1) == "\n") and "" or "\n")
        .. (#RSS.groupsFromText(old) == 0 and "# Feeds\n" or "") .. url .. "\n"
    if not Safe.writeFile(path, new) then return nil, "arquivo" end
    return groupOf(new)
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
    Iacute = "Í", Oacute = "Ó", Uacute = "Ú", Atilde = "Ã", Otilde = "Õ", Ccedil = "Ç", uuml = "ü",
    -- 7.26: o que aparece nas receitas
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

--- Troca cada trecho de `open` (padrão) até `close` (texto) por `with`
--- (texto, ou função do trecho inteiro e do miolo). Sem fechamento, para: um
--- "<.->" do Lua recomeçaria a busca a cada abertura e travaria a tela.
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

--- Texto puro: sem CDATA, sem tags, com entidades decodificadas.
function RSS.plain(s)
    s = tostring(s or "")
    s = noCdata(s)
    -- conteúdo HTML vem escapado (&lt;p&gt;): decodifica antes de tirar as tags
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

-- corta em `n` bytes sem partir um caractere UTF-8
local function cut(s, n)
    return (s:sub(1, n):gsub("[\192-\255][\128-\191]*$", "")) .. "…"
end

--- Nome do arquivo do texto completo de uma notícia (pelo link).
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

--- A primeira etiqueta `name` inteira ("<img ...>"), ou nil.
local function openTag(s, name)
    local a = s:find("<" .. name, 1, true)
    local b = a and s:find(">", a, true)
    return b and s:sub(a, b) or nil
end

--- Link de um item Atom: o rel="alternate" ou, sem ele, o primeiro.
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
            link = atomLink(b)
        else
            link = RSS.plain(tag(b, "link") or "")
            if link == "" then link = RSS.plain(tag(b, "guid") or "") end
        end
        local date = tag(b, "pubDate") or tag(b, "dc:date") or tag(b, "updated") or tag(b, "published")
        local desc = tag(b, "description") or tag(b, "summary")
        local full = tag(b, "content:encoded") or tag(b, "content")
        -- texto completo: o conteúdo inteiro do feed, quando ele traz
        -- 7.4.1: as figuras do feed também (conteúdo completo no próprio feed)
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
-- Cache em disco (texto, uma manchete por linha)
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

--- 7.0.5: as manchetes mais recentes dos grupos escolhidos (`groups`:
--- { [nome] = true }), para o Almanaque: { {title, feed, time} } ou nil.
--- `memory_only` (no bloqueio): só o que já está na memória, sem tocar no disco.
function RSS.headlines(dir, groups, n, memory_only)
    local data
    if memory_only then data = RSS._data else data = RSS.load(dir) end
    if type(data) ~= "table" or type(data.items) ~= "table" or type(groups) ~= "table" then return nil end
    local list = {}
    for _, it in ipairs(data.items) do
        if groups[it.group] and type(it.title) == "string" and it.title:match("%S") then list[#list + 1] = it end
    end
    if #list == 0 then return nil end
    -- as mais novas primeiro (as sem data, por último, na ordem do feed)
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

--- Pasta dos textos completos (um arquivo por notícia).
function RSS.bodyDir(dir) return dir .. "/.cache/news" end
local function bodyPath(dir, key) return RSS.bodyDir(dir) .. "/" .. key .. ".txt" end

local function writeBody(dir, key, text)
    lfs.mkdir(dir .. "/.cache")
    lfs.mkdir(RSS.bodyDir(dir))
    return Safe.writeFile(bodyPath(dir, key), text)
end

--- Texto completo guardado de uma notícia (ou nil).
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
    -- ícones, logotipos, pixels de rastreio: não são figuras da notícia
    if low:match("%.svg") or low:match("%.gif") or low:match("logo") or low:match("icon")
        or low:match("avatar") or low:match("sprite") or low:match("pixel") or low:match("feedburner") then
        return nil
    end
    return src
end

--- 7.4: as figuras viram uma linha "⟦img endereço legenda⟧" (só o
--- endereço: a imagem é baixada para a memória quando você toca nela,
--- nunca guardada). Legenda: <figcaption> ou o texto alternativo (como faz
--- o Deckle). 7.4.1: também <img> solta (muitos sites e feeds não usam
--- <figure>), sem ícones nem imagens pequenas. No máximo RSS.MAX_FIGURES.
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

--- Texto do artigo numa página de notícia: os parágrafos do <article>
--- (ou do <main>, ou da página), sem menus, rodapés e scripts. nil se não
--- achar texto que pareça um artigo. Lê no máximo RSS.MAX_PAGE e procura
--- cada fechamento só nos 16 KB seguintes: uma página mal formada não trava.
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
    -- o maior <article>; sem ele, o <main>; sem ele, a página toda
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
    -- próximo fechamento de cada tag, procurado só para a frente: a página
    -- é lida uma vez (sem fechamento, não procura de novo)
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

--- 7.31: quem escreve um feed da internet não escolhe endereços da rede de casa
--- para o Kindle abrir (o roteador). Um feed que já é de casa segue como antes.
--- Devolve a conferência de cada conexão (`peer` do HttpClient) desta notícia.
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

--- Texto completo de uma notícia, na hora em que ela é aberta: o guardado
--- (do feed) se já for completo; senão baixa a página dessa notícia (só
--- ela) e guarda o artigo. Devolve texto, completo? (false = só o resumo).
--- timeout (opcional): { entre blocos, total } em segundos; na leitura
--- (6.4) é mais curto que o dos downloads em segundo plano.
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

--- Notícias que ainda não têm o texto completo guardado (mais novas
--- primeiro), para baixar aos poucos com o Wi-Fi já ligado. Cada uma é
--- tentada no máximo uma vez por sessão (página que não deixa não volta).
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

--- Baixa o texto completo de uma notícia da lista (para ler depois sem
--- internet). true se guardou o texto completo.
function RSS.prefetchOne(dir, it, http)
    if not (it and it.key) then return false end
    RSS._prefetch_tried[it.key] = true
    local ok, _, full = pcall(RSS.fullText, dir, it, http)
    return ok and full == true
end

---------------------------------------------------------------------------
-- Download
---------------------------------------------------------------------------
RSS.TIMEOUT = { 10, 20 } -- segundos: entre blocos e total, por feed
RSS.READ_TIMEOUT = { 6, 12 } -- 6.4: abrir uma notícia com você esperando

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

--- 7.1: validadores de cada feed (ETag / Last-Modified), um por linha:
--- "url<TAB>etag<TAB>last-modified". Com eles, um feed que não mudou
--- responde 304 e não manda o arquivo de novo.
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
    -- 7.1: só pergunta "mudou?" se as manchetes da vez anterior estão guardadas
    local hdr = old_items and #old_items > 0 and HttpClient.conditionalHeaders(st.validators[fd.url]) or nil
    local home -- 7.31: o próprio feed também não é mandado da internet para a rede de casa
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
            -- o texto do feed vai já para o disco (não fica na memória)
            if it.key and it.body and it.body ~= "" and not isFile(bodyPath(st.dir, it.key)) then
                pcall(writeBody, st.dir, it.key, it.body)
            end
            it.body = nil
            table.insert(st.items, it)
        end
    else
        st.new_validators[fd.url] = st.validators[fd.url] -- feed fora do ar: guarda os de antes
        table.insert(st.errors, tostring(fd.title or fd.url) .. ": " .. why)
        -- feed fora do ar: fica com as manchetes da vez anterior
        for _, it in ipairs(old_items or {}) do table.insert(st.items, it) end
    end
end

--- Junta às manchetes novas as da vez anterior que saíram do feed, se ainda
--- estão no prazo de guarda (data da notícia; sem data, a do download).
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

--- 7.1: limpeza automática. Ordena (mais novas primeiro; sem data, no fim,
--- na ordem do feed), deixa no máximo `RSS.per_feed_max` por feed, tira as
--- mais antigas que `RSS.max_age_days` (as `RSS.KEEP_MIN` mais novas de cada
--- feed sempre ficam, para um feed parado não sumir) e corta em MAX_ITEMS.
--- Devolve a lista e quantas saíram.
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

--- 7.1: apaga os textos guardados das notícias que saíram da lista e os
--- restos de gravações interrompidas (.tmp). Devolve quantos apagou.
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

--- 7.1: a mesma limpeza sem rede (uma vez por dia, com o Kindle acordado):
--- regrava a lista só se algo saiu. Devolve { items = n, files = n, keys = set }.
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

--- Baixa os feeds e grava o cache. Devolve n_ok, erros ({ "Feed: motivo" })
--- Com `schedule` (fn → agenda fn para depois), baixa um feed por vez e
--- devolve o resultado em `done(n_ok, erros)`: a tela não trava entre um
--- feed e outro.
function RSS.fetch(dir, feeds, http, now, schedule, done)
    http = http or HttpClient
    local st = begin(dir, now)
    feeds = feeds or {}
    -- 5.3.1: na 1ª falha de rede ruim, não tenta os outros feeds (cada um
    -- prenderia a tela até o tempo esgotar)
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
    local T = require("repouso_i18n").T -- 7.26: também no idioma escolhido
    if d < 3600 then return string.format(T("há %d min"), math.max(1, math.floor(d / 60))) end
    if d < 86400 then return string.format(T("há %d h"), math.floor(d / 3600)) end
    if d < 2 * 86400 then return T("ontem") end
    return os.date("%d/%m", t)
end

---------------------------------------------------------------------------
-- Ler o artigo inteiro pelo RSS Reader (baixa, limpa e abre no KOReader)
---------------------------------------------------------------------------
--- Chave de uma notícia para marcar como lida (sem \0: vai para as configurações).
function RSS.newsKey(it)
    if type(it) ~= "table" then return "" end
    return it.key or it.link or ((it.feed or "") .. " | " .. (it.title or ""))
end

return RSS
