-- 7.19: queda de energia em cada operação de arquivo. O que não foi ao cartão
-- (fsync) se perde: o arquivo fica vazio, pela metade ou com zeros; a troca de
-- nome sem a pasta gravada pode voltar atrás. Depois da queda, a sincronização
-- não manda nota cortada ao servidor nem perde texto de nenhum dos lados.
local T = require("testlib")
require("stubs")
local lfs = require("libs/libkoreader-lfs")
local Vault = require("repouso_vault")
local root = TESTDIR .. "/queda719"
local real = { open = io.open, rename = os.rename, remove = os.remove, ffi = package.loaded["ffi/util"],
    boot = Vault.bootTime, nav = package.loaded["repouso_vaultnav"] }

local function get(p)
    local f = real.open(p, "rb")
    if not f then return nil end
    local s = f:read("*a"); f:close()
    return s
end
local function put(p, s, at)
    local f = assert(real.open(p, "wb")); f:write(s); f:close()
    if at then lfs.touch(p, at, at) end
end
local function dirOf(p) return p:match("^(.*)/[^/]*$") end

-- o cartão: o que ainda não foi gravado de verdade
local disk
local function step()
    disk.n = disk.n + 1
    if disk.limit and disk.n >= disk.limit then disk.dead = true; error("QUEDA", 0) end
end
local function arm(limit)
    disk = { n = 0, limit = limit, unsynced = {}, undo = {}, handles = {} }
    local function undo(p)
        local d = dirOf(p)
        disk.undo[d] = disk.undo[d] or {}
        table.insert(disk.undo[d], { p, get(p), lfs.attributes(p, "modification") })
    end
    io.open = function(p, mode)
        if not (mode and mode:find("[wa]")) then return real.open(p, mode) end
        step()
        local f, err = real.open(p, mode)
        if f then disk.unsynced[p] = true; disk.handles[f] = p end
        return f, err
    end
    os.rename = function(a, b)
        step(); undo(b)
        disk.unsynced[b], disk.unsynced[a] = disk.unsynced[a], nil
        return real.rename(a, b)
    end
    os.remove = function(p)
        step(); undo(p); disk.unsynced[p] = nil
        return real.remove(p)
    end
    package.loaded["ffi/util"] = {
        fsyncOpenedFile = function(f) step(); f:flush(); disk.unsynced[disk.handles[f]] = nil end,
        fsyncDirectory = function(d) step(); disk.undo[d] = nil end,
    }
end
local function crash(cut, revert)
    io.open, os.rename, os.remove, package.loaded["ffi/util"] = real.open, real.rename, real.remove, real.ffi
    if not disk.dead then return end
    for p in pairs(disk.unsynced) do
        local s = get(p)
        if s then
            local half = math.floor(#s / 2)
            put(p, cut == "vazio" and "" or cut == "metade" and s:sub(1, half) or s:sub(1,
                half) .. ("\0"):rep(#s - half),
                lfs.attributes(p, "modification"))
        end
    end
    for _, list in pairs(revert and disk.undo or {}) do
        for i = #list, 1, -1 do
            local p, s, at = unpack(list[i], 1, 3)
            if s then put(p, s, at) else real.remove(p) end
        end
    end
end

-- servidor WebDAV de mentira
local function server(files)
    local dav, n = { files = {}, bad = nil }, 0
    function dav.put(rel, body) n = n + 1; dav.files[rel] = { body = body, etag = "e" .. n } end
    for rel, body in pairs(files) do dav.put(rel, body) end
    local function row(rel, f)
        return "<D:response><D:href>/d/" .. rel:gsub(" ", "%%20") .. "</D:href><D:resourcetype>"
            .. (f and "" or "<D:collection/>") .. "</D:resourcetype>"
            .. (f and "<D:getetag>" .. f.etag .. "</D:getetag>" or "") .. "</D:response>"
    end
    function dav.request(url, o)
        if disk and disk.dead then return nil, "sem energia" end
        local rel = url:match("^https://x%.test/d/?(.*)$"):gsub("%%(%x%x)",
            function(h) return string.char(tonumber(h, 16)) end)
        local f = dav.files[rel]
        if o.method == "PROPFIND" then
            if f then return row(rel, f) end
            local t = { row("") }
            for r, e in pairs(dav.files) do t[#t + 1] = row(r, e) end
            return table.concat(t)
        elseif o.method == "PUT" then
            if not dav.whole[o.body] then dav.bad = rel .. "=" .. #o.body end
            dav.put(rel, o.body)
            return "", nil, 201, { etag = dav.files[rel].etag }
        elseif (o.method or "GET") == "GET" then
            if f then return f.body, nil, 200 end
        end
        return nil, "HTTP 404", 404
    end
    return dav
end

local BOOT = os.time() + 1000 -- depois da queda, tudo o que está no cartão é de antes de ligar
local function text(name) return ("linha de " .. name .. "\n"):rep(20) end

--- Repete `act` com a queda em cada operação. Devolve o que saiu errado.
local function scenario(act, max_copies)
    local k, bad, worst = 0, {}, 0
    repeat
        k = k + 1
        local crashed
        for _, cut in ipairs({ "vazio", "metade", "zeros" }) do
            for _, revert in ipairs({ false, true }) do
                os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/c'")
                local dav = server({ ["a.md"] = text("a1"), ["b.md"] = text("b1"), ["c.md"] = text("c1") })
                dav.whole = {}
                for _, v in ipairs({ "a1", "a2", "b1", "b2", "c1", "c2", "k2",
                    "novo" }) do dav.whole[text(v)] = true end
                local c = { address = "https://x.test/d", folder = "/", dir = root .. "/c",
                    manifest = root .. "/m.lua" }
                Vault.bootTime = function() return 0 end
                disk = nil
                assert(#Vault.sync(c, dav).errors == 0)
                for _, n in ipairs({ "a", "b", "c" }) do lfs.touch(c.dir .. "/" .. n .. ".md", 1e9, 1e9) end
                assert(#Vault.sync(c, dav).errors == 0) -- o guardado com a hora antiga
                arm(k)
                pcall(act, c, dav)
                crashed = disk.dead
                crash(cut, revert)
                disk = nil -- a energia voltou
                Vault.bootTime = function() return BOOT end
                local before = {}
                for n, f in pairs(dav.files) do before[n] = f.body end
                local r1, r2 = Vault.sync(c, dav), Vault.sync(c, dav)
                local where = string.format("op %d %s%s: ", k, cut, revert and " volta" or "")
                if not r1 or not r2 or #r2.errors > 0 then bad[#bad + 1] = where .. "erro" end
                if dav.bad then bad[#bad + 1] = where .. "enviou cortada " .. dav.bad end
                local all, copies = {}, 0
                for n, f in pairs(dav.files) do
                    all[f.body] = true
                    if n:find("(Kindle", 1, true) then copies = copies + 1 end
                    if get(c.dir .. "/" .. n) ~= f.body then bad[#bad + 1] = where .. n .. " diferente nos dois lados" end
                end
                for n, body in pairs(before) do
                    if not all[body]
                        and not (c.edited or {})[n] then bad[#bad + 1] = where .. "sumiu do servidor " .. n end
                end
                for _, v in ipairs(c.saved or {}) do
                    if not all[text(v)] then bad[#bad + 1] = where .. "perdeu a edição " .. v end
                end
                worst = math.max(worst, copies)
            end
        end
    until not crashed or k > 200
    if worst > max_copies then bad[#bad + 1] = "cópias (Kindle): " .. worst end
    return #bad == 0 and "ok" or (#bad .. " de " .. k * 6 .. ": " .. table.concat(bad, "; ", 1, math.min(3, #bad))), k
end

local VN = require("repouso_vaultnotes")
package.loaded["repouso_vaultnav"] = { invalidate = function() end }

T.suite("7.19: queda de energia ao baixar as notas")
local r, k = scenario(function(c, dav)
    for _, n in ipairs({ "a", "b" }) do dav.put(n .. ".md", text(n .. "2")) end
    dav.put("novo.md", text("novo"))
    Vault.sync(c, dav)
end, 0)
T.eq(r, "ok", "nada cortado sobe, nada some, sem cópias a mais")
T.ok(k > 10, "queda em cada operação (" .. k .. ")")

T.suite("7.19: queda de energia ao gravar uma nota")
r, k = scenario(function(c)
    c.edited = { ["a.md"] = true }
    if VN.writeFile(c.dir .. "/a.md", text("a2")) and not disk.dead then c.saved = { "a2" } end
    if VN.writeFile(c.dir .. "/novo.md", text("novo")) and not disk.dead then c.saved = { "a2", "novo" } end
end, 0)
T.eq(r, "ok", "a nota gravada fica; a interrompida volta inteira")
T.ok(k > 8, "queda em cada operação (" .. k .. ")")

T.suite("7.19: queda de energia com mudança dos dois lados")
r = scenario(function(c, dav)
    c.edited = { ["a.md"] = true, ["b.md"] = true }
    if VN.writeFile(c.dir .. "/a.md", text("k2")) and not disk.dead then c.saved = { "k2" } end
    dav.put("a.md", text("a2"))
    dav.put("b.md", text("b2"))
    dav.files["c.md"] = nil -- apagada no servidor: não pode voltar para lá
    Vault.sync(c, dav)
end, 2)
T.eq(r, "ok", "as duas versões ficam")

T.suite("7.19: nota estragada que já estava no Kindle")
local function damaged(local_text, at, boot)
    os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/c'")
    disk = nil
    local dav = server({ ["a.md"] = text("a1") })
    dav.whole = { [text("a1")] = true }
    local c = { address = "https://x.test/d", folder = "/", dir = root .. "/c", manifest = root .. "/m.lua" }
    Vault.bootTime = function() return boot or 2e9 end
    Vault.sync(c, dav)
    put(c.dir .. "/a.md", local_text, at or 1e9)
    local res = Vault.sync(c, dav)
    return dav.files["a.md"].body, get(c.dir .. "/a.md"), (dav.files["a (Kindle).md"] or {}).body, res
end
local srv, here, copy, res = damaged("")
T.ok(srv == text("a1") and here == text("a1") and copy == nil, "vazia: volta a do servidor")
T.eq(#res.errors, 0, "sem erro")
srv, here, copy = damaged("linha\0\0\0\0\0\0")
T.ok(srv == text("a1") and here == text("a1") and copy == "linha\0\0\0\0\0\0", "com zeros: ficam as duas")
local half = text("a1"):sub(1, 50)
srv, here, copy = damaged(half)
T.ok(srv == text("a1") and here == text("a1") and copy == half, "só o começo, de antes de ligar: ficam as duas")
srv, here, copy = damaged(half, 1.5e9, 1.4e9)
T.ok(srv == half and here == half and copy == nil, "a pessoa cortou o fim com o Kindle ligado: sobe")
srv, _, copy = damaged("outra coisa\n")
T.ok(srv == "outra coisa\n" and copy == nil, "texto menor e diferente: edição de verdade, sobe")

T.suite("7.19: nota gravada no Kindle durante a sincronização")
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/c'")
local dav = server({ ["a.md"] = text("a1"), ["b.md"] = text("b1") })
dav.whole = {}
local c = { address = "https://x.test/d", folder = "/", dir = root .. "/c", manifest = root .. "/m.lua" }
Vault.sync(c, dav)
dav.put("a.md", text("a2"))
put(c.dir .. "/b.md", "minha\n", 1e9)
local req = dav.request
dav.request = function(url, o)
    if url:find("/a.md", 1, true) and not o.method then put(c.dir .. "/a.md", text("k2"), 1e9) end
    if url:find("/b.md", 1, true) and o.method == "PUT" then put(c.dir .. "/b.md", "minha\nmais\n", 1e9 + 9) end
    return req(url, o)
end
Vault.sync(c, dav)
T.eq(get(c.dir .. "/a.md"), text("k2"), "a baixada não apaga o que acabou de ser escrito")
dav.request = req
Vault.sync(c, dav)
T.ok(dav.files["a.md"].body == text("a2") and dav.files["a (Kindle).md"].body == text("k2"),
    "na próxima, as duas versões")
T.eq(dav.files["b.md"].body, "minha\nmais\n", "o que foi escrito durante o envio sobe na próxima")

T.suite("7.19: cartão cheio: a gravação falha e a nota antiga fica")
-- /dev/full aceita o texto e só falha ao esvaziar a memória, como o cartão cheio
local fulls = {
    nota = { root .. "/n.md", function(p) return require("repouso_vaultnotes").writeFile(p, "nova") end },
    guardado = { root .. "/g.lua", function(p) return Vault.saveManifest(p, { key = "k", files = {} }) end },
    desenho = { require("repouso_handnote").path(root, "d1"), function()
        return require("repouso_handnote").save(root, "d1", { w = 10, h = 10, strokes = {} })
    end },
}
for name, t in pairs(fulls) do
    T.ok(t[2](t[1]), name .. ": com espaço, grava")
    put(t[1], "antiga")
    io.open = function(p, mode)
        if mode ~= "wb" then return real.open(p, mode) end
        real.open(p, mode):close()
        return real.open("/dev/full", mode)
    end
    local ok, res = pcall(t[2], t[1])
    io.open = real.open
    T.ok(ok and not res, name .. ": avisa que não gravou")
    T.eq(get(t[1]), "antiga", name .. ": a antiga continua inteira")
end

do -- muitas vezes seguidas: compilado pelo LuaJIT, o erro sumia
    local Safe = require("repouso_safe")
    local wrong, f = 0, real.open("/dev/full", "wb")
    for _ = 1, 500 do
        f:write("x")
        if Safe.syncFile(f) then wrong = wrong + 1 end
    end
    f:close()
    T.eq(wrong, 0, "o erro do cartão cheio aparece sempre")
end

Vault.bootTime = real.boot
package.loaded["repouso_vaultnav"] = real.nav
T.ok(Vault.bootTime() >= 0, "hora em que o aparelho ligou")
os.execute("rm -rf '" .. root .. "'")
