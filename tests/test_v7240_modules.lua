-- 7.24: modules (Bookshelf cards) and actions.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Font = require("ui/font")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
Dashboard.current = plug
local base = TESTDIR .. "/modulos724"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/.cache' '" .. base .. "/maos'")
plug.icsDir = function() return base end
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
local D, Cards, Shelf = require("repouso_cards_data"), require("repouso_cards"), require("repouso_bookshelf")
local Weather, MW, TN, Panels = require("repouso_weather"), require("repouso_mindwtr"), require("repouso_tasknotes"), require("repouso_panels")
local now = os.time()
local keep = { up = require("repouso_calendarstore").upcoming, wl = Weather.load, ml = MW.load, ms = MW.select, ps = TN.pageSel,
    show = UIManager.show, next = UIManager.nextTick, urls = plug.calendarUrls }
local events, wx, sel, src, mindwtr_reads = {}, nil, nil, "mindwtr", 0
require("repouso_calendarstore").upcoming = function() return events end
plug.calendarUrls = function() return { "x" }, {} end
plug.filterCalendars = function(_, e) return e end
plug.dropSyncedEvents = function(_, e) return e end
plug.sectionEnabled = function() return true end
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return src end
Weather.load = function() return Weather.fresh(wx) end
MW.load = function() mindwtr_reads = mindwtr_reads + 1; return {} end
MW.select = function() return sel end
local function reset() D.reset(); Shelf._reset() end
local SPEC = {}
for _, k in ipairs(D.ORDER) do SPEC[k] = assert(loadfile("bookshelf_modules/repouso_" .. k .. ".lua"))("bookshelf_modules") end
local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end
local function draw(k, w, h)
    reset()
    return table.concat(texts(SPEC[k].render({ width = w, height = h, scale = 100, config = { get = function() end } })), "|")
end
local function noon(d) local t = os.date("*t", now + d * 86400); return os.time{ year = t.year, month = t.month, day = t.day, hour = 12 } end
local function forecast(age)
    local w = { fetched_at = now - age, current = { temp = 24.4, code = 2, feels = 30 }, hourly = {}, daily = {} }
    local from = now - age
    for i = 0, 23 do w.hourly[i + 1] = { time = math.floor(from / 3600) * 3600 + i * 3600, temp = 10 + i, code = 61 } end
    for i = 0, 6 do w.daily[i + 1] = { date = noon(0) - age + i * 86400, code = 3, tmax = 27, tmin = 18, pop = i == 0 and 0 or 80 } end
    return w
end
local function fill()
    events = { { start = now + 600, finish = now + 1200, summary = "Reunião" }, { start = now + 1800, summary = "Dentista" } }
    sel = { focus = { { title = "Devolver os livros" } }, today = {}, next = { { title = "Café" } } }
    wx = forecast(0)
    plug:setSetting("countdown_list", { { date = os.date("%Y-%m-%d", now + 8 * 86400), title = "Viagem para o litoral com toda a família" },
        { date = os.date("%Y-%m-%d", now + 20 * 86400), title = "Férias" } })
end
plug:setSetting("auto_refresh_hours", 0)

T.suite("7.24: célula baixa")
fill()
for _, w in ipairs({ 260, 165 }) do
    local t = draw("today", w, 70)
    -- near midnight the event of the test is already tomorrow's
    local today = os.date("%d", now) == os.date("%d", events[1].start)
    T.ok(t:find("24°", 1, true) and (not today or t:find("Reunião", 1, true)), "Repouso: a temperatura e o primeiro compromisso (" .. w .. ")")
    t = draw("dates", w, 70)
    T.ok(t:find("8 dias", 1, true) and t:find("Viagem", 1, true) and t:find("Férias", 1, true), "datas: os dias, e a seguinte (" .. w .. ")")
end
T.eq(draw("dates", 540, 26):sub(1, 6), "8 dias", "numa linha, os dias antes do nome")
events[2].start = now + 86400 * 2
local t = draw("agenda", 260, 170)
local at_day, at_ev = t:find("Reunião", 1, true), t:find("Dentista", 1, true)
T.ok(not at_ev or select(2, t:sub(at_day, at_ev):gsub("|", "")) >= 3, "agenda: outro dia nunca sem o rótulo dele")
T.ok(not draw("today", 66, 170):find(os.date("%d", now):gsub("^0", "") .. "|24°", 1, true), "mínimo: o dia da semana separa o dia da temperatura")
events = { { start = now + 600, summary = "Desproporcionalmente" } }
if os.date("%d", now) == os.date("%d", now + 600) then
    T.ok(draw("agenda", 66, 80):find("|Desproporcionalmente", 1, true), "7.33: mínimo: o começo do título, no lugar de Hoje")
end

T.suite("7.24: o tempo de agora, na mesma regra em todas as telas")
fill()
T.ok(Weather.fresh(wx, now) == wx, "novo: como veio")
plug:setSetting("auto_refresh_hours", 6)
T.eq(plug:staleLimit(), 12 * 3600, "a regra do aviso de dados velhos")
wx = forecast(8 * 3600); T.eq(Weather.fresh(wx, now).current.temp, 24.4, "dentro dela, o que foi medido")
plug:setSetting("auto_refresh_hours", 0)
local f = Weather.fresh(wx, now)
T.ok(f.current.temp ~= 24.4 and f.current.code == 61 and f.current.feels == nil and f.fetched_at == wx.fetched_at, "velho: a previsão desta hora")
T.ok(Weather.fresh(wx, now) == f and wx.current.temp == 24.4, "o mesmo objeto na mesma hora; o original não muda")
plug:setSetting("auto_refresh_hours", 24)
T.eq(Weather.fresh(forecast(30 * 3600), now).current.temp, nil, "nunca passa de um dia")
plug:setSetting("auto_refresh_hours", 0)
wx = forecast(3 * 86400); f = Weather.fresh(wx, now)
T.ok(f.current.temp == nil and f.current.range == "27° / 18°", "sem a hora: a máxima e a mínima de hoje")
t = draw("weather", 540, 170)
T.ok(not t:find("Agora", 1, true) and not t:find("24°", 1, true) and t:find("27°", 1, true), "cartão: só os dias")
T.ok(not draw("today", 540, 170):find("24°", 1, true), "cartão Repouso: sem a de antes")
local V = require("repouso_view")
T.eq(V.weatherParts({ weather = f, now = now }).temp, "27° / 18°", "tela de descanso: a máxima e a mínima")
T.ok(table.concat(texts(Panels.weatherContent(plug, 500, Panels.colors and Panels.colors(plug) or { text = 0, muted = 1, line = 2, bg = 3 }, f)), "|")
    :find("27° / 18°", 1, true), "janela do clima: também")
local narrow, why
for _, tw in ipairs({ 180, 240, 400 }) do
    local ctx = plug:buildContext("standby"); ctx.weather, ctx.now = f, now
    local okb, w = pcall(function() return V._buildWeatherPanel(ctx, tw) end)
    if not okb then why = w end
    narrow = narrow ~= false and okb and w ~= nil and w:getSize().w <= tw
end
T.ok(narrow, "no painel: a máxima e a mínima cabem na coluna " .. tostring(why or ""))
wx = forecast(12 * 86400)
T.eq(Weather.fresh(wx, now), nil, "sem o dia de hoje: nenhuma previsão")
T.ok(not draw("weather", 540, 170):find("24°", 1, true), "cartão: e nenhum valor velho")
T.eq(Weather.fresh(nil), nil, "sem dados")
for _, bad in ipairs({ { fetched_at = 1 }, { fetched_at = 1, hourly = {}, daily = { {} } } }) do T.ok(pcall(Weather.fresh, bad, now), "dados estragados") end
fill(); t = draw("weather", 260, 230)
T.ok(not t:find("|0%", 1, true) and t:find("80%", 1, true), "a chance de chuva de 0% não aparece")

T.suite("7.24: tarefas da fonte escolhida")
fill(); src = "tasknotes"; mindwtr_reads = 0
TN.pageSel = function() return { source = "tasknotes", focus = {}, today = { { title = "Nota de hoje", tasknote = {} } }, next = {},
    later = { { title = "Nota de depois", tasknote = {} } } } end
t = draw("today", 540, 170)
T.ok(t:find("Nota de hoje", 1, true) and not t:find("Devolver", 1, true), "cartão Repouso: as do TaskNotes")
T.ok(draw("tasks", 260, 170):find("Nota de depois", 1, true), "cartão Tarefas: também as próximas")
local calls = {}
local pn = { showTasks = Panels.showTasks, newTask = Panels.newTask, newTaskNote = Panels.newTaskNote }
for k in pairs(pn) do Panels[k] = function() calls[#calls + 1] = k end end
plug.showStandby = function(_, _, page) calls[#calls + 1] = "painel:" .. tostring(page) end
local shown = {}
UIManager.show = function(_, w) shown[#shown + 1] = w end
local SUI = require("repouso_simpleui")
local function run(id) for _, a in ipairs(SUI.ACTIONS) do if a.id == id then a.run(plug) end end end
local function all()
    calls, shown = {}, {}
    plug:onShowRepousoTasks(); plug:onRepousoNewTask(); run("repouso_tasks"); run("repouso_new_task")
    plug:runAction({ tasks = true }); plug:runAction({ new_task = true })
    return table.concat(calls, " ")
end
T.eq(all(), "painel:tasks newTaskNote painel:tasks newTaskNote painel:tasks newTaskNote", "TaskNotes: gestos, SimpleUI e toques")
T.eq(mindwtr_reads, 0, "nada do Mindwtr foi lido")
src = "mindwtr"
T.eq(all(), "showTasks newTask showTasks newTask showTasks newTask", "Mindwtr: as janelas dele")
src = nil
T.eq(all(), "showTasks showTasks showTasks showTasks showTasks showTasks", "7.26: nenhuma: a janela com os botões que ligam uma")
mindwtr_reads = 0; T.ok(not draw("today", 540, 170):find("Devolver", 1, true) and mindwtr_reads == 0, "nenhuma: o cartão não lê o Mindwtr")
src = "mindwtr"
for k, fn in pairs(pn) do Panels[k] = fn end

T.suite("7.24: Repouso: notas")
calls = {}; T.eq(plug:onShowRepousoNotes(), true, "atendida"); T.eq(calls[1], "painel:notes", "abre o painel na página")
local went; plug.standby_screen = { goPage = function(_, p) went = p end }
plug:onShowRepousoNotes(); T.ok(went == "notes" and #calls == 1, "com o painel aberto, vai até ela"); plug.standby_screen = nil

T.suite("7.24: os nomes das ações")
local Disp, I18n = require("dispatcher"), require("repouso_i18n")
local reg0, lang0 = Disp.registerAction, I18n.lang
local function actions() local a = {}; Disp.registerAction = function(_, k, v) a[k] = v end; plug:onDispatcherRegisterActions(); Disp.registerAction = reg0; return a end
local seen, n = {}, 0
for k, a in pairs(actions()) do
    n = n + 1
    T.ok(a.title:find("^Repouso: %S") and not seen[a.title] and type(plug["on" .. a.event]) == "function", k .. ": nome próprio e quem atende")
    seen[a.title] = true
end
T.eq(n, 14, "catorze ações")
T.ok(seen["Repouso: tarefas"] and seen["Repouso: nova tarefa"] and seen["Repouso: atualizar tudo"] and seen["Repouso: notas"], "sem a fonte no nome")
for _, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l); local a = actions()
    T.ok(a.repouso_tasks.title ~= "Repouso: tarefas" and a.repouso_notes and a.repouso_refresh.title ~= "Repouso: atualizar tudo", l .. ": traduzidas")
end
I18n.setLanguage(lang0)
local sw, err0 = plug.showCurrentBook, Dashboard.showReadingWeek
plug.showCurrentBook = function() error("teste") end; shown = {}
T.ok(pcall(plug.onShowRepousoBook, plug) and #shown > 0, "um erro numa ação vira aviso"); plug.showCurrentBook = sw
T.eq(err0, nil, "")

T.suite("7.24: os cartões em dia")
fill()
local function sig(k) reset(); return D.signature(plug, k) end
local function changes(k, fn, what) local a = sig(k); T.eq(sig(k), a, k .. ": igual sem mudança"); fn(); T.ok(sig(k) ~= a, k .. ": " .. what) end
changes("dates", function() plug:setSetting("countdown_list", nil) end, "a lista de datas")
changes("tasks", function() sel.focus[1].overdue = true end, "ficou atrasada")
changes("tasks", function() sel.focus[1].due_text = "24/12" end, "o prazo")
changes("agenda", function() events[1].finish = now + 5000 end, "a hora de acabar")
changes("agenda", function() events[1].location = "Sala 3" end, "o lugar")
local read = {} for i = 1, 300 do read[i] = "k" .. i end
plug:setSetting("news_read", read)
changes("news", function() local r = { unpack(read, 2) }; r[300] = "nova"; plug:setSetting("news_read", r) end, "uma lida, com a lista cheia")
changes("news", function() plug:setSetting("news_groups", { "Outro" }) end, "os grupos")
local poked, poke0 = 0, Cards.poke
Cards.poke = function() poked = poked + 1 end; UIManager.nextTick = function(_, fn) fn() end
plug:refreshPanel(); T.eq(poked, 1, "fechou o caderno, sem o painel: os cartões são conferidos")
plug.standby_screen = { render = function() end }; plug:refreshPanel(); T.eq(poked, 1, "com o painel aberto, ele avisa ao fechar")
plug.standby_screen = nil; Cards.poke = poke0; Cards.touched = nil

UIManager.show, UIManager.nextTick = keep.show, keep.next
require("repouso_calendarstore").upcoming, Weather.load, MW.load, MW.select, TN.pageSel = keep.up, keep.wl, keep.ml, keep.ms, keep.ps
T.ok(#S.late_inserts == 0, "nenhum grupo aumentado depois da medida")

T.suite("7.24: uma fonte de tarefas em todas as telas")
do
    local lfs, Safe, TaskNotes = require("libs/libkoreader-lfs"), require("repouso_safe"), TN
    local p2 = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
    Dashboard.current = p2
    local dir, vault = base .. "/fonte", base .. "/cofre"
    os.execute("mkdir -p '" .. dir .. "/.cache' '" .. vault .. "/TaskNotes/Tasks'")
    local function put(path, s) local fh = assert(io.open(path, "wb")); fh:write(s); fh:close() end
    local function iso(d) return os.date("%Y-%m-%d", noon(d)) end
    local function tnote(name, due) put(vault .. "/TaskNotes/Tasks/" .. name .. ".md",
        "---\ntitle: " .. name .. "\nstatus: open\n" .. (due and "due: " .. due .. "\n" or "") .. "tags:\n  - task\n---\ntexto\n") end
    tnote("Nota de hoje", iso(0)); tnote("Nota de amanha", iso(1)); tnote("Nota atrasada", iso(-2)); tnote("Nota solta")
    local mine = { { id = "a", title = "Do Mindwtr hoje", status = "next", due = iso(0) },
        { id = "b", title = "Do Mindwtr amanha", status = "next", due = iso(1) } }
    p2.icsDir = function() return dir end
    p2.mindwtrConfigured = function() return true end
    p2.calendarUrls = function() return { "x" }, {} end
    p2.filterCalendars = function(_, e) return e end
    local reads, load0 = 0, MW.load
    MW.load = function() reads = reads + 1; return mine, now end
    require("repouso_calendarstore").upcoming = function() return {
        { start = noon(1), finish = noon(1) + 60, summary = "Aula" },
        { start = noon(1), finish = noon(1) + 60, summary = "Nota de amanha" },
        { start = noon(1), finish = noon(1) + 60, summary = "Do Mindwtr amanha" } } end
    for _, k in ipairs({ "show_agenda", "show_today_line", "mindwtr_in_agenda", "mindwtr_today_line", "side_tasks" }) do p2:setSetting(k, true) end
    for _, m in ipairs({ "standby", "screensaver" }) do for _, k in ipairs({ "agenda", "tasks" }) do p2:setHiddenIn(m, k, false) end end
    p2:setSetting("lock_side_tasks", nil); p2:setSetting("obsidian_vault", vault)
    local function names(list)
        local out = {}
        for _, it in ipairs(list or {}) do out[#out + 1] = it.title or it.summary end
        return table.concat(out, "|")
    end
    local function everywhere()
        D.reset(); Shelf._reset()
        local rows = {}
        for _, m in ipairs({ "standby", "screensaver" }) do
            local c = p2:buildContext(m)
            rows[#rows + 1] = m .. " " .. names(c.side_tasks) .. "|" .. names(c.events) .. "|" .. tostring(c.tasks_line)
        end
        local c = { now = now }; p2:pageData(c, "tasks", now)
        rows[#rows + 1] = "pagina " .. names(c.task_list and c.task_list.today)
        c = {}; p2:pageData(c, "week", now); rows[#rows + 1] = "semana " .. names(c.events)
        rows[#rows + 1] = "relogio " .. names(p2:standEvents(now))
        rows[#rows + 1] = "cartoes " .. names(D.todayTasks(p2, now)) .. "|" .. names(D.allTasks(p2, now))
        rows[#rows + 1] = "dia " .. names((Panels.dayTasks(p2, noon(1) - 43200, {})))
        return rows
    end
    p2:setSetting("tasks_source", "tasknotes"); reads = 0
    for _, s in ipairs(everywhere()) do
        T.ok(s:find("Nota ", 1, true) and not s:find("Mindwtr hoje", 1, true), "TaskNotes: " .. s)
    end
    T.eq(reads, 0, "TaskNotes: nada do Mindwtr foi lido")
    local ctx = p2:buildContext("standby")
    T.ok(ctx.tasks_line:find("2 tarefas", 1, true) and ctx.tasks_line:find("1 atrasada", 1, true), "o resumo conta as de hoje e as atrasadas")
    p2:setHiddenIn("standby", "plugins", false); require("repouso_plugins").invalidate()
    T.ok(not tostring(p2:buildContext("standby").plugins_line):find("TaskNotes:", 1, true), "e não se repetem em Dos seus plugins")
    p2:setHiddenIn("standby", "tasks", true)
    T.ok(tostring(p2:buildContext("standby").plugins_line):find("TaskNotes: 2", 1, true), "com a seção Tarefas escondida, a linha dos plugins continua")
    p2:setHiddenIn("standby", "tasks", false)
    local times, ev = 0, nil
    for _, e in ipairs(ctx.events) do if e.summary == "Nota de amanha" then times = times + 1; ev = e end end
    T.ok(times == 1 and ev.is_task and ev.task.tasknote, "a mesma do calendário não se repete: fica a tarefa")
    T.ok(names(ctx.events):find("Do Mindwtr amanha", 1, true), "o evento do calendário com nome de outra fonte continua")
    -- tap and complete: in the note
    local opened, tn0, td0, mw0 = {}, Panels.showTaskNote, Panels.taskNoteDone, Panels.taskDone
    Panels.showTaskNote = function(_, nt, back) opened[#opened + 1] = nt.rel .. ":" .. type(back) end
    Panels.showEvent(p2, ev); Panels.showEvent(p2, ev, { callback = function() end }); p2:runAction({ task = ctx.side_tasks[1] })
    T.eq(table.concat(opened, " "), "TaskNotes/Tasks/Nota de amanha.md:boolean TaskNotes/Tasks/Nota de amanha.md:function TaskNotes/Tasks/Nota atrasada.md:boolean",
        "agenda e página Hoje abrem a nota")
    local saved = {}
    Panels.taskNoteDone = function(_, v, nt) saved[#saved + 1] = v .. "/" .. nt.rel; return true end
    Panels.taskDone = function() saved[#saved + 1] = "mindwtr" end
    for _, it in ipairs(D.todayTasks(p2, now)) do Panels.doneAction(p2, it)() end
    T.ok(#saved == 2 and not table.concat(saved):find("mindwtr", 1, true), "Pomodoro: Feita grava na nota")
    Panels.showTaskNote, Panels.taskNoteDone, Panels.taskDone = tn0, td0, mw0

    -- lock: memory only
    local function counted(fn)
        local a0, d0, o0, c = lfs.attributes, lfs.dir, io.open, 0
        local function in_vault(path) if tostring(path):find(vault, 1, true) then c = c + 1 end end
        lfs.attributes = function(path, ...) in_vault(path); return a0(path, ...) end
        lfs.dir = function(path, ...) in_vault(path); return d0(path, ...) end
        io.open = function(path, ...) in_vault(path); return o0(path, ...) end -- luacheck: ignore
        Safe.locking = true
        local ok, res = pcall(fn)
        Safe.locking = false
        lfs.attributes, lfs.dir, io.open = a0, d0, o0 -- luacheck: ignore
        return c, ok and res or nil, ok or res
    end
    for _, how in ipairs({ "tasknotes", "auto" }) do
        p2:setSetting("tasks_source", how == "tasknotes" and how or nil)
        p2:buildContext("screensaver"); reads = 0
        local c, res, err = counted(function() return p2:buildContext("screensaver") end)
        T.ok(res and names(res.side_tasks):find("Nota de hoje", 1, true) and names(res.events):find("Nota de amanha", 1, true),
            how .. ": bloqueio com as do TaskNotes " .. tostring(err))
        T.eq(c + reads, 0, how .. ": sem olhar o cofre nem o Mindwtr")
    end
    p2:setSetting("tasks_source", "tasknotes")
    local okd, undo = TaskNotes.complete(vault, "TaskNotes/Tasks/Nota de hoje.md", now)
    local _, res = counted(function() return p2:buildContext("screensaver") end)
    T.ok(okd and not names(res.side_tasks):find("Nota de hoje", 1, true), "feita agora: já não está no bloqueio")
    T.ok(undo(), "desfeita"); _, res = counted(function() return p2:buildContext("screensaver") end)
    T.ok(names(res.side_tasks):find("Nota de hoje", 1, true), "desfeita: volta")
    TaskNotes.invalidate(); reads = 0
    local c, first = counted(function() return p2:buildContext("screensaver") end)
    T.ok(first and first.side_tasks == nil and c == 0 and reads == 0, "sem nada na memória: sem tarefas, sem ler, sem erro")
    local scans, dir0 = 0, lfs.dir
    lfs.dir = function(path, ...) if tostring(path):find(vault, 1, true) then scans = scans + 1 end return dir0(path, ...) end
    p2:buildContext("standby"); lfs.dir = dir0
    T.eq(scans, 1, "o painel olha a pasta uma vez só")
    T.ok(not pcall(TaskNotes.once, error, "x") and #TaskNotes.tasks(vault) == 4, "um erro no meio não prende a lista")
    tnote("Nota nova", iso(0)); T.eq(#TaskNotes.tasks(vault), 5, "e a nota nova aparece")

    -- Mindwtr only: as before; none: nothing
    p2:setSetting("tasks_source", "mindwtr")
    for _, s in ipairs(everywhere()) do T.ok(s:find("Do Mindwtr", 1, true) and not s:find("Nota de hoje", 1, true), "Mindwtr: " .. s) end
    ctx = p2:buildContext("standby"); times = 0
    for _, e in ipairs(ctx.events) do if e.summary == "Do Mindwtr amanha" then times = times + 1 end end
    T.eq(times, 1, "Mindwtr: a do Google Agenda não se repete")
    p2:setSetting("tasks_source", nil); p2:setSetting("obsidian_vault", nil)
    T.eq(p2:tasksSource(), "mindwtr", "sem cofre: o Mindwtr")
    p2.mindwtrConfigured = function() return false end; reads = 0
    T.eq(p2:tasksSource(), nil, "nenhuma fonte"); ctx = p2:buildContext("standby")
    T.ok(ctx.side_tasks == nil and ctx.tasks_line == nil and reads == 0, "nenhuma fonte: nada, sem ler")
    MW.load = load0
end
require("repouso_calendarstore").upcoming = keep.up
