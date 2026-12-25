-- 7.31: a pergunta do certificado que não confere e o calendário pelo celular (tudo inventado, sem rede)
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Tls, Http, UIManager = require("repouso_tls"), require("repouso_http"), require("ui/uimanager")
local Mindwtr, Vault, Store = require("repouso_mindwtr"), require("repouso_vault"), require("repouso_calendarstore")
local Log, I18n = require("repouso_log"), require("repouso_i18n")
local root = TESTDIR .. "/v7310_rede"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root); plug:setSetting("bg_downloads", false)
local old_file = Tls.file
Tls.file = root .. "/certificados.txt"

-- os módulos de rede do KOReader, de mentira: `world[servidor]` = { err, fp, name, body }
local NAMES = { "ssl", "ssl.https", "socket", "socket.http", "socketutil", "ltn12", "libs/libkoreader-lfs", "ui/network/manager" }
local saved = {}
for _, k in ipairs(NAMES) do saved[k] = package.loaded[k] end
local world, sent, dials = {}, {}, 0
local function put()
    package.loaded.ltn12 = { sink = { table = function(t) return function(c) if c then t[#t + 1] = c end return 1 end end },
        source = { string = function(s) return function() return s end end } }
    package.loaded.socketutil = { LARGE_BLOCK_TIMEOUT = 1, LARGE_TOTAL_TIMEOUT = 1, set_timeout = function() end, reset_timeout = function() end }
    package.loaded.socket = { tcp = function() return { settimeout = function() return 1 end, close = function() end,
        connect = function(self, h) dials = dials + 1; self.host = h; return world[h] and 1 or nil, "timeout" end } end }
    package.loaded.ssl = { newcontext = function() return {} end, wrap = function(s)
        local w = world[s.host]
        return { settimeout = function() return 1 end, sni = function() end, close = function() end,
            dohandshake = function() return true end, getpeerverification = function() return not w.err, w.err and { { w.err } } end,
            getpeercertificate = function() return { digest = function(_, kind) return kind == "sha256" and w.fp or "?" end, validat = function() return not w.late end,
                extensions = function() return { ["2.5.29.17"] = { dNSName = { w.name or s.host } } } end } end }
    end }
    local function request(q)
        if q.create then
            local ok, e = q.create():connect("x", 1)
            if not ok then return nil, e end
        end
        local host = q.url:match("^%a+://([^/]+)")
        sent[#sent + 1] = { host = host, auth = q.headers.Authorization }
        local body = world[host] and world[host].body
        if body then q.sink(body); return 1, world[host].code or 200, {} end
        return 1, 404, {}
    end
    package.loaded["socket.http"], package.loaded["ssl.https"] = { request = request }, { request = request }
    package.loaded["ui/network/manager"] = { isConnected = function() return true end, runWhenOnline = function(_, f) f() end,
        runWhenConnected = function(_, f) f() end, isWifiOn = function() return true end }
end
put()
local SELF = "self-signed certificate"
local function lastAsk() local w = S.shown[#S.shown]; return w and w.ok_text == "Confiar neste servidor" and w or nil end
local function answer(yes)
    local w = lastAsk(); table.remove(S.shown)
    if yes then w.ok_callback() else w.cancel_callback() end
    S.runScheduled()
end
local function get(url) return Http.request(url, { headers = Http.basicAuth("ana", "SENHA") }) end
local function secret(host) for _, s in ipairs(sent) do if s.host == host and s.auth then return true end end return false end
local function fresh() Tls.waiting, Tls.declined, sent, S.shown = {}, {}, {}, {}; Http.markUp() end

T.suite("7.31: certificado que não confere: nada sai antes da resposta")
fresh()
world["casa.exemplo"] = { err = SELF, fp = "AA11", body = "olá" }
local body, err = get("https://casa.exemplo/dav/x")
T.ok(body == nil and #sent == 0 and err:find("o certificado do servidor não confere (", 1, true), "para antes da senha")
T.ok(not Http.isDown(), "e a rede continua boa")
Dashboard._suspended = true
T.eq(Tls.ask(plug, {}), false, "bloqueado: não pergunta"); Dashboard._suspended = nil
local log = {}
T.ok(Tls.ask(plug, { no = function() log.no = true end, again = function() log.again = true end }), "pergunta")
local w = lastAsk()
T.eq(w.text, "O certificado de casa.exemplo não confere: foi feito pelo próprio servidor.\n\nNada foi enviado. Confie só se este servidor for seu.",
    "o servidor e o motivo")
T.eq(w.cancel_text, "Não enviar", "o outro botão")
answer(false)
T.ok(log.no and not log.again and get("https://casa.exemplo/dav/x") == nil and #sent == 0, "Não enviar: continua parado")
T.eq(Tls.ask(plug, {}), false, "e Atualizar agora não insiste com o mesmo certificado")
T.ok(Tls.ask(plug, { force = true, again = function() log.again = true end }), "Testar configuração e escolher servidor perguntam")
answer(true)
T.ok(log.again and get("https://casa.exemplo/dav/x") == "olá" and secret("casa.exemplo"), "Confiar: refaz, e a senha vai")
T.eq(S.read(Tls.file), "casa.exemplo:443 aa11\n", "guardado para este servidor e este certificado")
get("https://casa.exemplo/dav/x"); T.eq(Tls.ask(plug, {}), false, "não pergunta de novo")
T.eq(get("https://casa.exemplo:8443/x"), nil, "outra porta é outro servidor")

T.suite("7.31: o certificado mudou")
fresh()
world["casa.exemplo"].fp = "BB22"
T.ok(get("https://casa.exemplo/dav/x") == nil and #sent == 0, "para de novo")
Tls.ask(plug, {}); T.ok(lastAsk().text:find("^O certificado de casa%.exemplo mudou"), "e diz que mudou"); answer(true)
T.ok(get("https://casa.exemplo/dav/x") and S.read(Tls.file) == "casa.exemplo:443 bb22\n", "vale só o novo")
world["casa.exemplo"].err = nil
get("https://casa.exemplo/dav/x"); T.ok(Tls.known("casa.exemplo", 443), "passou a ter um válido: fica exigido")
world["casa.exemplo"].err = SELF
T.eq(get("https://casa.exemplo/dav/x"), nil, "o certificado antes aceito não volta calado")
local WHO = "unable to get local issuer certificate"
for _, c in ipairs({ { WHO, nil, "O Kindle não reconhece quem emitiu o certificado de outra.exemplo.\n\nNada foi enviado. Confie só se você conhece este servidor." },
    { WHO, "outro.exemplo", "é de outro servidor.\n\nNada foi enviado. Confie só se este servidor for seu." },
    { WHO, nil, "e a data não vale.\n\nNada foi enviado. Confie só se este servidor for seu.", true }, { nil, "outro.exemplo", "é de outro servidor" }, { "certificate revoked", nil, "não é válido" } }) do
    fresh(); world["outra.exemplo"] = { err = c[1], name = c[2], fp = "CC33", late = c[4] }
    get("https://outra.exemplo/x"); Tls.ask(plug, {})
    T.ok(lastAsk() and lastAsk().text:find(c[3], 1, true), "motivo: " .. c[3]); answer(false)
end

fresh() -- a renovação de um aceito por emissor desconhecido
world["outra.exemplo"] = { err = WHO, fp = "CC33" }
get("https://outra.exemplo/x"); Tls.ask(plug, {}); answer(true)
world["outra.exemplo"].fp = "CC44"; get("https://outra.exemplo/x"); Tls.ask(plug, {})
T.ok(lastAsk() and lastAsk().text:find("mudou, e o Kindle não reconhece quem o emitiu", 1, true), "renovou: pergunta de novo"); answer(false)

T.suite("7.31: a lista de reserva")
do
    local path = Tls.RESERVE
    local pem = S.read(path) or ""
    local _, count = pem:gsub("%-%-%-%-%-BEGIN CERTIFICATE%-%-%-%-%-\n[%w+/=\n]+%-%-%-%-%-END CERTIFICATE%-%-%-%-%-\n", "")
    T.ok(count == 29 and #pem < 40960 and pem:find("ISRG Root X1", 1, true) and pem:find("MPL 2.0", 1, true), "inteira, com origem e licença")
    T.ok(require("repouso_updater").wanted("exemplo/raizes-https.pem"), "o atualizador a leva (o da 7.30 também)")
    local ctx_mod, added = package.loaded["ssl.context"], {}
    package.loaded["ssl.context"] = { locations = function(_, f) added[#added + 1] = f; return true end }
    local function lists(first, reserve)
        added = {}
        local ctx = Tls.context({ newcontext = function() return {} end }, { dir = function() return function() end end,
            attributes = function(f) return (f == first or reserve and f == path) and "file" or nil end })
        return ctx and #added
    end
    T.eq(lists("/etc/ssl/cert.pem", true), 1, "soma à lista do sistema")
    T.eq(lists("data/ca-bundle.crt", true), 0, "a do KOReader basta")
    T.eq(lists("/etc/ssl/cert.pem", false), 0, "sem o arquivo (atualizador antigo): como antes")
    package.loaded["ssl.context"] = { locations = function() error("quebrou") end }
    T.eq(lists("/etc/ssl/cert.pem", true), 0, "arquivo estragado: como antes")
    package.loaded["ssl.context"] = ctx_mod
end

T.suite("7.31: servidor com certificado válido: nada muda")
fresh()
world["bom.exemplo"] = { fp = "DD44", body = "olá" }
dials = 0
for _ = 1, 3 do T.eq(get("https://bom.exemplo/x"), "olá", "responde") end
T.ok(dials == 3 and #sent == 3 and next(Tls.waiting) == nil and not Tls.ask(plug, { force = true }), "nenhum pedido a mais, nenhuma pergunta")
world["bom.exemplo"].err = "certificate has expired"
T.eq(get("https://bom.exemplo/x"), "olá", "data vencida (relógio do Kindle) nunca para")

T.suite("7.31: em segundo plano não pergunta nem envia")
local clouds = { { name = "Tarefas", address = "https://tarefas.exemplo/dav", username = "ana", password = "SENHA", folder = "/" },
    { name = "Agenda", address = "https://agenda.exemplo/dav", username = "ana", password = "SENHA", folder = "/" } }
local real_clouds = Mindwtr.cloudServers
Mindwtr.cloudServers = function() return clouds end
fresh()
world["tarefas.exemplo"] = { err = SELF, fp = "EE55", body = '{"tasks":[]}' }
plug:setSetting("mindwtr_cloud", { name = "Tarefas", address = "https://tarefas.exemplo/dav" })
local function run(silent) plug:download(silent, "mindwtr", false); for _ = 1, 6 do S.runScheduled() end end
run(true)
T.ok(#sent == 0 and not lastAsk() and #S.shown == 0, "automática: nada enviado, nada na tela")
T.ok(tostring(Dashboard.diag.mindwtr_error):find("certificado do servidor não confere", 1, true), "o motivo fica onde já aparecia")
run(false)
T.ok(lastAsk() and #S.shown >= 1 and #sent == 0, "Atualizar agora: a pergunta")
answer(true); for _ = 1, 6 do S.runScheduled() end
T.ok(secret("tarefas.exemplo") and Dashboard.diag.mindwtr_error == nil, "confiou: baixa em seguida")
fresh(); world["tarefas.exemplo"].fp = "FF66"; get("https://tarefas.exemplo/x"); local st = Http.state(); Tls.waiting = {}
Http.applyState(st)
T.ok(Tls.waiting["tarefas.exemplo:443"], "e a resposta do processo separado chega ao KOReader")

T.suite("7.31: cofre, CalDAV, receitas e escolher servidor")
fresh()
for _, h in ipairs({ "cofre.exemplo", "agenda.exemplo", "receitas.koofr.exemplo" }) do world[h] = { err = SELF, fp = "1234" } end
local okl, errl = Vault.listDir({ address = "https://cofre.exemplo/dav", user = "ana", pass = "SENHA", folder = "/" }, "", Http)
T.ok(not okl and tostring(errl):find("certificado do servidor", 1, true) and Tls.waiting["cofre.exemplo:443"], "cofre")
local okc, errs = Store.downloadAll(root, { "caldav+https://agenda.exemplo/cal" })
T.ok(okc == 0 and errs[1]:find("certificado do servidor", 1, true) and Tls.waiting["agenda.exemplo:443"], "CalDAV")
local Inbox = require("repouso_recipe_inbox")
local res = Inbox.run({ src = { address = "https://receitas.koofr.exemplo/dav", user = "ana", pass = "SENHA" }, asked = true })
T.ok(res.err == "certificado" and Tls.waiting["receitas.koofr.exemplo:443"], "receitas: " .. tostring(res.err))
T.ok(Inbox.reason("certificado"):find("Testar configuração", 1, true), "com a frase dela")
T.eq(#sent, 0, "nenhuma senha saiu")
Tls.ask(plug, {}); local n = 0
while lastAsk() do n = n + 1; answer(false) end
T.eq(n, 3, "vários servidores: uma pergunta por vez")
fresh()
plug:browseMindwtrFolder(clouds[2], "/")
T.ok(lastAsk() and lastAsk().text:find("agenda.exemplo", 1, true) and #sent == 0, "escolher servidor pergunta")
world["agenda.exemplo"].body = "BEGIN:VCALENDAR\nEND:VCALENDAR\n"
answer(true); T.ok(secret("agenda.exemplo"), "e segue para as pastas")

T.suite("7.31: Testar configuração")
fresh()
Mindwtr.cloudServers = function() return clouds end
plug:setSetting("ics_urls", { "caldav+https://agenda.exemplo/cal", "webcal://bom.exemplo/a.ics" })
world["agenda.exemplo"].fp = "9999"; world["bom.exemplo"] = { fp = "DD44", body = "BEGIN:VCALENDAR\nEND:VCALENDAR\n" }
local hosts = {}
for _, t in ipairs(Tls.targets(plug)) do hosts[t.host] = t.who end
T.eq(hosts["agenda.exemplo"], "servidor do calendário", "confere também o CalDAV")
local lines = table.concat(plug:testSetup(), "\n")
T.ok(lines:find("✓ Calendário 2 (bom.exemplo)", 1, true) and lines:find("✗ Calendário 1 (agenda.exemplo)", 1, true), "webcal e CalDAV testados como ao baixar")
local tv = package.loaded["ui/widget/textviewer"]
package.loaded["ui/widget/textviewer"] = { new = function(_, o) return o end }
world["raw.githubusercontent.com"], world["api.github.com"] = nil, nil
plug:testSetupInteractive()
T.ok(lastAsk() and lastAsk().text:find("agenda.exemplo mudou", 1, true), "e pergunta")
for _ = 1, 5 do if lastAsk() then answer(true) end end
local shown = S.shown[#S.shown].text
T.ok(shown:find("agenda.exemplo: não confere (certificado feito pelo próprio servidor). Você confia nele", 1, true), "depois diz que você confia: " .. shown)
package.loaded["ui/widget/textviewer"] = tv
for lang, t in pairs({ en = "Trust this server", es = "Confiar en este servidor" }) do
    I18n.lang = lang; T.eq(I18n.T("Confiar neste servidor"), t, lang)
end
I18n.lang = "pt"
plug:setSetting("mindwtr_cloud", nil); plug:setSetting("ics_urls", {})
Mindwtr.cloudServers = real_clouds
Tls.file, Tls.waiting, Tls.declined = old_file, {}, {}
for _, k in ipairs(NAMES) do package.loaded[k] = saved[k] end

---------------------------------------------------------------------------
local has_socket, socket = pcall(require, "socket")
if not has_socket or not socket.tcp then return end -- o GitHub não tem o LuaSocket
local Server, Receive = require("repouso_recipe_server"), require("repouso_recipe_receive")
local json = require("json_mini")
local zmqs = {}
local keep = { UIManager.insertZMQ, UIManager.removeZMQ, Server.address, Server.needsFirewall, plug.refreshAll, plug.wizardNext, Log.add, Log.info }
UIManager.insertZMQ = function(_, z) zmqs[#zmqs + 1] = z; return z end
UIManager.removeZMQ = function(_, z) for i = #zmqs, 1, -1 do if zmqs[i] == z then table.remove(zmqs, i) end end end
Server.address = function() return "127.0.0.1" end
Server.needsFirewall = function() return false end
package.loaded["ui/network/manager"] = { runWhenConnected = function(_, f) f() end, isConnected = function() return true end, isWifiOn = function() return true end }
local refreshed, back, logged = 0, 0, {}
plug.refreshAll = function() refreshed = refreshed + 1 end
plug.wizardNext = function() back = back + 1 end
Log.add = function(...) logged[#logged + 1] = table.concat({ ... }, " ") end
Log.info = Log.add
local function req(method, text, path)
    local srv = zmqs[1]
    local c = socket.tcp(); c:settimeout(1); c:connect("127.0.0.1", srv.port); c:settimeout(0)
    c:send(method .. " " .. (path or srv.path) .. " HTTP/1.1\r\nHost: " .. srv.host .. "\r\nOrigin: http://" .. srv.host
        .. "\r\nContent-Length: " .. #(text or "") .. "\r\n\r\n" .. (text or ""))
    local buf, stop = "", socket.gettime() + 3
    repeat
        if zmqs[1] then zmqs[1]:waitEvent() end
        local d, e, p = c:receive(65536); buf = buf .. (d or p or "")
        if e == "closed" then break end
        socket.sleep(0.002)
    until socket.gettime() > stop
    c:close()
    return buf:match("\r\n\r\n(.*)$") or ""
end
local function press(d, name)
    for _, r in ipairs(d.buttons) do for _, b in ipairs(r[1] and r or { r }) do if b.text == name then b.callback(d); return true end end end
    return false
end
local SECRET = "https://calendar.google.com/calendar/ical/ana%40exemplo.com/private-0123abcd/basic.ics"
local function open()
    S.shown = {}
    plug:addUrlDialog()
    local d = S.shown[#S.shown]
    T.ok(press(d, "Pelo celular ›"), "o botão na janela do endereço")
    return Receive.active and Receive.active.popup
end

T.suite("7.31: o endereço do calendário pelo celular")
plug:setSetting("ics_urls", {})
local p = open()
T.ok(p and #zmqs == 1, "a mesma janela do código")
local page = req("GET")
T.ok(page:find('<input id="t" type="url"', 1, true) and not page:find("<textarea", 1, true) and page:find("Endereço secreto no formato iCal", 1, true)
    and not page:find("receita", 1, true) and not page:find("%$%l"), "página de um campo só")
for _, bad in ipairs({ "calendar.google.com/x", "ftp://a.exemplo/x", "javascript:alert(1)", "https://", "https://a b/c", "https://a.exemplo/\nX: 1",
    "https://" .. ("a"):rep(2100), "https://<b>/x", "file:///etc/passwd" }) do
    T.eq(json.decode(req("POST", bad)).s, "no", "recusa " .. bad:sub(1, 24):gsub("%c", " "))
end
T.eq(#plug:getSetting("ics_urls"), 0, "nada guardado")
local j = json.decode(req("POST", "  " .. SECRET .. "\n"))
T.ok(j.s == "ok" and j.m == "Chegou. Agora toque em Adicionar no Kindle." and not j.t, "chegou: " .. tostring(j.m))
T.eq(#plug:getSetting("ics_urls"), 0, "e só entra depois de confirmar no Kindle")
T.eq(p.buttons[1].text, "Adicionar", "o botão")
local function words(x, out, seen)
    if type(x) ~= "table" or seen[x] then return out end
    seen[x] = true
    for k, v in pairs(x) do if type(v) == "string" and k ~= "accepted" then out[#out + 1] = v else words(v, out, seen) end end
    return out
end
local screen = table.concat(words({ p.buttons, p.content or p }, {}, {}), "\n")
T.ok(screen:find("calendar.google.com", 1, true) and not screen:find("private", 1, true) and not screen:find("ana", 1, true), "mostra só o servidor")
p.buttons[1].callback(p); for _ = 1, 3 do S.runScheduled() end
T.ok(#zmqs == 0 and not Receive.active, "fechou com a janela")
T.ok(plug:getSetting("ics_urls")[1] == SECRET and refreshed == 1 and back == 1, "guardado, já baixa e volta à configuração guiada")
local all = table.concat(logged, "\n")
T.ok(not all:find("private", 1, true) and not all:find("exemplo.com", 1, true), "nada no registro")
S.write(Store.cacheFileFor(plug:icsDir(), SECRET), "BEGIN:VCALENDAR\r\nX-WR-CALNAME:Casa\r\nEND:VCALENDAR\r\n")
T.eq(plug:urlItems()[1].text, "Casa · calendar.google.com/…", "na lista: o nome e o servidor")
p = open(); req("POST", SECRET); p.buttons[1].callback(p); for _ = 1, 3 do S.runScheduled() end
T.eq(#plug:getSetting("ics_urls"), 1, "o mesmo não entra duas vezes")
p = open(); req("POST", "webcal://agenda.exemplo/x.ics"); p:onClose(); for _ = 1, 3 do S.runScheduled() end
T.ok(#plug:getSetting("ics_urls") == 1 and back == 3, "✕: descarta e volta")
T.eq(Receive.calendar.read("HTTPS://Agenda.exemplo/A.ics"), "https://Agenda.exemplo/A.ics", "maiúsculas no começo")
T.eq((Receive.calendar.read("caldav https://ana:segredo@nuvem.exemplo/cal")), "caldav+https://ana:segredo@nuvem.exemplo/cal", "CalDAV")
T.eq(select(2, Receive.calendar.read("https://ana:segredo@nuvem.exemplo:8443/cal")), "nuvem.exemplo", "sem usuário e senha na tela")

plug:setSetting("ics_urls", {})
UIManager.insertZMQ, UIManager.removeZMQ, Server.address, Server.needsFirewall, plug.refreshAll, plug.wizardNext, Log.add, Log.info = unpack(keep)
package.loaded["ui/network/manager"] = saved["ui/network/manager"]
