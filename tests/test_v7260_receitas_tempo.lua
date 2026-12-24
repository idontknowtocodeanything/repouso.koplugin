-- 7.26: receitas: o tempo escrito num passo, contar, parar, o aviso do fim, sair e bloquear.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Text, I18n, Popup = require("repouso_recipe_text"), require("repouso_i18n"), require("repouso_popup")
local Share, UIM = require("pluginshare"), require("ui/uimanager")
I18n.setLanguage("pt")

T.suite("7.26: o tempo escrito no passo")
for text, want in pairs({
    ["Asse por 30 minutos, até dourar."] = 30, ["Leve ao forno a 180 °C por 1 h 30."] = 90, ["Asse 1h30min."] = 90,
    ["Cozinhe de 5 a 10 min."] = 5, ["Cozinhe por 5-10 minutos"] = 5, ["Cozinhe 5–10 minutos"] = 5, ["10 ou 15 minutos"] = 10,
    ["Deixe por 1 hora e meia."] = 90, ["Deixe 1 hora e 15 minutos"] = 75, ["meia hora no forno"] = 30, ["Espere uma hora"] = 60,
    ["1/2 hora"] = 30, ["½ hora"] = 30, ["1 1/2 hora"] = 90, ["1,5 hora"] = 90, ["Descanse 1 a 2 horas"] = 60,
    ["Asse por 40min"] = 40, ["Bake for 25 minutes."] = 25, ["Rest for half an hour"] = 30, ["1 hour and 20 minutes"] = 80,
    ["Hornea media hora"] = 30, ["Deja 1 hora y media"] = 90, ["Cozinhe por dez minutos"] = 10, ["Cozinhe 20 MINUTOS"] = 20,
    ["Asse 1 h e junte 2 ovos"] = 60, ["Asse 1 h 200 g"] = 60, ["Gele por 8 horas; asse 20 min"] = 20,
    ["Mexa a cada 5 minutos por 20 minutos"] = 20,
    ["Junte 200 g de farinha a 180 °C."] = false, ["Gele por 4 horas."] = false, ["Mexa por alguns minutos."] = false,
    ["Misture 2 ovos."] = false, [""] = false, ["minutos"] = false, ["0 minutos"] = false, ["Mexa a cada 5 minutos"] = false,
    ["1/0 hora"] = false, ["por 30, 40 minutos"] = 40, ["..., / min 5"] = false,
}) do T.eq(Text.minutes(text, 180) or false, want, text) end
T.ok(pcall(Text.minutes, ("á1 h "):rep(4000), 180), "texto enorme")

local recipe = { id = "r", title = "Arroz de forno", ingredients = { { items = { "arroz", "ovo" } } }, steps = { { items = {
    "Misture.", "Asse por 30 minutos.", "Espere 5 minutos.", "Sirva." } } } }
local prog = {}
local real = { r = package.loaded["repouso_recipes"], ui = package.loaded["repouso_recipe_ui"] }
package.loaded["repouso_recipe_ui"] = nil
package.loaded["repouso_recipes"] = { list = function() return { { id = "r", title = recipe.title, state = "ok" } } end,
    get = function() return recipe end, progress = function() return prog.r end, setProgress = function(_, p) prog.r = p end }
local UI = require("repouso_recipe_ui")

local old_time, old_now, old_dirty, old_flush = os.time, Popup.now, UIM.setDirty, Dashboard.flushSoft
local t0, shift, clock = old_time({ year = 2026, month = 12, day = 24, hour = 19, min = 5, sec = 20 }), 0, 100
os.time = function(t) return t and old_time(t) or t0 + shift end -- luacheck: ignore
Popup.now = function() clock = clock + 2; return clock end
Dashboard.flushSoft = function() end
local dirty = {}
UIM.setDirty = function(_, _, m, r) if type(m) == "function" then m, r = m() end; dirty[#dirty + 1] = { m, r } end
local function top() return S.shown[#S.shown] end
local function button(s, a) for _, b in ipairs(s.buttons) do if b.action == a then return b end end end
local function tapAt(s, x, y) local r = s:toScreen({ x = x, y = y, w = 1, h = 1 }); s:onTapRecipe(nil, { pos = { x = r.x, y = r.y } }) end
local function tap(s, a) local b = button(s, a); tapAt(s, b.x + b.w / 2, b.y + b.h / 2) end
local written
local TB, TW = require("ui/widget/textboxwidget"), require("ui/widget/textwidget")
local function paint(s)
    local a, b = TB.paintTo, TW.paintTo
    written = {}
    TB.paintTo = function(w) written[#written + 1] = tostring(w.text) end
    TW.paintTo = TB.paintTo
    local ok, err = pcall(s.paintTo, s, require("ffi/blitbuffer").new(600, 800), 0, 0)
    TB.paintTo, TW.paintTo = a, b
    T.ok(ok and not s.failed, "pinta: " .. tostring(err))
end
local function said(t) return table.concat(written, "|"):find(t, 1, true) ~= nil end

T.suite("7.26: contar")
UI.recipe(plug, "r"); tap(top(), "cook")
local k = top()
T.ok(not button(k, "count"), "passo sem tempo: sem botão")
tap(k, "next")
local b = button(k, "count")
T.eq(b.label, "Contar 30 min", "o tempo do passo no botão")
T.ok(b.h >= 54 and b.y >= k.text_y and b.y + b.h <= k.after_y, "54 de altura, entre o texto e o traço")
tapAt(k, 60, b.y - 3)
T.eq(k.step, 2, "errar o botão por pouco não vira o passo")
tap(k, "count"); paint(k)
T.ok(said("Faltam 30 min · até 19:35") and not button(k, "count"), "conta, no lugar do nome")
T.eq(button(k, "hold").label, "Parar o tempo", "e dá para parar")
tap(k, "next"); paint(k)
T.ok(said("Faltam 30 min") and not button(k, "count") and not button(k, "hold"), "em outro passo: só a contagem; um tempo por vez")
dirty = {}; shift = 60; S.runScheduled()
T.ok(#dirty == 1 and dirty[1][2].h <= 62 and dirty[1][1] == "ui", "por minuto, só a linha do tempo")
S.runScheduled()
T.eq(#dirty, 1, "nada muda, nada se redesenha")
tap(k, "clock")
T.eq(k.step, 2, "tocar no tempo leva ao passo dele")
shift = 120; tap(k, "hold"); paint(k)
T.ok(said("Tempo parado · 28 min") and button(k, "drop"), "parado, dá para encerrar")
shift = 600; S.runScheduled(); tap(k, "hold"); paint(k)
T.ok(said("Faltam 28 min · até 19:43"), "continua de onde parou")
tap(k, "peek"); paint(k)
T.ok(said("Faltam 28 min"), "também nos ingredientes")
tap(k, "peek"); tap(k, "hold"); tap(k, "drop")
T.ok(k.timer == nil and button(k, "count"), "encerrado")

T.suite("7.26: a tela acesa e o fim")
tap(k, "count"); shift = shift + 1750
tapAt(k, 5, 5); shift = shift - 1750
shift = shift + 1799; S.runScheduled()
T.ok(k.awake and Share.pause_auto_suspend and not k.over, "acesa enquanto conta")
tap(k, "next"); paint(k)
T.ok(said("Falta 1 min"), "o último minuto")
dirty = {}; shift = shift + 1; S.runScheduled()
T.ok(k.over and not k.timer and k.invert, "acabou: pisca")
paint(k)
T.ok(said("O tempo acabou") and said("30 min · passo 2") and said("Asse por 30 minutos.") and said("Toque para continuar"), "o aviso")
for _ = 1, 8 do S.runScheduled() end
T.ok(k.over and not k.invert and not k._blink, "para de piscar e o aviso fica")
Popup.now = function() return clock end; k.over_at = clock
tapAt(k, 500, 720)
T.ok(k.over and k.step == 3, "um toque que já vinha não apaga o aviso")
Popup.now = function() clock = clock + 2; return clock end
tapAt(k, 500, 720)
T.ok(not k.over and k.step == 3, "o toque seguinte volta ao passo, sem virar")
shift = shift + 1900; S.runScheduled()
T.ok(not k.awake and not Share.pause_auto_suspend, "e meia hora depois a tela pode dormir")

T.suite("7.26: bloquear com o tempo correndo")
tap(k, "count")
T.eq(k.timer.minutes, 5, "o do passo 3")
local ss, saw = {}, {}
local a1, a2 = TB.paintTo, TW.paintTo
TB.paintTo = function(w) saw[#saw + 1] = tostring(w.text) end; TW.paintTo = TB.paintTo
plug:showAsScreensaver(ss)
TB.paintTo, TW.paintTo = a1, a2; require("device").screen_saver_mode = nil
local at = os.date("%H:%M", k.timer.due)
T.ok(table.concat(saw, "|"):find("O tempo acaba às " .. at .. ". Bloqueado, o Kindle não avisa.", 1, true), "a tela de descanso diz a hora e que não avisa")
k:onSuspend()
local n = #S.pending()
T.ok(not Share.pause_auto_suspend and k.timer, "bloqueado: nada segura o Kindle, e a conta segue pela hora")
shift = shift + 3600
k:onResume()
T.ok(k.over and k.step == 3 and k.awake, "acordou depois do fim: o aviso, no mesmo passo")
paint(k)
T.ok(said("5 min · passo 3 · " .. at), "com a hora em que acabou")
k:onSuspend(); T.eq(#S.pending(), n, "bloquear de novo: nada fica piscando")
k:onResume(); k:onClose()
T.ok(not k.over and not k.closed, "a tecla Voltar fecha só o aviso")

T.suite("7.26: hora atrasada, girar e sair")
tap(k, "count"); shift = shift - 7200; S.runScheduled()
T.ok(k.timer and k.timer.due - os.time() <= 300, "a hora do Kindle voltou: recomeça, sem durar horas")
for _ = 1, 3 do
    tap(k, "turn"); paint(k)
    T.ok(said("5 min"), "girado: " .. k:angle())
    local x = button(k, "hold")
    T.ok(x.x + x.w <= k.m + k.tw and x.y + x.h <= k.after_y, "botão no lugar")
end
tap(k, "back"); local s = top(); paint(s)
T.ok(s.timer and said("5 min"), "na receita, a contagem continua")
tap(s, "text")
T.ok(s.above == top() and top().fullscreen, "o texto por cima")
shift = shift + 300; S.runScheduled()
T.ok(s.over and s.above == nil, "lendo o texto todo: a janela sai da frente do aviso")
s:onClose(); tap(s, "cook"); k = top(); tap(k, "count"); shift = shift + 61
tap(k, "back"); s = top(); tap(s, "back")
local undo = top()
T.eq(undo.text, "Tempo encerrado: faltavam 4 min", "sair encerra o tempo e avisa")
T.ok(not Share.pause_auto_suspend, "sem segurar a tela")
undo.fn(); s = top()
T.ok(s.name == "repouso_recipe" and s.timer and s.awake, "Desfazer volta com ele")
s:onClose()
for lang, w in pairs({ en = "Time 30 min", es = "Contar 30 min" }) do
    I18n.setLanguage(lang); prog.r = nil
    UI.recipe(plug, "r"); tap(top(), "cook"); k = top(); tap(k, "next")
    T.eq(button(k, "count").label, w, lang); tap(k, "count"); paint(k); T.ok(said(lang == "en" and "30 min left · until" or "Faltan 30 min · hasta"), lang)
    k:onClose()
end
I18n.setLanguage("pt")

T.suite("7.26: um passo em partes")
prog.r, recipe.steps = nil, { { items = { "Refogue por 8 minutos. " .. ("Mexa com calma e sem pressa nenhuma. "):rep(24)
    .. "Cozinhe por 20 minutos. " .. ("Prove o sal e mexa de novo. "):rep(40), "Sirva." } } }
UI.recipe(plug, "r"); tap(top(), "cook"); k = top()
T.ok(#k.parts >= 3, "em partes")
local seen = {}
for i = 1, #k.parts do
    local want, c = Text.minutes(k.parts[i], 180), button(k, "count")
    T.eq(c and c.label, want and "Contar " .. want .. " min", "parte " .. i .. ": só o tempo escrito nela")
    if want then seen[want] = i end
    if want == 20 then tap(k, "count") end
    tap(k, "next")
end
T.ok(seen[8] == 1 and (seen[20] or 0) > 1, "os dois tempos aparecem")
T.eq(k.timer.minutes, 20, "conta o da parte em que se tocou")
tap(k, "clock")
T.ok(k.step == 1 and k.part == seen[20], "e o toque no tempo volta a essa parte")
k:onClose()

os.time, Popup.now, UIM.setDirty, Dashboard.flushSoft = old_time, old_now, old_dirty, old_flush -- luacheck: ignore
package.loaded["repouso_recipes"], package.loaded["repouso_recipe_ui"] = real.r, real.ui
plug:setSetting("recipe_angle", nil)
Share.pause_auto_suspend = false
S.runScheduled()
