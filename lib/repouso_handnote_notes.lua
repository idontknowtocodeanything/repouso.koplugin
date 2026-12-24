--[[--
7.9: as notas à mão na página Notas (lista e área de leitura) e os cadernos
do Ink Away no Repouso.

Duas fontes, numa lista só, da mais nova à mais velha:
  * as páginas do caderno do Repouso (<icsDir>/maos/*.tinta), "hand:<id>";
  * os cadernos do Ink Away que o Repouso abre (a pasta "ink away/Repouso" e
    o caderno escolhido), "ink:<caminho>".

O Ink Away não deixa a barra dele entrar numa tela de outro plugin: a API de
integração dele (docs/INTEGRATION.md) é para quem mostra as páginas de um
livro aberto. Mas o caderno é um arquivo de dados ("return { ... }", lido
sem código, como o próprio Ink Away faz em ink/project.lua): as páginas são
listas de traços { kind = "ink" | "erase" | "shape", width, pts, color, alpha }.
O Repouso lê o arquivo (pelo ink/project do Ink Away, quando ele está
instalado, ou do mesmo jeito, numa caixa sem nada) e desenha a página mais
nova, só para ver; escrever é sempre no Ink Away.
https://github.com/EmirErtorer/ink-away.koplugin (MIT, Emir Devlet Ertörer).
Nenhum código foi copiado.
]]
local HN = require("repouso_handnote")

local HNotes = {}

HNotes.MAX_FILE = 3 * 1024 * 1024 -- um caderno maior que isso não é lido no Kindle (memória; 7.9.2: era 12 MB)
HNotes.MAX_POINTS = 400000         -- nem desenhado além disso (memória e tempo)
HNotes.MAX_INK = 12                -- cadernos do Ink Away na lista

local function lfs()
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l or nil
end

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and type(I18n) == "table" and I18n.T then return I18n.T(s) end
    return s
end

function HNotes.isHand(rel) return type(rel) == "string" and (rel:sub(1, 5) == "hand:" or rel:sub(1, 4) == "ink:") end

--- Os cadernos do Ink Away que o Repouso usa: { path, mtime }.
function HNotes.inkAwayBooks(plugin)
    local l = lfs()
    if not l or not plugin then return {} end
    local out, seen = {}, {}
    local function add(p)
        if type(p) ~= "string" or seen[p] or not p:match("%.inkaway$") then return end
        local a = l.attributes(p)
        -- 7.12: o caderno enviado pelo Repouso só entra se foi mudado lá (senão, são as mesmas páginas)
        local copy = a
            and plugin.icsDir
            and require("repouso_handnote_ink").isCopy(plugin:icsDir() .. "/maos", p, a.modification)
        if a and a.mode == "file" and not copy then
            seen[p] = true
            out[#out + 1] = { path = p, mtime = a.modification or 0 }
        end
    end
    add(plugin.getSetting and plugin:getSetting("handnote_inkaway_path"))
    local dir = plugin.inkAwayRepousoDir and plugin:inkAwayRepousoDir()
    if dir then
        local ok, iter, st = pcall(l.dir, dir)
        if ok then for f in iter, st do if f:match("%.inkaway$") then add(dir .. "/" .. f) end end end
    end
    table.sort(out, function(a, b) return a.mtime > b.mtime end)
    for i = #out, HNotes.MAX_INK + 1, -1 do out[i] = nil end
    return out
end

--- Os itens da lista da página Notas (mais novos primeiro).
function HNotes.items(plugin, now)
    -- 7.13: antes, o que mudou no caderno do Ink Away (sem mudança, só a hora do arquivo é vista)
    pcall(function() plugin.HandnoteLock.pullInk(plugin) end)
    local items = {}
    local l = lfs()
    if plugin and plugin.icsDir and l then
        local dir = plugin:icsDir() .. "/maos"
        local day, of_day
        -- 7.23: só as soltas (as de uma nota aparecem nela), da mais antiga à mais nova
        for _, id in ipairs(require("repouso_handtext").loose(plugin)) do
            of_day = HN.idDate(id) == day and of_day + 1 or 1
            day = HN.idDate(id)
            local m = l.attributes(HN.path(dir, id), "modification") or 0
            items[#items + 1] = {
                rel = "hand:" .. id,
                name = T("À mão") .. (of_day > 1 and " " .. of_day or ""), -- a data fica à direita
                mtime = m,
                hand = "repouso",
                id = id,
            }
        end
    end
    for _, b in ipairs(HNotes.inkAwayBooks(plugin)) do
        local stem = b.path:match("([^/]+)%.inkaway$") or "Ink Away"
        items[#items + 1] = {
            rel = "ink:" .. b.path,
            name = "Ink Away · " .. stem,
            mtime = b.mtime,
            hand = "inkaway",
            path = b.path,
        }
    end
    table.sort(items, function(a, b) return a.mtime > b.mtime end)
    for _, it in ipairs(items) do it.when = it.id and HN.idDate(it.id) or os.date("%d/%m/%Y", it.mtime) end
    return items
end

--- Mistura as notas à mão na lista das notas de texto (pela data ou no fim).
function HNotes.merge(list, items, by_name, max)
    if #items == 0 then return list end
    local out = {}
    for _, it in ipairs(list) do out[#out + 1] = it end
    for _, it in ipairs(items) do out[#out + 1] = it end
    if not by_name then
        -- as fixadas continuam em cima
        table.sort(out, function(a, b)
            if (a.pinned and true or false) ~= (b.pinned and true or false) then return a.pinned and true or false end
            return (a.mtime or 0) > (b.mtime or 0)
        end)
    end
    for i = #out, (max or 40) + 1, -1 do out[i] = nil end
    return out
end

-- ---------------------------------------------------------------- Ink Away
--- O caderno do Ink Away em `path` (os dados, sem executar nada), ou nil.
function HNotes.loadInkAway(path)
    local l = lfs()
    local size = l and l.attributes(path, "size")
    if size and size > HNotes.MAX_FILE then return nil, "grande demais" end
    -- o leitor do próprio Ink Away (caixa sem nada, e os arquivos grandes divididos)
    local okp, Project = pcall(require, "ink/project")
    if okp and type(Project) == "table" and type(Project.load) == "function" then
        local ok, data = pcall(Project.load, path)
        if ok and type(data) == "table" then return data end
    end
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    if type(s) ~= "string" or s:sub(1, 6) ~= "return" then return nil end
    local chunk = load(s, "=inkaway", "t", {})
    if not chunk then return nil end
    local ok, data = pcall(chunk)
    return ok and type(data) == "table" and data or nil
end

--- A página mais nova do caderno: page, número, total.
function HNotes.newestPage(data)
    local pages = type(data.pages) == "table" and data.pages or { { ops = data.ops } }
    local best, bi
    for i, p in ipairs(pages) do
        if type(p) == "table" and (not best or (tonumber(p.modified) or 0) >= (tonumber(best.modified) or 0)) then
            best, bi = p, i
        end
    end
    return best, bi, #pages
end

local function grayOf(op)
    local g = 0
    if type(op.color) == "table" then
        g = 0.3 * (op.color[1] or 0) + 0.59 * (op.color[2] or 0) + 0.11 * (op.color[3] or 0)
    end
    local a = tonumber(op.alpha) or 255
    return math.floor(255 - (255 - g) * math.max(0, math.min(255, a)) / 255 + 0.5)
end

--- Desenha a página `page` (de um caderno de `pw`×`ph`) numa imagem de até
--- maxw×maxh. `crop`: só a parte escrita (o bloqueio). Devolve a imagem ou nil.
function HNotes.renderInkAway(page, pw, ph, maxw, maxh, crop)
    local ops = type(page) == "table" and page.ops
    if type(ops) ~= "table" or #ops == 0 then return nil end
    local x0, y0, x1, y1 = 0, 0, pw, ph
    if crop then
        x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
        for _, op in ipairs(ops) do
            if op.kind ~= "erase" and type(op.pts) == "table" then
                local r = (tonumber(op.width) or 2) / 2
                for k = 1, #op.pts - 1, 2 do
                    local x, y = op.pts[k], op.pts[k + 1]
                    if x - r < x0 then x0 = x - r end
                    if y - r < y0 then y0 = y - r end
                    if x + r > x1 then x1 = x + r end
                    if y + r > y1 then y1 = y + r end
                end
            end
        end
        if x1 < x0 then return nil end
        local pad = 12
        x0, y0, x1, y1 = math.max(0, x0 - pad), math.max(0, y0 - pad), math.min(pw, x1 + pad), math.min(ph, y1 + pad)
    end
    local bw, bh = math.max(1, x1 - x0), math.max(1, y1 - y0)
    local k = math.min(maxw / bw, maxh / bh)
    if crop then k = math.min(1, k) end
    local w, h = math.max(1, math.floor(bw * k)), math.max(1, math.floor(bh * k))
    local Blitbuffer = require("ffi/blitbuffer")
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    local okS, Shapes = pcall(require, "ink/shapes")
    local budget = HNotes.MAX_POINTS
    local function path(pts, width, color)
        local ww = math.max(1, math.floor(width * k + 0.5))
        if #pts == 2 then
            local x, y = (pts[1] - x0) * k, (pts[2] - y0) * k
            HN.drawSegment(bb, 0, 0, x, y, x, y, ww, color)
        end
        for i = 1, #pts - 3, 2 do
            HN.drawSegment(
                bb,
                0,
                0,
                (pts[i] - x0) * k,
                (pts[i + 1] - y0) * k,
                (pts[i + 2] - x0) * k,
                (pts[i + 3] - y0) * k,
                ww,
                color
            )
        end
        budget = budget - #pts / 2
    end
    for _, op in ipairs(ops) do
        if budget <= 0 then break end
        if type(op) == "table" and type(op.pts) == "table" and #op.pts >= 2 then
            local width = tonumber(op.width) or 2
            if op.kind == "ink" then
                path(op.pts, width, Blitbuffer.Color8(grayOf(op)))
            elseif op.kind == "erase" then
                path(op.pts, width, Blitbuffer.COLOR_WHITE)
            elseif op.kind == "shape" then
                local color = Blitbuffer.Color8(grayOf(op))
                local lines = okS and type(Shapes.outlines) == "function" and select(2, pcall(Shapes.outlines, op))
                if type(lines) ~= "table" then
                    local kind = ({ rect = "rect", ellipse = "ellipse" })[op.shape] or "line"
                    local p = op.pts
                    lines = { HN.shapePoints(kind, p[1], p[2], p[3] or p[1], p[4] or p[2]) }
                end
                for _, ln in ipairs(lines) do path(ln, width, color) end
            end
        end
    end
    return bb
end

-- a última imagem feita (a página Notas pede de novo a cada desenho do painel)
local cache = { key = nil, bb = nil }
function HNotes.release()
    if cache.bb then pcall(cache.bb.free, cache.bb) end
    cache.key, cache.bb = nil, nil
end

--- 7.24: só larga a imagem (a tela que a mostra continua com ela; o coletor
--- de lixo a libera depois).
function HNotes.forget() cache.key, cache.bb = nil, nil end

--- A imagem de um item ("hand:" ou "ink:") para a área de leitura: bb, rótulo.
--- A imagem é desta função (não libere); fica até a próxima.
function HNotes.preview(plugin, rel, maxw, maxh)
    local l = lfs()
    local key, path
    if rel:sub(1, 5) == "hand:" then
        local id = rel:sub(6)
        if not id:match("^[%d%-]+$") then return nil end
        path = HN.path(plugin:icsDir() .. "/maos", id)
    else
        path = rel:sub(5)
    end
    local m = l and l.attributes(path, "modification")
    if not m then return nil end
    key = table.concat({ path, m, maxw, maxh }, "|")
    -- 7.9.2: página em branco ou arquivo ilegível também fica na memória (cache.bb nil)
    if cache.key == key then return cache.bb, cache.label end
    HNotes.release()
    local D = package.loaded["repouso_main"]
    if rel:sub(1, 4) == "ink:" and type(D) == "table" and D.low_memory then return nil end
    local bb, label
    if rel:sub(1, 5) == "hand:" then
        local id = rel:sub(6)
        local page = HN.load(plugin:icsDir() .. "/maos", id)
        if page and not HN.empty(page) then
            local Blitbuffer = require("ffi/blitbuffer")
            local k = math.min(maxw / page.w, maxh / page.h)
            local w, h = math.max(1, math.floor(page.w * k)), math.max(1, math.floor(page.h * k))
            bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
            bb:fill(Blitbuffer.COLOR_WHITE)
            HN.drawPage(bb, 0, 0, page, Blitbuffer.COLOR_BLACK, k, HN.toneFor(Blitbuffer, false))
        end
        label = HN.idDate(id)
    else
        local data = HNotes.loadInkAway(path)
        if data then
            local page, i, n = HNotes.newestPage(data)
            local pw, ph = tonumber(data.w) or 1000, tonumber(data.h) or 1400
            local okr, img = pcall(HNotes.renderInkAway, page, pw, ph, maxw, maxh, false)
            bb = okr and img or nil
            label = string.format(T("Página %d de %d"), i or 1, n or 1) .. " · " .. os.date("%d/%m/%Y", m)
        end
    end
    cache.key, cache.bb, cache.label = key, bb, label
    if not bb then return nil end
    return bb, label
end

--- Abre o item: a página no caderno do Repouso, ou o caderno no Ink Away.
function HNotes.open(plugin, rel)
    if rel:sub(1, 4) == "ink:" then
        local ia = plugin.inkAway and plugin:inkAway()
        if ia and type(ia.openCanvas) == "function" and pcall(ia.openCanvas, ia, false, rel:sub(5)) then
            if plugin.watchInkAwayClose then plugin:watchInkAwayClose() end -- 7.9.2: ao voltar, a imagem nova
            return true
        end
        pcall(function()
            require("ui/uimanager"):show(require("ui/widget/infomessage"):new{
                text = T(
                    "O Ink Away não está ligado. Ligue-o nos plugins do KOReader para abrir este caderno."
                ),
                timeout = 9,
            })
        end
    )
        return false
    end
    local id = rel:sub(6)
    -- 7.23: a folha de uma nota abre entre as folhas dela
    local oko, owned = pcall(require("repouso_handtext").owned, plugin)
    require("repouso_handnote_ui").open(plugin, { id = id, note = oko and owned[id] or nil })
    return true
end

return HNotes
