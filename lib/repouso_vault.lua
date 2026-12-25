--[[--
6.6: the Obsidian vault synced over WebDAV (e.g. Koofr).

The Kindle keeps a copy of the vault in a folder (the "Cofre do Obsidian" one) and
keeps it equal to the server folder, both ways:

- what changed on the server (from the computer or phone) comes down to the Kindle;
- what changed on the Kindle (news saved by Repouso, Tomedown notes)
  goes up to the server;
- changed on both sides since last time: both versions stay (the Kindle one
  becomes "nome (Kindle).md") — nothing is lost;
- deleted on the server and untouched on the Kindle: removed from the Kindle too; deleted on the
  Kindle outside Repouso: comes back from the server (deleting via Repouso queues it, removes it there).

Only Markdown files (.md) and the daily notes settings
(.obsidian/daily-notes.json) and TaskNotes settings (.obsidian/plugins/tasknotes/
data.json, 7.0.3); hidden folders (.trash, .git…) are left out.
6.6.1: a vault folder or a single note can be synced (`c.only`, the
note name inside `c.folder`): notes written on the Kindle (the panel's
Notes page) go up, and what changed in Obsidian comes down.
The server comes from KOReader's Cloud storage (user and password stay
there, never in Repouso's settings). Runs in the separate update
process, never on the lock.
]]
local lfs = require("libs/libkoreader-lfs")
local Safe = require("repouso_safe")
local T = require("repouso_i18n").T

local Vault = {
    MAX_FILES = 3000,          -- files in the vault (above this it stops and warns)
    MAX_DIRS = 400,            -- folders walked on the server
    MAX_FILE = 2 * 1024 * 1024, -- larger files are left out
    TIMEOUT = { 8, 30 },
    CONFIG = ".obsidian/daily-notes.json",
    -- 7.0.3: the TaskNotes settings (tasks folder, fields, statuses)
    CONFIGS = { [".obsidian/daily-notes.json"] = true, [".obsidian/plugins/tasknotes/data.json"] = true },
    BUDGET = 240,              -- seconds per run (the rest is left for the next)
    SAVE_EVERY = 25,           -- save the manifest every N files downloaded/uploaded
}

local function dirOf(path) return path:match("^(.*)/[^/]*$") or "." end

local function trim(s) return (tostring(s or ""):gsub("^/+", ""):gsub("/+$", "")) end

local function urlDecode(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function encodePath(p)
    return (tostring(p or ""):gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end))
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
local function xmlUnescape(s)
    return (s:gsub("&(#?)(%w+);", function(num, name)
        if num == "#" then
            local n = tonumber(name) or tonumber(name:match("^x(%x+)$") or "", 16)
            return (n and n < 128) and string.char(n) or nil
        end
        return ENTITIES[name]
    end))
end

--- URL of a relative path inside the vault folder on the server.
function Vault.url(address, folder, rel, is_dir)
    local base = tostring(address or ""):gsub("/+$", "")
    local parts = {}
    for _, p in ipairs({ trim(folder), trim(rel) }) do
        if p ~= "" then parts[#parts + 1] = encodePath(p) end
    end
    local u = base .. "/" .. table.concat(parts, "/")
    if is_dir and not u:match("/$") then u = u .. "/" end
    return u
end

--- Does it go into the copy? (.md outside hidden folders, or the daily notes settings)
function Vault.wanted(rel)
    if Vault.CONFIGS[rel] then return true end
    if not rel:lower():match("%.md$") then return false end
    -- the Kindle storage (FAT32) does not accept these characters in names
    if rel:find('[%c:%*%?"<>|\\]') then return false end -- (7.31: a \0 would cut off the extension)
    for part in rel:gmatch("[^/]+") do
        if part:sub(1, 1) == "." then return false end
    end
    return true
end

--- Folder worth walking (rel without slashes; "" = the vault root).
local function wantedDir(rel)
    if rel == ".obsidian" or rel == ".obsidian/plugins" or rel == ".obsidian/plugins/tasknotes" then return true end
    for part in rel:gmatch("[^/]+") do
        if part:sub(1, 1) == "." then return false end
    end
    return true
end

local PROPFIND_BODY = '<?xml version="1.0" encoding="utf-8"?>'
    .. '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontenttype/><d:getetag/>'
    .. '<d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>'

--- 7.0.6: is the response for a folder? Koofr (and other Go servers)
--- write `<D:collection xmlns:D="DAV:"/>`, with an attribute, which the old
--- search did not catch: folders became "files that are not notes" and the
--- sync never entered them (not even the TaskNotes one).
function Vault.isCollection(item, href)
    item = tostring(item or "")
    local rt = item:match("<[%w:]*resourcetype[^>]*>(.-)</[%w:]*resourcetype>")
    if rt and rt:find("<[%w:]*collection[%s/>]") then return true end
    if not rt and item:find("<[%w:]*collection[%s/>]") then return true end
    local ct = item:match("<[%w:]*getcontenttype[^>]*>%s*(.-)%s*</[%w:]*getcontenttype>")
    if ct and ct:lower():find("directory", 1, true) then return true end
    -- a file never has a trailing slash in its address; a folder usually does
    if tostring(href or ""):match("/%s*$") then return true end
    return false
end

--- PROPFIND response → list of { path (decoded, no slashes at the
--- ends), dir, etag, mod, size }.
function Vault.parsePropfind(xml)
    local out = {}
    for item in require("repouso_http").blocks(xml, "<[%w:]*response[%s>]", "</[%w:]*response>") do
        local href = item:match("<[%w:]*href[^>]*>%s*(.-)%s*</[%w:]*href>")
        if href then
            href = urlDecode(xmlUnescape(href))
            local path = trim(href:match("^%a+://[^/]*(.*)$") or href)
            local dir = Vault.isCollection(item, href)
            local function prop(name)
                local v = item:match("<[%w:]*" .. name .. "[^>]*>%s*(.-)%s*</[%w:]*" .. name .. ">")
                return v and v ~= "" and xmlUnescape(v) or nil
            end
            out[#out + 1] = { path = path, dir = dir and true or false, etag = prop("getetag"),
                mod = prop("getlastmodified"), size = tonumber(prop("getcontentlength")) }
        end
    end
    return out
end

--- Signature of a version on the server (ETag; without it, date + size).
function Vault.sig(e)
    if type(e) ~= "table" then return nil end
    if e.etag then return (tostring(e.etag):gsub('^W/', ''):gsub('"', '')) end
    return tostring(e.mod or "") .. "|" .. tostring(e.size or "")
end

local function authHeaders(user, pass, extra)
    local h = {}
    for k, v in pairs(extra or {}) do h[k] = v end
    if user and user ~= "" then
        h.Authorization = require("repouso_http").basicAuth(user, pass).Authorization
    end
    return h
end

local function httpError(what, err, code)
    if code == 401 or code == 403 then return "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
    if code == 404 then return what .. ": não encontrado no servidor" end
    return what .. ": " .. tostring(err)
end

--- 7.0.3: with a single note, the folders that come along (`c.extra`: the
--- TaskNotes tasks folder and its settings). Is the path in them?
local function inExtra(c, rel)
    for _, p in ipairs(c.extra or {}) do
        p = trim(p)
        if p ~= "" and rel:sub(1, #p + 1) == p .. "/" then return true end
    end
    return false
end
--- Does the folder lead to one of them (or is it inside one)?
local function towardExtra(c, rel)
    for _, p in ipairs(c.extra or {}) do
        p = trim(p)
        if p ~= "" and (p == rel or p:sub(1, #rel + 1) == rel .. "/" or rel:sub(1, #p + 1) == p .. "/") then
            return true
        end
    end
    return false
end
Vault.inExtra = inExtra

local function mkdirs(path)
    local acc = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
    end
end

--- Write `data` to `path` (temporary file and swap: never left half done).
--- 7.19: the file goes to storage before the rename; the folder, the caller
--- requests afterwards (Safe.syncDirs). `loose`: may be lost in a power cut.
local function writeFile(path, data, loose)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    if ok and not loose and Safe.syncFile then ok = Safe.syncFile(f) end
    local okc = f:close() -- with a full disk, it is the close that fails
    if not ok or not okc then os.remove(tmp); return false end
    -- the rename replaces at once. 7.31: if refused, the previous file stays
    if os.rename(tmp, path) then return true end
    os.remove(tmp)
    return false
end

--- 7.5: GET with a second, more patient attempt when the connection drops
--- midway ("wantread", timeout): HTTP errors (404, 401…) are not retried.
Vault.RETRY_TIMEOUT = { 15, 90 }
function Vault.getRetry(c, rel, http, timeout)
    local url = Vault.url(c.address, c.folder, rel)
    local body, err, code =
        http.request(url, { headers = authHeaders(c.user, c.pass), timeout = timeout or Vault.TIMEOUT })
    if body or code then return body, err, code end
    local left = c.deadline and (c.deadline - os.time()) or 999
    if left < 10 then return body, err, code end
    return http.request(url, { headers = authHeaders(c.user, c.pass),
        timeout = { Vault.RETRY_TIMEOUT[1], math.min(Vault.RETRY_TIMEOUT[2], left) } })
end

--- 7.5: servers that refused "Depth: infinity" in this session.
Vault._no_infinity = {}
Vault.LIST_CACHE_SECS = 15 * 60

--- 7.5: listing in parts. When time runs out midway, the folders already
--- listed are kept (for 15 min) and the next round continues from there.
local function loadListCache(path, key, now)
    if not path then return nil end
    local ok, t = pcall(dofile, path)
    if not ok or type(t) ~= "table" or t.key ~= key or type(t.dirs) ~= "table" then return nil end
    if not tonumber(t.at) or now - t.at > Vault.LIST_CACHE_SECS or t.at > now + 60 then return nil end
    return t
end

local function saveListCache(path, key, at, dirs)
    if not path then return end
    local out = { "return {key=" .. string.format("%q", key) .. ",at=" .. math.floor(at) .. ",dirs={" }
    for rel_dir, list in pairs(dirs) do
        out[#out + 1] = "[" .. string.format("%q", rel_dir) .. "]={"
        for _, e in ipairs(list) do
            out[#out + 1] = string.format("{path=%q,dir=%s,etag=%s,mod=%s,size=%s},", e.path, tostring(e.dir == true),
                e.etag and string.format("%q", e.etag) or "nil", e.mod and string.format("%q", e.mod) or "nil",
                tonumber(e.size) and tostring(math.floor(e.size)) or "nil")
        end
        out[#out + 1] = "},"
    end
    out[#out + 1] = "}}\n"
    writeFile(path, table.concat(out, "\n"), true)
end

local NOT_DAV = "o servidor não respondeu como WebDAV"

--- List the vault on the server. Returns { [rel] = { sig, size } } or nil, error.
--- 7.5: first tries the whole vault in one query ("Depth: infinity");
--- if the server refuses (or returns only one level), goes folder by folder
--- (Depth 1). Time out midway: keeps what was listed and continues in the
--- next round (nothing unlisted is treated as deleted: without the
--- full list the sync does not proceed).
function Vault.listRemote(c, http)
    local files, n_files = {}, 0
    local base_path = trim((Vault.url(c.address, c.folder, "", true)):match("^%a+://[^/]*(.*)$") or "")
    base_path = trim(urlDecode(base_path))
    local only = c.only and trim(c.only) or nil
    -- 7.0.4: the note may be in a vault subfolder ("Diário/Kindle.md")
    local only_dir = only and only:match("^(.*)/[^/]*$") or nil
    local function towardOnly(rel)
        return only_dir ~= nil and (only_dir == rel or only_dir:sub(1, #rel + 1) == rel .. "/")
    end
    local now = os.time()
    local cache_path = c.list_cache or (c.manifest and (c.manifest .. ".lista"))
    local cache_key = tostring(c.address) .. "|" .. trim(c.folder) .. "|" .. tostring(only or "")
        .. "|" .. table.concat(c.extra or {}, ";")
    local cache = loadListCache(cache_path, cache_key, now)
    local done_dirs = cache and cache.dirs or {}
    local cache_at = cache and cache.at or now
    local queue, seen, n_dirs = { "" }, { [""] = true }, 0
    local function relOf(path)
        if base_path == "" then return path end
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
        return nil
    end
    local function parentOf(rel) return rel:match("^(.*)/[^/]*$") or "" end
    -- a response entry: folder (queued) or file (into the list)
    local function consider(e, rel)
        if not rel or rel == "" or not seen[parentOf(rel)] then return nil end
        if only then
            -- a single note: no subfolders, no other notes
            -- (7.0.3: only the TaskNotes folders, if any)
            if e.dir then
                if not seen[rel] and (towardExtra(c, rel) or towardOnly(rel)) then
                    seen[rel] = true
                    return "dir"
                end
            elseif (rel == only) or (inExtra(c, rel) and Vault.wanted(rel)) then
                n_files = n_files + 1
                if n_files > Vault.MAX_FILES then return "full" end
                files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true } or { sig = Vault.sig(e), size = e.size }
            end
        elseif e.dir then
            if not seen[rel] and wantedDir(rel) then
                seen[rel] = true
                return "dir"
            end
        elseif Vault.wanted(rel) then
            n_files = n_files + 1
            if n_files > Vault.MAX_FILES then return "full" end
            -- too large: left out, but counts as existing (does not delete the copy)
            files[rel] = (e.size or 0) > Vault.MAX_FILE and { skip = true } or { sig = Vault.sig(e), size = e.size }
        end
        return nil
    end
    local full_err = function() return nil, "arquivos demais no cofre (mais de " .. Vault.MAX_FILES .. ")" end
    -- 1) the whole vault in one query (no cache in progress)
    -- (a single note: follow the path to it, without asking for the whole vault)
    if
        not cache
        and not only
        and not Vault._no_infinity[tostring(c.address)]
        and not (c.deadline and now > c.deadline)
    then
        local left = c.deadline and math.max(10, c.deadline - now) or 120
        local text, _, code = http.request(Vault.url(c.address, c.folder, "", true), {
            method = "PROPFIND",
            accept = "application/xml",
            headers = authHeaders(
                c.user,
                c.pass,
                { Depth = "infinity", ["Content-Type"] = "application/xml; charset=utf-8" }
            ),
            body = PROPFIND_BODY,
            timeout = { Vault.TIMEOUT[1], math.min(120, left) },
        })
        if code == 401 then return nil, httpError("pasta do cofre", nil, code) end
        if not text then
            -- refused (403, 400, 501…) or too slow: folder by folder
            Vault._no_infinity[tostring(c.address)] = true
        else
            local entries = Vault.parsePropfind(text)
            -- parents before children
            for _, e in ipairs(entries) do e.rel = relOf(e.path) end
            table.sort(entries, function(x, y)
                local dx, dy = select(2, (x.rel or ""):gsub("/", "")), select(2, (y.rel or ""):gsub("/", ""))
                if dx ~= dy then return dx < dy end
                return (x.rel or "") < (y.rel or "")
            end)
            local has_child = {}
            local root_seen = false
            for _, e in ipairs(entries) do
                if e.rel == "" then root_seen = true
                elseif e.rel then has_child[parentOf(e.rel)] = true end
            end
            if root_seen then
                n_dirs = 1
                queue = {}
                local dirs = {}
                for _, e in ipairs(entries) do
                    local r = consider(e, e.rel)
                    if r == "full" then return full_err() end
                    if r == "dir" then dirs[#dirs + 1] = e.rel end
                end
                -- folder with nothing inside in the response: empty, or the server only
                -- returned one level; these are requested one by one (Depth 1)
                for _, d in ipairs(dirs) do
                    if not has_child[d] then queue[#queue + 1] = d end
                end
            end
        end
    end
    -- 2) folder by folder
    local partial = false
    while #queue > 0 do
        local rel_dir = table.remove(queue, 1)
        n_dirs = n_dirs + 1
        if n_dirs > Vault.MAX_DIRS then return nil, "pastas demais no cofre (mais de " .. Vault.MAX_DIRS .. ")" end
        local entries = done_dirs[rel_dir]
        if not entries then
            -- 7.3: total deadline (sync outside the separate process)
            if c.deadline and os.time() > c.deadline then partial = true; break end
            local url = Vault.url(c.address, c.folder, rel_dir, true)
            local text, err, code = http.request(url, {
                method = "PROPFIND",
                accept = "application/xml",
                headers = authHeaders(
                    c.user,
                    c.pass,
                    { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
                ),
                body = PROPFIND_BODY,
                timeout = Vault.TIMEOUT,
            })
            if not text then
                if next(done_dirs) then saveListCache(cache_path, cache_key, cache_at, done_dirs) end
                return nil, httpError(rel_dir == "" and "pasta do cofre" or rel_dir, err, code)
            end
            entries = Vault.parsePropfind(text)
            -- the list always includes the folder itself; with nothing from this address, it is not
            -- the vault (a public Wi-Fi login page, a redirect):
            -- stop, so it does not look like the vault was deleted
            local ours = false
            for _, e in ipairs(entries) do ours = ours or relOf(e.path) ~= nil end
            if not ours then return nil, NOT_DAV end
            done_dirs[rel_dir] = entries
        end
        for _, e in ipairs(entries) do
            local rel = relOf(e.path)
            if rel and rel ~= rel_dir then
                local r = consider(e, rel)
                if r == "full" then return full_err() end
                if r == "dir" then queue[#queue + 1] = rel end
            end
        end
    end
    if partial then
        local listed = 0
        for _ in pairs(done_dirs) do listed = listed + 1 end
        saveListCache(cache_path, cache_key, cache_at, done_dirs)
        if listed == 0 then return nil, "tempo esgotado ao listar o cofre" end
        return nil,
            string.format(
                "tempo esgotado ao listar o cofre (%d pastas listadas; continua daí na próxima sincronização)",
                listed
            )
    end
    if cache_path then os.remove(cache_path) end
    return files
end

--- The files of the copy on the Kindle: { [rel] = { mtime, size } }.
function Vault.listLocal(dir)
    local files, n = {}, 0
    local full = false -- 7.3: over the limit: stop the whole walk (before, only the folder)
    local function walk(abs, rel)
        local ok, iter, state = pcall(lfs.dir, abs)
        if not ok then return end
        for name in iter, state do
            if full then return end
            if name ~= "." and name ~= ".." then
                local r = rel == "" and name or (rel .. "/" .. name)
                local a = abs .. "/" .. name
                local attr = lfs.attributes(a)
                if attr and attr.mode == "directory" then
                    if wantedDir(r) then walk(a, r) end
                elseif attr and attr.mode == "file" and Vault.wanted(r) and (attr.size or 0) <= Vault.MAX_FILE then
                    n = n + 1
                    if n > Vault.MAX_FILES then full = true; return end
                    files[r] = { mtime = attr.modification, size = attr.size }
                end
            end
        end
    end
    walk(dir, "")
    return files, full
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

--- Manifest of the last sync: { files = { [rel] = { sig, lmtime, lsize } } }.
function Vault.loadManifest(path)
    local ok, t = pcall(dofile, path)
    if not (ok and type(t) == "table" and type(t.files) == "table") then return { files = {} } end
    local files = {} -- 7.31: a damaged line counts as a new note: compare, don't delete
    for rel, e in pairs(t.files) do
        if type(rel) == "string" and type(e) == "table" then
            files[rel] = { sig = tostring(e.sig or ""), lmtime = tonumber(e.lmtime) or 0, lsize = tonumber(e.lsize) or 0 }
        end
    end
    return { key = t.key, gone = tonumber(t.gone), files = files }
end

function Vault.saveManifest(path, m)
    local rows = {}
    for rel, e in pairs(m.files or {}) do
        rows[#rows + 1] = string.format("[%q]={sig=%q,lmtime=%d,lsize=%d},", rel, tostring(e.sig or ""),
            tonumber(e.lmtime) or 0, tonumber(e.lsize) or 0)
    end
    table.sort(rows)
    local gone = tonumber(m.gone) and string.format(",gone=%d", m.gone) or "" -- 7.24: gone from the server
    local ok = writeFile(path, "return {key=" .. string.format("%q", tostring(m.key or "")) .. gone .. ",files={\n"
        .. table.concat(rows, "\n") .. "\n}}\n")
    pcall(Safe.syncDirs, { [dirOf(path)] = true })
    return ok
end

--- 7.19: when the Kindle booted (seconds), or 0 without that information.
function Vault.bootTime()
    return tonumber((readAll("/proc/stat") or ""):match("btime (%d+)")) or 0
end

--- 7.19: a text damaged by a power cut: empty or with a run of
--- zeros (a real note has none).
function Vault.isDamaged(text) return text == "" or text:find("\0\0\0\0", 1, true) ~= nil end

--- "pasta/nota.md" → "pasta/nota (Kindle).md" (without repeating an existing name).
function Vault.conflictName(rel, exists)
    local stem, ext = rel:match("^(.*[^/])(%.[%w]+)$")
    if not stem then stem, ext = rel, ".md" end
    local name = stem .. " (Kindle)" .. ext
    local i = 2
    while exists and exists(name) do
        name = string.format("%s (Kindle %d)%s", stem, i, ext)
        i = i + 1
    end
    return name
end

-- the Kindle's lists for the server (deleted, renamed) and the images of handwritten sheets
require("repouso_vaultqueue")(Vault, { writeFile = writeFile, readAll = readAll, trim = trim, httpError = httpError,
    authHeaders = authHeaders })

--- 7.0.4: the vault root on the server: the folder with ".obsidian", the chosen
--- one or one above it (up to 6 levels). Returns the root ("/Obsidian/Cofre") and the
--- path of the chosen folder inside it ("Diário" or ""), or nil.
function Vault.findRoot(c, http)
    local folder = trim(c.folder)
    local inner = ""
    for _ = 1, 6 do
        local text = http.request(Vault.url(c.address, folder, "", true), {
            method = "PROPFIND",
            accept = "application/xml",
            headers = authHeaders(
                c.user,
                c.pass,
                { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
            ),
            body = PROPFIND_BODY,
            timeout = Vault.TIMEOUT,
        })
        if not text then return nil end
        for _, e in ipairs(Vault.parsePropfind(text)) do
            if e.dir and e.path:match("([^/]+)$") == ".obsidian" then return "/" .. folder, inner end
        end
        if folder == "" then return nil end
        local parent, name = folder:match("^(.*)/([^/]+)$")
        if not parent then parent, name = "", folder end
        inner = inner == "" and name or (name .. "/" .. inner)
        folder = parent
    end
    return nil
end

--- 7.0.4: with a single note outside the vault root, switch to syncing
--- from the root: `c.folder` and `c.only` change and the Kindle copy of the note
--- goes to the new path. `checked`: the last combination already checked
--- (does not ask the server again). Returns nil (nothing to do) or
--- { checked, folder, only } (folder nil: the folder is already the root or there is no root).
function Vault.adoptRoot(c, checked, http)
    if not (c and c.only and c.address) then return nil end
    local key = tostring(c.address) .. "|" .. trim(c.folder) .. "|" .. trim(c.only)
    if checked == key then return nil end
    local root, inner = Vault.findRoot(c, http or require("repouso_http"))
    if not root or inner == "" then return { checked = key } end
    local only = inner .. "/" .. trim(c.only)
    local old, new = c.dir .. "/" .. trim(c.only), c.dir .. "/" .. only
    if lfs.attributes(old, "mode") == "file" and not lfs.attributes(new, "mode") then
        mkdirs(new:match("^(.*)/[^/]*$"))
        os.rename(old, new)
    end
    c.folder, c.only = root, only
    return { checked = tostring(c.address) .. "|" .. trim(root) .. "|" .. only, folder = root, only = only }
end

--[[ Sync. c = { address, user, pass, folder, dir (the copy on the Kindle),
     manifest (the manifest file), deletes, renames (the Kindle's lists) }. Returns { down, up, removed,
     conflicts, errors = { … } } or nil, error. ]]
function Vault.sync(c, http)
    http = http or require("repouso_http")
    if not (c and c.address and c.dir) then return nil, "cofre ou servidor não definido" end
    local only = c.only and trim(c.only) or nil
    if only and not only:lower():match("%.md$") then
        return nil, "a nota escolhida precisa ser um arquivo .md"
    end
    if only and not Vault.wanted(only) then
        return nil, "o nome da nota tem caracteres que o Kindle não aceita (: * ? \" < > |)"
    end
    mkdirs(c.dir)
    local remote, err = Vault.listRemote(c, http)
    if not remote then return nil, err end
    local man = Vault.loadManifest(c.manifest)
    local key = tostring(c.address) .. "|" .. trim(c.folder) .. (only and ("|" .. only) or "")
    -- another server or another folder: start from scratch (nothing is deleted)
    if man.key ~= key then man = { key = key, files = {} } end
    local known = man.files
    -- 7.31: .base files (copied too up to 7.30) are no longer part of the sync:
    -- leaving the manifest is not a deletion, and nothing changes here or on the server
    for rel in pairs(known) do if not Vault.wanted(rel) then known[rel] = nil end end
    local res = { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {} }
    local held = Vault.heldBack(man, remote, c, only)
    res.held = held
    -- 7.0.4: notes deleted on the Kindle leave the server (only if they are still
    -- as in the last sync there; changed there: that version comes back)
    local pend = c.deletes and Vault.loadDeletes(c.deletes) or {}
    local waiting = {} -- deletions that failed now: kept out of this round (don't come back to the Kindle)
    if #pend > 0 then
        local done = {}
        for _, rel in ipairs(pend) do
            local r, m = remote[rel], known[rel]
            if c.deadline and os.time() > c.deadline then
                waiting[rel] = true -- 7.3: out of time: left for the next
            elseif lfs.attributes(c.dir .. "/" .. rel, "mode") then
                done[rel] = true -- exists on the Kindle again: stays
            elseif not r and held then
                waiting[rel] = true
            elseif not r then
                known[rel] = nil; done[rel] = true
            elseif m and not r.skip and r.sig == m.sig then
                local body, e, code = http.request(Vault.url(c.address, c.folder, rel), { method = "DELETE",
                    headers = authHeaders(c.user, c.pass), ok_codes = { 200, 202, 204, 404 }, timeout = Vault.TIMEOUT })
                if body or code == 404 then
                    remote[rel], known[rel] = nil, nil
                    res.deleted = res.deleted + 1
                    done[rel] = true
                else
                    res.errors[#res.errors + 1] = rel .. ": " .. httpError("excluir", e, code)
                    waiting[rel] = true
                end
            else
                done[rel] = true -- changed on the server: that version comes back
            end
        end
        Vault.dropDeletes(c.deletes, done)
    end
    local loc
    if only then
        -- a single note: the rest of the folder on the Kindle is not part of the sync
        local a = lfs.attributes(c.dir .. "/" .. only)
        loc = {}
        if a and a.mode == "file" and (a.size or 0) <= Vault.MAX_FILE then
            loc[only] = { mtime = a.modification, size = a.size }
        end
        -- 7.0.3: and the TaskNotes folders
        if c.extra and #c.extra > 0 then
            for rel, e in pairs(Vault.listLocal(c.dir)) do
                if inExtra(c, rel) then loc[rel] = e end
            end
        end
    else
        loc = Vault.listLocal(c.dir)
    end
    -- 7.3: deleted on the Kindle while the copy was being read: don't download again
    -- (it leaves the server in the next round)
    if c.deletes then
        for _, rel in ipairs(Vault.loadDeletes(c.deletes)) do
            if not loc[rel] then waiting[rel] = true end
        end
    end
    -- 7.24: notes renamed on the Kindle: the old name doesn't come back to the Kindle and only
    -- leaves the server at the end, with the new note there. Changed there: both stay
    -- (read after the copy: a rename made just now is already recorded)
    local moved, moved_done = {}, {}
    for _, e in ipairs(c.renames and Vault.loadRenames(c.renames) or {}) do
        local r, m = remote[e.from], known[e.from]
        if loc[e.from] then
            -- the old name exists (another note, or the rename never happened)
            if os.time() - e.at > 300 or e.at > os.time() then moved_done[e.from] = e.to end
        elseif not r then
            if not held then known[e.from] = nil; moved_done[e.from] = e.to end
        elseif not loc[e.to] and not lfs.attributes(c.dir .. "/" .. e.to, "mode") then
            moved_done[e.from] = e.to -- the new one vanished from the Kindle: the server one comes back
        else
            local same = m and not r.skip and r.sig == m.sig
            if not same and not r.skip then
                local there = Vault.getRetry(c, e.from, http)
                if not there then waiting[e.from] = true -- no response: left for the next
                elseif there == readAll(c.dir .. "/" .. e.to) then same = true
                else moved_done[e.from] = e.to end
            end
            if r.skip and not same then moved_done[e.from] = e.to end
            if same then
                waiting[e.from] = true
                moved[#moved + 1] = { from = e.from, to = e.to, sig = r.sig }
                -- not there yet: goes (again); never counts as deleted on the server
                if not remote[e.to] then known[e.to] = nil end
            end
        end
    end
    local function abs(rel) return c.dir .. "/" .. rel end
    local function note(rel, e) res.errors[#res.errors + 1] = rel .. ": " .. tostring(e) end
    local function record(rel, sig, a)
        a = a or lfs.attributes(abs(rel))
        known[rel] = { sig = sig, lmtime = a and a.modification or 0, lsize = a and a.size or 0 }
    end
    -- 7.19: folders touched since the last save. They go to storage before the
    -- manifest: it never says a note undone by a power cut is up to date
    local dirty = {}
    local function commit()
        pcall(Safe.syncDirs, dirty)
        dirty = {}
        man.key, man.files = key, known
        if c.manifest then Vault.saveManifest(c.manifest, man) end
    end
    -- changed on the Kindle after the listing (the user saved during the sync)?
    local function touched(rel)
        local a, l = lfs.attributes(abs(rel)), loc[rel]
        local same = (not a and not l) or (a and l and a.modification == l.mtime and a.size == l.size)
        if not same then note(rel, "mudou no Kindle agora; fica para a próxima") end
        return not same
    end
    local function place(rel, body, sig)
        if touched(rel) then return false end
        if not writeFile(abs(rel), body) then note(rel, "não deu para gravar no Kindle"); return false end
        dirty[dirOf(abs(rel))] = true
        record(rel, sig)
        res.down = res.down + 1
        -- 7.24: one that arrived with a handwritten sheet in the text (the Kindle learns whose it is)
        if body:find("![[", 1, true) then res.hand = res.hand or {}; table.insert(res.hand, rel) end
        return true
    end
    local dirs_made = {}
    local function ensureRemoteDirs(rel)
        local acc = ""
        for part in (rel:match("^(.*)/[^/]*$") or ""):gmatch("[^/]+") do
            acc = acc == "" and part or (acc .. "/" .. part)
            if not dirs_made[acc] then
                http.request(Vault.url(c.address, c.folder, acc, true), { method = "MKCOL",
                    headers = authHeaders(c.user, c.pass), ok_codes = { 201, 301, 405 }, timeout = Vault.TIMEOUT })
                dirs_made[acc] = true
            end
        end
    end
    local function download(rel, sig)
        local body, e, code = Vault.getRetry(c, rel, http)
        if not body then note(rel, httpError("baixar", e, code)); return false end
        return place(rel, body, sig)
    end
    local function remoteSig(rel)
        local t = http.request(Vault.url(c.address, c.folder, rel), { method = "PROPFIND", accept = "application/xml",
            headers = authHeaders(c.user, c.pass, { Depth = "0", ["Content-Type"] = "application/xml; charset=utf-8" }),
            body = PROPFIND_BODY, timeout = Vault.TIMEOUT })
        local name = rel:match("[^/]+$")
        for _, e in ipairs(t and Vault.parsePropfind(t) or {}) do
            if not e.dir and e.path:match("[^/]+$") == name then return Vault.sig(e), e.etag end
        end
        return nil
    end
    -- `want`: 7.24: the ETag of the version to replace; the server refuses (412) if it is already another
    local function upload(rel, to_rel, want)
        to_rel = to_rel or rel
        if want and not want:match('^"[^"]*"$') then want = nil end -- weak (W/) or unquoted: no good for this
        local a = lfs.attributes(abs(rel)) -- before reading: whatever is saved during the upload goes up next time
        local data = readAll(abs(rel))
        if not data then note(rel, "não deu para ler no Kindle"); return false end
        ensureRemoteDirs(to_rel)
        local function put(match)
            return http.request(Vault.url(c.address, c.folder, to_rel), { method = "PUT",
                headers = authHeaders(c.user, c.pass, { ["Content-Type"] = "text/markdown; charset=utf-8",
                    ["If-Match"] = match }),
                body = data, ok_codes = { 201, 204 }, timeout = Vault.TIMEOUT })
        end
        local body, e, code, headers = put(want)
        if code == 412 and want then
            local _, now = remoteSig(to_rel)
            if now ~= want then note(to_rel, "mudou no servidor agora; fica para a próxima"); return false end
            body, e, code, headers = put() -- the version is the same: it's the server that can't compare
        end
        if not body then note(to_rel, httpError("enviar", e, code)); return false end
        local etag = headers and (headers.etag or headers.ETag)
        local sig = etag and Vault.sig({ etag = etag }) or nil
        if not sig then
            -- no ETag in the response: ask the server for the version
            sig = remoteSig(to_rel)
        end
        if to_rel == rel then record(rel, sig, a) end
        res.up = res.up + 1
        return true
    end
    -- both sides may have changed: equal, just record; different, keep
    -- both (the Kindle one becomes "nome (Kindle).md"). Empty on the Kindle: the server one stays
    local function keepBoth(rel, r)
        local body = Vault.getRetry(c, rel, http)
        local mine = readAll(abs(rel))
        if not body or not mine then note(rel, "não deu para comparar"); return end
        if body == mine then record(rel, r.sig); return end
        if mine == "" then place(rel, body, r.sig); return end
        local alt = Vault.conflictName(rel, function(n) return remote[n] or loc[n] end)
        if not upload(rel, alt) then return end
        if writeFile(abs(alt), mine) then
            dirty[dirOf(abs(alt))] = true
            record(alt, nil)
        end
        place(rel, body, r.sig)
        res.conflicts = res.conflicts + 1
    end
    -- 7.19: could the Kindle change be a note cut by a power cut? Damaged,
    -- or written before the Kindle booted and equal only to the start of the server one
    local boot = Vault.bootTime()
    local function maybeCut(rel, l, m)
        local mine = readAll(abs(rel)) or ""
        if Vault.isDamaged(mine) then return true end
        if #mine >= m.lsize or l.mtime >= boot then return false end
        local body = Vault.getRetry(c, rel, http)
        return not body or body:sub(1, #mine) == mine
    end
    -- all paths, in order (the result doesn't depend on the server's order)
    local all, seen = {}, {}
    for _, t in ipairs({ remote, loc, known }) do
        for rel in pairs(t) do
            if not seen[rel] then seen[rel] = true; all[#all + 1] = rel end
        end
    end
    table.sort(all)
    local t0, ops = os.time(), 0
    local budget = c.budget or Vault.BUDGET
    for _, rel in ipairs(all) do
        -- large first copy: stop on time and keep what was done
        if os.time() - t0 > budget or (c.deadline and os.time() > c.deadline) then res.partial = true; break end
        local r, l, m = remote[rel], loc[rel], known[rel]
        if (r and r.skip) or waiting[rel] then r, l, m = nil, nil, nil end
        local r_changed = r and (not m or r.sig ~= m.sig)
        local l_changed = l and (not m or l.mtime ~= m.lmtime or l.size ~= m.lsize)
        local ok, e = pcall(function()
            if r and not l then
                download(rel, r.sig) -- new on the server, or deleted on the Kindle: comes back
            elseif l and not r then
                if m and not l_changed then
                    -- deleted on the server and untouched here: removed here too
                    if held or touched(rel) then return end
                    if os.remove(abs(rel)) then res.removed = res.removed + 1 end
                    dirty[dirOf(abs(rel))] = true
                    known[rel] = nil
                elseif l.size == 0 then
                    known[rel] = nil -- 7.19: empty (new or cut): nothing to upload
                else
                    upload(rel) -- new on the Kindle (or changed here after being deleted there)
                end
            elseif r and l then
                if not m or (r_changed and l_changed) then
                    keepBoth(rel, r)
                elseif r_changed then
                    download(rel, r.sig)
                elseif l_changed and maybeCut(rel, l, m) then
                    keepBoth(rel, r)
                elseif l_changed then
                    -- the list may be minutes old: if it changed there meanwhile, the next
                    -- round keeps both versions (uploading now would erase that one)
                    local now_sig, etag = remoteSig(rel)
                    if now_sig and now_sig ~= r.sig then note(rel, "mudou no servidor agora; fica para a próxima")
                    else upload(rel, nil, etag) end
                end
            elseif m then
                known[rel] = nil -- gone from both sides
            end
        end)
        if not ok then note(rel, e) end
        local n = res.down + res.up + res.removed
        if n - ops >= Vault.SAVE_EVERY and c.manifest then
            ops = n
            commit()
        end
    end
    -- 7.24: the old name of renamed notes leaves the server, with the new one already there
    local function settle(e)
        local m, a = known[e.to], lfs.attributes(abs(e.to))
        if not (m and m.sig and a and a.modification == m.lmtime and a.size == m.lsize) then return end
        -- changed there while this ran, or no response: decide next time
        local now_sig = remoteSig(e.from)
        if not now_sig or not remoteSig(e.to) then return end
        if now_sig ~= e.sig and Vault.getRetry(c, e.from, http) ~= readAll(abs(e.to)) then return end
        -- a power cut from here to the end: the new one counts as not uploaded, and goes again
        known[e.to] = nil
        commit()
        local body, err2, code = http.request(Vault.url(c.address, c.folder, e.from), { method = "DELETE",
            headers = authHeaders(c.user, c.pass), ok_codes = { 200, 202, 204, 404 }, timeout = Vault.TIMEOUT })
        if not body and code ~= 404 then
            known[e.to] = m
            note(e.from, httpError("excluir", err2, code))
            return
        end
        known[e.from] = nil
        moved_done[e.from] = e.to
        -- a case-insensitive server removed both: the new one goes up again
        if remoteSig(e.to) then known[e.to] = m else upload(e.to) end
    end
    for _, e in ipairs(moved) do
        if res.partial or (c.deadline and os.time() > c.deadline) then res.partial = true; break end
        local ok, e2 = pcall(settle, e)
        if not ok then note(e.from, e2) end
    end
    -- new files saved without a server version (conflicts): the next one counts as equal
    for rel, e in pairs(known) do
        if e.sig == nil and remote[rel] == nil then
            -- just uploaded; the next listing brings the version
            known[rel] = nil
        end
    end
    commit()
    if c.renames then Vault.dropRenames(c.renames, moved_done) end
    return res
end

--- "Cofre: 3 baixadas, 1 enviada" (or "em dia").
function Vault.summary(res)
    if type(res) ~= "table" then return nil end
    local bits = {}
    if res.down > 0 then bits[#bits + 1] = res.down == 1 and "1 nota baixada" or (res.down .. " notas baixadas") end
    if res.up > 0 then bits[#bits + 1] = res.up == 1 and "1 enviada" or (res.up .. " enviadas") end
    if res.removed > 0 then bits[#bits + 1] = res.removed == 1 and "1 removida" or (res.removed .. " removidas") end
    if (res.deleted or 0) > 0 then
        bits[#bits + 1] = res.deleted == 1 and "1 excluída no servidor" or (res.deleted .. " excluídas no servidor")
    end
    if res.conflicts > 0 then
        bits[#bits + 1] = res.conflicts == 1 and "1 com as duas versões (Kindle)"
            or (res.conflicts .. " com as duas versões (Kindle)")
    end
    if #res.errors > 0 then bits[#bits + 1] = #res.errors == 1 and "1 erro" or (#res.errors .. " erros") end
    if res.held then
        bits[#bits + 1] = string.format(T("notas que sumiram do servidor (%d) ficaram no Kindle: se continuar assim, "
            .. "saem numa sincronização daqui a uma hora"), res.held)
    end
    if res.partial then bits[#bits + 1] = "continua na próxima" end
    return #bits > 0 and table.concat(bits, ", ") or "em dia"
end

--- 7.0.2: the vault browser (read only, folder by folder). Lists a vault
--- folder on the server: { dirs = { names }, notes = { {name, rel, size, mod} },
--- others = n } (hidden ones excluded, alphabetical order), or nil, error.
function Vault.listDir(c, rel_dir, http)
    rel_dir = trim(rel_dir)
    local base_path = trim(urlDecode(trim((Vault.url(c.address, c.folder, "", true)):match("^%a+://[^/]*(.*)$") or "")))
    local text, err, code = http.request(Vault.url(c.address, c.folder, rel_dir, true), { method = "PROPFIND",
        accept = "application/xml",
        headers = authHeaders(c.user, c.pass, { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }),
        body = PROPFIND_BODY, timeout = c.timeout or Vault.TIMEOUT })
    if not text then return nil, httpError(rel_dir == "" and "pasta do cofre" or rel_dir, err, code) end
    local out = { dirs = {}, notes = {}, others = 0 }
    local seen = {}
    for _, e in ipairs(Vault.parsePropfind(text)) do
        local rel
        if base_path == "" then rel = e.path
        elseif e.path == base_path then rel = ""
        elseif e.path:sub(1, #base_path + 1) == base_path .. "/" then rel = e.path:sub(#base_path + 2) end
        local name = rel and rel ~= "" and rel ~= rel_dir and rel:match("([^/]+)$")
        -- only what is directly in this folder (no "../" coming from the server)
        if name and rel ~= (rel_dir == "" and name or (rel_dir .. "/" .. name)) then name = nil end
        if name and not seen[rel] and name:sub(1, 1) ~= "." then
            seen[rel] = true
            if e.dir then out.dirs[#out.dirs + 1] = name
            elseif name:lower():match("%.md$") then
                out.notes[#out.notes + 1] = { name = name, rel = rel, size = e.size, mod = e.mod }
            else out.others = out.others + 1 end
        end
    end
    local function lower(a, b) return a:lower() < b:lower() end
    table.sort(out.dirs, lower)
    table.sort(out.notes, function(a, b) return lower(a.name, b.name) end)
    return out
end

--- 7.0.2: the text of a note on the server (read only), or nil, error.
function Vault.fetch(c, rel, http)
    local body, err, code = Vault.getRetry(c, rel, http, c.timeout)
    if not body then return nil, httpError(rel, err, code) end
    if #body > Vault.MAX_FILE then return nil, "nota grande demais para mostrar" end
    return body
end

--- 7.1: delete a note on the server now (vault browser). If it has a
--- copy on the Kindle (`dir`), the copy goes too, and the manifest (`manifest`)
--- forgets the note. true, or nil, error (then nothing changes on the Kindle).
function Vault.remove(c, rel, http, dir, manifest)
    http = http or require("repouso_http")
    rel = trim(rel)
    if rel == "" or not rel:lower():match("%.md$") then return nil, "só notas (.md) podem ser excluídas" end
    local body, err, code = http.request(Vault.url(c.address, c.folder, rel), {
        method = "DELETE",
        headers = authHeaders(c.user, c.pass),
        ok_codes = { 200, 202, 204, 404 },
        timeout = c.timeout or Vault.TIMEOUT,
    })
    if not body and code ~= 404 then return nil, httpError("excluir", err, code) end
    if dir then
        os.remove(dir .. "/" .. rel)
        pcall(Safe.syncDirs, { [dirOf(dir .. "/" .. rel)] = true })
    end
    if manifest then
        local man = Vault.loadManifest(manifest)
        if man.files and man.files[rel] then
            man.files[rel] = nil
            Vault.saveManifest(manifest, man)
        end
    end
    return true
end

return Vault
