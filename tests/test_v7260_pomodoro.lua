-- 7.26: "Parar o tempo" e "Continuar" no Pomodoro do relógio de mesa.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local I18n, Timer = require("repouso_i18n"), require("repouso_steptimer")
local StandScreen, Focus = require("repouso_stand").StandScreen, require("repouso_standfocus")
local Panels = require("repouso_panels")
local SET = { "focus_today", "stand_night", "stand_angle", "stand_day", "stand_layout", "stand_minimal" }
local old = {}
for _, k in ipairs(SET) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end

local date, time = os.date, os.time
local function at(h, m, s, d) return time{ year = 2026, month = 3, day = d or 10, hour = h, min = m or 0, sec = s or 0 } end
local clock = at(14, 30, 20)
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty,
    show = UIManager.show, close = UIManager.close, today = Data.todayTasks, weather = StandScreen.weatherText,
    done = Panels.doneAction, events = plug.standEvents }
local queue, dirty = {}, {}
UIManager.scheduleIn = function(_, s, f) queue[f] = s end
UIManager.unschedule = function(_, f) queue[f] = nil end
UIManager.setDirty = function(_, _, mode, area) dirty[#dirty + 1] = { mode, area } end
UIManager.show = function() end
UIManager.close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end
local function run(f) local s = queue[f]; queue[f] = nil; f(); return s end
local list, done = { { title = "Revisar o capítulo", id = "t1" }, { title = "Regar as plantas", id = "t2" } }, 0
Data.todayTasks = function() return list end
StandScreen.weatherText = function() return "24° · Nublado" end
Panels.doneAction = function() return function() done = done + 1 end end
plug.standEvents = function() return {} end

-- --------------------------------------------------------------- só a conta
T.suite("7.26: a contagem que para e continua")
local c = {}
Timer.start(c, 25, at(14, 30, 20))
T.eq(c.stop, at(14, 55), "o fim cai num minuto cheio")
Timer.hold(c, at(14, 40, 10)); Timer.hold(c, at(14, 50))
T.eq(Timer.left(c, at(14, 40, 10)), 15, "parada: 15 minutos")
T.eq(Timer.left(c, at(16, 0)), 15, "e uma hora depois, os mesmos")
T.eq(Timer.heldFor(c, at(14, 41, 10)), 60, "há quanto tempo")
Timer.resume(c, at(15, 0, 5)); Timer.resume(c, at(15, 9))
T.ok(not c.held and c.stop == at(15, 15), "continua: o fim anda junto (" .. date("%H:%M", c.stop) .. ")")
local worst, up, now = 0, false, at(15, 0, 5)
for k = 1, 200 do -- parar e continuar muitas vezes não dá nem tira tempo
    local before = Timer.left(c, now)
    Timer.hold(c, now); now = now + 37 + k % 60; Timer.resume(c, now)
    up = up or Timer.left(c, now) > before
    worst = math.max(worst, math.abs(c.due - now - (at(15, 15, 15) - at(15, 0, 5))))
end
T.ok(not up and worst <= 1, "200 vezes seguidas: nem um minuto a mais (" .. worst .. " s)")
Timer.start(c, 5, 0); Timer.hold(c, 299); Timer.resume(c, 1000)
T.ok(c.stop > 1000 and Timer.left(c, 1000) == 1, "no último segundo: ainda falta um minuto")
Timer.hold(c, 5000)
T.ok(Timer.heldFor(c, 4000) == 0 and Timer.heldFor(c, 4060) == 60, "o relógio do Kindle foi atrasado")

-- --------------------------------------------------------------- na tela
local st
local function words()
    local acc = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if type(x.text) == "string" then acc[#acc + 1] = x.text end
        for _, k in ipairs(x) do walk(k) end
    end
    walk(st[1])
    return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local function open(o)
    for _, k in ipairs({ "night", "angle", "day", "layout", "minimal" }) do plug:setSetting("stand_" .. k, o and o[k]) end
    st = plug:openStand(); st:onShow(); dirty = {}; return st
end
local function tick() run(st._tick); if st._blink then Focus.unblink(st) end end
local function start(task) Focus.start(st, task); st:changed(); dirty = {} end
local function hit(name) -- o botão
    for _, h in ipairs(st._hits) do if h.item.fn then return h end end
    error("sem botão: " .. name)
end
local function press(name) T.ok(has(name), name .. " está na tela"); hit(name).item.fn(); st:changed("ui") end
local t1 = { title = list[1].title, task = list[1] }

T.suite("7.26: parar e continuar o foco")
clock = at(14, 30, 20); open(); start(t1)
T.ok(has("14:30 · até 14:55") and not has("Continuar"), "correndo: a hora do fim e um botão só")
local n = 0
for _, h in ipairs(st._hits) do if h.item.fn then n = n + 1 end end
T.eq(n, 1, "um só")
clock = at(14, 40, 0); tick()
press("Parar o tempo")
T.ok(Focus.held(st) and Focus.running(st) and Focus.left(st) == 15, "parado em 15")
T.ok(has("tempo parado") and has("Continuar") and not has("até") and has("Foco 1 de 4") and has("Revisar o capítulo"), "diz que está parado, sem hora do fim")
dirty = {}
clock = at(14, 41, 0); tick()
T.ok(#dirty == 1 and dirty[1][1] == "ui" and dirty[1][2], "por minuto, só a faixa com a hora")
clock = at(15, 0, 0); tick()
T.ok(Focus.left(st) == 15 and st.focus.step == "focus", "o fim antigo passou: nada acaba")
T.eq(plug:getSetting("focus_today"), nil, "e nada conta")
st:onSuspend(); clock = at(15, 20, 0); st:onResume()
T.ok(Focus.held(st) and Focus.left(st) == 15, "bloqueado e de volta: parado")
press("Continuar")
T.ok(not Focus.held(st) and has("15:20 · até 15:35") and has("Parar o tempo"), "segue de onde estava, com outro fim")
clock = at(15, 35, 0); tick(); st:changed()
T.ok(st.focus.step == "pause" and plug:getSetting("focus_today"), "chegou ao fim: conta")
press("Parar o tempo")
T.ok(Focus.held(st) and Focus.left(st) == 5 and has("tempo parado"), "a pausa também para")
clock = at(15, 50, 0); tick(); press("Continuar")
clock = at(15, 55, 0); tick()
T.eq(st.focus.step, "wait", "e acaba depois")

T.suite("7.26: o que já existia, com o tempo parado")
st:onClose(); open(); clock = at(16, 0, 0); start(t1); press("Parar o tempo")
Focus.tap(st)
T.ok(type(st.menu) == "table" and st:menuRows()[1][1].text == "Encerrar o Pomodoro?", "o tomate ainda pergunta")
st:onClose(); T.ok(not st.menu and not st.closed, "Voltar fecha a pergunta")
T.ok(Focus.held(st), "Cancelar: continua parado")
Focus.tap(st); st:menuRows()[2][1].fn(); st.menu = nil; st:changed()
T.ok(st.focus == nil and has("16:00"), "Encerrar")
Focus.toggle(st); T.eq(st.focus, nil, "sem Pomodoro, nada")
-- o toque de verdade
start(t1)
for _, a in ipairs({ 0, 90, 270 }) do
    plug:setSetting("stand_angle", a); st:changed()
    local h = hit("botão")
    T.ok(h.w >= 54, "largura")
    if h.y then -- com o desenho de verdade
        local V = st.view_w
        local x, y = h.x + h.w / 2, h.y + h.h / 2
        local sx, sy = x, y
        if a == 90 then sx, sy = y, V - 1 - x elseif a == 270 then sx, sy = st.view_h - 1 - y, x end
        local was = Focus.held(st)
        st:onTapStand(nil, { pos = { x = sx, y = sy } })
        T.ok(Focus.held(st) ~= was, "toque com o relógio em " .. a)
    end
end
plug:setSetting("stand_angle", nil); st:onClose(); Focus.kept = nil

T.suite("7.26: sair, voltar e esquecer")
clock = at(17, 0, 0); open(); start(t1); st:onClose(); open()
T.eq(st.focus, nil, "correndo: sair encerra, como antes")
start(t1); clock = at(17, 10, 0); tick(); press("Parar o tempo"); st:onClose()
T.ok(not queue[st._tick] and not queue[st._beat] and not st._blink, "fora do relógio, nada agendado")
clock = at(17, 40, 0); open()
T.ok(Focus.held(st) and Focus.left(st) == 15 and has("Continuar") and has("Revisar o capítulo"), "parado: na volta está como ficou")
T.eq(Focus.kept, nil, "uma vez só")
st:onClose(); clock = at(20, 9, 59); open(); T.ok(Focus.held(st), "quase 3 horas: ainda")
local shades = 0
clock = at(20, 10, 0); tick()
for _, d in ipairs(dirty) do if d[1] == "full" then shades = shades + 1 end end
T.ok(st.focus == nil and not st._blink and st.menu == nil and has("20:10"), "3 horas: acaba quieto, e a hora volta")
T.eq(shades, 0, "sem piscar")
start(t1); press("Parar o tempo"); st:onClose(); clock = at(9, 0, 0, 11); open()
T.eq(st.focus, nil, "no dia seguinte: acabou")
-- por cima da meia-noite
clock = at(23, 50, 0, 11); start(t1); press("Parar o tempo"); clock = at(0, 20, 0, 12); tick()
T.ok(Focus.held(st) and Focus.left(st) == 25, "a meia-noite não encerra")
press("Continuar"); clock = at(0, 45, 0, 12); tick(); st:changed()
T.eq(st.focus.step, "pause", "conta no dia em que acabou")
T.ok(plug:getSetting("focus_today").day == "2026-03-12" or has("1 foco hoje"), "hoje: 1")
-- o relógio do Kindle mudou
Focus.stop(st); clock = at(10, 0, 0, 12); start(t1); press("Parar o tempo"); clock = at(9, 0, 0, 12); tick()
T.ok(Focus.held(st) and Focus.left(st) == 25, "relógio atrasado: parado")
press("Continuar"); T.ok(has("09:00 · até 09:25"), "e o fim é o do relógio novo")

T.suite("7.26: à noite, na nota e nos idiomas")
Focus.stop(st); st:onClose()
clock = at(23, 1, 0, 12); open{ night = true }; start(nil)
T.ok(not st:isSlow(), "correndo: a cada minuto")
press("Parar o tempo"); st:scheduleTick()
T.ok(st:isSlow() and queue[st._tick] > 200, "parado: de 5 em 5")
press("Continuar"); st:afterTap()
T.ok(queue[st._tick] < 61, "de novo a cada minuto")
Focus.toggle(st)
local ticks = 0
st.over = { clockTick = function(_, turned) ticks = ticks + 1; T.ok(not turned, "nada acabou") end }
clock = at(23, 59, 0, 12); tick()
T.ok(ticks == 1 and Focus.held(st), "com a nota aberta, continua parado")
st.over = nil
for lang, w in pairs({ en = { "timer stopped", "Resume" }, es = { "tiempo parado", "Continuar" } }) do
    I18n.setLanguage(lang); st:render()
    T.ok(has(w[1]) and has(w[2]), lang)
    I18n.setLanguage("pt")
end
st:onClose(); Focus.kept = nil

UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = keep.sched, keep.un, keep.dirty
UIManager.show, UIManager.close, Data.todayTasks = keep.show, keep.close, keep.today
StandScreen.weatherText, Panels.doneAction, plug.standEvents = keep.weather, keep.done, keep.events
os.date, os.time = date, time -- luacheck: ignore
for _, k in ipairs(SET) do plug:setSetting(k, old[k]) end
