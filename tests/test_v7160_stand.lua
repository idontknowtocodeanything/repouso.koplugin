-- 7.16: relógio de mesa: a hora empilhada, a Faixa do dia e o Modo noite.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7160"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local Device, UIManager = require("device"), require("ui/uimanager")
local Data = require("repouso_cards_data")
local StandScreen = require("repouso_stand").StandScreen

local date, time = os.date, os.time
local base = time{ year = 2026, month = 3, day = 10, hour = 14, min = 30 }
local clock = base
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local dirty = {}
local o_in, o_un, o_dirty = UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty
UIManager.scheduleIn, UIManager.unschedule = function() end, function() end
UIManager.setDirty = function(_, _, mode, r) dirty[#dirty + 1] = { mode, r } end
local evs, todo = {}, {}
plug.standEvents = function() return evs end
local o_today = Data.todayTasks
Data.todayTasks = function() return todo end
local o_weather = StandScreen.weatherText
StandScreen.weatherText = function() return "24° · Nublado" end
-- a luz de mentira
local light = { now = 10, set = 0 }
local o_power = Device.getPowerDevice
Device.hasFrontlight = function() return true end
Device.getPowerDevice = function()
    local p = o_power()
    p.fl_min, p.fl_max = 0, 24
    p.frontlightIntensity = function() return light.now end
    p.setIntensity = function(_, n) light.now = n; light.set = light.set + 1 end
    p.turnOffFrontlight = function() light.now = 0; light.set = light.set + 1 end
    return p
end
local KEYS = { "style", "angle", "layout", "day", "night", "night_from", "night_to", "night_light", "minimal", "next", "dark" }
local function use(o) for _, k in ipairs(KEYS) do plug:setSetting("stand_" .. k, o and o[k]) end end
local st
local function open() st = plug:openStand(); st:onShow(); return st end
local function at(h, m) clock = time{ year = 2026, month = 3, day = 10, hour = h, min = m or 0 } end
local function words()
    local acc = {}
    local function walk(w)
        if type(w) ~= "table" then return end
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, k in ipairs(w) do walk(k) end
    end
    walk(st[1])
    return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local function fresh() st._events_at, st._tasks_at = nil, nil; st:changed() end

T.suite("7.16: relógio de mesa: de início, tudo igual")
T.eq(plug:getSetting("stand_layout"), "line", "uma linha")
for _, k in ipairs({ "stand_day", "stand_night" }) do T.eq(plug:getSetting(k), false, k .. " desligado") end
T.ok(plug:getSetting("stand_night_from") == 22 and plug:getSetting("stand_night_to") == 7 and plug:getSetting("stand_night_light") == 2, "das 22 às 7, luz 2")
evs = { { start = base + 3 * 3600, summary = "Dentista" } }
todo = { { title = "Regar as plantas" } }
at(23, 0); open()
T.ok(has("23:00") and light.set == 0 and not st:isDark(), "sem a opção, a noite não muda nada")
st:onCloseWidget(); clock = base; open()
T.ok(has("14:30") and has("17:30 · Dentista") and not has("Regar") and not has("AGENDA"), "a hora numa linha e o próximo compromisso")
st:onCloseWidget()

T.suite("7.16: hora empilhada")
local warned = #S.warnings
for _, style in ipairs({ "classic", "flip" }) do
    for _, a in ipairs({ 0, 90, 270 }) do
        for _, day in ipairs({ false, true }) do
            local tag = style .. " " .. a .. (day and " faixa" or "")
            use{ style = style, angle = a, layout = "stack", day = day }
            clock = base; open()
            local c = st._areas.clock
            T.ok(has("14") and has("30") and not has("14:30") and not has("|:"), tag .. ": sem dois-pontos")
            T.ok(c.x >= 0 and c.y >= 0 and c.x + c.w <= st.view_w and c.y + c.h <= st.view_h, tag .. ": cabe")
            T.ok(a == 0 or has("Dentista") and has("24° · Nublado"), tag .. ": deitado, a coluna ao lado")
            st.minutes = 1; clock = clock + 60; dirty = {}; st:onTick()
            local r = dirty[1] and dirty[1][2]
            T.ok(#dirty == 1 and r and r.x >= 0 and r.y >= 0 and r.x + r.w <= 600 and r.y + r.h <= 800, tag .. ": só a área da hora")
            st:onCloseWidget()
        end
    end
end

T.suite("7.16: modo noite")
use{ night = true, day = true }
local Day = require("repouso_standday")
local function night(h, m) at(h, m); return Day.isNight(st, clock) end
T.ok(not night(21, 59) and night(22) and night(0) and night(6, 59) and not night(7), "passa da meia-noite")
use{ night = true, night_from = 1, night_to = 5 }
T.ok(not night(0, 59) and night(1) and night(4) and not night(5), "e dentro do mesmo dia")
use{ night = true, day = true }
light.now, light.set = 10, 0; at(21, 59); open()
T.ok(not st:isDark() and light.now == 0 and has("TAREFAS"), "7.17: de dia, luz apagada")
dirty = {}; at(22); st:onTick()
T.ok(st:isDark() and light.now == 2 and dirty[1][1] == "full", "às 22: escuro, luz no nível, a tela toda")
T.ok(has("22:00") and not has("TAREFAS") and not has("82%") and not has("Nublado"), "só a hora")
at(22, 1); st:onTick(); T.eq(light.set, 2, "a luz é mexida uma vez por troca")
S.battery = 9; at(22, 2); st:onTick(); T.ok(has("Bateria 9%"), "o aviso de bateria fraca continua"); S.battery = nil
at(7); st:onTick(); T.ok(light.now == 0 and not st:isDark(), "de manhã, apaga")
light.now = 6; at(8); st:onTick(); T.eq(light.now, 6, "quem acende de dia manda")
at(22); st:onTick(); T.eq(light.now, 2, "até a troca seguinte")
light.now = 5; at(23); st:onTick(); T.eq(light.now, 5, "quem mexeu na luz à noite manda")
plug:setSetting("stand_night_light", 3); st:changed(); T.eq(light.now, 5, "e o nível do menu espera a próxima noite")
at(7); st:onTick(); T.eq(light.now, 0, "de manhã, apaga de novo")
at(23); st:onTick(); T.eq(light.now, 3, "na outra noite, o nível novo")
plug:setSetting("stand_night_light", 4); st:changed(); T.eq(light.now, 4, "trocar o nível já vale")
plug:setSetting("stand_night", false); st:changed(); T.eq(light.now, 5, "desligar a opção devolve a luz")
plug:setSetting("stand_night", true); plug:setSetting("stand_night_light", nil); st:onResume(); T.eq(light.now, 2, "ao acordar, confere")
st:onCloseWidget(); T.eq(light.now, 5, "sair do relógio devolve a luz")
at(10); open(); T.eq(light.now, 0, "aberto de dia: apaga"); st:onCloseWidget(); T.eq(light.now, 5, "e devolve ao sair")
at(23); light.now = 1; open(); T.eq(light.now, 2, "mais baixa: vai ao nível escolhido"); st:onCloseWidget(); T.eq(light.now, 1, "e volta")
light.now = 0; open(); T.eq(light.now, 2, "apagada: acende à noite"); at(7); st:onTick(); T.eq(light.now, 0, "apaga de dia"); at(22); st:onTick()
st:onCloseWidget(); T.eq(light.now, 0, "e sai apagada"); at(23)
use{}; light.now, light.set = 7, 0; at(12); open(); at(23); st:onTick(); st:onCloseWidget(); T.ok(light.now == 7 and light.set == 0, "Noite desligada: a luz não é tocada")
use{ night = true, day = true }
local grs = G_reader_settings
G_reader_settings = { isTrue = function(_, k) return k == "night_mode" end }; open(); T.ok(not st:isDark(), "o KOReader já inverte: desenha claro")
G_reader_settings = grs; st:onCloseWidget()
do
    local good = Device.getPowerDevice
    Device.getPowerDevice = function() error("sem luz") end
    T.ok(pcall(open) and has("23:00"), "luz com erro: o relógio segue")
    st:onCloseWidget(); Device.getPowerDevice = good
end

T.suite("7.16: faixa do dia")
local day0 = time{ year = 2026, month = 3, day = 10, hour = 0 }
local function h(n) return day0 + n * 3600 end
evs = { { start = h(33), finish = h(34), summary = "Café com a Ana" }, { start = h(17.5), finish = h(18), summary = "Dentista" },
    { start = h(14), finish = h(15), summary = "Reunião de planejamento" }, { start = h(9), finish = h(10), summary = "Já acabou" },
    { start = h(50), summary = "Depois de amanhã" } }
todo = { { title = "Devolver os livros" }, { title = "Regar as plantas" }, { title = string.rep("Uma tarefa muito comprida ", 8) } }
for _, a in ipairs({ 0, 90, 270 }) do
    for _, layout in ipairs({ "line", "stack" }) do
        local tag = a .. " " .. layout
        use{ day = true, angle = a, layout = layout }; clock = base; open()
        T.ok(has("agora · até 15:00|Reunião de planejamento") and has("17:30|Dentista"), tag .. ": o que está acontecendo e o que vem")
        -- 7.21: em paisagem, linhas de 48 px: numa linha só, cabem duas
        T.ok(layout == "stack" and a == 0 or layout == "line" and a ~= 0 or has("amanhã|09:00|Café com a Ana"), tag .. ": o de amanhã")
        T.ok(has("AGENDA") and has("TAREFAS") and has("Devolver os livros"), tag .. ": as tarefas")
        T.ok(not has("Já acabou") and not has("Depois de amanhã"), tag .. ": nada além")
        local s, c = st._areas.strip, st._areas.clock
        T.ok(s.h > 0 and s.x >= 0 and s.x + s.w <= st.view_w and s.y + s.h <= st.view_h, tag .. ": dentro da tela")
        T.ok(s.y >= c.y + c.h or s.x >= c.x + c.w, tag .. ": sem encostar na hora")
        T.ok(layout ~= "stack" or a ~= 0 or s.h <= 800 * 0.38, tag .. ": empilhada, a hora fica com o maior pedaço")
        st:onCloseWidget()
    end
end
use{ day = true }; clock = base; open()
local reads = 0
plug.standEvents = function() reads = reads + 1; return evs end
for _ = 1, 29 do clock = clock + 60; st:onTick() end
T.ok(reads == 0 and has("agora"), "meia hora sem ler o disco")
dirty = {}; clock = clock + 60; st:onTick()
T.ok(reads == 1 and not has("Reunião") and #dirty > 0, "às 15:00 a reunião sai")
evs = { { start = h(0), finish = h(24), all_day = true, summary = "Feriado" }, { start = h(23), summary = "Trem", is_task = true } }
todo = { { title = "Trem" }, { title = "Regar as plantas" } }; fresh()
T.ok(has("dia todo|Feriado") and not has("Trem|Regar"), "dia todo; tarefa com hora não repete")
evs, todo = {}, {}; fresh(); T.ok(has("Nada marcado para hoje") and not has("AGENDA"), "dia vazio: um texto calmo")
todo = { { title = "Regar as plantas" } }; fresh(); T.ok(has("TAREFAS") and not has("AGENDA"), "só tarefas")
local enabled = plug.sectionEnabled
plug.sectionEnabled = function(p, k) return k ~= "tasks" and k ~= "agenda" and enabled(p, k) end
evs = { { start = h(17), summary = "Dentista" } }; fresh()
T.ok(not has("Dentista") and not has("Regar"), "seções desligadas: nada delas"); plug.sectionEnabled = nil
evs = { 7, {}, { start = "x" }, { start = h(17) }, { start = h(18), summary = 5 }, { start = h(19), finish = "z", summary = "Boa" } }
todo = { 1, {}, { title = false } }
T.ok(pcall(fresh) and has("19:00|Boa"), "dados estragados: só os bons")
plug.standEvents = function() error("arquivo ruim") end
Data.todayTasks = function() error("arquivo ruim") end
T.ok(pcall(fresh) and has("Nada marcado"), "leitura com erro: o relógio segue")
plug.standEvents = function() return evs end
Data.todayTasks = o_today; plug:setSetting("mindwtr_today_line", true); fresh()
T.ok(st[1], "a fonte de verdade, sem tarefas configuradas")
st:onCloseWidget()

T.suite("7.17: tocar na tarefa ou no compromisso")
do
    local P, M = require("repouso_panels"), require("repouso_mindwtr")
    local k1, k2, k3, k4 = P.showEvent, P.showTaskDetails, P.showTaskNote, M.load
    local opened
    P.showEvent = function(_, e) opened = "evento " .. e.summary end
    P.showTaskDetails = function(_, it, f) opened = "tarefa " .. it.title .. " " .. tostring(f) end
    P.showTaskNote = function(_, t, back) opened = "nota " .. t.title .. " " .. tostring(back) end
    M.load = function() return {}, 5 end
    Data.todayTasks = function() return todo end
    evs = { { start = h(14), finish = h(15), summary = "Reunião" }, { start = h(17), summary = "Dentista" } }
    todo = { { title = "Regar", order = 1 }, { title = "Da nota", tasknote = { title = "Da nota" } } }
    -- as linhas uma embaixo da outra, como se pintadas
    local function rows() -- sem a data e o clima (7.20: tests/test_v7200_relogio.lua)
        local out = {}
        for _, x in ipairs(st._hits) do if x.item.event or x.item.task then out[#out + 1] = x end end
        return out
    end
    local function place() for i, x in ipairs(rows()) do x.x, x.y, x.h = 60, 300 + i * 45, 34 end end
    local function tapAt(px, py)
        local a, x, y = st:angle(), px, py
        if a == 90 then x, y = py, st.view_w - 1 - px elseif a == 270 then x, y = st.view_h - 1 - py, px end
        opened = nil; st:onTapStand(nil, { pos = { x = x, y = y } }); return opened
    end
    for _, a in ipairs({ 0, 90, 270 }) do
        for _, layout in ipairs({ "line", "stack" }) do
            local tag = a .. " " .. layout
            use{ day = true, angle = a, layout = layout }; clock = base; open(); place()
            T.eq(#rows(), 4, tag .. ": cada linha abre algo")
            for i, want in ipairs({ "evento Reunião", "evento Dentista", "tarefa Regar 5", "nota Da nota false" }) do
                place()
                local got = tapAt(100, 300 + i * 45 + 17)
                if a ~= 0 then
                    -- 7.21: deitado, no próprio relógio (tests/test_v7210.lua)
                    T.ok(got == nil and st.page and st.page.kind == "item" and not st.menu, tag .. ": abre deitado")
                    st:onClose(); T.ok(not st.page, "Voltar traz a hora")
                else T.eq(got, want, tag .. ": abre " .. want); T.ok(not st.menu, "sem o menu dos ajustes") end
            end
            place(); T.ok(tapAt(100, 100) == nil and not st.menu, tag .. ": no resto da tela, nada")
            st:onCloseWidget()
        end
    end
    -- o que a janela mudou aparece no minuto seguinte
    use{ day = true }; clock = base; open(); place(); tapAt(100, 300 + 3 * 45 + 5)
    todo = {}; clock = clock + 60; st:onTick()
    T.ok(not has("Regar"), "tarefa feita: sai do relógio no minuto seguinte")
    st:onCloseWidget()
    use(nil); clock = base; open()
    T.eq(#rows(), 1, "sem a faixa: a linha do próximo compromisso"); place(); T.eq(tapAt(70, 350), "evento Dentista", "abre também")
    P.showEvent = function() error("estragado") end; place()
    T.ok(pcall(tapAt, 70, 350) and not st.closed, "erro ao abrir: o relógio continua")
    st:onCloseWidget()
    use{ night = true, day = true }; at(23); open(); T.eq(#st._hits, 0, "à noite, só o botão"); st:onCloseWidget()
    P.showEvent, P.showTaskDetails, P.showTaskNote, M.load = k1, k2, k3, k4
    use(nil); clock = base
end

T.suite("7.16: o menu")
local function cellOf(key)
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do if c.id == key or c.text == key then return c end end
end
local function press(key)
    local c = assert(cellOf(key), key)
    local x, y, a = c.x + math.floor(c.w / 2), c.y + math.floor(c.h / 2), st:angle()
    if a == 90 then x, y = y, st.view_w - 1 - x elseif a == 270 then x, y = st.view_h - 1 - y, x end
    st:onTapStand(nil, { pos = { x = x, y = y } })
end
local function fits(tag)
    local box, cells = st:menuLayout()
    local ok = box.x >= 0 and box.y >= 0 and box.x + box.w <= st.view_w and box.y + box.h <= st.view_h
    for _, c in ipairs(cells) do ok = ok and c.w >= 48 and c.h >= 48 and c.y + c.h <= box.y + box.h and c.x + c.w <= box.x + box.w end
    T.ok(ok, tag)
end
light.now = 10
for _, a in ipairs({ 0, 90, 270 }) do
    use{ style = "flip", angle = a }; clock = base; open(); st.menu = true
    fits(a .. ": o menu cabe")
    press("Empilhada"); T.ok(st:isStack() and cellOf("Empilhada").on, a .. ": Empilhada"); press("Uma linha"); T.ok(not st:isStack(), "e de volta")
    T.eq(#st:menuRows(), 6, a .. ": quatro linhas, o Pomodoro e a de sair")
    local function lit()
        local out = {}
        for _, k in ipairs({ "Só a hora", "Compromisso", "Dia" }) do if cellOf(k).on then out[#out + 1] = k end end
        return table.concat(out, "+")
    end
    T.eq(lit(), "Compromisso", a .. ": de início, o compromisso")
    for _, k in ipairs({ "Dia", "Só a hora", "Dia", "Compromisso", "Só a hora", "Compromisso" }) do
        press(k); T.eq(lit(), k, a .. ": um só aceso: " .. k)
        T.ok(st.menu and (plug:getSetting("stand_minimal") == (k == "Só a hora")) and (plug:getSetting("stand_day") == (k == "Dia")), "e o ajuste gravado")
    end
    plug:setSetting("stand_next", false); T.eq(lit(), "", "sem a linha do compromisso (de antes): nenhum aceso")
    press("Compromisso"); T.eq(lit(), "Compromisso", "e dá para ligar de novo")
    local seen = {}
    for i = 1, 3 do press("Girar"); seen[i] = st:angle(); T.ok(st.menu, "Girar: o menu continua"); fits("girado para " .. st:angle()) end
    T.eq(table.concat(seen, " "), a == 0 and "90 270 0" or a == 90 and "270 0 90" or "0 90 270", a .. ": Girar dá a volta")
    press("Noite ›"); T.ok(st.menu == "night" and cellOf("Noite desligada").on, a .. ": a página Noite")
    fits(a .. ": a página cabe")
    press("Noite ligada"); T.eq(plug:getSetting("stand_night"), true, "liga")
    press("from"); T.eq(st.menu, "night", "tocar no texto não faz nada")
    press("from-"); press("from-"); press("to+"); press("light+")
    T.ok(plug:getSetting("stand_night_from") == 20 and plug:getSetting("stand_night_to") == 8 and plug:getSetting("stand_night_light") == 3, "os três valores")
    for _ = 1, 5 do press("light-") end
    T.eq(plug:getSetting("stand_night_light"), 1, "a luz não chega a apagar")
    plug:setSetting("stand_night_from", 9); press("from-"); T.eq(plug:getSetting("stand_night_from"), 7, "início e fim nunca iguais")
    T.ok(cellOf("Começa às 7:00") ~= nil, "e diz a hora")
    press("‹ Voltar"); T.ok(st.menu == true and cellOf("Noite ›").on, "volta à primeira página")
    press("Noite ›"); press("Fechar"); T.ok(not st.menu, "Fechar")
    st:onCloseWidget()
end
T.eq(#S.warnings - warned > 0, true, "os erros foram para o registro")

use(nil)
os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = o_in, o_un, o_dirty
Data.todayTasks, StandScreen.weatherText = o_today, o_weather
Device.hasFrontlight, Device.getPowerDevice, plug.standEvents = nil, o_power, nil
