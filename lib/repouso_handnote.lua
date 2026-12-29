--[[--
7.6.9: handwritten notes. Logic only: a page's strokes, the eraser, the file and
the drawing of each stroke into an image. 7.34.1: writing is only in Ink Away
(repouso_inkaway.lua); here the notes are matched with it, listed and shown.

File (text, one stroke per line, integer page coordinates):
    repouso-tinta 1 <width> <height>
    <thickness> x,y x,y ...   or   <thickness>:<gray>:<tip> x,y ...
(7.9: gray, 0 black to 255 white, and tip "s" square; without them, black
and round, as before. 7.10: quarter pixels in what was written zoomed.
From 7.10 to 7.30 there were layers: the stroke's at the end, <thickness>:<gray>:<tip>:
<layer>, and a line "camada <number> [oculta] [atual]" per layer, bottom
to top. 7.31: read into a single sheet, see `flatten`.)
]]
local HN = {}

HN.ERASER = 18            -- eraser radius
HN.MIN_STEP = 2           -- points closer than this are not added
HN.MAX_POINTS = 4000      -- per stroke (a giant stroke is cut)
HN.MAX_STROKES = 3000     -- per page

--- New page, the size of the drawing area.
function HN.new(w, h)
    return { v = 1, w = math.floor(w), h = math.floor(h), strokes = {}, ops = {}, redo = {} }
end

local function clamp(v, lo, hi) return v < lo and lo or v > hi and hi or v end

-- 7.10: with zoom, the page keeps quarter pixels (enlarged writing comes out smooth)
local function snap(p, v)
    if p.fine then return math.floor(v * 4 + 0.5) / 4 end
    return math.floor(v + 0.5)
end

HN.MAX_OPS = 200        -- steps that can be undone
HN.MAX_TOTAL = 150000   -- 7.7.1: points in the whole page (Kindle memory)

-- 7.7.1: every action enters history here (with a cap)
local function pushOp(p, op)
    p.ops = p.ops or {}
    p.ops[#p.ops + 1] = op
    if #p.ops > HN.MAX_OPS then table.remove(p.ops, 1) end
end
HN.pushOp = pushOp

--- Starts a stroke at (x, y) with thickness `width`.
function HN.begin(p, x, y, width, gray, tip, under)
    if #p.strokes >= HN.MAX_STROKES or (p.total or 0) >= HN.MAX_TOTAL then return nil end
    p.total = (p.total or 0) + 1
    x, y = clamp(snap(p, x), 0, p.w - 1), clamp(snap(p, y), 0, p.h - 1)
    local s = { w = math.floor(width or 4), x, y }
    if gray and gray > 0 then s.g = math.floor(gray) end
    if tip == "s" then s.t = "s" end
    if under then s.u = true end
    p.strokes[#p.strokes + 1] = s
    p.cur = s
    pushOp(p, { stroke = s })
    p.redo = {}
    return s
end

--- Continues the current stroke to (x, y). Returns the new segment
--- (x0, y0, x1, y1) to draw, or nil if the finger barely moved.
function HN.extend(p, x, y)
    local s = p.cur
    if not s then return nil end
    x, y = clamp(snap(p, x), 0, p.w - 1), clamp(snap(p, y), 0, p.h - 1)
    local n = #s
    local lx, ly = s[n - 1], s[n]
    local least = p.step or HN.MIN_STEP
    if math.abs(x - lx) < least and math.abs(y - ly) < least then return nil end
    if n / 2 >= HN.MAX_POINTS or (p.total or 0) >= HN.MAX_TOTAL then return nil end
    p.total = (p.total or 0) + 1
    s[n + 1], s[n + 2] = x, y
    return lx, ly, x, y
end

--- Ends the current stroke.
function HN.finish(p)
    local s = p.cur
    p.cur = nil
    return s
end

-- squared distance from (px, py) to segment (ax, ay)-(bx, by)
local function dist2(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len = dx * dx + dy * dy
    local t = len > 0 and ((px - ax) * dx + (py - ay) * dy) / len or 0
    t = clamp(t, 0, 1)
    local cx, cy = ax + t * dx - px, ay + t * dy - py
    return cx * cx + cy * cy
end

--- Where segment (ax, ay)-(bx, by) enters and leaves the eraser circle:
--- { xe, ye, xs, ys } (nil on the side that stayed inside it).
function HN.cutSegment(ax, ay, bx, by, x, y, lim)
    local dx, dy = bx - ax, by - ay
    local a = dx * dx + dy * dy
    if a == 0 then return nil end
    local b = (ax - x) * dx + (ay - y) * dy
    local d = b * b - a * ((ax - x) ^ 2 + (ay - y) ^ 2 - lim)
    if d < 0 then return nil end
    d = math.sqrt(d)
    local t0, t1 = (-b - d) / a, (-b + d) / a
    local r = function(v) return math.floor(v + 0.5) end
    local out = {}
    if t0 > 0 and t0 < 1 then out[1], out[2] = r(ax + dx * t0), r(ay + dy * t0) end
    if t1 > 0 and t1 < 1 then out[3], out[4] = r(ax + dx * t1), r(ay + dy * t1) end
    return out
end

--- 7.9: the area eraser (like Ink Away's): removes only the part of the stroke
--- under the eraser; the rest stays, in pieces. Returns how many strokes changed.
function HN.eraseArea(p, x, y, r, group)
    r = r or HN.ERASER
    local changed = {}
    for i = #p.strokes, 1, -1 do
        local s = p.strokes[i]
        local lim = (r + (s.w or 1) / 2) ^ 2
        -- 7.9.2: first see whether the eraser hits the stroke; only then split it
        -- (splitting all on every frame filled memory with copies)
        local pieces, cur, hit = {}, nil, false
        local touched = #s == 2 and (s[1] - x) ^ 2 + (s[2] - y) ^ 2 <= lim
        for k = 1, #s - 3, 2 do
            if dist2(x, y, s[k], s[k + 1], s[k + 2], s[k + 3]) <= lim then touched = true; break end
        end
        for k = 1, touched and #s - 1 or 0, 2 do
            local px, py = s[k], s[k + 1]
            local gone = (px - x) ^ 2 + (py - y) ^ 2 <= lim
            -- a long segment passing through the eraser also counts
            if not gone and k > 1 and dist2(x, y, s[k - 2], s[k - 1], px, py) <= lim then
                gone = true
            end
            local cut = gone and k > 1 and HN.cutSegment(s[k - 2], s[k - 1], px, py, x, y, lim)
            if cut then
                hit = true
                if cut[1] and cur then cur[#cur + 1], cur[#cur + 2] = cut[1], cut[2] end
                cur = nil
                if cut[3] then
                    cur = { w = s.w, g = s.g, t = s.t, u = s.u, cut[3], cut[4], px, py }
                    pieces[#pieces + 1] = cur
                end
            elseif gone then
                hit = true
                cur = nil
            else
                if not cur then
                    cur = { w = s.w, g = s.g, t = s.t, u = s.u }
                    pieces[#pieces + 1] = cur
                end
                cur[#cur + 1], cur[#cur + 2] = px, py
            end
        end
        if hit then
            table.remove(p.strokes, i)
            for n, piece in ipairs(pieces) do table.insert(p.strokes, i + n - 1, piece) end
            table.insert(changed, 1, { i = i, s = s, add = pieces })
        end
    end
    if #changed > 0 then
        local last = p.ops and p.ops[#p.ops]
        if group and group.op and last == group.op then
            last.parts[#last.parts + 1] = changed
        else
            local op = { parts = { changed } }
            if group then group.op = op end
            pushOp(p, op)
        end
        p.redo = {}
    end
    return #changed
end

--- 7.9: the points of a shape from (x0, y0) to (x1, y1): "line", "arrow",
--- "rect" or "ellipse" (a list x, y, x, y...).
function HN.shapePoints(kind, x0, y0, x1, y1)
    local r = function(v) return math.floor(v + 0.5) end
    if kind == "rect" then
        return { r(x0), r(y0), r(x1), r(y0), r(x1), r(y1), r(x0), r(y1), r(x0), r(y0) }
    elseif kind == "ellipse" then
        local cx, cy, rx, ry = (x0 + x1) / 2, (y0 + y1) / 2, math.abs(x1 - x0) / 2, math.abs(y1 - y0) / 2
        local pts, n = {}, 48
        for k = 0, n do
            local a = 2 * math.pi * k / n
            pts[#pts + 1], pts[#pts + 2] = r(cx + rx * math.cos(a)), r(cy + ry * math.sin(a))
        end
        return pts
    elseif kind == "arrow" then
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 1 then return { r(x0), r(y0), r(x1), r(y1) } end
        local hl = math.min(len * 0.35, 28)
        local ux, uy = dx / len, dy / len
        local ax, ay = x1 - hl * (ux * 0.866 - uy * 0.5), y1 - hl * (uy * 0.866 + ux * 0.5)
        local bx, by = x1 - hl * (ux * 0.866 + uy * 0.5), y1 - hl * (uy * 0.866 - ux * 0.5)
        return { r(x0), r(y0), r(x1), r(y1), r(ax), r(ay), r(x1), r(y1), r(bx), r(by) }
    end
    return { r(x0), r(y0), r(x1), r(y1) }
end

--- Empty page?
function HN.empty(p) return not p or #p.strokes == 0 end

--- File text.
function HN.serialize(p)
    local out = { string.format("repouso-tinta 1 %d %d", p.w, p.h) }
    for _, s in ipairs(p.strokes) do
        local pts = {}
        for k = 1, #s - 1, 2 do pts[#pts + 1] = s[k] .. "," .. s[k + 1] end
        local head = tostring(s.w or 1)
        if s.g or s.t or s.u then head = head .. ":" .. (s.g or 0) .. ":" .. (s.u and "m" or (s.t or "r")) end
        if #pts > 0 then out[#out + 1] = head .. " " .. table.concat(pts, " ") end
    end
    return table.concat(out, "\n") .. "\n"
end

--- 7.31: layers were removed. The strokes of `p` (each one's layer in `of`) on a single
--- sheet, bottom to top, and the drawing stays the same: a marker that covered the ink of a
--- lower layer stays on top of it. What was hidden appears in its place (the
--- marker, under the ink) and also stays in `p.unsent`: the Ink Away notebook never
--- received it. The file only changes when the page is saved.
local function flatten(p, layers, of)
    local by, out, inked = {}, {}, false
    for _, l in ipairs(layers) do by[l.id] = by[l.id] or { hidden = l.hidden } end
    -- a stroke of a layer not in the list: on the bottom one
    for _, s in ipairs(p.strokes) do table.insert(by[of[s]] or by[layers[1].id], s) end
    for _, l in ipairs(layers) do
        local t, ink = by[l.id], {}
        by[l.id] = {}
        for _, s in ipairs(t) do
            if s.u then
                out[#out + 1] = s
                if inked and not t.hidden then s.u = nil end
            else ink[#ink + 1] = s end
            if t.hidden then p.unsent = p.unsent or {}; table.insert(p.unsent, s) end
        end
        for _, s in ipairs(ink) do out[#out + 1] = s end
        inked = inked or #ink > 0 and not t.hidden
    end
    p.strokes = out
end

--- The page from a file's text (nil if not one). A page of another
--- size (another device, another orientation) is fitted to size `w`×`h`.
function HN.deserialize(text, w, h)
    if type(text) ~= "string" then return nil end
    local pw, ph = text:match("^repouso%-tinta 1 (%d+) (%d+)")
    pw, ph = tonumber(pw), tonumber(ph)
    if not pw or pw < 1 or ph < 1 then return nil end
    w, h = w or pw, h or ph
    local sx, sy = w / pw, h / ph
    local p = HN.new(w, h)
    local first, layers, of = true, {}, {}
    for line in text:gmatch("[^\n]+") do
        if first then
            first = false
        elseif #p.strokes < HN.MAX_STROKES then
            local width, opt, rest = line:match("^(%d+)([:%w]*) (.+)$")
            if width then
                local s = { w = math.min(tonumber(width), 100) } -- a broken number does not freeze the drawing
                local g, tip, l = opt:match("^:(%d+):?(%a?):?(%d*)")
                if g and tonumber(g) > 0 then s.g = tonumber(g) end
                if tip == "s" then s.t = "s" elseif tip == "m" then s.t, s.u = "s", true end
                of[s] = tonumber(l) or 1
                for x, y in rest:gmatch("(%-?[%d%.]+),(%-?[%d%.]+)") do
                    if #s / 2 >= HN.MAX_POINTS or (p.total or 0) >= HN.MAX_TOTAL then break end
                    p.total = (p.total or 0) + 1
                    x, y = tonumber(x) or 0, tonumber(y) or 0
                    s[#s + 1] = clamp(sx == 1 and x or math.floor(x * sx + 0.5), 0, w - 1)
                    s[#s + 1] = clamp(sy == 1 and y or math.floor(y * sy + 0.5), 0, h - 1)
                end
                if #s >= 2 then p.strokes[#p.strokes + 1] = s end
            else
                local id, how = line:match("^camada (%d+)(.*)$")
                if id then layers[#layers + 1] = { id = tonumber(id), hidden = how:find("oculta", 1, true) ~= nil } end
            end
        end
    end
    if #layers > 0 then flatten(p, layers, of) end
    return p
end

--- How far the page ink reaches, also that of undo: x, y.
function HN.extent(p)
    local mx, my = 0, 0
    local function see(s)
        for k = 1, #s - 1, 2 do
            if s[k] > mx then mx = s[k] end
            if s[k + 1] > my then my = s[k + 1] end
        end
    end
    for _, s in ipairs(p.strokes) do see(s) end
    for _, list in ipairs({ p.ops or {}, p.redo or {} }) do
        for _, op in ipairs(list) do
            if op.stroke or op.shape then see(op.stroke or op.shape) end
            for _, part in ipairs(op.parts or { op.removed }) do for _, it in ipairs(part) do see(it.s) end end
        end
    end
    return mx, my
end

--- 7.9.2: the sheet changed size: the page stays the same (no stretching, with
--- undo) when the ink fits; else, returns a uniformly reduced copy.
--- 7.20: `scale`, `full_w`, `full_h`: how much it was reduced and its size (HN.unfit).
function HN.refit(p, w, h)
    local mx, my = HN.extent(p)
    if mx < w and my < h then
        if p.scale then p.full_w, p.full_h = p.full_w or p.w, p.full_h or p.h end
        p.w, p.h = math.floor(w), math.floor(h)
        return p
    end
    local k = math.min(1, (w - 1) / math.max(1, mx), (h - 1) / math.max(1, my))
    local q = HN.new(w, h)
    for _, s in ipairs(p.strokes) do
        local c = { w = s.w, g = s.g, t = s.t, u = s.u }
        for i = 1, #s do c[i] = math.floor(s[i] * k * 4 + 0.5) / 4 end
        q.strokes[#q.strokes + 1] = c
        q.total = (q.total or 0) + #s / 2
    end
    q.scale, q.full_w, q.full_h = k * (p.scale or 1), p.full_w or p.w, p.full_h or p.h
    return q
end

--- 7.20: the page at the size it was written: opened on a smaller sheet (landscape, on the
--- desk clock), it is saved without shrinking.
function HN.unfit(p)
    local k = p.scale
    if not k or k >= 1 then return p end
    local q = HN.new(p.full_w, p.full_h)
    for _, s in ipairs(p.strokes) do
        local c = { w = s.w, g = s.g, t = s.t, u = s.u }
        for i = 1, #s, 2 do
            c[i], c[i + 1] = math.floor(s[i] / k + 0.5), math.floor(s[i + 1] / k + 0.5)
            q.w, q.h = math.max(q.w, c[i] + 1), math.max(q.h, c[i + 1] + 1)
        end
        q.strokes[#q.strokes + 1] = c
        q.total = (q.total or 0) + #s / 2
    end
    return q
end

---------------------------------------------------------------------------
-- drawing (on any object with paintRect(x, y, w, h, color): the KOReader
-- screen or an image)
---------------------------------------------------------------------------
-- 7.9: the round tip, in bands (one line of pixels per band)
local discs = {}
local function disc(w)
    local d = discs[w]
    if d then return d end
    d = {}
    local rr = w / 2
    local top = math.floor(-rr + 0.5)
    for dy = top, top + w - 1 do
        local yc = dy + 0.5
        local half = math.sqrt(math.max(0, rr * rr - yc * yc))
        local x0 = math.floor(-half + 0.5)
        local x1 = math.floor(half + 0.5)
        if x1 <= x0 then x0, x1 = 0, 1 end
        d[#d + 1] = { dy, x0, x1 - x0 }
    end
    discs[w] = d
    return d
end

--- A segment of thickness `w`. 7.9: round tip (without the square tip's jagged
--- edges on diagonals) from 3 px up; `square`: the square tip (pencil,
--- marker).
function HN.drawSegment(bb, ox, oy, x0, y0, x1, y1, w, color, square)
    w = math.max(1, w or 1)
    local half = math.floor(w / 2)
    local dx, dy = x1 - x0, y1 - y0
    local steps = math.max(math.abs(dx), math.abs(dy))
    if w < 3 or square then
        local step = math.max(1, math.floor(w / 2))
        local n = math.max(1, math.ceil(steps / step))
        for i = 0, n do
            local t = i / n
            bb:paintRect(
                ox + math.floor(x0 + dx * t + 0.5) - half,
                oy + math.floor(y0 + dy * t + 0.5) - half,
                w,
                w,
                color
            )
        end
        return
    end
    local d = disc(w)
    local step = math.max(1, math.floor(w / 3))
    local n = math.max(1, math.ceil(steps / step))
    for i = 0, n do
        local t = i / n
        local cx, cy = ox + math.floor(x0 + dx * t + 0.5), oy + math.floor(y0 + dy * t + 0.5)
        for _, row in ipairs(d) do bb:paintRect(cx + row[2], cy + row[1], row[3], 1, color) end
    end
end

--- A whole stroke. 7.9: `tone(g)`: the color of a gray stroke (pencil,
--- marker); without it, everything comes out in color `color`. 7.10: `clip` ({ x0, y0, x1,
--- y1 } in the destination): what falls fully outside it is not even drawn.
function HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip)
    scale = scale or 1
    local w = math.max(1, math.floor((s.w or 1) * scale + 0.5))
    if s.g and tone then color = tone(s.g) or color end
    local sq = s.t == "s"
    if #s == 2 then
        HN.drawSegment(bb, ox, oy, s[1] * scale, s[2] * scale, s[1] * scale, s[2] * scale, w, color, sq)
        return
    end
    local cx0, cy0, cx1, cy1
    if clip then cx0, cy0, cx1, cy1 = clip[1] - ox - w, clip[2] - oy - w, clip[3] - ox + w, clip[4] - oy + w end
    for k = 1, #s - 3, 2 do
        local x0, y0, x1, y1 = s[k] * scale, s[k + 1] * scale, s[k + 2] * scale, s[k + 3] * scale
        if
            not clip
            or not (
                (x0 < cx0 and x1 < cx0)
                or (x0 > cx1 and x1 > cx1)
                or (y0 < cy0 and y1 < cy0)
                or (y0 > cy1 and y1 > cy1)
            )
        then
            HN.drawSegment(bb, ox, oy, x0, y0, x1, y1, w, color, sq)
        end
    end
end

--- 7.9: the color of a gray for dark ink (light paper) or light (dark).
function HN.toneFor(Blitbuffer, dark)
    return function(g) return Blitbuffer.Color8(dark and (255 - g) or g) end
end

--- 7.9: all strokes, marker first (it goes under the ink).
function HN.drawAll(bb, ox, oy, strokes, color, scale, tone, clip)
    for _, s in ipairs(strokes) do if s.u then HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip) end end
    for _, s in ipairs(strokes) do if not s.u then HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip) end end
end

--- The page as seen.
function HN.drawPage(bb, ox, oy, p, color, scale, tone, clip)
    HN.drawAll(bb, ox, oy, p.strokes, color, scale, tone, clip)
end

---------------------------------------------------------------------------
-- files (one page per file: <folder>/<id>.tinta, and the image
-- <id>.png alongside, for use outside Repouso)
---------------------------------------------------------------------------
--- New name, by time ("2026-12-22-213005"); `taken`: those that already exist.
function HN.newId(now, taken)
    local base = os.date("%Y-%m-%d-%H%M%S", now or os.time())
    local id, n = base, 1
    while taken and taken[id] do n = n + 1; id = base .. "-" .. n end
    return id
end

--- The folder's pages, oldest to newest.
function HN.list(dir)
    local ids = {}
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok then return ids end
    local okd, iter, obj = pcall(lfs.dir, dir)
    if not okd then return ids end
    for f in iter, obj do
        local id = f:match("^(%d%d%d%d%-%d%d%-%d%d%-%d+[%-%d]*)%.tinta$")
        if id then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

--- "22/12 · 21:30" from the name.
function HN.idLabel(id)
    local y, m, d, hh, mm = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)(%d%d)")
    if not y then return tostring(id) end
    return string.format("%s/%s · %s:%s", d, m, hh, mm)
end

--- 7.23: the date shown: "22/12/2026".
function HN.idDate(id)
    local y, m, d = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    return y and d .. "/" .. m .. "/" .. y or tostring(id)
end

function HN.path(dir, id, ext) return dir .. "/" .. id .. (ext or ".tinta") end

--- Saves the page (first to a temporary file, then renames: a crash
--- midway does not spoil the earlier page).
function HN.save(dir, id, p)
    local okl, lfs = pcall(require, "libs/libkoreader-lfs")
    if okl and lfs.attributes(dir, "mode") ~= "directory" then
        -- creates the folder and any missing parents
        local path = dir:sub(1, 1) == "/" and "" or "."
        for part in dir:gmatch("[^/]+") do
            path = path .. "/" .. part
            if lfs.attributes(path, "mode") ~= "directory" then pcall(lfs.mkdir, path) end
        end
    end
    local final = HN.path(dir, id)
    local tmp = final .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(HN.serialize(HN.unfit(p)))
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end -- 7.19: a power cut does not truncate the drawing
    -- 7.7.1: with a full disk, it is close that fails; then the good page stays where it is
    local closed = f:close()
    if not ok or not closed then os.remove(tmp); return false end
    local okr = os.rename(tmp, final)
    if not okr then os.remove(tmp); return false end
    pcall(Safe.syncDirs, { [dir] = true })
    return true
end

function HN.load(dir, id, w, h)
    local f = io.open(HN.path(dir, id), "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    local p = HN.deserialize(text)
    if not (p and w and h) then return p end
    -- from a much smaller screen: grows uniformly. 7.20: from a larger one, only refit reduces, and
    -- the page is saved at its own size
    local k = math.min(w / p.w, h / p.h)
    if k > 1.5 then p = HN.deserialize(text, math.floor(p.w * k), math.floor(p.h * k)) end
    return HN.refit(p, w, h)
end

--- The page as an image (white background, black ink, grays in gray), without the paper.
function HN.exportPNG(page, path)
    local Blitbuffer = require("ffi/blitbuffer")
    page = HN.unfit(page)
    local img = Blitbuffer.new(page.w, page.h, Blitbuffer.TYPE_BB8)
    img:fill(Blitbuffer.COLOR_WHITE)
    local okd = pcall(HN.drawPage, img, 0, 0, page, Blitbuffer.COLOR_BLACK, 1, HN.toneFor(Blitbuffer, false))
    local ok = okd and pcall(img.writePNG, img, path)
    img:free()
    return ok and true or false
end

return HN
