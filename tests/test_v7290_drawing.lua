-- 7.29: the agenda before the chart, the ingredients on lock, the time column on the desk
-- clock, the names in the three languages and the screen cleanup on switching tabs.
local T = require("testlib")
local S = require("stubs")
local V, I18n = require("repouso_view"), require("repouso_i18n")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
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
local function has(w, s)
    local t = {}
    each(w, function(x) if type(x.text) == "string" then t[#t + 1] = x.text end end)
    return ("|" .. table.concat(t, "|") .. "|"):find(s, 1, true) ~= nil
end
local function merge(c, extra) for k, v in pairs(extra or {}) do c[k] = v end return c end
local function event(title, h) return { summary = title, start = D0 + h * 3600, finish = D0 + (h + 1) * 3600 } end

T.suite("7.29: Hoje, dia cheio: a agenda antes do gráfico")
local days, forecast = {}, {}
for i = 1, 7 do days[i] = { day = D0 + (i - 7) * 86400, secs = i * 300 } end
for i = 0, 6 do forecast[i + 1] = { date = D0 + i * 86400 + 43200, code = 2, tmax = 27, tmin = 18, pop = 20 } end
local function hoje(events, extra)
    local line, ev = require("repouso_extras").Agenda.todayLine(events, now)
    return merge({ mode = "standby", pages = V.PAGES, page = "today", now = now, show_agenda = true, show_books = true, show_covers = true,
        show_weather = true, weather = { current = { temp = 24, code = 2, feels = 25, humidity = 68 }, daily = forecast }, forecast_days = 3,
        current_book = { title = "A casa do rio", author_text = "Marina Teles", percent = 0.42, file = "a" },
        books = { { title = "Cartas do inverno", author_text = "José Pardo", file = "b" } }, events = events, today_line = line,
        today_event = ev, tasks_line = "4 tarefas para hoje", plugins_line = "Nota do dia: 1 tarefa", week_strip = V.weekStrip(events, now),
        reading_cards = true, reading_week = { days = days, total = 8400, best = 2100 }, daily_goal_min = 30,
        stats = { today_secs = 2100, streak = 7, avg7_secs = 1200 } }, extra)
end
local full = { event("Reunião", 11), event("Dentista", 13), event("Aula", 15), event("Feira", 34), event("Coral", 58) }
local cache, builds, real = {}, 0, V.readingStats
V.readingStats = function(...) builds = builds + 1; return real(...) end
local graph = V.build(hoje({ event("Reunião", 11), event("Feira", 34), event("Coral", 58) }))
T.ok(has(graph, "|Reunião") and has(graph, "|35|"), "um compromisso só: o gráfico fica")
local gone
for fs = 1, 1.45, 0.05 do
    local w = V.build(hoje(full, { font_scale = fs }))
    local two, bars = has(w, "|Dentista"), has(w, "|35|")
    T.ok(has(w, "|Reunião") and has(w, "meta 30 min"), fs .. ": o próximo e a linha da meta")
    -- with only one in the day, did the chart already go so it fits (7.28)?
    local alone = V.build(hoje({ full[1], full[4], full[5] }, { font_scale = fs }))
    T.ok(two or bars or not has(alone, "|35|"), fs .. ": o gráfico só sai se couber mais um compromisso")
    if two and not bars then gone = true end
end
T.ok(gone, "o gráfico deu o lugar")
builds = 0; V.build(hoje(full, { section_cache = cache })); local first = builds
local shapes = {}
for m = 1, 5 do
    builds = 0
    local w = V.build(hoje(full, { section_cache = cache, now = now + m * 60 }))
    T.eq(builds, 1, "minuto " .. m .. ": uma montagem")
    shapes[tostring(has(w, "|35|"))] = true
end
T.ok(first >= 1 and shapes["false"] and not shapes["true"], "sem vai e vem entre as duas formas")
V.readingStats = real

T.suite("7.29: ingredientes no bloqueio: um bloco por ingrediente")
do
    local Recipe = require("repouso_recipe_cook")
    local UIM = require("ui/uimanager")
    local TB, TW = require("ui/widget/textboxwidget"), require("ui/widget/textwidget")
    local function lock(groups)
        local s = Recipe.Sheet:new{ plugin = plug, recipe = { title = "Torta", ingredients = groups,
            steps = { { items = { "Misture." } } } }, checks = { ["1.1"] = true } }
        UIM:show(s)
        local out, tb, tw = {}, TB.paintTo, TW.paintTo
        TB.paintTo = function(w, _, x, y) out[#out + 1] = { t = tostring(w.text), x = x, y = y, w = w.width } end
        TW.paintTo = function(w, _, x, y) out[#out + 1] = { t = tostring(w.text), x = x, y = y, mark = true } end
        local ss = {}
        local ok, err = pcall(plug.showAsScreensaver, plug, ss)
        TB.paintTo, TW.paintTo = tb, tw
        require("device").screen_saver_mode = nil
        UIM:close(s)
        T.ok(ok, "bloqueia: " .. tostring(err))
        return out
    end
    local long = "3 colheres (sopa) de água bem gelada, ou o quanto baste para dar o ponto na massa"
    local a, b = { "3 xícaras de farinha", long, "1 ovo" }, { "2 vidros de palmito", "1 cebola", "sal" }
    local out = lock({ { group = "Massa", items = a }, { group = "Recheio", items = b } })
    local at, marks, checked = {}, 0, 0
    for i, o in ipairs(out) do
        at[o.t] = at[o.t] or i
        if o.mark and (o.t == "☐" or o.t == "☑") then marks = marks + 1 end
        if o.mark and o.t == "☑" then checked = checked + 1 end
    end
    T.eq(marks, 6, "um quadrado por ingrediente"); T.eq(checked, 1, "o marcado continua marcado")
    local before
    for _, list in ipairs({ a, b }) do
        for _, t in ipairs(list) do
            local i = at[t]
            T.ok(i, "inteiro: " .. t)
            local box, mark = out[i], out[i - 1]
            T.ok(mark.mark and box.x > mark.x and math.abs(box.y - mark.y) < 3, "o texto depois do quadrado: " .. t)
            T.ok(before == nil or box.x > before.x or box.y > before.y, "na ordem: " .. t)
            before = box
        end
    end
    T.ok(at["Massa:"] and at["Recheio:"], "os nomes dos grupos")
    local head, last = out[at["Recheio:"]], out[at["1 ovo"]]
    T.ok(head.x > last.x or head.y >= last.y + 6, "um vão antes do grupo, ou outra coluna")
end

T.suite("7.29: relógio de mesa: a hora em coluna")
do
    local Day = require("repouso_standday")
    local p = { short = 600, V = V, hits = {} }
    p.c = V.palette(false); p.reg, p.bold = V.resolveFonts()
    local m = { events = { { lead = "11:00", hour = "11:00", text = "Reunião" }, { lead = "Dia todo", text = "Feira" },
        { lead = "Amanhã 9:00", day = "Amanhã", hour = "9:00", text = "Aula" } }, tasks = { { title = "Regar", task = {} } } }
    -- where each title starts on its line
    local function starts(w)
        local x = {}
        each(w, function(g)
            local last, sum = g[#g], 0
            if type(last) ~= "table" or not (last.text == "Reunião" or last.text == "Feira" or last.text == "Aula") then return end
            for i = 1, #g - 1 do sum = sum + (g[i].width or g[i]:getSize().w) end
            x[last.text] = sum
        end)
        return x
    end
    local x = starts((Day.strip(p, m, 522, 700, 1)))
    T.ok(x["Feira"] and x["Feira"] == x["Reunião"] and x["Aula"] == x["Feira"], "todos os títulos no mesmo lugar")
    x = starts((Day.strip(p, m, 700, 700, 2)))
    T.ok(x["Reunião"] < x["Feira"], "lado a lado com as tarefas: como antes")
    -- the title that would fit whole is not cut to align
    m.events[1].text = string.rep("a", 200)
    T.ok((Day.strip(p, m, 522, 700, 1)), "um título comprido demais ainda monta")
end

T.suite("7.29: os nomes nos três idiomas")
local names = { ["Tabela de Schulte"] = { "Schulte Table", "Tabla de Schulte" }, ["Livro atual"] = { "Current book", "Libro actual" } }
local reg, ids = {}, {}
package.loaded["features/sui_quickactions"] = { register = function(a) reg[a.id] = a; ids[#ids + 1] = a.id end }
local SUI = require("repouso_simpleui")
for i, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l)
    for pt, o in pairs(names) do T.eq(I18n.T(pt), o[i], l .. ": " .. pt) end
    SUI.register(function() return plug end)
    T.eq(reg.repouso_book.label, names["Livro atual"][i], l .. ": Livro atual no SimpleUI")
    for _, a in ipairs(SUI.ACTIONS) do T.eq(reg[a.id].label, I18n.T(a.label), l .. ": " .. a.id) end
end
T.eq(reg.repouso_weather.label .. "|" .. reg.repouso_new_task.label, "Tiempo|Nueva tarea", "as antigas também")
I18n.setLanguage("pt"); ids = {}; SUI.register(function() return plug end)
T.eq(table.concat(ids, " "), "repouso_standby repouso_agenda repouso_weather repouso_news repouso_tasks repouso_new_task repouso_reading "
    .. "repouso_book repouso_notes repouso_handnote repouso_stand", "os ids não mudam")
package.loaded["features/sui_quickactions"] = nil

T.suite("7.29: trocar de aba: a limpeza é a do KOReader")
local UIM, Screen = require("ui/uimanager"), require("repouso_screen")
local scr = Screen:new{ plugin = plug, mode = "standby" }
local asked = {}
local dirty = UIM.setDirty
UIM.setDirty = function(_, w, mode) if w == scr then asked[#asked + 1] = type(mode) == "function" and (mode()) or mode end end
local function turn(p) asked = {}; scr:goPage(p); return table.concat(asked, " ") end
T.eq(turn("week"), "partial", "uma troca pede partial, a que o KOReader conta")
asked = {}; scr:onTick(); T.ok(asked[1] ~= "partial", "o relógio não gasta essa conta: " .. tostring(asked[1]))
asked = {}; scr:onNewData(true); T.ok(asked[1] ~= "partial", "nem os dados novos")
local is_dark = plug.isDarkRender
plug.isDarkRender = function() return not is_dark(plug) end
T.eq(turn("tasks"), "full", "o tema mudou: a tela toda"); T.eq(turn("week"), "partial", "só uma vez")
plug.isDarkRender = is_dark; turn("tasks")
local saved = {}
for _, k in ipairs({ "refresh_on_pages_with_images", "full_refresh_count" }) do saved[k] = S.settings[k] end
T.eq(scr:turnMode(0, 0.2, scr._dark), "full", "entrar numa página com imagem")
T.eq(scr:turnMode(0.2, 0, scr._dark), "full", "sair dela")
T.eq(scr:turnMode(0.01, 0.01, scr._dark), "partial", "capas pequenas: a medida do KOReader")
S.settings.refresh_on_pages_with_images = false
T.eq(scr:turnMode(0, 0.2, scr._dark), "partial", "desligado no KOReader: não limpa por isso")
S.settings.refresh_on_pages_with_images = saved.refresh_on_pages_with_images
UIM.setDirty = dirty
scr:onCloseWidget()

-- the real count: KOReader's UIManager
local K = os.getenv("KOREADER_SRC")
local src = K and K ~= "" and io.open(K .. "/frontend/ui/uimanager.lua", "rb")
if src then
    local code = src:read("*a"); src:close()
    -- only the count functions, with the setting read as in its file
    local from = assert(code:find("function UIManager:_refresh(mode, region, dither)", 1, true))
    local to = assert(code:find("\n%-%-%[%[%-%-\nRepaints dirty widgets", from))
    local tog = assert(code:match("function UIManager:ToggleNightMode%(night_mode%).-\nend\n"))
    local function flashes(day, night, is_night, n, set)
        S.settings.full_refresh_count, S.settings.night_full_refresh_count = day, night
        for k, v in pairs(set or {}) do S.settings[k] = v end
        local U = { refresh_count = 0, _refresh_stack = {} }
        local env = setmetatable({ UIManager = U, DEFAULT_FULL_REFRESH_COUNT = 6, update_mode = function(a) return a end,
            update_dither = function() return false end, logger = { dbg = function() end }, Geom = require("ui/geometry"),
            Screen = require("device").screen }, { __index = _G })
        setfenv(assert(loadstring(tog .. code:sub(from, to))), env)() -- luacheck: ignore
        U:ToggleNightMode(is_night)
        local at = {}
        for i = 1, n do
            U._refresh_stack, U.refresh_counted = {}, false
            U:_refresh("ui") -- the clock, between one change and the next
            U._refresh_stack, U.refresh_counted = {}, false
            U:_refresh("partial")
            if U._refresh_stack[1].mode == "full" then at[#at + 1] = i end
        end
        for k in pairs(set or {}) do S.settings[k] = nil end
        S.settings.full_refresh_count, S.settings.night_full_refresh_count = saved.full_refresh_count, nil
        return table.concat(at, " ")
    end
    T.eq(flashes(0, nil, false, 13), "", "nunca")
    T.eq(flashes(1, nil, false, 4), "1 2 3 4", "toda página")
    T.eq(flashes(6, nil, false, 13), "5 11", "a cada 6")
    T.eq(flashes(nil, nil, false, 13), "5 11", "sem escolha: o padrão dele")
    T.eq(flashes(-1, nil, false, 13), "", "por capítulo: sem limpeza por contagem")
    T.eq(flashes(0, 1, true, 3), "1 2 3", "modo noturno: a taxa dele")
    T.eq(flashes(1, 0, true, 3), "", "modo noturno: nunca")
    T.eq(flashes(6, nil, false, 13, { avoid_flashing_ui = true }), "5 11", "evitar piscar não muda a tela inteira")
end
