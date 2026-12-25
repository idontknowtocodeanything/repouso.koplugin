--[[--
Clima via Open-Meteo (https://open-meteo.com): gratuito, sem chave de API.
Opcional: Pirate Weather (https://pirateweather.net), com chave gratuita;
se ele falhar, o plugin baixa do Open-Meteo.

* a previsão é baixada só com Wi-Fi conectado e guardada em
  repouso/.cache/weather.json, então a tela de descanso mostra a última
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

local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local FORECAST_URL = "https://api.open-meteo.com/v1/forecast"
local GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"
local PIRATE_URL = "https://api.pirateweather.net/forecast/"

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
    -- códigos próprios (não WMO), usados pelo Pirate Weather
    [1000] = "Ventania", [1001] = "Tornado", [1002] = "Chuva e neve", [1003] = "Granizo",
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
    [1000] = "Vento", [1001] = "Tornado", [1002] = "Chuva/neve", [1003] = "Granizo",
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
    [1000] = "nublado", [1001] = "trovoada", [1002] = "neve", [1003] = "chuva",
}

-- de noite, céu limpo vira lua
local NIGHT = { sol = "lua", parcial = "parcial-noite" }

--- Nome do ícone (sem extensão) para um código WMO; `night` troca sol por lua.
function Weather.icon(code, night)
    local name = ICONS[tonumber(code) or -1] or "nublado"
    return night and NIGHT[name] or name
end

--- Está de noite agora? Usa o nascer/pôr do sol da previsão; sem ele, 18h–6h.
function Weather.isNight(data, now)
    now = now or os.time()
    local rise, set = Weather.sunTimes(data, now)
    if not rise then
        -- hora de amanhã (previsão por hora): usa o nascer e o pôr de hoje, um dia depois
        rise, set = Weather.sunTimes(data, os.time())
        if rise and set then
            local days = math.floor((now - rise) / 86400)
            if days > 0 then rise, set = rise + days * 86400, set + days * 86400 end
        end
    end
    if rise and set then return now < rise or now >= set end
    local h = os.date("*t", now).hour
    return h >= 18 or h < 6
end

function Weather.describe(code, short)
    code = tonumber(code)
    if not code then return "" end
    return T((short and SHORT[code]) or CODES[code] or "—")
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
        .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
        .. ",precipitation_sum,sunrise,sunset,uv_index_max"
        .. "&hourly=precipitation_probability,precipitation,temperature_2m,weather_code&forecast_hours=24"
        .. "&timezone=auto&forecast_days=7", FORECAST_URL, lat, lon)
end

--- "2026-12-11T05:21" (hora local, timezone=auto) → epoch, ou nil.
function Weather.parseLocalTime(s)
    local y, m, d, hh, mm = tostring(s or ""):match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+)")
    if not y then return nil end
    return os.time {
        year = tonumber(y),
        month = tonumber(m),
        day = tonumber(d),
        hour = tonumber(hh),
        min = tonumber(mm),
    }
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

local function dayOf(data, now, offset)
    local t = os.date("*t", now)
    local want = os.date("%Y%m%d", os.time{ year = t.year, month = t.month, day = t.day + (offset or 0), hour = 12 })
    for _, d in ipairs(data and data.daily or {}) do
        if d.date and os.date("%Y%m%d", d.date) == want then return d end
    end
end

--- Próximas horas para a janela do clima: até `n` horas a partir da próxima,
--- de `step` em `step` horas, só as que têm temperatura.
function Weather.nextHours(data, now, n, step)
    now = now or os.time()
    n, step = n or 6, step or 2
    local out = {}
    local first = now - (now % 3600) + 3600
    for _, h in ipairs(data and data.hourly or {}) do
        if h.time and h.temp and h.time >= first and (h.time - first) % (step * 3600) == 0 then
            out[#out + 1] = h
            if #out >= n then break end
        end
    end
    return out
end

--- Pontos do gráfico de 24 h: { {time, temp, pop, t = 0..1}, ... }, mín, máx.
--- t é a temperatura na escala do gráfico (0 = a mínima, 1 = a máxima).
function Weather.graphPoints(data, now, hours)
    local list = Weather.nextHours(data, now, hours or 24, 1)
    local lo, hi
    for _, h in ipairs(list) do
        lo = math.min(lo or h.temp, h.temp)
        hi = math.max(hi or h.temp, h.temp)
    end
    local out = {}
    for _, h in ipairs(list) do
        local span = (hi or 0) - (lo or 0)
        out[#out + 1] = { time = h.time, temp = h.temp, pop = tonumber(h.pop) or 0,
            t = span > 0 and (h.temp - lo) / span or 0.5 }
    end
    return out, lo, hi
end

--- Índice UV → nível em palavras (escala da OMS).
function Weather.uvLevel(uv)
    uv = tonumber(uv)
    if not uv then return nil end
    if uv < 3 then return "baixo" elseif uv < 6 then return "moderado"
    elseif uv < 8 then return "alto" elseif uv < 11 then return "muito alto" end
    return "extremo"
end

--- "UV muito alto hoje (9)" quando o índice de hoje passa de `min` (padrão 8).
function Weather.uvText(data, now, min)
    local d = dayOf(data, now, 0)
    local uv = d and tonumber(d.uv)
    if not uv or uv < (min or 8) then return nil end
    return string.format(T("UV %s hoje (%d)"), T(Weather.uvLevel(uv)), math.floor(uv + 0.5))
end

--[[ Aviso de temperatura: calor quando a máxima de hoje chega a `hot`; frio
     quando a mínima de hoje (de manhã) ou a de amanhã (à tarde e à noite)
     fica em `cold` ou menos. Devolve o texto ou nil. ]]
function Weather.alert(data, now, hot, cold)
    now = now or os.time()
    hot, cold = tonumber(hot) or 35, tonumber(cold) or 8
    local today, tomorrow = dayOf(data, now, 0), dayOf(data, now, 1)
    local hour = os.date("*t", now).hour
    local function r(v) return math.floor(v + 0.5) end
    if today and today.tmax and today.tmax >= hot and hour < 18 then
        return string.format(T("Calor forte hoje: até %d°"), r(today.tmax))
    end
    if today and today.tmin and today.tmin <= cold and hour < 12 then
        return string.format(T("Frio hoje: mínima de %d°"), r(today.tmin))
    end
    if tomorrow and tomorrow.tmin and tomorrow.tmin <= cold and hour >= 12 then
        return string.format(T("Frio amanhã cedo: %d°"), r(tomorrow.tmin))
    end
    if tomorrow and tomorrow.tmax and tomorrow.tmax >= hot and hour >= 18 then
        return string.format(T("Calor forte amanhã: até %d°"), r(tomorrow.tmax))
    end
    return nil
end

--- Ícone do Pirate Weather (formato Dark Sky) → código usado pelo plugin.
function Weather.pirateCode(icon, intensity)
    icon = tostring(icon or "")
    if icon == "clear-day" or icon == "clear-night" then return 0 end
    if icon:find("^partly%-cloudy") then return 2 end
    if icon == "cloudy" then return 3 end
    if icon == "fog" or icon == "haze" or icon == "smoke" then return 45 end
    if icon == "drizzle" then return 53 end
    if icon == "rain" then
        intensity = num(intensity) or 0
        if intensity >= 7.6 then return 65 elseif intensity >= 2.5 then return 63 end
        return 61
    end
    if icon == "snow" then return 73 end
    if icon == "sleet" or icon == "mixed" then return 1002 end
    if icon == "hail" then return 1003 end
    if icon == "thunderstorm" then return 95 end
    if icon == "wind" then return 1000 end
    if icon == "tornado" then return 1001 end
    return nil
end

local function pct(v)
    v = num(v)
    return v and math.floor(v * 100 + 0.5) or nil
end

local function list(t)
    return type(t) == "table" and type(t.data) == "table" and t.data or {}
end

--- Resposta do Pirate Weather (units=ca: °C, km/h, mm/h; acumulado em cm).
function Weather.parsePirate(raw, fetched_at)
    local cur = type(raw.currently) == "table" and raw.currently or {}
    local data = {
        fetched_at = fetched_at,
        source = "pirate",
        current = {
            temp = num(cur.temperature),
            feels = num(cur.apparentTemperature),
            humidity = pct(cur.humidity),
            code = Weather.pirateCode(cur.icon, cur.precipIntensity),
            wind = num(cur.windSpeed),
        },
        daily = {},
        hourly = {},
    }
    for _, d in ipairs(list(raw.daily)) do
        local t = type(d) == "table" and num(d.time)
        if t then
            local acc = num(d.precipAccumulation)
            table.insert(data.daily, {
                -- meia-noite local da cidade; meio-dia evita escorregar de dia
                date = t + 12 * 3600,
                code = Weather.pirateCode(d.icon, d.precipIntensityMax or d.precipIntensity),
                tmax = num(d.temperatureMax) or num(d.temperatureHigh),
                tmin = num(d.temperatureMin) or num(d.temperatureLow),
                pop = pct(d.precipProbability),
                rain_mm = acc and acc * 10 or nil,
                uv = num(d.uvIndex),
                sunrise = num(d.sunriseTime),
                sunset = num(d.sunsetTime),
            })
        end
    end
    for i, h in ipairs(list(raw.hourly)) do
        if i > 48 then break end
        local t = type(h) == "table" and num(h.time)
        if t then
            table.insert(data.hourly, { time = t, pop = pct(h.precipProbability), mm = num(h.precipIntensity),
                temp = num(h.temperature), code = h.icon and Weather.pirateCode(h.icon, h.precipIntensity) or nil })
        end
    end
    if not data.current.temp and #data.daily == 0 then return nil end
    return data
end

-- 7.31: um cache estragado pode ter um número no lugar da lista
local function at(t, i) if type(t) == "table" then return t[i] end end

--- Converte a resposta do Open-Meteo (ou do Pirate Weather) numa tabela simples.
function Weather.parse(text, fetched_at)
    local raw = HttpClient.decodeJSON(text)
    if type(raw) ~= "table" then return nil end
    if type(raw.currently) == "table" or (type(raw.daily) == "table" and type(raw.daily.data) == "table") then
        return Weather.parsePirate(raw, fetched_at)
    end
    local cur = type(raw.current) == "table" and raw.current or {}
    local data = {
        fetched_at = fetched_at,
        source = "openmeteo",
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
                code = num(at(d.weather_code, i)),
                tmax = num(at(d.temperature_2m_max, i)),
                tmin = num(at(d.temperature_2m_min, i)),
                pop = num(at(d.precipitation_probability_max, i)),
                rain_mm = num(at(d.precipitation_sum, i)),
                sunrise = Weather.parseLocalTime(at(d.sunrise, i)),
                sunset = Weather.parseLocalTime(at(d.sunset, i)),
                uv = num(at(d.uv_index_max, i)),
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
                pop = num(at(h.precipitation_probability, i)),
                mm = num(at(h.precipitation, i)),
                temp = num(at(h.temperature_2m, i)),
                code = num(at(h.weather_code, i)),
            })
        end
    end
    if not data.current.temp and #data.daily == 0 then return nil end
    return data
end

--- Próxima hora com chuva provável (chance >= limite ou >= 0,5 mm) nas
--- próximas `within` horas: epoch da hora e chance, ou nil.
--- A hora em curso conta (devolve a própria hora: T("chuva agora")).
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

--- T("chuva agora") | "chuva às 15h" (ou nil).
function Weather.rainText(data, now)
    local t, pop = Weather.nextRain(data, now)
    if not t then return nil end
    local txt = (t <= (now or os.time())) and T("chuva agora") or (T("chuva às ") .. os.date("%H", t) .. "h")
    if pop then txt = txt .. string.format(" (%d%%)", pop) end
    return txt
end

--- 6.6.6: as próximas horas numa linha, para o espaço ao lado da capa:
--- rótulo ("Esta noite" das 17 às 5 h, senão "Próximas horas") e texto
--- ("22° → 18° · chuva às 23h (70%)" ou "… · sem chuva"). Só a memória.
function Weather.tonightText(data, now, hours)
    now = now or os.time()
    hours = hours or 6
    local first, last
    for _, hr in ipairs(data and data.hourly or {}) do
        if hr.time + 3600 > now and hr.time <= now + hours * 3600 and tonumber(hr.temp) then
            first = first or hr.temp
            last = hr.temp
        end
    end
    if not first then return nil end
    local function deg(v) return string.format("%d°", math.floor(v + 0.5)) end
    local temps = deg(first) == deg(last) and deg(first) or (deg(first) .. " → " .. deg(last))
    local t, pop = Weather.nextRain(data, now, 50, hours)
    local rain
    if t then
        rain = (t <= now) and T("chuva agora") or (T("chuva às ") .. os.date("%H", t) .. "h")
        if pop then rain = rain .. string.format(" (%d%%)", pop) end
    else
        rain = T("sem chuva")
    end
    local h = os.date("*t", now).hour
    return (h >= 17 or h < 5) and T("Esta noite") or T("Próximas horas"), temps .. " · " .. rain
end

--- Lê a previsão em cache (relê só se o arquivo mudou).
--- 7.24: a partir de quantos segundos o tempo "de agora" está velho: a mesma
--- regra do aviso "atualizado há N h" (repouso_events.lua), no máximo um dia.
function Weather.staleAfter() return 6 * 3600 end

--- 7.24: os dados com um "agora" que ainda vale, para todas as telas. Velho, ele
--- vira a previsão desta hora (vêm 24 h ou mais); sem ela, some, e ficam a
--- máxima e a mínima de hoje (`range`); sem o dia de hoje, não há previsão.
local fresh = {}
function Weather.fresh(data, now)
    if type(data) ~= "table" then return nil end
    now = now or os.time()
    if now - (tonumber(data.fetched_at) or now) < math.min(Weather.staleAfter(), 86400) then return data end
    local hour = math.floor(now / 3600)
    if fresh.of == data and fresh.hour == hour then return fresh.out end
    local cur
    for _, h in ipairs(data.hourly or {}) do
        if h.time <= now and now < h.time + 3600 and h.temp then cur = { temp = h.temp, code = h.code } end
    end
    local key, today = os.date("%Y%m%d", now), nil
    for _, d in ipairs(data.daily or {}) do if d.date and os.date("%Y%m%d", d.date) == key then today = d end end
    if not cur and today then
        cur = { code = today.code }
        if today.tmax and today.tmin then
            cur.range = string.format("%d° / %d°", math.floor(today.tmax + 0.5), math.floor(today.tmin + 0.5))
        end
    end
    local out
    if cur then out = setmetatable({ current = cur }, { __index = data }) end
    fresh = { of = data, hour = hour, out = out }
    return out
end

function Weather.load(dir)
    local path = Weather.cachePath(dir)
    -- 6.0: no bloqueio, a última leitura (também "não há arquivo")
    local Safe = require("repouso_safe")
    if Safe.locking and Weather._sig and Weather._path == path and Safe.unchanged(path, Weather._gen) then
        return Weather.fresh(Weather._data)
    end
    Safe.lockMiss("clima")
    local attr = lfs.attributes(path)
    Weather._path, Weather._gen = path, Safe.gen
    if not attr or attr.mode ~= "file" then
        Weather._data, Weather._sig, Weather._mtime = nil, "none", nil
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
    Weather._mtime = attr.modification
    return Weather.fresh(Weather._data)
end

function Weather.age(dir)
    local path = Weather.cachePath(dir)
    local Safe = require("repouso_safe")
    if Safe.locking and Weather._sig and Weather._path == path and Safe.unchanged(path, Weather._gen) then
        return Weather._mtime and Safe.since(Weather._mtime) or math.huge
    end
    local m = lfs.attributes(path, "modification")
    return m and Safe.since(m) or math.huge
end

function Weather.pirateUrl(key, lat, lon)
    return string.format("%s%s/%.4f,%.4f?units=ca&exclude=minutely,alerts",
        PIRATE_URL, HttpClient.urlEncode(key), lat, lon)
end

--- Chave limpa (uma linha, sem espaços) ou nil.
function Weather.cleanKey(k)
    if type(k) ~= "string" then return nil end
    k = k:match("^%s*([%w%-_]+)%s*$")
    if not k or #k < 8 or #k > 128 then return nil end
    return k
end

--- Primeira linha útil de <dir>/pirateweather.txt (opcional), ou nil.
function Weather.keyFromFile(dir)
    local f = io.open(dir .. "/pirateweather.txt", "rb")
    if not f then return nil end
    local text = f:read(4096) or ""
    f:close()
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") then
            local k = Weather.cleanKey(line)
            if k then return k end
        end
    end
    return nil
end

-- a chave nunca sai em mensagens nem no registro
local function scrub(msg, key)
    msg = tostring(msg or "")
    if key and key ~= "" then
        local esc = key:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        msg = msg:gsub(esc, "…")
    end
    return msg
end

local function save(dir, text)
    if not require("repouso_safe").writeFile(Weather.cachePath(dir), text) then
        return nil, "não foi possível gravar o cache"
    end
    Weather._sig = nil
    return true
end

--- Baixa a previsão. Retorna true (e um aviso, se precisou trocar de fonte)
--- ou nil, erro. opts.key: chave do Pirate Weather (sem chave: Open-Meteo).
function Weather.fetch(dir, lat, lon, opts, http)
    http = http or HttpClient
    if not lat or not lon then return nil, "cidade não definida" end
    local key = Weather.cleanKey(opts and opts.key)
    local note
    if key then
        local text, err, code = http.get(Weather.pirateUrl(key, lat, lon), "application/json")
        if text and Weather.parse(text, os.time()) then
            return save(dir, text)
        end
        -- 5.3.1: rede ruim (tempo esgotado, sem rota): o Open-Meteo também
        -- falharia; desiste já em vez de prender a tela por mais 30 s
        if not text and code == nil and HttpClient.isWeakError(err) then
            return nil, "Pirate Weather: " .. scrub(err, key)
        end
        if code == 401 or code == 403 then
            note = "chave do Pirate Weather recusada"
        elseif code == 429 then
            note = "limite de consultas do Pirate Weather atingido"
        else
            note = "Pirate Weather: " .. (text and "resposta inválida" or scrub(err, key))
        end
        note = note .. "; usado o Open-Meteo"
        logger.warn("Repouso:", note)
    end
    local text, err = http.get(Weather.forecastUrl(lat, lon), "application/json")
    if not text then return nil, (note and (note .. "; ") or "") .. tostring(err) end
    if not Weather.parse(text, os.time()) then return nil, "resposta inválida" end
    local ok, werr = save(dir, text)
    if not ok then return nil, werr end
    return true, note
end

--- Busca cidades pelo nome. Retorna lista de { name, label, lat, lon }.
function Weather.geocode(name)
    name = name:match("^%s*([^,/%s][^,/]-)%s*[,/]") or name -- 7.31: "Vila, SC": a busca é só pelo nome da cidade
    local url = string.format("%s?name=%s&count=8&language=%s&format=json",
        GEOCODE_URL, HttpClient.urlEncode(name), require("repouso_i18n").lang)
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
    Weather._data, Weather._sig, Weather._mtime, Weather._path = nil, nil, nil, nil
end

return Weather
