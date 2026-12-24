--[[--
7.20: com o relógio de mesa deitado, o clima e o calendário abrem deitados
também, em duas colunas, desenhados na própria imagem do relógio (a rotação do
KOReader não muda). Clima: agora e as próximas horas | os próximos dias.
Calendário: o mês | os compromissos e as tarefas do dia tocado.
7.21: um compromisso ou uma tarefa: o texto corre em duas colunas, e a tarefa
pode ser concluída, adiada e ter os itens da lista marcados.
Só o que já está guardado: nada de rede. Sem toques, volta à hora sozinho.
]]
local CenterContainer = require("ui/widget/container/centercontainer")
local Day = require("repouso_standday")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local LeftContainer = require("ui/widget/container/leftcontainer")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TopContainer = require("ui/widget/container/topcontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")

local Page = { IDLE = 5, BUTTON = 54 } -- minutos sem toque até voltar à hora

local function T(s) return require("repouso_i18n").T(s) end

--- Abre a página do item tocado (`month`, `weather`, `event` ou `task`).
function Page.open(scr, item)
    local task, e = item.task, item.event
    if e and e.is_task and e.task then task, e = e.task, nil end
    scr.page = { kind = item.month and "month" or item.weather and "weather" or "item", offset = 0,
        at = scr.minutes, task = task, event = e }
end

--- Passou o tempo sem toque? Fecha. true: mudou.
function Page.expire(scr)
    if not scr.page or scr.minutes - scr.page.at < Page.IDLE then return false end
    scr.page = nil
    return true
end

-- tira do fim o que não cabe na altura
local function fit(g, max_h)
    while #g > 1 and g:getSize().h > max_h do
        local last = table.remove(g)
        if last.free then last:free() end
        g:resetLayout()
    end
    return g
end

local function moved(from, a, b)
    local g = VerticalGroup:new{ align = "left" }
    for i = a, b do g[#g + 1] = from[i] end
    return g
end

-- ------------------------------------------------------------------- clima
local function weather(scr, p, lw, rw, h)
    local Panels, Weather = require("repouso_panels"), require("repouso_weather")
    local data = Weather.load(scr.plugin:icsDir())
    local sub = { scr:get("weather_city") or nil }
    sub[#sub + 1] = data and require("repouso_popup").updatedText(data.fetched_at) or nil
    local title, where = T("Clima"), table.concat(sub, " · ")
    local left = Panels.weatherContent(scr.plugin, lw, p.c, data)
    if not data then return title, where, left end
    local all = Panels.weatherContent(scr.plugin, rw, p.c, data)
    local right = fit(moved(all, all.days_at, #all), h)
    if left.graph_at then -- 7.21: o gráfico das 24 horas embaixo delas, se couber
        local now = moved(left, 1, left.graph_at - 2) -- sem o traço de antes: ele já traz o dele
        now[#now + 1] = left[left.graph_at]
        if now:getSize().h <= h then return title, where, now, right end
    end
    if all.graph_at then -- ou embaixo dos dias
        local tall, gap = right:getSize().h, math.floor(p.short * 0.03)
        if tall + gap + all[all.graph_at]:getSize().h <= h then
            right:resetLayout()
            right[#right + 1] = VerticalSpan:new{ width = gap }
            right[#right + 1] = all[all.graph_at]
        end
    end
    -- à esquerda, sem o traço que vem antes do gráfico ou dos dias
    return title, where, fit(moved(left, 1, (left.graph_at or left.days_at) - 2), h), right
end

-- -------------------------------------------------------------- calendário
-- os compromissos e as tarefas do dia, uma linha cada; o que não cabe vira "+ 2"
local function dayList(scr, p, w, h, d0, events)
    local Panels = require("repouso_panels")
    local V, size = p.V, math.floor(p.short * 0.036)
    local function text(t, name, color, max_w)
        return TextWidget:new{ text = t, face = Font:getFace(name, size), fgcolor = color, max_width = max_w }
    end
    local g = VerticalGroup:new{ align = "left", text(V.formatLongDate(d0 + 43200), p.bold, p.c.text, w),
        VerticalSpan:new{ width = math.floor(p.short * 0.02) } }
    local rows = {}
    for _, e in ipairs(events) do
        local lead = (e.all_day or e.start < d0) and T("dia todo") or os.date("%H:%M", e.start)
        rows[#rows + 1] = { lead, e.summary, { event = e } }
    end
    local ok, tasks = pcall(Panels.dayTasks, scr.plugin, d0, events)
    for _, it in ipairs(ok and tasks or {}) do rows[#rows + 1] = { "›", it.title, { task = it } } end
    if #rows == 0 then
        g[#g + 1] = text(T("Nada marcado neste dia."), p.reg, p.c.muted, w)
        return g
    end
    local row_h = math.max(48, size * 2)
    local room = math.max(1, math.floor((h - g:getSize().h) / row_h))
    g:resetLayout() -- medido antes das linhas
    if #rows > room then room = math.max(1, room - 1) end
    for i = 1, math.min(room, #rows) do
        local r = rows[i]
        local lead = text(r[1], p.bold, p.c.text)
        local gap = math.floor(p.short * 0.02)
        local name = text((tostring(r[2] or ""):gsub("%s+", " ")), p.reg, p.c.text, w - lead:getSize().w - gap)
        g[#g + 1] = Day.tappable(p, r[3], w, LeftContainer:new{ dimen = Geom:new{ w = w, h = row_h },
            HorizontalGroup:new{ align = "center", lead, HorizontalSpan:new{ width = gap }, name } })
    end
    if #rows > room then g[#g + 1] = text(string.format("+ %d", #rows - room), p.reg, p.c.muted, w) end
    return g
end

local function month(scr, p, lw, rw, h)
    local Panels, page, now = require("repouso_panels"), scr.page, os.time()
    local md = Panels.monthData({}, now, page.offset)
    local last = os.time{ year = md.year, month = md.month + 1, day = 1, hour = 0 } - 1
    local ok, events = pcall(scr.plugin.eventsBetween, scr.plugin,
        os.time{ year = md.year, month = md.month, day = md.today or 1, hour = 0 }, last)
    events = ok and events or {}
    md = Panels.monthData(events, now, page.offset)
    md.selected = page.day or md.today or 1
    md.cell_h = math.floor(h * 0.93 / math.ceil((md.first_wday + md.days) / 7))
    local left, col = VerticalGroup:new{ align = "left" }, math.floor(lw / 7)
    local items = Panels.monthItems(lw, p.c, md)
    for i = 1, #items - 2 do -- a 1ª é a das letras; as duas últimas, o espaço e a explicação
        local it, before = items[i], (i - 2) * 7 - md.first_wday
        left[i] = i > 1 and Day.tappable(p, { fn = function(dx)
            local d = before + math.floor(math.max(0, dx) / col) + 1
            -- a agenda só guarda de hoje em diante
            if d >= (md.today or 1) and d <= md.days then page.day = d end
        end }, 7 * col, it) or it
    end
    local d0 = os.time{ year = md.year, month = md.month, day = md.selected, hour = 0 }
    local d1 = os.time{ year = md.year, month = md.month, day = md.selected + 1, hour = 0 }
    local list = {}
    for _, e in ipairs(events) do
        if e.start < d1 and math.max(e.finish or e.start, e.start + 1) > d0 then list[#list + 1] = e end
    end
    return md.title, "", fit(left, h), dayList(scr, p, rw, h, d0, list)
end

-- ------------------------------------------------- um compromisso, uma tarefa
-- um texto mais alto que a coluna vira dois (e assim por diante)
local function split(out, x, h)
    local text = type(x.text) == "string" and x.face and x.width and x:getSize().h > h and x.text
    local at = text and text:find("%s", math.floor(#text / 2))
    if not at then out[#out + 1] = x; return end
    for _, t in ipairs({ text:sub(1, at - 1), text:sub(at + 1) }) do
        split(out, TextBoxWidget:new{ text = t, face = x.face, width = x.width, fgcolor = x.fgcolor,
            bgcolor = x.bgcolor }, h)
    end
end

-- a pergunta no próprio relógio, girada com ele; o sim volta à hora
local function ask(scr, question, name, yes, fn)
    return function()
        scr.menu = { rows = { { { text = question, label = true } }, { { text = name, label = true } }, {
            { text = yes, close = true, fn = function()
                scr.page = nil
                scr._reread = scr.minutes + 10 -- a gravação pode demorar
                fn()
            end },
            { text = T("Cancelar"), close = true } } } }
    end
end

local function item(scr, p, w, h)
    local Panels, page, plugin = require("repouso_panels"), scr.page, scr.plugin
    local it, e = page.task, page.event
    local title, sub, buttons = T("Tarefa"), "Mindwtr", {}
    local items
    if e then
        title, sub = T(e.is_holiday and "Feriado" or "Evento"), not e.is_holiday and e.calendar or ""
        items = Panels.eventDetailItems(w, p.c, e)
    elseif it.tasknote then
        local t = it.tasknote
        local vault
        title, sub = t.title, t.late and T("atrasada") or "TaskNotes"
        items, vault = Panels.taskNoteItems(plugin, t, w, p.c)
        if not t.recurring then
            buttons[1] = { T("Feita ✓"), ask(scr, T("Marcar como feita") .. "?", t.title, T("Feita"), function()
                Panels.taskNoteDone(plugin, vault, t)
                scr:reload()
            end) }
        end
    else
        if page.d == nil then -- lida uma vez por página aberta
            local _, fetched = require("repouso_mindwtr").load(plugin:icsDir())
            local d, can, nths = Panels.taskDetails(plugin, it, fetched)
            page.d, page.can, page.nths = d or false, can, nths
        end
        local d = page.d or nil
        items = Panels.taskDetailItems(w, p.c, it, d, os.time(), nil, page.can and function(row, i)
            local box = LeftContainer:new{ dimen = Geom:new{ w = w, h = math.max(48, row:getSize().h) }, row }
            return Day.tappable(p, { fn = function() Panels.toggleCheck(plugin, it, d, page.nths, i) end }, w, box)
        end)
        local pending = page.can and require("repouso_mwqueue").pending(plugin, d.id)
        if pending then
            sub = pending == "complete" and T("Feita: esperando o Wi-Fi") or T("Amanhã: esperando o Wi-Fi")
        elseif page.can then
            buttons[1] = { T("Feita ✓"), ask(scr, T("Marcar como feita no Mindwtr?"), it.title, T("Feita"),
                function() Panels.taskDone(plugin, it, d.id) end) }
            buttons[2] = { T("Amanhã"), ask(scr, T("Adiar para amanhã no Mindwtr?"), it.title, T("Amanhã"),
                function() Panels.taskTomorrow(plugin, it, d.id) end) }
        end
    end
    local fitting = {}
    for _, x in ipairs(items) do
        if x.widget then fitting[#fitting + 1] = x else split(fitting, x, h) end
    end
    local cols = require("repouso_popup").paginate(fitting, h, w, true)
    page.offset = math.min(page.offset, math.floor((#cols - 1) / 2))
    local k = 2 * page.offset
    if k + 2 < #cols then table.insert(buttons, 1, { "›", function() page.offset = page.offset + 1 end }) end
    if k > 0 then table.insert(buttons, 1, { "‹", function() page.offset = page.offset - 1 end }) end
    return title, sub or "", cols[k + 1], cols[k + 2], buttons
end

-- -------------------------------------------------------------------- tela
--- A página inteira, de `w` por `h`. `p`: letras, cores e onde anotar os toques.
function Page.render(scr, p, w, h)
    local m, gap, bh = math.floor(p.short * 0.045), math.floor(p.short * 0.05), Page.BUTTON
    local inner = w - 2 * m
    local page = scr.page
    local lw = math.floor((inner - gap) * (page.kind == "item" and 0.5 or 0.52))
    local rw = inner - gap - lw
    local body_h = h - 2 * m - bh - math.floor(gap / 2)
    local title, sub, left, right, buttons
    if page.kind == "item" then title, sub, left, right, buttons = item(scr, p, lw, body_h)
    else title, sub, left, right = (page.kind == "month" and month or weather)(scr, p, lw, rw, body_h) end
    -- os botões, à direita do título
    local bar = HorizontalGroup:new{ align = "center" }
    local function button(t, fn)
        local tw = TextWidget:new{ text = t, face = Font:getFace(p.reg, math.floor(p.short * 0.034)),
            fgcolor = p.c.text }
        local bw = math.max(bh, tw:getSize().w + 2 * math.floor(p.short * 0.03))
        local b = Size.border.thin
        if bar[1] then bar[#bar + 1] = HorizontalSpan:new{ width = math.floor(p.short * 0.02) } end
        bar[#bar + 1] = Day.tappable(p, { fn = fn }, bw, FrameContainer:new{ bordersize = b, margin = 0,
            padding = 0, color = p.c.text, background = p.c.bg, radius = Size.radius.window,
            CenterContainer:new{ dimen = Geom:new{ w = bw - 2 * b, h = bh - 2 * b }, tw } })
    end
    if page.kind == "month" then
        local function go(by) return function() page.offset, page.day = page.offset + by, nil end end
        if page.offset > 0 then button("‹", go(-1)) end
        if page.offset < 12 then button("›", go(1)) end
    end
    for _, b in ipairs(buttons or {}) do button(b[1], b[2]) end
    button(T("Fechar"), function() scr.page = nil end)
    local room = inner - bar:getSize().w - gap
    local name = TextWidget:new{ text = title, face = Font:getFace(p.bold, math.floor(p.short * 0.05)),
        fgcolor = p.c.text, max_width = room }
    local head = HorizontalGroup:new{ align = "center", name }
    local rest = room - name:getSize().w - math.floor(gap / 2)
    if sub ~= "" and rest > 60 then
        head[2] = HorizontalSpan:new{ width = math.floor(gap / 2) }
        head[3] = TextWidget:new{ text = sub, face = Font:getFace(p.reg, math.floor(p.short * 0.034)),
            fgcolor = p.c.muted, max_width = rest }
    end
    local function top(x, cw)
        return TopContainer:new{ dimen = Geom:new{ w = cw, h = body_h }, LeftContainer:new{
            dimen = Geom:new{ w = cw, h = x:getSize().h }, x } }
    end
    local line = Geom:new{ w = inner, h = bh }
    return CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, VerticalGroup:new{ align = "left",
        OverlapGroup:new{ dimen = line, LeftContainer:new{ dimen = line, head },
            RightContainer:new{ dimen = line, bar } },
        VerticalSpan:new{ width = math.floor(gap / 2) },
        HorizontalGroup:new{ align = "top", top(left, lw), HorizontalSpan:new{ width = gap },
            right and top(right, rw) or HorizontalSpan:new{ width = rw } } } }
end

return Page
