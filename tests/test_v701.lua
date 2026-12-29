-- 7.0.1: the Settings window shows the settings of the panel page on screen.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function at(h) return os.time{ year = 2026, month = 12, day = 15, hour = h, min = 10 } end
local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    if w[1] == nil and type(w.widget) == "table" then textsOf(w.widget, acc) end
    return table.concat(acc, "\n"), acc
end
local function findTaps(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.tap_callback) == "function" then acc[#acc + 1] = w end
    for _, c in ipairs(w) do findTaps(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then findTaps(w[k], acc, seen) end end
    return acc
end
local function tapText(pop, needle)
    for _, t in ipairs(findTaps(pop.pages)) do
        if textsOf(t):find(needle, 1, true) then t.tap_callback(); return true end
    end
    return false
end
local function groups(rows)
    local g = {}
    for _, r in ipairs(rows) do g[r.group] = (g[r.group] or 0) + 1 end
    return g
end

---------------------------------------------------------------------------
T.suite("7.0.1: cada página com os seus ajustes")
local Panels = require("repouso_panels")
local g = groups(Panels.panelSettingsRows(plug, "today"))
T.ok(g.mode == nil and g.panel == nil and g.agenda == nil, "7.32: Hoje: sem modelos (Mais › Modelos), relógio nem resumo")
plug:applyMode("full")
g = groups(Panels.panelSettingsRows(plug, "week"))
T.ok(g.agenda and g.agenda >= 4 and g.mode == nil, "Semana: a agenda, sem os modos")
local real_conf = plug.mindwtrConfigured
plug.mindwtrConfigured = function() return false end
local tr = Panels.panelSettingsRows(plug, "tasks")
T.ok(#tr == 1 and tr[1].plain and not tr[1].enabled, "Tarefas sem Mindwtr: só a explicação")
plug.mindwtrConfigured = function() return true end
g = groups(Panels.panelSettingsRows(plug, "tasks"))
T.eq(g.tasks_page, 2, "Tarefas: projetos e projetos na página (7.18: + Tarefa está na aba)")
plug.mindwtrConfigured = real_conf
local nr = Panels.panelSettingsRows(plug, "notes")
T.ok(#nr >= 2 and nr[1].action and nr[2].action, "Notas: a pasta e o servidor")
for _, r in ipairs(nr) do T.ok(not r.label:find("Navegar", 1, true) and not r.label:find("Buscar", 1, true), "Notas: só ajustes: " .. r.label) end
do -- 7.18: each group title only once
    local seen, last, twice = {}, nil, nil
    for _, r in ipairs(Panels.panelSettingsRows(plug, "today")) do
        if r.group ~= last then twice = twice or seen[r.group] and r.group; seen[r.group], last = true, r.group end
    end
    T.eq(twice, nil, "Hoje: nenhum grupo aparece duas vezes")
end
local RSS = require("repouso_rss")
local real_groups = RSS.groups
RSS.groups = function() return { { title = "Mundo", feeds = {} }, { title = "Ciência", feeds = {} } }, "rssreader" end
plug:setSetting("news_groups", { "Mundo" })
local news = Panels.panelSettingsRows(plug, "news")
T.eq(#news, 2, "Notícias: só a limpeza (7.26: os grupos ficam em Todas as notícias › Grupos)")
for _, r in ipairs(news) do T.eq(r.group, "news_clean", r.label) end
T.eq(table.concat(plug:getSetting("news_groups"), ","), "Mundo", "os escolhidos continuam")
RSS.groups = real_groups
plug:setSetting("news_groups", nil)

---------------------------------------------------------------------------
T.suite("7.0.1: a aba Ajustes abre os da página na tela")
local fake_screen = { render = function() end, page = "week" }
plug.standby_screen = fake_screen
S.shown = {}
local pop = plug:showPanelSettings(fake_screen)
T.ok(pop and tostring(pop.title):find("Semana", 1, true) ~= nil, "título com a página")
T.ok(textsOf(pop.pages):find("Feriados nacionais", 1, true) ~= nil, "os ajustes da agenda")
local before = plug:getSetting("show_holidays")
T.ok(tapText(pop, "Feriados nacionais"), "toque num ajuste")
T.eq(plug:getSetting("show_holidays"), not before, "trocado na hora")
T.ok(tostring(S.shown[#S.shown].title):find("Semana", 1, true) ~= nil, "a janela reabre na mesma página")
plug:setSetting("show_holidays", before)
T.ok(not tapText(S.shown[#S.shown], "Atualizar os calendários agora"), "7.16: atualizar fica só em Mais")
-- Today: choose the layout via the window
fake_screen.page = "today"
pop = plug:showPanelSettings(fake_screen)
T.ok(textsOf(pop.pages):find("Mais › Modelos", 1, true), "7.32: sem nada a ajustar, diz onde se escolhe")
pop = Panels.showModels(plug, fake_screen)
T.ok(tapText(pop, "Descanso: "), "toque no modelo da tela de descanso")
local mp = S.shown[#S.shown]
T.ok(tostring(mp.title):find("Modelo da tela de descanso", 1, true) ~= nil, "a escolha do modelo")
T.ok(tapText(mp, "Sempre o mesmo"), "7.27: um modelo fixo")
mp = S.shown[#S.shown]
T.ok(tapText(mp, "○  Grifo"), "escolhe o Grifo (7.3: era Calmo)")
T.eq(plug:currentMode("lock"), "calm", "vale na tela de descanso")
T.eq(plug:currentMode("panel"), "full", "e o painel continua o mesmo")
-- no page (panel without tabs): Today
fake_screen.page = nil
pop = plug:showPanelSettings(fake_screen)
T.ok(tostring(pop.title):find("Hoje", 1, true) ~= nil, "sem abas: os ajustes de Hoje")
plug:applyMode("full")
plug.standby_screen = nil
