-- 5.9: coexistence with other plugins. Repouso leaves no globals, does not change
-- package.path, does not consume events everyone receives and only intercepts the
-- sleep screen (passing through when it does not take over).
local T = require("testlib")
local S = require("stubs")

local function globalsNow()
    local g = {}
    for k in pairs(_G) do g[k] = true end
    return g
end
local before = globalsNow()
local path0, cpath0 = package.path, package.cpath

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("5.9: nome próprio, sem globais, sem mexer no caminho")
T.eq(package.loaded["repouso_main"], Main, "o plugin se registra como repouso_main")
local ls = io.popen("ls *.lua lib/*.lua")
for f in ls:lines() do
    local h = io.open(f); local src = h:read("*a"); h:close()
    T.ok(not src:find('package.loaded["main"]', 1, true) and not src:find('require("main")', 1, true),
        f .. " não procura o módulo genérico \"main\"")
end
ls:close()

-- normal use: events, panel, diagnostics, lock
for _, ev in ipairs({ "onReaderReady", "onPageUpdate", "onSuspend", "onResume", "onNetworkConnected", "onCloseDocument", "onEndOfBook", "onFlushSettings" }) do
    pcall(plug[ev], plug, 1)
end
S.runScheduled()
pcall(plug.diagnosticText, plug)
pcall(plug.diagnosticSummary, plug)

local extra = {}
for k in pairs(_G) do
    if not before[k] then extra[#extra + 1] = tostring(k) end
end
table.sort(extra)
T.eq(table.concat(extra, ", "), "", "nenhuma variável global nova")
T.eq(package.path, path0, "package.path igual")
T.eq(package.cpath, cpath0, "package.cpath igual")

T.suite("5.9: eventos de todos não são consumidos")
for _, ev in ipairs({ "onReaderReady", "onPageUpdate", "onSuspend", "onResume", "onNetworkConnected",
                      "onCloseDocument", "onEndOfBook", "onFlushSettings", "onPowerOff", "onReboot" }) do
    local r = { pcall(plug[ev], plug, 1) }
    T.ok(r[1] and r[2] == nil, ev .. " devolve nil (o evento segue para os outros plugins)")
end
do
    -- even a handler with an error does not crash or consume
    local real = Main.scheduleWarm
    Main.scheduleWarm = function() error("falha de teste") end
    local ok, r = pcall(plug.onEndOfBook, plug)
    Main.scheduleWarm = real
    T.ok(ok and r == nil, "handler com erro: segue e devolve nil")
end

T.suite("5.9: tela de descanso com outro plugin por cima")
local SS = require("ui/screensaver")
local real_show, real_setup = SS.show, SS.setup
local saved = { w = Main._wrapper, sw = Main._setup_wrapper, r = Main._rewraps, t = Main.takesOver }
local calls = {}
SS.show = function() calls[#calls + 1] = "koreader" end
Main._wrapper, Main._setup_wrapper, Main._rewraps = nil, nil, {}
Main.patchScreensaver()
local ours = SS.show
T.ok(ours ~= real_show and ours == Main._wrapper, "o Repouso intercepta só o show/setup")
-- another plugin (Storefront style) puts itself on top and calls the one below
local outer_calls = 0
SS.show = function(ss, ...) outer_calls = outer_calls + 1; return ours(ss, ...) end
Main.takesOver = function() return false, "desligada no menu: proteção padrão" end
local ss = setmetatable({}, { __index = SS })
SS.show(ss)
T.eq(outer_calls, 1, "o outro plugin roda")
T.eq(#calls, 1, "Repouso desligado: o KOReader mostra a dele uma vez")
T.eq(ss._repouso_passthrough, nil, "nenhuma marca fica para trás")
-- taking over: Repouso shows its own and does not call the original
calls = {}
local painted = 0
local real_sas = plug.showAsScreensaver
plug.showAsScreensaver = function() painted = painted + 1 end
Main.takesOver = function() return true end
local real_find = Main.findInstance
Main.findInstance = function() return plug end
SS.show(ss)
T.eq(painted, 1, "Repouso ligado: a tela do Repouso sai")
T.eq(#calls, 0, "sem pintar duas vezes")
-- Repouso failure: falls back to KOReader's, with no error for the other plugin
plug.showAsScreensaver = function() error("falha de teste") end
local ok = pcall(SS.show, ss)
T.ok(ok and #calls == 1, "a falha vira a proteção padrão, uma vez")
plug.showAsScreensaver, Main.findInstance = real_sas, real_find
-- again in the patch: with the other on top, no fight on every event
local wrapped_by_other = SS.show
for _ = 1, 5 do Main.patchScreensaver() end
T.ok(Main._rewraps.show <= Main.REWRAP_MAX + 1, "volta por cima no máximo " .. Main.REWRAP_MAX .. " vezes")
T.ok(wrapped_by_other ~= nil, "o invólucro do outro continua na cadeia")
SS.show, SS.setup = real_show, real_setup
Main._wrapper, Main._setup_wrapper, Main._rewraps, Main.takesOver = saved.w, saved.sw, saved.r, saved.t

T.suite("5.9: SimpleUI só pela interface dele")
local SUI = require("repouso_simpleui")
package.loaded["features/sui_quickactions"] = nil
T.eq(SUI.register(function() return plug end), 0, "sem SimpleUI: nada acontece")
local registered, invalidated = {}, 0
package.loaded["features/sui_quickactions"] = { register = function(a) registered[#registered + 1] = a end }
package.loaded["infra/sui_config"] = { invalidateTabsCache = function() invalidated = invalidated + 1 end }
local n = SUI.register(function() return plug end)
T.ok(n > 0 and n == #registered, "ações registradas pelo register público")
T.eq(invalidated, 1, "só pede para atualizar a lista de abas")
for _, a in ipairs(registered) do
    T.ok(type(a.id) == "string" and a.id:find("^repouso") ~= nil, "id próprio: " .. tostring(a.id))
end
package.loaded["features/sui_quickactions"] = { register = function() error("SimpleUI mudou") end }
local okr, n2 = pcall(SUI.register, function() return plug end)
T.ok(okr and n2 == 0, "se a interface do SimpleUI mudar, nada quebra")
package.loaded["features/sui_quickactions"], package.loaded["infra/sui_config"] = nil, nil


