-- 7.33: tapping an item of a Bookshelf card opens that item.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local Font = require("ui/font")
local I18n = require("repouso_i18n")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
Dashboard.current = plug
I18n.setLanguage("pt")
local base = TESTDIR .. "/toque733"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/.cache'")
plug.icsDir = function() return base end
local Kit = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100 + 0.5)) end,
    plugin = function() return plug end,
}
package.loaded["lib/bookshelf_module_kit"] = Kit
local Cards, Touch = require("repouso_cards"), require("repouso_cards_touch")
local D, Shelf = require("repouso_cards_data"), require("repouso_bookshelf")
local MW, Panels, RSS = require("repouso_mindwtr"), require("repouso_panels"), require("repouso_rss")
local Store, Weather = require("repouso_calendarstore"), require("repouso_weather")
UIManager.nextTick = function(_, f) f() end

local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h or 0, min = m or 0 } end
local now, real_time = at(22, 10), os.time
os.time = function(x) if x then return real_time(x) end return now end -- luacheck: ignore

local events = {
    { start = at(22, 11), finish = at(22, 12), summary = "Reunião" },
    { start = at(22, 15), finish = at(22, 16), summary = "Dentista" },
}
local tasks = { { title = "Regar as plantas", due = "2026-12-22", status = "next" }, { title = "Comprar tinta", status = "next" } }
Store.upcoming = function() return { unpack(events) } end
plug.calendarUrls = function() return { "x" }, {} end
plug.sectionEnabled = function() return true end
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return "mindwtr" end
MW.load = function() return tasks, now end
plug:setSetting("show_holidays", false); plug:setSetting("mindwtr_in_agenda", true)
plug:setSetting("news_groups", { "Cultura" })
local items = { { title = "Biblioteca reabre", link = "https://exemplo.org/1", feed = "Jornal", group = "Cultura", time = now - 3600 },
    { title = "Feira de livros", link = "https://exemplo.org/2", feed = "Jornal", group = "Cultura", time = now - 7200 } }
RSS.load = function() return { items = items, fetched_at = now } end
Weather.load = function() return { current = { temp = 24, code = 2 }, daily = {} } end

local opened
plug.showStandby = function(_, _, page) opened = "painel " .. tostring(page) end
plug.showWeatherPopup = function() opened = "clima" end
Panels.showEvent = function(_, e) opened = (e.is_task and "tarefa " .. tostring(e.task.title) or "evento " .. e.summary) end
Panels.showNews = function() opened = "notícias" end
Panels.showNewsItem = function(_, it) opened = "notícia " .. it.link end

--- Draws a card and returns its regions, by id.
local function draw(key, w, h, cfg)
    D.reset(); Shelf._reset()
    local got, calls
    local spec = Cards.spec(key, ".")
    local ctx = { width = w, height = h, scale = 100, config = { get = function(_, k) return (cfg or {})[k] end },
        set_tap_regions = function(r) got, calls = r, (calls or 0) + 1 end }
    local widget = spec.render(ctx)
    local by = {}
    for _, r in ipairs(got or {}) do by[r.id] = r end
    return got, by, spec, ctx, widget, calls
end
local function tap(spec, ctx, id) opened = nil; ctx.tapped_region = id; spec.on_tap(ctx); return opened end

---------------------------------------------------------------------------
T.suite("7.33: cada linha é uma região, sem sobrepor e com 48 px")
for _, key in ipairs({ "today", "agenda", "tasks", "news" }) do
    for _, size in ipairs({ { 240, 160 }, { 520, 160 }, { 520, 660 }, { 240, 420 } }) do
        local got, _, _, _, widget, calls = draw(key, size[1], size[2])
        local name = key .. " " .. size[1] .. "x" .. size[2] .. ": "
        T.eq(calls, 1, name .. "uma vez só, com o último desenho")
        local high, apart, inside = true, true, true
        for i, a in ipairs(got) do
            if a.id:find("^[etn]:") and a.h < 48 then high = false end
            if a.y < 0 or a.y + a.h > widget:getSize().h + 8 or a.x < -8 or a.x + a.w > widget:getSize().w + 8 then inside = false end
            for k = 1, i - 1 do
                local b = got[k]
                if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then apart = false end
            end
        end
        T.ok(high, name .. "linha com pelo menos 48 px"); T.ok(apart, name .. "sem sobrepor"); T.ok(inside, name .. "dentro do cartão")
    end
end
-- measured from the drawing: the place of the text, also in the middle (Cards.done)
local W = Cards.env({ width = 300, height = 200 }).W
local txt = W.Text:new{ text = "x", face = Font:getFace("cfont", 14) }
local r = Touch.regions(W.Center:new{ dimen = W.Geom:new{ w = 300, h = 200 }, Touch.mark(txt, "weather", nil, "area") })[1]
T.eq(r.x, math.floor((300 - txt:getSize().w) / 2), "centralizado: o x"); T.eq(r.y, math.floor((200 - txt:getSize().h) / 2), "e o y")
local _, by = draw("tasks", 240, 60)
T.eq(next(by), nil, "linhas baixas: o toque do cartão inteiro")
for _, s in ipairs({ { 80, 80 }, { 300, 24 } }) do T.eq(#draw("tasks", s[1], s[2]), 0, "nível mínimo e linha: sem regiões") end
T.eq((draw("weather", 520, 300)), nil, "Clima: o toque de sempre")

---------------------------------------------------------------------------
T.suite("7.33: o que cada toque abre")
local got, _, spec, ctx = draw("tasks", 520, 660)
T.eq(#got, 2, "duas tarefas"); local plants = got[1].id
T.eq(tap(spec, ctx, plants), "tarefa Regar as plantas", "a tarefa")
T.eq(tap(spec, ctx, nil), "painel tasks", "o título e a tecla central: as Tarefas")
table.insert(tasks, 1, { title = "Nova", status = "next" })
T.eq(tap(spec, ctx, plants), "tarefa Regar as plantas", "a lista foi baixada de novo: a mesma tarefa")
tasks = { { title = "Outra", status = "next" } }
T.eq(tap(spec, ctx, plants), "painel tasks", "a tarefa sumiu: o toque de sempre, sem erro")
tasks = { { title = "Regar as plantas", due = "2026-12-22", status = "next" }, { title = "Comprar tinta", status = "next" } }
got, _, spec, ctx = draw("tasks", 520, 660, { tap = "done" })
local chosen
D.tasks.choose = function(_, l) chosen = #l end
T.eq(tap(spec, ctx, got[1].id), nil, "marcar como feita: não abre a tarefa")
T.eq(chosen, 2, "abre a janela de escolher")

local a_by
_, a_by, spec, ctx = draw("agenda", 520, 660)
local meeting = "e:" .. at(22, 11) .. ":Reunião"
T.ok(a_by[meeting] ~= nil, "compromisso: início e título")
T.eq(tap(spec, ctx, meeting), "evento Reunião", "o compromisso")
for id in pairs(a_by) do if id:find("Regar", 1, true) then T.eq(tap(spec, ctx, id), "tarefa Regar as plantas", "o prazo: a tarefa") end end
events[1].start = at(22, 12)
T.eq(tap(spec, ctx, meeting), "painel week", "o compromisso mudou de hora: a Semana")
events[1].start = at(22, 11)

got, _, spec, ctx = draw("news", 520, 660)
T.eq(tap(spec, ctx, got[2].id), "notícia https://exemplo.org/2", "a manchete")
T.eq(tap(spec, ctx, nil), "notícias", "o título: a lista")
items = {}
T.eq(tap(spec, ctx, got and "n:https://exemplo.org/2"), "notícias", "a notícia saiu: a lista")

got, by, spec, ctx = draw("today", 520, 660)
T.eq(tap(spec, ctx, by.weather and "weather"), "clima", "Repouso: o clima")
T.eq(tap(spec, ctx, by.week and "week"), "painel week", "AGENDA: a Semana")
T.eq(tap(spec, ctx, by.tasks and "tasks"), "painel tasks", "TAREFAS: as Tarefas")
T.eq(tap(spec, ctx, by[meeting] and meeting), "evento Reunião", "o compromisso")
T.eq(tap(spec, ctx, by[plants] and plants), "tarefa Regar as plantas", "a tarefa")
T.eq(tap(spec, ctx, nil), "painel nil", "a data: o painel")
for _, x in ipairs(got) do T.eq(type(x.id), "string", "só o nome fica guardado") end
_, by = draw("today", 520, 660, { weather = false })
T.eq(by.weather, nil, "sem o clima no cartão: sem a região")
local sum = Shelf.summary(plug, now)
T.eq(sum.tasks[1], "Regar as plantas", "o resumo segue com os títulos")
-- old Bookshelf, without regions
D.reset()
T.ok(pcall(Cards.spec("tasks", ".").render, { width = 300, height = 200, scale = 100 }), "sem set_tap_regions: sem erro")

---------------------------------------------------------------------------
T.suite("7.33: Contagem regressiva vazia")
plug:setSetting("countdown_list", nil)
local E = { rows = 9, cols = 40, level = "list" }
local m = D.dates.model(plug, {}, E, now)
T.eq(m.empty .. "|" .. m.empty_hint, "Nenhuma data|Toque para cadastrar", "o texto curto")
for _, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l); T.ok(D.dates.model(plug, {}, E, now).empty_hint ~= "Toque para cadastrar", l .. ": traduzido")
end
I18n.setLanguage("pt")
local shown
local show = UIManager.show
UIManager.show = function(_, w) shown = w end
opened = nil
Cards.spec("dates", ".").on_tap({})
T.ok(shown and tostring(shown.title):find("Data e nome", 1, true) ~= nil, "vazia: abre o cadastro")
T.eq(opened, nil, "e não o painel")
shown.getInputText = function() return "25/12/2026 Viagem" end
UIManager.close = function() end
shown.buttons[1][2].callback()
T.eq((plug:getSetting("countdown_list") or {})[1].title, "Viagem", "gravada")
UIManager.show = show
Cards.spec("dates", ".").on_tap({})
T.eq(opened, "painel nil", "com datas: o toque de sempre")

---------------------------------------------------------------------------
T.suite("7.33: trocar o cartão da estante")
local order = {}
package.loaded["lib/bookshelf_book_repository"] = { invalidateProgressCache = function(p) order[#order + 1] = "avisa " .. type(p) end }
Kit.setOnHomeShelf = function(key, on) order[#order + 1] = key .. " " .. tostring(on); return true end
Shelf.setOnHomeShelf(false, "repouso_tasks"); Shelf.setOnHomeShelf(true, "repouso_weather")
T.eq(table.concat(order, ", "), "repouso_tasks false, avisa string, repouso_weather true", "avisa antes de pôr, para ele reler a estante")
package.loaded["lib/bookshelf_book_repository"] = nil
T.ok(Shelf.setOnHomeShelf(true, "repouso_weather"), "sem o módulo do Bookshelf: segue")
os.time = real_time -- luacheck: ignore
