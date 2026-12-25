--[[--
HTTP/HTTPS simples (GET e PROPFIND), com timeout do KOReader e redirecionamentos.
]]

local HttpClient = {}

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- Endereço completo de um redirecionamento ("/novo", "novo.ics", "//host/x").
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

--- Uma resposta sem fim encheria a memória: passou do limite, o download para.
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

--- 7.26: `fn(...)` protegido, conferindo o número a que cada conexão chegou antes
--- de mandar o pedido: o nome pode responder um na conferência e outro aqui.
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

--- Este número de IP não é da internet pública? (a rede de casa, o próprio Kindle)
function HttpClient.privateIp(ip)
    local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
    if a then
        a, b, c = tonumber(a), tonumber(b), tonumber(c)
        return a == 0 or a == 10 or a == 127 or a >= 224 or (a == 169 and b == 254)
            or (a == 100 and b >= 64 and b <= 127)
            or (a == 172 and b >= 16 and b <= 31) or (a == 192 and (b == 168 or b == 0 and (c == 0 or c == 2)))
            or (a == 198 and (b == 18 or b == 19 or b == 51 and c == 100)) or (a == 203 and b == 0 and c == 113)
    end
    ip = ip:lower() -- IPv6: só a faixa pública, sem os túneis que escondem um IPv4
    return not ip:match("^[23]%x%x%x:") or ip:match("^2002:") ~= nil or ip:match("^2001:0*:") ~= nil
        or ip:match("^2001:0?db8:") ~= nil
end

--- Os endereços de um nome.
function HttpClient.lookup(host)
    local ok, list = pcall(function() return require("socket").dns.getaddrinfo(host) end)
    local out = {}
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do out[#out + 1] = e.addr end
    return out
end

--- 7.31: o servidor deste endereço é da rede de casa?
function HttpClient.isHome(url)
    local host = hostOf(url):gsub("^.*@", "")
    host = host:match("^%[(.-)%]") or host:gsub(":%d*$", "")
    if host == "" then return false end
    if host:find("^[%d%.]+$") or host:find(":", 1, true) then return HttpClient.privateIp(host) end
    for _, ip in ipairs(HttpClient.lookup(host)) do if HttpClient.privateIp(ip) then return true end end
    return false
end

-- 7.24: o último nome do caminho ("/dav/Minha%20nota.md?x" → "Minha nota.md")
local function lastName(u)
    local path = tostring(u):match("^%a+://[^/?#]*([^?#]*)") or ""
    return (path:gsub("/+$", ""):match("[^/]*$"):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local READS = { GET = true, HEAD = true, OPTIONS = true, PROPFIND = true, REPORT = true }

--- 7.24: este pedido pode ir para o endereço novo? O que leva conteúdo não sai
--- do servidor nem vai às claras. Uma gravação segue só para o mesmo nome (a
--- pasta mudou de lugar, a barra no fim): para outro nome é a página de entrada.
local function mayFollow(opts, code, from, to, same)
    if READS[opts.method or "GET"] then return same or not opts.body end
    return same and code ~= 303 and lastName(from) == lastName(to)
end

--- 7.24: a resposta de uma gravação é uma página (a de entrada do servidor)?
local function isPage(text)
    local head = text:sub(1, 1024):lower()
    return head:find("<!doctype html", 1, true) ~= nil or head:find("<html", 1, true) ~= nil
end

--- Pedido HTTP. opts: method ("GET"), accept, headers (ex.: Authorization do
--- WebDAV), body (texto), ok_codes (outros códigos aceitos, ex.: 201 e 204
--- num PUT), max_body (limite da resposta), follow (função: segue este
--- redirecionamento?), peer (função: aceita este número de IP?).
--- Aceita 200 e 207 (PROPFIND). Devolve corpo, nil, código, cabeçalhos. Num redirecionamento
--- para OUTRO servidor os cabeçalhos extras são descartados (não vaza a senha).
---------------------------------------------------------------------------
-- 5.3.1: rede fraca. Uma falha de REDE (sem resposta do servidor: tempo
-- esgotado, servidor não encontrado, sem rota) abre o "disjuntor": por
-- DOWN_SECS, os pedidos de segundo plano (`HttpClient.background`) desistem
-- na hora, sem esperar o tempo todo de novo e sem prender a tela. Pedidos
-- que você fez (Atualizar, Feita...) continuam tentando. Qualquer resposta
-- do servidor (mesmo um erro HTTP) fecha o disjuntor.
---------------------------------------------------------------------------
HttpClient.DOWN_SECS = 300
HttpClient.WEAK_TEXT = "conexão fraca ou sem internet"

function HttpClient.isDown(now)
    local left = HttpClient.down_until and HttpClient.down_until - (now or os.time()) or 0
    return left > 0 and left <= HttpClient.DOWN_SECS + 60 -- 7.31: mais que isso, a hora do Kindle voltou
end

--- Erro que indica rede ruim em geral (não só um servidor fora do ar).
local WEAK = { "[Tt]imeout", "[Uu]nreachable", "[Nn]o route", "[Tt]emporary failure", "[Nn]etwork is down" }
function HttpClient.isWeakError(err)
    err = tostring(err or "")
    for _, p in ipairs(WEAK) do if err:find(p) then return true end end
    return false
end

--- Registra uma falha de rede. Abre o disjuntor num erro de rede ruim
--- (tempo esgotado, sem rota) ou na 2ª falha seguida: um único servidor
--- inexistente (ex.: endereço de calendário errado) não para o resto.
function HttpClient.markDown(err, now)
    now = now or os.time()
    HttpClient.fail_streak = (HttpClient.fail_streak or 0) + 1
    HttpClient.last_err = tostring(err or "falha de rede")
    if HttpClient.isWeakError(err) or HttpClient.fail_streak >= 2 then
        HttpClient.down_until = now + HttpClient.DOWN_SECS
        HttpClient.down_err = HttpClient.last_err
        HttpClient.down_count = (HttpClient.down_count or 0) + 1
        -- 7.0.7: falhas em seguida (mesmo com o Wi-Fi reconectando entre elas)
        HttpClient.bad_streak = (HttpClient.bad_streak or 0) + 1
        HttpClient.bad_at = now
    end
end

--- 7.0.7: depois de 2 ou mais quedas seguidas, a atualização automática
--- espera 15 min, 30 min, 1 h, até 2 h. Uma resposta do servidor zera.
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

--- Marca para `failedSince`: a rede caiu (disjuntor aberto) desde a marca?
--- Serve para parar uma série de pedidos na 1ª falha de rede.
--- 5.9: o estado da rede, para levar de um processo ao outro.
local STATE_KEYS =
    { "down_until", "down_err", "down_count", "fail_streak", "last_err", "skipped", "bad_streak", "bad_at" }
function HttpClient.state()
    local s = {}
    for _, k in ipairs(STATE_KEYS) do s[k] = HttpClient[k] end
    s.up = HttpClient.down_until == nil or nil
    s.cert = require("repouso_tls").waiting -- 7.31: quem parou por causa do certificado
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

--- Roda fn(...) como pedido de segundo plano (desiste na hora com o
--- disjuntor aberto e usa tempos curtos). Restaura o estado mesmo com erro.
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
        -- opts.timeout = { entre blocos, total } (ex.: feeds, mais curtos)
        local to = type(opts.timeout) == "table" and opts.timeout or HttpClient.default_timeout
        block = to and to[1] or socketutil.LARGE_BLOCK_TIMEOUT
        total = to and to[2] or socketutil.LARGE_TOTAL_TIMEOUT
        socketutil:set_timeout(block, total)
    end
    local sink = {}
    -- o sink do socketutil faz valer o tempo TOTAL (30 s); com ltn12.sink.table
    -- só vale o tempo entre blocos, e um servidor lento prenderia a tela sem fim
    local sink_fn = (ok_su and socketutil.table_sink) and socketutil.table_sink(sink) or ltn12.sink.table(sink)
    local h = { ["User-Agent"] = "KOReader-Repouso/4.0", ["Accept"] = opts.accept or "*/*" }
    for k, v in pairs(opts.headers or {}) do h[k] = v end
    if opts.body then h["Content-Length"] = tostring(#opts.body) end
    -- 7.21: o certificado conferido antes de mandar a senha (repouso_tls.lua)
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
    if create and cert.refused then -- a rede está boa
        if cert.github then return nil, require("repouso_tls").GITHUB_TEXT end
        return nil, "o certificado do servidor não confere (" .. cert.refused .. "): veja em Testar configuração"
    end
    if not ok_req then HttpClient.markDown(res_or_err); return nil, tostring(res_or_err) end
    -- a rede está boa
    if res_or_err == nil and (code == TOO_BIG or code == HttpClient.REFUSED) then return nil, code end
    if res_or_err == nil then
        -- ex.: "timeout", "host not found", "sink timeout": sem resposta
        HttpClient.markDown(code)
        return nil, tostring(code or "falha de rede")
    end
    code = tonumber(code)
    if code then HttpClient.markUp(); HttpClient.bad_streak, HttpClient.bad_at = nil, nil end
    local location, moved = headers and (headers.location or headers.Location), false
    if code and code >= 300 and code < 400 and location and redirects < 5 then
        location = absolute(url, location)
        -- 7.3: e sem cair de https para http (a senha iria às claras)
        local downgrade = tostring(url):lower():match("^https:") and tostring(location):lower():match("^http:")
        local same = hostOf(location) == hostOf(url) and not downgrade
        -- 7.26: quem pediu confere cada endereço novo (receitas: só sites públicos)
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
    -- 7.1: pedido condicional: 304 = "não mudou" (o chamador usa o que já tem)
    if code == 304 and (h["If-None-Match"] or h["If-Modified-Since"]) then accepted = true end
    for _, c in ipairs(opts.ok_codes or {}) do if code == c then accepted = true end end
    if not accepted and moved then
        return nil, "o servidor mandou para outro endereço (HTTP " .. code .. "): confira o endereço", code, headers
    end
    if not accepted then
        return nil, "HTTP " .. tostring(code), code, headers
    end
    -- o 4º valor são os cabeçalhos da resposta (ETag para gravar com segurança)
    return table.concat(sink), nil, code, headers
end

--- GET (atalho de request). timeout: { entre blocos, total } opcional; peer: ver request.
function HttpClient.get(url, accept, redirects, extra_headers, timeout, peer)
    return HttpClient.request(url, { accept = accept, headers = extra_headers, timeout = timeout, peer = peer }, redirects)
end

--- 7.1: "não baixe de novo se não mudou". Os validadores da resposta
--- anterior ({ etag, lm }) viram cabeçalhos do próximo pedido; com 304 o
--- servidor não manda o arquivo de novo (menos rede, menos bateria).
function HttpClient.conditionalHeaders(v, extra)
    local h = {}
    for k, x in pairs(extra or {}) do h[k] = x end
    if type(v) == "table" then
        if type(v.etag) == "string" and v.etag ~= "" then h["If-None-Match"] = v.etag end
        if type(v.lm) == "string" and v.lm ~= "" then h["If-Modified-Since"] = v.lm end
    end
    return next(h) and h or nil
end

--- Os validadores de uma resposta (ou nil, se o servidor não manda).
function HttpClient.validatorsOf(headers)
    if type(headers) ~= "table" then return nil end
    local etag, lm
    for k, x in pairs(headers) do
        local lk = tostring(k):lower()
        if lk == "etag" then etag = tostring(x) elseif lk == "last-modified" then lm = tostring(x) end
    end
    if not etag and not lm then return nil end
    -- nada de quebra de linha (vai para um arquivo de uma linha)
    return { etag = etag and etag:gsub("[\r\n\t]", "") or nil, lm = lm and lm:gsub("[\r\n\t]", "") or nil }
end

--- Arquivo de validadores: uma linha "etag<TAB>last-modified".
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

--- Base64 (para a autenticação básica do WebDAV), sem dependências.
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

--- Cabeçalho Authorization: Basic para usuário e senha.
function HttpClient.basicAuth(user, pass)
    return { Authorization = "Basic " .. HttpClient.base64(tostring(user or "") .. ":" .. tostring(pass or "")) }
end

--- 7.31: cada trecho de `open` até `close` (padrões): inteiro e só o miolo. Sem
--- fechamento, para: um "<abre>.-<fecha>" recomeçaria a cada abertura e travaria.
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

--- Decodifica JSON com o módulo disponível no KOReader.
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
