--[[--
Battery: measurements, panel consumption, battery saver and the Battery window report.
Loaded by main.lua: require("repouso_battery")(Dashboard, shared).
]]
return function(Dashboard, shared)
local Device = shared.Device
local T = shared.T
local UIManager = shared.UIManager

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

local function level()
    local ok, cap, charging = pcall(function()
        local powerd = Device:getPowerDevice()
        return powerd:getCapacity(), powerd.isCharging and powerd:isCharging() or false
    end)
    if ok and type(cap) == "number" then return cap, charging end
end

--[[ 7.34.2: since the last recharge, all the time goes to one of three measures: the open panel
     (battery_panel, as before), locked and everything else ("use"). One stretch at a time, in
     memory: locking only takes note of the time and the level. What adds up waits in
     `_usage_new` and goes to the "battery_usage" setting with the Kindle awake.
     battery_usage = { locked, use = { secs, drop }, boots, boot, cap, t }: how many times the
     Kindle restarted, the name of its current start, and the level and time up to which all is counted ]]
local LONG = 60 * 86400 -- longer than any charge: the clock was changed
local function counted(secs) return secs >= 0 and secs <= LONG and secs or 0 end
Dashboard._usage_new = {}

local function addUsage(kind, secs, drop)
    local m = Dashboard._usage_new[kind] or { secs = 0, drop = 0 }
    Dashboard._usage_new[kind] = { secs = m.secs + secs, drop = m.drop + drop }
end

--- Recharged, even if only a little: every measure starts over. Here only in memory (it may be
--- locking); `restart` clears what was saved, with the Kindle awake.
local function recharged()
    Dashboard._usage_new, Dashboard._battery_save, Dashboard._recharged = {}, nil, true
end

local function restart(self, cap)
    Dashboard._recharged = nil
    for _, k in ipairs({ "battery_panel", "battery_log" }) do
        if self:getSetting(k) then self:setSoft(k, nil) end
    end
    local u, s = self:getSetting("battery_usage"), Dashboard._usage_now
    self:setSoft("battery_usage", { boot = type(u) == "table" and u.boot or nil,
        cap = s and s.cap or cap, t = s and s.t or os.time() })
end

--- From here on the time counts as `kind`: "panel", "locked" or "use".
function Dashboard:usageTurn(kind, now)
    local s = Dashboard._usage_now
    if s and s.kind == kind then return end
    now = now or os.time()
    local cap, charging = level()
    Dashboard._usage_now = cap and { kind = kind, t = now, cap = cap, charging = charging } or nil
    if not s or not cap then return end
    if cap > s.cap + 2 then return recharged() end
    if s.charging or charging or s.kind == "panel" then return end
    -- (the time was changed: only the drop counts)
    addUsage(s.kind, counted(now - s.t), s.cap - cap)
end

--- Saves what was measured (Kindle awake). Small stretches wait for the next time (`force`: now).
function Dashboard:saveUsage(force)
    if Dashboard._recharged then restart(self) end
    local new, secs, drop = Dashboard._usage_new, 0, 0
    for _, m in pairs(new) do secs, drop = secs + m.secs, drop + m.drop end
    if not force and secs < 1800 and drop < 1 then return false end
    local old = self:getSetting("battery_usage")
    old = type(old) == "table" and old or {}
    -- (`cap`: the level up to where everything is in a measure)
    local s = Dashboard._usage_now
    local out = { boot = old.boot, boots = old.boots, cap = s and s.cap or old.cap, t = s and s.t or old.t }
    for _, kind in ipairs({ "locked", "use" }) do
        local a, b = old[kind] or {}, new[kind] or {}
        out[kind] = { secs = (tonumber(a.secs) or 0) + (b.secs or 0), drop = (tonumber(a.drop) or 0) + (b.drop or 0) }
    end
    Dashboard._usage_new = {}
    self:setSoft("battery_usage", out)
    return true
end

local function firstLine(path)
    local f = io.open(path, "r")
    local s = f and f:read("*l")
    if f then f:close() end
    return s
end
Dashboard.BOOT_ID, Dashboard.UPTIME = "/proc/sys/kernel/random/boot_id", "/proc/uptime"

local function uptime() return tonumber((firstLine(Dashboard.UPTIME) or ""):match("^[%d%.]+")) end

--- When KOReader starts: did the Kindle restart since the last time? The kernel gives each start
--- another name, so a KOReader that restarted alone does not count. Written right here, not on
--- leaving: a Kindle that restarts by itself does not say goodbye. What the battery lost since the
--- last level saved (the stretch in memory went with the restart) goes to "use".
function Dashboard:startUsage(now)
    now = now or os.time()
    local cap, charging = level()
    if not cap then return end
    self:usageTurn("use", now)
    local boot, u = firstLine(Dashboard.BOOT_ID), self:getSetting("battery_usage")
    u = type(u) == "table" and u or {}
    local again = u.boot and boot and u.boot ~= boot
    local before, out = tonumber(u.cap), {}
    if charging or before and cap > before + 2 then
        recharged(); restart(self, cap)
    else
        for k, v in pairs(u) do out[k] = v end
        if before then
            local m, secs = type(u.use) == "table" and u.use or {}, counted(now - (tonumber(u.t) or now))
            out.use = { secs = (tonumber(m.secs) or 0) + secs, drop = (tonumber(m.drop) or 0) + before - cap }
        end
        if again then out.boots = (tonumber(u.boots) or 0) + 1 end
    end
    out.boot, out.cap, out.t = boot or u.boot, cap, now
    self:setSoft("battery_usage", out)
    if again then
        local up = uptime()
        shared.Log.warn("o Kindle reiniciou" .. (up and os.date(" em %d/%m às %H:%M", math.floor(now - up)) or "")
            .. (out.boots and string.format(" (%dª vez desde a recarga)", out.boots) or "")
            .. (before and string.format(" · bateria %d%% → %d%%", before, cap) or ""))
    end
    if u.boot ~= boot then pcall(Dashboard.flushSoft) end
end

--- How long the Kindle has been on, for the log: tells a Kindle that restarted from a KOReader that did.
function Dashboard.uptimeText()
    local secs = uptime()
    if not secs then return nil end
    local min = math.floor(secs / 60)
    if min < 60 then return string.format("Kindle ligado há %d min", min) end
    if min < 1440 then return string.format("Kindle ligado há %d h %02d min", math.floor(min / 60), min % 60) end
    return string.format("Kindle ligado há %d d %d h", math.floor(min / 1440), math.floor(min / 60) % 24)
end

-- 7.34.2: whose the Wi-Fi is (repouso_wifi.lua)
local Wifi = require("repouso_wifi")
function Dashboard:onNetworkConnecting() Wifi.wanted() end
function Dashboard:onNetworkDisconnected() Wifi.gone() end
function Dashboard:onInfoWifiOn() Wifi.drop() end -- you asked for Wi-Fi: it is yours now

--- Leaving KOReader: the next one would not know that the Wi-Fi is ours.
function Dashboard:onExit()
    Wifi.lock()
    pcall(self.usageTurn, self, "exit"); pcall(self.saveUsage, self, true)
    pcall(Dashboard.flushSoft, true)
end
Dashboard.onRestart = Dashboard.onExit

--- Locking: the Wi-Fi that is ours goes off, and what used it stops (on the next turn,
--- outside the lock), to go next time.
function Dashboard:suspendWifi()
    if not Wifi.lock() then return false end
    UIManager:nextTick(function()
        if Dashboard._suspended then require("repouso_bg").cancelAll("Kindle bloqueado", true) end
    end)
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
    local before = self:getSetting("battery_log")
    local last = type(before) == "table" and before[#before]
    if not Dashboard._recharged and (charging or type(last) == "table" and cap > (tonumber(last[2]) or 100) + 2) then recharged() end
    if Dashboard._recharged then restart(self, cap); before = nil end
    local log = Dashboard.addBatterySample(before, now or os.time(), cap, charging)
    if #log ~= #(before or {}) or (log[#log] or {})[1] ~= ((before or {})[#(before or {})] or {})[1] then
        self:setSoft("battery_log", #log > 0 and log or nil)
    end
end

--- 5.1: panel consumption. On open, saves the battery level; on close, adds the
--- open time and the drop (off the charger only). Reset on recharge.
function Dashboard:panelBattery(event, now)
    now = now or os.time()
    local cap, charging = level()
    if not cap then return end
    if event == "open" then
        self:usageTurn("panel", now)
        Dashboard._panel_open = { t = now, cap = cap, charging = charging }
        return
    end
    local o = Dashboard._panel_open
    Dashboard._panel_open = nil
    if event ~= "suspend" then self:usageTurn("use", now) end
    if not o or o.charging or charging then return end
    local secs = counted(now - o.t)
    if cap > o.cap + 2 then return end -- plugged in midway: does not count
    if secs < 60 then return addUsage("use", secs, o.cap - cap) end
    local function save()
        if Dashboard._recharged then restart(self, cap) end
        local acc = self:getSetting("battery_panel")
        acc = type(acc) == "table" and acc or {}
        self:setSoft("battery_panel", {
            secs = (tonumber(acc.secs) or 0) + secs,
            drop = (tonumber(acc.drop) or 0) + math.max(0, o.cap - cap),
            n = (tonumber(acc.n) or 0) + 1,
        })
        self:saveUsage(true) -- the level it accounts for goes along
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

--- `more` (7.34.2): { usage = the battery_usage setting, on = { what is on now } }. The lines of the
--- three measures have `kind`: "panel", "locked" or "use".
function Dashboard.batteryReport(log, cap, charging, panel, saver, saver_active, more)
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
    more = type(more) == "table" and more or {}
    local usage = type(more.usage) == "table" and more.usage or {}
    local measured = false
    for _, m in ipairs({ { "panel", T("Painel aberto"), panel }, { "locked", T("Bloqueado"), usage.locked },
        { "use", T("Outro uso"), usage.use } }) do
        local d = type(m[3]) == "table" and m[3] or {}
        local secs, drop = tonumber(d.secs) or 0, math.max(0, tonumber(d.drop) or 0)
        if secs >= 600 then
            measured = true
            out[#out + 1] = { kind = m[1], secs = secs, drop = drop, text = string.format(T("%s: %d h %02d min, %d%% (%.1f%% por hora)"), m[2],
                math.floor(secs / 3600), math.floor(secs % 3600 / 60), drop, drop / (secs / 3600)) }
        end
    end
    if not measured then
        add(T("O gasto por uso aparece depois de 10 minutos fora da tomada."), true)
    end
    local n = tonumber(usage.boots) or 0
    if n > 0 then
        add(n == 1 and T("O Kindle reiniciou 1 vez desde a recarga.")
            or string.format(T("O Kindle reiniciou %d vezes desde a recarga."), n))
    end
    if type(more.on) == "table" and #more.on > 0 then add(T("Ligado agora: ") .. table.concat(more.on, " · ")) end
    -- 5.3: high usage? suggests the saver (only if it is not on)
    local psecs = type(panel) == "table" and tonumber(panel.secs) or 0
    if not saver_active and psecs >= 3600 and (tonumber(panel.drop) or 0) / (psecs / 3600) >= 2 then
        -- 7.3: the path comes from the table of paths (repouso_menu.lua)
        local path = Dashboard.menuPath and Dashboard.menuPath("battery") or "Repouso"
        add(string.format(T("O painel está gastando bastante: ligue a economia de bateria (%s)."), path))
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
    if Dashboard._recharged then restart(self) end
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
    -- 7.34.2: with what was measured since the last time it was saved
    local usage = {}
    for k, v in pairs(self:getSetting("battery_usage") or {}) do usage[k] = v end
    for k, more in pairs(Dashboard._usage_new) do
        local a = usage[k] or {}
        usage[k] = { secs = (tonumber(a.secs) or 0) + more.secs, drop = (tonumber(a.drop) or 0) + more.drop }
    end
    local on = {}
    if Dashboard.wifiOn() then on[1] = "Wi-Fi" end
    pcall(function()
        local powerd = Device:getPowerDevice()
        if Device:hasFrontlight() and powerd:isFrontlightOn() then
            on[#on + 1] = string.format(T("luz %d"), powerd:frontlightIntensity())
        end
    end)
    return Dashboard.batteryReport(self:getSetting("battery_log"), cap, charging, self:getSetting("battery_panel"),
        saver, self:batterySaverOn() or m == "on", { usage = usage, on = on })
end
end
