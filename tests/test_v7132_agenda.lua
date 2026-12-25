-- 7.13.2: with little height, the panel agenda shows at least one appointment.
local T = require("testlib")
require("stubs")
local V = require("repouso_view")
local now = os.time{ year = 2026, month = 12, day = 11, hour = 9 }
local events = {}
for i = 1, 5 do events[i] = { start = now + i * 3600, finish = now + i * 3600 + 1800, summary = "Compromisso " .. i } end
local function ctx(o)
    local c = { mode = "standby", now = now, events = events, days_ahead = 7 }
    for k, v in pairs(o or {}) do c[k] = v end
    return c
end
local function marked(w)
    local n = 0
    local function walk(x)
        if type(x) ~= "table" then return end
        if tostring(x.text or ""):find("^Compromisso ") then n = n + 1 end
        for _, y in ipairs(x) do walk(y) end
    end
    walk(w)
    return n
end
local function texts(w)
    local t = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if x.text then t[#t + 1] = x.text end
        for _, y in ipairs(x) do walk(y) end
    end
    walk(w)
    return table.concat(t, "|"):gsub("[^%w%+| ]", "")
end

T.suite("agenda em pouca altura")
V.build(ctx{ books = {}, show_agenda = true }) -- resolves the fonts
local first, last, prev = nil, nil, 0
local ok_h, ok_mono = true, true
for h = 20, 320 do
    local g, shown = V._buildAgenda(ctx(), 528, h)
    if shown ~= marked(g) then ok_mono = false end
    if shown > 0 and g:getSize().h > h then ok_h = false end
    if shown == 1 and not first then first = h end
    if shown < prev then ok_mono = false end
    prev = shown
    last = shown
end
T.ok(first ~= nil, "um compromisso aparece em pouca altura")
T.ok(ok_h, "nunca passa da altura dada")
T.ok(ok_mono, "mais altura nunca mostra menos compromissos")
T.eq(last, 5, "com altura de sobra, todos")
local tight = texts((V._buildAgenda(ctx(), 528, first)))
T.ok(tight:gsub("|", ""):find("HOJE", 1, true), "apertada: o dia no rótulo")
T.ok(tight:find("+ 4 eventos", 1, true), "e quantos faltam")
local wide = texts((V._buildAgenda(ctx(), 528, 320)))
T.ok(wide:gsub("|", ""):find("HOJE", 1, true) and not wide:find("Hoje", 1, true), "7.26: com espaço também")

T.suite("livros encolhem")
local bk = { show_covers = true, compact_covers = true,
    current_book = { file = "/l/0", title = "A Estação das Chuvas", author_text = "Helena Prado", percent = 0.6, left_text = "faltam ~2 h" },
    books = { { file = "/l/1", title = "O Jardim de Inverno", author_text = "Clara Nunes Vale", reason = "Quero ler" } } }
local big = V.buildCompactBooks(ctx(bk), 528, 200)
bk.tight_books = true
local small = V.buildCompactBooks(ctx(bk), 528, 0)
T.ok(big and small and small:getSize().h < big:getSize().h, "formato apertado mais baixo")
T.ok(V.booksKey(ctx(bk), 528, 0) ~= V.booksKey(ctx{ show_covers = true, compact_covers = true, current_book = bk.current_book, books = bk.books }, 528, 0),
    "o cache separa os dois formatos")
