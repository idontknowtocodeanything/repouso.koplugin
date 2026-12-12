-- 3.5: contagem regressiva, resumo da manhã, meta da semana, modo viagem,
-- exportar/importar, símbolos dos calendários, tempo do bloqueio e
-- blocos reaproveitados na tela acordada.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local Extras = require("repouso_extras")
local Countdown = Extras.Countdown

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)
local dir = S.dir .. "/v35"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("contagem regressiva")
local list = Countdown.parse("20/12/2026 Viagem\n# comentário\n15/03 Aniversário da Ana\n31/02/2027 Data errada\nlixo\n12/12 Hoje mesmo\n01/01/2020 Passou")
T.eq(#list, 4, "linhas válidas (data errada e lixo saem)")
T.eq(Countdown.text(list[1], now), "Viagem · faltam 8 dias", "uma vez")
T.eq(Countdown.text(list[3], now), "Hoje mesmo · é hoje", "hoje")
T.eq(Countdown.text({ day = 13, month = 12, name = "X" }, now), "X · amanhã", "amanhã")
T.eq(Countdown.daysTo(list[2], now), 93, "todo ano: a próxima (março de 2027)")
T.eq(Countdown.text(list[4], now), nil, "a que já passou some")
T.eq(Countdown.nearestText(list, now), "Hoje mesmo · é hoje", "a mais próxima")
T.eq(Countdown.nearestText({ list[2] }, now, 30), nil, "longe demais: não aparece")
T.eq(Countdown.nearestText({ list[2] }, now, 365), "Aniversário da Ana · faltam 93 dias", "dentro do limite")
local dash = Countdown.parse("20-12-2026 - Prova")
T.eq(dash[1] and dash[1].name, "Prova", "aceita traços")
-- arquivo contagem.txt + menu
plug:setSetting("countdowns", "25/12 Natal")
S.write(dir .. "/contagem.txt", "20/12/2026 Viagem\n")
T.eq(#plug:countdownList(), 2, "menu + arquivo")
T.eq(plug:countdownText(now), "Viagem · faltam 8 dias", "texto na tela")
local lines = plug:countdownLines(now)
T.ok(lines[1]:find("20-12-2026", 1, true), "janela com a data")
local v = V.build({ mode = "standby", now = now, events = {}, books = {}, countdown_text = "Viagem · faltam 8 dias" })
local found
for _, h in ipairs(v.repouso_hits) do if h.action.countdown then found = true end end
T.ok(found, "na tela, tocável")
S.infos = {}
plug:runAction({ countdown = true })
T.ok(S.infos[#S.infos] and S.infos[#S.infos]:find("Natal", 1, true), "o toque mostra todas")
plug:setSetting("countdowns", nil); os.remove(dir .. "/contagem.txt")

T.suite("resumo da manhã")
local P = require("repouso_panels")
local shown
local orig_show = P.showMorning
P.showMorning = function(_, data) shown = data end
plug:setSetting("morning_shown_day", nil)
T.ok(not plug:maybeMorning(loc(2026, 12, 12, 4)), "de madrugada: não")
T.ok(plug:maybeMorning(loc(2026, 12, 12, 7)), "de manhã: sim")
T.ok(shown and shown.events and shown.tasks, "com eventos e tarefas")
T.ok(not plug:maybeMorning(loc(2026, 12, 12, 8)), "uma vez por dia")
T.ok(plug:maybeMorning(loc(2026, 12, 13, 8)), "no outro dia, de novo")
plug:setSetting("morning_summary", false)
T.ok(not plug:maybeMorning(loc(2026, 12, 14, 8)), "desligado no menu")
plug:setSetting("morning_summary", nil)
P.showMorning = orig_show
local Popup = require("repouso_popup")
local c = V.palette(false)
local items = P.morningItems(400, c, { events = {}, tasks = { { title = "Leite", overdue = true } },
    today = { tmax = 27, tmin = 19, pop = 70, code = 61 }, rain = "chuva às 15h (70%)", countdown = "Viagem · faltam 8 dias" })
local texts = {}
for _, it in ipairs(items) do
    local function walk(w) if type(w) ~= "table" then return end
        if type(w.text) == "string" then texts[#texts + 1] = w.text end
        for _, ch in ipairs(w) do walk(ch) end end
    walk(it)
end
local all = table.concat(texts, "\n")
T.ok(all:find("Dia livre", 1, true), "sem eventos: dia livre")
T.ok(all:find("! Leite", 1, true), "tarefa atrasada marcada")
T.ok(all:find("máx 27° · mín 19° · chuva 70%", 1, true), "tempo de hoje")
T.ok(all:find("Viagem · faltam 8 dias", 1, true), "contagem no alto")
T.ok(Popup ~= nil, "janela")

T.suite("meta da semana na proteção de tela")
local orig_week = Extras.Stats.week
Extras.Stats.week = function() return { total = 2 * 3600, days = {}, best = 0 } end
Main._week_cache = nil
plug:setSetting("daily_goal_min", 30)
local wg = plug:weekGoal(now)
T.ok(wg and wg.secs == 7200 and wg.goal_secs == 30 * 60 * 7, "7 dias contra 7× a meta")
Extras.Stats.week = function() error("não devia consultar de novo") end
T.ok(plug:weekGoal(now + 60).secs == 7200, "guardada por 10 min")
plug:setSetting("show_week_goal", false)
T.eq(plug:weekGoal(now), nil, "desligada")
plug:setSetting("show_week_goal", nil)
Extras.Stats.week = orig_week
local vs = V.build({ mode = "screensaver", now = now, events = {}, books = {}, week_goal = { secs = 7200, goal_secs = 12600 } })
local sig = V.signature(vs)
T.ok(sig:find("Semana: 2 h de 3 h 30", 1, true) or sig:find("Semana:", 1, true), "texto da semana")

T.suite("modo viagem")
plug:setSetting("travel_mode", true)
plug:setSetting("weather_lat", -10); plug:setSetting("weather_lon", -40)
local ctx = plug:buildContext("standby")
T.ok(not ctx.show_weather and ctx.travel_mode, "sem clima")
T.eq(plug:staleText(now), nil, "sem aviso de dados velhos")
local downloaded = false
local orig_dl = plug.download
plug.download = function() downloaded = true end
local done = false
plug:autoRefresh(function() done = true end)
T.ok(done and not downloaded, "nada de downloads automáticos")
plug.download = orig_dl
local vt = V.build({ mode = "standby", now = now, events = {}, books = {}, travel_mode = true })
T.ok(V.signature(vt):find("Modo viagem", 1, true), "\"Modo viagem\" no canto")
plug:setSetting("travel_mode", nil)

T.suite("exportar e importar")
plug:setSetting("theme", "dark")
plug:setSetting("weather_city", "Cidade X")
plug:setSetting("mindwtr_pass", "segredo")
plug:setSetting("calendar_rules", { Trabalho = "weekdays" })
local n = plug:exportSettings()
T.ok(n and n >= 3, "exportou")
local text = S.read(plug:exportPath())
T.ok(text:find('"Cidade X"', 1, true) and text:find("weekdays", 1, true), "preferências no arquivo")
T.ok(not text:find("segredo", 1, true), "senha não vai para o arquivo")
plug:setSetting("theme", "light")
plug:setSetting("weather_city", nil)
local m = plug:importSettings(text)
T.ok(m and m >= 3, "importou")
T.eq(plug:getSetting("theme"), "dark", "tema de volta")
T.eq(plug:getSetting("weather_city"), "Cidade X", "cidade de volta")
T.eq(plug:getSetting("calendar_rules").Trabalho, "weekdays", "regras de volta")
T.eq(select(2, Main.readExport("os.remove('x')")), "o arquivo não tem as configurações", "código não roda")
T.ok(select(2, Main.readExport("return {")) ~= nil, "arquivo quebrado: erro, sem mudar nada")
local evil = Main.readExport("return { theme = os.time() }")
T.eq(evil, nil, "sem acesso a os/io dentro do arquivo")
local bad = plug:importSettings('return { theme = 5, days_ahead = "x", estranho = true, show_quote = false }')
T.eq(bad, 1, "tipos errados e chaves desconhecidas são ignorados")
T.eq(plug:getSetting("theme"), "dark", "tema intacto")
plug:setSetting("show_quote", nil); plug:setSetting("theme", nil); plug:setSetting("mindwtr_pass", nil)
plug:setSetting("calendar_rules", nil); plug:setSetting("weather_city", nil)

T.suite("símbolos dos calendários")
local map = Main.calendarSymbols({ Trabalho = true, Pessoal = true, Tarefa = true })
T.eq(map.Pessoal, "●", "ordem alfabética: Pessoal primeiro")
T.eq(map.Tarefa, "◆", "segundo")
T.eq(map.Trabalho, "▲", "terceiro")
local evs = { { summary = "A", start = now + 3600, finish = now + 7200, calendar = "Pessoal" },
    { summary = "B", start = now + 7200, finish = now + 9000, calendar = "Trabalho" } }
T.eq(V.symbolLegend(evs, map), "● Pessoal   ▲ Trabalho", "legenda só com os que aparecem")
T.eq(V.symbolLegend({ evs[1] }, map), nil, "um só calendário: sem legenda")
local va = V.build({ mode = "standby", now = now, events = evs, books = {}, calendar_tags = true, calendar_symbols = map })
local sa = V.signature(va)
T.ok(sa:find("  ●", 1, true) and not sa:find("  Pessoal\1", 1, true), "símbolo no lugar do nome")
plug:setSetting("calendar_marker", "symbol")
T.ok(plug:buildContext("standby").calendar_symbols ~= nil, "ligado no menu")
plug:setSetting("calendar_marker", nil)
T.eq(plug:buildContext("standby").calendar_symbols, nil, "padrão: nomes")

T.suite("tempo do bloqueio no canto")
Main.diag.timing_ms = 640
T.eq(plug:lockText(), nil, "desligado e rápido: nada")
plug:setSetting("show_lock_time", true)
T.eq(plug:lockText(), "bloqueio 0,6 s", "ligado: mostra")
Main.diag.timing_ms = 2400; Main.diag.timing_at = os.time()
plug:setSetting("show_lock_time", nil)
local lt, slow = plug:lockText()
T.ok(lt == "bloqueio lento: 2,4 s" and slow, "lento: aparece mesmo desligado")
local cl = plug:buildContext("standby")
T.ok(cl.lock_text == lt and cl.lock_slow, "no contexto da tela acordada")
T.eq(plug:buildContext("screensaver").lock_text, nil, "não na proteção de tela")
local vl = V.build({ mode = "standby", now = now, events = {}, books = {}, lock_text = lt, lock_slow = true })
local diag_hit
for _, h in ipairs(vl.repouso_hits) do if h.action.diagnostic then diag_hit = true end end
T.ok(diag_hit, "tocar abre o diagnóstico")
Main.diag.timing_ms = nil

T.suite("livros reaproveitados de um minuto para o outro")
local cache = {}
local books = { { file = "/a.epub", title = "A", author_text = "X" }, { file = "/b.epub", title = "B" } }
local function ctxm(min, bk)
    return { mode = "standby", now = loc(2026, 12, 12, 9, min), events = {}, books = bk or books,
        show_covers = false, section_cache = cache }
end
local function openHits(view)
    local out = {}
    for _, h in ipairs(view.repouso_hits) do if h.action.open then out[#out + 1] = h end end
    return out
end
V.beginCache(cache); local v1 = V.build(ctxm(1)); V.sweepCache(cache)
V.beginCache(cache); local v2 = V.build(ctxm(2)); V.sweepCache(cache)
local h1, h2 = openHits(v1), openHits(v2)
T.ok(#h1 == 2 and #h2 == 2, "as áreas de toque dos livros continuam")
T.ok(h1[1] == h2[1] and h1[2] == h2[2], "o bloco dos livros é o mesmo (não foi montado de novo)")
local released = 0
for _, e in pairs(cache) do local r = e.release; e.release = function() released = released + 1; r() end end
V.beginCache(cache); local v4 = V.build(ctxm(3, { { file = "/c.epub", title = "C" } })); V.sweepCache(cache)
local h4 = openHits(v4)
T.ok(#h4 == 1 and h4[1] ~= h1[1] and released >= 1, "livros mudaram: monta de novo e solta o antigo")
local freed = false
for _, e in pairs(cache) do local r = e.release; e.release = function() freed = true; r() end end
v4:free() -- liberar a tela não solta o bloco guardado
T.ok(not freed and next(cache) ~= nil, "liberar a tela não solta o bloco guardado")
V.sweepCache(cache, true)
T.ok(freed and next(cache) == nil, "tela fechando: solta tudo")
local v3 = V.build({ mode = "screensaver", now = now, events = {}, books = books, show_covers = false })
T.ok(v3 ~= nil, "sem cache (proteção de tela): monta normalmente")
os.execute("rm -rf '" .. dir .. "'")

T.suite("bloco reaproveitado não deixa área de toque velha")
local cache2 = {}
local ctx2 = { mode = "standby", now = now, events = {}, books = { { file = "/a.epub", title = "A" } },
    show_covers = false, section_cache = cache2 }
V.beginCache(cache2); local va1 = V.build(ctx2); V.sweepCache(cache2)
for _, h in ipairs(va1.repouso_hits) do if h.action.open then h.hit = { x = 0, y = 0, w = 10, h = 10 } end end
V.beginCache(cache2); local va2 = V.build(ctx2); V.sweepCache(cache2)
local stale = false
for _, h in ipairs(va2.repouso_hits) do if h.action.open and h.hit then stale = true end end
T.ok(not stale, "a posição é anotada de novo na pintura")
V.sweepCache(cache2, true)
