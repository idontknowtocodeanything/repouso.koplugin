--[[--
7.34.1: the only door to handwriting. Repouso has no drawing screen of its own:
everything opens in Ink Away, in the "Notas do Repouso" notebook (the "Repouso"
folder of its library), and comes back through repouso_handnote_ink.lua.

Of Ink Away it uses functions that are not a documented API (openCanvas, nbGoTo,
nbAddPage, the view's `notebook`): each is checked before the call, and
without it the notebook opens the ordinary way.

Loaded by main.lua: require("repouso_inkaway")(Dashboard, P).
]]
local UIManager = require("ui/uimanager")
local Safe = require("repouso_safe")

return function(Dashboard, P)

local WHY = {
    big = "O caderno \"Notas do Repouso\" ficou grande demais para o Kindle: o que você escrever nele não aparece no "
        .. "Repouso. No Ink Away, mude o nome dele, e outro começa.",
    damaged = "Não deu para ler o caderno \"Notas do Repouso\". Nada foi mudado nele. No Ink Away, mude o nome dele, e "
        .. "outro começa.",
    write = "Não deu para gravar o caderno (disco cheio?). O que já estava lá continua como estava.",
}

local function brief(text) return require("repouso_popup").brief(require("repouso_i18n").T(text)) end

--- 7.6.9: Ink Away (ink-away.koplugin), if installed and enabled: its
--- module on this KOReader screen. The folder may have another name and KOReader
--- changes the `name` ("filemanagerinkaway"): found by the public actions (7.24).
function Dashboard:inkAway()
    local ui = self.ui
    if type(ui) ~= "table" then return nil end
    for _, v in pairs(ui) do
        if type(v) == "table" and v ~= self then
            local ok, hit = pcall(function()
                return Safe.callable(v.onInkAwayOpen) and Safe.callable(v.onInkAwayLibrary)
            end)
            if ok and hit then return v end
        end
    end
    return nil
end

--- The Repouso folder of the Ink Away library, if it exists.
function Dashboard:inkAwayRepousoDir()
    local root = Dashboard.HandnoteLock.inkAwayLibrary() -- 7.11.1: also the folder chosen in Ink Away
    local dir = root and root .. "/Repouso"
    return dir and require("libs/libkoreader-lfs").attributes(dir, "mode") == "directory" and dir or nil
end

--- 7.9: when Ink Away closes and the panel comes back to the front, the Notes
--- page is rebuilt (with the new page). Looks every few seconds (only the window
--- list, in memory), while Ink Away is open (even with one of its windows on
--- top), and gives up after an hour. With the Kindle locked, it just waits.
local EVERY, TRIES = 3, 1200
function Dashboard:watchInkAwayClose()
    if self._ia_watch then UIManager:unschedule(self._ia_watch) end
    local tries = 0
    local function check()
        tries = tries + 1
        if self._closed or tries > TRIES then self._ia_watch = nil; return end
        local open = Dashboard._suspended or Safe.locking
        for _, w in ipairs(UIManager._window_stack or {}) do
            local name = type(w) == "table" and type(w.widget) == "table" and w.widget.name
            if type(name) == "string" and name:lower():find("^ink[_ -]?away") then open = true end
        end
        if open then UIManager:scheduleIn(EVERY, self._ia_watch); return end
        self._ia_watch = nil
        -- 7.13: what you wrote there comes back to Repouso's notes
        local ok, _, failed = pcall(Dashboard.HandnoteLock.pullInk, self, true)
        if self.refreshPanel then pcall(self.refreshPanel, self) end
        if ok and (failed or 0) > 0 then
            pcall(brief, "Uma folha do caderno não pôde vir para o Repouso. Ela continua no Ink Away.")
        end
    end
    self._ia_watch = check
    UIManager:scheduleIn(EVERY, check)
end

-- turns the open notebook to the sheet asked for
local function turnTo(view, page, new)
    local nb = type(view) == "table" and view.notebook
    local pages = type(nb) == "table" and nb.pages
    if type(pages) ~= "table" or type(view.nbGoTo) ~= "function" then return end
    if new then
        local n = #pages
        view:nbGoTo(n)
        local last = pages[n]
        -- a last sheet still blank is already the new one
        if type(last) == "table" and (last.src or #(last.ops or {}) > 0) and type(view.nbAddPage) == "function" then
            view:nbAddPage()
        end
    elseif page then
        for i, p in ipairs(pages) do if type(p) == "table" and p.id == page then view:nbGoTo(i); return end end
    end
end

--- Opens the notebook in Ink Away. `opts.new`: on a new sheet; `opts.id`: on the
--- sheet of that note; `opts.path`: another of its notebooks. Without Ink Away, says so.
local told = {}
function Dashboard:openHandnote(opts)
    opts = type(opts) == "table" and opts or {}
    local ia = self:inkAway()
    if not ia then
        brief("As notas à mão usam o Ink Away. Instale-o ou ligue-o nos plugins do KOReader.")
        return false
    end
    return Safe.call("nota à mão", function()
        if type(ia.openCanvas) ~= "function" then
            -- 7.24: directly, not as an event: KOReader hides the errors of on…
            ia:onInkAwayOpen()
            self:watchInkAwayClose()
            return true
        end
        local HL, why = Dashboard.HandnoteLock, nil
        if opts.path then ia:openCanvas(false, opts.path)
        else
            local function book()
                local ok, path, reason = pcall(HL.inkBook, self)
                if not ok then require("logger").warn("Repouso: Ink Away:", path); return nil, "error" end
                return path, reason
            end
            local path
            path, why = book()
            if why == "none" then -- its folder only exists after it is opened once
                ia:openCanvas()
                path, why = book()
            end
            if why == "damaged" then ia:openCanvas(true) -- the library, where it can be renamed
            elseif path then
                local view = ia:openCanvas(false, path)
                local page = opts.id and HL.inkPage(self, opts.id)
                local ok, err = pcall(turnTo, view, page, opts.new)
                if not ok then require("logger").warn("Repouso: Ink Away:", err) end
            else ia:openCanvas() end
        end
        -- 7.9: back on the panel, the Notes page shows what was opened
        pcall(function()
            require("repouso_vaultnotes").setView(opts.path and "ink:" .. opts.path or opts.id and "hand:" .. opts.id or nil)
        end)
        self:watchInkAwayClose()
        if WHY[why] and not (why == "big" and told.big) then
            told[why] = true
            brief(WHY[why])
        end
        return true
    end)
end

end
