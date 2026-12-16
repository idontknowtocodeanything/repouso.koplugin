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
local expect_tpl = { full = "full", reading = "reading", agenda = "minimal", almanac = "almanac", cover = "cover", calm = "quote" }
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
T.suite("7.0: Automático troca o modo inteiro conforme a hora")
local bands = { [3] = "calm", [9] = "agenda", [15] = "full", [21] = "reading" }
for h, want in pairs(bands) do
    plug:applyMode("auto", at(h))
    T.eq(plug:currentMode(), "auto", h .. " h: continua Automático")
    T.eq(plug:activeMode(at(h)), want, h .. " h: o modo da parte do dia")
    T.eq(plug:getSetting("mode_auto_applied"), want .. "/" .. want, h .. " h: ajustes desse modo gravados")
end
plug:applyMode("auto", at(9))
T.ok(plug:getSetting("panel_focus") == "tasks" and not plug:shows("standby", "books", at(9)), "de manhã: o painel do Agenda")
-- a tela de descanso acerta o modelo mesmo sem a troca (bloqueou na virada)
T.eq(plug:lockTemplate(at(21)), "reading", "à noite, o modelo Leitura já vale")
T.eq(plug:lockTemplate(at(3)), "quote", "de madrugada, o do Calmo")
-- a virada da parte do dia troca o painel
local rev = Dashboard.settings_rev
T.ok(not plug:syncAutoMode(at(10)), "mesma parte do dia: nada muda")
T.eq(Dashboard.settings_rev, rev, "e nada é gravado")
T.ok(plug:syncAutoMode(at(19)), "virou a noite: troca")
T.ok(plug:getSetting("panel_focus") == "normal" and plug:shows("standby", "books", at(19)) and plug:getSetting("section_order") == "books",
    "à noite: o painel do Leitura")
T.ok(plug:modeMenu().text_func():find("Muda com a hora", 1, true) ~= nil, "o menu diz Muda com a hora (7.3: era Automático)")
-- no bloqueio nada é gravado
local Safe = require("repouso_safe")
Safe.locking = true
T.ok(not plug:syncAutoMode(at(9)), "bloqueando: não troca")
Safe.locking = nil
-- outro modo desliga o Automático
plug:applyMode("full")
T.ok(not plug:syncAutoMode(at(9)), "fora do Automático: nunca troca")
T.eq(plug:getSetting("mode_auto_applied"), nil, "e a marca do Automático sai")

---------------------------------------------------------------------------
T.suite("7.0: o painel aberto troca na virada")
plug:applyMode("auto", at(9))
local rendered = 0
local DashboardScreen = require("repouso_screen")
T.ok(type(DashboardScreen.onTick) == "function", "o painel tem o tique do relógio")
local real_sync = plug.syncAutoMode
local synced = 0
plug.syncAutoMode = function(self, now) synced = synced + 1; return real_sync(self, now) end
local fake = setmetatable({ plugin = plug, ticks = 0, minutes = 0, render = function() rendered = rendered + 1 end,
    count = function() end, clockOnlyRect = function() end, isCovered = function() return false end,
    scheduleTick = function() end, updateKeepAwake = function() end }, { __index = DashboardScreen })
pcall(DashboardScreen.onTick, fake)
T.ok(synced >= 1 and rendered >= 1, "a cada minuto confere a parte do dia antes de montar")
plug.syncAutoMode = nil
plug:applyMode("full")

---------------------------------------------------------------------------
T.suite("7.0: migração para os modos")
local function guess(t) return Dashboard.guessMode(function(k) return t[k] end) end
T.eq(guess({}), "full", "padrão: Completo")
T.eq(guess({ lock_template = "reading" }), "reading", "modelo Leitura: modo Leitura")
T.eq(guess({ lock_template = "minimal" }), "agenda", "Mínima: Agenda")
T.eq(guess({ lock_template = "quote" }), "calm", "Grifo do dia: Calmo")
T.eq(guess({ lock_template = "almanac" }), "almanac", "Almanaque")
T.eq(guess({ lock_template = "cover" }), "cover", "Capa")
T.eq(guess({ lock_template_by_time = true }), "auto", "modelo por horário: Automático")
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
T.ok(n < 310, "menos itens (" .. n .. ")") -- 7.0.2: dois modos (painel e descanso)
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
T.eq(Dashboard._pending_mode, "almanac", "quem usava o Almanaque ganha o modo Almanaque")
T.eq(st:readSetting("settings_version"), Dashboard.SETTINGS_VERSION, "e a versão sobe")
st:saveSetting("settings_version", 10)
st:saveSetting("mode", "calm")
Dashboard._pending_mode = nil
Dashboard.migrateSettings()
T.eq(Dashboard._pending_mode, nil, "quem já tem modo fica com ele")
plug:applyMode("full")

T.suite("7.0: Automático: seções da parte do dia mesmo sem gravar")
local Safe70 = require("repouso_safe")
local real_time = os.time
plug:applyMode("auto", at(17))
T.eq(plug:getSetting("mode_auto_applied"), "full/full", "tarde: Completo gravado")
T.ok(plug:getSetting("lock_xray") and plug:getSetting("show_quote") and plug:getSetting("mindwtr_today_line"),
    "seções de todas as partes do dia ligadas")
-- bloqueado na virada: nada gravado, mas a tela sai como a do Leitura
Safe70.locking = true
rawset(os, "time", function(t) if t then return real_time(t) end return at(18) end)
T.eq(plug:syncAutoMode(), false, "no bloqueio não grava")
T.eq(plug:getSetting("mode_auto_applied"), "full/full", "continua o Completo gravado")
T.eq(plug:hiddenIn("screensaver", "tasks"), true, "18h: sem tarefas (como no Leitura)")
T.eq(plug:hiddenIn("screensaver", "books"), false, "18h: livros")
rawset(os, "time", function(t) if t then return real_time(t) end return at(9) end)
T.eq(plug:hiddenIn("screensaver", "books"), true, "9h: sem livros (como no Agenda)")
T.eq(plug:hiddenIn("standby", "tasks"), false, "9h: tarefas no painel")
rawset(os, "time", real_time)
Safe70.locking = nil
plug:applyMode("full")
T.eq(plug:hiddenIn("screensaver", "stats"), true, "fora do Automático: a tabela gravada")
