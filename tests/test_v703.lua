-- 7.0.3: as tarefas do TaskNotes (Obsidian) no painel.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local TN = require("repouso_tasknotes")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v703_cofre"
os.execute("rm -rf '" .. root .. "'")
local function write(rel, s)
    local path = root .. "/" .. rel
    os.execute("mkdir -p '" .. path:match("^(.*)/[^/]+$") .. "'")
    local f = assert(io.open(path, "w")); f:write(s); f:close()
end
local function read(rel)
    local f = io.open(root .. "/" .. rel, "r"); if not f then return nil end
    local s = f:read("*a"); f:close(); return s
end
local now = os.time{ year = 2026, month = 12, day = 15, hour = 10 }

---------------------------------------------------------------------------
T.suite("7.0.3: TaskNotes: o cabeçalho")
local fm = TN.frontmatter("---\ntitle: \"Comprar: pão\"\nstatus: open\ntags:\n  - task\n  - casa\nprojects: [\"[[Casa/Reforma]]\", Outro]\ndue: 2026-12-15T09:00\n---\ncorpo\n")
T.eq(fm.title, "Comprar: pão", "texto entre aspas, com dois-pontos")
T.eq(fm.tags[2], "casa", "lista em linhas")
T.eq(fm.projects[1], "[[Casa/Reforma]]", "lista entre colchetes")
T.eq(fm.due, "2026-12-15T09:00", "data com hora")
T.eq(TN.frontmatter("sem cabeçalho"), nil, "sem cabeçalho: nil")
T.eq(TN.jsonDecode('{"a":[1,{"b":"x\\"y"}],"c":true,"d":null}').a[2].b, 'x"y', "JSON de reserva")

---------------------------------------------------------------------------
T.suite("7.0.3: TaskNotes: padrões (sem configuração)")
write("TaskNotes/Tasks/Hoje.md", "---\nstatus: open\npriority: high\ndue: 2026-12-15\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Atrasada.md", "---\nstatus: in-progress\ndue: 2026-12-10\ntags: [task]\n---\n")
write("TaskNotes/Tasks/Marcada.md", "---\nstatus: open\nscheduled: 2026-12-14T08:30\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Futura.md", "---\nstatus: open\ndue: 2026-12-20\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Sem data.md", "---\nstatus: open\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Feita.md", "---\nstatus: done\ndue: 2026-12-15\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Arquivada.md", "---\nstatus: open\ndue: 2026-12-15\ntags:\n  - task\n  - archived\n---\n")
write("TaskNotes/Tasks/Sub/Recorrente.md", "---\ntitle: Regar as plantas\nstatus: open\nscheduled: 2026-12-15\nrecurrence: FREQ=DAILY\ncomplete_instances: []\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Recorrente feita.md", "---\nstatus: open\nscheduled: 2026-12-15\nrecurrence: FREQ=DAILY\ncomplete_instances:\n  - 2026-12-15\ntags:\n  - task\n---\n")
write("TaskNotes/Tasks/Não é tarefa.md", "---\ndue: 2026-12-15\n---\n")
local sum = TN.summary(root, now)
local titles = {}
for _, t in ipairs(sum.today) do titles[#titles + 1] = t.title end
T.eq(table.concat(titles, ","), "Atrasada,Marcada,Hoje,Regar as plantas", "atrasadas primeiro, depois a prioridade: " .. table.concat(titles, ","))
T.eq(sum.overdue, 2, "duas atrasadas (prazo e data marcada)")
T.eq(sum.undated, 1, "uma sem data")
T.eq(sum.open, 6, "abertas: sem as feitas, arquivadas e a recorrente feita hoje")
T.ok(sum.today[4].recurring, "a recorrente marcada")
T.eq(TN.summary(root .. "/nada", now), nil, "cofre que não existe: nil")

T.suite("7.0.3: TaskNotes: a configuração do plugin")
write(".obsidian/plugins/tasknotes/data.json", [[{"tasksFolder":"Projetos/Tarefas","taskIdentificationMethod":"property",
 "taskPropertyName":"tipo","taskPropertyValue":"tarefa","fieldMapping":{"due":"prazo","status":"estado"},
 "customStatuses":[{"value":"a fazer","isCompleted":false},{"value":"feito","isCompleted":true}]}]])
write("Projetos/Tarefas/A.md", "---\ntipo: tarefa\nestado: a fazer\nprazo: 2026-12-15\n---\n")
write("Projetos/Tarefas/B.md", "---\ntipo: tarefa\nestado: feito\nprazo: 2026-12-15\n---\n")
write("Projetos/Tarefas/C.md", "---\ntipo: nota\nestado: a fazer\nprazo: 2026-12-15\n---\n")
local cfg = TN.config(root)
T.ok(cfg.found, "leu o data.json")
T.eq(cfg.done_value, "feito", "o status de feita")
sum = TN.summary(root, now)
T.eq(#sum.today, 1, "só a tarefa aberta da pasta nova")
T.eq(sum.today[1].title, "A", "pelo campo e pela propriedade escolhidos")

T.suite("7.0.3: TaskNotes: Feita")
local done_text = TN.completedText("---\nestado: a fazer\nprazo: 2026-12-15\ndateModified: 2026-12-01T10:00:00\n---\ncorpo\n", cfg, now)
T.ok(done_text:find("\nestado: feito\n", 1, true) ~= nil, "status de feita")
T.ok(done_text:find("\ncompletedDate: 2026-12-15\n", 1, true) ~= nil, "a data de hoje")
T.ok(done_text:find("dateModified: 2026-12-15T10:00:00", 1, true) ~= nil, "data de alteração")
T.ok(done_text:sub(-6) == "corpo\n", "o corpo fica igual")
local r, why = TN.completedText("---\nrecurrence: FREQ=DAILY\n---\n", cfg, now)
T.ok(r == nil and why == "recorrente", "recorrente: o Kindle não marca")
T.ok(TN.complete(root, "Projetos/Tarefas/A.md", now), "grava")
T.ok(read("Projetos/Tarefas/A.md"):find("estado: feito", 1, true) ~= nil, "na nota")
T.eq(#TN.summary(root, now).today, 0, "some da lista (a nota mudou)")

---------------------------------------------------------------------------
T.suite("7.0.3: TaskNotes no painel")
os.execute("rm -rf '" .. root .. "/.obsidian' '" .. root .. "/Projetos'")
TN.invalidate()
plug:setSetting("obsidian_vault", root)
local Plugins = require("repouso_plugins")
Plugins.invalidate()
local data = Plugins.summary(plug, nil, now)
T.ok(data.tasknotes ~= nil, "o resumo traz o TaskNotes")
local line = Plugins.line(data)
T.ok(line:find("TaskNotes: 4 para hoje (2 atrasadas)", 1, true) ~= nil, "linha: " .. tostring(line))
T.ok(Plugins.line(data, true):find("4 tarefas", 1, true) ~= nil, "curta")
local Vault = require("repouso_vault")
T.ok(Vault.wanted(".obsidian/plugins/tasknotes/data.json"), "a sincronização traz a configuração")
T.ok(not Vault.wanted(".obsidian/plugins/outro/data.json"), "a de outros plugins não")
-- a janela: tocar na tarefa abre os detalhes; Feita grava
local Panels = require("repouso_panels")
local real_summary = Plugins.summary
Plugins.summary = function(p, b) return real_summary(p, b, now) end
local pop = Panels.showPlugins(plug)
local function findTaps(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.tap_callback) == "function" then acc[#acc + 1] = w end
    for _, c in ipairs(w) do findTaps(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then findTaps(w[k], acc, seen) end end
    return acc
end
local taps = findTaps(pop.pages)
T.eq(#taps, 4, "as 4 tarefas tocáveis")
taps[3].tap_callback()
local det = S.shown[#S.shown]
T.eq(det.title, "Hoje", "a tarefa aberta")
local feita
for _, b in ipairs(det.buttons) do if b.text == "Feita" then feita = b end end
T.ok(feita ~= nil, "botão Feita")
feita.callback()
T.ok(read("TaskNotes/Tasks/Hoje.md"):find("status: done", 1, true) ~= nil, "Feita gravou na nota")
taps[4].tap_callback()
det = S.shown[#S.shown]
local has_done = false
for _, b in ipairs(det.buttons) do if b.text == "Feita" then has_done = true end end
T.ok(not has_done, "recorrente: sem Feita")
Plugins.summary = real_summary

---------------------------------------------------------------------------
T.suite("7.0.3: a página Tarefas pelo TaskNotes")
local real_mw = plug.mindwtrConfigured
plug.mindwtrConfigured = function() return false end
plug:setSetting("tasks_source", nil)
T.eq(plug:tasksSource(), "tasknotes", "sem Mindwtr: o TaskNotes do cofre")
plug.mindwtrConfigured = function() return true end
T.eq(plug:tasksSource(), "tasknotes", "7.0.4: com Mindwtr também: o TaskNotes encontrado no cofre vem antes")
plug:setSetting("tasks_source", "mindwtr")
T.eq(plug:tasksSource(), "mindwtr", "o Mindwtr, se escolhido")
plug:setSetting("tasks_source", "tasknotes")
T.eq(plug:tasksSource(), "tasknotes", "escolhido nos Ajustes da página")
local sel = TN.pageSel(root, now)
T.eq(sel.source, "tasknotes", "marcada")
T.ok(#sel.today >= 2 and sel.today[1].overdue, "para hoje, atrasadas primeiro")
T.eq(sel.later[1].title, "Futura", "próximas datas")
T.eq(sel.waiting[1].title, "Sem data", "sem data, por último")
T.eq(sel.today[1].tasknote.rel, "TaskNotes/Tasks/Atrasada.md", "cada item leva a tarefa")
local rows = Panels.panelSettingsRows(plug, "tasks")
local radios, nova = 0, false
for _, row in ipairs(rows) do
    if row.radio then radios = radios + 1 end
    if row.label:find("Nova tarefa", 1, true) and row.group == "tasks_page_tn" then nova = true end
end
T.eq(radios, 2, "Mindwtr ou TaskNotes")
T.ok(not nova, "7.18: nova tarefa só na aba, sem repetir nos ajustes")
-- o toque numa tarefa da página abre a janela dela (sem Voltar)
plug:runAction({ task = sel.today[1] })
local d2 = S.shown[#S.shown]
T.eq(d2.title, "Atrasada", "a tarefa")
T.eq(d2.buttons[1].text, "Ver a nota", "sem Voltar (veio do painel)")
-- + Nova tarefa cria a nota do TaskNotes
plug:runAction({ new_task = true })
local dlg = S.shown[#S.shown]
T.eq(dlg.title, "Nova tarefa (TaskNotes)", "o teclado")
dlg.input = "Ligar: banco"
dlg.buttons[1][2].callback()
local created = read("TaskNotes/Tasks/Ligar banco.md")
T.ok(created ~= nil, "a nota da tarefa na pasta")
T.ok(created:find('\ntitle: "Ligar: banco"\n', 1, true) ~= nil, "título com dois-pontos no cabeçalho")
T.ok(created:find("\nstatus: open\n", 1, true) and created:find("\n  %- task\n"), "status e etiqueta")
local fm2 = TN.frontmatter(created)
T.ok(TN.isTask(fm2, TN.config(root)), "o TaskNotes reconhece")
local rel2 = TN.create(root, "Ligar: banco", now)
T.eq(rel2, "TaskNotes/Tasks/Ligar banco 2.md", "nome repetido: número no fim")
plug:setSetting("tasks_source", nil)
plug.mindwtrConfigured = real_mw

T.suite("7.0.3: uma nota só sincroniza também o TaskNotes")
local Vault2 = require("repouso_vault")
T.eq(table.concat(TN.syncDirs(root), ","), ".obsidian/plugins/tasknotes,TaskNotes/Tasks", "as pastas que vêm junto")
local c = { extra = TN.syncDirs(root) }
T.ok(Vault2.inExtra(c, "TaskNotes/Tasks/A.md"), "a tarefa entra")
T.ok(Vault2.inExtra(c, ".obsidian/plugins/tasknotes/data.json"), "a configuração entra")
T.ok(not Vault2.inExtra(c, "Diário/2026.md"), "o resto do cofre não")
plug:setSetting("obsidian_vault", nil)
Plugins.invalidate()
os.execute("rm -rf '" .. root .. "'")
