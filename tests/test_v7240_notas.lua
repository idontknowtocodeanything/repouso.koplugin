-- 7.24: notas: as folhas à mão seguem a nota que muda de nome (no Obsidian,
-- pelo USB ou aqui), Renomear (com as ligações e o servidor, sem perder nada
-- numa queda), a cópia das notas no Exportar, Buscar em Todas e o sublinhado.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local lfs = require("libs/libkoreader-lfs")
local HT, HN = require("repouso_handtext"), require("repouso_handnote")
local VN, Nav, Vault = require("repouso_vaultnotes"), require("repouso_vaultnav"), require("repouso_vault")
local Rename, Index = require("repouso_noterename"), require("repouso_vaultindex")
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local KEYS = { "ics_dir", "obsidian_vault", "obsidian_cloud", "obsidian_note", "notes_space", "notes_pinned", "notes_recent",
    "notes_sort", "handnote_notes" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end

local root = TESTDIR .. "/v7240notas"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos' '" .. root .. "/notas' '" .. root .. "/cofre/Pasta'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
VN._local_made = nil
local dir, maos, cofre = VN.localDir(plug), root .. "/maos", root .. "/cofre"
local sc = VN.scope(plug)
local function put(p, s, at)
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
    if at then os.execute("touch -d @" .. at .. " '" .. p .. "'") end
    Nav.invalidate()
end
local function get(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function has(p) return lfs.attributes(p, "mode") == "file" end
local function sheet(id)
    local p = HN.new(400, 500)
    HN.begin(p, 40, 40, 4); HN.extend(p, 200, 160); HN.finish(p)
    assert(HN.save(maos, id, p))
    return id
end
local function loose() return table.concat(HT.loose(plug), ",") end
local function emb(id) return "![[" .. id .. ".png]]" end
local function map() return plug:getSetting(HT.KEY) or {} end
local A, B = sheet("2026-05-01-080000"), sheet("2026-05-02-080000")
local N0 = os.time()

T.suite("7.24: a folha segue a nota: pelo USB")
put(dir .. "/Horta.md", "# Horta\n\n" .. emb(A) .. "\n", N0 - 5000)
HT.learn(plug, sc, "Horta.md")
for i = 1, 300 do put(dir .. "/Ideia " .. i .. ".md", "# Ideia " .. i .. "\n\nTexto.\n", N0 - i) end
T.eq(HT.adopt(plug), 0, "nada falta: nenhuma nota é lida")
os.rename(dir .. "/Horta.md", dir .. "/Canteiro.md")
T.eq(HT.adopt(plug), 1, "mudou de nome: a de mesma hora e tamanho, uma leitura só")
T.ok(map()["local:Canteiro.md"] and not map()["local:Horta.md"], "o ajuste acompanha")
T.eq(loose(), B, "a folha não fica solta")
os.rename(dir .. "/Canteiro.md", dir .. "/Quintal.md")
put(dir .. "/Quintal.md", "# Quintal\n\nMudou também o texto.\n\n" .. emb(A) .. "\n", N0 - 9000)
local real = HT.ADOPT_SECS
HT.ADOPT_SECS = -1
HT.adopt(plug)
T.ok(map()["local:Canteiro.md"], "sem tempo: nada é esquecido, fica para a próxima")
HT.ADOPT_SECS = 30
local c0 = os.clock()
local n = HT.adopt(plug)
local secs = os.clock() - c0
T.eq(n, 301, "mudou nome e texto: lê até achar (300 notas)")
print(string.format("  300 notas: %.1f ms", secs * 1000))
T.ok(map()["local:Quintal.md"] and loose() == B, "e acha")
HT.ADOPT_SECS = real
HT.drop(plug, A)
T.eq(get(dir .. "/Quintal.md"), "# Quintal\n\nMudou também o texto.\n", "apagar a folha tira a linha da nota renomeada")
put(dir .. "/Quintal.md", emb(A) .. "\n"); HT.learn(plug, sc, "Quintal.md")
os.rename(dir .. "/Quintal.md", dir .. "/Quintal 2.md")
HT.drop(plug, A)
T.eq(get(dir .. "/Quintal 2.md"), "", "também logo depois da troca, sem abrir nada")
put(dir .. "/Some.md", emb(B) .. "\n"); HT.learn(plug, sc, "Some.md"); os.remove(dir .. "/Some.md")
HT.adopt(plug)
T.eq(next(map()), nil, "a nota apagada sai do ajuste: a procura não se repete")
T.ok(loose():find(B, 1, true), "e a folha fica solta")
put(dir .. "/Fora.md", emb(B) .. "\n"); HT.learn(plug, sc, "Fora.md")
require("repouso_safe").locking = true
os.rename(dir .. "/Fora.md", dir .. "/Fora 2.md")
T.eq(HT.adopt(plug), 0, "bloqueando: nada")
require("repouso_safe").locking = false
VN.pageData(plug, N0)
T.ok(map()["local:Fora 2.md"], "a aba Notas confere ao abrir")
for i = 1, 300 do os.remove(dir .. "/Ideia " .. i .. ".md") end
os.remove(dir .. "/Fora 2.md"); os.remove(dir .. "/Quintal 2.md")
plug:setSetting(HT.KEY, nil)

-- ---------------------------------------------------------------- um servidor de mentira
local srv = { files = {}, n = 0, log = {} }
local function key(rel)
    if not srv.ci then return rel end
    for k in pairs(srv.files) do if Rename.low(k) == Rename.low(rel) then return k end end
    return rel
end
local function esc(rel) return (rel:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function unesc(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
function srv.put(rel, body) srv.n = srv.n + 1; srv.files[key(rel)] = { body = body, etag = "e" .. srv.n } end
local function resp(rel, f)
    return "<d:response><d:href>/dav/V/" .. esc(rel) .. "</d:href><d:propstat><d:prop>"
        .. (f and ('<d:resourcetype/><d:getetag>"' .. f.etag .. '"</d:getetag><d:getcontentlength>' .. #f.body
            .. "</d:getcontentlength>") or "<d:resourcetype><d:collection/></d:resourcetype>")
        .. "</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>"
end
function srv.request(url, opts)
    local m = opts and opts.method or "GET"
    local rel = unesc(url:match("/dav/V/?(.*)$") or "")
    if srv.before then srv.before(m, rel) end
    if srv.dead then return nil, "sem rede" end
    if srv.no == m then return nil, "HTTP 500", 500 end
    srv.log[#srv.log + 1] = m .. " " .. rel
    local k = key(rel)
    local f = srv.files[k]
    if m == "PROPFIND" then
        if rel ~= "" and f then return '<d:multistatus xmlns:d="DAV:">' .. resp(rel, f) .. "</d:multistatus>", nil, 207, {} end
        if rel ~= "" and rel:match("%.md$") then return nil, "HTTP 404", 404 end
        local rows, dirs = { resp("", nil) }, {}
        for r, x in pairs(srv.files) do
            local d = r:match("^(.*)/")
            if d and not dirs[d] then dirs[d] = true; table.insert(rows, 2, resp(d .. "/", nil)) end
            rows[#rows + 1] = resp(r, x)
        end
        return '<d:multistatus xmlns:d="DAV:">' .. table.concat(rows) .. "</d:multistatus>", nil, 207, {}
    elseif m == "PUT" then
        srv.put(rel, opts.body)
        return "", nil, 201, { etag = '"' .. srv.files[key(rel)].etag .. '"' }
    elseif m == "DELETE" then
        if not f then return nil, "HTTP 404", 404 end
        srv.files[k] = nil
        return "", nil, 204, {}
    elseif m == "GET" then
        if not f then return nil, "HTTP 404", 404 end
        return f.body, nil, 200, {}
    end
    return "", nil, 201, {}
end
local man, dels, rens = root .. "/obsidian-sync.lua", root .. "/obsidian-deletes.lua", root .. "/obsidian-renames.lua"
local function sync()
    srv.log = {}
    Nav.invalidate()
    return Vault.sync({ address = "https://h.example/dav", folder = "/V", dir = cofre, manifest = man, deletes = dels,
        renames = rens }, srv)
end
local function names(t) local o = {}; for k in pairs(t) do o[#o + 1] = k end table.sort(o); return table.concat(o, "|") end
local function here() Nav.invalidate(); return names(Vault.listLocal(cofre)) end
local function fresh(files) -- os dois lados iguais
    os.execute("rm -rf '" .. cofre .. "'; mkdir -p '" .. cofre .. "/Pasta'")
    for _, p in ipairs({ man, dels, rens }) do os.remove(p) end
    srv.files, srv.ci, srv.dead, srv.before = {}, nil, nil, nil
    Vault._list_cache = nil
    for rel, body in pairs(files) do srv.put(rel, body) end
    local r = assert(sync())
    T.ok(#r.errors == 0 and here() == names(files), "preparo: " .. here())
end
plug:setSetting("obsidian_vault", cofre); plug:setSetting("notes_space", "vault")
plug.vaultCloudRef = function() return { name = "Servidor", address = "https://h.example/dav" } end
local vsc = VN.scope(plug)
T.ok(vsc.cloud and not vsc.is_local, "o cofre com servidor")
local function ren(rel, t) return Rename.run(plug, vsc, rel, t) end

T.suite("7.24: a folha segue a nota: pelo Obsidian")
fresh({ ["Horta.md"] = "# Horta\n\n" .. emb(A) .. "\n", ["Outra.md"] = "# Outra\n" })
HT.learn(plug, vsc, "Horta.md")
srv.files["Canteiro.md"], srv.files["Horta.md"] = srv.files["Horta.md"], nil
srv.put("Nova.md", "Chegou agora.\n\n" .. emb(B) .. "\n")
local r = sync()
table.sort(r.hand)
T.eq(table.concat(r.hand, "|"), "Canteiro.md|Nova.md", "a sincronização diz quais chegaram com folhas")
local found = HT.scan(cofre, r.hand)
T.ok(found["Nova.md"].ids[1] == B and next(map()) == "vault:Horta.md", "lidas no processo dela, sem mexer no ajuste")
HT.arrived(plug, found)
T.ok(map()["vault:Canteiro.md"] and map()["vault:Nova.md"] and not map()["vault:Horta.md"], "o KOReader anota as duas")
T.eq(loose(), "", "nenhuma folha solta")
T.eq(HT.scan(cofre, nil), nil, "nada chegou: nada é lido")
HT.drop(plug, A)
T.eq(get(cofre .. "/Canteiro.md"), "# Horta\n", "apagar a folha tira a linha da nota renomeada")
plug:setSetting(HT.KEY, nil)

T.suite("7.24: renomear: o nome")
T.eq(VN.safeName(' .a/b\\c:d*e?f"g<h>i|j#k^l[m]n. \1. ', 200), "a b c d e f g h i j k l m n", "os sinais que o cartão e o Obsidian não aceitam")
local long = VN.safeName(string.rep("ação", 60), 200)
T.ok(#long <= 200 and #long >= 197 and long:gsub("[%z\1-\127\194-\244][\128-\191]*", "") == "", "comprido: cortado numa letra inteira")
T.eq(VN.safeName(string.rep("é", 60)), string.rep("é", 40), "e no + Nota, em 80 bytes")
put(dir .. "/Água.md", "x\n"); put(dir .. "/Lista.md", "x\n")
T.eq(select(2, Rename.target(dir, "Lista.md", "  ")), "empty", "vazio: nada")
T.eq(select(2, Rename.target(dir, "Lista.md", "Lista ")), "same", "igual: nada")
T.eq(select(2, Rename.target(dir, "Lista.md", "água")), "taken", "nunca por cima de outra, nem mudando só maiúsculas ou acento maiúsculo")
T.eq(Rename.target(dir, "Lista.md", "LISTA"), "LISTA.md", "a própria, com maiúsculas: pode")
T.eq(select(2, Rename.run(plug, sc, "Lista.md", "Água")), "taken", "e nada muda")
T.ok(get(dir .. "/Água.md") == "x\n" and has(dir .. "/Lista.md"), "as duas ficam")
put(dir .. "/2026-05-01.md", "x\n")
T.ok(not Rename.allowed(sc, "2026-05-01.md") and Rename.allowed(sc, "Lista.md"), "a nota do dia não muda de nome")
T.ok(not Rename.allowed({ dir = cofre, note = "Nova.md" }, "Nova.md"), "nem a nota única da sincronização")
os.execute("mkdir -p '" .. cofre .. "/.obsidian'")
put(cofre .. "/.obsidian/daily-notes.json", '{"folder":"Pasta","format":"[dia] DD.MM.YYYY"}')
local dn = Nav.daily(cofre, N0)
T.ok(dn and not Rename.allowed(vsc, dn), "nem com outro formato: " .. tostring(dn))
T.eq(Rename.retitle("---\r\na: 1\r\n---\r\n\r\n# Velho\r\n# Velho\r\n", "Velho", "Novo"),
    "---\r\na: 1\r\n---\r\n\r\n# Novo\r\n# Velho\r\n", "o título da 1ª linha muda, o resto não")
for _, t in ipairs({ "# Outro\n", "texto\n# Velho\n", "## Velho\n", "", "\n\n", "---\nsem fim\n" }) do
    T.eq(Rename.retitle(t, "Velho", "Novo"), t, "outro começo: igual")
end

T.suite("7.24: renomear: as ligações")
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/Casa' '" .. dir .. "/Sítio'")
Index.reset(); os.remove(root .. "/local-index.lua")
plug:setSetting("notes_space", "local")
local text = "a [[Horta]] b [[horta|minha horta]]\r\n[[Horta#Regar|x]] ![[Horta]] [[Horta.md]] [[ Horta ]] [[/Horta]]\n"
    .. "| [[Horta\\|y]] | `[[Horta]]` ``a`[[Horta]]`` [[Horta]] ` [[Horta]]\n[[Hortas]] [[Minha/Horta]] [[Horta 2]]\n```\n[[Horta]]\n```\n"
put(dir .. "/Horta.md", "---\ncriada: 1\n---\n\n# Horta\n\nVeja [[Horta#Regar]] e [[Outra]].\n\n" .. emb(A) .. "\n", N0 - 50)
put(dir .. "/Casa/Liga.md", text)
put(dir .. "/Nada.md", "sem [[Outra]] ligação com Horta\n", N0 - 777)
HT.learn(plug, sc, "Horta.md")
plug:setSetting("notes_pinned", { "Nada.md", "Horta.md" }); plug:setSetting("notes_recent", { "Horta.md" })
VN.setView("Horta.md", 3, "x")
local Draft = require("repouso_notedraft")
Draft.save(Draft.key("edit", "Horta.md"), "rascunho")
local to, nl, left = Rename.run(plug, sc, "Horta.md", "Horta: ç/ã")
T.eq(to, "Horta ç ã.md", "com acento e sem os sinais")
T.ok(nl == 1 and left == 0, "uma nota com ligações")
T.eq(get(dir .. "/Casa/Liga.md"), "a [[Horta ç ã]] b [[Horta ç ã|minha horta]]\r\n[[Horta ç ã#Regar|x]] ![[Horta ç ã]] [[Horta ç ã.md]] [[ Horta ç ã ]] [[/Horta ç ã]]\n"
    .. "| [[Horta ç ã\\|y]] | `[[Horta]]` ``a`[[Horta]]`` [[Horta ç ã]] ` [[Horta ç ã]]\n[[Hortas]] [[Minha/Horta]] [[Horta 2]]\n```\n[[Horta]]\n```\n",
    "apelido, título, .md, tabela; código e as outras, como estavam")
T.eq(get(dir .. "/" .. to), "---\ncriada: 1\n---\n\n# Horta ç ã\n\nVeja [[Horta ç ã#Regar]] e [[Outra]].\n\n" .. emb(A) .. "\n", "a própria nota")
T.eq(lfs.attributes(dir .. "/Nada.md", "modification"), N0 - 777, "as que não levam a ela não são tocadas")
T.ok(not has(dir .. "/Horta.md") and loose() == B and map()["local:" .. to], "a folha vai junto")
T.eq(table.concat(plug:getSetting("notes_pinned"), "|") .. plug:getSetting("notes_recent")[1], "Nada.md|" .. to .. to, "fixada e aberta há pouco")
T.ok(VN.view.rel == to and VN.view.page == 3, "e a área de leitura")
T.ok(Draft.load(Draft.key("edit", to)) == "rascunho" and not Draft.load(Draft.key("edit", "Horta.md")), "e o rascunho")
Draft.clear(Draft.key("edit", to))
T.ok(not has(rens), "nota local: nada para o servidor")
do -- 300 notas, 40 com a ligação
    for i = 1, 300 do put(dir .. "/N" .. i .. ".md", "# N\n\n" .. (i <= 40 and "[[Alvo]]" or "[[Nada]]") .. "\n") end
    put(dir .. "/Alvo.md", "# Alvo\n")
    local t0 = os.clock()
    local _, q = Rename.run(plug, sc, "Alvo.md", "Alvo novo")
    local t1 = os.clock()
    Rename.run(plug, sc, "Alvo novo.md", "Alvo")
    print(string.format("  renomear com 300 notas: %.0f ms sem índice, %.0f ms com ele", (t1 - t0) * 1000, (os.clock() - t1) * 1000))
    T.eq(q, 40, "só as 40 que levam a ela")
    for i = 1, 300 do os.remove(dir .. "/N" .. i .. ".md") end
    os.remove(dir .. "/Alvo.md")
end
-- acento maiúsculo
put(dir .. "/Água.md", "# Água\n"); put(dir .. "/Leva.md", "[[água]] [[ÁGUA|x]] [[agua]]\n")
T.eq(Nav.resolve(Nav.index(dir), "água", "Leva.md"), "Água.md", "[[água]] leva a Água.md")
T.eq(Nav.low("ÀÇÕ×ÞŒ"), "àçõ×þŒ", "só letras do latim comum; o × fica")
T.ok(Rename.slow(plug, sc), "índice atrasado: avisa antes")
Rename.run(plug, sc, "Água.md", "Fonte")
T.eq(get(dir .. "/Leva.md"), "[[Fonte]] [[Fonte|x]] [[agua]]\n", "e segue a troca")
put(dir .. "/Leva.md", "[[Fonte]]\n")
local rs = Rename.READ_SECS
Rename.READ_SECS = -1
local _, _, falta = Rename.run(plug, sc, "Fonte.md", "Poço")
Rename.READ_SECS = rs
T.ok(falta > 0 and has(dir .. "/Poço.md"), "sem tempo de ler tudo: renomeia e avisa")
Index.update(dir, Nav.index(dir), { max_files = 999, max_secs = 9 })
T.ok(not Rename.slow(plug, sc), "em dia: sem aviso")
-- um índice gravado por uma versão anterior
put(dir .. "/Leva.md", "[[poço]] [[ÉPOCA]]\n"); put(dir .. "/Época.md", "x\n")
Index.update(dir, Nav.index(dir), { max_files = 999, max_secs = 9 })
local ip = Index.pathFor(plug, true)
local antigo = get(ip):gsub("fold=1,", ""):gsub('out={[^}]*}', "out={}")
put(ip, antigo); Index.reset(); Index.load(ip)
T.eq(table.concat(Index.backlinks("Época.md"), "|"), "Leva.md", "o índice de antes acha a ligação com acento, sem reler")
os.remove(dir .. "/Poço.md"); os.remove(dir .. "/Época.md")
-- nomes repetidos
put(dir .. "/Casa/Plano.md", "c\n"); put(dir .. "/Sítio/Plano.md", "s\n"); put(dir .. "/Sítio/Meta.md", "m\n")
put(dir .. "/Leva.md", "[[Plano]] [[Casa/Plano]] [[Casa/Plano|z]] [[Sítio/Plano]]\n")
to = Rename.run(plug, sc, "Casa/Plano.md", "Meta")
T.eq(to, "Casa/Meta.md", "fica na pasta")
T.eq(get(dir .. "/Leva.md"), "[[Plano]] [[Casa/Meta]] [[Casa/Meta|z]] [[Sítio/Plano]]\n", "com dúvida, a ligação fica; pelo caminho, muda")
put(dir .. "/Leva.md", "[[Sozinha]]\n"); put(dir .. "/Casa/Sozinha.md", "s\n")
Rename.run(plug, sc, "Casa/Sozinha.md", "Plano")
T.eq(get(dir .. "/Leva.md"), "[[Casa/Plano]]\n", "o nome novo já existe noutra pasta: vai com a pasta")
put(dir .. "/Leva.md", "[[Casa/Plano]]\n")
local wf = VN.writeFile
VN.writeFile = function() return nil, "cheio" end
local to2, _, left2 = Rename.run(plug, sc, "Casa/Plano.md", "Projeto")
VN.writeFile = wf
T.ok(to2 == "Casa/Projeto.md" and left2 == 1 and has(dir .. "/Casa/Projeto.md"), "disco cheio nas ligações: a nota mudou, e avisa")
T.eq(get(dir .. "/Leva.md"), "[[Casa/Plano]]\n", "a outra nota fica inteira")
local osr = os.rename
os.rename = function(a, b) if a:find("Projeto", 1, true) then return nil, "não" end return osr(a, b) end
T.eq(select(2, Rename.run(plug, sc, "Casa/Projeto.md", "Falha")), "disk", "o cartão recusou: nada muda")
os.rename = osr
T.ok(has(dir .. "/Casa/Projeto.md"), "a nota continua lá")
plug:setSetting("notes_space", "vault")

T.suite("7.24: renomear: o servidor")
local base = { ["Horta.md"] = "# Horta\n\nRegar.\n", ["Liga.md"] = "[[Horta|h]]\n" }
fresh(base)
srv.dead = true
to = ren("Horta.md", "Jardim")
T.eq(to, "Jardim.md", "sem rede, muda no Kindle")
T.eq(sync(), nil, "a sincronização não sai")
srv.dead = nil
r = sync()
T.ok(r and #r.errors == 0, "na próxima:")
T.ok(names(srv.files) == "Jardim.md|Liga.md" and here() == "Jardim.md|Liga.md", "a nova lá, a antiga não, dos dois lados")
T.ok(srv.files["Jardim.md"].body == "# Jardim\n\nRegar.\n" and srv.files["Liga.md"].body == "[[Jardim|h]]\n", "com o título e a ligação")
local put_at, del_at
for i, l in ipairs(srv.log) do if l == "PUT Jardim.md" then put_at = i elseif l == "DELETE Horta.md" then del_at = i end end
T.ok(put_at and del_at and put_at < del_at, "a nova sobe antes de a antiga sair")
T.ok(not has(rens), "e a lista fica vazia")
r = sync()
T.ok(r.up + r.down + r.removed == 0 and here() == "Jardim.md|Liga.md", "depois, nada a fazer")

fresh(base); ren("Horta.md", "Jardim"); srv.put("Horta.md", "# Horta\n\nMudei no Obsidian.\n")
sync()
T.eq(here() .. " " .. names(srv.files), "Horta.md|Jardim.md|Liga.md Horta.md|Jardim.md|Liga.md", "mudou no Obsidian: ficam as duas")
T.ok(get(cofre .. "/Horta.md"):find("Mudei", 1, true) and get(cofre .. "/Jardim.md"):find("Regar", 1, true), "cada uma com o seu texto")

fresh(base); ren("Horta.md", "Jardim")
srv.before = function(m, rel) if m == "PUT" and rel == "Jardim.md" then srv.before = nil; srv.put("Horta.md", "agora mesmo\n") end end
sync()
T.ok(srv.files["Horta.md"] and srv.files["Horta.md"].body == "agora mesmo\n", "mudou lá no meio da sincronização: não sai")
sync()
T.ok(get(cofre .. "/Horta.md") == "agora mesmo\n" and has(cofre .. "/Jardim.md"), "e na próxima ficam as duas")

fresh(base); ren("Horta.md", "Jardim"); srv.files["Horta.md"] = nil
sync()
T.ok(here() == "Jardim.md|Liga.md" and srv.files["Jardim.md"], "apagada no Obsidian e renomeada aqui: a daqui fica")

-- queda em cada pedido: os arquivos do Kindle ficam como estavam naquele instante
for _, ci in ipairs({ false, true }) do
    for _, new in ipairs({ "Jardim", "HORTA" }) do
        local done, stops = nil, 0
        for stop = 1, 40 do
            fresh(base); srv.ci = ci
            ren("Horta.md", new)
            local body, cnt, snap = "# " .. new .. "\n\nRegar.\n", 0, nil
            srv.before = function()
                cnt = cnt + 1
                if cnt == stop then srv.dead = true; snap = { get(man), get(rens) } end
            end
            sync()
            srv.before, srv.dead = nil, nil
            if not snap then done = true; break end
            stops = stop
            for i, p in ipairs({ man, rens }) do if snap[i] then put(p, snap[i]) else os.remove(p) end end
            local ok = get(cofre .. "/" .. new .. ".md") == body
            sync(); sync()
            ok = ok and here() == names({ [new .. ".md"] = 1, ["Liga.md"] = 1 }) and get(cofre .. "/" .. new .. ".md") == body
            for k, f in pairs(srv.files) do if k ~= "Liga.md" and f.body ~= body then ok = false end end
            ok = ok and srv.files[key(new .. ".md")] and names(srv.files) == here() and not has(rens)
            if not ok then
                T.ok(false, string.format("queda no pedido %d, %s, %s: %s / %s", stop, new, tostring(ci), here(), names(srv.files)))
            end
        end
        T.ok(done and stops >= 6, "queda em qualquer dos " .. stops .. " pedidos: " .. new .. (ci and ", servidor que não separa maiúsculas" or ""))
    end
end

for _, ci in ipairs({ false, true }) do
    fresh(base); srv.ci = ci; ren("Horta.md", "HORTA")
    srv.no = "DELETE"; sync(); sync()
    T.ok(has(cofre .. "/HORTA.md") and has(rens), "o servidor não tirou a antiga: a nova fica, e a troca espera")
    srv.no = nil; sync()
    T.eq(here() .. " " .. names(srv.files), "HORTA.md|Liga.md HORTA.md|Liga.md", "e termina depois")
end
fresh(base); ren("Horta.md", "Jardim"); ren("Jardim.md", "Quintal"); sync()
T.eq(here() .. " " .. names(srv.files), "Liga.md|Quintal.md Liga.md|Quintal.md", "duas trocas antes de sincronizar")
fresh(base); ren("Horta.md", "Jardim"); ren("Jardim.md", "Horta"); sync()
T.eq(here() .. " " .. names(srv.files), "Horta.md|Liga.md Horta.md|Liga.md", "ida e volta")
fresh(base); ren("Horta.md", "Jardim"); sync(); ren("Jardim.md", "Horta"); sync()
T.eq(here() .. " " .. names(srv.files), "Horta.md|Liga.md Horta.md|Liga.md", "ida e volta, com sincronização no meio")
fresh(base); ren("Horta.md", "Jardim"); put(cofre .. "/Horta.md", "outra, nova\n"); sync(); sync()
T.eq(here() .. " " .. names(srv.files), "Horta.md|Jardim.md|Liga.md Horta.md|Jardim.md|Liga.md", "uma nota nova com o nome antigo")
T.ok(srv.files["Horta.md"].body == "outra, nova\n" and srv.files["Jardim.md"].body:find("Regar", 1, true), "as duas sobem")
fresh(base); ren("Horta.md", "Jardim"); VN.remove(cofre, "Jardim.md", dels, rens); sync()
T.eq(here() .. " " .. names(srv.files), "Liga.md Liga.md", "excluída depois de renomeada: a antiga sai do servidor")
fresh(base); ren("Horta.md", "Jardim"); os.remove(cofre .. "/Jardim.md"); sync()
T.ok(srv.files["Horta.md"] and has(cofre .. "/Horta.md"), "a nova sumiu sem Excluir: a do servidor volta")
fresh(base); ren("Horta.md", "Jardim"); srv.put("Jardim.md", "outra, do Obsidian\n"); sync(); sync()
T.eq(here(), "Jardim (Kindle).md|Jardim.md|Liga.md", "o nome novo já existia no servidor: ficam as duas versões")
fresh(base); Vault.queueRename(rens, "Horta.md", "Jardim.md"); sync()
T.eq(here() .. " " .. names(srv.files), "Horta.md|Liga.md Horta.md|Liga.md", "queda antes da troca do nome: nada muda")

T.suite("7.24: janelas: Renomear, Todas e a busca")
local shown = {}
local show0 = UIManager.show
UIManager.show = function(_, w) shown[#shown + 1] = w end
local function top() return shown[#shown] end
local function btn(w, label)
    for _, b in ipairs(Popup.allActions(w.buttons)) do if b.text == label then return b end end
end
local function dbtn(d, i) return d.buttons[1][i] end
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/Casa'")
plug:setSetting("notes_space", "local"); plug:setSetting("notes_pinned", { "Feira.md" })
put(dir .. "/Feira.md", "# Feira\n\npão\n", N0 - 86400 * 3); put(dir .. "/Bolo.md", "[[Feira]]\n"); put(dir .. "/Casa/Luz.md", "pão\n")
local dia = os.date("%Y-%m-%d") .. ".md"
put(dir .. "/" .. dia, "x\n")
T.eq(btn(Panels.showNote(plug, dia), "Renomear"), nil, "a nota do dia não tem Renomear")
local nota = Panels.showNote(plug, "Feira.md")
T.ok(btn(nota, "Renomear"), "Mais… › Renomear")
btn(nota, "Renomear").callback()
local dl = top()
T.ok(dl.title == "Renomear a nota" and dl.input == "Feira", "com o título atual")
dl.input = "Bolo"; dbtn(dl, 2).callback()
T.ok(top().text and top().text:find("Já existe", 1, true) and has(dir .. "/Feira.md"), "nome que já existe: um aviso")
dl.input = "Feira livre"; dbtn(dl, 2).callback()
T.ok(has(dir .. "/Feira livre.md") and not has(dir .. "/Feira.md"), "renomeou")
local abriu = false
for _, w in ipairs(shown) do if w.title == "Feira livre" then abriu = true end end
T.ok(abriu, "e a nota abre de novo com o nome novo")
T.eq(get(dir .. "/Bolo.md"), "[[Feira livre]]\n", "a ligação também")
local todas = Panels.showLocalNotes(plug)
T.ok(btn(todas, "Buscar") and btn(todas, "+ Nota") and btn(todas, "recentes ⇅"), "Todas: os botões do Cofre")
btn(todas, "Buscar").callback()
T.eq(top().title, "Buscar nas notas", "busca nas notas locais")
top().input = "pão"; dbtn(top(), 3).callback()
local res = top()
T.ok(tostring(res.subtitle):find("2 notas", 1, true), "acha no texto: " .. tostring(res.subtitle))
T.eq(plug:getSetting("notes_space"), "local", "sem trocar para o cofre")
btn(res, "‹ Voltar").callback()
T.eq(top().title, "Notas", "Voltar: Todas de novo")
btn(top(), "recentes ⇅").callback()
T.ok(btn(top(), "por nome ⇅"), "a ordem troca na hora")
local c = Panels._colors and Panels._colors(plug) or { text = 0, muted = 0, bg = 0, line = 0 }
local row = Panels.vaultRow(500, c, "·", "Feira", nil, function() end, nil, "24/12/2026")
T.ok(row:getSize().h >= 48, "a linha tem 48 px ou mais")
UIManager.show = show0

T.eq(Panels.folderCount(1, 21) .. " " .. Panels.folderCount(2, 1), "1 pasta, 21 notas 2 pastas, 1 nota", "singular e plural")

T.suite("7.24: o sublinhado é um traço só")
local tb = { width = 200, line_height_px = 20, face = { size = 16 }, use_xtext = true, lines_per_page = 5, charlist = {},
    vertical_string_list = { { offset = 1, end_offset = 10, xglyphs = {} }, { offset = 11, end_offset = 20, xglyphs = {} } },
    _shapeLine = function() end, getBaseline = function() return 14 end }
for l = 1, 2 do for i = 1, 10 do
    tb.vertical_string_list[l].xglyphs[i] = { is_cluster_start = true, text_index = (l - 1) * 10 + i, x0 = (i - 1) * 8, x1 = i * 8 }
end end
local sp = Panels.underlineSpans(tb, { { 6, 13 } })
T.eq(#sp, 2, "um por linha do texto")
T.ok(sp[1].x == 40 and sp[1].w == 40 and sp[1].y == 16 and sp[2].x == 0 and sp[2].w == 24 and sp[2].y == 36, "da primeira à última letra, sem falhas")

T.suite("7.24: Exportar guarda as notas")
local function le(v, n) local s = ""; for _ = 1, n do s = s .. string.char(v % 256); v = math.floor(v / 256) end return s end
local cheio
local Writer = {}
Writer.__index = Writer
function Writer.new() return setmetatable({ cd = {}, at = 0 }, Writer) end
function Writer:open(p) self.f = io.open(p, "wb"); return self.f and true end
function Writer:setZipCompression() return true end
function Writer:addFileFromMemory(name, data)
    if cheio == "meio" and #self.cd == 1 then return nil end
    local h = "\20\0\0\0\0\0\0\0\0\0" .. le(0, 4) .. le(#data, 4) .. le(#data, 4) .. le(#name, 2) .. le(0, 2)
    self.f:write("PK\3\4" .. h .. name .. data)
    self.cd[#self.cd + 1] = "PK\1\2\20\0" .. h .. le(0, 10) .. le(self.at, 4) .. name
    self.at = self.at + 30 + #name + #data
    return true
end
function Writer:close()
    local cd = table.concat(self.cd)
    if cheio ~= "fim" then self.f:write(cd .. "PK\5\6\0\0\0\0" .. le(#self.cd, 2) .. le(#self.cd, 2) .. le(#cd, 4) .. le(self.at, 4) .. "\0\0") end
    self.f:close()
end
local arch0 = package.loaded["ffi/archiver"]
package.loaded["ffi/archiver"] = { Writer = Writer }
local function zips()
    local o = {}
    for f in lfs.dir(root) do if f:match("%.zip") then o[#o + 1] = f end end
    table.sort(o); return table.concat(o, "|")
end
put(dir .. "/Ação.md", "acento\n"); put(dir .. "/x.md.repouso-tmp", "resto")
put(root .. "/segredo.lua", "x"); put(root .. "/minhas-notas.zip", "de outra pessoa")
put(root .. "/repouso-notas-2026-01-01.zip", "1"); put(root .. "/repouso-notas-2026-01-02.zip", "2")
local T1 = os.time({ year = 2026, month = 3, day = 5, hour = 12 })
local z, zerr
cheio = "meio"; z, zerr = plug:exportNotes(T1)
T.ok(not z and zerr and zips() == "minhas-notas.zip|repouso-notas-2026-01-01.zip|repouso-notas-2026-01-02.zip", "disco cheio: nada pela metade, e os de antes ficam")
cheio = "fim"; z, zerr = plug:exportNotes(T1)
T.ok(not z and zerr and not zips():find("03-05", 1, true) and not zips():find("tmp", 1, true), "também quando só o fim não coube")
cheio = nil
z, zerr = plug:exportNotes(T1)
T.ok(z and z.name == "repouso-notas-2026-03-05.zip" and z.notes == 5 and z.inks == 2, "gravou: " .. tostring(zerr))
T.eq(zips(), "minhas-notas.zip|repouso-notas-2026-01-02.zip|repouso-notas-2026-03-05.zip", "ficam os dois mais novos nossos")
local raw = get(root .. "/" .. z.name)
T.ok(raw:find("notas/Casa/Luz.md", 1, true) and raw:find("maos/" .. A .. ".tinta", 1, true), "as mesmas pastas")
T.ok(not raw:find("segredo", 1, true) and not raw:find("repouso-tmp", 1, true) and not raw:find("cofre", 1, true), "sem o resto da pasta")
local at = raw:find("notas/Ação.md", 1, true)
T.eq(raw:byte(at - 30 + 7), 8, "nome com acento marcado como UTF-8")
T.eq(raw:byte(raw:find("notas/Bolo.md", 1, true) - 30 + 7), 0, "os outros, não")
local max = Dashboard.ZIP_MAX
Dashboard.ZIP_MAX = 10
z, zerr = plug:exportNotes(T1)
T.ok(not z and zerr:find("limite", 1, true), "grande demais: diz por quê")
local msg
UIManager.show = function(_, w) msg = w.text end
plug:exportInteractive()
T.ok(msg:find("configurações salvas", 1, true) and msg:find("As notas não foram guardadas", 1, true) and has(plug:exportPath()), "as configurações vão assim mesmo")
Dashboard.ZIP_MAX = max
plug:exportInteractive()
T.ok(msg:find("Salvos em", 1, true) and msg:find("5 notas, 2 páginas à mão", 1, true), "o que foi salvo e onde")
os.execute("rm -rf '" .. dir .. "' '" .. maos .. "'")
T.eq(plug:exportNotes(T1), nil, "sem notas nem páginas: sem zip")
plug:exportInteractive()
T.ok(msg:find("configurações salvas", 1, true) and not msg:find("zip", 1, true)
    and not msg:find("As notas", 1, true), "e a mensagem de sempre")
UIManager.show = show0
package.loaded["ffi/archiver"] = arch0

plug.vaultCloudRef = nil
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
plug:setSetting("handnote_notes", nil)
VN._local_made = nil; VN.view = {}
Index.reset(); Nav.invalidate(); HT.release()
