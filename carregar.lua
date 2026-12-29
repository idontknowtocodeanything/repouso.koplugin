--[[--
7.22.1: the Repouso modules are in the lib/ folder (in the root, only what KOReader
and GitHub need to find there).

- install(): makes require("repouso_…") search in lib/. Only answers for those
  names; package.path, which belongs to all plugins, does not change.
- bridge(): up to 7.22 the update only knew the root .lua files and does not download
  lib/. Whoever comes from it receives this main.lua without the modules: here the version
  kept in .anterior opens in its place, already able to download the folder, and the same
  update window appears again to finish.
]]
local DIR = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
local Load = { DIR = DIR }

local function read(path)
    local f = io.open(DIR .. "/" .. path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function has(path)
    local f = io.open(DIR .. "/" .. path, "rb")
    if f then f:close() end
    return f ~= nil
end

local function version(path) return (read(path) or ""):match('version%s*=%s*"([%d%.]+)"') end

--- Called before the plugin files are swapped: remembers which version is in memory.
function Load.hold() Load.running = Load.running or version("_meta.lua") end

function Load.install()
    if package.loaded["repouso_carregar"] then return end
    package.loaded["repouso_carregar"] = Load
    table.insert(package.loaders, 2, function(name)
        if type(name) ~= "string" or not name:match("^repouso_[%w_]+$") then return nil end
        local path = DIR .. "/lib/" .. name .. ".lua"
        -- 7.32: files swapped, KOReader not restarted yet: what is opened for the first
        -- time comes from the copy of the version still in memory, never a mix of the two
        if Load.running and version(".anterior/_meta.lua") == Load.running and has(".anterior/lib/" .. name .. ".lua") then
            path = DIR .. "/.anterior/lib/" .. name .. ".lua"
        end
        local f = io.open(path, "rb")
        if not f then return "\n\tno file '" .. path .. "'" end
        f:close()
        local fn, err = loadfile(path)
        if not fn then error(err, 0) end
        return fn
    end)
end

--- Is main.lua from the time when the modules were in the root?
local function oldMain(path)
    local text = read(path)
    return text ~= nil and text:find("%S") ~= nil and not text:find("carregar.lua", 1, true)
end

--- "Voltar à versão anterior" through 7.22 removes from the root the modules this one
--- does not have there: they come back from the kept copy.
local function refill()
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(DIR .. "/.anterior", "mode") ~= "directory" then return end
    for name in lfs.dir(DIR .. "/.anterior") do
        local data = name:match("^repouso_[%w_]+%.lua$") and not has(name) and read(".anterior/" .. name)
        if data then
            local f = io.open(DIR .. "/" .. name .. ".novo", "wb")
            local ok = f and f:write(data)
            if f then ok = f:close() and ok end
            if ok then os.rename(DIR .. "/" .. name .. ".novo", DIR .. "/" .. name) end
        end
    end
end

--- The second part of the update is missing: notifies once per session, even without
--- Wi-Fi (the button asks for the connection). The 7.22 notice depends on Wi-Fi already being
--- on and does not say that the first part still runs the previous version.
local function askSecond(plugin)
    if type(plugin) ~= "table" or type(plugin.notifyUpdateOnOpen) ~= "function"
        or type(plugin.installUpdate) ~= "function" then return end
    local usual, shown = plugin.notifyUpdateOnOpen, false
    function plugin.notifyUpdateOnOpen(self)
        if shown then return false end
        if type(self.isReading) == "function" and self:isReading() then
            plugin._update_deferred = true -- on closing the book
            return false
        end
        local ok = pcall(function()
            local box = require("ui/widget/confirmbox"):new{
                text = "Falta a segunda parte da atualização do Repouso. Até lá, a versão anterior continua "
                    .. "funcionando, sem as correções da nova.\n\nAtualizar agora?",
                ok_text = "Atualizar", cancel_text = "Depois",
                ok_callback = function() self:installUpdate() end,
            }
            require("ui/uimanager"):show(box)
        end)
        shown = ok
        if not ok then return usual(self) end
        return true
    end
end

--- The previous version's plugin, when this one's modules are missing; else nil.
function Load.bridge()
    if has(".update/.pronto") then
        -- interrupted swap: finishes before any module is loaded (7.32: also within lib/;
        -- the main.lua running now may be the old one, so the finished one opens instead)
        local inlib = has("lib/repouso_updater.lua")
        local ok, U = pcall(dofile, DIR .. (inlib and "/lib" or "") .. "/repouso_updater.lua")
        if inlib and ok and U.finished_pending and not has(".update/.pronto") and not oldMain("main.lua") then
            for k in pairs(package.loaded) do -- repouso_safe, used by the swap
                if k ~= "repouso_carregar" and tostring(k):match("^repouso_") then package.loaded[k] = nil end
            end
            local plugin = dofile(DIR .. "/main.lua")
            local new = package.loaded["repouso_updater"]
            if type(new) == "table" then new.finished_pending = U.finished_pending end
            return plugin
        end
    end
    if oldMain("main.lua") then return dofile(DIR .. "/main.lua") end
    if has("lib/repouso_updater.lua") then return nil end
    local saved = oldMain(".anterior/main.lua")
    if saved then pcall(refill) end
    if not has("repouso_updater.lua") then return nil end
    local plugin
    if saved then
        local ok, res = pcall(dofile, DIR .. "/.anterior/main.lua")
        plugin = ok and res or nil
    end
    local Updater = require("repouso_updater")
    local wanted = Updater.wanted
    function Updater.wanted(path) return path:match("^lib/[%w_%-]+%.lua$") ~= nil or wanted(path) end
    -- the version that is running, not that of the already replaced _meta.lua
    local installed = Updater.installed
    function Updater.installed(dir)
        if dir and dir ~= DIR then return installed(dir) end
        return Updater.parseVersion(read(".anterior/_meta.lua")) or "0"
    end
    -- .anterior already has the full version; the folder is now half done
    function Updater.backup() return 0 end
    Load.bridged = true
    pcall(askSecond, plugin)
    return plugin
end

return Load
