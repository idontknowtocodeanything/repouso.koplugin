-- 7.28: a agenda no painel Hoje e no Dia com capas, e o que é feito menos vezes: montagens da
-- página, perguntas sobre as tarefas, gravações do registro e leituras da versão.
local T = require("testlib")
local S = require("stubs")
local V, I18n = require("repouso_view"), require("repouso_i18n")
local Dashboard = require("main")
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
local function allday(title, d) return { summary = title, start = D0 + (d or 0) * 86400, finish = D0 + ((d or 0) + 1) * 86400,
    all_day = true, is_holiday = true } end
local function due(n, title) return { summary = title, is_task = true, all_day = true, task = { order = n, title = title },
    start = D0, finish = D0 + 86400 } end
local function rows(w)
    local n, low = 0, 999
    each(w, function(x)
        if type(x.action) == "table" and x.action.event then n, low = n + 1, math.min(low, x:getSize().h) end
    end)
    return n, low
end
local forecast = {}
for i = 0, 6 do forecast[i + 1] = { date = D0 + i * 86400 + 43200, code = 2, tmax = 27, tmin = 18, pop = 20 } end
local days = {}
for i = 1, 7 do days[i] = { day = D0 + (i - 7) * 86400, secs = i * 300 } end
local bk = { title = "A casa do rio", author_text = "Marina Teles", percent = 0.42, file = "a" }
local function base(extra)
    return merge({ now = now, show_agenda = true, show_books = true, show_covers = true, show_weather = true,
        weather = { current = { temp = 24, code = 2, feels = 25, humidity = 68 }, daily = forecast }, forecast_days = 3,
        current_book = bk, books = { { title = "Cartas do inverno", author_text = "José Pardo", file = "b" } } }, extra)
end

T.suite("7.28: Dia com capas: a tarefa da lista não se repete na agenda")
local meet, dentist = event("Reunião", 14), event("Dentista", 17)
local function lock(events, side)
    return V.build(base({ mode = "screensaver", template = "full", events = events, locked_clock = "lock", lock_hint = "aperte",
        tasks_line = "3 tarefas para hoje", side_tasks = side }))
end
local A, B, D = { title = "Devolver", order = 1 }, { title = "Regar", order = 2 }, { title = "Pintar", order = 3 }
local w = lock({ meet, due(1, "Devolver"), due(3, "Pintar") }, { A, B, today = 2, count = 2 })
T.ok(has(w, "○ Devolver|") and not has(w, "|Devolver|"), "a que está na lista sai da agenda")
T.ok(has(w, "|Pintar|") and has(w, "|Reunião|"), "o prazo que a lista não mostra fica, e a reunião também")
w = lock({ due(1, "Devolver"), due(2, "Regar") }, { A, B, today = 2, count = 2 })
T.ok(has(w, "|Devolver|") and not has(w, "Nenhum evento"), "só havia tarefas: a agenda não fica vazia")
w = lock({ meet, due(3, "Pintar") }, { A, B, D, today = 2, count = 3 })
T.ok(has(w, "|Pintar|") and not has(w, "○ Pintar"), "a que a lista cortou continua na agenda")
T.ok(has(lock({ meet, due(1, "Devolver") }), "|Devolver|"), "sem a lista, tudo na agenda")

T.suite("7.28: Hoje: o compromisso de hoje sempre na agenda, linhas mais altas")
local Agenda = require("repouso_extras").Agenda
local function hoje(events, extra)
    local line, ev = Agenda.todayLine(events, now)
    return base(merge({ mode = "standby", pages = V.PAGES, page = "today", events = events, today_line = line, today_event = ev,
        tasks_line = "4 tarefas para hoje", plugins_line = "Nota do dia: 1 tarefa", week_strip = V.weekStrip(events, now),
        reading_cards = true, reading_week = { days = days, total = 8400, best = 2100 }, daily_goal_min = 30,
        stats = { today_secs = 2100, streak = 7, avg7_secs = 1200 } }, extra))
end
local far = { event("Aula", 34), event("Consulta", 58), event("Ensaio", 82) }
local function with(...)
    local l = { ... }
    for _, e in ipairs(far) do l[#l + 1] = e end
    return l
end
for n = 0, 5 do
    local l = {}
    for i = 1, n do l[i] = allday("Feriado " .. i) end
    l[#l + 1] = meet
    w = V.build(hoje(with(unpack(l))))
    T.ok(has(w, "|Reunião|"), n .. " de dia todo antes: a reunião aparece")
    T.ok(has(w, "meta 30 min"), n .. ": a linha da meta fica")
    T.ok(not has(w, "hoje · 14:00") and not has(w, "próximo 14:00"), n .. ": e não se repete sob a data")
end
w = V.build(hoje(with(allday("F1"), allday("F2"), allday("F3"), meet), { cards_style = "cards", reading_week = false }))
T.ok(has(w, "|Reunião|") and has(w, "meta 30 min"), "com os cartões de leitura também")
w = V.build(hoje(with(allday("Feriado"), meet), { today_line = false, today_event = false }))
T.ok(has(w, "|Reunião|"), "com a linha de hoje desligada também")
w = V.build(hoje(with(allday("Feriado"), event("Oficina", 9.5))))
T.ok(has(w, "|Oficina|"), "o que está acontecendo também")
w = V.build(hoje({ meet }))
T.ok(has(w, "|seg|"), "coube: o gráfico fica")
T.ok(select(2, rows(w)) >= require("repouso_style").px(48), "a linha tem 48 px ou mais (7.31)")
w = V.build(hoje(with(allday("Feriado"), meet), { max_events = 1 }))
T.ok(has(w, "|seg|") and has(w, "2 eventos hoje"), "o limite que você pôs vale: nada some à toa")

T.suite("7.28: a página Hoje montada uma vez por minuto")
local real, n = V._buildFull, 0
V._buildFull = function(c) n = n + 1; return real(c) end
local function builds(c) n = 0; local v = V.build(c); return n, texts(v) end
local cases = { feriado = function() return hoje(with(allday("Feriado"), meet)) end,
    linha = function() return hoje(with(allday("Feriado"), meet), { max_events = 1 }) end,
    grande = function() return hoje(with(allday("Feriado"), meet, dentist), { font_scale = 1.12 }) end }
for name, make in pairs(cases) do
    local cache = {}
    local function minute(at, extra)
        V.beginCache(cache)
        local a, t = builds(merge(merge(make(), { section_cache = cache, now = now + at }), extra))
        V.sweepCache(cache)
        return a, t
    end
    local first, t0 = minute(0)
    T.ok(first > 1, name .. ": a primeira decide (" .. first .. ")")
    local second, t1 = minute(60)
    T.eq(second, 1, name .. ": no minuto seguinte, uma só")
    T.eq(select(2, t1:gsub("10:01", "10:00")) >= 0 and t1:gsub("10:01", "10:00"), t0, name .. ": e a mesma página")
    local e = with(meet)
    local _, fresh = builds(merge(hoje(e), { now = now + 120 }))
    local _, after = minute(120, { events = e, today_line = Agenda.todayLine(e, now), today_event = meet,
        week_strip = V.weekStrip(e, now), max_events = false, font_scale = 1 })
    T.eq(after, fresh, name .. ": a agenda mudou, a decisão também")
end
V._buildFull = real

T.suite("7.28: de onde vêm as tarefas, uma pergunta por montagem")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local TN = require("repouso_tasknotes")
local vault = S.tmpdir and S.tmpdir() or (os.tmpname() .. "-cofre")
os.execute("mkdir -p '" .. vault .. "/TaskNotes/Tasks'")
plug:setSetting("obsidian_vault", vault)
plug:setSetting("tasks_source", nil)
local asks, config = 0, TN.config
TN.config = function(...) asks = asks + 1; return config(...) end
local ok1 = pcall(plug.buildView, plug, "standby", { page = "tasks" })
T.ok(ok1 and asks <= 2, "a página Tarefas pergunta uma vez (" .. asks .. " leituras com a da lista)")
T.eq(TN.asked, nil, "nada guardado depois da montagem")
T.eq(plug:tasksSource(), "tasknotes", "a origem")
asks = 0; plug:tasksSource(); plug:tasksSource()
T.eq(asks, 2, "fora de uma montagem, cada pergunta olha de novo")
TN.once(function()
    T.eq(plug:tasksSource(), "tasknotes", "dentro: o cofre")
    plug:setSetting("tasks_source", "mindwtr")
    T.ok(plug:tasksSource() ~= "tasknotes", "o ajuste mudou no meio: a resposta também")
    plug:setSetting("tasks_source", nil)
end)
pcall(TN.once, function() error("x") end)
T.eq(TN.asked, nil, "um erro no meio não deixa a resposta guardada")
TN.config = config
os.execute("rm -rf '" .. vault .. "'")
plug:setSetting("obsidian_vault", nil)

T.suite("7.28: o registro ao trocar de aba")
local Log = require("repouso_log")
local dir = os.tmpname() .. "-log"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local old_dir = Log.dir
Log.setDir(dir)
local function file() local f = io.open(Log.path(), "rb"); local s = f and f:read("*a") or ""; if f then f:close() end return s end
Log.info("página week: montando"); Log.later("página week: montada"); Log.later("página week: pintada")
T.ok(file():find("montando", 1, true) and not file():find("montada", 1, true), "na hora, só o montando")
Log.info("página today: montando")
T.ok(file():find("week: montando.-week: montada.-week: pintada.-today: montando") ~= nil, "as outras na gravação seguinte, em ordem")
Log.later("página today: montada")
T.ok(table.concat(Log.tail(9), "\n"):find("today: montada", 1, true), "o relatório mostra tudo")
Log.dir = old_dir
os.execute("rm -rf '" .. dir .. "'")

T.suite("7.28: a versão instalada, lida uma vez")
local U = require("repouso_updater")
local open, reads = io.open, 0
io.open = function(p, m) if tostring(p):find("_meta.lua", 1, true) then reads = reads + 1 end return open(p, m) end -- luacheck: ignore
local v1 = U.installed(); local v2 = U.installed()
T.ok(v1 and v1 == v2 and reads <= 1, "uma leitura no máximo (" .. reads .. ")")
reads = 0
local tmp = os.tmpname() .. "-upd"
os.execute("mkdir -p '" .. tmp .. "/.update'")
U.applyStaged(tmp, require("libs/libkoreader-lfs"), {})
U.installed(); U.installed()
T.eq(reads, 1, "depois de uma troca de arquivos, lida de novo")
io.open = open -- luacheck: ignore
os.execute("rm -rf '" .. tmp .. "'")
