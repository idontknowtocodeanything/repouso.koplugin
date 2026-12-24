--[[--
7.20: o Pomodoro do relógio de mesa (repouso_stand.lua): 25 minutos de foco, 5
de pausa e, depois de quatro focos, uma pausa de 15. Mostra os minutos que
faltam em número grande e uma barra. Sem som no Kindle, o fim de cada etapa
pisca a tela. A pausa começa sozinha; o foco seguinte espera um toque.
Anda no mesmo minuto do relógio e vive só na memória: sair do relógio encerra.
]]
local CenterContainer = require("ui/widget/container/centercontainer")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local LineWidget = require("ui/widget/linewidget")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")

-- 7.22: no fim do foco, a tarefa em que você estava, com "Feita ✓", na pausa
-- e no cartão do fim dela
-- 7.23: você escolhe a tarefa, ou só o tempo, antes de começar (como no
-- Mindwtr: docs.mindwtr.app/use/pomodoro-focus; só a ideia). Ela continua nos
-- focos seguintes até ficar pronta ou você trocar
local Focus = { FOCUS = 25, PAUSE = 5, LONG = 15, ROUNDS = 4, BLINKS = 4, BLINK_SECS = 0.8, PICK = 5, READ = 30 }

local function T(s) return require("repouso_i18n").T(s) end

-- etapa: "focus", "pause", "long" ou "wait" (o próximo foco espera um toque).
-- O fim cai num minuto cheio, para andar junto com o relógio
local function begin(scr, step, minutes, from)
    local f = scr.focus
    f.step, f.minutes = step, minutes
    f.stop = math.floor((from + minutes * 60 + 30) / 60) * 60
end

--- As tarefas de hoje, para escolher; nil: não deu para ler.
local function todayList(scr)
    local ok, list = pcall(function()
        return require("repouso_standday").pickTasks(scr, os.time(), Focus.READ)
    end)
    return ok and list or nil
end

--- A tarefa escolhida, como está agora. Pronta, adiada ou apagada: nenhuma.
local function chosen(scr)
    local f = scr.focus
    local list = f and f.task and todayList(scr)
    if not list then return f and f.task or nil end
    local id, found = f.task.task.id, nil
    for _, x in ipairs(list) do
        if id and x.task.id == id or not id and x.title == f.task.title then found = x; break end
    end
    f.task = found
    return found
end

--- O toque no tomate: escolher a tarefa e começar; correndo, a pergunta de parar.
function Focus.tap(scr)
    local f = scr.focus
    if f then
        scr.menu = { focus = Focus.running(scr) and "stop" or true }
    elseif #(todayList(scr) or {}) > 0 then
        scr.menu = { focus = "pick" }
    else
        Focus.start(scr)
    end
end

--- Começa (ou, se esperava, segue com) o próximo foco. `task`: { title, task };
--- false: só o tempo; nil: a mesma de antes.
function Focus.start(scr, task)
    scr.focus = scr.focus or { round = 1 }
    if task ~= nil then scr.focus.task = task or nil end
    scr.focus.shown, scr.focus.last = nil, nil
    begin(scr, "focus", Focus.FOCUS, os.time())
end

function Focus.stop(scr)
    scr.focus = nil
    Focus.unblink(scr)
end

--- Uma etapa está correndo?
function Focus.running(scr) return scr.focus ~= nil and scr.focus.step ~= "wait" end

--- Minutos que faltam, de 1 ao total da etapa.
function Focus.left(scr)
    local f = scr.focus
    return math.max(1, math.min(f.minutes, math.ceil((f.stop - os.time()) / 60)))
end

--- Passa de etapa se a hora chegou (também depois de o Kindle dormir). true:
--- mudou.
function Focus.advance(scr)
    local changed, now, f0 = false, os.time(), scr.focus
    -- o relógio do Kindle foi atrasado: a etapa recomeça, em vez de durar horas
    if Focus.running(scr) and f0.stop - now > f0.minutes * 60 + 60 then begin(scr, f0.step, f0.minutes, now) end
    while Focus.running(scr) and now >= scr.focus.stop do
        local f = scr.focus
        changed = true
        if f.step == "focus" then
            local ok, fn = pcall(function()
                return f.shown and require("repouso_panels").doneAction(scr.plugin, f.shown.task)
            end)
            f.last = ok and fn and { title = f.shown.title, fn = fn } or nil
            local long = f.round >= Focus.ROUNDS
            begin(scr, long and "long" or "pause", long and Focus.LONG or Focus.PAUSE, f.stop)
        else
            f.round = f.step == "long" and 1 or f.round + 1
            f.step = "wait"
            scr.menu = { focus = true }
        end
    end
    return changed
end

-- ------------------------------------------------------------ a tela pisca
function Focus.unblink(scr)
    if scr._blink then UIManager:unschedule(scr._blink) end
    scr._blink, scr._invert = nil, nil
end

--- Inverte as cores algumas vezes e volta ao normal.
function Focus.blink(scr)
    Focus.unblink(scr)
    local n = 0
    scr._blink = function()
        if scr.closed then return end
        n = n + 1
        scr._invert = n <= Focus.BLINKS and n % 2 == 1 or nil
        if n <= Focus.BLINKS then UIManager:scheduleIn(Focus.BLINK_SECS, scr._blink)
        else scr._blink = nil end
        require("repouso_safe").background("relógio de mesa", scr.changed, scr, "full")
    end
    scr._blink()
end

-- ---------------------------------------------------------------- o que se vê
local function roundText(f) return string.format(T("Foco %d de %d"), f.round, Focus.ROUNDS) end

local function title(f)
    if f.step == "focus" then return roundText(f) end
    return f.step == "long" and T("Pausa longa") or T("Pausa")
end

--- A tarefa do foco que acabou, se ainda dá para concluir daqui.
local function last(scr)
    local l = scr.focus and scr.focus.last
    return l and not l.done and l or nil
end

local function finishLast(scr, l)
    local f = scr.focus
    local task = f.task
    l.done, f.task = true, nil -- pronta: o foco seguinte não continua nela
    local function undo() l.done, f.task = nil, task end
    if l.fn(undo) == false then undo() end
end

--- Escolher a tarefa: um toque nela já começa. `from`: a primeira que aparece.
local function pickRows(scr)
    local list, from = todayList(scr) or {}, scr.menu.from or 1
    local rows = { { { text = T("Pomodoro") .. " · " .. Focus.FOCUS .. " min", label = true } } }
    for i = from, math.min(#list, from + Focus.PICK - 1) do
        local x = list[i]
        rows[#rows + 1] = { { text = x.title, close = true,
            fn = function() Focus.start(scr, x) end } }
    end
    if #list > Focus.PICK then
        local nxt = from + Focus.PICK
        rows[#rows + 1] = { { text = T("Outras tarefas ›"), page = { focus = "pick", from = nxt <= #list and nxt or 1 } } }
    end
    rows[#rows + 1] = {
        { text = T("Só o tempo"), close = true, fn = function() Focus.start(scr, false) end },
        { text = T("Cancelar"), close = not scr.focus, page = scr.focus and { focus = true } or nil },
    }
    return rows
end

--- O cartão do fim da pausa.
function Focus.cardRows(scr)
    if scr.menu.focus == "stop" then -- 7.20.1: a pergunta, para um toque errado não perder a contagem
        return { { { text = T("Parar o Pomodoro") .. "?", label = true } }, {
            { text = T("Parar"), close = true, fn = function() Focus.stop(scr) end },
            { text = T("Cancelar"), close = true },
        } }
    end
    if scr.menu.focus == "pick" then return pickRows(scr) end
    local f = scr.focus or { round = 1 }
    local rows = { { { text = T("A pausa terminou"), label = true } }, { { text = roundText(f), label = true } }, {
        { text = T("Começar"), close = true, fn = function() Focus.start(scr) end },
        { text = T("Parar"), close = true, fn = function() Focus.stop(scr) end },
    } }
    local l = last(scr)
    if #(todayList(scr) or {}) > 0 then
        table.insert(rows, #rows, { { text = f.task and T("Trocar a tarefa ›") or T("Escolher uma tarefa ›"),
            page = { focus = "pick" } } })
    end
    if l then
        table.insert(rows, 3, { { text = l.title, label = true, wide = 2 },
            { text = T("Feita ✓"), mode = "ui", fn = function() finishLast(scr, l) end } })
    end
    return rows
end

--- Embaixo do número: a etapa, a barra, as horas e (7.23) a tarefa
--- escolhida, que abre com um toque. `p` e a largura vêm do relógio. Devolve o widget, a altura e o que está escrito.
function Focus.strip(scr, p, w)
    local f, left, task = scr.focus, Focus.left(scr), chosen(scr)
    local gap = math.floor(p.short * 0.03)
    local function text(t, k, name, color)
        return TextWidget:new{ text = t, face = Font:getFace(name, math.floor(p.short * k)), fgcolor = color,
            max_width = w }
    end
    local head = text(title(f), 0.06, p.bold, p.c.text)
    local now, till = os.date("%H:%M"), os.date("%H:%M", f.stop)
    local foot = text(now .. " · " .. string.format(T("até %s"), till), 0.045, p.reg, p.c.text)
    local bar_w, bar_h = math.floor(w * 0.8), math.max(6, math.floor(p.short * 0.014))
    local done = math.floor(bar_w * (f.minutes - left) / f.minutes)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then
        bar[1] = LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = p.c.text }
    end
    bar[#bar + 1] = LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = p.c.line }
    local h = head:getSize().h + bar_h + foot:getSize().h + 2 * gap
    local g = VerticalGroup:new{ align = "center", head, VerticalSpan:new{ width = gap }, bar,
        VerticalSpan:new{ width = gap }, foot }
    local l = f.step ~= "focus" and last(scr)
    if f.step == "focus" then f.shown = task end
    if l then
        local bh, b, pad = 54, Size.border.thin, math.floor(p.short * 0.03)
        local tw = text(T("Feita ✓"), 0.036, p.reg, p.c.text)
        local bw = tw:getSize().w + 2 * pad
        local name = TextWidget:new{ text = l.title, face = Font:getFace(p.bold, math.floor(p.short * 0.045)),
            fgcolor = p.c.text, max_width = w - bw - pad }
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = HorizontalGroup:new{ align = "center", name, HorizontalSpan:new{ width = pad },
            require("repouso_standday").tappable(p, { fn = function() finishLast(scr, l) end }, bw, FrameContainer:new{
                bordersize = b, margin = 0, padding = 0, color = p.c.text, background = p.c.bg,
                radius = Size.radius.window,
                CenterContainer:new{ dimen = Geom:new{ w = bw - 2 * b, h = bh - 2 * b }, tw } }) }
        h, task = h + gap + bh, { title = l.title .. "?" }
    elseif task then
        local name = text(task.title, 0.045, p.bold, p.c.text)
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = require("repouso_standday").tappable(p, { task = task.task }, name:getSize().w, name,
            math.floor(gap / 2))
        h = h + gap + name:getSize().h
    end
    return g, h, table.concat({ f.step, f.round, left, now, task and task.title or "" }, "|")
end

return Focus
