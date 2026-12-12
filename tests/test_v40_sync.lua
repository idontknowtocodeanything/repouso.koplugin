-- 4.0: CalDAV com usuário e senha e "marcar tarefa como feita" (servidor simulado).
local T = require("testlib")
local S = require("stubs")
local H = require("repouso_http")
local CalDav = require("repouso_caldav")
local Mindwtr = require("repouso_mindwtr")
local CS = require("repouso_calendarstore")
local Ics = require("repouso_icsparser")

-- "JSON" do teste: literais de tabela Lua (o KOReader usa o rapidjson)
local function ser(v)
    if type(v) == "table" then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = "[" .. ser(k) .. "]=" .. ser(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return type(v) == "string" and string.format("%q", v) or tostring(v)
end
H.decodeJSON = function(text) local f = loadstring("return " .. text); return f and f() end
H.encodeJSON = ser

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

T.suite("marcar tarefa como feita")
local function appdata()
    return { tasks = {
        { id = "t1", title = "Revisar texto", status = "next", dueDate = "2027-03-10", updatedAt = "x" },
        { id = "t2", title = "Ler artigo", status = "inbox" },
        { id = "t3", title = "Duplicada", status = "next" }, { id = "t4", title = "Duplicada", status = "next" },
        { id = "t5", title = "Feita antes", status = "done", completedAt = "y" },
    }, projects = {}, settings = { keep = true } }
end
local d = appdata()
T.ok(Mindwtr.markDone(d, { title = "Revisar texto", due_raw = "2027-03-10" }, 0), "acha pelo título e prazo")
T.eq(d.tasks[1].status, "done", "status feito")
T.eq(d.tasks[1].completedAt, "1970-01-01T00:00:00.000Z", "data de conclusão")
T.eq(d.tasks[1].updatedAt, d.tasks[1].completedAt, "atualizado agora (a sincronização do Mindwtr usa isso)")
local _, e1 = Mindwtr.markDone(appdata(), { title = "Duplicada", due_raw = "" })
T.ok(e1 and e1:find("mais de uma", 1, true), "nome repetido: não arrisca")
local _, e2 = Mindwtr.markDone(appdata(), { title = "Feita antes" })
T.ok(e2 and e2:find("não está mais ativa", 1, true), "já feita: avisa")
T.ok(Mindwtr.markDone(appdata(), { title = "Revisar texto" }), "sem prazo informado: só o título")

local server_data = ser(appdata())
local put
local function server(etag, put_code)
    return { request = function(url, opts)
        if opts.method == "PUT" then
            put = { body = opts.body, ifmatch = opts.headers["If-Match"], auth = opts.headers.Authorization }
            if put_code then return nil, "HTTP " .. put_code, put_code end
            return "", nil, 204
        end
        return server_data, nil, 200, etag and { etag = etag } or {}
    end }
end
put = nil
T.ok(Mindwtr.completeTask("https://dav/m", "u", "p", { title = "Ler artigo", due_raw = "" }, server('"v7"'), 0), "grava no servidor")
T.eq(put.ifmatch, '"v7"', "só se o arquivo não mudou (If-Match)")
local saved = H.decodeJSON(put.body)
local st = {}
for _, t in ipairs(saved.tasks) do st[t.id] = t.status end
T.ok(st.t2 == "done" and st.t1 == "next" and st.t5 == "done", "só a tarefa escolhida muda")
T.ok(saved.settings and saved.settings.keep, "o resto do arquivo fica igual")
put = nil
local ok3, e3 = Mindwtr.completeTask("https://dav/m", "u", "p", { title = "Ler artigo" }, server(nil), 0)
T.ok(not ok3 and e3:find("ETag", 1, true) and put == nil, "servidor sem ETag: não grava")
local ok4, e4 = Mindwtr.completeTask("https://dav/m", "u", "p", { title = "Ler artigo" }, server('"v7"', 412), 0)
T.ok(not ok4 and e4:find("mudou no servidor", 1, true), "mudou no meio-tempo: avisa e não sobrescreve")
local ok5, e5 = Mindwtr.completeTask("https://dav/m", "u", "p", { title = "Não existe" }, server('"v7"'), 0)
T.ok(not ok5 and e5:find("não está mais ativa", 1, true), "tarefa sumiu: nada gravado")

T.suite("botão Feita só com a opção ligada")
local P = require("repouso_panels")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
local function buttons()
    local pop = P.showTaskDetails(plug, { title = "Ler artigo", order = 1 }, 0)
    local list = {}
    for _, b in ipairs(pop.buttons) do list[#list + 1] = b.text end
    return table.concat(list, ",")
end
T.ok(not buttons():find("Feita", 1, true), "desligado: só lê")
plug:setSetting("mindwtr_write", true)
T.ok(not buttons():find("Feita", 1, true), "4.0.2: desligado mesmo com a opção antiga ligada")
Main.TASK_WRITE = true
T.ok(buttons():find("Feita", 1, true), "quando voltar: botão Feita")
Main.TASK_WRITE = false
plug:setSetting("mindwtr_write", false)
