-- Calendários: calendarios.txt com rótulos, nomes, contagem e URLs mascaradas.
local T = require("testlib")
local S = require("stubs")
local Store = require("repouso_calendarstore")

local dir = S.dir .. "/repouso"
local SECRET = "https://calendar.google.com/calendar/ical/x%40group/private-abc123/basic.ics"
S.write(dir .. "/calendarios.txt", table.concat({
    "\239\187\191# Coloque uma URL por linha. Linhas com # são comentários e esta é longa.",
    "",
    "# Pessoal",
    "https://example.com/pessoal.ics",
    "",
    "Trabalho | " .. SECRET,
    "webcal://example.com/feriados.ics",
    "ftp://ignorado",
}, "\r\n"))

T.suite("calendarios.txt")
local urls, labels = Store.fileUrls(dir)
T.list(urls, { "https://example.com/pessoal.ics", SECRET, "webcal://example.com/feriados.ics" }, "URLs válidas")
T.eq(labels["https://example.com/pessoal.ics"], "Pessoal", "rótulo do comentário acima")
T.eq(labels[SECRET], "Trabalho", "rótulo com |")
T.eq(labels["webcal://example.com/feriados.ics"], nil, "sem rótulo")
T.eq(Store.describeUrl(SECRET, labels), "Trabalho", "mensagem usa o rótulo")
T.eq(Store.describeUrl("https://calendar.google.com/x/private-zz/basic.ics"), "calendar.google.com/…", "sem rótulo: só o host")

T.suite("nomes e etiquetas")
local function ics(name, summary, when)
    return "BEGIN:VCALENDAR\r\n" .. (name and ("X-WR-CALNAME:" .. name .. "\r\n") or "")
        .. "BEGIN:VEVENT\r\nUID:" .. summary .. "\r\nSUMMARY:" .. summary .. "\r\nDTSTART:" .. when
        .. "\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
end
local soon = os.date("%Y%m%dT%H%M%S", os.time() + 3 * 3600)
S.write(Store.cacheFileFor(dir, "https://example.com/pessoal.ics"), ics("Agenda X", "Treino", soon))
S.write(Store.cacheFileFor(dir, SECRET), ics("Grupo Trabalho", "Reunião #contagem", soon))
S.write(dir .. "/aulas.ics", ics(nil, "Aula", soon))
Store.invalidate()
local evs = Store.upcoming(dir, urls, 7, os.time(), labels)
local by = {}
for _, e in ipairs(evs) do by[e.summary] = e.calendar end
T.eq(by["Treino"], "Pessoal", "rótulo do calendarios.txt vence X-WR-CALNAME")
T.eq(by["Reunião #contagem"], "Trabalho", "rótulo com |")
T.eq(by["Aula"], "aulas", "arquivo local usa o nome do arquivo")
T.eq(Store.calendar_count, 3, "três calendários")
for _, e in ipairs(evs) do
    T.ok(not tostring(e.calendar):find("private", 1, true), "etiqueta nunca mostra a URL secreta")
end

T.suite("eventos marcados para contagem")
local tagged = Store.tagged(dir, urls, "#contagem", 366, os.time(), labels)
T.eq(#tagged, 1, "um evento marcado")
T.eq(tagged[1] and tagged[1].summary, "Reunião #contagem", "o evento certo")
