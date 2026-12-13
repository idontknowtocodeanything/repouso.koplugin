-- 4.8.2: atualização automática não congela a leitura.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local CalendarStore = require("repouso_calendarstore")
local Weather = require("repouso_weather")
local HttpClient = require("repouso_http")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug.calendarUrls = function() return { "https://cal.exemplo/1.ics", "https://cal.exemplo/2.ics" } end
plug.weatherConfigured = function() return true end
plug.mindwtrConfigured = function() return false end
plug.newsConfigured = function() return false end
plug.isReading = function() return false end
Main.busy_until = 0
Main._suspended = nil

local calls, timeouts = {}, {}
local orig_dl, orig_wf = CalendarStore.downloadAll, Weather.fetch
CalendarStore.downloadAll = function(_, urls)
    calls[#calls + 1] = "cal:" .. urls[1]:match("(%d)%.ics$")
    timeouts[#timeouts + 1] = HttpClient.default_timeout or false
    return 1, {}
end
Weather.fetch = function()
    calls[#calls + 1] = "clima"
    timeouts[#timeouts + 1] = HttpClient.default_timeout or false
    return true
end
local function drain(n) for _ = 1, n or 10 do S.runScheduled() end end

T.suite("4.8.2: automático em etapas, com tempos curtos")
local done = false
plug:download(true, true, true, function() done = true end)
T.eq(#calls, 1, "uma etapa por vez (a tela responde entre elas)")
drain()
T.eq(table.concat(calls, ","), "cal:1,cal:2,clima", "cada calendário e o clima numa etapa")
T.ok(done, "termina e avisa")
T.ok(timeouts[1] == Main.AUTO_TIMEOUT and timeouts[3] == Main.AUTO_TIMEOUT, "tempos curtos em cada pedido")
T.ok(Main.AUTO_TIMEOUT[1] <= 6, "link morto falha em poucos segundos")
T.eq(HttpClient.default_timeout, nil, "o tempo curto não vaza para os pedidos do usuário")

T.suite("4.8.2: para ao bloquear ou ao abrir um livro")
calls, done = {}, false
plug:download(true, true, true, function() done = true end)
Main._suspended = true
drain()
T.eq(#calls, 1, "Kindle bloqueado no meio: as outras etapas não rodam")
T.ok(done, "e encerra")
Main._suspended = nil
calls, done = {}, false
plug:download(true, true, true, function() done = true end)
plug.isReading = function() return true end
drain()
T.ok(#calls == 1 and done, "livro aberto no meio: para")
plug.isReading = function() return false end

T.suite("4.8.2: lendo, nada de rede em segundo plano")
calls = {}
plug.isReading = function() return true end
local cb = false
plug.staleParts = function() return true, true end
plug:autoRefresh(function() cb = true end)
drain()
T.ok(#calls == 0 and cb, "livro aberto: a atualização automática espera")
plug.isReading = function() return false end

T.suite("4.8.2: o usuário pedindo: tudo de uma vez, com a mensagem")
calls = {}
S.shown = {}
plug:download(false, true, true)
drain(10)
T.eq(#calls, 3, "atualização pedida roda inteira")
-- 5.3.1: etapa por etapa, com tempos próprios (mais curtos que os do KOReader)
T.eq(timeouts[#timeouts], Main.USER_TIMEOUT, "com os tempos do pedido do usuário")

CalendarStore.downloadAll, Weather.fetch = orig_dl, orig_wf

T.suite("4.8.2: aviso do modo sem framework")
T.ok(Main.NOFW_WARNING:find("firmware 5.x", 1, true) and Main.NOFW_WARNING:find("KUAL", 1, true), "explica o risco e a saída")
T.ok(pcall(Main.warnNoFramework), "o aviso abre sem erro")
local orig_getenv = os.getenv
os.getenv = function(k) if k == "STOP_FRAMEWORK" then return "yes" end return orig_getenv(k) end -- luacheck: ignore
T.ok(Main.noFramework(), "detecta o modo sem framework")
os.getenv = orig_getenv -- luacheck: ignore
