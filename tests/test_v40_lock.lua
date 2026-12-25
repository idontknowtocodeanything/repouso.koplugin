-- 4.0: if repouso_lock.lua does not load, the plugin continues (the Kindle locks
-- with KOReader's image).
local T = require("testlib")
require("stubs")
package.loaded["repouso_lock"] = function() error("arquivo quebrado") end
local Main = require("main")
T.suite("tela de descanso que não carrega")
T.ok(pcall(Main.patchScreensaver), "interceptação vira nada, sem erro")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
T.ok(plug:diagnosticText():find("reinstale", 1, true), "diagnóstico explica")
T.ok(tostring(Main.diag.last_error):find("arquivo quebrado", 1, true), "erro anotado")
