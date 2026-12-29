-- 7.32 review: qa
local T = require("testlib")
local S = require("stubs") -- luacheck: ignore

T.suite("7.32: entre atualizar e reiniciar, um módulo novo não entra na versão da memória")
do
local lfs = require("lfs")
local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function write(p, s)
    local acc = ""
    for part in p:match("^(.*)/"):gmatch("[^/]+") do
        acc = acc .. "/" .. part; if not lfs.attributes(acc, "mode") then lfs.mkdir(acc) end
    end
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local tmp = (os.getenv("TESTDIR") or "/tmp") .. "/mistura" .. tostring({}):match("%w+$")
if tmp:sub(1, 1) ~= "/" then tmp = lfs.currentdir() .. "/" .. tmp end
local upd, safe, load = read("lib/repouso_updater.lua"), read("lib/repouso_safe.lua"), read("carregar.lua")
local function release(v)
    return {
        ["_meta.lua"] = 'return { version = "' .. v .. '" }', ["carregar.lua"] = load,
        ["main.lua"] = 'local Load = dofile(debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") .. "/carregar.lua")\n'
            .. "Load.install()\nlocal previous = Load.bridge()\nif previous then return previous end\n"
            .. "local a = require('repouso_antes')\nreturn { v = '" .. v .. "', a = a, U = require('repouso_updater') }",
        ["lib/repouso_updater.lua"] = upd, ["lib/repouso_safe.lua"] = safe,
        ["lib/repouso_antes.lua"] = "return '" .. v .. "'", ["lib/repouso_tarde.lua"] = "return '" .. v .. "'",
        ["lib/repouso_depois.lua"] = "return '" .. v .. "'", ["lib/repouso_fim.lua"] = "return '" .. v .. "'",
    }
end
local remote
local http = {
    get = function(url)
        if url:find("/commits/", 1, true) then return string.rep("a", 40) end
        if url:find("/git/trees/", 1, true) then return "arvore" end
        return remote[url:match("/a+/(.+)$") or ""], "HTTP 404"
    end,
    decodeJSON = function() local t = {}; for p in pairs(remote) do t[#t + 1] = { path = p, type = "blob" } end return { tree = t } end,
}
-- opens like KOReader and runs `fn` with this session's modules
local function session(dir, fn)
    local saved, loaders = {}, {}
    for k, v in pairs(package.loaded) do
        if tostring(k):match("^repouso_") then saved[k] = v; package.loaded[k] = nil end
    end
    for i, l in ipairs(package.loaders) do loaders[i] = l end
    local path = package.path
    package.path = ""
    local ok, err = pcall(function() fn(dofile(dir .. "/main.lua")) end)
    package.path = path
    for i = #package.loaders, 1, -1 do package.loaders[i] = nil end
    for i, l in ipairs(loaders) do package.loaders[i] = l end
    for k in pairs(package.loaded) do if tostring(k):match("^repouso_") then package.loaded[k] = nil end end
    for k, v in pairs(saved) do package.loaded[k] = v end
    T.ok(ok, tostring(err))
end
local real_lfs = package.loaded["libs/libkoreader-lfs"]
package.loaded["libs/libkoreader-lfs"] = lfs
local dir = tmp .. "/repouso.koplugin"
for f, s in pairs(release("1.0")) do write(dir .. "/" .. f, s) end

session(dir, function(p)
    remote = release("2.0")
    T.eq(p.U.install(http), "2.0", "instala")
    T.eq(require("repouso_tarde"), "1.0", "aberto só depois de atualizar: o da versão na memória")
    remote = release("3.0")
    T.eq(p.U.install(http), "3.0", "outra atualização antes de reiniciar")
    T.eq(require("repouso_depois"), "1.0", "continua o da versão na memória")
    T.eq(p.U.backupVersion(), "1.0", "e a guardada é a última que de fato rodou")
end)
session(dir, function(p)
    T.eq(p.v .. p.a .. require("repouso_tarde"), "3.03.03.0", "ao reabrir, a nova inteira")
    T.eq(p.U.restore(), "1.0", "voltar à anterior")
    T.eq(require("repouso_depois"), "3.0", "voltando também: o da versão na memória")
    T.eq(p.U.restore(), "3.0", "voltar de novo, sem reiniciar")
    T.eq(require("repouso_fim"), "3.0", "a versão da memória é a instalada")
end)
session(dir, function(p) T.eq(p.v .. p.a .. require("repouso_tarde"), "3.03.03.0", "e abre inteira") end)

T.suite("7.32: troca interrompida termina antes de abrir os módulos")
session(dir, function(p)
    remote = release("4.0")
    local real, k = os.rename, 0
    os.rename = function(a, b) -- luacheck: ignore
        if b == dir .. "/lib/repouso_antes.lua" then k = 1; error("queda") end
        return real(a, b)
    end
    pcall(p.U.install, http)
    os.rename = real -- luacheck: ignore
    T.eq(k, 1, "caiu no meio da troca")
end)
session(dir, function(p)
    T.eq(p.v .. " " .. p.a .. " " .. require("repouso_tarde"), "4.0 4.0 4.0", "uma versão só, já na primeira abertura")
    T.ok((p.U.finished_pending or 0) > 0, "e o registro diz que terminou a troca")
end)
package.loaded["libs/libkoreader-lfs"] = real_lfs
os.execute("rm -rf '" .. tmp .. "'")
end

local V = require("repouso_view")
local I18n = require("repouso_i18n")
local Ics = require("repouso_icsparser")
local function at(y, m, d, h, mi) return os.time{ year = y, month = m, day = d, hour = h or 0, min = mi or 0 } end
local function texts(w, out)
    out = out or {}
    if type(w) == "table" then
        if type(w.text) == "string" then out[#out + 1] = w.text end
        for _, ch in ipairs(w) do texts(ch, out) end
    end
    return out
end

T.suite("7.32: número da semana no horário de verão")
do
    local wrong = {}
    for y = 2024, 2030 do
        for k = 1, 366 do
            local t = os.date("*t", at(y, 1, k, 12))
            local want = tonumber(os.date("%V", at(t.year, t.month, t.day, 12)))
            if V.isoWeek(t.year, t.month, t.day) ~= want then wrong[#wrong + 1] = os.date("%d/%m/%Y", at(y, 1, k, 12)) end
        end
    end
    T.eq(#wrong, 0, "igual ao calendário ISO em todos os dias (rode também com TZ=Europe/Berlin): " .. tostring(wrong[1]))
end

T.suite("7.32: dia dentro de uma viagem não é livre")
do
    local now = at(2026, 12, 29, 9)
    local evs = {
        { summary = "Viagem", start = at(2026, 12, 29), finish = at(2027, 1, 3), all_day = true },
        { summary = "Jantar", start = at(2026, 12, 29, 22), finish = at(2026, 12, 30, 1) },
    }
    local list = {}
    for _, it in ipairs(require("repouso_panels").agendaItems(nil, 400, V.palette(false), evs, now)) do
        texts(type(it) == "table" and it.widget or it, list)
    end
    list = table.concat(list, "\n")
    for _, d in ipairs({ "30/12", "31/12", "01/01", "02/01" }) do
        T.ok(list:find(d .. " · Viagem", 1, true), "lista: " .. d .. " é da viagem")
    end
    T.ok(list:find("03/01 · sem eventos", 1, true) and list:find("04/01 · sem eventos", 1, true), "lista: depois dela, livre")
    local page = table.concat(texts(V.build({ mode = "standby", now = now, events = evs, books = {}, page = "week", pages = V.PAGES })), "\n")
    local _, trip = page:gsub("·  Viagem", "")
    local _, free = page:gsub("·  livre", "")
    T.eq(trip .. " " .. free, "4 2", "página Semana: 4 dias da viagem e 2 livres")
    local marks = {}
    for _, d in ipairs(V.weekStrip({ { summary = "Férias", start = at(2026, 12, 15), finish = at(2027, 1, 2), all_day = true } }, now)) do
        marks[#marks + 1] = d.has and "x" or "-"
    end
    T.eq(table.concat(marks), "xxxx---", "faixa dos 7 dias: férias começadas há duas semanas")
    T.eq(#V.ongoing({ evs[2] }, at(2026, 12, 30, 12)), 0, "o que só passa da meia-noite não ocupa o dia seguinte")
end

T.suite("7.32: próximo feriado do Almanaque conta o feriados.txt")
do
    local H = require("repouso_holidays")
    local real = H.loadCustom
    H.loadCustom = function() return H.parseCustom("30/12 Festa da vila") end
    local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
    plug:setSetting("show_holidays", true)
    local a = plug:almanacOptions(at(2026, 12, 29, 9), {}, false)
    H.loadCustom = real
    T.eq(a.holiday and (a.holiday.name .. " " .. a.holiday.days), "Festa da vila 1", "sem a agenda na tela")
end

T.suite("7.32: arquivo de calendário")
do
    local function occ(body, from, to)
        return Ics.occurrences((Ics.parse("BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:a\n" .. body .. "\nEND:VEVENT\nEND:VCALENDAR\n")), from, to)
    end
    local o = occ("SUMMARY:Aula\nDTSTART:20261228T090000\nRRULE:FREQ=DAILY;COUNT=5\nEXDATE;VALUE=DATE:20261230", at(2026, 12, 28), at(2027, 1, 5))
    local days = {}
    for _, x in ipairs(o) do days[#days + 1] = os.date("%d", x.start) end
    T.eq(table.concat(days, " "), "28 29 31 01", "ocorrência cancelada só com a data some")
    o = occ("SUMMARY:Aula\nDTSTART:20261228T090000\nRRULE:FREQ=DAILY;BYHOUR=9;BYMINUTE=0", at(2026, 12, 28), at(2027, 1, 2))
    T.eq(#o, 5, "repetição que só repete a hora do início: todos os dias")
    o = occ("SUMMARY:Aula\nDTSTART:20261228T090000\nRRULE:FREQ=DAILY;BYHOUR=9,15", at(2026, 12, 28), at(2027, 1, 2))
    T.eq(#o, 1, "duas horas por dia: continua fora do que se sabe expandir")
    o = occ("SUMMARY:C:\\\\novo\\, dia 2\\; fim\\nlinha\nDTSTART:20261228T090000", at(2026, 12, 28), at(2026, 12, 29))
    T.eq(o[1].summary, "C:\\novo, dia 2; fim linha", "barra seguida de n não é quebra de linha")
    local t = Ics.toEpoch(Ics.parseValue("20260715T100000", { TZID = "GMT Standard Time" }))
    T.eq(os.date("!%H:%M", t), "09:00", "Londres no nome do Outlook tem horário de verão")
    t = Ics.toEpoch(Ics.parseValue("20260115T100000", { TZID = "GMT Standard Time" }))
    T.eq(os.date("!%H:%M", t), "10:00", "e no inverno não")
end

T.suite("7.32: nada em português nas telas em inglês")
do
    local was = I18n.lang
    I18n.setLanguage("en")
    local now = at(2026, 12, 29, 9)
    T.eq((require("repouso_extras").Agenda.reminder({ { start = now + 600, summary = "Dentist" } }, now, 15)), "In 10 min · Dentist", "lembrete")
    local M = require("repouso_mindwtr")
    T.eq(M.deadlineText("2026-12-30", now) .. ", " .. M.deadlineText("2026-12-26", now), "due tomorrow, 3 days overdue", "prazo do projeto")
    local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
    I18n.setLanguage("en")
    plug:setSetting("ics_urls", { "https://agenda.exemplo/a.ics" }); plug:setSetting("last_fetch", now - 30 * 3600)
    T.eq(plug:staleText(now), "updated 30 h ago", "dados antigos")
    plug:setSetting("ics_urls", nil)
    local html = require("repouso_digest").build({ { title = "A", feed = "F" } }, function() end, now)
    T.ok(html:find("Daily paper", 1, true) and html:find("1 story", 1, true) and html:find("No text saved", 1, true), "jornal do dia")
    I18n.setLanguage(was)
end

T.suite("7.32: adiada ontem sem Wi-Fi: hoje ela volta e pode ser feita ou adiada")
do
    package.loaded["json"] = package.loaded["json"] or require("json_mini")
    local Queue, M = require("repouso_mwqueue"), require("repouso_mindwtr")
    local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
    plug.mindwtrSource = function() return "https://dav.exemplo/mw/", "u", "p" end
    plug:setSetting("mindwtr_queue", nil)
    local now = os.time()
    local d = os.date("*t", now)
    local yesterday = at(d.year, d.month, d.day - 1, 20)
    T.ok(Queue.push(plug, "postpone", "t1", "Ligar", yesterday), "ontem: amanhã")
    T.eq(Queue.pending(plug, "t1"), nil, "hoje os botões voltam")
    T.ok(Queue.push(plug, "postpone", "t1", "Ligar"), "hoje: amanhã de novo")
    T.eq(Queue.push(plug, "postpone", "t1", "Ligar"), nil, "duas vezes no mesmo dia, não")
    T.eq(Queue.pending(plug, "t1"), "postpone", "e fica à espera do Wi-Fi")
    local body = '{"tasks":[{"id":"t1","title":"Ligar","status":"next","dueDate":"' .. os.date("%Y-%m-%d", yesterday) .. '","rev":1}]}'
    local http = { request = function(_, o)
        if o.method == "PUT" then body = o.body; return "", nil, 204, {} end
        return body, nil, 200, { etag = '"1"' }
    end }
    local sent = Queue.flush(plug, http)
    T.ok(sent == 2 and #Queue.list(plug) == 0, "as duas vão numa gravação")
    T.eq(body:match('"dueDate":"(.-)"'), M.tomorrow(now), "prazo: o dia seguinte ao último toque")
end

T.suite("7.32: notícias: fuso com espaço e \"ontem\" pelo calendário")
do
    local RSS = require("repouso_rss")
    T.eq(os.date("!%H:%M", RSS.parseDate("2026-12-29 10:20:00 -0300")), "13:20", "data com espaço antes do fuso")
    T.eq(os.date("!%H:%M", RSS.parseDate("2026-12-29T10:20:00.123-03:00")), "13:20", "e as de sempre")
    local was = I18n.lang
    I18n.setLanguage("pt")
    local now = at(2027, 1, 1, 9)
    T.eq(RSS.ago(at(2026, 12, 30, 18), now), "30/12", "39 h atrás, anteontem: a data")
    T.eq(RSS.ago(at(2026, 12, 31, 7), now), "ontem", "26 h atrás: ontem")
    I18n.setLanguage(was)
end

T.suite("7.32: TaskNotes: título longo e título com ponto no começo")
do
    local TN = require("repouso_tasknotes")
    local lfs = require("lfs")
    local fm = TN.frontmatter("---\ntitle: >-\n  Ler o capítulo dois e anotar as\n  dúvidas para a aula\nstatus: open\ntags:\n  - task\n---\n")
    T.eq(fm.title, "Ler o capítulo dois e anotar as dúvidas para a aula", "título dobrado em linhas")
    T.ok(fm.status == "open" and fm.tags[1] == "task", "e o resto do cabeçalho segue")
    local dir = (os.getenv("TESTDIR") or "/tmp") .. "/tn" .. tostring({}):match("%w+$")
    lfs.mkdir(dir)
    TN.invalidate()
    local rel = TN.create(dir, ".NET: rever o curso")
    T.ok(rel and not rel:match("^%.") and not rel:match("/%.") , "arquivo que não fica oculto: " .. tostring(rel))
    local sum = TN.summary(dir)
    T.ok(sum == nil or #sum.undated_list == 1 and sum.undated_list[1].title == ".NET: rever o curso", "aparece na lista com o título inteiro")
    T.ok(sum ~= nil, "lista lida")
    TN.invalidate()
    os.execute("rm -rf '" .. dir .. "'")
end

T.suite("7.32: evento começado há meses aparece no mês")
do
    local now = at(2026, 12, 29, 9)
    local long = { { summary = "Licença", start = at(2026, 9, 1), finish = at(2027, 1, 4), all_day = true } }
    local P = require("repouso_panels")
    local jan = P.monthData(long, now, 1).marks
    T.ok(P.monthData(long, now, 0).marks[30] and jan[1] and jan[3] and not jan[4], "janela do mês: dezembro e até 3 de janeiro")
    local busy = V.busyDays(long, at(2026, 11, 19))
    T.ok(busy[20261230] and busy[20270103] and not busy[20270104], "modelo Mês")
end

T.suite("7.32: o sorteio do dia passa por todos")
do
    local pickOf, real = require("repouso_bookadvisor").dailyPick, os.date
    for _, n in ipairs({ 2, 4, 8, 12, 30, 60, 100, 171 }) do
        local list, seen, count, day = {}, {}, 0, nil
        for i = 1, n do list[i] = i end
        os.date = function(f, t) return real(f, t or day) end -- luacheck: ignore
        for k = 1, 365 do
            day = at(2026, 12, 29 + k, 12)
            local i = pickOf(list, 7)
            if not seen[i] then seen[i] = true; count = count + 1 end
        end
        os.date = real -- luacheck: ignore
        T.eq(count, n, n .. " trechos: em um ano, todos aparecem")
    end
end

T.suite("7.32: receita: tempo escrito com fração")
do
    local Parse = require("repouso_recipe_parse")
    for s, want in pairs({ ["2,5 horas"] = 150, ["1 1/2 hora"] = 90, ["1½ hour"] = 90, ["1 hora e meia"] = 90, ["meia hora"] = 30,
        ["1 hora e 30 minutos"] = 90, ["1h30"] = 90, ["Até 40 min"] = 40, ["2 horas"] = 120, ["PT1H30M"] = 90 }) do
        T.eq(Parse.minutes(s), want, s)
    end
end
