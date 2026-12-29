-- 7.31: the panel always has tabs; the handwritten note without layers (the old one with layers opens
-- whole) and the Ink Away notebook intact in what Repouso didn't change; Today with 48 px targets.
-- INKAWAY_SRC=<Ink Away folder>: with its real reading and writing.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local HN = require("repouso_handnote")
local Ink = require("repouso_handnote_ink")
local V = require("repouso_view")
local base = TESTDIR .. "/v7310_tela"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos' '" .. base .. "/lib'")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }

T.suite("7.31: o painel tem sempre as abas")
plug:setSetting("panel_pages", false) -- whoever had them off
local got = {}
local real_build = package.loaded["repouso_view"].build
package.loaded["repouso_view"].build = function(ctx) got[#got + 1] = { page = ctx.page or "today", pages = ctx.pages }; return real_build(ctx) end
plug:buildView("standby", {})
T.ok(got[1] and got[1].page == "today" and #(got[1].pages or {}) == #V.PAGES, "abre na aba Hoje, com todas")
package.loaded["repouso_view"].build = real_build
local Screen = require("repouso_screen")
T.ok(Screen.pagesOn(setmetatable({ mode = "standby", plugin = plug }, { __index = Screen })), "as abas funcionam")
local function walk(items, fn)
    for _, it in ipairs(items or {}) do
        fn(it.text or it.text_func and it.text_func() or "")
        walk(it.sub_item_table or it.sub_item_table_func and it.sub_item_table_func(), fn)
    end
end
local menu = {}
walk(plug:menuItems(), function(t) menu[t] = (menu[t] or 0) + 1 end)
T.ok(not menu["Páginas no painel (abas embaixo)"] and not menu["Notícias em Ver agora"] and not menu["Resumo da manhã"]
    and not menu["Local do evento"], "a opção e as linhas que só existiam por ela saíram")
T.eq(plug:getSetting("panel_pages"), false, "o ajuste antigo não é tocado (para voltar à versão anterior)")
plug:setSetting("panel_pages", nil)

T.suite("7.31: nota antiga com camadas")
-- bottom to top: 3 (ink and highlighter), 1 (hidden), 2 (highlighter and ink); 9 is not in the list
local OLD = table.concat({ "repouso-tinta 1 580 640", "camada 3", "camada 1 oculta", "camada 2 atual",
    "4 10,10 20,10", "7:0:r:2 30,30 80,200", "21:184:m:2 30,30 90,30", "4:0:r:3 50,50 90,90",
    "21:184:m:3 50,50 90,50", "2:119:s:1 5,5 6,60", "3:0:r:9 1,1 2,2" }, "\n") .. "\n"
local id = "2026-01-03-111111"
local dir = base .. "/maos"
local path = HN.path(dir, id)
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function read(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end
put(path, OLD)
local function first(p) local o = {}; for _, s in ipairs(p.strokes) do o[#o + 1] = s[1] .. (s.u and "m" or "") end; return table.concat(o, " ") end
local p = HN.load(dir, id)
T.eq(first(p), "50m 50 1 10 5 30 30", "os sete traços, na ordem das camadas")
T.eq(#p.unsent, 2, "os da oculta aparecem (e se sabe quais eram)")
T.eq(read(path), OLD, "abrir não muda o arquivo")
-- the drawing: the order visible strokes were painted (each layer: highlighter, ink)
local painted, real_draw = {}, HN.drawStroke
HN.drawStroke = function(_, _, _, s) painted[#painted + 1] = s[1] .. ":" .. s.w end
HN.drawPage({}, 0, 0, p, 0)
HN.drawStroke = real_draw
T.eq(table.concat(painted, " "), "50:21 50:4 1:3 10:4 5:2 30:21 30:7", "o marcador que cobria a tinta de baixo continua por cima")
assert(HN.save(dir, id, p))
local flat = read(path)
T.ok(not flat:find("camada") and select(2, flat:gsub("\n", "")) == 8, "gravada: os sete traços, sem camadas")
local again = HN.load(dir, id)
T.eq(first(again), first(p), "e abre igual")
T.eq(HN.serialize(again), flat, "gravar de novo não muda nada")
local rubbed = HN.load(dir, id)
HN.eraseArea(rubbed, 30, 30, 10)
T.ok(rubbed.strokes[1][1] == 50 and #rubbed.strokes < 9 and HN.serialize(rubbed) ~= flat, "a borracha alcança todos")
local old_flat = "repouso-tinta 1 580 640\n4 10,20 30,40\n21:184:m 1,1 9,9\n"
T.eq(HN.serialize(HN.deserialize(old_flat)), old_flat, "nota sem camadas: igual byte a byte")

T.suite("7.31: ida e volta com o caderno do Ink Away")
local src = os.getenv("INKAWAY_SRC")
if src then package.path = package.path .. ";" .. src .. "/?.lua"
else
    local function ser(v)
        if type(v) == "number" then return string.format(v == math.floor(v) and "%d" or "%.17g", v) end
        if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
        local o = {}
        for _, x in ipairs(v) do o[#o + 1] = ser(x) end
        for k, x in pairs(v) do if type(k) == "string" then o[#o + 1] = string.format("[%q]=", k) .. ser(x) end end
        return "{" .. table.concat(o, ",") .. "}"
    end
    package.loaded["ink/project"] = {
        serializeNotebook = function(nb, _, extra)
            local r = { v = 2, w = nb.w, h = nb.h, template = nb.template, pages = nb.pages }
            for k, v in pairs(extra or {}) do r[k] = v end
            return "return " .. ser(r)
        end,
        load = function(f) local s = read(f); local c = s and load(s, "x", "t", {}); return c and c() end,
    }
end
local Project = require("ink/project")
local function dump(v) -- with keys in order, to compare
    if type(v) ~= "table" then return type(v) == "number" and string.format("%.6g", v) or tostring(v) end
    local ks, o = {}, {}
    for k in pairs(v) do ks[#ks + 1] = k end
    table.sort(ks, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(ks) do o[#o + 1] = tostring(k) .. "=" .. dump(v[k]) end
    return "{" .. table.concat(o, ",") .. "}"
end
local root = base .. "/lib"
local book = root .. "/Repouso/" .. Ink.BOOK
local O = { root = root, w = 600, h = 800, paper = "lines", gap = 32 }
local tick = os.time() - 5000
local function age(f) tick = tick + 10; os.execute(string.format("touch -d @%d '%s'", tick, f)) end
os.execute("mkdir -p '" .. root .. "/Repouso'")
-- as 7.30 left it: the note with layers already sent, without the hidden one
put(path, OLD); age(path)
local note = HN.load(dir, id)
local vis = { v = 1, w = note.w, h = note.h, strokes = {} }
for _, s in ipairs(note.strokes) do
    local hidden = false
    for _, u in ipairs(note.unsent) do hidden = hidden or u == s end
    if not hidden then vis.strokes[#vis.strokes + 1] = s end
end
local place = Ink.place(note, 600, 800, 32)
local sent = Ink.ops(vis, place)
local mine_l = { { id = 1, name = "Esboço" }, { id = 2, opacity = 40 } }
local function theirs() return { -- the page that is only Ink Away's, with its layers
    id = 2, title = "Só de lá", created = 1700000000, modified = 1700000500, layers = mine_l, active_layer = 2,
    hidden_layers = { [2] = true }, ops = {
        { kind = "ink", width = 3.5, pts = { 10.25, 10, 50, 50.75 }, pr = { 100, 200 }, style = "pencil", alpha = 200, color = { 200, 0, 30 } },
        { kind = "text", x = 20, y = 30, w = 100, h = 40, text = "Vila Nova", layer = 2 },
        { kind = "shape", shape = "ellipse", width = 2, pts = { 100, 100, 200, 180 }, fill = { 10, 10, 10 }, layer = 2 },
        { kind = "ink", width = 4, pts = { 300, 300, 340, 380 }, hidden = true, layer = 2 },
    } } end
local d = { w = 600, h = 800, template = { style = "lines", size = 32, strength = 45 },
    pages = { { id = 1, ops = sent, title = HN.idLabel(id), created = 1700000001, modified = 1700000001 }, theirs() } }
local extra = { layers = mine_l, active_layer = 1, room = "sala" }
put(book, Project.serializeNotebook(d, nil, extra)); age(book)
local lfs = require("libs/libkoreader-lfs")
local function mt(f) return lfs.attributes(f, "modification") end
put(dir .. "/" .. Ink.STATE, string.format("caderno %d %s\nida-e-volta\n%s %d 1 %s %.10g %d %d\n", mt(book), book, id,
    mt(path), Ink.sum(sent), place.k, place.ox, place.oy))
local whole = read(book)
local r = Ink.sync(dir, O)
T.ok(r.sent + r.updated + r.pulled + r.came == 0 and read(book) == whole and read(path) == OLD,
    "depois de atualizar, nada mudou: nem o caderno nem a nota são gravados")
-- changed only there, on the note's page: what was hidden isn't lost
local function there(fn) local b = Project.load(book); fn(b); local x = { layers = b.layers, active_layer = b.active_layer, room = b.room }
    put(book, Project.serializeNotebook(b, nil, x)); age(book) end
tick = os.time() + 50
there(function(b) b.pages[1].ops[#b.pages[1].ops + 1] = { kind = "ink", width = 5, pts = { 100, 300, 160, 300 }, pr = { 1, 2 }, style = "brush", layer = 2 } end)
local page2, before = dump(Project.load(book).pages[2]), Project.load(book).pages[1].ops
r = Ink.sync(dir, O)
local n = HN.load(dir, id)
T.ok(r.pulled == 1 and #n.strokes == 8 and not n.unsent, "o traço de lá chega e os sete daqui ficam")
local now = Project.load(book)
T.eq(#now.pages[1].ops, 8, "e os que estavam ocultos vão para o caderno")
local keep = 0
for _, a in ipairs(before) do for _, b in ipairs(now.pages[1].ops) do if dump(a) == dump(b) then keep = keep + 1; break end end end
T.eq(keep, #before, "os traços que já estavam lá continuam idênticos, também o da camada dele")
T.eq(dump(now.pages[2]), page2, "a página só do Ink Away fica idêntica: camadas, texto, forma e ocultos")
T.ok(dump(now.layers) == dump(mine_l) and now.active_layer == 1 and now.room == "sala", "e o que há no caderno todo também")
-- changed only here
n = HN.load(dir, id)
HN.begin(n, 200, 400, 4); HN.extend(n, 260, 400); HN.finish(n)
HN.save(dir, id, n); age(path)
r = Ink.sync(dir, O)
now = Project.load(book)
T.ok(r.updated == 1 and #now.pages[1].ops == 9 and dump(now.pages[2]) == page2, "um traço novo daqui entra; a página dele não muda")
whole = read(book)
r = Ink.sync(dir, O)
T.ok(r.sent + r.updated + r.pulled + r.came == 0 and read(book) == whole, "e para aí")
HN.Layers = {}
local _, why = Ink.sync(dir, O)
HN.Layers = nil
T.eq(why, "open", "entre atualizar e reiniciar (o caderno antigo na memória), espera")

T.suite("7.31: o arquivo das camadas sai da pasta e volta com a versão anterior")
do
    local Up = require("repouso_updater")
    local pd, LAY = base .. "/plug", "lib/repouso_handnote_layers.lua"
    os.execute("mkdir -p '" .. pd .. "/lib' '" .. pd .. "/.anterior/lib'")
    put(pd .. "/main.lua", "return 2\n"); put(pd .. "/_meta.lua", 'return { version = "7.31.0" }\n')
    put(pd .. "/.anterior/main.lua", "return 1\n"); put(pd .. "/.anterior/_meta.lua", 'return { version = "7.30.0" }\n')
    put(pd .. "/.anterior/" .. LAY, "return {}\n"); put(pd .. "/" .. LAY, "return {}\n")
    Up.removeRetired(pd)
    T.ok(not read(pd .. "/" .. LAY), "saiu")
    T.eq(Up.restore(pd, lfs), "7.30.0", "volta à anterior")
    T.ok(read(pd .. "/" .. LAY), "e o arquivo com ela")
end

T.suite("7.31: Hoje: tudo o que se toca com 48 px")
local Scr = require("device").screen
local px = require("repouso_style").px
require("repouso_i18n").setLanguage("pt")
local D0 = os.time{ year = 2026, month = 12, day = 11, hour = 0 }
local at = D0 + 10 * 3600
local function ev(title, h, all) return { summary = title, start = D0 + h * 3600, finish = D0 + (h + (all and 24 or 1)) * 3600, all_day = all } end
local wx = {}
for i = 0, 6 do wx[i + 1] = { date = D0 + i * 86400 + 43200, code = 2, tmax = 27, tmin = 18, pop = 20 } end
local week = {}
for i = 1, 7 do week[i] = { day = D0 + (i - 7) * 86400, secs = i * 300 } end
local function day(tpl, evs, n_tasks, scale)
    local tl = { total = n_tasks, group = {} }
    for i = 1, n_tasks do tl[i] = { title = "Tarefa " .. i, order = i }; tl.group[i] = "Para hoje" end
    return { mode = "standby", now = at, template = tpl, pages = V.PAGES, page = "today", font_scale = scale, events = evs,
        show_agenda = true, show_books = true, show_covers = true, show_weather = true, week_strip = V.weekStrip(evs, at),
        weather = { current = { temp = 24, code = 2, feels = 25, humidity = 68, wind = 12 }, daily = wx }, forecast_days = 3,
        tasks_line = n_tasks > 0 and n_tasks .. " tarefas para hoje" or nil, plugins_line = "Nota do dia: 1 tarefa",
        sheet_tasks = tpl == "sheet" and n_tasks > 0 and tl or nil, reading_cards = true, daily_goal_min = 30,
        reading_week = { days = week, total = 8400, best = 2100 }, stats = { today_secs = 1500, streak = 5, avg7_secs = 1200 },
        current_book = { title = "A casa do rio", author_text = "Marina Teles", percent = 0.42, file = "a" },
        books = { { title = "Cartas do inverno", author_text = "José Pardo", file = "b" } } }
end
local function each(w, fn, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    fn(w)
    for _, x in ipairs(w) do each(x, fn, seen) end
end
local full, some = { ev("Feira", 0, true) }, { ev("Dentista", 14), ev("Coral", 17), ev("Aula", 34) }
for i = 1, 7 do full[#full + 1] = ev("Reunião " .. i, 10 + i) end
for i = 1, 6 do full[#full + 1] = ev("Aula " .. i, 32 + i) end
local gw, gh = Scr.getWidth, Scr.getHeight
for _, size in ipairs({ { 600, 800 }, { 800, 600 } }) do
    Scr.getWidth, Scr.getHeight = function() return size[1] end, function() return size[2] end
    for _, tpl in ipairs({ "sheet", "full" }) do for _, scale in ipairs({ 1, 1.18 }) do
        for name, dt in pairs({ cheio = { full, 7 }, medio = { some, 3 }, vazio = { {}, 0 } }) do
            local tag = tpl .. " " .. size[1] .. "x" .. size[2] .. " " .. scale .. " " .. name
            local v = V.build(day(tpl, dt[1], dt[2], scale))
            local events, low, label, more = 0, 999, 0, false
            each(v, function(x)
                local a = x.action
                if type(x.text) == "string" and (x.text:find("^%+ %d+ hoje ›$") or x.text == "Semana ›") then more = true end
                if type(a) ~= "table" or not x.getSize then return end
                local h = x:getSize().h + (x.up and x.up + (x.down or x.up) or 0)
                if a.event then events = events + 1 end
                if a.week then label = math.max(label, h) end
                if (a.event or a.task or a.tasks or a.week or a.note or a.reading) and not (x.up == nil and a.reading) then low = math.min(low, h) end
            end)
            T.ok(low >= px(48), tag .. ": a menor linha tem " .. low)
            if #dt[1] > 0 then
                T.ok(events >= 1 and (events >= #dt[1] or more and label >= px(48)), tag .. ": " .. events .. " compromissos e o + N")
            end
            T.ok(v:getSize().h <= size[2], tag .. ": cabe na tela")
        end
    end end
end
Scr.getWidth, Scr.getHeight = gw, gh
-- five "dia todo" before: one of them gives up its place to the timed event
local hol = {}
for i = 1, 5 do hol[i] = ev("Feriado " .. i, 0, true) end
hol[6] = ev("Reunião", 14)
local found, order = false, {}
each(V.build(day("full", hol, 3, 1)), function(x) if type(x.action) == "table" and x.action.event then
    order[#order + 1] = x.action.event.summary; found = found or x.action.event == hol[6] end end)
T.ok(found and order[1] == "Feriado 1" and order[#order] == "Reunião", "a reunião aparece, na ordem: " .. table.concat(order, ", "))
