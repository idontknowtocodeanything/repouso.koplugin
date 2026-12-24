-- 7.3: nada de rede nem varredura do cofre no fio da tela ao excluir uma
-- nota; prazo da sincronização pedida; corrida exclusão x cópia; forgetNote;
-- modo de nota única; listLocal para no limite; setSoft no processo
-- separado; redirecionamento https->http sem a senha; ![[Nota]] é ligação.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local Vault = require("repouso_vault")
local VN = require("repouso_vaultnotes")
local Nav = require("repouso_vaultnav")
local Bg = require("repouso_bg")
local Http = require("repouso_http")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v73qa"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function writeAll(p, s)
    local d = p:match("^(.*)/[^/]*$")
    if d then os.execute("mkdir -p '" .. d .. "'") end
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local function exists(p) return lfs.attributes(p, "mode") ~= nil end
local function drain(n) for _ = 1, n or 12 do S.runScheduled() end end
local function inList(list, x) for _, v in ipairs(list or {}) do if v == x then return true end end return false end
local function propResp(href, dir, etag)
    return "<d:response><d:href>" .. href .. "</d:href><d:propstat><d:prop>"
        .. (dir and "<d:resourcetype><d:collection/></d:resourcetype>"
            or ("<d:resourcetype/><d:getetag>" .. (etag or "e1") .. "</d:getetag><d:getcontentlength>2</d:getcontentlength>"))
        .. "</d:prop></d:propstat></d:response>"
end

-- rede "conectada" (o KOReader diz que sim)
local real_nm = package.loaded["ui/network/manager"]
local online_calls = 0
package.loaded["ui/network/manager"] = { isConnected = function() return true end, isWifiOn = function() return true end,
    runWhenOnline = function(_, f) online_calls = online_calls + 1; f() end }

-- servidor falso que só conta os pedidos
local calls, log = 0, {}
local real_request = Http.request
local function countingServer(url, opts)
    calls = calls + 1
    log[#log + 1] = ((opts and opts.method) or "GET") .. " " .. url
    if opts and opts.method == "PROPFIND" then
        return '<d:multistatus xmlns:d="DAV:">' .. propResp("/dav/V/", true) .. propResp("/dav/V/p1/", true) .. "</d:multistatus>", nil, 207, {}
    end
    return "ok", nil, 200, {}
end
Http.request = countingServer

local vdir = root .. "/cofre"
local function setupVault(note)
    os.execute("rm -rf '" .. vdir .. "'")
    for i = 1, 3 do writeAll(vdir .. "/n" .. i .. ".md", "texto " .. i .. "\n") end
    os.remove(plug:vaultDeletesPath())
    plug:setSetting("obsidian_vault", vdir)
    plug:setSetting("obsidian_cloud", { name = "srv", address = "https://dav.example/dav" })
    plug:setSetting("obsidian_note", note)
    plug:setSetting("vault_last", nil)
    plug.vaultSource = function()
        return { address = "https://dav.example/dav", user = "fulano", pass = "segredo", folder = "/V", dir = vdir,
            only = note, manifest = root .. "/m.lua", deletes = plug:vaultDeletesPath() }
    end
    Dashboard._vault_running, Dashboard._vault_again, Dashboard._vault_force, Dashboard._vault_skipped = nil, nil, nil, nil
end

---------------------------------------------------------------------------
T.suite("7.3: excluir nota com servidor e sem processo separado não trava a tela")
for _, mode in ipairs({ "bg_downloads desligado", "Bg.enabled falso" }) do
    setupVault(nil)
    local bg_was = Bg.enabled
    if mode == "Bg.enabled falso" then plug:setSetting("bg_downloads", nil); Bg.enabled = false
    else plug:setSetting("bg_downloads", false) end
    local walks = 0
    local real_ll = Vault.listLocal
    Vault.listLocal = function(...) walks = walks + 1; return real_ll(...) end
    Panels.noteDelete(plug, "n1.md", nil, nil)
    local box = S.shown[#S.shown]
    T.ok(box and type(box.ok_callback) == "function", mode .. ": caixa de confirmação aberta")
    T.ok(tostring(box.text):find("servidor", 1, true), mode .. ": promete tirar do servidor (pasta inteira)")
    calls, walks = 0, 0
    box.ok_callback()
    T.eq(calls, 0, mode .. ": nenhum pedido HTTP dentro do ok_callback")
    T.eq(walks, 0, mode .. ": nenhuma varredura do cofre dentro do ok_callback")
    T.ok(exists(vdir .. "/n1.md"), mode .. ": o trabalho fica para depois que a caixa fecha (Safe.later)")
    drain()
    T.eq(calls, 0, mode .. ": nem depois, na sincronização automática (adiada)")
    T.ok(not exists(vdir .. "/n1.md"), mode .. ": a nota saiu do Kindle")
    T.ok(inList(Vault.loadDeletes(plug:vaultDeletesPath()), "n1.md"), mode .. ": exclusão na fila do servidor")
    T.ok(Dashboard._vault_skipped ~= nil, mode .. ": sincronização do cofre marcada como adiada")
    T.ok(not Dashboard.vaultBusy(), mode .. ": o cofre não fica marcado como ocupado")
    Vault.listLocal = real_ll
    Bg.enabled = bg_was
end
plug:setSetting("bg_downloads", nil)

T.suite("7.3: vaultChanged espera o próximo giro")
setupVault(nil)
plug:setSetting("bg_downloads", false)
local downloads = 0
local real_download = plug.download
plug.download = function() downloads = downloads + 1 end
plug:vaultChanged()
T.eq(downloads, 0, "vaultChanged não baixa na hora")
drain(1)
T.eq(downloads, 1, "baixa no próximo giro")
plug.download = real_download

T.suite("7.3: sincronização pedida, sem processo separado, tem prazo")
setupVault(nil)
plug:setSetting("bg_downloads", false)
local seen_src
local real_sync = Vault.sync
Vault.sync = function(src) seen_src = src; return { down = 0, up = 0, removed = 0, conflicts = 0, deleted = 0, errors = {} } end
local t0 = os.time()
plug:download(false, "vault", false, nil)
drain()
T.ok(seen_src ~= nil, "a sincronização pedida roda (não é adiada)")
T.eq(seen_src and seen_src.budget, Dashboard.FG_VAULT_SECS, "budget = FG_VAULT_SECS")
T.ok(seen_src and seen_src.deadline and seen_src.deadline >= t0 + Dashboard.FG_VAULT_SECS
    and seen_src.deadline <= os.time() + Dashboard.FG_VAULT_SECS, "deadline = agora + FG_VAULT_SECS")
T.ok(Dashboard.FG_VAULT_SECS <= 60, "o limite na tela é curto (<= 60 s)")
Vault.sync = real_sync
plug:setSetting("bg_downloads", nil)

T.suite("7.3: deadline para o listRemote")
calls = 0
local r, err = Vault.listRemote({ address = "https://dav.example/dav", folder = "/V", deadline = os.time() - 1 }, { request = countingServer })
T.eq(r, nil, "prazo vencido: sem lista")
T.ok(tostring(err):find("tempo esgotado", 1, true), "erro diz tempo esgotado")
T.eq(calls, 0, "nenhum PROPFIND depois do prazo")
-- o prazo vence no meio: para antes da próxima pasta
local c = { address = "https://dav.example/dav", folder = "/V", deadline = os.time() + 100 }
local many = { request = function(url, opts)
    calls = calls + 1
    c.deadline = os.time() - 1
    local xs = { '<d:multistatus xmlns:d="DAV:">', propResp("/dav/V/", true) }
    for i = 1, 20 do xs[#xs + 1] = propResp("/dav/V/p" .. i .. "/", true) end
    xs[#xs + 1] = "</d:multistatus>"
    return table.concat(xs), nil, 207, {}
end }
calls = 0
r = Vault.listRemote(c, many)
T.eq(r, nil, "prazo vencido no meio: sem lista")
T.eq(calls, 1, "só o primeiro PROPFIND (20 pastas não são pedidas)")
-- e o Vault.sync inteiro também para
calls = 0
local res, serr = Vault.sync({ address = "https://dav.example/dav", folder = "/V", dir = root .. "/dl", deadline = os.time() - 1,
    manifest = root .. "/dl-m.lua" }, { request = countingServer })
T.eq(res, nil, "Vault.sync com prazo vencido não segue")
T.ok(tostring(serr):find("tempo esgotado", 1, true), "Vault.sync devolve o erro do prazo")
T.eq(calls, 0, "e não pede nada")

T.suite("7.3: excluída durante a sincronização não volta do servidor")
do
    local d = root .. "/corrida"
    os.execute("rm -rf '" .. d .. "'")
    local man = root .. "/corrida-m.lua"
    local dq = root .. "/corrida-d.lua"
    local cfg = { address = "https://h/dav", folder = "/V", dir = d .. "/v", manifest = man, deletes = dq }
    -- primeira sincronização: A e B iguais dos dois lados (o manifesto anota)
    writeAll(d .. "/v/A.md", "conteúdo do servidor\n")
    writeAll(d .. "/v/B.md", "conteúdo do servidor\n")
    local armed = false
    local http_log = {}
    local http = { request = function(url, opts)
        local m = (opts and opts.method) or "GET"
        http_log[#http_log + 1] = m .. " " .. url
        if m == "PROPFIND" then
            return '<d:multistatus xmlns:d="DAV:">' .. propResp("/dav/V/", true) .. propResp("/dav/V/A.md", false, "eA")
                .. propResp("/dav/V/B.md", false, "eB") .. "</d:multistatus>", nil, 207, {}
        end
        if m == "DELETE" and armed then
            -- enquanto o servidor responde, você exclui B no Kindle
            os.remove(d .. "/v/B.md")
            Vault.queueDelete(dq, "B.md")
            return "", nil, 204, {}
        end
        return "conteúdo do servidor\n", nil, 200, {}
    end }
    local r0 = Vault.sync(cfg, http)
    T.ok(r0 and #r0.errors == 0, "primeira sincronização anota A e B")
    -- A excluída no Kindle; na próxima, enquanto o DELETE de A corre, B é excluída
    os.remove(d .. "/v/A.md")
    Vault.queueDelete(dq, "A.md")
    armed = true
    http_log = {}
    local rs = Vault.sync(cfg, http)
    T.ok(rs ~= nil, "sincronização terminou")
    local got_b = false
    for _, l in ipairs(http_log) do if l:find("^GET .*B%.md") then got_b = true end end
    T.ok(not got_b, "B não é baixada de novo")
    T.ok(not exists(d .. "/v/B.md"), "B continua fora do Kindle")
    T.ok(inList(Vault.loadDeletes(dq), "B.md"), "B segue na fila (sai do servidor na próxima)")
    T.ok(not inList(Vault.loadDeletes(dq), "A.md"), "A saiu da fila (excluída no servidor)")
end

T.suite("7.3: forgetNote esquece fixadas, recentes, leitura e rascunhos")
do
    local Draft = require("repouso_notedraft")
    plug:setSetting("notes_pinned", { "a.md", "b.md" })
    plug:setSetting("notes_recent", { "a.md" })
    VN.view = { rel = "a.md", page = 2 }
    Draft.save(Draft.key("append", "a.md"), "rascunho de anotar")
    Draft.save(Draft.key("edit", "a.md"), "rascunho de editar")
    Draft.save(Draft.key("edit", "b.md"), "outro")
    Panels.forgetNote(plug, "a.md")
    local pins = plug:getSetting("notes_pinned")
    T.eq(pins and #pins, 1, "uma fixada sobra")
    T.eq(pins and pins[1], "b.md", "a outra fixada fica")
    T.eq(plug:getSetting("notes_recent"), nil, "recentes vazias viram nil")
    T.eq(VN.view.rel, nil, "a leitura da nota excluída é esquecida")
    T.eq(Draft.load(Draft.key("append", "a.md")), nil, "rascunho de anotar apagado")
    T.eq(Draft.load(Draft.key("edit", "a.md")), nil, "rascunho de editar apagado")
    T.eq(Draft.load(Draft.key("edit", "b.md")), "outro", "rascunho de outra nota fica")
    T.ok(pcall(Panels.forgetNote, plug, nil), "forgetNote(nil) não quebra")
    T.eq(#(plug:getSetting("notes_pinned") or {}), 1, "e não mexe nas fixadas")
    Draft.clear(Draft.key("edit", "b.md"))
end

T.suite("7.3: excluir pelo fluxo da caixa chama forgetNote e fecha a confirmação")
setupVault(nil)
plug:setSetting("bg_downloads", false)
plug:setSetting("notes_pinned", { "n2.md" })
local marked = {}
local real_mark = Popup.markClosed
Popup.markClosed = function(name) marked[#marked + 1] = name; return real_mark and real_mark(name) end
Panels.noteDelete(plug, "n2.md", nil, nil)
S.shown[#S.shown].ok_callback()
drain()
T.eq(plug:getSetting("notes_pinned"), nil, "a fixada excluída sumiu")
T.ok(inList(marked, "confirmação"), "Popup.markClosed(\"confirmação\") chamado")
marked = {}
local backs = 0
Panels.noteDelete(plug, "n3.md", function() backs = backs + 1 end, nil)
S.shown[#S.shown].cancel_callback()
T.eq(backs, 1, "Cancelar volta")
T.ok(inList(marked, "confirmação"), "Cancelar também marca a confirmação fechada")
T.ok(exists(vdir .. "/n3.md"), "Cancelar não exclui")
Popup.markClosed = real_mark
plug:setSetting("bg_downloads", nil)

T.suite("7.3: nota única: outra nota sai só do Kindle")
setupVault("n1.md")
plug:setSetting("bg_downloads", false)
Panels.noteDelete(plug, "n2.md", nil, nil)
local box = S.shown[#S.shown]
T.ok(not tostring(box.text):find("servidor", 1, true), "não promete o servidor")
T.ok(tostring(box.text):find("Ela sai do Kindle.", 1, true), "diz que sai do Kindle")
box.ok_callback(); drain()
T.ok(not exists(vdir .. "/n2.md"), "excluída no Kindle")
T.ok(not inList(Vault.loadDeletes(plug:vaultDeletesPath()), "n2.md"), "não vai para a fila do servidor")
-- a própria nota das anotações: vai ao servidor
Panels.noteDelete(plug, "n1.md", nil, nil)
box = S.shown[#S.shown]
T.ok(tostring(box.text):find("servidor", 1, true), "a nota sincronizada promete o servidor")
T.ok(tostring(box.text):find("nota das anotações", 1, true), "e avisa que é a nota das anotações")
box.ok_callback(); drain()
T.ok(inList(Vault.loadDeletes(plug:vaultDeletesPath()), "n1.md"), "a nota sincronizada vai para a fila")
T.eq(calls, 0, "nenhum pedido HTTP no modo nota única sem processo separado")
plug:setSetting("obsidian_note", nil)
plug:setSetting("bg_downloads", nil)

T.suite("7.3: listLocal para de vez no limite")
do
    local d = root .. "/muitos"
    os.execute("rm -rf '" .. d .. "'")
    for _, sub in ipairs({ "a", "b", "c" }) do
        for i = 1, 10 do writeAll(d .. "/" .. sub .. "/n" .. i .. ".md", "x\n") end
    end
    local max_was = Vault.MAX_FILES
    Vault.MAX_FILES = 5
    local nattr = 0
    local real_attr = lfs.attributes
    lfs.attributes = function(...) nattr = nattr + 1; return real_attr(...) end
    local files, full = Vault.listLocal(d)
    lfs.attributes = real_attr
    local n = 0; for _ in pairs(files) do n = n + 1 end
    T.eq(full, true, "full = true")
    T.eq(n, 5, "só MAX_FILES arquivos")
    T.ok(nattr <= 8, "parou o percurso inteiro (lfs.attributes = " .. nattr .. ", sem o conserto seriam ~30)")
    local files2, full2 = Vault.listLocal(vdir)
    local n2 = 0; for _ in pairs(files2) do n2 = n2 + 1 end
    T.eq(full2, false, "abaixo do limite: full = false")
    T.ok(n2 >= 1, "abaixo do limite: lista os arquivos")
    Vault.MAX_FILES = max_was
end

T.suite("7.3: VaultNotes.list usa o índice em cache")
do
    setupVault(nil)
    Nav.invalidate()
    local walks = 0
    local real_ll = Vault.listLocal
    Vault.listLocal = function(...) walks = walks + 1; return real_ll(...) end
    local l1 = VN.list(vdir, 10)
    local l2 = VN.list(vdir, 10)
    VN.list(vdir, 10)
    Vault.listLocal = real_ll
    T.eq(walks, 1, "três listas, uma varredura")
    T.eq(#l1, #l2, "mesmo resultado do cache")
    T.ok(#l1 == 3, "as três notas")
end

T.suite("7.3: redirecionamento https->http não leva a senha")
do
    local saved = {}
    for _, k in ipairs({ "ltn12", "socket", "socketutil", "ssl.https", "socket.http" }) do saved[k] = package.loaded[k] end
    local reqs = {}
    local function fake(proto)
        return { request = function(t)
            reqs[#reqs + 1] = { url = t.url, auth = t.headers and t.headers.Authorization, proto = proto }
            if #reqs == 1 then return 1, 301, { location = t.url:gsub("^https://seguro%.example", "http://seguro.example") } end
            if #reqs == 3 then return 1, 302, { location = "https://seguro.example/outro" } end
            return 1, 200, {}
        end }
    end
    package.loaded["ltn12"] = { sink = { table = function() return function() return 1 end end }, source = { string = function() return function() end end } }
    package.loaded["socket"] = {}
    package.loaded["socketutil"] = nil
    package.preload["socketutil"] = function() error("sem socketutil") end
    package.loaded["ssl.https"] = fake("https")
    package.loaded["socket.http"] = fake("http")
    Http.request = real_request
    Http.markUp()
    Http.request("https://seguro.example/dav/x", { headers = { Authorization = "Basic c2VncmVkbw==" } })
    T.eq(#reqs, 2, "seguiu o redirecionamento")
    T.eq(reqs[1].auth, "Basic c2VncmVkbw==", "primeiro pedido (https) leva a senha")
    T.eq(reqs[2].url, "http://seguro.example/dav/x", "foi para http")
    T.eq(reqs[2].auth, nil, "https->http: sem a senha")
    -- mesmo host em https continua levando a senha
    Http.request("https://seguro.example/a", { headers = { Authorization = "Basic c2VncmVkbw==" } })
    T.eq(reqs[4] and reqs[4].auth, "Basic c2VncmVkbw==", "https->https no mesmo host: senha mantida")
    -- 7.18: Location sem o servidor ("/novo", "novo"), como mandam alguns WebDAV
    local function via(loc, first)
        local seen = {}
        package.loaded["ssl.https"] = { request = function(t)
            seen[#seen + 1] = { url = t.url, auth = t.headers.Authorization }
            if #seen == 1 then return 1, 302, { location = loc } end
            if t.url:sub(1, 1) == "/" then return nil, "host not found" end
            return 1, 200, {}
        end }
        package.loaded["socket.http"] = package.loaded["ssl.https"]
        local body = Http.request(first or "https://seguro.example/dav/x/a?b=1", { headers = { Authorization = "Basic eA==" } })
        return body and seen[2] and seen[2].url, seen[2] and seen[2].auth
    end
    local to, auth = via("/remote.php/x")
    T.eq(to, "https://seguro.example/remote.php/x", "7.18: redirecionamento a partir da raiz")
    T.eq(auth, "Basic eA==", "7.18: mesmo servidor: a senha vai junto")
    T.eq((via("b")), "https://seguro.example/dav/x/b", "7.18: relativo à pasta")
    T.eq((via("?c=2")), "https://seguro.example/dav/x/a?c=2", "7.18: só a consulta")
    T.eq((via("b", "https://seguro.example")), "https://seguro.example/b", "7.18: sem caminho")
    to, auth = via("//outro.example/z")
    T.eq(to, "https://outro.example/z", "7.18: sem o protocolo")
    T.eq(auth, nil, "7.18: outro servidor: sem a senha")
    -- 7.18: resposta sem fim
    local fed = 0
    package.loaded["ltn12"].sink.table = function(t) return function(c) if c then t[#t + 1] = c end return 1 end end
    package.loaded["ssl.https"] = { request = function(t)
        local kb = ("x"):rep(1024)
        for _ = 1, 100 do
            local okc, cerr = t.sink(kb)
            if not okc then return nil, cerr end
            fed = fed + 1
        end
        return 1, 200, {}
    end }
    Http.markUp()
    local big, berr = Http.request("https://seguro.example/fim", { max_body = 10 * 1024 })
    T.ok(big == nil and berr == "resposta grande demais", "7.18: passou do limite: para e diz por quê")
    T.eq(fed, 10, "7.18: sem guardar o resto na memória")
    T.eq(Http.fail_streak, 0, "7.18: não conta como falha de rede")
    T.eq(#(Http.request("https://seguro.example/fim", {}) or ""), 100 * 1024, "7.18: dentro do limite chega inteiro")
    for k, v in pairs(saved) do package.loaded[k] = v end
    package.loaded["socketutil"] = saved["socketutil"]
    package.preload["socketutil"] = nil
    Http.request = countingServer
end

T.suite("7.3: ![[Nota]] conta como ligação; anexos não")
do
    local links = Nav.links("Veja ![[Nota]] e ![[img.png]] e ![[Doc.pdf]] e ![[Outra.md]] e ![[Versão 1.2]] e ![[Som.MP3]] e ![[Plano#Etapa]] e [[Comum]]")
    local got = {}
    for _, l in ipairs(links) do got[#got + 1] = l.target .. (l.heading and ("#" .. l.heading) or "") end
    T.list(got, { "Nota", "Outra.md", "Versão 1.2", "Plano#Etapa", "Comum" }, "embeds de nota entram, anexos ficam de fora")
    T.ok(Nav.ATTACH.png and Nav.ATTACH.pdf and Nav.ATTACH.canvas, "ATTACH tem os anexos comuns")
    T.eq(Nav.ATTACH.md, nil, "md não é anexo")
end

T.suite("7.3: refreshAll silencioso não usa runWhenOnline")
do
    online_calls = 0
    local dl = 0
    local real = plug.download
    plug.download = function() dl = dl + 1 end
    plug:refreshAll(true)
    T.eq(online_calls, 0, "silencioso: sem runWhenOnline")
    T.ok(dl <= 1, "silencioso: baixa direto (ou nada, se não há o que baixar)")
    plug:refreshAll(false)
    T.ok(online_calls <= 1, "pedido do usuário pode passar por runWhenOnline")
    plug.download = real
end

T.suite("7.3: verificação de versão vai para o processo separado")
do
    local real_run = Bg.run
    local ran = {}
    Bg.run = function(name) ran[#ran + 1] = name; return { cancel = function() end } end
    local Updater = require("repouso_updater")
    local real_check = Updater.check
    local ui_checks = 0
    Updater.check = function() ui_checks = ui_checks + 1; return nil, "sem rede" end
    plug:setSetting("last_update_check", 0)
    plug:setSetting("last_update_try", 0)
    plug:setSetting("bg_downloads", nil)
    pcall(plug.maybeCheckUpdate, plug)
    T.ok(inList(ran, "verificar atualização"), "Bg.run(\"verificar atualização\")")
    T.eq(ui_checks, 0, "Updater.check não roda no fio da tela")
    Bg.run = real_run
    Updater.check = real_check
end

T.suite("7.3: Mindwtr grava pelo processo separado")
do
    local real_run = Bg.run
    local ran, writes = {}, 0
    Bg.run = function(name, task, on_done) ran[#ran + 1] = name; return { cancel = function() end } end
    plug.mindwtrSource = function() return "https://dav.example/mw/data.json", "fulano", "segredo" end
    plug.mindwtrConfigured = function() return true end
    local okw = pcall(Panels.mindwtrWrite, plug, "concluir", function() writes = writes + 1; return true end, "ok", "falhou")
    drain()
    T.ok(okw, "mindwtrWrite não quebra")
    T.eq(writes, 0, "a escrita não roda no fio da tela com o processo separado")
    local found = false
    for _, n in ipairs(ran) do if n:find("^Mindwtr: ") then found = true end end
    T.ok(found, "Bg.run(\"Mindwtr: …\")")
    Bg.run = real_run
end

-- por último: childMode troca os métodos de ajustes do Dashboard
T.suite("7.3: setSoft no processo separado volta no resultado")
do
    local keep = { set = Dashboard.setSetting, get = Dashboard.getSetting, soft = Dashboard.setSoft, child = Dashboard._child,
        bg = Http.background, to = Http.default_timeout }
    local overlay = Dashboard.childMode(true)
    plug:setSoft("news_last", 12345)
    plug:setSoft("apagar", nil)
    T.eq(overlay.news_last, 12345, "setSoft cai no overlay")
    T.eq(overlay.apagar, Dashboard.BG_NIL, "setSoft(nil) vira BG_NIL")
    T.eq(plug:getSetting("news_last"), 12345, "getSetting lê do overlay")
    Dashboard.setSetting, Dashboard.getSetting, Dashboard.setSoft, Dashboard._child = keep.set, keep.get, keep.soft, keep.child
    Http.background, Http.default_timeout = keep.bg, keep.to
end

Http.request = real_request
package.loaded["ui/network/manager"] = real_nm

-- 7.3: toque longo num item do menu pergunta antes de zerar (o KOReader
-- dá o toque longo ao hold_callback antes da ajuda)
do
    plug:setSetting("obsidian_vault", "/tmp/cofre-teste")
    local item
    for _, it in ipairs(plug:vaultItems()) do
        if it.text_func and tostring(it.text_func()):find("Pasta no Kindle", 1, true) then item = it end
    end
    T.ok(item and item.hold_callback, "item da pasta tem toque longo")
    S.shown = {}
    item.hold_callback(nil)
    T.eq(plug:getSetting("obsidian_vault"), "/tmp/cofre-teste", "toque longo não zera sem confirmar")
    local hbox = S.shown[#S.shown]
    T.ok(hbox and hbox.ok_callback and tostring(hbox.text):find("Esquecer a pasta", 1, true), "mostra a ajuda e pergunta")
    hbox.ok_callback()
    T.eq(plug:getSetting("obsidian_vault"), nil, "confirmou: zera")
end

-- 7.3.3: ordem da lista da página Notas e nota gravada sobe na hora
do
    local d = (os.getenv("TESTDIR") or "/tmp") .. "/v733sort"
    os.execute("rm -rf '" .. d .. "'; mkdir -p '" .. d .. "'")
    for i, n in ipairs({ "Banana", "Abacate", "Caju" }) do
        local f = io.open(d .. "/" .. n .. ".md", "wb"); f:write("x"); f:close()
        os.execute(string.format("touch -d @%d '%s/%s.md'", 1700000000 + i * 100, d, n))
    end
    local sc_keep = VN.scope
    VN.scope = function() return { dir = d } end
    plug:setSetting("notes_sort", nil)
    local data = VN.pageData(plug)
    T.eq(data.list[1].name, "Caju", "recentes: a mais nova primeiro")
    VN.writeFile(d .. "/Abacate.md", "novo")
    data = VN.pageData(plug)
    T.eq(data.list[1].name, "Abacate", "nota gravada sobe na hora (sem esperar o cache)")
    plug:setSetting("notes_sort", "name")
    data = VN.pageData(plug)
    T.eq(data.sort, "name", "ordem por nome")
    T.eq(data.list[1].name .. data.list[2].name .. data.list[3].name, "AbacateBananaCaju", "por nome: A-Z")
    plug:setSetting("notes_sort", nil)
    VN.scope = sc_keep
    os.execute("rm -rf '" .. d .. "'")
end

T.suite("7.3.6: nota grande cabe na janela (Mais… no lugar)")
do
    local w = Popup.contentWidth()
    local cc = { text = 0, bg = 255, muted = 128, line = 128 }
    local para = string.rep("palavra comprida no parágrafo do cofre ", 400)
    local items = Panels.markdownItems(w, cc, para .. "\n\n- " .. para)
    local max_h = Popup.fixedBodyHeight()
    local tallest = 0
    for _, it in ipairs(items) do tallest = math.max(tallest, (it.widget or it):getSize().h) end
    T.ok(#items > 2, "parágrafo longo em vários blocos")
    T.ok(tallest <= max_h, "nenhum bloco mais alto que a página (" .. tallest .. " <= " .. max_h .. ")")
end

T.suite("7.3.6: wantread tenta de novo com mais tempo")
do
    local real_fetch = Vault.fetch
    local ncalls, tos = 0, {}
    Vault.fetch = function(cs)
        ncalls = ncalls + 1; tos[ncalls] = cs.timeout or false
        if ncalls == 1 then return nil, "wantread" end
        return "# Nota\n\ntexto"
    end
    local real_srv = Panels.vaultServer
    Panels.vaultServer = function() return { name = "Srv", address = "https://dav.exemplo.net", folder = "/" } end
    local s0 = #S.shown
    Panels.showVaultNote(plug, "Nota.md")
    T.eq(ncalls, 2, "duas tentativas")
    T.ok(type(tos[2]) == "table" and tos[2][2] >= 60, "segunda com mais tempo")
    T.ok(#S.shown > s0, "nota aberta na segunda")
    Vault.fetch, Panels.vaultServer = real_fetch, real_srv
end

T.suite("7.4: toque num dia da faixa da semana")
do
    local DV = require("repouso_view")
    local Screen = require("repouso_screen")
    T.ok(Screen.alwaysTap({ week_day = 1 }), "o dia responde mesmo com toques nas áreas desligados")
    local day = os.time{ year = 2026, month = 12, day = 16, hour = 0 }
    local real = plug.eventsBetween
    plug.eventsBetween = function() return { { title = "Consulta", start = day + 10 * 3600, finish = day + 11 * 3600 } } end
    local s0 = #S.shown
    local p = Panels.showDay(plug, day)
    T.ok(#S.shown > s0 and p.title and p.title:find("16/12", 1, true), "janela do dia com a data")
    do -- 7.18: tarefa com prazo no dia abre ao toque e volta ao dia; o dia volta ao mês
        local M = require("repouso_mindwtr")
        local r_load, r_src, r_det, got = M.load, plug.tasksSource, Panels.showTaskDetails, nil
        M.load = function() return { { title = "Outra" }, { title = "Pagar a luz", due = "2026-12-16", status = "next" } }, 5 end
        plug.tasksSource = function() return "mindwtr" end
        Panels.showTaskDetails = function(_, it, f, b) got = { it = it, f = f, b = b } end
        local q = Panels.showDay(plug, day, { text = "‹ Dezembro 2026", callback = function() end })
        T.eq(q.buttons[1].text, "‹ Dezembro 2026", "volta ao mês")
        for _, pg in ipairs(q.pages) do for _, it in ipairs(pg) do
            if it.tap_callback and it.padding_top then it.tap_callback() end
        end end
        T.ok(got and got.it.title == "Pagar a luz" and got.it.order == 2 and got.f == 5, "a tarefa do dia abre")
        T.eq(got and got.b.text, "‹ 16/12", "e volta ao dia")
        M.load, plug.tasksSource, Panels.showTaskDetails = r_load, r_src, r_det
    end
    do -- 7.18: o que é do dia seguinte (feriado, dia inteiro) não entra neste dia
        plug.eventsBetween = real
        local hol = plug:getSetting("show_holidays")
        plug:setSetting("show_holidays", true)
        local eve = os.time{ year = 2026, month = 12, day = 24, hour = 0 }
        local seen, r_items = nil, Panels.agendaItems
        Panels.agendaItems = function(pl, w, c, evs, ...) seen = evs; return r_items(pl, w, c, evs, ...) end
        Panels.showDay(plug, eve)
        local names = {}
        for _, e in ipairs(seen or {}) do if e.start >= eve + 86400 then names[#names + 1] = e.summary end end
        T.eq(table.concat(names, ", "), "", "véspera de Natal sem o Natal")
        seen = nil
        Panels.showDay(plug, eve + 86400)
        T.ok(seen and #seen >= 1, "e o Natal no dia dele")
        Panels.agendaItems = r_items
        plug:setSetting("show_holidays", hol)
    end
    plug.eventsBetween = function() return {} end
    p = Panels.showDay(plug, day)
    T.ok(p and #p.pages >= 1, "dia vazio também abre")
    plug.eventsBetween = real
    T.ok(DV ~= nil, "view carregada")
end

T.suite("7.4: clima numa linha nos modelos sem o bloco do clima")
do
    local W = require("repouso_weather")
    local real_load = W.load
    W.load = function() return { current = { temp = 21.6, code = 0 }, daily = {} } end
    plug:setSetting("weather_lat", -23.5); plug:setSetting("weather_lon", -46.6)
    plug:setHiddenIn("standby", "weather", true)
    local ctx = plug:buildContext("standby")
    T.ok(not ctx.show_weather, "sem o bloco do clima")
    T.ok(type(ctx.weather_inline) == "string" and ctx.weather_inline:find("22°", 1, true), "linha curta com a temperatura")
    local V = require("repouso_view")
    ctx.pages, ctx.page = V.PAGES, "today"
    local ok = pcall(V.build, ctx)
    T.ok(ok, "painel monta com a linha do clima")
    plug:setSetting("weather_inline", false)
    T.ok(plug:buildContext("standby").weather_inline == nil, "dá para desligar")
    plug:setSetting("weather_inline", nil)
    plug:setHiddenIn("standby", "weather", false)
    local M = plug.MODES or require("main").MODES
    local names = {}
    for _, m in ipairs(M) do
        if m.panel then
            local has = false
            for _, k in ipairs(m.panel) do if k == "weather" then has = true end end
            names[#names + 1] = m.key .. "=" .. tostring(has)
        end
    end
    T.eq(table.concat(names, " "), "full=true reading=false agenda=true cover=false calm=false sheet=true month=true handnote=true", "bloco do clima só onde ajuda")
    W.load = real_load
    plug:setSetting("weather_lat", nil); plug:setSetting("weather_lon", nil)
end
do
    local data = { mode_panel = "reading" }
    local st = { readSetting = function(_, k) return data[k] end, saveSetting = function(_, k, v) data[k] = v end }
    Dashboard.migrateWeather74(st)
    T.ok(data.hide_on_panel and data.hide_on_panel.weather == true, "7.4: quem usa Leitura no painel perde o bloco do clima uma vez")
    data = { mode_panel = "full" }
    Dashboard.migrateWeather74(st)
    T.ok(data.hide_on_panel == nil, "Completo continua com o bloco")
end

T.suite("7.4: seleção de texto na notícia")
do
    local it = { title = "Manchete", feed = "F", time = os.time(), link = "https://n.example/b" }
    local p = Panels.showNewsText(plug, it, "Um parágrafo para selecionar.", true)
    T.ok(p.text_select and p.ges_events and p.ges_events.HoldReleaseText, "toque longo seleciona")
    local d = TESTDIR .. "/trechos74"
    os.execute("rm -rf '" .. d .. "'; mkdir -p '" .. d .. "'")
    local sc_keep = VN.scope
    VN.scope = function() return { dir = d } end
    p:onTextSelected("  parágrafo  ")
    local acts, names = {}, {}
    for _, row in ipairs(p._select_dialog.buttons) do for _, e in ipairs(row) do acts[#acts + 1] = e end end
    T.ok(not p._more and acts[1].text == "Copiar", "Copiar primeiro, num menu pequeno (a página continua à mostra)")
    for _, e in ipairs(acts) do names[#names + 1] = e.text end
    T.eq(table.concat(names, " · "), "Copiar · Traduzir", "ações da seleção (7.5: + Traduzir, como no KOReader)")
    acts[1].callback()
    T.eq(Popup.clipboard, "parágrafo", "copiado")
    VN.scope = sc_keep
    os.execute("rm -rf '" .. d .. "'")
end

T.suite("7.4: notas Locais e Obsidian na mesma página")
do
    local nd = TESTDIR .. "/cofre74"
    os.execute("rm -rf '" .. nd .. "'; mkdir -p '" .. nd .. "'")
    local keep_v, keep_n = plug:getSetting("obsidian_vault"), plug:getSetting("obsidian_note")
    plug:setSetting("obsidian_vault", nil); plug:setSetting("obsidian_note", nil)
    T.eq(VN.space(plug), "local", "sem cofre: Locais")
    local sc = VN.scope(plug)
    T.ok(sc and sc.is_local and sc.dir:match("/notas$"), "pasta local koreader/repouso/notas")
    T.eq(VN.scope(plug, { vault = true }), nil, "sem cofre, nada para sincronizar")
    plug:setSetting("obsidian_vault", nd)
    T.eq(VN.space(plug), "vault", "com cofre: Obsidian por padrão")
    plug:setSetting("notes_space", "local")
    T.ok(VN.scope(plug).is_local, "Locais escolhido")
    T.eq(VN.scope(plug, { vault = true }).dir, nd, "o cofre continua para sincronizar")
    local d = VN.pageData(plug)
    T.ok(d.has_vault and d.space == "local", "página sabe da seção")
    plug:runAction({ notes_space = "vault" })
    T.eq(VN.space(plug), "vault", "toque em Obsidian troca")
    T.ok(require("repouso_screen").alwaysTap({ notes_space = "local" }), "o seletor responde sempre")
    plug:setSetting("notes_space", "local")
    Panels.showVaultLocal(plug, "")
    T.eq(VN.space(plug), "vault", "abrir o cofre vai para a seção Obsidian")
    plug:setSetting("notes_space", nil)
    plug:setSetting("obsidian_vault", keep_v); plug:setSetting("obsidian_note", keep_n)
    os.execute("rm -rf '" .. nd .. "'")
end

T.suite("7.4: figuras nas notícias, sem cache")
do
    local RSS = require("repouso_rss")
    local para = string.rep("Texto do artigo com bastante conteúdo para contar. ", 12)
    local html = "<html><body><article><p>" .. para .. "</p>"
        .. '<figure><img src="https://img.exemplo.net/a.jpg?x=1&amp;y=2" alt="alt"><figcaption>Uma <b>legenda</b></figcaption></figure>'
        .. '<figure><img src="/relativa.jpg"></figure>'
        .. "<p>" .. para .. "</p></article></body></html>"
    local out = RSS.extractArticle(html)
    T.ok(out and out:find("⟦img https://img.exemplo.net/a.jpg?x=1&y=2 Uma legenda⟧", 1, true), "figura vira uma linha com endereço e legenda")
    T.ok(not out:find("relativa", 1, true), "endereço relativo fica de fora")
    -- 7.4.1: <img> solta e figuras do próprio feed; ícones de fora
    local html2 = "<html><body><article><p>" .. para .. '</p><p><img data-src="https://img.exemplo.net/b.jpg" src="data:image/gif;base64,AA" alt="Foto b"></p>'
        .. '<img src="https://img.exemplo.net/logo.png"><img src="https://img.exemplo.net/c.jpg" width="40">'
        .. "<p>" .. para .. "</p></article></body></html>"
    local out2 = RSS.extractArticle(html2)
    T.ok(out2 and out2:find("⟦img https://img.exemplo.net/b.jpg Foto b⟧", 1, true), "img solta (carregamento tardio) vira figura")
    T.ok(not out2:find("logo", 1, true) and not out2:find("c.jpg", 1, true), "logotipo e imagem pequena ficam de fora")
    local feed = '<rss><channel><item><title>Com foto</title><link>https://exemplo.net/n</link><content:encoded><![CDATA[<p>' .. para
        .. '</p><img src="https://img.exemplo.net/d.jpg" alt="Legenda d"><p>' .. para .. ']]></content:encoded></item></channel></rss>'
    local fi = RSS.parse(feed)[1]
    T.ok(fi and fi.body and fi.body:find("\n⟦img https://img.exemplo.net/d.jpg Legenda d⟧\n", 1, true), "figura do feed numa linha própria")
    T.ok(fi and fi.summary and not fi.summary:find("⟦img", 1, true), "resumo sem a linha da figura")
    local w = Popup.contentWidth(true)
    local cf = { text = 0, bg = 255, muted = 128, line = 128 }
    local it = { title = "T", feed = "F", time = os.time() }
    local tapped
    local items = Panels.newsItemContent(w, cf, it, os.time(), out, true, nil, Popup.fixedBodyHeight(0, true),
        { figures = {}, on_figure = function(u) tapped = u end })
    local fig
    for _, x in ipairs(items) do if x.tap_callback then fig = x end end
    T.ok(fig ~= nil, "placeholder tocável")
    fig.tap_callback()
    T.eq(tapped, "https://img.exemplo.net/a.jpg?x=1&y=2", "toque pede a figura")
    -- na janela: baixa para a memória, mostra, e solta ao fechar
    local real_fetch = Panels.fetchFigure
    local freed = 0
    Panels.fetchFigure = function() return { getWidth = function() return 300 end, getHeight = function() return 200 end,
        free = function() freed = freed + 1 end } end
    local real_online = package.loaded["ui/network/manager"]
    package.loaded["ui/network/manager"] = { isConnected = function() return true end }
    local p = Panels.showNewsText(plug, it, out, true)
    local acts = Popup.allActions(p.buttons)
    local see
    for _, a in ipairs(acts) do if a.text and a.text:find("Ver as figuras", 1, true) then see = a end end
    T.ok(see ~= nil, "Ver as figuras no Mais…")
    S.shown = {}
    if see then see.callback(p) end
    -- 7.5: abre a galeria (uma figura por página)
    local gal = S.shown[#S.shown]
    T.eq(gal and gal.title, "Figuras", "abre a galeria")
    local has_img = false
    local function walk(x, d) if type(x) ~= "table" or d > 30 then return end
        if x.image then has_img = true end
        for _, ch in ipairs(x) do walk(ch, d + 1) end end
    for _, pg in ipairs(gal and gal.pages or {}) do walk(pg, 0) end
    T.ok(has_img, "figura aparece depois de baixada")
    T.ok(gal and #gal.pages >= 1, "uma página por figura")
    if gal then gal:close("teste") end
    p:close("teste")
    T.eq(freed, 1, "figura sai da memória ao fechar")
    Panels.fetchFigure = real_fetch
    package.loaded["ui/network/manager"] = real_online
end

T.suite("7.4: pasta do servidor vista há pouco volta sem rede")
do
    local n = 0
    local real_list, real_srv = Vault.listDir, Panels.vaultServer
    Vault.listDir = function() n = n + 1; return { dirs = { "A" }, notes = {}, others = 0 } end
    Panels.vaultServer = function() return { name = "Srv", address = "https://dav.exemplo.net", folder = "/" } end
    Panels._vault_lists = {}
    Panels.showVault(plug, "")
    Panels.showVault(plug, "")
    T.eq(n, 1, "a segunda vez vem da memória")
    Panels.vaultDelete(plug, "A/x.md", function() end, function() end)
    Panels.showVault(plug, "")
    T.eq(n, 2, "depois de excluir, lista de novo")
    Vault.listDir, Panels.vaultServer = real_list, real_srv
    Panels._vault_lists = {}
end

T.suite("7.18: disco cheio não estraga o arquivo bom")
do
    local RSS = require("repouso_rss")
    local Saved = require("repouso_saved")
    local d = root .. "/cheio"
    writeAll(d .. "/repouso/.cache/x", "")
    local base = d .. "/repouso"
    local now = 1797000000
    local feed = "<rss><item><title>Uma</title><link>https://n.example/1</link></item></rss>"
    local http = { get = function() return feed, nil, 200, {} end }
    RSS.fetch(base, { { group = "G", title = "F", url = "https://n.example/f" } }, http, now)
    local news = assert(io.open(RSS.cachePath(base), "rb")):read("*a")
    local it = { key = "k1", title = "Notícia" }
    local cfg = {}
    local pl = { getSetting = function(_, k) return cfg[k] end, setSetting = function(_, k, v) cfg[k] = v end, icsDir = function() return base end }
    local note = Saved.save(pl, it, "corpo bom", true, now)
    local before = assert(io.open(note, "rb")):read("*a")
    writeAll(d .. "/cofre/n.md", "nota boa\n")
    local sent = { files = { ["n.md"] = "nota nova do servidor\n" } }
    local dav = { request = function(url, opts)
        if opts.method == "PROPFIND" then
            return '<d:multistatus xmlns:d="DAV:">' .. propResp("/dav/V/", true) .. propResp("/dav/V/n.md", false, "e2") .. "</d:multistatus>", nil, 207, {}
        end
        return sent.files["n.md"], nil, 200, {}
    end }
    local a = lfs.attributes(d .. "/cofre/n.md")
    writeAll(d .. "/m.lua", string.format('return {key="https://dav.example/dav|V",files={["n.md"]={sig="e1",lmtime=%d,lsize=%d}}}', a.modification, a.size))
    -- grava metade e só o close avisa que o disco encheu
    local real_open = io.open
    local function full(path, mode)
        local f, err = real_open(path, mode)
        if not f or not tostring(mode):find("w") then return f, err end
        return { write = function(self, s) f:write(s:sub(1, #s / 2)); return self end,
            flush = function() return f:flush() end, close = function() f:close(); return nil, "No space left on device" end }
    end
    io.open = full
    local okp, res = pcall(function()
        RSS.fetch(base, { { group = "G", title = "F", url = "https://n.example/f" } }, http, now + 60)
        local p, err = Saved.save(pl, it, "corpo novo", true, now)
        return { p = p, err = err, sync = Vault.sync({ address = "https://dav.example/dav", folder = "/V", dir = d .. "/cofre", manifest = d .. "/m.lua" }, dav) }
    end)
    io.open = real_open
    T.ok(okp, "sem erro de Lua: " .. tostring(okp or res))
    T.eq(real_open(RSS.cachePath(base), "rb"):read("*a"), news, "manchetes de antes inteiras")
    T.ok(res.p == nil and tostring(res.err):find("No space", 1, true), "notícia salva: diz que não gravou")
    T.eq(real_open(note, "rb"):read("*a"), before, "notícia salva de antes inteira")
    T.eq(real_open(d .. "/cofre/n.md", "rb"):read("*a"), "nota boa\n", "nota do cofre inteira")
    T.eq(res.sync.down, 0, "e não conta como baixada")
    T.eq(#res.sync.errors, 1, "a sincronização avisa")
end

T.suite("7.18: Anotar não troca por uma vazia a nota que não deu para ler")
do
    writeAll(vdir .. "/ruim.md", "texto importante\n")
    local real_open = io.open
    io.open = function(p, m) if p:find("ruim.md", 1, true) and m == "rb" then return nil, "I/O error" end return real_open(p, m) end
    local ok, err = VN.append(vdir, "ruim.md", "linha", 1797000000)
    io.open = real_open
    T.ok(ok == nil and err == "não deu para ler", "recusa")
    T.eq(real_open(vdir .. "/ruim.md", "rb"):read("*a"), "texto importante\n", "a nota continua lá")
end

T.suite("7.18: nota: o cartão recusa a troca de nome: o texto não se perde")
do
    writeAll(vdir .. "/troca.md", "texto antigo\n")
    local real_rename = os.rename
    os.rename = function() return nil, "Permission denied" end
    local ok = VN.append(vdir, "troca.md", "linha", 1797000000)
    os.rename = real_rename
    local f = io.open(vdir .. "/troca.md", "rb")
    local got = f and f:read("*a") or ""
    if f then f:close() end
    T.ok(ok and got:find("texto antigo", 1, true) and got:find("linha", 1, true), "gravada direto no arquivo")
    T.ok(not exists(vdir .. "/troca.md.repouso-tmp"), "sem temporário sobrando")
end

T.suite("7.18: cofre: resposta que não é WebDAV não apaga as notas")
do
    setupVault(nil)
    local d = vdir
    local rows = {}
    for i = 1, 3 do
        local a = lfs.attributes(d .. "/n" .. i .. ".md")
        rows[i] = string.format('["n%d.md"]={sig="e1",lmtime=%d,lsize=%d}', i, a.modification, a.size)
    end
    local cfg = { address = "https://dav.example/dav", folder = "/V", dir = d, manifest = root .. "/m718.lua" }
    writeAll(cfg.manifest, 'return {key="https://dav.example/dav|V",files={' .. table.concat(rows, ",") .. "}}")
    local portal = { request = function() return "<html><body>Entre no Wi-Fi do hotel</body></html>", nil, 200, {} end }
    local res, err = Vault.sync(cfg, portal)
    T.ok(res == nil and tostring(err):find("WebDAV", 1, true), "recusa e diz por quê: " .. tostring(err))
    T.ok(exists(d .. "/n1.md") and exists(d .. "/n2.md") and exists(d .. "/n3.md"), "as três notas continuam")
    -- resposta de outro endereço (redirecionamento, proxy que troca o caminho)
    local moved = { request = function() return "<d:multistatus>" .. propResp("/novo/V/", true) .. propResp("/novo/V/n1.md", false, "e1")
        .. "</d:multistatus>", nil, 207, {} end }
    res, err = Vault.sync(cfg, moved)
    T.ok(res == nil and tostring(err):find("WebDAV", 1, true), "outro endereço: recusa: " .. tostring(err))
    T.ok(exists(d .. "/n1.md") and exists(d .. "/n2.md") and exists(d .. "/n3.md"), "e as três notas continuam")
    -- cofre de verdade vazio no servidor: a regra de antes vale
    -- (as formas de resposta que os servidores usam: sem prefixo, D:, ns0: e endereço inteiro)
    for _, form in ipairs({ { "", ' xmlns="DAV:"', "" }, { "D:", ' xmlns:D="DAV:"', "" }, { "ns0:", ' xmlns:ns0="DAV:"', "" },
        { "d:", ' xmlns:d="DAV:"', "https://dav.example" } }) do
        local px, ns, host = form[1], form[2], form[3]
        local xml = ("<?xml version='1.0'?><%smultistatus%s><%sresponse><%shref>%s/dav/V/</%shref><%spropstat><%sprop><%sresourcetype><%scollection/></%sresourcetype></%sprop></%spropstat></%sresponse></%smultistatus>")
            :format(px, ns, px, px, host, px, px, px, px, px, px, px, px, px, px)
        local r, e = Vault.listRemote({ address = "https://dav.example/dav", folder = "/V" }, { request = function() return xml, nil, 207, {} end })
        T.ok(r and next(r) == nil, "pasta vazia válida (" .. (px == "" and "sem prefixo" or px) .. "): " .. tostring(e))
    end
    local empty = { request = function() return '<d:multistatus xmlns:d="DAV:">' .. propResp("/dav/V/", true) .. "</d:multistatus>", nil, 207, {} end }
    -- (7.24: tudo sumiu de uma vez: só quando uma sincronização de mais tarde vê o mesmo)
    res = Vault.sync(cfg, empty)
    T.ok(res and res.removed == 0 and res.held == 3 and exists(d .. "/n1.md"), "sumiram todas: ficam, com aviso")
    local wait = Vault.GONE_WAIT
    Vault.GONE_WAIT = 0
    res = Vault.sync(cfg, empty)
    Vault.GONE_WAIT = wait
    T.eq(res and res.removed, 3, "apagadas no servidor de verdade: saem daqui")
end

T.suite("7.18: cofre: nota que muda no servidor durante a sincronização")
do
    setupVault(nil)
    os.remove(vdir .. "/n2.md"); os.remove(vdir .. "/n3.md")
    local cfg = { address = "https://dav.example/dav", folder = "/V", dir = vdir, manifest = root .. "/m719.lua" }
    writeAll(cfg.manifest, 'return {key="https://dav.example/dav|V",files={["n1.md"]={sig="e1",lmtime=1,lsize=1}}}')
    local srv = { body = "do computador\n", etag = "e1", puts = {} }
    local dav = { request = function(url, opts)
        local m = opts.method or "GET"
        if m == "PROPFIND" then
            local one = propResp("/dav/V/n1.md", false, srv.etag)
            if url:find("n1.md", 1, true) then return "<d:multistatus>" .. one .. "</d:multistatus>", nil, 207, {} end
            local all = "<d:multistatus>" .. propResp("/dav/V/", true) .. one .. "</d:multistatus>"
            if srv.race then srv.etag, srv.race = "e2", nil end -- logo depois da lista
            return all, nil, 207, {}
        elseif m == "PUT" then
            srv.puts[#srv.puts + 1] = url:match("[^/]+$")
            return "", nil, 201, { etag = '"p' .. #srv.puts .. '"' }
        end
        return srv.body, nil, 200, {}
    end }
    srv.race = true
    local res = Vault.sync(cfg, dav)
    T.eq(#srv.puts, 0, "não grava por cima da versão nova do servidor")
    T.eq(#res.errors, 1, "avisa")
    res = Vault.sync(cfg, dav)
    T.eq(res.conflicts, 1, "na próxima, ficam as duas versões")
    T.eq(srv.puts[1], "n1%20%28Kindle%29.md", "a do Kindle sobe com outro nome")
    T.eq(io.open(vdir .. "/n1.md", "rb"):read("*a"), "do computador\n", "a do servidor desce")
end

T.suite("7.18: navegador do cofre: caminho com ../ vindo do servidor")
do
    local dav = { request = function() return "<d:multistatus>" .. propResp("/dav/V/", true) .. propResp("/dav/V/ok.md")
        .. propResp("/dav/V/../../fora.md") .. propResp("/dav/V/%2e%2e/%2e%2e/fora2.md") .. "</d:multistatus>", nil, 207, {} end }
    local l = Vault.listDir({ address = "https://dav.example/dav", folder = "/V" }, "", dav)
    T.eq(#l.notes, 1, "só a nota da pasta")
    T.eq(l.notes[1] and l.notes[1].rel, "ok.md", "e o caminho dela")
end
