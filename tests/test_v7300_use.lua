-- 7.30: typed feed address, Week without calendar, minimum card with name and
-- menu rows that only show for those who changed them.
local T = require("testlib")
local S = require("stubs")
local Dashboard, I18n = require("main"), require("repouso_i18n")
local V, RSS, Panels = require("repouso_view"), require("repouso_rss"), require("repouso_panels")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
I18n.setLanguage("pt")
local base = TESTDIR .. "/uso730"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "'")
plug.icsDir = function() return base end
local function write(s) local f = io.open(base .. "/feeds.txt", "wb"); f:write(s); f:close() end
local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end

T.suite("7.30: feeds.txt")
local reader = RSS.readerFeedsFile
RSS.readerFeedsFile = function() return nil end
for _, bad in ipairs({ "", "jornal", "ftp://a.exemplo/x", "javascript:x", "https://", "https:///x", "https://a.exemplo/x y", "# Grupo", "https://a.exemplo/\n# X" }) do
    local g, why = RSS.addFeed(base, bad)
    T.ok(g == nil and why == "url", "recusa: " .. bad:gsub("\n", " "))
end
T.eq(S.read(base .. "/feeds.txt"), nil, "e não cria o arquivo")
T.eq(RSS.addFeed(base, "  Https://jornal.exemplo/rss "), "Feeds", "o primeiro")
T.eq(S.read(base .. "/feeds.txt"), "# Feeds\nhttps://jornal.exemplo/rss\n", "gravado sem os espaços")
local old = "# Ciência\r\nHorta | https://horta.exemplo/rss\r\n# Cidade\nhttps://b.exemplo/rss"
write(old)
T.eq(RSS.addFeed(base, "https://c.exemplo/rss"), "Cidade", "no último grupo")
T.eq(S.read(base .. "/feeds.txt"), old .. "\nhttps://c.exemplo/rss\n", "o que havia continua igual")
T.eq(RSS.addFeed(base, "https://horta.exemplo/rss"), "Ciência", "repetido: o grupo em que já está")
T.eq(S.read(base .. "/feeds.txt"), old .. "\nhttps://c.exemplo/rss\n", "sem repetir a linha")
local wf = require("repouso_safe").writeFile
require("repouso_safe").writeFile = function() return false end
T.eq(select(2, RSS.addFeed(base, "https://d.exemplo/rss")), "arquivo", "cartão cheio: diz")
require("repouso_safe").writeFile = wf
os.remove(base .. "/feeds.txt")

T.suite("7.30: Notícias sem feeds")
plug:setSetting("news_groups", nil)
local ctx = {}
plug:pageData(ctx, "news", os.time())
T.eq(ctx.news_action and ctx.news_action[2], "news_feed", "a aba tem o botão")
T.ok(ctx.news_hint:find("feeds.txt", 1, true) and ctx.news_hint:find("RSS Reader", 1, true), "e o texto de antes")
local shown
local show = UIManager.show
UIManager.show = function(_, w) shown = w end
local function press(w, name)
    for _, b in ipairs(require("repouso_popup").flatButtons(w.buttons)) do
        if b.text == name then b.callback(); return true end
    end
end
Panels.showNews(plug)
T.ok(press(shown, "Adicionar endereço ›"), "a janela também")
local dlg, done, panel = shown, 0, 0
plug.refreshNewsInteractive = function() done = done + 1 end
plug.refreshPanel = function() panel = panel + 1 end
dlg.getInputText = function() return "jornal" end
press(dlg, "Adicionar")
T.ok(done == 0 and plug:getSetting("news_groups") == nil, "endereço errado: nada muda")
dlg.getInputText = function() return "https://jornal.exemplo/rss" end
press(dlg, "Adicionar")
T.eq(table.concat(plug:getSetting("news_groups") or {}, ","), "Feeds", "o grupo já fica escolhido")
T.ok(done == 1 and panel == 1, "e as notícias são baixadas")
Panels.showNewsGroups(plug)
T.ok(press(shown, "Adicionar endereço ›"), "mais um, em Grupos")
RSS.groups = (function(real) return function(d) local g = real(d); return g, "rssreader" end end)(RSS.groups)
Panels.showNewsGroups(plug)
T.ok(not press(shown, "Adicionar endereço ›"), "com o RSS Reader, a lista é a dele")
UIManager.show = show
RSS.readerFeedsFile = reader
plug:setSetting("news_groups", nil)

T.suite("7.30: Semana sem calendário")
local now = os.time{ year = 2026, month = 12, day = 24, hour = 10 }
local function week(hint, evs, mode)
    local c = { mode = mode or "standby", page = "week", now = now, sw = 600, sh = 800, events = evs or {}, calendar_empty_hint = hint, days_ahead = 7 }
    local g = V.build(c)
    return table.concat(texts(g), "|"), g
end
local xmas = { { start = now + 86400 - 10 * 3600, finish = now + 2 * 86400 - 10 * 3600, all_day = true, is_holiday = true, summary = "Natal" } }
local okw, t, g = pcall(week, "sem", xmas)
T.ok(okw, "monta: " .. tostring(t))
if okw then
    T.ok(t:find("Natal", 1, true) and t:find("Adicionar calendário ›", 1, true) and not t:find("livre", 1, true), "o feriado e o botão, sem dias livres: " .. t)
    T.ok(g:getSize().h <= require("device").screen:getHeight(), "cabe")
    t = week(nil, {})
    T.ok(t:find("livre", 1, true) and not t:find("Adicionar calendário", 1, true), "com calendário e semana vazia: como antes")
end

T.suite("7.30: cartão mínimo do Bookshelf")
local Font = require("ui/font")
local small = 99
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    sc = function(s) return function(x) return math.max(1, math.floor(x * (s or 100) / 100 + 0.5)) end end,
    face = function(size, s)
        local px = math.floor(size * (s or 100) / 100 + 0.5)
        small = math.min(small, px)
        return Font:getFace("cfont", px)
    end,
}
local Cards = require("repouso_cards")
local miss, cut, over = {}, {}, {}
local models = {
    tasks = { big = "4", word = "tarefas" }, news = { big = "12", word = "notícias", alt = "Notícias" },
    pin = { big = "2", word = "a fazer" }, agenda = { big = "16:00", word = "Reunião de orientação da oficina", alt = "Hoje" },
    dates = { big = "–", word = "datas" }, weather = { big = "–", word = "clima" }, today = { big = "24", word = "quinta-feira 24°" },
    note = { big = "0", word = "páginas" },
}
local function icons(w, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return 0 end
    seen[w] = true
    local n = w.file and 1 or 0
    for _, x in ipairs(w) do n = n + icons(x, seen) end
    return n
end
for key, m in pairs(models) do
    for _, w in ipairs({ 40, 48, 60, 80 }) do
        for _, h in ipairs({ 20, 30, 44, 60, 90, 140 }) do
            for _, sc in ipairs({ 60, 100 }) do
                local E
                local out = Cards.fill({ width = w, height = h, scale = sc }, function(e) E = e; e.sym = Cards.ICONS[key]; e.level = "min"; return Cards.build(e, m) end)
                local at = key .. " " .. w .. "x" .. h .. "@" .. sc
                local list = texts(out)
                local named = icons(out) > 0
                for _, x in ipairs(list) do named = named or x ~= m.big end
                if not named then miss[#miss + 1] = at end
                if E.cuts > 0 then cut[#cut + 1] = at end
                local sz = out:getSize()
                if sz.w > w or sz.h > h then over[#over + 1] = at .. "=" .. sz.w .. "x" .. sz.h end
            end
        end
    end
end
T.eq(table.concat(miss, "\n"), "", "sempre uma palavra ou o ícone")
T.eq(table.concat(cut, "\n"), "", "nada cortado")
T.eq(table.concat(over, "\n"), "", "cabe na célula")
T.ok(small >= 12, "letra mínima 12 (" .. small .. ")")
for k, f in pairs(Cards.ICONS) do T.ok(S.read("icons/" .. f .. ".svg") ~= nil, "ícone de " .. k) end
package.loaded["lib/bookshelf_module_kit"] = nil

T.suite("7.30: linhas que quase ninguém muda")
local function label(it) return it.text or (it.text_func and it.text_func()) or "?" end
local function row(items, start) for _, it in ipairs(items) do if label(it):sub(1, #start) == start then return it end end end
local rows = {
    { "footer_lift", 0, 2, "_menuLooks", "Altura do rodapé" }, { "month_week_numbers", false, true, "_menuLooks", "Números das semanas" },
    { "quote_rotate", false, true, "_menuBooks", "Trocar o grifo a cada bloqueio" },
    { "hide_declined", true, false, "_menuCalendar", "Esconder convites recusados" },
    { "battery_saver_below", 20, 40, "_menuBattery", "Economia automática a partir de" }, { "panel_clock_step", 1, 15, "_menuBattery", "Hora do painel" },
}
for _, r in ipairs(rows) do
    local key, def, other, menu, name = r[1], r[2], r[3], r[4], r[5]
    plug:setSetting(key, nil)
    local item = plug[menu](plug)
    T.eq(row(item.sub_item_table_func(), name), nil, name .. ": no padrão, some")
    plug:setSetting(key, other)
    local tm = { item_table = item.sub_item_table_func(), updateItems = function() end }
    T.ok(row(tm.item_table, name) ~= nil, name .. ": mudado, aparece")
    T.eq(plug:getSetting(key), other, "e continua valendo")
    plug:setSetting(key, def)
    if menu == "_menuBattery" then
        for _ = 1, 3 do tm.item_table[1].callback(tm) end -- the list is rebuilt, in the same opening
        T.ok(row(tm.item_table, name) ~= nil, name .. ": de volta ao padrão, fica até fechar")
    end
    T.eq(row(item.sub_item_table_func(), name), nil, name .. ": na abertura seguinte, some")
    plug:setSetting(key, nil)
end
local manual = S.read("docs/manual.pt.md")
for _, n in ipairs({ "Altura do rodapé", "Números das semanas", "Esconder convites recusados", "Hora do painel" }) do
    T.ok(not manual:find(n, 1, true), "o manual não manda para " .. n)
end
os.execute("rm -rf '" .. base .. "'")
