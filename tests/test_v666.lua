-- 6.6.6: ao lado da capa (capítulo fora do livro, último grifo, as próximas
-- horas, amanhã), a Hora de ler só na tela de descanso, os Ajustes no painel
-- e os toques ignorados durante o download da atualização.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local UIManager = require("ui/uimanager")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    if w[1] == nil and type(w.widget) == "table" then textsOf(w.widget, acc) end
    return table.concat(acc, "\n"), acc
end

---------------------------------------------------------------------------
T.suite("6.6.6: o último grifo do livro")
local HL = require("repouso_extras").Highlight
local ann = {
    { pos0 = 1, text = "o primeiro grifo", datetime = "2026-12-01 10:00:00", pageno = 10 },
    { pos0 = 1, text = "  o   mais   novo ", datetime = "2026-12-10 21:00:00", pageno = 80 },
    { pos0 = 1, text = "editado depois", datetime = "2026-11-01 08:00:00", datetime_updated = "2026-12-05 09:00:00" },
    { text = "um marcador", datetime = "2026-12-20 09:00:00" },
}
local best = HL.latest(ann)
T.eq(best and best.text, "o mais novo", "o mais recente, sem espaços sobrando")
T.eq(best and best.page, 80, "com a página")
T.eq(HL.latest({}), nil, "sem grifos: nada")
T.eq(HL.latest(nil, { [3] = { { text = "grifo antigo" } } }).text, "grifo antigo", "formato antigo")
T.eq(HL.latest({ { pos0 = 1, text = "a" } }), nil, "texto curto demais")

---------------------------------------------------------------------------
T.suite("6.6.6: capítulo e grifo guardados ao fechar o livro")
local saved_ui = plug.ui
plug.ui = {
    document = { file = "/l/x.epub" },
    getCurrentPage = function() return 91 end,
    toc = { toc = { { title = "x" } }, getTocTitleByPage = function() return "Parte um" end,
        getChapterPagesLeft = function() return 6 end },
    annotation = { annotations = ann },
    menu = saved_ui.menu,
}
Dashboard._chapter_memo, Dashboard._hl_memo = nil, nil
plug:onCloseDocument()
plug.ui = saved_ui
T.ok(Dashboard._chapter_memo and Dashboard._chapter_memo.title == "Parte um", "capítulo guardado")
local b = { file = "/l/x.epub", page = 92 }
Dashboard.applyReadingMemo(b)
T.eq(b.chapter_text, "Parte um", "fora do livro: o capítulo volta")
T.eq(b.chapter_left, 5, "e o que falta acompanha a página")
T.eq(b.last_highlight and b.last_highlight.text, "o mais novo", "e o último grifo")
local far = { file = "/l/x.epub", page = 140 }
Dashboard.applyReadingMemo(far)
T.eq(far.chapter_text, nil, "página longe: o capítulo guardado não vale")
local other = { file = "/l/y.epub", page = 92 }
Dashboard.applyReadingMemo(other)
T.ok(other.chapter_text == nil and other.last_highlight == nil, "outro livro: nada")

---------------------------------------------------------------------------
T.suite("6.6.6: as próximas horas")
local W = require("repouso_weather")
local base = os.time{ year = 2026, month = 12, day = 14, hour = 21, min = 10 }
local hourly = {}
for i = 0, 7 do
    hourly[#hourly + 1] = { time = base - 600 + i * 3600, temp = 22 - i, pop = i == 2 and 70 or 10 }
end
local label, txt = W.tonightText({ hourly = hourly }, base)
T.eq(label, "Esta noite", "à noite")
T.eq(txt, "22° → 16° · chuva às " .. os.date("%H", hourly[3].time) .. "h (70%)", "temperatura e chuva")
for _, h in ipairs(hourly) do h.pop = 0 end
local _, dry = W.tonightText({ hourly = hourly }, base)
T.ok(dry:find("sem chuva", 1, true) ~= nil, "sem chuva")
local day_label = W.tonightText({ hourly = hourly }, base - 9 * 3600)
T.eq(day_label, nil, "sem dados para a hora: nada")
T.eq(W.tonightText({ hourly = {} }, base), nil, "sem previsão: nada")

---------------------------------------------------------------------------
T.suite("6.6.6: ao lado da capa")
local function lockCtx()
    local c = plug:buildContext("screensaver")
    c.template, c.show_covers, c.focus_mode = "reading", true, false
    c.stats, c.reading_week, c.xray_people = nil, nil, nil
    c.current_book = { file = "/l/x.epub", title = "Um livro", author_text = "Autora", percent = 0.13, page = 91, pages = 687,
        chapter_text = "Parte um", chapter_left = 6 }
    c.reading_tonight = { label = "Esta noite", text = "22° → 18° · sem chuva" }
    c.tomorrow_text = "Amanhã: 08:00 Reunião"
    c.quote = { text = "Trecho do dia de outro livro qualquer, longo o bastante.", title = "Outro", author = "Alguém" }
    return c
end
local before = #S.late_inserts
local c1 = lockCtx()
local all = textsOf(V.readingBook(c1, 528, 400))
for _, want in ipairs({ "CAPÍTULO", "Esta noite: 22°", "Amanhã: 08:00 Reunião", "TRECHO DO DIA" }) do
    T.ok(all:find(want, 1, true) ~= nil, "mostra " .. want)
end
local c2 = lockCtx(); c2.focus_mode = true
T.ok(not textsOf(V.readingBook(c2, 528, 400)):find("Amanhã", 1, true), "Hora de ler: sem o compromisso")
local c3 = lockCtx()
c3.current_book.last_highlight = { text = "o grifo mais novo deste livro" }
local b3 = V.readingBook(c3, 528, 400)
local t3 = textsOf(b3)
T.ok(t3:find("SEU ÚLTIMO GRIFO", 1, true) and t3:find("o grifo mais novo", 1, true), "o último grifo no lugar do trecho")
T.ok(not b3.repouso_quote, "o trecho do dia pode ir embaixo")
for _, ch in ipairs({ 200, 260, 320, 400 }) do
    local bw = V.readingBook(lockCtx(), 528, ch)
    T.ok(bw:getSize().h <= ch, "capa " .. ch .. ": dentro da altura (" .. bw:getSize().h .. ")")
end
T.eq(#S.late_inserts, before, "nenhuma linha incluída depois da medida")
local tpl = V._buildReadingTemplate(lockCtx(), 528, 690)
T.ok(tpl ~= nil, "o modelo inteiro monta")

---------------------------------------------------------------------------
T.suite("6.6.6: Hora de ler não muda o painel")
plug:setSetting("focus_mode", true)
local h = tonumber(os.date("%H"))
plug:setSetting("focus_from", h); plug:setSetting("focus_to", (h + 1) % 24)
T.ok(not plug:buildContext("standby").focus_mode, "painel sem a Hora de ler")
T.ok(plug:buildContext("screensaver").focus_mode, "tela de descanso com ela")
plug:setSetting("focus_mode", nil); plug:setSetting("focus_from", nil); plug:setSetting("focus_to", nil)

---------------------------------------------------------------------------
T.suite("6.6.6: Ajustes no painel")
local pc = plug:buildContext("standby")
pc.pages, pc.page = V.PAGES, "today"
local view = V.build(pc)
local n = 0
for _, hb in ipairs(view.repouso_hits or {}) do if hb.action and hb.action.panel_settings then n = n + 1 end end
T.eq(n, 1, "a aba Ajustes")
T.ok(textsOf(view):find("Ajustes", 1, true) ~= nil, "com o nome")
package.loaded["ui/widget/touchmenu"] = { new = function(_, o) return o end }
local rendered = 0
local fake_screen = { render = function() rendered = rendered + 1 end }
plug.standby_screen = fake_screen
local cont = plug:showPanelSettings(fake_screen)
local menu = cont and cont[1]
T.ok(menu and menu.tab_item_table and #menu.tab_item_table == 1, "o menu do Repouso numa aba")
local has_open = false
for _, it in ipairs(menu.tab_item_table[1]) do if it.repouso_open_panel then has_open = true end end
T.ok(not has_open and #menu.tab_item_table[1] >= 4, "sem \"Abrir o painel\", com o resto do menu")
menu.close_callback()
T.eq(rendered, 1, "ao fechar, o painel é redesenhado")
plug.standby_screen = nil
package.loaded["ui/widget/touchmenu"] = nil

---------------------------------------------------------------------------
T.suite("6.6.6: toques ignorados durante o download")
local calls = {}
UIManager.setIgnoreTouchInput = function(_, v) calls[#calls + 1] = v end
local U = require("repouso_updater")
local real_install = U.install
U.install = function()
    T.eq(calls[#calls], true, "durante o download, toques ignorados")
    return "9.9.9", 3
end
plug:installUpdate()
S.runScheduled()
T.eq(calls[#calls], false, "depois, os toques voltam")
U.install = function() error("sem rede") end
plug:installUpdate()
S.runScheduled()
T.eq(calls[#calls], false, "também quando falha")
U.install = real_install
UIManager.setIgnoreTouchInput = nil
