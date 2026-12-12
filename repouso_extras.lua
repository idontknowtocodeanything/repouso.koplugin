--[[--
Dados extras da tela de repouso:
  * Stats      — tempo lido hoje, sequência de dias e tempo restante do livro
                 atual, a partir do banco do plugin Estatísticas do KOReader
  * Highlight  — um trecho grifado por dia, tirado dos livros do histórico
  * Countdown  — contagem regressiva (datas manuais + eventos marcados)

Tudo é opcional e tolerante a falhas: sem o banco, sem grifos ou sem datas,
a função devolve nil e a seção não aparece.
]]

local logger = require("logger")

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
local Stats = { _cache = nil, _cache_key = nil }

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
    local key = table.concat({ dayKey(now), math.floor(now / 600), tostring(opts.md5), tostring(opts.page) }, "|")
    if Stats._cache_key == key then return Stats._cache end
    local conn = openDb(opts.db_path)
    if not conn then return nil end
    local res = {}
    local ok, err = pcall(function()
        local today = startOfDay(now)
        res.today_secs = n(conn:rowexec(string.format(
            "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d", today)))
        local since = today - 400 * DAY
        local rows = conn:exec(string.format(
            "SELECT DISTINCT date(start_time, 'unixepoch', 'localtime') FROM page_stat_data WHERE start_time >= %d",
            since))
        local days = {}
        if rows and rows[1] then
            for _, d in ipairs(rows[1]) do days[tostring(d)] = true end
        end
        res.streak = Stats.streak(days, now)
        if opts.md5 and opts.page and opts.pages and opts.pages > opts.page then
            local md5 = tostring(opts.md5):gsub("[^%x]", "")
            local id = conn:rowexec(string.format("SELECT id FROM book WHERE md5 = '%s'", md5))
            if id then
                local total = n(conn:rowexec(string.format(
                    "SELECT sum(duration) FROM page_stat_data WHERE id_book = %d", n(id))))
                local pages_read = n(conn:rowexec(string.format(
                    "SELECT count(DISTINCT page) FROM page_stat_data WHERE id_book = %d", n(id))))
                if pages_read >= 5 and total > 0 then
                    res.left_secs = math.floor(total / pages_read * (opts.pages - opts.page))
                end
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
-- Contagem regressiva
---------------------------------------------------------------------------
local Countdown = {}

--- "DD-MM-AAAA" (também DD/MM/AAAA, DD.MM.AAAA) ou "AAAA-MM-DD" das versões
--- anteriores → epoch da meia-noite local, ou nil.
function Countdown.parseDate(s)
    s = tostring(s or "")
    local d, m, y = s:match("^%s*(%d%d?)[%-/%.](%d%d?)[%-/%.](%d%d%d%d)%s*$")
    if not d then
        y, m, d = s:match("^%s*(%d%d%d%d)%-(%d%d?)%-(%d%d?)%s*$")
    end
    if not y then return nil end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local t = os.time{ year = y, month = m, day = d, hour = 0, min = 0, sec = 0 }
    if os.date("*t", t).day ~= d then return nil end
    return t
end

--- Data no formato do plugin: DD-MM-AAAA.
function Countdown.formatDate(t)
    return os.date("%d-%m-%Y", t)
end

--- Dias inteiros entre hoje e `t` (0 = hoje).
function Countdown.daysUntil(t, now)
    local a = startOfDay(now) + 12 * 3600
    local b = startOfDay(t) + 12 * 3600
    return math.floor((b - a) / DAY + 0.5)
end

--- Remove a palavra-chave (ex.: "#contagem") de um título.
function Countdown.strip(text, keyword)
    if not text or not keyword or keyword == "" then return text end
    local esc = keyword:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    local out = text:gsub("%s*" .. esc .. "%s*", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return out
end

--[[--
Todas as contagens, da mais próxima para a mais distante.
`manual` = { {title=, date="AAAA-MM-DD"}, ... };
`tagged` = ocorrências de calendário já filtradas pela palavra-chave.
Cada item: { title, days, time, source = "manual"|"calendar", index (manual) }.
Com `include_past`, as datas que já passaram vêm no fim (days < 0).
]]
function Countdown.all(manual, tagged, keyword, now, include_past)
    now = now or os.time()
    local list, seen = {}, {}
    for i, m in ipairs(manual or {}) do
        local t = Countdown.parseDate(m.date)
        if t then
            local days = Countdown.daysUntil(t, now)
            if days >= 0 or include_past then
                table.insert(list, { title = m.title, days = days, time = t, source = "manual", index = i })
            end
        end
    end
    for _, ev in ipairs(tagged or {}) do
        local title = Countdown.strip(ev.summary, keyword)
        local days = Countdown.daysUntil(ev.start, now)
        local key = title .. "@" .. os.date("%Y%m%d", ev.start)
        if days >= 0 and not seen[key] then
            seen[key] = true
            table.insert(list, { title = title, days = days, time = ev.start, source = "calendar",
                calendar = ev.calendar, all_day = ev.all_day })
        end
    end
    table.sort(list, function(a, b)
        if (a.days < 0) ~= (b.days < 0) then return a.days >= 0 end
        if a.days ~= b.days then
            if a.days < 0 then return a.days > b.days end
            return a.days < b.days
        end
        return (a.title or "") < (b.title or "")
    end)
    return list
end

--- Próxima contagem (de hoje em diante) ou nil.
function Countdown.next(manual, tagged, keyword, now)
    return Countdown.all(manual, tagged, keyword, now)[1]
end

function Countdown.label(c)
    if not c then return nil end
    local title = c.title and c.title ~= "" and c.title or "Contagem"
    if c.days == 0 then return title .. " · é hoje" end
    if c.days == 1 then return title .. " · amanhã" end
    return string.format("%s · faltam %d dias", title, c.days)
end

return { Stats = Stats, Highlight = Highlight, Countdown = Countdown }
