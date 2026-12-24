-- 7.14: "Preencher a largura no Bookshelf".
-- BSHELF_SRC=<pasta do Bookshelf>: usa a grade e a arrumação dele de verdade.
local T = require("testlib")
local S = require("stubs")
local Fill = require("repouso_shelffill")

local function box(id, c, r, w, h, p) return { id = id, page = p or 1, col = c, row = r, w = w, h = h } end
local function dims(c, r) return { cols = c, rows = r, cell_w = 80, cell_h = 80, gap = 8 } end
-- quantas células livres, e se algo ficou sobreposto ou fora
local function check(list, d, page)
    local seen, n = {}, 0
    for _, b in ipairs(list) do
        if (b.page or 1) == (page or 1) then
            for r = b.row, b.row + b.h - 1 do for c = b.col, b.col + b.w - 1 do
                if r < 1 or c < 1 or r > d.rows or c > d.cols or seen[r * 100 + c] then return -1 end
                seen[r * 100 + c] = true; n = n + 1
            end end
        end
    end
    return d.cols * d.rows - n
end
local PHOTO = { box("clima", 1, 1, 1, 1), box("tarefas", 2, 1, 2, 1), box("noticias", 1, 2, 2, 1), box("painel", 3, 2, 1, 1) }

T.suite("caber na grade")
local function sizes(l) local o = {}; for i, b in ipairs(l) do o[i] = b.id .. b.page .. b.col .. b.row .. b.w .. b.h end; table.sort(o); return table.concat(o, " ") end
local function pagesOf(l) local p, n = {}, 0; for _, b in ipairs(l) do if not p[b.page] then p[b.page] = true; n = n + 1 end end return n end
local out = Fill.fit(PHOTO, dims(6, 2))
T.eq(check(out, dims(6, 2)), 0, "metade da largura vira a largura toda")
T.eq(out[1].w .. out[2].w .. out[3].w .. out[4].w, "2442", "na mesma proporção")
T.eq(PHOTO[1].w .. PHOTO[2].col, "12", "a lista original não muda")
local WIDE = { box("clima", 1, 1, 2, 1), box("tarefas", 3, 1, 4, 1), box("noticias", 1, 2, 4, 1), box("painel", 5, 2, 2, 1) }
for _, set in ipairs({ PHOTO, WIDE }) do
    for c = 2, 8 do for r = 1, 2 do
        local o = Fill.fit(set, dims(c, r))
        if c * r >= 4 then T.ok(o and #o == 4 and pagesOf(o) == 1 and check(o, dims(c, r)) == 0, c .. "x" .. r .. ": uma página, sem espaço vazio") end
    end end
end
local three = Fill.fit(WIDE, dims(3, 2))
T.eq(three[1].w .. three[2].w .. three[3].w .. three[4].w, "1221", "ao reduzir as colunas, a mesma proporção")
local SPLIT = { box("clima", 1, 1, 2, 1), box("tarefas", 1, 2, 2, 1), box("noticias", 1, 1, 2, 1, 2), box("painel", 1, 2, 2, 1, 2) }
local two = Fill.fit(SPLIT, dims(6, 2))
T.ok(pagesOf(two) == 2 and check(two, dims(6, 2), 1) == 0 and check(two, dims(6, 2), 2) == 0, "a página criada por você continua, cada uma sem espaço vazio")
local ten = {}
for i = 1, 10 do ten[i] = box("m" .. i, (i - 1) % 5 + 1, 1, 1, 2, i > 5 and 2 or 1) end
local o10 = Fill.fit(ten, dims(4, 2))
T.ok(pagesOf(o10) == 2 and check(o10, dims(4, 2), 1) == 0 and check(o10, dims(4, 2), 2) == 0, "se não cabe numa página, cada uma por si")
T.ok(Fill.fit({ { id = "x" } }, dims(3, 2)) == nil and Fill.fit(PHOTO, {}) == nil and Fill.fit({}, dims(3, 2)) == nil, "dados estranhos: não mexe")
math.randomseed(7)
local wrong = 0
for _ = 1, 600 do
    local cols, rows, list = math.random(1, 8), math.random(1, 3), {}
    for i = 1, math.random(1, 9) do
        local w, h = math.random(1, cols), math.random(1, rows)
        list[#list + 1] = box("m" .. i, math.random(1, cols - w + 1), math.random(1, rows - h + 1), w, h, math.random(1, 2))
        if check(list, dims(cols, rows), 1) < 0 or check(list, dims(cols, rows), 2) < 0 then list[#list] = nil end
    end
    local d = dims(math.random(2, 8), math.random(1, 3))
    local o = Fill.fit(list, d)
    if o then
        local used = {}
        for _, b in ipairs(o) do used[b.page] = true end
        if #o ~= #list then wrong = wrong + 1 end
        for pg in pairs(used) do if check(o, d, pg) ~= 0 then wrong = wrong + 1 end end
        for _, b in ipairs(o) do if b.w < 1 or b.h < 1 then wrong = wrong + 1 end end
        if sizes(o) ~= sizes(Fill.fit(list, d)) then wrong = wrong + 1 end
    end
    if #list > 0 and #list <= d.cols * d.rows and (not o or pagesOf(o) ~= pagesOf(list)) then wrong = wrong + 1 end
    for i, b in ipairs(o or {}) do for _, x in ipairs(list) do if x.id == b.id and x.page ~= b.page then wrong = wrong + i end end end
end
T.eq(wrong, 0, "600 arrumações ao acaso: nada sobreposto, sumido ou fora da sua página")

T.suite("no Bookshelf")
local src = os.getenv("BSHELF_SRC")
if src then package.path = package.path .. ";" .. src .. "/?.lua" end
local H = {}
local ITEMS = {}
for i, b in ipairs(PHOTO) do ITEMS[i] = { id = b.id, module = "m", at = { page = b.page, col = b.col, row = b.row, w = b.w, h = b.h } } end
function H._storedLayout(bw, Model, items, d) -- luacheck: ignore
    if src then return (require("lib/bookshelf_module_layout").resolveFor(items, d, { migrated = true })) end
    local o, p2 = {}, 0 -- imitação: o que não cabe vai para a página 2
    for i, it in ipairs(items) do
        local at = it.at
        if at.col + at.w - 1 <= d.cols and at.row + at.h - 1 <= d.rows then o[i] = box(it.id, at.col, at.row, at.w, at.h, at.page)
        else p2 = p2 + 1; o[i] = box(it.id, 1, p2, 1, 1, 2) end
    end
    return o
end
function H.build(bw, w, h, pad, opts)
    opts = opts or {}
    if bw.boom then error("erro do módulo") end
    local surface = opts.surface or "hero"
    local boxes = opts.edit and opts.edit.boxes or H._storedLayout(bw, {}, ITEMS, bw.dims, false, surface, w, h, pad)
    bw.drawn = boxes
    bw._module_grid = { surface = surface, boxes = boxes, dims = bw.dims }
    return "grade", nil, 3
end
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
Dashboard.current = plug
package.loaded["lib/bookshelf_module_kit"] = { setOnHomeShelf = function() end }
package.loaded["lib/bookshelf_hero_modules"] = H
if not src then
    local Ses = {}
    Ses.__index = Ses
    function Ses.new(o)
        local bx = {}
        for i, b in ipairs(o.boxes) do bx[i] = box(b.id, b.col, b.row, b.w, b.h, b.page) end
        return setmetatable({ host = o.host, items = o.items, boxes = bx, key = o.key }, Ses)
    end
    function Ses:commit()
        for _, it in ipairs(self.items) do for _, b in ipairs(self.boxes) do
            if b.id == it.id then it[self.key] = { page = b.page, col = b.col, row = b.row, w = b.w, h = b.h } end
        end end
        self.host:model().save(self.items)
    end
    package.loaded["lib/bookshelf_module_grid_session"] = Ses
end
local plain = H.build
local layout0 = H._storedLayout
T.ok(not Fill.on() and not Fill.install(plug) and not H._repouso_fill and H._storedLayout == layout0, "desligada por padrão: a arrumação não é tocada")
local item
for _, it in ipairs(plug:bookshelfCardItem().sub_item_table) do if tostring(it.text):find("^Preencher") then item = it end end
T.ok(item and not item.checked_func(), "a opção está na lista, desmarcada")
local rebuilt = 0
local bw = { dims = dims(6, 2), _rebuild = function() rebuilt = rebuilt + 1 end }
item.callback()
T.ok(item.checked_func() and H._repouso_fill, "liga")
local a, b, c = H.build(bw, 564, 190, 9)
T.ok(a == "grade" and b == nil and c == 3, "devolve o mesmo que o Bookshelf")
T.eq(check(bw.drawn, bw.dims), 0, "desenha na largura toda")
T.eq(sizes(bw._module_grid.boxes), sizes(PHOTO), "o editor recebe o tamanho guardado")
T.ok(check(bw._module_grid.boxes, bw.dims) == 6, "e as posições guardadas")
local first = sizes(bw.drawn)
for _, c2 in ipairs({ 5, 3, 2, 4, 8 }) do
    bw.dims = dims(c2, 2); H.build(bw, 564, 190, 9)
    T.ok(pagesOf(bw.drawn) == 1 and check(bw.drawn, bw.dims) == 0, c2 .. " colunas: uma página só")
end
bw.dims = dims(6, 2); H.build(bw, 564, 190, 9)
T.eq(sizes(bw.drawn), first, "ampliar e reduzir volta ao mesmo desenho")
-- o editor aberto num zoom apertado
local saved = 0
local Session = src and require("lib/bookshelf_module_grid_session") or package.loaded["lib/bookshelf_module_grid_session"]
local function deep(v) if type(v) ~= "table" then return v end local o = {}; for k, x in pairs(v) do o[k] = deep(x) end return o end
local function session()
    return Session.new({ items = deep(ITEMS), boxes = bw._module_grid.boxes, dims = bw.dims, key = "at",
        host = { model = function() return { save = function(its) saved = saved + 1; ITEMS = deep(its) end } end } })
end
local function ats() local l = {}; for i, it in ipairs(ITEMS) do l[i] = box(it.id, it.at.col, it.at.row, it.at.w, it.at.h, it.at.page) end return l end
bw.dims = dims(2, 2); H.build(bw, 564, 460, 9)
T.eq(pagesOf(bw._module_grid.boxes), 1, "num zoom apertado, o editor abre com tudo na mesma página")
session():commit()
T.ok(saved == 1 and sizes(ats()) == sizes(PHOTO), "abrir e fechar sem mudar nada guarda os mesmos tamanhos")
local s2 = session(); s2.boxes[1].col, s2.boxes[2].col = s2.boxes[2].col, s2.boxes[1].col
local want = sizes(s2.boxes); s2:commit()
T.ok(saved == 2 and sizes(ats()) == want and pagesOf(ats()) == 1, "uma mudança sua é guardada, numa página só")
-- 7.22.1: um módulo levado para uma página nova fica nela depois de Concluir
for i, p in ipairs(PHOTO) do ITEMS[i].at = { page = 1, col = p.col, row = p.row, w = p.w, h = p.h } end
for _, c2 in ipairs({ 6, 3 }) do
    for i, p in ipairs(PHOTO) do ITEMS[i].at = { page = 1, col = p.col, row = p.row, w = p.w, h = p.h } end
    bw.dims = dims(c2, 2); H.build(bw, 564, 190, 9)
    local s3 = session()
    if src then
        s3.host.render = function() end
        s3:select("painel"); T.ok(s3:moveToPage(s3:newPage()), "Nova página")
    else
        for _, x in ipairs(s3.boxes) do if x.id == "painel" then x.page, x.col, x.row = 2, 1, 1 end end
    end
    s3:commit(); H.build(bw, 564, 190, 9)
    T.ok(pagesOf(ats()) == 2 and pagesOf(bw.drawn) == 2, c2 .. " colunas: Concluir mantém a página 2")
    T.ok(check(bw.drawn, bw.dims, 1) == 0 and check(bw.drawn, bw.dims, 2) == 0, c2 .. " colunas: as duas preenchidas")
    T.eq(pagesOf(bw._module_grid.boxes), 2, c2 .. " colunas: o editor reabre com as duas")
    local kept = sizes(ats()); session():commit()
    T.eq(sizes(ats()), kept, c2 .. " colunas: abrir e concluir de novo não muda nada")
    bw.dims = dims(2, 2); H.build(bw, 564, 460, 9)
    T.eq(pagesOf(bw.drawn), 2, "e o zoom também não junta")
end
-- 7.23: ao concluir, o painel fica na página em que a edição terminou
for _, on in ipairs({ true, false }) do
    local way = on and "opção ligada" or "opção desligada"
    plug:setSetting(Fill.KEY, on)
    for i, p in ipairs(PHOTO) do ITEMS[i].at = { page = i == 4 and 2 or 1, col = p.col, row = p.row, w = p.w, h = p.h } end
    bw.dims = dims(6, 2); bw._hero_page = 1
    H.build(bw, 564, 190, 9, { edit = { page = 2, boxes = PHOTO } }); H.build(bw, 564, 190, 9)
    T.eq(bw._hero_page, 2, way .. ": Concluir mostra a página do módulo")
    H.build(bw, 564, 190, 9, { surface = "fullscreen", edit = { page = 1, boxes = PHOTO } })
    H.build(bw, 564, 190, 9, { edit = { boxes = PHOTO } })
    T.eq(bw._hero_page, 2, way .. ": a tela cheia e uma edição sem página não mexem")
    bw._hero_page = 1; H.build(bw, 564, 190, 9)
    T.eq(bw._hero_page, 1, way .. ": depois, a página é a que você escolher")
end
plug:setSetting(Fill.KEY, true); bw._hero_page = nil
-- páginas guardadas com um buraco (1 e 3): Concluir sem mudança usa a numeração do editor
if src then
    for i, p in ipairs(PHOTO) do ITEMS[i].at = { page = i == 4 and 3 or 1, col = p.col, row = p.row, w = p.w, h = p.h } end
    H.build(bw, 564, 190, 9); session():commit()
    T.eq(ITEMS[4].at.page, 2, "sem página vazia no meio")
end
for i, p in ipairs(PHOTO) do ITEMS[i].at = { page = 1, col = p.col, row = p.row, w = p.w, h = p.h } end
bw.dims = dims(6, 2)
H.build(bw, 564, 190, 9, { surface = "fullscreen" })
T.eq(check(bw.drawn, bw.dims), 6, "a tela cheia de módulos não muda")
local edit = { boxes = PHOTO }
H.build(bw, 564, 190, 9, { edit = edit })
T.ok(bw.drawn == PHOTO, "no editor, o tamanho guardado")
bw.boom = true
local ok, err = pcall(H.build, bw, 564, 190, 9)
T.ok(not ok and tostring(err):find("erro do módulo", 1, true), "um erro do Bookshelf chega a ele igual")
bw.boom = nil
Fill.install(plug)
H.build(bw, 564, 190, 9); T.eq(check(bw.drawn, bw.dims), 0, "instalar de novo não empilha")
item.callback()
T.ok(rebuilt == 1 and not item.checked_func(), "desligar redesenha a estante")
H.build(bw, 564, 190, 9); T.eq(check(bw.drawn, bw.dims), 6, "e volta ao desenho do Bookshelf")
-- Bookshelf que mudou por dentro
package.loaded["lib/bookshelf_hero_modules"] = { build = plain }
local n = #S.infos
item.callback()
T.ok(not item.checked_func() and #S.infos == n + 1, "versão sem as funções: avisa e fica desligada")
package.loaded["lib/bookshelf_hero_modules"], package.loaded["lib/bookshelf_module_kit"] = nil, nil
package.loaded["lib/bookshelf_module_grid_session"] = nil

T.suite("clima largo e baixo")
local src_cards = S.read and io.open("lib/repouso_cards_data.lua"):read("*a") or ""
T.ok(src_cards:find("m.low = { temp", 1, true) and io.open("lib/repouso_cards.lua"):read("*a"):find("m.kicker, m.kickers = m.low[1], m.low", 1, true),
    "sem altura para o destaque, a temperatura vai no título")
