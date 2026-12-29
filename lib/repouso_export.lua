--[[--
Export and import the settings.
7.24: the same Export saves the local notes and handwritten pages in a zip.
Loaded by main.lua: require("repouso_export")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local DEFAULTS = shared.DEFAULTS
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local UIManager = shared.UIManager
local loadSettings = shared.loadSettings
local T = require("repouso_i18n").T

---------------------------------------------------------------------------
-- 3.5: export and import the settings
---------------------------------------------------------------------------
-- What goes into the file: preferences, city, calendars and rules.
-- What does not: passwords, internal state (last downloads, notices already shown).
local EXPORT_EXTRA = { "ics_dir", "books_dir", "tbr_collection", "weather_city", "weather_lat", "weather_lon",
    "pirate_key", "mindwtr_cloud", "mindwtr_folder", "mindwtr_url", "mindwtr_user",
    "obsidian_vault", "obsidian_cloud", "obsidian_remote", "obsidian_note",
    "holiday_state", "never_suggest", "calendar_rules", "hide_words", "hide_on_panel", "hide_on_lock",
    "bookshelf_cards_off", "news_max_age", "page_order", "page_extra",
    -- 7.26: each screen's layout and the Day parts
    "mode_lock", "mode_panel", "auto_day", "auto_book", "custom_lock", "custom_panel", "day_lock", "day_panel" }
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

-- 7.24: the address without "usuario:senha@"
local function bare(url) return type(url) == "string" and url:gsub("^(%a[%w+.-]*://)[^/?#]*@", "%1") or url end

function Dashboard:exportSettings()
    local data = {}
    for _, k in ipairs(Dashboard.exportKeys()) do
        local v = loadSettings():readSetting(k)
        if k == "mindwtr_url" then v = bare(v) end
        if k == "ics_urls" and type(v) == "table" then -- 7.31
            local urls = {}
            for i, u in ipairs(v) do urls[i] = bare(u) end
            v = urls
        end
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

---------------------------------------------------------------------------
-- 7.24: the copy of local notes (notas/) and handwritten pages (maos/)
---------------------------------------------------------------------------
-- The same folders as koreader/repouso: to restore, just copy them over.
-- The Obsidian vault is left out (it is on the server or computer).
Dashboard.ZIP_MAX = 64 * 1024 * 1024 -- bytes, adding up the files
Dashboard.ZIP_KEEP = 2               -- how many of our zips are kept

--- The copy's files, in order: { {name = "notas/x.md", path, size, mtime} },
--- the bytes, how many notes, how many handwritten pages and how many recipes.
function Dashboard:notesFiles()
    local lfs = require("libs/libkoreader-lfs")
    local base, out, bytes, notes, inks, recipes = self:icsDir(), {}, 0, 0, 0, 0
    local function walk(rel, want, depth)
        local ok, iter, st = pcall(lfs.dir, base .. "/" .. rel)
        if not ok then return end
        for f in iter, st do
            local name = rel .. "/" .. f
            local a = f:sub(1, 1) ~= "." and (lfs.symlinkattributes or lfs.attributes)(base .. "/" .. name)
            if a and a.mode == "directory" and depth < 8 then
                walk(name, want, depth + 1)
            elseif a and a.mode == "file" and not f:match("tmp$") and want(f) then
                out[#out + 1] = { name = name, path = base .. "/" .. name, size = a.size or 0, mtime = a.modification }
                bytes = bytes + (a.size or 0)
                if rel == "receitas" then recipes = recipes + 1
                elseif f:lower():match("%.md$") then notes = notes + 1 elseif f:match("%.tinta$") then inks = inks + 1 end
            end
        end
    end
    walk("notas", function() return true end, 1)
    walk("maos", function(f) return f:match("%.tinta$") or f:match("%.png$") end, 8)
    walk("receitas", function(f) return f:match("%.md$") end, 8) -- 7.26
    table.sort(out, function(a, b) return a.name < b.name end)
    return out, bytes, notes, inks, recipes
end

-- Checks the closed zip (a disk full at the end gives no write error) and marks
-- accented names as UTF-8, so Windows shows them right.
local function sealZip(path, n)
    local f = io.open(path, "r+b")
    if not f then return false end
    local function le(s, at, len)
        local v = 0
        for i = len - 1, 0, -1 do v = v * 256 + (s:byte(at + i) or 0) end
        return v
    end
    local size = f:seek("end")
    local eocd = size >= 22 and f:seek("set", size - 22) and f:read(22) or ""
    local cd_size, cd_at = le(eocd, 13, 4), le(eocd, 17, 4)
    local ok = eocd:sub(1, 4) == "PK\5\6" and le(eocd, 11, 2) == n and cd_at + cd_size + 22 == size
    local cd = ok and f:seek("set", cd_at) and f:read(cd_size) or ""
    local p = 1
    local function mark(at) -- bit 11 of the entry's options
        f:seek("set", at)
        local b = (f:read(1) or "\0"):byte()
        f:seek("set", at)
        if math.floor(b / 8) % 2 == 0 then ok = f:write(string.char(b + 8)) and ok end
    end
    for _ = 1, ok and n or 0 do
        if cd:sub(p, p + 3) ~= "PK\1\2" then ok = false; break end
        local len = le(cd, p + 28, 2)
        if cd:sub(p + 46, p + 45 + len):find("[\128-\255]") then
            mark(cd_at + p - 1 + 9)
            mark(le(cd, p + 42, 4) + 7)
        end
        p = p + 46 + len + le(cd, p + 30, 2) + le(cd, p + 32, 2)
    end
    ok = Safe.syncFile(f) and ok
    return f:close() and ok and true or false
end

--- Writes repouso-notas-AAAA-MM-DD.zip beside the settings file.
--- Returns { name, notes, inks, recipes }; nil with nothing to save; or nil and the error.
--- An error leaves nothing half done, nor touches earlier zips.
function Dashboard:exportNotes(now)
    local files, bytes, notes, inks, recipes = self:notesFiles()
    if #files == 0 then return nil end
    if bytes > Dashboard.ZIP_MAX then
        return nil, string.format("são %d MB, e o limite é %d MB. Copie pelo USB as pastas notas, maos e receitas",
            math.ceil(bytes / 1048576), math.floor(Dashboard.ZIP_MAX / 1048576))
    end
    local dir = self:icsDir()
    local name = "repouso-notas-" .. os.date("%Y-%m-%d", now or os.time()) .. ".zip"
    local tmp = dir .. "/" .. name .. ".tmp"
    local zip
    local ok, err = pcall(function()
        zip = require("ffi/archiver").Writer:new{}
        if not zip:open(tmp, "zip") then error("não foi possível criar o arquivo", 0) end
        for _, it in ipairs(files) do -- one at a time in memory
            local f = io.open(it.path, "rb")
            local data = f and f:read("*a")
            if f then f:close() end
            if not data then error("não deu para ler " .. it.name, 0) end
            -- the image is already compressed
            zip:setZipCompression(it.name:match("%.png$") and "store" or "deflate")
            if not zip:addFileFromMemory(it.name, data, it.mtime) then error("não foi possível gravar (disco cheio?)", 0) end
        end
    end)
    if zip then pcall(zip.close, zip) end
    if ok and not sealZip(tmp, #files) then ok, err = false, "não foi possível gravar (disco cheio?)" end
    if ok and not os.rename(tmp, dir .. "/" .. name) then ok, err = false, "não foi possível gravar" end
    if not ok then os.remove(tmp); return nil, tostring(err) end
    pcall(Safe.syncDirs, { [dir] = true })
    pcall(function() -- only ours, by name
        local old = {}
        for f in require("libs/libkoreader-lfs").dir(dir) do
            if f:match("^repouso%-notas%-%d%d%d%d%-%d%d%-%d%d%.zip$") and f ~= name then old[#old + 1] = f end
        end
        table.sort(old, function(a, b) return a > b end)
        for i = Dashboard.ZIP_KEEP, #old do os.remove(dir .. "/" .. old[i]) end
    end)
    return { name = name, notes = notes, inks = inks, recipes = recipes }
end

--- 7.24: is the text only a table of values? No function, loop, call or arithmetic,
--- and nothing precompiled: someone else's file neither freezes nor runs anything.
local function onlyTable(text)
    local pos, first = text:match("^\239\187\191()") or 1, true
    while true do
        if pos > #text + 1 then return false end -- text that does not close (the match would give nil)
        pos = text:match("^%s*()", pos)
        if pos > #text then return not first end
        local c, stop = text:sub(pos, pos), nil
        local word = text:match("^[%a_][%w_]*", pos)
        if text:find("^%-%-", pos) then
            if text:find("^%[=*%[", pos + 2) then return false end
            stop = text:match("^[^\r\n]*()", pos)
        elseif first then
            if word ~= "return" then return false end
            first, stop = false, pos + #word
        elseif word then -- a key, or true, false and nil: nothing that calls or accesses
            stop = pos + #word
            if not text:find("^%s*[=,;}%]]", stop) then return false end
        elseif c == '"' or c == "'" then
            stop = pos + 1
            while stop <= #text and text:sub(stop, stop) ~= c do
                stop = stop + (text:sub(stop, stop) == "\\" and 2 or 1)
            end
            stop = stop + 1
        elseif c:find("%d") then
            stop = text:match("^[%w%.]+()", pos)
        elseif c:find("[{}%],;=%-]") or c == "[" and not text:find("^[%[=]", pos + 1) then
            stop = pos + 1
        end
        if not stop then return false end
        pos = stop
    end
end

--- Reads the exported file (executing nothing but a table). Table or nil, error.
function Dashboard.readExport(text)
    if type(text) ~= "string" or text == "" then return nil, "arquivo vazio" end
    if #text > 200000 then return nil, "arquivo grande demais" end
    if not onlyTable(text) then return nil, "o arquivo não tem as configurações" end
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
            if k == "ics_urls" then -- 7.31: same, for the calendars
                local mine = {}
                for _, u in ipairs(self:getSetting(k) or {}) do mine[bare(u)] = u end
                for i, u in ipairs(v) do v[i] = mine[u] or u end
            end
            -- 7.24: the same address, only without the password: the one here stays, which works
            if not (k == "mindwtr_url" and v == bare(self:getSetting(k))) then self:setSetting(k, v) end
            n = n + 1
        end
    end
    -- 7.16: an old file may bring removed options
    pcall(function()
        Dashboard.dropOptions716(Dashboard._store())
        local m = Dashboard._pending_mode
        Dashboard._pending_mode = nil
        if m or data.mode_lock or data.mode_panel then self:applyMode(m or "keep") end
        -- 7.27: an old file, with only the screen design: the closest layout, not Automatic from here
        if data.mode_lock == nil and data.lock_template ~= nil and self:currentMode("lock") == "smart" then
            self:applyMode(Dashboard.guessMode(function(k) return data[k] end), nil, "lock")
        end
    end)
    Dashboard.invalidateCaches()
    return n
end

local function zipCount(zip)
    local bits = {}
    if zip.notes > 0 then bits[1] = zip.notes == 1 and T("1 nota") or string.format(T("%d notas"), zip.notes) end
    if zip.inks > 0 then
        bits[#bits + 1] = zip.inks == 1 and T("1 página à mão") or string.format(T("%d páginas à mão"), zip.inks)
    end
    if (zip.recipes or 0) > 0 then
        bits[#bits + 1] = zip.recipes == 1 and T("1 receita") or string.format(T("%d receitas"), zip.recipes)
    end
    return #bits > 0 and table.concat(bits, ", ") or T("os arquivos da pasta notas")
end

function Dashboard:exportInteractive()
    local n, err = self:exportSettings()
    if not n then
        UIManager:show(InfoMessage:new{ text = T("Não foi possível exportar: ") .. tostring(err) })
        return
    end
    Log.info("configurações exportadas (" .. n .. " itens)")
    -- 7.24: notes afterwards; an error in them does not change what was already saved
    local wait = InfoMessage:new{ text = T("Guardando as notas…") }
    UIManager:show(wait)
    UIManager:forceRePaint()
    local okz, zip, zerr = pcall(self.exportNotes, self)
    if not okz then zip, zerr = nil, tostring(zip) end
    UIManager:close(wait)
    if zip then
        Log.info(string.format("notas exportadas (%d notas, %d páginas à mão, %d receitas)", zip.notes, zip.inks,
            zip.recipes or 0))
        UIManager:show(InfoMessage:new{ text = string.format(
            T("Salvos em %s: repouso-config.lua (%d configurações) e %s (%s).\n\nPara ter as notas de volta, copie as pastas "
                .. "do zip para essa mesma pasta.\n\nNão compartilhe: há endereços de calendário e a chave do clima."),
            self:icsDir(), n, zip.name, zipCount(zip)) })
        return
    end
    if zerr then Log.add("aviso", "notas não exportadas: " .. zerr) end
    UIManager:show(InfoMessage:new{ text = string.format(
        T("%d configurações salvas em\n%s\n\nNão compartilhe o arquivo: há endereços de calendário e a chave do clima. "
            .. "Senhas não vão nele."),
        n, self:exportPath()) .. (zerr and "\n\n" .. string.format(T("As notas não foram guardadas: %s."), zerr) or "") })
end

function Dashboard:importInteractive()
    local path = self:exportPath()
    local f = io.open(path, "r")
    if not f then
        UIManager:show(InfoMessage:new{
            text = string.format(T("Coloque o arquivo repouso-config.lua em\n%s\ne tente de novo."), self:icsDir()),
        })
        return
    end
    local text = f:read("*a"); f:close()
    require("repouso_popup").confirm({
        text = T("Trocar as configurações atuais pelas do arquivo repouso-config.lua?"),
        ok_text = T("Importar"),
        ok_callback = function()
            local n, err = self:importSettings(text)
            if not n then
                UIManager:show(InfoMessage:new{ text = T("Não foi possível importar: ") .. tostring(err) })
                return
            end
            Log.info("configurações importadas (" .. n .. " itens)")
            UIManager:show(InfoMessage:new{ text = string.format(T("%d configurações importadas."), n) })
        end,
    })
end

end
