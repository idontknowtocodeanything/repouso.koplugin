--[[--
Protected execution of Repouso taps and buttons.

A Lua error inside a KOReader event (tap, button, timer)
closes KOReader and returns to the Kindle home screen. Here the error becomes
a message on screen and a line in the diagnostics, and KOReader goes on.
]]

local Safe = { last_error = nil }

--[[ 6.0: during lock Repouso only uses what is already in memory
(prepared with the device awake). `locking` stays on while the sleep
screen is built; modules that read files return the last reading
without querying the disk. With nothing in memory (first lock after
opening KOReader), they read from disk as before and note it in `lock_misses`, which
Diagnostics shows. ]]
Safe.locking = false
Safe.lock_misses = nil
-- files written by Repouso itself: the memory of whoever read before
-- is no longer valid (lock reads again)
Safe.gen = 0
Safe.written = {}

--- true if `path` was not written after the reading made in `gen`.
function Safe.unchanged(path, gen)
    return gen ~= nil and (Safe.written[path] or 0) <= gen
end

--- 7.31: seconds since `at`. A mark in the future (Kindle clock went back) counts as
--- very old: before, the update only returned when the time caught up with the mark.
function Safe.since(at, now)
    local age = (now or os.time()) - (tonumber(at) or 0)
    return age >= -60 and age or math.huge
end

--- Notes that lock needed to read `what` from disk.
function Safe.lockMiss(what)
    if not Safe.locking then return end
    local m = Safe.lock_misses or {}
    for _, w in ipairs(m) do if w == what then return end end
    m[#m + 1] = what
    Safe.lock_misses = m
end

local function toLog(msg)
    pcall(function() require("repouso_log").err(msg) end)
end

local function report(where, err)
    local msg = tostring(where) .. ": " .. tostring(err)
    Safe.last_error = msg
    toLog(msg)
    pcall(function() require("logger").warn("Repouso: erro em", msg) end)
    pcall(function()
        local main = package.loaded["repouso_main"]
        if type(main) == "table" and main.diag then main.diag.last_error = msg end
    end)
    pcall(function()
        local UIManager = require("ui/uimanager")
        local InfoMessage = require("ui/widget/infomessage")
        -- 7.3: simple sentence; the whole error stays only in the log
        local T = require("repouso_i18n").T
        UIManager:show(InfoMessage:new{ text = T("Repouso: algo deu errado, mas nada foi perdido.") .. "\n\n"
            .. T("Detalhes em Repouso › Atualização e ajuda › Testes e diagnóstico › Ver diagnóstico."), timeout = 14 })
    end)
end

--- 5.3.1: returns a function that runs fn(...) right AFTER (protected).
--- For confirmation windows: KOReader calls ok_callback before
--- closing the box, so long work there left the box stuck on
--- screen, as if the tap had not registered. Scheduled, the box disappears first.
function Safe.later(where, fn, delay)
    return function(...)
        local args = { n = select("#", ...), ... }
        local UIManager = require("ui/uimanager")
        UIManager:scheduleIn(delay or 0.1, function() Safe.call(where, fn, unpack(args, 1, args.n)) end)
    end
end

--- Calls fn(...) protected. On error returns `fallback` (default true:
--- the event is considered handled and does not go on to other windows).
function Safe.call(where, fn, ...)
    local res = { n = 0 }
    local function pack(...) res = { n = select("#", ...), ... } end
    pack(pcall(fn, ...))
    if res[1] then return unpack(res, 2, res.n) end
    report(where, res[2])
    return true
end

--- For background work (downloads, precomputation, timers):
--- on error only notes it in the log and diagnostics, no window (may be locked).
function Safe.background(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return end
    local msg = tostring(where) .. ": " .. tostring(err)
    Safe.last_error = msg
    toLog(msg)
    pcall(function() require("logger").warn("Repouso: erro em", msg) end)
    pcall(function()
        local main = package.loaded["repouso_main"]
        if type(main) == "table" and main.diag then main.diag.last_error = msg end
    end)
end

--- Like Safe.call, but on error returns nil: for KOReader events
--- (suspend, wake, open book) that other plugins also need to receive.
function Safe.quiet(where, fn, ...)
    local res = { n = 0 }
    local function pack(...) res = { n = select("#", ...), ... } end
    pack(pcall(fn, ...))
    if res[1] then return unpack(res, 2, res.n) end
    report(where, res[2])
    return nil
end

--- Protects the taps of a whole menu (callback and hold_callback of each item).
function Safe.menu(items, prefix)
    for _, item in ipairs(items or {}) do
        if type(item) == "table" then
            local label = prefix .. " › " .. tostring(item.text or "item")
            if type(item.callback) == "function" then item.callback = Safe.wrap(label, item.callback) end
            if type(item.hold_callback) == "function" then item.hold_callback = Safe.wrap(label, item.hold_callback) end
            if type(item.sub_item_table) == "table" then Safe.menu(item.sub_item_table, label) end
        end
    end
    return items
end

--- Protects the buttons of a window (list of button rows).
function Safe.buttons(rows, prefix)
    for _, row in ipairs(rows or {}) do
        for _, b in ipairs(row) do
            if type(b.callback) == "function" then
                b.callback = Safe.wrap(prefix .. " › " .. tostring(b.text), b.callback)
            end
        end
    end
    return rows
end

--[[ 6.6.1, 7.19: the Kindle keeps writes in memory for a few seconds;
     if it shuts down meanwhile, a just-swapped file may end up
     empty or half-written. syncFile sends the open file to the card (before
     renaming) and syncDirs, the folders (after). It is the facility that
     KOReader uses in its settings; missing or failing here is not an error.
     With the card full, however, it is flush that fails, and the following close
     says it worked: so syncFile returns false and the write does not count.
     Check that the function exists: right after updating, the old version
     of this file is still in memory. ]]
local function ffiUtil(name)
    local ok, fu = pcall(require, "ffi/util")
    return ok and type(fu) == "table" and fu[name] or nil
end

function Safe.syncFile(f)
    if not f:flush() then return false end
    local fsync = ffiUtil("fsyncOpenedFile")
    if fsync then pcall(fsync, f) end
    return true
end
-- compiled, LuaJIT repeats the failed flush, and the repeat says it worked
if type(jit) == "table" then jit.off(Safe.syncFile) end

--- `dirs`: { [folder] = true }. Returns how many were requested.
function Safe.syncDirs(dirs)
    local fsync, n = ffiUtil("fsyncDirectory"), 0
    if not fsync then return 0 end
    for d in pairs(dirs) do
        n = n + 1
        pcall(fsync, d)
    end
    return n
end

--- Writes a file atomically: writes to "<path>.tmp" and renames.
--- If the device sleeps or shuts down midway, the old file stays whole.
function Safe.writeFile(path, data)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    local closed = f:close()
    if not ok or not closed then os.remove(tmp) return false end
    local renamed = os.rename(tmp, path)
    if not renamed then os.remove(tmp) return false end
    Safe.gen = Safe.gen + 1
    Safe.written[path] = Safe.gen
    return true
end

--- "Wrapped" version of fn.
function Safe.wrap(where, fn)
    if type(fn) ~= "function" then return fn end
    return function(...) return Safe.call(where, fn, ...) end
end

--- Protects methods of a widget class.
function Safe.methods(class, names, prefix)
    for _, m in ipairs(names) do
        if type(class[m]) == "function" then
            class[m] = Safe.wrap((prefix or "") .. m, class[m])
        end
    end
    return class
end

--- 7.32: an error while drawing closes KOReader (nothing above protects it). The screen of
--- `class` closes instead, with the usual notice; the error goes to the log once.
function Safe.paint(class, where)
    local paint = class.paintTo
    class.paintTo = function(self, bb, x, y)
        if self._paint_failed then return end
        local ok, err = pcall(paint, self, bb, x, y)
        if ok then return end
        self._paint_failed = true
        local UIManager = require("ui/uimanager")
        UIManager:nextTick(function()
            pcall(UIManager.close, UIManager, self, "full")
            report(where, err)
        end)
    end
    return class
end

--- 7.24: can it be called? KOReader wraps each plugin's actions (on…) in a
--- table that is called like a function: `type(x) == "function"` says no for them.
function Safe.callable(x)
    if type(x) == "function" then return true end
    local mt = type(x) == "table" and getmetatable(x)
    return type(mt) == "table" and type(mt.__call) == "function"
end

return Safe
