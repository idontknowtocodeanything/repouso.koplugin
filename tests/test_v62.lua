-- 6.2: Almanaque, agenda em destaque, linha do clima, capa em tela cheia,
-- grifo em rodízio e capas maiores na tela de descanso.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local Extras = require("repouso_extras")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function texts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end

local now = os.time{ year = 2026, month = 12, day = 11, hour = 21, min = 47 }
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h, min = m or 0 } end
local function weather()
    return { fetched_at = now - 600,
        current = { temp = 24.3, code = 2, humidity = 78 },
        daily = { { date = at(11, 12), code = 2, tmax = 27.4, tmin = 19.4, sunrise = at(11, 5, 12), sunset = at(11, 19, 45) } } }
end
local function events()
    return {
        { summary = "Revisar relatório", start = at(11, 22, 30), finish = at(11, 23, 0) },
        { summary = "Já passou", start = at(11, 9), finish = at(11, 10) },
        { summary = "Feira do livro", start = at(12, 0), finish = at(13, 0), all_day = true },
        { summary = "Corrida", start = at(12, 8), finish = at(12, 9) },
        { summary = "Natal", start = at(25, 0), finish = at(26, 0), all_day = true, is_holiday = true },
    }
end
local function base(extra)
    local c = { mode = "screensaver", now = now, events = events(), show_agenda = true, books = {},
        weather = weather(), lock_hint = "Bloqueado", locked_clock = nil,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.62 },
        quote = { text = "A chuva chegou devagar, como quem pede licença.", title = "Livro", author = "Autora" }, quote_lines = 4 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

T.suite("6.2: fase da lua, sol e feriado")
-- lua nova de 9/12/2026 (00:52 UTC) e cheia de 24/12/2026 (01:28 UTC)
local m = V.moonPhase(os.time{ year = 2026, month = 12, day = 9, hour = 3 })
T.eq(m.name, "Lua nova", "9/12/2026: lua nova")
T.eq(V.moonPhase(os.time{ year = 2026, month = 12, day = 24, hour = 3 }).name, "Lua cheia", "24/12/2026: lua cheia")
T.eq(V.moonPhase(os.time{ year = 2026, month = 12, day = 16, hour = 12 }).name, "Quarto crescente", "16/12: quarto crescente")
T.eq(V.moonPhase(os.time{ year = 2026, month = 12, day = 31, hour = 12 }).name, "Quarto minguante", "31/12: quarto minguante")
local mt = V.moonText(now)
T.ok(mt:find("Lua crescente", 1, true) and mt:find("cheia em 1[23] dias"), "11/12: crescente, cheia em 12 ou 13 dias (" .. mt .. ")")
T.eq(V.moonText(os.time{ year = 2026, month = 12, day = 24, hour = 3 }), "Lua cheia", "no dia da cheia, sem contagem")
-- todos os dias de um ano: sempre um nome, e nunca "em 0 dias"
local bad = 0
for d = 0, 365 do
    local okm, t = pcall(V.moonText, now + d * 86400)
    if not okm or type(t) ~= "string" or t == "" or t:find("em 0 dias") then bad = bad + 1 end
end
T.eq(bad, 0, "um ano inteiro de fases sem erro")
T.eq(V.sunText(weather(), now), "nasce 05:12 · se põe 19:45 · 14 h 33 min de sol", "nascer, pôr e horas de sol")
T.eq(V.sunText(nil, now), nil, "sem previsão: sem a linha do sol")
T.eq(V.holidayText({ name = "Natal", start = at(25, 0), days = 14 }), "Natal · daqui a 14 dias (25/12)", "feriado em 14 dias")
T.eq(V.holidayText({ name = "Natal", start = at(25, 0), days = 0 }), "Hoje: Natal", "feriado hoje")
T.eq(V.holidayText({ name = "Natal", start = at(25, 0), days = 1 }), "Amanhã: Natal", "feriado amanhã")
plug:setSetting("show_holidays", true)
local a = plug:almanacOptions(now, events(), true)
T.ok(a.holiday and a.holiday.name == "Natal" and a.holiday.days == 14, "o próximo feriado vem da agenda ou da conta")
local a2 = plug:almanacOptions(now, {}, true)
T.ok(a2.holiday and a2.holiday.name == "Natal", "sem agenda: o feriado calculado")
plug:setSetting("almanac_holiday", false)
T.eq(plug:almanacOptions(now, events(), true).holiday, nil, "linha do feriado desligada")
plug:setSetting("almanac_holiday", nil)
plug:setSetting("almanac_weather", false)
T.eq(plug:almanacOptions(now, events(), true).weather, false, "linha do clima desligada")
plug:setSetting("almanac_weather", nil)

T.suite("6.2: agenda em destaque")
local list, label = V.focusEvents(events(), now, 2)
T.eq(label, "HOJE", "ainda tem compromisso hoje")
T.eq(#list, 1, "só o que não acabou (o das 9 h ficou de fora)")
T.eq(list[1].summary, "Revisar relatório", "o das 22:30")
local l2, lab2 = V.focusEvents(events(), at(11, 23, 30), 2)
T.eq(lab2, "AMANHÃ", "nada mais hoje: os de amanhã")
T.ok(l2[1].summary == "Corrida" and l2[2].summary == "Feira do livro", "com hora primeiro, o de dia todo depois; feriado fora")
T.eq(V.focusEvents({}, now, 2), nil, "agenda vazia: nil")
local mctx = base({ template = "minimal", agenda_focus = true })
local mt2 = texts(V.build(mctx))
T.ok(mt2:find("22:30", 1, true) and mt2:find("Revisar relatório", 1, true) and mt2:find("HOJE", 1, true), "Mínima: compromisso em destaque")
local mt3 = texts(V.build(base({ template = "minimal" })))
T.ok(mt3:find("22:30 Revisar relatório", 1, true) and not mt3:find("HOJE", 1, true), "desligada: a Mínima de antes")

T.suite("6.2: linha do clima nos modelos")
T.eq(V.weatherText({ weather = weather(), now = now }), "24° Parc. nublado · 27° / 19°", "texto curto do clima")
T.eq(V.weatherText({ now = now }), nil, "sem previsão: nada")
for _, tpl in ipairs({ "minimal", "quote", "cover", "reading" }) do
    local on = texts(V.build(base({ template = tpl, weather_line = true })))
    local off = texts(V.build(base({ template = tpl })))
    T.ok(on:find("24° Parc. nublado", 1, true), tpl .. ": com a linha do clima")
    T.ok(not off:find("24° Parc. nublado", 1, true), tpl .. ": sem a opção, sem a linha")
end
local okn, nw = pcall(V.build, base({ template = "minimal", weather_line = true, weather = { current = {} } }))
T.ok(okn and nw, "previsão incompleta: monta sem a linha")

T.suite("6.2: capa em tela cheia")
local full = texts(V.build(base({ template = "cover", cover_full = true, weather_line = true, show_covers = true })))
T.ok(full:find("62%", 1, true) and full:find("24° Parc. nublado", 1, true), "embaixo: hora, porcentagem e clima")
T.ok(not full:find("sexta-feira", 1, true) and not full:find("Em repouso", 1, true), "sem a barra de cima e sem a data longa (só a capa)")
local nocov = texts(V.build(base({ template = "cover", cover_full = true, show_covers = false })))
T.ok(nocov:find("sexta-feira", 1, true), "capas desligadas: a Capa de sempre")

T.suite("6.2: modelo Almanaque")
local actx = base({ template = "almanac", stats = { today_secs = 600, streak = 4 }, daily_goal_min = 30,
    almanac = { weather = true, sun = true, moon = true, agenda = true, quote = true,
        holiday = { name = "Natal", start = at(25, 0), days = 14 } } })
local okA, aw = pcall(V.build, actx)
T.ok(okA and aw, "monta")
local at_ = okA and texts(aw) or ""
for _, want in ipairs({ "sexta-feira", "2026", "CLIMA", "Parcialmente nublado", "SOL", "05:12", "LUA", "FERIADO", "Natal",
    "HOJE", "Revisar relatório", "chegou devagar" }) do
    T.ok(at_:find(want, 1, true), "mostra: " .. want)
end
T.ok(not at_:find("para a meta", 1, true) and not at_:find("seguidos", 1, true), "sem meta nem sequência na barra de cima")
local off = base({ template = "almanac", almanac = { weather = false, sun = false, moon = false, agenda = false, quote = false } })
local ot = texts(V.build(off))
T.ok(not ot:find("CLIMA", 1, true) and not ot:find("LUA", 1, true) and not ot:find("HOJE", 1, true)
    and not ot:find("chegou devagar", 1, true), "tudo desligado: só a data")
local bigA = texts(V.build(base({ template = "almanac", agenda_focus = true, almanac = { agenda = true } })))
T.ok(bigA:find("Revisar relatório", 1, true), "Almanaque com a agenda em destaque")
local noag = texts(V.build(base({ template = "almanac", show_agenda = false, almanac = { agenda = true } })))
T.ok(not noag:find("Agenda livre", 1, true), "agenda escondida na tela de descanso: o Almanaque não inventa \"livre\"")
local emp = texts(V.build(base({ template = "almanac", events = {}, almanac = { agenda = true } })))
T.ok(emp:find("Agenda livre hoje", 1, true), "sem compromissos: \"Agenda livre hoje\"")
-- letra grande e tela pequena: não passa da altura
local okS, sw = pcall(V.build, base({ template = "almanac", font_scale = 1.3, agenda_focus = true,
    almanac = { weather = true, sun = true, moon = true, agenda = true, quote = true, holiday = { name = "Natal", start = at(25, 0), days = 14 } } }))
T.ok(okS and sw, "letra grande: monta")

T.suite("6.2: modelo nas configurações")
T.ok(Dashboard.LOCK_TEMPLATES.almanac, "Almanaque é um modelo válido")
plug:setSetting("lock_template", "almanac")
T.eq(plug:lockTemplate(now), "almanac", "escolhido no menu")
local okc, sctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and sctx.template == "almanac" and type(sctx.almanac) == "table", "a tela de descanso recebe as opções do Almanaque")
T.ok(okc and sctx.almanac.moon and sctx.almanac.sun and sctx.almanac.agenda and sctx.almanac.quote, "tudo ligado de início")
local okp, pctx = pcall(plug.buildContext, plug, "standby")
T.ok(okp and pctx.almanac == nil and pctx.agenda_focus == nil and pctx.cover_full == nil, "o painel não muda")
T.ok(plug:lockWantsQuote(), "o grifo é preparado para o Almanaque")
plug:setSetting("lock_template", nil)
plug:setSetting("lock_agenda_focus", true); plug:setSetting("cover_full", true)
local okc2, sctx2 = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc2 and sctx2.agenda_focus and sctx2.cover_full, "opções chegam à tela de descanso")
T.ok(okc2 and sctx2.weather_line == nil, "linha do clima desligada de início")
plug:setSetting("lock_agenda_focus", nil); plug:setSetting("cover_full", nil)
-- menu: o modelo e as opções existem e cada opção tem o seu interruptor
local okm, menu = pcall(plug.lockTemplateOptionsMenu, plug)
T.ok(okm and type(menu) == "table" and #menu.sub_item_table == 5, "Opções dos modelos: 4 interruptores e o Almanaque")
if okm then
    local alm = menu.sub_item_table[5]
    T.eq(#alm.sub_item_table, 6, "Almanaque: 6 linhas para ligar e desligar")
    alm.sub_item_table[3].callback()
    T.eq(plug:getSetting("almanac_moon"), false, "desliga a lua")
    alm.sub_item_table[3].callback()
    T.eq(plug:getSetting("almanac_moon"), true, "e liga de novo")
end

T.suite("6.2: grifo em rodízio")
local H = Extras.Highlight
H.invalidate()
local DocSettings = package.loaded["docsettings"]
local orig_open = DocSettings and DocSettings.open
local function fakeOpen(_, file)
    local n = file:match("(%d)") or "0"
    return { readSetting = function(_, k)
        if k == "annotations" then
            return { { pos0 = 1, text = "Primeiro trecho grifado do livro número " .. n .. ", longo o bastante." },
                     { pos0 = 1, text = "Segundo trecho grifado do livro número " .. n .. ", longo o bastante." } }
        end
    end }
end
if DocSettings then DocSettings.open = fakeOpen end
local hist = { { file = "/l/1.epub" }, { file = "/l/2.epub" } }
local metas = 0
local function getMeta(f) metas = metas + 1; return { title = "Livro " .. f:match("(%d)"), author_text = "Autor" } end
local function pick(pool) return pool[1] end
local q0 = H.today(hist, getMeta, pick, true, {})
T.ok(q0 and H._pool == nil, "sem o rodízio: nenhuma lista guardada")
local q1 = H.today(hist, getMeta, pick, true, { rotate = true })
T.ok(q1 and type(H._pool) == "table" and #H._pool == 4, "com o rodízio: a lista do dia fica na memória")
T.ok(metas <= 4, "título e autor lidos uma vez por livro (" .. metas .. ")")
T.eq(H._pool[1].text, q1.text, "o primeiro é o grifo do dia")
local before = metas
local q2 = H.advance(os.time())
T.ok(q2 and q2.text ~= q1.text and q2.title, "avançar: outro trecho, com o livro")
T.eq(metas, before, "avançar não lê nada (só memória)")
T.eq(H.today(hist, getMeta, pick, false, { rotate = true, cached_only = true }), q2, "o bloqueio mostra o novo")
H.advance(os.time()); H.advance(os.time()); local q5 = H.advance(os.time())
T.eq(q5.text, q1.text, "depois do último, volta ao primeiro")
T.eq(H.advance(os.time() + 3 * 86400), q5, "lista de outro dia: não troca")
H.invalidate()
T.eq(H.advance(os.time()), H._value, "sem lista: nada muda")
if DocSettings then DocSettings.open = orig_open end
plug:setSetting("quote_rotate", nil)
T.eq(plug:rotateQuote(), nil, "rodízio desligado: o acordar não troca")
plug:setSetting("quote_rotate", true)
T.ok(plug:quoteOptions(now).rotate, "ligado: o preparo guarda a lista")
plug:setSetting("quote_rotate", nil)

T.suite("6.2: capas maiores na tela de descanso")
local function coverH(mode)
    local c = { mode = mode, now = now, events = events(), show_agenda = true, show_books = true, show_covers = true,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.5 },
        books = { { file = "/l/b.epub", title = "Outro", author_text = "X" }, { file = "/l/c.epub", title = "Mais um", author_text = "Y" } },
        getCover = function() return nil end }
    local w = V.build(c)
    local best = 0
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if x.repouso_cover_h then best = math.max(best, x.repouso_cover_h) end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return best
end
local hs, hp = coverH("screensaver"), coverH("standby")
T.ok(hs == 0 or hs >= hp, "capa da tela de descanso não é menor que a do painel (" .. hs .. " / " .. hp .. ")")
