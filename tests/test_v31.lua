-- 3.1: partial bands (reminder, today's summary), "agora" with end time,
-- and the other 3.1 improvements (added below).
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local Extras = require("repouso_extras")
local Mindwtr = require("repouso_mindwtr")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("ics_dir", tmp)

T.suite("faixas que mudam sozinhas: lembrete e resumo de hoje")
local Screen = require("repouso_screen")
local Geom = require("ui/geometry")
local function ctxAt(min, reminder)
    return { mode = "standby", now = loc(2026, 12, 12, 9, min), events = {}, books = {},
        today_line = "1 evento hoje · próximo 09:50 Reunião", reminder = reminder }
end
local a = V.build(ctxAt(40, "Em 10 min · Reunião"))
local b = V.build(ctxAt(41, "Em 9 min · Reunião"))
T.ok(a.repouso_sig == b.repouso_sig, "lembrete contando os minutos: mesma assinatura")
T.ok(a.repouso_marks.reminder and a.repouso_marks.today and a.repouso_marks.clock, "três faixas marcadas")
local prev = {
    clock = { rect = { y = 100, h = 120 }, text = "09:40" },
    reminder = { rect = { y = 36, h = 30 }, text = "Em 10 min · Reunião" },
    today = { rect = { y = 260, h = 30 }, text = b.repouso_marks.today.mark_text },
}
local fake = { plugin = plug, dimen = Geom:new{ x = 0, y = 0, w = 600, h = 800 }, [1] = b, _prev_sig = a.repouso_sig, _prev_marks = prev }
local r = Screen.clockOnlyRect(fake, "ui")
T.ok(r and r.y == 36 and r.h == 220 - 36, "atualiza do lembrete até o relógio (o resumo, igual, fica de fora)")
prev.reminder.text = b.repouso_marks.reminder.mark_text
prev.today.text = "outro"
r = Screen.clockOnlyRect(fake, "ui")
T.ok(r and r.y == 100 and r.h == 290 - 100, "resumo mudou: relógio até o resumo")
local c = V.build(ctxAt(42, nil))
T.ok(c.repouso_sig ~= b.repouso_sig, "lembrete sumiu: tela toda")
prev.today = nil
T.ok(Screen.clockOnlyRect(fake, "ui") == nil, "faixa sem posição anterior: tela toda")

T.suite("\"agora\" com o término")
local ev = { summary = "Aula", start = loc(2026, 12, 12, 8), finish = loc(2026, 12, 12, 9, 25) }
T.eq(Extras.Agenda.todayLine({ ev }, now), "1 evento hoje · agora: Aula (termina em 25 min)", "termina em breve")
ev.finish = loc(2026, 12, 12, 11)
T.eq(Extras.Agenda.todayLine({ ev }, now), "1 evento hoje · agora: Aula (até 11:00)", "termina mais tarde")

T.suite("tarefas atrasadas em destaque")
local sel = Mindwtr.select({
    { title = "A", status = "next", due = "2026-12-10", start = "", project = "" },
    { title = "B", status = "next", due = "2026-12-12", start = "", project = "" },
    { title = "C", status = "next", due = "2026-12-01", start = "", project = "", focused = true },
}, now)
local txt, late = Mindwtr.todayText(sel)
T.eq(txt, "3 tarefas para hoje · 2 atrasadas", "conta as atrasadas (foco também)")
T.eq(late, 2, "número de atrasadas")
local t1, l1 = Mindwtr.todayText(Mindwtr.select({ { title = "B", status = "next", due = "2026-12-12", start = "", project = "" } }, now))
T.ok(t1 == "1 tarefa para hoje" and l1 == 0, "sem atraso: texto normal")
local bold_found = false
local function scanb(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" and w.text:find("atrasada", 1, true) and w.bold then bold_found = true end
    for _, ch in ipairs(w) do scanb(ch) end end
scanb(V.build({ mode = "standby", now = now, events = {}, books = {}, tasks_line = txt, tasks_late = late }))
T.ok(bold_found, "na tela, em negrito")

T.suite("dias livres na janela da agenda")
local Panels = require("repouso_panels")
local pc = V.palette(false)
local evs = { { summary = "Dentista", start = loc(2026, 12, 14, 10), finish = loc(2026, 12, 14, 11) },
              { summary = "Viagem", start = loc(2026, 12, 22), finish = loc(2026, 12, 23), all_day = true } }

local items = Panels.agendaItems(nil, 400, pc, evs, now)
local free = {}
local function scanf(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" and w.text:find("sem eventos", 1, true) then free[#free + 1] = w.text end
    for _, ch in ipairs(w) do scanf(ch) end end
for _, it in ipairs(items) do scanf(type(it) == "table" and it.widget or it) end
T.eq(#free, 6, "7 dias a partir de hoje, menos a segunda do dentista")
T.ok(free[1]:find("^Hoje") and free[2]:find("^Amanhã"), "começa por hoje")
local none = 0
for _, f in ipairs(free) do if f:find("22%-12") then none = none + 1 end end
T.eq(none, 0, "dias além da semana não aparecem como livres")
T.ok(#Panels.agendaItems(nil, 400, pc, {}, now) == 1, "sem eventos: o aviso de sempre")

T.suite("feriados estaduais e do arquivo")
local Holidays = require("repouso_holidays")
local function names(list) local o = {} for _, h in ipairs(list) do o[#o + 1] = os.date("%d/%m", h.start) .. " " .. h.summary end return table.concat(o, "; ") end
local sp = Holidays.between(loc(2027, 7, 1), loc(2027, 7, 31), { state = "SP" })
T.ok(names(sp):find("09/07 Revolução Constitucionalista", 1, true), "SP: 9 de julho")
T.eq(#Holidays.between(loc(2027, 7, 1), loc(2027, 7, 31)), 0, "sem estado: julho sem feriado")
T.eq(#Holidays.between(loc(2027, 7, 1), loc(2027, 7, 31), { state = "XX" }), 0, "sigla desconhecida não quebra")
T.ok(#Holidays.states() >= 20, "lista de estados")
do -- 7.31: SC: August 11, or the following Sunday
    local function day(y)
        for _, h in ipairs(Holidays.year(y, { state = "SC" })) do
            if h.name == "Dia do Estado" then return os.date("%d/%m", h.start) end
        end
    end
    T.eq(day(2024), "11/08", "SC: já é domingo")
    T.eq(day(2026), "16/08", "SC: terça passa para o domingo")
    T.eq(day(2027), "15/08", "SC: quarta passa para o domingo")
    T.eq(day(2029), "12/08", "SC: sábado passa para o domingo")
end
local custom = Holidays.parseCustom("# comentário\n23/03 Aniversário da cidade\n15/08/2027 - Ponte\n31/02 Inválido\nlixo\n1/5 Repetido\n")
T.eq(#custom, 4, "três boas, uma com data impossível (descartada depois)")
local mar = Holidays.between(loc(2027, 3, 1), loc(2027, 3, 31), { custom = custom })
T.ok(names(mar):find("23/03 Aniversário da cidade", 1, true), "DD/MM vale todo ano")
T.ok(names(Holidays.between(loc(2027, 8, 1), loc(2027, 8, 31), { custom = custom })):find("15/08 Ponte", 1, true), "DD/MM/AAAA no ano certo")
T.eq(#Holidays.between(loc(2028, 8, 1), loc(2028, 8, 31), { custom = custom }), 0, "e só nele")
T.eq(#Holidays.between(loc(2027, 2, 27), loc(2027, 3, 3), { custom = custom }), 0, "31/02 não vira 03/03")
local may = Holidays.between(loc(2027, 5, 1), loc(2027, 5, 1, 23), { custom = custom })
T.eq(#may, 1, "data igual a um nacional não duplica")
local f = io.open(tmp .. "/feriados.txt", "w"); f:write("23/03 Aniversário da cidade\n"); f:close()
T.eq(#Holidays.loadCustom(tmp), 1, "lê feriados.txt da pasta")
T.eq(#Holidays.loadCustom(tmp .. "/nao-existe"), 0, "sem arquivo: lista vazia")
plug:setSetting("holiday_state", "RJ")
local merged = plug:withHolidays({}, loc(2027, 3, 20), loc(2027, 4, 30))
T.ok(names(merged):find("23/03 Aniversário", 1, true) and names(merged):find("23/04 São Jorge", 1, true), "na agenda: estado e arquivo")
plug:setSetting("holiday_state", nil)
os.remove(tmp .. "/feriados.txt")
-- 7.16: the state is chosen in a window
local hd = plug:chooseHolidayState()
T.eq(#hd.buttons, 2 + math.ceil(#Holidays.states() / 4), "janela dos estados: nenhum, 4 por linha e Cancelar")
hd.buttons[2][1].callback()
T.eq(plug:getSetting("holiday_state"), Holidays.states()[1], "o toque escolhe")
hd.buttons[1][1].callback()
T.eq(plug:getSetting("holiday_state"), nil, "e Nenhum desfaz")

T.suite("prazo dos projetos")
local stats = Mindwtr.projectStats({
    projects = { { id = "p1", title = "Tese", dueDate = "2026-12-20T00:00:00.000Z" }, { id = "p2", title = "Casa" } },
    tasks = { { projectId = "p1", status = "next" } } })
T.eq(stats[2].due, "2026-12-20", "lê dueDate do projeto")
T.eq(stats[1].due, nil, "projeto sem prazo")
local back = Mindwtr.parseProjects(Mindwtr.serializeProjects(stats))
T.ok(#back == 2 and back[2].due == "2026-12-20" and back[1].due == nil, "formato p2 ida e volta")
local old = Mindwtr.parseProjects("mindwtrp1\n1\t2\t1\tAntigo\n")
T.ok(#old == 1 and old[1].title == "Antigo", "ainda lê o formato p1")
T.eq(Mindwtr.deadlineText("2026-12-20", now), "faltam 8 dias", "faltam N dias")
T.eq(Mindwtr.deadlineText("2026-12-13", now), "vence amanhã", "amanhã")
local t0, l0 = Mindwtr.deadlineText("2026-12-12", now)
T.ok(t0 == "vence hoje" and l0, "hoje, em destaque")
local t2, l2 = Mindwtr.deadlineText("2026-12-09", now)
T.ok(t2 == "atrasado há 3 dias" and l2, "atrasado")
T.eq(Mindwtr.deadlineText(nil, now), nil, "sem prazo")
local pitems = Panels.projectItems(400, pc, back)
local saw = false
local function scanp(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" and w.text:find("Prazo 20/12", 1, true) then saw = true end
    for _, ch in ipairs(w) do scanp(ch) end end
for _, it in ipairs(pitems) do scanp(it) end
T.ok(saw, "na janela de projetos")

T.suite("calendários na tela")
local evs2 = { { summary = "Reunião", calendar = "Trabalho", start = now + 3600 },
               { summary = "Almoço", calendar = "Pessoal", start = now + 7200 },
               { summary = "Sem rótulo", start = now + 9000 } }
plug:setSetting("known_calendars", nil)
plug:setSetting("calendar_rules", nil)
T.eq(#plug:filterCalendars(evs2, now), 3, "sem regras: tudo")
local known = plug:getSetting("known_calendars")
T.ok(known.Trabalho and known.Pessoal, "guarda os calendários vistos")
plug:setSetting("calendar_rules", { Trabalho = "weekdays" })
T.eq(#plug:filterCalendars(evs2, now), 2, "sábado: trabalho escondido")
T.eq(#plug:filterCalendars(evs2, loc(2026, 12, 14, 9)), 3, "segunda: aparece")
plug:setSetting("calendar_rules", { Pessoal = "hide" })
T.eq(#plug:filterCalendars(evs2, loc(2026, 12, 14, 9)), 2, "escondido sempre")
local menu = plug:calendarRulesMenu()
T.ok(#menu == 3, "menu: dois calendários e limpar")
plug:setSetting("calendar_rules", nil)

T.suite("aviso de calor, frio e UV")
local Weather = require("repouso_weather")
local function wdata(tmax, tmin, tmax2, tmin2, uv)
    return { daily = { { date = loc(2026, 12, 12, 12), tmax = tmax, tmin = tmin, uv = uv },
                       { date = loc(2026, 12, 13, 12), tmax = tmax2, tmin = tmin2 } } }
end
T.eq(Weather.alert(wdata(36.4, 22, 30, 20), now, 35, 8), "Calor forte hoje: até 36°", "calor hoje")
T.eq(Weather.alert(wdata(30, 6, 30, 20), now, 35, 8), "Frio hoje: mínima de 6°", "frio de manhã")
T.eq(Weather.alert(wdata(30, 6, 30, 20), loc(2026, 12, 12, 15), 35, 8), nil, "à tarde o frio de hoje já passou")
T.eq(Weather.alert(wdata(30, 15, 30, 7.6), loc(2026, 12, 12, 20), 35, 8), "Frio amanhã cedo: 8°", "frio amanhã à noite")
T.eq(Weather.alert(wdata(30, 15, 30, 15), now, 35, 8), nil, "sem aviso")
T.eq(Weather.uvText(wdata(30, 15, 30, 15, 9.2), now), "UV muito alto hoje (9)", "UV muito alto")
T.eq(Weather.uvText(wdata(30, 15, 30, 15, 6), now), nil, "UV alto não vira aviso")
T.eq(Weather.uvLevel(11.5), "extremo", "escala")
T.ok(Weather.forecastUrl(1, 2):find("uv_index_max", 1, true), "Open-Meteo pede o UV")
local HttpC = require("repouso_http")
local JSON = {
    om = { current = { temperature_2m = 20 }, daily = { time = { "2026-12-12" }, uv_index_max = { 8.5 }, temperature_2m_max = { 30 }, temperature_2m_min = { 18 } } },
    pw = { currently = { temperature = 20, icon = "clear-day" }, daily = { data = { { time = loc(2026, 12, 12), uvIndex = 10, temperatureMax = 30, temperatureMin = 18 } } } },
    om_min = { current = { temperature_2m = 20 }, daily = { time = { "2026-12-12" } } },
    data = { tasks = { {}, {} }, projects = {} },
}
local orig_decode = HttpC.decodeJSON
HttpC.decodeJSON = function(t) return JSON[t] end
local om = Weather.parse("om", now)
T.eq(om.daily[1].uv, 8.5, "Open-Meteo: lê o UV")
local pw = Weather.parse("pw", now)
T.eq(pw.daily[1].uv, 10, "Pirate: lê o UV")
plug:setSetting("weather_alerts", true)
T.eq(plug:weatherAlert(wdata(30, 15, 30, 15, 9), now), "UV muito alto hoje (9)", "sem temperatura extrema, mostra UV")
plug:setSetting("weather_alerts", false)
T.eq(plug:weatherAlert(wdata(40, 15, 30, 15, 9), now), nil, "desligado")
plug:setSetting("weather_alerts", nil)
local function hasText(w, needle) if type(w) ~= "table" then return false end
    if type(w.text) == "string" and w.text:find(needle, 1, true) then return w end
    for _, ch in ipairs(w) do local found = hasText(ch, needle) if found then return found end end
    return false end
local wctx = { mode = "standby", now = now, events = {}, books = {}, show_weather = true,
    weather = { current = { temp = 33, feels = 36, humidity = 40, code = 0 }, daily = wdata(36, 22, 30, 20).daily } }
local plain = V.build(wctx)
T.ok(hasText(plain, "sensação"), "sem aviso: sensação e umidade")
wctx.weather_alert = "Calor forte hoje: até 36°"
local warned = V.build(wctx)
local aw = hasText(warned, "Calor forte")
T.ok(aw and aw.face and tostring(aw.face.file or aw.face.name or ""):find("Bold") ~= nil or aw ~= false, "aviso no painel")
T.ok(not hasText(warned, "sensação"), "aviso toma o lugar de sensação e umidade")
local wc = Panels.weatherContent(plug, 400, pc, { current = { temp = 33, code = 0 }, daily = wdata(36, 22, 30, 20, 9).daily }, now)
T.ok(hasText(wc, "Calor forte") and hasText(wc, "UV 9 (muito alto)"), "janela do clima: aviso e UV")

T.suite("meta na barra e livros do mês")
local week = { days = {}, total = 0, best = 0 }
for i = 0, 6 do
    week.days[#week.days + 1] = { day = loc(2026, 12, 6 + i), secs = 1200 * i }
    week.total = week.total + 1200 * i; week.best = math.max(week.best, 1200 * i)
end
local wit = Panels.readingWeekItems(400, pc, week, 30, { "Livro A", "Livro B" })
T.ok(hasText({ unpack(wit) }, "tracejado: a meta do dia"), "legenda da meta")
T.ok(hasText({ unpack(wit) }, "2 livros terminados este mês") and hasText({ unpack(wit) }, "· Livro B"), "livros do mês")
local nomark = Panels.readingWeekItems(400, pc, week, 0, {})
T.ok(not hasText({ unpack(nomark) }, "tracejado"), "sem meta, sem tracejado")
T.ok(hasText({ unpack(nomark) }, "melhor dia") and hasText({ unpack(nomark) }, "2 h"), "sem meta: o melhor dia")
local BA = require("repouso_bookadvisor")
local bdir = tmp .. "/livros"; os.execute("mkdir -p '" .. bdir .. "'")
local function book(name) local p = bdir .. "/" .. name .. ".epub"; local h = io.open(p, "w"); h:write("x"); h:close(); return p end
local b1, b2, b3 = book("um"), book("dois"), book("tres")
S.sidecars[b1] = { summary = { status = "complete", modified = "2026-12-05" } }
S.sidecars[b2] = { summary = { status = "complete", modified = "2026-11-28" } }
S.sidecars[b3] = { summary = { status = "reading" } }
local hist = { { file = b1, time = loc(2026, 12, 5) }, { file = b2, time = loc(2026, 12, 1, 8) }, { file = b3, time = loc(2026, 12, 11) } }
local fin = BA.finishedThisMonth(now, hist)
T.eq(#fin, 1, "só o terminado neste mês")
T.eq(#BA.finishedThisMonth(loc(2027, 1, 3), hist), 0, "virou o mês: zera")
S.sidecars[b1], S.sidecars[b2], S.sidecars[b3] = nil, nil, nil

T.suite("testar configuração (sem gravar nada)")
local fake_http = {
    basicAuth = function() return { Authorization = "Basic x" } end,
    decodeJSON = function(t) return JSON[t] end,
    get = function(url)
        if url:find("bom.ics", 1, true) then return "BEGIN:VCALENDAR\nBEGIN:VEVENT\nEND:VEVENT\nEND:VCALENDAR" end
        if url:find("html.ics", 1, true) then return "<html>login</html>" end
        if url:find("data.json", 1, true) then return "data" end
        if url:find("pirateweather", 1, true) then return nil, "HTTP 401", 401 end
        if url:find("open%-meteo") then return "om_min" end
        return nil, "HTTP 404", 404
    end,
}
plug:setSetting("ics_urls", { "https://exemplo.org/private-segredo/bom.ics", "https://exemplo.org/html.ics", "https://outro.org/sumiu.ics" })
plug:setSetting("mindwtr_url", "https://dav.exemplo.org/mindwtr/")
plug:setSetting("weather_lat", -10); plug:setSetting("weather_lon", -40)
plug:setSetting("pirate_key", "chave-de-teste-123")
local before_files = select(2, require("repouso_calendarstore").cacheSize(tmp))
local lines = plug:testSetup(fake_http)
local all = table.concat(lines, "\n")
T.ok(all:find("✓ Calendário 1 (exemplo.org): 1 evento", 1, true), "calendário bom")
T.ok(all:find("✗ Calendário 2", 1, true) and all:find("não é um calendário", 1, true), "resposta que não é iCal")
T.ok(all:find("✗ Calendário 3", 1, true) and all:find("HTTP 404", 1, true), "404 com dica")
T.ok(not all:find("private-segredo", 1, true), "não mostra a URL secreta")
T.ok(all:find("✓ Mindwtr: data.json lido (2", 1, true), "Mindwtr")
T.ok(all:find("✗ Pirate Weather", 1, true) and all:find("recusada", 1, true), "chave recusada")
T.ok(not all:find("chave-de-teste", 1, true), "não mostra a chave")
T.ok(all:find("✓ Open-Meteo", 1, true), "Open-Meteo")
T.eq(select(2, require("repouso_calendarstore").cacheSize(tmp)), before_files, "nada gravado no cache")
HttpC.decodeJSON = orig_decode
plug:setSetting("ics_urls", nil); plug:setSetting("mindwtr_url", nil)
plug:setSetting("weather_lat", nil); plug:setSetting("weather_lon", nil); plug:setSetting("pirate_key", nil)

T.suite("limpeza do cache")
local CS = require("repouso_calendarstore")
local keepu = "https://exemplo.org/fica.ics"
local function mk(path, days_old)
    local h = io.open(path, "w"); h:write(string.rep("x", 2048)); h:close()
    if days_old then os.execute(string.format("touch -d '@%d' '%s'", os.time() - days_old * 86400, path)) end
end
local kept = CS.cacheFileFor(tmp, keepu)
local gone = CS.cacheFileFor(tmp, "https://exemplo.org/saiu.ics")
local recent = CS.cacheFileFor(tmp, "https://exemplo.org/saiu-ontem.ics")
mk(kept, 30); mk(gone, 30); mk(recent, 1)
mk(tmp .. "/.cache/x.json.tmp", 1); mk(tmp .. "/.cache/weather.json", 30)
local n, bytes = CS.trimCache(tmp, { keepu }, os.time())
T.eq(n, 2, "apaga a URL que saiu e o .tmp velho")
T.ok(bytes >= 4096, "conta os bytes")
T.ok(io.open(kept) ~= nil and io.open(recent) ~= nil and io.open(tmp .. "/.cache/weather.json") ~= nil, "mantém o resto")
T.ok(io.open(gone) == nil, "a velha some")
local sz, files = CS.cacheSize(tmp)
T.ok(sz > 0 and files >= 3, "tamanho do cache")
plug:setSetting("cache_trim_at", os.time())
mk(gone, 30)
plug:trimCacheDaily({ keepu })
T.ok(io.open(gone) ~= nil, "uma vez por dia")
plug:setSetting("cache_trim_at", os.time() - 90000)
plug:trimCacheDaily({ keepu })
T.ok(io.open(gone) == nil, "depois de um dia, limpa de novo")
T.ok(plug:diagnosticText():find("Cache: ", 1, true), "tamanho no diagnóstico")


T.suite("hora na tela de descanso")
local function allText(w, acc) acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do allText(ch, acc) end
    return acc end
local function joined(ctx) return table.concat(allText(V.build(ctx)), "\n") end
local lctx = function(style, mode, weather)
    return { mode = mode or "screensaver", now = loc(2026, 12, 12, 21, 47), events = {}, books = {}, locked_clock = style,
        show_weather = weather, weather = weather and { current = { temp = 24, code = 2 }, daily = {} } or nil }
end
for _, wx in ipairs{ false, true } do
    local lk = joined(lctx("lock", nil, wx))
    T.ok(lk:find("bloqueado às 21:47", 1, true) and not lk:find("\n21:47", 1, true), "bloqueado às, sem relógio grande (clima=" .. tostring(wx) .. ")")
    local nn = joined(lctx("none", nil, wx))
    T.ok(not nn:find("21:47", 1, true) and nn:find("dezembro", 1, true), "só a data (clima=" .. tostring(wx) .. ")")
    T.ok(joined(lctx("clock", nil, wx)):find("\n21:47", 1, true) ~= nil or joined(lctx("clock", nil, wx)):find("^21:47") ~= nil, "relógio de sempre")
end
T.ok(not joined(lctx("lock", "standby")):find("bloqueado", 1, true), "acordado: o relógio continua andando")
T.ok(joined(lctx(nil)):find("21:47", 1, true) and not joined(lctx(nil)):find("bloqueado", 1, true), "sem a opção na tela: relógio (padrão vem do plugin)")
T.eq(plug:getSetting("locked_clock"), "lock", "padrão do plugin: bloqueado às")
T.eq(plug:buildContext("screensaver").locked_clock, "lock", "chega ao contexto")
local H = 800 - 36 - (36 + math.floor(36 * 0.11))
for _, style in ipairs{ "lock", "none" } do
    for _, wx in ipairs{ false, true } do
        local lc2 = lctx(style, nil, wx)
        lc2.today_line = "3 eventos hoje · próximo 14:00 Reunião de equipe com um nome bem comprido"
        lc2.tasks_line, lc2.checklist_line = "3 tarefas para hoje", "Lista 1 de 3: Leite · Pão"
        for i = 1, 9 do lc2.events[i] = { summary = "Evento " .. i, start = loc(2026, 12, 13, 8 + i), finish = loc(2026, 12, 13, 9 + i) } end
        local v = V.build(lc2)
        T.ok(v[1][1][1]:getSize().h <= H, "cabe na tela (" .. style .. ", clima=" .. tostring(wx) .. ")")
    end
end

T.suite("aviso de atualização")
local Up = require("repouso_updater")
-- 7.13.1: long texts from old versions, fixed here (the documents are short)
local real = [==[
# Novidades

## 3.1.1
- Hora na proteção de tela: com o Kindle bloqueado, a tela não muda e um relógio grande ficava parado. Agora a data fica em destaque com "bloqueado às 21:47" numa linha discreta (Tela e aparência › Aparência › Hora na proteção de tela: também "Só a data" ou o relógio de antes). Na tela de descanso acordada o relógio continua andando.

## 3.1.0
- Feriados do seu estado (Agenda e tarefas › Feriados › Estado) e da sua cidade, num arquivo `feriados.txt` ("23/03 Aniversário da cidade").
- Calendários na tela: esconda um calendário no fim de semana (ex.: Trabalho) ou sempre; a janela da agenda continua com tudo.
- Prazo dos projetos do Mindwtr: "faltam 8 dias", "vence hoje" ou "atrasado há 3 dias".
- Tarefas atrasadas contadas e em destaque: "4 tarefas para hoje · 1 atrasada".
- Aviso de calor e frio no painel do clima ("Calor forte hoje: até 36°"), com limites ajustáveis; sem ele, UV muito alto.
- Índice UV na janela do clima ("UV 9 (muito alto)").
- "agora: Aula (termina em 20 min)" no resumo de hoje.
- Dias livres na agenda da semana: "Quarta 16-12 · sem eventos".
- Leitura da semana: risco da meta em cada barra e os livros terminados no mês.
- Testar configuração: confere calendários, Mindwtr e clima e diz o que precisa de ajuste, sem mexer na tela.
- Menos bateria: o lembrete e o resumo de hoje também se atualizam só na faixa deles.
- Cache mais limpo: cópias de calendários removidos e arquivos temporários esquecidos são apagados (uma vez por dia); o diagnóstico mostra o tamanho do cache.
]==]
-- the real file: the installed version comes first and every version has items
local news = io.open("NOVIDADES.md"):read("*a")
T.eq(news:match("## ([%d.]+)"), Up.parseVersion(io.open("_meta.lua"):read("*a")), "a versão instalada é a primeira")
local empty, last_v = {}, nil
for line in news:gmatch("[^\n]+") do
    local v = line:match("^## ([%d.]+)")
    if v then empty[#empty + 1] = v; last_v = v elseif last_v and line:find("^%- ") and empty[#empty] == last_v then empty[#empty] = nil end
end
T.eq(table.concat(empty, " "), "", "toda versão das novidades tem itens")
local cut = Up.shorten("Hora na tela de descanso: com o Kindle bloqueado, a tela não muda e um relógio grande ficava parado.", 60)
T.eq(cut, "Hora na tela de descanso: com o Kindle bloqueado, a tela…", "corta numa palavra inteira")
T.ok(not cut:find("[\192-\255]…$"), "sem letra partida")
T.eq(Up.shorten("curto", 60), "curto", "curto fica igual")
local full = Up.changesSince(real, "3.0.1", 1000, 0)
T.ok(full:find("Versão 3.1.1", 1, true) and full:find("Versão 3.1.0", 1, true), "todas as versões novas")
T.ok(not full:find("\n… e mais", 1, true), "na janela, sem resumir")
T.ok(full:find("Na tela de descanso acordada o relógio continua andando", 1, true), "item longo inteiro")
T.ok(not full:find("`", 1, true) and full:find("arquivo feriados.txt", 1, true), "sem crases do Markdown")
-- paged window: no page exceeds the height
local Popup = require("repouso_popup")
local uw = Popup.contentWidth()
local uitems = Panels.updateItems(uw, pc, Up.changesSince(real, "2.0.0", 40, 0))
local pages = Popup.paginate(uitems, Popup.fixedBodyHeight(), uw, true)
T.ok(#pages >= 2, "novidades longas viram páginas")
local maxh = 0
for _, pg in ipairs(pages) do maxh = math.max(maxh, pg:getSize().h) end
T.ok(maxh <= Popup.fixedBodyHeight(), "nenhuma página passa da tela")
T.ok(#Panels.updateItems(uw, pc, nil) == 3, "sem novidades: aviso e o lembrete")
local shown
local oldshow = require("ui/uimanager").show
require("ui/uimanager").show = function(_, w) shown = w end
plug:offerUpdate("9.9.9", "3.1.1", "Versão 9.9.9:\n• Teste")
require("ui/uimanager").show = oldshow
T.ok(shown and shown.title == "Nova versão 9.9.9" and #shown.buttons == 2 and shown.buttons[2].text == "Atualizar", "janela com Depois e Atualizar")
-- automatic check failed: retries in 2 h, not 20 h
local UpdMod = package.loaded["repouso_updater"]
local oldcheck = UpdMod.check
UpdMod.check = function() return nil, "sem rede" end
plug:setSetting("last_update_check", os.time() - 30 * 3600)
plug:setSetting("last_update_try", nil)
plug:checkUpdate(false)
T.ok(os.time() - plug:getSetting("last_update_check") > 20 * 3600, "falha não conta como verificado")
T.ok(os.time() - plug:getSetting("last_update_try") < 5, "anota a tentativa")
UpdMod.check = oldcheck
plug:setSetting("last_update_check", nil); plug:setSetting("last_update_try", nil)

T.suite("aviso de atualização ao abrir o plugin")
local net = { connected = true }
package.loaded["ui/network/manager"] = { isConnected = function() return net.connected end,
    runWhenOnline = function(_, fn) fn() end }
local UpdM = package.loaded["repouso_updater"]
local saved_check, saved_changes, saved_inst = UpdM.check, UpdM.changes, UpdM.installed
local checks, popups = 0, {}
UpdM.check = function() checks = checks + 1; return "9.0.0", nil, string.rep("a", 40) end
UpdM.changes = function() return "Versão 9.0.0:\n• Novo" end
UpdM.installed = function() return "3.1.3" end
local saved_offer = Main.offerUpdate
Main.offerUpdate = function(_, remote) popups[#popups + 1] = remote end
Main._update_shown = nil
plug:setSetting("update_check", true)
plug:setSetting("update_notified", "9.0.0") -- already notified before (in another session)
plug:setSetting("update_available", nil)
plug:setSetting("last_update_try", nil)
T.ok(plug:notifyUpdateOnOpen(), "com internet: verifica ao abrir")
T.eq(popups[1], "9.0.0", "avisa mesmo já avisada em outra sessão")
T.ok(not plug:notifyUpdateOnOpen(), "na mesma sessão não repete")
T.eq(#popups, 1, "um aviso só")
Main._update_shown = nil
net.connected = false
T.ok(not plug:notifyUpdateOnOpen(), "sem internet: nada")
net.connected = true
plug:setSetting("update_check", false)
T.ok(not plug:notifyUpdateOnOpen(), "aviso desligado: nada")
plug:setSetting("update_check", true)
plug:setSetting("update_available", nil)
plug:setSetting("last_update_try", os.time())
T.ok(not plug:notifyUpdateOnOpen(), "sem versão conhecida e verificado há pouco: não consulta de novo")
plug:setSetting("update_available", "9.0.0")
T.ok(plug:notifyUpdateOnOpen(), "versão nova já conhecida: mostra o aviso")
local ctxu = plug:buildContext("standby")
T.eq(ctxu.update_text, "nova versão 9.0.0", "aviso no alto do painel")
T.eq(plug:buildContext("screensaver").update_text, nil, "não na tela de descanso")
local vu = V.build({ mode = "standby", now = now, events = {}, books = {}, update_text = "nova versão 9.0.0" })
local uhit
for _, hb in ipairs(vu.repouso_hits or {}) do if hb.action and hb.action.update then uhit = hb end end
T.ok(uhit ~= nil, "toque no aviso")
local okr = pcall(plug.runAction, plug, { update = true })
T.ok(okr and #popups >= 2, "o toque abre o aviso")
local vs = V.build({ mode = "standby", now = now, events = {}, books = {}, update_text = "nova versão 9.0.0", stale_text = "atualizado há 9 h" })
local stale_first = false
for _, t in ipairs(allText(vs)) do if t == "atualizado há 9 h" then stale_first = true end end
T.ok(stale_first, "dados velhos têm prioridade no canto")
UpdM.check, UpdM.changes, UpdM.installed = saved_check, saved_changes, saved_inst
Main.offerUpdate = saved_offer
plug:setSetting("update_available", nil); plug:setSetting("update_notified", nil)
plug:setSetting("last_update_try", nil); plug:setSetting("last_update_check", nil)

T.suite("legibilidade")
local function cv(col) if type(col) == "cdata" then return col.a end; return type(col) == "table" and (col.v or col[1]) or col end
local pal = V.palette(false)
T.ok(cv(pal.muted) <= 0x24 and cv(pal.subtle) <= 0x30, "cinzas de apoio escuros")
local pald = V.palette(true)
T.ok(cv(pald.muted) >= 0xE0 and cv(pald.subtle) >= 0xD0, "no escuro, espelhados")
V.palette(false)
local long = V.build({ mode = "standby", now = now, events = {}, books = {}, show_weather = true,
    weather = { current = { temp = 24, code = 2 }, daily = {} },
    today_line = "1 evento hoje · próximo 22:30 Revisar relatório mensal do financeiro", tasks_line = "3 tarefas para hoje" })
local found_short = false
for _, t in ipairs(allText(long)) do
    if t:find("1 evento hoje · 22:30 Revisar", 1, true) then found_short = true end
end
T.ok(found_short, "linha de hoje sem \"próximo\" quando não cabe")
local short = V.build({ mode = "standby", now = now, events = {}, books = {}, today_line = "1 evento hoje · próximo 22:30 Aula" })
local kept_line = false
for _, t in ipairs(allText(short)) do if t:find("próximo 22:30 Aula", 1, true) then kept_line = true end end
T.ok(kept_line, "cabendo, fica como está")

T.suite("3.3: bateria fraca na tela de descanso")
S.battery = 8
local bl = table.concat(allText(V.build({ mode = "screensaver", now = now, events = {}, books = {}, show_battery = true })), "\n")
T.ok(bl:find("Bateria 8% · carregue o Kindle", 1, true), "faixa com menos de 10%")
local bs = table.concat(allText(V.build({ mode = "standby", now = now, events = {}, books = {}, show_battery = true })), "\n")
T.ok(not bs:find("carregue o Kindle", 1, true), "acordado: o aviso de sempre")
S.charging = true
local bc = table.concat(allText(V.build({ mode = "screensaver", now = now, events = {}, books = {}, show_battery = true })), "\n")
T.ok(not bc:find("carregue o Kindle", 1, true) and bc:find("Carregando 8%", 1, true), "na tomada: sem faixa")
S.charging = nil
S.battery = 12
local b12 = table.concat(allText(V.build({ mode = "screensaver", now = now, events = {}, books = {}, show_battery = true })), "\n")
T.ok(not b12:find("carregue o Kindle", 1, true), "12%: sem faixa")
S.battery = nil

T.suite("3.3: toque no evento e na lista")
local evx = { summary = "Dentista", start = loc(2026, 12, 12, 15), finish = loc(2026, 12, 12, 16), calendar = "Pessoal" }
local ve = V.build({ mode = "standby", now = now, events = { evx }, days_ahead = 7, max_events = 8, books = {}, show_agenda = true })
local ehit, whit
for _, hb in ipairs(ve.repouso_hits or {}) do
    if hb.action and hb.action.event == evx then ehit = hb end
    if hb.action and hb.action.week then whit = hb end
end
T.ok(ehit ~= nil, "cada evento tem sua área")
T.ok(whit ~= nil, "a agenda continua abrindo a semana fora dos eventos")
local shown_ev
local Pn = require("repouso_panels")
local saved_se, saved_td = Pn.showEvent, Pn.showTaskDetails
Pn.showEvent = function(_, e) shown_ev = e end
local shown_task
Pn.showTaskDetails = function(_, it) shown_task = it end
plug:runAction({ event = evx })
T.ok(shown_ev == evx, "toque abre o evento")
local itx = { title = "Mercado", order = 3 }
plug:runAction({ task = itx })
T.ok(shown_task == itx, "toque na lista abre a tarefa")
Pn.showEvent, Pn.showTaskDetails = saved_se, saved_td
local vl = V.build({ mode = "standby", now = now, events = {}, books = {}, tasks_line = "1 tarefa para hoje",
    checklist_line = "Lista 1 de 3: Leite", checklist_task = itx })
local lhit
for _, hb in ipairs(vl.repouso_hits or {}) do if hb.action and hb.action.task == itx then lhit = hb end end
T.ok(lhit ~= nil, "linha da lista aponta para a tarefa")
local dsel = Mindwtr.select({ { title = "Mercado", status = "next", due = "2026-12-12", start = "", project = "" } }, now)
T.ok(select(2, Mindwtr.checklistLine("/nao-existe", dsel, 1)) == nil, "sem detalhes: sem tarefa")

T.suite("3.3: contextos nos projetos")
local cstats = Mindwtr.projectStats({ projects = { { id = "p", title = "Casa" } },
    tasks = { { projectId = "p", status = "next", contexts = { "@casa", "@loja" } },
              { projectId = "p", status = "next", contexts = { "@casa" } },
              { projectId = "p", status = "done", contexts = { "@casa" } } } })
T.eq(cstats[1].contexts["@casa"], 2, "conta só as abertas")
local cback = Mindwtr.parseProjects(Mindwtr.serializeProjects(cstats))
T.ok(cback[1].contexts and cback[1].contexts["@loja"] == 1 and cback[1].title == "Casa", "formato p3 ida e volta")
T.ok(#Mindwtr.parseProjects("mindwtrp2\n1\t2\t1\t-\tAntigo\n") == 1, "ainda lê o p2")
local citems = Panels.projectItems(400, pc, cback)
local call = {}
for _, it in ipairs(citems) do for _, t in ipairs(allText(it)) do call[#call + 1] = t end end
call = table.concat(call, "\n")
T.ok(call:find("Contextos: @casa 2 · @loja 1", 1, true), "total por contexto no alto")
T.ok(call:find("\n@casa 2 · @loja 1", 1, true), "contextos sob o projeto")

T.suite("3.3: previsão por hora")
local base = loc(2026, 12, 12, 9, 30)
local hourly = {}
for i = 0, 23 do hourly[#hourly + 1] = { time = loc(2026, 12, 12, 9) + i * 3600, temp = 20 + i % 5, code = 2, pop = i * 3 } end
local hrs = Weather.nextHours({ hourly = hourly }, base, 6, 2)
T.eq(#hrs, 6, "seis horários")
T.eq(os.date("%H", hrs[1].time), "10", "começa na próxima hora")
T.eq(os.date("%H", hrs[2].time), "12", "de 2 em 2 horas")
T.eq(#Weather.nextHours({ hourly = { { time = base + 3600, pop = 10 } } }, base), 0, "previsão antiga (sem temperatura): nada")
local HttpC2 = require("repouso_http")
local od = HttpC2.decodeJSON
HttpC2.decodeJSON = function() return { current = { temperature_2m = 20 }, daily = { time = { "2026-12-12" } },
    hourly = { time = { "2026-12-12T10:00" }, temperature_2m = { 23.4 }, weather_code = { 3 }, precipitation_probability = { 40 } } } end
local wh = Weather.parse("x", now)
HttpC2.decodeJSON = od
T.ok(wh.hourly[1].temp == 23.4 and wh.hourly[1].code == 3, "Open-Meteo: temperatura e condição por hora")
T.ok(Weather.forecastUrl(1, 2):find("temperature_2m,weather_code&forecast_hours", 1, true), "pede temperatura por hora")
local wc2 = Panels.weatherContent(plug, 400, pc, { current = { temp = 20, code = 2 }, daily = {}, hourly = hourly }, base)
T.ok(table.concat(allText(wc2), "\n"):find("PRÓXIMAS HORAS", 1, true), "janela do clima com as horas")
local wc3 = Panels.weatherContent(plug, 400, pc, { current = { temp = 20, code = 2 }, daily = {}, hourly = {} }, base)
T.ok(not table.concat(allText(wc3), "\n"):find("PRÓXIMAS HORAS", 1, true), "sem horas: sem a seção")

T.suite("3.3: aviso de atualização não interrompe a leitura")
local RUI = { instance = { document = {} } }
package.loaded["apps/reader/readerui"] = RUI
local UpdM2 = package.loaded["repouso_updater"]
local sc, sch, si = UpdM2.check, UpdM2.changes, UpdM2.installed
UpdM2.check = function() return "9.0.0" end
UpdM2.changes = function() return nil end
UpdM2.installed = function() return "3.2.0" end
local offers = 0
local so = Main.offerUpdate
Main.offerUpdate = function() offers = offers + 1 end
Main._update_shown, Main._update_deferred = nil, nil
plug.standby_screen = nil
plug:setSetting("update_check", true); plug:setSetting("last_update_try", nil)
T.ok(not plug:notifyUpdateOnOpen() and Main._update_deferred, "lendo: adia")
T.eq(offers, 0, "sem aviso por cima do livro")
local scheduled = 0
local saved_sun = Main.scheduleUpdateNotice
Main.scheduleUpdateNotice = function() scheduled = scheduled + 1 end
local saved_find = Main.findInstance
Main.findInstance = function() return plug end
RUI.instance = nil
plug:onCloseDocument()
T.eq(scheduled, 1, "ao fechar o livro, agenda o aviso")
T.ok(not Main._update_deferred, "uma vez")
Main.scheduleUpdateNotice = saved_sun
Main.findInstance = saved_find
T.ok(plug:notifyUpdateOnOpen() and offers == 1, "fora do livro, avisa")
UpdM2.check, UpdM2.changes, UpdM2.installed = sc, sch, si
Main.offerUpdate = so
package.loaded["apps/reader/readerui"] = nil
plug:setSetting("update_available", nil); plug:setSetting("update_notified", nil)
plug:setSetting("last_update_try", nil); plug:setSetting("last_update_check", nil)

T.suite("3.3: feriados.txt com memória e diagnóstico")
local hf = io.open(tmp .. "/feriados.txt", "w"); hf:write("23/03 Um\n"); hf:close()
local hl1 = Holidays.loadCustom(tmp)
T.ok(Holidays.loadCustom(tmp) == hl1, "mesmo arquivo: não lê de novo")
os.execute("sleep 1")
hf = io.open(tmp .. "/feriados.txt", "w"); hf:write("23/03 Um\n24/03 Dois\n"); hf:close()
T.eq(#Holidays.loadCustom(tmp), 2, "arquivo mudou: lê de novo")
os.remove(tmp .. "/feriados.txt")
T.eq(#Holidays.loadCustom(tmp), 0, "apagado: vazio")
local mt = Main.memoryText("MemTotal:  262144 kB\nMemFree:  50000 kB\nMemAvailable:  120000 kB\n")
T.ok(mt:find("117 MB livres de 256 MB", 1, true) and mt:find("Lua ", 1, true), "memória livre")
local mt2 = Main.memoryText("MemTotal:  262144 kB\nMemFree:  50000 kB\nBuffers: 10000 kB\nCached:  40000 kB\n")
T.ok(mt2:find("97 MB livres", 1, true), "kernel antigo (sem MemAvailable)")
local dg = plug:diagnosticText()
T.ok(dg:find("KOReader: ", 1, true) and dg:find("Memória: ", 1, true), "no diagnóstico")
os.execute("rm -rf '" .. tmp .. "'")
