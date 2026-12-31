--[[--
Interactive panel (device awake, e.g. on a stand while charging).

* clock updated at every minute change ("ui" refresh, no flash)
* full refresh (with flash) every N minutes to clear e-ink ghosting
* optionally prevents auto suspend (always / only while charging)
* tap on a book: opens the book · calendar or weather: opens the window
* tap elsewhere: closes · long tap: updates calendars, weather and suggestions
* every 30 min tries to update weather/calendars (only with Wi-Fi already connected)
* battery saving (always, or unplugged with low battery): clock every
  5 minutes, full refresh at most every hour, no background
  network and "keep always awake" only when plugged in
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local DashboardScreen = InputContainer:extend{
    name = "repouso_screen",
    covers_fullscreen = true,
    -- NOT modal: KOReader puts ordinary windows (keyboard + text box,
    -- "turn on Wi-Fi?", menus) below modal ones; with a modal screen they
    -- were hidden behind it and the device seemed frozen
    modal = false,
    plugin = nil, -- plugin instance (main.lua)
    mode = "standby", -- "screensaver" in the preview
    static = false,   -- true: don't update the clock (preview)
    page = "today",   -- panel page: today | week | tasks | reading
}

function DashboardScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapClose = { GestureRange:new{ ges = "tap", range = self.dimen } },
            HoldRefresh = { GestureRange:new{ ges = "hold", range = self.dimen } },
            SwipePage = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.tabs = { data = {}, page = 1 } -- 7.34: what Recipes and Games read, and the page of their list
    self.ticks = 0
    self._paused_autosuspend = false
    self._tick = function() self:onTick() end
    self:render()
end

--- The tabs in use, in order. `real`: without the desk clock, which is not a page.
function DashboardScreen:pages(real)
    local all = require("repouso_view").pagesIn(self.plugin:getSetting("page_order"), self.plugin:getSetting("page_extra"))
    if not real then return all end
    local out = {}
    for _, p in ipairs(all) do if p ~= "stand" then out[#out + 1] = p end end
    return out
end

function DashboardScreen:render()
    -- 7.34: a tab that was turned off (or that this version does not have): Today
    if self:pagesOn() and self.page ~= "today" then
        local there = false
        for _, p in ipairs(self:pages(true)) do there = there or p == self.page end
        if not there then self.page = "today" end
    end
    self._built = true
    self:dropFrame()
    -- stores the signature and where the marked bands were in the previous build
    local old = self[1]
    self._prev_sig = old and old.repouso_sig or nil
    local prev = {}
    for id, m in pairs(old and old.repouso_marks or {}) do
        if m.rect then prev[id] = { rect = m.rect, text = m.mark_text } end
    end
    self._prev_marks = prev
    -- blocks that didn't change (the books) are reused from one minute to the next
    local DashboardView = require("repouso_view")
    local cache
    if not self.static then
        self._sections = self._sections or {}
        cache = self._sections
        DashboardView.beginCache(cache)
    end
    if self[1] then
        self[1]:free()
        self[1] = nil
    end
    local ok, view = pcall(self.plugin.buildView, self.plugin, self.mode, { section_cache = cache, page = self.page, tabs = self.tabs })
    if cache then pcall(DashboardView.sweepCache, cache, not ok) end
    if not ok and self.static then error(view) end
    if not ok then
        logger.warn("Repouso: erro ao montar a tela:", view)
        local TextWidget = require("ui/widget/textwidget")
        local CenterContainer = require("ui/widget/container/centercontainer")
        view = CenterContainer:new{
            dimen = self.dimen:copy(),
            TextWidget:new{ text = os.date("%H:%M"), face = require("ui/font"):getFace("cfont", 60) },
        }
    end
    self[1] = view
end

--- Is battery saving on now? (stored in self.saver)
function DashboardScreen:saverOn()
    local ok, on = pcall(function() return self.plugin.batterySaverOn and self.plugin:batterySaverOn() end)
    self.saver = (ok and on) and true or false
    return self.saver
end

DashboardScreen.SAVER_STEP = 5 -- minutes between redraws with saving on

--- Next minute change (or 5 minutes, with saving on).
function DashboardScreen:scheduleTick()
    UIManager:unschedule(self._tick)
    local t = os.date("*t")
    -- 7.1: the chosen interval (1, 5 or 15 min); with saving, at least 5
    local ok, user = pcall(function() return tonumber(self.plugin:getSetting("panel_clock_step")) end)
    user = ok and user and user >= 1 and math.floor(user) or 1
    local step = self:saverOn() and math.max(DashboardScreen.SAVER_STEP, user) or user
    self._step = step
    self.next_wait = (step - t.min % step) * 60 - t.sec + 0.2
    UIManager:scheduleIn(self.next_wait, self._tick)
end

--- Panel counters (diagnostics and tests): builds and e-ink refreshes.
function DashboardScreen:count(kind)
    self.counts = self.counts or { renders = 0, full = 0, ui = 0, partial = 0, skipped = 0, net = 0 }
    self.counts[kind] = (self.counts[kind] or 0) + 1
    local ok, main = pcall(function() return self.plugin and self.plugin.diag end)
    if ok and type(main) == "table" then main.panel_counts = self.counts end
end

-- passed a multiple of n minutes between a and b?
local function crossed(a, b, n)
    return n > 0 and math.floor(b / n) > math.floor(a / n)
end

function DashboardScreen:updateKeepAwake()
    local mode = self.plugin:getSetting("keep_awake")
    local want = false
    if mode == "always" then
        want = true
    elseif mode == "charging" then
        local ok, charging = pcall(function() return Device:getPowerDevice():isCharging() end)
        want = ok and charging or false
    end
    -- battery saving: "always awake" applies only when plugged in
    if want and mode == "always" and self.saver then
        local ok, charging = pcall(function() return Device:getPowerDevice():isCharging() end)
        want = ok and charging or false
    end
    if want ~= self._paused_autosuspend then
        local PluginShare = require("pluginshare")
        PluginShare.pause_auto_suspend = want
        self._paused_autosuspend = want
    end
    -- 6.0.3: on the Kindle, pause_auto_suspend is not enough: the system itself
    -- (powerd) locks on its own if KOReader stops postponing its deadline, and
    -- KOReader only postpones while there was a touch more recently than
    -- "suspend after" (15 min). The touch notice KOReader itself
    -- uses (event_hook "InputEvent") restarts that count, every minute
    -- (every 5 with battery saving), only with the panel in front
    -- 7.0.2: only with the panel really in front (a window forgotten on top
    -- does not keep the Kindle awake)
    if want and not self.static and not self:isCovered() then
        local ok = pcall(function() UIManager.event_hook:execute("InputEvent") end)
        if ok then self.keepalive_pings = (self.keepalive_pings or 0) + 1 end
    end
end

function DashboardScreen:onShow()
    if self.static then
        UIManager:setDirty(self, "full")
        return true
    end
    DashboardScreen.active = self
    self:scheduleTick()
    self:updateKeepAwake()
    if self.mode == "standby" and self.plugin and self.plugin.panelBattery then
        pcall(self.plugin.panelBattery, self.plugin, "open")
    end
    -- 7.24: opened over a book, with old data: update silently,
    -- with the screen already drawn
    if self.mode == "standby" and self.plugin and self.plugin.refreshOnOpen then
        self._net_fn = function()
            self._net_fn = nil
            self.plugin.whenIdle(function() self.plugin:refreshOnOpen(function(fresh) self:onNewData(fresh) end) end)
        end
        UIManager:scheduleIn(4, self._net_fn)
    end
    UIManager:setDirty(self, "full")
    return true
end

--- Is there a window (weather, calendar, menu) on top of the panel?
function DashboardScreen:isCovered()
    local ok, top = pcall(function() return UIManager:getTopmostVisibleWidget() end)
    return ok and top ~= nil and top ~= self
end

function DashboardScreen:onTick()
    self.ticks = self.ticks + 1
    local prev = self.minutes or 0
    self.minutes = prev + (self._step or 1)
    local saver = self.saver
    -- 7.0.2 (battery): covered by a window (from Repouso, SimpleUI,
    -- KOReader), the panel does not rebuild the screen every minute for nothing: it marks and
    -- rebuilds when the Repouso window closes (or the following minute)
    local covered = self:isCovered()
    if covered then
        self._render_stale = true
        self:count("covered")
    else
        self._render_stale = nil
        self:render()
        self:count("renders")
    end
    -- 7.29: idle, 15 min (60 when saving) count as one page for KOReader, which
    -- cleans the screen on its turn (the "E-ink" rate). 7.34.2: with nothing to draw,
    -- that page waits for the next change
    self._turn_due = self._turn_due or crossed(prev, self.minutes, saver and 60 or 15)
    local mode = self._turn_due and "partial" or "ui"
    -- the automatic theme switched (sunset, time): full redraw
    local dark = self.plugin:isDarkRender()
    if self._dark ~= nil and dark ~= self._dark then mode = "full" end
    self._dark = dark
    local same, rect
    if not covered then
        -- the hour moved and the rest is the same: the band is known, no need to compare
        rect = self:clockOnlyRect(mode)
        local now, was = (self[1] and self[1].repouso_marks or {}).clock, (self._prev_marks or {}).clock
        local moved = now and was and now.mark_text ~= was.text
        if not rect and mode ~= "full" and not self._stale_outside and (mode == "ui" or not moved) then
            same, rect = self:changedRows()
            if mode ~= "ui" or not self.plugin:getSetting("partial_clock") then rect = nil end
        end
    end
    if covered then
        -- refreshing e-ink now would only flash the open window and drain battery
        self.skipped_refreshes = (self.skipped_refreshes or 0) + 1
        self._stale_outside = true
        self:count("skipped")
    elseif same then
        -- 7.34.2 (battery): not one pixel changed: the e-ink rests
        self:count("same")
    elseif self._stale_outside and mode == "ui" then
        -- after a window: refresh the whole screen once, without flashing
        self._stale_outside = nil
        UIManager:setDirty(self, "ui")
        self:count("ui")
    elseif rect then
        -- only the digits changed: refresh only the clock band (less e-ink, less battery)
        UIManager:setDirty(self, function() return "ui", rect end)
        self:count("partial")
    else
        self._stale_outside, self._turn_due = nil, nil
        UIManager:setDirty(self, mode)
        self:count(mode == "partial" and "turns" or mode)
    end
    self:scheduleTick() -- before updateKeepAwake: check saving now
    self:updateKeepAwake()
    -- every 10 min, check memory (old devices with little RAM)
    if crossed(prev, self.minutes, 10) and self.plugin.relieveMemory then pcall(self.plugin.relieveMemory) end
    -- every 30 min, update weather/calendars if Wi-Fi is connected
    -- (not with saving on: the network is left for the long tap or the lock)
    if crossed(prev, self.minutes, 30) and not saver then
        self:count("net")
        self.plugin.whenIdle(function() self.plugin:autoRefresh(function(fresh) self:onNewData(fresh) end) end)
    end
end

--- The background update finished. With nothing new, the screen stays as is.
function DashboardScreen:onNewData(fresh)
    if fresh == false then return end
    if self.plugin.standby_screen ~= self then return end -- already closed
    -- 7.7.1: covered (the notebook open, for example): redraw on return
    if self:isCovered() then self._render_stale = true return end
    pcall(function() require("repouso_tabs").reread(self) end)
    self:render()
    local same, rect = self:changedRows()
    if same then return self:count("same") end
    UIManager:setDirty(self, function() return "ui", rect end)
end

--- 7.34.2: the frame painted ahead by changedRows, no longer needed.
function DashboardScreen:dropFrame()
    local f = self._frame
    self._frame = nil
    if f then pcall(f.free, f) end
end

--- 7.34.2 (battery): paints the view just built on a copy of the screen and compares.
--- Returns true (not one pixel changed; the tap areas are already in place), or false
--- and the band that changed (nil: whole screen); nil if it can't compare. The frame
--- is kept for paintTo, so nothing is drawn twice.
function DashboardScreen:changedRows()
    local ok, same, rect = pcall(function()
        local ffi = require("ffi")
        local bb = Device.screen.bb
        if not (bb and bb.data and bb.stride) then return nil end
        pcall(ffi.cdef, "int memcmp(const void *, const void *, size_t);")
        local w, h, stride = tonumber(bb.w), tonumber(bb.h), tonumber(bb.stride)
        local frame = require("ffi/blitbuffer").new(w, h, bb:getType(), nil, stride)
        self:dropFrame()
        self._frame = frame
        ffi.copy(frame.data, bb.data, stride * h)
        frame:setRotation(bb:getRotation())
        frame:setInverse(bb:getInverse())
        InputContainer.paintTo(self, frame, 0, 0)
        local a, b = ffi.cast("const uint8_t *", bb.data), ffi.cast("const uint8_t *", frame.data)
        local bytes = math.floor(w * bb:getBpp() / 8)
        local function differs(y) return ffi.C.memcmp(a + y * stride, b + y * stride, bytes) ~= 0 end
        local top, bottom = 0, h - 1
        while top < h and not differs(top) do top = top + 1 end
        if top == h then return true end
        if bb:getRotation() ~= 0 then return false end -- rows are not rows on a turned screen
        while not differs(bottom) do bottom = bottom - 1 end
        top, bottom = math.max(0, top - 4), math.min(h, bottom + 5) -- the letters' gray edge
        return false, Geom:new{ x = 0, y = top, w = w, h = bottom - top }
    end)
    if not ok then self:dropFrame() return nil end
    if same then self:dropFrame() self._built = nil end
    return same, rect
end

--- Band to refresh when only the clock (and maybe the reminder or today's
--- summary) changed: join the bands that changed. Otherwise nil (whole screen).
function DashboardScreen:clockOnlyRect(mode)
    if mode ~= "ui" or not self.plugin:getSetting("partial_clock") then return nil end
    local view, prev = self[1], self._prev_marks
    if not (view and prev and prev.clock and view.repouso_sig and view.repouso_sig == self._prev_sig) then
        return nil
    end
    local top, bottom
    for id, m in pairs(view.repouso_marks or {}) do
        local p = prev[id]
        if not p then return nil end -- new band: whole screen
        if id == "clock" or p.text ~= m.mark_text then
            top = math.min(top or p.rect.y, p.rect.y)
            bottom = math.max(bottom or 0, p.rect.y + p.rect.h)
        end
    end
    if not top then return nil end
    -- the full screen width: "9:59" and "10:00" have different widths
    return Geom:new{ x = 0, y = top, w = self.dimen.w, h = bottom - top }
end

-- Tappable area (book / calendar / weather) under the point, if any.
function DashboardScreen:hitAt(pos)
    local view = self[1]
    return self.plugin.hitAt(view and view.repouso_hits, pos)
end

--- The panel, with tabs? (the preview and the sleep screen don't have them)
function DashboardScreen:pagesOn()
    return not self.static and self.mode == "standby"
end

-- how much of the screen covers, photos and drawings (not icons) take up, 0 to 1
local function imageShare(w)
    local area = 0
    local function add(x)
        if type(x) ~= "table" then return end
        if x.image then
            local ok, z = pcall(x.getSize, x)
            if ok and z then area = area + z.w * z.h end
        end
        for _, y in ipairs(x) do add(y) end
    end
    add(w)
    return area / (Device.screen:getWidth() * Device.screen:getHeight())
end

--- 7.29: cleanup on tab change is KOReader's "E-ink" one: it counts the
--- "partial" ones and flashes on its turn (never, every page, every N; night mode rate; "per
--- chapter" doesn't count here). Flash now if the theme changed or, with its setting for pages with
--- images on, when entering or leaving one (same measure as readerview.lua).
function DashboardScreen:turnMode(before, after, dark)
    if self._dark ~= nil and dark ~= self._dark then return "full" end
    local big = after >= 0.075 or math.abs(after - before) >= 0.075
    return big and G_reader_settings:nilOrTrue("refresh_on_pages_with_images") and "full" or "partial"
end

--- Go to another page ("week", "tasks"...) or move +1/-1.
function DashboardScreen:goPage(target)
    local pages = self:pages(type(target) == "number")
    local idx = 1
    for i, p in ipairs(pages) do if p == self.page then idx = i end end
    if type(target) == "number" then
        idx = (idx - 1 + target) % #pages + 1
    else
        for i, p in ipairs(pages) do if p == target then idx = i end end
    end
    if pages[idx] == self.page then return end
    if pages[idx] == "stand" then return self.plugin:openStand() end -- 7.34: over the page; closing it, the page is there
    local before = imageShare(self[1])
    self.page, self.tabs.page = pages[idx], 1
    -- log marks: "montando" is written right away (if the page crashes KOReader, the report
    -- shows which); 7.28: "montada" and "pintada" wait for the next write
    local okl, Log = pcall(require, "repouso_log")
    Log = okl and Log or nil
    if Log then pcall(Log.info, "página " .. self.page .. ": montando") end
    self:render()
    if Log then pcall(Log.later, "página " .. self.page .. ": montada") end
    self._paint_note = self.page
    local dark = self.plugin:isDarkRender()
    UIManager:setDirty(self, self:turnMode(before, imageShare(self[1]), dark))
    self._dark = dark
end

--- 7.34: painted without having been built again: a window that covered it closed.
--- What Recipes and Games show may have changed there (a game opened, a new recipe).
function DashboardScreen:returned()
    if self:isCovered() then return end
    if not require("repouso_tabs").reread(self) then return end
    self._render_stale = nil
    self:render()
    UIManager:setDirty(nil, "ui") -- in the refresh that is about to go out
end

function DashboardScreen:paintTo(bb, x, y)
    if not self._built and self:pagesOn() then pcall(self.returned, self) end
    self._built = nil
    local f = self._frame
    if f then
        self._frame = nil
        local done = pcall(bb.blitFrom, bb, f, x, y, 0, 0, self.dimen.w, self.dimen.h)
        pcall(f.free, f)
        if done then return self:painted() end
    end
    -- a drawing error (outside any KOReader pcall) would close
    -- KOReader: instead the message appears and the error goes to the log
    local ok, err = pcall(InputContainer.paintTo, self, bb, x, y)
    if not ok then
        self:paintError(bb, x or 0, y or 0, err)
        return
    end
    self:painted()
end

--- The log notes of a finished painting.
function DashboardScreen:painted()
    if not self._painted_once then
        self._painted_once = true
        pcall(function() require("repouso_log").info("painel: pintado") end)
    end
    if self._paint_note then
        local page = self._paint_note
        self._paint_note = nil
        pcall(function() require("repouso_log").later("página " .. page .. ": pintada") end)
    end
end

--- Error screen in place of the panel (text only; tap closes).
function DashboardScreen:paintError(bb, x, y, err)
    local msg = "painel: erro ao desenhar: " .. tostring(err)
    if self._paint_error ~= msg then
        self._paint_error = msg
        pcall(function() require("repouso_log").err(msg) end)
        pcall(function() logger.warn("Repouso:", msg) end)
        pcall(function()
            local main = package.loaded["repouso_main"]
            if type(main) == "table" and main.diag then main.diag.last_error = msg end
        end)
    end
    pcall(function()
        local Blitbuffer = require("ffi/blitbuffer")
        bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
        local TextBoxWidget = require("ui/widget/textboxwidget")
        local Font = require("ui/font")
        local tb = TextBoxWidget:new{
            text = require("repouso_i18n").T("Repouso: o painel não pôde ser desenhado. Toque para fechar.") .. "\n\n" .. tostring(err),
            face = Font:getFace("cfont", 18), width = math.floor(self.dimen.w * 0.86), alignment = "center",
        }
        local sz = tb:getSize()
        tb:paintTo(bb, x + math.floor((self.dimen.w - sz.w) / 2), y + math.floor((self.dimen.h - sz.h) / 2))
        tb:free()
    end)
end

--- 7.3.5: with a Repouso window open on top, the panel receives no
--- gestures at all (the swipe to change the window's page changed the panel's).
function DashboardScreen:onGesture(ev)
    local P = package.loaded["repouso_popup"]
    if type(P) == "table" and P.anyOpen and P.anyOpen() then return true end
    return InputContainer.onGesture(self, ev)
end

function DashboardScreen:onSwipePage(_, ges)
    if not self:pagesOn() or not ges then return false end
    if ges.direction == "west" then self:goPage(1); return true end
    if ges.direction == "east" then self:goPage(-1); return true end
    return false -- up/down: KOReader carries on with its own gestures
end

--- 6.6.1: seconds since a Repouso window closed over the panel
--- (nil: none) and how it closed.
function DashboardScreen:sincePopup()
    local Popup = package.loaded["repouso_popup"]
    if type(Popup) ~= "table" or not Popup.sinceClosed then return nil end
    return Popup.sinceClosed()
end

--- 7.2: the Notes page buttons are buttons: they work even with
--- area taps turned off (before, "Abrir", "+ Anotar", "Cofre" and
--- "Sincronizar" didn't respond with "Toques na tela" off).
local ALWAYS = { "note", "note_pick", "note_page", "note_edit", "note_add", "note_pin", "note_new", "note_daily", "note_task",
    "vault_browse", "vault_sync", "vault_remote", "note_hold", "setup", "notes_sort", "week_day", "notes_space",
    "handnote", "note_draw", "new_task", "news_digest", "news_refresh", "news",
    "recipe", "recipes_sort", "recipes_sync", "recipes_receive", "game", "games_choose", "games_store", "tab_page" }
function DashboardScreen.alwaysTap(hit)
    if type(hit) ~= "table" then return false end
    for _, k in ipairs(ALWAYS) do if hit[k] then return true end end
    return false
end

function DashboardScreen:onTapClose(_, ges)
    local hit = not self.static and self:hitAt(ges and ges.pos) or nil
    -- tabs, Close and the notes reading area work even with
    -- area taps turned off
    local action = hit and (self.plugin:getSetting("tap_actions") or hit.page or hit.close_panel or hit.panel_settings
        or hit.panel_more or DashboardScreen.alwaysTap(hit))
        and hit or nil
    -- 6.6.1: the repeated tap of someone who closed a window neither closes the panel
    -- nor opens another window (see Popup.GUARD_CLOSE)
    local since = self:sincePopup()
    if since and not self.static then
        local Popup = package.loaded["repouso_popup"]
        if since < (action and Popup.GUARD_ACTION or Popup.GUARD_CLOSE) then
            self.plugin.diag.last_tap =
                string.format("painel: toque ignorado (%.1f s depois de fechar uma janela)", since)
            return true
        end
    end
    self.plugin.diag.last_tap = action and "painel: área tocada" or "painel: fora das áreas"
    if action and action.page then
        self:goPage(action.page)
        return true
    end
    -- 7.24: on Today, the calendar and the tasks line go to their tab (without tabs, the window)
    if action and self.page == "today" and self:pagesOn() and (action.week or action.tasks) then
        self:goPage(action.week and "week" or "tasks")
        return true
    end
    -- 6.6.6: Repouso's settings over the panel (without going to the menu)
    if action and action.panel_settings then
        self.plugin:showPanelSettings(self)
        return true
    end
    if action and action.panel_more then -- 7.6.4
        self.plugin:showPanelMore(self)
        return true
    end
    if action and action.close_panel then
        self._close_reason = "botão Fechar"
        UIManager:close(self)
        return true
    end
    -- 6.6.2: with tabs (and Close in them), a tap outside the areas does not
    -- close the panel, unless you enable that in the menu
    if not action and self:pagesOn() and self.plugin:getSetting("panel_tap_close") ~= true then
        self.plugin.diag.last_tap = "painel: fora das áreas (não fecha; use Fechar)"
        return true
    end
    if action and action.open then
        -- open the book right away: without redrawing the whole library with a flash
        -- first (the reader draws its screen next)
        local plugin = self.plugin
        plugin.markBusy(20)
        self:handOff("abrindo um livro")
        plugin:runAction(action)
        return true
    elseif action then
        self.plugin:runAction(action) -- popup over the panel
        return true
    end
    self._close_reason = "toque fora das áreas"
    if since and since < 10 then
        local _, how = self:sincePopup()
        self._close_reason =
            string.format("toque fora das áreas, %.1f s depois de fechar uma janela (%s)", since, tostring(how))
    end
    UIManager:close(self)
    return true
end

function DashboardScreen:onClose()
    self._close_reason = self._close_reason or "botão voltar"
    UIManager:close(self)
    return true
end

--[[ 6.6: the panel gets out of the way for another screen (the reader, a book,
     Page Scrubber, X-Ray). Tells SimpleUI the close is on purpose
     (the same mark it uses on its own screens): without it, SimpleUI's
     home screen came back over what the panel had just opened.
     Without SimpleUI the mark does nothing. ]]
function DashboardScreen:handOff(reason)
    self._close_reason = reason or "abrindo outra tela"
    self._skip_full_refresh = true
    self._navbar_closing_intentionally = true
    UIManager:close(self)
end

function DashboardScreen:onHoldRefresh(_, ges)
    -- long tap on a book: details (open, don't suggest today / ever)
    local action = (not self.static) and self:hitAt(ges and ges.pos) or nil
    -- long tap on the clock or date: light ↔ dark
    if action and action.month and self.plugin.toggleTheme then
        local dark = self.plugin:toggleTheme()
        self:render()
        UIManager:setDirty(self, "full")
        local okI, I18n = pcall(require, "repouso_i18n")
        local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
        UIManager:show(require("ui/widget/infomessage"):new{
            -- 7.3: the path comes from the path table (repouso_menu.lua)
            text = string.format(
                dark and T("Tema escuro (o automático volta em %s).") or T("Tema claro (o automático volta em %s)."),
                self.plugin and self.plugin.menuPath and self.plugin.menuPath("theme") or "Repouso › Avançado › Tela e letra › Tema"
            ),
            timeout = 9,
        })
        return true
    end
    -- 7.3 (Q7): long tap on the text of the notes reading area: edit
    if action and action.note_hold then
        self.plugin:runAction({ note_edit = action.note_hold })
        return true
    end
    if action and action.open then
        require("repouso_panels").showBook(self.plugin, action.open, action.current, function()
            if self.plugin.standby_screen == self then
                self:render()
                UIManager:setDirty(self, "ui")
            end
        end)
        return true
    end
    self.plugin:refreshAll(true, function()
        if self.plugin.standby_screen ~= self then return end -- closed while downloading
        self:render()
        UIManager:setDirty(self, "full")
    end)
    return true
end

--- 7.0.2: the Repouso window covering the panel closed: rebuild now what
--- stood still (the clock) and refresh e-ink without flashing.
function DashboardScreen:catchUp()
    if not self._render_stale or self.static or self:isCovered() then return end
    if self.plugin and self.plugin.standby_screen ~= self then return end
    self._render_stale = nil
    self:render()
    self:count("renders")
    self._stale_outside = nil
    UIManager:setDirty(self, "ui")
end

function DashboardScreen:onSuspend()
    UIManager:unschedule(self._tick)
end

function DashboardScreen:onResume()
    if self.static then return end
    -- the clock stood still during suspend: redraw now
    self:render()
    -- 7.34: under a game or a window, or opened while locked: the tab is read again when seen
    if self:isCovered() or not (self.tabs and self.tabs.data[self.page]) then self._built = nil end
    UIManager:setDirty(self, "full")
    self:scheduleTick()
end

function DashboardScreen:onCloseWidget()
    self:dropFrame()
    UIManager:unschedule(self._tick)
    if self._net_fn then UIManager:unschedule(self._net_fn); self._net_fn = nil end
    if DashboardScreen.active == self then DashboardScreen.active = nil end
    -- 6.6: why the panel closed (Diagnostics › log), to find who took it off the front
    pcall(
        function()
            require("repouso_log").info(
                "painel: fechado (" .. tostring(self._close_reason or "por outra tela") .. ")"
            )
        end
    )
    if self.mode == "standby" and not self.static and self.plugin and self.plugin.panelBattery then
        pcall(self.plugin.panelBattery, self.plugin, "close")
    end
    if self._paused_autosuspend then
        require("pluginshare").pause_auto_suspend = false
        self._paused_autosuspend = false
    end
    if self.plugin and self.plugin.standby_screen == self then self.plugin.standby_screen = nil end
    if not self._skip_full_refresh then UIManager:setDirty(nil, "full") end
    -- free the last build (covers and texts) right on close
    if self[1] and self[1].free then pcall(self[1].free, self[1]) end
    self.tabs = { data = {}, page = 1 }
    if self._sections then pcall(require("repouso_view").sweepCache, self._sections, true) end
    local HNotes = self.mode == "standby" and not self.static and package.loaded["repouso_handnote_notes"]
    if HNotes then pcall(HNotes.release) end -- the image of the handwritten note on the Notes page
    local HT = self.mode == "standby" and not self.static and package.loaded["repouso_handtext"]
    if HT then HT.release() end -- 7.23: and the drawings inside notes
    -- 7.12.1: Bookshelf cards (if any was drawn) show what changed
    local C = self.mode == "standby" and not self.static and package.loaded["repouso_cards"]
    if C then UIManager:nextTick(function() pcall(C.poke, self.plugin) end) end
end

-- 7.0.2: a Repouso window closed: the open panel brings the clock up to date
-- (on the next cycle, once the window is off the stack)
do
    local okp, Popup = pcall(require, "repouso_popup")
    if okp and type(Popup) == "table" then
        Popup.after_close = function()
            local s = DashboardScreen.active
            if s and s._render_stale then
                UIManager:nextTick(function() pcall(s.catchUp, s) end)
            end
        end
    end
end

-- errors in taps and clock don't close KOReader
local Safe = require("repouso_safe")
Safe.methods(DashboardScreen, { "onTapClose", "onHoldRefresh", "onSwipePage" }, "painel: ")
local tick = DashboardScreen.onTick
DashboardScreen.onTick = function(self)
    local ok, err = pcall(tick, self)
    if not ok then
        require("logger").warn("Repouso: relógio:", err)
        pcall(self.scheduleTick, self) -- the clock keeps going
    end
end

return DashboardScreen
