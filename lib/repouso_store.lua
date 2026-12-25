--[[--
7.28: writing of the settings (settings/repouso.lua), through a single path.

KOReader writes over the file and does not see a full card: the first
write truncated the settings and the next put the truncated file in place of the
copy (.old). Here the text goes to a temporary file, and only a complete one
is renamed. The format, names and 60 s rule of the copy are
KOReader's (luasettings.lua), which still reads both.
]]
local lfs = require("libs/libkoreader-lfs")
local Safe = require("repouso_safe")

local Store = {}

--- Does the file open? Only once per session: after that, it is what we wrote.
local function opens(path)
    local fn = loadfile(path)
    if not fn then return false end
    local ok, t = pcall(setfenv(fn, {}))
    return ok and type(t) == "table"
end

--- Writes `text` whole or leaves everything as it was. true or false.
local function write(st, text)
    local path = st.file
    local tmp, old = path .. ".tmp", path .. ".old"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(text)
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end
    if not f:close() or not ok or lfs.attributes(tmp, "size") ~= #text then os.remove(tmp); return false end
    -- the copy: the previous file, untouched for over 60 s, and only if it opens
    local at, moved = lfs.attributes(path, "modification"), false
    if at and at < os.time() - 60 and (st._opens or opens(path)) then moved = os.rename(path, old) end
    if not os.rename(tmp, path) then
        if moved then os.rename(old, path) end
        os.remove(tmp)
        return false
    end
    st._opens = true
    if Safe.syncDirs then pcall(Safe.syncDirs, { [path:match("^(.*)/[^/]*$") or "."] = true }) end
    return true
end

--- Swaps the flush of `st` (LuaSettings) for the safe one: returns false if not written.
function Store.wrap(st)
    local before = st.flush
    function st.flush(self)
        local okd, dump = pcall(require, "dump")
        local okt, text = false, nil
        if okd and type(self.file) == "string" then okt, text = pcall(dump, self.data, nil, true) end
        if not okt or type(text) ~= "string" then return before(self) end -- another KOReader: as it did
        return write(self, "-- " .. self.file .. "\nreturn " .. text .. "\n") and self or false
    end
    return st
end

--- Writes the settings. If it fails: they stay valid in memory, the person is
--- told once (until writing works again) and "save later" tries again.
function Store.save(D, st)
    local ok, res = pcall(st.flush, st)
    if ok and res ~= false then
        D._soft_dirty, D._save_told = nil, nil
        return true
    end
    D._soft_dirty = true
    if D.softLater then D.softLater(D.SOFT_DELAY) end
    if not D._save_told and not D._child and not D._suspended and not Safe.locking then
        D._save_told = true
        pcall(function()
            require("repouso_log").warn("ajustes não gravados: " .. (ok and "cartão cheio?" or tostring(res)))
        end)
        pcall(function()
            require("ui/uimanager"):show(require("ui/widget/infomessage"):new{ timeout = 10,
                text = require("repouso_i18n").T("Não deu para gravar os ajustes (cartão cheio?). Eles valem por "
                    .. "enquanto. Libere espaço: o Repouso tenta de novo sozinho.") })
        end)
    end
    return false
end

return Store
