-- 3.9: correções (tarefas do dia, pouca memória, opções antigas, menu) e
-- seções novas, ordem e noite na tela de descanso, continuar lendo,
-- "atualizado às", tela de emergência e resumo do diagnóstico.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local dir = S.dir .. "/v39"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("tarefas do dia dependem do resumo de hoje")
T.ok(plug:sectionEnabled("tasks"), "com o resumo: ligada")
plug:setSetting("show_today_line", false)
T.ok(not plug:sectionEnabled("tasks"), "sem o resumo: cinza")
T.ok(not plug:shows("standby", "tasks"), "e não aparece")
local item = plug:sectionsMenu("standby", "x")
local tasks_item
for i, s in ipairs(Main.SECTIONS) do if s.key == "tasks" then tasks_item = item.sub_item_table[i] end end
T.ok(not tasks_item.enabled_func() and not tasks_item.checked_func(), "menu: cinza e desmarcada")
plug:setSetting("show_today_line", nil)

T.suite("pouca memória sem vaivém")
local low = "MemTotal: 262144 kB\nMemAvailable: 10240 kB\n"
local mid = "MemTotal: 262144 kB\nMemAvailable: 30720 kB\n"
local good = "MemTotal: 262144 kB\nMemAvailable: 51200 kB\n"
Main._relieved_at, Main.low_memory = nil, nil
local t0 = 1800000000
T.ok(Main.relieveMemory(low, 25, t0), "primeira vez: libera")
T.ok(not Main.low_memory, "ainda com capas")
Main.relieveMemory(low, 25, t0 + 600)
T.ok(Main.low_memory, "continuou baixa: sem capas")
T.eq(plug:buildContext("standby").show_covers, false, "telas sem capas")
Main.relieveMemory(mid, 25, t0 + 1200)
T.ok(Main.low_memory, "voltou pouco: continua sem capas")
Main.relieveMemory(good, 25, t0 + 1800)
T.ok(not Main.low_memory, "voltou com folga: capas de novo")
T.ok(plug:buildContext("standby").show_covers, "capas na tela")
Main._relieved_at = nil

T.suite("opções antigas apagadas")
plug:setSetting("open_on_close", true); plug:setSetting("screensaver_not_reading", true)
T.eq(Main.cleanRemovedSettings(), 2, "duas apagadas")
T.eq(plug:getSetting("open_on_close"), nil, "open_on_close sumiu")
T.eq(Main.cleanRemovedSettings(), 0, "nada mais a apagar")

T.suite("menu: uma só opção de usar a tela de descanso")
local items = {}
plug:addToMainMenu(items)
local count = 0
local function walk(list)
    for _, it in ipairs(list or {}) do
        if it.text == "Usar como tela de descanso" then count = count + 1 end
        if type(it.sub_item_table) == "table" then walk(it.sub_item_table) end
    end
end
walk(items.repouso.sub_item_table)
T.eq(count, 1, "aparece uma vez (Tela e aparência › Tela de descanso)")

T.suite("faixa, contagem e meta como seções")
T.ok(plug:shows("standby", "week") and not plug:shows("screensaver", "week"), "faixa: de início só no painel")
plug:setHiddenIn("screensaver", "week", false)
T.ok(plug:buildContext("screensaver").week_strip ~= nil, "escolhida: aparece na tela de descanso")
plug:setHiddenIn("screensaver", "week", true)
plug:setSetting("countdowns", "01/01/2099 Viagem")
plug:setSetting("countdown_days", 0)
T.ok(plug:buildContext("standby").countdown_text ~= nil, "contagem no painel")
plug:setHiddenIn("standby", "countdown", true)
T.eq(plug:buildContext("standby").countdown_text, nil, "escondida no painel")
plug:setHiddenIn("standby", "countdown", false)
plug:setSetting("countdowns", nil); plug:setSetting("countdown_days", nil)
T.ok(not plug:shows("standby", "week_goal") and plug:shows("screensaver", "week_goal"), "meta: de início só na tela de descanso")
plug:setSetting("daily_goal_min", 0)
T.ok(not plug:sectionEnabled("week_goal"), "sem meta diária: cinza")
plug:setSetting("daily_goal_min", nil)

T.suite("ordem própria na tela de descanso")
plug:setSetting("section_order", "agenda")
T.eq(plug:buildContext("screensaver").section_order, "agenda", "igual à do painel")
plug:setSetting("lock_section_order", "books")
T.eq(plug:buildContext("screensaver").section_order, "books", "livros em cima no bloqueio")
T.eq(plug:buildContext("standby").section_order, "agenda", "painel não muda")
plug:setSetting("lock_section_order", nil); plug:setSetting("section_order", nil)

T.suite("à noite, só livro e leitura")
local function at(h) return os.time{ year = 2026, month = 12, day = 12, hour = h, min = 0 } end
T.ok(plug:shows("screensaver", "agenda", at(22)), "desligada: agenda à noite")
plug:setSetting("lock_by_time", true)
T.ok(not plug:shows("screensaver", "agenda", at(22)), "22 h: sem agenda")
T.ok(not plug:shows("screensaver", "weather", at(3)), "3 h: sem clima")
T.ok(plug:shows("screensaver", "books", at(22)), "livro fica")
T.ok(plug:shows("screensaver", "agenda", at(10)), "10 h: agenda")
T.ok(plug:shows("standby", "agenda", at(22)), "painel não muda")
plug:setSetting("lock_night_from", 19); plug:setSetting("lock_night_to", 7)
T.ok(not plug:shows("screensaver", "agenda", at(19)) and not plug:shows("screensaver", "agenda", at(6)), "horário escolhido")
plug:setSetting("lock_by_time", nil); plug:setSetting("lock_night_from", nil); plug:setSetting("lock_night_to", nil)

T.suite("continuar lendo")
T.ok(plug:buildContext("standby").continue_reading, "painel sem livro aberto")
T.eq(plug:buildContext("screensaver").continue_reading, nil, "não na tela de descanso")
local cur = { file = "/livros/a.epub", title = "A", author_text = "B", percent = 0.4 }
local view = V.build({ mode = "standby", now = at(10), events = {}, books = {}, current_book = cur,
    show_books = true, show_covers = false, continue_reading = true })
local hit
for _, h in ipairs(view.repouso_hits) do if h.action.open == cur.file then hit = (hit or 0) + 1 end end
T.ok((hit or 0) >= 2, "rótulo e livro abrem o livro")

T.suite("atualizado às")
T.eq(plug:freshText(at(10)), nil, "sem nada da rede: nada")
plug:setSetting("ics_urls", { "https://exemplo.invalid/cal.ics" })
plug:setSetting("last_fetch", at(9))
T.eq(plug:freshText(at(10)), "atualizado 09:00", "hoje: a hora")
T.eq(plug:freshText(at(10) + 86400), "atualizado 12/12", "outro dia: a data")
local v2 = V.build({ mode = "standby", now = at(10), events = {}, books = {}, fresh_text = "atualizado 09:00" })
local refresh
for _, h in ipairs(v2.repouso_hits) do if h.action.refresh then refresh = true end end
T.ok(refresh, "o toque atualiza")
local called
local orig_refresh = plug.refreshAll
plug.refreshAll = function(_, _, cb) called = true; if cb then cb() end end
plug:runAction({ refresh = true })
T.ok(called, "ação de atualizar")
plug.refreshAll = orig_refresh
plug:setSetting("ics_urls", nil); plug:setSetting("last_fetch", nil)

T.suite("tela de emergência")
local mv = V.buildMinimal(at(22), 47)
T.ok(mv and mv.repouso_hits and #mv.repouso_hits == 0, "monta, sem toques")

T.suite("resumo do diagnóstico")
Main.diag.safe_mode, Main.diag.minimal, Main.diag.timing_ms, Main.low_memory = nil, nil, nil, nil
Main.diag.last_result = nil
local sum = plug:diagnosticSummary()
T.ok(sum:find("^Resumo:"), "começa com Resumo")
Main.low_memory = true
T.ok(plug:diagnosticSummary():find("pouca memória", 1, true), "aponta pouca memória")
Main.low_memory = nil
Main.diag.timing_ms = 3200
T.ok(plug:diagnosticSummary():find("bloqueio lento (3,2 s)", 1, true), "aponta bloqueio lento")
Main.diag.timing_ms = nil
T.ok(plug:diagnosticText():find("^Resumo:"), "no topo do diagnóstico")
os.execute("rm -rf '" .. dir .. "'")
