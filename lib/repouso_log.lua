--[[--
Repouso's own log: koreader/repouso/.cache/repouso.log

Keeps the events that help understand a problem: start (with version),
locks, downloads and errors. Each line is only appended to the file (cheap
and safe); the file is trimmed to the last lines when KOReader opens,
never at lock time. Nothing here may raise an error to the caller.
]]

local Log = { dir = nil, pending = {}, MAX_LINES = 200 }

function Log.path()
    return Log.dir and (Log.dir .. "/.cache/repouso.log") or nil
end

--- 7.1: with the Kindle locking or asleep, nothing goes to disk: the line
--- waits in memory and is written with the next one, once awake.
--- (`Log.asleep` is set by the plugin on lock and cleared on wake.)
local function quiet()
    if Log.asleep then return true end
    local Safe = package.loaded["repouso_safe"]
    return type(Safe) == "table" and Safe.locking and true or false
end

local hold = false -- 7.28: this line waits (Log.later)
local function append(line)
    local path = Log.path()
    if not path or (line and (hold or quiet())) then
        if line then
            table.insert(Log.pending, line)
            if #Log.pending > 50 then table.remove(Log.pending, 1) end
        end
        return
    end
    local f = io.open(path, "a")
    if not f then return end
    if #Log.pending > 0 then
        local pending = Log.pending
        Log.pending = {}
        for _, l in ipairs(pending) do f:write(l, "\n") end
    end
    if line then f:write(line, "\n") end
    f:close()
end

--- 7.1: writes what waited for the Kindle to wake (nothing, if none pending).
function Log.flushPending()
    if #Log.pending == 0 or quiet() then return false end
    pcall(append, nil)
    return true
end

--- 7.24: without the user and password of an address, with or without "https://".
function Log.clean(text)
    return (tostring(text or ""):gsub("(%a+://)[^%s/]*@", "%1"):gsub("[^%s/(]+:[^%s/]*@", ""))
end

--- Appends a line: "12-12-2026 14:03:05 [erro] text".
function Log.add(level, ...)
    local n, args = select("#", ...), { ... }
    pcall(function()
        local parts = {}
        for i = 1, n do parts[#parts + 1] = tostring(args[i]) end
        local msg = Log.clean(table.concat(parts, " ")):gsub("[\r\n]+", " | ")
        if #msg > 400 then msg = msg:sub(1, 400) .. "…" end
        append(string.format("%s [%s] %s", os.date("%d-%m-%Y %H:%M:%S"), level or "info", msg))
    end)
end
function Log.info(...) Log.add("info", ...) end
function Log.warn(...) Log.add("aviso", ...) end
function Log.err(...) Log.add("erro", ...) end

--- 7.28: the line waits for the next write (not worth a disk trip just for it).
function Log.later(...)
    hold = true
    pcall(Log.add, "info", ...)
    hold = false
end

--- Last `n` lines (most recent last).
function Log.tail(n)
    Log.flushPending()
    local out = {}
    pcall(function()
        local path = Log.path()
        local f = path and io.open(path, "r")
        if not f then return end
        for line in f:lines() do
            out[#out + 1] = line
            if #out > (n or 30) * 2 then
                local keep = {}
                for i = #out - (n or 30) + 1, #out do keep[#keep + 1] = out[i] end
                out = keep
            end
        end
        f:close()
    end)
    local start = math.max(1, #out - (n or 30) + 1)
    local res = {}
    for i = start, #out do res[#res + 1] = out[i] end
    return res
end

--- Sets the folder, writes what was pending and trims the file.
function Log.setDir(dir)
    pcall(function()
        Log.dir = dir
        local okl, lfs = pcall(require, "libs/libkoreader-lfs")
        if not okl then okl, lfs = pcall(require, "lfs") end
        if okl and lfs.attributes(dir .. "/.cache", "mode") ~= "directory" then
            if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
            lfs.mkdir(dir .. "/.cache")
        end
        -- trim: keeps the last MAX_LINES (atomic write)
        local lines = Log.tail(Log.MAX_LINES * 2)
        if #lines > Log.MAX_LINES * 1.5 then
            local keep = {}
            for i = #lines - Log.MAX_LINES + 1, #lines do keep[#keep + 1] = lines[i] end
            require("repouso_safe").writeFile(Log.path(), table.concat(keep, "\n") .. "\n")
        end
        if not quiet() then append(nil) end
    end)
end

function Log.clear()
    pcall(function() local p = Log.path(); if p then os.remove(p) end end)
end

return Log
