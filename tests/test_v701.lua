-- 7.0.1: no Automático, o modo de cada horário escolhido por você; e a
-- janela Ajustes mostra os ajustes da página do painel que está na tela.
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
T.suite("7.0.1: o modo de cada horário")
T.eq(plug:autoBandMode("morning"), "agenda", "padrão: Agenda de manhã")
T.eq(plug:autoBandMode("evening"), "reading", "padrão: Leitura à noite")
T.ok(plug:setAutoBandMode("morning", "almanac"), "escolhe Almanaque de manhã")
T.eq(plug:autoBandMode("morning"), "almanac", "guardado")
T.ok(not plug:setAutoBandMode("morning", "auto"), "o Automático não vale como modo de um horário")
T.ok(not plug:setAutoBandMode("meio-dia", "full"), "parte do dia inexistente: nada")
T.eq(plug:autoBandMode("morning"), "almanac", "continua o Almanaque")
plug:applyMode("auto", at(9))
T.eq(plug:getSetting("mode_auto_applied"), "almanac/almanac", "o Automático usa a sua escolha")
T.eq(plug:getSetting("lock_template"), "almanac", "o modelo do Almanaque")
T.eq(plug:getSetting("lock_tpl_morning"), "almanac", "e o modelo da manhã no bloqueio")
T.eq(plug:activeMode(at(9)), "almanac", "modo de agora")
-- trocar no Automático já vale
plug:setAutoBandMode("evening", "cover")
T.eq(plug:getSetting("lock_tpl_evening"), "cover", "trocar a noite grava o modelo da noite na hora")
T.eq(plug:activeMode(at(21)), "cover", "à noite, Capa")
plug:syncAutoMode(at(21)) -- (se agora já for noite, a troca veio junto da escolha)
T.eq(plug:getSetting("mode_auto_applied"), "cover/cover", "Capa aplicada")
T.eq(plug:hiddenIn("screensaver", "agenda", at(21)), true, "a Capa no bloqueio, sem agenda")
-- voltar ao padrão apaga a escolha
plug:setAutoBandMode("evening", "reading")
plug:setAutoBandMode("morning", "agenda")
T.eq(plug:getSetting("auto_bands"), nil, "tudo no padrão: nada guardado")
T.ok(plug:modeMenu().text_func():find("Muda com a hora", 1, true) ~= nil, "menu mostra o Muda com a hora (7.3: era Automático)")
local sub = plug:modeMenu().sub_item_table
local per
for _, it in ipairs(sub) do if it.text == "Modelo de cada horário" then per = it end end
T.ok(per ~= nil and #per.sub_item_table == 4, "menu: Modo de cada horário com 4 partes do dia")
T.ok(per.sub_item_table[2].text_func():find("Manhã", 1, true) ~= nil, "manhã com o modo dela")
T.eq(#per.sub_item_table[2].sub_item_table, #plug.MODES - 1, "os modos, menos o Automático")
per.sub_item_table[2].sub_item_table[1].callback()
T.eq(plug:autoBandMode("morning"), plug.MODES[1].key, "escolher pelo menu")
plug:setAutoBandMode("morning", "agenda")

---------------------------------------------------------------------------
T.suite("7.0.1: cada página com os seus ajustes")
local Panels = require("repouso_panels")
local g = groups(Panels.panelSettingsRows(plug, "today"))
T.eq(g.mode, 2, "Hoje: o modo do painel e o da tela de descanso")
T.ok(g.panel == 3 and g.agenda == nil, "Hoje: o painel (7.1: e o relógio), sem a agenda")
plug:applyMode("full")
g = groups(Panels.panelSettingsRows(plug, "week"))
T.ok(g.agenda and g.agenda >= 4 and g.mode == nil, "Semana: a agenda, sem os modos")
local real_conf = plug.mindwtrConfigured
plug.mindwtrConfigured = function() return false end
local tr = Panels.panelSettingsRows(plug, "tasks")
T.ok(#tr == 1 and tr[1].plain and not tr[1].enabled, "Tarefas sem Mindwtr: só a explicação")
plug.mindwtrConfigured = function() return true end
g = groups(Panels.panelSettingsRows(plug, "tasks"))
T.ok(g.tasks_page == 5, "Tarefas: nova, projetos, atualizar, projetos na página (7.0.2) e prazos na agenda")
plug.mindwtrConfigured = real_conf
local nr = Panels.panelSettingsRows(plug, "notes")
T.ok(#nr >= 2 and nr[1].action and nr[2].action, "Notas: a pasta e o servidor")
local RSS = require("repouso_rss")
local real_groups = RSS.groups
RSS.groups = function() return { { title = "Mundo", feeds = {} }, { title = "Ciência", feeds = {} } }, "rssreader" end
plug:setSetting("news_groups", { "Mundo" })
local news = Panels.panelSettingsRows(plug, "news")
T.ok(news[1].label == "Mundo" and news[1].on and not news[2].on, "Notícias: os grupos, com o escolhido marcado")
news[2].toggle()
local ng = plug:getSetting("news_groups")
T.ok(type(ng) == "table" and #ng == 2, "tocar num grupo liga")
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
-- ação: fecha e faz
local updated = 0
local real_dl = plug.downloadInteractive
plug.downloadInteractive = function(_, what) if what == "agenda" then updated = updated + 1 end end
pop = plug:showPanelSettings(fake_screen)
T.ok(tapText(pop, "Atualizar os calendários agora"), "toque numa ação")
T.eq(updated, 1, "a ação roda")
plug.downloadInteractive = real_dl
-- Hoje, no Automático: escolher o modo de um horário pela janela
plug:applyMode("auto", at(15))
fake_screen.page = "today"
pop = plug:showPanelSettings(fake_screen)
T.ok(tapText(pop, "Modelo da tela de descanso"), "toque no modo da tela de descanso")
local mp = S.shown[#S.shown]
T.ok(tostring(mp.title):find("Modelo da tela de descanso", 1, true) ~= nil, "a escolha do modo da tela de descanso")
T.ok(tapText(mp, "Manhã (5 às 12 h)"), "no Automático: toque na manhã")
local picker = S.shown[#S.shown]
T.ok(tostring(picker.title):find("Manhã", 1, true) ~= nil, "a escolha do modo da manhã")
T.ok(tapText(picker, "○  Grifo"), "escolhe o Grifo (7.3: era Calmo)")
T.eq(plug:autoBandMode("morning", "lock"), "calm", "manhã na tela de descanso: Calmo")
T.eq(plug:autoBandMode("morning", "panel"), "agenda", "no painel, continua o Agenda")
T.ok(tostring(S.shown[#S.shown].title):find("Modelo da tela de descanso", 1, true) ~= nil, "volta à escolha do modo")
plug:setAutoBandMode("morning", "agenda", "lock")
-- sem página (painel sem abas): Hoje
fake_screen.page = nil
pop = plug:showPanelSettings(fake_screen)
T.ok(tostring(pop.title):find("Hoje", 1, true) ~= nil, "sem abas: os ajustes de Hoje")
plug:setAutoBandMode("morning", "agenda")
plug:applyMode("full")
plug.standby_screen = nil
