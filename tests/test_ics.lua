-- Testes do parser ICS (regras de repetição e fusos).
local T = require("testlib")
local Ics = require("repouso_icsparser")

local function cal(body, extra)
    return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n" .. (extra or "") .. body .. "END:VCALENDAR\r\n"
end

local function vevent(lines)
    return "BEGIN:VEVENT\r\n" .. table.concat(lines, "\r\n") .. "\r\nEND:VEVENT\r\n"
end

local function at(y, m, d, H, M)
    return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 }
end

-- Datas (locais) das ocorrências entre duas datas.
local function dates(text, from, to, f)
    local evs = Ics.parse(text, "t")
    local out = {}
    for _, o in ipairs(Ics.occurrences(evs, from, to)) do
        table.insert(out, os.date(f or "%Y-%m-%d", o.start))
    end
    return out
end
local function utc(text, from, to)
    local evs = Ics.parse(text, "t")
    local out = {}
    for _, o in ipairs(Ics.occurrences(evs, from, to)) do
        table.insert(out, os.date("!%Y-%m-%d %H:%M", o.start))
    end
    return out
end

T.suite("calendário civil")
for _, c in ipairs{ {1970,1,1}, {2000,2,29}, {2026,12,11}, {1900,3,1}, {2100,12,31} } do
    local dn = Ics.daysFromCivil(c[1], c[2], c[3])
    local y, m, d = Ics.civilFromDays(dn)
    T.eq(string.format("%d-%d-%d", y, m, d), string.format("%d-%d-%d", c[1], c[2], c[3]), "ida e volta")
end
T.eq(Ics.weekday(Ics.daysFromCivil(2026, 12, 11)), 6, "11/12/2026 é sexta")
T.eq(Ics.weekday(Ics.daysFromCivil(1970, 1, 1)), 5, "01/01/1970 é quinta")

T.suite("eventos simples")
local t = cal(vevent{ "UID:a", "SUMMARY:Reunião\\, sala 3", "DTSTART:20261214T130000Z", "DTEND:20261214T150000Z" })
local evs = Ics.parse(t, "x")
local occ = Ics.occurrences(evs, at(2026,12,1), at(2026,12,31))
T.eq(#occ, 1, "um evento")
T.eq(occ[1].summary, "Reunião, sala 3", "escape de vírgula")
T.eq(occ[1].finish - occ[1].start, 7200, "duração 2h")
T.list(utc(t, at(2026,12,1), at(2026,12,31)), { "2026-12-14 13:00" }, "UTC")

local allday = cal(vevent{ "UID:b", "SUMMARY:Feriado", "DTSTART;VALUE=DATE:20261225", "DTEND;VALUE=DATE:20261226" })
occ = Ics.occurrences(Ics.parse(allday), at(2026,12,1), at(2026,12,31))
T.eq(occ[1].all_day, true, "dia inteiro")
T.eq(os.date("%Y-%m-%d %H:%M", occ[1].start), "2026-12-25 00:00", "meia-noite local")

T.suite("RRULE mensal com ordinais")
T.list(dates(cal(vevent{ "UID:c", "SUMMARY:Reunião", "DTSTART:20260113T140000", "RRULE:FREQ=MONTHLY;BYDAY=2TU" }),
    at(2026,1,1), at(2026,6,30)),
    { "2026-01-13", "2026-02-10", "2026-03-10", "2026-04-14", "2026-05-12", "2026-06-09" }, "2ª terça")
T.list(dates(cal(vevent{ "UID:d", "SUMMARY:Fecho", "DTSTART:20260130T090000", "RRULE:FREQ=MONTHLY;BYDAY=-1FR;COUNT=4" }),
    at(2026,1,1), at(2026,12,31)),
    { "2026-01-30", "2026-02-27", "2026-03-27", "2026-04-24" }, "última sexta, COUNT=4")
T.list(dates(cal(vevent{ "UID:e", "SUMMARY:Aluguel", "DTSTART;VALUE=DATE:20260131", "RRULE:FREQ=MONTHLY;BYMONTHDAY=-1" }),
    at(2026,1,1), at(2026,4,30)),
    { "2026-01-31", "2026-02-28", "2026-03-31", "2026-04-30" }, "último dia do mês")
T.list(dates(cal(vevent{ "UID:f", "SUMMARY:Dia 31", "DTSTART;VALUE=DATE:20260131", "RRULE:FREQ=MONTHLY" }),
    at(2026,1,1), at(2026,5,31)),
    { "2026-01-31", "2026-03-31", "2026-05-31" }, "dia 31 pula meses curtos")
T.list(dates(cal(vevent{ "UID:g", "SUMMARY:Último dia útil", "DTSTART:20260130T100000",
    "RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1" }), at(2026,1,1), at(2026,5,31)),
    { "2026-01-30", "2026-02-27", "2026-03-31", "2026-04-30", "2026-05-29" }, "BYSETPOS=-1")

T.suite("RRULE semanal, diária e anual")
T.list(dates(cal(vevent{ "UID:h", "SUMMARY:Aula", "DTSTART:20261201T080000",
    "RRULE:FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20261211T235959Z" }), at(2026,11,1), at(2026,12,31)),
    { "2026-12-01", "2026-12-03", "2026-12-08", "2026-12-10" }, "terças e quintas até UNTIL")
T.list(dates(cal(vevent{ "UID:i", "SUMMARY:Quinzenal", "DTSTART:20261130T100000",
    "RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE" }), at(2026,11,30), at(2026,12,31)),
    { "2026-11-30", "2026-12-02", "2026-12-14", "2026-12-16", "2026-12-28", "2026-12-30" }, "a cada 2 semanas")
T.list(dates(cal(vevent{ "UID:j", "SUMMARY:Dias úteis", "DTSTART:20261210T070000",
    "RRULE:FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR" }), at(2026,12,10), at(2026,12,16,23,59)),
    { "2026-12-10", "2026-12-11", "2026-12-14", "2026-12-15", "2026-12-16" }, "diária só em dias úteis")
T.list(dates(cal(vevent{ "UID:k", "SUMMARY:Aniversário", "DTSTART;VALUE=DATE:20000229", "RRULE:FREQ=YEARLY" }),
    at(2026,1,1), at(2029,12,31)), { "2028-02-29" }, "29 de fevereiro só em ano bissexto")
T.list(dates(cal(vevent{ "UID:l", "SUMMARY:Dia das mães", "DTSTART;VALUE=DATE:20200510",
    "RRULE:FREQ=YEARLY;BYMONTH=5;BYDAY=2SU" }), at(2026,1,1), at(2027,12,31)),
    { "2026-05-10", "2027-05-09" }, "2º domingo de maio")
T.list(dates(cal(vevent{ "UID:m", "SUMMARY:Antigo", "DTSTART:20150105T090000", "RRULE:FREQ=DAILY" }),
    at(2026,12,11), at(2026,12,13,23,59)), { "2026-12-11", "2026-12-12", "2026-12-13" }, "regra diária antiga")
T.list(dates(cal(vevent{ "UID:n", "SUMMARY:Contado", "DTSTART:20150105T090000", "RRULE:FREQ=WEEKLY;COUNT=600" }),
    at(2026,6,1), at(2026,6,30)), { "2026-06-01", "2026-06-08", "2026-06-15", "2026-06-22", "2026-06-29" },
    "COUNT longo continua contando")

T.suite("EXDATE, RDATE e RECURRENCE-ID")
local rec = (vevent{ "UID:r1", "SUMMARY:Grupo", "DTSTART;TZID=America/Sao_Paulo:20261201T190000",
        "RRULE:FREQ=WEEKLY", "EXDATE;TZID=America/Sao_Paulo:20261208T190000",
        "RDATE;TZID=America/Sao_Paulo:20261210T190000" })
    .. vevent{ "UID:r1", "SUMMARY:Grupo (adiado)", "RECURRENCE-ID;TZID=America/Sao_Paulo:20261215T190000",
        "DTSTART;TZID=America/Sao_Paulo:20261216T190000" }
local list = {}
for _, o in ipairs(Ics.occurrences(Ics.parse(cal(rec)), at(2026,12,1), at(2026,12,24))) do
    table.insert(list, os.date("!%m-%d %H:%M", o.start) .. " " .. o.summary)
end
T.list(list, { "12-01 22:00 Grupo", "12-10 22:00 Grupo", "12-16 22:00 Grupo (adiado)", "12-22 22:00 Grupo" },
    "exceções e instância alterada")

T.suite("fusos horários")
T.list(utc(cal(vevent{ "UID:z1", "SUMMARY:SP", "DTSTART;TZID=America/Sao_Paulo:20261214T100000" }),
    at(2026,12,1), at(2026,12,31)), { "2026-12-14 13:00" }, "São Paulo sem VTIMEZONE (UTC-3)")
T.list(utc(cal(vevent{ "UID:z2", "SUMMARY:Lisboa", "DTSTART;TZID=Europe/Lisbon:20260715T100000" }),
    at(2026,7,1), at(2026,7,31)), { "2026-07-15 09:00" }, "Lisboa no verão (UTC+1)")
T.list(utc(cal(vevent{ "UID:z3", "SUMMARY:Lisboa", "DTSTART;TZID=Europe/Lisbon:20261215T100000" }),
    at(2026,12,1), at(2026,12,31)), { "2026-12-15 10:00" }, "Lisboa no inverno (UTC+0)")
T.list(utc(cal(vevent{ "UID:z4", "SUMMARY:NY", "DTSTART;TZID=America/New_York:20260310T090000" }),
    at(2026,3,1), at(2026,3,31)), { "2026-03-10 13:00" }, "Nova York após o 2º domingo de março")

local vtz = table.concat({
    "BEGIN:VTIMEZONE", "TZID:Custom/Zone",
    "BEGIN:STANDARD", "DTSTART:19701025T030000", "TZOFFSETFROM:+0200", "TZOFFSETTO:+0100",
    "RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU", "END:STANDARD",
    "BEGIN:DAYLIGHT", "DTSTART:19700329T020000", "TZOFFSETFROM:+0100", "TZOFFSETTO:+0200",
    "RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU", "END:DAYLIGHT",
    "END:VTIMEZONE", "" }, "\r\n")
T.list(utc(cal(vtz .. vevent{ "UID:z5", "SUMMARY:V", "DTSTART;TZID=Custom/Zone:20260701T120000" }),
    at(2026,6,1), at(2026,7,31)), { "2026-07-01 10:00" }, "VTIMEZONE no verão")
T.list(utc(cal(vtz .. vevent{ "UID:z6", "SUMMARY:I", "DTSTART;TZID=Custom/Zone:20261201T120000" }),
    at(2026,11,1), at(2026,12,31)), { "2026-12-01 11:00" }, "VTIMEZONE no inverno")

-- VTIMEZONE antigo de São Paulo, com horário de verão encerrado em 2019 (UNTIL)
local sp = table.concat({
    "BEGIN:VTIMEZONE", "TZID:America/Sao_Paulo",
    "BEGIN:DAYLIGHT", "DTSTART:20181104T000000", "TZOFFSETFROM:-0300", "TZOFFSETTO:-0200",
    "RRULE:FREQ=YEARLY;BYMONTH=11;BYDAY=1SU;UNTIL=20181104T030000Z", "END:DAYLIGHT",
    "BEGIN:STANDARD", "DTSTART:20190217T000000", "TZOFFSETFROM:-0200", "TZOFFSETTO:-0300",
    "END:STANDARD",
    "END:VTIMEZONE", "" }, "\r\n")
T.list(utc(cal(sp .. vevent{ "UID:z7", "SUMMARY:SP", "DTSTART;TZID=America/Sao_Paulo:20261205T100000" }),
    at(2026,12,1), at(2026,12,31)), { "2026-12-05 13:00" }, "VTIMEZONE de SP após o fim do horário de verão")

T.suite("nome do calendário e cancelados")
local _, meta = Ics.parse(cal(vevent{ "UID:q", "DTSTART:20261212T100000Z", "STATUS:CANCELLED" },
    "X-WR-CALNAME:Trabalho\r\n"))
T.eq(meta.name, "Trabalho", "X-WR-CALNAME")
T.eq(#Ics.occurrences(Ics.parse(cal(vevent{ "UID:q", "DTSTART:20261212T100000Z", "STATUS:CANCELLED" })),
    at(2026,12,1), at(2026,12,31)), 0, "evento cancelado some")

T.suite("regras malformadas não derrubam")
local bad = cal(vevent{ "UID:x", "SUMMARY:Ruim", "DTSTART:20261212T100000", "RRULE:FREQ=MONTHLY;BYMONTH=2;BYMONTHDAY=30" })
    .. vevent{ "UID:y", "SUMMARY:Sem data" } .. vevent{ "UID:w", "SUMMARY:Semanal ISO", "DTSTART:20261212T100000",
    "RRULE:FREQ=YEARLY;BYWEEKNO=20" }
T.list(dates(bad, at(2026,12,1), at(2027,12,31)), { "2026-12-12", "2026-12-12" }, "só DTSTART")

T.suite("7.18: exceção numa data que o aparelho não representa (Kindle de 32 bits, depois de 2037)")
do
    local real_time = os.time
    os.time = function(t) if t and t.year and t.year > 2037 then return nil end return real_time(t) end
    local ok, evs = pcall(require("repouso_icsparser").parse, cal(vevent{ "UID:z", "SUMMARY:Aula", "DTSTART:20261212T100000",
        "RRULE:FREQ=WEEKLY", "EXDATE:20500101T100000" }))
    os.time = real_time
    T.ok(ok and #evs == 1, "o calendário inteiro não se perde: " .. tostring(ok or evs))
end
