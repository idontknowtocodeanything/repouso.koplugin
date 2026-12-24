--[[--
7.6.4: Tabela de Schulte, como a do EinkDashboard: uma grade 5 × 5
embaralhada; toque nos números de 1 a 25, em ordem. Os números só aparecem
ao tocar em Começar; a pausa esconde a grade e não conta o tempo. Guarda o
melhor tempo sem erro. Só a lógica; a tela fica em repouso_games_ui.lua.
]]
local Schulte = { SIZE = 5 }

--- Jogo novo, embaralhado. `seed` para repetir nos testes.
function Schulte.new(seed)
    local n = Schulte.SIZE * Schulte.SIZE
    local state = seed or os.time()
    local function rng(k)
        state = (state * 1103515245 + 12345) % 2147483648
        return math.floor(state / 65536) % k + 1
    end
    local cells = {}
    for i = 1, n do cells[i] = i end
    for k = n, 2, -1 do local j = rng(k); cells[k], cells[j] = cells[j], cells[k] end
    return { cells = cells, n = n, next = 1, errors = 0, state = "ready", elapsed = 0, started_at = nil }
end

--- Começa ou continua (`now`: segundos, com fração).
function Schulte.start(g, now)
    if g.state == "ready" or g.state == "paused" then
        g.state, g.started_at = "running", now
    end
end

function Schulte.pause(g, now)
    if g.state ~= "running" then return end
    g.elapsed = g.elapsed + math.max(0, now - (g.started_at or now))
    g.state, g.started_at = "paused", nil
end

function Schulte.time(g, now)
    if g.state == "running" then return g.elapsed + math.max(0, now - (g.started_at or now)) end
    return g.elapsed
end

--- Toque na casa `i`. Devolve "ok", "wrong", "done" ou nil (fora de jogo).
function Schulte.tap(g, i, now)
    if g.state ~= "running" or not g.cells[i] then return nil end
    if g.cells[i] ~= g.next then
        g.errors = g.errors + 1
        return "wrong"
    end
    g.next = g.next + 1
    if g.next > g.n then
        g.elapsed = g.elapsed + math.max(0, now - (g.started_at or now))
        g.state, g.started_at = "done", nil
        return "done"
    end
    return "ok"
end

--- O número já foi achado?
function Schulte.found(g, i) return g.cells[i] and g.cells[i] < g.next end

--- Melhor tempo: só conta jogo terminado sem erro. Devolve o novo melhor e
--- se é recorde.
function Schulte.best(g, old)
    if g.state ~= "done" or g.errors > 0 then return old, false end
    local t = math.floor(g.elapsed * 10 + 0.5) / 10
    if not old or t < old then return t, true end
    return old, false
end

--- "42,3 s" ou "1 min 05 s"
function Schulte.formatTime(s, comma)
    s = tonumber(s) or 0
    if s < 60 then
        local txt = string.format("%.1f s", s)
        return comma ~= false and (txt:gsub("%.", ",")) or txt
    end
    return string.format("%d min %02d s", math.floor(s / 60), math.floor(s % 60))
end

return Schulte
