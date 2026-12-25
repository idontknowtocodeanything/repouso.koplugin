--[[--
Simple HTTP/HTTPS (GET and PROPFIND), with KOReader timeout and redirects.
]]

local HttpClient = {}

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- Full address of a redirect ("/novo", "novo.ics", "//host/x").
local function absolute(base, loc)
    loc = tostring(loc)
    if loc:match("^%a[%w+.-]*://") then return loc end
    local scheme, host, path = base:match("^(%a+:)(//[^/?#]+)([^?#]*)")
    if not scheme then return loc end
    if loc:sub(1, 2) == "//" then return scheme .. loc end
    if loc:sub(1, 1) == "/" then return scheme .. host .. loc end
    if loc:sub(1, 1) == "?" then return scheme .. host .. (path ~= "" and path or "/") .. loc end
    return scheme .. host .. (path:match("^.*/") or "/") .. loc
end

--- An endless response would fill memory: past the limit, the download stops.
HttpClient.MAX_BODY = 24 * 1024 * 1024
local TOO_BIG = "resposta grande demais"
HttpClient.TOO_BIG, HttpClient.REFUSED = TOO_BIG, "endereço recusado"
local function limited(sink, max)
    local size = 0
    return function(chunk, err)
        size = size + (chunk and #chunk or 0)
        if size > max then return nil, TOO_BIG end
        return sink(chunk, err)
    end
end

--- 7.26: protected `fn(...)`, checking the number each connection reached before
--- sending the request: the name may answer one on the check and another here.
local function withPeer(peer, fn, ...)
    local s = require("socket").tcp()
    local class = s and (getmetatable(s) or {}).__index
    if s then s:close() end
    local real = type(class) == "table" and class.getpeername and class.connect
    if not real or require("socket.http").PROXY then return pcall(fn, ...) end
    class.connect = function(c, ...)
        local ok, err = real(c, ...)
        if not ok then return ok, err end
        local ip = c:getpeername()
        if ip and peer(ip) then return ok end
        c:close()
        return nil, HttpClient.REFUSED
    end
    local function done(...) class.connect = real; return ... end
    return done(pcall(fn, ...))
end

--- Is this IP number not on the public internet? (home network, the Kindle itself)
function HttpClient.privateIp(ip)
    local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
    if a then
        a, b, c = tonumber(a), tonumber(b), tonumber(c)
        return a == 0 or a == 10 or a == 127 or a >= 224 or (a == 169 and b == 254)
            or (a == 100 and b >= 64 and b <= 127)
            or (a == 172 and b >= 16 and b <= 31) or (a == 192 and (b == 168 or b == 0 and (c == 0 or c == 2)))
            or (a == 198 and (b == 18 or b == 19 or b == 51 and c == 100)) or (a == 203 and b == 0 and c == 113)
    end
    ip = ip:lower() -- IPv6: only the public range, without the tunnels that hide an IPv4
    return not ip:match("^[23]%x%x%x:") or ip:match("^2002:") ~= nil or ip:match("^2001:0*:") ~= nil
        or ip:match("^2001:0?db8:") ~= nil
end

--- The addresses of a name.
function HttpClient.lookup(host)
    local ok, list = pcall(function() return require("socket").dns.getaddrinfo(host) end)
    local out = {}
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do out[#out + 1] = e.addr end
    return out
end

--- 7.31: is this address's server on the home network?
function HttpClient.isHome(url)
    local host = hostOf(url):gsub("^.*@", "")
    host = host:match("^%[(.-)%]") or host:gsub(":%d*$", "")
    if host == "" then return false end
    if host:find("^[%d%.]+$") or host:find(":", 1, true) then return HttpClient.privateIp(host) end
    for _, ip in ipairs(HttpClient.lookup(host)) do if HttpClient.privateIp(ip) then return true end end
    return false
end

-- 7.24: the last name in the path ("/dav/Minha%20nota.md?x" → "Minha nota.md")
local function lastName(u)
    local path = tostring(u):match("^%a+://[^/?#]*([^?#]*)") or ""
    return (path:gsub("/+$", ""):match("[^/]*$"):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local READS = { GET = true, HEAD = true, OPTIONS = true, PROPFIND = true, REPORT = true }

--- 7.24: may this request go to the new address? One carrying content does not leave
--- the server or go in the clear. A write follows only to the same name (the
--- folder moved, the trailing slash): to another name it is the login page.
local function mayFollow(opts, code, from, to, same)
    if READS[opts.method or "GET"] then return same or not opts.body end
    return same and code ~= 303 and lastName(from) == lastName(to)
end

--- 7.24: is a write's response a page (the server's login page)?
local function isPage(text)
    local head = text:sub(1, 1024):lower()
    return head:find("<!doctype html", 1, true) ~= nil or head:find("<html", 1, true) ~= nil
end

--- HTTP request. opts: method ("GET"), accept, headers (e.g. WebDAV
--- Authorization), body (text), ok_codes (other accepted codes, e.g. 201 and 204
--- on a PUT), max_body (response limit), follow (function: follow this
--- redirect?), peer (function: accept this IP number?).
--- Accepts 200 and 207 (PROPFIND). Returns body, nil, code, headers. On a redirect
--- to ANOTHER server the extra headers are dropped (the password does not leak).
---------------------------------------------------------------------------
-- 5.3.1: weak network. A NETWORK failure (no response from the server: timed
-- out, server not found, no route) opens the "circuit breaker": for
-- DOWN_SECS, background requests (`HttpClient.background`) give up
-- at once, without waiting the whole time again and without holding the screen. Requests
-- you made (Update, Done...) keep trying. Any response
-- from the server (even an HTTP error) closes the breaker.
---------------------------------------------------------------------------
HttpClient.DOWN_SECS = 300
HttpClient.WEAK_TEXT = "conexão fraca ou sem internet"

function HttpClient.isDown(now)
    local left = HttpClient.down_until and HttpClient.down_until - (now or os.time()) or 0
    return left > 0 and left <= HttpClient.DOWN_SECS + 60 -- 7.31: more than this, the Kindle time came back
end

--- Error that indicates a bad network in general (not just one server down).
local WEAK = { "[Tt]imeout", "[Uu]nreachable", "[Nn]o route", "[Tt]emporary failure", "[Nn]etwork is down" }
function HttpClient.isWeakError(err)
    err = tostring(err or "")
    for _, p in ipairs(WEAK) do if err:find(p) then return true end end
    return false
end

--- Records a network failure. Opens the breaker on a bad-network error
--- (timed out, no route) or on the 2nd failure in a row: a single nonexistent
--- server (e.g. wrong calendar address) does not stop the rest.
function HttpClient.markDown(err, now)
    now = now or os.time()
    HttpClient.fail_streak = (HttpClient.fail_streak or 0) + 1
    HttpClient.last_err = tostring(err or "falha de rede")
    if HttpClient.isWeakError(err) or HttpClient.fail_streak >= 2 then
        HttpClient.down_until = now + HttpClient.DOWN_SECS
        HttpClient.down_err = HttpClient.last_err
        HttpClient.down_count = (HttpClient.down_count or 0) + 1
        -- 7.0.7: failures in a row (even with Wi-Fi reconnecting between them)
        HttpClient.bad_streak = (HttpClient.bad_streak or 0) + 1
        HttpClient.bad_at = now
    end
end

--- 7.0.7: after 2 or more drops in a row, the automatic update
--- waits 15 min, 30 min, 1 h, up to 2 h. A server response resets it.
HttpClient.BACKOFF_BASE, HttpClient.BACKOFF_MAX = 900, 7200
function HttpClient.backoff(now)
    local n = HttpClient.bad_streak or 0
    if n < 2 or not HttpClient.bad_at then return false end
    local wait = math.min(HttpClient.BACKOFF_MAX, HttpClient.BACKOFF_BASE * 2 ^ (n - 2))
    return require("repouso_safe").since(HttpClient.bad_at, now) < wait
end

function HttpClient.markUp()
    HttpClient.down_until, HttpClient.down_err, HttpClient.fail_streak = nil, nil, 0
end

--- Mark for `failedSince`: did the network drop (breaker open) since the mark?
--- Serves to stop a series of requests at the 1st network failure.
--- 5.9: the network state, to carry from one process to another.
local STATE_KEYS =
    { "down_until", "down_err", "down_count", "fail_streak", "last_err", "skipped", "bad_streak", "bad_at" }
function HttpClient.state()
    local s = {}
    for _, k in ipairs(STATE_KEYS) do s[k] = HttpClient[k] end
    s.up = HttpClient.down_until == nil or nil
    s.cert = require("repouso_tls").waiting -- 7.31: who stopped because of the certificate
    return s
end
function HttpClient.applyState(s)
    if type(s) ~= "table" then return end
    for _, k in ipairs(STATE_KEYS) do HttpClient[k] = s[k] end
    for k, t in pairs(type(s.cert) == "table" and s.cert or {}) do require("repouso_tls").waiting[k] = t end
end

function HttpClient.mark() return HttpClient.down_count or 0 end
function HttpClient.failedSince(mark, now)
    return (HttpClient.down_count or 0) > (mark or 0) and HttpClient.isDown(now)
end

--- Runs fn(...) as a background request (gives up at once with the
--- breaker open and uses short times). Restores the state even on error.
function HttpClient.inBackground(timeout, fn, ...)
    local prev_bg, prev_to = HttpClient.background, HttpClient.default_timeout
    HttpClient.background = true
    if timeout then HttpClient.default_timeout = timeout end
    local res
    local function pack(...) res = { n = select("#", ...), ... } end
    pack(pcall(fn, ...))
    HttpClient.background, HttpClient.default_timeout = prev_bg, prev_to
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2, res.n)
end

function HttpClient.request(url, opts, redirects)
    opts = opts or {}
    redirects = redirects or 0
    if HttpClient.background and HttpClient.isDown() then
        HttpClient.skipped = (HttpClient.skipped or 0) + 1
        return nil, HttpClient.WEAK_TEXT .. " (tenta de novo em alguns minutos)"
    end
    local ltn12 = require("ltn12")
    require("socket")
    local ok_su, socketutil = pcall(require, "socketutil")
    local requester
    if url:match("^https://") then
        local ok, https = pcall(require, "ssl.https")
        requester = ok and https or require("socket.http")
    else
        requester = require("socket.http")
    end
    local block, total = 10, 30
    if ok_su then
        -- opts.timeout = { between blocks, total } (e.g. feeds, shorter)
        local to = type(opts.timeout) == "table" and opts.timeout or HttpClient.default_timeout
        block = to and to[1] or socketutil.LARGE_BLOCK_TIMEOUT
        total = to and to[2] or socketutil.LARGE_TOTAL_TIMEOUT
        socketutil:set_timeout(block, total)
    end
    local sink = {}
    -- socketutil's sink enforces the TOTAL time (30 s); with ltn12.sink.table
    -- only the time between blocks counts, and a slow server would hold the screen forever
    local sink_fn = (ok_su and socketutil.table_sink) and socketutil.table_sink(sink) or ltn12.sink.table(sink)
    local h = { ["User-Agent"] = "KOReader-Repouso/4.0", ["Accept"] = opts.accept or "*/*" }
    for k, v in pairs(opts.headers or {}) do h[k] = v end
    if opts.body then h["Content-Length"] = tostring(#opts.body) end
    -- 7.21: certificate checked before sending the password (repouso_tls.lua)
    local okg, create, cert = false, nil, nil
    if url:match("^https://") then
        okg, create, cert = pcall(function()
            return require("repouso_tls").guard(url, h.Authorization ~= nil, block, total)
        end)
    end
    if okg and create then requester = require("socket.http") else create = nil end
    local call = opts.peer and function(...) return withPeer(opts.peer, ...) end or pcall
    local ok_req, res_or_err, code, headers = call(requester.request, {
        create = create,
        url = url,
        method = opts.method or "GET",
        sink = limited(sink_fn, opts.max_body or HttpClient.MAX_BODY),
        source = opts.body and ltn12.source.string(opts.body) or nil,
        headers = h,
        redirect = false,
    })
    if ok_su then socketutil:reset_timeout() end
    if create and cert.refused then -- the network is fine
        if cert.github then return nil, require("repouso_tls").GITHUB_TEXT end
        return nil, "o certificado do servidor não confere (" .. cert.refused .. "): veja em Testar configuração"
    end
    if not ok_req then HttpClient.markDown(res_or_err); return nil, tostring(res_or_err) end
    -- the network is fine
    if res_or_err == nil and (code == TOO_BIG or code == HttpClient.REFUSED) then return nil, code end
    if res_or_err == nil then
        -- e.g. "timeout", "host not found", "sink timeout": no response
        HttpClient.markDown(code)
        return nil, tostring(code or "falha de rede")
    end
    code = tonumber(code)
    if code then HttpClient.markUp(); HttpClient.bad_streak, HttpClient.bad_at = nil, nil end
    local location, moved = headers and (headers.location or headers.Location), false
    if code and code >= 300 and code < 400 and location and redirects < 5 then
        location = absolute(url, location)
        -- 7.3: and without falling from https to http (the password would go in the clear)
        local downgrade = tostring(url):lower():match("^https:") and tostring(location):lower():match("^http:")
        local same = hostOf(location) == hostOf(url) and not downgrade
        -- 7.26: the caller checks each new address (recipes: public sites only)
        if opts.follow and not opts.follow(location) then return nil, HttpClient.REFUSED end
        if mayFollow(opts, code, url, location, same) then
            local next_opts = {}
            for k, v in pairs(opts) do next_opts[k] = v end
            if not same then next_opts.headers = nil end
            return HttpClient.request(location, next_opts, redirects + 1)
        end
        moved = true
    end
    if code == 200 and not READS[opts.method or "GET"] and isPage(table.concat(sink)) then
        return nil, "o servidor respondeu com uma página, e nada foi gravado", code, headers
    end
    local accepted = code == 200 or code == 207
    -- 7.1: conditional request: 304 = "not changed" (the caller uses what it has)
    if code == 304 and (h["If-None-Match"] or h["If-Modified-Since"]) then accepted = true end
    for _, c in ipairs(opts.ok_codes or {}) do if code == c then accepted = true end end
    if not accepted and moved then
        return nil, "o servidor mandou para outro endereço (HTTP " .. code .. "): confira o endereço", code, headers
    end
    if not accepted then
        return nil, "HTTP " .. tostring(code), code, headers
    end
    -- the 4th value is the response headers (ETag to write safely)
    return table.concat(sink), nil, code, headers
end

--- GET (request shortcut). timeout: { between blocks, total } optional; peer: see request.
function HttpClient.get(url, accept, redirects, extra_headers, timeout, peer)
    return HttpClient.request(url, { accept = accept, headers = extra_headers, timeout = timeout, peer = peer }, redirects)
end

--- 7.1: "do not download again if unchanged". The previous response's validators
--- ({ etag, lm }) become headers of the next request; with 304 the
--- server does not send the file again (less network, less battery).
function HttpClient.conditionalHeaders(v, extra)
    local h = {}
    for k, x in pairs(extra or {}) do h[k] = x end
    if type(v) == "table" then
        if type(v.etag) == "string" and v.etag ~= "" then h["If-None-Match"] = v.etag end
        if type(v.lm) == "string" and v.lm ~= "" then h["If-Modified-Since"] = v.lm end
    end
    return next(h) and h or nil
end

--- The validators of a response (or nil, if the server does not send them).
function HttpClient.validatorsOf(headers)
    if type(headers) ~= "table" then return nil end
    local etag, lm
    for k, x in pairs(headers) do
        local lk = tostring(k):lower()
        if lk == "etag" then etag = tostring(x) elseif lk == "last-modified" then lm = tostring(x) end
    end
    if not etag and not lm then return nil end
    -- no line breaks (goes into a one-line file)
    return { etag = etag and etag:gsub("[\r\n\t]", "") or nil, lm = lm and lm:gsub("[\r\n\t]", "") or nil }
end

--- Validators file: one line "etag<TAB>last-modified".
function HttpClient.readValidators(path)
    local f = path and io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*l") or ""
    f:close()
    local etag, lm = s:match("^([^\t]*)\t?([^\t]*)")
    if (etag or "") == "" and (lm or "") == "" then return nil end
    return { etag = etag ~= "" and etag or nil, lm = lm ~= "" and lm or nil }
end

function HttpClient.writeValidators(path, v)
    if not v then os.remove(path); return end
    local line = (v.etag or "") .. "\t" .. (v.lm or "")
    local cur = HttpClient.readValidators(path)
    if cur and (cur.etag or "") .. "\t" .. (cur.lm or "") == line then return end
    local f = io.open(path, "wb")
    if f then f:write(line, "\n"); f:close() end
end

--- Base64 (for WebDAV basic authentication), no dependencies.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function HttpClient.base64(data)
    return ((data:gsub(".", function(x)
        local r, b = "", x:byte()
        for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and "1" or "0") end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
        if #x < 6 then return "" end
        local c = 0
        for i = 1, 6 do c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0) end
        return B64:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#data % 3 + 1])
end

--- Authorization: Basic header for user and password.
function HttpClient.basicAuth(user, pass)
    return { Authorization = "Basic " .. HttpClient.base64(tostring(user or "") .. ":" .. tostring(pass or "")) }
end

--- 7.31: each span from `open` to `close` (patterns): whole and only the inside. No
--- closing, stop: an "<open>.-<close>" would restart at every opening and freeze.
function HttpClient.blocks(xml, open, close)
    xml = tostring(xml or "")
    local pos = 1
    return function()
        local a, b = xml:find(open, pos)
        local c, d
        if a then c, d = xml:find(close, b + 1) end
        if not c then return nil end
        pos = d + 1
        return xml:sub(a, d), xml:sub(b + 1, c - 1)
    end
end

--- Decodes JSON with the module available in KOReader.
function HttpClient.decodeJSON(text)
    if not text then return nil end
    local ok, rapidjson = pcall(require, "rapidjson")
    if ok and rapidjson and rapidjson.decode then
        local ok2, data = pcall(rapidjson.decode, text)
        if ok2 and data then return data end
    end
    local ok3, json = pcall(require, "json")
    if ok3 and json and json.decode then
        local ok4, data = pcall(json.decode, text)
        if ok4 then return data end
    end
    return nil
end

function HttpClient.urlEncode(s)
    return (tostring(s):gsub("[^%w%-%._~]", function(c)
        return string.format("%%%02X", c:byte())
    end))
end

return HttpClient
