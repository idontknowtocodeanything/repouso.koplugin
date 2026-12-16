-- 6.6.1: cofre do Obsidian com uma pasta ou uma nota só, página Notas do
-- painel (anotar no Kindle, ver o que mudou no Obsidian, os outros plugins),
-- toque repetido depois de fechar uma janela, uma sincronização do cofre por
-- vez e atualização que não regrava arquivos iguais.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a"); f:close()
    return s
end
local function writeFile(path, data)
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end
local function rmrf(path)
    local mode = lfs.attributes(path, "mode")
    if mode == "directory" then
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." then rmrf(path .. "/" .. name) end
        end
        lfs.rmdir(path)
    elseif mode then
        os.remove(path)
    end
end

-- servidor WebDAV de mentira (só o que a sincronização usa)
local function fakeDav(base_path)
    local dav = { files = {}, dirs = {}, log = {}, n = 0 }
    local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
    local function encode(s) return (s:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
    function dav.put(rel, body)
        dav.n = dav.n + 1
        dav.files[rel] = { body = body, etag = "e" .. dav.n }
    end
    local function relOf(url)
        local path = decode(url:match("^%a+://[^/]*(.*)$") or url):gsub("/+$", "")
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
    end
    local function entry(rel, is_dir, f)
        local href = encode(base_path .. (rel ~= "" and ("/" .. rel) or "")) .. (is_dir and "/" or "")
        if is_dir then
            return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop>"
                .. "<D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>"
        end
        return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop><D:resourcetype/>"
            .. "<D:getetag>\"" .. f.etag .. "\"</D:getetag><D:getcontentlength>" .. #f.body
            .. "</D:getcontentlength></D:prop></D:propstat></D:response>"
    end
    function dav.request(url, opts)
        local method = opts.method or "GET"
        dav.log[#dav.log + 1] = method .. " " .. url
        local rel = relOf(url)
        if not rel then return nil, "HTTP 404", 404 end
        if method == "PROPFIND" then
            local parts = { '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">', entry(rel, true) }
            local prefix = rel == "" and "" or (rel .. "/")
            local subdirs = {}
            for r, f in pairs(dav.files) do
                if r:sub(1, #prefix) == prefix then
                    local sub = r:sub(#prefix + 1):match("^([^/]+)/")
                    if sub then subdirs[sub] = true else parts[#parts + 1] = entry(r, false, f) end
                end
            end
            for sub in pairs(subdirs) do parts[#parts + 1] = entry(prefix .. sub, true) end
            parts[#parts + 1] = "</D:multistatus>"
            return table.concat(parts), nil, 207
        elseif method == "GET" then
            local f = dav.files[rel]
            if not f then return nil, "HTTP 404", 404 end
            return f.body, nil, 200
        elseif method == "PUT" then
            dav.put(rel, opts.body)
            return "", nil, 201, { etag = '"' .. dav.files[rel].etag .. '"' }
        elseif method == "MKCOL" then
            dav.dirs[rel] = true
            return "", nil, 201
        end
        return nil, "HTTP 405", 405
    end
    function dav.count(method)
        local n = 0
        for _, l in ipairs(dav.log) do if l:sub(1, #method + 1) == method .. " " then n = n + 1 end end
        return n
    end
    return dav
end

local Vault = require("repouso_vault")
local VN = require("repouso_vaultnotes")
local root = TESTDIR .. "/cofre661"
rmrf(root)
lfs.mkdir(root)

---------------------------------------------------------------------------
T.suite("6.6.1: cofre: uma nota só")
local dir = root .. "/Kindle"
local dav = fakeDav("/dav/Koofr/Notas")
dav.put("Kindle.md", "# Kindle\n\n- 13/12 10:00 · primeira\n")
dav.put("Outra.md", "# Outra\n")
dav.put("Sub/funda.md", "funda\n")
local cfg = { address = "https://dav.test/dav/Koofr", folder = "/Notas", user = "u", pass = "p", dir = dir,
    manifest = root .. "/estado.lua", only = "Kindle.md" }
local res, err = Vault.sync(cfg, dav)
T.ok(res ~= nil, "sincronizou: " .. tostring(err))
T.eq(res and res.down, 1, "baixou só a nota escolhida")
T.eq(readAll(dir .. "/Kindle.md"), "# Kindle\n\n- 13/12 10:00 · primeira\n", "nota inteira no Kindle")
T.eq(readAll(dir .. "/Outra.md"), nil, "as outras notas da pasta ficam no servidor")
T.eq(readAll(dir .. "/Sub/funda.md"), nil, "nem entra nas subpastas")
T.eq(dav.count("PROPFIND"), 1, "uma listagem só (sem descer nas subpastas)")
-- uma nota de fora no Kindle não é da sincronização
writeFile(dir .. "/Rascunho.md", "só no Kindle\n")
T.ok(VN.append(dir, "Kindle.md", "anotada no Kindle", os.time{ year = 2026, month = 12, day = 14, hour = 18, min = 40 }),
    "anotou no fim")
dav.log = {}
res = Vault.sync(cfg, dav)
T.eq(res.up, 1, "subiu a anotação")
T.eq(dav.files["Kindle.md"].body, "# Kindle\n\n- 13/12 10:00 · primeira\n\n## 14/12/2026 · segunda\n\n- 18:40 · anotada no Kindle\n",
    "chegou ao Obsidian no fim da nota")
T.eq(dav.files["Rascunho.md"], nil, "a nota de fora não sobe")
dav.put("Kindle.md", dav.files["Kindle.md"].body .. "- escrita no Obsidian\n")
res = Vault.sync(cfg, dav)
T.eq(res.down, 1, "o que mudou no Obsidian desce")
T.ok((readAll(dir .. "/Kindle.md") or ""):find("escrita no Obsidian", 1, true) ~= nil, "aparece no Kindle")
res = Vault.sync(cfg, dav)
T.eq(Vault.summary(res), "em dia", "depois: em dia")
-- a nota ainda não existe no servidor: nasce no Kindle e sobe
local cfg2 = {}
for k, v in pairs(cfg) do cfg2[k] = v end
cfg2.only = "Nova do Kindle.md"
res = Vault.sync(cfg2, dav)
T.ok(res ~= nil and res.down == 0 and res.up == 0, "nota que não existe em lugar nenhum: nada a fazer")
VN.append(dir, "Nova do Kindle.md", "começo")
res = Vault.sync(cfg2, dav)
T.eq(res.up, 1, "criada no Kindle, sobe")
T.ok(dav.files["Nova do Kindle.md"] ~= nil, "existe no servidor")

T.suite("6.6.1: cofre: nome de nota inválido não chega à rede")
-- 7.0.4: uma nota numa subpasta vale ("Sub/funda.md")
for _, bad in ipairs({ "notas.txt", "a: b.md" }) do
    local c = {}
    for k, v in pairs(cfg) do c[k] = v end
    c.only = bad
    dav.log = {}
    local r, e = Vault.sync(c, dav)
    T.ok(r == nil and type(e) == "string", "recusa " .. bad .. " (" .. tostring(e) .. ")")
    T.eq(#dav.log, 0, "sem pedir nada ao servidor: " .. bad)
end

T.suite("6.6.1: WebDAV: as notas da pasta aparecem para escolher")
local Mindwtr = require("repouso_mindwtr")
local xml = '<d:multistatus xmlns:d="DAV:">'
    .. '<d:response><d:href>/dav/Koofr/Notas/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>'
    .. '<d:response><d:href>/dav/Koofr/Notas/Sub/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>'
    .. '<d:response><d:href>/dav/Koofr/Notas/kindle.md</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
    .. '<d:response><d:href>/dav/Koofr/Notas/Anota%C3%A7%C3%B5es.md</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
    .. '<d:response><d:href>/dav/Koofr/Notas/foto.png</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
    .. '<d:response><d:href>/dav/Koofr/Notas/.oculta.md</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>'
    .. '</d:multistatus>'
local folders, _, _, files = Mindwtr.parsePropfind(xml, "https://dav.test/dav/Koofr/Notas")
T.eq(table.concat(folders, ","), "Sub", "subpastas")
T.eq(table.concat(files or {}, ","), "Anotações.md,kindle.md", "só as notas .md, em ordem, sem as ocultas")

---------------------------------------------------------------------------
T.suite("6.6.1: anotações: texto")
T.eq(VN.title("pasta/Minha nota.md"), "Minha nota", "título sem a pasta e o .md")
T.eq(VN.body("---\ntags: a\n---\n# T\ntexto\n"), "# T\ntexto\n", "sem as propriedades do começo")
T.eq(VN.body("---\nsem fim\n"), "---\nsem fim\n", "propriedades sem fim: texto como está")
T.eq(VN.plain("- [ ] comprar pão"), "○ comprar pão", "tarefa aberta")
T.eq(VN.plain("- [x] feito"), "✓ feito", "tarefa feita")
T.eq(VN.plain("## Título"), "Título", "título sem #")
T.eq(VN.plain("veja [[Outra nota|aquela]] e [[Livro]] **forte** ==marca=="), "veja aquela e Livro forte marca", "links e marcas")
local blocks = VN.blocks("# A\n\nlinha 1\n- [ ] tarefa\n")
T.eq(#blocks, 3, "três blocos (linhas vazias de fora)")
T.ok(blocks[1].heading and not blocks[2].heading, "título marcado")
local at = os.time{ year = 2026, month = 12, day = 14, hour = 9, min = 5 }
T.eq(VN.entry("  uma ideia  ", at), "- 09:05 · uma ideia\n", "anotação com a hora")
T.eq(VN.entry("linha 1\nlinha 2", at), "- 09:05 · linha 1\n  linha 2\n", "várias linhas no mesmo item")
T.eq(VN.entry("   ", at), nil, "vazia: nada")
T.eq(VN.safeName('a/b: c? "d" #e [f]'), "a b c d e f", "nome seguro para o Kindle e o Obsidian")
T.eq(VN.safeName("  ..ponto. "), "ponto", "sem pontos nas pontas")
T.ok(#VN.safeName(string.rep("é", 100)) <= 80, "nome curto")

T.suite("6.6.1: anotações: gravar")
local nd = root .. "/pasta"
lfs.mkdir(nd)
writeFile(nd .. "/Sem fim.md", "texto sem quebra")
T.ok(VN.append(nd, "Sem fim.md", "nova", at), "anotou")
T.eq(readAll(nd .. "/Sem fim.md"), "texto sem quebra\n\n## 14/12/2026 · segunda\n\n- 09:05 · nova\n",
    "quebra de linha e o título do dia antes da anotação")
T.ok(VN.append(nd, "Criada.md", "primeira", at), "nota que falta é criada")
T.eq(readAll(nd .. "/Criada.md"), "---\ncriada: 2026-12-14\norigem: Kindle\ntags:\n  - kindle\n---\n\n# Criada\n\n"
    .. "## 14/12/2026 · segunda\n\n- 09:05 · primeira\n", "com o modelo e a anotação")
local okv, errv = VN.append(nd, "Criada.md", "  ")
T.ok(not okv and errv ~= nil, "anotação vazia não grava")
local rel1 = VN.create(nd, "Ideias: livro?", at)
T.eq(rel1, "Ideias livro.md", "nota nova com nome seguro")
T.eq(readAll(nd .. "/" .. rel1), "---\ncriada: 2026-12-14\norigem: Kindle\ntags:\n  - kindle\n---\n\n# Ideias livro\n",
    "começa com as propriedades e o título")
T.eq(VN.create(nd, "Ideias livro", at), "Ideias livro 2.md", "sem apagar a que já existe")
T.ok((VN.create(nd, "", at) or ""):match("^Anotação 2026%-12%-14") ~= nil, "sem título: data")
T.ok(VN.save(nd, rel1, "trocado"), "editou")
T.eq(readAll(nd .. "/" .. rel1), "trocado\n", "texto novo, com quebra no fim")
T.ok(VN.editable(nd, rel1), "nota pequena: dá para editar")
writeFile(nd .. "/Enorme.md", string.rep("x", VN.MAX_EDIT + 1))
T.ok(not VN.editable(nd, "Enorme.md"), "nota grande: só anotar")
local tmp_left = false
for name in lfs.dir(nd) do if name:find("repouso-tmp", 1, true) then tmp_left = true end end
T.ok(not tmp_left, "nenhum arquivo temporário sobrando")
-- a lista: as mais recentes primeiro, sem a configuração do Obsidian
lfs.mkdir(nd .. "/.obsidian")
writeFile(nd .. "/.obsidian/daily-notes.json", "{}")
for name in lfs.dir(nd) do
    if name:match("%.md$") then lfs.touch(nd .. "/" .. name, at - 7200) end
end
lfs.touch(nd .. "/Sem fim.md", at - 3600)
lfs.touch(nd .. "/Criada.md", at + 60)
local list, total = VN.list(nd, 3)
T.eq(#list, 3, "só as que cabem")
T.ok(total >= 6, "total de notas (" .. tostring(total) .. ")")
T.eq(list[1].rel, "Criada.md", "a mais recente primeiro")
local has_cfg = false
for _, it in ipairs(VN.list(nd, 50)) do if it.rel:find(".obsidian", 1, true) then has_cfg = true end end
T.ok(not has_cfg, "a configuração do Obsidian não aparece")

---------------------------------------------------------------------------
T.suite("6.6.1: página Notas")
T.ok(V.PAGES[4] == "notes" and V.PAGE_TITLES.notes == "Notas", "aba Notas antes de Notícias")
local function hitsOf(view)
    local out = {}
    for _, h in ipairs(view.repouso_hits or {}) do
        for k in pairs(h.action or {}) do out[k] = (out[k] or 0) + 1 end
    end
    return out
end
local function pageView(notes)
    local ctx = plug:buildContext("standby")
    ctx.pages, ctx.page, ctx.notes = V.PAGES, "notes", notes
    return V.build(ctx)
end
local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    return table.concat(acc, "\n"), acc
end
plug:setSetting("obsidian_vault", nil)
plug:setSetting("obsidian_note", nil)
local d0 = VN.pageData(plug)
T.ok(d0.configured and d0.space == "local" and not d0.has_vault, "7.4: sem cofre: as notas locais")
local v0 = pageView(d0)
T.ok(textsOf(v0):find("Escolher a pasta do cofre", 1, true) ~= nil, "explica onde escolher (7.3: com o botão)")
T.ok(not textsOf(v0):find("Obsidian", 1, true), "sem cofre: sem o seletor Locais/Obsidian")
T.eq(hitsOf(v0).note_add, nil, "sem botão de anotar")
-- pasta, sem servidor
plug:setSetting("obsidian_vault", nd)
local d1 = VN.pageData(plug, at + 120)
T.ok(d1.configured and d1.mode == "folder", "pasta")
T.eq(d1.cloud, nil, "sem servidor")
T.eq(d1.list[1].rel, "Criada.md", "lista as mais recentes")
T.eq(d1.note and d1.note.rel, "Criada.md", "a mais recente aparece na área de leitura")
T.eq(d1.list[1].when, "09:06", "hoje: só a hora")
local v1 = pageView(d1)
local t1 = textsOf(v1)
T.ok(t1:find("NOTAS", 1, true) ~= nil and t1:find("só no Kindle", 1, true) ~= nil, "lista e onde está")
local h1 = hitsOf(v1)
T.ok((h1.note_pick or 0) >= 2 and (h1.note or 0) >= 2, "notas tocáveis (" .. tostring(h1.note_pick) .. ")")
T.eq(h1.note_new, 1, "+ Nova nota")
T.eq(h1.vault_sync, nil, "sem servidor: sem Sincronizar")
-- uma nota só, com servidor
local real_servers = Mindwtr.cloudServers
Mindwtr.cloudServers = function()
    return { { name = "Koofr", address = "https://dav.test/dav/Koofr", username = "u", password = "p", folder = "/" } }
end
plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://dav.test/dav/Koofr" })
plug:setSetting("obsidian_remote", "/Notas")
plug:setSetting("obsidian_note", "Kindle.md")
plug:setSetting("obsidian_vault", dir)
local src = plug:vaultSource()
T.eq(src and src.only, "Kindle.md", "a sincronização recebe a nota")
T.eq(plug:vaultRemoteText(), "/Notas/Kindle.md", "o menu mostra a nota")
local d2 = VN.pageData(plug)
T.ok(d2.mode == "note" and d2.note.rel == "Kindle.md", "nota só")
T.eq(d2.cloud, "Koofr", "servidor")
local v2 = pageView(d2)
local t2 = textsOf(v2)
T.ok(t2:find("KINDLE", 1, true) ~= nil, "nome da nota em cima")
T.ok(t2:find("escrita no Obsidian", 1, true) ~= nil, "o fim da nota (o mais recente) aparece")
local h2 = hitsOf(v2)
T.eq(h2.note_add, 1, "+ Anotar")
T.eq(h2.vault_sync, 1, "Sincronizar")
T.eq(h2.note, 1, "o Abrir abre a nota")
T.ok((h2.note_edit or 0) == 0 and (h2.note_hold or 0) >= 2, "7.3: o toque no texto não edita; o toque longo sim")
-- nota enorme: mostra o fim, com reticências em cima
local big = {}
for i = 1, 200 do big[#big + 1] = "- anotação número " .. i end
writeFile(dir .. "/Kindle.md", table.concat(big, "\n") .. "\n")
local t3 = textsOf(pageView(VN.pageData(plug)))
T.ok(t3:find("número 200", 1, true) ~= nil and t3:find("número 1\n", 1, true) == nil, "nota longa: só o fim")
T.ok(t3:find("▲", 1, true) ~= nil and t3:find("▼", 1, true) ~= nil, "páginas para ver o que há em cima (7.3: setas sem texto)")
-- nota que ainda não desceu
plug:setSetting("obsidian_note", "Falta.md")
local d4 = VN.pageData(plug)
T.ok(d4.note.missing, "nota ainda não está no Kindle")
T.ok(textsOf(pageView(d4)):find("Sincronizar", 1, true) ~= nil, "explica o que fazer")
-- 7.2: os outros plugins saíram da página Notas
local v5 = pageView({ configured = false, plugins = { xray = { state = "people", list = { {}, {}, {}, {} } },
    study_info = { state = "due", due = 2 }, saved = 3 } })
local t5 = textsOf(v5)
T.ok(t5:find("DOS SEUS PLUGINS", 1, true) == nil, "7.2: sem a seção dos plugins")
T.ok(t5:find("X-Ray", 1, true) == nil and t5:find("Page Scrubber", 1, true) == nil, "7.2: nem X-Ray nem Page Scrubber")
T.eq(hitsOf(v5).plugins, nil, "7.2: nenhum toque para a janela dos plugins")
T.eq(VN.pageData(plug).plugins, nil, "7.2: a página nem calcula o resumo dos plugins")
plug:setSetting("obsidian_note", "Kindle.md")

T.suite("6.6.1: ações da página Notas")
local Panels = require("repouso_panels")
local calls = {}
local saved_fns = {}
for _, k in ipairs({ "showNote", "noteAppend", "noteNew" }) do
    saved_fns[k] = Panels[k]
    Panels[k] = function(_, a) calls[#calls + 1] = k .. ":" .. tostring(a) end
end
local real_sync = plug.syncVaultNow
plug.syncVaultNow = function() calls[#calls + 1] = "sync" end
plug:runAction({ note = "Kindle.md" })
plug:runAction({ note_add = "Kindle.md" })
plug:runAction({ note_new = true })
plug:runAction({ vault_sync = true })
T.eq(table.concat(calls, ","), "showNote:Kindle.md,noteAppend:Kindle.md,noteNew:nil,sync", "cada toque na sua janela")
for k, f in pairs(saved_fns) do Panels[k] = f end
plug.syncVaultNow = real_sync

T.suite("6.6.1: janela da nota e caixas de texto")
writeFile(dir .. "/Kindle.md", table.concat(big, "\n") .. "\n")
S.shown = {}
local pop = Panels.showNote(plug, "Kindle.md")
T.ok(pop ~= nil, "abriu")
T.ok(#pop.pages > 1 and pop.page == #pop.pages, "abre na última página (as anotações recentes)")
local names = {}
for _, b in ipairs(require("repouso_popup").flatButtons(pop.buttons)) do names[#names + 1] = b.text .. (b.close and "*" or "") end
T.eq(table.concat(names, ","), "Anotar*,Editar*,Ligações*,Mais…", "botões (fecham antes do teclado aparecer; 7.3: o resto no Mais…)")
-- Anotar: fecha a nota, pede o texto, grava, reabre a nota e sincroniza
local changed = 0
local real_changed = plug.vaultChanged
plug.vaultChanged = function() changed = changed + 1 end
S.shown = {}
Panels.noteAppend(plug, "Kindle.md", function() Panels.showNote(plug, "Kindle.md") end)
local dlg = S.shown[#S.shown]
T.ok(dlg and dlg.title and dlg.title:find("Kindle", 1, true), "caixa de texto")
dlg.input = "lembrar disto"
dlg.buttons[2][3].callback()
T.ok((readAll(dir .. "/Kindle.md") or ""):find("· lembrar disto\n$") ~= nil, "gravou no fim da nota")
T.eq(changed, 1, "avisou para sincronizar")
local reopened = false
for _, w in ipairs(S.shown) do if w.name == "repouso_popup" and w.title == "Kindle" then reopened = true end end
T.ok(reopened, "a nota abre de novo, já com a anotação")
local Popup = require("repouso_popup")
local since = Popup.sinceClosed()
T.ok(since ~= nil and since < 1, "fechar a caixa conta como janela fechada")
-- Cancelar: não grava e volta para a nota
local before = readAll(dir .. "/Kindle.md")
S.shown = {}
local back = 0
Panels.noteAppend(plug, "Kindle.md", function() back = back + 1 end)
dlg = S.shown[#S.shown]
dlg.input = "não era isso"
dlg.buttons[2][1].callback()
T.eq(readAll(dir .. "/Kindle.md"), before, "cancelar não grava")
T.eq(back, 1, "volta para a nota")
-- Nova nota
S.shown = {}
plug:setSetting("obsidian_note", nil)
Panels.noteNew(plug)
dlg = S.shown[#S.shown]
dlg.input = "Lista de leitura"
dlg.buttons[1][2].callback()
T.ok(readAll(dir .. "/Lista de leitura.md") ~= nil, "criou a nota")
local opened_new = false
for _, w in ipairs(S.shown) do if w.name == "repouso_popup" and w.title == "Lista de leitura" then opened_new = true end end
T.ok(opened_new, "abre a nota criada")
-- Editar: grava o texto inteiro
S.shown = {}
Panels.noteEdit(plug, "Lista de leitura.md")
dlg = S.shown[#S.shown]
T.ok(dlg.fullscreen, "editor em tela cheia")
dlg.input = "# Lista de leitura\n\n- um livro"
T.eq(dlg.buttons[2][2].text, "Excluir", "7.0.4: Excluir no editor")
dlg.buttons[2][3].callback()
T.eq(readAll(dir .. "/Lista de leitura.md"), "# Lista de leitura\n\n- um livro\n", "salvou")
plug.vaultChanged = real_changed
plug:setSetting("obsidian_note", "Kindle.md")

---------------------------------------------------------------------------
T.suite("6.6.1: toque repetido depois de fechar uma janela")
local Screen = require("repouso_screen")
local function fakeScreen()
    local f = setmetatable({}, { __index = Screen })
    f.plugin, f.mode, f.static = plug, "standby", false
    return f
end
local closed_reason
local real_close = Screen.onCloseWidget
Screen.onCloseWidget = function(self) closed_reason = self._close_reason end
local scr = fakeScreen()
Popup.markClosed("teste")
closed_reason = nil
T.ok(scr:onTapClose(nil, { pos = { x = 5, y = 5 } }), "toque tratado")
T.eq(closed_reason, nil, "logo depois de fechar uma janela: o painel fica")
T.ok(tostring(plug.diag.last_tap):find("ignorado", 1, true) ~= nil, "anotado no diagnóstico")
-- 6.6.2: só com "fechar com um toque fora" ligado o toque fora fecha
plug:setSetting("panel_tap_close", true)
Popup.last_closed = Popup.now() - 3
scr = fakeScreen()
scr:onTapClose(nil, { pos = { x = 5, y = 5 } })
T.ok(closed_reason ~= nil and closed_reason:find("depois de fechar uma janela (teste)", 1, true) ~= nil,
    "depois: fecha e anota quanto tempo depois (" .. tostring(closed_reason) .. ")")
Popup.last_closed = Popup.now() - 60
scr = fakeScreen()
closed_reason = nil
scr:onTapClose(nil, { pos = { x = 5, y = 5 } })
T.eq(closed_reason, "toque fora das áreas", "bem depois: o motivo de sempre")
plug:setSetting("panel_tap_close", nil)
Screen.onCloseWidget = real_close
-- a janela anota como fechou
local span = require("ui/widget/verticalspan")
local p2 = Popup:new{ title = "x", content = span:new{ width = 1 } }
p2:close("botão Fechar")
local _, how = Popup.sinceClosed()
T.eq(how, "botão Fechar", "como a janela fechou")
p2 = Popup:new{ title = "x", content = span:new{ width = 1 } }
p2:onTapOutside(nil, { pos = { x = -10, y = -10 } })
_, how = Popup.sinceClosed()
T.ok(how == "toque fora" or how == "pelo Repouso", "toque fora do cartão (" .. tostring(how) .. ")")

---------------------------------------------------------------------------
T.suite("6.6.1: uma sincronização do cofre por vez")
T.ok(not Dashboard.vaultBusy(), "livre")
Dashboard._vault_running = os.time()
T.ok(Dashboard.vaultBusy(), "ocupado")
local Http = require("repouso_http")
local real_request = Http.request
local reqs = 0
Http.request = function(url, opts) reqs = reqs + 1; return dav.request(url, opts) end
plug:setSetting("bg_downloads", false)
local done = false
plug:download(false, "vault", false, function() done = true end)
for _ = 1, 10 do S.runScheduled() end
T.ok(done, "terminou")
T.eq(reqs, 0, "com outra rodando, não começa outra")
T.ok(Dashboard._vault_again == true, "fica para depois")
Dashboard._vault_running = os.time() - 400
T.ok(not Dashboard.vaultBusy(), "marca velha (processo que morreu) não trava")
Dashboard._vault_running, Dashboard._vault_again = nil, nil
done = false
plug:download(false, "vault", false, function() done = true end)
for _ = 1, 20 do S.runScheduled() end
T.ok(done and reqs > 0, "livre: sincroniza")
T.eq(Dashboard._vault_running, nil, "terminou: livre de novo")
Http.request = real_request
Mindwtr.cloudServers = real_servers

T.suite("6.6.1: menu: escolher a pasta ou uma nota")
local real_list = Mindwtr.listFolder
Mindwtr.listFolder = function() return { "Sub" }, false, false, { "Kindle.md", "a: b.md" } end
local picked = {}
local use = function(f, n) picked[#picked + 1] = tostring(f) .. "|" .. tostring(n) end
S.shown = {}
plug:browseMindwtrFolder({ name = "Koofr", address = "https://dav.test/dav/Koofr" }, "/Notas", nil, nil, use)
local chooser = S.shown[#S.shown]
local labels = {}
for _, row in ipairs(chooser and chooser.buttons or {}) do
    for _, b in ipairs(row) do labels[#labels + 1] = b.text end
end
local all = table.concat(labels, "|")
T.ok(all:find("Usar a pasta inteira", 1, true) ~= nil, "a pasta inteira")
T.ok(all:find("Sub/", 1, true) ~= nil, "as subpastas")
T.ok(all:find("Só a nota: Kindle.md", 1, true) ~= nil, "as notas")
T.ok(not all:find("a: b.md", 1, true), "nota com nome que o Kindle não aceita fica de fora")
for _, row in ipairs(chooser.buttons) do
    for _, b in ipairs(row) do if b.text == "Só a nota: Kindle.md" then b.callback() end end
end
T.eq(picked[1], "/Notas|Kindle.md", "escolher a nota passa a pasta e a nota")
-- digitando o caminho
S.shown = {}
plug:mindwtrFolderDialog({ name = "Koofr" }, "/Notas", nil, nil, use)
local dlg2 = S.shown[#S.shown]
dlg2.input = "/Notas/Diário.md"
dlg2.buttons[1][2].callback()
T.eq(picked[2], "/Notas|Diário.md", "caminho terminado em .md: uma nota")
S.shown = {}
plug:mindwtrFolderDialog({ name = "Koofr" }, "/", nil, nil, use)
dlg2 = S.shown[#S.shown]
dlg2.input = "/Raiz.md"
dlg2.buttons[1][2].callback()
T.eq(picked[3], "/|Raiz.md", "nota na raiz")
S.shown = {}
plug:mindwtrFolderDialog({ name = "Koofr" }, "/", nil, nil, use)
dlg2 = S.shown[#S.shown]
dlg2.input = "/Obsidian/"
dlg2.buttons[1][2].callback()
T.eq(picked[4], "/Obsidian/|nil", "pasta: a pasta inteira")
Mindwtr.listFolder = real_list
plug:useVaultCloud({ name = "Koofr", address = "https://dav.test/dav/Koofr" }, "/Notas", nil, "Kindle.md")
S.runScheduled()
T.eq(plug:getSetting("obsidian_note"), "Kindle.md", "nota guardada")
T.eq(plug:vaultRemoteText(), "/Notas/Kindle.md", "e mostrada no menu")
plug:useVaultCloud({ name = "Koofr", address = "https://dav.test/dav/Koofr" }, "/Notas")
T.eq(plug:getSetting("obsidian_note"), nil, "pasta inteira: sem nota")

T.suite("6.6.1: menu: parar a sincronização esquece a nota")
plug:setSetting("obsidian_note", "Kindle.md")
if plug.stopVaultSync then
    pcall(plug.stopVaultSync, plug)
    S.runScheduled()
    T.eq(plug:getSetting("obsidian_note"), nil, "nota esquecida")
else
    T.ok(false, "stopVaultSync existe")
end
local keys = table.concat(Dashboard.exportKeys(), ",")
T.ok(keys:find("obsidian_note", 1, true) ~= nil, "a nota vai no arquivo de configurações")

---------------------------------------------------------------------------
T.suite("6.6.1: atualização não regrava arquivos iguais")
local Updater = require("repouso_updater")
local ud = root .. "/plugin"
lfs.mkdir(ud)
lfs.mkdir(ud .. "/.update")
writeFile(ud .. "/igual.lua", "return 1")
writeFile(ud .. "/muda.lua", "return 1")
writeFile(ud .. "/.update/igual.lua", "return 1")
writeFile(ud .. "/.update/muda.lua", "return 2")
lfs.touch(ud .. "/igual.lua", 1000000000)
local ok_a, n_a, changed_a = Updater.applyStaged(ud, lfs, { "igual.lua", "muda.lua" })
T.ok(ok_a, "trocou")
T.eq(n_a, 2, "dois arquivos na lista")
T.eq(changed_a, 1, "só um gravado")
T.eq(lfs.attributes(ud .. "/igual.lua", "modification"), 1000000000, "o igual nem foi tocado")
T.eq(readAll(ud .. "/muda.lua"), "return 2", "o diferente foi trocado")
T.eq(lfs.attributes(ud .. "/.update", "mode"), nil, "pasta temporária apagada")
T.ok(type(Updater.flush(ud, { "icons/a.svg", "b.lua" })) == "number", "gravar no cartão não falha sem o KOReader")

---------------------------------------------------------------------------
T.suite("7.0.3: uma nota só e as tarefas do TaskNotes")
do
    local tdir = root .. "/KindleTN"
    local tdav = fakeDav("/dav/Koofr/Cofre")
    tdav.put("Anotações.md", "# Anotações\n")
    tdav.put("Outra.md", "# Outra\n")
    tdav.put("Diário/2026-12-15.md", "dia\n")
    tdav.put(".obsidian/plugins/tasknotes/data.json", '{"tasksFolder":"Tarefas"}')
    tdav.put(".obsidian/plugins/outro/data.json", "{}")
    tdav.put(".obsidian/workspace.json", "{}")
    tdav.put("Tarefas/Comprar pão.md", "---\nstatus: open\ntags:\n  - task\n---\n")
    tdav.put("Tarefas/Sub/Ligar.md", "---\nstatus: open\ntags:\n  - task\n---\n")
    local tcfg = { address = "https://dav.test/dav/Koofr", folder = "/Cofre", user = "u", pass = "p", dir = tdir,
        manifest = root .. "/estado_tn.lua", only = "Anotações.md",
        extra = { ".obsidian/plugins/tasknotes", "Tarefas" } }
    local r = Vault.sync(tcfg, tdav)
    T.ok(r ~= nil, "sincronizou")
    T.eq(r and r.down, 4, "a nota, a configuração do TaskNotes e as duas tarefas (com subpastas)")
    T.ok(readAll(tdir .. "/.obsidian/plugins/tasknotes/data.json") ~= nil, "a configuração do TaskNotes")
    T.ok(readAll(tdir .. "/Tarefas/Sub/Ligar.md") ~= nil, "a tarefa da subpasta")
    T.eq(readAll(tdir .. "/Outra.md"), nil, "o resto do cofre fica no servidor")
    T.eq(readAll(tdir .. "/Diário/2026-12-15.md"), nil, "nem as outras pastas")
    T.eq(readAll(tdir .. "/.obsidian/plugins/outro/data.json"), nil, "nem a configuração de outros plugins")
    -- Feita no Kindle sobe para o servidor
    local TN = require("repouso_tasknotes")
    T.eq(table.concat(TN.syncDirs(tdir), ","), ".obsidian/plugins/tasknotes,Tarefas", "a pasta vem da configuração copiada")
    T.ok(TN.complete(tdir, "Tarefas/Comprar pão.md"), "Feita no Kindle")
    r = Vault.sync(tcfg, tdav)
    T.eq(r.up, 1, "subiu")
    T.ok(tdav.files["Tarefas/Comprar pão.md"].body:find("status: done", 1, true) ~= nil, "no servidor")
    T.eq(tdav.files["Outra.md"].body, "# Outra\n", "o resto intocado")
end

rmrf(root)
