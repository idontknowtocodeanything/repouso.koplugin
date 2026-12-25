--[[--
7.26: the recipe on the sleep screen. Only when the Kindle locks with a recipe
open (the sheet or Cozinhar); in any other case, or if something goes wrong, the usual
layout applies. Everything is already in memory: the recipe, the step and the fonts. Nothing
is stored here: once the recipe is closed, the next lock is the normal one.

If it fits, the whole recipe, in the largest font possible (never under 14). Otherwise, in
Cozinhar, the current step and the following ones, with the ingredients if they fit; on the sheet, the
ingredients and the start of the preparation. No text comes out cut: what did not fit whole
is left out, and the screen says it continues in Repouso.
]]
local Lock = {
    WHOLE = 3000, -- bytes: above this it does not fit a screen, not even measured
    GROUP = 6, -- the gap before each ingredient group
}

local function T(s) return require("repouso_i18n").T(s) end

--- The recipe in front right now, or nil.
function Lock.screen()
    local R = package.loaded["repouso_recipe_cook"]
    local scr = type(R) == "table" and R.active
    if not scr or scr.closed or scr.failed then return nil end
    local stack = require("ui/uimanager")._window_stack or {}
    for i = #stack, 1, -1 do
        local w = stack[i].widget
        if w == scr then return scr end
        if w and w.covers_fullscreen and not w.is_repouso_popup then return nil end -- another screen on top
    end
    return scr
end

-- 7.29: one block per ingredient, in order, in up to `n` columns of at most `max` height
-- ({ h, … } each), or nil. A group name is not left alone at the foot of a column.
local function columns(blocks, n, max, gap)
    local cols, c = {}, nil
    local function put(b)
        local y = c.h + (b.label and #c > 0 and gap or 0)
        c.h, c[#c + 1] = y + b.h, { b = b, y = y }
    end
    for _, b in ipairs(blocks) do
        if not c or #c > 0 and c.h + (b.label and gap or 0) + b.h > max then
            if c and #c == 1 and c[1].b.label then return nil end
            local alone = c and #c > 1 and c[#c].b.label and table.remove(c)
            if alone then c.h = c[#c].y + c[#c].b.h end
            c = { h = 0 }
            cols[#cols + 1] = c
            if alone then put(alone.b) end
        end
        put(b)
        if c.h > max or #cols > n then return nil end
    end
    return cols
end

-- A page built from top to bottom: each block is measured before going in.
local Page = {}
Page.__index = Page

function Page:tall(t, f, w) return (self.scr:tall(t, f, w or self.w)) end

--- { height, paint(bb, x, y) } of each block.
function Page:text(t, f, color, indent, mark, width)
    local scr, w = self.scr, (width or self.w) - (indent or 0)
    return { h = self:tall(t, f, w), draw = function(bb, x, y)
        if mark then scr.put(bb, mark, f, color, x, y, indent) end
        local b = scr:box(t, f, w, color)
        b:paintTo(bb, x + (indent or 0), y)
        b:free()
    end }
end

function Page:label(t)
    local scr = self.scr
    return { h = scr:face(scr.f_label) + self.gap, draw = function(bb, x, y)
        local b = require("repouso_view").trackedText(t, scr.f_label, scr.c.secondary, self.w)
        b:paintTo(bb, x, y)
        b:free()
    end }
end

function Page:rule(size)
    local c = self.scr.c
    return { h = self.gap + size, draw = function(bb, x, y) bb:paintRect(x, y, self.w, size, size > 1 and c.text or c.line) end }
end

--- The ingredients in similar columns, each with the ☐ indent.
function Page:ingredients(items, f)
    local scr, n, cg = self.scr, self.W > self.H and 3 or 2, 2 * self.gap
    local w = math.floor((self.w - (n - 1) * cg) / n)
    local ind = math.max(select(2, scr:face(f, "☐ ")), select(2, scr:face(f, "☑ ")))
    local seen = self.seen[f] or {} -- the same list is measured more than once
    self.seen[f] = seen
    local blocks, low, high = {}, 0, 0
    for i, it in ipairs(items) do
        local b = seen[it]
        if not b then
            b = it.label and self:text(it.label:gsub(":$", "") .. ":", f, nil, 0, nil, w)
                or self:text(it.text, f, nil, ind, scr.checks[it.key] and "☑" or "☐", w)
            b.label, seen[it] = it.label, b
        end
        blocks[i], low, high = b, math.max(low, b.h), high + b.h + Lock.GROUP
    end
    while low < high do -- the smallest height at which everything fits
        local mid = math.floor((low + high) / 2)
        if columns(blocks, n, mid, Lock.GROUP) then high = mid else low = mid + 1 end
    end
    local cols, h = columns(blocks, n, high, Lock.GROUP), 0
    for _, c in ipairs(cols) do h = math.max(h, c.h) end
    return { h = h, draw = function(bb, x, y)
        for i, c in ipairs(cols) do
            for _, it in ipairs(c) do it.b.draw(bb, x + (i - 1) * (w + cg), y + it.y) end
        end
    end }
end

function Page:step(i, f)
    local scr, s = self.scr, self.scr.steps[i]
    local past = scr.part and i < scr.step
    return self:text(s.text, f, past and scr.c.secondary or scr.c.text, select(2, scr:face(f, "00. ")), i .. ".")
end

function Page:height(blocks)
    local h = 0
    for _, b in ipairs(blocks) do h = h + b.h + self.gap end
    return h
end

-- the whole recipe in font `f`, or nil
function Page:whole(f)
    local scr, out, group = self.scr, {}, nil
    if #scr.items > 0 then out[1], out[2] = self:ingredients(scr.items, f), self:rule(1) end
    for i, s in ipairs(scr.steps) do
        if s.group and s.group ~= group then out[#out + 1] = self:label(s.group) end
        group = s.group
        out[#out + 1] = self:step(i, f)
        if self:height(out) > self.room then return nil end
    end
    return self:height(out) <= self.room and out or nil
end

-- the current step and what comes after
function Page:cooking()
    local scr, out, cur = self.scr, {}, nil
    local lab = string.format(T("Passo %d de %d"), scr.step, #scr.steps)
    if #scr.parts > 1 then lab = lab .. " · " .. string.format(T("parte %d de %d"), scr.part, #scr.parts) end
    out[1] = self:label(lab)
    for _, f in ipairs({ scr.sizes[#scr.sizes], unpack(scr.f_lock) }) do
        cur = self:text(scr.parts[scr.part], f, scr.c.text)
        if self:height({ out[1], cur }) <= self.room then break end
        cur = nil
    end
    if not cur then return nil end
    out[2], out[3] = cur, self:rule(1)
    local f, small, rest = scr.f_lock[2], scr.f_lock[3], {}
    local function follow(n) -- the n-th piece that comes after
        local p = scr.part + n
        if p <= #scr.parts then return self:text(scr.parts[p], f, scr.c.text) end
        local i = scr.step + p - #scr.parts
        return i <= #scr.steps and self:step(i, f) or nil
    end
    local free = self.room - self:height(out)
    local first = follow(1)
    if #scr.items > 0 then
        local ing = { self:rule(1), self:ingredients(scr.items, small) }
        if self:height(ing) + (first and first.h + self.gap or 0) <= free then
            rest = ing
            free = free - self:height(ing)
        end
    end
    local left, n, b = #scr.items > 0 and #rest == 0, 1, first
    while b do
        if b.h + self.gap > free then left = true; break end
        free, out[#out + 1], n = free - b.h - self.gap, b, n + 1
        b = follow(n)
    end
    if #out == 3 then out[3] = nil end -- nothing after: without the dash
    for _, x in ipairs(rest) do out[#out + 1] = x end
    return out, left
end

-- the sheet: the ingredients and the start of the preparation
function Page:sheet()
    local scr, f, out = self.scr, self.scr.f_lock[3], {}
    local n = #scr.items
    while n > 0 do
        local some = {}
        for i = 1, n do some[i] = scr.items[i] end
        if some[n].label then some[n] = nil end -- a group name is not left alone
        local b = #some > 0 and self:ingredients(some, f)
        if b and b.h + self.gap <= self.room then out[1] = b; break end
        n = math.min(n - 1, math.floor(n * (b and self.room / b.h or 0) + 1))
    end
    if n < #scr.items then return out[1] and out, true end
    if out[1] then out[2] = self:rule(1) end
    for i = 1, #scr.steps do
        local b = self:step(i, f)
        if self:height(out) + b.h + self.gap > self.room then break end
        out[#out + 1] = b
    end
    return out[1] and out, true
end

--- Draws the whole screen in `bb`, already in the right position.
function Page:draw(bb, ox, oy)
    local scr, Text = self.scr, require("repouso_recipe_text")
    local c, gap = scr.c, self.gap
    local w = self.W - 2 * scr.m
    self.w, self.seen = w, {}
    bb:paintRect(ox, oy, self.W, self.H, c.bg)
    -- the top: name and summary; the foot: the time and how to return
    local title = Text.cut(Text.clean(scr.recipe.title), Text.PIECE)
    local th, line = scr:tall(title, scr.f_title, w)
    local y = scr.m - gap
    local t = scr:box(title, scr.f_title, w, nil, math.min(th, 2 * line))
    t:paintTo(bb, ox + scr.m, oy + y)
    t:free()
    y = y + math.min(th, 2 * line)
    scr.put(bb, Text.about(scr.recipe), scr.f_info, c.secondary, ox + scr.m, oy + y, w)
    y = y + scr:face(scr.f_info) + gap
    self:rule(2).draw(bb, ox + scr.m, oy + y)
    y = y + 2 + 2 * gap
    local clock = require("repouso_recipe_count").locked(scr)
    if clock then
        local b = self:text(clock, scr.f_lock[2], c.text)
        b.draw(bb, ox + scr.m, oy + y)
        y = y + b.h + gap
        self:rule(1).draw(bb, ox + scr.m, oy + y)
        y = y + 1 + 2 * gap
    end
    local fh = scr:face(scr.f_label)
    local foot = self.H - 3 * gap - fh
    local back = T("Bloqueado · aperte o botão de ligar para voltar"):match(" · (.*)$")
    scr.put(bb, string.format(T("Bloqueado às %s"), os.date("%H:%M")) .. " · " .. back, scr.f_label, c.secondary,
        ox + scr.m, oy + foot, w, true)
    -- the body
    self.room = foot - gap - y
    local size, body, left = 0, nil, nil
    for _, x in ipairs(scr.items) do size = size + #(x.text or x.label) end
    for _, x in ipairs(scr.steps) do size = size + #x.text end
    for _, f in ipairs(scr.f_lock) do
        -- only measures the fonts that the rough estimate says will work
        if not body and size <= Lock.WHOLE and size * f.size * f.size * 0.45 <= w * self.room then body = self:whole(f) end
    end
    if not body then
        self.room = self.room - scr:face(scr.f_info) - gap -- the notice line
        if scr.part then body, left = self:cooking() else body, left = self:sheet() end
        if not body then error("a receita não cabe", 0) end
    end
    for _, b in ipairs(body) do
        b.draw(bb, ox + scr.m, oy + y)
        y = y + b.h + gap
    end
    if left then
        local fi = scr.f_info
        scr.put(bb, T("Continua no Repouso"), fi, c.text, ox + scr.m, oy + foot - gap - scr:face(fi), w, true)
    end
end

--- Called by lock, before any layout: the finished screen, or nil (and then the
--- usual layout). `safe`: the last suspend failed, nothing different now.
function Lock.build(plugin, bg, safe)
    local ok, view, painted = pcall(function()
        local scr = not safe and Lock.screen()
        if not scr or plugin.low_memory or plugin.tight_memory then return nil end
        local Screen = require("device").screen
        local w, h, a = Screen:getWidth(), Screen:getHeight(), scr:angle()
        local page = setmetatable({ scr = scr, gap = scr.gap, W = a == 0 and w or h, H = a == 0 and h or w }, Page)
        local v = {}
        function v.paintTo(_, bb, x, y)
            scr.turned({ dimen = { w = w, h = h } }, bb, x, y, a, function(...) page:draw(...) end)
        end
        return v, plugin.prepaint(v, bg)
    end)
    if ok then return view, painted end
    pcall(function() require("repouso_log").warn("bloqueio: receita: " .. tostring(view)) end)
    return nil
end

return Lock
