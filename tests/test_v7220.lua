-- 7.22: Desfazer (Feita e Amanhã na fila por alguns segundos), os avisos no
-- relógio de mesa, a tarefa na pausa do Pomodoro, o clima com letra grande e os
-- arquivos que faltam.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7220"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache' '" .. root .. "/cofre/TaskNotes/Tasks'")
plug:setSetting("ics_dir", root); plug:setSetting("bg_downloads", false); plug:setSetting("mindwtr_queue", nil)
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local Mindwtr, Queue, Undo = require("repouso_mindwtr"), require("repouso_mwqueue"), require("repouso_undo")
local Panels, Popup, Weather = require("repouso_panels"), require("repouso_popup"), require("repouso_weather")
local Stand, Focus = require("repouso_stand"), require("repouso_standfocus")

local date, time = os.date, os.time
local base = time{ year = 2026, month = 3, day = 10, hour = 14, min = 30, sec = 20 }
local clock = base
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty, close = UIManager.close,
    tick = UIManager.nextTick, stack = UIManager._window_stack, show = UIManager.show, input = UIManager.handleInputEvent,
    online = Panels.isOnline, many = Mindwtr.writeMany, wload = Weather.load, today = Data.todayTasks,
    weather = Stand.StandScreen.weatherText, vault = plug:getSetting("obsidian_vault") }
local due, stack = {}, {}
UIManager.scheduleIn = function(_, s, f) due[f] = clock + s end
UIManager.unschedule = function(_, f) due[f] = nil end
UIManager.setDirty = function() end
UIManager._window_stack = stack
UIManager.show = function(_, w) stack[#stack + 1] = { widget = w }; if w.onShow then w:onShow() end end
UIManager.close = function(_, w)
    for i = #stack, 1, -1 do if stack[i].widget == w then table.remove(stack, i); if w.onCloseWidget then w:onCloseWidget() end end end
end
UIManager.nextTick = function(_, f) f() end
-- o tempo passa e o que estava marcado roda
local function pass(secs)
    clock = clock + secs
    local run = {}
    for f, at in pairs(due) do if at <= clock then run[#run + 1] = f end end
    for _, f in ipairs(run) do due[f] = nil; f() end
end
local online = true
Panels.isOnline = function() return online end
local sent = {}
Mindwtr.writeMany = function(_, _, _, _, ops, _, _, result)
    sent[#sent + 1] = #ops; result.applied, result.dropped = {}, {}
    for i = 1, #ops do result.applied[i] = i end
    return true
end
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://exemplo.com", "u", "p" end
local function put(order)
    local all = { a = { id = "a", title = "Pagar a luz", status = "next", projectId = "p1", isFocusedToday = true, contexts = {} },
        b = { id = "b", title = "Regar", status = "next", projectId = "p1", contexts = {} } }
    local data = { projects = { { id = "p1", title = "Casa", status = "active" } }, tasks = {} }
    for k in order:gmatch(".") do data.tasks[#data.tasks + 1] = all[k] end
    local list = assert(Mindwtr.reduce(data))
    local function wr(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
    wr(Mindwtr.detailsPath(root), Mindwtr.serializeDetails(list, clock)); wr(Mindwtr.cachePath(root), Mindwtr.serialize(list, clock))
    wr(Mindwtr.projectsPath(root), Mindwtr.serializeProjects(Mindwtr.projectStats(data)))
    Mindwtr.invalidate()
end
put("ab")
local function names()
    local l = Mindwtr.load(root)
    local sel, out = Mindwtr.select(l, clock), {}
    for _, k in ipairs({ "focus", "today", "next" }) do for _, x in ipairs(sel[k]) do out[#out + 1] = x.title end end
    return table.concat(out, ",")
end
local luz = { title = "Pagar a luz", order = 1 }
local function bar() return Undo.bar end
local function tapBar(what)
    local b = bar()
    local r = what == "fn" and b.hit or b.dimen
    return b:onGesture({ ges = "tap", pos = { x = r.x + 5, y = r.y + 30 } })
end

T.suite("7.22: desfazer")
T.eq(names(), "Pagar a luz,Regar", "a lista")
for _, op in ipairs({ "taskDone", "taskTomorrow" }) do
    Panels[op](plug, luz, "a")
    T.eq(names(), "Regar", op .. ": sai da lista na hora")
    T.ok(bar() and bar().dimen.h >= 54 and bar().hit.w >= 54, "a faixa com um botão do tamanho do dedo")
    T.ok(bar().dimen.x >= 0 and bar().dimen.x + bar().dimen.w <= 600 and bar().dimen.y + bar().dimen.h <= 800, "dentro da tela")
    pass(5); T.eq(#sent, 0, "ainda não foi para o servidor")
    tapBar("fn")
    T.ok(not bar() and #Queue.list(plug) == 0 and names() == "Pagar a luz,Regar", "Desfazer: tudo como antes")
    pass(30); T.eq(#sent, 0, "e nada é enviado")
end
Panels.taskDone(plug, luz, "a")
tapBar(); T.ok(not bar() and #Queue.list(plug) == 1, "tocar no texto só fecha a faixa")
pass(4); T.eq(#sent, 0, "o envio espera o prazo")
plug:flushMindwtrQueue(); T.eq(#sent, 0, "a atualização automática também espera")
pass(20); T.ok(#sent == 1 and #Queue.list(plug) == 0, "passou: vai, e sai da fila")
sent = {}
Panels.taskDone(plug, luz, "a"); pass(21); T.ok(not bar(), "a faixa some sozinha antes do envio")
pass(9); T.eq(#sent, 1, "e a tarefa vai")
sent = {}
Panels.taskDone(plug, luz, "a")
local passed
local real_event = package.loaded["ui/event"]
package.loaded["ui/event"] = { new = function(_, _, ev) return ev end }
UIManager.handleInputEvent = function(_, ev) passed = ev end
bar():onGesture({ ges = "tap", pos = { x = 300, y = 100 } })
UIManager.handleInputEvent, package.loaded["ui/event"] = keep.input, real_event
T.ok(passed and passed.pos.y == 100 and not bar(), "tocar fora fecha e o toque segue para a tela de baixo")
plug:setSetting("mindwtr_queue", nil)

T.suite("7.22: a fila")
Panels.taskDone(plug, luz, "a"); Panels.taskDone(plug, { title = "Regar", order = 2 }, "b")
T.eq(#Queue.list(plug), 2, "duas seguidas: a segunda faixa troca a primeira")
tapBar("fn"); T.ok(#Queue.list(plug) == 1 and names() == "Regar", "e só a última é desfeita")
online = false; pass(30); T.ok(#sent == 0 and #Queue.list(plug) == 1, "sem Wi-Fi: espera")
local n = 0; for _ in pairs(due) do n = n + 1 end
T.eq(n, 0, "sem ficar tentando")
online = true; plug:sendLeftover(); pass(10); T.ok(#sent == 1 and #Queue.list(plug) == 0, "ao acordar com Wi-Fi: vai")
sent = {}
Panels.taskDone(plug, luz, "a"); Dashboard._suspended = true; pass(30)
T.eq(#sent, 0, "bloqueado: nada de rede"); Dashboard._suspended = nil
n = 0; for _ in pairs(due) do n = n + 1 end; T.eq(n, 0, "nem nova tentativa")
T.eq(names(), "Regar", "antes de baixar de novo")
put("ba"); T.eq(names(), "Regar", "a lista mudou de ordem: a tarefa certa continua fora")
T.eq(Panels.doneAction(plug, { title = "Pagar a luz", order = 1 }), nil, "noutra ordem: nunca conclui a tarefa errada")
put("ab"); clock = clock - 7200; T.eq(#Queue.ready(plug), 1, "relógio atrasado: não espera para sempre")
local pr = Panels.showProject(plug, { title = "Casa" }); T.eq(pr.subtitle, "1 de 2 feitas", "o projeto já conta a tarefa")
UIManager:close(pr); clock = clock + 7200
Mindwtr.writeMany = function() return nil, "HTTP 500" end
Panels.sendQueue(plug); T.eq(#Queue.list(plug), 1, "erro do servidor: fica na fila")
Mindwtr.writeMany = function() error("quebrou") end
Panels._sending = nil; Panels.sendQueue(plug); T.ok(#Queue.list(plug) == 1 and not Panels._sending, "erro no envio: também")
plug:setSetting("mindwtr_queue", nil); stack[1] = nil; for i = #stack, 1, -1 do stack[i] = nil end

T.suite("7.22: desfazer no TaskNotes")
local cofre, rel = root .. "/cofre", "TaskNotes/Tasks/Livros.md"
local text = "---\ntitle: Livros\nstatus: open\ntags:\n  - task\n---\ncorpo\n"
local function note(s)
    local f = assert(io.open(cofre .. "/" .. rel, s and "wb" or "rb"))
    if s then f:write(s); f:close() return end
    local d = f:read("*a"); f:close(); return d
end
note(text); plug:setSetting("obsidian_vault", cofre)
T.ok(Panels.taskNoteDone(plug, cofre, { rel = rel, title = "Livros" }) and note():find("status: done", 1, true), "feita na nota")
tapBar("fn"); T.eq(note(), text, "desfeita: o texto de antes, igual")
Panels.taskNoteDone(plug, cofre, { rel = rel, title = "Livros" })
note(note() .. "mais uma linha\n"); tapBar("fn")
T.ok(note():find("status: done", 1, true) and note():find("mais uma linha", 1, true), "a nota mudou depois: não apaga nada")
for i = #stack, 1, -1 do stack[i] = nil end
plug:setSetting("obsidian_vault", keep.vault)

T.suite("7.22: relógio de mesa: a faixa e os avisos")
Stand.StandScreen.weatherText = function() return "24° · Nublado" end
plug.standEvents = function()
    return { { start = base - 600, finish = base + 1800, summary = "Reunião" }, { start = base + 3 * 3600, summary = "Dentista" },
        { start = base + 19 * 3600, summary = "Café" } }
end
Data.todayTasks = function()
    local out = {}
    for i, t in ipairs(Mindwtr.load(root)) do
        if not t.gone then out[#out + 1] = { title = t.title, order = i, focused = t.focused, status = t.status } end
    end
    return out
end
local st
local function open(o)
    for _, k in ipairs({ "style", "angle", "layout", "day", "night", "minimal", "next", "dark" }) do plug:setSetting("stand_" .. k, o[k]) end
    clock = base; plug:setSetting("mindwtr_queue", nil); put("ab"); st = plug:openStand(); return st
end
local function words()
    local acc = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if type(x.text) == "string" then acc[#acc + 1] = x.text end
        for _, k in ipairs(x) do walk(k) end
    end
    walk(st[1]); return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local bb = { paintRect = function() end, paintRoundedRect = function() end, paintBorder = function() end }
local function tap(x, y)
    if st:angle() == 90 then x, y = y, st.view_w - 1 - x elseif st:angle() == 270 then x, y = st.view_h - 1 - y, x end
    st:onTapStand(nil, { pos = { x = x, y = y } })
end
for _, a in ipairs({ 0, 90, 270 }) do
    open{ angle = a, day = true }
    T.ok(has("Café") and has("Reunião") and has("Dentista"), a .. ": os três compromissos, com o de amanhã")
    Panels.taskDone(plug, luz, "a")
    T.ok(st.notice and not bar() and not has("Pagar a luz"), a .. ": a faixa é do relógio")
    pcall(Undo.paintClock, st, bb, 0, 0)
    local b, h = st.notice.box, st.notice.hit
    T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= st.view_w and b.y + b.h <= st.view_h and h.h >= 54, a .. ": cabe na tela dele")
    tap(h.x + 10, h.y + 20)
    T.ok(not st.notice and has("Pagar a luz") and #Queue.list(plug) == 0, a .. ": Desfazer traz a tarefa de volta")
    Panels.taskDone(plug, luz, "a"); pass(21); T.ok(not st.notice, a .. ": some sozinha")
    Popup.brief("Não deu para marcar", 4)
    T.eq(st.notice ~= nil, a ~= 0, a .. ": em paisagem, o aviso sai na posição do relógio")
    st:onClose(); T.eq(Stand.active, nil, "fechado: os avisos voltam ao normal")
    for f in pairs(due) do due[f] = nil end
end

T.suite("7.22: a tarefa do foco na pausa")
for _, a in ipairs({ 0, 90 }) do
    open{ angle = a }; Focus.start(st, require("repouso_standday").pickTasks(st, clock, 30)[1]); st:changed(); T.ok(has("Pagar a luz") and not has("Feita ✓"), a .. ": no foco, sem o botão")
    clock = clock + 25 * 60; st:onTick(); Focus.unblink(st); st:changed()
    T.ok(st.focus.step == "pause" and has("Pagar a luz") and has("Feita ✓"), a .. ": na pausa, Feita ✓")
    local fn; for _, h in ipairs(st._hits) do fn = h.item.fn or fn end
    fn(); T.ok(not has("Feita ✓") and Queue.pending(plug, "a") == "complete", a .. ": feita, o botão sai")
    st.notice.fn(); T.ok(has("Feita ✓") and has("Pagar a luz") and #Queue.list(plug) == 0, a .. ": desfeita, ele volta")
    clock = clock + 300; st:onTick(); Focus.unblink(st)
    local rows = Focus.cardRows(st)
    T.ok(st.menu and rows[3][2].text == "Feita ✓", a .. ": e no cartão do fim da pausa")
    local box = st:menuLayout(); T.ok(box.y >= 0 and box.y + box.h <= st.view_h, a .. ": o cartão cabe")
    rows[3][2].fn(); local r3 = Focus.cardRows(st)[3]
    T.ok(not (r3[2] and r3[2].text == "Feita ✓") and not st.focus.task, a .. ": feita no cartão")
    Focus.start(st); T.eq(st.focus.last, nil, a .. ": o foco seguinte começa limpo")
    st:onCloseWidget(); for f in pairs(due) do due[f] = nil end
end

T.suite("7.22: clima em paisagem com letra grande")
Weather.load = function()
    local w = { fetched_at = base, current = { temp = 24, feels = 26, humidity = 78, wind = 12, code = 2 }, hourly = {}, daily = {} }
    for i = 0, 40 do w.hourly[#w.hourly + 1] = { time = base - 1820 + i * 3600, temp = 20 + i % 5, code = i < 4 and 80 or 2, pop = i < 4 and 70 or 20 } end
    for i = 0, 6 do
        w.daily[#w.daily + 1] = { date = base + i * 86400, tmax = 27, tmin = 19, code = 2, pop = 70, rain_mm = 4, uv = 9,
            sunrise = base + i * 86400 - 30000, sunset = base + i * 86400 + 14000 }
    end
    return w
end
local Style = require("repouso_style")
for _, size in ipairs({ "small", "medium", "large" }) do
    Style.setScale(size); local before = Style.scale()
    open{ angle = 90 }; st.page = { kind = "weather", offset = 0, at = 0 }; st:changed()
    local w = words():gsub("|", "")
    T.ok(w:find("PRÓXIMAS 24 HORAS", 1, true) < w:find("PRÓXIMOS DIAS", 1, true), size .. ": o gráfico embaixo das horas")
    T.eq(Style.scale(), before, size .. ": a letra escolhida continua"); st:onCloseWidget()
end
Style.setScale(nil)

T.suite("7.22: arquivos que faltam")
local Updater = require("repouso_updater")
local dir = root .. "/plug"
os.execute("mkdir -p '" .. dir .. "/icons'")
for f, s in pairs({ ["_meta.lua"] = 'return { version = "9.9" }', ["main.lua"] = "return 1", ["icons/a.svg"] = "<svg/>" }) do
    local h = io.open(dir .. "/" .. f, "wb"); h:write(s); h:close()
end
local lfs = require("libs/libkoreader-lfs")
local ver, tree = "9.9", '{"tree":[' .. '{"type":"blob","path":"_meta.lua"},{"type":"blob","path":"main.lua"},'
    .. '{"type":"blob","path":"icons/a.svg"},{"type":"blob","path":"tests/x.lua"},'
    .. '{"type":"blob","path":"bookshelf_modules/repouso_today.lua"}]}'
local http = { decodeJSON = require("repouso_tasknotes").jsonDecode, get = function(url)
    if url:find("/commits/", 1, true) then return ("a"):rep(40) end
    if url:find("/git/trees/", 1, true) then return tree end
    return 'return { version = "' .. ver .. '" }'
end }
T.eq(table.concat(Updater.missing(http, dir, lfs) or {}, ","), "bookshelf_modules/repouso_today.lua", "acha o cartão que falta")
os.execute("mkdir -p '" .. dir .. "/bookshelf_modules'; touch '" .. dir .. "/bookshelf_modules/repouso_today.lua'")
T.eq(#Updater.missing(http, dir, lfs), 0, "completo: nada a dizer")
ver = "10.0"; T.eq(Updater.missing(http, dir, lfs), nil, "há versão nova: a atualização cuida disso")
T.eq(Updater.missing({ get = function() return nil, "sem rede" end }, dir, lfs), nil, "sem rede: não diz nada")

os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty, UIManager.close = keep.sched, keep.un, keep.dirty, keep.close
UIManager.nextTick, UIManager._window_stack, UIManager.show = keep.tick, keep.stack, keep.show
Panels.isOnline, Mindwtr.writeMany, Weather.load, Data.todayTasks = keep.online, keep.many, keep.wload, keep.today
Stand.StandScreen.weatherText = keep.weather
plug:setSetting("mindwtr_queue", nil); plug:setSetting("bg_downloads", nil)
S.shown = {}
os.execute("rm -rf '" .. root .. "'")
