--[[--
7.6.0: Sheet layout, inspired by the EinkDashboard layout: full-width bands,
separated by a rule. At the top, the spaced weekday, the big
clock and the date; then the weather (city and condition on the left, big
temperature on the right, high, low, humidity and wind below), the agenda
(label, the day in bold, time in grey and the title) and the numbered tasks.
What does not fit is left out, from the bottom up.
Loaded by repouso_view.lua: require("repouso_view_sheet")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local mark = P.mark
local startOfDay = P.startOfDay
local function ts(kind) return DashboardView.tsize(kind) end
local function gray() return C.SECONDARY or C.MUTED end

local function deg(v) return v and string.format("%d°", math.floor(v + 0.5)) or "--°" end

local function line(text, f, color, width)
    return TextWidget:new{ text = text, face = f, fgcolor = color, max_width = width }
end

local function rule(width)
    return LineWidget:new{ dimen = Geom:new{ w = width, h = math.max(1, Size.line.medium or 2) }, background = C.TEXT }
end

--- Small spaced label ("AGENDA"), in grey, like EinkDashboard's.
local function label(text, width)
    return DashboardView.capsLabel(T(text), width)
end

-- top: spaced weekday, clock, date
local function header(ctx, width)
    local now = ctx.now
    local g = VerticalGroup:new{ align = "center" }
    local wd = DashboardView.formatLongDate(now)
    local comma = wd:find(",")
    local day_name = comma and wd:sub(1, comma - 1) or wd
    local rest = comma and wd:sub(comma + 2) or ""
    local dn = DashboardView.trackedText(day_name, face(C.FACE_REGULAR, fsize(0.028, 10)), C.TEXT, width)
    g[#g + 1] = CenterContainer:new{ dimen = Geom:new{ w = width, h = dn:getSize().h }, dn }
    g[#g + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    if ctx.mode ~= "screensaver" or is_clock or not locked then
        local txt = os.date("%H:%M", now)
        -- 7.10.2: the chosen size and bold apply here too
        local size = fsize(0.17 * (({ small = 0.75, large = 1.35 })[ctx.clock_size] or 1)
            * (ctx._lean and 0.6 or 1), 26)
        local cface = ctx.clock_bold == false and C.FACE_REGULAR or C.FACE_BOLD
        local style = (ctx.clock_style == "flip" or ctx.clock_style == "module") and ctx.clock_style or nil
        local clock
        for i = 1, 8 do
            if style then
                clock = require("repouso_clockstyles").build(style, txt, cface, math.floor(size * 0.8), {
                    C = C,
                    FrameContainer = P.FrameContainer,
                    HorizontalGroup = HorizontalGroup,
                    HorizontalSpan = HorizontalSpan,
                    OverlapGroup = OverlapGroup,
                    LineWidget = LineWidget,
                    CenterContainer = CenterContainer,
                    TextWidget = TextWidget,
                    Geom = Geom,
                    Size = Size,
                    face = face,
                })
            else
                clock = TextWidget:new{ text = txt, face = face(cface, size), fgcolor = C.TEXT }
            end
            local cw = clock:getSize().w
            if i == 8 or cw <= width * 0.97 then break end
            clock:free()
            size = math.min(size - 1, math.floor(size * width * 0.97 / cw))
        end
        -- 7.31: on the Today tab, without part of the font's slack above and below the numbers
        local cut = ctx.mode == "standby" and not style and math.floor(clock:getSize().h * 0.125) or 0
        g[#g + 1] = mark(
            "clock",
            CenterContainer:new{
                dimen = Geom:new{ w = width, h = clock:getSize().h - 2 * cut + (style and 2 * require("repouso_style").gap(0.010, 4, DashboardView.font_scale) or 0) },
                ctx.mode == "standby" and clock or hitbox(clock, { month = true }),
            },
            txt,
            "sheet:" .. size .. ":" .. cface .. ":" .. (style or "")
        )
    elseif locked then
        g[#g + 1] = CenterContainer:new{ dimen = Geom:new{ w = width, h = fsize(0.06, 16) },
            line(locked, face(C.FACE_BOLD, fsize(0.045, 14)), C.TEXT, width) }
    end
    if rest ~= "" then
        local d = line(rest, face(C.FACE_REGULAR, ts("body")), gray(), width)
        g[#g + 1] = CenterContainer:new{ dimen = Geom:new{ w = width, h = d:getSize().h }, ctx.mode == "standby" and d or hitbox(d, { month = true }) }
    end
    return ctx.mode == "standby" and hitbox(g, { month = true }) or g -- 7.31: a single target, with the date
end

-- weather: city and condition | big temperature; the numbers below
local function weather(ctx, width)
    local w = ctx.weather
    if type(w) ~= "table" or not w.current then return nil end
    local cur = w.current
    local today = startOfDay(ctx.now)
    local fc
    for _, d in ipairs(w.daily or {}) do if startOfDay(d.date) == today then fc = d; break end end
    local shown = not cur.temp and cur.range or deg(cur.temp)
    local city = ctx.weather_city and ctx.weather_city ~= "" and ctx.weather_city:gsub(",.*$", "") or T("Clima")
    local okd, desc = pcall(function() return require("repouso_weather").describe(cur.code) end)
    if not okd or desc == "" then desc = nil end
    if ctx._lean then -- 7.24: landscape, a single line
        local f = face(C.FACE_BOLD, ts("body"))
        local t = TextWidget:new{ text = shown, face = f, fgcolor = C.TEXT }
        local dimen = Geom:new{ w = width, h = t:getSize().h }
        local box = hitbox(OverlapGroup:new{ dimen = dimen, LeftContainer:new{ dimen = dimen,
            line(city .. (desc and " · " .. desc or ""), f, C.TEXT, math.max(10, width - t:getSize().w * 2)) },
            RightContainer:new{ dimen = dimen, t } }, { weather = true })
        box.up = Size.span.vertical_large * 2 -- 7.31: with the gap up to the rules
        return box
    end
    local temp = TextWidget:new{ text = shown, face = face(C.FACE_BOLD, ts("big")), fgcolor = C.TEXT }
    local tw = temp:getSize().w
    local left_w = math.max(10, width - tw - Size.span.horizontal_default * 2)
    local left = VerticalGroup:new{ align = "left" }
    left[#left + 1] = line(city, face(C.FACE_BOLD, ts("title")), C.TEXT, left_w)
    if desc then
        left[#left + 1] = line(desc, face(C.FACE_REGULAR, ts("body")), gray(), left_w)
    end
    local h = math.max(left:getSize().h, temp:getSize().h)
    local top = OverlapGroup:new{ dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
        RightContainer:new{ dimen = Geom:new{ w = width, h = h }, temp } }
    local bits = {}
    if fc and fc.tmax and not cur.range then
        bits[#bits + 1] = T("Máx") .. " " .. deg(fc.tmax)
        bits[#bits + 1] = T("Mín") .. " " .. deg(fc.tmin)
    end
    if cur.humidity then bits[#bits + 1] = string.format(T("Umidade %d%%"), math.floor(cur.humidity + 0.5)) end
    if cur.wind then bits[#bits + 1] = string.format(T("Vento %d km/h"), math.floor(cur.wind + 0.5)) end
    local g = VerticalGroup:new{ align = "left", top }
    if #bits > 0 then
        g[#g + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
        g[#g + 1] = line(table.concat(bits, "    "), face(C.FACE_REGULAR, ts("label")), C.TEXT, width)
    end
    return hitbox(g, { weather = true })
end

-- 7.8: "+3" in grey when room ran out
local function more(n, f, width)
    return line("+" .. n, f, gray(), width)
end

-- agenda: the day in bold; "09:00  Reunião" (7.18: the time in bold, as on the
-- other screens; the "+N" stays on the label line, as in tasks)
-- 7.31: on the panel (`min_row`), full-width rows and the label is tappable too
local function above() return 4 * Size.span.vertical_large + math.max(1, Size.line.medium or 2) end
local function head(w, panel, action, width)
    if not panel then return w end
    w = LeftContainer:new{ dimen = Geom:new{ w = width, h = w:getSize().h }, w }
    return DashboardView.tapLabel(w, above(), action)
end

-- (also returns how many fit and how many there are). 7.28: `body`, another font size
-- (the sleep screen's "body_lock"); `most`, at most this many
local function agenda(ctx, width, max_h, min_row, body, most)
    body = body or "body"
    local events = ctx.events or {}
    local g = VerticalGroup:new{ align = "left", label("AGENDA", width) }
    local df = face(C.FACE_BOLD, ts(body))
    local tf, ef = df, face(C.FACE_REGULAR, ts(body))
    local tw = 0
    for _, s0 in ipairs({ "00:00", T("Dia todo"), T("Prazo") }) do
        local m = TextWidget:new{ text = s0, face = tf }
        tw = math.max(tw, m:getSize().w)
        m:free()
    end
    local gap = Size.span.horizontal_default * 2
    local panel = min_row and ctx.mode == "standby" -- (the sleep screen also passes the height)
    local row_h = min_row or math.floor(ef.size * 1.6)
    local used, last_day, shown, said = DashboardView.heightOf(g), nil, 0, nil
    local now = ctx.now
    local pending = {}
    for _, e in ipairs(events) do
        local fin = e.finish or e.start
        if e.start and (fin or 0) >= now - 60 then pending[#pending + 1] = e end
    end
    -- 7.26: the first day always goes in the label ("AGENDA · HOJE"), as in the other layouts
    if pending[1] then
        last_day = startOfDay(math.max(pending[1].start, startOfDay(now)))
        g[1] = label(T("AGENDA") .. " · " .. DashboardView.upper(DashboardView.dayLabel(last_day, now)), width)
        used = math.max(g[1]:getSize().h, panel and DashboardView.rowMin() - above() or 0)
    end
    for k, e in ipairs(pending) do
        local day = startOfDay(math.max(e.start, startOfDay(now)))
        local rows = {}
        if day ~= last_day then rows[#rows + 1] = line(DashboardView.dayLabel(day, now), df, C.TEXT, width) end
        local row = HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = tw, h = row_h },
                line(e.all_day and (e.is_task and T("Prazo") or T("Dia todo")) or os.date("%H:%M", e.start),
                    tf, C.TEXT, tw) },
            HorizontalSpan:new{ width = gap },
            line(e.summary or "", ef, C.TEXT, width - tw - gap) }
        rows[#rows + 1] = hitbox(panel and LeftContainer:new{ dimen = Geom:new{ w = width, h = row_h }, row } or row,
            { event = e })
        local need = 0
        for _, r in ipairs(rows) do need = need + r:getSize().h end
        if used + need > max_h or shown >= (most or 6) then
            for _, r in ipairs(rows) do r:free() end
            local today = 0
            for i = k, #pending do today = today + (DashboardView.isToday(pending[i], now) and 1 or 0) end
            said = DashboardView.moreEvents(today, ctx.mode ~= "screensaver")
            break
        end
        for _, r in ipairs(rows) do g[#g + 1] = r end
        used, last_day, shown = used + need, day, shown + 1
    end
    if #pending == 0 then
        local empty = line(T("Nada na agenda."), ef, gray(), width)
        if used + empty:getSize().h > max_h then g:free(); return nil end
        g[#g + 1] = empty
    elseif said then
        local h = g[1]:getSize().h
        g[1] = OverlapGroup:new{
            dimen = Geom:new{ w = width, h = h },
            g[1],
            RightContainer:new{
                dimen = Geom:new{ w = width, h = h },
                line(said, face(panel and C.FACE_BOLD or C.FACE_REGULAR, ts("label")), panel and C.TEXT or gray(), width),
            },
        }
    end
    if #pending == 0 and panel then
        return hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = math.max(min_row, g:getSize().h) }, g }, { week = true }), 0, 0
    end
    if #pending > 0 then g[1] = head(g[1], panel, { week = true }, width) end
    return hitbox(g, { week = true }), shown, #pending
end

-- numbered tasks: "1.  Devolver os livros". 7.10: the whole height for them:
-- the "+N" stays on the TAREFAS line, and the group (next actions, Inbox),
-- in grey, to the right of its first task
local function tasks(ctx, width, max_h, min_row, body, most)
    body = body or "body"
    local list = ctx.sheet_tasks
    if type(list) ~= "table" or #list == 0 then return nil end
    local nf, tf = face(C.FACE_BOLD, ts(body)), face(C.FACE_REGULAR, ts(body))
    local lf = face(C.FACE_REGULAR, ts("label"))
    local group = list.group or {}
    local last = group[1] or ctx.sheet_tasks_title or "Para hoje"
    local panel = min_row and ctx.mode == "standby"
    -- 7.31: on the panel, the group goes in the label ("TAREFAS · PARA HOJE"), like the day in the agenda
    local caps = panel and label(T("TAREFAS") .. " · " .. DashboardView.upper(T(last)), width) or label("TAREFAS", width)
    local title = panel and VerticalSpan:new{ width = 0 } or line(T(last), nf, C.TEXT, width)
    local caps_h = caps:getSize().h
    local h = min_row or math.floor(tf.size * 1.6)
    local total = tonumber(list.total) or #list
    local shown = math.min(#list, most or #list, math.floor((max_h - caps_h - title:getSize().h) / h))
    if shown < 1 then caps:free(); if title.free then title:free() end; return nil end
    if total > shown then
        if panel then caps:free(); caps = label("TAREFAS", width) end -- 7.34: with "+N", without the first group's name
        caps = OverlapGroup:new{ dimen = Geom:new{ w = width, h = caps_h }, caps,
            RightContainer:new{ dimen = Geom:new{ w = width, h = caps_h }, more(total - shown, lf, width) } }
    end
    local g = VerticalGroup:new{ align = "left", head(caps, panel, { tasks = true }, width), title }
    local num_w = TextWidget:new{ text = shown > 9 and "00. " or "0.  ", face = nf }
    local nw = num_w:getSize().w
    num_w:free()
    for i = 1, shown do
        local it, tag, tag_w = list[i], nil, 0
        if group[i] and group[i] ~= last then
            last = group[i]
            tag = line(T(last), lf, gray(), math.floor(width * 0.4))
            tag_w = tag:getSize().w + Size.span.horizontal_default * 2
        end
        local row = HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = nw, h = h }, line(i .. ".", nf, gray(), nw) },
            LeftContainer:new{
                dimen = Geom:new{ w = width - nw - tag_w, h = h },
                line(it.title or "", tf, C.TEXT, width - nw - tag_w),
            },
            tag and RightContainer:new{ dimen = Geom:new{ w = tag_w, h = h }, tag } or nil,
        }
        g[#g + 1] = hitbox(row, { task = it })
    end
    return g, shown, total
end

-- 7.8: sun, moon, season and holiday (formerly the Almanac), the two
-- most important lines now: "SOL   põe-se às 18:42"
local function almanacBand(ctx, width)
    if not ctx.almanac or not DashboardView.almanacFacts then return nil end
    local ok, rows = pcall(DashboardView.almanacFacts, ctx, ctx.almanac)
    if not ok or type(rows) ~= "table" or #rows == 0 then return nil end
    local lf, vf = face(C.FACE_REGULAR, ts("label")), face(C.FACE_REGULAR, ts("body"))
    local lw = 0
    for k = 1, math.min(2, #rows) do
        local m = TextWidget:new{ text = rows[k][1], face = lf }
        lw = math.max(lw, m:getSize().w)
        m:free()
    end
    local gap = Size.span.horizontal_default * 2
    local g = VerticalGroup:new{ align = "left" }
    for k = 1, math.min(2, #rows) do
        local h = math.floor(vf.size * 1.6)
        g[#g + 1] = HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = lw, h = h }, line(rows[k][1], lf, gray(), lw) },
            HorizontalSpan:new{ width = gap },
            line(rows[k][2] or "", vf, C.TEXT, width - lw - gap) }
    end
    return g
end

-- 7.8: the open book on one line: "LENDO  O nome do livro · 42%"
local function bookBand(ctx, width, b)
    b = b or ctx.sheet_book
    if type(b) ~= "table" or not b.title then return nil end
    local lf, bf = face(C.FACE_REGULAR, ts("label")), face(C.FACE_BOLD, ts("body"))
    local lab = DashboardView.capsLabel(T("LENDO"), width)
    local lw = lab:getSize().w
    local gap = Size.span.horizontal_default * 2
    local pct = b.percent and string.format("%d%%", math.floor(b.percent * 100 + 0.5)) or nil
    local pw_w = pct and line(pct, lf, gray(), width) or nil
    local pw = pw_w and pw_w:getSize().w + gap or 0
    local h = math.max(math.floor(bf.size * 1.6), ctx.mode == "standby" and DashboardView.rowMin() - 2 * Size.span.vertical_large or 0)
    local row = HorizontalGroup:new{ align = "center",
        LeftContainer:new{ dimen = Geom:new{ w = lw, h = h }, lab },
        HorizontalSpan:new{ width = gap },
        LeftContainer:new{
            dimen = Geom:new{ w = width - lw - gap - pw, h = h },
            line(b.title, bf, C.TEXT, width - lw - gap - pw),
        },
    }
    if pw_w then
        row[#row + 1] = HorizontalSpan:new{ width = gap }
        row[#row + 1] = pw_w
    end
    local box = hitbox(row, { open = b.file, current = true })
    if ctx.mode == "standby" and box ~= row then box.up = Size.span.vertical_large end -- 7.31: 48 px, with the gap up to the rule
    return box
end

--- 7.9: in sleep screen layouts that do not show the cover, the open
--- book on one line, just above the footer ("LENDO  título · 42%").
DashboardView.OPEN_BOOK_TEMPLATES = { minimal = true, quote = true, month = true, handnote = true, sheet = true }
function DashboardView.lockFooterBook(ctx, width)
    local footer = DashboardView.lockFooter(ctx, width)
    local b = ctx.open_book
    if not (type(b) == "table" and b.title and DashboardView.OPEN_BOOK_TEMPLATES[ctx.template]) then return footer end
    if ctx.template == "sheet" and ctx.sheet_book then return footer end -- the Sheet already has the book band
    local row = bookBand(ctx, width, b)
    if not row then return footer end
    local g = VerticalGroup:new{ align = "left",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.LINE or C.MUTED },
        VerticalSpan:new{ width = Size.span.vertical_default }, row }
    if footer then g[#g + 1] = VerticalSpan:new{ width = Size.span.vertical_default }; g[#g + 1] = footer end
    return g
end

-- 7.28: on the sleep screen, the leftover (`spare`) enlarges the agenda and task text (~22 px),
-- with the same items and bands (tighter lines, if needed); if it does not fit, the usual one stays
local function largerRows(blocks, g, width, height, spare)
    for _, air in ipairs({ 1.6, 1.45 }) do
        local new, left = {}, spare
        for _, b in pairs(blocks) do
            local ok, w, n = pcall(b.build, b.ctx, width, height, math.floor(ts("body_lock") * air), "body_lock", b.n)
            if ok and w then
                new[b.at], left = w, left + DashboardView.heightOf(g[b.at]) - DashboardView.heightOf(w)
            end
            if not ok or n ~= b.n then left = -math.huge end -- an item was missing
        end
        for at, w in pairs(new) do
            local out = w
            if left >= 0 then g[at], out = w, g[at] end
            if out.free then pcall(out.free, out) end
        end
        if left >= 0 then return end
    end
end

DashboardView._sheetAgenda = agenda

--- Sheet: the bands one below the other, each between rules.
function DashboardView._buildSheetTemplate(ctx, width, height)
    local pad = Size.span.vertical_large * 2
    -- 7.31: on the panel, rows of at least 48 px; only if nothing fits even then, the previous ones
    local min_row = ctx.mode == "standby" and (ctx._lean or 0) < 3 and DashboardView.rowMin() or nil
    local g = VerticalGroup:new{ align = "left" }
    local used = 0
    local function add(w)
        if not w then return end
        if #g > 0 then
            g[#g + 1] = VerticalSpan:new{ width = pad }
            g[#g + 1] = rule(width)
            g[#g + 1] = VerticalSpan:new{ width = pad }
            used = used + 2 * pad + math.max(1, Size.line.medium or 2)
        end
        g[#g + 1] = w
        used = used + w:getSize().h
    end
    local sep = 2 * pad + math.max(1, Size.line.medium or 2)
    add(header(ctx, width))
    local function fits(w) return w and used + sep + w:getSize().h <= height end
    local okw, ww = pcall(weather, ctx, width)
    if okw and ww then if fits(ww) and (ctx._lean or 0) < 2 then add(ww) else ww:free() end end
    -- 7.6.5: the countdown, if there is one and it fits
    if DashboardView.countdownBand then
        local okc, cw = pcall(
            DashboardView.countdownBand,
            ctx,
            width,
            ((ctx.events and #ctx.events > 0) or (ctx.sheet_tasks and #ctx.sheet_tasks > 0)) and 1 or 3
        )
        if okc and cw then
            if fits(cw) then
                add(cw)
            else
                cw:free()
            end
        end
    end
    -- 7.8: the short bands at the end (sun and moon, the book) are reserved first
    local oka2, alw = pcall(almanacBand, ctx, width)
    if not oka2 then alw = nil end
    local okb, bkw = pcall(bookBand, ctx, width)
    if not okb then bkw = nil end
    if ctx._lean and bkw then bkw:free(); bkw = nil end
    local reserve = (alw and alw:getSize().h + sep or 0) + (bkw and bkw:getSize().h + sep or 0)
    -- tasks get up to half of what is left; the agenda, the rest
    local okt, tw, shown, total = pcall(tasks, ctx, width, math.floor((height - used - reserve - 2 * sep) * 0.5), min_row)
    if not okt then tw = nil end
    -- 7.24: what is in the tasks here is not repeated in the agenda
    local function actx(n) return DashboardView.withoutListed(ctx, tw and { unpack(ctx.sheet_tasks, 1, n) }) end
    local agenda_at, n_events
    -- do today's all fit in TAREFAS if the agenda gives up the lines that would be theirs?
    if ctx.show_agenda ~= false and tw and total > shown then
        local lean_ctx, room = actx(#ctx.sheet_tasks), height - used - reserve - 2 * sep
        local n_ev = #(lean_ctx.events or {})
        local oka, aw = pcall(agenda, lean_ctx, width, room - tw:getSize().h, min_row)
        local okm, bigger, n = pcall(tasks, ctx, width, room - (oka and aw and DashboardView.heightOf(aw) or 0), min_row)
        if oka and aw then aw:free() end
        if okm and bigger then
            if n > shown and #(actx(n).events or {}) == n_ev then
                tw:free()
                tw, shown = bigger, n
            else
                bigger:free()
            end
        end
    end
    if ctx.show_agenda ~= false then
        local room = height - used - sep - reserve - (tw and (tw:getSize().h + sep) or 0)
        local oka, aw, n, all = pcall(agenda, actx(shown), width, room, min_row)
        -- 7.24: little height (landscape): smaller clock and no book band, to
        -- fit one appointment and one task; if still short, without the weather
        if (ctx._lean or 0) < (ctx.mode == "standby" and 3 or 2) and oka and ((not aw or n == 0) and (all or 0) > 0
            or min_row and not ctx._lean and n == 1 and all > 1 -- 7.31: tall rows: at least two
            or not tw and ctx.sheet_tasks and #ctx.sheet_tasks > 0) then
            for _, x in ipairs({ g, aw or false, tw or false, alw or false, bkw or false }) do
                if x and x.free then pcall(x.free, x) end
            end
            return DashboardView._buildSheetTemplate(setmetatable({ _lean = (ctx._lean or 0) + 1 }, { __index = ctx }),
                width, height)
        end
        if oka and aw then add(aw); agenda_at, n_events = #g, n end
    end
    -- 7.10: short agenda: the missing tasks ("+7") take the leftover. The
    -- highlight that fits, headlines and handwritten note keep their place
    if tw and total > shown and not ctx.handnote then
        local room = height - used - sep - reserve
        local keep = ctx.news_headlines and 60 + sep or 0
        if ctx.quote and DashboardView.highlightBand then
            local okq, qw = pcall(
                DashboardView.highlightBand,
                ctx,
                width,
                room - DashboardView.heightOf(tw) - sep,
                4,
                nil,
                true
            )
            if okq and qw then
                keep = keep + qw:getSize().h + sep
                if qw.free then qw:free() end
            end
        end
        if room - keep > DashboardView.heightOf(tw) then
            local okm, bigger, n = pcall(tasks, ctx, width, room - keep, min_row)
            if okm and bigger then
                if n > shown then
                    local was = shown
                    tw:free()
                    tw = bigger
                    shown = n
                    -- those that just got in also leave the agenda
                    local before, after = actx(was), actx(n)
                    if agenda_at and #(after.events or {}) < #(before.events or {}) then
                        local old_h = DashboardView.heightOf(g[agenda_at])
                        local oka, aw, n_ev = pcall(agenda, after, width, old_h, min_row)
                        if oka and aw then
                            n_events = n_ev
                            g[agenda_at]:free()
                            g[agenda_at] = aw
                            used = used - old_h + DashboardView.heightOf(aw)
                        end
                    end
                else
                    bigger:free()
                end
            end
        end
    end
    local tasks_at
    if tw then add(tw); tasks_at = #g end
    for _, w in ipairs({ alw or false, bkw or false }) do
        if w then if fits(w) then add(w) else w:free() end end
    end
    -- 7.8: the headlines (option of the sun and moon band, as in the Almanac)
    if ctx.news_headlines and DashboardView.almanacNews and height - used - sep > 60 then
        local okn, nw = pcall(DashboardView.almanacNews, ctx, width, height - used - sep)
        if okn and nw then if fits(nw) then add(nw) else nw:free() end end
    end
    -- 7.6.7: the highlight of the day in the leftover, if any (whole or nothing); 7.8: or the handwritten note
    if ctx.quote and DashboardView.highlightBand then
        local okq, qw = pcall(DashboardView.highlightBand, ctx, width, height - used - sep, 4, nil, true)
        if okq and qw then add(qw) end
    end
    if ctx.handnote and DashboardView.handnoteBand then
        local okh, hw = pcall(DashboardView.handnoteBand, ctx, width, height - used - sep)
        if okh and hw then add(hw) end
    end
    -- 7.25: in portrait, what is still left over enlarges the rows (the finger)
    if ctx.mode == "standby" and height > width and height > used then
        local ab = { w = agenda_at and g[agenda_at] or {}, key = "event",
            build = function(h, row_h) return (agenda(actx(shown), width, h, row_h)) end }
        local tb = { w = tasks_at and g[tasks_at] or {}, key = "task",
            build = function(h, row_h) return (tasks(ctx, width, h, row_h)) end }
        DashboardView.growRows({ ab, tb }, height - used)
        if agenda_at then g[agenda_at] = ab.w end
        if tasks_at then g[tasks_at] = tb.w end
        -- 7.31: day with little content: the leftover opens up the space between bands
        local n = 0
        for i = 2, #g do if g[i].width == pad then n = n + 1 end end
        local more_air = n > 0 and math.min(Size.span.vertical_large * 3, math.floor((height - DashboardView.heightOf(g)) / n)) or 0
        if more_air > 0 then for i = 2, #g do if g[i].width == pad then g[i].width = pad + more_air end end end
    end
    if ctx.mode == "screensaver" and height > width and height > used then
        largerRows({
            agenda_at and { at = agenda_at, build = agenda, ctx = actx(shown), n = n_events } or nil,
            tasks_at and { at = tasks_at, build = tasks, ctx = ctx, n = shown } or nil,
        }, g, width, height, height - used)
    end
    return LeftContainer:new{
        dimen = Geom:new{ w = width, h = height },
        VerticalGroup:new{
            align = "left",
            g,
            VerticalSpan:new{ width = math.max(0, height - DashboardView.heightOf(g)) },
        },
    }
end
end
