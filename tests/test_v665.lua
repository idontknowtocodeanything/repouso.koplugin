-- 6.6.5: statistics as bars on the panel; off the sleep screen;
-- the excerpt of the day beside the cover in the Reading layout.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    if w[1] == nil and type(w.widget) == "table" then textsOf(w.widget, acc) end
    return table.concat(acc, "\n"), acc
end
local function count(hay, needle)
    local n, i = 0, 1
    while true do
        local a, b = hay:find(needle, i, true)
        if not a then return n end
        n, i = n + 1, b + 1
    end
end

---------------------------------------------------------------------------
T.suite("6.6.5: estatísticas fora da tela de descanso")
local D = require("repouso_defaults")
T.eq(D.panel_stats_style, "bars", "painel: barras de início")
plug:setSetting("hide_on_lock", nil)
T.ok(not plug:shows("screensaver", "stats"), "tela de descanso: sem estatísticas de início")
T.ok(plug:shows("standby", "stats"), "o painel continua com elas")
plug:setHiddenIn("screensaver", "stats", false)
T.ok(plug:shows("screensaver", "stats"), "quem liga na lista vê de novo")
plug:setSetting("hide_on_lock", nil)
-- migration: those who had the list saved lose statistics on lock once
local st = Dashboard._store()
st:saveSetting("settings_version", 9)
st:saveSetting("hide_on_lock", { stats = false, week = false })
Dashboard.migrateSettings()
local h = st:readSetting("hide_on_lock")
T.eq(h.stats, true, "migração: estatísticas fora da tela de descanso")
T.eq(h.week, false, "o resto da lista não muda")
T.eq(st:readSetting("settings_version"), Dashboard.SETTINGS_VERSION, "versão nova guardada")
T.eq(Dashboard.migrateSettings(), nil, "roda uma vez só")
plug:setSetting("hide_on_lock", nil)

---------------------------------------------------------------------------
T.suite("6.6.5: painel com a leitura em barras")
local function panelCtx()
    local c = plug:buildContext("standby")
    c.reading_cards = true
    c.stats = { today_secs = 1020, streak = 4, avg7_secs = 1320 }
    c.daily_goal_min = 30
    local d = {}
    for i = 1, 7 do d[i] = { day = os.time() - (7 - i) * 86400, secs = i * 400 } end
    c.reading_week = { days = d, total = 11200, best = 2800 }
    return c
end
local real_stats, real_cards = V.readingStats, V.readingCards
local used = {}
V.readingStats = function(...) used[#used + 1] = "bars"; return real_stats(...) end
V.readingCards = function(...) used[#used + 1] = "cards"; return real_cards(...) end
local before = #S.late_inserts
local pc = panelCtx()
pc.cards_style = "bars"
local okv, view = pcall(V.build, pc)
T.ok(okv, "painel desenhado: " .. tostring(okv or view))
T.eq(table.concat(used, ","), "bars", "barras da semana (como antes)")
local txt = okv and textsOf(view) or ""
T.ok(txt:find("SUA LEITURA", 1, true) ~= nil, "com o rótulo Sua leitura")
T.ok(txt:find("dias seguidos", 1, true) ~= nil, "hoje, sequência e meta numa linha")
T.ok(okv and view:getSize().h <= require("device").screen:getHeight(), "cabe na tela")
used = {}
pc = panelCtx()
pc.cards_style = "cards"
pcall(V.build, pc)
T.eq(table.concat(used, ","), "cards", "quem escolheu cartões continua com eles")
V.readingStats, V.readingCards = real_stats, real_cards
T.eq(#S.late_inserts, before, "nenhuma linha incluída depois da medida")
-- the context: week built on the panel with bars
plug:setSetting("panel_stats_style", nil)
local bc = plug:buildContext("standby")
T.eq(bc.cards_style, "bars", "contexto: barras")
plug:setSetting("panel_stats_style", "cards")
T.eq(plug:buildContext("standby").cards_style, "cards", "contexto: cartões")
plug:setSetting("panel_stats_style", nil)

---------------------------------------------------------------------------
T.suite("6.6.5: Hora de ler: o trecho do dia ao lado da capa")
local QUOTE = "A chuva chegou devagar, como quem pede licença."
local function lockCtx()
    local c = plug:buildContext("screensaver")
    c.template, c.show_covers = "reading", true
    c.stats, c.reading_week, c.xray_people = nil, nil, nil
    c.current_book = { file = "/l/x.epub", title = "Um livro", author_text = "Autora", percent = 0.13, page = 91, pages = 687 }
    c.quote = { text = QUOTE, title = "Outro livro", author = "Alguém" }
    return c
end
V.einkHighlight = false -- 7.6.7: here the earlier highlight
before = #S.late_inserts
local lc = lockCtx()
local bw = V.readingBook(lc, 528, 348)
T.ok(bw.repouso_quote == true, "o trecho entra ao lado da capa")
T.ok(textsOf(bw):find("GRIFO DO DIA", 1, true) ~= nil, "com o rótulo (7.3: era TRECHO DO DIA)")
T.ok(bw:getSize().h <= 348, "sem passar da altura da capa (" .. bw:getSize().h .. ")")
local tpl = V._buildReadingTemplate(lockCtx(), 528, 690)
local all = textsOf(tpl)
T.eq(count(all, "GRIFO DO DIA"), 1, "não se repete embaixo")
T.eq(#S.late_inserts, before, "nenhuma linha incluída depois da medida")
-- short cover: doesn't fit beside; the excerpt goes below as before
local small = V.readingBook(lockCtx(), 528, 120)
T.ok(not small.repouso_quote, "capa baixa: o trecho não entra ao lado")
-- without excerpt, nothing changes
local nq = lockCtx(); nq.quote = nil
T.ok(not V.readingBook(nq, 528, 348).repouso_quote, "sem trecho do dia: nada ao lado")
-- without cover, neither
local nc = lockCtx(); nc.show_covers = false
T.ok(not V.readingBook(nc, 528, 348).repouso_quote, "sem capa: nada ao lado")
-- with the chapter beside the cover, the excerpt still fits (rebuilt if the
-- estimated measure exceeds the leftover) and never exceeds the cover height
for _, ch in ipairs({ 260, 300, 348, 400 }) do
    local cc = lockCtx()
    cc.current_book.chapter_text, cc.current_book.chapter_left = "Parte um", 6
    -- 7.3: the highlight goes in whole or not at all (an 8-sentence one does not fit beside)
    cc.quote.text = string.rep("Uma frase comprida do trecho grifado. ", 2)
    local b2 = V.readingBook(cc, 528, ch)
    T.ok(b2:getSize().h <= ch, string.format("capa %d: com capítulo, dentro da altura (%d)", ch, b2:getSize().h))
    if ch >= 348 then T.ok(b2.repouso_quote == true, "capa " .. ch .. ": capítulo e trecho") end
    T.ok(not textsOf(b2):find("…", 1, true), "capa " .. ch .. ": o grifo nunca cortado (7.3)")
end
T.eq(#S.late_inserts, before, "nenhuma linha incluída depois da medida (capítulo)")

V.einkHighlight = true
