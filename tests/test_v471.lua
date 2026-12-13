-- 4.7.1: capa listrada, respiro sobre as abas, uma janela por cartão de
-- leitura e a nota do livro redesenhada.
local T = require("testlib")
local S = require("stubs")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local V = require("repouso_view")

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)

T.suite("4.7.1: a capa guardada nunca é liberada ao reduzir")
-- imita o KOReader: scaleBlitBuffer libera a original, a menos que o 4º argumento seja false
local freed = {}
package.loaded["ui/renderimage"] = { scaleBlitBuffer = function(_, bb, w, h, free_orig)
    if bb.freed then error("reduzindo uma capa já liberada") end
    if free_orig ~= false then bb.freed = true; freed[#freed + 1] = bb end
    return { getWidth = function() return w end, getHeight = function() return h end }
end }
local BA = require("repouso_bookadvisor")
local src = { getWidth = function() return 300 end, getHeight = function() return 450 end }
local orig_cover = BA.getCover
BA.getCover = function() return src end
local captured
local orig_build = V.build
V.build = function(ctx) captured = ctx; return orig_build(ctx) end
plug:buildView("standby")
V.build = orig_build
local a = captured.getCover("/capa.epub", 120, 180)
local b = captured.getCover("/capa.epub", 80, 120) -- outro tamanho (outra página, tela de descanso)
T.ok(a and b and a ~= b, "dois tamanhos da mesma capa")
T.eq(#freed, 0, "a original continua inteira (era o que deixava a capa listrada)")
T.ok(not src.freed, "o cache não aponta para memória liberada")
BA.getCover = orig_cover
package.loaded["ui/renderimage"] = nil

T.suite("4.7.1: respiro entre os livros e as abas")
local function gapAbovePages(view)
    -- acha a barra das páginas e o que vem antes dela no conteúdo
    local found
    local function walk(w, depth)
        if found or type(w) ~= "table" or depth > 30 then return end
        for i, child in ipairs(w) do
            if type(child) == "table" and child.mark_id == "pages" then
                found = w[i - 1]
                return
            end
            walk(child, depth + 1)
        end
    end
    walk(view, 0)
    return found
end
local ctx = plug:buildContext("standby")
ctx.pages = V.PAGES
ctx.page = "today"
local view = V.build(ctx)
local span = gapAbovePages(view)
T.ok(span and span.width and span.width >= 20, "pelo menos 20 px antes das abas (era 5)")

T.suite("4.7.1: cada cartão de leitura abre a sua janela")
local opened = {}
local saved = { Panels.showReadingToday, Panels.showReadingWeek, Panels.showStreak }
Panels.showReadingToday = function() opened[#opened + 1] = "today" end
Panels.showReadingWeek = function() opened[#opened + 1] = "week" end
Panels.showStreak = function() opened[#opened + 1] = "streak" end
plug:runAction({ reading = "today" })
plug:runAction({ reading = "week" })
plug:runAction({ reading = "streak" })
plug:runAction({ reading = true })
T.eq(table.concat(opened, ","), "today,week,streak,week", "Hoje, Média diária e Sequência: três janelas")
local ri_calls = {}
local function riHandler(name) return function() ri_calls[#ri_calls + 1] = name; return true end end
plug.ui.readinginsights = {
    onShowReadingInsightsPopup = riHandler("insights"),
    onShowReadingHeatmapPopup = riHandler("heatmap"),
    onShowReadingStreakPopup = riHandler("streak"),
    onShowReadingShelfPopup = riHandler("shelf"),
}
opened = {}
for _, k in ipairs({ "today", "week", "streak", "year" }) do plug:runAction({ reading = k }) end
T.eq(table.concat(ri_calls, ","), "insights,heatmap,streak,shelf", "com o Reading Insights: a janela equivalente dele")
T.eq(#opened, 0, "e não abre as do Repouso")
plug.ui.readinginsights = nil
Panels.showReadingToday, Panels.showReadingWeek, Panels.showStreak = saved[1], saved[2], saved[3]
-- os cartões do painel levam as três ações diferentes
ctx = plug:buildContext("standby")
ctx.stats = { today_secs = 2340, today_pages = 17, avg7_secs = 780, streak = 2,
    week_days = { false, false, true, true, false, true, true } }
local okc, cards = pcall(V.readingCards, ctx, 520)
T.ok(okc and cards, "cartões montados")

T.suite("4.7.1: janelas Leitura de hoje e Sequência")
local c = { text = 0, muted = 0x55, line = 0xCC, bg = 0xFF }
local w = Popup.contentWidth()
local now = os.time()
local today = { total = 2340, pages = 17, first = now - 7200, last = now - 60, books = {
    { title = "Livro A", authors = "Autora A", secs = 1800, pages = 12 },
    { title = "Livro B", secs = 540, pages = 5 } } }
local items = Panels.readingTodayItems(w, c, today, 30, 2)
T.ok(#items >= 6, "números, meta e livros")
local maxh = Popup.fixedBodyHeight()
for _, it in ipairs(items) do
    local wd = it.widget or it
    local okp = pcall(wd.paintTo, wd, {}, 0, 0)
    T.ok(okp and wd:getSize().h <= maxh, "item cabe e pinta")
end
T.ok(#Panels.readingTodayItems(w, c, nil, 0, 0) == 1, "sem estatísticas: aviso")
T.ok(#Panels.readingTodayItems(w, c, { total = 0, pages = 0, books = {} }, 0, 0) >= 2, "nada lido hoje: aviso")
local Stats = require("repouso_extras").Stats
local days = {}
for i = 0, 40 do if i % 3 ~= 2 then days[Stats.dayKey(now - i * 86400)] = true end end
local sitems = Panels.streakItems(w, c, { current = 2, best = 9, last30 = 20, days = days }, now)
T.ok(#sitems >= 8, "números e 5 semanas")
for _, it in ipairs(sitems) do
    local okp = pcall(it.paintTo, it, {}, 0, 0)
    T.ok(okp, "linha da sequência pinta")
end
T.ok(#Panels.streakItems(w, c, nil) == 1, "sem estatísticas: aviso")
-- Stats.streaks a partir do que Stats.get leu
Stats._day = { days = { [Stats.dayKey(now - 86400)] = true, [Stats.dayKey(now - 2 * 86400)] = true,
    [Stats.dayKey(now - 5 * 86400)] = true } }
Stats._cache = { today_secs = 600 }
local info = Stats.streaks(now)
T.ok(info and info.current == 3 and info.best == 3 and info.last30 == 4, "atual, a maior e dias no mês")
Stats._day, Stats._cache, Stats._cache_key = nil, nil, nil
T.eq(Stats.streaks(now), nil, "sem dados: nil")
-- Stats.today com um banco simulado
local db = S.dir .. "/v471.sqlite3"
S.write(db, "x")
package.loaded["lua-ljsqlite3/init"] = { open = function()
    return {
        exec = function(_, sql)
            if sql:find("JOIN book", 1, true) then
                return { { "Livro A", "" }, { "Autora A", "" }, { 1800, 540 }, { 12, 5 },
                    { now - 7200, now - 3000 }, { now - 3600, now - 60 } }
            end
        end,
        close = function() end,
    }
end }
local td = Stats.today{ db_path = db, now = now }
T.ok(td and td.total == 2340 and td.pages == 17 and #td.books == 2, "tempo, páginas e livros de hoje")
T.eq(td and td.books[2].title, "?", "livro sem título não quebra")
T.ok(td and td.first == now - 7200 and td.last == now - 60, "primeira e última leitura")
package.loaded["lua-ljsqlite3/init"] = nil

T.suite("4.7.1: nota do livro redesenhada")
local note = { title = "Livro A", author = "Autora A", status = "reading", progress = "5%",
    highlights = 3, special = 1, mynotes = "# Ideias\n\nUma ideia minha.",
    sections = { { title = "Parte 1", items = {
        { quote = string.rep("Um trecho longo o bastante para ocupar várias linhas na janela. ", 3), page = 3, special = true },
        { quote = "Uma frase curta.", page = 5, note = "Apresentação do herói." },
        { note = "Só a nota, sem trecho." },
    } } } }
local nitems = Panels.bookNoteItems(w, c, note)
local has_rule, labels = false, {}
local function scan(wd, depth)
    if type(wd) ~= "table" or depth > 12 then return end
    if wd.text then labels[#labels + 1] = wd.text end
    if wd.dimen and wd.background == c.line and wd.dimen.w <= 4 and (wd.dimen.h or 0) > 10 then has_rule = true end
    for _, ch in ipairs(wd) do scan(ch, depth + 1) end
end
for _, it in ipairs(nitems) do
    local wd = it.widget or it
    scan(wd, 0)
    T.ok(wd:getSize().h <= maxh, "nenhum item maior que a página")
    T.ok(pcall(wd.paintTo, wd, {}, 0, 0), "item da nota pinta")
end
local all = table.concat(labels, "|")
T.ok(has_rule, "grifos com filete à esquerda")
T.ok(all:find("página 3", 1, true) and all:find("Sua nota", 1, true), "página por extenso e a sua nota em destaque")
T.ok(all:find("PARTE 1", 1, true), "capítulo como rótulo")
T.ok(all:find("Autora A", 1, true), "autor no topo")
local empty = Panels.bookNoteItems(w, c, { title = "X", sections = {} })
local etext = ""
for _, it in ipairs(empty) do if it.text then etext = etext .. it.text end end
T.ok(etext:find("Tomedown", 1, true), "nota vazia explica o que fazer")
