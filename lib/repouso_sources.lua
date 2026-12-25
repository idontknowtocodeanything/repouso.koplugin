--[[--
De onde vêm os dados: servidores do Mindwtr e do cofre, calendários e pastas.
Carregado por main.lua (mixin).
]]
return function(Dashboard, P)
local CalendarStore = P.CalendarStore
local DataStorage = P.DataStorage
local Device = P.Device
local Mindwtr = P.Mindwtr

--- Servidor escolhido no Armazenamento em nuvem do KOReader (ou nil).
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

--- Endereço, usuário e senha para baixar as tarefas (ou nil, erro).
--- Com um servidor do Armazenamento em nuvem, usuário e senha são lidos de lá
--- na hora: trocar a senha no KOReader vale também para o Repouso.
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

--- 6.6: o servidor do cofre do Obsidian ({ name, address }, ou nil).
function Dashboard:vaultCloudRef()
    local ref = self:getSetting("obsidian_cloud")
    if type(ref) == "table" and type(ref.address) == "string" and ref.address:match("^https?://") then
        return ref
    end
end

--- Tudo que a sincronização do cofre precisa (ou nil, erro). Usuário e senha
--- vêm do Armazenamento em nuvem do KOReader, na hora.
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
    -- 6.6.1: uma nota só (o nome dela dentro da pasta), ou a pasta inteira
    local only = self:getSetting("obsidian_note")
    if type(only) ~= "string" or only == "" then only = nil end
    return { address = srv.address, user = srv.username, pass = srv.password,
        folder = self:getSetting("obsidian_remote") or srv.folder, dir = dir, only = only,
        -- 7.0.3: com uma nota só, as tarefas do TaskNotes vêm junto
        extra = only and require("repouso_tasknotes").syncDirs(dir) or nil,
        manifest = self:icsDir() .. "/obsidian-sync.lua", deletes = self:vaultDeletesPath(),
        renames = self:vaultRenamesPath() }
end

function Dashboard:vaultRenamesPath() return self:icsDir() .. "/obsidian-renames.lua" end -- 7.24
function Dashboard:vaultDeletesPath() return self:icsDir() .. "/obsidian-deletes.lua" end

function Dashboard:icsDir()
    return self:getSetting("ics_dir") or (DataStorage:getDataDir() .. "/repouso")
end

--- Todas as URLs: as do menu + as do arquivo calendarios.txt (sem repetir).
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
