-- 4.0: CalDAV com usuário e senha (servidor simulado); tarefas só leitura.
local T = require("testlib")
local S = require("stubs")
local H = require("repouso_http")
local CalDav = require("repouso_caldav")
local Mindwtr = require("repouso_mindwtr")
local CS = require("repouso_calendarstore")
local Ics = require("repouso_icsparser")

H.decodeJSON = function(text) local f = loadstring("return " .. text); return f and f() end

T.suite("CalDAV: endereço e servidor")
T.eq(CalDav.normalize("caldav https://n.exemplo/dav/cal/ana/p/"), "caldav+https://n.exemplo/dav/cal/ana/p/", "linha \"caldav https://\"")
T.eq(CalDav.normalize("CalDAV https://n.exemplo/x"), "caldav+https://n.exemplo/x", "maiúsculas")
T.eq(CalDav.normalize("https://n.exemplo/x.ics"), nil, "URL comum não é CalDAV")
local servers = {
    { name = "Outro", address = "https://outro.exemplo/dav", username = "x", password = "y" },
    { name = "Nuvem", address = "https://n.exemplo/remote.php/dav/files/ana", username = "ana", password = "s3" },
    { name = "Nuvem raiz", address = "https://n.exemplo/", username = "ana2", password = "s4" },
}
T.eq(CalDav.findServer("caldav+https://n.exemplo/remote.php/dav/calendars/ana/p/", servers).name, "Nuvem", "o endereço mais parecido")
T.eq(CalDav.findServer("caldav+https://sem.exemplo/c/", servers), nil, "sem servidor: nil")
local body = CalDav.reportBody(os.time{ year = 2027, month = 3, day = 1, hour = 0 }, os.time{ year = 2027, month = 4, day = 1, hour = 0 })
T.ok(body:find("time%-range start=\"202[67]%d%d%d%dT%d+Z\" end=\"2027") and body:find("calendar%-query"), "REPORT com janela de datas")

T.suite("CalDAV: resposta do servidor")
local ms = [==[<?xml version="1.0"?><d:multistatus xmlns:d="DAV:" xmlns:cal="urn:ietf:params:xml:ns:caldav">
<d:response><d:href>/c/1.ics</d:href><d:propstat><d:prop><cal:calendar-data>BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VTIMEZONE
TZID:America/Sao_Paulo
BEGIN:STANDARD
DTSTART:19700101T000000
TZOFFSETFROM:-0300
TZOFFSETTO:-0300
END:STANDARD
END:VTIMEZONE
BEGIN:VEVENT
UID:a
SUMMARY:Aula &amp; prova
DTSTART;TZID=America/Sao_Paulo:20270310T100000
DTEND;TZID=America/Sao_Paulo:20270310T110000
END:VEVENT
END:VCALENDAR
</cal:calendar-data></d:prop></d:propstat></d:response>
<d:response><d:href>/c/2.ics</d:href><d:propstat><d:prop><cal:calendar-data><![CDATA[BEGIN:VCALENDAR
BEGIN:VTIMEZONE
TZID:America/Sao_Paulo
END:VTIMEZONE
BEGIN:VEVENT
UID:b
SUMMARY:Semanal
DTSTART:20270301T120000Z
DURATION:PT1H
RRULE:FREQ=WEEKLY
END:VEVENT
END:VCALENDAR]]></cal:calendar-data></d:prop></d:propstat></d:response></d:multistatus>]==]
local ics, n = CalDav.mergeMultistatus(ms)
T.eq(n, 2, "dois eventos")
local _, tzn = ics:gsub("BEGIN:VTIMEZONE", "")
T.eq(tzn, 1, "o fuso aparece uma vez")
local evs = Ics.parse(ics, "c")
T.eq(#evs, 2, "o .ics junto é lido pelo parser")
T.ok(ics:find("Aula & prova", 1, true), "texto do XML desescapado")
local calls = {}
local fake = { request = function(url, opts)
    calls[#calls + 1] = { url = url, method = opts.method or "GET", auth = opts.headers and opts.headers.Authorization }
    if opts.method == "REPORT" then return ms, nil, 207 end
    return nil, "HTTP 405", 405
end }
local got = CalDav.fetch("caldav+https://n.exemplo/c/", servers[2], 0, 1, fake)
T.ok(got and got:find("UID:b", 1, true), "REPORT baixa os eventos")
T.eq(calls[1].url, "https://n.exemplo/c/", "sem o prefixo caldav+")
T.eq(calls[1].auth, H.basicAuth("ana", "s3").Authorization, "usuário e senha do Armazenamento em nuvem")
local deny = { request = function() return nil, "HTTP 401", 401 end }
local _, err = CalDav.fetch("caldav+https://n.exemplo/c/", servers[2], 0, 1, deny)
T.ok(err and err:find("Armazenamento em nuvem", 1, true), "senha recusada: diz onde trocar")
local noreport = { request = function(_, opts)
    if opts.method == "REPORT" then return nil, "HTTP 405", 405 end
    return "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:z\nEND:VEVENT\nEND:VCALENDAR\n", nil, 200
end }
T.ok((CalDav.fetch("caldav+https://n.exemplo/c/", servers[2], 0, 1, noreport) or ""):find("UID:z", 1, true), "sem REPORT: baixa o calendário inteiro")
local empty = { request = function() return '<d:multistatus xmlns:d="DAV:"></d:multistatus>', nil, 207 end }
T.ok((CalDav.fetch("caldav+https://n.exemplo/c/", servers[2], 0, 1, empty) or ""):find("BEGIN:VCALENDAR", 1, true), "sem eventos na janela: calendário vazio, sem erro")

T.suite("CalDAV: na lista de calendários")
local dir = S.dir .. "/v40sync"
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/.cache'")
local f = io.open(dir .. "/calendarios.txt", "w")
f:write("# Faculdade\ncaldav https://n.exemplo/remote.php/dav/calendars/ana/fac/\nCasa | caldav https://n.exemplo/c/casa/\nhttps://x.exemplo/a.ics\n")
f:close()
local urls, labels = CS.fileUrls(dir)
T.eq(urls[1], "caldav+https://n.exemplo/remote.php/dav/calendars/ana/fac/", "linha caldav")
T.eq(labels[urls[1]], "Faculdade", "rótulo pelo comentário")
T.eq(urls[2], "caldav+https://n.exemplo/c/casa/", "com \"Nome |\"")
T.eq(labels[urls[2]], "Casa", "rótulo com |")
T.eq(urls[3], "https://x.exemplo/a.ics", "URL comum continua igual")
T.eq(CS.describeUrl("caldav+https://n.exemplo/c/"), "n.exemplo/…", "mensagens sem o caminho")
local real_request = H.request
H.request = fake.request
CS.cloudServers = function() return servers end
local okc, errs = CS.downloadAll(dir, { urls[1] }, labels)
T.eq(okc, 1, "baixado pelo CalDAV")
T.eq(#errs, 0, "sem erros")
CS.cloudServers = function() return {} end
local okc2, errs2 = CS.downloadAll(dir, { urls[1] }, labels)
T.ok(okc2 == 0 and errs2[1]:find("Armazenamento em nuvem", 1, true), "sem servidor cadastrado: explica")
CS.cloudServers = nil
H.request = real_request

T.suite("tarefas só leitura")
local P = require("repouso_panels")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
local pop = P.showTaskDetails(plug, { title = "Ler artigo", order = 1 }, 0)
local list = {}
for _, b in ipairs(pop.buttons) do list[#list + 1] = b.text end
T.ok(not table.concat(list, ","):find("Feita", 1, true), "sem botão Feita")
T.eq(Mindwtr.completeTask, nil, "o plugin não grava no Mindwtr")
T.eq(Main.completeTaskInteractive, nil, "nem pelo painel")
