-- 7.16: menus mais curtos, as opções que saíram e a migração de quem as usava.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
I18n.setLanguage("pt")

local function label(it) return it.text or (it.text_func and it.text_func()) or "?" end
local function subOf(it) return it.sub_item_table or (it.sub_item_table_func and it.sub_item_table_func()) end
--- Percorre o menu: itens, submenus, profundidade e os rótulos.
local function survey()
    local r = { n = 0, subs = 0, depth = 0, texts = {}, helps = {} }
    local function walk(items, d)
        r.depth = math.max(r.depth, d)
        for _, it in ipairs(items) do
            r.n = r.n + 1
            r.texts[#r.texts + 1] = label(it)
            if it.help_text then r.helps[#r.helps + 1] = it.help_text end
            local s = subOf(it)
            if s then r.subs = r.subs + 1; walk(s, d + 1) end
        end
    end
    r.top = plug:menuItems()
    walk(r.top, 0)
    return r
end
local function row(items, start)
    for _, it in ipairs(items) do if label(it):sub(1, #start) == start then return it end end
end

T.suite("7.16: o tamanho do menu")
local m = survey()
T.ok(m.n <= 175, "até 175 itens, eram 437 (" .. m.n .. ")")
T.ok(m.subs <= 25, "até 25 submenus, eram 73 (" .. m.subs .. ")")
T.ok(#m.top <= 16, "menu principal (" .. #m.top .. ")")
T.ok(m.depth <= 3, "no máximo três níveis abaixo do principal (" .. m.depth .. ")")
local seen, dup = {}, {}
for _, it in ipairs(m.top) do local l = label(it); if seen[l] then dup[#dup + 1] = l end; seen[l] = true end
T.eq(table.concat(dup, "|"), "", "nada repetido no principal")
local all = table.concat(m.texts, "\n")
local _, upd = all:gsub("Atualizar [^\n]*agora", "")
T.eq(upd, 0, "sem nada a baixar, a configuração guiada no lugar")
plug:setSetting("ics_urls", { "https://cal.exemplo/a.ics" })
local _, upd2 = table.concat(survey().texts, "\n"):gsub("Atualizar [^\n]*agora", "")
T.eq(upd2, 1, "um só Atualizar … agora")
plug:setSetting("ics_urls", nil)

T.suite("7.16: nada do que saiu continua no menu nem nas ajudas")
local helps = table.concat(m.helps, "\n")
for _, gone in ipairs({ "Jogos", "Sudoku", "Schulte", "Relógio mundial", "Modo foco", "Hora de ler", "Muda com a hora", "Modelo de cada horário",
    "Símbolo", "uarda-chuva", "oordenadas", "Previsão de término", "Reading Insights", "Virar placas", "Letra fina" }) do
    T.ok(not all:find(gone, 1, true) and not helps:find(gone, 1, true), "saiu: " .. gone)
end
for _, f in ipairs({ "repouso_ri" }) do
    T.ok(not pcall(require, f), "sem o arquivo " .. f)
    local retired = false
    for _, r in ipairs(require("repouso_updater").RETIRED) do retired = retired or r == f .. ".lua" end
    T.ok(retired, "e a atualização o apaga")
end
for _, k in ipairs(Dashboard.REMOVED_716) do T.eq(Dashboard.DEFAULTS and Dashboard.DEFAULTS[k], nil, "sem padrão: " .. k) end

T.suite("7.16: os caminhos citados existem no menu")
for key, path in pairs(Dashboard.MENU_PATH) do
    local items, ok = m.top, true
    for i, part in ipairs(path) do
        local it = items and row(items, part)
        ok = ok and it ~= nil
        items = it and i < #path and subOf(it) or nil
    end
    T.ok(ok, key .. ": " .. table.concat(path, " › "))
end

T.suite("7.16: só as seções do modelo em uso")
for mode, want in pairs({ sheet = "Faixas do Dia em faixas", full = "Seções do Dia com capas" }) do
    plug:applyMode(mode)
    for _, scr in ipairs({ "panel", "lock" }) do
        local items = plug:modeItems(scr)
        if scr == "lock" then items = subOf(items[3]) end -- 7.27: em "Dia"
        T.eq(label(items[#items]), want, scr .. ", " .. mode)
        T.ok(#subOf(items[#items]) > 3, "com as opções dentro")
    end
end
plug:applyMode("cover")
local cm = plug:modeItems("lock")
T.eq(#cm, 3, "sem seções na Capa: a linha do Dia não aparece")
plug:applyMode("full")

T.suite("7.16: uma linha por ajuste")
local touched = 0
local tm = { updateItems = function() touched = touched + 1 end }
local cyc = plug:cycleRow("battery_saver", "Economia", { { "auto", "automática" }, { "on", "ligada" }, { "off", "desligada" } })
plug:setSetting("battery_saver", "auto")
for _, want in ipairs({ "on", "off", "auto" }) do cyc.callback(tm); T.eq(plug:getSetting("battery_saver"), want, "troca para " .. want) end
T.eq(touched, 3, "e o menu é redesenhado")
plug:setSetting("battery_saver", "valor velho")
T.eq(cyc.text_func(), "Economia: automática", "valor estranho: mostra o primeiro")
cyc.callback(tm)
T.eq(plug:getSetting("battery_saver"), "on", "e o toque segue dali")
plug:setSetting("battery_saver", nil)
local spun
local real_spin = plug.spin
plug.spin = function(_, _, key, _, min, max) spun = { key, min, max } end
local g = row(subOf(plug:_menuBooks()), "Meta diária")
plug:setSetting("daily_goal_min", 47)
T.eq(g.text_func(), "Meta diária: 47 min", "um valor já gravado continua")
g.callback(tm)
T.eq(table.concat(spun, ","), "daily_goal_min,0,240", "o toque abre a janela do número")
plug.spin = real_spin
plug:setSetting("daily_goal_min", nil)

T.suite("7.16: uma opção só para o Ink Away")
T.eq(subOf(plug:_menuHandnote()), nil, "7.24: sem o Ink Away, um toque abre o caderno")
local real_lib = Dashboard.HandnoteLock.inkAwayLibrary
Dashboard.HandnoteLock.inkAwayLibrary = function() return "/tmp/ink" end
local hn = plug:_menuHandnote().sub_item_table
Dashboard.HandnoteLock.inkAwayLibrary = real_lib
T.eq(#hn, 3, "três linhas")
local ink = hn[2]
local before = {}
for i, k in ipairs(Dashboard.INK_KEYS) do before[i] = plug:getSetting(k) end
T.ok(ink.checked_func(), "ligada de início")
ink.callback()
T.ok(not ink.checked_func() and plug:getSetting("handnote_app") == "repouso", "desligada: o caderno do Repouso")
for _, k in ipairs(Dashboard.INK_KEYS) do T.eq(plug:getSetting(k), false, "e sem " .. k) end
ink.callback()
T.ok(ink.checked_func(), "religada")
for i, k in ipairs(Dashboard.INK_KEYS) do T.eq(plug:getSetting(k), before[i], "de volta ao padrão: " .. k) end

T.suite("7.16: Atualizar tudo agora")
local got
local real_run, real_has = plug.runAction, plug.hasSources
plug.runAction = function(_, a) got = a end
plug.hasSources = function() return true end
row(plug:menuItems(), "Atualizar tudo agora").callback()
T.ok(got and got.refresh, "usa a atualização geral")
got = nil
plug.hasSources = function() return false end
T.ok(not plug:refreshEverything() and got == nil, "nada configurado: só avisa")
plug.runAction, plug.hasSources = real_run, real_has

T.suite("7.16: migração de quem usava o que saiu")
local st = Dashboard._store()
local OLD = { mode_lock = "auto", mode_panel = "auto", auto_bands = { lock = { evening = "cover" } }, lock_template_by_time = true,
    lock_tpl_evening = "quote", calendar_marker = "symbol", world_clocks = { lisboa = true }, focus_mode = true, focus_from = 22, focus_to = 7,
    rain_reminder = true, show_pace = true, reading_insights = true, sudoku_save = { a = 1 }, sudoku_best_easy = 90, schulte_best = 20,
    stand_bold = false, stand_flip = true }
local KEEP = { countdown_list = { { d = 25, m = 12, text = "Natal" } }, ics_urls = { "https://cal.exemplo/a.ics" }, weather_lat = -23.5,
    weather_lon = -46.6, weather_city = "Cidade", show_calendar_tags = true, max_events = 9, news_keep_days = 11, year_goal = 24 }
for k, v in pairs(OLD) do st:saveSetting(k, v) end
for k, v in pairs(KEEP) do st:saveSetting(k, v) end
st:saveSetting("settings_version", 16)
Dashboard._pending_mode = nil
T.eq(Dashboard.migrateSettings(), 16, "converte da versão 16")
T.eq(Dashboard._pending_mode, "keep", "e manda regravar os ajustes do modelo")
Dashboard._pending_mode = nil
T.ok(plug:applyMode("keep"), "regrava")
for _, scr in ipairs({ "lock", "panel" }) do T.eq(plug:currentMode(scr), "full", scr .. ": Dia com capas") end
T.eq(plug:lockTemplate(os.time()), "full", "o modelo normal, a qualquer hora")
for _, k in ipairs(Dashboard.REMOVED_716) do T.eq(st:readSetting(k), nil, "esquecida: " .. k) end
for k, v in pairs(KEEP) do T.eq(st:readSetting(k), v, "intacta: " .. k) end
T.eq(Dashboard.migrateSettings(), nil, "só uma vez")

T.suite("7.16: valor velho sem migração não quebra nada")
for k, v in pairs(OLD) do st:saveSetting(k, v) end
T.eq(plug:currentMode("lock"), "full", "\"auto\" lido como Dia com capas")
for _, mode in ipairs({ "standby", "screensaver" }) do
    local ok, ctx = pcall(plug.buildContext, plug, mode)
    T.ok(ok and type(ctx) == "table", mode .. ": monta o contexto " .. (ok and "" or tostring(ctx)))
    T.ok(ok and pcall(require("repouso_view").build, ctx), mode .. ": e a tela")
end
T.ok(pcall(survey), "e o menu")
T.ok(pcall(plug.runAction, plug, { game = "sudoku" }), "ação de jogo antiga: nada acontece")
for _, ev in ipairs({ "onRepousoSudoku", "onRepousoSchulte" }) do T.eq(plug[ev], nil, "gesto antigo sem função: " .. ev) end
-- cópia das configurações de uma versão antiga
T.ok(plug:importSettings('return { mode_lock = "auto", focus_mode = true, year_goal = 12 }'), "importa um arquivo antigo")
T.eq(plug:currentMode("lock"), "full", "com o modelo normal")
T.eq(st:readSetting("focus_mode"), nil, "sem a opção que saiu")
T.eq(plug:getSetting("year_goal"), 12, "e com o resto")
