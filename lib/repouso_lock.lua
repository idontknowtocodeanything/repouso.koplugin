--[[--
Sleep screen (Kindle locked): interception of KOReader's screensaver,
building with error protection, safe mode, emergency screen,
timing and diagnostics. Kept out of main.lua so that
the lock path is small and easy to review.
]]
local Blitbuffer = require("ffi/blitbuffer")
local CalendarStore = require("repouso_calendarstore")
local DashboardView = require("repouso_view")
local Device = require("device")
local InfoMessage = require("ui/widget/infomessage")
local Log = require("repouso_log")
local Safe = require("repouso_safe")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

return function(Dashboard)

---------------------------------------------------------------------------
-- Suspend markers: each stage of the sleep screen records where it is.
-- If the device restarts midway, the next suspend sees the incomplete
-- stage and uses safe mode (no icons and no covers).
---------------------------------------------------------------------------
function Dashboard:stepFile()
    return CalendarStore.cacheDir(self:icsDir()) .. "/suspensao.txt"
end

--- 7.3: writes only when the stage changes ("montando" and "ok": 2 writes per
--- lock; it used to be 3, with "exibindo").
function Dashboard:markStep(step)
    if step == Dashboard._step_written then return end
    pcall(function()
        -- the folders only need to be created once per session
        if not Dashboard._step_dir_ok then
            CalendarStore.ensureDir(self:icsDir())
            lfs.mkdir(CalendarStore.cacheDir(self:icsDir()))
            Dashboard._step_dir_ok = true
        end
        local f = io.open(self:stepFile(), "w")
        if f then f:write(step); f:close(); Dashboard._step_written = step end
    end)
end

--[==[ 7.3: a single place for the lock time: the footer says "Bloqueado às
     21:47 · aperte o botão de ligar para voltar" (with the Time on the sleep
     screen set to "bloqueado às"). No time ("none") or with the big clock
     ("clock", which already is the time): "Bloqueado · …". The how-to-return text comes
     from main.lua (formerly Dashboard.unlockHint). ]==]
do
    local baseHint = Dashboard.unlockHint
    if type(baseHint) == "function" and not Dashboard._unlock_hint_base then
        Dashboard._unlock_hint_base = baseHint
        function Dashboard.unlockHint(now, clock)
            local s = baseHint()
            if not now or (clock ~= nil and clock ~= "lock") then return s end
            local rest = type(s) == "string" and s:match("^.- · (.*)$")
            if not rest then return s end
            return string.format(T("Bloqueado às %s"), os.date("%H:%M", now)) .. " · " .. rest
        end
    end
end

--- Stage where the last suspend stopped, if it did not finish ("ok").
function Dashboard:unfinishedStep()
    local f = io.open(self:stepFile(), "r")
    if not f then return nil end
    local step = f:read("*l")
    f:close()
    if step and step ~= "" and step ~= "ok" then return step end
    return nil
end

-- Millisecond clock to time the lock (real time, not CPU time).
local okSocket, socket = pcall(require, "socket")
local gettime = okSocket and type(socket) == "table" and socket.gettime or nil
local function nowMs()
    if gettime then return gettime() * 1000 end
    return os.clock() * 1000
end
Dashboard.nowMs = nowMs

--[[--
Paints the screen only once into an off-screen image. An error shows up here,
before anything is shown; and the ready image is what goes to the screen,
instead of painting it all again (the screen used to be drawn twice).
]]
function Dashboard.prepaint(view, bg)
    local Screen = Device.screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    local bb = Blitbuffer.new(w, h, Screen.bb and Screen.bb:getType() or nil)
    local ok, err = pcall(function()
        bb:fill(bg or Blitbuffer.COLOR_WHITE)
        view:paintTo(bb, 0, 0)
    end)
    if not ok then bb:free(); error(err, 0) end
    local Widget = require("ui/widget/widget")
    local Geom = require("ui/geometry")
    local pw = Widget:new{ dimen = Geom:new{ x = 0, y = 0, w = w, h = h }, bb = bb,
        repouso_hits = view.repouso_hits }
    function pw:getSize() return self.dimen end
    function pw:paintTo(target, x, y)
        if not self.bb then return end
        self.dimen.x, self.dimen.y = x, y
        target:blitFrom(self.bb, x, y, 0, 0, self.dimen.w, self.dimen.h)
    end
    function pw:free()
        if self.bb then self.bb:free(); self.bb = nil end
    end
    pw.onCloseWidget = pw.free
    return pw
end

--- 6.0: the lock only uses what is in memory (Safe.locking). What
--- had to be read on the spot is noted for Diagnostics.
function Dashboard:showAsScreensaver(ss)
    Safe.locking, Safe.lock_misses = true, nil
    local ok, err = pcall(self._showAsScreensaver, self, ss)
    Safe.locking = false
    Dashboard.diag.lock_misses, Dashboard.diag.lock_at = Safe.lock_misses, os.time()
    Safe.lock_misses = nil
    if not ok then error(err, 0) end
end

function Dashboard:_showAsScreensaver(ss)
    local ScreenSaverWidget = require("ui/widget/screensaverwidget")
    local t0 = nowMs()
    -- like KOReader: the sleep screen is in portrait. If reading in landscape,
    -- rotate before building; ScreenSaverWidget restores the rotation on close.
    pcall(function()
        local Screen = Device.screen
        local rot = Screen:getRotationMode()
        if rot and rot % 2 == 1 and Screen.DEVICE_ROTATED_UPRIGHT then
            Device.orig_rotation_mode = rot
            Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
        else
            Device.orig_rotation_mode = nil
        end
    end)
    -- low memory (large book open): release what we can before building
    pcall(Dashboard.relieveMemory)
    -- 5.4: open book and tight memory: this lock goes without covers
    Dashboard.tight_memory = nil
    -- 5.4.2: open book: light lock. Without opening the statistics database
    -- (KOReader and other plugins write to it on lock) and without decoding
    -- covers: only what was prepared while the device was awake.
    local reading = self:isReading(true)
    Dashboard.lock_light = reading or nil
    Dashboard.diag.lock_light = Dashboard.lock_light
    if reading then
        local okm, tight, mb = pcall(Dashboard.memoryTight)
        if okm and tight then
            Dashboard.tight_memory = true
            Dashboard.diag.tight_memory = mb
            Log.info(string.format("bloqueio com livro aberto e %s MB livres: só capas já preparadas", tostring(mb)))
        end
    end
    local timing = {}
    Dashboard.diag.timing, Dashboard.diag.timing_ms = nil, nil
    local function lap(name)
        local t = nowMs()
        table.insert(timing, { name, t - (timing.last or t0) })
        timing.last = t
    end
    local unfinished = self:unfinishedStep()
    if unfinished then
        -- stays on until turned off in the menu
        -- 7.3: waits for wake-up to write (no disk access before sleeping)
        self:setSoft("safe_screensaver", unfinished)
        logger.warn("Repouso: a última suspensão parou em", unfinished, "- usando modo seguro")
        Log.warn("a última suspensão parou em \"" .. tostring(unfinished) .. "\": modo seguro ligado")
    end
    unfinished = self:getSetting("safe_screensaver")
    Dashboard.diag.safe_mode = unfinished or nil
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local function simpleView()
        -- 7.26.1: in Automatic, the second attempt is Day, not the layout that failed
        self._auto_key = self:lockBaseMode()
        Dashboard.diag.auto_lock, Dashboard.diag.auto_why = self._auto_key, "versão simples: a tela escolhida falhou ou modo seguro"
        Dashboard.diag.auto_at = os.time()
        local okc, ctx = pcall(self.buildContext, self, "screensaver")
        self._auto_key = nil
        if not okc then error(ctx, 0) end
        ctx.current_book, ctx.show_covers, ctx.show_icons = nil, false, false
        return DashboardView.build(ctx)
    end
    -- last resort before KOReader's image: date, lock time and battery
    local function minimalPaint(err)
        Dashboard.diag.last_error = tostring(err)
        Dashboard.diag.minimal = true
        Log.warn("bloqueio: versão simples também falhou, usando a de emergência: " .. tostring(err))
        self:markStep("montando (emergência)")
        local cap
        pcall(function() local pd = Device:getPowerDevice(); cap = pd and pd:getCapacity() end)
        bg = Blitbuffer.COLOR_WHITE
        -- the book being read: title (only from already saved settings)
        -- and cover (from KOReader's cache); each step protected
        local book
        if self:getSetting("show_current") ~= false then
            pcall(function()
                local cur = require("repouso_bookadvisor").current(self.ui)
                if cur and cur.title then book = { title = cur.title, author = cur.author_text, file = cur.file } end
            end)
            -- 5.8: the small cover prepared for the lock (not ours: do not free)
            local lc = book and book.file and self:getSetting("show_covers") ~= false
                and Dashboard.lockCover and Dashboard.lockCover(book.file)
            if lc then
                book.cover, book.cover_owned = lc, false
            elseif book and book.file and self:getSetting("show_covers") ~= false and not Dashboard.low_memory
                and not Dashboard.tight_memory and not Dashboard.lock_light then
                -- new cover, straight from KOReader's cover cache (like
                -- KOReader's own sleep screen), bypassing the panel cache
                pcall(function()
                    local bb = require("repouso_bookadvisor").getCover(book.file)
                    if bb then book.cover, book.cover_owned = bb, true end
                end)
            end
        end
        local okv, v = pcall(DashboardView.buildMinimal, os.time(), cap, book)
        if okv then
            local okp, p = pcall(Dashboard.prepaint, v, bg)
            if okp then lap("emergência"); return v, p end
        end
        -- even the book failed: just date, time and battery
        v = DashboardView.buildMinimal(os.time(), cap)
        lap("emergência")
        return v, Dashboard.prepaint(v, bg)
    end
    local function simpleOrMinimal()
        local ok, v, p = pcall(function()
            local sv = simpleView()
            return sv, Dashboard.prepaint(sv, bg)
        end)
        if ok then return v, p end
        return minimalPaint(v)
    end
    Dashboard.diag.minimal = nil
    self:markStep("montando")
    -- 7.26: the open recipe (whoever opened it already read this module from disk)
    local RecipeLock, view, painted = package.loaded["repouso_recipe_lock"], nil, nil
    if RecipeLock then view, painted = RecipeLock.build(self, bg, unfinished) end
    if painted then
        lap("receita")
    elseif unfinished then
        view, painted = simpleOrMinimal()
        lap("montagem e desenho")
    else
        local ok, err = pcall(function()
            local ctx = self:buildContext("screensaver")
            lap("dados")
            view = DashboardView.build(ctx)
            lap("montagem")
            painted = Dashboard.prepaint(view, bg)
            lap("desenho")
        end)
        if not ok then
            -- second, minimal attempt: no current book, covers or icons
            Dashboard.diag.last_error = tostring(err)
            logger.warn("Repouso: erro ao montar a tela de descanso, tentando versão simples:", err)
            Log.warn("bloqueio: erro ao montar, usando a versão simples: " .. tostring(err))
            self:markStep("montando (simples)")
            view, painted = simpleOrMinimal()
            lap("versão simples")
        end
    end
    Device.screen_saver_mode = true
    -- 7.3: without the "exibindo" mark (one write fewer before sleeping)
    ss.screensaver_widget = ScreenSaverWidget:new{
        widget = painted,
        background = bg,
        covers_fullscreen = true,
    }
    ss.screensaver_widget.modal = true
    ss.screensaver_widget.dithered = true
    ss.screensaver_widget._repouso = true -- 6.1: for the touch window on wake-up
    -- tapping a book / the agenda / the weather on unlock opens the item right away
    if self:getSetting("tap_actions") then
        local widget, plugin = ss.screensaver_widget, self
        local orig_tap = widget.onTap
        widget.onTap = function(w, arg, ges)
            -- finding the tapped area is protected; unlocking always happens
            local okh, action = pcall(Dashboard.hitAt, view.repouso_hits, ges and ges.pos)
            if not okh then action = nil end
            Dashboard.diag.last_tap = action and "tela de descanso: área tocada" or "tela de descanso: fora das áreas"
            local r = orig_tap and orig_tap(w, arg, ges)
            if action then
                -- right after the screensaver closes (no fixed wait)
                if action.open then Dashboard.markBusy(20) end
                UIManager:nextTick(
                    function() Safe.call("toque na tela de descanso", plugin.runAction, plugin, action) end
                )
            end
            return r ~= false
        end
    end
    -- like KOReader: touches released, so closing does not get confused
    pcall(UIManager.setIgnoreTouchInput, UIManager, false)
    -- 7.5: "modal" puts the sleep screen on top: an open Repouso
    -- window (which is modal) no longer stays above it
    ss.screensaver_widget.modal = true
    UIManager:show(ss.screensaver_widget, "full")
    Dashboard.lockOnTop()
    -- ensures the screen is painted before the device sleeps
    pcall(UIManager.forceRePaint, UIManager)
    -- waits for the e-ink to finish drawing: without the Kindle framework nothing
    -- holds off sleep, and other plugins (e.g. Tomedown's export on
    -- lock) keep KOReader busy right after; without waiting, the Kindle
    -- could fall asleep with the book page still on screen
    pcall(UIManager.waitForVSync, UIManager)
    lap("tela")
    -- 7.31: the ready image is enough: built texts and icons leave memory now, not on wake-up
    if view and view.free then pcall(view.free, view) end
    Dashboard.lock_light = nil
    self:markStep("ok")
    Dashboard.diag.timing_ms = nowMs() - t0
    Dashboard.diag.timing_at = os.time()
    Dashboard.diag.timing = Dashboard.timingText(timing, Dashboard.diag.timing_ms)
end

--- 5.5: sleep screen preview: builds it as on lock (with an open
--- book, in light mode) and shows it full screen, without locking the device.
--- A tap (or any button) closes it. Does not use KOReader's ScreenSaverWidget,
--- which on close tells the other plugins that the device woke up.
function Dashboard:previewLock()
    local reading = self:isReading(true)
    Dashboard.lock_light = reading or nil
    -- 6.0: as on lock, only what is in memory
    Safe.locking = true
    local okv, view = pcall(function() return DashboardView.build(self:buildContext("screensaver")) end)
    Safe.locking = false
    Dashboard.lock_light = nil
    if not okv then
        UIManager:show(InfoMessage:new{ text = T("Erro ao montar a tela de descanso:") .. "\n" .. tostring(view) })
        return nil
    end
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local okp, painted = pcall(Dashboard.prepaint, view, bg)
    if view.free then pcall(view.free, view) end
    if not okp then
        UIManager:show(InfoMessage:new{ text = T("Erro ao montar a tela de descanso:") .. "\n" .. tostring(painted) })
        return nil
    end
    local InputContainer = require("ui/widget/container/inputcontainer")
    local GestureRange = require("ui/gesturerange")
    local Geom = require("ui/geometry")
    local Screen = Device.screen
    local dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local w = InputContainer:new{
        dimen = dimen,
        covers_fullscreen = true,
        ges_events = Device:isTouchDevice() and {
            Tap = { GestureRange:new{ ges = "tap", range = dimen } },
        } or nil,
        key_events = Device:hasKeys() and { Close = { { Device.input.group.Any } } } or nil,
        painted,
    }
    w.onTap = function(widget) UIManager:close(widget, "full"); return true end
    w.onClose = w.onTap
    UIManager:show(w, "full")
    Log.info("prévia da tela de descanso" .. (reading and " (livro aberto, modo leve)" or ""))
    return w
end

--- Builds the sleep screen off screen and times it, without locking the device.
function Dashboard:lockTest()
    local t0 = nowMs()
    local timing, last = {}, t0
    local function lap(name) local t = nowMs(); timing[#timing + 1] = { name, t - last }; last = t end
    -- 6.0: the data as on lock (from memory)
    Safe.locking = true
    local okc, ctx = pcall(self.buildContext, self, "screensaver")
    Safe.locking = false
    if not okc then error(ctx, 0) end
    lap("dados")
    local view = DashboardView.build(ctx)
    lap("montagem")
    local painted = Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
    lap("desenho")
    pcall(painted.free, painted)
    if view.free then pcall(view.free, view) end
    return Dashboard.timingText(timing, nowMs() - t0)
end

--- Builds the sleep screen `n` times with the real data: average, best and
--- worst case, and how much memory was left. Nothing appears on screen.
function Dashboard:lockBenchmark(n)
    n = n or 10
    local times = {}
    local before = Dashboard.memAvailableKB and Dashboard.memAvailableKB() or nil
    for i = 1, n do
        local t0 = nowMs()
        -- 6.0: the data as on lock (from memory)
        Safe.locking = true
        local okc, ctx = pcall(self.buildContext, self, "screensaver")
        Safe.locking = false
        if not okc then error(ctx, 0) end
        local view = DashboardView.build(ctx)
        local painted =
            Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
        pcall(painted.free, painted)
        if view.free then pcall(view.free, view) end
        times[i] = nowMs() - t0
    end
    collectgarbage("collect")
    local after = Dashboard.memAvailableKB and Dashboard.memAvailableKB() or nil
    local sum, best, worst = 0, math.huge, 0
    for _, t in ipairs(times) do
        sum = sum + t
        best = math.min(best, t)
        worst = math.max(worst, t)
    end
    return { n = n, avg = sum / n, best = best, worst = worst, first = times[1],
        mem_before = before, mem_after = after }
end

function Dashboard.benchmarkText(r)
    local lines = {
        string.format("%d montagens da tela de descanso:", r.n),
        string.format(
            "média %d ms · melhor %d ms · pior %d ms",
            math.floor(r.avg + 0.5),
            math.floor(r.best + 0.5),
            math.floor(r.worst + 0.5)
        ),
        string.format(
            "primeira %d ms (as seguintes reaproveitam o que já foi calculado)",
            math.floor(r.first + 0.5)
        ),
    }
    if r.mem_before and r.mem_after then
        lines[#lines + 1] = string.format(
            "memória livre: %d MB antes, %d MB depois",
            math.floor(r.mem_before / 1024),
            math.floor(r.mem_after / 1024)
        )
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = r.worst > 2000
            and "Lento: experimente desligar as capas ou os ícones do clima, ou o modelo Compromisso."
        or "Tudo certo: ao bloquear soma-se cerca de meio segundo da atualização do e-ink."
    return table.concat(lines, "\n")
end

function Dashboard:lockBenchmarkInteractive()
    UIManager:show(InfoMessage:new{ text = require("repouso_i18n").T("Medindo a tela de descanso (10 vezes)…"), timeout = 1 })
    UIManager:scheduleIn(1.2, function()
        -- one build with the time of each stage, then the 10
        local okt, steps = pcall(self.lockTest, self)
        local ok, r = pcall(self.lockBenchmark, self, 10)
        local text = ok and Dashboard.benchmarkText(r) or ("Erro ao medir:\n" .. tostring(r))
        if okt then text = "Uma montagem: " .. steps .. "\n\n" .. text end
        if ok then
            Log.info(
                string.format(
                    "desempenho: média %d ms, pior %d ms",
                    math.floor(r.avg + 0.5),
                    math.floor(r.worst + 0.5)
                )
            )
        end
        UIManager:show(InfoMessage:new{ text = text })
    end)
end

--- "bloqueio: 420 ms (dados 120 · montagem 90 · desenho 60 · tela 150)"
function Dashboard.timingText(timing, total)
    local parts = {}
    for _, p in ipairs(timing) do
        table.insert(parts, string.format("%s %d", p[1], math.floor(p[2] + 0.5)))
    end
    return string.format("%d ms (%s)", math.floor(total + 0.5), table.concat(parts, " · "))
end

-- Diagnostics of the last suspend (shown in the menu)
Dashboard.diag = { last_call = nil, last_result = nil, last_error = nil, where = nil }

--[[--
Wraps Screensaver.show and ensures our wrapper is the outermost one.
If another plugin wraps after us, we wrap on top again: ours
handles the suspend and only passes it on to the others when turned off.
]]
--- Does Repouso take over this sleep screen? (reason, for diagnostics)
-- Only on ordinary suspend: power off/restart (event = "poweroff"/"reboot")
-- and "wake with gesture" stay with KOReader.
function Dashboard.takesOver(plugin, event)
    if event then return false, "desligando/reiniciando: proteção padrão" end
    if not plugin then return false, "plugin não encontrado: proteção padrão" end
    if not plugin:getSetting("screensaver_enabled") then return false, "desligada no menu: proteção padrão" end
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    if delay == "gesture" then return false, "modo \"desbloquear com gesto\": proteção padrão" end
    return true
end

--- 5.5: fallback for "leave screen as is" when Repouso failed.
--- Turns on only KOReader's message (background and text as the user set;
--- with no custom text, "Bloqueado"). Returns true if it did.
function Dashboard.fallbackMessage(ss)
    if type(ss) ~= "table" or ss.screensaver_type ~= "disable" or ss.show_message then return false end
    -- KOReader's message expands the text with the bookinfo of the open screen
    if not (ss.ui and ss.ui.bookinfo) then return false end
    ss.show_message = true
    ss.event_message = ss.event_message or T("Bloqueado · aperte o botão de ligar para voltar")
    Dashboard.diag.fallback_message = true
    Log.warn("bloqueio: a tela do Repouso falhou e a proteção do KOReader está em \"manter a tela como está\": "
        .. "mostrando a mensagem de bloqueio")
    return true
end

--- 5.8: how many times Repouso may put itself back on top of another plugin
--- that intercepted the sleep screen after it. Without a limit, two plugins
--- that both want to be on top wrapped each other on every lock, and the call
--- chain grew endlessly. Past the limit, the other one stays on top (and
--- calls Repouso underneath, like any interception).
Dashboard.REWRAP_MAX = 3
Dashboard._rewraps = {}
function Dashboard.mayWrap(kind, previous)
    if not previous then return true end -- first time in this session
    local n = Dashboard._rewraps[kind] or 0
    if n >= Dashboard.REWRAP_MAX then
        if n == Dashboard.REWRAP_MAX then
            Dashboard._rewraps[kind] = n + 1
            Log.warn("outro plugin também intercepta a tela de descanso (" .. kind .. "): o Repouso deixa ele por cima")
            Dashboard.diag.rewrap_limit = kind
        end
        return false
    end
    Dashboard._rewraps[kind] = n + 1
    return true
end

--- 7.10.2: a notice already on screen moves below the sleep
--- screen; checks again 2 and 10 s later (memory only, no disk).
function Dashboard.lockOnTop()
    local function sweep()
        if not Device.screen_saver_mode then return end
        local ok, n, lock = pcall(function() return require("repouso_popup").belowLock() end)
        if ok and n > 0 and lock then UIManager:setDirty(lock, "ui") end
    end
    sweep()
    for _, s in ipairs({ 2, 10 }) do pcall(UIManager.scheduleIn, UIManager, s, sweep) end
end

function Dashboard.patchScreensaver()
    -- 7.5.1: every sleep screen (Repouso's and KOReader's own)
    -- stays above Repouso's modal windows; 7.5.0 only marked ours
    local okW, SSW = pcall(require, "ui/widget/screensaverwidget")
    if okW and type(SSW) == "table" and SSW.modal ~= true then SSW.modal = true end
    local ok, Screensaver = pcall(require, "ui/screensaver")
    if not ok or type(Screensaver) ~= "table" or type(Screensaver.show) ~= "function" then return end
    -- setup: with Repouso taking over, KOReader does NOT render the
    -- open book's cover at full size (several MB that stayed in memory
    -- along with the Repouso screen and, with the book open, exhausted the
    -- Kindle's RAM). If the Repouso screen fails, the original setup runs before
    -- the default screensaver.
    if type(Screensaver.setup) == "function" and Screensaver.setup ~= Dashboard._setup_wrapper
        and Dashboard.mayWrap("setup", Dashboard._setup_wrapper) then
        local inner_setup = Screensaver.setup
        Dashboard._inner_setup = inner_setup
        local setup_wrapper
        setup_wrapper = function(ss, event, event_message, ...)
            ss._repouso_skipped_setup = nil
            local okt, takes = pcall(function() return Dashboard.takesOver(Dashboard.findInstance(), event) end)
            if not (okt and takes) or ss._repouso_passthrough then
                return inner_setup(ss, event, event_message, ...)
            end
            local okr, ReaderUI = pcall(require, "apps/reader/readerui")
            local okf, FileManager = pcall(require, "apps/filemanager/filemanager")
            ss.ui = (okr and ReaderUI.instance) or (okf and FileManager.instance) or nil
            if not ss.ui then return inner_setup(ss, event, event_message, ...) end
            ss.prefix, ss.event_message, ss.overlay_message = "", event_message, nil
            ss.show_message, ss.screensaver_type = false, "repouso"
            ss.image, ss.image_file = nil, nil
            ss._repouso_skipped_setup = { event, event_message }
        end
        Dashboard._setup_wrapper = setup_wrapper
        Screensaver.setup = setup_wrapper
    end
    Dashboard.patchScreensaverClose(Screensaver)
    if Screensaver.show == Dashboard._wrapper then return end
    if not Dashboard.mayWrap("show", Dashboard._wrapper) then return end
    local inner = Screensaver.show
    local wrapper
    wrapper = function(ss, ...)
        -- an outer wrapper of ours already decided to pass through: this one only passes through
        if ss._repouso_passthrough then
            return inner(ss, ...)
        end
        local diag = Dashboard.diag
        diag.last_call = os.time()
        local plugin = Dashboard.findInstance()
        diag.where = plugin and plugin.ui and plugin.ui.document and "livro aberto" or "biblioteca"
        local skipped = ss._repouso_skipped_setup
        ss._repouso_skipped_setup = nil
        local event = ss.prefix and ss.prefix ~= "" and ss.prefix:gsub("_$", "") or nil
        local takes, why = Dashboard.takesOver(plugin, event)
        if takes then
            -- an image that another plugin may have prepared will not be used, but
            -- it is NOT freed here: it may belong to that plugin's cache, and freeing
            -- memory someone else still uses crashes KOReader (Segmentation fault).
            -- We only drop the reference; the collector frees it if nobody else uses it.
            -- (Our setup no longer makes KOReader's cover.)
            ss.image = nil
            -- 5.5: in crash.log, to know whether Repouso was in the lock
            logger.info("Repouso: bloqueio começou (" .. diag.where .. ")")
            local ok2, err = pcall(plugin.showAsScreensaver, plugin, ss)
            logger.info("Repouso: bloqueio terminou:", ok2 and "ok" or "erro")
            Dashboard.lock_light = nil -- even if it failed: the awake panel decodes covers
            if ok2 then
                diag.last_result = diag.minimal and "tela de emergência exibida (a normal falhou)"
                    or "tela de repouso exibida"
                Log.info(
                    "bloqueio ("
                        .. diag.where
                        .. "): tela de repouso"
                    .. (diag.safe_mode and " em modo seguro" or "")
                    .. (diag.timing and (" em " .. diag.timing) or ""))
                return
            end
            diag.last_error = tostring(err)
            diag.last_result = "erro: proteção padrão"
            Log.err("bloqueio: falhou, usando a proteção padrão: " .. tostring(err))
            logger.warn("Repouso: falha na tela de descanso, usando a padrão:", err)
            ss.screensaver_widget = nil
        else
            diag.last_result = why
        end
        ss._repouso_passthrough = true
        -- setup was skipped: run the original now, so the default screensaver has something to show
        if skipped and Dashboard._inner_setup then
            pcall(Dashboard._inner_setup, ss, skipped[1], skipped[2])
        end
        -- 5.5: Repouso failed and KOReader's screensaver is set to "leave
        -- screen as is": without this the book page stayed and it looked like the
        -- lock had not even happened. Shows KOReader's own lock
        -- message (the user's setting does not change).
        if takes then pcall(Dashboard.fallbackMessage, ss) end
        local ok3, r1, r2 = pcall(inner, ss, ...)
        ss._repouso_passthrough = nil
        if ok3 and ss.screensaver_widget then pcall(Dashboard.lockOnTop) end
        if not ok3 then error(r1, 0) end
        return r1, r2
    end
    Dashboard._wrapper = wrapper
    Screensaver.show = wrapper
end

--[[ 6.1: touch window on wake-up. With KOReader's default (Sleep screen
     › Keep the sleep screen: "do not keep"), the sleep screen closes the
     instant the device wakes, and a tap on it never arrived: taps
     on the book, the agenda and the weather were ignored. With the Repouso
     screen in front, it stays a few seconds after wake-up: a tap
     on an item opens the item, a tap outside returns to what was open, and
     the power button locks again, as in KOReader's own "keep for N seconds"
     (which is the path used here). Nothing changes in KOReader's
     settings. Returns the seconds, or nil to close right away. ]]
function Dashboard.tapWindowSecs(ss)
    if type(ss) ~= "table" then return nil end
    local w = ss.screensaver_widget
    if type(w) ~= "table" or not w._repouso or ss.screensaver_lock_widget then return nil end
    if not (Device.isTouchDevice and Device:isTouchDevice()) then return nil end
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    -- "tap to exit" and "keep for N s" already allow tapping
    if delay ~= nil and delay ~= "disable" then return nil end
    local plugin = Dashboard.findInstance()
    if not plugin or not plugin:getSetting("tap_actions") then return nil end
    local secs = tonumber(plugin:getSetting("lock_tap_secs"))
    if not secs or secs <= 0 then return nil end
    return math.min(30, secs)
end

function Dashboard.patchScreensaverClose(Screensaver)
    if type(Screensaver.close) ~= "function" or type(Screensaver.close_widget) ~= "function" then return end
    if Screensaver.close == Dashboard._close_wrapper then return end
    if not Dashboard.mayWrap("close", Dashboard._close_wrapper) then return end
    local inner = Screensaver.close
    local wrapper = function(ss, ...)
        local okw, secs = pcall(Dashboard.tapWindowSecs, ss)
        if okw and secs then
            local oks = pcall(UIManager.scheduleIn, UIManager, secs, ss.close_widget, ss)
            if oks then
                ss.delayed_close = true
                Dashboard.diag.tap_window = secs
                return nil -- as in KOReader's "keep for N s": the screen is still open
            end
        end
        return inner(ss, ...)
    end
    Dashboard._close_wrapper = wrapper
    Screensaver.close = wrapper
end

--- 7.32: locked again inside the touch window (or KOReader's "keep for N seconds"): the timer
--- kept running and closed the sleep screen with the Kindle locked. The book page stayed on
--- screen, deaf to touches, and the next press of the button seemed to do nothing.
--- The next wake-up starts the count again.
function Dashboard.keepLockScreen()
    local ss = package.loaded["ui/screensaver"]
    if type(ss) ~= "table" or not ss.delayed_close then return false end
    local w = ss.screensaver_widget
    if type(w) ~= "table" or not w._repouso then return false end
    UIManager:unschedule(ss.close_widget)
    ss.delayed_close = nil
    return true
end

---------------------------------------------------------------------------
-- Framework-less mode: the Kindle only sends KOReader the lock and wake
-- notices (and only obeys the power button) while the service
-- "com.lab126.kaf" exists with frameworkStarted = 1. KOReader creates this service
-- once, on start; the Kindle drops it when it sleeps. After the first
-- sleep, the sleep screen no longer appeared and the button stopped. On wake-up
-- Repouso checks and, if it is gone, creates it again
-- (like the SuspendHack plugin).
---------------------------------------------------------------------------
Dashboard.kaf_state = {}

--- 5.8: lipc-probe runs in the background and is killed after 4 s. KOReader
--- never waits for it: it used to be read on the spot (io.popen) and, if
--- lipc-probe did not answer on wake-up, KOReader stayed stuck on the lock
--- screen until a manual restart. The list is only valid if lipc-probe
--- ended on its own (killed midway, the list could be truncated).
Dashboard.KAF_PROBE = "/tmp/repouso-kaf.txt"
Dashboard.KAF_WAIT = 5
Dashboard.KAF_LOOK = 1 -- 7.32: looks for the answer every second: a lock right after waking also needs the service

--- 7.32: one file per attempt: an attempt cut short by a new sleep ends after waking, and its
--- old list (or half of the new one) was read as the answer of the current attempt.
function Dashboard.kafPath()
    local st = Dashboard.kaf_state
    st.file_n = (st.file_n or 0) % 8 + 1
    return (Dashboard.KAF_PROBE:gsub("%.txt$", "") .. "-" .. st.file_n .. ".txt")
end

function Dashboard.kafProbeCommand(path)
    return string.format("(rm -f %s %s.part; lipc-probe -l > %s.part 2>/dev/null & p=$!; "
        .. "(sleep 4; kill $p; sleep 1; kill -9 $p) >/dev/null 2>&1 & wait $p && mv -f %s.part %s; rm -f %s.part) "
        .. ">/dev/null 2>&1 &",
        path, path, path, path, path, path)
end

--- Reads (and deletes) lipc-probe's finished list; nil if it did not finish.
function Dashboard.readKafProbe(path)
    path = path or Dashboard.KAF_PROBE
    local f = io.open(path, "r")
    if not f then return nil end
    local out = f:read("*a")
    f:close()
    os.remove(path)
    return out
end

--- Is the framework service in lipc-probe's `out` list? (nil if it cannot be known)
function Dashboard.kafPresent(out)
    if type(out) ~= "string" or out == "" then return nil end
    if out:find("com.lab126.kaf", 1, true) then return true end
    -- 5.4.3: "absent" only when the list really came through (it has other Kindle
    -- services); an empty or truncated list does not allow recreating
    if not out:find("com.lab126.", 1, true) then return nil end
    return false
end

--- Recreates the "framework started" service if it is gone, using lipc-probe's
--- `out` list. Returns what it did.
function Dashboard.keepFrameworkFlag(out)
    if not Dashboard.noFramework() then return "com framework" end
    if not (Device.isKindle and Device:isKindle()) then return "não é Kindle" end
    local st = Dashboard.kaf_state
    local present = Dashboard.kafPresent(out)
    if present ~= false then
        st.last = present and "presente" or "sem lipc-probe"
        return st.last
    end
    local okl, lipc = pcall(require, "liblipclua")
    if not okl or not lipc then st.last = "sem liblipclua"; return st.last end
    if st.handle then pcall(st.handle.close, st.handle); st.handle, st.prop = nil, nil end
    local h = lipc.init("com.lab126.kaf")
    if not h then
        st.last = "falhou ao registrar"
        Log.warn("sem framework: não deu para recriar o serviço do framework")
        return st.last
    end
    local okp, prop = pcall(function()
        local pr = h:register_int_property("frameworkStarted", "r")
        pr.value = 1
        return pr
    end)
    if not okp then -- (the open name would make the next attempts fail too)
        pcall(h.close, h)
        st.last = "falhou ao registrar"
        Log.warn("sem framework: o serviço do framework não aceitou a marca: " .. tostring(prop))
        return st.last
    end
    -- kept references: without them the garbage collector would drop the service
    st.handle, st.prop = h, prop
    st.count = (st.count or 0) + 1
    st.last = "recriado"
    Log.info(
        string.format(
            "sem framework: serviço do framework recriado (%dª vez) — bloqueio e botão de ligar voltam a funcionar",
            st.count
        )
    )
    return st.last
end

--- On wake-up without framework: starts lipc-probe in the background and decides
--- as soon as the list is ready, for up to `KAF_WAIT` seconds (never waiting for it).
--- 7.31.4: an attempt without an answer (Kindle busy on waking) is repeated: giving up left
--- the next lock without the sleep screen and without the power button. `try`: internal.
Dashboard.KAF_RETRY = { 10, 30, 60 }
function Dashboard.checkFrameworkFlag(try)
    if not Dashboard.noFramework() then return "com framework" end
    if not (Device.isKindle and Device:isKindle()) then return "não é Kindle" end
    try = try or 1
    if try == 1 then Dashboard.kaf_state.turn = {} end
    local turn = Dashboard.kaf_state.turn -- (another wake-up starts its own round)
    local function stale() return Dashboard._suspended or Dashboard.kaf_state.turn ~= turn end
    local path, waited = Dashboard.kafPath(), 0
    local ok = pcall(os.execute, Dashboard.kafProbeCommand(path))
    if not ok then return "sem lipc-probe" end
    local function look()
        waited = waited + Dashboard.KAF_LOOK
        local out = Dashboard.readKafProbe(path) -- (read also when stale: leaves no file behind)
        if stale() then return end -- slept again: the next wake-up checks
        if not out and waited < Dashboard.KAF_WAIT then return UIManager:scheduleIn(Dashboard.KAF_LOOK, look) end
        local okk, did = true, nil
        if out then okk, did = pcall(Dashboard.keepFrameworkFlag, out) end
        if out and okk and (did == "presente" or did == "recriado" or did == "sem liblipclua") then
            -- in the log: if the next lock never arrives, it tells whether the service was there
            if did ~= "recriado" then Log.info("sem framework: serviço do bloqueio " .. did) end
            return
        end
        if not out then Dashboard.kaf_state.last = "lipc-probe sem resposta" end
        local wait = Dashboard.KAF_RETRY[try]
        Log.warn(string.format("sem framework: serviço do bloqueio não conferido (%s), tentativa %d%s",
            tostring(Dashboard.kaf_state.last), try, wait and (": de novo em " .. wait .. " s") or ": desisti"))
        if wait then
            UIManager:scheduleIn(wait, function() if not stale() then pcall(Dashboard.checkFrameworkFlag, try + 1) end end)
        end
    end
    UIManager:scheduleIn(Dashboard.KAF_LOOK, look)
    return "conferindo"
end

--- Before sleeping: release ours (the Kindle would drop it; we recreate on wake).
function Dashboard.releaseFrameworkFlag()
    local st = Dashboard.kaf_state
    if st.handle then
        pcall(st.handle.close, st.handle)
        st.handle, st.prop = nil, nil
    end
end

--[[ 7.32: the Kindle slept without telling KOReader (no lock screen, no onSuspend).
     The kernel's "boot" clock counts time asleep and the monotonic one does not, so the
     distance between them only grows while asleep; setting the time touches neither.
     (UIManager:getElapsedTimeSinceBoot is no use here: it only adds the sleeps KOReader
     was told about.) In memory only; quiet outside the Kindle and on kernels without
     CLOCK_BOOTTIME (before 2.6.39). ]]
Dashboard.SLEEP_JUMP, Dashboard.SLEEP_CONFIRM = 60, 3
Dashboard.sleep_watch = { n = 0 }

--- Seconds asleep since the Kindle was turned on; nil if this kernel cannot tell.
function Dashboard.sleptSecs()
    local time = require("ui/time")
    -- without the clock, KOReader makes the two the same function (calling boottime() would log a warning)
    if not time.boottime or time.boottime_or_monotonic ~= time.boottime then return nil end
    return time.to_s(time.boottime() - time.monotonic())
end

--- Real sleep, told by the Kindle: `what` is "lock" or "wake". Starts the count again.
function Dashboard.sleepTold(what)
    local w = Dashboard.sleep_watch
    w[what] = os.time()
    w.pending = nil -- (a notice that was only late)
    if not w.on then return end
    w.base, w.call, w.total = Dashboard.sleptSecs(), Dashboard.diag.last_call, Device.total_suspend_time
end

--- On each touch and before background work: did the Kindle sleep since the last look?
function Dashboard.sleepCheck()
    local w = Dashboard.sleep_watch
    if not w.on or Dashboard._suspended then return end
    local slept = Dashboard.sleptSecs()
    local jump, call, total = slept - w.base, w.call, w.total
    w.base, w.call, w.total = slept, Dashboard.diag.last_call, Device.total_suspend_time
    if jump <= Dashboard.SLEEP_JUMP then return end
    if w.pending then w.pending.secs = w.pending.secs + jump; return end
    -- KOReader busy while locking gets the notices all at once on waking, after this look: wait for them
    local mark = { secs = jump, call = call, total = total }
    w.pending = mark
    UIManager:scheduleIn(Dashboard.SLEEP_CONFIRM, function() pcall(Dashboard.sleepUntold, mark) end)
end

--- No notice came: one line in the log and the framework service checked (and recreated if gone).
function Dashboard.sleepUntold(mark)
    local w = Dashboard.sleep_watch
    if w.pending ~= mark then return false end
    w.pending = nil
    w.call, w.total = Dashboard.diag.last_call, Device.total_suspend_time -- (seen: not for the next one)
    -- the lock screen is up, or came up meanwhile: another plugin kept onSuspend from reaching us
    if Dashboard._suspended or Device.screen_saver_mode or Dashboard.diag.last_call ~= mark.call then
        return false
    end
    w.n, w.last = w.n + 1, os.time()
    -- KOReader adds up a sleep when "woke up" arrives: tells deaf from half deaf
    local half = Device.total_suspend_time ~= mark.total
    local stack = UIManager._window_stack
    local top = type(stack) == "table" and stack[#stack]
    local name = top and top.widget and top.widget.name
    Log.warn(string.format("o Kindle dormiu cerca de %d min sem avisar o KOReader%s%s",
        math.floor(mark.secs / 60 + 0.5), half and " (chegou só parte dos avisos)" or "",
        type(name) == "string" and " · janela: " .. name or ""))
    pcall(Dashboard.checkFrameworkFlag)
    return true
end

--- Starts watching, once per session (the hook lives as long as KOReader).
function Dashboard.watchSleep()
    local w = Dashboard.sleep_watch
    if w.on or not (Device.isKindle and Device:isKindle()) then return false end
    w.base = Dashboard.sleptSecs()
    if not w.base then return false end
    w.call, w.total = Dashboard.diag.last_call, Device.total_suspend_time
    UIManager.event_hook:register("InputEvent", function() pcall(Dashboard.sleepCheck) end)
    w.on = true
    return true
end

end
