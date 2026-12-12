-- Popups: clima, agenda e contagem regressiva.
local T = require("testlib")
local S = require("stubs")
local Popup = require("repouso_popup")
local Panels = require("repouso_panels")
local V = require("repouso_view")

local c = V.palette(false)
local now = os.time{ year = 2026, month = 12, day = 11, hour = 21 }
local function day(d) return os.time{ year = 2026, month = 12, day = d, hour = 12 } end
local plugin = {
    settings = { countdown_keyword = "#contagem", weather_lat = -23.5 },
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

T.suite("contagem regressiva")
local Extras = require("repouso_extras")
local list = Extras.Countdown.all(
    { { title = "Viagem", date = "2027-01-03" }, { title = "Passou", date = "2026-11-01" } },
    { { summary = "Prova #contagem", start = day(20), calendar = "Trabalho" } },
    "#contagem", now, true)
T.eq(#list, 3, "manuais, da agenda e encerradas")
T.eq(list[1].title, "Prova", "a mais próxima primeiro")
T.eq(list[3].days < 0, true, "encerradas no fim")
local tapped
local rows = Panels.countdownRows(plugin, w, c, list, function(it) tapped = it end)
T.ok(#rows >= 3, "linhas")
local row
for _, r in ipairs(rows) do if r.callback then row = r break end end
row:onTap()
T.eq(tapped and tapped.title, "Prova", "toque na linha")
T.eq(#Panels.countdownRows(plugin, w, c, {}, function() end), 1, "vazia: explicação")
T.eq(Panels.longDate(os.time{ year = 2027, month = 1, day = 3, hour = 12 }), "domingo, 03-01-2027", "data DD-MM-AAAA")

T.suite("data DD-MM-AAAA")
local S2 = require("stubs")
local P2 = require("repouso_panels")
local chosen
local popup, dw, mw, yw = P2.pickDate("Data", os.time{ year = 2027, month = 1, day = 31, hour = 12 }, function(t) chosen = t end)
local row = popup.pages[1][2][1]
T.ok(row[1] == dw and row[3] == mw and row[5] == yw, "ordem dia – mês – ano")
mw.value = 2; mw.picker_updated_callback(2)
T.eq(dw:getValue(), 28, "dia ajustado ao mês")
for _, b in ipairs(popup.buttons) do if b.text == "Escolher" then b.callback(popup) end end
T.eq(os.date("%d-%m-%Y", chosen), "28-02-2027", "data escolhida")
