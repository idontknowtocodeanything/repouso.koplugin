--[==[--
7.23: the typed note and the handwritten note, in a single note. The notebook
sheet (<icsDir>/maos/<id>.tinta) goes into the note text as a line of its own,
`![[<id>.png]]`: in Obsidian it is the image; here, the ink drawing.

Who owns what is in the setting `handnote_notes`:
  { ["local:Nota.md"] = { sig = "hora:tamanho", ids = { "2026-12-22-213005" } } }
The note file is what counts: if it changed, the sheets are reread; if the
note is gone or the line removed, the sheet returns to the list as "À mão". The
ink is never deleted from here. None of this runs on the lock screen.
7.24: a renamed note (on the Kindle, in Obsidian or over USB) keeps
its sheets: `rename`, `arrived` (after syncing) and `adopt`.
]==]
local HN = require("repouso_handnote")

local HT = {}

HT.KEY = "handnote_notes"
HT.MAX_CACHE = 4 -- drawings ready in memory
HT.MAX_SHOWN = 12 -- drawings per open note (the others, only the name, which opens the sheet)

local function attrs(path)
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l.attributes(path) or nil
end

-- ---------------------------------------------------------------- the text
--- The sheet of this line (`![[id.png]]`, also with the folder or size that
--- Obsidian adds), or nil. Another image, or a line with more text: nil.
function HT.lineId(line)
    return HT.nameId(tostring(line or ""):match("^%s*!%[%[([^%[%]]+)%]%]%s*$"))
end

--- The sheet of a `![[inner]]`, or nil.
function HT.nameId(inner)
    local name = inner and inner:gsub("|.*$", ""):match("([^/]+)%.png%s*$")
    if not name then return nil end
    local tail = name:match("^%d%d%d%d%-%d%d%-%d%d%-%d%d%d%d%d%d(.*)$")
    if tail and (tail == "" or tail:match("^%-%d+$")) then return name end
end

-- 7.26: `![[id.png]]` with text on the same line (typed beside it in Obsidian, "- ![[…]]")
local EMBED = "!%[%[([^%[%]]+)%]%]"

--- The sheets in the text, in order, without repeats (also those with text beside:
--- otherwise "À mão" would not find the ink and would start another sheet).
function HT.ids(text)
    local out, seen = {}, {}
    text = tostring(text or "")
    if not text:find("![[", 1, true) then return out end
    for inner in text:gmatch(EMBED) do
        local id = HT.nameId(inner)
        if id and not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    return out
end

--- The text without the sheet lines in `drop` (and without the blank line that
--- would be left over); the rest stays byte for byte. Returns text and how many removed.
function HT.without(text, drop)
    local lines, n = {}, 0
    for line, nl in tostring(text or ""):gmatch("([^\n]*)(\n?)") do
        if line ~= "" or nl ~= "" then
            local id = HT.lineId(line)
            if id and drop[id] then
                n = n + 1
                lines.gap = #lines > 0 and not lines[#lines]:match("%S") or nil
            elseif lines.gap and not line:match("%S") then
                lines.gap = nil -- only one of the two blank ones
            else
                lines.gap = nil
                if line:find("![[", 1, true) then
                    line = line:gsub(EMBED, function(inner)
                        if drop[HT.nameId(inner) or ""] then n = n + 1; return "" end
                    end)
                end
                lines[#lines + 1] = line .. nl
            end
        end
    end
    if lines.gap then lines[#lines] = nil end -- it was the last: the blank line before it goes too
    return table.concat(lines), n
end

--- 7.26: the text and the sheets at its end (with the blank lines between them).
--- What is typed with the keyboard goes between the two: the ink always stays
--- right below the text. The two together are the previous text, byte for byte.
function HT.split(text)
    text = tostring(text or "")
    if not text:find("![[", 1, true) then return text, "" end
    local cut
    local at = 1
    for line, nl in text:gmatch("([^\n]*)(\n?)") do
        if HT.lineId(line) then cut = cut or at
        elseif line:match("%S") then cut = nil end
        at = at + #line + #nl
    end
    if not cut then return text, "" end
    return text:sub(1, cut - 1), text:sub(cut)
end

--- The text `head` with the sheets `tail` below again (those it has are not repeated).
function HT.join(head, tail)
    local have = {}
    for _, id in ipairs(HT.ids(head)) do have[id] = true end
    if next(have) then tail = HT.without(tail, have) end
    if not tail:match("%S") then return head end
    if not head:match("%S") then return tail end
    return head:gsub("%s+$", "") .. "\n\n" .. tail
end

--- The text right above and right below sheet `id`, up to the neighboring sheet.
--- A sheet not yet in the note goes to the end: only the top one.
function HT.around(text, id)
    local above, below, found = {}, {}, false
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local other = HT.lineId(line)
        if other and found then break end
        if other then
            if other == id then found = true else above = {} end
        else
            local to = found and below or above
            to[#to + 1] = HT.without(line, { [id] = true }) -- a sheet with text beside it: only the text
        end
    end
    return table.concat(above, "\n"), table.concat(below, "\n")
end

-- ---------------------------------------------------------------- who owns it
function HT.maos(plugin) return plugin:icsDir() .. "/maos" end
function HT.key(sc, rel) return (sc.is_local and "local:" or "vault:") .. rel end

--- { sc, rel } of the note of `key`, or nil (without the vault, for example).
function HT.noteOf(plugin, key)
    local space, rel = tostring(key):match("^(%l+):(.+)$")
    if not rel or ("/" .. rel .. "/"):find("/../", 1, true) then return nil end -- "E agora....md" is allowed
    local VN = require("repouso_vaultnotes")
    local sc
    if space == "local" then
        local dir = VN.localDir(plugin)
        sc = dir and { dir = dir, is_local = true }
    elseif space == "vault" then
        sc = VN.scope(plugin, { vault = true })
    end
    return sc and { sc = sc, rel = rel } or nil
end

local function sigOf(path)
    local a = attrs(path)
    if not a or a.mode ~= "file" then return nil end
    return string.format("%d:%d", a.modification or 0, a.size or 0), a.size or 0
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function map(plugin)
    local m = plugin:getSetting(HT.KEY)
    return type(m) == "table" and m or {}
end

local function keep(plugin, m)
    if next(m) == nil then m = nil end
    if plugin.setSoft then plugin:setSoft(HT.KEY, m) else plugin:setSetting(HT.KEY, m) end
end

--- The note's sheets, read from it and stored. `text`: the whole text, if already read.
function HT.learn(plugin, sc, rel, text)
    local path = sc.dir .. "/" .. rel
    local sig, size = sigOf(path)
    local m, key = map(plugin), HT.key(sc, rel)
    if not sig then return {} end
    local e = m[key]
    if type(e) == "table" and e.sig == sig and type(e.ids) == "table" then return e.ids end
    if type(text) ~= "string" or #text ~= size then text = readAll(path) end
    if not text then return type(e) == "table" and e.ids or {} end
    local ids = HT.ids(text)
    if #ids > 0 or e then
        m[key] = #ids > 0 and { sig = sig, ids = ids } or nil
        keep(plugin, m)
    end
    return ids
end

--- id → { key, sc, rel }: the sheets belonging to a note that is on the Kindle.
function HT.owned(plugin)
    local out, keys, m = {}, {}, map(plugin)
    for key in pairs(m) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local note = HT.noteOf(plugin, key)
        if note and sigOf(note.sc.dir .. "/" .. note.rel) then
            note.key = key
            for _, id in ipairs(HT.learn(plugin, note.sc, note.rel)) do out[id] = out[id] or note end
        end
    end
    return out
end

--- The loose sheets (of no note), from oldest to newest.
function HT.loose(plugin)
    local all = HN.list(HT.maos(plugin))
    if #all == 0 or next(map(plugin)) == nil then return all end
    local ok, owned = pcall(HT.owned, plugin)
    if not ok then return all end
    local out = {}
    for _, id in ipairs(all) do if not owned[id] then out[#out + 1] = id end end
    return out
end

--- The sheets of a note that have ink on this Kindle.
function HT.sheets(plugin, sc, rel)
    local mine, out = {}, {}
    for _, id in ipairs(HT.learn(plugin, sc, rel)) do mine[id] = true end
    for _, id in ipairs(HN.list(HT.maos(plugin))) do if mine[id] then out[#out + 1] = id end end
    return out
end

--- Puts the sheets `add` at the end of the note (those missing). true, or nil and
--- error. `had`: the note already existed; if gone (deleted or renamed in
--- Obsidian), it does not come back: the sheets stay loose.
function HT.write(plugin, sc, rel, add, had)
    local VN = require("repouso_vaultnotes")
    local text = readAll(sc.dir .. "/" .. rel)
    if had and not attrs(sc.dir .. "/" .. rel) then return nil, "a nota não está mais no Kindle" end
    if not text and attrs(sc.dir .. "/" .. rel) then return nil, "não deu para ler" end
    local have = {}
    for _, id in ipairs(HT.ids(text)) do have[id] = true end
    for _, id in ipairs(add or {}) do
        if not have[id] then
            local ok, err = VN.append(sc.dir, rel, "![[" .. id .. ".png]]")
            if not ok then return nil, err end
        end
    end
    HT.learn(plugin, sc, rel)
    return true
end

-- ---------------------------------------------------------------- the note was renamed
HT.ADOPT_SECS = 0.4 -- notes read at a time; the rest, next time
local read_sig = {} -- path → time:size of notes already read for nothing (memory only)

--- In the sync process: { [rel] = { sig, ids } } of the notes `rels`
--- (and `more`, from the 2nd round) that arrived, for KOReader to record.
function HT.scan(dir, rels, more)
    local out, all = nil, {}
    for _, list in ipairs({ rels or {}, more or {} }) do for _, rel in ipairs(list) do all[#all + 1] = rel end end
    for _, rel in ipairs(all) do
        local sig = rel:lower():match("%.md$") and sigOf(dir .. "/" .. rel)
        local ids = sig and HT.ids(readAll(dir .. "/" .. rel)) or {}
        if #ids > 0 then out = out or {}; out[rel] = { sig = sig, ids = ids } end
    end
    return out
end

--- After the vault sync: records the sheets of the notes that arrived
--- (`found`, from HT.scan) and looks for those of notes that vanished.
function HT.arrived(plugin, found)
    local ids = {}
    if type(found) == "table" and next(found) then
        local m = map(plugin)
        for rel, e in pairs(found) do
            m["vault:" .. rel] = { sig = e.sig, ids = e.ids }
            for _, id in ipairs(e.ids) do ids[id] = true end
        end
        keep(plugin, m)
    end
    HT.adopt(plugin, ids)
end

--- The sheets of a note that vanished: looks for the note that kept them (was
--- renamed) and records it. Only acts if a note is missing: reads first the one
--- with the same time and size, then the newest, until found, and briefly. If
--- nobody kept them, the note leaves the setting (the sheets stay loose).
--- `known`: sheets already found ({ [id] = true }). Returns how many notes read.
function HT.adopt(plugin, known)
    if require("repouso_safe").locking or (plugin and plugin._suspended) then return 0 end
    local m, lost = map(plugin), {}
    for key, e in pairs(m) do
        local note = HT.noteOf(plugin, key)
        if note and type(e) == "table" and type(e.ids) == "table" and not sigOf(note.sc.dir .. "/" .. note.rel)
            and attrs(note.sc.dir) then
            local l = lost[note.sc.dir] or { sc = note.sc, keys = {}, sigs = {}, want = {} }
            lost[note.sc.dir] = l
            l.keys[#l.keys + 1] = key
            l.sigs[tostring(e.sig)] = true
            for _, id in ipairs(e.ids) do
                -- with no ink here, nothing to follow
                if not (known and known[id]) and attrs(HN.path(HT.maos(plugin), id)) then l.want[id] = true end
            end
        end
    end
    local n = 0
    for dir, l in pairs(lost) do
        local Nav = require("repouso_vaultnav")
        Nav.invalidate()
        local list, cut = {}, false
        for rel, f in pairs(Nav.index(dir)) do
            local sig = string.format("%d:%d", f.mtime or 0, f.size or 0)
            local mine = m[HT.key(l.sc, rel)]
            if mine then -- already recorded (opened after the swap)
                if l.sigs[sig] then for _, id in ipairs(mine.ids or {}) do l.want[id] = nil end end
            elseif rel:lower():match("%.md$") and read_sig[dir .. "/" .. rel] ~= sig then
                list[#list + 1] = { rel = rel, sig = sig, first = l.sigs[sig] or false, mtime = f.mtime or 0 }
            end
        end
        table.sort(list, function(a, b)
            if a.first ~= b.first then return a.first end
            if a.mtime ~= b.mtime then return a.mtime > b.mtime end
            return a.rel < b.rel
        end)
        local okc, socket = pcall(require, "socket")
        local clock = okc and socket.gettime or os.clock
        local t0 = clock()
        for _, it in ipairs(list) do
            if next(l.want) == nil then break end
            if clock() - t0 > HT.ADOPT_SECS then cut = true; break end
            local text = readAll(dir .. "/" .. it.rel)
            n = n + 1
            local ids = HT.ids(text)
            if #ids > 0 then
                HT.learn(plugin, l.sc, it.rel, text)
                for _, id in ipairs(ids) do l.want[id] = nil end
            else
                read_sig[dir .. "/" .. it.rel] = it.sig
            end
        end
        if not cut then
            m = map(plugin)
            for _, key in ipairs(l.keys) do m[key] = nil end
            keep(plugin, m)
        end
    end
    return n
end

--- The note was renamed on the Kindle: the sheets go with it.
function HT.rename(plugin, sc, rel, to)
    local m = map(plugin)
    local e = m[HT.key(sc, rel)]
    if e then
        m[HT.key(sc, rel)], m[HT.key(sc, to)] = nil, e
        keep(plugin, m)
    end
    HT.learn(plugin, sc, to)
end

--- The sheet will be deleted: its line leaves all notes (before the
--- ink: a crash midway leaves the sheet loose, not an empty line).
function HT.drop(plugin, id)
    local VN = require("repouso_vaultnotes")
    pcall(HT.adopt, plugin) -- 7.24: also the one that was renamed
    for key in pairs(map(plugin)) do
        local note = HT.noteOf(plugin, key)
        local path = note and note.sc.dir .. "/" .. note.rel
        local text = path and readAll(path)
        if text then
            local new, n = HT.without(text, { [id] = true })
            if n > 0 and VN.writeFile(path, new) then HT.learn(plugin, note.sc, note.rel) end
        end
    end
end

--- The note left the Kindle: it leaves here (the sheets return to the list).
function HT.forget(plugin, rel)
    local m, gone = map(plugin), false
    for _, space in ipairs({ "local:", "vault:" }) do
        local note = m[space .. rel] and HT.noteOf(plugin, space .. rel)
        if note and not sigOf(note.sc.dir .. "/" .. rel) then m[space .. rel], gone = nil, true end
    end
    if gone then keep(plugin, m) end
end

-- ---------------------------------------------------------------- the drawing
local cache = {} -- newest at the end; who leaves only loses the reference (a window may still show it)
function HT.release() cache = {} end
function HT.cached() return #cache end

--- The ink time (0 without it): the drawing changes, the page count changes.
function HT.stamp(plugin, id)
    local a = attrs(HN.path(HT.maos(plugin), id))
    return a and a.modification or 0
end

--- The written part of the sheet, within w×h; nil without ink. The image is this
--- function's (do not free it).
function HT.picture(plugin, id, w, h)
    if not (plugin and plugin.icsDir) or w < 8 or h < 8 then return nil end
    if require("repouso_safe").locking then return nil end
    local a = attrs(HN.path(HT.maos(plugin), id))
    if not a then return nil end
    local key = table.concat({ id, a.modification or 0, a.size or 0, w, h }, "|")
    for i, c in ipairs(cache) do
        if c.key == key then
            table.insert(cache, table.remove(cache, i))
            return c.bb
        end
    end
    local D = package.loaded["repouso_main"]
    local page = HN.load(HT.maos(plugin), id)
    local bb = page and plugin.HandnoteLock.thumb(page, w, h)
    if not bb then return nil end
    if not (type(D) == "table" and D.low_memory) then
        cache[#cache + 1] = { key = key, bb = bb }
        if #cache > HT.MAX_CACHE then table.remove(cache, 1) end
    end
    return bb
end

--- The drawing in a widget, or nil (no ink, blank or unreadable).
function HT.widget(plugin, id, w, h, dark)
    local ok, bb = pcall(HT.picture, plugin, id, w, h)
    if not ok or not bb then return nil end
    local oki, img = pcall(function()
        return require("ui/widget/imagewidget"):new{
            image = bb,
            image_disposable = false,
            width = bb:getWidth(),
            height = bb:getHeight(),
            scale_factor = 0,
            invert = dark or nil, -- light ink on the dark background
            original_in_nightmode = false,
        }
    end)
    return oki and img or nil
end

-- ---------------------------------------------------------------- Obsidian
-- empty, or a PNG without its end: a crash or full disk cut the image
local function cut(path)
    local f = io.open(path, "rb")
    if not f then return true end
    local head = f:read(4)
    local tail = f:seek("end", -8) and f:read(8)
    f:close()
    return not head or head == "\137PNG" and tail ~= "IEND\174\66\96\130"
end

--- The images of the sheets of the vault notes, for upload: { id, path, sig }.
--- `only`: the single note being synced. A missing image (or older than
--- the ink) is made here. Only reads the setting: also runs in the separate process.
--- `found`: those that just arrived (HT.scan), not yet in the setting.
function HT.images(plugin, only, found)
    local out, seen, keys = {}, {}, {}
    local dir = HT.maos(plugin)
    for key in pairs(map(plugin)) do keys[key] = true end
    for rel in pairs(found or {}) do keys["vault:" .. rel] = true end
    for key in pairs(keys) do
        local note = key:sub(1, 6) == "vault:" and (not only or key == "vault:" .. only) and HT.noteOf(plugin, key)
        local file = note and note.sc.dir .. "/" .. note.rel
        for _, id in ipairs(file and sigOf(file) and HT.ids(readAll(file)) or {}) do
            local ink, png = attrs(HN.path(dir, id)), HN.path(dir, id, ".png")
            if ink and not seen[id] then
                seen[id] = true
                local p = attrs(png)
                if not p or (p.modification or 0) < (ink.modification or 0) or cut(png) then
                    pcall(function()
                        local page = HN.load(dir, id)
                        if page and not HN.empty(page) then
                            require("repouso_handnote_ui").exportPNG(page, png)
                        end
                    end)
                end
                local sig = sigOf(png)
                if sig and not cut(png) then out[#out + 1] = { id = id, path = png, sig = sig } end
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

return HT
