--[[--
6.6.1: windows for Obsidian notes (the panel's Notes page): view the
note, jot (text at the end), create a note and edit.
Saving is always all or nothing (repouso_vaultnotes.lua); with Wi-Fi
on, sync with the server runs right after, in the background.
Loaded by repouso_panels.lua: require("repouso_panels_notes")(Panels, P).
]]
return function(Panels, P)
local Popup = P.Popup
local T = P.T
local UIManager = P.UIManager
local Safe = require("repouso_safe")
local VerticalSpan = P.VerticalSpan
local Size = P.Size
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local bold = P.bold
local text = P.text

local function toast(msg)
    pcall(function() Popup.brief(msg) end)
end

local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

--- 7.24: where the underline of a TextBoxWidget goes: { {x, y, w} }, one stroke
--- per text line. `ranges`: { {first, last letter} }.
function Panels.underlineSpans(tb, ranges)
    local out = {}
    local lines, lh = tb.vertical_string_list, tb.line_height_px
    local gap = math.max(2, math.floor(tb.face.size * 0.12 + 0.5))
    for ln = 1, math.min(#lines, tb.lines_per_page or #lines) do
        local line = lines[ln]
        local last = line.end_offset or (lines[ln + 1] and lines[ln + 1].offset - 1) or #tb.charlist
        for _, r in ipairs(ranges) do
            local a, b = math.max(r[1], line.offset), math.min(r[2], last)
            local x0, x1
            if tb.use_xtext then
                if a <= b then tb:_shapeLine(line) end
                for _, g in ipairs(a <= b and line.xglyphs or {}) do
                    if g.is_cluster_start and g.text_index >= a and g.text_index <= b then
                        x0, x1 = math.min(x0 or g.x0, g.x0), math.max(x1 or g.x1, g.x1)
                    end
                end
            elseif a <= b then
                x0 = tb:_getXYForCharPos(a)
                x1 = tb:_getXYForCharPos(b) + (tb.char_width[tb.charlist[b]] or 0)
            end
            if x0 and x1 > x0 then
                out[#out + 1] = { x = x0, y = (ln - 1) * lh + tb:getBaseline() + gap, w = math.min(x1, tb.width) - x0 }
            end
        end
    end
    return out
end

--- Underlines the links with a single, continuous line. (Before, U+0332 after
--- each letter: the font joined strokes of different widths, one over
--- the other, and the line came out broken and doubled.)
function Panels.underline(tb, ranges, color)
    if not (ranges and tb.paintTo) then return tb end
    local paint, spans = tb.paintTo, nil
    tb.paintTo = function(self, bb, x, y)
        paint(self, bb, x, y)
        if not spans then
            local ok, r = pcall(Panels.underlineSpans, self, ranges)
            spans = ok and r or {}
        end
        for _, l in ipairs(spans) do bb:paintRect(x + l.x, y + l.y, l.w, math.max(1, Size.line.thin or 1), color) end
    end
    return tb
end

--- 7.0.6: drawn Markdown (repouso_markdown.lua): larger headings, lists
--- with indent and separate marker, checkboxes, quotes and callouts with
--- a rule, code in a fixed-width font, lines and simple tables. `md` is the text
--- without the properties. One item per block (pagination cuts between them).
function Panels.markdownItems(w, c, md, opts)
    opts = opts or {}
    local Markdown = require("repouso_markdown")
    local blocks = Markdown.blocks(md, { underline = opts.on_link and true or nil }) -- 7.5.1
    local HorizontalGroup, HorizontalSpan = P.HorizontalGroup, P.HorizontalSpan
    local LineWidget, Geom = P.LineWidget, P.Geom
    local base = opts.size or 0.027
    local tf, sf = regular(base), regular(base * 0.92)
    local H = { bold(base * 1.3), bold(base * 1.15), bold(base * 1.05) }
    local unit = math.floor(tf.size * 1.2 + 0.5)
    local function mono()
        local ok, f = pcall(function() return require("ui/font"):getFace("infont", (sf.orig_size or sf.size)) end)
        return ok and f or sf
    end
    local function span(h) return VerticalSpan:new{ width = h } end
    local items = {}
    -- 7.3.6: no block taller than the window page. A long paragraph
    -- (common in Obsidian) exceeded the body height, the window went off
    -- the screen and the bottom buttons (More…) were out of place for tapping.
    local line_h = math.floor((1 + 0.3) * tf.size + 0.5)
    local page_h = opts.max_h or (P.Popup and P.Popup.fixedBodyHeight and P.Popup.fixedBodyHeight()) or line_h * 20
    local max_lines = math.max(3, math.min(30, math.floor(page_h / line_h) - 1))
    -- 7.4.1: cuts into pieces of ~700 bytes BEFORE measuring. 7.3.6 measured the
    -- whole paragraph at each step (a TextBoxWidget of the entire text), and a
    -- huge paragraph exhausted the Kindle's memory until it rebooted.
    local CHUNK = 700
    local function chunks(t)
        local out, i, n = {}, 1, #t
        while i <= n do
            if n - i + 1 <= CHUNK + 200 then out[#out + 1] = t:sub(i); break end
            local cut = t:find("%s", i + CHUNK - 100)
            if not cut or cut > i + CHUNK + 200 then
                cut = i + CHUNK - 1
                while cut > i and (t:byte(cut + 1) or 0) >= 0x80 and (t:byte(cut + 1) or 0) < 0xC0 do cut = cut - 1 end
            end
            out[#out + 1] = t:sub(i, cut)
            i = cut + 1
        end
        return out
    end
    local function fitText(t, face)
        local TB = P.TextBoxWidget
        local limit = max_lines * line_h
        while t and t:match("%S") do
            local probe = TB
                and #t >= 80
                and TB:new{ text = t, face = face, width = w, bgcolor = c.bg, fgcolor = c.text }
            local h = probe and probe:getSize().h or 0
            if probe and probe.free then probe:free() end
            if h <= limit or #t < 80 then
                items[#items + 1] = cappedBox(t, face, w, c.text, c.bg, max_lines)
                return
            end
            -- cuts at a fraction that fits (with slack), always at a space
            local n = math.max(60, math.floor(#t * limit / h * 0.85))
            local cut = t:find("%s", n) or #t
            if cut >= #t then cut = (t:sub(1, n):match(".*()%s") or n) end
            while cut > 1 and (t:byte(cut + 1) or 0) >= 0x80 and (t:byte(cut + 1) or 0) < 0xC0 do cut = cut - 1 end
            items[#items + 1] = cappedBox(t:sub(1, cut), face, w, c.text, c.bg, max_lines)
            t = t:sub(cut + 1)
        end
    end
    local function listRow(marker, t, indent, color, done, under)
        local left = indent * unit
        local mw = unit + math.floor(unit / 2)
        local body = cappedBox(
            t,
            tf,
            math.max(unit * 4, w - left - mw),
            done and c.muted or color or c.text,
            c.bg,
            max_lines
        )
        Panels.underline(body, under, done and c.muted or color or c.text)
        local row = HorizontalGroup:new{ align = "top" }
        if left > 0 then row[#row + 1] = HorizontalSpan:new{ width = left } end
        row[#row + 1] = cappedBox(marker, tf, mw, done and c.muted or c.text, c.bg, 1)
        row[#row + 1] = body
        return row
    end
    -- 7.5: passage with a [[ ]] link: a tap opens the note
    local function linked(widget, b)
        if not (opts.on_link and b.link) then return widget end
        local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, widget }
        box.tap_callback = function() opts.on_link(b.link) end
        box.exact_tap = true
        return box
    end
    -- 7.23: the handwritten sheet of the note: the drawing; a tap opens the sheet
    local hands = 0
    local function handItem(id, more)
        local HT = require("repouso_handtext")
        hands = hands + 1
        local img = opts.plugin and hands <= HT.MAX_SHOWN and HT.widget(opts.plugin, id, w, page_h, c.dark)
        if img then -- 7.26.1: on the page of the preceding text, in the leftover space (the footer grows with 2 pages)
            local h, least = img:getSize().h, require("repouso_view").NOTE_HAND_MIN
            local function room(max, many)
                local pages = Popup.paginate(items, max, w, many)
                for _, it in ipairs(pages[#pages]) do max = max - it:getSize().h end
                return max, #pages
            end
            local left, n = room(page_h, true)
            if n > 1 or more or left < h * least then
                left = room(page_h - Popup.footerHeight(2) + Popup.footerHeight(1), true)
            end
            if h > left and left >= h * least then
                img = HT.widget(opts.plugin, id, w, left, c.dark) or img
            end
        end
        local tap = opts.on_hand and function() opts.on_hand(id) end
        local pad = 0
        if not img then
            img = cappedBox((tap and "› " or "") .. T("Nota à mão"), tf, w, c.muted, c.bg, 1)
            pad = tap and math.max(0, math.ceil((require("repouso_style").touchMin() - img:getSize().h) / 2)) or 0
        end
        local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, padding_top = pad,
            padding_bottom = pad, background = c.bg, img }
        if tap then box.tap_callback, box.exact_tap = tap, true end
        return box
    end
    local prev
    for i, b in ipairs(blocks) do
        local k = b.kind
        -- spacing between different types (lists and table rows stay together)
        if i > 1 and (k ~= prev or k == "p" or k == "quote" or k == "code" or k == "hand") then
            items[#items + 1] = span(k == "h" and Size.span.vertical_large * 2 or Size.span.vertical_default)
        end
        prev = k
        if k == "h" then
            local hw = cappedBox(b.text, H[math.min(b.level, 3)], w, b.level > 3 and c.muted or c.text, c.bg, 4)
            -- 7.2: the headings, for the "Títulos" list to find the page of each
            if opts.heads then opts.heads[#opts.heads + 1] = { text = b.text, level = b.level, widget = hw } end
            items[#items + 1] = { widget = hw, keep_with_next = true }
        elseif k == "p" then
            -- long paragraph in pieces: pagination cuts between them
            if b.text:match("%S") then
                local face = b.strong and bold(base) or tf
                for _, part in ipairs(chunks(b.text)) do fitText(part, face) end
                if b.link and opts.on_link then
                    Panels.underline(items[#items], b.under, c.text)
                    items[#items] = linked(items[#items], b)
                end
            end
        elseif k == "li" then
            items[#items + 1] = linked(
                listRow((b.link and opts.on_link and b.bullet == "•") and "›" or b.bullet, b.text, b.indent, nil, nil,
                    b.under),
                b
            )
        elseif k == "task" then
            local row = listRow(b.done and "✓" or "○", b.text, b.indent, nil, b.done, b.under)
            -- 7.2: a tap on the box checks or unchecks it (saves to the note)
            if opts.on_task and b.line then
                -- 7.6.9: the height of a touch target, with the text in the middle
                local tall = require("repouso_style").touchMin()
                local rh = row:getSize().h
                local pad = rh < tall and math.floor((tall - rh) / 2) or 0
                local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0,
                    padding_top = pad, padding_bottom = pad, background = c.bg, row }
                box.tap_callback = function() opts.on_task(b) end
                row = box
            end
            items[#items + 1] = row
        elseif k == "quote" then
            local t = b.title and ((b.text ~= "" and (b.title .. "\n" .. b.text)) or b.title) or b.text
            items[#items + 1] = Panels.quoteBlock(t, sf, w, c, max_lines, b.title and c.text or c.muted)
        elseif k == "code" then
            local lines, chunk = {}, {}
            for l in (b.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
            for j, l in ipairs(lines) do
                chunk[#chunk + 1] = l
                if #chunk == 15 or j == #lines then
                    items[#items + 1] = cappedBox(
                        table.concat(chunk, "\n"):match("%S") and table.concat(chunk, "\n") or " ",
                        mono(),
                        w,
                        c.muted,
                        c.bg,
                        max_lines
                    )
                    chunk = {}
                end
            end
        elseif k == "hand" then
            items[#items + 1] = handItem(b.id, i < #blocks)
        elseif k == "rule" then
            items[#items + 1] = LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line }
        elseif k == "row" then
            local cells = cappedBox(table.concat(b.cells, "  ·  "), b.header and bold(base * 0.92) or sf, w, c.text, c.bg, 6)
            Panels.underline(cells, b.under, c.text)
            items[#items + 1] = linked(cells, b)
        end
    end
    if #items == 0 and opts.empty ~= false then
        items[1] = text(opts.empty or T("A nota está vazia."), regular(0.026), c.muted, w)
    end
    return items
end

--- On which page of `pages` each heading is (`heads` from markdownItems).
function Panels.headPages(heads, pages)
    local out = {}
    for _, h in ipairs(heads or {}) do
        local pg = 1
        for i, page in ipairs(pages or {}) do
            local hit = false
            for _, wd in ipairs(page) do if wd == h.widget then hit = true; break end end
            if hit then pg = i; break end
        end
        out[#out + 1] = { text = h.text, level = h.level, page = pg }
    end
    return out
end

--- Window of a note. Returns the popup (or nil).
--- 7.2: `opts.back` (function): "‹ Voltar" (goes back to the vault, search or
--- links); `opts.page`: opens on this page (otherwise on the last: the most
--- recent entries are at the end). 7.3: Jot, Edit and More… (the
--- rest); a tap on a "○" box checks the task. 7.23: Handwrite (the note's
--- sheets); with "‹ Voltar", Edit goes to More….
--- 7.23: the title is already at the top of the window: a 1st "# title" line equal to it is not repeated
--- (an empty line remains, so the ○ boxes stay on the right line).
function Panels.untitled(md, rel)
    local VN = require("repouso_vaultnotes")
    local function flat(s) return (VN.shown(s):gsub("[%s_]+", " "):gsub(" $", "")) end
    return (md:gsub("^(%s*)#%s+([^\n]*)", function(gap, t)
        local name = flat(VN.title(rel)) -- 7.29: or equal without what does not fit in a file name ("Feira: lista")
        return (flat(t) == name or flat(VN.safeName(t)) == name
            -- 7.32: an event's note: "# 11/12/2026 Reunião: prazos"
            or flat(VN.safeName((t:gsub("(%d%d)/(%d%d)/(%d%d%d%d)", "%1-%2-%3")))) == name) and gap or nil
    end, 1))
end

function Panels.showNote(plugin, rel, opts)
    opts = type(opts) == "table" and opts or {}
    local VN = require("repouso_vaultnotes")
    local Nav = require("repouso_vaultnav")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return nil end
    local body = VN.read(sc.dir, rel)
    local c = colors(plugin)
    -- 7.4: full-screen reading, like that of the news (a tap on the text turns the
    -- page; long press selects)
    local w = Popup.contentWidth(true)
    local page_h = Popup.fixedBodyHeight(0, true)
    local lfs = require("libs/libkoreader-lfs")
    local mt = lfs.attributes(sc.dir .. "/" .. rel, "modification")
    local sub = mt and string.format(T("alterada %s"), os.date("%d/%m/%Y", mt)) or T("ainda não está no Kindle")
    if Nav.parent(rel) ~= "" then sub = Nav.parent(rel) .. " · " .. sub end
    local popup
    -- KOReader's keyboard stays under a modal window: the note closes
    -- first and comes back (already with the change) when the text box closes
    local function reopen(page)
        Panels.showNote(plugin, rel, { back = opts.back, page = page or (popup and popup.page) })
    end
    local function back() reopen() end
    -- 7.2: recently opened (in memory; they go to disk with the others)
    if body then
        local recent = Nav.touchRecent(plugin:getSetting("notes_recent"), rel)
        if plugin.setSoft then
            pcall(plugin.setSoft, plugin, "notes_recent", recent)
        else
            plugin:setSetting("notes_recent", recent)
        end
    end
    local heads = {}
    local shown = Panels.untitled(VN.body(body or ""), rel)
    -- 7.5: a tap on a passage with a [[link]] opens the note (‹ Voltar returns here)
    local function onLink(target)
        local files = Nav.index(sc.dir)
        if target:lower():match("%.base$") then toast(require("repouso_markdown").queryText()); return end
        local to = Nav.resolve(files, target, rel)
        if not to then
            toast(sc.is_local and T("Nota apagada ou com outro nome") or T("Essa nota não está no Kindle"))
            return
        end
        if to == rel then return end
        local page = popup and popup.page
        if popup then UIManager:close(popup) end
        Panels.showNote(plugin, to, { back = function() reopen(page) end })
    end
    local function onTask(b)
        local raw = VN.read(sc.dir, rel)
        if not raw then return end
        local norm = raw:gsub("\r\n", "\n")
        local new, done = Nav.toggleTask(norm, Nav.frontLines(norm) + b.line)
        if not new then failed(T("Não deu para marcar: a nota mudou. Abra de novo.")); return end
        local okw, err = VN.writeFile(sc.dir .. "/" .. rel, new)
        if not okw then failed(T("Não deu para gravar a nota: ") .. tostring(err)); return end
        local page = popup and popup.page
        if popup then UIManager:close(popup) end
        toast(done and T("Tarefa feita ✓") or T("Tarefa reaberta"))
        Panels.noteChanged(plugin)
        reopen(page)
    end
    -- 7.23: the handwritten sheets of this note; on return, the note again (the new sheet is at the end)
    local HT = require("repouso_handtext")
    local okh, sheets = pcall(HT.learn, plugin, sc, rel, body)
    local function openHand(id)
        local page, n = popup and popup.page, okh and #sheets or 0
        Panels.noteHand(plugin, rel, id, function()
            local okn, now = pcall(HT.learn, plugin, sc, rel)
            Panels.showNote(plugin, rel, { back = opts.back, page = not (okn and #now > n) and page or nil })
        end)
    end
    local function onHand(id)
        if HT.stamp(plugin, id) == 0 then toast(T("Esta página não está neste Kindle")); return end
        if popup then UIManager:close(popup) end
        openHand(id)
    end
    local items = Panels.markdownItems(w, c, shown, { heads = heads, on_task = body and onTask or nil, max_h = page_h,
        on_link = body and onLink or nil, on_hand = body and onHand or nil, plugin = plugin })
    -- 7.5: who points to this one (with the index up to date; without reading the notes)
    if body then -- 7.5.1: also in local notes (own index)
        pcall(function()
            local Index = require("repouso_vaultindex")
            Index.load(Index.pathFor(plugin, sc.is_local))
            if not Index.fresh(sc.dir, Nav.index(sc.dir)) then return end
            local n = #(Index.backlinks(rel) or {})
            if n == 0 then return end
            items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
            items[#items + 1] = Panels.vaultRow(
                w,
                c,
                "‹",
                n == 1 and T("1 nota leva a esta") or string.format(T("%d notas levam a esta"), n),
                T("toque para ver as ligações"),
                function()
                    if popup then UIManager:close(popup) end
                    Panels.noteLinks(plugin, rel, reopen)
                end)
        end)
    end
    local pages = Popup.paginate(items, page_h, w, true) -- 7.3: one row of buttons
    local pinned = false
    for _, r in
        ipairs(type(plugin:getSetting("notes_pinned")) == "table" and plugin:getSetting("notes_pinned") or {})
    do
        if r == rel then pinned = true end
    end
    --[==[ 7.3: a single row, with at most 4 actions. 7.23: Jot · Handwrite ·
         Edit · More… or ‹ Voltar · Jot · Handwrite · More…. The rest is in
         More… (Edit, Headings, Links, Pin, Show on the Notes tab
         and, last, Delete…, which asks for confirmation). ]==]
    local row = {}
    if opts.back then
        row[#row + 1] = { text = T("‹ Voltar"), close = true, callback = function() opts.back() end }
    end
    row[#row + 1] = { text = T("Anotar"), close = true, callback = function() Panels.noteAppend(plugin, rel, back) end }
    row[#row + 1] = { text = T("Nota à mão"), close = true, callback = function() openHand() end }
    local more = {}
    if body and VN.editable(sc.dir, rel) then
        local edit = { text = T("Editar"), close = true, callback = function() Panels.noteEdit(plugin, rel, back) end }
        if opts.back then more[1] = edit else row[#row + 1] = edit end
    end
    if body and require("repouso_noterename").allowed(sc, rel) then
        more[#more + 1] = { text = T("Renomear"), callback = function()
            Panels.noteRename(plugin, rel, back, function(to)
                Panels.showNote(plugin, to, { back = opts.back, after_delete = opts.after_delete, page = popup.page })
            end)
        end }
    end
    more[#more + 1] = { text = T("Títulos"), callback = function()
        Panels.noteOutline(plugin, rel, Panels.headPages(heads, pages), reopen)
    end }
    more[#more + 1] = { text = T("Ligações"), callback = function() Panels.noteLinks(plugin, rel, reopen) end }
    more[#more + 1] = { text = pinned and T("Desafixar") or T("Fixar"), callback = function()
        local list, on = Nav.togglePin(plugin:getSetting("notes_pinned"), rel)
        plugin:setSetting("notes_pinned", #list > 0 and list or nil)
        toast(on and T("Fixada no alto da página Notas") or T("Não está mais fixada"))
        pcall(plugin.refreshPanel, plugin)
        reopen()
    end }
    -- in a folder: show this note in the reading area of the Notes page
    if not sc.note and body then
        more[#more + 1] = { text = T("Mostrar na aba Notas"), callback = function()
            VN.setView(rel)
            pcall(plugin.refreshPanel, plugin)
            toast(T("Na área de leitura da página Notas"))
        end }
    end
    -- 7.0.4: delete (with confirmation), always last
    if body then
        more[#more + 1] = { text = T("Excluir…"), callback = function()
            Panels.noteDelete(plugin, rel, back, opts.after_delete or opts.back)
        end }
    end
    row[#row + 1] = Popup.moreButton(more, VN.shown(VN.title(rel)))
    popup = Popup:new{
        title = VN.shown(VN.title(rel)),
        subtitle = sub, title_first = true,
        colors = c,
        fixed = true,
        fullscreen = true,
        tap_pages = true,
        text_select = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(opts.page) or #pages)),
        buttons = row,
    }
    UIManager:show(popup)
    return popup
end

--- 7.23: "Handwrite": the note's sheets in the notebook: `id`, the last one or a new one.
--- `back`: when closing the notebook.
function Panels.noteHand(plugin, rel, id, back)
    local sc = require("repouso_vaultnotes").scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    return Safe.call("nota à mão", function()
        return require("repouso_handnote_ui").open(plugin, { note = { sc = sc, rel = rel }, id = id, done = back })
    end)
end

--- After saving: updates the panel and syncs with the server (if possible).
--- 7.3: after deleting `rel` (on the Kindle or on the server): leaves the pinned,
--- the recently opened, the reading area and the drafts.
function Panels.forgetNote(plugin, rel)
    if type(rel) ~= "string" then return end
    local function drop(key)
        local list = plugin:getSetting(key)
        if type(list) ~= "table" then return end
        local keep, gone = {}, false
        for _, r in ipairs(list) do if r == rel then gone = true else keep[#keep + 1] = r end end
        if gone then plugin:setSetting(key, #keep > 0 and keep or nil) end
    end
    pcall(function() require("repouso_handtext").forget(plugin, rel) end) -- 7.23
    pcall(drop, "notes_pinned")
    pcall(drop, "notes_recent")
    pcall(function()
        local VN = require("repouso_vaultnotes")
        if VN.view and VN.view.rel == rel then VN.view = {} end
    end)
    pcall(function()
        local Draft = require("repouso_notedraft")
        Draft.clear(Draft.key("append", rel))
        Draft.clear(Draft.key("edit", rel))
    end)
    pcall(function() require("repouso_vaultnav").invalidate() end)
end

local function changed(plugin)
    pcall(function() require("repouso_plugins").invalidate() end)
    pcall(function() require("repouso_vaultnav").invalidate() end)
    if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
end
Panels.noteChanged = changed

--- Closes the text box. The repeated tap of whoever closed it does not fall on the
--- panel (Popup.markClosed); `back` (if any) reopens the window it came from.
local function closeDialog(dialog, back)
    UIManager:close(dialog)
    pcall(Popup.markClosed, "caixa de texto")
    if back then pcall(back) end
end

--- The end of the note (the last lines with text), to recall where you stopped.
function Panels.noteContext(VN, body, n)
    local blocks = VN.blocks(body or "")
    if #blocks == 0 then return T("A nota está vazia: esta será a primeira anotação.") end
    local out = {}
    for i = math.max(1, #blocks - (n or 5) + 1), #blocks do
        local t = blocks[i].text
        if #t > 160 then t = t:sub(1, 160):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
        out[#out + 1] = t
    end
    return table.concat(out, "\n")
end

--- "Jot": the text at the end of the note (creates the note if missing).
--- `back`: reopens the window it came from (saving or cancelling).
function Panels.noteAppend(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local Draft = require("repouso_notedraft")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    -- 7.1: what you typed comes back, if the window closed without saving
    local key = Draft.key("append", rel)
    local draft, at = Draft.load(key)
    -- 7.24: few lines of the end: with the keyboard open, there is room to write (even less in landscape)
    local screen = require("device").screen
    local wide = screen:getWidth() > screen:getHeight()
    local context = Panels.noteContext(VN, require("repouso_handtext").split(VN.readEnd(sc.dir, rel)), wide and 1 or 3)
    if draft then context = Panels.draftNotice(at) .. (wide and "" or "\n\n" .. context) end
    local edited, watch = Draft.watch(function() return dialog end, key, "", function() return plugin._suspended end)
    local function save(again)
        local v = dialog:getInputText() or ""
        local ok, err = true, nil
        if v:match("%S") then ok, err = VN.append(sc.dir, rel, v) end
        if ok then pcall(require("repouso_handtext").learn, plugin, sc, rel) end
        -- 7.24: not saved: the box stays open, with the automatic draft still on
        if not ok then failed(T("Não deu para gravar a anotação: ") .. tostring(err)); return end
        watch.stop()
        Draft.clear(key)
        closeDialog(dialog, not again and back or nil)
        if v:match("%S") then
            toast(T("Anotado"))
            changed(plugin)
        end
        -- 7.1: "Salvar e nova": opens another blank entry right away
        if again then Panels.noteAppend(plugin, rel, back) end
    end
    -- 6.6.2: the whole screen, like that of Edit, with the end of the note on top
    dialog = InputDialog:new{
        title = string.format(T("Anotar em %s"), VN.shown(VN.title(rel))),
        description = context,
        input = draft or "",
        input_hint = T("o que você quer guardar"),
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        edited_callback = edited,
        buttons = Popup.tall{
            Draft.toolbarRow(function() return dialog end),
            {
                { text = T("Fechar"), id = "close", callback = function()
                    Panels.draftClose(dialog, watch, key, "", function() closeDialog(dialog, back) end)
                end },
                { text = T("Salvar e nova"), callback = function() save(true) end },
                { text = T("Salvar"), is_enter_default = true, callback = function() save(false) end },
            },
        },
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog, watch
end

--- 7.1: "Rascunho de 14:32 recuperado".
function Panels.draftNotice(at)
    return string.format(T("Rascunho de %s recuperado (não salvo ainda)."), os.date("%H:%M", at or os.time()))
end

--- 7.1: on closing without saving: the text is kept as a draft (or the draft goes,
--- if you returned to the earlier text). `close` closes the box; if the draft
--- could not be saved (card full), asks first (7.24).
function Panels.draftClose(dialog, watch, key, base, close)
    local Draft = require("repouso_notedraft")
    pcall(watch.flush)
    local ok, v = pcall(dialog.getInputText, dialog)
    if ok and type(v) == "string" and v ~= base and v:match("%S") then
        if Draft.load(key) ~= v then
            return Popup.confirm({
                text = T("Não deu para guardar o rascunho. Descartar o que você digitou?"),
                ok_text = T("Descartar"),
                cancel_text = T("Cancelar"),
                ok_callback = Safe.later("fechar sem rascunho", function() watch.stop(); close() end),
            })
        end
        toast(T("Rascunho guardado: volta quando abrir de novo"))
    else
        Draft.clear(key)
    end
    watch.stop()
    close()
end

--- 7.24: "Rename": the title in a text box. `back`: the note again, if
--- nothing changed; `done(to)`: the note with the new name.
function Panels.noteRename(plugin, rel, back, done)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc then return end
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = T("Renomear a nota"),
        input = VN.title(rel),
        input_hint = T("título da nota"),
        buttons = Popup.tall{{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog, back) end },
            { text = T("Renomear"), is_enter_default = true, callback = function()
                local Rename, wait = require("repouso_noterename"), nil
                if Rename.slow(plugin, sc) and Rename.target(sc.dir, rel, dialog:getInputText()) then
                    wait = require("ui/widget/infomessage"):new{ text = T("Atualizando as ligações…") }
                    UIManager:show(wait)
                    UIManager:forceRePaint()
                end
                local ok, to, n, left = pcall(Rename.run, plugin, sc, rel, dialog:getInputText())
                if wait then UIManager:close(wait) end
                if ok and not to and (n == "same" or n == "empty") then closeDialog(dialog, back); return end
                if not ok or not to then
                    failed(ok and n == "taken" and T("Já existe uma nota com esse nome.")
                        or T("Não deu para renomear a nota."))
                    return -- the box stays open: what was typed is not lost
                end
                closeDialog(dialog)
                local msg = T("Nota renomeada")
                if n > 0 then
                    msg = msg .. " · " .. (n == 1 and T("ligação trocada em 1 nota")
                        or string.format(T("ligações trocadas em %d notas"), n))
                end
                if left > 0 then failed(msg .. ".\n" .. T("Pode ter ficado ligação com o nome antigo.")) else toast(msg) end
                changed(plugin)
                pcall(Panels.vaultIndexRefresh, plugin, sc)
                done(to)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog
end

--- 7.0.4: "Delete": asks first; the note leaves the Kindle and, with a server,
--- leaves it at the next sync (if it did not change there meanwhile).
--- `back`: reopens the note if you give up; `after` (7.2): after deleting.
function Panels.noteDelete(plugin, rel, back, after)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    -- 7.3: with a single note synced, the other notes in the folder do not go to the
    -- server: the deletion stays only on the Kindle (it used to promise the server)
    local remote = sc.cloud and (not sc.note or sc.note == rel)
    local msg = string.format(T("Excluir a nota \"%s\"?"), VN.shown(VN.title(rel))) .. "\n\n"
        .. (remote and T("Ela sai do Kindle agora e do servidor na próxima sincronização. Se ela mudar no Obsidian "
            .. "antes disso, a versão de lá volta.")
            or T("Ela sai do Kindle."))
    if sc.note == rel then
        msg = msg .. "\n" .. T("É a nota das anotações: a próxima anotação cria outra, vazia.")
    end
    local okh, sheets = pcall(require("repouso_handtext").sheets, plugin, sc, rel)
    if okh and #sheets > 0 then
        msg = msg .. "\n" .. T("As páginas à mão dela continuam na lista, como \"Nota à mão\".")
    end
    Popup.confirm({
        text = msg,
        ok_text = T("Excluir"),
        cancel_text = T("Cancelar"),
        -- 7.3: the work runs after the box closes (KOReader calls the
        -- ok_callback with the box still on screen)
        ok_callback = Safe.later("excluir nota", function()
            pcall(Popup.markClosed, "confirmação")
            local ok, err = VN.remove(sc.dir, rel, remote and plugin:vaultDeletesPath() or nil,
                remote and plugin.vaultRenamesPath and plugin:vaultRenamesPath() or nil)
            if not ok then failed(T("Não deu para excluir a nota: ") .. tostring(err)); return end
            Panels.forgetNote(plugin, rel)
            toast(T("Nota excluída"))
            changed(plugin)
            -- 7.2: opened from the vault or search: goes back there
            if after then pcall(after) end
        end),
        cancel_callback = function()
            pcall(Popup.markClosed, "confirmação")
            if back then pcall(back) end
        end,
    })
end

--- "Edit": the whole note on the keyboard (small notes only).
function Panels.noteEdit(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    if not VN.editable(sc.dir, rel) then
        failed(T("Esta nota é grande demais para editar no Kindle. Use Anotar para acrescentar no fim."))
        if back then back() end
        return
    end
    -- 7.26: the handwritten sheets at the end stay out of the box: no accidental erasing; text grows above them
    local HT = require("repouso_handtext")
    local raw = VN.read(sc.dir, rel) or ""
    local current, sheets = HT.split(raw)
    if sheets ~= "" then current = current:gsub("%s+$", "") .. (current:match("%S") and "\n" or "") end
    local lfs = require("libs/libkoreader-lfs")
    local InputDialog = require("ui/widget/inputdialog")
    local Draft = require("repouso_notedraft")
    local dialog
    -- 7.1: automatic draft (comes back if the window closed without saving)
    local key = Draft.key("edit", rel)
    local draft, at, mark = Draft.load(key)
    if draft == current or draft == raw then
        Draft.clear(key)
        draft = nil
    end
    -- 7.24: the mark of the text the edit started from (in an older draft, without it: by time)
    local base = Draft.mark(raw)
    if draft and not mark and (lfs.attributes(sc.dir .. "/" .. rel, "modification") or 0) > at then mark = "0" end
    mark = draft and mark or base
    local edited, watch = Draft.watch(
        function() return dialog end,
        key,
        current,
        function() return plugin._suspended end,
        mark
    )
    local row = {
        { text = T("Fechar"), id = "close", callback = function()
            Panels.draftClose(dialog, watch, key, current, function() closeDialog(dialog, back) end)
        end },
        -- 7.0.4: delete the note from here too (7.3: a long press on the text opens this screen)
        -- 7.24: the box only closes when the note goes: Cancel returns to what was written
        { text = T("Excluir"), callback = function()
            Panels.noteDelete(plugin, rel, nil, function()
                watch.stop()
                Draft.clear(key)
                closeDialog(dialog)
            end)
        end },
    }
    if draft then
        row[#row + 1] = { text = T("Descartar"), callback = function()
            Popup.confirm({
                text = T("Descartar o rascunho e voltar ao texto salvo?"),
                ok_text = T("Descartar"),
                cancel_text = T("Cancelar"),
                ok_callback = Safe.later("descartar rascunho", function()
                    watch.stop()
                    Draft.clear(key)
                    closeDialog(dialog)
                    Panels.noteEdit(plugin, rel, back)
                end),
            })
        end }
    end
    row[#row + 1] = { text = T("Salvar"), callback = function()
        local v = dialog:getInputText() or ""
        -- 7.24: has the note changed since then (sync, for example)? Both are kept
        local now, to, full = VN.read(sc.dir, rel), rel, HT.join(v, sheets)
        if full == now then v = current end
        if v == current then watch.stop(); Draft.clear(key); closeDialog(dialog, back); return end
        if now and Draft.mark(now) ~= mark then
            to = require("repouso_vault").conflictName(rel, function(n)
                return lfs.attributes(sc.dir .. "/" .. n, "mode")
            end)
        end
        local ok, err = VN.save(sc.dir, to, full)
        if not ok then failed(T("Não deu para gravar a nota: ") .. tostring(err)); return end
        watch.stop()
        Draft.clear(key)
        pcall(HT.learn, plugin, sc, to)
        current = nil
        closeDialog(dialog, back)
        if to == rel then toast(T("Nota salva")) else
            failed(string.format(
                T("A nota mudou enquanto você escrevia. As duas ficaram: a sua é \"%s\"."), VN.title(to)))
        end
        changed(plugin)
    end }
    dialog = InputDialog:new{
        title = VN.shown(VN.title(rel)),
        description = draft and (Panels.draftNotice(at) .. " " .. T("Descartar volta ao texto salvo.")
            .. (mark ~= base and " " .. T("A nota mudou depois dele: Salvar guarda as duas.") or "")) or nil,
        input = draft or current,
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        edited_callback = edited,
        buttons = Popup.tall{ Draft.toolbarRow(function() return dialog end), row },
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog, watch
end

end
