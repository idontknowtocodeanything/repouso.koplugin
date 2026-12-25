-- 7.12: as notas à mão como um caderno editável do Ink Away.
-- INKAWAY_SRC=<pasta do Ink Away>: usa a leitura e a gravação dele de verdade;
-- sem ela, um ink/project mínimo deste teste.
local T = require("testlib")
require("stubs")
local HN = require("repouso_handnote")
local Ink = require("repouso_handnote_ink")
local src = os.getenv("INKAWAY_SRC")
if src then
    package.path = package.path .. ";" .. src .. "/?.lua"
else
    local function ser(v)
        if type(v) == "number" then return string.format(v == math.floor(v) and "%d" or "%.6g", v) end
        if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
        local o = {}
        for _, x in ipairs(v) do o[#o + 1] = ser(x) end
        for k, x in pairs(v) do if type(k) == "string" then o[#o + 1] = string.format("[%q]=", k) .. ser(x) end end
        return "{" .. table.concat(o, ",") .. "}"
    end
    package.loaded["ink/project"] = {
        serializeNotebook = function(nb, _, extra)
            local r = { v = 2, w = nb.w, h = nb.h, template = nb.template, pages = nb.pages }
            for k, v in pairs(extra or {}) do r[k] = v end
            return "return " .. ser(r)
        end,
        loads = function(s) return load(s) ~= nil end,
        load = function(p)
            local f = io.open(p, "rb"); if not f then return nil end
            local s = f:read("*a"); f:close()
            local c = load(s, "x", "t", {}); return c and c()
        end,
    }
end
local Project = require("ink/project")
local lfs = require("libs/libkoreader-lfs")
local base = TESTDIR .. "/ink712"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos' '" .. base .. "/lib'")
local dir, root = base .. "/maos", base .. "/lib"
local book = root .. "/Repouso/" .. Ink.BOOK
local O = { root = root, w = 600, h = 800, paper = "lines", gap = 32 }
local tick = os.time() - 5000
local function age(p) tick = tick + 10; os.execute(string.format("touch -d @%d '%s'", tick, p)) end
local function note(id, f)
    local p = HN.new(580, 640)
    f(p); HN.save(dir, id, p); age(HN.path(dir, id)); return p
end
local function line(p, x0, y0, x1, y1, w, g, tip, under)
    HN.begin(p, x0, y0, w or 4, g or 0, tip, under); HN.extend(p, x1, y1); HN.finish(p)
end
local function pages() local d = Project.load(book); return d.pages, d end
local function read(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end

T.suite("7.12: o caderno editável")
local A, B, C = "2026-01-02-101010", "2026-01-03-111111", "2026-01-04-121212"
note(A, function(p) line(p, 10, 20, 100, 20); line(p, 10, 60, 200, 90, 21, 0xB8, "s", true) end)
note(B, function(p)
    line(p, 50, 50, 90, 90)
    HN.Layers.add(p); line(p, 60, 60, 80, 200, 7)
    HN.Layers.add(p); line(p, 5, 5, 6, 60, 2); HN.Layers.toggle(p, p.layer)
end)
note(C, function(p) line(p, 1, 1, 9, 9); HN.clear(p) end)
local before = read(HN.path(dir, A))
local r = Ink.sync(dir, O)
T.ok(r and r.sent == 2 and r.failed == 0, "duas páginas escritas vão; a em branco não")
local pg, data = pages()
T.eq(#pg, 2, "duas páginas no caderno")
T.ok(data.w == 600 and data.h == 800 and data.template.style == "lines" and data.template.size == 32, "do tamanho da tela, com a mesma pauta")
T.eq(pg[1].title, "02/01 · 10:10", "o título é a data da nota")
T.ok(pg[1].ops[1].kind == "ink" and pg[1].ops[1].width == 21 and pg[1].ops[1].color[1] == 0xB8, "o marcador por baixo, no cinza dele")
T.eq(#pg[2].ops, 2, "as camadas juntas, sem a oculta")
local q = pg[1].ops[2].pts
T.ok(q[3] - q[1] == 90 and q[2] == q[4], "o traço no tamanho e no lugar, sem esticar")
T.eq((q[2] - 20) % 32, 0, "e na mesma altura em relação à pauta")
T.eq(read(HN.path(dir, A)), before, "a página do Repouso não mudou")

T.suite("7.12: enviar de novo")
local text = read(book)
r = Ink.sync(dir, O)
T.ok(r.sent == 0 and r.updated == 0 and r.same == 3 - 1 and read(book) == text, "nada mudou: não grava nem repete")
T.ok(Ink.isCopy(dir, book, lfs.attributes(book, "modification")), "é só a cópia das notas do Repouso")
note(A, function(p) line(p, 10, 20, 300, 20) end)
r = Ink.sync(dir, O)
pg = pages()
T.ok(r.updated == 1 and #pg == 2 and #pg[1].ops == 1, "mudou só no Repouso: a mesma página é atualizada")
-- mudou no Ink Away
data = select(2, pages())
data.pages[1].ops[2] = { kind = "ink", width = 3, pts = { 1, 1, 2, 2 } }
data.pages[3] = { id = 9, ops = { { kind = "ink", width = 3, pts = { 4, 4, 5, 5 } } }, title = "Escrita lá" }
local f = io.open(book, "wb"); f:write(Project.serializeNotebook(data)); f:close()
os.execute(string.format("touch -d @%d '%s'", os.time() + 60, book))
T.ok(not Ink.isCopy(dir, book, os.time() + 60), "mudado lá: volta a aparecer como um caderno")
r = Ink.sync(dir, O)
T.ok(r.sent == 0 and #pages()[1].ops == 2 and r.pulled == 1, "o que você mudou lá fica lá e vem para a nota")
T.eq(#HN.load(dir, A).strokes, 2, "a nota tem o traço novo")
T.ok(r.came == 1 and #HN.list(dir) == 4, "a página nova de lá vira uma nota")
T.ok(Ink.isCopy(dir, book, lfs.attributes(book, "modification")), "tudo acertado: de novo a mesma coisa")
-- os dois lados
local function there(fn)
    local d = select(2, pages()); fn(d)
    local h = io.open(book, "wb"); h:write(Project.serializeNotebook(d)); h:close(); age(book)
end
tick = os.time() + 100
there(function(d) d.pages[1].ops[3] = { kind = "ink", width = 5, pts = { 7, 7, 70, 70 } } end)
note(A, function(p) line(p, 10, 20, 400, 20) end)
r = Ink.sync(dir, O); pg = pages()
T.ok(r.sent == 1 and r.came == 1 and r.updated == 0 and #pg == 4, "mudou dos dois lados: ficam as duas")
T.ok(#pg[1].ops == 3 and #pg[4].ops == 1 and pg[4].id == 10, "nada seu é sobrescrito, e os números não se repetem")
T.eq(#HN.list(dir), 5, "e as duas estão também no Repouso")
r = Ink.sync(dir, O)
T.ok(r.sent + r.updated + r.pulled + r.came == 0, "depois disso, nada a acertar")

T.suite("7.13: ida e volta")
-- a ponta, a camada e a camada oculta da nota sobrevivem a uma mudança lá
there(function(d)
    for _, p in ipairs(d.pages) do if p.title == HN.idLabel(B) then p.ops[#p.ops + 1] = { kind = "ink", width = 6, color = { 80, 80, 80 }, alpha = 255, pts = { 100, 300, 160, 300 }, pr = { 200, 90 }, style = "pencil" } end end
end)
local b0 = HN.load(dir, B)
r = Ink.sync(dir, O)
local b1 = HN.load(dir, B)
T.ok(r.pulled == 1 and #b1.strokes == #b0.strokes + 1 and #b1.layers == 3, "o traço de lá entra na nota, com as camadas dela")
local lay = {}
for _, s in ipairs(b1.strokes) do lay[#lay + 1] = (s.l or 1) .. "/" .. #s end
T.ok(table.concat(lay, " "):find("3/4", 1, true), "a camada oculta continua")
-- mudar aqui não estraga o traço de lá (pincel e pressão)
HN.Layers.select(b1, 2); line(b1, 20, 400, 90, 400); HN.save(dir, B, b1); age(HN.path(dir, B))
r = Ink.sync(dir, O)
local mine
for _, p in ipairs(pages()) do if p.title == HN.idLabel(B) then mine = p end end
local pencil
for _, op in ipairs(mine.ops) do if op.style == "pencil" then pencil = op end end
T.ok(r.updated == 1 and pencil and pencil.pr and #pencil.pr == 2 and pencil.pts[1] == 100, "o que não mudou aqui continua o mesmo traço lá")
-- texto e imagem ficam lá; a borracha de lá apaga aqui
there(function(d)
    for _, p in ipairs(d.pages) do
        if p.title == HN.idLabel(B) then
            table.insert(p.ops, 1, { kind = "text", x = 10, y = 10, w = 50, h = 20, text = "oi" })
            p.ops[#p.ops + 1] = { kind = "erase", width = 30, pts = { 130, 280, 130, 320 } }
            p.ops[#p.ops + 1] = { kind = "shape", shape = "rect", width = 3, pts = { 200, 200, 300, 260 } }
        end
    end
end)
r = Ink.sync(dir, O)
b1 = HN.load(dir, B)
local cut, box = 0, false
for _, s in ipairs(b1.strokes) do
    if s.g and s.g > 60 and s.g < 100 then cut = cut + 1 end
    if #s >= 8 then box = true end
end
T.eq(cut, 2, "a borracha de lá corta o traço aqui")
T.ok(box and r.partial == 1, "a forma vem como traço; o texto fica só lá")
T.ok(not Ink.isCopy(dir, book, lfs.attributes(book, "modification")), "e por isso o caderno continua na lista")
line(b1, 20, 500, 90, 500); HN.save(dir, B, b1); age(HN.path(dir, B)); Ink.sync(dir, O)
local kinds = {}
for _, p in ipairs(pages()) do if p.title == HN.idLabel(B) then for _, op in ipairs(p.ops) do kinds[op.kind] = (kinds[op.kind] or 0) + 1 end end end
T.ok(kinds.text == 1 and kinds.shape == 1, "mudar aqui não tira o texto nem a forma de lá")
-- escrito fora da área da nota
there(function(d)
    for _, p in ipairs(d.pages) do if p.title == HN.idLabel(A) and #p.ops == 1 then p.ops[2] = { kind = "ink", width = 4, pts = { 5, 2, 590, 2 } }; p.ops[3] = { kind = "ink", width = 4, pts = { 5, 795, 590, 795 } } end end
end)
Ink.sync(dir, O)
local wide
for _, id in ipairs(HN.list(dir)) do local p = HN.load(dir, id); if #p.strokes == 3 and p.strokes[3][3] > 500 then wide = { p = p, id = id } end end
local lo, hi = math.huge, 0
for _, s in ipairs(wide.p.strokes) do for i = 2, #s, 2 do lo, hi = math.min(lo, s[i]), math.max(hi, s[i]) end end
T.ok(lo >= 0 and hi <= wide.p.h - 1 and hi - lo > wide.p.h * 0.9, "na margem da folha de lá: a folha inteira cabe na nota")
line(wide.p, 100, 300, 200, 300); HN.save(dir, wide.id, wide.p); age(HN.path(dir, wide.id)); Ink.sync(dir, O)
local ok_pos = false
for _, p in ipairs(pages()) do for _, op in ipairs(p.ops) do if op.pts and op.pts[1] == 5 and op.pts[2] == 795 and #p.ops == 4 then ok_pos = true end end end
T.ok(ok_pos, "e ao voltar nada muda de lugar nem de tamanho lá")
-- apagar num lado
local n0 = #pages()
HN.delete(dir, wide.id); note(C, function(p) line(p, 1, 1, 9, 9) end)
Ink.sync(dir, O)
T.ok(#pages() == n0 + 1 and #HN.list(dir) == 4, "apagada aqui: não volta sozinha, e lá continua")
-- o registro da 7.12, com mudanças feitas lá e nunca trazidas
local sf = read(dir .. "/" .. Ink.STATE):gsub("ida%-e%-volta\n", ""):gsub("(\n[%d%-]+ %d+ %d+ )%S+[^\n]*", "%10-0")
local sh = io.open(dir .. "/" .. Ink.STATE, "wb"); sh:write(sf); sh:close()
r = Ink.sync(dir, O)
T.ok(r.pulled >= 3 and r.sent == 0, "vindo da 7.12: o que você já tinha mudado lá é trazido")
T.suite("7.13.1: o caderno antigo")
local oldbook = root .. "/Repouso/Caderno.inkaway"
local link = { kind = "link", x = 1, y = 1, w = 9, h = 9, to = { id = 2, page = 2 } }
local h0 = io.open(oldbook, "wb")
h0:write(Project.serializeNotebook({ w = 600, h = 800, template = { style = "grid", size = 40 }, pages = {
    { id = 1, created = 1700000000, modified = 1700000000, title = "Antiga", ops = { { kind = "ink", width = 4, pts = { 100, 100, 200, 100 } }, { kind = "text", x = 5, y = 5, w = 50, h = 20, text = "oi" }, link } },
    { id = 2, created = 1700000100, modified = 1700000100, wx = 2, hx = 1, ops = { { kind = "ink", width = 4, pts = { 100, 300, 1150, 300 } } } },
    { id = 3, created = 1700000200, modified = 1700000200, ops = {} } } }))
h0:close(); age(oldbook)
local old_text, np, nn = read(oldbook), #pages(), #HN.list(dir)
local OO = {}; for k, v in pairs(O) do OO[k] = v end; OO.old = oldbook; OO.auto = true
T.ok(Ink.stale(dir, book, oldbook) and not Ink.stale(dir, book), "falta copiar")
local o_autof = Ink.AUTO_FILE; Ink.AUTO_FILE = lfs.attributes(book, "size") + 10
r = Ink.sync(dir, OO)
T.ok(r.old_big and not r.copied and #pages() == np, "os dois juntos grandes demais: não copia, e diz")
Ink.AUTO_FILE = o_autof
local o_op = io.open
io.open = function(p, m) if m == "wb" and p:find("inkaway.tmp", 1, true) then return nil end return o_op(p, m) end -- luacheck: ignore
T.eq(select(2, Ink.sync(dir, OO)), "write", "disco cheio: avisa")
io.open = o_op -- luacheck: ignore
T.ok(#pages() == np and #HN.list(dir) == nn, "e nada fica pela metade")
r = Ink.sync(dir, OO); pg = pages()
T.ok(r.copied == 2 and r.came == 2 and #pg == np + 2 and #HN.list(dir) == nn + 2, "as páginas escritas são copiadas e viram notas")
T.eq(read(oldbook), old_text, "o original não muda")
local c1, c2 = pg[np + 1], pg[np + 2]
T.ok(c1.title == "Antiga" and #c1.ops == 3 and c1.ops[2].text == "oi" and c1.ops[3].to.id == c2.id, "com o título, o texto e a ligação entre elas")
local big = HN.load(dir, os.date("%Y-%m-%d-%H%M%S", 1700000100))
T.ok(c2.wx == 2 and big and big.strokes[1][3] - big.strokes[1][1] > big.w * 0.8 and big.strokes[1][3] < big.w, "a página larga cabe inteira na nota")
line(big, 10, 500, 60, 500); HN.save(dir, os.date("%Y-%m-%d-%H%M%S", 1700000100), big); age(HN.path(dir, os.date("%Y-%m-%d-%H%M%S", 1700000100)))
Ink.sync(dir, OO)
T.eq(pages()[np + 2].ops[1].pts[3], 1150, "e, mudada aqui, o traço de lá continua no lugar")
T.ok(Ink.isCopy(dir, oldbook, lfs.attributes(oldbook, "modification")) and not Ink.isCopy(dir, oldbook, lfs.attributes(oldbook, "modification") + 5), "o antigo sai da lista de notas, e volta se você escrever nele")
r = Ink.sync(dir, OO)
T.ok(not r.copied and #pages() == np + 2 and not Ink.stale(dir, book, oldbook), "uma vez só")
os.remove(dir .. "/" .. Ink.STATE); Ink.sync(dir, OO)
T.eq(#pages(), np + 2, "sem o registro, o que já está lá não entra de novo")
h0 = io.open(root .. "/Repouso/Ruim.inkaway", "wb"); h0:write("return { lixo"); h0:close()
OO.old = root .. "/Repouso/Ruim.inkaway"; r = Ink.sync(dir, OO)
T.ok(r.failed == 1 and #pages() == np + 2 and not Ink.stale(dir, book, OO.old) and not Ink.isCopy(dir, OO.old, os.time()), "um antigo ilegível: diz, e não tenta para sempre")
os.remove(OO.old); os.remove(oldbook)
-- volta ao cenário simples
os.execute("rm -f '" .. dir .. "'/* '" .. book .. "'")
note(A, function(p) line(p, 10, 20, 400, 20) end); note(B, function(p) line(p, 50, 50, 90, 90) end); note(C, function() end)
Ink.sync(dir, O)
-- o registro se perdeu
os.remove(dir .. "/" .. Ink.STATE)
r = Ink.sync(dir, O)
T.eq(#pages(), 2, "sem o registro, reconhece o que já está lá")
T.eq(r.sent, 0, "e não repete")
-- apagado lá, página a página e inteiro
data = select(2, pages()); table.remove(data.pages, 2)
f = io.open(book, "wb"); f:write(Project.serializeNotebook(data)); f:close()
r = Ink.sync(dir, O)
T.eq(#pages(), 1, "a página apagada lá não volta sozinha")
os.remove(book)
r = Ink.sync(dir, O)
T.ok(r.sent == 2 and #pages() == 2, "caderno apagado: vai tudo de novo")

T.suite("7.12: quando não dá")
local UIM = require("ui/uimanager")
local o_stack = UIM._window_stack
UIM._window_stack = { { widget = { name = "inkaway_view", doc_path = book } } }
note(A, function(p) line(p, 10, 20, 410, 20) end)
text = read(book)
r = { Ink.sync(dir, O) }
T.ok(r[1] == nil and r[2] == "open" and read(book) == text, "aberto no Ink Away: não grava por cima")
UIM._window_stack = o_stack
local o_open = io.open
io.open = function(p, m) -- luacheck: ignore
    if m == "wb" and p:find("inkaway.tmp", 1, true) then
        o_open(p, m):close()
        return { write = function() return true end, flush = function() return true end, close = function() return nil, "disco cheio" end }
    end
    return o_open(p, m)
end
r = { Ink.sync(dir, O) }
io.open = o_open -- luacheck: ignore
T.ok(r[1] == nil and r[2] == "write" and read(book) == text and not read(book .. ".tmp"), "disco cheio: o caderno de antes fica inteiro")
r = Ink.sync(dir, O)
T.eq(r.updated, 1, "e a página vai na próxima vez")
f = io.open(book, "wb"); f:write("return { lixo"); f:close()
note(A, function(p) line(p, 10, 20, 420, 20) end)
r = { Ink.sync(dir, O) }
T.ok(r[2] == "damaged" and read(book) == "return { lixo", "um arquivo estragado não é tocado")
os.remove(book)
local o_max = Ink.MAX_FILE
Ink.sync(dir, O); Ink.MAX_FILE = 10
note(A, function(p) line(p, 10, 20, 430, 20) end)
T.eq(select(2, Ink.sync(dir, O)), "big", "grande demais: avisa")
Ink.MAX_FILE = o_max
local o_auto = Ink.AUTO_FILE
Ink.AUTO_FILE = 10
T.eq(select(2, Ink.sync(dir, { root = root, w = 600, h = 800, auto = true })), "big", "ao fechar a nota, um caderno grande espera o botão")
Ink.AUTO_FILE = o_auto
local o_pts = Ink.MAX_POINTS
Ink.MAX_POINTS = 1; os.remove(book)
r = Ink.sync(dir, O)
T.ok(r.sent == 1 and r.left == 2, "muita tinta: uma parte por vez")
Ink.MAX_POINTS = o_pts
r = Ink.sync(dir, O)
T.ok(r.sent == 1 and r.left == 0, "e o resto no próximo envio")
r = Ink.sync(dir, { root = base .. "/outra", w = 600, h = 800 })
T.ok(r == nil, "uma pasta que não existe não dá erro")

T.suite("7.12: na janela da nota e no menu")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug.icsDir = function() return base end
plug.inkAway = function() return { name = "inkaway" } end
local HL = Dashboard.HandnoteLock
local o_lib = HL.inkAwayLibrary
HL.inkAwayLibrary = function() return root end
os.execute("rm -f '" .. book .. "' '" .. dir .. "'/*")
local UI = require("repouso_handnote_ui")
local scr = UI.NoteScreen:new{ plugin = plug }
local shown, o_show = nil, UIM.show
UIM.show = function(_, w) shown = w end
scr:press{ file = true }
local send, lib
for _, it in ipairs(scr.panel.items) do
    if it.action.send then send = it end
    if it.action.inkaway then lib = it end
end
T.ok(send and send.h >= 52 and send.w >= 250, "Arquivo tem o botão, num alvo confortável")
T.ok(lib and send.y < lib.y, "acima da biblioteca")
line(scr.page, 10, 10, 90, 90); scr.dirty = true
scr:press(send.action)
T.ok(not scr.dirty and scr.index and #pages() == 1, "grava a página aberta e envia")
T.ok(shown and shown.text:find("1", 1, true), "o resultado aparece")
line(scr.page, 100, 10, 190, 90); scr.dirty = true
os.execute(string.format("touch -d @%d '%s'", os.time() - 60, HN.path(dir, scr.id)))
local st = Ink.readState(dir); st.ids[scr.id].mtime = 0
local rs = Ink.readState; Ink.readState = function() return st end
scr:savePage(); Ink.readState = rs
T.eq(#pages()[1].ops, 2, "ao gravar de vez, a página do caderno acompanha")
T.ok(not read(root .. "/Repouso/" .. scr.id .. ".png"), "sem a imagem de antes")
T.eq(#require("repouso_handnote_notes").inkAwayBooks(plug), 0, "a mesma nota não aparece duas vezes na página Notas")
-- as cópias em imagem de antes: só apaga se você disser
local png = root .. "/Repouso/" .. scr.id .. ".png"
f = io.open(png, "wb"); f:write("x"); f:close()
plug:sendHandnotes()
T.ok(read(png) and shown.ok_callback, "as imagens antigas ficam; pergunta antes")
shown.ok_callback()
T.ok(not read(png) and read(book), "com o sim, só elas saem")
-- desligado: imagem, como antes; opção desligada: nada
local loaded = package.loaded["ink/project"]
package.loaded["ink/project"] = nil
local o_path = package.path
package.path = package.path:gsub("[^;]*nkaway[^;]*;?", "")
HL.shareSaved(plug, { scr.id }, function(id) return HN.path(dir, id, ".png") end)
package.path = o_path; package.loaded["ink/project"] = loaded
T.ok(HN.path(dir, scr.id) and (read(png) ~= nil) == (read(HN.path(dir, scr.id, ".png")) ~= nil), "com o Ink Away desligado, a imagem")
os.remove(png); os.remove(book)
plug.getSetting = function(_, k) if k == "handnote_to_inkaway" then return false end end
T.eq(HL.shareSaved(plug, { scr.id }, function() return "" end), nil, "opção desligada: nada")
T.ok(not read(book), "nem o caderno")
-- o caderno das notas não vira o de escrever
f = io.open(book, "wb"); f:write("return {}"); f:close()
local created
plug.getSetting = function(s, k) if k == "handnote_to_inkaway" then return false end return Dashboard.getSetting(s, k) end
plug.setSetting = function(_, k, v) if k == "handnote_inkaway_path" then created = v end end
plug._inkaway_repouso_dir = root .. "/Repouso"
plug:openInkAwayNotebook({ openCanvas = function() return {} end })
T.eq(created, nil, "com a sincronização desligada, o caderno de escrever é outro")
plug.getSetting = nil; os.remove(book)
local opened
T.ok(plug:openInkAwayNotebook({ openCanvas = function(_, _, p) opened = p end }) and opened == book and #pages() >= 1, "ligada: abre o caderno das notas, já com elas")
UIM.show = o_show; HL.inkAwayLibrary = o_lib
T.suite("7.20: notas escritas deitadas, no relógio de mesa")
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos' '" .. base .. "/lib'")
note(A, function(p) line(p, 20, 20, 560, 20) end); Ink.sync(dir, O)
q = HN.load(dir, A, 784, 434); line(q, 600, 200, 780, 200); HN.save(dir, A, q); age(HN.path(dir, A))
r = Ink.sync(dir, O)
local far = 0
for _, op in ipairs(pages()[1].ops) do for i = 1, #op.pts - 1, 2 do far = math.max(far, op.pts[i]) end end
T.ok(r.updated == 1 and #pages()[1].ops == 2 and far <= 600, "a nota que cresceu cabe inteira na folha")
r = Ink.sync(dir, O); T.ok(r.updated == 0 and r.pulled == 0, "e não vai nem volta de novo")
data = select(2, pages())
data.pages[2] = { id = 9, created = os.time() - 50, title = "Escrita lá",
    ops = { { kind = "ink", width = 4, pts = { 30, 30, 570, 30 } } } }
f = io.open(book, "wb"); f:write(Project.serializeNotebook(data)); f:close()
os.execute(string.format("touch -d @%d '%s'", os.time() + 60, book))
r = Ink.sync(dir, O); T.eq(r.came, 1, "uma página nova de lá")
for _, id in ipairs(HN.list(dir)) do
    if id ~= A then q = HN.load(dir, id); T.ok(q.w < q.h, "chega em pé, mesmo com a última nota deitada") end
end
os.execute("rm -rf '" .. base .. "'")
