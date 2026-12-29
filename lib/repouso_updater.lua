--[[--
Update of the plugin itself from the GitHub repository.

- check(): reads `_meta.lua` of the main branch's current commit and compares it with
  the installed version.
- install(): downloads the plugin files that changed (list taken from the repository
  tree), writes everything to a temporary folder and only then replaces the installed ones.
  Tests, previews and the GitHub configuration are not downloaded.

Calendars and settings live outside the plugin folder
(`koreader/repouso/` and `settings/repouso.lua`) and are not touched.
]]

local Updater = {
    REPO = "idontknowtocodeanything/repouso.koplugin",
    BRANCH = "main",
    READY = ".pronto", -- mark in .update: everything downloaded, the swap may begin
}

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."
Updater.PLUGIN_DIR = PLUGIN_DIR

--- Version declared in a `_meta.lua` text ("2.2.0").
function Updater.parseVersion(text)
    if type(text) ~= "string" then return nil end
    return text:match('version%s*=%s*"([%d%.]+)"')
end

--- Compares "2.10.0" with "2.9.1": -1, 0 or 1.
function Updater.compare(a, b)
    local function parts(v)
        local t = {}
        for n in tostring(v or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
        return t
    end
    local pa, pb = parts(a), parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

--- 6.6.1: when swapping the plugin files, each one goes to storage before
--- the rename, and the folders at the end (see Safe.syncFile). The folders are the ones
--- that hold `files` (paths relative to `dir`).
function Updater.flush(dir, files)
    local dirs = { [dir] = true }
    for _, f in ipairs(files or {}) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then dirs[dir .. "/" .. sub] = true end
    end
    local ok, n = pcall(function() return require("repouso_safe").syncDirs(dirs) end)
    return ok and n or 0
end

--- 5.4.1: writes to a file alongside and renames it to the right name (os.rename is
--- atomic within a folder). If KOReader crashes midway, the old file
--- stays whole, never truncated.
--- 6.6.1: `durable`: writes to storage before renaming (see Updater.flush).
local function writeFile(path, data, durable)
    local tmp = path .. ".novo"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    local okw, werr = f:write(data)
    local Safe = durable and require("repouso_safe")
    if okw and Safe and Safe.syncFile then okw = Safe.syncFile(f) end
    local okc = f:close()
    if not okw or not okc then os.remove(tmp); return nil, tostring(werr or "falha ao gravar") end
    local ok, rerr = os.rename(tmp, path)
    if not ok then os.remove(tmp); return nil, tostring(rerr) end
    return true
end

--- 7.28: the open plugin's one stays in memory until the next file swap (applyStaged).
local version_read
function Updater.installed(dir)
    if dir and dir ~= PLUGIN_DIR then return Updater.parseVersion(readFile(dir .. "/_meta.lua")) end
    version_read = version_read or Updater.parseVersion(readFile(PLUGIN_DIR .. "/_meta.lua"))
    return version_read
end

--- Address of a file on GitHub. `ref`: the commit (default: the main branch).
--- By commit the address never changes, and GitHub's cache does not mix versions.
function Updater.rawUrl(path, ref)
    return string.format("https://raw.githubusercontent.com/%s/%s/%s", Updater.REPO, ref or Updater.BRANCH, path)
end

-- GitHub answered, but refused (403, 429…); a dropped connection is not this
local function refused(err) return tostring(err):find("HTTP %d") ~= nil end

--- Current commit of the main branch (40 hex characters) or (nil, error).
--- The raw.githubusercontent.com cache takes up to 5 min to see a new
--- version and ignores "?t=": downloading by commit ensures all files are the same version.
function Updater.headSha(http)
    http = http or require("repouso_http")
    local url = string.format("https://api.github.com/repos/%s/commits/%s", Updater.REPO, Updater.BRANCH)
    local text, err = http.get(url, "application/vnd.github.sha")
    local sha = type(text) == "string" and text:match("^%s*(%x+)%s*$")
    if sha and #sha == 40 then return sha:lower() end
    -- 7.31.3: the API takes 60 requests an hour from each network, shared with the other
    -- plugins; the branch list that git itself reads has no such limit
    if refused(err) then
        text = http.get(string.format("https://github.com/%s.git/info/refs?service=git-upload-pack", Updater.REPO))
        sha = type(text) == "string" and text:match("(%x+) refs/heads/" .. Updater.BRANCH .. "%f[^%w_/%-.]")
        if sha and #sha >= 40 then return sha:sub(-40):lower() end -- before it, the line length
    end
    return nil, err or "commit não encontrado"
end

--- Files that are part of the installed plugin.
function Updater.wanted(path)
    if path:match("^%.") or path:match("/%.") then return false end
    if path:match("^tests/") or path:match("^docs/") then return false end
    if path:match("^[%w_%-]+%.lua$") then return true end
    if path:match("^lib/[%w_%-]+%.lua$") then return true end -- 7.22.1
    if path:match("^icons/[%w_%-]+%.svg$") then return true end
    -- 7.6.1: the Repouso card for Bookshelf
    if path:match("^bookshelf_modules/[%w_%-]+%.lua$") then return true end
    if path:match("^exemplo/[%w_%-%.]+$") then return true end
    return path == "README.md" or path == "NOVIDADES.md" or path == "LICENSE"
end

--- What's new in versions after `installed`, from a NOVIDADES.md
--- ("## 3.0.0" followed by "- ..." items). Short text (up to `max_items`) or nil.
--- Cuts a long item at a whole word, without splitting accented letters.
function Updater.shorten(item, max_len)
    if not max_len or max_len <= 0 or #item <= max_len then return item end
    local cut = item:sub(1, max_len)
    cut = cut:gsub("[\192-\255][\128-\191]*$", "") -- incomplete UTF-8 character at the end
    local at_word = cut:match("^(.*%S)%s+%S*$")
    if at_word and #at_word >= max_len * 0.6 then cut = at_word end
    cut = cut:gsub("[%s,;:%.%-–(]+$", "")
    return cut .. "…"
end

function Updater.changesSince(text, installed, max_items, max_len)
    if type(text) ~= "string" then return nil end
    max_items = max_items or 12
    max_len = max_len or 160
    local out, n, current, more = {}, 0, nil, 0
    for line in text:gmatch("[^\n]+") do
        local v = line:match("^##%s*v?([%d%.]+)")
        if v then
            current = Updater.compare(v, installed) > 0 and v or nil
            if current then out[#out + 1] = "Versão " .. v .. ":" end
        elseif current then
            local item = line:match("^%s*[-*]%s+(.+)")
            if item then
                if n < max_items then
                    item = item:gsub("`", ""):gsub("%*%*", "") -- no Markdown marks on screen
                    out[#out + 1] = "• " .. Updater.shorten(item, max_len)
                    n = n + 1
                else
                    more = more + 1
                end
            end
        end
    end
    if n == 0 then return nil end
    if more > 0 then out[#out + 1] = string.format(require("repouso_i18n").T("… e mais %d"), more) end
    return table.concat(out, "\n")
end

--- Downloads NOVIDADES.md from GitHub and returns what's new after `installed`
--- (the notice window has pages: all fit, without cutting items).
function Updater.changes(installed, http, ref)
    http = http or require("repouso_http")
    local text = http.get(
        ref and Updater.rawUrl("NOVIDADES.md", ref) or (Updater.rawUrl("NOVIDADES.md") .. "?t=" .. os.time())
    )
    return Updater.changesSince(text, installed, 40, 0)
end

--- What's new in the installed version (local NOVIDADES.md), for the menu.
function Updater.localChanges()
    return readFile(PLUGIN_DIR .. "/NOVIDADES.md")
end

--- Version available on GitHub. Returns (version, error, commit).
--- By the current commit (always fresh); if the GitHub API does not answer, by the branch.
function Updater.check(http)
    http = http or require("repouso_http")
    local sha = Updater.headSha(http)
    local text, err
    if sha then text, err = http.get(Updater.rawUrl("_meta.lua", sha)) end
    if not text then
        sha = nil
        text, err = http.get(Updater.rawUrl("_meta.lua") .. "?t=" .. os.time())
    end
    if not text then return nil, err end
    local v = Updater.parseVersion(text)
    if not v then return nil, "versão não encontrada" end
    return v, nil, sha
end

--- 7.30: the `sha` the GitHub tree gives a file (git's), or nil: without
--- KOReader's ffi/sha2, or with one that computes it wrong.
local EMPTY_SHA = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391" -- that of an empty file
function Updater.blobSha(data)
    local ok, sum = pcall(function() return require("ffi/sha2").sha1("blob " .. #data .. "\0" .. data) end)
    return ok and type(sum) == "string" and sum:lower() or nil
end

--- does `path` have the content the tree says? (size first: avoids reading)
local function matches(lfs, path, blob)
    if not blob or lfs.attributes(path, "size") ~= blob.size then return false end
    local data = readFile(path)
    return data ~= nil and Updater.blobSha(data) == blob.sha
end

--- 7.31.3: files.txt, the same list kept in the repository ("sha size path" per
--- line, written by tests/files_list.lua), for when the API refuses.
local function plainList(http, ref)
    local text = http.get(ref and Updater.rawUrl("files.txt", ref) or (Updater.rawUrl("files.txt") .. "?t=" .. os.time()))
    if type(text) ~= "string" then return nil end
    local files, blobs = {}, {}
    for line in text:gmatch("[^\r\n]+") do
        local sha, size, path = line:match("^(%x+) (%d+) (%S+)$")
        if not (sha and #sha == 40) then return nil end -- cut short or not the list
        if Updater.wanted(path) then
            files[#files + 1] = path
            blobs[path] = { sha = sha:lower(), size = tonumber(size) }
        end
    end
    if not (blobs["_meta.lua"] and blobs["main.lua"]) then return nil end
    table.sort(files)
    return files, nil, blobs
end

--- List of plugin files on the main branch. 7.30: the 3rd value is the sha and
--- size of each, or nil if the tree came truncated or without them.
function Updater.fileList(http, ref)
    http = http or require("repouso_http")
    local url =
        string.format("https://api.github.com/repos/%s/git/trees/%s?recursive=1", Updater.REPO, ref or Updater.BRANCH)
    local text, err = http.get(url, "application/vnd.github+json")
    if not text then
        if refused(err) then
            local files, _, blobs = plainList(http, ref)
            if files then return files, nil, blobs end
        end
        return nil, err
    end
    local data = http.decodeJSON(text)
    if type(data) ~= "table" or type(data.tree) ~= "table" then return nil, "resposta inválida do GitHub" end
    local files, blobs = {}, data.truncated ~= true and {} or nil
    for _, e in ipairs(data.tree) do
        if e.type == "blob" and type(e.path) == "string" and Updater.wanted(e.path) then
            table.insert(files, e.path)
            local sha = type(e.sha) == "string" and e.sha:match("^%x+$")
            if sha and #sha == 40 and tonumber(e.size) then
                if blobs then blobs[e.path] = { sha = sha:lower(), size = tonumber(e.size) } end
            else
                blobs = nil
            end
        end
    end
    table.sort(files)
    return files, nil, blobs
end

--- 7.22: files of the installed version that are not on the Kindle (an old
--- version being updated did not bring the new folders). Only when GitHub's is the
--- same; nil: could not tell.
function Updater.missing(http, dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local remote, _, sha = Updater.check(http)
    if not (remote and sha and remote == Updater.installed(dir)) then return nil end
    local files = Updater.fileList(http, sha)
    if not files then return nil end
    local have, out = {}, {}
    for _, f in ipairs(Updater.localFiles(dir, lfs)) do have[f] = true end
    for _, f in ipairs(files) do if not have[f] then out[#out + 1] = f end end
    return out
end

local function mkdirs(lfs, path)
    local acc = ""
    for part in path:gmatch("[^/]+") do
        acc = acc == "" and (path:sub(1, 1) == "/" and "/" .. part or part) or (acc .. "/" .. part)
        if not lfs.attributes(acc, "mode") then lfs.mkdir(acc) end
    end
end

---------------------------------------------------------------------------
-- 5.2: previous version. Before installing, the current files go to
-- `.anterior` (hidden folder: KOReader does not load it). "Back to the previous
-- version" swaps the two, and you can go back again.
---------------------------------------------------------------------------
Updater.BACKUP = ".anterior"

--- Plugin files installed in `dir` (same rules as the download).
function Updater.localFiles(dir, lfs)
    local out = {}
    local function scan(sub)
        local base = sub and (dir .. "/" .. sub) or dir
        local ok, iter, state = pcall(lfs.dir, base)
        if not ok then return end
        for name in iter, state do
            if name ~= "." and name ~= ".." then
                local rel = sub and (sub .. "/" .. name) or name
                local mode = lfs.attributes(base .. "/" .. name, "mode")
                if mode == "file" and Updater.wanted(rel) then
                    out[#out + 1] = rel
                elseif
                    mode == "directory"
                    and not sub
                    and (name == "lib" or name == "icons" or name == "exemplo" or name == "bookshelf_modules")
                then
                    scan(name)
                end
            end
        end
    end
    scan(nil)
    table.sort(out)
    return out
end

local function rmTree(lfs, path)
    if lfs.attributes(path, "mode") ~= "directory" then os.remove(path); return end
    for name in lfs.dir(path) do
        if name ~= "." and name ~= ".." then rmTree(lfs, path .. "/" .. name) end
    end
    pcall(lfs.rmdir, path)
end

--- Deletes the temporary folder: the mark and main.lua first. Interrupted with
--- main.lua there and _meta.lua already gone, it would look like a started swap
--- (see finishPending) and the rest of a download would be installed.
local function dropStaged(lfs, tmp)
    os.remove(tmp .. "/" .. Updater.READY)
    os.remove(tmp .. "/main.lua")
    rmTree(lfs, tmp)
end

--- Copies the `files` from `from` to `to` (main.lua last).
local function copyFiles(lfs, files, from, to)
    local list = {}
    for _, f in ipairs(files) do list[#list + 1] = f end
    table.sort(list, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    for _, f in ipairs(list) do
        local sub = f:match("^(.*)/[^/]+$")
        if sub then mkdirs(lfs, to .. "/" .. sub) end
        local data = readFile(from .. "/" .. f)
        if not data then return nil, f .. ": não encontrado" end
        -- 6.6.1: same as what is already there: not written again
        if readFile(to .. "/" .. f) ~= data then
            local ok, we = writeFile(to .. "/" .. f, data)
            if not ok then return nil, f .. ": " .. tostring(we) end
        end
    end
    return #list
end

--- Keeps the installed version in `.anterior` (replaces the old copy only
--- after the new one is complete).
function Updater.backup(dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local files = Updater.localFiles(dir, lfs)
    local has_main = false
    for _, f in ipairs(files) do if f == "main.lua" then has_main = true end end
    if not has_main then return nil, "nada instalado para guardar" end
    local tmp = dir .. "/" .. Updater.BACKUP .. ".novo"
    rmTree(lfs, tmp)
    mkdirs(lfs, tmp)
    local n, err = copyFiles(lfs, files, dir, tmp)
    if not n then rmTree(lfs, tmp); return nil, err end
    local final = dir .. "/" .. Updater.BACKUP
    rmTree(lfs, final)
    local ok, rerr = os.rename(tmp, final)
    if not ok then rmTree(lfs, tmp); return nil, tostring(rerr) end
    return n
end

--- Version kept in `.anterior`, or nil.
function Updater.backupVersion(dir)
    return Updater.parseVersion(readFile((dir or PLUGIN_DIR) .. "/" .. Updater.BACKUP .. "/_meta.lua"))
end

--- 7.32: from here on, modules opened for the first time come from the version in memory
--- (see carregar.lua) until KOReader restarts. Returns that version.
local function hold(dir)
    local Load = package.loaded["repouso_carregar"]
    if type(Load) ~= "table" or not Load.hold or Load.DIR ~= dir then return nil end
    Load.hold()
    return Load.running
end

--- Goes back to the kept version. The current one goes to `.anterior` (you can go back
--- again). Returns (restored version, no. of files) or (nil, error).
function Updater.restore(dir, lfs)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local saved = dir .. "/" .. Updater.BACKUP
    local version = Updater.backupVersion(dir)
    hold(dir)
    if not version then return nil, "não há versão anterior guardada" end
    local files = Updater.localFiles(saved, lfs)
    local has_main = false
    for _, f in ipairs(files) do if f == "main.lua" then has_main = true end end
    if not has_main then return nil, "a cópia guardada está incompleta" end
    -- checks the copy before touching anything
    for _, f in ipairs(files) do
        local data = readFile(saved .. "/" .. f)
        if not data then return nil, f .. ": não encontrado" end
        if f:match("%.lua$") and loadstring and not (data:find("%S") and loadstring(data, f)) then
            return nil, f .. ": arquivo inválido"
        end
    end
    -- 7.18: through the same swap as the update (.update and the mark): if interrupted,
    -- the next start finishes it, instead of leaving half of each version
    local swap = dir .. "/.update"
    dropStaged(lfs, swap)
    local okr, rerr = os.rename(saved, swap)
    if not okr then return nil, tostring(rerr) end
    -- the current one becomes the "previous"; if that fails, undo and stop
    local okb, berr = Updater.backup(dir, lfs)
    if not okb then os.rename(swap, saved); return nil, "não deu para guardar a versão atual: " .. tostring(berr) end
    local current = Updater.localFiles(dir, lfs)
    if not writeFile(swap .. "/" .. Updater.READY, table.concat(files, "\n"), true) then
        rmTree(lfs, saved)
        os.rename(swap, saved)
        return nil, "não consegui gravar na pasta do plugin"
    end
    local okc, n = Updater.applyStaged(dir, lfs, files)
    if not okc then return nil, n end
    -- 7.2: modules only the current version had leave the folder (still
    -- kept in `.anterior`); only the plugin's own files
    local keep = {}
    for _, f in ipairs(files) do keep[f] = true end
    for _, f in ipairs(current) do
        if
            not keep[f]
            and (
                f:match("^repouso_[%w_]+%.lua$")
                or f:match("^lib/repouso_[%w_]+%.lua$")
                or f:match("^icons/[%w_%-]+%.svg$")
                or f:match("^bookshelf_modules/[%w_%-]+%.lua$")
            )
        then
            os.remove(dir .. "/" .. f)
        end
    end
    pcall(lfs.rmdir, dir .. "/lib") -- empty, if the kept version does not use it
    return version, n
end

---------------------------------------------------------------------------
-- 7.30: GitHub busy (429, 5xx) or dropped connection: up to 3 attempts per
-- request, with a wait, and at most RETRY_TOTAL seconds lost in total.
---------------------------------------------------------------------------
Updater.TRIES, Updater.WAITS, Updater.RETRY_TOTAL = 3, { 5, 15 }, 90
Updater.LOCKED = "Kindle bloqueado"
local BAD_DATA = "conteúdo diferente do esperado"

function Updater.sleep(secs)
    local ok, fu = pcall(require, "ffi/util")
    if ok and type(fu) == "table" and fu.sleep then fu.sleep(secs) else require("socket").sleep(secs) end
end

--- Worth retrying? A rejected certificate or a 404 do not change in seconds.
local function transient(err, code)
    err = tostring(err)
    code = tonumber(code) or tonumber(err:match("HTTP (%d+)"))
    if code then return code == 429 or code >= 500 end
    local Http = require("repouso_http")
    return not (err:find("ertificad", 1, true) or err == Http.TOO_BIG or err == Http.REFUSED)
end

--- `Retry-After` in seconds (the date form is not used).
local function retryAfter(headers)
    for k, v in pairs(type(headers) == "table" and headers or {}) do
        if tostring(k):lower() == "retry-after" then return tonumber(v) end
    end
end

--- `http` with retries. `opts`: sleep(s), stop() (stop now?),
--- waiting(on, busy) (a wait began or ended; busy: it is GitHub).
--- get(url, accept, good): good(body) = false: arrived damaged.
local function patient(http, opts)
    local spent = 0
    local function get(url, accept, good)
        local waited, err, code, headers
        local function done(...)
            if waited and opts.waiting then pcall(opts.waiting, false) end
            return ...
        end
        for try = 1, Updater.TRIES do
            if opts.stop and opts.stop() then return done(nil, Updater.LOCKED) end
            local t0 = os.time()
            local data
            data, err, code, headers = http.get(url, accept)
            if data and (not good or good(data)) then return done(data) end
            if data then err, code, headers = BAD_DATA, nil, nil end
            spent = spent + math.max(0, os.time() - t0)
            local wait = math.max(1, retryAfter(headers) or Updater.WAITS[try] or 15)
            -- GitHub asked for more than can be waited: insisting earlier only makes it worse
            if try == Updater.TRIES or not transient(err, code) or spent + wait > Updater.RETRY_TOTAL then break end
            waited, spent = true, spent + wait
            if opts.waiting then pcall(opts.waiting, true, tostring(code or err):find("%d%d%d") ~= nil) end
            ;(opts.sleep or Updater.sleep)(wait)
        end
        return done(nil, err, code, headers)
    end
    return { get = get, decodeJSON = http.decodeJSON }
end

--- What an interrupted attempt left in `.update`: only what has the right
--- hash stays. _meta.lua never leaves before main.lua (see finishPending).
--- Returns { path → true } of what is usable.
local function keepStaged(lfs, tmp, need, blobs)
    os.remove(tmp .. "/" .. Updater.READY)
    local kept = {}
    if not matches(lfs, tmp .. "/_meta.lua", blobs["_meta.lua"]) then os.remove(tmp .. "/main.lua") end
    local function walk(rel)
        local names = {}
        for name in lfs.dir(tmp .. rel) do if name ~= "." and name ~= ".." then names[#names + 1] = name end end
        for _, name in ipairs(names) do
            local r = rel .. "/" .. name
            local path = r:sub(2)
            if lfs.attributes(tmp .. r, "mode") == "directory" then
                walk(r)
                pcall(lfs.rmdir, tmp .. r) -- only removed if left empty
            elseif need[path] and matches(lfs, tmp .. r, blobs[path]) then
                kept[path] = true
            elseif path ~= "_meta.lua" then
                os.remove(tmp .. r)
            end
        end
    end
    if lfs.attributes(tmp, "mode") == "directory" then walk("") end
    return kept
end

--- Downloads and installs. Returns (installed version, no. of files) or (nil, error,
--- no. of files already downloaded that the next attempt reuses).
--- 7.30: with each file's sha in the tree, downloads only missing or
--- different ones, and checks what arrived; without it, downloads all. `opts`: see patient.
function Updater.install(http, dir, lfs, opts)
    opts = opts or {}
    http = patient(http or require("repouso_http"), opts)
    dir = dir or PLUGIN_DIR
    lfs = lfs or require("libs/libkoreader-lfs")
    local running = hold(dir)
    local tmp = dir .. "/.update"
    -- a swap that stopped midway (storage full) finishes first: without its mark,
    -- files of two versions would remain
    if lfs.attributes(tmp .. "/" .. Updater.READY, "mode") == "file" then
        local n, perr = Updater.finishPending(dir, lfs)
        if not n and perr then return nil, perr end
    end
    -- all from the same commit: list and files never from different versions
    local ref = Updater.headSha(http)
    local files, err, blobs = Updater.fileList(http, ref)
    if not files then return nil, err end
    local has_meta, has_main = false, false
    for _, f in ipairs(files) do
        if f == "_meta.lua" then has_meta = true end
        if f == "main.lua" then has_main = true end
    end
    if not (has_meta and has_main) then return nil, "o repositório não parece conter o plugin" end
    if blobs and Updater.blobSha("") ~= EMPTY_SHA then blobs = nil end

    -- 1) downloads to a temporary folder (installed files are not touched)
    local need, list = {}, {}
    for i, f in ipairs(files) do
        if not blobs or f == "_meta.lua" or not matches(lfs, dir .. "/" .. f, blobs[f]) then
            need[f] = true
            list[#list + 1] = f
        end
        if i % 16 == 0 then collectgarbage("collect") end
    end
    -- _meta.lua first and main.lua last: see finishPending
    local function rank(f) return f == "_meta.lua" and 0 or f == "main.lua" and 2 or 1 end
    table.sort(list, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        return a < b
    end)
    local kept = {}
    if blobs then kept = keepStaged(lfs, tmp, need, blobs) else dropStaged(lfs, tmp) end
    mkdirs(lfs, tmp)
    local got = {}
    local function fail(why) return nil, why, blobs and #got or 0 end
    for i, f in ipairs(list) do
        if not kept[f] then
            local blob = blobs and blobs[f]
            local data, e = http.get(Updater.rawUrl(f, ref), nil,
                blob and function(d) return #d == blob.size and Updater.blobSha(d) == blob.sha end)
            if not data then return fail(f .. ": " .. tostring(e)) end
            if f:match("%.lua$") and loadstring and not (data:find("%S") and loadstring(data, f)) then
                return fail(f .. ": arquivo inválido")
            end
            local sub = f:match("^(.*)/[^/]+$")
            if sub then mkdirs(lfs, tmp .. "/" .. sub) end
            -- to storage right here: the mark only counts if what it promises is written
            local ok, we = writeFile(tmp .. "/" .. f, data, true)
            if not ok or lfs.attributes(tmp .. "/" .. f, "size") ~= #data then
                dropStaged(lfs, tmp) -- storage full: do not hold the space
                return nil, "não consegui gravar " .. f .. ": " .. tostring(we)
            end
            -- 5.4.1: each download (HTTPS) leaves garbage in memory; on the Kindle,
            -- dozens in a row without collecting could close KOReader
            data = nil -- luacheck: ignore
            if i % 4 == 0 then collectgarbage("collect") else collectgarbage("step", 0) end
        end
        got[#got + 1] = f
    end
    collectgarbage("collect")
    local version = Updater.parseVersion(readFile(tmp .. "/_meta.lua"))
    if not version then return nil, "_meta.lua baixado sem versão" end
    if opts.stop and opts.stop() then return fail(Updater.LOCKED) end
    -- keeps the current version to be able to go back (if it fails, installs anyway).
    -- 7.30: the same version on top does not take the place of the kept previous one
    local saved = Updater.backupVersion(dir)
    -- 7.32: a second update before restarting keeps the copy of the version in memory
    if not saved or saved == version or (saved ~= running and Updater.installed(dir) ~= version) then
        pcall(Updater.backup, dir, lfs)
    end

    -- 2) mark "all downloaded": if KOReader crashes during the swap, the next
    --    start finishes the swap (Updater.finishPending) instead of leaving
    --    files of two versions mixed
    Updater.flush(tmp, got)
    local okr = writeFile(tmp .. "/" .. Updater.READY, table.concat(got, "\n"), true)
    if not okr then
        dropStaged(lfs, tmp)
        return nil, "não consegui gravar na pasta do plugin"
    end
    local ok, n_or_err = Updater.applyStaged(dir, lfs, got)
    if not ok then return nil, n_or_err end
    return version, #got
end

--- 7.30: did a swap start and not finish? (finishes when KOReader opens)
function Updater.halfway(dir, lfs)
    lfs = lfs or require("libs/libkoreader-lfs")
    return lfs.attributes((dir or PLUGIN_DIR) .. "/.update/" .. Updater.READY, "mode") == "file"
end

--- Swaps the installed files for those in `.update` (main.lua last) and
--- deletes the temporary folder. `got`: list of files to swap.
--- Returns (true, no. of files, no. that actually changed).
function Updater.applyStaged(dir, lfs, got)
    version_read = nil
    local tmp = dir .. "/.update"
    table.sort(got, function(a, b)
        if a == "main.lua" then return false elseif b == "main.lua" then return true end
        return a < b
    end)
    local changed = 0
    for _, f in ipairs(got) do
        local data = readFile(tmp .. "/" .. f)
        if data then
            -- 6.6.1: a file equal to the installed one is not written again
            -- (less writing to storage; the swap finishes sooner)
            if readFile(dir .. "/" .. f) ~= data then
                local sub = f:match("^(.*)/[^/]+$")
                if sub then mkdirs(lfs, dir .. "/" .. sub) end
                local ok, we = writeFile(dir .. "/" .. f, data, true)
                if not ok then return nil, f .. ": " .. tostring(we) end
                changed = changed + 1
            end
        end
    end
    -- the downloaded ones only go after the plugin folders are on storage
    Updater.flush(dir, got)
    for _, f in ipairs(got) do os.remove(tmp .. "/" .. f) end
    os.remove(tmp .. "/" .. Updater.READY)
    Updater.cleanTmp(dir, lfs, got)
    return true, #got, changed
end

function Updater.cleanTmp(dir, lfs, got)
    local tmp = dir .. "/.update"
    -- deletes the temporary folder (subfolders first)
    local dirs = {}
    for _, f in ipairs(got) do
        local sub = f:match("^(.*)/[^/]+$")
        while sub do
            dirs[sub] = true
            sub = sub:match("^(.*)/[^/]+$")
        end
    end
    local list = {}
    for d in pairs(dirs) do list[#list + 1] = d end
    table.sort(list, function(a, b) return #a > #b end)
    for _, d in ipairs(list) do pcall(lfs.rmdir, tmp .. "/" .. d) end
    pcall(lfs.rmdir, tmp)
end

--- 7.10.2: files that left the plugin. The update only swaps and creates: without
--- this, the life card would keep showing in Bookshelf.
Updater.RETIRED = { "repouso_lifecal.lua", "repouso_view_life.lua", "bookshelf_modules/repouso_life.lua",
    "repouso_games_ui.lua", "repouso_sudoku.lua", "repouso_schulte.lua", "repouso_ri.lua", -- 7.16 (the games came back in 7.23, in lib/)
    "lib/repouso_gamecat.lua", "lib/repouso_gamecat_ui.lua", "lib/repouso_gamestore.lua", "lib/repouso_graph.lua",
    "lib/repouso_query.lua", "lib/repouso_query_base.lua", "lib/repouso_handnote_layers.lua", -- 7.31
    "icons/hn_barra.svg", -- 7.22: removed in 7.21, stayed on Kindles
    -- 7.34.1: the drawing screen left: handwriting is only in Ink Away
    "lib/repouso_handnote_ui.lua", "lib/repouso_handnote_touch.lua", "lib/repouso_handnote_tools.lua",
    "lib/repouso_handnote_raw.lua", "lib/repouso_handnote_text.lua", "lib/repouso_handnote_view.lua",
    "lib/repouso_handnote_paint.lua", "lib/repouso_standnote.lua", "icons/hn_arquivo.svg", "icons/hn_borracha.svg",
    "icons/hn_desfazer.svg", "icons/hn_formas.svg", "icons/hn_mover.svg", "icons/hn_paginas.svg",
    "icons/hn_refazer.svg", "icons/hn_zoom.svg" }
function Updater.removeRetired(dir)
    for _, f in ipairs(Updater.RETIRED) do os.remove((dir or PLUGIN_DIR) .. "/" .. f) end
end

--- 5.4.1: finishes an interrupted file swap (KOReader crashed in the
--- middle of the update). Runs when the plugin loads. Only acts when the swap had
--- already started:
--- - mark `.update/.pronto` (5.4.1 onwards): everything was downloaded and checked;
--- - without the mark (update made by 5.3.1 or earlier): `main.lua` still
---   in `.update` and `_meta.lua` not (it is among the first swapped and
---   main.lua the last). In a crash during the download, `_meta.lua` is still
---   there and nothing is done: the installed files were not touched.
--- Every .lua still to be swapped must compile. Returns how many it swapped, or nil
--- (and the error, if the swap stopped midway).
function Updater.finishPending(dir, lfs)
    dir = dir or PLUGIN_DIR
    local tmp = dir .. "/.update"
    local has = function(f) local h = io.open(tmp .. "/" .. f, "rb"); if h then h:close(); return true end end
    local marked = has(Updater.READY)
    if not marked and not (has("main.lua") and not has("_meta.lua")) then return nil end
    lfs = lfs or require("libs/libkoreader-lfs")
    local files = {}
    local function walk(rel)
        local path = rel == "" and tmp or (tmp .. "/" .. rel)
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." and name ~= Updater.READY and not name:match("%.novo$") then
                local r = rel == "" and name or (rel .. "/" .. name)
                local mode = lfs.attributes(tmp .. "/" .. r, "mode")
                if mode == "directory" then walk(r) elseif mode == "file" then files[#files + 1] = r end
            end
        end
    end
    walk("")
    for _, f in ipairs(files) do
        if f:match("%.lua$") and loadstring then
            local data = readFile(tmp .. "/" .. f)
            -- empty also compiles: it is a file that did not reach storage
            if not (data and data:find("%S") and loadstring(data, f)) then return nil end
        end
    end
    local ok, err = Updater.applyStaged(dir, lfs, files)
    if not ok then return nil, err end
    return #files
end

--- 7.22.1: the modules moved from the root to lib/. Those from the move that the installed
--- main.lua does not use are removed (main.lua is swapped last: what it says
--- counts). repouso_updater.lua last: if interrupted, the next one finishes.
function Updater.tidy(dir, lfs)
    dir = dir or PLUGIN_DIR
    if not (readFile(dir .. "/repouso_updater.lua") and readFile(dir .. "/lib/repouso_updater.lua")) then return 0 end
    local main = readFile(dir .. "/main.lua")
    if not main or not main:find("%S") then return 0 end
    lfs = lfs or require("libs/libkoreader-lfs")
    local base = main:find("carregar.lua", 1, true) and dir or (dir .. "/lib")
    local names = {}
    for name in lfs.dir(base) do
        if name:match("^repouso_[%w_]+%.lua$") and name ~= "repouso_updater.lua" then names[#names + 1] = name end
    end
    names[#names + 1] = "repouso_updater.lua"
    for _, name in ipairs(names) do os.remove(base .. "/" .. name) end
    if base ~= dir then pcall(lfs.rmdir, base) end
    return #names
end

-- on load (before the rest of the plugin uses the files): finishes an interrupted
-- swap; an error here never stops the plugin from opening
do
    pcall(Updater.removeRetired)
    local ok, n = pcall(Updater.finishPending)
    if ok and n then Updater.finished_pending = n end
    pcall(Updater.tidy)
end

return Updater
