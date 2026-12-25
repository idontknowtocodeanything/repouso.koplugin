--[[--
7.9: a barra do caderno, no arranjo e no comportamento da do Ink Away
(https://github.com/EmirErtorer/ink-away.koplugin, docs/FEATURES.md,
"Toolbar"): Caneta, Borracha, Formas, Desfazer, Refazer, Ajustes, Páginas,
Arquivo e Sair, em qualquer lado da tela, e recolhível. Toque numa ferramenta
para usar; toque de novo para a folha de ajustes dela. Nenhum código do Ink
Away foi copiado: só a disposição e os nomes.

Só medidas, ícones e a lista dos ajustes (sem estado): a tela fica em
repouso_handnote_ui.lua.
]]
local HN = require("repouso_handnote")

local Tools = {}

Tools.TOOLS = {
    { key = "pen", label = "Caneta" }, { key = "eraser", label = "Borracha" }, { key = "shapes", label = "Formas" },
    { key = "undo", label = "Desfazer" }, { key = "redo", label = "Refazer" }, { key = "settings", label = "Ajustes" },
    { key = "pages", label = "Páginas" }, { key = "file", label = "Arquivo" }, { key = "close", label = "Sair" },
}
-- as que ficam escolhidas (as outras fazem algo e pronto)
Tools.MODES = { pen = true, eraser = true, shapes = true }
Tools.SIDES = { "top", "bottom", "left", "right" }
Tools.SIDE_NAMES = { top = "Em cima", bottom = "Embaixo", left = "À esquerda", right = "À direita" }
Tools.SHAPES = { "line", "arrow", "rect", "ellipse" }
Tools.SHAPE_NAMES = { line = "Linha", arrow = "Seta", rect = "Retângulo", ellipse = "Elipse" }
Tools.ERASERS = { 12, 24, 44 }
Tools.ERASER_NAMES = { "Pequena", "Média", "Grande" }
Tools.STAB = { 1, 0.55, 0.32 } -- 7.9: o estabilizador (média móvel): desligado, leve, forte
Tools.GAPS = { 0.8, 1, 1.35 }
Tools.GAP_NAMES = { "Estreito", "Médio", "Largo" }
Tools.PAPER_NAMES = { lines = "Pautada", grid = "Quadriculada", dots = "Pontilhada", blank = "Lisa" }

-- ---------------------------------------------------------------- ícones
local function line(bb, x0, y0, x1, y1, w, c) HN.drawSegment(bb, 0, 0, x0, y0, x1, y1, w, c) end
local function box(bb, x0, y0, x1, y1, w, c)
    line(bb, x0, y0, x1, y0, w, c); line(bb, x1, y0, x1, y1, w, c)
    line(bb, x1, y1, x0, y1, w, c); line(bb, x0, y1, x0, y0, w, c)
end
local function arrowHead(bb, cx, cy, s, c, w, dir)
    line(bb, cx - dir * s * 0.45, cy, cx - dir * s * 0.2, cy - s * 0.25, w, c)
    line(bb, cx - dir * s * 0.45, cy, cx - dir * s * 0.2, cy + s * 0.25, w, c)
end
local ICONS = {
    pen = function(bb, cx, cy, s, c, w)
        line(bb, cx - s * 0.4, cy + s * 0.4, cx + s * 0.3, cy - s * 0.3, w + 1, c)
        line(bb, cx + s * 0.3, cy - s * 0.3, cx + s * 0.42, cy - s * 0.42, w, c)
        line(bb, cx - s * 0.5, cy + s * 0.5, cx - s * 0.38, cy + s * 0.38, w, c)
    end,
    eraser = function(bb, cx, cy, s, c, w)
        local x0, y0, x1, y1 = cx - s * 0.45, cy - s * 0.2, cx + s * 0.45, cy + s * 0.25
        box(bb, x0, y0, x1, y1, w, c)
        bb:paintRect(math.floor(x0), math.floor(y0), math.floor(s * 0.35), math.floor(y1 - y0), c)
        line(bb, cx - s * 0.5, cy + s * 0.48, cx + s * 0.5, cy + s * 0.48, math.max(1, w - 1), c)
    end,
    shapes = function(bb, cx, cy, s, c, w)
        box(bb, cx - s * 0.48, cy - s * 0.05, cx + s * 0.05, cy + s * 0.48, w, c)
        local pts = HN.shapePoints("ellipse", cx - s * 0.15, cy - s * 0.48, cx + s * 0.48, cy + s * 0.15)
        for k = 1, #pts - 3, 2 do line(bb, pts[k], pts[k + 1], pts[k + 2], pts[k + 3], w, c) end
    end,
    undo = function(bb, cx, cy, s, c, w)
        line(bb, cx - s * 0.45, cy, cx + s * 0.25, cy, w, c)
        line(bb, cx + s * 0.25, cy, cx + s * 0.45, cy + s * 0.25, w, c)
        arrowHead(bb, cx, cy, s, c, w, 1)
    end,
    redo = function(bb, cx, cy, s, c, w)
        line(bb, cx + s * 0.45, cy, cx - s * 0.25, cy, w, c)
        line(bb, cx - s * 0.25, cy, cx - s * 0.45, cy + s * 0.25, w, c)
        arrowHead(bb, cx, cy, s, c, w, -1)
    end,
    settings = function(bb, cx, cy, s, c, w)
        for k = -1, 1 do
            local y = cy + k * s * 0.32
            line(bb, cx - s * 0.48, y, cx + s * 0.48, y, w, c)
            local kx = cx + k * s * 0.22
            bb:paintRect(
                math.floor(kx - s * 0.08),
                math.floor(y - s * 0.1),
                math.max(2, math.floor(s * 0.16)),
                math.max(2, math.floor(s * 0.2)),
                c
            )
        end
    end,
    pages = function(bb, cx, cy, s, c, w)
        box(bb, cx - s * 0.42, cy - s * 0.3, cx + s * 0.18, cy + s * 0.5, w, c)
        line(bb, cx - s * 0.22, cy - s * 0.5, cx + s * 0.4, cy - s * 0.5, w, c)
        line(bb, cx + s * 0.4, cy - s * 0.5, cx + s * 0.4, cy + s * 0.3, w, c)
    end,
    file = function(bb, cx, cy, s, c, w)
        local x0, y0, x1, y1 = cx - s * 0.36, cy - s * 0.48, cx + s * 0.36, cy + s * 0.48
        line(bb, x0, y0, x1 - s * 0.22, y0, w, c); line(bb, x1 - s * 0.22, y0, x1, y0 + s * 0.22, w, c)
        line(bb, x1, y0 + s * 0.22, x1, y1, w, c); line(bb, x1, y1, x0, y1, w, c); line(bb, x0, y1, x0, y0, w, c)
        line(bb, x1 - s * 0.22, y0, x1 - s * 0.22, y0 + s * 0.22, math.max(1, w - 1), c)
        line(bb, x1 - s * 0.22, y0 + s * 0.22, x1, y0 + s * 0.22, math.max(1, w - 1), c)
    end,
    close = function(bb, cx, cy, s, c, w)
        line(bb, cx - s * 0.38, cy - s * 0.38, cx + s * 0.38, cy + s * 0.38, w + 1, c)
        line(bb, cx + s * 0.38, cy - s * 0.38, cx - s * 0.38, cy + s * 0.38, w + 1, c)
    end,
    hand = function(bb, cx, cy, s, c, w) -- quatro setas: mover
        line(bb, cx - s * 0.45, cy, cx + s * 0.45, cy, w, c); line(bb, cx, cy - s * 0.45, cx, cy + s * 0.45, w, c)
        for k = -1, 1, 2 do
            line(bb, cx + k * s * 0.45, cy, cx + k * s * 0.3, cy - s * 0.15, w, c)
            line(bb, cx + k * s * 0.45, cy, cx + k * s * 0.3, cy + s * 0.15, w, c)
            line(bb, cx, cy + k * s * 0.45, cx - s * 0.15, cy + k * s * 0.3, w, c)
            line(bb, cx, cy + k * s * 0.45, cx + s * 0.15, cy + k * s * 0.3, w, c)
        end
    end,
    zoom = function(bb, cx, cy, s, c, w)
        local pts = HN.shapePoints("ellipse", cx - s * 0.45, cy - s * 0.45, cx + s * 0.2, cy + s * 0.2)
        for k = 1, #pts - 3, 2 do line(bb, pts[k], pts[k + 1], pts[k + 2], pts[k + 3], w, c) end
        line(bb, cx + s * 0.12, cy + s * 0.12, cx + s * 0.45, cy + s * 0.45, w + 1, c)
    end,
}
Tools.ICONS = ICONS
--- 7.9.2: os ícones Solar (icons/), como os das abas; sem o SVG, os desenhos acima
Tools.SVG = {
    pen = "hn_caneta",
    eraser = "hn_borracha",
    shapes = "hn_formas",
    undo = "hn_desfazer",
    redo = "hn_refazer",
    settings = "nav_ajustes",
    pages = "hn_paginas",
    file = "hn_arquivo",
    close = "nav_fechar",
    hand = "hn_mover",
    zoom = "hn_zoom",
}
function Tools.icon(bb, key, cx, cy, s, fg, active)
    s = math.floor(s)
    local V = package.loaded["repouso_view"]
    local w = V and Tools.SVG[key] and V.icon(Tools.SVG[key], s)
    if not w then return ICONS[key](bb, cx, cy, s, fg, 2) end
    if active then w.invert = not w.invert end -- o quadrado do ícone já vem com o fundo
    w:paintTo(bb, math.floor(cx - s / 2), math.floor(cy - s / 2))
    if w.free then w:free() end
end

-- ---------------------------------------------------------------- medidas
--- As medidas da tela: a barra (num lado, ou recolhida), a folha e a barra
--- das páginas (‹ · página · › · +). `o`: { W, H, m, touch, side, folded,
--- tool_face_size, longest }. Devolve { buttons, bar, canvas, handle, vertical }.
function Tools.layout(o)
    local W, H, m, touch = o.W, o.H, o.m, o.touch
    local side = o.side or "top"
    local tools = {} -- 7.20: com a faixa da hora, quem sai é o Fechar dela
    for _, t in ipairs(Tools.TOOLS) do
        -- 7.28: num desenho solto, sem Páginas (os outros desenhos estão em Notas)
        if not (o.head and t.key == "close" or o.no_pages and t.key == "pages") then tools[#tools + 1] = t end
    end
    local n = #tools
    local out = { buttons = {}, side = side, vertical = side == "left" or side == "right" }
    local nav_h = math.max(touch, math.floor(H * 0.066))
    local bar_h = math.max(touch, math.floor(H * 0.08))
    local bar_w = math.max(touch, math.floor(W * 0.13))
    -- a barra das páginas fica do lado oposto (no lado de baixo, com a barra na lateral)
    local nav_top = side == "bottom"
    local top, bottom, left, right = m + (o.head or 0), H - m, m, W - m
    if nav_top then top = top + nav_h + m else bottom = bottom - nav_h - m end
    local nav_y = nav_top and m or (H - m - nav_h)
    if not o.folded then
        if side == "top" then
            out.bar = { x = m, y = top, w = W - 2 * m, h = bar_h }
            top = top + bar_h + m
        elseif side == "bottom" then
            out.bar = { x = m, y = bottom - bar_h, w = W - 2 * m, h = bar_h }
            bottom = bottom - bar_h - m
        elseif side == "left" then
            out.bar = { x = m, y = top, w = bar_w, h = bottom - top }
            left = left + bar_w + m
        else
            out.bar = { x = W - m - bar_w, y = top, w = bar_w, h = bottom - top }
            right = right - bar_w - m
        end
        local b = out.bar
        for k, t in ipairs(tools) do
            local r
            if out.vertical then
                local th = math.floor(b.h / n)
                r = { x = b.x, y = b.y + (k - 1) * th, w = b.w, h = (k == n) and (b.h - th * (n - 1)) or th }
            else
                local tw = math.floor(b.w / n)
                r = { x = b.x + (k - 1) * tw, y = b.y, w = (k == n) and (b.w - tw * (n - 1)) or tw, h = b.h }
            end
            r.tool, r.label, r.action = t.key, t.label, { [t.key] = true }
            out.buttons[#out.buttons + 1] = r
        end
    end
    out.canvas = { x = left, y = top, w = right - left, h = bottom - top }
    -- embaixo (ou em cima): ‹ · a página e a data · › · a lupa (7.10) · +
    local bw = math.max(touch, math.floor(W * 0.14))
    local nav = { { "‹", { prev = true }, bw }, { "", { info = true }, 0 }, { "›", { next = true }, bw },
        { "", { zoom_bar = true }, touch }, { "+", { new = true }, bw } }
    -- 7.9.2: recolhida, o botão que traz a barra de volta fica aqui, fora da folha
    if o.folded then table.insert(nav, side == "left" and 1 or #nav + 1, { "", { unfold = true }, touch }) end
    local mid = W - 2 * m - (#nav - 1) * m
    for _, it in ipairs(nav) do mid = mid - it[3] end
    local x = m
    for _, it in ipairs(nav) do
        if it[2].info then it[3] = mid end
        out.buttons[#out.buttons + 1] =
            { x = x, y = nav_y, w = it[3], h = nav_h, label = it[1], action = it[2], nav = true }
        x = x + it[3] + m
    end
    out.nav_line = nav_top and (m + nav_h + math.floor(m / 2)) or (H - m - nav_h - math.floor(m / 2))
    return out
end

-- ---------------------------------------------------------------- folhas
--- Os ajustes de cada ferramenta. `st`: o estado da tela ({ pen_kind, size,
--- stab, eraser_mode, eraser, shape, straighten, side, folded, paper, gap,
--- raw, raw_ok, ids, index, can_type, has_inkaway, used }). Cada item: { label, action, on }
--- ou { head, cells = { {label, action, on, sample} } }.
function Tools.panelItems(kind, st, T)
    local items = {}
    local function cells(head, list) items[#items + 1] = { head = head and T(head) or nil, cells = list } end
    if kind == "pen" then
        -- 7.27: só o essencial; o que saiu aparece para quem o usa, até escolher outro
        for _, t in ipairs(HN.PEN_TYPES) do
            if not t.old or st.pen_kind == t.key then
                local w, g = HN.penStyle(t.key, st.size)
                items[#items + 1] = {
                    label = T(t.name),
                    action = { set_pen = t.key },
                    radio = true,
                    on = st.pen_kind == t.key,
                    sample = w,
                    gray = g,
                }
            end
        end
        local sz = {}
        for i in ipairs(HN.SIZES) do
            if HN.MAIN_SIZES[i] or st.size == i then
                local w = HN.penStyle(st.pen_kind, i)
                sz[#sz + 1] = { action = { set_size = i }, on = st.size == i, dot = w }
            end
        end
        cells("Tamanho", sz)
        items[#items + 1] = {
            label = T("Alisar a linha tremida") .. (st.stab == 3 and " · " .. T("forte") or ""),
            action = { set_stab = st.stab > 1 and 1 or 2 },
            check = true,
            on = st.stab > 1,
        }
        items[#items + 1] = {
            label = T("Segurar para endireitar"),
            action = { toggle_straight = true },
            check = true,
            on = st.straighten,
        }
    elseif kind == "eraser" then
        cells("Apagar", {
            { label = T("O traço inteiro"), action = { set_emode = "stroke" }, on = st.eraser_mode ~= "area" },
            { label = T("Só a área"), action = { set_emode = "area" }, on = st.eraser_mode == "area" } })
        local es = {}
        for i, nm in ipairs(Tools.ERASER_NAMES) do
            es[#es + 1] = { label = T(nm), action = { set_eraser = i }, on = st.eraser == i }
        end
        cells("Tamanho", es)
        items[#items + 1] = { label = T("Limpar a página"), action = { clear = true } }
    elseif kind == "shapes" then
        local sh = {}
        for _, k in ipairs(Tools.SHAPES) do
            sh[#sh + 1] = {
                label = T(Tools.SHAPE_NAMES[k]),
                action = { set_shape = k },
                on = st.tool == "shapes" and st.shape == k,
            }
        end
        cells("Forma · arraste na página", sh)
    elseif kind == "settings" then
        -- 7.28: o papel e recolher; o resto, só para quem já o mudou (`used`)
        local used = st.used or {}
        local sd = {}
        for _, k in ipairs(Tools.SIDES) do
            sd[#sd + 1] = { label = T(Tools.SIDE_NAMES[k]), action = { set_side = k }, on = st.side == k }
        end
        if used.side and not st.clock then cells("Barra", sd) end -- 7.20: no relógio de mesa, sempre em cima
        items[#items + 1] = { label = T("Recolher a barra"), action = { fold = true } }
        local pp = {}
        for _, k in ipairs(HN.PAPERS) do
            pp[#pp + 1] = { label = T(Tools.PAPER_NAMES[k]), action = { set_paper = k }, on = st.paper == k }
        end
        cells("Página", pp)
        local gp = {}
        for i, nm in ipairs(Tools.GAP_NAMES) do
            gp[#gp + 1] = { label = T(nm), action = { set_gap = i }, on = st.gap == i }
        end
        if used.gap then cells("Espaço das linhas", gp) end
        if used.raw and st.raw_ok then
            items[#items + 1] = {
                label = T("Traço fluido (toque direto)"),
                action = { toggle_raw = true },
                check = true,
                on = st.raw,
            }
        end
    elseif kind == "pages" then
        local ids = st.ids or {}
        local n = #ids
        -- 7.9.2: a página aberta sempre na lista; "Mais novas/antigas" anda de 5 em 5
        local top = st.pages_top or (st.index and st.index < n - 4 and math.min(n, st.index + 2)) or n
        top = math.max(math.min(5, n), math.min(n, top))
        if top < n then
            items[#items + 1] = { label = T("Mais novas"), action = { pages_top = math.min(n, top + 5) } }
        end
        for i = top, math.max(1, top - 4), -1 do
            items[#items + 1] = { label = string.format(st.loose and T("Desenho %d") or T("Página %d"), i) .. "  ·  " .. HN.idDate(ids[i]),
                action = { open_page = i }, pick = true, on = st.index == i }
        end
        if top > 5 then items[#items + 1] = { label = T("Mais antigas"), action = { pages_top = top - 5 } } end
        if n == 0 then items[#items + 1] = { label = T("Nenhuma página gravada ainda"), action = { noop = true } } end
    elseif kind == "file" then
        -- 7.23: a página nova é no "+"; aqui, a folha vira uma nota com texto
        if st.can_type then items[#items + 1] = { label = T("Escrever com o teclado"), action = { type_note = true } } end
        items[#items + 1] = { label = T("Duplicar esta página"), action = { duplicate = true } }
        if (st.used or {}).layers then
            items[#items + 1] = { label = T("Camadas"), action = { layers = true } }
        end
        items[#items + 1] = { label = T("Guardar como imagem (PNG)"), action = { export = true } }
        if st.has_inkaway then
            items[#items + 1] = { label = T("Sincronizar com o Ink Away"), action = { send = true } }
            items[#items + 1] = { label = T("Biblioteca do Ink Away"), action = { inkaway = true } }
        end
        items[#items + 1] = { label = T("Apagar esta página"), action = { delete = true } } -- 7.24: por último
    elseif kind == "layers" then -- 7.10: de cima para baixo, como estão na folha
        local ls = st.layers or { { id = 1 } }
        local at = 1
        for i = #ls, 1, -1 do
            local l = ls[i]
            if l.id == st.layer then at = i end
            cells(nil, {
                { label = string.format(T("Camada %d"), i), action = { set_layer = l.id }, on = l.id == st.layer },
                {
                    label = l.hidden and T("Oculta · mostrar") or T("À vista · ocultar"),
                    action = { toggle_layer = l.id },
                },
            })
        end
        if #ls < HN.Layers.MAX then
            items[#items + 1] = { label = "+  " .. T("Nova camada"), action = { add_layer = true } }
        end
        if #ls > 1 then
            cells(string.format(T("Camada %d"), at), {
                { label = T("Subir"), action = { layer_up = true } },
                { label = T("Descer"), action = { layer_down = true } },
                { label = T("Juntar"), action = { layer_merge = true } },
                { label = T("Apagar"), action = { layer_remove = true } },
            })
        end
    end
    return items
end

--- A folha de ajustes da ferramenta, junto do botão (abaixo de uma barra em
--- cima, acima de uma embaixo, ao lado de uma lateral).
function Tools.panelBox(L, kind, items, W, H, m, ih)
    local anchor
    for _, b in ipairs(L.buttons) do if b.tool == kind then anchor = b end end
    local pad = math.floor(ih * 0.27) -- 7.9.2: uma margem só para rótulos, linhas e células
    local h = 2 * pad
    for _, it in ipairs(items) do it.h = it.head and math.floor(ih * 1.65) or ih; h = h + it.h end
    local cv = L.canvas
    local cols = (W > H and h > cv.h - m) and 2 or 1 -- 7.20: em paisagem, o que não cabe vai em duas colunas
    local split = #items
    if cols == 2 then
        local all, sum = h - 2 * pad, 0
        for i, it in ipairs(items) do
            if sum >= all / 2 then break end
            sum, split = sum + it.h, i
        end
        h = 2 * pad + math.max(sum, all - sum)
    end
    h = math.min(h, cv.h - m)
    local pw = cols == 2 and W - 2 * m or math.min(
        W - 2 * m,
        math.max(math.floor(W * (kind == "settings" and 0.9 or 0.66)), anchor and anchor.w * 3 or 0)
    )
    local px, py
    if L.vertical and anchor then
        px = L.side == "left" and (anchor.x + anchor.w + 2 * m) or (anchor.x - 2 * m - pw)
        py = math.max(cv.y, math.min(anchor.y, cv.y + cv.h - h))
        if L.side == "right" and px < m then pw, px = pw - (m - px), m end
        pw = math.min(pw, W - m - px)
    elseif anchor then
        px = math.max(m, math.min(anchor.x, W - m - pw))
        py = L.side == "bottom" and (anchor.y - 2 * m - h) or (anchor.y + anchor.h + 2 * m)
    else
        px, py = W - m - pw, cv.y + m
    end
    local y = py + pad
    local iw = cols == 2 and math.floor((pw - 3 * pad) / 2) or pw - 2 * pad
    for i, it in ipairs(items) do
        if i == split + 1 then y = py + pad end
        it.x, it.y, it.w = px + pad + (i > split and iw + pad or 0), y, iw
        if it.cells then
            local n = #it.cells
            local gap = math.floor(ih * 0.08) -- 4 px, como os botões da página Notas
            local top = it.head and (y + it.h - ih - 2 * gap) or y
            local cw = math.floor((it.w + gap) / n)
            for k, c in ipairs(it.cells) do
                c.x, c.y, c.h = it.x + (k - 1) * cw, top, ih
                c.w = (k == n) and (it.w - cw * (n - 1)) or (cw - gap)
            end
        end
        y = y + it.h
    end
    return { kind = kind, x = px, y = py, w = pw, h = h, items = items }
end

return Tools
