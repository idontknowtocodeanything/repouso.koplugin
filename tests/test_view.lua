-- Layout: tudo cabe na tela em todas as combinações; áreas tocáveis; tema.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")

local now = os.time{ year = 2026, month = 12, day = 11, hour = 21, min = 47 }
local function at(d, h) return os.time{ year = 2026, month = 12, day = d, hour = h, min = 0 } end
local function baseCtx()
    local events = {}
    for i = 1, 9 do
        table.insert(events, { summary = "Evento número " .. i .. " com título comprido para cortar",
            location = "Trabalho", calendar = i % 2 == 0 and "Trabalho" or "Pessoal",
            start = at(11 + math.floor(i / 2), 8 + i), finish = at(11 + math.floor(i / 2), 9 + i) })
    end
    return {
        mode = "screensaver", now = now, events = events, days_ahead = 7, max_events = 8, show_location = true,
        books = {
            { file = "/b/1.epub", title = "O Jardim de Inverno", author_text = "Clara Nunes Vale", reason = "Quero ler" },
            { file = "/b/2.epub", title = "Mapas do Silêncio", author_text = "Tomás Ribeiro", reason = "Mesmo autor" },
            { file = "/b/3.epub", title = "O Inventário", author_text = "Ana Lins", reason = "Escolha do dia" },
        },
        current_book = { file = "/b/0.epub", title = "A Estação das Chuvas", author_text = "Helena Prado",
            percent = 0.62, left_text = "faltam ~2 h 10" },
        show_covers = true, getCover = function() return nil end,
        show_battery = true, clock_size = "medium", clock_bold = true,
        show_weather = true, weather_city = "São Paulo", forecast_days = 3,
        weather = { fetched_at = at(11, 21), current = { temp = 24, feels = 26, humidity = 78, code = 2 },
            daily = { { date = at(11, 12), code = 2, tmax = 27, tmin = 19, pop = 40 },
                      { date = at(12, 12), code = 80, tmax = 28, tmin = 20, pop = 65 } } },
        stats = { today_secs = 2520, streak = 6 }, calendar_tags = true,
        quote = { text = "A cidade só se revela a quem aceita cair nela, de novo e de novo.", title = "Ruas" },
    }
end

local function contentHeight(view)
    local content = view[1][1][1]
    return content:getSize().h
end

T.suite("cabe na tela")
local H = 800 - 36 - (36 + math.floor(36 * 0.11))
local count = 0
for _, tasks in ipairs{ false, true } do
for _, size in ipairs{ "small", "medium", "large" } do
    for _, covers in ipairs{ true, false } do
        for _, weather in ipairs{ true, false } do
            for _, order in ipairs{ "agenda", "books" } do
                for _, sections in ipairs{ { true, true }, { true, false }, { false, true } } do
                    local ctx = baseCtx()
                    ctx.clock_size, ctx.show_covers, ctx.show_weather, ctx.section_order = size, covers, weather, order
                    ctx.show_agenda, ctx.show_books = sections[1], sections[2]
                    if tasks then
                        ctx.today_line = "3 eventos hoje · próximo 14:00 Reunião de equipe com um nome bem comprido"
                        ctx.tasks_line = "3 tarefas para hoje"
                    end
                    local view = V.build(ctx)
                    local h = contentHeight(view)
                    count = count + 1
                    if h > H then
                        T.eq(h, H, string.format("altura (tarefas=%s, %s, capas=%s, clima=%s, %s, agenda=%s, livros=%s)",
                            tostring(tasks), size, tostring(covers), tostring(weather), order, tostring(sections[1]), tostring(sections[2])))
                    else
                        T.ok(true)
                    end
                end
            end
        end
    end
end
end
T.eq(count, 144, "144 combinações (com e sem o botão das tarefas)")

T.suite("áreas tocáveis")
local view = V.build(baseCtx())
local opens, week = {}, false
for _, h in ipairs(view.repouso_hits) do
    if h.action.open then table.insert(opens, h.action.open) end
    if h.action.week then week = true end
end
table.sort(opens)
T.eq(opens[1], "/b/0.epub", "livro atual tocável")
T.ok(#opens >= 2, "sugestões tocáveis")
T.ok(week, "agenda tocável")
local weather = false
for _, h in ipairs(view.repouso_hits) do
    if h.action.weather then weather = true end
end
T.ok(weather, "clima tocável")

T.suite("sem dados")
local ctx = baseCtx()
ctx.events, ctx.books, ctx.current_book, ctx.weather, ctx.stats, ctx.quote = {}, {}, nil, nil, nil, nil
T.ok(contentHeight(V.build(ctx)) <= H, "tela vazia cabe")
ctx.dark = true
T.ok(V.build(ctx), "tema escuro monta")

T.suite("ícones no tema escuro")
local c2 = baseCtx(); c2.dark = true
V.build(c2)
T.ok(S.last_icon and S.last_icon.invert == true, "ícone invertido no tema escuro")
c2.dark = false
V.build(c2)
T.ok(S.last_icon and not S.last_icon.invert, "ícone normal no tema claro")
local c3 = baseCtx(); c3.weather.current.code = 2 -- "Parcialmente nublado"
T.ok(contentHeight(V.build(c3)) <= H, "condição longa cabe")
S.screen_w, S.screen_h = 800, 600
T.ok(contentHeight(V.build(baseCtx())) <= 600 - 36 - 39, "paisagem cabe")
S.screen_w, S.screen_h = nil, nil

T.suite("cartões dos livros alinhados")
local function titleBoxes(ctx, titles)
    S.textboxes = {}
    V.build(ctx)
    local found = {}
    for _, tb in ipairs(S.textboxes) do
        for _, t in ipairs(titles) do if tb.text == t then found[t] = tb end end
    end
    return found
end
local short = baseCtx()
short.show_covers = true
short.current_book = { file = "/b/0.epub", title = "Neuromancer", author_text = "William Gibson", percent = 0.05, left_text = "~19 h" }
short.books = { { file = "/b/9.epub", title = "Seremos dados", author_text = "Marcus Bruzzo", reason = "Quero ler" } }
local fb = titleBoxes(short, { "Neuromancer", "Seremos dados" })
T.ok(fb["Neuromancer"] and fb["Seremos dados"], "títulos desenhados")
T.eq(fb["Neuromancer"].height, fb["Seremos dados"].height, "mesma altura de título nas duas colunas")
local one_line = fb["Neuromancer"].height
local mixed = baseCtx()
mixed.show_covers = true
mixed.current_book = short.current_book
mixed.books = { { file = "/b/8.epub", title = "O Inventário das Pequenas Coisas que Ficaram", author_text = "Ana Lins", reason = "Quero ler" } }
local fm = titleBoxes(mixed, { "Neuromancer", "O Inventário das Pequenas Coisas que Ficaram" })
T.ok(one_line < fm["Neuromancer"].height, "títulos de uma linha não reservam duas (sem buraco antes do autor)")
T.eq(fm["Neuromancer"].height, fm["O Inventário das Pequenas Coisas que Ficaram"].height, "título longo ao lado: todos com duas linhas, alinhados")

T.suite("clima e resumo com dados incompletos não quebram a tela")
local weird = {
    { current = {}, daily = {} },
    { current = { temp = 24.6, code = 999 }, daily = { { date = now, tmax = 30 } } },
    { current = { temp = -3, feels = -9, humidity = 101.6, wind = 80.4, code = 95 },
      daily = { { date = now, tmax = 2, tmin = -5, pop = 100 }, { date = now + 86400, code = 71, tmax = 1, tmin = -8, pop = 90 },
                { date = now + 2 * 86400 }, { date = now + 3 * 86400, code = 0, tmax = 10, tmin = 0 } } },
}
for i, wdata in ipairs(weird) do
    local ctx = baseCtx()
    ctx.show_weather, ctx.weather, ctx.weather_city = true, wdata, "Uma cidade com nome bem comprido mesmo"
    ctx.today_line = string.rep("evento ", 40)
    ctx.tasks_line = string.rep("tarefa ", 30)
    local ok, view = pcall(V.build, ctx)
    T.ok(ok, "clima estranho " .. i .. (ok and "" or (": " .. tostring(view))))
    if ok then T.ok(contentHeight(view) <= H, "clima estranho " .. i .. " cabe") end
end
