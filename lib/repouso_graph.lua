--[==[--
7.3: o grafo local de uma nota (como o "grafo local" do Obsidian), feito
para a tela de tinta: desenhado uma vez numa imagem fora da tela e só
copiado quando a janela repinta.

- Graph.layout: posições fixas (a mesma nota sai sempre igual): a nota no
  meio, as ligadas a ela numa volta (pela pasta e depois pelo nome) e as a
  dois passos numa volta de fora, no setor de quem as trouxe;
- Graph.hit: a nota mais perto de um toque (dentro de um raio);
- Graph.lineRuns: as linhas (Bresenham) em trechos retos, pintados como
  retângulos (bb:paintRect), mais rápido que ponto por ponto;
- Graph.Widget: o desenho na janela. O 1º toque numa nota marca e mostra o
  nome embaixo; o 2º toque (ou Abrir) abre.

Erro no desenho: on_error (a janela mostra a lista no lugar).
]==]
local Graph = {
    MAX_NODES = 40,  -- notas no grafo (além da do meio)
    LABEL_LONG = 22,  -- letras do nome num grafo pequeno, se houver lugar
    LABEL_CHARS = 14, -- senão, cortado nestas
    NAME_ALL = 12,    -- grafo pequeno: até estas notas (o nome aparece também no 2º passo)
    LINE = 2,        -- espessura das linhas (px)
}

--- Corta `s` em `n` letras (UTF-8), com "…".
function Graph.short(s, n)
    s = tostring(s or "")
    n = n or Graph.LABEL_CHARS
    local count, cut = 0, nil
    for pos in s:gmatch("()[^\128-\191]") do
        count = count + 1
        if count == n then cut = pos end
        if count > n then return s:sub(1, cut - 1) .. "…" end
    end
    return s
end

local function lowerName(n) return tostring(n.name or ""):lower() end
local function byFolderName(a, b)
    local fa, fb = tostring(a.folder or ""):lower(), tostring(b.folder or ""):lower()
    if fa ~= fb then return fa < fb end
    local na, nb = lowerName(a), lowerName(b)
    if na ~= nb then return na < nb end
    return tostring(a.id) < tostring(b.id)
end

--- Posições dos nós numa área `w` × `h` (pura: sem widgets).
--- `center`: {id, name}; `neighbors`: { {id, name, folder, depth, parent,
--- unresolved} } (Index.neighbors). Devolve { w, h, cx, cy, nodes = { [id]
--- = {id, x, y, r, depth, name, unresolved, rel} }, order = { ids } }.
function Graph.layout(center, neighbors, w, h, opts)
    opts = opts or {}
    w, h = math.max(40, math.floor(w)), math.max(40, math.floor(h))
    local m = math.min(w, h)
    local rc = math.max(6, math.floor(m * 0.022))
    local r1 = math.max(4, math.floor(rc * 0.7))
    local r2 = math.max(3, math.floor(rc * 0.45))
    local label_h = opts.label_h or math.floor(m * 0.05)
    local cx, cy = math.floor(w / 2), math.floor(h / 2)
    local lay = { w = w, h = h, cx = cx, cy = cy, nodes = {}, order = {} }
    local function put(n, x, y, r, depth)
        lay.nodes[n.id] = {
            id = n.id,
            x = math.floor(x + 0.5),
            y = math.floor(y + 0.5),
            r = r,
            depth = depth,
            name = require("repouso_vaultnotes").shown(n.name),
            folder = n.folder,
            unresolved = n.unresolved,
            rel = n.rel or (not n.unresolved and n.id or nil),
        }
        lay.order[#lay.order + 1] = n.id
    end
    put(center, cx, cy, rc, 0)
    local ring1, kids = {}, {}
    for _, n in ipairs(neighbors or {}) do
        if n.depth == 1 then
            ring1[#ring1 + 1] = n
        elseif n.depth == 2 and n.parent then
            kids[n.parent] = kids[n.parent] or {}
            table.insert(kids[n.parent], n)
        end
    end
    table.sort(ring1, byFolderName)
    local in1 = {}
    for _, n in ipairs(ring1) do in1[n.id] = true end
    local has2 = false
    for p in pairs(kids) do if in1[p] then has2 = true; break end end
    -- espaço para o nome embaixo (ou em cima) e para o nó na borda
    local mx = math.max(0, math.floor(w / 2) - r1 - 4)
    local my = math.max(0, math.floor(h / 2) - r1 - label_h - 2)
    local rx1, ry1 = mx, my
    if has2 then rx1, ry1 = math.floor(mx * 0.52), math.floor(my * 0.52) end
    local n1 = #ring1
    local angle = {}
    for i, n in ipairs(ring1) do
        local a = -math.pi / 2 + 2 * math.pi * (i - 1) / math.max(1, n1)
        angle[n.id] = a
        put(n, cx + rx1 * math.cos(a), cy + ry1 * math.sin(a), r1, 1)
    end
    if has2 then
        for _, p in ipairs(ring1) do
            local list = kids[p.id]
            if list then
                table.sort(list, function(a, b)
                    local na, nb = lowerName(a), lowerName(b)
                    if na ~= nb then return na < nb end
                    return tostring(a.id) < tostring(b.id)
                end)
                local k = #list
                local half = math.min(math.pi / math.max(1, n1) * 0.8, math.pi * (k - 1) / math.max(1, k))
                for j, n in ipairs(list) do
                    local a = angle[p.id]
                    if k > 1 then a = a - half + 2 * half * (j - 1) / (k - 1) end
                    -- em zigue-zague, quando são muitas: menos nomes por cima um do outro
                    local f = (k > 3 and j % 2 == 0) and 0.86 or 1
                    put(n, cx + mx * f * math.cos(a), cy + my * f * math.sin(a), r2, 2)
                end
            end
        end
    end
    return lay
end

--- A nota mais perto de (x, y) dentro de `radius` (px, na área do grafo).
--- Devolve o id ou nil.
function Graph.hit(lay, x, y, radius)
    if not lay or not x or not y then return nil end
    radius = radius or math.floor(math.min(lay.w, lay.h) * 0.06)
    local best, best_d
    for _, id in ipairs(lay.order) do
        local n = lay.nodes[id]
        local lim = math.max(radius, n.r + 4)
        local dx, dy = n.x - x, n.y - y
        local d = dx * dx + dy * dy
        if d <= lim * lim and (not best_d or d < best_d) then best, best_d = id, d end
    end
    return best
end

--- Os trechos retos de uma linha de (x0, y0) a (x1, y1) (Bresenham):
--- { {x, y, w, h, horiz} } de 1 px de espessura.
function Graph.lineRuns(x0, y0, x1, y1)
    x0, y0, x1, y1 = math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1)
    local runs = {}
    local dx, dy = math.abs(x1 - x0), math.abs(y1 - y0)
    local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
    if dx >= dy then
        local y, start, err, x = y0, x0, math.floor(dx / 2), x0
        for i = 0, dx do
            local last = i == dx
            local step = false
            if not last then
                err = err - dy
                if err < 0 then step = true end
            end
            if last or step then
                runs[#runs + 1] = { x = math.min(start, x), y = y, w = math.abs(x - start) + 1, h = 1, horiz = true }
                if step then y = y + sy; err = err + dx; start = x + sx end
            end
            x = x + sx
        end
    else
        local x, start, err, y = x0, y0, math.floor(dy / 2), y0
        for i = 0, dy do
            local last = i == dy
            local step = false
            if not last then
                err = err - dx
                if err < 0 then step = true end
            end
            if last or step then
                runs[#runs + 1] = { x = x, y = math.min(start, y), w = 1, h = math.abs(y - start) + 1, horiz = false }
                if step then x = x + sx; err = err + dy; start = y + sy end
            end
            y = y + sy
        end
    end
    return runs
end

--- Pinta uma linha de `t` px em `bb`.
function Graph.paintLine(bb, x0, y0, x1, y1, color, t)
    t = t or Graph.LINE
    local o = math.floor(t / 2)
    for _, r in ipairs(Graph.lineRuns(x0, y0, x1, y1)) do
        if r.horiz then bb:paintRect(r.x, r.y - o, r.w, t, color)
        else bb:paintRect(r.x - o, r.y, t, r.h, color) end
    end
end

local function overlaps(a, list)
    for _, b in ipairs(list) do
        if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then return true end
    end
    return false
end

--- A linha de (x0, y0) a (x1, y1) passa pelo retângulo `r`? (Liang-Barsky)
function Graph.crosses(x0, y0, x1, y1, r)
    local t0, t1, dx, dy = 0, 1, x1 - x0, y1 - y0
    for _, e in ipairs({ { -dx, x0 - r.x }, { dx, r.x + r.w - x0 }, { -dy, y0 - r.y }, { dy, r.y + r.h - y0 } }) do
        if e[1] == 0 then
            if e[2] < 0 then return false end
        elseif e[1] < 0 then t0 = math.max(t0, e[2] / e[1])
        else t1 = math.min(t1, e[2] / e[1]) end
    end
    return t0 <= t1
end

--- O lugar do nome de `n` (tamanho `sz`): o primeiro, dos seis em volta, que
--- não cruza ligação; senão, o que cruza menos. nil: nenhum cabe.
function Graph.labelSpot(lay, edges, n, sz, dots, placed)
    local g = n.r + 5
    local mid = math.max(0, math.min(lay.w - sz.w, n.x - math.floor(sz.w / 2)))
    local below, above = { mid, n.y + g }, { mid, n.y - g - sz.h }
    if n.y < lay.cy then below, above = above, below end -- na metade de cima, o nome vai acima
    local side_y, right, left = n.y - math.floor(sz.h / 2), n.x + g + 1, n.x - g - 1 - sz.w
    local best, least
    for _, s in ipairs({ below, above, { right, side_y }, { left, side_y }, { right, n.y + n.r }, { left, n.y + n.r } }) do
        local spot = { x = s[1], y = s[2], w = sz.w, h = sz.h }
        if spot.x >= 0 and spot.x + spot.w <= lay.w and spot.y >= 0 and spot.y + spot.h <= lay.h
            and not overlaps(spot, dots) and not overlaps(spot, placed) then
            local cuts = 0
            for _, e in ipairs(edges or {}) do
                local a, b = lay.nodes[e.a], lay.nodes[e.b]
                if a and b and Graph.crosses(a.x, a.y, b.x, b.y, spot) then cuts = cuts + 1 end
            end
            if cuts == 0 then return spot end
            if not least or cuts < least then best, least = spot, cuts end
        end
    end
    return best
end

--- Desenha o grafo em `bb` (linhas, nós e os nomes da nota do meio e da 1ª
--- volta; num grafo pequeno, de todas). `edges`: { {a, b} }; `c`: as cores (bg, text, muted);
--- `face`: a letra dos nomes (sem ela, sem nomes).
function Graph.render(bb, lay, edges, c, face)
    bb:paintRect(0, 0, lay.w, lay.h, c.bg)
    for _, e in ipairs(edges or {}) do
        local a, b = lay.nodes[e.a], lay.nodes[e.b]
        if a and b then
            Graph.paintLine(bb, a.x, a.y, b.x, b.y, (a.unresolved or b.unresolved) and c.line or c.muted, Graph.LINE)
        end
    end
    -- de fora para dentro: a nota do meio fica por cima
    for i = #lay.order, 1, -1 do
        local n = lay.nodes[lay.order[i]]
        if n.unresolved then
            bb:paintCircle(n.x, n.y, n.r, c.bg)
            bb:paintCircle(n.x, n.y, n.r, c.text, 2)
        else
            bb:paintCircle(n.x, n.y, n.r, c.text)
            if n.depth == 0 then bb:paintCircle(n.x, n.y, n.r + 4, c.text, 2) end
        end
    end
    if not face then return end
    -- 7.23: cada nome procura um lugar livre em volta do nó, sem tapar outro
    -- nó nem outro nome e, se der, sem passar por cima de uma ligação
    local TextWidget = require("ui/widget/textwidget")
    local dots, placed = {}, {}
    for _, id in ipairs(lay.order) do
        local n = lay.nodes[id]
        local r = n.r + (n.depth == 0 and 4 or 0)
        dots[#dots + 1] = { x = n.x - r, y = n.y - r, w = 2 * r + 1, h = 2 * r + 1 }
    end
    local small = #lay.order <= Graph.NAME_ALL + 1
    for _, id in ipairs(lay.order) do
        local n = lay.nodes[id]
        if n.depth <= 1 or small then
            for _, limit in ipairs(small and { Graph.LABEL_LONG, Graph.LABEL_CHARS } or { Graph.LABEL_CHARS }) do
                local tw = TextWidget:new{
                    text = Graph.short(n.name, limit),
                    face = face,
                    fgcolor = n.unresolved and c.muted or c.text,
                }
                local spot = Graph.labelSpot(lay, edges, n, tw:getSize(), dots, placed)
                if spot then
                    placed[#placed + 1] = spot
                    bb:paintRect(spot.x, spot.y, spot.w, spot.h, c.bg)
                    tw:paintTo(bb, spot.x, spot.y)
                end
                if tw.free then tw:free() end
                if spot then break end
            end
        end
    end
end

---------------------------------------------------------------------------
-- o widget

local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Widget = require("ui/widget/widget")

Graph.Widget = Widget:extend{
    width = nil, height = nil,
    data = nil,        -- Index.neighbors(...)
    colors = nil,      -- { bg, text, muted, line }
    face = nil,        -- letra dos nomes
    cap_face = nil,    -- letra da linha de baixo
    idle_text = "",    -- a linha de baixo sem nota marcada
    on_open = nil,     -- function(node): o 2º toque
    on_select = nil,   -- function(node|nil)
    on_error = nil,    -- function(err): o desenho falhou
    show_parent = nil, -- a janela (para repintar)
}

function Graph.Widget:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = self.height }
    local cf = self.cap_face or self.face
    self.cap_h = cf and math.floor(cf.size * 1.8) or 0
    local data = self.data or {}
    self.lay = Graph.layout(data.center or { id = "?", name = "" }, data.nodes, self.width, self.height - self.cap_h)
    self.selected = nil
    self.tap_callback = function(pos) return self:onTapGraph(pos) end
end

function Graph.Widget:getSize() return self.dimen end

function Graph.Widget:caption()
    local n = self.selected and self.lay.nodes[self.selected]
    if not n then return self.idle_text or "" end
    local bits = { n.name }
    if n.folder and n.folder ~= "" then bits[#bits + 1] = n.folder end
    return "▸ " .. table.concat(bits, " · ")
end

function Graph.Widget:renderBase(bb)
    local gh = self.height - self.cap_h
    local own = Blitbuffer.new(self.width, gh, bb and bb.getType and bb:getType() or Blitbuffer.TYPE_BB8)
    local ok, err = pcall(Graph.render, own, self.lay, (self.data or {}).edges, self.colors, self.face)
    if not ok then
        if own.free then pcall(own.free, own) end
        error(err, 0)
    end
    self._bb = own
end

function Graph.Widget:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    if self.failed then return end
    local ok, err = pcall(function()
        if not self._bb then self:renderBase(bb) end
        local gh = self.height - self.cap_h
        bb:blitFrom(self._bb, x, y, 0, 0, self.width, gh)
        local c = self.colors
        local n = self.selected and self.lay.nodes[self.selected]
        if n then
            bb:paintCircle(x + n.x, y + n.y, n.r + (n.depth == 0 and 8 or 4), c.text, 2)
        end
        bb:paintRect(x, y + gh, self.width, self.cap_h, c.bg)
        if self.cap_face or self.face then
            local TextWidget = require("ui/widget/textwidget")
            local tw = TextWidget:new{ text = self:caption(), face = self.cap_face or self.face,
                fgcolor = n and c.text or c.muted, max_width = self.width }
            local th = tw:getSize().h
            tw:paintTo(bb, x, y + gh + math.max(0, math.floor((self.cap_h - th) / 2)))
            if tw.free then tw:free() end
        end
    end)
    if not ok then
        self.failed = true
        self.error = err
        if self.on_error then
            local UIManager = require("ui/uimanager")
            UIManager:nextTick(function() self.on_error(err) end)
        end
    end
end

--- O toque (posição na tela): marca a nota; na marcada, abre.
function Graph.Widget:onTapGraph(pos)
    if not pos or not self.dimen.x then return true end
    local id = Graph.hit(self.lay, pos.x - self.dimen.x, pos.y - self.dimen.y)
    if id and id == self.selected then
        if self.on_open then self.on_open(self.lay.nodes[id]) end
        return true
    end
    self.selected = id
    if self.on_select then pcall(self.on_select, id and self.lay.nodes[id] or nil) end
    local UIManager = require("ui/uimanager")
    local d = self.dimen
    UIManager:setDirty(self.show_parent or "all", function() return "ui", d end)
    return true
end

--- A nota marcada (ou nil).
function Graph.Widget:selectedNode() return self.selected and self.lay.nodes[self.selected] or nil end

function Graph.Widget:free()
    if self._bb and self._bb.free then pcall(self._bb.free, self._bb) end
    self._bb = nil
end

return Graph
