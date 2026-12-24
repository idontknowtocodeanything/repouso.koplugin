-- 3.10.1: correções da revisão.
local T = require("testlib")
local S = require("stubs")
local dir = S.dir .. "/v3101"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("\"Amanhã\" reaproveita a agenda já expandida")
local CS = require("repouso_calendarstore")
local orig = CS.upcoming
local asked = {}
CS.upcoming = function(_, _, days) asked[#asked + 1] = days; return {} end
plug:setSetting("days_ahead", 7)
plug:tomorrowText(os.time{ year = 2030, month = 3, day = 10, hour = 22 })
T.eq(asked[#asked], 7, "mesmos dias da agenda (mesmo cache)")
plug:setSetting("days_ahead", 1)
plug:tomorrowText(os.time{ year = 2030, month = 3, day = 10, hour = 22 })
T.eq(asked[#asked], 2, "agenda de 1 dia: pelo menos 2")
plug:setSetting("days_ahead", nil)
plug:morningData(os.time{ year = 2030, month = 3, day = 10, hour = 7 })
T.eq(asked[#asked], 7, "resumo da manhã também")
asked = {}
plug:setSetting("days_ahead", 1); plug:setSetting("show_tomorrow", true)
plug:warmCaches()
T.ok(asked[1] == 1 and asked[2] == 2, "pré-cálculo prepara os 2 dias da noite")
plug:setSetting("days_ahead", nil); plug:setSetting("show_tomorrow", nil)
CS.upcoming = orig

T.suite("bateria: ruído do sensor não zera")
local log = Main.addBatterySample({}, 0, 80, false)
log = Main.addBatterySample(log, 7200, 81, false)
T.eq(#log, 2, "+1%: continua contando")
log = Main.addBatterySample(log, 14400, 90, false)
T.eq(#log, 1, "+10%: recarregou, recomeça")

T.suite("tema: o que se vê, com o modo noturno")
S.settings.night_mode = true
plug:setSetting("theme", "auto")
T.eq(plug:toggleTheme(), false, "automático + modo noturno (escuro na tela) → claro")
T.eq(plug:getSetting("theme"), "light", "guardado claro")
T.eq(plug:toggleTheme(), true, "→ escuro")
S.settings.night_mode = nil
plug:setSetting("theme", nil)

T.suite("menu que não carrega não derruba o plugin")
local src = io.open("main.lua"):read("*a")
T.ok(src:find('pcall(function() require("repouso_menu")(Dashboard) end)', 1, true), "carregado com proteção")

T.suite("toque longo: painel fechado durante o download")
local Screen = require("repouso_screen")
local rendered = 0
local scr = setmetatable({ static = false, render = function() rendered = rendered + 1 end,
    hitAt = function() return nil end,
    plugin = setmetatable({ standby_screen = nil, refreshAll = function(_, _, cb) cb() end }, { __index = plug }) },
    { __index = Screen })
Screen.onHoldRefresh(scr, nil, { pos = { x = 1, y = 1 } })
T.eq(rendered, 0, "não redesenha uma tela fechada")
os.execute("rm -rf '" .. dir .. "'")
