-- 7.28: the screen design: no repetition, larger font in the bands, alignments.
local T = require("testlib")
require("stubs")
local V, I18n = require("repouso_view"), require("repouso_i18n")
I18n.setLanguage("pt")
local D0 = os.time{ year = 2026, month = 12, day = 24, hour = 0 }
local now = D0 + 10 * 3600

local function each(w, fn, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    fn(w)
    for _, x in ipairs(w) do each(x, fn, seen) end
end
local function texts(w)
    local t = {}
    each(w, function(x) if type(x.text) == "string" then t[#t + 1] = x.text end end)
    return "|" .. table.concat(t, "|") .. "|"
end
local function has(w, s) return texts(w):find(s, 1, true) ~= nil end
local function merge(c, extra) for k, v in pairs(extra or {}) do c[k] = v end return c end
local function event(title, h) return { summary = title, start = D0 + h * 3600, finish = D0 + (h + 1) * 3600 } end
V.build({ mode = "standby", now = now, events = {}, books = {} }) -- resolves the fonts

T.suite("7.28: Dia com capas, na tela de descanso, sem repetir")
local meet = event("Reunião", 14)
local it = { title = "Devolver os livros", order = 1 }
local function side(n, today, count)
    local l = { it, today = today, count = count }
    for i = 2, n do l[i] = { title = "Tarefa " .. i, order = i } end
    return l
end
local forecast = {}
for i = 0, 6 do forecast[i + 1] = { date = D0 + i * 86400 + 43200, code = 2, tmax = 27, tmin = 18, pop = 20 } end
local function full(extra)
    return V.build(merge({ mode = "screensaver", template = "full", now = now, events = { meet }, books = {}, show_agenda = true,
        show_weather = true, weather = { current = { temp = 24, code = 2, feels = 25, humidity = 68 }, daily = forecast }, forecast_days = 3,
        locked_clock = "lock", lock_hint = "aperte o botão",
        today_line = "1 evento hoje · 14:00 Reunião", today_event = meet, tasks_line = "3 tarefas para hoje · 1 atrasada",
        tasks_late = 1, checklist_task = it, checklist_line = it.title, side_tasks = side(5, 3, 3) }, extra))
end
local w = full()
T.ok(has(w, "Reunião") and not has(w, "1 evento hoje"), "o compromisso só na agenda")
T.ok(has(w, "TAREFAS DE HOJE") and not has(w, "tarefas para hoje"), "a lista dispensa a linha da contagem")
T.ok(has(w, "| · 1 atrasada|"), "o atraso fica no rótulo da lista")
T.ok(not has(w, "|Devolver os livros|") and has(w, "○ Devolver os livros|"), "o nome da tarefa uma vez no alto")
T.ok(not has(w, "Tarefa 4"), "só as de hoje na lista de hoje")
T.ok(not has(w, "›"), "nada de › onde não se toca")
w = full({ side_tasks = side(6, 6, 9) })
T.ok(has(w, "Tarefa 5  +4|"), "mais de seis para hoje: o +N conta todas")
w = full({ checklist_line = it.title .. " 1/3: Levar", checklist_step = it.title .. " 1/3: Levar" })
T.ok(has(w, "1/3: Levar"), "com o próximo passo, a linha da lista fica")
w = full({ side_tasks = false })
T.ok(has(w, "|3 tarefas para hoje · 1 atrasada|"), "sem a lista: a linha, sem o ›")
w = full({ show_agenda = false })
T.ok(has(w, "1 evento hoje"), "sem a agenda na página, a linha dos eventos fica")
w = full({ mode = "standby", pages = V.PAGES, page = "today" })
T.ok(has(w, "3 tarefas para hoje · 1 atrasada ›"), "no painel nada muda")

T.suite("7.28: Dia em faixas, letra maior na tela de descanso")
local function list(n)
    local l = { total = n, group = {} }
    for i = 1, n do l[i] = { title = "Tarefa " .. i, order = i }; l.group[i] = "Para hoje" end
    return l
end
local function sheet(mode, n_ev, n_task, h)
    local evs = {}
    for i = 1, n_ev do evs[i] = event("Compromisso " .. i, 10 + i) end
    return V._buildSheetTemplate({ mode = mode, now = now, events = evs, sheet_tasks = n_task > 0 and list(n_task) or nil,
        locked_clock = "lock" }, 528, h)
end
local function count(g)
    local n, size, bottom = 0, nil, 0
    each(g, function(x)
        if type(x.text) == "string" and (x.text:find("^Compromisso ") or x.text:find("^Tarefa ")) then
            n, size = n + 1, x.face.size
        end
    end)
    each(g, function(x) if bottom == 0 and type(x[1]) == "table" and x[1].align then bottom = V.heightOf(x[1]) end end)
    return n, size, bottom
end
local Style = require("repouso_style")
local usual, larger = Style.fsize(0.030, 10), Style.fsize(0.036, 12)
T.ok(larger > usual, "o corpo do bloqueio é maior")
for _, c in ipairs({ { 2, 3 }, { 1, 0 }, { 0, 2 }, { 3, 12 }, { 6, 12 } }) do
    for h = 300, 700, 50 do
        local g = sheet("screensaver", c[1], c[2], h)
        local n, size, tall = count(g)
        -- the usual one: the same screen without the larger font
        local real = Style.TYPE.body_lock
        Style.TYPE.body_lock = { 2, 10 } -- never fits
        local n0, size0 = count(sheet("screensaver", c[1], c[2], h))
        Style.TYPE.body_lock = real
        local id = c[1] .. " + " .. c[2] .. " em " .. h
        T.eq(n, n0, id .. ": os mesmos itens")
        T.ok(size0 == nil or size0 == usual, id .. ": não cabendo, a letra de sempre")
        T.ok(size == nil or size == usual or size == larger, id .. ": um tamanho só")
        T.ok(tall <= h, id .. ": dentro da tela")
    end
end
T.eq(select(2, count(sheet("screensaver", 2, 3, 700))), larger, "com espaço, a letra maior")
T.eq(select(2, count(sheet("standby", 2, 3, 700))), usual, "no painel nada muda")

T.suite("7.28: painel Hoje, semana sem leitura")
local function week(secs)
    local d = {}
    for i = 1, 7 do d[i] = { day = D0 + (i - 7) * 86400, secs = i == 3 and secs or 0 } end
    return { days = d, total = secs, best = secs }
end
local function stats(secs, compact, goal)
    return V.readingStats({ now = now, mode = "standby", stats = { today_secs = 0, streak = 0 }, reading_week = week(secs),
        daily_goal_min = goal or 30 }, 528, 40, compact)
end
local none, some = stats(0, true), stats(1800, true)
T.ok(has(none, "0 min hoje · meta 30 min"), "a meta continua")
T.ok(not has(none, "|seg|") and none:getSize().h < some:getSize().h / 2, "sem o gráfico vazio")
T.ok(has(some, "|seg|") and has(some, "|30|"), "um dia com leitura: o gráfico volta")
T.ok(has(stats(0, false), "|seg|"), "no modelo Livro nada muda")
T.ok(has(stats(0, true, 0), "0 min hoje"), "sem meta: a linha fica (o toque abre a leitura)")

T.suite("7.28: alinhamentos")
local function rowOf(w, name)
    local r
    each(w, function(x)
        if not r and type(x[1]) == "table" and type(x[2]) == "table" and type(x[2][1]) == "table" and x[2][1].text == name then r = x end
    end)
    return r
end
local fair = { summary = "Feira", start = D0 + 86400, finish = D0 + 2 * 86400, all_day = true }
for _, lang in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(lang)
    for _, g in ipairs({ V._buildAgenda({ mode = "standby", now = now, events = { fair } }, 528, 300),
        V.build({ mode = "standby", now = now, pages = V.PAGES, page = "week", events = { fair }, books = {} }) }) do
        local r = rowOf(g, "Feira")
        T.ok(r and r[1].dimen.w - r[1][1]:getSize().w >= Style.px(16) - 1, lang .. ": 16 px entre \"Dia todo\" e o título")
    end
end
I18n.setLanguage("pt")
local bk = { title = "A casa do rio", author_text = "Marina Teles", percent = 0.42, file = "a" }
local g = V.buildCompactBooks({ now = now, mode = "standby", current_book = bk, books = {}, show_covers = true }, 528, 160)
local bar
each(g, function(x) if x.dimen and type(x[1]) == "table" and type(x[1][2]) == "table" and x[1][2].text == " 42%" then bar = x end end)
T.ok(bar and getmetatable(bar).__index == require("ui/widget/container/leftcontainer"), "a barra começa junto do título")

T.suite("7.28: o grifo do livro que a tela já mostra")
local quote = { text = "Quem guarda o caderno guarda a tarde.", title = "A casa do rio", author = "Marina Teles", file = "a" }
local function times(w, s) return select(2, texts(w):gsub(s, "")) end
local function lock(tpl, extra)
    return V.build(merge({ mode = "screensaver", template = tpl, now = now, events = {}, books = {}, current_book = bk,
        open_book = bk, quote = quote, show_covers = false, locked_clock = "lock", lock_hint = "aperte o botão" }, extra))
end
local other = { text = quote.text, title = "O relojoeiro", author = "Lia Moura", file = "c" }
w = lock("reading")
T.ok(has(w, "Quem guarda") and times(w, "Marina Teles") == 1, "Livro: título e autor uma vez")
T.ok(has(lock("reading", { quote = other }), "Lia Moura"), "Livro: de outro livro, a origem fica")
T.ok(times(lock("reading", { mode = "standby", pages = V.PAGES, page = "today" }), "Marina Teles") == 2, "no painel nada muda")
