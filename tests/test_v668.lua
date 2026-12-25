-- 6.6.8: tirar Foco e Caixa de entrada (e os outros grupos de tarefas) da
-- página Hoje do painel; Tarefas desmarcada esconde também as tarefas em destaque.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local Mindwtr = require("repouso_mindwtr")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    if w[1] == nil and type(w.widget) == "table" then textsOf(w.widget, acc) end
    return table.concat(acc, "\n")
end
local function panelText()
    local c = plug:buildContext("standby"); c.pages, c.page = V.PAGES, "today"
    return textsOf(V.build(c)), c
end

local saved = { conf = plug.mindwtrConfigured, load = Mindwtr.load, select = Mindwtr.select }
plug.mindwtrConfigured = function() return true end
Mindwtr.load = function() return { { title = "x" } }, os.time() end
Mindwtr.select = function()
    return { focus = { { title = "Tarefa do foco", order = 1 } }, today = { { title = "Tarefa de hoje", order = 2 } },
        inbox = { { title = "Tarefa da entrada", order = 3 } }, next = { { title = "Tarefa seguinte", order = 4 } } }
end
plug:setSetting("panel_focus", "tasks")

---------------------------------------------------------------------------
T.suite("6.6.8: grupos de tarefas no painel")
local t0 = panelText()
-- 7.31: linhas de 48 px: com a agenda, cabem dois grupos; escondido um, o seguinte entra
T.ok(t0:find("FOCO", 1, true) and t0:find("PARA HOJE", 1, true), "de início, Foco e Para hoje")
plug:setPanelTaskGroupShown("today", false)
T.ok(panelText():find("CAIXA DE ENTRADA", 1, true), "sem o Para hoje, a Caixa de entrada")
plug:setPanelTaskGroupShown("today", true)
plug:setPanelTaskGroupShown("focus", false)
plug:setPanelTaskGroupShown("inbox", false)
local t1, c1 = panelText()
T.ok(not t1:find("FOCO", 1, true) and not t1:find("Tarefa do foco", 1, true), "sem o Foco")
T.ok(not t1:find("CAIXA DE ENTRADA", 1, true) and not t1:find("Tarefa da entrada", 1, true), "sem a Caixa de entrada")
T.ok(t1:find("PARA HOJE", 1, true) and t1:find("Tarefa de hoje", 1, true), "os outros grupos ficam")
T.ok(c1.task_focus.focus and #c1.task_focus.focus == 0, "seleção filtrada")
local cs = plug:buildContext("screensaver")
T.ok(cs.task_focus == nil, "tela de descanso não usa o destaque")
-- todos escondidos: sem o "Nada pendente" enganoso
for _, g in ipairs(plug.TASK_GROUPS) do plug:setPanelTaskGroupShown(g.key, false) end
local t2 = panelText()
T.ok(not t2:find("Nada pendente", 1, true), "todos escondidos: sem \"Nada pendente\"")
for _, g in ipairs(plug.TASK_GROUPS) do plug:setPanelTaskGroupShown(g.key, true) end
T.eq(plug:getSetting("panel_task_groups_hidden"), nil, "todos de volta: ajuste apagado")

---------------------------------------------------------------------------
T.suite("6.6.8: Tarefas desmarcada esconde o destaque")
plug:setSectionShown("standby", "tasks", false)
local t3, c3 = panelText()
T.ok(c3.task_focus == nil, "sem tarefas em destaque")
T.ok(not t3:find("Tarefa do foco", 1, true) and not t3:find("CAIXA DE ENTRADA", 1, true), "nenhuma tarefa no painel")
plug:setSectionShown("standby", "tasks", true)
T.ok(plug:buildContext("standby").task_focus ~= nil, "marcada de novo: volta")

---------------------------------------------------------------------------
T.suite("6.6.8: na janela Ajustes do painel")
local Panels = require("repouso_panels")
local rows = Panels.panelSettingsRows(plug)
local inbox
for _, r in ipairs(rows) do
    if r.group == "tasks" and r.label == "Caixa de entrada" then inbox = r end
end
T.ok(inbox and inbox.on and inbox.enabled, "linha Caixa de entrada")
inbox.toggle()
T.ok(not plug:panelTaskGroupShown("inbox"), "um toque esconde")
plug:applyMode("reading")
local has_tasks = false
for _, r in ipairs(Panels.panelSettingsRows(plug)) do if r.group == "tasks" then has_tasks = true end end
T.ok(not has_tasks, "modo sem tarefas no painel: sem as linhas")
T.eq(plug:getSetting("panel_focus"), "normal", "o modo Leitura desliga o destaque")
plug:applyMode("agenda")
T.eq(plug:getSetting("panel_focus"), "tasks", "o modo Agenda liga o destaque")
plug:applyMode("full")
plug:setPanelTaskGroupShown("inbox", true)

T.suite("6.6.8: tarefas ao lado do clima")
plug:setSetting("show_today_line", true)
plug:setPanelTaskGroupShown("focus", false)
local side = plug:buildContext("standby").side_tasks or {}
local has_focus = false
for _, it in ipairs(side) do if it.title == "Tarefa do foco" then has_focus = true end end
T.ok(#side > 0 and not has_focus, "sem o Foco ao lado do clima")
side = plug:buildContext("screensaver").side_tasks or {}
has_focus = false
for _, it in ipairs(side) do if it.title == "Tarefa do foco" then has_focus = true end end
T.ok(has_focus, "na tela de descanso, como antes")
plug:setPanelTaskGroupShown("focus", true)
plug.mindwtrConfigured = function() return false end
local none = true
for _, r in ipairs(Panels.panelSettingsRows(plug)) do if r.group == "tasks" then none = false end end
T.ok(none, "sem o Mindwtr: sem as linhas de tarefas")

plug:setSetting("panel_focus", nil)
plug.mindwtrConfigured, Mindwtr.load, Mindwtr.select = saved.conf, saved.load, saved.select
