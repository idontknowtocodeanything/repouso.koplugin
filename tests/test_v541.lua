-- 5.4.1: an update interrupted midway doesn't leave the plugin broken.
local T = require("testlib")
require("stubs")
local Updater = require("repouso_updater")
local lfs = require("libs/libkoreader-lfs")

local base = os.tmpname(); os.remove(base); lfs.mkdir(base)
local n = 0
local function newDir()
    n = n + 1
    local d = base .. "/p" .. n
    lfs.mkdir(d); lfs.mkdir(d .. "/.update")
    return d
end
local function put(path, text) local f = assert(io.open(path, "wb")); f:write(text); f:close() end
local function get(path) local f = io.open(path, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function exists(path) return get(path) ~= nil end

T.suite("5.4.1: troca interrompida pela 5.3.1 termina ao abrir")
local d = newDir()
-- already swapped (new): _meta.lua and one module; main.lua and another module missing
put(d .. "/_meta.lua", 'return { version = "5.4.1" }')
put(d .. "/repouso_a.lua", "return 'novo a'")
put(d .. "/repouso_b.lua", "return 'velho b'")
put(d .. "/main.lua", "return 'velho main'")
put(d .. "/.update/repouso_b.lua", "return 'novo b'")
put(d .. "/.update/main.lua", "return 'novo main'")
T.eq(Updater.finishPending(d, lfs), 2, "trocou os 2 que faltavam")
T.eq(get(d .. "/main.lua"), "return 'novo main'", "main.lua novo")
T.eq(get(d .. "/repouso_b.lua"), "return 'novo b'", "módulo novo")
T.ok(not exists(d .. "/.update/main.lua"), "pasta temporária limpa")
T.eq(Updater.finishPending(d, lfs), nil, "nada mais a fazer na próxima vez")

T.suite("5.4.1: queda durante o download não mexe em nada")
d = newDir()
put(d .. "/_meta.lua", 'return { version = "5.3.1" }')
put(d .. "/main.lua", "return 'velho main'")
put(d .. "/.update/_meta.lua", 'return { version = "5.4.1" }')
put(d .. "/.update/main.lua", "return 'novo main'")
T.eq(Updater.finishPending(d, lfs), nil, "não age")
T.eq(get(d .. "/main.lua"), "return 'velho main'", "instalado intacto")

T.suite("5.4.1: marca de tudo baixado (5.4.1 em diante)")
d = newDir()
put(d .. "/main.lua", "return 'velho'")
put(d .. "/.update/_meta.lua", 'return { version = "5.4.2" }')
put(d .. "/.update/main.lua", "return 'novo'")
lfs.mkdir(d .. "/.update/icons")
put(d .. "/.update/icons/sol.svg", "<svg/>")
put(d .. "/.update/" .. Updater.READY, "x")
T.eq(Updater.finishPending(d, lfs), 3, "trocou tudo, subpastas incluídas")
T.eq(get(d .. "/icons/sol.svg"), "<svg/>", "arquivo da subpasta")
T.ok(not exists(d .. "/.update/" .. Updater.READY), "marca apagada")

T.suite("5.4.1: arquivo estragado na pasta temporária: não troca")
d = newDir()
put(d .. "/main.lua", "return 'velho'")
put(d .. "/.update/main.lua", "isto não é lua (((")
put(d .. "/.update/" .. Updater.READY, "x")
T.eq(Updater.finishPending(d, lfs), nil, "não age")
T.eq(get(d .. "/main.lua"), "return 'velho'", "instalado intacto")

T.suite("7.18: arquivo vazio na pasta temporária (não chegou ao cartão): não troca")
d = newDir()
put(d .. "/main.lua", "return 'velho'")
put(d .. "/repouso_a.lua", "return 'velho a'")
put(d .. "/.update/main.lua", "return 'novo'")
put(d .. "/.update/repouso_a.lua", "")
put(d .. "/.update/" .. Updater.READY, "x")
T.eq(Updater.finishPending(d, lfs), nil, "não age")
T.eq(get(d .. "/repouso_a.lua"), "return 'velho a'", "módulo instalado intacto")

T.suite("7.18: voltar de versão interrompido no meio termina ao abrir")
d = newDir()
lfs.rmdir(d .. "/.update"); lfs.mkdir(d .. "/.anterior")
for _, x in ipairs({ { "", "nova", "7.18.0" }, { "/.anterior", "velha", "7.17" } }) do
    put(d .. x[1] .. "/_meta.lua", 'return { version = "' .. x[3] .. '" }')
    put(d .. x[1] .. "/repouso_a.lua", "return 'a " .. x[2] .. "'")
    put(d .. x[1] .. "/main.lua", "return 'main " .. x[2] .. "'")
end
do
    local real_rename = os.rename
    os.rename = function(a, b) -- drops after the first swapped file
        if b == d .. "/repouso_a.lua" or b == d .. "/main.lua" then return nil, "queda" end
        return real_rename(a, b)
    end
    local v, err = Updater.restore(d, lfs)
    os.rename = real_rename
    T.ok(v == nil and err ~= nil, "avisa que não terminou")
    T.ok((Updater.finishPending(d, lfs) or 0) > 0, "a próxima abertura termina")
    T.eq(get(d .. "/repouso_a.lua"), "return 'a velha'", "módulo da versão pedida")
    T.eq(get(d .. "/main.lua"), "return 'main velha'", "main.lua também")
    T.eq(Updater.installed(d), "7.17", "uma versão só")
    T.eq(Updater.backupVersion(d), "7.18.0", "a outra continua guardada")
end

T.suite("7.18: cópia guardada com arquivo vazio: não volta para ela")
d = newDir()
lfs.mkdir(d .. "/.anterior")
put(d .. "/_meta.lua", 'return { version = "7.18.0" }')
put(d .. "/main.lua", "return 'novo'")
put(d .. "/.anterior/_meta.lua", 'return { version = "7.17" }')
put(d .. "/.anterior/main.lua", "return 'velho'")
put(d .. "/.anterior/repouso_a.lua", "")
do
    local v, err = Updater.restore(d, lfs)
    T.ok(v == nil and tostring(err):find("repouso_a.lua", 1, true), "recusa e diz qual: " .. tostring(err))
    T.eq(get(d .. "/main.lua"), "return 'novo'", "instalado intacto")
end

T.suite("7.18: queda ao apagar um download antigo não instala o resto dele")
d = newDir()
lfs.mkdir(d .. "/.anterior")
for _, x in ipairs({ { "", "instalado", "7.18.0" }, { "/.anterior", "anterior", "7.17" }, { "/.update", "baixado", "7.19.0" } }) do
    put(d .. x[1] .. "/_meta.lua", 'return { version = "' .. x[3] .. '" }')
    put(d .. x[1] .. "/main.lua", "return '" .. x[2] .. "'")
end
do
    local real_remove, real_dir, left = os.remove, lfs.dir, 0
    lfs.dir = function(p) -- on storage (FAT) names come in the order they were created
        local names, i = {}, 0
        for name in real_dir(p) do names[#names + 1] = name end
        table.sort(names)
        return function() i = i + 1; return names[i] end
    end
    for stop = 1, 4 do
        put(d .. "/.update/_meta.lua", 'return { version = "7.19.0" }')
        put(d .. "/.update/main.lua", "return 'baixado'")
        left = stop
        os.remove = function(p)
            left = left - 1
            if left < 0 then error("queda", 0) end
            return real_remove(p)
        end
        pcall(Updater.restore, d, lfs)
        os.remove = real_remove
        T.eq(Updater.finishPending(d, lfs), nil, "queda na operação " .. stop .. ": nada pendente")
        T.eq(get(d .. "/main.lua"), "return 'instalado'", "o instalado continua")
        if not exists(d .. "/.anterior/main.lua") then break end
    end
    lfs.dir = real_dir
end

T.suite("7.18: os baixados só saem depois da pasta do plugin gravada")
d = newDir()
put(d .. "/.update/_meta.lua", 'return { version = "7.18.0" }')
put(d .. "/.update/main.lua", "return 'novo'")
put(d .. "/.update/" .. Updater.READY, "x")
do
    local real_flush, there = Updater.flush, nil
    Updater.flush = function(...) there = exists(d .. "/.update/_meta.lua") and exists(d .. "/.update/main.lua"); return real_flush(...) end
    Updater.finishPending(d, lfs)
    Updater.flush = real_flush
    T.eq(there, true, "ainda lá na hora de gravar as pastas")
    T.ok(not exists(d .. "/.update/main.lua") and get(d .. "/main.lua") == "return 'novo'", "e saem no fim")
end

T.suite("5.4.1: instalação completa pelo Updater, gravação atômica")
d = newDir()
put(d .. "/_meta.lua", 'return { version = "5.4.0" }')
put(d .. "/main.lua", "return 'velho'")
local served = { ["_meta.lua"] = 'return { version = "5.4.1" }', ["main.lua"] = "return 'novo'", ["repouso_x.lua"] = "return 1" }
local http = {
    get = function(url)
        if url:find("/commits/", 1, true) then return '{"sha":"abc"}' end
        if url:find("git/trees", 1, true) then
            return '{"tree":[{"type":"blob","path":"_meta.lua"},{"type":"blob","path":"main.lua"},{"type":"blob","path":"repouso_x.lua"},{"type":"blob","path":"tests/t.lua"}]}'
        end
        for f, body in pairs(served) do if url:sub(-#f - 1) == "/" .. f then return body end end
        return nil, "404"
    end,
    decodeJSON = function(t) return require("json_mini").decode(t) end,
}
local real_head = Updater.headSha
Updater.headSha = function() return "abc" end
local ver, count = Updater.install(http, d, lfs)
Updater.headSha = real_head
T.eq(ver, "5.4.1", "versão instalada")
T.eq(count, 3, "3 arquivos (testes ficam de fora)")
T.eq(get(d .. "/main.lua"), "return 'novo'", "main.lua trocado")
T.ok(not exists(d .. "/main.lua.novo"), "sem arquivo .novo sobrando")
T.ok(not exists(d .. "/.update/" .. Updater.READY), "sem marca sobrando")
T.eq(Updater.finishPending(d, lfs), nil, "nada pendente depois")

os.execute("rm -rf '" .. base .. "'")
