-- 4.7: Reading Insights (só leitura), séries e livros do Calibre.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local RI = require("repouso_ri")
local BA = require("repouso_bookadvisor")

local year = os.date("*t").year

T.suite("4.7: Reading Insights ausente não muda nada")
T.eq(RI.instance(nil), nil, "sem ui")
T.eq(RI.instance({}), nil, "sem o plugin")
T.eq(RI.open({}), false, "abrir sem o plugin: volta para a janela do Repouso")
T.eq(RI.yearGoal(year), nil, "sem meta configurada")
T.eq(RI.finishedCount(year), nil, "sem cache")
T.eq(RI.instance({ readinginsights = { onShowReadingInsightsPopup = "x" } }), nil, "formato diferente: ignora")

T.suite("4.7: janela do Reading Insights")
local called
local inst = { onShowReadingInsightsPopup = function(self) called = self; return true end,
               onShowReadingStreakPopup = function() error("quebrou") end }
T.ok(RI.open({ readinginsights = inst }), "abre a janela dele")
T.eq(called, inst, "chamada como método")
T.eq(RI.open({ readinginsights = inst }, "ReadingStreakPopup"), false, "erro dentro dele: volta para o Repouso")
called = nil
T.ok(RI.open({ readinginsights = inst }, "NaoExiste") and called == inst, "janela desconhecida: a principal")

T.suite("4.7: meta e contagem do ano do Reading Insights")
S.settings["reading_insights_reading_goal_" .. year] = 24
T.eq(RI.yearGoal(year), 24, "meta lida das configurações do KOReader")
S.settings["reading_insights_reading_goal_" .. year] = "lixo"
T.eq(RI.yearGoal(year), nil, "valor estranho ignorado")
S.settings["reading_insights_reading_goal_" .. year] = 24
local cdir = TESTDIR .. "/settings/readinginsights/cache"
os.execute("mkdir -p '" .. cdir .. "'")
local cpath = cdir .. "/insights.lua"
local function writeCache(text)
    local f = assert(io.open(cpath, "w")); f:write(text); f:close()
end
writeCache(string.format('return { goal_finished_books = { ["%d"] = { [11] = 1, [12] = 2, [13] = 3 } }, stale_cache = {} }', year))
T.eq(RI.finishedCount(year), 3, "livros terminados no ano pelo cache dele")
T.eq(RI.finishedCount(year - 1), nil, "ano sem lista: não sabe")
writeCache("return { goal_finished_books = ")
T.eq(RI.finishedCount(year), nil, "cache quebrado: não sabe (sem erro)")
writeCache("os.exit(1)")
T.eq(RI.finishedCount(year), nil, "o cache não executa nada (sem ambiente)")
writeCache(string.format('return { goal_finished_books = { ["%d"] = { [1] = 1, [2] = 1 } } }', year))

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("year_goal", 0)
Main._year_cache = nil
local g, src = plug:effectiveYearGoal(year)
T.ok(g == 24 and src == "ri", "meta do Repouso em 0: usa a do Reading Insights")
T.ok(plug:sectionEnabled("year_goal"), "a seção da meta aparece")
local yg = plug:yearGoal(os.time(), true)
T.ok(yg and yg.goal == 24 and yg.done == 2, "contagem igual à do Reading Insights")
plug:setSetting("year_goal", 10)
Main._year_cache = nil
g, src = plug:effectiveYearGoal(year)
T.ok(g == 10 and src == "repouso", "meta do Repouso tem prioridade")
plug:setSetting("reading_insights", false)
plug:setSetting("year_goal", 0)
Main._year_cache = nil
T.eq(plug:effectiveYearGoal(year), nil, "opção desligada: sem a meta dele")
T.ok(not plug:sectionEnabled("year_goal"), "e a seção some")
plug:setSetting("reading_insights", true)
S.settings["reading_insights_reading_goal_" .. year] = nil
Main._year_cache = nil

T.suite("4.7: toque nos cartões abre o Reading Insights")
local Panels = require("repouso_panels")
local orig = Panels.showReadingWeek
local week_opened
Panels.showReadingWeek = function() week_opened = true end
plug.ui.readinginsights = { onShowReadingInsightsPopup = function() called = "ri"; return true end }
week_opened = nil
plug:runAction({ reading = true })
T.ok(called == "ri" and not week_opened, "com o plugin: a janela dele")
plug.ui.readinginsights = { onShowReadingInsightsPopup = function() error("x") end }
week_opened = nil
plug:runAction({ reading = true })
T.ok(week_opened, "se ele falhar: a janela do Repouso")
plug.ui.readinginsights = nil
week_opened = nil
plug:runAction({ reading = true })
T.ok(week_opened, "sem o plugin: a janela do Repouso")
plug.ui.readinginsights = { onShowReadingInsightsPopup = function() called = "ri"; return true end }
plug:setSetting("reading_insights", false)
called, week_opened = nil, nil
plug:runAction({ reading = true })
T.ok(week_opened and not called, "opção desligada: a janela do Repouso")
plug:setSetting("reading_insights", true)
plug.ui.readinginsights = nil
Panels.showReadingWeek = orig

T.suite("4.7: séries")
T.eq(BA.seriesText({ series = "" }), nil, "sem série")
T.eq(BA.seriesText({ series = "Saga" }), "Saga", "série sem número")
T.eq(BA.seriesText({ series = "Saga", series_index = 3 }), "nº 3 · Saga", "sem o total")
BA._series_total = { saga = 5 }
T.eq(BA.seriesText({ series = "Saga", series_index = 3 }), "3 de 5 · Saga", "com o total")
T.eq(BA.seriesText({ series = "Saga", series_index = 2.5 }), "2.5 de 5 · Saga", "número fracionado")
T.eq(BA.seriesText({ series = "Saga", series_index = 5 }), "nº 5 · Saga", "último conhecido: sem 'de'")

local B = S.dir .. "/v47books"
local inbox = B .. "/calibre"
os.execute("mkdir -p '" .. inbox .. "/Autora'")
local function book(path, info)
    S.write(path, "x")
    S.bookinfo[path] = info
end
book(B .. "/s1.epub", { title = "Um", authors = "Rita", series = "Ciclo", series_index = 1 })
book(B .. "/s2.epub", { title = "Dois", authors = "Rita", series = "Ciclo", series_index = 2 })
book(B .. "/s3.epub", { title = "Três", authors = "Rita", series = "Ciclo", series_index = 3 })
book(B .. "/s5.epub", { title = "Cinco", authors = "Rita", series = "Ciclo", series_index = 5 })
book(B .. "/outro.epub", { title = "Outro", authors = "Zeca" })
for i = #S.history, 1, -1 do S.history[i] = nil end
S.history[1] = { file = B .. "/s1.epub", time = os.time() - 50 }
S.sidecars[B .. "/s1.epub"] = { summary = { status = "complete" }, percent_finished = 1 }
BA.invalidate()
local sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
T.ok(sug[1] and sug[1].file == B .. "/s2.epub", "primeiro: o próximo volume da série")
T.ok(sug[1] and sug[1].reason == "Próximo da série: 2 de 5 · Ciclo", "motivo com a posição na série")
T.eq(BA.getMeta(B .. "/s3.epub").series_text, "3 de 5 · Ciclo", "o livro atual também mostra a posição")

T.suite("4.7: livros que chegaram do Calibre")
book(inbox .. "/Autora/novo1.epub", { title = "Novo 1", authors = "Autora" })
book(inbox .. "/Autora/novo2.epub", { title = "Novo 2", authors = "Autora" })
-- datas explícitas (os testes também rodam com o relógio deslocado)
lfs.touch(inbox .. "/Autora/novo2.epub", os.time() - 60, os.time() - 60)
lfs.touch(inbox .. "/Autora/novo1.epub", os.time() - 3600, os.time() - 3600)
for _, f in ipairs({ "s1", "s2", "s3", "s5" }) do lfs.touch(B .. "/" .. f .. ".epub", os.time() - 20 * 86400, os.time() - 20 * 86400) end
lfs.touch(B .. "/outro.epub", os.time() - 30 * 86400, os.time() - 30 * 86400)
S.settings.inbox_dir = inbox
BA.invalidate()
sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
local cal
for _, s in ipairs(sug) do if s.reason and s.reason:find("Calibre", 1, true) then cal = s end end
T.ok(cal and cal.file == inbox .. "/Autora/novo2.epub", "o mais novo do Calibre entre as sugestões")
T.eq(cal and cal.reason, "Chegaram 2 do Calibre", "quantos chegaram")
T.eq(sug[1].file, B .. "/s2.epub", "a série continua em primeiro")
lfs.touch(inbox .. "/Autora/novo2.epub", os.time() - 10 * 86400, os.time() - 10 * 86400)
BA.invalidate()
sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
cal = nil
for _, s in ipairs(sug) do if s.reason and s.reason:find("Calibre", 1, true) then cal = s end end
T.eq(cal and cal.reason, "Chegou do Calibre", "um só nos últimos 7 dias")
S.settings.inbox_dir = B .. "/nao-existe"
T.eq(BA.calibreInbox(), nil, "pasta do Calibre apagada: ignora")
S.settings.inbox_dir = nil
BA.invalidate()

T.suite("4.7: painel com série no livro atual")
local V = require("repouso_view")
local ctx = plug:buildContext("standby")
ctx.current_book = { file = B .. "/s3.epub", title = "Três", author_text = "Rita", series_text = "3 de 5 · Ciclo", percent = 0.4 }
for _, covers in ipairs({ true, false }) do
    ctx.show_covers = covers
    local okv, view = pcall(V.build, ctx, 600, 800)
    T.ok(okv, "monta " .. (covers and "com capas" or "em lista") .. (okv and "" or (": " .. tostring(view))))
    if okv then
        local okp, err = pcall(view.paintTo, view, {}, 0, 0)
        T.ok(okp, "pinta " .. (covers and "com capas" or "em lista") .. (okp and "" or (": " .. tostring(err))))
    end
end
