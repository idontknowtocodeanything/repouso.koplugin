--[[--
7.26: Recipes: the text before it becomes a screen. Joins the groups in a single list, builds
the "12 fatias · 1 h 40 · site" line and splits long steps. Pure: does not
draw, does not read the disk.
]]
local T = require("repouso_i18n").T
local Text = { PIECE = 400 } -- PIECE: bytes measured at once, at most

function Text.clean(s) return type(s) == "string" and s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "") or "" end
local clean = Text.clean

--- Up to `n` bytes, without breaking a letter.
function Text.cut(s, n)
    if #s <= n then return s end
    while n > 1 and (s:byte(n + 1) or 0) >= 0x80 and (s:byte(n + 1) or 0) < 0xC0 do n = n - 1 end
    return s:sub(1, n)
end

--- The groups in a single list: { label } and { text, key = "grupo.item", group }; and how many items.
function Text.flat(groups)
    local out, n = {}, 0
    for g, group in ipairs(type(groups) == "table" and groups or {}) do
        local label, first = clean(group.group), true
        for i, item in ipairs(type(group.items) == "table" and group.items or {}) do
            local t = clean(item)
            if t ~= "" then
                if first and label ~= "" then out[#out + 1] = { label = label } end
                n, first = n + 1, false
                out[#out + 1] = { text = t, key = g .. "." .. i, group = label ~= "" and label or nil }
            end
        end
    end
    return out, n
end

--- Only the steps, each with its group's name.
function Text.steps(recipe)
    local out = {}
    for _, s in ipairs((Text.flat(recipe.steps))) do if s.text then out[#out + 1] = s end end
    return out
end

--- What goes on the right of a recipe in the lists. `step`: where it stopped, if started.
function Text.side(r, step)
    return step and string.format(T("passo %d"), step) or r.state == "link" and T("só o link")
        or r.state == "failed" and T("não deu para ler") or Text.time(r.time_min)
end

--- 100 → "1 h 40"
function Text.time(min)
    min = tonumber(min)
    if not min or min < 1 then return nil end
    min = math.floor(min + 0.5)
    local h, m = math.floor(min / 60), min % 60
    if h == 0 then return m .. " min" end
    return m == 0 and h .. " h" or string.format("%d h %02d", h, m)
end

--- "12 fatias · 1 h 40 · site.com"
function Text.about(r)
    local out, y = {}, clean(type(r.yield) == "number" and tostring(r.yield) or r.yield)
    if tonumber(y) then y = string.format(T(tonumber(y) == 1 and "%s porção" or "%s porções"), y) end
    if y ~= "" then out[1] = y end
    out[#out + 1] = Text.time(r.time_min)
    if clean(r.site) ~= "" then out[#out + 1] = clean(r.site) end
    return table.concat(out, " · ")
end

-- times written in a step: in Portuguese, English and Spanish
local UNIT = { min = 1, mins = 1, minuto = 1, minutos = 1, minute = 1, minutes = 1,
    h = 60, hs = 60, hr = 60, hrs = 60, hora = 60, horas = 60, hour = 60, hours = 60 }
local NUMBER = { um = 1, uma = 1, one = 1, un = 1, una = 1, dois = 2, duas = 2, two = 2, dos = 2, ["três"] = 3, three = 3,
    tres = 3, quatro = 4, cinco = 5, five = 5, dez = 10, ten = 10, diez = 10, quinze = 15, quince = 15, vinte = 20, veinte = 20,
    trinta = 30, treinta = 30, quarenta = 40, cuarenta = 40, meia = 0.5, media = 0.5, half = 0.5 }
local UPTO = { a = true, e = true, ou = true, o = true, to = true, ["or"] = true, ["até"] = true, hasta = true, ["-"] = true, ["–"] = true }
local PLUS = { e = true, y = true, ["and"] = true }
local EACH = { cada = true, every = true, each = true } -- "mexa a cada 5 minutos" is not a wait

--- The first time the step says to wait, in minutes (from "5 a 10", the smaller), up to
--- `max`. nil: none.
function Text.minutes(s, max)
    local t = {}
    s = s:lower():gsub("½", "1/2"):gsub("⅓", "1/3"):gsub("¼", "1/4")
    for n, word, other in s:gmatch("(%d*[.,/]?%d*)([%a\128-\255]*)([^%s%w\128-\255]?)") do
        n = n:gsub("[.,/]$", "")
        if n ~= "" then t[#t + 1] = n end
        if word ~= "" then t[#t + 1] = word end
        if other ~= "" then t[#t + 1] = other end
    end
    local function number(i)
        local x = t[i]
        if not x then return nil end
        local a, b = x:match("^(%d+)/(%d+)$")
        if a and tonumber(b) > 0 then
            local whole = t[i - 1] and t[i - 1]:match("^%d$") -- "1 1/2 hora"
            return tonumber(a) / tonumber(b) + (whole and tonumber(whole) or 0)
        end
        return tonumber((x:gsub(",", "."))) or NUMBER[x]
    end
    for i, x in ipairs(t) do
        local unit = UNIT[x]
        local first = i - 1
        if unit and t[first] == "an" and t[first - 1] == "half" then first = first - 1 end
        local n = unit and number(first)
        if n then
            local low = UPTO[t[first - 1]] and number(first - 2)
            if low and low < n then n, first = low, first - 2
            elseif unit == 60 then -- "1 h 30", "1 hora e 30 minutos", "1 hora e meia"
                local j = PLUS[t[i + 1]] and i + 2 or i + 1
                local more = number(j)
                if j == i + 2 and (t[j] == "meia" or t[j] == "media" or t[j] == "a" and t[j + 1] == "half") then n = n + 0.5
                elseif more and more < 60 and more == math.floor(more) and (UNIT[t[j + 1]] == 1 or j == i + 1 and t[j]:match("^%d%d$")) then
                    n = n + more / 60
                end
            end
            local m = math.floor(n * unit + 0.5)
            if m >= 1 and m <= max and not EACH[t[first - 1]] then return m end
        end
    end
end

--- The sentences of a text; a huge one comes out in parts.
function Text.pieces(t)
    local out, whole = {}, true
    for word in t:gmatch("%S+") do
        while #word > Text.PIECE do -- no spaces: it is not text, but must not hang
            local a = Text.cut(word, Text.PIECE)
            out[#out + 1], word, whole = a, word:sub(#a + 1), true
        end
        if whole or #out[#out] + #word >= Text.PIECE then out[#out + 1] = word
        else out[#out] = out[#out] .. " " .. word end
        whole = word:find("[.!?;]$") ~= nil
    end
    return out
end

--- The recipe in Markdown, for "Full text".
function Text.markdown(r)
    local out = {}
    local function part(title, groups, numbered)
        local list, n = Text.flat(groups), 0
        if #list == 0 then return end
        out[#out + 1] = "## " .. title
        for _, it in ipairs(list) do
            if it.label then out[#out + 1] = "### " .. it.label
            else n = n + 1; out[#out + 1] = (numbered and n .. ". " or "- ") .. it.text end
        end
        out[#out + 1] = ""
    end
    part(T("Ingredientes"), r.ingredients)
    part(T("Modo de preparo"), r.steps, true)
    return table.concat(out, "\n")
end

return Text
