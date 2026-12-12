--[[--
Clima via Open-Meteo (https://open-meteo.com): gratuito, sem chave de API.

* a previsão é baixada só com Wi-Fi conectado e guardada em
  repouso/.cache/weather.json, então a proteção de tela mostra a última
  previsão mesmo offline
* a busca de cidade usa a API de geocodificação do Open-Meteo
]]

local HttpClient = require("repouso_http")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Weather = {
    _data = nil,
    _sig = nil,
}

local FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
local GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"

-- Códigos WMO usados pelo Open-Meteo
local CODES = {
    [0] = "Céu limpo",
    [1] = "Predominantemente limpo",
    [2] = "Parcialmente nublado",
    [3] = "Nublado",
    [45] = "Nevoeiro", [48] = "Nevoeiro com geada",
    [51] = "Garoa fraca", [53] = "Garoa", [55] = "Garoa forte",
    [56] = "Garoa congelante", [57] = "Garoa congelante",
    [61] = "Chuva fraca", [63] = "Chuva", [65] = "Chuva forte",
    [66] = "Chuva congelante", [67] = "Chuva congelante",
    [71] = "Neve fraca", [73] = "Neve", [75] = "Neve forte", [77] = "Grãos de neve",
    [80] = "Pancadas fracas", [81] = "Pancadas de chuva", [82] = "Pancadas fortes",
    [85] = "Pancadas de neve", [86] = "Pancadas de neve",
    [95] = "Trovoadas", [96] = "Trovoadas com granizo", [99] = "Trovoadas com granizo",
}

-- Versões curtas para a previsão em colunas
local SHORT = {
    [0] = "Limpo", [1] = "Limpo", [2] = "Parc. nublado", [3] = "Nublado",
    [45] = "Névoa", [48] = "Névoa",
    [51] = "Garoa", [53] = "Garoa", [55] = "Garoa", [56] = "Garoa", [57] = "Garoa",
    [61] = "Chuva", [63] = "Chuva", [65] = "Chuva", [66] = "Chuva", [67] = "Chuva",
    [71] = "Neve", [73] = "Neve", [75] = "Neve", [77] = "Neve",
    [80] = "Pancadas", [81] = "Pancadas", [82] = "Pancadas", [85] = "Neve", [86] = "Neve",
    [95] = "Trovoada", [96] = "Trovoada", [99] = "Trovoada",
}

-- Ícone (arquivo em icons/) para cada código WMO
local ICONS = {
    [0] = "sol", [1] = "sol", [2] = "parcial", [3] = "nublado",
    [45] = "nevoa", [48] = "nevoa",
    [51] = "garoa", [53] = "garoa", [55] = "garoa", [56] = "garoa", [57] = "garoa",
    [61] = "chuva", [63] = "chuva", [65] = "chuva", [66] = "chuva", [67] = "chuva",
    [71] = "neve", [73] = "neve", [75] = "neve", [77] = "neve",
    [80] = "chuva", [81] = "chuva", [82] = "chuva", [85] = "neve", [86] = "neve",
    [95] = "trovoada", [96] = "trovoada", [99] = "trovoada",
}

--- Nome do ícone (sem extensão) para um código WMO.
function Weather.icon(code)
    return ICONS[tonumber(code) or -1] or "nublado"
end

function Weather.describe(code, short)
    code = tonumber(code)
    if not code then return "" end
    return (short and SHORT[code]) or CODES[code] or "—"
end

-- rapidjson devolve null como userdata: só aceita números
local function num(v)
    if type(v) == "number" then return v end
    return nil
end

function Weather.cachePath(dir)
    return dir .. "/.cache/weather.json"
end

function Weather.forecastUrl(lat, lon)
    return string.format("%s?latitude=%.4f&longitude=%.4f"
        .. "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m"
        .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,sunrise,sunset"
        .. "&hourly=precipitation_probability,precipitation&forecast_hours=24"
        .. "&timezone=auto&forecast_days=7", FORECAST_URL, lat, lon)
end

--- "2026-12-11T05:21" (hora local, timezone=auto) → epoch, ou nil.
function Weather.parseLocalTime(s)
    local y, m, d, hh, mm = tostring(s or ""):match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+)")
    if not y then return nil end
    return os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(hh), min = tonumber(mm) }
end

--- Nascer e pôr do sol de hoje a partir da previsão em cache: (sunrise, sunset) ou nil.
function Weather.sunTimes(data, now)
    now = now or os.time()
    local today = os.date("%Y%m%d", now)
    for _, d in ipairs(data and data.daily or {}) do
        if d.sunrise and d.sunset and os.date("%Y%m%d", d.sunrise) == today then
            return d.sunrise, d.sunset
        end
    end
    return nil
end

--- Converte a resposta do Open-Meteo numa tabela simples.
function Weather.parse(text, fetched_at)
    local raw = HttpClient.decodeJSON(text)
    if type(raw) ~= "table" then return nil end
    local cur = type(raw.current) == "table" and raw.current or {}
    local data = {
        fetched_at = fetched_at,
        current = {
            temp = num(cur.temperature_2m),
            feels = num(cur.apparent_temperature),
            humidity = num(cur.relative_humidity_2m),
            code = num(cur.weather_code),
            wind = num(cur.wind_speed_10m),
        },
        daily = {},
    }
    local d = type(raw.daily) == "table" and raw.daily or {}
    local times = type(d.time) == "table" and d.time or {}
    for i, date in ipairs(times) do
        local y, m, dd = tostring(date):match("^(%d+)%-(%d+)%-(%d+)")
        if y then
            table.insert(data.daily, {
                date = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 },
                code = num(d.weather_code and d.weather_code[i]),
                tmax = num(d.temperature_2m_max and d.temperature_2m_max[i]),
                tmin = num(d.temperature_2m_min and d.temperature_2m_min[i]),
                pop = num(d.precipitation_probability_max and d.precipitation_probability_max[i]),
                rain_mm = num(d.precipitation_sum and d.precipitation_sum[i]),
                sunrise = Weather.parseLocalTime(d.sunrise and d.sunrise[i]),
                sunset = Weather.parseLocalTime(d.sunset and d.sunset[i]),
            })
        end
    end
    -- próximas 24 horas: só chance e volume de chuva (para "chuva às 15h")
    data.hourly = {}
    local h = type(raw.hourly) == "table" and raw.hourly or {}
    local htimes = type(h.time) == "table" and h.time or {}
    for i, t in ipairs(htimes) do
        if i > 48 then break end
        local epoch = Weather.parseLocalTime(t)
        if epoch then
            table.insert(data.hourly, {
                time = epoch,
                pop = num(h.precipitation_probability and h.precipitation_probability[i]),
                mm = num(h.precipitation and h.precipitation[i]),
            })
        end
    end
    if not data.current.temp and #data.daily == 0 then return nil end
    return data
end

--- Próxima hora com chuva provável (chance >= limite ou >= 0,5 mm) nas
--- próximas `within` horas: epoch da hora e chance, ou nil.
--- A hora em curso conta (devolve a própria hora: "chuva agora").
function Weather.nextRain(data, now, threshold, within)
    now = now or os.time()
    threshold = threshold or 50
    local limit = now + (within or 12) * 3600
    for _, hr in ipairs(data and data.hourly or {}) do
        if hr.time + 3600 > now and hr.time <= limit then
            if (hr.pop and hr.pop >= threshold) or (hr.mm and hr.mm >= 0.5) then
                return hr.time, hr.pop
            end
        end
    end
    return nil
end

--- "chuva agora" | "chuva às 15h" (ou nil).
function Weather.rainText(data, now)
    local t, pop = Weather.nextRain(data, now)
    if not t then return nil end
    local txt = (t <= (now or os.time())) and "chuva agora" or ("chuva às " .. os.date("%H", t) .. "h")
    if pop then txt = txt .. string.format(" (%d%%)", pop) end
    return txt
end

--- Lê a previsão em cache (relê só se o arquivo mudou).
function Weather.load(dir)
    local path = Weather.cachePath(dir)
    local attr = lfs.attributes(path)
    if not attr or attr.mode ~= "file" then
        Weather._data, Weather._sig = nil, nil
        return nil
    end
    local sig = tostring(attr.modification) .. ":" .. tostring(attr.size)
    if sig ~= Weather._sig then
        local f = io.open(path, "rb")
        local text = f and f:read("*a")
        if f then f:close() end
        Weather._data = Weather.parse(text, attr.modification)
        Weather._sig = sig
    end
    return Weather._data
end

function Weather.age(dir)
    local m = lfs.attributes(Weather.cachePath(dir), "modification")
    return m and (os.time() - m) or math.huge
end

--- Baixa a previsão. Retorna true ou nil, erro.
function Weather.fetch(dir, lat, lon)
    if not lat or not lon then return nil, "cidade não definida" end
    local text, err = HttpClient.get(Weather.forecastUrl(lat, lon), "application/json")
    if not text then return nil, err end
    if not Weather.parse(text, os.time()) then return nil, "resposta inválida" end
    if not require("repouso_safe").writeFile(Weather.cachePath(dir), text) then
        return nil, "não foi possível gravar o cache"
    end
    Weather._sig = nil
    return true
end

--- Busca cidades pelo nome. Retorna lista de { name, label, lat, lon }.
function Weather.geocode(name)
    local url = string.format("%s?name=%s&count=8&language=pt&format=json",
        GEOCODE_URL, HttpClient.urlEncode(name))
    local text, err = HttpClient.get(url, "application/json")
    if not text then return nil, err end
    local raw = HttpClient.decodeJSON(text)
    local out = {}
    if type(raw) == "table" and type(raw.results) == "table" then
        for _, r in ipairs(raw.results) do
            local lat, lon = num(r.latitude), num(r.longitude)
            if lat and lon then
                local parts = { r.name }
                if type(r.admin1) == "string" then table.insert(parts, r.admin1) end
                if type(r.country) == "string" then table.insert(parts, r.country) end
                table.insert(out, { name = r.name, label = table.concat(parts, ", "), lat = lat, lon = lon })
            end
        end
    end
    if #out == 0 then logger.info("Repouso: nenhuma cidade para", name) end
    return out
end

function Weather.invalidate()
    Weather._data, Weather._sig = nil, nil
end

return Weather
