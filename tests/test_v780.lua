-- 7.8: menos telas (Dia, Livro, Destaque, Calendário), a migração dos modos
-- antigos, as faixas do Dia, o desenho único e o cartão do Bookshelf.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }

local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    for _, k in ipairs({ "widget", "child" }) do if type(w[k]) == "table" then texts(w[k], acc, seen) end end
    return acc
end
local function has(w, cls)
    local found, seen = false, {}
    local function walk(x)
        if found or type(x) ~= "table" or seen[x] then return end
        seen[x] = true
        if x.background ~= nil and x.dimen and x.dimen.h and x.dimen.h <= 3 and cls == "rule" then found = true return end
        for _, ch in ipairs(x) do walk(ch) end
    end
    walk(w)
    return found
end

T.suite("7.8: quatro famílias")
local fams = {}
for _, f in ipairs(Dashboard.MODE_FAMILIES) do fams[#fams + 1] = (f.name or f.key) .. "(" .. #f.modes .. ")" end
T.eq(table.concat(fams, " "), "Dia(2) Livro(2) focus(3) Calendário(1)", "Dia, Livro, Calendário e os três sem nome de família (7.26)")
local n = 0
for _, m in ipairs(Dashboard.MODES) do
    if not m.auto then
        n = n + 1
        local inside = false
        for _, f in ipairs(Dashboard.MODE_FAMILIES) do for _, k in ipairs(f.modes) do if k == m.key then inside = true end end end
        T.ok(inside, "modo numa família: " .. m.key)
    end
end
T.eq(n, 8, "oito variantes (eram doze modos)")
T.ok(Dashboard.MODE_BY_KEY.almanac == nil and Dashboard.MODE_BY_KEY.custom == nil, "Almanaque e Personalizado não são mais modos")
T.eq(Dashboard.modeFullName(Dashboard.MODE_BY_KEY.cover), "Livro · Só a capa", "nome com a família")
T.eq(Dashboard.modeFullName(Dashboard.MODE_BY_KEY.reading), "Livro", "família de nome igual: uma vez só")
local menu = plug:modeMenu("lock").sub_item_table_func()
local top = {}
for _, it in ipairs(menu) do top[#top + 1] = it.text or (it.text_func and it.text_func()) end
T.ok(#menu <= 11, "menu curto (" .. #menu .. " linhas)")
T.ok(table.concat(top, "|"):find("Seções do Dia com capas", 1, true) and not table.concat(top, "|"):find("Faixas do Dia em faixas", 1, true),
    "7.16: só as seções do modelo em uso")

T.suite("7.8: nomes antigos continuam valendo")
plug:setSetting("mode_lock", "almanac")
T.eq(plug:currentMode("lock"), "sheet", "almanac lido como Dia em faixas")
plug:setSetting("mode_lock", "custom")
T.eq(plug:currentMode("lock"), "full", "custom lido como Dia com capas")
T.ok(plug:applyMode("almanac", nil, "lock"), "applyMode(almanac) aceita")
T.eq(plug:getSetting("mode_lock"), "sheet", "e grava o nome novo")
T.ok(table.concat(plug:getSetting("day_lock") or {}, ","):find("almanac", 1, true), "com a faixa do sol e da lua ligada")
plug:setSetting("day_lock", nil)

T.suite("7.8: migração das configurações")
local function store(data)
    local st = { data = data }
    function st:readSetting(k) return self.data[k] end
    function st:saveSetting(k, v) self.data[k] = v end
    function st:delSetting(k) self.data[k] = nil end
    return st
end
Dashboard._pending_mode = nil
local st = store({ mode_lock = "almanac", mode_panel = "custom", custom_panel = { "agenda", "books" },
    auto_bands = { lock = { evening = "almanac" }, panel = { morning = "custom" } } })
Dashboard.migrateLater(st, 14)
T.eq(st.data.mode_lock, "sheet", "Almanaque → Dia em faixas")
T.eq(st.data.mode_panel, "full", "Personalizado → Dia com capas")
T.eq(table.concat(st.data.day_lock, ","), "weather,agenda,almanac,quote", "com as faixas do Almanaque")
T.eq(table.concat(st.data.custom_panel, ","), "agenda,books", "as seções escolhidas ficam")
T.eq(st.data.auto_bands.lock.evening, "sheet", "horários também")
T.eq(st.data.auto_bands.panel.morning, "full", "nas duas telas")
T.eq(st.data.mode_before_78.lock, "almanac", "guarda os modos de antes")
T.eq(Dashboard._pending_mode, "keep", "regrava os ajustes sem trocar de modo")
local snap = table.concat(st.data.day_lock, ",")
Dashboard.migrate78(st)
T.eq(table.concat(st.data.day_lock, ","), snap, "rodar de novo dá no mesmo")
T.eq(st.data.mode_before_78.lock, "almanac", "e não perde o de antes")
Dashboard._pending_mode = nil
local st2 = store({ mode_lock = "sheet", mode_panel = "sheet", sheet_quote = false })
Dashboard.migrateLater(st2, 14)
T.eq(table.concat(st2.data.day_lock, ","), "weather,agenda,tasks", "Folha sem o grifo continua sem ele")
T.eq(st2.data.mode_lock, "sheet", "Folha continua")
Dashboard._pending_mode = nil
T.eq(Dashboard.SETTINGS_VERSION, 19, "versão das configurações")
T.ok(plug:applyMode("keep"), "keep só regrava")

T.suite("7.8: o Dia em faixas")
local now = os.time{ year = 2026, month = 12, day = 22, hour = 7, min = 30 }
local function ctx(extra)
    local c = { now = now, mode = "screensaver", template = "sheet", locked_clock = "clock", show_agenda = true,
        weather = { current = { temp = 12.2, code = 2 }, daily = {} },
        events = { { start = now + 3600, finish = now + 7200, summary = "Reunião" },
                   { start = now, finish = now + 86400, all_day = true, summary = "Feriado municipal" } },
        sheet_tasks = { { title = "Tarefa um" }, { title = "Tarefa dois" }, total = 4 } }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
local ok, g = pcall(V._buildSheetTemplate, ctx(), 560, 740)
local all = ok and table.concat(texts(g), "|") or ""
T.ok(ok and all:find("Dia todo", 1, true) ~= nil and not all:find("|•|", 1, true), "compromisso de dia inteiro: \"Dia todo\"")
T.ok(all:find("+2", 1, true) ~= nil, "tarefas que não vieram: +2")
ok, g = pcall(V._buildSheetTemplate, ctx({ almanac = { moon = true }, sheet_book = { title = "Um livro de exemplo", percent = 0.42 } }), 560, 740)
all = ok and table.concat(texts(g), "|") or ""
T.ok(all:find("LUA", 1, true) ~= nil, "faixa do sol e da lua")
T.ok(all:find("Um livro de exemplo", 1, true) and all:find("42%", 1, true), "faixa do livro com a porcentagem")
ok, g = pcall(V._buildSheetTemplate, ctx({ news_headlines = { { title = "Manchete de exemplo", feed = "Jornal" } } }), 560, 740)
T.ok(ok and table.concat(texts(g), "|"):find("Manchete de exemplo", 1, true) ~= nil, "manchetes (do antigo Almanaque)")
local many = {}
for i = 1, 30 do many[i] = { start = now + i * 3600, finish = now + i * 3600 + 60, summary = "Evento " .. i } end
ok, g = pcall(V._buildSheetTemplate, ctx({ events = many, sheet_tasks = false }), 560, 500)
all = ok and table.concat(texts(g), "|") or ""
T.ok(ok and all:match("|%+%d+") ~= nil, "agenda cortada: +N")
T.ok(type(V.C.SECONDARY) ~= "nil" and not rawequal(V.C.SECONDARY, V.C.TEXT), "cinza secundário de verdade")
T.ok(V.tsize("label") < V.tsize("body") and V.tsize("body") < V.tsize("title") and V.tsize("title") < V.tsize("big") and V.tsize("big") < V.tsize("clock"), "cinco tamanhos em ordem")

T.suite("7.8: o contexto do Dia")
plug:applyMode("sheet", nil, "lock")
plug:setSetting("day_lock", { "weather", "agenda", "books", "almanac" })
plug:applyModes()
local c = plug:buildContext("screensaver")
T.eq(c.template, "sheet", "modelo do Dia")
T.ok(type(c.almanac) == "table", "faixa do sol e da lua ligada: dados vão")
T.ok(c.quote == nil, "grifo desligado: não vai")
plug:setSetting("day_lock", nil)
plug:applyMode("full")

T.suite("7.8: defeitos de texto")
local okm, mw = pcall(V._buildMonthTemplate or function() return nil end, { now = now, mode = "screensaver", events = { { start = now + 3600, summary = "Almoço" } } }, 560, 740)
if okm and mw then
    local seen, gap_ok = {}, false
    local function walk(x)
        if type(x) ~= "table" or seen[x] then return end
        seen[x] = true
        for k = 1, #x - 1 do if x[k] and x[k].dimen and x[k + 1] and x[k + 1].width and not x[k + 1].text then gap_ok = true end end
        for _, ch in ipairs(x) do walk(ch) end
    end
    walk(mw)
    T.ok(gap_ok, "Mês: um espaço de verdade entre a hora e o título")
else
    T.ok(false, "Mês: não montou: " .. tostring(mw))
end

T.suite("7.8: cartão do Bookshelf")
local BS = require("repouso_bookshelf")
local spec = assert(loadfile("bookshelf_modules/repouso_today.lua"))("bookshelf_modules")
T.eq(spec.category, "time", "no seletor, junto com o tempo")
T.eq(spec.pack, "Repouso", "no chip do Repouso")
local real_sum = BS.summary
local evs = { total = 7 }
for i = 1, 5 do evs[i] = { time = "1" .. i .. ":00", title = "Compromisso " .. i, day = "" } end
evs[1].time = ""
BS.summary = function() return { date = "terça-feira, 22 de dezembro", temp = "12°", desc = "Nublado", events = evs, tasks = { "Uma tarefa", total = 1 } } end
local fake = setmetatable({}, { __index = Dashboard })
local Font = require("ui/font")
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    sc = function(sv) return function(x) return math.max(1, math.floor(x * (sv or 100) / 100 + 0.5)) end end,
    face = function(size, sv) return Font:getFace("cfont", math.floor(size * (sv or 100) / 100)) end,
    plugin = function() return fake end,
}
local okc, card = pcall(spec.render, { width = 300, scale = 100, height = 150, card = { ink = "INK", muted = "MUTED" } })
local txt = okc and table.concat(texts(card), "|") or ""
T.ok(okc and txt:find("Dia todo", 1, true) ~= nil, "\"Dia todo\" no lugar do ponto")
T.ok(txt:match("|%+%d") ~= nil, "o que não cabe: +N")
T.ok(not has(card, "rule"), "sem traços dentro do cartão")
local okw, wcard = pcall(spec.render, { width = 600, scale = 100, height = 160, shape = "wide", card = {} })
local function side(w, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return false end
    seen[w] = true
    if w.align == "top" and #w >= 3 then return true end
    for _, c in ipairs(w) do if side(c, seen) then return true end end
    return false
end
T.ok(okw and side(wcard), "cartão largo: as listas ao lado")
local oks, scard = pcall(spec.render, { width = 300, scale = 100 })
local stxt = oks and table.concat(texts(scard), "|") or ""
T.ok(stxt:find("Compromisso 3", 1, true) and not stxt:find("Compromisso 5", 1, true), "sem altura nem limite: três por seção, para não passar da tela (7.12)")
package.loaded["lib/bookshelf_module_kit"] = nil
BS.summary = real_sum
