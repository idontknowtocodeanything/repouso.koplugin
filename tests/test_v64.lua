-- 6.4: as mesmas informações do mesmo jeito em todos os modelos (barra de
-- cima com o nome do modelo, a hora do bloqueio igual) e notícias melhores
-- (página como primeira página de jornal, lidas que não voltam como novas,
-- leitura que não espera a rede fraca).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local I18n = require("repouso_i18n")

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
local function count(hay, needle)
    local n, p = 0, 1
    while true do
        local a, b = hay:find(needle, p, true)
        if not a then return n end
        n, p = n + 1, b + 1
    end
end

local now = os.time{ year = 2026, month = 12, day = 11, hour = 21, min = 47 }
local function base(extra)
    local c = { mode = "screensaver", now = now, events = {}, show_agenda = true, books = {}, show_battery = true,
        lock_hint = "Bloqueado", show_covers = true, stats = { today_secs = 600, streak = 4 }, daily_goal_min = 30,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.62 },
        quote = { text = "A chuva chegou devagar.", title = "Livro", author = "Autora" }, quote_lines = 4,
        almanac = { moon = true, cover = true } }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

T.suite("6.4: a mesma barra de cima em todos os modelos")
-- 7.3: a barra não mostra mais o nome do modelo (não ajudava quem olha)
local LABELS = { full = "Completo", reading = "Leitura", cover = "Capa", minimal = "Agenda", quote = "Grifo", almanac = "Almanaque" }
local function barText(c) return texts(V.lockBar(c, 528)) end
for tpl, label in pairs(LABELS) do
    local ok, w = pcall(V.build, base({ template = tpl }))
    local t = ok and texts(w) or ""
    T.ok(ok, tpl .. ": monta")
    T.ok(not barText(base({ template = tpl })):find(label, 1, true), tpl .. ": sem o nome do modelo na barra (7.3)")
    T.eq(count(t, "Bateria 82%"), 1, tpl .. ": a bateria uma vez, na barra")
    T.ok(not t:find("Em repouso", 1, true), tpl .. ": sem \"Em repouso\"")
    if tpl ~= "full" then
        T.ok(not t:find("para a meta", 1, true), tpl .. ": a meta fica fora da barra (só na Completa)")
    end
end
T.ok(texts(V.build(base({ template = "full" }))):find("para a meta", 1, true), "Completa: a meta continua na barra")
local fb = texts(V.build(base({ template = "quote", quote = false })))
T.ok(not fb:find("GRIFO DO DIA", 1, true), "sem grifo, cai na Agenda")
local nb = texts(V.build(base({ template = "cover", current_book = false, books = {} })))
T.ok(not nb:find("Livro", 1, true), "Capa sem livro: cai na Agenda")
S.battery = 7
local low = texts(V.build(base({ template = "cover" })))
T.ok(low:find("carregue o Kindle", 1, true), "bateria acabando: o aviso também na Capa")
S.battery = nil
I18n.setLanguage("en")
T.ok(not barText(base({ template = "almanac" })):find("Almanac", 1, true), "em inglês: sem o nome na barra")
I18n.setLanguage("pt")
T.eq(V.templateLabel({ template = nil }), "Completo", "sem modelo: Completo")
T.eq(V.templateLabel({ template = "xyz" }), "Em repouso", "modelo desconhecido: o texto de antes")
-- o painel não muda
local panel = texts(V.build(base({ mode = "standby", template = nil, fresh_text = "atualizado 21:10" })))
T.ok(panel:find("atualizado 21:10", 1, true) and not panel:find("Completa", 1, true), "painel: continua \"atualizado\"")

T.suite("6.4: a hora do bloqueio igual em todos os modelos")
T.eq(V.lockedAtText({ now = now }), "bloqueado às 21:47", "padrão: bloqueado às")
local tc, is_clock = V.lockedAtText({ now = now, locked_clock = "clock" })
T.ok(tc == "21:47" and is_clock, "relógio: a hora")
T.eq(V.lockedAtText({ now = now, locked_clock = "none" }), nil, "só a data: nada")
for tpl in pairs(LABELS) do
    local t = texts(V.build(base({ template = tpl, locked_clock = "none" })))
    T.ok(not t:find("loqueado às", 1, true), tpl .. ": \"Só a data\" vale (a Mínima ignorava)")
end

T.suite("6.4: notícias lidas não voltam como novas")
local Panels = require("repouso_panels")
T.ok(Panels.NEWS_READ_MAX >= require("repouso_rss").MAX_ITEMS, "lembra tantas lidas quantas manchetes a lista guarda")
plug:setSetting("news_read", nil)
local items = {}
for i = 1, 5 do items[i] = { key = "n" .. i, title = "N" .. i } end
Panels.markNewsRead(plug, items[2])
T.eq(Panels.newsUnread({ items = items }), 4, "4 novas")
T.eq(Panels.markAllNewsRead(plug, items), 4, "marca as outras 4")
T.eq(#plug:getSetting("news_read"), 5, "5 lidas guardadas, sem repetir")
T.eq(Panels.newsUnread({ items = items }), 0, "nenhuma nova")
T.eq(Panels.markAllNewsRead(plug, items), 0, "de novo: nada a gravar")
plug:setSetting("news_read", nil)

T.suite("6.4: abrir notícia com a rede fraca não espera")
local RSS = require("repouso_rss")
local Http = require("repouso_http")
local calls, timeouts = 0, nil
local real_full, real_down = RSS.fullText, Http.down_until
RSS.fullText = function(_, _, _, to) calls = calls + 1; timeouts = to; return nil, false end
Http.down_until = os.time() + 600
local nm = package.loaded["ui/network/manager"]
local real_online = nm and nm.isOnline
if nm then nm.isOnline = function() return true end end
local it = { title = "Notícia", link = "https://exemplo/n9", feed = "F", group = "G", time = now, summary = "Resumo curto." }
local okw, pw = pcall(Panels.showNewsItem, plug, it)
T.ok(okw and pw, "abre com o resumo")
T.eq(calls, 0, "rede fraca: não tenta baixar a página")
Http.down_until = nil
it.tried = nil
pcall(Panels.showNewsItem, plug, it)
if nm and nm.isOnline then
    T.eq(calls, 1, "rede boa: tenta")
    T.ok(type(timeouts) == "table" and timeouts[2] <= 12, "com tempo curto (você está esperando)")
end
RSS.fullText, Http.down_until = real_full, real_down
if nm then nm.isOnline = real_online end
plug:setSetting("news_read", nil)

T.suite("6.4: página Notícias como primeira página")
T.eq(V.newsDayLabel(now - 3600, now), "HOJE", "hoje")
T.eq(V.newsDayLabel(now - 86400, now), "ONTEM", "ontem")
T.eq(V.newsDayLabel(now - 5 * 86400, now), os.date("%d/%m", now - 5 * 86400), "antes: a data")
T.eq(V.newsDayLabel(nil, now), "SEM DATA", "sem data")
local news = {}
for i = 1, 8 do
    news[i] = { title = "Manchete " .. i, summary = i == 1 and "A linha fina da primeira." or nil, feed = "F",
        time = now - i * 3600 * (i > 5 and 8 or 1), meta = "F · há " .. i .. " h", read = (i == 3) or nil }
end
local pctx = { mode = "standby", now = now, pages = V.PAGES, page = "news", news_items = news, news_status = "7 novas · atualizado 21:10",
    events = {}, books = {} }
local okp, pw2 = pcall(V.build, pctx)
T.ok(okp and pw2, "monta")
local pt = okp and texts(pw2) or ""
T.ok(pt:find("7 novas · atualizado 21:10", 1, true), "a contagem discreta no alto")
T.ok(pt:find("Jornal do dia", 1, true) and pt:find("Atualizar", 1, true), "7.5.1: os dois botões grandes no alto")
T.ok(pt:find("A linha fina da primeira.", 1, true), "a manchete principal com a linha fina")
T.ok(pt:find("HOJE", 1, true), "as outras separadas por dia")
T.eq(count(pt, "Manchete 1"), 1, "a principal não se repete na lista")
T.ok(pt:find("✓ F", 1, true), "a lida com ✓")
-- todas lidas: sem manchete principal, só a lista
for _, n in ipairs(news) do n.read = true end
local all = texts(V.build(pctx))
T.ok(not all:find("A linha fina da primeira.", 1, true), "todas lidas: sem destaque")
local okc, nctx = pcall(V.build, { mode = "standby", now = now, pages = V.PAGES, page = "news", news_items = {}, events = {}, books = {} })
T.ok(okc and texts(nctx):find("Abrir Notícias", 1, true), "sem notícias: o convite de sempre")

T.suite("6.4: janelas com o mesmo formato de atualização")
local Popup = require("repouso_popup")
T.eq(Popup.updatedText(now - 600, now), "atualizado " .. os.date("%H:%M", now - 600), "hoje: só a hora")
T.eq(Popup.updatedText(now - 2 * 86400, now), "atualizado " .. os.date("%d/%m %H:%M", now - 2 * 86400), "outro dia: dia/mês e hora")
T.eq(Popup.updatedText(nil, now), nil, "sem data: nada")
T.eq(Popup.updatedText(0, now), nil, "zero: nada")

T.suite("6.4: janela de uma página sem a linha ‹ 1 / 1 ›")
local pc = V.palette(false)
local function line(n)
    local g = require("ui/widget/verticalgroup"):new{ align = "left" }
    for i = 1, n do g[#g + 1] = require("ui/widget/textwidget"):new{ text = "Linha " .. i, face = require("ui/font"):getFace("cfont", 20) } end
    return g
end
local function rowsText()
    local out = {}
    for _, r in ipairs(S.last_button_rows or {}) do
        for _, b in ipairs(r) do out[#out + 1] = tostring(b.text) end
    end
    return table.concat(out, "|"), #(S.last_button_rows or {})
end
local one = Popup:new{ title = "Uma", colors = pc, fixed = true, pages = { line(2) }, buttons = { { text = "Fechar", callback = function() end } } }
local r1, n1 = rowsText()
local two = Popup:new{ title = "Duas", colors = pc, fixed = true, pages = { line(2), line(3) }, buttons = { { text = "Fechar", callback = function() end } } }
local r2, n2 = rowsText()
T.ok(not r1:find("1 / 1", 1, true) and n1 == 1, "uma página: sem ‹ 1 / 1 ›, só a linha dos botões")
T.ok(r2:find("1 / 2", 1, true) and n2 == 2, "duas páginas: com ‹ 1 / 2 ›")
T.eq(one.frame:getSize().h, two.frame:getSize().h, "a janela tem o mesmo tamanho com ou sem a linha")
T.ok(r1:find("Fechar", 1, true), "os botões continuam")
