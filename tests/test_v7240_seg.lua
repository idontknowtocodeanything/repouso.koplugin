-- 7.24: segurança: a senha de um endereço nunca sai no registro nem no relatório;
-- certificado do GitHub; gravação que o servidor manda para outro endereço;
-- importar só aceita uma tabela.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Http, Tls, Log = require("repouso_http"), require("repouso_tls"), require("repouso_log")

T.suite("7.24: a senha de um endereço não sai do Kindle")
do
    local urls = plug.calendarUrls
    plug.calendarUrls = function() return { "https://ana:SENHA@nuvem.exemplo/cal/TOKEN.ics" }, {} end
    local lines = plug:testSetup({ get = function() return nil, "HTTP 404", 404 end })
    T.ok(lines[1]:find("Calendário 1 (nuvem.exemplo): HTTP 404", 1, true), "Testar configuração: só o servidor")
    plug.calendarUrls = urls
    local dir = Log.dir
    Log.setDir(plug:icsDir())
    Log.add("info", "x (ana:SENHA@nuvem.exemplo) https://ana:SENHA@nuvem.exemplo/a 10:20 fim")
    local tail = Log.tail(1)[1]
    T.ok(tail:find("x (nuvem.exemplo) https://nuvem.exemplo/a 10:20 fim", 1, true), "registro: sem senha, o resto igual")
    local f = io.open(Log.path(), "a"); f:write("linha antiga (ana:SENHA@nuvem.exemplo)\n"); f:close()
    local rep = plug:reportText()
    T.ok(rep:find("linha antiga", 1, true) and not rep:find("SENHA", 1, true), "relatório: limpa também o registro antigo")
    Log.clear(); Log.dir = dir
end

T.suite("7.24: importar aceita só uma tabela")
do
    local read = Dashboard.readExport
    local ok = read('-- nota (do "dono")\r\nreturn {\n  ["a b"] = "x\\"\\\n(y)", n = -1.5e-3, [2] = { true, false, nil }, s = \'--[[\'; }')
    T.ok(ok and ok["a b"] == 'x"\n(y)' and ok.n == -1.5e-3 and ok[2][1] == true and ok.s == "--[[", "tabela comum")
    T.ok(read("\239\187\191return { theme = \"dark\" }").theme == "dark", "salvo pelo Bloco de Notas")
    local t = { q = "a\\\"\n\r\0[[", ["end"] = { 1, { x = 0.1 } }, k = -3, b = false }
    local back = read("return " .. Dashboard._serialize(t))
    T.ok(back and back.q == t.q and back["end"][2].x == 0.1 and back.k == -3 and back.b == false, "o que exporta, importa")
    for what, text in pairs({ ["já compilado"] = string.dump(loadstring("return {}")), ["laço"] = "while true do end return {}",
        ["função"] = "return { a = (function() while true do end end)() }", texto = 'return { a = ("x"):rep(1e9) }',
        ["chamada sem parênteses"] = 'return { a = f"x" }', ["outra chamada"] = "return { a = f{} }", acesso = "return { a = b.c }",
        ["texto longo que esconde"] = 'return { [[ " ]], f(), [[ " ]] }', ["comentário longo"] = 'return { --[[ " ]] f(), --[[ " ]]\n }',
        ["comentário que acaba no \\r"] = "return { -- x\rf() }", ["repetição"] = "return {} repeat until false",
        ["texto aberto"] = 'return { a = "x', vazio = "-- nada", solto = "a = 1 return {}" }) do
        T.eq(read(text), nil, "recusa: " .. what)
    end
end

T.suite("7.24: o certificado do GitHub")
do
    local file = Tls.file
    Tls.file = TESTDIR .. "/certificados-seg.txt"
    local err, list, name
    local deps = { http = {}, lfs = { attributes = function(p) return p == list and "file" or nil end, dir = function() return function() end end },
        socket = { tcp = function() return { settimeout = function() end, close = function() end,
            connect = function(self, h) self.host = h; return 1 end } end },
        ssl = { newcontext = function() return {} end, wrap = function(s) return { settimeout = function() end, sni = function() end,
            close = function() end, dohandshake = function() return true end,
            getpeerverification = function() return not err, err and { { err } } end,
            getpeercertificate = function() return { extensions = function()
                return { ["2.5.29.17"] = { dNSName = { name or s.host } } } end } end } end } }
    local function go(host, e, l, n)
        collectgarbage(); collectgarbage()
        err, list, name = e, l or "data/ca-bundle.crt", n
        local create, state = Tls.guard("https://" .. host .. "/x", false, 4, 8, deps)
        if not create then return "comum" end
        local ok = create():connect()
        return ok and "ok" or state.refused and (state.github and "github" or "parado")
    end
    local SELF, WHO = "self signed certificate", "unable to get local issuer certificate"
    for _, h in ipairs({ "raw.githubusercontent.com", "api.github.com", "codeload.github.com" }) do
        T.eq(go(h, SELF), "github", h .. ": na primeira vez, já para")
        T.eq(go(h, WHO), "github", h .. ": emissor desconhecido")
        T.eq(go(h, nil, nil, "outro.org"), "github", h .. ": certificado de outro")
        T.eq(go(h, "certificate is not yet valid"), "ok", h .. ": relógio errado não impede")
        T.eq(go(h, "certificate has expired"), "ok", h .. ": nem adiantado")
        T.eq(go(h, SELF, "nenhuma"), "comum", h .. ": sem lista de certificados, como antes")
        T.eq(go(h, WHO, "/etc/ssl/cert.pem"), "ok", h .. ": a lista antiga do Kindle não prova nada")
        T.eq(go(h, SELF, "/etc/ssl/cert.pem"), "github", h .. ": mas este ela reconhece")
    end
    T.eq(go("dav.exemplo.org", SELF), "comum", "outro servidor: como antes")
    T.eq(go("naogithub.com", SELF), "comum", "nome parecido não é o GitHub")
    -- em Testar configuração: explica, e não oferece "Usar assim mesmo"
    err, list, name = SELF, "data/ca-bundle.crt", nil
    local screen, _, _, refused = Tls.run(plug, { ssl = deps.ssl, socket = deps.socket, lfs = deps.lfs })
    local all = table.concat(screen, "\n")
    T.ok(all:find("api.github.com: não confere (certificado feito pelo próprio servidor). Por isso a atualização", 1, true), "explica")
    T.ok(#refused == 0 and not all:find("nada foi bloqueado", 1, true), "sem botão que não adiantaria")
    Tls.file = file
    local Cat = require("repouso_gamecat")
    local e = {}
    for k, v in pairs(Cat.LIST[1]) do e[k] = v end
    e.folder = "teste-seg"
    local http = { request = function() return nil, Tls.GITHUB_TEXT end }
    local _, why = Cat.install(e, { http = http, dir = TESTDIR .. "/jogos", cache = TESTDIR .. "/c" })
    T.eq(why, "cert", "jogos: o motivo certo, e não o Wi-Fi")
end

T.suite("7.24: gravação que o servidor manda para outro endereço")
do
    local names, saved = { "ltn12", "socket", "socketutil", "ssl.https", "socket.http" }, {}
    for _, k in ipairs(names) do saved[k] = package.loaded[k] end
    local pre = package.preload["socketutil"]
    package.preload["socketutil"] = function() error("sem socketutil") end
    package.loaded["socketutil"], package.loaded["socket"] = nil, {}
    package.loaded["ltn12"] = { sink = { table = function(t) return function(c) if c then t[#t + 1] = c end return 1 end end },
        source = { string = function(s) return function() return s end end } }
    local sent, routes
    local f = { request = function(q)
        sent[#sent + 1] = { url = q.url, method = q.method, auth = q.headers.Authorization, body = q.source and q.source() }
        local r = routes[q.url] or { 201 }
        if r[3] then q.sink(r[3]) end
        return 1, r[1], r[2] or {}
    end }
    package.loaded["ssl.https"], package.loaded["socket.http"] = f, f
    local function go(method, url, r, body)
        sent, routes = {}, r
        return Http.request(url, { method = method, body = body, headers = { Authorization = "Basic eA==" },
            ok_codes = method == "PUT" and { 201, 204 } or method == "MKCOL" and { 201, 301, 405 } or { 200, 202, 204, 404 } })
    end
    local A = "https://dav.exemplo/c/Minha%20nota.md"
    local function to(code, loc) return { [A] = { code, { location = loc } } } end
    for _, m in ipairs({ "PUT", "DELETE", "PROPFIND", "REPORT" }) do
        local body = m ~= "DELETE" and "TEXTO" or nil
        for what, loc in pairs({ ["outro servidor"] = "https://outro.exemplo/c/Minha%20nota.md", ["sem https"] = "http://dav.exemplo/c/Minha%20nota.md" }) do
            local r, err, code = go(m, A, to(307, loc), body)
            T.ok(r == nil and #sent == 1 and code == 307 and err:find("outro endereço", 1, true), m .. " para " .. what .. ": não vai")
        end
    end
    T.ok(go("PUT", A, to(302, "/entrar?volta=x"), "TEXTO") == nil and #sent == 1, "página de entrada: não conta como gravado")
    T.ok(go("PUT", A, to(303, "Minha%20nota.md"), "TEXTO") == nil and #sent == 1, "303: não é a mesma gravação")
    for code, loc in pairs({ [301] = "/dav/novo/Minha%20nota.md", [308] = "https://dav.exemplo/d/Minha nota.md/" }) do
        T.ok(go("PUT", A, to(code, loc), "TEXTO") and sent[2].body == "TEXTO" and sent[2].auth, "a pasta mudou no servidor: grava lá (" .. code .. ")")
    end
    T.ok(go("PUT", "http://dav.exemplo/n.md", { ["http://dav.exemplo/n.md"] = { 301, { location = "https://dav.exemplo/n.md" } } }, "T")
        and sent[2].auth, "de http para https: segue")
    T.ok(go("MKCOL", "https://dav.exemplo/c/a", { ["https://dav.exemplo/c/a"] = { 301, { location = "https://dav.exemplo/c/a/" } },
        ["https://dav.exemplo/c/a/"] = { 405 } }), "pasta que já existe (barra no fim)")
    T.ok(go("PROPFIND", "https://dav.exemplo/c", { ["https://dav.exemplo/c"] = { 302, { location = "/remote.php/dav/" } },
        ["https://dav.exemplo/remote.php/dav/"] = { 207, nil, "<x/>" } }, "P") == "<x/>" and sent[2].auth, "lista: segue no mesmo servidor")
    routes = to(302, "https://arquivos.exemplo/abc"); routes["https://arquivos.exemplo/abc"] = { 200, nil, "NOTA" }
    T.ok(go("GET", A, routes) == "NOTA" and sent[2].auth == nil, "baixar: segue para outro servidor, sem a senha")
    T.eq(go("PUT", A, { [A] = { 200, nil, "\n<!DOCTYPE HTML><html>entrar" } }, "TEXTO"), nil, "página no lugar da gravação")
    T.ok(go("PUT", A, { [A] = { 200, nil, "" } }, "TEXTO"), "200 vazio, sem ETag: gravado")
    T.ok(go("PUT", A, { [A] = { 201, nil, "<html>201 Created" } }, "TEXTO"), "Apache: 201 com página")
    T.ok(go("GET", A, { [A] = { 200, nil, "<html>" } }), "baixar uma página continua valendo")
    package.preload["socketutil"] = pre
    for _, k in ipairs(names) do package.loaded[k] = saved[k] end
    Http.markUp()
end

local lfs = require("libs/libkoreader-lfs")
local S = require("stubs")
local Vault, VN = require("repouso_vault"), require("repouso_vaultnotes")
local Rename, Draft = require("repouso_noterename"), require("repouso_notedraft")
local Panels = require("repouso_panels")
local root = TESTDIR .. "/v7240seg"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/notas' '" .. root .. "/cofre'")
local function put(p, s, at)
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
    if at then lfs.touch(p, at) end
    require("repouso_vaultnav").invalidate()
end
local function get(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end

T.suite("7.24: Salvar não apaga o que chegou enquanto você escrevia")
do
    local old = {}
    for _, k in ipairs({ "ics_dir", "notes_space", "obsidian_vault" }) do old[k] = plug:getSetting(k) or false end
    plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
    VN._local_made = nil
    local dir = VN.localDir(plug)
    local sc = VN.scope(plug)
    local function press(d, name)
        for _, row in ipairs(d.buttons) do for _, b in ipairs(row) do if b.text == name then return b.callback() end end end
        error("sem o botão " .. name)
    end
    local function edit(text) local d = Panels.noteEdit(plug, "Horta.md"); if text then d.input = text; d.edited_callback() end; return d end
    local note, other = dir .. "/Horta.md", dir .. "/Horta (Kindle).md"
    put(note, "um\n")
    press(edit("um e dois\n"), "Salvar")
    T.ok(get(note) == "um e dois\n" and not get(other), "nada mudou: grava na mesma nota")
    local d = edit("a minha")
    put(note, "a do computador\n")
    press(d, "Salvar")
    T.ok(get(note) == "a do computador\n" and get(other) == "a minha\n", "mudou por baixo: as duas ficam")
    T.ok(tostring(S.shown[#S.shown].text):find("Horta (Kindle)", 1, true), "e diz onde está a sua")
    d = edit("outra minha"); put(note, "de novo\n"); press(d, "Salvar")
    T.ok(get(dir .. "/Horta (Kindle 2).md") == "outra minha\n" and get(other) == "a minha\n", "o nome não repete")
    d = edit("igual\n"); put(note, "igual\n"); press(d, "Salvar")
    T.ok(not get(dir .. "/Horta (Kindle 3).md"), "o mesmo texto dos dois lados: uma só")
    d = edit("sumiu"); os.remove(note); press(d, "Salvar")
    T.eq(get(note), "sumiu\n", "a nota saiu nesse meio-tempo: volta com o seu texto")
    os.remove(other); os.remove(dir .. "/Horta (Kindle 2).md")
    -- rascunho recuperado
    put(note, "base\n")
    press(edit("rascunho"), "Fechar")
    d = edit()
    T.ok(d.input == "rascunho" and not d.description:find("guarda as duas", 1, true), "rascunho da mesma nota: sem aviso")
    press(d, "Fechar")
    put(note, "nova do servidor\n")
    d = edit()
    T.ok(d.input == "rascunho" and d.description:find("guarda as duas", 1, true), "a nota mudou depois do rascunho: avisa")
    d.input = "rascunho e mais"; d.edited_callback(); S.runScheduled(); press(d, "Fechar")
    press(edit(), "Salvar")
    T.ok(get(note) == "nova do servidor\n" and get(other) == "rascunho e mais\n", "mesmo reaberto e mudado: as duas ficam")
    os.remove(other)
    local key = Draft.key("edit", "Horta.md")
    Draft.save(key, "de antes"); lfs.touch(Draft.path(key), os.time() - 100)
    press(edit(), "Salvar")
    T.ok(get(note) == "nova do servidor\n" and get(other) == "de antes\n", "rascunho de uma versão anterior, mais velho que a nota: as duas")
    os.remove(other)
    -- Excluir e desistir: o que foi escrito continua na caixa
    local UIManager = require("ui/uimanager")
    local closed, close0 = {}, UIManager.close
    UIManager.close = function(s, w, ...) closed[w] = true; return close0(s, w, ...) end
    put(note, "base\n")
    d = edit("base e mais, sem salvar"); press(d, "Excluir")
    local ask = S.shown[#S.shown]
    T.ok(ask.ok_callback and not closed[d], "Excluir pergunta com a caixa aberta")
    ask.cancel_callback()
    T.ok(not closed[d] and get(note) == "base\n", "Cancelar: a caixa e a nota ficam")
    press(d, "Salvar")
    T.eq(get(note), "base e mais, sem salvar\n", "e o texto ainda se salva")
    d = edit("outra coisa"); press(d, "Excluir"); S.shown[#S.shown].ok_callback(); S.runScheduled()
    T.ok(closed[d] and not get(note) and not Draft.load(key), "Excluir de verdade: a caixa fecha, sem nota nem rascunho")
    UIManager.close = close0
    -- renomear com um rascunho guardado
    put(note, "# Horta\n\nVeja [[Horta]].\n"); put(dir .. "/Liga.md", "[[Horta]]\n")
    press(edit("# Horta\n\nVeja [[Horta]]. Mais.\n"), "Fechar")
    press((function() local x = Panels.noteEdit(plug, "Liga.md"); x.input = "[[Horta]] e mais\n"; return x end)(), "Fechar")
    T.eq(Rename.run(plug, sc, "Horta.md", "Jardim"), "Jardim.md", "renomeou")
    for rel, want in pairs({ ["Jardim.md"] = "# Jardim\n\nVeja [[Jardim]]. Mais.\n", ["Liga.md"] = "[[Jardim]] e mais\n" }) do
        press(Panels.noteEdit(plug, rel), "Salvar")
        T.eq(get(dir .. "/" .. rel), want, rel .. ": o rascunho segue a troca de nome, sem segunda nota")
        T.ok(not get(dir .. "/" .. rel:gsub("%.md", " (Kindle).md")), rel .. ": uma só")
    end
    -- nota enorme
    local big = string.rep("linha comprida o bastante\n", math.ceil(VN.MAX_READ / 26) + 5)
    local p = dir .. "/Enorme.md"
    put(p, big)
    T.ok(VN.append(dir, "Enorme.md", "fim") and get(p) == big .. "\nfim\n", "nota de mais de 512 KB: acrescenta")
    local ren, sync = os.rename, require("repouso_safe").syncFile
    require("repouso_safe").syncFile = function() return false end
    local ok = VN.append(dir, "Enorme.md", "falhou")
    require("repouso_safe").syncFile = sync
    T.ok(not ok and get(p) == big .. "\nfim\n" and not get(p .. ".repouso-tmp"), "disco cheio no meio: a nota fica como estava")
    os.rename = function() return nil, "não" end -- luacheck: ignore
    ok = VN.append(dir, "Enorme.md", "sem troca")
    os.rename = ren -- luacheck: ignore
    T.ok(ok and get(p) == big .. "\nfim\n\nsem troca\n", "sem a troca de nome no cartão: só acrescenta")
    for k, v in pairs(old) do plug:setSetting(k, v or nil) end
    VN._local_made = nil
end

T.suite("7.24: cofre: o servidor que esvazia e a versão que mudou")
do
    local dir = root .. "/cofre"
    local srv = { files = {}, log = {}, n = 0 }
    local function set(rel, body) srv.n = srv.n + 1; srv.files[rel] = { body = body, etag = '"v' .. srv.n .. '"' } end
    function srv.request(url, o)
        local rel, m = url:match("^https://dav%.exemplo/c/?(.*)$"):gsub("%%20", " "), o.method or "GET"
        srv.log[#srv.log + 1] = m .. " " .. rel .. (o.headers["If-Match"] and " " .. o.headers["If-Match"] or "")
        local f = srv.files[rel]
        if m == "PROPFIND" then
            if rel ~= "" and not f then return nil, "HTTP 404", 404 end
            local out = {}
            if rel == "" then out[1] = "<d:response><d:href>/c/</d:href><d:resourcetype><d:collection/></d:resourcetype></d:response>" end
            for r, e in pairs(rel == "" and srv.files or { [rel] = f }) do
                out[#out + 1] = "<d:response><d:href>/c/" .. r .. "</d:href><d:resourcetype/><d:getetag>" .. e.etag
                    .. "</d:getetag><d:getcontentlength>" .. #e.body .. "</d:getcontentlength></d:response>"
            end
            return '<d:multistatus xmlns:d="DAV:">' .. table.concat(out) .. "</d:multistatus>", nil, 207, {}
        elseif m == "PUT" then
            if srv.race then srv.race(); srv.race = nil; f = srv.files[rel] end
            local want = o.headers["If-Match"]
            if want and (srv.dumb or not f or f.etag ~= want) then return nil, "HTTP 412", 412 end
            set(rel, o.body)
            return "", nil, 204, { etag = srv.files[rel].etag }
        elseif m == "DELETE" then srv.files[rel] = nil; return "", nil, 204, {} end
        return f and f.body, not f and "HTTP 404" or nil, f and 200 or 404, {}
    end
    local cfg = { address = "https://dav.exemplo", folder = "c", dir = dir, manifest = root .. "/m.lua",
        deletes = root .. "/d.lua", renames = root .. "/r.lua" }
    local function sync() srv.log = {}; return Vault.sync(cfg, srv) end
    local function count() local n = 0; for f in lfs.dir(dir) do if f:match("%.md$") then n = n + 1 end end; return n end
    for i = 1, 6 do set("n" .. i .. ".md", "nota " .. i .. "\n") end
    sync()
    T.eq(count(), 6, "seis notas no Kindle")
    local kept = srv.files
    srv.files = {}
    os.remove(dir .. "/n1.md"); Vault.queueDelete(cfg.deletes, "n1.md")
    Vault.queueRename(cfg.renames, "n2.md", "b2.md"); os.rename(dir .. "/n2.md", dir .. "/b2.md")
    local r = sync()
    T.ok(r.removed == 0 and r.held == 4 and count() == 5, "a pasta vazia no servidor: nada sai do Kindle")
    T.ok(Vault.summary(r):find("sumiram do servidor (4)", 1, true), "e avisa: " .. Vault.summary(r))
    T.ok(sync().held == 4 and count() == 5, "logo depois, ainda não")
    T.ok(#Vault.loadDeletes(cfg.deletes) == 1 and #Vault.loadRenames(cfg.renames) == 1, "excluir e renomear esperam")
    srv.files = kept
    r = sync()
    T.ok(not r.held and not srv.files["n1.md"] and not srv.files["n2.md"] and srv.files["b2.md"] and count() == 5, "o servidor voltou: tudo segue")
    T.ok(not get(cfg.manifest):find("gone", 1, true), "e o aviso é esquecido")
    srv.files["n3.md"] = nil
    T.eq(sync().removed, 1, "uma nota apagada lá sai na hora")
    for _, n in ipairs({ "n4", "n5", "n6" }) do srv.files[n .. ".md"] = nil end
    T.ok(sync().held == 3 and count() == 4, "três de quatro: espera")
    local s = get(cfg.manifest):gsub("gone=(%d+)", function(t) return "gone=" .. (t - Vault.GONE_WAIT) end)
    put(cfg.manifest, s)
    T.ok(sync().removed == 3 and count() == 1, "uma hora depois, igual: saem")
    -- a versão que mudou no servidor na hora de enviar
    set("a.md", "um\n"); sync()
    put(dir .. "/a.md", "um e dois\n", os.time() + 5)
    local v = srv.files["a.md"].etag
    sync()
    T.ok(srv.files["a.md"].body == "um e dois\n" and table.concat(srv.log, "|"):find("PUT a.md " .. v, 1, true), "envia dizendo qual versão troca")
    put(dir .. "/a.md", "do Kindle\n", os.time() + 10)
    srv.race = function() set("a.md", "do computador\n") end
    r = sync()
    T.ok(srv.files["a.md"].body == "do computador\n" and r.up == 0 and #r.errors == 1, "mudou nesse instante: não apaga a de lá")
    sync()
    T.ok(get(dir .. "/a.md") == "do computador\n" and get(dir .. "/a (Kindle).md") == "do Kindle\n", "na próxima, as duas ficam")
    srv.dumb = true
    put(dir .. "/a.md", "servidor sem If-Match\n", os.time() + 20)
    T.ok(sync().up == 1 and srv.files["a.md"].body == "servidor sem If-Match\n", "o servidor não sabe comparar: envia como antes")
    srv.files["a.md"].etag = 'W/"x"'; sync()
    put(dir .. "/a.md", "fraca\n", os.time() + 30)
    sync()
    T.ok(srv.files["a.md"].body == "fraca\n" and not table.concat(srv.log, "|"):find("PUT a.md .", 1), "ETag fraca: sem a condição")
end

T.suite("7.24: Exportar não leva a senha do endereço do Mindwtr")
do
    local dir, url = plug:getSetting("ics_dir"), plug:getSetting("mindwtr_url")
    plug:setSetting("ics_dir", root)
    local full = "https://ana:SENHA@dav.exemplo/m@x"
    plug:setSetting("mindwtr_url", full)
    plug:exportSettings()
    local text = get(plug:exportPath())
    T.ok(not text:find("SENHA", 1, true) and text:find('"https://dav.exemplo/m@x"', 1, true), "vai só o endereço")
    plug:importSettings(text)
    T.eq(plug:getSetting("mindwtr_url"), full, "importar aqui não perde a senha")
    plug:importSettings('return { mindwtr_url = "https://novo.exemplo/m" }')
    T.eq(plug:getSetting("mindwtr_url"), "https://novo.exemplo/m", "outro endereço: troca")
    plug:setSetting("mindwtr_url", url); plug:setSetting("ics_dir", dir)
end
os.execute("rm -rf '" .. root .. "'")
