-- 7.3: índice das ligações do cofre (guardado e atualizado aos poucos), o
-- grafo local da nota (posições fixas, limite de nós, toque) e as etiquetas.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Nav = require("repouso_vaultnav")
local Index = require("repouso_vaultindex")
local Graph = require("repouso_graph")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v73"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function writeAll(p, s)
    local d = p:match("^(.*)/[^/]*$")
    if d then os.execute("mkdir -p '" .. d .. "'") end
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local function touch(p, t) os.execute(string.format("touch -d @%d '%s'", t, p)) end
local function has(list, x) for _, v in ipairs(list or {}) do if v == x then return true end end return false end
local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return table.concat(acc, "\n")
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
local function tapText(pop, needle)
    for _, t in ipairs(findTaps(pop.pages)) do
        if textsOf(t):find(needle, 1, true) then t.tap_callback(); return true end
    end
    return false
end
local function button(pop, label)
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do if b.text == label then return b end end
end
local function lastShown() return S.shown[#S.shown] end
local NOW = os.time{ year = 2026, month = 12, day = 16, hour = 10, min = 0 }

-- um cofre inventado
local dir = root .. "/cofre"
local function note(rel, body, age)
    writeAll(dir .. "/" .. rel, body)
    touch(dir .. "/" .. rel, NOW - (age or 3600))
end
note("Mapa.md", "---\ntags: [mapa, \"viagem\"]\naliases: [Carta]\n---\n# Mapa\n\nVer [[Rio]], [[Lugares/Praia|a praia]] e"
    .. " [[Fantasma]].\n\n![[Montanha]]\n![[foto.png]]\n\nTexto #viagem e #lugar/praia, mas não `#codigo` nem [[Rio#Foz]].\n")
note("Rio.md", "---\naliases:\n  - apelido do rio\ntags:\n  - agua\n---\n# Rio\n\nVolta ao [[Mapa]]. #agua/doce\n")
note("Lugares/Praia.md", "# Praia\n\nPerto do [[Rio]].\n```\n#nao [[Ilha]]\n```\n")
note("Lugares/Montanha.md", "# Montanha\n\nVista da [[Ilha]]. #1 não é etiqueta\n")
note("Ilha.md", "# Ilha\n")
note("Solta.md", "# Solta\n\nSem ligações.\n")
note("Outra/Rio.md", "outro rio\n")
note("Outra/Nota.md", "[[Rio]] e [[apelido do rio]] e [[Carta]]\n")

local ipath = root .. "/dados/vault-index.lua"

---------------------------------------------------------------------------
T.suite("7.3: leitura de uma nota (etiquetas, apelidos, ligações)")
local fm = Index.frontmatter("---\ntags: a, b\nalias: Um\n---\ncorpo\n")
T.eq(table.concat(fm.tags, ","), "a,b", "tags: em linha")
T.eq(fm.aliases[1], "Um", "alias: (singular) também")
local tags = Index.tagsOf("---\ntags:\n  - x/y\n---\n#um e #dois/tres, #um de novo, `#nao`, #2024, http://site#ancora\n```\n#codigo\n```\n")
T.eq(table.concat(tags, ","), "x/y,um,dois/tres", "propriedades e texto, sem código, números ou âncoras")
local p = Index.parse("[[A]] [[a#Parte]] ![[B]] ![[c.pdf]] ![[D.md]]")
T.eq(table.concat(p.links, ","), "A,B,D.md", "sem repetir; ![[nota]] conta, anexo não")

---------------------------------------------------------------------------
T.suite("7.3: o índice, aos poucos")
Index.reset()
Index.writes = 0
T.eq(Index.load(ipath), false, "ainda sem arquivo")
Nav.invalidate()
local files = Nav.index(dir, NOW)
T.ok(not Index.fresh(dir, files), "sem índice: não está em dia")
local res = Index.update(dir, files, { max_files = 3 })
T.ok(res.done == false and res.read == 3 and res.pending == 5, "um pedaço de cada vez (3 de 8)")
T.eq(Index.writes, 0, "não grava no meio")
T.eq(readAll(ipath), nil, "nem cria o arquivo")
local rounds = 1
while not res.done and rounds < 10 do res = Index.update(dir, files, { max_files = 3 }); rounds = rounds + 1 end
T.ok(res.done and rounds == 3, "termina em 3 pedaços")
T.eq(Index.writes, 1, "grava uma vez, no fim")
T.ok(readAll(ipath) ~= nil and readAll(ipath .. ".tmp") == nil, "arquivo gravado (sem o temporário)")
T.ok(Index.fresh(dir, files), "em dia")
local mapa = Index.note("Mapa.md")
T.ok(has(mapa.out, "Rio.md") and has(mapa.out, "Lugares/Praia.md") and has(mapa.out, "Lugares/Montanha.md"), "as ligações resolvidas (e a nota incorporada)")
T.eq(#mapa.out, 3, "sem repetir [[Rio#Foz]] nem o anexo")
T.eq(table.concat(mapa.unresolved, ","), "Fantasma", "a que não está no Kindle")
T.eq(table.concat(mapa.tags, ","), "mapa,viagem,lugar/praia", "etiquetas sem repetir (propriedades e texto)")
T.eq(table.concat(Index.note("Rio.md").aliases, ","), "apelido do rio", "apelidos em lista")
T.eq(#Index.note("Lugares/Praia.md").tags, 0, "nada do bloco de código")
T.ok(not has(Index.note("Lugares/Praia.md").out, "Ilha.md"), "ligação no código não conta")
T.eq(#Index.note("Lugares/Montanha.md").tags, 0, "#1 não é etiqueta")

---------------------------------------------------------------------------
T.suite("7.3: resolver e ligações de volta")
T.eq(Index.resolve("Rio", "Mapa.md"), "Rio.md", "caminho exato a partir da raiz")
T.eq(Index.resolve("rio", "Outra/Nota.md"), "Rio.md", "a raiz vence também de outra pasta (como no gitnotes)")
T.eq(Index.resolve("Montanha", "Mapa.md"), "Lugares/Montanha.md", "só o nome: acha na subpasta")
T.eq(Index.resolve("Lugares/Praia.md", "Mapa.md"), "Lugares/Praia.md", "com .md")
T.eq(Index.resolve("apelido do rio", "Outra/Nota.md"), "Rio.md", "pelo apelido")
T.eq(Index.resolve("carta", "Outra/Nota.md"), "Mapa.md", "apelido sem diferença de maiúsculas")
T.eq(Index.resolve("Fantasma", "Mapa.md"), nil, "não está no Kindle")
local twin = root .. "/gemeas"
writeAll(twin .. "/A/Nota.md", "a\n"); writeAll(twin .. "/B/Nota.md", "b\n"); writeAll(twin .. "/B/C/Nota.md", "c\n")
writeAll(twin .. "/B/Outra.md", "[[Nota]]\n"); writeAll(twin .. "/Z/Outra.md", "[[nota]]\n")
local tfiles = Nav.index(twin, NOW + 1)
local same = true
-- sem arquivo do índice (reset): só para comparar com a resolução antiga
Index.reset()
Index.update(twin, tfiles, { max_files = 100 })
for _, rel in ipairs({ "B/Outra.md", "Z/Outra.md" }) do
    for _, tgt in ipairs({ "Nota", "nota", "C/Nota", "B/C/Nota" }) do
        if Index.resolve(tgt, rel) ~= Nav.resolve(tfiles, tgt, rel) then same = false end
    end
end
T.eq(Index.resolve("Nota", "B/Outra.md"), "B/Nota.md", "a mesma pasta da nota vem antes")
T.eq(Index.resolve("nota", "Z/Outra.md"), "A/Nota.md", "senão, o caminho mais curto")
T.ok(same, "a mesma resposta do Nav.resolve (mesma pasta, caminho mais curto)")
-- de volta ao cofre
Index.reset()
Index.load(ipath)
T.ok(Index.fresh(dir, files), "lido do arquivo: em dia")
T.eq(table.concat(Index.backlinks("Rio.md"), ","), "Lugares/Praia.md,Mapa.md,Outra/Nota.md", "quem aponta para Rio (lido do arquivo)")
T.eq(table.concat(Index.backlinks("Lugares/Montanha.md"), ","), "Mapa.md", "![[Montanha]] conta como ligação")
T.eq(#Index.backlinks("Solta.md"), 0, "ninguém aponta")
-- o Nav usa o índice em dia (sem ler as notas)
local old_scan = Nav.SCAN_FILES
Nav.SCAN_FILES = 0
local backs, cut = Nav.backlinks(dir, files, "Rio.md")
Nav.SCAN_FILES = old_scan
T.ok(#backs == 3 and cut == false, "Nav.backlinks pelo índice, sem limite")
Nav.SCAN_FILES = 0
local stale = {}
for k, v in pairs(files) do stale[k] = v end
stale["Nova.md"] = { mtime = NOW, size = 1 }
local _, cut2 = Nav.backlinks(dir, stale, "Rio.md")
Nav.SCAN_FILES = old_scan
T.ok(cut2 == true, "índice atrasado: volta à leitura das notas")

---------------------------------------------------------------------------
T.suite("7.3: etiquetas")
local list = {}
for _, t in ipairs(Index.tags()) do list[#list + 1] = t.tag .. "=" .. t.count end
T.eq(table.concat(list, ","), "agua=1,agua/doce=1,lugar=1,lugar/praia=1,mapa=1,viagem=1", "na ordem, a de fora conta as de dentro")
T.eq(table.concat(Index.notesWithTag("agua"), ","), "Rio.md", "#agua pega #agua/doce")
T.eq(table.concat(Index.notesWithTag("#Lugar"), ","), "Mapa.md", "sem # e sem maiúsculas")
T.eq(#Index.notesWithTag("lug"), 0, "só a etiqueta inteira")

---------------------------------------------------------------------------
T.suite("7.3: só grava quando algo mudou")
Index.writes = 0
local before = readAll(ipath)
res = Index.update(dir, files)
T.ok(res.done and res.read == 0 and res.changed == false, "nada para ler")
T.eq(Index.writes, 0, "não grava")
T.eq(readAll(ipath), before, "o arquivo fica igual")
-- uma nota mudou
writeAll(dir .. "/Rio.md", readAll(dir .. "/Rio.md") .. "\nE a [[Ilha]].\n")
touch(dir .. "/Rio.md", NOW - 10)
Nav.invalidate()
files = Nav.index(dir, NOW)
T.ok(not Index.fresh(dir, files), "mudou: atrasado")
res = Index.update(dir, files)
T.ok(res.done and res.read == 1, "relê só a que mudou")
T.eq(Index.writes, 1, "e grava")
T.ok(has(Index.backlinks("Ilha.md"), "Rio.md"), "a ligação nova já aparece")
-- uma saiu, outra chegou (e resolve a que faltava)
os.remove(dir .. "/Solta.md")
note("Fantasma.md", "# Fantasma\n", 5)
Nav.invalidate()
files = Nav.index(dir, NOW)
Index.update(dir, files)
T.eq(Index.note("Solta.md"), nil, "a excluída sai")
T.ok(has(Index.note("Mapa.md").out, "Fantasma.md"), "[[Fantasma]] agora resolve")
T.eq(#Index.note("Mapa.md").unresolved, 0, "e sai das que faltam")
T.eq(Index.writes, 2, "gravou de novo")
-- arquivo estragado não quebra
writeAll(root .. "/ruim.lua", "return {{{")
Index.reset()
T.eq(Index.load(root .. "/ruim.lua"), false, "arquivo estragado: começa do zero")
Index.reset()
Index.load(ipath)
T.ok(Index.fresh(dir, files), "o bom continua valendo")
-- parar no meio (bloqueio)
Index.reset()
res = Index.update(dir, files, { stop = function() return true end })
T.ok(res.read == 0 and not res.done, "parou: nada lido")
Index.reset()
Index.load(ipath)

---------------------------------------------------------------------------
T.suite("7.3: vizinhos para o grafo")
local nb = Index.neighbors("Mapa.md", 1)
local ids = {}
for _, n in ipairs(nb.nodes) do ids[#ids + 1] = n.id end
T.eq(table.concat(ids, ","), "Fantasma.md,Rio.md,Lugares/Montanha.md,Lugares/Praia.md,Outra/Nota.md", "1ª volta: pela pasta e depois pelo nome (saindo e chegando)")
T.eq(nb.dropped, 0, "nada de fora")
T.eq(nb.center.id, "Mapa.md", "a do meio")
local nb2 = Index.neighbors("Mapa.md", 2)
local d2 = {}
for _, n in ipairs(nb2.nodes) do if n.depth == 2 then d2[#d2 + 1] = n.id .. "<" .. n.parent end end
T.eq(table.concat(d2, ","), "Ilha.md<Rio.md", "2ª volta, cada uma com quem a trouxe (a 1ª que liga)")
local ekeys = {}
for _, e in ipairs(nb2.edges) do ekeys[#ekeys + 1] = e.a .. ">" .. e.b end
T.ok(has(ekeys, "Mapa.md>Rio.md") and not has(ekeys, "Rio.md>Mapa.md"), "linhas sem repetir (ida e volta é uma só)")
T.ok(has(ekeys, "Lugares/Montanha.md>Ilha.md"), "linhas entre as de fora também")
local only_out = Index.neighbors("Rio.md", 1, { incoming = false })
local oo = {}
for _, n in ipairs(only_out.nodes) do oo[#oo + 1] = n.id end
T.eq(table.concat(oo, ","), "Ilha.md,Mapa.md", "só as que saem")
-- limite: as mais ligadas ficam
local star = root .. "/estrela"
writeAll(star .. "/Centro.md", "# Centro\n")
for i = 1, 60 do
    local extra = i <= 5 and string.format("[[N%02d]] [[N%02d]] [[N%02d]]", (i % 5) + 1, ((i + 1) % 5) + 1, i + 50) or ""
    writeAll(star .. string.format("/N%02d.md", i), "[[Centro]] " .. extra .. "\n")
end
local sfiles = Nav.index(star, NOW + 2)
Index.reset()
Index.update(star, sfiles, { max_files = 1000, max_secs = 30 })
local snb = Index.neighbors("Centro.md", 1, { max_nodes = Graph.MAX_NODES })
T.eq(#snb.nodes, 40, "no máximo 40 nós")
T.eq(snb.dropped, 20, "e conta as de fora (+20)")
local kept = {}
for _, n in ipairs(snb.nodes) do kept[n.id] = true end
T.ok(kept["N01.md"] and kept["N05.md"] and kept["N55.md"], "as mais ligadas ficam")
Index.reset()
Index.load(ipath)

---------------------------------------------------------------------------
T.suite("7.3: posições do grafo")
local nb3 = Index.neighbors("Mapa.md", 2)
local lay = Graph.layout(nb3.center, nb3.nodes, 480, 420)
local shuffled = {}
for i = #nb3.nodes, 1, -1 do shuffled[#shuffled + 1] = nb3.nodes[i] end
local lay2 = Graph.layout(nb3.center, shuffled, 480, 420)
local same_pos = true
for id, n in pairs(lay.nodes) do
    local m = lay2.nodes[id]
    if not m or m.x ~= n.x or m.y ~= n.y then same_pos = false end
end
T.ok(same_pos, "a mesma nota sai sempre igual (a ordem de entrada não importa)")
T.eq(lay.nodes["Mapa.md"].x .. "," .. lay.nodes["Mapa.md"].y, "240,210", "a nota no meio")
local inside, farther = true, true
for _, n in pairs(lay.nodes) do
    if n.x - n.r < 0 or n.x + n.r > 480 or n.y - n.r < 0 or n.y + n.r > 420 then inside = false end
    if n.depth == 2 then
        local pnode
        for _, x in ipairs(nb3.nodes) do if x.id == n.id then pnode = lay.nodes[x.parent] end end
        local function dist(a) return (a.x - 240) ^ 2 + (a.y - 210) ^ 2 end
        if not pnode or dist(n) <= dist(pnode) then farther = false end
    end
end
T.ok(inside, "tudo dentro da área")
T.ok(farther, "a 2ª volta fica por fora")
local first1 = lay.nodes["Fantasma.md"]
T.ok(first1.x == 240 and first1.y < 210, "a primeira da volta, em cima")
-- toque
T.eq(Graph.hit(lay, first1.x + 3, first1.y - 2), "Fantasma.md", "toque perto da nota")
T.eq(Graph.hit(lay, 2, 2, 10), nil, "toque longe: nada")
T.eq(Graph.hit(lay, 240, 211), "Mapa.md", "a do meio")
-- muitas notas cabem também (limite de 40)
local many = {}
for i = 1, 40 do many[i] = { id = "n" .. i, name = "Nota " .. i, folder = "", depth = i <= 12 and 1 or 2, parent = i <= 12 and "c" or ("n" .. ((i % 12) + 1)) } end
local lay3 = Graph.layout({ id = "c", name = "C" }, many, 480, 420)
local cnt, ok_in = 0, true
for _, n in pairs(lay3.nodes) do
    cnt = cnt + 1
    if n.x < 0 or n.x > 480 or n.y < 0 or n.y > 420 then ok_in = false end
end
T.ok(cnt == 41 and ok_in, "41 nós, todos dentro")
T.eq(Graph.short("Uma nota com nome comprido demais"), "Uma nota com …", "nome cortado em 14 letras")
T.eq(Graph.short("Ação"), "Ação", "curto fica inteiro (acentos contam como uma letra)")

---------------------------------------------------------------------------
T.suite("7.3: linhas e desenho")
local runs = Graph.lineRuns(0, 0, 9, 0)
T.ok(#runs == 1 and runs[1].w == 10, "reta: um trecho só")
runs = Graph.lineRuns(0, 0, 3, 3)
T.eq(#runs, 4, "diagonal: um ponto por linha")
local function pix(rs) local n = 0 for _, r in ipairs(rs) do n = n + r.w * r.h end return n end
T.eq(pix(Graph.lineRuns(5, 2, 0, 40)), 39, "inclinada (de baixo para cima): um ponto por linha")
T.eq(pix(Graph.lineRuns(20, 3, 0, 9)), 21, "deitada: um ponto por coluna")
local function fakeBB(fail)
    local bb = { rects = 0, circles = {}, blits = 0 }
    function bb.paintRect(self) self.rects = self.rects + 1 end
    function bb.paintCircle(self, x, y, r, c, w)
        if fail then error("sem tinta") end
        self.circles[#self.circles + 1] = { x = x, y = y, r = r, w = w }
    end
    function bb.blitFrom(self) self.blits = self.blits + 1 end
    function bb.getType() return 1 end
    function bb.free(self) self.freed = true end
    return bb
end
local c = { bg = "bg", text = "tx", muted = "mu", line = "li" }
local bb = fakeBB()
-- mais uma que não está no Kindle (anel em vez de círculo cheio)
local unodes, uedges = {}, {}
for i, n in ipairs(nb3.nodes) do unodes[i] = n end
for i, e in ipairs(nb3.edges) do uedges[i] = e end
unodes[#unodes + 1] = { id = "?sumida", name = "Sumida", folder = "", depth = 1, parent = "Mapa.md", unresolved = true }
uedges[#uedges + 1] = { a = "Mapa.md", b = "?sumida" }
local layu = Graph.layout(nb3.center, unodes, 480, 420)
Graph.render(bb, layu, uedges, c, { size = 14 })
local nodes_n, rings = 0, 0
for _ in pairs(layu.nodes) do nodes_n = nodes_n + 1 end
for _, ci in ipairs(bb.circles) do if ci.w == 2 then rings = rings + 1 end end
T.eq(#bb.circles, nodes_n + 2, "um círculo por nó (+ o anel da do meio e o fundo da que falta)")
T.eq(rings, 2, "anel: a do meio e a que não está no Kindle")
T.ok(bb.rects > #uedges, "linhas em trechos (retângulos)")

---------------------------------------------------------------------------
T.suite("7.3: o widget (desenhado uma vez, toque marca e abre)")
local BB = require("ffi/blitbuffer")
local real_new = BB.new
local made = {}
BB.new = function(w, h) local b = fakeBB(); b.w, b.h = w, h; made[#made + 1] = b; return b end
local opened
local gw = Graph.Widget:new{ width = 480, height = 460, data = nb3, colors = c, face = { size = 14 }, cap_face = { size = 16 },
    idle_text = "toque", on_open = function(n) opened = n.id end }
local screen = fakeBB()
gw:paintTo(screen, 10, 20)
gw:paintTo(screen, 10, 20)
T.eq(#made, 1, "a imagem fora da tela é feita uma vez só")
T.eq(screen.blits, 2, "e copiada a cada pintura")
T.eq(made[1].h, 460 - gw.cap_h, "a linha de baixo fica fora da imagem")
T.eq(gw:caption(), "toque", "sem nota marcada: a dica")
local ri = gw.lay.nodes["Rio.md"]
gw.tap_callback({ x = 10 + ri.x + 2, y = 20 + ri.y })
T.eq(gw:selectedNode() and gw:selectedNode().id, "Rio.md", "o 1º toque marca")
T.ok(gw:caption():find("Rio", 1, true) ~= nil, "e mostra o nome embaixo")
T.eq(opened, nil, "ainda não abre")
gw.tap_callback({ x = 10 + ri.x, y = 20 + ri.y + 1 })
T.eq(opened, "Rio.md", "o 2º toque abre")
gw:free()
T.ok(made[1].freed, "solta a imagem ao fechar")
-- erro no desenho: avisa (a janela mostra a lista)
local failed_with
BB.new = function() return fakeBB(true) end
local gw2 = Graph.Widget:new{ width = 300, height = 300, data = nb3, colors = c, on_error = function(e) failed_with = e end }
local okp = pcall(gw2.paintTo, gw2, fakeBB(), 0, 0)
S.runScheduled()
T.ok(okp and gw2.failed, "o erro não sai da pintura")
T.ok(failed_with and tostring(failed_with):find("sem tinta", 1, true), "e chega a quem abriu")
BB.new = real_new
-- o Popup passa a posição do toque
local got_pos
local fake_child = { dimen = { x = 50, y = 60, w = 100, h = 100 }, tap_callback = function(pos) got_pos = pos end }
Popup.onTapOutside({ frame = { dimen = { x = 0, y = 0, w = 600, h = 800 } }, close_box = { w = 10, h = 10 },
    pages = { { fake_child } }, page = 1 }, nil, { pos = { x = 70, y = 90 } })
T.ok(got_pos and got_pos.x == 70 and got_pos.y == 90, "a janela passa a posição do toque")

---------------------------------------------------------------------------
T.suite("7.3: na janela da nota e no cofre")
plug:setSetting("obsidian_vault", dir)
plug:setSetting("obsidian_note", nil)
plug:setSetting("obsidian_cloud", nil)
Nav.invalidate()
Index.reset()
S.shown = {}
local npop = Panels.showNote(plug, "Mapa.md")
for _, row in ipairs(Popup.buttonRows(npop.buttons)) do T.ok(#row <= 4, "no máximo 4 botões por linha") end
button(npop, "Ligações").callback()
local lpop = lastShown()
T.eq(lpop.title, "Ligações", "as ligações")
T.ok(button(lpop, "Ver o grafo") ~= nil, "com Ver o grafo")
button(lpop, "Ver o grafo").callback()
local gpop = lastShown()
T.eq(gpop.title, "Mapa", "o grafo da nota")
local gwid = gpop.pages[1][1]
T.ok(gwid and gwid.lay and gwid.lay.nodes["Rio.md"], "o desenho, com as ligadas")
T.ok(button(gpop, "Abrir") and button(gpop, "Profundidade 2") and button(gpop, "Lista") and button(gpop, "‹ Voltar"), "os botões")
T.ok(Index.fresh(dir, Nav.index(dir)), "o índice ficou em dia (cofre pequeno: na hora)")
S.shown = {}
button(gpop, "Abrir").callback(gpop)
T.ok(#S.shown <= 1 and (S.infos[#S.infos] or ""):find("Toque antes", 1, true), "Abrir sem nota marcada: só um aviso")
gwid.dimen.x, gwid.dimen.y = 0, 0
local rnode = gwid.lay.nodes["Rio.md"]
gwid.tap_callback({ x = rnode.x, y = rnode.y })
button(gpop, "Abrir").callback(gpop)
T.eq(lastShown().title, "Rio", "Abrir abre a marcada")
button(lastShown(), "‹ Voltar").callback()
gpop = lastShown()
T.eq(gpop.title, "Mapa", "‹ Voltar na nota volta ao grafo")
button(gpop, "Profundidade 2").callback()
gpop = lastShown()
T.ok(button(gpop, "Profundidade 1") ~= nil, "profundidade 2 (o botão volta para 1)")
T.ok(gpop.pages[1][1].lay.nodes["Ilha.md"] ~= nil, "com as de dois passos")
button(gpop, "Lista").callback()
local lst = lastShown()
local lt = textsOf(lst.pages)
T.ok(lt:find("LIGADAS A ESTA", 1, true) and lt:find("A DOIS PASSOS", 1, true) and lt:find("Ilha", 1, true), "a lista das mesmas notas")
T.ok(tapText(lst, "Montanha"), "toca numa da lista")
T.eq(lastShown().title, "Montanha", "abre a nota")
button(lastShown(), "‹ Voltar").callback()
T.ok(button(lastShown(), "Ver o grafo") ~= nil, "volta para a lista")
button(lastShown(), "Ver o grafo").callback()
button(lastShown(), "‹ Voltar").callback()
T.eq(lastShown().title, "Ligações", "‹ Voltar do grafo volta às ligações")
-- com o índice em dia, as que apontam aparecem logo
local lt2 = textsOf(lastShown().pages)
T.ok(lt2:find("Procurar as notas", 1, true) == nil and lt2:find("Outra", 1, true) ~= nil, "as de volta sem precisar procurar")
-- erro no desenho: a lista no lugar
S.shown = {}
BB.new = function() return fakeBB(true) end
gpop = Panels.noteGraph(plug, "Mapa.md", function() end)
gpop.pages[1][1]:paintTo(fakeBB(), 0, 0)
S.runScheduled()
BB.new = real_new
T.ok(lastShown() ~= gpop and button(lastShown(), "Ver o grafo") ~= nil, "desenho falhou: abre a lista")
-- 7.4: tela cheia; o 2º toque põe a nota no meio; ‹ Anterior; Global
S.shown = {}
local g1 = Panels.noteGraph(plug, "Mapa.md", function() end)
T.ok(g1.fullscreen, "grafo em tela cheia")
local gw1 = g1.pages[1][1]
local first
for _, id in ipairs(gw1.lay.order) do
    local n = gw1.lay.nodes[id]
    if n.depth == 1 and not n.unresolved then first = n; break end
end
gw1.on_open(first)
local g2 = lastShown()
T.eq(g2.title, first.name, "2º toque: a nota vai para o meio")
T.ok(button(g2, "‹ Anterior") ~= nil, "com ‹ Anterior")
button(g2, "‹ Anterior").callback()
T.eq(lastShown().title, "Mapa", "volta à de antes")
button(lastShown(), "Global").callback()
local gg = lastShown()
T.eq(gg.title, "Grafo do cofre", "grafo global")
T.ok(#gg.pages[1][1].lay.order >= 3, "com as notas mais ligadas")
button(gg, "‹ Anterior").callback()
T.eq(lastShown().title, "Mapa", "do global volta à nota")
-- etiquetas no cofre
S.shown = {}
local vpop = Panels.showVaultLocal(plug)
T.ok(button(vpop, "Etiquetas") ~= nil, "Etiquetas na raiz do cofre")
for _, row in ipairs(Popup.buttonRows(vpop.buttons)) do T.ok(#row <= 4, "até 4 botões por linha no cofre") end
button(vpop, "Etiquetas").callback()
local tpop = lastShown()
T.eq(tpop.title, "Etiquetas", "a lista das etiquetas")
local tt = textsOf(tpop.pages)
T.ok(tt:find("viagem", 1, true) and tt:find("doce", 1, true), "com as etiquetas (as de dentro também)")
T.ok(tapText(tpop, "viagem"), "toca numa etiqueta")
local tnp = lastShown()
T.eq(tnp.title, "#viagem", "as notas da etiqueta")
T.ok(tapText(tnp, "Mapa"), "toca numa nota")
T.eq(lastShown().title, "Mapa", "abre a nota")
button(lastShown(), "‹ Voltar").callback()
T.eq(lastShown().title, "#viagem", "volta para a etiqueta")
local sub = Panels.showVaultLocal(plug, "Lugares")
T.eq(button(sub, "Etiquetas"), nil, "só na raiz")

---------------------------------------------------------------------------
T.suite("7.3: atualização em segundo plano")
note("Ilha.md", "# Ilha\n\n[[Mapa]] #ilha\n", 2)
Nav.invalidate()
S.shown = {}
Panels.showVaultLocal(plug)
T.ok(Index.busy(), "o cofre abriu com o índice atrasado: atualiza depois")
for _ = 1, 10 do if Index.busy() then S.runScheduled() end end
T.ok(not Index.busy() and Index.fresh(dir, Nav.index(dir)), "em pedaços, até ficar em dia")
T.ok(has(Index.backlinks("Mapa.md"), "Ilha.md"), "com a mudança")
note("Ilha.md", "# Ilha\n", 1)
Nav.invalidate()
plug._suspended = true
T.eq(Panels.vaultIndexRefresh(plug), false, "com o Kindle bloqueado: não começa")
plug._suspended = nil
T.ok(Panels.vaultIndexRefresh(plug), "acordado: começa")
plug._suspended = true
S.runScheduled(); S.runScheduled()
T.ok(not Index.busy() and not Index.fresh(dir, Nav.index(dir)), "bloqueou no meio: para")
plug._suspended = nil
Index.writes = 0
T.ok(Panels.vaultIndexRefresh(plug), "de novo")
for _ = 1, 10 do if Index.busy() then S.runScheduled() end end
T.eq(Index.writes, 1, "gravou uma vez")
T.eq(Panels.vaultIndexRefresh(plug), true, "em dia, a volta começa…")
for _ = 1, 10 do if Index.busy() then S.runScheduled() end end
T.eq(Index.writes, 1, "…mas não grava nada")
T.ok((readAll("repouso_sync.lua") or ""):find("vaultIndexRefresh", 1, true) ~= nil, "depois de sincronizar o cofre também")

plug:setSetting("obsidian_vault", nil)
os.execute("rm -rf '" .. root .. "'")
