-- 5.7: modelo Leitura na tela de descanso (livro, barras da semana e
-- personagens do X-Ray), painel com as tarefas em destaque e o aviso de por
-- que os personagens não aparecem.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")
local Extras = require("repouso_extras")
local Mindwtr = require("repouso_mindwtr")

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
local function joined(w) return table.concat(texts(w), "|") end
local function has(w, s) return joined(w):find(s, 1, true) ~= nil end

local now = os.time()
local function weekDays(secs)
    local days = {}
    for i = 1, 7 do days[i] = { day = now - (7 - i) * 86400, secs = secs[i] } end
    return { days = days, total = 0 }
end

---------------------------------------------------------------------------
T.suite("5.7: minutos de cada dia guardados uma vez por dia")
local db = S.dir .. "/settings/statistics57.sqlite3"
S.write(db, "x")
local queries = {}
local saved_pre = package.preload["lua-ljsqlite3/init"]
local saved_loaded = package.loaded["lua-ljsqlite3/init"]
package.loaded["lua-ljsqlite3/init"] = nil
local function dk(t) return os.date("%Y-%m-%d", t) end
local today0 = os.time{ year = os.date("*t").year, month = os.date("*t").month, day = os.date("*t").day, hour = 12 }
package.preload["lua-ljsqlite3/init"] = function()
    return { open = function()
        return {
            rowexec = function(_, sql)
                queries[#queries + 1] = sql
                if sql:find("sum(duration) FROM page_stat_data WHERE start_time >=", 1, true) and not sql:find("<", 1, true) then
                    return 600
                end
                return 0
            end,
            exec = function(_, sql)
                queries[#queries + 1] = sql
                if sql:find("GROUP BY 1", 1, true) then
                    return { { dk(today0 - 86400), dk(today0 - 3 * 86400) }, { 1200, 3000 } }
                end
                return { { dk(today0 - 86400) } }
            end,
            close = function() end,
        }
    end }
end
Extras.Stats._cache_key, Extras.Stats._day = nil, nil
local st = Extras.Stats.get{ db_path = db }
T.ok(st and type(st.week_secs) == "table" and #st.week_secs == 7, "7 dias de minutos")
T.eq(st and st.week_secs[7], 600, "o último é hoje")
T.eq(st and st.week_secs[6], 1200, "ontem")
T.eq(st and st.week_secs[4], 3000, "três dias atrás")
T.eq(st and st.week_secs[5], 0, "dia sem leitura: zero")
-- de novo no mesmo dia: a consulta por dia não se repete
queries = {}
Extras.Stats._cache_key = nil
local st2 = Extras.Stats.get{ db_path = db }
local grouped = 0
for _, q in ipairs(queries) do if q:find("GROUP BY 1", 1, true) then grouped = grouped + 1 end end
T.eq(grouped, 0, "a semana fica guardada no dia")
T.eq(st2 and st2.week_secs and st2.week_secs[6], 1200, "e continua lá")
-- no bloqueio (só memória) as barras também estão lá
local st3 = Extras.Stats.get{ db_path = db, cache_only = true }
T.ok(st3 and st3.week_secs and st3.week_secs[6] == 1200, "o bloqueio usa a semana guardada, sem banco")
package.preload["lua-ljsqlite3/init"] = saved_pre
package.loaded["lua-ljsqlite3/init"] = saved_loaded
Extras.Stats._cache_key, Extras.Stats._day, Extras.Stats._cache = nil, nil, nil

local wk = Main.weekFromStats({ week_secs = { 60, 0, 120, 0, 0, 1800, 900 } }, now)
T.ok(wk and #wk.days == 7, "barras a partir das estatísticas")
T.eq(wk and wk.total, 60 + 120 + 1800 + 900, "total da semana")
T.eq(wk and wk.best, 1800, "melhor dia")
T.eq(wk and os.date("%Y-%m-%d", wk.days[7].day), os.date("%Y-%m-%d", now), "o último é hoje")
T.eq(wk and os.date("%Y-%m-%d", wk.days[6].day + 12 * 3600), os.date("%Y-%m-%d", now - 86400), "o penúltimo é ontem")
T.eq(Main.weekFromStats({ week_secs = { 1, 2 } }, now), nil, "sem os 7 dias: nada")
T.eq(Main.weekFromStats(nil, now), nil, "sem estatísticas: nada")

---------------------------------------------------------------------------
T.suite("5.7: barras da semana")
local bars = V.readingBars({ now = now, reading_week = weekDays({ 2400, 0, 600, 3000, 1900, 2200, 900 }),
    daily_goal_min = 30 }, 500, 80)
T.ok(bars ~= nil, "monta as barras")
local bt = joined(bars)
T.ok(bt:find("hoje", 1, true) and bt:find("40", 1, true) and bt:find("50", 1, true), "minutos e o dia de hoje")
T.ok(not bt:find("|0|", 1, true), "dia sem leitura: sem número")
T.ok(bars:getSize().w <= 500, "cabe na largura")
T.eq(V.readingBars({ now = now, reading_week = { days = {} } }, 500, 80), nil, "sem dias: nada")
T.ok(V.readingBars({ now = now, reading_week = weekDays({ 0, 0, 0, 0, 0, 0, 0 }) }, 500, 80) ~= nil,
    "semana sem leitura e sem meta: monta mesmo assim")

---------------------------------------------------------------------------
T.suite("5.7: modelo Leitura")
local function readingCtx(extra)
    local ctx = {
        mode = "screensaver", now = now, template = "reading", show_covers = true,
        getCover = function() return nil end,
        current_book = { file = "/l/a.epub", title = "Um Título Bem Comprido Para Ver a Quebra de Linha",
            author_text = "Autora", percent = 0.62, page = 143, pages = 230, left_text = "~2 h · 4 dias" },
        stats = { today_secs = 900, streak = 6, avg7_secs = 1500 },
        reading_week = weekDays({ 2400, 0, 600, 3000, 1900, 2200, 900 }),
        daily_goal_min = 30,
        xray_people = { { name = "Bruno", desc = "Irmão mais novo." }, { name = "Davi", desc = "Comerciante." },
            { name = "Eva" }, { name = "Zeca", desc = "Barqueiro." } },
        xray_where = "Capítulo 5",
        lock_hint = "Bloqueado · aperte o botão de ligar para voltar",
        show_battery = true,
    }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return ctx
end
local function fits(view)
    local sum = 0
    local content = view[1] and view[1][1] and view[1][1][1]
    if not content then return true end
    for _, c in ipairs(content) do sum = sum + c:getSize().h end
    return sum <= 800
end
local ok, view = pcall(V.build, readingCtx())
T.ok(ok, "monta " .. tostring(not ok and view or ""))
if ok then
    T.ok(has(view, "LENDO AGORA") and has(view, "62%") and has(view, "p. 143 de 230"), "livro, progresso e página")
    T.ok(has(view, "SUA LEITURA") and has(view, "meta 30 min/dia"), "estatísticas com a meta")
    T.ok(has(view, "hoje · faltam"), "quanto falta para a meta hoje")
    T.ok(has(view, "PERSONAGENS") and has(view, "Bruno") and has(view, "Capítulo 5"), "personagens e onde o leitor está")
    T.ok(fits(view), "cabe na tela")
    T.ok(view.repouso_marks and view.repouso_marks.people ~= nil, "personagens marcados (prévia e testes)")
end
-- sem personagens: o aviso do porquê
ok, view = pcall(V.build, readingCtx({ xray_people = false, xray_hint = "O X-Ray ainda não analisou este livro." }))
T.ok(ok and has(view, "PERSONAGENS") and has(view, "ainda não analisou"), "sem personagens: o motivo aparece")
-- sem nada de X-Ray: o bloco some e o resto continua
ok, view = pcall(V.build, readingCtx({ xray_people = false }))
T.ok(ok and not has(view, "PERSONAGENS") and has(view, "SUA LEITURA"), "sem X-Ray nem aviso: só livro e leitura")
-- sem estatísticas
ok, view = pcall(V.build, readingCtx({ stats = false, reading_week = false }))
T.ok(ok and not has(view, "SUA LEITURA") and has(view, "LENDO AGORA"), "sem estatísticas: livro e personagens")
-- sem livro em leitura: a primeira sugestão
ok, view = pcall(V.build, readingCtx({ current_book = false, books = { { file = "/l/b.epub", title = "Outro", reason = "Quero ler" } } }))
T.ok(ok and has(view, "PRÓXIMA LEITURA") and has(view, "Outro"), "sem livro aberto: a próxima leitura")
-- sem nada: ainda monta (data e o que houver)
ok, view = pcall(V.build, readingCtx({ current_book = false, books = false, stats = false, reading_week = false, xray_people = false }))
T.ok(ok and view ~= nil, "sem livro, estatísticas e personagens: não quebra")
-- tela pequena e letra grande: cabe
S.screen_w, S.screen_h = 600, 640
ok, view = pcall(V.build, readingCtx({ font_scale = 1.12 }))
T.ok(ok and fits(view), "tela baixa com letra grande: cabe")
S.screen_w, S.screen_h = nil, nil
-- escuro
local okd = pcall(V.build, readingCtx({ dark = true }))
T.ok(okd, "escuro monta")
-- relógio grande no lugar de "bloqueado às"
ok, view = pcall(V.build, readingCtx({ locked_clock = "clock" }))
T.ok(ok and has(view, os.date("%H:%M", now)), "com a hora grande")
ok, view = pcall(V.build, readingCtx({ locked_clock = "none" }))
T.ok(ok and not has(view, "bloqueado às"), "sem a hora")

---------------------------------------------------------------------------
T.suite("5.7: o plugin escolhe e prepara o modelo Leitura")
T.ok(Main.LOCK_TEMPLATES.reading, "Leitura é um modelo válido")
plug:setSetting("lock_template", "reading")
T.eq(plug:lockTemplate(now), "reading", "escolhido no menu")
T.ok(plug:usesReadingTemplate(), "em uso")
plug:setSetting("lock_template", "full")
T.ok(not plug:usesReadingTemplate(), "outro modelo: não")
plug:setSetting("lock_template_by_time", true)
plug:setSetting("lock_tpl_evening", "reading")
T.ok(plug:usesReadingTemplate(), "numa parte do dia: em uso")
plug:setSetting("lock_template_by_time", nil)
plug:setSetting("lock_tpl_evening", nil)

-- personagens e o aviso
local function person(name, desc, chap)
    return { name = name, desc = desc, states = { { chapter_index = chap } } }
end
local xray = {
    characters = { person("Ana", "Pilota.", 2), person("Bruno", "Hacker.", 5) },
    getCurrentDocPage = function() return 50 end,
    getCurrentChapterIndex = function() return 5 end,
    isEntityVisibleAtCurrentPosition = function() return true end,
    resolveEntityState = function(_, e) return "papel", "status", e.desc end,
}
local real_reading = plug.isReading
plug.isReading = function() return true end
local toc = { getTocTitleByPage = function() return "Capítulo cinco: o rio que passa devagar pela cidade" end }
plug.ui = { xray = xray, document = { file = "/l/livro.epub" }, toc = toc, menu = plug.ui.menu }
plug:setSetting("lock_xray", nil)
Main._xray_people, Main._xray_status = nil, nil
T.ok(plug:xrayHint():find("alguns minutos", 1, true) ~= nil, "antes do preparo: espera alguns minutos")
plug:setSetting("lock_template", "reading")
plug:_warmReading()
T.ok(Main._xray_people ~= nil, "modelo Leitura: prepara mesmo com a opção da tela completa desligada")
local l, where = plug:xrayPeopleFor("screensaver", "reading")
T.eq(l and #l, 2, "a lista vale para o modelo Leitura")
T.ok(where and where:find("…", 1, true) and #where <= 26, "capítulo curto, cortado com …")
T.eq(plug:xrayPeopleFor("screensaver", "full"), nil, "tela completa com a opção desligada: nada")
local okc, ctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and ctx.template == "reading" and ctx.xray_people ~= nil and ctx.xray_hint == nil,
    "contexto do bloqueio: personagens e sem aviso " .. tostring(not okc and ctx or ""))
-- motivos
plug.ui.xray = nil
plug:prepareXrayPeople()
T.ok(plug:xrayHint():find("Instale", 1, true) ~= nil, "sem X-Ray: instalar")
plug.ui.xray = { characters = {}, isEntityVisibleAtCurrentPosition = xray.isEntityVisibleAtCurrentPosition,
    resolveEntityState = xray.resolveEntityState }
plug:prepareXrayPeople()
T.ok(plug:xrayHint():find("ainda não analisou", 1, true) ~= nil, "livro sem análise")
plug.ui.xray = { characters = { person("Ana", "x", 1) } }
plug:prepareXrayPeople()
T.ok(plug:xrayHint():find("atualize", 1, true) ~= nil, "X-Ray antigo")
plug.ui.xray = { characters = { person("Ana", "x", 1) }, isEntityVisibleAtCurrentPosition = function() return false end,
    resolveEntityState = xray.resolveEntityState, getCurrentDocPage = xray.getCurrentDocPage,
    getCurrentChapterIndex = xray.getCurrentChapterIndex }
plug:prepareXrayPeople()
T.ok(plug:xrayHint():find("Nenhum personagem", 1, true) ~= nil, "ninguém até aqui")
okc, ctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and ctx.xray_people == nil and ctx.xray_hint ~= nil, "contexto: o aviso no lugar dos personagens")
T.ok(plug:diagnosticText():find("X-Ray", 1, true) ~= nil, "o Diagnóstico conta o que houve com o X-Ray")
-- outro livro aberto: o motivo antigo não vale
plug.ui.document = { file = "/l/outro.epub" }
T.ok(plug:xrayHint():find("alguns minutos", 1, true) ~= nil, "outro livro: espera o preparo")
plug.isReading = function() return false end
T.eq(plug:xrayHint(), nil, "sem livro aberto: sem aviso")
plug.isReading = real_reading
plug.ui.xray, plug.ui.document, plug.ui.toc = nil, nil, nil
plug:setSetting("lock_template", nil)
Main._xray_people, Main._xray_status, Main._xray_status_file = nil, nil, nil

T.eq(Main.cutText("abc", 5), "abc", "texto curto fica")
T.eq(Main.cutText("ação é ótima", 6), "ação…", "corte com acentos inteiros, sem espaço antes do …")

---------------------------------------------------------------------------
T.suite("5.7: painel com as tarefas em destaque")
local sel = {
    focus = { { title = "Revisar capítulo 3", due_text = "hoje", order = 1 } },
    today = { { title = "Pagar a conta", due_text = "hoje", overdue = true, order = 2 } },
    next = { { title = "Comprar café", order = 3 } },
    later = {}, waiting = { { title = "Resposta do banco", order = 4 } },
}
local function panelCtx(extra)
    local c = { mode = "standby", now = now, show_weather = false, task_focus = sel, show_agenda = true,
        events = { { summary = "Reunião", start = now + 3600, finish = now + 7200 } }, days_ahead = 7,
        books = { { file = "/l/b.epub", title = "Um Livro" } }, current_book = { file = "/l/a.epub", title = "Lendo" },
        agenda_scale = 1.1 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
ok, view = pcall(V.build, panelCtx())
T.ok(ok, "monta " .. tostring(not ok and view or ""))
if ok then
    T.ok(has(view, "FOCO") and has(view, "Revisar capítulo 3") and has(view, "PARA HOJE"), "tarefas em destaque")
    T.ok(has(view, "AGENDA") and has(view, "Reunião"), "a agenda vem depois")
    T.ok(not has(view, "Um Livro") and not has(view, "LENDO AGORA"), "os livros saem do painel")
    T.ok(not has(view, "Resposta do banco"), "aguardando fica para a página Tarefas")
    local task_hits = 0
    for _, h in ipairs(view.repouso_hits or {}) do if h.action and h.action.task then task_hits = task_hits + 1 end end
    T.ok(task_hits >= 3, "cada tarefa abre com um toque")
    T.ok(fits(view), "cabe na tela")
end
ok, view = pcall(V.build, panelCtx({ task_focus = { focus = {}, today = {}, next = {} } }))
T.ok(ok and has(view, "Nada pendente para hoje"), "sem tarefas: uma linha curta")
ok, view = pcall(V.build, panelCtx({ show_agenda = false }))
T.ok(ok and has(view, "Revisar capítulo 3"), "sem agenda: as tarefas ocupam o meio")
-- muitas tarefas: cabe
local many = { focus = {}, today = {}, next = {} }
for i = 1, 40 do many.today[i] = { title = "Tarefa " .. i, order = i } end
ok, view = pcall(V.build, panelCtx({ task_focus = many }))
T.ok(ok and fits(view) and has(view, "Tarefa 1") and not has(view, "Tarefa 40"), "muitas tarefas: corta no que cabe")
-- na tela de descanso não vale
ok, view = pcall(V.build, panelCtx({ mode = "screensaver", template = "full" }))
T.ok(ok and not has(view, "FOCO"), "tela de descanso não usa o destaque")

-- o plugin monta o contexto
local saved = { conf = plug.mindwtrConfigured, load = Mindwtr.load, select = Mindwtr.select }
plug.mindwtrConfigured = function() return true end
Mindwtr.load = function() return { { title = "x" } }, os.time() end
Mindwtr.select = function() return { focus = { { title = "Do Mindwtr", order = 1 } }, today = {}, next = {} } end
plug:setSetting("panel_focus", "tasks")
okc, ctx = pcall(plug.buildContext, plug, "standby")
T.ok(okc and ctx.task_focus and ctx.task_focus.focus[1].title == "Do Mindwtr", "painel: tarefas em destaque "
    .. tostring(not okc and ctx or ""))
T.ok(okc and ctx.side_tasks == nil and ctx.tasks_line == nil, "sem a repetição ao lado do clima")
T.ok(okc and not ctx.reading_cards, "sem os cartões de leitura")
okc, ctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and ctx.task_focus == nil, "a tela de descanso não muda")
plug:setSetting("panel_focus", nil)
okc, ctx = pcall(plug.buildContext, plug, "standby")
T.ok(okc and ctx.task_focus == nil, "desligado: painel de sempre")
plug.mindwtrConfigured, Mindwtr.load, Mindwtr.select = saved.conf, saved.load, saved.select

-- arquivo de tarefas estranho: o painel continua
plug.mindwtrConfigured = function() return true end
Mindwtr.load = function() return { { title = "x" } }, os.time() end
Mindwtr.select = function() error("tarefas estranhas") end
plug:setSetting("panel_focus", "tasks")
okc, ctx = pcall(plug.buildContext, plug, "standby")
T.ok(okc and ctx.task_focus == nil, "erro nas tarefas: painel sem o destaque, sem quebrar")
plug:setSetting("panel_focus", nil)
plug.mindwtrConfigured, Mindwtr.load, Mindwtr.select = saved.conf, saved.load, saved.select
