--[[--
7.12: as notas à mão do Repouso como um caderno de verdade do Ink Away
(https://github.com/EmirErtorer/ink-away.koplugin), com traços que a borracha,
o laço e o desfazer dele alcançam, em vez de imagens. 7.13: nos dois sentidos:
o que muda lá volta para a nota, e uma página nova de lá vira uma nota.

O caderno é só destas notas ("Notas do Repouso.inkaway", na pasta "Repouso" da
biblioteca dele); nenhum outro é tocado. O arquivo é lido e montado pelo
próprio Ink Away (ink/project); nenhum código dele foi copiado.

O que já foi acertado fica em <pasta das notas>/inkaway.txt:
    caderno <hora do caderno> <caminho>
    ida-e-volta
    mexido (há no caderno algo que só o Ink Away mostra: texto, imagem…)
    antigo <hora> <caminho> (o caderno de antes da 7.13, já copiado para este)
    <nota> <hora da tinta> <página no caderno> <soma> <escala> <dx> <dy>
A soma diz se a página mudou no Ink Away; a hora, se a nota mudou aqui. Só um
lado mudou: o outro acompanha. Os dois: ficam as duas versões, cada uma numa
página. Uma página apagada num lado não é apagada no outro, nem volta.
O ponto do caderno é o da nota × escala + (dx, dy).
]]
local HN = require("repouso_handnote")

local Ink = {}

Ink.BOOK = "Notas do Repouso.inkaway"
Ink.STATE = "inkaway.txt"
Ink.MAX_FILE = 6 * 1024 * 1024  -- um caderno maior não é aberto (memória do Kindle)
Ink.AUTO_FILE = 1536 * 1024     -- nem acertado sozinho: só a pedido
Ink.MAX_POINTS = 300000         -- pontos por envio; o resto vai no próximo

local function lfs()
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l or nil
end

local function mtime(path)
    local l = lfs()
    return l and tonumber((l.attributes(path, "modification"))) or nil
end

--- A soma dos traços de uma página (para saber se mudou).
function Ink.sum(ops)
    local a, n = 7, 0
    local function add(v) a = (a * 31 + math.floor((tonumber(v) or 0) * 4 + 0.5)) % 2147483647 end
    for _, op in ipairs(type(ops) == "table" and ops or {}) do
        n = n + 1
        add(op.width); add(type(op.color) == "table" and op.color[1] or 0)
        for _, v in ipairs(type(op.pts) == "table" and op.pts or {}) do add(v) end
        for _, k in ipairs({ "x", "y", "w", "h", "angle", "alpha" }) do add(op[k]) end
        if op.kind ~= "ink" then add(#tostring(op.kind)) end
    end
    return n .. "-" .. a
end

local floor = math.floor
local function q4(v) return floor(v * 4 + 0.5) / 4 end

-- 7.20: algum ponto fora da folha `w`×`h`?
local function past(ops, w, h)
    for _, op in ipairs(ops) do
        local pts = type(op) == "table" and type(op.pts) == "table" and op.pts or {}
        for i = 1, #pts - 1, 2 do
            if (tonumber(pts[i]) or 0) > w or (tonumber(pts[i + 1]) or 0) > h then return true end
        end
    end
    return false
end

--- Onde a página do Repouso fica na folha `w`×`h` do caderno, com linhas a
--- cada `gap`: no meio; na altura, em passos de uma linha, para a letra
--- continuar sobre a pauta.
function Ink.place(page, w, h, gap)
    local k = math.min(1, w / page.w, h / page.h)
    local ox, oy = floor((w - page.w * k) / 2), floor((h - page.h * k) / 2)
    if gap and gap > 0 then oy = floor(oy / gap) * gap end
    return { k = k, ox = ox, oy = oy }
end

local function toOp(s, t)
    local pts, g = {}, s.g or 0
    for i = 1, #s - 1, 2 do pts[i], pts[i + 1] = q4(s[i] * t.k + t.ox), q4(s[i + 1] * t.k + t.oy) end
    return { kind = "ink", style = "solid", alpha = 255, width = math.max(1, q4((s.w or 1) * t.k)),
        color = g > 0 and { g, g, g } or nil, pts = pts }
end

--- O cinza (0 preto, 255 branco) de um traço do Ink Away.
local function grayOf(op)
    local g, c = 0, op.color
    if type(c) == "table" then
        g = 0.3 * (tonumber(c[1]) or 0) + 0.59 * (tonumber(c[2]) or 0) + 0.11 * (tonumber(c[3]) or 0)
    end
    local a = math.max(0, math.min(255, tonumber(op.alpha) or 255))
    return floor(255 - (255 - g) * a / 255 + 0.5)
end

--- O Repouso desenha isto? (tinta e formas vazias)
local function drawable(op)
    return type(op) == "table" and type(op.pts) == "table" and not op.hidden and (not op.sym or op.sym == "off")
        and ((op.kind == "ink" and #op.pts >= 2) or (op.kind == "shape" and not op.fill and #op.pts >= 4))
end

--- Um traço ou uma forma do Ink Away como traços do Repouso. nil: o que o
--- Repouso não desenha (texto, imagem, preenchimento, simetria).
local function toStrokes(op, t)
    if not drawable(op) then return nil end
    local lines
    if op.kind == "ink" then lines = { op.pts }
    else
        local ok, Shapes = pcall(require, "ink/shapes")
        local okl, l = pcall(function() return ok and Shapes.outlines(op) end)
        if okl and type(l) == "table" and #l > 0 then lines = l
        else
            local p = op.pts
            lines = {
                HN.shapePoints(({ rect = "rect", ellipse = "ellipse" })[op.shape] or "line", p[1], p[2], p[3], p[4]),
            }
        end
    end
    local out, g = {}, grayOf(op)
    for _, pts in ipairs(lines) do
        local s = { w = math.max(1, floor((tonumber(op.width) or 2) / t.k + 0.5)), g = g > 0 and g or nil }
        for i = 1, math.min(#pts - 1, 2 * HN.MAX_POINTS - 1), 2 do
            s[i], s[i + 1] = q4(((tonumber(pts[i]) or 0) - t.ox) / t.k), q4(((tonumber(pts[i + 1]) or 0) - t.oy) / t.k)
        end
        if #s >= 2 then out[#out + 1] = s end
    end
    return out
end

local function strokeKey(s) return (s.w or 1) .. ":" .. (s.g or 0) .. ":" .. table.concat(s, ",") end
local function pool(list, key)
    local by = {}
    for _, s in ipairs(list) do local k = key(s); by[k] = by[k] or {}; table.insert(by[k], s) end
    return by
end
local function take(by, k) return by[k] and table.remove(by[k], 1) end

--- Os traços de uma página do Repouso como os do Ink Away, no lugar `t`. As
--- camadas à vista vão juntas, na ordem (os cadernos do Ink Away não têm
--- camadas); as ocultas ficam de fora. `there`: o que está na página de lá: o
--- que não mudou aqui continua o mesmo traço (cor, pincel, pressão, forma), e
--- o que o Repouso não desenha fica embaixo.
--- Devolve os traços e quantos pontos eles têm.
function Ink.ops(page, t, there)
    local list, out, n = {}, {}, 0
    for _, l in ipairs(HN.Layers.stacks(page)) do
        for _, s in ipairs(l) do if s.u and #s >= 2 then list[#list + 1] = s end end -- o marcador embaixo da tinta
        for _, s in ipairs(l) do if not s.u and #s >= 2 then list[#list + 1] = s end end
    end
    local same, gone = {}, {}
    if there then
        local by = pool(list, strokeKey)
        for _, op in ipairs(there) do
            local mine = toStrokes(op, t)
            if mine then
                local got = {}
                for i, m in ipairs(mine) do got[i] = take(by, strokeKey(m)) end
                if #got == #mine and #got > 0 then
                    same[got[1]] = op
                    for i = 2, #got do gone[got[i]] = true end
                else
                    for i = 1, #mine do local s = got[i]; if s then table.insert(by[strokeKey(s)], s) end end
                end
            elseif type(op) == "table" and (op.kind ~= "erase" or #out > 0) then out[#out + 1] = op end
        end
    end
    for _, s in ipairs(list) do
        if not gone[s] then
            out[#out + 1] = same[s] or toOp(s, t)
            n = n + #s / 2
        end
    end
    return out, n
end

--- As duas páginas têm os mesmos traços à vista?
local function sameInk(a, b)
    local function keys(p)
        local out = {}
        for _, l in ipairs(HN.Layers.stacks(p)) do for _, s in ipairs(l) do out[#out + 1] = strokeKey(s) end end
        table.sort(out)
        return table.concat(out, "|")
    end
    return keys(a) == keys(b)
end

--- A borracha do Ink Away nos traços que já estavam embaixo dela.
local function rub(p, op, t)
    local pts, r = op.pts, (tonumber(op.width) or 20) / 2 / t.k
    local step, lx, ly = math.max(1, r * 0.6), nil, nil
    local function at(x, y) HN.eraseArea(p, x, y, r); lx, ly = x, y end
    for i = 1, #pts - 1, 2 do
        local x, y = ((tonumber(pts[i]) or 0) - t.ox) / t.k, ((tonumber(pts[i + 1]) or 0) - t.oy) / t.k
        if lx then
            local x0, y0, d = lx, ly, math.sqrt((x - lx) ^ 2 + (y - ly) ^ 2)
            local parts = math.min(400, floor(d / step))
            for k = 1, parts do at(x0 + (x - x0) * k / parts, y0 + (y - y0) * k / parts) end
        end
        if not lx or x ~= lx or y ~= ly then at(x, y) end
    end
end

--- A página do Ink Away (`ops`, numa folha `w`×`h`) como página do Repouso.
--- `old`: a nota de antes (o traço que não mudou lá continua na sua camada e
--- com a sua ponta) ou só o tamanho dela. Devolve a página, o lugar dela na
--- folha e se ficou de fora algo que só o Ink Away mostra; nil: tinta demais.
function Ink.page(ops, t, old, w, h)
    local p = { v = 1, w = old.w, h = old.h, strokes = {}, ops = {}, redo = {} }
    local by = pool(old.strokes or {}, function(s) return Ink.sum({ toOp(s, t) }) end)
    local top, hidden = nil, {}
    for _, l in ipairs(old.layers or {}) do if l.hidden then hidden[l.id] = true else top = l.id end end
    if old.layer and not hidden[old.layer] then top = old.layer end
    local partial, total, from = false, 0, {}
    for _, op in ipairs(type(ops) == "table" and ops or {}) do
        if type(op) == "table" and op.kind == "erase" and type(op.pts) == "table" then rub(p, op, t); p.ops = {}
        else
            local was = type(op) == "table" and op.kind == "ink" and take(by, Ink.sum({ op }))
            local list = was and { was } or toStrokes(op, t)
            if not list then partial = true end
            for i, s in ipairs(list or {}) do
                from[s] = { op, i }
                if not was and top and top ~= 1 then s.l = top end
                p.strokes[#p.strokes + 1] = s
                total = total + #s / 2
            end
            if #p.strokes > HN.MAX_STROKES or total > HN.MAX_TOTAL then return nil end
        end
    end
    local out = false
    for _, s in ipairs(p.strokes) do
        for i = 1, #s - 1, 2 do
            if s[i] < 0 or s[i + 1] < 0 or s[i] > p.w - 1 or s[i + 1] > p.h - 1 then out = true end
        end
    end
    -- a oculta nem foi enviada: continua na nota
    for _, s in ipairs(old.strokes or {}) do if hidden[s.l or 1] then p.strokes[#p.strokes + 1] = s end end
    if out then
        -- escrito fora da área da nota: a folha inteira do caderno cabe nela
        -- (e o que passar da folha, numa página maior do Ink Away)
        local x0, y0 = 0, 0
        for _, s in ipairs(p.strokes) do
            for i = 1, #s - 1, 2 do
                local x, y = s[i] * t.k + t.ox, s[i + 1] * t.k + t.oy
                x0, y0, w, h = math.min(x0, x), math.min(y0, y), math.max(w, x + 1), math.max(h, y + 1)
            end
        end
        w, h = w - x0, h - y0
        local k = math.max(1, w / (p.w - 3), h / (p.h - 3))
        local n = { k = math.ceil(k * 1000) / 1000, ox = 0, oy = 0 }
        n.ox, n.oy = floor(x0 + (w - p.w * n.k) / 2), floor(y0 + (h - p.h * n.k) / 2)
        for i, s in ipairs(p.strokes) do
            local c = { w = math.max(1, floor((s.w or 1) * t.k / n.k + 0.5)), g = s.g, t = s.t, u = s.u, l = s.l }
            -- direto do traço de lá, para reconhecê-lo depois; o que a
            -- borracha cortou, do pedaço
            local o = from[s] and toStrokes(from[s][1], n)[from[s][2]]
            if o then
                c.w = o.w
                for j = 1, #o do c[j] = math.max(0, math.min((j % 2 == 1 and p.w or p.h) - 1, o[j])) end
            end
            for j = 1, o and 0 or #s - 1, 2 do
                c[j] = math.max(0, math.min(p.w - 1, q4((s[j] * t.k + t.ox - n.ox) / n.k)))
                c[j + 1] = math.max(0, math.min(p.h - 1, q4((s[j + 1] * t.k + t.oy - n.oy) / n.k)))
            end
            p.strokes[i] = c
        end
        t = n
    end
    p.layers, p.layer = old.layers, old.layer
    return p, t, partial
end

local function idTime(id)
    local y, mo, d, hh, mm, ss = tostring(id):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)(%d%d)(%d*)")
    if not y then return 0 end
    return os.time {
        year = tonumber(y),
        month = tonumber(mo),
        day = tonumber(d),
        hour = tonumber(hh),
        min = tonumber(mm),
        sec = tonumber(ss) or 0,
    } or 0
end

-- ---------------------------------------------------------------- o que já foi
function Ink.readState(dir)
    local st = { ids = {} }
    local f = io.open(dir .. "/" .. Ink.STATE, "rb")
    if not f then return st end
    for line in f:lines() do
        local at, path = line:match("^caderno (%d+) (.+)$")
        if at then st.at, st.path = tonumber(at), path end
        if line == "mexido" then st.edited = true end
        if line == "ida-e-volta" then st.both = true end
        local om, op = line:match("^antigo (%d+) (.+)$")
        if om then st.old = { mtime = tonumber(om), path = op } end
        local id, m, page, sum, rest = line:match("^([%d%-]+) (%d+) (%d+) (%S+)(.*)$")
        if id then
            local k, ox, oy = rest:match("^ (%S+) (%S+) (%S+)$")
            k, ox, oy = tonumber(k), tonumber(ox), tonumber(oy)
            st.ids[id] = {
                mtime = tonumber(m),
                page = tonumber(page),
                sum = sum,
                t = k and k > 0 and ox and oy and { k = k, ox = ox, oy = oy } or nil,
            }
        end
    end
    f:close()
    return st
end

--- Grava num provisório e só troca se tudo foi para o disco (com o disco
--- cheio, quem falha é o close).
local function write(path, text)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local Safe = require("repouso_safe")
    local okw = f:write(text)
    if okw and Safe.syncFile then okw = Safe.syncFile(f) end -- 7.28: uma queda de energia não corta o caderno
    local okc = f:close()
    if not okw or not okc or not os.rename(tmp, path) then os.remove(tmp); return false end
    if Safe.syncDirs then pcall(Safe.syncDirs, { [path:match("^(.*)/[^/]*$") or "."] = true }) end
    return true
end

local function writeState(dir, st)
    local out, ids = { string.format("caderno %d %s", st.at or 0, st.path), "ida-e-volta" }, {}
    for id in pairs(st.ids) do ids[#ids + 1] = id end
    table.sort(ids)
    if st.edited then out[#out + 1] = "mexido" end
    if st.old then out[#out + 1] = string.format("antigo %d %s", st.old.mtime, st.old.path) end
    for _, id in ipairs(ids) do
        local s = st.ids[id]
        out[#out + 1] = string.format("%s %d %d %s", id, s.mtime, s.page, s.sum)
            .. (s.t and string.format(" %.10g %d %d", s.t.k, s.t.ox, s.t.oy) or "")
    end
    return write(dir .. "/" .. Ink.STATE, table.concat(out, "\n") .. "\n")
end

--- O caderno enviado, sem mudança do lado de lá: as mesmas notas que o Repouso
--- já mostra (não aparece duas vezes na lista, nem no bloqueio). O caderno
--- antigo, depois de copiado, também.
function Ink.isCopy(dir, path, m)
    if type(path) ~= "string" then return false end
    local st = Ink.readState(dir)
    if st.old and st.old.path == path then return (m or 0) <= st.old.mtime end
    if path:sub(-#Ink.BOOK) ~= Ink.BOOK then return false end
    return st.path == path and st.at ~= nil and not st.edited and (m or 0) <= st.at + 1
end

-- ---------------------------------------------------------------- acertar
--- O caderno está aberto no Ink Away agora? (ele gravaria por cima)
local function isOpen(path)
    local ok, UIManager = pcall(require, "ui/uimanager")
    for _, w in ipairs(ok and UIManager._window_stack or {}) do
        local v = type(w) == "table" and w.widget
        if type(v) == "table" and v.doc_path == path then return true end
    end
    return false
end

--- Falta copiar o caderno antigo `old`? Uma vez só; grande demais, junto com
--- `size` (o do comum): "big", e os dois ficam como estão.
local function wantsOld(st, old, size)
    if type(old) ~= "string" or old:sub(-#Ink.BOOK) == Ink.BOOK or (st.old and st.old.path == old) then return false end
    local l = lfs()
    local a = l and l.attributes(old)
    if type(a) ~= "table" or a.mode ~= "file" then return false end
    return (a.size or 0) + (size or 0) > Ink.AUTO_FILE and "big" or not isOpen(old)
end

--- Copia as páginas de `old` (um caderno do Ink Away já lido) para o fim de
--- `data`, inteiras: também os textos e as imagens. As que já estão lá e as em
--- branco ficam de fora. Devolve quantas foram.
local function adopt(data, old, dw, dh)
    local top, have, n, ids, new = 0, {}, 0, {}, {}
    -- a mesma página: feita no mesmo segundo (mesmo que já mudada); sem a hora, com os mesmos traços
    local function key(p) return (tonumber(p.created) or 0) > 0 and tonumber(p.created) or Ink.sum(p.ops) end
    for _, p in ipairs(data.pages) do
        if type(p) == "table" then top = math.max(top, tonumber(p.id) or 0); have[key(p)] = tonumber(p.id) or true end
    end
    for _, p in ipairs(type(old.pages) == "table" and old.pages or { { ops = old.ops } }) do
        if type(p) == "table" and p.ops == nil and p.id == nil then p = { ops = p } end -- um arquivo bem antigo
        if type(p) == "table" and type(p.ops) == "table" and #p.ops > 0 then
            local there = have[key(p)]
            if there then ids[p.id or 0] = there
            else
                local c = {}
                for k, v in pairs(p) do c[k] = v end
                top = top + 1; n = n + 1
                ids[p.id or 0] = top
                c.id, c.src = top, nil
                -- numa folha maior que a deste caderno, a página continua grande
                local wx = (tonumber(p.wx) or tonumber(old.wx) or 1) * math.max(1, (tonumber(old.w) or dw) / dw)
                local hx = (tonumber(p.hx) or tonumber(old.hx) or 1) * math.max(1, (tonumber(old.h) or dh) / dh)
                c.wx, c.hx = wx > 1 and wx or nil, hx > 1 and hx or nil
                data.pages[#data.pages + 1], new[#new + 1] = c, c
            end
        end
    end
    -- as ligações entre as páginas copiadas
    for _, p in ipairs(new) do
        for _, op in ipairs(p.ops) do
            local to = type(op) == "table" and op.kind == "link" and type(op.to) == "table" and not op.to.path and op.to
            if to and to.id and type(ids[to.id]) == "number" then to.id, to.page = ids[to.id], nil end
        end
    end
    return n
end

--- O que está em `path` mudou desde o último acerto, ou falta copiar `old`?
--- (só olha a hora dos arquivos)
function Ink.stale(dir, path, old)
    local m = mtime(path)
    local st = Ink.readState(dir)
    if wantsOld(st, old, m and tonumber((lfs().attributes(path, "size")))) == true then return true end
    if not m then return false end
    return st.path ~= path or not st.both or st.at ~= m
end

--- Acerta as notas de `dir` com o caderno, nos dois sentidos. `o`: { root (a
--- biblioteca), w, h, paper, gap, only (as notas a enviar; nil: todas), auto
--- (sem ninguém pedir), create (faz o caderno mesmo sem nota nenhuma), old (o
--- caderno que o Repouso abria antes da 7.13: copiado uma vez, sem mexer nele) }.
--- Devolve { sent, updated (no caderno), pulled, came (no Repouso), partial,
--- same, failed, left, path, notes (as notas que mudaram aqui), copied (páginas
--- do caderno antigo), old_big }, ou nil e o motivo: "off" (Ink Away desligado), "open", "big", "damaged" ou "write".
function Ink.sync(dir, o)
    local okp, Project = pcall(require, "ink/project")
    if
        not okp
        or type(Project) ~= "table"
        or type(Project.load) ~= "function"
        or type(Project.serializeNotebook) ~= "function"
    then
        return nil, "off"
    end
    local l = lfs()
    if not l or not o.root then return nil, "off" end
    local folder = o.root .. "/Repouso"
    if l.attributes(folder, "mode") ~= "directory" then pcall(l.mkdir, folder) end
    local path = folder .. "/" .. Ink.BOOK
    if isOpen(path) then return nil, "open" end
    local st = Ink.readState(dir)
    local size = l.attributes(path, "size")
    if size and size > (o.auto and Ink.AUTO_FILE or Ink.MAX_FILE) then return nil, "big" end
    -- apagado, ou outra biblioteca: vai tudo de novo
    if not size or st.path ~= path then st = { ids = {}, old = st.old } end

    -- o que mudou aqui desde a última vez (sem ler o caderno, se nada mudou)
    local r = {
        sent = 0,
        updated = 0,
        pulled = 0,
        came = 0,
        partial = 0,
        same = 0,
        failed = 0,
        left = 0,
        path = path,
        notes = {},
    }
    local ids, todo = HN.list(dir), {}
    for _, id in ipairs(o.only or ids) do
        local m = mtime(HN.path(dir, id))
        if m and st.ids[id] and st.ids[id].mtime == m then r.same = r.same + 1
        elseif m then todo[#todo + 1] = { id = id, mtime = m } end
    end
    local create = o.create and not size
    local wants = wantsOld(st, o.old, size)
    r.old_big = wants == "big" or nil
    if #todo == 0 and not create and wants ~= true and (not size or (st.both and st.at == mtime(path))) then
        return r
    end

    local data
    if size then
        local ok, d = pcall(Project.load, path)
        if not ok or type(d) ~= "table" or type(d.pages) ~= "table" then return nil, "damaged" end
        data = d
    else
        data = {
            w = o.w,
            h = o.h,
            pages = {},
            template = { style = o.paper or "lines", size = o.gap or 40, strength = 45 },
        }
    end
    local dw, dh = tonumber(data.w) or o.w, tonumber(data.h) or o.h
    local gap = type(data.template) == "table" and tonumber(data.template.size) or o.gap
    local function save()
        -- o que mais houver no arquivo continua nele
        local extra = {}
        for k, v in pairs(data) do
            if
                not ({ v = 1, w = 1, h = 1, wx = 1, hx = 1, template = 1, toc = 1, pages = 1, deck = 1, cards = 1 })[k]
            then
                extra[k] = v
            end
        end
        local oks, text = pcall(Project.serializeNotebook, data, nil, extra)
        if not oks or type(text) ~= "string" or (type(Project.loads) == "function" and not Project.loads(text)) then
            return "damaged"
        end
        if not write(path, text) then return "write" end
    end
    if wants == true then
        local at = mtime(o.old)
        local ok, old = pcall(Project.load, o.old)
        if ok and type(old) == "table" and (type(old.pages) == "table" or type(old.ops) == "table") then
            r.copied = adopt(data, old, dw, dh)
            -- gravadas antes de tudo: se algo falhar depois, elas já estão no caderno
            local why = r.copied > 0 and save()
            if why then return nil, why end
            st.old = { mtime = at or 0, path = o.old }
        else
            r.failed = r.failed + 1
            st.old = { mtime = 0, path = o.old }
        end -- ilegível: não tenta a cada vez, e continua na lista
    end
    local by, top, sums = {}, 0, {}
    for _, p in ipairs(data.pages) do
        if type(p) == "table" and type(p.id) == "number" then
            by[p.id] = p
            if p.id > top then top = p.id end
        end
    end
    local function sumOf(p) sums[p] = sums[p] or Ink.sum(p.ops); return sums[p] end
    local function load(id)
        local ok, page = pcall(HN.load, dir, id)
        return ok and page or nil
    end

    -- 1) do Ink Away para cá
    local mapped, taken, note_w, note_h = {}, {}, nil, nil
    for _, id in ipairs(ids) do taken[id] = true end
    for id, was in pairs(st.ids) do
        taken[id] = true
        if by[was.page] then mapped[was.page] = id end
    end
    -- o registro se perdeu: a mesma página já está lá?
    for _, id in ipairs(ids) do
        if not st.ids[id] then
            local born, page = idTime(id), nil
            for _, p in ipairs(data.pages) do
                if
                    type(p) == "table"
                    and p.id
                    and not mapped[p.id]
                    and (p.created == born or (tonumber(p.created) or 0) <= 0)
                then
                    page = page or load(id)
                    local t = page and Ink.place(page, dw, dh, gap)
                    local same = t and Ink.sum(Ink.ops(page, t)) == sumOf(p)
                    if t and not same then
                        -- ou a nota veio dela
                        local got, at = Ink.page(p.ops, t, { w = page.w, h = page.h }, dw, dh)
                        if got and sameInk(got, page) then same, t = true, at end
                    end
                    if same then
                        st.ids[id] = { mtime = mtime(HN.path(dir, id)) or 0, page = p.id, sum = sumOf(p), t = t }
                        mapped[p.id] = id
                        break
                    end
                end
            end
        end
    end
    -- grava aqui a página `p` do caderno na nota `id`
    local function pull(id, p, old, t)
        local page, at, partial = Ink.page(p.ops, t, old, dw, dh)
        if partial then r.partial = r.partial + 1 end
        if not page then r.failed = r.failed + 1; return false end
        local ok, saved = pcall(HN.save, dir, id, page)
        if not ok or not saved then r.failed = r.failed + 1; return false end
        st.ids[id] = { mtime = mtime(HN.path(dir, id)) or os.time(), page = p.id, sum = sumOf(p), t = at }
        mapped[p.id], taken[id] = id, true
        r.notes[#r.notes + 1] = id
        return true
    end
    for _, p in ipairs(data.pages) do
        local id = type(p) == "table" and p.id and mapped[p.id]
        local was = id and st.ids[id]
        if was and sumOf(p) ~= was.sum then
            local m = mtime(HN.path(dir, id))
            -- 7.28: outra hora, até anterior (relógio atrasado). Só a hora mudou, e não os traços: não vira cópia
            local mine = m and m ~= was.mtime and load(id)
            if m and m ~= was.mtime
                and not (mine and was.t and Ink.sum(Ink.ops(mine, was.t)) == was.sum) then
                -- mudou dos dois lados: a de lá vira outra nota, a daqui vai como outra página
                st.ids[id], mapped[p.id] = nil, nil
            else
                local old = m and load(id)
                if m and not old then r.failed = r.failed + 1
                else
                    old = old or { w = o.pw or dw, h = o.ph or dh }
                    if pull(id, p, old, was.t or Ink.place(old, dw, dh, gap)) then r.pulled = r.pulled + 1 end
                end
            end
        end
    end
    for _, p in ipairs(data.pages) do
        if type(p) == "table" and type(p.id) == "number" and not mapped[p.id] then
            local any = false
            for _, op in ipairs(type(p.ops) == "table" and p.ops or {}) do
                if drawable(op) then any = true; break end
            end
            if any then
                if not note_w then
                    -- do tamanho das outras notas
                    local last = #ids > 0 and load(ids[#ids])
                    if last and last.w > last.h then last = nil end -- 7.20: escrita deitada, no relógio de mesa
                    note_w, note_h = last and last.w or o.pw or dw, last and last.h or o.ph or dh
                end
                local born = tonumber(p.created) or 0
                if born <= 0 then born = tonumber(p.modified) or 0 end
                local blank = { w = note_w, h = note_h }
                if pull(HN.newId(born > 0 and born or os.time(), taken), p, blank, Ink.place(blank, dw, dh, gap)) then
                    r.came = r.came + 1
                end
            elseif type(p.ops) == "table" and #p.ops > 0 then
                r.partial = r.partial + 1
            end
        end
    end

    -- 2) daqui para o Ink Away
    local points, changed = 0, 0
    for _, it in ipairs(todo) do
        local was = st.ids[it.id]
        if was and was.mtime == it.mtime then r.same = r.same + 1 -- reconhecida, ou acabou de vir de lá
        elseif points > Ink.MAX_POINTS then r.left = r.left + 1
        else
            local page = load(it.id)
            if not page then r.failed = r.failed + 1
            else
                local there = was and by[was.page]
                local t = there and was.t or Ink.place(page, dw, dh, gap)
                local ops, n = Ink.ops(page, t, there and there.ops)
                if there and past(ops, dw, dh) and not past(there.ops, dw, dh) then -- a nota cresceu
                    t = Ink.place(page, dw, dh, gap)
                    ops, n = Ink.ops(page, t, there.ops)
                end
                points = points + n
                local sum = Ink.sum(ops)
                if there then
                    if sum == sumOf(there) then r.same = r.same + 1
                    else
                        there.ops, there.modified = ops, it.mtime
                        r.updated, changed = r.updated + 1, changed + 1
                    end
                    st.ids[it.id] = { mtime = it.mtime, page = there.id, sum = sum, t = t }
                elseif #ops > 0 then -- em branco e nova: nada a enviar
                    top = top + 1
                    data.pages[#data.pages + 1] = {
                        id = top,
                        ops = ops,
                        title = HN.idLabel(it.id),
                        created = idTime(it.id),
                        modified = it.mtime,
                    }
                    r.sent, changed = r.sent + 1, changed + 1
                    st.ids[it.id] = { mtime = it.mtime, page = top, sum = sum, t = t }
                end
            end
        end
    end
    st.path = path
    if create and #data.pages == 0 then
        -- vai ser aberto agora: com uma folha em branco
        data.pages[1] = { id = 1, ops = {}, created = os.time(), modified = os.time() }
        changed = 1
    end
    local why
    if changed > 0 then why = save() end
    if why then
        -- o que veio de lá já está gravado; o que ia fica para a próxima
        if #r.notes == 0 then return nil, why end
        local keep = Ink.readState(dir)
        if keep.path ~= path then keep = { ids = {} } end
        keep.old = st.old
        for _, id in ipairs(r.notes) do
            for k, was in pairs(keep.ids) do if was.page == st.ids[id].page then keep.ids[k] = nil end end
            keep.ids[id] = st.ids[id]
        end
        keep.path, keep.at = path, keep.at or 0
        writeState(dir, keep)
        return nil, why, r
    end
    -- um texto ou uma imagem só de lá: o caderno continua na lista das notas
    st.edited = false
    for _, p in ipairs(data.pages) do
        for _, op in ipairs(type(p) == "table" and type(p.ops) == "table" and p.ops or {}) do
            if type(op) == "table" and op.kind ~= "erase" and not drawable(op) then st.edited = true end
        end
    end
    st.at = mtime(path) or os.time()
    r.recorded = writeState(dir, st)
    return r
end

return Ink
