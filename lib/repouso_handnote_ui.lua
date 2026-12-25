--[[--
7.6.9: the handwritten notes screen.
7.7: in Ink Away's arrangement: the toolbar (icon and name; a second
tap on a tool opens its settings), the sheet and the page bar.
7.9: Ink Away's whole bar (Pen, Eraser, Shapes, Undo, Redo,
Settings, Pages, File, Exit) on any side and collapsible
(repouso_handnote_tools.lua); the finger drawn straight from touch, without waiting
for gestures (repouso_handnote_raw.lua), with stabilizer; round tip; and the
stroke area refreshed in grays at the end (without the leftovers of the e-ink
fast mode).
The drawing lives in a screen-sized image; each stroke segment is
painted on it and only that piece of the screen is refreshed. The page is saved on
page change, on close and before the Kindle sleeps, never during a
stroke. No network.
]]
require("repouso_compat")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local HN = require("repouso_handnote")
local Tools = require("repouso_handnote_tools")
local Style = require("repouso_style")
local Screen = Device.screen

local UI = {}

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and type(I18n) == "table" and I18n.T then return I18n.T(s) end
    return s
end

local PAPER_NAMES = Tools.PAPER_NAMES
UI.PAPER_NAMES = PAPER_NAMES
UI.ICONS = Tools.ICONS

local function gray(v, fallback)
    if Blitbuffer.Color8 then
        local ok, c = pcall(Blitbuffer.Color8, v)
        if ok and c then return c end
    end
    return fallback
end

local NoteScreen = InputContainer:extend{
    name = "repouso_handnote",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
}
UI.NoteScreen = NoteScreen
NoteScreen.TOOLS = Tools.TOOLS

local function pick(v, list, default) if list[v] then return v end return default end

function NoteScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local ok, V = pcall(require, "repouso_view")
    local reg, bold = "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
    local dark = self:isDark()
    if ok and V then
        local okf, r, b = pcall(V.resolveFonts)
        if okf and r and b then reg, bold = r, b end
        self.c = V.palette(dark)
        self.trackedText = V.trackedText
    end
    self.c = self.c
        or { bg = Blitbuffer.COLOR_WHITE, text = Blitbuffer.COLOR_BLACK, muted = Blitbuffer.COLOR_DARK_GRAY }
    self.ink = self.c.text
    self.tone = HN.toneFor(Blitbuffer, dark)
    self.paper_color = dark and gray(0x44, Blitbuffer.COLOR_DARK_GRAY) or gray(0xC8, Blitbuffer.COLOR_LIGHT_GRAY)
    self.reg, self.bold = reg, bold
    self.dir = self.plugin and self.plugin.icsDir and (self.plugin:icsDir() .. "/maos") or "maos"
    -- the choices (stored): pen, size, stabilizer, eraser, shape, bar, sheet
    self.pen_kind = HN.PEN_BY_KEY[self:get("handnote_pen_kind") or ""] and self:get("handnote_pen_kind") or "fine"
    local old = tonumber(self:get("handnote_pen")) -- 7.9: the earlier pen (fine, medium, thick)
    self.size = tonumber(self:get("handnote_size")) or (old and ({ 2, 3, 4 })[old]) or 3
    if not HN.SIZES[self.size] then self.size = 3 end
    self.stab = tonumber(self:get("handnote_stab")) or 2
    if not Tools.STAB[self.stab] then self.stab = 2 end
    self.eraser_mode = self:get("handnote_eraser_mode") == "area" and "area" or "stroke"
    self.eraser = tonumber(self:get("handnote_eraser")) or 2
    if not Tools.ERASERS[self.eraser] then self.eraser = 2 end
    self.shape = pick(self:get("handnote_shape"), Tools.SHAPE_NAMES, "line")
    self.straighten = self:get("handnote_straighten") ~= false
    self.side = pick(self:get("handnote_bar"), Tools.SIDE_NAMES, "top")
    self.folded = self:get("handnote_fold") == true
    self.paper = pick(self:get("handnote_paper"), PAPER_NAMES, "lines")
    self.gap = tonumber(self:get("handnote_gap")) or 2
    if not Tools.GAPS[self.gap] then self.gap = 2 end
    self.raw_wanted = self:get("handnote_raw") ~= false
    self.tool = "pen"
    self.erasing = false
    self.z, self.vx, self.vy = 1, 0, 0 -- 7.10: zoom (repouso_handnote_view)
    self:layout()
    self:setGestures()
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.ids = self:listIds()
    self.had_note = self.note and self:noteThere() -- the note still without a file is created on the 1st sheet
    self:openPage(self:firstPage())
    self:installRaw()
end

--- 7.23: this notebook's sheets: those of the note (`self.note`) or, without it, the loose ones.
function NoteScreen:listIds()
    if not (self.plugin and self.plugin.icsDir) then return HN.list(self.dir) end
    local HT = require("repouso_handtext")
    if self.note then return HT.sheets(self.plugin, self.note.sc, self.note.rel) end
    return HT.loose(self.plugin)
end

--- Names already used: those of all sheets, including the notes' ones.
function NoteScreen:taken()
    local t = {}
    for _, id in ipairs(HN.list(self.dir)) do t[id] = true end
    for _, id in ipairs(self.ids) do t[id] = true end
    return t
end

function NoteScreen:noteThere()
    return require("libs/libkoreader-lfs").attributes(self.note.sc.dir .. "/" .. self.note.rel, "mode") == "file"
end

--- 7.23: the new sheet `id` goes into the note text. Not saved: it stays loose
--- in the list (the ink is already on disk) and the next save tries again.
function NoteScreen:noteSync(id)
    if not self.note then return end
    self.to_link = self.to_link or {}
    if id then self.to_link[#self.to_link + 1] = id end
    if #self.to_link == 0 then self.to_link = nil; return end
    local ok, done, err = pcall(require("repouso_handtext").write, self.plugin, self.note.sc, self.note.rel, self.to_link,
        self.had_note)
    if ok and done then self.to_link, self.had_note = nil, true; return end
    require("logger").warn("Repouso: a folha não entrou na nota:", tostring(ok and err or done))
end

--- The page the notebook opens on (nil: a new one).
--- 7.26.1: outside a note, each drawing is a note: without a request (`start_id`), a new one.
function NoteScreen:firstPage()
    for i, id in ipairs(self.ids) do if id == self.start_id then return i end end
    if self:isLoose() then return nil end
    return #self.ids > 0 and #self.ids or nil
end

--- 7.26.1: a loose drawing (of no note)? The others are not its pages.
--- (the desk clock one is still a notebook, with the arrows)
function NoteScreen:isLoose()
    return self.plugin ~= nil and self.plugin.icsDir ~= nil and not self.note and not self.stand
end

--- 7.28: are the other drawings in the Notes tab? (with a single note for all, it
--- does not list them: the Drawings button stays)
function NoteScreen:inNotesList()
    if not self:isLoose() then return false end
    local ok, sc = pcall(function() return require("repouso_vaultnotes").scope(self.plugin) end)
    return ok and sc and not sc.note or false
end

--- 7.28: options the person has already changed, the only rare ones the sheet shows.
function NoteScreen:usedOptions()
    return { side = self:get("handnote_bar") ~= nil, gap = self:get("handnote_gap") ~= nil,
        raw = self:get("handnote_raw") ~= nil }
end

function NoteScreen:isDark() return self.plugin and self.plugin.isDarkRender and self.plugin:isDarkRender() or false end

function NoteScreen:setGestures()
    if not Device:isTouchDevice() then return end
    local cv = Geom:new{ x = self.canvas.x, y = self.canvas.y, w = self.canvas.w, h = self.canvas.h }
    self.ges_events = {
        TapNote = { GestureRange:new{ ges = "tap", range = self.dimen } },
        TouchNote = { GestureRange:new{ ges = "touch", range = cv } },
        PanNote = { GestureRange:new{ ges = "pan", range = cv } },
        HoldPanNote = { GestureRange:new{ ges = "hold_pan", range = cv } },
        PanReleaseNote = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
        HoldReleaseNote = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
        SwipeNote = { GestureRange:new{ ges = "swipe", range = cv } },
        HoldNote = { GestureRange:new{ ges = "hold", range = cv } },
        -- 7.9: two-finger tap = undo (as in Ink Away)
        TwoTapNote = { GestureRange:new{ ges = "two_finger_tap", range = cv } },
    }
end

--- 7.7: the lock and Ink Away functions (repouso_handnote_lock), if loaded.
function NoteScreen:lockHelper()
    return self.plugin and self.plugin.HandnoteLock
end
function NoteScreen:get(k) return self.plugin and self.plugin.getSetting and self.plugin:getSetting(k) end
function NoteScreen:set(k, v) if self.plugin and self.plugin.setSetting then self.plugin:setSetting(k, v) end end

-- ---------------------------------------------------------------- measures
function NoteScreen:layout()
    local W, H = self.dimen.w, self.dimen.h
    local m = Screen:scaleBySize(8)
    self.m = m
    local touch = Screen:scaleBySize(52)
    self.touch = touch
    -- 7.9.2: Repouso's font scale (and the size chosen in the menu)
    local function f(name, ratio, min) return Font:getFace(name, Style.fsize(ratio, min)) end
    self.f_label = f(self.reg, 0.024, 12)    -- the cells and the date
    self.f_cell_on = f(self.bold, 0.024, 12)
    self.f_label_small, self.f_cell_on_small = f(self.reg, 0.020, 12), f(self.bold, 0.020, 12)
    self.f_head = f(self.reg, 0.020, 12)     -- spaced labels
    self.f_status = f(self.bold, 0.028, 10)
    self.f_btn = f(self.bold, 0.028, 10)
    self.f_item, self.f_item_on = f(self.reg, 0.027, 9), f(self.bold, 0.027, 9)
    local L = Tools.layout{ W = W, H = H, m = m, touch = touch, side = self.side, folded = self.folded,
        head = self.head_h, no_pages = self:inNotesList() }
    self.L, self.buttons, self.canvas = L, L.buttons, L.canvas
    if self.head_h then -- 7.20: on the desk clock, the button back to the time, in the band
        local w = math.floor(touch * 1.8)
        self.back = { x = W - m - w, y = math.floor((self.head_h - touch) / 2), w = w, h = touch, label = T("Fechar"),
            action = { close = true }, nav = true }
        L.buttons[#L.buttons + 1] = self.back
    end
    self.btn_h = L.bar and (L.vertical and L.buttons[1].h or L.bar.h) or touch
    self.nav_h = math.max(touch, math.floor(H * 0.066))
    -- the name font fits the longest one ("Borracha", "Desfazer")
    local tw = L.buttons[1] and L.buttons[1].tool and L.buttons[1].w or W
    local longest = 0
    for _, t in ipairs(Tools.TOOLS) do
        longest = math.max(longest, #T(t.label))
    end
    local size = math.max(
        Style.minFont(),
        math.min(Style.fsize(0.021, 12), math.floor((tw - 4) * 100 / math.max(1, longest * 0.58) / Screen:scaleBySize(100)))
    )
    self.f_tool, self.f_tool_on = Font:getFace(self.reg, size), Font:getFace(self.bold, size)
end

--- Bar side changed (or collapsed): the sheet changes size; the page is
--- fitted to the new size (stored strokes are not lost).
function NoteScreen:relayout()
    self:savePage(true)
    self:layout()
    self:placeText()
    self:setGestures()
    if self.frame then self.frame:free(); self.frame = nil end
    self.page = HN.refit(self.page, self.canvas.w, self.canvas.h)
    self:resetView()
    self:rebuild()
    self:refresh("full")
end

-- ---------------------------------------------------------------- state
--- Is the tool shown as selected (one at a time)?
function NoteScreen:toolActive(b)
    if not b.tool then return false end
    -- 7.9.1: with a sheet open, only its button stays selected
    if self.panel then return self.panel.kind == b.tool end
    if Tools.MODES[b.tool] then return self.tool == b.tool end
    return false
end

function NoteScreen:buttonLabel(b)
    if b.action.info then
        if self:isLoose() then return self.index and T("Nota à mão") or T("Nota à mão nova") end
        local n = #self.ids + (self.index and 0 or 1)
        return string.format(T("Página %d de %d"), self.index or n, n)
    end
    if b.tool == "pages" and self:isLoose() then return T("Notas") end -- 7.27: they are other notes, not pages of this one
    return T(b.label)
end

function NoteScreen:state()
    local p = self.plugin
    return {
        tool = self.tool,
        pen_kind = self.pen_kind,
        size = self.size,
        stab = self.stab,
        eraser_mode = self.eraser_mode,
        eraser = self.eraser,
        shape = self.shape,
        straighten = self.straighten,
        side = self.side,
        folded = self.folded,
        paper = self.paper,
        gap = self.gap,
        raw = self.raw_wanted,
        raw_ok = self.raw_supported,
        ids = self.ids,
        loose = self:isLoose(),
        index = self.index,
        pages_top = self.pages_top,
        clock = self.stand ~= nil,
        can_type = self:canType(),
        has_inkaway = p and p.inkAway and p:inkAway() and true or false,
    }
end

-- ---------------------------------------------------------------- sheets
--- Opens (or closes, if already open) the settings sheet of `kind`.
function NoteScreen:togglePanel(kind)
    if self.panel and self.panel.kind == kind then self.panel = nil; return end
    local st = self:state()
    if kind == "settings" or kind == "file" then st.used = self:usedOptions() end
    local items = Tools.panelItems(kind, st, T)
    if #items == 0 then self.panel = nil; return end
    self.panel = Tools.panelBox(self.L, kind, items, self.dimen.w, self.dimen.h, self.m, Style.px(54))
end

require("repouso_handnote_paint")(NoteScreen, T)
require("repouso_handnote_view")(NoteScreen)
require("repouso_handnote_text")(NoteScreen)

-- ---------------------------------------------------------------- pages
--- Opens page `i` of the list (nil: a new page, still without a file).
function NoteScreen:openPage(i)
    if i and self.ids[i] then
        self.index, self.id = i, self.ids[i]
        self.page = HN.load(self.dir, self.id, self.L.canvas.w, self.L.canvas.h)
        self.unread = not self.page or nil -- could not read: the file stays
        self.page = self.page or HN.new(self.canvas.w, self.canvas.h)
    else
        self.unread = nil
        self.id = HN.newId(os.time(), self:taken())
        self.index = nil
        self.page = HN.new(self.L.canvas.w, self.L.canvas.h)
    end
    if self:placeText() then self:setGestures() end
    self.page = HN.refit(self.page, self.canvas.w, self.canvas.h)
    self.dirty = false
    self:resetView()
    self:rebuild()
end

--- 7.21: no page that way? A new sheet is only on "+".
function NoteScreen:pageEnd(a)
    if self:isLoose() then return (a.prev or a.next) and true or false end -- the other drawings: in Notes and in "Páginas"
    local at = self.index or #self.ids + 1
    return a.prev and at <= 1 or a.next and at >= #self.ids or false
end

--- Saves the page, if changed (and the PNG image alongside, for use outside).
--- `light`: only the ink (before sleeping and on autosave); the PNG
--- image and the copy for Ink Away wait until the notebook closes.
function NoteScreen:savePage(light)
    if not self.dirty or not self.page then
        if not light and self.png_pending then self:exportPending() end
        return false
    end
    if HN.empty(self.page) and (self.unread or not self.index) then self.dirty = false; return false end
    if self.unread then -- the new page takes the place; the file that did not open, alongside
        os.rename(HN.path(self.dir, self.id), HN.path(self.dir, self.id, ".tinta.ruim"))
        self.unread = nil
    end
    local okc, saved = pcall(HN.save, self.dir, self.id, self.page)
    local ok = okc and saved ~= false
    local fresh = ok and not self.index
    if fresh then
        self.ids[#self.ids + 1] = self.id
        table.sort(self.ids)
        for k, id in ipairs(self.ids) do if id == self.id then self.index = k end end
    end
    if ok then
        self.saved_any, self.last_saved = true, self.id
        self:noteSync(fresh and self.id or nil)
        self.png_pending = self.png_pending or {}
        self.png_pending[self.id] = self.page
        if not light then self:exportPending() end
    else
        -- 7.7.1: not saved: the page stays "to be saved" and the person is told
        require("logger").warn("Repouso: nota à mão: não gravou", tostring(self.id), tostring(saved))
        if not self.warned_save then
            self.warned_save = true
            pcall(
                function()
                    UIManager:show(require("ui/widget/infomessage"):new{
                        text = T("Não deu para gravar a página (disco cheio?)."),
                        timeout = 4,
                    })
                end
            )
        end
    end
    self.dirty = not ok
    return ok
end

--- 7.9.2: can we leave this page? (saved, or nothing to save)
function NoteScreen:leavePage()
    if self.index and HN.empty(self.page) and not self.unread then self:dropPage(); return true end
    self.warned_save = nil -- warns again at each attempt
    self:savePage()
    return not self.dirty
end

--- Removes the page from the list, from disk and from the image queue.
function NoteScreen:dropPage()
    if self.index then
        if self.plugin and self.plugin.icsDir then pcall(require("repouso_handtext").drop, self.plugin, self.id) end
        for i = #(self.to_link or {}), 1, -1 do
            if self.to_link[i] == self.id then table.remove(self.to_link, i) end
        end
        pcall(HN.delete, self.dir, self.id)
        if self.png_pending then self.png_pending[self.id] = nil end
        local HL = self:lockHelper()
        if HL then pcall(HL.removeFromInkAway, self.id) end
        table.remove(self.ids, self.index)
        self.saved_any, self.index = true, nil
    end
    self.dirty = false
end

--- The PNG image of saved pages (and the copy in the Ink Away library).
function NoteScreen:exportPending()
    local pend = self.png_pending
    self.png_pending = nil
    if not pend then return end
    local HL, ids = self:lockHelper(), {}
    for id, page in pairs(pend) do
        pcall(UI.exportPNG, page, HN.path(self.dir, id, ".png"))
        ids[#ids + 1] = id
    end
    -- 7.12: and the Repouso notebook in Ink Away, with strokes it can edit
    table.sort(ids)
    if HL then pcall(HL.shareSaved, self.plugin, ids, function(id) return HN.path(self.dir, id, ".png") end) end
end

--- The page as an image (white background, black ink, grays in gray), without the paper.
function UI.exportPNG(page, path)
    page = HN.unfit(page)
    local img = Blitbuffer.new(page.w, page.h, Blitbuffer.TYPE_BB8)
    img:fill(Blitbuffer.COLOR_WHITE)
    local okd = pcall(HN.drawPage, img, 0, 0, page, Blitbuffer.COLOR_BLACK, 1, HN.toneFor(Blitbuffer, false))
    local ok = okd and pcall(img.writePNG, img, path)
    img:free()
    return ok and true or false
end

function NoteScreen:getSize() return self.dimen end

function NoteScreen:paintTo(bb, x, y)
    if self.frame then bb:blitFrom(self.frame, x, y, 0, 0, self.dimen.w, self.dimen.h) end
end

function NoteScreen:refresh(mode, rect)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.dimen end)
end

require("repouso_handnote_touch")(NoteScreen)

-- the choices that stay on the open sheet (the rest close the sheet)
local KEEP_OPEN = {
    set_size = true,
    set_stab = true,
    set_emode = true,
    set_eraser = true,
    set_gap = true,
    set_paper = true,
    toggle_straight = true,
    toggle_raw = true,
    pages_top = true,
}

--- Selects tool `tool`: if it already was, opens (or closes) its sheet.
function NoteScreen:pickTool(tool)
    if self.tool == tool then self:togglePanel(tool)
    else self.tool, self.panel = tool, nil end
    self.erasing = self.tool == "eraser"
end

function NoteScreen:press(a, from_panel)
    if a.close then return self:onClose() end
    if a.info or a.noop then return end
    local reopen = from_panel and self.panel and self.panel.kind
    if from_panel then
        self.panel = nil
        -- 7.9.2: choices that return before the end do not leave the sheet painted
        if a.new or a.duplicate or a.delete then self:rebuild(); self:refresh("ui") end
    end
    if self:pressView(a) then self.panel = nil -- 7.10: zoom and move
    elseif a.pen then self:pickTool("pen")
    elseif a.eraser then self:pickTool("eraser")
    elseif a.shapes then self:pickTool("shapes")
    elseif a.settings or a.pages or a.file then
        self.pages_top = nil
        self:togglePanel(a.settings and "settings" or a.pages and "pages" or "file")
    elseif a.unfold or a.fold then
        self.folded = a.fold and true or false
        self:set("handnote_fold", self.folded)
        self.panel = nil
        return self:relayout()
    elseif a.set_side then
        self.side, self.folded = a.set_side, false
        self:set("handnote_bar", self.side); self:set("handnote_fold", false)
        return self:relayout()
    elseif a.set_pen then
        self.pen_kind, self.tool, self.erasing = a.set_pen, "pen", false
        self:set("handnote_pen_kind", self.pen_kind)
    elseif a.pages_top then
        self.pages_top = a.pages_top
    elseif a.set_size then
        self.size = a.set_size
        self:set("handnote_size", self.size)
    elseif a.set_stab then
        self.stab = a.set_stab
        self:set("handnote_stab", self.stab)
    elseif a.set_emode then
        self.eraser_mode = a.set_emode
        self:set("handnote_eraser_mode", self.eraser_mode)
    elseif a.set_eraser then
        self.eraser, self.tool, self.erasing = a.set_eraser, "eraser", true
        self:set("handnote_eraser", self.eraser)
    elseif a.set_shape then
        self.shape, self.tool, self.erasing = a.set_shape, "shapes", false
        self:set("handnote_shape", self.shape)
    elseif a.toggle_straight then
        self.straighten = not self.straighten
        self:set("handnote_straighten", self.straighten)
    elseif a.toggle_raw then
        self.raw_wanted = not self.raw_wanted
        self:set("handnote_raw", self.raw_wanted)
        if self.raw_wanted then self:installRaw() else self:uninstallRaw() end
    elseif a.set_paper then
        self.paper = a.set_paper
        self:set("handnote_paper", self.paper)
    elseif a.set_gap then
        self.gap = a.set_gap
        self:set("handnote_gap", self.gap)
    elseif a.clear then
        if HN.clear(self.page) then self.dirty = true end
    elseif a.send then
        -- 7.12: saves the open page and sends everything pending; the window stays
        self:savePage(true)
        if self.dirty then return self:afterFail() end
        self:rebuild(); self:refresh("ui")
        local r = self.plugin:sendHandnotes()
        -- 7.13: what came from Ink Away (the open page, or others)
        if type(r) == "table" and r.notes and #r.notes > 0 then
            self.ids = self:listIds()
            local at
            for i, id in ipairs(self.ids) do if id == self.id then at = i end end
            if at or #self.page.strokes == 0 then self:openPage(at or #self.ids); self:refresh("ui") end
        end
        return r
    elseif a.inkaway then
        self:savePage()
        local p = self.plugin
        local ia = p and p.inkAway and p:inkAway()
        UIManager:close(self)
        -- 7.7.1: its library directly
        if ia then UIManager:nextTick(function() pcall(ia.onInkAwayLibrary, ia) end) end
        return
    elseif a.undo then
        if HN.undo(self.page) then self.dirty = true end
    elseif a.redo then
        if HN.redo(self.page) then self.dirty = true end
    elseif a.open_page then
        local id = self.ids[a.open_page]
        if not self:leavePage() then return self:afterFail() end
        for k, v in ipairs(self.ids) do if v == id then a = { open_page = k } end end
        self:openPage(a.open_page)
        self:refresh("ui")
        return
    elseif a.duplicate then
        return self:duplicatePage()
    elseif a.export then
        self:savePage()
        local png = HN.path(self.dir, self.id, ".png")
        local has = self.index and not HN.empty(self.page)
        local done = has and UI.exportPNG(self.page, png)
        pcall(function()
            local msg = done and string.format(T("Imagem guardada: %s"), png)
                or has and T("Não deu para gravar a imagem.") or T("A página está vazia.")
            UIManager:show(require("ui/widget/infomessage"):new{ text = msg, timeout = 4 })
        end)
    elseif a.prev or a.next then
        if self:pageEnd(a) then return end
        local at = self.index
        if not self:leavePage() then return self:afterFail() end
        local n = #self.ids
        local i = self.index or (at and a.next and at - 1) or at or (n + 1)
        i = a.prev and i - 1 or i + 1
        if i < 1 or i > n then
            if at and not self.index then self:openPage(n > 0 and 1 or nil) else return end
        else
            self:openPage(i)
        end
        self:refresh("ui")
        return
    elseif a.new then
        local at = self.index
        if not self:leavePage() then return self:afterFail() end
        if at or not HN.empty(self.page) then self:openPage(nil) else self:rebuild() end
        self:refresh("ui")
        return
    elseif a.delete then
        return self:confirmDelete()
    elseif a.type_note then
        return self:typeNote()
    end
    -- size, sheet etc. settings leave the sheet open (to see the change)
    if reopen and self:keepOpen(a) then self:togglePanel(reopen) end
    self:rebuild()
    self:refresh("ui")
end

function NoteScreen:afterFail() self:rebuild(); self:refresh("ui") end -- the page stays (the ink is not lost)

function NoteScreen:keepOpen(a)
    for k in pairs(a) do if KEEP_OPEN[k] then return true end end
    return false
end

--- 7.9: a copy of this page, as a new page (from Ink Away: Duplicate).
function NoteScreen:duplicatePage()
    self:savePage()
    if HN.empty(self.page) then return end
    local copy = HN.deserialize(HN.serialize(HN.unfit(self.page)))
    local id = HN.newId(os.time(), self:taken())
    if not copy or not HN.save(self.dir, id, copy) then return end
    self.ids[#self.ids + 1] = id
    table.sort(self.ids)
    self.saved_any = true
    self:noteSync(id)
    for k, v in ipairs(self.ids) do if v == id then self:openPage(k) end end
    self:refresh("ui")
end

--- 7.23: "Write with the keyboard": the loose sheet becomes a note (or goes into the
--- single note that syncs) and the keyboard opens. 7.26: the note's one: edits its text.
function NoteScreen:typeNote()
    self:savePage()
    if self.dirty then return self:afterFail() end
    if self.note then return self:typeHere() end
    if not self.index then self:rebuild(); return self:refresh("ui") end
    local VN, Panels = require("repouso_vaultnotes"), require("repouso_panels")
    local plugin, sc = self.plugin, VN.scope(self.plugin)
    local rel, err = sc and sc.note, nil
    if sc and not rel then rel, err = VN.create(sc.dir, "") end
    local ok = rel
    if rel then ok, err = require("repouso_handtext").write(plugin, sc, rel, { self.id }) end
    if not ok then
        self:rebuild(); self:refresh("ui")
        UIManager:show(require("ui/widget/infomessage"):new{
            text = T("Não deu para criar a nota: ") .. tostring(err), timeout = 5 })
        return
    end
    self.note, self.saved_any = { sc = sc, rel = rel }, true
    self.ids = self:listIds()
    self.done = function()
        Panels.noteAppend(plugin, rel, function() Panels.showNote(plugin, rel) end)
    end
    return self:onClose()
end

function NoteScreen:confirmDelete()
    -- 7.26.1: a new, blank drawing: nothing to delete
    if self:isLoose() and not self.index and HN.empty(self.page) then return end
    require("repouso_popup").confirm({
        text = T("Apagar esta página?"),
        ok_text = T("Apagar"),
        ok_callback = function()
            local at = self.index
            self:dropPage()
            -- (loose: a new sheet, never another note's drawing)
            self:openPage(not self:isLoose() and #self.ids > 0 and math.min(at or #self.ids, #self.ids) or nil)
            self:refresh("full")
        end,
    })
end

function NoteScreen:onClose()
    self:endStroke()
    if not self:leavePage() and not self.leave_anyway then
        require("repouso_popup").confirm({
            text = T("Não deu para gravar a página (disco cheio?). Sair e perder o que mudou?"),
            ok_text = T("Sair"),
            ok_callback = function()
                self.leave_anyway = true
                self:onClose()
            end,
        })
        return true
    end
    self:uninstallRaw()
    self:noteSync() -- what was left to put in the note: once more
    if self.to_link then
        UIManager:show(require("ui/widget/infomessage"):new{
            text = T("Não deu para gravar na nota. O que você escreveu está na lista, como Nota à mão."), timeout = 5 })
    end
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    -- 7.23: back to the note, now with the drawing (and sync, if changed)
    local done, plugin, edited = self.done, self.plugin, self.note and self.saved_any
    if done or edited then
        self.done = nil
        UIManager:nextTick(function()
            if edited then pcall(require("repouso_panels").noteChanged, plugin) end
            if done then require("repouso_safe").call("voltar à nota", done) end
        end)
    end
    return true
end

function NoteScreen:onCloseWidget()
    self:uninstallRaw()
    -- 7.9.2: closed from outside (without Exit): the ink goes to disk anyway
    if self.dirty and not self.leave_anyway then pcall(function() self:endStroke(); self:savePage(true) end) end
    self:stopTimers()
    pcall(self.exportPending, self)
    self:panDone()
    self:dropStrip()
    self:dropText()
    if self.frame then self.frame:free(); self.frame = nil end
    -- 7.9: the page appears in the reading area of the Notes page, right on return
    if self.saved_any then
        local show = self.index and self.id or self.last_saved
        local nt = self.note
        if nt then
            pcall(function()
                local VN = require("repouso_vaultnotes")
                local sc = VN.scope(self.plugin)
                if sc and sc.dir == nt.sc.dir then VN.setView(nt.rel) end
            end)
        end
        for _, id in ipairs(not nt and self.ids or {}) do
            if id == show then pcall(function() require("repouso_vaultnotes").setView("hand:" .. show) end) end
        end
        -- 7.7: the sleep screen already finds the new page (awake, right after);
        -- 7.10: and the panel, which shows it, only redraws with it ready
        local pl = self.plugin
        UIManager:nextTick(function()
            if pl and pl.prepareLockHandnote then pcall(pl.prepareLockHandnote, pl, true) end
            if pl and pl.refreshPanel then pcall(pl.refreshPanel, pl) end
        end)
    end
end

function NoteScreen:stopTimers()
    for _, cb in ipairs({ "_hold_cb", "_settle_cb", "_save_cb", "_pan_cb" }) do
        if self[cb] then UIManager:unschedule(self[cb]) end
    end
end

-- before sleeping, the page goes to disk (and nothing paints under the lock)
function NoteScreen:onSuspend()
    pcall(function() self:endStroke(); self:savePage(true) end)
    self:stopTimers()
end

--- Opens the notebook on the last page (or a new one, if none). 7.23: `opts`:
--- note = { sc, rel } (that note's sheets), id (the sheet) and done (on close).
function UI.open(plugin, opts)
    opts = type(opts) == "table" and opts or {}
    -- 7.13: first, what changed in the Ink Away notebook
    pcall(function() plugin.HandnoteLock.pullInk(plugin) end)
    local scr = NoteScreen:new{ plugin = plugin, note = opts.note, start_id = opts.id, done = opts.done }
    UIManager:show(scr, "full")
    return scr
end

return UI
