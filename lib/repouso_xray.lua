--[[--
Chapter characters (X-Ray) and the current chapter (6.1: moved out of main.lua).
Loaded by main.lua: require("repouso_xray")(Dashboard, P).
]]
return function(Dashboard, P)
local T = P.T
local UIManager = P.UIManager
--- 5.6: up to 3 characters of the current chapter, by X-Ray itself (only what
--- it would already show at this position: no spoilers). Runs awake, in the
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

--- Cuts a text to `n` characters (whole UTF-8), with "…" at the end.
function Dashboard.cutText(t, n)
    local chars = {}
    for ch in tostring(t):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = ch
        if #chars > n then break end
    end
    if #chars <= n then return table.concat(chars) end
    return (table.concat(chars, "", 1, n - 1):gsub(" $", "")) .. "…"
end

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
    -- 5.7.1: this list's chapter (a chapter change redoes it)
    Dashboard._xray_chap_key = self:xrayChapterKey(page) or Dashboard._xray_chap_key
    local cands = {}
    for i, c in ipairs(x.characters) do
        if i > 400 then break end
        if type(c) == "table" and type(c.name) == "string" and c.name ~= "" then
            local okv, vis = pcall(x.isEntityVisibleAtCurrentPosition, x, c, chap, page)
            if okv and vis then
                local oks, role, _, desc = pcall(x.resolveEntityState, x, c, chap, page)
                if oks then
                    -- the most recent chapter (up to the current one) where it changed
                    local score = 0
                    for _, list in ipairs({ c.states, c.history }) do
                        if type(list) == "table" then
                            for _, st in ipairs(list) do
                                local ch = type(st) == "table" and tonumber(st.chapter_index or st.chapter)
                                if ch and (not chap or ch <= chap) and ch > score then score = ch end
                            end
                        end
                    end
                    cands[#cands + 1] = { name = c.name, desc = shortDesc(desc) or shortDesc(role),
                        score = score, order = i }
                end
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
    -- where the reader is: the chapter title (short), from KOReader's table of contents
    local where
    pcall(function()
        local t = self.ui.toc and page and self.ui.toc:getTocTitleByPage(page)
        if type(t) == "string" then
            t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
            -- 6.0.2: chapter that in the table of contents is only a number ("1", "12.",
            -- "IV"): "cap. 1", otherwise the number sits loose beside the label
            local num = t:match("^(%d+)%.?$") or Dashboard.romanNumeral(t:match("^([IVXLCDMivxlcdm]+)%.?$"))
            if num then t = string.format(T("cap. %s"), num) end
            if #t > 0 then where = Dashboard.cutText(t, 22) end
        end
    end)
    Dashboard._xray_people = { file = file, page = page, list = list, where = where }
    return list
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
    local p = Dashboard._xray_people
    local file = self.ui and self.ui.document and self.ui.document.file
    if not p or not file or p.file ~= file then return nil end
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
    if not key or key == Dashboard._xray_chap_key then return end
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
