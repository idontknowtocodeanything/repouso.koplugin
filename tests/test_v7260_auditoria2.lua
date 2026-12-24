-- 7.26: última auditoria: bloquear com uma receita aberta não lê nada do cartão.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local UIM, Device = require("ui/uimanager"), require("device")

T.suite("7.26: auditoria: o módulo do bloqueio da receita")
package.loaded["repouso_recipe_lock"] = nil
plug:showAsScreensaver({}); Device.screen_saver_mode = nil
T.eq(package.loaded["repouso_recipe_lock"], nil, "sem receita aberta, o bloqueio nem o lê")
local Recipe = require("repouso_recipe_cook")
local s = Recipe.Sheet:new{ plugin = plug, recipe = { title = "Bolo", ingredients = { { items = { "ovo" } } },
    steps = { { items = { "Bata." } } } } }
UIM:show(s)
T.ok(package.loaded["repouso_recipe_lock"], "abrir a receita já o deixa na memória")
local req, read = require, {}
require = function(m) if package.loaded[m] == nil then read[#read + 1] = m end return req(m) end -- luacheck: ignore
plug:showAsScreensaver({}); Device.screen_saver_mode = nil
require = req -- luacheck: ignore
T.eq(table.concat(read, " "):find("recipe"), nil, "e o bloqueio não lê nada das receitas")
s:onClose()
