-- 7.26: a página Hoje: o primeiro dia no rótulo da agenda, a tarefa que já passou não
-- esconde o próximo compromisso, a linha da tarefa com o nome inteiro e o compromisso
-- uma vez só (o espaço que sobra vai para as linhas de tocar).
local T = require("testlib")
local S = require("stubs")
local V, I18n = require("repouso_view"), require("repouso_i18n")
local M = require("repouso_mindwtr")
I18n.setLanguage("pt")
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
    return "|" .. table.concat(t, "|") .. "|"
end
local function has(w, s) return texts(w):find(s, 1, true) ~= nil end
local function event(title, h, len)
    return { summary = title, start = D0 + h * 3600, finish = D0 + (h + (len or 1)) * 3600 }
end
local function task(n, title, h)
    local at = h and D0 + h * 3600 or D0
    return { summary = title, is_task = true, task = { order = n, title = title }, start = at,
        finish = h and at or at + 86400, all_day = not h }
end
local function agenda(events, h, extra)
    local c = { mode = "standby", now = now, events = events, days_ahead = 7 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return V._buildAgenda(c, 528, h or 300)
end
V.build({ mode = "standby", now = now, events = {}, books = {} }) -- resolve as letras

T.suite("7.26: o primeiro dia no rótulo da agenda")
for _, x in ipairs({ { "pt", "AGENDA · HOJE", "|Hoje|", "Amanhã" }, { "en", "AGENDA · TODAY", "|Today|", "Tomorrow" },
    { "es", "AGENDA · HOY", "|Hoy|", "Mañana" } }) do
    I18n.setLanguage(x[1])
    for _, mode in ipairs({ "standby", "screensaver" }) do
        local g = agenda({ event("Reunião", 14), event("Feira", 33) }, 300, { mode = mode })
        T.ok(has(g, x[2]) and not has(g, x[3]), x[1] .. ", " .. mode .. ": numa linha só")
        T.ok(has(g, "|" .. x[4] .. "|"), "o dia seguinte tem a linha dele")
        local s = V._buildSheetTemplate({ mode = mode, now = now, events = { event("Reunião", 14) } }, 528, 600)
        T.ok(has(s, x[2]) and not has(s, x[3]), x[1] .. ", " .. mode .. ": Em faixas também")
    end
end
I18n.setLanguage("pt")
T.ok(has(agenda({ event("Feira", 33) }), "AGENDA · AMANHÃ"), "nada hoje: o primeiro dia que houver")

T.suite("7.26: a tarefa que já passou não esconde o próximo compromisso")
local past, meet, fair = task(1, "Pagar a conta", 8), event("Reunião", 14), event("Feira", 33)
local function one(events, extra) return agenda(events, 60, extra) end -- só cabe uma linha
for _, mode in ipairs({ "standby", "screensaver" }) do
    local m = { mode = mode }
    local g = one({ past, meet }, m)
    T.ok(has(g, "Reunião") and not has(g, "Pagar"), mode .. ": a reunião de hoje aparece")
    g = one({ past, fair }, m)
    T.ok(has(g, "Feira") and has(g, "AMANHÃ"), mode .. ": a de amanhã também")
    T.ok(has(one({ past }, m), "Pagar"), mode .. ": sem nada por vir, a tarefa fica")
    g = one({ past, task(2, "Regar") }, m)
    T.ok(has(g, "Pagar"), mode .. ": só tarefas sem hora depois: fica")
    g = one({ past, { summary = "Natal", start = D0 + 86400, finish = D0 + 2 * 86400, all_day = true, is_holiday = true } }, m)
    T.ok(has(g, "Pagar"), mode .. ": um feriado não é compromisso")
    g = one({ event("Aula", 9.5), past, meet }, m)
    T.ok(has(g, "Agora") and has(g, "Aula"), mode .. ": o que está acontecendo continua no lugar")
end
local g3 = agenda({ past, meet, fair })
T.ok(has(g3, "Reunião") and has(g3, "Feira") and not has(g3, "Pagar") and not has(g3, "+ 1 evento"), "com espaço: nem linha nem conta para a que passou")
T.ok(has(one({ task(1, "Agora mesmo", 10), meet }), "Agora mesmo"), "a tarefa desta hora ainda aparece")
local due = M.dueEvents({ { title = "Pagar a conta", status = "next", due = "2026-12-24T08:00" } }, D0, D0 + 7 * 86400, now)
T.ok(#due == 1 and has(one(M.mergeEvents({ meet }, due)), "Reunião"), "com a tarefa como o Mindwtr a guarda")
local wk = V.build({ mode = "standby", now = now, pages = V.PAGES, page = "week", events = { past, meet }, books = {} })
T.ok(has(wk, "Pagar a conta") and has(wk, "Reunião"), "em Semana ela continua")

T.suite("7.26: a linha da tarefa: com o próximo passo, ou só o nome inteiro")
local it = { title = "Devolver os livros da biblioteca", order = 7 }
local function clock(width, extra)
    local c = { mode = "standby", now = now, events = {}, tasks_line = "4 tarefas para hoje", checklist_task = it,
        checklist_line = it.title .. " 1/3 (+1 lista): Conferir a multa · Levar o cartão",
        checklist_short = it.title .. " 1/3: Conferir a multa · Levar o cartão",
        checklist_step = it.title .. " 1/3: Conferir a multa" }
    for k, v in pairs(extra or {}) do c[k] = v end
    return V._buildClock(c, width, nil, "left", 0.031)
end
local function widthOf(s)
    local w
    each(clock(5000, { checklist_line = s }), function(x) if x.text == s then w = x:getSize().w end end)
    return w
end
local lw, sw, tw = widthOf(it.title .. " 1/3 (+1 lista): Conferir a multa · Levar o cartão"),
    widthOf(it.title .. " 1/3: Conferir a multa · Levar o cartão"), widthOf(it.title .. " 1/3: Conferir a multa")
T.ok(has(clock(lw), "(+1 lista): Conferir a multa · Levar o cartão|"), "cabe tudo: a linha inteira")
T.ok(has(clock(lw - 1), "biblioteca 1/3: Conferir a multa · Levar o cartão|"), "depois, sem o +N")
T.ok(has(clock(sw - 1), "biblioteca 1/3: Conferir a multa|"), "depois, só o próximo passo")
T.ok(has(clock(tw - 1), "|" .. it.title .. "|") and not has(clock(tw - 1), "1/3"), "não cabem os dois: só o nome")
each(clock(120), function(x)
    if x.text == it.title then T.eq(x.max_width, 120, "coluna muito estreita: o nome na largura toda") end
end)

T.suite("7.26: o compromisso uma vez só, e as linhas de tocar mais altas")
local Agenda = require("repouso_extras").Agenda
local dentist, all_day = event("Dentista", 17), { summary = "Feirão", start = D0, finish = D0 + 86400, all_day = true }
local _, ev1 = Agenda.todayLine({ all_day, meet, dentist }, now)
T.ok(ev1 == meet, "a linha sabe de que compromisso fala")
T.ok(select(2, Agenda.todayLine({ event("Aula", 9.5) }, now)).summary == "Aula", "o que está acontecendo")
T.ok(select(2, Agenda.todayLine({ all_day }, now)) == all_day, "só o de dia todo")
local function hoje(events, extra)
    local line, ev = Agenda.todayLine(events, now)
    local c = { mode = "standby", now = now, pages = V.PAGES, page = "today", events = events, books = {}, show_agenda = true,
        today_line = line, today_event = ev, tasks_line = "4 tarefas para hoje", checklist_task = it,
        checklist_line = it.title, plugins_line = "Nota do dia: 1 tarefa", week_strip = V.weekStrip(events, now) }
    for k, v in pairs(extra or {}) do c[k] = v end
    return V.build(c), c
end
-- as linhas sob a data: a menor altura e o fim da última
local function tapRows(v)
    local least, sum = 999, 0
    for _, h in ipairs(v.repouso_hits) do
        local a = h.action
        if a.tasks or a.task or a.plugins or a.week and h[1][1] and h[1][1].align == "top" then
            least, sum = math.min(least, h:getSize().h), sum + h:getSize().h
        end
    end
    return least, sum
end
local LINE = "eventos hoje"
local function fits(v)
    local col, h = v[1][1], 0
    for _, w in ipairs(col[1]) do h = h + w:getSize().h end
    return h <= col.dimen.h
end
local days = { days = {}, total = 8400, best = 2100 }
for i = 1, 7 do days.days[i] = { day = D0 + (i - 7) * 86400, secs = i * 300 } end
local MODELS = {
    ["Com capas"] = { show_books = true, show_covers = true, reading_cards = { today = 600, avg = 900, streak = 3 },
        reading_week = days, current_book = { file = "/l/0", title = "A casa do rio", percent = 0.4 },
        books = { { file = "/l/1", title = "Cartas do inverno" } } },
    ["Livro"] = { show_books = true, section_order = "books", books = { { file = "/l/1", title = "Cartas do inverno" } } },
    ["Compromisso"] = { task_focus = { focus = { { title = "Ler", order = 1 } }, today = {}, next = {} } },
}
for name, extra in pairs(MODELS) do
    for _, size in ipairs({ { 600, 800 }, { 800, 600 } }) do
        for _, scale in ipairs({ 1, 1.1 }) do
            for _, wx in ipairs({ true, false }) do
                S.screen_w, S.screen_h = size[1], size[2]
                extra.show_weather, extra.font_scale = wx, scale
                local tag = name .. " " .. size[1] .. "x" .. size[2] .. " letra " .. scale .. (wx and " com clima" or "")
                local v = hoje({ meet, dentist }, extra)
                T.ok(has(v, "Reunião") and not has(v, LINE), tag .. ": uma vez só")
                T.ok(fits(v), tag .. ": cabe na tela")
                T.ok(not v.repouso_marks.today, tag .. ": sem faixa morta (o relógio atualiza só a parte dele)")
            end
        end
    end
end
S.screen_w, S.screen_h = nil, nil
local v0 = hoje({ meet, dentist }, { today_event = false, show_agenda = false })
T.ok(has(v0, LINE), "agenda escondida: a linha fica")
local before, s0 = tapRows(v0)
local after, s1 = tapRows((hoje({ meet, dentist })))
T.ok(before >= require("repouso_style").px(48) and after >= before, "as linhas de tocar têm 48 px ou mais, 7.31 (" .. before .. ", " .. after .. ")")
T.ok(has(hoje({ meet }, { events = {} }), "Reunião"), "agenda vazia: a linha fica")
T.ok(has(hoje({ meet, dentist }, { max_events = 1, events = { all_day, meet, dentist } }), LINE),
    "a agenda só mostrou outro: a linha fica")
T.ok(not has(hoje({ meet, dentist }, { mode = "screensaver" }), LINE), "7.28: na tela de descanso também, uma vez só")
local none = hoje({ meet, dentist }, { tasks_line = false, checklist_line = false, plugins_line = false })
T.ok(not has(none, LINE) and fits(none), "sem outras linhas também")
-- mais linhas na agenda não trocam as capas pequenas por uma lista
local lists, seen, evs = 0, 0, {}
for n = 1, 6 do evs[n] = event("Encontro " .. n, 11 + n) end
for h = 780, 860, 4 do
    S.screen_h = h
    local v = hoje(evs, { tasks_line = false, checklist_line = false, week_strip = false, show_books = true, show_covers = true,
        section_order = "books", reading_cards = { today = 600 }, reading_week = days,
        current_book = { file = "/l/0", title = "A casa do rio", author_text = "Marina Teles", percent = 0.4 },
        books = { { file = "/l/1", title = "Cartas do inverno", author_text = "José Pardo" } } })
    if has(v, "SUA LEITURA") then
        seen = seen + 1
        if has(v, "PRÓXIMAS LEITURAS") or not fits(v) or not has(v, "Encontro 1") then lists = lists + 1 end
    end
end
S.screen_h = nil
T.ok(seen > 10 and lists == 0, "as capas ficam, com ao menos um compromisso (" .. lists .. " de " .. seen .. " sem)")

T.suite("7.26: na tela de descanso: todos os modelos, em pé e deitado, sem disco nem rede")
local opened, real_open, real_popen = 0, io.open, io.popen
io.open = function(...) opened = opened + 1; return real_open(...) end -- luacheck: ignore
io.popen = function(...) opened = opened + 1; return real_popen(...) end -- luacheck: ignore
for _, tpl in ipairs({ "full", "reading", "minimal", "cover", "quote", "sheet", "month", "handnote" }) do
    for _, size in ipairs({ { 600, 800 }, { 800, 600 } }) do
        for _, scale in ipairs({ 1, 1.1 }) do
            S.screen_w, S.screen_h = size[1], size[2]
            local tag = tpl .. " " .. size[1] .. "x" .. size[2] .. " letra " .. scale
            local ok, v = pcall(hoje, { past, meet, dentist, task(2, "Regar") }, { mode = "screensaver", template = tpl, font_scale = scale,
                dark = scale > 1, lock_hint = "Bloqueado às 10:00", locked_clock = "lock", show_books = true, show_covers = true,
                show_weather = true, current_book = { file = "/l/0", title = "A casa do rio", percent = 0.4 },
                agenda_focus = tpl == "minimal", books = { { file = "/l/1", title = "Cartas do inverno" } } })
            T.ok(ok, tag .. ": monta")
            if ok and (tpl == "full" or tpl == "sheet") then
                T.ok(has(v, "AGENDA · HOJE") and has(v, "Reunião") and not has(v, "Pagar a conta"), tag .. ": a reunião, com o dia no rótulo")
                T.ok(tpl ~= "full" or fits(v), tag .. ": cabe na tela")
            end
        end
    end
end
io.open, io.popen = real_open, real_popen -- luacheck: ignore
S.screen_w, S.screen_h = nil, nil
T.eq(opened, 0, "nenhum arquivo aberto ao montar")

T.suite("7.26: a data nunca cortada e as mesmas palavras em todas as telas")
for _, x in ipairs({ { "pt", "quinta-feira, 24 de dezembro", "qui, 24 de dezembro", "Prazo", "Dia todo" },
    { "en", "Thursday, December 24", "Thu, December 24", "Due", "All day" },
    { "es", "jueves, 24 de diciembre", "jue, 24 de diciembre", "Plazo", "Todo el día" } }) do
    I18n.setLanguage(x[1])
    local function date(width) return V._buildClock({ mode = "standby", now = now, events = {} }, width, nil, "left", 0.031) end
    local w
    each(date(5000), function(y) if y.text == x[2] then w = y:getSize().w end end)
    T.ok(w and has(date(w), "|" .. x[2] .. "|"), x[1] .. ": cabe: por extenso")
    T.ok(has(date(w - 1), "|" .. x[3] .. "|"), x[1] .. ": não cabe: o dia curto")
    local s = V._buildSheetTemplate({ mode = "standby", now = now, events = { task(1, "Regar"), all_day } }, 528, 600)
    T.ok(has(s, "|" .. x[4] .. "|") and has(s, "|" .. x[5] .. "|"), x[1] .. ": Em faixas: " .. x[4] .. ", " .. x[5])
end
I18n.setLanguage("pt")
