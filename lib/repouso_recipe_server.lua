--[[--
7.26: the small server of "Receber do celular ›" (repouso_recipe_receive.lua).

Serves a single page, on the home network, and only with the code window open:

- The address carries a secret drawn at each opening; without it, the reply is empty.
- Only accepts what comes from the page itself (Host and Origin checked: another site
  open on the phone cannot send anything).
- Any free port, only on the Wi-Fi address. On the Kindle, the firewall opens for
  it and closes along; what a KOReader crash leaves is removed at the next opening.
- Never waits for the network: KOReader calls `waitEvent` on each turn (up to 20 per
  second) and each call only reads and writes what is already possible.
]]
local Server = {
    MAX_BODY = 64 * 1024,
    MAX_HEAD = 8 * 1024,
    MAX_CONN = 8,
    HEAD_SECS = 5, BODY_SECS = 15, SEND_SECS = 10,
    DRAIN_SECS = 1, MAX_DRAIN = 512 * 1024, -- reads the rest before closing, otherwise the reply is lost
    IDLE_SECS = 600,                        -- unused, closes on its own
    CHECK_SECS = 5,                         -- checks whether the Kindle is still on the same network
    MARK = "/tmp/repouso-receber",          -- the rule open now (vanishes on reboot, like the rule)
}
Server.__index = Server
local active = {}

local function socket() return require("socket") end

-- programs KOReader opens (SSH, commands) do not inherit the connection
local function private(sock)
    pcall(function()
        local ffi = require("ffi")
        pcall(ffi.cdef, "int fcntl(int fd, int cmd, ...);")
        ffi.C.fcntl(sock:getfd(), 2, ffi.cast("int", 1)) -- F_SETFD, FD_CLOEXEC
    end)
end

-- also closes for whoever has a copy: the task another plugin started with the window open
local function close(sock)
    pcall(function()
        local ffi = require("ffi")
        pcall(ffi.cdef, "int shutdown(int fd, int how);")
        ffi.C.shutdown(sock:getfd(), 2)
    end)
    pcall(sock.close, sock)
end

--- Seconds that don't go backwards when the clock is set.
function Server.now()
    local ok, time = pcall(require, "ui/time")
    if ok and type(time) == "table" and time.now and time.to_s then return time.to_s(time.now()) end
    return socket().gettime()
end

--- The Kindle's Wi-Fi address, or nil. (UDP setpeername sends nothing: only asks the system.)
function Server.address()
    local s = (socket().udp4 or socket().udp)()
    if not s then return nil end
    local ok = s:setpeername("198.51.100.1", 9)
    local ip = ok and s:getsockname() or nil
    s:close()
    local a, b = tostring(ip):match("^(%d+)%.(%d+)%.%d+%.%d+$")
    a, b = tonumber(a), tonumber(b)
    -- private networks only: with a public address, anyone would reach the page
    local home = a and (a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31)
        or (a == 100 and b >= 64 and b <= 127) or (a == 169 and b == 254))
    return home and ip or nil
end

-- 16 random letters and numbers (80 bits), without the confusable ones
local ALPHABET = "abcdefghijkmnpqrstuvwxyz23456789"
function Server.secret()
    local f = io.open("/dev/urandom", "rb")
    local raw = f and f:read(16)
    if f then f:close() end
    if not raw or #raw < 16 then return nil end
    local s = raw:gsub(".", function(c)
        local i = c:byte() % 32 + 1
        return ALPHABET:sub(i, i)
    end)
    return (s:gsub("(....)(....)(....)(....)", "%1-%2-%3-%4"))
end

---------------------------------------------------------------------------
-- Firewall (only the Kindle has one)
---------------------------------------------------------------------------
-- waits for the command (milliseconds, only on open and close): in the background, closing
-- could run ahead of opening
function Server.execute(cmd) return os.execute(cmd) end -- firewall
function Server.needsFirewall()
    local ok, Device = pcall(require, "device")
    return ok and Device.isKindle and Device:isKindle() or false
end

local function rules(op, ip, port)
    local out = {}
    for i, r in ipairs({
        string.format("INPUT -p tcp -d %s --dport %d -m conntrack --ctstate NEW,ESTABLISHED", ip, port),
        string.format("OUTPUT -p tcp -s %s --sport %d -m conntrack --ctstate ESTABLISHED", ip, port),
    }) do
        out[i] = "iptables -" .. op .. " " .. r .. " -j ACCEPT 2>/dev/null"
    end
    Server.execute(table.concat(out, "; "))
end

--- Removes the rule a KOReader crash left (only ours: address and port are recorded).
function Server.sweep()
    local f = io.open(Server.MARK, "r")
    if not f then return end
    local ip, port = tostring(f:read(64) or ""):match("^(%d+%.%d+%.%d+%.%d+) (%d+)$")
    f:close()
    if ip and #port <= 5 then rules("D", ip, tonumber(port)) end
    os.remove(Server.MARK)
end

---------------------------------------------------------------------------
-- Open and close
---------------------------------------------------------------------------
--- o: { page = function(nonce) → html; post = function(text, n) → n; status = function(n) → JSON or nil;
--- on_stop = function(reason) }. Returns the server (with `url`), or nil and the reason.
function Server.start(o)
    local self = setmetatable({ o = o, conns = {} }, Server)
    self.ip, self.key = Server.address(), Server.secret()
    if not self.ip then return nil, "rede" end
    if not self.key then return nil, "segredo" end
    local l = (socket().tcp4 or socket().tcp)()
    if not l then return nil, "porta" end
    private(l)
    l:settimeout(0)
    local port = l:bind(self.ip, 0) and l:listen(Server.MAX_CONN) and select(2, l:getsockname())
    self.port = tonumber(port)
    if not self.port then l:close(); return nil, "porta" end
    self.listener = l
    self.host = self.ip .. ":" .. self.port
    self.path = "/" .. self.key
    self.url = "http://" .. self.host .. self.path
    self.used, self.checked = Server.now(), Server.now()
    active[self] = true
    local ok, err = pcall(self.expose, self)
    if not ok then -- nothing stays half open
        o.on_stop = nil
        self:stop("erro")
        error(err, 0)
    end
    return self
end

function Server:expose()
    require("ui/uimanager"):insertZMQ(self)
    if Server.needsFirewall() then
        Server.sweep()
        self.rule = true
        local f = io.open(Server.MARK, "w") -- recorded before opening: a crash midway does not forget it
        if f then f:write(self.ip .. " " .. self.port); f:close() end
        rules("A", self.ip, self.port)
    end
end

--- Closes everything. Can be called more than once (KOReader also calls it, on exit).
function Server:stop(why)
    if self.closed then return end
    self.closed = true
    active[self] = nil
    for _, c in ipairs(self.conns) do close(c.sock) end
    self.conns = {}
    close(self.listener)
    if self.rule then
        rules("D", self.ip, self.port)
        os.remove(Server.MARK)
    end
    pcall(function() require("ui/uimanager"):removeZMQ(self) end)
    if self.o.on_stop then self.o.on_stop(why) end
end

--- In the separate process (repouso_bg.lua): drops the connection copies, otherwise the
--- port would stay open until the download ends. The firewall is KOReader's.
function Server.inChild()
    for s in pairs(active) do
        s.closed = true
        for _, c in ipairs(s.conns) do pcall(c.sock.close, c.sock) end
        pcall(s.listener.close, s.listener)
    end
    active = {}
end

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------
local STATUS = { [200] = "OK", [400] = "Bad Request", [403] = "Forbidden", [404] = "Not Found",
    [405] = "Method Not Allowed", [411] = "Length Required", [413] = "Payload Too Large" }

local function answer(c, code, kind, body, csp)
    body = body or ""
    c.out = table.concat({ "HTTP/1.1 " .. code .. " " .. STATUS[code],
        "Content-Type: " .. (kind or "text/plain") .. "; charset=utf-8", "Content-Length: " .. #body,
        "Connection: close", "Cache-Control: no-store", "Referrer-Policy: no-referrer",
        "X-Content-Type-Options: nosniff", "X-Frame-Options: DENY", "Cross-Origin-Resource-Policy: same-origin",
        "Content-Security-Policy: " .. (csp or "default-src 'none'; frame-ancestors 'none'"),
        "", "" }, "\r\n") .. body
    c.at, c.step, c.limit, c.buf = 1, "send", Server.now() + Server.SEND_SECS, nil
end

-- the start of the request: { method, path, h }, or nil if not well-formed HTTP
local function parseHead(head)
    local first, rest = head:match("^([^\r\n]*)\r\n(.*)$")
    local method, path = tostring(first):match("^(%u+) (/[%w%-/%.]*) HTTP/1%.[01]$")
    if not method then return nil end
    local h = {}
    for l in rest:gmatch("([^\r\n]+)\r\n") do
        local k, v = l:match("^([%w%-_]+):[ \t]*(.-)[ \t]*$")
        if not k then return nil end
        k = k:lower()
        if h[k] and (k == "host" or k == "origin" or k == "content-length") then return nil end
        h[k] = v
    end
    return { method = method, path = path, h = h }
end

-- checks everything before reading the text; `true` if the body is still to be read
function Server:check(c, r)
    local h = r.h
    if h.host ~= self.host then return answer(c, 403) end
    if r.path ~= self.path and r.path:sub(1, #self.path + 1) ~= self.path .. "/" then return answer(c, 404) end
    r.n = r.path:match("/(%d%d?%d?)$")
    if r.path ~= self.path and r.path ~= self.path .. "/" .. tostring(r.n) then return answer(c, 404) end
    r.n = tonumber(r.n)
    if r.method == "GET" then
        self.used = Server.now()
        if r.n then
            local body = self.o.status(r.n)
            return answer(c, body and 200 or 404, "application/json", body)
        end
        local nonce = (Server.secret() or self.key):gsub("%-", "")
        return answer(c, 200, "text/html", self.o.page(nonce),
            "default-src 'none'; style-src 'nonce-" .. nonce .. "'; script-src 'nonce-" .. nonce .. "'; "
            .. "connect-src 'self'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'")
    end
    if r.method ~= "POST" then return answer(c, 405) end
    if h.origin ~= "http://" .. self.host or (h["sec-fetch-site"] or "same-origin") ~= "same-origin" then
        return answer(c, 403)
    end
    local size = h["content-length"]
    if h["transfer-encoding"] or not (size and size:find("^%d+$")) then return answer(c, 411) end
    r.size = tonumber(size)
    if r.size > Server.MAX_BODY then return answer(c, 413) end
    return true
end

local function read(c, n)
    local data, err, part = c.sock:receive(n)
    data = data or part or ""
    return data, err ~= nil and err ~= "timeout"
end

-- one step of a connection; false when it has ended
function Server:pump(c, now)
    if c.step == "head" then
        local data, gone = read(c, Server.MAX_HEAD)
        c.buf = c.buf .. data
        local e = c.buf:find("\r\n\r\n", 1, true)
        if e and e <= Server.MAX_HEAD then
            local r = parseHead(c.buf:sub(1, e + 1))
            if not r then
                answer(c, 400)
            elseif self:check(c, r) then
                local rest = c.buf:sub(e + 4)
                c.step, c.req, c.parts, c.got, c.buf = "body", r, { rest }, #rest, nil
                c.limit = now + Server.BODY_SECS
            end
        elseif gone then
            return false
        elseif #c.buf >= Server.MAX_HEAD or (#c.buf >= 8 and not c.buf:find("^%u+ /")) then
            answer(c, 400)
        end
    end
    if c.step == "body" then
        local left = c.req.size - c.got
        if left > 0 then
            local data, gone = read(c, left)
            c.parts[#c.parts + 1], c.got = data, c.got + #data
            if gone and #data < left then return false end
        end
        if c.got >= c.req.size then
            local text = table.concat(c.parts):sub(1, c.req.size)
            c.parts = nil
            self.used = now
            local n = self.o.post(text, c.req.n)
            if self.closed then return false end
            answer(c, 200, "application/json", self.o.status(n))
        end
    end
    if c.step == "send" then
        local last, _, part = c.sock:send(c.out, c.at)
        if not last and _ ~= "timeout" then return false end
        c.at = (last or part or c.at - 1) + 1
        if c.at > #c.out then
            pcall(c.sock.shutdown, c.sock, "send")
            c.step, c.out, c.limit, c.got = "drain", nil, now + Server.DRAIN_SECS, 0
        end
    end
    if c.step == "drain" then
        local data, gone = read(c, Server.MAX_BODY)
        c.got = c.got + #data
        if gone or c.got > Server.MAX_DRAIN then return false end
    end
    return now < c.limit
end

function Server:tick()
    local now = Server.now()
    if now - self.used > Server.IDLE_SECS then return self:stop("parado") end
    if now - self.checked >= Server.CHECK_SECS then
        self.checked = now
        if Server.address() ~= self.ip then return self:stop("rede") end
    end
    for _ = 1, 4 do
        local s = self.listener:accept()
        if not s then break end
        s:settimeout(0)
        private(s)
        if #self.conns >= Server.MAX_CONN then -- full: the oldest that hasn't asked for anything goes
            local old
            for i, c in ipairs(self.conns) do if c.step == "head" then old = i; break end end
            if old then table.remove(self.conns, old).sock:close() end
        end
        if #self.conns < Server.MAX_CONN then
            self.conns[#self.conns + 1] = { sock = s, step = "head", buf = "", limit = now + Server.HEAD_SECS }
        else
            s:close()
        end
    end
    for i = #self.conns, 1, -1 do
        local c = self.conns[i]
        local alive = self:pump(c, now)
        if self.closed then return end
        if not alive then c.sock:close(); table.remove(self.conns, i) end
    end
end

--- Called by KOReader on each turn. An error here closes everything, and KOReader goes on.
function Server:waitEvent()
    if self.closed then return nil end
    local ok, err = pcall(self.tick, self)
    if ok then return nil end
    pcall(function() require("repouso_log").err("receber do celular: " .. tostring(err)) end)
    self:stop("erro")
    return nil
end

return Server
