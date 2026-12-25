-- 7.26: menos linhas nos menus e nas janelas. Nada do que alguém já mudou some
-- sem poder ser desfeito, e o que saiu tem outro caminho igual ou mais curto.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")
local Panels, UIManager = require("repouso_panels"), require("ui/uimanager")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
I18n.setLanguage("pt")

local function label(it) return it.text or (it.text_func and it.text_func()) or "?" end
local function subOf(it) return it.sub_item_table or (it.sub_item_table_func and it.sub_item_table_func()) end
local function row(items, start)
    for _, it in ipairs(items or {}) do if label(it):sub(1, #start) == start then return it end end
end
local function sub(...)
    local items = plug:menuItems()
    for _, part in ipairs({ ... }) do items = subOf(row(items, part) or {}) end
    return items
end
local function panelRow(page, start)
    for _, r in ipairs(Panels.panelSettingsRows(plug, page)) do if r.label:sub(1, #start) == start then return r end end
end
local KEYS = { "ics_urls", "mindwtr_url", "mindwtr_user", "mindwtr_pass", "mindwtr_cloud", "mindwtr_folder", "obsidian_vault",
    "obsidian_cloud", "obsidian_off", "panel_pages", "tap_actions", "forecast_days", "quote_lines", "safe_screensaver",
    "known_calendars", "calendar_rules", "panel_tap_close", "almanac_moon", "tasks_source", "news_groups", "theme" }
local function reset() for _, k in ipairs(KEYS) do plug:setSetting(k, nil) end end
reset()

T.suite("7.26: as linhas que só aparecem fora do padrão")
local TESTS = { "Atualização e ajuda", "Testes e diagnóstico" }
for _, c in ipairs({
    { "forecast_days", 0, 3, "Dias de previsão", "Avançado", "Clima" },
    { "quote_lines", 2, 4, "Tamanho do trecho", "Avançado", "Livros e leitura" },
    { "tap_actions", false, true, "Toques na tela", "Avançado", "Tela e letra" },
    { "panel_pages", false, true, "Páginas no painel", "Avançado", "Tela e letra" },
    { "safe_screensaver", "manual", nil, "Modo seguro", TESTS[1], TESTS[2] },
    { "known_calendars", { Casa = true }, nil, "Calendários na tela", "Avançado", "Calendário" },
    { "calendar_rules", { Casa = "hide" }, nil, "Calendários na tela", "Avançado", "Calendário" },
}) do
    local key, val, def, name = c[1], c[2], c[3], c[4]
    T.eq(row(sub(c[5], c[6]), name), nil, key .. ": no padrão, sem a linha")
    plug:setSetting(key, val)
    local it = row(sub(c[5], c[6]), name)
    T.ok(it ~= nil, key .. ": mudado, a linha está lá")
    T.eq(plug:getSetting(key), val, key .. ": e o valor é o que você deixou")
    if it and it.checked_func then
        it.callback({ item_table = {}, updateItems = function() end })
        T.eq(plug:getSetting(key) or nil, def, key .. ": um toque volta ao padrão")
        T.eq(row(sub(c[5], c[6]), name), nil, key .. ": e a linha sai")
    end
    plug:setSetting(key, nil)
end
T.eq(row(sub(TESTS[1], TESTS[2]), "Pausar"), nil, "sem a pausa: há Usar como tela de descanso")
T.ok(row(sub("Modelo da tela de descanso"), "Usar como tela de descanso") ~= nil, "que continua")

T.suite("7.26: nas janelas de ajustes também")
T.eq(panelRow("today", "Fechar com um toque"), nil, "de início, sem a linha")
plug:setSetting("panel_tap_close", true)
local win = Panels.showPanelSettings(plug, nil, nil, "today")
local r = panelRow("today", "Fechar com um toque")
T.ok(r and r.on, "ligada: a linha, marcada")
r.toggle()
T.eq(plug:getSetting("panel_tap_close"), false, "um toque desliga")
r = panelRow("today", "Fechar com um toque")
T.ok(r and not r.on, "ela fica até a janela fechar: dá para voltar atrás")
UIManager:close(win)
UIManager:close(Panels.showPanelSettings(plug, nil, nil, "today"))
local function heads(p)
    local n = 0
    local function walk(w, seen)
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if type(w.text) == "string" and w.text:gsub("%s", "") == "COFREDOOBSIDIAN" then n = n + 1 end
        for _, x in ipairs(w) do walk(x, seen) end
    end
    for _, pg in ipairs(p.pages) do walk(pg, {}) end
    UIManager:close(p)
    return n
end
for _, page in ipairs({ "today", "notes" }) do
    local p = Panels.showPanelSettings(plug, nil, nil, page)
    T.ok(p.subtitle == nil, page .. ": o título já diz de que página são os ajustes")
    UIManager:close(p)
end
T.eq(heads(Panels.showPanelSettings(plug, nil, nil, "notes")), 1, "em Notas, o grupo tem o nome")
T.eq(heads(Panels.showVaultSettings(plug)), 0, "em Cofre do Obsidian, o título da janela basta")
T.eq(panelRow("today", "Fechar com um toque"), nil, "na próxima vez, já saiu")

T.suite("7.26: Ver agora não repete as abas")
plug:setSetting("mindwtr_url", "https://dav.exemplo/m")
for _, on in ipairs({ true, false }) do
    plug:setSetting("panel_pages", on)
    local see = sub("Ver agora")
    T.eq(row(see, "Tarefas") == nil, on, "Tarefas " .. (on and "na aba" or "no menu"))
    T.eq(row(see, "Notícias") == nil, on, "Notícias " .. (on and "na aba" or "no menu"))
    for _, w in ipairs({ "Tela de descanso", "Dos seus plugins" }) do T.ok(row(see, w) ~= nil, w) end
    -- 7.28: com as abas, um toque no painel já as abre (test_v7280_telas)
    if not on then
        for _, w in ipairs({ "Agenda", "Clima", "Leitura da semana", "Bateria" }) do T.ok(row(see, w) ~= nil, w) end
    end
end
reset()

T.suite("7.26: Tarefas (Mindwtr) com um toque")
local real_choose = plug.chooseMindwtrServer
local asked = 0
plug.chooseMindwtrServer = function(_, tm) asked = asked + 1; if tm then tm:updateItems() end end
local adv = sub("Avançado")
T.eq(label(row(adv, "Tarefas")), "Tarefas (Mindwtr): nenhum servidor", "sem nada: diz isso")
T.eq(subOf(row(adv, "Tarefas")), nil, "sem submenu")
-- um menu de verdade: quem volta à configuração à mão vê o submenu na hora
local tm = { item_table = adv, updateItems = function() end }
plug:setSetting("mindwtr_user", "u")
row(adv, "Tarefas").callback(tm)
T.eq(asked, 1, "o toque escolhe o servidor")
T.eq(#subOf(row(tm.item_table, "Tarefas")), 4, "com algo preenchido à mão: as quatro linhas")
plug:setSetting("mindwtr_cloud", { name = "Koofr", address = "https://k" }); plug:setSetting("mindwtr_folder", "/m")
T.eq(label(row(sub("Avançado"), "Tarefas")), "Tarefas (Mindwtr): Koofr · /m", "com servidor: qual e onde")
T.eq(plug:getSetting("mindwtr_user"), "u", "o que estava preenchido continua guardado")
for lang, want in pairs({ en = "Tasks (Mindwtr): no server", es = "Tareas (Mindwtr): ningún servidor" }) do
    reset(); I18n.setLanguage(lang)
    local m = {}
    plug:addToMainMenu(m)
    local a = subOf(row(m.repouso.sub_item_table, lang == "en" and "Advanced" or "Avanzado"))
    T.eq(label(a[2]), want, lang)
end
I18n.setLanguage("pt")
plug.chooseMindwtrServer = real_choose

T.suite("7.26: o cofre abre os ajustes da página Notas")
reset()
local vault = row(sub("Avançado"), "Cofre do Obsidian")
T.eq(subOf(vault), nil, "sem submenu")
T.eq(panelRow("notes", "Esquecer a pasta"), nil, "sem pasta: nada a esquecer")
plug:setSetting("obsidian_vault", "/tmp/cofre"); plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://k" })
S.shown = {}
local redrawn = 0
vault.callback({ updateItems = function() redrawn = redrawn + 1 end })
local w = S.shown[#S.shown]
T.eq(w.title, "Cofre do Obsidian", "a janela")
UIManager:close(w); if w.onCloseWidget then w:onCloseWidget() end
T.ok(redrawn >= 1, "ao fechar, a linha do menu se atualiza")
for _, l in ipairs({ "Pasta no Kindle", "Servidor WebDAV", "Sincronizar agora", "Esquecer a pasta", "Integração" }) do
    T.ok(panelRow("notes", l) ~= nil, l)
end
T.eq(panelRow("notes", "Cofre no servidor"), nil, "o cofre no servidor está em Notas › Cofre")
plug:setSetting("panel_pages", false)
T.ok(panelRow("notes", "Cofre no servidor") ~= nil, "sem as abas, aqui")
S.shown = {}
panelRow("notes", "Esquecer a pasta").action()
local ask = S.shown[#S.shown]
T.eq(plug:getSetting("obsidian_vault"), "/tmp/cofre", "pergunta antes")
ask.ok_callback()
T.eq(plug:getSetting("obsidian_vault"), nil, "e esquece")
T.ok(plug:vaultCloudRef() ~= nil, "o servidor continua")
reset()

T.suite("7.26: o tema não é trocado sem aviso no Relógio do painel")
plug:setSetting("theme", "sun")
S.shown = {}
plug:showClockPicker()
local n = 0
for _, line in ipairs(S.shown[#S.shown].buttons) do
    for _, b in ipairs(line) do if tostring(b.text):find("tema", 1, true) then n = n + 1 end end
end
T.eq(n, 0, "sem o botão")
T.eq(plug:getSetting("theme"), "sun", "o automático continua")
reset()

T.suite("7.26: o cartão Repouso")
local D = require("repouso_cards_data")
local shown = {}
local cfg = {}
local ctx = { config = { get = function(_, k) return cfg[k] end, set = function(_, k, v) cfg[k] = v end,
    delete = function(_, k) cfg[k] = nil end } }
local function fields()
    S.shown = {}
    require("repouso_cards").settings(ctx, "Repouso", D.today.fields)
    shown = {}
    for _, line in ipairs(S.shown[#S.shown].buttons) do shown[#shown + 1] = line[1].text end
    return "|" .. table.concat(shown, "|") .. "|"
end
T.ok(not fields():find("O clima", 1, true) and shown[1]:find("^Itens"), "de início, sem as três chaves")
cfg.weather = false
T.ok(fields():find("|O clima:  não|", 1, true) ~= nil, "desligada antes: a linha fica")
T.eq(fields():find("As tarefas", 1, true), nil, "só ela")

T.suite("7.26: a lista de modelos sem o que já está coberto")
local keep = { lock = plug:getSetting("mode_lock"), panel = plug:getSetting("mode_panel"), day = plug:getSetting("auto_day") }
local function keys(scr)
    local out = {}
    for _, m in ipairs(plug:modeList(scr)) do out[#out + 1] = m.key end
    return table.concat(out, " ")
end
plug:applyMode("full")
local LOCK, PANEL = "smart sheet full reading cover calm handnote month", "sheet full reading"
T.eq(keys("lock"), LOCK, "descanso: a Automática primeiro, sem o Compromisso")
T.eq(keys("panel"), PANEL, "painel: sem Só a capa, Grifo e Nota à mão")
for _, c in ipairs({ { "lock", "agenda" }, { "panel", "cover" }, { "panel", "calm" }, { "panel", "handnote" },
    { "panel", "agenda" }, { "panel", "month" } }) do
    local scr, key = c[1], c[2]
    local name = scr .. " " .. key
    -- como chega a quem já o usa: gravado, ou num arquivo de configurações
    T.ok(plug:importSettings(string.format('return { mode_%s = "%s" }', scr, key)), name .. ": importa")
    T.eq(plug:currentMode(scr), key, name .. ": continua em uso")
    T.ok((" " .. keys(scr) .. " "):find(" " .. key .. " ", 1, true) ~= nil, name .. ": e na lista")
    local on, off
    local its = plug:modeItems(scr)
    if scr == "lock" then its = subOf(its[#its]) end -- 7.27: em "Sempre o mesmo"
    for _, it in ipairs(its) do
        if it.radio and it.checked_func() then on = it elseif it.text == "Livro" then off = it end
    end
    T.eq(on and on.text, Dashboard.modeFullName(Dashboard.MODE_BY_KEY[key]), name .. ": marcado")
    T.ok(plug:modeLabel(scr):find(on.text, 1, true) ~= nil, name .. ": e no nome do menu")
    T.ok(pcall(plug.buildContext, plug, scr == "lock" and "screensaver" or "standby"), name .. ": a tela monta")
    off.callback()
    T.eq(plug:currentMode(scr), "reading", name .. ": outro escolhido")
    T.eq(keys(scr), scr == "lock" and LOCK or PANEL, name .. ": sai da lista")
end
T.eq(Dashboard.modeFullName(Dashboard.MODE_BY_KEY.agenda), "Compromisso", "sem \"Destaque ·\" na frente")
S.shown = {}
plug:applyMode("agenda", nil, "panel")
plug:showPanelMore({})
local found
for _, line in ipairs(S.shown[#S.shown].buttons) do
    for _, b in ipairs(line) do if tostring(b.text):find("^Modelo: Compromisso") then found = true end end
end
T.ok(found, "em Mais, o nome do modelo")
plug:setSetting("mode_lock", keep.lock); plug:setSetting("mode_panel", keep.panel); plug:setSetting("auto_day", keep.day)
plug:applyModes()
