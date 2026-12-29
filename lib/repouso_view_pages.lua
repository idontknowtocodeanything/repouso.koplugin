--[[--
Panel with pages (Week, Tasks, News), footer, pills and reading cards.
Loaded by repouso_view.lua: require("repouso_view_pages")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local Widget = P.Widget
local buildTopBar = P.buildTopBar
local eventRow = P.eventRow
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local logger = P.logger
local mark = P.mark
local sectionLabel = P.sectionLabel
local startOfDay = P.startOfDay

--- Panel page dots ("● ○ ○ ○"); tapping a dot goes to the page.
-- (the Reading page left in 4.5.0: cards, week bars and the "Leitura da semana"
-- window show the same without an extra page)
-- 6.6.1: Notes (Obsidian notes and the other plugins)
DashboardView.PAGES = { "today", "week", "tasks", "notes", "news" }
-- 7.34: these only when turned on (Mais › Ajustes do painel › Abas). "stand" is not a
-- page: it opens the desk clock over the one on screen.
DashboardView.EXTRA = { "recipes", "games", "stand" }

--- 7.26: the pages in the chosen order (`order`: setting page_order; nil, the usual
--- one). Unknown or repeated names drop; a missing page goes to the end.
--- `extra`: setting page_extra, the optional ones in use ({ recipes = true, … }).
function DashboardView.pagesIn(order, extra)
    local all = DashboardView.PAGES
    for _, p in ipairs(type(extra) == "table" and DashboardView.EXTRA or {}) do
        if extra[p] == true then
            if all == DashboardView.PAGES then all = { unpack(all) } end
            all[#all + 1] = p
        end
    end
    if type(order) ~= "table" then return all end
    local known, out = {}, {}
    for _, p in ipairs(all) do known[p] = true end
    for _, list in ipairs({ order, all }) do
        for _, p in ipairs(list) do
            if known[p] then known[p] = nil; out[#out + 1] = p end
        end
    end
    return out
end

DashboardView.PAGE_TITLES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias",
    recipes = "Receitas", games = "Jogos", stand = "Relógio" }

-- Tab bar at the bottom, like SimpleUI's navigation bar: icon (Solar)
-- and name; the current tab in bold with a thick rule on top.
local NAV_ICONS =
    { today = "nav_hoje", week = "nav_semana", tasks = "nav_tarefas", notes = "nav_notas", news = "qa_noticias",
        recipes = "nav_receitas", games = "nav_jogos", stand = "qa_relogio" }

--- 7.34: with the optional tabs, the bar goes into the side margins and the letter shrinks
--- (never below the smallest) until every name fits whole. Returns the width and the size.
local function crowdedBar(names, width)
    local Style = require("repouso_style")
    local size = fsize(0.021, 8)
    local full = math.max(width, Screen:getWidth() - 2 * Style.px(8))
    local function widest(s)
        local w, bf = 0, face(C.FACE_BOLD, s)
        for _, n in ipairs(names) do
            local tw = TextWidget:new{ text = n, face = bf, bold = true }
            w = math.max(w, tw:getSize().w)
            tw:free()
        end
        return w + Style.px(4)
    end
    if widest(size) > math.floor(width / #names) or math.floor(width / #names) < Style.px(54) then width = full end
    while size > Style.minFont() and widest(size) > math.floor(width / #names) do size = size - 1 end
    return width, size
end

local function pageDots(ctx, width)
    local pages = ctx.pages or DashboardView.PAGES
    local size, outer = fsize(0.021, 8), width
    if #pages > #DashboardView.PAGES then
        local names = {}
        for i, p in ipairs(pages) do names[i] = T(DashboardView.PAGE_TITLES[p] or p) end
        if ctx.mode == "standby" then names[#names + 1] = T("Mais"); names[#names + 1] = T("Fechar") end
        width, size = crowdedBar(names, width)
    end
    local f = face(C.FACE_REGULAR, size)
    local bf = face(C.FACE_BOLD, size)
    local isz = math.floor(f.size * 1.25)
    -- 7.3: current tab marker 3 px thick and a cell of at least 64 px (touch target)
    local Style = require("repouso_style")
    local bar_h = math.max(2, Style.px(Style.RULE))
    local tab_h = Style.px(Style.TAB_H)
    local row = HorizontalGroup:new{ align = "top" }
    local extra = 0 -- 7.3: how much the bar grew to reach 64 px
    -- 6.6.2: the last tab closes the panel (a tap outside the areas no longer closes)
    local close = ctx.mode == "standby"
    -- 6.6.6: and the second to last opens Repouso's settings on top of the panel
    local cell_w = math.floor(width / math.max(1, #pages + (close and 2 or 0)))
    for _, p in ipairs(pages) do
        local cur = p == (ctx.page or "today")
        local tw = TextWidget:new{
            text = T(DashboardView.PAGE_TITLES[p] or p),
            face = cur and bf or f,
            fgcolor = cur and C.TEXT or C.SUBTLE,
            bold = cur or nil,
            max_width = cell_w,
        }
        local cell = VerticalGroup:new{
            align = "center",
            LineWidget:new{
                dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h },
                background = cur and C.TEXT or C.BG,
            },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(NAV_ICONS[p] or "nav_hoje", isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, tw)
        extra = math.max(extra, tab_h - cell:getSize().h)
        table.insert(
            row,
            hitbox(
                CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell },
                { page = p }
            )
        )
    end
    local function plainCell(icon_name, label, action)
        local cell = VerticalGroup:new{ align = "center",
            LineWidget:new{ dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h }, background = C.BG },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(icon_name, isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, TextWidget:new{ text = T(label), face = f, fgcolor = C.SUBTLE, max_width = cell_w })
        table.insert(
            row,
            hitbox(
                CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell },
                action
            )
        )
    end
    if close then
        plainCell("nav_mais", "Mais", { panel_more = true }) -- 7.6.4: layouts, clocks and settings
        plainCell("nav_fechar", "Fechar", { close_panel = true })
    end
    local group = VerticalGroup:new{
        align = "left",
        LineWidget:new{
            dimen = Geom:new{ w = width, h = Size.line.thin },
            background = DashboardView.bands ~= false and C.LINE or C.BG,
        }, -- 7.6.4
        row,
    }
    if width > outer then -- 7.34: centered over the content, it spills equally on both sides
        group = CenterContainer:new{ dimen = Geom:new{ w = outer, h = group:getSize().h }, group }
    end
    local out = mark("pages", group, ctx.page or "today")
    out.tab_extra = extra
    return out
end

DashboardView.pageDots = pageDots

--- 7.3: the tab bar grew to 64 px (the drawing sits in the middle of the
--- cell): the space above it shrinks by half of what grew on top, never
--- the bar. The gap between content and the tab rule stays as in 7.2.
function DashboardView.tabGap(dots, gap)
    local extra = dots and tonumber(dots.tab_extra) or 0
    return math.max(Size.span.vertical_large or 0, gap - math.floor(extra / 2))
end

--- Sleep screen footer: thin rule, padlock and how to get back. It is what
--- tells the sleep screen (Kindle locked) apart at a glance from the panel
--- (which has the tabs and touch areas in the same place).
local function lockFooter(ctx, width)
    if not ctx.lock_hint then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.021, 8))
    local isz = math.floor(f.size * 1.15)
    local icon = DashboardView.icon("cadeado", isz)
    local gap = icon and math.max(4, math.floor(isz * 0.4)) or 0
    local tw = TextWidget:new{ text = ctx.lock_hint, face = f, fgcolor = C.MUTED,
        max_width = width - (icon and (isz + gap) or 0) }
    local h = math.max(isz, tw:getSize().h)
    local row = icon and HorizontalGroup:new{ align = "center", icon, HorizontalSpan:new{ width = gap }, tw }
        or HorizontalGroup:new{ align = "center", tw }
    return VerticalGroup:new{ align = "center",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.LINE },
        VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = h }, row },
    }
end

DashboardView.lockFooter = lockFooter

local ACCENTS = { ["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["é"] = "É", ["ê"] = "Ê", ["í"] = "Í",
    ["ó"] = "Ó", ["ô"] = "Ô", ["õ"] = "Õ", ["ú"] = "Ú", ["ç"] = "Ç", ["ñ"] = "Ñ", ["ü"] = "Ü" }

--- Uppercase also in accented letters ("amanhã" → "AMANHÃ").
function DashboardView.upper(s)
    s = tostring(s or ""):upper()
    return (s:gsub("\195[\128-\191]", function(c) return ACCENTS[c] or c end))
end

--- Week: the next 7 days, one block per day.
--- Dot or bar with rounded corners (no zero size).
local function pill(w, h, color)
    w, h = math.max(1, math.floor(w)), math.max(1, math.floor(h))
    -- size comes from the child: KOReader's FrameContainer ignores width/height
    -- in getSize (only uses them to paint)
    return FrameContainer:new{ width = w, height = h, bordersize = 0, padding = 0, margin = 0,
        radius = math.floor(math.min(w, h) / 2), background = color,
        Widget:new{ dimen = Geom:new{ w = w, h = h } } }
end

DashboardView.pill = pill

--- 6.0.2: hollow dot (outline only): frozen day of SimpleUI's streak.
local function ring(d, color, bg)
    d = math.max(4, math.floor(d))
    local b = math.max(2, math.floor(d / 6))
    return FrameContainer:new{ bordersize = b, color = color, background = bg, padding = 0, margin = 0,
        radius = math.floor(d / 2), Widget:new{ dimen = Geom:new{ w = d - 2 * b, h = d - 2 * b } } }
end
DashboardView.ring = ring

--- Rounded progress bar: gray track and the done part in black.
local function progressPill(frac, width, h)
    frac = math.max(0, math.min(1, frac or 0))
    local done = math.floor(width * frac + 0.5)
    local track = pill(width, h, C.LINE)
    if done < h then return track end -- less than one dot: only the track
    return OverlapGroup:new{ dimen = Geom:new{ w = width, h = h }, track, pill(done, h, C.TEXT) }
end

DashboardView.progressPill = progressPill


--[==[ 7.3: the "mais N tarefas ›" / "mais N compromissos ›" line when the
     list is cut (tapping opens the window with everything) ]==]
local function moreHeight()
    local f = face(C.FACE_BOLD, fsize(0.025, 9))
    return math.max(math.floor(f.size * 1.8), require("repouso_style").touchMin())
end
local function moreRow(n, one, many, width, action)
    local f = face(C.FACE_BOLD, fsize(0.025, 9))
    local h = moreHeight()
    local txt = n == 1 and T(one) or string.format(T(many), n)
    return hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = h },
        TextWidget:new{ text = txt .. " ›", face = f, fgcolor = C.TEXT, max_width = width } }, action), h
end

local function buildWeekPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local ff = face(C.FACE_REGULAR, fsize(0.024, 8))
    local time_w = DashboardView.timeWidth(rf)
    local by_day = {}
    local today = startOfDay(ctx.now)
    for _, ev in ipairs(ctx.events or {}) do
        local d = math.max(today, startOfDay(ev.start))
        if d < today + 14 * 86400 then
            by_day[d] = by_day[d] or {}
            table.insert(by_day[d], ev)
        end
    end
    local strip, strip_h
    if ctx.week_page_strip ~= false then
        local count = {}
        for i = 0, 6 do
            local d = startOfDay(today + i * 86400 + 12 * 3600)
            count[d] = #(by_day[d] or {}) + (i > 0 and #DashboardView.ongoing(ctx.events, d + 12 * 3600) or 0)
        end
        strip, strip_h = DashboardView.weekPageStrip(ctx, width, count)
    end
    local total = 0
    for _, list in pairs(by_day) do total = total + #list end
    -- 7.26: appointment number `n`, in page order: the window opens on it
    local function nextEvent(n)
        for i = 0, 13 do
            local list = by_day[startOfDay(today + i * 86400 + 12 * 3600)] or {}
            if n <= #list then return list[n] end
            n = n - #list
        end
    end
    local label_h = sectionLabel("X", width):getSize().h
    local free_h = math.floor(ff.size * 1.8)
    -- 7.25: the row is at least 40 px, for the finger; what doesn't fit goes to "mais N compromissos ›"
    local base_h = math.floor(rf.size * 1.55)
    local min_h = math.max(base_h, require("repouso_style").px(40))
    -- 7.30: with no calendar, the button that adds one in place of the free days (holidays stay)
    local connect = ctx.calendar_empty_hint and ctx.mode ~= "screensaver" and DashboardView.emptyState(ctx,
        T("Ligue um calendário para ver seus compromissos aqui."),
        { { T("Adicionar calendário ›"), "calendar" } }, width, rf) or nil
    if connect then max_h = max_h - connect:getSize().h - Size.span.vertical_large end
    -- the 7 days always show (free ones on a discreet line); with space
    -- left, the days with events of the following week follow
    -- 7.3: also returns how many appointments fit
    local function fill(limit, air, row_h)
        air = air or 0 -- 7.18: leftover becomes spacing between days
        row_h = row_h or min_h
        local g = VerticalGroup:new{ align = "left" }
        local used, shown, days = 0, 0, 0
        if strip then
            table.insert(g, strip)
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
            used = strip_h + Size.span.vertical_large
        end
        local next_header = false
        local any_day = false
        for i = 0, 13 do
            local d = startOfDay(today + i * 86400 + 12 * 3600)
            local list = by_day[d]
            local name = DashboardView.upper(DashboardView.dayLabel(d + 12 * 3600, ctx.now))
            if i >= 7 and list and not next_header then
                if used + label_h * 3 > limit then break end
                next_header = true
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
                table.insert(g, sectionLabel(T("SEMANA SEGUINTE"), width))
                used = used + label_h + Size.span.vertical_large
            end
            if list then
                if used + label_h + math.max(label_h, row_h) + (any_day and Size.span.vertical_default + air or 0) > limit then
                    break
                end
                -- 7.0.2: a gap between days
                if any_day then
                    table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default + air })
                    used = used + Size.span.vertical_default + air
                end
                any_day, days = true, days + 1
                table.insert(g, sectionLabel(name, width, nil, true))
                used = used + label_h
                for _, ev in ipairs(list) do
                    local row, h = eventRow(ev, ctx, width, rf, time_w, row_h)
                    if used + h > limit then break end
                    table.insert(g, hitbox(row, { event = ev }))
                    used = used + h
                    shown = shown + 1
                end
            elseif i < 7 and not connect then
                local on = DashboardView.ongoing(ctx.events, d + 12 * 3600)[1]
                -- 7.32: a day inside a trip opens it
                local h = on and math.max(free_h, DashboardView.rowMin()) or free_h
                if used + h > limit then break end
                local day = LeftContainer:new{
                        dimen = Geom:new{ w = width, h = h },
                        TextWidget:new{
                            text = DashboardView.sentence(name) .. "  ·  " .. (on and (on.summary or T("(sem título)")) or T("livre")),
                            face = ff,
                            fgcolor = C.SUBTLE,
                            max_width = width,
                        },
                    }
                table.insert(g, on and hitbox(day, { event = on }) or day)
                used = used + h
            end
        end
        return g, shown, days, limit - used
    end
    local function airy(limit)
        local g, shown, days, spare = fill(limit)
        -- 7.24: it all fits: the row grows up to the touch target, as in Tasks
        local rh
        if shown == total and shown > 0 then
            rh = math.min(math.max(min_h, require("repouso_style").touchMin()), min_h + math.floor(spare / shown))
            local g1, shown1, _, spare1 = fill(limit, 0, rh)
            if shown1 == shown then g, spare = g1, spare1 else rh = nil end
        end
        local air = days > 1 and math.min(Size.span.vertical_large, math.floor(spare / days)) or 0
        if air < 2 then return g, shown end
        local g2, shown2 = fill(limit, air, rh)
        if shown2 < shown then return g, shown end
        return g2, shown2
    end
    local g, shown = airy(max_h)
    if shown < total then
        -- 7.3: the list was cut: build again with room for "mais N compromissos ›"
        g, shown = airy(max_h - moreHeight())
        if shown == 0 and min_h > base_h then -- short screen: the row shrinks before showing none
            min_h = base_h
            g, shown = airy(max_h - moreHeight())
        end
        table.insert(g, (moreRow(total - shown, "mais 1 compromisso", "mais %d compromissos", width,
            { week = true, first = nextEvent(shown + 1) })))
    end
    table.insert(group, g)
    if connect then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(group, connect)
    end
    return group
end

local TASK_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "upcoming", "POR VIR · PRÓXIMOS 7 DIAS", true }, { "later", "PRÓXIMOS PRAZOS" }, { "waiting", "AGUARDANDO" },
}

--- 6.0.2: "+ Nova tarefa" right at the top: one tap opens the keyboard.
local function newTaskRow(width)
    local row, h = DashboardView.actionRow(DashboardView.PAGE_ACTIONS.tasks({ task_list = true }), width)
    return VerticalGroup:new{ align = "left", row, VerticalSpan:new{ width = Size.span.vertical_large } },
        h + Size.span.vertical_large
end

--- Task rows by group up to `max_h`; `tap` = each row opens the task.
--- `k` (5.7): font scale (1 = that of the Tasks page).
local function taskRows(group, sel, width, max_h, parts, tap, k, row_h)
    k = k or 1
    local rf = face(C.FACE_REGULAR, fsize(0.027 * k, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022 * k, 8))
    local used, any = 0, false
    local shown, total = 0, 0 -- 7.3: how many fit and how many there are
    local listed = {}
    local label_h = sectionLabel("X", width):getSize().h
    for _, part in ipairs(parts) do
        local list = sel[part[1]] or {}
        total = total + #list
        local h = row_h or math.floor(rf.size * 1.7)
        if #list > 0 and used + label_h + math.max(label_h, h) + (any and Size.span.vertical_default or 0) <= max_h then
            -- 7.0.2: a gap between groups
            if any then
                table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
                used = used + Size.span.vertical_default
            end
            any = true
            -- 7.0.3: TaskNotes gives the groups other names (no date…)
            table.insert(
                group,
                sectionLabel(
                    T(sel.labels and sel.labels[part[1]] or part[2]) .. (part[3] and " (" .. #list .. ")" or ""),
                    width,
                    nil,
                    true
                )
            )
            used = used + label_h
            for _, it in ipairs(list) do
                if used + h > max_h then break end
                local due = it.due_text
                -- 7.26: in "Para hoje", only the time or the delay (the title already says "today")
                if part[1] == "today" and (due == "hoje" or due == T("hoje")) then due = nil end
                local due_w = 0
                local due_widget
                if due then
                    due_widget = TextWidget:new{
                        text = "  " .. due,
                        face = sf,
                        fgcolor = it.overdue and C.TEXT or C.SUBTLE,
                        bold = it.overdue or nil,
                        max_width = math.floor(width * 0.35),
                    }
                    due_w = due_widget:getSize().w
                end
                local row = HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{
                        dimen = Geom:new{ w = width - due_w, h = h },
                        TextWidget:new{
                            text = "□  " .. (it.title or ""),
                            face = rf,
                            fgcolor = C.TEXT,
                            max_width = width - due_w,
                        },
                    },
                }
                if due_widget then
                    table.insert(row, RightContainer:new{ dimen = Geom:new{ w = due_w, h = h }, due_widget })
                end
                table.insert(group, tap and hitbox(row, { task = it }) or row)
                used = used + h
                shown = shown + 1
                listed[shown] = it
            end
        end
    end
    return used, any, shown, total, listed
end


--- Tasks: focus, due today, upcoming, deadlines, waiting and projects.
local function buildTasksPage(ctx, width, max_h, titled)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(C.FACE_REGULAR, fsize(0.027, 9))
    local sel = ctx.task_list
    if not sel then
        -- 7.3 (Q5): empty state with the buttons that solve it (no menu path)
        table.insert(group, DashboardView.emptyState(ctx, T("Suas tarefas aparecem aqui."),
            -- 7.25: TaskNotes lives in the vault: with no vault, the button would have nothing to show
            { { T("Conectar o Mindwtr ›"), "mindwtr" }, ctx.has_vault and { T("Usar o TaskNotes ›"), "tasknotes" } or nil },
            width, rf))
        return group
    end
    local add_h = 0
    if not titled then group[1], add_h = newTaskRow(width) end
    -- 7.3: if the list is cut, build again with room for "mais N tarefas ›"
    -- 7.25: the row is at least 40 px, for the finger
    local base_h = math.floor(rf.size * 1.7)
    local min_h = math.max(base_h, require("repouso_style").px(48)) -- 7.31: for the finger
    local rows_g = VerticalGroup:new{ align = "left" }
    local used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h, TASK_PARTS, true, nil, min_h)
    local more_h = 0
    if shown == n_tasks and n_tasks > 0 then -- 7.9.2: with room, the row grows up to the touch target
        local spare = max_h
            - add_h
            - used
            - ((ctx.tasks_page_projects ~= false and #(sel.projects or {}) > 0) and rf.size * 6 or 0)
        local rh = math.min(
            math.max(min_h, require("repouso_style").touchMin()),
            math.floor(min_h + math.max(0, spare) / n_tasks)
        )
        rows_g = VerticalGroup:new{ align = "left" }
        used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h, TASK_PARTS, true, nil, rh)
    elseif shown < n_tasks then
        more_h = moreHeight()
        rows_g = VerticalGroup:new{ align = "left" }
        used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h - more_h, TASK_PARTS, true, nil, min_h)
        if shown == 0 and min_h > base_h then -- short screen: the row shrinks before showing none
            rows_g = VerticalGroup:new{ align = "left" }
            used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h - more_h, TASK_PARTS, true, nil, base_h)
        end
    end
    table.insert(group, rows_g)
    if shown < n_tasks then
        local n, first = shown + 1, nil -- 7.26: the first one left out: the window opens on it
        for _, part in ipairs(TASK_PARTS) do
            local list = sel[part[1]] or {}
            if n >= 1 and n <= #list then first = list[n] end
            n = n - #list
        end
        table.insert(group, (moreRow(n_tasks - shown, "mais 1 tarefa", "mais %d tarefas", width,
            { tasks = true, first = first })))
        used = used + more_h
        -- whatever is left stays empty: projects don't come after "mais"
        max_h = used + add_h
    end
    used = used + add_h
    -- active projects with progress, in the space left
    -- 7.0.2: optional (Tasks page settings)
    local projects = ctx.tasks_page_projects ~= false and sel.projects or {}
    local label_h = sectionLabel("X", width):getSize().h
    local pf = face(C.FACE_REGULAR, fsize(0.025, 9))
    local ph = math.floor(pf.size * 1.45) + math.max(4, math.floor(pf.size * 0.32)) + math.floor(pf.size * 0.6)
    if #projects > 0 and used + label_h + ph + Size.span.vertical_default <= max_h then
        if any then
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
            used = used + Size.span.vertical_default
        end
        any = true
        table.insert(group, sectionLabel(T("PROJETOS"), width, nil, true))
        used = used + label_h
        -- each project: name on the left, "7 de 9" on the right and the bar below
        local cf = face(C.FACE_REGULAR, fsize(0.021, 8))
        local bar_h = math.max(4, math.floor(pf.size * 0.32))
        local line_h = math.floor(pf.size * 1.45)
        local row_h = line_h + bar_h + math.floor(pf.size * 0.6)
        for _, pr in ipairs(projects) do
            if used + row_h > max_h then break end
            local done, total = pr.done or 0, math.max(pr.total or 0, pr.done or 0)
            local count =
                TextWidget:new{ text = string.format(T("%d de %d"), done, total), face = cf, fgcolor = C.SUBTLE }
            local cw = count:getSize().w
            local head = OverlapGroup:new{
                dimen = Geom:new{ w = width, h = line_h },
                LeftContainer:new{
                    dimen = Geom:new{ w = width, h = line_h },
                    TextWidget:new{
                        text = pr.title or "",
                        face = pf,
                        fgcolor = C.TEXT,
                        max_width = math.max(10, width - cw - 12),
                    },
                },
                RightContainer:new{ dimen = Geom:new{ w = width, h = line_h }, count },
            }
            local item = VerticalGroup:new{
                align = "left",
                head,
                VerticalSpan:new{ width = 2 },
                progressPill(total > 0 and done / total or 0, width, bar_h),
                VerticalSpan:new{ width = math.max(0, row_h - line_h - bar_h - 2) } }
            table.insert(group, hitbox(item, { projects = true }))
            used = used + row_h
        end
    end
    if not any then
        -- 7.0.4: TaskNotes chosen, but the tasks folder has not arrived yet
        local msg = sel.missing
                and T(
                    "As tarefas do TaskNotes ainda não estão no Kindle. Sincronize o cofre (Ajustes desta página). "
                        .. "No servidor, a pasta do cofre precisa ser a de cima, a que tem a pasta .obsidian."
                )
            or T("Nenhuma tarefa.")
        table.insert(group, TextBoxWidget:new{ text = msg, face = rf, width = width, fgcolor = C.SUBTLE })
    end
    return group
end

--- Panel without agenda: tasks take the middle (tapping opens the tasks window).
local function buildTasksFill(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local _, any = taskRows(group, ctx.fill_tasks, width, max_h, TASK_PARTS, false)
    if not any then return nil end
    return group
end

--- Text in up to `max` lines, with "…" if longer; measures and uses only the lines
--- the text takes (no empty line below).
local function boxLines(txt, f, color, width, max)
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    local box = TextBoxWidget:new{ text = txt or "", face = f, width = width, fgcolor = color,
        alignment = "left", height = max * lh, height_overflow_show_ellipsis = true }
    -- getAllLineCount: the lines of the whole text (getVisLineCount returns
    -- those that FIT, always `max`: a short headline got an empty line)
    local okn, nl = pcall(function() return box:getAllLineCount() end)
    if okn and nl and nl >= 1 and nl < max then
        box:free()
        box = TextBoxWidget:new{ text = txt or "", face = f, width = width, fgcolor = color,
            alignment = "left", height = nl * lh }
    end
    return box
end

--- Day label of a news item: HOJE, ONTEM or the date.
function DashboardView.newsDayLabel(t, now)
    if not t then return T("SEM DATA") end
    local d = startOfDay(t)
    local today = startOfDay(now)
    if d >= today then return T("HOJE") end
    if d >= startOfDay(today - 43200) then return T("ONTEM") end
    return os.date("%d/%m", t)
end

--[[ News (6.4; 7.5.1): on top, the Jornal do dia and Update buttons;
     then the new count and update time and the headlines,
     all the same size, separated by day with the same labels as the
     other pages. Tapping a headline opens the story. ]]
local function buildNewsPage(ctx, width, max_h, titled)
    local group = VerticalGroup:new{ align = "left" }
    local tf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local mf = face(C.FACE_REGULAR, fsize(0.020, 7))
    local items = ctx.news_items or {}
    if #items == 0 then
        -- 7.24: the button for what is missing (groups or download); no feeds, only the text
        table.insert(group, DashboardView.emptyState(ctx, ctx.news_hint or T("Nenhuma notícia guardada ainda."),
            ctx.news_action and { ctx.news_action }, width, tf))
        return group
    end
    local gap = Size.span.vertical_large
    local more_h = math.floor(tf.size * 1.8)
    local used = more_h
    local function fits(w) return used + w:getSize().h <= max_h end
    local function add(w) table.insert(group, w); used = used + w:getSize().h end
    local function meta(it)
        return TextWidget:new{
            text = (it.read and "✓ " or "") .. (it.meta or ""),
            face = mf,
            fgcolor = C.SUBTLE,
            max_width = width,
        }
    end
    -- 7.5.1: Jornal do dia and Update on top, large bordered buttons
    -- (one tap each); below, the main headline and the others by day
    -- 7.18: on the title line, when they fit
    if not titled then
        add((DashboardView.actionRow(DashboardView.PAGE_ACTIONS.news(ctx), width)))
        add(VerticalSpan:new{ width = gap })
    end
    if ctx.news_status then
        add(TextWidget:new{ text = ctx.news_status, face = mf, fgcolor = C.SUBTLE, max_width = width })
    end
    -- the main headline: the first unread one (all read: none)
    local lead
    for _, it in ipairs(items) do if not it.read then lead = it; break end end
    if lead then
        local hg = math.floor(gap / 2)
        local cell = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap },
            boxLines(lead.title, face(C.FACE_BOLD, fsize(0.034, 11)), C.TEXT, width, 3) }
        if lead.summary and lead.summary ~= "" and lead.summary ~= lead.title then
            table.insert(cell, VerticalSpan:new{ width = hg })
            table.insert(cell, boxLines(lead.summary, tf, C.MUTED, width, 3))
        end
        table.insert(cell, VerticalSpan:new{ width = hg })
        table.insert(cell, meta(lead))
        table.insert(cell, VerticalSpan:new{ width = gap })
        if fits(cell) then
            add(hitbox(cell, { news_item = lead }))
        else
            cell:free()
            lead = nil
        end
    end
    local last_label
    for _, it in ipairs(items) do
        local label = it ~= lead and DashboardView.newsDayLabel(it.time, ctx.now or os.time())
        local cell = label and VerticalGroup:new{ align = "left" }
        if label and label ~= last_label then
            table.insert(cell, VerticalSpan:new{ width = gap })
            table.insert(cell, sectionLabel(label, width, nil, true))
        end
        if cell then
            table.insert(
                cell,
                hitbox(
                    VerticalGroup:new{
                        align = "left",
                        boxLines(it.title, tf, it.read and C.SUBTLE or C.TEXT, width, 2),
                        meta(it),
                        VerticalSpan:new{ width = gap },
                    },
                    { news_item = it }
                )
            )
            if not fits(cell) then
                cell:free()
                break
            end
            last_label = label
            add(cell)
        end
    end
    table.insert(
        group,
        hitbox(
            LeftContainer:new{
                dimen = Geom:new{ w = width, h = more_h },
                TextWidget:new{
                    text = T("Todas as notícias ›"),
                    face = face(C.FACE_BOLD, fsize(0.024, 8)),
                    fgcolor = C.TEXT,
                    max_width = width,
                },
            },
            { news = true }
        )
    )
    return group
end

-- the Notes page comes in here through repouso_view_notes.lua
local PAGE_BUILDERS = { week = buildWeekPage, tasks = buildTasksPage, news = buildNewsPage }

--- Bottom margins and space above the footer, equal on ALL screens
--- (Today, Week, Tasks and the sleep screen layouts). Adjustable in the
--- menu: raise the footer (0–5, steps of 2% of height) and the space between
--- content and footer (0 small, 1 medium, 2 large).
function DashboardView.footerMetrics(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin = math.floor(math.min(sw, sh) * 0.06)
    -- at the bottom, a bit more: the top bar text already sits a few pixels
    -- below the margin; this way the ink is the same distance from the edge
    local margin_b = margin + math.floor(margin * 0.11)
    local lift = math.max(0, math.min(5, math.floor(tonumber(ctx.footer_lift) or 0)))
    margin_b = margin_b + math.floor(sh * 0.02 * lift)
    local gap_k = ({ [0] = 0.022, [1] = 0.04, [2] = 0.06 })[math.floor(tonumber(ctx.footer_gap) or 1)] or 0.04
    local gap = math.max(Size.span.vertical_large * 2, math.floor(sh * gap_k))
    return margin, margin_b, gap
end

local function buildPage(ctx, width, height)
    local top = buildTopBar(ctx, width)
    local dots = pageDots(ctx, width)
    local title_f = face(C.FACE_BOLD, fsize(0.045, 14))
    local title = TextWidget:new{
        text = T(DashboardView.PAGE_TITLES[ctx.page] or ""),
        face = title_f,
        fgcolor = C.TEXT,
        max_width = width,
    }
    local _, _, dots_gap = DashboardView.footerMetrics(ctx)
    dots_gap = DashboardView.tabGap(dots, dots_gap)
    -- 6.0.1: the two spaces that actually go in (with 3, the page came out
    -- shorter and centered: reminder and tabs 5 px off from Today's)
    local fixed = top:getSize().h + title:getSize().h + dots:getSize().h + Size.span.vertical_large * 2 + dots_gap
    local acts = DashboardView.PAGE_ACTIONS[ctx.page] and DashboardView.PAGE_ACTIONS[ctx.page](ctx)
    local head = acts and DashboardView.titleRow(title, acts, width)
    local ok, body = pcall(PAGE_BUILDERS[ctx.page], ctx, width, height - fixed, head ~= nil)
    if not ok then
        logger.warn("Repouso: erro ao montar página:", body)
        body = TextWidget:new{
            text = T("Esta página não abriu."),
            face = face(C.FACE_REGULAR, fsize(0.026, 9)),
            fgcolor = C.SUBTLE,
        }
    end
    local spare = math.max(0, height - fixed - body:getSize().h)
    return VerticalGroup:new{ align = "left",
        top,
        head or VerticalGroup:new{ align = "left", VerticalSpan:new{ width = Size.span.vertical_large },
            title, VerticalSpan:new{ width = Size.span.vertical_large } },
        body,
        VerticalSpan:new{ width = spare + dots_gap },
        dots,
    }
end

--- 5.7: panel with tasks highlighted: focus, today, next actions and
--- deadlines, in larger text, right below the clock and weather. Each row
--- opens the task; with nothing pending, a short line (the rest is for agenda).
local FOCUS_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "later", "PRÓXIMOS PRAZOS" },
}
function DashboardView.buildTaskFocus(ctx, width, max_h, min_row)
    local sel = ctx.task_focus
    if type(sel) ~= "table" then return nil end
    local group = VerticalGroup:new{ align = "left" }
    local used, any, _, _, listed = taskRows(group, sel, width, max_h, FOCUS_PARTS, true, 1.12, min_row)
    if any then
        -- 6.0.2: + Nova tarefa at the end, if it fits
        local add, add_h = newTaskRow(width, 1.12)
        if used + add_h <= max_h then table.insert(group, add) else add:free() end
        return group, listed
    end
    group:free()
    -- 6.6.8: groups hidden in Settings: no "Nada pendente" (there may be tasks in them)
    if ctx.task_groups_filtered then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.029, 10))
    local label = sectionLabel(T("TAREFAS"), width)
    local line = TextWidget:new{ text = T("Nada pendente para hoje ✓"), face = f, fgcolor = C.MUTED, max_width = width }
    if label:getSize().h + line:getSize().h > max_h then label:free(); line:free(); return nil end
    return hitbox(VerticalGroup:new{ align = "left", label,
        LeftContainer:new{ dimen = Geom:new{ w = width, h = math.floor(f.size * 1.7) }, line } }, { tasks = true })
end

DashboardView._PAGE_BUILDERS = PAGE_BUILDERS
DashboardView._buildPage = buildPage
DashboardView._buildTasksFill = buildTasksFill

end
