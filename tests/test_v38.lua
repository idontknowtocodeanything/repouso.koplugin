-- 3.8: o painel (aberto por você) e a tela de descanso (Kindle bloqueado)
-- escolhem as seções separadamente.
local T = require("testlib")
local S = require("stubs")
local dir = S.dir .. "/v38"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("seções por modo")
T.ok(plug:shows("standby", "weather") and plug:shows("screensaver", "weather"), "de início, as duas mostram o clima")
plug:setHiddenIn("screensaver", "weather", true)
T.ok(plug:shows("standby", "weather"), "painel continua com o clima")
T.ok(not plug:shows("screensaver", "weather"), "tela de descanso sem o clima")
T.ok(plug:buildContext("standby").show_weather, "contexto do painel: clima")
T.ok(not plug:buildContext("screensaver").show_weather, "contexto bloqueado: sem clima")
plug:setHiddenIn("standby", "books", true)
T.ok(not plug:buildContext("standby").show_books, "painel sem livros")
T.ok(plug:buildContext("screensaver").show_books, "tela de descanso com livros")
plug:setHiddenIn("standby", "stats", true)
T.eq(plug:buildContext("standby").daily_goal_min, 0, "painel sem estatísticas: sem meta")
plug:setSetting("show_weather", false)
T.ok(not plug:shows("standby", "weather"), "desligado no geral: some dos dois")
plug:setSetting("show_weather", nil)
plug:setHiddenIn("screensaver", "weather", false)
plug:setHiddenIn("standby", "books", false)
plug:setHiddenIn("standby", "stats", false)
T.eq(plug:getSetting("hide_on_lock"), nil, "nada escondido: sem tabela guardada")
T.eq(plug:getSetting("hide_on_panel"), nil, "idem no painel")

T.suite("menu das seções")
local item = plug:sectionsMenu("screensaver", "O que aparece na tela de descanso")
T.eq(#item.sub_item_table, #Main.SECTIONS, "uma linha por seção")
local weather = item.sub_item_table[1]
T.ok(weather.checked_func(), "clima marcado")
weather.callback()
T.ok(not weather.checked_func() and plug:shows("standby", "weather"), "desmarcar vale só para a tela de descanso")
plug:setSetting("show_weather", false)
T.ok(not weather.enabled_func(), "desligado no geral: cinza")
plug:setSetting("show_weather", nil)
weather.callback()

T.suite("exportar leva as seções")
local keys = {}
for _, k in ipairs(Main.exportKeys()) do keys[k] = true end
T.ok(keys.hide_on_panel and keys.hide_on_lock, "as duas listas vão para o arquivo")
os.execute("rm -rf '" .. dir .. "'")
