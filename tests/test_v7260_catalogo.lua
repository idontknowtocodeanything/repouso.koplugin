-- 7.26: ordem, tipo e busca em Mais › Jogos › Escolher os jogos.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Cat = require("repouso_gamecat")
local Store = require("repouso_gamestore")
local UI = require("repouso_gamecat_ui")
local UIManager = require("ui/uimanager")
local I18n = require("repouso_i18n")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("games_view", nil)
UIManager.setDirty = function() end
local bb = setmetatable({}, { __index = function() return function() return 600 end end })

local function game(folder, name, desc, stars, pushed)
    local e = { store = true, folder = folder, repo = "ana/" .. folder, owner = "ana", repo_name = folder, author = "ana", name = name,
        desc = desc, stars = stars, pushed = pushed }
    e.draw = Store.drawing(e)
    return e
end
local FEW = { game("horta", "Horta", "Plant and harvest", 9, "2026-02-01"), game("agata", "Ágata", "", 5, "2026-12-20"),
    game("azulejo", "azulejo", "Match the tiles", 5), game("inkmate", "Inkmate", "Chess for e-ink", 3, "2026-12-03"),
    game("dokuverde", "Doku verde", "Sudoku", 1, "2025-07-09") }
local reads, dates, more = 0, {}, FEW
for i, e in ipairs(Cat.LIST) do dates[e.repo:lower()] = i ~= 2 and string.format("2026-0%d-15", i) or nil end
local list0, find0 = Store.list, Store.find
Store.list = function() reads = reads + 1; return more, dates end
Store.find = function() return {} end

local function press(s, a)
    for _, b in ipairs(s.buttons) do if b.action == a then s:onTapCat(nil, { pos = { x = b.x + 3, y = b.y + 3 } }); return b end end
end
local function pick(s, what) -- o botão do alto e uma linha da página dele
    press(s, "kinds")
    for _, r in ipairs(s.rows) do
        if r.pick.text == what then s:onTapCat(nil, { pos = { x = r.x + 60, y = r.y + 9 } }); return true end
    end
end
local function names(s, n)
    local out = {}
    for i = 1, n or #s.list do out[i] = s.list[i].name end
    return table.concat(out, ", ")
end

T.suite("7.26: catálogo: a ordem")
local s = UI.open(plug)
T.eq(s.buttons[#s.buttons].label, "Estrelas · todos ›", "um botão diz a ordem e o tipo")
T.ok(s.list[1] == Cat.LIST[1] and s.list[10].name == "Horta", "como sempre: os testados e depois os mais estrelados")
press(s, "next"); T.eq(s.page, 2, "na segunda página")
T.ok(pick(s, "Nome, de A a Z") and s.page == 1 and not s.choosing, "escolher volta à lista, na primeira página")
T.eq(names(s), "2048, Ágata, azulejo, Caça-palavras, Damas, Doku verde, Horta, Inkmate, Jogos de tabuleiro, Mercador, Nonograma, Paciência, "
    .. "Quebra-cabeça de deslizar, Sokoban", "A–Z, sem olhar acento nem maiúscula, com os testados no meio")
T.eq(s.buttons[#s.buttons].label, "A–Z · todos ›", "e o botão mostra")
T.eq(s:under(FEW[1]), "ana · Plant and harvest", "a segunda linha, sem a data")
pick(s, "Atualizados há pouco")
T.eq(names(s, 4), "Ágata, Inkmate, Mercador, Quebra-cabeça de deslizar", "os que mudaram há pouco, com os testados pela data do catálogo")
T.eq(s.list[#s.list].name .. ", " .. s.list[#s.list - 1].name, "Jogos de tabuleiro, azulejo", "sem data: no fim, pelo nome")
T.eq(s:under(FEW[1]), "mudou em 01/02/2026 · ana · Plant and harvest", "a data na segunda linha")
T.eq(s:under(FEW[3]), "sem data · ana · Match the tiles", "ou que não há data")
T.eq(reads, 1, "o catálogo foi lido uma vez só")
T.eq(Cat.LIST[1].pushed, nil, "a nossa lista não muda")

T.suite("7.26: catálogo: o tipo")
pick(s, "Tabuleiro")
T.eq(names(s), "Inkmate, Damas, Jogos de tabuleiro", "o tipo, na ordem escolhida")
T.eq(s.buttons[#s.buttons].label, "Recentes · tabuleiro ›", "o botão diz os dois")
s:onCloseWidget(); T.ok(not s.all[1] and not s.list[1] and not next(s.dates), "fechado: nada na memória")
s = UI.open(plug)
T.eq(s.buttons[#s.buttons].label, "Recentes · tabuleiro ›", "fica guardado")
s:onBack(); T.ok(true, "Voltar sai do catálogo"); T.eq(plug:getSetting("games_view").kind, "board", "e não desfaz a escolha")
more = { FEW[1] }
local ours = Cat.LIST
Cat.LIST = { ours[4] }
s = UI.open(plug)
T.ok(#s.list == 0 and s.pages == 1 and pcall(s.paintTo, s, bb, 0, 0), "o tipo guardado ficou vazio: a tela diz")
T.ok(press(s, "all") and #s.list == 2 and not s.kind and s.order == "date", "Mostrar todos, na mesma ordem")
Cat.LIST, more = ours, FEW
pick(s, "Mais estrelas"); T.eq(plug:getSetting("games_view"), nil, "de volta ao comum: nada guardado")
plug:setSetting("games_view", { order = "preço", kind = 7 })
s = UI.open(plug); T.ok(s.order == "stars" and not s.kind, "ajuste estranho: o comum")
plug:setSetting("games_view", { order = "name", kind = "card" })
Store.find = function() return nil end; more = nil
s = UI.open(plug); T.ok(#s.list == #Cat.LIST and s.list[1] == Cat.LIST[1] and not press(s, "kinds"), "sem o Storefront: os nossos, sem o botão")
Store.find = function() return {} end; more = FEW
plug:setSetting("games_view", nil)

T.suite("7.26: catálogo: a busca")
s = UI.open(plug); press(s, "kinds")
T.ok(not press(s, "search"), "lista curta: sem busca")
more = {}
for i = 1, 163 do more[i] = game("jogo" .. i, "Jogo " .. i, i % 9 == 0 and "Chess" or "", i, "2026-01-01") end
more[164] = FEW[2]
local typed, dialog, asked = "agat", nil, 0
package.loaded["ui/widget/inputdialog"] = { new = function(_, o)
    dialog, asked = o, asked + 1
    function o.getInputText() return typed end
    function o.onShowKeyboard() end
    return o
end }
s = UI.open(plug); pick(s, "Nome, de A a Z"); pick(s, "Cartas")
local function search(what)
    typed = what
    press(s, "kinds"); press(s, "search")
    for _, b in ipairs(dialog.buttons[1]) do if b.is_enter_default then b.callback() end end
end
search("ÁGATA"); T.eq(names(s), "Ágata", "pelo nome, em todos os tipos")
T.eq(s.buttons[#s.buttons].label, "A–Z · “ÁGATA” ›", "o botão mostra a busca")
search("xadrez"); T.eq(names(s), "Jogos de tabuleiro", "e pela descrição")
s:onBack(); T.ok(not s.query and #s.list == #s.all and not s.closed, "Voltar desfaz a busca")
search("zzz[%"); T.ok(#s.list == 0 and pcall(s.paintTo, s, bb, 0, 0), "nada achado, nem com sinais")
T.ok(press(s, "all") and #s.list == #s.all, "Mostrar todos")
search("象棋"); T.eq(#s.list, 0, "outro alfabeto: não vira busca vazia"); press(s, "all")
search("  "); T.ok(not s.query, "vazia: nada muda")
search("chess"); s.game = s.list[1]; s:onBack(); T.eq(s.query, "chess", "Voltar do jogo: a mesma busca")
pick(s, "Palavras"); T.ok(not s.query and s.kind == "word", "escolher um tipo desfaz a busca")
s:onCloseWidget(); s = UI.open(plug); T.ok(not s.query, "a busca não fica guardada")

T.suite("7.26: catálogo: cabe na tela")
for _, lang in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(lang)
    for _, sz in ipairs({ { 600, 800 }, { 800, 600 }, { 1072, 1448 }, { 1448, 1072 } }) do
        S.screen_w, S.screen_h = sz[1], sz[2]
        s = UI.open(plug)
        local ok = true
        local function look()
            ok = ok and pcall(s.paintTo, s, bb, 0, 0)
            for i, r in ipairs(s.rows) do
                local n = s.rows[i + 1]
                ok = ok and r.y + r.h <= s.bottom and r.h >= 54 and r.x + r.w <= s.dimen.w and (not n or n.y >= r.y + r.h or n.x >= r.x + r.w)
            end
            for _, b in ipairs(s.buttons) do ok = ok and b.h >= 54 and b.x + b.w <= s.dimen.w end
        end
        for _, o in ipairs(Store.ORDERS) do s:show(o, "board"); look() end
        press(s, "kinds"); look()
        T.ok(ok and #s.rows == 9, lang .. ", " .. sz[1] .. "x" .. sz[2])
    end
end
I18n.setLanguage("en"); T.ok(I18n.T("Atualizados há pouco") ~= "Atualizados há pouco", "traduzido")
I18n.setLanguage("pt"); S.screen_w, S.screen_h = nil, nil
Store.list, Store.find = list0, find0
plug:setSetting("games_view", nil)
