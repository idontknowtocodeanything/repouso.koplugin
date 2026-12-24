--[[--
7.26: segurar o Kindle acordado numa tela aberta: o relógio de mesa e as receitas.
Abaixo de 15% de bateria, fora da tomada, ele volta a bloquear sozinho. No Kindle
não basta pause_auto_suspend: o aviso de toque ("InputEvent") adia o prazo do
próprio sistema e precisa ser repetido a cada minuto.
]]
local Awake = { LOW = 15 }

--- A bateria em % (nil: não deu para ler) e se está na tomada.
function Awake.battery()
    local ok, cap, charging = pcall(function()
        local p = require("device"):getPowerDevice()
        return tonumber(p:getCapacity()), p:isCharging()
    end)
    if not ok then return nil, false end
    return cap, charging and true or false
end

--- Segura mais um minuto. Devolve se segurou, a bateria e a tomada.
function Awake.hold()
    local cap, charging = Awake.battery()
    local want = not (cap and cap < Awake.LOW and not charging)
    require("pluginshare").pause_auto_suspend = want
    if want then pcall(function() require("ui/uimanager").event_hook:execute("InputEvent") end) end
    return want, cap, charging
end

--- Solta: volta a valer a escolha de quem está por baixo (o relógio ou o painel).
function Awake.release()
    local stand = package.loaded["repouso_stand"]
    local clock = type(stand) == "table" and stand.active
    local ok, D = pcall(require, "repouso_screen")
    local panel = ok and type(D) == "table" and D.active
    require("pluginshare").pause_auto_suspend = clock and not clock.closed and clock.awake
        or panel and panel._paused_autosuspend or false
end

return Awake
