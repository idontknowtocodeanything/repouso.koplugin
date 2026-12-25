-- 7.2: o cofre do Obsidian pela cópia no Kindle (navegar, buscar, nota do
-- dia, fixadas e abertas há pouco), a nota com títulos, ligações e caixas
-- que se marcam com um toque, e a página Notas sem a seção dos plugins e
-- com os botões que sempre respondem.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Nav = require("repouso_vaultnav")
local VN = require("repouso_vaultnotes")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v72"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function writeAll(p, s)
    local d = p:match("^(.*)/[^/]*$")
    if d then os.execute("mkdir -p '" .. d .. "'") end
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local function touch(p, t) os.execute(string.format("touch -d @%d '%s'", t, p)) end
local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n"), acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return table.concat(acc, "\n"), acc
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
-- 7.3: as ações que foram para o Mais… continuam alcançáveis pelo nome
local function button(pop, label)
    for _, b in ipairs(Popup.allActions(pop.buttons)) do if b.text == label then return b end end
end
local function lastShown() return S.shown[#S.shown] end
local NOW = os.time{ year = 2026, month = 12, day = 16, hour = 10, min = 0 }

-- um cofre inventado
local dir = root .. "/cofre"
writeAll(dir .. "/Início.md", "# Início\n\nVeja [[Projetos/Plano]] e [[Receitas|as receitas]].\n")
writeAll(dir .. "/Receitas.md", "---\ntags: [cozinha]\n---\n# Receitas\n\n- [ ] comprar farinha\n- [x] testar forno\n\nPão de ló com açúcar.\n")
writeAll(dir .. "/Projetos/Plano.md", "# Plano\n\n## Etapa um\n\ntexto\n\n## Etapa dois\n\nmais texto [[Início]]\n")
writeAll(dir .. "/Projetos/Antigo/Velho.md", "nada\n")
writeAll(dir .. "/Diário/Ideias.md", "# Ideias\n\nSem ligação.\n")
writeAll(dir .. "/Plano.md", "outro plano na raiz\n")
writeAll(dir .. "/.obsidian/daily-notes.json", '{"folder":"Diário","format":"YYYY-MM-DD","template":"Modelos/Dia"}')
writeAll(dir .. "/Modelos/Dia.md", "# {{title}}\n\ncriada em {{date}} às {{time}}\n\n## Tarefas\n- [ ] \n")
touch(dir .. "/Início.md", NOW - 3600)
touch(dir .. "/Receitas.md", NOW - 60)
touch(dir .. "/Projetos/Plano.md", NOW - 7200)
touch(dir .. "/Projetos/Antigo/Velho.md", NOW - 86400 * 400)
touch(dir .. "/Diário/Ideias.md", NOW - 86400)
touch(dir .. "/Plano.md", NOW - 86400 * 2)
touch(dir .. "/Modelos/Dia.md", NOW - 86400 * 30)

---------------------------------------------------------------------------
T.suite("7.2: o índice e as pastas da cópia no Kindle")
Nav.invalidate()
local files = Nav.index(dir, NOW)
T.ok(files["Projetos/Plano.md"] and files["Projetos/Antigo/Velho.md"], "as notas de todas as pastas")
T.eq(files[".obsidian/daily-notes.json"], nil, "sem as configurações")
T.ok(Nav.index(dir, NOW + 10) == files, "guardado por um tempo (não lê o cartão de novo)")
Nav.invalidate()
T.ok(Nav.index(dir, NOW + 10) ~= files, "esquecido depois de gravar")
local l = Nav.listDir(files, "", "recent")
local dnames = {}
for _, d in ipairs(l.dirs) do dnames[#dnames + 1] = d.name .. ":" .. d.count end
T.eq(table.concat(dnames, ","), "Diário:1,Modelos:1,Projetos:2", "pastas pelo nome, com a contagem (subpastas incluídas)")
T.eq(l.notes[1].name, "Receitas", "notas: a mais nova primeiro")
local ln = Nav.listDir(files, "", "name")
T.eq(ln.notes[1].name, "Início", "ou pelo nome (acento não atrapalha a ordem)")
local lp = Nav.listDir(files, "Projetos/", "recent")
T.eq(#lp.dirs == 1 and lp.dirs[1].name or nil, "Antigo", "dentro de uma pasta")
T.eq(lp.notes[1].rel, "Projetos/Plano.md", "e as notas dela")
T.eq(Nav.crumbs("Projetos/Antigo", "Cofre"), "Cofre › Projetos › Antigo", "o caminho no alto")
T.eq(Nav.crumbs("", "Cofre"), "Cofre", "na raiz")
T.eq(Nav.parent("Projetos/Antigo"), "Projetos", "a pasta de cima")
T.eq(Nav.fold("Ação ÚNICA"), "acao unica", "sem acento e minúscula")

---------------------------------------------------------------------------
T.suite("7.2: busca")
local hits = Nav.search(dir, files, "plano")
T.eq(#hits, 2, "pelo nome: as duas notas Plano")
hits = Nav.search(dir, files, "inicio")
T.eq(hits[1] and hits[1].rel, "Início.md", "sem acento acha com acento")
hits = Nav.search(dir, files, "farinha")
T.eq(#hits, 0, "pelo nome não lê o texto")
hits = Nav.search(dir, files, "farinha", true)
T.eq(hits[1] and hits[1].rel, "Receitas.md", "no texto, quando pedido")
T.ok(hits[1] and hits[1].snippet and hits[1].snippet:find("farinha", 1, true), "com o trecho em volta")
hits = Nav.search(dir, files, "acucar", true)
T.ok(hits[1] and hits[1].snippet and hits[1].snippet:find("acucar", 1, true), "sem acento no texto também")
T.eq(#Nav.search(dir, files, "   "), 0, "busca vazia: nada")
local old_hits = Nav.SEARCH_HITS
Nav.SEARCH_HITS = 1
local _, cut = Nav.search(dir, files, "a")
T.ok(cut, "para no limite e avisa")
Nav.SEARCH_HITS = old_hits

---------------------------------------------------------------------------
T.suite("7.2: ligações e títulos")
local links = Nav.links("[[A]] e [[B|bê]] e [[C#Parte]] e ![[foto.png]] e ![[Nota.md]] e [[A]]\n```\n[[D]]\n```\n")
local labels = {}
for _, x in ipairs(links) do labels[#labels + 1] = x.target .. "=" .. x.label end
T.eq(table.concat(labels, ","), "A=A,B=bê,C=C › Parte,Nota.md=Nota.md", "na ordem, sem repetir, sem imagens nem código")
T.eq(Nav.resolve(files, "Projetos/Plano", "Início.md"), "Projetos/Plano.md", "caminho exato a partir da raiz")
T.eq(Nav.resolve(files, "plano", "Início.md"), "Plano.md", "só o nome: a raiz é o caminho mais curto")
T.eq(Nav.resolve(files, "Plano", "Projetos/Outra.md"), "Plano.md", "o caminho exato a partir da raiz vence (como no gitnotes)")
local twin = { ["A/Nota.md"] = {}, ["B/Nota.md"] = {}, ["B/C/Nota.md"] = {} }
T.eq(Nav.resolve(twin, "Nota", "B/Outra.md"), "B/Nota.md", "a mesma pasta da nota vem antes")
T.eq(Nav.resolve(twin, "nota", "Z/Outra.md"), "A/Nota.md", "senão, o caminho mais curto")
T.eq(Nav.resolve(files, "Velho", "Início.md"), "Projetos/Antigo/Velho.md", "numa subpasta qualquer")
T.eq(Nav.resolve(files, "Não existe", "Início.md"), nil, "nota que não está no Kindle")
local backs = Nav.backlinks(dir, files, "Início.md")
T.eq(#backs == 1 and backs[1].rel or nil, "Projetos/Plano.md", "quem aponta para Início")
backs = Nav.backlinks(dir, files, "Receitas.md")
T.eq(#backs == 1 and backs[1].rel or nil, "Início.md", "com apelido ([[Receitas|as receitas]])")
T.eq(#Nav.backlinks(dir, files, "Diário/Ideias.md"), 0, "ninguém aponta")
local hs = Nav.headings("# Um\n\n## Dois\n```\n# não\n```\n### Três ###\n")
T.eq(#hs, 3, "títulos, fora do código")
T.eq(hs[3].text .. hs[3].level, "Três3", "nível e texto")

---------------------------------------------------------------------------
T.suite("7.2: caixas, fixadas, abertas há pouco e modelos")
local txt = "---\na: 1\n---\n# T\n- [ ] x\n1. [X] y\n- normal\n"
T.eq(Nav.frontLines(txt), 3, "o cabeçalho ocupa 3 linhas")
local new, done = Nav.toggleTask(txt, 5)
T.ok(done and new:find("- [x] x", 1, true), "marca a caixa")
new, done = Nav.toggleTask(new, 6)
T.ok(done == false and new:find("1. [ ] y", 1, true), "desmarca a numerada")
T.eq(Nav.toggleTask(txt, 7), nil, "item sem caixa: nada")
T.eq(Nav.toggleTask(txt, 99), nil, "linha que não existe: nada")
T.eq(Nav.toggleTask("- [-] cancelada\n", 1), nil, "só [ ] e [x] são caixas")
local pins, on = Nav.togglePin(nil, "A.md")
T.ok(on and pins[1] == "A.md", "fixa")
pins, on = Nav.togglePin(pins, "A.md")
T.ok(not on and #pins == 0, "desfixa")
local old_max = Nav.MAX_PINS
Nav.MAX_PINS = 2
pins = Nav.togglePin(Nav.togglePin(Nav.togglePin(nil, "1"), "2"), "3")
T.eq(table.concat(pins, ","), "2,3", "no máximo N: a mais antiga sai")
Nav.MAX_PINS = old_max
local rec = Nav.touchRecent({ "b", "a", "c" }, "a")
T.eq(table.concat(rec, ","), "a,b,c", "a aberta vai para o começo, sem repetir")
T.eq(#Nav.existing(files, { "Receitas.md", "Sumiu.md" }), 1, "só as que existem")
T.eq(Nav.fillTemplate("{{title}} {{date}} {{date:DD/MM}}", "X", NOW), "X 2026-12-16 16/12", "modelo com título e datas")

---------------------------------------------------------------------------
T.suite("7.2: nota do dia")
local drel, created = Nav.daily(dir, NOW)
T.eq(drel, "Diário/2026-12-16.md", "pasta e formato das Notas diárias")
T.ok(created, "criada agora")
local dtext = readAll(dir .. "/" .. drel) or ""
T.ok(dtext:find("# 2026-12-16", 1, true) and dtext:find("criada em 2026-12-16 às 10:00", 1, true), "com o modelo do Obsidian")
local drel2, created2 = Nav.daily(dir, NOW + 60)
T.ok(drel2 == drel and created2 == false, "no mesmo dia, abre a mesma")
local odir = root .. "/semconfig"
writeAll(odir .. "/x.md", "x\n")
local orel = Nav.daily(odir, NOW)
T.eq(orel, "2026-12-16.md", "sem configuração: na raiz, AAAA-MM-DD")
T.ok((readAll(odir .. "/" .. orel) or ""):find("origem: Kindle", 1, true), "com o começo de nota do Repouso")

---------------------------------------------------------------------------
T.suite("7.2: página Notas")
plug:setSetting("obsidian_vault", dir)
plug:setSetting("obsidian_note", nil)
plug:setSetting("obsidian_cloud", nil)
plug:setSetting("notes_pinned", { "Projetos/Antigo/Velho.md" })
VN.setView(nil)
local data = VN.pageData(plug, NOW)
T.eq(data.plugins, nil, "sem o resumo dos outros plugins")
T.eq(data.list[1].rel, "Projetos/Antigo/Velho.md", "a fixada primeiro, mesmo velha")
T.ok(data.list[1].pinned, "marcada como fixada")
T.eq(data.note.rel, "Projetos/Antigo/Velho.md", "e na área de leitura, sem escolha")
-- escolhida fora das recentes (no navegador): aparece mesmo assim
plug:setSetting("notes_pinned", nil)
local old_max_list = VN.MAX_LIST
VN.MAX_LIST = 2
VN.setView("Projetos/Antigo/Velho.md")
data = VN.pageData(plug, NOW)
T.eq(data.note.rel, "Projetos/Antigo/Velho.md", "a nota escolhida fora das recentes vai para a área de leitura")
T.ok(data.extra ~= nil, "marcada como extra")
local function pageView(notes)
    local ctx = plug:buildContext("standby")
    ctx.pages, ctx.page, ctx.notes = V.PAGES, "notes", notes
    return V.build(ctx)
end
local function hitsOf(view)
    local out = {}
    for _, h in ipairs(view.repouso_hits or {}) do for k in pairs(h.action or {}) do out[k] = (out[k] or 0) + 1 end end
    return out
end
local view = pageView(data)
local vt = textsOf(view)
T.ok(vt:find("▸ Velho", 1, true) ~= nil, "e na lista, com ▸")
T.ok(vt:find("DOS SEUS PLUGINS", 1, true) == nil, "sem a seção dos plugins")
local h = hitsOf(view)
T.ok(h.note_new == 1 and h.note_daily == 1 and h.vault_browse == 1, "+ Nova, Hoje e Cofre")
T.eq(h.vault_sync, nil, "sem servidor, sem Sincronizar")
T.eq(h.plugins, nil, "nada abre a janela dos plugins")
VN.MAX_LIST = old_max_list
VN.setView(nil)
-- botões que sempre respondem, mesmo com "Toques na tela" desligado
local Screen = require("repouso_screen")
for _, k in ipairs({ "note", "note_add", "note_new", "note_daily", "vault_browse", "vault_sync", "vault_remote", "note_pick", "note_page", "note_edit" }) do
    T.ok(Screen.alwaysTap({ [k] = true }), "sempre responde: " .. k)
end
T.ok(not Screen.alwaysTap({ open = "livro.epub" }), "um livro segue o ajuste dos toques")
T.ok(not Screen.alwaysTap(nil), "sem área: nada")
-- a ação abre a janela certa
local calls = {}
local saved = {}
for _, k in ipairs({ "showVaultLocal", "openDaily", "showVault" }) do
    saved[k] = Panels[k]
    Panels[k] = function() calls[#calls + 1] = k end
end
plug:runAction({ vault_browse = true })
plug:runAction({ note_daily = true })
plug:runAction({ vault_remote = true })
for k, f in pairs(saved) do Panels[k] = f end
T.eq(table.concat(calls, ","), "showVaultLocal,openDaily,showVault", "Cofre (Kindle), Hoje e o servidor")

---------------------------------------------------------------------------
T.suite("7.2: navegador do cofre no Kindle")
Nav.invalidate()
plug:setSetting("notes_recent", { "Receitas.md", "Sumiu.md" })
plug:setSetting("notes_pinned", { "Diário/Ideias.md" })
S.shown = {}
local pop = Panels.showVaultLocal(plug)
T.eq(pop.title, "Cofre", "a raiz")
local pt = textsOf(pop.pages)
T.ok(pt:find("FIXADAS", 1, true) and pt:find("ABERTAS HÁ POUCO", 1, true), "fixadas e abertas há pouco no alto")
T.ok(pt:find("Projetos/", 1, true) and pt:find("2 notas", 1, true), "pastas com a contagem")
T.ok(pt:find(".obsidian", 1, true) == nil, "sem as pastas ocultas")
T.ok(tostring(pop.subtitle):find("no Kindle", 1, true) and tostring(pop.subtitle):find("3 pastas", 1, true), "onde e a contagem")
T.ok(button(pop, "Buscar") and button(pop, "+ Nota") and button(pop, "Hoje") and button(pop, "recentes ⇅"), "os botões")
T.eq(button(pop, "‹ Pasta acima"), nil, "na raiz não sobe")
T.eq(button(pop, "No servidor"), nil, "sem servidor, sem o botão")
T.ok(tapText(pop, "Projetos/"), "toca na pasta")
pop = lastShown()
T.eq(pop.title, "Projetos", "entrou")
T.ok(tostring(pop.subtitle):find("Cofre › Projetos", 1, true), "o caminho no alto")
T.ok(button(pop, "‹ Pasta acima") ~= nil, "dá para subir (7.3: era ‹ Acima)")
T.ok(tapText(pop, "Plano"), "toca na nota")
pop = lastShown()
T.eq(pop.title, "Plano", "a nota aberta no Kindle")
local back = button(pop, "‹ Voltar")
T.ok(back ~= nil, "‹ Voltar no lugar de Fechar")
back.callback()
pop = lastShown()
T.eq(pop.title, "Projetos", "volta para a pasta")
button(pop, "‹ Pasta acima").callback()
pop = lastShown()
T.eq(pop.title, "Cofre", "e para a raiz")
-- a ordem pelo nome fica guardada
button(pop, "recentes ⇅").callback()
T.eq(plug:getSetting("notes_sort"), "name", "ordem pelo nome")
pop = lastShown()
T.ok(button(pop, "por nome ⇅") ~= nil, "o botão mostra a ordem")
plug:setSetting("notes_sort", nil)
-- nova nota na pasta aberta
S.shown = {}
Panels.noteNew(plug, "Projetos", function() end)
local dlg = lastShown()
T.ok(tostring(dlg.title):find("Projetos", 1, true), "a caixa diz em que pasta")
dlg.input = "Ideia nova"
dlg.buttons[2][3].callback()
T.ok(readAll(dir .. "/Projetos/Ideia nova.md") ~= nil, "criada dentro da pasta")
-- sem pasta escolhida: só um aviso
plug:setSetting("obsidian_vault", nil)
local ni = #S.infos
T.eq(Panels.showVaultLocal(plug), nil, "sem cofre: nada de janela")
T.eq(#S.infos, ni + 1, "e um aviso")
plug:setSetting("obsidian_vault", dir)

---------------------------------------------------------------------------
T.suite("7.2: busca na janela")
S.shown = {}
local rpop = Panels.vaultResults(plug, "farinha", true)
T.ok(textsOf(rpop.pages):find("Receitas", 1, true), "achou no texto")
T.ok(tapText(rpop, "Receitas"), "toca no resultado")
local npop = lastShown()
T.eq(npop.title, "Receitas", "abre a nota")
button(npop, "‹ Voltar").callback()
T.ok(tostring(lastShown().title):find("farinha", 1, true), "volta para os resultados")
local epop = Panels.vaultResults(plug, "zzz", false)
T.ok(textsOf(epop.pages):find("no nome nem no texto", 1, true), "7.29: nada no nome: já procurou no texto")

---------------------------------------------------------------------------
T.suite("7.2: a nota: títulos, ligações, fixar e caixas")
S.shown = {}
local plano = Panels.showNote(plug, "Projetos/Plano.md")
T.ok(button(plano, "Títulos") and button(plano, "Ligações") and button(plano, "Fixar") and button(plano, "Mostrar na aba Notas"), "a primeira linha (7.3: no Mais…)")
T.ok(button(plano, "Anotar") and not button(plano, "Fechar"), "a segunda linha (7.3: sem Fechar)")
T.ok(tostring(plano.subtitle):find("Projetos", 1, true), "a pasta no subtítulo")
local rec2 = plug:getSetting("notes_recent")
T.eq(type(rec2) == "table" and rec2[1] or nil, "Projetos/Plano.md", "entrou nas abertas há pouco")
button(plano, "Títulos").callback()
local out = lastShown()
T.eq(out.title, "Títulos", "a lista de títulos")
local ot = textsOf(out.pages)
T.ok(ot:find("Etapa um", 1, true) and ot:find("Etapa dois", 1, true) and ot:find("página 1", 1, true), "cada título com a página")
T.ok(tapText(out, "Etapa dois"), "toca num título")
T.eq(lastShown().title, "Plano", "a nota abre de novo (na página do título)")
local heads = Panels.headPages({ { text = "a", level = 1, widget = "W2" } }, { { "W1" }, { "x", "W2" } })
T.eq(heads[1].page, 2, "acha a página de cada título")
-- ligações
S.shown = {}
local ini = Panels.showNote(plug, "Início.md")
button(ini, "Ligações").callback()
local lpop = lastShown()
T.eq(lpop.title, "Ligações", "a janela das ligações")
local lt = textsOf(lpop.pages)
T.ok(lt:find("Projetos/Plano", 1, true) and lt:find("as receitas", 1, true), "as ligações da nota (com o apelido)")
T.ok(lt:find("Procurar as notas que levam a esta", 1, true), "as de volta só quando pedidas")
T.ok(tapText(lpop, "Procurar as notas"), "procura")
lpop = lastShown()
T.ok(textsOf(lpop.pages):find("Plano", 1, true), "Plano aponta para Início")
T.ok(tapText(lpop, "as receitas"), "toca numa ligação")
T.eq(lastShown().title, "Receitas", "abre a nota ligada")
button(lastShown(), "‹ Voltar").callback()
T.eq(lastShown().title, "Ligações", "‹ Voltar volta às ligações")
-- fixar
S.shown = {}
local rpop2 = Panels.showNote(plug, "Receitas.md")
button(rpop2, "Fixar").callback()
local pl = plug:getSetting("notes_pinned")
T.ok(type(pl) == "table" and pl[#pl] == "Receitas.md", "fixada")
T.ok(button(lastShown(), "Desafixar") ~= nil, "o botão vira Desafixar")
button(lastShown(), "Desafixar").callback()
pl = plug:getSetting("notes_pinned")
T.ok(not pl or pl[#pl] ~= "Receitas.md", "desfixada")
-- na página
button(lastShown(), "Mostrar na aba Notas").callback()
T.eq(VN.view.rel, "Receitas.md", "vai para a área de leitura da página Notas")
VN.setView(nil)
-- caixa: o toque marca e grava (o cabeçalho de propriedades não atrapalha)
S.shown = {}
local real_changed = plug.vaultChanged
local nchanged = 0
plug.vaultChanged = function() nchanged = nchanged + 1 end
local cpop = Panels.showNote(plug, "Receitas.md")
T.ok(tapText(cpop, "comprar farinha"), "toca na caixa")
local rtext = readAll(dir .. "/Receitas.md")
T.ok(rtext:find("- [x] comprar farinha", 1, true) ~= nil, "marcada na nota")
T.ok(rtext:find("tags: [cozinha]", 1, true) ~= nil, "o resto da nota fica igual")
T.eq(nchanged, 1, "avisa para sincronizar")
T.ok(tapText(lastShown(), "testar forno"), "toca numa feita")
T.ok(readAll(dir .. "/Receitas.md"):find("- [ ] testar forno", 1, true) ~= nil, "desmarcada")
plug.vaultChanged = real_changed
-- excluir pela janela aberta no cofre volta para o cofre
local after = 0
S.shown = {}
writeAll(dir .. "/Lixo.md", "x\n")
local real_remove = VN.remove
VN.remove = function() return true end
Panels.noteDelete(plug, "Lixo.md", nil, function() after = after + 1 end)
lastShown().ok_callback()
S.runScheduled() -- 7.3: roda depois que a caixa fecha
VN.remove = real_remove
T.eq(after, 1, "depois de excluir, volta para onde estava")

---------------------------------------------------------------------------
T.suite("7.2: nota do dia na janela")
os.remove(dir .. "/" .. drel)
os.remove(dir .. "/Diário/" .. os.date("%Y-%m-%d") .. ".md")
S.shown = {}
local real_changed2 = plug.vaultChanged
plug.vaultChanged = function() end
local dpop = Panels.openDaily(plug)
plug.vaultChanged = real_changed2
local today = os.date("%Y-%m-%d")
T.eq(dpop and dpop.title, os.date("%d/%m/%Y"), "cria e abre a nota de hoje")
T.ok(readAll(dir .. "/Diário/" .. today .. ".md") ~= nil, "na pasta das Notas diárias")

plug:setSetting("obsidian_vault", nil)
plug:setSetting("notes_pinned", nil)
plug:setSetting("notes_recent", nil)
os.execute("rm -rf '" .. root .. "'")

---------------------------------------------------------------------------
T.suite("7.2: caixas na área de leitura do painel")
local adir = root .. "/area"
writeAll(adir .. "/Lista.md", "---\ncriada: hoje\n---\n# Lista\n\n- [ ] pão\n- [x] leite\n- item\n")
plug:setSetting("obsidian_vault", adir)
plug:setSetting("obsidian_note", nil)
VN.setView("Lista.md")
local vd = VN.viewData(adir, "Lista.md", false)
local tasks = {}
for _, b in ipairs(vd.blocks) do if b.task then tasks[#tasks + 1] = b.task .. "@" .. b.line end end
T.eq(table.concat(tasks, ","), "open@6,done@7", "as caixas com a linha no texto inteiro")
local aview = (function()
    local ctx = plug:buildContext("standby")
    ctx.pages, ctx.page, ctx.notes = V.PAGES, "notes", VN.pageData(plug, NOW)
    return V.build(ctx)
end)()
local ntask = 0
for _, hb in ipairs(aview.repouso_hits or {}) do if hb.action and hb.action.note_task then ntask = ntask + 1 end end
T.eq(ntask, 2, "cada caixa é uma área de toque")
local real_vc = plug.vaultChanged
local vc = 0
plug.vaultChanged = function() vc = vc + 1 end
plug:runAction({ note_task = { rel = "Lista.md", line = 6 } })
T.ok(readAll(adir .. "/Lista.md"):find("- [x] pão", 1, true) ~= nil, "o toque marca a tarefa na nota")
T.eq(vc, 1, "e sincroniza")
plug:runAction({ note_task = { rel = "Lista.md", line = 8 } })
T.ok(readAll(adir .. "/Lista.md"):find("- item", 1, true) ~= nil, "linha que não é caixa: nada muda")
T.eq(vc, 1, "nem sincroniza")
local okt, terr = VN.toggleTask(adir, "Sumiu.md", 1)
T.ok(not okt and terr ~= nil, "nota que não está no Kindle: avisa")
plug.vaultChanged = real_vc
plug:setSetting("obsidian_vault", nil)
VN.setView(nil)
os.execute("rm -rf '" .. root .. "'")
