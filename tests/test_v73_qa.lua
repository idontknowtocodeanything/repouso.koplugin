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
    Panels.forgetNote(plug, nil) -- não quebra
    T.ok(true, "forgetNote(nil) não quebra")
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
    T.eq(table.concat(names, " "), "full=true reading=false agenda=true almanac=true cover=false calm=false", "bloco do clima só onde ajuda")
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
    T.ok(p._more and p._more[1].text == "Copiar", "Copiar primeiro")
    T.ok(p._more_title:find("parágrafo", 1, true), "o trecho aparece em cima")
    local names = {}
    for _, e in ipairs(p._more) do names[#names + 1] = e.text end
    T.eq(table.concat(names, " · "), "Copiar · Anotar trecho em Trechos · Traduzir", "ações da seleção (7.5: + Traduzir, como no KOReader)")
    p._more[1].callback()
    T.eq(Popup.clipboard, "parágrafo", "copiado")
    p._more[2].callback()
    local f = io.open(d .. "/Trechos.md"); local body = f and f:read("*a") or ""; if f then f:close() end
    T.ok(body:find("> parágrafo", 1, true) and body:find("— Manchete", 1, true), "trecho como citação com a origem")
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
