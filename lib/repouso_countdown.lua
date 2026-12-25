--[[--
7.6.5: countdown to a date ("Viagem · faltam 8 dias"), like
EinkDashboard's (Countdown). No network and no disk: the list
is in the settings (countdown_list) and the count is computed on the spot.

Each item: { date = "AAAA-MM-DD", title = "Viagem", yearly = true|nil }.
With yearly, the date returns every year (birthday, Christmas).
(The old countdown, "countdowns", was removed in 4.0.2 and the migration deletes that
setting; so this one uses another name.)
]]
local Countdown = { MAX = 8 }

--- Day number (days since 1970-01-01), Howard Hinnant's days_from_civil algorithm.
local function dayNum(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local doy = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
    return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
end

local function leap(y) return (y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0 end
local MDAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

--- "AAAA-MM-DD" or "DD/MM/AAAA" → year, month, day; nil if not a valid date.
function Countdown.parseDate(s)
    if type(s) ~= "string" then return nil end
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    local y, m, d = s:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
    if not y then d, m, y = s:match("^(%d%d?)/(%d%d?)/(%d%d%d%d)$") end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not (y and m and d) or m < 1 or m > 12 or d < 1 or y < 1900 then return nil end
    if d > ((m == 2 and leap(y)) and 29 or MDAYS[m]) then return nil end
    return y, m, d
end

--- "25/12/2026 Natal", "2026-12-25 Natal" or "25/12 Natal" (every year).
--- Returns an item or nil and the reason.
function Countdown.parseEntry(text)
    if type(text) ~= "string" then return nil, "vazio" end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local date, title = text:match("^(%S+)%s+(.+)$")
    if not date then date, title = text, nil end
    if not title or title == "" then return nil, "sem título" end
    local d, m = date:match("^(%d%d?)/(%d%d?)$")
    if d then
        d, m = tonumber(d), tonumber(m)
        if m < 1 or m > 12 or d < 1 or d > 31 then return nil, "data" end
        local dim = { 31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
        if d > dim[m] then return nil, "data" end
        return { date = string.format("2000-%02d-%02d", m, d), title = title, yearly = true }
    end
    local y, mm, dd = Countdown.parseDate(date)
    if not y then return nil, "data" end
    return { date = string.format("%04d-%02d-%02d", y, mm, dd), title = title }
end

--- Text to edit again ("25/12/2026 Natal" or "25/12 Natal").
function Countdown.entryText(it)
    local y, m, d = tostring(it.date):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return it.title or "" end
    if it.yearly then return string.format("%s/%s %s", d, m, it.title or "") end
    return string.format("%s/%s/%s %s", d, m, y, it.title or "")
end

--- Days until the item (0 = today) and the date of the next; nil if past.
function Countdown.days(it, now)
    local y, m, d = tostring(it.date):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    local t = os.date("*t", now)
    local today = dayNum(t.year, t.month, t.day)
    if it.yearly then
        local yy = t.year
        for _ = 1, 2 do
            local dd = (m == 2 and d == 29 and not leap(yy)) and 28 or d
            local n = dayNum(yy, m, dd) - today
            if n >= 0 then return n, yy, m, dd end
            yy = yy + 1
        end
        return nil
    end
    local n = dayNum(y, m, d) - today
    if n < 0 then return nil end
    return n, y, m, d
end

--- "hoje", "amanhã" or "faltam 8 dias" (already translated with T, if given).
function Countdown.phrase(n, T)
    T = T or function(s) return s end
    if n == 0 then return T("é hoje") end
    if n == 1 then return T("amanhã") end
    return string.format(T("faltam %d dias"), n)
end

--- The next ones (up to `limit`), nearest to farthest:
--- { { title, days, text = "Viagem · faltam 8 dias" } }
function Countdown.upcoming(list, now, limit, T)
    local out = {}
    for _, it in ipairs(type(list) == "table" and list or {}) do
        if type(it) == "table" and it.title then
            local n = Countdown.days(it, now)
            if n then
                out[#out + 1] = { title = it.title, days = n, text = it.title .. " · " .. Countdown.phrase(n, T) }
        end
    end
end
table.sort(out, function(a, b)
    if a.days ~= b.days then return a.days < b.days end
    return a.title < b.title
end)
while #out > (limit or Countdown.MAX) do
    table.remove(out)
end
    return out
end

return Countdown
