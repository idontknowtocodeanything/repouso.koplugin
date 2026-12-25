-- 7.0.4: Cover, Almanac and Calm with their layout on the panel; the vault root
-- found by the .obsidian folder (TaskNotes with the note in a subfolder);
-- deleting a note (on the Kindle and on the server).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Vault = require("repouso_vault")
local VN = require("repouso_vaultnotes")
local TN = require("repouso_tasknotes")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function at(h) return os.time{ year = 2026, month = 12, day = 15, hour = h, min = 10 } end
local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return table.concat(acc, "\n")
end

---------------------------------------------------------------------------
T.suite("7.0.4: Capa, Almanaque e Calmo no painel")
plug:applyMode("full", at(10), "lock")
for _, case in ipairs({ { "cover", "cover" }, { "almanac", "sheet" }, { "calm", "quote" }, { "full", nil }, { "reading", nil } }) do
    plug:applyMode(case[1], at(10), "panel")
    T.eq(plug:panelTemplate(at(10)), case[2], "modelo do painel no modo " .. case[1])
    local ctx = plug:buildContext("standby")
    T.eq(ctx.template, case[2], "o painel recebe o modelo (" .. case[1] .. ")")
    ctx.pages, ctx.page = V.PAGES, "today"
    local ok, view = pcall(V.build, ctx)
    T.ok(ok, "página Hoje monta (" .. case[1] .. "): " .. tostring(not ok and view or ""))
    if ok then T.ok(textsOf(view):find("Semana", 1, true) ~= nil, "as abas continuam embaixo (" .. case[1] .. ")") end
    ctx.page = "week"
    T.ok((pcall(V.build, ctx)), "as outras páginas continuam as de sempre (" .. case[1] .. ")")
end
plug:applyMode("almanac", at(10), "panel")
local actx = plug:buildContext("standby")
T.eq(type(actx.almanac), "table", "o Dia do painel tem os dados do sol e da lua (7.8)")
T.eq(actx.locked_clock, "clock", "no painel aberto, a hora de agora (não \"bloqueado às\")")
local lctx = plug:buildContext("screensaver")
T.eq(lctx.template, plug:lockTemplate(), "a tela de descanso segue o modo dela")
plug:applyMode("full", at(10))

---------------------------------------------------------------------------
-- a fake WebDAV server, from the account root
local function fakeDav()
    local base_path = "/dav/Koofr"
    local dav = { files = {}, log = {}, n = 0 }
    local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
    local function encode(s) return (s:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
    function dav.put(rel, body) dav.n = dav.n + 1; dav.files[rel] = { body = body, etag = "e" .. dav.n } end
    local function relOf(url)
        local path = decode(url:match("^%a+://[^/]*(.*)$") or url):gsub("/+$", "")
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
    end
    local function entry(rel, is_dir, f)
        local href = encode(base_path .. (rel ~= "" and ("/" .. rel) or "")) .. (is_dir and "/" or "")
        if is_dir then
            return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>"
        end
        return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop><D:resourcetype/><D:getetag>\"" .. f.etag
            .. "\"</D:getetag><D:getcontentlength>" .. #f.body .. "</D:getcontentlength></D:prop></D:propstat></D:response>"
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
            return "", nil, 201
        elseif method == "DELETE" then
            if not dav.files[rel] then return nil, "HTTP 404", 404 end
            dav.files[rel] = nil
            return "", nil, 204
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
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function writeAll(p, s)
    os.execute("mkdir -p '" .. p:match("^(.*)/[^/]+$") .. "'")
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local root = (os.getenv("TESTDIR") or "/tmp") .. "/v704"
os.execute("rm -rf '" .. root .. "'")
local now = os.time{ year = 2026, month = 12, day = 15, hour = 10 }

---------------------------------------------------------------------------
T.suite("7.0.4: a raiz do cofre (nota numa subpasta, TaskNotes)")
local dav = fakeDav()
dav.put("Cofre/.obsidian/plugins/tasknotes/data.json", '{"tasksFolder":"Tarefas","taskTag":"task"}')
dav.put("Cofre/.obsidian/app.json", "{}")
dav.put("Cofre/Tarefas/Ler o capítulo.md", "---\nstatus: open\ndue: 2026-12-15\ntags:\n  - task\n---\n")
dav.put("Cofre/Tarefas/Feita.md", "---\nstatus: done\ndue: 2026-12-15\ntags:\n  - task\n---\n")
dav.put("Cofre/Diário/Kindle.md", "# Kindle\n\n- 10:00 · primeira\n")
dav.put("Cofre/Diário/Outra.md", "outra\n")
dav.put("Cofre/Livros/Algum.md", "algum\n")
local dir = root .. "/copia"
-- the earlier copy (6.6.1–7.0.3): the note directly in the Kindle folder
writeAll(dir .. "/Kindle.md", "# Kindle\n\n- 10:00 · primeira\n")
local c = { address = "https://dav.test/dav/Koofr", folder = "/Cofre/Diário", only = "Kindle.md", user = "u", pass = "p",
    dir = dir, manifest = root .. "/estado.lua", deletes = root .. "/excluir.lua" }
local moved = Vault.adoptRoot(c, nil, dav)
T.ok(moved ~= nil and moved.folder == "/Cofre", "achou a raiz pela pasta .obsidian: " .. tostring(moved and moved.folder))
T.eq(moved and moved.only, "Diário/Kindle.md", "a nota passa a ter o caminho dentro do cofre")
T.eq(c.folder, "/Cofre", "sincroniza a partir da raiz")
T.eq(readAll(dir .. "/Diário/Kindle.md"), "# Kindle\n\n- 10:00 · primeira\n", "a cópia da nota foi para o caminho novo")
T.eq(readAll(dir .. "/Kindle.md"), nil, "e saiu do antigo")
dav.log = {}
T.eq(Vault.adoptRoot(c, moved.checked, dav), nil, "já conferido: não pergunta de novo")
T.eq(dav.count("PROPFIND"), 0, "nada pedido ao servidor")
c.extra = TN.syncDirs(dir)
local res, err = Vault.sync(c, dav)
T.ok(res ~= nil, "sincronizou: " .. tostring(err))
T.eq(res and res.conflicts, 0, "a nota movida bate com a do servidor (sem cópia dupla)")
T.ok(readAll(dir .. "/.obsidian/plugins/tasknotes/data.json") ~= nil, "a configuração do TaskNotes chegou")
T.eq(readAll(dir .. "/Diário/Outra.md"), nil, "as outras notas ficam no servidor")
T.eq(readAll(dir .. "/Livros/Algum.md"), nil, "e as outras pastas também")
-- the second sync already knows the tasks folder (the configured one)
c.extra = TN.syncDirs(dir)
T.eq(c.extra[2], "Tarefas", "a pasta das tarefas vem da configuração")
res = Vault.sync(c, dav)
T.ok(res ~= nil and #res.errors == 0, "segunda sincronização sem erros")
T.ok(readAll(dir .. "/Tarefas/Ler o capítulo.md") ~= nil, "as tarefas chegaram")
local sel = TN.pageSel(dir, now)
T.eq(sel.today[1] and sel.today[1].title, "Ler o capítulo", "a página Tarefas lê o TaskNotes")
T.eq(#sel.today, 1, "a feita fica de fora")
T.ok(not sel.missing, "sem o aviso de falta")
-- a jot on the Kindle goes up to the right subfolder
T.ok(VN.append(dir, "Diário/Kindle.md", "do Kindle", now), "anotou")
Vault.sync(c, dav)
T.ok(dav.files["Cofre/Diário/Kindle.md"].body:find("do Kindle", 1, true) ~= nil, "subiu para Cofre/Diário/Kindle.md")
-- without a .obsidian folder anywhere: stays as it is
local dav2 = fakeDav()
dav2.put("Notas/Kindle.md", "x\n")
local c2 = { address = "https://dav.test/dav/Koofr", folder = "/Notas", only = "Kindle.md", dir = root .. "/c2" }
local m2 = Vault.adoptRoot(c2, nil, dav2)
T.ok(m2 ~= nil and m2.folder == nil and m2.checked ~= nil, "sem raiz: só anota que conferiu")
T.eq(c2.folder, "/Notas", "a pasta continua a mesma")
-- the root already chosen: nothing changes
local c3 = { address = "https://dav.test/dav/Koofr", folder = "/Cofre", only = "Diário/Kindle.md", dir = root .. "/c3" }
local m3 = Vault.adoptRoot(c3, nil, dav)
T.ok(m3 ~= nil and m3.folder == nil, "nota já a partir da raiz: nada muda")
-- TaskNotes chosen before the folder arrives: the page warns
local empty = TN.pageSel(root .. "/nada", now)
T.ok(empty and empty.missing, "sem a pasta: página vazia com o aviso")
local ectx = plug:buildContext("standby")
ectx.pages, ectx.page, ectx.task_list, ectx.task_source = V.PAGES, "tasks", empty, "tasknotes"
T.ok(textsOf(V.build(ectx)):find(".obsidian", 1, true) ~= nil, "o aviso explica a pasta do cofre")

---------------------------------------------------------------------------
T.suite("7.0.4: excluir uma nota")
local dav3 = fakeDav()
dav3.put("Cofre/Ideias.md", "ideias\n")
dav3.put("Cofre/Rascunho.md", "rascunho\n")
dav3.put("Cofre/Mudou lá.md", "v1\n")
local d3 = root .. "/pasta"
local c4 = { address = "https://dav.test/dav/Koofr", folder = "/Cofre", dir = d3, manifest = root .. "/estado4.lua",
    deletes = root .. "/excluir4.lua" }
Vault.sync(c4, dav3)
T.ok(readAll(d3 .. "/Ideias.md") ~= nil, "cópia feita")
T.ok(VN.remove(d3, "Ideias.md", c4.deletes), "excluiu")
T.eq(readAll(d3 .. "/Ideias.md"), nil, "saiu do Kindle")
T.eq(Vault.loadDeletes(c4.deletes)[1], "Ideias.md", "na lista do que sai do servidor")
VN.remove(d3, "Mudou lá.md", c4.deletes)
dav3.put("Cofre/Mudou lá.md", "v2 do Obsidian\n")
res = Vault.sync(c4, dav3)
T.eq(dav3.files["Cofre/Ideias.md"], nil, "saiu do servidor")
T.eq(res.deleted, 1, "uma excluída lá")
T.ok(Vault.summary(res):find("1 excluída no servidor", 1, true) ~= nil, "o resumo conta")
T.eq(readAll(d3 .. "/Ideias.md"), nil, "e não volta")
T.eq(readAll(d3 .. "/Mudou lá.md"), "v2 do Obsidian\n", "mudou no Obsidian antes: a versão de lá volta")
T.ok(dav3.files["Cofre/Rascunho.md"] ~= nil, "as outras ficam")
T.eq(#Vault.loadDeletes(c4.deletes), 0, "lista vazia")
T.eq(readAll(c4.deletes), nil, "e o arquivo some")
res = Vault.sync(c4, dav3)
T.eq(res.down + res.up + res.deleted, 0, "a seguinte: em dia")
-- server down: the deletion waits for the next one
VN.remove(d3, "Rascunho.md", c4.deletes)
local real = dav3.request
dav3.request = function(url, opts)
    if opts.method == "DELETE" then return nil, "sem rede", nil end
    return real(url, opts)
end
res = Vault.sync(c4, dav3)
T.ok(#res.errors == 1, "falhou e avisa")
T.eq(Vault.loadDeletes(c4.deletes)[1], "Rascunho.md", "continua na lista")
T.eq(readAll(d3 .. "/Rascunho.md"), nil, "e não volta para o Kindle enquanto espera")
dav3.request = real
res = Vault.sync(c4, dav3)
T.eq(res.deleted, 1, "na próxima, sai")
T.eq(VN.remove(d3, "../fora.md", c4.deletes), nil, "caminho para fora: recusa")

T.suite("7.0.4: excluir pela página Notas")
local d5 = root .. "/so_kindle"
writeAll(d5 .. "/Lista.md", "# Lista\n")
plug:setSetting("obsidian_vault", d5)
plug:setSetting("obsidian_cloud", nil)
plug:setSetting("obsidian_note", nil)
local Panels = require("repouso_panels")
S.shown = {}
Panels.noteDelete(plug, "Lista.md")
local box = S.shown[#S.shown]
T.ok(box and type(box.text) == "string" and box.text:find("Lista", 1, true) ~= nil, "pergunta antes")
T.ok(box.text:find("sai do Kindle", 1, true) ~= nil, "sem servidor: só do Kindle")
box.ok_callback()
S.runScheduled() -- 7.3: runs after the box closes
T.eq(readAll(d5 .. "/Lista.md"), nil, "excluída")
T.eq(VN.list(d5)[1], nil, "some da lista")
-- the Notes page list does not show the TaskNotes tasks
local d6 = root .. "/comtarefas"
writeAll(d6 .. "/Nota.md", "n\n")
writeAll(d6 .. "/TaskNotes/Tasks/Uma tarefa.md", "---\ntags: [task]\n---\n")
local l6 = VN.list(d6)
T.eq(#l6, 1, "as tarefas ficam na página Tarefas")
T.eq(l6[1].rel, "Nota.md", "só a nota")
plug:setSetting("obsidian_vault", nil)
os.execute("rm -rf '" .. root .. "'")
