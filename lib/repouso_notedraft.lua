--[[--
7.1: automatic draft of notes and the editor's Markdown bar.

Idea from Fleeting Notes (save while typing, "Salvar e nova" and Markdown
buttons; see the README). Adapted to the Kindle: the text goes to a local
draft a few seconds after you stop typing (not at each key, and
without syncing with the server every time). If KOReader closes, the battery
runs out or the window closes by mistake, the text comes back the next time you
open the same note. "Salvar" saves the note for real and deletes the draft.
]]
local lfs = require("libs/libkoreader-lfs")

local Draft = {}

Draft.DELAY = 3          -- seconds without typing until the draft is saved
Draft.MAX = 256 * 1024   -- a draft larger than this is not saved
Draft.MAX_AGE = 30 * 86400 -- a forgotten draft goes away after 30 days

function Draft.dir()
    local ok, DataStorage = pcall(require, "datastorage")
    local base = ok and DataStorage and DataStorage.getSettingsDir and DataStorage:getSettingsDir()
    base = base or os.getenv("TESTDIR") or "/tmp"
    return base .. "/repouso-rascunhos"
end

--- Draft file name: the kind ("edit", "append") and the note.
local function hash(s)
    local h1, h2 = 5381, 52711
    for i = 1, #s do
        local b = s:byte(i)
        h1 = (h1 * 33 + b) % 4294967296
        h2 = (h2 * 31 + b) % 4294967296
    end
    return string.format("%08x%08x", h1, h2)
end

function Draft.key(kind, rel)
    return tostring(kind or "nota") .. "-" .. hash(tostring(rel or ""))
end

function Draft.path(key) return Draft.dir() .. "/" .. key .. ".md" end

--- 7.24: the mark of a text: tells whether the note is still the one from when editing began.
function Draft.mark(text) return hash(text) .. "-" .. #text end
local MARK = "^%[repouso:([%w%-]+)%]\n" -- the 1st line of the draft file

--- No disk with the Kindle locking or sleeping (`asleep`: the plugin says).
local function quiet(asleep)
    local okS, Safe = pcall(require, "repouso_safe")
    if okS and Safe.locking then return true end
    return asleep and asleep() and true or false
end

--- `mark`: the mark of the note text it started from (Edit only).
function Draft.save(key, text, mark)
    if type(text) ~= "string" or #text > Draft.MAX then return false end
    lfs.mkdir(Draft.dir())
    local p = Draft.path(key)
    local f = io.open(p .. ".tmp", "wb")
    if not f then return false end
    local ok = f:write(mark and "[repouso:" .. mark .. "]\n" or "", text)
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end
    if not f:close() or not ok then os.remove(p .. ".tmp"); return false end
    if not os.rename(p .. ".tmp", p) then return false end
    pcall(Safe.syncDirs, { [Draft.dir()] = true })
    return true
end

--- The stored draft: text, time it was saved and the mark (or nil).
--- (The 30-day validity is only in the daily cleanup: a clock that jumps
--- forward does not delete a draft at the moment of opening the note.)
function Draft.load(key)
    local p = Draft.path(key)
    local mtime = lfs.attributes(p, "modification")
    if not mtime then return nil end
    local f = io.open(p, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    local mark = s and s:match(MARK)
    if mark then s = s:gsub(MARK, "", 1) end
    if not s or s == "" then return nil end
    return s, mtime, mark
end

--- The Kindle changed the note from `old` to `new` (`fn`: a renamed one): the
--- draft that started from `old` gets the same change and stays valid.
function Draft.follow(key, old, new, fn)
    local s, at, mark = Draft.load(key)
    if not mark or mark ~= Draft.mark(old) then return end
    if Draft.save(key, fn(s), Draft.mark(new)) then lfs.touch(Draft.path(key), at) end
end

function Draft.clear(key) os.remove(Draft.path(key)) end

--- Attaches the automatic draft to a text box (InputDialog).
--- Returns the function for `edited_callback` and an object with `flush()` (saves
--- now, if changed) and `stop()` (forgets what was scheduled).
--- `base`: the initial text (the draft is only saved if different).
--- `asleep`: function that says whether the Kindle is sleeping (then waits for wake).
--- `mark`: the mark that goes with the draft (Draft.save).
function Draft.watch(get_dialog, key, base, asleep, mark)
    local UIManager = require("ui/uimanager")
    local w = { last = base or "", gen = 0, stopped = false, writes = 0 }
    function w.flush()
        if w.stopped then return false end
        local d = get_dialog()
        if not d or not d.getInputText then return false end
        local ok, text = pcall(d.getInputText, d)
        if not ok or type(text) ~= "string" or text == w.last then return false end
        if text == (base or "") then
            Draft.clear(key)
        elseif not Draft.save(key, text, mark) then
            return false
        end
        w.last = text
        w.writes = w.writes + 1
        return true
    end
    function w.stop() w.stopped = true; w.gen = w.gen + 1 end
    local function fire(gen)
        if w.stopped or gen ~= w.gen then return end
        if quiet(asleep) then
            -- locked: tries again after waking
            UIManager:scheduleIn(Draft.DELAY, function() fire(gen) end)
            return
        end
        pcall(w.flush)
    end
    local function edited()
        if w.stopped then return end
        w.gen = w.gen + 1
        local gen = w.gen
        UIManager:scheduleIn(Draft.DELAY, function() fire(gen) end)
    end
    return edited, w
end

-- 7.28: those that already looked old: { [name] = { file time, when it was seen } }
local function seenPath() return Draft.dir() .. "/.velhos" end
local function readSeen()
    local out, f = {}, io.open(seenPath(), "rb")
    if not f then return out end
    for line in f:lines() do
        local name, m, at = line:match("^(%S+) (%d+) (%d+)$")
        if name then out[name] = { tonumber(m), tonumber(at) } end
    end
    f:close()
    return out
end

--- Deletes forgotten drafts (more than 30 days). Returns how many. 7.28: the
--- first time one looks old, only notes it: it may be the clock, which was
--- behind and got set. It goes 30 days later, if nobody touches it.
function Draft.prune(now)
    now = now or os.time()
    local n = 0
    local ok, iter, dobj = pcall(lfs.dir, Draft.dir())
    if not ok then return 0 end
    local seen, keep, changed = readSeen(), {}, false
    for name in iter, dobj do
        if name:match("%.md$") or name:match("%.tmp$") then
            local p = Draft.dir() .. "/" .. name
            local m = lfs.attributes(p, "modification")
            local gone = m and name:match("%.tmp$")
            if m and not gone and now - m > Draft.MAX_AGE then
                local was = seen[name]
                if was and was[1] == m and was[2] <= now then gone = now - was[2] > Draft.MAX_AGE
                else was, changed = { m, now }, true end
                if not gone then keep[#keep + 1] = string.format("%s %d %d", name, was[1], was[2]) end
            end
            if gone and os.remove(p) then n = n + 1 end
        end
    end
    if changed then
        require("repouso_safe").writeFile(seenPath(), table.concat(keep, "\n") .. "\n")
    elseif #keep == 0 and next(seen) then
        os.remove(seenPath())
    end
    return n
end

---------------------------------------------------------------------------
-- Markdown bar (the Kindle keyboard does not have these symbols at hand)
---------------------------------------------------------------------------
--- { label, text to insert, how many characters to move the cursor back, starts line }
Draft.TOOLBAR = {
    { "B", "****", 2 },
    { "I", "__", 1 },
    { "#", "## ", 0, true },
    { "•", "- ", 0, true },
    { "☐", "- [ ] ", 0, true },
    { "[[ ]]", "[[]]", 2 },
}

--- Inserts at the cursor. Items that start a line get a break before, if the
--- cursor is not at the start of a line.
function Draft.insert(dialog, spec)
    local iw = dialog and dialog._input_widget
    local s, back, line = spec[2], spec[3] or 0, spec[4]
    if line and iw and type(iw.charlist) == "table" and type(iw.charpos) == "number" then
        local prev = iw.charlist[iw.charpos - 1]
        if prev and prev ~= "\n" then s = "\n" .. s end
    end
    dialog:addTextToInput(s)
    if iw and iw.leftChar then
        for _ = 1, back do pcall(iw.leftChar, iw) end
    end
end

--- The bar's button row, for the InputDialog's `buttons`.
function Draft.toolbarRow(get_dialog)
    local row = {}
    for _, spec in ipairs(Draft.TOOLBAR) do
        row[#row + 1] = { text = spec[1], callback = function()
            local d = get_dialog()
            if d then pcall(Draft.insert, d, spec) end
        end }
    end
    return row
end

return Draft
