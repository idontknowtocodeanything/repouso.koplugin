-- Fluidez: memória das ocorrências e espera do trabalho em segundo plano.
local T = require("testlib")
local S = require("stubs")
local Store = require("repouso_calendarstore")
local Ics = require("repouso_icsparser")

local dir = S.dir .. "/perf"
S.write(dir .. "/a.ics", table.concat({
    "BEGIN:VCALENDAR", "BEGIN:VEVENT", "UID:1", "SUMMARY:Diário",
    "DTSTART:20261201T090000", "DTEND:20261201T100000", "RRULE:FREQ=DAILY",
    "END:VEVENT", "END:VCALENDAR" }, "\r\n"))

T.suite("memória das ocorrências")
local calls = 0
local orig = Ics.occurrences
Ics.occurrences = function(...) calls = calls + 1; return orig(...) end
local now = os.time{ year = 2026, month = 12, day = 11, hour = 8, min = 0 }
local a = Store.upcoming(dir, {}, 7, now)
local b = Store.upcoming(dir, {}, 7, now + 60)
T.eq(calls, 1, "o tique do minuto não expande de novo")
T.eq(#a, #b, "mesmo resultado")
local later = Store.upcoming(dir, {}, 7, now + 2 * 3600) -- 10:00: o das 9h já terminou
T.eq(#later, #a - 1, "eventos terminados somem sem recalcular")
T.eq(calls, 1, "ainda sem recalcular")
table.remove(b, 1)
T.eq(#Store.upcoming(dir, {}, 7, now), #a, "cópia: quem recebe pode alterar a lista")
Store.upcoming(dir, {}, 7, now + 86400)
T.eq(calls, 2, "outro dia: recalcula")
S.write(dir .. "/a.ics", (S.read(dir .. "/a.ics"):gsub("Diário", "Diário 2")) .. "\r\n")
Store.upcoming(dir, {}, 7, now)
T.eq(calls, 3, "arquivo mudou: recalcula")
Ics.occurrences = orig

T.suite("espera em segundo plano")
local Dashboard = require("main")
local ran = false
Dashboard.busy_until = 0
Dashboard.markBusy(30)
Dashboard.whenIdle(function() ran = true end)
T.ok(not ran, "abrindo livro: o trabalho espera")
Dashboard.busy_until = 0
S.runScheduled()
T.ok(ran, "depois roda")
ran = false
Dashboard.whenIdle(function() ran = true end)
T.ok(ran, "sem interação: roda na hora")
