--[[--
7.33: how the Repouso cards fit words in small places (repouso_cards.lua).
]]
local Text = {}

--- The start of `text` in up to `lines` lines of `w`, in whole words at size `s`: a
--- short last word ("Viagem à") goes too. Only a first word too long stays to be cut.
function Text.begin(E, text, size, w, lines, s)
    local parts = E.split(text, size, false, w, lines + 1, s)
    if #parts <= lines and E.measure(parts[#parts], size, false, s) <= w then return text, #parts end
    local out = {}
    for i = 1, math.min(lines, #parts) do
        if i > 1 and E.measure(parts[i], size, false, s) > w then break end
        out[i] = parts[i]
    end
    local n = #out
    local all = table.concat(out, " ")
    if n == 1 and E.measure(all, size, false, s) > w then all = all:match("^%S+") or all end
    while true do
        local head, last = all:match("^(.*%S)%s+(%S+)$")
        if not head or last:find("%d") or #last:gsub("[\128-\191]", "") > 3 then break end
        all = head
    end
    return all, n
end

--- 7.33.1: the size at which the value fits whole, down to 12 px: it never gets an ellipsis.
function Text.shrink(E, big, size)
    while size * E.ref > 1200 and E.measure(big, size, true, E.ref) > E.w do size = size - 1 end
    return size
end

--- The minimum cell with a name: "8 dias" and "Viagem", "11:00" and "Reunião"; the day
--- (m.day), when it is not today, comes before the name. nil: no room for that.
function Text.named(E, m, h)
    local W, big, above = E.W, m.long or tostring(m.big), m.day
    if m.long and E.measure(big, 14, true, E.ref) > E.w then big, above = tostring(m.big), m.word end -- "128", "dias"
    local day = above and 1 or 0
    local line, size = E.lineH(12, false, E.ref), 30
    local function high() return E.lineH(size, true, E.ref) end
    while size > 14 and (E.measure(big, size, true, E.ref) > E.w or high() + (1 + day) * line > h) do size = size - 2 end
    if E.measure(big, size, true, E.ref) > E.w then
        size = Text.shrink(E, big, size)
        -- so little width: a short word whole rather than two letters of the name
        if E.measure(m.name:match("%S+") or "", 12, false, E.ref) > E.w then return nil end
    end
    if E.measure(big, size, true, E.ref) > E.w or high() + line > h then return nil end
    local g = W.VG:new{ align = "center", E.text(big, size, E.ink, true) }
    if above then g[2] = E.text(above, 12, E.muted, above == m.day) end
    local room = math.min(2, math.floor((h - high()) / line) - day)
    if room > 0 then
        local name, n = Text.begin(E, m.name, 12, E.w, room, E.ref)
        for _, l in ipairs(E.wrap(name, 12, E.muted, false, E.w, n)) do g[#g + 1] = l end
    end
    return g
end

--- The highlight in the height of its value: the title and the complement beside it.
function Text.tight(E, m, w)
    local W = E.W
    local g = W.HG:new{ align = "center" }
    local icon = m.icon and E.icon(m.icon, E.lineH(26, true))
    if icon then g[1] = icon; g[2] = W.HS:new{ width = E.sc(8) } end
    g[#g + 1] = E.text(m.value, 26, E.ink, true, w)
    g[#g + 1] = W.HS:new{ width = E.sc(12) }
    -- (measured apart: a group keeps the size it had when first asked)
    local room = w - E.measure(m.value, 26, true) - E.sc(12) - (icon and E.lineH(26, true) + E.sc(8) or 0)
    local side = W.VG:new{ align = "left", E.text(m.kicker, 13, E.muted, true, room) }
    local sub = m.sub
    if sub and m.sub_short and E.measure(sub, 13) > room then sub = m.sub_short end
    if sub and sub ~= "" then side[2] = E.text(sub, 13, E.muted, false, room) end
    g[#g + 1] = side
    return g
end

--- minimum: a large value and a word below, centred. 7.30: the card always
--- says what it is about: the number shrinks for the word to fit; if none fits whole,
--- the card icon goes (E.sym). Without data, the icon in place of the number.
--- What fits is decided at size E.ref: growing the font changes nothing.
function Text.minimum(E, m)
    local big, h = tostring(m.big or m.count or ""), E.h or math.huge
    local none = big == "" or big == "–" or big == "0"
    local g = E.W.VG:new{ align = "center" }
    local line = E.lineH(12, false, E.ref)
    local named = m.name and Text.named(E, m, h)
    if named then return named end
    -- the first word that fits whole within `room` of height, and on how many lines
    local function pick(words, room)
        for i = 1, 2 do
            local t = words[i]
            if t and t ~= "" then
                for n = 1, math.min(2, math.floor(room / line)) do
                    local whole = true
                    for _, l in ipairs(E.split(t, 12, false, E.w, n, E.ref)) do
                        whole = whole and E.measure(l, 12, false, E.ref) <= E.w
                    end
                    if whole then return t, n end
                end
            end
        end
    end
    local function put(t, n) for _, l in ipairs(E.wrap(t, 12, E.muted, false, E.w, n)) do g[#g + 1] = l end end
    if none then
        local function cap(t) return t and (t:gsub("^%l", string.upper)) end -- alone, it is the card name
        local side = math.floor(math.min(E.w, h) * 0.8)
        local word, n = pick({ cap(m.alt or m.word or m.kicker), cap(m.word) }, h - math.min(side, E.w * 0.5))
        if word then side = math.floor(math.min(E.w * 0.6, h - n * line)) end
        -- 7.33: the weather one looks like a real forecast: a dash
        local icon = E.sym and E.sym ~= "qa_clima" and E.icon(E.sym, side)
        if not icon and word and E.lineH(30, true, E.ref) + n * line <= h then icon = E.text("–", 30, E.ink, true) end
        if icon then g[1] = icon end
        if word then put(word, n) elseif not icon then g[1] = E.text(m.alt or m.word or big, 12, E.ink) end
        return g
    end
    local size, least = 30, 14
    local function high() return E.lineH(size, true, E.ref) end
    while size > least and E.measure(big, size, true, E.ref) > E.w do size = size - 2 end
    size = Text.shrink(E, big, size)
    if E.measure(big, size, true, E.ref) > E.w then
        local icon = E.sym and E.icon(E.sym, math.floor(math.min(E.w, h) * 0.8))
        if icon then return icon end
    end
    local words, top = { m.word or m.kicker, m.alt }, size
    while size > least and high() + line > h do size = size - 2 end
    local word, n = pick(words, h - high())
    if word then
        -- low and narrow: only the icon, if there is room for it and not for the text
        if m.icon and h >= high() + 2 * line + E.w * 0.5 then g[1] = E.icon(m.icon, math.floor(E.w * 0.45)) end
        g[#g + 1] = E.text(big, size, E.ink, true)
        put(word, n)
        return g
    end
    -- no room for the word: the icon above the number, beside it or alone
    size = top
    local small = E.lineH(12, true, E.ref)
    while size > least and high() + small > h do size = size - 2 end
    if E.sym and high() + small <= h then
        g[1] = E.icon(E.sym, math.floor(math.min(E.w * 0.45, h - high())))
        g[#g + 1] = E.text(big, size, E.ink, true)
        return g
    end
    size = top
    local gap = 10
    local function side() return E.sym and math.floor(high() * 0.8) + gap or 0 end
    local function wide() return E.measure(big, size, true, E.ref) end
    while size > least and high() > h do size = size - 2 end
    -- 7.33.1: low and wide: the word beside the value ("8 dias"), with the icon if it fits too
    local tall = size
    for _, with in ipairs({ true, false }) do
        for i = 1, 2 do
            local t = words[i]
            local room = t and t ~= "" and E.w - E.measure(t, 12, false, E.ref) - gap or 0
            size = tall
            while size > 18 and wide() + (with and side() or 0) > room do size = size - 2 end
            if wide() + (with and side() or 0) <= room then
                local row = E.W.HG:new{ align = "center" }
                local icon = with and E.sym and E.icon(E.sym, side() - gap)
                if icon then row[1] = icon; row[2] = E.W.HS:new{ width = gap } end
                row[#row + 1] = E.text(big, size, E.ink, true)
                row[#row + 1] = E.W.HS:new{ width = gap }
                row[#row + 1] = E.text(t, 12, E.muted)
                return row
            end
        end
    end
    size = tall
    while size > least and wide() + side() > E.w do size = size - 2 end
    local fits = wide() + side() <= E.w
    local icon = E.sym and E.icon(E.sym, fits and side() - gap or math.floor(math.min(E.w, h) * 0.8))
    if not icon then return E.text(big, size, E.ink, true) end
    if not fits then return icon end
    return E.W.HG:new{ align = "center", icon, E.W.HS:new{ width = gap }, E.text(big, size, E.ink, true) }
end

local function valueWidth(E, m, s)
    return E.measure(m.value, 26, true, s) + (m.icon and E.lineH(26, true, s) + E.gap(8, s) or 0)
end
function Text.subFits(E, m, s, w, sub)
    return valueWidth(E, m, s) + E.gap(10, s) + E.measure(sub or m.sub, 13, false, s) <= (w or E.w)
end
--- Can the complement leave its own line? Beside the value if it fits; the weather's, that
--- the icon already tells, goes.
function Text.canCompact(E, m)
    return m.sub and m.sub ~= "" and (m.icon ~= nil or Text.subFits(E, m, E.ref))
end
--- The value `v` with the complement beside it, if it fits.
function Text.beside(E, m, v, w)
    if m.icon and not Text.subFits(E, m, E.ref, w) then return v end
    return E.W.HG:new{ align = "center", v, E.W.HS:new{ width = E.gap(10) },
        E.text(m.sub, 13, E.muted, false, w - valueWidth(E, m, E.s) - E.gap(10)) }
end

--- How much width the highlight needs beside two lists.
function Text.headWidth(E, m)
    local function wide(t, size, bold) return t and t ~= "" and E.measure(t, size, bold, E.ref) or 0 end
    local title = m.kickers and m.kickers[2] or m.kicker
    local need = math.max(valueWidth(E, m, E.ref), wide(title, 13, true), wide(m.sub_short or m.sub, 13)) + 2
    return math.floor(math.max(E.w * 0.2, math.min(need, E.w * 0.42)))
end

return Text
