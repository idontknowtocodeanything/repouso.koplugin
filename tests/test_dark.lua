-- Tema escuro: nenhum texto pode ficar com o fundo branco padrão do KOReader.
-- (O TextBoxWidget pinta um retângulo com `bgcolor`, branco se não for dado,
-- e os botões da ButtonTable têm fundo branco e texto preto fixos.)
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local Popup = require("repouso_popup")
local Panels = require("repouso_panels")
local Extras = require("repouso_extras")
local Blitbuffer = require("ffi/blitbuffer")

local now = os.time{ year = 2026, month = 12, day = 11, hour = 13, min = 50 }
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h, min = m or 0 } end
local evs = {
    { summary = "Reunião de equipe com um título bem comprido para quebrar a linha", location = "Sala 2",
      calendar = "Trabalho", start = at(11, 14), finish = at(11, 15) },
    { summary = "Feira do livro", calendar = "Pessoal", start = at(12, 0), finish = at(13, 0), all_day = true },
}
local function day(d) return os.time{ year = 2026, month = 12, day = d, hour = 12 } end
local weather = { fetched_at = now, current = { temp = 24, feels = 26, humidity = 78, code = 2, wind = 12 },
    daily = { { date = day(11), code = 2, tmax = 27, tmin = 19, pop = 40 }, { date = day(12), code = 80, tmax = 28, tmin = 20, pop = 65 },
              { date = day(13), code = 95, tmax = 25, tmin = 18, pop = 80 }, { date = day(14), code = 0, tmax = 26, tmin = 19, pop = 5 } } }

local function ctx(dark)
    return { mode = "standby", now = now, events = evs, days_ahead = 7, max_events = 8, show_location = true,
        books = { { file = "/l/1.epub", title = "Um título de livro sem capa bem comprido", author_text = "Autora", reason = "Quero ler" } },
        current_book = { file = "/l/0.epub", title = "Livro atual com nome longo o bastante", author_text = "Autor", percent = 0.5, left_text = "~2 h" },
        show_covers = true, getCover = function() end, show_battery = true, dark = dark,
        clock_size = "medium", clock_bold = true, show_weather = true, weather = weather, weather_city = "São Paulo", forecast_days = 3,
        stats = { today_secs = 600, streak = 3 }, daily_goal_min = 30,
        today_line = Extras.Agenda.todayLine(evs, now), reminder = Extras.Agenda.reminder(evs, now, 15),
        quote = { text = "Toda chuva começa longe, numa nuvem que ninguém viu passar, e chega sem pedir licença.", title = "Livro" } }
end

local function check(label, expect_bg, allowed)
    T.ok(#S.textboxes > 0, label .. ": há textos de várias linhas")
    local bad = 0
    for _, tb in ipairs(S.textboxes) do
        -- 5.6: cores são cdata; nunca comparar com nil
        local ok = tb.bgcolor and (tb.bgcolor == expect_bg or (allowed and tb.bgcolor == allowed)) or false
        if not ok then bad = bad + 1 end
    end
    T.eq(bad, 0, label .. ": todos os textos com o fundo do tema")
end

T.suite("painel no escuro")
local dark = V.palette(true)
S.textboxes = {}
V.build(ctx(true))
check("tela escura", Blitbuffer.COLOR_BLACK, dark.placeholder)
local placeholder_ok = false
for _, tb in ipairs(S.textboxes) do if tb.bgcolor == dark.placeholder then placeholder_ok = true end end
T.ok(placeholder_ok, "título na capa sem imagem usa o fundo da capa")

T.suite("tela clara continua igual")
local light = V.palette(false)
S.textboxes = {}
V.build(ctx(false))
check("tela clara", Blitbuffer.COLOR_WHITE, light.placeholder)

T.suite("janelas no escuro")
local c = V.palette(true)
local plugin = { settings = { weather_lat = -23.5 }, getSetting = function(self, k) return self.settings[k] end,
    isDarkRender = function() return true end }
local w = Popup.contentWidth()
S.textboxes = {}
Panels.weatherContent(plugin, w, c, weather, now)
Panels.weatherContent(plugin, w, c, nil, now)
Panels.agendaItems(plugin, w, c, evs, now)
Panels.agendaItems(plugin, w, c, {}, now)
Panels.bookContent(w, c, { title = "Título longo de um livro para quebrar", author = "Autor", percent = 0.3,
    quote = "Um grifo qualquer que ocupa mais de uma linha na janela do livro." })
check("janelas", c.bg)

T.suite("botões das janelas no escuro")
S.last_button_rows = nil
Popup:new{ title = "X", colors = c, pages = { require("ui/widget/verticalspan"):new{ width = 1 } },
    buttons = { { text = "Atualizar", callback = function() end }, { text = "Fechar", close = true, callback = function() end } } }
local rows = S.last_button_rows
T.ok(rows and #rows >= 1, "rodapé com botões")
local all_dark = true
for _, r in ipairs(rows or {}) do for _, b in ipairs(r) do if b.background ~= c.bg then all_dark = false end end end
T.ok(all_dark, "cada botão recebe o fundo escuro")
local fake = { container = { { { label_widget = { fgcolor = 0 }, frame = { background = 255 }, enabled = true },
                               { label_widget = { fgcolor = 0 }, frame = { background = 255 }, enabled = false } } } }
Popup.darkenButtons(fake, c)
local b1, b2 = fake.container[1][1], fake.container[1][2]
T.ok(b1.label_widget.fgcolor == c.text and b1.frame.background == c.bg, "texto claro sobre fundo escuro")
T.eq(b2.label_widget.fgcolor, c.line, "botão desativado em cinza")
S.last_button_rows = nil
Popup:new{ title = "X", colors = V.palette(false), pages = { require("ui/widget/verticalspan"):new{ width = 1 } },
    buttons = { { text = "Fechar", callback = function() end } } }
T.eq(S.last_button_rows[1][1].background, nil, "no claro, botões padrão do KOReader")

T.suite("capas nunca liberadas enquanto podem estar na tela")
local BookAdvisor = require("repouso_bookadvisor")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
local freed = 0
local orig_cover, orig_sugg, orig_cur = BookAdvisor.getCover, plug.suggestions, plug.currentAndExclude
BookAdvisor.getCover = function(f) return { file = f, free = function() freed = freed + 1 end } end
local lists = { { { file = "/l/a.epub", title = "A" } }, { { file = "/l/b.epub", title = "B" } } }
local n = 0
plug.suggestions = function() n = n + 1; return lists[(n - 1) % 2 + 1] end
plug.currentAndExclude = function() return { file = "/l/atual.epub", title = "Atual" }, {} end
plug.standby_screen = nil
local built = 0
for _ = 1, 4 do if pcall(plug.buildView, plug, "screensaver") then built = built + 1 end end
T.eq(built, 4, "tela montada 4 vezes")
T.eq(freed, 0, "trocar as sugestões não libera a imagem de nenhuma capa")
BookAdvisor.getCover, plug.suggestions, plug.currentAndExclude = orig_cover, orig_sugg, orig_cur
