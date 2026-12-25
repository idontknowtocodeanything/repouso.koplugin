-- 7.26: "mais N ›" abre a janela no primeiro item que não coube; a janela
-- Tarefas com os sinais da página; Mais sem Fechar; janelas deitadas na largura
-- do painel; janelas sem configuração com o botão que resolve.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local V, Panels, Popup = require("repouso_view"), require("repouso_panels"), require("repouso_popup")
local I18n, M = require("repouso_i18n"), require("repouso_mindwtr")
local UIManager = require("ui/uimanager")
I18n.setLanguage("pt")
local KEYS = { "tasks_source", "obsidian_vault", "weather_lat", "weather_city", "show_weather", "ics_dir", "mindwtr_url" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7260m"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local real = { between = plug.eventsBetween, conf = plug.mindwtrConfigured, src = plug.tasksSource, load = M.load,
    select = M.select, more = M.selectMore, setup = plug.runSetup, show = UIManager.show, close = UIManager.close,
    pending = Panels.pendingInbox }
local shown
UIManager.show = function(_, w) shown = w end
UIManager.close = function() end

local function texts(w, out, seen)
    out, seen = out or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return out end
    seen[w] = true
    if type(w.text) == "string" then out[#out + 1] = w.text end
    for _, c in ipairs(w) do texts(c, out, seen) end
    return out
end
local function all(w) return "|" .. table.concat(texts(w), "|") .. "|" end
local function more(view, key)
    for _, h in ipairs(view.repouso_hits or {}) do
        if h.action and h.action[key] and all(h):find("|mais %d+ .- ›|") then return h.action, tonumber(all(h):match("mais (%d+)")) end
    end
end
local function labels(p)
    local out = {}
    for _, row in ipairs(Popup.buttonRows(p.buttons)) do for _, b in ipairs(row) do out[#out + 1] = b.text end end
    return table.concat(out, ",")
end

T.suite("7.26: mais N compromissos › abre no primeiro que não coube")
local now = os.time()
local d0 = os.date("*t", now); d0.hour, d0.min, d0.sec, d0.isdst = 12, 0, 0, nil
local evs = {}
for d = 1, 7 do for i = 1, 4 do
    local t = os.time{ year = d0.year, month = d0.month, day = d0.day + d, hour = 8 + i, min = 0 }
    evs[#evs + 1] = { start = t, finish = t + 1800, summary = "Dia " .. d .. " item " .. i }
end end
plug.eventsBetween = function() -- cópias: a janela lê a agenda de novo
    local out = {}
    for i, e in ipairs(evs) do out[i] = { start = e.start, finish = e.finish, summary = e.summary } end
    return out
end
local wk = V.build({ mode = "standby", now = now, events = evs, books = {}, page = "week", pages = V.PAGES })
local act, n = more(wk, "week")
T.ok(act and n and n < #evs, "a página cortou a lista")
T.eq(act.first, evs[#evs - n + 1], "a ação leva o primeiro que ficou de fora")
plug:runAction(act)
local pop = shown
T.ok(pop.page > 1, "a janela não repete o que a página já mostrou (página " .. tostring(pop.page) .. ")")
T.ok(all(pop.pages[pop.page]):find(act.first.summary, 1, true) ~= nil, "e o item está nela")
plug:showAgendaPopup()
T.eq(shown.page, 1, "por outro caminho, a primeira página")
plug:showAgendaPopup({ start = 1, summary = "sumiu" })
T.eq(shown.page, 1, "o item sumiu: a primeira página")

T.suite("7.26: mais N tarefas ›, □ e \"hoje\"")
local function sel()
    local s = { focus = {}, today = {}, inbox = {}, next = {}, later = {}, waiting = {}, projects = {} }
    local noon = os.time(d0)
    s.focus[1] = { title = "Em foco", due = noon, order = 1 }
    s.today[1] = { title = "Sem hora", due = noon, order = 2 }
    s.today[2] = { title = "Com hora", due = noon, due_has_time = true, order = 3 }
    s.today[3] = { title = "Passou", due = noon - 86400, overdue = true, order = 4 }
    for i = 1, 24 do s.next[i] = { title = "Próxima " .. i, order = 10 + i } end
    return s
end
local page_sel = sel()
for _, g in ipairs{ page_sel.focus, page_sel.today } do for _, it in ipairs(g) do it.due_text = M.dueLabel(it, now) end end
local tk = V.build({ mode = "standby", now = now, events = {}, books = {}, page = "tasks", pages = V.PAGES, task_list = page_sel })
local tact, tn = more(tk, "tasks")
T.ok(tact and tact.first == page_sel.next[24 - tn + 1], "a ação leva a primeira tarefa que ficou de fora")
local function count(s, x) local c = 0; for _ in s:gmatch(x) do c = c + 1 end; return c end
T.eq(count(all(tk), "|%s*hoje|"), 1, "página: \"hoje\" só no Foco")
T.ok(all(tk):find("hoje 12:00", 1, true) and all(tk):find("atrasada · ", 1, true), "a hora e o atraso ficam")
page_sel.today[1].due_text = "hoje" -- o TaskNotes guarda sem traduzir
I18n.setLanguage("en")
T.eq(count(all(V.build({ mode = "standby", now = now, events = {}, books = {}, page = "tasks", pages = V.PAGES,
    task_list = { focus = {}, today = { page_sel.today[1] }, inbox = {}, next = {}, projects = {} } })), "|%s*hoje|"), 0, "o TaskNotes também")
I18n.setLanguage("pt")

plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return "mindwtr" end
M.load = function() return {}, now end
M.select, M.selectMore = function() return sel() end, function() end
Panels.pendingInbox = function() return {} end
plug:runAction(tact)
local tp = shown
T.ok(tp.page > 1 and all(tp.pages[tp.page]):find("|" .. tact.first.title .. "|", 1, true), "a janela abre na página dela")
plug:openTasks()
T.eq(shown.page, 1, "por outro caminho, a primeira página")
local tt = all(shown.pages[1])
T.ok(count(tt, "|□|") >= 5 and not tt:find("★", 1, true) and not tt:find("|•|", 1, true) and not tt:find("|›|", 1, true), "□ em todas as linhas")
T.eq(count(tt, "|hoje|"), 1, "janela: \"hoje\" só no Foco")
T.ok(tt:find("hoje 12:00", 1, true) and tt:find("atrasada · ", 1, true), "a hora e o atraso ficam")
T.eq(labels(shown), "+ Tarefa,Projetos,Agenda,Atualizar", "os botões de sempre")

T.suite("7.26: aguardando, TaskNotes e o dia")
local pc, cw = V.palette(false), Popup.contentWidth()
local wait = { title = "Resposta", status = "waiting", order = 90 }
local function win(s) local g = {}; for _, it in ipairs(Panels.taskItems(cw, pc, s, now)) do g[#g + 1] = it.widget or it end; return all(g) end
T.eq(count(win({ waiting = { wait } }), "aguardando"), 0, "sob AGUARDANDO, não repete")
I18n.setLanguage("es")
T.ok(win({ list = { wait } }):find("|en espera|", 1, true), "nos outros grupos fica, traduzido")
I18n.setLanguage("pt")
do -- os detalhes de uma tarefa, sem português nas outras línguas
    local d = { contexts = "@rua", tags = "#x", location = "L", priority = "urgent", energy = "low", estimate = "30min",
        assigned = "A", recurrence = "weekly", checklist = { { title = "um", done = true }, { title = "dois" } } }
    local it = { title = "X", focused = true, status = "waiting", due = now - 86400 * 2, overdue = true, start = "2026-01-02", project = "P" }
    local function det(l)
        I18n.setLanguage(l)
        local g = {}
        for _, x in ipairs(Panels.taskDetailItems(cw, pc, it, d, now)) do g[#g + 1] = x.widget or x end
        return all(g)
    end
    local en, es, br = det("en"), det("es"), det("pt")
    for _, s in ipairs{ "★ In focus today", "Status: Waiting", "(overdue)", "Contexts: ", "Place: ", "Priority: urgent", "Energy: low",
        "Estimated time: ", "Assigned to: ", "Repeats: every week", "LIST 1/2" } do T.ok(en:find(s, 1, true), "en: " .. s) end
    for _, s in ipairs{ "Estado: En espera", "Lugar: ", "Energía: poca", "Se repite: todas las semanas" } do T.ok(es:find(s, 1, true), "es: " .. s) end
    T.ok(br:find("Situação: Aguardando", 1, true) and br:find("Repete: toda semana", 1, true) and br:find("LISTA 1/2", 1, true), "pt: como antes")
end
local ts = { focus = {}, today = {}, inbox = {}, next = {}, later = {}, waiting = {}, projects = {}, source = "tasknotes",
    labels = { today = "PARA HOJE", later = "PRÓXIMAS DATAS", waiting = "SEM DATA" } }
ts.today[1] = { title = "Atrasou", due_text = "24/12", overdue = true, order = "a.md", tasknote = { rel = "a.md" } }
ts.today[2] = { title = "É hoje", due_text = "hoje", order = "b.md", tasknote = { rel = "b.md" } }
for i = 1, 24 do ts.later[i] = { title = "Nota " .. i, due_text = "30/12", order = i .. ".md", tasknote = { rel = i .. ".md" } } end
ts.waiting[1] = { title = "Um dia", order = "z.md", tasknote = { rel = "z.md" } }
local rs, op, stn = plug.taskSel, plug.openPage, Panels.showTaskNote
plug.tasksSource, plug.taskSel = function() return "tasknotes" end, function() return ts, "tasknotes" end
local nact = more(V.build({ mode = "standby", now = now, events = {}, books = {}, page = "tasks", pages = V.PAGES, task_list = ts }), "tasks")
local went
plug.openPage = function(_, p) went = p end
shown = nil; plug:runAction(nact)
T.ok(shown and not went and shown.page > 1 and all(shown.pages[shown.page]):find("|" .. nact.first.title .. "|", 1, true), "TaskNotes: abre a lista na primeira que não coube")
local tw = ""
for _, p in ipairs(shown.pages) do tw = tw .. all(p) end
T.ok(tw:find("PRÓXIMAS DATAS", 1, true) and tw:find("SEM DATA", 1, true) and not tw:find("AGUARDANDO", 1, true), "os grupos com os nomes do TaskNotes")
T.ok(tw:find("|atrasada · 24/12|", 1, true) and not tw:find("|hoje|", 1, true) and count(tw, "|30/12|") == 24, "as datas")
local at, tap = shown.page
for _, r in ipairs(shown.pages[at]) do if r.entry == nact.first then tap = r.tap_callback end end
local note, back
Panels.showTaskNote = function(_, t, b) note, back = t, b end
tap(); T.eq(note, nact.first.tasknote, "o toque abre a tarefa")
shown = nil; back(); T.eq(shown.page, at, "e o Voltar, a mesma página da lista")
plug:openTasks(); T.eq(went, "tasks", "por outro caminho, a aba")
plug.taskSel, plug.openPage, Panels.showTaskNote = rs, op, stn
local dt = Panels.dayTasks
Panels.dayTasks = function() return { { title = "Regar", order = 1 } }, now end
Panels.showDay(plug, now - now % 86400)
tw = ""
for _, p in ipairs(shown.pages) do tw = tw .. all(p) end
T.ok(tw:find("|□  Regar|", 1, true), "a janela do dia: □")
Panels.dayTasks = dt

T.suite("7.26: Mais sem Fechar")
Popup.last_closed = nil
local dlg = plug:showPanelMore({ page = "today" })
local last = dlg.buttons[#dlg.buttons]
local has = false
for _, r in ipairs(dlg.buttons) do for _, b in ipairs(r) do has = has or b.text == "Fechar" end end
T.ok(not has and last[2].text == "Ajustes do painel", "o Fechar das abas é o único")
T.ok(type(dlg.tap_close_callback) == "function", "fechar por fora avisa o painel")
dlg.tap_close_callback()
T.ok((Popup.sinceClosed() or 99) < Popup.GUARD_ACTION, "o toque repetido não passa")
Popup.last_closed = nil

T.suite("7.26: a largura das janelas")
local Screen = require("device").screen
local gw, gh = Screen.getWidth, Screen.getHeight
local function size(w, h) Screen.getWidth = function() return w end; Screen.getHeight = function() return h end end
for _, d in ipairs{ { 600, 800, 540 }, { 758, 1024, 682 }, { 1072, 1448, 964 }, { 800, 600, 740 }, { 1448, 1072, 1340 } } do
    size(d[1], d[2])
    T.eq(Popup.outerWidth(), d[3], d[1] .. "x" .. d[2])
    T.eq(Popup.outerWidth(true), d[1], "tela cheia: a tela toda")
end
Screen.getWidth, Screen.getHeight = gw, gh

T.suite("7.26: sem configuração, o botão que resolve")
local setup
plug.runSetup = function(_, w) setup = w end
plug.mindwtrConfigured, plug.tasksSource = real.conf, real.src
Dashboard._tasks_source = nil
Panels.showWeather(plug)
T.eq(labels(shown), "Escolher ›", "Clima sem cidade: o botão da página")
T.ok(all(shown.pages[1]):find("Escolha a cidade para ver o clima aqui.", 1, true) and not all(shown.pages[1]):find("Avançado", 1, true), "a frase da página, sem caminho de menu")
shown.buttons[1].callback(); T.eq(setup, "city", "abre a busca da cidade")
plug:setSetting("weather_lat", -10); plug:setSetting("show_weather", true)
Panels.showWeather(plug)
T.eq(labels(shown), "Atualizar", "com cidade e sem previsão: Atualizar")
plug:setSetting("weather_lat", nil)
for _, open in ipairs{ "openTasks", "newTask" } do
    shown = nil; plug[open](plug)
    T.eq(shown and shown.buttons and labels(shown), "Conectar o Mindwtr ›", open .. " sem nenhuma fonte")
    T.ok(all(shown.pages[1]):find("Suas tarefas aparecem aqui.", 1, true), "com a frase da página")
end
shown.buttons[1].callback(); T.eq(setup, "mindwtr", "abre a escolha do servidor")
plug:setSetting("obsidian_vault", root)
Dashboard._tasks_source = nil
plug:openTasks()
T.eq(labels(shown), "Conectar o Mindwtr ›,Usar o TaskNotes ›", "com cofre: também o TaskNotes")
plug:setSetting("obsidian_vault", nil)
local g = V.emptyState({}, "Frase", { { "Botão ›", "city" } }, 500, { size = 20 })
T.eq(g[2]:getSize().h, require("repouso_style").px(12), "respiro entre a frase e o botão")
local function border(w) if type(w) ~= "table" then return end
    if w.bordersize then return w.bordersize end
    for _, c in ipairs(w) do local b = border(c); if b then return b end end end
T.eq(border(g[3]), 2, "contorno dos botões soltos")
T.eq(g[3]:getSize().h, require("repouso_style").touchMin(), "a altura do toque não muda")
for _, l in ipairs{ "en", "es" } do
    for _, s in ipairs{ "Escolher ›", "Conectar o Mindwtr ›", "Usar o TaskNotes ›", "Suas tarefas aparecem aqui.", "Escolha a cidade para ver o clima aqui." } do
        T.ok(I18n.DICT[l][s] ~= nil, l .. ": " .. s)
    end
end

plug.eventsBetween, plug.runSetup, plug.mindwtrConfigured, plug.tasksSource = real.between, real.setup, real.conf, real.src
M.load, M.select, M.selectMore, Panels.pendingInbox = real.load, real.select, real.more, real.pending
UIManager.show, UIManager.close = real.show, real.close
Dashboard._tasks_source = nil
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
I18n.setLanguage("pt")
S.shown = nil
