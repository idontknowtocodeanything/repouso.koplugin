--[[--
Exportar e importar as configurações.
Carregado por main.lua: require("repouso_export")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local DEFAULTS = shared.DEFAULTS
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local UIManager = shared.UIManager
local loadSettings = shared.loadSettings

---------------------------------------------------------------------------
-- 3.5: exportar e importar as configurações
---------------------------------------------------------------------------
-- O que vai para o arquivo: preferências, cidade, calendários e regras.
-- Não vão: senhas, estado interno (últimos downloads, avisos já mostrados).
local EXPORT_EXTRA = { "ics_dir", "books_dir", "tbr_collection", "weather_city", "weather_lat", "weather_lon",
    "pirate_key", "mindwtr_cloud", "mindwtr_folder", "mindwtr_url", "mindwtr_user",
    "obsidian_vault", "obsidian_cloud", "obsidian_remote", "obsidian_note",
    "holiday_state", "never_suggest", "calendar_rules", "hide_words", "hide_on_panel", "hide_on_lock" }
local EXPORT_SKIP = { last_fetch = true, mindwtr_last = true, mindwtr_pass = true, battery_log = true,
    vault_last = true, vault_text = true }

function Dashboard.exportKeys()
    local keys, seen = {}, {}
    for k in pairs(DEFAULTS) do if not EXPORT_SKIP[k] and not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    for _, k in ipairs(EXPORT_EXTRA) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
    table.sort(keys)
    return keys
end

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" or t == "boolean" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local keys = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, k in ipairs(keys) do
        local key = type(k) == "number" and ("[" .. k .. "]") or string.format("[%q]", k)
        parts[#parts + 1] = indent .. "    " .. key .. " = " .. serialize(v[k], indent .. "    ") .. ","
    end
    if #parts == 0 then return "{}" end
    return "{\n" .. table.concat(parts, "\n") .. "\n" .. indent .. "}"
end
Dashboard._serialize = serialize

function Dashboard:exportPath() return self:icsDir() .. "/repouso-config.lua" end

function Dashboard:exportSettings()
    local data = {}
    for _, k in ipairs(Dashboard.exportKeys()) do
        local v = loadSettings():readSetting(k)
        if v ~= nil then data[k] = v end
    end
    CalendarStore.ensureDir(self:icsDir())
    local text = "-- Configurações do Repouso (" .. os.date("%d-%m-%Y %H:%M") .. ").\n"
        .. "-- Pode ter endereços secretos de calendário e a chave do clima: não compartilhe.\n"
        .. "return " .. serialize(data) .. "\n"
    if not Safe.writeFile(self:exportPath(), text) then return nil, "não foi possível gravar" end
    local n = 0
    for _ in pairs(data) do n = n + 1 end
    return n
end

--- Lê o arquivo exportado (sem executar nada além de uma tabela). Tabela ou nil, erro.
function Dashboard.readExport(text)
    if type(text) ~= "string" or text == "" then return nil, "arquivo vazio" end
    if #text > 200000 then return nil, "arquivo grande demais" end
    local fn, err = loadstring(text, "repouso-config")
    if not fn then return nil, "arquivo com erro: " .. tostring(err) end
    setfenv(fn, {})
    local ok, data = pcall(fn)
    if not ok or type(data) ~= "table" then return nil, "o arquivo não tem as configurações" end
    return data
end

function Dashboard:importSettings(text)
    local data, err = Dashboard.readExport(text)
    if not data then return nil, err end
    local allowed = {}
    for _, k in ipairs(Dashboard.exportKeys()) do allowed[k] = true end
    local n = 0
    for k, v in pairs(data) do
        local def = DEFAULTS[k]
        local tv = type(v)
        if allowed[k] and (tv == "string" or tv == "number" or tv == "boolean" or tv == "table")
            and (def == nil or type(def) == tv) then
            self:setSetting(k, v)
            n = n + 1
        end
    end
    -- 7.16: um arquivo antigo pode trazer opções que saíram
    pcall(function()
        Dashboard.dropOptions716(Dashboard._store())
        local m = Dashboard._pending_mode
        Dashboard._pending_mode = nil
        if m then self:applyMode(m) end
    end)
    Dashboard.invalidateCaches()
    return n
end

function Dashboard:exportInteractive()
    local n, err = self:exportSettings()
    if not n then
        UIManager:show(InfoMessage:new{ text = "Não foi possível exportar: " .. tostring(err) })
        return
    end
    Log.info("configurações exportadas (" .. n .. " itens)")
    UIManager:show(InfoMessage:new{ text = string.format(
        "%d configurações salvas em\n%s\n\nGuarde o arquivo pelo USB. Ele pode ter endereços secretos de calendário "
            .. "e a chave do clima: não compartilhe. Senhas não vão para o arquivo.",
        n, self:exportPath()) })
end

function Dashboard:importInteractive()
    local path = self:exportPath()
    local f = io.open(path, "r")
    if not f then
        UIManager:show(InfoMessage:new{
            text = "Coloque o arquivo repouso-config.lua em\n" .. self:icsDir() .. "\ne tente de novo.",
        })
        return
    end
    local text = f:read("*a"); f:close()
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = "Trocar as configurações atuais pelas do arquivo repouso-config.lua?",
        ok_text = "Importar",
        ok_callback = function()
            local n, err = self:importSettings(text)
            if not n then
                UIManager:show(InfoMessage:new{ text = "Não foi possível importar: " .. tostring(err) })
                return
            end
            Log.info("configurações importadas (" .. n .. " itens)")
            UIManager:show(InfoMessage:new{ text = string.format("%d configurações importadas.", n) })
        end,
    })
end

end
