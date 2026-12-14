-- 6.1: toque na tela de descanso ao acordar, tela calma e sugestões da 6.1.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local UIManager = require("ui/uimanager")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

T.suite("6.1: tempo para tocar na tela de descanso ao acordar")
-- um Screensaver de mentira, com o fechar do KOReader ("não manter" fecha na hora)
local SSf = { closed_now = 0, widget_closed = 0 }
function SSf:close() self.closed_now = self.closed_now + 1; return true end
function SSf:close_widget() self.widget_closed = self.widget_closed + 1 end
Dashboard.patchScreensaverClose(SSf)
local wrapped = SSf.close
Dashboard.patchScreensaverClose(SSf)
T.ok(SSf.close == wrapped, "embrulha uma vez só")
local scheduled = {}
local orig_sched = UIManager.scheduleIn
UIManager.scheduleIn = function(_, secs, f, a) scheduled[#scheduled + 1] = { secs = secs, f = f, a = a } end

SSf.screensaver_widget = { _repouso = true }
S.settings.screensaver_delay = nil
local r = SSf:close()
T.eq(r, nil, "tela do Repouso: não fecha na hora")
T.eq(SSf.closed_now, 0, "o fechar do KOReader não roda")
T.eq(scheduled[1] and scheduled[1].secs, 8, "fecha sozinha em 8 s (padrão)")
T.eq(SSf.delayed_close, true, "como o \"manter por N s\" do KOReader: um toque cancela o fechamento marcado")
scheduled[1].f(scheduled[1].a)
T.eq(SSf.widget_closed, 1, "passado o tempo, a tela fecha")

local function again() scheduled = {}; SSf.delayed_close = nil; SSf.closed_now = 0; return SSf:close() end
S.settings.screensaver_delay = "disable"
again()
T.eq(#scheduled, 1, "\"não manter\" explícito: também espera o toque")
plug:setSetting("lock_tap_secs", 0)
T.eq(again(), true, "0 s: fecha na hora, como o KOReader")
T.eq(SSf.closed_now, 1, "e o fechar do KOReader roda")
plug:setSetting("lock_tap_secs", 15)
again()
T.eq(scheduled[1] and scheduled[1].secs, 15, "tempo escolhido no menu")
plug:setSetting("lock_tap_secs", nil)
plug:setSetting("tap_actions", false)
again()
T.eq(#scheduled, 0, "toques desligados: fecha na hora")
plug:setSetting("tap_actions", nil)
S.settings.screensaver_delay = "tap"
again()
T.eq(#scheduled, 0, "\"tocar para sair\" no KOReader: vale o ajuste dele")
S.settings.screensaver_delay = 5
again()
T.eq(#scheduled, 0, "\"manter por N s\" no KOReader: vale o ajuste dele")
S.settings.screensaver_delay = nil
SSf.screensaver_widget = { }
again()
T.eq(#scheduled, 0, "tela de outro (proteção padrão): fecha na hora")
SSf.screensaver_widget = { _repouso = true }
SSf.screensaver_lock_widget = {}
again()
T.eq(#scheduled, 0, "com a trava de gesto: não mexe")
SSf.screensaver_lock_widget = nil
UIManager.scheduleIn = function() error("falhou") end
T.eq(again(), true, "erro ao marcar: fecha na hora (nunca fica preso)")
UIManager.scheduleIn = orig_sched

T.suite("6.1: aviso e diagnóstico do toque ao acordar")
T.eq(Dashboard.unlockHint(), "Bloqueado · aperte o botão de ligar e toque num item", "rodapé diz que dá para tocar")
plug:setSetting("lock_tap_secs", 0)
T.eq(Dashboard.unlockHint(), "Bloqueado · aperte o botão de ligar para voltar", "desligado: o aviso de antes")
plug:setSetting("lock_tap_secs", nil)
T.ok(plug:diagnosticText():find("toque ao acordar: 8 s", 1, true), "diagnóstico mostra o tempo")
do
    local SS = require("ui/screensaver")
    local UI = require("ui/uimanager")
    local shown_w
    local orig_show = UI.show
    UI.show = function(_, w) if w.widget then shown_w = w end end
    SS:show()
    UI.show = orig_show
    T.ok(shown_w and shown_w._repouso, "a tela do Repouso fica marcada para a janela de toque")
end

T.suite("6.1: tela de descanso calma")
local V = require("repouso_view")
local base = { mode = "screensaver", now = os.time(), stats = { today_secs = 600, streak = 4 }, daily_goal_min = 30,
    week_goal = { secs = 1, goal_secs = 2 }, year_goal = { done = 1, goal = 2 }, battery_days = 9,
    tasks_line = "2 tarefas", tasks_late = 1, checklist_line = "Lista", reading_week = { days = {} },
    weather = { current = { temp = 20 } }, events = { 1 }, quote = { text = "q" }, xray_people = { { name = "A" } },
    current_book = { title = "Livro", percent = 0.5, page = 10, pages = 20, left_text = "faltam ~2 h · ~9 dias no seu ritmo",
        left_variants = { "x" }, read_text = "3 h lidos" } }
local book_before = base.current_book
local c = Dashboard.calmContext(base)
T.ok(c.calm and c.stats == nil and c.daily_goal_min == 0 and c.week_goal == nil and c.year_goal == nil, "sem meta, sequência e metas")
T.ok(c.tasks_line == nil and c.tasks_late == nil and c.checklist_line == nil and c.battery_days == nil and c.reading_week == nil, "sem tarefas, barras e dias de bateria")
T.ok(c.weather and c.events and c.quote and c.xray_people, "clima, agenda, grifo e personagens ficam")
T.ok(c.current_book.percent == 0.5 and c.current_book.page == 10 and c.current_book.left_text == nil and c.current_book.read_text == nil, "livro: página e porcentagem, sem o ritmo")
T.eq(book_before.left_text, "faltam ~2 h · ~9 dias no seu ritmo", "o livro guardado não muda (cópia)")
plug:setSetting("lock_calm", true)
local okc, sctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and sctx.calm, "ligada: vale na tela de descanso")
local okp, pctx = pcall(plug.buildContext, plug, "standby")
T.ok(okp and not pctx.calm, "o painel não muda")
plug:setSetting("lock_calm", nil)

T.suite("6.1: modelo Leitura sem estatísticas ainda mostra personagens e grifo")
local function texts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local rctx = { mode = "screensaver", template = "reading", now = os.time(), events = {}, books = {},
    current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.4, page = 40, pages = 100 },
    xray_people = { { name = "Lia", desc = "A irmã" }, { name = "Tomás", desc = "O barqueiro" } }, xray_where = "cap. 2",
    quote = { text = "Um trecho curto.", title = "Livro", author = "Autora" }, quote_lines = 4, lock_hint = "Bloqueado" }
local rt = texts(V.build(rctx))
T.ok(rt:find("PERSONAGENS", 1, true) and rt:find("Lia", 1, true), "personagens aparecem sem as barras")

T.suite("6.1: arquivos em tamanho aceitável e partes carregadas")
local dir = (debug.getinfo(1, "S").source:match("^@(.*)/tests/[^/]*$")) or "."
local big = {}
local p = io.popen('ls "' .. dir .. '"/*.lua')
for f in p:lines() do
    local n = 0
    for _ in io.lines(f) do n = n + 1 end
    if n > 1000 then big[#big + 1] = f:match("[^/]+$") .. " (" .. n .. ")" end
end
p:close()
T.eq(table.concat(big, ", "), "", "nenhum arquivo passa de 1.000 linhas")
T.eq(Dashboard._missing_parts, nil, "todas as partes do main carregaram")
for _, fn in ipairs({ "buildContext", "calmContext", "suggestions", "prepareXrayPeople", "chapterInfo", "pageData", "statsOpts" }) do
    T.ok(type(Dashboard[fn]) == "function", "Dashboard." .. fn)
end
local Vw = require("repouso_view")
for _, fn in ipairs({ "_buildClock", "_buildHero", "_buildAgenda", "_cachedBooks", "_buildQuote", "_buildPeople", "buildCompactBooks", "weekStrip", "sideTasks" }) do
    T.ok(type(Vw[fn]) == "function", "DashboardView." .. fn)
end
local Pn = require("repouso_panels")
for _, fn in ipairs({ "weatherContent", "showWeather", "hourGraph", "batteryBars", "showBattery" }) do
    T.ok(type(Pn[fn]) == "function", "Panels." .. fn)
end

T.suite("6.1: livro em leitura, personagens e AI Assistant")
local SUI = require("repouso_simpleui")
local ids = {}
for _, a in ipairs(SUI.ACTIONS) do
    ids[a.id] = true
    local fi = io.open(dir .. "/icons/" .. a.icon .. ".svg", "r")
    T.ok(fi ~= nil, "ícone de " .. a.id)
    if fi then fi:close() end
end
T.ok(ids.repouso_reading and ids.repouso_book, "ações rápidas Leitura e Livro atual")
T.ok(type(Dashboard.onShowRepousoReading) == "function" and type(Dashboard.onShowRepousoBook) == "function", "gestos do KOReader")
local Pnl = require("repouso_panels")
local orig_showBook = Pnl.showBook
local shown_book
Pnl.showBook = function(_, file, cur) shown_book = { file = file, cur = cur } end
local old_ui = plug.ui
plug.ui = { document = { file = "/l/aberto.epub" } }
plug:showCurrentBook()
T.ok(shown_book and shown_book.file == "/l/aberto.epub" and shown_book.cur, "Livro atual: o livro aberto, como em leitura")
Pnl.showBook = orig_showBook
-- AI Assistant de mentira: só a ação pública dele
package.preload["ui/event"] = package.preload["ui/event"] or function()
    return { new = function(_, name, ...) return { name = name, handler = "on" .. name, args = { ... } } end }
end
local asked = {}
local fake = { onAskAIRecap = function() end, handleEvent = function(_, ev) asked[#asked + 1] = ev.handler or ev.name end }
plug.ui = { document = { file = "/l/aberto.epub" }, assistant = fake }
T.ok(Pnl.assistantFor(plug, "/l/aberto.epub") == fake, "Assistant presente para o livro aberto")
T.eq(Pnl.assistantFor(plug, "/l/outro.epub"), nil, "outro livro: sem o botão")
T.ok(Pnl.askAssistantRecap(plug, "/l/aberto.epub"), "pede o resumo")
T.ok(tostring(asked[1]):find("AskAIRecap", 1, true), "pelo evento público AskAIRecap")
fake.handleEvent = function() error("quebrou") end
T.eq(Pnl.askAssistantRecap(plug, "/l/aberto.epub"), false, "erro do Assistant não fecha o KOReader")
T.ok(plug:diagnosticText():find("AI Assistant: ativo", 1, true), "diagnóstico mostra o Assistant")
plug.ui = { document = { file = "/l/aberto.epub" } }
T.eq(Pnl.assistantFor(plug, "/l/aberto.epub"), nil, "sem o plugin: nada")
T.ok(plug:diagnosticText():find("AI Assistant: não encontrado", 1, true), "diagnóstico: não encontrado")
plug.ui = old_ui
local pc2 = V.palette(false)
local bc = Pnl.bookContent(400, { bg = pc2.bg, text = pc2.text, muted = pc2.muted, subtle = pc2.subtle, line = pc2.line },
    { title = "Livro", percent = 0.3, people = { { name = "Lia", desc = "A irmã" } }, people_where = "cap. 2" })
local bt = texts(bc)
T.ok(bt:find("PERSONAGENS", 1, true) and bt:find("Lia", 1, true) and bt:find("A irmã", 1, true), "detalhes do livro: personagens do capítulo")
do
    local fake2 = { onAskAIRecap = function() end, handleEvent = function() end }
    local saved_ui = plug.ui
    plug.ui = { document = { file = "/l/aberto.epub" }, assistant = fake2 }
    local okb2, pop = pcall(Pnl.showBook, plug, "/l/aberto.epub", true)
    local has = false
    for _, b in ipairs(okb2 and pop and pop.buttons or {}) do if b.text == "Resumo (IA)" then has = true end end
    T.ok(has, "botão Resumo (IA) no livro em leitura (" .. tostring(okb2 and "" or pop) .. ")")
    okb2, pop = pcall(Pnl.showBook, plug, "/l/outro.epub", false)
    has = false
    for _, b in ipairs(okb2 and pop and pop.buttons or {}) do if b.text == "Resumo (IA)" then has = true end end
    T.ok(okb2 and not has, "sugestão: sem o botão")
    plug.ui = saved_ui
end

T.suite("6.1: tarefas sem dados, em inglês")
do
    local I = require("repouso_i18n")
    I.setLanguage("en")
    local items = Pnl.taskItems(400, { bg = pc2.bg, text = pc2.text, muted = pc2.muted }, nil, os.time())
    local tt = items and texts(items[1]) or ""
    I.setLanguage("pt")
    T.ok((tt:find("No tasks yet", 1, true) and not tt:find("Ainda", 1, true)), "\"Ainda não há tarefas\" traduzido (" .. tt .. ")")
end
