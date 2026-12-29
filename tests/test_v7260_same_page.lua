-- 7.26: one note, one page: keyboard text and ink together; text grows above the
-- ink; nothing is lost.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local Draft = require("repouso_notedraft")
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_off", "obsidian_note", "notes_space", "notes_pinned", "notes_recent",
    "handnote_notes" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7260"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas' '" .. root .. "/cofre'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos = VN.localDir(plug), root .. "/maos"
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
put(dir .. "/Horta.md", "# Horta\n\nRegar.\n\n" .. emb(A) .. "\n")
T.ok(VN.append(dir, "Horta.md", "Adubar."), "Anotar")
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n\nAdubar.\n\n" .. emb(A) .. "\n", "entra acima da folha")
T.ok(VN.append(dir, "Horta.md", emb(B)), "a segunda folha")
T.eq(get(dir .. "/Horta.md"), "# Horta\n\nRegar.\n\nAdubar.\n\n" .. emb(A) .. "\n\n" .. emb(B) .. "\n",
    "vai para o fim, depois da primeira")
put(dir .. "/Meio.md", "a\n\n" .. emb(A) .. "\n\nb\n")
VN.append(dir, "Meio.md", "c")
T.eq(get(dir .. "/Meio.md"), "a\n\n" .. emb(A) .. "\n\nb\n\nc\n", "nota antiga com texto depois da folha: a ordem fica")

T.suite("7.26: mesma página: a janela e o teclado")
local shown, closed, ticks = {}, {}, {}
local show0, close0, tick0 = UIManager.show, UIManager.close, UIManager.nextTick
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function(_, w) closed[#closed + 1] = w; if w.onCloseWidget then w:onCloseWidget() end end
UIManager.nextTick = function(_, f) ticks[#ticks + 1] = f end
local function run() while #ticks > 0 do table.remove(ticks, 1)() end end
local function note() for i = #shown, 1, -1 do if shown[i].pages then return shown[i] end end end
local function count(rel, d) return #HT.ids(get((d or dir) .. "/" .. rel)) end
os.execute("rm -f '" .. dir .. "'/*.md")
local id = A
local pg = HN.new(500, 500); HN.begin(pg, 30, 30, 3); HN.extend(pg, 90, 120); HN.finish(pg); HN.save(maos, id, pg)
put(dir .. "/Feira.md", "# Feira\n\npão\n\n" .. emb(id) .. "\n")
local dl = Panels.noteEdit(plug, "Feira.md", function() Panels.showNote(plug, "Feira.md") end)
T.eq(dl:getInputText(), "# Feira\n\npão\n", "a caixa: só o texto, sem a linha da folha")
local function save(d) for _, r in ipairs(d.buttons) do for _, b in ipairs(r) do if b.text == "Salvar" then b.callback() end end end end
dl.getInputText = function() return "# Feira\n\npão e queijo\n" end
save(dl); run()
T.eq(get(dir .. "/Feira.md"), "# Feira\n\npão e queijo\n\n" .. emb(id) .. "\n", "salva: o texto novo e a mesma folha")
T.ok(note().title == "Feira", "e volta à nota")
T.ok(#HT.sheets(plug, VN.scope(plug), "Feira.md") == 1, "com o desenho dela")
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
T.ok(require("repouso_noterename").run(plug, VN.scope(plug), "Feira.md", "Feira de sábado"), "Renomear")
Nav.invalidate()
T.eq(HT.sheets(plug, VN.scope(plug), "Feira de sábado.md")[1], id, "depois de Renomear, a mesma folha")

UIManager.show, UIManager.close, UIManager.nextTick = show0, close0, tick0
VN.view, VN._local_made = {}, nil
HT.release()
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
Nav.invalidate(); require("repouso_plugins").invalidate()
