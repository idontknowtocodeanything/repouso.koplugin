--[[--
HTTP/HTTPS simples (GET e PROPFIND), com timeout do KOReader e redirecionamentos.
]]

local HttpClient = {}

local function hostOf(u) return (tostring(u):match("^%a+://([^/?#]+)") or ""):lower() end

--- Pedido HTTP. opts: method ("GET"), accept, headers (ex.: Authorization do
--- WebDAV), body (texto), ok_codes (outros códigos aceitos, ex.: 201 e 204
--- num PUT). Aceita 200 e 207 (PROPFIND). Devolve corpo, nil, código, cabeçalhos. Num redirecionamento
--- para OUTRO servidor os cabeçalhos extras são descartados (não vaza a senha).
function HttpClient.request(url, opts, redirects)
    opts = opts or {}
    redirects = redirects or 0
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
        socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT, socketutil.LARGE_TOTAL_TIMEOUT)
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
    if not ok_req then return nil, tostring(res_or_err) end
    if res_or_err == nil then return nil, tostring(code or "falha de rede") end -- ex.: "sink timeout"
    code = tonumber(code)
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

--- GET (atalho de request).
function HttpClient.get(url, accept, redirects, extra_headers)
    return HttpClient.request(url, { accept = accept, headers = extra_headers }, redirects)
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

--- Codifica JSON (rapidjson do KOReader; nil se não houver).
function HttpClient.encodeJSON(data)
    local ok, rapidjson = pcall(require, "rapidjson")
    if ok and rapidjson and rapidjson.encode then
        local ok2, text = pcall(rapidjson.encode, data)
        if ok2 and type(text) == "string" then return text end
    end
    local ok3, json = pcall(require, "json")
    if ok3 and json and json.encode then
        local ok4, text = pcall(json.encode, data)
        if ok4 and type(text) == "string" then return text end
    end
    return nil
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
