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

---------------------------------------------------------------------------
T.suite("7.3: alvos de toque de pelo menos 52 px")
local Geom = require("ui/geometry")
local A, B = { note = "a" }, { note = "b" }
-- duas linhas de ~27 px (lista de notas), com folga entre elas
local hits = { { action = A, hit = { x = 36, y = 100, w = 528, h = 27 } },
    { action = B, hit = { x = 36, y = 160, w = 528, h = 27 } } }
T.eq(Dashboard.hitAt(hits, { x = 200, y = 110 }), A, "toque exato")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 113 + 20 }), A, "20 px abaixo do meio da linha: abre a linha")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 165 }), B, "toque exato na vizinha: a vizinha")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 150 }), B, "na folga das duas: a de centro mais perto")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 400 }), nil, "longe de tudo: nada")
-- linhas coladas: o toque exato sempre vence a folga
local glued = { { action = A, hit = { x = 0, y = 100, w = 600, h = 27 } }, { action = B, hit = { x = 0, y = 127, w = 600, h = 27 } } }
T.eq(Dashboard.hitAt(glued, { x = 10, y = 128 }), B, "coladas: toque exato na de baixo")
T.eq(Dashboard.hitAt(glued, { x = 10, y = 126 }), A, "coladas: toque exato na de cima")
-- ícone pequeno: a área cresce também na horizontal
local icon = { { action = A, hit = { x = 300, y = 300, w = 20, h = 20 } } }
T.eq(Dashboard.hitAt(icon, { x = 290, y = 290 }), A, "ícone de 20 px: toque a 10 px fora")
T.eq(Dashboard.hitAt(icon, { x = 270, y = 310 }), nil, "fora dos 52 px: nada")

-- janela: a mesma folga, e a posição vai junto
local tapped, tapped_pos = nil, nil
local function row(name, y)
    local w = { tap_callback = function(p) tapped, tapped_pos = name, p end, dimen = Geom:new{ x = 40, y = y, w = 500, h = 27 } }
    w.getSize = function() return { w = 500, h = 27 } end
    return w
end
local VG = require("ui/widget/verticalgroup")
local page = VG:new{ row("a", 200), row("b", 260) }
local pp = Popup:new{ title = "Notas", content = page }
pp.frame = pp.frame or {}
pp.frame.dimen = Geom:new{ x = 20, y = 100, w = 560, h = 500 }
pp.closed_by = nil
local closed = false
local orig_close = pp.close
pp.close = function(self, why) closed = why; return orig_close and orig_close(self, why) end
pp:onTapOutside(nil, { pos = { x = 100, y = 213 + 20 } })
T.eq(tapped, "a", "janela: 20 px abaixo do meio da linha abre a linha")
T.ok(tapped_pos and tapped_pos.y == 233, "janela: a posição do toque vai para tap_callback")
tapped = nil
pp:onTapOutside(nil, { pos = { x = 100, y = 265 } })
T.eq(tapped, "b", "janela: toque exato na vizinha")
tapped = nil
pp:onTapOutside(nil, { pos = { x = 100, y = 450 } })
T.eq(tapped, nil, "janela: longe das linhas não abre nada")
T.ok(not closed, "e dentro do cartão não fecha")
pp:onTapOutside(nil, { pos = { x = 5, y = 50 } })
T.ok(closed, "toque fora do cartão fecha")
T.ok(pp.close_box.w >= 52 and pp.close_box.h >= 52, "× com pelo menos 52 × 52 px")

-- abas: 64 px de altura e marcador de 3 px; a página Hoje cabe em todos os modelos
for _, m in ipairs(Dashboard.MODES) do
    if not m.auto then
        plug:applyMode(m.key)
        for _, fs in ipairs({ "small", "medium", "large" }) do
            plug:setSetting("font_size", fs)
            local c = plug:buildContext("standby")
            c.pages, c.page = V.PAGES, "today"
            local v = V.build(c)
            local inner = v[1] and v[1][1] and v[1][1][1]
            local sum = 0
            for _, ch in ipairs(inner or {}) do sum = sum + ch:getSize().h end
            local tabs = v.repouso_marks and v.repouso_marks.pages
            if not (inner and sum <= 725 and tabs and tabs:getSize().h >= 64) then
                T.ok(false, m.name .. " (" .. fs .. "): página Hoje com abas de 64 px cabe (" .. sum .. ")")
            else
                T.ok(true, m.name .. " (" .. fs .. "): cabe")
            end
        end
    end
end
plug:setSetting("font_size", "medium")
plug:applyMode("full")
local c = plug:buildContext("standby")
c.pages, c.page = V.PAGES, "today"
local tabs = V.pageDots(c, 528)
local found_rule = false
local function walkRule(w, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    if w.dimen and w.background and w.dimen.h == 3 then found_rule = true end
    for _, ch in ipairs(w) do walkRule(ch, seen) end
end
walkRule(tabs)
T.ok(found_rule, "marcador da aba atual com 3 px")
