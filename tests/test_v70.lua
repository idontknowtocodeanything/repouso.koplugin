-- 7.0: modos. Cada modo decide o que aparece na tela de descanso e no
-- painel; o Automático troca de modo inteiro conforme a parte do dia.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function at(h) return os.time{ year = 2026, month = 12, day = 15, hour = h, min = 10 } end

---------------------------------------------------------------------------
T.suite("7.0: instalação nova começa num modo")
T.eq(plug:currentMode(), "full", "Completo")
T.eq(plug:getSetting("settings_version"), Dashboard.SETTINGS_VERSION, "configurações na versão atual")

---------------------------------------------------------------------------
T.suite("7.0: cada modo, as suas informações")
local expect_tpl = { full = "full", reading = "reading", agenda = "minimal", cover = "cover", calm = "quote", sheet = "sheet", month = "month", handnote = "handnote", }
for _, m in ipairs(Dashboard.MODES) do
    if not m.auto then
        T.ok(plug:applyMode(m.key), m.name .. ": aplicado")
        T.eq(plug:currentMode(), m.key, m.name .. ": em uso")
        T.eq(plug:lockTemplate(at(10)), expect_tpl[m.key], m.name .. ": modelo da tela de descanso")
        T.ok(not plug:getSetting("lock_template_by_time"), m.name .. ": sem modelo por horário")
        for _, k in ipairs({ "weather", "agenda", "week", "tasks", "books", "stats", "quote", "xray", "plugins" }) do
            local want_l, want_p = false, false
            for _, x in ipairs(m.lock) do if x == k then want_l = true end end
            for _, x in ipairs(m.panel) do if x == k then want_p = true end end
            local okl = plug:shows("screensaver", k) == (want_l and plug:sectionEnabled(k) and true or false)
            local okp = plug:shows("standby", k) == (want_p and plug:sectionEnabled(k) and true or false)
            if not (okl and okp) then T.ok(false, m.name .. ": seção " .. k) end
        end
        local ctx = plug:buildContext("standby")
        T.ok(ctx ~= nil, m.name .. ": o painel monta")
        local cs = plug:buildContext("screensaver")
        T.ok(cs ~= nil and cs.template == expect_tpl[m.key], m.name .. ": a tela de descanso monta")
    end
end
plug:applyMode("reading")
T.ok(not plug:shows("screensaver", "stats"), "Leitura: sem estatísticas na tela de descanso")
T.ok(plug:shows("standby", "stats") and not plug:shows("standby", "tasks"), "Leitura: sua leitura no painel, sem tarefas")
T.eq(plug:getSetting("section_order"), "books", "Leitura: livros em cima no painel")
plug:applyMode("agenda")
T.eq(plug:getSetting("panel_focus"), "tasks", "Agenda: tarefas em destaque")
T.ok(plug:getSetting("lock_agenda_focus"), "Agenda: compromissos em destaque no bloqueio")
T.ok(not plug:shows("standby", "books"), "Agenda: sem livros no painel")
plug:applyMode("calm")
T.ok(not plug:shows("standby", "stats") and not plug:shows("standby", "cards"), "Calmo: sem números no painel")
T.eq(plug:getSetting("show_stats"), false, "Calmo: nenhuma tela mostra as estatísticas: nada a preparar")
plug:applyMode("full")
T.eq(plug:getSetting("show_stats"), true, "de volta ao Completo: estatísticas de novo")
T.eq(plug:getSetting("lock_agenda_focus"), false, "e as opções do modo anterior voltam ao padrão")
T.ok(not plug:applyMode("nada"), "modo que não existe: nada muda")
T.eq(plug:currentMode(), "full", "continua o Completo")

---------------------------------------------------------------------------
T.suite("7.0: migração para os modos")
local function guess(t) return Dashboard.guessMode(function(k) return t[k] end) end
T.eq(guess({}), "full", "padrão: Completo")
T.eq(guess({ lock_template = "reading" }), "reading", "modelo Leitura: modo Leitura")
T.eq(guess({ lock_template = "minimal" }), "agenda", "Mínima: Agenda")
T.eq(guess({ lock_template = "quote" }), "calm", "Grifo do dia: Calmo")
T.eq(guess({ lock_template = "almanac" }), "sheet", "Almanaque (7.8: o Dia em faixas)")
T.eq(guess({ lock_template = "cover" }), "cover", "Capa")
T.eq(guess({ panel_focus = "tasks" }), "agenda", "tarefas em destaque: Agenda")

---------------------------------------------------------------------------
T.suite("7.0: menu enxuto")
local mi = {}
plug:addToMainMenu(mi)
local n, texts = 0, {}
local function walk(items, d)
    for _, it in ipairs(items or {}) do
        if type(it) == "table" and d < 9 then
            n = n + 1
            local okt, t = pcall(function() return it.text or (it.text_func and it.text_func()) end)
            if okt and type(t) == "string" then texts[#texts + 1] = t end
            walk(it.sub_item_table, d + 1)
        end
    end
end
walk(mi.repouso.sub_item_table, 0)
local all = table.concat(texts, "\n")
T.ok(n < 180, "menos itens (" .. n .. ")") -- 7.0.2: dois modos; 7.6.0: modo Folha, estilo e letra; 7.6.2: modo e calendário da vida; 7.6.5: modo Mês e contagem; 7.6.8: seções do Personalizado nas duas telas; 7.7: notas à mão
T.ok(mi.repouso.sub_item_table[2].text_func and mi.repouso.sub_item_table[2].text_func():find("^Modelo do painel: ") ~= nil, "Modelo do painel logo depois de Abrir o painel")
T.ok(mi.repouso.sub_item_table[3].text_func and mi.repouso.sub_item_table[3].text_func():find("^Modelo da tela de descanso: ") ~= nil, "e o da tela de descanso")
for _, gone in ipairs({ "O que aparece no painel", "O que aparece na tela de descanso", "Opções dos modelos", "Modelo por horário",
    "Ordem: livros em cima", "Painel com as tarefas em destaque", "Gráfico das próximas 12 horas", "Hora na tela de descanso" }) do
    T.ok(not all:find(gone, 1, true), "saiu: " .. gone)
end
local st = Dashboard._store()
st:saveSetting("settings_version", 10)
st:saveSetting("lock_template", "almanac")
st:delSetting("mode")
Dashboard._pending_mode = nil
Dashboard.migrateSettings()
T.eq(Dashboard._pending_mode, "sheet", "quem usava o Almanaque ganha o Dia em faixas (7.8)")
T.eq(st:readSetting("settings_version"), Dashboard.SETTINGS_VERSION, "e a versão sobe")
st:saveSetting("settings_version", 10)
st:saveSetting("mode", "calm")
Dashboard._pending_mode = nil
Dashboard.migrateSettings()
T.eq(Dashboard._pending_mode, nil, "quem já tem modo fica com ele")
plug:applyMode("full")

