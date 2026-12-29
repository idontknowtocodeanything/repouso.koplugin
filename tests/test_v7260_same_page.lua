-- 7.26: one note, one page: keyboard text and ink together. "À mão"
-- never creates a second sheet; text grows above the ink; nothing is lost.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local UI, Draft = require("repouso_handnote_ui"), require("repouso_notedraft")
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned", "notes_recent",
    "handnote_notes", "handnote_app", "handnote_fold", "handnote_bar" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7260"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas' '" .. root .. "/cofre'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos, cofre = VN.localDir(plug), root .. "/maos", root .. "/cofre"
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close(); Nav.invalidate() end
local function get(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function emb(id) return "![[" .. id .. ".png]]" end
local A, B = "2026-05-01-080000", "2026-05-02-080000"

T.suite("7.26: mesma página: o texto e as folhas")
local cases = { "", "só texto\n", emb(A), "a\n\n" .. emb(A) .. "\n\n" .. emb(B) .. "\n", "a\n" .. emb(A) .. "\nb\n",
    "a\r\n\r\n" .. emb(A) .. "\r\n", "a\n\n![[mapa.png]]\n" }
for _, s in ipairs(cases) do local h, t = HT.split(s); T.eq(h .. t, s, "os dois juntos: o texto de antes") end
T.eq((HT.split(cases[4])), "a\n\n", "as duas folhas do fim saem")
T.eq((HT.split(cases[5])), cases[5], "com texto depois da folha, nada sai")
T.eq((HT.split(cases[7])), cases[7], "outra imagem é texto")
T.eq(HT.join("novo\n", emb(A) .. "\n"), "novo\n\n" .. emb(A) .. "\n", "de novo juntos")
T.eq(HT.join("", emb(A) .. "\n"), emb(A) .. "\n", "sem texto, só a folha")
T.eq(HT.join("x\n" .. emb(A) .. "\n", emb(A) .. "\n"), "x\n" .. emb(A) .. "\n", "a folha que o texto já tem não se repete")
local ab, be = HT.around("a\n" .. emb(A) .. "\nb\n" .. emb(B) .. "\nc", A)
T.ok(ab == "a" and be == "b", "a folha do meio: o texto de cima e o de baixo, até a vizinha")
ab, be = HT.around("a\n" .. emb(A) .. "\nb", B)
T.ok(ab == "b" and be == "", "a folha nova vai para o fim")

put(dir .. "/Horta.md", "# Horta\n\nRegar.\n\n" .. emb(A) .. "\n")
T.ok(VN.append(dir, "Horta.md", "Adubar."), "Anotar")
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n\nAdubar.\n\n" .. emb(A) .. "\n", "entra acima da folha")
T.ok(VN.append(dir, "Horta.md", emb(B)), "a segunda folha")
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n\nAdubar.\n\n" .. emb(A) .. "\n\n" .. emb(B) .. "\n",
    "vai para o fim, depois da primeira")
put(dir .. "/Meio.md", "a\n\n" .. emb(A) .. "\n\nb\n")
VN.append(dir, "Meio.md", "c")
T.eq(get(dir .. "/Meio.md"), "a\n\n" .. emb(A) .. "\n\nb\n\nc\n", "nota antiga com texto depois da folha: a ordem fica")

T.suite("7.26: mesma página: À mão")
local shown, closed, ticks = {}, {}, {}
local show0, close0, tick0 = UIManager.show, UIManager.close, UIManager.nextTick
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function(_, w) closed[#closed + 1] = w; if w.onCloseWidget then w:onCloseWidget() end end
UIManager.nextTick = function(_, f) ticks[#ticks + 1] = f end
local function run() while #ticks > 0 do table.remove(ticks, 1)() end end
local function top() return shown[#shown] end
local function note() for i = #shown, 1, -1 do if shown[i].pages then return shown[i] end end end
local function button(p, t) for _, b in ipairs(Popup.allActions(p.buttons)) do if b.text == t then return b end end end
local function tap(s, x, y) s:onTapNote(nil, { ges = "tap", pos = { x = x, y = y } }) end
local function draw(s, y)
    local cv = s.canvas
    s:startStroke({ x = cv.x + 30, y = cv.y + 30 }); s:moveTo({ x = cv.x + 160, y = cv.y + (y or 90) }); s:endStroke()
end
local function count(rel, d) return #HT.ids(get((d or dir) .. "/" .. rel)) end
local function hand(rel) Panels.showNote(plug, rel); button(note(), "Nota à mão").callback(); return top() end
os.execute("rm -f '" .. dir .. "'/*.md")
put(dir .. "/Feira.md", "# Feira\n\n- [ ] pão\n- [ ] frutas\n")

local s = hand("Feira.md")
T.ok(s.text and s.text.top > 0, "a folha mostra o texto digitado")
T.ok(s.canvas.y == s.L.canvas.y + s.text.top and s.canvas.h == s.L.canvas.h - s.text.top, "e a caneta fica com o resto")
T.ok(not s:rawCanOwn(s.canvas.x + 50, s.canvas.y - 5), "a caneta não escreve no texto")
s:onClose(); run()
T.ok(count("Feira.md") == 0 and #HN.list(maos) == 0, "fechada em branco: nenhuma folha")
s = hand("Feira.md"); draw(s); s:onClose(); run()
T.eq(count("Feira.md"), 1, "a 1ª vez: uma folha")
T.ok(note().title == "Feira", "e volta à nota")
for i = 1, 3 do
    s = hand("Feira.md")
    T.ok(s.index == 1 and #s.page.strokes == i, "de novo: a mesma folha, com a tinta (" .. i .. ")")
    draw(s, 90 + i * 10); s:onClose(); run()
end
T.ok(count("Feira.md") == 1 and #HN.list(maos) == 1, "e nenhuma folha a mais")
local id = HT.ids(get(dir .. "/Feira.md"))[1]

T.suite("7.26: mesma página: o texto muda, a tinta fica")
local function ink(k) local p = HN.load(maos, k or id); return table.concat(p.strokes[1], ",") end
local before = ink()
VN.append(dir, "Feira.md", "Levar a sacola grande.")
s = hand("Feira.md")
local t1 = s.text.top
draw(s, 60); s:onClose(); run()
T.eq(ink(), before, "o texto cresceu: os traços no mesmo lugar da folha")
put(dir .. "/Feira.md", "# Feira\n\n" .. emb(id) .. "\n")
s = hand("Feira.md")
T.ok(s.text.top == 0 and s.canvas.h == s.L.canvas.h and t1 > 0, "sem texto (só o título): a folha inteira")
s:onClose(); run()
local long = {}
for i = 1, 60 do long[i] = "Linha " .. i .. " da nota comprida, com o que faltou comprar na feira.\n" end
put(dir .. "/Feira.md", "# Feira\n\n" .. table.concat(long, "\n") .. "\n" .. emb(id) .. "\n")
s = hand("Feira.md")
T.ok(s.text.top > 0 and s.text.top <= s.L.canvas.h * 0.45, "texto comprido: só o fim, em menos da metade da folha")
T.eq(ink(), before, "e a tinta igual")
-- ink almost at the sheet bottom: the text shrinks so as not to take its place
s.page = HN.new(s.canvas.w, s.L.canvas.h); s.dirty = true
HN.begin(s.page, 20, 20, 3); HN.extend(s.page, 60, s.L.canvas.h - 4); HN.finish(s.page)
s:savePage(true); s:onClose(); run()
local full = ink()
s = hand("Feira.md")
T.ok(s.text.top == 0 and not s.page.scale, "a folha antiga, escrita até o pé: abre como sempre, sem reduzir")
draw(s); s:onClose(); run()
T.eq(ink(), full, "e a tinta dela não muda")
put(dir .. "/Velha.md", "# Velha\n\nantes\n\n" .. emb(B) .. "\n\ndepois\n")
local p = HN.new(500, 500); HN.begin(p, 30, 30, 3); HN.extend(p, 90, 120); HN.finish(p); HN.save(maos, B, p)
s = hand("Velha.md")
T.ok(s.id == B and s.text.above and s.text.below, "nota antiga com texto depois do desenho: ele aparece embaixo")
T.eq(s.canvas.h, s.L.canvas.h - s.text.top - s.text.below:getHeight(), "a folha entre os dois")
s:onClose(); run()

-- a sheet larger than the screen (written in portrait, opened in landscape): scaled only on screen
put(dir .. "/Alta.md", "# Alta\n\ntexto\n\n" .. emb(A) .. "\n")
p = HN.new(400, 3000); HN.begin(p, 30, 40, 3); HN.extend(p, 120, 2900); HN.finish(p); HN.save(maos, A, p)
local tall = ink(A)
s = hand("Alta.md")
T.ok(s.text.top > 0 and s.page.scale < 1, "a tinta não cabe: o texto aparece e ela é reduzida")
draw(s, 60); s:onClose(); run()
local a1, a2 = {}, {}
for n in tall:gmatch("[^,]+") do a1[#a1 + 1] = tonumber(n) end
for n in ink(A):gmatch("[^,]+") do a2[#a2 + 1] = tonumber(n) end
local off = #a1 == #a2 and 0 or 99
for i = 1, #a1 do off = math.max(off, math.abs(a1[i] - (a2[i] or 0))) end
T.ok(off <= 4 and #HN.load(maos, A).strokes == 2, "gravada, volta ao tamanho dela (diferença: " .. off .. ")")
os.remove(dir .. "/Alta.md")

T.suite("7.26: mesma página: da folha ao teclado")
os.remove(dir .. "/Velha.md"); os.execute("rm -f '" .. maos .. "'/*")
put(dir .. "/Feira.md", "# Feira\n\npão\n"); plug:setSetting(HT.KEY, nil)
s = hand("Feira.md"); draw(s)
tap(s, s.canvas.x + 40, s.canvas.y - 10); run()
id = HT.ids(get(dir .. "/Feira.md"))[1]
T.ok(closed[#closed] == s and id, "o toque no texto grava a tinta e fecha a folha")
local dl = top()
T.eq(dl:getInputText(), "# Feira\n\npão\n", "a caixa: só o texto, sem a linha da folha")
local function save(d) for _, r in ipairs(d.buttons) do for _, b in ipairs(r) do if b.text == "Salvar" then b.callback() end end end end
dl.getInputText = function() return "# Feira\n\npão e queijo\n" end
save(dl)
T.eq(get(dir .. "/Feira.md"), "# Feira\n\npão e queijo\n\n" .. emb(id) .. "\n", "salva: o texto novo e a mesma folha")
T.ok(note().title == "Feira", "e volta à nota")
s = hand("Feira.md")
T.ok(s.id == id and s.index == 1 and #s.page.strokes == 1, "e À mão abre a mesma folha")
s:onClose(); run()
-- an earlier draft, still with the sheet line
Draft.save(Draft.key("edit", "Feira.md"), get(dir .. "/Feira.md"):gsub("queijo", "mel"), Draft.mark(get(dir .. "/Feira.md")))
local d2 = Panels.noteEdit(plug, "Feira.md")
T.ok(d2:getInputText():find("mel", 1, true), "um rascunho de antes, com a linha da folha, volta")
save(d2)
T.ok(count("Feira.md") == 1 and get(dir .. "/Feira.md"):find("mel", 1, true), "e não repete a folha")
-- the note changed while the box was open: both stay, each with its sheet
d2 = Panels.noteEdit(plug, "Feira.md")
put(dir .. "/Feira.md", "# Feira\n\nde outro lugar\n\n" .. emb(id) .. "\n")
d2.getInputText = function() return "# Feira\n\nmeu texto\n" end
save(d2); Nav.invalidate()
local copies = 0
for f in lfs.dir(dir) do
    local c = f:match("%.md$") and get(dir .. "/" .. f)
    if c and c:find("meu texto", 1, true) then copies = copies + 1; T.ok(c:find(emb(id), 1, true), "a cópia leva a folha") end
end
T.ok(copies == 1 and get(dir .. "/Feira.md"):find("de outro lugar", 1, true), "conflito: nada se perde")

T.suite("7.26: mesma página: de onde se abre")
local DV = require("repouso_view")
local function action(d)
    local got
    local r0 = DV.actionRow
    DV.actionRow = function(a, w) for _, x in ipairs(a) do if x[1] == "Nota à mão" then got = x[2] end end return r0(a, w) end
    DV._buildNotesPage({ notes = d, mode = "standby", now = os.time() }, 560, 700)
    DV.actionRow = r0
    return got
end
VN.setView("Feira.md")
T.ok(action(VN.pageData(plug, os.time())).note_draw, "7.26.1: aba Notas: À mão é um desenho novo, não a folha da nota mostrada")
T.ok(action({ configured = true, space = "local", mode = "folder", list = {} }).note_draw, "sem nota nenhuma, o caderno")
T.ok(action({ configured = true, space = "local", mode = "folder", list = {}, note = { rel = "hand:" .. id, hand = "repouso", name = "x", plugin = plug } }).note_draw,
    "com um desenho solto escolhido, o caderno")
local before_n = #HN.list(maos)
plug:runAction({ note_hand = "Feira.md" }); s = top()
T.ok(s.note and s.note.rel == "Feira.md" and s.index == 1, "da aba Notas: a folha da nota escolhida")
draw(s); s:onClose(); run()
T.eq(#HN.list(maos), before_n, "sem folha nova")
plug.inkAway = function() return { onInkAwayOpen = function() error("não era para abrir") end } end
plug:runAction({ note_hand = "Feira.md" })
T.ok(top().note, "com o Ink Away ligado, também: ele não mostra o texto da nota")
top():onClose(); run(); plug.inkAway = nil
T.ok(require("repouso_noterename").run(plug, VN.scope(plug), "Feira.md", "Feira de sábado"), "Renomear")
Nav.invalidate()
s = hand("Feira de sábado.md")
T.ok(s.id == id, "depois de Renomear, a mesma folha")
s:press({ new = true })
T.ok(s.index == nil and s.text.top == 0, "o + : a segunda folha, inteira (o texto está na primeira)")
draw(s); s:onClose(); run()
T.eq(count("Feira de sábado.md"), 2, "só porque foi pedida")
s = UI.open(plug, { note = { sc = { dir = cofre }, rel = "x.md" } })
T.ok(not s:state().can_type, "folha de uma nota de outro lugar: sem teclado")
s:onClose(); run()
plug:setSetting("obsidian_vault", cofre); plug:setSetting("notes_space", "vault")
put(cofre .. "/2026-12-24.md", "---\ncriada: 24/12/2026\n---\n\n# 2026-12-24\n\nReunião às 9h.\n")
s = hand("2026-12-24.md")
T.ok(s.text.top > 0, "a nota do dia, no cofre: o texto sem as propriedades")
draw(s); s:onClose(); run()
s = hand("2026-12-24.md"); s:onClose(); run()
T.eq(count("2026-12-24.md", cofre), 1, "uma folha só")
T.ok(get(cofre .. "/2026-12-24.md"):find("---\ncriada: 24/12/2026\n---\n\n# 2026-12-24\n\nReunião às 9h.\n\n![[", 1, true) == 1, "e legível no Obsidian")

T.suite("7.26: mesma página: memória e erros")
s = hand("2026-12-24.md")
local img, freed = s.text.above, 0
local f0 = img.free
img.free = function(x) freed = freed + 1; return f0 and f0(x) end
s:onClose(); run()
T.ok(freed == 1 and s.text == nil, "a imagem do texto sai com a folha")
local mi = Panels.markdownItems
Panels.markdownItems = function() error("quebrou") end
s = UI.open(plug, { note = { sc = VN.scope(plug), rel = "2026-12-24.md" } })
T.ok(s.canvas.h == s.L.canvas.h and #s.page.strokes == 1, "o texto não deu para desenhar: a folha abre assim mesmo")
Panels.markdownItems = mi
s:onClose(); run()

UIManager.show, UIManager.close, UIManager.nextTick = show0, close0, tick0
VN.view, VN._local_made = {}, nil
HT.release()
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
Nav.invalidate(); require("repouso_plugins").invalidate()
