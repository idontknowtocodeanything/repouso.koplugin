-- 7.26: Receitas › Receber do celular: real server on 127.0.0.1, with
-- slow, ill-mannered and huge clients (made-up recipes, sites and names).
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = require("json_mini")
local lfs = require("lfs")
local has_socket, socket = pcall(require, "socket")
if not has_socket then return end -- GitHub does not have LuaSocket: these tests open real connections
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Inbox, Recipes = require("repouso_recipe_inbox"), require("repouso_recipes")
local Server, Receive = require("repouso_recipe_server"), require("repouso_recipe_receive")
local I18n, Http, Popup = require("repouso_i18n"), require("repouso_http"), require("repouso_popup")
local Bg, UIManager = require("repouso_bg"), require("ui/uimanager")
local json = require("json_mini")

local zmqs, cmds = {}, {}
UIManager.insertZMQ = function(_, z) zmqs[#zmqs + 1] = z; return z end
UIManager.removeZMQ = function(_, z) for i = #zmqs, 1, -1 do if zmqs[i] == z then table.remove(zmqs, i) end end end
local ip, clock = "127.0.0.1", 0
Server.address = function() return ip end
Server.now = function() return socket.gettime() + clock end
Server.needsFirewall = function() return true end
Server.execute = function(line) for c in line:gmatch("iptables [^;]+") do cmds[#cmds + 1] = c end return 0 end
Server.MARK = TESTDIR .. "/receber.regra"
Inbox.lookup = function() return { "93.184.216.34" } end
require("repouso_mindwtr").cloudServers = function() return {} end -- no Koofr
local briefs = {}
Popup.brief = function(t) briefs[#briefs + 1] = t end

local function spin(cond, secs)
    local stop = socket.gettime() + (secs or 3)
    repeat
        for _, z in ipairs({ unpack(zmqs) }) do assert(z:waitEvent() == nil) end
        if cond and cond() then return true end
        socket.sleep(0.002)
    until socket.gettime() > stop
    return false
end

local srv
local function dial()
    local c = socket.tcp()
    c:settimeout(1)
    local ok = c:connect("127.0.0.1", srv.port)
    c:settimeout(0)
    return { sock = c, ok = ok, buf = "" }
end
local function read(c)
    local d, err, p = c.sock:receive(65536)
    c.buf = c.buf .. (d or p or "")
    if err and err ~= "timeout" then c.done = true end
    return c.done
end
local function send(c, s)
    local at = 1
    spin(function()
        local last, err, part = c.sock:send(s, at)
        at = (last or part or at - 1) + 1
        if err and err ~= "timeout" then return true end
        return at > #s
    end)
end
local function finish(c, secs)
    spin(function() return read(c) end, secs)
    c.sock:close()
    return tonumber(c.buf:match("^HTTP/1%.1 (%d+)")) or 0, c.buf:match("\r\n\r\n(.*)$") or "", c.buf:match("^(.-)\r\n\r\n") or ""
end
local function raw(s) local c = dial(); send(c, s); return finish(c) end
local function req(method, path, body, h)
    local o = { Host = srv.host, Origin = method == "POST" and "http://" .. srv.host or nil,
        ["Content-Length"] = body and #body or nil }
    for k, v in pairs(h or {}) do o[k] = v or nil end
    local out = { method .. " " .. path .. " HTTP/1.1" }
    for k, v in pairs(o) do out[#out + 1] = k .. ": " .. v end
    return raw(table.concat(out, "\r\n") .. "\r\n\r\n" .. (body or ""))
end
local function post(body, n, h)
    local code, text = req("POST", srv.path .. (n and "/" .. n or ""), body, h)
    return code, code == 200 and json.decode(text) or {}
end
local function status(n) local code, text = req("GET", srv.path .. "/" .. n); return code == 200 and json.decode(text) or {} end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end
local function rules()
    local open = {}
    for _, c in ipairs(cmds) do
        local op, r = c:match("^iptables %-(%u) (.*)$")
        open[r] = (open[r] or 0) + (op == "A" and 1 or -1)
    end
    local n = 0
    for _, v in pairs(open) do n = n + math.abs(v) end
    return n
end
local changes = 0
local function open()
    cmds, briefs, changes = {}, {}, 0
    S.shown = {}
    Receive.open(plug, function() changes = changes + 1 end)
    srv = zmqs[1]
    return Receive.active and Receive.active.popup
end
local function reset()
    if Receive.active then Receive.active:close("teste") end
    S.runScheduled()
    plug:setSetting(Recipes.STATE, nil)
    os.execute("rm -rf '" .. Recipes.dir() .. "'")
    ip, clock = "127.0.0.1", 0
end
local ARROZ = "Arroz da ponte\nIngredientes\n1 xícara de arroz\n2 dentes de alho\nModo de preparo\nRefogue o alho.\nJunte o arroz."

T.suite("7.26: a janela e o endereço")
reset()
package.loaded["ui/network/manager"] = package.loaded["ui/network/manager"] or { runWhenConnected = function(_, fn) fn() end }
T.ok(Receive.available(), "dá para receber")
local p = open()
T.ok(p and srv and #zmqs == 1, "aberta, com o servidor")
T.ok(srv.url:match("^http://127%.0%.0%.1:%d+/%w%w%w%w%-%w%w%w%w%-%w%w%w%w%-%w%w%w%w$"), "endereço curto: " .. #srv.url)
for _, used in ipairs({ 8080, 2222, 8642, 8643, 8644, 8645, 8646 }) do T.ok(srv.port ~= used and srv.port > 1024, "outra porta") end
local first = srv.key
Receive.open(plug)
T.ok(#zmqs == 1, "uma janela por vez")
local code, body, head = req("GET", srv.path)
T.ok(code == 200 and body:find("Cole o link ou o texto da receita", 1, true) and body:find("<textarea", 1, true), "a página")
T.ok(not body:find("%$%l") and not body:find("src=") and not body:find("https?://"), "nada de fora, nada por preencher")
local nonce = head:match("script%-src 'nonce%-(%w+)'")
T.ok(nonce and body:find('<script nonce="' .. nonce .. '">', 1, true), "só o script dela roda")
for _, h in ipairs({ "Cache-Control: no-store", "Referrer-Policy: no-referrer", "X-Content-Type-Options: nosniff",
    "frame-ancestors 'none'", "default-src 'none'", "Connection: close" }) do
    T.ok(head:find(h, 1, true), h)
end
p:onClose()
T.ok(#zmqs == 0 and not Receive.active, "o ✕ fecha o servidor")
T.ok(not dial().ok, "a porta fechou")
open()
T.ok(srv.key ~= first, "outro segredo a cada abertura")

T.suite("7.26: quem não é a página não entra")
local good = srv.path
T.eq((req("GET", "/")), 404, "a raiz")
T.eq((req("GET", good:sub(1, -2) .. "_")), 400, "endereço com letra que não existe")
T.eq((req("GET", good:sub(1, -2) .. (good:sub(-1) == "a" and "b" or "a"))), 404, "segredo errado")
for _, x in ipairs({ good .. "x", good .. "/", good .. "/9", good .. "/1/2", good .. "/../x", "/favicon.ico" }) do
    local c, b = req("GET", x)
    T.ok(c == 404 and b == "", "404 vazio: " .. x:sub(#good + 1))
end
T.eq((req("GET", good, nil, { Host = "mau.exemplo.com" })), 403, "outro nome para o mesmo endereço (DNS)")
T.eq((req("GET", good, nil, { Host = "127.0.0.1" })), 403, "sem a porta")
T.eq((raw("GET " .. good .. " HTTP/1.1\r\n\r\n")), 403, "sem Host")
T.eq((raw("GET " .. good .. " HTTP/1.1\r\nHost: " .. srv.host .. "\r\nHost: x\r\n\r\n")), 400, "dois Hosts")
T.eq((post(ARROZ, nil, { Origin = "http://mau.exemplo.com" })), 403, "de outro site")
T.eq((post(ARROZ, nil, { Origin = "null" })), 403, "de origem escondida")
T.eq((post(ARROZ, nil, { Origin = false })), 403, "sem dizer de onde")
T.eq((post(ARROZ, nil, { ["Sec-Fetch-Site"] = "cross-site" })), 403, "o navegador diz que veio de fora")
T.eq((req("PUT", good, ARROZ)), 405, "outro método")
T.eq((req("POST", good, ARROZ, { ["Content-Length"] = false })), 411, "sem tamanho")
T.eq((req("POST", good, ARROZ, { ["Transfer-Encoding"] = "chunked" })), 411, "em pedaços")
T.eq((req("POST", good, ARROZ, { ["Content-Length"] = "-5" })), 411, "tamanho negativo")
T.eq((raw("\22\3\1\2\0\1\0\1\252\3\3")), 400, "https na porta http")
T.eq((raw("GET " .. good .. " HTTP/1.1\r\nHost " .. srv.host .. "\r\n\r\n")), 400, "cabeçalho torto")
T.eq((raw("GET /" .. ("a"):rep(9000) .. " HTTP/1.1\r\n\r\n")), 400, "cabeçalho enorme")
T.eq((req("POST", good, ("x"):rep(64 * 1024 + 1))), 413, "mais de 64 KB")
T.ok(#Recipes.list() == 0 and #zmqs == 1, "nada entrou, e continua de pé")

T.suite("7.26: um texto vira receita, sem o Koofr")
T.ok(not Inbox.ready(plug), "nenhum Koofr configurado")
local c1, j = post(ARROZ)
T.ok(c1 == 200 and j.s == "ok" and j.m == "Recebida. Pode enviar outra." and j.t == "Arroz da ponte", "resposta: " .. tostring(j.m))
local r = Recipes.get("Arroz da ponte")
T.ok(r and #r.ingredients[1].items == 2 and #r.steps[1].items == 2, "inteira no Kindle")
T.eq(Receive.active.popup.buttons[1].text, "Abrir a receita", "na janela: já não é Cancelar")
T.eq(select(2, post(ARROZ)).n, j.n, "tocou Enviar duas vezes: uma receita só")
T.eq(#Recipes.list(), 1, "uma")
j = select(2, post("\239\187\191# Sopa \"da\" casa <b>\\\r\n\r\n## Ingredientes\r\n- 1 abóbora\r\n## Preparo\r\n1. Cozinhe.\r\n"))
T.ok(j.s == "ok" and j.t:find('Sopa "da" casa', 1, true), "aspas e barras não quebram a resposta")
j = select(2, post("Ideias\n"))
T.ok(j.s == "no" and j.m == "Não achei um link nem uma receita neste texto.", "sem nada dentro: " .. tostring(j.m))
for _, bad in ipairs({ "http://192.168.0.1/admin", "http://localhost/x", "http://127.0.0.1:8080/", "https://ana:segredo@site.exemplo.com/r" }) do
    j = select(2, post(bad))
    T.ok(j.s == "no" and j.m == Inbox.reason("endereco"), "não busca: " .. bad:match("//([^/]+)"))
end
T.eq(count(Recipes.inbox().entries), 0, "e não guarda esses endereços")
Receive.active.popup:onClose(); S.runScheduled()
T.eq(changes, 1, "a lista é refeita ao fechar")

T.suite("7.26: um link é baixado e a página fica sabendo")
reset()
local answers, asked = {}, {}
Http.request = function(url, o)
    asked[#asked + 1] = { url = url, auth = o.headers and o.headers.Authorization }
    local a = answers[url]
    if not a then return nil, "404", 404 end
    if a.code then return nil, "erro", a.code end
    return a.body, nil, 200, { ["content-type"] = "text/html" }
end
Bg.enabled = false
local BOLO = "https://cozinha.exemplo.com/receita/12-bolo-da-serra"
answers[BOLO] = { body = '<html><script type="application/ld+json">{"@type":"Recipe","name":"Bolo da serra","recipeIngredient":["2 ovos"],"recipeInstructions":["Asse."]}</script></html>' }
open()
j = select(2, post("Bolo da serra\n" .. BOLO))
T.ok(j.s == "wait" and j.m == "Baixando do site…" and #asked == 0, "responde antes de baixar")
T.eq(Recipes.list()[1].state, "link", "enquanto isso, está na lista")
S.runScheduled()
j = status(j.n)
T.ok(j.s == "ok" and j.t == "Bolo da serra" and j.m == "Recebida. Pode enviar outra.", "e conta que chegou")
T.ok(#Recipes.list() == 1 and Recipes.list()[1].state == "ok" and count(Recipes.inbox().entries) == 0, "o link virou receita")
T.ok(#asked == 1 and not asked[1].auth, "um pedido só, sem senha nenhuma")
j = select(2, post(BOLO .. "?utm_source=x"))
T.ok(j.s == "ok" and #Recipes.list() == 1, "o mesmo link: não repete")
local NAO = "https://recusa.exemplo.com/pudim-de-leite"
answers[NAO] = { code = 403 }
j = select(2, post(NAO)); S.runScheduled(); j = status(j.n)
T.ok(j.s == "no" and j.old == 1 and j.m:find("^O site não deixou baixar%. Copie o texto"), "recusou: pede o texto")
T.eq(Recipes.get("@" .. next(Recipes.inbox().entries)).state, "failed", "o link fica na lista")
local id = j.n
j = select(2, post("Pudim\nIngredientes\n3 ovos\nPreparo\nAsse.", id))
T.ok(j.s == "ok" and count(Recipes.inbox().entries) == 0, "o texto colado entra no lugar do link")
T.eq(Recipes.get("Pudim").url, NAO, "e guarda de onde veio")
j = select(2, post("https://recusa.exemplo.com/outro")); S.runScheduled()
T.eq(status(j.n).s, "no", "outro link que falhou")
local name = next(Recipes.inbox().entries)
Inbox.apply({ listed = true, seen = {}, new = 0, failed = 0 })
T.ok(Recipes.inbox().entries[name], "a leitura do Koofr não o tira da lista")
local ok, token = Recipes.delete("@" .. name)
T.ok(ok and count(Recipes.inbox().drop) == 0, "excluir: nada a tirar do Koofr")
T.ok(Recipes.restore(token) and Recipes.inbox().entries[name], "desfazer")
local s = Recipes.inbox()
for i = 1, Inbox.MAX_PHONE do s.entries["celular-0-" .. i] = { url = "https://a.exemplo.com/" .. i, sig = "celular", phone = true, keep = true, at = 0 } end
Recipes.setInbox(s)
j = select(2, post("https://b.exemplo.com/novo"))
T.ok(j.s == "no" and j.m == Inbox.reason("links"), "links demais à espera")
reset()
for i = 1, Recipes.MAX do Recipes.save({ title = "R" .. i, ingredients = {}, steps = { { items = { "x" } } } }) end
open()
T.ok(not Receive.active and briefs[1] == Inbox.reason("cheio"), "com 30 receitas, nem abre")

T.suite("7.26: fechou no meio de um download")
reset(); open()
post(BOLO)
Receive.active.popup:onClose()
T.ok(#zmqs == 0, "fechou")
S.runScheduled(); S.runScheduled()
T.ok(changes >= 1 and Recipes.list()[1].state == "ok", "a receita entra assim mesmo, e a lista é refeita")
T.eq(Dashboard._downloads, 0, "e o Wi-Fi pode ser solto")

T.suite("7.26: clientes lentos, muitos e dois celulares")
reset(); open()
local slow = dial(); send(slow, "GET " .. srv.path .. " HTT")
T.eq(spin(function() return #srv.conns == 1 end), true, "esperando o resto")
clock = clock + 6
T.eq(spin(function() return #srv.conns == 0 end), true, "um pedido pela metade cai em 5 s")
slow.sock:close()
slow = dial(); send(slow, "POST " .. srv.path .. " HTTP/1.1\r\nHost: " .. srv.host .. "\r\nOrigin: http://" .. srv.host .. "\r\nContent-Length: 500\r\n\r\nArroz")
spin(nil, 0.05); clock = clock + 16
T.eq(spin(function() return #srv.conns == 0 end), true, "um texto pela metade cai em 15 s")
slow.sock:close()
T.eq(#Recipes.list(), 0, "e não vira receita")
local many = {}
for i = 1, 30 do many[i] = dial(); spin(nil, 0.003) end
T.ok(#srv.conns <= Server.MAX_CONN, "no máximo 8 conexões: " .. #srv.conns)
T.eq((req("GET", srv.path)), 200, "e a página ainda abre no meio delas")
for _, c in ipairs(many) do c.sock:close() end
spin(function() return #srv.conns == 0 end)
local a, b = dial(), dial()
local function text(t) return "POST " .. srv.path .. " HTTP/1.1\r\nHost: " .. srv.host .. "\r\nOrigin: http://" .. srv.host
    .. "\r\nContent-Length: " .. #t .. "\r\n\r\n" .. t end
local t1, t2 = text(ARROZ), text((ARROZ:gsub("ponte", "ilha")))
send(a, t1:sub(1, 150)); send(b, t2:sub(1, 170)); send(a, t1:sub(151)); send(b, t2:sub(171))
local ca, ba = finish(a); local cb, bb = finish(b)
T.ok(ca == 200 and cb == 200 and json.decode(ba).t == "Arroz da ponte" and json.decode(bb).t == "Arroz da ilha", "dois celulares ao mesmo tempo")
local worst, big = 0, dial()
send(big, ("GET / HTTP/1.1\r\nX: "):rep(3000))
for _ = 1, 50 do local t0 = os.clock(); srv:waitEvent(); worst = math.max(worst, os.clock() - t0) end
big.sock:close()
T.ok(worst < 0.05, string.format("nunca prende a tela (%.1f ms)", worst * 1000))

T.suite("7.26: o firewall abre e fecha em par")
local function pair(how, fn)
    reset(); open()
    T.ok(#cmds == 2 and rules() == 2 and lfs.attributes(Server.MARK), how .. ": abriu só a porta dela")
    for _, c in ipairs(cmds) do T.ok(c:find("%-A") and c:find("port " .. srv.port .. " ", 1, true) and c:find("127.0.0.1", 1, true), "regra exata") end
    fn(Receive.active.popup)
    spin(nil, 0.01); S.runScheduled()
    T.ok(rules() == 0 and #cmds == 4 and #zmqs == 0 and not lfs.attributes(Server.MARK) and not Receive.active, how .. ": fechou")
end
pair("Cancelar", function(w) w.buttons[1].callback(w) end)
pair("✕", function(w) w:onClose() end)
pair("bloqueio", function(w) w:onSuspend() end)
pair("Wi-Fi desligado", function(w) w:onNetworkDisconnecting(); w:onNetworkDisconnected() end)
T.eq(briefs[1], "O Wi-Fi caiu.", "e avisa"); T.eq(#briefs, 1, "uma vez")
pair("desligar", function(w) w:onPowerOff() end)
pair("sair do KOReader", function() zmqs[1]:stop() end)
pair("outra rede", function() ip = "127.0.0.9"; clock = clock + 6 end)
pair("10 minutos sem uso", function() clock = clock + 601 end)
pair("um erro no meio", function()
    Receive.active.post = function() error("falha inventada") end
    post(ARROZ)
end)
T.eq(briefs[1], "Algo deu errado. Abra de novo.", "o KOReader continua")
reset()
local f = io.open(Server.MARK, "w"); f:write("192.168.0.7 40123"); f:close()
open()
T.ok(#cmds == 4 and cmds[1]:find("-D INPUT -p tcp -d 192.168.0.7 --dport 40123", 1, true), "o que uma queda deixou sai na próxima abertura")
reset()
f = io.open(Server.MARK, "w"); f:write("1.1.1.1;reboot 40123"); f:close()
cmds = {}; Server.sweep()
T.eq(#cmds, 0, "uma anotação estranha não vira comando")
ip = nil; open()
T.ok(not Receive.active and #cmds == 0 and briefs[1]:find("Wi%-Fi de casa"), "sem endereço na rede de casa: não abre")
ip = "127.0.0.1"

T.suite("7.26: o Wi-Fi é pedido; recusou, nada acontece")
reset()
local NM = { runWhenConnected = function() end, isWifiOn = function() return false end }
local before = package.loaded["ui/network/manager"]
package.loaded["ui/network/manager"] = NM
cmds, briefs = {}, {}
Receive.open(plug)
T.ok(not Receive.active and #zmqs == 0 and #cmds == 0 and #briefs == 0, "nada")
local Wifi, on0, wifi_on = require("repouso_wifi"), Dashboard.wifiOn, false
Dashboard.wifiOn = function() return wifi_on end
NM.runWhenConnected = function(_, fn) wifi_on = true; fn() end
Receive.open(plug)
T.ok(Wifi.busy(), "o Wi-Fi está em uso")
T.eq(Dashboard._downloads, 1, "aberta: ninguém desliga o Wi-Fi")
Receive.active.popup:onClose()
T.ok(Wifi.mine and not Wifi.busy(), "o Wi-Fi que só ela ligou é solto")
Wifi.drop(); Dashboard.wifiOn = on0
package.loaded["ui/network/manager"] = before

T.suite("7.26: o processo do download não segura a porta")
reset()
Bg.enabled = true
local fork = require("fakefork")
local old_fu, old_buf = package.loaded["ffi/util"], package.loaded["string.buffer"]
package.loaded["ffi/util"] = fork
if pcall(require, "string.buffer") then
    open()
    local port, held = srv.port, dial()
    spin(nil, 0.02)
    local done
    local h = Bg.run("teste", function() socket.sleep(1.2); return { x = 1 } end, function() done = true end, 10)
    T.ok(h, "outro processo aberto")
    socket.sleep(0.1)
    Receive.active.popup:onClose()
    held.sock:settimeout(0.5)
    local _, err = held.sock:receive(1)
    T.eq(err, "closed", "a conexão cai na hora")
    local c = socket.tcp(); c:settimeout(0.5)
    T.ok(not c:connect("127.0.0.1", port), "e a porta fecha, com o download ainda andando")
    for _ = 1, 40 do if done then break end; S.runScheduled(); socket.sleep(0.05) end
    T.ok(done, "o download termina")
end
package.loaded["ffi/util"], package.loaded["string.buffer"] = old_fu, old_buf
Bg.enabled = false

T.suite("7.26: nada herda a porta, nada fica pela metade")
reset()
do -- KOReader crashed with the window open and opened again
    local Log = require("repouso_log")
    local h = io.open(Server.MARK, "w"); h:write("192.168.0.7 40123"); h:close()
    cmds = {}; local dir = Log.dir; Log.dir = nil
    Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
    Log.dir = dir or Log.dir
    T.ok(#cmds == 2 and cmds[1]:find("-D", 1, true) and not lfs.attributes(Server.MARK), "a regra de uma queda sai ao iniciar")
end
reset()
local function sockets()
    os.execute("ls -l /proc/self/fd > '" .. TESTDIR .. "/fds'")
    local h = io.open(TESTDIR .. "/fds"); local n = select(2, h:read("*a"):gsub("socket:", "")); h:close()
    return n
end
local none = sockets()
open()
local phone = dial(); spin(function() return #srv.conns == 1 end)
phone.sock:close() -- (this one is the test's)
T.eq(sockets(), none, "um programa aberto pelo KOReader não herda a porta nem a conexão")
do -- another plugin's task, which knows nothing of the server
    local ffi = require("ffi")
    pcall(ffi.cdef, "int fork(void); void _exit(int); int usleep(unsigned int); int waitpid(int, int *, int);")
    local port, pid = srv.port, ffi.C.fork()
    if pid == 0 then ffi.C.usleep(600000); ffi.C._exit(0) end
    Receive.active.popup:onClose()
    local c = socket.tcp(); c:settimeout(0.3)
    T.ok(not c:connect("127.0.0.1", port), "outra tarefa ainda andando: a porta fechou")
    ffi.C.waitpid(pid, nil, 0)
end
reset()
local exec = Server.execute
Server.execute = function(line) exec(line); if line:find("-A", 1, true) then error("falha inventada") end end
open()
T.ok(not Receive.active and #zmqs == 0 and rules() == 0 and not lfs.attributes(Server.MARK),
    "erro ao abrir: porta e regra saem")
T.ok(briefs[1] and briefs[1]:find("Não deu para abrir", 1, true), "e avisa")
Server.execute = exec
Dashboard._suspended = true
open(); T.ok(not Receive.active and #cmds == 0, "o Wi-Fi chegou depois do bloqueio: não abre")
Dashboard._suspended = nil
local t0 = os.clock()
Inbox.read("T\nPreparo\n1. " .. (": "):rep(30000) .. "z")
T.ok(os.clock() - t0 < 1, string.format("um texto feito para travar (%.2f s)", os.clock() - t0))

T.suite("7.26: inglês e espanhol")
reset()
local src = ""
for _, n in ipairs({ "receive", "inbox" }) do
    local h = io.open("lib/repouso_recipe_" .. n .. ".lua"); src = src .. h:read("*a"); h:close()
end
for _, lang in ipairs({ "en", "es" }) do
    I18n.lang = lang
    local dict = I18n.DICT[lang]
    for t in src:gmatch('%f[%w]T%("([^"]+)"%)') do T.ok(dict[t], lang .. ": " .. t) end
    for t in src:match("local PASTE = (%b{})"):gmatch('"([^"]+)"') do T.ok(dict[t], lang .. ": " .. t) end
    open()
    local _, page = req("GET", srv.path)
    T.ok(page:find('<html lang="' .. lang .. '">', 1, true) and page:find(lang == "en" and ">Send<" or ">Enviar<", 1, true), "a página em " .. lang)
    reset()
end
I18n.lang = "pt"
os.remove(Server.MARK)
