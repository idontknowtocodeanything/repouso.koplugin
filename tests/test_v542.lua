-- 5.4.2: light lock with an open book (no database, no cover decoding)
-- and lock setup while the device is awake.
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
Stats._books = { abc123 = { at = now, cap = 120, avg_time = 100 } }
local r = Stats.get({ cache_only = true, md5 = "abc123", page = 50, pages = 60, db_path = "/nao/existe.sqlite3" })
T.ok(r ~= nil, "devolve o último resultado sem abrir o banco")
T.eq(r and r.today_secs, 600, "tempo de hoje guardado")
T.eq(r and r.left_secs, math.floor(100 * 60 * (1 - 50 / 60)), "faltam ~ refeito para a página atual (10 páginas x 100 s)")
T.ok(r and r.from_cache, "marcado como vindo da memória")
T.eq(Stats._cache.left_secs, 1, "não altera o resultado guardado")
r = Stats.get({ cache_only = true, md5 = "outro", page = 1, pages = 9 })
T.eq(r and r.left_secs, nil, "livro sem total guardado: sem faltam ~")
Stats._books.abc123.avg_time = nil
r = Stats.get({ cache_only = true, md5 = "abc123", page = 1, pages = 9 })
T.eq(r and r.left_secs, nil, "livro sem média por página: sem estimativa")
r = Stats.get({ cache_only = true, md5 = "abc123", page = 1, pages = 9, live_avg = 60 })
T.eq(r and r.left_secs, math.floor(60 * 9 * (1 - 1 / 9)), "sem a média do banco: a do plugin Estatísticas (como o SimpleUI)")
Stats._books.abc123.avg_time = 100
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
plug.warmCaches = function() end -- the precomputation scheduled on wake-up does not count here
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

T.suite("5.4.3: trecho do dia")
local V = require("repouso_view")
T.eq(V.quoteText("  Turn your notes\n into a  draft. "), "“Turn your notes into a draft.”", "espaços e quebras limpos")
T.eq(V.quoteText("“Já entre aspas”"), "“Já entre aspas”", "sem aspas duplicadas")
T.eq(V.quoteText('"retas"'), "“retas”", "aspas retas viram curvas")
T.eq(V.quoteText("«francesas»"), "“francesas”", "aspas angulares")
T.eq(V.quoteText("   "), nil, "grifo vazio: nada")
T.eq(V.quoteText("\"\""), "“\"\"”", "só aspas: não apaga tudo")
T.eq(V.quoteSource({ title = "How to Take Smart Notes. One Simple Technique to Boost Writing", author = "Sönke Ahrens" }),
    "— How to Take Smart Notes, Sönke Ahrens", "título longo perde o subtítulo")
T.eq(V.quoteSource({ title = "Livro: um subtítulo muito comprido aqui" }), "— Livro", "subtítulo com dois-pontos")
T.eq(V.quoteSource({ title = "Curto: sub" }), "— Curto: sub", "título curto fica inteiro")
T.eq(V.quoteSource({ title = "Nós", author = "Autor Um\nAutor Dois" }), "— Nós, Autor Um", "vários autores: o primeiro")
T.eq(V.quoteSource({ author = "Só Autor" }), "— Só Autor", "sem título")
T.eq(V.quoteSource({}), "", "sem nada")
T.eq(V.quoteSource(nil), "", "sem grifo")

-- the text box has the height of the text (before, it was always 4 lines)
S.textboxes = {}
local Q = V._buildQuote
if Q then
    local g = Q({ quote = { text = "Curto.", title = "Livro" }, mode = "screensaver" }, 500, 400)
    local box
    for _, b in ipairs(S.textboxes) do if b.text == "“Curto.”" then box = b end end
    T.ok(box and box.height and box.height < 40, "trecho de 1 linha: caixa de 1 linha")
    T.ok(g ~= nil, "monta")
end

T.suite("5.4.3: serviço do framework")
T.eq(Main.kafPresent("com.lab126.powerd\ncom.lab126.kaf\n"), true, "na lista: presente")
T.eq(Main.kafPresent("com.lab126.powerd\ncom.lab126.wifid\n"), false, "lista completa sem ele: ausente")
T.eq(Main.kafPresent("lipc-probe: erro qualquer\n"), nil, "lista sem serviços do Kindle: não dá para saber (não recria)")
T.eq(Main.kafPresent(""), nil, "lista vazia: não dá para saber")
T.eq(Main.kafPresent(nil), nil, "sem resposta: não dá para saber")
-- on open without framework: nothing is scheduled to recreate the service
local real_getenv, real_kf = os.getenv, Main.checkFrameworkFlag
local kf_calls = 0
os.getenv = function(k) if k == "STOP_FRAMEWORK" then return "yes" end return real_getenv(k) end -- luacheck: ignore
Main.checkFrameworkFlag = function() kf_calls = kf_calls + 1 end
Main._start_notice = nil
local p2 = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() p2:init() end)
for _ = 1, 5 do S.runScheduled() end
T.eq(kf_calls, 0, "abrir sem framework não mexe no serviço")
os.getenv, Main.checkFrameworkFlag = real_getenv, real_kf -- luacheck: ignore

T.suite("5.4.3: lista da tarefa em coluna estreita")
local V2 = require("repouso_view")
local long = "Correção · Texto para Questão 11/21 (+1 lista): Revisar introdução · Conferir citações"
local function texts(w, acc) acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do texts(c, acc) end
    return acc end
local function hasText(view, t) for _, x in ipairs(texts(view)) do if x == t then return true end end return false end
local base = { mode = "standby", now = os.time(), events = {}, books = {}, tasks_line = "2 tarefas para hoje",
    checklist_line = long, checklist_short = "Lista 11/21: Revisar introdução · Conferir citações" }
S.screen_w = 300
local okn, nv = pcall(V2.build, base)
T.ok(okn and hasText(nv, base.checklist_short), "tela estreita: forma curta inteira")
S.screen_w = 1400
local okw, wv = pcall(V2.build, base)
T.ok(okw and hasText(wv, long), "tela larga: a linha completa")
S.screen_w = nil
