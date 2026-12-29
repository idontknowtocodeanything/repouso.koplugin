--[[--
7.32: the note of an appointment ("Nota" in the event window): "2026-12-11 Reunião de
planejamento.md" at the root of the notes (vault or local, as in "+ Nota"). The name comes from the
day and the title only: each date of a repeated event has its own, and a new time keeps it.
An existing file is only opened, never written here.
]]
local lfs = require("libs/libkoreader-lfs")
local T = require("repouso_i18n").T

local EventNote = {}

EventNote.MAX_TITLE = 150 -- bytes: with the date, below what Rename accepts (200)

local function VN() return require("repouso_vaultnotes") end

local function title(e)
    local s = tostring(e.summary or ""):gsub("%c", " "):match("^%s*(.-)%s*$")
    -- (the calendar reader's word for no title; the person's own words are never translated)
    return (s == "" or s == "(sem título)") and T("(sem título)") or s
end

--- The file name, without ".md".
function EventNote.name(e)
    local safe = VN().safeName(title(e), EventNote.MAX_TITLE)
    if safe ~= VN().safeName(title(e), 1000) then safe = safe:match("^(.*%S)%s+%S*$") or safe end -- no split words
    if not safe:match("[%w\128-\255]") then safe = T("Evento") end -- only symbols
    return os.date("%Y-%m-%d", e.start) .. " " .. safe
end

--- The new note: the usual start; what the file name could not hold stays in the heading.
function EventNote.text(e, dir, now)
    local name, full = EventNote.name(e), title(e)
    local text = VN().template(name, now, dir)
    if name:sub(12) == full then return text end
    local own = "# " .. VN().shown(name) .. "\n"
    return text:sub(1, -#own - 1) .. "# " .. os.date("%d/%m/%Y", e.start) .. " " .. full .. "\n"
end

--- Where it is, or would be created: the scope, the file and whether it exists. The open section
--- (vault or local) comes first, then the other. `deep`: also in the vault's folders (it may have been moved).
function EventNote.find(plugin, e, deep)
    local cur = VN().scope(plugin)
    if not cur then return nil end
    local other
    if cur.is_local then other = VN().scope(plugin, { vault = true })
    else other = { dir = VN().localDir(plugin), is_local = true } end
    local rel = EventNote.name(e) .. ".md"
    local list = { cur, other and other.dir and other or nil }
    for _, sc in ipairs(list) do
        if lfs.attributes(sc.dir .. "/" .. rel, "mode") == "file" then return sc, rel, true end
    end
    for _, sc in ipairs(deep and list or {}) do
        if not sc.is_local then
            local found
            for r in pairs(require("repouso_vaultnav").index(sc.dir)) do
                if r:match("[^/]+$") == rel and (not found or r < found) then found = r end
            end
            if found then return sc, found, true end
        end
    end
    return cur, rel, false
end

--- Opens the note, creating it if missing; `back` returns to the event.
function EventNote.open(plugin, e, back)
    local Panels = require("repouso_panels")
    local sc, rel, exists = EventNote.find(plugin, e, true)
    if not sc then return nil end
    if not exists then
        local ok, err = VN().writeFile(sc.dir .. "/" .. rel, EventNote.text(e, sc.dir))
        if not ok then
            if back then back() end
            local InfoMessage = require("ui/widget/infomessage")
            require("ui/uimanager"):show(InfoMessage:new{ text = T("Não deu para criar a nota: ") .. tostring(err), timeout = 6 })
            return nil
        end
    end
    -- found in the other section: that one is now the open one (the windows read from it)
    local space = sc.is_local and "local" or "vault"
    if VN().space(plugin) ~= space then plugin:setSetting("notes_space", space) end
    if not exists then Panels.noteChanged(plugin) end
    return Panels.showNote(plugin, rel, { back = back })
end

--- The event window's button ("Nota ›": there is already one); nil for holidays and tasks.
function EventNote.button(plugin, e, back)
    if e.is_holiday or e.is_task or not e.start then return nil end
    local ok, sc, _, exists = pcall(EventNote.find, plugin, e)
    if not ok or not sc then return nil end
    return { text = exists and T("Nota") .. " ›" or T("Nota"), close = true, callback = function()
        EventNote.open(plugin, e, function() require("repouso_panels").showEvent(plugin, e, back) end)
    end }
end

return EventNote
