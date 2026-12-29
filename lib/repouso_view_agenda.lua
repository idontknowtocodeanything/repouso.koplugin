--[[--
Agenda: event rows, week band and the agenda block (6.1: moved out of repouso_view.lua).
Loaded by repouso_view.lua: require("repouso_view_agenda")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local I18n = P.I18n
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local RightContainer = P.RightContainer
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
local startOfDay = P.startOfDay
---------------------------------------------------------------------------
-- Agenda
---------------------------------------------------------------------------
--- 5.5: event title with the location, without cutting the location midway. Tries the
--- whole location, then without the last parts ("Rua X, 10, Bairro, Cidade"
--- → "Rua X, 10" → "Rua X"); if not even the first part fits, only the
--- title stays. `fits(text)` says whether the text fits.
function DashboardView.titleWithLocation(summary, location, fits)
    summary = summary or ""
    location = tostring(location or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if location == "" then return summary end
    local parts = {}
    for raw in location:gmatch("[^,]+") do
        local part = raw:gsub("^ ", ""):gsub(" $", "")
        if part ~= "" then parts[#parts + 1] = part end
    end
    for n = #parts, 1, -1 do
        local text = summary .. " · " .. table.concat(parts, ", ", 1, n)
        if fits(text) then return text end
    end
    return summary
end

--- What goes in place of the time: "Prazo" (task without time), "Dia todo", or nil.
function DashboardView.dayWord(ev)
    return ev.all_day and (ev.is_task and T("Prazo") or T("Dia todo")) or nil
end

--- 7.24: the agenda without today's untimed tasks that the same page already lists by
--- name (`listed`: those that actually show); the others stay in the agenda.
--- Returns the context to build the agenda (the same, if nothing goes).
function DashboardView.withoutListed(ctx, listed)
    local events, now = ctx.events, ctx.now
    local seen, out = {}, {}
    for _, it in ipairs(listed or {}) do if it.order then seen[it.order] = true end end
    if next(seen) == nil or not events then return ctx end
    local today = startOfDay(now)
    for _, e in ipairs(events) do
        local order = e.is_task and e.all_day and type(e.task) == "table" and e.task.order
        if not (order and seen[order] and startOfDay(e.start) == today) then out[#out + 1] = e end
    end
    if #out == #events then return ctx end
    -- there were only tasks: "Nenhum evento", without the invitation to connect a calendar
    return setmetatable({ events = out, calendar_empty_hint = #out > 0 and ctx.calendar_empty_hint }, { __index = ctx })
end

--- 7.26: the agenda without today's tasks whose time has passed, when there is an appointment
--- (or a timed task) to come: in a one-row agenda, they hid it. They
--- stay on the tasks line, in Week and in Tasks. With nothing to come, they stay.
function DashboardView.withoutPast(ctx)
    local events = ctx.events or {}
    local limit = (ctx.now or os.time()) - 60
    local out, coming = {}, false
    for _, e in ipairs(events) do
        local timed_task = e.is_task and not e.all_day
        if not (timed_task and (e.finish or e.start) < limit) then
            out[#out + 1] = e
            coming = coming or timed_task or not (e.is_task or e.is_holiday)
        end
    end
    if not coming or #out == #events then return ctx end
    return setmetatable({ events = out }, { __index = ctx })
end

--- 7.28: the time column: "Dia todo" and 16 px to the title.
function DashboardView.timeWidth(f)
    local w = TextWidget:new{ text = T("Dia todo"), face = f, bold = true }
    local n = w:getSize().w
    w:free()
    return n + require("repouso_style").px(16)
end

local function eventRow(ev, ctx, width, row_face, time_w, row_h)
    local now = ctx.now
    local time_text
    if ev.all_day then
        time_text = DashboardView.dayWord(ev)
    elseif ev.start <= now and (ev.finish or ev.start) > now then
        time_text = T("Agora")
    else
        time_text = os.date("%H:%M", ev.start)
    end
    local title = ev.summary or ""
    local h = row_h or math.floor(row_face.size * 1.55)
    -- calendar tag (only when there is more than one)
    local tag, tag_w = nil, 0
    if ctx.calendar_tags and ev.calendar and ev.calendar ~= "" then
        tag = TextWidget:new{ text = "  " .. ev.calendar, face = face(C.FACE_REGULAR, fsize(0.022, 8)),
                              fgcolor = C.SUBTLE, max_width = math.floor(width * 0.24) }
        tag_w = tag:getSize().w
    end
    local title_w = width - time_w - tag_w
    if ctx.show_location and ev.location and ev.location ~= "" then
        title = DashboardView.titleWithLocation(title, ev.location, function(t)
            local probe = TextWidget:new{ text = t, face = row_face }
            local fits = probe:getSize().w <= title_w
            probe:free()
            return fits
        end)
    end
    local row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = time_w, h = h },
            TextWidget:new{ text = time_text, face = row_face, bold = true,
                            fgcolor = C.TEXT, max_width = time_w },
        },
        LeftContainer:new{
            dimen = Geom:new{ w = title_w, h = h },
            TextWidget:new{ text = title, face = row_face, fgcolor = C.TEXT,
                            max_width = title_w },
        },
    }
    if tag then
        table.insert(row, RightContainer:new{ dimen = Geom:new{ w = tag_w, h = h }, tag })
    end
    return row, h
end

--- Week band as text (to know whether it changed from one minute to the next).
function DashboardView.weekStripText(strip)
    local parts = {}
    for _, d in ipairs(strip or {}) do
        parts[#parts + 1] = d.label .. (d.today and "*" or "") .. (d.has and "." or "")
    end
    return table.concat(parts, " ")
end

--- The next 7 days from today: { label = "sáb", today, has }.
local WD_PT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
function DashboardView.weekStrip(events, now)
    local d = os.date("*t", now)
    d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
    local noon = os.time(d)
    local has = {}
    for _, ev in ipairs(events or {}) do
        local s = ev.start
        local f = math.max(ev.finish or s, s + 1) - 1
        local t = math.max(s, startOfDay(now)) -- 7.32: from today on: 8 days since the start left out a long trip
        local guard = 0
        while t <= f and guard < 8 do
            has[os.date("%Y-%m-%d", t)] = true
            local n = os.date("*t", t)
            t = os.time{ year = n.year, month = n.month, day = n.day + 1, hour = 0 }
            guard = guard + 1
        end
        has[os.date("%Y-%m-%d", f)] = true
    end
    local out = {}
    for i = 0, 6 do
        local t = noon + i * 86400
        out[#out + 1] = {
            label = ((I18n and I18n.lang ~= "pt") and I18n.names("WEEKDAYS_SHORT") or WD_PT)[tonumber(
                os.date("%w", t)
            ) + 1],
            today = i == 0,
            has = has[os.date("%Y-%m-%d", t)] or false,
        }
    end
    return out
end

--- 7.32: the events begun on an earlier day that still take this one (`noon`: its
--- midday): a trip shows on its first day, and the others are not free.
function DashboardView.ongoing(events, noon)
    local out, day = {}, startOfDay(noon)
    for _, e in ipairs(events or {}) do
        if e.start and e.start < day and (e.finish or e.start) > noon then out[#out + 1] = e end
    end
    return out
end

--- 7.0.2: the week band at the top of the Week page: the 7 days, the day
--- number and a dot per event (up to 3); today highlighted (inverted).
function DashboardView.weekPageStrip(ctx, width, count)
    local CenterContainer, FrameContainer, Size = P.CenterContainer, P.FrameContainer, P.Size
    local strip = DashboardView.weekStrip(nil, ctx.now)
    local col_w = math.floor(width / 7)
    local lf = face(C.FACE_REGULAR, fsize(0.021, 8))
    local nf = face(C.FACE_BOLD, fsize(0.030, 10))
    local df = face(C.FACE_BOLD, fsize(0.020, 8))
    local row = HorizontalGroup:new{ align = "top" }
    local today = startOfDay(ctx.now)
    for i, d in ipairs(strip) do
        local t = today + (i - 1) * 86400 + 12 * 3600
        local n = count[startOfDay(t)] or 0
        local fg = d.today and C.BG or C.TEXT
        local col = VerticalGroup:new{ align = "center",
            TextWidget:new{ text = d.label, face = lf, fgcolor = d.today and C.BG or C.MUTED, max_width = col_w - 4 },
            TextWidget:new{ text = os.date("%d", t):gsub("^0", ""), face = nf, fgcolor = fg, max_width = col_w - 4 },
            TextWidget:new{ text = n > 0 and string.rep("•", math.min(n, 3)) or " ", face = df, fgcolor = fg },
        }
        local h = col:getSize().h + Size.padding.small * 2
        local cell = CenterContainer:new{ dimen = Geom:new{ w = col_w - 4, h = h }, col }
        if d.today then
            cell = FrameContainer:new{ bordersize = 0, padding = 0, margin = 0, radius = Size.radius.window,
                background = C.TEXT, cell }
        end
        -- 7.4: a tap on the day opens the window with what is on it
        table.insert(
            row,
            hitbox(
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = h }, cell },
                { week_day = startOfDay(t) }
            )
        )
    end
    return row, row:getSize().h
end

--- 7.25: the appointment or task rows (`key`) in a block: how many and the height.
local function rowsOf(w, key, depth)
    local n, h = 0, 0
    for _, x in ipairs(type(w) == "table" and w or {}) do
        if type(x) == "table" and type(x.action) == "table" and x.action[key] then
            n, h = n + 1, x:getSize().h
        elseif type(x) == "table" and (depth or 0) < 1 then
            local n2, h2 = rowsOf(x, key, (depth or 0) + 1)
            if n2 > 0 then n, h = n + n2, h2 end
        end
    end
    return n, h
end
DashboardView.rowsOf = rowsOf

--- 7.25: Today: leftover screen grows the rows up to the touch target (7.31: 54 px), easier
--- to hit with a finger. `blocks` = { { w, key, build(height, row) }, ... }: the `w`
--- is replaced if the same rows fit. Returns the leftover that remains.
function DashboardView.growRows(blocks, spare)
    local target, n = require("repouso_style").touchMin(), 0
    for _, b in ipairs(blocks) do
        b.n, b.h = rowsOf(b.w, b.key)
        n = n + b.n
    end
    local each = n > 0 and math.floor(spare / n) or 0
    for _, b in ipairs(blocks) do
        local d = math.min(target - b.h, each)
        if b.n > 0 and d > 1 then
            local old = DashboardView.heightOf(b.w)
            local ok, new = pcall(b.build, old + d * b.n, b.h + d)
            if ok and new then
                local grown = DashboardView.heightOf(new)
                if rowsOf(new, b.key) == b.n and grown <= old + d * b.n then
                    if b.w.free then pcall(b.w.free, b.w) end
                    b.w, spare = new, spare - (grown - old)
                elseif new.free then
                    pcall(new.free, new)
                end
            end
        end
    end
    return spare
end

--- 7.31: without the "dia todo" ones that, before appointment `ev`, keep it from fitting the height.
function DashboardView.pinned(events, ev, used, max_height, row_h)
    local out, at = {}, nil
    for i, e in ipairs(events) do
        out[i] = e
        if e == ev then at = i end
    end
    local fit = math.max(1, math.floor((max_height - used) / row_h))
    for i = (at or 0) - 1, 1, -1 do
        if at <= fit then break end
        if out[i].all_day then table.remove(out, i); at = at - 1 end
    end
    return out
end

--- 7.32: what the AGENDA label says when something did not fit: "+ 2 hoje" if it is from today;
--- on the panel, where the label opens the week, "Semana ›". nil: nothing to say (the sleep screen).
function DashboardView.moreEvents(today, panel)
    if today > 0 then return string.format(T("+ %d hoje"), today) .. (panel and " ›" or "") end
    return panel and T("Semana") .. " ›" or nil
end

--- Does it count as today (it starts today or was already going)?
--- Tasks do not count: they have their own line ("4 tarefas para hoje").
function DashboardView.isToday(e, now) return not e.is_task and startOfDay(e.start) <= startOfDay(now) end

-- `min_row`: the row height (7.31: on the Today tab, the tappable one; the label too)
local function buildAgenda(ctx, width, max_height, min_row)
    ctx = DashboardView.withoutPast(ctx)
    local group = VerticalGroup:new{ align = "left" }
    local function head(txt, right)
        local w = sectionLabel(txt, width, right)
        if not min_row or min_row < DashboardView.rowMin() then return w end
        return DashboardView.tapLabel(w, P.Size.span.vertical_large * 2, { week = true })
    end
    local label = sectionLabel(T("AGENDA"), width)
    table.insert(group, label)
    local k = ctx.agenda_scale or 1 -- larger fonts in the today-only agenda
    local row_face = face(C.FACE_REGULAR, fsize(0.03 * k, 10))
    local day_face = face(C.FACE_BOLD, fsize(0.028 * k, 9))
    local msg_face = face(C.FACE_REGULAR, fsize(0.028 * k, 9))

    local events = ctx.events or {}
    if #events == 0 then
        -- 7.3 (Q5): without calendar, on the panel: the button that connects one
        if ctx.calendar_empty_hint and ctx.mode ~= "screensaver" then
            table.insert(group, DashboardView.emptyState(ctx, T("Ligue um calendário para ver seus compromissos aqui."),
                { { T("Adicionar calendário ›"), "calendar" } }, width, msg_face))
            return group
        end
        local text = ctx.calendar_empty_hint
            or string.format(T("Nenhum evento nos próximos %d dias."), ctx.days_ahead or 7)
        table.insert(group, TextBoxWidget:new{
            text = text, face = msg_face, width = width, fgcolor = C.SUBTLE,
        })
        local less = min_row and min_row - DashboardView.heightOf(group) or 0
        if less > 0 then table.insert(group, P.VerticalSpan:new{ width = less }) end
        return group
    end

    local time_width = DashboardView.timeWidth(row_face)

    -- 7.26: the first day always goes in the label ("AGENDA · HOJE"): its line is left
    -- for one more appointment
    local shown = 0
    group.names = {} -- the appointments that fitted (the Today page does not repeat them under the date)
    local last_day = DashboardView.dayLabel(math.max(events[1].start, startOfDay(ctx.now)), ctx.now)
    local label_text = T("AGENDA") .. " · " .. DashboardView.upper(last_day)
    group[1] = head(label_text)
    local used = group[1]:getSize().h
    local max_events = ctx.max_events or 8
    local total = #events
    if ctx._pin then events = DashboardView.pinned(events, ctx._pin, used, max_height, min_row or math.floor(row_face.size * 1.6)) end
    for _, ev in ipairs(events) do
        if shown >= max_events then break end
        local day_text = DashboardView.dayLabel(math.max(ev.start, startOfDay(ctx.now)), ctx.now)
        local need_header = day_text ~= last_day
        local header, header_h
        if need_header then
            header = LeftContainer:new{
                dimen = Geom:new{ w = width, h = math.floor(day_face.size * 1.6) },
                TextWidget:new{ text = day_text, face = day_face, fgcolor = C.MUTED },
            }
            header_h = header:getSize().h
        end
        local row, row_h = eventRow(ev, ctx, width, row_face, time_width, min_row)
        local needed = row_h + (header_h or 0)
        if used + needed > max_height then
            break
        end
        if header then
            table.insert(group, header)
            last_day = day_text
        end
        -- each event is tappable (opens the details); the rest of the agenda opens the week
        table.insert(group, hitbox(row, { event = ev }))
        used = used + needed
        shown = shown + 1
        group.names[ev] = true
    end
    -- 7.24: only holidays and no calendar connected: the button stays, if it fits
    if ctx.calendar_empty_hint and ctx.mode ~= "screensaver" and shown == total then
        local only = true
        for _, ev in ipairs(events) do only = only and ev.is_holiday == true end
        local gap = P.Size.span.vertical_large
        local more = only and DashboardView.emptyState(ctx, T("Ligue um calendário para ver seus compromissos aqui."),
            { { T("Adicionar calendário ›"), "calendar" } }, width, msg_face)
        if more and used + gap + more:getSize().h <= max_height then
            table.insert(group, P.VerticalSpan:new{ width = gap })
            table.insert(group, more)
        elseif more and more.free then more:free() end
    end
    -- 7.9.2: what did not fit, in the label (takes no line: always shows)
    if shown < total then
        local today = 0
        for _, ev in ipairs(ctx.events) do
            if not group.names[ev] and DashboardView.isToday(ev, ctx.now) then today = today + 1 end
        end
        group[1] = head(label_text, DashboardView.moreEvents(today, ctx.mode ~= "screensaver"))
    end
    return group, shown
end

P.eventRow, P.WD_PT = eventRow, WD_PT
DashboardView._buildAgenda = buildAgenda

end
