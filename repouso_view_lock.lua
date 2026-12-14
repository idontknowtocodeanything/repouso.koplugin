--[[--
Tela de descanso: modelos Mínima, Capa e Grifo do dia e a versão de emergência.
Carregado por repouso_view.lua: require("repouso_view_lock")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Device = P.Device
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local Screen = P.Screen
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local applyPalette = P.applyPalette
local buildTopBar = P.buildTopBar
local coverWidget = P.coverWidget
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local linesBox = P.linesBox
local mark = P.mark
local progressLine = P.progressLine
local startOfDay = P.startOfDay

--- Tela de emergência: o livro que está sendo lido (capa e título), a data,
--- a hora do bloqueio e a bateria. Usada quando as outras versões falham.
--- `book` (opcional): { title, author, cover = blitbuffer }. Cada parte é
--- protegida: se a capa falhar fica só o título; se o título falhar, só a data.
function DashboardView.buildMinimal(now, battery, book)
    applyPalette(false)
    now = now or os.time()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = math.floor(sw * 0.88)
    local group = VerticalGroup:new{ align = "center" }
    local gap = math.floor(sh * 0.015)
    local function line(text, f, color)
        local tw = TextWidget:new{ text = text, face = f, fgcolor = color or C.TEXT, max_width = w }
        table.insert(group, tw)
        table.insert(group, VerticalSpan:new{ width = gap })
    end
    if type(book) == "table" then
        if book.cover then
            pcall(function()
                local ImageWidget = require("ui/widget/imagewidget")
                local ch = math.floor(sh * 0.36)
                local cw = math.floor(ch * 2 / 3)
                -- a capa vem do KOReader só para esta tela (book.cover_owned):
                -- o ImageWidget reduz e libera ao fechar
                local img = ImageWidget:new{ image = book.cover, image_disposable = book.cover_owned and true or false,
                    width = cw, height = ch, scale_factor = 0 }
                table.insert(group, FrameContainer:new{ bordersize = Size.border.thin, color = C.LINE,
                    padding = 0, margin = 0, background = C.BG, img })
                table.insert(group, VerticalSpan:new{ width = gap * 2 })
            end)
        end
        if type(book.title) == "string" and book.title ~= "" then
            pcall(line, book.title, face(C.FACE_BOLD, fsize(0.034, 11)))
            if type(book.author) == "string" and book.author ~= "" then
                pcall(line, book.author, face(C.FACE_REGULAR, fsize(0.026, 9)), C.MUTED)
            end
            table.insert(group, VerticalSpan:new{ width = gap * 2 })
        end
    end
    line(DashboardView.formatLongDate(now), face(C.FACE_BOLD, fsize(0.045, 14)))
    line(T("bloqueado às ") .. os.date("%H:%M", now), face(C.FACE_REGULAR, fsize(0.030, 10)), C.MUTED)
    if battery then line(string.format(T("Bateria %d%%"), battery), face(C.FACE_REGULAR, fsize(0.026, 9)), C.MUTED) end
    local view = CenterContainer:new{ dimen = Geom:new{ w = sw, h = sh }, group }
    pcall(DashboardView.relayout, view)
    view.repouso_hits = {}
    view.repouso_marks = {}
    return view
end

---------------------------------------------------------------------------
-- 4.0: modelos da tela de descanso (Capa, Mínima) e páginas do painel
---------------------------------------------------------------------------

local function screenFrame(content, sw, sh, margin, margin_b, width, height)
    return FrameContainer:new{
        width = sw, height = sh, bordersize = 0, padding = 0, margin = 0, background = C.BG,
        CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh - (margin_b - margin) },
            LeftContainer:new{ dimen = Geom:new{ w = width, h = height }, content },
        },
    }
end

local function centerLine(text, f, color, width, bold)
    local tw = TextWidget:new{ text = text, face = f, fgcolor = color or C.TEXT, max_width = width, bold = bold }
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = tw:getSize().h }, tw }
end

--- Primeiro evento ainda por vir (ou em andamento) hoje: "14:00 Reunião".
function DashboardView.nextEventText(events, now)
    local eod = startOfDay(now) + 86400
    for _, ev in ipairs(events or {}) do
        if not ev.all_day and (ev.finish or ev.start) > now and ev.start < eod then
            return os.date("%H:%M", ev.start) .. " " .. (ev.summary or "")
        end
    end
    return nil
end

--- Mínima: a data grande, a hora do bloqueio, o próximo compromisso e a bateria.
local function buildMinimalTemplate(ctx, width, height)
    local now = ctx.now
    local group = VerticalGroup:new{ align = "center" }
    local gap = math.floor(height * 0.025)
    local wd = DashboardView.formatLongDate(now)
    local comma = wd:find(",")
    local day_name = comma and wd:sub(1, comma - 1) or wd
    local rest = comma and wd:sub(comma + 2) or ""
    table.insert(group, hitbox(centerLine(day_name, face(C.FACE_BOLD, fsize(0.075, 20)), C.TEXT, width), { month = true }))
    if rest ~= "" then table.insert(group, centerLine(rest, face(C.FACE_REGULAR, fsize(0.045, 14)), C.MUTED, width)) end
    table.insert(group, VerticalSpan:new{ width = gap })
    table.insert(group, centerLine(T("bloqueado às ") .. os.date("%H:%M", now), face(C.FACE_REGULAR, fsize(0.030, 10)), C.MUTED, width))
    -- 6.2: o clima numa linha discreta (opção)
    if ctx.weather_line and DashboardView.weatherLine then
        local okw, wl = pcall(DashboardView.weatherLine, ctx, width, true)
        if okw and wl then
            table.insert(group, VerticalSpan:new{ width = gap })
            table.insert(group, wl)
        end
    end
    -- 6.2: agenda em destaque: os 2 próximos compromissos em letra grande
    local focus
    if ctx.agenda_focus and ctx.show_agenda ~= false and DashboardView.agendaFocus then
        local okf, fw = pcall(DashboardView.agendaFocus, ctx, width, true, true, math.floor(height * 0.4))
        if okf then focus = fw else P.logger.warn("Repouso: agenda em destaque:", fw) end
    end
    local next_text = (not focus) and (ctx.tomorrow_text or DashboardView.nextEventText(ctx.events, now)) or nil
    if focus then
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, LineWidget:new{ dimen = Geom:new{ w = math.floor(width * 0.3), h = Size.line.thin }, background = C.BG })
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, focus)
    end
    if next_text and next_text ~= "" then
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, LineWidget:new{ dimen = Geom:new{ w = math.floor(width * 0.3), h = Size.line.thin }, background = C.BG })
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, mark("next", hitbox(centerLine(next_text, face(C.FACE_REGULAR, fsize(0.034, 11)), C.TEXT, width), { week = true }), next_text))
    end
    if ctx.show_battery then
        local okp, cap = pcall(function() return Device:getPowerDevice():getCapacity() end)
        if okp and tonumber(cap) then
            local txt = string.format(T("Bateria %d%%"), cap)
            if ctx.battery_days then txt = txt .. string.format(" · ~%d %s", ctx.battery_days, ctx.battery_days == 1 and T("dia") or T("dias")) end
            table.insert(group, VerticalSpan:new{ width = gap * 2 })
            table.insert(group, hitbox(centerLine(txt, face(C.FACE_REGULAR, fsize(0.024, 8)), cap < 15 and C.TEXT or C.MUTED, width, cap < 15 or nil),
                { battery = true }))
        end
    end
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = height }, group }
end

--- 6.2: Capa em tela cheia: a capa do tamanho que couber e, embaixo, uma
--- linha só com a hora, o progresso e o clima (se a linha do clima estiver ligada).
local function buildFullCover(ctx, book, width, height)
    local mf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local bits = {}
    if ctx.locked_clock == "clock" then
        bits[#bits + 1] = os.date("%H:%M", ctx.now)
    elseif ctx.locked_clock ~= "none" then
        bits[#bits + 1] = T("bloqueado às ") .. os.date("%H:%M", ctx.now)
    end
    if ctx.current_book and book.percent then
        bits[#bits + 1] = string.format("%d%%", math.floor(book.percent * 100 + 0.5))
    end
    if ctx.weather_line and DashboardView.weatherText then
        local okw, wt = pcall(DashboardView.weatherText, ctx)
        if okw and wt then bits[#bits + 1] = wt end
    end
    local foot = #bits > 0 and centerLine(table.concat(bits, " · "), mf, C.MUTED, width) or nil
    local foot_h = foot and (foot:getSize().h + Size.span.vertical_large * 2) or 0
    local cover_h = math.max(60, height - foot_h)
    local cover_w = math.floor(cover_h * 2 / 3)
    if cover_w > width then cover_w = width; cover_h = math.floor(width * 3 / 2) end
    local group = VerticalGroup:new{ align = "center",
        hitbox(CenterContainer:new{ dimen = Geom:new{ w = width, h = height - foot_h }, coverWidget(book, cover_w, cover_h, ctx) },
            { open = book.file, current = ctx.current_book ~= nil }),
    }
    if foot then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(group, foot)
    end
    return group
end

--- Capa: o livro em leitura em tamanho grande, com título, progresso e a data.
local function buildCoverTemplate(ctx, width, height)
    local book = ctx.current_book or (ctx.books and ctx.books[1])
    if not book then return nil end
    if ctx.cover_full and ctx.show_covers ~= false then return buildFullCover(ctx, book, width, height) end
    local top = buildTopBar(ctx, width)
    local tf = face(C.FACE_BOLD, fsize(0.034, 11))
    local mf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local date = DashboardView.formatLongDate(ctx.now) .. " · " .. T("bloqueado às ") .. os.date("%H:%M", ctx.now)
    -- 6.2: o clima numa linha discreta embaixo da data (opção)
    local wline
    if ctx.weather_line and DashboardView.weatherLine then
        local okw, wl = pcall(DashboardView.weatherLine, ctx, width, true)
        if okw then wline = wl end
    end
    -- texto embaixo: título (2 linhas), autor, progresso, faltam, data
    local text_h = math.floor(tf.size * 1.3) * 2 + math.floor(mf.size * 1.4) * 4 + Size.span.vertical_large * 3
        + (wline and wline:getSize().h or 0)
    local cover_h = math.max(60, height - top:getSize().h - text_h - Size.span.vertical_large * 2)
    local cover_w = math.floor(cover_h * 2 / 3)
    if cover_w > width then cover_w = width; cover_h = math.floor(width * 3 / 2) end
    local group = VerticalGroup:new{ align = "center",
        top,
        VerticalSpan:new{ width = Size.span.vertical_large },
        hitbox(CenterContainer:new{ dimen = Geom:new{ w = width, h = cover_h }, coverWidget(book, cover_w, cover_h, ctx) },
            { open = book.file, current = ctx.current_book ~= nil }),
        VerticalSpan:new{ width = Size.span.vertical_large },
        linesBox(book.title, tf, width, 2, C.TEXT),
    }
    if book.author_text then table.insert(group, linesBox(book.author_text, mf, width, 1, C.MUTED)) end
    if ctx.current_book and book.percent then table.insert(group, progressLine(book.percent, width)) end
    if ctx.current_book and book.left_text then
        table.insert(group, linesBox(DashboardView.leftText(book, mf, width), mf, width, 1, C.SUBTLE))
    end
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, linesBox(date, mf, width, 1, C.MUTED))
    if wline then table.insert(group, wline) end
    if ctx.tomorrow_text then table.insert(group, linesBox(ctx.tomorrow_text, mf, width, 1, C.TEXT)) end
    return group
end

--- 5.1: grifo do dia. Um trecho grifado em letra grande no meio da tela,
--- com a data e a hora do bloqueio em cima e o livro embaixo. A letra é a
--- maior que deixa o trecho inteiro caber; trecho enorme: a menor, com "…".
DashboardView.QUOTE_SIZES = { 0.052, 0.046, 0.040, 0.035, 0.031, 0.028 }

local function buildQuoteTemplate(ctx, width, height)
    local q = ctx.quote
    if not (q and q.text and q.text ~= "") then return nil end
    local now = ctx.now
    local top = VerticalGroup:new{ align = "center" }
    table.insert(top, centerLine(DashboardView.formatLongDate(now), face(C.FACE_BOLD, fsize(0.036, 12)), C.TEXT, width))
    if ctx.locked_clock == "clock" then
        table.insert(top, centerLine(os.date("%H:%M", now), face(C.FACE_BOLD, fsize(0.070, 20)), C.TEXT, width))
    elseif ctx.locked_clock ~= "none" then
        table.insert(top, centerLine(T("bloqueado às ") .. os.date("%H:%M", now), face(C.FACE_REGULAR, fsize(0.026, 9)), C.MUTED, width))
    end
    -- 6.2: o clima numa linha discreta (opção)
    if ctx.weather_line and DashboardView.weatherLine then
        local okw, wl = pcall(DashboardView.weatherLine, ctx, width, true)
        if okw and wl then table.insert(top, wl) end
    end
    local sf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local src = ctx.quote_show_book == false and "" or DashboardView.quoteSource(q)
    local src_h = src ~= "" and math.floor(sf.size * 1.5) * 2 or 0
    local gap = math.floor(height * 0.04)
    local inner = math.floor(width * 0.9)
    local avail = height - top:getSize().h - src_h - gap * 3
    if avail < 40 then return nil end
    local text = DashboardView.quoteText(q.text)
    if not text then return nil end
    local box
    for _, r in ipairs(DashboardView.QUOTE_SIZES) do
        local qf = face(C.FACE_REGULAR, fsize(r, 10))
        local b = TextBoxWidget:new{ text = text, face = qf, width = inner, alignment = "center", fgcolor = C.TEXT }
        if b:getSize().h <= avail then box = b; break end
        b:free()
    end
    if not box then
        local qf = face(C.FACE_REGULAR, fsize(DashboardView.QUOTE_SIZES[#DashboardView.QUOTE_SIZES], 10))
        local lh = math.floor((1 + 0.3) * qf.size + 0.5)
        box = linesBox(text, qf, inner, math.max(1, math.floor(avail / lh)), C.TEXT)
    end
    local group = VerticalGroup:new{ align = "center",
        top,
        VerticalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = avail + gap }, box },
    }
    if src ~= "" then table.insert(group, linesBox(src, sf, inner, 2, C.MUTED)) end
    if ctx.tomorrow_text then
        table.insert(group, VerticalSpan:new{ width = math.floor(gap / 2) })
        table.insert(group, linesBox(ctx.tomorrow_text, sf, width, 1, C.TEXT))
    end
    return group
end

DashboardView._buildQuoteTemplate = buildQuoteTemplate

DashboardView._buildCoverTemplate = buildCoverTemplate
DashboardView._buildMinimalTemplate = buildMinimalTemplate
DashboardView._screenFrame = screenFrame

end
