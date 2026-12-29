-- 7.22.1: the modules in lib/. The 7.22 update only knows the root .lua files:
-- the passage from one layout to the other, both ways and interrupted.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")

local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function write(p, s)
    local acc = ""
    for part in p:match("^(.*)/"):gmatch("[^/]+") do
        acc = acc .. "/" .. part; if not lfs.attributes(acc, "mode") then lfs.mkdir(acc) end
    end
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
local function count(dir) local n = 0; for f in lfs.dir(dir) do if f:match("^repouso_") then n = n + 1 end end return n end
local base = lfs.currentdir()
local tmp = (os.getenv("TESTDIR") or "/tmp") .. "/pasta" .. tostring(os.time()) .. tostring({}):match("%w+$")
if tmp:sub(1, 1) ~= "/" then tmp = base .. "/" .. tmp end

-- the old version: everything in the root and an updater that does not know lib/
local upd = read("lib/repouso_updater.lua")
local function cut(s, a, b)
    local i, j = s:find(a, 1, true); assert(i, "trecho do atualizador: " .. a)
    return s:sub(1, i - 1) .. b .. s:sub(j + 1)
end
local old_upd = cut(upd, 'if path:match("^lib/[%w_%-]+%.lua$") then return true end', "")
old_upd = cut(old_upd, 'name == "lib" or ', "")
old_upd = cut(old_upd, "/lib/[^/]*$", "/[^/]*$")
old_upd = cut(old_upd, "    pcall(Updater.tidy)\n", "")
old_upd = cut(old_upd, '                or f:match("^lib/repouso_[%w_]+%.lua$")\n', "")
local safe = read("lib/repouso_safe.lua")
local OLD = {
    ["_meta.lua"] = 'return { version = "7.22" }', ["repouso_updater.lua"] = old_upd, ["repouso_safe.lua"] = safe,
    ["repouso_parte.lua"] = "return 'parte antiga'",
    ["main.lua"] = "return { v = 'antigo', parte = require('repouso_parte'), U = require('repouso_updater') }",
}
local MAIN = 'local Load = dofile(debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") .. "/carregar.lua")\n'
    .. "Load.install()\nlocal previous = Load.bridge()\nif previous then return previous end\n"
    .. "return { v = 'novo', parte = require('repouso_parte'), U = require('repouso_updater'), bridged = Load.bridged }"
local NEW = {
    ["_meta.lua"] = 'return { version = "7.22.1" }', ["carregar.lua"] = read("carregar.lua"), ["main.lua"] = MAIN,
    ["lib/repouso_updater.lua"] = upd, ["lib/repouso_safe.lua"] = safe, ["lib/repouso_parte.lua"] = "return 'parte nova'",
    ["lib/repouso_outra.lua"] = "return 1", ["bookshelf_modules/repouso_x.lua"] = "return 1",
}
local http = {
    get = function(url)
        if url:find("/commits/", 1, true) then return string.rep("a", 40) end
        if url:find("/git/trees/", 1, true) then return "arvore" end
        local d = NEW[url:match("/a+/(.+)$") or ""]
        if d then return d end
        return nil, "HTTP 404"
    end,
    decodeJSON = function() local t = {}; for p in pairs(NEW) do t[#t + 1] = { path = p, type = "blob" } end return { tree = t } end,
}
--- Opens the plugin like KOReader (dofile, with the folder in the path), from scratch.
local function open(dir)
    for k in pairs(package.loaded) do if tostring(k):match("^repouso_") then package.loaded[k] = nil end end
    local loaders, path = {}, package.path
    for i, l in ipairs(package.loaders) do loaders[i] = l end
    package.path = dir .. "/?.lua"
    local ok, p = pcall(dofile, dir .. "/main.lua")
    package.path = path
    for i = #package.loaders, 1, -1 do package.loaders[i] = nil end
    for i, l in ipairs(loaders) do package.loaders[i] = l end
    assert(ok, p)
    return p
end
local real_lfs = package.loaded["libs/libkoreader-lfs"]
package.loaded["libs/libkoreader-lfs"] = lfs
local n = 0
local function fresh(set)
    n = n + 1
    local dir = tmp .. "/" .. n .. "/repouso.koplugin"
    for f, s in pairs(set) do write(dir .. "/" .. f, s) end
    return dir
end

T.suite("da arrumação antiga para lib/")
local dir = fresh(OLD)
local p = open(dir)
T.ok(p.v == "antigo" and p.parte == "parte antiga" and p.U.installed() == "7.22", "a 7.22 abre")
T.eq(p.U.install(http, dir, lfs), "7.22.1", "ela instala o que conhece")
T.ok(read(dir .. "/carregar.lua") and not read(dir .. "/lib/repouso_updater.lua"), "sem a pasta lib/")
p = open(dir)
T.ok(p.v == "antigo" and p.parte == "parte antiga", "ao reabrir, a versão guardada continua funcionando")
T.eq(p.U.installed(), "7.22", "e diz a versão que está rodando: a janela de atualização volta")
T.eq(p.U.PLUGIN_DIR, dir, "na pasta do plugin")
p = open(dir)
T.eq(p.v, "antigo", "quantas vezes precisar")
T.eq(p.U.install(http), "7.22.1", "a segunda vez traz a pasta")
T.eq(p.U.parseVersion(read(dir .. "/.anterior/_meta.lua")), "7.22", "a versão guardada continua sendo a 7.22 inteira")
p = open(dir)
T.ok(p.v == "novo" and p.parte == "parte nova" and not p.bridged, "a versão nova abre")
T.eq(p.U.installed(), "7.22.1", "e se reconhece")
T.eq(count(dir), 0, "os módulos antigos saem da raiz")
T.eq(count(dir .. "/lib"), 4, "e os novos ficam em lib/")
T.eq(p.U.PLUGIN_DIR, dir, "a pasta do plugin é a de cima de lib/")

T.suite("o aviso da segunda parte")
do
local dir = fresh(OLD)
write(dir .. "/main.lua", OLD["main.lua"]:gsub("^return {", "return { notifyUpdateOnOpen = function() return 'antigo' end, "
    .. "isReading = function(s) return s.reading end, installUpdate = function(s) s.tapped = true end,"))
open(dir).U.install(http, dir, lfs)
local p = open(dir)
p.reading = true
T.ok(p:notifyUpdateOnOpen() == false and p._update_deferred, "lendo: espera o livro fechar")
p.reading = nil
local UIM = require("ui/uimanager")
local real_show, box = UIM.show, nil
UIM.show = function(_, w) box = w end
T.ok(p:notifyUpdateOnOpen() and box and box.text:find("segunda parte", 1, true), "diz que falta a segunda parte, mesmo sem Wi-Fi")
box.ok_callback(); T.ok(p.tapped, "e Atualizar instala")
box = nil; T.ok(not p:notifyUpdateOnOpen() and not box, "uma vez por sessão")
UIM.show = real_show
end

T.suite("voltar à anterior e de novo")
T.eq(p.U.restore(), "7.22", "volta à 7.22")
T.ok(count(dir) == 3 and not lfs.attributes(dir .. "/lib", "mode"), "a arrumação dela, sem lib/")
p = open(dir)
T.ok(p.v == "antigo" and p.parte == "parte antiga", "e ela abre")
T.eq(p.U.restore(), "7.22.1", "voltar outra vez, pela 7.22 (que não conhece lib/)")
p = open(dir)
T.eq(p.v, "antigo", "sem os módulos, a guardada abre")
T.eq(p.U.install(http), "7.22.1", "e termina pela internet")
p = open(dir)
T.ok(p.v == "novo" and count(dir) == 0, "tudo no lugar")

T.suite("queda em qualquer ponto da troca")
local bad, runs = {}, 0
local real_rename = os.rename
for _, way in ipairs({ "ida", "volta" }) do
    for stop = 1, 40 do
        local d = fresh(OLD)
        open(d).U.install(http, d, lfs)
        if way == "volta" then open(d).U.install(http) end
        local plug = open(d)
        local k, fell = 0, false
        os.rename = function(...) -- luacheck: ignore
            k = k + 1
            if k >= stop then fell = true; error("queda") end
            return real_rename(...)
        end
        pcall(way == "volta" and plug.U.restore or function() plug.U.install(http) end)
        os.rename = real_rename -- luacheck: ignore
        if not fell then break end
        runs = runs + 1
        for again = 1, 2 do
            local ok, q = pcall(open, d)
            if not ok or not ((q.v == "antigo" and q.parte == "parte antiga") or (q.v == "novo" and q.parte == "parte nova")) then
                bad[#bad + 1] = way .. " " .. stop .. " abertura " .. again .. ": " .. (ok and q.v .. "/" .. tostring(q.parte) or tostring(q))
            elseif again == 2 and q.v == "antigo" and pcall(q.U.install, http) then
                local okz, z = pcall(open, d)
                if okz and z.v == "antigo" then pcall(z.U.install, http); okz, z = pcall(open, d) end
                if not (okz and z.v == "novo" and z.parte == "parte nova") then
                    bad[#bad + 1] = way .. " " .. stop .. " depois: " .. (okz and z.v .. "/" .. tostring(z.parte) or tostring(z))
                end
            end
        end
    end
end
T.ok(runs > 12, "quedas simuladas: " .. runs)
T.eq(table.concat(bad, "\n"), "", "sempre abre uma versão inteira, e a atualização termina")

T.suite("instalação à mão por cima da antiga")
dir = fresh(OLD)
for f, s in pairs(NEW) do write(dir .. "/" .. f, s) end
p = open(dir)
T.ok(p.v == "novo" and p.parte == "parte nova" and count(dir) == 0, "abre e limpa a raiz")
dir = fresh(OLD); for f, s in pairs(NEW) do if not f:match("^lib/") then write(dir .. "/" .. f, s) end end
p = open(dir)
T.ok(p.v == "novo" and p.bridged and p.U.installed() == "0", "sem lib/ e sem versão guardada: abre com os módulos da raiz e pede a atualização")
package.loaded["libs/libkoreader-lfs"] = real_lfs
T.ok(S ~= nil and os.execute("rm -rf '" .. tmp .. "'"), "limpeza")

T.suite("na pasta de verdade")
local root = {}
for f in lfs.dir(".") do if f:match("%.lua$") then root[#root + 1] = f end end
table.sort(root)
T.eq(table.concat(root, " "), "_meta.lua carregar.lua main.lua", "na raiz, só o necessário")
