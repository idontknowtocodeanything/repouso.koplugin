--[[--
7.26: the recipes stored on the Kindle.

Each recipe is a Markdown file in koreader/repouso/receitas, outside the notes and
the vault: it does not sync, is not in search or in Recents. Links that have not
yet become a recipe (or that the site refused) stay in the `recipes_inbox` setting,
handled by repouso_recipe_inbox.lua; the text of a page without a recipe, in
receitas/.texto. Deleting moves the file to receitas/.apagadas, only until the next one.

The separate process only writes new recipes (Recipes.save); the settings, only KOReader.
]]
local lfs = require("libs/libkoreader-lfs")
local Parse = require("repouso_recipe_parse")
local Safe = require("repouso_safe")

local Recipes = {
    MAX = 30,                -- stored recipes
    MAX_FILE = 128 * 1024,   -- a larger file is not a recipe
    HEAD = 4096,             -- what the list reads from each file (the address has up to 2000)
    PROGRESS_SECS = 12 * 3600, PROGRESS_MAX = 5,
    STATE = "recipes_inbox", PROGRESS = "recipe_progress",
}

local function main() return package.loaded["repouso_main"] end

function Recipes.dir()
    local D = main()
    local base = D and D.icsDir and D:icsDir() or (require("datastorage"):getDataDir() .. "/repouso")
    return base .. "/receitas"
end

function Recipes.get_setting(k) local D = main(); return D and D:getSetting(k) end
local function set(k, v) local D = main(); if D then D:setSoft(k, v) end end

local function read(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or Recipes.MAX_FILE)
    f:close()
    return s
end

local function mkdir(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local up = path:match("^(.+)/[^/]+$")
    if up and lfs.attributes(up, "mode") ~= "directory" then mkdir(up) end
    lfs.mkdir(path)
    return lfs.attributes(path, "mode") == "directory"
end

--- Writes whole or not at all: a file alongside, on storage, and only then the name.
function Recipes.write(path, data)
    local dir = path:match("^(.*)/[^/]*$")
    if not mkdir(dir) then return false end
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data) and Safe.syncFile(f)
    if not f:close() then ok = false end -- with a full disk, it is close that fails
    if not ok or not os.rename(tmp, path) then os.remove(tmp); return false end
    pcall(Safe.syncDirs, { [dir] = true })
    return true
end

local function validId(id)
    return type(id) == "string" and id ~= "" and not id:find("[/%z]") and id:sub(1, 1) ~= "."
end
local function pathOf(id) return Recipes.dir() .. "/" .. id .. ".md" end

local function hex(s) return (s:gsub("[^%w%-]", function(c) return string.format("_%02X", c:byte()) end)) end
--- The page text of a link that did not become a recipe.
function Recipes.rawPath(name) return Recipes.dir() .. "/.texto/" .. hex(name) .. ".txt" end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------
local memo = {} -- file -> what the list shows, while it does not change

local function stamp(s)
    local y, m, d, h, mi, se = tostring(s or ""):match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):?(%d*)$")
    return y and os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(h),
        min = tonumber(mi), sec = tonumber(se) or 0 } or nil
end

local function info(id, path, a)
    local m = memo[path]
    if m and m.mod == a.modification and m.size == a.size then return m end
    local text = (read(path, Recipes.HEAD) or ""):gsub("\r\n", "\n")
    local fm, at = Parse.front(text)
    local title = ("\n" .. text:sub(at)):match("\n#%s+([^\n]+)")
    m = { id = id, title = title and Parse.cut(title, 120) or id, time_min = tonumber(fm.minutos), state = "ok",
        site = fm.site or Parse.site(fm.fonte), url = fm.fonte, added = stamp(fm.guardada) or a.modification,
        inbox = fm.caixa, mod = a.modification, size = a.size }
    memo[path] = m
    return m
end

--- The stored files (without the links): { info... }.
function Recipes.files()
    local dir, out = Recipes.dir(), {}
    local ok, iter, st = pcall(lfs.dir, dir)
    if not ok then return out end
    for f in iter, st do
        local id = f:match("^([^%.].*)%.[mM][dD]$")
        local a = id and lfs.attributes(dir .. "/" .. f)
        if a and a.mode == "file" and f:sub(-3) == ".md" and a.size <= Recipes.MAX_FILE then
            out[#out + 1] = info(id, dir .. "/" .. f, a)
        end
    end
    return out
end

--- Inbox state: { on, last, crash, entries = { [file] = … }, drop = { [file] = … } }.
function Recipes.inbox()
    local s = Recipes.get_setting(Recipes.STATE)
    s = type(s) == "table" and s or {}
    s.entries = type(s.entries) == "table" and s.entries or {}
    s.drop = type(s.drop) == "table" and s.drop or {}
    return s
end
function Recipes.setInbox(s) set(Recipes.STATE, s) end

local function pending(name, e)
    return { id = "@" .. name, title = e.title or Parse.site(e.url) or name, state = e.reason and "failed" or "link",
        site = Parse.site(e.url), url = e.url, added = e.at or 0, reason = e.reason, tries = e.tries or 0 }
end

--- order: "name" or "recent" (the default).
function Recipes.list(order)
    local out = {}
    for _, m in ipairs(Recipes.files()) do
        out[#out + 1] = { id = m.id, title = m.title, time_min = m.time_min, state = "ok", site = m.site, url = m.url,
            added = m.added }
    end
    for name, e in pairs(Recipes.inbox().entries) do out[#out + 1] = pending(name, e) end
    local key = {}
    for _, it in ipairs(out) do key[it] = Parse.fold(it.title) end
    table.sort(out, function(a, b)
        if order ~= "name" and a.added ~= b.added then return a.added > b.added end
        if key[a] ~= key[b] then return key[a] < key[b] end
        return a.id < b.id
    end)
    return out
end

--- A whole recipe; or nil and the reason.
function Recipes.get(id)
    if not validId(id) then return nil, "nao_existe" end
    if id:sub(1, 1) == "@" then
        local e = Recipes.inbox().entries[id:sub(2)]
        if not e then return nil, "nao_existe" end
        local r = pending(id:sub(2), e)
        r.ingredients, r.steps = {}, {}
        r.raw = e.raw and read(Recipes.rawPath(id:sub(2))) or nil
        return r
    end
    local text = read(pathOf(id), Recipes.MAX_FILE + 1)
    if not text then return nil, "nao_existe" end
    if #text > Recipes.MAX_FILE then return nil, "grande" end
    local _, fm = nil, Parse.front((text:gsub("\r\n?", "\n")))
    local r = Parse.text(text, fm.tipo == "receita")
    r.id, r.title, r.site, r.state = id, r.title or id, r.site or Parse.site(r.url), "ok"
    return r
end

---------------------------------------------------------------------------
-- Save, delete and undo
---------------------------------------------------------------------------
local function fileName(title)
    local s = tostring(title or ""):gsub('[%c/\\:%*%?"<>|#%^%[%]]', " "):gsub("%s+", " ")
    return (Parse.cut(s:gsub("^[%s%.@]+", ""), 80):gsub("[%s%.]+$", ""))
end

--- Saves a new recipe. Only returns the id after rereading the file from storage.
function Recipes.save(r, extra)
    if #Recipes.files() >= Recipes.MAX then return nil, "cheio" end
    local base = fileName(r.title)
    if base == "" then base = "Receita" end
    local id, n = base, 1
    while lfs.attributes(pathOf(id), "mode") do n = n + 1; id = base .. " (" .. n .. ")" end
    local data = Parse.markdown(r, extra)
    if #data > Recipes.MAX_FILE then return nil, "grande" end
    if not Recipes.write(pathOf(id), data) or read(pathOf(id), #data + 1) ~= data then return nil, "gravar" end
    return id
end

--- Cleans up what a crash left half-done (with no write in progress).
function Recipes.sweep()
    for _, dir in ipairs({ Recipes.dir(), Recipes.dir() .. "/.texto" }) do
        local ok, iter, st = pcall(lfs.dir, dir)
        local old = {}
        if ok then for f in iter, st do if f:match("%.tmp$") then old[#old + 1] = dir .. "/" .. f end end end
        for _, p in ipairs(old) do os.remove(p) end
    end
end

local function trash() return Recipes.dir() .. "/.apagadas" end

--- Deletes. Returns true and what Recipes.restore needs to undo. The copy
--- stays until the next deletion. A link also leaves the inbox, next time.
function Recipes.delete(id)
    if not validId(id) then return false end
    local s = Recipes.inbox()
    local token = { id = id, progress = Recipes.progress(id) }
    if id:sub(1, 1) == "@" then
        local name = id:sub(2)
        token.entry = s.entries[name]
        if not token.entry then return false end
        s.entries[name] = nil
        if not token.entry.phone then s.drop[name] = { sig = token.entry.sig, at = os.time() } end
    else
        local path = pathOf(id)
        local a = lfs.attributes(path)
        if not a then return false end
        local name = info(id, path, a).inbox
        mkdir(trash())
        local ok, iter, st = pcall(lfs.dir, trash())
        local old = {}
        if ok then for f in iter, st do if f:sub(1, 1) ~= "." then old[#old + 1] = f end end end
        for _, f in ipairs(old) do os.remove(trash() .. "/" .. f) end
        if not os.rename(path, trash() .. "/" .. id .. ".md") then return false end
        memo[path] = nil
        -- its link may have stayed on the server (network dropped): does not return as new
        if name then
            token.drop = name:match("^[^|]*")
            s.drop[token.drop] = { sig = name:match("|(.*)$"), at = os.time() }
        end
    end
    Recipes.setInbox(s)
    Recipes.setProgress(id, nil)
    return true, token
end

--- Undoes the last deletion.
function Recipes.restore(token)
    if type(token) ~= "table" or not validId(token.id) then return false end
    local s, id = Recipes.inbox(), token.id
    if token.entry then
        token.entry.keep = true -- the file may already have left the server
        s.entries[id:sub(2)], s.drop[id:sub(2)] = token.entry, nil
    else
        local to, n = id, 1
        while lfs.attributes(pathOf(to), "mode") do n = n + 1; to = id .. " (" .. n .. ")" end
        if not os.rename(trash() .. "/" .. id .. ".md", pathOf(to)) then return false end
        id = to
        if token.drop then s.drop[token.drop] = nil end
    end
    Recipes.setInbox(s)
    if token.progress then Recipes.setProgress(id, token.progress) end
    return true, id
end

---------------------------------------------------------------------------
-- Where the person is in each recipe (never in the file)
---------------------------------------------------------------------------
local function fileMod(id) return validId(id) and lfs.attributes(pathOf(id), "modification") or nil end

--- { step, checks }, or nil: never opened, finished, over 12 hours old or the file changed.
function Recipes.progress(id)
    local all = Recipes.get_setting(Recipes.PROGRESS)
    local p = type(all) == "table" and all[id]
    if type(p) ~= "table" then return nil end
    local age = os.time() - (tonumber(p.at) or 0)
    if age < -60 or age > Recipes.PROGRESS_SECS or p.mod ~= fileMod(id) then return nil end
    return { step = p.step, checks = p.checks or {}, at = p.at }
end

--- `p` = nil deletes. Goes through the deferred write: nothing to storage on each tap.
function Recipes.setProgress(id, p)
    local old, list = Recipes.get_setting(Recipes.PROGRESS), {}
    if type(old) ~= "table" and not p then return end
    local now = os.time()
    for k, v in pairs(type(old) == "table" and old or {}) do
        if k ~= id and type(v) == "table" and now - (tonumber(v.at) or 0) <= Recipes.PROGRESS_SECS then
            list[#list + 1] = { k, v }
        end
    end
    table.sort(list, function(a, b) return a[2].at > b[2].at end)
    local out = {}
    for i = 1, math.min(#list, Recipes.PROGRESS_MAX - (p and 1 or 0)) do out[list[i][1]] = list[i][2] end
    if p then out[id] = { step = p.step, checks = p.checks, at = now, mod = fileMod(id) } end
    set(Recipes.PROGRESS, next(out) and out or nil)
end

return Recipes
