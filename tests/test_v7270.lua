-- 7.27: Automatic with three settings, the small hours and the why in Diagnostics.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")
local Panels, Store = require("repouso_panels"), require("repouso_calendarstore")
I18n.setLanguage("pt")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local st = Dashboard._store()
local saved = {}
for k, v in pairs(st.data or {}) do saved[k] = v end
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h or 0, min = m or 0 } end
local real_time = os.time
local function clock(t) os.time = function(x) if x then return real_time(x) end return t end end -- luacheck: ignore
local reading, events, asked = false, {}, nil
plug.isReading = function() return reading end
plug.calendarUrls = function() return { "x" }, {} end
local up0 = Store.upcoming
Store.upcoming = function(_, _, days) asked = days; return { unpack(events) } end
plug.tasksSource = function() return nil end
plug:setSetting("show_holidays", false)
local function lock() return plug:buildContext("screensaver") end
local function names(l) local o = {}; for _, e in ipairs(l) do o[#o + 1] = e.summary end return table.concat(o, ",") end

T.suite("7.27: livro aberto")
clock(at(22, 10))
plug:applyMode("sheet", nil, "lock"); plug:applyMode("smart", nil, "lock"); plug:setAutoBook("reading")
reading = true
T.eq(lock().template, "reading", "com detalhes")
plug:setAutoBook("cover"); T.eq(lock().template, "cover", "só a capa")
T.ok(not plug:usesReadingTemplate(), "sem os preparos dos personagens")
T.eq(plug:getSetting("lock_template"), "sheet", "gravado: o Dia")
plug:setAutoBook("day"); T.eq(lock().template, "sheet", "o Dia")
events = { { start = at(22, 12), finish = at(22, 13), summary = "Dentista" } }
T.eq(lock().template, "minimal", "o compromisso perto vem antes")
events, reading = {}, false
plug:setAutoBook("cover"); T.eq(lock().template, "sheet", "sem livro: o Dia")
local order, real = {}, plug.buildContext
plug.buildContext = function(p, m) local x = real(p, m); order[#order + 1] = x.template; return x end
reading = true; plug:lockSnapshotContext()
T.eq(table.concat(order, " "), "minimal cover sheet", "o retrato: só os que podem sair")
plug:setAutoBook("day"); order = {}; plug:lockSnapshotContext()
T.eq(table.concat(order, " "), "minimal sheet", "com o Dia: dois")
plug.buildContext, reading = nil, false
plug:setAutoBook("cover"); plug:setAutoBook("reading"); T.eq(plug:getSetting("auto_book"), "reading", "gravado, para ir no arquivo de configurações")
plug:applyMode("cover", nil, "lock"); plug:applyMode("smart", nil, "lock")
T.eq(plug:autoBookKey(), "cover", "quem vem de Só a capa continua com ela")
plug:applyMode("calm", nil, "lock"); plug:applyMode("smart", nil, "lock")
T.eq(plug:autoBookKey(), "cover", "passou pelo Grifo: lembra")
plug:applyMode("reading", nil, "lock"); plug:applyMode("smart", nil, "lock")
T.eq(plug:autoBookKey(), "reading", "quem vem do Livro, com os detalhes")
plug:setSetting("auto_book", "xyz"); T.eq(plug:autoBookKey(), "reading", "valor estranho: com detalhes")
plug:setSetting("auto_book", nil)
plug:setLockDay("full"); T.eq(plug:currentMode("lock") .. " " .. lock().template, "smart full", "o Dia com capas, ainda na Automática")
plug:setLockDay("sheet")

T.suite("7.27: a madrugada")
local function allday(t, d) return { start = at(d), finish = at(d + 1), all_day = true, summary = t } end
clock(at(22, 23)); plug:setSetting("days_ahead", 1)
events = { allday("Feriado", 22), { start = at(23, 0, 30), finish = at(23, 2), summary = "Voo" } }
local c = lock()
T.ok(c.template == "minimal" and names(c.events):find("Voo"), "às 23 h, o voo das 0h30")
T.eq(asked, 1, "com 1 dia à frente, amanhã já entra (7.32: hoje mais 1 dia inteiro)")
T.ok(plug:autoLockText():find("Compromisso, às 23:00 (compromisso às 00:30)", 1, true), "o Diagnóstico diz por quê")
events = { { start = at(23, 9), finish = at(23, 10), summary = "Aula" } }
T.eq(names(lock().events), "Aula", "à noite, amanhã, também com 1 dia à frente")
clock(at(22, 10)); lock(); T.eq(asked, 1, "de dia, só o que você pediu")
T.eq(plug:getSetting("days_ahead"), 1, "o ajuste não muda")
T.ok(plug:autoLockText():find("Dia · Em faixas, às 10:00 (nenhum compromisso", 1, true), "o Dia, e por quê")
T.ok(not plug:autoLockText():find("Aula", 1, true), "sem o nome de nenhum compromisso")
plug:setSetting("days_ahead", nil)
plug:applyMode("calm", nil, "lock"); T.eq(plug:autoLockText(), nil, "modelo fixo: sem a linha")

T.suite("7.27: menu e janela")
local function text(it) return it.text or it.text_func() end
local function lines(l) local o = {}; for _, it in ipairs(l) do o[#o + 1] = text(it) end return table.concat(o, "|") end
T.eq(lines(plug:modeItems("lock")), "Usar como tela de descanso|Automática · o mais útil na hora|Sempre o mesmo: Grifo",
    "modelo fixo: só o que vale")
local tm = { item_table = plug:modeItems("lock"), updateItems = function(s) s.n = (s.n or 0) + 1 end }
tm.item_table[2].callback(tm)
T.ok(tm.n == 1 and #tm.item_table == 5 and plug:currentMode("lock") == "smart", "Automática: as linhas dela aparecem na hora")
local fixed = tm.item_table[5].sub_item_table_func()
T.eq(lines(fixed), "Dia · Em faixas|Dia · Com capas|Livro|Livro · Só a capa|Grifo|Nota à mão|Calendário|Seções (só nos modelos Dia)",
    "7.32: os dois Dias, e as partes do Dia fixo")
local parts = table.remove(fixed)
T.ok(not parts.enabled_func(), "na Automática, as partes ficam na linha Dia")
for _, it in ipairs(fixed) do it.callback(); T.ok(it.checked_func() and pcall(lock), text(it) .. ": fixo") end
plug:applyMode("smart", nil, "lock"); plug:setLockDay("sheet")
fixed[1].callback()
T.ok(parts.enabled_func() and parts.text_func() == "Faixas do Dia em faixas", "Dia fixo: as partes dele")
local back = tm.item_table.refresh_func()
T.ok(tm.item_table.needs_refresh and lines(back) == "Usar como tela de descanso|Automática · o mais útil na hora|Sempre o mesmo: Dia · Em faixas",
    "ao voltar de Sempre o mesmo, a lista já é a certa")
I18n.setLanguage("en")
back = tm.item_table.refresh_func()
T.ok(not lines(back):find("Usar como", 1, true) and not lines(back[#back].sub_item_table_func()):find("Em faixas", 1, true), "remontada, e traduzida")
I18n.setLanguage("pt"); plug:applyMode("smart", nil, "lock"); plug:setLockDay("sheet")
local rows, opts
local show = Panels.showSettingsRows
Panels.showSettingsRows = function(_, _, r, o) rows, opts = r, o end
Panels.showModePicker(plug, {}, "lock")
rows[2].toggle(); T.eq(opts.rows_fn()[2].label, "Livro aberto: Só a capa", "um toque troca")
rows[3].toggle(); T.eq(opts.rows_fn()[3].label, "Dia: Com capas", "e o Dia")
rows[4].action(); T.ok(#rows == 7 and rows[2].label == "Dia · Com capas" and opts.title == "Sempre o mesmo", "a lista dos fixos")
rows[5].toggle(); T.eq(plug:currentMode("lock"), "calm", "Grifo")
T.eq(opts.rows_fn()[5].on, true, "marcado")
opts.rows_fn()[1].toggle(); T.eq(plug:currentMode("lock"), "sheet", "Dia fixo: o escolhido")
T.eq(plug:autoLines()[3], "Sempre o mesmo: Dia · Em faixas", "o nome inteiro")
for _, r in ipairs(opts.rows_fn()) do if r.label == "Grifo" then r.toggle() end end
plug:applyMode("agenda", nil, "lock")
local seven = plug:lockModeItems(); seven = seven[#seven].sub_item_table_func()
seven[1].callback(); T.ok(seven[1].checked_func() and not seven[5].checked_func(), "vindo de Compromisso, que sai da lista: a marca certa")
plug:applyMode("calm", nil, "lock")
Panels.showModePicker(plug, {}, "lock"); T.eq(#rows, 2, "fixo: a Automática e o fixo")
Panels.showSettingsRows = show
for _, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l); plug:applyMode("smart", nil, "lock")
    T.ok(not lines(plug:modeItems("lock")):find("Livro aberto", 1, true) and not lines(plug:modeItems("lock")):find("Sempre", 1, true), l)
end
I18n.setLanguage("pt")

T.suite("7.27: quem atualiza e quem instala")
local function wipe(t) for k in pairs(st.data or {}) do st:delSetting(k) end for k, v in pairs(t) do st:saveSetting(k, v) end end
local function start(t)
    wipe(t); Dashboard._pending_mode, Dashboard._pending_smart = nil, nil
    Dashboard.migrateSettings()
    return Dashboard._pending_smart
end
T.ok(start({}), "instalação nova: Automática")
T.ok(start({ safe_checked_version = "7.27" }), "também com a marca da versão")
T.ok(not start({ settings_version = 12, mode_lock = "calm", mode_panel = "full" }), "quem já usa: não muda")
T.eq(st:readSetting("mode_lock"), "calm", "o modelo dele")
T.ok(not start({ ics_urls = { "https://cal.exemplo/a.ics" } }), "configuração antiga: não")
Dashboard._pending_mode, Dashboard._pending_smart = nil, nil

T.suite("7.27: arquivo antigo numa instalação nova")
plug:applyMode("smart", nil, "lock")
T.ok(plug:importSettings('return { lock_template = "reading", lock_section_order = "books" }'), "importa")
T.ok(plug:currentMode("lock") ~= "smart", "o modelo mais parecido, não a Automática")
wipe(saved); plug:applyMode("smart", nil, "lock")

T.suite("7.27: a capa, ao abrir o livro")
do -- at the "book opened" event KOReader has not yet registered the reader
    local UM = require("ui/uimanager")
    local sched0, ui0, waits, r0 = UM.scheduleIn, plug.ui, {}, plug.isReading
    UM.scheduleIn = function(_, secs, fn) waits[#waits + 1] = { secs, fn } end
    plug.isReading = function() return false end
    plug.ui = { menu = ui0.menu, document = { file = "/l/casa.epub" } }
    Dashboard._lock_cover, plug._lock_cover_fn = nil, nil
    plug:scheduleLockCover()
    T.ok(#waits == 1 and waits[1][1] == 3, "marcada para 3 s mesmo assim")
    plug.ui, plug._lock_cover_fn, waits = { menu = ui0.menu }, nil, {}
    plug:scheduleLockCover()
    T.eq(#waits, 0, "sem livro: nada")
    UM.scheduleIn, plug.ui, plug.isReading = sched0, ui0, r0
end

Store.upcoming = up0
os.time = real_time -- luacheck: ignore
wipe(saved)
Dashboard.loadCustom(function(k) return st:readSetting(k) end)
