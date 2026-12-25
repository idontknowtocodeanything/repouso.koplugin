-- 7.5: listagem do cofre numa consulta só (Depth: infinity) com recuo para
-- pasta por pasta; listagem em partes quando o prazo acaba (retoma depois).
local T = require("testlib")
require("stubs")
local Vault = require("repouso_vault")
local lfs = require("libs/libkoreader-lfs")

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v75"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function exists(p) return lfs.attributes(p, "mode") ~= nil end

-- servidor falso: /dav/V/ com pastas a, a/b, c
local FILES = { ["n1.md"] = 10, ["a/n2.md"] = 20, ["a/b/n3.md"] = 30, ["c/n4.md"] = 40 }
local DIRS = { "a", "a/b", "c" }
local function resp(rel, dir, size)
    local href = "/dav/V/" .. rel .. (dir and (rel ~= "" and "/" or "") or "")
    if dir then
        return "<d:response><d:href>" .. href .. "</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>"
    end
    return "<d:response><d:href>" .. href .. "</d:href><d:propstat><d:prop><d:resourcetype/><d:getetag>\"e" .. size
        .. "\"</d:getetag><d:getcontentlength>" .. size .. "</d:getcontentlength></d:prop></d:propstat></d:response>"
end
local function server(opts)
    local s = { log = {} }
    function s.request(url, o)
        local depth = o.headers and o.headers.Depth
        s.log[#s.log + 1] = depth
        local rel = url:match("^https://dav%.example/dav/V/?(.-)/?$") or ""
        rel = rel:gsub("%%20", " ")
        if depth == "infinity" and opts.refuse then return nil, "HTTP 403", 403 end
        if opts.slow_after and #s.log > opts.slow_after then opts.c.deadline = os.time() - 1 end
        local deep = depth == "infinity" and not opts.one_level
        local xs = { '<d:multistatus xmlns:d="DAV:">', resp(rel, true) }
        local pre = rel == "" and "" or rel .. "/"
        for _, d in ipairs(DIRS) do
            if d:sub(1, #pre) == pre and d ~= rel and (deep or not d:sub(#pre + 1):find("/")) then xs[#xs + 1] = resp(d, true) end
        end
        for f, size in pairs(FILES) do
            if f:sub(1, #pre) == pre and (deep or not f:sub(#pre + 1):find("/")) then xs[#xs + 1] = resp(f, false, size) end
        end
        xs[#xs + 1] = "</d:multistatus>"
        return table.concat(xs), nil, 207, {}
    end
    return s
end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function conf(extra)
    local c = { address = "https://dav.example/dav", folder = "/V", manifest = root .. "/m.lua" }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

T.suite("7.5: o cofre inteiro numa consulta (Depth: infinity)")
Vault._no_infinity = {}
local s = server({})
local r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas listadas")
T.eq(#s.log, 1, "uma consulta só")
T.eq(s.log[1], "infinity", "pedida com Depth: infinity")

T.suite("7.5: servidor recusa infinity: pasta por pasta")
Vault._no_infinity = {}
s = server({ refuse = true })
r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas listadas mesmo assim")
T.eq(s.log[1], "infinity", "tentou infinity primeiro")
T.eq(#s.log, 5, "1 recusada + 4 pastas")
T.ok(Vault._no_infinity["https://dav.example/dav"], "lembra a recusa nesta sessão")
s = server({})
Vault.listRemote(conf(), s)
T.eq(s.log[1], "1", "na próxima, direto pasta por pasta")

T.suite("7.5: servidor devolve só um nível no infinity")
Vault._no_infinity = {}
s = server({ one_level = true })
r = Vault.listRemote(conf(), s)
T.eq(r and count(r), 4, "as 4 notas (as pastas sem filhos são pedidas)")
T.ok(r and r["a/b/n3.md"] ~= nil, "a nota funda também")

T.suite("7.5: prazo no meio: guarda o que listou e continua depois")
Vault._no_infinity = { ["https://dav.example/dav"] = true }
local c = conf({ deadline = os.time() + 100 })
s = server({ slow_after = 2, c = c })
local err
r, err = Vault.listRemote(c, s)
T.eq(r, nil, "sem lista completa: nada é tratado como apagado")
T.ok(tostring(err):find("tempo esgotado", 1, true), "erro diz tempo esgotado")
T.ok(tostring(err):find("próxima sincronização", 1, true), "e que continua na próxima")
T.ok(exists(root .. "/m.lua.lista"), "listagem parcial guardada")
local before = #s.log
c.deadline = os.time() + 100
s.log = {}
r = Vault.listRemote(c, server({}))
T.eq(r and count(r), 4, "a próxima rodada completa a lista")
T.ok(before == 3, "a primeira rodada pediu 3 pastas (" .. before .. ")")
T.ok(not exists(root .. "/m.lua.lista"), "lista completa: a parcial é apagada")
local s2 = server({})
c.deadline = nil
Vault.listRemote(c, s2)
T.eq(#s2.log, 4, "sem parcial, lista tudo de novo")

T.suite("7.5: parcial velha (mais de 15 min) não vale")
local f = io.open(root .. "/m.lua.lista", "wb")
f:write('return {key="x",at=' .. (os.time() - 3600) .. ',dirs={}}')
f:close()
local s3 = server({})
r = Vault.listRemote(conf(), s3)
T.eq(r and count(r), 4, "lista completa normalmente")
T.ok(not exists(root .. "/m.lua.lista"), "e apaga a velha")

T.suite("7.5: baixar repete uma vez quando a conexão cai (wantread)")
do
    local n, tos = 0, {}
    local flaky = { request = function(url, o)
        n = n + 1; tos[#tos + 1] = o.timeout
        if n == 1 then return nil, "wantread", nil end
        return "texto", nil, 200
    end }
    local body = Vault.getRetry(conf(), "n1.md", flaky)
    T.eq(body, "texto", "a segunda tentativa traz a nota")
    T.eq(n, 2, "duas tentativas")
    T.ok(tos[2][2] > tos[1][2], "a segunda espera mais")
    n = 0
    local gone = { request = function() n = n + 1; return nil, "HTTP 404", 404 end }
    T.eq(Vault.getRetry(conf(), "x.md", gone), nil, "404 não volta nada")
    T.eq(n, 1, "e não repete")
    n = 0
    T.eq(Vault.getRetry(conf({ deadline = os.time() + 2 }), "n1.md", { request = function() n = n + 1; return nil, "wantread" end }), nil, "sem prazo: desiste")
    T.eq(n, 1, "não repete perto do prazo")
end

return T
