--[[--
7.26: a countdown ending on a whole minute, to move along with the
clock, and that can pause and resume. Only the math: draws nothing, schedules
nothing and saves nothing to disk. `c` is any table; times are os.time's.
]]
local Timer = {}

local function round(t) return math.floor((t + 30) / 60) * 60 end
local function minutes(secs) return math.ceil(secs / 60) end

--- Count `mins` minutes from `from`.
function Timer.start(c, mins, from)
    c.minutes, c.held = mins, nil
    c.due = from + mins * 60 -- the exact end; `stop`, what is shown
    c.stop = round(c.due)
end

--- Minutes left, from 1 to the total; paused, always the same.
function Timer.left(c, now)
    return c.held and c.held.left or math.max(1, math.min(c.minutes, minutes(c.stop - now)))
end

--- Pause the time.
function Timer.hold(c, now)
    if c.held then return end
    c.held = { left = Timer.left(c, now), secs = math.max(1, c.due - now), at = now }
end

--- Resume from where it stopped, without showing more minutes than before.
function Timer.resume(c, now)
    local h = c.held
    if not h then return end
    c.held, c.due = nil, now + h.secs
    c.stop = round(c.due)
    while minutes(c.stop - now) > h.left do c.stop = c.stop - 60 end
    if c.stop <= now then c.stop = c.stop + 60 end
end

--- How many seconds it has been paused (0: it isn't, or the clock was set back).
function Timer.heldFor(c, now)
    local h = c.held
    if not h then return 0 end
    if now < h.at then h.at = now end
    return now - h.at
end

return Timer
