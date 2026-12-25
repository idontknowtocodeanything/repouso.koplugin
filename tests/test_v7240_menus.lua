-- 7.24: menus mais curtos (uma tela por lista), cada ajuste num lugar só, os
-- botões das janelas mais altos e a chave da nota à mão que saiu do menu.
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
    for _, part in ipairs({ ... }) do items = subOf(row(items, part)) end
    return items
end
local function walk(items, fn, path)
    for _, it in ipairs(items or {}) do
        local p = path and (path .. " › " .. label(it)) or label(it)
        fn(it, p)
        local s = subOf(it)
        if s then walk(s, fn, p) end
    end
end
local KEYS = { "ics_urls", "mindwtr_url", "mindwtr_user", "mindwtr_pass", "mindwtr_cloud", "obsidian_vault", "obsidian_cloud",
    "obsidian_off", "panel_pages", "theme", "night_from", "night_to", "battery_saver", "panel_clock_step", "weather_alerts",
    "screensaver_enabled", "pirate_key", "weather_provider", "show_holidays", "tap_actions", "never_suggest", "day_panel" }
local function reset() for _, k in ipairs(KEYS) do plug:setSetting(k, nil) end end
local function full()
    plug:setSetting("ics_urls", { "https://cal.exemplo/a.ics" })
    plug:setSetting("mindwtr_url", "https://dav.exemplo/m"); plug:setSetting("mindwtr_user", "u")
    plug:setSetting("mindwtr_pass", "p"); plug:setSetting("obsidian_vault", "/tmp/cofre")
    plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://dav.exemplo" })
end

T.suite("7.24: o menu principal cabe numa tela")
reset()
local want = { "Abrir o painel", "Modelo do painel", "Modelo da tela de descanso", "Relógio de mesa", "Notas à mão", "Ver agora",
    "Configuração guiada…", "Economia de bateria: automática", "Avançado", "Atualização e ajuda" }
for round = 1, 2 do
    local top = plug:menuItems()
    T.eq(#top, 10, "dez linhas")
    for i, w in ipairs(want) do T.eq(label(top[i]):sub(1, #w), w, i .. ": " .. w) end
    local n = 0
    walk(top, function(_, p) if p:find("Configuração guiada", 1, true) then n = n + 1 end end)
    T.eq(n, 1, "a configuração guiada num lugar só")
    if round == 1 then full(); want[7] = "Atualizar tudo agora" end
end
T.ok(row(sub("Atualização e ajuda"), "Configuração guiada…") ~= nil, "configurado: ela vai para a ajuda")
local wizard, refreshed = 0, 0
local real_w, real_r = plug.startWizard, plug.refreshEverything
plug.startWizard = function() wizard = wizard + 1 end
plug.refreshEverything = function() refreshed = refreshed + 1 end
row(plug:menuItems(), "Atualizar tudo agora").callback({ closeMenu = function() end })
reset()
row(plug:menuItems(), "Configuração guiada…").callback({ closeMenu = function() end })
T.eq(wizard .. "," .. refreshed, "1,1", "cada uma faz a sua parte")
plug.startWizard, plug.refreshEverything = real_w, real_r

T.suite("7.24: nenhuma lista passa de uma tela (só as seções do modelo)")
full()
for _, mode in ipairs({ "full", "sheet", "cover" }) do
    plug:applyMode(mode)
    local long = {}
    walk(plug:menuItems(), function(it, p)
        local s = subOf(it)
        if s and #s > (s.max_per_page or 10) and not p:find("› Seções ", 1, true) then long[#long + 1] = p .. " " .. #s end
    end)
    T.eq(table.concat(long, "|"), "", mode)
end
plug:applyMode("full")
local gone = {}
walk(plug:menuItems(), function(it, p)
    if it.enabled_func and not it.enabled_func() then gone[#gone + 1] = p end
end)
T.eq(table.concat(gone, "|"), "", "nenhuma linha apagada: a que não vale não aparece")

T.suite("7.24: Economia de bateria")
reset()
-- 7.30: o nível e a hora do painel só aparecem para quem os mudou
plug:setSetting("battery_saver_below", 40); plug:setSetting("panel_clock_step", 5)
local bat = sub("Economia de bateria")
T.eq(label(bat[1]), "Economia: automática", "a primeira linha é a chave dela")
T.ok(row(bat, "Economia automática a partir de") ~= nil, "automática: o nível")
-- um menu de verdade: a linha que passou a valer aparece na hora
local tm = { item_table = bat, n = 0 }
function tm:updateItems() self.n = self.n + 1 end
bat[1].callback(tm)
T.eq(plug:getSetting("battery_saver"), "on", "um toque liga")
T.eq(tm.n, 1, "o menu é redesenhado uma vez")
T.ok(tm.item_table ~= bat and label(tm.item_table[1]) == "Economia: ligada", "com as linhas novas")
T.eq(row(tm.item_table, "Economia automática a partir de"), nil, "sem o nível, que não vale")
tm.item_table[1].callback(tm)
T.eq(plug:getSetting("battery_saver"), "off", "e o toque seguinte, na mesma lista, desliga")
tm.item_table[1].callback(tm)
T.ok(row(tm.item_table, "Economia automática a partir de") ~= nil, "de volta à automática: o nível volta")
local proxy
local probe = plug:liveMenu({ text = "x" }, function(live) proxy = live; return {} end)
probe.sub_item_table_func()
local late = proxy(tm) -- um diálogo aberto daqui, que atualiza o menu ao fechar
local elsewhere = { "outra lista" }
tm.item_table = elsewhere
late:updateItems()
T.ok(tm.item_table == elsewhere, "quem já saiu da lista não é puxado de volta")
T.eq(label(row(plug:menuItems(), "Economia de bateria")), "Economia de bateria: automática", "o estado no menu principal")
plug:setSetting("panel_clock_step", 15)
T.eq(label(row(bat, "Hora do painel")), "Hora do painel: a cada 15 min", "um valor já gravado continua")
plug:setSetting("panel_clock_step", nil); plug:setSetting("battery_saver_below", nil)
for _, r in ipairs({ "Modo viagem", "Painel aberto" }) do T.ok(row(bat, r) ~= nil, r) end

T.suite("7.24: a chave da tela de descanso")
local lock = sub("Modelo da tela de descanso")
T.eq(label(lock[1]), "Usar como tela de descanso", "primeira linha do modelo")
T.eq(row(sub("Modelo do painel"), "Usar como"), nil, "e só lá")
plug:setSetting("screensaver_enabled", false)
T.eq(label(row(plug:menuItems(), "Modelo da tela de descanso")), "Modelo da tela de descanso: desligada", "desligada: o menu principal diz")
T.ok(not lock[1].checked_func(), "e a linha fica sem a marca")
lock[1].callback()
T.ok(plug:getSetting("screensaver_enabled"), "um toque liga de novo")

T.suite("7.24: o tema numa janela")
reset()
local shown, spin
local real_show = UIManager.show
UIManager.show = function(_, w) shown = w end
package.loaded["ui/widget/doublespinwidget"] = { new = function(_, o) spin = o; return o end }
plug:setSetting("theme", "night_hours"); plug:setSetting("night_from", 22); plug:setSetting("night_to", 6)
local theme = plug:themeRow()
T.eq(label(theme), "Tema: escuro das 22 h às 6 h", "o horário gravado aparece")
theme.callback({ updateItems = function() end })
T.eq(#shown.buttons, 6, "cinco opções e Cancelar")
local real_close = UIManager.close
UIManager.close = function() end
shown.buttons[2][1].callback()
T.eq(plug:getSetting("theme"), "light", "um toque escolhe")
T.eq(spin, nil, "sem perguntar as horas")
theme.callback({ updateItems = function() end })
shown.buttons[5][1].callback()
T.eq(plug:getSetting("theme"), "night_hours", "horário fixo")
T.ok(spin and spin.left_value == 22 and spin.right_value == 6, "e pergunta as horas, com as de antes")
spin.callback(20, 8)
T.eq(label(theme), "Tema: escuro das 20 h às 8 h", "as novas valem")
UIManager.close, UIManager.show = real_close, real_show
package.loaded["ui/widget/doublespinwidget"] = nil

T.suite("7.24: só o que vale agora")
reset()
T.eq(row(sub("Avançado", "Clima"), "Fonte"), nil, "sem chave, só há uma fonte do clima")
plug:setSetting("pirate_key", "abc")
T.ok(row(sub("Avançado", "Clima"), "Fonte") ~= nil, "com chave, a escolha")
plug:setSetting("pirate_key", nil); plug:setSetting("weather_provider", "pirate")
T.ok(row(sub("Avançado", "Clima"), "Fonte") ~= nil, "fonte já escolhida à mão: continua à vista")
plug:setSetting("weather_alerts", false)
T.eq(row(sub("Avançado", "Clima"), "Calor"), nil, "sem o aviso, sem os limites")
plug:setSetting("mindwtr_url", "https://dav.exemplo/m")
T.ok(row(sub("Avançado", "Tarefas"), "Senha") ~= nil, "preenchido à mão: a pasta, o usuário e a senha")
plug:setSetting("mindwtr_cloud", { name = "K", address = "https://k" })
T.eq(sub("Avançado", "Tarefas"), nil, "com servidor: um toque o escolhe")
plug:setSetting("obsidian_off", true)
T.eq(#Panels.panelSettingsRows(plug, "notes"), 1, "cofre desligado: só a chave")
plug:setSetting("obsidian_off", nil)
plug:setSetting("show_holidays", false)
T.eq(row(sub("Avançado", "Calendário"), "Feriados estaduais"), nil, "sem feriados: sem os do estado")
reset()

T.suite("7.24: Ajustes do painel")
local function labels(page)
    local out = {}
    for _, r in ipairs(Panels.panelSettingsRows(plug, page)) do out[#out + 1] = r.label end
    return "|" .. table.concat(out, "|") .. "|"
end
plug:applyMode("full")
local today = labels("today")
T.ok(not today:find("Modelo do painel", 1, true) and today:find("Modelo da tela de descanso", 1, true), "o modelo do painel fica em Mais")
T.ok(not today:find("a cada", 1, true), "a hora do painel, em Economia de bateria")
T.ok(not today:find("Lua", 1, true), "sem a faixa do sol e da lua, nada dela")
plug:applyMode("sheet", nil, "panel")
plug:setSetting("day_panel", { "weather", "almanac" }); plug:applyModes()
T.eq(labels("today"):find("|Lua|", 1, true), nil, "7.26: com a faixa, só as linhas que você desligou")
plug:setSetting("almanac_moon", false)
T.ok(labels("today"):find("|Lua|", 1, true) and not labels("today"):find("|Sol|", 1, true), "com a faixa, as linhas dela")
plug:setSetting("almanac_moon", nil)
plug:setSetting("day_panel", nil); plug:applyMode("full")
local week = labels("week")
T.ok(week:find("|Local do evento|", 1, true) and not week:find("recusados", 1, true), "Semana: o local; os recusados em Calendário")

T.suite("7.24: sem as páginas do painel, tudo continua no menu")
local ROWS = { -- o que só a janela de ajustes das páginas teria
    { "Resumo da manhã", "Tela e letra" }, { "Relógio do painel", "Tela e letra" }, { "Local do evento", "Calendário" },
    { "Calendário de cada evento", "Calendário" }, { "Feriados nacionais", "Calendário" },
    { "Tarefas com prazo na agenda", "Tarefas" },
}
for _, r in ipairs(ROWS) do T.eq(row(sub("Avançado", r[2]), r[1]), nil, "com as páginas, só nelas: " .. r[1]) end
T.eq(row(sub("Avançado", "Tela e letra"), "Páginas no painel"), nil, "7.26: ligadas, sem a chave")
plug:setSetting("panel_pages", false)
local tmenu = { item_table = sub("Avançado", "Tela e letra"), updateItems = function() end }
T.ok(row(tmenu.item_table, "Resumo da manhã") ~= nil, "e as linhas aparecem na mesma lista")
for _, r in ipairs(ROWS) do
    local it = row(sub("Avançado", r[2]), r[1])
    T.ok(it ~= nil, "sem as páginas: " .. r[1])
    if it and it.checked_func then
        local v = it.checked_func()
        it.callback(); T.ok(it.checked_func() ~= v, "e funciona"); it.callback()
    end
end
for _, r in ipairs({ "Modelo do painel", "Modelo da tela de descanso", "Economia de bateria" }) do
    T.ok(row(plug:menuItems(), r) ~= nil, "no menu principal: " .. r)
end
row(tmenu.item_table, "Páginas no painel").callback(tmenu)
T.ok(plug:getSetting("panel_pages") ~= false, "religa")
reset()

T.suite("7.24: em inglês e espanhol, sem sobras")
full()
for _, lang in ipairs({ "en", "es" }) do
    I18n.setLanguage(lang)
    local m = {}
    plug:addToMainMenu(m)
    local left = {}
    walk(m.repouso.sub_item_table, function(it)
        local l = label(it)
        for _, w in ipairs({ "Usuário", "Senha", "Economia", "Hora do", "escuro", "Voltar", "Usar como tela", "minuto$" }) do
            if l:find(w) and not (lang == "es" and l:find("minuto$")) then left[#left + 1] = l end
        end
    end)
    T.eq(table.concat(left, "|"), "", lang)
    local wt = table.concat(plug:wizardSteps(), "\n")
    T.ok(not wt:find("Cidade", 1, true) and not wt:find("nenhum", 1, true), lang .. ": a configuração guiada")
    -- o submenu remontado por um toque também sai traduzido
    local b = row(m.repouso.sub_item_table, lang == "en" and "Battery saver" or "Ahorro de batería")
    local list = subOf(b)
    local menu = { item_table = list, updateItems = function() end }
    list[1].callback(menu)
    T.ok(menu.item_table ~= list and label(menu.item_table[1]):find(lang == "en" and "^Saver: on" or "^Ahorro: activado") ~= nil,
        lang .. ": " .. label(menu.item_table[1]))
    plug:setSetting("battery_saver", nil)
end
I18n.setLanguage("pt")
reset()

T.suite("7.24: botões de 54 px nas janelas de escolha")
local popup = require("repouso_popup")
local tall = 0
local real_tall = popup.tall
popup.tall = function(rows) tall = tall + 1; return real_tall(rows) end
UIManager.show = function() end
plug:choose(nil, "theme", "Tema", { { "auto", "Seguir o modo noturno" } })
T.eq(tall, 1, "a janela de escolha")
UIManager.show, popup.tall = real_show, real_tall
for _, f in ipairs({ "lib/repouso_cards.lua", "lib/repouso_cards_data.lua" }) do
    local h = io.open(f); local src = h:read("*a"); h:close()
    T.ok(src:find('require("repouso_popup").tall(buttons)', 1, true) ~= nil, "os cartões: " .. f)
end

T.suite("7.24: \"‹ Voltar\" à esquerda, Apagar por último e o menu Noite")
do
    local h = io.open("lib/repouso_panels_vaultlocal.lua"); local src = h:read("*a"); h:close()
    T.ok(not src:find('buttons[#buttons + 1] = { text = T("‹ Voltar")', 1, true) and not src:find('row2[#row2 + 1] = { text = T("‹ Voltar")', 1, true),
        "‹ Voltar é o primeiro")
    local Day = require("repouso_standday")
    local vals = {}
    local fake = { plugin = plug, get = function(_, k) return vals[k] end }
    local off = Day.menuRows(fake)
    T.eq(#off, 2, "noite desligada: a chave e ‹ Voltar")
    T.ok(off[1][1].on and off[2][1].back, "com a escolha à vista")
    vals.stand_night = true
    local on = Day.menuRows(fake)
    T.ok(#on >= 5 and on[2][2].id == "from" and on[3][2].id == "to", "ligada: as horas")
    T.ok(on[#on - 1][1].id == "step" and on[#on][1].back, "a linha dos 5 minutos e ‹ Voltar")
end

-- A nota à mão na tela de descanso: a chave que saiu -------------------------
local st = Dashboard._store()
local NOTE = { "lock_handnote", "hide_on_lock", "hide_on_panel", "custom_lock", "custom_panel", "day_lock", "day_panel",
    "mode_lock", "mode_panel", "lock_template", "settings_version" }
local before = {}
for _, k in ipairs(NOTE) do before[k] = st:readSetting(k) end
local function setup(t)
    for _, k in ipairs(NOTE) do st:delSetting(k) end
    for k, v in pairs(t) do st:saveSetting(k, v) end
    Dashboard._pending_mode = nil
    Dashboard.loadCustom(function(k) return st:readSetting(k) end)
end
local function has(list) for _, k in ipairs(list or {}) do if k == "handnote" then return true end end return false end
local function start() -- como em main.lua, ao abrir o KOReader
    local from = Dashboard.migrateSettings()
    if Dashboard._pending_mode then
        local m = Dashboard._pending_mode
        Dashboard._pending_mode = nil
        plug:applyMode(m)
    end
    return from
end
local function onLock() return plug:shows("screensaver", "handnote") end
local NO_NOTE = { "weather", "agenda", "tasks" }

T.suite("7.24: quem já usava continua no caderno do Repouso")
st:delSetting("handnote_app"); st:delSetting("handnote_to_inkaway")
setup({ settings_version = 17, mode_lock = "full", mode_panel = "full" }); start()
T.eq(st:readSetting("handnote_app"), "repouso", "atualizou: o caderno que já abria")
T.eq(st:readSetting("handnote_to_inkaway"), nil, "e as notas seguem indo para o Ink Away")
plug:setInkAway(true)
start()
T.eq(st:readSetting("handnote_app"), nil, "quem ligou o Ink Away fica com ele")
T.suite("7.24: a nota à mão: a chave desligada vira a seção desligada")
setup({ settings_version = 17, mode_lock = "full", mode_panel = "full", lock_handnote = false, hide_on_lock = {} })
T.eq(start(), 17, "só a chave desligada: converte")
T.ok(not onLock(), "continua escondida")
T.ok(st:readSetting("custom_lock") ~= nil and not has(st:readSetting("custom_lock")), "a seção fica desligada")
T.eq(#st:readSetting("custom_lock"), 8, "as outras oito seções continuam")
local copy = table.concat(st:readSetting("custom_lock"), ",")
plug:applyModes()
T.ok(not onLock(), "e depois de regravar o modelo também")
for _, mode in ipairs({ "sheet", "cover", "full" }) do
    plug:applyMode(mode)
    T.ok(not onLock(), "e ao trocar para " .. mode)
end
st:saveSetting("settings_version", 17)
start()
T.eq(table.concat(st:readSetting("custom_lock"), ","), copy, "rodar de novo dá no mesmo")
T.eq(start(), nil, "e só converte uma vez")
-- ligar pela seção mostra
plug:setSettings({ custom_lock = { "weather", "handnote" } }); plug:applyModes()
T.ok(onLock(), "ligar a seção mostra a nota")
T.eq(start(), nil, "e o próximo início")
T.ok(onLock(), "não a esconde")

setup({ settings_version = 17, mode_lock = "full", mode_panel = "full", lock_handnote = true, custom_lock = NO_NOTE,
    hide_on_lock = { handnote = true } })
start()
T.ok(not onLock(), "só a seção desligada: continua escondida")
T.eq(table.concat(st:readSetting("custom_lock"), ","), "weather,agenda,tasks", "e a lista não muda")

setup({ settings_version = 17, mode_lock = "full", mode_panel = "full", lock_handnote = false, custom_lock = NO_NOTE,
    hide_on_lock = { handnote = true } })
start(); plug:applyModes()
T.ok(not onLock(), "as duas desligadas: escondida")
T.eq(table.concat(st:readSetting("custom_lock"), ","), "weather,agenda,tasks", "e a lista não muda")

setup({ settings_version = 17, mode_lock = "full", mode_panel = "full", lock_handnote = true })
start()
T.ok(onLock(), "nenhuma desligada: continua aparecendo")
T.eq(st:readSetting("custom_lock"), nil, "sem gravar lista nenhuma")

setup({ mode_lock = "full", mode_panel = "full" })
start()
T.ok(onLock(), "instalação nova: o padrão")
T.eq(st:readSetting("custom_lock"), nil, "sem lista gravada")
T.eq(st:readSetting("settings_version"), Dashboard.SETTINGS_VERSION, "na versão atual")

T.suite("7.24: a nota à mão: outros modelos")
setup({ settings_version = 17, mode_lock = "sheet", mode_panel = "full", lock_handnote = false,
    day_lock = { "weather", "handnote", "agenda" } })
start(); plug:applyModes()
T.ok(not onLock(), "Dia em faixas: escondida")
T.eq(table.concat(st:readSetting("day_lock"), ","), "weather,agenda", "sem a faixa dela")
for _, key in ipairs({ false, true }) do
    setup({ settings_version = 17, mode_lock = "handnote", lock_template = "handnote", mode_panel = "full", lock_handnote = key })
    for _, when in ipairs({ "ao atualizar", "depois de regravar" }) do
        if when == "ao atualizar" then start() else plug:applyModes() end
        T.ok(plug:currentMode("lock") == "handnote" and plug:currentLockTemplate() == "handnote" and onLock(),
            "o modelo Nota à mão fica, com a nota, chave " .. tostring(key) .. ", " .. when)
        T.ok(key or not plug:shows("standby", "handnote"), "e nada novo no painel")
    end
    plug:applyMode("full", nil, "lock")
    T.eq(onLock(), key, "ao passar para o Dia com capas, vale o que a chave dizia")
end
for mode, list in pairs({ full = "custom_panel", sheet = "day_panel" }) do
    for _, lm in ipairs({ "full", "handnote" }) do
        setup({ settings_version = 17, mode_lock = lm, mode_panel = mode, lock_handnote = false, [list] = { "weather", "handnote" } })
        start()
        T.ok(not plug:shows("standby", "handnote"), "painel " .. mode .. ": a chave a escondia, continua escondida")
        plug:applyModes()
        T.ok(not plug:shows("standby", "handnote"), "também depois de regravar")
        T.eq(table.concat(st:readSetting(list), ","), "weather", "sem a seção marcada à toa")
    end
end
setup({ settings_version = 17, mode_lock = "full", mode_panel = "handnote", lock_handnote = false })
start(); plug:applyModes()
T.ok(plug:panelTemplate() == "handnote" and not onLock(), "o modelo Nota à mão do painel também fica, sem mexer na tela de descanso")

T.suite("7.24: a nota à mão: de volta à 7.23 e de novo aqui")
setup({ settings_version = 17, mode_lock = "full", mode_panel = "full", lock_handnote = false })
start()
-- a 7.23 não converte nada (a versão gravada é maior) e regrava pelos mesmos modelos
T.ok(st:readSetting("settings_version") >= 17, "a 7.23 aceita o arquivo")
plug:applyModes()
T.ok(not onLock(), "lá, continua escondida")
-- lá, a pessoa liga a seção e desliga a chave; depois atualiza outra vez
st:saveSetting("custom_lock", { "weather", "handnote" }); st:saveSetting("lock_handnote", false); st:saveSetting("hide_on_lock", {})
T.eq(start(), nil, "nada a converter")
T.ok(not onLock(), "e a nota não volta")
plug:applyModes()
T.ok(not onLock() and not has(st:readSetting("custom_lock")), "nem depois de regravar")

setup({ settings_version = 18, mode_lock = "cover", mode_panel = "full", lock_handnote = false, custom_panel = { "weather", "handnote" } })
start(); plug:applyModes()
T.ok(not plug:shows("standby", "handnote"), "o mesmo no painel")

T.suite("7.24: a mesma letra e altura nos quadros")
local talls = require("repouso_popup").tall({ { { text = "a" }, { text = "b", height = 70, font_face = "x.ttf" } } })[1]
T.eq(talls[1].font_face, (require("repouso_view").resolveFonts()), "a letra das janelas")
T.ok(talls[1].height >= 50 and talls[2].height == 70 and talls[2].font_face == "x.ttf", "o que o botão já diz fica")

T.suite("7.24: a nota à mão: arquivo exportado")
setup({ settings_version = Dashboard.SETTINGS_VERSION, mode_lock = "full", mode_panel = "full", lock_handnote = true })
T.ok(plug:importSettings('return { mode_lock = "full", lock_handnote = false }'), "importa um arquivo da 7.23")
plug:applyModes()
T.ok(not onLock(), "quem a tinha escondido continua sem ela")

for _, k in ipairs(NOTE) do if before[k] == nil then st:delSetting(k) else st:saveSetting(k, before[k]) end end
Dashboard.loadCustom(function(k) return st:readSetting(k) end)
