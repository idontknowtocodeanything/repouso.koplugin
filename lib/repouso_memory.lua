--[[--
7.24: memory together with other plugins.

Storefront brings a "Memory Conductor": a queue for plugins' background
work (one at a time, with free memory) and a memory request to
all when it gets tight. Repouso only talks to it: uses what is already
loaded, never loads it, does not change its settings and, without it (or if it
errors), works as before. The queue is requested in repouso_bg.lua.
]]
local Memory = { ID = "repouso", MIN_API = 2 }

local known -- the Conductor Repouso has already introduced itself to

local function main()
    local D = package.loaded["repouso_main"]
    return type(D) == "table" and D or nil
end

--- A Repouso window open (panel, desk clock, notebook, game…)?
function Memory.windowOpen()
    local ok, UIManager = pcall(require, "ui/uimanager")
    for _, e in ipairs(ok and type(UIManager._window_stack) == "table" and UIManager._window_stack or {}) do
        local w = type(e) == "table" and e.widget
        if type(w) == "table" and (tostring(w.name):find("^repouso") or w.is_repouso_popup) then return true end
    end
    return false
end

--- The clock, Pomodoro, notebook and lock preparation are time-bound: while
--- one of them is in use, the Conductor does not hold Repouso's timers.
function Memory.foreground()
    local D = main()
    if D and (D._prep_until or 0) >= os.time() then return true end
    return Memory.windowOpen()
end

--- Releases what rebuilds itself. "soft": only with Repouso windows closed.
--- "critical": also with them open (what is on screen stays) and
--- cancels what is downloading in the background. Never: the lock snapshot, what
--- has not been saved yet, an image on screen. Draws nothing nor reads disk.
function Memory.reclaim(level)
    local critical = level == "critical"
    if critical then pcall(function() require("repouso_bg").cancelIdle("pouca memória") end) end
    local open = Memory.windowOpen()
    if open and not critical then return end
    local function call(mod, name)
        local m = package.loaded[mod] -- only what has already been loaded
        if type(m) == "table" and type(m[name]) == "function" then pcall(m[name]) end
    end
    call("repouso_main", "dropSpareCovers")
    call("repouso_handnote_notes", "forget") -- the handwritten note of the Notes page
    call("repouso_handtext", "release") -- the notes' drawings
    call("repouso_cards_data", "reset") -- the Bookshelf cards
    call("repouso_vaultnav", "invalidate") -- the list of vault notes
    -- (the link index is read on opening the window: with it open, it stays)
    if not open then call("repouso_vaultindex", "release") end
    local D = main()
    local cur = D and D.current
    local ok, tpl = pcall(function() return cur and cur:currentLockTemplate() end)
    -- the news: the lock Almanac shows headlines
    if ok and cur and tpl ~= "almanac" and tpl ~= "sheet" then call("repouso_rss", "invalidate") end
end

--- The Conductor loaded by Storefront, if usable; nil without it.
function Memory.conductor()
    local C = package.loaded["storefront_conductor"]
    if type(C) ~= "table" or type(C.requestSlot) ~= "function" then return nil end
    if (tonumber(C.API_VERSION) or 0) < Memory.MIN_API then return nil end
    if known ~= C and type(C.registerPlugin) == "function" then
        known = C
        pcall(C.registerPlugin, {
            plugin = Memory.ID, on_reclaim = Memory.reclaim, is_foreground = Memory.foreground,
        })
    end
    return C
end

--- The Diagnostics line. `free_kb`: free memory.
function Memory.text(free_kb)
    local C = package.loaded["storefront_conductor"]
    local state = "ausente"
    if type(C) == "table" then
        state = "versão que o Repouso não usa"
        if Memory.conductor() then
            local function ask(name)
                local ok, v = pcall(function() return C[name]() end)
                return ok and v
            end
            state = ask("isEnabled") == false and "desligado"
                or ask("isManagingOtherPlugins") and "presente, cuida também dos outros plugins" or "presente"
        end
    end
    return "Memory Conductor (Storefront): " .. state
        .. (free_kb and string.format(" · %d MB livres", math.floor(free_kb / 1024)) or "")
end

return Memory
