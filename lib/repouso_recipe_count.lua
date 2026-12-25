--[[--
7.26: Recipes: timing a step. One at a time, with the counting of
repouso_steptimer.lua. The screen updates once a minute, only on the time line; at the
end it flashes and shows the notice until a tap (the Kindle has no sound). While counting,
the screen stays on. Locked, the Kindle does not notify: the sleep screen tells the time it
ends and, on wake, the notice appears.
`scr` is the sheet or Cook mode: scr.timer = { minutes, due, stop, held, step }; scr.over: the
time that ran out.
]]
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local Text = require("repouso_recipe_text")
local Timer = require("repouso_steptimer")
local UIManager = require("ui/uimanager")
local T = require("repouso_i18n").T

-- MAX: minutes; more than this is not to wait with the screen on. GUARD: seconds during
-- which a tap already on its way does not dismiss the notice
local Count = { MAX = 180, BLINKS = 4, BLINK_SECS = 0.8, GUARD = 1 }

function Count.running(scr) return scr.timer ~= nil and scr.timer.held == nil end

--- The time this step asks for, if no other is counting.
function Count.offer(scr, step) return not scr.timer and Text.minutes(step.text, Count.MAX) or nil end

function Count.start(scr, minutes, step)
    local t = { step = step }
    Timer.start(t, minutes, os.time())
    t.stop = t.due -- here the whole minute counts, not the clock's
    scr.timer = t
    scr:beat()
end

--- Stops or resumes.
function Count.toggle(scr)
    local t, now = scr.timer, os.time()
    if t.held then Timer.resume(t, now); t.stop = t.due else Timer.hold(t, now) end
    scr:beat()
end

function Count.left(t) return Text.time(Timer.left(t, os.time())) end

--- "Faltam 28 min · até 19:35"
function Count.text(t)
    local left = Count.left(t)
    if t.held then return string.format(T("Tempo parado · %s"), left) end
    return string.format(T(left == "1 min" and "Falta %s · até %s" or "Faltam %s · até %s"), left, os.date("%H:%M", t.due))
end

--- On the sleep screen.
function Count.locked(scr)
    local t = scr.timer or scr.over
    if not t then return nil end
    if t.held then return Count.text(t) end
    local at = os.date("%H:%M", t.due)
    if scr.over or os.time() >= t.due then return string.format(T("O tempo acabou às %s."), at) end
    return string.format(T("O tempo acaba às %s. Bloqueado, o Kindle não avisa."), at)
end

--- Once a minute. Returns in how many seconds to look again.
function Count.tick(scr)
    local t = scr.timer
    if not t or t.held then return 60 end
    local now = os.time()
    -- the Kindle time was set back: starts over, instead of lasting hours
    if t.due - now > t.minutes * 60 + 60 then Timer.start(t, t.minutes, now); t.stop = t.due end
    if now >= t.due then
        Count.finish(scr)
        return 60
    end
    local left = Count.left(t)
    if t.shown and t.shown ~= left then scr:refresh(scr:clockArea()) end
    t.shown = left
    local wait = (t.due - now) % 60
    return wait == 0 and 60 or wait
end

function Count.finish(scr)
    scr.over, scr.timer = scr.timer, nil
    scr.over_at, scr.touched = require("repouso_popup").now(), os.time()
    if scr.above then UIManager:close(scr.above); scr.above = nil end -- "Texto todo" would cover the notice
    scr:layout()
    Count.unblink(scr)
    local n = 0
    scr._blink = function()
        if scr.closed or not scr.over then return end
        n = n + 1
        scr.invert = n <= Count.BLINKS and n % 2 == 1 or nil
        if n <= Count.BLINKS then UIManager:scheduleIn(Count.BLINK_SECS, scr._blink) else scr._blink = nil end
        Safe.background("receita", scr.refresh, scr, nil, "full")
    end
    scr._blink()
end

function Count.unblink(scr)
    if scr._blink then UIManager:unschedule(scr._blink) end
    scr._blink, scr.invert = nil, nil
end

--- A tap on the notice: back to the step.
function Count.dismiss(scr)
    local since = require("repouso_popup").now() - scr.over_at
    if since >= 0 and since < Count.GUARD then return end
    Count.unblink(scr)
    scr.over = nil
    scr:refresh(nil, "full")
end

--- The end notice, full screen.
function Count.draw(scr, bb, x, y)
    local c, m, o = scr.c, scr.m, scr.over
    local w = scr.W - 2 * m
    bb:paintRect(x, y, scr.W, scr.H, c.bg)
    local step = scr.steps[o.step]
    local small, big = scr.f_lock[2], scr.sizes[1]
    local lh = select(2, scr:tall("Ág", small, w))
    local list = {
        { T("O tempo acabou"), big, c.text, scr:tall(T("O tempo acabou"), big, w) },
        { Text.time(o.minutes) .. " · " .. string.format(T("passo %d"), o.step) .. " · " .. os.date("%H:%M", o.due), small,
            c.secondary, lh },
        { Text.cut(step and step.text or "", Text.PIECE), small, c.text, 4 * lh },
        { T("Toque para continuar"), scr.f_btn, c.text, lh },
    }
    local gap, h = Style.px(20), 0
    for _, l in ipairs(list) do h = h + l[4] + gap end
    local ty = y + math.max(m, math.floor((scr.H - h) / 2))
    for _, l in ipairs(list) do
        local b = scr:box(l[1], l[2], w, l[3], l[4])
        b:paintTo(bb, x + m, ty)
        ty = ty + b:getSize().h + gap
        b:free()
    end
end

return Count
