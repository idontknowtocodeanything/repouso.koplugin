--[[--
7.24: More › Games, in Repouso's design: one game per line, with its drawing, and
one tap opens. The "Show in the list" page is the same, with ☑/☐. What knows
which the games are is repouso_games.lua.
]]
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Safe = require("repouso_safe")
local Size = require("ui/size")
local Style = require("repouso_style")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local View = require("repouso_view")
local T = require("repouso_i18n").T
local Screen = Device.screen

local ROW, MAX, BTN, GAP = 56, 84, 54, 8

local List = InputContainer:extend{
    name = "repouso_gamelist",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
    page = 1,
    items = nil, -- { text, draw, item }, in screen order
    rest = nil, -- the plugins of "Show in the list": { text, on, toggle }
    last = nil, -- the first is the last game opened
    picking = nil, -- the "Show in the list" page
    direct = nil, -- 7.34: opened on "Show in the list", from the Games tab: Back closes
    store = nil, -- opens the Storefront; nil without it
    model = nil, -- where the four come from
}

function List:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapGame = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipeGame = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    if Device:hasKeys() then self.key_events = { Back = { { Device.input.group.Back } } } end
    self.c = View.palette(self.plugin and self.plugin.isDarkRender and self.plugin:isDarkRender() or false)
    local reg, bold = View.resolveFonts()
    self.m, self.gap, self.btn_h = Style.px(16), Style.px(GAP), Style.px(BTN)
    self.f_title = Font:getFace(bold, Style.fsize(0.040, 13))
    self.f_name = Font:getFace(bold, Style.fsize(0.031, 10))
    self.f_desc = Font:getFace(reg, Style.fsize(0.026, 9))
    self.f_btn = Font:getFace(bold, Style.fsize(0.031, 10))
    self:load()
    self.direct = self.picking and self.rest[1] ~= nil
    self.picking = self.direct or nil -- (no plugin to choose: the games)
    self:layout()
end

local function measure(s, face)
    local tw = TextWidget:new{ text = s, face = face }
    local sz = tw:getSize()
    tw:free()
    return sz
end

local function put(bb, s, face, color, x, y, w, right)
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = w }
    tw:paintTo(bb, right and x + w - tw:getSize().w or x, y)
    local used = tw:getSize().w
    tw:free()
    return used
end

function List:load() self.items, self.rest, self.last, self.store = self.model() end

-- the buttons of a line, each sized to its text
function List:buttonRow(y, row)
    local free, w = self.dimen.w - 2 * self.m - (#row - 1) * self.gap, {}
    for i, b in ipairs(row) do w[i] = measure(b[1], self.f_btn).w; free = free - w[i] end
    local x = self.m
    for i, b in ipairs(row) do
        local bw = i == #row and self.dimen.w - self.m - x or w[i] + math.floor(free / #row)
        self.buttons[#self.buttons + 1] = { x = x, y = y, w = bw, h = self.btn_h, label = b[1], action = b[2], off = b[3] == false }
        x = x + bw + self.gap
    end
end

function List:layout()
    local list = self.picking and self.rest or self.items
    self.rows, self.buttons = {}, {}
    self.top = self.m + measure("Ág", self.f_title).h + Style.px(8)
    local y, y0 = self.dimen.h - self.m - self.btn_h, self.top + Style.px(6)
    local row = { { T("‹ Voltar"), "back" } }
    if not self.picking and self.rest[1] then row[2] = { T("Mostrar na lista") .. " ›", "pick" } end
    self:buttonRow(y, row)
    if (self.direct or not self.picking) and self.store then
        y = y - self.btn_h - self.gap
        self:buttonRow(y, { { T("Mais jogos no Storefront") .. " ›", "store" } })
    end
    self.bottom = y - Style.px(8)
    local min_h = math.max(Style.px(ROW), measure("Ág", self.f_name).h + Style.px(8))
    local function fits() return math.max(1, math.floor((self.bottom - y0) / min_h)) end
    local per = fits()
    self.pages = 1
    if #list > per then
        self.bottom = self.bottom - self.btn_h - self.gap
        per = fits()
        self.pages = math.ceil(#list / per)
        self.page = math.max(1, math.min(self.page, self.pages))
        self:buttonRow(y - self.btn_h - self.gap, { { "‹", "prev", self.page > 1 }, { self.page .. " / " .. self.pages }, { "›", "next", self.page < self.pages } })
    else
        self.page = 1
    end
    local h = math.min(math.floor((self.bottom - y0) / math.min(per, math.max(1, #list))), Style.px(MAX))
    for i = 1, math.min(per, #list - (self.page - 1) * per) do
        self.rows[i] = { x = 0, y = y0 + (i - 1) * h, w = self.dimen.w, h = h, n = (self.page - 1) * per + i }
    end
end

function List:paintTo(bb, x, y)
    local c, m, w = self.c, self.m, self.dimen.w - 2 * self.m
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, c.bg)
    put(bb, T(self.picking and "Mostrar na lista" or "Jogos"), self.f_title, c.text, x + m, y + m, w)
    bb:paintRect(x + m, y + self.top, w, Size.line.medium, c.text)
    local hn = measure("Ág", self.f_name).h
    for i, r in ipairs(self.rows) do
        local e, ry, side = (self.picking and self.rest or self.items)[r.n], y + r.y, r.h - Style.px(10)
        local ty = ry + math.floor((r.h - hn) / 2)
        local tx = m + side + Style.px(14)
        local tw, used = r.w - tx - m, 0
        if self.picking then
            tx = m + put(bb, e.on and "☑" or "☐", self.f_name, c.text, x + m, ty, side) + Style.px(14)
            tw = r.w - tx - m
        else
            local on = View.icons_enabled -- the drawing shows even with the panel icons off
            View.icons_enabled = true
            local ic = View.icon("jogo_" .. e.draw, side)
            View.icons_enabled = on
            if ic then ic:paintTo(bb, x + m, ry + Style.px(5)); ic:free() end
            if self.last and r.n == 1 then
                used = put(bb, T("último"), self.f_desc, c.secondary, x + tx, ty + math.floor((hn - measure("Ág", self.f_desc).h) * 0.8), tw, true) + self.gap
            end
        end
        put(bb, e.text, self.f_name, c.text, x + tx, ty, tw - used)
        if i < #self.rows then bb:paintRect(x + tx, ry + r.h - 1, tw, 1, c.line) end
    end
    for _, b in ipairs(self.buttons) do
        if b.action then bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.button, b.off and c.line or c.text, Size.radius.window) end
        local lw = math.min(measure(b.label, self.f_btn).w, b.w - self.gap)
        put(bb, b.label, self.f_btn, b.off and c.line or c.text, x + b.x + math.floor((b.w - lw) / 2),
            y + b.y + math.floor((b.h - hn) / 2), lw)
    end
end

function List:getSize() return self.dimen end

function List:refresh()
    self:layout()
    UIManager:setDirty(self, function() return "ui", self.dimen end)
end

function List:onSwipeGame(_, ges)
    local d = ges and ges.direction
    if d == "west" or d == "east" then self:press(d == "west" and "next" or "prev") end
    return true
end

function List:onTapGame(_, ges)
    local p = ges and ges.pos
    if not p then return true end
    for _, b in ipairs(self.buttons) do
        if Style.inside(b, p) then Safe.call("jogos", self.press, self, b.action); return true end
    end
    for _, r in ipairs(self.rows) do
        if Style.inside(r, p) then
            if self.picking then
                Safe.call("jogos", self.rest[r.n].toggle)
                self:refresh()
            else
                Safe.call("jogo", self.play, self, r.n)
            end
            return true
        end
    end
    return true
end

--- Opens the game on top of the list: on closing, it is underneath, with the game first.
function List:play(n)
    local e = table.remove(self.items, n)
    table.insert(self.items, 1, e)
    self.last, self.page = true, 1
    self:refresh()
    e.open()
end

function List:press(action)
    if action == "back" then return self:onBack() end
    if action == "store" then return self.store() end -- on top of here: on closing, the list
    if action == "pick" then
        self.picking, self.page = true, 1
        self:refresh()
    elseif action == "prev" or action == "next" then
        local page = self.page + (action == "next" and 1 or -1)
        if page >= 1 and page <= self.pages then self.page = page; self:refresh() end
    end
end

--- Back: from "Show in the list" to the games, with the choice; from there, closes.
function List:onBack()
    if self.direct or not self.picking then return self:onClose() end
    self.picking, self.page = nil, 1
    self:load()
    self:refresh()
    return true
end

function List:onClose()
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    return true
end

function List:onCloseWidget() self.closed, self.items, self.rest = true, {}, {} end

--- `model()`: the games, the plugins to choose, whether the first is the last opened and the Storefront.
function List.open(plugin, model, picking)
    local scr = List:new{ plugin = plugin, model = model, picking = picking }
    UIManager:show(scr, "full")
    return scr
end

require("repouso_safe").paint(List, "jogos")

return List
