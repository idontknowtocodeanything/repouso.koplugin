--[[--
Reading: skipped books, weekly and yearly goals and opening a book.
Loaded by main.lua: require("repouso_reading")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Extras = shared.Extras
local InfoMessage = shared.InfoMessage
local UIManager = shared.UIManager
local lfs = require("libs/libkoreader-lfs")
local logger = shared.logger

-- Files to exclude from suggestions and the current book.
--- Books the user asked not to suggest (today / never).
function Dashboard:skippedBooks()
    local out = {}
    for f in pairs(self:getSetting("never_suggest") or {}) do out[f] = true end
    local today = self:getSetting("skip_today")
    if type(today) == "table" and today.day == os.date("%Y-%m-%d") then
        for _, f in ipairs(today.files or {}) do out[f] = true end
    end
    return out
end

function Dashboard:skipBook(file, forever)
    if forever then
        local never = self:getSetting("never_suggest") or {}
        never[file] = true
        self:setSetting("never_suggest", never)
    else
        local day = os.date("%Y-%m-%d")
        local today = self:getSetting("skip_today")
        if type(today) ~= "table" or today.day ~= day then today = { day = day, files = {} } end
        table.insert(today.files, file)
        self:setSetting("skip_today", today)
    end
    -- the new list is computed in the background, without freezing the screen
    BookAdvisor.invalidate()
    self:scheduleWarm(2)
end

function Dashboard:clearNeverSuggest()
    self:setSetting("never_suggest", nil)
    BookAdvisor.invalidate()
end

--- Reading of the last 7 days against 7× the daily goal (kept for 10 min).
function Dashboard:weekGoal(now)
    local goal = tonumber(self:getSetting("daily_goal_min")) or 0
    if goal <= 0 or not self:getSetting("show_stats") or not self:getSetting("show_week_goal") then return nil end
    local c = Dashboard._week_cache
    -- 6.0: on lock, the last value (the database is not opened)
    local locking = require("repouso_safe").locking
    if locking and not (c and c.goal == goal) then
        require("repouso_safe").lockMiss("meta da semana")
        return nil
    end
    if not locking and not (c and now - c.at < 600 and now >= c.at and c.goal == goal) then
        -- 7.28: the 7-day sum already comes with the statistics: the database is not reopened
        local total, at = Extras.Stats.weekTotal(now)
        if not total then
            local ok, wk = pcall(Extras.Stats.week, {})
            total = ok and wk and tonumber(wk.total) or nil
        end
        c = { at = at or now, goal = goal, secs = total }
        Dashboard._week_cache = c
    end
    if not c.secs then return nil end
    return { secs = c.secs, goal_secs = goal * 60 * 7 }
end

--- Books-per-year goal (nil with no goal).
function Dashboard:effectiveYearGoal()
    local goal = tonumber(self:getSetting("year_goal")) or 0
    return goal > 0 and goal or nil
end

--- Books finished in the year against the goal (counted outside lock, 1×/hour).
function Dashboard:yearGoal(now, compute)
    local year = os.date("*t", now).year
    local goal = self:effectiveYearGoal()
    if not goal then return nil end
    local c = Dashboard._year_cache
    local fresh = c and c.year == year and now >= c.at and now - c.at < 3600
    if not fresh and compute then
        local ok, n = pcall(BookAdvisor.finishedThisYear, now)
        c = { at = now, year = year, done = ok and tonumber(n) or (c and c.year == year and c.done) or 0 }
        Dashboard._year_cache = c
    end
    if not (c and c.year == year) then return nil end
    return { year = year, done = c.done, goal = goal }
end

--- 6.1: details of the book being read (SimpleUI quick action and gesture):
--- page, "para terminar", characters and, with AI Assistant, the summary.
function Dashboard:showCurrentBook()
    local file = self.ui and self.ui.document and self.ui.document.file
    if not file then
        local ok, cur = pcall(BookAdvisor.current, self.ui)
        file = ok and type(cur) == "table" and cur.file or nil
    end
    if not file then
        local T = shared.T or function(x) return x end
        UIManager:show(InfoMessage:new{ text = T("Nenhum livro em leitura ainda."), timeout = 3 })
        return nil
    end
    return require("repouso_panels").showBook(self, file, true)
end

--- Opens a book (from the panel or the sleep screen).
function Dashboard:openBook(file)
    Dashboard.diag.last_tap = "abrir " .. tostring(file and file:match("[^/]+$"))
    if not file or lfs.attributes(file, "mode") ~= "file" then
        UIManager:show(InfoMessage:new{ text = require("repouso_i18n").T("Livro não encontrado:\n") .. tostring(file) })
        return
    end
    Dashboard.markBusy(20)
    local ok, err = pcall(function()
        local ReaderUI = require("apps/reader/readerui")
        local reader = ReaderUI.instance
        if reader and reader.document then
            if reader.document.file == file then return end -- already open
            if reader.switchDocument then
                reader:switchDocument(file)
                return
            end
            reader:onClose()
        end
        ReaderUI:showReader(file)
    end)
    if not ok then
        Dashboard.diag.last_error = "abrir livro: " .. tostring(err)
        logger.warn("Repouso: erro ao abrir livro", err)
        UIManager:show(InfoMessage:new{ text = require("repouso_i18n").T("Não foi possível abrir o livro:\n") .. tostring(err) })
    end
end

end
