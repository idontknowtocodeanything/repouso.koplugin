-- 7.24: os jogos do catálogo do Storefront em Mais › Jogos › Escolher os jogos.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local lfs = require("libs/libkoreader-lfs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Cat = require("repouso_gamecat")
local Games = require("repouso_games")
local Store = require("repouso_gamestore")
local I18n = require("repouso_i18n")

local function encode(v) -- só o que este teste usa
    if type(v) == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
    if type(v) ~= "table" then return tostring(v) end
    local out = {}
    if v[1] ~= nil or next(v) == nil then
        for i, x in ipairs(v) do out[i] = encode(x) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    for k, x in pairs(v) do out[#out + 1] = encode(k) .. ":" .. encode(x) end
    return "{" .. table.concat(out, ",") .. "}"
end
local ROOT = TESTDIR .. "/loja"
local LISTA = ROOT .. "/cache/repouso-jogos.txt"
local function write(p, s)
    if p ~= LISTA then os.remove(LISTA) end -- aqui, dois catálogos do mesmo tamanho saem no mesmo segundo
    local f = assert(io.open(p, "wb")); f:write(s); f:close()
end
os.execute("rm -rf '" .. ROOT .. "' && mkdir -p '" .. ROOT .. "/cache/Storefront' '" .. ROOT .. "/sf'")
local CACHE, OWN = ROOT .. "/cache/Storefront/storefront_plugins.json", ROOT .. "/sf/catalog.json"
local asked
local mod = { path = ROOT .. "/sf/" }
function mod.promptPluginInstallOptions(_, repo, rel, pick) asked = { repo, rel, pick } end
function mod.addToMainMenu(_, m) m.Loja = { text = "Loja", callback = function() asked = "aberta" end } end

local function repo(owner, name, desc, stars, more)
    local r = { id = #name + #owner, name = name, owner = owner, full_name = owner .. "/" .. name, description = desc,
        stars = stars, default_branch = "main", pushed_at = "2026-03-09T10:00:00Z" }
    for k, v in pairs(more or {}) do r[k] = v end
    return r
end
local OURS = Cat.LIST[1].repo
local REPOS = {
    repo("ana", "sudoku.koplugin", "Sudoku simples", 3), repo("bia", "sudoku.koplugin", "Outro sudoku", 9),
    repo("ana", "luzes.koplugin", "A small puzzle game", 1), repo("ana", "lightsout.koplugin", "Basic lights Out for all", 2),
    repo("ana", "notas.koplugin", "Notes with tags", 90), repo("ana", "controle.koplugin", "Bluetooth game controller", 50),
    repo("ana", "gamificacao.koplugin", "Gamified reading stats", 40), repo("ana", "KoMahjong", "Peças", 0),
    repo("ana", "go.koplugin", "KOReader plugin: go", 0),
    repo(OURS:match("^[^/]+"):upper(), OURS:match("/(.*)$"), "Solitaire", 70),
}
local function catalog(list, ts, key) return encode({ generated_timestamp = ts, [key or "plugins"] = list }) end
local function names(list) local n = {}; for i, g in ipairs(list) do n[i] = g.repo end return table.concat(n, " ") end

T.suite("7.24: loja: o arquivo do catálogo")
T.eq(Store.list(mod, nil, ROOT), nil, "sem arquivo nenhum")
write(OWN, catalog({ repo("ana", "xadrez.koplugin", "", 1) }, 100))
T.eq(names(Store.list(mod, nil, ROOT)), "ana/xadrez.koplugin", "o que vem com o Storefront")
write(CACHE, catalog({ repo("ana", "damas-game.koplugin", "", 1) }, 100, "repos"))
T.eq(names(Store.list(mod, nil, ROOT)), "ana/damas-game.koplugin", "a cópia do aparelho, da mesma data, vale mais")
write(OWN, catalog({ repo("ana", "xadrez.koplugin", "", 1) }, 200))
T.eq(names(Store.list(mod, nil, ROOT)), "ana/xadrez.koplugin", "o mais novo dos dois")
write(OWN, '{"generated_timestamp":300,"plugins":[{"name":')
T.eq(names(Store.list(mod, nil, ROOT)), "ana/damas-game.koplugin", "JSON cortado: usa o outro")
write(CACHE, "[]"); T.eq(Store.list(mod, nil, ROOT), nil, "nenhum dos dois serve")
write(OWN, catalog({}, 300)); T.eq(Store.list(mod, nil, ROOT), nil, "lista vazia")
local max0 = Store.MAX_FILE
write(OWN, catalog(REPOS, 300)); Store.MAX_FILE = 100
T.eq(Store.list(mod, nil, ROOT), nil, "arquivo grande demais não é lido")
Store.MAX_FILE = max0
T.eq(Store.list({}, nil, ROOT), nil, "plugin sem pasta")

T.suite("7.24: loja: a lista guardada")
local decode0, decoded = require("repouso_http").decodeJSON, 0
require("repouso_http").decodeJSON = function(t) decoded = decoded + 1; return decode0(t) end
local first = Store.list(mod, nil, ROOT)
T.eq(decoded, 1, "na primeira vez, lê o catálogo")
local again = Store.list(mod, { [OURS:lower()] = true }, ROOT)
T.ok(decoded == 1 and #again == #first - 1, "na segunda, só a lista guardada")
local same = true
for i, g in ipairs(Store.list(mod, nil, ROOT)) do for k, v in pairs(first[i]) do same = same and g[k] == v end end
T.ok(same, "com os mesmos dados")
local text = assert(io.open(LISTA)):read("*a")
write(LISTA, text .. "../x\tgame\t1\t\t\t\t\nana\tnotas\t9\t\t\t\tnada\nlixo\n")
T.eq(#Store.list(mod, nil, ROOT), #first, "o que foi mexido nela é conferido de novo")
write(LISTA, "lixo"); Store.list(mod, nil, ROOT); T.eq(decoded, 2, "estragada: lê o catálogo")
local f = assert(io.open(CACHE, "wb")); f:write(catalog({ repo("ana", "novo-game", "", 1) }, 999, "repos")); f:close()
T.ok(names(Store.list(mod, nil, ROOT)) == "ana/novo-game" and decoded == 3, "catálogo novo: lê de novo")
write(CACHE, "[]"); require("repouso_http").decodeJSON = decode0

T.suite("7.24: loja: quais são jogos")
local list = Store.list(mod, { [OURS:lower()] = true }, ROOT)
T.eq(names(list), "bia/sudoku.koplugin ana/sudoku.koplugin ana/lightsout.koplugin ana/luzes.koplugin ana/go.koplugin ana/KoMahjong",
    "só os jogos, sem os nossos, do mais estrelado ao menos")
T.eq(list[3].name, "Lights Out", "o nome, como a descrição escreve")
T.eq(list[5].desc, "", "uma descrição que só repete o nome não aparece")
T.eq(list[1].draw, "numeros", "desenho pelo tipo"); T.eq(list[4].draw, "outros", "ou o neutro")
for _, d in ipairs({ "numeros", "outros" }) do T.ok(lfs.attributes("icons/jogo_" .. d .. ".svg", "mode") == "file", "desenho " .. d) end
T.eq(Store.title("my_word-game", ""), "My word game", "nome sem traços"); T.eq(Store.title("vnds", ""), "VNDS", "sigla")
for _, n in ipairs({ "KoMahjong", "puzzle", "connections", "battleship", "numbrix", "vnds" }) do T.ok(Games.isGame(n), n .. ": reconhecido depois de instalado") end
T.ok(Games.isGame("yahtzee", nil, "fill your score sheet") and Games.isGame("betweenlines", nil, "Sudoku with lines") and Games.isGame("battleshipswifi")
    and Games.isGame("goreader", nil, "a Go (weiqi/baduk) plugin"), "os que a regra perdia")
T.ok(not Games.isGame("kindlebtcontroller", nil, "Bluetooth game controllers"), "um controle não é um jogo")
T.eq(Store.title("magium-koreader", ""), "Magium", "sem o nome do KOReader")
for _, n in ipairs({ "chessboard", "randomizer", "dashboard", "_skeleton", "chesscourse" }) do T.ok(not Games.isGame(n, nil, "recent games"), n .. ": não é um jogo") end

T.suite("7.24: loja: dados tortos")
local bad = {
    "texto", 7, {}, repo("ana", "", "game", 1), repo("ana", "../fora", "game", 1), repo("ana", "a/b", "game", 1),
    repo("ana", "a..b-game", "", 1), repo("a b", "x-game", "", 1), repo("ana;rm", "x-game", "", 1), repo(("a"):rep(50), "x-game", "", 1),
    repo("ana", ("g"):rep(200) .. "game", "", 1), repo("ana", "$(x)game", "", 1), { name = "x-game" }, { owner = "ana" },
    repo("ana", "semtudo-game", nil, nil, { default_branch = "a b;c", pushed_at = 5, stars = "muitas" }),
    repo("ana", "login-game", { 1 }, -4, { owner = { login = "ana" } }),
    repo("ana", "texto-game", "a\nb\tc \226\128\174trocado\255\226\128 " .. ("é"):rep(400), 1),
}
write(OWN, catalog(bad, 400))
list = Store.list(mod, nil, ROOT)
T.eq(names(list), "ana/texto-game ana/login-game ana/semtudo-game", "só nomes seguros entram")
T.ok(list[1].desc:find("^a b c trocadoé") or list[1].desc:find("^a b c trocado é"), "descrição numa linha, sem sinais escondidos")
T.ok(#list[1].desc < 500 and list[1].desc:find("…$"), "e curta")
T.ok(list[3].stars == 0 and not list[3].pushed and not list[3].branch and list[2].stars == 0 and list[2].desc == "", "campos tortos: ficam vazios")
local many = {}
for i = 1, 700 do many[i] = repo("ana", "game" .. i, "", i) end
write(OWN, catalog(many, 500)); T.eq(#Store.list(mod, nil, ROOT), Store.MAX_GAMES, "há um limite")

T.suite("7.24: loja: a tela")
local UI = require("repouso_gamecat_ui")
local UIManager = require("ui/uimanager")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local show0, close0, dirty0, tick0 = UIManager.show, UIManager.close, UIManager.setDirty, UIManager.nextTick
local shown = {}
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close, UIManager.setDirty = function() end, function() end
UIManager.nextTick = function(_, f) f() end
local bb = setmetatable({}, { __index = function() return function() return 600 end end })
local function press(s, a)
    for _, b in ipairs(s.buttons) do if b.action == a then s:onTapCat(nil, { pos = { x = b.x + 3, y = b.y + 3 } }); return true end end
end
local installed0, find0, list0, loaded0 = Cat.installed, Store.find, Store.list, package.loaded.storefront_installs
local have = {}
Cat.installed = function(f) return have[f] or false end
Store.list = function(m, skip) return list0(m, skip, ROOT) end
local rec = {}
package.loaded.storefront_installs = { list = function() return rec end }

local s = UI.open(plug)
T.ok(#s.list == #Cat.LIST and s.pages == 1 and s.note:find("Storefront", 1, true), "sem o Storefront: os nossos, numa página, e a frase")
T.ok(not press(s, "kinds"), "sem tipos a escolher")
T.ok(s.rows[#s.rows].y + s.rows[#s.rows].h <= s.note_y and pcall(s.paintTo, s, bb, 0, 0), "a frase cabe embaixo da lista")
Store.find = function() return mod end
write(OWN, catalog(REPOS, 600))
for _, sz in ipairs({ { 600, 800 }, { 800, 600 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = sz[1], sz[2]
    s = UI.open(plug)
    local n, ok = 0, true
    for page = 1, s.pages do
        ok = ok and pcall(s.paintTo, s, bb, 0, 0)
        for _, r in ipairs(s.rows) do n = n + 1; ok = ok and r.y + r.h <= s.bottom and r.h >= 48 end
        if page < s.pages then press(s, "next") end
    end
    T.ok(ok and n == #Cat.LIST + 6 and not s.note, "tudo em páginas, " .. sz[1] .. "x" .. sz[2])
    press(s, "kinds")
    ok = ok and pcall(s.paintTo, s, bb, 0, 0) and s.rows[#s.rows].y + s.rows[#s.rows].h <= s.bottom and s.rows[1].h >= 48
    s:onBack()
    ok = ok and not s.choosing and not s.closed
    for _, b in ipairs(s.buttons) do ok = ok and b.h >= 54 and b.x + b.w <= s.dimen.w and (b.y >= s.bottom or b.y + b.h <= s.top) end
    for _, e in ipairs(s.list) do s.game = e; s:layout(); ok = ok and pcall(s.paintTo, s, bb, 0, 0) end
    T.ok(ok, "os detalhes, " .. sz[1] .. "x" .. sz[2])
end
S.screen_w, S.screen_h = nil, nil
s = UI.open(plug)
T.ok(s.rows[#Cat.LIST].game == Cat.LIST[#Cat.LIST] and #s.rows == #Cat.LIST, "a primeira página são os nossos")
local b = s.buttons
T.ok(b[1].label == "‹ Voltar" and b[2].label == "‹" and b[3].label == "1 / " .. s.pages and b[4].label == "›", "‹ Voltar primeiro, a página entre as setas")
T.ok(b[1].x < b[2].x and b[2].x < b[3].x and b[3].x < b[4].x and b[2].w >= 54 and b[4].w >= 54, "nessa ordem, com lugar para o dedo")
T.ok(b[2].off and not b[4].off and not b[3].action, "na primeira, a ‹ fica cinza; o número só informa")
s:onTapCat(nil, { pos = { x = b[3].x + 3, y = b[3].y + 3 } }); T.eq(s.page, 1, "tocar no número não faz nada")
press(s, "next"); press(s, "kinds")
local seen, sum = {}, 0
for i, r in ipairs(s.rows) do seen[i] = r.pick.text; if i > 4 then sum = sum + r.pick.n end end
T.eq(table.concat(seen, " ", 4), "Todos Tabuleiro Números Palavras Cartas Outros", "os tipos")
T.ok(sum == #s.all and s.rows[4].pick.n == sum, "com quantos há em cada um")
s:onTapCat(nil, { pos = { x = 200, y = s.rows[6].y + 9 } })
local only = true
for _, g in ipairs(s.list) do only = only and Store.kind(g) == "number" end
T.ok(only and s.page == 1 and #s.list == 4 and s.kind == "number", "só os de números, da primeira página")
T.eq(s.buttons[#s.buttons].label, "Estrelas · números ›", "o botão diz qual")
s.game = s.list[1]; s:onBack(); T.eq(s.kind, "number", "Voltar do jogo: ainda neste tipo")
s.counts.card = nil; press(s, "kinds"); T.eq(#s.rows, 8, "um tipo vazio não aparece")
s:onTapCat(nil, { pos = { x = 200, y = s.rows[4].y + 9 } }); T.ok(not s.kind and #s.list == #s.all, "Todos: todos")
s:onCloseWidget(); s = UI.open(plug); T.ok(not s.kind, "abrir de novo: todos")
local function pick(r) for _, e in ipairs(s.list) do if e.repo == r then s.game = e; s:layout(); return e end end end
local e = pick("ana/lightsout.koplugin")
T.eq(UI.about(e), "ana · 2 estrelas · mudou em 09/03/2026", "autor, estrelas e data")
T.ok(not press(s, "install") and press(s, "store"), "só pelo Storefront")
T.ok(asked[1].owner == "ana" and asked[1].name == "lightsout.koplugin" and asked[1].full_name == e.repo and asked[1].default_branch == "main" and asked[3] == true,
    "o pedido, com o que ele precisa")
T.ok(not Cat.fresh.lightsout, "ainda não instalado")
have.lightsout, rec["lightsout.koplugin"] = true, { dirname = "lightsout.koplugin", owner = "ana", repo = "lightsout.koplugin" }
s:paintTo(bb, 0, 0)
T.ok(s.now == "in" and Cat.fresh.lightsout and not press(s, "store") and s.buttons[#s.buttons].action == "restart", "instalado: a tela percebe e oferece reiniciar")
local picked = plug:getSetting("games_picked")
T.ok(type(picked) ~= "table" or picked.lightsout == nil, "um nome conhecido não precisa de marca")
pick("ana/luzes.koplugin"); have.luzes = true; s:paintTo(bb, 0, 0)
T.eq(plug:getSetting("games_picked").luzes, true, "um nome desconhecido entra em Mais › Jogos")
plug:setSetting("games_picked", picked); have.luzes, Cat.fresh.luzes = nil, nil
have.sudoku, rec["sudoku.koplugin"] = true, { dirname = "sudoku.koplugin", owner = "ana", repo = "sudoku.koplugin" }
pick("bia/sudoku.koplugin"); T.ok(s.now == "other" and #s.buttons == 1, "a pasta é do outro sudoku: não troca")
pick("ana/sudoku.koplugin"); T.eq(s.now, "in", "este é o instalado")
rec["sudoku.koplugin"] = nil
pick("bia/sudoku.koplugin"); T.eq(s.now, "in", "sem anotação, o primeiro da lista")
have.outrapasta, rec.x = true, { dirname = "outrapasta.koplugin", owner = "ana", repo = "KoMahjong" }
pick("ana/KoMahjong"); T.eq(s.now, "in", "instalado noutra pasta")

T.suite("7.24: loja: quando o Storefront falha")
local fn = mod.promptPluginInstallOptions
e = pick("ana/luzes.koplugin")
for what, f in pairs({ ["sem a função"] = false, ["a função quebra"] = function() error("x") end }) do
    mod.promptPluginInstallOptions, asked, shown = f or nil, nil, {}
    press(s, "store")
    T.ok(asked == "aberta" and shown[1].text:find("Procure Luzes nele", 1, true), what .. ": abre o Storefront e diz o que procurar")
end
local menu0 = mod.addToMainMenu
mod.addToMainMenu, shown = nil, {}
press(s, "store"); T.eq(shown[1].text, "Não deu para abrir o Storefront.", "nem isso: só avisa")
mod.addToMainMenu, mod.promptPluginInstallOptions = menu0, fn
s:onCloseWidget(); T.eq(#s.list, 0, "ao fechar, a lista é solta")
write(OWN, "{"); asked = nil
s = UI.open(plug)
T.ok(#s.list == #Cat.LIST and s.note == "Não deu para ler o catálogo do Storefront.", "catálogo ilegível: os nossos e o aviso")
T.ok(pcall(s.paintTo, s, bb, 0, 0) and press(s, "open") and asked == "aberta", "e o caminho para o Storefront")
Store.find = function() error("x") end
T.eq(#UI.open(plug).list, #Cat.LIST, "um Storefront com defeito não derruba a tela")
I18n.setLanguage("en"); T.eq(UI.about(e), "ana · 1 star · updated 09/03/2026", "em inglês"); I18n.setLanguage("pt")

Cat.fresh.lightsout = nil
Cat.installed, Store.find, Store.list, package.loaded.storefront_installs = installed0, find0, list0, loaded0
UIManager.show, UIManager.close, UIManager.setDirty, UIManager.nextTick = show0, close0, dirty0, tick0
os.execute("rm -rf '" .. ROOT .. "'")
