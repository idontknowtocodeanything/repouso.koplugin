--[[--
7.34.2: Wi-Fi that Repouso turned on, Repouso turns off, with or without the battery
saver. Everything that may turn it on goes through Wifi.run: off before and on when our
callback runs, it is ours; from then on a check looks, every few seconds, whether
anything still uses it (our downloads, a window that browses a server, traffic from
another plugin) and, when it is quiet, turns it off.

It stops being ours, and is left alone, when you or another plugin ask for it or it
drops. Ownership lives only in memory: after KOReader restarts, whose it is cannot be
known, so it stays on.
]]
local Wifi = {
    GRACE = 20,  -- the first look: the next tap may need it, and connecting costs more than waiting
    EVERY = 5,
    NOISE = 12,  -- packets sent between two looks that count as silence (as in KOReader's networklistener)
    mine = nil,  -- { was = KOReader's wifi_was_on before } while the Wi-Fi is ours
    asked = nil, -- same, not connected yet; `accepted`: "yes" to KOReader's question; `sure`: connecting
}

local function D() return package.loaded["repouso_main"] or {} end

local function manager()
    local ok, NM = pcall(require, "ui/network/manager")
    return ok and type(NM) == "table" and NM or nil
end

local function isOn()
    local main = D()
    if main.wifiOn then return main.wifiOn() end
end

local function sent(NM)
    local okn, name = pcall(function() return NM:getNetworkInterfaceName() end)
    local f = okn and type(name) == "string" and io.open("/sys/class/net/" .. name .. "/statistics/tx_packets", "rb")
    if not f then return nil end
    local n = f:read("*n")
    f:close()
    return n
end

--- Is something of ours still using the network?
function Wifi.busy()
    local main, NM = D(), manager()
    if main._news_running or main._prefetching or (main._downloads or 0) > 0 or require("repouso_bg").busy() then return true end
    if NM and NM.pending_connection then return true end
    -- a window that goes to the server on each tap (vault folders)
    for _, w in ipairs(require("ui/uimanager")._window_stack or {}) do
        if type(w) == "table" and type(w.widget) == "table" and w.widget.needs_wifi then return true end
    end
    return false
end

function Wifi.unwatch()
    if Wifi._look then require("ui/uimanager"):unschedule(Wifi._look) end
    Wifi._look, Wifi._sent = nil, nil
end

--- No longer ours: nobody here turns it off.
function Wifi.drop()
    if Wifi.asked then Wifi.asked.lost = true end -- (its callback may still come)
    Wifi.mine, Wifi.asked = nil, nil
    Wifi.unwatch()
end

-- KOReader notes that Wi-Fi was on, to turn it back on after waking: that was ours, not your choice
local function forget(NM, was)
    if was then return end
    NM.wifi_was_on = false
    if G_reader_settings and G_reader_settings.makeFalse then G_reader_settings:makeFalse("wifi_was_on") end
end

local function look()
    Wifi._look = nil
    local NM, own = manager(), Wifi.mine
    if not own or not NM or D()._suspended then return end
    if isOn() == false then return Wifi.drop() end
    local quiet = not Wifi.busy()
    if quiet then
        local n, before = sent(NM), Wifi._sent
        Wifi._sent = n
        quiet = n == nil or before ~= nil and n >= before and n - before <= Wifi.NOISE
    else Wifi._sent = nil end
    if not quiet then return Wifi.watch(Wifi.EVERY) end
    Wifi.drop() -- before: turning it off sends the "disconnecting" events
    if pcall(NM.disableWifi, NM) then
        pcall(forget, NM, own.was)
        local diag = D().diag
        if diag then diag.saver_wifi_off = (diag.saver_wifi_off or 0) + 1 end
        require("repouso_log").info("Wi-Fi ligado pelo Repouso: desligado, ninguém mais o usa")
    end
end

function Wifi.watch(secs)
    if Wifi._look then require("ui/uimanager"):unschedule(Wifi._look) end
    Wifi._look = look
    require("ui/uimanager"):scheduleIn(secs, look)
end

--- What KOReader shows on being asked for the Wi-Fi: the "Connecting…" notice (kept, to close it
--- if the Kindle locks before that ends) or the question. Yes: the connection about to start is ours.
local function shown(own, w)
    if type(w.ok_callback) ~= "function" then own.notice = own.notice or w; return end
    local ok = w.ok_callback
    w.ok_callback = function(...)
        local NM = manager()
        own.lost = isOn() ~= false or NM and NM.pending_connection or nil -- meanwhile, someone else turned it on
        if not own.lost then own.accepted = true; Wifi.asked = own end
        return ok(...)
    end
end

--- Runs `fn` with the network, asking KOReader for the Wi-Fi if it is off (refused: `fn`
--- does not run). `home`: the home network is enough, without internet.
function Wifi.run(label, fn, home)
    local go = require("repouso_safe").wrap(label, fn)
    local NM = manager()
    local wait = NM and (home and NM.runWhenConnected or NM.runWhenOnline)
    if not wait then return go() end
    local UIManager = require("ui/uimanager")
    -- (with a connection under way, KOReader drops the second request)
    local own = isOn() == false and not NM.pending_connection and { was = NM.wifi_was_on and true or false } or nil
    local show = UIManager.show
    if own then
        Wifi.mine = nil; Wifi.unwatch() -- the previous one is off (its notice comes up to 2 s late)
        UIManager.show = function(ui, w, ...)
            if type(w) == "table" then shown(own, w) end
            return show(ui, w, ...)
        end
    end
    Wifi.calling = true
    local ok, err = pcall(wait, NM, function()
        UIManager.show = own and show or UIManager.show
        if own and not own.lost then Wifi.mine = own end
        Wifi.asked = nil
        if Wifi.mine then Wifi.watch(Wifi.GRACE) end
        return go()
    end)
    Wifi.calling = nil
    if own then UIManager.show = show end
    if own and not Wifi.mine and NM.pending_connection then own.sure = true; Wifi.asked = own end
    if not ok then error(err, 0) end
end

--- KOReader starts a connection that did not come from here: someone else wants the Wi-Fi.
--- Unless it is the answer "yes" to our question.
function Wifi.wanted()
    if Wifi.calling then return end
    local own = Wifi.asked
    if not own or not own.accepted then return Wifi.drop() end
    own.accepted, own.sure = nil, true
    if D()._suspended then -- locked between the answer and this
        require("ui/uimanager"):nextTick(function() if D()._suspended then Wifi.lock() end end)
    end
end

--- Connected: our callback comes right after. If it does not, the connection was not ours.
function Wifi.connected()
    if Wifi.asked then require("ui/uimanager"):nextTick(function() Wifi.asked = nil end) end
end

--- The Wi-Fi dropped. The notice comes up to 2 s late: by then it may be on again, asked for by us.
function Wifi.gone() if Wifi.mine and isOn() ~= true then Wifi.drop() end end

--- Locking or leaving KOReader: turns off what is ours right now. Without NetworkMgr:disableWifi:
--- its events make other plugins (progress sync) use the network, and here nothing may wait.
--- On the Kindle, turnOffWifi is two lipc settings. Returns whether it was ours.
function Wifi.lock()
    local NM, asked = manager(), Wifi.asked
    if asked and asked.accepted then return false end -- answered, not started: `wanted` comes next
    local connecting = not Wifi.mine and asked and asked.sure and NM and NM.pending_connection and asked
    local own = Wifi.mine or connecting
    Wifi.drop()
    if not own or not NM or not NM.turnOffWifi then return false end
    if connecting then -- KOReader would wait up to 45 s, refusing any other request
        if NM.unscheduleConnectivityCheck then pcall(NM.unscheduleConnectivityCheck, NM) end
        -- (WifiIndicator goes on trying in the background: only this call stops it)
        if NM._abortWifiConnection then
            pcall(NM._abortWifiConnection, NM)
            if own.was then NM.wifi_was_on = true; pcall(function() G_reader_settings:makeTrue("wifi_was_on") end) end
        end
        NM.pending_connection = false
        if own.notice then
            local UIManager = require("ui/uimanager")
            UIManager:nextTick(function() UIManager:close(own.notice) end)
        end
    end
    if not pcall(NM.turnOffWifi, NM) then return false end
    NM.lease_ssid = nil
    if NM.setWifiState then pcall(NM.setWifiState, NM, false) end
    if NM.setConnectionState then pcall(NM.setConnectionState, NM, false) end
    pcall(forget, NM, own.was)
    return true
end

return Wifi
