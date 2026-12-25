--[[--
7.6.9: notas feitas à mão (caderno no desenho dos cadernos de e-ink).
Só a lógica, sem tela: os traços de uma página, a borracha, desfazer e
refazer, o arquivo e o desenho de cada traço numa imagem. A tela fica em
repouso_handnote_ui.lua.

Arquivo (texto, um traço por linha, coordenadas inteiras na página):
    repouso-tinta 1 <largura> <altura>
    <espessura> x,y x,y ...   ou   <espessura>:<cinza>:<ponta> x,y ...
(7.9: o cinza, 0 preto a 255 branco, e a ponta "s" quadrada; sem eles, preto
e redonda, como antes. 7.10: quartos de pixel no que foi escrito com zoom.
Da 7.10 à 7.30 havia camadas: a do traço no fim, <espessura>:<cinza>:<ponta>:
<camada>, e uma linha "camada <número> [oculta] [atual]" por camada, de baixo
para cima. 7.31: lidas numa folha só, veja `flatten`.)
]]
local HN = {}

HN.PENS = { 2, 4, 7 }     -- fina, média, grossa (px da página)
HN.ERASER = 18            -- raio da borracha
HN.ERASERS = { 18, 40 }   -- 7.7: pequena e grande
HN.MIN_STEP = 2           -- pontos mais perto que isto não entram
HN.MAX_POINTS = 4000      -- por traço (um traço gigante é cortado)
HN.MAX_STROKES = 3000     -- por página
HN.PAPERS = { "lines", "grid", "dots", "blank" }

-- 7.9: as canetas, como as do Ink Away (nome, cinza e ponta); o tamanho é
-- um dos HN.SIZES. O marcador fica embaixo da tinta (desenhado antes).
-- 7.27: `old`: quase igual à Caneta na tela de 16 cinzas; saiu da folha dela,
-- menos para quem ainda a usa (os traços guardam a própria espessura e cinza).
HN.PEN_TYPES = {
    { key = "fine", name = "Caneta", g = 0 },
    { key = "gel", name = "Gel", g = 0, extra = 1, old = true },
    { key = "ballpoint", name = "Esferográfica", g = 0x33, old = true },
    { key = "pencil", name = "Lápis", g = 0x77, tip = "s" },
    { key = "marker", name = "Marcador", g = 0xB8, tip = "s", scale = 3, under = true },
}
HN.PEN_BY_KEY = {}
for _, t in ipairs(HN.PEN_TYPES) do HN.PEN_BY_KEY[t.key] = t end
HN.SIZES = { 1, 2, 4, 7, 10, 14 } -- 7.9: 2, 4 e 7 são as três canetas de antes
HN.MAIN_SIZES = { [2] = true, [3] = true, [4] = true } -- 7.27: as que a folha oferece

--- A espessura e o cinza da caneta `kind` (chave) no tamanho `size` (índice).
function HN.penStyle(kind, size)
    local t = HN.PEN_BY_KEY[kind] or HN.PEN_TYPES[1]
    local w = (HN.SIZES[size] or HN.SIZES[2]) * (t.scale or 1) + (t.extra or 0)
    return math.max(1, math.floor(w + 0.5)), t.g or 0, t.tip, t.under
end

--- Página nova, do tamanho da área de desenho.
function HN.new(w, h)
    return { v = 1, w = math.floor(w), h = math.floor(h), strokes = {}, ops = {}, redo = {} }
end

local function clamp(v, lo, hi) return v < lo and lo or v > hi and hi or v end

-- 7.10: com zoom, a página guarda quartos de pixel (a letra ampliada sai lisa)
local function snap(p, v)
    if p.fine then return math.floor(v * 4 + 0.5) / 4 end
    return math.floor(v + 0.5)
end

HN.MAX_OPS = 200        -- passos que dá para desfazer
HN.MAX_TOTAL = 150000   -- 7.7.1: pontos na página inteira (memória do Kindle)

-- 7.7.1: toda ação entra no histórico por aqui (com teto)
local function pushOp(p, op)
    p.ops = p.ops or {}
    p.ops[#p.ops + 1] = op
    if #p.ops > HN.MAX_OPS then table.remove(p.ops, 1) end
end
HN.pushOp = pushOp

--- Começa um traço em (x, y) com a espessura `width`.
function HN.begin(p, x, y, width, gray, tip, under)
    if #p.strokes >= HN.MAX_STROKES or (p.total or 0) >= HN.MAX_TOTAL then return nil end
    p.total = (p.total or 0) + 1
    x, y = clamp(snap(p, x), 0, p.w - 1), clamp(snap(p, y), 0, p.h - 1)
    local s = { w = math.floor(width or HN.PENS[2]), x, y }
    if gray and gray > 0 then s.g = math.floor(gray) end
    if tip == "s" then s.t = "s" end
    if under then s.u = true end
    p.strokes[#p.strokes + 1] = s
    p.cur = s
    pushOp(p, { stroke = s })
    p.redo_kept, p.redo = p.redo, {}
    return s
end

--- Continua o traço atual até (x, y). Devolve o trecho novo
--- (x0, y0, x1, y1) para desenhar, ou nil se o dedo quase não andou.
function HN.extend(p, x, y)
    local s = p.cur
    if not s then return nil end
    x, y = clamp(snap(p, x), 0, p.w - 1), clamp(snap(p, y), 0, p.h - 1)
    local n = #s
    local lx, ly = s[n - 1], s[n]
    local least = p.step or HN.MIN_STEP
    if math.abs(x - lx) < least and math.abs(y - ly) < least then return nil end
    if n / 2 >= HN.MAX_POINTS or (p.total or 0) >= HN.MAX_TOTAL then return nil end
    p.total = (p.total or 0) + 1
    s[n + 1], s[n + 2] = x, y
    return lx, ly, x, y
end

--- 7.9.2: o traço de agora não valeu (um segundo dedo chegou): some, e o
--- refazer de antes volta.
function HN.cancel(p)
    local s = p.cur
    p.cur = nil
    if not s then return end
    if p.strokes[#p.strokes] == s then p.strokes[#p.strokes] = nil end
    local op = p.ops and p.ops[#p.ops]
    if op and op.stroke == s then p.ops[#p.ops] = nil end
    p.redo = p.redo_kept or {}
end

--- Termina o traço atual.
function HN.finish(p)
    local s = p.cur
    p.cur = nil
    return s
end

--- Desfaz a última ação (um traço ou uma borrachada). true se havia o que desfazer.
local function indexOf(list, x) for i = #list, 1, -1 do if list[i] == x then return i end end end
function HN.undo(p)
    local op = p.ops and table.remove(p.ops)
    if not op then return false end
    if op.stroke then
        local i = indexOf(p.strokes, op.stroke)
        if i then table.remove(p.strokes, i) end
    else
        -- uma borrachada pode ter várias partes (um gesto inteiro): volta da última para a primeira
        local parts = op.parts or { op.removed }
        for k = #parts, 1, -1 do
            for _, it in ipairs(parts[k]) do
                -- 7.9: a borracha de área deixou pedaços no lugar do traço
                for _, piece in ipairs(it.add or {}) do
                    local j = indexOf(p.strokes, piece)
                    if j then table.remove(p.strokes, j) end
                end
                table.insert(p.strokes, math.min(it.i, #p.strokes + 1), it.s)
            end
        end
        if op.shape then
            local i = indexOf(p.strokes, op.shape)
            if i then table.remove(p.strokes, i) end
        end
    end
    p.redo = p.redo or {}
    p.redo[#p.redo + 1] = op
    return true
end

--- Refaz o que o desfazer tirou.
function HN.redo(p)
    local op = p.redo and table.remove(p.redo)
    if not op then return false end
    if op.stroke then
        p.strokes[#p.strokes + 1] = op.stroke
    else
        for _, part in ipairs(op.parts or { op.removed }) do
            for k = #part, 1, -1 do
                local i = indexOf(p.strokes, part[k].s)
                if i then
                    table.remove(p.strokes, i)
                    for n, piece in ipairs(part[k].add or {}) do table.insert(p.strokes, i + n - 1, piece) end
                end
            end
        end
        if op.shape then p.strokes[#p.strokes + 1] = op.shape end
    end
    pushOp(p, op)
    return true
end

-- distância de (px, py) ao trecho (ax, ay)-(bx, by), ao quadrado
local function dist2(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len = dx * dx + dy * dy
    local t = len > 0 and ((px - ax) * dx + (py - ay) * dy) / len or 0
    t = clamp(t, 0, 1)
    local cx, cy = ax + t * dx - px, ay + t * dy - py
    return cx * cx + cy * cy
end

--- A borracha em (x, y): tira os traços que passam perto. Devolve quantos.
--- 7.7.1: com `group` (uma tabela do gesto), o gesto inteiro vira um passo só
--- do desfazer.
function HN.eraseAt(p, x, y, r, group)
    r = r or HN.ERASER
    local removed = {}
    for i = #p.strokes, 1, -1 do
        local s = p.strokes[i]
        local lim = (r + (s.w or 1) / 2) ^ 2
        local hit = false
        if #s == 2 then
            hit = (s[1] - x) ^ 2 + (s[2] - y) ^ 2 <= lim
        else
            for k = 1, #s - 3, 2 do
                if dist2(x, y, s[k], s[k + 1], s[k + 2], s[k + 3]) <= lim then hit = true; break end
            end
        end
        if hit then
            table.insert(removed, 1, { i = i, s = s })
            table.remove(p.strokes, i)
        end
    end
    if #removed > 0 then
        local last = p.ops and p.ops[#p.ops]
        if group and group.op and last == group.op then
            last.parts[#last.parts + 1] = removed
        else
            local op = { parts = { removed } }
            if group then group.op = op end
            pushOp(p, op)
        end
        p.redo = {}
    end
    return #removed
end

--- Onde o trecho (ax, ay)-(bx, by) entra e sai do círculo da borracha:
--- { xe, ye, xs, ys } (nil no lado que ficou dentro dele).
function HN.cutSegment(ax, ay, bx, by, x, y, lim)
    local dx, dy = bx - ax, by - ay
    local a = dx * dx + dy * dy
    if a == 0 then return nil end
    local b = (ax - x) * dx + (ay - y) * dy
    local d = b * b - a * ((ax - x) ^ 2 + (ay - y) ^ 2 - lim)
    if d < 0 then return nil end
    d = math.sqrt(d)
    local t0, t1 = (-b - d) / a, (-b + d) / a
    local r = function(v) return math.floor(v + 0.5) end
    local out = {}
    if t0 > 0 and t0 < 1 then out[1], out[2] = r(ax + dx * t0), r(ay + dy * t0) end
    if t1 > 0 and t1 < 1 then out[3], out[4] = r(ax + dx * t1), r(ay + dy * t1) end
    return out
end

--- 7.9: a borracha de área (como a do Ink Away): tira só a parte do traço
--- debaixo da borracha; o resto fica, em pedaços. Devolve quantos traços mudaram.
function HN.eraseArea(p, x, y, r, group)
    r = r or HN.ERASER
    local changed = {}
    for i = #p.strokes, 1, -1 do
        local s = p.strokes[i]
        local lim = (r + (s.w or 1) / 2) ^ 2
        -- 7.9.2: primeiro vê se a borracha pega o traço; só então o divide
        -- (dividir todos a cada quadro enchia a memória de cópias)
        local pieces, cur, hit = {}, nil, false
        local touched = #s == 2 and (s[1] - x) ^ 2 + (s[2] - y) ^ 2 <= lim
        for k = 1, #s - 3, 2 do
            if dist2(x, y, s[k], s[k + 1], s[k + 2], s[k + 3]) <= lim then touched = true; break end
        end
        for k = 1, touched and #s - 1 or 0, 2 do
            local px, py = s[k], s[k + 1]
            local gone = (px - x) ^ 2 + (py - y) ^ 2 <= lim
            -- um trecho comprido que passa pela borracha também conta
            if not gone and k > 1 and dist2(x, y, s[k - 2], s[k - 1], px, py) <= lim then
                gone = true
            end
            local cut = gone and k > 1 and HN.cutSegment(s[k - 2], s[k - 1], px, py, x, y, lim)
            if cut then
                hit = true
                if cut[1] and cur then cur[#cur + 1], cur[#cur + 2] = cut[1], cut[2] end
                cur = nil
                if cut[3] then
                    cur = { w = s.w, g = s.g, t = s.t, u = s.u, cut[3], cut[4], px, py }
                    pieces[#pieces + 1] = cur
                end
            elseif gone then
                hit = true
                cur = nil
            else
                if not cur then
                    cur = { w = s.w, g = s.g, t = s.t, u = s.u }
                    pieces[#pieces + 1] = cur
                end
                cur[#cur + 1], cur[#cur + 2] = px, py
            end
        end
        if hit then
            table.remove(p.strokes, i)
            for n, piece in ipairs(pieces) do table.insert(p.strokes, i + n - 1, piece) end
            table.insert(changed, 1, { i = i, s = s, add = pieces })
        end
    end
    if #changed > 0 then
        local last = p.ops and p.ops[#p.ops]
        if group and group.op and last == group.op then
            last.parts[#last.parts + 1] = changed
        else
            local op = { parts = { changed } }
            if group then group.op = op end
            pushOp(p, op)
        end
        p.redo = {}
    end
    return #changed
end

--- 7.9: os pontos de uma forma de (x0, y0) a (x1, y1): "line", "arrow",
--- "rect" ou "ellipse" (uma lista x, y, x, y...).
function HN.shapePoints(kind, x0, y0, x1, y1)
    local r = function(v) return math.floor(v + 0.5) end
    if kind == "rect" then
        return { r(x0), r(y0), r(x1), r(y0), r(x1), r(y1), r(x0), r(y1), r(x0), r(y0) }
    elseif kind == "ellipse" then
        local cx, cy, rx, ry = (x0 + x1) / 2, (y0 + y1) / 2, math.abs(x1 - x0) / 2, math.abs(y1 - y0) / 2
        local pts, n = {}, 48
        for k = 0, n do
            local a = 2 * math.pi * k / n
            pts[#pts + 1], pts[#pts + 2] = r(cx + rx * math.cos(a)), r(cy + ry * math.sin(a))
        end
        return pts
    elseif kind == "arrow" then
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 1 then return { r(x0), r(y0), r(x1), r(y1) } end
        local hl = math.min(len * 0.35, 28)
        local ux, uy = dx / len, dy / len
        local ax, ay = x1 - hl * (ux * 0.866 - uy * 0.5), y1 - hl * (uy * 0.866 + ux * 0.5)
        local bx, by = x1 - hl * (ux * 0.866 + uy * 0.5), y1 - hl * (uy * 0.866 - ux * 0.5)
        return { r(x0), r(y0), r(x1), r(y1), r(ax), r(ay), r(x1), r(y1), r(bx), r(by) }
    end
    return { r(x0), r(y0), r(x1), r(y1) }
end

--- 7.9: põe uma forma pronta na página (um passo do desfazer).
function HN.addShape(p, pts, width, gray, tip, under)
    if #p.strokes >= HN.MAX_STROKES or #pts < 2 then return nil end
    local s = { w = math.floor(width or HN.PENS[2]) }
    if gray and gray > 0 then s.g = gray end
    if tip == "s" then s.t = "s" end
    if under then s.u = true end
    for k = 1, #pts - 1, 2 do
        s[#s + 1], s[#s + 2] = clamp(pts[k], 0, p.w - 1), clamp(pts[k + 1], 0, p.h - 1)
    end
    p.total = (p.total or 0) + #s / 2
    p.strokes[#p.strokes + 1] = s
    pushOp(p, { shape = s })
    p.redo = {}
    return s
end

--- 7.9: "segurar para endireitar" (do Ink Away): o traço quase reto vira
--- uma reta. true se endireitou. A escrita (curvas) fica como está.
function HN.straighten(s, min)
    if not s or #s < 6 then return false end
    local x0, y0, x1, y1 = s[1], s[2], s[#s - 1], s[#s]
    local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
    if len < (min or HN.STRAIGHT_MIN or 90) then return false end -- uma letra é menor que isto
    local tol = math.max(4, len * 0.05) ^ 2
    for k = 3, #s - 3, 2 do
        if dist2(s[k], s[k + 1], x0, y0, x1, y1) > tol then return false end
    end
    for k = #s, 5, -1 do s[k] = nil end
    s[3], s[4] = x1, y1
    return true
end

--- 7.7: apaga a página toda (dá para desfazer). true se havia traço.
function HN.clear(p)
    if #p.strokes == 0 then return false end
    local removed = {}
    for i, s in ipairs(p.strokes) do removed[i] = { i = i, s = s } end
    p.strokes = {}
    pushOp(p, { removed = removed })
    p.redo = {}
    return true
end

--- Página vazia?
function HN.empty(p) return not p or #p.strokes == 0 end

--- Texto do arquivo.
function HN.serialize(p)
    local out = { string.format("repouso-tinta 1 %d %d", p.w, p.h) }
    for _, s in ipairs(p.strokes) do
        local pts = {}
        for k = 1, #s - 1, 2 do pts[#pts + 1] = s[k] .. "," .. s[k + 1] end
        local head = tostring(s.w or 1)
        if s.g or s.t or s.u then head = head .. ":" .. (s.g or 0) .. ":" .. (s.u and "m" or (s.t or "r")) end
        if #pts > 0 then out[#out + 1] = head .. " " .. table.concat(pts, " ") end
    end
    return table.concat(out, "\n") .. "\n"
end

--- 7.31: as camadas saíram. Os traços de `p` (a camada de cada um em `of`) numa folha
--- só, de baixo para cima, e o desenho fica igual: o marcador que cobria a tinta de uma
--- camada de baixo continua por cima dela. O que estava oculto aparece no lugar dele (o
--- marcador, embaixo da tinta) e fica também em `p.unsent`: o caderno do Ink Away nunca
--- o recebeu. O arquivo só muda quando a página é gravada.
local function flatten(p, layers, of)
    local by, out, inked = {}, {}, false
    for _, l in ipairs(layers) do by[l.id] = by[l.id] or { hidden = l.hidden } end
    -- um traço de uma camada que não está na lista: na de baixo
    for _, s in ipairs(p.strokes) do table.insert(by[of[s]] or by[layers[1].id], s) end
    for _, l in ipairs(layers) do
        local t, ink = by[l.id], {}
        by[l.id] = {}
        for _, s in ipairs(t) do
            if s.u then
                out[#out + 1] = s
                if inked and not t.hidden then s.u = nil end
            else ink[#ink + 1] = s end
            if t.hidden then p.unsent = p.unsent or {}; table.insert(p.unsent, s) end
        end
        for _, s in ipairs(ink) do out[#out + 1] = s end
        inked = inked or #ink > 0 and not t.hidden
    end
    p.strokes = out
end

--- A página de um texto do arquivo (nil se não for um). Uma página de outro
--- tamanho (outro aparelho, outra orientação) é ajustada ao tamanho `w`×`h`.
function HN.deserialize(text, w, h)
    if type(text) ~= "string" then return nil end
    local pw, ph = text:match("^repouso%-tinta 1 (%d+) (%d+)")
    pw, ph = tonumber(pw), tonumber(ph)
    if not pw or pw < 1 or ph < 1 then return nil end
    w, h = w or pw, h or ph
    local sx, sy = w / pw, h / ph
    local p = HN.new(w, h)
    local first, layers, of = true, {}, {}
    for line in text:gmatch("[^\n]+") do
        if first then
            first = false
        elseif #p.strokes < HN.MAX_STROKES then
            local width, opt, rest = line:match("^(%d+)([:%w]*) (.+)$")
            if width then
                local s = { w = math.min(tonumber(width), 100) } -- um número estragado não trava o desenho
                local g, tip, l = opt:match("^:(%d+):?(%a?):?(%d*)")
                if g and tonumber(g) > 0 then s.g = tonumber(g) end
                if tip == "s" then s.t = "s" elseif tip == "m" then s.t, s.u = "s", true end
                of[s] = tonumber(l) or 1
                for x, y in rest:gmatch("(%-?[%d%.]+),(%-?[%d%.]+)") do
                    if #s / 2 >= HN.MAX_POINTS or (p.total or 0) >= HN.MAX_TOTAL then break end
                    p.total = (p.total or 0) + 1
                    x, y = tonumber(x) or 0, tonumber(y) or 0
                    s[#s + 1] = clamp(sx == 1 and x or math.floor(x * sx + 0.5), 0, w - 1)
                    s[#s + 1] = clamp(sy == 1 and y or math.floor(y * sy + 0.5), 0, h - 1)
                end
                if #s >= 2 then p.strokes[#p.strokes + 1] = s end
            else
                local id, how = line:match("^camada (%d+)(.*)$")
                if id then layers[#layers + 1] = { id = tonumber(id), hidden = how:find("oculta", 1, true) ~= nil } end
            end
        end
    end
    if #layers > 0 then flatten(p, layers, of) end
    return p
end

--- Até onde vai a tinta da página, também a do desfazer: x, y.
function HN.extent(p)
    local mx, my = 0, 0
    local function see(s)
        for k = 1, #s - 1, 2 do
            if s[k] > mx then mx = s[k] end
            if s[k + 1] > my then my = s[k + 1] end
        end
    end
    for _, s in ipairs(p.strokes) do see(s) end
    for _, list in ipairs({ p.ops or {}, p.redo or {} }) do
        for _, op in ipairs(list) do
            if op.stroke or op.shape then see(op.stroke or op.shape) end
            for _, part in ipairs(op.parts or { op.removed }) do for _, it in ipairs(part) do see(it.s) end end
        end
    end
    return mx, my
end

--- 7.9.2: a folha mudou de tamanho: a página continua a mesma (sem esticar, com
--- o desfazer) quando a tinta cabe; senão, devolve uma cópia reduzida por igual.
--- 7.20: `scale`, `full_w`, `full_h`: o quanto foi reduzida e o tamanho dela (HN.unfit).
function HN.refit(p, w, h)
    local mx, my = HN.extent(p)
    if mx < w and my < h then
        if p.scale then p.full_w, p.full_h = p.full_w or p.w, p.full_h or p.h end
        p.w, p.h = math.floor(w), math.floor(h)
        return p
    end
    local k = math.min(1, (w - 1) / math.max(1, mx), (h - 1) / math.max(1, my))
    local q = HN.new(w, h)
    for _, s in ipairs(p.strokes) do
        local c = { w = s.w, g = s.g, t = s.t, u = s.u }
        for i = 1, #s do c[i] = math.floor(s[i] * k * 4 + 0.5) / 4 end
        q.strokes[#q.strokes + 1] = c
        q.total = (q.total or 0) + #s / 2
    end
    q.scale, q.full_w, q.full_h = k * (p.scale or 1), p.full_w or p.w, p.full_h or p.h
    return q
end

--- 7.20: a página do tamanho em que foi escrita: aberta numa folha menor (deitada, no
--- relógio de mesa), ela é gravada sem encolher.
function HN.unfit(p)
    local k = p.scale
    if not k or k >= 1 then return p end
    local q = HN.new(p.full_w, p.full_h)
    for _, s in ipairs(p.strokes) do
        local c = { w = s.w, g = s.g, t = s.t, u = s.u }
        for i = 1, #s, 2 do
            c[i], c[i + 1] = math.floor(s[i] / k + 0.5), math.floor(s[i + 1] / k + 0.5)
            q.w, q.h = math.max(q.w, c[i] + 1), math.max(q.h, c[i + 1] + 1)
        end
        q.strokes[#q.strokes + 1] = c
        q.total = (q.total or 0) + #s / 2
    end
    return q
end

---------------------------------------------------------------------------
-- desenho (em qualquer objeto com paintRect(x, y, w, h, cor): a tela do
-- KOReader ou uma imagem)
---------------------------------------------------------------------------
-- 7.9: a ponta redonda, em faixas (uma linha de pixels por faixa)
local discs = {}
local function disc(w)
    local d = discs[w]
    if d then return d end
    d = {}
    local rr = w / 2
    local top = math.floor(-rr + 0.5)
    for dy = top, top + w - 1 do
        local yc = dy + 0.5
        local half = math.sqrt(math.max(0, rr * rr - yc * yc))
        local x0 = math.floor(-half + 0.5)
        local x1 = math.floor(half + 0.5)
        if x1 <= x0 then x0, x1 = 0, 1 end
        d[#d + 1] = { dy, x0, x1 - x0 }
    end
    discs[w] = d
    return d
end

--- Um trecho de espessura `w`. 7.9: ponta redonda (sem os dentes da ponta
--- quadrada nas diagonais) a partir de 3 px; `square`: a ponta quadrada (lápis,
--- marcador).
function HN.drawSegment(bb, ox, oy, x0, y0, x1, y1, w, color, square)
    w = math.max(1, w or 1)
    local half = math.floor(w / 2)
    local dx, dy = x1 - x0, y1 - y0
    local steps = math.max(math.abs(dx), math.abs(dy))
    if w < 3 or square then
        local step = math.max(1, math.floor(w / 2))
        local n = math.max(1, math.ceil(steps / step))
        for i = 0, n do
            local t = i / n
            bb:paintRect(
                ox + math.floor(x0 + dx * t + 0.5) - half,
                oy + math.floor(y0 + dy * t + 0.5) - half,
                w,
                w,
                color
            )
        end
        return
    end
    local d = disc(w)
    local step = math.max(1, math.floor(w / 3))
    local n = math.max(1, math.ceil(steps / step))
    for i = 0, n do
        local t = i / n
        local cx, cy = ox + math.floor(x0 + dx * t + 0.5), oy + math.floor(y0 + dy * t + 0.5)
        for _, row in ipairs(d) do bb:paintRect(cx + row[2], cy + row[1], row[3], 1, color) end
    end
end

--- Um traço inteiro. 7.9: `tone(g)`: a cor de um traço cinza (lápis,
--- marcador); sem ela, tudo sai na cor `color`. 7.10: `clip` ({ x0, y0, x1,
--- y1 } no destino): o que cai todo fora dele nem é desenhado.
function HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip)
    scale = scale or 1
    local w = math.max(1, math.floor((s.w or 1) * scale + 0.5))
    if s.g and tone then color = tone(s.g) or color end
    local sq = s.t == "s"
    if #s == 2 then
        HN.drawSegment(bb, ox, oy, s[1] * scale, s[2] * scale, s[1] * scale, s[2] * scale, w, color, sq)
        return
    end
    local cx0, cy0, cx1, cy1
    if clip then cx0, cy0, cx1, cy1 = clip[1] - ox - w, clip[2] - oy - w, clip[3] - ox + w, clip[4] - oy + w end
    for k = 1, #s - 3, 2 do
        local x0, y0, x1, y1 = s[k] * scale, s[k + 1] * scale, s[k + 2] * scale, s[k + 3] * scale
        if
            not clip
            or not (
                (x0 < cx0 and x1 < cx0)
                or (x0 > cx1 and x1 > cx1)
                or (y0 < cy0 and y1 < cy0)
                or (y0 > cy1 and y1 > cy1)
            )
        then
            HN.drawSegment(bb, ox, oy, x0, y0, x1, y1, w, color, sq)
        end
    end
end

--- 7.9: a cor de um cinza para a tinta escura (papel claro) ou clara (escuro).
function HN.toneFor(Blitbuffer, dark)
    return function(g) return Blitbuffer.Color8(dark and (255 - g) or g) end
end

--- 7.9: todos os traços, o marcador primeiro (fica embaixo da tinta).
function HN.drawAll(bb, ox, oy, strokes, color, scale, tone, clip)
    for _, s in ipairs(strokes) do if s.u then HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip) end end
    for _, s in ipairs(strokes) do if not s.u then HN.drawStroke(bb, ox, oy, s, color, scale, tone, clip) end end
end

--- A página como se vê.
function HN.drawPage(bb, ox, oy, p, color, scale, tone, clip)
    HN.drawAll(bb, ox, oy, p.strokes, color, scale, tone, clip)
end

--- O papel: pautado, quadriculado, pontilhado ou liso. `gap`: o espaço.
function HN.drawPaper(bb, ox, oy, w, h, kind, gap, color)
    gap = math.max(8, gap or 40)
    local int = math.floor -- 7.10: com zoom, o espaço pode ser quebrado
    if kind == "lines" or kind == "grid" then
        for y = gap, h - 1, gap do bb:paintRect(ox, oy + int(y), w, 1, color) end
        if kind == "grid" then for x = gap, w - 1, gap do bb:paintRect(ox + int(x), oy, 1, h, color) end end
    elseif kind == "dots" then
        for y = gap, h - 1, gap do
            for x = gap, w - 1, gap do bb:paintRect(ox + int(x) - 1, oy + int(y) - 1, 2, 2, color) end
        end
    end
end

---------------------------------------------------------------------------
-- arquivos (uma página por arquivo: <pasta>/<id>.tinta, e a imagem
-- <id>.png ao lado, para usar fora do Repouso)
---------------------------------------------------------------------------
--- Nome novo, pela hora ("2026-12-22-213005"); `taken`: os que já existem.
function HN.newId(now, taken)
    local base = os.date("%Y-%m-%d-%H%M%S", now or os.time())
    local id, n = base, 1
    while taken and taken[id] do n = n + 1; id = base .. "-" .. n end
    return id
end

--- As páginas da pasta, da mais antiga à mais nova.
function HN.list(dir)
    local ids = {}
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok then return ids end
    local okd, iter, obj = pcall(lfs.dir, dir)
    if not okd then return ids end
    for f in iter, obj do
        local id = f:match("^(%d%d%d%d%-%d%d%-%d%d%-%d+[%-%d]*)%.tinta$")
        if id then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

--- "22/12 · 21:30" a partir do nome.
function HN.idLabel(id)
    local y, m, d, hh, mm = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)(%d%d)")
    if not y then return tostring(id) end
    return string.format("%s/%s · %s:%s", d, m, hh, mm)
end

--- 7.23: a data que aparece: "22/12/2026".
function HN.idDate(id)
    local y, m, d = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    return y and d .. "/" .. m .. "/" .. y or tostring(id)
end

function HN.path(dir, id, ext) return dir .. "/" .. id .. (ext or ".tinta") end

--- Grava a página (primeiro num arquivo provisório, depois troca: uma queda
--- no meio não estraga a página de antes).
function HN.save(dir, id, p)
    local okl, lfs = pcall(require, "libs/libkoreader-lfs")
    if okl and lfs.attributes(dir, "mode") ~= "directory" then
        -- cria a pasta e as de cima que faltarem
        local path = dir:sub(1, 1) == "/" and "" or "."
        for part in dir:gmatch("[^/]+") do
            path = path .. "/" .. part
            if lfs.attributes(path, "mode") ~= "directory" then pcall(lfs.mkdir, path) end
        end
    end
    local final = HN.path(dir, id)
    local tmp = final .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(HN.serialize(HN.unfit(p)))
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end -- 7.19: uma queda de energia não corta o desenho
    -- 7.7.1: com o disco cheio, quem falha é o close; aí a página boa fica onde está
    local closed = f:close()
    if not ok or not closed then os.remove(tmp); return false end
    local okr = os.rename(tmp, final)
    if not okr then os.remove(tmp); return false end
    pcall(Safe.syncDirs, { [dir] = true })
    return true
end

function HN.load(dir, id, w, h)
    local f = io.open(HN.path(dir, id), "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    local p = HN.deserialize(text)
    if not (p and w and h) then return p end
    -- de uma tela bem menor: cresce por igual. 7.20: de uma maior, só o refit reduz, e a página
    -- é gravada do tamanho dela
    local k = math.min(w / p.w, h / p.h)
    if k > 1.5 then p = HN.deserialize(text, math.floor(p.w * k), math.floor(p.h * k)) end
    return HN.refit(p, w, h)
end

--- Apaga a página e a imagem dela.
function HN.delete(dir, id)
    os.remove(HN.path(dir, id))
    os.remove(HN.path(dir, id, ".png"))
    return true
end

return HN
