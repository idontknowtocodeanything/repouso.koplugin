--[[--
7.21: how much battery the desk clock uses when open and unplugged. Uses the
reading the clock already takes every minute and only writes on leaving (or on
plugging in). The result appears in Test setup. None of this leaves the Kindle.
]]
local Power = {
    MIN = 30, -- minutes: less than this says nothing
    KEEP = 48 * 60, -- above this, the old measurements count for half
}

--- One reading (`cap` in %). Plugged in, the measurement stops.
function Power.read(scr, cap, charging)
    local s, now = scr._power, os.time()
    if not cap or charging then return Power.finish(scr) end
    -- charged midway, or the Kindle clock changed: starts another
    if s and (cap > s.last or now < s.seen or now - s.seen > 600) then
        Power.finish(scr)
        s = nil
    end
    if s then s.last, s.seen = cap, now
    else scr._power = { cap = cap, last = cap, at = now, seen = now } end
end

--- Adds the ongoing measurement to the stored one.
function Power.finish(scr)
    local s = scr._power
    scr._power = nil
    local minutes = s and math.floor((s.seen - s.at) / 60) or 0
    if minutes < Power.MIN then return end
    local old = scr.plugin:getSetting("stand_power")
    local spent, total = 0, 0
    if type(old) == "table" then spent, total = tonumber(old.spent) or 0, tonumber(old.minutes) or 0 end
    if total > Power.KEEP then spent, total = spent / 2, total / 2 end
    scr.plugin:setSetting("stand_power", { spent = spent + s.cap - s.last, minutes = total + minutes })
end

--- The Test setup line.
function Power.line(plugin)
    local T = require("repouso_i18n").T
    local d = plugin:getSetting("stand_power")
    local minutes, spent = type(d) == "table" and tonumber(d.minutes) or 0, type(d) == "table" and tonumber(d.spent) or 0
    if minutes < Power.MIN then
        return T("· Relógio de mesa: gasto ainda não medido (deixe-o aberto fora da tomada por 1 hora ou mais)")
    end
    local time = minutes < 90 and string.format(T("%d minutos"), minutes)
        or string.format(T("%d horas"), math.floor(minutes / 60 + 0.5))
    if spent < 1 then return string.format(T("✓ Relógio de mesa: menos de 1%% da bateria em %s"), time) end
    local rate = string.format("%.1f", spent * 60 / minutes):gsub("%.", ",")
    return string.format(T("✓ Relógio de mesa: gasta cerca de %s%% da bateria por hora (medido em %s)"), rate, time)
end

return Power
