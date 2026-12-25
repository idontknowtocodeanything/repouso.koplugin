--[==[--
7.3: index of the vault links (the Kindle copy), kept in a file
and updated little by little: only rereads notes whose time or size changed.

For each note: { mtime, size, links = [[ ]] targets as written, out = linked
notes (rel), tags = tags
(#etiqueta in the text, including a/b, and tags: of the properties), aliases =
nicknames (aliases: of the properties) }. From these come, in memory: name → notes,
alias → note and who points to each note (backlinks on the spot).

The caller checks first that the Kindle is not locked; Index.refresh
checks again on each chunk. The file is only written when something changed
(temporary file and swap: never left half done).
]==]
local lfs = require("libs/libkoreader-lfs")

local Index = {
    VERSION = 1,
    READ_BYTES = 256 * 1024, -- from each note, only the beginning (like the search)
    CHUNK_FILES = 40,        -- notes read per chunk
    CHUNK_SECS = 0.3,        -- and at most this time per chunk
    CHUNK_GAP = 0.2,         -- s between chunks (the screen responds)
}

-- the index in memory (one vault at a time)
local st = { path = nil, dir = nil, notes = {}, unsaved = false, derived = nil }

local function clock()
    local ok, socket = pcall(require, "socket")
    return ok and socket.gettime and socket.gettime() or os.clock()
end

local function readHead(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or Index.READ_BYTES)
    f:close()
    return s
end

local function title(rel) return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", "")) end
local function parent(rel) return tostring(rel or ""):match("^(.*)/[^/]+$") or "" end

local function low(s) return require("repouso_vaultnav").low(s) end -- 7.24: also "Á" → "á"

--- Forgets the in-memory index (used by tests; the file stays).
function Index.reset()
    st = { path = nil, dir = nil, notes = {}, unsaved = false, derived = nil }
end

--- 7.24: releases the index if nothing is lost by it (the next use reads the file).
function Index.release()
    if not st.path or st.unsaved or Index.busy() then return false end
    Index.reset()
    return true
end

local function texts(t)
    local out = {}
    for _, v in ipairs(type(t) == "table" and t or {}) do if type(v) == "string" then out[#out + 1] = v end end
    return out
end

--- Reads the index stored at `path` (once; `force` reads again).
function Index.load(path, force)
    if not path then return false end
    if st.path == path and not force then return true end
    if st.path and st.path ~= path and st.unsaved then pcall(Index.save) end -- 7.5.1: switch vault ↔ local
    st.path, st.notes, st.dir, st.unsaved, st.derived = path, {}, nil, false, nil
    local chunk = loadfile(path)
    if not chunk then return false end
    if setfenv then setfenv(chunk, {}) end
    local ok, t = pcall(chunk)
    if not ok or type(t) ~= "table" or t.version ~= Index.VERSION or type(t.notes) ~= "table" then return false end
    st.dir = type(t.dir) == "string" and t.dir or nil
    for rel, e in pairs(t.notes) do
        if type(rel) == "string" and type(e) == "table" then
            st.notes[rel] = { mtime = tonumber(e.mtime) or 0, size = tonumber(e.size) or 0, links = texts(e.links),
                out = texts(e.out), tags = texts(e.tags), aliases = texts(e.aliases) }
        end
    end
    -- links came already resolved: only the maps are rebuilt
    st.derived = nil
    -- (7.24: an older index has links with "Á" unresolved: redo, without rereading notes)
    st.resolved = t.fold == 1
    return true
end

---------------------------------------------------------------------------
-- reading a note: links, tags and aliases

local function strip(s)
    s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
    return s
end

-- "[a, b]" → { "a", "b" }; "a, b" → { "a", "b" }
local function splitList(v, by_space)
    local out = {}
    v = strip(v)
    if v == "" then return out end
    v = v:gsub("^%[", ""):gsub("%]$", "")
    for part in v:gmatch("[^,]+") do
        if by_space then
            for p in part:gmatch("%S+") do out[#out + 1] = strip(p) end
        else
            out[#out + 1] = strip(part)
        end
    end
    return out
end

--- The properties (--- … ---) at the start of the text: { tags = {}, aliases = {} } and the rest.
function Index.frontmatter(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    local res = { tags = {}, aliases = {} }
    if text:sub(1, 4) ~= "---\n" then return res, text end
    local t = text .. "\n"
    local stop = t:find("\n%-%-%-[ \t]*\n", 4) or t:find("\n%.%.%.[ \t]*\n", 4)
    if not stop then return res, text end
    local head = text:sub(5, stop)
    local body = t:sub(stop + 1):gsub("^[%-%.]+[ \t]*\n", "", 1)
    local key
    for line in (head .. "\n"):gmatch("(.-)\n") do
        local k, v = line:match("^([%w_%-]+)%s*:%s*(.-)%s*$")
        if k then
            k = k:lower()
            key = (k == "tags" or k == "tag") and "tags" or ((k == "aliases" or k == "alias") and "aliases") or nil
            if key and v ~= "" then
                for _, x in ipairs(splitList(v, key == "tags")) do res[key][#res[key] + 1] = x end
            end
        elseif key then
            local item = line:match("^%s*%-%s+(.-)%s*$")
            if item then
                res[key][#res[key] + 1] = strip(item)
            elseif line:match("%S") then
                key = nil
            end
        end
    end
    return res, body
end

local function addTag(list, seen, t)
    t = tostring(t or ""):gsub("^#", ""):gsub("/+$", "")
    if t == "" or t:match("^[%d/]+$") then return end
    local k = t:lower()
    if not seen[k] then seen[k] = true; list[#list + 1] = t end
end

--- Tags (#etiqueta in the text and tags: of the properties), without repeats.
function Index.tagsOf(text)
    local fm, body = Index.frontmatter(text)
    local out, seen = {}, {}
    for _, t in ipairs(fm.tags) do addTag(out, seen, t) end
    local in_code = false
    for line in (body .. "\n"):gmatch("(.-)\n") do
        if line:match("^%s*```") or line:match("^%s*~~~") then
            in_code = not in_code
        elseif not in_code then
            -- without `assim` code and without [[ligações#título]]
            local l = " " .. require("repouso_markdown").near(line:gsub("`[^`]*`", " "), "]]"):gsub("%[%[.-%]%]", " ")
            for t in l:gmatch("%s#([%w_/%-\128-\255]+)") do addTag(out, seen, t) end
        end
    end
    return out, fm.aliases
end

--- Reads a note (the beginning) and returns the index entry (without out).
function Index.parse(text)
    local Nav = require("repouso_vaultnav")
    local links, seen = {}, {}
    for _, l in ipairs(Nav.links(text)) do
        local k = l.target:lower()
        if not seen[k] then seen[k] = true; links[#links + 1] = l.target end
    end
    local tags, aliases = Index.tagsOf(text)
    local al = {}
    for _, a in ipairs(aliases) do if a ~= "" then al[#al + 1] = a end end
    return { links = links, tags = tags, aliases = al }
end

---------------------------------------------------------------------------
-- maps in memory (rebuilt when something changed, only when someone asks)

local function derive()
    if st.derived then return st.derived end
    local d = { lower = {}, base = {}, alias = {}, inl = {}, tags = nil }
    local rels = {}
    for rel in pairs(st.notes) do rels[#rels + 1] = rel end
    table.sort(rels)
    for _, rel in ipairs(rels) do
        local l = low(rel)
        d.lower[l] = rel
        local b = l:match("([^/]+)$")
        d.base[b] = d.base[b] or {}
        table.insert(d.base[b], rel)
    end
    for _, rel in ipairs(rels) do
        for _, a in ipairs(st.notes[rel].aliases or {}) do
            local k = low(a)
            if d.alias[k] == nil then d.alias[k] = rel end
        end
    end
    st.derived = d
    -- resolves links again (notes changed since last time)
    if not st.resolved then
        for _, rel in ipairs(rels) do
            local e = st.notes[rel]
            local out, seen = {}, {}
            for _, target in ipairs(e.links or {}) do
                local to = Index.resolve(target, rel)
                if to and to ~= rel and not seen[to] then seen[to] = true; out[#out + 1] = to end
            end
            e.out = out
        end
        st.resolved = true
    end
    for _, rel in ipairs(rels) do
        for _, to in ipairs(st.notes[rel].out or {}) do
            if st.notes[to] then
                d.inl[to] = d.inl[to] or {}
                d.inl[to][rel] = true
            end
        end
    end
    return d
end

local function changed()
    st.derived, st.resolved, st.unsaved = nil, false, true
end

---------------------------------------------------------------------------
-- incremental update

--- Is the index up to date with `files` (the Nav index: { [rel] = {mtime, size} })?
function Index.fresh(dir, files)
    if st.dir ~= dir or type(files) ~= "table" then return false end
    for rel, f in pairs(files) do
        local e = st.notes[rel]
        if not e or e.mtime ~= (f.mtime or 0) or e.size ~= (f.size or 0) then return false end
    end
    for rel in pairs(st.notes) do if not files[rel] then return false end end
    return true
end

--- Rereads the notes that changed (time or size), up to `opts.max_files` notes
--- and `opts.max_secs` seconds at a time; `opts.first`: this note before the
--- others; `opts.stop()`: true to stop now. Returns { done, read,
--- pending, changed }. With all up to date and something changed, writes the file.
function Index.update(dir, files, opts)
    opts = opts or {}
    files = files or {}
    local max_files = opts.max_files or Index.CHUNK_FILES
    local max_secs = opts.max_secs or Index.CHUNK_SECS
    local removed = 0
    if st.dir ~= dir then
        st.dir, st.notes = dir, {}
        changed()
    end
    -- those that left the copy
    for rel in pairs(st.notes) do
        if not files[rel] then st.notes[rel] = nil; removed = removed + 1 end
    end
    if removed > 0 then changed() end
    local pending = {}
    for rel, f in pairs(files) do
        local e = st.notes[rel]
        if not e or e.mtime ~= (f.mtime or 0) or e.size ~= (f.size or 0) then pending[#pending + 1] = rel end
    end
    table.sort(pending)
    if opts.first and files[opts.first] then
        for i, rel in ipairs(pending) do
            if rel == opts.first then table.remove(pending, i); table.insert(pending, 1, rel); break end
        end
    end
    local t0, read = clock(), 0
    for _, rel in ipairs(pending) do
        if read >= max_files or (read > 0 and clock() - t0 > max_secs) then break end
        if opts.stop and opts.stop() then break end
        local f = files[rel]
        local text = readHead(dir .. "/" .. rel) or ""
        local e = Index.parse(text)
        e.mtime, e.size, e.out = f.mtime or 0, f.size or 0, {}
        st.notes[rel] = e
        read = read + 1
        changed()
    end
    local left = #pending - read
    if left == 0 and st.unsaved then
        derive()
        Index.save()
    end
    return { done = left == 0, read = read, pending = left, changed = read + removed > 0 }
end

local function ser(v)
    if type(v) == "number" then return string.format("%d", v) end
    if type(v) == "string" then return string.format("%q", v) end
    local parts = {}
    for _, x in ipairs(v) do parts[#parts + 1] = string.format("%q", tostring(x)) end
    return "{" .. table.concat(parts, ",") .. "}"
end

--- Writes the index (only if something changed). Returns true if written.
function Index.save()
    if not st.path or not st.unsaved then return false end
    derive()
    local rows = {}
    for rel, e in pairs(st.notes) do
        rows[#rows + 1] = string.format("[%q]={mtime=%s,size=%s,links=%s,out=%s,tags=%s,aliases=%s},",
            rel, ser(e.mtime or 0), ser(e.size or 0), ser(e.links or {}), ser(e.out or {}), ser(e.tags or {}),
            ser(e.aliases or {}))
    end
    table.sort(rows)
    local data = "return {version=" .. Index.VERSION .. ",fold=1,dir=" .. string.format("%q", tostring(st.dir or ""))
        .. ",notes={\n" .. table.concat(rows, "\n") .. "\n}}\n"
    local d = st.path:match("^(.*)/[^/]*$")
    if d and lfs.attributes(d, "mode") ~= "directory" then
        local acc = d:sub(1, 1) == "/" and "" or "."
        for part in d:gmatch("[^/]+") do
            acc = acc .. "/" .. part
            if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
        end
    end
    local tmp = st.path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    if not f:close() or not ok then os.remove(tmp); return false end
    if not os.rename(tmp, st.path) then os.remove(tmp); return false end
    st.unsaved = false
    Index.writes = (Index.writes or 0) + 1
    return true
end

---------------------------------------------------------------------------
-- queries (the index answers without reading the notes)

--- Which note does [[target]] written in `from_rel` point to? The gitnotes
--- order (exact path from the root, same folder, shortest path),
--- by the name map; last, an alias (aliases:).
function Index.resolve(target, from_rel)
    local d = derive()
    local t = low((tostring(target or ""):gsub("^/+", ""):gsub("%.[mM][dD]$", "")))
    if t == "" then return nil end
    local want = t .. ".md"
    if d.lower[want] then return d.lower[want] end
    local cands = {}
    for _, rel in ipairs(d.base[want:match("([^/]+)$")] or {}) do
        local l = low(rel)
        if l == want or l:sub(-(#want + 1)) == "/" .. want then cands[#cands + 1] = rel end
    end
    if #cands == 0 then return d.alias[t] end
    local here = low(parent(from_rel or ""))
    for _, rel in ipairs(cands) do
        if low(parent(rel)) == here then return rel end
    end
    table.sort(cands, function(a, b)
        if #a ~= #b then return #a < #b end
        return a < b
    end)
    return cands[1]
end

--- The notes pointing to `rel` (list of rels, in name order).
function Index.backlinks(rel)
    local d = derive()
    local out = {}
    for r in pairs(d.inl[rel] or {}) do out[#out + 1] = r end
    table.sort(out)
    return out
end

--- The entry of a note (or nil).
function Index.note(rel) return st.notes[rel] end

--- How many notes the index has.
function Index.count()
    local n = 0
    for _ in pairs(st.notes) do n = n + 1 end
    return n
end

--- Tags with how many notes each has (parents count children:
--- "a" counts notes with "a/b"), in name order: { {tag, count} }.
function Index.tags()
    local d = derive()
    if d.tags then return d.tags end
    local count, shown = {}, {}
    local rels = {}
    for rel in pairs(st.notes) do rels[#rels + 1] = rel end
    table.sort(rels)
    for _, rel in ipairs(rels) do
        local mine = {}
        for _, t in ipairs(st.notes[rel].tags or {}) do
            local acc
            for part in t:gmatch("[^/]+") do
                acc = acc and (acc .. "/" .. part) or part
                local k = acc:lower()
                if not mine[k] then
                    mine[k] = true
                    count[k] = (count[k] or 0) + 1
                    shown[k] = shown[k] or acc
                end
            end
        end
    end
    local list = {}
    for k, n in pairs(count) do list[#list + 1] = { tag = shown[k], count = n, key = k } end
    table.sort(list, function(a, b) return a.key < b.key end)
    d.tags = list
    return list
end

--- Notes with tag `tag` (or one below it: "a" catches "a/b").
function Index.notesWithTag(tag)
    local k = tostring(tag or ""):gsub("^#", ""):lower()
    local out = {}
    if k == "" then return out end
    for rel, e in pairs(st.notes) do
        for _, t in ipairs(e.tags or {}) do
            local l = t:lower()
            if l == k or l:sub(1, #k + 1) == k .. "/" then out[#out + 1] = rel; break end
        end
    end
    table.sort(out, function(a, b)
        local ta, tb = title(a):lower(), title(b):lower()
        if ta ~= tb then return ta < tb end
        return a < b
    end)
    return out
end

---------------------------------------------------------------------------
-- background update, in chunks

local running

--- Updates the index little by little (chunks of CHUNK_FILES notes or CHUNK_SECS
--- seconds, with CHUNK_GAP between them). Stops if the Kindle locks, if a
--- book opens or if the plugin closes. Returns true if it started.
function Index.refresh(plugin, dir, path, done_cb)
    if not dir or not path then return false end
    local now = os.time()
    local Safe = require("repouso_safe")
    if running and Safe.since(running, now) < 120 then return false end
    local function blocked()
        if not plugin or plugin._closed or plugin._suspended or Safe.locking then return true end
        local okr, reading = pcall(function() return plugin.isReading and plugin:isReading() end)
        return okr and reading or false
    end
    if blocked() then return false end
    Index.load(path)
    local UIManager = require("ui/uimanager")
    running = now
    local files
    local function step()
        if blocked() then running = nil; return end
        running = os.time()
        Index.load(path) -- 7.5.1: local note links may have swapped the open index
        -- the note list, once (Nav keeps it for 2 min)
        if not files then
            files = require("repouso_vaultnav").index(dir)
            if Index.fresh(dir, files) then running = nil; return end
            return UIManager:scheduleIn(Index.CHUNK_GAP, step)
        end
        local ok, res = pcall(Index.update, dir, files, { stop = blocked })
        if not ok then
            running = nil
            pcall(function() require("repouso_log").add("aviso", "índice do cofre: " .. tostring(res)) end)
            return
        end
        if res.done then
            running = nil
            if done_cb then pcall(done_cb, res) end
            return
        end
        UIManager:scheduleIn(Index.CHUNK_GAP, step)
    end
    UIManager:scheduleIn(Index.CHUNK_GAP, step)
    return true
end

--- Is it updating in the background?
function Index.busy() return running ~= nil end

--- The path of this plugin's index file.
function Index.pathFor(plugin, is_local)
    local ok, d = pcall(plugin.icsDir, plugin)
    -- 7.5.1: local notes have their own index
    return ok and d and (d .. (is_local and "/local-index.lua" or "/vault-index.lua")) or nil
end

return Index
