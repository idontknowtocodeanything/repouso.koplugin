--[[--
7.9: o dedo na folha, sem esperar os gestos do KOReader.

O detector de gestos do KOReader só manda um "pan" depois que o dedo andou
PAN_THRESHOLD (35 px na densidade de referência, uns 5,6 mm): uma letra
pequena chegava como "touch" e depois "tap", e virava uma reta do primeiro
ponto ao último. Aqui, enquanto o caderno está aberto, cada quadro do toque
(GestureDetector:feedEvent, chamado uma vez por SYN_REPORT com os slots) passa
antes por nós: o contato que cai na folha é tirado do quadro e desenhado
ponto a ponto; o resto (a barra, os painéis, um segundo dedo) segue para os
gestos como sempre. Ao fechar, tudo volta como estava.

A ideia é a do Ink Away (ink/view/input.lua, "Raw finger tracking", MIT,
Emir Devlet Ertörer): https://github.com/EmirErtorer/ink-away.koplugin
Nenhum código foi copiado.

`owner` (a tela do caderno) responde:
    owner:rawCanOwn(x, y)  -> o contato em (x, y) é da folha?
    owner:rawDown(x, y), owner:rawMove(x, y), owner:rawUp(cancel)
    owner:rawUndo()        -> dois dedos tocaram
    owner:rawPinchStart(ax, ay, bx, by), owner:rawPinch(...), owner:rawPinchEnd()
    owner:view(x, y)       -> (opcional) o ponto da tela na imagem girada; os de cima já vêm assim
    owner:rawFlush()       -> fim do quadro (uma atualização da tela por quadro)
]]
local Raw = {}

--- 7.9.3: cada toque na folha é acompanhado à parte, com um papel:
---   "wait"  ainda não se sabe (não andou): pode ser o dedo, a palma ou um
---           dos dois dedos de um gesto;
---   "pen"   o dedo que escreve (um só);
---   "palm"  a mão apoiada: não desenha, não aperta nada, até sair;
---   "pinch" os dois dedos que movem e dão zoom;
---   "gone"  já saiu (o Kindle Basic 3 não avisa quando só um dedo sai).
--- Quem anda primeiro escreve. A mão fica embaixo do dedo: entre um toque em
--- cima e um embaixo, o de cima vale mais.
Raw.START_SLOP = 4       -- andou mais que isto: é traço
Raw.PAIR_MS = 250        -- dois toques neste intervalo: podem ser dois dedos
Raw.TAP_MS = 500         -- um ponto (ou o desfazer de dois dedos) é mais curto que isto
Raw.GONE_MS = 60         -- sem notícia do toque por este tempo, com outros chegando: saiu
Raw.ABOVE = 60           -- px: "em cima" da mão
Raw.PALM_SPAN = 120      -- um risco menor que isto, feito pela mão antes de o dedo chegar, some

local function timevMs(tv)
    if type(tv) == "table" and tv.sec then return tv.sec * 1000 + math.floor((tv.usec or 0) / 1000) end
    if type(tv) == "number" then return tv / 1000 end
    return nil
end

--- O ponto na tela, com a rotação (o detector só vira as coordenadas depois).
function Raw.screenXY(tev, Screen)
    local x, y = tev.x, tev.y
    local ok, rot = pcall(function() return Screen:getTouchRotation() end)
    if not ok or not rot then return x, y end
    local w, h = Screen:getWidth(), Screen:getHeight()
    if rot == Screen.DEVICE_ROTATED_CLOCKWISE then return w - y, x
    elseif rot == Screen.DEVICE_ROTATED_UPSIDE_DOWN then return w - x, h - y
    elseif rot == Screen.DEVICE_ROTATED_COUNTER_CLOCKWISE then return y, h - x end
    return x, y
end

local function span(c) return math.max(c.x1 - c.x0, c.y1 - c.y0) end

-- a mão apoiada na barra das páginas enquanto o dedo escreve: o toque sai dos
-- gestos sem apertar nada (nem quando ela levantar)
local function dropOut(r, now)
    for slot in pairs(r.out) do
        local c = r.gd:getContact(slot)
        if c and r.gd.dropContact then
            pcall(r.gd.dropContact, r.gd, c)
            local x, y = r.out_at[slot][1], r.out_at[slot][2]
            r.c[slot] = {
                slot = slot,
                id = r.out_at[slot][3],
                x = x,
                y = y,
                sx = x,
                sy = y,
                x0 = x,
                y0 = y,
                x1 = x,
                y1 = y,
                t0 = now,
                seen = now,
                role = "palm",
            }
            r.out[slot] = nil
            r.palms = r.palms + 1
        end
    end
end

-- o toque vira o dedo que escreve; os outros que esperavam são a mão
local function becomePen(r, owner, c)
    for _, o in pairs(r.c) do
        if o ~= c and o.role == "wait" then
            o.role, o.buf = "palm", nil
            r.palms = r.palms + 1
        end
    end
    r.pair, r.pen, c.role = nil, c, "pen"
    owner:rawDown(c.sx, c.sy)
    for k = 1, #(c.buf or {}) - 1, 2 do owner:rawMove(c.buf[k], c.buf[k + 1]) end
    c.buf = nil
end

local function toPalm(r, owner, c)
    if c == r.pen then r.pen = nil; owner:rawUp(true) end
    c.role, c.buf = "palm", nil
    r.palms = r.palms + 1
end

-- o toque saiu
local function lift(r, owner, c, now)
    local role = c.role
    c.role, c.was = "gone", role
    if role == "pen" then
        r.pen = nil
        -- a mão descansou, tremeu um pouco e saiu: não era um traço
        owner:rawUp(c.slow and span(c) < 5 * r.slop)
    elseif role == "pinch" then
        if r.pinch then
            for _, o in ipairs(r.pinch) do if o.role == "pinch" then o.role = "palm" end end
            r.pinch = nil
            owner:rawPinchEnd()
        end
    elseif role == "wait" then
        local pr = r.pair
        if pr and span(c) > r.slop then -- andou pouco e saiu: um traço curto, com a mão pousando junto
            becomePen(r, owner, c)
            c.role, r.pen = "gone", nil
            owner:rawUp(false)
        elseif pr and (pr[1] == c or pr[2] == c) then
            if pr.up then -- os dois saíram sem andar: desfazer
                r.pair = nil
                if now - pr.t0 <= Raw.TAP_MS + Raw.GONE_MS then owner:rawUndo() end
            else pr.up = true end
        elseif c.seen - c.t0 <= Raw.TAP_MS and not r.pen then -- um toque curto: um ponto
            owner:rawDown(c.sx, c.sy)
            owner:rawUp(false)
        end
    end
end

-- um toque novo na folha: que papel tem?
local function newContact(r, owner, slot, id, x, y, now, own)
    local c = { slot = slot, id = id, x = x, y = y, sx = x, sy = y, x0 = x, y0 = y, x1 = x, y1 = y,
        t0 = now, seen = now, role = "wait", buf = {} }
    local pen, before = r.pen, r.c[slot]
    if r.pinch then c.role = "palm"
    elseif before and before.was == "palm" and now - before.seen < 1500
        and math.max(math.abs(before.x - x), math.abs(before.y - y)) < 40 then
        c.role = "palm" -- a mesma mão, que o Kindle deixou de contar por um instante
    elseif pen then
        -- o traço de antes era a mão se acomodando, e este é o dedo, mais em cima?
        if own and span(pen) < Raw.PALM_SPAN and pen.sy - y >= Raw.ABOVE then toPalm(r, owner, pen)
        else c.role = "palm" end
    end
    if c.role == "wait" then
        for _, o in pairs(r.c) do
            if o.role == "palm" and o.y - y < Raw.ABOVE and math.abs(o.x - x) < 150 then
                c.role = "palm" -- outra parte da mesma mão
            elseif o.role == "wait" then
                if now - o.t0 <= Raw.PAIR_MS and not r.pair then r.pair = { o, c, t0 = o.t0 }
                elseif o.y - y >= Raw.ABOVE then toPalm(r, owner, o) end
            end
        end
    end
    if c.role == "palm" then c.buf = nil; r.palms = r.palms + 1 end
    r.c[slot] = c
end

local function pinchPoints(r)
    local a, b = r.pinch[1], r.pinch[2]
    return a.x, a.y, b.x, b.y
end

local function move(r, owner, c, x, y, now)
    c.seen = now
    if x == c.x and y == c.y then return end
    c.x, c.y = x, y
    if x < c.x0 then c.x0 = x elseif x > c.x1 then c.x1 = x end
    if y < c.y0 then c.y0 = y elseif y > c.y1 then c.y1 = y end
    if c.role == "pen" then return owner:rawMove(x, y) end
    if c.role == "pinch" then
        r.pinch.moved = true
        return
    end
    if
        c.role == "palm"
        and r.pen
        and r.pen.y - y >= Raw.ABOVE
        and span(r.pen) < 5 * r.slop
        and span(c) > 3 * r.slop
    then
        toPalm(r, owner, r.pen) -- trocados: quem anda, mais em cima, é o dedo
        return becomePen(r, owner, c)
    end
    if c.role ~= "wait" then return end
    c.buf[#c.buf + 1], c.buf[#c.buf + 2] = x, y
    local gone = span(c)
    local pr = r.pair
    if pr and not pr.up then
        local o = pr[1] == c and pr[2] or pr[1]
        local thr = 3 * r.slop
        if gone > thr and span(o) > thr then -- os dois andam: mover e zoom
            r.pair, r.pinch = nil, { pr[1], pr[2] }
            pr[1].role, pr[2].role, pr[1].buf, pr[2].buf = "pinch", "pinch", nil, nil
            owner:rawPinchStart(pinchPoints(r))
        elseif gone > 10 * r.slop or (gone > thr and span(o) <= r.slop) then
            becomePen(r, owner, c) -- só um anda: o outro é a mão
        end
        return
    end
    local thr = r.slop
    if now - c.t0 > 400 and not c.slow then c.slow = true end
    if c.slow then thr = 3 * r.slop end
    for _, o in pairs(r.c) do
        if o ~= c and o.role == "wait" and c.y - o.y >= Raw.ABOVE then thr = 5 * r.slop end
    end
    if gone > thr then becomePen(r, owner, c) end
end

--- Um quadro: devolve a lista que segue para os gestos (ou nil: a mesma).
function Raw.frame(r, owner, gd, tevs, Screen)
    local strip, now
    for i = 1, #tevs do now = timevMs(tevs[i].timev) or now end
    now = now or (r.now or 0) + 10
    r.now = now
    local n = 0
    for i = 1, #tevs do
        local tev = tevs[i]
        local slot, id = tev.slot or 0, tev.id
        local c = r.c[slot]
        if id == nil or id < 0 then
            if c then
                if c.role ~= "gone" then lift(r, owner, c, now) end
                r.c[slot] = nil
                strip = strip or {}; strip[i] = true
            end
            r.out[slot] = nil
        elseif tev.x and tev.y then
            n = n + 1
            local x, y = Raw.screenXY(tev, Screen)
            if owner.view then x, y = owner:view(x, y) end -- 7.20: em paisagem, "em cima" é o da imagem
            if c and c.role ~= "gone" then
                -- o mesmo número, mas outro toque: trocou de id, ou pulou longe demais
                local d, dt = math.max(math.abs(x - c.x), math.abs(y - c.y)), now - c.seen
                local jumped = d > 80 and d > 6 * math.max(1, dt)
                local back = r.snow and dt >= Raw.GONE_MS and d > 2 * r.slop and r.crowd
                if id ~= c.id or jumped or back then lift(r, owner, c, now); c.role = "gone" end
            end
            if c and c.role ~= "gone" then
                move(r, owner, c, x, y, now)
                strip = strip or {}; strip[i] = true
            elseif not r.out[slot] and not gd:getContact(slot) then
                local own = owner:rawCanOwn(x, y)
                if own or r.pen or r.pinch then
                    newContact(r, owner, slot, id, x, y, now, own)
                    strip = strip or {}; strip[i] = true
                else -- a barra, as páginas, uma folha de opções: os gestos de sempre
                    r.c[slot] = nil
                    r.out[slot] = tev
                end
            end
            if r.out[slot] then r.out_seen[slot], r.out_at[slot] = now, { x, y, id } end
        end
    end
    -- o Kindle Basic 3 só avisa quando todos os dedos saem; com a mão apoiada,
    -- quem deixou de aparecer nos quadros já saiu
    local lifted
    if r.snow and n > 0 then
        for _, c in pairs(r.c) do
            if c.role ~= "gone" and now - c.seen >= Raw.GONE_MS then lift(r, owner, c, now) end
        end
        for slot, tev in pairs(r.out) do
            if now - (r.out_seen[slot] or now) >= Raw.GONE_MS then
                tev.id, tev.timev = -1, tevs[1].timev -- o botão tocado com a mão apoiada responde na hora
                lifted = lifted or {}; lifted[#lifted + 1] = tev
                r.out[slot] = nil
            end
        end
    end
    if r.pen and next(r.out) then
        dropOut(r, now)
        for i = 1, #tevs do -- o que a mão mandou neste quadro também não segue
            local c = r.c[tevs[i].slot or 0]
            if c and c.role == "palm" then strip = strip or {}; strip[i] = true end
        end
    end
    r.crowd = n > 1 or (n == 1 and r.crowd and next(r.c) ~= nil and next(r.c, next(r.c)) ~= nil)
    if n > r.most then r.most = n end
    if r.pinch and r.pinch.moved then r.pinch.moved = nil; owner:rawPinch(pinchPoints(r)) end
    owner:rawFlush()
    if not strip and not lifted then return nil end
    local kept = r.kept
    for k = #kept, 1, -1 do kept[k] = nil end
    for i = 1, #tevs do if not (strip and strip[i]) then kept[#kept + 1] = tevs[i] end end
    for _, tev in ipairs(lifted or {}) do kept[#kept + 1] = tev end
    return kept
end

--- Esquece os toques de agora (o caderno mudou por baixo deles).
function Raw.reset(r, owner, cancel)
    if not r then return end
    if r.pen then pcall(function() owner:rawUp(cancel) end) end
    if r.pinch then pcall(function() owner:rawPinchEnd() end) end
    r.c, r.out, r.out_seen, r.out_at, r.pen, r.pair, r.pinch, r.crowd = {}, {}, {}, {}, nil, nil, nil, nil
end

--- Liga no caderno aberto. Devolve o estado (para Raw.uninstall) ou nil se
--- este KOReader não tem o que precisa (aí ficam os gestos de antes).
function Raw.install(owner, Device, Screen)
    local gd = Device and Device.input and Device.input.gesture_detector
    if not (gd and type(gd.feedEvent) == "function" and type(gd.getContact) == "function") then return nil end
    local r = {
        gd = gd,
        own = rawget(gd, "feedEvent"),
        kept = {},
        c = {},
        out = {},
        out_seen = {},
        out_at = {},
        palms = 0,
        most = 0,
        snow = Device.input.snow_protocol and true or nil,
        slop = math.max(2, Screen and Screen.scaleBySize and Screen:scaleBySize(Raw.START_SLOP) or Raw.START_SLOP) }
    local orig = gd.feedEvent
    local wrapper
    wrapper = function(gd_self, tevs)
        if r.wrapper == wrapper and not r.off then
            local ok, kept = pcall(Raw.frame, r, owner, gd_self, tevs, Screen)
            if not ok then
                -- um erro aqui não pode travar o toque: desliga e volta aos gestos
                r.off = true
                pcall(function() owner:rawUp(false) end)
                pcall(function() owner:rawPinchEnd() end)
                pcall(function() require("logger").warn("Repouso: toque direto desligado:", kept) end)
            elseif kept then
                tevs = kept
            end
        end
        return orig(gd_self, tevs)
    end
    r.wrapper = wrapper
    gd.feedEvent = wrapper
    -- o KOReader solta todos os contatos de uma vez (sem o fim de cada um)
    if type(gd.dropContacts) == "function" then
        local orig_drop = gd.dropContacts
        local drop
        drop = function(gd_self, ...)
            if r.drop == drop then Raw.reset(r, owner, true) end
            return orig_drop(gd_self, ...)
        end
        r.drop, r.drop_own = drop, rawget(gd, "dropContacts")
        gd.dropContacts = drop
    end
    return r
end

function Raw.uninstall(r)
    if not r then return end
    local gd = r.gd
    if gd and rawget(gd, "feedEvent") == r.wrapper then gd.feedEvent = r.own end
    if gd and r.drop and rawget(gd, "dropContacts") == r.drop then gd.dropContacts = r.drop_own end
    r.wrapper, r.drop, r.off = nil, nil, true
end

return Raw
