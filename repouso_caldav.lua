--[[--
Calendários CalDAV com usuário e senha (4.0).

Na lista de calendários, a linha começa com "caldav " (ou "caldav+"):

    caldav https://nuvem.exemplo.com/remote.php/dav/calendars/ana/pessoal/

Usuário e senha vêm do servidor WebDAV do Armazenamento em nuvem do KOReader
com o mesmo endereço (o Repouso não guarda cópia da senha). O plugin pede ao
servidor só os eventos de uma janela de datas (REPORT calendar-query) e junta
tudo num .ics, lido como os outros calendários.
]]
local HttpClient = require("repouso_http")

local CalDav = {}

CalDav.PREFIX = "caldav+"

function CalDav.isCalDav(url)
    return type(url) == "string" and url:match("^caldav%+https?://") ~= nil
end

--- "caldav https://x" ou "caldav+https://x" → "caldav+https://x" (ou nil).
function CalDav.normalize(line)
    if type(line) ~= "string" then return nil end
    local u = line:match("^[Cc][Aa][Ll][Dd][Aa][Vv]%s+(https?://%S+)$") or line:match("^caldav%+(https?://%S+)$")
    return u and (CalDav.PREFIX .. u) or nil
end

function CalDav.realUrl(url)
    return (tostring(url):gsub("^caldav%+", ""))
end

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- O servidor do Armazenamento em nuvem para esta URL: mesmo endereço do
--- servidor (host); entre vários, o de endereço mais parecido com a URL.
function CalDav.findServer(url, servers)
    local real = CalDav.realUrl(url)
    local best, best_len = nil, -1
    for _, s in ipairs(servers or {}) do
        if hostOf(s.address) == hostOf(real) then
            local n = 0
            local a = s.address
            while n < #a and n < #real and a:byte(n + 1) == real:byte(n + 1) do n = n + 1 end
            if n > best_len then best, best_len = s, n end
        end
    end
    return best
end

local function utc(t) return os.date("!%Y%m%dT%H%M%SZ", t) end

function CalDav.reportBody(from, to)
    return '<?xml version="1.0" encoding="utf-8"?>'
        .. '<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
        .. '<d:prop><c:calendar-data/></d:prop>'
        .. '<c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT">'
        .. '<c:time-range start="' .. utc(from) .. '" end="' .. utc(to) .. '"/>'
        .. '</c:comp-filter></c:comp-filter></c:filter></c:calendar-query>'
end

local function xmlUnescape(s)
    return (s:gsub("<!%[CDATA%[(.-)%]%]>", "%1"):gsub("&#(%d+);", function(n)
        n = tonumber(n)
        return n and n < 128 and string.char(n) or ""
    end):gsub("&#x(%x+);", function(n)
        n = tonumber(n, 16)
        return n and n < 128 and string.char(n) or ""
    end):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&apos;", "'"):gsub("&amp;", "&"))
end

--- Resposta do REPORT (multistatus) → um só VCALENDAR (ou nil se não houver eventos).
--- Os fusos (VTIMEZONE) aparecem uma vez cada; os eventos, todos.
function CalDav.mergeMultistatus(xml)
    local tz_seen, tzs, events, name = {}, {}, {}, nil
    local count = 0
    for data in tostring(xml or ""):gmatch("<[%w%-]*:?calendar%-data[^>]*>(.-)</[%w%-]*:?calendar%-data>") do
        count = count + 1
        local ics = xmlUnescape(data):gsub("\r\n", "\n")
        name = name or ics:match("\nX%-WR%-CALNAME:([^\n]*)")
        for tz in ics:gmatch("BEGIN:VTIMEZONE\n.-END:VTIMEZONE\n?") do
            local id = tz:match("\nTZID[^:\n]*:([^\n]*)") or tz
            if not tz_seen[id] then tz_seen[id] = true; tzs[#tzs + 1] = tz end
        end
        for ev in ics:gmatch("BEGIN:VEVENT\n.-END:VEVENT\n?") do events[#events + 1] = ev end
    end
    if count == 0 then return nil end
    local out = { "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Repouso//CalDAV//PT" }
    if name and name ~= "" then out[#out + 1] = "X-WR-CALNAME:" .. name end
    local body = table.concat(out, "\n") .. "\n"
    for _, tz in ipairs(tzs) do body = body .. tz:gsub("\n?$", "\n") end
    for _, ev in ipairs(events) do body = body .. ev:gsub("\n?$", "\n") end
    return body .. "END:VCALENDAR\n", #events
end

--- Baixa os eventos de from a to. Devolve o texto .ics ou nil, erro.
function CalDav.fetch(url, server, from, to, http)
    http = http or HttpClient
    local real = CalDav.realUrl(url)
    local headers = { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
    if server and server.username and server.username ~= "" then
        headers.Authorization = HttpClient.basicAuth(server.username, server.password).Authorization
    end
    local text, err, code = http.request(real, { method = "REPORT", accept = "application/xml, text/xml",
        headers = headers, body = CalDav.reportBody(from, to) })
    if code == 401 or code == 403 then
        return nil, "usuário ou senha recusados (HTTP " .. code .. "): confira o servidor no Armazenamento em nuvem"
    end
    if text then
        local ics = CalDav.mergeMultistatus(text)
        if ics then return ics end
        if text:find("multistatus", 1, true) then
            -- resposta válida, sem eventos na janela: calendário vazio
            return "BEGIN:VCALENDAR\nVERSION:2.0\nEND:VCALENDAR\n"
        end
    end
    -- servidor sem REPORT: tenta baixar o calendário inteiro (ex.: ?export)
    local get_headers = headers.Authorization and { Authorization = headers.Authorization } or nil
    local full, gerr, gcode = http.request(real, { accept = "text/calendar, */*", headers = get_headers })
    if full and full:find("BEGIN:VCALENDAR", 1, true) then return full end
    if not full and gcode == 404 then return nil, "calendário não encontrado nesse endereço" end
    return nil, tostring(err or gerr or "o servidor não respondeu como CalDAV")
end

return CalDav
