-- 7.23: o catálogo de jogos de outros repositórios (Escolher os jogos).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local lfs = require("libs/libkoreader-lfs")
local Cat = require("repouso_gamecat")
local I18n = require("repouso_i18n")
local Games = require("repouso_games")

local function exists(p) return lfs.attributes(p, "mode") ~= nil end
local function write(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function entriesOf(dir) local n = 0; for x in lfs.dir(dir) do if x ~= "." and x ~= ".." then n = n + 1 end end return n end

T.suite("7.23: catálogo de jogos: os dados")
local LIC, seen = { ["MIT"] = true, ["GPL-3.0"] = true, ["AGPL-3.0"] = true }, {}
local credits = read("docs/creditos.md")
for _, e in ipairs(Cat.LIST) do
    local n = e.folder
    T.ok(not seen[n] and n:match("^[%w_]+$"), n .. ": pasta única"); seen[n] = true
    T.ok(e.sha:match("^%x+$") and #e.sha == 40 and e.sum:match("^%x+$") and #e.sum == 64, n .. ": commit e resumo")
    T.ok(e.repo:match("^[%w%-_]+/[%w%-_%.]+$") and e.author ~= "" and LIC[e.licence], n .. ": repositório, autor e licença")
    T.ok(e.kb > 0 and e.kb * 1024 < Cat.MAX_ZIP, n .. ": tamanho")
    T.ok(credits:find("https://github.com/" .. e.repo .. ")", 1, true), n .. ": nos créditos")
    T.ok(not e.shot or e.shot:match("%.png$") or e.shot:match("%.webp$") or e.shot:match("%.jpg$"), n .. ": imagem que o KOReader abre")
    local svg = read("icons/jogo_" .. n .. ".svg")
    T.ok(svg and svg:find("^<svg") and not svg:find("Gradient") and not svg:find("<image") and #svg < 6000, n .. ": desenho")
    for _, lang in ipairs({ "en", "es" }) do
        T.ok(I18n.DICT[lang][e.name] and I18n.DICT[lang][e.desc], n .. ": traduzido em " .. lang)
    end
    T.ok(Games.isGame(n, nil, "with move counter and score tracker"), n .. ": aparece em Jogos")
end
for _, s in pairs(Cat.ERR) do T.ok(I18n.DICT.en[s] and I18n.DICT.es[s], "erro traduzido") end

T.suite("7.23: catálogo de jogos: instalar")
-- resumo de mentira (o do KOReader é nativo): soma simples do texto
package.loaded["ffi/sha2"] = { sha256 = function(s)
    local h = 7
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967291 end
    return string.format("%064x", h)
end }
T.eq(Cat.pluginsDir("/mnt/us/koreader/plugins//repouso.koplugin"), "/mnt/us/koreader/plugins", "ao lado do Repouso")
T.eq(Cat.pluginsDir("plugins/repouso.koplugin"), "plugins", "caminho relativo")
T.eq(Cat.pluginsDir("/home/eu/repouso.koplugin"), TESTDIR .. "/plugins", "fora de plugins/: a dos dados")
for _, p in ipairs({ "/etc/x", "a/../../x", "a/..", "a\\b/c", "a//b", "a/./b", "a/b\0c", "a/c:x" }) do
    T.eq(Cat.safePath(p), nil, "recusa " .. p:gsub("%z", "0"))
end
T.eq(Cat.safePath("jogo-abc/lib/x.lua"), "lib/x.lua", "sem a pasta do topo")

local ROOT = TESTDIR .. "/cat"
os.execute("rm -rf '" .. ROOT .. "'; mkdir -p '" .. ROOT .. "/plugins' '" .. ROOT .. "/cache'")
local items, asked, body -- os itens do zip, o endereço pedido, a resposta
local deps = { dir = ROOT .. "/plugins", cache = ROOT .. "/cache", data = ROOT .. "/data", lfs = lfs,
    http = { request = function(url, opts)
        asked[#asked + 1] = url
        T.ok(opts.max_body and opts.timeout, "com limite de tamanho e de tempo")
        if not body then return nil, "timeout" end
        return body
    end },
    archiver = { Reader = { new = function()
        local by = {}
        return { open = function(_, p) return read(p) == "ZIP" end, close = function() end,
            iterate = function()
                local i = 0
                return function() i = i + 1; local e = items[i]; if not e then return end
                    by[e[1]] = e[2]; return { path = e[1], mode = e[3] or "file", size = e[4] or #(e[2] or "") } end
            end,
            extractToMemory = function(_, p) return by[p] end }
    end } } }
local entry = { folder = "teste", repo = "eu/teste.koplugin", sha = ("a"):rep(40), shot = "tela.png" }
local function good()
    return { { "teste-aaa/", nil, "directory" }, { "teste-aaa/main.lua", "return {}" }, { "teste-aaa/_meta.lua", "return {}" },
        { "teste-aaa/LICENSE", "MIT" }, { "teste-aaa/lib/regras.lua", "return 1" }, { "teste-aaa/vazio.txt", "" },
        { "teste-aaa/.github/x.yml", "x" }, { "teste-aaa/.gitignore", "x" }, { "teste-aaa/tests/t.lua", "isto não é Lua" },
        { "teste-aaa/tela.png", "PNG" } }
end
local function try(list, e, b)
    items, asked, body = list, {}, b or "ZIP"
    if b == false then body = nil end
    Cat.fresh = {}
    return Cat.install(e or entry, deps)
end
entry.sum = Cat.digest({ ["main.lua"] = "return {}", ["_meta.lua"] = "return {}", LICENSE = "MIT", ["lib/regras.lua"] = "return 1", ["vazio.txt"] = "" })
local PL = ROOT .. "/plugins"
local function refused(why, what)
    local ok, got = try(what[1], what[2], what[3])
    T.eq(tostring(ok) .. " " .. tostring(got), "nil " .. (what[4] or "file"), why)
    T.eq(entriesOf(PL) + entriesOf(ROOT .. "/cache"), 0, "  e nada fica para trás")
end
local function with(...) local l = good(); for _, x in ipairs({ ... }) do l[#l + 1] = x end return l end
local function without(name) local l = {}; for _, x in ipairs(good()) do if not x[1]:find(name, 1, true) then l[#l + 1] = x end end return l end
refused("sem rede", { good(), nil, false, "net" })
refused("não é um zip", { good(), nil, "<html>" })
refused("caminho que sai da pasta", { with({ "teste-aaa/../../fora.lua", "return 1" }) })
refused("caminho absoluto", { with({ "/tmp/fora.lua", "return 1" }) })
refused("atalho (symlink)", { with({ "teste-aaa/comum", "", "link" }) })
refused("duas pastas no zip", { with({ "outra/x.lua", "return 1" }) })
refused("Lua com erro", { with({ "teste-aaa/ruim.lua", "return (" }) })
refused("Lua já compilado", { with({ "teste-aaa/bin.lua", string.dump(function() end) }) })
refused("um arquivo a mais do que o conferido", { with({ "teste-aaa/novo.txt", "oi" }) })
refused("sem main.lua", { without("main.lua") })
refused("sem _meta.lua", { without("_meta.lua") })
refused("grande demais", { with({ "teste-aaa/g.txt", "x", "file", Cat.MAX_BYTES }) })
local many = good(); for i = 1, Cat.MAX_FILES do many[#many + 1] = { "teste-aaa/a" .. i, "" } end
refused("arquivos demais", { many })
local ren = os.rename
os.rename = function(a, b) if b:find("%.koplugin$") then return nil, "cheio" end return ren(a, b) end -- luacheck: ignore
refused("não deu para trocar o nome", { good(), nil, nil, "disk" })
os.rename = ren -- luacheck: ignore

lfs.mkdir(PL .. "/solitaire.koplugin.repouso-tmp"); write(PL .. "/solitaire.koplugin.repouso-tmp/main.lua", "x") -- interrompida
T.eq(try(good()), true, "instala")
T.eq(#asked, 1, "com um pedido só")
T.eq(asked[1], "https://codeload.github.com/eu/teste.koplugin/zip/" .. entry.sha, "do commit conferido")
local G = PL .. "/teste.koplugin"
T.ok(read(G .. "/main.lua") == "return {}" and read(G .. "/lib/regras.lua") == "return 1" and read(G .. "/LICENSE") == "MIT"
    and read(G .. "/vazio.txt") == "", "os arquivos do jogo, com a licença")
T.ok(not exists(G .. "/.github") and not exists(G .. "/.gitignore") and not exists(G .. "/tests") and not exists(G .. "/tela.png"),
    "sem o que o jogo não usa")
T.ok(entriesOf(PL) == 1 and entriesOf(ROOT .. "/cache") == 0, "sem sobras, nem da vez interrompida")
T.ok(exists(ROOT .. "/data/icons"), "a pasta icons/ já existe quando o KOReader reabrir")
T.ok(Cat.fresh.teste and Cat.installed("teste", deps), "instalado, falta reiniciar")
write(G .. "/main.lua", "meu")
local ok, why = try(good())
T.ok(ok == nil and why == "have" and #asked == 0 and read(G .. "/main.lua") == "meu", "uma pasta que já existe nunca é tocada")
local sub = { folder = "sub", repo = "eu/x", sha = entry.sha, subdir = "sub.koplugin",
    sum = Cat.digest({ ["main.lua"] = "return {}", ["_meta.lua"] = "return {}", LICENSE = "MIT" }) }
T.eq(try({ { "x-a/LICENSE", "MIT" }, { "x-a/README.md", "oi" }, { "x-a/sub.koplugin/main.lua", "return {}" }, { "x-a/sub.koplugin/_meta.lua", "return {}" } }, sub),
    true, "plugin numa subpasta do repositório")
T.ok(read(PL .. "/sub.koplugin/LICENSE") == "MIT" and not exists(PL .. "/sub.koplugin/README.md"), "com a licença da raiz")

T.suite("7.23: catálogo de jogos: a imagem")
local sol = Cat.LIST[1]
write(ROOT .. "/cache/jogo_velho_1234567.png", "x"); write(ROOT .. "/cache/outro.txt", "x")
asked, body = {}, "PNG"
local p = Cat.fetchShot(sol, ROOT .. "/cache", deps)
T.eq(asked[1], "https://raw.githubusercontent.com/" .. sol.repo .. "/" .. sol.sha .. "/" .. sol.shot, "só a imagem, no mesmo commit")
T.ok(read(p) == "PNG" and not exists(ROOT .. "/cache/jogo_velho_1234567.png") and exists(ROOT .. "/cache/outro.txt"), "guardada; as que saíram do catálogo, não")
Cat.fetchShot(sol, ROOT .. "/cache", deps); T.eq(#asked, 1, "da segunda vez, sem rede")

T.suite("7.23: catálogo de jogos: as telas")
local UI = require("repouso_gamecat_ui")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local show0, close0, dirty0 = UIManager.show, UIManager.close, UIManager.setDirty
local shown, painted = {}, 0
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function() end
UIManager.setDirty = function() end
local bb = setmetatable({}, { __index = function() return function() painted = painted + 1; return 600 end end })
local function fits(s, what)
    local ok1 = pcall(s.paintTo, s, bb, 0, 0)
    for _, b in ipairs(s.buttons) do
        ok1 = ok1 and b.h >= 54 and b.x >= 0 and b.x + b.w <= s.dimen.w and b.y + b.h <= s.dimen.h
    end
    for i, r in ipairs(s.rows) do
        ok1 = ok1 and r.h >= 48 and r.y >= s.top and r.y + r.h <= s.bottom and (i == 1 or r.y >= s.rows[i - 1].y + s.rows[i - 1].h)
    end
    T.ok(ok1, what .. " " .. s.dimen.w .. "x" .. s.dimen.h)
end
local function press(s, a)
    for _, b in ipairs(s.buttons) do if b.action == a then s:onTapCat(nil, { pos = { x = b.x + 3, y = b.y + 3 } }); return true end end
end
local installed0, have = Cat.installed, {}
Cat.installed = function(f) return have[f] or false end
for _, sz in ipairs({ { 600, 800 }, { 800, 600 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = sz[1], sz[2]
    local s = UI.open(plug)
    local n = 0
    for page = 1, s.pages do fits(s, "lista " .. page); n = n + #s.rows; if page < s.pages then press(s, "next") end end
    T.eq(n, #Cat.LIST, "todos os jogos, em " .. s.pages .. " página(s)")
    while s.page > 1 do s:onSwipeCat(nil, { direction = "east" }) end
    for _, e in ipairs(Cat.LIST) do s.game = e; s:layout(); fits(s, e.folder) end
end
S.screen_w, S.screen_h = nil, nil
local s = UI.open(plug)
T.eq(s.pages, 1, "no Kindle básico, uma página")
local row = s.rows[2]
s:onTapCat(nil, { pos = { x = 200, y = row.y + 20 } })
T.eq(s.game, Cat.LIST[2], "toque abre o jogo")
local inst0, shot0 = Cat.install, Cat.fetchShot
local result = { nil, "disk" }
Cat.install = function(e) result.e = e; if result[1] then have[e.folder], Cat.fresh[e.folder] = true, true end return result[1], result[2] end
shown = {}
press(s, "install")
T.eq(result.e, Cat.LIST[2], "instala este jogo")
T.ok(shown[1].text == "Baixando…" and shown[2].text == Cat.ERR.disk, "avisa que está baixando; o erro em português")
result, shown = { true }, {}
press(s, "install")
local box = shown[#shown]
T.ok(box.text:find("^Jogos de tabuleiro: instalado") and box.ok_text == "Reiniciar agora" and box.cancel_text == "Depois", "oferece reiniciar")
T.ok(not press(s, "install") and s.buttons[#s.buttons].action == "restart", "instalado: o botão muda")
fits(s, "instalado")
local restarted, r0 = 0, UIManager.restartKOReader
UIManager.restartKOReader = function() restarted = restarted + 1 end
box.ok_callback(); T.eq(restarted, 1, "e só reinicia com o toque")
UIManager.restartKOReader = r0
Cat.fetchShot = function() return ROOT .. "/cache/x.png" end
press(s, "shot"); T.eq(s.shot, ROOT .. "/cache/x.png", "mostra a tela do jogo")
T.eq(#s.buttons, 1, "só com Voltar")
press(s, "back"); T.ok(not s.shot and s.game, "Voltar: ao jogo")
s:onBack(); T.ok(not s.game, "e à lista")
s:onCloseWidget(); T.ok(s.closed, "fechada")
shown = {}; s:install(Cat.LIST[1]); T.eq(#shown, 0, "fechada antes do Wi-Fi: não baixa nada")
Cat.installed, Cat.install, Cat.fetchShot = installed0, inst0, shot0
UIManager.show, UIManager.close, UIManager.setDirty = show0, close0, dirty0
T.ok(painted > 100, "desenhadas")
