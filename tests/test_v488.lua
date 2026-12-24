-- 4.8.8: relógio avisado na economia, leitura (anterior/próxima, lidas,
-- justificado, espaço entre linhas), pausa da tela do Repouso e main.lua
-- dividido em partes.
local T = require("testlib")
local S = require("stubs")

T.suite("4.8.8: parte do plugin faltando não derruba o resto")
package.preload["repouso_export"] = function() error("arquivo faltando (teste)") end
local Main = require("main")
package.preload["repouso_export"] = nil
T.ok(type(Main) == "table" and Main.getSetting ~= nil, "main.lua carrega mesmo sem repouso_export.lua")
T.ok(Main._missing_parts and Main._missing_parts:find("repouso_export", 1, true), "anota qual parte faltou")
T.ok(Main.download ~= nil and Main.diagnosticText ~= nil and Main.spin ~= nil, "as outras partes carregaram")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
T.ok(plug:diagnosticText():find("Partes que não carregaram", 1, true), "o diagnóstico mostra a parte que faltou")
Main._missing_parts = nil
-- as partes existem como arquivos próprios
for _, f in ipairs({ "lib/repouso_sync.lua", "lib/repouso_diag.lua", "lib/repouso_settings.lua", "lib/repouso_export.lua",
    "lib/repouso_battery.lua", "lib/repouso_looks.lua", "lib/repouso_news.lua", "lib/repouso_wizard.lua", "lib/repouso_events.lua",
    "lib/repouso_reading.lua", "lib/repouso_checks.lua", "lib/repouso_actions.lua" }) do
    local h = io.open(f)
    T.ok(h ~= nil, f .. " existe")
    if h then h:close() end
end

T.suite("4.8.8: pausar a tela do Repouso até reiniciar")
plug:setSetting("screensaver_enabled", true)
T.ok(Main.takesOver(plug, nil), "normalmente o Repouso assume")
Main.paused_session = true
local takes, why = Main.takesOver(plug, nil)
T.ok(not takes and tostring(why):find("pausada", 1, true), "pausada: proteção padrão do KOReader")
T.ok(plug:diagnosticText():find("PAUSADA", 1, true), "o diagnóstico avisa")
Main.paused_session = nil
local src = ""
for _, f in ipairs({ "lib/repouso_menu.lua", "lib/repouso_menu_main.lua", "lib/repouso_menu_looks.lua", "lib/repouso_menu_help.lua" }) do
    local h = io.open(f); if h then src = src .. h:read("*a"); h:close() end
end
T.ok(src:find("Pausar a tela do Repouso até reiniciar o KOReader", 1, true), "item no menu")
T.ok(plug:getSetting("paused_session") == nil, "nada gravado")

T.suite("4.8.8: relógio avisado na economia de bateria")
local V = require("repouso_view")
local function texts(w, out)
    out = out or {}
    if type(w) ~= "table" then return out end
    if w.text then out[#out + 1] = tostring(w.text) end
    for _, c in ipairs(w) do texts(c, out) end
    return out
end
plug:setSetting("battery_saver", "on")
local ctx = plug:buildContext("standby")
T.eq(ctx.clock_approx, true, "economia ligada: o painel sabe")
T.ok(table.concat(texts(V.build(ctx)), "\n"):find("relógio a cada 5 min", 1, true), "aviso junto da data")
T.eq(plug:buildContext("screensaver").clock_approx, nil, "na tela de descanso, não (lá a hora é a do bloqueio)")
plug:setSetting("battery_saver", "off")
local ctx2 = plug:buildContext("standby")
T.eq(ctx2.clock_approx, nil, "economia desligada: sem aviso")
T.ok(not table.concat(texts(V.build(ctx2)), "\n"):find("relógio a cada 5 min", 1, true), "sem o texto")
plug:setSetting("battery_saver", nil)

T.suite("4.8.8: notícias lidas")
local Panels = require("repouso_panels")
local RSS = require("repouso_rss")
local now = os.time()
local items = {}
for i = 1, 5 do
    items[i] = { group = "G", feed = "Feed", title = "Notícia " .. i, link = "https://n/" .. i, key = "k" .. i,
        time = now - i * 600, summary = "Resumo " .. i }
end
local real_load = RSS.load
RSS.load = function() return { fetched_at = now, items = items } end
plug:setSetting("news_groups", { "G" })
plug:setSetting("news_read", nil)
T.ok(Panels.markNewsRead(plug, items[2]), "marca como lida")
T.eq(Panels.markNewsRead(plug, items[2]), false, "não repete")
local shown = Panels.newsShown(plug)
T.ok(shown.items[2].read and not shown.items[1].read, "a lista sabe quais foram lidas")
plug:setSetting("news_read", nil)
for i = 1, Panels.NEWS_READ_MAX + 30 do Panels.markNewsRead(plug, { key = "x" .. i }) end
local kept = plug:getSetting("news_read")
T.eq(#kept, Panels.NEWS_READ_MAX, "guarda só as mais recentes")
T.eq(kept[#kept], "x" .. (Panels.NEWS_READ_MAX + 30), "a última fica")
plug:setSetting("news_read", nil)
T.eq(RSS.newsKey({ feed = "F", title = "T" }):find("\0", 1, true), nil, "chave sem \\0 (vai para as configurações)")

T.suite("4.8.8: anterior, lista e próxima")
local function buttons(pop)
    local by = {}
    for _, b in ipairs(require("repouso_popup").allActions(pop.buttons)) do by[b.text] = b end -- 7.3: Lista no Mais…
    return by
end
S.shown = {}
local p1 = Panels.showNewsText(plug, items[1], items[1].summary, true)
local b1 = buttons(p1)
T.eq(b1["‹ Anterior"].enabled, false, "a primeira: sem anterior")
T.ok(b1["Próxima ›"].enabled ~= false, "a primeira: com próxima")
T.ok(Panels.newsReadSet(plug)[RSS.newsKey(items[1])], "abrir marca como lida")
local p3 = Panels.showNewsText(plug, items[3], items[3].summary, true)
local b3 = buttons(p3)
T.ok(b3["‹ Anterior"].enabled ~= false and b3["Próxima ›"].enabled ~= false, "no meio: as duas")
S.shown = {}
b3["Próxima ›"].callback(p3)
local opened = S.shown[#S.shown]
T.ok(opened and opened.title == "Notícia", "próxima abre a janela")
T.ok(Panels.newsReadSet(plug)[RSS.newsKey(items[4])], "a próxima é a 4ª (já marcada)")
local p5 = Panels.showNewsText(plug, items[5], items[5].summary, true)
T.eq(buttons(p5)["Próxima ›"].enabled, false, "a última: sem próxima")
S.shown = {}
buttons(p5)["Lista"].callback(p5)
T.ok(S.shown[#S.shown] and S.shown[#S.shown].title == "Notícias", "Lista volta às manchetes")
-- lista: lidas aparecem com ✓
S.textboxes = {}
local listp = Panels.showNews(plug)
local found = false
for _, pg in ipairs(listp.pages) do
    for _, t in ipairs(texts(pg)) do if t:find("✓ Feed", 1, true) then found = true end end
end
T.ok(found, "manchetes lidas com ✓ na janela")
-- aba Notícias do painel
local nctx = plug:buildContext("standby")
nctx.pages = V.PAGES
plug:pageData(nctx, "news", now)
local read_flags = 0
for _, it in ipairs(nctx.news_items or {}) do if it.read then read_flags = read_flags + 1 end end
T.ok(read_flags >= 3, "a aba também sabe quais foram lidas (" .. read_flags .. ")")
nctx.page = "news"
T.ok(table.concat(texts(V.build(nctx)), "\n"):find("✓ ", 1, true), "aba: lidas com ✓")

T.suite("4.8.8: duas linhas de botões cabem na janela")
local Popup = require("repouso_popup")
T.ok(Popup.fixedBodyHeight(1) < Popup.fixedBodyHeight(), "com duas linhas, o texto ganha menos altura")
T.eq(#Popup.buttonRows({ { text = "a" } }), 1, "lista simples: uma linha")
T.eq(#Popup.buttonRows({ { { text = "a" } }, { { text = "b" } } }), 2, "lista de linhas: duas")
local tall = 0
for _, pg in ipairs(p1.pages) do if pg:getSize().h > Popup.fixedBodyHeight(1) then tall = tall + 1 end end
T.eq(tall, 0, "nenhuma página passa da altura com as duas linhas")

T.suite("4.8.8: justificado e espaço entre linhas")
plug:setSetting("news_justify", true)
plug:setSetting("news_spacing", "wide")
S.textboxes = {}
Panels.showNewsText(plug, items[2], "Um parágrafo de teste.\nOutro parágrafo.", true)
local just, wide = 0, 0
for _, tb in ipairs(S.textboxes) do
    if tb.justified then just = just + 1 end
    if tb.line_height == Panels.NEWS_SPACINGS.wide then wide = wide + 1 end
end
T.ok(just >= 2, "parágrafos justificados")
T.ok(wide >= 2, "espaço grande entre linhas")
plug:setSetting("news_justify", nil); plug:setSetting("news_spacing", nil)
local st = Panels.newsStyle(plug)
T.ok(st.justified == false and st.line_height == Panels.NEWS_SPACINGS.normal, "padrão: alinhado à esquerda, espaço normal")
RSS.load = real_load
plug:setSetting("news_groups", nil)
plug:setSetting("news_read", nil)
