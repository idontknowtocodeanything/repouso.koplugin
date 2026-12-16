-- 3.0: feriados, modo foco, lista do foco, projetos, leitura da semana,
-- chuva no lembrete, ícones noturnos, relógio com atualização parcial,
-- erros com solução, novidades e configuração guiada.
local T = require("testlib")
require("stubs")
local Mindwtr = require("repouso_mindwtr")
local Weather = require("repouso_weather")
local Holidays = require("repouso_holidays")
local V = require("repouso_view")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)

T.suite("feriados nacionais")
local m, d = Holidays.easter(2027)
T.ok(m == 3 and d == 28, "Páscoa de 2027")
local y26 = {}
for _, h in ipairs(Holidays.year(2026)) do y26[os.date("%m-%d", h.start)] = h.name end
T.eq(y26["02-16"], "Carnaval", "Carnaval 2026 (segunda)")
T.eq(y26["04-03"], "Sexta-feira Santa", "Sexta-feira Santa 2026")
T.eq(y26["06-04"], "Corpus Christi", "Corpus Christi 2026")
T.eq(y26["11-20"], "Dia da Consciência Negra", "Consciência Negra")
local dec = Holidays.between(loc(2026, 12, 20), loc(2027, 1, 2))
T.eq(#dec, 2, "Natal e Ano-Novo no período")
T.ok(dec[1].all_day and dec[1].calendar == "Feriado" and dec[1].finish - dec[1].start >= 23 * 3600, "dia todo, etiqueta Feriado")
local cal = { { summary = "🎄 Natal", start = loc(2026, 12, 25), finish = loc(2026, 12, 26), all_day = true } }
local left = Holidays.missing(dec, cal, Mindwtr.normTitle)
T.ok(#left == 1 and left[1].summary == "Confraternização Universal", "feriado que o calendário já traz não repete")
T.eq(#Holidays.between(loc(2026, 12, 12), loc(2026, 12, 19)), 0, "semana sem feriado")
T.eq(#Holidays.between(loc(2026, 1, 1), loc(2030, 1, 1)), 0, "período absurdo: nada (e sem travar)")

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/.cache'")
plug:setSetting("ics_dir", tmp)
local merged = plug:withHolidays({ { summary = "Ceia", start = loc(2026, 12, 24, 20), finish = loc(2026, 12, 24, 23) } },
    loc(2026, 12, 20), loc(2026, 12, 27))
T.eq(#merged, 2, "feriado entra junto dos eventos")
T.eq(merged[2].summary, "Natal", "em ordem")
plug:setSetting("show_holidays", false)
T.eq(#plug:withHolidays({}, loc(2026, 12, 20), loc(2026, 12, 27)), 0, "pode desligar")
plug:setSetting("show_holidays", nil)

T.suite("modo foco de leitura")
T.ok(not plug:inFocusTime(now), "desligado por padrão")
plug:setSetting("focus_mode", true)
plug:setSetting("focus_from", 22); plug:setSetting("focus_to", 1)
T.ok(plug:inFocusTime(loc(2026, 12, 12, 23)) and plug:inFocusTime(loc(2026, 12, 13, 0, 30)), "atravessa a meia-noite")
T.ok(not plug:inFocusTime(loc(2026, 12, 13, 1)) and not plug:inFocusTime(loc(2026, 12, 12, 21)), "fora do horário")
do -- a hora atual inteira dentro do horário
    local h = tonumber(os.date("%H"))
    plug:setSetting("focus_from", h); plug:setSetting("focus_to", (h + 1) % 24)
end
-- 6.6.6: só na tela de descanso; o painel fica inteiro
local pctx = plug:buildContext("standby")
T.ok(not pctx.focus_mode, "o painel não entra na Hora de ler")
local ctx = plug:buildContext("screensaver")
T.ok(ctx.focus_mode and not ctx.show_agenda and ctx.tasks_line == nil and ctx.today_line == nil, "sem agenda e sem tarefas")
local right
local function scan(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" and w.text:find("Hora de ler", 1, true) then right = true end -- 7.3: depois da bateria
    for _, c in ipairs(w) do scan(c) end end
local okv, view = pcall(V.build, ctx)
T.ok(okv, "tela monta no modo foco")
if okv then scan(view) end
T.ok(right, "\"Hora de ler\" no alto")
plug:setSetting("focus_mode", nil); plug:setSetting("focus_from", nil); plug:setSetting("focus_to", nil)

T.suite("lista da tarefa em foco")
local tasks = {
    { title = "Mercado", status = "next", due = "", start = "", project = "Casa", focused = true,
      details = { checklist = { { done = true, title = "Arroz" }, { done = false, title = "Leite" }, { done = false, title = "Pão" } } } },
    { title = "Outra", status = "next", due = "", start = "", project = "", focused = false },
}
local dir = tmp
require("repouso_safe").writeFile(Mindwtr.detailsPath(dir), Mindwtr.serializeDetails(tasks, 100))
local sel = Mindwtr.select(tasks, now)
T.eq(Mindwtr.checklistLine(dir, sel, 100), "Lista 1 de 3: Leite · Pão", "só os pendentes, com a contagem")
T.eq(Mindwtr.checklistLine(dir, sel, 100), "Lista 1 de 3: Leite · Pão", "segunda vez: da memória")
T.eq(select(3, Mindwtr.checklistLine(dir, sel, 100)), "Lista 1/3: Leite · Pão", "5.4.3: forma curta para colunas estreitas")
tasks[1].details.checklist[2].done = true; tasks[1].details.checklist[3].done = true
require("repouso_safe").writeFile(Mindwtr.detailsPath(dir), Mindwtr.serializeDetails(tasks, 101))
T.ok(Mindwtr.checklistLine(dir, sel, 101) == nil, "lista completa: some")
T.ok(Mindwtr.checklistLine(dir, nil, 101) == nil and Mindwtr.checklistLine(dir, { focus = {}, today = {} }, 101) == nil, "sem tarefa: nada")
local vctx = { mode = "standby", now = now, events = {}, books = {}, tasks_line = "1 tarefa para hoje",
    checklist_line = "Lista 1 de 3: Leite · Pão" }
local found_list, list_tap = false, false
local okl, lview = pcall(V.build, vctx)
T.ok(okl, "tela com a lista monta")
local function scan2(w) if type(w) ~= "table" then return end
    if w.text == vctx.checklist_line then found_list = true end
    for _, c in ipairs(w) do scan2(c) end end
if okl then scan2(lview); for _, h in ipairs(lview.repouso_hits) do if h.action.tasks then list_tap = true end end end
T.ok(found_list and list_tap, "lista na tela, e o toque abre as tarefas")

T.suite("projetos do Mindwtr")
local raw = {
    projects = { { id = "p1", title = "Tese" }, { id = "p2", title = "casa" }, { id = "p3", title = "Velho", status = "archived" },
                 { id = "p4", title = "Apagado", deletedAt = "x" } },
    tasks = {
        { projectId = "p1", status = "done", completedAt = "x", title = "a" },
        { projectId = "p1", status = "next", title = "b" },
        { projectId = "p1", status = "waiting", title = "c" },
        { projectId = "p1", status = "next", title = "d", deletedAt = "x" },
        { projectId = "p2", status = "done", title = "e" },
        { projectId = "p3", status = "next", title = "f" },
        { projectId = "p1", status = "next", title = "g", cancelledAt = "x" },
    },
}
local ps = Mindwtr.projectStats(raw)
T.eq(#ps, 2, "só projetos ativos")
T.eq(ps[1].title, "casa", "ordem de nome, sem diferenciar maiúsculas")
T.ok(ps[2].done == 1 and ps[2].total == 3 and ps[2].open == 2, "1 de 3 feitas (apagadas e canceladas não contam)")
local back = Mindwtr.parseProjects(Mindwtr.serializeProjects(ps))
T.ok(#back == 2 and back[2].title == "Tese" and back[2].total == 3, "grava e lê de volta")
T.eq(#Mindwtr.parseProjects("lixo"), 0, "arquivo estranho: lista vazia")
T.eq(#Mindwtr.projectStats({ tasks = {} }), 0, "sem projetos")
local ptasks = Mindwtr.projectTasks({
    { title = "x", project = "Tese", status = "next", due = "", start = "" },
    { title = "y", project = "Tese", status = "next", due = "2026-12-20", start = "" },
    { title = "z", project = "Tese", status = "next", due = "", start = "", focused = true },
    { title = "w", project = "Outro", status = "next", due = "", start = "" } }, "Tese", now)
local order = {}
for _, it in ipairs(ptasks) do order[#order + 1] = it.title end
T.eq(table.concat(order, ""), "zyx", "foco, prazo e depois a ordem")
local Panels = require("repouso_panels")
local c = V.palette(false)
T.ok(#Panels.projectItems(400, c, ps, function() end) == 2, "janela de projetos: um item por projeto")
T.ok(#Panels.projectItems(400, c, {}, nil) == 1, "sem projetos: aviso")
local ok_items, items = pcall(Panels.taskItems, 400, c, { focus = {}, today = {}, next = {}, list = ptasks, list_label = "A FAZER" }, now)
T.ok(ok_items and #items == 4, "tarefas do projeto (rótulo + 3)")

T.suite("leitura da semana")
local week = { days = {}, total = 0, best = 0 }
for i = 0, 6 do
    local secs = (i % 2 == 0) and 1800 or 0
    week.days[#week.days + 1] = { day = loc(2026, 12, 6 + i), secs = secs }
    week.total = week.total + secs
    week.best = math.max(week.best, secs)
end
local okw, witems = pcall(Panels.readingWeekItems, 400, c, week, 30)
-- 6.0.1: números, espaço, barras verticais, espaço e a legenda da meta
T.ok(okw and #witems == 5, "números, barras e a legenda da meta")
local function findText(w, needle) if type(w) ~= "table" then return false end
    if type(w.text) == "string" and w.text:find(needle, 1, true) then return true end
    for _, ch in ipairs(w) do if findText(ch, needle) then return true end end
    return false end
T.ok(okw and findText(witems[1], "2 h") and findText(witems[1], "na semana"), "total da semana")
T.ok(okw and findText(witems[1], "4 de 7"), "dias que cumpriram a meta")
T.ok(okw and findText(witems[3], "hoje") and findText(witems[3], "30"), "barras com os minutos e o dia")
T.ok(#Panels.readingWeekItems(400, c, nil, 0) == 1, "sem estatísticas: aviso")
local Stats = require("repouso_extras").Stats
T.ok(Stats.week({ db_path = "/nao/existe" }) == nil, "sem banco: nil")
local sctx = { mode = "standby", now = now, events = {}, books = {}, show_battery = true,
    stats = { today_secs = 600, streak = 3 }, daily_goal_min = 30 }
local reading_tap = false
for _, h in ipairs(V.build(sctx).repouso_hits) do if h.action.reading then reading_tap = true end end
T.ok(reading_tap, "toque nas estatísticas abre a semana")

T.suite("guarda-chuva no lembrete")
local orig_load = Weather.load
Weather.load = function() return { hourly = { { time = loc(2026, 12, 12, 10), pop = 80 } } } end
local ev = { summary = "Consulta", location = "Centro", start = loc(2026, 12, 12, 9, 10), finish = loc(2026, 12, 12, 10, 30) }
T.eq(plug:rainReminder(ev, now), " · leve guarda-chuva", "chuva durante o evento")
T.ok(plug:rainReminder({ summary = "Online", start = ev.start, finish = ev.finish }, now) == nil, "sem local: nada")
Weather.load = function() return { hourly = { { time = loc(2026, 12, 12, 15), pop = 80 } } } end
T.ok(plug:rainReminder(ev, now) == nil, "chuva só depois do evento: nada")
plug:setSetting("rain_reminder", false)
Weather.load = function() return { hourly = { { time = loc(2026, 12, 12, 10), pop = 80 } } } end
T.ok(plug:rainReminder(ev, now) == nil, "pode desligar")
plug:setSetting("rain_reminder", nil)
Weather.load = orig_load
local Extras = require("repouso_extras")
local txt, rev = Extras.Agenda.reminder({ ev }, now, 15)
T.ok(txt and rev == ev, "lembrete devolve o evento")

T.suite("ícones noturnos")
T.eq(Weather.icon(0, true), "lua", "céu limpo de noite")
T.eq(Weather.icon(2, true), "parcial-noite", "parcialmente nublado de noite")
T.eq(Weather.icon(63, true), "chuva", "chuva continua chuva")
T.eq(Weather.icon(0), "sol", "de dia")
local sun = { daily = { { date = loc(2026, 12, 12, 12), sunrise = loc(2026, 12, 12, 5), sunset = loc(2026, 12, 12, 19) } } }
T.ok(Weather.isNight(sun, loc(2026, 12, 12, 20)) and not Weather.isNight(sun, loc(2026, 12, 12, 12)), "pelo pôr do sol")
T.ok(Weather.isNight(nil, loc(2026, 12, 12, 3)) and not Weather.isNight(nil, loc(2026, 12, 12, 10)), "sem previsão: 18h–6h")
local f = io.open("icons/lua.svg"); T.ok(f ~= nil, "ícone da lua existe"); if f then f:close() end
f = io.open("icons/parcial-noite.svg"); T.ok(f ~= nil, "ícone parcial noturno existe"); if f then f:close() end

T.suite("relógio com atualização parcial")
local base = { mode = "standby", now = loc(2026, 12, 12, 9, 41), events = { { summary = "Reunião", start = loc(2026, 12, 12, 14), finish = loc(2026, 12, 12, 15) } }, books = {} }
local v1 = V.build(base)
base.now = loc(2026, 12, 12, 9, 42)
local v2 = V.build(base)
T.ok(v1.repouso_sig and v1.repouso_sig == v2.repouso_sig, "só o minuto mudou: mesma assinatura")
T.ok(v2.repouso_clock ~= nil, "relógio marcado")
base.events[1].summary = "Reunião adiada"
T.ok(V.build(base).repouso_sig ~= v2.repouso_sig, "evento mudou: assinatura muda")
local Screen = require("repouso_screen")
local Geom = require("ui/geometry")
local fake = { plugin = plug, dimen = Geom:new{ x = 0, y = 0, w = 600, h = 800 }, [1] = v2,
    _prev_sig = v1.repouso_sig, _prev_marks = { clock = { rect = { x = 36, y = 90, w = 260, h = 110 }, text = "09:41" } } }
for id, m in pairs(v2.repouso_marks) do
    if id ~= "clock" then fake._prev_marks[id] = { rect = { x = 36, y = 300, w = 260, h = 30 }, text = m.mark_text } end
end
local r = Screen.clockOnlyRect(fake, "ui")
T.ok(r and r.x == 0 and r.w == 600 and r.y == 90 and r.h == 110, "faixa do relógio na largura toda")
T.ok(Screen.clockOnlyRect(fake, "full") == nil, "refresh completo continua completo")
fake._prev_sig = "outra"
T.ok(Screen.clockOnlyRect(fake, "ui") == nil, "algo mudou: tela toda")
fake._prev_sig = v1.repouso_sig
plug:setSetting("partial_clock", false)
T.ok(Screen.clockOnlyRect(fake, "ui") == nil, "pode desligar")
plug:setSetting("partial_clock", nil)

T.suite("erros com a solução")
T.ok(Main.explainError("Trabalho: HTTP 403", "calendar"):find("URL secreta", 1, true), "calendário recusado")
T.ok(Main.explainError("HTTP 404", "mindwtr"):find("data.json", 1, true), "pasta do Mindwtr")
T.ok(Main.explainError("timeout", "weather"):find("roteador", 1, true), "conexão lenta")
T.ok(Main.explainError("certificate verify failed"):find("data e a hora", 1, true), "certificado")
T.eq(Main.explainError("algo novo"), "algo novo", "erro desconhecido fica como está")
local e1 = Main.explainError("chave do Pirate Weather recusada", "weather")
T.eq(Main.explainError(e1, "weather"), e1, "não repete a solução")

T.suite("novidades antes de atualizar")
local Updater = require("repouso_updater")
local notes = "# Novidades\n\n## 3.1.0\n- Coisa nova\n- Outra\n\n## 3.0.0\n- Grande\n\n## 2.10.0\n- Antiga\n"
local ch = Updater.changesSince(notes, "3.0.0")
T.ok(ch:find("Versão 3.1.0", 1, true) and ch:find("• Coisa nova", 1, true) and not ch:find("Grande", 1, true), "só o que é mais novo que a instalada")
T.ok(Updater.changesSince(notes, "2.9.1"):find("Antiga", 1, true), "várias versões")
T.ok(Updater.changesSince(notes, "3.1.0") == nil, "nada novo: nil")
T.ok(Updater.changesSince(nil, "1.0") == nil, "sem arquivo: nil")
local long = "## 9.0\n" .. string.rep("- " .. string.rep("á", 80) .. "\n", 15)
local lc = Updater.changesSince(long, "1.0")
T.ok(lc:find("… e mais 3", 1, true), "lista longa resumida")
T.ok(Updater.wanted("NOVIDADES.md"), "novidades vão junto na atualização")
local fn = io.open("NOVIDADES.md"); T.ok(fn ~= nil, "arquivo de novidades existe")
if fn then
    local t = fn:read("*a"); fn:close()
    T.ok(t:find("## " .. Updater.installed(), 1, true), "novidades da versão instalada")
end

T.suite("configuração guiada")
local wt = plug:wizardText()
T.ok(wt:find("1. Cidade do clima: não definida", 1, true) and wt:find("4. Fonte do clima", 1, true), "mostra os passos e o estado")
plug:setSetting("weather_city", "Vila")
T.ok(plug:wizardText():find("✓ 1. Cidade do clima: Vila", 1, true), "passo feito marcado")
plug:setSetting("weather_city", nil)
T.ok(pcall(plug.startWizard, plug), "abre sem erro")
T.ok(plug._wizard_active, "fica ativa até \"Pronto\"")
plug._wizard_active = false

os.execute("rm -rf '" .. tmp .. "'")
