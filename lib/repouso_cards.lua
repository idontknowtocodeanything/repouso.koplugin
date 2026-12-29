--[[--
7.12: the common drawing of Repouso cards in Bookshelf
(https://github.com/AndyHazz/bookshelf.koplugin, micromodules/README.md).

A card may land in a cell of any size: a narrow column between
covers, a one-line band in the top panel, the whole screen. The cell decides
how much to show (ctx.width × ctx.height); Bookshelf decides the font
size (ctx.scale: it draws several times until it finds what fits).

  minimum  a number (or the time) and a word
  line     everything on one line, from the most to the least important
  list     as many rows as fit; what is left out becomes "+3". Room to spare: the
           detail of each item, then long texts on more than one line
  wide     the highlight value on the left and the lists on the right

How many items fit is counted at 100% size (or smaller): when the font grows,
Bookshelf loses no items. And if, larger, any text would be cut, the card
says it did not fit (see `over`), and stays at the previous size.

Only the drawing; the data of each card: repouso_cards_data.lua.
]]
local Cards = {}

local Touch = require("repouso_cards_touch")
Cards.MIN = 12 -- the smallest font (on a 167 ppi Kindle, 1.8 mm)

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and type(I18n) == "table" and I18n.T then return I18n.T(s) end
    return s
end
Cards.T = T

--- The Repouso instance (nil: off).
function Cards.plugin(dir)
    local okk, Kit = pcall(require, "lib/bookshelf_module_kit")
    if okk and Kit and Kit.plugin then
        local ok, p = pcall(Kit.plugin, dir)
        if ok and p then return p end
    end
    -- old Bookshelf (without Kit.plugin): the Repouso instance in the reader or library
    local ok, inst = pcall(function()
        local FM = package.loaded["apps/filemanager/filemanager"]
        local RUI = package.loaded["apps/reader/readerui"]
        local ui = (RUI and RUI.instance) or (FM and FM.instance)
        return ui and ui.repouso
    end)
    return ok and inst or nil
end

--- A setting of this card (each placed card has its own).
function Cards.opt(ctx, key, default)
    local ok, v = pcall(function() return ctx.config and ctx.config:get(key) end)
    if ok and v ~= nil then return v end
    return default
end

--- 7.25: a setting that merged others (`f.old`, the former keys): the new one wins;
--- without it, the former ones, until the first tap. "some" = only one part on.
function Cards.value(ctx, f)
    if not f.old then return Cards.opt(ctx, f.key, f.default) end
    local v, on = Cards.opt(ctx, f.key), 0
    if v ~= nil then return v end
    for _, k in ipairs(f.old) do if Cards.opt(ctx, k, f.default) then on = on + 1 end end
    return on == #f.old or (on > 0 and "some")
end
--- One of the parts of such a setting.
function Cards.part(ctx, f, old)
    local v = Cards.opt(ctx, f.key)
    if v == nil then v = Cards.opt(ctx, old, f.default) end
    return v
end

-- ---------------------------------------------------------------- measures
--- The tools of a drawing: fonts, measures and the card colours.
function Cards.env(ctx)
    local Kit = require("lib/bookshelf_module_kit")
    local W = {
        Text = require("ui/widget/textwidget"), VG = require("ui/widget/verticalgroup"),
        HG = require("ui/widget/horizontalgroup"), HS = require("ui/widget/horizontalspan"),
        VS = require("ui/widget/verticalspan"), Left = require("ui/widget/container/leftcontainer"),
        Center = require("ui/widget/container/centercontainer"), Geom = require("ui/geometry"),
    }
    local card = ctx.card or {}
    local E = { W = W, Kit = Kit, ctx = ctx, w = math.max(1, ctx.width or 1), s = ctx.scale or 100,
        ink = card.ink or Kit.COLOR_PRIMARY, muted = card.muted or Kit.COLOR_MUTED, cuts = 0, spread = ctx.spread }
    -- the cell height; without it (Start menu), the cap, if any
    E.h = ctx.height or ctx.max_height
    E.free_h = ctx.height == nil
    -- the size at which what fits is counted: growing the font removes no item
    E.ref = ctx.base or E.s
    local heights = {}
    local function scaleFor(size, s) return math.max(s, math.ceil(Cards.MIN * 100 / size)) end

    local function make(text, size, s, bold, color, max_w)
        -- Kit.face returns the font and, if there is no bold version, synthetic bold
        local face, fake = Kit.face(size, scaleFor(size, s), bold and { bold = true } or nil)
        return W.Text:new{ text = text, face = face, bold = fake or nil, fgcolor = color, max_width = max_w }
    end
    -- 7.33: shared by all the drawings of one Cards.fill
    local known = ctx.measures or {}
    --- The width and height of a text at size `s`.
    function E.measure(text, size, bold, s)
        local k = (bold and "b" or "") .. size .. "/" .. (s or E.s) .. "/" .. tostring(text)
        local m = known[k]
        if not m then
            local w = make(text, size, s or E.s, bold)
            local sz = w:getSize()
            m = { sz.w, sz.h }
            known[k] = m
            w:free()
        end
        return m[1], m[2]
    end
    --- The height of one line (cached: it is asked for many times).
    function E.lineH(size, bold, s)
        s = s or E.s
        local k = size .. (bold and "b" or "") .. s
        if not heights[k] then local _, h = E.measure("Ág0", size, bold, s); heights[k] = h end
        return heights[k]
    end
    --- A text on one line, with an ellipsis if it exceeds `max_w`; `E.cuts` counts the
    --- cut ones and, in thousandths, the letters lost (the font only grows if neither rises).
    function E.text(text, size, color, bold, max_w)
        max_w = math.max(1, math.floor(max_w or E.w))
        text = tostring(text or "")
        local tw = E.measure(text, size, bold)
        if tw > max_w then E.cuts = E.cuts + 1 + math.floor((1 - max_w / tw) * #text) / 1000 end
        return make(text, size, E.s, bold, color or E.ink, max_w)
    end
    --- Splits a text into up to `lines` lines of `max_w` (the last may exceed it).
    function E.split(text, size, bold, max_w, lines, sc)
        text = tostring(text or "")
        local out = {}
        while lines > 1 do
            local tw = E.measure(text, size, bold, sc)
            if tw <= max_w then break end
            -- a cut by estimate, at the space before it; shortens until it fits
            local cut = math.max(1, math.floor(#text * max_w / tw))
            local head
            repeat
                local at
                for i = math.min(cut, #text), 1, -1 do if text:sub(i, i) == " " then at = i; break end end
                head = at and text:sub(1, at - 1) or nil
                cut = at and at - 1 or 0
            until not head or E.measure(head, size, bold, sc) <= max_w
            -- and stretches while the next word fits
            while true do
                local at = text:find(" ", head and #head + 2 or 1, true)
                local more = at and text:sub(1, at - 1)
                if not more or E.measure(more, size, bold, sc) > max_w then break end
                head = more
            end
            if not head or head == "" then break end
            out[#out + 1] = head
            text = text:sub(#head + 2)
            lines = lines - 1
        end
        out[#out + 1] = text
        return out
    end
    --- The same, already as widgets.
    function E.wrap(text, size, color, bold, max_w, lines)
        local out = E.split(text, size, bold, max_w, lines)
        for i, l in ipairs(out) do out[i] = E.text(l, size, color, bold, max_w) end
        return out
    end
    function E.sc(n) return math.max(1, math.floor(n * E.s / 100 + 0.5)) end
    function E.gap(n, s) return math.max(1, math.floor(n * (s or E.s) / 100 + 0.5)) end
    --- A Repouso icon in the card's text colour.
    function E.icon(name, size)
        local ok, w = pcall(function()
            local dir = require("repouso_view").PLUGIN_DIR
            return require("ui/widget/iconwidget"):new{
                file = dir .. "/icons/" .. name .. ".svg",
                width = size,
                height = size,
                alpha = true,
            }
        end)
        if not ok or not w then return nil end
        return Kit.tintIcon and Kit.tintIcon(w, E.ink) or w
    end
    -- how many digits fit in the width, and how many lines in the height
    local cw = math.max(1, E.measure("0000000000", 14, false, E.ref) / 10)
    E.cw, E.cols = cw, E.w / cw
    E.rows = E.h and E.h / E.lineH(14, false, E.ref) or 99
    if E.cols < 12 then E.level = "min"
    elseif E.rows < 2.4 then E.level = E.cols < 14 and "min" or "line"
    else E.level = "list" end
    E.narrow = E.cols < 24
    E.wide = E.level == "list" and E.cols >= 32 and E.w >= (E.h or E.w) * 1.6 and not E.free_h
    return E
end

--- The finished card. With the cell height, it fills it completely: lists from
--- the top, the minimum and the line in the middle.
function Cards.done(E, widget)
    local sz = widget:getSize()
    if E.free_h and E.level == "min" and sz.w < E.w then
        return E.W.Center:new{ dimen = E.W.Geom:new{ w = E.w, h = sz.h }, widget }
    end
    if not E.spread or E.free_h or sz.h > E.h or sz.w > E.w then
        if E.level == "list" and sz.w < E.w then
            return E.W.Left:new{ dimen = E.W.Geom:new{ w = E.w, h = sz.h }, widget }
        end
        return widget
    end
    if E.level ~= "list" then return E.W.Center:new{ dimen = E.W.Geom:new{ w = E.w, h = E.h }, widget } end
    return E.W.VG:new{
        align = "left",
        E.W.Left:new{ dimen = E.W.Geom:new{ w = E.w, h = sz.h }, widget },
        E.W.VS:new{ width = E.h - sz.h },
    }
end

-- ---------------------------------------------------------------- levels
--- line: the parts, from the most to the least important, with a dot between them.
local function strip(E, m)
    local size = 14
    while size > 12 and E.h and E.lineH(size, false, E.ref) > E.h do size = size - 1 end
    local parts, hidden = {}, m.more or 0
    for _, p in ipairs(m.line or {}) do parts[#parts + 1] = p end
    if #parts == 0 then parts[1] = m.empty or m.kicker or "" end
    local SEP = "  ·  "
    -- whatever fits whole goes in; the next one, cut, if a readable piece is left
    local function tail(n) return n > 0 and SEP .. "+" .. n or "" end
    local function wide(t) return (E.measure(t, size, false, E.ref)) end
    local text = parts[1]
    for i = 2, #parts do
        local item = i > (m.fixed or 0) -- 7.33.1: the date and the temperature are not counted
        local after = hidden + #parts - (item and i or m.fixed)
        local spare = E.w - wide(text .. SEP .. tail(after))
        if wide(parts[i]) > spare then
            if spare < wide("0000000000") then hidden = after + (item and 1 or 0); break end
            text = text .. SEP .. parts[i]; hidden = after
            break
        end
        text = text .. SEP .. parts[i]
    end
    local t = tail(hidden)
    if t == "" then return E.text(text, size, E.ink) end
    local w = E.text(t, size, E.ink)
    return E.W.HG:new{ align = "center", E.text(text, size, E.ink, false, E.w - w:getSize().w), w }
end

local function rowH(E, s) return E.lineH(14, false, s) + E.gap(4, s) end
local function labelH(E, s) return E.lineH(12, true, s) + E.gap(2, s) end

--- How many items of each section go in `h` (counted at the reference
--- size) and how many lines each text gets (at the drawing size).
--- `width(sec, s, r)`: the width of a row's text. 7.33: in a `narrow` column a title
--- gets a second line before another item goes in; a section with `tell` and no room
--- for any row shows its title and count (out.tell). 7.33.1: after a day (sec.day) that did
--- not fit, no other one goes in: those left out are told after the card's title.
local function plan(E, secs, h, h_ref, cap, width, narrow)
    local out = { n = {}, lines = {}, tell = {} }
    if not h then
        for i, sec in ipairs(secs) do out.n[i] = math.min(#sec.rows, cap or 3) end
        out.all = 2
        return out
    end
    local MAXL = narrow and 4 or 3
    local function needs(i, r, s) return #E.split(r.text, 14, false, width(secs[i], s, r), MAXL, s) end
    -- one item row, with the time above and the detail below, where applicable
    local function base(i, r, s)
        return math.max(E.free_h and r.tap and Touch.least() or 0, rowH(E, s)
            + (secs[i].stack and r.lead and E.lineH(12, false, s) or 0)
            + (secs[i].below and r.note and E.lineH(12, false, s) or 0))
    end
    local function headH(i, s) return secs[i].label and (labelH(E, s) + (i > 1 and E.gap(narrow and 6 or 8, s) or 0)) or 0 end
    local function tellH(s) return E.lineH(12, true, s) + E.gap(4, s) end -- never more than a row
    -- in a section of long texts (news), fewer items and more of them whole
    local ref, lr = E.ref, E.lineH(14, false, E.ref)
    local function cost(i, k)
        local r = secs[i].rows[k]
        local more = (secs[i].wrap or narrow) and needs(i, r, ref) - 1 or 0
        return base(i, r, ref) + (secs[i].wrap and more or math.min(more, 1)) * lr
    end
    local left, open, later = h_ref + E.gap(4, ref), {}, 0
    for _, sec in ipairs(secs) do if sec.tell and #sec.rows > 0 then later = later + tellH(ref) end end
    local full
    for i, sec in ipairs(secs) do
        if sec.tell and #sec.rows > 0 then later = later - tellH(ref) end
        out.n[i] = 0
        if #sec.rows > 0 and not full then
            -- not even one whole item: without the detail
            if sec.below and left < headH(i, ref) + base(i, sec.rows[1], ref) then sec.below = false end
            -- 7.24: low cell: without the label, first only (those below would fall under another's label)
            if #open == 0 and left < headH(i, ref) + base(i, sec.rows[1], ref) then sec.label = nil end
            local one = base(i, sec.rows[1], ref)
            local whole = sec.tell and #open > 0 and cost(i, 1) or one -- the count rather than a cut title
            if left >= headH(i, ref) + whole then
                left = left - headH(i, ref)
                left = left - math.max(one, math.min(cost(i, 1), left - later))
                out.n[i] = 1
                open[#open + 1] = i
            elseif sec.tell and #open > 0 and left >= tellH(ref) then
                out.tell[i], left = true, left - tellH(ref)
            else full = sec.day end
        end
    end
    -- one item at a time for each section: none takes another's place
    local grew = true
    while grew do
        grew = false
        for _, i in ipairs(open) do
            if out.n[i] < math.min(#secs[i].rows, cap or 99) then
                local c = cost(i, out.n[i] + 1)
                if left >= c then out.n[i], left, grew = out.n[i] + 1, left - c, true end
            end
        end
    end
    -- what is left over, for the texts that do not fit on one line
    local s, lh = E.s, E.lineH(14)
    left = h + E.gap(4)
    for i, sec in ipairs(secs) do
        if out.n[i] > 0 then left = left - headH(i, s) elseif out.tell[i] then left = left - tellH(s) end
        for k = 1, out.n[i] do left = left - base(i, sec.rows[k], s) end
    end
    for _, most in ipairs({ 2, MAXL }) do -- the second line of each before the third of any
        for i, sec in ipairs(secs) do
            for k = 1, out.n[i] do
                local r = sec.rows[k]
                local has = out.lines[r] or 1
                local want = left >= lh and math.min(needs(i, r, s), sec.wrap and MAXL or most) - has or 0
                local more = math.max(0, math.min(want, math.floor(left / lh)))
                out.lines[r] = has + more
                left = left - more * lh
            end
        end
    end
    return out
end

--- A list row: what comes before (time, number), the text and the detail
--- (below, or on the right, `note_w` wide; with sec.near, right after the texts).
local function row(E, sec, r, w, lead_w, note_w, lines)
    local W = E.W
    local g = W.VG:new{ align = "left" }
    local tx = 0
    if sec.stack then
        if r.lead then g[1] = E.text(r.lead, 12, E.muted, false, w) end
    elseif lead_w > 0 then tx = lead_w + E.sc(8) end
    local tw = math.max(10, w - tx - (note_w > 0 and note_w + E.sc(8) or 0))
    if sec.near and note_w > 0 then tw = math.min(tw, sec.near) end
    local color = r.late and E.ink or E.muted -- 7.33: overdue stands out, as on the panel
    for _, l in ipairs(E.wrap(r.text, 14, E.ink, false, tw, lines)) do g[#g + 1] = l end
    if sec.below and r.note then
        local note = r.date and E.measure(r.due, 12, r.late) > tw and r.date or r.note
        g[#g + 1] = E.text(note, 12, color, r.late, tw)
    end
    if tx == 0 and note_w == 0 then return g end
    local out = W.HG:new{ align = "top" }
    if tx > 0 then
        out[1] = W.Left:new{ dimen = W.Geom:new{ w = lead_w, h = E.lineH(14) },
            r.lead and E.text(r.lead, 13, E.muted, r.strong, lead_w) or W.HS:new{ width = 1 } }
        out[2] = W.HS:new{ width = E.sc(8) }
    end
    if note_w > 0 then
        out[#out + 1] = W.Left:new{ dimen = W.Geom:new{ w = tw, h = g:getSize().h }, g }
        out[#out + 1] = W.HS:new{ width = E.sc(8) }
        local t = r.note and E.text(r.note, 12, color, r.late, note_w)
        local nw = t and t:getSize().w or 0
        out[#out + 1] = W.HS:new{ width = math.max(0, note_w - nw) }
        if t then out[#out + 1] = W.Left:new{ dimen = W.Geom:new{ w = nw, h = E.lineH(14) }, t } end
    else out[#out + 1] = g end
    return out
end

--- The sections in a column of width `w`, within `h` (`h_ref`: the height at
--- the reference size). Leftover height goes between the items.
local function sections(E, secs, w, h, cap, h_ref)
    local W = E.W
    h_ref = h_ref or h
    local narrow = w / E.cw < 24
    -- the time column: the widest of those shown; if it takes too much of the
    -- width, the time goes above the text
    local function noteW(r, s) return r.note and E.measure(r.note, 12, r.late, s) + 1 or 0 end
    local function widest(sec, n, s, key)
        local lw = 0
        for k = 1, math.min(n, #sec.rows) do
            local r = sec.rows[k]
            if key == "note" then lw = math.max(lw, noteW(r, s))
            elseif r[key] then lw = math.max(lw, E.measure(r[key], key == "text" and 14 or 13, r.strong and key == "lead", s) + 1) end
        end
        return lw
    end
    -- 7.33: the days of the Agenda (sec.align) share the time column
    local function leadW(sec, n, s)
        local lw = 0
        for i, x in ipairs(secs) do
            if x == sec or (sec.align and x.align) then lw = math.max(lw, widest(x, type(n) == "table" and n[i] or n, s, "lead")) end
        end
        return lw
    end
    local guess = h_ref and math.max(1, math.floor(h_ref / rowH(E, E.ref))) or cap or 3
    for _, sec in ipairs(secs) do
        local lw = leadW(sec, guess, E.ref)
        sec.stack = lw > w * 0.4
        local nw = widest(sec, guess, E.ref, "note")
        -- short detail (a date): on the right; long, from a long text, or if
        -- a word would be cut: below
        sec.below = nw > 0 and (sec.wrap or sec.stack or E.cols < 20 or nw > w * 0.3)
        if nw > 0 and not sec.below then
            for k = 1, math.min(guess, #sec.rows) do
                local room = w - noteW(sec.rows[k], E.ref) - (lw > 0 and lw + E.gap(8, E.ref) or 0) - E.gap(8, E.ref)
                for word in tostring(sec.rows[k].text or ""):gmatch("%S+") do
                    if E.measure(word, 14, false, E.ref) > room then sec.below = true end
                end
            end
        end
        sec.side = nw > 0 and not sec.below
    end
    local memo = {}
    local p = plan(E, secs, h, h_ref, cap, function(sec, s, r)
        local k = memo[sec] or {}; memo[sec] = k
        k[s] = k[s] or (sec.stack and 0 or leadW(sec, guess, s))
        -- each row gives way only to its own detail
        local lw, nw = k[s], sec.side and noteW(r, s) or 0
        return math.max(10, w - (lw > 0 and lw + E.gap(8, s) or 0) - (nw > 0 and nw + E.gap(8, s) or 0))
    end, narrow)
    -- 7.33.1: `told`: what the "+n" already say; `rest`: the day that did not fit, for the title
    local shown, gaps, told, rest = 0, 0, 0, nil
    local function title(sec, more)
        local mw = more > 0 and E.measure("+" .. more, 12) + E.sc(8) or 0
        local l = E.text(sec.label, 12, E.muted, true, w - mw)
        if more <= 0 then return l end
        return W.HG:new{ align = "center", l, W.HS:new{ width = E.sc(8) }, E.text("+" .. more, 12, E.muted) }
    end
    local function compose(extra)
        local g = W.VG:new{ align = "left" }
        shown, gaps, told, rest = 0, 0, 0, nil
        for i, sec in ipairs(secs) do
            local n = p.n[i] or 0
            local more = (sec.total or #sec.rows) - n
            shown = shown + n
            if n > 0 then
                if sec.label then
                    told = told + more
                    if #g > 0 then g[#g + 1] = W.VS:new{ width = E.sc(narrow and 6 or 8) + extra }; gaps = gaps + 1 end
                    g[#g + 1] = Touch.mark(title(sec, more), sec.tap, w, "title")
                    g[#g + 1] = W.VS:new{ width = E.sc(2) }
                end
                local lead_w = sec.stack and 0 or leadW(sec, p.n, E.s)
                sec.near = sec.near and widest(sec, n, E.s, "text") + E.sc(8)
                for k = 1, n do
                    local note_w = sec.side and noteW(sec.rows[k], E.s) or 0
                    if k > 1 then g[#g + 1] = W.VS:new{ width = E.sc(4) + extra }; gaps = gaps + 1 end
                    local r = row(E, sec, sec.rows[k], w, lead_w, note_w, p.lines[sec.rows[k]] or p.all or 1)
                    -- 7.33.1: the start menu has the height: every row that opens something is as tall as a finger
                    local pad = E.free_h and sec.rows[k].tap and Touch.least() - E.sc(4) - r:getSize().h or 0
                    if pad > 0 then
                        local top = math.floor(pad / 2)
                        r = W.VG:new{ align = "left", W.VS:new{ width = top }, r, W.VS:new{ width = pad - top } }
                    end
                    g[#g + 1] = Touch.mark(r, sec.rows[k].tap, w, "row")
                end
            elseif p.tell and p.tell[i] then
                g[#g + 1] = W.VS:new{ width = E.sc(4) + extra }; gaps = gaps + 1
                told = told + more
                g[#g + 1] = Touch.mark(title(sec, more), sec.tap, w, "title")
            elseif sec.day and secs[1].label then
                rest = i == #secs and sec.label or T("DEPOIS") -- "DOM 13 +1"; several days: "DEPOIS +4"
                break
            end
        end
        return g
    end
    local g = compose(0)
    if E.spread and h and gaps > 0 then
        local extra = math.floor((h - g:getSize().h) / gaps)
        if extra > 0 then
            local cuts = E.cuts
            if g.free then g:free() end
            g = compose(math.min(extra, math.floor(E.lineH(14) * 1.6)))
            E.cuts = cuts
        end
    end
    return g, shown, told, rest
end

--- The highlight block: title in grey, the large value and the complement.
--- `more`: what the card does not show, after the title; `rest`: the day it belongs to.
local function headOf(E, m, w, more, rest)
    local W = E.W
    if m.tight then return require("repouso_cards_text").tight(E, m, w) end
    local g = W.VG:new{ align = "left" }
    if m.two then -- 7.33: a long name on two lines
        for _, l in ipairs(E.wrap(m.kicker, 13, E.muted, true, w, 2)) do g[#g + 1] = l end
    elseif m.kicker then
        -- several forms of the title ("quarta-feira, 23 de dezembro", "23 de
        -- dezembro"...): the first that fits whole
        local title, count = m.kicker, more and more > 0 and "+" .. more
        if count and rest and E.measure(title, 13, true, E.ref) + E.gap(8, E.ref) + E.measure(rest .. " " .. count, 13, false, E.ref) <= w then
            count = rest .. " " .. count
        end
        local room = w - (count and E.measure(count, 13, false, E.ref) + E.gap(8, E.ref) or 0)
        for _, t in ipairs(m.kickers or {}) do title = t; if E.measure(t, 13, true, E.ref) <= room then break end end
        local mw = count and E.measure(count, 13) + E.sc(8) or 0
        local k = E.text(title, 13, E.muted, true, w - mw)
        g[1] = mw > 0
                and W.HG:new{ align = "center", k, W.HS:new{ width = E.sc(8) }, E.text(count, 13, E.muted) }
            or k
    end
    if m.value then
        local v = E.text(m.value, 26, E.ink, true, w)
        local ic = m.icon and E.icon(m.icon, E.lineH(26, true))
        g[#g + 1] = ic and W.HG:new{ align = "center", ic, W.HS:new{ width = E.sc(8) }, v } or v
        if m.value_tap then Touch.mark(g[#g], m.value_tap, w, "area") end
        local sub = m.sub
        if m.compact then
            g[#g] = require("repouso_cards_text").beside(E, m, g[#g], w)
            if m.value_tap then Touch.mark(g[#g], m.value_tap, w, "area") end
            return g
        end
        if sub and m.sub_short and E.measure(sub, 13, false, E.ref) > w then sub = m.sub_short end
        if sub and sub ~= "" then
            g[#g + 1] = E.text(sub, 13, E.muted, false, w)
            if m.value_tap then Touch.mark(g[#g], m.value_tap, w, "area") end
        end
    end
    return g
end

--- The height of the highlight block at a font size.
local function headH(E, m, s)
    if m.tight then return math.max(E.lineH(26, true, s), E.lineH(13, true, s) + E.lineH(13, false, s)) end
    return (m.kicker and E.lineH(13, true, s) * (m.two and 2 or 1) or 0)
        + (m.value and E.lineH(26, true, s) + (m.sub and m.sub ~= "" and not m.compact and E.lineH(13, false, s) or 0) or 0)
end

--- 7.26: the largest size (up to double) at which the block fits the height and, with `w`,
--- the value fits the width.
local function headScale(E, m, h, w)
    local best = E.s
    for k = 1, 14 do
        local s = math.floor(E.s * 1.05 ^ k + 0.5)
        local vw = w and E.measure(m.value, 26, true, s) + (m.icon and E.lineH(26, true, s) + E.sc(8) or 0) or 0
        if headH(E, m, s) > h or vw > (w or 0) then break end
        best = s
    end
    return best
end

--- 7.33.1: with letters larger than what fits, Bookshelf draws a last time and cuts the rest
--- (ctx.clamp). The complement is never what it cuts: it goes beside the value if it fits there,
--- or out (a few px over are only the space under the letters). Returns the size of the block.
local function settle(E, m, w, h)
    local slack = math.floor(E.lineH(13, false, E.ref) * 0.2)
    if not (m.value and h and E.ctx.clamp) or headH(E, m, E.ref) <= h + slack then return E.s end
    if m.sub and not m.compact then
        local short = m.sub_short or m.sub
        m.compact = require("repouso_cards_text").subFits(E, m, E.ref, w, short) or nil
        m.sub = m.compact and short or nil
    end
    local s = E.s
    while s > 20 and headH(E, m, s) > h do s = s - 5 end
    return s
end

--- The highlight in a column of its own: in the largest font that fits, from the top, like the
--- list beside it (in the middle, next to a drawing that takes the whole height).
local function headColumn(E, m, w, h, more)
    local s0, cuts0 = E.s, E.cuts
    E.s = settle(E, m, w, h)
    local best = headOf(E, m, w, more)
    local cuts, s = E.cuts, headScale(E, m, h, w)
    while s > s0 do
        E.s, E.cuts = s, cuts0
        local g = headOf(E, m, w, more)
        local sz = g:getSize()
        if sz.h <= h and sz.w <= w and E.cuts <= cuts then best:free(); best = g; break end
        g:free()
        s = math.min(s - 1, math.floor(s / 1.05 + 0.5))
    end
    E.s, E.cuts = s0, cuts
    return E.W.Left:new{ dimen = E.W.Geom:new{ w = w, h = m.extra and E.spread and h or best:getSize().h }, best }
end

--- The highlight on one line: the title on the left, the value on the right.
local function headLine(E, m)
    local W = E.W
    local v = W.HG:new{ align = "center" }
    local ic = m.icon and E.icon(m.icon, E.lineH(18, true))
    if ic then v[1] = ic; v[2] = W.HS:new{ width = E.sc(6) } end
    v[#v + 1] = E.text(m.value, 18, E.ink, true)
    if m.sub and m.sub ~= "" then
        v[#v + 1] = W.HS:new{ width = E.sc(8) }
        v[#v + 1] = E.text(m.sub, 13, E.muted, false, E.w * 0.35)
    end
    local vw = v:getSize().w
    if m.value_tap then Touch.mark(v, m.value_tap, vw, "area") end
    local room, title = E.w - vw - E.sc(12), m.kicker
    for _, t in ipairs(m.kickers or {}) do title = t; if E.measure(t, 13, true) <= room then break end end
    local k = E.text(title, 13, E.muted, true, room)
    return W.HG:new{ align = "center", k, W.HS:new{ width = math.max(0, E.w - vw - k:getSize().w) }, v }
end

--- A layout's card: { kicker, value, sub, icon (the highlight), big, word (the
--- minimum; `alt`: the short word, if it does not fit), line, more (the line), sections = { { label, rows =
--- { { lead, text, note } }, total, wrap (long texts) } }, empty, empty_hint, cap
--- (maximum items), extra (E, w, h) → another drawing in place of the lists }. 7.33: `tap` in a
--- row or section and `value_tap`: what a tap there opens (repouso_cards_touch.lua).
function Cards.build(E, m)
    if E.level == "min" then return Cards.done(E, require("repouso_cards_text").minimum(E, m)) end
    if E.level == "line" then return Cards.done(E, strip(E, m)) end
    local W = E.W
    local secs, items = {}, 0
    for _, sec in ipairs(m.sections or {}) do
        if #sec.rows > 0 then secs[#secs + 1] = sec; items = items + (sec.total or #sec.rows) end
    end
    -- 7.33.1: the start menu: few items, unless their number was chosen; the rest is counted
    if E.free_h and not m.cap and not m.uncounted then
        local left = m.menu or 3
        for _, sec in ipairs(secs) do
            local keep = math.min(#sec.rows, m.menu_each or left)
            sec.total = sec.total or #sec.rows
            for k = #sec.rows, keep + 1, -1 do sec.rows[k] = nil end
            left = left - keep
        end
    end
    local loose = #secs == 1 and not secs[1].label and not m.uncounted -- the "+N" goes in the title
    local function lists(w, h, h_ref)
        if m.extra then local x = m.extra(E, w, h, h_ref or h); if x then return x end end
        if #secs == 0 then
            if not m.empty or (h_ref and h_ref < rowH(E, E.ref)) then return nil end
            local g = W.VG:new{ align = "left" }
            for _, l in
                ipairs(
                    E.wrap(
                        m.empty,
                        14,
                        E.muted,
                        false,
                        w,
                        h and math.min(4, math.max(1, math.floor(h / rowH(E, E.s)))) or 2
                    )
                )
            do
                g[#g + 1] = l
            end
            if m.empty_hint and (not h_ref or h_ref >= #g * E.lineH(14, false, E.ref) + E.lineH(12, false, E.ref)) then
                g[#g + 1] = E.text(m.empty_hint, 12, E.muted, false, w)
            end
            return g
        end
        return sections(E, secs, w, h, m.cap, h_ref)
    end
    local beside = E.wide and m.value and (#secs > 0 or m.extra)
    if m.value and m.name and E.h then
        m.two = E.measure(m.kicker, 13, true, E.ref) > E.w * (beside and 0.36 or 1) or nil
        local rest = not beside and #secs > 0 and labelH(E, E.ref) + rowH(E, E.ref) + E.gap(6, E.ref) or 0
        if m.two and headH(E, m, E.ref) + rest > E.h then m.two = nil end
    end
    -- 7.33: two lists and little height: three columns
    if beside and #secs == 2 and not m.extra and E.rows < 5 then
        local hw = require("repouso_cards_text").headWidth(E, m)
        local gh = E.sc(16)
        local cw = math.floor((E.w - hw - 2 * gh) / 2)
        local a, na, ta = sections(E, { secs[1] }, cw, E.h, m.cap)
        local b, nb, tb = sections(E, { secs[2] }, cw, E.h, m.cap)
        local head = headColumn(E, m, hw, E.h, m.counted and items - na - ta - nb - tb)
        return Cards.done(E, W.HG:new{ align = "top", head, W.HS:new{ width = gh },
            W.Left:new{ dimen = W.Geom:new{ w = cw, h = a:getSize().h }, a }, W.HS:new{ width = gh }, b })
    end
    if beside then
        -- two lists: the highlight on one line and they side by side
        if #secs == 2 and not m.extra and E.rows >= 5 then
            local head = headLine(E, m)
            local gap, gh = E.sc(8), E.sc(20)
            local cw = math.floor((E.w - gh) / 2)
            local room = E.h - head:getSize().h - gap
            local room_ref = E.h - E.lineH(18, true, E.ref) - E.gap(8, E.ref)
            local a = sections(E, { secs[1] }, cw, room, m.cap, room_ref)
            local b = sections(E, { secs[2] }, cw, room, m.cap, room_ref)
            return Cards.done(
                E,
                W.VG:new{
                    align = "left",
                    head,
                    W.VS:new{ width = gap },
                    W.HG:new{
                        align = "top",
                        W.Left:new{ dimen = W.Geom:new{ w = cw, h = a:getSize().h }, a },
                        W.HS:new{ width = gh },
                        b,
                    },
                }
            )
        end
        -- otherwise, the highlight on the left and the list beside it
        local hw = math.floor(E.w * 0.36)
        local cuts0 = E.cuts
        local body, shown, told = lists(E.w - hw - E.sc(16), E.h)
        -- 7.26: a long value ("Amanhã") gets more width, if the list loses nothing
        local want = body and not m.icon and not m.extra
            and math.min(math.floor(E.w * 0.5), E.measure(m.value, 26, true, headScale(E, m, E.h)) + 2) or 0
        local extra, cuts = want - hw, E.cuts
        for k = extra > 0 and 3 or 0, 1, -1 do
            local wide = hw + math.floor(extra * k / 3)
            E.cuts = cuts0
            local body2, shown2, told2 = lists(E.w - wide - E.sc(16), E.h)
            if body2 and E.cuts <= cuts and (shown2 or 0) >= (shown or 0) and body2:getSize().h <= E.h then
                body:free()
                body, hw, shown, told = body2, wide, shown2, told2
                break
            end
            if body2 then body2:free() end
            E.cuts = cuts
        end
        if body then
            return Cards.done(
                E,
                W.HG:new{ align = "top", headColumn(E, m, hw, E.h, m.counted and items - (shown or 0) - (told or 0)),
                    W.HS:new{ width = E.sc(16) }, body }
            )
        end
    end
    -- 7.33: the days with icons of a readable size: the highlight gives way
    if m.extra and m.value and m.extra_h and E.h then
        local room = E.h - E.gap(6, E.ref) - m.extra_h(E, E.ref)
        m.tight = headH(E, m, E.ref) > room
        if m.tight and headH(E, m, E.ref) > room then m.tight = nil end
    end
    local function roomAt(s) local hh = headH(E, m, s); return E.h and E.h - hh - (hh > 0 and E.gap(6, s) or 0) or nil end
    -- little height: the highlight goes, the title stays
    if E.h and m.value and roomAt(E.ref) < rowH(E, E.ref) and #secs > 0 then
        m.value = nil
        if m.low then m.kicker, m.kickers = m.low[1], m.low end -- 7.14: the value goes in the title ("24° · Limpo")
    end
    local cuts, keep = E.cuts, E.ctx.measures or {}
    local body, shown, told, rest = lists(E.w, roomAt(E.s), roomAt(E.ref))
    -- 7.33: a narrow card that would cut a title: the complement goes beside the value, or out
    -- (decided at the first size, for all of them)
    if body and E.narrow and E.h and #secs > 0 and m.value and require("repouso_cards_text").canCompact(E, m)
        and (keep.compact or keep.compact == nil and E.cuts > cuts) then
        local was = E.cuts
        m.compact, E.cuts = true, cuts
        local body2, shown2, told2, rest2 = lists(E.w, roomAt(E.s), roomAt(E.ref))
        keep.compact = keep.compact or E.cuts < was
        if keep.compact then body, shown, told, rest = body2, shown2, told2, rest2 else m.compact, E.cuts = nil, was end
    end
    if keep.compact == nil then keep.compact = false end
    local g = headOf(E, m, E.w, (loose or m.counted) and items - (shown or 0) - (told or 0) or 0, rest)
    if body then
        if #g > 0 then
            local free = E.spread and E.h and E.h - g:getSize().h - E.sc(6) - body:getSize().h or 0
            -- what not even the items used: a spacing after the highlight
            g = W.VG:new{
                align = "left",
                g,
                W.VS:new{ width = E.sc(6) + math.max(0, math.min(math.floor(free / 2), E.lineH(14) * 2)) },
                body,
            }
        else
            g[1] = body
        end
    end
    return Cards.done(E, g)
end

--- 7.12.2: draws at the largest size at which everything that fitted stays whole, and
--- then shares out what is left. Bookshelf receives the cell already full and does not
--- need to search for the size. `draw(E, ctx)`: the drawing at one size.
function Cards.fill(ctx, draw)
    local base, measures = ctx.scale or 100, {}
    local function at(s, spread)
        local c = setmetatable({ scale = s, base = base, spread = spread, measures = measures }, { __index = ctx })
        local E = Cards.env(c)
        local w = draw(E, c)
        return w, E, w:getSize()
    end
    if not ctx.height then return (at(base)) end -- Start menu: the height is that of the content
    local w, E, sz = at(base)
    if sz.h > E.h or sz.w > E.w then return w end -- did not fit: Bookshelf shrinks it
    local best, cuts = base, E.cuts
    local top = base * (E.level == "list" and 2 or 2.4)
    while true do
        if w.free then w:free() end
        local s = math.ceil(best * 1.1)
        if s > top then break end
        w, E, sz = at(s)
        if sz.h > E.h or sz.w > E.w or E.cuts > cuts then if w.free then w:free() end break end
        best = s
    end
    return (at(best, true))
end

-- ---------------------------------------------------------------- settings
--- "Module settings" (long press on the card): each row moves to the next
--- value. `fields`: { { key, label, values = { { value, name } }, default } }.
--- 7.25: a value with `retired` only shows while it is this card's one, and a
--- setting with a single value does not show.
function Cards.settings(ctx, title, fields)
    if not (ctx and ctx.config) then return end
    local UIManager = require("ui/uimanager")
    local dlg
    local function open()
        local buttons = {}
        for _, f in ipairs(fields) do
            local cur, at, values = Cards.value(ctx, f), 1, {}
            for _, v in ipairs(f.values) do
                if not v.retired or v[1] == cur then values[#values + 1] = v end
                if v[1] == cur then at = #values end
            end
            local some = cur == "some" and f.old
            buttons[#buttons + 1] = #values > 1 and {
                {
                    text = T(f.label) .. ":  " .. T(some and "alguns" or values[at][2]),
                    align = "left",
                    callback = function()
                        UIManager:close(dlg)
                        local nxt = values[some and 1 or at % #values + 1][1]
                        if nxt == f.default then ctx.config:delete(f.key) else ctx.config:set(f.key, nxt) end
                        for _, k in ipairs(f.old or {}) do
                            if Cards.opt(ctx, k) ~= nil then ctx.config:delete(k) end
                        end
                        -- (on saving, Bookshelf itself redraws the card)
                        open()
                    end,
                },
            } or nil
        end
        buttons[#buttons + 1] = { { text = T("Fechar"), callback = function() UIManager:close(dlg) end } }
        dlg = require("ui/widget/buttondialog"):new{ title = T(title), title_align = "center", info_face = require("repouso_popup").titleFace(),
            buttons = require("repouso_popup").tall(buttons) }
        UIManager:show(dlg)
    end
    open()
end

-- 7.12.1: what each on-screen card is showing, to know whether it went stale.
-- One record per card (the same card may be in two places); the Bookshelf
-- screen is held by a weak reference, so as not to keep its memory.
local shown = {}

local function idOf(ctx, key)
    return table.concat({
        tostring(ctx.surface),
        ctx.surface == "shelf" and tostring(ctx.bw and ctx.bw.chip) or "",
        tostring(ctx.entry and ctx.entry.id),
        key,
    }, "/")
end

local function signature(key, plugin)
    local D = require("repouso_cards_data")
    local ok, sig = pcall(D[key].signature or D.signature, plugin, key)
    return ok and sig or nil
end

function Cards.remember(ctx, key, plugin)
    if ctx.preview or type(ctx.bw) ~= "table" or not ctx.entry or ctx.surface == "start_menu" then return end
    shown[idOf(ctx, key)] = { key = key, sig = signature(key, plugin), id = ctx.entry.id, surface = ctx.surface,
        chip = ctx.bw.chip, ref = setmetatable({ bw = ctx.bw }, { __mode = "v" }) }
end

--- 7.14: the open Bookshelf screen showing a Repouso card, if any.
function Cards.openShelf()
    for _, r in pairs(shown) do
        local bw = r.ref.bw
        if bw and not bw._closed then return bw end
    end
end

--- The panel closed: cards showing something else are redrawn right away,
--- without waiting for the 5-minute check.
function Cards.poke(plugin)
    if next(shown) == nil then return end
    require("repouso_cards_data").reset()
    require("repouso_bookshelf")._reset()
    local shelves = {}
    for k, r in pairs(shown) do
        local bw = r.ref.bw
        if not bw or bw._closed then shown[k] = nil
        elseif signature(r.key, plugin) ~= r.sig then
            if r.surface == "shelf" then
                if bw.chip == r.chip then shelves[r.chip or ""] = true end
            else
                pcall(function() require("lib/bookshelf_hero_modules")._reloadCellById(bw, r.id) end)
            end
        end
    end
    for chip in pairs(shelves) do
        pcall(
            function()
                require("ui/uimanager"):broadcastEvent(require("ui/event"):new("BookshelfShelfModulesChanged", chip))
            end
        )
    end
end

--- 7.15: the last window opened by a card closed (without the panel underneath).
function Cards.settle()
    local plugin = Cards.touched
    if not plugin or require("repouso_popup").anyOpen() then return end
    Cards.touched = nil
    Cards.poke(plugin)
end

--- 7.30: each card's icon, for the minimum cell.
Cards.ICONS = { today = "nav_hoje", agenda = "qa_agenda", tasks = "qa_tarefas", weather = "qa_clima", news = "qa_noticias",
    dates = "qa_contagem", note = "hn_caneta", pin = "pin" }

--- The description of a card for Bookshelf. `d` (repouso_cards_data):
--- { title, summary, category, fields, model(plugin, ctx, E, now), sample(E),
--- render (instead of the layout), tap(plugin, ctx) }.
function Cards.spec(key, dir)
    local d = require("repouso_cards_data")[key]
    pcall(function() require("repouso_shelffill").install() end) -- 7.14: Bookshelf opened after Repouso
    local spec = {
        key = "repouso_" .. key, title = T(d.title), summary = T(d.summary), category = d.category, pack = "Repouso",
        min_w = 1, min_h = 1, start_w = d.start_w, start_h = d.start_h, aspect = d.aspect, tap_feedback = true,
        available = function()
            local p = Cards.plugin(dir)
            local off = p and p.getSetting and p:getSetting("bookshelf_cards_off")
            return not (type(off) == "table" and off[key])
        end,
        render = function(ctx)
            local plugin = not ctx.preview and Cards.plugin(dir) or nil
            if plugin then Cards.remember(ctx, key, plugin) end
            local card = Cards.fill(ctx, function(E, c)
                E.sym = Cards.ICONS[key]
                local now = os.time()
                if not ctx.preview and not plugin then
                    return Cards.build(E, {
                        kicker = T(d.title),
                        big = "–",
                        word = T(d.title),
                        line = { T(d.title), T("O Repouso está desligado") },
                        empty = T("O Repouso está desligado"),
                    })
                end
                if d.render then return d.render(E, plugin, c, now) end
                local m
                if plugin then
                    local ok, res = pcall(d.model, plugin, c, E, now)
                    if not ok then require("logger").warn("Repouso: cartão " .. key .. ":", res) end
                    m = ok and res
                        or {
                            kicker = T(d.title),
                            big = "–",
                            word = T(d.title),
                            empty = T("Não deu para ler os dados"),
                        }
                else
                    m = d.sample(E)
                end
                local cap = tonumber(Cards.opt(c, "count", 0)) or 0
                m.cap = m.cap or (cap > 0 and cap) or nil
                return Cards.build(E, m)
            end)
            return d.items and Touch.declare(ctx, card) or card -- 7.33: the regions of the last drawing
        end,
        on_tap = function(ctx)
            local plugin = Cards.plugin(dir)
            if not plugin then return end
            Cards.touched = plugin
            require("ui/uimanager"):nextTick(function()
                pcall(function()
                    require("repouso_safe").call("cartão do Bookshelf", function(c)
                        if not (d.items and Touch.open(plugin, key, c)) then d.tap(plugin, c) end
                    end, ctx or {})
                end)
            end)
        end,
        -- every 5 minutes, with the card in view: only redraws if what it
        -- shows changed (Bookshelf calls; Repouso has no clock of its own)
        on_minute = d.model and function(ctx)
            if not (ctx and ctx.refresh) or os.date("*t").min % 5 ~= 0 then return end
            local plugin = Cards.plugin(dir)
            if not plugin then return end
            local was = shown[idOf(ctx, key)]
            if was and signature(key, plugin) ~= was.sig then ctx.refresh() end
        end or nil,
    }
    if d.fields then spec.show_settings = function(ctx) Cards.settings(ctx, d.title, d.fields) end end
    return spec
end

return Cards
