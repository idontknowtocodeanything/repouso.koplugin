--[[--
7.7: handwritten notes on the sleep screen and the exchange with Ink Away.

Sleep screen: the newest page becomes a small image in memory
(Dashboard._lock_handnote), made with the device awake: while preparing the
lock snapshot and on closing Ink Away. On lock, Repouso only uses this
image: no disk.

The page may be a Repouso note (the .tinta file, drawn again
at the right size, only the written part) or a PNG image you exported
in Ink Away (a page or a panel), in the "ink away/exports" folder.

Loaded by main.lua: require("repouso_handnote_lock")(Dashboard, P).
]]
return function(Dashboard, P)
local HN = require("repouso_handnote")

local HL = {}
Dashboard.HandnoteLock = HL
HL.EXPORTS = "exports"

local function lfs()
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l or nil
end

local function mtime(path)
    local l = lfs()
    local m = l and l.attributes(path, "modification")
    return tonumber(m)
end

--- The Kindle's "ink away" folder (Ink Away's), or nil if it does not exist.
function HL.inkAwayRoot()
    local l = lfs()
    if not l then return nil end
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage then return nil end
    local okd, data = pcall(DataStorage.getDataDir, DataStorage)
    if not okd or type(data) ~= "string" then return nil end
    local root = data .. "/ink away"
    if l.attributes(root, "mode") ~= "directory" then return nil end
    return root
end

--- 7.11.1: the Ink Away library folder: the one chosen in its settings, if it
--- still exists, or "ink away" (exports always stay in "ink away").
function HL.inkAwayLibrary()
    local l = lfs()
    local ok, dir = pcall(function() return G_reader_settings:readSetting("inkaway_library_dir") end)
    if l and ok and type(dir) == "string" and l.attributes(dir, "mode") == "directory" then
        return (dir:gsub("/+$", ""))
    end
    return HL.inkAwayRoot()
end

--- 7.12: matches the notes with Ink Away's editable notebook (7.13: both
--- ways). `auto`: without anyone asking; `create`: makes the
--- missing notebook. Returns what Ink.sync returns.
function HL.syncInk(plugin, auto, create)
    local root = HL.inkAwayLibrary()
    if not root then return nil, "none" end
    local _, _, w, h = HL.box()
    if w > h then w, h = h, w end
    local gap = 32
    pcall(function() gap = require("repouso_style").px(32) end)
    local dir = plugin:icsDir() .. "/maos"
    local r, why, part = require("repouso_handnote_ink").sync(dir, {
        root = root,
        w = w,
        h = h,
        pw = math.floor(w * 0.93),
        ph = math.floor(h * 0.8),
        gap = math.floor(gap),
        paper = "lines",
        auto = auto,
        create = create,
        old = plugin:getSetting("handnote_inkaway_path"),
    })
    local came = (r or part or {}).notes or {}
    for _, id in ipairs(came) do
        -- the outside image follows, if it already existed
        local png = HN.path(dir, id, ".png")
        if mtime(png) then
            local ok, page = pcall(HN.load, dir, id)
            if not (ok and page and HN.exportPNG(page, png)) then os.remove(png) end
        end
    end
    if #came > 0 or r and r.turned then -- the sleep screen and cards too
        require("ui/uimanager"):nextTick(function()
            if plugin.prepareLockHandnote and not plugin._closed then
                pcall(plugin.prepareLockHandnote, plugin, true)
            end
        end)
    end
    return r, why
end

--- 7.13: brings what changed in Ink Away, if the notebook changed since last time
--- (without change, only the file time is checked). Never while the Kindle is locking.
--- `asked`: Ink Away was just closed: a large notebook is read too.
--- true: something arrived; and how many sheets could not come.
function HL.pullInk(plugin, asked)
    if Dashboard._suspended or Dashboard.low_memory or require("repouso_safe").locking then return false end
    local root = HL.inkAwayLibrary()
    local Ink = require("repouso_handnote_ink")
    if
        not root
        or not Ink.stale(
            plugin:icsDir() .. "/maos",
            root .. "/Repouso/" .. Ink.BOOK,
            plugin:getSetting("handnote_inkaway_path")
        )
    then
        return false
    end
    local r = HL.syncInk(plugin, not asked)
    return r ~= nil and (#r.notes > 0 or r.turned == true), r and r.failed or 0
end

--- 7.13: the common notebook, already matched, to write in Ink Away; nil: not possible.
--- The second value says why the notes could not be matched.
function HL.inkBook(plugin)
    local r, why = HL.syncInk(plugin, false, true)
    local root = HL.inkAwayLibrary()
    local path = root and root .. "/Repouso/" .. require("repouso_handnote_ink").BOOK
    return path and why ~= "damaged" and mtime(path) and path or nil, not r and why or nil
end

--- 7.34.1: the notebook's page (its id there) with note `id`, or nil.
function HL.inkPage(plugin, id)
    local was = require("repouso_handnote_ink").readState(plugin:icsDir() .. "/maos").ids[id]
    return was and was.page
end

--- The newest PNG image in "ink away/exports" (and one folder below):
--- path, mtime. nil if none.
function HL.newestInkAwayExport()
    local root = HL.inkAwayRoot()
    local l = lfs()
    if not root or not l then return nil end
    local best, best_m
    local function scan(dir, depth)
        if l.attributes(dir, "mode") ~= "directory" then return end
        local okd, iter, st = pcall(l.dir, dir)
        if not okd then return end
        for name in iter, st do
            if name ~= "." and name ~= ".." then
                local p = dir .. "/" .. name
                local mode = l.attributes(p, "mode")
                if mode == "file" and name:lower():match("%.png$") then
                    local m = tonumber(l.attributes(p, "modification")) or 0
                    if not best_m or m > best_m then best, best_m = p, m end
                elseif mode == "directory" and depth > 0 then
                    scan(p, depth - 1)
                end
            end
        end
    end
    scan(root .. "/" .. HL.EXPORTS, 1)
    return best, best_m
end

--- The image box on lock: the screen width minus the margins, up to
--- 70% of the height.
function HL.box()
    local w, h = 600, 800
    pcall(function()
        local Screen = require("device").screen
        w, h = Screen:getWidth(), Screen:getHeight()
    end)
    return math.floor(w * 0.92), math.floor(h * 0.7), w, h
end

--- The newest page (from Repouso or exported from Ink Away):
--- { kind = "repouso"|"inkaway", path, id, mtime }, or nil.
function HL.newest(dir, with_inkaway, plugin)
    local cand
    -- 7.7.1: the newest is the last one changed (not the last created)
    for _, id in ipairs(require("repouso_handnote_ink").shown(dir)) do
        local p = HN.path(dir, id)
        local m = mtime(p) or 0
        if not cand or m >= cand.mtime then cand = { kind = "repouso", id = id, path = p, mtime = m } end
    end
    if with_inkaway ~= false then
        local p, m = HL.newestInkAwayExport()
        if p and (not cand or (m or 0) > cand.mtime) then
            cand = { kind = "inkaway", path = p, mtime = m or 0 }
        end
        -- 7.9: the Ink Away notebook that Repouso opens (its newest page)
        local okh, HNotes = pcall(require, "repouso_handnote_notes")
        local books = okh and plugin and HNotes.inkAwayBooks(plugin) or {}
        local b = books[1]
        if b and (not cand or b.mtime > cand.mtime) then
            cand = { kind = "notebook", path = b.path, mtime = b.mtime }
        end
    end
    return cand
end

--- The image of a Repouso page for the lock: only the written part
--- (with a margin), reduced to fit in maxw×maxh. Black ink, white
--- background. Returns the blitbuffer (yours) or nil for an empty page.
function HL.thumb(page, maxw, maxh)
    if not page then return nil end
    local shown = page.strokes
    if #shown == 0 then return nil end
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, s in ipairs(shown) do
        local half = math.ceil((s.w or 1) / 2)
        for k = 1, #s - 1, 2 do
            if s[k] - half < x0 then x0 = s[k] - half end
            if s[k] + half > x1 then x1 = s[k] + half end
            if s[k + 1] - half < y0 then y0 = s[k + 1] - half end
            if s[k + 1] + half > y1 then y1 = s[k + 1] + half end
        end
    end
    local pad = math.floor(math.min(page.w, page.h) * 0.03)
    x0, y0 = math.max(0, x0 - pad), math.max(0, y0 - pad)
    x1, y1 = math.min(page.w, x1 + pad), math.min(page.h, y1 + pad)
    local bw, bh = math.max(1, x1 - x0), math.max(1, y1 - y0)
    local scale = math.min(1, maxw / bw, maxh / bh)
    local w, h = math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale))
    local Blitbuffer = require("ffi/blitbuffer")
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    -- 7.9: greys (pencil, marker) in grey, the marker underneath
    HN.drawPage(bb, math.floor(-x0 * scale), math.floor(-y0 * scale), page, Blitbuffer.COLOR_BLACK, scale,
        function(g) return Blitbuffer.Color8(g) end)
    return bb
end

--- A PNG image reduced to fit in maxw×maxh (nil if it does not open).
HL.MAX_PIXELS = 4 * 1000 * 1000 -- 7.7.1: larger than this, not even opened (Kindle memory)
--- Width and height of a PNG, reading only the header.
function HL.pngSize(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local head = f:read(24)
    f:close()
    if not head or #head < 24 or head:sub(2, 4) ~= "PNG" then return nil end
    local function u32(i) local a, b, c, d = head:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
    return u32(17), u32(21)
end

function HL.loadImage(path, maxw, maxh)
    local iw, ih = HL.pngSize(path)
    if not iw or iw * ih > HL.MAX_PIXELS then return nil end
    local ok, RenderImage = pcall(require, "ui/renderimage")
    if not ok then return nil end
    local okr, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false)
    if not okr or not bb then return nil end
    local bw, bh = bb:getWidth(), bb:getHeight()
    local scale = math.min(1, maxw / bw, maxh / bh)
    if scale < 1 then
        local oks, small = pcall(RenderImage.scaleBlitBuffer, RenderImage, bb,
            math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale)), true)
        if oks and small then bb = small end
    end
    return bb
end

local function release()
    local cur = Dashboard._lock_handnote
    if cur and cur.bb then pcall(cur.bb.free, cur.bb) end
    Dashboard._lock_handnote = nil
end
HL.release = release

--- Prepares the lock image (device awake; never on lock).
--- `force`: redoes even if the page did not change.
function Dashboard:prepareLockHandnote(force)
    if self._closed or Dashboard._suspended then return nil end
    local Safe = package.loaded["repouso_safe"]
    if Safe and Safe.locking then return nil end
    if not self:shows("screensaver", "handnote") and self:currentLockTemplate() ~= "handnote"
        and not self:shows("standby", "handnote") and self:panelTemplate() ~= "handnote" then
        release()
        return nil
    end
    if Dashboard.low_memory then release(); return nil end
    local dir = self:icsDir() .. "/maos"
    local c = HL.newest(dir, true, self)
    if not c then release(); return nil end
    local key = c.path .. "@" .. tostring(c.mtime)
    local cur = Dashboard._lock_handnote
    if cur and cur.key == key and not force then return cur end
    -- 7.9.2: this page gave no image (blank): does not read the file again
    if not force and Dashboard._lock_handnote_none == key then return nil end
    local maxw, maxh = HL.box()
    local bb
    if c.kind == "repouso" then
        local page = HN.load(dir, c.id) -- at the size it was written (thumb shrinks without stretching)
        bb = HL.thumb(page, maxw, maxh)
    elseif c.kind == "notebook" then
        local HNotes = require("repouso_handnote_notes")
        local data = HNotes.loadInkAway(c.path)
        local page = data and HNotes.newestPage(data)
        if page then
            local ok, img = pcall(
                HNotes.renderInkAway,
                page,
                tonumber(data.w) or 1000,
                tonumber(data.h) or 1400,
                maxw,
                maxh,
                true
            )
            bb = ok and img or nil
        end
    else
        bb = HL.loadImage(c.path, maxw, maxh)
    end
    release()
    Dashboard._lock_handnote_none = not bb and key or nil
    if not bb then return nil end
    local label = c.kind == "repouso" and HN.idDate(c.id) or os.date("%d/%m/%Y", c.mtime)
    HL.rev = (HL.rev or 0) + 1
    Dashboard._lock_handnote = { key = key, bb = bb, label = label, kind = c.kind, rev = HL.rev,
        rel = c.kind == "repouso" and "hand:" .. c.id or c.kind == "notebook" and "ink:" .. c.path or nil }
    return Dashboard._lock_handnote
end

--- 7.10: the panel's note: a copy of the image (the lock one is replaced as soon as
--- the page changes, with the panel still on screen). Nobody frees it by hand: memory
--- returns when the panel no longer uses it.
function Dashboard:panelHandnote()
    local cur = self:prepareLockHandnote()
    -- 7.34.1: drawn while still waking up: nothing is prepared yet, the image of before is good
    if not cur and Dashboard._suspended then return Dashboard._panel_handnote end
    if not cur then Dashboard._panel_handnote = nil; return nil end
    local mine = Dashboard._panel_handnote
    if mine and mine.rev == cur.rev then return mine end
    local ok, bb = pcall(cur.bb.copy, cur.bb)
    if not ok or not bb then Dashboard._panel_handnote = nil; return nil end
    mine = { bb = bb, rev = cur.rev, label = cur.label, kind = cur.kind, rel = cur.rel }
    Dashboard._panel_handnote = mine
    return mine
end

--- The sleep screen layout in use now (to know if it is the "Nota à mão" one).
function Dashboard:currentLockTemplate()
    local ok, tpl = pcall(function()
        return self:lockTemplate()
    end)
    return ok and tpl or nil
end

--- What the lock uses (memory only): { bb, label, kind } or nil.
function Dashboard.lockHandnote()
    local cur = Dashboard._lock_handnote
    if cur and cur.bb then return cur end
    return nil
end

end
