-- 5.4.2: bloqueio leve com livro aberto (sem banco, sem decodificar capas)
-- e preparo do bloqueio com o aparelho acordado.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Extras = require("repouso_extras")
local BookAdvisor = require("repouso_bookadvisor")
local Stats = Extras.Stats

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("5.4.2: estatísticas só da memória")
local now = os.time()
local day = os.date("%Y-%m-%d", now)
Stats._cache = { today_secs = 600, streak = 3, avg_daily_secs = 900, left_secs = 1 }
Stats._cache_key = day .. "|0|x|1|nil"
Stats._books = { abc123 = { at = now, total = 1000, pages_read = 10 } }
local r = Stats.get({ cache_only = true, md5 = "abc123", page = 50, pages = 60, db_path = "/nao/existe.sqlite3" })
T.ok(r ~= nil, "devolve o último resultado sem abrir o banco")
T.eq(r and r.today_secs, 600, "tempo de hoje guardado")
T.eq(r and r.left_secs, 1000, "faltam ~ refeito para a página atual (10 páginas x 100 s)")
T.ok(r and r.from_cache, "marcado como vindo da memória")
T.eq(Stats._cache.left_secs, 1, "não altera o resultado guardado")
r = Stats.get({ cache_only = true, md5 = "outro", page = 1, pages = 9 })
T.eq(r and r.left_secs, nil, "livro sem total guardado: sem faltam ~")
Stats._books.abc123.pages_read = 3
r = Stats.get({ cache_only = true, md5 = "abc123", page = 1, pages = 9 })
T.eq(r and r.left_secs, nil, "poucas páginas lidas: sem estimativa")
Stats._cache_key = "2000-01-01|0|x|1|nil"
T.eq(Stats.get({ cache_only = true }), nil, "resultado de outro dia: nada (sem banco)")
Stats._cache, Stats._cache_key = nil, nil
T.eq(Stats.get({ cache_only = true }), nil, "nada calculado: nada (sem banco)")

T.suite("5.4.2: opções das estatísticas")
Main.lock_light = true
T.ok(plug:statsOpts("screensaver", nil).cache_only, "bloqueio leve: só memória")
T.ok(not plug:statsOpts("standby", nil).cache_only, "painel: consulta normal")
Main.lock_light = nil
T.ok(not plug:statsOpts("screensaver", nil).cache_only, "bloqueio sem livro: consulta normal")

T.suite("5.4.2: bloqueio com livro aberto")
local real_get, real_cover, real_reading, real_current = Stats.get, BookAdvisor.getCover, plug.isReading, BookAdvisor.current
local stats_calls, cover_calls = {}, 0
Stats.get = function(opts) stats_calls[#stats_calls + 1] = opts; return nil end
BookAdvisor.getCover = function() cover_calls = cover_calls + 1; return nil end
BookAdvisor.current = function() return { file = "/livros/atual.epub", title = "Atual", page = 5, pages = 100 } end
plug.isReading = function() return true end
plug:setSetting("show_covers", true)
plug:setSetting("show_stats", true)
plug._stats_cache = nil
local seen_light
local real_build = plug.buildContext
plug.buildContext = function(p, mode) seen_light = Main.lock_light; return real_build(p, mode) end
local ok = pcall(plug.showAsScreensaver, plug, {})
S.runScheduled()
plug.buildContext = real_build
T.ok(ok, "a tela de descanso monta")
T.ok(seen_light, "montou em modo leve")
T.eq(Main.lock_light, nil, "modo leve termina com o bloqueio")
local any_db = false
for _, o in ipairs(stats_calls) do if not o.cache_only then any_db = true end end
T.ok(not any_db, "nenhuma consulta ao banco de estatísticas ao bloquear")
T.eq(cover_calls, 0, "nenhuma capa decodificada ao bloquear")
T.ok(Main.diag.lock_light, "diagnóstico registra o bloqueio leve")
Main.diag.last_call = os.time()
T.ok(plug:diagnosticText():find("leve", 1, true) ~= nil, "aparece no diagnóstico")

T.suite("5.4.2: modo leve some mesmo se o bloqueio falhar")
local real_show = plug.showAsScreensaver
Main.lock_light = true
Main.onResume(plug)
T.eq(Main.lock_light, nil, "ao acordar")

T.suite("5.4.2: preparo com o aparelho acordado")
stats_calls, cover_calls = {}, 0
Main._suspended = nil
plug:warmReading()
T.eq(#stats_calls, 1, "uma consulta às estatísticas")
T.ok(stats_calls[1] and not stats_calls[1].cache_only, "acordado: consulta o banco")
T.eq(cover_calls, 1, "decodifica a capa do livro atual")
plug:warmReading()
T.eq(cover_calls, 1, "a capa fica guardada (não decodifica de novo)")
Main._suspended = true
stats_calls = {}
plug:warmReading()
T.eq(#stats_calls, 0, "bloqueado: não prepara")
Main._suspended = nil
plug.isReading = function() return false end
plug:warmReading()
T.eq(#stats_calls, 0, "sem livro aberto: não prepara")
plug.isReading = function() return true end

T.suite("5.4.2: virar páginas prepara no máximo a cada 10 minutos")
local warm_n = 0
local real_warm, real_caches = plug.warmReading, plug.warmCaches
plug.warmCaches = function() end -- o pré-cálculo agendado ao acordar não conta aqui
for _ = 1, 5 do S.runScheduled() end
plug.warmReading = function() warm_n = warm_n + 1 end
Main._warm_reading_at = nil
Main.busy_until = 0
plug:onPageUpdate(); plug:onPageUpdate(); plug:onPageUpdate()
for _ = 1, 5 do S.runScheduled() end
T.eq(warm_n, 1, "várias páginas seguidas: um preparo só")
Main._warm_reading_at = os.time()
plug:onPageUpdate()
for _ = 1, 5 do S.runScheduled() end
T.eq(warm_n, 1, "dentro de 10 minutos: não prepara de novo")
Main._warm_reading_at = os.time() - 700
Main._suspended = true
plug:onPageUpdate()
for _ = 1, 5 do S.runScheduled() end
T.eq(warm_n, 1, "bloqueado: não agenda")
Main._suspended = nil
T.eq(plug:onPageUpdate(), nil, "não consome o evento (outros plugins recebem)")
for _ = 1, 5 do S.runScheduled() end
T.eq(warm_n, 2, "passados 10 minutos: prepara de novo")
plug.warmReading, plug.warmCaches = real_warm, real_caches
plug.showAsScreensaver = real_show

Stats.get, BookAdvisor.getCover, plug.isReading, BookAdvisor.current = real_get, real_cover, real_reading, real_current

T.suite("5.4.2: aviso sobre o Customisable Sleep Screen")
T.eq(#Main.sleepConflicts(), 0, "sem o plugin: nada")
local css_value
package.loaded["css_settings"] = { plugin = function()
    return { readSetting = function() return css_value end }
end }
local notes = Main.sleepConflicts()
T.eq(#notes, 1, "exportação ao bloquear ligada por padrão")
T.ok(notes[1]:find("exporta", 1, true) ~= nil, "explica a exportação")
css_value = false
T.eq(#Main.sleepConflicts(), 0, "exportação desligada: nada")
S.settings.screensaver_type = "customisable_ss"
T.eq(#Main.sleepConflicts(), 1, "escolhido como tela de descanso: avisa")
T.ok(plug:diagnosticText():find("Outro plugin:", 1, true) ~= nil, "aparece no diagnóstico")
S.settings.screensaver_type = nil
package.loaded["css_settings"] = { plugin = function() error("quebrado") end }
local okc = pcall(Main.sleepConflicts)
T.ok(okc, "configuração dele ilegível: não trava")
package.loaded["css_settings"] = nil
