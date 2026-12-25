-- 7.19: certificado HTTPS (só avisa). Tudo com um ssl de mentira: sem rede e sem openssl.
local T = require("testlib")
require("stubs")
local Tls = require("repouso_tls")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }

T.suite("7.19: certificado: só o nome do servidor")
local function host(u) local h, p, s = Tls.hostOf(u); return h and (h .. " " .. p .. " " .. tostring(s)) end
T.eq(host("https://eu:segr@do@Dav.Exemplo.org:8443/pasta?token=1"), "dav.exemplo.org 8443 true",
    "sem usuário, senha e caminho")
T.eq(host("http://[::1]/x"), "::1 443 false", "IPv6 e sem https")
T.eq(host("nada"), nil, "não é endereço")
T.eq(host("https://eu:senha/x"), nil, "endereço estranho não mostra o usuário")
for _, c in ipairs({ { "dav.exemplo.org", "DAV.exemplo.org", true }, { "*.Exemplo.org", "dav.exemplo.org", true },
    { "*.exemplo.org", "a.dav.exemplo.org", false }, { "*.exemplo.org", "exemplo.org", false },
    { "*.org", "exemplo.org", false }, { "d*.exemplo.org", "dav.exemplo.org", false },
    { "*.0.0.1", "127.0.0.1", false }, { "outro.org", "exemplo.org", false } }) do
    T.eq(Tls.nameMatches(c[1], c[2]), c[3], c[1] .. " para " .. c[2])
end
local cert = { extensions = function() return { ["2.5.29.17"] = { dNSName = { "a.org" },
    iPAddress = { "10.0.0.2" } } } end }
T.ok(Tls.certMatches(cert, "10.0.0.2") and not Tls.certMatches(cert, "10.0.0.3") and Tls.certMatches(cert, "a.org"),
    "IP e nome")
T.ok(not Tls.certMatches({ extensions = function() end }, "a.org"), "certificado sem nomes")

T.suite("7.19: certificado: o motivo")
for _, c in ipairs({ { "certificate is not yet valid", "future" }, { "certificate has expired", "expired" },
    { "self-signed certificate", "bad", "próprio servidor" }, { "self signed certificate in certificate chain",
        "bad", "emissor" },
    { "unable to get local issuer certificate", "bad", "emissor" }, { "certificate revoked", "bad",
        "certificate revoked" } }) do
    local code, why = Tls.reason({ { c[1] } })
    T.ok(code == c[2] and (not c[3] or why:find(c[3], 1, true)), c[1])
end
T.eq((Tls.reason({ { "certificate has expired" }, { "self signed certificate" } })), "bad",
    "o emissor pesa mais que a data")

T.suite("7.19: certificado: um resultado por servidor")
plug:setSetting("obsidian_cloud", { name = "x", address = "https://eu:senha@cofre.exemplo.org/dav/segredo" })
plug:setSetting("mindwtr_url", "https://tarefas.exemplo.org/token-1/")
local world, log -- [servidor] = { errors, nomes }
local function fakes(has_list)
    log = {}
    local function socket()
        local s = { settimeout = function(_, v, m) if m == "t" then log.limit = v end end,
            close = function() log.closed = (log.closed or 0) + 1 end }
        function s:connect(h, p) self.host = h; log[#log + 1] = h .. ":" .. p; return world[h] and 1 or nil end
        return s
    end
    return { now = 1766500000, socket = { tcp = socket },
        lfs = { attributes = function(p) return has_list and p == "/etc/ssl/cert.pem" and "file" or nil end,
            dir = function() return function() end end },
        ssl = { newcontext = function(cfg) log.cfg = cfg; return {} end, wrap = function(s)
            local w = world[s.host]
            return { settimeout = s.settimeout, close = s.close, sni = function(_, n) log.sni = n end,
                dohandshake = function() if w.fail then return false, w.fail end return true end,
                getpeerverification = function() return not w.errors, w.errors and { { w.errors } } end,
                getpeercertificate = function() return { extensions = function() return { ["2.5.29.17"] = { dNSName = w.names } } end } end }
        end } }
end
world = { ["raw.githubusercontent.com"] = { names = { "*.githubusercontent.com" } },
    ["api.github.com"] = { names = { "*.github.com" }, errors = "certificate is not yet valid" },
    ["cofre.exemplo.org"] = { names = { "cofre.exemplo.org" }, errors = "self-signed certificate" },
        ["tarefas.exemplo.org"] = { names = { "outro.org" } } }
local screen, anon, summary = Tls.run(plug, fakes(true))
local all = table.concat(screen, "\n")
T.ok(all:find("✓ Certificado de raw.githubusercontent.com: conferido", 1, true), "conferido")
T.ok(all:find("✗ Certificado de api.github.com: ainda não vale em", 1, true) and all:find("confira a data", 1,
    true), "data do Kindle errada")
T.ok(all:find("cofre.exemplo.org: não confere (certificado feito pelo próprio servidor)", 1, true), "autoassinado")
T.ok(all:find("tarefas.exemplo.org: não confere (é de outro servidor)", 1, true), "nome errado")
T.ok(all:find("só usa este servidor se você confiar nele", 1, true), "7.31: diz que parou")
T.ok(#log == 4 and log.closed == 4 and log.limit == Tls.TIMEOUT and log.sni == "tarefas.exemplo.org",
    "abre, confere e fecha, com tempo limite e SNI")
T.ok(log.cfg.verify == "peer" and log.cfg.cafile == "/etc/ssl/cert.pem", "confere pela lista encontrada")
for _, secret in ipairs({ "senha", "segredo", "token", "/dav" }) do T.ok(not all:find(secret, 1, true),
    "tela sem " .. secret) end
local shared = table.concat(anon, "\n") .. summary
T.ok(not shared:find("exemplo", 1, true) and not shared:find("senha", 1, true),
    "registro e Diagnóstico não identificam o servidor")
T.ok(summary:find("servidor do cofre: não confere", 1, true) and summary:find("lista: /etc/ssl/cert.pem", 1, true),
    "resumo")
world["cofre.exemplo.org"], world["tarefas.exemplo.org"] = nil, { fail = "wantread" }
all = table.concat((Tls.run(plug, fakes(true))), "\n")
T.ok(all:find("cofre.exemplo.org: sem resposta", 1, true) and all:find("tarefas.exemplo.org: sem resposta", 1,
    true), "sem rede e servidor mudo")
all = table.concat((Tls.run(plug, fakes(false))), "\n")
T.ok(#log == 0 and all:find("não há lista de certificados neste aparelho", 1, true) and not all:find("✗", 1, true),
    "sem lista: diz, sem conectar")
local d = fakes(true); d.ssl = {}
T.ok(table.concat((Tls.run(plug, d)), "\n"):find("não dá para conferir com esta versão do KOReader", 1, true),
    "LuaSec sem suporte")
plug:setSetting("mindwtr_url", "https://COFRE.exemplo.org:443/x/")
T.eq(#Tls.targets(plug), 3, "mesmo servidor: uma vez só")
plug:setSetting("mindwtr_url", "http://casa.exemplo.org/x/")
T.ok(table.concat((Tls.run(plug, fakes(true))), "\n"):find("casa.exemplo.org: endereço sem https", 1, true),
    "sem https")

T.suite("7.19: certificado: em Testar configuração e no Diagnóstico")
T.ok(plug:diagnosticText():find("Certificados HTTPS: não testados", 1, true), "Diagnóstico antes do teste")
local UIManager, Log = require("ui/uimanager"), require("repouso_log")
local o = { run = Tls.run, setup = plug.testSetup, show = UIManager.show, log = Log.add,
    nm = package.loaded["ui/network/manager"],
    tv = package.loaded["ui/widget/textviewer"] }
package.loaded["ui/network/manager"] = { runWhenOnline = function(_, f) f() end }
package.loaded["ui/widget/textviewer"] = { new = function(_, w) return w end }
local shown, logged
world["cofre.exemplo.org"] = { names = { "cofre.exemplo.org" } }
Tls.run = function(p) return o.run(p, fakes(true)) end
plug.testSetup = function() return { "✓ Calendário" } end
UIManager.show = function(_, w) shown = w.text or shown end
Log.add = function(_, m) logged = m end
plug:testSetupInteractive()
T.ok(shown:find("✓ Certificado de cofre.exemplo.org: conferido", 1, true), "aparece na tela")
T.ok(logged:find("servidor do cofre", 1, true) and not logged:find("exemplo", 1, true), "o registro não identifica")
local diag = plug:diagnosticText()
T.ok(diag:find("servidor do cofre: conferido", 1, true) and not diag:find("cofre.exemplo", 1, true),
    "Diagnóstico depois do teste")
Tls.run = function() error("falhou") end
plug:testSetupInteractive()
T.ok(shown:find("✓ Calendário", 1, true) and shown:find("Certificados: não deu para testar", 1, true),
    "erro no teste não derruba os outros")
Tls.run, plug.testSetup, UIManager.show, Log.add, package.loaded["ui/network/manager"] = o.run, o.setup, o.show,
    o.log, o.nm
package.loaded["ui/widget/textviewer"] = o.tv
for _, k in ipairs({ "obsidian_cloud", "mindwtr_url", "tls_text" }) do plug:setSetting(k, nil) end
