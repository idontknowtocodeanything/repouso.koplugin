--[[--
Brazilian national holidays, computed on the device (no network).

Fixed: Confraternização Universal, Tiradentes, Dia do Trabalho, Independência,
Nossa Senhora Aparecida, Finados, Proclamação da República, Consciência Negra
and Natal. Movable (from Easter): Carnaval, Sexta-feira Santa and Corpus
Christi (Carnaval and Corpus Christi are optional holidays, but almost
everywhere stops).
]]

local Holidays = {}

local FIXED = {
    { 1, 1, "Confraternização Universal" },
    { 4, 21, "Tiradentes" },
    { 5, 1, "Dia do Trabalho" },
    { 9, 7, "Independência do Brasil" },
    { 10, 12, "Nossa Senhora Aparecida" },
    { 11, 2, "Finados" },
    { 11, 15, "Proclamação da República" },
    { 11, 20, "Dia da Consciência Negra" },
    { 12, 25, "Natal" },
}

--[[ Fixed state holidays (best-effort list: only fixed, well-established
     dates; states with a movable or uncertain holiday are left out and can
     use the feriados.txt file). ]]
local STATES = {
    AC = { { 1, 23, "Dia do Evangélico" }, { 6, 15, "Aniversário do Acre" },
           { 9, 5, "Dia da Amazônia" }, { 11, 17, "Tratado de Petrópolis" } },
    AL = { { 6, 24, "São João" }, { 6, 29, "São Pedro" }, { 9, 16, "Emancipação de Alagoas" } },
    AM = { { 9, 5, "Elevação do Amazonas" } },
    AP = { { 3, 19, "São José" }, { 9, 13, "Criação do Amapá" } },
    BA = { { 7, 2, "Independência da Bahia" } },
    CE = { { 3, 19, "São José" }, { 3, 25, "Data Magna do Ceará" } },
    DF = { { 11, 30, "Dia do Evangélico" } },
    MA = { { 7, 28, "Adesão do Maranhão" } },
    MS = { { 10, 11, "Criação de Mato Grosso do Sul" } },
    PA = { { 8, 15, "Adesão do Pará" } },
    PB = { { 8, 5, "Fundação da Paraíba" } },
    PE = { { 3, 6, "Revolução Pernambucana" } },
    PI = { { 10, 19, "Dia do Piauí" } },
    PR = { { 12, 19, "Emancipação do Paraná" } },
    RJ = { { 4, 23, "São Jorge" } },
    RN = { { 10, 3, "Mártires de Cunhaú e Uruaçu" } },
    RO = { { 1, 4, "Criação de Rondônia" }, { 6, 18, "Dia do Evangélico" } },
    RR = { { 10, 5, "Criação de Roraima" } },
    RS = { { 9, 20, "Revolução Farroupilha" } },
    SC = { { 8, 11, "Dia do Estado", sunday = true } }, -- 7.31: on a weekday or Saturday, moves to Sunday
    SE = { { 7, 8, "Emancipação de Sergipe" } },
    SP = { { 7, 9, "Revolução Constitucionalista" } },
    TO = { { 9, 8, "Nossa Senhora da Natividade" }, { 10, 5, "Criação do Tocantins" } },
}

--- State codes with known holidays, in order.
function Holidays.states()
    local out = {}
    for uf in pairs(STATES) do out[#out + 1] = uf end
    table.sort(out)
    return out
end

--[[ feriados.txt: one date per line, "DD/MM Nome" (every year) or
     "DD/MM/AAAA Nome" (that year only). Lines with # are comments. ]]
function Holidays.parseCustom(text)
    local out = {}
    for raw in tostring(text or ""):gmatch("[^\r\n]+") do
        local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local d, m, rest = line:match("^(%d%d?)/(%d%d?)(.*)$")
            d, m = tonumber(d), tonumber(m)
            if d and m and m >= 1 and m <= 12 and d >= 1 and d <= 31 then
                local y, name = rest:match("^/(%d%d%d%d)%s*(.*)$")
                if not y then name = rest:gsub("^%s+", "") end
                name = (name or ""):gsub("^[-–:]%s*", "")
                if name == "" then name = "Feriado" end
                if #name > 60 then name = name:sub(1, 60):gsub("[\192-\255][\128-\191]*$", "") end -- whole character
                out[#out + 1] = { m, d, name, tonumber(y) }
            end
        end
        if #out >= 200 then break end
    end
    return out
end

-- reread only when the file changes (the screen is built every minute)
local custom_memo = {}
function Holidays.loadCustom(dir)
    if not dir then return {} end
    local path = dir .. "/feriados.txt"
    -- 6.0: on lock, the last read (also "there is no file")
    local Safe = require("repouso_safe")
    if Safe.locking and custom_memo.path == path and Safe.unchanged(path, custom_memo.gen) then
        return custom_memo.list
    end
    Safe.lockMiss("feriados")
    custom_memo.gen = Safe.gen
    local okl, lfs = pcall(require, "libs/libkoreader-lfs")
    if not okl then okl, lfs = pcall(require, "lfs") end
    local attr = okl and lfs.attributes(path) or nil
    if not attr then
        custom_memo.path, custom_memo.stamp, custom_memo.list = path, false, {}
        return {}
    end
    local stamp = tostring(attr.modification) .. ":" .. tostring(attr.size)
    if custom_memo.path == path and custom_memo.stamp == stamp then return custom_memo.list end
    local f = io.open(path, "r")
    if not f then return {} end
    local text = f:read("*a") or ""
    f:close()
    local list = Holidays.parseCustom(text:sub(1, 20000))
    custom_memo.path, custom_memo.stamp, custom_memo.list = path, stamp, list
    return list
end

--- Easter Sunday (Meeus/Jones/Butcher algorithm): month, day.
function Holidays.easter(y)
    local a = y % 19
    local b, c = math.floor(y / 100), y % 100
    local d, e = math.floor(b / 4), b % 4
    local f = math.floor((b + 8) / 25)
    local g = math.floor((b - f + 1) / 3)
    local h = (19 * a + b - d - g + 15) % 30
    local i, k = math.floor(c / 4), c % 4
    local l = (32 + 2 * e + 2 * i - h - k) % 7
    local m = math.floor((a + 11 * h + 22 * l) / 451)
    local month = math.floor((h + l - 7 * m + 114) / 31)
    local day = ((h + l - 7 * m + 114) % 31) + 1
    return month, day
end

local function midnight(y, m, d)
    return os.time{ year = y, month = m, day = d, hour = 0, min = 0, sec = 0 }
end

-- day relative to Easter, always at local midnight (no daylight saving error)
local function fromEaster(y, offset)
    local m, d = Holidays.easter(y)
    local t = os.date("*t", os.time{ year = y, month = m, day = d + offset, hour = 12 })
    return midnight(t.year, t.month, t.day)
end

local function valid(y, m, d)
    local t = os.date("*t", os.time{ year = y, month = m, day = d, hour = 12 })
    return t.month == m and t.day == d
end

--- Holidays of a year: list of { start, name } in order.
--- opts: { state = "SP", custom = parseCustom list }
function Holidays.year(y, opts)
    opts = opts or {}
    local list, seen = {}, {}
    local function add(m, d, name)
        if not valid(y, m, d) then return end
        local k = m * 100 + d
        if seen[k] then return end
        seen[k] = true
        list[#list + 1] = { start = midnight(y, m, d), name = name }
    end
    for _, f in ipairs(FIXED) do add(f[1], f[2], f[3]) end
    for _, f in ipairs(STATES[opts.state or ""] or {}) do
        local m, d = f[1], f[2]
        if f.sunday then
            local wday = os.date("*t", os.time{ year = y, month = m, day = d, hour = 12 }).wday
            local t = os.date("*t", os.time{ year = y, month = m, day = d + (8 - wday) % 7, hour = 12 })
            m, d = t.month, t.day
        end
        add(m, d, f[3])
    end
    for _, f in ipairs(opts.custom or {}) do
        if not f[4] or f[4] == y then add(f[1], f[2], f[3]) end
    end
    list[#list + 1] = { start = fromEaster(y, -48), name = "Carnaval" }
    list[#list + 1] = { start = fromEaster(y, -47), name = "Carnaval" }
    list[#list + 1] = { start = fromEaster(y, -2), name = "Sexta-feira Santa" }
    list[#list + 1] = { start = fromEaster(y, 60), name = "Corpus Christi" }
    table.sort(list, function(a, b) return a.start < b.start end)
    return list
end

--- Holidays touching the period [from, to], as all-day events.
function Holidays.between(from, to, opts)
    local out = {}
    local y1, y2 = tonumber(os.date("%Y", from)), tonumber(os.date("%Y", to))
    if not y1 or not y2 or y2 < y1 or y2 - y1 > 2 then return out end
    for y = y1, y2 do
        for _, h in ipairs(Holidays.year(y, opts)) do
            local t = os.date("*t", h.start)
            local finish = midnight(t.year, t.month, t.day + 1)
            if finish > from and h.start <= to then
                out[#out + 1] = { summary = h.name, start = h.start, finish = finish, all_day = true,
                    calendar = "Feriado", is_holiday = true }
            end
        end
    end
    return out
end

--- Removes holidays the calendar already brings (same day and similar title).
function Holidays.missing(holidays, events, norm)
    if not events or #events == 0 then return holidays end
    local by_day = {}
    for _, e in ipairs(events) do
        if e.start then
            local k = os.date("%Y%m%d", e.start)
            by_day[k] = by_day[k] or {}
            table.insert(by_day[k], norm(e.summary))
        end
    end
    local out = {}
    for _, h in ipairs(holidays) do
        local name, dup = norm(h.summary), false
        for _, t in ipairs(by_day[os.date("%Y%m%d", h.start)] or {}) do
            if t ~= "" and (t:find(name, 1, true) or name:find(t, 1, true)) then dup = true break end
        end
        if not dup then out[#out + 1] = h end
    end
    return out
end

return Holidays
