-- 2.10: Pirate Weather (com volta ao Open-Meteo) e prioridade das tarefas
-- do Mindwtr sobre as cópias sincronizadas no calendário.
local T = require("testlib")
require("stubs")
local Mindwtr = require("repouso_mindwtr")
local Weather = require("repouso_weather")
local HttpClient = require("repouso_http")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)
local KEY = "chaveFalsa_123-abc"

local pirate = {
    currently = { temperature = 23.4, apparentTemperature = 25, humidity = 0.78, icon = "partly-cloudy-day", windSpeed = 12 },
    hourly = { data = {
        { time = loc(2026, 12, 12, 9), precipProbability = 0.1, precipIntensity = 0 },
        { time = loc(2026, 12, 12, 14), precipProbability = 0.72, precipIntensity = 1.4 },
    } },
    daily = { data = {
        { time = loc(2026, 12, 12), icon = "rain", precipIntensityMax = 3, temperatureMax = 27, temperatureMin = 18,
          temperatureHigh = 26, temperatureLow = 17, precipProbability = 0.8, precipAccumulation = 0.34,
          sunriseTime = loc(2026, 12, 12, 5, 20), sunsetTime = loc(2026, 12, 12, 19, 10) },
        { time = loc(2026, 12, 13), icon = "thunderstorm", temperatureHigh = 29, temperatureLow = 20, precipProbability = 0.5 },
        { time = loc(2026, 12, 14), icon = "algo-novo" },
        "lixo",
    } },
}
local openmeteo = { current = { temperature_2m = 21 }, daily = { time = { "2026-12-12" }, temperature_2m_max = { 24 } } }
local by_text = { pirate = pirate, openmeteo = openmeteo, nulo = { daily = { data = {} } } }
local orig = HttpClient.decodeJSON
HttpClient.decodeJSON = function(text) return by_text[text] end

T.suite("Pirate Weather: leitura da resposta")
local d = Weather.parse("pirate", now)
T.ok(d and d.source == "pirate", "formato reconhecido")
T.eq(d.current.temp, 23.4, "temperatura")
T.eq(d.current.humidity, 78, "umidade em %")
T.eq(d.current.code, 2, "parcialmente nublado")
T.eq(Weather.describe(d.current.code), "Parcialmente nublado", "descrição em português")
T.eq(#d.daily, 3, "dias válidos (item estranho ignorado)")
T.eq(d.daily[1].tmax, 27, "máxima do dia")
T.eq(d.daily[1].tmin, 18, "mínima do dia")
T.eq(d.daily[2].tmax, 29, "sem Max: usa High")
T.eq(d.daily[1].pop, 80, "chance em %")
T.ok(math.abs(d.daily[1].rain_mm - 3.4) < 1e-9, "acumulado: cm → mm")
T.eq(d.daily[1].code, 63, "chuva moderada")
T.eq(d.daily[2].code, 95, "trovoada")
T.ok(d.daily[3].code == nil and Weather.describe(nil) == "", "ícone desconhecido: sem texto, sem erro")
T.eq(os.date("%Y%m%d", d.daily[1].date), "20261212", "dia certo")
T.eq(Weather.sunTimes(d, now), loc(2026, 12, 12, 5, 20), "nascer do sol")
T.eq(Weather.rainText(d, now), "chuva às 14h (72%)", "chuva por hora")
T.ok(Weather.parse("nulo", now) == nil, "resposta vazia: nil")
T.eq(Weather.parse("openmeteo", now).source, "openmeteo", "Open-Meteo segue funcionando")

T.suite("Pirate Weather: ícones")
T.eq(Weather.pirateCode("rain", 0.5), 61, "chuva fraca")
T.eq(Weather.pirateCode("rain", 9), 65, "chuva forte")
T.eq(Weather.pirateCode("clear-night"), 0, "céu limpo à noite")
T.eq(Weather.describe(Weather.pirateCode("wind")), "Ventania", "vento")
T.eq(Weather.icon(Weather.pirateCode("sleet")), "neve", "chuva e neve")
T.eq(Weather.icon(Weather.pirateCode("hail")), "chuva", "granizo com ícone existente")

T.suite("Pirate Weather: download e volta ao Open-Meteo")
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/.cache'")
local calls = {}
local function fake(answers)
    calls = {}
    return { get = function(url)
        calls[#calls + 1] = url
        local a = url:find("pirateweather", 1, true) and answers.pirate or answers.openmeteo
        return a[1], a[2], a[3]
    end }
end
local ok, note = Weather.fetch(tmp, -23.5, -46.6, { key = KEY }, fake{ pirate = { "pirate" }, openmeteo = { "openmeteo" } })
T.ok(ok and note == nil and #calls == 1, "com chave: só o Pirate Weather")
T.ok(calls[1]:find("/forecast/" .. KEY .. "/-23.5000,-46.6000?units=ca", 1, true), "endereço com chave e unidades métricas")
Weather.invalidate()
T.eq(Weather.load(tmp).source, "pirate", "cache gravado")
ok, note = Weather.fetch(tmp, -23.5, -46.6, { key = KEY }, fake{ pirate = { nil, "HTTP 401", 401 }, openmeteo = { "openmeteo" } })
T.ok(ok and note:find("recusada", 1, true) and note:find("Open-Meteo", 1, true), "chave recusada: avisa e usa o Open-Meteo")
T.eq(#calls, 2, "tentou os dois")
ok, note = Weather.fetch(tmp, -23.5, -46.6, { key = KEY }, fake{ pirate = { nil, "falha em /forecast/" .. KEY .. "/x" }, openmeteo = { "openmeteo" } })
T.ok(ok and not note:find(KEY, 1, true), "a chave nunca aparece no aviso")
ok, note = Weather.fetch(tmp, -23.5, -46.6, { key = KEY }, fake{ pirate = { nil, "HTTP 429", 429 }, openmeteo = { nil, "sem rede" } })
T.ok(not ok and note:find("limite", 1, true) and not note:find(KEY, 1, true), "os dois falharam: erro claro")
ok = Weather.fetch(tmp, -23.5, -46.6, nil, fake{ pirate = { "pirate" }, openmeteo = { "openmeteo" } })
T.ok(ok and #calls == 1 and not calls[1]:find("pirateweather", 1, true), "sem chave: só Open-Meteo")
ok = Weather.fetch(tmp, -23.5, -46.6, { key = "tem espaço" }, fake{ pirate = { "pirate" }, openmeteo = { "openmeteo" } })
T.ok(ok and not calls[1]:find("pirateweather", 1, true), "chave inválida é ignorada")
HttpClient.decodeJSON = orig

T.suite("Pirate Weather: chave")
T.eq(Weather.cleanKey("  " .. KEY .. "\n"), KEY, "espaços nas pontas saem")
T.ok(Weather.cleanKey("curta") == nil and Weather.cleanKey(nil) == nil and Weather.cleanKey("a b c d e f g h") == nil, "chaves inválidas")
local f = io.open(tmp .. "/pirateweather.txt", "w"); f:write("# chave do clima\r\n\r\n" .. KEY .. "\r\n"); f:close()
T.eq(Weather.keyFromFile(tmp), KEY, "chave lida do arquivo (comentário e CRLF)")
os.remove(tmp .. "/pirateweather.txt")
T.ok(Weather.keyFromFile(tmp) == nil, "sem arquivo: nil")

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("ics_dir", tmp)
T.ok(plug:pirateKey() == nil, "sem chave: Open-Meteo")
plug:setSetting("pirate_key", KEY)
T.eq(plug:pirateKey(), KEY, "chave do menu")
T.eq(plug:weatherSourceText(), "Pirate Weather", "fonte mostrada")
plug:setSetting("weather_provider", "openmeteo")
T.ok(plug:pirateKey() == nil and plug:weatherSourceText() == "Open-Meteo", "Open-Meteo forçado ignora a chave")
plug:setSetting("weather_provider", "auto")
T.ok(not plug:reportText():find(KEY, 1, true), "a chave não entra no relatório")
plug:setSetting("pirate_key", nil)

T.suite("tarefas do Mindwtr têm prioridade sobre o calendário")
T.eq(Mindwtr.normTitle("☐ Orientação:  Revisão do ARTIGO "), "orientacao: revisao do artigo", "título comparável")
local tasks = {
    { title = "Orientação: revisão do artigo", status = "next", due = "2026-12-16", start = "" },
    { title = "Ligar para a gráfica", status = "next", due = "2026-12-12T15:00", start = "" },
    { title = "Sem prazo", status = "next", due = "", start = "" },
}
local events = {
    { summary = "orientacao: revisão do artigo", start = loc(2026, 12, 16), finish = loc(2026, 12, 17), all_day = true, calendar = "Mindwtr" },
    { summary = "Ligar para a gráfica", start = loc(2026, 12, 12, 15), finish = loc(2026, 12, 12, 15, 30) },
    { summary = "Ligar para a gráfica", start = loc(2026, 12, 13, 15), finish = loc(2026, 12, 13, 16) },
    { summary = "Sem prazo", start = loc(2026, 12, 12, 10), finish = loc(2026, 12, 12, 11) },
    { summary = "Ligar para a gráfica", start = loc(2026, 12, 12, 15), is_task = true },
}
local kept = Mindwtr.dropSynced(events, tasks)
local names = {}
for _, e in ipairs(kept) do names[#names + 1] = os.date("%d", e.start) .. ":" .. e.summary .. (e.is_task and "*" or "") end
T.eq(table.concat(names, "|"), "13:Ligar para a gráfica|12:Sem prazo|12:Ligar para a gráfica*",
    "sai a cópia do calendário; outro dia, sem prazo e a própria tarefa ficam")
T.eq(Mindwtr.dropSynced(events, {}), events, "sem tarefas: calendário intacto")
T.eq(#Mindwtr.dropSynced({}, tasks), 0, "sem eventos: nada")

local dir = plug:icsDir()
require("repouso_safe").writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize(tasks, now))
Mindwtr.invalidate()
plug:setSetting("mindwtr_url", "https://dav.exemplo/m")
T.eq(#plug:dropSyncedEvents(events), 3, "plugin tira as cópias")
plug:setSetting("mindwtr_in_agenda", false)
T.eq(#plug:dropSyncedEvents(events), 5, "tarefas fora da agenda: calendário intacto")
plug:setSetting("mindwtr_in_agenda", nil)
local merged = plug:withTaskEvents(plug:dropSyncedEvents(events), now, now + 7 * 86400, now)
local n_graf = 0
for _, e in ipairs(merged) do if e.summary == "Ligar para a gráfica" and os.date("%d", e.start) == "12" then n_graf = n_graf + 1 end end
T.eq(n_graf, 2, "na agenda: a tarefa do Mindwtr (e a cópia de teste já marcada) — nenhuma do calendário")
plug:setSetting("mindwtr_url", nil)
os.execute("rm -rf '" .. tmp .. "'")

T.suite("bateria carregando por extenso")
local S = require("stubs")
local V = require("repouso_view")
local function topText(ctxt)
    local found
    local function scan(w) if type(w) ~= "table" or found then return end
        if type(w.text) == "string" and (w.text:find("Bateria", 1, true) or w.text:find("Carregando", 1, true)) then found = w.text end
        for _, c in ipairs(w) do scan(c) end end
    scan(V.build(ctxt))
    return found
end
local base = { mode = "screensaver", now = now, events = {}, books = {}, show_battery = true }
S.charging, S.battery = true, 19
T.eq(topText(base), "Carregando 19%", "sem estatísticas")
local withst = { mode = "screensaver", now = now, events = {}, books = {}, show_battery = true,
    stats = { today_secs = 18 * 60, streak = 6 }, daily_goal_min = 30 }
local t = topText(withst)
T.ok(t:find("^Carregando 19%%") and not t:find("+", 1, true), "com estatísticas: sem o \"+\" abreviado")
-- 6.0.2: bateria e estatísticas são duas áreas de toque (bateria / semana)
local all, actions = {}, {}
local function scan2(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" then all[#all + 1] = w.text end
    if type(w.action) == "table" then for k in pairs(w.action) do actions[k] = true end end
    for _, c in ipairs(w) do scan2(c) end end
scan2(V.build(withst))
T.ok(table.concat(all, "\n"):find("faltam 12 min para a meta", 1, true), "meta do dia continua")
T.ok(actions.battery, "toque na bateria abre a janela da bateria")
T.ok(actions.reading, "toque nas estatísticas abre a leitura da semana")
S.charging, S.battery = nil, nil
