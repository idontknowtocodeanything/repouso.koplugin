--[[--
HTTP/HTTPS simples (GET e PROPFIND), com timeout do KOReader e redirecionamentos.
]]

local HttpClient = {}

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- Pedido HTTP. opts: method ("GET"), accept, headers (ex.: Authorization do
--- WebDAV), body (texto), ok_codes (outros códigos aceitos, ex.: 201 e 204
--- num PUT). Aceita 200 e 207 (PROPFIND). Devolve corpo, nil, código, cabeçalhos. Num redirecionamento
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
    return HttpClient.down_until ~= nil and (now or os.time()) < HttpClient.down_until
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
    return (now or os.time()) < HttpClient.bad_at + wait
end

function HttpClient.markUp()
    HttpClient.down_until, HttpClient.down_err, HttpClient.fail_streak = nil, nil, 0
end

--- Marca para `failedSince`: a rede caiu (disjuntor aberto) desde a marca?
--- Serve para parar uma série de pedidos na 1ª falha de rede.
--- 5.9: o estado da rede, para levar de um processo ao outro.
local STATE_KEYS = { "down_until", "down_err", "down_count", "fail_streak", "last_err", "skipped", "bad_streak", "bad_at" }
function HttpClient.state()
    local s = {}
    for _, k in ipairs(STATE_KEYS) do s[k] = HttpClient[k] end
    s.up = HttpClient.down_until == nil or nil
    return s
end
function HttpClient.applyState(s)
    if type(s) ~= "table" then return end
    for _, k in ipairs(STATE_KEYS) do HttpClient[k] = s[k] end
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
    if ok_su then
        -- opts.timeout = { entre blocos, total } (ex.: feeds, mais curtos)
        local to = type(opts.timeout) == "table" and opts.timeout or HttpClient.default_timeout
        socketutil:set_timeout(to and to[1] or socketutil.LARGE_BLOCK_TIMEOUT, to and to[2] or socketutil.LARGE_TOTAL_TIMEOUT)
    end
    local sink = {}
    -- o sink do socketutil faz valer o tempo TOTAL (30 s); com ltn12.sink.table
    -- só vale o tempo entre blocos, e um servidor lento prenderia a tela sem fim
    local sink_fn = (ok_su and socketutil.table_sink) and socketutil.table_sink(sink) or ltn12.sink.table(sink)
    local h = { ["User-Agent"] = "KOReader-Repouso/4.0", ["Accept"] = opts.accept or "*/*" }
    for k, v in pairs(opts.headers or {}) do h[k] = v end
    if opts.body then h["Content-Length"] = tostring(#opts.body) end
    local ok_req, res_or_err, code, headers = pcall(requester.request, {
        url = url,
        method = opts.method or "GET",
        sink = sink_fn,
        source = opts.body and ltn12.source.string(opts.body) or nil,
        headers = h,
        redirect = false,
    })
    if ok_su then socketutil:reset_timeout() end
    if not ok_req then HttpClient.markDown(res_or_err); return nil, tostring(res_or_err) end
    if res_or_err == nil then
        -- ex.: "timeout", "host not found", "sink timeout": sem resposta
        HttpClient.markDown(code)
        return nil, tostring(code or "falha de rede")
    end
    code = tonumber(code)
    if code then HttpClient.markUp(); HttpClient.bad_streak, HttpClient.bad_at = nil, nil end
    local location = headers and (headers.location or headers.Location)
    if code and code >= 300 and code < 400 and location and redirects < 5 then
        local same = hostOf(location) == hostOf(url)
        local next_opts = {}
        for k, v in pairs(opts) do next_opts[k] = v end
        if not same then next_opts.headers = nil end
        return HttpClient.request(location, next_opts, redirects + 1)
    end
    local accepted = code == 200 or code == 207
    for _, c in ipairs(opts.ok_codes or {}) do if code == c then accepted = true end end
    if not accepted then
        return nil, "HTTP " .. tostring(code), code, headers
    end
    -- o 4º valor são os cabeçalhos da resposta (ETag para gravar com segurança)
    return table.concat(sink), nil, code, headers
end

--- GET (atalho de request). timeout: { entre blocos, total } opcional.
function HttpClient.get(url, accept, redirects, extra_headers, timeout)
    return HttpClient.request(url, { accept = accept, headers = extra_headers, timeout = timeout }, redirects)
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
