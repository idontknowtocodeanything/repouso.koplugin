-- 6.6.7: a janela flutuante "Ajustes do painel" e o painel que muda de verdade
-- quando uma seção é desligada (assinatura nova = tela toda atualizada).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Popup = require("repouso_popup")
local V = require("repouso_view")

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
local function findTaps(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.tap_callback) == "function" then acc[#acc + 1] = w end
    for _, c in ipairs(w) do findTaps(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then findTaps(w[k], acc, seen) end end
    return acc
end
local function panel()
    local c = plug:buildContext("standby"); c.pages, c.page = V.PAGES, "today"
    return V.build(c)
end

---------------------------------------------------------------------------
T.suite("6.6.7: linhas da janela (7.0: os modos)")
local Panels = require("repouso_panels")
local rows = Panels.panelSettingsRows(plug)
local nmodes = 0
for _, r in ipairs(rows) do if r.group == "mode" then nmodes = nmodes + 1 end end
T.eq(nmodes, 2, "7.0.2: uma linha para o modo do painel e outra para o da tela de descanso")
T.ok(rows[1].label:find("Modelo do painel: Dia · Com capas", 1, true) ~= nil, "o modo do painel em uso")
T.ok(rows[2].label:find("Modelo da tela de descanso: Dia · Com capas", 1, true) ~= nil, "e o da tela de descanso")

---------------------------------------------------------------------------
T.suite("6.6.7: tocar troca o modo, e o painel muda")
local before = panel()
local rendered, dirty = 0, 0
local fake_screen = { render = function() rendered = rendered + 1 end }
plug.standby_screen = fake_screen
local UIManager = require("ui/uimanager")
local real_dirty = UIManager.setDirty
UIManager.setDirty = function(_, w) if w == fake_screen then dirty = dirty + 1 end end
S.shown = {}
local pop0 = plug:showPanelSettings(fake_screen)
T.ok(pop0 and pop0.title and pop0.pages and #pop0.pages >= 1, "janela flutuante com páginas")
T.ok(S.shown[#S.shown] == pop0, "aberta por cima do painel")
-- 7.0.2: a linha do modo do painel abre a escolha dele
findTaps(pop0.pages)[1].tap_callback()
local pop = S.shown[#S.shown]
T.ok(pop ~= pop0 and tostring(pop.title):find("Modelo do painel", 1, true) ~= nil, "a escolha do modo do painel")
local taps = findTaps(pop.pages)
T.ok(#taps >= #plug.MODES, "linhas tocáveis")
local target
for _, t in ipairs(taps) do
    local txt = textsOf(t)
    if txt:find("○  Destaque · Grifo", 1, true) or txt:find("●  Destaque · Grifo", 1, true) then target = t end -- 7.3: era Calmo
end
T.ok(target ~= nil, "toque no modo Calmo")
target.tap_callback()
T.eq(plug:currentMode("panel"), "calm", "o modo do painel mudou")
T.eq(plug:currentMode("lock"), "full", "o da tela de descanso não")
T.ok(not plug:shows("standby", "stats") and not plug:shows("standby", "tasks"), "sem números nem tarefas no painel")
T.eq(rendered, 1, "o painel é redesenhado")
T.ok(dirty >= 1, "e atualizado na tela")
local again -- 7.3: o último aviso (toast) pode vir depois da janela
for i = #S.shown, 1, -1 do if S.shown[i].pages then again = S.shown[i]; break end end
-- 7.3 (Q2): escolhido o modelo, a lista volta sozinha para Ajustes
T.ok(again ~= pop and tostring(again.title):find("Ajustes", 1, true) ~= nil, "volta sozinha para Ajustes")
local after = panel()
T.ok(after.repouso_sig ~= before.repouso_sig, "assinatura nova: a tela toda é atualizada")
plug:applyMode("full")

-- desliga clima, agenda, livros e estatísticas: somem do painel
for _, key in ipairs({ "weather", "agenda", "books", "stats", "tasks" }) do
    plug:setSectionShown("standby", key, false)
end
local ctx = plug:buildContext("standby")
T.ok(not ctx.weather_show and not plug:shows("standby", "agenda") and not plug:shows("standby", "books"), "seções desligadas")
local t1 = textsOf(before)
local t2 = textsOf(panel())
T.ok(#t2 < #t1, "o painel ficou menor")

---------------------------------------------------------------------------
T.suite("6.6.7: botões da janela")
local full = 0
local real_full = plug.showFullSettings
plug.showFullSettings = function() full = full + 1 end
local p2 = plug:showPanelSettings(fake_screen)
p2.buttons[1].callback()
T.eq(full, 1, "\"Todos os ajustes…\" abre o menu completo")
-- 7.3: sem "Fechar": fechar pelo × (ou tocando fora) redesenha o painel
local p2b = plug:showPanelSettings(fake_screen)
rendered = 0
p2b._close_how = "×"
p2b:onCloseWidget()
T.eq(rendered, 1, "fechar pelo × redesenha o painel")
T.eq(#Popup.flatButtons(p2b.buttons), 1, "sem o botão Fechar")
plug.showFullSettings = real_full
plug.standby_screen = nil
rendered = 0
local p3 = plug:showPanelSettings(fake_screen)
findTaps(p3.pages)[1].tap_callback()
T.eq(rendered, 0, "painel fechado: nada a redesenhar")
UIManager.setDirty = real_dirty
for _, key in ipairs({ "weather", "agenda", "books", "stats", "tasks" }) do plug:setSectionShown("standby", key, true) end

---------------------------------------------------------------------------
T.suite("6.6.7: assinatura muda com qualquer ajuste")
local s1 = panel().repouso_sig
local s2 = panel().repouso_sig
T.eq(s1, s2, "sem mudança: mesma assinatura (só o relógio é atualizado)")
plug:setSetting("morning_summary", not plug:getSetting("morning_summary"))
T.ok(panel().repouso_sig ~= s2, "um ajuste trocado: assinatura nova")
