-- Plugin update through GitHub (simulated network).
local T = require("testlib")
local S = require("stubs")
local Updater = require("repouso_updater")
local lfs = require("libs/libkoreader-lfs")

T.suite("versões")
T.eq(Updater.parseVersion('return { version = "2.10.1", }'), "2.10.1", "lê a versão do _meta")
T.eq(Updater.parseVersion("nada"), nil, "sem versão")
T.eq(Updater.compare("2.10.0", "2.9.1"), 1, "2.10 > 2.9")
T.eq(Updater.compare("2.2", "2.2.0"), 0, "2.2 = 2.2.0")
T.eq(Updater.compare("2.1.9", "2.2.0"), -1, "2.1.9 < 2.2.0")

T.suite("arquivos baixados")
T.ok(Updater.wanted("main.lua") and Updater.wanted("repouso_view.lua"), "módulos")
T.ok(Updater.wanted("icons/sol.svg") and Updater.wanted("exemplo/exemplo.ics"), "ícones e exemplos")
T.ok(Updater.wanted("bookshelf_modules/repouso_today.lua"), "7.6.1: cartão do Bookshelf")
T.ok(not Updater.wanted("tests/test_ics.lua"), "sem testes")
T.ok(not Updater.wanted("docs/preview-kindle.png"), "sem prévias")
T.ok(not Updater.wanted(".github/workflows/tests.yml") and not Updater.wanted(".gitignore"), "sem arquivos ocultos")

-- simulated GitHub
local remote = {
    ["_meta.lua"] = 'return { name = "repouso", version = "9.0.0" }',
    ["main.lua"] = "return {} -- novo",
    ["repouso_view.lua"] = "return { novo = true }",
    ["icons/sol.svg"] = "<svg/>",
    ["tests/test_x.lua"] = "error()",
}
local requested = {}
local fake = {
    get = function(url)
        table.insert(requested, url)
        if url:match("api%.github%.com") then return "TREE" end
        local path = url:match("/main/([^?]+)")
        return remote[path], remote[path] and nil or "HTTP 404"
    end,
    decodeJSON = function()
        local tree = {}
        for p in pairs(remote) do table.insert(tree, { path = p, type = "blob" }) end
        table.insert(tree, { path = "icons", type = "tree" })
        return { tree = tree }
    end,
}

T.suite("verificar")
T.eq(Updater.check(fake), "9.0.0", "versão remota")
T.ok(requested[1]:match("^https://api%.github%.com/repos/.-/commits/main$"), "pergunta o commit atual")
T.ok(requested[2]:match("^https://raw%.githubusercontent%.com/.-/main/_meta%.lua%?t=%d+$"), "sem commit (API fora): lê o _meta.lua do ramo principal")
local v, err = Updater.check({ get = function() return nil, "sem rede" end })
T.ok(v == nil and err == "sem rede", "erro de rede")

T.suite("instalar")
local dir = S.dir .. "/plugin_inst"
lfs.mkdir(dir)
S.write(dir .. "/_meta.lua", 'return { version = "2.2.0" }')
S.write(dir .. "/main.lua", "return {} -- antigo")
T.eq(Updater.installed(dir), "2.2.0", "versão instalada")
local ver, n = Updater.install(fake, dir, lfs)
T.eq(ver, "9.0.0", "instalou a versão nova")
T.eq(n, 4, "quatro arquivos (sem testes)")
T.eq(S.read(dir .. "/main.lua"), "return {} -- novo", "main.lua substituído")
T.eq(S.read(dir .. "/icons/sol.svg"), "<svg/>", "ícone criado")
T.ok(not S.read(dir .. "/tests/test_x.lua"), "testes não baixados")
T.ok(lfs.attributes(dir .. "/.update", "mode") == nil, "pasta temporária apagada")

T.suite("falha não altera nada")
local dir2 = S.dir .. "/plugin_falha"
lfs.mkdir(dir2)
S.write(dir2 .. "/main.lua", "antigo")
remote["repouso_view.lua"] = nil
local fake2 = { get = fake.get, decodeJSON = function()
    return { tree = { { path = "_meta.lua", type = "blob" }, { path = "main.lua", type = "blob" }, { path = "repouso_view.lua", type = "blob" } } }
end }
local ok2, err2 = Updater.install(fake2, dir2, lfs)
T.ok(ok2 == nil and tostring(err2):match("repouso_view"), "erro informado")
T.eq(S.read(dir2 .. "/main.lua"), "antigo", "instalação intacta")
remote["main.lua"] = "isto não é lua ((("
remote["repouso_view.lua"] = "return {}"
local ok3 = Updater.install(fake2, dir2, lfs)
T.ok(ok3 == nil and S.read(dir2 .. "/main.lua") == "antigo", "Lua inválido é recusado")

T.suite("plugin")
local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
T.ok(d:getSetting("update_check") == true, "aviso ligado por padrão")
d:setSetting("update_available", "99.0.0")
T.eq(d:pendingUpdate(), "99.0.0", "versão pendente")
d:setSetting("update_available", "0.1.0")
T.eq(d:pendingUpdate(), nil, "versão antiga não conta")

T.suite("tudo do mesmo commit (cache do GitHub)")
local SHA = string.rep("ab12", 10)
local OLD = { ["_meta.lua"] = 'version = "1.0.0"', ["main.lua"] = "return {} -- velho" }
local NEW = { ["_meta.lua"] = 'version = "9.1.0"', ["main.lua"] = "return {} -- novo do commit" }
local urls = {}
local pinned = {
    get = function(url, accept)
        urls[#urls + 1] = url
        if url:match("/commits/main$") then
            return accept == "application/vnd.github.sha" and (SHA .. "\n") or nil
        end
        if url:match("/git/trees/") then return url:match("/git/trees/" .. SHA) and "TREE" or "TREE-RAMO" end
        local ref, path = url:match("raw%.githubusercontent%.com/[^/]+/[^/]+/([^/]+)/([^?]+)")
        -- the branch still returns the old version (cache); the commit, the new one
        if ref == SHA then return NEW[path] end
        if ref == "main" then return OLD[path] end
    end,
    decodeJSON = function(t)
        if t == "TREE" then return { tree = { { path = "_meta.lua", type = "blob" }, { path = "main.lua", type = "blob" } } } end
    end,
}
local v2, _, sha2 = Updater.check(pinned)
T.eq(v2, "9.1.0", "versão nova mesmo com o ramo em cache")
T.eq(sha2, SHA, "devolve o commit")
local dir3 = S.dir .. "/plugin_commit"
lfs.mkdir(dir3)
S.write(dir3 .. "/main.lua", "antigo")
urls = {}
local v3, n3 = Updater.install(pinned, dir3, lfs)
T.ok(v3 == "9.1.0" and n3 == 2, "instala pelo commit")
T.eq(S.read(dir3 .. "/main.lua"), "return {} -- novo do commit", "main.lua da mesma versão do _meta.lua")
local mixed = false
for _, u in ipairs(urls) do if u:find("/main/", 1, true) then mixed = true end end
T.ok(not mixed, "nenhum arquivo pelo ramo")
T.eq(Updater.headSha({ get = function() return "<html>" end }), nil, "resposta estranha: sem commit")
T.eq(Updater.headSha({ get = function() return nil, "HTTP 403", 403 end }), nil, "limite da API: sem commit")
T.ok(Updater.changes("1.0.0", { get = function(u) return u:find(SHA, 1, true) and "## 9.1.0\n- Novo" or nil end }, SHA):find("Novo", 1, true),
    "novidades do mesmo commit")
