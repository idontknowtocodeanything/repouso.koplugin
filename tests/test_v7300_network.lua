-- 7.30: update that downloads only what changed, waits and continues; fewer settings writes.
local T = require("testlib")
local S = require("stubs")
local bit = require("bit")
local lfs = require("libs/libkoreader-lfs")
local Updater = require("repouso_updater")

local function sha1(s)
    local bxor, band, bor, rol, tobit = bit.bxor, bit.band, bit.bor, bit.rol, bit.tobit
    local h = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 }
    local n = #s
    s = s .. "\128" .. ("\0"):rep((55 - n) % 64) .. "\0\0\0\0"
        .. string.char(band(bit.rshift(n * 8, 24), 255), band(bit.rshift(n * 8, 16), 255), band(bit.rshift(n * 8, 8), 255), band(n * 8, 255))
    for p = 1, #s, 64 do
        local w = {}
        for i = 0, 15 do
            local a, b, c, d = s:byte(p + i * 4, p + i * 4 + 3)
            w[i] = tobit(a * 2 ^ 24 + b * 2 ^ 16 + c * 256 + d)
        end
        for i = 16, 79 do w[i] = rol(bxor(w[i - 3], w[i - 8], w[i - 14], w[i - 16]), 1) end
        local a, b, c, d, e = h[1], h[2], h[3], h[4], h[5]
        for i = 0, 79 do
            local f, k
            if i < 20 then f, k = bor(band(b, c), band(bit.bnot(b), d)), 0x5A827999
            elseif i < 40 then f, k = bxor(b, c, d), 0x6ED9EBA1
            elseif i < 60 then f, k = bor(band(b, c), band(b, d), band(c, d)), 0x8F1BBCDC
            else f, k = bxor(b, c, d), 0xCA62C1D6 end
            a, b, c, d, e = tobit(rol(a, 5) + f + e + k + w[i]), a, rol(b, 30), c, d
        end
        for i, v in ipairs({ a, b, c, d, e }) do h[i] = tobit(h[i] + v) end
    end
    local out = {}
    for i = 1, 5 do out[i] = bit.tohex(h[i]) end
    return table.concat(out)
end
local real_sha2 = { sha1 = sha1 }
package.loaded["ffi/sha2"] = real_sha2

local COMMIT = ("ab12"):rep(10)
local OLD = {
    ["_meta.lua"] = 'return { version = "7.29" }', ["main.lua"] = "return 1", ["README.md"] = "leia",
    ["lib/repouso_a.lua"] = "return 'a'", ["lib/repouso_b.lua"] = "return 'b'", ["lib/repouso_c.lua"] = "return 'c'",
    ["icons/sol.svg"] = "<svg/>",
}
local NEW = {}
for k, v in pairs(OLD) do NEW[k] = v end
NEW["_meta.lua"], NEW["main.lua"] = 'return { version = "7.30" }', "return 2"
NEW["lib/repouso_b.lua"], NEW["lib/repouso_d.lua"] = "return 'b2'", "return 'd'"

-- simulated GitHub. `hook(path, n)`: response instead of the normal one, on the nth time.
local function server(hook, change)
    local sv = { urls = {}, files = {}, seen = {} }
    function sv.get(url)
        sv.urls[#sv.urls + 1] = url
        local path = url:match("raw%.githubusercontent%.com/[^/]+/[^/]+/" .. COMMIT .. "/(.+)$")
            or url:match("/commits/main$") and "COMMIT" or url:match("/git/trees/" .. COMMIT) and "TREE" or url:match("%.git/info/refs") and "REFS"
        if not path then return nil, "HTTP 404", 404 end
        sv.seen[path] = (sv.seen[path] or 0) + 1
        if path ~= "COMMIT" and path ~= "TREE" and path ~= "REFS" and path ~= "files.txt" then sv.files[#sv.files + 1] = path end
        if hook then
            local r = { hook(path, sv.seen[path]) }
            if r[1] ~= nil or r[2] then return r[1], r[2], r[3], r[4] end
        end
        if path == "COMMIT" then return COMMIT end
        return path == "TREE" and "TREE" or NEW[path], NEW[path] and nil or "HTTP 404", 200, {}
    end
    function sv.decodeJSON()
        local t = { tree = { { path = "lib", type = "tree", sha = COMMIT } } }
        for p, d in pairs(NEW) do
            t.tree[#t.tree + 1] = { path = p, type = "blob", size = #d, sha = sha1("blob " .. #d .. "\0" .. d) }
        end
        if change then change(t) end
        return t
    end
    return sv
end
local count = 0
local function plugin(files)
    count = count + 1
    local dir = S.dir .. "/rede" .. count
    for p, d in pairs(files or OLD) do S.write(dir .. "/" .. p, d) end
    return dir
end
local function is(dir, files, msg)
    local bad = {}
    for p, d in pairs(files) do if S.read(dir .. "/" .. p) ~= d then bad[#bad + 1] = p end end
    T.eq(table.concat(bad, ", "), "", msg)
end
local function left(dir) return lfs.attributes(dir .. "/.update", "mode") ~= nil end
local slept
local function opts(more)
    slept = {}
    local o = { sleep = function(s) slept[#slept + 1] = s end }
    for k, v in pairs(more or {}) do o[k] = v end
    return o
end
local function sorted(t) table.sort(t); return table.concat(t, " ") end
local CHANGED = "_meta.lua lib/repouso_b.lua lib/repouso_d.lua main.lua"

T.suite("7.30: baixa só o que mudou")
T.eq(Updater.blobSha(""), "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391", "o sha do git")
local dir, sv = plugin(), server()
local v, n = Updater.install(sv, dir, lfs, opts())
T.ok(v == "7.30" and n == 4, "quatro de oito arquivos")
T.eq(sv.files[1] .. " " .. sv.files[#sv.files], "_meta.lua main.lua", "o _meta primeiro, o main por último")
T.eq(sorted(sv.files), CHANGED, "só os mudados e o novo")
is(dir, NEW, "tudo da versão nova")
is(dir .. "/.anterior", OLD, "a cópia da anterior é completa")
T.ok(not left(dir) and #slept == 0, "sem sobras nem espera")
T.eq(Updater.restore(dir, lfs), "7.29", "volta à anterior")
is(dir, OLD, "inteira")
T.ok(not S.read(dir .. "/lib/repouso_d.lua"), "sem o arquivo que só a nova tinha")

dir = plugin(NEW)
S.write(dir .. "/lib/repouso_a.lua", "return 'x'") -- same size, damaged
os.remove(dir .. "/icons/sol.svg")
S.write(dir .. "/.anterior/main.lua", "return 0")
S.write(dir .. "/.anterior/_meta.lua", OLD["_meta.lua"])
sv = server()
T.eq(Updater.install(sv, dir, lfs, opts()), "7.30", "reinstala a mesma")
T.eq(sorted(sv.files), "_meta.lua icons/sol.svg lib/repouso_a.lua", "baixa o estragado e o que falta")
is(dir, NEW, "consertado")
T.eq(Updater.backupVersion(dir), "7.29", "a anterior guardada continua sendo a 7.29")

T.suite("7.30: sem como conferir, baixa tudo")
local function whole(name, change, sha2)
    package.loaded["ffi/sha2"] = sha2 or real_sha2
    local d, s = plugin(), server(nil, change)
    local ver, c = Updater.install(s, d, lfs, opts())
    package.loaded["ffi/sha2"] = real_sha2
    T.ok(ver == "7.30" and c == 8 and #s.files == 8, name)
    is(d, NEW, name .. ": instalado")
end
whole("árvore cortada", function(t) t.truncated = true end)
whole("árvore sem sha", function(t) t.tree[3].sha = nil end)
whole("sem ffi/sha2", nil, {})
whole("sha2 com defeito", nil, { sha1 = function() return ("0"):rep(40) end })

T.suite("7.30: GitHub ocupado: espera e continua")
local says = {}
local function waiting(on, busy) says[#says + 1] = on and (busy and "ocupado" or "caiu") or "baixando" end
dir = plugin()
sv = server(function(p, k)
    if p == "lib/repouso_b.lua" and k == 1 then return nil, "HTTP 429", 429, { ["retry-after"] = "7" } end
    if p == "lib/repouso_d.lua" and k < 3 then return nil, "closed" end
end)
T.eq(Updater.install(sv, dir, lfs, opts({ waiting = waiting })), "7.30", "instala na mesma vez")
T.eq(table.concat(slept, " "), "7 5 15", "o Retry-After, depois 5 e 15 s")
T.eq(table.concat(says, " "), "ocupado baixando caiu caiu baixando", "diz o que acontece")

dir = plugin()
sv = server(function(p) if p == "lib/repouso_d.lua" then return nil, "HTTP 429", 429 end end)
local _, err, kept = Updater.install(sv, dir, lfs, opts())
T.ok(err:find("HTTP 429") and kept == 2 and sv.seen["lib/repouso_d.lua"] == 3, "desiste na terceira")
is(dir, OLD, "instalação intacta")
T.ok(not S.read(dir .. "/.update/.pronto") and Updater.finishPending(dir, lfs) == nil, "sem a marca, nada é trocado ao abrir")
is(dir, OLD, "ainda intacta")
S.write(dir .. "/.update/lib/repouso_b.lua", "return 'zz'") -- truncated in storage
S.write(dir .. "/.update/velho/x.lua", "sobra")
sv = server()
T.eq(Updater.install(sv, dir, lfs, opts()), "7.30", "tenta de novo")
T.eq(sorted(sv.files), "lib/repouso_b.lua lib/repouso_d.lua main.lua", "aproveita só o que tem o hash certo")
is(dir, NEW, "tudo da nova")
T.ok(not left(dir), "sem sobras")

dir = plugin()
sv = server(function(p) if p == "main.lua" then return nil, "HTTP 429", 429, { ["Retry-After"] = "3600" } end end)
_, _, kept = Updater.install(sv, dir, lfs, opts())
T.ok(#slept == 0 and kept == 3 and sv.seen["main.lua"] == 1, "pediu 1 hora: não espera nem insiste")
sv = server(function(_, k) if k < 3 then return nil, "HTTP 503", 503, { ["Retry-After"] = "20" } end end)
Updater.install(sv, plugin(), lfs, opts())
local sum = 0
for _, s in ipairs(slept) do sum = sum + s end
T.ok(sum == 80, "no máximo 90 s ao todo")
sv = server(function(p) if p == "main.lua" then return nil, "HTTP 404", 404 end end)
T.ok(not Updater.install(sv, plugin(), lfs, opts()) and #slept == 0, "404 não se repete")
sv = server(function(p) if p == "main.lua" then return nil, require("repouso_tls").GITHUB_TEXT end end)
T.ok(not Updater.install(sv, plugin(), lfs, opts()) and #slept == 0, "nem o certificado recusado")

T.suite("7.30: conteúdo errado nunca entra")
dir = plugin()
sv = server(function(p) if p == "lib/repouso_b.lua" then return "return 'xx'" end end)
_, err = Updater.install(sv, dir, lfs, opts())
T.ok(err:find("conteúdo diferente", 1, true) and sv.seen["lib/repouso_b.lua"] == 3, "hash errado: recusa depois de 3")
is(dir, OLD, "instalação intacta")
dir = plugin()
sv = server(function(p, k) if p == "lib/repouso_b.lua" and k == 1 then return "return" end end)
T.eq(Updater.install(sv, dir, lfs, opts()), "7.30", "cortado uma vez: a segunda serve")

T.suite("7.30: queda de energia")
dir = plugin()
pcall(Updater.install, server(function(p) if p == "main.lua" then error("queda") end end), dir, lfs, opts())
T.ok(left(dir) and Updater.finishPending(dir, lfs) == nil, "antes da marca: nada é trocado")
is(dir, OLD, "a 7.29 inteira")
dir = plugin()
local apply = Updater.applyStaged
Updater.applyStaged = function() error("queda") end
pcall(Updater.install, server(), dir, lfs, opts())
Updater.applyStaged = apply
is(dir, OLD, "logo depois da marca: ainda a 7.29")
T.eq(Updater.finishPending(dir, lfs), 4, "a próxima abertura termina")
is(dir, NEW, "a 7.30 inteira"); T.ok(not Updater.halfway(dir, lfs), "e a marca sai")
is(dir .. "/.anterior", OLD, "com a anterior guardada")

-- midway through the swap, and a new attempt in the same session
dir = plugin()
local rename, moves = os.rename, 0
os.rename = function(a, b) -- luacheck: ignore
    if b:find(dir .. "/lib/", 1, true) == 1 then
        moves = moves + 1
        if moves == 2 then return nil, "No space left on device" end
    end
    return rename(a, b)
end
T.ok(not Updater.install(server(), dir, lfs, opts()), "o cartão encheu no meio da troca")
T.ok(S.read(dir .. "/.update/.pronto") and Updater.halfway(dir, lfs), "a marca fica")
moves = 1
sv = server()
T.ok(not Updater.install(sv, dir, lfs, opts()) and #sv.urls == 0 and S.read(dir .. "/.update/.pronto"), "ainda cheio: não perde a marca")
os.rename = rename -- luacheck: ignore
T.eq(Updater.install(server(), dir, lfs, opts()), "7.30", "com espaço, termina")
is(dir, NEW, "a 7.30 inteira"); T.ok(not Updater.halfway(dir, lfs), "e a marca sai")
T.eq(Updater.backupVersion(dir), "7.29", "a anterior ainda é a 7.29")

T.suite("7.30: cartão cheio e Kindle bloqueado")
dir = plugin()
local open = io.open
io.open = function(p, m) -- luacheck: ignore
    if m == "wb" and p:find("/.update/lib/", 1, true) then return nil, "No space left on device" end
    return open(p, m)
end
_, err, kept = Updater.install(server(), dir, lfs, opts())
io.open = open -- luacheck: ignore
T.ok(err:find("gravar", 1, true) and not kept and not left(dir), "devolve o espaço")
is(dir, OLD, "instalação intacta")
sv = server()
local stop = false
sv.get = (function(get) return function(u) stop = u:find("main.lua", 1, true) ~= nil; return get(u) end end)(sv.get)
_, err = Updater.install(sv, dir, lfs, opts({ stop = function() return stop end }))
T.eq(err, Updater.LOCKED, "bloqueou no fim: não troca")
is(dir, OLD, "fica para depois")
sv = server()
Updater.install(sv, dir, lfs, opts({ stop = function() return true end }))
T.eq(#sv.urls, 0, "bloqueado: nenhum pedido")

T.suite("7.30: a janela da atualização")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
Main.current = plug
local UIManager = require("ui/uimanager")
local shown, show = {}, UIManager.show
UIManager.show = function(_, w) shown[#shown + 1] = w.text or "" end
local install, calls = Updater.install, 0
Updater.install = function(_, _, _, o)
    calls = calls + 1
    o.waiting(true, true); o.waiting(false)
    return nil, "lib/x.lua: HTTP 429", 12
end
plug:installUpdate()
T.eq(shown[2], "GitHub ocupado, tentando de novo…", "avisa a espera")
T.ok(shown[#shown]:find("nada mudou", 1, true) and shown[#shown]:find("continua de onde parou", 1, true), "diz que continua")
T.ok(not shown[#shown]:find("HTTP", 1, true), "sem erro técnico")
Main._suspended = true
plug:installUpdate()
T.eq(calls, 1, "bloqueado: não começa")
Main._suspended = nil
Updater.install, UIManager.show = install, show
local I18n = require("repouso_i18n")
for _, lang in ipairs({ "en", "es" }) do
    I18n.setLanguage(lang)
    for _, s in ipairs({ "GitHub ocupado, tentando de novo…", "A conexão falhou, tentando de novo…",
        "O que já foi baixado está guardado: tentando de novo, continua de onde parou." }) do
        T.ok(I18n.T(s) ~= s, lang .. ": " .. s)
    end
end
I18n.setLanguage("pt")

T.suite("7.30: menos gravações dos ajustes")
S.runScheduled()
Main.flushSoft(true)
local st, saves, fine = Main._store(), 0, true
st.flush = function() saves = saves + 1; return fine and st or false end
local function writes(fn) saves = 0; fn(); return saves end
T.eq(writes(function() for _ = 1, 3 do plug:setSetting("travel_mode", true) end end), 1, "o mesmo valor grava uma vez")
T.eq(writes(function() plug:setSetting("travel_mode", nil); plug:setSetting("travel_mode", nil) end), 1, "apagar também")
local rev = Main.settings_rev
plug:setSetting("travel_mode", nil)
T.eq(Main.settings_rev, rev + 1, "a tela continua sabendo")
local t = { "a" }
plug:setSetting("news_groups", t)
t[2] = "b"
T.eq(writes(function() plug:setSetting("news_groups", t) end), 1, "tabela mudada por dentro grava")
T.eq(writes(function() plug:setSoft("news_last", 5); plug:setSetting("travel_mode", nil) end), 1, "leva o que estava pendente")
fine = false
plug:setSetting("panel_clock_step", 5)
fine = true
T.eq(writes(function() plug:setSetting("panel_clock_step", 5) end), 1, "o que não gravou tenta de novo")

local Panels = require("repouso_panels")
rev = Main.settings_rev
T.eq(writes(function() for i = 1, 10 do Panels.markNewsRead(plug, { link = "https://jornal.exemplo/" .. i, title = "n" .. i }) end end), 0,
    "abrir dez notícias não grava na hora")
T.ok(#plug:getSetting("news_read") == 10 and Main.settings_rev > rev, "já valem na tela")
Main._suspended = true
T.eq(writes(function() Main.flushSoft() end), 0, "nada no bloqueio")
Main._suspended = nil
T.eq(writes(function() plug:onPowerOff() end), 1, "ao desligar, uma gravação")
Panels.markNewsRead(plug, { link = "https://jornal.exemplo/11", title = "n11" })
T.eq(writes(function() plug:onCloseWidget() end), 1, "ao fechar o KOReader também")

T.suite("7.31.3: a API do GitHub recusou")
do
    local REFS = "001e# service=git-upload-pack\n0000015b" .. COMMIT .. " HEAD\0multi_ack\n003f" .. COMMIT:reverse()
        .. " refs/heads/main-old\n003d" .. COMMIT .. " refs/heads/main\n003a" .. COMMIT:reverse() .. " refs/tags/v1\n0000"
    local rows = { sha1("blob 1\0x") .. " 1 tests/x.lua" }
    for f, d in pairs(NEW) do rows[#rows + 1] = sha1("blob " .. #d .. "\0" .. d) .. " " .. #d .. " " .. f end
    local LISTED = table.concat(rows, "\n") .. "\n"
    local function refusing(list, code)
        return server(function(path)
            if path == "COMMIT" or path == "TREE" then return nil, "HTTP " .. (code or 403), code or 403 end
            if path == "REFS" then return REFS end
            if path == "files.txt" then return list, not list and "HTTP 404" or nil, list and 200 or 404 end
        end)
    end
    local d, s = plugin(), refusing(LISTED)
    T.eq(Updater.headSha(s), COMMIT, "o commit pela lista de ramos do git, o ramo certo")
    local ver, c = Updater.install(s, d, lfs, opts())
    T.ok(ver == "7.30" and c == 4, "instala mesmo assim: " .. tostring(ver) .. " " .. tostring(c))
    T.eq(sorted(s.files), CHANGED, "e baixa só o que mudou"); is(d, NEW, "tudo da versão nova"); T.eq(#slept, 0, "sem espera")
    ver = Updater.install(refusing(LISTED, 429), plugin(), lfs, opts()); T.eq(ver, "7.30", "com 429 também")
    for name, list in pairs({ ["cortada"] = LISTED:sub(1, -30) .. "\nab", ["outra coisa"] = "<html>", ["sem o plugin"] = rows[1] }) do
        d = plugin(); local v2, e2 = Updater.install(refusing(list), d, lfs, opts())
        T.ok(v2 == nil and tostring(e2):find("403", 1, true), "lista " .. name .. ": não instala"); is(d, OLD, "e nada mudou")
    end
    T.ok(not Updater.install(refusing(nil), plugin(), lfs, opts()), "sem a lista: o erro de antes")
    local off = server(function() return nil, "network unreachable" end)
    Updater.install(off, plugin(), lfs, opts()); T.ok(not off.seen.REFS and not off.seen["files.txt"], "sem rede: não insiste por outro caminho")
end

T.suite("7.31.3: files.txt está em dia")
do
    local List = require("files_list")
    local text, names, inlist, twice = S.read("files.txt"), {}, {}, {}
    for f in text:gmatch("%x+ %d+ (%S+)") do
        if inlist[f] then twice[#twice + 1] = f end
        names[#names + 1] = f; inlist[f] = true
    end
    T.eq(table.concat(twice, " "), "", "nenhum arquivo repetido")
    T.ok(#names > 200, "a lista tem o plugin")
    local missing = {}
    for _, f in ipairs(Updater.localFiles(".", lfs)) do if not inlist[f] then missing[#missing + 1] = f end end
    T.eq(table.concat(missing, " "), "", "nenhum arquivo fora dela")
    local now = List.build(names)
    if now then T.ok(now == text, "rode: luajit tests/files_list.lua") end -- nil: without git
end
