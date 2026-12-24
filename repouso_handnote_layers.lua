--[[--
7.10: as camadas de uma página do caderno, como as do Ink Away
(https://github.com/EmirErtorer/ink-away.koplugin, docs/FEATURES.md, "Layers";
nenhum código copiado): o rascunho numa, a tinta noutra, o marcador embaixo.

Só a lógica. Nenhuma camada é uma imagem à parte: cada traço leva o número da
sua (`s.l`; sem ele, a 1), então uma página com camadas ocupa a mesma memória.
    p.layers = { { id = 1 }, { id = 2, hidden = true } }  de baixo para cima
    p.layer  = o número da camada de agora
Sem p.layers, a página é uma camada só, como sempre foi.
]]
local Layers = { MAX = 5 }

local ONE = { { id = 1 } }
function Layers.list(p) return p.layers or ONE end
function Layers.count(p) return #Layers.list(p) end

local function find(p, id)
    for i, l in ipairs(Layers.list(p)) do if l.id == id then return i, l end end
end

--- A camada de agora (o número dela) e a posição (1: a de baixo).
function Layers.at(p) return p.layer or 1, (find(p, p.layer or 1)) or 1 end

--- O traço é da camada de agora? (só ela é apagada)
function Layers.current(p, s)
    if not p.layers then return true end
    return (s.l or 1) == p.layer and not select(2, find(p, p.layer)).hidden
end

local function start(p)
    if not p.layers then p.layers, p.layer = { { id = 1 } }, 1 end
end

--- Uma camada nova, em cima da de agora. false: já são cinco.
function Layers.add(p)
    start(p)
    if #p.layers >= Layers.MAX then return false end
    local id, used = 1, {}
    for _, l in ipairs(p.layers) do used[l.id] = true end
    for _, s in ipairs(p.strokes) do used[s.l or 1] = true end
    while used[id] do id = id + 1 end
    local _, i = Layers.at(p)
    table.insert(p.layers, i + 1, { id = id })
    p.layer = id
    return true
end

function Layers.select(p, id) if p.layers and find(p, id) then p.layer = id end end

function Layers.toggle(p, id)
    start(p)
    local _, l = find(p, id)
    if l then l.hidden = not l.hidden or nil end
end

--- Mostra a camada de agora, se estava oculta (vai receber um traço).
function Layers.show(p)
    local _, l = find(p, p.layer or 1)
    if l and l.hidden then l.hidden = nil; return true end
    return false
end

--- Sobe (1) ou desce (-1) a camada de agora.
function Layers.move(p, dir)
    if not p.layers then return false end
    local _, i = Layers.at(p)
    local j = i + dir
    if not p.layers[j] then return false end
    p.layers[i], p.layers[j] = p.layers[j], p.layers[i]
    return true
end

-- o estado inteiro, para o desfazer (só listas curtas: os traços não são copiados)
local function state(p)
    local st = { strokes = {}, of = {}, layers = {}, layer = p.layer }
    for i, s in ipairs(p.strokes) do st.strokes[i], st.of[i] = s, s.l or 1 end
    for i, l in ipairs(Layers.list(p)) do st.layers[i] = { id = l.id, hidden = l.hidden } end
    return st
end

--- Troca o estado de agora por `st`; devolve o que havia.
function Layers.swap(p, st)
    local now = state(p)
    p.strokes, p.layers, p.layer = st.strokes, st.layers, st.layer
    for i, s in ipairs(p.strokes) do s.l = st.of[i] ~= 1 and st.of[i] or nil end
    return now
end

--- Junta a camada de agora com a de baixo. Devolve o passo do desfazer, ou nil.
function Layers.mergeDown(p)
    local id, i = Layers.at(p)
    local below = p.layers and p.layers[i - 1]
    if not below then return nil end
    local before = state(p)
    -- a tinta de cima continua em cima: vai para o fim da lista
    local rest, moved = {}, {}
    for _, s in ipairs(p.strokes) do
        if (s.l or 1) == id then moved[#moved + 1] = s; s.l = below.id ~= 1 and below.id or nil
        else rest[#rest + 1] = s end
    end
    for _, s in ipairs(moved) do rest[#rest + 1] = s end
    p.strokes = rest
    table.remove(p.layers, i)
    p.layer = below.id
    return { state = before }
end

--- Apaga a camada de agora e o que há nela.
function Layers.remove(p)
    local id, i = Layers.at(p)
    if Layers.count(p) < 2 then return nil end
    local before, rest = state(p), {}
    for _, s in ipairs(p.strokes) do if (s.l or 1) ~= id then rest[#rest + 1] = s end end
    p.strokes = rest
    table.remove(p.layers, i)
    p.layer = (p.layers[i - 1] or p.layers[1]).id
    return { state = before }
end

--- Os traços de cada camada à vista, de baixo para cima.
function Layers.stacks(p)
    if not p.layers then return { p.strokes } end
    local by, out = {}, {}
    for _, l in ipairs(p.layers) do
        if not l.hidden then by[l.id] = {}; out[#out + 1] = by[l.id] end
    end
    for _, s in ipairs(p.strokes) do
        local t = by[s.l or 1]
        if t then t[#t + 1] = s end
    end
    return out
end

--- Todos os traços à vista, numa lista só.
function Layers.visible(p)
    if not p.layers then return p.strokes end
    local out = {}
    for _, list in ipairs(Layers.stacks(p)) do for _, s in ipairs(list) do out[#out + 1] = s end end
    return out
end

--- Há camada à vista em cima da de agora? (o traço vai para baixo dela no fim)
function Layers.covered(p)
    if not p.layers then return false end
    local _, i = Layers.at(p)
    for k = i + 1, #p.layers do if not p.layers[k].hidden then return true end end
    return false
end

--- As linhas do arquivo.
function Layers.lines(p)
    local out = {}
    for _, l in ipairs(p.layers or {}) do
        out[#out + 1] = "camada " .. l.id .. (l.hidden and " oculta" or "") .. (l.id == p.layer and " atual" or "")
    end
    return out
end

function Layers.read(p, line)
    local id, rest = line:match("^camada (%d+)(.*)$")
    id = tonumber(id)
    if not id or id < 1 then return end
    p.layers = p.layers or {}
    if #p.layers >= Layers.MAX or find(p, id) then return end
    p.layers[#p.layers + 1] = { id = id, hidden = rest:find("oculta", 1, true) and true or nil }
    if rest:find("atual", 1, true) then p.layer = id end
end

--- Depois de ler: um traço de uma camada que não existe vai para a de baixo.
function Layers.check(p)
    if p.layers and not find(p, p.layer) then p.layer = p.layers[#p.layers].id end
    local base = Layers.list(p)[1].id
    for _, s in ipairs(p.strokes) do
        if not find(p, s.l or 1) then s.l = base ~= 1 and base or nil end
    end
end

function Layers.copy(from, to)
    if not from.layers then return end
    to.layers, to.layer = {}, from.layer
    for i, l in ipairs(from.layers) do to.layers[i] = { id = l.id, hidden = l.hidden } end
end

return Layers
