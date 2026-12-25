-- 7.23: a single note, with text and handwritten sheets: the sheet line, who owns
-- it, the note's notebook, the window, the Notes tab, the sheet that becomes a note and the
-- upload of images. Ink and text are not lost on any of the paths.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local HNotes, UI = require("repouso_handnote_notes"), require("repouso_handnote_ui")
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned", "notes_recent",
    "handnote_notes", "handnote_app", "handnote_fold", "handnote_bar" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end

local root = TESTDIR .. "/v7230nota"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas' '" .. root .. "/cofre/Pasta'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos, cofre = VN.localDir(plug), root .. "/maos", root .. "/cofre"
local sc = VN.scope(plug)
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close(); Nav.invalidate() end
local function get(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function has(p) return lfs.attributes(p, "mode") == "file" end
local function sheet(id, x)
    local p = HN.new(400, 500)
    HN.begin(p, 40, 40, 4); HN.extend(p, x or 200, 160); HN.extend(p, 60, 200); HN.finish(p)
    assert(HN.save(maos, id, p))
    return id
end
local function loose() return table.concat(HT.loose(plug), ",") end
local function emb(id) return "![[" .. id .. ".png]]" end
local A, B, C = "2026-05-01-080000", "2026-05-02-080000", "2026-05-02-080000-2"

T.suite("7.23: nota: a linha da folha")
T.eq(HT.lineId(emb(A)), A, "a linha só dela")
T.eq(HT.lineId("  " .. emb(C) .. " \r"), C, "com espaços, CRLF e -2")
T.eq(HT.lineId("![[Repouso/" .. A .. ".png|300]]"), A, "com a pasta e o tamanho que o Obsidian põe")
for _, l in ipairs({ "![[mapa.png]]", "![[2026-05-01.png]]", "veja " .. emb(A), "[[" .. A .. ".png]]", emb(A) .. emb(B),
    "![[" .. A .. "x.png]]", "![[" .. A .. ".jpg]]", "" }) do T.eq(HT.lineId(l), nil, "não é: " .. l) end
T.eq(table.concat(HT.ids("a\r\n" .. emb(B) .. "\r\n\r\n" .. emb(A) .. "\r\n" .. emb(B)), ","), B .. "," .. A, "na ordem, sem repetir")
local crlf = "um\r\n\r\n" .. emb(A) .. "\r\n\r\ndois\r\n![[mapa.png]]\r\n"
local txt, n = HT.without(crlf, { [A] = true })
T.ok(txt == "um\r\n\r\ndois\r\n![[mapa.png]]\r\n" and n == 1, "tirar a linha não mexe no resto, nem no CRLF")
T.eq((HT.without("um\n\n\n\ndois", { [A] = true })), "um\n\n\n\ndois", "sem a folha: igual")

T.suite("7.23: nota: de quem é a folha")
sheet(A); sheet(B); sheet(C)
T.eq(loose(), A .. "," .. B .. "," .. C, "sem notas, todas soltas")
put(dir .. "/Horta.md", "# Horta\n\nRegar.\n")
T.ok(HT.write(plug, sc, "Horta.md", { A }), "a folha entra na nota")
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n\n" .. emb(A) .. "\n", "no fim do texto, numa linha dela")
T.ok(HT.write(plug, sc, "Horta.md", { A }), "de novo")
T.eq(#HT.ids(get(dir .. "/Horta.md")), 1, "sem repetir")
T.eq(loose(), B .. "," .. C, "e sai das soltas")
local names = {}
for _, it in ipairs(HNotes.items(plug, os.time())) do names[#names + 1] = it.id end
T.ok(not table.concat(names, ","):find(A, 1, true) and #names == 2, "também na lista da aba Notas")
put(dir .. "/Horta.md", "# Horta\n\nRegar bem cedo.\n")
T.eq(#HT.loose(plug), 3, "a linha saiu (editada em outro lugar): a folha volta à lista")
put(dir .. "/Horta.md", "# Horta\r\n\r\n" .. emb(A) .. "\r\n")
Panels.showNote(plug, "Horta.md")
T.eq(loose(), B .. "," .. C, "voltou: a nota aberta aprende de novo")
os.rename(dir .. "/Horta.md", dir .. "/Canteiro.md"); Nav.invalidate()
T.eq(#HT.loose(plug), 3, "a nota mudou de nome: a folha aparece solta")
Panels.showNote(plug, "Canteiro.md")
T.eq(loose(), B .. "," .. C, "e volta para ela quando a nota é aberta")
put(dir .. "/Outra.md", "# Outra\n\n" .. emb(A) .. "\n")
HT.learn(plug, sc, "Outra.md")
VN.remove(dir, "Canteiro.md"); Panels.forgetNote(plug, "Canteiro.md")
T.ok(not (plug:getSetting(HT.KEY) or {})["local:Canteiro.md"], "excluída: sai do ajuste")
T.eq(loose(), B .. "," .. C, "a mesma folha em duas notas: continua na outra")
T.ok(has(HN.path(maos, A)), "e a tinta fica")
Panels.forgetNote(plug, "Outra.md")
T.eq(loose(), B .. "," .. C, "esquecer por engano uma nota que existe não solta a folha")
local wf = VN.writeFile
VN.writeFile = function() return nil, "cheio" end
T.ok(not HT.write(plug, sc, "Outra.md", { B }), "disco cheio: avisa")
VN.writeFile = wf
T.eq(loose(), B .. "," .. C, "e a folha segue solta")
plug:setSetting(HT.KEY, { ["vault:Some.md"] = { sig = "1:1", ids = { B } }, ["local:../x.md"] = { sig = "1:1", ids = { C } }, lixo = 3 })
T.eq(#HT.loose(plug), 3, "sem o cofre, ou com o ajuste estranho, nada se esconde")
plug:setSetting(HT.KEY, nil)

T.suite("7.23: nota: o caderno dela")
local shown, closed = {}, {}
local show0, close0, tick0 = UIManager.show, UIManager.close, UIManager.nextTick
local ticks = {}
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function(_, w) closed[#closed + 1] = w; if w.onCloseWidget then w:onCloseWidget() end end
UIManager.nextTick = function(_, f) ticks[#ticks + 1] = f end
local function run() while #ticks > 0 do table.remove(ticks, 1)() end end
local function top() return shown[#shown] end
local changed = 0
local nc = Panels.noteChanged
Panels.noteChanged = function(p) changed = changed + 1; return nc(p) end
local function draw(s, x)
    local p, cv = s.page, s.canvas
    HN.begin(p, 30, 30, 4); HN.extend(p, x or 180, 120); HN.finish(p)
    s.dirty = true
    return cv
end
put(dir .. "/Horta.md", "# Horta\n\nRegar.\n")
local note = { sc = sc, rel = "Horta.md" }
local backs = 0
local scr = UI.open(plug, { note = note, done = function() backs = backs + 1 end })
T.ok(#scr.ids == 0 and scr.index == nil, "sem folhas: uma nova")
T.eq(scr:pageName(), "Horta", "o nome da nota embaixo do número")
scr:onClose(); run()
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n", "fechada em branco: nada na nota")
T.ok(backs == 1 and changed == 0 and #HN.list(maos) == 3, "volta à nota, sem folha nova")
scr = UI.open(plug, { note = note })
draw(scr); scr:savePage(true)
local first = scr.id
T.eq(table.concat(HT.ids(get(dir .. "/Horta.md")), ","), first, "a primeira gravação (com o caderno aberto) já põe a linha")
T.ok(has(HN.path(maos, first)), "depois da tinta")
draw(scr, 90); scr:savePage(true)
T.eq(#HT.ids(get(dir .. "/Horta.md")), 1, "a segunda gravação não repete")
scr:press({ new = true })
T.ok(scr.id ~= first and not scr:taken()[scr.id] and scr:taken()[A], "nome novo entre todas as folhas")
draw(scr); scr:savePage()
scr:press({ duplicate = true })
T.eq(#HT.ids(get(dir .. "/Horta.md")), 3, "a nova e a cópia entram na nota")
T.eq(#scr.ids, 3, "e o caderno só tem as folhas dela")
local gone = scr.id
put(dir .. "/Outra.md", "# Outra\r\n\r\n" .. emb(gone) .. "\r\nfim\r\n"); HT.learn(plug, sc, "Outra.md")
scr:dropPage(); scr:openPage(nil)
T.ok(not has(HN.path(maos, gone)) and #HT.ids(get(dir .. "/Horta.md")) == 2, "apagada: a linha sai")
T.eq(get(dir .. "/Outra.md"), "# Outra\r\n\r\nfim\r\n", "de todas as notas, e o resto fica")
scr:onClose(); run()
T.eq(changed, 1, "mudou: o painel e a sincronização sabem")
T.eq(VN.view.rel, "Horta.md", "a aba Notas mostra a nota")
T.eq(loose(), A .. "," .. B .. "," .. C, "as folhas da nota não estão entre as soltas")
T.ok(get(dir .. "/Horta.md"):find("# Horta\n\nRegar.\n", 1, true) == 1, "o texto digitado é o mesmo")
local mine = HT.ids(get(dir .. "/Horta.md"))
scr = UI.open(plug)
T.eq(#scr.ids, 3, "o caderno solto: só as soltas")
scr:onClose(); run()
HNotes.open(plug, "hand:" .. mine[1]); scr = top()
T.ok(scr.note and scr.note.rel == "Horta.md" and scr.id == mine[1], "a mais nova (cartão, bloqueio) abre entre as da nota")
scr:press({ prev = true }); scr:onClose(); run()
HNotes.open(plug, "hand:" .. B)
T.ok(top().note == nil and top().id == B, "uma solta, entre as soltas")
top():onClose(); run()

-- the note was not written: the ink stays and the person knows
scr = UI.open(plug, { note = note })
scr:press({ new = true }); draw(scr)
local wr = HT.write
HT.write = function() return nil, "cheio" end
scr:savePage(true)
local lost = scr.id
T.ok(has(HN.path(maos, lost)) and loose():find(lost, 1, true), "a linha não entrou: a folha está na lista das soltas")
local before = #shown
scr:onClose(); run()
T.ok(#shown == before + 1 and top().text:find("Nota à mão", 1, true), "com um aviso ao sair")
HT.write = wr
scr = UI.open(plug, { note = note }); scr:press({ new = true }); draw(scr)
HT.write = function() return nil, "cheio" end
scr:savePage(true); HT.write = wr
scr:onClose(); run()
T.eq(#HT.ids(get(dir .. "/Horta.md")), 3, "a segunda tentativa, ao fechar, põe a linha")

T.suite("7.23: nota: a janela")
local function acts(p) local o = {}; for _, b in ipairs(p.buttons) do o[#o + 1] = b.text end return table.concat(o, " · ") end
local function button(p, t) for _, b in ipairs(Popup.allActions(p.buttons)) do if b.text == t then return b end end end
local function walk(w, f, d)
    if type(w) ~= "table" or (d or 0) > 14 then return end
    f(w)
    for _, x in ipairs(w) do walk(x, f, (d or 0) + 1) end
end
local function pics(p)
    local o = {}
    walk(p.pages or p, function(w)
        local i = w.tap_callback and w[1]
        if i and i.image then o[#o + 1] = { img = i, tap = w.tap_callback, exact = w.exact_tap } end
    end)
    return o
end
local np = Panels.showNote(plug, "Horta.md")
T.eq(acts(np), "Anotar · Nota à mão · Editar · Mais…", "sem Voltar")
T.ok(button(np, "Ligações") and button(np, "Títulos") and button(np, "Excluir…"), "Ligações em Mais…")
np = Panels.showNote(plug, "Horta.md", { back = function() end })
T.eq(acts(np), "‹ Voltar · Anotar · Nota à mão · Mais…", "com Voltar")
T.ok(button(np, "Editar") and button(np, "Ligações"), "Editar e Ligações em Mais…")
local ps = pics(np)
T.eq(#ps, 3, "os três desenhos")
local w, h = Popup.contentWidth(true), Popup.fixedBodyHeight(0, true)
for _, p in ipairs(ps) do
    T.ok(p.img.width <= w and p.img.height <= h and p.img.image_disposable == false and p.exact, "cabe na página da janela")
end
local ids = HT.ids(get(dir .. "/Horta.md"))
ps[2].tap()
T.ok(closed[#closed] == np and top().note and top().id == ids[2], "o toque abre essa folha")
draw(top(), 60); top():onClose(); run()
T.ok(top().title == "Horta" and acts(top()):find("Voltar", 1, true), "ao fechar, a nota de novo, com o Voltar")
button(top(), "Nota à mão").callback()
T.eq(top().id, ids[3], "o botão abre a última folha")
top():press({ new = true }); draw(top()); top():onClose(); run()
T.eq(#pics(top()), 4, "a folha nova já aparece")
T.eq(top().page, #top().pages, "na última página")
os.remove(HN.path(maos, ids[1])); HT.release()
np = Panels.showNote(plug, "Horta.md")
T.eq(#pics(np), 3, "sem a tinta neste Kindle: o nome no lugar")
local tapped
walk(np.pages, function(x) if x.tap_callback and x[1] and x[1].text == "› Nota à mão" then tapped = x end end)
T.ok(tapped and tapped:getSize().h >= 48, "numa linha com altura de toque")
local n_shown = #shown
tapped.tap_callback()
T.ok(top() == np or not top().note, "o toque só avisa: nenhum caderno em branco")
T.ok(#shown <= n_shown + 1 and #HT.ids(get(dir .. "/Horta.md")) == 4, "e a linha fica")
put(dir .. "/Anexo.md", "# Anexo\n\n![[mapa.png]]\n")
np = Panels.showNote(plug, "Anexo.md")
T.eq(#pics(np), 0, "outra imagem: como antes")
local many = { "# Muitas" }
for i = 1, 15 do many[#many + 1] = emb(sheet(string.format("2026-04-%02d-080000", i))) end
put(dir .. "/Muitas.md", table.concat(many, "\n") .. "\n")
np = Panels.showNote(plug, "Muitas.md")
T.eq(#pics(np), HT.MAX_SHOWN, "muitas folhas: desenhos até o limite")
T.ok(HT.cached() <= HT.MAX_CACHE, "e poucas na memória")
plug.standby_screen = nil
local M = require("repouso_markdown")
local bl = M.blocks("um\n" .. emb(A) .. "\ndois\n```\n" .. emb(B) .. "\n```")
T.eq(bl[1].kind .. bl[2].kind .. bl[3].kind .. bl[4].kind, "phandpcode", "o desenho separa os parágrafos; num bloco de código, é código")

T.suite("7.23: nota: excluir")
local cb
Panels.noteDelete(plug, "Horta.md")
cb = top()
T.ok(cb.text:find("As páginas à mão dela continuam", 1, true), "avisa que as folhas ficam")
Panels.noteDelete(plug, "Anexo.md")
T.ok(not top().text:find("folhas à mão", 1, true), "sem folhas, sem o aviso")
cb.ok_callback(); S.runScheduled(); run()
T.ok(not has(dir .. "/Horta.md") and loose():find(ids[2], 1, true) and has(HN.path(maos, ids[2])), "excluída: as folhas voltam à lista")

T.suite("7.23: nota: aba Notas")
local V = require("repouso_view")
put(dir .. "/Horta.md", "# Horta\n\nRegar.\n\n" .. emb(B) .. "\n"); HT.learn(plug, sc, "Horta.md")
VN.setView("Horta.md")
local data = VN.pageData(plug, os.time())
local hb = data.note.blocks[3]
T.ok(hb and hb.hand == B and hb.text == "Nota à mão" and (hb.stamp or 0) > 0 and data.note.plugin == plug, "o bloco da folha")
local rf = { size = 20, orig_size = 20 }
local function view(nt, wd, hg)
    local vp = V.noteViewport(nt, wd, hg, { rf = rf, hf = rf, sf = rf, af = rf }, true)
    local o = {}
    walk(vp, function(x) if x.image then o[#o + 1] = x end end)
    return o, vp
end
local got = view(data.note, 540, 500)
T.ok(#got == 1 and got[1].width <= 540 and got[1].height <= 440, "o desenho na área de leitura")
T.eq(#view({ rel = "x", mtime = "1", blocks = { { text = "Nota à mão", hand = B } } }, 540, 500), 0, "sem os dados prontos: só o texto")
local Safe = require("repouso_safe")
HT.release(); Safe.locking = true
local loads, load0 = 0, HN.load
HN.load = function(...) loads = loads + 1; return load0(...) end
T.ok(HT.widget(plug, B, 300, 300) == nil and loads == 0, "bloqueando: nada é lido")
Safe.locking = false; HN.load = load0
Dashboard.low_memory = true
T.ok(HT.picture(plug, B, 300, 300) and HT.cached() == 0, "pouca memória: desenha sem guardar")
Dashboard.low_memory = nil
local w1 = HT.widget(plug, B, 300, 300, true)
T.ok(w1.invert == true and w1.original_in_nightmode == false, "no escuro, tinta clara")

do -- "Todas ›": local notes that do not fit in the tab
    for i = 1, 8 do put(dir .. "/Lote " .. i .. ".md", "# Lote " .. i .. "\n") end
    local tops, s0 = {}, UIManager.show
    UIManager.show = function(_, w) tops[#tops + 1] = w end
    plug:runAction({ vault_browse = "local" })
    local pop = tops[#tops]
    local rows, low = {}, 999
    local function walk(w)
        if type(w) ~= "table" then return end
        if w.tap_callback then rows[#rows + 1] = w; low = math.min(low, w:getSize().h) end
        for _, k in ipairs(w) do walk(k) end
        if w.widget then walk(w.widget) end
    end
    walk(pop and pop.pages)
    T.ok(#rows >= 8, "Todas › lista as notas locais (" .. #rows .. ")")
    T.ok(low >= require("repouso_style").px(48), "linhas de 48 px ou mais (" .. low .. ")")
    rows[1].tap_callback()
    T.ok(#tops > 1 and tops[#tops] ~= pop, "o toque abre a nota")
    UIManager.show = s0
    for i = 1, 8 do os.remove(dir .. "/Lote " .. i .. ".md") end
    Nav.invalidate()
end

T.suite("7.23: nota: a folha solta vira nota")
local Tools = require("repouso_handnote_tools")
local function file(st) local o = {}; for _, it in ipairs(Tools.panelItems("file", st, function(s) return s end)) do o[it.label or ""] = it.action end return o end
T.ok(not file({})["Nova página"] and not file({})["Escrever com o teclado"], "a página nova é só no +")
T.ok(file({ can_type = true })["Escrever com o teclado"], "e o teclado, no lugar dela")
scr = UI.open(plug)
scr:openPage(nil)
T.ok(not scr:state().can_type, "folha em branco: não aparece")
draw(scr); scr:savePage(true)
T.ok(scr:state().can_type, "com tinta, sim")
scr.stand = {}; T.ok(not scr:state().can_type, "no relógio de mesa, não"); scr.stand = nil
local typed = scr.id
local app0, app = Panels.noteAppend, nil
Panels.noteAppend = function(_, rel, back) app = { rel = rel, back = back } end
scr:press({ type_note = true })
T.eq(app, nil, "o teclado espera o caderno fechar")
run()
T.ok(app and get(dir .. "/" .. app.rel):find(emb(typed), 1, true), "a nota nova tem a folha")
T.ok(closed[#closed] == scr and VN.view.rel == app.rel, "o caderno fechou e a aba Notas mostra a nota")
T.ok(not (loose() .. ","):find(typed .. ",", 1, true), "a folha sai das soltas")
app.back(); T.ok(top().title:find("Anotação", 1, true) and #pics(top()) == 1, "depois do teclado, a nota com o desenho")
VN.append(dir, app.rel, "texto digitado"); T.ok(get(dir .. "/" .. app.rel):find("\n\ntexto digitado\n\n!%[%[[^\n]+%]%]\n$"), "o texto entra acima da folha (7.26)")
scr = UI.open(plug, { note = note }); T.ok(scr:state().can_type, "numa folha de nota, o texto dela (7.26)"); scr:onClose(); run()
local cr0 = VN.create
VN.create = function() return nil, "cheio" end
scr = UI.open(plug); draw(scr); app = nil; local nclosed = #closed
scr:press({ type_note = true }); run()
T.ok(app == nil and #closed == nclosed and has(HN.path(maos, scr.id)), "não deu para criar: o caderno continua aberto")
VN.create = cr0; scr:onClose(); run()
Panels.noteAppend = app0

T.suite("7.23: nota: as imagens no Obsidian")
plug:setSetting("obsidian_vault", cofre); plug:setSetting("notes_space", nil)
local vsc = VN.scope(plug)
put(cofre .. "/Pasta/Viagem.md", "# Viagem\n"); put(cofre .. "/Kindle.md", "# Kindle\n")
T.ok(HT.write(plug, vsc, "Pasta/Viagem.md", { A }) and HT.write(plug, vsc, "Kindle.md", { C }), "folhas nas notas do cofre")
local png0 = UI.exportPNG
UI.exportPNG = function(_, p) put(p, "PNG" .. p:sub(-8)); return true end
local list = HT.images(plug)
T.ok(#list == 2 and list[1].id == A and list[2].id == C, "só as das notas do cofre, com a imagem que faltava")
T.eq(#HT.images(plug, "Kindle.md"), 1, "uma nota só: a dela")
UI.exportPNG = png0
local log, fail = {}, nil
local http = { request = function(url, o)
    log[#log + 1] = { url = url, m = o.method, body = o.body, ct = o.headers and o.headers["Content-Type"] }
    if fail and o.method == "PUT" then return nil, "HTTP 507", 507 end
    return "", nil, 201, {}
end }
local Vault = require("repouso_vault")
local function send(c)
    log = {}
    local r = { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {}, partial = c and c.partial }
    local src = { address = "https://dav.test/dav", folder = "/Obsidian", dir = cofre, images = HT.images(plug),
        images_record = root .. "/obsidian-imagens.lua", deadline = c and c.deadline }
    return Vault.sendImages(src, r, http)
end
fail = true
local r = send()
T.ok(#r.errors == 2 and r.up == 0, "o servidor recusou: os erros aparecem")
fail = nil
r = send({ partial = true }); T.eq(#log, 0, "sincronização pela metade: as imagens esperam")
r = send({ deadline = os.time() - 5 }); T.ok(#log == 0 and r.partial, "sem tempo: ficam para a próxima")
r = send()
T.eq(log[1].m .. " " .. log[1].url, "MKCOL https://dav.test/dav/Obsidian/Repouso/", "a pasta")
T.eq(log[2].m .. " " .. log[2].url, "PUT https://dav.test/dav/Obsidian/Repouso/" .. A .. ".png", "e a imagem")
T.ok(log[2].ct == "image/png" and log[2].body == get(HN.path(maos, A, ".png")) and r.up == 2, "como PNG")
send(); T.eq(#log, 0, "sem mudança, nada sobe de novo")
put(HN.path(maos, C, ".png"), "PNG outra imagem"); send()
T.ok(#log == 2 and log[2].url:find(C, 1, true), "só a que mudou")
HT.drop(plug, C); HN.delete(maos, C); send()
-- via "Sincronizar": after the notes, with the chosen server
local sync0, src0, ref0, Http = Vault.sync, plug.vaultSource, plug.vaultCloudRef, require("repouso_http")
local req0, bg = Http.request, plug:getSetting("bg_downloads")
Vault.sync = function() log = {}; return { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {} } end
plug.vaultSource = function() return { address = "https://outro.test/dav", folder = "/", dir = cofre } end
plug.vaultCloudRef = function() return { name = "x", address = "https://outro.test/dav" } end
Http.request = http.request
UIManager.nextTick = tick0
plug:setSetting("bg_downloads", false)
plug:download(false, "vault", false)
for _ = 1, 20 do S.runScheduled() end
T.ok(#log == 2 and log[2].url == "https://outro.test/dav/Repouso/" .. A .. ".png", "a sincronização leva as imagens")
T.ok(tostring(plug:getSetting("vault_text")):find("1 enviada", 1, true), "e conta: " .. tostring(plug:getSetting("vault_text")))
Vault.sync, plug.vaultSource, plug.vaultCloudRef, Http.request = sync0, src0, ref0, req0
plug:setSetting("bg_downloads", bg); plug:setSetting("vault_text", nil); plug:setSetting("vault_last", nil)
local del = 0
for _, l in ipairs(log) do if l.m == "DELETE" then del = del + 1 end end
T.eq(del, 0, "nada é apagado no servidor")
T.eq(Vault.wanted("Repouso/" .. A .. ".png"), false, "e a imagem não desce")

UIManager.show, UIManager.close, UIManager.nextTick = show0, close0, tick0
Panels.noteChanged, VN.view, VN._local_made = nc, {}, nil
HT.release()
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
Nav.invalidate(); require("repouso_plugins").invalidate()
