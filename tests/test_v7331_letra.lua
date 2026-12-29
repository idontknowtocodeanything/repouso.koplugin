-- 7.33.1: the Bookshelf cards in the start menu and with other letter sizes.
local T = require("testlib")
require("stubs")
local Font = require("ui/font")
local plug = require("main"):new{ ui = { menu = { registerToMainMenu = function() end } } }
require("repouso_i18n").setLanguage("pt")
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
local Cards, Touch, D = require("repouso_cards"), require("repouso_cards_touch"), require("repouso_cards_data")
local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc) end
    return acc
end
--- `model`(E); `c`: what Bookshelf gives (width, height, scale, clamp...).
local function draw(model, c, sym)
    local E
    c.scale = c.scale or 100
    local g = Cards.fill(c, function(e) E = e; e.sym = sym; return Cards.build(e, model(e)) end)
    return table.concat(texts(g), "|"), g, E
end
local function config(t) return { config = { get = function(_, k) return t[k] end } } end
local now = os.time{ year = 2026, month = 12, day = 11, hour = 10, min = 0, sec = 0 }
local Store = require("repouso_calendarstore")
local real, evs = Store.upcoming, {}
plug.calendarUrls = function() return { "x" }, {} end
for _, k in ipairs({ "filterCalendars", "dropSyncedEvents", "withHolidays", "withTaskEvents" }) do plug[k] = function(_, e) return e end end
plug.icsDir = function() return TESTDIR end
Store.upcoming = function() return { unpack(evs) } end
for d, n in ipairs({ 4, 2, 1 }) do
    for i = 1, n do evs[#evs + 1] = { start = now + (d - 1) * 86400 + i * 1800, summary = "Ev" .. #evs + 1 } end
end
local function agenda(cfg) return function(E) D.reset(); return D.agenda.model(plug, config(cfg or {}), E, now) end end
local function tasks(n) return function()
    local r = {}
    for i = 1, n do r[i] = { lead = i .. ".", text = "Tr" .. i, tap = "t:" .. i } end
    return { kicker = "Tarefas", sections = { { rows = r } } }
end end
local function today(E)
    local d = { date = "sexta-feira, 11 de dezembro", temp = "24°", desc = "Parcialmente nublado", short = "Parc. nublado",
        events = { total = 4 }, tasks = { total = 23, taps = {} } }
    for i = 1, 4 do d.events[i] = { time = 10 + i .. ":00", title = "Ev" .. i, tap = "e:" .. i } end
    for i = 1, 10 do d.tasks[i], d.tasks.taps[i] = "Tr" .. i, "t:" .. i end
    return D.today.build(d, config({}), E)
end
local function items(s) return select(2, s:gsub("%f[%a][ET][vr]%d", "")) end

T.suite("7.33.1: Menu Iniciar: poucos itens, com a conta")
local function menu(model, scale, cap) return draw(function(E) local m = model(E); m.cap = cap; return m end,
    { width = 190, max_height = 640, scale = scale }) end
local s = menu(tasks(16))
T.ok(items(s) == 3 and s:find("+13", 1, true), "três e o resto contado (" .. s .. ")")
s = menu(tasks(3)); T.ok(items(s) == 3 and not s:find("+", 1, true), "cabem todas")
s = menu(tasks(16), 100, 8); T.ok(items(s) == 8 and s:find("+8", 1, true), "o número escolhido vale")
s = menu(agenda()); T.ok(items(s) == 3 and s:find("DEPOIS +3", 1, true) and s:find("HOJE|+1", 1, true), "Agenda: três no total (" .. s .. ")")
s = menu(today); T.ok(items(s) == 4 and s:find("AGENDA|+2", 1, true) and s:find("TAREFAS|+21", 1, true), "Repouso: duas de cada (" .. s .. ")")
T.ok(items((draw(tasks(16), { width = 190, height = 640 }))) == 16, "nas outras células, quantas couberem")

T.suite("7.33.1: Menu Iniciar: toda linha se toca")
for _, scale in ipairs({ 100, 150, 200 }) do
    for name, model in pairs({ tarefas = tasks(16), agenda = agenda(), repouso = today }) do
        local x, g = menu(model, scale)
        local n, low = 0, 99
        for _, r in ipairs(Touch.regions(g)) do if r.id:find("^[et]:") then n = n + 1; low = math.min(low, r.h) end end
        T.ok(n == items(x) and low >= 48, name .. " " .. scale .. "%: " .. n .. " regiões, a menor com " .. low)
        T.ok(g:getSize().h <= 640, name .. " " .. scale .. "%: dentro da altura (" .. g:getSize().h .. ")")
    end
end
local _, small = draw(function() return { big = "8", word = "tarefas" } end, { width = 90, max_height = 640, scale = 100 })
T.eq(small:getSize().w, 90, "cartão mínimo: centralizado na largura")

T.suite("7.33.1: nada cortado embaixo nem valor com reticências")
local function dates() return { kicker = "Viagem à serra", value = "8 dias", sub = "19/12",
    sections = { { label = "DEPOIS", rows = { { lead = "21 dias", text = "Feira", note = "01/01" } } } } } end
local bad, beside, out = {}, 0, 0
for name, model in pairs({ repouso = today, datas = dates }) do
    for w = 420, 720, 60 do for h = 50, 110, 4 do for scale = 100, 200, 10 do
        local x, g, E = draw(model, { width = w, height = h, scale = scale, clamp = true })
        if E.wide then
            if g:getSize().h > h + 4 then bad[#bad + 1] = name .. " " .. w .. "x" .. h .. " " .. scale .. "%: " .. g:getSize().h end
            if x:find("19/12", 1, true) then beside = beside + 1 elseif name == "datas" then out = out + 1 end
        end
    end end end
end
T.eq(#bad .. " " .. (bad[1] or ""), "0 ", "a faixa larga cabe na altura")
T.ok(beside > 0, "a data continua quando cabe ao lado (" .. beside .. "/" .. out .. ")")
bad = {}
for _, big in ipairs({ "11:00", "11/12/2026", "128", "24°" }) do
    for w = 30, 260, 10 do for scale = 100, 200, 25 do
        local x, g = draw(function(E) E.level = "min"; return { big = big, word = "tarefas", alt = "Hoje", name = big == "11:00" and "Reunião" or nil } end,
            { width = w, height = 66, scale = scale }, "qa_agenda")
        local whole = x == "" or x:find(big, 1, true)
        if not whole or g:getSize().w > w then bad[#bad + 1] = big .. " " .. w .. " " .. scale .. "% " .. x end
    end end
end
T.eq(#bad .. " " .. (bad[1] or ""), "0 ", "o valor inteiro, ou só o ícone")

T.suite("7.33.1: ícones e palavras")
local names, twice = {}, nil
for _, f in pairs(Cards.ICONS) do
    local text = assert(io.open("icons/" .. f .. ".svg")):read("*a"):gsub("<!%-%-.-%-%->", "")
    twice = twice or names[text]; names[text] = f
end
T.eq(twice, nil, "cada cartão com um desenho diferente")
s = draw(function(E) E.level = "min"; return { big = "8", word = "dias" } end, { width = 236, height = 66, scale = 200 }, "qa_contagem")
T.eq(s, "8|dias", "3x1 com letra grande: o número com a palavra")

T.suite("7.33.1: Nota fixada: quantas linhas faltam")
local VN = require("repouso_vaultnotes")
local dir = TESTDIR .. "/letra7331"
os.execute("mkdir -p '" .. dir .. "'")
local function note(n) local f = assert(io.open(dir .. "/Lista.md", "w")); for i = 1, n do f:write("- [ ] Tr", i, "\n") end f:close() end
local scope, get = VN.scope, plug.getSetting
VN.scope = function() return { dir = dir } end
plug.getSetting = function(self, k) if k == "notes_pinned" then return { "Lista.md" } end return get(self, k) end
local function pin(E) D.reset(); return D.pin.model(plug, config({}), E, now) end
for _, n in ipairs({ 2, 9, 60 }) do
    note(n)
    s = draw(pin, { width = 240, height = 150 })
    T.eq(items(s) + (tonumber(s:match("%+(%d+)")) or 0), n, n .. " linhas: as que se veem mais a conta")
end
note(400)
T.ok(not draw(pin, { width = 240, height = 150 }):find("+", 1, true), "nota enorme, lida só no começo: sem conta")
VN.scope, plug.getSetting, Store.upcoming = scope, get, real
package.loaded["lib/bookshelf_module_kit"] = nil
