-- Estabilidade: monta painel, páginas, modelos e janelas com dados extremos
-- (vazios, nulos, textos enormes, números absurdos, paisagem, letra grande,
-- tema escuro). Nenhuma combinação pode dar erro, nem erro engolido no log.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local I18n = require("repouso_i18n")

math.randomseed(4242)
local function pick(t) return t[math.random(#t)] end
local now = os.time{ year = 2027, month = 3, day = 10, hour = 21, min = 47 }
local LONG = string.rep("Título muito comprido com acentuação çãõé ", 12)

local function events()
    return pick({
        nil, {},
        { { summary = "Reunião", start = now + 3600, finish = now + 7200 } },
        { { summary = LONG, location = LONG, calendar = LONG, start = now - 86400 * 3, finish = now + 86400 * 40, all_day = true } },
        { { summary = "", start = now, finish = now }, { summary = nil, start = now + 60 } },
        (function()
            local l = {}
            for i = 1, 60 do l[i] = { summary = "Evento " .. i, start = now + i * 5400, finish = now + i * 5400 + 1800,
                calendar = i % 3 == 0 and "Trabalho" or "Pessoal", all_day = i % 7 == 0 } end
            return l end)(),
    })
end
local function books()
    return pick({ nil, {}, { { file = "/b/1.epub" } },
        { { file = "/b/1.epub", title = LONG, author_text = LONG, reason = LONG },
          { file = "/b/2.epub", title = "", author_text = "" }, { file = "/b/3.epub", title = "C" } } })
end
local function current()
    return pick({ nil, { file = "/b/0.epub" },
        { file = "/b/0.epub", title = LONG, author_text = LONG, percent = 1.7, left_text = LONG },
        { file = "/b/0.epub", title = "A", percent = -0.2 } })
end
local function hourly(n, junk)
    local hs = {}
    for i = 1, n do hs[i] = { time = now + (i - 1) * 3600, temp = junk and (i % 2 == 0 and -40 or 55) or 20,
        pop = junk and 250 or 30, code = junk and 999 or 2 } end
    return hs
end
local function weather()
    return pick({ nil, {}, { current = {} },
        { fetched_at = now, current = { temp = 24, code = 2 }, daily = {}, hourly = {} },
        { fetched_at = now - 86400 * 9, current = { temp = -12.6, feels = 80, humidity = 140, code = 999 },
          daily = { { date = now, tmax = 50, tmin = -30, pop = 300, code = 999 }, { date = now + 86400 } },
          hourly = hourly(30, true) },
        { fetched_at = now, current = { temp = 20, code = 61 }, daily = {}, hourly = hourly(12, false) } })
end
local function stats()
    return pick({ nil, {}, { today_secs = 0, streak = 0 },
        { today_secs = 10 ^ 7, streak = 9999, today_pages = 99999, avg7_secs = 10 ^ 7, week_days = { true, true, true, true, true, true, true } },
        { today_secs = 59, streak = 1, week_days = { false } } })
end
local function tasks()
    local it = { title = LONG, due_text = LONG, overdue = true }
    return pick({ nil, {}, { focus = {}, today = {}, next = {} },
        { focus = { it, { title = "" } }, today = { it }, next = { it, it, it }, later = { it }, waiting = { it },
          projects = { { title = LONG, done = 5, total = 0 }, { title = "P", done = 0, total = 0 }, { title = nil, done = nil, total = nil } } } })
end
local function week()
    local d = {}
    for i = 1, 7 do d[i] = { day = now - (7 - i) * 86400, secs = pick({ 0, 30, 60, 4000, 10 ^ 6 }) } end
    return pick({ nil, {}, { days = {} }, { days = d, total = 10 ^ 6, best = 0 }, { days = d, total = 5000, best = 4000 } })
end

local errors, builds = {}, 0
local function try(label, ctx)
    builds = builds + 1
    S.warnings = {}
    -- monta e pinta (como o KOReader: a pintura usa as medidas guardadas)
    local ok, err = xpcall(function() local v = V.build(ctx); v:paintTo({}, 0, 0); return v end, debug.traceback)
    if not ok then errors[#errors + 1] = label .. ": " .. tostring(err):sub(1, 400) end
    for _, w in ipairs(S.warnings) do
        if w:find("erro", 1, true) or w:find("attempt", 1, true) then errors[#errors + 1] = label .. " (log): " .. w:sub(1, 300) end
    end
end

T.suite("estabilidade: dados extremos em todas as telas")
local sizes = { { 600, 800 }, { 800, 600 }, { 1072, 1448 }, { 300, 400 }, { 758, 1024 } }
for n = 1, 800 do
    local sz = pick(sizes)
    S.screen_w, S.screen_h = sz[1], sz[2]
    I18n.setLanguage(pick({ "pt", "en", "es" }))
    local mode = pick({ "standby", "screensaver" })
    local ctx = {
        mode = mode, now = now, events = events(), books = books(), current_book = current(),
        show_covers = pick({ true, false }), getCover = function() return nil end,
        show_battery = pick({ true, false }), days_ahead = pick({ 0, 1, 7, 30 }), max_events = pick({ 0, 1, 8, 50 }),
        show_weather = pick({ true, false }), weather = weather(), weather_city = pick({ nil, "", LONG }),
        forecast_days = pick({ 0, 3, 9 }), stats = stats(), daily_goal_min = pick({ 0, 30, 100000 }),
        quote = pick({ nil, { text = LONG, title = LONG }, { text = "" } }),
        lock_hint = mode == "screensaver" and pick({ nil, "Bloqueado · aperte o botão", LONG }) or nil,
        reminder = pick({ nil, LONG }), update_text = pick({ nil, "nova versão 9.9.9" }),
        stale_text = pick({ nil, LONG }), today_line = pick({ nil, LONG }), tasks_line = pick({ nil, LONG }),
        dark = pick({ true, false }), font_scale = pick({ 0.9, 1, 1.15 }),
        clock_size = pick({ "small", "medium", "large" }), clock_bold = pick({ true, false }),
        section_order = pick({ "agenda", "books" }), show_agenda = pick({ true, false }), show_books = pick({ true, false }),
        calendar_tags = pick({ true, false }), focus_mode = pick({ nil, true }), travel_mode = pick({ nil, true }),
        reading_cards = pick({ nil, true }), weather_graph = pick({ nil, true }),
        fill_tasks = pick({ nil, tasks() }), task_list = tasks(), reading_week = week(),
        template = mode == "screensaver" and pick({ nil, "full", "cover", "minimal", "quote", "reading", "almanac" }) or nil,
        locked_clock = pick({ nil, "locked_at", "clock", "none" }), lock_time = now,
        -- 6.2–6.4: campos dos modelos novos
        weather_line = pick({ nil, true }), agenda_focus = pick({ nil, true }), tomorrow_text = pick({ nil, LONG }),
        xray_people = pick({ nil, {}, { { name = LONG, desc = LONG }, { name = "" }, { name = "B", desc = "x" } } }),
        xray_where = pick({ nil, "", LONG }), quote_lines = pick({ nil, 2, 4 }),
        almanac = pick({ nil, {}, { weather = true, sun = true, moon = true, agenda = true, quote = true, cover = true,
            holiday = pick({ nil, { name = LONG, start = now + 86400 * 3, days = 3 } }) } }),
        news_status = pick({ nil, LONG }), plugins_line = pick({ nil, LONG, "Revisar 1 grifo" }), plugins_short = pick({ nil, LONG, "1 grifo" }),
    }
    if pick({ true, false }) then ctx.font_scale = pick({ 1.12, 1.3 }) end
    if mode == "standby" and pick({ true, false }) then
        ctx.pages = V.PAGES
        ctx.page = pick({ "today", "week", "tasks", "reading", "news" }) -- "reading" (antiga) cai na Hoje
        ctx.news_items = pick({ nil, {}, { { title = LONG, summary = LONG, meta = LONG }, { title = "" }, { title = "B", time = now, read = true } } })
    end
    try(string.format("#%d %s %dx%d %s", n, mode, sz[1], sz[2], tostring(ctx.page or ctx.template)), ctx)
end
S.screen_w, S.screen_h = nil, nil
I18n.setLanguage("pt")
T.eq(builds, 800, "800 telas montadas")
T.eq(table.concat(errors, "\n"), "", "nenhum erro")
