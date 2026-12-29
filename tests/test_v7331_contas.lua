-- 7.33.1: what a Bookshelf card leaves out is counted, and any task can be marked.
local T = require("testlib")
require("stubs")
local Font, UIManager = require("ui/font"), require("ui/uimanager")
local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
require("repouso_i18n").setLanguage("pt")
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
local Cards, Touch, D = require("repouso_cards"), require("repouso_cards_touch"), require("repouso_cards_data")
local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc) end
    return acc
end
local function draw(model, w, h, cap)
    local E
    local g = Cards.fill({ width = w, height = h, scale = 100 }, function(env)
        E = env
        local m = model(env); m.cap = cap
        return Cards.build(env, m)
    end)
    return table.concat(texts(g), "|"), E, g
end
local function config(t) return { config = { get = function(_, k) return t[k] end } } end
--- { items shown, the sum of all the "+n", how many "+n" }; every item is called "Ev…" or "Tr…".
local function add(s)
    local n, sum, k = 0, 0, 0
    for _ in s:gmatch("%f[%a][ET][vr]%d") do n = n + 1 end
    for x in s:gmatch("%+(%d+)") do sum, k = sum + tonumber(x), k + 1 end
    return n, sum, k
end

local now = os.time{ year = 2026, month = 12, day = 11, hour = 10, min = 0, sec = 0 }
local real = require("repouso_calendarstore").upcoming
local evs
plug.calendarUrls = function() return { "x" }, {} end
for _, k in ipairs({ "filterCalendars", "dropSyncedEvents", "withHolidays", "withTaskEvents" }) do plug[k] = function(_, e) return e end end
plug.icsDir = function() return TESTDIR end
require("repouso_calendarstore").upcoming = function() return { unpack(evs) } end
--- So many events on each day, from today on.
local function days(...)
    evs = {}
    for d, n in ipairs({ ... }) do
        for i = 1, n do evs[#evs + 1] = { start = now + (d - 1) * 86400 + i * 1800, summary = "Ev" .. i .. (i % 2 == 0 and " de planejamento anual" or "") } end
    end
    D.reset()
end
local function agenda(E) return D.agenda.model(plug, config({ days = 7 }), E, now) end

T.suite("7.33.1: Agenda: o que se vê e os +n somam sempre o total")
local bad, named, plain, levels = {}, 0, 0, {}
for _, case in ipairs({ { 2, 2, 1 }, { 5, 0, 1 }, { 1, 1, 1, 1, 1 }, { 0, 3, 2 }, { 9 }, { 1, 12, 1, 4 } }) do
    days(unpack(case))
    for w = 90, 540, 45 do for h = 24, 340, 13 do for _, cap in ipairs({ 0, 1, 3 }) do
        local s, E = draw(agenda, w, h, cap > 0 and cap or nil)
        if E.level ~= "min" then
            levels[E.level] = true
            local n, sum = add(s)
            if n + sum ~= #evs then bad[#bad + 1] = w .. "x" .. h .. " " .. cap .. ": " .. n .. "+" .. sum .. "/" .. #evs .. " " .. s end
            if s:find("^Agenda|[^|%+]+ %+%d") then named = named + 1 elseif s:find("^Agenda|%+") then plain = plain + 1 end
        end
    end end end
end
T.eq(#bad .. " " .. (bad[1] or "") .. (bad[2] or ""), "0 ", "em todas as medidas, com e sem o limite de itens")
T.ok(levels.line and levels.list and named > 20 and plain > 20, "com o dia e só com a conta (" .. named .. "/" .. plain .. ")")
days(2, 2, 1)
local s = draw(agenda, 230, 150)
T.ok(s:find("^Agenda|DOM 13 %+1|HOJE"), "um dia: o nome e a conta (" .. s .. ")")
days(1, 1, 1, 2)
s = draw(agenda, 230, 150)
T.ok(s:find("^Agenda|DEPOIS %+3|HOJE"), "vários: o que vem depois (" .. s .. ")")
days(1, 1)
s = draw(agenda, 230, 300)
T.ok(not s:find("+", 1, true), "coube tudo: nada a mais")

T.suite("7.33.1: Repouso: a mesma conta, também numa linha só")
local function day(na, nt, cfg, weather)
    return function(E)
        local d = { date = "sexta-feira, 11 de dezembro", events = { total = na }, tasks = { total = nt } }
        if weather then d.temp, d.desc, d.short = "24°", "Parcialmente nublado", "Parc. nublado" end
        for i = 1, math.min(na, 10) do d.events[i] = { time = 10 + i .. ":00", title = "Ev" .. i .. " de planejamento" } end
        for i = 1, math.min(nt, 10) do d.tasks[i] = "Tr" .. i .. " da biblioteca" end
        return D.today.build(d, config(cfg), E)
    end
end
bad = {}
for _, c in ipairs({ { 2, 8, {} }, { 1, 0, {} }, { 0, 23, {} }, { 14, 23, {} }, { 3, 3, { order = "tasks" } },
    { 4, 8, { agenda = false } }, { 4, 8, { tasks = false } }, { 2, 8, { weather = false } }, { 0, 0, {} } }) do
    local total = (c[3].agenda == false and 0 or c[1]) + (c[3].tasks == false and 0 or c[2])
    for _, weather in ipairs({ true, false }) do
        for w = 90, 560, 47 do for h = 24, 340, 13 do for _, cap in ipairs({ 0, 1, 3 }) do
            local x, E = draw(day(c[1], c[2], c[3], weather), w, h, cap > 0 and cap or nil)
            if E.level ~= "min" then
                local n, sum = add(x)
                if n + sum ~= total then bad[#bad + 1] = "\n" .. w .. "x" .. h .. " " .. cap .. " " .. E.level .. ": " .. n .. "+" .. sum .. "/" .. total .. " " .. x end
            end
        end end end
    end
end
T.eq(#bad .. " " .. table.concat(bad, "", 1, math.min(#bad, 12)), "0 ", "limite de itens, seções desligadas e com ou sem clima")
s = draw(day(2, 8, {}, true), 236, 52)
T.ok(s:find("^[^|]*11[^|]*24°|%+9|11:00|Ev1"), "3x1: a data, a conta e o compromisso (" .. s .. ")")
T.ok(not s:find("…", 1, true), "sem cortar")

T.suite("7.33.1: as regiões de toque com a conta no título")
days(1, 1, 1, 1)
for _, e in ipairs(evs) do e.summary = "Ev1 de planejamento anual da equipe" end
local some = 0
for h = 120, 300, 10 do
    local x, _, g = draw(agenda, 170, h)
    if x:find("^Agenda|[^|]*%+") then
        for _, r in ipairs(Touch.regions(g)) do
            some = some + 1
            if r.h < 48 or not r.id:find("^e:") or r.y + r.h > h + 8 then T.ok(false, "região errada em " .. h) end
        end
    end
end
T.ok(some > 5, "só os compromissos, com 48 px (" .. some .. ")")
require("repouso_calendarstore").upcoming = real

T.suite("7.33.1: Marcar como feita: todas as tarefas")
local shown
local o_show, o_close = UIManager.show, UIManager.close
UIManager.show = function(_, w) shown = w end
UIManager.close = function(_, w) if shown == w then shown = nil end end
local function rows() local t = {}; for _, r in ipairs(shown.buttons) do for _, b in ipairs(r) do t[#t + 1] = b end end return t end
local function button(pat) for _, b in ipairs(rows()) do if b.text:find(pat) then return b end end end
local done
local Panels = require("repouso_panels")
local o_done = Panels.doneAction
Panels.doneAction = function(_, it) return function() done = it.title end end
for _, n in ipairs({ 1, 7, 8, 9, 15, 16, 40 }) do
    local list, seen, pages, tall = {}, {}, 0, true
    for i = 1, n do list[i] = { title = "Tarefa " .. i } end
    D.tasks.choose(plug, list)
    while true do
        pages = pages + 1
        local before = #seen
        for _, b in ipairs(rows()) do
            if (b.height or 0) + 2 * (require("ui/size").padding.buttontable or 0) < 54 then tall = false end
            local t = b.text:match("^○  (.+)$")
            if t then seen[#seen + 1] = t end
        end
        T.ok(#shown.buttons <= 9 and #seen > before, n .. " tarefas, página " .. pages .. ": até 9 linhas")
        local more = button("›$")
        if not more then break end
        T.eq(tonumber(more.text:match("%d+")), n - #seen, "a conta das que faltam")
        more.callback()
    end
    T.eq(#seen .. seen[#seen], n .. "Tarefa " .. n, n .. ": todas, uma vez cada"); T.ok(tall, "linhas de 54 px")
    T.eq(pages == 1, n <= 8, "oito cabem sem outra página")
    button(n .. "$").callback()
    T.eq(done, "Tarefa " .. n, "a última pode ser marcada"); T.eq(shown, nil, "e a janela fecha")
end
local list = {}
for i = 1, 20 do list[i] = { title = "Tarefa " .. i } end
D.tasks.choose(plug, list)
button("›$").callback(); button("›$").callback(); button("^‹").callback(); button("^‹").callback()
T.ok(button("Tarefa 1$") and not button("^‹"), "‹ Anteriores volta ao começo")
UIManager.show, UIManager.close, Panels.doneAction = o_show, o_close, o_done
package.loaded["lib/bookshelf_module_kit"] = nil
