--[[--
Lista "Quero ler" (To Be Read) para as próximas leituras.

Ordem de busca:
  1. Coleção escolhida no menu do Repouso (se houver)
  2. Configurações do SimpleUI: qualquer lista de livros guardada sob uma
     chave do tipo "tbr", "to_be_read", "toberead", "want_to_read",
     "quero_ler"… no G_reader_settings (chaves "simpleui…") ou nos arquivos
     settings/simpleui*.lua
  3. Coleção do KOReader com nome tipo "To Be Read", "TBR", "Quero ler",
     "Para ler", "A ler", "Want to read"

A ordem da lista é preservada: o primeiro livro da lista é a próxima leitura.
]]

local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local TbrList = {}

-- nomes de coleção reconhecidos (comparados sem acento/maiúsculas/espaços)
local COLLECTION_NAMES = {
    "toberead", "tbr", "queroler", "paraler", "aler", "wanttoread",
    "proximasleituras", "proximasleituras", "fila", "queue", "readinglist",
    "listadeleitura",
}

-- pedaços de chave que indicam uma lista "quero ler" nas configs do SimpleUI
local KEY_HINTS = { "tbr", "toberead", "to_be_read", "wanttoread", "want_to_read",
                    "queroler", "quero_ler", "readinglist", "reading_list" }

-- lower() não mexe nas maiúsculas acentuadas (UTF-8), então elas entram no mapa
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

-- Extrai caminhos de livros de uma lista: { "/a.epub", ... } ou { {file=}, {path=} }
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
        -- mapa { [arquivo] = {order=} } ou { [arquivo] = true }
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

-- Procura recursivamente (profundidade limitada) uma lista sob chave "tbr".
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
    -- 1) chaves "simpleui…" no settings.reader.lua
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
    -- 2) arquivos settings/simpleui*.lua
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

--- Nomes de todas as coleções do KOReader.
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
Devolve (lista_de_arquivos, descrição_da_fonte) ou ({}, nil).
@param chosen_collection nome da coleção escolhida no menu (ou nil = automático)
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
