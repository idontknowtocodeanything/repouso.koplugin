-- 3.10: declined invitations, refreshing without internet, "continue" in the memory
-- of the books block, midnight rollover, "Tomorrow" at night, battery in
-- days, theme on long press of the clock and the week in the month window.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local UI = require("ui/uimanager")
local Ics = require("repouso_icsparser")
local dir = S.dir .. "/v310"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
local function at(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0 } end

T.suite("convites recusados")
local ics = table.concat({
    "BEGIN:VCALENDAR", "X-WR-CALNAME:pessoa@exemplo.com",
    "BEGIN:VEVENT", "UID:a", "SUMMARY:Aceito", "DTSTART:20300311T080000", "DTEND:20300311T090000",
    "ATTENDEE;PARTSTAT=ACCEPTED:mailto:pessoa@exemplo.com", "END:VEVENT",
    "BEGIN:VEVENT", "UID:b", "SUMMARY:Recusado", "DTSTART:20300311T100000", "DTEND:20300311T110000",
    "ATTENDEE;CN=Pessoa;PARTSTAT=DECLINED:MAILTO:Pessoa@Exemplo.com",
    "ATTENDEE;PARTSTAT=ACCEPTED:mailto:outra@exemplo.com", "END:VEVENT",
    "BEGIN:VEVENT", "UID:c", "SUMMARY:Outro recusou", "DTSTART:20300311T120000", "DTEND:20300311T130000",
    "ATTENDEE;PARTSTAT=DECLINED:mailto:outra@exemplo.com", "END:VEVENT",
    "END:VCALENDAR" }, "\r\n")
local evs, meta = Ics.parse(ics, "Pessoal")
T.eq(meta.owner, "pessoa@exemplo.com", "dono pelo nome do calendário")
local occ = Ics.occurrences(evs, at(2030, 3, 11), at(2030, 3, 12))
local declined = {}
for _, o in ipairs(occ) do if o.declined then declined[#declined + 1] = o.summary end end
T.eq(table.concat(declined, ","), "Recusado", "só o recusado por você")
T.eq(#Main.dropDeclined(occ), 2, "some da lista")
local plain = Ics.parse((ics:gsub("X%-WR%-CALNAME:pessoa@exemplo.com", "X-WR-CALNAME:Família")), "Família")
local occ2 = Ics.occurrences(plain, at(2030, 3, 11), at(2030, 3, 12))
T.eq(#Main.dropDeclined(occ2), 3, "calendário sem e-mail no nome: nada some")
T.eq(#plug:filterCalendars(occ, at(2030, 3, 11)), 2, "opção ligada: filtrado na tela")
plug:setSetting("hide_declined", false)
T.eq(#plug:filterCalendars(occ, at(2030, 3, 11)), 3, "desligada: aparece")
plug:setSetting("hide_declined", nil)

T.suite("atualizar sem internet")
local queue = {}
local orig_sched = UI.scheduleIn
UI.scheduleIn = function(_, secs, f) queue[#queue + 1] = { secs, f } end
local orig_refresh = plug.refreshAll
plug.refreshAll = function() end -- refused to turn on Wi-Fi: never finishes
S.infos = {}
plug:runAction({ refresh = true })
UI.scheduleIn = orig_sched
local waited
for _, q in ipairs(queue) do if q[1] == 45 then waited = q[2] end end
T.ok(waited ~= nil, "espera um pouco")
waited()
T.ok((S.infos[#S.infos] or ""):find("Sem internet", 1, true), "avisa que nada foi atualizado")
plug.refreshAll = orig_refresh

T.suite("bloco dos livros e o \"continuar\"")
local base = { show_covers = true, dark = false, show_icons = true, books = {}, current_book = { file = "/a.epub" } }
local k1 = V.booksKey(base, 500, 300)
base.continue_reading = true
T.ok(V.booksKey(base, 500, 300) ~= k1, "o rótulo entra na chave")

T.suite("virada da meia-noite")
local E = require("repouso_extras")
local evs3 = {
    { summary = "Hoje cedo", start = at(2030, 3, 10, 9), finish = at(2030, 3, 10, 10) },
    { summary = "Amanhã cedo", start = at(2030, 3, 11, 8), finish = at(2030, 3, 11, 9) },
}
local before, after = at(2030, 3, 10, 23, 59), at(2030, 3, 11, 0, 0)
local function ctxAt(t)
    return { mode = "standby", now = t, events = evs3, books = {}, week_strip = V.weekStrip(evs3, t),
        today_line = E.Agenda.todayLine(evs3, t) }
end
local va, vb = V.build(ctxAt(before)), V.build(ctxAt(after))
T.ok(va.repouso_sig ~= vb.repouso_sig, "a data mudou: tela toda (não só o relógio)")
T.ok(V.weekStrip(evs3, after)[1].today and V.weekStrip(evs3, after)[1].has, "faixa começa no novo dia")
T.ok(tostring(E.Agenda.todayLine(evs3, after)):find("Amanhã cedo", 1, true) ~= nil
    or tostring(E.Agenda.todayLine(evs3, after)):find("08:00", 1, true) ~= nil, "resumo de hoje já é o do novo dia")
local Screen = require("repouso_screen")
local Geom = require("ui/geometry")
local fake = { plugin = plug, dimen = Geom:new{ x = 0, y = 0, w = 600, h = 800 }, [1] = vb,
    _prev_sig = va.repouso_sig, _prev_marks = {} }
for id, m in pairs(va.repouso_marks) do fake._prev_marks[id] = { rect = { x = 0, y = 0, w = 10, h = 10 }, text = m.mark_text } end
T.eq(Screen.clockOnlyRect(fake, "ui"), nil, "painel redesenha tudo na meia-noite")

T.suite("à noite: o primeiro compromisso")
local f = io.open(dir .. "/agenda.ics", "w")
f:write(table.concat({ "BEGIN:VCALENDAR", "X-WR-CALNAME:Casa",
    "BEGIN:VEVENT", "UID:x", "SUMMARY:Reunião", "DTSTART:20300311T080000", "DTEND:20300311T090000", "END:VEVENT",
    "BEGIN:VEVENT", "UID:y", "SUMMARY:Dentista", "DTSTART:20300311T140000", "DTEND:20300311T150000", "END:VEVENT",
    "END:VCALENDAR" }, "\r\n"))
f:close()
require("repouso_calendarstore").invalidate()
T.eq(plug:tomorrowText(at(2030, 3, 10, 22)), "Amanhã: 08:00 Reunião", "22 h: o de amanhã")
T.eq(plug:tomorrowText(at(2030, 3, 11, 2)), "Hoje: 08:00 Reunião", "2 h: já é hoje")
T.eq(plug:tomorrowText(at(2030, 3, 11, 9)), "Hoje: 14:00 Dentista", "o que já passou não conta")
T.eq(plug:tomorrowText(at(2030, 3, 12, 22)), "Amanhã: agenda livre", "nada marcado")
local vt = V.build({ mode = "screensaver", now = at(2030, 3, 10, 22), events = {}, books = {}, tomorrow_text = "Amanhã: 08:00 Reunião" })
T.ok(vt.repouso_marks.tomorrow ~= nil, "linha na tela de descanso")
T.eq(plug:buildContext("screensaver").tomorrow_text, nil, "sem a opção da noite: não aparece")

T.suite("bateria em dias")
local log = {}
local h = 3600
log = Main.addBatterySample(log, 0, 90, false)
log = Main.addBatterySample(log, 600, 90, false)
T.eq(#log, 1, "menos de 1 hora: não anota de novo")
log = Main.addBatterySample(log, 12 * h, 88, false)
log = Main.addBatterySample(log, 24 * h, 86, false)
T.eq(Main.batteryDays(log, 86), 22, "4% por dia, 86%: ~22 dias")
T.eq(Main.batteryDays({ { 0, 90 }, { 6 * h, 89 } }, 89), nil, "pouco tempo: não sabe")
T.eq(#Main.addBatterySample(log, 30 * h, 95, false), 1, "recarregou: recomeça")
T.eq(#Main.addBatterySample(log, 30 * h, 86, true), 0, "na tomada: zera")
local vbat = V.build({ mode = "screensaver", now = at(2030, 3, 10, 22), events = {}, books = {}, show_battery = true, battery_days = 22 })
local found
local function walk(w, d) if type(w) ~= "table" or d > 40 then return end
    if type(w.text) == "string" and w.text:find("~22 dias", 1, true) then found = true end
    for _, c in ipairs(w) do walk(c, d + 1) end end
walk(vbat, 0)
T.ok(found, "\"~22 dias\" ao lado da bateria")
T.eq(plug:getSetting("battery_log"), nil, "nada guardado de início")
local keys = {}
for _, k in ipairs(Main.exportKeys()) do keys[k] = true end
T.ok(not keys.battery_log, "não vai para o arquivo exportado")

T.suite("tema no toque longo do relógio")
plug:setSetting("theme", "light")
T.eq(plug:toggleTheme(), true, "claro → escuro")
T.eq(plug:getSetting("theme"), "dark", "guardado")
T.eq(plug:toggleTheme(), false, "escuro → claro")
plug:setSetting("theme", nil)
local rendered = 0
local scr = setmetatable({ static = false, plugin = plug, render = function() rendered = rendered + 1 end,
    hitAt = function() return { month = true } end }, { __index = Screen })
Screen.onHoldRefresh(scr, nil, { pos = { x = 1, y = 1 } })
T.ok(rendered == 1 and plug:getSetting("theme") ~= nil, "toque longo no relógio troca e redesenha")
plug:setSetting("theme", nil)

T.suite("semana na janela do mês")
local P = require("repouso_panels")
local orig_eb = plug.eventsBetween
plug.eventsBetween = function() return {} end
local pop = P.showMonth(plug, 0)
local week_btn
for _, b in ipairs(pop.buttons) do if b.text == "Semana" then week_btn = b end end
T.ok(week_btn ~= nil, "botão Semana")
local orig_show = P.showAgenda
local got
P.showAgenda = function(_, _, opts) got = opts end
week_btn.callback()
P.showAgenda = orig_show
T.ok(got and got.days == 7 and got.back and got.back.text == "‹ Mês", "lista de 7 dias com volta ao mês")
local wpop = P.showAgenda(plug, nil, { days = 7, title = "Semana", back = { text = "‹ Mês", callback = function() end } })
T.ok(wpop.subtitle:find("7 dias", 1, true) and wpop.buttons[1].text == "‹ Mês", "janela da semana")
plug.eventsBetween = orig_eb
os.execute("rm -rf '" .. dir .. "'")
