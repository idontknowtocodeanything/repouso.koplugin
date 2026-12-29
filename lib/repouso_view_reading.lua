--[[--
"Leitura" sleep screen (5.7): the book being read (cover, title, progress),
the last 7 days of reading as bars and the chapter's characters (X-Ray).
Larger text than the full screen: meant to be read from afar, Kindle on the table.
Loaded by repouso_view.lua: require("repouso_view_reading")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local I18n = P.I18n
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local WD_PT = P.WD_PT
local coverWidget = P.coverWidget
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local logger = P.logger

-- 6.6.3: clears a group's stored measurement (KOReader measures only once)
local function resetGroup(g)
    if type(g.resetLayout) == "function" then g:resetLayout() else g._size = nil end
end
local mark = P.mark
local sectionLabel = P.sectionLabel

local function formatDuration(secs)
    local ok, Stats = pcall(function() return require("repouso_extras").Stats end)
    if ok and Stats and Stats.formatDuration then return Stats.formatDuration(secs) end
    return string.format("%d min", math.floor((secs or 0) / 60))
end

local function text(t, f, color, max_w, bold)
    return TextWidget:new{ text = t, face = f, fgcolor = color or C.TEXT, max_width = max_w, bold = bold }
end

--- Text box with the height of the lines used (up to `max_lines`).
local function fitBox(t, f, width, max_lines, color, bold)
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    local box = TextBoxWidget:new{ text = t or "", face = f, width = width, fgcolor = color or C.TEXT,
        bold = bold, alignment = "left", height = lh * max_lines, height_overflow_show_ellipsis = true }
    local ok, nl = pcall(function() return box:getAllLineCount() end)
    if ok and type(nl) == "number" and nl > 0 and nl < max_lines then
        box:free()
        box = TextBoxWidget:new{ text = t or "", face = f, width = width, fgcolor = color or C.TEXT,
            bold = bold, alignment = "left", height = lh * nl }
    end
    return box
end

--- Date on the left and lock time on the right, on one line.
local function header(ctx, width)
    local df = face(C.FACE_BOLD, fsize(0.032, 11))
    local h = math.floor(df.size * 1.6)
    local right
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    if is_clock then
        right = text(locked, face(C.FACE_BOLD, fsize(0.040, 13)), C.TEXT)
        h = math.max(h, right:getSize().h)
    elseif locked then
        right = text(locked, DashboardView.metaFace(), C.MUTED)
    end
    local rw = right and right:getSize().w + Size.span.horizontal_default * 2 or 0
    local g = OverlapGroup:new{ dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = h },
            text(DashboardView.fitLongDate(ctx.now, df, width - rw), df, C.TEXT, math.max(20, width - rw)) } }
    if right then table.insert(g, RightContainer:new{ dimen = Geom:new{ w = width, h = h }, right }) end
    return hitbox(g, { month = true })
end

--- The book: cover on the left; title, author, progress and time on the right.
function DashboardView.readingBook(ctx, width, cover_h)
    local book = ctx.current_book or (ctx.books and ctx.books[1])
    if not book then return nil end
    local current = ctx.current_book and true or false
    local with_cover = ctx.show_covers and cover_h and cover_h >= 60
    local cover_w = with_cover and math.floor(cover_h * 2 / 3) or 0
    local gap = with_cover and Size.span.horizontal_default * 4 or 0
    local rw = width - cover_w - gap
    local col = VerticalGroup:new{ align = "left" }
    local quote_used, chapter_shown = false, nil
    table.insert(col, sectionLabel(current and T("LENDO AGORA") or T("PRÓXIMA LEITURA"), rw))
    table.insert(col, fitBox(book.title or "?", face(C.FACE_BOLD, fsize(0.038, 12)), rw, 3, C.TEXT, true))
    if book.author_text and book.author_text ~= "" then
        table.insert(col, VerticalSpan:new{ width = math.floor(Size.span.vertical_default / 2) })
        table.insert(col, fitBox(book.author_text, face(C.FACE_REGULAR, fsize(0.028, 9)), rw, 1, C.MUTED))
    end
    if current and book.percent then
        local pf = face(C.FACE_BOLD, fsize(0.034, 11))
        local mf = face(C.FACE_REGULAR, fsize(0.025, 9))
        local pct = text(string.format("%d%%", math.floor(book.percent * 100 + 0.5)), pf, C.TEXT, rw)
        local row_h = pct:getSize().h
        local row = OverlapGroup:new{ dimen = Geom:new{ w = rw, h = row_h },
            LeftContainer:new{ dimen = Geom:new{ w = rw, h = row_h }, pct } }
        if book.page and book.pages then
            -- 6.0.2: with reference pages enabled in the book, the logical number
            local ptext = book.page_label and string.format(T("p. %s de %s"), book.page_label, book.pages_label)
                or string.format(T("p. %d de %d"), book.page, book.pages)
            table.insert(row, RightContainer:new{ dimen = Geom:new{ w = rw, h = row_h },
                text(ptext, mf, C.MUTED,
                    math.max(10, rw - pct:getSize().w - 8)) })
        end
        table.insert(col, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(col, row)
        table.insert(col, VerticalSpan:new{ width = math.floor(Size.span.vertical_default / 2) })
        local bar_h = math.max(6, math.floor(mf.size * 0.45))
        table.insert(col, DashboardView.progressPill(book.percent, rw, bar_h))
        if book.left_text then
            table.insert(col, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(col, text(book.left_text, mf, C.MUTED, rw))
        end
        -- 6.0.2: the space beside the cover: the current chapter (and how much is left
        -- in it) and the time read in the book; each line only goes in if it fits within
        -- the cover height (the block never grows because of them)
        if with_cover then
            -- 6.6.2: KOReader keeps the group's measurement; without clearing it, lines
            -- added later did not count, the block ended up shorter
            -- than the text and was centred: the cover rose over the weather
            resetGroup(col)
            local used = col:getSize().h
            resetGroup(col)
            -- a group of lines goes in whole, if it fits within the cover height
            -- 7.34: they enter `col` at the end: with space left, a long line first grows
            local parts, longer = {}, {}
            local function addIfRoom(part)
                local h = part:getSize().h
                if used + h <= cover_h then
                    parts[#parts + 1], used = part, used + h
                    return true
                end
                part:free()
                return false
            end
            -- a one-line part cut at the end: `make(n)` builds it with up to `n` lines
            local function addLong(line, color, max, make)
                if not addIfRoom(make(1)) then return false end
                local probe = text(line, mf, color)
                if probe:getSize().w > rw then longer[#longer + 1] = { at = #parts, max = max, make = make } end
                probe:free()
                return true
            end
            local gap_l = Size.span.vertical_large * 2
            if book.chapter_text then
                -- numbered chapter: "CAPÍTULO 7" in the label and only how much is left;
                -- with a title: the title and how much is left, on one line if it fits
                local n = book.chapter_left
                local left_t = n
                        and (n == 0 and T("última página do capítulo") or string.format(
                            n == 1 and T("falta %d página") or T("faltam %d páginas"),
                            n
                        ))
                    or nil
                local title, below = book.chapter_text, left_t
                if book.chapter_num then
                    title = nil
                elseif left_t then
                    local one = text(title .. " · " .. left_t, mf)
                    if one:getSize().w <= rw then title, below = title .. " · " .. left_t, nil end
                    one:free()
                end
                if title or below then
                    local shown = addLong(title or below, C.TEXT, 3, function(max)
                        local part = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap_l }, sectionLabel(
                            book.chapter_num and (T("CAPÍTULO") .. " " .. book.chapter_num) or T("CAPÍTULO"), rw) }
                        if title then
                            part[#part + 1] = max > 1 and fitBox(title, mf, rw, max, C.TEXT) or text(title, mf, C.TEXT, rw)
                        end
                        if below then part[#part + 1] = text(below, mf, C.MUTED, rw) end
                        return part
                    end)
                    if shown then chapter_shown = book.chapter_text end
                end
            end
            if book.read_text then
                addIfRoom(VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap_l },
                    sectionLabel(T("NESTE LIVRO"), rw), text(book.read_text, mf, C.MUTED, rw) })
            end
            -- 6.6.6: the next hours and tomorrow's first appointment
            -- (except in Time to read), one line each
            -- (no label, to leave room for the highlight)
            local lines = {}
            local tn = ctx.reading_tonight
            -- the weather loses its end parts ("· chuva…"); the appointment ends in "…"
            if type(tn) == "table" and tn.text then
                local pre = tn.label .. ": "
                local fit = DashboardView.fitPhrase(tn.text, mf, rw, pre)
                if fit then lines[#lines + 1] = pre .. fit end
            end
            if ctx.tomorrow_text then lines[#lines + 1] = tostring(ctx.tomorrow_text) end
            for i, l in ipairs(lines) do
                local above = i == 1 and gap_l or math.floor(Size.span.vertical_default / 2)
                addLong(l, C.MUTED, 2, function(max)
                    return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = above },
                        max > 1 and fitBox(l, mf, rw, max, C.MUTED) or text(l, mf, C.MUTED, rw) }
                end)
            end
            -- 6.6.5: space left beside the cover (no statistics on the sleep
            -- screen): the excerpt of the day goes there, cut at the cover height.
            -- 6.6.6: your latest highlight of this book, when there is one
            local hl = type(book.last_highlight) == "table" and book.last_highlight.text and book.last_highlight
            local qctx = hl and setmetatable({ quote = { text = hl.text }, quote_show_book = false }, { __index = ctx })
                or ctx
            if qctx.quote then
                local spare = cover_h - used - gap_l
                local budget = spare
                -- the excerpt's size is estimated: if it exceeded the space, build again
                -- with less space (at most 3 times)
                for _ = 1, 3 do
                    -- 7.3: whole or nothing (the Grifo layout shows it whole)
                    local okq, q = pcall(DashboardView._buildQuote, qctx, rw, budget,
                        math.max(ctx.quote_lines or 4, 8), hl and T("SEU ÚLTIMO GRIFO") or nil, true)
                    if not (okq and q) then break end
                    local over = q:getSize().h - spare
                    if over <= 0 then
                        local fits =
                            addIfRoom(VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap_l }, q })
                        -- only the excerpt of the day stops appearing below
                        quote_used = fits and not hl
                        break
                    end
                    q:free()
                    budget = budget - over
                end
            end
            -- 7.34: what is left goes to the lines that were cut: the chapter, then tomorrow
            for _, l in ipairs(longer) do
                local old = parts[l.at]
                for n = l.max, 2, -1 do
                    local new = l.make(n)
                    local h = used - old:getSize().h + new:getSize().h
                    if h <= cover_h then
                        parts[l.at], used = new, h
                        old:free()
                        break
                    end
                    new:free()
                end
            end
            for _, part in ipairs(parts) do table.insert(col, part) end
        end
    elseif book.reason then
        table.insert(col, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(col, text(book.reason, face(C.FACE_REGULAR, fsize(0.025, 9)), C.MUTED, rw))
    end
    local row = HorizontalGroup:new{ align = "top" }
    if with_cover then
        table.insert(row, coverWidget(book, cover_w, cover_h, ctx))
        table.insert(row, HorizontalSpan:new{ width = gap })
    end
    table.insert(row, col)
    resetGroup(col)
    local h = math.max(with_cover and cover_h or 0, col:getSize().h)
    local w = hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, row },
        { open = book.file, current = current })
    -- the Leitura layout does not repeat the excerpt below
    if quote_used then w.repouso_quote = true end
    w.repouso_chapter = chapter_shown -- nor the chapter's title, beside the characters
    return w
end

--- Three big numbers (today, 7-day average, streak), one per column.
local function numbers(ctx, width)
    local st = ctx.stats
    if not st or not st.today_secs then return nil end
    local vf = face(C.FACE_BOLD, fsize(0.042, 13))
    local lf = face(C.FACE_REGULAR, fsize(0.023, 8))
    local col_w = math.floor(width / 3)
    local function cell(value, label)
        local v = text(value, vf, C.TEXT, col_w - 6)
        local l = text(label, lf, C.MUTED, col_w - 6)
        return LeftContainer:new{ dimen = Geom:new{ w = col_w, h = v:getSize().h + l:getSize().h },
            VerticalGroup:new{ align = "left", v, l } }
    end
    local today = (st.today_secs or 0) < 60 and "0 min" or formatDuration(st.today_secs)
    local goal = tonumber(ctx.daily_goal_min) or 0
    local today_label = T("hoje")
    if goal > 0 then
        local left = goal * 60 - (st.today_secs or 0)
        today_label = left <= 0 and T("hoje · meta cumprida")
            or string.format(T("hoje · faltam %s"), formatDuration(math.max(60, left)))
    end
    local avg = st.avg7_secs or 0
    local streak = st.streak or 0
    return HorizontalGroup:new{ align = "top",
        cell(today, today_label),
        cell(avg < 60 and "0 min" or formatDuration(avg), T("média por dia")),
        cell(tostring(streak) .. " " .. (streak == 1 and T("dia") or T("dias")), T("seguidos")),
    }
end

--- Bars of the last 7 days: height by the largest day (or by the goal), the
--- minutes above, the day below. With a goal: dashed line at goal
--- height, days that met it in black and others in grey; today in bold.
function DashboardView.readingBars(ctx, width, bar_max)
    local wk = ctx.reading_week
    if not wk or type(wk.days) ~= "table" or #wk.days ~= 7 then return nil end
    local vf = face(C.FACE_REGULAR, fsize(0.024, 8))
    local vb = face(C.FACE_BOLD, fsize(0.024, 8))
    local df = face(C.FACE_REGULAR, fsize(0.025, 9))
    local db = face(C.FACE_BOLD, fsize(0.025, 9))
    local col_w = math.floor(width / 7)
    bar_max = math.max(30, bar_max or math.floor(width * 0.16))
    -- low bars get thinner (otherwise they look like little balls)
    local bar_w = math.max(8, math.min(math.floor(col_w * 0.46), math.floor(bar_max * 0.45)))
    local val_h = math.floor(vf.size * 1.5)
    local day_h = math.floor(df.size * 1.6)
    local goal = (tonumber(ctx.daily_goal_min) or 0) * 60
    local best = 0
    for _, d in ipairs(wk.days) do best = math.max(best, d.secs or 0) end
    local top = math.max(60, best, goal > 0 and math.floor(goal * 1.15) or 0)
    local wds = (I18n and I18n.lang ~= "pt") and I18n.names("WEEKDAYS_SHORT") or WD_PT
    local row = HorizontalGroup:new{ align = "bottom" }
    for i, d in ipairs(wk.days) do
        local secs = d.secs or 0
        local today = i == 7
        local read = secs >= 60
        local bh = read and math.max(math.floor(bar_w / 2), math.floor(bar_max * math.min(1, secs / top) + 0.5)) or 3
        local color = C.TEXT
        if goal > 0 and secs < goal and not today then color = C.LINE end
        if not read then color = C.LINE end
        local col = VerticalGroup:new{ align = "center", VerticalSpan:new{ width = bar_max - bh } }
        if read then
            -- screen-colour background: the goal line does not cross the number
            table.insert(col, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = val_h },
                FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, padding_left = 3, padding_right = 3,
                    background = C.BG, text(tostring(math.floor(secs / 60)), today and vb or vf, C.TEXT, col_w - 6) } })
        else
            table.insert(col, VerticalSpan:new{ width = val_h })
        end
        table.insert(col, DashboardView.pill(bar_w, bh, color))
        table.insert(col, VerticalSpan:new{ width = 4 })
        local wd = wds[tonumber(os.date("%w", d.day or ctx.now)) + 1] or "?"
        table.insert(col, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = day_h },
            text(today and T("hoje") or wd, today and db or df, today and C.TEXT or C.MUTED, col_w) })
        table.insert(row, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    local rh = row:getSize().h
    local chart = OverlapGroup:new{ dimen = Geom:new{ w = width, h = rh } }
    if goal > 0 then
        -- the goal line behind the bars, in short dashes
        local y = val_h + bar_max - math.floor(bar_max * math.min(1, goal / top) + 0.5)
        local dash = HorizontalGroup:new{ align = "center" }
        local step, seg = 10, 5
        for _ = 1, math.floor(width / step) do
            table.insert(dash, LineWidget:new{ dimen = Geom:new{ w = seg, h = 1 }, background = C.SUBTLE })
            table.insert(dash, HorizontalSpan:new{ width = step - seg })
        end
        table.insert(chart, VerticalGroup:new{ align = "left", VerticalSpan:new{ width = math.max(0, y) }, dash })
    end
    table.insert(chart, row)
    return chart
end

--- Statistics block: label, big numbers and the week's bars.
--- 6.6.5 `compact` (the panel): without the big numbers; today and the streak
--- go in the label, next to "SUA LEITURA".
function DashboardView.readingStats(ctx, width, bar_max, compact)
    local nums = not compact and numbers(ctx, width) or nil
    -- 7.28: `_no_graph`: only the today and goal line (the agenda needed the space)
    local only_line = compact and ctx._no_graph
    local bars = not only_line and DashboardView.readingBars(ctx, width, bar_max) or nil
    if not nums and not bars and not only_line then return nil end
    local right
    local goal = tonumber(ctx.daily_goal_min) or 0
    local wk = ctx.reading_week
    if goal > 0 then
        right = string.format(T("meta %d min/dia"), goal)
    elseif wk and (wk.total or 0) > 0 then
        right = string.format(T("%s na semana"), formatDuration(wk.total))
    end
    local st = ctx.stats
    if compact and st and st.today_secs and (bars or only_line) then
        local bits = { ((st.today_secs or 0) < 60 and "0 min" or formatDuration(st.today_secs)) .. " " .. T("hoje") }
        if (st.streak or 0) >= 2 then bits[#bits + 1] = string.format(T("%d dias seguidos"), st.streak) end
        if goal > 0 then bits[#bits + 1] = string.format(T("meta %d min"), goal) end
        right = table.concat(bits, " · ")
    end
    local g = VerticalGroup:new{ align = "left", sectionLabel(T("SUA LEITURA"), width, right) }
    if nums then table.insert(g, nums) end
    -- 7.28: on the panel, week with no reading: only this line (today and goal), without the empty chart
    local best = 0
    for _, d in ipairs(bars and wk.days or {}) do best = math.max(best, d.secs or 0) end
    if bars and compact and best < 60 then
        if bars.free then bars:free() end
    elseif bars then
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * (compact and 1 or 2) })
        table.insert(g, bars)
    end
    return hitbox(g, { reading = true })
end

--- 7.34: a section label with a chapter title on the right; one too long for the line goes
--- below, whole, in up to two lines, if that fits in `max_h` (otherwise "…" on the right).
function DashboardView.labelWithTitle(label, title, width, max_h)
    if title then
        local plain = sectionLabel(label, width)
        local lw = DashboardView.capsLabel(label, width)
        local tw = text(title, face(C.FACE_BOLD, fsize(0.024, 8)))
        local free = width - lw:getSize().w - Size.span.horizontal_default * 2
        local over = tw:getSize().w > free
        lw:free(); tw:free()
        if over then
            local box = fitBox(title, face(C.FACE_REGULAR, fsize(0.025, 9)), width, 2, C.TEXT)
            if plain:getSize().h + box:getSize().h <= max_h then
                return VerticalGroup:new{ align = "left", plain, box }
            end
            box:free()
        end
        plain:free()
    end
    return sectionLabel(label, width, title)
end

--- Chapter characters: name in bold and, on the line below, the role
--- (tall format); without space, "Nome — papel" on one line. With none,
--- nothing: the reason is in Diagnostics.
--- 6.6: with no book open, the same space shows `ctx.aside` (the next
--- reads: title and author).
function DashboardView.sideList(ctx)
    if type(ctx.xray_people) == "table" and #ctx.xray_people > 0 then
        return ctx.xray_people, T("PERSONAGENS"), ctx.xray_where, "people"
    end
    local a = ctx.aside
    if type(a) == "table" and type(a.list) == "table" and #a.list > 0 then
        return a.list, T(a.label or ""), nil, "aside"
    end
    return nil
end

--- `shown`: the chapter title already on this screen: it is not repeated in the label.
function DashboardView.readingPeople(ctx, width, max_h, shown)
    local list, title, where, kind = DashboardView.sideList(ctx)
    if where == shown then where = nil end
    list = list or {}
    local nf = face(C.FACE_BOLD, fsize(0.028, 9))
    local df = face(C.FACE_REGULAR, fsize(0.025, 9))
    -- 5.7.1: without characters (X-Ray without analysis, absent…), the section disappears
    if #list == 0 then return nil end
    local label = DashboardView.labelWithTitle(title or T("PERSONAGENS"), where, width,
        max_h - math.min(#list, 3) * math.floor(nf.size * 1.6))
    local label_h = label:getSize().h
    local name_h = math.floor(nf.size * 1.45)
    local desc_h = math.floor(df.size * 1.45)
    local gap = Size.span.vertical_default
    local tall = name_h + desc_h + gap
    local short = math.floor(nf.size * 1.6)
    local room = max_h - label_h
    local n_tall = math.min(#list, math.floor(room / tall))
    local n_short = math.min(#list, math.floor(room / short))
    -- tall format only if as many fit as in the one-line one (up to 3)
    local use_tall = n_tall >= math.min(#list, 3, n_short)
    local n = use_tall and n_tall or n_short
    if n < 1 then label:free(); return nil end
    local g = VerticalGroup:new{ align = "left", label }
    for i = 1, n do
        local p = list[i]
        if use_tall then
            local item = VerticalGroup:new{ align = "left",
                LeftContainer:new{ dimen = Geom:new{ w = width, h = name_h },
                    text(tostring(p.name), nf, C.TEXT, width) },
            }
            -- 6.0.2: sentence shortened to whole words, without "…"
            -- 7.34: without one (it could tell too much), only the name
            local desc = DashboardView.fitPhrase(p.desc, df, width)
            if desc then
                item[2] = LeftContainer:new{ dimen = Geom:new{ w = width, h = desc_h }, text(desc, df, C.MUTED, width) }
            end
            -- 6.6: a next read: tapping opens the book
            table.insert(g, (kind == "aside" and p.file) and hitbox(item, { open = p.file }) or item)
            if i < n then table.insert(g, VerticalSpan:new{ width = gap }) end
        else
            -- 6.6.3: a book title comes whole (the author gives up
            -- space or drops out); a character's name, up to 45% of the line
            local name = text(tostring(p.name), nf, C.TEXT, kind == "aside" and width or math.floor(width * 0.45))
            local row = HorizontalGroup:new{ align = "center", name }
            local rest = width - name:getSize().w
            local desc = rest > nf.size * 3 and DashboardView.fitPhrase(p.desc, df, rest, " — ")
            if desc then
                table.insert(row, text(" — " .. desc, df, C.MUTED, rest))
            end
            local item = LeftContainer:new{ dimen = Geom:new{ w = width, h = short }, row }
            table.insert(g, (kind == "aside" and p.file) and hitbox(item, { open = p.file }) or item)
        end
    end
    return mark(kind == "aside" and "aside" or "people", g, tostring(n)), n
end

local function buildReadingTemplate(ctx, width, height)
    if DashboardView.quoteOnce then ctx = DashboardView.quoteOnce(ctx, ctx.current_book) end
    local gap_full = Size.span.vertical_large * 3
    local block_gap = gap_full
    -- 6.4: the same bar as the other layouts (statistics go below)
    local top = DashboardView.lockBar(ctx, width)
    local head = header(ctx, width)
    -- 6.2: the weather on a discreet line below the date (option)
    if ctx.weather_line and DashboardView.weatherLine then
        local okw, wl = pcall(DashboardView.weatherLine, ctx, width, false)
        if okw and wl then head = VerticalGroup:new{ align = "left", head, wl } end
    end
    local fixed = top:getSize().h + head:getSize().h + Size.span.vertical_large
    -- characters: ensures the label and 3 lines
    local people_raw = 0
    if DashboardView.sideList(ctx) then
        people_raw = math.floor(face(C.FACE_BOLD, fsize(0.021, 8)).size * 2.0)
            + 3 * math.floor(face(C.FACE_BOLD, fsize(0.028, 9)).size * 1.6)
    end
    local avail = height - fixed
    -- cover: shrinks if the bars and characters do not fit
    local bar_max = math.floor(height * 0.11)
    local stats = DashboardView.readingStats(ctx, width, bar_max)
    -- 5.7.2: larger cover (36% of the height, up to 44% of the width)
    -- 6.6.3: without statistics, the cover uses their space (up to half the height)
    local cover_h = math.floor(math.min(height * (stats and 0.36 or 0.5), width * 0.44 * 3 / 2))
    local function roomFor(gap)
        return avail - (stats and stats:getSize().h + gap or 0)
            - (people_raw > 0 and people_raw + gap or 0) - gap
    end
    -- 5.8: tight: first the gaps between blocks are halved,
    -- before the cover or bars shrink (the large cover and characters fit)
    if cover_h > roomFor(block_gap) then block_gap = math.max(Size.span.vertical_large, math.floor(gap_full / 2)) end
    local stats_h = stats and (stats:getSize().h + block_gap) or 0
    local people_min = people_raw > 0 and (people_raw + block_gap) or 0
    -- shorter bars (down to `floor`) to free `need` pixels
    local function lowerBars(need, floor)
        if not stats or need <= 0 or bar_max <= floor then return end
        local nb = math.max(floor, bar_max - need)
        local ok2, st2 = pcall(DashboardView.readingStats, ctx, width, nb)
        if ok2 and st2 then
            stats:free()
            stats, stats_h, bar_max = st2, st2:getSize().h + block_gap, nb
        end
    end
    local room = avail - stats_h - people_min - block_gap
    -- 5.7.2: tight cover: the bars give up some height (down to 56)
    if cover_h > room then
        lowerBars(cover_h - room, 56)
        room = avail - stats_h - people_min - block_gap
    end
    if cover_h > room then cover_h = math.max(0, room) end
    local book
    local okb, b = pcall(DashboardView.readingBook, ctx, width, cover_h)
    if okb then book = b else logger.warn("Repouso: Leitura, livro:", b) end
    -- the text beside the cover may exceed its height: then no cover
    if book and book:getSize().h + stats_h + people_min + block_gap > avail and cover_h > 0 then
        book:free()
        okb, b = pcall(DashboardView.readingBook, ctx, width, 0)
        book = okb and b or nil
    end
    local book_h = book and (book:getSize().h + block_gap) or 0
    if stats and book_h + stats_h > avail then
        stats:free(); stats, stats_h = nil, 0
    end
    -- not enough space for the characters: the bars get shorter (down to 40)
    lowerBars(people_min - (avail - book_h - stats_h), 40)
    local people
    local left = avail - book_h - stats_h
    if left > block_gap then
        local okp, pw = pcall(DashboardView.readingPeople, ctx, width, left - block_gap,
            book and book.repouso_chapter)
        if okp and pw then
            people = pw
            left = left - pw:getSize().h - block_gap
        elseif not okp then
            logger.warn("Repouso: Leitura, personagens:", pw)
        end
    end
    -- plenty left over: the excerpt of the day below
    local quote
    if left > block_gap * 3 and ctx.quote and not (book and book.repouso_quote) then
        -- 7.3: the whole highlight, or nothing (never cut with "…")
        local okq, q = pcall(
            DashboardView._buildQuote,
            ctx,
            width,
            left - block_gap,
            math.max(ctx.quote_lines or 4, 8),
            nil,
            true
        )
        if okq and q then
            quote = q
            left = left - q:getSize().h - block_gap
        end
    end
    local blocks = {}
    -- 6.1: no ipairs: an empty block (no statistics) cut off the following ones
    local parts = { book, stats, people, quote }
    for i = 1, 4 do
        if parts[i] then blocks[#blocks + 1] = parts[i] end
    end
    if #blocks == 0 then -- 7.9.2: no book or reading: the Compromisso screen, with the same bar
        head:free()
        return VerticalGroup:new{ align = "left", top, VerticalSpan:new{ width = Size.span.vertical_large },
            DashboardView._buildMinimalTemplate(ctx, width, height - top:getSize().h - Size.span.vertical_large) }
    end
    -- the leftover goes to the gaps between blocks (up to double), the rest below
    local extra = 0
    if #blocks > 1 and left > 0 then extra = math.min(block_gap, math.floor(left / #blocks)) end
    local g = VerticalGroup:new{ align = "left", top, VerticalSpan:new{ width = Size.span.vertical_large }, head }
    for _, w in ipairs(blocks) do
        table.insert(g, VerticalSpan:new{ width = block_gap + extra })
        table.insert(g, w)
    end
    -- the rest below: the top bar always stays in the same place
    local rest = left - extra * #blocks
    if rest > 0 then table.insert(g, VerticalSpan:new{ width = rest }) end
    return g
end

DashboardView._buildReadingTemplate = buildReadingTemplate

local pill, ring = DashboardView.pill, DashboardView.ring

--- Panel reading cards, like SimpleUI's: Today (time and pages),
--- Daily average (last 7 days) and Streak (consecutive days, with a dot
--- per weekday). Uses only what Stats.get already read; nil without statistics.
function DashboardView.readingCards(ctx, width)
    local st = ctx.stats
    if not st or not st.today_secs then return nil end
    local Stats = require("repouso_extras").Stats
    local gap = math.max(6, math.floor(width * 0.025))
    local card_w = math.floor((width - 2 * gap) / 3)
    local border = math.max(1, Size.border.thin or 1)
    local pad = math.max(6, math.floor(card_w * 0.08))
    local inner = card_w - 2 * pad - 2 * border
    local lab_f = face(C.FACE_REGULAR, fsize(0.021, 8))
    local big_f = face(C.FACE_BOLD, fsize(0.042, 12))
    local unit_f = face(C.FACE_REGULAR, fsize(0.022, 8))
    local cap_f = face(C.FACE_REGULAR, fsize(0.020, 8))
    local isz = math.floor(lab_f.size * 1.1)
    local cap_h = math.floor(cap_f.size * 1.45)

    local function card(label, icon_name, value, unit, bottom, action)
        local head_h = math.max(isz, math.floor(lab_f.size * 1.4))
        local head = OverlapGroup:new{ dimen = Geom:new{ w = inner, h = head_h },
            LeftContainer:new{ dimen = Geom:new{ w = inner, h = head_h },
                TextWidget:new{ text = label, face = lab_f, fgcolor = C.TEXT, max_width = inner - isz - 4 } } }
        local ic = DashboardView.icon(icon_name, isz)
        if ic then table.insert(head, RightContainer:new{ dimen = Geom:new{ w = inner, h = head_h }, ic }) end
        -- measure the number before building the row: KOReader stores the group's
        -- measurements the first time, and a child added later was left without
        -- a position (4.6.0: "horizontalgroup.lua:51" crashed KOReader)
        local value_w = TextWidget:new{ text = value, face = big_f, fgcolor = C.TEXT, max_width = inner }
        local used = value_w:getSize().w
        local vrow = HorizontalGroup:new{ align = "bottom", value_w }
        if unit and used + 10 < inner then
            table.insert(
                vrow,
                TextWidget:new{ text = " " .. unit, face = unit_f, fgcolor = C.TEXT, max_width = inner - used }
            )
        end
        local body = VerticalGroup:new{ align = "left",
            head,
            VerticalSpan:new{ width = math.floor(pad * 0.4) },
            vrow,
            VerticalSpan:new{ width = math.floor(pad * 0.3) },
            bottom or LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, HorizontalSpan:new{ width = 0 } },
        }
        local frame = FrameContainer:new{
            bordersize = border, radius = Size.radius.window or 7,
            padding = pad, padding_top = math.floor(pad * 0.9), padding_bottom = math.floor(pad * 0.9),
            margin = 0, color = C.TEXT, background = C.BG,
            body,
        }
        return action and hitbox(frame, action) or frame
    end
    local function caption(t)
        return LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h },
            TextWidget:new{ text = t, face = cap_f, fgcolor = C.SUBTLE, max_width = inner } }
    end

    -- with a goal: how much is left ("faltam 12 min"); met or no goal: the pages
    local today_cap = Stats.goalLeft(st.today_secs, ctx.daily_goal_min, true)
    local goal_met = (tonumber(ctx.daily_goal_min) or 0) > 0 and (st.today_secs or 0) >= ctx.daily_goal_min * 60
    if (not today_cap or goal_met) and (st.today_pages or 0) > 0 then
        local pg = string.format(st.today_pages == 1 and T("%d página") or T("%d páginas"), st.today_pages)
        today_cap = goal_met and (T("meta cumprida") .. " · " .. pg) or pg
    end
    local today_val = (st.today_secs or 0) < 60 and "0 min" or Stats.formatDuration(st.today_secs)
    local c1 = card(T("Hoje"), "card_hoje", today_val, nil, caption(today_cap or T("lido hoje")), { reading = "today" })

    -- 6.0.1: the average with the 7 days as mini bars (height by the largest day);
    -- without each day's minutes or without reading, the previous caption
    local avg = st.avg7_secs or 0
    local mini
    if type(st.week_secs) == "table" and #st.week_secs == 7 then
        local best = 0
        for _, s in ipairs(st.week_secs) do best = math.max(best, tonumber(s) or 0) end
        if best >= 60 then
            -- thin, so they read as bars (wide and low ones looked like little balls)
            local bw = math.max(4, math.min(math.floor(cap_h * 0.4), math.floor((inner - 6 * 3) / 7 * 0.45)))
            local step = math.floor((inner - bw) / 6)
            local bh_max = cap_h
            mini = HorizontalGroup:new{ align = "bottom" }
            for i, s in ipairs(st.week_secs) do
                s = tonumber(s) or 0
                local h = s >= 60 and math.max(3, math.floor(bh_max * s / best + 0.5)) or 2
                table.insert(mini, pill(bw, h, s >= 60 and C.TEXT or C.LINE))
                if i < 7 then table.insert(mini, HorizontalSpan:new{ width = step - bw }) end
            end
            mini = LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, mini }
        end
    end
    local c2 = card(T("Média diária"), "card_media", avg < 60 and "0 min" or Stats.formatDuration(avg), nil,
        mini or caption(T("últimos 7 dias")), { reading = "week" })

    -- one dot per day (the last is today): filled with reading, grey without
    local dots
    if st.week_days and #st.week_days == 7 then
        local d = math.max(5, math.min(cap_h - 4, math.floor((inner - 6 * 3) / 7 * 0.75)))
        local step = math.floor((inner - d) / 6)
        dots = HorizontalGroup:new{ align = "center" }
        for i, on in ipairs(st.week_days) do
            local fz = type(st.week_frozen) == "table" and st.week_frozen[i]
            table.insert(dots, fz and ring(d, C.TEXT, C.BG) or pill(d, d, on and C.TEXT or C.LINE))
            if i < 7 then table.insert(dots, HorizontalSpan:new{ width = step - d }) end
        end
        dots = LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, dots }
    end
    local streak = st.streak or 0
    local c3 = card(T("Sequência"), "card_sequencia", tostring(streak), streak == 1 and T("dia") or T("dias"),
        dots or caption(T("dias seguidos")), { reading = "streak" })

    -- all with the height of the tallest
    local h = math.max(c1:getSize().h, c2:getSize().h, c3:getSize().h)
    local row = HorizontalGroup:new{ align = "top", c1, HorizontalSpan:new{ width = gap }, c2,
        HorizontalSpan:new{ width = gap }, c3 }
    return LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, row }
end

end
