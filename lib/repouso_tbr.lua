--[[--
"Quero ler" (To Be Read) list for the next reads.

Search order:
  1. Collection chosen in the Repouso menu (if any)
  2. SimpleUI settings: any book list stored under a
     key like "tbr", "to_be_read", "toberead", "want_to_read",
     "quero_ler"… in G_reader_settings (keys "simpleui…") or in the files
     settings/simpleui*.lua
  3. KOReader collection named like "To Be Read", "TBR", "Quero ler",
     "Para ler", "A ler", "Want to read"

The list order is preserved: the first book in the list is the next read.
]]

local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local TbrList = {}

-- recognized collection names (compared without accents/case/spaces)
local COLLECTION_NAMES = {
    "toberead", "tbr", "queroler", "paraler", "aler", "wanttoread",
    "proximasleituras", "proximasleituras", "fila", "queue", "readinglist",
    "listadeleitura",
}

-- key fragments that indicate a "want to read" list in SimpleUI settings
local KEY_HINTS = { "tbr", "toberead", "to_be_read", "wanttoread", "want_to_read",
                    "queroler", "quero_ler", "readinglist", "reading_list" }

-- lower() doesn't touch accented capitals (UTF-8), so they go in the map
local ACCENTS = { ["á"]="a", ["à"]="a", ["â"]="a", ["ã"]="a", ["é"]="e", ["ê"]="e",
                  ["í"]="i", ["ó"]="o", ["ô"]="o", ["õ"]="o", ["ú"]="u", ["ü"]="u", ["ç"]="c",
                  ["Á"]="a", ["À"]="a", ["Â"]="a", ["Ã"]="a", ["É"]="e", ["Ê"]="e",
                  ["Í"]="i", ["Ó"]="o", ["Ô"]="o", ["Õ"]="o", ["Ú"]="u", ["Ü"]="u", ["Ç"]="c" }

local function normalize(s)
    s = tostring(s or ""):lower()
    for k, v in pairs(ACCENTS) do s = s:gsub(k, v) end
    return (s:gsub("[^%w]", ""))
end

local function isCollectionName(name)
    local n = normalize(name)
    for _, c in ipairs(COLLECTION_NAMES) do
        if n == c then return true end
    end
    return false
end

local function keyLooksTbr(key)
    local k = tostring(key):lower()
    for _, h in ipairs(KEY_HINTS) do
        if k:find(h, 1, true) then return true end
    end
    return false
end

local function looksLikeBookPath(v)
    return type(v) == "string" and v:sub(1, 1) == "/" and v:match("%.[%w]+$") ~= nil
end

-- Extract book paths from a list: { "/a.epub", ... } or { {file=}, {path=} }
local function pathsFromList(t)
    local out = {}
    if type(t) ~= "table" then return out end
    local function add(v)
        if looksLikeBookPath(v) then
            table.insert(out, v)
        elseif type(v) == "table" then
            local p = v.file or v.path or v.filepath
            if looksLikeBookPath(p) then table.insert(out, p) end
        end
    end
    if #t > 0 then
        for _, v in ipairs(t) do add(v) end
    else
        -- map { [file] = {order=} } or { [file] = true }
        local items = {}
        for k, v in pairs(t) do
            if looksLikeBookPath(k) then
                table.insert(items, { file = k, order = type(v) == "table" and tonumber(v.order) or math.huge })
            end
        end
        table.sort(items, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.file < b.file
        end)
        for _, it in ipairs(items) do table.insert(out, it.file) end
    end
    return out
end

-- Search recursively (limited depth) for a list under a "tbr" key.
local function searchTbr(t, depth, under_hint)
    if type(t) ~= "table" or depth > 5 then return nil end
    if under_hint then
        local paths = pathsFromList(t)
        if #paths > 0 then return paths end
    end
    for k, v in pairs(t) do
        if type(v) == "table" then
            local found = searchTbr(v, depth + 1, under_hint or keyLooksTbr(k))
            if found then return found end
        end
    end
    return nil
end

local function fromSimpleUISettings()
    -- 1) keys "simpleui…" in settings.reader.lua
    if G_reader_settings and type(G_reader_settings.data) == "table" then
        for k, v in pairs(G_reader_settings.data) do
            if tostring(k):lower():find("simpleui", 1, true) then
                local found
                if type(v) == "table" then
                    found = searchTbr(v, 0, keyLooksTbr(k))
                end
                if found and #found > 0 then return found, "SimpleUI (" .. tostring(k) .. ")" end
            end
        end
    end
    -- 2) files settings/simpleui*.lua
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok then return nil end
    local dir = DataStorage:getSettingsDir()
    local ok2, iter, obj = pcall(lfs.dir, dir)
    if not ok2 then return nil end
    for entry in iter, obj do
        local e = entry:lower()
        if e:find("simpleui", 1, true) and e:match("%.lua$") then
            local okl, LuaSettings = pcall(require, "luasettings")
            if okl then
                local oks, st = pcall(LuaSettings.open, LuaSettings, dir .. "/" .. entry)
                if oks and st and type(st.data) == "table" then
                    local found = searchTbr(st.data, 0, false)
                    if found and #found > 0 then return found, "SimpleUI (" .. entry .. ")" end
                end
            end
        end
    end
    return nil
end

--- Names of all KOReader collections.
function TbrList.collectionNames()
    local names = {}
    local ok, ReadCollection = pcall(require, "readcollection")
    if ok and type(ReadCollection) == "table" and type(ReadCollection.coll) == "table" then
        for name in pairs(ReadCollection.coll) do table.insert(names, name) end
    end
    table.sort(names)
    return names
end

local function collectionFiles(name)
    local ok, ReadCollection = pcall(require, "readcollection")
    if not ok or type(ReadCollection) ~= "table" then return nil end
    if type(ReadCollection.coll) == "table" then
        local coll = ReadCollection.coll[name]
        if type(coll) == "table" then return pathsFromList(coll) end
    elseif name == "favorites" and ReadCollection.prepareList then
        local ok2, list = pcall(ReadCollection.prepareList, ReadCollection, "favorites")
        if ok2 then return pathsFromList(list) end
    end
    return nil
end

--[[--
Returns (file_list, source_description) or ({}, nil).
@param chosen_collection name of the collection chosen in the menu (or nil = automatic)
]]
function TbrList.get(chosen_collection)
    if chosen_collection then
        local files = collectionFiles(chosen_collection)
        if files then return files, "Coleção: " .. chosen_collection end
    end
    local ok, files, label = pcall(fromSimpleUISettings)
    if ok and files and #files > 0 then return files, label end
    if not ok then logger.warn("Repouso: erro lendo SimpleUI:", files) end
    for _, name in ipairs(TbrList.collectionNames()) do
        if isCollectionName(name) then
            local f = collectionFiles(name)
            if f and #f > 0 then return f, "Coleção: " .. name end
        end
    end
    return {}, nil
end

TbrList._normalize = normalize
TbrList._isCollectionName = isCollectionName

return TbrList
