--[[--
Leitura: livros pulados, metas da semana e do ano e abrir um livro.
Carregado por main.lua: require("repouso_reading")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Extras = shared.Extras
local InfoMessage = shared.InfoMessage
local UIManager = shared.UIManager
local lfs = require("libs/libkoreader-lfs")
local logger = shared.logger

-- Arquivos a excluir das sugestões e o livro atual.
--- Livros que o usuário pediu para não sugerir (hoje / nunca).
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
    -- a lista nova é calculada em segundo plano, sem travar a tela
    BookAdvisor.invalidate()
    self:scheduleWarm(2)
end

function Dashboard:clearNeverSuggest()
    self:setSetting("never_suggest", nil)
    BookAdvisor.invalidate()
end

--- Leitura dos últimos 7 dias contra 7× a meta diária (guardada por 10 min).
function Dashboard:weekGoal(now)
    local goal = tonumber(self:getSetting("daily_goal_min")) or 0
    if goal <= 0 or not self:getSetting("show_stats") or not self:getSetting("show_week_goal") then return nil end
    local c = Dashboard._week_cache
    -- 6.0: no bloqueio, o último valor (o banco não é aberto)
    local locking = require("repouso_safe").locking
    if locking and not (c and c.goal == goal) then
        require("repouso_safe").lockMiss("meta da semana")
        return nil
    end
    if not locking and not (c and now - c.at < 600 and now >= c.at and c.goal == goal) then
        local ok, wk = pcall(Extras.Stats.week, {})
        c = { at = now, goal = goal, secs = ok and wk and tonumber(wk.total) or nil }
        Dashboard._week_cache = c
    end
    if not c.secs then return nil end
    return { secs = c.secs, goal_secs = goal * 60 * 7 }
end

--- Meta de livros do ano: a do Repouso; em 0, a do Reading Insights (se ligado).
-- Devolve meta, origem ("repouso" | "ri") ou nil sem meta.
function Dashboard:effectiveYearGoal(year)
    local goal = tonumber(self:getSetting("year_goal")) or 0
    if goal > 0 then return goal, "repouso" end
    if self:getSetting("reading_insights") ~= false then
        local ok, g = pcall(function() return require("repouso_ri").yearGoal(year) end)
        if ok and g then return g, "ri" end
    end
    return nil
end

--- Livros terminados no ano contra a meta (contados fora do bloqueio, 1×/hora).
function Dashboard:yearGoal(now, compute)
    local year = os.date("*t", now).year
    local goal = self:effectiveYearGoal(year)
    if not goal then return nil end
    local c = Dashboard._year_cache
    local fresh = c and c.year == year and now >= c.at and now - c.at < 3600
    if not fresh and compute then
        -- com o Reading Insights, o mesmo número que ele mostra (cache dele, só leitura)
        local ok, n
        if self:getSetting("reading_insights") ~= false then
            ok, n = pcall(function() return require("repouso_ri").finishedCount(year) end)
            if not (ok and tonumber(n)) then ok, n = nil, nil end
        end
        if not ok then ok, n = pcall(BookAdvisor.finishedThisYear, now) end
        c = { at = now, year = year, done = ok and tonumber(n) or (c and c.year == year and c.done) or 0 }
        Dashboard._year_cache = c
    end
    if not (c and c.year == year) then return nil end
    return { year = year, done = c.done, goal = goal }
end

--- 6.1: detalhes do livro em leitura (ação rápida do SimpleUI e gesto):
--- página, "para terminar", personagens e, com o AI Assistant, o resumo.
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

--- Abre um livro (a partir do painel ou da tela de descanso).
function Dashboard:openBook(file)
    Dashboard.diag.last_tap = "abrir " .. tostring(file and file:match("[^/]+$"))
    if not file or lfs.attributes(file, "mode") ~= "file" then
        UIManager:show(InfoMessage:new{ text = "Livro não encontrado:\n" .. tostring(file) })
        return
    end
    Dashboard.markBusy(20)
    local ok, err = pcall(function()
        local ReaderUI = require("apps/reader/readerui")
        local reader = ReaderUI.instance
        if reader and reader.document then
            if reader.document.file == file then return end -- já está aberto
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
        UIManager:show(InfoMessage:new{ text = "Não foi possível abrir o livro:\n" .. tostring(err) })
    end
end

end
