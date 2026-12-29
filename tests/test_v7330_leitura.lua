-- 7.33: the Bookshelf cards: what did not fit is told, fewer cut titles, the smallest cell.
local T = require("testlib")
require("stubs")
local Font = require("ui/font")
local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
local Cards, D, Tx = require("repouso_cards"), require("repouso_cards_data"), require("repouso_cards_text")
local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w end
    for _, ch in ipairs(w) do texts(ch, acc) end
    return acc
end
local function words(w) local t = {}; for i, x in ipairs(texts(w)) do t[i] = x.text end return table.concat(t, "|") end
-- model: a function that returns the card's data
local function draw(model, w, h, sc)
    local E
    local g = Cards.fill({ width = w, height = h, scale = sc or 100 }, function(env) E = env; return Cards.build(env, model(env)) end)
    return words(g), g, E
end
local function config(t) return { get = function(_, k) return t[k] end } end
local LONG = "Reunião de planejamento da equipe"

-- the Repouso card
local function day(order, nt, weather)
    return function(E)
        local d = { date = "sexta-feira, 11 de dezembro", temp = "24°", desc = "Parcialmente nublado", short = "Parc. nublado",
            events = { { time = "11:00", title = "Reunião" }, { time = "13:00", title = "Dentista" }, total = 2 }, tasks = { total = nt } }
        for i = 1, math.min(nt, 10) do d.tasks[i] = "Tarefa " .. i end
        return D.today.build(d, { config = config({ order = order, weather = weather }) }, E)
    end
end
-- { shown rows, number after the title } of a section
local function count(s, title, pat)
    local at = s:find(title, 1, true)
    if not at then return 0, nil end
    local rest = s:sub(at + #title)
    local n = select(2, rest:gsub(pat, ""))
    return n, tonumber(rest:match("^|%+(%d+)")) or 0
end

T.suite("7.33: Repouso: a seção que não coube aparece com a conta")
local bad, told, both = {}, 0, 0
for _, order in ipairs({ "agenda", "tasks" }) do
    for w = 130, 300, 17 do
        for h = 100, 260, 9 do
            local s = draw(day(order, 23), w, h)
            local a, b = "AGENDA", "TAREFAS"
            local na, ma = count(s, a, "|%d%d:%d%d")
            local nt, mt = count(s, b, "|Tarefa %d")
            if s:find(a, 1, true) and s:find(b, 1, true) then
                both = both + 1
                if na + ma ~= 2 or nt + mt ~= 23 then bad[#bad + 1] = order .. w .. "x" .. h .. ": " .. s end
                if (order == "agenda" and na or nt) < 1 then bad[#bad + 1] = "primeira vazia " .. s end
                if na == 0 or nt == 0 then told = told + 1 end
            end
        end
    end
end
T.eq(table.concat(bad, "\n"), "", "a conta é a verdadeira e a primeira seção nunca fica vazia")
T.ok(told > 5 and both > told, "há medidas só com o título e com as duas listas (" .. told .. "/" .. both .. ")")
local s = draw(day("agenda", 8), 520, 66)
T.ok(s:find("AGENDA", 1, true) and s:find("|Reunião", 1, true) and s:find("TAREFAS", 1, true) and s:find("|Tarefa 1", 1, true), "faixa larga: as duas em colunas")
T.ok(not draw(day("agenda", 0), 150, 150):find("TAREFAS", 1, true), "sem tarefas, sem o título")

T.suite("7.33: a célula mínima com contexto")
local now = os.time{ year = 2026, month = 12, day = 11, hour = 10, min = 0, sec = 0 }
local real = require("repouso_calendarstore").upcoming
local evs
plug.calendarUrls = function() return { "x" }, {} end
for _, k in ipairs({ "filterCalendars", "dropSyncedEvents", "withHolidays", "withTaskEvents" }) do plug[k] = function(_, e) return e end end
plug.icsDir = function() return TESTDIR end
require("repouso_calendarstore").upcoming = function() return evs end
local function agenda(E) D.reset(); return D.agenda.model(plug, { config = config({}) }, E, now) end
evs = { { start = now + 3600, summary = "Reunião de planejamento" } }
T.eq(draw(agenda, 66, 60):match("^[^|]+|[^|]+"), "11:00|Reunião", "Agenda: a hora e o começo do título")
evs = { { start = now + 86400, summary = "Café" } }
T.ok(draw(agenda, 66, 80):find("Amanhã", 1, true), "de outro dia: o dia continua")
evs = { { start = now + 86400, all_day = true, summary = "Feira" } }
T.eq(draw(agenda, 80, 66), "Amanhã|Feira", "o dia todo: o dia e o título")
require("repouso_calendarstore").upcoming = real
plug.getSetting = function(_, k) if k == "countdown_list" then return { { date = "2026-12-19", title = "Viagem à serra" } } end end
plug.menuPath = function() return "Repouso" end
local function dates(E) return D.dates.model(plug, {}, E, now) end
s = draw(dates, 80, 50)
T.ok(s:find("8 dias|Viagem", 1, true) and not s:find("à$"), "Contagem: os dias e o nome, sem palavra solta no fim (" .. s .. ")")
local E = Cards.env({ width = 70, height = 60, scale = 100 })
T.eq((Tx.begin(E, "Ir a", 12, 200, 1, 100)), "Ir a", "o que cabe fica inteiro")
local function weather(e) return D.weather.model(setmetatable({ sectionEnabled = function() return false end }, { __index = plug }), { config = config({}) }, e, now) end
local _, g = draw(weather, 66, 66)
T.eq(words(g), "–|Clima", "Clima sem dados: um traço, não um ícone de tempo")

T.suite("7.33: menos títulos cortados")
local function list(rows, extra) return function() local r = {}; for i, x in ipairs(rows) do r[i] = { lead = x[1], text = x[2], note = x[3], late = x[4] } end
    local m = { kicker = "Lista", sections = { { rows = r } } }; for k, v in pairs(extra or {}) do m.sections[1][k] = v end return m end end
s = draw(list({ { "1.", LONG }, { "2.", LONG }, { "3.", LONG } }), 150, 100)
T.ok(s:find("+", 1, true) and select(2, s:gsub("Reunião", "")) < 3, "coluna estreita: menos itens")
T.ok(s:find("|1.|Reunião[^|]*|[^|]+"), "e o título em duas linhas (" .. s .. ")")
-- the font grows only while nothing already cut loses more letters
local huge = LONG .. " " .. LONG .. " " .. LONG
local e1 = Cards.env({ width = 150, height = 60, scale = 100 })
e1.text(huge, 14)
local e2 = Cards.env({ width = 150, height = 60, scale = 130, base = 100 })
e2.text(huge, 14)
T.ok(e2.cuts > e1.cuts and math.floor(e1.cuts) == 1 and math.floor(e2.cuts) == 1, "o corte maior conta mais")
local _, _, E3 = draw(list({ { "1.", huge, "hoje" } }), 260, 50)
T.eq(E3.s, 100, "título já cortado: a letra não cresce")
-- each row gives way only to its own detail
local _, _, E4 = draw(list({ { "1.", "Um" } }), 260, 50)
T.ok(E4.s > 100, "e cresce quando nada se corta")
local wide = LONG .. " e do cartão"
local w1 = E4.measure(wide, 14, false, 100)
local room = 24 + w1 + 45
s = draw(list({ { "1.", wide, "hoje" }, { "2.", "Curta", "atrasada · 10/12", true } }), room, 48)
T.ok(s:find(wide, 1, true), "a nota larga de outra linha não quebra o título")
local _, late = draw(list({ { "1.", "Uma", "atrasada", true }, { "2.", "Outra", "hoje" } }), 260, 120)
local color = {}
for _, x in ipairs(texts(late)) do color[x.text] = tostring(x.fgcolor) .. tostring(x.bold) end
T.ok(color.atrasada:sub(1, 1) == "0", "atrasada: na cor do texto")
T.eq(color.hoje:sub(1, 1), "1", "a de hoje segue cinza")
-- Agenda: the titles start at the same place on every day
local starts = {}
local function walk(w, x)
    if w.text and w.text:find("^Ev") then starts[#starts + 1] = x end
    for i, ch in ipairs(w) do
        if type(ch) == "table" then
            local dx = 0
            if w.align ~= "left" and #w > 1 then for k = 1, i - 1 do dx = dx + w[k]:getSize().w end end
            walk(ch, x + dx)
        end
    end
end
_, g = draw(function() return { kicker = "Agenda", sections = { { label = "HOJE", align = true, rows = { { lead = "9:00", text = "Ev 1" } } },
    { label = "SÁB", align = true, rows = { { lead = "Dia todo", text = "Ev 2" } } } } } end, 300, 300)
walk(g, 0)
T.ok(#starts == 2 and starts[1] == starts[2], "a coluna da hora é a mesma nos dias")

T.suite("7.33: os ícones dos dias do Clima")
local made = {}
local days = {}
for i = 1, 5 do days[i] = { date = now + (i - 1) * 86400, code = 61, tmax = 27, tmin = 18, pop = 80 } end
local We = require("repouso_weather")
local o_load, o_env = We.load, Cards.env
We.load = function() return { current = { temp = 24, code = 2 }, hourly = {}, daily = days } end
plug.sectionEnabled = function() return true end
Cards.env = function(c) local e = o_env(c); local f = e.icon; e.icon = function(n, z) made[#made + 1] = { z, e.s }; return f(n, z) end; return e end
local small = {}
for w = 230, 300, 10 do for h = 125, 200, 5 do
    made = {}
    local _, _, e = draw(function(x) return D.weather.model(plug, { config = config({}) }, x, now) end, w, h)
    for _, m in ipairs(made) do if m[2] == e.s and m[1] < e.lineH(13) * 1.3 then small[#small + 1] = w .. "x" .. h .. "=" .. m[1] end end
end end
T.eq(table.concat(small, " "), "", "nunca menores que 1,6 da letra")
We.load, Cards.env = o_load, o_env
package.loaded["lib/bookshelf_module_kit"] = nil
