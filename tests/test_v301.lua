-- 3.0.1: lista do foco com várias tarefas, modo foco com início = fim,
-- configuração guiada que não volta sozinha, detalhes dos itens da agenda.
local T = require("testlib")
local S = require("stubs")
local Mindwtr = require("repouso_mindwtr")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/.cache'")

local function cl(...)
    local out = {}
    for _, x in ipairs({ ... }) do out[#out + 1] = { done = x:sub(1, 1) == "+", title = x:sub(2) } end
    return out
end

T.suite("lista do foco com várias tarefas em foco")
local tasks = {
    { title = "Sem lista", status = "next", due = "", start = "", project = "", focused = true },
    { title = "Mercado", status = "next", due = "", start = "", project = "", focused = true,
      details = { checklist = cl("+Arroz", "-Leite", "-Pão") } },
    { title = "Viagem", status = "next", due = "2026-12-20", start = "", project = "", focused = true,
      details = { checklist = cl("-Passagem", "-Hotel") } },
    { title = "Completa", status = "next", due = "2026-12-12", start = "", project = "", focused = true,
      details = { checklist = cl("+A", "+B") } },
}
local function line(list, stamp)
    require("repouso_safe").writeFile(Mindwtr.detailsPath(tmp), Mindwtr.serializeDetails(list, stamp))
    return Mindwtr.checklistLine(tmp, Mindwtr.select(list, now), stamp)
end
T.eq(line(tasks, 1), "Viagem 0/2 (+1 lista): Passagem · Hotel",
    "a primeira sem lista e a completa são puladas; prazo mais próximo primeiro; \"+1\" antes dos itens")
tasks[3].due = ""
T.eq(line(tasks, 2), "Mercado 1/3 (+1 lista): Leite · Pão", "sem prazo: vale a ordem do Mindwtr")
tasks[3].details.priority = "urgent"
T.eq(line(tasks, 3), "Viagem 0/2 (+1 lista): Passagem · Hotel", "sem prazo: prioridade maior primeiro")
tasks[2].details.checklist = cl("+Arroz", "+Leite", "+Pão")
T.eq(line(tasks, 4), "Lista 0 de 2: Passagem · Hotel", "uma lista só: formato curto")
local today_only = {
    { title = "Foco sem lista", status = "next", due = "", start = "", project = "", focused = true },
    { title = "Pagar contas", status = "next", due = "2026-12-12", start = "", project = "", focused = false,
      details = { checklist = cl("-Luz", "-Água") } },
}
T.eq(line(today_only, 5), "Lista 0 de 2: Luz · Água", "foco sem lista: vale a lista de uma tarefa para hoje")
local long = { { title = "Uma tarefa com um título bem comprido demais para caber", status = "next", due = "", start = "",
    project = "", focused = true, details = { checklist = cl("-x") } },
    { title = "Outra", status = "next", due = "", start = "", project = "", focused = true, details = { checklist = cl("-y") } } }
local l = line(long, 6)
T.ok(l:find("…", 1, true) and l:find("(+1 lista)", 1, true), "título longo encurtado")

T.suite("modo foco: início igual ao fim não liga o dia todo")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("ics_dir", tmp)
plug:setSetting("focus_mode", true)
plug:setSetting("focus_from", 22); plug:setSetting("focus_to", 22)
T.ok(not plug:inFocusTime(loc(2026, 12, 12, 12)) and not plug:inFocusTime(loc(2026, 12, 12, 22, 30)), "22 h às 22 h: sem efeito")
plug:setSetting("focus_to", 23)
T.ok(plug:inFocusTime(loc(2026, 12, 12, 22, 30)), "22 h às 23 h: funciona")
plug:setSetting("focus_mode", nil); plug:setSetting("focus_from", nil); plug:setSetting("focus_to", nil)

T.suite("configuração guiada não volta sozinha")
local shown_before
local function wizardShown()
    for i = shown_before + 1, #S.shown do
        local w = S.shown[i]
        if type(w.title) == "string" and w.title:find("Configuração guiada", 1, true) then return true end
    end
    return false
end
local UIManager = require("ui/uimanager")
local queued = {}
local orig_sched = UIManager.scheduleIn
UIManager.scheduleIn = function(_, _, f) queued[#queued + 1] = f end
local function run() local q = queued; queued = {}; for _, f in ipairs(q) do f() end end
plug:startWizard()
local dlg = S.shown[#S.shown]
T.ok(dlg.tap_close_callback ~= nil, "fechar tocando fora tem tratamento")
dlg.tap_close_callback()
shown_before = #S.shown
plug:wizardNext(); run()
T.ok(not wizardShown(), "fechada sem \"Pronto\": não reaparece ao mexer no menu")
plug:startWizard()
plug._wizard_step_at = os.time() -- um passo começado nela
shown_before = #S.shown
plug:wizardNext(); run()
T.ok(wizardShown(), "depois de um passo, volta")
shown_before = #S.shown
plug:wizardNext(); run()
T.ok(not wizardShown(), "volta uma vez só por passo")
plug._wizard_step_at = os.time() - 3600
shown_before = #S.shown
plug:wizardNext(); run()
T.ok(not wizardShown() and not plug._wizard_active, "passo esquecido há uma hora: não volta")
UIManager.scheduleIn = orig_sched

T.suite("detalhes dos itens da agenda")
local Panels = require("repouso_panels")
local V = require("repouso_view")
local c = V.palette(false)
T.eq(Panels.eventWhen({ start = loc(2026, 12, 11, 22, 30), finish = loc(2026, 12, 11, 23, 30) }),
    "sexta-feira, 11 de dezembro · 22:30–23:30", "evento com hora")
T.eq(Panels.eventWhen({ start = loc(2026, 12, 11), finish = loc(2026, 12, 12), all_day = true }),
    "Dia todo · sexta-feira, 11 de dezembro", "dia todo")
T.eq(Panels.eventWhen({ start = loc(2026, 12, 11), finish = loc(2026, 12, 14), all_day = true }),
    "11 a 13 de dezembro (dia todo)", "vários dias")
T.eq(Panels.eventWhen({ start = loc(2026, 12, 31), finish = loc(2027, 1, 2), all_day = true }),
    "31 de dezembro a 1 de janeiro (dia todo)", "vira o mês")
T.eq(Panels.eventWhen({ start = loc(2026, 12, 11, 22), finish = loc(2026, 12, 12, 1) }),
    "11/12 22:00 até 12/12 01:00", "atravessa a meia-noite")
T.eq(Panels.eventWhen({ start = loc(2026, 12, 11, 22), finish = loc(2026, 12, 12, 0) }),
    "sexta-feira, 11 de dezembro · 22:00–00:00", "termina à meia-noite: mesmo dia")
local desc = "Pauta da reunião:<br>1. Orçamento &amp; prazos<br><br><br>Mais em https://exemplo.com/doc\n"
    .. "-::~:~::~:~:~:~:~:~:~:~::-\nParticipar com o Google Meet: https://meet.google.com/abc-defg-hij\n"
    .. "Saiba mais https://support.google.com\n-::~:~::~:~:~:~:~:~:~:~::-"
local clean = Panels.cleanDescription(desc)
T.eq(clean, "Pauta da reunião:\n1. Orçamento & prazos\n\nMais em", "sem HTML, sem links, sem o convite do Meet")
T.ok(Panels.cleanDescription("https://meet.google.com/x") == nil, "só o link da reunião: nada")
T.ok(Panels.cleanDescription(nil) == nil and Panels.cleanDescription("") == nil, "sem descrição")
local big = Panels.cleanDescription(string.rep("ação ", 600), 100)
T.ok(#big <= 100 + 3 and big:sub(-3) == "…", "descrição longa cortada sem quebrar letra")
local okd, items = pcall(Panels.eventDetailItems, 400, c, { summary = "Reunião", start = loc(2026, 12, 11, 10),
    finish = loc(2026, 12, 11, 11), location = "Sala 2", calendar = "Trabalho", description = desc })
T.ok(okd and #items >= 6, "janela do evento monta (título, quando, local, calendário, descrição)")
T.ok(pcall(Panels.eventDetailItems, 400, c, { summary = "Natal", start = loc(2026, 12, 25), finish = loc(2026, 12, 26),
    all_day = true, is_holiday = true, calendar = "Feriado" }), "feriado")
T.ok(pcall(Panels.eventDetailItems, 400, c, { start = loc(2026, 12, 25) }), "evento sem título nem fim")

-- toque na agenda: cada evento é tocável e abre o item certo
local events = {
    { summary = "Reunião", start = loc(2026, 12, 12, 10), finish = loc(2026, 12, 12, 11), calendar = "Trabalho" },
    { summary = "Natal", start = loc(2026, 12, 25), finish = loc(2026, 12, 26), all_day = true, is_holiday = true },
}
local tapped
local aitems = Panels.agendaItems(nil, 400, c, events, now, function(e) tapped = e end)
local taps = {}
for _, it in ipairs(aitems) do if type(it) == "table" and it.tap_callback then taps[#taps + 1] = it end end
T.eq(#taps, 2, "um toque por evento")
taps[2].tap_callback()
T.eq(tapped, events[2], "abre o evento tocado")
T.eq(#(function() local n = {} for _, it in ipairs(Panels.agendaItems(nil, 400, c, events, now)) do
    if type(it) == "table" and it.tap_callback then n[#n + 1] = it end end return n end)(), 0, "sem on_tap: nada tocável (compatível)")

-- tarefa do Mindwtr na agenda abre os detalhes da tarefa, com "‹ Agenda"
local mt = { { title = "Pagar luz", status = "next", due = "2026-12-12", start = "", project = "Casa", focused = false } }
local de = Mindwtr.dueEvents(mt, now, now + 7 * 86400, now)
T.ok(de[1].task and de[1].task.order == 1 and de[1].task.title == "Pagar luz", "evento da tarefa leva a tarefa")
require("repouso_safe").writeFile(Mindwtr.cachePath(tmp), Mindwtr.serialize(mt, 50))
Mindwtr.invalidate()
local p1 = Panels.showEvent(plug, de[1], 2)
T.ok(p1 and p1.title == "Tarefa" and p1.buttons[1].text == "‹ Agenda", "tarefa: detalhes da tarefa, voltando para a agenda")
local p2 = Panels.showEvent(plug, events[1], 1)
T.ok(p2 and p2.title == "Evento" and p2.subtitle == "Trabalho", "evento: janela do evento")
local p3 = Panels.showEvent(plug, events[2])
T.ok(p3 and p3.title == "Feriado", "feriado: janela do feriado")
local ok_ag = pcall(Panels.showAgenda, plug, 3)
T.ok(ok_ag, "agenda reabre na página de antes (ou na última que existe)")

os.execute("rm -rf '" .. tmp .. "'")
