-- 5.4: memória apertada no bloqueio com livro aberto, timers seguros na suspensão.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

local function meminfo(total_mb, avail_mb)
    return string.format("MemTotal: %d kB\nMemFree: 1000 kB\nMemAvailable: %d kB\n", total_mb * 1024, avail_mb * 1024)
end

T.suite("5.4: memória apertada")
-- 256 MB: limite de pouca memória = 8 -> 12 MB (mínimo); apertada abaixo de 24 MB
T.eq(Main.memoryLimitMB(meminfo(256, 100)), 12, "limite mínimo de 12 MB")
T.ok(Main.memoryTight(meminfo(256, 20)), "20 MB livres: apertada")
T.ok(not Main.memoryTight(meminfo(256, 30)), "30 MB livres: folgada")
local _, mb = Main.memoryTight(meminfo(256, 20))
T.eq(mb, 20, "devolve os MB livres")
T.ok(not Main.memoryTight("lixo"), "sem /proc/meminfo legível: não trava")

T.suite("5.4/5.8: bloqueio com livro aberto e memória apertada: só capas prontas")
local real_tight, real_reading = Main.memoryTight, plug.isReading
Main.memoryTight = function() return true, 18 end
plug.isReading = function() return true end
plug:setSetting("show_covers", true)
pcall(plug.showAsScreensaver, plug, {})
S.runScheduled()
T.ok(Main.tight_memory, "marcou memória apertada")
local ctx = plug:buildContext("screensaver")
T.ok(ctx.show_covers, "5.8: capas ligadas (só as já preparadas)")
T.eq(ctx.getCover("/nada/novo.epub", 100, 150), nil, "nada é decodificado no bloqueio")
local pctx = plug:buildContext("standby")
T.ok(pctx.show_covers, "o painel continua com capas")
T.ok(plug:diagnosticSummary():find("só capas já preparadas", 1, true) ~= nil, "aparece no resumo do diagnóstico")
-- sem livro aberto: o próximo bloqueio volta ao normal
plug.isReading = function() return false end
pcall(plug.showAsScreensaver, plug, {})
S.runScheduled()
T.ok(not Main.tight_memory, "sem livro aberto: volta ao normal")
Main.memoryTight, plug.isReading = real_tight, real_reading

T.suite("5.4: pré-cálculo não roda bloqueado nem depois de fechar")
local warmed = 0
local real_warm = plug.warmCaches
plug.warmCaches = function() warmed = warmed + 1 end
Main._suspended = true
plug:scheduleWarm(0)
for _ = 1, 5 do S.runScheduled() end
T.eq(warmed, 0, "bloqueado: não pré-calcula")
Main._suspended = nil
plug:scheduleWarm(0)
for _ = 1, 5 do S.runScheduled() end
T.eq(warmed, 1, "acordado: pré-calcula")
plug.warmCaches = real_warm

T.suite("5.4: rede extra só na tomada com a economia ligada")
S.charging, S.battery = false, 80
plug:setSetting("battery_saver", "off")
T.ok(plug:canDoExtraNetwork(), "economia desligada: pode")
plug:setSetting("battery_saver", "on")
T.ok(not plug:canDoExtraNetwork(), "economia ligada fora da tomada: não")
S.charging = true
T.ok(plug:canDoExtraNetwork(), "economia ligada na tomada: pode")
S.charging = false
-- procurar atualização respeita
local checked = 0
local HttpClient = require("repouso_http")
local real_bg = HttpClient.inBackground
HttpClient.inBackground = function() checked = checked + 1 end
plug:setSetting("update_check", true)
plug:setSetting("last_update_check", 0); plug:setSetting("last_update_try", 0)
plug:maybeCheckUpdate()
T.eq(checked, 0, "economia ligada: não procura atualização")
HttpClient.inBackground = real_bg
S.charging, S.battery = nil, nil
plug:setSetting("battery_saver", nil)

T.suite("5.4: erro da fila do Mindwtr aparece em Tarefas")
local Queue = require("repouso_mwqueue")
local Panels = require("repouso_panels")
plug:setSetting("mindwtr_url", "https://dav.exemplo/mw/")
Queue.push(plug, "complete", "t1", "Lavar a louça")
local pop = Panels.showTasks(plug)
T.ok(tostring(pop.subtitle):find("esperando o Wi-Fi", 1, true) ~= nil, "sem erro: esperando o Wi-Fi")
pcall(function() require("ui/uimanager"):close(pop) end)
-- envio falhou: o servidor respondeu com erro
local real_flush = Queue.flush
Queue.flush = function() return 0, 0, "HTTP 500" end
local real_nm = package.loaded["ui/network/manager"]
package.loaded["ui/network/manager"] = { isConnected = function() return true end }
plug:flushMindwtrQueue()
T.eq(Main.diag.mindwtr_queue_error, "HTTP 500", "guardou o erro")
pop = Panels.showTasks(plug)
T.ok(tostring(pop.subtitle):find("1 não enviada", 1, true) ~= nil, "subtítulo diz que não foi enviada")
pcall(function() require("ui/uimanager"):close(pop) end)
-- deu certo depois: o aviso some
Queue.flush = function(p) p:setSetting("mindwtr_queue", nil); return 1, 0, nil end
plug:flushMindwtrQueue()
T.eq(Main.diag.mindwtr_queue_error, nil, "enviou: limpa o erro")
Queue.flush = real_flush
package.loaded["ui/network/manager"] = real_nm
plug:setSetting("mindwtr_url", nil)

T.suite("5.4: invalidar caches num lugar só")
local RSS = require("repouso_rss")
local Extras = require("repouso_extras")
RSS._data, RSS._sig = { items = {} }, "x"
Extras.Highlight._day = 123
Main._tbr_memo = { "x" }
Main.invalidateCaches()
T.eq(RSS._data, nil, "notícias")
T.eq(Extras.Highlight._day, nil, "grifo do dia")
T.eq(Main._tbr_memo, nil, "lista para ler")

T.suite("5.4: configuração de tipo errado vale o padrão")
plug:setSetting("max_events", "abc")
T.eq(plug:getSetting("max_events"), Main.DEFAULTS.max_events, "texto num número: padrão")
plug:setSetting("max_events", "12")
T.eq(plug:getSetting("max_events"), 12, "número guardado como texto: convertido")
plug:setSetting("ics_urls", "https://x")
T.eq(type(plug:getSetting("ics_urls")), "table", "lista corrompida: lista vazia")
plug:setSetting("show_covers", "sim")
T.eq(plug:getSetting("show_covers"), true, "sim/não corrompido: padrão")
plug:setSetting("hide_on_panel", "x")
T.eq(plug:getSetting("hide_on_panel"), nil, "sem padrão, tipo errado: ausente")
plug:setSetting("theme", "dark")
T.eq(plug:getSetting("theme"), "dark", "tipo certo passa")
for _, k in ipairs({ "max_events", "ics_urls", "show_covers", "hide_on_panel", "theme" }) do plug:setSetting(k, nil) end
