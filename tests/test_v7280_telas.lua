-- 7.28: o modelo da tela de descanso nos Ajustes de qualquer aba, o caderno sem
-- opções raras, os desenhos na aba Notas, "Ver agora" sem repetir o painel e o
-- seletor Locais | Obsidian na altura do dedo.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local HN, UI = require("repouso_handnote"), require("repouso_handnote_ui")
local Panels, UIManager = require("repouso_panels"), require("ui/uimanager")
local Style, View, I18n = require("repouso_style"), require("repouso_view"), require("repouso_i18n")
local KEYS = { "ics_dir", "notes_space", "handnote_bar", "handnote_gap", "handnote_raw", "handnote_fold", 
    "handnote_layers", "handnote_paper", "panel_pages", "tap_actions", "show_battery", "weather_city", "mode_panel", "mode_lock",
    "obsidian_vault", "notes_sort", "hide_on_panel", "custom_panel" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7280"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")

T.suite("7.28: Ajustes: o modelo da tela de descanso em qualquer aba")
local real_rows, real_pick = Panels.showSettingsRows, Panels.showModePicker
local got, rows
Panels.showSettingsRows = function(_, _, r, o) rows, got = r, o; return {} end
for _, page in ipairs({ "today", "week", "tasks", "notes", "news" }) do
    local scr = { page = page }
    Panels.showPanelSettings(plug, scr)
    local n = 0
    for _, r in ipairs(rows) do if r.label:find("Modelo da tela de descanso", 1, true) then n = n + 1 end end
    T.ok(n == 1 and rows[1].label:find("Modelo da tela de descanso", 1, true), page .. ": uma vez, no alto")
    T.eq(#got.rows_fn(), #rows, page .. ": também depois de uma troca")
    local title = got.title
    rows[1].action(scr)
    T.eq(got.title, "Modelo da tela de descanso", page .. ": abre a escolha")
    got.back.callback()
    T.eq(got.title, title, page .. ": e volta aos Ajustes da mesma aba")
end
Panels.showSettingsRows, Panels.showModePicker = real_rows, real_pick
local vault = Panels.panelSettingsRows(plug, "notes")
T.ok(not vault[1].label:find("Modelo", 1, true), "a janela Cofre do Obsidian não ganha a linha")

T.suite("7.28: Mais: o nome inteiro do modelo")
local full = Dashboard.moreModelText(Dashboard.MODE_BY_KEY.full, I18n.T)
T.ok(full:find("^Modelo: ") and full:find("Com capas ›", 1, true), full)
T.eq(Dashboard.moreModelText(nil, I18n.T), "Modelo ›", "sem modelo: só o nome do botão")

T.suite("7.28: os Ajustes do caderno")
local function open(note) return UI.NoteScreen:new{ plugin = plug, note = note } end
local function actions(scr, kind)
    scr.panel = nil; scr:togglePanel(kind)
    local out = {}
    for _, it in ipairs(scr.panel.items) do
        for _, c in ipairs(it.cells or { it }) do
            T.ok(c.h >= 48, kind .. ": alto (" .. c.h .. ")")
            for k in pairs(c.action) do out[k] = (out[k] or 0) + 1 end
        end
    end
    return out
end
local scr = open()
scr.raw_supported = true
local a = actions(scr, "settings")
T.ok(a.set_paper == 4 and a.fold == 1, "os quatro papéis e Recolher")
T.ok(not (a.set_side or a.set_gap or a.toggle_raw), "e nada mais")
T.eq(actions(scr, "file").layers, nil, "sem Camadas para quem nunca usou")
T.eq(plug:getSetting("handnote_layers"), false, "a procura fica guardada")
scr:onCloseWidget()
plug:setSetting("handnote_bar", "left"); plug:setSetting("handnote_gap", 3); plug:setSetting("handnote_raw", false)
scr = open(); scr.raw_supported = true
a = actions(scr, "settings")
T.ok(a.set_side == 4 and a.set_gap == 3 and a.toggle_raw == 1, "quem mudou continua com as três")
T.ok(scr.side == "left" and scr.gap == 3 and not scr.raw_wanted, "e com os valores")
scr:press({ set_side = "top" }, true); scr:press({ set_gap = 2 }, true); scr:press({ toggle_raw = true }, true)
scr.raw_supported = true -- (o KOReader de mentira não tem o toque direto)
a = actions(scr, "settings")
T.ok(a.set_side and a.set_gap and a.toggle_raw, "voltar ao valor de antes não some com a opção")
scr:onCloseWidget()
for _, k in ipairs({ "handnote_bar", "handnote_gap", "handnote_raw", "handnote_layers" }) do plug:setSetting(k, nil) end

T.suite("7.28: Camadas para quem as usa")
local function save(id, layers)
    local pg = HN.new(500, 600)
    HN.begin(pg, 10, 10, 3); HN.extend(pg, 90, 90); HN.finish(pg)
    if layers then HN.Layers.add(pg) end
    assert(HN.save(root .. "/maos", id, pg))
end
save("2026-03-01-080000", true)
scr = open() -- um desenho novo; o outro tem camadas
T.eq(#scr.page.strokes, 0, "folha nova")
T.eq(actions(scr, "file").layers, 1, "achadas noutro desenho: a opção aparece")
scr:onCloseWidget()
plug:setSetting("handnote_layers", false)
scr = UI.NoteScreen:new{ plugin = plug, start_id = "2026-03-01-080000" }
T.eq(actions(scr, "file").layers, 1, "um desenho com camadas sempre as mostra")
T.eq(plug:getSetting("handnote_layers"), true, "e isso fica guardado")
scr:onCloseWidget()

T.suite("7.28: os outros desenhos estão em Notas")
for i = 2, 8 do save(string.format("2026-03-%02d-080000", i)) end
local function has(s, tool) for _, b in ipairs(s.buttons) do if b.tool == tool then return b end end end
scr = open()
local n, width = 0, 0
for _, b in ipairs(scr.buttons) do if b.tool then n, width = n + 1, math.max(width, b.w) end end
T.ok(not has(scr, "pages") and n == 8 and width >= 72, "desenho solto: oito botões, mais largos (" .. width .. ")")
scr:onCloseWidget()
scr = open({ sc = { dir = root }, rel = "Lista de compras.md" })
T.ok(has(scr, "pages") ~= nil, "numa nota: Páginas")
scr:onCloseWidget()
plug:setSetting("panel_pages", false)
scr = open()
T.ok(has(scr, "pages") and scr:buttonLabel(has(scr, "pages")) == "Desenhos", "sem as abas: Desenhos continua")
T.eq(actions(scr, "pages").open_page, 5, "com a lista deles")
scr:onCloseWidget()
plug:setSetting("panel_pages", nil)
local VN = require("repouso_vaultnotes")
local real_scope = VN.scope
VN.scope = function() return { dir = root, note = "Tudo.md" } end
scr = open()
T.ok(has(scr, "pages") ~= nil, "uma nota só para tudo: Desenhos continua")
scr:onCloseWidget()
VN.scope = real_scope

-- "Todas ›" mostra todos os desenhos, com notas ou sem elas
local HNotes = require("repouso_handnote_notes")
local real_row, real_open, listed, opened = Panels.vaultRow, HNotes.open, {}, nil
Panels.vaultRow = function(w, c, mark, name, meta, cb, ...)
    listed[#listed + 1] = { name, cb }
    return real_row(w, c, mark, name, meta, cb, ...)
end
HNotes.open = function(_, rel) opened = rel end
local pop = Panels.showLocalNotes(plug)
T.eq(#listed, 8, "os oito desenhos em Todas")
listed[#listed][2]()
T.ok(tostring(opened):find("^hand:2026%-03%-0"), "um toque abre o desenho")
pcall(UIManager.close, UIManager, pop)
os.execute("mkdir -p '" .. root .. "/cofre/Receitas'")
plug:setSetting("obsidian_vault", root .. "/cofre"); plug:setSetting("notes_space", "vault")
listed = {}; Panels.showVaultLocal(plug)
local hands = 0
for _, l in ipairs(listed) do if l[1]:find("^À mão") then hands = hands + 1 end end
T.eq(hands, 8, "e no fim do Cofre")
listed = {}; Panels.showVaultLocal(plug, "Receitas")
T.eq(#listed, 0, "não numa pasta dele")
Panels.vaultRow, HNotes.open = real_row, real_open

T.suite("7.28: Locais | Obsidian na altura do dedo")
local lang = I18n.lang
for _, scale in ipairs({ 0.9, 1, 1.12 }) do
    for _, dark in ipairs({ false, true }) do
        Style.setScale(scale)
        local list = {}
        for i = 1, 6 do list[i] = { rel = i .. ".md", name = "Nota " .. i, when = "01/03/2026", mtime = i } end
        local w = View.build{ page = "notes", mode = "standby", now = os.time(), font_scale = scale, theme = dark and "dark" or nil,
            dark = dark, events = {}, pages = { "today", "week", "tasks", "notes", "news" },
            notes = { configured = true, has_vault = true, space = "local", mode = "folder", list = list, total = 6,
                note = { rel = "1.md", name = "Nota 1", blocks = { { text = "Regar as plantas." } }, mtime = "1", can_pin = true } } }
        local seg, note, tabs = 0, false, false
        for _, h in ipairs(w.repouso_hits) do
            if h.action.notes_space then seg = seg + 1; T.ok(h:getSize().h >= 54, "altura " .. h:getSize().h) end
            if h.action.note then note = true end
            if h.action.panel_more then tabs = true end
        end
        T.ok(seg == 2 and note and tabs, "o seletor, a nota e as abas (" .. scale .. ")")
        T.ok(w:getSize().h <= 800, "cabe na tela")
    end
end
Style.setScale(1)

T.suite("7.28: Ver agora")
local function see()
    local out = {}
    for _, it in ipairs(plug:menuItems()) do
        if it.text == "Ver agora" then
            for _, r in ipairs(it.sub_item_table_func and it.sub_item_table_func() or it.sub_item_table) do out[r.text] = true end
        end
    end
    return out
end
plug:setSetting("weather_city", "Vila Exemplo"); plug:setSetting("tap_actions", true); plug:setSetting("show_battery", true)
plug:applyMode("full", nil, "panel")
local s = see()
T.ok(s["Tela de descanso"] and s["Dos seus plugins"], "a prévia e os plugins")
T.ok(not (s.Agenda or s.Clima or s["Leitura da semana"] or s.Bateria), "o que o painel abre com um toque não se repete")
plug:setSetting("tap_actions", false); s = see()
T.ok(s.Clima and s["Leitura da semana"] and s.Bateria and not s.Agenda, "toques desligados: voltam, menos a aba Semana")
plug:setSetting("tap_actions", true)
for k, w in pairs({ agenda = "Agenda", weather = "Clima", cards = "Leitura da semana" }) do
    plug:setHiddenIn("standby", k, true)
    T.ok(see()[w], w .. ": escondida no painel, continua aqui")
    plug:setHiddenIn("standby", k, false)
end
plug:setSetting("show_battery", false); T.ok(see().Bateria, "sem a bateria no alto, continua aqui")
plug:setSetting("show_battery", true)
plug:setSetting("weather_city", nil); T.ok(see().Clima, "sem cidade, continua aqui")
plug:applyMode("cover", nil, "panel"); s = see()
T.ok(s.Clima and s["Leitura da semana"], "um modelo sem clima nem leitura: as duas")
plug:setSetting("panel_pages", false); s = see()
T.ok(s.Agenda and s.Clima and s["Leitura da semana"] and s.Bateria and s["Notícias"], "sem as abas: como antes")

I18n.lang = lang
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
plug:applyModes()
os.execute("rm -rf '" .. root .. "'")
