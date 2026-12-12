--[[--
Feriados nacionais do Brasil, calculados no aparelho (sem rede).

Fixos: Confraternização Universal, Tiradentes, Dia do Trabalho, Independência,
Nossa Senhora Aparecida, Finados, Proclamação da República, Consciência Negra
e Natal. Móveis (a partir da Páscoa): Carnaval, Sexta-feira Santa e Corpus
Christi (Carnaval e Corpus Christi são pontos facultativos, mas quase todo
lugar para).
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

--- Domingo de Páscoa (algoritmo de Meeus/Jones/Butcher): mês, dia.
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

-- dia relativo à Páscoa, sempre à meia-noite local (sem erro de horário de verão)
local function fromEaster(y, offset)
    local m, d = Holidays.easter(y)
    local t = os.date("*t", os.time{ year = y, month = m, day = d + offset, hour = 12 })
    return midnight(t.year, t.month, t.day)
end

--- Feriados de um ano: lista de { start, name } em ordem.
function Holidays.year(y)
    local list = {}
    for _, f in ipairs(FIXED) do list[#list + 1] = { start = midnight(y, f[1], f[2]), name = f[3] } end
    list[#list + 1] = { start = fromEaster(y, -48), name = "Carnaval" }
    list[#list + 1] = { start = fromEaster(y, -47), name = "Carnaval" }
    list[#list + 1] = { start = fromEaster(y, -2), name = "Sexta-feira Santa" }
    list[#list + 1] = { start = fromEaster(y, 60), name = "Corpus Christi" }
    table.sort(list, function(a, b) return a.start < b.start end)
    return list
end

--- Feriados que tocam o período [from, to], como eventos de dia todo.
function Holidays.between(from, to)
    local out = {}
    local y1, y2 = tonumber(os.date("%Y", from)), tonumber(os.date("%Y", to))
    if not y1 or not y2 or y2 < y1 or y2 - y1 > 2 then return out end
    for y = y1, y2 do
        for _, h in ipairs(Holidays.year(y)) do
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

--- Tira os feriados que o calendário já traz (mesmo dia e título parecido).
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
