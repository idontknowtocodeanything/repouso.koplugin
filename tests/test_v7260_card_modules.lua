-- 7.26: Bookshelf cards show and open the same as the 7.25 panel.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local Font = require("ui/font")
local I18n = require("repouso_i18n")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
Dashboard.current = plug
I18n.setLanguage("pt")
local base = TESTDIR .. "/cartoes726"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/.cache' '" .. base .. "/notas'")
plug.icsDir = function() return base end
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
local D, Shelf = require("repouso_cards_data"), require("repouso_bookshelf")
local MW, Panels, RSS = require("repouso_mindwtr"), require("repouso_panels"), require("repouso_rss")
local Store, View = require("repouso_calendarstore"), require("repouso_view")

-- Tuesday, 22/12/2026, 10:00: the test day, far from midnight
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h or 0, min = m or 0 } end
local now = at(22, 10)
local real_time = os.time
local function clock(t) os.time = function(x) if x then return real_time(x) end return t end end -- luacheck: ignore
clock(now)

local events, tasks, src, asked = {}, {}, "mindwtr", nil
Store.upcoming = function(_, _, days) asked = days; return { unpack(events) } end
plug.calendarUrls = function() return { "x" }, {} end
plug.sectionEnabled = function() return true end
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return src end
MW.load = function() return tasks, now end
plug:setSetting("show_holidays", true); plug:setSetting("mindwtr_in_agenda", true)
local E = { rows = 9, cols = 40, level = "list" }
local LOW = { rows = 3, cols = 40, level = "list" }
local function reset() D.reset(); Shelf._reset() end
local function ctx(cfg) return { config = { get = function(_, k) return (cfg or {})[k] end } } end
local function model(k, cfg, env) reset(); return D[k].model(plug, ctx(cfg), env or E, now) end
--- The lines of a layout: "HOJE: 09:00 Reunião; …".
local function lines(m)
    local out = {}
    for _, s in ipairs(m.sections) do
        for _, r in ipairs(s.rows) do out[#out + 1] = (r.lead or "") .. " " .. r.text .. (r.note and " (" .. r.note .. ")" or "") end
    end
    return table.concat(out, "; ")
end

---------------------------------------------------------------------------
T.suite("7.26: Agenda: o mesmo da página Semana")
events = {
    { start = at(20), finish = at(24), all_day = true, summary = "Congresso", calendar = "Trabalho" },
    { start = at(22), finish = at(23), all_day = true, summary = "Aniversário" },
    { start = at(22, 8), finish = at(22, 9), summary = "Já acabou" },
    { start = at(22, 9), finish = at(22, 11), summary = "Reunião", calendar = "Trabalho" },
    { start = at(22, 15), finish = at(22, 16), summary = "Dentista" },
    { start = at(23, 9), finish = at(23, 10), summary = "Aula" },
}
tasks = { { title = "Relatório", due = "2026-12-22", status = "next" }, { title = "Pagar o aluguel", due = "2026-12-23", status = "next" },
    { title = "Atrasada", due = "2026-12-20", status = "next" } }
local m = model("agenda", nil)
T.eq(#m.sections, 2, "um grupo por dia")
T.eq(m.sections[1].label .. "/" .. m.sections[2].label, "HOJE/AMANHÃ", "o congresso que já começou é de hoje")
T.eq(lines(m), "Agora Reunião; 15:00 Dentista; Dia todo Congresso; Dia todo Aniversário; Prazo Relatório; 09:00 Aula; Prazo Pagar o aluguel",
    "com hora primeiro, depois os de dia todo e os prazos; a que acabou não aparece")
m = model("agenda", nil, LOW)
T.ok(lines(m):find("Amanhã 09:00 Aula; Amanhã Prazo Pagar", 1, true) ~= nil, "sem os grupos: o dia vai junto")
T.eq(m.big .. "|" .. m.word, "Agora|Reunião", "na célula mínima, o que está acontecendo")
T.eq(m.line[2], "15:00 Dentista", "na linha, o seguinte com hora")
m = model("agenda", { details = true })
T.ok(lines(m):find("Agora Reunião (até 11:00 · Trabalho)", 1, true) ~= nil, "Detalhes: até quando")
T.ok(lines(m):find("Prazo Relatório (Tarefa)", 1, true) ~= nil, "e de onde vem")
events = { { start = at(24, 9), finish = at(24, 10), summary = "Feira" } }
tasks = {}
m = model("agenda", { days = 7 })
T.ok(lines(m):find("Natal", 1, true) ~= nil, "os feriados também")
T.ok(not lines(model("agenda", { days = 2 })):find("Natal", 1, true), "só nos dias do cartão")
plug:setSetting("show_holidays", false)
T.ok(not lines(model("agenda", { days = 7 })):find("Natal", 1, true), "feriados desligados no painel: também aqui")
plug:setSetting("show_holidays", true)
tasks = { { title = "Relatório", due = "2026-12-22", status = "next" } }
plug:setSetting("mindwtr_in_agenda", false)
T.ok(not lines(model("agenda")):find("Relatório", 1, true), "tarefas fora da agenda no painel: também aqui")
plug:setSetting("mindwtr_in_agenda", true)
-- the same task in the synced calendar and in the list: only once
events = { { start = at(22), finish = at(23), all_day = true, summary = "Relatório" } }
T.eq(select(2, lines(model("agenda")):gsub("Relatório", "")), 1, "tarefa sincronizada com o calendário: sem repetir")
-- the same names as the Calendar window, in the three languages
for _, l in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(l)
    events = { { start = at(22), finish = at(23), all_day = true, summary = "X" } }
    local ls = lines(model("agenda"))
    T.ok(ls:find(View.dayWord(events[1]) .. " X", 1, true) and ls:find(View.dayWord({ all_day = true, is_task = true }) .. " Relat", 1, true),
        l .. ": as palavras do painel")
end
I18n.setLanguage("pt")
local function sig(k) reset(); return D.signature(plug, k) end
local a = sig("agenda")
tasks[1].due = "2026-12-23"
T.ok(sig("agenda") ~= a, "o prazo mudou no painel: o cartão sabe")
events = { { start = at(22, 9, 30), finish = at(22, 11), summary = "Reunião" } }
clock(at(22, 9, 20)); a = sig("agenda"); clock(now)
T.ok(sig("agenda") ~= a, "começou: vira \"Agora\"")

---------------------------------------------------------------------------
T.suite("7.26: Repouso: o dia como em Hoje")
events = {
    { start = at(21), finish = at(24), all_day = true, summary = "Congresso" },
    { start = at(22, 9), finish = at(22, 11), summary = "Reunião" },
    { start = at(22, 15), finish = at(22, 16), summary = "Dentista" },
}
tasks = { { title = "Relatório", due = "2026-12-22", status = "next" } }
m = model("today")
T.eq(lines(m), "Agora Reunião; 15:00 Dentista; Dia todo Congresso; 1.   Relatório",
    "com hora primeiro; o de vários dias é de hoje (saía \"Amanhã\"); a tarefa só em TAREFAS")
T.eq(asked, 0, "só o dia de hoje (7.32: nenhum dia à frente)")
plug:setSetting("panel_task_groups_hidden", { today = true })
T.ok(not lines(model("today")):find("Relatório", 1, true) and lines(model("tasks")):find("Relatório", 1, true),
    "grupo escondido na página Hoje: também neste cartão; o de Tarefas mostra tudo")
plug:setSetting("panel_task_groups_hidden", nil)
T.eq(Shelf.summary(plug, now).events.total, 3, "a conta certa para o +N")
clock(at(25, 10)); now = at(25, 10); events = {}
T.ok(lines(model("today")):find("Dia todo Natal", 1, true) ~= nil, "no feriado, o feriado")
now = at(22, 10); clock(now)

---------------------------------------------------------------------------
T.suite("7.26: Tarefas: o prazo e a conclusão do painel")
tasks = { { title = "Ligar", due = "2026-12-22T14:00", status = "next" }, { title = "Velha", due = "2026-12-20", status = "next" },
    { title = "Depois", due = "2026-12-30", status = "next" } }
local ls = lines(model("tasks"))
T.ok(ls:find("Ligar (hoje 14:00)", 1, true) ~= nil, "a hora também: " .. ls)
T.ok(ls:find("Velha (atrasada · 20/12)", 1, true) ~= nil, "atrasada, uma vez só")
T.ok(ls:find("Depois (30/12)", 1, true) ~= nil, "dd/mm")
I18n.setLanguage("en")
T.ok(lines(model("tasks")):find("Velha (overdue · 20/12)", 1, true) ~= nil, "em inglês")
I18n.setLanguage("pt")
local calls = {}
plug.openTasks = function() calls[#calls + 1] = "tarefas" end
D.tasks.tap(plug, ctx({ tap = "window" }))
T.eq(calls[1], "tarefas", "a janela das tarefas é a da fonte escolhida")

---------------------------------------------------------------------------
T.suite("7.26: Notícias")
T.eq(RSS.ago(now - 7200, now) .. "|" .. RSS.ago(now - 300, now) .. "|" .. RSS.ago(now - 90000, now) .. "|" .. RSS.ago(at(18), now),
    "há 2 h|há 5 min|ontem|18/12", "em português")
I18n.setLanguage("en")
T.eq(RSS.ago(now - 7200, now) .. "|" .. RSS.ago(now - 90000, now), "2 h ago|yesterday", "em inglês, em todas as telas")
Panels.newsShown = function() return { items = { { title = "Story", feed = "Feed", time = now - 7200 } } } end
T.eq(lines(model("news")), " Story (Feed · 2 h ago)", "e no cartão")
I18n.setLanguage("es"); T.eq(RSS.ago(now - 7200, now), "hace 2 h", "em espanhol"); I18n.setLanguage("pt")
local list = {}
for i = 1, 3 do list[i] = { title = "N" .. i, feed = "F", group = "G", key = "k" .. i, time = now } end
RSS.load = function() return { fetched_at = 1, items = list } end
a = sig("news"); T.eq(sig("news"), a, "igual sem mudança")
list[3] = nil
T.ok(sig("news") ~= a, "o prazo ou o limite por feed tirou uma: o cartão sabe")

---------------------------------------------------------------------------
T.suite("7.26: Contagem regressiva")
plug:setSetting("countdown_list", { { date = "2026-12-23", title = "Viagem" }, { date = "2026-12-22", title = "Prova" }, { date = "2026-12-30", title = "Férias" } })
m = model("dates")
T.eq(m.value .. "|" .. lines(m), "Hoje|Amanhã Viagem (23/12); 8 dias Férias (30/12)", "\"Amanhã\", como no painel")
plug:setSetting("countdown_list", nil)
T.ok(model("dates").empty:find("Contagem regressiva (Repouso › Avançado › Calendário)", 1, true) ~= nil, "vazio: o caminho certo no menu")
for l, w in pairs({ en = "No dates", es = "Ninguna fecha" }) do
    I18n.setLanguage(l); T.ok(model("dates").empty:find(w, 1, true) == 1, l .. ": traduzido")
end
I18n.setLanguage("pt")

-- the highlight in the wide cell: from the top, like "DEPOIS", and with whatever text size fits
local C0 = require("repouso_cards")
local SPEC_D = assert(loadfile("bookshelf_modules/repouso_dates.lua"))("bookshelf_modules")
local env0 = C0.env
local sizes
C0.env = function(c)
    local e = env0(c)
    local text0 = e.text
    e.text = function(t, size, ...)
        if size == 26 then sizes[#sizes + 1] = { t = t, s = e.s } end
        return text0(t, size, ...)
    end
    return e
end
local function wide(days)
    sizes = {}
    plug:setSetting("countdown_list", { { date = os.date("%Y-%m-%d", at(22 + days, 12)), title = "Viagem" },
        { date = os.date("%Y-%m-%d", at(30 + days, 12)), title = "Férias" } })
    reset()
    local g = SPEC_D.render({ width = 540, height = 234, scale = 100, spread = true, config = { get = function(_, _, d) return d end } })
    return g, sizes[#sizes]
end
for _, l in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(l)
    for _, days in ipairs({ 0, 1, 8, 120 }) do
        local g, v = wide(days)
        local row = g[1][1] -- the line on both sides
        T.ok(row.align == "top" and row[1].dimen.h == row[1][1]:getSize().h, l .. " " .. days .. ": os dois lados começam no alto")
        T.ok(g:getSize().h <= 234 and g:getSize().w <= 540 and row[1][1]:getSize().w <= row[1].dimen.w, l .. " " .. days .. ": cabe")
        T.ok(v.s >= 150, l .. " " .. days .. ": letra grande (" .. v.t .. " " .. v.s .. ")")
    end
end
C0.env = env0
I18n.setLanguage("pt")
plug:setSetting("countdown_list", nil)

---------------------------------------------------------------------------
T.suite("7.26: Nota fixada: o título como em Notas")
local function pin(name, text)
    local f = io.open(base .. "/notas/" .. name .. ".md", "wb"); f:write(text); f:close()
    require("repouso_vaultnotes").scope = function() return { dir = base .. "/notas", note = name .. ".md" } end
    return model("pin")
end
m = pin("2026-12-24 Ceia", "# 24/12/2026 Ceia\n- [ ] Pão\n")
T.eq(m.kicker .. "|" .. m.line[1], "24/12/2026 Ceia|24/12/2026 Ceia", "a data como se lê")
T.eq(#m.sections[1].rows, 1, "o título não se repete no texto")
m = pin("Compras", "---\ncriada: 2026-12-01\norigem: Kindle\ntags: [repouso]\n---\n\n# Compras\nCafé\n")
T.eq(#m.sections[1].rows .. m.sections[1].rows[1].text, "1Café", "nota antiga: sem as linhas técnicas")

---------------------------------------------------------------------------
T.suite("7.26: Atalhos: Jogos")
local dlg
local show, close = UIManager.show, UIManager.close
UIManager.show = function(_, w) dlg = w end
UIManager.close = function() end
local cfg = {}
local C = { config = { get = function(_, k) return cfg[k] end, set = function(_, k, v) cfg[k] = v end, delete = function(_, k) cfg[k] = nil end } }
local SPEC = assert(loadfile("bookshelf_modules/repouso_shortcuts.lua"))("bookshelf_modules")
local function regions()
    local ids = {}
    SPEC.render({ width = 420, height = 240, scale = 100, config = C.config, set_tap_regions = function(r) for i, x in ipairs(r) do ids[i] = x.id end end })
    return table.concat(ids, " ")
end
T.eq(regions(), "panel note task stand", "quem já pôs o cartão: os mesmos quatro")
SPEC.show_settings(C)
local row
for _, b in ipairs(dlg.buttons) do if b[1].text:find("^Jogos:") then row = b[1] end end
T.ok(row and row.text:find("não", 1, true), "desligado de início")
row.callback()
T.eq(regions(), "panel note task stand games", "ligado: mais um")
UIManager.show, UIManager.close = show, close
plug.openGames = function() calls[#calls + 1] = "jogos" end
D.shortcuts.tap(plug, { tapped_region = "games" })
T.eq(calls[#calls], "jogos", "abre a tela dos jogos")
T.ok(io.open("icons/jogo_outros.svg", "rb") ~= nil, "com desenho")

os.time = real_time -- luacheck: ignore
package.loaded["lib/bookshelf_module_kit"] = nil
os.execute("rm -rf '" .. base .. "'")
