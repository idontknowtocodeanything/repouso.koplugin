-- 7.31: texts in three languages, empty screens without dimmed buttons and the due date with the same name
local T = require("testlib")
require("stubs")
local I18n = require("repouso_i18n")
local Dashboard = require("main")
local Panels = require("repouso_panels")
local UIM = require("ui/uimanager")
local dir = TESTDIR .. "/v7310_design"
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "'")

local function texts(w)
    local out, seen = {}, {}
    local function walk(x)
        if type(x) ~= "table" or seen[x] then return end
        seen[x] = true
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for k, v in pairs(x) do if type(v) == "table" and k ~= "plugin" and k ~= "show_parent" then walk(v) end end
    end
    walk(w)
    return table.concat(out, "|")
end
T.suite("7.31: nada em português nas telas em inglês e espanhol")
for _, k in ipairs({ "Dia livre: nenhum evento hoje.", "… e mais %d", "(sem título)", "O registro está vazio.",
    "Apagar registro", "Salvar relatório", "Registro do Repouso", "tracejado: a meta do dia", "Prazo" }) do
    for _, lang in ipairs({ "en", "es" }) do
        I18n.setLanguage(lang)
        T.ok(I18n.T(k) ~= k, lang .. ": " .. k)
    end
end
I18n.setLanguage("en")
local items = Panels.morningItems(480, { bg = 0, text = 1, muted = 1, line = 1 }, { events = {}, tasks = {}, today = { tmax = 20, tmin = 10 } })
local all = texts(items)
T.ok(all:find("Free day", 1, true) and not all:find("TIME", 1, true), "Bom dia: o dia livre, e o clima não é TIME")
I18n.setLanguage("pt")

T.suite("7.31: tarefa sem hora no relógio de mesa: Prazo")
local Day = require("repouso_standday")
local now = os.time{ year = 2026, month = 12, day = 11, hour = 10 }
local scr = { events = function() return {
    { summary = "Regar", start = now - 36000, all_day = true, is_task = true },
    { summary = "Feira", start = now - 36000, all_day = true },
} end, plugin = {} }
local ok, m = pcall(Day.model, scr, now)
T.ok(ok, tostring(m))
local lead = {}
for _, e in ipairs(ok and m.events or {}) do lead[e.text] = e.lead end
T.eq(tostring(lead.Regar) .. "|" .. tostring(lead.Feira), "Prazo|Dia todo", "o mesmo nome das outras telas")

T.suite("7.31: janelas sem botões apagados")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end }, handleEvent = function() end } }
local old = plug:getSetting("ics_dir")
plug:setSetting("ics_dir", dir)
local pop = Panels.showPlugins(plug)
for _, b in ipairs(pop.buttons) do T.ok(b.enabled ~= false, "Dos seus plugins: " .. tostring(b.text)) end
UIM:close(pop)
local RSS = require("repouso_rss")
local real = RSS.groups
RSS.groups = function() return { { title = "Cultura", feeds = {} } }, "feeds.txt" end
plug.newsConfigured = function() return false end
pop = Panels.showNews(plug)
RSS.groups = real
local names = {}
for i, b in ipairs(pop.buttons) do names[i] = b.text end
T.eq(table.concat(names, "|"), "Grupos|Salvas", "sem grupo escolhido: só o que dá para fazer")
UIM:close(pop)

T.suite("7.31: alvos de toque")
local Style = require("repouso_style")
T.ok(Style.TOUCH_MIN >= 54, "alvo mínimo de 54 px")
local V = require("repouso_view")
local ctx = plug:buildContext("standby")
ctx.panel_page = "today"
local view = V.build(ctx)
local tops = 0
for _, h in ipairs(view.repouso_hits or {}) do
    if h.to_top then
        tops = tops + 1
        h:_mark(36, 36)
        T.ok(h.hit.y == 0 and h.hit.h >= 54, "a linha do alto responde até a borda da tela: " .. h.hit.h)
    end
end
T.ok(tops > 0, "bateria ou atualizado no alto")
local list = { { title = "Reforma da varanda", total = 3, done = 1, contexts = {} } }
for _, it in ipairs(Panels.projectItems and Panels.projectItems(480, { bg = 0, text = 1, muted = 1, line = 1 }, list, function() end) or {}) do
    if it.tap_callback then T.ok(it:getSize().h >= Style.px(48), "projeto: linha de 48 px") end
end
plug:setSetting("ics_dir", old)
