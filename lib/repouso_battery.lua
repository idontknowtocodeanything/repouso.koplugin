--[[--
Battery: measurements, panel consumption, battery saver and the Battery window report.
Loaded by main.lua: require("repouso_battery")(Dashboard, shared).
]]
return function(Dashboard, shared)
local Device = shared.Device
local Log = shared.Log
local T = shared.T
local UIManager = shared.UIManager
local wifiOn = shared.wifiOn

--- Panel battery saver on right now? "on" always; "auto" off the
--- charger with battery at most `battery_saver_below` % (0 % = unknown
--- reading, as in the emulator: does not turn on).
function Dashboard:batterySaverOn()
    local mode = self:getSetting("battery_saver")
    if mode == "on" then return true end
    if mode ~= "auto" then return false end
    local okp, pd = pcall(function() return Device:getPowerDevice() end)
    if not (okp and pd) then return false end
    local okc, charging = pcall(pd.isCharging, pd)
    if okc and charging then return false end
    local okb, cap = pcall(pd.getCapacity, pd)
    local limit = tonumber(self:getSetting("battery_saver_below")) or 20
    return (okb and type(cap) == "number" and cap > 0 and cap <= limit) and true or false
end

--- Charging now? (false if it cannot be known)
function Dashboard.charging()
    local ok, c = pcall(function() return Device:getPowerDevice():isCharging() end)
    return (ok and c) and true or false
end

--- 5.4: network work that can wait (checking for updates, full news
--- texts): with the battery saver on, only while charging.
function Dashboard:canDoExtraNetwork()
    return not self:batterySaverOn() or Dashboard.charging()
end

--- With the saver on, turns off the Wi-Fi that Repouso turned on just to download
--- (was_on = false: it was off before). Leaves alone Wi-Fi that you turned on.
function Dashboard:saverWifiOff(was_on)
    if was_on ~= false or not self:batterySaverOn() then return false end
    local tries = 0
    local function off()
        if Dashboard._suspended or not wifiOn() then return end
        -- 7.18: connecting Wi-Fi starts the automatic update: waits for it to finish (up to 6 min)
        if Dashboard._news_running or Dashboard._prefetching or (Dashboard._downloads or 0) > 0
            or require("repouso_bg").busy() then
            tries = tries + 1
            if tries <= 72 then UIManager:scheduleIn(5, off) end
            return
        end
        local ok, NetworkMgr = pcall(require, "ui/network/manager")
        if ok and NetworkMgr.disableWifi then
            local okd = pcall(NetworkMgr.disableWifi, NetworkMgr)
            if okd then
                Dashboard.diag.saver_wifi_off = (Dashboard.diag.saver_wifi_off or 0) + 1
                Log.add("info", "economia de bateria: Wi-Fi desligado depois de baixar")
            end
        end
    end
    UIManager:scheduleIn(2, off)
    return true
end

--- Battery samples on wake-up (off the charger). Recharged: start over.
function Dashboard.addBatterySample(log, now, cap, charging)
    -- (a copy: in the list itself, the comparer did not see the new sample and did not write)
    local copy = {}
    for i, smp in ipairs(type(log) == "table" and log or {}) do copy[i] = smp end
    log = copy
    if charging then return {} end
    local last = log[#log]
    -- rose more than sensor noise (±1–2%): recharged, start over
    if last and cap > last[2] + 2 then log = {} ; last = nil end
    if last and now - last[1] < 3600 then return log end
    log[#log + 1] = { now, cap }
    while #log > 30 do table.remove(log, 1) end
    return log
end

--- How many days the battery still lasts, at the rate since the last recharge.
--- Needs at least 12 h and a 2% drop; nil if it cannot be known.
function Dashboard.batteryDays(log, cap)
    if type(log) ~= "table" or #log < 2 or not cap then return nil end
    local first, last = log[1], log[#log]
    local span, drop = last[1] - first[1], first[2] - last[2]
    if span < 12 * 3600 or drop < 2 then return nil end
    local per_day = drop / (span / 86400)
    local days = math.floor(cap / per_day + 0.5)
    if days < 1 then return nil end
    return math.min(days, 99)
end

function Dashboard:recordBattery(now)
    local powerd = Device:getPowerDevice()
    if not powerd then return end
    local cap = powerd:getCapacity()
    local charging = powerd.isCharging and powerd:isCharging() or false
    if type(cap) ~= "number" then return end
    -- recharged: panel consumption also starts over
    if charging and self:getSetting("battery_panel") then self:setSoft("battery_panel", nil) end
    local before = self:getSetting("battery_log")
    local log = Dashboard.addBatterySample(before, now or os.time(), cap, charging)
    if #log ~= #(before or {}) or (log[#log] or {})[1] ~= ((before or {})[#(before or {})] or {})[1] then
        self:setSoft("battery_log", #log > 0 and log or nil)
    end
end

--- 5.1: panel consumption. On open, saves the battery level; on close, adds the
--- open time and the drop (off the charger only). Reset on recharge.
function Dashboard:panelBattery(event, now)
    now = now or os.time()
    local ok, cap, charging = pcall(function()
        local powerd = Device:getPowerDevice()
        return powerd:getCapacity(), powerd.isCharging and powerd:isCharging() or false
    end)
    if not ok or type(cap) ~= "number" then return end
    if event == "open" then
        Dashboard._panel_open = { t = now, cap = cap, charging = charging }
        return
    end
    local o = Dashboard._panel_open
    Dashboard._panel_open = nil
    if not o or o.charging or charging then return end
    local secs = now - o.t
    -- rose (plugged in midway) or lasted almost nothing: does not count
    if secs < 60 or secs > 7 * 86400 or cap > o.cap + 2 then return end
    local function save()
        local acc = self:getSetting("battery_panel")
        acc = type(acc) == "table" and acc or {}
        self:setSoft("battery_panel", {
            secs = (tonumber(acc.secs) or 0) + secs,
            drop = (tonumber(acc.drop) or 0) + math.max(0, o.cap - cap),
            n = (tonumber(acc.n) or 0) + 1,
        })
    end
    -- 7.0.7: on lock, no disk writes: write on wake-up
    if event == "suspend" then
        local before = Dashboard._battery_save -- from a previous lock, not yet added
        Dashboard._battery_save = before and function() before(); save() end or save
        return
    end
    save()
end

local function plural(n, one, many) return n == 1 and one or many end

--- Text of the battery window (lines { text, muted }). Nothing from the device:
--- everything comes from the arguments, so it can be tested.
--- Level at the end of each day (up to the last `max` days): { {day = "13-12", cap = 64}, ... }.
function Dashboard.batteryDaily(log, max)
    local by_day, order = {}, {}
    for _, smp in ipairs(type(log) == "table" and log or {}) do
        if type(smp) == "table" and tonumber(smp[1]) and tonumber(smp[2]) then
            local d = os.date("%d/%m", smp[1])
            if not by_day[d] then order[#order + 1] = d end
            by_day[d] = smp[2]
        end
    end
    local out = {}
    for i = math.max(1, #order - (max or 7) + 1), #order do
        out[#out + 1] = { day = order[i], cap = by_day[order[i]] }
    end
    return out
end

function Dashboard.batteryReport(log, cap, charging, panel, saver, saver_active)
    local out = {}
    local function add(t, muted) out[#out + 1] = { text = t, muted = muted } end
    if type(cap) == "number" then
        add(string.format(T("Bateria %d%%"), cap) .. " · " .. (charging and T("na tomada") or T("fora da tomada")))
    end
    log = type(log) == "table" and log or {}
    local days = not charging and Dashboard.batteryDays(log, cap) or nil
    if charging then
        add(T("Carregando: a previsão recomeça quando sair da tomada."), true)
    elseif days then
        add(string.format(T("Dura ainda cerca de %d %s."), days, plural(days, T("dia"), T("dias"))))
    else
        add(T("Ainda sem dados para prever: precisa de 12 h fora da tomada e 2% de queda."), true)
    end
    if #log >= 2 then
        local first, last = log[1], log[#log]
        local span = last[1] - first[1]
        if span >= 12 * 3600 and first[2] > last[2] then
            local per_day = (first[2] - last[2]) / (span / 86400)
            add(string.format(T("Ritmo desde a última recarga: %.1f%% por dia (de %d%% para %d%% em %.1f dias)."),
                per_day, first[2], last[2], span / 86400))
        end
    end
    panel = type(panel) == "table" and panel or nil
    local secs = panel and tonumber(panel.secs) or 0
    if secs >= 600 then
        local drop = tonumber(panel.drop) or 0
        local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
        add(
            string.format(
                T("Painel aberto desde a última recarga: %d h %02d min, gastou %d%% (cerca de %.1f%% por hora)."),
                h,
                m,
                drop,
                drop / (secs / 3600)
            )
        )
        -- 5.3: high usage? suggests the saver (only if it is not on)
        if not saver_active and secs >= 3600 and drop / (secs / 3600) >= 2 then
            -- 7.3: the path comes from the table of paths (repouso_menu.lua)
            local path = Dashboard.menuPath and Dashboard.menuPath("battery") or "Repouso"
            add(string.format(T("O painel está gastando bastante: ligue a economia de bateria (%s)."), path))
        end
    else
        add(T("Consumo do painel: aparece depois de 10 minutos de painel aberto fora da tomada."), true)
    end
    if saver then add(saver, true) end
    -- level at the end of each day (the last samples of up to 7 days)
    local daily = Dashboard.batteryDaily(log, 7)
    if #daily >= 2 then
        local parts = {}
        for _, d in ipairs(daily) do parts[#parts + 1] = string.format("%s: %d%%", d.day, d.cap) end
        out[#out + 1] = { text = T("Por dia: ") .. table.concat(parts, " · "), muted = true, daily = daily }
    end
    return out
end

function Dashboard:batteryLines()
    local cap, charging
    pcall(function()
        local powerd = Device:getPowerDevice()
        cap = powerd:getCapacity()
        charging = powerd.isCharging and powerd:isCharging() or false
    end)
    local m = self:getSetting("battery_saver")
    local saver = T("Economia de bateria: ") .. (self:batterySaverOn() and T("ligada agora")
        or m == "off" and T("desligada")
        or m == "on" and T("ligada")
        or string.format(
            T("automática (liga com até %d%%)"),
            tonumber(self:getSetting("battery_saver_below")) or 20
        )
    )
return Dashboard.batteryReport(
    self:getSetting("battery_log"),
    cap,
    charging,
    self:getSetting("battery_panel"),
    saver,
    self:batterySaverOn() or m == "on"
)
end
end
