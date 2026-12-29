--[[--
"Ajustes do painel" window (6.6.7): a floating window, in the style of
Repouso's others, opened from the Settings tab. Each tap turns on or off at
once; 7.3: the window is rebuilt in place and the panel underneath is redrawn
when it closes. "Todos os ajustes…" opens Repouso's full menu.
Loaded by repouso_panels.lua: require("repouso_panels_settings")(Panels, P).
]]
return function(Panels, P)
local Popup = P.Popup
local Size = P.Size
local T = P.T
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local bold = P.bold
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local Style = require("repouso_style")

-- 7.26: of the keys shown only off default, those switched in this window (stay until it closes)
local touched = {}

--- The window rows: { group, label, desc, on, enabled, toggle | action }
--- (data, no widgets). 7.0.1: each panel page has its settings:
---   Today: each screen's layout, task groups and panel; Week: calendar; Tasks: Mindwtr;
---   Notes: the Obsidian vault; News: cleanup.
--- `toggle` changes at once (7.3: the window is rebuilt in place, without closing);
--- `action` closes the window and acts.
--- `tm` (7.26): the menu behind the vault window, redrawn after a choice.
function Panels.panelSettingsRows(plugin, page, tm)
    local rows = {}
    page = page or "today"
    local function flag(group, key, label, desc)
        rows[#rows + 1] = {
            group = group,
            label = T(label),
            desc = desc and T(desc),
            on = plugin:getSetting(key) and true or false,
            enabled = true,
            toggle = function() plugin:setSetting(key, not plugin:getSetting(key)) end,
        }
    end
    --- 7.26: a key almost nobody changes: shown only off default (`def`)
    local function rare(group, key, def, label, desc)
        if (plugin:getSetting(key) and true or false) == def and not touched[key] then return end
        flag(group, key, label, desc)
        local flip = rows[#rows].toggle
        rows[#rows].toggle = function() touched[key] = true; flip() end
    end
    local function action(group, label, fn, desc)
        rows[#rows + 1] =
            { group = group, label = T(label) .. " ›", desc = desc and T(desc), enabled = true, action = fn }
    end
    --- 7.1: a row that changes value at each tap (`after`: after changing)
    local function cycle(group, key, def, values, fmt, desc, after)
        local cur = tonumber(plugin:getSetting(key)) or def
        local nxt = values[1]
        for i, v in ipairs(values) do if v == cur then nxt = values[i % #values + 1] end end
        rows[#rows + 1] = { group = group, label = fmt(cur), desc = desc and T(desc), enabled = true, cycle = true,
            toggle = function() plugin:setSetting(key, nxt ~= def and nxt or nil); if after then after() end end }
    end
    local function note(group, label)
        rows[#rows + 1] = { group = group, label = T(label), enabled = false, plain = true }
    end
    local mindwtr = plugin:mindwtrConfigured()
    if page == "today" then
        -- 7.26: the Close tab already closes with one tap: only for those who enabled it
        rare("panel", "panel_tap_close", false, "Fechar com um toque fora das áreas")
        -- which task groups appear on the Today page (6.6.8)
        if plugin:tasksSource() == "mindwtr" and plugin.TASK_GROUPS and plugin:shows("standby", "tasks") then
            for _, g in ipairs(plugin.TASK_GROUPS) do
                local key = g.key
                rows[#rows + 1] = {
                    group = "tasks",
                    label = T(g.text),
                    on = plugin:panelTaskGroupShown(key),
                    enabled = true,
                    toggle = function() plugin:setPanelTaskGroupShown(key, not plugin:panelTaskGroupShown(key)) end,
                }
            end
        end
        -- 7.0.6: what goes into the Almanac (sleep screen and panel); the
        -- card changes with the time and puts first what is near
        -- 7.24: only with the "Sol, lua, estação e feriado" band on in one of the screens
        local band = plugin:currentMode("panel") == "sheet" and plugin:shows("standby", "almanac")
            or plugin:lockBaseMode() == "sheet" and plugin:shows("screensaver", "almanac")
        -- 7.26: the band already chooses what to show by the time: each row only for those who turned it off
        if band then
            rare("almanac", "almanac_sun", true, "Sol", "o próximo nascer ou pôr do sol")
            rare("almanac", "almanac_moon", true, "Lua", "à noite e nas luas cheia e nova")
            rare("almanac", "almanac_season", true, "Estação do ano")
            rare("almanac", "almanac_holiday", true, "Próximo feriado", "nos próximos 60 dias")
        end
        -- 7.0.5: the headlines in the Almanac
        if band and plugin.newsConfigured and plugin:newsConfigured() then
            rare("almanac", "almanac_news", true, "Manchetes das notícias", "das notícias RSS, as mais novas")
        end
    elseif page == "week" then
        flag("agenda", "week_page_strip", "Faixa da semana no alto")
        flag("agenda", "show_holidays", "Feriados nacionais")
        flag("agenda", "show_calendar_tags", "Calendário de cada evento")
        flag("agenda", "show_location", "Local do evento")
        if plugin:tasksSource() then flag("agenda", "mindwtr_in_agenda", "Tarefas com prazo na agenda") end
    elseif page == "tasks" then
        -- 7.0.3: where tasks come from (Mindwtr or Obsidian TaskNotes)
        local src = plugin:tasksSource()
        local vault = plugin:getSetting("obsidian_vault")
        if mindwtr or (type(vault) == "string" and vault ~= "") then
            for _, o in ipairs({ { "mindwtr", "Mindwtr" }, { "tasknotes", "TaskNotes (Obsidian)" } }) do
                local key = o[1]
                rows[#rows + 1] = { group = "tasks_src", label = T(o[2]), radio = true, enabled = true, on = src == key,
                    toggle = function() plugin:setSetting("tasks_source", key) end }
            end
        end
        -- (7.26: with TaskNotes, More › Update now already includes the vault)
        if src ~= "tasknotes" and not mindwtr then
            -- 7.3: the path comes from the path table (repouso_menu.lua)
            note("tasks_page", string.format(T("Configure o Mindwtr em %s, ou use o TaskNotes no cofre do Obsidian."),
                plugin.menuPath and plugin.menuPath("mindwtr") or "Repouso"))
        elseif src ~= "tasknotes" then
            action("tasks_page", "Projetos", function() Panels.showProjects(plugin) end)
            flag("tasks_page", "tasks_page_projects", "Projetos nesta página")
        end
    elseif page == "notes" then
        -- 7.5.1: the Obsidian integration is optional; off, the page
        -- has only the local notes (the folder and server remain saved)
        local off = plugin:getSetting("obsidian_off") and true or false
        local function obsRow()
            rows[#rows + 1] = { group = "notes", label = T("Integração com o Obsidian"), on = not off, enabled = true,
                desc = T(off and "desligada: só as notas locais" or "cofre, sincronização e TaskNotes"),
                toggle = function() plugin:setObsidianEnabled(off) end }
        end
        if off then obsRow(); return rows end
        local d = plugin:getSetting("obsidian_vault")
        action("notes", "Pasta no Kindle", function() plugin:chooseVaultDir(tm) end,
            type(d) == "string" and (d:match("([^/]+)$") or d) or "nenhuma")
        local ref = plugin:vaultCloudRef() -- (7.26: with its name, which only the menu showed)
        action("notes", "Servidor WebDAV", function() plugin:chooseVaultServer(tm) end,
            ref and plugin.vaultRemoteText and (ref.name and ref.name .. " · " or "") .. plugin:vaultRemoteText()
                or "só no Kindle")
        -- 7.18: browsing, search and the daily note live only in the Cofre tab and window
        if plugin:vaultCloudRef() then
            action("notes", "Sincronizar agora", function() plugin:syncVaultNow() end,
                plugin.vaultStatus and plugin:vaultStatus(os.time()) or nil)
        end
        -- 7.26: was the long tap of the vault submenu
        if type(d) == "string" and d ~= "" then
            action("notes", "Esquecer a pasta", function() plugin:forgetVaultDir(tm) end)
        end
        obsRow()
    elseif page == "news" then
        local okr, groups = pcall(function() return (require("repouso_rss").groups(plugin:icsDir())) end)
        -- 7.26: groups are chosen only in All news › Groups (were two identical lists)
        if not (okr and groups and #groups > 0) then
            note("news", "Nenhum feed ainda: toque em Adicionar endereço, na página Notícias.")
        else
            -- 7.1: automatic cleanup (a tap changes the value; cleans right away)
            local function prune() pcall(plugin.pruneNews, plugin, nil, true) end
            cycle(
                "news_clean",
                "news_per_feed",
                20,
                { 10, 20, 40 },
                function(v) return string.format(T("Até %d notícias por feed"), v) end,
                "toque para trocar: 10, 20 ou 40 (as mais novas ficam)",
                prune
            )
            -- 7.25: a single period (the menu's "Guardar notícias por" moved here)
            local keep, age = plugin:newsAge()
            local nxt = keep > 0 and 0 or 3
            for _, v in ipairs({ 30, 14, 7, 3 }) do if keep > 0 and v > keep then nxt = v end end
            rows[#rows + 1] = { group = "news_clean", enabled = true, cycle = true,
                label = keep == 0 and T("Notícias antigas: guardar") or keep == 1 and T("Apagar notícias com mais de 1 dia")
                    or string.format(T("Apagar notícias com mais de %d dias"), keep),
                desc = age > keep and T("toque para trocar; as que ainda estão no feed ficam até 14 dias, e as 3 mais novas sempre")
                    or T("toque para trocar: 3, 7, 14, 30 dias ou nunca; as 3 mais novas de cada feed ficam"),
                toggle = function()
                    plugin:setSetting("news_max_age", nxt ~= 3 and nxt or nil)
                    plugin:setSetting("news_keep_days", nil)
                    prune()
                end }
        end
    end
    return rows
end

local GROUP_TITLES = {
    mode = "MODELO",
    tasks = "TAREFAS NA PÁGINA HOJE",
    panel = "PAINEL",
    agenda = "AGENDA",
    tasks_page = "TAREFAS (MINDWTR)",
    notes = "COFRE DO OBSIDIAN",
    news = "NOTÍCIAS",
    news_clean = "LIMPEZA AUTOMÁTICA",
    tabs = "ORDEM, DA ESQUERDA PARA A DIREITA", -- 7.34
    tasks_src = "DE ONDE VÊM AS TAREFAS",
    almanac = "SOL, LUA E FERIADOS",
}

--- 7.26: a row that moves up and down: the name and two buttons (▲ ▼) on the right.
local function moveRow(r, i, w, c, on_tap)
    local size, b, gap = Style.px(56), Size.border.button or Size.border.thin * 2, Size.span.horizontal_default * 2
    local row = HorizontalGroup:new{ align = "center" }
    local name = text(r.label, regular(0.030), c.text, w - 2 * (size + gap))
    row[1], row[2] = name, HorizontalSpan:new{ width = w - 2 * size - gap - name:getSize().w }
    for k, dir in ipairs({ -1, 1 }) do
        local can = r.can[dir]
        local btn = FrameContainer:new{ bordersize = b, margin = 0, padding = 0, radius = Size.radius.window,
            color = can and c.text or c.bg, background = c.bg,
            CenterContainer:new{ dimen = Geom:new{ w = size - 2 * b, h = size - 2 * b },
                text(can and (dir < 0 and "▲" or "▼") or " ", bold(0.030), c.text) } }
        btn.tap_callback = can and function() on_tap(i, dir) end or nil
        if k == 2 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        row[#row + 1] = btn
    end
    -- the spacing between rows (the buttons sit loose in the group: the window finds the tap on them)
    row[#row + 1] = VerticalSpan:new{ width = size + 2 * Size.span.vertical_default }
    return row
end

--- `titled`: the group that is already the window title, without another label.
function Panels.panelSettingsItems(w, c, rows, on_tap, titled)
    local items = {}
    local tf, bf = regular(0.027), bold(0.027)
    local df = regular(0.021)
    local gap = Size.span.horizontal_default * 2
    local last
    for i, r in ipairs(rows) do
        local head
        if r.group == "mode" or r.group == titled then last = r.group -- 7.25: "Modelo do painel" is already the window title
        elseif r.group ~= last then
            -- the title goes with the first row (never alone at the end of the page)
            if last then items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
            head = VerticalGroup:new{ align = "left", sectionLabel(T(GROUP_TITLES[r.group] or "PAINEL"), w, c) }
            last = r.group
        end
        -- 7.3: ☑/☐ to turn on and off; ●/○ only to pick one
        local mark = r.radio and (r.on and "●  " or "○  ")
            or (r.action or r.plain or r.cycle) and ""
            or (r.on and "☑  " or "☐  ")
        local vg = VerticalGroup:new{
            align = "left",
            r.plain and cappedBox(r.label, tf, w, c.muted, c.bg, 3)
                or text(mark .. r.label, r.on and bf or tf, r.enabled and c.text or c.muted, w),
        }
        local side = r.desc and text(r.desc, df, c.muted)
        local free = side and w - vg[1]:getSize().w - side:getSize().w or 0
        if side and free >= gap then
            -- 7.18: the description on the right, on the name's line: rows stay the same height
            vg = HorizontalGroup:new{ align = "center", vg, HorizontalSpan:new{ width = free }, side }
        elseif side then
            side:free()
            -- didn't fit: indented, under the name, in up to 2 lines
            local indent = math.floor(w * 0.06)
            vg[#vg + 1] = HorizontalGroup:new{ HorizontalSpan:new{ width = indent },
                cappedBox(r.desc, df, w - indent, c.muted, c.bg, 2) }
        end
        local box = r.can and moveRow(r, i, w, c, on_tap)
            or Popup.row(vg, c.bg, r.enabled and function() on_tap(i) end or nil)
        if head then
            head[#head + 1] = box
            items[#items + 1] = head
        else
            items[#items + 1] = box
        end
    end
    return items
end

local PAGE_NAMES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias",
    recipes = "Receitas", games = "Jogos" }

--- Open a settings window with `rows` (see panelSettingsRows). `opts`:
--- title, subtitle, page (of the window), reopen (function that reopens after
--- a toggle), back (text and function of the left button), extra (a button before).
function Panels.showSettingsRows(plugin, screen, rows, opts)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function redraw()
        if screen and plugin.standby_screen == screen and screen.render then
            pcall(screen.render, screen)
            UIManager:setDirty(screen, "ui")
        end
    end
    local changed = false -- 7.3: something changed (the panel is redrawn on close)
    local tap
    local function pagesOf(list)
        return Popup.paginate(Panels.panelSettingsItems(w, c, list, tap, opts.titled), Popup.fixedBodyHeight(), w, true)
    end
    function tap(i, dir)
        local r = rows[i]
        if not (r and (r.toggle or r.action)) then return end
        plugin.diag.last_tap = "ajustes do painel: " .. tostring(r.label)
        if r.action then
            popup._close_how = "ajuste: abrir"
            UIManager:close(popup)
            local ok, err = pcall(r.action, screen)
            if not ok then plugin.diag.last_error = "ajustes do painel: " .. tostring(err) end
            return
        end
        local ok, err = pcall(r.toggle, dir)
        if not ok then plugin.diag.last_error = "ajustes do painel: " .. tostring(err) end
        pcall(function() require("repouso_bookadvisor").invalidate() end)
        changed = true
        -- 7.3: the layout choice goes back on its own (opts.chosen); the rest switches
        -- in place: the window is rebuilt without closing and reopening (no flash)
        local after = opts.chosen and opts.chosen(r)
        if after then
            popup._close_how = "ajuste trocado"
            UIManager:close(popup)
            after()
            return
        end
        if opts.rows_fn then
            rows = opts.rows_fn()
            popup.pages = pagesOf(rows)
            if popup.page > #popup.pages then popup.page = #popup.pages end
            popup:build()
            UIManager:setDirty(popup, "ui")
            return
        end
        local p = popup and popup.page
        popup._close_how = "ajuste trocado"
        UIManager:close(popup)
        if opts.reopen then opts.reopen(p) end
    end
    local buttons = { opts.back or { text = T("Todos os ajustes…"), close = true,
        callback = function() plugin:showFullSettings(screen) end } }
    if opts.extra then table.insert(buttons, 1, opts.extra) end
    popup = Popup:new{
        title = opts.title,
        subtitle = opts.subtitle,
        colors = c,
        fixed = true,
        page = opts.page or 1,
        pages = pagesOf(rows),
        buttons = buttons,
        -- 7.3: no "Fechar": closing by ×, tapping outside or with Back redraws
        -- the panel; after a change, any way of closing redraws
        on_close = function()
            local how = popup and popup._close_how
            if changed or how == "×" or how == "toque fora" or how == "voltar" then redraw() end
            if opts.on_close then opts.on_close() end
        end,
    }
    if popup.page > #(popup.pages or {}) then popup.page = 1 end
    UIManager:show(popup)
    return popup
end

--- Open the window. `screen`: the open panel (redrawn at each change);
--- 7.0.1: the settings are those of the panel page on screen.
function Panels.showPanelSettings(plugin, screen, page, panel_page)
    panel_page = panel_page or (screen and screen.page) or "today"
    if not PAGE_NAMES[panel_page] then panel_page = "today" end
    touched = {}
    local function build()
        local rows = Panels.panelSettingsRows(plugin, panel_page)
        -- 7.32: Today may have nothing of its own: says where what it shows is chosen
        if #rows == 0 then
            rows[1] = { group = "mode", label = T(panel_page == "today" and "O que aparece na página Hoje vem do modelo, em Mais › Modelos."
                or "Esta página não tem ajustes próprios."),
                enabled = false, plain = true }
        end
        return rows
    end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T("Ajustes") .. " · " .. T(PAGE_NAMES[panel_page]),
        page = page,
        rows_fn = build,
        -- 7.26: applies to the whole bar: the same button in any page's settings
        extra = { text = T("Abas"), close = true,
            callback = function() Panels.showPageOrder(plugin, screen, panel_page) end },
    })
end

--- 7.26: Advanced › Obsidian vault opens the Notes page settings (was a
--- submenu with the same rows). `tm`: the menu, which stays behind.
function Panels.showVaultSettings(plugin, tm)
    local function build() return Panels.panelSettingsRows(plugin, "notes", tm) end
    return Panels.showSettingsRows(plugin, nil, build(), {
        title = T("Cofre do Obsidian"), titled = "notes",
        rows_fn = build,
        back = { text = T("‹ Voltar"), close = true, callback = function() end },
        on_close = function() if tm and tm.updateItems then tm:updateItems() end end,
    })
end

--- 7.26: the order of the panel tabs. More and Close stay at the end, and the panel
--- still opens on Today, wherever it is in the bar. 7.34: first, the optional ones.
function Panels.showPageOrder(plugin, screen, from)
    local View = require("repouso_view")
    local function build()
        local extra, order = plugin:getSetting("page_extra"), plugin:getSetting("page_order")
        extra = type(extra) == "table" and extra or {}
        local pages, rows = View.pagesIn(order, extra), {}
        -- the switches first: turning one on does not move the others away from the finger
        for i, p in ipairs(View.EXTRA) do
            local on = extra[p] == true
            rows[i] = { group = "mode", label = T(p == "stand" and "Relógio de mesa" or View.PAGE_TITLES[p]),
                enabled = true, on = on, extra = p,
                toggle = function()
                    local now = {}
                    for _, e in ipairs(View.EXTRA) do now[e] = extra[e] == true or nil end
                    now[p] = not on or nil
                    plugin:setSetting("page_extra", next(now) and now or nil)
                end }
        end
        -- the order also keeps the place of the ones turned off
        local kept = {}
        for _, p in ipairs(type(order) == "table" and order or {}) do kept[p] = true end
        for p, on in pairs(extra) do if on == true then kept[p] = true end end
        local all = View.pagesIn(order, kept)
        for i, p in ipairs(pages) do
            rows[#rows + 1] = { group = "tabs", label = T(View.PAGE_TITLES[p]), enabled = true, page = p,
                can = { [-1] = i > 1, [1] = i < #pages },
                toggle = function(dir)
                    local other, out = pages[i + dir], {}
                    if not other then return end
                    for k, v in ipairs(all) do out[k] = v == p and other or v == other and p or v end
                    local same = table.concat(out, ",") == table.concat(View.pagesIn(nil, kept), ",")
                    plugin:setSetting("page_order", not same and out or nil)
                end }
        end
        if table.concat(pages, ",") ~= table.concat(View.pagesIn(nil, extra), ",") then
            rows[#rows + 1] = { group = "tabs", label = T("Voltar à ordem original"), enabled = true, cycle = true,
                toggle = function() plugin:setSetting("page_order", nil) end }
        end
        return rows
    end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T("Abas"),
        rows_fn = build,
        back = { text = T("‹ Ajustes"), close = true,
            callback = function() Panels.showPanelSettings(plugin, screen, nil, from) end },
    })
end

--- 7.32: the two layouts, with the one in use in view (More › Modelos).
function Panels.showModels(plugin, screen)
    local function name(scr)
        local m = plugin.MODE_BY_KEY[plugin:currentMode(scr) or ""]
        return m and plugin.modeFullName(m, T) or T("escolha um")
    end
    local rows = {}
    for i, o in ipairs({ { "panel", "Painel: %s" }, { "lock", "Descanso: %s" } }) do
        rows[i] = { group = "mode", label = string.format(T(o[2]), name(o[1])) .. " ›", enabled = true,
            action = function() Panels.showModePicker(plugin, screen, o[1]) end }
    end
    return Panels.showSettingsRows(plugin, screen, rows, {
        title = T("Modelos"),
        back = { text = T("‹ Mais"), close = true, callback = function() plugin:showPanelMore(screen) end },
    })
end

--- 7.0.2: choose a screen's layout ("panel" or "lock"), from Modelos (7.32).
--- 7.27: on the sleep screen, Automática and its settings; `fixed`: the "Sempre o mesmo" list.
function Panels.showModePicker(plugin, screen, scr, fixed)
    local function auto()
        local l = plugin:autoLines()
        local smart = plugin:currentMode("lock") == "smart"
        local function after(list, cur)
            for i, o in ipairs(list) do if o[1] == cur then return list[i % #list + 1][1] end end
            return list[1][1]
        end
        local rows = {
            { group = "mode", label = T("Automática"), radio = true, enabled = true, on = smart,
                desc = plugin.modeText(plugin.MODE_BY_KEY.smart, "lock", T),
                toggle = function() plugin:applyMode("smart", nil, "lock") end },
        }
        -- 7.32: the settings of Automatic, only while it is the one in use
        if smart then
            rows[2] = { group = "mode", label = l[1], cycle = true, enabled = true,
                toggle = function() plugin:setAutoBook(after(plugin.AUTO_BOOK, plugin:autoBookKey())) end }
            rows[3] = { group = "mode", label = l[2], cycle = true, enabled = true,
                toggle = function() plugin:setLockDay(after(plugin.AUTO_DAY, plugin:lastLockDay())) end }
        end
        rows[#rows + 1] = { group = "mode", label = l[3] .. " ›", radio = true, enabled = true, on = not smart,
            action = function() Panels.showModePicker(plugin, screen, "lock", true) end }
        return rows
    end
    local function build()
        if scr == "lock" and not fixed then return auto() end
        local rows = {}
        local cur = plugin:currentMode(scr)
        for _, m in ipairs(fixed and plugin:fixedList() or plugin:modeList(scr)) do -- 7.24: in menu order
            local key = m.key
            rows[#rows + 1] = {
                group = "mode",
                label = plugin.modeFullName(m, T),
                radio = true,
                enabled = true,
                on = cur == key,
                desc = plugin.modeText(m, scr, T),
                mode_key = key,
                toggle = function()
                    plugin:applyMode(key, nil, scr)
                    if scr == "panel" and screen then screen.page = "today" end -- (drawn when this window closes)
                end,
            }
        end
        return rows
    end
    local function back()
        if fixed then Panels.showModePicker(plugin, screen, "lock") else Panels.showModels(plugin, screen) end
    end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T(fixed and "Sempre o mesmo" or scr == "lock" and "Modelo da tela de descanso" or "Modelo do painel"),
        rows_fn = build,
        -- 7.3: chose a layout: the panel's shows the Today page with it; a fixed one goes
        -- back to the sleep screen's window. (Automática stays: its settings appear below.)
        chosen = function(r)
            local m = r.mode_key and plugin.MODE_BY_KEY[r.mode_key]
            if not m then return nil end
            -- (the window that returns already shows the choice)
            if fixed then return back end
            return function()
                if screen and plugin.standby_screen == screen then UIManager:setDirty(screen, "full") end
                Popup.brief(string.format(T("Modelo do painel: %s"), plugin.modeFullName(m, T)))
            end
        end,
        back = { text = T(fixed and "‹ Voltar" or "‹ Modelos"), close = true, callback = back },
    })
end
end
