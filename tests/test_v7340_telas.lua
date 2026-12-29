-- 7.34: the drawing of the optional tabs Recipes and Games.
local T = require("testlib")
require("stubs")
local View = require("repouso_view")
local Tabs = require("repouso_view_tabs")
local Style = require("repouso_style")
require("repouso_i18n").setLanguage("pt")

local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc) end
    return acc
end
--- Builds the whole page; returns its texts and the areas by action.
local function page(name, data, extra)
    local ctx = { mode = "standby", page = name, now = os.time{ year = 2026, month = 12, day = 11, hour = 10 }, events = {},
        pages = { "today", "recipes", "games" }, tab_data = data and { [name] = data } }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    local w, hits = View.build(ctx)
    return table.concat(texts(w), "|"), hits or w.repouso_hits or {}
end
local function count(hits, key, small)
    local n, first = 0, nil
    for _, h in ipairs(hits) do
        if h.action and h.action[key] ~= nil then
            n, first = n + 1, first or h.action[key]
            if small and h:getSize().h < Style.touchMin() then small.bad = true end
        end
    end
    return n, first
end
local LONG = "Arroz de forno com frango desfiado, milho e queijo por cima de tudo, do caderno de receitas da casa"
local function recipes(n, started, cloud)
    local rows = {}
    for i = 1, n do rows[i] = { id = "r" .. i, title = i % 2 == 0 and LONG or "Sopa " .. i, note = i == 1 and "40 min" or nil, cook = i <= (started or 0) } end
    return { rows = rows, started = started or 0, sort = "recent", cloud = cloud }
end
local function games(n, store)
    local rows = {}
    for i = 1, n do rows[i] = { key = "g" .. i, title = "Jogo " .. i, icon = "numeros", note = i == 1 and "último" or nil } end
    return { rows = rows, store = store }
end

--- Goes through the sheets: how many times each `key` shows, how many sheets; checks the arrows.
local function walk(name, data, key, small)
    local seen, sheets = {}, 0
    for p = 1, 60 do
        local s, hits = page(name, data, { tab_page = p })
        local at, all = s:match("(%d+) / (%d+)")
        if p > 1 and tonumber(at) ~= p then break end
        sheets = p
        count(hits, key, small); count(hits, "tab_page", small)
        for _, h in ipairs(hits) do if h.action[key] then seen[h.action[key]] = (seen[h.action[key]] or 0) + 1 end end
        local arrows = (p > 1 and 1 or 0) + (p < (tonumber(all) or 1) and 1 or 0)
        T.eq(count(hits, "tab_page"), arrows, name .. ": setas da folha " .. p)
        if not at then break end
    end
    local once = true
    for _, r in ipairs(data.rows) do once = once and seen[r.id or r.key] == 1 end
    return once, sheets
end

T.suite("7.34: aba Receitas")
local small = {}
local s, hits = page("recipes", recipes(0))
T.ok(s:find("Envie a primeira receita pelo celular.", 1, true) and not s:find("⇅", 1, true), "vazia: explica")
T.ok(count(hits, "recipes_receive") == 1 and count(hits, "recipes_sync") == 0, "vazia: um só Receber do celular")
T.eq(count(select(2, page("recipes", recipes(0, 0, true))), "recipes_sync"), 1, "vazia com nuvem: Sincronizar")
s, hits = page("recipes", recipes(3))
T.ok(s:find("Sopa 1", 1, true) and s:find("40 min", 1, true) and s:find("recentes ⇅", 1, true), "nome, tempo e ordem")
T.ok(not s:find("CONTINUAR", 1, true) and not s:find("▸", 1, true) and not s:find("Sincronizar", 1, true) and not s:find(" / ", 1, true),
    "sem começadas, sem nuvem, sem setas")
T.ok(count(hits, "recipe") == 3 and count(hits, "recipes_sort", small) == 1 and count(hits, "recipes_receive", small) == 1, "toques")
s, hits = page("recipes", recipes(4, 2, true))
T.ok(s:find("CONTINUAR|.*▸|Sopa 1.*OUTRAS|.*Sopa 3") and select(2, s:gsub("▸", "")) == 2, "as começadas em cima")
local cook = {}
for _, h in ipairs(hits) do if h.action.recipe then cook[#cook + 1] = tostring(h.action.cook) end end
T.eq(table.concat(cook, " "), "true true false false", "o toque vai ao passo só nas começadas")
T.eq(count(hits, "recipes_sync", small), 1, "com nuvem: Sincronizar")
s = page("recipes", recipes(2, 2))
T.ok(s:find("CONTINUAR", 1, true) and not s:find("OUTRAS", 1, true), "todas começadas: sem Outras")
local by_name = recipes(2)
by_name.sort = "name"
T.ok(page("recipes", by_name):find("por nome ⇅", 1, true), "ordem por nome")
local once, sheets = walk("recipes", recipes(40, 2, true), "recipe", small)
T.ok(once and sheets > 1, "40 receitas: cada uma em uma folha só (" .. sheets .. ")")
T.ok(page("recipes", recipes(40, 2, true), { tab_page = 99 }):find(sheets .. " / " .. sheets, 1, true), "folha além do fim: a última")
T.ok(page("recipes"):find("Não deu para abrir as receitas.", 1, true), "sem dados: avisa")

T.suite("7.34: aba Jogos")
s, hits = page("games", games(2))
T.ok(s:find("Jogo 1", 1, true) and s:find("último", 1, true) and not s:find(" / ", 1, true), "dois jogos, sem setas")
T.ok(count(hits, "game", small) == 2 and count(hits, "games_choose", small) == 1 and count(hits, "games_store") == 0, "toques")
s, hits = page("games", games(2, true))
T.ok(s:find("Mais jogos no Storefront ›", 1, true) and count(hits, "games_store", small) == 1, "com Storefront")
once, sheets = walk("games", games(25, true), "game", small)
T.ok(once and sheets > 1, "25 jogos: cada um em uma folha só (" .. sheets .. ")")
T.ok(not small.bad, "linhas, botões e setas de 54 px ou mais")

T.suite("7.34: cabe na altura da página")
local function fits(label)
    local bad = {}
    for _, started in ipairs({ 0, 1 }) do
        for _, height in ipairs({ 300, 420, 560 }) do
            for _, k in ipairs({ 1, 5, 40 }) do
                local a = Tabs.recipes({ tab_data = { recipes = recipes(k, started, true) } }, 520, height):getSize()
                local b = Tabs.games({ tab_data = { games = games(k, true) } }, 520, height):getSize()
                if a.h > height or b.h > height or a.w > 520 or b.w > 520 then bad[#bad + 1] = height .. "/" .. k end
            end
        end
    end
    T.ok(#bad == 0, label .. " " .. table.concat(bad, " "))
end
fits("letra normal")
Style.setScale("large"); View.font_scale = 1.12
fits("letra maior")
Style.setScale(nil); View.font_scale = 1

T.suite("7.34: Folha do painel: TAREFAS com a conta, sem o nome do grupo")
local function sheet(total)
    local list = { total = total, group = {} }
    for i = 1, 2 do list[i], list.group[i] = { title = "Tarefa " .. i }, "Para hoje" end
    return (page("today", nil, { template = "sheet", sheet_tasks = list }))
end
s = sheet(2)
T.ok(s:find("TAREFAS · PARA HOJE", 1, true), "todas na tela: com o grupo")
s = sheet(9)
T.ok(s:find("TAREFAS", 1, true) and s:find("+7", 1, true) and not s:find("PARA HOJE", 1, true), "com +7: só TAREFAS")

T.suite("7.34: título longo do capítulo na Leitura")
local function title(n) return (("Onde o vento guarda as cartas que ninguém lembrou de abrir no outono "):rep(4):sub(1, n):gsub("[\128-\255]*%s*$", "")) end
local function people()
    return { { name = "Ana Prado", desc = "a vizinha" }, { name = "Bento", desc = "o carteiro" }, { name = "Clara", desc = "a irmã" } }
end
--- The Reading sleep screen: its texts, counted by whole text.
local function reading(book, extra)
    local ctx = { mode = "screensaver", template = "reading", now = os.time{ year = 2026, month = 12, day = 11, hour = 22 }, events = {},
        books = {}, show_covers = true, xray_people = people(),
        current_book = { title = "A casa do rio", author_text = "Marina Teles", percent = 0.4, page = 120, pages = 300, file = "/l/a.epub" } }
    for k, v in pairs(book) do ctx.current_book[k] = v end
    for k, v in pairs(extra or {}) do ctx[k] = v end
    local w = View.build(ctx)
    return texts(w), w
end
local function times(list, what)
    local n = 0
    for _, t in ipairs(list) do if t:find(what, 1, true) then n = n + 1 end end
    return n
end
--- The box of several lines that holds `what`: how many lines it has.
local function lines(w, what)
    if type(w) ~= "table" then return nil end
    if w.text == what and w.getAllLineCount then
        return math.floor(w:getSize().h / math.floor(1.3 * w.face.size + 0.5) + 0.5)
    end
    for _, ch in ipairs(w) do local n = lines(ch, what); if n then return n end end
end
for _, n in ipairs({ 20, 40, 90, 150 }) do
    local t = title(n)
    local list, w = reading({ chapter_text = t, chapter_left = 6 }, { xray_where = t })
    T.eq(times(list, t), 1, n .. " letras: o título uma vez só")
    T.ok(times(list, "PERSONAGENS") == 1 and times(list, "Ana Prado") == 1, n .. ": com as personagens")
    if n >= 90 then T.ok((lines(w, t) or 0) >= 2 and lines(w, t) <= 3, n .. ": em 2 ou 3 linhas (" .. tostring(lines(w, t)) .. ")") end
end
local other = reading({ chapter_text = "Parte um", chapter_left = 6 }, { xray_where = "Parte dois" })
T.ok(times(other, "Parte um") == 1 and times(other, "Parte dois") == 1, "personagens de outro capítulo: diz qual")
local none = reading({}, { xray_where = title(90) })
T.eq(times(none, title(90)), 1, "sem o bloco CAPÍTULO: o título fica junto das personagens")
local late = "Amanhã: Conversar com a Clara para combinar a entrega das caixas · 09:30"
local _, lw = reading({ chapter_text = "Parte um", chapter_left = 6 }, { tomorrow_text = late, xray_where = "Parte um" })
T.eq(lines(lw, late), 2, "Amanhã em 2 linhas")
-- what comes after the chapter is never pushed out by a long title
for _, cover in ipairs({ 200, 240, 280, 320, 360, 400 }) do
    local function side(t)
        local w = View.readingBook({ mode = "screensaver", show_covers = true, tomorrow_text = late, now = os.time(), events = {},
            current_book = { title = "A casa do rio", percent = 0.4, page = 1, pages = 3, chapter_text = t, chapter_left = 6,
                read_text = "2 h lidos", last_highlight = { text = "Quem guarda o caderno guarda a mão que escreveu." } } }, 520, cover)
        local list = texts(w)
        return times(list, "2 h lidos") .. times(list, late) .. times(list, "Quem guarda"), w:getSize().h, times(list, t)
    end
    local short, _, seen = side(title(60))
    local long, h, seen_long = side(title(150))
    T.ok(short == long and seen == seen_long and h <= cover, "capa de " .. cover .. ": o resto continua (" .. short .. " " .. long .. ")")
end
-- the only mention: in up to two whole lines, without losing a character
local function band(where, h) return View.readingPeople({ xray_people = people(), xray_where = where }, 520, h) end
T.eq(lines((band(title(90), 300)), title(90)), 2, "só nas personagens: 2 linhas")
T.eq(lines((band(title(20), 300)), title(20)), nil, "curto: na linha do título da seção")
for _, h in ipairs({ 90, 120, 150, 200 }) do
    local a, b = times(texts((band(nil, h))), "Ana Prado"), times(texts((band(title(90), h))), "Ana Prado")
    T.ok(a == b and band(title(90), h):getSize().h <= h, "altura " .. h .. ": as personagens ficam")
end

T.suite("7.34: ícones")
for _, name in ipairs({ "nav_receitas", "nav_jogos" }) do
    local f = io.open("icons/" .. name .. ".svg")
    T.ok(f and f:read("*a"):find('stroke-width="1.75"', 1, true), name)
    if f then f:close() end
end
