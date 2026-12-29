-- 7.31: the game catalog, the queries (Dataview and Bases) and the graph were removed.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Games = require("repouso_games")
local Markdown = require("repouso_markdown")
local Nav = require("repouso_vaultnav")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local Updater = require("repouso_updater")
local Vault = require("repouso_vault")
local I18n = require("repouso_i18n")
local lfs = require("libs/libkoreader-lfs")

local ROOT = TESTDIR .. "/tira"
os.execute("rm -rf '" .. ROOT .. "'; mkdir -p '" .. ROOT .. "'")
local function exists(p) return lfs.attributes(p, "mode") ~= nil end
local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function write(p, s)
    os.execute("mkdir -p '" .. p:match("^(.*)/") .. "'")
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

T.suite("7.31: nada chama o que saiu")
local GONE = { "repouso_gamecat", "repouso_gamecat_ui", "repouso_gamestore", "repouso_graph", "repouso_query", "repouso_query_base" }
local code = {}
for _, d in ipairs({ "lib", "bookshelf_modules" }) do
    for n in lfs.dir(d) do if n:match("%.lua$") and n ~= "repouso_updater.lua" then code[#code + 1] = read(d .. "/" .. n) end end
end
code = table.concat(code, "\n") .. read("main.lua")
for _, m in ipairs(GONE) do
    T.ok(not exists("lib/" .. m .. ".lua") and not code:find('"' .. m .. '"', 1, true), m)
end
for _, f in ipairs({ "noteGraph", "graphList", "showBase", "Index%.hubs", "Index%.neighbors", "codeload" }) do T.ok(not code:find(f), f) end

T.suite("7.31: atualizar e voltar à versão anterior")
local dir = ROOT .. "/repouso.koplugin"
for _, m in ipairs(GONE) do write(dir .. "/lib/" .. m .. ".lua", "return 1") end
write(dir .. "/lib/repouso_games.lua", "return 1")
write(dir .. "/main.lua", "return 1"); write(dir .. "/_meta.lua", 'return { version = "7.30.0" }')
T.ok(Updater.backup(dir, lfs), "a 7.30 fica guardada")
Updater.removeRetired(dir)
local left = 0
for _, m in ipairs(GONE) do if exists(dir .. "/lib/" .. m .. ".lua") then left = left + 1 end end
T.ok(left == 0 and exists(dir .. "/lib/repouso_games.lua"), "ao abrir a 7.31, os que saíram somem da pasta")
write(dir .. "/_meta.lua", 'return { version = "7.31.0" }')
T.eq((Updater.restore(dir, lfs)), "7.30.0", "voltar")
for _, m in ipairs(GONE) do if exists(dir .. "/lib/" .. m .. ".lua") then left = left + 1 end end
T.eq(left, #GONE, "traz todos de volta")

T.suite("7.31: Jogos, com e sem o Storefront")
local opened = 0
local function mod(id, text, desc) return { path = "plugins/" .. id .. ".koplugin", description = desc,
    addToMainMenu = function(_, m) m[id] = { text = text, callback = function() opened = opened + 1 end } end } end
local set = { solitaire = mod("solitaire", "Solitaire"), merchant = mod("merchant", "Merchant"), hex = mod("hex", "Hex"),
    cave = mod("cave", "Cave", "A chess game") }
local function button(w, action) for _, b in ipairs(w.buttons) do if b.action == action then return b end end end
local function names(w) local o = {}; for i, it in ipairs(w.items) do o[i] = it.text .. "=" .. it.draw end return table.concat(o, "|") end
local l = Games.show(plug, set)
T.eq(names(l), "Sudoku=numeros|Tabela de Schulte=numeros|Cave=boardgames|Hex=boardgames|Mercador=merchant|Paciência=solitaire",
    "os instalados continuam, com nome e desenho")
for _, it in ipairs(l.items) do T.ok(exists("icons/jogo_" .. it.draw .. ".svg"), "desenho " .. it.draw) end
l:play(6); T.eq(opened, 1, "e abrem")
T.ok(not button(l, "store") and not button(l, "catalog"), "sem o Storefront, nenhum botão a mais")
set.storefront = mod("storefront", "Storefront")
for _, sz in ipairs({ { 600, 800 }, { 800, 600 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = sz[1], sz[2]
    for _, lang in ipairs({ "en", "es", "pt" }) do
        I18n.setLanguage(lang)
        l = Games.show(plug, set)
        local b = button(l, "store")
        T.ok(b and b.h >= 54 and b.x + b.w <= l.dimen.w and b.y + b.h <= button(l, "back").y and l.bottom <= b.y, "o botão, " .. sz[1] .. " " .. lang)
        l:press("pick"); T.ok(not button(l, "store"), "não em Mostrar na lista")
    end
end
S.screen_w, S.screen_h = nil, nil
opened = 0; l = Games.show(plug, set)
T.eq(button(l, "store").label, "Mais jogos no Storefront ›", "o nome")
l:press("store"); T.ok(opened == 1 and not l.closed, "abre a tela dele, com a lista embaixo")
set.storefront.addToMainMenu = function() error("defeito") end
S.infos = {}; T.ok(pcall(l.press, l, "store"), "um Storefront com defeito não derruba a tela")
-- 7.30 still in memory, with this list: three values
local old = require("repouso_gamelist").open(plug, function() return { { text = "Hex", draw = "outros", open = function() end } }, {}, false end)
T.ok(#old.items == 1 and #old.buttons == 1, "antes de reiniciar: a lista abre")

T.suite("7.31: a consulta do Obsidian numa nota")
local LINE = "Consulta do Obsidian: abra no computador"
local NOTE = "---\ntags: [a]\n---\n# Painel\n- [ ] antes\n```dataview\nTABLE segredo FROM \"X\"\n```\n- [ ] meio\n~~~ dataviewjs\ndv.segredo()\n~~~\n"
    .. "```base\nfilters: segredo\n```\n![[Tarefas.base#Ativos]]\n> [!info] Quadro\n> ```dataview\n> LIST segredo\n> ```\n> fim\n\n- [ ] depois\n```lua\nprint(1)\n```\n"
local n, all, lines = 0, {}, {}
for i, b in ipairs(Markdown.blocks(require("repouso_vaultnotes").body(NOTE))) do
    all[i] = Markdown.plain(b)
    if all[i]:find(LINE, 1, true) then n = n + 1 end
    if b.kind == "task" then lines[#lines + 1] = b.line end
end
all = table.concat(all, "\n")
T.eq(n, 5, "cada consulta vira a linha (também a tabela incorporada e dentro de um aviso)")
T.ok(not all:find("segredo", 1, true) and all:find("print(1)", 1, true) and all:find("Quadro: " .. LINE .. "\nfim", 1, true), "sem o código dela; os outros blocos ficam")
T.eq(table.concat(lines, ","), "2,6,20", "as caixas continuam na linha certa")
T.eq(Markdown.blocks("```base64\nabc\n```")[1].kind, "code", "base64 não é consulta")
T.eq(Markdown.plain(Markdown.blocks("```dataview\nLIST")[1]), LINE, "sem fechar, idem")
for lang, want in pairs({ en = "Obsidian query: open it on your computer", es = "Consulta de Obsidian: ábrela en el ordenador" }) do
    I18n.setLanguage(lang); T.eq(Markdown.queryText(), want, lang)
end
I18n.setLanguage("pt")

T.suite("7.31: a nota na janela e no arquivo")
local vdir = ROOT .. "/cofre"
write(vdir .. "/Painel.md", NOTE); write(vdir .. "/Outra.md", "Leva a [[Painel]].\n[[Tarefas.base]]\n"); write(vdir .. "/Tarefas.base", "views:\n  - name: segredo\n")
plug:setSetting("obsidian_vault", vdir); plug:setSetting("obsidian_note", nil); plug:setSetting("obsidian_cloud", nil)
plug:setSetting("notes_pinned", { "Tarefas.base", "Outra.md" })
Nav.invalidate()
T.ok(Nav.index(vdir)["Painel.md"] and not Nav.index(vdir)["Tarefas.base"], "o .base não aparece nas notas")
T.eq(#Nav.existing(Nav.index(vdir), plug:getSetting("notes_pinned")), 1, "nem entre as fixadas de antes")
local function tapOn(pop, needle)
    local function has(w, seen)
        if type(w) ~= "table" or seen[w] then return false end
        seen[w] = true
        if type(w.text) == "string" and w.text:find(needle, 1, true) then return true end
        for _, ch in ipairs(w) do if has(ch, seen) then return true end end
        return false
    end
    for _, page in ipairs(pop.pages) do
        local stack = { page }
        while #stack > 0 do
            local w = table.remove(stack)
            if type(w) == "table" then
                if w.tap_callback and has(w, {}) then w.tap_callback(); return true end
                for _, ch in ipairs(w) do stack[#stack + 1] = ch end
            end
        end
    end
end
local pop = Panels.showNote(plug, "Painel.md")
T.ok(tapOn(pop, "depois"), "toca na caixa depois das consultas")
T.eq(read(vdir .. "/Painel.md"), (NOTE:gsub("%[ %] depois", "[x] depois")), "no arquivo só a caixa muda: a consulta fica como estava")
local acts = {}
for _, b in ipairs(Popup.allActions(S.shown[#S.shown].buttons)) do acts[b.text] = b end
T.ok(acts["Ligações"] and not acts["Grafo"], "Ligações fica; Grafo não")
acts["Ligações"].callback(); T.ok(tapOn(S.shown[#S.shown], "Outra"), "e mostra quem leva a esta")
local edited
local dialog0 = package.loaded["ui/widget/inputdialog"]
package.loaded["ui/widget/inputdialog"] = { new = function(_, o) edited = o; o.getInputText = function(s) return s.input end; o.onShowKeyboard = function() end; return o end }
Panels.noteEdit(plug, "Painel.md", function() end)
package.loaded["ui/widget/inputdialog"] = dialog0
T.ok(edited and edited.input:find("TABLE segredo FROM", 1, true), "Editar mostra o texto inteiro, com a consulta")
local before = read(vdir .. "/Painel.md")
for _, r in ipairs(edited.buttons) do for _, b in ipairs(r) do if b.text == "Salvar" then b.callback() end end end
T.eq(read(vdir .. "/Painel.md"), before, "e Salvar grava igual")

T.suite("7.31: índice das notas")
local Index = require("repouso_vaultindex")
write(ROOT .. "/idx.lua", 'return {version=1,fold=1,dir="' .. vdir .. '",notes={\n["Tarefas.base"]={mtime=1,size=1,links={},out={},unresolved={"X"},tags={"t"},aliases={}},\n}}\n')
T.ok(Index.load(ROOT .. "/idx.lua", true), "o de antes é lido")
Index.update(vdir, Nav.index(vdir), { max_secs = 30 })
local idx = read(ROOT .. "/idx.lua")
T.ok(idx:find("Painel.md", 1, true) and not idx:find("base\"]", 1, true) and not idx:find("unresolved", 1, true), "sai o .base e o que era do grafo")
T.eq(table.concat(Index.backlinks("Painel.md"), ","), "Outra.md", "as ligações de volta ficam")

T.suite("7.31: o .base e a sincronização")
-- a fake server: files, versions and everything asked of it
local function server(files)
    local s = { files = files, asked = {} }
    function s.request(url, o)
        local rel = (url:match("^https://dav%.example/dav/V/?(.-)/?$") or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
        local m = o and o.method or "GET"
        if m ~= "PROPFIND" then s.asked[#s.asked + 1] = m .. " " .. rel end
        if m == "PROPFIND" then
            local out = { "<d:multistatus><d:response><d:href>/dav/V/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>" }
            for r, body in pairs(files) do
                if rel == "" or rel == r then
                    out[#out + 1] = "<d:response><d:href>/dav/V/" .. r .. "</d:href><d:propstat><d:prop><d:resourcetype/><d:getetag>\"" .. #body .. body:sub(1, 3)
                        .. "\"</d:getetag><d:getcontentlength>" .. #body .. "</d:getcontentlength></d:prop></d:propstat></d:response>"
                end
            end
            return table.concat(out) .. "</d:multistatus>", nil, 207
        elseif m == "PUT" then files[rel] = o.body; return "", nil, 201, { etag = '"' .. #o.body .. o.body:sub(1, 3) .. '"' }
        elseif m == "DELETE" then files[rel] = nil; return "", nil, 204
        elseif m == "MKCOL" then return "", nil, 201 end
        if files[rel] then return files[rel], nil, 200 end
        return nil, "HTTP 404", 404
    end
    return s
end
local kin = ROOT .. "/kindle"
local remote, man, texts = {}, { "return {key=\"https://dav.example/dav|V\",files={\n" }, {}
local function known(rel, body, here, there)
    if there then remote[rel] = body end
    if here then write(kin .. "/" .. rel, body); texts[rel] = body end
    local a = lfs.attributes(kin .. "/" .. rel)
    man[#man + 1] = string.format("[%q]={sig=%q,lmtime=%d,lsize=%d},\n", rel, Vault.sig({ etag = '"' .. #body .. body:sub(1, 3) .. '"' }), a and a.modification or 0, #body)
end
known("Nota.md", "nota\n", true, true)
known("Igual.base", "views: 1\n", true, true)
known("SoNoServidor.base", "views: 22\n", false, true) -- deleted on the Kindle from outside
known("SoNoKindle.base", "views: 333\n", true, false) -- deleted on the server
for i = 1, 30 do known("b" .. i .. ".base", "views: x" .. i .. "\n", true, true) end
remote["Novo.base"] = "views: novo\n"
write(kin .. "/Igual.base", "mudado aqui\n"); texts["Igual.base"] = "mudado aqui\n"
write(ROOT .. "/man.lua", table.concat(man) .. "}}\n")
write(ROOT .. "/del.txt", "SoNoServidor.base\n")
local srv = server(remote)
local server0 = {}
for r, b in pairs(remote) do server0[r] = b end
local conf = { address = "https://dav.example/dav", folder = "V", dir = kin, manifest = ROOT .. "/man.lua", deletes = ROOT .. "/del.txt", user = "u", pass = "p" }
for round = 1, 3 do
    local res, err = Vault.sync(conf, srv)
    T.ok(res and #res.errors == 0 and not res.held and res.down + res.up + res.removed + res.deleted + res.conflicts == 0,
        "rodada " .. round .. ": nada a fazer, nada segurado " .. tostring(err))
end
T.eq(#srv.asked, 0, "nenhum pedido de baixar, enviar ou excluir (" .. table.concat(srv.asked, ", ") .. ")")
local same = true
for r, b in pairs(server0) do same = same and srv.files[r] == b end
for r in pairs(srv.files) do same = same and server0[r] ~= nil end
T.ok(same, "o servidor fica byte a byte como estava")
same = true
for r, b in pairs(texts) do same = same and read(kin .. "/" .. r) == b end
T.ok(same and not exists(kin .. "/Novo.base"), "as cópias que já estavam no Kindle também; as novas não vêm")
T.ok(not read(ROOT .. "/man.lua"):find(".base", 1, true) and read(ROOT .. "/man.lua"):find("Nota.md", 1, true), "o guardado só tem as notas")
write(kin .. "/Nota.md", "nota mudada\n"); os.execute("touch -d '+5 seconds' '" .. kin .. "/Nota.md'")
Vault.sync(conf, srv)
T.eq(srv.files["Nota.md"], "nota mudada\n", "e as notas continuam indo")
T.ok(srv.files["b1.base"] and srv.files["SoNoServidor.base"], "com os .base no lugar")

T.suite("7.31: as imagens do catálogo saem do cache")
write(ROOT .. "/ics/.cache/jogo_solitaire_9f95960.png", "x"); write(ROOT .. "/ics/.cache/atividade.txt", "x")
local CS = require("repouso_calendarstore")
if CS.cacheDir(ROOT .. "/ics") ~= ROOT .. "/ics/.cache" then write(CS.cacheDir(ROOT .. "/ics") .. "/jogo_solitaire_9f95960.png", "x") end
CS.trimCache(ROOT .. "/ics", {}, os.time())
T.ok(not exists(CS.cacheDir(ROOT .. "/ics") .. "/jogo_solitaire_9f95960.png") and exists(ROOT .. "/ics/.cache/atividade.txt"), "só elas")
return T
