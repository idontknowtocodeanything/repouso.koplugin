-- 7.6.4: the More tab (games were removed in 7.16).
local T = require("testlib")
require("stubs")
local Dashboard = require("main")

T.suite("7.6.4: a aba Mais")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local ok_more, dlg = pcall(plug.showPanelMore, plug, nil)
T.ok(ok_more and dlg, "a aba Mais abre")
local txt = {}
for _, r in ipairs(dlg and dlg.buttons or {}) do for _, btn in ipairs(r) do txt[#txt + 1] = btn.text end end
local all = table.concat(txt, "|")
T.ok(not all:find("Sudoku", 1, true) and not all:find("Schulte", 1, true) and all:find("Modelos ›", 1, true), "os modelos na janela, sem jogos (7.17: num botão só)")
T.ok(all:find("Ajustes do painel", 1, true) ~= nil, "e os ajustes")
