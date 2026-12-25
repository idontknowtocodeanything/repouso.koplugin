-- 7.5.4/7.5.5: "Por vir · próximos 7 dias", as in Mindwtr's Focus screen:
-- next actions starting after today and up to the 7th following day.
local T = require("testlib")
local S = require("stubs")
local Mindwtr = require("repouso_mindwtr")
local Panels = require("repouso_panels")
local Dashboard = require("main")

T.suite("7.5.5: por vir (regra do Mindwtr)")
local now = os.date("*t"); now = os.time{ year = now.year, month = now.month, day = now.day, hour = 10 } -- the window uses today's date
local function d(n, h) return os.date("%Y-%m-%d", now + n * 86400) .. (h and ("T" .. h) or "") end
local tasks = {
    { title = "Beta começa amanhã", start = d(1, "14:00"), due = d(1, "16:00"), status = "next", project = "Projeto X" },
    { title = "Alfa começa amanhã", start = d(1, "14:00"), status = "next" },
    { title = "Começa hoje", start = d(0, "18:00"), status = "next" },
    { title = "Começa no 7º dia", start = d(7), status = "next" },
    { title = "Começa longe", start = d(8), status = "next" },
    { title = "Algum dia", start = d(2), status = "someday" },
    { title = "Só prazo", due = d(2), status = "next" },
    { title = "Começa cedo", start = d(1, "08:00"), status = "next" },
}
local list, total = Mindwtr.upcoming(tasks, now, 7)
T.eq(total, 4, "amanhã (3) e o 7º dia")
T.eq(list[1].title, "Começa cedo", "pela hora de início")
T.eq(list[2].title, "Alfa começa amanhã", "mesmo início: pelo título")
T.eq(list[3].title, "Beta começa amanhã", "depois Beta")
T.eq(list[4].title, "Começa no 7º dia", "o 7º dia entra")
T.ok(list[3].start_ts and list[3].start_has_time, "guarda o início e se tem hora")
local names = {}
for _, it in ipairs(list) do names[it.title] = true end
T.ok(not names["Começa hoje"] and not names["Começa longe"] and not names["Algum dia"] and not names["Só prazo"],
    "hoje, depois da janela, fora de próximas ações e sem início ficam de fora")
local empty, n0 = Mindwtr.upcoming({}, now, 7)
T.ok(#empty == 0 and n0 == 0, "sem tarefas: vazio")
local sel = Mindwtr.select(tasks, now)
Mindwtr.selectMore(tasks, sel, now)
T.eq(#sel.upcoming, 4, "selectMore traz a seção por vir")
local seen = {}
for _, g in ipairs({ sel.focus, sel.today, sel.next, sel.inbox, sel.later, sel.waiting, sel.someday }) do
    for _, it in ipairs(g) do seen[it.title] = true end
end
T.ok(not seen["Beta começa amanhã"], "por vir não repete em outra seção")

T.suite("7.5.5: detalhes de várias tarefas numa leitura")
do
    local dir = TESTDIR .. "/mw755"
    os.execute("mkdir -p '" .. dir .. "/.cache'")
    local full = {
        { title = "A", status = "next", details = { contexts = "@casa", checklist = { { done = true, title = "x" }, { done = false, title = "y" } } } },
        { title = "B", status = "next" },
    }
    local f = io.open(Mindwtr.detailsPath(dir), "wb"); f:write(Mindwtr.serializeDetails(full, 77)); f:close()
    local sum = Mindwtr.detailsSummary(dir, { 1, 2 }, 77)
    T.eq(sum[1] and sum[1].contexts, "@casa", "contextos")
    T.ok(sum[1] and sum[1].done == 1 and sum[1].total == 2, "lista 1/2")
    T.ok(sum[2] == nil, "sem detalhes: nada")
    T.ok(next(Mindwtr.detailsSummary(dir, { 1 }, 78)) == nil, "outro download: ignora")
end

T.suite("7.5.5: seção na janela Tarefas")
do
    local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
    pcall(function() plug:init() end)
    S.runScheduled()
    local real_load = Mindwtr.load
    Mindwtr.load = function() return tasks, now end
    local function texts(w, acc, seen2)
        acc, seen2 = acc or {}, seen2 or {}
        if type(w) ~= "table" or seen2[w] then return table.concat(acc, "\n") end
        seen2[w] = true
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, ch in ipairs(w) do texts(ch, acc, seen2) end
        return table.concat(acc, "\n")
    end
    plug.mindwtrConfigured, plug.tasksSource = function() return true end, function() return "mindwtr" end
    local tp = Panels.showTasks(plug)
    local all = texts(tp.pages)
    T.ok(all:find("POR VIR · PRÓXIMOS 7 DIAS (", 1, true), "título com a contagem")
    T.ok(all:find("→ Início: ", 1, true), "linha do início")
    T.ok(all:find("Projeto X", 1, true), "projeto no cartão")
    T.ok(not all:find("Próximos 7 dias ·", 1, true), "sem a linha/janela da 7.5.4")
    T.eq(Panels.whenLabel(now + 86400 + 4 * 3600, true, now), "Amanhã · 14:00", "Amanhã · hora")
    T.eq(Panels.whenLabel(now + 86400, false, now), "Amanhã", "sem hora: só o dia")
    Mindwtr.load = real_load
end
