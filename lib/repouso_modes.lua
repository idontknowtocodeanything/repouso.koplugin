--[[--
7.0: modes. Each mode decides what appears on the sleep screen and on the panel
(the layout, the sections and the order). It is Repouso's main choice: it replaces
the section lists, each layout's options and the layout by time of day.
Choosing a mode saves its settings all at once (Dashboard:applyMode); the
rest of the plugin keeps reading the same settings as before.
Loaded by main.lua: require("repouso_modes")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Safe = shared.Safe

-- sections each screen shows; the rest is hidden on it
local ALL = {
    "weather",
    "agenda",
    "week",
    "tasks",
    "books",
    "stats",
    "week_goal",
    "year_goal",
    "quote",
    "cards",
    "xray",
    "plugins",
    "almanac",
    "handnote",
}

-- panels common to more than one mode
local PANEL_FULL = { "weather", "agenda", "week", "tasks", "books", "stats", "year_goal", "quote", "cards", "plugins" }
-- 7.4: reading layouts do not repeat the weather block at the top: the weather
-- goes on a short line next to the date ("22° · cloudy"); the big block stays
-- in Complete and Agenda, where it helps plan the day
local PANEL_READING = { "agenda", "books", "stats", "year_goal", "quote", "cards", "plugins" }

Dashboard.MODES = {
    {
        -- 7.8: Complete is the Day with covers (and so is Custom: the sections
        -- chosen in Day with covers sections)
        key = "full",
        family = "day",
        summary = "o dia com capas, estatísticas e as seções que você escolher",
        name = "Com capas",
        lock_text = "relógio, clima, agenda, tarefas, livros com capa e o grifo do dia (as seções você escolhe)",
        panel_text = "clima, agenda e semana, tarefas, livros, sua leitura e grifo do dia (as seções você escolhe)",
        lock = { "weather", "agenda", "tasks", "books", "week_goal", "year_goal", "quote", "xray", "handnote" },
        panel = PANEL_FULL,
        set = { lock_template = "full", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
    {
        key = "reading",
        family = "book",
        summary = "o livro aberto no descanso; livros e sua leitura no painel",
        name = "Livro",
        lock_text = "o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens",
        panel_text = "livros em cima, sua leitura em barras, grifo do dia e agenda; o clima numa linha junto da data "
            .. "(sem tarefas)",
        lock = { "weather", "agenda", "books", "quote", "xray" },
        panel = PANEL_READING,
        set = { lock_template = "reading", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "agenda",
        family = "focus",
        summary = "compromissos em destaque; tarefas e agenda no painel",
        name = "Compromisso",
        lock_text = "data, clima e os próximos compromissos em letra grande",
        panel_text = "tarefas em destaque, agenda e semana, clima (sem livros nem estatísticas)",
        lock = { "weather", "agenda", "tasks" },
        panel = { "weather", "agenda", "week", "tasks" },
        set = {
            lock_template = "minimal",
            lock_agenda_focus = true,
            section_order = "agenda",
            panel_focus = "tasks",
            side_tasks = false,
        },
    },
    {
        key = "cover", family = "book", summary = "a capa do livro aberto, grande", name = "Só a capa",
        lock_text = "a capa do livro aberto, grande, com o progresso",
        panel_text = "a capa do livro aberto, grande, com o progresso (as outras páginas continuam)",
        lock = { "books" },
        panel = PANEL_READING,
        set = { lock_template = "cover", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.3: the name read is "Highlight" (the key is still "calm")
        key = "calm", family = "focus", summary = "um trecho grifado grande", name = "Grifo",
        lock_text = "um trecho grifado grande, com a data e o clima",
        panel_text = "um trecho grifado grande, com a data e o clima numa linha",
        lock = { "weather", "quote" },
        panel = { "agenda", "books", "quote" },
        set = { lock_template = "quote", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.6.0: the EinkDashboard layout: bands with rules, big clock.
        -- 7.8: Day merges Folha, Complete, Almanac and Custom:
        -- the bands turn on and off in Day bands (custom_lock, custom_panel)
        key = "sheet",
        family = "day",
        summary = "o dia em faixas: relógio, clima, agenda, tarefas e o que você ligar",
        name = "Em faixas",
        lock_text = "o dia em faixas separadas por traços: relógio grande, clima, agenda, tarefas e, se você ligar, "
            .. "sol e lua, o livro, o grifo ou a nota à mão",
        panel_text = "a página Hoje nas mesmas faixas; as outras páginas continuam",
        lock = { "weather", "agenda", "tasks", "quote" },
        panel = {
            "weather",
            "agenda",
            "tasks",
            "quote",
            "week",
            "books",
            "stats",
            "year_goal",
            "cards",
            "plugins",
        },
        set = {
            lock_template = "sheet",
            locked_clock = "clock",
            section_order = "agenda",
            panel_focus = "normal",
            side_tasks = false,
        },
    },
    {
        -- 7.6.5: the EinkDashboard month calendar
        key = "month",
        family = "calendar",
        summary = "o mês inteiro na grade, com os próximos compromissos",
        name = "Mês",
        lock_text = "o mês na grade (hoje cheio, um ponto nos dias com compromisso), a contagem regressiva e os "
            .. "próximos compromissos",
        panel_text = "a página Hoje com o calendário do mês; as outras páginas continuam",
        lock = { "weather", "agenda" },
        panel = PANEL_FULL,
        set = { lock_template = "month", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.7: the newest page of the handwritten notes, large (Repouso's or an
        -- image exported from Ink Away)
        key = "handnote", family = "focus", summary = "a nota à mão mais nova, grande", name = "Nota à mão",
        lock_text = "a página mais nova das notas à mão, grande, com a data, a hora e o clima",
        panel_text = "a página mais nova das notas à mão, grande, na página Hoje; tocar abre a nota",
        lock = { "weather", "handnote" },
        panel = PANEL_FULL,
        set = { lock_template = "handnote", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
}
local BY_KEY = {}
for _, m in ipairs(Dashboard.MODES) do BY_KEY[m.key] = m end
Dashboard.MODE_BY_KEY = BY_KEY
-- 7.26: "Automatic" (sleep screen only; repouso_autolock.lua). Not in
-- MODES: it is not a design, it picks among the others. Unrelated to the old
-- "auto", which changed with the time: that name still means Day with covers.
BY_KEY.smart = {
    key = "smart",
    name = "Automática",
    lock_text = "a cada bloqueio, o mais útil: o compromisso até 3 h antes, o livro aberto ou o dia (à noite, amanhã)",
}
--- 7.8: the modes that became Day (the old names still work)
-- (7.10.2: Life was removed; 7.16: so was "auto", which changed with the time)
Dashboard.MODE_ALIAS = { almanac = "sheet", custom = "full", life = "month", auto = "full" }
local ALIAS = Dashboard.MODE_ALIAS
local function norm(k) return ALIAS[k] or k end
--- 7.8: the four menu families (and the variants of each)
Dashboard.MODE_FAMILIES = {
    { key = "day", name = "Dia", modes = { "sheet", "full" } },
    { key = "book", name = "Livro", modes = { "reading", "cover" } },
    { key = "focus", modes = { "calm", "agenda", "handnote" } }, -- (7.26: each with just its own name)
    { key = "calendar", name = "Calendário", modes = { "month" } },
}
local FAMILY_NAME = {}
for _, f in ipairs(Dashboard.MODE_FAMILIES) do FAMILY_NAME[f.key] = f.name end
Dashboard.FAMILY_NAME = FAMILY_NAME
--- "Book · Cover only"; "Day" (`T` translates)
function Dashboard.modeFullName(m, T)
    T = T or function(x) return x end
    local fam = m and m.family and FAMILY_NAME[m.family]
    if not m then return "" end
    -- 7.24: a single-layout family carries only its name ("Calendar")
    if not fam or fam == m.name or m.family == "calendar" then return T(fam or m.name) end
    return T(fam) .. " · " .. T(m.name)
end
--- 7.26: layouts something else already covers, per screen: listed only for those
--- using them (and they keep working). Appointment: Automatic shows it at the right
--- time. On the panel, the single-item ones: the Notes tab, the book and highlight of Day
--- (7.27: and the agenda and month, which are in Day and in the Week tab).
Dashboard.MODE_COVERED = { lock = { agenda = true }, panel = { cover = true, calm = true, handnote = true,
    agenda = true, month = true } }
--- The layouts to offer on a screen, in menu order.
function Dashboard:modeList(screen)
    local cur, covered = self:currentMode(screen), Dashboard.MODE_COVERED[screen] or {}
    local out = { screen == "lock" and BY_KEY.smart or nil }
    for _, fam in ipairs(Dashboard.MODE_FAMILIES) do
        for _, k in ipairs(fam.modes) do
            if k == cur or not covered[k] then out[#out + 1] = BY_KEY[k] end
        end
    end
    return out
end
-- 7.8: the Day bands and what the panel always has on the other pages
Dashboard.DAY_BANDS = { "weather", "agenda", "tasks", "almanac", "books", "quote", "handnote" }
local PANEL_EXTRAS = { "week", "stats", "year_goal", "cards", "plugins" }

-- 7.6.8: Custom reads the chosen sections (custom_lock, custom_panel)
-- and the order (custom_order); `get`: reads a setting. Known lists only.
local VALID = {}
for _, k in ipairs(ALL) do VALID[k] = true end
local function cleanList(v)
    if type(v) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, k in ipairs(v) do if VALID[k] and not seen[k] then seen[k] = true; out[#out + 1] = k end end
    return out
end
local DAY_LOCK0, DAY_PANEL0 = BY_KEY.sheet.lock, BY_KEY.sheet.panel
local FULL_LOCK0, FULL_PANEL0 = BY_KEY.full.lock, BY_KEY.full.panel
--- 7.6.8/7.8: the Day with covers sections (custom_lock, custom_panel, the order
--- in custom_order: it was Custom) and the Day in bands bands
--- (day_lock, day_panel). On the Day in bands panel, the other pages
--- (week, statistics, cards...) always stay.
function Dashboard.loadCustom(get)
    local f = BY_KEY.full
    local fl, fp = cleanList(get("custom_lock")), cleanList(get("custom_panel"))
    local order = get("custom_order") == "books" and "books" or "agenda"
    local fsig = table.concat(fl or {}, ",") .. "|" .. table.concat(fp or {}, ",") .. "|" .. order
    if f._sig ~= fsig then
        f._sig = fsig
        f.lock, f.panel = fl or FULL_LOCK0, fp or FULL_PANEL0
        f.set.section_order = order
    end
    local m = BY_KEY.sheet
    local l, p = cleanList(get("day_lock")), cleanList(get("day_panel"))
    local sig = table.concat(l or {}, ",") .. "|" .. table.concat(p or {}, ",")
    if m._sig == sig then return f end
    m._sig = sig
    m.lock = l or DAY_LOCK0
    if p then
        local out, seen = {}, {}
        for _, k in ipairs(p) do out[#out + 1] = k; seen[k] = true end
        for _, k in ipairs(PANEL_EXTRAS) do if not seen[k] then out[#out + 1] = k end end
        if seen.books == nil then
            -- the Books page stays on the panel; it is the book band that leaves Today
            out[#out + 1] = "books"
            m.panel_no_book_band = true
        else
            m.panel_no_book_band = nil
        end
        m.panel = out
    else
        m.panel, m.panel_no_book_band = DAY_PANEL0, nil
    end
    return f
end

-- the two screens and each one's mode setting
local SCREENS = { "lock", "panel" }
local MODE_SETTING = { lock = "mode_lock", panel = "mode_panel" }
local function screensOf(screen)
    if screen == nil or screen == "both" then return SCREENS end
    return { screen }
end

-- settings only modes change (those a mode does not list go back to default)
local MODE_KEYS = {
    "lock_template",
    "lock_agenda_focus",
    "lock_section_order",
    "section_order",
    "panel_focus",
    "side_tasks",
    "lock_side_tasks",
    "screensaver_today_only",
    "panel_stats_style",
    "weather_graph",
    "show_tomorrow",
    "locked_clock",
    "show_today_line",
}
Dashboard.MODE_KEYS = MODE_KEYS
-- those that apply only to the sleep screen (they come from its mode)
local LOCK_KEYS = { lock_template = true, lock_agenda_focus = true, lock_section_order = true,
    lock_side_tasks = true, screensaver_today_only = true, locked_clock = true }
local MODE_DEFAULTS = {
    lock_agenda_focus = false,
    screensaver_today_only = false,
    panel_stats_style = "bars",
    weather_graph = true,
    show_tomorrow = false,
    locked_clock = "lock",
    show_today_line = true,
}


local function set(list)
    local t = {}
    for _, k in ipairs(list or {}) do t[k] = true end
    return t
end

--- Several settings at once, writing the file only once (a mode writes
--- about 30). Dashboard.NIL deletes the setting.
Dashboard.NIL = Dashboard.NIL or {}
--- 7.1: timestamps (last fetch, last check...) that need not go to disk
--- right away: they stay in memory and are written together, once, a few
--- minutes later (or on leaving KOReader). If KOReader closes before that,
--- the worst that happens is fetching once more.
Dashboard.SOFT_DELAY = 300
function Dashboard:setSoft(key, value)
    local st = Dashboard._store()
    if value == nil then st:delSetting(key) else st:saveSetting(key, value) end
    Dashboard._soft_dirty = true
    Dashboard.softLater(Dashboard.SOFT_DELAY)
end

--- Schedules writing what is pending (one at a time).
function Dashboard.softLater(secs)
    if Dashboard._soft_fn then return end
    Dashboard._soft_fn = function() Dashboard._soft_fn = nil; Dashboard.flushSoft() end
    require("ui/uimanager"):scheduleIn(secs, Dashboard._soft_fn)
end

--- Writes what is pending. With the Kindle locking, waits for wake-up
--- (`force`: on leaving KOReader, writes anyway).
function Dashboard.flushSoft(force)
    if not Dashboard._soft_dirty then return false end
    if not force and (Safe.locking or Dashboard._suspended) then
        Dashboard.softLater(60)
        return false
    end
    return Dashboard.saveStore(Dashboard._store())
end

function Dashboard:setSettings(t)
    local st = Dashboard._store()
    for k, v in pairs(t) do
        if v == Dashboard.NIL then st:delSetting(k) else st:saveSetting(k, v) end
    end
    Dashboard.saveStore(st) -- what was pending goes along
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
end

--- The mode in use on a screen (`screen`: "lock" or "panel"; nil = panel).
function Dashboard:currentMode(screen)
    local k = norm(self:getSetting(MODE_SETTING[screen or "panel"] or "mode_panel"))
    if k == "smart" and screen ~= "lock" then return nil end
    return BY_KEY[k] and k or nil
end

--- 7.26: the layout whose settings are saved for the sleep screen. In
--- Automatic, the Day used last (initially, the panel's).
local function dayKey(k) return (k == "sheet" or k == "full") and k or nil end
function Dashboard:lockBaseMode()
    local k = self:currentMode("lock")
    if k ~= "smart" then return k or "full" end
    return self:lastLockDay()
end
--- The Day used last on the sleep screen (initially, the panel's).
function Dashboard:lastLockDay()
    return dayKey(self:getSetting("auto_day")) or dayKey(self:currentMode("panel")) or "full"
end

--- 7.26: only a layout's sleep screen settings (nothing is saved).
function Dashboard.lockSettings(key)
    local out = Dashboard.modeSettings(BY_KEY[key])
    local lock = { hide_on_lock = out.hide_on_lock }
    for k in pairs(LOCK_KEYS) do if out[k] ~= Dashboard.NIL then lock[k] = out[k] end end
    return lock
end

-- turns on the general option of listed sections (on only if some screen shows it)
local function addMasters(out, list)
    for _, s in ipairs(Dashboard.SECTIONS or {}) do
        if s.master and list[s.key] then out[s.master] = true end
    end
end

--- The settings of one mode on the sleep screen (`m`) and another on the panel
--- (`p`, initially the same): key -> value table; Dashboard.NIL deletes.
function Dashboard.modeSettings(m, p)
    p = p or m
    local on_lock, on_panel = set(m.lock), set(p.panel)
    local out, hl, hp = {}, {}, {}
    for _, s in ipairs(Dashboard.SECTIONS or {}) do if s.master then out[s.master] = false end end
    for _, k in ipairs(ALL) do
        hl[k] = not on_lock[k]
        hp[k] = not on_panel[k]
    end
    addMasters(out, on_lock)
    addMasters(out, on_panel)
    out.hide_on_lock, out.hide_on_panel = hl, hp
    for _, k in ipairs(MODE_KEYS) do
        local v = (LOCK_KEYS[k] and m or p).set[k]
        if v == nil then v = MODE_DEFAULTS[k] end
        if v == nil then v = Dashboard.NIL end
        out[k] = v
    end
    -- the order and the tasks beside the weather on the sleep screen come from its mode
    out.lock_section_order = m.set.section_order or "agenda"
    out.lock_side_tasks = m.set.side_tasks and true or false
    return out
end

--- 7.0.4: the layout of the panel's Today page in modes that have their own
--- layout (in the others, nil: the usual page, with the mode's sections).
Dashboard.PANEL_TEMPLATES = { cover = "cover", calm = "quote", sheet = "sheet", month = "month", handnote = "handnote" }
function Dashboard:panelTemplate()
    return Dashboard.PANEL_TEMPLATES[self:currentMode("panel") or "full"]
end

--- Saves the mode settings of both screens.
function Dashboard:applyModes()
    Dashboard.loadCustom(function(k) return self:getSetting(k) end)
    local t = Dashboard.modeSettings(BY_KEY[self:lockBaseMode()], BY_KEY[self:currentMode("panel") or "full"])
    if self:currentMode("lock") == "smart" then
        -- what the other layouts in turn use also stays on in the general option
        for _, k in ipairs({ "agenda", self:autoBook() }) do addMasters(t, set(BY_KEY[k].lock)) end
    end
    self:setSettings(t)
    pcall(function() BookAdvisor.invalidate() end)
    Dashboard._year_cache = nil
end

--- Chooses a screen's mode (`screen` "lock" or "panel"; nil: both)
--- and saves the settings. Returns true if the mode exists.
function Dashboard:applyMode(key, _, screen)
    -- 7.8: "keep": only rewrites the settings of the modes already chosen
    if key == "keep" then self:applyModes(); return true end
    local asked = key
    key = norm(key)
    if not BY_KEY[key] or key == "smart" and screen ~= "lock" then return false end
    local t = {}
    -- 7.26: the current Day, for when Automatic shows the day
    if screen ~= "panel" then
        local was = self:currentMode("lock")
        t.auto_day = dayKey(was)
        -- 7.27: whoever leaves Cover only for Automatic keeps it with the open book
        -- (and whoever leaves Book, with the details)
        if key == "smart" and (was == "cover" or was == "reading") then t.auto_book = was end
    end
    -- 7.8: asking for Almanac (gesture, old setting) turns on the sun and moon band in Day
    if asked == "almanac" then
        for _, scr in ipairs(screensOf(screen)) do
            if self:getSetting("day_" .. scr) == nil then
                t["day_" .. scr] = { "weather", "agenda", "almanac", "quote" }
        end
    end
end
for _, scr in ipairs(screensOf(screen)) do
    t[MODE_SETTING[scr]] = key
end
    self:setSettings(t)
    self:applyModes()
    -- 7.32: the new sleep screen needs its data (note, highlight, statistics) already on the next
    -- lock, which reads only memory: before, the first one came with just the date
    if screen ~= "panel" then
        if key == "handnote" then pcall(self.prepareLockHandnote, self, true) end
        pcall(self.scheduleWarm, self, 3)
    end
    return true
end

--- 7.0.2: the single mode of versions 7.0.0 and 7.0.1 becomes the mode of both screens
--- (and each time of day's mode, that of both). `st`: the settings.
function Dashboard.migrateModes(st)
    local old = st:readSetting("mode")
    if old ~= nil then
        if st:readSetting("mode_lock") == nil then st:saveSetting("mode_lock", old) end
        if st:readSetting("mode_panel") == nil then st:saveSetting("mode_panel", old) end
        st:delSetting("mode")
    end
    local ab = st:readSetting("auto_bands")
    if type(ab) == "table" and ab.lock == nil and ab.panel == nil and next(ab) then
        local a, b = {}, {}
        for k, v in pairs(ab) do a[k], b[k] = v, v end
        st:saveSetting("auto_bands", { lock = a, panel = b })
    end
end

--- The mode closest to the settings from before 7.0 (migration).
function Dashboard.guessMode(get)
    local tpl = get("lock_template")
    if tpl == "reading" then return "reading" end
    if tpl == "cover" then return "cover" end
    if tpl == "almanac" or tpl == "sheet" then return "sheet" end
    if tpl == "life" or tpl == "month" then return "month" end
    if tpl == "handnote" then return "handnote" end
    if tpl == "quote" then return "calm" end
    if tpl == "minimal" then return "agenda" end
    if get("panel_focus") == "tasks" then return "agenda" end
    return "full"
end

--- What the mode shows on a screen (menu and Settings window).
function Dashboard.modeText(m, screen, T)
    T = T or function(s) return s end
    return T(screen == "lock" and m.lock_text or m.panel_text)
end

--- "Panel layout: Day · With covers" (translated here: the menu only
--- translates the label and a whole value).
function Dashboard:modeLabel(screen)
    local T = require("repouso_i18n").T
    local m = BY_KEY[self:currentMode(screen) or ""]
    local head = T(screen == "lock" and "Modelo da tela de descanso" or "Modelo do painel") .. ": "
    return head .. (m and Dashboard.modeFullName(m, T) or T("escolha um"))
end

--- Submenu of a screen's mode. 7.16: a single list (one layout per line) and,
--- at the end, the sections of the layout in use (only Day ones have choices).
--- 7.26: built on opening (the listed layouts depend on what is in use).
function Dashboard:modeItems(screen)
    local T = require("repouso_i18n").T
    local items = {}
    if screen == "lock" then return self:lockModeItems() end -- 7.27 (repouso_autolock.lua)
    for _, m in ipairs(self:modeList(screen)) do
        items[#items + 1] = { radio = true,
            text = Dashboard.modeFullName(m, T),
            help_text = Dashboard.modeText(m, screen),
            checked_func = function() return self:currentMode(screen) == m.key end,
            callback = function() self:applyMode(m.key, nil, screen); self:refreshOpenPanel() end }
    end
    items[#items].separator = true
    items[#items + 1] = self:dayPartsItem(screen)
    return items
end

--- The line that opens the Day parts of a screen.
--- `fixed`: only for a fixed Day, not Automatic's.
function Dashboard:dayPartsItem(screen, fixed)
    local function day()
        if fixed and self:currentMode(screen) == "smart" then return nil end
        return dayKey(screen == "lock" and self:lockBaseMode() or self:currentMode(screen))
    end
    return {
        text_func = function()
            local k = day()
            return k == "sheet" and "Faixas do Dia em faixas"
                or k == "full" and "Seções do Dia com capas"
                or "Seções (só nos modelos Dia)"
        end,
        help_text = "O que aparece nesta tela no modelo Dia. Uma parte só aparece se tiver o que mostrar (o clima "
            .. "precisa da cidade, as tarefas do Mindwtr...) e se couber.",
        enabled_func = function() return day() ~= nil end,
        sub_item_table_func = function() return self:customMenu(screen, day() or "full").sub_item_table end,
    }
end

function Dashboard:modeMenu(screen)
    screen = screen or "panel"
    local T = require("repouso_i18n").T
    return {
        text_func = function()
            if screen == "lock" and not self:getSetting("screensaver_enabled") then
                return T("Modelo da tela de descanso") .. ": " .. T("desligada")
            end
            return self:modeLabel(screen)
        end,
        help_text = screen == "lock" and "O que aparece na tela de descanso, quando o Kindle bloqueia."
            or "O que aparece no painel, quando você o abre.",
        sub_item_table_func = function() return self:modeItems(screen) end,
    }
end

--- 7.8: the Day bands on a screen, turned on and off one by one (like
--- EinkDashboard's "Pick your widgets"). It was the Custom mode.
Dashboard.DAY_BAND_TEXT = {
    weather = "Clima", agenda = "Agenda", tasks = "Tarefas", almanac = "Sol, lua, estação e feriado",
    books = "O livro que você está lendo", quote = "Grifo do dia", handnote = "Nota à mão (a página mais nova)",
}
function Dashboard:customMenu(screen, which)
    if which == "full" then return self:fullSectionsMenu(screen) end
    local sk = "day_" .. screen
    local function list()
        Dashboard.loadCustom(function(k) return self:getSetting(k) end)
        local m = BY_KEY.sheet
        local out = {}
        for _, k in ipairs(m[screen] or {}) do
            if not (screen == "panel" and k == "books" and m.panel_no_book_band) then out[#out + 1] = k end
        end
        return out
    end
    local function has(key)
        for _, k in ipairs(list()) do if k == key then return true end end
        return false
    end
    local items = {}
    for _, key in ipairs(Dashboard.DAY_BANDS) do
        items[#items + 1] = {
            text = Dashboard.DAY_BAND_TEXT[key],
            checked_func = function() return has(key) end,
            callback = function()
                local out, found = {}, false
                for _, k in ipairs(list()) do
                    if k == key then found = true else out[#out + 1] = k end
                end
                if not found then out[#out + 1] = key end
                local clean = {}
                for _, k in ipairs(out) do
                    local band = false
                    for _, b in ipairs(Dashboard.DAY_BANDS) do if b == k then band = true end end
                    if band then clean[#clean + 1] = k end
                end
                self:setSettings({ [sk] = clean })
                self:applyModes()
                if key == "handnote" then pcall(self.prepareLockHandnote, self, true) end
                self:refreshOpenPanel()
            end,
        }
    end
    return { text = "Faixas do Dia em faixas", sub_item_table = items }
end

--- 7.6.8: the Day with covers sections (it was Custom), one by one, and
--- what comes first.
function Dashboard:fullSectionsMenu(screen)
    local sk = "custom_" .. screen
    local function list()
        Dashboard.loadCustom(function(k) return self:getSetting(k) end)
        return BY_KEY.full[screen]
    end
    local function has(key)
        for _, k in ipairs(list()) do if k == key then return true end end
        return false
    end
    local function changed(t)
        self:setSettings(t)
        self:applyModes()
        self:refreshOpenPanel()
    end
    local items = {}
    for _, s in ipairs(Dashboard.SECTIONS or {}) do
        if s.key ~= "almanac" and not (screen == "lock" and s.panel_only or screen == "panel" and s.lock_only) then
            local key = s.key
            items[#items + 1] = {
                -- 7.24: without the Mindwtr name when tasks come from TaskNotes
                text = key == "tasks" and self:tasksSource() == "tasknotes" and "Tarefas do dia" or s.text,
                checked_func = function() return has(key) end,
                callback = function()
                    local out, found = {}, false
                    for _, k in ipairs(list()) do
                        if k == key then found = true else out[#out + 1] = k end
                    end
                    if not found then out[#out + 1] = key end
                    changed({ [sk] = out })
                    if key == "handnote" then pcall(self.prepareLockHandnote, self, true) end
                end,
            }
        end
    end
    items[#items].separator = true
    items[#items + 1] = {
        text_func = function()
            return self:getSetting("custom_order") == "books" and "Primeiro os livros" or "Primeiro a agenda"
        end,
        help_text = "O que vem antes no Dia com capas: a agenda ou os livros. Vale para as duas telas.",
        keep_menu_open = true,
        callback = function(tm)
            changed({ custom_order = self:getSetting("custom_order") == "books" and "agenda" or "books" })
            if tm and tm.updateItems then tm:updateItems() end
        end,
    }
    return { text = "Seções do Dia com capas", sub_item_table = items }
end

--- The open panel (if any) is rebuilt with the new settings.
function Dashboard:refreshOpenPanel()
    local s = self.standby_screen
    if s and s.render then
        pcall(s.render, s)
        pcall(function() require("ui/uimanager"):setDirty(s, "full") end)
    end
end

--- Migrations after 7.0 (`from` ≥ 11): 7.4 (weather) and 7.6.0 (existing
--- users move to the Folha mode, the EinkDashboard layout).
function Dashboard.migrateLater(st, from)
    if from < 13 then Dashboard.migrateWeather74(st) end
    if from < 14 then Dashboard._pending_mode = "sheet" end
    if from < 15 then Dashboard.migrate78(st) end
    if from < 16 then Dashboard.dropLife(st) end
end

local function hasNote(list)
    for _, k in ipairs(list or {}) do if k == "handnote" then return true end end
    return false
end
-- do the sections of the layout in use on a screen show the note? (the Handwritten
-- note layout panel draws it itself, without the section)
local function noteInUse(st, scr)
    Dashboard.loadCustom(function(k) return st:readSetting(k) end)
    local m = BY_KEY[norm(st:readSetting(MODE_SETTING[scr])) or "full"] or BY_KEY.full
    return hasNote(m[scr]), m.key
end

--[[ 7.24: the handwritten note's general switch (`lock_handnote`, "On the sleep screen")
     left the menu; each screen's sections decide now. With the switch off,
     the note leaves the sections it was hiding, so it never comes back by itself: those
     of the sleep screen (of both Day layouts: there is no telling in which it was
     hidden) and those of the layout in use on the panel. The Handwritten note layout is a
     separate choice, which already applied with the switch off: it stays as is.
     Running again gives the same result. Returns true if there was something to fix. ]]
function Dashboard.hideLockNote(st)
    if st:readSetting("lock_handnote") ~= false then return false end
    local function strip(key, default)
        local list = st:readSetting(key)
        if type(list) ~= "table" then list = default end
        if not hasNote(list) then return end
        local out = {}
        for _, k in ipairs(list) do if k ~= "handnote" then out[#out + 1] = k end end
        st:saveSetting(key, out)
    end
    strip("custom_lock", FULL_LOCK0)
    strip("day_lock", DAY_LOCK0)
    local shown, mode = noteInUse(st, "panel")
    if shown then strip(mode == "sheet" and "day_panel" or "custom_panel") end
    local function hide(key)
        local hidden = st:readSetting(key)
        hidden = type(hidden) == "table" and hidden or {}
        hidden.handnote = true
        st:saveSetting(key, hidden)
    end
    hide("hide_on_panel")
    if norm(st:readSetting("mode_lock")) == "handnote" then
        st:saveSetting("lock_handnote", true) -- what the layout asks for
    else
        hide("hide_on_lock")
    end
    noteInUse(st, "lock") -- (rereads the lists)
    return true
end

--- The switch off and the note in sections in use: only happens to those who went
--- back to 7.23, turned it off there and updated again.
function Dashboard.lockNoteMismatch(st)
    if st:readSetting("lock_handnote") ~= false then return false end
    return noteInUse(st, "lock") or noteInUse(st, "panel")
end

--- 7.16: the removed options. Users of "Changes with the time" move to Day
--- with covers (the default); the calendar symbol goes back to the name; the rest is just
--- forgotten. Notes, tasks, calendars and dates are not touched.
Dashboard.REMOVED_716 = {
    "auto_bands",
    "mode_auto_applied",
    "lock_template_by_time",
    "lock_tpl_late",
    "lock_tpl_morning",
    "lock_tpl_afternoon",
    "lock_tpl_evening",
    "calendar_marker",
    "world_clocks",
    "focus_mode",
    "focus_from",
    "focus_to",
    "rain_reminder",
    "show_pace",
    "reading_insights",
    "stand_bold",
    "stand_flip",
    -- 7.34.1: of the drawing screen, and the choice between it and Ink Away
    "handnote_app",
    "handnote_inkaway_notebook",
    "handnote_lock_inkaway",
    "handnote_to_inkaway",
    "handnote_bar",
    "handnote_eraser",
    "handnote_eraser_mode",
    "handnote_fold",
    "handnote_gap",
    "handnote_paper",
    "handnote_pen",
    "handnote_pen_kind",
    "handnote_raw",
    "handnote_shape",
    "handnote_size",
    "handnote_stab",
    "handnote_straighten",
}
function Dashboard.dropOptions716(st)
    local used = st:readSetting("lock_template_by_time") == true
    for _, key in ipairs({ "mode_lock", "mode_panel" }) do
        if st:readSetting(key) == "auto" then st:saveSetting(key, "full"); used = true end
    end
    if used and Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
    for _, k in ipairs(Dashboard.REMOVED_716) do st:delSetting(k) end
    pcall(Dashboard.hideLockNote, st) -- 7.24 (on update and when importing a file)
end

--- 7.10.2: the life calendar was removed: Life users move to Month, and
--- the birth date is deleted from the settings.
function Dashboard.dropLife(st)
    for _, k in ipairs({ "birth", "years", "style", "memento", "heading" }) do st:delSetting("life_" .. k) end
    local used = false
    for _, key in ipairs({ "mode_lock", "mode_panel" }) do
        if st:readSetting(key) == "life" then st:saveSetting(key, "month"); used = true end
    end
    if st:readSetting("lock_template") == "life" then st:saveSetting("lock_template", "month"); used = true end
    local ab = st:readSetting("auto_bands")
    for _, t in pairs(type(ab) == "table" and ab or {}) do
        if type(t) == "table" then for b, k in pairs(t) do if k == "life" then t[b] = "month"; used = true end end end
    end
    if used then
        if type(ab) == "table" then st:saveSetting("auto_bands", ab) end
        if Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
    end
end

--- 7.8: Almanac becomes Day in bands (with the sun and moon band) and
--- Custom, Day with covers (same sections). Folha keeps the bands
--- it was showing. Deletes nothing: saves the previous modes in mode_before_78.
--- Running twice gives the same result.
function Dashboard.migrate78(st)
    local lock, panel = st:readSetting("mode_lock"), st:readSetting("mode_panel")
    if st:readSetting("mode_before_78") == nil and (lock ~= nil or panel ~= nil) then
        st:saveSetting("mode_before_78", { lock = lock, panel = panel })
    end
    local BANDS = {
        sheet = { "weather", "agenda", "tasks", "quote" },
        almanac = { "weather", "agenda", "almanac", "quote" },
    }
    for scr, key in pairs({ lock = "mode_lock", panel = "mode_panel" }) do
        local old = st:readSetting(key)
        if ALIAS[old] then st:saveSetting(key, ALIAS[old]) end
        local dk = "day_" .. scr
        if st:readSetting(dk) == nil and BANDS[old] then
            local list = {}
            for _, k in ipairs(BANDS[old]) do
                local off = (k == "quote" and st:readSetting("sheet_quote") == false)
                    or (k == "weather" and st:readSetting("sheet_weather") == false)
                if not off then list[#list + 1] = k end
            end
            st:saveSetting(dk, list)
        end
    end
    local ab = st:readSetting("auto_bands")
    if type(ab) == "table" then
        local changed = false
        for _, t in pairs(ab) do
            if type(t) == "table" then
                for b, k in pairs(t) do if ALIAS[k] then t[b] = ALIAS[k]; changed = true end end
            end
        end
        if changed then st:saveSetting("auto_bands", ab) end
    end
    if Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
end

--- 7.4: panel in the Reading, Cover and Highlight layouts without the weather block (it becomes
--- a line next to the date); whoever wants the block turns it back on in the list.
function Dashboard.migrateWeather74(st)
    local mp = st:readSetting("mode_panel")
    if mp == "reading" or mp == "cover" or mp == "calm" then
        local h = st:readSetting("hide_on_panel")
        h = type(h) == "table" and h or {}
        h.weather = true
        st:saveSetting("hide_on_panel", h)
    end
end
end
