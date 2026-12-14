-- 4.0: limpeza, calendários difíceis, desempenho e as novidades da versão 4.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local Ics = require("repouso_icsparser")
local dir = S.dir .. "/v40"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
local function at(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0 } end

T.suite("limpeza da 4.0")
local src = io.open("main.lua"):read("*a")
T.ok(not src:find("migrateFromDashboard", 1, true), "sem a migração do dashboard.koplugin")
T.ok(src:find('require("repouso_lock")', 1, true), "tela de descanso em repouso_lock.lua")
T.eq(Main.memoryLimitMB("MemTotal: 524288 kB\n"), 15, "512 MB de RAM: 15 MB")
T.eq(Main.memoryLimitMB("MemTotal: 131072 kB\n"), 12, "pouca RAM: no mínimo 12 MB")
T.eq(Main.memoryLimitMB("MemTotal: 4194304 kB\n"), 40, "muita RAM: no máximo 40 MB")
T.eq(Main.memoryLimitMB(nil), 25, "sem saber: 25 MB")
Main._relieved_at, Main.low_memory = nil, nil
T.ok(Main.relieveMemory("MemTotal: 524288 kB\nMemAvailable: 14000 kB\n", nil, 1), "abaixo de 3%: libera")
T.ok(not Main.relieveMemory("MemTotal: 524288 kB\nMemAvailable: 20000 kB\n", nil, 2), "acima: nada")
Main._relieved_at, Main.low_memory = nil, nil

T.suite("calendários difíceis")
local function dates(rule, dtstart, tz)
    local ics = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:1\nSUMMARY:X\nDTSTART" .. (tz and (";TZID=" .. tz) or "") .. ":" .. dtstart
        .. "\nDURATION:PT1H\nRRULE:" .. rule .. "\nEND:VEVENT\nEND:VCALENDAR\n"
    local evs, meta = Ics.parse(ics, "c")
    local occ = Ics.occurrences(evs, at(2027, 1, 2), at(2027, 6, 30))
    local t = {}
    for _, o in ipairs(occ) do t[#t + 1] = tz and os.date("!%m-%d %H", o.start) or os.date("%m-%d", o.start) end
    return table.concat(t, " "), meta
end
T.eq(dates("FREQ=MONTHLY;BYDAY=-1FR;COUNT=4", "20270129T100000"), "01-29 02-26 03-26 04-30", "última sexta do mês")
T.eq(dates("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=4", "20270129T100000"), "01-29 02-26 03-31 04-30", "último dia útil")
T.eq(dates("FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3", "20270131T100000"), "01-31 02-28 03-31", "último dia do mês")
T.eq(dates("FREQ=MONTHLY;BYMONTHDAY=31;COUNT=3", "20270131T100000"), "01-31 03-31 05-31", "dia 31 pula meses curtos")
T.eq(dates("FREQ=WEEKLY;COUNT=4", "20270301T090000", "America/New_York"), "03-01 14 03-08 14 03-15 13 03-22 13",
    "horário de verão de outro país (sem VTIMEZONE no arquivo)")
local _, meta = dates("FREQ=WEEKLY;BYWEEKNO=10", "20270104T100000")
T.eq(meta.unsupported, 1, "repetição não suportada é contada")
local f = io.open(dir .. "/dificil.ics", "w")
f:write("BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:h\nSUMMARY:Por hora\nDTSTART:20300101T100000\nDURATION:PT1H\nRRULE:FREQ=HOURLY\nEND:VEVENT\nEND:VCALENDAR\n")
f:close()
local CS = require("repouso_calendarstore")
CS.invalidate()
CS.upcoming(dir, {}, 7, at(2029, 12, 31))
T.eq(CS.unsupported_count, 1, "o cache soma os não suportados")
T.ok(plug:diagnosticText():find("não expande", 1, true), "o diagnóstico mostra")
os.remove(dir .. "/dificil.ics"); CS.invalidate()
local strip = V.weekStrip({ { summary = "Festa", start = at(2027, 3, 10, 23), finish = at(2027, 3, 11, 1) } }, at(2027, 3, 10, 9))
T.ok(strip[1].has and strip[2].has, "evento que passa da meia-noite marca os dois dias")

T.suite("medir o desempenho")
local r = plug:lockBenchmark(3)
T.ok(r.n == 3 and r.avg >= 0 and r.worst >= r.best, "três montagens medidas")
local txt = Main.benchmarkText({ n = 10, avg = 412, best = 380, worst = 2600, first = 900, mem_before = 40960, mem_after = 39936 })
T.ok(txt:find("média 412 ms", 1, true) and txt:find("pior 2600 ms", 1, true), "texto com média e pior")
T.ok(txt:find("Lento", 1, true), "acima de 2 s: sugere o que desligar")
T.ok(txt:find("40 MB antes, 39 MB depois", 1, true), "memória antes e depois")

-- utilitários para as telas
local function textsOf(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, c in ipairs(x) do walk(c, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local now = at(2027, 3, 10, 21, 47)
local function ctx(extra)
    local c = { mode = "screensaver", now = now, events = {
            { summary = "Reunião", start = at(2027, 3, 10, 22, 30), finish = at(2027, 3, 10, 23) },
            { summary = "Dentista", start = at(2027, 3, 12, 9), finish = at(2027, 3, 12, 10) } },
        books = { { file = "/b/1.epub", title = "O Jardim", author_text = "Clara" } },
        current_book = { file = "/b/0.epub", title = "A Estação das Chuvas", author_text = "Helena Prado", percent = 0.62, left_text = "faltam ~2 h" },
        show_covers = true, getCover = function() return nil end, show_battery = true, days_ahead = 7 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
local function fits(view) return view:getSize().h <= 800 and view:getSize().w <= 600 end

T.suite("modelos da tela de descanso")
local full = V.build(ctx())
T.ok(textsOf(full):find("PRÓXIMAS LEITURAS", 1, true), "completa: como antes")
local cover = V.build(ctx({ template = "cover" }))
local ct = textsOf(cover)
T.ok(ct:find("A Estação das Chuvas", 1, true) and ct:find("bloqueado às 21:47", 1, true), "capa: livro e hora do bloqueio")
T.ok(not ct:find("PRÓXIMAS LEITURAS", 1, true), "capa: sem a lista de livros")
T.ok(fits(cover), "capa cabe na tela")
local hits = 0
for _, h in ipairs(cover.repouso_hits or {}) do if h.action and h.action.open == "/b/0.epub" then hits = hits + 1 end end
T.ok(hits >= 1, "capa: o toque abre o livro")
local mini = V.build(ctx({ template = "minimal" }))
local mt = textsOf(mini)
T.ok(mt:find("quarta-feira", 1, true) and mt:find("22:30 Reunião", 1, true), "mínima: data e próximo compromisso")
T.ok(mt:find("Bateria", 1, true), "mínima: bateria")
T.ok(fits(mini), "mínima cabe na tela")
local nob = V.build(ctx({ template = "cover", current_book = false, books = {} }))
T.ok(textsOf(nob):find("bloqueado às", 1, true), "capa sem livro: cai na mínima")
T.ok(textsOf(V.build(ctx({ template = "minimal", mode = "standby" }))):find("PRÓXIMAS LEITURAS", 1, true), "modelo só vale na tela de descanso")

T.suite("tamanho da letra")
local function clockSize(scale)
    local v = V.build(ctx({ mode = "standby", font_scale = scale }))
    return v.repouso_marks.clock and v.repouso_marks.clock.mark_extra or textsOf(v)
end
local small, big = V.build(ctx({ mode = "standby", font_scale = 0.9 })), V.build(ctx({ mode = "standby", font_scale = 1.12 }))
T.ok(V.font_scale == 1.12, "escala aplicada")
local function maxFace(w)
    local m = 0
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.face) == "table" and tonumber(x.face.size) then m = math.max(m, x.face.size) end
        for _, c in ipairs(x) do walk(c, d + 1) end
    end
    walk(w, 0)
    return m
end
T.ok(maxFace(big) > maxFace(small), "letra grande é maior que a pequena")
T.ok(fits(big) and fits(small), "as duas cabem na tela")
V.build(ctx({ font_scale = 5 }))
T.eq(V.font_scale, 1, "valor estranho: tamanho normal")
local _ = clockSize

T.suite("meta do ano")
plug:setSetting("year_goal", 0)
T.eq(plug:yearGoal(now, true), nil, "desligada: nada")
T.ok(not plug:sectionEnabled("year_goal"), "seção desligada sem meta")
plug:setSetting("year_goal", 20)
Main._year_cache = nil
local BA = require("repouso_bookadvisor")
local orig = BA.finishedThisYear
BA.finishedThisYear = function() return 7 end
local yg = plug:yearGoal(now, true)
T.ok(yg and yg.done == 7 and yg.goal == 20 and yg.year == 2027, "7 de 20 em 2027")
BA.finishedThisYear = function() error("não deveria contar") end
T.ok(plug:yearGoal(now + 60, false).done == 7, "na tela de descanso só lê o que já foi contado")
T.ok(plug:yearGoal(now + 60, true).done == 7, "menos de 1 hora: não conta de novo")
BA.finishedThisYear = orig
T.ok(plug:sectionEnabled("year_goal"), "com meta: seção ligada")
T.ok(textsOf(V.build(ctx({ year_goal = { year = 2027, done = 7, goal = 20 } }))):find("2027: 7 de 20 livros", 1, true), "texto na tela")
T.eq(plug:yearGoal(at(2028, 1, 2), false), nil, "ano novo sem contar: nada (não mostra o ano velho)")
plug:setSetting("year_goal", 0)

T.suite("gráfico do clima (24 h)")
local W = require("repouso_weather")
local base = at(2027, 3, 10, 21)
local hourly = {}
for i = 0, 30 do hourly[#hourly + 1] = { time = base + i * 3600, temp = 20 + (i % 12), pop = (i * 7) % 100 } end
local pts, lo, hi = W.graphPoints({ hourly = hourly }, now, 24)
T.eq(#pts, 24, "24 pontos")
T.ok(pts[1].time == base + 3600, "começa na próxima hora")
T.ok(lo == 20 and hi == 31, "mínima e máxima")
local okr = true
for _, p in ipairs(pts) do if p.t < 0 or p.t > 1 then okr = false end end
T.ok(okr, "escala entre 0 e 1")
local P = require("repouso_panels")
local c = { text = 0, muted = 0, line = 0, bg = 0xff }
local gr = P.hourGraph({ hourly = hourly }, now, 500, c)
T.ok(gr and textsOf(gr):find("PRÓXIMAS 24 HORAS", 1, true), "gráfico montado")
T.eq(P.hourGraph({ hourly = {} }, now, 500, c), nil, "sem previsão por hora: sem gráfico")
local flat = {}
for i = 1, 24 do flat[i] = { time = base + i * 3600, temp = 22 } end
local fp = W.graphPoints({ hourly = flat }, now, 24)
T.eq(fp[1].t, 0.5, "temperatura constante: no meio")

T.suite("painel com páginas")
local function navOn(v) local m = v.repouso_marks and v.repouso_marks.pages; return m and m.mark_text end
T.ok(not table.concat(V.PAGES, ","):find("reading", 1, true), "4.5.0: página Leitura saiu")
T.eq(V.ALL_PAGES, nil, "sem lista de páginas escondidas")
for _, page in ipairs({ "week", "tasks" }) do
    local v = V.build(ctx({ mode = "standby", page = page, pages = V.PAGES,
        task_list = { focus = { { title = "Revisar texto", due_text = "hoje" } }, today = {}, next = { { title = "Ler artigo" } } },
        reading_week = { total = 3600, best = 1800, days = (function()
            local d = {}
            for i = 1, 7 do d[i] = { day = now - (7 - i) * 86400, secs = i * 200 } end
            return d end)() } }))
    local tx = textsOf(v)
    T.ok(fits(v), page .. ": cabe na tela")
    T.ok(navOn(v) == page and tx:find(V.PAGE_TITLES[page], 1, true), page .. ": aba da página atual")
    if page == "week" then T.ok(tx:find("Dentista", 1, true), "semana: evento de sexta") end
    if page == "tasks" then T.ok(tx:find("Revisar texto", 1, true) and tx:find("PRÓXIMAS AÇÕES", 1, true), "tarefas: foco e próximas") end
    local page_hits = 0
    for _, h in ipairs(v.repouso_hits or {}) do if h.action and h.action.page then page_hits = page_hits + 1 end end
    T.eq(page_hits, #V.PAGES, page .. ": todas as abas tocáveis")
end
local today = V.build(ctx({ mode = "standby", pages = V.PAGES }))
T.ok(navOn(today) == "today" and textsOf(today):find("Hoje", 1, true) and fits(today), "hoje: com as abas embaixo e cabe")
T.ok(navOn(V.build(ctx({ mode = "standby" }))) == nil, "páginas desligadas: sem abas")
local notasks = V.build(ctx({ mode = "standby", page = "tasks", pages = V.PAGES }))
T.ok(textsOf(notasks):find("Configure o Mindwtr", 1, true), "tarefas sem Mindwtr: explica")
-- a tela: deslizar troca de página
local Screen = require("repouso_screen")
local built = {}
local fake = setmetatable({ getSetting = function(_, k) if k == "panel_pages" then return true end return plug:getSetting(k) end,
    buildView = function(_, mode, opts) built[#built + 1] = opts.page; return V.build(ctx({ mode = mode, page = opts.page, pages = V.PAGES })) end,
    diag = {} }, { __index = plug })
local scr = Screen:new{ plugin = fake, mode = "standby" }
scr:onSwipePage(nil, { direction = "west" })
T.eq(scr.page, "week", "deslizar para a esquerda: próxima página")
scr:onSwipePage(nil, { direction = "east" }); scr:onSwipePage(nil, { direction = "east" })
T.eq(scr.page, V.PAGES[#V.PAGES], "para a direita a partir de Hoje: dá a volta")
T.eq(scr:onSwipePage(nil, { direction = "north" }), false, "para cima: não é nosso")
scr:goPage("tasks")
T.eq(built[#built], "tasks", "a montagem recebe a página")

T.suite("modelo e letra também no bloqueio")
plug:setSetting("lock_template", "minimal"); plug:setSetting("font_size", "large")
local lctx = plug:buildContext("screensaver")
T.ok(lctx.template == "minimal" and lctx.font_scale == 1.12, "o contexto do bloqueio já traz modelo e letra")
T.eq(plug:buildContext("standby").template, nil, "no painel, sem modelo")
plug:setSetting("lock_template", "full"); plug:setSetting("font_size", "medium")

T.suite("inglês e espanhol")
local I18n = require("repouso_i18n")
T.eq(I18n.fromCode("pt_BR"), "pt", "pt_BR → português")
T.eq(I18n.fromCode("es_AR"), "es", "es_AR → espanhol")
T.eq(I18n.fromCode("de"), "en", "outros → inglês")
-- todo texto marcado com T("…") tem tradução nos dois idiomas
local missing = {}
for _, file in ipairs({ "main.lua", "repouso_view.lua", "repouso_panels.lua", "repouso_weather.lua", "repouso_extras.lua", "repouso_mindwtr.lua" }) do
    local srcf = io.open(file):read("*a")
    for s in srcf:gmatch('T%("(.-)"%)') do
        if s ~= "texto em português" and not (I18n.DICT.en[s] and I18n.DICT.es[s]) then missing[#missing + 1] = file .. ": " .. s end
    end
end
T.eq(table.concat(missing, " | "), "", "nenhum texto sem tradução")
for _, p in ipairs(V.PAGES) do T.ok(I18n.DICT.en[V.PAGE_TITLES[p]], "página " .. p .. " traduzida") end
I18n.setLanguage("en")
local en = textsOf(V.build(ctx({ mode = "standby", pages = V.PAGES })))
T.ok(en:find("UP NEXT", 1, true) and en:find("Today", 1, true) and en:find("Wednesday, March 10", 1, true), "painel em inglês")
T.ok(textsOf(V.build(ctx({ template = "minimal" }))):find("locked at 21:47", 1, true), "tela de descanso em inglês")
I18n.setLanguage("es")
local es = textsOf(V.build(ctx({ mode = "standby", pages = V.PAGES })))
T.ok(es:find("PRÓXIMAS LECTURAS", 1, true) and es:find("miércoles, 10 de marzo", 1, true), "painel em espanhol")
T.eq(require("repouso_weather").describe(3), "Nublado", "condição do tempo")
I18n.setLanguage("en")
T.eq(require("repouso_weather").describe(61), "Light rain", "condição em inglês")
I18n.setLanguage("pt")
T.ok(textsOf(V.build(ctx({ mode = "standby" }))):find("PRÓXIMAS LEITURAS", 1, true), "de volta ao português")
-- quem já usava continua em português; instalação nova segue o KOReader
plug:setSetting("language", nil)
plug:setSetting("settings_version", nil)
Main.migrateSettings()
T.eq(plug:getSetting("language"), "pt", "configuração antiga sem idioma: português")
I18n.setLanguage("pt")
local mi = {}
I18n.setLanguage("en")
plug:addToMainMenu(mi)
local top = {}
for _, it in ipairs(mi.repouso.sub_item_table) do if type(it.text) == "string" then top[#top + 1] = it.text end end
T.ok(table.concat(top, "|"):find("Advanced", 1, true), "menu em inglês: " .. table.concat(top, "|"))
local adv_names = {}
for _, it in ipairs(mi.repouso.sub_item_table) do
    if it.text == "Advanced" then for _, x in ipairs(it.sub_item_table) do adv_names[#adv_names + 1] = tostring(x.text) end end
end
T.ok(table.concat(adv_names, "|"):find("Screen and appearance", 1, true), "Avançado em inglês: " .. table.concat(adv_names, "|"))
I18n.setLanguage("pt")
T.eq(V.upper("Amanhã, sáb"), "AMANHÃ, SÁB", "maiúsculas com acento")
T.eq(V.upper("miércoles"), "MIÉRCOLES", "espanhol")

T.suite("4.0.2: sem espaço vazio no painel")
local M = require("repouso_mindwtr")
local base402 = os.time{ year = 2027, month = 3, day = 10, hour = 12 }
local list = {
    { title = "Foco", status = "next", focused = true, due = "", start = "" },
    { title = "Prazo depois", status = "inbox", due = "2027-03-14", start = "" },
    { title = "Prazo antes", status = "someday", due = "2027-03-12", start = "" },
    { title = "Esperando", status = "waiting", due = "", start = "" },
    { title = "Próxima", status = "next", due = "", start = "" },
}
local sel = M.select(list, base402)
M.selectMore(list, sel, base402)
T.eq(#sel.later, 2, "prazos depois de hoje")
T.eq(sel.later[1].title, "Prazo antes", "por data")
T.eq(#sel.waiting, 1, "aguardando")
local wk = V.build(ctx({ mode = "standby", page = "week", pages = V.PAGES }))
local wt = textsOf(wk)
T.ok(wt:find("livre", 1, true), "semana: dias livres numa linha")
T.ok(fits(wk), "semana cabe")
local fill = V.build(ctx({ mode = "standby", show_agenda = false, pages = V.PAGES,
    fill_tasks = { focus = { { title = "Revisar texto", due_text = "hoje" } }, today = {}, next = {} } }))
T.ok(textsOf(fill):find("Revisar texto", 1, true) and fits(fill), "sem agenda: tarefas no meio")
local tp = V.build(ctx({ mode = "standby", page = "tasks", pages = V.PAGES, task_list = { focus = {}, today = {}, next = {},
    later = { { title = "Enviar parecer", due_text = "19-03" } }, waiting = {}, projects = { { title = "Tese", done = 7, total = 9 } } } }))
T.ok(textsOf(tp):find("PRÓXIMOS PRAZOS", 1, true) and textsOf(tp):find("Tese", 1, true) and textsOf(tp):find("7 de 9", 1, true), "tarefas: prazos e projetos")

T.suite("4.2: cartões de leitura e gráfico do clima no painel")
local function contentH(v) return v[1][1][1]:getSize().h end
local function hourlyPts(n)
    local hs, hb = {}, math.floor(now / 3600) * 3600
    for i = 1, n do hs[i] = { time = hb + (i - 1) * 3600, temp = 18 + (i % 6), pop = (i * 13) % 90, code = 2 } end
    return hs
end
local cstats = { today_secs = 1080, streak = 6, today_pages = 17, avg7_secs = 780,
    week_days = { false, true, true, true, false, true, true } }
local function cardsCtx(extra)
    local cc = ctx({ mode = "standby", pages = V.PAGES, reading_cards = true, weather_graph = true, stats = cstats,
        show_weather = true, weather_city = "Cidade",
        weather = { fetched_at = now, current = { temp = 24, code = 2 }, daily = {}, hourly = hourlyPts(14) } })
    for k, v in pairs(extra or {}) do cc[k] = v end
    return cc
end
local cv = V.build(cardsCtx())
local ctx_t = textsOf(cv)
T.ok(ctx_t:find("Média diária", 1, true) and ctx_t:find("13 min", 1, true) and ctx_t:find("17 páginas", 1, true), "cartões: hoje e média")
T.ok(ctx_t:find("Sequência", 1, true) and ctx_t:find("dias", 1, true), "cartão da sequência")
T.ok(not ctx_t:find("dias seguidos", 1, true), "sem repetir a sequência na barra de cima")
T.ok(ctx_t:find("próximas 12 h", 1, true) and ctx_t:find("chuva", 1, true), "gráfico das próximas 12 horas (com a chuva, na forma que couber)")
T.ok(contentH(cv) <= 725, "cartões e gráfico cabem")
local reading_hits = 0
for _, h in ipairs(cv.repouso_hits or {}) do if h.action and h.action.reading then reading_hits = reading_hits + 1 end end
T.ok(reading_hits >= 3, "cartões tocáveis abrem a leitura da semana")
for _, fs in ipairs({ "small", "medium", "large" }) do
    local scale = ({ small = 0.9, medium = 1, large = 1.15 })[fs]
    T.ok(contentH(V.build(cardsCtx({ font_scale = scale }))) <= 725, "cabe com letra " .. fs)
end
local noh = textsOf(V.build(cardsCtx({ weather = { fetched_at = now, current = { temp = 24, code = 2 }, daily = {}, hourly = hourlyPts(3) } })))
T.ok(not noh:find("próximas 12 h", 1, true), "sem previsão por hora: sem gráfico")
local ss = textsOf(V.build(cardsCtx({ mode = "screensaver", pages = nil })))
T.ok(not ss:find("Média diária", 1, true), "cartões só no painel")
T.ok(textsOf(V.build(cardsCtx({ stats = { today_secs = 0, streak = 0 } }))):find("0 min", 1, true), "sem leitura: zero, sem erro")
S.screen_w, S.screen_h = 800, 600
T.ok(pcall(V.build, cardsCtx()), "paisagem monta")
S.screen_w, S.screen_h = nil, nil

T.suite("4.3: semana em barras e progresso dos projetos")
local wdays = {}
local wsecs = { 1500, 2400, 0, 1920, 3300, 30, 1860 }
for i = 1, 7 do wdays[i] = { day = now - (7 - i) * 86400, secs = wsecs[i] } end
local wkv = V.build(ctx({ mode = "standby", page = "week", pages = V.PAGES,
    reading_week = { days = wdays, total = 11010, best = 3300 } }))
local wkt = textsOf(wkv)
T.ok(wkt:find("LEITURA DA SEMANA", 1, true) and wkt:find("3 h 03", 1, true), "semana em barras com o total")
T.ok(wkt:find("55", 1, true) and wkt:find("hoje", 1, true) and wkt:find("Dentista", 1, true), "minutos, hoje e os eventos")
T.ok(contentH(wkv) <= 725, "semana com barras cabe")
local rh = 0
for _, h in ipairs(wkv.repouso_hits or {}) do if h.action and h.action.reading then rh = rh + 1 end end
T.eq(rh, 1, "barras tocáveis abrem a leitura da semana")
T.ok(not textsOf(V.build(ctx({ mode = "standby", page = "week", pages = V.PAGES }))):find("LEITURA DA SEMANA", 1, true), "sem estatísticas: sem barras")
local zero = {}
for i = 1, 7 do zero[i] = { day = now - (7 - i) * 86400, secs = 0 } end
T.ok(textsOf(V.build(ctx({ mode = "standby", page = "week", pages = V.PAGES,
    reading_week = { days = zero, total = 0, best = 0 } }))):find("nada lido ainda", 1, true), "semana sem leitura: sem erro")
local pv = V.build(ctx({ mode = "standby", page = "tasks", pages = V.PAGES, task_list = { focus = {}, today = {}, next = {},
    projects = { { title = "Tese", done = 7, total = 9 }, { title = "Casa", done = 0, total = 5 }, { title = "Feito", done = 3, total = 3 } } } }))
local pt = textsOf(pv)
T.ok(pt:find("PROJETOS", 1, true) and pt:find("7 de 9", 1, true) and pt:find("0 de 5", 1, true) and pt:find("3 de 3", 1, true), "projetos com o andamento")
T.ok(contentH(pv) <= 725, "projetos cabem")

T.suite("4.4: faltam X min para a meta")
local gv = textsOf(V.build(cardsCtx({ daily_goal_min = 30, stats = { today_secs = 18 * 60, streak = 2, today_pages = 9,
    avg7_secs = 600, week_days = { true, true, true, true, true, true, true } } })))
T.ok(gv:find("faltam 12 min", 1, true), "cartão Hoje: quanto falta")
local met = textsOf(V.build(cardsCtx({ daily_goal_min = 30, stats = { today_secs = 40 * 60, streak = 2, today_pages = 9,
    avg7_secs = 600, week_days = { true, true, true, true, true, true, true } } })))
T.ok(met:find("meta cumprida · 9 páginas", 1, true), "meta cumprida: e as páginas")
local fv = textsOf(V.build(ctx({ mode = "standby", focus_mode = true, daily_goal_min = 30, stats = { today_secs = 600, streak = 1 } })))
T.ok(fv:find("Hora de ler", 1, true) and fv:find("faltam 20 min para a meta", 1, true), "modo foco: hora de ler e quanto falta")
T.ok(textsOf(V.build(ctx({ mode = "standby", focus_mode = true, daily_goal_min = 30, stats = { today_secs = 3600, streak = 1 } }))):find("Hora de ler", 1, true), "modo foco com a meta cumprida")
