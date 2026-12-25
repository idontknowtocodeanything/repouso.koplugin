--[[--
Books: covers, cards, lists and the tasks beside the clock (6.1: moved out of repouso_view.lua).
Loaded by repouso_view.lua: require("repouso_view_books")(DashboardView, P).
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
local RightContainer = P.RightContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local logger = P.logger
local mark = P.mark
local sectionLabel = P.sectionLabel
---------------------------------------------------------------------------
-- Next reads
---------------------------------------------------------------------------
local function coverWidget(book, w, h, ctx)
    local ImageWidget = require("ui/widget/imagewidget")
    local inner
    local iw, ih = math.floor(w - 2 * Size.border.thin), math.floor(h - 2 * Size.border.thin)
    -- the cover already comes reduced to size (and stored): does not reduce every minute
    local bb = ctx.show_covers and ctx.getCover and ctx.getCover(book.file, iw, ih)
    if bb then
        local ok, img = pcall(ImageWidget.new, ImageWidget, {
            image = bb,
            image_disposable = false, -- the cover cache owns the blitbuffer
            width = iw,
            height = ih,
            scale_factor = 0, -- fits keeping the proportion
        })
        if ok then inner = img end
    end
    if not inner then
        -- typographic placeholder, as in SimpleUI when the cover is missing
        -- title (and author, if it fits) centred in place of the cover
        local inner_w = w - 2 * Size.border.thin - 2 * Size.padding.default
        local inner_h = h - 2 * Size.border.thin - 2 * Size.padding.default
        local author_face = face(C.FACE_REGULAR, fsize(0.020, 8))
        local author_h = book.author_text and math.floor((1 + 0.3) * author_face.size + 0.5) or 0
        local show_author = author_h > 0 and inner_h > author_h * 4
        local ph = VerticalGroup:new{ align = "center",
            TextBoxWidget:new{
                text = book.title or "",
                face = face(C.FACE_BOLD, fsize(0.020, 8)),
                width = inner_w,
                alignment = "center",
                fgcolor = C.TEXT,
                bgcolor = C.PLACEHOLDER, -- same background as the cover without image
                height = inner_h - (show_author and (author_h + Size.span.vertical_default) or 0),
                height_overflow_show_ellipsis = true,
            },
        }
        if show_author then
            table.insert(ph, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(ph, TextBoxWidget:new{
                text = book.author_text, face = author_face, width = inner_w, alignment = "center",
                fgcolor = C.MUTED, bgcolor = C.PLACEHOLDER, height = author_h,
                height_overflow_show_ellipsis = true,
            })
        end
        inner = CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * Size.border.thin, h = h - 2 * Size.border.thin },
            ph,
        }
    end
    return FrameContainer:new{
        bordersize = Size.border.thin,
        color = C.MUTED,
        padding = 0,
        margin = 0,
        background = bb and C.CARD or C.PLACEHOLDER,
        CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * Size.border.thin, h = h - 2 * Size.border.thin },
            inner,
        },
    }
end

local function linesBox(text, f, width, lines, color, bold, alignment)
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    return TextBoxWidget:new{
        text = text or "",
        face = f,
        bold = bold,
        width = width,
        alignment = alignment or "center",
        fgcolor = color or C.TEXT,
        height = lh * lines,
        height_overflow_show_ellipsis = true,
    }
end

-- Thin progress bar (two rules) + percentage; `left`: next to the title (cover beside)
local function progressLine(percent, width, left)
    local f = face(C.FACE_BOLD, fsize(0.022, 8))
    local label = TextWidget:new{ text = string.format(" %d%%", math.floor(percent * 100 + 0.5)),
                                  face = f, fgcolor = C.TEXT }
    local bar_w = math.max(20, math.min(math.floor(width * 0.62), width - label:getSize().w))
    local bar_h = math.max(3, Screen:scaleBySize(4))
    local done = math.floor(bar_w * percent + 0.5)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then
        table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = C.TEXT })
    end
    if bar_w - done > 0 then
        table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = C.LINE })
    end
    local row = HorizontalGroup:new{ align = "center", bar, label }
    local lh = math.floor((1 + 0.3) * face(C.FACE_REGULAR, fsize(0.023, 8)).size + 0.5)
    return (left and LeftContainer or CenterContainer):new{ dimen = Geom:new{ w = width, h = lh }, row }
end

-- How many lines the title takes (1 or 2) in the card width.
local function titleLines(title, card_w)
    local f = face(C.FACE_BOLD, fsize(0.026, 9))
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    local ok, tb = pcall(TextBoxWidget.new, TextBoxWidget, { text = title or "", face = f, width = card_w })
    if not ok or not tb then return 2 end
    local h = tb:getSize().h
    if tb.free then pcall(tb.free, tb) end
    return h > lh * 1.5 and 2 or 1
end

-- Lines reserved for the titles of a row: that of the longest title, so
-- that covers, titles and authors are at the same height on all cards
-- (without a hole under single-line titles).
local function rowTitleLines(list, card_w)
    local n = 1
    for _, b in ipairs(list) do
        if n == 2 then break end
        n = math.max(n, titleLines(b.title, card_w))
    end
    return n
end

local function bookCard(book, card_w, cover_h, ctx, title_lines)
    local title_face = face(C.FACE_BOLD, fsize(0.026, 9))
    local meta_face = face(C.FACE_REGULAR, fsize(0.023, 8))
    local cover_w = math.floor(cover_h * 2 / 3)
    if cover_w > card_w then
        cover_w = card_w
        cover_h = math.floor(card_w * 3 / 2)
    end
    local group = VerticalGroup:new{ align = "center" }
    table.insert(group, CenterContainer:new{
        dimen = Geom:new{ w = card_w, h = cover_h },
        repouso_cover_h = cover_h, -- (tests: the cover size)
        coverWidget(book, cover_w, cover_h, ctx),
    })
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, linesBox(book.title, title_face, card_w, title_lines or 2, C.TEXT))
    if book.author_text then
        table.insert(group, linesBox(book.author_text, meta_face, card_w, 1, C.MUTED))
    end
    if book.is_current then
        if book.percent then
            table.insert(group, progressLine(book.percent, card_w))
        else
            table.insert(group, linesBox(T("em leitura"), meta_face, card_w, 1, C.SUBTLE))
        end
        if book.left_text then
            table.insert(group, linesBox(book.left_text, meta_face, card_w, 1, C.SUBTLE))
        end
        if book.series_text then
            table.insert(group, linesBox(book.series_text, meta_face, card_w, 1, C.SUBTLE))
        end
    elseif book.reason then
        table.insert(group, linesBox(book.reason, meta_face, card_w, 1, C.SUBTLE))
    end
    return group
end

local function bookListRow(book, width)
    local f = face(C.FACE_REGULAR, fsize(0.03, 10))
    local text = book.title or ""
    if book.author_text then text = text .. " — " .. book.author_text end
    local reason = book.reason and ("  " .. book.reason) or ""
    -- reason limited to 40% of the line (a long reason invaded the title)
    local reason_w = TextWidget:new{ text = reason, face = face(C.FACE_REGULAR, fsize(0.023, 8)),
                                     fgcolor = C.SUBTLE, max_width = math.max(10, math.floor(width * 0.4)) }
    local rw = math.min(reason_w:getSize().w, math.floor(width * 0.4))
    local h = math.floor(f.size * 1.7)
    return HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = width - rw, h = h },
            TextWidget:new{ text = text, face = f, fgcolor = C.TEXT, max_width = width - rw },
        },
        RightContainer:new{ dimen = Geom:new{ w = rw, h = h }, reason_w },
    }
end

local function emptyBooksText(width)
    return TextBoxWidget:new{
        text = T("Sem sugestões por enquanto. Adicione livros à sua pasta de livros."),
        face = face(C.FACE_REGULAR, fsize(0.028, 9)),
        width = width, fgcolor = C.SUBTLE,
    }
end

--- Compact books with cover (panel with cards and agenda): up to two side by
--- side, each with the small cover on the left and title, author and progress
--- (or the reason) beside it, like SimpleUI's "reading now". nil if it does not fit.
local function buildCompactBooks(ctx, width, max_height)
    local list = {}
    if ctx.current_book then list[#list + 1] = setmetatable({ is_current = true }, { __index = ctx.current_book }) end
    for _, b in ipairs(ctx.books or {}) do
        if #list >= 2 then break end
        list[#list + 1] = b
    end
    if #list == 0 then return nil end
    local gap = Size.span.horizontal_default * 4
    local cell_w = #list == 2 and math.floor((width - gap) / 2) or width
    local label_h = sectionLabel("X", cell_w):getSize().h + Size.span.vertical_default
    local tf = face(C.FACE_BOLD, fsize(0.024, 9))
    local mf = face(C.FACE_REGULAR, fsize(0.021, 8))
    local cover_h = math.min(math.floor(Screen:getHeight() * 0.16), max_height - label_h)
    -- 7.13.2: little height on the panel: at least the smallest cover, and the title on one line
    if ctx.tight_books then cover_h = math.max(cover_h, math.floor(Screen:getHeight() * 0.08)) end
    if cover_h < math.floor(Screen:getHeight() * 0.08) then return nil end
    local cover_w = math.floor(cover_h * 2 / 3)
    local col_gap = Size.span.horizontal_default * 2
    local text_w = cell_w - cover_w - col_gap
    if text_w < 60 then return nil end
    local cells = {}
    for i, book in ipairs(list) do
        local label
        if book.is_current then
            label = ctx.continue_reading and T("CONTINUAR ›") or T("LENDO AGORA")
        else
            label = T("PRÓXIMA LEITURA")
        end
        -- text column built whole before going into the row
        local col = VerticalGroup:new{ align = "left",
            linesBox(book.title, tf, text_w, ctx.tight_books and 1 or 2, C.TEXT, true, "left") }
        if book.author_text then table.insert(col, linesBox(book.author_text, mf, text_w, 1, C.MUTED, nil, "left")) end
        if book.is_current then
            if book.series_text then
                table.insert(col, linesBox(book.series_text, mf, text_w, 1, C.SUBTLE, nil, "left"))
            end
            if book.percent then
                table.insert(col, VerticalSpan:new{ width = Size.span.vertical_default })
                table.insert(col, progressLine(book.percent, text_w, true))
            end
            -- with little height, "faltam ~2 h" only goes in if it fits beside the cover
            if
                book.left_text
                and not (
                    ctx.tight_books
                    and DashboardView.heightOf(col) + math.floor(1.3 * mf.size + 0.5) > cover_h
                )
            then
                table.insert(col, linesBox(book.left_text, mf, text_w, 1, C.SUBTLE, nil, "left"))
            end
        elseif book.reason then
            table.insert(col, linesBox(book.reason, mf, text_w, 1, C.SUBTLE, nil, "left"))
        end
        local row_h = math.max(cover_h, col:getSize().h)
        local row = HorizontalGroup:new{ align = "top", coverWidget(book, cover_w, cover_h, ctx),
            HorizontalSpan:new{ width = col_gap },
            LeftContainer:new{ dimen = Geom:new{ w = text_w, h = row_h }, col } }
        local cell = VerticalGroup:new{ align = "left",
            sectionLabel(label, cell_w),
            VerticalSpan:new{ width = Size.span.vertical_default },
            row,
        }
        cells[#cells + 1] = hitbox(cell, { open = book.file, current = book.is_current or nil })
        if i < #list then cells[#cells + 1] = HorizontalSpan:new{ width = gap } end
    end
    cells.align, cells.covers = "top", true
    return HorizontalGroup:new(cells)
end
DashboardView.buildCompactBooks = buildCompactBooks

local buildBooks
function buildBooks(ctx, width, max_height)
    local books = ctx.books or {}
    if ctx.compact_covers and ctx.show_covers then
        local okc, res = pcall(buildCompactBooks, ctx, width, max_height)
        if okc and res then return res end
        if not okc then logger.warn("Repouso: livros compactos:", res) end
        ctx = setmetatable({ show_covers = false, _covers_fallback = true }, { __index = ctx })
    end
    local current = ctx.current_book
    if current then
        current = setmetatable({ is_current = true }, { __index = current })
    end

    -- list mode (without covers)
    if not ctx.show_covers then
        local group = VerticalGroup:new{ align = "left" }
        if current then
            table.insert(group, ctx.continue_reading
                and hitbox(sectionLabel(T("CONTINUAR ›"), width), { open = current.file, current = true })
                or sectionLabel(T("LENDO AGORA"), width))
            local sub = current.author_text
            if current.series_text then sub = (sub and (sub .. " · ") or "") .. current.series_text end
            local row = bookListRow({
                title = current.title,
                author_text = sub,
                reason = current.percent and string.format("%d%%", math.floor(current.percent * 100 + 0.5))
                    or nil,
            }, width)
            table.insert(group, hitbox(row, { open = current.file, current = true }))
            if ctx.short_books then return group end -- 7.24: landscape, only the open book
        end
        table.insert(group, sectionLabel(T("PRÓXIMAS LEITURAS"), width))
        if #books == 0 then table.insert(group, emptyBooksText(width)) end
        for _, b in ipairs(books) do table.insert(group, hitbox(bookListRow(b, width), { open = b.file })) end
        return group
    end

    -- covers too small (large font, full screen): the list without covers reads better
    local min_cover = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.09)
    local function tooSmall(h)
        return h < min_cover and not ctx._covers_fallback
    end
    local function asList()
        return buildBooks(
            setmetatable({ show_covers = false, _covers_fallback = true }, { __index = ctx }),
            width,
            max_height
        )
    end
    local gap = Size.span.horizontal_default * 3
    -- spacing between the section label and the covers
    local label_gap = Size.span.vertical_default * 2
    local label_h = sectionLabel("X", width):getSize().h + label_gap
    -- reserves space for title (2 lines) + author + reason/progress
    local meta_lines = 2 + ((current and current.left_text) and 1 or 0) + ((current and current.series_text) and 1 or 0)
    local function coverHeight(card_w, title_lines)
        local text_h = math.floor(face(C.FACE_BOLD, fsize(0.026, 9)).size * 1.3 * (title_lines or 2)
            + face(C.FACE_REGULAR, fsize(0.023, 8)).size * 1.3 * meta_lines + Size.span.vertical_default)
        return math.max(40, math.min(math.floor(card_w * 1.5), max_height - label_h - text_h))
    end
    -- centres only horizontally (the row stays stuck to the label, as on the left)
    local function hcenter(widget, w)
        local pad = math.max(0, math.floor((w - widget:getSize().w) / 2))
        if pad == 0 then return widget end
        return HorizontalGroup:new{ align = "top", HorizontalSpan:new{ width = pad }, widget }
    end

    if not current then
        local group = VerticalGroup:new{ align = "left" }
        table.insert(group, sectionLabel(T("PRÓXIMAS LEITURAS"), width))
        if #books == 0 then
            table.insert(group, emptyBooksText(width))
            return group
        end
        table.insert(group, VerticalSpan:new{ width = label_gap })
        local n = #books
        local card_w = math.floor((width - gap * (n - 1)) / n)
        local tl = rowTitleLines(books, card_w)
        local cover_h = coverHeight(card_w, tl)
        if tooSmall(math.min(cover_h, math.floor(card_w * 1.5))) then return asList() end
        local row = HorizontalGroup:new{ align = "top" }
        for i, b in ipairs(books) do
            if i > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
            table.insert(row, hitbox(bookCard(b, card_w, cover_h, ctx, tl), { open = b.file }))
        end
        table.insert(group, hcenter(row, width))
        return group
    end

    -- "Lendo agora" on the left | rule | "Próximas leituras" on the right.
    -- Only the suggestions that fit with comfortably wide cards go in.
    local divider_w = 2 * gap + Size.line.thin
    local min_card = math.floor(width * 0.26)
    local max_cards = math.max(1, math.floor((width - divider_w + gap) / (min_card + gap)))
    local k = math.min(#books, math.max(0, max_cards - 1))
    local card_w
    if k > 0 then
        card_w = math.floor((width - divider_w - (k - 1) * gap) / (k + 1))
    else
        card_w = math.floor(width * 0.34)
    end
    local shown = { current }
    for i = 1, k do shown[#shown + 1] = books[i] end
    local tl = rowTitleLines(shown, card_w)
    local cover_h = coverHeight(card_w, tl)
    if tooSmall(math.min(cover_h, math.floor(card_w * 1.5))) then return asList() end
    local right_w = width - card_w - divider_w

    local left_col = VerticalGroup:new{
        align = "left",
        ctx.continue_reading and hitbox(sectionLabel(T("CONTINUAR ›"), card_w), { open = current.file, current = true })
            or sectionLabel(T("LENDO AGORA"), card_w),
        VerticalSpan:new{ width = label_gap },
        hitbox(bookCard(current, card_w, cover_h, ctx, tl), { open = current.file, current = true }),
    }
    local right_col = VerticalGroup:new{ align = "left", sectionLabel(T("PRÓXIMAS LEITURAS"), right_w),
        VerticalSpan:new{ width = label_gap } }
    if k == 0 then
        table.insert(right_col, emptyBooksText(right_w))
    else
        local row = HorizontalGroup:new{ align = "top" }
        for i = 1, k do
            if i > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
            table.insert(row, hitbox(bookCard(books[i], card_w, cover_h, ctx, tl), { open = books[i].file }))
        end
        table.insert(right_col, hcenter(row, right_w))
    end
    local h = math.max(left_col:getSize().h, right_col:getSize().h)
    return HorizontalGroup:new{
        align = "top",
        left_col,
        HorizontalSpan:new{ width = gap },
        CenterContainer:new{
            dimen = Geom:new{ w = Size.line.thin, h = h },
            LineWidget:new{ dimen = Geom:new{ w = Size.line.thin, h = math.floor(h * 0.9) }, background = C.BG },
        },
        HorizontalSpan:new{ width = gap },
        right_col,
    }
end

---------------------------------------------------------------------------
-- Weather (Open-Meteo, read from cache) — panel right of the clock
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Reusing the books block from one minute to the next (panel)
---------------------------------------------------------------------------
local function bookKey(b)
    if not b then return "-" end
    return table.concat({ tostring(b.file), tostring(b.title), tostring(b.author_text), tostring(b.reason),
        tostring(b.percent), tostring(b.left_text) }, "\2")
end

--- Key of everything the books block shows; equal = same drawing.
function DashboardView.booksKey(ctx, width, max_height)
    local parts = {
        tostring(width),
        tostring(max_height),
        tostring(ctx.show_covers),
        tostring(ctx.compact_covers),
        tostring(ctx.tight_books),
        tostring(ctx.short_books),
        tostring(ctx.dark),
        tostring(ctx.show_icons),
        tostring(ctx.continue_reading),
        bookKey(ctx.current_book),
        tostring(Screen:getWidth()),
        tostring(Screen:getHeight()),
    }
    for _, b in ipairs(ctx.books or {}) do
        parts[#parts + 1] = bookKey(b)
    end
    return table.concat(parts, "\1")
end

--[[--
`ctx.section_cache` (only the panel passes it) keeps already built blocks.
A reused block also returns the touch areas it had. The cache
owns the memory: the block's `free()` does nothing while it
is there; `DashboardView.sweepCache` frees those not used.
]]
local cachedSection = P.cachedSection

local function cachedBooks(ctx, width, max_height)
    return cachedSection(ctx, "books", DashboardView.booksKey(ctx, width, max_height), function()
        return buildBooks(ctx, width, max_height)
    end)
end

-- Clock on the left + weather on the right, separated by a vertical rule
--- Today's tasks (name) for the leftover of the clock column. nil if it does not fit.
function DashboardView.sideTasks(ctx, width, room)
    local list = ctx.side_tasks
    if not list or #list == 0 or not room then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.024, 8))
    local lf = face(C.FACE_BOLD, fsize(0.020, 8))
    local line_h = math.floor(f.size * 1.55)
    local gap = Size.span.vertical_large
    local label = DashboardView.bands ~= false and DashboardView.capsLabel(T("TAREFAS DE HOJE"), width)
        or TextWidget:new{ text = T("TAREFAS DE HOJE"), face = lf, fgcolor = C.MUTED, max_width = width }
    -- 7.28: without the "4 tarefas para hoje · 1 atrasada" line, the overdue count is here
    local late = ctx.tasks_in_side and tonumber(ctx.tasks_late) or 0
    if late > 0 then
        local txt = late == 1 and T(" · 1 atrasada") or string.format(T(" · %d atrasadas"), late)
        label = HorizontalGroup:new{ align = "center", label, TextWidget:new{ text = txt, face = lf, fgcolor = C.TEXT,
            max_width = math.max(10, width - label:getSize().w) } }
    end
    local label_h = label:getSize().h + Size.span.vertical_default
    local n = math.floor((room - gap - label_h) / line_h)
    if n < 1 then label:free(); return nil end
    -- 7.28: without the count line, only today's; the "+N" counts those left
    local listed, total = #list, #list
    if ctx.tasks_in_side and (list.today or 0) > 0 then
        listed, total = list.today, math.max(list.today, tonumber(list.count) or 0)
    end
    n = math.min(n, listed)
    local g = VerticalGroup:new{ align = "left",
        VerticalSpan:new{ width = gap },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = label_h }, label } }
    for i = 1, n do
        local it = list[i]
        local more = (i == n and total > n) and string.format("  +%d", total - n) or ""
        local tw = TextWidget:new{ text = "○ " .. tostring(it.title or "") .. more, face = f,
            fgcolor = C.TEXT, max_width = width }
        table.insert(g, hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, tw },
            it.order and { task = it } or { tasks = true }))
    end
    return mark("side_tasks", g, tostring(n)), { unpack(list, 1, n) }
end

P.coverWidget, P.linesBox, P.progressLine = coverWidget, linesBox, progressLine
DashboardView._cachedBooks = cachedBooks

end
