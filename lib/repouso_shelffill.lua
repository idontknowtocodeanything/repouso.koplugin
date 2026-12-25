--[[--
7.14: "Preencher a largura no Bookshelf" (off by default).

Bookshelf (https://github.com/AndyHazz/bookshelf.koplugin) stores the size
of the top panel cards in cells, and the shelf zoom changes how many
columns the grid has. An arrangement made with 3 columns fills only half of a
6-column grid; the reverse spreads the cards over pages. Here they are
redistributed at draw time, always from the stored arrangement.

In memory only: Repouso changes no file or setting of Bookshelf. Only its
editor saves, and only when you change something there. If Bookshelf changes inside,
the functions are not found and the grid stays as it draws it.
]]
local Fill = { KEY = "bookshelf_fill" }

local MOD = "lib/bookshelf_hero_modules"
local last = setmetatable({}, { __mode = "v" }) -- the Bookshelf screen, without holding its memory
local pending -- { stretched, original } of the build in progress

local function whole(v) return type(v) == "number" and v >= 1 and v == math.floor(v) end

--- The same boxes, in proportion, on a `cols` × `rows` grid (3 columns on a
--- grid of 6: everything doubles; and the reverse). nil if any would vanish on the way.
local function scaled(list, cols, rows)
    local used_c, used_r = 0, 0
    for _, b in ipairs(list) do
        used_c = math.max(used_c, b.col + b.w - 1)
        used_r = math.max(used_r, b.row + b.h - 1)
    end
    local function edge(v, used, total) return math.floor(v * total / used + 0.5) end
    local out = {}
    for i, b in ipairs(list) do
        local c1, c2 = edge(b.col - 1, used_c, cols), edge(b.col + b.w - 1, used_c, cols)
        local r1, r2 = edge(b.row - 1, used_r, rows), edge(b.row + b.h - 1, used_r, rows)
        if c2 <= c1 or r2 <= r1 then return nil end
        out[i] = { id = b.id, col = c1 + 1, w = c2 - c1, row = r1 + 1, h = r2 - r1 }
    end
    return out
end

--- In a queue, in reading order: each grid row gets a similar share and
--- its cards split the width in proportion to the stored size.
local function queued(list, cols, rows)
    local n = #list
    if n > cols * rows then return nil end
    local R = math.min(rows, n)
    if n == 2 and cols >= 4 then R = 1 end
    local function weight(b) return b.w * b.h end
    -- the best cut into R rows: the fullest row as little full as possible
    local best = { [0] = { [0] = 0 } }
    local cut = {}
    for r = 1, R do
        best[r], cut[r] = {}, {}
        for i = r, n do
            local sum = 0
            for j = i, math.max(r, i - cols + 1), -1 do
                sum = sum + weight(list[j])
                local before = best[r - 1][j - 1]
                local v = before and math.max(before, sum)
                if v and (not best[r][i] or v < best[r][i]) then best[r][i], cut[r][i] = v, j end
            end
        end
    end
    if not best[R][n] then return nil end
    local out, last_i = {}, n
    for r = R, 1, -1 do
        local first = cut[r][last_i]
        local count, total = last_i - first + 1, 0
        for i = first, last_i do total = total + weight(list[i]) end
        local ws, spare = {}, cols - count -- one cell each, the rest by proportion
        for i = first, last_i do ws[i] = 1 end
        for _ = 1, spare do -- the next cell goes to whoever is furthest from its share
            local pick, lack
            for i = first, last_i do
                local d = weight(list[i]) / total * cols - ws[i]
                if not lack or d > lack + 1e-9 then pick, lack = i, d end
            end
            ws[pick] = ws[pick] + 1
        end
        local r1, r2 = math.floor((r - 1) * rows / R), math.floor(r * rows / R)
        local c = 1
        for i = first, last_i do
            out[i] = { id = list[i].id, col = c, w = ws[i], row = r1 + 1, h = r2 - r1 }
            c = c + ws[i]
        end
        last_i = first - 1
    end
    return out
end

--- A whole page, without gaps. nil: didn't fit.
local function fitPage(list, cols, rows, flow)
    local out = not flow and scaled(list, cols, rows) or queued(list, cols, rows)
    if not out then return nil end
    local taken = {}
    for r = 1, rows do taken[r] = {} end
    for i, b in ipairs(out) do
        for r = b.row, b.row + b.h - 1 do
            for c = b.col, b.col + b.w - 1 do
                if taken[r][c] then return nil end -- already overlapped: leave it
                taken[r][c] = i
            end
        end
    end
    local function free(c1, c2, r1, r2)
        if c1 < 1 or r1 < 1 or c2 > cols or r2 > rows then return false end
        for r = r1, r2 do for c = c1, c2 do if taken[r][c] then return false end end end
        return true
    end
    local function take(i, c1, c2, r1, r2) for r = r1, r2 do for c = c1, c2 do taken[r][c] = i end end end
    -- one cell at a time, in rounds: the gap is split among neighbors
    local grew = true
    while grew do
        grew = false
        for i, b in ipairs(out) do
            local c2, r2 = b.col + b.w - 1, b.row + b.h - 1
            if free(c2 + 1, c2 + 1, b.row, r2) then
                take(i, c2 + 1, c2 + 1, b.row, r2); b.w = b.w + 1; grew = true
            elseif free(b.col - 1, b.col - 1, b.row, r2) then
                take(i, b.col - 1, b.col - 1, b.row, r2); b.col = b.col - 1; b.w = b.w + 1; grew = true
            end
        end
    end
    grew = true
    while grew do
        grew = false
        for i, b in ipairs(out) do
            local c2, r2 = b.col + b.w - 1, b.row + b.h - 1
            if free(b.col, c2, r2 + 1, r2 + 1) then
                take(i, b.col, c2, r2 + 1, r2 + 1); b.h = b.h + 1; grew = true
            elseif free(b.col, c2, b.row - 1, b.row - 1) then
                take(i, b.col, c2, b.row - 1, b.row - 1); b.row = b.row - 1; b.h = b.h + 1; grew = true
            end
        end
    end
    return out
end

--- The stored arrangement, drawn on this grid: always from what is
--- stored, so zooming in and out returns to the same drawing. Each page on its
--- own: the one you created in the editor stays (7.22.1; before, all that fit in
--- one was gathered into it). nil: use Bookshelf's.
function Fill.fit(stored, dims)
    if
        type(stored) ~= "table"
        or #stored == 0
        or type(dims) ~= "table"
        or not whole(dims.cols)
        or not whole(dims.rows)
    then
        return nil
    end
    local list = {}
    for i, b in ipairs(stored) do
        if type(b) ~= "table" or b.id == nil or not (whole(b.col) and whole(b.row) and whole(b.w) and whole(b.h)) then
            return nil
        end
        list[i] = b
    end
    table.sort(list, function(x, y)
        local px, py = x.page or 1, y.page or 1
        if px ~= py then return px < py end
        if x.row ~= y.row then return x.row < y.row end
        if x.col ~= y.col then return x.col < y.col end
        return tostring(x.id) < tostring(y.id)
    end)
    local out, i = {}, 1
    while i <= #list do
        local p, page = list[i].page or 1, {}
        while list[i] and (list[i].page or 1) == p do page[#page + 1] = list[i]; i = i + 1 end
        local new = fitPage(page, dims.cols, dims.rows) or fitPage(page, dims.cols, dims.rows, true)
        if not new then return nil end
        for _, b in ipairs(new) do b.page = p; out[#out + 1] = b end
    end
    return out
end

--- The positions stored in the modules themselves; nil if any is missing.
local function storedOf(items, landscape)
    local out = {}
    for i, it in ipairs(items or {}) do
        local at = it[landscape and "at_land" or "at"]
        if type(at) ~= "table" then return nil end
        out[i] = { id = it.id, page = at.page, col = at.col, row = at.row, w = at.w, h = at.h }
    end
    return #out > 0 and out or nil
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    local by = {}
    for _, x in ipairs(a) do by[x.id] = x end
    for _, y in ipairs(b) do
        local x = by[y.id]
        if
            not x
            or (x.page or 1) ~= (y.page or 1)
            or x.col ~= y.col
            or x.row ~= y.row
            or x.w ~= y.w
            or x.h ~= y.h
        then
            return false
        end
    end
    return true
end

--- Is the option on?
function Fill.on()
    local D = package.loaded["repouso_main"]
    local p = type(D) == "table" and D.current or Fill._plugin
    if not (p and p.getSetting) then return false end
    local ok, v = pcall(p.getSetting, p, Fill.KEY)
    return ok and v == true
end

--- Bookshelf's editor saves positions on close, even with no change: opened
--- at a tight zoom, it left on page 2 forever what hadn't fit.
--- With no change, the stored ones stay.
local function guardEditor()
    local ok, Session = pcall(require, "lib/bookshelf_module_grid_session")
    if not ok or type(Session) ~= "table" or Session._repouso_fill
        or type(Session.new) ~= "function" or type(Session.commit) ~= "function" then return end
    Session._repouso_fill = true
    local new, commit = Session.new, Session.commit
    Session.new = function(o, ...)
        local s = new(o, ...)
        if Fill.on() and type(s) == "table" and type(o) == "table" and o.boxes and o.boxes == last.boxes then
            pcall(function()
                local start = {}
                for i, b in ipairs(s.boxes) do
                    start[i] = { id = b.id, page = b.page, col = b.col, row = b.row, w = b.w, h = b.h }
                end
                s._repouso_start = start
            end)
        end
        return s
    end
    Session.commit = function(s, ...)
        local start = Fill.on() and s._repouso_start
        local kept = start and same(start, s.boxes) and storedOf(s.items, s.key == "at_land")
        if not kept then s._repouso_start = nil; return commit(s, ...) end
        local shown = s.boxes
        -- page numbering is the editor's, without those left empty
        local page = {}
        for _, b in ipairs(shown) do page[b.id] = b.page end
        for _, b in ipairs(kept) do b.page = page[b.id] or b.page end
        s.boxes = kept
        local res = { pcall(commit, s, ...) }
        s.boxes = shown
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2, table.maxn(res))
    end
end

--- 7.23: on finishing editing, Bookshelf's top panel returned to the previous
--- page, and the module moved to a new page seemed not to have gone. Here
--- it stays on the page where editing ended, with the option on or not.
local function follow(H)
    local build = H.build
    if H._repouso_follow or type(build) ~= "function" then return end
    H._repouso_follow = true
    H.build = function(bw, w, h, pad, opts, ...)
        pcall(function()
            local edit = opts and opts.surface ~= "fullscreen" and opts.edit
            if edit and whole(edit.page) then bw._hero_page = edit.page end
        end)
        return build(bw, w, h, pad, opts, ...)
    end
end

--- Hook the stretching into the Bookshelf in memory (once).
function Fill.install(plugin)
    if plugin then Fill._plugin = plugin end
    if not require("repouso_bookshelf").present() then return false end
    local ok, H = pcall(require, MOD)
    if not ok or type(H) ~= "table" then return false end
    pcall(follow, H)
    if not Fill.on() then return false end
    if H._repouso_fill then return true end
    local layout, build = H._storedLayout, H.build
    if type(layout) ~= "function" or type(build) ~= "function" then return false end
    H._repouso_fill = true
    pcall(guardEditor)
    H._storedLayout = function(bw, Model, items, dims, landscape, surface, ...)
        local boxes = layout(bw, Model, items, dims, landscape, surface, ...)
        if surface == "hero" and pending and Fill.on() then
            local oks, new, old = pcall(function()
                local stored = storedOf(items, landscape) or boxes
                -- the editor starts from the stored size; if it doesn't even fit this
                -- grid or was gathered into one page, from what is on screen
                local fit = Fill.fit(stored, dims)
                local pages = {}
                for _, b in ipairs(fit or {}) do pages[b.page] = true end
                local whole_page = true
                for _, b in ipairs(stored) do whole_page = whole_page and pages[b.page or 1] == true end
                return fit, whole_page and same(stored, boxes) and boxes or fit
            end)
            if oks and new then
                pending.new, pending.old = new, old
                return new
            end
        end
        return boxes
    end
    H.build = function(bw, ...)
        last.bw = bw
        local mine = {}
        local before = pending
        pending = mine
        local res = { pcall(build, bw, ...) }
        pending = before
        -- the editor starts from these positions (see above)
        local info = type(bw) == "table" and rawget(bw, "_module_grid")
        if mine.new and type(info) == "table" and info.boxes == mine.new then
            info.boxes = mine.old
            last.boxes = mine.old
        end
        if not res[1] then error(res[2], 0) end
        return unpack(res, 2, table.maxn(res))
    end
    return true
end

--- Redraw the open shelf, after turning on or off.
function Fill.redraw()
    local Cards = package.loaded["repouso_cards"]
    local bw = last.bw or (type(Cards) == "table" and Cards.openShelf and Cards.openShelf())
    if type(bw) ~= "table" or bw._closed or type(bw._rebuild) ~= "function" then return end
    pcall(function()
        bw:_rebuild()
        local UIManager = require("ui/uimanager")
        local top = UIManager.getTopmostVisibleWidget and UIManager:getTopmostVisibleWidget()
        if top == bw then UIManager:setDirty(bw, "ui")
        else
            local ok, U = pcall(require, "lib/bookshelf_underlay")
            if ok and type(U) == "table" and U.invalidate then U.invalidate() end
        end
    end)
end

return Fill
