-- 7.23: o Sudoku e a Tabela de Schulte de volta (eram da 7.6.4), em Mais › Jogos.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local S = require("repouso_sudoku")
local Sch = require("repouso_schulte")

T.suite("7.6.4: Sudoku")
for _, l in ipairs(S.LEVELS) do
    local g = S.generate(l.givens, 4242)
    local n = 0
    for i = 1, 81 do if g.puzzle[i] ~= 0 then n = n + 1; T.ok(g.puzzle[i] == g.solution[i], "dado bate com a solução") end end
    T.eq(n, l.givens, l.key .. ": " .. l.givens .. " números dados")
    local p = {} for i = 1, 81 do p[i] = g.puzzle[i] end
    T.eq(S.solve(p, 2), 1, l.key .. ": solução única")
end
local sol = S.generate(42, 7).solution
local okrows = true
for r = 0, 8 do
    local seen = {}
    for c = 1, 9 do local v = sol[r * 9 + c]; if seen[v] then okrows = false end; seen[v] = true end
end
T.ok(okrows, "solução válida nas linhas")
local a, b = S.generate(35, 99), S.generate(35, 99)
T.eq(table.concat(a.puzzle), table.concat(b.puzzle), "mesma semente, mesmo tabuleiro")

local g = S.newGame("easy", 11)
local empty
for i = 1, 81 do if g.puzzle[i] == 0 then empty = i; break end end
local given
for i = 1, 81 do if g.puzzle[i] ~= 0 then given = i; break end end
T.ok(not S.place(g, given, 5), "número dado não muda")
local wrongv = g.solution[empty] % 9 + 1
-- anotação na vizinha some ao pôr o número
local neigh
for j = 1, 81 do if j ~= empty and g.puzzle[j] == 0 and S.ROW[j] == S.ROW[empty] then neigh = j; break end end
if neigh then S.toggleNote(g, neigh, wrongv); T.ok(S.hasNote(g, neigh, wrongv), "anotação ligada") end
S.place(g, empty, wrongv)
if neigh then T.ok(not S.hasNote(g, neigh, wrongv), "anotação da vizinha sai") end
T.eq(#S.wrong(g), 1, "conferir acha a errada")
T.eq(S.undo(g), empty, "desfazer volta a casa")
T.eq(g.values[empty], 0, "e ela fica vazia")
S.place(g, empty, g.solution[empty])
T.eq(#S.wrong(g), 0, "certa não aparece")
S.place(g, empty, g.solution[empty])
T.eq(g.values[empty], 0, "o mesmo número de novo tira")
T.ok(not S.toggleNote(g, given, 3), "sem anotação em casa dada")
local copy = S.deserialize(S.serialize(g))
T.ok(copy and table.concat(copy.values) == table.concat(g.values) and copy.level == "easy", "guardar e continuar")
T.ok(S.deserialize({ v = 1, puzzle = "abc" }) == nil, "guardado estragado é ignorado")
for i = 1, 81 do g.values[i] = g.solution[i] end
T.ok(S.solved(g), "resolvido")

T.suite("7.6.4: Tabela de Schulte")
local s = Sch.new(5)
local seen, n = {}, 0
for _, v in ipairs(s.cells) do if not seen[v] then n = n + 1 end; seen[v] = true end
T.eq(n, 25, "1 a 25, sem repetir")
T.eq(Sch.tap(s, 1, 0), nil, "antes de começar, toque não conta")
Sch.start(s, 100)
local pos = {}
for i, v in ipairs(s.cells) do pos[v] = i end
T.eq(Sch.tap(s, pos[2], 101), "wrong", "fora de ordem é erro")
T.eq(Sch.tap(s, pos[1], 101), "ok", "o 1")
Sch.pause(s, 105)
T.eq(Sch.tap(s, pos[2], 200), nil, "pausado não conta")
Sch.start(s, 300)
local res
for v = 2, 25 do res = Sch.tap(s, pos[v], 310) end
T.eq(res, "done", "termina no 25")
T.ok(math.abs(s.elapsed - 15) < 0.01, "a pausa não conta no tempo (" .. s.elapsed .. ")")
T.eq((Sch.best(s, nil)), nil, "com erro, não vale recorde")
local s2 = Sch.new(6); Sch.start(s2, 0)
local p2 = {} for i, v in ipairs(s2.cells) do p2[v] = i end
for v = 1, 25 do Sch.tap(s2, p2[v], 21.24) end
local best, rec = Sch.best(s2, 30)
T.ok(rec and best == 21.2, "sem erro e mais rápido: recorde")
T.eq(Sch.formatTime(21.2), "21,2 s", "tempo curto")
T.eq(Sch.formatTime(65), "1 min 05 s", "tempo longo")

T.suite("7.23: a tela dos jogos")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Games = require("repouso_games_ui")
local painted = 0
local function fakeBB() -- o que a tela desenha, contado
    local bb = {}
    for _, m in ipairs({ "paintRect", "paintBorder", "paintRoundedRect", "paintCircle", "blitFrom", "colorblitFrom", "colorblitFromRGB32", "invertRect", "getWidth", "getHeight" }) do
        bb[m] = function() painted = painted + 1; return 600 end
    end
    return bb
end
local scr = Games.GameScreen:new{ plugin = plug, kind = "sudoku" }
T.ok(scr.board and scr.board.w > 0 and scr.board.y + scr.board.h <= scr.dimen.h, "tabuleiro cabe")
local last = scr.buttons[#scr.buttons]
T.ok(last.y + last.h <= scr.dimen.h, "botões cabem")
local okp = pcall(scr.paintTo, scr, fakeBB(), 0, 0)
T.ok(okp and painted > 20, "desenha sem erro (" .. painted .. ")")
local cell
for i = 1, 81 do if scr.game.puzzle[i] == 0 then cell = i; break end end
local cx = scr.board.x + (S.COL[cell] - 0.5) * scr.cell
local cy = scr.board.y + (S.ROW[cell] - 0.5) * scr.cell
scr:onTapGame(nil, { pos = { x = cx, y = cy } })
T.eq(scr.sel, cell, "toque escolhe a casa")
local b1 = scr.buttons[1]
scr:onTapGame(nil, { pos = { x = b1.x + 2, y = b1.y + 2 } })
T.eq(scr.game.values[cell], 1, "botão põe o número")
scr:onClose()
T.ok(type(plug:getSetting("sudoku_save")) == "table", "ao sair, o jogo fica guardado")
local scr2 = Games.GameScreen:new{ plugin = plug, kind = "sudoku" }
T.eq(scr2.game.values[cell], 1, "e volta igual")
plug:setSetting("sudoku_save", nil)
local sc = Games.GameScreen:new{ plugin = plug, kind = "schulte" }
T.ok(pcall(sc.paintTo, sc, fakeBB(), 0, 0), "Schulte desenha")
local start = sc.buttons[1]
sc:onTapGame(nil, { pos = { x = start.x + 2, y = start.y + 2 } })
T.eq(sc.game.state, "running", "Começar")
-- revisão de uso: o que o toque mostra, o jogo novo guardado, a tela deitada
local function tapB(w, key) for _, b in ipairs(w.buttons) do if b.action[key] then w:onTapGame(nil, { pos = { x = b.x + 2, y = b.y + 2 } }); return b end end end
T.eq(tapB(sc, "toggle") and sc.game.state, "paused", "Pausar"); tapB(sc, "toggle")
local five
for i, v in ipairs(sc.game.cells) do if v == 5 then five = i end end
sc:onTapGame(nil, { pos = { x = sc.board.x + ((five - 1) % 5 + 0.5) * sc.cell, y = sc.board.y + (math.floor((five - 1) / 5) + 0.5) * sc.cell } })
T.eq(sc.miss, five, "Schulte: o erro fica marcado na casa tocada")
T.ok(pcall(sc.paintTo, sc, fakeBB(), 0, 0), "e desenha")
local old_game = sc.game
tapB(sc, "new")
T.ok(sc.game ~= old_game and sc.game.state == "running" and not sc.miss, "De novo: outra tabela, já correndo")
for v = 1, 25 do for i, n in ipairs(sc.game.cells) do if n == v then sc:tapSchulte(i) break end end end
T.eq(sc.game.state .. #sc.buttons, "done2", "no fim, só De novo e Fechar")
plug:setSetting("schulte_best", nil)
local su = Games.GameScreen:new{ plugin = plug, kind = "sudoku" }
tapB(su, "digit")
T.eq(su:statusText(), "Toque antes numa casa vazia", "número sem casa escolhida: diz o que falta")
for i = 1, 81 do if su.game.puzzle[i] == 0 then cell = i end end
for i = 1, 81 do if i ~= cell then su.game.values[i] = su.game.solution[i] end end
T.eq(su.game and S.empty(su.game), 1, "falta uma")
su.check_msg = nil
T.eq(su:statusText(), "Falta 1 casa", "no singular")
su.sel, su.notes_mode = cell, true
su:pressSudoku({ check = true })
T.eq(su:statusText(), "Tudo certo até aqui", "Conferir responde também ao anotar")
su.notes_mode = false
local wins, won0 = 0, su.won
su.won = function(self) wins = wins + 1; return won0(self) end
su:pressSudoku({ digit = su.game.solution[cell] }); su:pressSudoku({ digit = 1 }); su:pressSudoku({ undo = true })
T.ok(wins == 1 and S.solved(su.game), "resolvido: o aviso sai uma vez e o tabuleiro não muda mais")
local BD, dlg = require("ui/widget/buttondialog"), nil
local bdnew = BD.new
BD.new = function(k, o) dlg = o; return bdnew(k, o) end
su:pressSudoku({ new = true }); BD.new = bdnew
dlg.buttons[1][1].callback()
su:onClose()
T.ok(type(plug:getSetting("sudoku_save")) == "table", "o jogo novo, depois de um resolvido, também fica guardado")
plug:setSetting("sudoku_save", nil); plug:setSetting("sudoku_best_easy", nil); plug:setSetting("sudoku_level", nil)
for _, kind in ipairs({ "sudoku", "schulte" }) do
    local w = Games.GameScreen:new{ plugin = plug, kind = kind }
    local pw, ph = w.dimen.w, w.dimen.h
    w.dimen.w, w.dimen.h = ph, pw
    w:layout()
    local fit = w.cell >= 48
    for _, b in ipairs(w.buttons) do
        fit = fit and b.x >= w.board.x + w.board.w and b.x + b.w <= w.dimen.w and b.y >= 0 and b.y + b.h <= w.dimen.h and b.w >= 48
    end
    T.ok(fit and pcall(w.paintTo, w, fakeBB(), 0, 0), kind .. " deitado: casas de 48 px ou mais e os botões ao lado")
end
T.suite("7.23: Mais › Jogos")
local shown
plug.menuOverPanel = function(_, items) shown = items; return items end
local opened = 0
local function mod(id, text) return { path = "plugins/" .. id .. ".koplugin", addToMainMenu = function(_, m)
    m[id] = { text = text, callback = function() opened = opened + 1 end } end } end
local L = require("repouso_games")
L.show(plug, {})
T.ok(#shown == 3 and shown[1].text == "Sudoku" and shown[2].text == "Tabela de Schulte" and shown[3].text == "Escolher os jogos",
    "sem nenhum plugin, os dois do Repouso e o catálogo")
L.show(plug, { hex = mod("hex", "Hex"), storefront = mod("storefront", "Loja") })
T.eq(shown[3].text, "Hex", "depois, os instalados")
T.eq(shown[#shown].text, "Baixar outros jogos (Storefront)", "e o Storefront, se estiver ligado")
for _, r in ipairs(shown[#shown - 1].sub_item_table) do T.ok(r.text ~= "Loja", "o Storefront não é um jogo") end
shown[#shown].callback(); T.eq(opened, 1, "abre o Storefront")
L.show(plug, { solitaire = mod("solitaire", "Solitaire"), hex = mod("hex", "Hex") })
T.ok(shown[3].text == "Hex" and shown[4].text == "Paciência", "o jogo do catálogo aparece com o nome do catálogo")
local UIManager = require("ui/uimanager")
local show0, top = UIManager.show, nil
UIManager.show = function(_, w) top = w end
shown[2].callback({ closeMenu = function() end })
UIManager.show = show0
T.ok(top and top.kind == "schulte", "a Tabela de Schulte abre do menu")
