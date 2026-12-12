-- Atualização do plugin pelo GitHub (rede simulada).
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
T.ok(not Updater.wanted("tests/test_ics.lua"), "sem testes")
T.ok(not Updater.wanted("docs/preview-kindle.png"), "sem prévias")
T.ok(not Updater.wanted(".github/workflows/tests.yml") and not Updater.wanted(".gitignore"), "sem arquivos ocultos")

-- GitHub simulado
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
T.ok(requested[1]:match("^https://raw%.githubusercontent%.com/.-/main/_meta%.lua%?t=%d+$"), "lê o _meta.lua do ramo principal")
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
