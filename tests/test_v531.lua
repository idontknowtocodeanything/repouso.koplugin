-- 5.3.1: weak connection does not freeze, update in cancellable steps,
-- Mindwtr queue in a single write, full-screen news item.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local HttpClient = require("repouso_http")
local CalendarStore = require("repouso_calendarstore")
local Weather = require("repouso_weather")
local Mindwtr = require("repouso_mindwtr")
local RSS = require("repouso_rss")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local function drain(n) for _ = 1, n or 12 do S.runScheduled() end end

T.suite("5.3.1: disjuntor de rede")
HttpClient.markUp()
local t0 = 1000000
T.ok(not HttpClient.isDown(t0), "começa fechado")
HttpClient.markDown("host not found", t0)
T.ok(not HttpClient.isDown(t0), "um servidor não encontrado não derruba tudo")
HttpClient.markDown("host not found", t0)
T.ok(HttpClient.isDown(t0 + 1), "segunda falha seguida: abre")
HttpClient.markUp()
HttpClient.markDown("timeout", t0)
T.ok(HttpClient.isDown(t0 + 10), "tempo esgotado: abre na hora")
T.ok(not HttpClient.isDown(t0 + HttpClient.DOWN_SECS + 1), "e fecha sozinho depois de alguns minutos")
T.ok(HttpClient.isWeakError("Network is unreachable") and not HttpClient.isWeakError("HTTP 404"), "erros de rede ruim")
-- background gives up at once with the breaker open
HttpClient.markUp(); HttpClient.markDown("timeout")
local body, err = HttpClient.inBackground(nil, HttpClient.request, "https://exemplo.invalid/x")
T.eq(body, nil, "segundo plano: não tenta")
T.ok(err and err:find(HttpClient.WEAK_TEXT, 1, true), "e diz por quê")
T.eq(HttpClient.background, nil, "o estado volta ao normal")
local okb = pcall(HttpClient.inBackground, nil, function() error("x") end)
T.ok(not okb and HttpClient.background == nil, "mesmo com erro o estado volta")
local m = HttpClient.mark()
T.ok(not HttpClient.failedSince(m), "falha antiga não conta como nova")
HttpClient.markDown("timeout")
T.ok(HttpClient.failedSince(m), "falha nova conta")
HttpClient.markUp()

T.suite("5.3.1: clima não tenta a segunda fonte com a rede caída")
local tries = 0
local fake = { get = function() tries = tries + 1; return nil, "timeout" end }
local ok, werr = Weather.fetch(TESTDIR, -23, -46, { key = "chave-de-teste-123456" }, fake)
T.eq(ok, nil, "falhou")
T.eq(tries, 1, "uma tentativa só (antes: Pirate e depois Open-Meteo)")
T.ok(not tostring(werr):find("chave-de-teste", 1, true), "sem a chave no erro")
tries = 0
fake.get = function() tries = tries + 1; if tries == 1 then return nil, "HTTP 500", 500 end return nil, "x" end
Weather.fetch(TESTDIR, -23, -46, { key = "chave-de-teste-123456" }, fake)
T.eq(tries, 2, "erro do servidor: ainda tenta o Open-Meteo")

T.suite("5.3.1: notícias param no primeiro feed com rede caída")
HttpClient.markUp()
local feed_calls = 0
local rhttp = { get = function() feed_calls = feed_calls + 1; HttpClient.markDown("timeout"); return nil, "timeout" end,
    request = function() feed_calls = feed_calls + 1; HttpClient.markDown("timeout"); return nil, "timeout" end }
local feeds = { { title = "A", group = "G", url = "https://a.exemplo/rss" }, { title = "B", group = "G", url = "https://b.exemplo/rss" },
    { title = "C", group = "G", url = "https://c.exemplo/rss" } }
local _, errs = RSS.fetch(TESTDIR, feeds, rhttp, os.time())
T.eq(feed_calls, 1, "um feed tentado, não três")
T.ok(table.concat(errs, "|"):find("2 feed(s) não tentado(s)", 1, true), "diz quantos ficaram")
HttpClient.markUp()

T.suite("5.3.1: atualização do usuário em etapas, cancelável")
plug.calendarUrls = function() return { "https://cal.exemplo/1.ics", "https://cal.exemplo/2.ics" } end
plug.weatherConfigured = function() return true end
plug.mindwtrConfigured = function() return false end
plug.newsConfigured = function() return false end
plug.isReading = function() return false end
Main._suspended = nil
local calls = {}
local orig_dl, orig_wf = CalendarStore.downloadAll, Weather.fetch
CalendarStore.downloadAll = function(_, urls) calls[#calls + 1] = urls[1]; return 1, {} end
Weather.fetch = function() calls[#calls + 1] = "clima"; return true end
S.shown = {}
plug:download(false, true, true)
T.eq(#calls, 1, "uma etapa por vez")
local prog = S.shown[#S.shown]
T.ok(prog and prog.text:find("(1 de 3)", 1, true) and prog.text:find("cancelar", 1, true), "mostra a etapa e como cancelar")
prog.dismiss_callback() -- tap on the message
drain()
T.eq(#calls, 1, "cancelada: as outras etapas não rodam")
T.ok(S.shown[#S.shown].text:find("interrompida (cancelada)", 1, true), "e diz que foi cancelada")
-- network dropping midway: stops and explains
calls = {}
CalendarStore.downloadAll = function(_, urls) calls[#calls + 1] = urls[1]; HttpClient.markDown("timeout"); return 0, { "timeout" } end
S.shown = {}
plug:download(false, true, true)
drain()
T.eq(#calls, 1, "rede caiu: não tenta o resto")
local last = S.shown[#S.shown].text
T.ok(last:find(HttpClient.WEAK_TEXT, 1, true) and last:find("2 etapa(s) não tentada(s)", 1, true), "explica: conexão fraca")
T.eq(HttpClient.background, nil, "pedidos voltam ao normal")
T.eq(HttpClient.default_timeout, nil, "tempos voltam ao normal")
-- automatic with the breaker open: does not even start the network
calls = {}
local cb = false
plug:download(true, true, true, function() cb = true end)
drain()
T.ok(#calls == 0 and cb, "automático com a rede caída: espera")
HttpClient.markUp()
-- Tasks refresh: only Mindwtr
CalendarStore.downloadAll = function(_, urls) calls[#calls + 1] = urls[1]; return 1, {} end
calls = {}
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://dav.exemplo/mw/", "u", "p" end
local fetched = 0
local orig_mf = Mindwtr.fetch
Mindwtr.fetch = function() fetched = fetched + 1; return true, 3 end
plug.newsConfigured = function() return true end
local news = 0
local orig_fn = plug.fetchNews
plug.fetchNews = function() news = news + 1; return "Notícias: ok" end
plug:download(false, "mindwtr", false)
drain()
T.eq(#calls, 0, "Tarefas › Atualizar: nenhum calendário")
T.eq(news, 0, "nem notícias")
T.eq(fetched, 1, "só o Mindwtr")
S.shown = {}
plug:download(false, "agenda", false)
drain()
T.eq(#calls, 2, "Agenda › Atualizar: calendários")
T.eq(news, 0, "sem notícias")
-- with the queue sent, does not download data.json again
local Queue = require("repouso_mwqueue")
plug:setSetting("mindwtr_queue", { { op = "complete", id = "t1", at = os.time() } })
local orig_many = Mindwtr.writeMany
Mindwtr.writeMany = function(_, _, _, _, ops, _, _, result)
    result.applied, result.dropped = {}, {}
    for i = 1, #ops do result.applied[i] = i end
    return true
end
local okn = package.loaded["ui/network/manager"]
package.loaded["ui/network/manager"] = { isConnected = function() return true end }
fetched = 0
plug:download(false, "mindwtr", false)
drain()
T.eq(#Queue.list(plug), 0, "fila enviada")
T.eq(fetched, 0, "e não baixa tudo de novo")
package.loaded["ui/network/manager"] = okn
Mindwtr.writeMany, Mindwtr.fetch, plug.fetchNews = orig_many, orig_mf, orig_fn
CalendarStore.downloadAll, Weather.fetch = orig_dl, orig_wf

T.suite("5.3.1: notícia em tela cheia")
T.eq(Panels.newsSubtitle("Noticias"), nil, "grupo 'Noticias' não repete o título")
T.eq(Panels.newsSubtitle("NOTÍCIAS"), nil, "nem em maiúsculas")
T.eq(Panels.newsSubtitle("Esporte"), "Esporte", "outro grupo aparece")
T.ok(Popup.contentWidth(true) > Popup.contentWidth(), "tela cheia é mais larga")
T.ok(Popup.contentHeight(true) > Popup.contentHeight(), "e mais alta")
local nit = { title = "Manchete", feed = "Jornal", group = "Noticias", link = "https://j.exemplo/1", key = "k1",
    date = os.time(), summary = "Resumo." }
local pop = Panels.showNewsText(plug, nit, "Texto da notícia.", true)
T.ok(pop.fullscreen and pop.covers_fullscreen, "abre em tela cheia")
T.eq(pop.subtitle, nil, "sem 'Noticias' ao lado de 'Notícia'")
T.ok(pop.frame.width == pop.dimen.w and pop.frame.height == pop.dimen.h, "o fundo cobre a tela toda")
local Device = require("device")
T.ok(pop:onTapOutside(nil, { pos = { x = Device.screen:getWidth() - 2, y = 2 } }), "× no canto fecha")

T.suite("6.6: combinação sugerida saiu do menu")
T.eq(plug.applySuggestedLock, nil, "sem a função")
do
    local mi = {}
    plug:addToMainMenu(mi)
    local found
    local function walk(list, depth)
        if depth > 8 or type(list) ~= "table" then return end
        for _, it in ipairs(list) do
            local okt, txt = pcall(function() return it.text or (it.text_func and it.text_func()) end)
            if okt and type(txt) == "string" and txt:find("combinação sugerida", 1, true) then found = txt end
            walk(it.sub_item_table, depth + 1)
        end
    end
    walk(mi.repouso.sub_item_table, 0)
    T.eq(found, nil, "nenhum item da combinação sugerida")
end

T.suite("5.3.1: confirmações respondem na hora")
local Safe = require("repouso_safe")
local ran
local f = Safe.later("teste", function(a, b) ran = (a or "") .. (b or "") end)
f("x", "y")
T.eq(ran, nil, "não roda dentro do toque (a caixa fecha antes)")
S.runScheduled()
T.eq(ran, "xy", "roda logo depois, com os mesmos dados")
local g = Safe.later("teste erro", function() error("falhou") end)
g()
T.ok(pcall(S.runScheduled), "erro não derruba o KOReader")
-- popup closes clearing only its area
local UI = require("ui/uimanager")
local realDirty = UI.setDirty
local got
UI.setDirty = function(_, _, r) got = r end
local p2 = Popup:new{ title = "x", content = require("ui/widget/verticalspan"):new{ width = 10 } }
p2.frame.dimen = require("ui/geometry"):new{ x = 10, y = 20, w = 100, h = 50 }
p2:onCloseWidget()
UI.setDirty = realDirty
local kind, region
if type(got) == "function" then kind, region = got() end
T.eq(kind, "flashui", "limpa com flashui")
T.ok(region and region.w == 100 and region.y == 20, "só a área da janela")

T.suite("5.3.1: bloqueio com livro aberto só usa o que já está pronto")
local BookAdvisor = require("repouso_bookadvisor")
local Extras = require("repouso_extras")
local real_compute = BookAdvisor._compute
local computed = 0
BookAdvisor._compute = function() computed = computed + 1; return { { file = TESTDIR .. "/nao-existe.epub" } } end
BookAdvisor._last, BookAdvisor._last_key, BookAdvisor._cache = nil, nil, nil
local r = BookAdvisor.suggest{ home_dir = "/x", allow_stale = true, never_compute = true }
T.eq(computed, 0, "sem lista pronta: não varre a pasta no bloqueio")
T.eq(#r, 0, "e mostra sem sugestões")
BookAdvisor.suggest{ home_dir = "/x" }
T.eq(computed, 1, "fora do bloqueio calcula")
BookAdvisor.invalidate()
BookAdvisor.suggest{ home_dir = "/outra", count = 5, allow_stale = true, never_compute = true }
T.eq(computed, 1, "configuração mudou: no bloqueio usa a última lista mesmo assim")
BookAdvisor._compute = real_compute
BookAdvisor._last, BookAdvisor._last_key, BookAdvisor._cache = nil, nil, nil
-- highlight: on lock does not open the book files
Extras.Highlight.invalidate()
Extras.Highlight._value = { text = "grifo de ontem" }
local opened = 0
local DS = package.loaded["docsettings"]
package.loaded["docsettings"] = { open = function() opened = opened + 1; return { readSetting = function() end } end }
local q = Extras.Highlight.today({ { file = "a" }, { file = "b" } }, nil, function() return nil end, false, { cached_only = true })
T.eq(opened, 0, "bloqueio: nenhum arquivo de livro aberto")
T.eq(q and q.text, "grifo de ontem", "usa o último grifo escolhido")
Extras.Highlight.today({ { file = "a" }, { file = "b" } }, nil, function() return nil end, false, {})
T.eq(opened, 2, "fora do bloqueio procura")
package.loaded["docsettings"] = DS
Extras.Highlight.invalidate(); Extras.Highlight._value = nil
-- the lock context asks only for what is ready
local seen
local realToday = Extras.Highlight.today
Extras.Highlight.today = function(_, _, _, _, o) seen = o; return nil end
plug:setSetting("lock_template", "quote")
pcall(plug.buildContext, plug, "screensaver")
T.ok(seen and seen.cached_only, "tela de descanso: grifo só do cache")
seen = nil
pcall(plug.buildContext, plug, "standby")
T.ok(not (seen and seen.cached_only), "painel: pode procurar")
Extras.Highlight.today = realToday
plug:setSetting("lock_template", nil)
