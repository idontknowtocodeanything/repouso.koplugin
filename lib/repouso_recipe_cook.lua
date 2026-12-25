--[[--
7.26: Recipes, the two cooking screens. `Sheet` is the recipe sheet: the
ingredients with ☐, in groups. `Cook` is one step at a time, in large text, with
the ingredients one tap away. Text painted straight on the screen, one recipe in memory.
The screen stays lit by the desk clock rule (repouso_awake.lua) and goes back
to sleep after half an hour without a tap. In landscape, only the image rotates, as in the clock:
KOReader's orientation does not change, so there is nothing to undo on leaving.
The list and the notices are in repouso_recipe_ui.lua.
]]
local Awake = require("repouso_awake")
local Blitbuffer = require("ffi/blitbuffer")
local Count = require("repouso_recipe_count")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Safe = require("repouso_safe")
local Size = require("ui/size")
local Style = require("repouso_style")
local Text = require("repouso_recipe_text")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local View = require("repouso_view")
local T = require("repouso_i18n").T
local Screen = Device.screen
local clean, cut = Text.clean, Text.cut

-- BTN and BAR: sheet and cooking buttons (tall, for a wet hand); IDLE: seconds
-- without a tap with the screen lit; TWICE: two taps closer than this count as one
local Recipe = { BTN = 54, BAR = 96, ROW = 48, GAP = 8, IDLE = 1800, TWICE = 0.35,
    active = nil } -- the screen open now

-- ------------------------------------------------------------------ the sheet
local Sheet = InputContainer:extend{
    name = "repouso_recipe",
    covers_fullscreen = true,
    plugin = nil,
    recipe = nil,
    checks = nil, -- { ["grupo.item"] = true }
    page = 1,
    on_exit = nil, -- (how, screen): "back", "text", "cook", "done" or "error"
    on_text = nil, -- (screen): opens "Full text" on top and returns the window
    save = nil, -- (screen): saves the step and the marks
    timer = nil, over = nil, -- a step's time (repouso_recipe_count.lua)
}
Recipe.Sheet = Sheet

function Sheet:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = { TapRecipe = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.c = View.palette(self.plugin:isDarkRender())
    local reg, bold = View.resolveFonts()
    local function f(n, k) return Font:getFace(n, Style.fsize(k, 9)) end
    self.f_title, self.f_label, self.f_info, self.f_item = f(bold, 0.040), f(reg, 0.026), f(reg, 0.028), f(reg, 0.034)
    self.f_btn, self.f_bar = f(bold, 0.034), f(bold, 0.040)
    self.sizes = { f(reg, 0.066), f(reg, 0.056), f(reg, 0.047) } -- the step's font: the largest in which it fits
    -- the sleep screen ones, already open: nothing is read on locking
    self.f_lock = {}
    for i, k in ipairs({ 0.040, 0.034, 0.029, 0.025 }) do self.f_lock[i] = Font:getFace(reg, Style.fsize(k, 14)) end
    self.m, self.gap, self.touched, self.turns = Style.px(36), Style.px(Recipe.GAP), os.time(), 0
    self.checks = self.checks or {}
    self.items, self.total = Text.flat(self.recipe.ingredients)
    self.steps = Text.steps(self.recipe)
    self._beat = function() Safe.background("receita", self.beat, self) end
    self:layout()
end

--- 0 (upright), 90 or 270: only the cooking screen rotates.
function Sheet:angle() return 0 end

-- a line's height and the text width
function Sheet:face(f, s)
    local tw = TextWidget:new{ text = s or "Ág", face = f }
    local z = tw:getSize()
    tw:free()
    return z.h, z.w
end

function Sheet:box(s, f, w, color, h)
    return TextBoxWidget:new{ text = s, face = f, width = w, fgcolor = color or self.c.text, bgcolor = self.c.bg,
        height = h, height_adjust = h and true or nil, height_overflow_show_ellipsis = h and true or nil }
end

--- The text height and a line's. The measured box has a single line: the image
--- of a long text, whole, would fill the Kindle's memory.
function Sheet:tall(s, f, w)
    local line = math.floor(1.3 * f.size + 0.5)
    local b = TextBoxWidget:new{ text = s, face = f, width = w, height = line }
    local n = b:getAllLineCount()
    b:free()
    return n * line, line
end

--- The image measurements, already rotated.
function Sheet:frame()
    self.W, self.H = self.dimen.w, self.dimen.h
    if self:angle() ~= 0 then self.W, self.H = self.H, self.W end
    self.wide = self.W > self.H
end

function Sheet:layout()
    self:frame()
    self:layoutItems()
end

-- a row of buttons from side to side: { label, action, filled, dimmed }
function Sheet:row(y, list)
    local x, h, n = self.m, Style.px(Recipe.BTN), #list
    local free, wide = self.W - 2 * self.m - (n - 1) * self.gap, {}
    local spare = free
    for i, b in ipairs(list) do
        wide[i] = select(2, self:face(self.f_btn, b[1]))
        spare = spare - wide[i]
    end
    local even = spare < 0 or not list[math.min(2, n)][2] -- equal in ‹ 1 / 2 ›
    for i, b in ipairs(list) do
        local w = i == n and self.W - self.m - x or math.floor(even and free / n or wide[i] + spare / n)
        self.buttons[#self.buttons + 1] = { x = x, y = y, w = w, h = h, label = b[1], action = b[2], main = b[3], off = b[4] }
        x = x + w + self.gap
    end
end

function Sheet:actions()
    local row = { { T("‹ Receitas"), "back" }, { T("Texto todo") .. " ›", "text" } }
    if #self.steps > 0 then
        row[3] = { (self.step or 0) > 1 and string.format(T("Passo %d"), self.step) .. " ›" or T("Cozinhar") .. " ›", "cook", true }
    end
    return row
end

function Sheet:layoutItems()
    local m, W, H, b = self.m, self.W, self.H, Style.px(Recipe.BTN)
    self.buttons = {}
    local th, tl = self:tall(cut(clean(self.recipe.title), Text.PIECE), self.f_title, W - 2 * m)
    self.title_h = math.min(th, 2 * tl)
    self.y0 = m - Style.px(8)
    self.top = self.y0 + self.title_h + self:face(self.f_info) + Style.px(14)
    local y = H - Style.px(24) - b
    self:row(y, self:actions())
    -- the lines: one column upright, two in landscape
    local cols, cg = self.wide and 2 or 1, Style.px(28)
    local cw = math.floor((W - 2 * m - (cols - 1) * cg) / cols)
    local tick = select(2, self:face(self.f_item, "☐")) + Style.px(12)
    local y0, min, lab = self.top + Style.px(6), Style.px(Recipe.ROW), Style.px(40)
    local high = {}
    for i, it in ipairs(self.items) do
        high[i] = it.label and lab
            or math.max(min, (self:tall(cut(it.text, 2 * Text.PIECE), self.f_item, cw - tick)) + Style.px(8))
    end
    local function place(bottom)
        local pages, col, cy = { {} }, 1, y0
        for i, it in ipairs(self.items) do
            local h = math.min(high[i], bottom - y0 - lab) -- an ingredient never goes over one column
            local need = it.label and h + math.min(high[i + 1] or 0, bottom - y0 - lab) or h -- the group name is not left alone at the foot
            if cy + need > bottom and cy > y0 then
                col, cy = col + 1, y0
                if col > cols then col = 1; pages[#pages + 1] = {} end
            end
            local pg = pages[#pages]
            pg[#pg + 1] = { x = m + (col - 1) * (cw + cg), y = cy, w = cw, h = h, it = it }
            cy = cy + h
        end
        return pages
    end
    local pages = place(y - Style.px(10))
    self.pager = nil
    if #pages > 1 then
        self.pager = y - b - self.gap
        pages = place(self.pager - Style.px(6))
    elseif cols == 2 then -- both columns the same size
        for low = y0 + 2 * min, y, Style.px(12) do
            local even = place(low)
            if #even == 1 then pages = even; break end
        end
    end
    self.pages, self.tick, self.fixed = pages, tick, #self.buttons
    self:turnTo(self.page)
end

--- A page of ingredients: only the ‹ 1 / 2 › buttons change.
function Sheet:turnTo(n)
    self.page = math.max(1, math.min(n, #self.pages))
    for i = #self.buttons, self.fixed + 1, -1 do self.buttons[i] = nil end
    if self.pager then
        self:row(self.pager, { { "‹", "less", nil, self.page == 1 }, { self.page .. " / " .. #self.pages },
            { "›", "more", nil, self.page == #self.pages } })
    end
    self.rows = self.pages[self.page]
end

-- ------------------------------------------------------------------ painting
function Sheet:getSize() return self.dimen end

function Sheet.put(bb, s, f, color, x, y, w, center)
    local tw = TextWidget:new{ text = s, face = f, fgcolor = color, max_width = w }
    if center then x = x + math.floor((w - tw:getSize().w) / 2) end
    tw:paintTo(bb, x, y)
    tw:free()
end
local put = Sheet.put

--- Paints `draw(bb, x, y)` on `bb`, rotated if that is the case.
function Sheet:turned(bb, x, y, a, draw)
    if a == 0 then return draw(bb, x, y) end
    local w, h = self.dimen.w, self.dimen.h
    local flat = Blitbuffer.new(w, h, bb:getType())
    local ok, err = pcall(function()
        flat:setRotation(a == 90 and 3 or 1)
        draw(flat, 0, 0)
        flat:setRotation(0)
        bb:blitFrom(flat, x, y, 0, 0, w, h)
    end)
    flat:free()
    if not ok then error(err, 0) end
end

function Sheet:paintTo(bb, x, y)
    if self.closed then return end
    local ok, err = pcall(self.turned, self, bb, x, y, self:angle(), function(...)
        if self.over then Count.draw(self, ...) else self:draw(...) end
        if self.invert then local b, ox, oy = ...; b:invertRect(ox, oy, self.W, self.H) end
    end)
    if not ok then self:fail(err) end
end

function Sheet:draw(bb, x, y)
    bb:paintRect(x, y, self.W, self.H, self.c.bg)
    self:drawItems(bb, x, y)
    self:drawButtons(bb, x, y)
end

function Sheet:drawButtons(bb, x, y)
    local c, r = self.c, Size.radius.window
    for _, b in ipairs(self.buttons) do
        local color = b.main and c.bg or b.off and c.line or c.text
        if b.main then bb:paintRoundedRect(x + b.x, y + b.y, b.w, b.h, c.text, r)
        elseif b.action and not b.bare then bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.button, color, r) end
        local f = b.face or self.f_btn
        if b.label ~= "" then
            put(bb, b.label, f, color, x + b.x + 4, y + b.y + math.floor((b.h - self:face(f)) / 2), b.w - 8, true)
        end
    end
end

function Sheet:drawItems(bb, x, y)
    local c, m, w = self.c, self.m, self.W - 2 * self.m
    local t = self:box(cut(clean(self.recipe.title), Text.PIECE), self.f_title, w, nil, self.title_h)
    t:paintTo(bb, x + m, y + self.y0)
    t:free()
    local clock = self.timer and Count.text(self.timer)
    put(bb, clock or Text.about(self.recipe), self.f_info, clock and c.text or c.secondary, x + m, y + self.y0 + self.title_h, w)
    bb:paintRect(x + m, y + self.top, w, Size.line.medium, c.text)
    if #self.items == 0 then
        put(bb, T("Esta receita não traz os ingredientes."), self.f_item, c.secondary, x + m, y + self.top + Style.px(16), w)
    end
    for i, l in ipairs(self.rows) do
        if l.it.label then
            local lab = View.trackedText(l.it.label, self.f_label, c.secondary, l.w)
            lab:paintTo(bb, x + l.x, y + l.y + l.h - lab:getSize().h - Style.px(4))
            lab:free()
        else
            local on = self.checks[l.it.key]
            local color = on and c.secondary or c.text
            local b = self:box(cut(l.it.text, 2 * Text.PIECE), self.f_item, l.w - self.tick, color, l.h - Style.px(4))
            local ty = y + l.y + math.floor((l.h - b:getSize().h) / 2)
            put(bb, on and "☑" or "☐", self.f_item, color, x + l.x, ty, self.tick)
            b:paintTo(bb, x + l.x + self.tick, ty)
            b:free()
            local nx = self.rows[i + 1]
            if nx and nx.x == l.x and not nx.it.label then
                bb:paintRect(x + l.x + self.tick, y + l.y + l.h - 1, l.w - self.tick, 1, c.line)
            end
        end
    end
end

-- ------------------------------------------------------------------ taps
--- A screen point on the rotated image, and an image area on the screen.
function Sheet:toView(x, y)
    local a = self:angle()
    if a == 90 then return self.W - 1 - y, x end
    if a == 270 then return y, self.H - 1 - x end
    return x, y
end
function Sheet:toScreen(r)
    local a = self:angle()
    if a == 90 then return Geom:new{ x = r.y, y = self.W - r.x - r.w, w = r.h, h = r.w } end
    if a == 270 then return Geom:new{ x = self.H - r.y - r.h, y = r.x, w = r.h, h = r.w } end
    return Geom:new{ x = r.x, y = r.y, w = r.w, h = r.h }
end

--- Where the time appears.
function Sheet:clockArea()
    return { x = self.m, y = self.y0 + self.title_h, w = self.W - 2 * self.m, h = self:face(self.f_info) }
end

--- `r`: only this area of the image changed.
function Sheet:refresh(r, mode)
    if self.closed then return end
    if not r then self.turns = self.turns + 1 end
    -- 7.29: switching screens counts as a page for KOReader (the "E-ink screen" rate)
    mode = mode or r and "ui" or self.turns == 0 and "full" or "partial"
    -- 7.30: the whole screen goes without area: with area, KOReader's "avoid flashing" blocks cleaning
    UIManager:setDirty(self, function() return mode, r and self:toScreen(r) or nil end)
end

function Sheet:onTapRecipe(_, ges)
    if self.closed or not (ges and ges.pos) then return true end
    self:stayAwake()
    if self.over then Count.dismiss(self); return true end
    local x, y = self:toView(ges.pos.x, ges.pos.y)
    local ok, err = pcall(self.tap, self, { x = x, y = y })
    if not ok then self:fail(err) end
    return true
end

function Sheet:tap(p)
    for _, b in ipairs(self.buttons) do
        if Style.inside(b, p) then
            if b.action and not b.off then self:press(b.action) end
            return true
        end
    end
    for _, l in ipairs(self.rows or {}) do
        if l.it.key and Style.inside(l, p) then
            self.checks[l.it.key] = not self.checks[l.it.key] or nil
            self:refresh(l)
            return true
        end
    end
end

function Sheet:press(a)
    if a == "less" or a == "more" then
        self:turnTo(self.page + (a == "more" and 1 or -1))
        return self:refresh()
    elseif a == "text" then
        self.above = self.on_text and self.on_text(self)
        return
    end
    return self:exit(a)
end

--- Closes and says why; whoever opened decides what comes next.
function Sheet:exit(how)
    if self.closed then return end
    self.how = how
    UIManager:close(self, "full")
    if self.on_exit then self.on_exit(how, self) end
end

function Sheet:onClose()
    if self.over then Count.dismiss(self) else self:exit("back") end
    return true
end

--- An error on painting or tapping: releases the Kindle, closes and shows the usual notice.
function Sheet:fail(err)
    if self.failed then return end
    self.failed = true
    self:sleep()
    UIManager:nextTick(function()
        Safe.call("receita", error, err, 0)
        Safe.background("receita", self.exit, self, "error")
    end)
end

-- ------------------------------------------------------------------ awake
--- Each tap restarts the half hour.
function Sheet:stayAwake()
    self.touched = os.time()
    if not self.awake and not self.failed then self:beat() end
end

function Sheet:beat()
    UIManager:unschedule(self._beat)
    if self.closed or self.failed then return end
    local now = os.time()
    if now < self.touched then self.touched = now end -- the Kindle's time changed
    local wait = Count.tick(self)
    if now - self.touched >= Recipe.IDLE and not Count.running(self) then return self:sleep() end
    self.awake = true
    Awake.hold()
    UIManager:scheduleIn(wait, self._beat)
end

function Sheet:sleep()
    UIManager:unschedule(self._beat)
    Count.unblink(self)
    if self.awake then self.awake = nil; Awake.release() end
end

function Sheet:onShow()
    Recipe.active = self
    pcall(require, "repouso_recipe_lock") -- already in memory: nothing is read on locking
    self:stayAwake()
    UIManager:setDirty(self, "full")
    return true
end

--- On locking: releases and saves where it stopped; on wake, the same screen, at the same step.
function Sheet:onSuspend()
    self:sleep()
    self:store()
end
function Sheet:onResume() if not self.closed then self:stayAwake() end end

function Sheet:store() if self.save and not self.failed then Safe.background("receita", self.save, self) end end

function Sheet:onCloseWidget()
    if self.closed then return end
    self.closed = true
    if Recipe.active == self then Recipe.active = nil end
    self:sleep()
    self:store()
    self.items, self.steps, self.pages, self.rows, self.parts = nil, nil, nil, nil, nil
end

-- ------------------------------------------------------------------ cooking
local Cook = Sheet:extend{ name = "repouso_recipe_cook", step = 1, part = 1, peek = nil }
Recipe.Cook = Cook

function Cook:angle()
    local a = tonumber(self.plugin:getSetting("recipe_angle"))
    return (a == 90 or a == 270) and a or 0
end

--- The whole step in the largest font it fits, or in parts, without cutting a sentence.
function Cook:split(t, w, h)
    local small = self.sizes[#self.sizes]
    if #t <= 4 * Text.PIECE then -- above this, not even in the smallest font
        for _, f in ipairs(self.sizes) do if self:tall(t, f, w) <= h then return { t }, f end end
    end
    local parts, cur = {}, nil
    local function add(s)
        local more = cur and cur .. " " .. s or s
        if self:tall(more, small, w) <= h then cur = more; return true end
    end
    for _, s in ipairs(Text.pieces(t)) do
        if not add(s) then
            if cur then parts[#parts + 1], cur = cur, nil end
            if not add(s) then -- a sentence longer than the screen: by words
                for word in s:gmatch("%S+") do
                    if not add(word) then parts[#parts + 1], cur = cur or word, cur and word or nil end
                end
            end
        end
    end
    parts[#parts + 1] = cur
    return parts, small
end

function Cook:actions() return { { "‹ " .. string.format(T("Voltar ao passo %d"), self.step), "peek", true } } end

function Cook:layout()
    self.step = math.max(1, math.min(tonumber(self.step) or 1, #self.steps))
    if self.peek then return Sheet.layout(self) end
    self:frame()
    self.rows, self.pager = nil, nil
    local m, W, H, gap = self.m, self.W, self.H, self.gap
    local bar, foot = Style.px(Recipe.BAR), Style.px(24)
    self.head = Style.px(62)
    -- the top: exit and rotate
    local xw = Style.px(84)
    local gw = select(2, self:face(self.f_btn, T("Girar"))) + Style.px(28)
    self.buttons = {
        { x = W - xw, y = 0, w = xw, h = self.head, label = "×", action = "back", bare = true,
            face = Font:getFace("cfont", math.floor(self.f_title.size * 1.25)) },
        { x = W - xw - gw, y = 0, w = gw, h = self.head, label = T("Girar"), action = "turn", bare = true },
    }
    -- the three big ones: below or, in landscape, on the right
    local go = { action = "next", main = true, face = self.f_bar }
    local back = { action = "prev", label = "‹", face = self.f_bar }
    local list = { action = "peek", label = T("Ingredientes"), off = self.total == 0 }
    local tw, bottom
    if self.wide then
        local bw = Style.px(176)
        local y0 = self.head + Style.px(12)
        local free = H - foot - y0 - 2 * gap
        go.x, go.y, go.w, go.h = W - m - bw, y0, bw, math.floor(free * 0.46)
        back.x, back.y, back.w, back.h = go.x, go.y + go.h + gap, bw, math.floor((free - go.h) / 2)
        list.x, list.y, list.w, list.h = go.x, back.y + back.h + gap, bw, back.h
        back.label, back.face = T("‹ Anterior"), self.f_btn
        tw, bottom = go.x - Style.px(24) - m, H - foot
    else
        local y, bw = H - foot - bar, bar
        back.x, back.y, back.w, back.h = m, y, bw, bar
        local rest = W - 2 * m - bw - 2 * gap
        list.x, list.y, list.w, list.h = m + bw + gap, y, math.floor(rest * 0.48), bar
        go.x = list.x + list.w + gap
        go.y, go.w, go.h = y, W - m - go.x, bar
        tw, bottom = W - 2 * m, y - Style.px(14)
    end
    for _, b in ipairs({ go, back, list }) do self.buttons[#self.buttons + 1] = b end
    -- the time: at the top, at any step (a tap goes to its step); the buttons, only at its step
    local t = self.timer
    if t then
        self.buttons[#self.buttons + 1] = { x = m, y = 0, w = self.buttons[2].x - m, h = self.head, label = "", action = "clock", bare = true }
    end
    local slot, mins, h = nil, Count.offer(self, self.steps[self.step]), Style.px(Recipe.BTN)
    if t and t.step == self.step then
        slot = t.held and { { T("Continuar"), "hold" }, { T("Encerrar"), "drop" } } or { { T("Parar o tempo"), "hold" } }
    end
    -- the step and, below it, the beginning of the next
    self.tw, self.text_y = tw, self.head + Style.px(26) + self:face(self.f_info)
    self.after_h = 2 * select(2, self:tall("Ág", self.f_info, tw))
    self.after_y = bottom - self.after_h - Style.px(10)
    self.text_end = self.after_y - Style.px(8)
    if slot or mins then self.text_end = self.text_end - Style.px(6) - h - gap end
    self.parts, self.f_step = self:split(self.steps[self.step].text, tw, self.text_end - self.text_y)
    self.part = math.max(1, math.min(self.part, #self.parts))
    -- in a step split into parts, only the time written in this one
    self.offer = mins and Count.offer(self, { text = self.parts[self.part] })
    if self.offer then slot = { { string.format(T("Contar %s"), Text.time(self.offer)), "count" } } end
    local sx = m
    for _, b in ipairs(slot or {}) do
        local bw = select(2, self:face(self.f_btn, b[1])) + Style.px(40)
        self.buttons[#self.buttons + 1] = { x = sx, y = self.text_end + gap, w = bw, h = h, label = b[1], action = b[2] }
        sx = sx + bw + gap
    end
    self.at_start = self.step == 1 and self.part == 1
    self.at_end = self.step == #self.steps and self.part == #self.parts
    go.label = self.at_end and T("Terminar") or T("Próximo ›")
end

function Cook:clockArea()
    if self.peek then return Sheet.clockArea(self) end
    return { x = self.m, y = 0, w = self.buttons[2].x - self.m, h = self.head }
end

function Cook:draw(bb, x, y)
    if self.peek then return Sheet.draw(self, bb, x, y) end
    local c, m, s = self.c, self.m, self.steps[self.step]
    bb:paintRect(x, y, self.W, self.H, c.bg)
    local t, f = self.timer, self.timer and self.f_btn or self.f_info
    put(bb, t and Count.text(t) or cut(clean(self.recipe.title), Text.PIECE), f, t and c.text or c.secondary, x + m,
        y + math.floor((self.head - self:face(f)) / 2), self.buttons[2].x - m - self.gap)
    bb:paintRect(x + m, y + self.head, self.W - 2 * m, Size.line.medium, c.text)
    local lab = string.format(T("Passo %d de %d"), self.step, #self.steps)
    if #self.parts > 1 then lab = lab .. " · " .. string.format(T("parte %d de %d"), self.part, #self.parts) end
    if s.group then lab = lab .. " · " .. s.group end
    local lw = View.trackedText(lab, self.f_label, c.secondary, self.tw)
    lw:paintTo(bb, x + m, y + self.head + Style.px(12))
    lw:free()
    local b = self:box(self.parts[self.part], self.f_step, self.tw)
    b:paintTo(bb, x + m, y + self.text_y)
    b:free()
    local nx = self.parts[self.part + 1] or (self.steps[self.step + 1] or {}).text
    bb:paintRect(x + m, y + self.after_y, self.tw, 1, c.line)
    local after = self:box(nx and string.format(T("Depois: %s"), cut(nx, Text.PIECE)) or T("É o último passo."), self.f_info,
        self.tw, c.secondary, self.after_h)
    after:paintTo(bb, x + m, y + self.after_y + Style.px(8))
    after:free()
    self:drawButtons(bb, x, y)
end

function Cook:tap(p)
    if Sheet.tap(self, p) or self.peek then return end
    -- on the sheet, the right half advances and the left goes back, as in reading
    if p.y > self.head and p.y < self.text_end and p.x < self.m + self.tw then
        self:press(p.x > self.m + self.tw / 2 and "next" or "prev")
    end
end

function Cook:press(a)
    if a == "next" or a == "prev" then
        -- two taps stuck together: a drop of water or a finger that trembled
        local now, last = require("repouso_popup").now(), self.last_turn
        if last and now >= last and now - last < Recipe.TWICE then return end
        self.last_turn = now
        if a == "next" then
            if self.at_end then return self:exit("done") end
            if self.part < #self.parts then self.part = self.part + 1 else self.step, self.part = self.step + 1, 1 end
        else
            if self.at_start then return self:exit("back") end
            if self.part > 1 then self.part = self.part - 1 else self.step, self.part = self.step - 1, math.huge end
        end
    elseif a == "peek" then
        self.peek, self.page = not self.peek or nil, 1
    elseif a == "turn" then
        local n = self:angle()
        self.plugin:setSetting("recipe_angle", n == 0 and 90 or n == 90 and 270 or nil)
        self.turns = -1 -- the whole screen is cleaned
    elseif a == "count" then
        Count.start(self, self.offer, self.step)
        self.timer.part = self.part
    elseif a == "hold" then Count.toggle(self)
    elseif a == "drop" then self.timer = nil
    elseif a == "clock" then
        if self.timer.step == self.step then return end
        self.step, self.part = self.timer.step, self.timer.part or 1
    else
        return Sheet.press(self, a)
    end
    self:layout()
    self:refresh()
end

--- The Back key: from the ingredients to the step; from the step, leaves.
function Cook:onClose()
    if self.over then Count.dismiss(self) elseif self.peek then self:press("peek") else self:exit("back") end
    return true
end

return Recipe
