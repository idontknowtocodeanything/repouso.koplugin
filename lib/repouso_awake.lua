--[[--
7.26: keep the Kindle awake on an open screen: the desk clock and the recipes.
Below 15% battery, unplugged, it goes back to locking by itself. On the Kindle
pause_auto_suspend is not enough: the touch notice ("InputEvent") postpones the deadline of
the system itself and must be repeated every minute.
]]
local Awake = { LOW = 15 }

--- The battery in % (nil: could not be read) and whether it is plugged in.
function Awake.battery()
    local ok, cap, charging = pcall(function()
        local p = require("device"):getPowerDevice()
        return tonumber(p:getCapacity()), p:isCharging()
    end)
    if not ok then return nil, false end
    return cap, charging and true or false
end

--- Holds one more minute. Returns whether it held, the battery and the plug.
--- `saver` (7.34.2): the battery saver is on: holds only while plugged in.
function Awake.hold(saver)
    local cap, charging = Awake.battery()
    local want = charging or not (saver or cap and cap < Awake.LOW)
    require("pluginshare").pause_auto_suspend = want
    if want then pcall(function() require("ui/uimanager").event_hook:execute("InputEvent") end) end
    return want, cap, charging
end

--- Releases: the choice of whoever is underneath applies again (the clock or the panel).
function Awake.release()
    local stand = package.loaded["repouso_stand"]
    local clock = type(stand) == "table" and stand.active
    local ok, D = pcall(require, "repouso_screen")
    local panel = ok and type(D) == "table" and D.active
    require("pluginshare").pause_auto_suspend = clock and not clock.closed and clock.awake
        or panel and panel._paused_autosuspend or false
end

return Awake
