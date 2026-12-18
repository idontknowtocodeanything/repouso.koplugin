-- 7.5.4: tarefas do Mindwtr por vir nos próximos 7 dias, dia a dia.
local T = require("testlib")
local S = require("stubs")
local Mindwtr = require("repouso_mindwtr")
local Panels = require("repouso_panels")
local Dashboard = require("main")

T.suite("7.5.4: por vir, dia a dia")
local now = os.time{ year = 2026, month = 12, day = 18, hour = 10 }
local function d(n, h) return os.date("%Y-%m-%d", now + n * 86400) .. (h and ("T" .. h) or "") end
local tasks = {
    { title = "Hoje tarde", due = d(0, "16:00"), status = "next" },
    { title = "Amanhã", due = d(1), status = "next" },
    { title = "Começa sexta", start = d(3), status = "next" },
    { title = "Fim da janela", due = d(7), status = "next" },
    { title = "Longe", due = d(9), status = "next" },
    { title = "Atrasada", due = d(-2), status = "next" },
    { title = "Sem data", status = "next" },
    { title = "Prazo longe, começa amanhã", due = d(20), start = d(1), status = "next" },
}
local days, total = Mindwtr.upcoming(tasks, now, 7)
T.eq(total, 5, "hoje, amanhã (2), começa sexta e o 7º dia")
T.eq(#days, 4, "quatro dias com algo")
T.eq(days[1].list[1].title, "Hoje tarde", "hoje primeiro")
T.eq(#days[2].list, 2, "amanhã: duas")
T.eq(days[2].list[1].title, "Amanhã", "prazo antes de começo")
T.ok(days[2].list[2].starts, "a que começa vem marcada")
T.eq(days[4].list[1].title, "Fim da janela", "o 7º dia entra")
local names = {}
for _, g in ipairs(days) do for _, it in ipairs(g.list) do names[it.title] = true end end
T.ok(not names["Longe"] and not names["Atrasada"] and not names["Sem data"], "fora da janela, atrasada e sem data ficam de fora")
local empty, n0 = Mindwtr.upcoming({}, now, 7)
T.ok(#empty == 0 and n0 == 0, "sem tarefas: vazio")

T.suite("7.5.4: janela Próximos 7 dias")
do
    local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
    pcall(function() plug:init() end)
    S.runScheduled()
    local real_load = Mindwtr.load
    Mindwtr.load = function() return tasks, now end
    local function texts(w, acc, seen)
        acc, seen = acc or {}, seen or {}
        if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
        seen[w] = true
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, ch in ipairs(w) do texts(ch, acc, seen) end
        return table.concat(acc, "\n")
    end
    local pop = Panels.showUpcoming(plug)
    T.eq(pop.title, "Próximos 7 dias", "abre")
    local all = texts(pop.pages)
    T.ok(all:find("Amanhã", 1, true) and all:find("começa", 1, true), "por dia, com as que começam")
    local tp = Panels.showTasks(plug)
    local row
    local function walk(w, seen)
        if row or type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if w.tap_callback and texts(w):find("Próximos 7 dias", 1, true) then row = w; return end
        for _, ch in ipairs(w) do walk(ch, seen) end
    end
    walk(tp.pages, {})
    T.ok(row ~= nil, "a janela Tarefas tem a linha Próximos 7 dias")
    S.shown = {}
    row.tap_callback()
    T.eq(S.shown[#S.shown] and S.shown[#S.shown].title, "Próximos 7 dias", "o toque abre a visão")
    Mindwtr.load = real_load
end
