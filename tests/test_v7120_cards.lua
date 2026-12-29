-- 7.12: the Repouso cards in Bookshelf, at any cell size.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local Font = require("ui/font")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local base = TESTDIR .. "/cards712"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/.cache' '" .. base .. "/maos'")
plug.icsDir = function() return base end
local alive = plug
local sizes = {}
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    sc = function(s) return function(x) return math.max(1, math.floor(x * (s or 100) / 100 + 0.5)) end end,
    face = function(size, s)
        local px = math.floor(size * (s or 100) / 100 + 0.5)
        sizes[#sizes + 1] = px
        return Font:getFace("cfont", px)
    end,
    plugin = function() return alive end,
}
local D = require("repouso_cards_data")
local Cards = require("repouso_cards")
-- the clock at noon: near midnight, "in ten minutes" would be tomorrow
local r_time, r_date = os.time, os.date
local noon = r_date("*t"); noon.hour, noon.min, noon.sec = 12, 0, 0
local shift = r_time(noon) - r_time()
os.time = function(t) if t then return r_time(t) end return r_time() + shift end -- luacheck: ignore
os.date = function(f, t) return r_date(f, t or os.time()) end -- luacheck: ignore
local now = os.time()
local events, sel, news, wx
require("repouso_calendarstore").upcoming = function() return events end
plug.calendarUrls = function() return { "x" }, {} end
plug.filterCalendars = function(_, e) return e end
plug.dropSyncedEvents = function(_, e) return e end
plug.sectionEnabled = function() return true end
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return "mindwtr" end
plug.newsConfigured = function() return true end
require("repouso_mindwtr").load = function() return {} end
require("repouso_mindwtr").select = function() return sel end
require("repouso_weather").load = function() return wx end
require("repouso_panels").newsShown = function() return news end
local function fill()
    events = { { start = now + 600, finish = now + 1200, summary = "Reunião", location = "Sala 2", calendar = "Trabalho" }, { start = now + 90000, summary = "Dentista" } }
    sel = { focus = { { title = "Devolver os livros", project = "Casa" } }, today = { { title = "Regar" } }, next = { { title = "Café" }, { title = "Oficina" } } }
    news = { items = { { title = "Uma manchete inventada bem comprida para caber em duas linhas do cartão", feed = "Jornal", time = now - 7200 }, { title = "Lida", feed = "Jornal", read = true } } }
    wx = { current = { temp = 24.4, code = 2 }, hourly = {}, daily = { { date = now, code = 0, tmax = 27, tmin = 18, pop = 10 }, { date = now + 86400, code = 61, tmax = 21, tmin = 16, pop = 80 } } }
    plug:setSetting("countdown_list", { { date = os.date("%Y-%m-%d", now + 8 * 86400), title = "Viagem" }, { date = os.date("%Y-%m-%d", now + 20 * 86400), title = "Férias" } })
    D.reset(); require("repouso_bookshelf")._reset()
end
local SPEC = {}
for _, k in ipairs(D.ORDER) do SPEC[k] = assert(loadfile("bookshelf_modules/repouso_" .. k .. ".lua"))("bookshelf_modules") end
local function config(t) return { get = function(_, k) return t[k] end, set = function(_, k, v) t[k] = v end, delete = function(_, k) t[k] = nil end } end
local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end
local function draw(k, w, h, cfg, extra)
    local ctx = { width = w, height = h, scale = 100, config = config(cfg or {}) }
    for kk, v in pairs(extra or {}) do ctx[kk] = v end
    local g = SPEC[k].render(ctx)
    return table.concat(texts(g), "|"), g
end

T.suite("7.12: o contrato dos cartões")
fill()
for _, k in ipairs(D.ORDER) do
    local s = SPEC[k]
    T.ok(s.key == "repouso_" .. k and s.pack == "Repouso" and #s.title > 0 and #s.summary > 0 and s.min_w == 1 and type(s.on_tap) == "function"
        and type(s.show_settings) == "function", k .. ": completo")
end

T.suite("7.12: qualquer célula")
local bad, small = {}, 99
local function sweep(what)
    for _, k in ipairs(D.ORDER) do
        for _, w in ipairs({ 50, 90, 150, 260, 420, 580 }) do
            for _, h in ipairs({ 20, 34, 70, 130, 240, 420, 760, 0 }) do
                for _, sc in ipairs({ 60, 100, 175 }) do
                    sizes = {}
                    local ok, g = pcall(SPEC[k].render, { width = w, height = h > 0 and h or nil, max_height = h == 0 and 400 or nil, scale = sc, config = config({}) })
                    if not ok or not g then bad[#bad + 1] = what .. " " .. k .. " " .. w .. "x" .. h .. ": " .. tostring(g) end
                    for _, px in ipairs(sizes) do small = math.min(small, px) end
                end
            end
        end
    end
end
sweep("cheio")
events, sel, news, wx = {}, {}, { items = {} }, nil
plug:setSetting("countdown_list", nil); D.reset(); require("repouso_bookshelf")._reset(); sweep("vazio")
events, sel, news, wx = { { start = now + 60 } }, { focus = { {} } }, { items = { {}, { title = 5 } } }, { current = {}, daily = { { date = now } } }
D.reset(); require("repouso_bookshelf")._reset(); sweep("estragado")
alive = nil; sweep("desligado"); alive = plug
T.eq(table.concat(bad, "\n"), "", "nenhum erro: cheio, vazio, estragado e com o Repouso desligado")
T.ok(small >= 12, "nenhuma letra menor que 12 (" .. small .. ")")
local okp = true
for _, k in ipairs(D.ORDER) do okp = okp and pcall(SPEC[k].render, { width = 260, height = 160, scale = 100, preview = true }) end
T.ok(okp, "a prévia do seletor não precisa de ajustes nem de dados")

T.suite("7.12: o conteúdo conforme o lugar")
fill()
T.eq(draw("tasks", 60, 100), "4|tarefas", "célula mínima: o número e uma palavra")
T.ok(draw("tasks", 500, 24):find("1. Devolver os livros  ·  ", 1, true), "faixa baixa: tudo numa linha")
local t = draw("tasks", 260, 90)
T.ok(t:find("+", 1, true) and t:find("Devolver", 1, true), "o que não cabe vira +N")
T.ok(not draw("tasks", 260, 400):find("+", 1, true), "com altura, todas")
T.eq(select(2, draw("tasks", 260, 400, { count = 2 }):gsub("%d%.", "")), 2, "Itens: 2")
T.ok(not draw("tasks", 260, 400, { scope = "focus" }):find("Regar", 1, true), "só o foco")
T.ok(draw("tasks", 260, 400, { project = true }):find("Casa", 1, true), "o projeto, se você quiser")
T.ok(draw("agenda", 300, 400, { finish = true, place = true, calendar = true }):find("Sala 2 · Trabalho", 1, true), "agenda: fim, lugar e calendário")
T.ok(not draw("agenda", 300, 400, { days = 1 }):find("Dentista", 1, true), "agenda: só hoje")
t = draw("news", 260, 300)
T.ok(t:find("manchete", 1, true) and not t:find("Lida", 1, true), "notícias: só as não lidas")
T.ok(draw("news", 260, 300, { unread = false }):find("Lida", 1, true), "ou todas")
T.ok(draw("weather", 420, 180):find("24°", 1, true) and draw("weather", 420, 180):find("80%", 1, true), "clima: agora, os dias e a chuva")
T.ok(not draw("weather", 420, 180, { what = "now" }):find("80%", 1, true), "clima: só agora")
T.ok(draw("dates", 260, 200):find("Viagem|8 dias", 1, true), "datas: a mais próxima em destaque")
t = draw("today", 260, 300, { weather = false, order = "tasks" })
T.ok(not t:find("24°", 1, true) and t:find("TAREFAS", 1, true) < t:find("AGENDA", 1, true), "o cartão do dia: partes e ordem")
T.ok(not draw("today", 260, 300, { agenda = false }):find("AGENDA", 1, true), "sem a agenda")
-- 7.13: news in one column, always with the source and time asked
news = { items = {} }
for i = 1, 20 do news.items[i] = { title = "Manchete número " .. i .. " com um texto de tamanho comum", feed = "Jornal", time = now - 7200 } end
D.reset()
local miss = {}
for _, w in ipairs({ 120, 180, 257, 420, 548, 580 }) do
    for _, h in ipairs({ 110, 150, 180, 240, 400 }) do
        local n = select(2, draw("news", w, h):gsub("Manchete", ""))
        local both = select(2, draw("news", w, h):gsub("Jornal · há 2 h", ""))
        local feed = select(2, draw("news", w, h, { age = false }):gsub("|Jornal", ""))
        local none = draw("news", w, h, { age = false, feed = false })
        if n < 1 or both ~= n or feed < 1 or none:find("Jornal", 1, true) or none:find("há 2", 1, true) then miss[#miss + 1] = w .. "x" .. h .. ":" .. n .. "/" .. both end
    end
end
T.eq(table.concat(miss, " "), "", "notícias: a fonte e o tempo aparecem em cada uma, e somem quando você desliga")
-- 7.13: the card fills the whole cell, without cutting more text than at normal size
fill()
local holes = {}
for _, k in ipairs({ "today", "agenda", "tasks", "weather", "news", "dates" }) do
    for _, w in ipairs({ 80, 112, 160, 257, 548 }) do
        for _, h in ipairs({ 60, 100, 170, 240, 395 }) do
            local _, g = draw(k, w, h)
            local sz = g:getSize()
            if sz.w <= w and sz.h <= h and (sz.w < w or sz.h < h) then holes[#holes + 1] = k .. " " .. w .. "x" .. h .. "=" .. sz.w .. "x" .. sz.h end
        end
    end
end
T.eq(table.concat(holes, "\n"), "", "o cartão tem o tamanho da célula em qualquer zoom")
T.ok(SPEC.tasks.render({ width = 200, height = 300, scale = 200, clamp = true, config = config({}) }):getSize().w <= 200, "no último recurso, corta e cabe")

T.suite("7.12: toques e ajustes")
local UIM = require("ui/uimanager")
local o_next, o_show, o_close = UIM.nextTick, UIM.show, UIM.close
UIM.nextTick = function(_, f) f() end
local regions, went
local function region_draw(w, h, cfg) draw("shortcuts", w, h, cfg, { set_tap_regions = function(r) regions = r end }) end
region_draw(420, 120)
T.eq(#regions, 4, "quatro atalhos")
local min_side = 999
for _, w in ipairs({ 60, 130, 200, 300, 580 }) do
    for _, h in ipairs({ 60, 130, 250, 500 }) do
        region_draw(w, h, { s_news = true, s_agenda = true, s_weather = true })
        for _, r in ipairs(regions) do min_side = math.min(min_side, r.w, r.h); if r.x + r.w > w or r.y + r.h > h then min_side = 0 end end
    end
end
T.ok(min_side >= 54, "cada atalho com pelo menos 9 mm e dentro do cartão (" .. min_side .. ")")
plug.openStand = function() went = "stand" end
plug.showStandby = function(_, _, page) went = page or "panel" end
SPEC.shortcuts.on_tap({ tapped_region = "stand" }); T.eq(went, "stand", "o atalho tocado")
SPEC.shortcuts.on_tap({}); T.eq(went, "panel", "fora deles, o painel")
SPEC.tasks.on_tap({ config = config({}) }); T.eq(went, "tasks", "Tarefas abre a página das tarefas")
SPEC.agenda.on_tap({ config = config({ tap = "panel" }) }); T.eq(went, "panel", "ou o que você escolher")
local dlg
UIM.show = function(_, w) dlg = w end
UIM.close = function() end
local cfg = {}
for _, k in ipairs(D.ORDER) do SPEC[k].show_settings({ config = config({}) }); T.ok(dlg and #dlg.buttons >= 3, k .. ": ajustes abrem") end
SPEC.tasks.show_settings({ config = config(cfg) })
dlg.buttons[1][1].callback(); T.eq(cfg.count, 1, "cada toque passa ao próximo valor")
for _ = 1, 5 do dlg.buttons[1][1].callback() end
T.eq(cfg.count, nil, "e volta ao automático, sem deixar nada gravado")
-- 7.12.1: in the minimum cell and the narrow band, the change shows
T.ok(draw("today", 60, 100, { order = "tasks" }):find("^4|tarefas"), "célula mínima: as tarefas primeiro")
T.ok(draw("today", 60, 100, { agenda = false }):find("^4|tarefas"), "sem a agenda: as tarefas")
T.ok(draw("today", 60, 100, { tasks = false }):find("Reunião", 1, true), "sem as tarefas: o próximo compromisso")
T.ok(not draw("today", 60, 100):find("tarefas", 1, true), "a agenda primeiro: o dia, como antes")
T.ok(draw("today", 200, 24, { order = "tasks" }) ~= draw("today", 200, 24), "faixa estreita: a troca aparece")
UIM.nextTick, UIM.show, UIM.close = o_next, o_show, o_close
plug:setSetting("bookshelf_cards_off", { news = true })
T.ok(not SPEC.news.available() and SPEC.tasks.available(), "só os escolhidos no seletor")
plug:setSetting("bookshelf_cards_off", nil)
-- every 5 minutes, only redraws if changed
local o_date, n = os.date, 0
os.date = function(f, tt) if f == "*t" and not tt then return { min = 5, day = 1, month = 1, year = 2026, hour = 1 } end return o_date(f, tt) end -- luacheck: ignore
local bw = { chip = "todos" }
local function live(k, id, surface) SPEC[k].render({ width = 260, height = 200, scale = 100, config = config({}), entry = { id = id }, bw = bw, surface = surface or "hero" }) end
local function tick(k, id, surface) SPEC[k].on_minute({ entry = { id = id }, bw = bw, surface = surface or "hero", refresh = function() n = n + 1 end }) end
live("tasks", "a"); live("tasks", "b")
tick("tasks", "a"); tick("tasks", "b")
T.eq(n, 0, "nada mudou: não redesenha")
sel = { focus = { { title = "Outra" } } }; D.reset()
tick("tasks", "a"); tick("tasks", "b"); T.eq(n, 2, "7.12.1: mudou: os dois cartões iguais, já na primeira conferência")
live("tasks", "a"); tick("tasks", "a"); T.eq(n, 2, "e só uma vez")
-- on closing the panel
live("tasks", "b"); live("today", "s", "shelf")
local cells, shelves, o_bc = {}, {}, UIM.broadcastEvent
local o_ev = package.loaded["ui/event"]
package.loaded["ui/event"] = { new = function(_, name, id) return name .. ":" .. tostring(id) end }
package.loaded["lib/bookshelf_hero_modules"] = { _reloadCellById = function(_, id) cells[#cells + 1] = id end }
UIM.broadcastEvent = function(_, ev) shelves[#shelves + 1] = ev end
Cards.poke(plug); T.eq(#cells + #shelves, 0, "painel fechado sem mudança: nada")
sel = { focus = { { title = "Mais uma" } } }
Cards.poke(plug); table.sort(cells)
T.eq(table.concat(cells, ","), "a,b", "com mudança: os do painel de cima")
T.eq(table.concat(shelves, ","), "BookshelfShelfModulesChanged:todos", "e os da prateleira, uma vez")
bw._closed = true; cells = {}
Cards.poke(plug); T.eq(#cells, 0, "com o Bookshelf fechado, nada")
package.loaded["ui/event"] = o_ev; UIM.broadcastEvent = o_bc; package.loaded["lib/bookshelf_hero_modules"] = nil
os.date = o_date -- luacheck: ignore

T.suite("7.12: o cartão da nota à mão")
local HN = require("repouso_handnote")
T.ok(draw("note", 260, 200):gsub("|", " "):find("Toque para escrever", 1, true), "sem notas: convida a escrever")
local p = HN.new(300, 300); HN.begin(p, 20, 20, 4, 0); HN.extend(p, 200, 120); HN.finish(p); HN.save(base .. "/maos", "2026-12-22-213005", p)
D.reset()
local label, g = draw("note", 260, 200)
T.ok(label:find("22/12", 1, true) and g:getSize().h <= 200 and g:getSize().w <= 260, "a página e a data, dentro da célula")
T.eq(draw("note", 260, 200, { caption = false }), "", "sem a data, só a página")

T.suite("7.12: o menu")
local on = {}
local K = package.loaded["lib/bookshelf_module_kit"]
K.onHomeShelf = function(key) return on[key] == true end
K.setOnHomeShelf = function(key, v) on[key] = v; return true end
local item = plug:bookshelfCardItem()
T.eq(#item.sub_item_table, #D.ORDER + 1, "todos os cartões e preencher a largura")
item.sub_item_table[3].callback()
T.ok(on.repouso_tasks and item.sub_item_table[3].checked_func(), "marca: vai para a prateleira")
-- 7.25: the picker list only for those who had already hidden some
plug:setSetting("bookshelf_cards_off", { note = true })
item = plug:bookshelfCardItem()
T.eq(#item.sub_item_table, #D.ORDER + 2, "com um escondido: também a lista do seletor")
local off = item.sub_item_table[#item.sub_item_table].sub_item_table
plug:setSetting("bookshelf_cards_off", nil)
off[5].callback(); T.ok(not off[5].checked_func() and not SPEC.news.available(), "desmarca: sai do seletor")
off[5].callback(); T.ok(SPEC.news.available() and plug:getSetting("bookshelf_cards_off") == nil, "marca de novo: volta")
package.loaded["lib/bookshelf_module_kit"] = nil
os.execute("rm -rf '" .. base .. "'")
os.time, os.date = r_time, r_date -- luacheck: ignore
