-- 6.0.1: as estatísticas do painel também com as barras novas: a janela
-- Leitura da semana (barras verticais com a meta tracejada) e o cartão
-- Média diária (os 7 dias em barrinhas).
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")
local Extras = require("repouso_extras")
local Panels = require("repouso_panels")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

local function texts(w, out, seen)
    out, seen = out or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return out end
    seen[w] = true
    if type(w.text) == "string" then out[#out + 1] = w.text end
    for _, c in ipairs(w) do texts(c, out, seen) end
    return out
end
local function has(w, s) return table.concat(texts(w), "|"):find(s, 1, true) ~= nil end
-- barras (pill): FrameContainer com raio e um Widget vazio dentro
local function pills(w, out, seen)
    out, seen = out or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return out end
    seen[w] = true
    if w.radius and w.background and w.width and w.height and w[1] and not w[1].text then out[#out + 1] = w end
    for _, c in ipairs(w) do pills(c, out, seen) end
    return out
end

local now = os.time()
local function week(secs)
    local wk = { days = {}, total = 0, best = 0 }
    for i = 1, 7 do
        wk.days[i] = { day = now - (7 - i) * 86400, secs = secs[i] }
        wk.total = wk.total + secs[i]
        wk.best = math.max(wk.best, secs[i])
    end
    return wk
end

T.suite("6.0.1: janela Leitura da semana com as barras novas")
local c = V.palette(false)
local wk = week({ 600, 0, 1800, 2400, 0, 3600, 1200 })
local items = Panels.readingWeekItems(400, c, wk, 30, { "Livro A" })
T.ok(has(items[1], "2 h 40 min") or has(items[1], "2 h"), "números: total da semana")
T.ok(has(items[1], "3 de 7") and has(items[1], "dias com 30 min"), "números: dias que cumpriram a meta")
T.ok(has(items[3], "hoje") and has(items[3], "60") and has(items[3], "20"), "barras com os minutos e hoje")
T.ok(#pills(items[3]) == 7, "uma barra por dia")
T.ok(has(items, "tracejado: a meta do dia"), "legenda da meta")
T.ok(has(items, "1 livro terminado este mês"), "livros do mês continuam")
local okp = pcall(function() for _, it in ipairs(items) do it:paintTo({}, 0, 0) end end)
T.ok(okp, "a janela pinta")
local empty = Panels.readingWeekItems(400, c, week({ 0, 0, 0, 0, 0, 0, 0 }), 0, {})
T.ok(has(empty[1], "melhor dia") and has(empty[1], "0 min"), "sem leitura: zeros, sem erro")
T.ok(not has(empty, "tracejado"), "sem meta: sem legenda")

T.suite("6.0.1: janela no tema escuro usa a paleta escura nas barras")
local dc = V.palette(true)
local ditems = Panels.readingWeekItems(400, dc, wk, 0, {})
local dark_ok = false
for _, p in ipairs(pills(ditems[3])) do if p.background == dc.text then dark_ok = true end end
T.ok(dark_ok, "barras lidas na cor do texto do tema escuro")
V.palette(false)

T.suite("6.0.1: a janela abre pelo painel")
local orig = Extras.Stats.week
Extras.Stats.week = function() return wk end
local okw, popup = pcall(Panels.showReadingWeek, plug)
Extras.Stats.week = orig
T.ok(okw and popup ~= nil, "Leitura da semana abre")
if okw and popup and popup.onClose then pcall(popup.onClose, popup) end

T.suite("6.0.1: cartão Média diária com os 7 dias em barrinhas")
local st = { today_secs = 1200, today_pages = 5, avg7_secs = 1371, streak = 2,
    week_days = { true, false, true, true, false, true, true },
    week_secs = { 600, 0, 1800, 2400, 0, 3600, 1200 } }
local cards = V.readingCards({ stats = st, now = now, daily_goal_min = 0 }, 560)
T.ok(cards ~= nil and not has(cards, "últimos 7 dias"), "barrinhas no lugar da legenda")
-- 7 pontos da sequência + 7 barrinhas da média
T.ok(#pills(cards) == 14, "7 barrinhas e os 7 pontos da sequência")
local heights = {}
for _, p in ipairs(pills(cards)) do heights[#heights + 1] = p.height end
local tallest = math.max(unpack(heights))
T.ok(tallest > 3, "a barra do maior dia tem altura")
T.ok(pcall(function() cards:paintTo({}, 0, 0) end), "cartões pintam")
st.week_secs = nil
local old = V.readingCards({ stats = st, now = now }, 560)
T.ok(has(old, "últimos 7 dias"), "sem os minutos de cada dia: a legenda de antes")
st.week_secs = { 0, 0, 0, 0, 0, 0, 30 }
local none = V.readingCards({ stats = st, now = now }, 560)
T.ok(has(none, "últimos 7 dias"), "sem leitura na semana: a legenda de antes")

T.suite("6.0.1: Leitura de hoje com uma barra por livro")
local today = { total = 2340, pages = 17, books = {
    { title = "Livro A", secs = 1800, pages = 12 }, { title = "Livro B", secs = 540, pages = 5 } } }
local titems = Panels.readingTodayItems(400, c, today, 0, 2)
T.eq(#pills(titems), 4, "uma barra por livro (trilho e parte lida)")

T.suite("6.0.1: página Semana sem a leitura; ajuste antigo apagado uma vez")
T.ok(plug:getSetting("week_bars") == nil, "sem padrão para week_bars")
local st6 = Main._store()
st6:saveSetting("settings_version", 6)
st6:saveSetting("week_bars", true)
pcall(st6.flush, st6)
local from = Main.migrateSettings()
local st7 = Main._store()
T.eq(from, 6, "converte da 6")
T.ok(st7:readSetting("week_bars") == nil, "week_bars apagado")
T.eq(st7:readSetting("settings_version"), Main.SETTINGS_VERSION, "versão atual guardada")
T.ok(Main.migrateSettings() == nil, "só uma vez")
local pctx = { now = now }
plug:pageData(pctx, "week", now)
T.ok(pctx.reading_week == nil, "a página Semana não lê a leitura da semana")
