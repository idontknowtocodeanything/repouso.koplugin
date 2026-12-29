--[[--
Covers, suggestions and book statistics (6.1: moved out of main.lua).
Loaded by main.lua: require("repouso_data")(Dashboard, P).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local Device = P.Device
local Extras = P.Extras
local Safe = P.Safe
local TbrList = P.TbrList
local cover_cache = P.cover_cache
local logger = P.logger
-- Covers already shrunk to screen size, by book and size: the panel
-- is rebuilt every minute and shrinking each cover again is costly on the Kindle.
local scaled_cache = P.scaled_cache

--- Size that fits in w×h keeping the ratio; one of the sides is exact.
local function fitSize(bw, bh, w, h)
    if w / bw <= h / bh then
        return w, math.max(1, math.min(h, math.floor(bh * w / bw + 0.5)))
    end
    return math.max(1, math.min(w, math.floor(bw * h / bh + 0.5))), h
end
Dashboard._fitSize = fitSize

--[[ 5.8: open book's cover for the lock. Small (fits any Repouso
     screen), prepared once per book with the device awake and
     kept outside the cover cache: memory cleanups and the panel do not
     discard it. Before, locking with the book open only found the cover if the
     reading preparation had run (postponed with tight memory or X-Ray
     busy) and if the panel had not removed it from the cache: in practice
     the Reading screen came without a cover. Without the cover in KOReader's cache, uses
     the document's own (like KOReader's sleep screen). ]]
Dashboard._lock_cover = nil

--- Maximum size of the cover kept for the lock (proportional to the screen).
function Dashboard.lockCoverBox()
    local w, h = 600, 800
    pcall(function() w, h = Device.screen:getWidth(), Device.screen:getHeight() end)
    local short, long = math.min(w, h), math.max(w, h)
    return math.floor(short * 0.6), math.floor(long * 0.7)
end

--- Shrinks `bb` to fit in w×h (the original is freed). Returns the new one.
local function shrinkOwned(bb, w, h)
    local okd, bw, bh = pcall(function() return bb:getWidth(), bb:getHeight() end)
    if not okd or not bw or bw < 1 or bh < 1 then pcall(bb.free, bb); return nil end
    if bw <= w and bh <= h then return bb end
    local nw, nh = fitSize(bw, bh, w, h)
    local ok, small = pcall(function()
        return require("ui/renderimage"):scaleBlitBuffer(bb, nw, nh, true)
    end)
    if ok and small then return small end
    pcall(bb.free, bb)
    return nil
end

--- The open document's cover (like KOReader's sleep screen).
local function documentCover(ui)
    local doc = ui and ui.document
    if not (doc and type(doc.getCoverPageImage) == "function") then return nil end
    local ok, bb = pcall(doc.getCoverPageImage, doc)
    if ok and bb then return bb end
    return nil
end

--- 7.26.1: a book open in this window, also with the panel over it.
function Dashboard:hasBook()
    return self.ui ~= nil and self.ui.document ~= nil and self:isReading(true)
end

function Dashboard:prepareLockCover()
    if self._closed or Dashboard._suspended or not self:hasBook() then return nil end
    if self:getSetting("show_covers") == false or self:getSetting("show_current") == false then return nil end
    if Dashboard.low_memory then return nil end
    local file = self.ui.document.file
    local lc = Dashboard._lock_cover
    local tries = lc and lc.file == file and (lc.tries or 0) or 0
    -- 7.26.1: a failure (reader still opening, low memory) does not hold until
    -- the book is closed: tries again, up to Dashboard.LOCK_COVER_TRIES times
    if lc and lc.file == file and (lc.bb or tries >= Dashboard.LOCK_COVER_TRIES) then return lc.bb or nil end
    local bb
    pcall(function() bb = BookAdvisor.getCover(file) end)
    if not bb then bb = documentCover(self.ui) end
    if bb then
        local bw, bh = Dashboard.lockCoverBox()
        bb = shrinkOwned(bb, bw, bh)
    end
    Dashboard._lock_cover = { file = file, bb = bb or false, tries = tries + 1 }
    -- what a screen already tried without a cover does not hide the one that just arrived
    if bb and cover_cache[file] == false then cover_cache[file] = nil end
    return bb
end

--- 7.26.1: schedules preparing the open book's cover (on opening the book and on
--- wake): without it, locking right after showed the book without a cover. It is a
--- single image, and once ready does nothing. Locked before: onResume schedules again.
Dashboard.LOCK_COVER_SECS, Dashboard.LOCK_COVER_AGAIN, Dashboard.LOCK_COVER_TRIES = 3, 30, 3
function Dashboard:scheduleLockCover(secs, n)
    -- 7.27: document only: at the end of opening a book, KOReader has not yet registered the
    -- reader, and hasBook would say there is no book (cover came only at 8 s); the preparer checks
    if self._closed or self._lock_cover_fn or not (self.ui and self.ui.document) then return end
    if self:getSetting("show_covers") == false or self:getSetting("show_current") == false then return end
    local lc = Dashboard._lock_cover
    if lc and lc.file == self.ui.document.file and (lc.bb or (lc.tries or 0) >= Dashboard.LOCK_COVER_TRIES) then return end
    secs, n = secs or Dashboard.LOCK_COVER_SECS, n or 1
    -- (the Storefront's Memory Conductor does not hold back this preparation)
    Dashboard._prep_until = math.max(Dashboard._prep_until or 0, os.time() + secs + 30)
    self._lock_cover_fn = function()
        self._lock_cover_fn = nil
        if Dashboard.quiet_session or Dashboard._suspended or self._closed then return end
        Safe.background("capa do livro aberto", function()
            if not self:prepareLockCover() and n < Dashboard.LOCK_COVER_TRIES then
                self:scheduleLockCover(Dashboard.LOCK_COVER_AGAIN, n + 1)
            end
        end)
    end
    require("ui/uimanager"):scheduleIn(secs, self._lock_cover_fn)
end

--- For Diagnostics: is the open book's cover ready for the lock?
function Dashboard:lockCoverText()
    if not self:hasBook() then return "sem livro aberto" end
    if self:getSetting("show_covers") == false then return "capas desligadas no menu" end
    if self:getSetting("show_current") == false then return "livro aberto desligado no menu" end
    if Dashboard.lockCover(self.ui.document.file) then return "pronta" end
    if Dashboard.quiet_session then return "preparos pausados até reiniciar o KOReader" end
    if Dashboard.low_memory then return "não preparada: pouca memória" end
    local lc = Dashboard._lock_cover
    if lc and lc.file == self.ui.document.file then return "não encontrada no livro" end
    return "ainda não preparada"
end

--- 7.5: the daily newspaper's cover, made by Repouso (already at lock
--- size). Stays as the "open book" cover while the newspaper is in
--- the reader: the lock screen decodes nothing.
function Dashboard.setLockCover(file, bb)
    local lc = Dashboard._lock_cover
    if lc and lc.bb and lc.bb ~= bb then pcall(lc.bb.free, lc.bb) end
    Dashboard._lock_cover = { file = file, bb = bb or false }
    if cover_cache[file] == false then cover_cache[file] = nil end
end

--- 7.5: the book open before the newspaper (becomes the "last book" again).
function Dashboard.setJornalPrev(file) Dashboard._jornal_prev = file end

--- 7.5: the daily newspaper does not show outside Repouso: it leaves the reading
--- history (and the "last book" goes back to the previous one) and does not count in
--- KOReader's reading statistics.
function Dashboard:hideJornal(closing)
    local doc = self.ui and self.ui.document
    local file = doc and doc.file
    if not require("repouso_digest").isJornal(file) then return end
    local st = self.ui.statistics
    if st and not closing and not st._repouso_off then
        -- only in this reader window: the general setting does not change
        st._repouso_off = true
        st.settings = setmetatable({ is_enabled = false }, { __index = st.settings })
        st.is_doc, st.is_doc_not_frozen, st.id_curr_book = false, false, nil
    end
    -- 7.5.1: in the newspaper's text selection, without "Highlight" (the newspaper is
    -- remade every day; the highlight would stay in a file that vanishes). This window only.
    local hl = self.ui.highlight
    if hl and not closing and not hl._repouso_nohl and hl.removeFromHighlightDialog then
        hl._repouso_nohl = true
        pcall(hl.removeFromHighlightDialog, hl, "02_highlight")
    end
    local Digest = require("repouso_digest")
    local function forget()
        local okh, RH = pcall(require, "readhistory")
        -- 7.32: on closing the reader, KOReader updates the first history entry
        -- before telling the plugins: with the paper as the only one, removing it
        -- while it is open closed KOReader. It stays until the paper closes.
        local keep = false
        if not closing and okh and RH and type(RH.hist) == "table" then
            keep = true
            for _, v in ipairs(RH.hist) do
                if type(v) == "table" and not Digest.isJornal(v.file) then keep = false end
            end
        end
        -- 7.5: the history stores the "real" path (realpath) and compares the
        -- exact text: with // or a shortcut in the path, 7.4.2 did not find the
        -- entry. Now every entry that is a newspaper is removed.
        if not keep and okh and RH and type(RH.hist) == "table" then
            local removed = false
            for i = #RH.hist, 1, -1 do
                local v = RH.hist[i]
                if type(v) == "table" and Digest.isJornal(v.file) then table.remove(RH.hist, i); removed = true end
            end
            if removed and RH._flush then pcall(RH._flush, RH) end
        end
        local prev = Dashboard._jornal_prev
        local lfs = require("libs/libkoreader-lfs")
        if prev and lfs.attributes(prev, "mode") == "file" then
            pcall(G_reader_settings.saveSetting, G_reader_settings, "lastfile", prev)
        elseif okh and RH and RH.ensureLastFile then
            pcall(RH.ensureLastFile, RH)
        end
    end
    forget()
    -- on closing, the reader still writes the history after us
    -- and the whole screen is redrawn with a "flash": the newspaper text does not
    -- stay as a ghost behind the home screen
    if closing then
        local UIManager = require("ui/uimanager")
        UIManager:scheduleIn(0.5, function()
            forget()
            -- 7.5: closed the newspaper: returns to SimpleUI's home screen (not the
            -- library), if no other book was opened in its place
            local RUI = package.loaded["apps/reader/readerui"]
            -- 7.32: with "start with: Bookshelf", that is the home even with SimpleUI
            -- installed (its home screen would open over Bookshelf)
            local shelf = G_reader_settings and G_reader_settings:readSetting("start_with") == "bookshelf"
                and require("repouso_bookshelf").present()
            if package.loaded["engines/sui_screen_engine"] and not shelf and not (RUI and RUI.instance) then
                pcall(function() UIManager:broadcastEvent(require("ui/event"):new("SimpleUIGoHomescreen")) end)
            elseif not (RUI and RUI.instance) then
                -- 7.6.1: the same with the Bookshelf home screen
                pcall(function() require("repouso_bookshelf").goHome() end)
            end
            UIManager:setDirty(nil, "full")
        end)
        -- the newspaper cover leaves memory with it
        Dashboard.setLockCover(nil, nil)
    end
end

--- The cover prepared for the lock, if it is this book's (never decodes).
function Dashboard.lockCover(file)
    local lc = Dashboard._lock_cover
    if lc and lc.bb and lc.file == file then return lc.bb end
    return nil
end

local function getCover(file, w, h)
    local c = cover_cache[file]
    -- 5.8: the open book's small cover, prepared for the lock
    if not c then c = Dashboard.lockCover(file) or c end
    -- 5.4.2: lock with a book open: only covers already decoded with the
    -- device awake (decoding opens the cover database and needs memory)
    -- 5.8: low memory: also only what is already ready
    if c == nil and (Dashboard.lock_light or Dashboard.low_memory) then return nil end
    if c == nil then
        Safe.lockMiss("capas")
        c = BookAdvisor.getCover(file) or false
        cover_cache[file] = c
    end
    if not c or not w or not h then return c or nil end
    local key = file .. "|" .. w .. "x" .. h
    local sc = scaled_cache[key]
    if sc and sc.src == c then return sc.bb end
    local ok, scaled = pcall(function()
        local bw, bh = c:getWidth(), c:getHeight()
        local nw, nh = fitSize(bw, bh, w, h)
        if nw == bw and nh == bh then return c end
        local RenderImage = require("ui/renderimage")
        -- false: do NOT free the original. Without it KOReader freed the cover
        -- kept in the cache, and the next shrink (another size, another panel
        -- page, sleep screen) read freed memory: striped cover.
        return RenderImage:scaleBlitBuffer(c, nw, nh, false)
    end)
    if not ok or not scaled then return c end
    scaled_cache[key] = { src = c, bb = scaled }
    return scaled
end


-- Removes from the cache the covers that left the screen. NEVER calls bb:free(): a screen
-- still open (sleep screen, preview, panel) may
-- be using the image, and painting a freed image brings KOReader down
-- with no message. BookInfoManager covers are freed by the garbage
-- collector (setAllocated(1)) when no widget uses them anymore.
local function pruneCovers(books, current, open_file)
    local keep = {}
    for _, b in ipairs(books) do keep[b.file] = true end
    if current and current.file then keep[current.file] = true end
    -- 5.8: the open book's cover stays, even with the books hidden
    if open_file then keep[open_file] = true end
    -- 7.26.1: those of the last lock snapshot: Appointment (no books) does not make
    -- Automatic decode the Day covers again at each preparation
    for file in pairs(Dashboard._lock_files or {}) do keep[file] = true end
    for file in pairs(cover_cache) do
        if not keep[file] then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if not keep[key:match("^(.*)|[^|]*$")] then scaled_cache[key] = nil end
    end
end

function Dashboard:currentAndExclude()
    local exclude = self:skippedBooks()
    if self.ui and self.ui.document and self.ui.document.file then
        exclude[self.ui.document.file] = true
    end
    local current
    if self:getSetting("show_current") then
        local okc, cur = pcall(BookAdvisor.current, self.ui)
        if okc and cur then
            current = cur
            exclude[cur.file] = true
        elseif not okc then
            logger.warn("Repouso: livro atual:", cur)
        end
    end
    return current, exclude
end

--- Reading suggestions. `allow_stale`: accepts the last computed list.
function Dashboard:suggestions(allow_stale, exclude)
    if not exclude then
        local _
        _, exclude = self:currentAndExclude()
    end
    local tbr = {}
    if self:getSetting("next_source") ~= "algo" then
        -- at lock reuses the recently read list (avoids reading collections
        -- and other plugins' settings when it is time to show the screen)
        local coll = self:getSetting("tbr_collection")
        local memo = Dashboard._tbr_memo
        -- on the panel (every minute) too: reading SimpleUI's settings
        -- and the collections all the time is costly; 10 min of slack is enough
        if memo and memo.coll == coll and Safe.since(memo.at) < (allow_stale and 1800 or 600) then
            tbr = memo.files
        elseif allow_stale then
            -- 5.3.1: at lock reads neither collections nor SimpleUI's settings
            tbr = memo and memo.files or {}
        else
            local okt, files = pcall(TbrList.get, coll)
            if okt and files then tbr = files end
            Dashboard._tbr_memo = { coll = coll, at = os.time(), files = tbr }
        end
    end
    return BookAdvisor.suggest{
        home_dir = self:booksDir(),
        count = self:getSetting("book_count"),
        exclude = exclude,
        max_scan = self:getSetting("max_scan"),
        source = self:getSetting("next_source"),
        tbr = tbr,
        allow_stale = allow_stale,
        never_compute = allow_stale,
    }
end

-- the book's partial_md5_checksum (to find it in the statistics database)
-- 6.0: stored per book (does not change); at lock, only the stored one
local md5_memo = {}
local function bookMd5(ui, file)
    if not file then return nil end
    if md5_memo[file] ~= nil then return md5_memo[file] or nil end
    if ui and ui.doc_settings and ui.document and ui.document.file == file then
        local ok, v = pcall(ui.doc_settings.readSetting, ui.doc_settings, "partial_md5_checksum")
        if ok and v then md5_memo[file] = v; return v end
    end
    if Safe.locking then Safe.lockMiss("identificação do livro"); return nil end
    local v = Dashboard._bookMd5Disk(file)
    md5_memo[file] = v or false
    return v
end

function Dashboard._bookMd5Disk(file)
    local ok, DocSettings = pcall(require, "docsettings")
    if ok then
        local ok2, ds = pcall(DocSettings.open, DocSettings, file)
        if ok2 and ds then
            local v = ds:readSetting("partial_md5_checksum")
            if v then return v end
        end
    end
    local okU, util = pcall(require, "util")
    if okU and util.partialMD5 then
        local ok3, v = pcall(util.partialMD5, file)
        if ok3 then return v end
    end
    return nil
end

--- Statistics options for `mode` and the current book. 5.4.2: on the sleep
--- screen with a book open, only what is already in memory (no database).
function Dashboard:statsOpts(mode, current)
    local opts = { cards = (mode == "standby" and self:shows(mode, "cards")) and true or nil }
    if current and current.pages and (current.page or current.percent) then
        opts.md5 = bookMd5(self.ui, current.file)
        opts.page, opts.pages, opts.percent = current.page, current.pages, current.percent
        -- 6.0.2: like SimpleUI, without the database average the plugin's applies
        -- Open book statistics (memory)
        local ok, avg = pcall(function()
            local ui = self.ui
            if ui and ui.document and ui.document.file == current.file and ui.statistics then
                return tonumber(ui.statistics.avg_time)
            end
        end)
        if ok and avg and avg > 0 then opts.live_avg = avg end
    end
    -- 6.0: the lock never opens the statistics database: uses the result
    -- prepared with the device awake
    if mode == "screensaver" and (Dashboard.lock_light or Safe.locking) then opts.cache_only = true end
    return opts
end

--- 5.4.2: while reading, prepares with the device awake what the lock will use:
--- book statistics (database query here, not at lock) and the current
--- book's cover already decoded. Light: does not scan the library.
function Dashboard:warmReading()
    if self._closed or Dashboard._suspended or not self:isReading(true) then return end
    -- called from within the lock preparation: it already checked
    if (Dashboard._activity_depth or 0) == 0 and self:holdWarm("reading") then return end
    if type(self.withActivity) ~= "function" then return self:_warmReading() end
    return self:withActivity("preparo da leitura", self._warmReading, self)
end

function Dashboard:_warmReading()
    Dashboard._warm_reading_at = os.time()
    local okc, cur = pcall(BookAdvisor.current, self.ui)
    if not okc then cur = nil end
    if self:getSetting("show_stats") ~= false then
        local okb, opts = pcall(self.statsOpts, self, "screensaver", cur)
        if okb then
            opts.cache_only = nil
            pcall(Extras.Stats.get, opts)
        end
    end
    if cur and cur.file and self:getSetting("show_current") ~= false and self:getSetting("show_covers") ~= false
        and not Dashboard.low_memory then
        pcall(getCover, cur.file)
    end
    pcall(self.prepareLockCover, self)
    -- 5.6: chapter characters (X-Ray), ready before the lock
    if self:lockMayShow("xray") then pcall(self.prepareXrayPeople, self) end
    -- 6.6.6: chapter and last highlight, for when the book is closed
    pcall(self.rememberReading, self)
end

--[[ 6.0: lock snapshot. With the device awake and idle, reads everything
the sleep screen will use (agenda, holidays, tasks, weather,
statistics, characters and covers), the same way the lock would. At
lock Repouso only uses memory (Safe.locking): no disk, no statistics
database, no cover database. ]]
function Dashboard:prepareLockSnapshot()
    if self._closed or Dashboard._suspended or Safe.locking then return end
    if not self:getSetting("screensaver_enabled") then return end
    local reading = self:isReading(true)
    pcall(self.prepareLockHandnote, self) -- 7.7: the newest handwritten note, in memory
    -- 6.6.6: outside the book, the current book's last highlight (for the Reading layout)
    if not reading and self:usesReadingTemplate() then pcall(self.prepareBookHighlight, self) end
    local saved = Dashboard.lock_light
    Dashboard.lock_light = reading or nil -- as the lock will be
    local ok, ctx = pcall(self.lockSnapshotContext, self)
    Dashboard.lock_light = saved
    if not ok then
        logger.warn("Repouso: retrato do bloqueio:", ctx)
        Dashboard.diag.snapshot_error = tostring(ctx)
        return
    end
    Dashboard.diag.snapshot_error = nil
    -- with no book open the lock shows the suggestion covers: decodes
    -- now (while reading, the open book's is already prepared separately)
    if ctx.show_covers and not reading and not Dashboard.low_memory then
        for _, b in ipairs(ctx.books or {}) do
            if b.file then pcall(getCover, b.file) end
        end
        if ctx.current_book and ctx.current_book.file then pcall(getCover, ctx.current_book.file) end
    end
    Dashboard._snapshot_at = os.time()
    local keep = {} -- 7.24: the covers Dashboard.dropSpareCovers does not release
    for _, b in ipairs(ctx.books or {}) do if b.file then keep[b.file] = true end end
    if ctx.current_book and ctx.current_book.file then keep[ctx.current_book.file] = true end
    Dashboard._lock_files = keep
    return ctx
end

--- 7.28: are the covers the next lock uses in memory? (only checks)
function Dashboard:lockCoversReady(ctx)
    if self:getSetting("show_covers") == false then return true end
    if self:isReading(true) then
        return self:getSetting("show_current") == false
            or Dashboard.lockCover(self.ui and self.ui.document and self.ui.document.file) ~= nil
    end
    if not ctx.show_covers then return true end
    -- (false: already seen that the book has no cover)
    local function ready(b) return not b.file or cover_cache[b.file] ~= nil or Dashboard.lockCover(b.file) ~= nil end
    for _, b in ipairs(ctx.books or {}) do if not ready(b) then return false end end
    return ctx.current_book == nil or ready(ctx.current_book)
end

--- 7.24: memory was requested: releases covers the next lock does not use (only the
--- reference, as in pruneCovers). With no snapshot yet, releases none.
function Dashboard.dropSpareCovers()
    local keep, ui = Dashboard._lock_files, Dashboard.current and Dashboard.current.ui
    if not keep then return end
    local open_file = ui and ui.document and ui.document.file
    for file in pairs(cover_cache) do
        if not keep[file] and file ~= open_file then cover_cache[file] = nil end
    end
    for key in pairs(scaled_cache) do
        if cover_cache[key:match("^(.*)|[^|]*$")] == nil then scaled_cache[key] = nil end
    end
end

-- used by the data assembly (repouso_context.lua)
Dashboard._getCover, Dashboard._pruneCovers = getCover, pruneCovers

end
