-- 7.20: desk clock: the menu button, taps on the date and weather, the
-- landscape pages and the Pomodoro.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7200"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local StandScreen, Focus = require("repouso_stand").StandScreen, require("repouso_standfocus")
local Panels, Weather, Mindwtr = require("repouso_panels"), require("repouso_weather"), require("repouso_mindwtr")

local date, time = os.date, os.time
local base = time{ year = 2026, month = 3, day = 10, hour = 14, min = 30, sec = 20 }
local clock = base
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty,
    today = Data.todayTasks, weather = StandScreen.weatherText, month = Panels.showMonth, wx = Panels.showWeather,
    load = Weather.load, mload = Mindwtr.load, between = plug.eventsBetween, src = plug.tasksSource }
local queue, dirty = {}, {}
UIManager.scheduleIn = function(_, s, f) queue[f] = s end
UIManager.unschedule = function(_, f) queue[f] = nil end
UIManager.setDirty = function(_, _, mode) dirty[#dirty + 1] = mode end
Data.todayTasks = function() return {} end
StandScreen.weatherText = function() return "24° · Nublado" end
local evs = { { start = base + 3 * 3600, summary = "Dentista" },
    { start = base + 9 * 86400, finish = base + 9 * 86400 + 60, summary = "Consulta" } }
plug.standEvents = function() return evs end
plug.eventsBetween = function(_, a, b)
    local r = {}
    for _, e in ipairs(evs) do if e.start >= a and e.start <= b then r[#r + 1] = e end end
    return r
end
plug.tasksSource = function() return "mindwtr" end
Mindwtr.load = function() return { { title = "Pagar a conta", due = "2026-03-19", status = "next" } }, 5 end
local opened
Panels.showMonth = function() opened = "mês" end
Panels.showWeather = function() opened = "clima" end

local KEYS = { "style", "angle", "layout", "day", "night", "minimal", "next", "dark" }
local st
local function open(o)
    for _, k in ipairs(KEYS) do plug:setSetting("stand_" .. k, o and o[k]) end
    clock = base; st = plug:openStand(); st:onShow(); return st
end
local function words(w)
    local acc = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if type(x.text) == "string" then acc[#acc + 1] = x.text end
        for _, k in ipairs(x) do walk(k) end
    end
    walk(w or st[1])
    return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local function tap(x, y)
    local a = st:angle()
    if a == 90 then x, y = y, st.view_w - 1 - x elseif a == 270 then x, y = st.view_h - 1 - y, x end
    opened = nil; st:onTapStand(nil, { pos = { x = x, y = y } }); return opened
end
-- the time, on one line or stacked
local function hour(h, m)
    return has(h .. ":" .. m) or ("|" .. words() .. "|"):find("|" .. h .. "|" .. m .. "|", 1, true) ~= nil
end
local function hit(k)
    for _, h in ipairs(st._hits) do
        if h.item[k] then return h end
    end
end
-- put the line in a known place, as if painted, and tap it
local function press(h, dx) h.x, h.y, h.h = 60, 300, 48; return tap(60 + (dx or 10), 324) end
local function cell(key)
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do if c.text == key then return c end end
end
local function choose(key) local c = assert(cell(key), key); return tap(c.x + 10, c.y + 10) end

T.suite("7.20: o botão do menu")
for _, a in ipairs({ 0, 90, 270 }) do
    for _, o in ipairs({
        {},
        { day = true },
        { layout = "stack" },
        { layout = "stack", day = true },
        { minimal = true },
    }) do
        o.angle = a
        open(o)
        local b, tag =
            st._btn, a .. " " .. (o.layout or "") .. (o.day and " dia" or "") .. (o.minimal and " só a hora" or "")
        T.ok(b.x > 0 and b.x + b.w <= st.view_w and b.y >= 0 and b.h > 10, tag .. ": o botão cabe")
        T.ok(st.view_w - b.x + b.reach >= 54 and b.y + b.h + b.reach >= 54, tag .. ": área do dedo")
        tap(math.floor(st.view_w / 2), math.floor(st.view_h / 2)); T.ok(not st.menu, tag .. ": a tela não abre o menu")
        tap(b.x + 5, b.y + 5); T.eq(st.menu, true, tag .. ": o botão abre")
        T.ok(cell("Módulos") == nil and cell("Placas") ~= nil, "sem Módulos")
        T.ok(not cell("Nota à mão") and not cell("Pomodoro · 25 min"), "7.23: a nota e o Pomodoro saíram do menu")
        T.ok(not cell("Fechar"), "7.34: sem Fechar"); tap(2, 2); T.ok(not st.menu, "tocar fora fecha")
        local tom, pen = st._quick[1], st._quick[2]
        T.ok(tom.name == "focus" and pen.name == "note" and pen.x > 0 and pen.x + pen.w < tom.x and tom.x + tom.w < b.x,
            tag .. ": a caneta, o tomate e o menu, sem encostar")
        T.ok(b.x - tom.x >= 54 and tom.x - pen.x >= 54, tag .. ": área do dedo de cada um")
        for _, h in ipairs(st._hits) do
            T.ok(not h.y or h.y > pen.y + pen.h or h.x + h.w <= pen.x, tag .. ": nada escrito embaixo dos botões")
        end
        T.eq(st:onButton(tom.x + tom.w / 2, tom.y + 5), "focus", tag .. ": o tomate")
        T.eq(st:onButton(pen.x + pen.w / 2, pen.y + 5), "note", tag .. ": a caneta")
        T.eq(st:onButton(pen.x - 40, pen.y + 5), nil, tag .. ": antes da caneta, nada")
        st:onCloseWidget()
    end
end
open{ style = "module" }; T.eq(st:style(), "classic", "quem usava Módulos volta ao Clássico"); st:onCloseWidget()

T.suite("7.20: em pé, a data e o clima abrem as janelas")
for _, o in ipairs({ {}, { layout = "stack" }, { day = true } }) do
    open(o)
    T.eq(press(hit("month")), "mês", "a data abre o mês")
    hit("month").y = nil
    T.eq(press(hit("weather")), "clima", "o clima abre a previsão")
    T.ok(not st.menu and not st.page, "sem o menu")
    st:onCloseWidget()
end

T.suite("7.20: em paisagem, abrem no próprio relógio")
Weather.load = function()
    local w = {
        fetched_at = base - 600,
        current = { temp = 24, code = 2, feels = 26, humidity = 70 },
        hourly = {},
        daily = {},
    }
    for i = 0, 40 do
        w.hourly[#w.hourly + 1] = { time = base + i * 3600, temp = 20 + i % 5, code = 2, pop = 20 }
    end
    for i = 0, 6 do
        w.daily[#w.daily + 1] = { date = base + i * 86400, tmax = 27, tmin = 19, code = 2, pop = 30 }
    end
    return w
end
for _, a in ipairs({ 90, 270 }) do
    for _, layout in ipairs({ "line", "stack" }) do
        for _, size in ipairs({ "small", "medium", "large" }) do
            require("repouso_style").setScale(size)
            local tag = a .. " " .. layout .. " " .. size
            open{ angle = a, layout = layout }
            T.ok(press(hit("weather")) == nil and st.page and st.page.kind == "weather", tag .. ": o clima")
            T.ok(has("Clima") and has("24°") and has("Amanhã"), "agora e os próximos dias")
            local z = st[1][1][1]:getSize()
            T.ok(z.w <= st.view_w and z.h <= st.view_h, tag .. ": cabe na tela")
            press(st._hits[#st._hits]); T.ok(not st.page and hour("14", "30"), "Fechar volta à hora")
            press(hit("month")); T.eq(st.page.kind, "month", tag .. ": o calendário")
            T.ok(has("Março 2026") and has("terça-feira, 10 de março") and has("Dentista"), "o mês e o dia de hoje")
            z = st[1][1][1]:getSize()
            T.ok(z.w <= st.view_w and z.h <= st.view_h, tag .. ": cabe na tela")
            -- 1 March 2026 is a Sunday: the 3rd week is that of days 15 to 21
            local h = st._hits[3]
            press(h, math.floor(h.w / 7) * 4 + 5)
            T.ok(
                st.page.day == 19 and has("Consulta") and has("Pagar a conta") and not has("Dentista"),
                "o dia tocado: 19"
            )
            press(st._hits[1], 5)
            T.eq(st.page.day, 19, "um dia que já passou não abre")
            press(st._hits[#st._hits - 1])
            T.ok(st.page.offset == 1 and has("Abril 2026"), "o mês seguinte")
            press(st._hits[#st._hits - 2])
            T.ok(st.page.offset == 0 and st.page.day == nil, "e de volta")
            press(hit("event"))
            T.ok(st.page.kind == "item" and has("Evento") and has("Dentista"), "o compromisso abre deitado (7.21)")
            T.ok(st:onClose() and not st.page and not st.closed, "Voltar traz a hora")
            st:onCloseWidget()
        end
    end
end
require("repouso_style").setScale("medium")
open{ angle = 90 }; press(hit("weather"))
for _ = 1, 4 do clock = clock + 60; st:onTick() end
T.ok(st.page, "quatro minutos: ainda a página")
clock = clock + 60; st:onTick(); T.ok(not st.page and has("14:35"), "cinco sem toque: volta à hora")
Weather.load = function() return nil end
press(hit("weather")); T.ok(st.page and has("Fechar"), "sem previsão guardada: não quebra")
plug.eventsBetween = function() error("estragado") end
st:onClose(); press(hit("month")); T.ok(st.page and has("Nada marcado"), "agenda com erro: o mês abre vazio")
st:onCloseWidget()

T.suite("7.20: Pomodoro")
local function tomate() local q = st._quick[1]; tap(q.x + 5, q.y + 5) end
local function step(min) clock = clock + min * 60; st:onTick() end
local function blinks()
    local n = 0
    while st._blink and n < 20 do n = n + 1; local f = st._blink; queue[f] = nil; f() end
    return n
end
for _, o in ipairs({ {}, { style = "flip", layout = "stack", day = true }, { angle = 90, night = true } }) do
    open(o); tomate()
    T.ok(not st.menu and Focus.running(st) and has("25") and has("Foco 1 de 4") and has("até 14:55"), "começa com 25")
    T.ok(st._btn and #st._hits == 1 and has("Parar o tempo") and not has("Dentista") and not has("Nublado"), "só o número, a barra e os botões")
    step(1); T.ok(has("Foco 1 de 4") and Focus.left(st) == 24, "um minuto depois, 24")
    step(23); T.eq(Focus.left(st), 1, "o último minuto")
    local dark = st:isDark(); step(1)
    T.ok(has("Pausa") and Focus.left(st) == 5, "a pausa começa sozinha")
    T.ok(st:isDark() ~= dark and st._blink, "e a tela pisca")
    T.ok(blinks() == Focus.BLINKS and st:isDark() == dark and not st._blink, "poucas vezes, e volta às cores certas")
    step(5)
    T.ok(
        st.menu and st.menu.focus and cell("A pausa terminou") and cell("Foco 2 de 4"),
        "o foco seguinte espera um toque"
    )
    blinks()
    step(10)
    T.ok(not Focus.running(st) and hour("15", "10"), "enquanto espera, a hora")
    choose("Começar")
    T.ok(Focus.running(st) and Focus.left(st) == 25 and not st.menu, "Começar")
    st.focus.round = 4
    step(25)
    T.ok(has("Pausa longa") and Focus.left(st) == 15, "depois do quarto, 15 minutos")
    st:onSuspend()
    T.ok(not st._blink and not st._invert, "dormir para o pisca")
    clock = clock + 3600
    st:onResume()
    T.ok(st.focus.step == "wait" and st.focus.round == 1, "acordou muito depois: a pausa já acabou")
    choose("Encerrar")
    T.ok(st.focus == nil and not st.menu, "Encerrar")
    tomate()
    tomate(); T.ok(st.focus and cell("Encerrar o Pomodoro?"), "7.20.1: pergunta antes")
    choose("Cancelar"); T.ok(st.focus and not st.menu, "Cancelar: a contagem segue")
    tomate(); choose("Encerrar")
    T.ok(st.focus == nil, "e pelo botão")
    st.menu = nil
    Focus.start(st)
    Focus.blink(st)
    st:onCloseWidget()
    T.ok(st.focus == nil and not st._blink, "sair do relógio encerra")
end

T.suite("7.20: relógio atrasado e erro ao acordar")
open{}; Focus.start(st); st:changed(); clock = clock - 3 * 3600; st:onTick()
T.ok(Focus.left(st) == 25 and st.focus.stop - clock <= 25 * 60 + 30, "o Kindle atrasou 3 h: 25 minutos, não 205")
step(26); T.eq(st.focus.step, "pause", "e termina na hora")
st.changed = function() error("estragado") end
T.ok(pcall(st.onResume, st), "um erro ao acordar não derruba o KOReader"); st.changed = nil
st:onCloseWidget(); clock = clock + 3 * 3600

T.suite("7.20: o Pomodoro acaba com uma página aberta")
open{ angle = 90 }; Focus.start(st); st:changed()
require("repouso_standpage").open(st, { month = true }); st:changed()
step(3); T.ok(st.page, "no meio da etapa, a página fica")
st.page.at = st.minutes + 100; step(22)
T.ok(not st.page and st._blink and has("Pausa"), "no fim, volta à hora e pisca")
blinks(); require("repouso_standpage").open(st, { month = true }); clock = clock + 3600; st:onResume()
T.ok(not st.page and st.menu and st.menu.focus, "acordar depois da pausa: o cartão, à vista")
st:onCloseWidget()

for _, k in ipairs(KEYS) do plug:setSetting("stand_" .. k, nil) end
os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = keep.sched, keep.un, keep.dirty
Data.todayTasks, StandScreen.weatherText = keep.today, keep.weather
Panels.showMonth, Panels.showWeather, Weather.load, Mindwtr.load = keep.month, keep.wx, keep.load, keep.mload
plug.eventsBetween, plug.tasksSource, plug.standEvents = keep.between, keep.src, nil
os.execute("rm -rf '" .. root .. "'")
