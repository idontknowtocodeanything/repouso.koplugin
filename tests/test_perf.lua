-- Smoothness: memory of occurrences and waiting for background work.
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
local later = Store.upcoming(dir, {}, 7, now + 2 * 3600) -- 10:00: the 9 o'clock one has already ended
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

T.suite("7.18: só o idioma em uso fica na memória")
local I18n = require("repouso_i18n")
I18n.setLanguage("pt")
T.ok(rawget(I18n.DICT, "en") == nil and rawget(I18n.DICT, "es") == nil, "português: nenhum dicionário")
T.eq(I18n.T("Hoje"), "Hoje", "português sem dicionário")
I18n.setLanguage("en")
T.ok(rawget(I18n.DICT, "en") and rawget(I18n.DICT, "es") == nil, "inglês: lido já na escolha, sem o espanhol")
T.eq(I18n.T("Hoje"), "Today", "traduz")
local en = I18n.DICT.en
I18n.setLanguage("en")
T.ok(I18n.DICT.en == en, "o mesmo idioma não é lido de novo")
I18n.setLanguage("es")
T.ok(rawget(I18n.DICT, "en") == nil and I18n.T("Hoje") == "Hoy", "espanhol: o inglês sai")
T.ok(package.loaded["repouso_i18n_texts"] == nil, "a tabela dos três idiomas não fica presa")
I18n.setLanguage("pt")

T.suite("7.18: agenda com muitas tarefas gera pouco lixo")
local Mindwtr = require("repouso_mindwtr")
local tasks = {}
for i = 1, 300 do tasks[i] = { title = "Tarefa " .. i, status = "next", due = os.date("%Y-%m-%d", now + (i % 10) * 86400) } end
local cal = { { summary = "Aula", start = now, finish = now + 3600 }, { summary = "Feira", start = now + 86400, finish = now + 2 * 86400, all_day = true } }
local function build() return Mindwtr.mergeEvents(cal, Mindwtr.dueEvents(tasks, now, now + 9 * 86400, now)) end
build()
-- the smallest of three: LuaJIT sometimes compiles mid-measurement and adds its own memory
local list, kb
for _ = 1, 3 do
    collectgarbage(); collectgarbage("stop")
    local before = collectgarbage("count")
    list = build()
    kb = math.min(kb or math.huge, collectgarbage("count") - before)
    collectgarbage("restart")
end
T.ok(#list > 250 and kb < 900, string.format("montagem da agenda: %.0f KB (antes, mais de 2.000)", kb))
T.eq(Mindwtr.parseDate("2026-12-12T14:00"), Mindwtr.parseDate("2026-12-12T14:00"), "prazo repetido: o mesmo resultado")
T.eq(select(2, Mindwtr.parseDate("2026-12-12")), false, "prazo sem hora continua sem hora")
T.eq(Mindwtr.parseDate("sem data"), nil, "texto que não é data")
do -- 7.18: another time zone on the Kindle: the next task reading redoes the calculations
    local ffi = require("ffi")
    pcall(ffi.cdef, "int setenv(const char *, const char *, int); int unsetenv(const char *); void tzset(void);")
    local before = os.getenv("TZ")
    local function zone(z)
        if z then ffi.C.setenv("TZ", z, 1) else ffi.C.unsetenv("TZ") end
        ffi.C.tzset()
    end
    local function midnight() return os.date("%d/%m %H:%M", (Mindwtr.parseDate("2026-12-24"))) end
    zone("BRT3")
    Mindwtr.load("/nada")
    T.eq(midnight(), "24/12 00:00", "prazo à meia-noite daqui")
    local now = 1798081200 -- 24/12 00:00 in Brasília
    T.eq(Mindwtr.item({ due = "2026-12-23" }, 1, now).overdue, true, "vencida ontem")
    zone("CET-1")
    Mindwtr.load("/nada")
    T.eq(midnight(), "24/12 00:00", "fuso novo: meia-noite de lá")
    zone("UTC+10")
    Mindwtr.load("/nada")
    T.eq(Mindwtr.item({ due = "2026-12-23" }, 1, now).overdue, false, "mesmo instante, ainda dia 23 lá: não venceu")
    zone(before)
    Mindwtr.load("/nada")
end
