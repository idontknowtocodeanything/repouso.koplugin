--[[--
6.6.1: Obsidian notes on the Kindle (Notes page of the panel).

Reads and writes the vault copy on the Kindle (the "Cofre do Obsidian" folder).
Sync (repouso_vault.lua) takes what was noted here to
Obsidian and brings what changed there. Two forms, chosen in the menu:

- **a single note** (`obsidian_note`): the page shows the note; "Anotar"
  appends the text to its end, with no date or time;
- **a folder** (the whole vault or a subfolder): the page lists the
  most recent notes; "+ Nova nota" creates one.

Every write is all or nothing (temporary file and rename): the
Kindle never ends up with half a note. Nothing here runs on lock.
]]
local lfs = require("libs/libkoreader-lfs")

local VaultNotes = {
    MAX_LIST = 12,           -- notes on the page (the most recent)
    MAX_READ = 512 * 1024,   -- larger notes: only the beginning in the window
    MAX_EDIT = 48 * 1024,    -- above this, only "Anotar" (the Kindle keyboard gets slow)
    TAIL_BYTES = 4096,       -- huge note: read only the end to append
    VIEW_BLOCKS = 150,       -- 7.0: paragraphs in the page's reading area (the rest, on opening)
    -- 7.0: the note chosen on the page and the part seen: { rel, page, mtime }
    -- (memory only: gone when KOReader restarts)
    view = {},
}

-- 6.6.2: weekday names for each day's title in the note (not depending on the
-- system language, which on the Kindle is usually English)

local function readAll(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or "*a")
    f:close()
    return s
end

local function mkdirs(path)
    local acc = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
    end
end

--- Writes all or nothing. Returns true or nil, error.
--- 7.24: `from`: a file that comes before `data` (copied in chunks).
function VaultNotes.writeFile(path, data, from)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, tostring(err) end
    local ok, werr = true, nil
    if from then
        local src = io.open(from, "rb")
        local left = src and src:seek("end")
        ok = left and src:seek("set") and true
        while ok and left > 0 do
            local part = src:read(math.min(left, 65536))
            if not part then ok = false; break end
            left = left - #part
            ok, werr = f:write(part)
        end
        if src then src:close() end
    end
    if ok then ok, werr = f:write(data) end
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end -- 7.19: a power cut does not truncate the note
    local okc = f:close()
    if not ok or not okc then os.remove(tmp); return nil, tostring(werr or "falha ao gravar") end
    -- the rename replaces the old note at once (without an instant
    -- where it does not exist); only if the system refuses, delete first
    local okr, rerr = os.rename(tmp, path)
    if not okr and from then -- without the rename: only append, delete nothing
        os.remove(tmp)
        f = io.open(path, "ab")
        okr = f and f:write(data)
        okr = f and f:close() and okr
        if not okr then return nil, tostring(rerr) end
    end
    if not okr then
        os.remove(path)
        okr, rerr = os.rename(tmp, path)
    end
    if not okr then -- the old one is already gone: write directly, so the text is not lost
        f = io.open(path, "wb")
        okr = f and f:write(data)
        okr = f and f:close() and okr
        if not okr then return nil, tostring(rerr) end -- the text stays in the temporary file
        os.remove(tmp)
    end
    if dir then pcall(Safe.syncDirs, { [dir] = true }) end
    -- 7.3.3: the note list (kept for 2 min) is reread now: the saved note moves up
    pcall(function() require("repouso_vaultnav").invalidate() end)
    pcall(function() require("repouso_plugins").invalidate() end) -- 7.22.1: the day note's tasks, on the panel
    return true
end

--- Where the notes are: { dir, note (file name or nil), cloud } or nil.
--- 7.4: local notes (Kindle only, never synced): koreader/repouso/notas
function VaultNotes.localDir(plugin)
    local base = plugin and plugin.icsDir and plugin:icsDir()
    if type(base) ~= "string" then return nil end
    local dir = base:gsub("/+$", "") .. "/notas"
    if not VaultNotes._local_made then
        if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(base); lfs.mkdir(dir) end
        VaultNotes._local_made = lfs.attributes(dir, "mode") == "directory"
    end
    VaultNotes._local_dir = dir
    return dir
end

--- 7.4: which section of the Notes page is open: "local" or "vault" (the
--- Obsidian vault, if any; with no vault, always "local").
function VaultNotes.space(plugin)
    local v = plugin and plugin:getSetting("obsidian_vault")
    if type(v) ~= "string" or v == "" then return "local" end
    return plugin:getSetting("notes_space") == "local" and "local" or "vault"
end

--- The notes folder of the open section. `opts.vault`: always the vault (nil with no
--- vault). Local notes have neither a single note nor a server.
function VaultNotes.scope(plugin, opts)
    if not (opts and opts.vault) and VaultNotes.space(plugin) == "local" then
        local ld = VaultNotes.localDir(plugin)
        return ld and { dir = ld, is_local = true } or nil
    end
    local dir = plugin and plugin:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then return nil end
    local note = plugin:getSetting("obsidian_note")
    -- 7.0.4: the note may be in a vault subfolder ("Diário/Kindle.md")
    if type(note) ~= "string" or not note:lower():match("%.md$") or note:find("..", 1, true) then note = nil end
    local cloud = plugin.vaultCloudRef and plugin:vaultCloudRef() or nil
    return { dir = (dir:gsub("/+$", "")), note = note, cloud = cloud }
end

--- "pasta/Minha nota.md" → "Minha nota"
function VaultNotes.title(rel)
    return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", ""))
end

--- 7.23: the date in the file name (which does not accept "/") as it is read:
--- "2026-12-24" or "24-12-2026" → "24/12/2026".
function VaultNotes.shown(name)
    local s = tostring(name or "")
    s = s:gsub("%f[%d](%d%d%d%d)%-(%d%d)%-(%d%d)%f[%D]", "%3/%2/%1")
    return (s:gsub("%f[%d](%d%d)%-(%d%d)%-(%d%d%d%d)%f[%D]", "%1/%2/%3"))
end

--- Strips the properties header (--- … ---) from the start of the note.
function VaultNotes.body(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text:sub(1, 4) == "---\n" then
        local stop = text:find("\n%-%-%-%s*\n", 4)
        if stop then
            local after = text:find("\n", stop + 1)
            text = after and text:sub(after + 1) or ""
        end
    end
    return text
end

--- A Markdown line as plain text ("- [ ] x" → "○ x").
function VaultNotes.plain(line)
    local s = tostring(line or "")
    s = s:gsub("^%s*[-*+]%s+%[[xX]%]%s*", "✓ "):gsub("^%s*[-*+]%s+%[ %]%s*", "○ ")
    s = s:gsub("^%s*[-*+]%s+", "• "):gsub("^#+%s*", "")
    local Md = require("repouso_markdown")
    s = Md.back(Md.near(s):gsub("%[%[([^%]|]-)|([^%]]-)%]%]", "%2"):gsub("%[%[([^%]]-)%]%]", "%1"))
    s = s:gsub("%*%*(.-)%*%*", "%1"):gsub("==(.-)==", "%1")
    return s
end

--- Blocks to show: { text, heading = true|nil } (blank lines separate).
--- 7.2: task boxes carry `task` ("open"/"done") and `line` (the line
--- in the whole text, counting the properties header), so that a tap
--- in the reading area marks the task. 7.23: the handwritten sheet carries `hand` (the id).
function VaultNotes.blocks(text)
    local out = {}
    local body = VaultNotes.body(text)
    local offset = 0
    if body ~= tostring(text or ""):gsub("\r\n", "\n") then
        offset = require("repouso_vaultnav").frontLines(text)
    end
    local n = 0
    for line in (body .. "\n"):gmatch("(.-)\n") do
        n = n + 1
        local heading = line:match("^#+%s") ~= nil
        local mark = line:match("^%s*[-*+]%s+%[(.)%]") or line:match("^%s*%d+[.)]%s+%[(.)%]")
        local task = (mark == " " and "open") or ((mark == "x" or mark == "X") and "done") or nil
        local hand = line:find("![[", 1, true) and require("repouso_handtext").lineId(line) or nil
        local p = hand and require("repouso_i18n").T("Nota à mão") or VaultNotes.plain(line):gsub("%s+$", "")
        -- 7.6.6: an indented line that is not a list item continues the item above
        local cont = not heading
                and line:match("^%s+%S")
                and not line:match("^%s*[-*+]%s")
                and not line:match("^%s*%d+[.)]%s")
            or nil
        if p:match("%S") then
            out[#out + 1] = {
                text = p,
                heading = heading or nil,
                task = task,
                line = task and (offset + n) or nil,
                cont = cont and true or nil,
                hand = hand,
            }
        end
    end
    return out
end

--- 7.2: checks or unchecks the box on line `line` (of the whole text) and writes.
--- Returns true and whether it ended up done, or nil, error. Huge notes are left out
--- (only their beginning is read).
function VaultNotes.toggleTask(dir, rel, line)
    local a = lfs.attributes(dir .. "/" .. rel)
    if not a or a.mode ~= "file" then return nil, "a nota não está no Kindle" end
    if (a.size or 0) > VaultNotes.MAX_READ then return nil, "nota grande demais" end
    local text = readAll(dir .. "/" .. rel)
    if not text then return nil, "não deu para ler" end
    local new, done = require("repouso_vaultnav").toggleTask(text:gsub("\r\n", "\n"), tonumber(line) or 0)
    if not new then return nil, "a linha não é mais uma caixa" end
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, new)
    if not ok then return nil, err end
    return true, done
end

--- The folder's notes, most recent first: { rel, name, mtime, size }.
function VaultNotes.list(dir, max)
    local Vault = require("repouso_vault")
    -- 7.3: the same index as the vault browser (2 min; forgotten on each
    -- change): the panel does not walk the whole vault on every redraw
    local okn, files = pcall(function() return require("repouso_vaultnav").index(dir) end)
    if not okn or type(files) ~= "table" then files = Vault.listLocal(dir) end
    local list = {}
    -- 7.0.4: TaskNotes tasks go on the Tasks page, not here
    local tasks_dir
    pcall(function()
        local f = require("repouso_tasknotes").config(dir).tasksFolder
        if type(f) == "string" and f:gsub("^/+", ""):gsub("/+$", "") ~= "" then
            tasks_dir = f:gsub("^/+", ""):gsub("/+$", "") .. "/"
        end
    end)
    for rel, e in pairs(files) do
        if not Vault.CONFIGS[rel] and not (tasks_dir and rel:sub(1, #tasks_dir) == tasks_dir) then
            list[#list + 1] = { rel = rel, name = VaultNotes.title(rel), mtime = e.mtime or 0, size = e.size or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return a.rel < b.rel
    end)
    local total = #list
    for i = #list, (max or VaultNotes.MAX_LIST) + 1, -1 do list[i] = nil end
    return list, total
end

--- Note text (or nil). Huge notes: only the beginning.
function VaultNotes.read(dir, rel)
    return readAll(dir .. "/" .. rel, VaultNotes.MAX_READ)
end

--- 7.26: the same, but for a huge note, the end (where you add and where the handwritten sheet is).
function VaultNotes.readEnd(dir, rel)
    local path = dir .. "/" .. rel
    if (lfs.attributes(path, "size") or 0) <= VaultNotes.MAX_READ then return VaultNotes.read(dir, rel) end
    local f = io.open(path, "rb")
    if not f then return nil end
    f:seek("end", -4 * VaultNotes.TAIL_BYTES)
    local s = f:read("*a")
    f:close()
    return s and s:gsub("^[^\n]*\n", "", 1) or nil
end

--- 7.23: what "Anotar" appends: only the text, no date or time.
function VaultNotes.entry(text)
    local t = tostring(text or ""):gsub("\r\n", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return t ~= "" and t .. "\n" or nil
end

local function isItem(line) return line:match("^%s*[-*+]%s") ~= nil or line:match("^%s*%d+[.)]%s") ~= nil end

--- What goes after `cur` (the current text, or just its end): a blank
--- line and the entry (a list item continues the list above).
function VaultNotes.addition(cur, entry)
    if cur == "" then return entry end
    local pre = cur:sub(-1) ~= "\n" and "\n" or ""
    local above = cur:gsub("%s+$", ""):match("([^\n]*)$")
    local together = isItem(entry) and isItem(above)
    if not together and not (cur .. pre):match("\n\n$") then pre = pre .. "\n" end
    return pre .. entry
end

--- Appends an entry to the end of the note text (creates the note if missing). Returns true or nil, error.
function VaultNotes.append(dir, rel, text, now)
    local entry = VaultNotes.entry(text)
    if not entry then return nil, "anotação vazia" end
    local path = dir .. "/" .. rel
    local a = lfs.attributes(path)
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        -- huge note: read only the end and copy the rest in chunks (7.24: a failure midway does not break it)
        local f, err = io.open(path, "rb")
        if not f then return nil, tostring(err) end
        f:seek("end", -VaultNotes.TAIL_BYTES)
        local tail = f:read("*a") or ""
        f:close()
        return VaultNotes.writeFile(path, VaultNotes.addition(tail, entry), path)
    end
    local cur = readAll(path)
    if not cur and a then return nil, "não deu para ler" end -- the note exists: do not replace it with an empty one
    if not cur then cur = VaultNotes.template(VaultNotes.title(rel), now, dir) end
    -- 7.26: the text goes above the handwritten sheets at the end: the ink continues right below it
    local HT = require("repouso_handtext")
    local head, sheets = cur, ""
    if not HT.lineId((entry:gsub("%s+$", ""))) then head, sheets = HT.split(cur) end
    return VaultNotes.writeFile(path, head .. VaultNotes.addition(head, entry) .. (sheets ~= "" and "\n" .. sheets or ""))
end

--- 6.6.2: the start of a new note (properties that Obsidian shows
--- and the title). The date, only in the properties (and as dd/mm/aaaa).
--- 7.25: in local notes (`dir` is their folder), only the title: it is Obsidian that
--- reads the properties, and these notes do not go there.
function VaultNotes.template(name, now, dir)
    local head = "# " .. VaultNotes.shown(name) .. "\n"
    if dir and dir == VaultNotes._local_dir then return head end
    return "---\ncriada: " .. os.date("%d/%m/%Y", now or os.time()) .. "\norigem: Kindle\ntags:\n  - kindle\n---\n\n"
        .. head
end

--- File name safe for the Kindle card (FAT32) and for Obsidian.
--- `max`: up to how many bytes (80; on Rename, more: nothing of the old name is lost).
function VaultNotes.safeName(title, max)
    max = max or 80
    local t = tostring(title or ""):gsub("[%c]", " "):gsub('[\\/:%*%?"<>|#%^%[%]]', " ")
    t = t:gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if #t > max then
        while max > 0 and (t:byte(max + 1) or 0) >= 0x80 and t:byte(max + 1) < 0xC0 do max = max - 1 end -- whole character
        t = t:sub(1, max):gsub("[%s%.]+$", "")
    end
    return t
end

--- Creates a new note at the folder root (7.2: or in the subfolder `sub`).
--- Returns the relative path or nil, error.
--- `make(nome)`: its text (without it, only the title).
function VaultNotes.create(dir, title, now, sub, make)
    local name = VaultNotes.safeName(title)
    if name == "" then name = "Anotação " .. os.date("%d-%m-%Y", now or os.time()) end
    sub = tostring(sub or ""):gsub("^/+", ""):gsub("/+$", "")
    if sub:find("..", 1, true) then sub = "" end
    local pre = sub ~= "" and (sub .. "/") or ""
    local rel = pre .. name .. ".md"
    local i = 2
    while lfs.attributes(dir .. "/" .. rel, "mode") do
        rel = string.format("%s%s %d.md", pre, name, i)
        i = i + 1
    end
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, (make or VaultNotes.template)(name, now, dir))
    if not ok then return nil, err end
    return rel
end

--- 7.29: creates the note with the typed text: line 1 gives the title. If it is long or is a list
--- item, the name comes from it, and it also stays whole in the text.
function VaultNotes.createFrom(dir, text, now, sub)
    text = tostring(text or ""):gsub("\r\n?", "\n"):gsub("^%s*\n", ""):gsub("%s+$", "")
    local first, rest = text:match("^([^\n]*)\n?(.*)$")
    local plain = first:gsub("^%s*#+%s+", "")
    local line = plain:gsub("^%s*[-*+]%s+", "")
    -- 7.30: "1. arroz" is only an item if a 2 (or another 1) follows: "2026. Um ano" is a title
    local num, dot = first:match("^%s*(%d+)([.)])%s+%S")
    for n, d in ("\n" .. rest):gmatch("\n%s*(%d+)([.)])%s") do
        if num and d == dot and (tonumber(n) == tonumber(num) or tonumber(n) == num + 1) then
            line = plain:gsub("^%s*%d+[.)]%s+", "")
            break
        end
    end
    line = line:gsub("^%[.%]%s+", "")
    local whole, name = VaultNotes.safeName(line, 1000), VaultNotes.safeName(line)
    if not name:match("[%w\128-\255]") then name = "" end -- only symbols: the date gives the name
    local keep = line ~= plain or name ~= whole
    if name ~= whole and #name > 0 then name = name:match("^(.*%S)%s+%S*$") or name end -- no split words
    return VaultNotes.create(dir, name, now, sub, function(final, ...)
        local head = VaultNotes.template(final, ...)
        if not keep and plain:find("[^#%s]") then -- 7.30: only "#": the date is the title
            local own = "# " .. VaultNotes.shown(final) .. "\n"
            head = head:sub(1, -#own - 1) .. "# " .. plain:match("^%s*(.-)%s*$") .. "\n"
        end
        local body = keep and text or rest:gsub("^%s*\n", "")
        return head .. (body:match("%S") and "\n" .. body .. "\n" or "")
    end)
end

--- Replaces the whole note text (Edit). Returns true or nil, error.
function VaultNotes.save(dir, rel, text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text ~= "" and text:sub(-1) ~= "\n" then text = text .. "\n" end
    return VaultNotes.writeFile(dir .. "/" .. rel, text)
end

--- 7.0.4: deletes the note from the Kindle; with a server, it joins the list of what
--- gets removed there on the next sync (`deletes`: the list file).
--- 7.24: `renames`: if it was renamed and the server still has the old one, that
--- is the one removed there. Returns true or nil, error.
function VaultNotes.remove(dir, rel, deletes, renames)
    if type(rel) ~= "string" or rel == "" or rel:find("..", 1, true) then return nil, "nota inválida" end
    local path = dir .. "/" .. rel
    if lfs.attributes(path, "mode") == "file" then
        local ok, err = os.remove(path)
        if not ok then return nil, tostring(err) end
    end
    if deletes then
        local Vault, done = require("repouso_vault"), {}
        Vault.queueDelete(deletes, rel)
        for _, e in ipairs(renames and Vault.loadRenames(renames) or {}) do
            if e.to == rel then Vault.queueDelete(deletes, e.from); done[e.from] = rel end
        end
        if renames then Vault.dropRenames(renames, done) end
    end
    if VaultNotes.view.rel == rel then VaultNotes.view = {} end
    return true
end

--- Can it open in the keyboard for editing? (large notes: only Anotar)
function VaultNotes.editable(dir, rel)
    local a = lfs.attributes(dir .. "/" .. rel)
    return not a or (a.size or 0) <= VaultNotes.MAX_EDIT
end

--- 7.0: the note for the Notes page's reading area: the name, the
--- paragraphs (up to VIEW_BLOCKS: the end, in a running-entries note, or the beginning)
--- and the part you left open (if the note has not changed since).
function VaultNotes.viewData(dir, rel, from_end)
    local text = VaultNotes.read(dir, rel)
    local a = lfs.attributes(dir .. "/" .. rel)
    local blocks = VaultNotes.blocks(text or "")
    local cut_before, cut_after = false, false
    local n = #blocks
    if n > VaultNotes.VIEW_BLOCKS then
        local keep = {}
        local first = from_end and (n - VaultNotes.VIEW_BLOCKS + 1) or 1
        for i = first, first + VaultNotes.VIEW_BLOCKS - 1 do keep[#keep + 1] = blocks[i] end
        blocks = keep
        cut_before, cut_after = from_end, not from_end
    end
    -- time and size: a new entry in the same second also counts
    local mtime = a and string.format("%d:%d", a.modification or 0, a.size or 0) or "0"
    -- 7.2: note too large to rewrite: boxes cannot be checked from here
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        for _, b in ipairs(blocks) do b.line = nil end
    end
    local v = VaultNotes.view
    local page = (v.rel == rel and v.mtime == mtime) and v.page or nil
    return { rel = rel, name = VaultNotes.title(rel), missing = text == nil, blocks = blocks,
        from_end = from_end, cut_before = cut_before, cut_after = cut_after, mtime = mtime, page = page }
end

--- 7.0: picks the note (and part) of the reading area.
function VaultNotes.setView(rel, page, mtime)
    VaultNotes.view = { rel = rel, page = page, mtime = mtime }
end

--- Everything the Notes page shows: the list (only names and dates; 7.2: pinned
--- ones first) and the chosen note's text. (7.2: the other plugins
--- left this page; they remain on the panel line and in the menu.)
function VaultNotes.pageData(plugin, now)
    now = now or os.time()
    local data = {}
    local sc = VaultNotes.scope(plugin)
    data.space = VaultNotes.space(plugin)
    local v = plugin and plugin:getSetting("obsidian_vault")
    data.has_vault = type(v) == "string" and v ~= ""
    data.obsidian_off = plugin and plugin:getSetting("obsidian_off") and true or nil -- 7.5.1
    if sc then
        data.configured = true
        data.cloud = sc.cloud and (sc.cloud.name or sc.cloud.address) or nil
        data.where = sc.cloud and plugin.vaultRemoteText and plugin:vaultRemoteText() or nil
        data.status = plugin.vaultStatus and plugin:vaultStatus(now) or nil
        if sc.note then
            data.mode = "note"
            data.note = VaultNotes.viewData(sc.dir, sc.note, true)
        else
            data.mode = "folder"
            -- 7.24: was a note with sheets renamed outside here (over USB)? The sheets go with it
            if plugin.icsDir then pcall(function() require("repouso_handtext").adopt(plugin) end) end
            -- 7.3.3: list order (recent or name), the same as the vault browser
            local by_name = plugin.getSetting and plugin:getSetting("notes_sort") == "name"
            data.sort = by_name and "name" or "recent"
            local recent, total = VaultNotes.list(sc.dir, by_name and math.huge or nil)
            if by_name then
                table.sort(recent, function(a, b)
                    local x, y = a.name:lower(), b.name:lower()
                    if x ~= y then return x < y end
                    return a.rel < b.rel
                end)
                for i = #recent, VaultNotes.MAX_LIST + 1, -1 do recent[i] = nil end
            end
            -- 7.2: pinned ones (on the Kindle) come first
            local list, seen = {}, {}
            local pins = plugin.getSetting and plugin:getSetting("notes_pinned")
            for _, rel in ipairs(type(pins) == "table" and pins or {}) do
                local a = type(rel) == "string" and not rel:find("..", 1, true) and lfs.attributes(sc.dir .. "/" .. rel)
                if a and a.mode == "file" and not seen[rel] then
                    seen[rel] = true
                    list[#list + 1] = { rel = rel, name = VaultNotes.title(rel), mtime = a.modification or 0,
                        size = a.size or 0, pinned = true }
                end
            end
            for _, it in ipairs(recent) do
                if not seen[it.rel] then seen[it.rel] = true; list[#list + 1] = it end
            end
            -- 7.0: the list only has name and date; the text, in the reading area
            for _, it in ipairs(list) do
                it.when = os.date("%d/%m/%Y", it.mtime)
            end
            -- 7.9: handwritten notes (Repouso's and Ink Away notebooks) in the same list
            local okh, HNotes = pcall(require, "repouso_handnote_notes")
            local hand = okh and plugin.icsDir and select(2, pcall(HNotes.items, plugin, now))
            if type(hand) == "table" and #hand > 0 then
                list = HNotes.merge(list, hand, by_name, VaultNotes.MAX_LIST + #hand)
            end
            data.list, data.total = list, total
            -- 7.0: the chosen note (the first, if none) in the reading area.
            -- 7.2: also a note outside the recent ones (chosen in the vault
            -- browser or in the note window), if it exists on the Kindle
            local pick = list[1]
            local want = VaultNotes.view.rel
            if okh and HNotes.isHand(want) then
                for _, it in ipairs(list) do if it.rel == want then pick = it end end
                want = nil
            end
            if type(want) == "string" and not want:find("..", 1, true) then
                local found = false
                for _, it in ipairs(list) do
                    if it.rel == want then pick = it; found = true; break end
                end
                local a = not found and lfs.attributes(sc.dir .. "/" .. want)
                if a and a.mode == "file" then
                    pick =
                        { rel = want, name = VaultNotes.title(want), mtime = a.modification or 0, size = a.size or 0 }
                    pick.when = os.date("%d/%m/%Y", pick.mtime)
                    data.extra = pick
                end
            end
            if pick and pick.hand then
                data.note = { rel = pick.rel, name = pick.name, hand = pick.hand, plugin = plugin }
            elseif pick then
                data.note = VaultNotes.viewData(sc.dir, pick.rel, false)
                if data.note then data.note.can_pin, data.note.pinned = true, pick.pinned end -- 7.22.1
            end
        end
    end
    -- 7.23: the note's handwritten sheets (the ink time counts for the pages)
    if data.note and data.note.blocks and plugin.icsDir then
        data.note.plugin = plugin
        local HT, n = require("repouso_handtext"), 0
        for _, b in ipairs(data.note.blocks) do
            if b.hand then
                n = n + 1
                if n <= HT.MAX_SHOWN then b.stamp = HT.stamp(plugin, b.hand) end
            end
        end
    end
    return data
end

return VaultNotes
