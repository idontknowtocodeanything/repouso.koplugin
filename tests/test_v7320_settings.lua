-- 7.32: layouts in one place, the panel clock's settings and the morning summary gone, dark button boxes.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local I18n = require("repouso_i18n")
local ButtonDialog = require("ui/widget/buttondialog")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

T.suite("7.32: Mais › Modelos")
local rows, opts
local show, more = Panels.showSettingsRows, plug.showPanelMore
Panels.showSettingsRows = function(_, _, r, o) rows, opts = r, o; return {} end
local function labels()
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = (r.radio and (r.on and "● " or "○ ") or "") .. r.label
    end
    return table.concat(out, "|")
end
local scr = { page = "notes", render = function() end }
plug:applyMode("full", nil, "panel"); plug:applyMode("smart", nil, "lock"); plug:setLockDay("full")
Panels.showModels(plug, scr)
T.eq(opts.title .. ": " .. labels(), "Modelos: Painel: Dia · Com capas ›|Descanso: Automática ›", "os dois, com o que está em uso")
rows[2].action()
T.eq(labels(), "● Automática|Livro aberto: Com detalhes|Dia: Com capas|○ Sempre o mesmo ›", "Automática: marcada, com as linhas dela")
rows[4].action()
T.eq(opts.title, "Sempre o mesmo", "a lista dos fixos")
rows[2].toggle()
T.eq(plug:currentMode("lock"), "full", "o Dia com capas, fixo")
opts.chosen(rows[2])()
T.eq(opts.title .. ": " .. labels(), "Modelo da tela de descanso: ○ Automática|● Sempre o mesmo: Dia · Com capas ›",
    "escolheu: volta à janela anterior, marcado e sem a linha Dia")
rows[1].toggle()
T.eq(opts.chosen(rows[1]), nil, "Automática: a janela fica, com as linhas dela")
T.eq(#opts.rows_fn(), 4, "refeitas na hora")
opts.back.callback(); T.eq(opts.title, "Modelos", "Voltar: Modelos")
rows[1].action(); T.eq(opts.title, "Modelo do painel", "o do painel")
opts.back.callback(); T.eq(opts.title, "Modelos", "Voltar: Modelos")
local went
plug.showPanelMore = function(_, s) went = s end
opts.back.callback(); T.ok(went == scr and opts.back.text == "‹ Mais", "e daí, Mais")
plug.showPanelMore = more
for l, want in pairs({ en = "Panel: Day · With covers ›|Sleep screen: Automatic ›" }) do
    I18n.setLanguage(l); Panels.showModels(plug, scr); T.eq(labels(), want, l)
end
I18n.setLanguage("pt")
Panels.showSettingsRows = show

T.suite("7.32: menu do KOReader: a marca no que está em uso")
local items = plug:lockModeItems()
T.ok(items[2].checked_func() and not items[5].checked_func(), "Automática")
plug:applyMode("calm", nil, "lock"); items = plug:lockModeItems()
T.ok(#items == 3 and not items[2].checked_func() and items[3].checked_func(), "Sempre o mesmo")
plug:applyMode("smart", nil, "lock")

T.suite("7.32: sem Relógio do painel nem Resumo da manhã")
for _, k in ipairs({ "showClockPicker", "maybeMorning", "morningData" }) do T.eq(plug[k], nil, k) end
plug:setSetting("clock_style", "module"); plug:setSetting("clock_size", "large"); plug:setSetting("clock_bold", false)
local ctx = plug:buildContext("standby")
T.eq(ctx.clock_style .. " " .. ctx.clock_size .. " " .. tostring(ctx.clock_bold), "module large false", "quem escolheu continua vendo")
for _, k in ipairs({ "clock_style", "clock_size", "clock_bold" }) do plug:setSetting(k, nil) end
plug:setSetting("morning_summary", true)
local before = #S.shown
T.ok(pcall(plug.showStandby, plug), "resumo ligado antes: o painel abre sem erro")
T.eq(#S.shown, before + 1, "e nada por cima")
if plug.standby_screen then require("ui/uimanager"):close(plug.standby_screen); plug.standby_screen = nil end
plug:setSetting("morning_summary", nil)

T.suite("7.32: instalação nova começa na Automática; quem já usava, não")
local st = Dashboard._store()
local keep = {}
for k, v in pairs(st.data) do keep[k] = v end
for _, c in ipairs({ { {}, true }, { { safe_checked_version = "1" }, true }, { { weather_city = "X" }, nil }, { { settings_version = 18 }, nil } }) do
    for k in pairs(st.data) do st.data[k] = nil end
    for k, v in pairs(c[1]) do st:saveSetting(k, v) end
    Dashboard._pending_smart = nil
    Dashboard.migrateSettings()
    T.eq(Dashboard._pending_smart, c[2], next(c[1]) or "vazia")
    T.eq(st:readSetting("morning_summary"), nil, "nada gravado do resumo")
end
Dashboard._pending_smart, Dashboard._pending_mode = nil, nil
for k in pairs(st.data) do st.data[k] = nil end
for k, v in pairs(keep) do st.data[k] = v end

T.suite("7.32: caixas de botões no tema escuro")
local init, drawn = ButtonDialog.init, 0
ButtonDialog.init = function(d) -- the parts of KOReader's own
    d.title_group = { { { text = d.title, update = function() drawn = drawn + 1 end } } }
    d.buttontable = { { label_widget = {}, frame = {} } }
    d.movable = { { d.title_group, d.buttontable } }
end
local dark = plug.isDarkRender
local function box(on)
    plug.isDarkRender = function() return on end
    local d = plug:showPanelMore(scr)
    if not d.movable then d:init() end
    return d
end
local d = box(true)
local c = require("repouso_view").palette(true)
T.ok(d.movable[1].background == c.bg and d.movable[1].color == c.text, "Mais: fundo e borda")
T.ok(d.title_group[1][1].fgcolor == c.text and drawn > 0, "o título, desenhado de novo")
T.ok(d.buttontable[1].label_widget.fgcolor == c.text and d.buttons[1][1].background == c.bg, "os botões")
T.ok(type(d.tap_close_callback) == "function" and d.buttons[1][1].height > 0, "o resto como antes")
d = box(false)
T.ok(d.movable[1].background == nil and d.buttons[1][1].background == nil, "no claro, nada muda")
plug.isDarkRender = function() return true end
S.shown = {}; plug:startWizard()
T.eq(S.shown[#S.shown].buttons[1][1].background, c.bg, "Configuração guiada")
plug:choose(nil, "font_size", "Tamanho da letra", { { "small", "pequena" } })
T.eq(S.shown[#S.shown].buttons[1][1].background, c.bg, "escolha de um ajuste")
d = Popup.dialog({ dark = true, bg = c.bg, text = c.text, line = c.line }, { buttons = { { { text = "Copiar" } } } })
T.eq(d.buttons[1][1].background, c.bg, "pelas cores da janela de baixo")
plug.isDarkRender, ButtonDialog.init = dark, init

T.suite("7.32: said only once")
do
    local V = require("repouso_view")
    local now = os.time{ year = 2026, month = 12, day = 11, hour = 10 }
    local later = os.time{ year = 2026, month = 12, day = 11, hour = 15 }
    T.eq(V.isToday({ start = later }, now), true, "an appointment of today counts")
    T.eq(V.isToday({ start = later, is_task = true }, now), false, "a task does not: it has its own line")
    T.eq(V.isToday({ start = later + 86400 }, now), false, "nor tomorrow's")
end
