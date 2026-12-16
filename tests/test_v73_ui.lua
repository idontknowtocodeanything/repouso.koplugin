-- 7.3 (P0): medidas num lugar só e letra nas janelas, alvos de toque maiores,
-- "Mais…" nas janelas cheias de botões, sem "Fechar" onde há ×, nomes do
-- glossário e a tela de descanso com a hora do bloqueio num lugar só.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Popup = require("repouso_popup")
local Style = require("repouso_style")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

local function lastShown() return S.shown[#S.shown] end

---------------------------------------------------------------------------
T.suite("7.3: medidas num lugar só (repouso_style)")
T.eq(Style.TOUCH_MIN, 52, "alvo de toque mínimo")
T.eq(Style.TAB_H, 64, "barra de abas")
T.eq(Style.RULE, 3, "régua")
T.eq(Style.SIZES.title, 22, "título")
T.eq(Style.px(52), 52, "600×800: px iguais")
-- com a letra média, a conta é exatamente a da 7.2 (painel, janelas e tela)
Style.setScale("medium")
local base = 600
local same = true
for i = 10, 90 do
    local r = i / 1000
    for _, min in ipairs({ 7, 8, 10, 14, 20 }) do
        if Style.fsize(r, min) ~= math.max(min, math.floor(base * r + 0.5)) then same = false end
    end
end
T.ok(same, "letra média: mesmos tamanhos da 7.2")

T.suite("7.3: a escala da letra vale nas janelas")
Style.setScale("large")
T.eq(Popup.titleFace().size, math.floor(base * 0.036 * 1.12 + 0.5), "grande: título da janela")
T.eq(Popup.subFace().size, math.floor(base * 0.026 * 1.12 + 0.5), "grande: subtítulo da janela")
local large = Popup.titleFace().size
Style.setScale("small")
local small = Popup.titleFace().size
Style.setScale("medium")
local medium = Popup.titleFace().size
T.ok(small < medium and medium < large, "pequena < média < grande")
T.eq(medium, math.floor(base * 0.036 + 0.5), "média: igual à 7.2")
-- janela aberta por gesto com o painel nunca aberto: lê o ajuste
plug:setSetting("font_size", "large")
Style.setScale(nil)
T.eq(Style.scale(), 1.12, "sem painel aberto: a escala vem do ajuste")
local n0 = #S.shown
plug:onShowRepousoTasks()
local pop = lastShown()
T.ok(#S.shown > n0 and pop and pop.title, "tarefas abertas por gesto")
local function faceSizes(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.face) == "table" and w.face.size then acc[#acc + 1] = w.face.size end
    for _, c in ipairs(w) do faceSizes(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages", "content" }) do if type(w[k]) == "table" then faceSizes(w[k], acc, seen) end end
    return acc
end
local sizes = faceSizes(pop)
local has_large = false
for _, s in ipairs(sizes) do if s == large then has_large = true end end
T.ok(has_large, "o título da janela de tarefas já sai na letra grande")
-- mudar a letra no menu guarda a escala na hora
plug:setSetting("font_size", "medium")
Style.setScale("small")
T.eq(Style.scale(), 0.9, "escala guardada")
Style.setScale(nil)
T.eq(Style.scale(), 1, "volta ao ajuste (média)")
-- o painel montado guarda a escala do contexto (as janelas abertas depois seguem)
local ctx = plug:buildContext("standby")
ctx.font_scale = 1.12
V.build(ctx)
T.eq(Style.scale(), 1.12, "painel montado: as janelas seguem a mesma escala")
ctx.font_scale = 1
V.build(ctx)
T.eq(Style.scale(), 1, "e voltam com ele")
