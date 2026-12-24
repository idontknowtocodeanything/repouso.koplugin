--[[--
7.20: o Pomodoro do relógio de mesa (repouso_stand.lua): 25 minutos de foco, 5
de pausa e, depois de quatro focos, uma pausa de 15. Mostra os minutos que
faltam em número grande e uma barra. Sem som no Kindle, o fim de cada etapa
pisca a tela. A pausa começa sozinha; o foco seguinte espera um toque.
Anda no mesmo minuto do relógio e vive só na memória: sair do relógio encerra.
7.24: só a conta dos focos de hoje, no todo e por tarefa, fica guardada.
7.26: "Parar o tempo" e "Continuar" (repouso_steptimer.lua). Parado, sair do
relógio não encerra: na volta, ele está como ficou, por até HOLD_MAX segundos.
]]
local CenterContainer = require("ui/widget/container/centercontainer")
local Timer = require("repouso_steptimer")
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
local Focus = { FOCUS = 25, PAUSE = 5, LONG = 15, ROUNDS = 4, BLINKS = 4, BLINK_SECS = 0.8, PICK = 5, READ = 30,
    HOLD_MAX = 3 * 3600 }

local function T(s) return require("repouso_i18n").T(s) end

-- etapa: "focus", "pause", "long" ou "wait" (o próximo foco espera um toque)
local function begin(scr, step, minutes, from)
    scr.focus.step = step
    Timer.start(scr.focus, minutes, from)
end

-- ------------------------------------------------------- os focos de hoje
-- { day, total, by = { [tarefa] = n } }; de outro dia: some
local KEY = "focus_today"
local function dayOf(t) return os.date("%Y-%m-%d", t) end
local function keyOf(x)
    local id = type(x.task) == "table" and x.task.id
    return id and "id:" .. tostring(id) or "t:" .. tostring(x.title)
end
local function soft(scr, v)
    local plugin = scr.plugin
    if plugin.setSoft then plugin:setSoft(KEY, v) else plugin:setSetting(KEY, v) end
end

local function today(scr)
    local d = scr.plugin:getSetting(KEY)
    if type(d) ~= "table" then return nil end
    if d.day == dayOf(os.time()) and type(d.by) == "table" and tonumber(d.total) then return d end
    soft(scr, nil)
end

--- Um foco inteiro acabou em `at`, nesta tarefa ou só no tempo (nil).
local function count(scr, x, at)
    if dayOf(at) ~= dayOf(os.time()) then return end -- acabou ontem, com o Kindle dormindo
    local d = today(scr) or { day = dayOf(at), total = 0, by = {} }
    d.total = d.total + 1
    if x then d.by[keyOf(x)] = (tonumber(d.by[keyOf(x)]) or 0) + 1 end
    soft(scr, d)
end

local function focuses(n) return n == 1 and T("1 foco hoje") or string.format(T("%d focos hoje"), n) end

--- "3 focos hoje", "5 focos hoje · 2 nesta tarefa" ou, com `named` (o nome não
--- está na tela), "2 focos hoje · Revisar o capítulo". nil: nenhum.
local function countText(scr, x, named)
    local d = today(scr)
    if not d or d.total < 1 then return nil end
    local n = x and tonumber(d.by[keyOf(x)])
    if not n then return focuses(d.total) end
    if named then return focuses(n) .. " · " .. x.title end
    if n == d.total then return focuses(n) end
    return focuses(d.total) .. " · " .. string.format(T("%d nesta tarefa"), n)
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

--- O toque no tomate: escolher a tarefa e começar; correndo, a pergunta de encerrar.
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
    scr.focus.on = scr.focus.task -- a conta é dela, mesmo se ficar pronta no meio
    begin(scr, "focus", Focus.FOCUS, os.time())
end

function Focus.stop(scr)
    scr.focus = nil
    Focus.unblink(scr)
end

--- Uma etapa está na tela, correndo ou parada?
function Focus.running(scr) return scr.focus ~= nil and scr.focus.step ~= "wait" end

--- 7.26: o tempo dela está parado?
function Focus.held(scr) return Focus.running(scr) and scr.focus.held ~= nil end

--- Para o tempo ou, parado, continua.
function Focus.toggle(scr)
    if not Focus.running(scr) then return end
    if scr.focus.held then Timer.resume(scr.focus, os.time()) else Timer.hold(scr.focus, os.time()) end
end

--- O relógio fechou: correndo, o Pomodoro acaba; parado, espera a volta.
function Focus.leave(scr)
    -- (a tela do KOReader de onde ele saiu não fica presa na memória)
    Focus.kept = Focus.held(scr) and { focus = scr.focus, from = setmetatable({ plugin = scr.plugin }, { __mode = "v" }) } or nil
    Focus.stop(scr)
end

--- O relógio abriu: o que ficou parado volta, se ainda vale.
function Focus.back(scr)
    local k = Focus.kept
    Focus.kept = nil
    if not k then return end
    scr.focus = k.focus
    if k.from.plugin ~= scr.plugin then scr.focus.last = nil end -- "Feita ✓" era da outra tela do KOReader
    Focus.advance(scr)
end

--- Minutos que faltam, de 1 ao total da etapa.
function Focus.left(scr) return Timer.left(scr.focus, os.time()) end

--- Passa de etapa se a hora chegou (também depois de o Kindle dormir). true:
--- mudou.
function Focus.advance(scr)
    local changed, now, f0 = false, os.time(), scr.focus
    if Focus.held(scr) then -- esquecido parado: acaba sem piscar, e a hora volta
        if Timer.heldFor(f0, now) >= Focus.HOLD_MAX then Focus.stop(scr) end
        return false
    end
    -- o relógio do Kindle foi atrasado: a etapa recomeça, em vez de durar horas
    if Focus.running(scr) and f0.stop - now > f0.minutes * 60 + 60 then begin(scr, f0.step, f0.minutes, now) end
    while Focus.running(scr) and now >= scr.focus.stop do
        local f = scr.focus
        changed = true
        if f.step == "focus" then
            local ok, fn = pcall(function()
                return f.shown and require("repouso_panels").doneAction(scr.plugin, f.shown.task)
            end)
            local okc, err = pcall(count, scr, f.on, f.stop)
            if not okc then require("logger").warn("Repouso: relógio de mesa, focos:", err) end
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
    local n = countText(scr)
    local rows = { { { text = T("Pomodoro") .. " · " .. Focus.FOCUS .. " min" .. (n and " · " .. n or ""), label = true } } }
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
        return { { { text = T("Encerrar o Pomodoro") .. "?", label = true } }, {
            { text = T("Encerrar"), close = true, fn = function() Focus.stop(scr) end },
            { text = T("Cancelar"), close = true },
        } }
    end
    if scr.menu.focus == "pick" then return pickRows(scr) end
    local f = scr.focus or { round = 1 }
    local rows = { { { text = T("A pausa terminou"), label = true } }, { { text = roundText(f), label = true } }, {
        { text = T("Começar"), close = true, fn = function() Focus.start(scr) end },
        { text = T("Encerrar"), close = true, fn = function() Focus.stop(scr) end },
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
    -- um botão de 54 pontos ou mais; o toque não pisca a tela
    local function button(t, fn)
        local bh, b = math.max(54, math.floor(p.short * 0.09)), Size.border.button or 2
        local tw = text(T(t), 0.036, p.bold, p.c.text)
        local bw = tw:getSize().w + 2 * gap
        return require("repouso_standday").tappable(p, { fn = fn, mode = "ui" }, bw, FrameContainer:new{
            bordersize = b, margin = 0, padding = 0, color = p.c.text, background = p.c.bg,
            radius = Size.radius.window,
            CenterContainer:new{ dimen = Geom:new{ w = bw - 2 * b, h = bh - 2 * b }, tw } }), bw, bh
    end
    local head = text(title(f), 0.06, p.bold, p.c.text)
    local now, held = os.date("%H:%M"), f.held ~= nil
    -- 7.26: a hora, até quando vai e, ao lado, o botão que para o tempo e continua
    local hold, _, foot_h = button(held and "Continuar" or "Parar o tempo", function() Focus.toggle(scr) end)
    local foot = HorizontalGroup:new{ align = "center",
        text(now .. " · " .. (held and T("tempo parado") or string.format(T("até %s"), os.date("%H:%M", f.stop))), 0.045,
            held and p.bold or p.reg, p.c.text),
        HorizontalSpan:new{ width = gap }, hold }
    local bar_w, bar_h = math.floor(w * 0.8), math.max(6, math.floor(p.short * 0.014))
    local done = math.floor(bar_w * (f.minutes - left) / f.minutes)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then
        bar[1] = LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = p.c.text }
    end
    bar[#bar + 1] = LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = p.c.line }
    local h = head:getSize().h + bar_h + foot_h + 2 * gap
    local g = VerticalGroup:new{ align = "center", head, VerticalSpan:new{ width = gap }, bar,
        VerticalSpan:new{ width = gap }, foot }
    local l = f.step ~= "focus" and last(scr)
    if f.step == "focus" then f.shown = task end
    if l then
        local ready, bw, bh = button("Feita ✓", function() finishLast(scr, l) end)
        local name = TextWidget:new{ text = l.title, face = Font:getFace(p.bold, math.floor(p.short * 0.045)),
            fgcolor = p.c.text, max_width = w - bw - gap }
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = HorizontalGroup:new{ align = "center", name, HorizontalSpan:new{ width = gap },
            ready }
        h, task = h + gap + bh, { title = l.title .. "?" }
    elseif task then
        local name = text(task.title, 0.045, p.bold, p.c.text)
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = require("repouso_standday").tappable(p, { task = task.task }, name:getSize().w, name,
            math.floor(gap / 2))
        h = h + gap + name:getSize().h
    end
    -- 7.24: na pausa, os focos de hoje
    local n = f.step ~= "focus" and countText(scr, f.on, not (l or task))
    if n then
        local line = text(n, 0.04, p.reg, p.c.text)
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = line
        h = h + gap + line:getSize().h
    end
    return g, h, table.concat({ f.step, f.round, left, tostring(held), now, task and task.title or "", n or "" }, "|")
end

return Focus
