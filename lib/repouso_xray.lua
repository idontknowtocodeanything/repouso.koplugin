--[[--
Chapter characters (X-Ray) and the current chapter (6.1: moved out of main.lua).
Loaded by main.lua: require("repouso_xray")(Dashboard, P).
]]
return function(Dashboard, P)
local T = P.T
local UIManager = P.UIManager
--- 5.6: up to 4 characters of the current chapter, by X-Ray itself, never with
--- anything from beyond the page being read (7.34: see `known`). Runs awake, in the
--- reading preparation; the lock only reads the ready list. Without X-Ray, or without
--- its spoiler functions, shows nothing.
local function shortDesc(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if text == "" then return nil end
    local first = text:match("^(.-[%.!?])%s") or text
    return first
end
--- 5.7: why there are no characters (only in Diagnostics; 5.7.1: on screen,
--- without characters the section disappears).
Dashboard.XRAY_HINTS = {
    no_plugin = "Instale e ative o plugin X-Ray para ver aqui os personagens do capítulo.",
    old_plugin = "Esta versão do X-Ray não informa o que já apareceu no livro; atualize o X-Ray.",
    no_data = "O X-Ray ainda não analisou este livro. Abra o X-Ray e gere a análise.",
    none_yet = "Nenhum personagem apareceu até este ponto do livro.",
}

--- 6.6: the X-Ray module in the reader. The original registers as "xray";
--- the offline version (fork), as "offlinexray". Accepts both.
Dashboard.XRAY_NAMES = { "xray", "offlinexray" }
function Dashboard.xrayModule(ui)
    if type(ui) ~= "table" then return nil end
    for _, name in ipairs(Dashboard.XRAY_NAMES) do
        local ok, x = pcall(function() return ui[name] end)
        if ok and type(x) == "table" then return x, name end
    end
    return nil
end

local function xrayStatus(key, n)
    Dashboard._xray_status = { key = key, n = n, at = os.time() }
end

--- 7.34: X-Ray seen as if set to "spoiler-free", whatever its own setting: in "full
--- book" it calls everyone visible, in their final state. A view on top: X-Ray itself
--- is not changed.
local function spoilerFree(x)
    local ai = type(x.ai_helper) == "table" and x.ai_helper or nil
    local settings = ai and type(ai.settings) == "table" and ai.settings or {}
    return setmetatable({
        ai_helper = setmetatable({ settings = setmetatable({ spoiler_setting = "spoiler_free" }, { __index = settings }) },
            { __index = ai or {} }),
    }, { __index = x }), settings.spoiler_setting == "full_book"
end

--- 7.34: the last page X-Ray says it analysed, or nil. With the letters enlarged the pages
--- are counted again: its place in the text, kept beside it, gives today's number.
local function analysed(ui, x)
    local bd = type(x.book_data) == "table" and x.book_data or {}
    local reach = tonumber(bd.last_fetch_page)
    if not reach or reach < 1 then return nil end
    local doc = ui and ui.document
    if type(bd.last_fetch_xpointer) == "string" and doc and type(doc.getPageFromXPointer) == "function" then
        local ok, n = pcall(doc.getPageFromXPointer, doc, bd.last_fetch_xpointer)
        if ok and tonumber(n) then reach = math.max(reach, tonumber(n)) end
    end
    return reach
end

local function beyond(list, reach)
    for i, c in ipairs(list) do
        if i > 400 then break end
        if type(c) == "table" then
            local g = type(c.visible_from) == "table" and c.visible_from or {}
            if (tonumber(g.page_hint or g.page) or 0) > reach then return true end
            for _, st in ipairs(type(c.states) == "table" and c.states or {}) do
                if type(st) == "table" and (tonumber(st.page_hint) or 0) > reach then return true end
            end
        end
    end
    return false
end

--- 7.34: { name, desc } of `c` with only what is surely from pages already read, or nil.
--- `whole`: the analysis itself stops at or before this page, so all it says was read.
--- Otherwise: a name needs a place in the book, already behind; a text needs to come from
--- an earlier chapter (this one's may have been written with its end in view) and from an
--- analysis that did not read the whole book.
local function known(x, c, chap, page, whole, full)
    local okv, vis = pcall(x.isEntityVisibleAtCurrentPosition, x, c, chap, page)
    if not (okv and vis) then return nil end
    local name = c.name
    if type(x.getDisplayName) == "function" then -- who is only later found out to be someone else
        local okn, n = pcall(x.getDisplayName, x, c, page)
        if okn and type(n) == "string" and n ~= "" then name = n
        elseif c.name_history then return nil end
    end
    local gate = type(c.visible_from) == "table" and c.visible_from or nil
    local states = type(c.states) == "table" and c.states or {}
    -- from the previous books of the series only
    local before = c.source == "series_prior" and not gate and #states == 0
    if whole or before then
        local oks, role, _, desc = pcall(x.resolveEntityState, x, c, chap, page)
        if not oks then return nil end
        return { name = name, desc = shortDesc(desc) or shortDesc(role) }
    end
    local function past(g) local ch = tonumber(g.chapter_index); return ch ~= nil and chap ~= nil and ch < chap end
    local placed, best = false, nil
    if gate then
        placed = tonumber(gate.chapter_index) ~= nil or tonumber(gate.page_hint or gate.page) ~= nil
        -- still the start of the stretch analysed, not where the person appears
        if gate.provisional and not past(gate) then return nil end
    end
    for _, st in ipairs(states) do
        if type(st) == "table" then
            placed = placed or tonumber(st.chapter_index) ~= nil or tonumber(st.page_hint) ~= nil
            if not full and past(st) and (shortDesc(st.description) or shortDesc(st.role))
                and (not best or tonumber(st.chapter_index) >= tonumber(best.chapter_index)) then best = st end
        end
    end
    for _, h in ipairs(type(c.history) == "table" and c.history or {}) do
        placed = placed or type(h) == "table" and tonumber(h.page) ~= nil and tonumber(h.page) <= page
    end
    if not placed then return nil end
    return { name = name, desc = best and (shortDesc(best.description) or shortDesc(best.role)) }
end

function Dashboard:prepareXrayPeople()
    Dashboard._xray_people = nil
    if not self:isReading(true) then return nil end
    local file = self.ui.document and self.ui.document.file
    if not file then return nil end
    Dashboard._xray_status_file = file
    local x = Dashboard.xrayModule(self.ui)
    if not x then xrayStatus("no_plugin"); return nil end
    if type(x.isEntityVisibleAtCurrentPosition) ~= "function" or type(x.resolveEntityState) ~= "function" then
        xrayStatus("old_plugin"); return nil
    end
    if type(x.characters) ~= "table" or #x.characters == 0 then xrayStatus("no_data"); return nil end
    local okp, page = pcall(function() return x:getCurrentDocPage() end)
    page = okp and tonumber(page) or nil
    local okc, chap = pcall(function() return x:getCurrentChapterIndex(page) end)
    chap = okc and tonumber(chap) or nil
    if not page then xrayStatus("none_yet", 0); return nil end -- without the place, nothing is safe
    local view, full = spoilerFree(x)
    local reach = analysed(self.ui, x)
    -- entries placed after what it says it read: it was made with the whole book in view
    if reach and not full and beyond(x.characters, reach) then full = true end
    local whole = not full and reach ~= nil and reach <= page
    -- 5.7.1: this list's chapter (a chapter change redoes it)
    Dashboard._xray_chap_key = self:xrayChapterKey(page) or Dashboard._xray_chap_key
    local cands = {}
    for i, c in ipairs(x.characters) do
        if i > 400 then break end
        if type(c) == "table" and type(c.name) == "string" and c.name ~= "" then
            local k = known(view, c, chap, page, whole, full)
            if k then
                -- the most recent chapter (up to the current one) where it changed
                local score = 0
                for _, l in ipairs({ c.states, c.history }) do
                    if type(l) == "table" then
                        for _, st in ipairs(l) do
                            local ch = type(st) == "table" and tonumber(st.chapter_index or st.chapter)
                            if ch and (not chap or ch <= chap) and ch > score then score = ch end
                        end
                    end
                end
                cands[#cands + 1] = { name = k.name, desc = k.desc, score = score, order = i }
            end
        end
    end
    table.sort(cands, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.order < b.order
    end)
    local list = {}
    for i = 1, math.min(4, #cands) do list[i] = { name = cands[i].name, desc = cands[i].desc } end
    if #list == 0 then xrayStatus("none_yet", 0); return nil end
    xrayStatus("ok", #list)
    -- where the reader is: the chapter title, from KOReader's table of contents
    local where
    pcall(function()
        local t = self.ui.toc and page and self.ui.toc:getTocTitleByPage(page)
        if type(t) == "string" then
            t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
            -- 6.0.2: chapter that in the table of contents is only a number ("1", "12.",
            -- "IV"): "cap. 1", otherwise the number sits loose beside the label
            local num = t:match("^(%d+)%.?$") or Dashboard.romanNumeral(t:match("^([IVXLCDMivxlcdm]+)%.?$"))
            if num then t = string.format(T("cap. %s"), num) end
            if #t > 0 then where = t end -- 7.34: whole: whoever draws it fits it
        end
    end)
    Dashboard._xray_people = { file = file, page = page, pages = Dashboard.docPages(self.ui), list = list, where = where }
    return list
end

function Dashboard.docPages(ui)
    local doc = ui and ui.document
    if not (doc and type(doc.getPageCount) == "function") then return nil end
    local ok, n = pcall(doc.getPageCount, doc)
    return ok and tonumber(n) or nil
end

--- 7.34: the ready list, only if it applies here: made for this book and for a page that
--- was already read. After going back in the book, or with the pages counted again
--- (another font size), nothing until it is redone. From memory.
function Dashboard.xrayReady(plugin, file)
    local p = plugin and plugin._xray_people
    if type(p) ~= "table" or p.file ~= file or type(p.list) ~= "table" or #p.list == 0 then return nil end
    local ui = plugin.ui
    if ui and ui.document and ui.document.file == file and type(ui.getCurrentPage) == "function" then
        local ok, now = pcall(ui.getCurrentPage, ui)
        now = ok and tonumber(now) or nil
        if now and tonumber(p.page) and now < p.page then return nil end
        local n = Dashboard.docPages(ui)
        if n and p.pages and n ~= p.pages then return nil end
    end
    return p
end

--- 6.0.2: title of the chapter of page `page` and how many pages are left in it.
--- Only with the table of contents already built by KOReader (memory): never builds it, nor
--- on lock. A number-only title becomes "cap. N".
function Dashboard:chapterInfo(page)
    local toc = self.ui and self.ui.toc
    if not (toc and type(toc.toc) == "table" and #toc.toc > 0 and tonumber(page)) then return nil end
    local t = toc:getTocTitleByPage(page)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if t == "" then return nil end
    local num = t:match("^(%d+)%.?$") or Dashboard.romanNumeral(t:match("^([IVXLCDMivxlcdm]+)%.?$"))
    if num then t = string.format(T("cap. %s"), num) end
    local left
    if type(toc.getChapterPagesLeft) == "function" then
        local okl, l = pcall(toc.getChapterPagesLeft, toc, page)
        if okl and tonumber(l) and l >= 0 then left = math.floor(l) end
    end
    return t, left, num
end

--[[ 6.6.6: chapter and last highlight stay in memory on reading and on closing
the book. Outside the book (contents and highlights are no longer open), the sleep
screen uses what was saved, if book and page are the same.
Nothing is read from disk on lock. ]]
function Dashboard:rememberReading(page)
    local doc = self.ui and self.ui.document
    local file = doc and doc.file
    if type(file) ~= "string" or require("repouso_digest").isJornal(file) then return end
    page = tonumber(page)
    if not page and self.ui and type(self.ui.getCurrentPage) == "function" then
        local okp, p = pcall(self.ui.getCurrentPage, self.ui)
        page = okp and tonumber(p) or nil
    end
    if page then
        local okc, title, left, num = pcall(self.chapterInfo, self, page)
        if okc and title then
            Dashboard._chapter_memo = { file = file, page = page, title = title, left = left, num = num }
        end
    end
    local ann = self.ui.annotation and self.ui.annotation.annotations
    if type(ann) == "table" then
        local okh, best = pcall(require("repouso_extras").Highlight.latest, ann)
        Dashboard._hl_memo = { file = file, best = okh and best or nil, at = os.time() }
    end
end

--- Outside the book, with the device awake: the current book's last highlight
--- comes from the .sdr (once per book, or hourly).
function Dashboard:prepareBookHighlight()
    local okc, cur = pcall(self.currentAndExclude, self)
    local file = okc and type(cur) == "table" and cur.file or nil
    if not file then return end
    local h = Dashboard._hl_memo
    if h and h.file == file and require("repouso_safe").since(h.at) < 3600 then return end
    local best = require("repouso_extras").Highlight.latestOfFile(file)
    Dashboard._hl_memo = { file = file, best = best, at = os.time() }
end

--- Completes the current book (outside the book) with what stayed in memory.
function Dashboard.applyReadingMemo(book)
    if type(book) ~= "table" or not book.file then return end
    local m = Dashboard._chapter_memo
    if not book.chapter_text and m and m.file == book.file then
        local diff = (tonumber(book.page) and m.page) and (book.page - m.page) or 0
        -- the page computed from the percentage may differ by 1 or 2
        if math.abs(diff) <= 2 then
            book.chapter_text, book.chapter_num = m.title, m.num
            book.chapter_left = m.left and math.max(0, m.left - math.max(0, diff)) or nil
        end
    end
    local h = Dashboard._hl_memo
    if h and h.file == book.file and h.best then book.last_highlight = h.best end
end

--- 6.0.2: the text in capitals if it is a valid Roman numeral ("iv" →
--- "IV"); nil for words with the same letters ("Mil", "Civil", "Lid").
function Dashboard.romanNumeral(s)
    if type(s) ~= "string" or s == "" or #s > 12 then return nil end
    local up = s:upper()
    if not (s == up or s == s:lower()) then return nil end
    -- in lowercase, only i v x l (the "iv", "xii" of books): "mix", "di" and
    -- "mil" are words
    if s ~= up and s:find("[cdm]") then return nil end
    local vals = { I = 1, V = 5, X = 10, L = 50, C = 100, D = 500, M = 1000 }
    local n = 0
    for i = 1, #up do
        local v, nx = vals[up:sub(i, i)], vals[up:sub(i + 1, i + 1)]
        if nx and nx > v then n = n - v else n = n + v end
    end
    if n <= 0 or n > 3999 then return nil end
    local out, m = {}, n
    for _, p in ipairs({ { 1000, "M" }, { 900, "CM" }, { 500, "D" }, { 400, "CD" }, { 100, "C" }, { 90, "XC" },
            { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }) do
        while m >= p[1] do out[#out + 1] = p[2]; m = m - p[1] end
    end
    return table.concat(out) == up and up or nil
end

--- The ready list applies to the book open now (never another book's).
function Dashboard:xrayPeopleFor(mode, template)
    if mode ~= "screensaver" or not self:isReading(true) then return nil end
    -- 6.3: the sleep screen list decides, on all layouts
    if not self:shows("screensaver", "xray") then return nil end
    local file = self.ui and self.ui.document and self.ui.document.file
    local p = file and Dashboard.xrayReady(self, file)
    if not p then return nil end
    return p.list, p.where
end



--- 5.7.1: "file#chapter" key from KOReader's table of contents (nil without contents).
function Dashboard:xrayChapterKey(pageno)
    local file = self.ui and self.ui.document and self.ui.document.file
    local toc = self.ui and self.ui.toc
    if not (file and toc and type(toc.getTocIndexByPage) == "function" and tonumber(pageno)) then return nil end
    local ok, idx = pcall(toc.getTocIndexByPage, toc, tonumber(pageno))
    if not ok or not idx then return nil end
    return file .. "#" .. tostring(idx)
end

--- 5.7.1: on entering a new chapter, redo only the character list
--- (not the whole preparation), 5 s later and with the reader idle. With X-Ray
--- or memory busy, or with preparations paused, leave it for the
--- next page turn.
function Dashboard:checkXrayChapter(pageno)
    if self._xray_chap_fn or Dashboard.quiet_session then return end
    if not self:lockMayShow("xray") then return end
    local key = self:xrayChapterKey(pageno)
    -- 7.34: also when going back within the chapter: the list was made further on
    local ready = Dashboard._xray_people
    local back = ready and tonumber(ready.page) and tonumber(pageno) and tonumber(pageno) < ready.page
    if not key or (key == Dashboard._xray_chap_key and not back) then return end
    self._xray_chap_fn = function()
        self._xray_chap_fn = nil
        if Dashboard._suspended or self._closed then return end
        Dashboard.whenIdle(function()
            if Dashboard._suspended or self._closed or not self:isReading() then return end
            local okb, busy = pcall(Dashboard.othersBusy, self.ui)
            if okb and busy then return end
            -- marked first: without X-Ray, does not retry on every page
            Dashboard._xray_chap_key = key
            pcall(self.prepareXrayPeople, self)
        end)
    end
    UIManager:scheduleIn(5, self._xray_chap_fn)
end

--- Page turns: redo the lock preparation at most every 10 minutes,
--- when the reader is idle (never in the middle of a turn).
function Dashboard:onPageUpdate(pageno)
    if Dashboard._suspended or self._closed then return end
    -- 5.7.1: new chapter: the X-Ray characters follow
    pcall(self.checkXrayChapter, self, pageno)
    if self._warm_reading_fn then return end
    if require("repouso_safe").since(Dashboard._warm_reading_at) < 600 then return end
    self._warm_reading_fn = function()
        self._warm_reading_fn = nil
        Dashboard.whenIdle(function() self:warmReading() end)
    end
    Dashboard._prep_until = math.max(Dashboard._prep_until or 0, os.time() + 45) -- 7.24 (repouso_warm.lua)
    UIManager:scheduleIn(15, self._warm_reading_fn)
end

end
