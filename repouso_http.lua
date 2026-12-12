--[[--
GET HTTP/HTTPS simples, com timeout do KOReader e redirecionamentos.
]]

local HttpClient = {}

function HttpClient.get(url, accept, redirects)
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
    local ok_req, res_or_err, code, headers = pcall(requester.request, {
        url = url,
        method = "GET",
        sink = sink_fn,
        headers = { ["User-Agent"] = "KOReader-Repouso/2.5", ["Accept"] = accept or "*/*" },
        redirect = false,
    })
    if ok_su then socketutil:reset_timeout() end
    if not ok_req then return nil, tostring(res_or_err) end
    if res_or_err == nil then return nil, tostring(code or "falha de rede") end -- ex.: "sink timeout"
    code = tonumber(code)
    local location = headers and (headers.location or headers.Location)
    if code and code >= 300 and code < 400 and location and redirects < 5 then
        return HttpClient.get(location, accept, redirects + 1)
    end
    if code ~= 200 then
        return nil, "HTTP " .. tostring(code)
    end
    return table.concat(sink)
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
