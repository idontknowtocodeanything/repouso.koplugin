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
T.ok(not plug:hiddenIn("screensaver", "weather") and not plug:hiddenIn("standby", "books"), "desfeito: volta a aparecer")

T.suite("seções por tela (7.0: escolhidas pelo modo)")
plug:setSectionShown("screensaver", "weather", false)
T.ok(not plug:shows("screensaver", "weather") and plug:shows("standby", "weather"), "desligar vale só para a tela de descanso")
plug:setSectionShown("standby", "weather", false)
T.eq(plug:getSetting("show_weather"), false, "nenhuma tela mostra: o clima desliga no geral (nada a baixar)")
plug:setSectionShown("screensaver", "weather", true)
T.ok(plug:getSetting("show_weather") and plug:shows("screensaver", "weather") and not plug:shows("standby", "weather"),
    "ligar numa tela liga o geral só para ela")
plug:setSectionShown("standby", "weather", true)
T.ok(plug:shows("standby", "weather") and plug:shows("screensaver", "weather"), "e de volta nas duas")

T.suite("exportar leva as seções")
local keys = {}
for _, k in ipairs(Main.exportKeys()) do keys[k] = true end
T.ok(keys.hide_on_panel and keys.hide_on_lock, "as duas listas vão para o arquivo")
os.execute("rm -rf '" .. dir .. "'")
