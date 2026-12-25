--[[--
The panel's Notes page: the actions, the note (in pages) and the folder's notes.
Loaded by repouso_view.lua: require("repouso_view_notes")(DashboardView, P).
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
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
local function shownName(name) return require("repouso_vaultnotes").shown(name) end

--[[ 6.6.1: Notes. At the top, the actions ("+ Jot down" for a single note, or "+ New" and
     "Today" for a folder; "Vault ›") and the server line ("Sync ›"); then the note (the
     most recent entries, which are at its end) or the folder's notes,
     pinned ones first. 7.2: without the other plugins section (the reading
     area gained the space). Each tap opens the note or the window. ]]
local function buildNotesPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local d = ctx.notes or {}
    local rf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local hf = face(C.FACE_BOLD, fsize(0.026, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local af = face(C.FACE_BOLD, fsize(0.026, 9))
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.021, 8)).size * 2.0)
    local gap = Size.span.vertical_large
    local avail = max_h
    local used = 0
    local function add(w, h)
        table.insert(group, w)
        used = used + (h or w:getSize().h)
    end
    local function hint(txt)
        local box = TextBoxWidget:new{ text = txt, face = rf, width = width, fgcolor = C.SUBTLE }
        add(box)
    end
    if not d.configured then
        add(
            DashboardView.emptyState(
                ctx,
                T("Suas notas do Obsidian aparecem aqui, e o que você anotar volta para ele."),
                { { T("Escolher a pasta do cofre ›"), "vault" } },
                width,
                rf
            )
        ) -- 7.3 (Q5)
        return group
    end
    -- 7.4: two sections on the same page: Local (only on the Kindle, quick
    -- notes) and Obsidian (the vault: sync, server, graph). Tapping switches.
    local ah = math.max(math.floor(af.size * 1.9), require("repouso_style").touchMin()) -- 7.28: for the finger
    if d.has_vault then
        local seg = HorizontalGroup:new{ align = "center" }
        local half = math.floor(width / 2)
        for i, sp in ipairs({ { "local", T("Locais") }, { "vault", T("Obsidian") } }) do
            local on = d.space == sp[1]
            local cw = i == 1 and half or (width - half)
            local t = TextWidget:new{
                text = sp[2],
                face = on and af or rf,
                fgcolor = on and C.BG or C.TEXT,
                max_width = cw - 8,
            }
            local inner = CenterContainer:new{ dimen = Geom:new{ w = cw - 4, h = ah }, t }
            local box = FrameContainer:new{
                bordersize = on and 0 or Size.border.thin,
                padding = 0,
                margin = 0,
                radius = Size.radius.window,
                background = on and C.TEXT or C.BG,
                color = C.TEXT,
                inner,
            }
            table.insert(
                seg,
                hitbox(
                    CenterContainer:new{ dimen = Geom:new{ w = cw, h = ah + 4 }, box },
                    { notes_space = sp[1] }
                )
            )
        end
        add(seg, ah + 4)
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    end
    -- actions, in equal cells (7.2: "Daily note" opens the daily note; "Vault ›",
    -- the vault copy on the Kindle, without Wi-Fi; the server is inside it)
    local acts = {}
    if d.mode == "note" then
        acts[#acts + 1] = { T("Anotar"), { note_add = d.note and d.note.rel } } -- 7.3: glossary
    else
        acts[#acts + 1] = { T("+ Nota"), { note_new = true } }
        acts[#acts + 1] = { T("Nota do dia"), { note_daily = true } }
    end
    -- 7.7: a new drawing (7.26.1: it used to go into the chosen note, and there is always one: all drawings
    -- went to it). In a note, via Open › Handwritten; with a single note for everything, its sheet
    local own = d.mode == "note" and d.note and not d.note.hand and tostring(d.note.rel) or ""
    own = own:lower():match("%.md$") and own -- in a .base (Obsidian table), the sheet line would break the file
    acts[#acts + 1] = { T("Nota à mão"), own and { note_hand = own } or { note_draw = true } }
    if d.space ~= "local" then
        acts[#acts + 1] = { T("Cofre ›"), { vault_browse = true } }
    elseif d.mode == "folder" and math.max(d.total or 0, #(d.list or {})) > 3 then -- 7.28: counts the drawings
        acts[#acts + 1] = { T("Todas ›"), { vault_browse = "local" } } -- 7.23: the ones that do not fit in the list
    end
    add(DashboardView.actionRow(acts, width))
    add(VerticalSpan:new{ width = Size.span.vertical_default }, Size.span.vertical_default)
    -- where they are and when it synced (7.5.1: Obsidian off, nothing: local notes fill the page;
    -- 7.25: with notes, not even the invitation: the vault folder is chosen in More › Settings and in the menu)
    if d.obsidian_off or (d.space == "local" and not d.has_vault and (d.total or 0) > 0) then
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    elseif d.space == "local" and not d.has_vault then
        -- without a vault: local notes work; Obsidian is one tap further
        add(
            hitbox(
                LeftContainer:new{
                    dimen = Geom:new{ w = width, h = math.floor(sf.size * 1.8) },
                    TextWidget:new{
                        text = T("Só no Kindle · Usar o Obsidian ›"),
                        face = sf,
                        fgcolor = C.SUBTLE,
                        max_width = width,
                    },
                },
                { setup = "vault" }
            ),
            math.floor(sf.size * 1.8)
        )
    elseif d.space ~= "local" and d.cloud then
        -- 7.25: the server line is the button: where it comes from, when it synced and "Sync ›"
        local lh = require("repouso_style").touchMin()
        local go = TextWidget:new{ text = T("Sincronizar ›"), face = af, fgcolor = C.TEXT, max_width = math.floor(width / 2) }
        local gw = go:getSize().w + Size.span.horizontal_default * 2
        local where = tostring(d.cloud) .. " · " .. tostring(d.where or "/") .. (d.status and (" · " .. d.status) or "")
        add(hitbox(HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = width - gw, h = lh },
                TextWidget:new{ text = where, face = sf, fgcolor = C.SUBTLE, max_width = width - gw } },
            P.RightContainer:new{ dimen = Geom:new{ w = gw, h = lh }, go } }, { vault_sync = true }), lh)
        gap = 0
    else
        local where = d.space == "local" and T("só no Kindle, não sincroniza") or T("só no Kindle (sem servidor)")
        if d.space ~= "local" and d.status then where = where .. " · " .. d.status end
        add(TextWidget:new{ text = where, face = sf, fgcolor = C.SUBTLE, max_width = width }, math.floor(sf.size * 1.8))
    end
    add(VerticalSpan:new{ width = gap }, gap)
    local nt = d.note
    if d.mode == "folder" then
        -- 7.0: the titles (the chosen one with ▸, pinned ones with the pin); tapping
        -- chooses the note and its text appears in the reading area just below
        local list = d.list or {}
        local files = 0 -- 7.24: handwritten sheets are in Handwritten, not in the notes total
        for _, it in ipairs(list) do if not it.hand then files = files + 1 end end
        local right = (d.total or 0) > files and string.format(T("%d no total"), d.total) or nil
        -- 7.3.3: tapping the list title switches the order (recent ↔ name)
        local order = d.sort == "name" and T("por nome ⇅") or T("recentes ⇅")
        right = right and (right .. " · " .. order) or order
        -- 7.26.1: the order with 40 px of height, for the finger
        local rest = math.max(0, require("repouso_style").px(40) - label_h)
        add(hitbox(VerticalGroup:new{ align = "left", sectionLabel(T("NOTAS"), width, right),
            VerticalSpan:new{ width = rest } }, { notes_sort = true }), label_h + rest)
        if #list == 0 then
            hint((d.space == "local" or not d.cloud) and T("Nenhuma nota ainda. Toque em + Nota.")
                or T("Nenhuma nota ainda. Toque em + Nota ou em Sincronizar."))
        end
        local nh = math.max(math.floor(rf.size * 2.2), require("repouso_style").px(48)) -- 7.23: taller lines, for the finger
        -- the reading area gets at least half of what is left
        local fit = math.floor((avail - used) * 0.45 / nh)
        local shown = math.max(math.min(#list, fit, DashboardView.NOTE_TITLES), (#list > 0) and 1 or 0)
        local rows = {}
        for idx = 1, shown do rows[idx] = list[idx] end
        -- 7.2: the chosen note always shows in the list (in place of the last one)
        local on_list = false
        for _, it in ipairs(rows) do if nt and it.rel == nt.rel then on_list = true end end
        if nt and not on_list and #rows > 0 then
            local chosen = d.extra
            for _, it in ipairs(list) do if it.rel == nt.rel then chosen = it end end
            if chosen then rows[#rows] = chosen end
        end
        for _, it in ipairs(rows) do
            local on = nt and it.rel == nt.rel
            local when = TextWidget:new{ text = it.when ~= shownName(it.name) and it.when or "", face = sf, fgcolor = C.SUBTLE }
            if it.pinned then -- 7.23: the pin before the date, also on the chosen one
                local mark = DashboardView.icon("pin_on", math.floor(sf.size * 1.2))
                    or TextWidget:new{ text = T("fixada") .. " ·", face = sf, fgcolor = C.SUBTLE }
                when = HorizontalGroup:new{ align = "center", mark, HorizontalSpan:new{ width = 6 }, when }
            end
            local ww = when:getSize().w
            local lead = on and "▸ " or "   "
            local name = TextWidget:new{ text = lead .. shownName(it.name), face = on and hf or rf,
                fgcolor = on and C.TEXT or C.MUTED, bold = on or nil, max_width = math.max(10, width - ww - 12) }
            local trow = OverlapGroup:new{ dimen = Geom:new{ w = width, h = nh },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = nh }, name },
                RightContainer:new{ dimen = Geom:new{ w = width, h = nh }, when } }
            -- tapping the already chosen note opens it
            add(hitbox(trow, on and { note = it.rel } or { note_pick = it.rel }), nh)
        end
        if nt then -- 7.18: a thin rule separates the list from the note text
            local lh = Size.line.thin or 1
            add(VerticalGroup:new{ align = "left", VerticalSpan:new{ width = math.floor(gap / 2) },
                LineWidget:new{ dimen = Geom:new{ w = width, h = lh }, background = C.LINE },
                VerticalSpan:new{ width = math.floor(gap / 2) } }, math.floor(gap / 2) * 2 + lh)
        end
    elseif nt then
        add(sectionLabel(DashboardView.upper(shownName(nt.name)), width), label_h)
    end
    if nt then
        local vp, vh = DashboardView.noteViewport(nt, width, avail - used,
            { rf = rf, hf = hf, sf = sf, af = af }, d.mode == "folder")
        if vp then add(vp, vh) end
    end
    return group
end

--- 7.0: up to how many titles the Notes page lists above the reading area.
DashboardView.NOTE_TITLES = 5

--- 7.0: splits the paragraphs (heights in `heights`) into pages that fit in
--- `room`: { {first, last}, ... }. from_end: the last page is full
--- (in entries, the most recent is at the end). A paragraph larger than the
--- area goes alone on a page (cut, with an ellipsis).
--- 7.26.1: `flex`: the minimum height of each drawing. It stays on the page of the text
--- before it, in the space left (heights[i] becomes that space); with
--- less than the minimum, it goes to the next page, at its own size.
function DashboardView.notePages(heights, room, from_end, heads, flex)
    heads, flex = heads or {}, flex or {}
    local pages, n = {}, #heights
    if from_end then
        local b = n
        while b >= 1 do
            local a, used = b, heights[b]
            if flex[b] then -- does all the text of this drawing fit with it?
                local top, text = b, 0
                while top > 1 and not flex[top - 1] do top = top - 1; text = text + heights[top] end
                if text + used > room and text + flex[b] <= room then
                    heights[b] = room - text
                    used = heights[b]
                end
            end
            while a > 1 and used + heights[a - 1] <= room do a = a - 1; used = used + heights[a] end
            -- a heading does not close the page above: its first paragraph goes with it
            if a > 1 and a < b and heads[a - 1] then a = a + 1 end
            table.insert(pages, 1, { a, b })
            b = a - 1
        end
    else
        local a = 1
        while a <= n do
            local b, used = a, heights[a]
            while b < n do
                local left = room - used
                if heights[b + 1] > left and flex[b + 1] and flex[b + 1] <= left then heights[b + 1] = left end
                if heights[b + 1] > left then break end
                b = b + 1
                used = used + heights[b]
            end
            -- a heading at the foot of a page moves to the next, with its text
            if b > a and b < n and heads[b] then b = b - 1 end
            pages[#pages + 1] = { a, b }
            a = b + 1
        end
    end
    return pages
end

-- the pages of the last note measured (measuring is the costly part: each paragraph
-- becomes a TextBoxWidget); if note, width or height change, measures again
local pages_cache = { key = nil, pages = nil, sizes = nil }
--- 7.26.1: how far a drawing shrinks to stay on the text page.
DashboardView.NOTE_HAND_MIN = 0.4

--- 7.0: the Notes page reading area: the note text in a box, one
--- page at a time, with "▲", "2 / 5", "▼" and "Open ›" below (7.3: arrows without text).
--- Tapping the text also opens the note. Returns the widget and the height (or nil,
--- with no space).
local function flatName(s)
    return (require("repouso_vaultnotes").shown(s):gsub("[%s_]+", " "):gsub("^ ", ""):gsub(" $", ""))
end
function DashboardView.noteViewport(nt, width, room_h, f, from_start)
    if nt.hand then return DashboardView.handnoteViewport(nt, width, room_h, f) end -- 7.9 (repouso_view_handnote)
    local flat = DashboardView.bands ~= false and DashboardView.einkNotes ~= false -- 7.6.6: no box, as in Folha
    local border = flat and 0 or math.max(1, Size.border.thin or 1)
    local pad = flat and 0 or math.floor(f.rf.size * 0.6)
    local nav_h = math.floor(f.af.size * 2.5)
    -- 7.23: Pin and Open with a button's height (7.24: also in landscape, if the text still fits)
    local touch = require("repouso_style").touchMin()
    if room_h - touch - 2 * (border + pad) >= f.rf.size * 3 then nav_h = math.max(nav_h, touch) end
    local inner_w = width - 2 * (border + pad)
    local inner_h = room_h - nav_h - 2 * (border + pad)
    if inner_h < f.rf.size * 3 or inner_w < 40 then return nil end
    local bgap = math.floor(f.rf.size * 0.45)
    local from_end = not from_start
    local col_w = DashboardView.noteColumn(f) -- 7.6.6: in the Folha design (repouso_view_noterow)
    -- 7.23: the note's handwritten sheet is its drawing (with no ink here, the name)
    local function box(b, h)
        local img = b.stamp and nt.plugin
            and require("repouso_handtext").widget(nt.plugin, b.hand, inner_w, math.min(h or inner_h, inner_h), C.dark)
        return img or DashboardView.noteRow(b, f, inner_w, h, col_w)
    end
    local blocks = nt.blocks or {}
    -- 7.24: the name is already in the list above: a 1st line "# title" equal to it is not repeated
    if #blocks > 1 and blocks[1].heading and not nt.cut_before
        and flatName(blocks[1].text) == flatName(nt.name) then
        blocks = { unpack(blocks, 2) }
    end
    local stamps = {}
    for _, b in ipairs(blocks) do stamps[#stamps + 1] = b.stamp end
    local content = VerticalGroup:new{ align = "left" }
    local content_h = 0
    local pages, sizes, cur = {}, {}, 1
    if nt.missing or #blocks == 0 then
        local hint = TextBoxWidget:new{ face = f.rf, width = inner_w, fgcolor = C.SUBTLE,
            text = nt.missing and T("A nota ainda não está no Kindle: toque em Sincronizar, ou em Anotar para começar.")
                or T("A nota está vazia: toque em Abrir.") }
        table.insert(content, hint)
        content_h = hint:getSize().h
    else
        local key = table.concat(
            { nt.rel, tostring(nt.mtime), inner_w, inner_h, #blocks, tostring(from_end), tostring(flat),
                table.concat(stamps, ",") },
            "\1"
        )
        if pages_cache.key == key then
            pages, sizes = pages_cache.pages, pages_cache.sizes
        else
            local heights, heads, flex = {}, {}, {}
            for i, b in ipairs(blocks) do
                local w = box(b)
                heights[i] = w:getSize().h + bgap
                heads[i] = b.heading or nil
                if b.stamp and w.image then
                    flex[i] = math.floor((heights[i] - bgap) * DashboardView.NOTE_HAND_MIN) + bgap
                end
                w:free()
            end
            pages = DashboardView.notePages(heights, inner_h + bgap, from_end, heads, flex)
            for i in pairs(flex) do sizes[i] = heights[i] - bgap end
            pages_cache.key, pages_cache.pages, pages_cache.sizes = key, pages, sizes
        end
        cur = tonumber(nt.page) or (from_end and #pages or 1)
        cur = math.max(1, math.min(#pages, cur))
        local pg = pages[cur]
        for i = pg[1], pg[2] do
            local w = box(blocks[i], sizes[i])
            local h = w:getSize().h
            if h > inner_h - content_h then
                -- does not fit even alone: its beginning, with an ellipsis (the rest, on opening)
                w:free()
                h = math.max(f.rf.size, inner_h - content_h)
                w = box(blocks[i], h)
            end
            -- 7.2: tapping a box marks the task (area smaller than that of the
            -- whole box, which opens editing: wins the tap)
            local b = blocks[i]
            if b.task and b.line then
                w = hitbox(w, { note_task = { rel = nt.rel, line = b.line }, note_hold = nt.rel })
            end
            table.insert(content, w)
            content_h = content_h + h
            if i < pg[2] then
                table.insert(content, VerticalSpan:new{ width = bgap })
                content_h = content_h + bgap
            end
        end
    end
    -- the box always has the same height: the buttons do not move
    if inner_h > content_h then table.insert(content, VerticalSpan:new{ width = inner_h - content_h }) end
    local frame = FrameContainer:new{ bordersize = border, radius = Size.radius.window or 7, padding = pad,
        margin = 0, color = C.TEXT, background = C.BG, content }
    --[==[ 7.3 (Q7): tapping the text turns the page (right half: forward;
         left: back), as in the news reader; editing is on long
         press (note_hold) and in Edit in the note window. No simple
         tap opens the keyboard. ]==]
    local fs = frame:getSize()
    local half = math.floor(fs.w / 2)
    local function side(p, w)
        local act = { note_hold = nt.rel }
        if p and pages[p] and p ~= cur then act.note_page = { rel = nt.rel, page = p, mtime = nt.mtime } end
        return hitbox(CenterContainer:new{ dimen = Geom:new{ w = w, h = fs.h }, VerticalSpan:new{ width = 0 } }, act)
    end
    local out = VerticalGroup:new{ align = "left", OverlapGroup:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, frame,
        LeftContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur - 1, half) },
        RightContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur + 1, fs.w - half) } } }
    -- below: pages on the left (▲ 1 / 2 ▼, together); on the right, the pin
    -- (7.26.1: icon only, filled on a pinned note) and Open, at the text margin
    local cell = math.min(touch, math.floor(width / 6))
    local ends, row_w = HorizontalGroup:new{ align = "center" }, 0
    local function put(group, widget, w, container, action)
        local c = container:new{ dimen = Geom:new{ w = w, h = nav_h }, widget }
        table.insert(group, action and hitbox(c, action) or c)
        row_w = row_w + w
    end
    local function label(text, color, max_w)
        return TextWidget:new{ text = text, face = f.af, fgcolor = color or C.TEXT, max_width = max_w }
    end
    local row = HorizontalGroup:new{ align = "center" }
    if #pages > 1 then
        local function go(p) return pages[p] and { note_page = { rel = nt.rel, page = p, mtime = nt.mtime } } or nil end
        local up, down = go(cur - 1), go(cur + 1)
        put(row, label("▲", up and C.TEXT or C.SUBTLE, cell), cell, LeftContainer, up)
        local pc = TextWidget:new{ text = string.format("%d / %d", cur, #pages), face = f.sf, fgcolor = C.SUBTLE }
        put(row, pc, pc:getSize().w, CenterContainer)
        put(row, label("▼", down and C.TEXT or C.SUBTLE, cell), cell, RightContainer, down)
    end
    if nt.can_pin then
        local ic = DashboardView.icon(nt.pinned and "pin_on" or "pin", math.floor(f.af.size * 1.5))
            or label(nt.pinned and T("Desafixar") or T("Fixar"), C.TEXT, cell * 2)
        put(ends, ic, math.max(cell, ic:getSize().w), CenterContainer, { note_pin = nt.rel })
    end
    local open = label(T("Abrir ›"), C.TEXT, math.floor(width / 3))
    put(ends, open, math.max(cell, open:getSize().w + Size.span.horizontal_default * 2), RightContainer, { note = nt.rel })
    table.insert(row, HorizontalSpan:new{ width = math.max(0, width - row_w) })
    table.insert(row, ends)
    table.insert(out, row)
    return out, room_h
end

DashboardView._buildNotesPage = buildNotesPage
DashboardView._PAGE_BUILDERS.notes = buildNotesPage
end
