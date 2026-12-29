-- 7.3: index of the vault links (stored and updated little by little) and
-- the tags.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Nav = require("repouso_vaultnav")
local Index = require("repouso_vaultindex")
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
    for _, b in ipairs(Popup.allActions(pop.buttons)) do if b.text == label then return b end end
end
local function lastShown() return S.shown[#S.shown] end
local NOW = os.time{ year = 2026, month = 12, day = 16, hour = 10, min = 0 }

-- a made-up vault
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
-- without the index file (reset): only to compare with the old resolution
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
-- back to the vault
Index.reset()
Index.load(ipath)
T.ok(Index.fresh(dir, files), "lido do arquivo: em dia")
T.eq(table.concat(Index.backlinks("Rio.md"), ","), "Lugares/Praia.md,Mapa.md,Outra/Nota.md", "quem aponta para Rio (lido do arquivo)")
T.eq(table.concat(Index.backlinks("Lugares/Montanha.md"), ","), "Mapa.md", "![[Montanha]] conta como ligação")
T.eq(#Index.backlinks("Solta.md"), 0, "ninguém aponta")
-- Nav uses the up-to-date index (without reading notes)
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
-- a note changed
writeAll(dir .. "/Rio.md", readAll(dir .. "/Rio.md") .. "\nE a [[Ilha]].\n")
touch(dir .. "/Rio.md", NOW - 10)
Nav.invalidate()
files = Nav.index(dir, NOW)
T.ok(not Index.fresh(dir, files), "mudou: atrasado")
res = Index.update(dir, files)
T.ok(res.done and res.read == 1, "relê só a que mudou")
T.eq(Index.writes, 1, "e grava")
T.ok(has(Index.backlinks("Ilha.md"), "Rio.md"), "a ligação nova já aparece")
-- one left, another arrived (and resolves the missing one)
os.remove(dir .. "/Solta.md")
note("Fantasma.md", "# Fantasma\n", 5)
Nav.invalidate()
files = Nav.index(dir, NOW)
Index.update(dir, files)
T.eq(Index.note("Solta.md"), nil, "a excluída sai")
T.ok(has(Index.note("Mapa.md").out, "Fantasma.md"), "[[Fantasma]] agora resolve")
T.eq(Index.writes, 2, "gravou de novo")
-- a damaged file does not break
writeAll(root .. "/ruim.lua", "return {{{")
Index.reset()
T.eq(Index.load(root .. "/ruim.lua"), false, "arquivo estragado: começa do zero")
Index.reset()
Index.load(ipath)
T.ok(Index.fresh(dir, files), "o bom continua valendo")
-- stop midway (lock)
Index.reset()
res = Index.update(dir, files, { stop = function() return true end })
T.ok(res.read == 0 and not res.done, "parou: nada lido")
Index.reset()
Index.load(ipath)

-- the Popup passes the tap position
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
T.ok(Index.fresh(dir, Nav.index(dir)), "o índice ficou em dia (cofre pequeno: na hora)")
-- with the index up to date, the ones pointing show right away
local lt2 = textsOf(lastShown().pages)
T.ok(lt2:find("Procurar as notas", 1, true) == nil and lt2:find("Outra", 1, true) ~= nil, "as de volta sem precisar procurar")
-- tags in the vault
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
T.ok((readAll("lib/repouso_sync.lua") or ""):find("vaultIndexRefresh", 1, true) ~= nil, "depois de sincronizar o cofre também")

plug:setSetting("obsidian_vault", nil)
os.execute("rm -rf '" .. root .. "'")
