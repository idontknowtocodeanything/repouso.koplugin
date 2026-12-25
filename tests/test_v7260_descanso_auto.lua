-- 7.26: a tela de descanso "Automática": escolhe, a cada bloqueio, um dos modelos.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")
local Panels = require("repouso_panels")
local Safe = require("repouso_safe")
local Store = require("repouso_calendarstore")
local View = require("repouso_view")
I18n.setLanguage("pt")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
local st = Dashboard._store()
local saved = {}
for k, v in pairs(st.data or {}) do saved[k] = v end

local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h or 0, min = m or 0 } end
local real_time = os.time
local now
local function clock(t) now = t; os.time = function(x) if x then return real_time(x) end return now end end -- luacheck: ignore
local function ev(title, a, b) return { start = a, finish = b or a + 3600, summary = title } end
local function day(title, d, n) return { start = at(d), finish = at(d + (n or 1)), all_day = true, summary = title } end
local pick = Dashboard.autoPick

---------------------------------------------------------------------------
T.suite("7.26: as regras, uma a uma")
local n10 = at(22, 10)
T.eq(pick({ ev("Reunião", at(22, 9), at(22, 11)) }, n10, true, "sheet"), "agenda", "em andamento, mesmo lendo")
T.eq(pick({ ev("Dentista", at(22, 13)) }, n10, false, "sheet"), "agenda", "daqui a 3 h, em ponto")
T.eq(pick({ ev("Dentista", at(22, 13, 1)) }, n10, false, "sheet"), "sheet", "daqui a 3 h e 1 min: ainda não")
T.eq(pick({ ev("Dentista", at(22, 13, 1)) }, n10, true, "sheet"), "reading", "lendo: o livro")
T.eq(pick({ ev("Acabou", at(22, 9), n10) }, n10, false, "full"), "full", "acabou agora: não conta")
T.eq(pick({ day("Feriado", 22), day("Congresso", 21, 3) }, n10, false, "full"), "full", "dia todo não chama")
T.eq(pick({ day("Congresso", 21, 3), ev("Dentista", at(22, 12)) }, n10, false, "full"), "agenda", "o com hora, ao lado de um de dia todo")
T.eq(pick({}, n10, true, "full"), "reading", "sem agenda, lendo")
T.eq(pick(nil, n10, false, "full"), "full", "sem nada")
T.eq(pick({ ev("Voo", at(23, 0, 30)) }, at(22, 23), true, "sheet"), "agenda", "logo depois da meia-noite")
T.eq(pick({ day("Feriado", 22), ev("Voo", at(23, 0, 30)) }, at(22, 23), false, "sheet"), "agenda",
    "7.27: também com um item de dia todo hoje")
T.eq(View.focusEvents({ day("Feriado", 22), ev("Voo", at(23, 0, 30)) }, at(22, 23), 2)[1].summary, "Voo", "e é ele que a tela mostra")
T.eq(View.focusEvents({ day("Feriado", 22), ev("Aula", at(23, 9)) }, at(22, 23), 2)[1].summary, "Feriado", "o da manhã, não")
T.eq(View.focusEvents({ ev("Jantar", at(22, 23, 30)), ev("Voo", at(23, 0, 30)) }, at(22, 23), 2)[1].summary, "Jantar", "o de hoje vem antes")
T.eq(View.focusEvents({ ev("Reunião", at(22, 9), at(22, 11)), ev("Dentista", at(22, 15)) }, n10, 2)[2].summary, "Dentista",
    "com o que vem depois")

T.suite("7.26: à noite, amanhã primeiro")
local list = { day("Feriado", 22), day("Congresso", 21, 4), ev("Jantar", at(22, 21)), day("Aniversário", 23), ev("Aula", at(23, 9)) }
local function names(l) local o = {}; for _, e in ipairs(l) do o[#o + 1] = e.summary end return table.concat(o, ",") end
T.eq(names(Dashboard.autoEvening(list, at(22, 19, 59))), names(list), "antes das 20 h: como está")
local night = Dashboard.autoEvening(list, at(22, 20))
T.eq(names(night), "Jantar,Congresso,Aniversário,Aula", "o que resta hoje, depois amanhã; o feriado de hoje sai")
T.ok(night[2].start == at(23) and night[2].whole == list[2] and list[2].start == at(21), "o que continua é de amanhã; o original fica inteiro")
T.eq(names(Dashboard.autoEvening({ day("Feriado", 22), day("Aniversário", 23) }, at(22, 22))), "Aniversário", "só amanhã")
T.eq(names(Dashboard.autoEvening({ { start = at(22), finish = at(23), all_day = true, is_task = true, summary = "Prazo" } }, at(22, 22))),
    "Prazo", "a tarefa de hoje continua")
T.eq(names(Dashboard.autoEvening(list, at(23, 0, 5))), names(list), "passou da meia-noite: já é o dia novo")
T.eq(#Dashboard.autoEvening({}, at(22, 22)), 0, "sem nada")
T.eq(View.dayLabel(night[2].start, at(22, 20)), "Amanhã", "com o rótulo")

---------------------------------------------------------------------------
T.suite("7.26: escolher e guardar")
local reading, events, boom = false, {}, false
plug.isReading = function() return reading end
plug.calendarUrls = function() if boom then error("teste") end return { "x" }, {} end
Store.upcoming = function() return { unpack(events) } end
plug.tasksSource = function() return nil end
plug:setSetting("show_holidays", false)
clock(n10)
T.ok(plug:applyMode("full", nil, "panel") and plug:applyMode("sheet", nil, "lock"), "de início")
T.eq(plug:currentMode("lock"), "sheet", "quem atualiza fica com o modelo que tinha")
T.ok(plug:applyMode("smart", nil, "lock"), "Automática")
T.eq(plug:currentMode("lock") .. " " .. plug:lockBaseMode() .. " " .. plug:getSetting("lock_template"), "smart sheet sheet",
    "gravados: os ajustes do Dia que estava em uso")
T.eq(plug:currentMode("panel"), "full", "o painel não muda")
T.eq(plug:modeLabel("lock"), "Modelo da tela de descanso: Automática", "o nome")
T.ok(not plug:applyMode("smart", nil, "panel") and not plug:applyMode("smart") and plug:currentMode("panel") == "full", "só na tela de descanso")
plug:applyMode("reading", nil, "lock"); plug:applyMode("smart", nil, "lock")
T.eq(plug:lockBaseMode(), "sheet", "passou pelo Livro: lembra o último Dia")
plug:applyMode("full", nil, "lock"); plug:applyMode("smart", nil, "lock")
T.eq(plug:lockBaseMode(), "full", "o outro Dia")
plug:setSetting("auto_day", "xyz"); T.eq(plug:lockBaseMode(), "full", "valor estranho: o do painel")
plug:applyMode("sheet", nil, "lock"); plug:applyMode("smart", nil, "lock")

---------------------------------------------------------------------------
T.suite("7.26: a tela de cada caso")
local function lock() return plug:buildContext("screensaver") end
local function snap() local o = {}; for k, v in pairs(st.data or {}) do o[#o + 1] = k .. "=" .. Dashboard._serialize(v) end table.sort(o); return table.concat(o, ";") end
local before = snap()
T.eq(lock().template, "sheet", "nada perto: o Dia")
events = { ev("Dentista", at(22, 12)) }
local c = lock()
T.ok(c.template == "minimal" and c.agenda_focus == true and c.section_order == "agenda", "compromisso em 2 h: em destaque")
events, reading = {}, true
c = lock()
T.eq(c.template, "reading", "livro aberto: Livro")
T.eq(c.section_order, "books", "com a ordem dele")
T.eq(plug:lockTemplate(), "sheet", "depois de montar, os ajustes são os de antes")
T.ok(rawget(plug, "getSetting") == nil and plug._lock_over == nil, "nada fica preso")
T.eq(snap(), before, "nada foi gravado")
-- o mesmo desenho de quem escolhe o modelo à mão
local FIELDS = { "template", "agenda_focus", "section_order", "show_weather", "show_agenda", "show_books", "weather_line",
    "locked_clock", "lock_hint" }
local function shape(x) local o = {}; for _, k in ipairs(FIELDS) do o[#o + 1] = k .. "=" .. tostring(x[k]) end return table.concat(o, " ") end
for _, k in ipairs({ "agenda", "reading", "sheet" }) do
    reading = k == "reading"
    events = k == "agenda" and { ev("Dentista", at(22, 12)) } or {}
    local auto = shape(lock())
    plug:applyMode(k, nil, "lock")
    T.eq(auto, shape(lock()), k .. ": igual ao modelo escolhido à mão")
    plug:applyMode("sheet", nil, "lock"); plug:applyMode("smart", nil, "lock")
end
reading = false
events = { day("Feriado", 22), ev("Aula", at(23, 9)) }
clock(at(22, 21)); T.eq(names(lock().events), "Aula", "à noite: amanhã")
clock(n10); T.eq(names(lock().events), "Feriado,Aula", "de dia: hoje")
T.eq(names(plug:buildContext("standby").events), "Feriado,Aula", "o painel não muda")
for _, l in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(l)
    for _, e in ipairs({ { ev("Dentista", at(22, 12)) }, { ev("Aula", at(23, 9)) } }) do
        events = e
        local ok, w = pcall(function() return View.build(lock()) end)
        T.ok(ok and w ~= nil, l .. ": monta")
        if ok and w.free then w:free() end
    end
end
I18n.setLanguage("pt")

T.suite("7.26: prévia, erros e memória")
local seen
local build = View.build
View.build = function(x) seen = x.template; return build(x) end
events = { ev("Dentista", at(22, 12)) }
local w = plug:previewLock()
T.eq(seen, "minimal", "\"Ver a tela de descanso agora\" mostra a da vez")
if w then require("ui/uimanager"):close(w) end
View.build = build
boom = true
local ok, key = pcall(plug.autoLockKey, plug, now)
T.ok(ok and key == "sheet", "erro ao decidir: o Dia")
boom = false
local modes = Dashboard.lockSettings
Dashboard.lockSettings = function() error("teste") end
T.eq(lock().template, "sheet", "erro no modelo da vez: o Dia")
Dashboard.lockSettings = modes
T.ok(rawget(plug, "getSetting") == nil and plug._lock_over == nil, "e nada fica preso")
-- na hora do bloqueio, sem disco
local open, opened = io.open, 0
io.open = function(...) opened = opened + 1; return open(...) end -- luacheck: ignore
Safe.locking = true; key = plug:autoLockKey(now); Safe.locking = false
io.open = open -- luacheck: ignore
T.eq(key .. " " .. opened, "agenda 0", "decide sem abrir nenhum arquivo")
events = {}
for i = 1, 200 do events[i] = ev("E" .. i, at(23, 9) + i * 60) end
local t0 = os.clock()
for _ = 1, 20 do plug:autoLockKey(now) end
T.ok((os.clock() - t0) / 20 < 0.005, "rápido, com 200 compromissos")
-- o retrato prepara os modelos que podem sair; o Dia fica por último
local order, real_build = {}, plug.buildContext
plug.buildContext = function(p, m) local x = real_build(p, m); order[#order + 1] = x.template; return x end
reading = true; plug:lockSnapshotContext(); T.eq(table.concat(order, " "), "minimal reading sheet", "lendo: os três")
order, reading = {}, false; plug:lockSnapshotContext(); T.eq(table.concat(order, " "), "minimal sheet", "sem livro: dois")
plug.buildContext = nil
T.ok(plug._auto_key == nil and plug:usesReadingTemplate() and plug:lockMayShow("quote"), "os preparos do Livro continuam")

---------------------------------------------------------------------------
T.suite("7.26: menu, janela e arquivo de configurações")
local items = plug:modeItems("lock")
T.eq(items[2].text, "Automática · o mais útil na hora", "logo abaixo da chave")
T.ok(items[2].checked_func() and items[2].help_text:find("até 3 h antes", 1, true), "marcada e explicada")
T.ok(not (plug:modeItems("panel")[1].text or ""):find("Automática", 1, true), "não aparece no painel")
local function text(it) return it.text or it.text_func() end
T.eq(#items, 5, "7.27: cinco linhas")
T.eq(text(items[3]) .. "|" .. text(items[4]) .. "|" .. text(items[5]),
    "Livro aberto: Com detalhes|Dia: Em faixas|Sempre o mesmo: não", "os dois ajustes e o modelo fixo")
local ds = items[4].sub_item_table_func()
T.eq(ds[#ds].text_func(), "Faixas do Dia em faixas", "as partes do Dia continuam a escolher")
local rows
local show = Panels.showSettingsRows
Panels.showSettingsRows = function(_, _, r) rows = r end
Panels.showModePicker(plug, {}, "lock")
T.ok(rows[1].label == "Automática" and rows[1].on and rows[1].desc:find("livro aberto", 1, true) and #rows == 4, "a janela: o nome e a linha")
Panels.showModePicker(plug, {}, "panel"); T.eq(#rows, 3, "a do painel: sem ela")
Panels.showSettingsRows = show
for _, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l)
    T.ok(plug:modeItems("lock")[2].text ~= items[2].text and I18n.T(Dashboard.MODE_BY_KEY.smart.lock_text)
        ~= Dashboard.MODE_BY_KEY.smart.lock_text, l .. ": traduzida")
end
I18n.setLanguage("pt")
local out = { mode_lock = "smart", auto_day = "sheet", mode_panel = "month", day_lock = { "weather", "agenda" } }
local file = "return " .. Dashboard._serialize(out)
plug:applyMode("cover", nil, "lock"); plug:applyMode("full", nil, "panel")
T.ok(plug:importSettings(file), "importa")
T.eq(plug:currentMode("lock") .. " " .. plug:getSetting("lock_template") .. " " .. plug:currentMode("panel"), "smart sheet month", "e aplica")
T.ok(not plug:shows("screensaver", "tasks"), "com as partes do Dia do arquivo")
local keys = {}
for _, k in ipairs(Dashboard.exportKeys()) do keys[k] = true end
T.ok(keys.mode_lock and keys.auto_day, "vai no arquivo")
-- a volta à 7.25 (que não conhece o valor): o Dia, que é o que está gravado
local smart = Dashboard.MODE_BY_KEY.smart
Dashboard.MODE_BY_KEY.smart = nil
T.ok(plug:currentMode("lock") == nil and lock().template == "sheet", "sem conhecer a Automática: o Dia")
T.ok(pcall(plug.applyMode, plug, "keep") and lock().template == "full", "e regravar os ajustes não quebra")
Dashboard.MODE_BY_KEY.smart = smart
T.ok(plug:importSettings('return { mode_lock = "auto" }') and plug:currentMode("lock") == "full", "o \"auto\" antigo não vira a Automática")

os.time = real_time -- luacheck: ignore
for k in pairs(st.data or {}) do if saved[k] == nil then st:delSetting(k) end end
for k, v in pairs(saved) do st:saveSetting(k, v) end
Dashboard.loadCustom(function(k) return st:readSetting(k) end)
