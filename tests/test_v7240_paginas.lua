-- 7.24: as páginas do painel: a reunião com hora antes das tarefas sem hora, a mesma
-- tarefa uma vez só (e nenhuma escondida), o painel deitado inteiro na tela, a linha da
-- Semana até o alvo de toque, os toques que levam às abas e as notas sem título repetido.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local V = require("repouso_view")
local M, Plugins = require("repouso_mindwtr"), require("repouso_plugins")
local Panels, UIManager = require("repouso_panels"), require("ui/uimanager")
local now = os.time{ year = 2026, month = 12, day = 24, hour = 10 }
local D0 = os.time{ year = 2026, month = 12, day = 24, hour = 0 }

local function each(w, fn, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    fn(w)
    for _, x in ipairs(w) do each(x, fn, seen) end
end
local function texts(w)
    local t = {}
    each(w, function(x) if type(x.text) == "string" then t[#t + 1] = x.text end end)
    return table.concat(t, "|")
end
local function count(s, what)
    local n, i = 0, 1
    while true do
        local a, b = s:find(what, i, true)
        if not a then return n end
        n, i = n + 1, b + 1
    end
end

T.suite("7.24: a ordem do dia")
local function task(n, title, h)
    local at = h and D0 + h * 3600 or D0
    return { summary = title, is_task = true, task = { order = n, title = title }, start = at,
        finish = h and at or at + 86400, all_day = not h }
end
local function event(title, h) return { summary = title, start = D0 + h * 3600, finish = D0 + (h + 1) * 3600 } end
local fair = { summary = "Feira", start = D0, finish = D0 + 86400, all_day = true }
local merged = M.mergeEvents({ event("Reunião", 14), fair }, { task(1, "Regar"), task(2, "Pagar", 18), task(3, "Ler") })
local names = {}
for _, e in ipairs(merged) do names[#names + 1] = e.summary end
T.eq(table.concat(names, "|"), "Feira|Reunião|Pagar|Regar|Ler", "dia todo, com hora e, no fim, as tarefas sem hora")
T.eq(V.dayWord(task(1, "Regar")) .. "|" .. V.dayWord(fair), "Prazo|Dia todo", "tarefa sem hora: Prazo")
T.eq(V.dayWord(event("Reunião", 14)), nil, "com hora: a hora")

T.suite("7.24: Hoje em faixas: cada tarefa uma vez, nenhuma escondida")
local function sheetCtx(mode, n, extra)
    local due, list = {}, {}
    for i = 1, n do
        due[i] = task(i, "Tarefa " .. string.char(64 + i))
        list[i] = due[i].task
    end
    list.total, list.group = n, {}
    for i = 1, n do list.group[i] = "Para hoje" end
    local c = { mode = mode, now = now, show_agenda = true, books = {}, sheet_tasks = n > 0 and list or nil,
        events = M.mergeEvents({ event("Reunião", 14) }, due) }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
local twice, lost, no_event = 0, 0, 0
for _, mode in ipairs({ "standby", "screensaver" }) do
    for n = 1, 9 do
        for h = 360, 760, 20 do
            local s = texts(V._buildSheetTemplate(sheetCtx(mode, n), 528, h))
            if not s:find("Reunião", 1, true) then no_event = no_event + 1 end
            local listed = 0
            for i = 1, n do
                local k = count(s, "Tarefa " .. string.char(64 + i))
                if k > 1 then twice = twice + 1 end
                if k > 0 then listed = listed + 1 end
            end
            if listed < n and not s:find("+" .. (n - listed), 1, true) and not s:find("|+%d") then lost = lost + 1 end
        end
    end
end
T.eq(twice, 0, "a mesma tarefa nunca aparece duas vezes")
T.eq(no_event, 0, "a reunião aparece sempre")
T.eq(lost, 0, "o que não coube é contado (+N)")
local alone = sheetCtx("screensaver", 3)
alone.sheet_tasks = nil
T.eq(count(texts(V._buildSheetTemplate(alone, 528, 700)), "Tarefa "), 3, "sem a lista de tarefas: continuam na agenda")
local base = { events = { task(1, "A"), task(2, "B") }, now = now, calendar_empty_hint = "ligue" }
T.eq(#V.withoutListed(base, { { order = 1 } }).events, 1, "só sai a que a lista mostra")
T.ok(V.withoutListed(base, nil) == base, "sem lista: tudo fica")
local tomorrow = task(1, "A"); tomorrow.start = D0 + 86400
T.eq(#V.withoutListed({ events = { tomorrow, task(1, "A", 18) }, now = now }, { { order = 1 } }).events, 2,
    "a de amanhã e a com hora ficam")

T.suite("7.24: deitado: nada cortado e ao menos um compromisso")
local wd = { "sex", "sáb", "dom", "seg", "ter", "qua", "hoje" }
local days = {}
for i = 1, 7 do days[i] = { label = wd[i], secs = i * 300, today = i == 7 } end
S.screen_w, S.screen_h = 800, 600
for _, few in ipairs({ true, false }) do
    for _, bar in ipairs({ true, false }) do
        local ctx = { mode = "standby", now = now, pages = V.PAGES, page = "today", show_agenda = true, show_books = true,
            show_covers = true, clock_size = "large", reading_cards = bar and { today = 600, avg = 900, streak = 3 } or nil,
            reading_week = bar and days or nil, today_line = "2 eventos hoje · próximo 14:00 Reunião",
            tasks_line = "4 tarefas para hoje", checklist_line = "Livros 1/3: multa", plugins_line = "Nota do dia: 1 tarefa",
            events = few and { event("Reunião", 14) } or M.mergeEvents({ event("Reunião", 14), event("Dentista", 17) },
                { task(1, "Regar"), task(2, "Ler") }),
            current_book = { file = "/l/0", title = "A casa do rio", author_text = "Marina Teles", percent = 0.4 },
            books = { { file = "/l/1", title = "Cartas do inverno" }, { file = "/l/2", title = "O farol" } } }
        local v = V._buildFull(ctx)
        local column = v[1][1]
        local h = 0
        for _, w in ipairs(column[1]) do h = h + w:getSize().h end
        local tag = (few and "pouco" or "muito") .. (bar and ", com as barras" or "")
        T.ok(h <= column.dimen.h, "cabe na tela (" .. tag .. ")")
        T.ok(texts(v):find("Reunião|", 1, true) or texts(v):find("|Reunião", 1, true), "a reunião aparece (" .. tag .. ")")
        T.ok(not texts(v):find("Sem sugestões", 1, true), "sem aviso no lugar dos livros (" .. tag .. ")")
    end
end
S.screen_w, S.screen_h = nil, nil

T.suite("7.24: Semana")
local function week(events)
    local v = V.build({ mode = "standby", now = now, pages = V.PAGES, page = "week", events = events, books = {} })
    local least, seen = 999, 0
    each(v, function(x)
        if type(x.action) == "table" and x.action.event then
            seen, least = seen + 1, math.min(least, x:getSize().h)
        end
    end)
    return seen, least, texts(v)
end
local seen, least, wt = week({ event("Reunião", 14), task(1, "Regar") })
T.eq(seen, 2, "os dois na página")
T.ok(least >= 48, "com espaço, a linha chega ao alvo de toque (" .. least .. ")")
T.ok(wt:find("Prazo", 1, true), "a tarefa sem hora diz Prazo")
local many = {}
for i = 1, 14 do many[i] = event("Encontro " .. i, 8 + i % 12) end
local n_many, low, mt = week(many)
-- 7.25: a linha não desce de 40 px; o que não coube fica em "mais N compromissos ›"
T.ok(low == 40 and n_many < 14 and mt:find("mais " .. (14 - n_many) .. " compromisso", 1, true),
    "sem espaço: linhas de 40 px e o resto em mais N (" .. n_many .. ", " .. low .. ")")

T.suite("7.24: os toques de Hoje levam às abas")
local Scr = require("repouso_screen")
local function tap(action, page, pages_on)
    local went, ran
    local scr = setmetatable({ plugin = { diag = {}, getSetting = function(_, k)
        if k == "panel_pages" then return pages_on end
        return true
    end, runAction = function(_, a) ran = a end }, mode = "standby", page = page }, { __index = Scr })
    scr.hitAt = function() return action end
    scr.sincePopup = function() return nil end
    scr.goPage = function(_, p) went = p end
    pcall(scr.onTapClose, scr, nil, { pos = { x = 5, y = 5 } })
    return went, ran
end
T.eq(tap({ week = true }, "today", true), "week", "a agenda leva à Semana")
T.eq(tap({ tasks = true }, "today", true), "tasks", "a linha das tarefas, às Tarefas")
T.eq(tap({ week = true }, "today", false), nil, "sem as abas: a janela de sempre")
T.eq(tap({ week = true }, "week", true), nil, "na própria Semana: a janela com tudo")
T.eq(tap({ event = {} }, "today", true), nil, "um compromisso abre os detalhes")

T.suite("7.24: a nota não repete o título")
local Font = require("ui/font")
local f = { rf = Font:getFace("cfont", 18), hf = Font:getFace("cfont", 18), sf = Font:getFace("cfont", 14),
    af = Font:getFace("cfont", 16) }
local function note(blocks, name)
    return texts((V.noteViewport({ rel = name .. ".md", name = name, mtime = name .. #blocks, blocks = blocks }, 528, 400, f, true)))
end
T.eq(count(note({ { text = "Horta", heading = true }, { text = "Regar" } }, "Horta"), "Horta"), 0, "título igual ao nome: não")
T.eq(count(note({ { text = "24/12/2026", heading = true }, { text = "Regar" } }, "2026-12-24"), "24/12/2026"), 0, "a data também")
T.eq(count(note({ { text = "Outro", heading = true }, { text = "Regar" } }, "Quintal"), "Outro"), 1, "título diferente: fica")
T.eq(count(note({ { text = "Sala", heading = true } }, "Sala"), "Sala"), 1, "só o título: fica")

T.suite("7.24: nota do dia")
local root = TESTDIR .. "/v7240paginas"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/notas'")
local old_dir, old_vault = plug:getSetting("ics_dir"), plug:getSetting("obsidian_vault")
plug:setSetting("ics_dir", root); plug:setSetting("obsidian_vault", nil)
local VN = require("repouso_vaultnotes")
VN._local_made = nil
local dn = { path = VN.localDir(plug) .. "/2026-12-24.md", name = "2026-12-24", open = { "Regar" }, done = 0, is_local = true }
T.eq((Plugins.lineAction(plug, { daily = dn })).note, "2026-12-24.md", "só a nota do dia: a linha abre a nota")
T.ok(Plugins.lineAction(plug, { daily = dn, saved = 2 }).plugins, "com mais coisas: a janela")
T.ok(Plugins.lineAction(plug, { daily = { path = "/outro/x.md", open = { "a" }, done = 0 } }).plugins, "nota de outra pasta: a janela")
local P = require("repouso_popup")
local opened = 0
local okp, items = pcall(Panels.pluginItems, 400, { bg = 0, text = 1, muted = 1, line = 1 },
    { daily = dn, any = true }, false, nil, nil, function() opened = opened + 1 end)
T.ok(okp, "a janela monta: " .. tostring(not okp and items or ""))
local pt = ""
for _, w in ipairs(okp and items or {}) do
    pt = pt .. "|" .. texts(w.widget or w)
    if w.tap_callback then w.tap_callback() end
end
T.eq(opened, 1, "a tarefa abre a nota do dia")
T.ok(pt:find("24/12/2026", 1, true) and not pt:find("feita", 1, true), "a data como se lê, sem '0 feita(s)'")

T.suite("7.24: um dia: tarefas em TAREFAS")
local real_between, real_day, real_show = plug.eventsBetween, Panels.dayTasks, UIManager.show
plug.eventsBetween = function() return { event("Reunião", 14), task(1, "Pagar", 18), task(2, "Regar") } end
Panels.dayTasks = function() return { { title = "Ler", order = 9 } } end
local shown
UIManager.show = function(_, w) shown = w end
Panels.showDay(plug, D0)
plug.eventsBetween, Panels.dayTasks, UIManager.show = real_between, real_day, real_show
T.eq(shown and shown.subtitle, "1 evento · 3 tarefas", "as tarefas não contam como eventos")
local dt = {}
for _, p in ipairs(shown.pages) do dt[#dt + 1] = texts(p) end
dt = table.concat(dt, "|")
T.ok(dt:find("18:00  Pagar", 1, true) and dt:find("□  Regar", 1, true) and dt:find("□  Ler", 1, true), "todas embaixo de TAREFAS")

T.suite("7.24: Notícias sem grupos")
local real_set = plug:getSetting("news_groups")
plug:setSetting("news_groups", nil)
local function newsCtx()
    local c = { news_items = nil }
    plug:pageData(c, "news", now)
    return c
end
T.ok((newsCtx().news_hint or ""):find("feeds.txt", 1, true) and newsCtx().news_action[2] == "news_feed", "sem feeds: diz onde pôr, com o botão (7.30)")
local ff = assert(io.open(root .. "/feeds.txt", "w"))
ff:write("# Cidade\nJornal | https://exemplo.invalid/a.xml\n"); ff:close()
local nc = newsCtx()
T.eq(nc.news_action and nc.news_action[2], "news_groups", "com feeds: o botão dos grupos")
local opened_groups = 0
local real_groups = Panels.showNewsGroups
Panels.showNewsGroups = function() opened_groups = opened_groups + 1 end
plug:runSetup("news_groups")
Panels.showNewsGroups = real_groups
T.eq(opened_groups, 1, "e ele abre os grupos")
plug:setSetting("news_groups", { "Cidade" })
nc = newsCtx()
T.ok(nc.news_action and nc.news_action[2].news_refresh, "grupos escolhidos, nada baixado: Atualizar")
plug:setSetting("news_groups", real_set); plug:setSetting("ics_dir", old_dir); plug:setSetting("obsidian_vault", old_vault)

T.suite("7.24: Clima: os dias antes do gráfico")
local W = require("repouso_weather")
local real_load, real_content = W.load, Panels.weatherContent
W.load = function() return { fetched_at = now } end
Panels.weatherContent = function()
    local g = {}
    for i, n in ipairs({ "agora", "grafico", "espaco", "traco", "dias", "sexta" }) do
        g[i] = { text = n, getSize = function() return { w = 10, h = 10 } end }
    end
    g.graph_at, g.days_at = 2, 5
    return g
end
local got
local real_pag = P.paginate
P.paginate = function(c) got = {}; for _, x in ipairs(c) do got[#got + 1] = x.text end return { {} } end
UIManager.show = function() end
pcall(Panels.showWeather, plug)
W.load, Panels.weatherContent, P.paginate, UIManager.show = real_load, real_content, real_pag, real_show
T.eq(table.concat(got or {}, "|"), "agora|dias|sexta|espaco|traco|grafico", "a ordem")
