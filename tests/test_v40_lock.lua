-- 4.0: se repouso_lock.lua não carregar, o plugin continua (o Kindle bloqueia
-- com a imagem do KOReader).
local T = require("testlib")
require("stubs")
package.loaded["repouso_lock"] = function() error("arquivo quebrado") end
local Main = require("main")
T.suite("tela de descanso que não carrega")
T.ok(pcall(Main.patchScreensaver), "interceptação vira nada, sem erro")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
T.ok(plug:diagnosticText():find("reinstale", 1, true), "diagnóstico explica")
T.ok(tostring(Main.diag.last_error):find("arquivo quebrado", 1, true), "erro anotado")
