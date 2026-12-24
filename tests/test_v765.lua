-- 7.6.5: contagem regressiva e o modo Mês.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local CD = require("repouso_countdown")

local function at(y, m, d, h) return os.time{ year = y, month = m, day = d, hour = h or 12 } end

T.suite("7.6.5: contagem regressiva")
local it = CD.parseEntry("30/12/2026 Viagem")
T.ok(it and it.date == "2026-12-30" and it.title == "Viagem" and not it.yearly, "data completa")
local yr = CD.parseEntry("25/12 Natal")
T.ok(yr and yr.yearly and yr.title == "Natal", "dia e mês: todo ano")
T.ok(CD.parseEntry("2026-01-05 Prova") ~= nil, "AAAA-MM-DD também")
T.ok(CD.parseEntry("31/02/2026 X") == nil, "data inválida")
T.ok(CD.parseEntry("25/12/2026") == nil, "sem nome")
T.ok(CD.parseEntry("30/02 X") == nil, "30 de fevereiro não existe")
local now = at(2026, 12, 22, 21)
T.eq((CD.days(it, now)), 8, "faltam 8 dias")
T.eq((CD.days(yr, now)), 3, "Natal em 3")
T.eq((CD.days(yr, at(2026, 12, 26))), 364, "depois do Natal: o do ano que vem")
T.eq(CD.days(CD.parseEntry("01/12/2026 Passou"), now), nil, "data que passou some")
T.eq((CD.days(CD.parseEntry("22/12/2026 Hoje"), now)), 0, "hoje é 0")
local leap = CD.parseEntry("29/02 Bissexto")
T.eq((CD.days(leap, at(2027, 2, 27))), 1, "29/2 em ano comum vira 28/2")
T.eq(CD.phrase(0), "é hoje", "frase de hoje")
T.eq(CD.phrase(1), "amanhã", "frase de amanhã")
T.eq(CD.phrase(8), "faltam 8 dias", "frase com dias")
local up = CD.upcoming({ it, yr, CD.parseEntry("01/12/2026 Passou"), { title = "x", date = "lixo" } }, now, 3)
T.eq(#up, 2, "só as que vêm")
T.eq(up[1].title, "Natal", "a mais perto primeiro")
T.eq(up[2].text, "Viagem · faltam 8 dias", "texto pronto")
T.eq(CD.entryText(yr), "25/12 Natal", "texto para editar")
T.eq(CD.entryText(it), "30/12/2026 Viagem", "texto para editar (com ano)")

T.suite("7.6.5: no contexto e nos modelos")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("countdown_list", { CD.parseEntry("25/12 Natal") })
local ctx = plug:buildContext("screensaver")
T.ok(type(ctx.countdowns) == "table" and #ctx.countdowns == 1, "contagem no contexto")
local function texts(w, out, seen)
    out, seen = out or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return out end
    seen[w] = true
    if type(w.text) == "string" then out[#out + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, out, seen) end
    return out
end
for _, tpl in ipairs({ "sheet", "month" }) do
    local c = plug:buildContext("screensaver")
    c.template = tpl
    local ok, view = pcall(V.build, c)
    T.ok(ok and view, tpl .. ": monta")
    T.ok(ok and table.concat(texts(view), "|"):find("Natal", 1, true) ~= nil, tpl .. ": mostra a contagem")
end
plug:setSetting("countdown_list", nil)
T.ok(plug:buildContext("screensaver").countdowns == nil, "sem datas, nada")

T.suite("7.6.5: calendário do mês")
local w = V.monthWeeks(2026, 12, false)
T.eq(#w, 5, "dezembro de 2026: 5 semanas (domingo)")
T.ok(w[1][1].m == 11 and w[1][1].d == 29 and not w[1][1].inside, "começa no domingo 29/11")
T.ok(w[1][3].d == 1 and w[1][3].inside, "1º de dezembro na terça")
local wm = V.monthWeeks(2026, 12, true)
T.ok(wm[1][1].d == 30 and wm[1][2].d == 1, "com a segunda: 30/11 e 1/12")
T.eq(#V.monthWeeks(2026, 8, false), 6, "agosto de 2026: 6 semanas")
T.eq(#V.monthWeeks(2026, 2, false), 4, "fevereiro de 2026: 4 semanas")
T.eq(V.isoWeek(2026, 12, 22), 52, "semana ISO 52")
T.eq(V.isoWeek(2027, 1, 1), 53, "1/1/2027 ainda na semana 53 de 2026")
local busy = V.busyDays({ { start = at(2026, 12, 23, 9) }, { start = at(2026, 12, 26, 0), finish = at(2026, 12, 28, 0), all_day = true } })
T.ok(busy[20261223] and busy[20261226] and busy[20261227] and not busy[20261228], "dias com compromisso (vários dias)")
plug:applyMode("month", nil, "lock")
T.eq(plug:lockTemplate(), "month", "modo Mês: modelo da tela de descanso")
plug:setSetting("month_week_numbers", true)
plug:setSetting("month_week_start", "mon")
local mc = plug:buildContext("screensaver")
mc.template = "month"
T.ok(pcall(V.build, mc), "com a segunda e os números das semanas")
plug:setSetting("month_week_numbers", nil); plug:setSetting("month_week_start", nil)
plug:applyMode("full")
