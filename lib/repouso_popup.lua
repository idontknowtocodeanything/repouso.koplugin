--[[--
Window (popup) in the SimpleUI style: white card with rounded corners
and a thin border, bold title with a discreet subtitle, close button,
content with plenty of breathing room and KOReader's own flat buttons at the bottom.

Usage:
    Popup:new{
        title = "Agenda", subtitle = "próximos 14 dias",
        pages = { widget1, widget2 },      -- or content = widget
        buttons = { { text = "Atualizar", callback = fn } },
        dark = false,
    }
The content of each page is built by the caller, with width
`Popup.contentWidth()` and height `Popup.contentHeight()`.
A tap outside the card or on × closes it. ‹ › change pages.
]]

local Blitbuffer = require("ffi/blitbuffer")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local Select = require("repouso_textselect")
local Screen = Device.screen

local Popup = InputContainer:extend{
    name = "repouso_popup",
    modal = true,
    is_repouso_popup = true,
    title = "",
    subtitle = nil,
    pages = nil,
    content = nil,
    buttons = nil,     -- { {text=, callback=}, ... } (one row) or { {row 1}, {row 2} }
    dark = false,
    colors = nil,      -- palette (DashboardView.palette)
    page = 1,
    on_close = nil,
    daily = nil, -- 7.34: a list counted from today: waking up on another day closes it (never a text or an edit)
    tap_pages = false, -- reading: a tap on the right half of the text goes forward, on the left goes back
    keep_pages = false, -- true: the caller reuses the pages after closing
    fullscreen = false, -- 5.3.1: fills the whole screen (reading), but is still a popup: ×, Back and buttons close it
}

local function short() return math.min(Screen:getWidth(), Screen:getHeight()) end

function Popup.outerWidth(full)
    if full then return Screen:getWidth() end
    -- 7.26: the margin is that of the shorter side: in landscape, the window also covers the panel
    return Screen:getWidth() - (short() - math.floor(short() * 0.9))
end

function Popup.padding()
    return math.floor(short() * 0.045)
end
--- 7.18: the spacing between the title, the body and the buttons.
function Popup.gap() return math.floor(Popup.padding() / 3) end

--- 7.18: minimum height of anything tapped in a window: buttons and list rows.
function Popup.touchRow() return Style.px(54) end
function Popup.listRow() return Style.px(48) end
--- A list row: the content centred in the height; the rows touch each
--- other. The FrameContainer stores its position when painting (dimen): that is the touch area.
function Popup.row(w, bg, on_tap)
    local spare = math.max(Size.span.vertical_default * 2, on_tap and Popup.listRow() - w:getSize().h or 0)
    local top = math.floor(spare / 2)
    local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, padding_top = top,
        padding_bottom = spare - top, background = bg, w }
    box.tap_callback = on_tap
    return box
end
local function fontNames()
    local ok, V = pcall(require, "repouso_view")
    if ok and V and V.resolveFonts then
        local ok2, r, b = pcall(V.resolveFonts)
        if ok2 and r and b then return r, b end
    end
    return "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
end
--- Rows of a ButtonTable or ButtonDialog at this height (KOReader's, with the
--- button font, gives about 36 tappable px on a 600 px Kindle). Returns `rows`.
function Popup.tall(rows)
    local h = math.max(1, Popup.touchRow() - 2 * (Size.padding.buttontable or 0))
    local face = fontNames() -- 7.24: the window font in all frames
    for _, r in ipairs(rows) do
        for _, b in ipairs(r) do b.height, b.font_face = b.height or h, b.font_face or face end
    end
    return rows
end

--- 7.28: KOReader's question (ConfirmBox) with the buttons at this height. The
--- fields are its own; it builds the buttons itself, so the table is adjusted
--- only while the box is being built.
function Popup.confirm(o)
    local ConfirmBox = require("ui/widget/confirmbox")
    local ButtonTable = require("ui/widget/buttontable")
    o.cancel_text = o.cancel_text or require("repouso_i18n").T("Cancelar")
    o.init = function(box)
        if not ConfirmBox.init then return end
        local own, new = rawget(ButtonTable, "new"), ButtonTable.new
        ButtonTable.new = function(class, t)
            if t and t.buttons then Popup.tall(t.buttons) end
            return new(class, t)
        end
        local ok, err = pcall(ConfirmBox.init, box)
        ButtonTable.new = own -- (nil: the inherited one applies again)
        if not ok then error(err, 0) end
    end
    local box = ConfirmBox:new(o)
    UIManager:show(box)
    return box
end

--- 7.32: KOReader's box of buttons (ButtonDialog) at this height, with the window
--- title font. KOReader's is always white: in the dark theme it takes the colours of
--- Repouso's windows (in the light one nothing changes). `who`: the plugin, or the
--- colours of the window underneath. `o`: ButtonDialog's own fields.
function Popup.dialog(who, o)
    local ButtonDialog = require("ui/widget/buttondialog")
    o.info_face = o.info_face or Popup.titleFace()
    Popup.tall(o.buttons)
    local c = who or nil
    if c and c.isDarkRender then c = c:isDarkRender() and require("repouso_view").palette(true) or nil end
    if c and c.dark then
        for _, r in ipairs(o.buttons) do
            for _, b in ipairs(r) do b.background = c.bg end
        end
        o.init = function(d)
            if ButtonDialog.init then ButtonDialog.init(d) end
            local ok, err = pcall(Popup.darkenDialog, d, c)
            if not ok then require("logger").warn("Repouso: caixa escura:", err) end
        end
    end
    return ButtonDialog:new(o)
end

--- The parts of a ButtonDialog in the dark theme's colours (before it is painted).
function Popup.darkenDialog(d, c)
    local title = d.title_group and d.title_group[1] and d.title_group[1][1]
    if title and type(title.update) == "function" then
        title.fgcolor, title.bgcolor = c.text, c.bg
        title:update() -- already drawn in black on white
    end
    local frame = d.movable and d.movable[1]
    if frame then frame.background, frame.color = c.bg, c.text end
    Popup.hideRules(frame, { bg = c.line }) -- the lines stay, in the theme's grey
    Popup.darkenButtons(d.buttontable, c)
end

local function border(full) return full and 0 or Size.border.window end

function Popup.contentWidth(full)
    return Popup.outerWidth(full) - 2 * Popup.padding() - 2 * border(full)
end

--- 5.5.1: real height of `rows` rows of buttons (with the rule above),
--- measured in KOReader's own ButtonTable. It used to be estimated from the
--- height of a menu item, smaller than that of a button: with three rows
--- (pages, navigation, font) the last one was cut off at the screen edge.
local footer_cache = {}
function Popup.footerHeight(rows)
    rows = math.max(0, rows or 1)
    if rows == 0 then return 0 end
    local key = rows .. "|" .. Screen:getWidth() .. "x" .. Screen:getHeight()
    if footer_cache[key] then return footer_cache[key] end
    local estimate = Size.item.height_default * rows + Size.line.thin
    local ok, h = pcall(function()
        local ButtonTable = require("ui/widget/buttontable")
        local list = {}
        for i = 1, rows do
            list[i] = { { text = "Ag", callback = function() end } }
        end
        local bt = ButtonTable:new{ width = Popup.outerWidth(true), buttons = Popup.tall(list), zero_sep = true }
        local hh = bt:getSize().h
        if bt.free then pcall(bt.free, bt) end
        return hh
    end)
    local res = (ok and type(h) == "number" and h > 0) and (h + Size.line.thin) or estimate
    -- never less than the old estimate (it was already in use and fitted the smaller windows)
    res = math.max(res, estimate)
    footer_cache[key] = res
    return res
end

-- Usable content height: screen minus margins, title and footer.
-- `rows`: rows of buttons at the bottom (default 1). The measures follow those of the build.
function Popup.contentHeight(full, rows)
    local sh = Screen:getHeight()
    -- title bar (padding above, spacing below) + rule + the body's two spacings
    local chrome = math.floor(Popup.titleFace().size * 1.6) + Popup.padding() + Popup.gap() * 3 + Size.line.thin
    local footer_h = Popup.footerHeight(rows or 1)
    if full then
        -- full screen: only the title, the body and the footer (no margin around)
        return sh - chrome - footer_h
    end
    -- 7.18: the same side margin above and below: fully covers the top bar and the tabs
    return sh - (Screen:getWidth() - Popup.outerWidth()) - chrome - footer_h - 2 * border(full)
end

--- 6.5: short notice that goes away by itself and asks for no tap (KOReader's
--- Notification, at the top of the screen, like the notices of KOReader and
--- SimpleUI themselves). Long text, which would not fit on one line, or an error: the usual
--- notice window, with the given time.
Popup.TOAST_MAX = 44 -- characters
-- Not called "toast": KOReader reads widget.toast and would treat every window as a passing notice.
function Popup.brief(text, timeout)
    text = tostring(text or "")
    if Device.screen_saver_mode and Popup.lockAt() then -- 7.10.2: locked: only in the log
        pcall(function() require("repouso_log").info("aviso com a tela bloqueada: " .. text) end)
        return "bloqueado"
    end
    local len = 0
    for _ in text:gmatch("[^\128-\191]") do len = len + 1 end
    timeout = math.max(timeout or 3, math.ceil(2 + len / 12)) -- 7.24: time to read
    -- 7.22: over the landscape desk clock, the notice is drawn by it, in its position
    local stand = package.loaded["repouso_stand"]
    local scr = type(stand) == "table" and stand.active
    if scr and not scr.closed and not scr.over and scr:angle() ~= 0 and not Popup.anyOpen() then
        require("repouso_undo").inClock(scr, text, timeout)
        return "relógio"
    end
    if len <= Popup.TOAST_MAX and not text:find("\n", 1, true) then
        local ok = pcall(function()
            local Notification = require("ui/widget/notification")
            -- modal: without it KOReader puts it behind an open window
            UIManager:show(Notification:new{ text = text, modal = true, timeout = timeout })
        end)
        if ok then return "toast" end
    end
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
    return "info"
end

--- 6.4: "atualizado 21:10" (today) or "atualizado 11/12 21:10": the same
--- format in the subtitle of all windows and on the news page.
function Popup.updatedText(ts, now)
    ts = tonumber(ts)
    if not ts or ts <= 0 or ts > 4e9 then return nil end -- (time of a damaged file)
    now = now or os.time()
    local ok, I18n = pcall(require, "repouso_i18n")
    local T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
    if os.date("%Y-%m-%d", ts) == os.date("%Y-%m-%d", now) then
        return T("atualizado") .. " " .. os.date("%H:%M", ts)
    end
    return T("atualizado") .. " " .. os.date("%d/%m %H:%M", ts)
end

-- 7.3: title and subtitle at the chosen font scale (repouso_style.lua)
function Popup.titleFace() return Font:getFace(select(2, fontNames()), Style.fsize(0.036, 1)) end
function Popup.subFace() return Font:getFace((fontNames()), Style.fsize(0.026, 1)) end

function Popup:init()
    self.colors = self.colors or {
        bg = Blitbuffer.COLOR_WHITE, text = Blitbuffer.COLOR_BLACK,
        muted = Blitbuffer.COLOR_DARK_GRAY, line = Blitbuffer.COLOR_DARK_GRAY,
    }
    if not self.pages then self.pages = { self.content } end
    -- full screen: KOReader does not repaint what is underneath (faster)
    if self.fullscreen then self.covers_fullscreen = true end
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapOutside = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipePage = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
        -- 7.4: long press selects words in the text (as in KOReader's
        -- TextViewer); on release, Copy and the actions of whoever opened the window
        if self.text_select then
            self.ges_events.HoldStartText = { GestureRange:new{ ges = "hold", range = self.dimen } }
            self.ges_events.HoldPanText = { GestureRange:new{ ges = "hold_pan", range = self.dimen } }
            self.ges_events.HoldReleaseText = { GestureRange:new{ ges = "hold_release", range = self.dimen } }
        end
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    if self.daily then
        self._day = os.date("%Y%m%d")
        self._renew = function() self:renew() end
    end
    self:build()
end

function Popup:build()
    local c = self.colors
    local pad, gap = Popup.padding(), Popup.gap()
    local full = self.fullscreen
    local inner_w = Popup.outerWidth(full) - 2 * border(full)
    local cw = Popup.contentWidth(full)

    -- title + subtitle on the left, × on the right
    local tface, sface = Popup.titleFace(), Popup.subFace()
    local close_face = Font:getFace("cfont", math.floor(tface.size * 1.25))
    local close = TextWidget:new{ text = "×", face = close_face, fgcolor = c.text }
    local close_w = close:getSize().w + pad
    -- without a subtitle the title uses the full width (e.g.: "domingo, 13 de dezembro")
    local has_sub = self.subtitle and self.subtitle ~= ""
    local title_max = has_sub and math.floor((cw - close_w) * 0.6) or math.max(10, cw - close_w - pad)
    if has_sub and self.title_first then -- 7.32: a long note name matters more than when it changed
        local whole = TextWidget:new{ text = self.title, face = tface }
        if whole:getSize().w > title_max then has_sub, title_max = false, math.max(10, cw - close_w - pad) end
        whole:free()
    end
    local head = HorizontalGroup:new{ align = "center",
        TextWidget:new{ text = self.title, face = tface, fgcolor = c.text, max_width = title_max } }
    if has_sub then
        local used = head:getSize().w
        head = HorizontalGroup:new{ align = "center", head[1],
            TextWidget:new{ text = "  " .. self.subtitle, face = sface, fgcolor = c.muted,
                max_width = math.max(10, cw - close_w - used) } }
    end
    local title_h = math.floor(tface.size * 1.6)
    -- generous area (7.3: at least 52 × 52 px)
    self.close_box =
        { w = math.max(close_w + pad, Style.touchMin()), h = math.max(title_h + pad + 2 * gap, Style.touchMin()) }
    local title_bar = FrameContainer:new{
        bordersize = 0, margin = 0, padding = pad, padding_bottom = gap,
        background = c.bg,
        OverlapGroup:new{
            dimen = Geom:new{ w = cw, h = title_h },
            LeftContainer:new{ dimen = Geom:new{ w = cw, h = title_h }, head },
            RightContainer:new{ dimen = Geom:new{ w = cw, h = title_h }, close },
        },
    }

    -- 7.3.6: More… opens in the window itself, in place of the page
    local page = self._more and self:moreList(cw) or self.pages[self.page] or VerticalSpan:new{ width = 0 }
    -- body height: fixed (window always the same size) or that of the tallest
    -- page, so the window does not shrink when turning the page
    local body_h = 0
    if self.fixed then
        local nrows = #Popup.buttonRows(self.buttons)
        -- 7.3: without buttons (only ×), the body gains the footer height
        body_h = Popup.contentHeight(full, nrows + 1)
        -- 6.4: with a single page, without the "‹ 1 / 1 ›" row (greyed-out buttons
        -- say nothing); its space stays in the body and the window does not change
        if #self.pages <= 1 then
            body_h = body_h + math.max(0, Popup.footerHeight(nrows + 1) - Popup.footerHeight(nrows))
        end
    else
        for _, p in ipairs(self.pages) do body_h = math.max(body_h, p:getSize().h) end
        if self._more then body_h = math.max(body_h, page:getSize().h) end -- the whole More… list
    end
    local page_h = page:getSize().h
    local body = FrameContainer:new{
        bordersize = 0, margin = 0, background = c.bg,
        padding = pad, padding_top = gap, padding_bottom = gap,
        LeftContainer:new{ dimen = Geom:new{ w = cw, h = body_h },
            VerticalGroup:new{ align = "left", page,
                VerticalSpan:new{ width = math.max(0, body_h - page_h) } } },
    }

    self.body = body
    local vg = VerticalGroup:new{ align = "left",
        title_bar,
        LineWidget:new{ dimen = Geom:new{ w = inner_w, h = Size.line.thin }, background = c.bg },
        body,
    }

    -- footer: pagination on its own row (‹ 1 / 2 ›) and the caller's buttons
    -- full screen: space between the body and the footer (the height comes later)
    local filler
    if full then
        filler = VerticalSpan:new{ width = 0 }
        table.insert(vg, filler)
    end
    local rows = {}
    if self._more then
        local okI, I18n = pcall(require, "repouso_i18n")
        local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
        table.insert(rows, { { text = T("‹ Voltar"), callback = function() self:closeMore() end } })
    elseif #self.pages > 1 then
        table.insert(rows, {
            { text = "‹", enabled = self.page > 1, callback = function() self:goPage(self.page - 1) end },
            { text = string.format("%d / %d", self.page, #self.pages), id = "page_count", enabled = false, callback = function() end },
            { text = "›", enabled = self.page < #self.pages, callback = function() self:goPage(self.page + 1) end },
        })
    end
    for _, list in ipairs(self._more and {} or Popup.buttonRows(self.buttons)) do
        local row = {}
        for _, b in ipairs(list) do
            table.insert(row, {
                text = b.text,
                enabled = b.enabled ~= false,
                callback = Safe.wrap("botão " .. tostring(b.text), function()
                    if b.close then self:close("botão " .. tostring(b.text)) end
                    b.callback(self)
                end),
            })
        end
        if #row > 0 then table.insert(rows, row) end
    end
    local footer
    if #rows > 0 then
        local ok, ButtonTable = pcall(require, "ui/widget/buttontable")
        if ok then
            footer = VerticalGroup:new{ align = "left" }
            table.insert(
                footer,
                LineWidget:new{ dimen = Geom:new{ w = inner_w, h = Size.line.thin }, background = c.bg }
            )
            if c.dark then
                -- KOReader's Button has a fixed white background and black text:
                -- in the dark theme, theme background (via `background`) and light text
                for _, r in ipairs(rows) do
                    for _, b in ipairs(r) do b.background = c.bg end
                end
            end
            local bt = ButtonTable:new{
                width = inner_w,
                buttons = Popup.tall(rows),
                zero_sep = true,
                show_parent = self,
            }
            if c.dark then Popup.darkenButtons(bt, c) end
            local count = bt.getButtonById and bt:getButtonById("page_count")
            if count and count.label_widget then count.label_widget.fgcolor = c.text end -- 7.24: information, not a greyed-out button
            Popup.hideRules(bt, c)
            table.insert(footer, bt)
        end
    end

    local content = vg
    if full then
        -- full screen: the buttons are stuck to the bottom
        -- sum of the parts (measuring the group before adding the footer would make
        -- KOReader store the wrong measure and break the painting)
        local top_h = 0
        for _, part in ipairs(vg) do top_h = top_h + part:getSize().h end
        local foot_h = footer and footer:getSize().h or 0
        local rest = self.dimen.h - top_h - foot_h
        if rest >= 0 then
            filler.width = rest
            if footer then table.insert(vg, footer) end
            if vg.resetLayout then vg:resetLayout() end
        elseif footer then
            -- 5.5.1: the content went past the screen: the buttons are pinned to the bottom
            -- edge, whole and over the text (they used to be cut off)
            local screen = Geom:new{ w = self.dimen.w, h = self.dimen.h }
            content = OverlapGroup:new{ dimen = screen, vg,
                BottomContainer:new{ dimen = screen:copy(),
                    FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, footer } } }
            self.footer_pinned = true
        end
    elseif footer then
        table.insert(vg, footer)
    end
    self.frame = FrameContainer:new{
        radius = (not full) and Size.radius.window or nil,
        bordersize = border(full),
        -- full screen: the background covers the whole screen, even if the content spills a bit
        width = full and self.dimen.w or nil,
        height = full and self.dimen.h or nil,
        color = c.text,
        background = c.bg,
        padding = 0,
        margin = 0,
        content,
    }
    -- stored measures cleared before painting (see DashboardView.relayout)
    pcall(function() require("repouso_view").relayout(content) end)
    self[1] = full and self.frame or CenterContainer:new{ dimen = self.dimen:copy(), self.frame }
end

--- Paints the button text of a ButtonTable with the dark theme colours.
--- No rules, as in SimpleUI: the lines between the buttons of KOReader's
--- ButtonTable take the background colour (the space they occupy stays the same).
function Popup.hideRules(widget, c, depth)
    depth = depth or 0
    if type(widget) ~= "table" or depth > 12 then return end
    if getmetatable(widget) == LineWidget then
        widget.background = c.bg
        return
    end
    if widget.label_widget then return end
    for _, child in ipairs(widget) do Popup.hideRules(child, c, depth + 1) end
    if widget.container and widget.container ~= widget[1] then Popup.hideRules(widget.container, c, depth + 1) end
end

function Popup.darkenButtons(widget, c, depth)
    depth = depth or 0
    if type(widget) ~= "table" or depth > 12 then return end
    if widget.label_widget and widget.frame then
        local lw = widget.label_widget
        lw.fgcolor = (widget.enabled == false) and c.line or c.text
        if lw.bgcolor then
            lw.bgcolor = c.bg -- 5.6: without `~= nil` (colour is cdata)
            -- 7.32: a long label in two lines is a TextBoxWidget, already drawn in black: draw it again
            if type(lw.update) == "function" then lw:update() end
        end
        widget.frame.background = c.bg
        return
    end
    for _, child in ipairs(widget) do Popup.darkenButtons(child, c, depth + 1) end
    if widget.container then Popup.darkenButtons(widget.container, c, depth + 1) end
end

function Popup:goPage(n)
    if self._more then return end
    if n < 1 or n > #self.pages or n == self.page then return end
    self.page = n
    self:build()
    -- also redraws what is underneath: nothing of the previous page is left
    UIManager:setDirty("all", "ui")
end

--[==[ 7.3: "More…": the actions that do not fit in the window (at most 4 per
     window) in a KOReader ButtonDialog, one button per row. `entries`:
     { text, callback(parent), enabled, keep } (keep: does not close the window
     below). A tap outside closes only More…. The button keeps the entries in
     `more` (to look up an action by name). ]==]
function Popup.moreButton(entries, title)
    local okI, I18n = pcall(require, "repouso_i18n")
    local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
    local list = {}
    for _, e in ipairs(entries or {}) do if type(e) == "table" and e.text then list[#list + 1] = e end end
    return { text = T("Mais…"), more = list, callback = function(parent)
        -- 7.3.6: inside the window (list in place of the page, "‹ Voltar"
        -- below). A ButtonDialog on top did not respond in multi-page
        -- windows and in full-screen reading; and on e-ink a single window
        -- is one redraw less.
        if type(parent) == "table" and parent.openMore then
            parent:openMore(list, title)
            return
        end
        local dialog
        local rows = {}
        for _, e in ipairs(list) do
            rows[#rows + 1] = { { text = e.text, enabled = e.enabled ~= false,
                callback = Safe.wrap("Mais… › " .. tostring(e.text), function()
                    UIManager:close(dialog)
                    e.callback(parent)
                end) } }
        end
        dialog = Popup.dialog(type(parent) == "table" and parent.colors, { title = title, buttons = rows, modal = true })
        UIManager:show(dialog)
    end }
end

function Popup:openMore(list, title)
    self._more = list
    self._more_title = title
    self:build()
    UIManager:setDirty("all", "ui")
end

function Popup:closeMore()
    if not self._more then return end
    self._more = nil
    self:build()
    UIManager:setDirty("all", "ui")
end

--- The More… actions, one per row, wide buttons (large touch target).
function Popup:moreList(cw)
    local c = self.colors
    local rows = {}
    for _, e in ipairs(self._more or {}) do
        rows[#rows + 1] = { { text = e.text, enabled = e.enabled ~= false, align = "left",
            callback = Safe.wrap("Mais… › " .. tostring(e.text), function()
                self._more = nil
                if e.keep then
                    self:build()
                    UIManager:setDirty("all", "ui")
                else
                    self:close("Mais… › " .. tostring(e.text))
                end
                e.callback(self)
            end) } }
    end
    local ok, ButtonTable = pcall(require, "ui/widget/buttontable")
    if not ok or #rows == 0 then return VerticalSpan:new{ width = 0 } end
    local bt = ButtonTable:new{ width = cw, buttons = Popup.tall(rows), zero_sep = true, show_parent = self }
    if c.dark then Popup.darkenButtons(bt, c) end
    self.more_table = bt
    -- the list name (or the selected passage) on top, discreet
    if type(self._more_title) == "string" and self._more_title ~= "" and self._more_title ~= self.title then
        local okT, TB = pcall(require, "ui/widget/textboxwidget")
        if okT then
            return VerticalGroup:new{
                align = "left",
                TB:new{
                    text = self._more_title,
                    face = Popup.subFace(),
                    width = cw,
                    fgcolor = c.muted,
                    bgcolor = c.bg,
                },
                VerticalSpan:new{ width = Size.span.vertical_large },
                bt,
            }
        end
    end
    return bt
end

--- 7.3: all the actions of a window, More… ones included (tests, search).
function Popup.allActions(buttons)
    local out = {}
    for _, b in ipairs(Popup.flatButtons(buttons)) do
        out[#out + 1] = b
        for _, e in ipairs(b.more or {}) do out[#out + 1] = e end
    end
    return out
end

--- Buttons in rows: a plain list is a single row.
function Popup.buttonRows(buttons)
    if type(buttons) ~= "table" or #buttons == 0 then return {} end
    if type(buttons[1]) == "table" and buttons[1].text == nil and type(buttons[1][1]) == "table" then
        return buttons
    end
    return { buttons }
end

--- All the buttons in a single list (to find one by its text).
function Popup.flatButtons(buttons)
    local out = {}
    for _, row in ipairs(Popup.buttonRows(buttons)) do
        for _, b in ipairs(row) do out[#out + 1] = b end
    end
    return out
end

--- Body height in fixed-size windows (the "‹ 1 / 2 ›" row already subtracted).
--- extra_rows: rows of buttons beyond the first.
function Popup.fixedBodyHeight(extra_rows, full)
    -- the "‹ 1 / 2 ›" row + the first row of buttons + the extra ones
    return Popup.contentHeight(full, 2 + (extra_rows or 0))
end

--[[ 7.10.2: with the sleep screen in front, no Repouso window (nor
     single-line notice) stays on top of it: what opened after the lock,
     for example a finished download, goes below the screen and shows on
     unlock. Only touches Repouso windows and passing notices; another
     plugin's password screen stays on top. Returns how many went down. ]]
local function lockAt()
    local stack = UIManager._window_stack
    for i = 1, type(stack) == "table" and #stack or 0 do
        local w = type(stack[i]) == "table" and stack[i].widget
        if type(w) == "table" and (w._repouso or w.name == "ScreenSaver") then return i, stack end
    end
end
Popup.lockAt = lockAt
function Popup.belowLock()
    local at, stack = lockAt()
    if not at then return 0 end
    local n = 0
    for i = at + 1, #stack do
        local w = stack[i].widget
        if type(w) == "table" and (w.is_repouso_popup or w.toast) then
            table.insert(stack, at + n, table.remove(stack, i))
            n = n + 1
        end
    end
    return n, stack[at + n].widget
end

function Popup:onShow()
    if Device.screen_saver_mode then
        local ok, n = pcall(Popup.belowLock)
        if ok and n > 0 then return true end -- nothing to paint now
    end
    UIManager:setDirty(self, "full")
    return true
end

--- `how`: how it closed (goes to the log when the panel closes right after)
function Popup:close(how)
    self._close_how = self._close_how or how
    UIManager:close(self)
end

function Popup:onClose()
    self:close("voltar")
    return true
end

--- 7.34: woke up on another day: a `daily` window still shows yesterday as today, and closes
--- (what is behind is redrawn as on any closing). Only once the unlock is over, and never
--- from under another window: when that one closes, this one is painted again (paintTo).
function Popup:onResume()
    if not self.daily or self._day == os.date("%Y%m%d") then return end
    self._old_day = true
    self:renewSoon()
end
function Popup:renewSoon()
    UIManager:unschedule(self._renew)
    UIManager:scheduleIn(1, self._renew)
end
function Popup:renew()
    if not self._old_day or self._gone or Device.screen_saver_mode or require("repouso_safe").locking or lockAt() then return end
    local stack = UIManager._window_stack or {}
    for i = #stack, 1, -1 do
        local w = stack[i].widget
        if w == self then return self:close("mudou o dia") end
        if not w.toast then return end
    end
end
function Popup:onSuspend() if self._renew then UIManager:unschedule(self._renew) end end
function Popup:paintTo(...)
    if self._old_day then self:renewSoon() end
    return InputContainer.paintTo(self, ...)
end

--[[ 6.6.1: the tap that closes a window sometimes reaches the Kindle
     twice (or the screen lags and the finger taps again): the second fell on
     the panel, outside the areas, and closed the panel too, going back to the
     SimpleUI screen. The panel ignores taps right after a window closes. ]]
Popup.GUARD_CLOSE = 1.0  -- s: tap outside the areas (would close the panel)
Popup.GUARD_ACTION = 0.5 -- s: tap on an area (would open another window)
local okSocket, socket = pcall(require, "socket")
local gettime = okSocket and type(socket) == "table" and socket.gettime or nil
function Popup.now() return gettime and gettime() or os.time() end

--- For KOReader boxes opened over the panel (keyboard, confirmation):
--- counts as a window that has just closed.
function Popup.markClosed(how)
    Popup.last_closed, Popup.last_how = Popup.now(), how or "caixa de texto"
end

--- Seconds since the last window closed (nil: none closed yet) and how.
--- 7.3.5: is there a Repouso window open (in KOReader's window stack)?
function Popup.anyOpen()
    local stack = UIManager._window_stack
    if type(stack) ~= "table" then return false end
    for _, w in ipairs(stack) do
        if type(w) == "table" and type(w.widget) == "table" and w.widget.is_repouso_popup then return true end
    end
    return false
end

function Popup.sinceClosed()
    if not Popup.last_closed then return nil end
    return math.max(0, Popup.now() - Popup.last_closed), Popup.last_how
end

function Popup:onCloseWidget()
    Popup.last_closed, Popup.last_how = Popup.now(), self._close_how or "pelo Repouso"
    self._gone = true
    if self._renew then UIManager:unschedule(self._renew) end
    -- 5.3.1: clears only the window area (before: the whole screen flashed)
    local region = self.frame and self.frame.dimen
    if region and region.w and region.w > 0 then
        region = region:copy()
        UIManager:setDirty(nil, function() return "flashui", region end)
    else
        UIManager:setDirty(nil, "full")
    end
    if self.on_close then self.on_close() end
    -- 7.0.2: the panel underneath rebuilds what was stale (repouso_screen.lua)
    if Popup.after_close then pcall(Popup.after_close) end
    -- 7.15: opened by a Bookshelf card: it shows what changed
    local C = package.loaded["repouso_cards"]
    if type(C) == "table" and C.touched then UIManager:nextTick(function() pcall(C.settle) end) end
    -- frees the page memory (texts and boxes) right on closing: on a Kindle
    -- with little RAM, several windows opened and closed added up until the
    -- collector ran. Icons come from KOReader's cache and are not freed here.
    if not self.keep_pages and not self._freed then
        self._freed = true
        Popup.freed = (Popup.freed or 0) + 1
        for _, pg in ipairs(self.pages or {}) do
            if type(pg) == "table" and pg.free then pcall(pg.free, pg) end
        end
        collectgarbage("step", 0)
    end
end

--- 7.3.2: the window takes all gestures (tap, long press, drag...).
--- KOReader passes an unused gesture to the "always active" widgets
--- underneath, and SimpleUI's home screen opened the book tapped below the window.
function Popup:onGesture(ev)
    local ok, handled = pcall(InputContainer.onGesture, self, ev)
    if ok and handled then return handled end
    return true
end

-- 7.14.1: the selection marks the text itself (repouso_textselect.lua)
function Popup:onHoldStartText(_, ges)
    if not self._more and ges and ges.pos then
        Select.start(self, self.pages and self.pages[self.page], ges.pos)
    end
    return true
end
function Popup:onHoldPanText(_, ges)
    if ges and ges.pos then Select.pan(self, ges.pos) end
    return true
end
function Popup:onHoldReleaseText(_, ges)
    local text = Select.finish(self, ges and ges.pos)
    if text then self:onTextSelected(text) end
    return true
end

--- What to do with the selected text, in a menu near it.
function Popup:onTextSelected(text)
    if type(text) ~= "string" or not text:match("%S") then return end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local okI, I18n = pcall(require, "repouso_i18n")
    local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
    local list = { { text = T("Copiar"), callback = function()
        local okD, Device2 = pcall(require, "device")
        if okD and Device2.input and Device2.input.setClipboardText then pcall(Device2.input.setClipboardText, text) end
        Popup.clipboard = text
        Popup.brief(T("Copiado."), 2)
    end } }
    -- 7.5: as in KOReader: Dictionary and Translate. The window stops being
    -- "modal" for a moment, so the answer appears on top of it.
    local function above(fn)
        return function()
            self.modal = false
            pcall(fn)
            UIManager:scheduleIn(20, function() self.modal = true end) -- translation may take a while
        end
    end
    local RUI, FM = package.loaded["apps/reader/readerui"], package.loaded["apps/filemanager/filemanager"]
    local ui = (RUI and RUI.instance) or (FM and FM.instance)
    if ui and ui.dictionary and ui.dictionary.onLookupWord then
        list[#list + 1] = { text = T("Dicionário"), callback = above(function() ui.dictionary:onLookupWord(text) end) }
    end
    list[#list + 1] = {
        text = T("Traduzir"),
        callback = above(function() require("ui/translator"):showTranslation(text, true) end),
    }
    return Select.menu(self, list)
end

function Popup:onTapOutside(_, ges)
    local f = self.frame and self.frame.dimen
    local pos = ges and ges.pos
    if not f or not pos then self:close("toque fora") return true end
    if pos.x < f.x or pos.x >= f.x + f.w or pos.y < f.y or pos.y >= f.y + f.h then
        self:close("toque fora") -- outside the card
        return true
    end
    -- top right corner: ×
    if self.close_box and pos.x >= f.x + f.w - self.close_box.w and pos.y < f.y + self.close_box.h then
        self:close("×")
        return true
    end
    -- tappable items of the page (e.g.: a task): they have tap_callback and dimen (from painting)
    -- (7.0: also one level down, for a title grouped with the 1st row)
    if self._more then return true end -- the More… list answers through its own buttons
    local page = self.pages and self.pages[self.page]
    -- 7.3: without an exact hit, the area enlarged to 52 px with the nearest centre
    local m, near, near_d = Style.touchMin(), nil, nil
    local function hitIn(list, depth)
        for _, w in ipairs(list or {}) do
            if type(w) == "table" then
                local d = w.tap_callback and w.dimen
                if d and d.x and pos.x >= d.x and pos.x < d.x + d.w and pos.y >= d.y and pos.y < d.y + d.h then
                    return w
                end
                -- 7.5: links in the text only by an exact tap (the rest turns the page)
                local nd = d and d.x and not w.exact_tap and Style.nearDistance(d, pos, m)
                if nd and (not near_d or nd < near_d) then near, near_d = w, nd end
                if depth < 1 and not w.tap_callback then
                    local inner = hitIn(w, depth + 1)
                    if inner then return inner end
                end
            end
        end
    end
    local hit = hitIn(page, 0) or near
    if hit then
        -- 7.3: the tap position goes along (whoever draws knows where it was)
        hit.tap_callback(pos)
        return true
    end
    -- reading: a tap on the text turns the page (right half goes forward)
    local b = self.tap_pages and #self.pages > 1 and self.body and self.body.dimen
    if b and b.x and pos.x >= b.x and pos.x < b.x + b.w and pos.y >= b.y and pos.y < b.y + b.h then
        if pos.x >= b.x + b.w / 2 then self:goPage(self.page + 1) else self:goPage(self.page - 1) end
        return true
    end
    return true
end

function Popup:onSwipePage(_, ges)
    if self._more then return true end
    if #self.pages <= 1 or not ges then return false end
    if ges.direction == "west" then self:goPage(self.page + 1) return true end
    if ges.direction == "east" then self:goPage(self.page - 1) return true end
    return false
end

--- Splits a list of widgets into pages that fit in `max_h`.
--- `items` may contain { widget, keep_with_next = true } for headers.
function Popup.paginate(items, max_h, width, paging_reserved)
    local pages, cur, used = {}, VerticalGroup:new{ align = "left" }, 0
    local function flush()
        if #cur > 0 then table.insert(pages, cur) end
        cur, used = VerticalGroup:new{ align = "left" }, 0
    end
    local i = 1
    while i <= #items do
        local it = items[i]
        local w = it.widget or it
        local h = w:getSize().h
        local extra = 0
        if it.keep_with_next and items[i + 1] then
            local nx = items[i + 1]
            extra = (nx.widget or nx):getSize().h
        end
        if used > 0 and used + h + extra > max_h then flush() end
        -- 7.18: a spacer does not open a page (it would start lower than the others)
        if #pages == 0 or used > 0 or getmetatable(w) ~= VerticalSpan then
            table.insert(cur, w)
            used = used + h
        end
        i = i + 1
    end
    flush()
    if #pages == 0 then table.insert(pages, VerticalGroup:new{ align = "left" }) end
    -- with more than one page the footer gains the "‹ 1 / 2 ›" row: redo with that much less height
    if #pages > 1 and not paging_reserved then
        return Popup.paginate(items, max_h - Popup.footerHeight(2) + Popup.footerHeight(1), width, true)
    end
    return pages
end

--- 7.26: the page with the row of `entry` (the panel's "mais N ›" opens the
--- window at the first item it did not show). The rows carry `entry`.
function Popup.pageOf(pages, entry)
    if type(entry) ~= "table" then return nil end
    for n, page in ipairs(pages) do
        for _, row in ipairs(page) do
            local e = row.entry
            if e and (e == entry or (e.order == entry.order and e.start == entry.start
                    and e.title == entry.title and e.summary == entry.summary)) then
                return n
            end
        end
    end
end

Safe.methods(
    Popup,
    { "onTapOutside", "onSwipePage", "onHoldStartText", "onHoldPanText", "onHoldReleaseText" },
    "janela: "
)
Safe.paint(Popup, "janela")

return Popup
