--[[--
CalDAV calendars with user and password (4.0).

In the calendar list, the line starts with "caldav " (or "caldav+"):

    caldav https://nuvem.exemplo.com/remote.php/dav/calendars/ana/pessoal/

User and password come from the WebDAV server of KOReader's Cloud storage
with the same address (Repouso keeps no copy of the password). The plugin asks the
server only for the events of a date window (REPORT calendar-query) and joins
everything into one .ics, read like the other calendars.
]]
local HttpClient = require("repouso_http")

local CalDav = {}

CalDav.PREFIX = "caldav+"

function CalDav.isCalDav(url)
    return type(url) == "string" and url:match("^caldav%+https?://") ~= nil
end

--- "caldav https://x" or "caldav+https://x" → "caldav+https://x" (or nil).
function CalDav.normalize(line)
    if type(line) ~= "string" then return nil end
    local u = line:match("^[Cc][Aa][Ll][Dd][Aa][Vv]%s+(https?://%S+)$") or line:match("^caldav%+(https?://%S+)$")
    return u and (CalDav.PREFIX .. u) or nil
end

function CalDav.realUrl(url)
    return (tostring(url):gsub("^caldav%+", ""))
end

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- The Cloud storage server for this URL: same server
--- address (host); among several, the one whose address is most like the URL.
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

-- (also "&#233;" → "é": before, the accent vanished from the title)
local function xmlUnescape(s)
    return (require("repouso_rss").decode((s:gsub("<!%[CDATA%[(.-)%]%]>", "%1"))))
end

--- REPORT response (multistatus) → a single VCALENDAR (or nil if there are no events).
--- Time zones (VTIMEZONE) appear once each; events, all of them.
function CalDav.mergeMultistatus(xml)
    local tz_seen, tzs, events, name = {}, {}, {}, nil
    local count = 0
    for _, data in HttpClient.blocks(xml, "<[%w%-]*:?calendar%-data[^>]*>", "</[%w%-]*:?calendar%-data>") do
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
    for _, list in ipairs({ tzs, events }) do
        for _, block in ipairs(list) do out[#out + 1] = (block:gsub("\n$", "")) end
    end
    out[#out + 1] = "END:VCALENDAR\n"
    return table.concat(out, "\n"), #events
end

--- Downloads the events from `from` to `to`. Returns the .ics text or nil, error.
function CalDav.fetch(url, server, from, to, http)
    http = http or HttpClient
    local real = CalDav.realUrl(url)
    -- 7.31: the server was registered with https: the password does not go in the clear
    if server and tostring(server.address):match("^https:") then real = real:gsub("^http:", "https:") end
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
            -- valid response, without events in the window: empty calendar
            return "BEGIN:VCALENDAR\nVERSION:2.0\nEND:VCALENDAR\n"
        end
    end
    -- server without REPORT: tries downloading the whole calendar (e.g. ?export)
    local get_headers = headers.Authorization and { Authorization = headers.Authorization } or nil
    local full, gerr, gcode = http.request(real, { accept = "text/calendar, */*", headers = get_headers })
    if full and full:find("BEGIN:VCALENDAR", 1, true) then return full end
    if not full and gcode == 404 then return nil, "calendário não encontrado nesse endereço" end
    return nil, tostring(err or gerr or "o servidor não respondeu como CalDAV")
end

return CalDav
