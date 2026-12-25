--[[--
Full screen (Today page and Completo layout): what fits, in what order, and the frame.
Loaded by repouso_view.lua: require("repouso_view_full")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local buildTopBar = P.buildTopBar
local hitbox = P.hitbox
local logger = P.logger
local sectionLabel = P.sectionLabel

local function separator(width) return VerticalSpan:new{ width = Size.span.vertical_large * 2 } end
local function buildClock(...) return DashboardView._buildClock(...) end
local function buildHero(...) return DashboardView._buildHero(...) end
local function buildAgenda(...) return DashboardView._buildAgenda(...) end
local function cachedBooks(...) return DashboardView._cachedBooks(...) end
local function buildQuote(...) return DashboardView._buildQuote(...) end
local function buildPeople(...) return DashboardView._buildPeople(...) end

-- 7.28: what the rebuilds decided, per open panel (the key is its cache): the next
-- minute builds that way at once, only once
local plans = setmetatable({}, { __mode = "k" })
local FLAGS = { "_lean", "_shrink", "_shrink_pass", "_today_line", "_no_graph", "_low", "_pin" }
-- change every minute without changing the lines: count only whether they exist
local MOVING = { now = true, today_line = true, reminder = true }

-- All that changes what fits: settings, calendar, books, size, layout; and the full hour (weather).
local function planKey(ctx)
    local parts = {}
    for k, v in pairs(ctx) do
        local t, s = type(v), nil
        if t == "table" then
            s = table.concat({ #v, tostring(v.title), tostring(v.text), tostring(v.total) }, ",")
        elseif t ~= "function" then
            s = MOVING[k] and tostring(v ~= "") or tostring(v)
        end
        if s then parts[#parts + 1] = tostring(k) .. "=" .. s end
    end
    table.sort(parts)
    for _, e in ipairs(DashboardView.withoutPast(ctx).events or {}) do
        parts[#parts + 1] = table.concat({ tostring(e.summary), tostring(e.start), tostring(e.finish),
            tostring(e.all_day), tostring(e.location), tostring(e == ctx.today_event) }, "\2")
    end
    parts[#parts + 1] = DashboardView.booksKey(ctx, Screen:getWidth(), Screen:getHeight())
    parts[#parts + 1] = os.date("%Y%m%d%H", ctx.now)
    return table.concat(parts, "\1")
end

function DashboardView._buildFull(ctx)
    if ctx.mode == "standby" and ctx.section_cache and not ctx._plan then
        local key, plan = planKey(ctx), plans[ctx.section_cache]
        if not plan or plan.key ~= key then
            plan = { key = key }
            plans[ctx.section_cache] = plan
        end
        local view = { _plan = plan }
        for _, k in ipairs(FLAGS) do view[k] = plan[k] end
        ctx = setmetatable(view, { __index = ctx })
    end
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, dots_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    -- panel with pages: the dots sit at the bottom and take away their height
    local dots
    if ctx.mode == "standby" and ctx.pages then
        local okd, d = pcall(DashboardView.pageDots, ctx, width)
        if okd then
            dots = d
            dots_gap = DashboardView.tabGap(d, dots_gap) -- 7.3: the bar grew, the space shrinks
            dots_gap = math.min(dots_gap, math.max(20, dots_gap - require("repouso_style").px(4))) -- 7.31
            height = height - d:getSize().h - dots_gap
        end
    elseif ctx.mode == "screensaver" and ctx.lock_hint then
        -- sleep screen: the lock footer in place of the tabs
        local okf, f = pcall(DashboardView.lockFooter, ctx, width)
        if okf and f then
            dots = f
            height = height - f:getSize().h - dots_gap
        elseif not okf then
            logger.warn("Repouso: rodapé do bloqueio:", f)
        end
    end
    -- 7.24: little height (landscape): no reading bars and only the open book, in one
    -- line; if still short, no books and, finally, no small lines of the clock (the
    -- task list and plugins). The calendar shows at least one event
    local lean = ctx._lean or 0
    if lean > 0 then
        local one = ctx.current_book == nil and (ctx.books or {})[1] or nil
        -- (in portrait, the goal line stays)
        ctx = setmetatable({ reading_cards = ctx._no_graph and sh > sw and ctx.reading_cards or false, show_covers = false, compact_covers = false, short_books = true,
            books = { one }, show_books = lean < 2 and ctx.show_books ~= false and (one or ctx.current_book) ~= nil,
            checklist_line = lean < 3 and ctx.checklist_line, plugins_line = lean < 3 and ctx.plugins_line },
            { __index = ctx })
    end
    local show_agenda = ctx.show_agenda ~= false
    local show_books = ctx.show_books ~= false
    -- 5.7: featured tasks on the panel: books are left for the sleep screen
    local task_focus = ctx.mode == "standby" and ctx.task_focus ~= nil
    if task_focus then show_books = false end
    -- without a calendar, Mindwtr tasks take the middle (instead of a void)
    local agenda_builder, agenda_action = buildAgenda, { week = true }
    if not show_agenda and ctx.fill_tasks then
        show_agenda, agenda_builder, agenda_action = true, DashboardView._buildTasksFill, { tasks = true }
    end

    -- 7.26: the event this page's calendar shows isn't repeated under the date (7.28: not
    -- on the sleep screen either); if in the end it didn't show it, the page is rebuilt with the line
    local hide_today = show_agenda and agenda_builder == buildAgenda
        and (ctx.today_line or "") ~= "" and not ctx._today_line
    if hide_today then ctx = setmetatable({ today_hidden = true }, { __index = ctx }) end

    local sep_h = Size.span.vertical_large * 2
    local top = buildTopBar(ctx, width)
    -- with weather: clock left and weather right; without: clock centered
    local clock = ctx.show_weather and buildHero(ctx, width) or buildClock(ctx, width)
    -- the calendar context; 7.28: in Day with covers, the task "Tarefas de hoje" already shows isn't
    -- repeated in it (if there were only tasks, they stay)
    local actx = ctx
    if ctx.mode == "screensaver" and clock.listed then
        actx = DashboardView.withoutListed(ctx, clock.listed)
        if #(actx.events or {}) == 0 then actx = ctx end
    end
    -- 7.31: `_low`: not even with everything removable out did an event fit (very low
    -- screen): the previous height. Otherwise, on the panel, lines of at least 48 px, which already carry
    -- their own breathing room: gaps around the clock and before the books don't add up
    local min_row = ctx.mode == "standby" and not ctx._low and DashboardView.rowMin() or nil
    local air = min_row and 0 or Size.span.vertical_large
    local fixed_h = top:getSize().h + clock:getSize().h + air * 2
    -- reading cards right below the clock (panel only)
    local cards
    if ctx.reading_cards and ctx.mode == "standby" then
        -- 6.6.5: "Sua leitura" as bars, as in the Leitura layout (the cards, if chosen)
        local okc, cw
        if ctx._no_graph or ctx.cards_style ~= "cards" and ctx.reading_week then
            okc, cw = pcall(DashboardView.readingStats, ctx, width, math.floor(height * 0.05), true)
        else
            okc, cw = pcall(DashboardView.readingCards, ctx, width)
        end
        if okc and cw then
            if min_row and cw:getSize().h < min_row then
                cw = DashboardView.tapLabel(cw, sep_h, { reading = true })
            end
            cards = cw
            fixed_h = fixed_h + cw:getSize().h + sep_h
        elseif not okc then
            logger.warn("Repouso: erro nos cartões de leitura:", cw)
        end
    end
    local n_sections = (show_agenda and 1 or 0) + (show_books and 1 or 0)
    local avail = height - fixed_h - math.max(1, n_sections) * sep_h

    -- 5.7: featured tasks: up to half the height; the calendar gets the rest
    local focus_tasks
    if task_focus then
        local okt, tw, listed = pcall(DashboardView.buildTaskFocus, ctx, width,
            math.floor(avail * (show_agenda and 0.5 or 1)) - (ctx._shrink or 0), min_row)
        if okt and tw then
            focus_tasks = tw
            -- 7.24: whoever is in the tasks above isn't repeated in the calendar
            actx = DashboardView.withoutListed(ctx, listed)
            avail = avail - tw:getSize().h - sep_h
        elseif not okt then
            logger.warn("Repouso: tarefas em destaque:", tw)
        end
    end

    local books
    local bctx = ctx
    if show_books then
        -- tasks in place of the calendar: books keep the no-calendar size
        local share = (show_agenda and agenda_builder == buildAgenda) and 0.53 or 0.75
        -- 6.2: on the sleep screen covers are larger (the calendar gives a bit)
        if ctx.mode == "screensaver" and share == 0.53 then share = 0.60 end
        -- with the cards less height is left: books become a list (no covers)
        -- and the calendar keeps several lines
        if cards and show_agenda then
            -- with covers: the compact format (small cover beside the text)
            bctx = setmetatable({ compact_covers = ctx.show_covers or nil,
                -- only the first suggestion (the current book stays)
                books = ctx.books and #ctx.books > 1 and { ctx.books[1] } or ctx.books }, { __index = ctx })
            share = 0.30
        elseif ctx.mode == "screensaver" and ctx.books and #ctx.books > 2 then
            -- cleaner sleep screen: the current book and two suggestions
            bctx = setmetatable({ books = { ctx.books[1], ctx.books[2] } }, { __index = ctx })
        end
        books = cachedBooks(bctx, width, math.floor(avail * share))
    end
    local books_h = books and books:getSize().h or 0
    -- 7.31: the calendar's last line already has breathing room before the books
    local joined = min_row and show_agenda and books and agenda_builder == buildAgenda
        and ctx.section_order ~= "books" and #(DashboardView.withoutPast(actx).events or {}) > 0
    if joined then avail = avail + sep_h end

    -- the day's excerpt never takes space from the calendar: uses only the leftover
    local quote_reserve = 0
    local agenda
    local no_row = false -- there is an event, but none fit
    if show_agenda then
        local room = avail - quote_reserve - (ctx._shrink or 0)
        local ok, res, shown = pcall(agenda_builder, actx, width, room - books_h, min_row)
        -- 7.13.2: no event fit ("+ 9 eventos" and nothing else): the
        -- books shrink before the calendar ends up empty. 7.26: and keep the small cover, instead
        -- of becoming a coverless list, if an event still fits
        local listed = books and bctx.compact_covers and bctx.show_covers and not books.covers
        if ok and (shown == 0 or listed and shown) and books and bctx.compact_covers and #(actx.events or {}) > 0 then
            local tctx = setmetatable({ tight_books = true }, { __index = bctx })
            local okb, nb = pcall(cachedBooks, tctx, width, 0)
            if okb and nb and (nb:getSize().h < books_h or listed and nb.covers) then
                local ok2, res2, shown2 = pcall(agenda_builder, actx, width, room - nb:getSize().h, min_row)
                if ok2 and (shown2 or 0) > 0 then
                    if res.free then pcall(res.free, res) end
                    if books.free then pcall(books.free, books) end
                    res, books, books_h, shown = res2, nb, nb:getSize().h, shown2
                end
            end
        end
        no_row = ok and shown == 0 and agenda_builder == buildAgenda and #(actx.events or {}) > 0
        if ok and res == nil then
            agenda = nil
        elseif ok then
            agenda = hitbox(res, agenda_action)
        else
            logger.warn("Repouso: erro ao montar agenda:", res)
            agenda = sectionLabel(T("AGENDA INDISPONÍVEL"), width)
        end
    end
    local agenda_h = agenda and agenda:getSize().h or 0

    -- the day's excerpt takes the leftover, if it fits
    local spare = avail - books_h - agenda_h
    -- 5.7: short calendar: the leftover goes back to the featured tasks
    if focus_tasks and spare > Size.span.vertical_large * 4 and not ctx._shrink then
        local old_h = focus_tasks:getSize().h
        local okt, tw, listed = pcall(DashboardView.buildTaskFocus, ctx, width, old_h + spare, min_row)
        if okt and tw and tw:getSize().h > old_h and tw:getSize().h <= old_h + spare then
            pcall(focus_tasks.free, focus_tasks)
            spare = spare - (tw:getSize().h - old_h)
            focus_tasks = tw
            -- those that just got in also leave the calendar
            local nctx = DashboardView.withoutListed(ctx, listed)
            if agenda and agenda_builder == buildAgenda and #(nctx.events or {}) < #(actx.events or {}) then
                local oka, res = pcall(buildAgenda, nctx, width, agenda_h, min_row)
                if oka and res and res:getSize().h <= agenda_h then
                    pcall(agenda.free, agenda)
                    agenda, actx = hitbox(res, agenda_action), nctx
                    spare = spare + agenda_h - res:getSize().h
                end
            end
        elseif okt and tw then
            pcall(tw.free, tw)
        end
    end
    local quote
    if spare > 0 and not ctx._shrink then
        local okq, q = pcall(buildQuote, ctx, width, spare - Size.span.vertical_large * 2)
        if okq and q then
            quote = q
            spare = spare - q:getSize().h - Size.span.vertical_large * 2
        elseif not okq then
            logger.warn("Repouso: erro ao montar trecho:", q)
        end
    end

    -- 5.6: chapter characters (X-Ray), also only in the leftover
    local people
    if ctx.xray_people and spare > 0 and not ctx._shrink then
        local okp, pw = pcall(buildPeople, ctx, width, spare - Size.span.vertical_large * 2)
        if okp and pw then
            people = pw
            spare = spare - pw:getSize().h - Size.span.vertical_large * 2
        elseif not okp then
            logger.warn("Repouso: erro ao montar personagens:", pw)
        end
    end

    -- 7.7: the newest handwritten note, also in the leftover (before covers grow)
    local handnote
    if ctx.handnote and spare > 0 and not ctx._shrink and DashboardView.handnoteBand then
        local okh, hw = pcall(DashboardView.handnoteBand, ctx, width, spare - Size.span.vertical_large * 2)
        if okh and hw then
            handnote = hw
            spare = spare - DashboardView.heightOf(hw) - Size.span.vertical_large * 2
        end
    end

    -- 7.25: in portrait, the leftover enlarges event and task lines (for the finger); 7.28: before covers
    if ctx.mode == "standby" and height > width and spare > 0 and not ctx._shrink then
        local fb = { w = focus_tasks or {}, key = "task", build = function(h, row_h)
            return (DashboardView.buildTaskFocus(ctx, width, h, row_h))
        end }
        local ab = { w = agenda_builder == buildAgenda and agenda or {}, key = "event", build = function(h, row_h)
            return hitbox((buildAgenda(actx, width, h, row_h)), agenda_action)
        end }
        spare = DashboardView.growRows({ fb, ab }, spare)
        focus_tasks = focus_tasks and fb.w
        if agenda_builder == buildAgenda then agenda = agenda and ab.w end
    end

    -- space left (short calendar): covers grow up to the card's proportion
    if books and spare > Size.span.vertical_large and bctx.show_covers and not ctx._shrink then
        local okb, nb = pcall(cachedBooks, bctx, width, books_h + spare)
        -- 7.13.2: the cover format didn't fit: try with the title on one line
        if okb and nb and nb:getSize().h > books_h + spare and bctx.compact_covers then
            bctx = setmetatable({ tight_books = true }, { __index = bctx })
            okb, nb = pcall(cachedBooks, bctx, width, books_h + spare)
        end
        if okb and nb and nb:getSize().h <= books_h + spare then
            if books.free then pcall(books.free, books) end
            spare = spare - (nb:getSize().h - books_h)
            books = nb
        end
    end

    local content = VerticalGroup:new{
        align = "left",
        top,
        VerticalSpan:new{ width = air },
        clock,
        VerticalSpan:new{ width = air },
    }
    local function add(w) table.insert(content, w) end
    if cards then
        add(VerticalSpan:new{ width = sep_h })
        add(cards)
    end
    if focus_tasks then
        add(separator(width))
        add(focus_tasks)
    end
    local function addQuote()
        if quote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(quote)
        end
        if people then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(people)
        end
        if handnote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(handnote)
        end
    end
    local function filler() add(VerticalSpan:new{ width = math.max(0, spare) }) end
    -- books against the bottom margin (the same distance from the edge as
    -- the top bar): the leftover goes between the calendar and the books' rule
    local function bottomBooks()
        filler()
        if not joined then add(separator(width)) end
        add(books)
    end

    if ctx.section_order == "books" and books then
        -- books on top, calendar below
        add(separator(width)); add(books)
        if agenda then add(separator(width)); add(agenda) end
        addQuote()
        filler()
    elseif agenda and books then
        -- calendar on top; books centered in the space left below
        add(separator(width)); add(agenda)
        addQuote()
        bottomBooks()
    elseif books then
        addQuote()
        bottomBooks()
    else
        local only = agenda or books
        if only then add(separator(width)); add(only) end
        addQuote()
        filler()
    end
    -- final check: with real fonts the sum may exceed the
    -- height and push the tabs (or footer) to the edge. Measures the children
    -- (not the group, which would cache the size) and, if over, rebuilds with a
    -- shorter calendar and no day excerpt (up to 2 times).
    local used = 0
    for _, w in ipairs(content) do used = used + w:getSize().h end
    local over = used - height
    local names = agenda and (agenda.names or agenda[1] and agenda[1].names)
    -- 7.28: today's timed event, not yet past, was left out (a holiday before
    -- it, for example): first the reading chart goes, and the goal line stays
    local missing = no_row
    local pin -- 7.31: that event, when it doesn't fit even without the chart
    local crowd = false -- 7.29: 2 or more still to come today and only 1 fit: the chart gives up its place too
    if ctx.mode == "standby" and names and not missing then
        -- today's next (or, with no next, the ongoing one), within the line limit
        local today, going, coming = os.date("%Y%m%d", ctx.now), nil, nil
        local later, fit = 0, 0
        for i, e in ipairs(DashboardView.withoutPast(actx).events or {}) do
            if i > (ctx.max_events or 8) then break end
            if not e.all_day and not e.is_task and os.date("%Y%m%d", e.start) == today then
                if e.start >= ctx.now then
                    coming, later, fit = coming or e, later + 1, fit + (names[e] and 1 or 0)
                elseif (e.finish or 0) > ctx.now then going = going or e end
            end
        end
        local ev = coming or going
        missing = ev ~= nil and not names[ev]
        pin = missing and next(names) and not ctx._pin and ev or nil
        crowd = later > 1 and fit < 2
    end
    local no_graph = (missing or crowd) and cards and height > width and not ctx._no_graph
    local leaner = (lean < 2 and (cards or books) or lean < 3 and (ctx.checklist_line or ctx.plugins_line))
        and (missing or over > 0 and (sw > sh or (ctx._shrink_pass or 0) >= 2))
    local low = missing and no_row and min_row and not no_graph and not leaner
    if no_graph or leaner or low or pin or over > 0 and (ctx._shrink_pass or 0) < 2 then
        logger.dbg("Repouso: conteúdo passou", over, "px; remontando mais curto")
        -- release the discarded attempt right away (covers included): on the lock
        -- memory is short and two whole builds at once could make
        -- the Kindle close KOReader. On the panel, blocks stored in the cache
        -- are not released (their free does nothing while they are there).
        if dots and dots.free then pcall(dots.free, dots) end
        pcall(content.free, content)
        collectgarbage("collect")
        if no_graph then
            return DashboardView._buildFull(setmetatable({ _no_graph = true, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if pin then -- an all-day one gives up its place to it (and counts in "+ N eventos")
            return DashboardView._buildFull(setmetatable({ _pin = pin, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if low then
            return DashboardView._buildFull(setmetatable({ _low = true, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if leaner then
            return DashboardView._buildFull(setmetatable({ _lean = lean + 1, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        return DashboardView._buildFull(setmetatable({
            _shrink = (ctx._shrink or 0) + over + Size.span.vertical_large,
            _shrink_pass = (ctx._shrink_pass or 0) + 1 }, { __index = ctx }))
    end
    if hide_today and not (names and (ctx.today_event and names[ctx.today_event] or not ctx.today_event and next(names))) then
        if dots and dots.free then pcall(dots.free, dots) end
        pcall(content.free, content)
        return DashboardView._buildFull(setmetatable({ _today_line = true, today_hidden = false }, { __index = ctx }))
    end
    if ctx._plan then for _, k in ipairs(FLAGS) do ctx._plan[k] = ctx[k] end end
    if dots then
        add(VerticalSpan:new{ width = dots_gap })
        add(dots)
        height = height + dots:getSize().h + dots_gap
    end

    return FrameContainer:new{
        width = sw,
        height = sh,
        bordersize = 0,
        padding = 0,
        padding_top = 0,
        margin = 0,
        background = C.BG,
        CenterContainer:new{
            -- area of height `height`: `margin` above and `margin_b` below
            dimen = Geom:new{ w = sw, h = sh - (margin_b - margin) },
            LeftContainer:new{
                dimen = Geom:new{ w = width, h = height },
                content,
            },
        },
    }
end
end
