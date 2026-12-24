--[[--
7.26: uma contagem que termina num minuto cheio, para andar junto com o
relógio, e que pode parar e continuar. Só a conta: não desenha, não agenda
nada e não guarda em disco. `c` é uma tabela qualquer; as horas são de os.time.
]]
local Timer = {}

local function round(t) return math.floor((t + 30) / 60) * 60 end
local function minutes(secs) return math.ceil(secs / 60) end

--- Conta `mins` minutos a partir de `from`.
function Timer.start(c, mins, from)
    c.minutes, c.held = mins, nil
    c.due = from + mins * 60 -- o fim exato; `stop`, o que se mostra
    c.stop = round(c.due)
end

--- Minutos que faltam, de 1 ao total; parada, sempre os mesmos.
function Timer.left(c, now)
    return c.held and c.held.left or math.max(1, math.min(c.minutes, minutes(c.stop - now)))
end

--- Para o tempo.
function Timer.hold(c, now)
    if c.held then return end
    c.held = { left = Timer.left(c, now), secs = math.max(1, c.due - now), at = now }
end

--- Continua de onde parou, sem mostrar mais minutos do que antes.
function Timer.resume(c, now)
    local h = c.held
    if not h then return end
    c.held, c.due = nil, now + h.secs
    c.stop = round(c.due)
    while minutes(c.stop - now) > h.left do c.stop = c.stop - 60 end
    if c.stop <= now then c.stop = c.stop + 60 end
end

--- Há quantos segundos está parada (0: não está, ou o relógio foi atrasado).
function Timer.heldFor(c, now)
    local h = c.held
    if not h then return 0 end
    if now < h.at then h.at = now end
    return now - h.at
end

return Timer
