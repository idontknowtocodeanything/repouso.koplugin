--[[--
Dados extras da tela de repouso:
  * Stats      — tempo lido hoje, sequência de dias e tempo restante do livro
                 atual, a partir do banco do plugin Estatísticas do KOReader
  * Highlight  — um trecho grifado por dia, tirado dos livros do histórico

Tudo é opcional e tolerante a falhas: sem o banco, sem grifos ou sem datas,
a função devolve nil e a seção não aparece.
]]

local logger = require("logger")
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local DAY = 86400

local function startOfDay(t)
    local d = os.date("*t", t or os.time())
    d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
    return os.time(d)
end

local function dayKey(t) return os.date("%Y-%m-%d", t or os.time()) end

---------------------------------------------------------------------------
-- Estatísticas de leitura
---------------------------------------------------------------------------
local Stats = { _cache = nil, _cache_key = nil, _books = {} }

function Stats.dbPath()
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok then return nil end
    return DataStorage:getSettingsDir() .. "/statistics.sqlite3"
end

local function openDb(path)
    path = path or Stats.dbPath()
    if not path then return nil end
    local f = io.open(path, "rb")
    if not f then return nil end
    f:close()
    local ok, SQ3 = pcall(require, "lua-ljsqlite3/init")
    if not ok or type(SQ3) ~= "table" then return nil end
    local ok2, conn = pcall(SQ3.open, path, "ro")
    if not ok2 or not conn then
        ok2, conn = pcall(SQ3.open, path)
    end
    if ok2 and conn then return conn end
    return nil
end

local function n(v)
    v = tonumber(v)
    return v or 0
end

-- Sequência de dias seguidos com leitura, a partir de hoje (ou ontem, se
-- ainda não houve leitura hoje). `days` = conjunto { ["AAAA-MM-DD"] = true }.
function Stats.streak(days, now)
    now = now or os.time()
    local t = startOfDay(now) + 12 * 3600 -- meio-dia evita bordas de DST
    if not days[dayKey(t)] then t = t - DAY end
    local count = 0
    while days[dayKey(t)] do
        count = count + 1
        t = t - DAY
    end
    return count
end

--[[--
Lê as estatísticas. `md5` (opcional) = partial_md5_checksum do livro atual,
`page`/`pages` para estimar o tempo restante.
Retorna { today_secs, streak, left_secs } ou nil.
]]
function Stats.get(opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local day = dayKey(now)
    local key = table.concat({ day, math.floor(now / 600), tostring(opts.md5), tostring(opts.page) }, "|")
    if Stats._cache_key == key then return Stats._cache end
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    -- O que só muda uma vez por dia (dias com leitura, soma das 2 semanas
    -- anteriores) e o total de cada livro ficam guardados: no bloqueio sobra
    -- uma consulta curta (o tempo de hoje), em vez de varrer 400 dias.
    if not Stats._day or Stats._day.key ~= day or Stats._day.db ~= opts.db_path then
        Stats._day, Stats._books = nil, {}
    end
    local res = {}
    local ok, err = pcall(function()
        local today = startOfDay(now)
        res.today_secs = n(conn:rowexec(string.format(
            "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d", today)))
        local d = Stats._day
        if not d then
            local rows = conn:exec(string.format(
                "SELECT DISTINCT date(start_time, 'unixepoch', 'localtime') FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
                today - 400 * DAY, today))
            local days = {}
            if rows and rows[1] then
                for _, dd in ipairs(rows[1]) do days[tostring(dd)] = true end
            end
            local before = n(conn:rowexec(string.format(
                "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
                today - 14 * DAY, today)))
            d = { key = day, db = opts.db_path, days = days, before = before }
            Stats._day = d
        end
        local days = {}
        for k in pairs(d.days) do days[k] = true end
        if res.today_secs > 0 then days[day] = true end
        res.streak = Stats.streak(days, now)
        -- ritmo: média diária das últimas 2 semanas (para "termina em ~N dias")
        res.avg_daily_secs = math.floor((d.before + res.today_secs) / 14)
        if opts.md5 and opts.page and opts.pages and opts.pages > opts.page then
            local md5 = tostring(opts.md5):gsub("[^%x]", "")
            local b = Stats._books[md5]
            if not b or now - b.at > 1800 then
                b = { at = now }
                local id = conn:rowexec(string.format("SELECT id FROM book WHERE md5 = '%s'", md5))
                if id then
                    b.total = n(conn:rowexec(string.format(
                        "SELECT sum(duration) FROM page_stat_data WHERE id_book = %d", n(id))))
                    b.pages_read = n(conn:rowexec(string.format(
                        "SELECT count(DISTINCT page) FROM page_stat_data WHERE id_book = %d", n(id))))
                end
                Stats._books[md5] = b
            end
            if b.pages_read and b.pages_read >= 5 and b.total > 0 then
                res.left_secs = math.floor(b.total / b.pages_read * (opts.pages - opts.page))
            end
        end
    end)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("Repouso: estatísticas:", err)
        return nil
    end
    Stats._cache, Stats._cache_key = res, key
    return res
end

--- Minutos lidos em cada um dos últimos 7 dias (o último é hoje):
--- { days = { { day = epoch, secs = n }, ... }, total, best } ou nil.
function Stats.week(opts)
    opts = opts or {}
    local now = opts.now or os.time()
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    local res
    local ok, err = pcall(function()
        local first = startOfDay(now) - 6 * DAY
        local rows = conn:exec(string.format(
            "SELECT date(start_time, 'unixepoch', 'localtime'), sum(duration) FROM page_stat_data"
            .. " WHERE start_time >= %d GROUP BY 1", first))
        local by_day = {}
        if rows and rows[1] then
            for i, d in ipairs(rows[1]) do by_day[tostring(d)] = n(rows[2] and rows[2][i]) end
        end
        res = { days = {}, total = 0, best = 0 }
        for i = 0, 6 do
            local t = startOfDay(first + i * DAY + 12 * 3600)
            local secs = by_day[dayKey(t)] or 0
            res.days[#res.days + 1] = { day = t, secs = secs }
            res.total = res.total + secs
            if secs > res.best then res.best = secs end
        end
    end)
    pcall(conn.close, conn)
    if not ok then
        logger.warn("Repouso: semana de leitura:", err)
        return nil
    end
    return res
end

--- Dias para terminar o livro no ritmo atual (nil se não há dados).
function Stats.daysToFinish(left_secs, avg_daily_secs)
    if not left_secs or not avg_daily_secs or avg_daily_secs < 300 then return nil end
    return math.max(1, math.ceil(left_secs / avg_daily_secs))
end

--- Texto da meta diária: "18 de 30 min hoje" / "meta de 30 min cumprida".
function Stats.goalText(today_secs, goal_min)
    goal_min = tonumber(goal_min) or 0
    if goal_min <= 0 then return nil end
    local done = math.floor((today_secs or 0) / 60)
    if done >= goal_min then return string.format(T("meta de %d min cumprida"), goal_min) end
    return string.format(T("%d de %d min hoje"), done, goal_min)
end

--- "1 h 25 min", "40 min", "< 1 min".
function Stats.formatDuration(secs)
    secs = math.floor(secs or 0)
    if secs < 60 then return "< 1 min" end
    local h = math.floor(secs / 3600)
    local m = math.floor((secs % 3600) / 60)
    if h == 0 then return string.format("%d min", m) end
    if m == 0 or h >= 10 then return string.format("%d h", h) end
    return string.format("%d h %02d", h, m)
end

---------------------------------------------------------------------------
-- Trecho grifado do dia
---------------------------------------------------------------------------
local Highlight = { _day = nil, _value = nil }

local function cleanText(t)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #t < 25 or #t > 320 then return nil end
    return t
end

--- Textos grifados guardados no .sdr de um livro.
function Highlight.fromDocSettings(ds)
    local out = {}
    local ann = ds:readSetting("annotations")
    if type(ann) == "table" then
        for _, a in ipairs(ann) do
            -- anotações com `pos0` são grifos; as outras são marcadores
            if type(a) == "table" and (a.pos0 or a.drawer) then
                local t = cleanText(a.text)
                if t then table.insert(out, t) end
            end
        end
    end
    if #out == 0 then
        local hl = ds:readSetting("highlight")
        if type(hl) == "table" then
            for _, page in pairs(hl) do
                if type(page) == "table" then
                    for _, h in ipairs(page) do
                        local t = type(h) == "table" and cleanText(h.text)
                        if t then table.insert(out, t) end
                    end
                end
            end
        end
    end
    return out
end

--[[--
Escolhe o trecho do dia entre os livros do histórico.
`history` = { {file=...}, ... }, `getMeta(file)` → { title, author_text }.
Retorna { text, title, author } ou nil. Fica em cache até a meia-noite.
]]
function Highlight.today(history, getMeta, dailyPick, force)
    local today = dayKey()
    if not force and Highlight._day == today then return Highlight._value end
    local ok, DocSettings = pcall(require, "docsettings")
    if not ok then return nil end
    local pool = {}
    for i, h in ipairs(history or {}) do
        if i > 25 then break end
        local okd, ds = pcall(DocSettings.open, DocSettings, h.file)
        if okd and ds then
            local okh, texts = pcall(Highlight.fromDocSettings, ds)
            if okh then
                for _, t in ipairs(texts) do table.insert(pool, { text = t, file = h.file }) end
            end
            if ds.close then pcall(ds.close, ds) end
        end
    end
    local pick = dailyPick(pool, 7)
    local value
    if pick then
        local meta = getMeta and getMeta(pick.file) or {}
        value = { text = pick.text, title = meta.title, author = meta.author_text, file = pick.file }
    end
    Highlight._day, Highlight._value = today, value
    return value
end

function Highlight.invalidate() Highlight._day = nil end

---------------------------------------------------------------------------
-- Agenda: resumo do dia, lembrete e filtro "só hoje"
---------------------------------------------------------------------------
local Agenda = {}

--- Eventos de hoje ainda não terminados.
function Agenda.today(events, now)
    now = now or os.time()
    local d = os.date("*t", now)
    local tomorrow = os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 }
    local out = {}
    for _, e in ipairs(events or {}) do
        if e.start < tomorrow and math.max(e.finish or e.start, e.start + 1) > now then
            out[#out + 1] = e
        end
    end
    return out
end

--- "3 eventos hoje · próximo 14:00 Reunião" (nil sem eventos hoje).
function Agenda.todayLine(events, now)
    now = now or os.time()
    local list = Agenda.today(events, now)
    if #list == 0 then return nil end
    local count = #list == 1 and T("1 evento hoje") or string.format(T("%d eventos hoje"), #list)
    local nxt
    for _, e in ipairs(list) do
        if not e.all_day and e.start >= now then nxt = e break end
    end
    if not nxt then
        for _, e in ipairs(list) do
            if not e.all_day then
                local left = (e.finish or 0) - now
                local ends = ""
                if left > 0 and left <= 3600 then
                    ends = string.format(T(" (termina em %d min)"), math.max(1, math.ceil(left / 60)))
                elseif left > 3600 then
                    ends = T(" (até ") .. os.date("%H:%M", e.finish) .. ")"
                end
                return string.format(T("%s · agora: %s%s"), count, e.summary or "", ends)
            end
        end
        return count .. T(" (dia todo)")
    end
    return string.format(T("%s · próximo %s %s"), count, os.date("%H:%M", nxt.start), nxt.summary or "")
end

--- Lembrete de um evento com hora que começa em até `minutes` minutos.
function Agenda.reminder(events, now, minutes)
    now = now or os.time()
    minutes = tonumber(minutes) or 15
    if minutes <= 0 then return nil end
    for _, e in ipairs(events or {}) do
        if not e.all_day and e.start >= now and e.start - now <= minutes * 60 then
            local m = math.max(1, math.ceil((e.start - now) / 60))
            local txt = string.format("Em %d min · %s", m, e.summary or "")
            if e.location and e.location ~= "" then txt = txt .. " · " .. e.location end
            return txt, e
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Contagem regressiva: "Viagem · faltam 12 dias"
-- Linhas "DD/MM/AAAA Nome" (uma vez) ou "DD/MM Nome" (todo ano).
---------------------------------------------------------------------------
local Countdown = {}

function Countdown.parse(text)
    local out = {}
    for raw in tostring(text or ""):gmatch("[^\r\n]+") do
        local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local d, m, rest = line:match("^(%d%d?)[/%-.](%d%d?)(.*)$")
            local y
            if rest then
                local yy, rest2 = rest:match("^[/%-.](%d%d%d%d)(.*)$")
                if yy then y, rest = tonumber(yy), rest2 end
                local name = rest:gsub("^[%s%-–—:]+", ""):gsub("%s+$", "")
                d, m = tonumber(d), tonumber(m)
                if d >= 1 and d <= 31 and m >= 1 and m <= 12 and name ~= "" then
                    local t = os.time{ year = y or 2000, month = m, day = d, hour = 12 }
                    local back = os.date("*t", t)
                    if back.day == d and back.month == m then
                        out[#out + 1] = { day = d, month = m, year = y, name = name }
                    end
                end
            end
        end
    end
    return out
end

--- "20/01/2027 Viagem" ou "15/03 Aniversário" (o inverso de parse).
function Countdown.format(item)
    if item.year then
        return string.format("%02d/%02d/%04d %s", item.day, item.month, item.year, item.name)
    end
    return string.format("%02d/%02d %s", item.day, item.month, item.name)
end

--- Data (meio-dia local) da próxima ocorrência a partir de hoje, ou nil (já passou).
function Countdown.dateOf(item, now)
    local today = startOfDay(now)
    local y = item.year or os.date("*t", now).year
    local t = os.time{ year = y, month = item.month, day = item.day, hour = 12 }
    if t < today then
        if item.year then return nil end
        t = os.time{ year = y + 1, month = item.month, day = item.day, hour = 12 }
    end
    return t
end

--- Dias até a data (0 = hoje).
function Countdown.daysTo(item, now)
    local t = Countdown.dateOf(item, now)
    if not t then return nil end
    return math.floor((startOfDay(t) - startOfDay(now)) / DAY + 0.5)
end

function Countdown.text(item, now)
    local days = Countdown.daysTo(item, now)
    if not days then return nil end
    if days == 0 then return item.name .. " · é hoje" end
    if days == 1 then return item.name .. " · amanhã" end
    return string.format("%s · faltam %d dias", item.name, days)
end

--- As próximas (mais perto primeiro), sem as que já passaram.
function Countdown.upcoming(list, now)
    local out = {}
    for _, it in ipairs(list or {}) do
        local dd = Countdown.daysTo(it, now)
        if dd then out[#out + 1] = { item = it, days = dd } end
    end
    table.sort(out, function(a, b)
        if a.days ~= b.days then return a.days < b.days end
        return a.item.name < b.item.name
    end)
    return out
end

--- Texto da mais próxima (só se faltar até `within` dias; nil = sem limite).
function Countdown.nearestText(list, now, within)
    local up = Countdown.upcoming(list, now)
    local first = up[1]
    if not first or (within and first.days > within) then return nil end
    return Countdown.text(first.item, now)
end

return { Stats = Stats, Highlight = Highlight, Agenda = Agenda, Countdown = Countdown }
