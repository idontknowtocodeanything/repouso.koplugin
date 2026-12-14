-- 6.0.3: o tempo que falta do livro explicado ("no seu ritmo" e a conta
-- nos detalhes) e o painel que não bloqueia também no Kindle.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Extras = require("repouso_extras")
local Stats = Extras.Stats
local UIManager = require("ui/uimanager")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("6.0.3: média por página junto do tempo que falta")
local day = os.date("%Y-%m-%d")
Stats._cache = { today_secs = 600, streak = 2, avg_daily_secs = 700 }
Stats._cache_key = day .. "|x"
Stats._books = { abcd = { at = os.time(), cap = 120, avg_time = 72 } }
local r = Stats.get({ cache_only = true, md5 = "abcd", pages = 600, percent = 0.0 })
T.eq(r and r.left_secs, 72 * 600, "tempo que falta")
T.eq(r and r.page_secs, 72, "e a média por página usada na conta")
T.eq(Stats.daysToFinish(r.left_secs, 700), 62, "dias: o que falta ÷ a média diária das 2 semanas")
Stats._cache, Stats._cache_key, Stats._books = nil, nil, {}

T.suite("6.0.3: \"~12 h · ~64 dias no seu ritmo\"")
local V = require("repouso_view")
local f = require("ui/font"):getFace("cfont", 20)
local book = { left_text = "faltam ~12 h · ~64 dias no seu ritmo",
    left_variants = { "faltam ~12 h · ~64 dias no seu ritmo", "~12 h · ~64 dias no seu ritmo", "~12 h · ~64 dias" } }
T.eq(V.leftText(book, f, 2000), "faltam ~12 h · ~64 dias no seu ritmo", "largo: a forma completa")
local mid = V.leftText(book, f, 320)
T.ok(mid ~= book.left_variants[1], "estreito: uma forma mais curta (" .. tostring(mid) .. ")")
T.eq(V.leftText(book, f, 10), "~12 h · ~64 dias", "muito estreito: a mais curta")
T.eq(V.leftText({ left_text = "faltam ~3 h" }, f, 10), "faltam ~3 h", "sem ritmo: só o tempo")

T.suite("6.0.3: a conta nos detalhes do livro")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local pc = V.palette(false)
local texts = {}
local function scan(w)
    if type(w) ~= "table" then return end
    if type(w.text) == "string" then texts[#texts + 1] = w.text end
    for _, ch in ipairs(w) do scan(ch) end
end
scan(Panels.bookContent(Popup.contentWidth(), pc, { title = "Livro", percent = 0.3,
    pace = { left_secs = 12 * 3600, page_secs = 72, avg_daily_secs = 11 * 60, days_left = 64 } }))
local all = table.concat(texts, "\n")
T.ok(all:find("PARA TERMINAR", 1, true), "seção Para terminar")
T.ok(all:find("1 min 12 s por página", 1, true), "a média por página do livro")
T.ok(all:find("11 min de leitura por dia", 1, true), "o ritmo das 2 semanas")
T.ok(all:find("~64 dias", 1, true), "e os dias")
texts = {}
scan(Panels.bookContent(Popup.contentWidth(), pc, { title = "Livro", pace = { left_secs = 3600, avg_daily_secs = 60 } }))
T.ok(table.concat(texts, "\n"):find("5 min ou mais", 1, true), "sem ritmo suficiente: diz por que não há dias")

T.suite("6.0.3: painel aberto não bloqueia (Kindle)")
local Screen = require("repouso_screen")
local Widget = { getSize = function() return { w = 600, h = 800 } end, free = function() end, paintTo = function() end }
local pings = 0
UIManager.event_hook = { execute = function(_, name) if name == "InputEvent" then pings = pings + 1 end end }
local function panel(keep)
    plug:setSetting("keep_awake", keep)
    pings = 0
    local fake = setmetatable({
        buildView = function() return setmetatable({}, { __index = Widget }) end,
        whenIdle = function() end, isDarkRender = function() return false end, diag = {},
    }, { __index = plug })
    local scr = Screen:new{ plugin = fake, mode = "standby" }
    scr:onShow()
    for _ = 1, 20 do scr:onTick() end
    local paused = require("pluginshare").pause_auto_suspend
    scr:onCloseWidget()
    return pings, paused, require("pluginshare").pause_auto_suspend
end
local n, paused, after = panel("always")
T.ok(n >= 20, "nunca bloquear: avisa o KOReader a cada minuto (" .. n .. ")")
T.eq(paused, true, "e pausa a suspensão automática")
T.eq(after, false, "ao fechar o painel, tudo volta ao normal")
n = panel("never")
T.eq(n, 0, "bloquear como o KOReader: nenhum aviso")
S.charging = false
n = panel("charging")
T.eq(n, 0, "não bloquear na tomada, fora da tomada: nenhum aviso")
S.charging = true
n = panel("charging")
T.ok(n >= 20, "na tomada: avisa")
S.charging = nil
UIManager.event_hook = nil
plug:setSetting("keep_awake", nil)

T.suite("6.0.3: ajuste no menu principal")
local items = {}
plug:addToMainMenu(items)
local found
for _, mi in ipairs(items.repouso and items.repouso.sub_item_table or {}) do
    local t = type(mi.text_func) == "function" and mi.text_func() or mi.text
    if tostring(t):find("^Painel aberto") then found = t end
end
T.eq(found, "Painel aberto: não bloqueia na tomada", "na frente do menu, com o valor de início")

T.suite("6.0.3: bloco do clima mais legível")
V.palette(false)
local function wtexts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, c in ipairs(x) do walk(c, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local wnow = os.time({ year = 2027, month = 3, day = 10, hour = 21, min = 47 })
local function wday(k) return os.time({ year = 2027, month = 3, day = 10 + k, hour = 12 }) end
local wctx = { now = wnow, weather_city = "Cidade", forecast_days = 3,
    weather = { fetched_at = wnow, current = { temp = 24, code = 2, feels = 26, humidity = 78 },
        daily = { { date = wday(0), code = 2, tmax = 27, tmin = 19, pop = 40 },
            { date = wday(1), code = 80, tmax = 28, tmin = 20, pop = 65 },
            { date = wday(2), code = 95, tmax = 25, tmin = 19, pop = 80 },
            { date = wday(3), code = 0, tmax = 26, tmin = 19, pop = 5 } } } }
local wp = V._buildWeatherPanel(wctx, 240)
local wt = wtexts(wp)
T.ok(wt:find("28°", 1, true) and wt:find(" 20°", 1, true) and not wt:find("° / ", 1, true), "dias: máxima e mínima sem a barra")
T.ok(wt:find(" 65%", 1, true) and not wt:find("chuva 65%", 1, true), "dias: gota + chance de chuva")
T.ok(wt:find("\nAmanhã", 1, true) and wt:find("\nSex", 1, true) and not wt:find("\nsex", 1, true), "dias com a primeira letra maiúscula")
local sep
local function findLine(x, d)
    if type(x) ~= "table" or d > 60 or sep then return end
    if rawget(x, "background") and x.dimen and x.dimen.w == 240 then sep = rawget(x, "background") end
    for _, c in ipairs(x) do findLine(c, d + 1) end
end
findLine(wp, 0)
T.ok(sep and not rawequal(sep, V.C.BG), "filete sobre os próximos dias visível (antes tinha a cor do fundo)")
local hs, hb = {}, math.floor(wnow / 3600) * 3600
for i = 1, 14 do hs[i] = { time = hb + (i - 1) * 3600, temp = 18 + i % 6, pop = (i * 13) % 90, code = 2 } end
wctx.weather.hourly, wctx.weather_graph = hs, true
local gt = wtexts(V._buildWeatherPanel(wctx, 240))
T.ok(gt:find("próximas 12 h", 1, true), "gráfico por hora")
local hours, temps = 0, 0
for line in gt:gmatch("[^\n]+") do
    if line:match("^%d%dh$") then hours = hours + 1 end
    if line:match("^%d+°$") then temps = temps + 1 end
end
T.ok(hours >= 4 and temps >= hours, "gráfico: temperatura sobre cada hora marcada (" .. hours .. " horas)")
wctx.weather.hourly, wctx.weather_graph = nil, nil
V.icons_enabled = false
T.ok(wtexts(V._buildWeatherPanel(wctx, 240)):find("chuva 65%", 1, true), "sem ícones: volta \"chuva 65%\"")
V.icons_enabled = true
