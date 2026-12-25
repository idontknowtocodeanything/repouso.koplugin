--[[--
7.19: confere o certificado HTTPS dos servidores que você já usa (o GitHub da
atualização, o WebDAV do cofre e o do Mindwtr). Em Testar configuração, abre a
conexão segura, lê o certificado e fecha, sem mandar pedido, usuário ou senha.
7.21: também antes de cada pedido a eles (Tls.guard). 7.24: um do GitHub que não
confere para sempre, porque de lá vem código. 7.31: num servidor seu, para até
você dizer se confia nele (Tls.ask); a resposta vale para aquele servidor com
aquele certificado. Data vencida (ou o relógio do Kindle errado) nunca para. O
KOReader posterior ao v2026.07.2 confere sozinho; nele, Tls.guard não faz nada.
]]
local Tls = {
    -- (posta pelo plugin) um servidor por linha: "servidor:porta" já conferiu; com a
    -- impressão digital (SHA-256) depois, a pessoa confia nele com esse certificado
    file = nil,
    waiting = {}, -- "servidor:porta" -> { host, port, why, fp, changed }: parou, falta a pessoa responder
    declined = {}, -- "servidor:porta" -> a impressão digital a que ela já disse não, desde que o KOReader abriu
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
    -- 7.31: raízes públicas de reserva (Mozilla, MPL 2.0): a lista do sistema do Kindle é antiga
    RESERVE = ((debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or ".") .. "/exemplo/raizes-https.pem",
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
            if old.who ~= who and who ~= "outro servidor seu" then old.who = old.who .. " e " .. who end
            return
        end
        out[#out + 1] = { host = host, port = port, https = https, who = who }
        seen[host .. ":" .. port] = out[#out]
    end
    for _, h in ipairs(Tls.GITHUB) do add("https://" .. h .. "/", h) end
    local vault = plugin:vaultCloudRef()
    if vault then add(vault.address, "servidor do cofre") end
    if plugin:mindwtrConfigured() then add((plugin:mindwtrSource()), "servidor do Mindwtr") end
    -- 7.31: calendários com senha e a caixa de receitas, se usada
    pcall(function()
        local CalDav, servers = require("repouso_caldav"), require("repouso_mindwtr").cloudServers()
        for _, u in ipairs((plugin:calendarUrls())) do
            if CalDav.isCalDav(u) and CalDav.findServer(u, servers) then add(CalDav.realUrl(u), "servidor do calendário") end
        end
        local box = plugin:getSetting("recipes_inbox") and require("repouso_recipe_inbox").source(plugin)
        if box then add(box.address, "servidor das receitas") end
    end)
    -- 7.21: e os outros que já conferiram
    local f = Tls.file and io.open(Tls.file, "r")
    if f then
        for line in f:lines() do add("https://" .. (line:match("^%S+") or "") .. "/", "outro servidor seu") end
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
--- ctx, caminho da lista (ou nil: este aparelho não tem nenhuma). À lista do
--- sistema soma a de reserva, na mesma conferência: nenhuma conexão a mais.
function Tls.context(ssl, lfs)
    local function try(key, path)
        local cfg = { mode = "client", protocol = "any", verify = "peer",
            options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1" }, -- as do LuaSec
            -- segue até o fim para saber o motivo; a conexão é fechada em seguida
            verifyext = { "lsec_continue" }, [key] = path }
        local ok, ctx = pcall(ssl.newcontext, cfg)
        if ok and ctx and not path:find("^data/") and lfs.attributes(Tls.RESERVE, "mode") == "file" then
            pcall(function() require("ssl.context").locations(ctx, Tls.RESERVE) end) -- sem ela, tudo segue igual
        end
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
local ISSUER_DATE = ISSUER .. ", e a data não vale"
local SELF, OTHER = "certificado feito pelo próprio servidor", "é de outro servidor"

--- O motivo, a partir das mensagens do OpenSSL: "future", "expired" ou
--- "bad" com o texto curto. Outro problema pesa mais que a data.
function Tls.reason(errors)
    local all = {}
    for _, list in pairs(type(errors) == "table" and errors or { { tostring(errors) } }) do
        for _, e in ipairs(type(list) == "table" and list or { list }) do all[#all + 1] = tostring(e):lower() end
    end
    local text = table.concat(all, "; "):gsub("self%-signed", "self signed")
    local function has(s) return text:find(s, 1, true) ~= nil end
    local chain = has("self signed certificate in") -- a raiz veio junto, mas a lista não a conhece
    if has("self signed") and not chain then return "bad", SELF end
    if chain or has("issuer") or has("unable to verify") then return "bad", ISSUER end
    if has("not yet valid") then return "future" end
    if has("expired") then return "expired" end
    return "bad", all[1] and all[1]:sub(1, 60) or "motivo desconhecido"
end

-- O aperto de mão e a conferência numa conexão já com TLS: o resultado, o motivo,
-- se a conexão ficou pronta para uso e, se não confere, a impressão digital.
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
    if w ~= SELF and not Tls.certMatches(cert, host) then c, w = "bad", OTHER end
    -- (com o emissor desconhecido, a biblioteca não chega a dizer da data)
    if w == ISSUER and cert.validat and not cert:validat(os.time()) then w = ISSUER_DATE end
    if c ~= "bad" then return c, w, true end
    -- (um LuaSec sem a impressão digital: a confiança vale para o servidor, com qualquer certificado)
    return c, w, true, tostring(cert.digest and cert:digest("sha256") or "0"):lower()
end

--- Conecta, confere e fecha. Devolve o resultado ("ok", "future", "expired",
--- "bad", "net", "nossl"), o motivo, se deu para ler o certificado e a impressão digital.
function Tls.check(t, ctx, ssl, socket)
    local sock = socket.tcp()
    if not sock then return "net" end
    sock:settimeout(Tls.TIMEOUT)
    sock:settimeout(Tls.TIMEOUT, "t")
    if not sock:connect(t.host, t.port) then sock:close(); return "net" end
    local conn = ssl.wrap(sock, ctx)
    if not conn then sock:close(); return "nossl" end
    local ok, code, why, up, fp = pcall(handshake, conn, t.host, Tls.TIMEOUT, Tls.TIMEOUT)
    pcall(conn.close, conn)
    if not ok then return "nossl" end
    return code, why, up, fp
end

-- ------------------------------------------- 7.21: antes de cada pedido
local function key(host, port) return host .. ":" .. tostring(port or 443) end

-- O que se sabe do servidor: "" (já conferiu), a impressão digital que a pessoa aceitou, ou nil.
local function noted(host, port)
    local f = Tls.file and io.open(Tls.file, "r")
    if not f then return nil end
    local k, found = key(host, port), nil
    for line in f:lines() do
        local name, fp = line:match("^(%S+)%s*(%x*)$")
        if name == k then found = fp end
    end
    f:close()
    return found
end

-- troca a linha do servidor (num arquivo novo: uma queda no meio não perde as outras)
local function note(host, port, fp)
    if not Tls.file then return false end
    local k, keep = key(host, port), {}
    local f = io.open(Tls.file, "r")
    if f then
        for line in f:lines() do if line:match("^%S+") ~= k then keep[#keep + 1] = line .. "\n" end end
        f:close()
    end
    keep[#keep + 1] = k .. (fp ~= "" and " " .. fp or "") .. "\n"
    local tmp = Tls.file .. ".novo"
    f = io.open(tmp, "w")
    local ok = f and f:write(table.concat(keep))
    if f then ok = f:close() and ok end
    return ok and os.rename(tmp, Tls.file) or false
end

--- O certificado deste servidor já conferiu uma vez neste Kindle?
function Tls.known(host, port) return noted(host, port) == "" end
function Tls.remember(host, port) if not Tls.known(host, port) then note(host, port, "") end end
--- 7.31: a pessoa confia neste servidor, com este certificado (até ele mudar).
function Tls.trust(host, port, fp) return fp ~= "" and note(host, port, fp) end
function Tls.trusts(host, port, fp) return (fp or "") ~= "" and noted(host, port) == fp end

local function isGithub(host)
    host = "." .. host
    return host:find("%.github%.com$") ~= nil or host:find("%.githubusercontent%.com$") ~= nil
end

--- 7.24: do GitHub vem código que roda no Kindle: um certificado que não confere
--- para sempre, mesmo na primeira vez. Só um emissor desconhecido por uma lista
--- que não é a do KOReader não prova nada (a do sistema do Kindle é antiga).
local function strict(host, why, list)
    return isGithub(host) and (why ~= ISSUER and why ~= ISSUER_DATE or tostring(list):find("^data/") ~= nil)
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
    if not ours and not noted(host, port) then return nil end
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
            local okh, code, why, up, fp = pcall(handshake, tls, host, block, total)
            if not okh then return nil, "a conexão segura falhou" end
            if code == "ok" then Tls.remember(host, port); return 1 end
            if not up then return nil, code == "net" and "timeout" or why end
            if code == "bad" and not Tls.trusts(host, port, fp) then
                local github, before = strict(host, why, list), noted(host, port)
                if github or before or not isGithub(host) then
                    state.refused, state.github = why, github
                    if not github then
                        Tls.waiting[key(host, port)] = { host = host, port = port, why = why, fp = fp, changed = before ~= nil }
                    end
                    return nil, "certificado recusado"
                end
            end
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
    return string.format(tr("não confere (%s)"), tr(tostring(why)))
end

local ASKED = { [SELF] = "foi feito pelo próprio servidor", [ISSUER_DATE] = "o Kindle não reconhece quem o emitiu, e a data não vale",
    [OTHER] = "é de outro servidor" }

--[[--
7.31: a pergunta, um servidor por vez, numa ação da pessoa. Devolve true se vai
perguntar. `o`: { again = refazer o que parou, no = ela não confia em nenhum,
force = pergunta de novo o que já teve "Não enviar", list = no lugar de Tls.waiting }.
]]
function Tls.ask(plugin, o)
    local T, list = require("repouso_i18n").T, {}
    for _, t in pairs(o.list or Tls.waiting) do
        if (t.fp or "") ~= "" and (o.force or Tls.declined[key(t.host, t.port)] ~= t.fp) then list[#list + 1] = t end
    end
    local D = package.loaded["repouso_main"] or {}
    if #list == 0 or D._suspended or plugin._closed or require("device").screen_saver_mode then return false end
    Tls.waiting = {}
    table.sort(list, function(a, b) return key(a.host, a.port) < key(b.host, b.port) end)
    local Safe, i, trusted = require("repouso_safe"), 0, false
    local function nextOne()
        i = i + 1
        local t = list[i]
        if not t then
            local fn = trusted and o.again or not trusted and o.no
            return fn and fn()
        end
        local text
        if t.why == ISSUER then -- nome e data certos: pode ser só a lista do Kindle, que é antiga
            text = string.format(t.changed and T("O certificado de %s mudou, e o Kindle não reconhece quem o emitiu.")
                or T("O Kindle não reconhece quem emitiu o certificado de %s."), t.host) .. "\n\n"
                .. T("Nada foi enviado. Confie só se você conhece este servidor.")
        else
            text = string.format(t.changed and T("O certificado de %s mudou e não confere: %s.")
                or T("O certificado de %s não confere: %s."), t.host, T(ASKED[t.why] or "não é válido")) .. "\n\n"
                .. T("Nada foi enviado. Confie só se este servidor for seu.")
        end
        require("repouso_popup").confirm({
            text = text,
            ok_text = T("Confiar neste servidor"), cancel_text = T("Não enviar"),
            ok_callback = Safe.later("certificado", function()
                Tls.declined[key(t.host, t.port)] = nil
                if Tls.trust(t.host, t.port, t.fp) then trusted = true
                else require("repouso_popup").brief(T("Não foi possível gravar.")) end
                nextOne()
            end),
            cancel_callback = Safe.later("certificado", function()
                Tls.declined[key(t.host, t.port)] = t.fp
                nextOne()
            end),
        })
    end
    nextOne()
    return true
end

--- Confere todos. Devolve as linhas para a tela, as mesmas sem identificar o
--- servidor da pessoa, um resumo (também sem identificar) para o Diagnóstico e
--- os servidores parados (7.21), para Tls.ask.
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
        local code, why, up, fp
        if not t.https then code = "http"
        elseif not usable then code = "nossl"
        elseif not ctx then code = "nolist"
        else code, why, up, fp = Tls.check(t, ctx, ssl, socket) end
        if code == "ok" then Tls.remember(t.host, t.port) end
        local mine = code == "bad" and Tls.trusts(t.host, t.port, fp)
        local bad = not mine and code == "bad" or code == "future" or code == "expired"
        wrong = wrong or bad
        local mark = code == "ok" and "✓ " or bad and "✗ " or "· "
        local phrase, shown, more = Tls.phrase(code, why, now), Tls.phrase(code, why, now, T), ""
        if mine then
            more = ". Você confia nele"
        elseif code == "bad" and up and strict(t.host, why, list) then
            stopped = true
            more = ". Por isso a atualização não é baixada: tente em outra rede"
        elseif code == "bad" and up and (noted(t.host, t.port) or not isGithub(t.host)) then
            stopped = true
            refused[#refused + 1] = { host = t.host, port = t.port, why = why, fp = fp,
                changed = noted(t.host, t.port) ~= nil }
            more = ". O Repouso só usa este servidor se você confiar nele"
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
