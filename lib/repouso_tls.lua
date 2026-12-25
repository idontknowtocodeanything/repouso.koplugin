--[[--
7.19: confere o certificado HTTPS dos servidores que você já usa (o GitHub da
atualização, o WebDAV do cofre e o do Mindwtr). Em Testar configuração, abre a
conexão segura, lê o certificado e fecha, sem mandar pedido, usuário ou senha.
7.21: também antes de cada pedido a eles (Tls.guard). Um certificado que não
confere só para a conexão se o desse servidor já conferiu uma vez neste Kindle:
quem usa um certificado próprio continua como estava. 7.24: o do GitHub para
sempre, porque de lá vem código. Data vencida (ou o
relógio do Kindle errado) nunca para. O KOReader posterior ao v2026.07.2 confere
sozinho; nele, Tls.guard não faz nada.
]]
local Tls = {
    file = nil, -- a lista dos já conferidos, "servidor:porta" por linha (posta pelo plugin)
    TIMEOUT = 5, -- segundos para conectar e outro tanto para a conexão segura
    -- 7.24: o que a pessoa lê quando a atualização ou um jogo para por isso
    GITHUB_TEXT = "O certificado do GitHub não confere, e nada foi baixado. Tente em outra rede. Se continuar, "
        .. "atualize o KOReader.",
    GITHUB = { "raw.githubusercontent.com", "api.github.com" },
    -- listas de certificados: a do KOReader (caminho relativo à pasta dele) e
    -- as do sistema
    FILES = { "data/ca-bundle.crt", "data/cacert.pem", "/etc/ssl/certs/ca-certificates.crt",
        "/etc/ssl/certs/ca-bundle.crt", "/etc/ssl/cert.pem", "/etc/ssl/ca-bundle.pem",
        "/etc/pki/tls/certs/ca-bundle.crt", "/etc/pki/tls/cert.pem",
        "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem", "/usr/share/ssl/certs/ca-bundle.crt",
        "/usr/share/ssl/cert.pem", "/usr/local/share/certs/ca-root-nss.crt" },
    DIRS = { "/etc/ssl/certs", "/etc/pki/tls/certs", "/usr/share/ssl/certs", "/usr/share/ca-certificates" },
}

--- Servidor e porta de um endereço, sem usuário, senha nem caminho:
--- host, porta, https (ou nil).
function Tls.hostOf(url)
    local scheme, auth = tostring(url or ""):match("^%s*(%a+)://([^/?#%s]*)")
    if not scheme then return nil end
    scheme, auth = scheme:lower(), auth:gsub("^.*@", "")
    local host, port = auth:match("^%[([%x:%.]+)%]:?(%d*)$")
    if not host then host, port = auth:match("^([%w%.%-_]+):?(%d*)$") end
    if not host or (scheme ~= "https" and scheme ~= "http") then return nil end
    return (host:lower():gsub("%.$", "")), tonumber(port) or 443, scheme == "https"
end

--- Os servidores a conferir: { host, port, https, who (nome sem identificar) }.
function Tls.targets(plugin)
    local out, seen = {}, {}
    local function add(url, who)
        local host, port, https = Tls.hostOf(url)
        if not host then return end
        local old = seen[host .. ":" .. port]
        if old then
            if old.who ~= who then old.who = old.who .. " e " .. who end
            return
        end
        out[#out + 1] = { host = host, port = port, https = https, who = who }
        seen[host .. ":" .. port] = out[#out]
    end
    for _, h in ipairs(Tls.GITHUB) do add("https://" .. h .. "/", h) end
    local vault = plugin:vaultCloudRef()
    if vault then add(vault.address, "servidor do cofre") end
    if plugin:mindwtrConfigured() then add((plugin:mindwtrSource()), "servidor do Mindwtr") end
    -- 7.21: e os outros que já conferiram (um calendário com senha)
    local f = Tls.file and io.open(Tls.file, "r")
    if f then
        for line in f:lines() do add("https://" .. line .. "/", "outro servidor seu") end
        f:close()
    end
    return out
end

local function isIp(host) return host:find(":", 1, true) ~= nil or host:match("^%d+%.%d+%.%d+%.%d+$") ~= nil end

--- O nome do certificado vale para `host`? "*.exemplo.org" vale um nível só.
function Tls.nameMatches(name, host)
    name, host = tostring(name):lower():gsub("%.$", ""), tostring(host):lower():gsub("%.$", "")
    if name == host then return true end
    local base = name:match("^%*(%.[^%*]+%.[^%*%.]+)$")
    return base ~= nil and not isIp(host) and host:match("^[^%.]+(%..+)$") == base
end

--- O certificado é deste servidor? (LuaSec não confere o nome.)
function Tls.certMatches(cert, host)
    local san = (cert:extensions() or {})["2.5.29.17"] or {}
    for _, name in ipairs((isIp(host) and san.iPAddress or not isIp(host) and san.dNSName) or {}) do
        if isIp(host) and tostring(name):lower() == host or not isIp(host) and Tls.nameMatches(name, host) then
            return true
        end
    end
    return false
end

--- Contexto do LuaSec com a primeira lista de certificados que abrir:
--- ctx, caminho da lista (ou nil: este aparelho não tem nenhuma).
function Tls.context(ssl, lfs)
    local function try(key, path)
        local cfg = { mode = "client", protocol = "any", verify = "peer",
            options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1" }, -- as do LuaSec
            -- segue até o fim para saber o motivo; a conexão é fechada em seguida
            verifyext = { "lsec_continue" }, [key] = path }
        local ok, ctx = pcall(ssl.newcontext, cfg)
        return ok and ctx or nil
    end
    for _, path in ipairs(Tls.FILES) do
        local ctx = lfs.attributes(path, "mode") == "file" and try("cafile", path)
        if ctx then return ctx, path end
    end
    for _, path in ipairs(Tls.DIRS) do
        if lfs.attributes(path, "mode") == "directory" then
            for name in lfs.dir(path) do
                -- só serve a pasta com os nomes que o OpenSSL procura ("a1b2c3d4.0")
                local ctx = name:match("^%x%x%x%x%x%x%x%x%.%d+$") and try("capath", path)
                if ctx then return ctx, path end
            end
        end
    end
    return nil
end

local ISSUER = "o emissor não está na lista deste aparelho"

--- O motivo, a partir das mensagens do OpenSSL: "future", "expired" ou
--- "bad" com o texto curto. Outro problema pesa mais que a data.
function Tls.reason(errors)
    local all = {}
    for _, list in pairs(type(errors) == "table" and errors or { { tostring(errors) } }) do
        for _, e in ipairs(type(list) == "table" and list or { list }) do all[#all + 1] = tostring(e):lower() end
    end
    local text = table.concat(all, "; "):gsub("self%-signed", "self signed")
    local function has(s) return text:find(s, 1, true) ~= nil end
    if has("self signed certificate in") then return "bad", ISSUER end
    if has("self signed") then return "bad", "certificado feito pelo próprio servidor" end
    if has("issuer") or has("unable to verify") then return "bad", ISSUER end
    if has("not yet valid") then return "future" end
    if has("expired") then return "expired" end
    return "bad", all[1] and all[1]:sub(1, 60) or "motivo desconhecido"
end

-- O aperto de mão e a conferência numa conexão já com TLS: o resultado, o
-- motivo e se a conexão ficou pronta para uso.
local function handshake(conn, host, block, total)
    conn:settimeout(block)
    conn:settimeout(total, "t")
    if not isIp(host) then conn:sni(host) end
    local done, err = conn:dohandshake()
    if not done then
        err = tostring(err):lower()
        if err:find("certificate verify failed", 1, true) then return "bad", "certificado recusado" end
        if err == "closed" or err:find("timeout", 1, true) or err:find("want", 1, true) then return "net" end
        return "bad", "a conexão segura falhou"
    end
    local good, errors = conn:getpeerverification()
    local cert = conn:getpeercertificate()
    if not cert then return "bad", "o servidor não mandou certificado", true end
    local c, w = "ok", nil
    if not good then c, w = Tls.reason(errors) end
    if c ~= "bad" and not Tls.certMatches(cert, host) then return "bad", "é de outro servidor", true end
    return c, w, true
end

--- Conecta, confere e fecha. Devolve o resultado ("ok", "future", "expired",
--- "bad", "net", "nossl"), o motivo e se deu para ler o certificado.
function Tls.check(t, ctx, ssl, socket)
    local sock = socket.tcp()
    if not sock then return "net" end
    sock:settimeout(Tls.TIMEOUT)
    sock:settimeout(Tls.TIMEOUT, "t")
    if not sock:connect(t.host, t.port) then sock:close(); return "net" end
    local conn = ssl.wrap(sock, ctx)
    if not conn then sock:close(); return "nossl" end
    local ok, code, why, up = pcall(handshake, conn, t.host, Tls.TIMEOUT, Tls.TIMEOUT)
    pcall(conn.close, conn)
    if not ok then return "nossl" end
    return code, why, up
end

-- ------------------------------------------- 7.21: antes de cada pedido
local function key(host, port) return host .. ":" .. tostring(port or 443) end

--- O certificado deste servidor já conferiu uma vez neste Kindle?
function Tls.known(host, port)
    local f = Tls.file and io.open(Tls.file, "r")
    if not f then return false end
    local k, found = key(host, port), false
    for line in f:lines() do if line == k then found = true break end end
    f:close()
    return found
end

function Tls.remember(host, port)
    if not Tls.file or Tls.known(host, port) then return end
    local f = io.open(Tls.file, "a")
    if f then f:write(key(host, port), "\n"); f:close() end
end

--- Deixa de exigir o certificado deste servidor (até ele conferir de novo).
function Tls.forget(host, port)
    local f = Tls.file and io.open(Tls.file, "r")
    if not f then return end
    local k, keep = key(host, port), {}
    for line in f:lines() do if line ~= k then keep[#keep + 1] = line .. "\n" end end
    f:close()
    f = io.open(Tls.file, "w")
    if f then f:write(table.concat(keep)); f:close() end
end

local function isGithub(host)
    host = "." .. host
    return host:find("%.github%.com$") ~= nil or host:find("%.githubusercontent%.com$") ~= nil
end

--- 7.24: do GitHub vem código que roda no Kindle: um certificado que não confere
--- para sempre, mesmo na primeira vez. Só um emissor desconhecido por uma lista
--- que não é a do KOReader não prova nada (a do sistema do Kindle é antiga).
local function strict(host, why, list)
    return isGithub(host) and (why ~= ISSUER or tostring(list):find("^data/") ~= nil)
end

-- a lista de certificados é cara de abrir: vale para os pedidos seguintes,
-- até a limpeza da memória
local cache = setmetatable({}, { __mode = "v" })

--- Para um pedido https a um servidor da pessoa (`auth`: leva senha) ou ao
--- GitHub: a função que o LuaSocket usa para abrir a conexão, já conferindo o
--- certificado antes de mandar qualquer coisa, e um estado cujo `refused` traz
--- o motivo se ela parou. nil: segue pelo caminho de sempre.
function Tls.guard(url, auth, block, total, deps)
    deps = deps or {}
    local host, port, https = Tls.hostOf(url)
    if not (host and https and Tls.file) then return nil end
    local ours = auth or url:match("^%a+://[^/?#]*@") or isGithub(host)
    if not ours and not Tls.known(host, port) then return nil end
    local ssl, socket = deps.ssl or require("ssl"), deps.socket or require("socket")
    if ssl.checkhostname or not (ssl.newcontext and ssl.wrap) then return nil end -- o KOReader novo já confere
    if (deps.http or require("socket.http")).PROXY then return nil end
    local ctx, list = cache.ctx, cache.list
    if not ctx then ctx, list = Tls.context(ssl, deps.lfs or require("libs/libkoreader-lfs")) end
    if not ctx then return nil end
    cache.ctx, cache.list = ctx, list
    local state = {}
    return function()
        local conn = { sock = socket.tcp() }
        if not conn.sock then return nil, "sem conexão" end
        -- o resto (send, receive, close, settimeout…) vai direto à conexão de dentro
        setmetatable(conn, { __index = function(_, name)
            local function f(self, ...) return self.sock[name](self.sock, ...) end
            conn[name] = f
            return f
        end })
        function conn:connect(_, _)
            local ok, err = self.sock:connect(host, port)
            if not ok then return nil, err end
            local tls, werr = ssl.wrap(self.sock, ctx)
            if not tls then return nil, werr or "a conexão segura falhou" end
            self.sock = tls
            local okh, code, why, up = pcall(handshake, tls, host, block, total)
            if not okh then return nil, "a conexão segura falhou" end
            if code == "ok" then Tls.remember(host, port); return 1 end
            local github = code == "bad" and up and strict(host, why, list)
            if github or code == "bad" and up and Tls.known(host, port) then
                state.refused, state.github = why, github
                return nil, "certificado recusado"
            end
            if not up then return nil, code == "net" and "timeout" or why end
            return 1
        end
        return conn
    end, state
end

--- A frase de um resultado. `tr`: traduz (a tela); sem ela, em português (o registro).
function Tls.phrase(code, why, now, tr)
    tr = tr or function(s) return s end
    local day = os.date("%d-%m-%Y", now)
    if code == "ok" then return tr("conferido") end
    if code == "nolist" then return tr("não dá para conferir: não há lista de certificados neste aparelho") end
    if code == "nossl" then return tr("não dá para conferir com esta versão do KOReader") end
    if code == "net" then return tr("sem resposta (confira a rede)") end
    if code == "http" then return tr("endereço sem https: a conexão não é protegida") end
    if code == "future" then
        return string.format(tr("ainda não vale em %s, a data do Kindle. Ela parece errada: confira a data e a hora"), day)
    end
    if code == "expired" then return string.format(tr("vencido em %s, a data do Kindle. Confira se ela está certa"), day) end
    return string.format(tr("não confere (%s)"), tostring(why))
end

--- Confere todos. Devolve as linhas para a tela, as mesmas sem identificar o
--- servidor da pessoa, um resumo (também sem identificar) para o Diagnóstico e
--- os servidores parados (7.21).
function Tls.run(plugin, deps)
    deps = deps or {}
    local T = require("repouso_i18n").T
    local now = deps.now or os.time()
    local okS, ssl = pcall(function() return deps.ssl or require("ssl") end)
    local okN, socket = pcall(function() return deps.socket or require("socket") end)
    local usable = okS and okN and type(ssl) == "table" and ssl.newcontext and ssl.wrap
    local ctx, list
    if usable then ctx, list = Tls.context(ssl, deps.lfs or require("libs/libkoreader-lfs")) end
    local screen, anon, brief, refused = {}, {}, {}, {}
    local wrong, stopped = false, false
    for _, t in ipairs(Tls.targets(plugin)) do
        local code, why, up
        if not t.https then code = "http"
        elseif not usable then code = "nossl"
        elseif not ctx then code = "nolist"
        else code, why, up = Tls.check(t, ctx, ssl, socket) end
        if code == "ok" then Tls.remember(t.host, t.port) end
        local bad = code == "bad" or code == "future" or code == "expired"
        wrong = wrong or bad
        local mark = code == "ok" and "✓ " or bad and "✗ " or "· "
        local phrase, shown, more = Tls.phrase(code, why, now), Tls.phrase(code, why, now, T), ""
        if code == "bad" and up and strict(t.host, why, list) then
            stopped = true
            more = ". Por isso a atualização e os jogos não são baixados: tente em outra rede"
        elseif code == "bad" and up and Tls.known(t.host, t.port) then
            stopped = true
            refused[#refused + 1] = t
            more = ". Antes conferia: o Repouso parou de usar este servidor"
        end
        phrase = phrase .. more
        screen[#screen + 1] = mark .. string.format(T("Certificado de %s"), t.host) .. ": " .. shown
            .. (more ~= "" and T(more) or "")
        anon[#anon + 1] = mark .. "Certificado de " .. t.who .. ": " .. phrase
        brief[#brief + 1] = t.who .. ": " .. phrase
    end
    if wrong and not stopped then
        local l = "· Certificados: é só um aviso, nada foi bloqueado"
        screen[#screen + 1], anon[#anon + 1] = T(l), l
    end
    local summary = "Certificados HTTPS (" .. os.date("%d-%m-%Y %H:%M", now) .. ", lista: "
        .. (list or "nenhuma") .. "): " .. table.concat(brief, "; ")
    return screen, anon, summary, refused
end

return Tls
