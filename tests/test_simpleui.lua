-- Ações rápidas do SimpleUI (API pública QA.register).
local T = require("testlib")
local S = require("stubs")
local SUI = require("repouso_simpleui")

T.suite("sem SimpleUI")
package.loaded["features/sui_quickactions"] = nil
T.eq(SUI.register(function() end), 0, "nada a registrar")

T.suite("com SimpleUI")
local reg, invalidated = {}, false
package.loaded["features/sui_quickactions"] = { register = function(d) reg[d.id] = d end }
package.loaded["infra/sui_config"] = { invalidateTabsCache = function() invalidated = true end }
local calls = {}
local plugin = {
    showStandby = function() calls[#calls + 1] = "standby" end,
    showAgendaPopup = function() calls[#calls + 1] = "agenda" end,
    showWeatherPopup = function() calls[#calls + 1] = "weather" end,
}
T.eq(SUI.register(function() return plugin end), 11, "onze ações (7.28: Notas, Nota à mão e Relógio de mesa)")
T.ok(reg.repouso_standby and reg.repouso_agenda and reg.repouso_weather and reg.repouso_tasks and reg.repouso_news, "ids estáveis")
local fnt = io.open(reg.repouso_new_task and reg.repouso_new_task.icon or "", "r"); T.ok(fnt ~= nil, "ícone da nova tarefa existe"); if fnt then fnt:close() end
local fn = io.open(reg.repouso_news.icon, "r"); T.ok(fn ~= nil, "ícone das notícias existe"); if fn then fn:close() end
T.eq(reg.repouso_standby.label, "Repouso", "rótulo")
T.eq(reg.repouso_standby.kind, "dialog", "abre por cima")
T.ok(reg.repouso_standby.icon:match("/icons/repouso%.svg$"), "ícone do plugin")
local f = io.open(reg.repouso_agenda.icon, "r"); T.ok(f ~= nil, "arquivo do ícone existe"); if f then f:close() end
reg.repouso_standby.execute({}); reg.repouso_agenda.execute({}); reg.repouso_weather.execute({})
T.eq(#calls, 0, "espera o toque do SimpleUI terminar (próximo ciclo)")
S.runScheduled()
T.eq(table.concat(calls, ","), "standby,agenda,weather", "executa as ações")
T.ok(invalidated, "cache de abas do SimpleUI invalidado")

T.suite("6.5: ícones no traço do SimpleUI 3.x")
local reg2 = {}
package.loaded["features/sui_quickactions"] = { register = function(d) reg2[d.id] = d end }
package.loaded["infra/sui_config"] = { isNerdIcon = function(v) return type(v) == "string" and v:match("^nerd:%x+$") ~= nil end }
SUI.register(function() return plugin end)
T.eq(reg2.repouso_standby.icon, "nerd:F10A", "Repouso: o leitor (tablet)")
T.eq(reg2.repouso_agenda.icon, "nerd:E7ED", "Agenda: o calendário")
local seen = {}
for _, a in ipairs(SUI.ACTIONS) do
    T.ok(reg2[a.id].icon:match("^nerd:%x+$"), a.id .. ": símbolo do SimpleUI")
    T.ok(not seen[a.glyph], a.id .. ": símbolo próprio"); seen[a.glyph] = true
end
package.loaded["infra/sui_config"] = { isNerdIcon = function() error("quebrou") end }
SUI.register(function() return plugin end)
T.ok(reg2.repouso_standby.icon:match("/icons/repouso%.svg$"), "erro no SimpleUI: volta ao SVG")
package.loaded["infra/sui_config"] = nil
package.loaded["features/sui_quickactions"] = nil
