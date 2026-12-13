-- Recursos novos: proteção de erros, meta, ritmo, bateria, resumo de hoje,
-- lembrete, agenda só de hoje, tema automático e detalhes do livro.
local T = require("testlib")
local S = require("stubs")
local Extras = require("repouso_extras")
local V = require("repouso_view")

T.suite("erros não fecham o KOReader")
local Safe = require("repouso_safe")
S.infos = {}
T.eq(Safe.call("teste", function() error("bum") end), true, "erro vira evento tratado")
T.ok(tostring(Safe.last_error):find("bum", 1, true), "erro anotado")
T.ok(#S.infos == 1, "mensagem na tela")
local a, b = Safe.call("teste", function() return nil, 2 end)
T.ok(a == nil and b == 2, "valores devolvidos sem erro (inclusive nil)")
local Popup = require("repouso_popup")
local pop = Popup:new{ title = "X", colors = V.palette(false), pages = { require("ui/widget/verticalspan"):new{ width = 1 } },
    buttons = { { text = "Quebra", callback = function() error("falha no botão") end } } }
local bt
local function findBT(w) if type(w) ~= "table" then return end if w.buttons and w.show_parent then bt = w return end for _, c in ipairs(w) do findBT(c) end end
findBT(pop.frame)
S.infos = {}
local okb = pcall(bt.buttons[#bt.buttons][1].callback)
T.ok(okb and #S.infos == 1, "botão com erro mostra mensagem em vez de quebrar")

T.suite("janelas de texto, menu e eventos protegidos")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.shown = {}
plug:cityDialog(nil)
local dlg = S.shown[#S.shown]
T.ok(dlg and dlg.buttons, "janela da cidade aberta")
dlg.getInputText = function() error("teclado quebrado") end
S.infos = {}
local okd = pcall(dlg.buttons[1][2].callback)
T.ok(okd and #S.infos == 1, "erro no botão Buscar vira mensagem")
local mi = {}
plug:addToMainMenu(mi)
local first = mi.repouso.sub_item_table[1]
local orig_show = plug.showStandby
plug.showStandby = function() error("tela quebrada") end
S.infos = {}
T.ok(pcall(first.callback, nil) and #S.infos == 1, "erro num item do menu vira mensagem")
plug.showStandby = orig_show
local orig_patch = Main.patchScreensaver
Main.patchScreensaver = function() error("patch quebrado") end
S.infos = {}
local okr, ret = pcall(plug.onSuspend, plug)
T.ok(okr and ret == nil, "erro ao suspender não fecha e não bloqueia o evento para outros plugins")
Main.patchScreensaver = orig_patch
S.infos = {}

T.suite("meta diária e ritmo")
T.eq(Extras.Stats.goalText(18 * 60, 30), "18 de 30 min hoje", "meta em andamento")
T.eq(Extras.Stats.goalText(31 * 60, 30), "meta de 30 min cumprida", "meta cumprida")
T.eq(Extras.Stats.goalText(600, 0), nil, "meta desligada")
T.eq(Extras.Stats.goalLeft(18 * 60, 30), "faltam 12 min para a meta", "quanto falta para a meta")
T.eq(Extras.Stats.goalLeft(29 * 60 + 30, 30), "falta 1 min para a meta", "falta um minuto")
T.eq(Extras.Stats.goalLeft(0, 90), "faltam 1 h 30 para a meta", "mais de uma hora")
T.eq(Extras.Stats.goalLeft(31 * 60, 30), "meta de 30 min cumprida", "meta cumprida")
T.eq(Extras.Stats.goalLeft(18 * 60, 30, true), "faltam 12 min", "curto, para o cartão")
T.eq(Extras.Stats.goalLeft(600, 0), nil, "sem meta: nada")
T.eq(Extras.Stats.daysToFinish(4 * 3600, 3600), 4, "4 h restantes a 1 h/dia: 4 dias")
T.eq(Extras.Stats.daysToFinish(600, 3600), 1, "menos de um dia: 1")
T.eq(Extras.Stats.daysToFinish(3600, 60), nil, "pouca leitura: sem previsão")

T.suite("resumo de hoje e lembrete")
local now = os.time{ year = 2026, month = 12, day = 11, hour = 13, min = 50 }
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h, min = m or 0 } end
local evs = {
    { summary = "Café", start = at(11, 9), finish = at(11, 10) },               -- já passou
    { summary = "Feira", start = at(11, 0), finish = at(12, 0), all_day = true },
    { summary = "Reunião", location = "Sala 2", start = at(11, 14), finish = at(11, 15) },
    { summary = "Jantar", start = at(11, 20), finish = at(11, 22) },
    { summary = "Amanhã", start = at(12, 9), finish = at(12, 10) },
}
T.eq(#Extras.Agenda.today(evs, now), 3, "hoje: só os que não terminaram")
T.eq(Extras.Agenda.todayLine(evs, now), "3 eventos hoje · próximo 14:00 Reunião", "linha de hoje")
T.eq(Extras.Agenda.todayLine({ evs[2] }, now), "1 evento hoje (dia todo)", "só dia todo")
T.eq(Extras.Agenda.todayLine({ evs[5] }, now), nil, "nada hoje")
T.eq(Extras.Agenda.reminder(evs, now, 15), "Em 10 min · Reunião · Sala 2", "lembrete")
T.eq(Extras.Agenda.reminder(evs, now, 5), nil, "fora da janela")
T.eq(Extras.Agenda.reminder(evs, now, 0), nil, "desligado")

T.suite("tela com os recursos novos")
local function ctx()
    return { mode = "standby", now = now, events = evs, days_ahead = 7, max_events = 8,
        books = {}, show_covers = false, getCover = function() end, show_battery = true,
        clock_size = "medium", clock_bold = true, show_weather = false,
        stats = { today_secs = 18 * 60, streak = 3 }, daily_goal_min = 30,
        today_line = Extras.Agenda.todayLine(evs, now), reminder = Extras.Agenda.reminder(evs, now, 15) }
end
local view = V.build(ctx())
local H = 800 - 36 - (36 + math.floor(36 * 0.11))
T.ok(view[1][1][1]:getSize().h <= H, "cabe na tela com resumo e lembrete")
local week_hits = 0
for _, h in ipairs(view.repouso_hits) do if h.action.week then week_hits = week_hits + 1 end end
T.ok(week_hits >= 3, "agenda, resumo e lembrete abrem a agenda")
S.battery = 9
local c2 = ctx(); c2.reminder = nil
local found_low = false
local function scan(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" and w.text:find("carregue", 1, true) and w.bold then found_low = true end
    for _, c in ipairs(w) do scan(c) end end
scan(V.build(c2))
T.ok(found_low, "bateria baixa em destaque")
S.battery = nil
local c3 = ctx(); c3.mode = "screensaver"; c3.reminder = nil; c3.agenda_scale = 1.2
c3.events = Extras.Agenda.today(evs, now)
T.ok(V.build(c3)[1][1][1]:getSize().h <= H, "agenda só de hoje com letras maiores cabe")

T.suite("tema automático")
local Weather = require("repouso_weather")
T.eq(Weather.parseLocalTime("2026-12-11T05:21"), at(11, 5, 21), "hora local do sol")
local wdata = { daily = { { date = at(11, 12), sunrise = at(11, 5, 21), sunset = at(11, 19, 42) } } }
local rise, set = Weather.sunTimes(wdata, now)
T.ok(rise == at(11, 5, 21) and set == at(11, 19, 42), "nascer e pôr de hoje")
local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
d:setSetting("theme", "night_hours"); d:setSetting("night_from", 21); d:setSetting("night_to", 7)
T.ok(d:wantsDark(at(11, 22)) and d:wantsDark(at(11, 6)), "escuro à noite")
T.ok(not d:wantsDark(at(11, 12)), "claro de dia")
local origLoad = Weather.load
Weather.load = function() return wdata end
d:setSetting("theme", "sun")
T.ok(d:wantsDark(at(11, 20)) and not d:wantsDark(at(11, 19, 30)), "escurece no pôr do sol")
Weather.load = function() return nil end
T.ok(d:wantsDark(at(11, 18, 30)) and not d:wantsDark(at(11, 17)), "sem previsão: 18h às 6h")
Weather.load = origLoad
S.settings.night_mode = true
d:setSetting("theme", "dark")
T.eq(d:isDarkRender(), false, "modo noturno do KOReader já inverte: plugin desenha claro")
S.settings.night_mode = nil
T.eq(d:isDarkRender(), true, "tema escuro")
d:setSetting("theme", "auto")

T.suite("livro: detalhes e não sugerir")
local Panels = require("repouso_panels")
local f = S.dir .. "/books/livro.epub"
S.sidecars[f] = { percent_finished = 0.42, summary = { status = "reading" },
    annotations = { { pos0 = "a", text = "Um grifo longo o bastante para valer como trecho do livro." } } }
S.bookinfo[f] = { title = "O Livro", authors = "Autora Um" }
local info = Panels.bookInfo(f)
T.eq(info.title, "O Livro", "título")
T.eq(info.author, "Autora Um", "autor")
T.eq(info.percent, 0.42, "progresso")
T.ok(info.quote and info.quote:find("grifo", 1, true), "último grifo")
T.ok(Panels.bookContent(500, V.palette(false), info), "conteúdo monta")
local p1 = Panels.showBook(d, f, true)
T.eq(#p1.buttons, 2, "lendo agora: Abrir e Fechar")
local p2 = Panels.showBook(d, f, false)
T.eq(#p2.buttons, 4, "sugestão: Abrir, Hoje não, Nunca, Fechar")
d:skipBook("/b/hoje.epub", false)
d:skipBook("/b/nunca.epub", true)
local sk = d:skippedBooks()
T.ok(sk["/b/hoje.epub"] and sk["/b/nunca.epub"], "não sugeridos")
local _, ex = d:currentAndExclude()
T.ok(ex["/b/hoje.epub"] and ex["/b/nunca.epub"], "fora das sugestões")
d:setSetting("skip_today", { day = "2000-01-01", files = { "/b/hoje.epub" } })
T.ok(not d:skippedBooks()["/b/hoje.epub"], "\"hoje não\" vale só hoje")
d:clearNeverSuggest()
T.ok(not d:skippedBooks()["/b/nunca.epub"], "lista \"nunca\" limpa")

T.suite("toque longo no painel")
local Screen = require("repouso_screen")
local opened
local origShow = Panels.showBook
Panels.showBook = function(_, file, cur) opened = { file, cur } end
local scr = { static = false, plugin = d, hitAt = function() return { open = "/b/x.epub", current = true } end }
Screen.onHoldRefresh(scr, nil, { pos = { x = 1, y = 1 } })
T.ok(opened and opened[1] == "/b/x.epub" and opened[2] == true, "abre os detalhes do livro")
Panels.showBook = origShow
