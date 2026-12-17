-- 7.5: listagem do cofre numa consulta só (Depth: infinity) com recuo para
-- pasta por pasta; listagem em partes quando o prazo acaba (retoma depois).
local T = require("testlib")
require("stubs")
local Vault = require("repouso_vault")
local lfs = require("libs/libkoreader-lfs")

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v75"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function exists(p) return lfs.attributes(p, "mode") ~= nil end

-- servidor falso: /dav/V/ com pastas a, a/b, c
local FILES = { ["n1.md"] = 10, ["a/n2.md"] = 20, ["a/b/n3.md"] = 30, ["c/n4.md"] = 40 }
local DIRS = { "a", "a/b", "c" }
local function resp(rel, dir, size)
    local href = "/dav/V/" .. rel .. (dir and (rel ~= "" and "/" or "") or "")
    if dir then
        return "<d:response><d:href>" .. href .. "</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>"
    end
    return "<d:response><d:href>" .. href .. "</d:href><d:propstat><d:prop><d:resourcetype/><d:getetag>\"e" .. size
        .. "\"</d:getetag><d:getcontentlength>" .. size .. "</d:getcontentlength></d:prop></d:propstat></d:response>"
end
local function server(opts)
    local s = { log = {} }
    function s.request(url, o)
        local depth = o.headers and o.headers.Depth
        s.log[#s.log + 1] = depth
        local rel = url:match("^https://dav%.example/dav/V/?(.-)/?$") or ""
        rel = rel:gsub("%%20", " ")
        if depth == "infinity" and opts.refuse then return nil, "HTTP 403", 403 end
        if opts.slow_after and #s.log > opts.slow_after then opts.c.deadline = os.time() - 1 end
        local deep = depth == "infinity" and not opts.one_level
        local xs = { '<d:multistatus xmlns:d="DAV:">', resp(rel, true) }
        local pre = rel == "" and "" or rel .. "/"
        for _, d in ipairs(DIRS) do
            if d:sub(1, #pre) == pre and d ~= rel and (deep or not d:sub(#pre + 1):find("/")) then xs[#xs + 1] = resp(d, true) end
        end
        for f, size in pairs(FILES) do
            if f:sub(1, #pre) == pre and (deep or not f:sub(#pre + 1):find("/")) then xs[#xs + 1] = resp(f, false, size) end
        end
        xs[#xs + 1] = "</d:multistatus>"
        return table.concat(xs), nil, 207, {}
    end
    return s
end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function conf(extra)
    local c = { address = "https://dav.example/dav", folder = "/V", manifest = root .. "/m.lua" }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

T.suite("7.5: o cofre inteiro numa consulta (Depth: infinity)")
Vault._no_infinity = {}
local s = server({})
local r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas listadas")
T.eq(#s.log, 1, "uma consulta só")
T.eq(s.log[1], "infinity", "pedida com Depth: infinity")

T.suite("7.5: servidor recusa infinity: pasta por pasta")
Vault._no_infinity = {}
s = server({ refuse = true })
r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas listadas mesmo assim")
T.eq(s.log[1], "infinity", "tentou infinity primeiro")
T.eq(#s.log, 5, "1 recusada + 4 pastas")
T.ok(Vault._no_infinity["https://dav.example/dav"], "lembra a recusa nesta sessão")
s = server({})
Vault.listRemote(conf(), s)
T.eq(s.log[1], "1", "na próxima, direto pasta por pasta")

T.suite("7.5: servidor devolve só um nível no infinity")
Vault._no_infinity = {}
s = server({ one_level = true })
r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas (as pastas sem filhos são pedidas)")
T.ok(r and r["a/b/n3.md"] ~= nil, "a nota funda também")

T.suite("7.5: prazo no meio: guarda o que listou e continua depois")
Vault._no_infinity = { ["https://dav.example/dav"] = true }
local c = conf({ deadline = os.time() + 100 })
s = server({ slow_after = 2, c = c })
local err
r, err = Vault.listRemote(c, s)
T.eq(r, nil, "sem lista completa: nada é tratado como apagado")
T.ok(tostring(err):find("tempo esgotado", 1, true), "erro diz tempo esgotado")
T.ok(tostring(err):find("próxima sincronização", 1, true), "e que continua na próxima")
T.ok(exists(root .. "/m.lua.lista"), "listagem parcial guardada")
local before = #s.log
c.deadline = os.time() + 100
s.log = {}
r = Vault.listRemote(c, server({}))
T.eq(r and count(r), 4, "a próxima rodada completa a lista")
T.ok(before == 3, "a primeira rodada pediu 3 pastas (" .. before .. ")")
T.ok(not exists(root .. "/m.lua.lista"), "lista completa: a parcial é apagada")
local s2 = server({})
c.deadline = nil
Vault.listRemote(c, s2)
T.eq(#s2.log, 4, "sem parcial, lista tudo de novo")

T.suite("7.5: parcial velha (mais de 15 min) não vale")
local f = io.open(root .. "/m.lua.lista", "wb")
f:write('return {key="x",at=' .. (os.time() - 3600) .. ',dirs={}}')
f:close()
local s3 = server({})
r = Vault.listRemote(conf(), s3)
T.eq(r and count(r), 4, "lista completa normalmente")
T.ok(not exists(root .. "/m.lua.lista"), "e apaga a velha")

T.suite("7.5: baixar repete uma vez quando a conexão cai (wantread)")
do
    local n, tos = 0, {}
    local flaky = { request = function(url, o)
        n = n + 1; tos[#tos + 1] = o.timeout
        if n == 1 then return nil, "wantread", nil end
        return "texto", nil, 200
    end }
    local body = Vault.getRetry(conf(), "n1.md", flaky)
    T.eq(body, "texto", "a segunda tentativa traz a nota")
    T.eq(n, 2, "duas tentativas")
    T.ok(tos[2][2] > tos[1][2], "a segunda espera mais")
    n = 0
    local gone = { request = function() n = n + 1; return nil, "HTTP 404", 404 end }
    T.eq(Vault.getRetry(conf(), "x.md", gone), nil, "404 não volta nada")
    T.eq(n, 1, "e não repete")
    n = 0
    T.eq(Vault.getRetry(conf({ deadline = os.time() + 2 }), "n1.md", { request = function() n = n + 1; return nil, "wantread" end }), nil, "sem prazo: desiste")
    T.eq(n, 1, "não repete perto do prazo")
end

-- consultas (Dataview simples e Bases) numa cópia de cofre inventada
local Q = require("repouso_query")
local vdir = root .. "/cofre"
local NOTES = {
    ["Projetos/Alfa.md"] = "---\nstatus: ativo\nprioridade: 3\ntags: [projeto, trabalho/doc]\ncriada: 10-12-2026\n---\n# Alfa\nresponsavel:: Ana\nLiga [[Beta]].",
    ["Projetos/Beta.md"] = "---\nstatus: feito\nprioridade: 1\ntags:\n  - projeto\n---\nTexto #urgente",
    ["Projetos/Gama.md"] = "---\nstatus: ativo\nprioridade: 5\n---\nSem etiqueta. [dono:: Bruno]",
    ["Diário/2026-12-16.md"] = "Hoje [[Alfa]] #diario",
    ["Painel.md"] = "# Painel\n```dataview\nTABLE status, prioridade AS \"Prio\" FROM \"Projetos\" WHERE status = \"ativo\" SORT prioridade DESC\n```\n```dataviewjs\ndv.list([1])\n```\n![[Tarefas.base]]",
    ["Tarefas.base"] = "filters:\n  and:\n    - file.inFolder(\"Projetos\")\n    - 'status != \"feito\"'\nformulas:\n  dobro: 'prioridade * 2'\nproperties:\n  note.status:\n    displayName: Situação\nviews:\n  - type: table\n    name: Ativos\n    order:\n      - file.name\n      - note.status\n      - formula.dobro\n    sort:\n      - property: prioridade\n        direction: ASC\n  - type: cards\n    name: Cartões\n    limit: 1\n",
}
os.execute("rm -rf '" .. vdir .. "'")
local vfiles = {}
for rel, body in pairs(NOTES) do
    local d = (vdir .. "/" .. rel):match("^(.*)/[^/]*$")
    os.execute("mkdir -p '" .. d .. "'")
    local fh = assert(io.open(vdir .. "/" .. rel, "wb")); fh:write(body); fh:close()
    vfiles[rel] = { mtime = 1000, size = #body }
end
Q.reset()

T.suite("7.5: propriedades e campos")
local props = Q.props(NOTES["Projetos/Alfa.md"])
T.eq(props.status, "ativo", "texto")
T.eq(props.prioridade, 3, "número")
T.eq(props.tags and props.tags[2], "trabalho/doc", "lista [a, b]")
T.eq(Q.inlineFields("x\nresponsavel:: Ana\nveja [dono:: Bruno] e (fase:: 2)").dono, "Bruno", "campo [a:: b]")
T.eq(Q.inlineFields("fase:: 2").fase, 2, "campo a:: b")
T.eq(Q.dateKey("16-12-2026"), "2026-12-16", "data dd-mm-aaaa")

T.suite("7.5: expressões")
local function ev(src, props2, file)
    local tree, perr = Q.parseExpr(src)
    if not tree then return "ERRO " .. perr end
    return Q.eval(tree, { page = { rel = "P/x.md", props = props2 or {}, tags = { "a/b" }, links = { "beta" } }, file = file or {}, warn = function() end })
end
T.eq(ev('status = "ativo"', { status = "ativo" }), true, "=")
T.eq(ev('status == "ativo" && p > 2', { status = "Ativo", p = 3 }), true, "== e && (maiúsculas não contam)")
T.eq(ev('!(p >= 3) or contains(tags, "x")', { p = 3, tags = { "x" } }), true, "! or contains")
T.eq(ev('file.hasTag("a")'), true, "hasTag pega a etiqueta-mãe")
T.eq(ev('file.inFolder("P")'), true, "inFolder")
T.eq(ev('file.hasLink("Beta")'), true, "hasLink")
T.eq(ev('nome.startsWith("ab")', { nome = "Abc" }), true, "método de texto")
T.eq(ev('d < date("2027-01-01")', { d = "16-12-2026" }), true, "datas em ordem")
T.eq(ev("p * 2 + 1", { p = 3 }), 7, "conta")
T.ok(tostring(ev("p ==")):find("ERRO"), "expressão incompleta é erro, não trava")
T.eq(ev("misterio(1)"), nil, "função desconhecida vira nil")

T.suite("7.5: Dataview")
local md = Q.runDataview('TABLE status, prioridade AS "Prio" FROM "Projetos" WHERE status = "ativo" SORT prioridade DESC', vdir, vfiles, "Painel.md")
T.ok(md:find("| Nota | status | Prio |", 1, true), "cabeçalho com AS")
local g, a = md:find("Gama", 1, true), md:find("Alfa", 1, true)
T.ok(g and a and g < a, "SORT DESC (Gama 5 antes de Alfa 3)")
T.ok(not md:find("Beta", 1, true), "WHERE tira a feita")
md = Q.runDataview("LIST FROM #projeto SORT file.name", vdir, vfiles)
T.ok(md:find("- [[Projetos/Alfa|Alfa]]", 1, true) and md:find("Beta", 1, true) and not md:find("Gama", 1, true), "FROM #etiqueta")
md = Q.runDataview('LIST FROM "Projetos" and -#urgente LIMIT 1', vdir, vfiles)
T.ok(not md:find("Beta", 1, true), "FROM com -#etiqueta")
local count_li = select(2, md:gsub("\n%- ", "")) + (md:sub(1, 2) == "- " and 1 or 0)
T.eq(count_li, 1, "LIMIT 1")
md = Q.runDataview("LIST WHERE responsavel = \"Ana\"", vdir, vfiles)
T.ok(md:find("Alfa", 1, true) and not md:find("Gama", 1, true), "campo:: no texto")
T.ok(Q.runDataview("TASK FROM \"x\"", vdir, vfiles):find("não é suportado", 1, true), "TASK avisa")
T.ok(Q.runDataview("LIST WHERE (", vdir, vfiles):find("WHERE", 1, true), "erro de sintaxe vira aviso")

T.suite("7.5: Bases")
local parsed = Q.parseBase(NOTES["Tarefas.base"])
T.eq(#parsed.views, 2, "duas vistas")
T.eq(parsed.views[2].type, "cards", "tipo cards")
local res = Q.runBase(parsed, 1, vdir, vfiles)
T.eq(#res.rows, 2, "filtro and: Projetos e não feito")
T.eq(res.rows[1].name, "Alfa", "sort ASC por prioridade")
T.eq(res.cols[1], "Situação", "displayName da propriedade")
T.eq(res.rows[1].cells[2], "6", "fórmula (prioridade * 2)")
res = Q.runBase(parsed, 2, vdir, vfiles)
T.eq(#res.rows, 1, "limit da vista")
T.eq(res.kind, "cards", "vista cards")
local y = Q.yaml("filters:\n  or:\n    - a\n    - not:\n        - b\nviews:\n  - type: table\n    name: \"X: y\"\n")
T.eq(y.filters["or"][2]["not"][1], "b", "yaml aninhado")
T.eq(y.views[1].name, "X: y", "texto entre aspas com dois-pontos")
T.ok(type(Q.yaml("::: [ lixo")) == "table", "yaml quebrado não trava")

T.suite("7.5: na nota")
local out = Q.expand(Q.props(NOTES["Painel.md"]) and NOTES["Painel.md"], vdir, vfiles, "Painel.md", function(target)
    local rel = target
    local fh = io.open(vdir .. "/" .. rel, "rb")
    if not fh then return nil end
    local t = fh:read("*a"); fh:close()
    return t, rel
end)
T.ok(not out:find("```dataview", 1, true), "o bloco virou resultado")
T.ok(out:find("não roda no Kindle", 1, true), "dataviewjs avisa")
T.ok(out:find("Tarefas · Ativos", 1, true), "![[x.base]] mostra a primeira vista")
T.eq(Q.expand("sem nada", vdir, nil, nil), "sem nada", "sem consultas: o mesmo texto")
local ex, map = Q.expand("- [ ] a\n```dataview\nLIST FROM \"Projetos\"\n```\n- [ ] b", vdir, vfiles, "x.md")
local lines = {}
for l in (ex .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
T.eq(lines[#lines], "- [ ] b", "a tarefa depois da consulta continua no fim")
T.eq(map[#lines], 5, "e aponta para a linha 5 do original")
T.eq(map[1], 1, "a de antes, linha 1")
local Markdown = require("repouso_markdown")
T.ok(#Markdown.blocks(out) > 3, "o resultado vira blocos de Markdown")

T.suite("7.5: na janela da nota: resultado, toque na ligação e .base")
do
    local S = require("stubs")
    local Dashboard = require("main")
    local Panels = require("repouso_panels")
    local Popup = require("repouso_popup")
    local Nav = require("repouso_vaultnav")
    local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
    pcall(function() plug:init() end)
    S.runScheduled()
    Dashboard.current = plug
    plug.refreshPanel = function() end
    plug:setSetting("obsidian_vault", vdir)
    plug:setSetting("obsidian_note", nil)
    plug:setSetting("obsidian_cloud", nil)
    Nav.invalidate()
    local function textsOf(w, acc, seen)
        acc, seen = acc or {}, seen or {}
        if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
        seen[w] = true
        if type(w.text) == "string" then acc[#acc + 1] = (w.text:gsub("\204\178", "")) end -- 7.5.1: sem o sublinhado
        for _, ch in ipairs(w) do textsOf(ch, acc, seen) end
        for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
        return table.concat(acc, "\n")
    end
    local function tapText(pop, needle)
        local found
        local function walk(w, seen)
            if found or type(w) ~= "table" or seen[w] then return end
            seen[w] = true
            if type(w.tap_callback) == "function" and textsOf(w):find(needle, 1, true) then found = w; return end
            for _, ch in ipairs(w) do walk(ch, seen) end
            for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then walk(w[k], seen) end end
        end
        walk(pop.pages, {})
        if found then found.tap_callback(); return true end
        return false
    end
    local function lastShown() return S.shown[#S.shown] end
    S.shown = {}
    local pop = Panels.showNote(plug, "Painel.md")
    T.ok(pop ~= nil, "a nota abre")
    local all = textsOf(pop.pages)
    T.ok(all:find("Gama", 1, true) and all:find("Prio", 1, true), "a tabela do Dataview aparece")
    T.ok(all:find("não roda no Kindle", 1, true), "o aviso do dataviewjs")
    T.ok(all:find("Tarefas · Ativos", 1, true), "a base incorporada")
    T.ok(tapText(pop, "Gama"), "a linha com a ligação responde ao toque")
    T.eq(lastShown().title, "Gama", "abre a nota ligada")
    local back
    for _, b in ipairs(Popup.allActions(lastShown().buttons)) do if b.text == "‹ Voltar" then back = b end end
    T.ok(back ~= nil, "com ‹ Voltar")
    back.callback()
    T.eq(lastShown().title, "Painel", "‹ Voltar volta à nota de antes")
    S.shown = {}
    local bp = Panels.showNote(plug, "Tarefas.base")
    T.eq(bp and bp.title, "Tarefas", "o .base abre como base")
    T.ok(tostring(bp.subtitle):find("Ativos", 1, true) and tostring(bp.subtitle):find("2 notas", 1, true), "vista e número de notas")
    T.ok(textsOf(bp.pages):find("Situação: ativo", 1, true), "as colunas com o nome mostrado")
    local vb
    for _, b in ipairs(Popup.allActions(bp.buttons)) do if b.text == "Cartões" then vb = b end end
    T.ok(vb ~= nil, "troca de vista")
    vb.callback()
    T.ok(tostring(lastShown().subtitle):find("Cartões", 1, true), "a vista Cartões")
    T.ok(tapText(lastShown(), "Alfa"), "o cartão abre a nota")
    T.eq(lastShown().title, "Alfa", "Alfa aberta")
    T.ok(Vault.wanted("Tarefas.base") and not Vault.wanted("x.canvas"), ".base vem na sincronização (.canvas não)")
end

return T
