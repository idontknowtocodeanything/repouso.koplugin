-- 5.4.1: atualização interrompida no meio não deixa o plugin quebrado.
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
-- já trocados (novos): _meta.lua e um módulo; faltam main.lua e outro módulo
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
