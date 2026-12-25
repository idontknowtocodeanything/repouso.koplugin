--[[--
Conteúdo dos popups do Repouso (clima e agenda),
montado sobre repouso_popup.lua no estilo do SimpleUI.

Cada função recebe a instância do plugin (main.lua) e mostra a janela.
]]

local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local RightContainer = require("ui/widget/container/rightcontainer")
local OverlapGroup = require("ui/widget/overlapgroup")
local LineWidget = require("ui/widget/linewidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Screen = Device.screen
local logger = require("logger")
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

local Popup = require("repouso_popup")
local DashboardView = require("repouso_view")

local Panels = {}

-- 7.20.1: os nomes seguem o idioma
local I18n = require("repouso_i18n")
local WEEKDAYS, WD_SHORT = I18n.live("WEEKDAYS"), I18n.live("WEEKDAYS_SHORT")

-- 7.3: a letra das janelas segue a escala escolhida (repouso_style.lua)
local Style = require("repouso_style")
local function fsize(ratio) return Style.fsize(ratio, 12) end -- 7.20.1: legível também na letra pequena
local function fontNames()
    local ok, r, b = pcall(function() return DashboardView.resolveFonts() end)
    if ok and r and b then return r, b end
    return "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
end
local function regular(r) return Font:getFace((fontNames()), fsize(r)) end
local function bold(r) return Font:getFace(select(2, fontNames()), fsize(r)) end

local function startOfDay(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
    return os.time(d)
end

local function dayDiff(t, now)
    return math.floor((startOfDay(t) + 43200 - startOfDay(now) - 43200) / 86400 + 0.5)
end

local function deg(v) return v and string.format("%d°", math.floor(v + 0.5)) or "--°" end

local function text(t, f, color, max_w)
    return TextWidget:new{ text = t or "", face = f, fgcolor = color, max_width = max_w }
end

--- Caixa de texto do tamanho do texto, até `lines` linhas (depois, "…").
--- (o height_adjust do KOReader não encolhe a caixa até o texto)
local function cappedBox(t, f, w, color, bg, lines)
    local tb = TextBoxWidget:new{ bgcolor = bg, text = t, face = f, width = w, fgcolor = color }
    local max_h = math.floor((1 + 0.3) * f.size + 0.5) * (lines or 6)
    if tb:getSize().h > max_h then
        if tb.free then tb:free() end
        tb = TextBoxWidget:new{ bgcolor = bg, text = t, face = f, width = w, fgcolor = color,
            height = max_h, height_overflow_show_ellipsis = true }
    end
    return tb
end
Panels.cappedBox = cappedBox

--- Citação com um filete à esquerda (grifos, trechos). A caixa é medida
--- antes de montar a linha: o filete nasce com a altura certa.
local function quoteBlock(t, f, w, c, lines, color)
    local rule_w = math.max(2, Screen:scaleBySize(3))
    local gap = math.max(8, Screen:scaleBySize(12))
    local tb = cappedBox(t, f, w - rule_w - gap, color or c.text, c.bg, lines)
    local h = tb:getSize().h
    return HorizontalGroup:new{ align = "top",
        LineWidget:new{ dimen = Geom:new{ w = rule_w, h = h }, background = c.line },
        HorizontalSpan:new{ width = gap },
        tb,
    }
end
Panels.quoteBlock = quoteBlock

--- Filete fino entre itens de uma lista.
local function divider(w, c)
    return CenterContainer:new{
        dimen = Geom:new{ w = w, h = Size.span.vertical_large * 2 },
        LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line },
    }
end

local function hline(w, c)
    return CenterContainer:new{
        dimen = Geom:new{ w = w, h = Size.span.vertical_large * 2 },
        LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.bg },
    }
end

local function sectionLabel(t, w, c)
    -- 7.6.3: nas janelas também, o título em faixa (traço e rótulo cinza espaçado)
    if DashboardView.bands ~= false then
        local f = regular(0.020)
        local h = math.max(
            math.floor(f.size * 1.4),
            math.floor(f.size * 2.1) - math.max(1, Size.line.medium or 2) - Size.span.vertical_default
        )
        return DashboardView.bandWrap(
            LeftContainer:new{
                dimen = Geom:new{ w = w, h = h },
                DashboardView.trackedText(t, regular(0.024), c.secondary or c.muted, w),
            },
            w,
            c.text
        )
    end
    local f = bold(0.021)
    return LeftContainer:new{ dimen = Geom:new{ w = w, h = math.floor(f.size * 2.1) },
        DashboardView.trackedText(t, f, c.text, w) }
end

Panels._sectionLabel = sectionLabel -- 7.6.3: para os testes

-- Linha tocável dentro do popup
local TapRow = InputContainer:extend{ callback = nil }
function TapRow:init()
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } } }
end
function TapRow:onTap()
    if self.callback then require("repouso_safe").call("toque na linha", self.callback) end
    return true
end
function TapRow:getSize() return self[1]:getSize() end
function TapRow:paintTo(bb, x, y)
    local s = self[1]:getSize()
    self.dimen = Geom:new{ x = x, y = y, w = s.w, h = s.h }
    self[1]:paintTo(bb, x, y)
end

local function colors(plugin)
    return DashboardView.palette(plugin:isDarkRender())
end

---------------------------------------------------------------------------
-- Aviso de nova versão (com páginas: as novidades nunca passam da tela)
---------------------------------------------------------------------------
function Panels.updateItems(w, c, notes)
    local items = {}
    local tf, rf = bold(0.026), regular(0.025)
    if not notes or notes == "" then
        table.insert(
            items,
            TextBoxWidget:new{
                bgcolor = c.bg,
                face = rf,
                width = w,
                fgcolor = c.muted,
                text = T("Não foi possível baixar a lista de novidades. Elas ficam em Atualização e ajuda › Novidades desta versão depois de atualizar."),
            }
        )
    else
        for line in notes:gmatch("[^\n]+") do
            if line:match("^Versão ") then
                if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 }) end
                table.insert(items, text((line:gsub(":$", "")), tf, c.text, w))
            else
                table.insert(
                    items,
                    TextBoxWidget:new{ bgcolor = c.bg, face = rf, width = w, fgcolor = c.text, text = line }
                )
                table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
            end
        end
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.022), width = w, fgcolor = c.muted,
        text = T("Calendários, tarefas e configurações são mantidos. Depois de atualizar, reinicie o KOReader.") })
    return items
end

function Panels.showUpdate(plugin, remote, installed, notes, on_install)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = T("Nova versão ") .. tostring(remote),
        subtitle = T("instalada: ") .. tostring(installed),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.updateItems(w, c, notes), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Depois"), close = true, callback = function() end },
            { text = T("Atualizar"), close = true, callback = function() if on_install then on_install() end end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Agenda
---------------------------------------------------------------------------
--- `opts.single_day`: lista de um dia só (toque no mês), sem as linhas
--- "sem eventos" dos outros dias da semana.
function Panels.agendaItems(plugin, w, c, events, now, on_tap, opts)
    now = now or os.time()
    local clock = opts and opts.single_day and os.time() or now
    local items = {}
    local time_face, title_face, meta_face = bold(0.028), regular(0.029), regular(0.024)
    local probe = text(T("Dia todo"), time_face, c.text)
    local time_w = probe:getSize().w + Size.span.horizontal_default * 3
    local title_w = w - time_w
    local tags = plugin and (require("repouso_calendarstore").calendar_count or 0) > 1
    local last
    if #events == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = T("Nenhum evento nos próximos 14 dias."),
            face = regular(0.028), width = w, fgcolor = c.muted })
        return items
    end
    -- dias livres da próxima semana: uma linha discreta "sem eventos"
    local free_until = startOfDay(now) + 6.5 * 86400
    local next_free = startOfDay(now)
    local function freeDays(before)
        if opts and opts.single_day then return end
        while next_free < before and next_free <= free_until do
            local diff = dayDiff(next_free, now)
            local dt = os.date("*t", next_free)
            local name = diff == 0 and T("Hoje")
                or diff == 1 and T("Amanhã")
                or WEEKDAYS[dt.wday]:gsub("^%l", string.upper)
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default }) end
            table.insert(items, LeftContainer:new{ dimen = Geom:new{ w = w, h = math.floor(regular(0.026).size * 1.7) },
                text(name .. "  " .. os.date("%d/%m", next_free) .. T(" · sem eventos"), regular(0.026), c.muted, w) })
            next_free = startOfDay(next_free + 36 * 3600)
        end
    end
    for _, e in ipairs(events) do
        local day_t = math.max(e.start, startOfDay(now))
        local key = os.date("%Y%m%d", day_t)
        if key ~= last then
            last = key
            freeDays(startOfDay(day_t))
            if startOfDay(day_t) >= next_free then next_free = startOfDay(startOfDay(day_t) + 36 * 3600) end
            local diff = dayDiff(day_t, now)
            local dt = os.date("*t", day_t)
            local name = diff == 0 and T("Hoje")
                or diff == 1 and T("Amanhã")
                or WEEKDAYS[dt.wday]:gsub("^%l", string.upper)
            local head = HorizontalGroup:new{
                align = "center",
                text(name, bold(0.03), c.text),
                text("  " .. os.date("%d/%m/%Y", day_t), regular(0.026), c.muted) }
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            -- 7.18: num dia só, o título da janela já diz a data (aqui saía sempre "Hoje")
            if not (opts and opts.single_day) then
                table.insert(items, { widget = LeftContainer:new{
                    dimen = Geom:new{ w = w, h = math.floor(bold(0.03).size * 1.9) }, head }, keep_with_next = true })
            end
        end
        local tt
        if e.all_day then tt = DashboardView.dayWord(e)
        elseif e.start <= clock and (e.finish or e.start) > clock then tt = T("Agora")
        else tt = os.date("%H:%M", e.start) end
        local meta = {}
        if not e.all_day and (e.finish or e.start) > e.start then
            table.insert(meta, T("até ") .. os.date("%H:%M", e.finish))
        end
        if e.location and e.location ~= "" then table.insert(meta, e.location) end
        if tags and e.calendar then table.insert(meta, e.calendar) end
        local right = VerticalGroup:new{
            align = "left",
            TextBoxWidget:new{
                bgcolor = c.bg,
                text = e.summary or "",
                face = title_face,
                width = title_w,
                fgcolor = c.text,
            },
        }
        if #meta > 0 then table.insert(right, text(table.concat(meta, " · "), meta_face, c.muted, title_w)) end
        local row = HorizontalGroup:new{
            align = "top",
            LeftContainer:new{
                dimen = Geom:new{ w = time_w, h = math.floor(title_face.size * 1.35) },
                text(tt, time_face, c.text),
            },
            right,
        }
        local line = Popup.row(row, c.bg, on_tap and function() on_tap(e) end)
        line.entry = e
        table.insert(items, line)
    end
    freeDays(free_until + 1)
    return items
end

local MONTHS = I18n.live("MONTHS")

--- Quando: "sexta-feira, 11 de dezembro · 22:30–23:30", "Dia todo · ...",
--- "11 a 13 de dezembro (dia todo)", "11/12 22:30 até 12/12 01:00".
function Panels.eventWhen(e)
    local long = DashboardView.formatLongDate(e.start)
    if e.all_day then
        local last = (e.finish or e.start) - 1
        if startOfDay(last) <= startOfDay(e.start) then return T("Dia todo") .. " · " .. long end
        local a, b = os.date("*t", e.start), os.date("*t", last)
        if a.month == b.month and a.year == b.year then
            local days = I18n.lang == "en" and string.format("%s %d – %d", MONTHS[b.month], a.day, b.day)
                or string.format("%d a %d de %s", a.day, b.day, MONTHS[b.month])
            return days .. " (" .. T("dia todo") .. ")"
        end
        local sep = I18n.lang == "en" and " – " or " a "
        return I18n.dayMonth(e.start) .. sep .. I18n.dayMonth(last) .. " (" .. T("dia todo") .. ")"
    end
    local finish = e.finish or e.start
    if finish <= e.start then return long .. " · " .. os.date("%H:%M", e.start) end
    if startOfDay(finish - 1) == startOfDay(e.start) then
        return long .. " · " .. os.date("%H:%M", e.start) .. "–" .. os.date("%H:%M", finish)
    end
    return os.date("%d/%m %H:%M", e.start) .. " – " .. os.date("%d/%m %H:%M", finish)
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " ", ["#39"] = "'" }

--- Descrição legível: sem HTML, sem links (não abrem no Kindle) e sem o
--- bloco de convite de reunião do Google; no máximo `max` bytes.
function Panels.cleanDescription(t, max)
    if type(t) ~= "string" or t == "" then return nil end
    max = max or 1500
    t = t:gsub("\r", "")
    -- bloco "-::~:~::~:~..." do convite do Google Agenda (Meet, telefone)
    t = t:gsub("%-::~[:~]*::%-.-%-::~[:~]*::%-", "")
    t = t:gsub("%-::~[:~]*::%-.*$", "")
    t = t:gsub("<[Bb][Rr]%s*/?>", "\n"):gsub("</?[Pp][^>]*>", "\n"):gsub("<li[^>]*>", "\n• ")
    t = t:gsub("<[^>]+>", "")
    t = t:gsub("&(#?%w+);", function(n) return ENTITIES[n] or ENTITIES[n:lower()] or ("&" .. n .. ";") end)
    local lines = {}
    for raw in (t .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw
        local low = line:lower()
        local meeting = low:find("meet.google", 1, true) or low:find("zoom.us", 1, true)
            or low:find("teams.microsoft", 1, true) or low:find("google meet", 1, true)
        if not meeting then
            line = line:gsub("https?://%S+", ""):gsub("www%.%S+", ""):gsub("^%s+", ""):gsub("%s+$", "")
            lines[#lines + 1] = line
        end
    end
    t = table.concat(lines, "\n"):gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return nil end
    if #t > max then
        t = t:sub(1, max):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…"
    end
    return t
end

--- Itens da janela de um evento da agenda.
function Panels.eventDetailItems(w, c, e)
    local items = {}
    table.insert(
        items,
        TextBoxWidget:new{
            bgcolor = c.bg,
            text = e.summary or T("(sem título)"),
            face = bold(0.032),
            width = w,
            fgcolor = c.text,
        }
    )
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(
        items,
        TextBoxWidget:new{
            bgcolor = c.bg,
            text = Panels.eventWhen(e),
            face = regular(0.027),
            width = w,
            fgcolor = c.text,
        }
    )
    local meta = {}
    if e.location and e.location ~= "" then meta[#meta + 1] = string.format(T("Local: %s"), e.location) end
    if e.is_holiday then meta[#meta + 1] = T("Feriado nacional")
    elseif e.calendar and e.calendar ~= "" then meta[#meta + 1] = T("Calendário") .. ": " .. e.calendar end
    for _, m in ipairs(meta) do
        table.insert(
            items,
            TextBoxWidget:new{ bgcolor = c.bg, text = m, face = regular(0.025), width = w, fgcolor = c.muted }
        )
    end
    local desc = Panels.cleanDescription(e.description)
    if desc then
        table.insert(items, hline(w, c))
        -- parágrafos separados: a paginação pode quebrar entre eles
        for para in (desc .. "\n\n"):gmatch("(.-)\n\n") do
            if para ~= "" then
                table.insert(
                    items,
                    TextBoxWidget:new{
                        bgcolor = c.bg,
                        text = para,
                        face = regular(0.027),
                        width = w,
                        fgcolor = c.text,
                    }
                )
                table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
            end
        end
    end
    return items
end

--- Abre um item da agenda: tarefa → detalhes da tarefa; evento → janela do evento.
--- `back`: { text, callback } da lista de onde veio (7.18: sem ela, "Agenda" abre a lista).
function Panels.showEvent(plugin, e, back)
    if e.is_task and e.task then
        local fetched
        if not e.task.tasknote then fetched = select(2, require("repouso_mindwtr").load(plugin:icsDir())) end
        return Panels.showTaskDetails(plugin, e.task, fetched, back)
    end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = T(e.is_holiday and "Feriado" or "Evento"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.eventDetailItems(w, c, e), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            return { back and { text = back.text, close = true, callback = back.callback }
                or { text = T("Agenda"), close = true, callback = function() Panels.showAgenda(plugin) end } }
        end)(),
    }
    UIManager:show(popup)
    return popup
end

--- `opts.first` (7.26): abre na página deste compromisso.
function Panels.showAgenda(plugin, page, opts)
    opts = opts or {}
    local days = opts.days or 14
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local events = plugin:eventsBetween(now, startOfDay(startOfDay(now) + (days + 0.5) * 86400))
    local popup
    popup = Popup:new{
        title = opts.title or "Agenda",
        subtitle = string.format(T("próximos %d dias · toque num item"), days),
        colors = c,
        fixed = true, -- sempre do mesmo tamanho, em todas as páginas
        pages = Popup.paginate(Panels.agendaItems(plugin, w, c, events, now, function(e)
            local current = popup and popup.page
            UIManager:close(popup)
            -- 7.18: volta à mesma lista (a de 7 dias, aberta pelo mês, virava a de 14)
            Panels.showEvent(plugin, e, { text = opts.title and "‹ " .. opts.title or T("‹ Agenda"),
                callback = function() Panels.showAgenda(plugin, current, opts) end })
        end), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            local b = {}
            if opts.back then
                table.insert(b, { text = opts.back.text, close = true, callback = opts.back.callback })
            elseif plugin.tasksSource and plugin:tasksSource() then
                table.insert(
                    b,
                    { text = T("Tarefas"), close = true, callback = function() plugin:openTasks() end }
                )
            end
            table.insert(b, { text = T("Atualizar"), close = true, callback = function()
                plugin:downloadInteractive("agenda", false, function() Panels.showAgenda(plugin, nil, opts) end)
            end })
            return b
        end)(),
    }
    UIManager:show(popup)
    page = page or Popup.pageOf(popup.pages, opts.first)
    if page and page > 1 and popup.goPage then pcall(popup.goPage, popup, math.min(page, #popup.pages)) end
    return popup
end

--- As tarefas com prazo no dia que ainda não estão em `events` (e quando foram baixadas).
function Panels.dayTasks(plugin, day, events)
    local src = plugin.tasksSource and plugin:tasksSource()
    if not src then return nil end
    local Mindwtr = require("repouso_mindwtr")
    local all, fetched
    if src == "mindwtr" then all, fetched = Mindwtr.load(plugin:icsDir()) end
    local key, out = os.date("%Y-%m-%d", day + 43200), {}
    local seen = {} -- os que já vêm na agenda (Tarefas com prazo na agenda)
    for _, e in ipairs(events) do if e.task and e.task.order then seen[e.task.order] = true end end
    for i, t in ipairs(all or {}) do
        if not seen[i] and type(t.due) == "string" and t.due:sub(1, 10) == key
            and t.status ~= "done" and t.status ~= "archived" and not t.gone then
            out[#out + 1] = Mindwtr.item(t, i, os.time())
        end
    end
    for _, t in ipairs(src == "tasknotes" and plugin:datedTasks(os.time()) or {}) do
        if t.due == key and not seen[t.item.order] then out[#out + 1] = t.item end
    end
    return out, fetched
end

--- 7.4: um dia da faixa da semana: os eventos dele (toque abre o evento) e
--- as tarefas com prazo nele, da fonte escolhida.
--- 7.18: `back`: { text, callback } de onde veio (o mês).
function Panels.showDay(plugin, day, back)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    -- até o último segundo do dia: a meia-noite seguinte já é do outro (um feriado de amanhã)
    local d = os.date("*t", day + 43200)
    local events = plugin:eventsBetween(
        day,
        os.time { year = d.year, month = d.month, day = d.day + 1, hour = 0 } - 1
    ) or {}
    -- 7.24: as tarefas ficam todas em TAREFAS (e não contam como eventos)
    local dated = {}
    for i = #events, 1, -1 do
        if events[i].is_task and events[i].task then table.insert(dated, 1, table.remove(events, i)) end
    end
    local items = {}
    local popup
    local again = {
        text = "‹ " .. os.date("%d/%m", day + 43200),
        callback = function() Panels.showDay(plugin, day, back) end,
    }
    if #events > 0 then
        items = Panels.agendaItems(plugin, w, c, events, day, function(e)
            UIManager:close(popup)
            Panels.showEvent(plugin, e, again)
        end, { single_day = true })
    end
    local ok_t, more, fetched = pcall(Panels.dayTasks, plugin, day, dated)
    local tasks = {}
    for _, e in ipairs(dated) do tasks[#tasks + 1] = e.task end
    for _, it in ipairs(ok_t and type(more) == "table" and more or {}) do tasks[#tasks + 1] = it end
    if #tasks > 0 then
        if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
        table.insert(items, { widget = sectionLabel(T("TAREFAS"), w, c), keep_with_next = true })
        for i, it in ipairs(tasks) do
            local at = dated[i] and not dated[i].all_day and os.date("%H:%M", dated[i].start) .. "  " or ""
            local tb = TextBoxWidget:new{ bgcolor = c.bg, text = "□  " .. at .. tostring(it.title or ""),
                face = regular(0.028), width = w, fgcolor = c.text }
            table.insert(items, Popup.row(tb, c.bg, function()
                UIManager:close(popup)
                Panels.showTaskDetails(plugin, it, fetched, again)
            end))
        end
    end
    if #items == 0 then
        items[1] = TextBoxWidget:new{
            bgcolor = c.bg,
            text = T("Nada marcado neste dia."),
            face = regular(0.028),
            width = w,
            fgcolor = c.muted,
        }
    end
    local wd = WEEKDAYS[tonumber(os.date("%w", day + 43200)) + 1]
    popup = Popup:new{
        title = (wd and (T(wd) .. ", ") or "") .. os.date("%d/%m", day + 43200),
        subtitle = (#events == 1 and T("1 evento") or string.format(T("%d eventos"), #events)) .. (#tasks > 0
            and " · " .. (#tasks == 1 and T("1 tarefa") or string.format(T("%d tarefas"), #tasks)) or ""),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = {
            back and { text = back.text, close = true, callback = back.callback }
                or { text = T("Agenda"), close = true, callback = function() Panels.showAgenda(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Tarefas do Mindwtr (7.3: lê e grava pela fila, repouso_mwqueue.lua)
---------------------------------------------------------------------------
--- Barra de progresso das janelas. 6.0.1: a mesma barra arredondada do
--- painel e da tela de descanso (trilho cinza, parte feita na cor do texto).
local function bar(w, frac, c)
    frac = math.max(0, math.min(1, frac or 0))
    w = math.max(1, math.floor(w))
    local h = math.max(Size.line.thick or 2, Screen:scaleBySize(6))
    local track = DashboardView.pill(w, h, c.line)
    local done = math.floor(w * frac + 0.5)
    if done < h then return track end -- menos que um ponto: só o trilho
    return OverlapGroup:new{ dimen = Geom:new{ w = w, h = h }, track, DashboardView.pill(done, h, c.text) }
end
Panels.bar = bar

function Panels.morningItems(w, c, data)
    local items = {}
    local big, mid = bold(0.034), regular(0.031)
    local function para(t, f, color)
        table.insert(
            items,
            TextBoxWidget:new{ bgcolor = c.bg, text = t, face = f, width = w, fgcolor = color or c.text }
        )
    end
    table.insert(items, sectionLabel(T("HOJE"), w, c))
    if #(data.events or {}) == 0 then
        para(T("Dia livre: nenhum evento hoje."), mid, c.muted)
    end
    for i, e in ipairs(data.events or {}) do
        if i > 8 then para(string.format(T("… e mais %d"), #data.events - 8), mid, c.muted) break end
        local when = DashboardView.dayWord(e) or os.date("%H:%M", e.start)
        para(when .. "  " .. (e.summary or ""), mid)
    end
    if #(data.tasks or {}) > 0 then
        table.insert(items, hline(w, c))
        table.insert(items, sectionLabel(T("TAREFAS"), w, c))
        for i, it in ipairs(data.tasks) do
            if i > 6 then para(string.format(T("… e mais %d"), #data.tasks - 6), mid, c.muted) break end
            para((it.overdue and "! " or "• ") .. (it.title or ""), mid)
        end
    end
    local d = data.today
    if d or data.rain then
        table.insert(items, hline(w, c))
        table.insert(items, sectionLabel(T("CLIMA"), w, c))
        if d then
            local parts = {}
            if d.tmax then parts[#parts + 1] = T("máx ") .. deg(d.tmax) end
            if d.tmin then parts[#parts + 1] = T("mín ") .. deg(d.tmin) end
            if d.pop then parts[#parts + 1] = string.format(T("chuva %d%%"), math.floor(d.pop + 0.5)) end
            if #parts > 0 then para(table.concat(parts, " · "), big) end
            if d.code then para(require("repouso_weather").describe(d.code), mid, c.muted) end
        end
        if data.rain then para(data.rain, mid) end
    end
    return items
end

function Panels.showMorning(plugin, data)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = T("Bom dia"),
        subtitle = DashboardView.formatLongDate(data.now or os.time()),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.morningItems(w, c, data), Popup.fixedBodyHeight(), w, true),
        buttons = {}, -- 7.3: fecha pelo ×, tocando fora ou com Voltar
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Livro (toque longo): detalhes, abrir, não sugerir
---------------------------------------------------------------------------
--- Dados do livro para a janela: title, author, percent, status, quote.
function Panels.bookInfo(file)
    local BookAdvisor = require("repouso_bookadvisor")
    local info = { file = file }
    local okm, meta = pcall(BookAdvisor.getMeta, file)
    meta = okm and meta or {}
    info.title = meta.title or (file:match("([^/]+)$") or file)
    info.author = meta.authors and table.concat(meta.authors, ", ") or nil
    local okd, DocSettings = pcall(require, "docsettings")
    if okd then
        local has = true
        if DocSettings.hasSidecarFile then
            local okh, h = pcall(DocSettings.hasSidecarFile, DocSettings, file)
            has = not okh or h
        end
        if has then
            local oko, ds = pcall(DocSettings.open, DocSettings, file)
            if oko and ds then
                info.percent = tonumber(ds:readSetting("percent_finished"))
                local summary = ds:readSetting("summary")
                info.status = type(summary) == "table" and summary.status or nil
                local okq, texts = pcall(require("repouso_extras").Highlight.fromDocSettings, ds)
                if okq and texts and #texts > 0 then info.quote = texts[#texts] end
            end
        end
    end
    return info
end

local STATUS = { reading = "em leitura", complete = "terminado", abandoned = "deixado de lado" }

function Panels.bookContent(w, c, info)
    local g = VerticalGroup:new{ align = "left" }
    table.insert(
        g,
        TextBoxWidget:new{ bgcolor = c.bg, text = info.title or "", face = bold(0.034), width = w, fgcolor = c.text }
    )
    if info.author and info.author ~= "" then table.insert(g, text(info.author, regular(0.028), c.muted, w)) end
    table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
    local st = {}
    if info.percent then table.insert(st, string.format(T("%d%% lido"), math.floor(info.percent * 100 + 0.5))) end
    if info.status and STATUS[info.status] then table.insert(st, T(STATUS[info.status]))
    elseif not info.percent then table.insert(st, T("ainda não começado")) end
    table.insert(g, text(table.concat(st, " · "), regular(0.026), c.muted, w))
    if info.percent and info.status ~= "complete" then
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(g, bar(w, info.percent, c))
    end
    -- 6.0.3: de onde vem o "~12 h" (livro em leitura)
    local pace = info.pace
    if pace and tonumber(pace.left_secs) then
        local Stats = require("repouso_extras").Stats
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(g, sectionLabel(T("PARA TERMINAR"), w, c))
        local lines = { string.format(T("Faltam ~%s de leitura neste livro."), Stats.formatDuration(pace.left_secs)) }
        local ps = tonumber(pace.page_secs)
        if ps and ps > 0 then
            ps = math.floor(ps + 0.5)
            local per = ps >= 60 and string.format("%d min %02d s", math.floor(ps / 60), ps % 60)
                or string.format("%d s", ps)
            lines[#lines + 1] = string.format(
                T(
                    "É a sua média neste livro, %s por página, vezes as páginas que faltam (a mesma conta do SimpleUI)."
                ),
                per
            )
        end
        for _, l in ipairs(lines) do
            table.insert(
                g,
                TextBoxWidget:new{ bgcolor = c.bg, text = l, face = regular(0.025), width = w, fgcolor = c.muted }
            )
        end
    end
    -- 6.1: personagens do capítulo (X-Ray), sem spoiler: os da tela de descanso
    if type(info.people) == "table" and #info.people > 0 then
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(
            g,
            sectionLabel(T("PERSONAGENS") .. (info.people_where and ("  ·  " .. info.people_where) or ""), w, c)
        )
        for i = 1, math.min(5, #info.people) do
            local p = info.people[i]
            table.insert(g, text(tostring(p.name or ""), bold(0.025), c.text, w))
            if p.desc and p.desc ~= "" then
                table.insert(
                    g,
                    TextBoxWidget:new{
                        bgcolor = c.bg,
                        text = tostring(p.desc),
                        face = regular(0.023),
                        width = w,
                        fgcolor = c.muted,
                    }
                )
            end
        end
    end
    if info.quote then
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(g, sectionLabel(T("ÚLTIMO GRIFO"), w, c))
        table.insert(g, quoteBlock(info.quote, regular(0.026), w, c, 6))
    end
    return g
end

--- Janela do livro. is_current: o livro em leitura (sem "não sugerir").
--- 6.1: o AI Assistant (plugin "assistant") está no leitor aberto com este
--- livro? Usa só a ação pública dele ("AI Recaps", evento AskAIRecap).
function Panels.assistantFor(plugin, file)
    local ui = plugin and plugin.ui
    local a = ui and ui.assistant
    if type(a) ~= "table" or not require("repouso_safe").callable(a.onAskAIRecap) then return nil end
    local doc = ui.document
    if not (doc and doc.file and doc.file == file) then return nil end
    return a
end

function Panels.askAssistantRecap(plugin, file)
    local a = Panels.assistantFor(plugin, file)
    if not a then return false end
    local ok, err = pcall(function()
        local Event = require("ui/event")
        -- 7.24: false: a ação deu erro e o KOReader o guardou no crash.log
        if a:handleEvent(Event:new("AskAIRecap")) == false then error(T("O erro ficou no crash.log do KOReader."), 0) end
    end)
    if not ok then
        logger.warn("Repouso: AI Assistant (resumo):", err)
        UIManager:show(require("ui/widget/infomessage"):new{
            text = T("O AI Assistant não respondeu:") .. "\n" .. tostring(err),
            timeout = 6,
        })
    end
    return ok
end

function Panels.showBook(plugin, file, is_current, on_change)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local info = Panels.bookInfo(file)
    local pace = plugin._pace_info
    if is_current and type(pace) == "table" and pace.file == file then info.pace = pace end
    -- 6.1: personagens do capítulo (os mesmos da tela de descanso, já prontos)
    local xp = plugin._xray_people
    if is_current and type(xp) == "table" and xp.file == file and type(xp.list) == "table" and #xp.list > 0 then
        info.people, info.people_where = xp.list, xp.where
    end
    local buttons = {
        { text = T("Abrir"), close = true, callback = function()
            local scr = plugin.standby_screen
            if scr then
                if scr.handOff then scr:handOff("abrindo um livro") else UIManager:close(scr) end
            end
            plugin:openBook(file)
        end },
    }
    if not is_current then
        table.insert(buttons, { text = T("Hoje não"), close = true, callback = function()
            plugin:skipBook(file, false); if on_change then on_change() end
        end })
        table.insert(buttons, { text = T("Nunca"), close = true, callback = function()
            plugin:skipBook(file, true); if on_change then on_change() end
        end })
    end
    -- 6.1: resumo do que já foi lido pelo AI Assistant (ação "AI Recaps" dele),
    -- só para o livro aberto no leitor e com o plugin presente
    if is_current and Panels.assistantFor(plugin, file) then
        table.insert(buttons, { text = T("Resumo (IA)"), close = true, callback = function()
            local scr = plugin.standby_screen
            if scr then
                if scr.handOff then scr:handOff("resumo do AI Assistant") else UIManager:close(scr) end
            end
            UIManager:nextTick(function() Panels.askAssistantRecap(plugin, file) end)
        end })
    end
    local okn, note_dir = pcall(function() return require("repouso_notes").dir() end)
    if okn and note_dir then
        table.insert(buttons, { text = T("Nota"), close = true, callback = function()
            Panels.showBookNote(plugin, file)
        end })
    end
    -- 7.3: sem "Fechar": fecha-se pelo ×, tocando fora ou com Voltar
    local pages
    pages, buttons = Panels.bookLayout(plugin, file, is_current, Panels.bookContent(w, c, info), buttons, w)
    local popup = Popup:new{
        title = is_current and T("Lendo agora") or T("Próxima leitura"),
        colors = c,
        pages = pages,
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Nota do livro (Tomedown): grifos e anotações, só leitura
---------------------------------------------------------------------------
local NOTE_STATUS = { reading = "em leitura", complete = "terminado", abandoned = "deixado de lado" }

--- Itens da janela da nota (separado para os testes).
-- Cabeçalho com os números (progresso, grifos, favoritos); depois as suas
-- notas e os grifos por capítulo, cada um como citação com filete, a página
-- discreta embaixo e a sua anotação em destaque. Filetes finos separam os grifos.
function Panels.bookNoteItems(w, c, note)
    local items = {}
    local tf, qf, sf, nf = regular(0.027), regular(0.026), regular(0.021), regular(0.023)
    local max_lines = 14
    -- números do livro
    local tiles = {}
    if note.status == "complete" then
        tiles[#tiles + 1] = { value = "✓", label = T(NOTE_STATUS.complete) }
    elseif note.progress and note.progress ~= "" then
        tiles[#tiles + 1] = { value = note.progress, label = T("lido") }
    elseif note.status and NOTE_STATUS[note.status] then
        tiles[#tiles + 1] = { value = "—", label = T(NOTE_STATUS[note.status]) }
    end
    local n = note.highlights or note.count or 0
    if n > 0 then tiles[#tiles + 1] = { value = tostring(n), label = n == 1 and T("grifo") or T("grifos") } end
    if note.special and note.special > 0 then
        tiles[#tiles + 1] =
            { value = "★ " .. note.special, label = note.special == 1 and T("favorito") or T("favoritos") }
    end
    if note.author and note.author ~= "" then
        table.insert(items, text(note.author, regular(0.024), c.muted, w))
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    end
    if #tiles > 0 then table.insert(items, Panels.statTiles(w, c, tiles)) end
    local gap = VerticalSpan:new{ width = Size.span.vertical_large * 2 }
    if note.mynotes then
        table.insert(items, gap)
        table.insert(items, { widget = sectionLabel(T("MINHAS NOTAS"), w, c), keep_with_next = true })
        for raw in (note.mynotes .. "\n\n"):gmatch("(.-)\n%s*\n") do
            local para = raw:gsub("^#+%s*", ""):gsub("^%s+", ""):gsub("%s+$", "")
            para = require("repouso_notes").clean(para)
            if para ~= "" then
                table.insert(items, cappedBox(para, tf, w, c.text, c.bg, max_lines))
                table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
            end
        end
    end
    for _, sec in ipairs(note.sections or {}) do
        table.insert(items, gap)
        table.insert(items, {
            widget = sectionLabel(DashboardView.upper(sec.title ~= "" and sec.title or T("Grifos")), w, c),
            keep_with_next = true,
        })
        for i, it in ipairs(sec.items) do
            local g = VerticalGroup:new{ align = "left" }
            if i > 1 then table.insert(g, divider(w, c)) end
            if it.quote then
                table.insert(g, quoteBlock(it.quote, qf, w, c, max_lines))
            end
            local meta = {}
            if it.special then table.insert(meta, "★ " .. T("favorito")) end
            if it.page then table.insert(meta, string.format(T("página %s"), it.page)) end
            if #meta > 0 then
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
                table.insert(g, text(table.concat(meta, " · "), sf, c.muted, w))
            end
            if it.note then
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
                table.insert(g, text(T("Sua nota"), bold(0.021), c.text, w))
                table.insert(g, cappedBox(it.note, nf, w, c.text, c.bg, 6))
            end
            table.insert(items, g)
        end
    end
    if not note.mynotes and #(note.sections or {}) == 0 then
        table.insert(items, gap)
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = tf, width = w, fgcolor = c.muted,
            text = T("Esta nota ainda não tem grifos. Grife trechos no livro e exporte de novo pelo Tomedown.") })
    end
    return items
end

--- Janela com a nota do Tomedown de um livro. Devolve o popup ou nil.
function Panels.showBookNote(plugin, file)
    if not file then return nil end
    local Notes = require("repouso_notes")
    local info = Panels.bookInfo(file)
    local note = Notes.load(file, { title = info.title, author = info.author })
    if not note then
        local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
        if ok then
            UIManager:show(InfoMessage:new{ timeout = 11, text = Notes.dir()
                and T("Ainda não há nota do Tomedown para este livro. Exporte os grifos no Tomedown e tente de novo.")
                or T("Pasta do Tomedown não encontrada. Instale o plugin Tomedown e exporte os grifos de um livro.") })
        end
        return nil
    end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = T("Nota do livro"),
        subtitle = note.title or info.title,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.bookNoteItems(w, c, note), Popup.fixedBodyHeight(), w, true),
        buttons = {}, -- 7.3: fecha pelo ×, tocando fora ou com Voltar
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Notícias (RSS): manchetes guardadas, detalhe e escolha dos grupos
---------------------------------------------------------------------------
-- 5.4: tarefas, leitura e notícias em arquivos próprios (este tinha 2.300
-- linhas). Se uma parte faltar, as outras janelas continuam funcionando.
do
    local P = {
        CenterContainer = CenterContainer, DashboardView = DashboardView, FrameContainer = FrameContainer,
        Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan,
        LeftContainer = LeftContainer, MONTHS = MONTHS, Popup = Popup, RightContainer = RightContainer,
        Size = Size, T = T, TapRow = TapRow, TextBoxWidget = TextBoxWidget, UIManager = UIManager,
        VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, WD_SHORT = WD_SHORT, WEEKDAYS = WEEKDAYS,
        bar = bar, bold = bold, cappedBox = cappedBox, colors = colors, regular = regular,
        sectionLabel = sectionLabel, startOfDay = startOfDay, text = text, LineWidget = LineWidget,
        OverlapGroup = OverlapGroup, dayDiff = dayDiff, deg = deg, hline = hline, logger = logger,
    }
    for _, name in ipairs({
        "repouso_panels_tasks", "repouso_panels_taskedit", "repouso_panels_reading", "repouso_panels_news",
        "repouso_panels_newsread", "repouso_panels_weather", "repouso_panels_plugins", "repouso_panels_notes",
        "repouso_panels_vault", "repouso_panels_vaultlocal", "repouso_panels_settings",
    }) do
        local ok, err = pcall(function() require(name)(Panels, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return Panels
