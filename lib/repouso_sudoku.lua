--[[--
7.6.4: Sudoku, como o do EinkDashboard: um jogo de cada vez, no seu ritmo.
Só a lógica (sem tela): gera um tabuleiro com solução única, com 42, 35 ou
29 números dados, e guarda o jogo para continuar depois. A tela fica em
repouso_games_ui.lua.

Tabuleiro: 81 casas, índice 1..81 (linha a linha). 0 = vazia.
Gerador: preenche um tabuleiro inteiro ao acaso (busca com a casa de menos
opções primeiro) e tira números um a um, só se a solução continuar única.
]]
local bit = require("bit")
local band, bor, bxor, lshift = bit.band, bit.bor, bit.bxor, bit.lshift

local Sudoku = { LEVELS = { { key = "easy", givens = 42 }, { key = "medium", givens = 35 }, { key = "hard", givens = 29 } } }
Sudoku.LEVEL_BY_KEY = {}
for _, l in ipairs(Sudoku.LEVELS) do Sudoku.LEVEL_BY_KEY[l.key] = l end

local ROW, COL, BOX = {}, {}, {}
for i = 1, 81 do
    local r, c = math.floor((i - 1) / 9), (i - 1) % 9
    ROW[i], COL[i], BOX[i] = r + 1, c + 1, math.floor(r / 3) * 3 + math.floor(c / 3) + 1
end
Sudoku.ROW, Sudoku.COL, Sudoku.BOX = ROW, COL, BOX
local FULL = 0x3FE -- bits 1..9

local function popcount(m)
    local n = 0
    while m ~= 0 do m = band(m, m - 1); n = n + 1 end
    return n
end

--- Conta soluções (até `limit`). Com `rng`, tenta os números ao acaso e deixa
--- a primeira solução em `g` (é assim que o tabuleiro cheio é feito).
function Sudoku.solve(g, limit, rng)
    local rows, cols, boxes = {}, {}, {}
    for k = 1, 9 do rows[k], cols[k], boxes[k] = 0, 0, 0 end
    for i = 1, 81 do
        local v = g[i]
        if v ~= 0 then
            local b = lshift(1, v)
            if band(rows[ROW[i]], b) ~= 0 or band(cols[COL[i]], b) ~= 0 or band(boxes[BOX[i]], b) ~= 0 then return 0 end
            rows[ROW[i]] = bor(rows[ROW[i]], b); cols[COL[i]] = bor(cols[COL[i]], b); boxes[BOX[i]] = bor(boxes[BOX[i]], b)
        end
    end
    local count, done = 0, false
    local work = {}
    for i = 1, 81 do work[i] = g[i] end
    local function rec()
        -- a casa vazia com menos opções
        local best, best_mask, best_n = nil, 0, 10
        for i = 1, 81 do
            if work[i] == 0 then
                local m = band(FULL, bxor(FULL, bor(rows[ROW[i]], cols[COL[i]], boxes[BOX[i]])))
                local n = popcount(m)
                if n == 0 then return end
                if n < best_n then best, best_mask, best_n = i, m, n; if n == 1 then break end end
            end
        end
        if not best then
            count = count + 1
            if rng and count == 1 then for i = 1, 81 do g[i] = work[i] end end
            if count >= limit then done = true end
            return
        end
        local opts = {}
        for v = 1, 9 do if band(best_mask, lshift(1, v)) ~= 0 then opts[#opts + 1] = v end end
        if rng then
            for k = #opts, 2, -1 do local j = rng(k); opts[k], opts[j] = opts[j], opts[k] end
        end
        local r, c, x = ROW[best], COL[best], BOX[best]
        for _, v in ipairs(opts) do
            local b = lshift(1, v)
            work[best] = v
            rows[r], cols[c], boxes[x] = bor(rows[r], b), bor(cols[c], b), bor(boxes[x], b)
            rec()
            rows[r], cols[c], boxes[x] = bxor(rows[r], b), bxor(cols[c], b), bxor(boxes[x], b)
            work[best] = 0
            if done then return end
        end
    end
    rec()
    return count
end

--- Um jogo novo: { puzzle = {81}, solution = {81} }. `givens`: quantos números
--- ficam (42, 35 ou 29); `seed`: para repetir o mesmo tabuleiro nos testes.
function Sudoku.generate(givens, seed)
    local state = seed or os.time()
    local function rng(n) -- gerador próprio: não mexe no math.random de ninguém
        state = (state * 1103515245 + 12345) % 2147483648
        return math.floor(state / 65536) % n + 1
    end
    local sol = {}
    for i = 1, 81 do sol[i] = 0 end
    Sudoku.solve(sol, 1, rng)
    local puzzle = {}
    for i = 1, 81 do puzzle[i] = sol[i] end
    local order = {}
    for i = 1, 81 do order[i] = i end
    for k = 81, 2, -1 do local j = rng(k); order[k], order[j] = order[j], order[k] end
    local left = 81
    for _, i in ipairs(order) do
        if left <= givens then break end
        local keep = puzzle[i]
        puzzle[i] = 0
        if Sudoku.solve(puzzle, 2) ~= 1 then puzzle[i] = keep else left = left - 1 end
    end
    return { puzzle = puzzle, solution = sol, givens = left }
end

--- Jogo em andamento a partir de um tabuleiro gerado.
function Sudoku.newGame(level, seed)
    local l = Sudoku.LEVEL_BY_KEY[level] or Sudoku.LEVELS[1]
    local g = Sudoku.generate(l.givens, seed)
    local values, notes = {}, {}
    for i = 1, 81 do values[i] = g.puzzle[i]; notes[i] = 0 end
    return { level = l.key, puzzle = g.puzzle, solution = g.solution, values = values, notes = notes,
        undo = {}, elapsed = 0, checks = 0 }
end

function Sudoku.isGiven(game, i) return game.puzzle[i] ~= 0 end

local function push(game, i)
    local u = game.undo
    u[#u + 1] = { i, game.values[i], game.notes[i] }
    if #u > 200 then table.remove(u, 1) end
end

--- Põe (ou tira, se já está) o número `v` na casa `i`. Tira o número das
--- anotações da linha, da coluna e do quadrado. Devolve true se mudou algo.
function Sudoku.place(game, i, v)
    if Sudoku.isGiven(game, i) then return false end
    push(game, i)
    if game.values[i] == v then game.values[i] = 0 else game.values[i] = v; game.notes[i] = 0 end
    if game.values[i] ~= 0 then
        local b = lshift(1, v)
        for j = 1, 81 do
            if j ~= i and (ROW[j] == ROW[i] or COL[j] == COL[i] or BOX[j] == BOX[i]) and band(game.notes[j], b) ~= 0 then
                game.notes[j] = bxor(game.notes[j], b)
            end
        end
    end
    return true
end

--- Liga ou desliga a anotação `v` na casa `i` (só em casa vazia).
function Sudoku.toggleNote(game, i, v)
    if Sudoku.isGiven(game, i) or game.values[i] ~= 0 then return false end
    push(game, i)
    game.notes[i] = bxor(game.notes[i], lshift(1, v))
    return true
end

function Sudoku.hasNote(game, i, v) return band(game.notes[i] or 0, lshift(1, v)) ~= 0 end

--- Apaga a casa (número e anotações).
function Sudoku.clear(game, i)
    if Sudoku.isGiven(game, i) or (game.values[i] == 0 and game.notes[i] == 0) then return false end
    push(game, i)
    game.values[i], game.notes[i] = 0, 0
    return true
end

--- Desfaz o último movimento; devolve a casa mudada (ou nil).
function Sudoku.undo(game)
    local u = table.remove(game.undo)
    if not u then return nil end
    local i = u[1]
    game.values[i], game.notes[i] = u[2], u[3]
    -- a anotação tirada sozinha das vizinhas não volta: é só um atalho
    return i
end

--- Casas preenchidas que não batem com a solução.
function Sudoku.wrong(game)
    local out = {}
    for i = 1, 81 do
        if not Sudoku.isGiven(game, i) and game.values[i] ~= 0 and game.values[i] ~= game.solution[i] then out[#out + 1] = i end
    end
    return out
end

function Sudoku.empty(game)
    local n = 0
    for i = 1, 81 do if game.values[i] == 0 then n = n + 1 end end
    return n
end

function Sudoku.solved(game)
    for i = 1, 81 do if game.values[i] ~= game.solution[i] then return false end end
    return true
end

-- Para guardar: as listas viram textos curtos ("530070000…").
local function enc(t) local s = {} for i = 1, 81 do s[i] = tostring(t[i]) end return table.concat(s) end
local function dec(s)
    if type(s) ~= "string" or #s ~= 81 or s:find("[^0-9]") then return nil end
    local t = {}
    for i = 1, 81 do t[i] = tonumber(s:sub(i, i)) end
    return t
end

function Sudoku.serialize(game)
    local notes = {}
    for i = 1, 81 do notes[i] = game.notes[i] or 0 end
    return { v = 1, level = game.level, puzzle = enc(game.puzzle), solution = enc(game.solution),
        values = enc(game.values), notes = notes, elapsed = math.floor(game.elapsed or 0), checks = game.checks or 0 }
end

function Sudoku.deserialize(t)
    if type(t) ~= "table" or t.v ~= 1 then return nil end
    local p, s, v = dec(t.puzzle), dec(t.solution), dec(t.values)
    if not (p and s and v) then return nil end
    local notes = {}
    for i = 1, 81 do notes[i] = tonumber(type(t.notes) == "table" and t.notes[i]) or 0 end
    return { level = Sudoku.LEVEL_BY_KEY[t.level] and t.level or "easy", puzzle = p, solution = s, values = v,
        notes = notes, undo = {}, elapsed = tonumber(t.elapsed) or 0, checks = tonumber(t.checks) or 0 }
end

return Sudoku
