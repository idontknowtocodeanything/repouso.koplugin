-- Popups: clima e agenda.
local T = require("testlib")
local S = require("stubs")
local Popup = require("repouso_popup")
local Panels = require("repouso_panels")
local V = require("repouso_view")

local c = V.palette(false)
local now = os.time{ year = 2026, month = 12, day = 11, hour = 21 }
local function day(d) return os.time{ year = 2026, month = 12, day = d, hour = 12 } end
local plugin = {
    settings = { weather_lat = -23.5 },
    getSetting = function(self, k) return self.settings[k] end,
    isDarkRender = function() return false end,
}

T.suite("clima")
S.icons = {}
local data = { fetched_at = now, current = { temp = 24.4, feels = 26, humidity = 78, code = 2, wind = 12 },
    daily = {} }
for i = 0, 6 do
    table.insert(data.daily, { date = day(11 + i), code = ({ 2, 61, 95, 0, 3, 45, 71 })[i + 1],
        tmax = 27 + i, tmin = 18, pop = i * 10 })
end
local w = Popup.contentWidth()
local g = Panels.weatherContent(plugin, w, c, data, now)
T.ok(g:getSize().h > 0, "monta")
local names = {}
for _, f in ipairs(S.icons) do names[#names + 1] = f:match("([^/]+)%.svg$") end
local joined = table.concat(names, ",")
T.ok(joined:find("parcial", 1, true), "ícone do tempo atual")
T.ok(joined:find("trovoada", 1, true) and joined:find("neve", 1, true), "ícones dos próximos dias")
T.ok(joined:find("gota", 1, true), "ícone de chuva")
local pages = Popup.paginate(g, Popup.contentHeight(), w)
T.ok(#pages >= 1, "paginação")
for _, pg in ipairs(pages) do T.ok(pg:getSize().h <= Popup.contentHeight(), "página cabe") end
T.ok(Panels.weatherContent(plugin, w, c, nil, now):getSize().h > 0, "sem dados: mensagem")

T.suite("agenda")
local events = {}
for i = 1, 30 do
    table.insert(events, { summary = "Evento " .. i, location = i % 3 == 0 and "Sala 2" or nil,
        start = now + i * 5 * 3600, finish = now + i * 5 * 3600 + 3600, calendar = "Pessoal" })
end
local items = Panels.agendaItems(plugin, w, c, events, now)
local apages = Popup.paginate(items, Popup.contentHeight(), w)
T.ok(#apages > 1, "muitos eventos: várias páginas")
for _, pg in ipairs(apages) do T.ok(pg:getSize().h <= Popup.contentHeight(), "página cabe") end
T.eq(#Panels.agendaItems(plugin, w, c, {}, now), 1, "vazia: uma mensagem")

T.suite("agenda de tamanho fixo")
local UIm = require("ui/uimanager")
local function frameHeight(p) return p.frame:getSize().h end
local many = Popup:new{ title = "Agenda", colors = c, fixed = true,
    pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true) }
T.ok(#many.pages > 1, "várias páginas")
local h1 = frameHeight(many)
many:goPage(2)
T.eq(frameHeight(many), h1, "página 2 do mesmo tamanho")
many:goPage(#many.pages)
T.eq(frameHeight(many), h1, "última página do mesmo tamanho")
local few = Popup:new{ title = "Agenda", colors = c, fixed = true,
    pages = Popup.paginate(Panels.agendaItems(plugin, w, c, { events[1] }, now), Popup.fixedBodyHeight(), w, true) }
T.eq(frameHeight(few), h1, "com um evento só, mesmo tamanho")
for _, pg in ipairs(many.pages) do T.ok(pg:getSize().h <= Popup.fixedBodyHeight(), "página cabe no corpo fixo") end

T.suite("janelas abertas do painel aparecem por cima")
local Screen = require("repouso_screen")
T.ok(not Screen.modal, "painel não é modal (caixas de texto e Wi-Fi ficam visíveis)")

T.suite("janela de um dia (toque no mês)")
local function allTexts(x, out, d)
    out = out or {}; d = d or 0
    if type(x) ~= "table" or d > 60 then return out end
    if type(x) == "table" and x.widget then allTexts(x.widget, out, d + 1) end
    if type(x.text) == "string" then out[#out + 1] = x.text end
    for _, ch in ipairs(x) do allTexts(ch, out, d + 1) end
    return out
end
local tomorrow_ev = { summary = "Limpar a liteira", start = now + 86400, finish = now + 86400 + 1800, calendar = "Pessoal" }
local week_txt = table.concat(allTexts(Panels.agendaItems(plugin, w, c, { tomorrow_ev }, now)), "|")
T.ok(week_txt:find("sem eventos", 1, true), "agenda da semana: dias livres aparecem")
local day_txt = table.concat(allTexts(Panels.agendaItems(plugin, w, c, { tomorrow_ev }, now, nil, { single_day = true })), "|")
T.ok(not day_txt:find("sem eventos", 1, true), "um dia só: sem as linhas dos outros dias")
T.ok(day_txt:find("Limpar a liteira", 1, true), "um dia só: o evento aparece")
local long = Popup:new{ title = "quarta-feira, 13 de dezembro", colors = c, fixed = true,
    pages = Popup.paginate({}, Popup.fixedBodyHeight(), w, true) }
local tw
local function findTitle(x, d)
    if type(x) ~= "table" or d > 60 or tw then return end
    if x.text == "quarta-feira, 13 de dezembro" then tw = x; return end
    for _, ch in ipairs(x) do findTitle(ch, d + 1) end
end
findTitle(long.frame, 0)
T.ok(tw and tw.max_width > Popup.contentWidth() * 0.8, "sem subtítulo: título usa a largura toda")
