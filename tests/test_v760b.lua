-- 7.6.0: modo Folha (layout do EinkDashboard) e letra com serifa.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local View = require("repouso_view")

T.suite("7.6.0: modo Folha")
local m = Dashboard.MODE_BY_KEY.sheet
T.ok(m and m.set.lock_template == "sheet", "modo Folha existe")
T.eq(Dashboard.PANEL_TEMPLATES.sheet, "sheet", "painel usa o modelo Folha")
T.eq(Dashboard.guessMode(function(k) return k == "lock_template" and "sheet" or nil end), "sheet", "guessMode")
do
    Dashboard._pending_mode = nil
    local store = { data = {} }
    function store:readSetting(k) return self.data[k] end
    function store:saveSetting(k, v) self.data[k] = v end
    function store:delSetting(k) self.data[k] = nil end
    Dashboard.migrateLater(store, 13)
    T.eq(Dashboard._pending_mode, "sheet", "quem vem da 7.5 passa para a Folha")
    Dashboard._pending_mode = nil
end

local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end
local now = os.time{ year = 2026, month = 12, day = 22, hour = 7, min = 30 }
local ctx = { now = now, mode = "standby", template = "sheet", locked_clock = "clock", show_agenda = true,
    weather_city = "Cidade Exemplo, BR",
    weather = { current = { temp = 12.2, code = 2, humidity = 68, wind = 9 },
        daily = { { date = now, tmax = 15, tmin = 8 } } },
    events = { { start = now + 90 * 60, finish = now + 150 * 60, summary = "Reunião de equipe" } },
    sheet_tasks = { { title = "Devolver os livros" }, { title = "Regar a planta" } } }
local ok, g = pcall(View._buildSheetTemplate, ctx, 560, 740)
T.ok(ok and g, "monta")
local all = ok and table.concat(texts(g), "|") or ""
T.ok(all:find("07:30", 1, true), "relógio")
T.ok(all:find("Cidade Exemplo", 1, true) and not all:find(", BR", 1, true), "cidade sem o país")
T.ok(all:find("12°", 1, true) and all:find("Máx 15°", 1, true) and all:find("Umidade 68%", 1, true), "clima com números")
T.ok(all:find("09:00", 1, true) and all:find("Reunião de equipe", 1, true), "agenda: hora e título")
T.ok(all:find("1.", 1, true) and all:find("Regar a planta", 1, true), "tarefas numeradas")
T.ok(g:getSize().h <= 740, "cabe na altura")
local small = pcall(View._buildSheetTemplate, ctx, 560, 200)
T.ok(small, "altura pequena: não quebra")
ctx.weather, ctx.events, ctx.sheet_tasks = nil, {}, nil
T.ok(pcall(View._buildSheetTemplate, ctx, 560, 740), "sem dados: não quebra")

T.suite("7.6.0: letra com serifa")
View.font_family = "ui"
local r1 = View.resolveFonts()
T.ok(not r1:find("Serif"), "a do KOReader quando escolhida")
View.font_family = nil
