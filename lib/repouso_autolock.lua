--[[--
7.26: "Automatic", the sleep screen layout that picks, at each lock,
one of the existing layouts. The first that fits:
  1. a timed appointment in progress, or starting within 3 hours: Appointment;
  2. an open book: Book, with details or cover only (7.27: `auto_book`; "day": skips to 3);
  3. otherwise, Day (with covers or in bands: the last used). From 20:00 on,
     without today's all-day items: with nothing else today, tomorrow comes first.
Decided only with what is in memory, at assembly time (lock, preview or
snapshot); with the Kindle locked nothing changes by itself. The saved settings are
Day's: an error here, or an earlier version, shows Day.
Loaded by main.lua, after repouso_context and repouso_modes.
]]
return function(Dashboard)
local View = require("repouso_view")

Dashboard.AUTO_SOON = 3 * 3600 -- "in a little while"
Dashboard.AUTO_EVENING = 20 -- the hour when today's all-day has already passed

--- The layout in turn. `day`: the chosen Day ("sheet" or "full").
--- focusEvents is what draws Appointment: decided by what it would show.
--- `book`: the open book layout. Also returns why (for Diagnostics).
function Dashboard.autoPick(events, now, reading, day, book)
    local first = (View.focusEvents(events, now, 2) or {})[1]
    if first and not first.all_day and first.start <= now + Dashboard.AUTO_SOON then
        return "agenda", (first.start <= now and "compromisso em andamento, desde " or "compromisso às ")
            .. os.date("%H:%M", first.start)
    end
    if reading and book ~= day then return book or "reading", "livro aberto" end
    return day, reading and "livro aberto, com \"o Dia\" escolhido" or "nenhum compromisso em até 3 h nem livro aberto"
end

--- 7.27: what Automatic shows with a book open: "reading", "cover" or Day.
function Dashboard:autoBook()
    local v = self:getSetting("auto_book")
    if v == "day" then return self:lockBaseMode() end
    return v == "cover" and "cover" or "reading"
end

--- 7.27: near midnight, "1 day ahead" must also see the small hours (and, at night, tomorrow).
local function daysAhead(self, now)
    local days = tonumber(self:getSetting("days_ahead")) or 7
    return os.date("*t", now).hour >= Dashboard.AUTO_EVENING and math.max(2, days) or days
end

--- The Day agenda at night: today's all-day items leave (due tasks
--- stay); what continues tomorrow moves to tomorrow.
function Dashboard.autoEvening(events, now)
    local d = os.date("*t", now)
    if d.hour < Dashboard.AUTO_EVENING then return events end
    local tomorrow = os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 }
    local today, later = {}, {}
    for _, e in ipairs(events or {}) do
        if (e.start or 0) >= tomorrow then
            later[#later + 1] = e
        elseif not e.all_day or e.is_task then
            today[#today + 1] = e
        elseif (e.finish or e.start) > tomorrow then
            -- (`whole`: tapping opens the appointment with its dates)
            table.insert(later, 1, setmetatable({ start = tomorrow, whole = e }, { __index = e }))
        end
    end
    for _, e in ipairs(later) do today[#today + 1] = e end
    return today
end

--- The layout that applies now, with the in-memory data. Any error: Day.
function Dashboard:autoLockKey(now)
    local day = self:lockBaseMode()
    local ok, key, why = pcall(function()
        local events = {}
        if self:sectionEnabled("agenda") then
            local urls, labels = self:calendarUrls()
            local days = daysAhead(self, now)
            events = require("repouso_calendarstore").upcoming(self:icsDir(), urls, days, now, labels)
            events = self:filterCalendars(self:dropSyncedEvents(events), now)
            events = self:withTaskEvents(events, now, now + Dashboard.AUTO_SOON, now)
        end
        return Dashboard.autoPick(events, now, self:isReading(true), day, self:autoBook())
    end)
    if not ok then require("logger").warn("Repouso: tela de descanso automática:", key) end
    return ok and key or day, ok and why or "erro ao escolher"
end

local build = Dashboard.buildContext
--- The screen data with another layout's settings (`key`; nil: the saved ones), saving nothing.
local function buildAs(self, key, now)
    local over = key and Dashboard.lockSettings(key) or {}
    over.days_ahead = daysAhead(self, now)
    local own, base = rawget(self, "getSetting"), self.getSetting
    self._lock_over = over
    self.getSetting = function(p, k)
        if over[k] ~= nil then return over[k] end
        return base(p, k)
    end
    local ok, ctx = pcall(build, self, "screensaver")
    self.getSetting, self._lock_over = own, nil
    if not ok then error(ctx, 0) end
    return ctx
end

--- (`_auto_key`: the snapshot asks for one layout at a time)
function Dashboard:buildContext(mode)
    if mode ~= "screensaver" or self:currentMode("lock") ~= "smart" then return build(self, mode) end
    local now = os.time()
    local key = self._auto_key
    if not key then
        local why
        key, why = self:autoLockKey(now)
        Dashboard.diag.auto_lock, Dashboard.diag.auto_why, Dashboard.diag.auto_at = key, why, now
    end
    if key ~= self:lockBaseMode() then
        local ok, ctx = pcall(buildAs, self, key, now)
        if ok then return ctx end
        require("logger").warn("Repouso: tela de descanso automática:", ctx)
        if not self._auto_key then
            Dashboard.diag.auto_lock, Dashboard.diag.auto_why = self:lockBaseMode(), "erro no modelo escolhido"
        end
    end
    local ctx = buildAs(self, nil, now)
    local ok, events = pcall(Dashboard.autoEvening, ctx.events, ctx.now or now)
    if ok then ctx.events = events end
    return ctx
end

--- The lock snapshot (awake): leaves in memory what each layout that may
--- show will use; Day last, with its covers.
function Dashboard:lockSnapshotContext()
    if self:currentMode("lock") ~= "smart" then return self:buildContext("screensaver") end
    local keys = { "agenda", self:lockBaseMode() }
    local book = self:autoBook()
    if self:isReading(true) and book ~= keys[2] then table.insert(keys, 2, book) end
    local ok, ctx
    for _, key in ipairs(keys) do
        self._auto_key = key
        ok, ctx = pcall(self.buildContext, self, "screensaver")
    end
    self._auto_key = nil
    if not ok then error(ctx, 0) end
    return ctx
end

--- Can the sleep screen show this part (in some of the layouts)? For the preparations.
function Dashboard:lockMayShow(key)
    if self:shows("screensaver", key) then return true end
    if self:currentMode("lock") ~= "smart" or not self:sectionEnabled(key) then return false end
    for _, k in ipairs((Dashboard.MODE_BY_KEY[self:autoBook()] or {}).lock or {}) do if k == key then return true end end
    return false
end

--- 7.27: for Diagnostics: what Automatic chose last, and why.
function Dashboard:autoLockText()
    if self:currentMode("lock") ~= "smart" then return nil end
    local d = Dashboard.diag
    local m = Dashboard.MODE_BY_KEY[d.auto_lock or ""]
    if not m then return "ainda não escolheu" end
    return string.format("%s, às %s (%s)", Dashboard.modeFullName(m), os.date("%H:%M", d.auto_at or os.time()),
        d.auto_why or "?")
end

---------------------------------------------------------------- 7.27: the menu
Dashboard.AUTO_BOOK = { { "reading", "Com detalhes" }, { "cover", "Só a capa" }, { "day", "O Dia" } }
Dashboard.AUTO_DAY = { { "sheet", "Em faixas" }, { "full", "Com capas" } }

function Dashboard:autoBookKey()
    local v = self:getSetting("auto_book")
    return (v == "cover" or v == "day") and v or "reading"
end
--- The sleep screen's Day: Automatic's, or the fixed layout if it is a Day (otherwise, nil).
function Dashboard:lockDayKey()
    local k = self:lockBaseMode()
    return (k == "sheet" or k == "full") and k or nil
end
function Dashboard:setAutoBook(v)
    self:setSetting("auto_book", v)
    self:applyModes()
end
function Dashboard:setLockDay(k)
    if self:currentMode("lock") ~= "smart" then self:applyMode(k, nil, "lock"); return end
    self:setSetting("auto_day", k)
    self:applyModes()
end
--- 7.28: the Always the same layouts. Day is just one: bands or covers is chosen in the
--- Day line (here, the last used applies).
function Dashboard:fixedList()
    local out, day, cur = {}, nil, self:currentMode("lock")
    for _, m in ipairs(self:modeList("lock")) do
        if m.family ~= "day" and m.key ~= "smart" then
            out[#out + 1] = { key = m.key, model = m, on = cur == m.key }
        elseif m.family == "day" and not day then
            day = { day = true, on = cur == "sheet" or cur == "full" }
            day.key = day.on and cur or self:lastLockDay()
            day.model = Dashboard.MODE_BY_KEY[day.key]
            out[#out + 1] = day
        end
    end
    return out
end
--- A layout's name in Always the same ("Day", "Book · Cover only"...).
function Dashboard.fixedName(m, T)
    return m.family == "day" and (T and T("Dia") or "Dia") or Dashboard.modeFullName(m, T)
end
local function nameOf(list, key)
    for _, o in ipairs(list) do if o[1] == key then return o[2] end end
end
--- The three lines below Automatic: { name, value }, already translated.
function Dashboard:autoLines()
    local T = require("repouso_i18n").T
    local cur = self:currentMode("lock")
    local fixed = cur ~= "smart" and Dashboard.MODE_BY_KEY[cur or ""]
    local day = nameOf(Dashboard.AUTO_DAY, self:lockDayKey())
    return { { T("Livro aberto"), T(nameOf(Dashboard.AUTO_BOOK, self:autoBookKey())) },
        { T("Dia"), day and T(day) or "—" },
        { T("Sempre o mesmo"), fixed and Dashboard.fixedName(fixed, T) or T("não") } }
end

--- The "Sleep screen layout" menu: Automatic, its two settings and the
--- fixed layout (before, the eight layouts in a single list).
function Dashboard:lockModeItems()
    local T = require("repouso_i18n").T
    local function smart() return self:currentMode("lock") == "smart" end
    local function line(n) return function() local l = self:autoLines()[n]; return l[1] .. ": " .. l[2] end end
    local function radios(list, get, put)
        local out = {}
        for _, o in ipairs(list) do
            out[#out + 1] = { radio = true, text = o[2], checked_func = function() return get() == o[1] end,
                callback = function() put(o[1]); self:refreshOpenPanel() end }
        end
        return out
    end
    local BY_KEY = Dashboard.MODE_BY_KEY
    local on = self:toggle("screensaver_enabled")
    -- 7.24: the sleep screen switch is on its first line
    on.text = "Usar como tela de descanso"
    on.help_text = "Ao bloquear, mostra a tela de descanso do Repouso no lugar da imagem do KOReader."
    on.separator = true
    -- (what does not apply now does not show; switching rebuilds the list at once)
    local out = { on,
        { radio = true, text = T("Automática") .. " · " .. T("o mais útil na hora"), help_text = BY_KEY.smart.lock_text,
            checked_func = smart, callback = function(tm)
                self:applyMode("smart", nil, "lock")
                self:refreshOpenPanel()
                if tm and tm.updateItems then tm.item_table = Dashboard.dressMenu(self:lockModeItems()); tm:updateItems() end
            end },
        smart() and { text_func = line(1), enabled_func = smart,
            help_text = "O que a Automática mostra quando você bloqueia com um livro aberto.",
            sub_item_table_func = function()
                return radios(Dashboard.AUTO_BOOK, function() return self:autoBookKey() end,
                    function(k) self:setAutoBook(k) end)
            end },
        self:lockDayKey() and { text_func = line(2), enabled_func = function() return self:lockDayKey() ~= nil end,
            help_text = "O desenho do Dia e o que aparece nele.",
            sub_item_table_func = function()
                local out = radios(Dashboard.AUTO_DAY, function() return self:lockDayKey() end,
                    function(k) self:setLockDay(k) end)
                out[#out].separator = true
                out[#out + 1] = self:dayPartsItem("lock")
                return out
            end },
        { text_func = line(3),
            help_text = "Um modelo só, a qualquer hora. Para voltar atrás, escolha Automática.",
            sub_item_table_func = function()
                local out = {}
                for i, f in ipairs(self:fixedList()) do
                    out[i] = { radio = true, text = Dashboard.fixedName(f.model, T),
                        help_text = Dashboard.modeText(f.model, "lock"),
                        checked_func = function()
                            local cur = self:currentMode("lock")
                            if f.day then return cur == "sheet" or cur == "full" end
                            return cur == f.key
                        end,
                        callback = function()
                            self:applyMode(f.day and (self:lockDayKey() or self:lastLockDay()) or f.key, nil, "lock")
                            self:refreshOpenPanel()
                        end }
                end
                return out
            end } }
    local items = {}
    for n = 1, 5 do if out[n] then items[#items + 1] = out[n] end end
    -- (on returning from Always the same, KOReader rebuilds this list)
    items.needs_refresh = true
    items.refresh_func = function() return Dashboard.dressMenu(self:lockModeItems()) end
    return items
end
end
