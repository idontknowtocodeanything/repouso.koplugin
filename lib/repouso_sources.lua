--[[--
Where the data comes from: Mindwtr and vault servers, calendars and folders.
Loaded by main.lua (mixin).
]]
return function(Dashboard, P)
local CalendarStore = P.CalendarStore
local DataStorage = P.DataStorage
local Device = P.Device
local Mindwtr = P.Mindwtr

--- Server chosen in KOReader's Cloud storage (or nil).
function Dashboard:mindwtrCloudRef()
    local ref = self:getSetting("mindwtr_cloud")
    if type(ref) == "table" and type(ref.address) == "string" and ref.address:match("^https?://") then
        return ref
    end
end

function Dashboard:mindwtrConfigured()
    if self:mindwtrCloudRef() then return true end
    local u = self:getSetting("mindwtr_url")
    return type(u) == "string" and u:match("^https?://") ~= nil
end

--- Address, user and password to download the tasks (or nil, error).
--- With a Cloud storage server, user and password are read from there
--- on the spot: changing the password in KOReader also applies to Repouso.
function Dashboard:mindwtrSource()
    local ref = self:mindwtrCloudRef()
    if ref then
        local srv = Mindwtr.findCloud(ref, Mindwtr.cloudServers())
        if not srv then
            return nil, "o servidor \"" .. tostring(ref.name or ref.address)
                .. "\" não está mais no Armazenamento em nuvem do KOReader"
        end
        return Mindwtr.joinUrl(srv.address, self:getSetting("mindwtr_folder") or srv.folder), srv.username, srv.password
    end
    local u = self:getSetting("mindwtr_url")
    if type(u) ~= "string" or not u:match("^https?://") then return nil, "endereço WebDAV não definido" end
    return u, self:getSetting("mindwtr_user"), self:getSetting("mindwtr_pass")
end

--- 6.6: the Obsidian vault server ({ name, address }, or nil).
function Dashboard:vaultCloudRef()
    local ref = self:getSetting("obsidian_cloud")
    if type(ref) == "table" and type(ref.address) == "string" and ref.address:match("^https?://") then
        return ref
    end
end

--- Everything vault sync needs (or nil, error). User and password
--- come from KOReader's Cloud storage, on the spot.
function Dashboard:vaultSource()
    local ref = self:vaultCloudRef()
    if not ref then return nil, "servidor do cofre não definido" end
    local dir = self:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then return nil, "pasta do cofre no Kindle não definida" end
    local srv = Mindwtr.findCloud(ref, Mindwtr.cloudServers())
    if not srv then
        return nil, "o servidor \"" .. tostring(ref.name or ref.address)
            .. "\" não está mais no Armazenamento em nuvem do KOReader"
    end
    -- 6.6.1: a single note (its name inside the folder), or the whole folder
    local only = self:getSetting("obsidian_note")
    if type(only) ~= "string" or only == "" then only = nil end
    return { address = srv.address, user = srv.username, pass = srv.password,
        folder = self:getSetting("obsidian_remote") or srv.folder, dir = dir, only = only,
        -- 7.0.3: with a single note, TaskNotes tasks come along
        extra = only and require("repouso_tasknotes").syncDirs(dir) or nil,
        manifest = self:icsDir() .. "/obsidian-sync.lua", deletes = self:vaultDeletesPath(),
        renames = self:vaultRenamesPath() }
end

function Dashboard:vaultRenamesPath() return self:icsDir() .. "/obsidian-renames.lua" end -- 7.24
function Dashboard:vaultDeletesPath() return self:icsDir() .. "/obsidian-deletes.lua" end

function Dashboard:icsDir()
    return self:getSetting("ics_dir") or (DataStorage:getDataDir() .. "/repouso")
end

--- All URLs: the menu ones + those in calendarios.txt (no repeats).
function Dashboard:calendarUrls()
    local all, seen = {}, {}
    local from_file, labels = {}, {}
    local ok, file_urls, file_labels = pcall(CalendarStore.fileUrls, self:icsDir())
    if ok then from_file, labels = file_urls, file_labels or {} end
    self._cal_labels = labels
    for _, list in ipairs{ self:getSetting("ics_urls"), from_file } do
        for _, u in ipairs(list) do
            if type(u) == "string" and not seen[u] then
                seen[u] = true
                table.insert(all, u)
            end
        end
    end
    return all, labels
end

function Dashboard:booksDir()
    local dir = self:getSetting("books_dir")
    if dir then return dir end
    dir = G_reader_settings and G_reader_settings:readSetting("home_dir")
    if dir then return dir end
    local ok, fmu = pcall(require, "apps/filemanager/filemanagerutil")
    if ok and fmu.getDefaultDir then return fmu.getDefaultDir() end
    return Device.home_dir or "/mnt/us/documents"
end
end
