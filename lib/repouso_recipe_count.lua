--[[--
7.26: Receitas: contar o tempo de um passo. Um por vez, com a conta de
repouso_steptimer.lua. A tela se atualiza uma vez por minuto, só na linha do tempo; no
fim ela pisca e mostra o aviso até um toque (o Kindle não tem som). Enquanto conta, a
tela fica acesa. Bloqueado, o Kindle não avisa: a tela de descanso diz a hora em que
acaba e, ao acordar, o aviso aparece.
`scr` é a folha ou Cozinhar: scr.timer = { minutes, due, stop, held, step }; scr.over: o
tempo que acabou.
]]
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local Text = require("repouso_recipe_text")
local Timer = require("repouso_steptimer")
local UIManager = require("ui/uimanager")
local T = require("repouso_i18n").T

-- MAX: minutos; mais que isto não é para esperar com a tela acesa. GUARD: segundos em
-- que um toque que já vinha não some com o aviso
local Count = { MAX = 180, BLINKS = 4, BLINK_SECS = 0.8, GUARD = 1 }

function Count.running(scr) return scr.timer ~= nil and scr.timer.held == nil end

--- O tempo que este passo pede, se não há outro contando.
function Count.offer(scr, step) return not scr.timer and Text.minutes(step.text, Count.MAX) or nil end

function Count.start(scr, minutes, step)
    local t = { step = step }
    Timer.start(t, minutes, os.time())
    t.stop = t.due -- aqui vale o minuto inteiro, não o do relógio
    scr.timer = t
    scr:beat()
end

--- Para ou continua.
function Count.toggle(scr)
    local t, now = scr.timer, os.time()
    if t.held then Timer.resume(t, now); t.stop = t.due else Timer.hold(t, now) end
    scr:beat()
end

function Count.left(t) return Text.time(Timer.left(t, os.time())) end

--- "Faltam 28 min · até 19:35"
function Count.text(t)
    local left = Count.left(t)
    if t.held then return string.format(T("Tempo parado · %s"), left) end
    return string.format(T(left == "1 min" and "Falta %s · até %s" or "Faltam %s · até %s"), left, os.date("%H:%M", t.due))
end

--- Na tela de descanso.
function Count.locked(scr)
    local t = scr.timer or scr.over
    if not t then return nil end
    if t.held then return Count.text(t) end
    local at = os.date("%H:%M", t.due)
    if scr.over or os.time() >= t.due then return string.format(T("O tempo acabou às %s."), at) end
    return string.format(T("O tempo acaba às %s. Bloqueado, o Kindle não avisa."), at)
end

--- Uma vez por minuto. Devolve em quantos segundos olhar de novo.
function Count.tick(scr)
    local t = scr.timer
    if not t or t.held then return 60 end
    local now = os.time()
    -- a hora do Kindle foi atrasada: recomeça, em vez de durar horas
    if t.due - now > t.minutes * 60 + 60 then Timer.start(t, t.minutes, now); t.stop = t.due end
    if now >= t.due then
        Count.finish(scr)
        return 60
    end
    local left = Count.left(t)
    if t.shown and t.shown ~= left then scr:refresh(scr:clockArea()) end
    t.shown = left
    local wait = (t.due - now) % 60
    return wait == 0 and 60 or wait
end

function Count.finish(scr)
    scr.over, scr.timer = scr.timer, nil
    scr.over_at, scr.touched = require("repouso_popup").now(), os.time()
    if scr.above then UIManager:close(scr.above); scr.above = nil end -- "Texto todo" taparia o aviso
    scr:layout()
    Count.unblink(scr)
    local n = 0
    scr._blink = function()
        if scr.closed or not scr.over then return end
        n = n + 1
        scr.invert = n <= Count.BLINKS and n % 2 == 1 or nil
        if n <= Count.BLINKS then UIManager:scheduleIn(Count.BLINK_SECS, scr._blink) else scr._blink = nil end
        Safe.background("receita", scr.refresh, scr, nil, "full")
    end
    scr._blink()
end

function Count.unblink(scr)
    if scr._blink then UIManager:unschedule(scr._blink) end
    scr._blink, scr.invert = nil, nil
end

--- Um toque no aviso: volta ao passo.
function Count.dismiss(scr)
    local since = require("repouso_popup").now() - scr.over_at
    if since >= 0 and since < Count.GUARD then return end
    Count.unblink(scr)
    scr.over = nil
    scr:refresh(nil, "full")
end

--- O aviso do fim, na tela inteira.
function Count.draw(scr, bb, x, y)
    local c, m, o = scr.c, scr.m, scr.over
    local w = scr.W - 2 * m
    bb:paintRect(x, y, scr.W, scr.H, c.bg)
    local step = scr.steps[o.step]
    local small, big = scr.f_lock[2], scr.sizes[1]
    local lh = select(2, scr:tall("Ág", small, w))
    local list = {
        { T("O tempo acabou"), big, c.text, scr:tall(T("O tempo acabou"), big, w) },
        { Text.time(o.minutes) .. " · " .. string.format(T("passo %d"), o.step) .. " · " .. os.date("%H:%M", o.due), small,
            c.secondary, lh },
        { Text.cut(step and step.text or "", Text.PIECE), small, c.text, 4 * lh },
        { T("Toque para continuar"), scr.f_btn, c.text, lh },
    }
    local gap, h = Style.px(20), 0
    for _, l in ipairs(list) do h = h + l[4] + gap end
    local ty = y + math.max(m, math.floor((scr.H - h) / 2))
    for _, l in ipairs(list) do
        local b = scr:box(l[1], l[2], w, l[3], l[4])
        b:paintTo(bb, x + m, ty)
        ty = ty + b:getSize().h + gap
        b:free()
    end
end

return Count
