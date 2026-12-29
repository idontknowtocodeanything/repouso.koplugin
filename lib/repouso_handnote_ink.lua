--[[--
7.12: Repouso's handwritten notes as a real Ink Away notebook
(https://github.com/EmirErtorer/ink-away.koplugin), with strokes its eraser,
lasso and undo can reach, instead of images. 7.13: both ways:
what changes there goes back to the note, and a new page from there becomes a note.

The notebook holds only these notes ("Notas do Repouso.inkaway", in the "Repouso" folder of
its library); no other is touched. The file is read and built by
Ink Away itself (ink/project); none of its code was copied.

What has been reconciled is in <notes folder>/inkaway.txt:
    caderno <notebook time> <path>
    ida-e-volta
    mexido (the notebook has something only Ink Away shows: text, image…)
    antigo <time> <path> (the pre-7.13 notebook, already copied into this one)
    <note> <ink time> <page in notebook> <checksum> <scale> <dx> <dy>
The checksum says whether the page changed in Ink Away; the time, whether the note changed here. Only one
side changed: the other follows. Both: both versions stay, each on a
page. A page deleted on one side is not deleted on the other, nor does it come back.
    nascida <note> <when its page was made, for Ink Away>
    fora <note>
7.34.1: its page left the notebook: the note is no longer shown nor sent, but its
file stays; it is shown again if the page returns.
The notebook point is the note's × scale + (dx, dy).
]]
local HN = require("repouso_handnote")

local Ink = {}

Ink.BOOK = "Notas do Repouso.inkaway"
Ink.STATE = "inkaway.txt"
Ink.MAX_FILE = 6 * 1024 * 1024  -- a larger notebook is not opened (Kindle memory)
Ink.AUTO_FILE = 1536 * 1024     -- nor reconciled on its own: only on request
Ink.MAX_POINTS = 300000         -- points per upload; the rest goes in the next

local function lfs()
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l or nil
end

local function mtime(path)
    local l = lfs()
    return l and tonumber((l.attributes(path, "modification"))) or nil
end

--- The checksum of a page's strokes (to know if it changed).
function Ink.sum(ops)
    local a, n = 7, 0
    local function add(v) a = (a * 31 + math.floor((tonumber(v) or 0) * 4 + 0.5)) % 2147483647 end
    for _, op in ipairs(type(ops) == "table" and ops or {}) do
        n = n + 1
        add(op.width); add(type(op.color) == "table" and op.color[1] or 0)
        for _, v in ipairs(type(op.pts) == "table" and op.pts or {}) do add(v) end
        for _, k in ipairs({ "x", "y", "w", "h", "angle", "alpha" }) do add(op[k]) end
        if op.kind ~= "ink" then add(#tostring(op.kind)) end
    end
    return n .. "-" .. a
end

local floor = math.floor
local function q4(v) return floor(v * 4 + 0.5) / 4 end

-- 7.20: any point outside the `w`×`h` sheet?
local function past(ops, w, h)
    for _, op in ipairs(ops) do
        local pts = type(op) == "table" and type(op.pts) == "table" and op.pts or {}
        for i = 1, #pts - 1, 2 do
            if (tonumber(pts[i]) or 0) > w or (tonumber(pts[i + 1]) or 0) > h then return true end
        end
    end
    return false
end

--- Where the Repouso page sits on the notebook's `w`×`h` sheet, with lines every
--- `gap`: in the middle; in height, in steps of one line, so the writing
--- stays on the ruling.
function Ink.place(page, w, h, gap)
    local k = math.min(1, w / page.w, h / page.h)
    local ox, oy = floor((w - page.w * k) / 2), floor((h - page.h * k) / 2)
    if gap and gap > 0 then oy = floor(oy / gap) * gap end
    return { k = k, ox = ox, oy = oy }
end

local function toOp(s, t)
    local pts, g = {}, s.g or 0
    for i = 1, #s - 1, 2 do pts[i], pts[i + 1] = q4(s[i] * t.k + t.ox), q4(s[i + 1] * t.k + t.oy) end
    return { kind = "ink", style = "solid", alpha = 255, width = math.max(1, q4((s.w or 1) * t.k)),
        color = g > 0 and { g, g, g } or nil, pts = pts }
end

--- The gray (0 black, 255 white) of an Ink Away stroke.
local function grayOf(op)
    local g, c = 0, op.color
    if type(c) == "table" then
        g = 0.3 * (tonumber(c[1]) or 0) + 0.59 * (tonumber(c[2]) or 0) + 0.11 * (tonumber(c[3]) or 0)
    end
    local a = math.max(0, math.min(255, tonumber(op.alpha) or 255))
    return floor(255 - (255 - g) * a / 255 + 0.5)
end

--- Does Repouso draw this? (ink and empty shapes)
local function drawable(op)
    return type(op) == "table" and type(op.pts) == "table" and not op.hidden and (not op.sym or op.sym == "off")
        and ((op.kind == "ink" and #op.pts >= 2) or (op.kind == "shape" and not op.fill and #op.pts >= 4))
end

--- An Ink Away stroke or shape as Repouso strokes. nil: what Repouso
--- does not draw (text, image, fill, symmetry).
local function toStrokes(op, t)
    if not drawable(op) then return nil end
    local lines
    if op.kind == "ink" then lines = { op.pts }
    else
        local ok, Shapes = pcall(require, "ink/shapes")
        local okl, l = pcall(function() return ok and Shapes.outlines(op) end)
        if okl and type(l) == "table" and #l > 0 then lines = l
        else
            local p = op.pts
            lines = {
                HN.shapePoints(({ rect = "rect", ellipse = "ellipse" })[op.shape] or "line", p[1], p[2], p[3], p[4]),
            }
        end
    end
    local out, g = {}, grayOf(op)
    for _, pts in ipairs(lines) do
        local s = { w = math.max(1, floor((tonumber(op.width) or 2) / t.k + 0.5)), g = g > 0 and g or nil }
        for i = 1, math.min(#pts - 1, 2 * HN.MAX_POINTS - 1), 2 do
            s[i], s[i + 1] = q4(((tonumber(pts[i]) or 0) - t.ox) / t.k), q4(((tonumber(pts[i + 1]) or 0) - t.oy) / t.k)
        end
        if #s >= 2 then out[#out + 1] = s end
    end
    return out
end

local function strokeKey(s) return (s.w or 1) .. ":" .. (s.g or 0) .. ":" .. table.concat(s, ",") end
local function pool(list, key)
    local by = {}
    for _, s in ipairs(list) do local k = key(s); by[k] = by[k] or {}; table.insert(by[k], s) end
    return by
end
local function take(by, k) return by[k] and table.remove(by[k], 1) end

--- The strokes of a Repouso page as Ink Away's, at place `t`. `there`: what is on the page there: what
--- didn't change here remains the same stroke (color, brush, pressure, shape), and
--- what Repouso doesn't draw stays underneath.
--- Returns the strokes and how many points they have.
function Ink.ops(page, t, there)
    local list, out, n = {}, {}, 0
    for _, s in ipairs(page.strokes) do if s.u and #s >= 2 then list[#list + 1] = s end end -- the highlighter under the ink
    for _, s in ipairs(page.strokes) do if not s.u and #s >= 2 then list[#list + 1] = s end end
    local same, gone = {}, {}
    if there then
        local by = pool(list, strokeKey)
        for _, op in ipairs(there) do
            local mine = toStrokes(op, t)
            if mine then
                local got = {}
                for i, m in ipairs(mine) do got[i] = take(by, strokeKey(m)) end
                if #got == #mine and #got > 0 then
                    same[got[1]] = op
                    for i = 2, #got do gone[got[i]] = true end
                else
                    for i = 1, #mine do local s = got[i]; if s then table.insert(by[strokeKey(s)], s) end end
                end
            elseif type(op) == "table" and (op.kind ~= "erase" or #out > 0) then out[#out + 1] = op end
        end
    end
    for _, s in ipairs(list) do
        if not gone[s] then
            out[#out + 1] = same[s] or toOp(s, t)
            n = n + #s / 2
        end
    end
    return out, n
end

--- Do the two pages have the same strokes?
local function sameInk(a, b)
    local function keys(p)
        local out = {}
        for _, s in ipairs(p.strokes) do out[#out + 1] = strokeKey(s) end
        table.sort(out)
        return table.concat(out, "|")
    end
    return keys(a) == keys(b)
end

--- Ink Away's eraser on the strokes that were already under it.
local function rub(p, op, t)
    local pts, r = op.pts, (tonumber(op.width) or 20) / 2 / t.k
    local step, lx, ly = math.max(1, r * 0.6), nil, nil
    local function at(x, y) HN.eraseArea(p, x, y, r); lx, ly = x, y end
    for i = 1, #pts - 1, 2 do
        local x, y = ((tonumber(pts[i]) or 0) - t.ox) / t.k, ((tonumber(pts[i + 1]) or 0) - t.oy) / t.k
        if lx then
            local x0, y0, d = lx, ly, math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
            local parts = math.min(400, floor(d / step))
            for k = 1, parts do at(x0 + (x - x0) * k / parts, y0 + (y - y0) * k / parts) end
        end
        if not lx or x ~= lx or y ~= ly then at(x, y) end
    end
end

--- The Ink Away page (`ops`, on a `w`×`h` sheet) as a Repouso page.
--- `old`: the previous note (a stroke unchanged there keeps its tip) or just its size. Returns the page,
--- its place on the sheet and whether something only Ink Away shows was left out; nil: too much ink.
function Ink.page(ops, t, old, w, h)
    local p = { v = 1, w = old.w, h = old.h, strokes = {}, ops = {}, redo = {} }
    local by = pool(old.strokes or {}, function(s) return Ink.sum({ toOp(s, t) }) end)
    local partial, total, from = false, 0, {}
    for _, op in ipairs(type(ops) == "table" and ops or {}) do
        if type(op) == "table" and op.kind == "erase" and type(op.pts) == "table" then rub(p, op, t); p.ops = {}
        else
            local was = type(op) == "table" and op.kind == "ink" and take(by, Ink.sum({ op }))
            local list = was and { was } or toStrokes(op, t)
            if not list then partial = true end
            for i, s in ipairs(list or {}) do
                from[s] = { op, i }
                p.strokes[#p.strokes + 1] = s
                total = total + #s / 2
            end
            if #p.strokes > HN.MAX_STROKES or total > HN.MAX_TOTAL then return nil end
        end
    end
    local out = false
    for _, s in ipairs(p.strokes) do
        for i = 1, #s - 1, 2 do
            if s[i] < 0 or s[i + 1] < 0 or s[i] > p.w - 1 or s[i + 1] > p.h - 1 then out = true end
        end
    end
    -- 7.31: what was on a hidden layer was never sent: it stays in the note
    for _, s in ipairs(old.unsent or {}) do p.strokes[#p.strokes + 1] = s end
    if out then
        -- written outside the note area: the notebook's whole sheet fits in it
        -- (and what exceeds the sheet, in a larger Ink Away page)
        local x0, y0 = 0, 0
        for _, s in ipairs(p.strokes) do
            for i = 1, #s - 1, 2 do
                local x, y = s[i] * t.k + t.ox, s[i + 1] * t.k + t.oy
                x0, y0, w, h = math.min(x0, x), math.min(y0, y), math.max(w, x + 1), math.max(h, y + 1)
            end
        end
        w, h = w - x0, h - y0
        local k = math.max(1, w / (p.w - 3), h / (p.h - 3))
        local n = { k = math.ceil(k * 1000) / 1000, ox = 0, oy = 0 }
        n.ox, n.oy = floor(x0 + (w - p.w * n.k) / 2), floor(y0 + (h - p.h * n.k) / 2)
        for i, s in ipairs(p.strokes) do
            local c = { w = math.max(1, floor((s.w or 1) * t.k / n.k + 0.5)), g = s.g, t = s.t, u = s.u }
            -- straight from the stroke there, to recognize it later; what the
            -- eraser cut, from the piece
            local o = from[s] and toStrokes(from[s][1], n)[from[s][2]]
            if o then
                c.w = o.w
                for j = 1, #o do c[j] = math.max(0, math.min((j % 2 == 1 and p.w or p.h) - 1, o[j])) end
            end
            for j = 1, o and 0 or #s - 1, 2 do
                c[j] = math.max(0, math.min(p.w - 1, q4((s[j] * t.k + t.ox - n.ox) / n.k)))
                c[j + 1] = math.max(0, math.min(p.h - 1, q4((s[j + 1] * t.k + t.oy - n.oy) / n.k)))
            end
            p.strokes[i] = c
        end
        t = n
    end
    return p, t, partial
end

local function idTime(id)
    local y, mo, d, hh, mm, ss = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)(%d%d)(%d*)")
    if not y then return 0 end
    return os.time {
        year = tonumber(y),
        month = tonumber(mo),
        day = tonumber(d),
        hour = tonumber(hh),
        min = tonumber(mm),
        sec = tonumber(ss) or 0,
    } or 0
end

--- Is the page `p`, with the number recorded for a note (`was`), still that one? Without
--- a record of when it was made: not if made after `at`, the last reconcile.
local function samePage(p, was, at)
    local made = tonumber(p.created) or 0
    if was.born then return made == was.born end
    return (at or 0) == 0 or made <= at
end

-- ---------------------------------------------------------------- what already was
function Ink.readState(dir)
    local st = { ids = {}, out = {} }
    local f = io.open(dir .. "/" .. Ink.STATE, "rb")
    if not f then return st end
    for line in f:lines() do
        local at, path = line:match("^caderno (%d+) (.+)$")
        if at then st.at, st.path = tonumber(at), path end
        if line == "mexido" then st.edited = true end
        if line == "ida-e-volta" then st.both = true end
        local om, op = line:match("^antigo (%d+) (.+)$")
        local gone = line:match("^fora ([%d%-]+)$")
        if gone then st.out[gone] = true end
        local bid, born = line:match("^nascida ([%d%-]+) (%d+)$")
        if bid and st.ids[bid] then st.ids[bid].born = tonumber(born) end
        if om then st.old = { mtime = tonumber(om), path = op } end
        local id, m, page, sum, rest = line:match("^([%d%-]+) (%d+) (%d+) (%S+)(.*)$")
        if id then
            local k, ox, oy = rest:match("^ (%S+) (%S+) (%S+)$")
            k, ox, oy = tonumber(k), tonumber(ox), tonumber(oy)
            st.ids[id] = {
                mtime = tonumber(m),
                page = tonumber(page),
                sum = sum,
                t = k and k > 0 and ox and oy and { k = k, ox = ox, oy = oy } or nil,
            }
        end
    end
    f:close()
    return st
end

--- 7.34.1: the notes in `dir` that Repouso shows, oldest to newest: all but those
--- whose page left the notebook.
function Ink.shown(dir)
    local ids = HN.list(dir)
    if #ids == 0 then return ids end
    local st, out = Ink.readState(dir), {}
    local gone = st.out
    if next(gone) == nil or not (st.path and mtime(st.path)) then return ids end -- without the notebook, all
    for _, id in ipairs(ids) do if not gone[id] then out[#out + 1] = id end end
    return out
end

--- Write to a temporary file and swap only if everything reached the disk (with a full
--- disk, it is the close that fails).
local function write(path, text)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local Safe = require("repouso_safe")
    local okw = f:write(text)
    if okw and Safe.syncFile then okw = Safe.syncFile(f) end -- 7.28: a power cut doesn't truncate the notebook
    local okc = f:close()
    if not okw or not okc or not os.rename(tmp, path) then os.remove(tmp); return false end
    if Safe.syncDirs then pcall(Safe.syncDirs, { [path:match("^(.*)/[^/]*$") or "."] = true }) end
    return true
end

local function writeState(dir, st)
    local out, ids = { string.format("caderno %d %s", st.at or 0, st.path), "ida-e-volta" }, {}
    for id in pairs(st.ids) do ids[#ids + 1] = id end
    table.sort(ids)
    if st.edited then out[#out + 1] = "mexido" end
    if st.old then out[#out + 1] = string.format("antigo %d %s", st.old.mtime, st.old.path) end
    for _, id in ipairs(ids) do
        local s = st.ids[id]
        out[#out + 1] = string.format("%s %d %d %s", id, s.mtime, s.page, s.sum)
            .. (s.t and string.format(" %.10g %d %d", s.t.k, s.t.ox, s.t.oy) or "")
        if s.born then out[#out + 1] = string.format("nascida %s %d", id, s.born) end
    end
    ids = {}
    for id in pairs(st.out) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do out[#out + 1] = "fora " .. id end
    return write(dir .. "/" .. Ink.STATE, table.concat(out, "\n") .. "\n")
end

--- The sent notebook, unchanged on that side: the same notes Repouso
--- already shows (doesn't appear twice in the list, nor on the lock). The old
--- notebook, once copied, too.
function Ink.isCopy(dir, path, m)
    if type(path) ~= "string" then return false end
    local st = Ink.readState(dir)
    if st.old and st.old.path == path then return (m or 0) <= st.old.mtime end
    if path:sub(-#Ink.BOOK) ~= Ink.BOOK then return false end
    return st.path == path and st.at ~= nil and not st.edited and (m or 0) <= st.at + 1
end

-- ---------------------------------------------------------------- reconcile
--- Is the notebook open in Ink Away now? (it would write over it)
local function isOpen(path)
    local ok, UIManager = pcall(require, "ui/uimanager")
    for _, w in ipairs(ok and UIManager._window_stack or {}) do
        local v = type(w) == "table" and w.widget
        if type(v) == "table" and v.doc_path == path then return true end
    end
    return false
end

--- Still need to copy the old notebook `old`? Only once; too large, together with
--- `size` (the regular one's): "big", and both stay as they are.
local function wantsOld(st, old, size)
    if type(old) ~= "string" or old:sub(-#Ink.BOOK) == Ink.BOOK or (st.old and st.old.path == old) then return false end
    local l = lfs()
    local a = l and l.attributes(old)
    if type(a) ~= "table" or a.mode ~= "file" then return false end
    return (a.size or 0) + (size or 0) > Ink.AUTO_FILE and "big" or not isOpen(old)
end

--- Copy the pages of `old` (an already read Ink Away notebook) to the end of
--- `data`, whole: texts and images too. Those already there and blank
--- ones are left out. Returns how many went.
local function adopt(data, old, dw, dh)
    local top, have, n, ids, new = 0, {}, 0, {}, {}
    -- the same page: made in the same second (even if changed); without the time, with the same strokes
    local function key(p) return (tonumber(p.created) or 0) > 0 and tonumber(p.created) or Ink.sum(p.ops) end
    for _, p in ipairs(data.pages) do
        if type(p) == "table" then top = math.max(top, tonumber(p.id) or 0); have[key(p)] = tonumber(p.id) or true end
    end
    for _, p in ipairs(type(old.pages) == "table" and old.pages or { { ops = old.ops } }) do
        if type(p) == "table" and p.ops == nil and p.id == nil then p = { ops = p } end -- a very old file
        if type(p) == "table" and type(p.ops) == "table" and #p.ops > 0 then
            local there = have[key(p)]
            if there then ids[p.id or 0] = there
            else
                local c = {}
                for k, v in pairs(p) do c[k] = v end
                top = top + 1; n = n + 1
                ids[p.id or 0] = top
                c.id, c.src = top, nil
                -- on a sheet larger than this notebook's, the page stays large
                local wx = (tonumber(p.wx) or tonumber(old.wx) or 1) * math.max(1, (tonumber(old.w) or dw) / dw)
                local hx = (tonumber(p.hx) or tonumber(old.hx) or 1) * math.max(1, (tonumber(old.h) or dh) / dh)
                c.wx, c.hx = wx > 1 and wx or nil, hx > 1 and hx or nil
                data.pages[#data.pages + 1], new[#new + 1] = c, c
            end
        end
    end
    -- the links between the copied pages
    for _, p in ipairs(new) do
        for _, op in ipairs(p.ops) do
            local to = type(op) == "table" and op.kind == "link" and type(op.to) == "table" and not op.to.path and op.to
            if to and to.id and type(ids[to.id]) == "number" then to.id, to.page = ids[to.id], nil end
        end
    end
    return n
end

--- Did what is at `path` change since the last reconcile, or is `old` still to be copied?
--- (only looks at file times)
function Ink.stale(dir, path, old)
    local m = mtime(path)
    local st = Ink.readState(dir)
    if wantsOld(st, old, m and tonumber((lfs().attributes(path, "size")))) == true then return true end
    if not m then return false end
    return st.path ~= path or not st.both or st.at ~= m
end

--- Reconcile the notes in `dir` with the notebook, both ways. `o`: { root (the library), w, h, paper,
--- gap, only (the notes to send; nil: all), auto (without anyone asking), create (make the notebook
--- even with no note), old (the notebook Repouso opened before 7.13: copied once, without touching
--- it) }. Returns { sent, updated (in the notebook), pulled, came (in Repouso), partial, same, failed,
--- left, path, notes (the notes that changed here), copied (pages of the old notebook), old_big }, or
--- nil and the reason: "off" (Ink Away off), "open", "big", "damaged" or "write".
function Ink.sync(dir, o)
    -- between updating to 7.31 and restarting, the old notebook still separates layers: wait
    if HN.Layers then return nil, "open" end
    local okp, Project = pcall(require, "ink/project")
    if
        not okp
        or type(Project) ~= "table"
        or type(Project.load) ~= "function"
        or type(Project.serializeNotebook) ~= "function"
    then
        return nil, "off"
    end
    local l = lfs()
    if not l or not o.root then return nil, "off" end
    local folder = o.root .. "/Repouso"
    if l.attributes(folder, "mode") ~= "directory" then pcall(l.mkdir, folder) end
    local path = folder .. "/" .. Ink.BOOK
    if isOpen(path) then return nil, "open" end
    -- 7.34.1: power cut while Ink Away was replacing it: the notebook is still in the
    -- temporary file. A new one would be written over it
    if not l.attributes(path, "mode") and l.attributes(path .. ".tmp", "mode") == "file" then
        local ok, d = pcall(Project.load, path .. ".tmp")
        if ok and type(d) == "table" and type(d.pages) == "table" then pcall(os.rename, path .. ".tmp", path) end
    end
    local st = Ink.readState(dir)
    local size = l.attributes(path, "size")
    if size and size > (o.auto and Ink.AUTO_FILE or Ink.MAX_FILE) then return nil, "big" end
    -- deleted, or another library: everything goes again
    if not size or st.path ~= path then st = { ids = {}, old = st.old, out = {} } end

    -- what changed here since last time (without reading the notebook, if nothing changed)
    local r = {
        sent = 0,
        updated = 0,
        pulled = 0,
        came = 0,
        partial = 0,
        same = 0,
        failed = 0,
        left = 0,
        path = path,
        notes = {},
    }
    local ids, todo = HN.list(dir), {}
    for _, id in ipairs(ids) do
        local m = mtime(HN.path(dir, id))
        if st.out[id] or m and st.ids[id] and st.ids[id].mtime == m then r.same = r.same + 1
        elseif m then todo[#todo + 1] = { id = id, mtime = m } end
    end
    local create = o.create and not size
    local wants = wantsOld(st, o.old, size)
    r.old_big = wants == "big" or nil
    if #todo == 0 and not create and wants ~= true and (not size or (st.both and st.at == mtime(path))) then
        return r
    end

    local data
    if size then
        local ok, d = pcall(Project.load, path)
        if not ok or type(d) ~= "table" or type(d.pages) ~= "table" then return nil, "damaged" end
        data = d
    else
        data = {
            w = o.w,
            h = o.h,
            pages = {},
            template = { style = o.paper or "lines", size = o.gap or 40, strength = 45 },
        }
    end
    local dw, dh = tonumber(data.w) or o.w, tonumber(data.h) or o.h
    local gap = type(data.template) == "table" and tonumber(data.template.size) or o.gap
    local function save()
        -- whatever else is in the file stays in it
        local extra = {}
        for k, v in pairs(data) do
            if
                not ({ v = 1, w = 1, h = 1, wx = 1, hx = 1, template = 1, toc = 1, pages = 1, deck = 1, cards = 1 })[k]
            then
                extra[k] = v
            end
        end
        local oks, text = pcall(Project.serializeNotebook, data, nil, extra)
        if not oks or type(text) ~= "string" or (type(Project.loads) == "function" and not Project.loads(text)) then
            return "damaged"
        end
        if not write(path, text) then return "write" end
    end
    if wants == true then
        local at = mtime(o.old)
        local ok, old = pcall(Project.load, o.old)
        if ok and type(old) == "table" and (type(old.pages) == "table" or type(old.ops) == "table") then
            r.copied = adopt(data, old, dw, dh)
            -- saved before anything: if something fails later, they are already in the notebook
            local why = r.copied > 0 and save()
            if why then return nil, why end
            st.old = { mtime = at or 0, path = o.old }
        else
            r.failed = r.failed + 1
            st.old = { mtime = 0, path = o.old }
        end -- unreadable: don't retry each time, and stays in the list
    end
    local by, top, sums = {}, 0, {}
    for _, p in ipairs(data.pages) do
        if type(p) == "table" and type(p.id) == "number" then
            by[p.id] = p
            if p.id > top then top = p.id end
        end
    end
    local function sumOf(p) sums[p] = sums[p] or Ink.sum(p.ops); return sums[p] end
    local function load(id)
        local ok, page = pcall(HN.load, dir, id)
        return ok and page or nil
    end

    -- 1) from Ink Away to here
    local mapped, taken, note_w, note_h = {}, {}, nil, nil
    for _, id in ipairs(ids) do taken[id] = true end
    -- 7.34.1: Ink Away gives the number of a deleted last page to the next new one: a
    -- page is only the note's if it was also made at the same time, or the new
    -- drawing would be saved over the note
    local lost = {}
    for id, was in pairs(st.ids) do
        taken[id] = true
        local p = by[was.page]
        if p and not mapped[p.id] and samePage(p, was, st.at) then mapped[p.id] = id else lost[#lost + 1] = id end
    end
    table.sort(lost)
    local missing = {}
    for _, id in ipairs(lost) do
        local was, found = st.ids[id], nil
        local born = was.born or idTime(id)
        for _, p in ipairs(born > 0 and data.pages or {}) do -- back from the trash, under another number
            if type(p) == "table" and type(p.id) == "number" and not mapped[p.id] and p.created == born
                and (not found or sumOf(p) == was.sum) then found = p end
        end
        if found then was.page, mapped[found.id] = found.id, id
        elseif #data.pages > 0 and not st.out[id] then missing[#missing + 1] = id end
    end
    -- none of the notes is in it: another notebook under the same name, not sheets
    -- deleted one by one. The notes go to it, instead of all being hidden
    local other = #missing > 1 and next(mapped) == nil
    for _, id in ipairs(missing) do
        if other then
            st.ids[id] = nil
            local m, listed = mtime(HN.path(dir, id)), false
            for _, it in ipairs(todo) do listed = listed or it.id == id end
            if m and not listed then todo[#todo + 1] = { id = id, mtime = m }; r.same = r.same - 1 end
        else
            st.out[id], r.turned = true, true
        end
    end
    -- the record was lost: is the same page already there?
    for _, id in ipairs(ids) do
        if not st.ids[id] then
            local born, page = idTime(id), nil
            for _, p in ipairs(data.pages) do
                if
                    type(p) == "table"
                    and p.id
                    and not mapped[p.id]
                    and (p.created == born or (tonumber(p.created) or 0) <= 0)
                then
                    page = page or load(id)
                    local t = page and Ink.place(page, dw, dh, gap)
                    local same = t and Ink.sum(Ink.ops(page, t)) == sumOf(p)
                    if t and not same then
                        -- or the note came from it
                        local got, at = Ink.page(p.ops, t, { w = page.w, h = page.h }, dw, dh)
                        if got and sameInk(got, page) then same, t = true, at end
                    end
                    if same then
                        st.ids[id] = { mtime = mtime(HN.path(dir, id)) or 0, page = p.id, sum = sumOf(p), t = t }
                        mapped[p.id] = id
                        taken[id] = true
                        break
                    end
                end
            end
        end
    end
    for id in pairs(st.out) do -- the page is there again
        local was = st.ids[id]
        if was and mapped[was.page] == id then st.out[id], r.turned = nil, true end
    end
    local retry -- a note could not be written (full disk): the notebook is read again next time
    -- write page `p` of the notebook here into note `id`
    local function pull(id, p, old, t)
        local page, at, partial = Ink.page(p.ops, t, old, dw, dh)
        if partial then r.partial = r.partial + 1 end
        if not page then r.failed = r.failed + 1; return false end
        local ok, saved = pcall(HN.save, dir, id, page)
        if not ok or not saved then r.failed, retry = r.failed + 1, true; return false end
        st.ids[id] = { mtime = mtime(HN.path(dir, id)) or os.time(), page = p.id, sum = sumOf(p), t = at }
        if old.unsent then -- 7.31: the strokes that were hidden now go to the notebook
            todo[#todo + 1] = { id = id, mtime = st.ids[id].mtime }
            st.ids[id].mtime = 0
        end
        mapped[p.id], taken[id] = id, true
        r.notes[#r.notes + 1] = id
        return true
    end
    for _, p in ipairs(data.pages) do
        local id = type(p) == "table" and p.id and mapped[p.id]
        local was = id and st.ids[id]
        if was and sumOf(p) ~= was.sum then
            local m = mtime(HN.path(dir, id))
            -- 7.28: another time, even earlier (clock behind). Only the time changed, not the strokes: no copy
            local mine = m and m ~= was.mtime and load(id)
            if m and m ~= was.mtime
                and not (mine and was.t and Ink.sum(Ink.ops(mine, was.t)) == was.sum) then
                -- changed on both sides: the one there becomes another note, the one here goes as another page
                st.ids[id], mapped[p.id] = nil, nil
            else
                local old = m and load(id)
                if m and not old then r.failed = r.failed + 1
                else
                    old = old or { w = o.pw or dw, h = o.ph or dh }
                    if pull(id, p, old, was.t or Ink.place(old, dw, dh, gap)) then r.pulled = r.pulled + 1 end
                end
            end
        end
    end
    for _, p in ipairs(data.pages) do
        if type(p) == "table" and type(p.id) == "number" and not mapped[p.id] then
            local any = false
            for _, op in ipairs(type(p.ops) == "table" and p.ops or {}) do
                if drawable(op) then any = true; break end
            end
            if any then
                if not note_w then
                    -- the size of the other notes
                    local last = #ids > 0 and load(ids[#ids])
                    if last and last.w > last.h then last = nil end -- 7.20: written in landscape, on the desk clock
                    note_w, note_h = last and last.w or o.pw or dw, last and last.h or o.ph or dh
                end
                local born = tonumber(p.created) or 0
                if born <= 0 then born = tonumber(p.modified) or 0 end
                local blank = { w = note_w, h = note_h }
                if pull(HN.newId(born > 0 and born or os.time(), taken), p, blank, Ink.place(blank, dw, dh, gap)) then
                    r.came = r.came + 1
                end
            elseif type(p.ops) == "table" and #p.ops > 0 then
                r.partial = r.partial + 1
            end
        end
    end

    -- 2) from here to Ink Away
    local points, changed = 0, 0
    for _, it in ipairs(todo) do
        local was = st.ids[it.id]
        if st.out[it.id] or was and was.mtime == it.mtime then r.same = r.same + 1 -- recognized, or just came from there
        elseif points > Ink.MAX_POINTS then r.left = r.left + 1
        else
            local page = load(it.id)
            if not page then r.failed = r.failed + 1
            else
                local there = was and mapped[was.page] == it.id and by[was.page]
                local t = there and was.t or Ink.place(page, dw, dh, gap)
                local ops, n = Ink.ops(page, t, there and there.ops)
                if there and past(ops, dw, dh) and not past(there.ops, dw, dh) then -- the note grew
                    t = Ink.place(page, dw, dh, gap)
                    ops, n = Ink.ops(page, t, there.ops)
                end
                points = points + n
                local sum = Ink.sum(ops)
                if there then
                    if sum == sumOf(there) then r.same = r.same + 1
                    else
                        there.ops, there.modified = ops, it.mtime
                        r.updated, changed = r.updated + 1, changed + 1
                    end
                    st.ids[it.id] = { mtime = it.mtime, page = there.id, sum = sum, t = t }
                elseif #ops > 0 then -- blank and new: nothing to send
                    top = top + 1
                    by[top], mapped[top] = {
                        id = top,
                        ops = ops,
                        title = HN.idLabel(it.id),
                        created = idTime(it.id),
                        modified = it.mtime,
                    }, it.id
                    data.pages[#data.pages + 1] = by[top]
                    r.sent, changed = r.sent + 1, changed + 1
                    st.ids[it.id] = { mtime = it.mtime, page = top, sum = sum, t = t }
                end
            end
        end
    end
    st.path = path
    if create and #data.pages == 0 then
        -- it is about to be opened: with a blank sheet
        data.pages[1] = { id = 1, ops = {}, created = os.time(), modified = os.time() }
        changed = 1
    end
    local why
    if changed > 0 then why = save() end
    if why then
        -- what came from there is already saved; what was going is left for next time
        if #r.notes == 0 then return nil, why end
        local keep = Ink.readState(dir)
        if keep.path ~= path then keep = { ids = {}, out = {} } end
        keep.old = st.old
        for _, id in ipairs(r.notes) do
            for k, was in pairs(keep.ids) do if was.page == st.ids[id].page then keep.ids[k] = nil end end
            keep.ids[id] = st.ids[id]
        end
        keep.path, keep.at = path, keep.at or 0
        writeState(dir, keep)
        return nil, why, r
    end
    -- a text or image only there: the notebook stays in the notes list
    st.edited = false
    for _, p in ipairs(data.pages) do
        for _, op in ipairs(type(p) == "table" and type(p.ops) == "table" and p.ops or {}) do
            if type(op) == "table" and op.kind ~= "erase" and not drawable(op) then st.edited = true end
        end
    end
    for id, was in pairs(st.ids) do
        local p = by[was.page]
        if p and mapped[p.id] == id then was.born = tonumber(p.created) or 0 end
    end
    st.at = retry and 0 or mtime(path) or os.time()
    r.recorded = writeState(dir, st)
    return r
end

return Ink
