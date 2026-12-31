--[[--
5.9: tasks in a separate process (like KOReader's Trapper).

Downloading a calendar, the weather or tasks takes seconds and, running in
KOReader, froze the screen (and a lock midway waited for the download to end).
Here the task runs in a child process: KOReader keeps responding and only
checks now and then whether it has finished. The child only writes files and
returns a simple table; the caller applies the result.

Without the feature (old KOReader, no string.buffer, fork refused), `run`
returns nil and the caller runs the old way.

7.24: with Storefront's Memory Conductor (repouso_memory.lua), the task asks
for its turn before opening the process: one at a time among plugins, with free
memory. What you asked for waits at most ASKED_WAIT and then starts
anyway; automatic work that got no turn is left for the next update.
]]

local Bg = {
    enabled = true,   -- can be disabled in the menu (Updates and help › Tests and diagnostics)
    POLL = 0.5,       -- check every half second
    ASKED_WAIT = 20,  -- wait for the turn: what you asked for (then starts anyway)
    IDLE_WAIT = 120,  -- and the automatic (then left for the next)
    running = {},     -- pid -> control, for diagnostics and for cancelling
    waiting = {},     -- control -> true: waiting for the turn
    last = nil,       -- { name, ok, secs, err } of the last task
}

local function ffiutil()
    local ok, fu = pcall(require, "ffi/util")
    if ok and type(fu) == "table" and type(fu.runInSubProcess) == "function"
        and type(fu.isSubProcessDone) == "function" and type(fu.readAllFromFD) == "function"
        and type(fu.getNonBlockingReadSize) == "function" and type(fu.writeToFD) == "function"
        and type(fu.terminateSubProcess) == "function" then
        return fu
    end
    return nil
end

local function codec()
    local ok, b = pcall(require, "string.buffer")
    if ok and type(b) == "table" and type(b.encode) == "function" and type(b.decode) == "function" then return b end
    return nil
end

function Bg.available()
    return Bg.enabled and ffiutil() ~= nil and codec() ~= nil
end

--- Copy `v` keeping only what crosses from one process to another
--- (text, number, boolean and tables of these). The rest becomes nil.
function Bg.plain(v, depth)
    local t = type(v)
    if t == "string" or t == "number" or t == "boolean" then return v end
    if t ~= "table" or (depth or 0) > 6 then return nil end
    local out = {}
    for k, x in pairs(v) do
        local tk = type(k)
        if tk == "string" or tk == "number" then
            local y = Bg.plain(x, (depth or 0) + 1)
            if y ~= nil then out[k] = y end
        end
    end
    return out
end

--- Reap the finished process (leaving no zombie), without waiting.
local function reap(fu, pid, fd, tries)
    local UIManager = require("ui/uimanager")
    tries = tries or 0
    local okd, done = pcall(fu.isSubProcessDone, pid)
    if (okd and done) or tries > 120 then
        if fd then pcall(fu.readAllFromFD, fd) end -- close our side
        return
    end
    UIManager:scheduleIn(1, function() reap(fu, pid, fd, tries + 1) end)
end

--[[--
Run `task()` in a child process. `task` returns a simple table.
`on_done(ok, result_or_error)` runs in KOReader when it finishes, fails,
exceeds `timeout` seconds awake or is cancelled. Returns a control
{ cancel = function(why) }, or nil if another process couldn't be used
(the caller runs the old way).
`opts`: { asked = true (you asked, now), still = function() (after the
wait, can it still start? false, reason) }. on_done(false, reason, true): didn't start or stopped to make
room; goes next time.
]]
function Bg.run(name, task, on_done, timeout, opts)
    if not Bg.enabled then return nil end
    local fu, buf = ffiutil(), codec()
    if not (fu and buf) then return nil end
    local okm, C = pcall(function() return require("repouso_memory").conductor() end)
    if okm and C then
        local took, h = Bg._queued(C, fu, buf, name, task, on_done, timeout, opts or {})
        if took then return h end
    end
    return Bg._start(fu, buf, { name = name, asked = opts and opts.asked }, task, on_done, timeout)
end

local WHY = {
    lease_expired = "demorou demais", suspend = "Kindle bloqueado", suspended = "Kindle bloqueado",
    low_memory = "pouca memória", preempted = "pouca memória",
}

--[[--
The same task, with the turn requested from Conductor `C`. Returns whether it kept the
task and the control (nil: the turn came, but the process didn't open). The turn is
returned only once, before `on_done`, which never runs inside a Conductor
call: it may be in the middle of a lock or a memory cleanup.
]]
function Bg._queued(C, fu, buf, name, task, on_done, timeout, opts)
    local UIManager = require("ui/uimanager")
    local h = { name = name, asked = opts.asked }
    local ended, started, release, slot, late = false, false, nil, nil, nil
    local function finish(ok, res, later)
        if ended then return end
        ended = true
        Bg.waiting[h] = nil
        if late then UIManager:unschedule(late) end
        if release then pcall(release) end -- it finished
        if slot then pcall(slot.cancel) end -- or didn't even start (after finishing, does nothing)
        UIManager:nextTick(function() Bg._deliver(name, on_done, ok, res, later) end)
    end
    local function begin()
        if ended or started then return false end
        if opts.still then
            local oks, still, why = pcall(opts.still)
            if oks and not still then finish(false, why or "cancelada", true); return true end
        end
        started = true
        Bg.waiting[h] = nil
        if late then UIManager:unschedule(late); late = nil end
        return Bg._start(fu, buf, h, task, finish, timeout, true) ~= nil
    end
    -- stopped or didn't start because of the Conductor; whatever already has an answer is used
    local function stop(reason)
        if ended then return end
        local why = WHY[reason] or "sem vez agora"
        if started then return h.cancel(why, not h.asked) end
        -- the Conductor stayed asleep with the Kindle awake: the old way
        if reason == "suspended" then
            local D = package.loaded["repouso_main"]
            if not (type(D) == "table" and D._suspended) and begin() then return end
        end
        finish(false, why, true)
    end
    function h.cancel(why, later) finish(false, why or "cancelada", later or nil) end -- _start sets its own
    -- the same automatic work already waits for its turn: one is enough. (The Conductor's
    -- duplicate key won't do: it would drop this one without telling the caller)
    for other in pairs(opts.asked and {} or Bg.waiting) do
        if other.name == name and not other.asked then
            finish(false, "já está na fila", true)
            return true, h
        end
    end
    Bg.waiting[h] = true
    local sync, failed = true, false
    local ok, res = pcall(C.requestSlot, {
        plugin = "repouso", task = name, subprocess = true, lease_s = (timeout or 60) + 30,
        priority = opts.asked and "interactive_bg" or "idle_bg",
        run = function(done)
            if ended or started then return done() end
            release = done
            if begin() then return end
            if sync then failed = true; done(); return end
            finish(false, "não deu para abrir outro processo")
        end,
        cancel = stop, on_rejected = stop,
    })
    sync = false
    if not ok or failed then -- Conductor error (not started), or the fork didn't open
        if started and not failed then return true, h end
        Bg.waiting[h] = nil
        if ended then return true, h end
        ended = true
        return failed, nil
    end
    slot = type(res) == "table" and type(res.cancel) == "function" and res or nil
    if ended then
        if slot then pcall(slot.cancel) end
    elseif not started then
        late = function()
            late = nil
            if ended or started then return end
            if not opts.asked then return finish(false, "outro plugin está ocupado", true) end
            if slot then pcall(slot.cancel); slot = nil end
            if not begin() then finish(false, "não deu para abrir outro processo") end
        end
        UIManager:scheduleIn(opts.asked and Bg.ASKED_WAIT or Bg.IDLE_WAIT, late)
    end
    return true, h
end

--- Deliver the result to whoever requested the task.
function Bg._deliver(name, on_done, ...)
    local okc, err = pcall(on_done, ...)
    if not okc then
        pcall(function() require("repouso_log").err("depois de " .. tostring(name) .. ": " .. tostring(err)) end)
    end
end

--- Open the process and monitor it. `h`: the control, with the name. `raw`: `on_done`
--- is the end of the turn in the Conductor, not whoever requested the task.
function Bg._start(fu, buf, h, task, on_done, timeout, raw)
    local UIManager = require("ui/uimanager")
    local name = h.name
    local okf, pid, fd = pcall(fu.runInSubProcess, function(_, wfd)
        local srv = package.loaded["repouso_recipe_server"] -- 7.26: the phone connections are KOReader's
        if srv then pcall(srv.inChild) end
        local okt, res = pcall(task)
        local out = { ok = okt, res = Bg.plain(res) }
        if not okt then out.res = tostring(res) end
        local oke, s = pcall(buf.encode, out)
        if not oke then s = buf.encode({ ok = false, res = "resultado ilegível" }) end
        fu.writeToFD(wfd, s, true)
    end, true)
    if not (okf and pid and fd) then return nil end
    h.pid = pid
    local done, ticks = false, 0
    local limit = math.max(1, math.floor((timeout or 60) / Bg.POLL))
    Bg.running[pid] = h
    local function finish(ok, res, later)
        if done then return end
        done = true
        Bg.running[pid] = nil
        Bg.last = { name = name, ok = ok and true or false, secs = math.floor(ticks * Bg.POLL + 0.5),
            err = (not ok) and tostring(res) or nil, at = os.time() }
        if raw then on_done(ok, res, later) else Bg._deliver(name, on_done, ok, res, later) end
    end
    local function readResult()
        local okr, s = pcall(fu.readAllFromFD, fd)
        fd = nil
        reap(fu, pid, nil)
        if not okr or type(s) ~= "string" or s == "" then return finish(false, "o processo terminou sem resposta") end
        local okd, t = pcall(buf.decode, s)
        if okd and type(t) == "table" then return finish(t.ok, t.res) end
        return finish(false, "resposta ilegível")
    end
    local function poll()
        if done then return end
        ticks = ticks + 1 -- count only awake time (asleep, nothing runs)
        local oks, size = pcall(fu.getNonBlockingReadSize, fd)
        if oks and size and size ~= 0 then return readResult() end
        local okd, exited = pcall(fu.isSubProcessDone, pid)
        if okd and exited then
            -- finished: what it wrote is still in the pipe
            oks, size = pcall(fu.getNonBlockingReadSize, fd)
            if oks and size and size ~= 0 then
                local okr, s = pcall(fu.readAllFromFD, fd)
                fd = nil
                local okd2, t = pcall(buf.decode, okr and s or "")
                if okd2 and type(t) == "table" then return finish(t.ok, t.res) end
                return finish(false, "resposta ilegível")
            end
            pcall(fu.readAllFromFD, fd)
            fd = nil
            return finish(false, "o processo terminou sem resposta")
        end
        if ticks >= limit then return h.cancel("tempo esgotado") end
        UIManager:scheduleIn(Bg.POLL, poll)
    end
    --- `later`: to make room (an answer already received counts).
    function h.cancel(why, later)
        if done then return end
        if later ~= nil then
            local oks, size = pcall(fu.getNonBlockingReadSize, fd)
            if oks and size and size ~= 0 then return readResult() end
        end
        pcall(fu.terminateSubProcess, pid)
        local rfd = fd
        fd = nil
        reap(fu, pid, rfd)
        finish(false, why or "cancelada", later or nil)
    end
    UIManager:scheduleIn(Bg.POLL, poll)
    return h
end

--- End everything running (when KOReader closes; 7.34.2: or the Kindle locks and the Wi-Fi was ours).
--- `later`: an answer already received counts, and what did not start or finish goes next time.
function Bg.cancelAll(why, later)
    local list = {} -- (cancelling changes the lists)
    for _, h in pairs(Bg.running) do list[#list + 1] = h end
    for h in pairs(Bg.waiting) do list[#list + 1] = h end
    for _, h in ipairs(list) do pcall(h.cancel, why or "encerrada", later) end
end

--- Is there a task running or waiting for its turn?
function Bg.busy() return next(Bg.running) ~= nil or next(Bg.waiting) ~= nil end

--- 7.24: memory running out: automatic work stops and is left for next time.
function Bg.cancelIdle(why)
    local list = {}
    for _, h in pairs(Bg.running) do if not h.asked then list[#list + 1] = h end end
    for h in pairs(Bg.waiting) do if not h.asked then list[#list + 1] = h end end
    for _, h in ipairs(list) do pcall(h.cancel, why, true) end
end

return Bg
