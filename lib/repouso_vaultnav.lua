--[==[--
7.2: browse the Obsidian vault via the copy on the Kindle, without Wi-Fi.

Logic only (no screens), for testing and for the repouso_panels_vault windows:

- index of the copy (names, times and sizes; texts are not read), kept
  for a short time and forgotten on every write or sync;
- folders with note counts and a folder's notes (recent or name);
- search by name and, only when asked, by text (with limits);
- the note's [[ ]] links and the notes pointing to it (only on request),
  with the same resolution order as gitnotes.koplugin: exact path from
  the root, then the note's own folder, then the shortest path;
- day note (folder, format and template of Obsidian's Daily notes plugin);
- pinned and recently opened notes;
- check and uncheck a task box ("- [ ]") by line number.

Nothing here runs on lock: only when you open a window.
]==]
local lfs = require("libs/libkoreader-lfs")

local Nav = {
    CACHE_SECS = 120,          -- the index lasts 2 min (or until a write/sync)
    MAX_PINS = 12,
    MAX_RECENT = 10,
    SEARCH_HITS = 40,          -- search results
    SCAN_FILES = 600,          -- text search and backlinks: up to N notes
    SCAN_BYTES = 256 * 1024,   -- only the beginning of each note
    SCAN_SECS = 8,             -- and at most this time
}

local cache = { dir = nil, at = 0, files = nil }

--- Forgets the index (after writing, deleting or syncing).
function Nav.invalidate()
    cache.dir, cache.at, cache.files = nil, 0, nil
end

local function readHead(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or Nav.SCAN_BYTES)
    f:close()
    return s
end

--- The copy's notes: { [rel] = { mtime, size } }, without the settings.
function Nav.index(dir, now)
    now = now or os.time()
    if cache.files and cache.dir == dir and now - cache.at < Nav.CACHE_SECS and now >= cache.at then
        return cache.files
    end
    local Vault = require("repouso_vault")
    local files = {}
    for rel, e in pairs(Vault.listLocal(dir)) do
        if not Vault.CONFIGS[rel] then files[rel] = e end
    end
    cache.dir, cache.at, cache.files = dir, now, files
    return files
end

--- 7.24: lowercase accented letters too (À–Þ), for links:
--- [[água]] leads to "Água.md". The size in bytes does not change.
function Nav.low(s)
    s = tostring(s or ""):lower()
    if not s:find("\195", 1, true) then return s end
    return (s:gsub("\195([\128-\150\152-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end

local function trimDir(rel)
    return (tostring(rel or ""):gsub("^/+", ""):gsub("/+$", ""))
end

--- "Pasta/Sub" → "Pasta"; "Pasta" → ""
function Nav.parent(rel)
    return tostring(rel or ""):match("^(.*)/[^/]+$") or ""
end

--- "Minha nota.md" → "Minha nota"
function Nav.title(rel)
    return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", ""))
end

local function byName(a, b)
    local la, lb = a.name:lower(), b.name:lower()
    if la ~= lb then return la < lb end
    return a.name < b.name
end

--- A folder of the copy: { dirs = { {name, count} }, notes = { {rel, name, mtime, size} } }.
--- `sort`: "recent" (default: newest first) or "name". Folders, always by name.
function Nav.listDir(files, rel_dir, sort)
    rel_dir = trimDir(rel_dir)
    local prefix = rel_dir == "" and "" or (rel_dir .. "/")
    local dirs, counts, notes = {}, {}, {}
    for rel, e in pairs(files or {}) do
        if rel:sub(1, #prefix) == prefix then
            local rest = rel:sub(#prefix + 1)
            local sub = rest:match("^([^/]+)/")
            if sub then
                if not counts[sub] then counts[sub] = 0; dirs[#dirs + 1] = { name = sub } end
                counts[sub] = counts[sub] + 1
            else
                notes[#notes + 1] = { rel = rel, name = Nav.title(rel), mtime = e.mtime or 0, size = e.size or 0 }
            end
        end
    end
    for _, d in ipairs(dirs) do d.count = counts[d.name] end
    table.sort(dirs, byName)
    if sort == "name" then
        table.sort(notes, byName)
    else
        table.sort(notes, function(a, b)
            if a.mtime ~= b.mtime then return a.mtime > b.mtime end
            return byName(a, b)
        end)
    end
    return { dirs = dirs, notes = notes }
end

--- "Cofre › Projetos › Tese" (current folder last).
function Nav.crumbs(rel_dir, root_name)
    local parts = { root_name or "Cofre" }
    for p in trimDir(rel_dir):gmatch("[^/]+") do parts[#parts + 1] = p end
    return table.concat(parts, " › ")
end

-- unaccented lowercase letters, to compare ("Ação" = "acao")
local ACCENTS = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["é"] = "e", ["ê"] = "e", ["è"] = "e", ["ë"] = "e",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n",
    ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["É"] = "e", ["Ê"] = "e", ["È"] = "e", ["Ë"] = "e",
    ["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
    ["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ç"] = "c", ["Ñ"] = "n",
}
function Nav.fold(s)
    return (tostring(s or ""):gsub("[\195][\128-\191]", function(c) return ACCENTS[c] end):lower())
end

local function clock()
    local ok, socket = pcall(require, "socket")
    return ok and socket.gettime and socket.gettime() or os.time()
end

--- Search. By name always; with `content`, also in the text (the first
--- SCAN_FILES notes, most recent first). Returns { {rel, name, mtime,
--- snippet?, by = "name"|"text"} }, and true if it stopped at a limit.
function Nav.search(dir, files, query, content)
    local q = Nav.fold(query):gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then return {}, false end
    local hits, seen = {}, {}
    local all = {}
    for rel, e in pairs(files or {}) do all[#all + 1] = { rel = rel, name = Nav.title(rel), mtime = e.mtime or 0 } end
    table.sort(all, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return a.rel < b.rel
    end)
    -- name first: those starting with the text before those merely containing it
    local starts, contains = {}, {}
    for _, it in ipairs(all) do
        local n = Nav.fold(it.name)
        if n:sub(1, #q) == q then starts[#starts + 1] = it
        elseif n:find(q, 1, true) or Nav.fold(it.rel):find(q, 1, true) then contains[#contains + 1] = it end
    end
    for _, list in ipairs({ starts, contains }) do
        for _, it in ipairs(list) do
            if #hits >= Nav.SEARCH_HITS then return hits, true end
            it.by = "name"
            hits[#hits + 1] = it
            seen[it.rel] = true
        end
    end
    if not content then return hits, false end
    local t0, scanned = clock(), 0
    for _, it in ipairs(all) do
        if not seen[it.rel] then
            scanned = scanned + 1
            if scanned > Nav.SCAN_FILES or clock() - t0 > Nav.SCAN_SECS or #hits >= Nav.SEARCH_HITS then
                return hits, true
            end
            local text = readHead(dir .. "/" .. it.rel)
            if text then
                -- without accent differences, the position holds in the original text;
                -- with them, the snippet comes from the unaccented text
                local src = text
                local plain_q = tostring(query):lower():gsub("^%s+", ""):gsub("%s+$", "")
                local pos = text:lower():find(plain_q, 1, true)
                local qlen = #plain_q
                if not pos then
                    src = Nav.fold(text)
                    pos, qlen = src:find(q, 1, true), #q
                end
                if pos then
                    local a = math.max(1, pos - 40)
                    local snip = src:sub(a, pos + qlen + 60):gsub("%s+", " ")
                    snip = snip:gsub("^[\128-\191]+", ""):gsub("[\192-\255][\128-\191]*$", "")
                    it.by, it.snippet = "text", (a > 1 and "…" or "") .. snip .. "…"
                    hits[#hits + 1] = it
                end
            end
        end
    end
    return hits, false
end

--- The text's [[ ]] links, in order and without repeats:
--- { {target = "Nota", heading = "Título"|nil, label = "what appears"} }.
--- Ignores code blocks and ![[ ]] (attachments and images) that are not notes.
Nav.ATTACH = {}
for e in
    ("png jpg jpeg gif bmp svg webp avif heic pdf mp3 wav m4a ogg flac webm mp4 mov mkv ogv 3gp canvas excalidraw "
        .. "base"):gmatch(
        "%S+"
    )
do
    Nav.ATTACH[e] = true
end

function Nav.links(text)
    local out, seen = {}, {}
    local in_code = false
    for line in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
        if line:match("^%s*```") or line:match("^%s*~~~") then
            in_code = not in_code
        elseif not in_code then
            for bang, inner in require("repouso_markdown").near(line, "]]"):gmatch("(!?)%[%[(.-)%]%]") do
                local target, alias = inner:match("^(.-)|(.*)$")
                target = (target or inner):gsub("\\$", "") -- 7.24: "[[nota\|apelido]]" in a table
                local name, heading = target:match("^(.-)#(.*)$")
                name = (name or target):gsub("^%s+", ""):gsub("%s+$", "")
                -- 7.3: ![[Nota]] (embedded note) is also a link; only
                -- attachments (image, pdf, audio…) are left out
                local ext = name:lower():match("%.(%w+)$")
                local is_note = bang == "" or not ext or ext == "md" or not Nav.ATTACH[ext]
                if name ~= "" and is_note and not seen[name:lower() .. "#" .. (heading or "")] then
                    seen[name:lower() .. "#" .. (heading or "")] = true
                    out[#out + 1] = {
                        target = name,
                        heading = heading ~= "" and heading or nil,
                        label = (alias and alias ~= "") and alias
                            or (heading and heading ~= "" and (name .. " › " .. heading) or name),
                    }
                end
            end
        end
    end
    return out
end

--- Which note of the copy does [[target]] (written in note `from_rel`) point to?
--- Returns the rel or nil. Case does not count.
function Nav.resolve(files, target, from_rel)
    local t = Nav.low((tostring(target or ""):gsub("^/+", ""):gsub("%.[mM][dD]$", "")))
    if t == "" then return nil end
    local want = t .. ".md"
    -- 1. exact path from the root
    for rel in pairs(files or {}) do
        if Nav.low(rel) == want then return rel end
    end
    -- only the name (or the end of the path) matches
    local cands = {}
    for rel in pairs(files or {}) do
        local l = Nav.low(rel)
        if l == want or l:sub(-(#want + 1)) == "/" .. want then cands[#cands + 1] = rel end
    end
    if #cands == 0 then return nil end
    -- 2. in the same folder as the pointing note
    local here = Nav.low(Nav.parent(from_rel or ""))
    for _, rel in ipairs(cands) do
        if Nav.low(Nav.parent(rel)) == here then return rel end
    end
    -- 3. the shortest path
    table.sort(cands, function(a, b)
        if #a ~= #b then return #a < #b end
        return a < b
    end)
    return cands[1]
end

--- Notes pointing to `rel` (without an up-to-date index, reads the notes: only on request).
--- Returns { {rel, name, mtime} } and true if it stopped at a limit.
function Nav.backlinks(dir, files, rel)
    -- 7.3: with the link index up to date, immediately (without reading the notes)
    local okI, Index = pcall(require, "repouso_vaultindex")
    if okI and Index.fresh(dir, files) then
        local out = {}
        for _, r in ipairs(Index.backlinks(rel)) do
            local e = files[r]
            out[#out + 1] = { rel = r, name = Nav.title(r), mtime = e and e.mtime or 0 }
        end
        table.sort(out, function(a, b)
            if a.mtime ~= b.mtime then return a.mtime > b.mtime end
            return a.rel < b.rel
        end)
        return out, false
    end
    local title = Nav.low(Nav.title(rel))
    local path_no_ext = Nav.low((rel:gsub("%.[mM][dD]$", "")))
    local all = {}
    for r, e in pairs(files or {}) do
        if r ~= rel then all[#all + 1] = { rel = r, name = Nav.title(r), mtime = e.mtime or 0 } end
    end
    table.sort(all, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return a.rel < b.rel
    end)
    local out, t0 = {}, clock()
    for i, it in ipairs(all) do
        if i > Nav.SCAN_FILES or clock() - t0 > Nav.SCAN_SECS then return out, true end
        local text = readHead(dir .. "/" .. it.rel)
        -- cheap shortcut: the name must appear in the text
        if text and Nav.low(text):find(title, 1, true) then
            for _, l in ipairs(Nav.links(text)) do
                local lt = Nav.low(l.target):gsub("%.md$", "")
                if (lt == title or lt == path_no_ext or lt:sub(-(#title + 1)) == "/" .. title)
                    and Nav.resolve(files, l.target, it.rel) == rel then
                    out[#out + 1] = it
                    break
                end
            end
        end
    end
    return out, false
end

--- The text's headings (#), in order: { {level, text} } (outside code blocks).
function Nav.headings(text)
    local out, in_code = {}, false
    for line in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
        if line:match("^%s*```") or line:match("^%s*~~~") then
            in_code = not in_code
        elseif not in_code then
            local hashes, h = line:match("^%s*(#+)%s+(.-)%s*#*%s*$")
            if hashes and #hashes <= 6 and h ~= "" then out[#out + 1] = { level = #hashes, text = h } end
        end
    end
    return out
end

--- Checks or unchecks the box on line `n` (counted in the whole text). Only
--- "[ ]" and "[x]"/"[X]" are boxes. Returns the new text and whether it is done,
--- or nil if the line is not a box.
function Nav.toggleTask(text, n)
    local lines = {}
    for line in (tostring(text or ""):gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    -- the text's final "\n" becomes one extra empty line: remove it
    if lines[#lines] == "" then lines[#lines] = nil end
    local line = lines[n]
    if not line then return nil end
    local pre, mark, post = line:match("^(%s*[-*+]%s+%[)(.)(%].*)$")
    if not pre then pre, mark, post = line:match("^(%s*%d+[.)]%s+%[)(.)(%].*)$") end
    if not pre or not (mark == " " or mark == "x" or mark == "X") then return nil end
    local done = mark == " "
    lines[n] = pre .. (done and "x" or " ") .. post
    return table.concat(lines, "\n") .. "\n", done
end

--- How many lines the properties header (--- … ---) takes at the start
--- of the text (0 without it): add to the line number counted without it.
function Nav.frontLines(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    local body = require("repouso_vaultnotes").body(text)
    if body == text then return 0 end
    local _, a = text:gsub("\n", "")
    local _, b = body:gsub("\n", "")
    return a - b
end

--- Pins or unpins `rel` in the list (pinned first, in the order they
--- were pinned). Returns the new list and whether it ended up pinned.
function Nav.togglePin(list, rel)
    local out, found = {}, false
    for _, r in ipairs(type(list) == "table" and list or {}) do
        if r == rel then found = true elseif type(r) == "string" then out[#out + 1] = r end
    end
    if not found then
        if #out >= Nav.MAX_PINS then table.remove(out, 1) end
        out[#out + 1] = rel
    end
    return out, not found
end

--- Puts `rel` at the start of the recently opened (no repeats, up to MAX_RECENT).
function Nav.touchRecent(list, rel)
    local out = { rel }
    for _, r in ipairs(type(list) == "table" and list or {}) do
        if r ~= rel and type(r) == "string" and #out < Nav.MAX_RECENT then out[#out + 1] = r end
    end
    return out
end

--- Only those still in the copy: { {rel, name, mtime} }.
function Nav.existing(files, list)
    local out = {}
    for _, r in ipairs(type(list) == "table" and list or {}) do
        local e = files and files[r]
        if e then out[#out + 1] = { rel = r, name = Nav.title(r), mtime = e.mtime or 0, size = e.size or 0 } end
    end
    return out
end

--- Replaces {{date}}, {{time}}, {{title}} and {{date:FORMATO}} of an Obsidian template.
function Nav.fillTemplate(tpl, title, now)
    local Plugins = require("repouso_plugins")
    now = now or os.time()
    local s = tostring(tpl or "")
    s = s:gsub("{{%s*date:([^}]-)%s*}}", function(f) return Plugins.momentFormat(f, now) end)
    s = s:gsub("{{%s*time:([^}]-)%s*}}", function(f) return Plugins.momentFormat(f, now) end)
    s = s:gsub("{{%s*date%s*}}", function() return os.date("%Y-%m-%d", now) end)
    s = s:gsub("{{%s*time%s*}}", function() return os.date("%H:%M", now) end)
    s = s:gsub("{{%s*title%s*}}", function() return tostring(title or "") end)
    return s
end

--- Today's note (from Obsidian's Daily notes plugin: folder, format and
--- template, if the template is in the copy). Creates if missing. Returns the rel and
--- whether it was just created, or nil, error.
function Nav.daily(dir, now)
    now = now or os.time()
    local Plugins = require("repouso_plugins")
    local cfg = Plugins.dailyConfig(dir)
    local name = Plugins.momentFormat(cfg.format, now):gsub("^/+", "")
    if name == "" or name:find("..", 1, true) then name = os.date("%Y-%m-%d", now) end
    local rel = (cfg.folder ~= "" and (cfg.folder .. "/") or "") .. name .. ".md"
    if lfs.attributes(dir .. "/" .. rel, "mode") == "file" then return rel, false end
    local body
    local raw = readHead(dir .. "/.obsidian/daily-notes.json", 64 * 1024)
    local tpl = raw and raw:match('"template"%s*:%s*"(.-)"')
    if tpl and tpl ~= "" then
        tpl = tpl:gsub("\\/", "/"):gsub("^/+", "")
        if not tpl:lower():match("%.md$") then tpl = tpl .. ".md" end
        local t = not tpl:find("..", 1, true) and readHead(dir .. "/" .. tpl, 64 * 1024)
        if t then body = Nav.fillTemplate(t, Nav.title(rel), now) end
    end
    local VN = require("repouso_vaultnotes")
    body = body or VN.template(Nav.title(rel), now, dir)
    local ok, err = VN.writeFile(dir .. "/" .. rel, body)
    if not ok then return nil, err end
    Nav.invalidate()
    return rel, true
end

return Nav
