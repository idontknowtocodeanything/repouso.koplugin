--[[--
Highlight of the day and characters (6.1: moved out of repouso_view.lua).
Loaded by repouso_view.lua: require("repouso_view_quote")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local RightContainer = P.RightContainer
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
---------------------------------------------------------------------------
-- Highlight of the day
---------------------------------------------------------------------------
--- 5.4.3: cleaned highlight text: no repeated breaks and spaces, without the
--- quotation marks already in the highlight (to avoid ““…””), in curly quotes.
function DashboardView.quoteText(text)
    local t = tostring(text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local OPEN = { "“", "\"", "«", "‘", "'" }
    local CLOSE = { "”", "\"", "»", "’", "'" }
    for _ = 1, 2 do
        for i, o in ipairs(OPEN) do
            local c = CLOSE[i]
            if #t > #o + #c and t:sub(1, #o) == o and t:sub(-#c) == c then
                t = t:sub(#o + 1, -#c - 1):gsub("^ ", ""):gsub(" $", "")
            end
        end
    end
    if t == "" then return nil end
    return "“" .. t .. "”"
end

--- 5.4.3: where the highlight came from, short: "— Title, Author". A long title
--- loses the subtitle ("Title. Subtitle…", "Title: subtitle").
function DashboardView.quoteSource(q)
    if type(q) ~= "table" then return "" end
    local title = tostring(q.title or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #title > 28 then
        for _, sep in ipairs({ ": ", ". ", " – ", " — ", " - " }) do
            local i = title:find(sep, 1, true)
            if i and i > 3 then title = title:sub(1, i - 1); break end
        end
    end
    -- several authors (one per line, or with ";" and "&"): only the first
    local author = tostring(q.author or ""):gsub("^%s+", "")
    author = (author:match("^([^\n;&]+)") or author):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if title == "" and author == "" then return "" end
    if title == "" then return "— " .. author end
    if author == "" then return "— " .. title end
    return "— " .. title .. ", " .. author
end

-- 6.6.5: max_lines (optional) allows the longer passage beside the cover;
-- 6.6.6: label (optional) changes the label ("SEU ÚLTIMO GRIFO")
-- 7.3: whole (optional): the whole highlight or nothing (never cut with "…")
local function buildQuote(ctx, width, max_height, max_lines, label, whole)
    -- 7.6.7: with titles in bands, the highlight in the Sheet drawing
    if DashboardView.bands ~= false and DashboardView.einkHighlight ~= false and DashboardView.highlightBand then
        return DashboardView.highlightBand(ctx, width, max_height, max_lines, label, whole)
    end
    local q = ctx.quote
    if not q or not q.text then return nil end
    local qf = face(C.FACE_REGULAR, fsize(0.025, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local lh = math.floor((1 + 0.3) * qf.size + 0.5)
    local src_gap = math.floor(sf.size * 0.3)
    local src_h = math.floor(sf.size * 1.5)
    if ctx.quote_show_book == false then src_gap, src_h = 0, 0 end
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    -- with room: label + up to 4 lines; tight: no label, 2 lines
    local with_label = max_height - src_h - src_gap - label_h >= 3 * lh
    local lines = math.floor((max_height - src_h - src_gap - (with_label and label_h or 0)) / lh)
    if lines < 2 then return nil end
    lines = math.min(lines, max_lines or ctx.quote_lines or 4)
    local text = DashboardView.quoteText(q.text)
    if not text then return nil end
    -- 5.4.3: the height follows the text. Before, the box always had the
    -- maximum height (getVisLineCount returns the lines that FIT), and a
    -- 2-line passage left 2 blank lines before the source.
    local box = TextBoxWidget:new{
        text = text, face = qf, width = width, fgcolor = C.MUTED,
        alignment = "left", height = lh * lines, height_overflow_show_ellipsis = true,
    }
    local ok, n = pcall(function() return box:getAllLineCount() end)
    if whole and (not ok or type(n) ~= "number" or n > lines) then
        box:free()
        return nil
    end
    if ok and type(n) == "number" and n > 0 and n < lines then
        box:free()
        box = TextBoxWidget:new{ text = text, face = qf, width = width,
            fgcolor = C.MUTED, alignment = "left", height = lh * n }
    end
    local src = ctx.quote_show_book == false and "" or DashboardView.quoteSource(q)
    local group = VerticalGroup:new{ align = "left" }
    if with_label then table.insert(group, sectionLabel(label or T("GRIFO DO DIA"), width)) end
    table.insert(group, box)
    if src ~= "" then
        -- the source flush right, like the signature of a quotation
        table.insert(group, VerticalSpan:new{ width = src_gap })
        table.insert(group, RightContainer:new{
            dimen = Geom:new{ w = width, h = src_h },
            TextWidget:new{ text = src, face = sf, fgcolor = C.SUBTLE, max_width = width },
        })
    end
    -- 5.3: on the panel, tapping the passage shows another highlight
    if ctx.mode == "standby" then return hitbox(group, { quote = true }) end
    return group
end
DashboardView._buildQuote = buildQuote

--- 5.6: the chapter's characters (X-Ray): label and one line per person,
-- words that do not end a shortened sentence ("a irmã de" → "a irmã")
local DANGLING = {}
for w in ("a o as os e ou de do da dos das em no na nos nas um uma uns umas com sem por pelo pela"
        .. " para que se seu sua seus suas ao aos à às mas the of and to in a an with for"
        .. " el la los las y del al con por para que su sus"):gmatch("%S+") do DANGLING[w] = true end

--- 6.0.2: `t` shortened to whole words to fit in `max_w` with
--- font `f`, without "…": first the first part of the sentence (up to the comma,
--- semicolon, colon, dash or parenthesis), then
--- word by word, without ending in "de", "a", "com"... nil if not even one
--- word fits. `prefix` (e.g.: " — ") counts in the measure and not in the result.
function DashboardView.fitPhrase(t, f, max_w, prefix)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):gsub("[%.;,:]+$", "")
    if t == "" then return nil end
    prefix = prefix or ""
    local function fits(str)
        local w = TextWidget:new{ text = prefix .. str, face = f }
        local ok = w:getSize().w <= max_w
        w:free()
        return ok
    end
    if fits(t) then return t end
    local function clean(str)
        -- end punctuation; the dashes (– —) and "·" are multi-byte: outside the
        -- character class, so as not to eat the end of an "Ó" or "À"
        local prev
        repeat
            prev = str
            str = str:gsub("[%s%.;,:%-%(]+$", ""):gsub("\226\128[\147\148]$", ""):gsub("\194\183$", "")
        until str == prev
        local words = {}
        for w in str:gmatch("%S+") do words[#words + 1] = w end
        while #words > 1 and DANGLING[words[#words]:lower()] do words[#words] = nil end
        return table.concat(words, " ")
    end
    -- the first part of the sentence that fits (the longest of them)
    local best
    for pos in t:gmatch("()[,;:%(]") do
        local cand = clean(t:sub(1, pos - 1))
        if cand:find(" ", 1, true) and fits(cand) then best = cand end
    end
    for _, sep in ipairs({ " — ", " – ", " - ", " · " }) do
        local i = t:find(sep, 1, true)
        if i then
            local cand = clean(t:sub(1, i - 1))
            if cand:find(" ", 1, true) and fits(cand) and (not best or #cand > #best) then best = cand end
        end
    end
    if best then return best end
    -- word by word
    local words = {}
    for w in t:gmatch("%S+") do words[#words + 1] = w end
    for k = #words - 1, 1, -1 do
        local cand = clean(table.concat(words, " ", 1, k))
        if cand ~= "" and fits(cand) then return cand end
    end
    return nil
end

--- "Name — short description". Only in leftover space, like the passage.
local function buildPeople(ctx, width, max_height)
    local list = ctx.xray_people
    if type(list) ~= "table" or #list == 0 then return nil end
    local nf = face(C.FACE_BOLD, fsize(0.022, 8))
    local df = face(C.FACE_REGULAR, fsize(0.022, 8))
    local line_h = math.floor(nf.size * 1.6)
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    local n = math.min(#list, 3, math.floor((max_height - label_h) / line_h))
    if n < 1 then return nil end
    local group = VerticalGroup:new{ align = "left" }
    table.insert(group, sectionLabel(T("PERSONAGENS"), width))
    for i = 1, n do
        local p = list[i]
        local name = TextWidget:new{ text = tostring(p.name), face = nf, fgcolor = C.TEXT,
            max_width = math.floor(width * 0.45) }
        local row = HorizontalGroup:new{ align = "center", name }
        if p.desc and p.desc ~= "" then
            local rest = width - name:getSize().w
            local desc = rest > nf.size * 3 and DashboardView.fitPhrase(p.desc, df, rest, " — ")
            if desc then
                table.insert(row, TextWidget:new{ text = " — " .. desc, face = df, fgcolor = C.MUTED,
                    max_width = rest })
            end
        end
        table.insert(group, LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, row })
    end
    return group
end
DashboardView._buildPeople = buildPeople


end
