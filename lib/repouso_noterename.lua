--[==[--
7.24: renaming a note on the Kindle (More… › Rename), local or in the vault.

The order, so that a crash at any point loses no text:
  1. the change is noted for the server (Vault.queueRename): without it, the next
     sync would bring the old name back; noted for nothing, it does nothing;
  2. the file changes name (a single system operation: it either happened or not);
  3. what the Kindle stores by name (handwritten sheets, pinned, recently opened,
     reading area, drafts);
  4. the "# …" title of the note itself;
  5. the [[ ]] links of other notes, one by one, each write whole.
The file before the links: if the name cannot change, no other note was
touched; if it stops midway, the worst is a link still with the old name.
On the server, the new note goes up and only then the old one goes (repouso_vault.lua).
]==]
local lfs = require("libs/libkoreader-lfs")

local Rename = {}

Rename.MAX_NAME = 200 -- bytes: leaves room for ".md" and the temporary suffixes (limit 255)

-- with the index behind, rereads notes for up to this long; in one left out, the
-- link keeps the old name (with a notice) and the index finishes later, gradually
Rename.READ_SECS = 3

local function VN() return require("repouso_vaultnotes") end
local function Nav() return require("repouso_vaultnav") end

--- Lowercase with accents too (the Kindle card does not tell "Água" from "água").
function Rename.low(s)
    s = tostring(s or "")
    local ok, U = pcall(require, "ffi/utf8proc")
    if ok and type(U) == "table" and U.lowercase then
        local okl, l = pcall(U.lowercase, s)
        if okl and type(l) == "string" then return l end
    end
    return Nav().low(s)
end
local low = Rename.low

--- Is it a daily note? (the name is the date: "Daily note" finds it by it)
function Rename.isDaily(dir, rel)
    local t = VN().title(rel)
    if t:match("^%d%d%d%d%-%d%d%-%d%d$") or t:match("^%d%d%-%d%d%-%d%d%d%d$") then return true end
    -- with another format in Obsidian: today's and that of the day it was saved
    local ok, yes = pcall(function()
        local P = require("repouso_plugins")
        for _, at in ipairs({ os.time(), lfs.attributes(dir .. "/" .. rel, "modification") }) do
            if P.dailyPath(dir, at) == dir .. "/" .. rel then return true end
        end
    end)
    return ok and yes or false
end

--- Can it be renamed here? No: the daily note, the single note of the
--- sync (the setting and Obsidian find it by name) and non-.md ones.
function Rename.allowed(sc, rel)
    if not sc or type(rel) ~= "string" or not rel:match("%.[mM][dD]$") then return false end
    if ("/" .. rel):find("/../", 1, true) or sc.note == rel then return false end
    return lfs.attributes(sc.dir .. "/" .. rel, "mode") == "file" and not Rename.isDaily(sc.dir, rel)
end

-- ---------------------------------------------------------------- the text
-- one link: swaps the last part of the path; heading, alias and ".md" stay
local function newLink(inner, old_low, wanted, name)
    local cut = inner:find("[#|]") or #inner + 1
    if inner:sub(cut - 1, cut) == "\\|" then cut = cut - 1 end -- "\|" in a table
    local target, rest = inner:sub(1, cut - 1), inner:sub(cut)
    local a, core, z = target:match("^(%s*)(.-)(%s*)$")
    local path, last = core:match("^(.*/)([^/]*)$")
    path, last = path or "", last or core
    local ext = last:match("%.[mM][dD]$") or ""
    if low(last:sub(1, #last - #ext)) ~= old_low or not wanted(core) then return nil end
    return a .. name(path) .. ext .. z .. rest
end

--- `text` with the links swapped (outside code). `wanted(target)`: is it this
--- note? `name(folder)`: how to write the new one. Returns the text and how many.
function Rename.relink(text, old_low, wanted, name)
    local n, in_code, out = 0, false, {}
    local function links(s)
        return (s:gsub("%[%[(.-)%]%]", function(inner)
            local new = newLink(inner, old_low, wanted, name)
            if not new then return nil end
            n = n + 1
            return "[[" .. new .. "]]"
        end))
    end
    for line, nl in tostring(text or ""):gmatch("([^\n]*)(\n?)") do
        if line:match("^%s*```") or line:match("^%s*~~~") then
            in_code = not in_code
        elseif not in_code and line:find("[[", 1, true) then
            local done, at = {}, 1
            while at <= #line do -- inline `code` stays as is
                local s, e = line:find("`+", at)
                local tick = s and line:sub(s, e)
                local stop = s and e + 1
                while stop do -- the closing mark has the same length
                    local s2, e2 = line:find("`+", stop)
                    if not s2 then stop = nil; break end
                    if e2 - s2 == #tick - 1 then stop = e2; break end
                    stop = e2 + 1
                end
                if not stop then break end
                done[#done + 1] = links(line:sub(at, s - 1)) .. line:sub(s, stop)
                at = stop + 1
            end
            line = table.concat(done) .. links(line:sub(at))
        end
        out[#out + 1] = line .. nl
    end
    return table.concat(out), n
end

--- The "# …" title of the 1st line with text, if it is the old name; the rest unchanged.
function Rename.retitle(text, old, new)
    local at, first = 1, true
    while true do
        local s, e = text:find("[^\n]*\n?", at)
        if not s or e < s then return text end
        local line = text:sub(s, e)
        if first and line:match("^%-%-%-%s*$") then -- the properties
            local _, stop = text:find("\n%-%-%-[ \t\r]*\n", e)
            if not stop then return text end
            at = stop + 1
        elseif line:match("%S") then
            local mark, t, tail = line:match("^(#%s+)(.-)(%s*)$")
            if t and (t == old or t == VN().shown(old)) then
                return text:sub(1, s - 1) .. mark .. VN().shown(new) .. tail .. text:sub(e + 1)
            end
            return text
        else
            at = e + 1
        end
        first = false
    end
end

-- ---------------------------------------------------------------- the change
--- The new path for the typed title, or nil and why ("same", "taken",
--- "empty"). Changing only case: allowed.
function Rename.target(dir, rel, title)
    local name = VN().safeName(title, Rename.MAX_NAME)
    if name == "" then return nil, "empty" end
    local old = VN().title(rel)
    if name == old then return nil, "same" end
    local parent = Nav().parent(rel)
    local to = (parent ~= "" and parent .. "/" or "") .. name .. (rel:match("%.[mM][dD]$") or ".md")
    local file, want = rel:match("[^/]+$"), low(to:match("[^/]+$"))
    local ok, iter, st = pcall(lfs.dir, parent ~= "" and dir .. "/" .. parent or dir)
    if not ok then return nil, "taken" end
    for f in iter, st do if f ~= file and low(f) == want then return nil, "taken" end end
    return to
end

--- Will it take long? (there are notes the link index has not read yet)
function Rename.slow(plugin, sc)
    local ok, fresh = pcall(function()
        local Index = require("repouso_vaultindex")
        Index.load(Index.pathFor(plugin, sc.is_local))
        return Index.fresh(sc.dir, Nav().index(sc.dir))
    end)
    return not (ok and fresh)
end

-- the notes that lead to `rel` and which target of each is it, with the index up to date
-- (only rereads what changed). false in the 2nd: some were not read
local function linkers(plugin, sc, rel)
    local Index = require("repouso_vaultindex")
    Nav().invalidate()
    local files = Nav().index(sc.dir)
    Index.load(Index.pathFor(plugin, sc.is_local))
    local res = Index.update(sc.dir, files, { max_files = math.huge, max_secs = Rename.READ_SECS })
    local old = low(VN().title(rel))
    local twins = 0
    for r in pairs(files) do if low(VN().title(r)) == old then twins = twins + 1 end end
    local path = low(rel:gsub("%.[mM][dD]$", ""))
    --- only when unambiguous: the whole path, or the name no other note has
    local function wanted(from)
        return function(target)
            local t = low(target:gsub("^/+", ""):gsub("%.[mM][dD]$", ""))
            return (t == path or twins == 1) and Index.resolve(target, from) == rel
        end
    end
    local out = Index.backlinks(rel)
    for _, from in ipairs(out) do out[from] = wanted(from) end
    return out, res.done, wanted(rel), files
end

--- Renames the note. Returns the new path, how many notes had their
--- links swapped and how many were left behind; or nil and why.
function Rename.run(plugin, sc, rel, title)
    if not Rename.allowed(sc, rel) then return nil, "no" end
    local to, why = Rename.target(sc.dir, rel, title)
    if not to then return nil, why end
    local N, dir = VN(), sc.dir
    local okl, from, whole, mine = pcall(linkers, plugin, sc, rel)
    if not okl then
        require("logger").warn("Repouso: renomear, ligações:", tostring(from))
        from, whole, mine = {}, false, nil
    end
    -- targets are decided with the current names (later the index is different)
    local old_low = low(N.title(rel))
    local plans = {}
    local function targets(r, wanted)
        local Index, yes = require("repouso_vaultindex"), {}
        for _, t in ipairs((Index.note(r) or {}).links or {}) do if wanted(t) then yes[t:lower()] = true end end
        return next(yes) and function(t) return yes[t:lower()] or yes[t:gsub("%.[mM][dD]$", ""):lower()] end or nil
    end
    for _, r in ipairs(from) do plans[#plans + 1] = { rel = r, wanted = targets(r, from[r]) } end
    local self_wanted = mine and targets(rel, mine)
    -- the new name alone is enough, if no other note has it
    local new, parent, alone = N.title(to), Nav().parent(to), true
    for r in pairs(Nav().index(dir)) do
        if r ~= rel and low(N.title(r)) == low(new) then alone = false end
    end
    local function name(path)
        if path == "" and not alone and parent ~= "" then return parent .. "/" .. new end
        return path .. new
    end

    local server = sc.cloud and not sc.note and plugin.vaultRenamesPath and plugin:vaultRenamesPath() or nil
    if server and not require("repouso_vault").queueRename(server, rel, to) then return nil, "disk" end
    local ok = os.rename(dir .. "/" .. rel, dir .. "/" .. to)
    if not ok or not lfs.attributes(dir .. "/" .. to) then return nil, "disk" end
    pcall(function()
        require("repouso_safe").syncDirs({ [(dir .. "/" .. to):match("^(.*)/")] = true })
    end)
    Nav().invalidate()
    Rename.follow(plugin, sc, rel, to)
    -- the note itself: the title and links to itself
    local function rewrite(r, fn)
        local f = io.open(dir .. "/" .. r, "rb")
        local text = f and f:read("*a")
        if f then f:close() end
        if not text then return false end
        local t2 = fn(text)
        if t2 == text then return true end
        if not N.writeFile(dir .. "/" .. r, t2) then return false end
        pcall(function() -- its draft too
            local Draft = require("repouso_notedraft")
            Draft.follow(Draft.key("edit", r), text, t2, fn)
        end)
        return true
    end
    pcall(rewrite, to, function(t)
        t = Rename.retitle(t, N.title(rel), new)
        return self_wanted and (Rename.relink(t, old_low, self_wanted, name)) or t
    end)
    pcall(function() require("repouso_handtext").learn(plugin, sc, to) end)
    local done, left = 0, whole and 0 or 1
    for _, p in ipairs(plans) do
        if p.wanted then
            local n = 0
            local okw, saved = pcall(rewrite, p.rel, function(t)
                local t2, k = Rename.relink(t, old_low, p.wanted, name)
                n = math.max(n, k)
                return t2
            end)
            if okw and saved then done = done + (n > 0 and 1 or 0) else left = left + 1 end
            pcall(function() require("repouso_handtext").learn(plugin, sc, p.rel) end)
        end
    end
    Nav().invalidate()
    return to, done, left
end

--- What the Kindle stores by the note's name moves to the new name.
function Rename.follow(plugin, sc, rel, to)
    pcall(function() require("repouso_handtext").rename(plugin, sc, rel, to) end)
    for _, key in ipairs({ "notes_pinned", "notes_recent" }) do
        pcall(function()
            local list, out, hit = plugin:getSetting(key), {}, false
            for _, r in ipairs(type(list) == "table" and list or {}) do
                if r == rel then hit = true; out[#out + 1] = to elseif r ~= to then out[#out + 1] = r end
            end
            if hit then plugin:setSetting(key, out) end
        end)
    end
    pcall(function()
        local v = VN().view
        if v and v.rel == rel then VN().setView(to, v.page, v.mtime) end
    end)
    pcall(function()
        local Draft = require("repouso_notedraft")
        for _, kind in ipairs({ "append", "edit" }) do
            os.rename(Draft.path(Draft.key(kind, rel)), Draft.path(Draft.key(kind, to)))
        end
    end)
end

return Rename
