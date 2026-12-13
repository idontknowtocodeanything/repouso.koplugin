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

local WEEKDAYS = { "domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado" }
local WD_SHORT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }

local function fsize(ratio)
    local short = math.min(Screen:getWidth(), Screen:getHeight())
    return math.max(8, math.floor(short / Screen:scaleBySize(1) * ratio + 0.5))
end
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
    local f = bold(0.021)
    return LeftContainer:new{ dimen = Geom:new{ w = w, h = math.floor(f.size * 2.1) },
        DashboardView.trackedText(t, f, c.text, w) }
end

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
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = rf, width = w, fgcolor = c.muted,
            text = "Não foi possível baixar a lista de novidades. Elas ficam em Atualização e ajuda › Novidades desta versão depois de atualizar." })
    else
        for line in notes:gmatch("[^\n]+") do
            if line:match("^Versão ") then
                if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 }) end
                table.insert(items, text((line:gsub(":$", "")), tf, c.text, w))
            else
                table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = rf, width = w, fgcolor = c.text, text = line })
                table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
            end
        end
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.022), width = w, fgcolor = c.muted,
        text = "Calendários, tarefas e configurações são mantidos. Depois de atualizar, reinicie o KOReader." })
    return items
end

function Panels.showUpdate(plugin, remote, installed, notes, on_install)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = "Nova versão " .. tostring(remote),
        subtitle = "instalada: " .. tostring(installed),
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
-- Clima
---------------------------------------------------------------------------
function Panels.weatherContent(plugin, w, c, data, now)
    now = now or os.time()
    local Weather = require("repouso_weather")
    local g = VerticalGroup:new{ align = "left" }
    if not data then
        table.insert(g, TextBoxWidget:new{ bgcolor = c.bg,
            text = plugin:getSetting("weather_lat")
                and "Ainda não há previsão. Conecte o Wi-Fi e toque em Atualizar."
                or "Defina a cidade em Repouso › Clima › Cidade.",
            face = regular(0.028), width = w, fgcolor = c.muted })
        return g
    end
    local cur = data.current or {}
    local today
    for _, d in ipairs(data.daily or {}) do
        if dayDiff(d.date, now) == 0 then today = d end
    end

    -- bloco do momento: ícone grande | temperatura + condição + detalhes
    local big = math.floor(w * 0.2)
    local gap = Size.span.horizontal_default * 2
    local icon = DashboardView.icon(Weather.icon(cur.code, Weather.isNight(data, now)), big)
    local right_w = w - (icon and (big + gap * 2) or 0)
    local temp = text(deg(cur.temp), bold(0.075), c.text)
    local col = VerticalGroup:new{ align = "left",
        HorizontalGroup:new{ align = "center", temp, HorizontalSpan:new{ width = gap },
            text(Weather.describe(cur.code), bold(0.03), c.text, math.max(10, right_w - temp:getSize().w - gap)) },
    }
    local l1, l2 = {}, {}
    if today then
        table.insert(l1, T("mín ") .. deg(today.tmin))
        table.insert(l1, T("máx ") .. deg(today.tmax))
        if today.pop then table.insert(l1, string.format(T("chuva %d%%"), today.pop)) end
        if today.rain_mm and today.rain_mm >= 1 then
            table.insert(l1, string.format("%d mm", math.floor(today.rain_mm + 0.5)))
        end
    end
    local rain_at = Weather.rainText(data, now)
    if cur.feels then table.insert(l2, T("sensação ") .. deg(cur.feels)) end
    if cur.humidity then table.insert(l2, string.format(T("umidade %d%%"), math.floor(cur.humidity + 0.5))) end
    if cur.wind then table.insert(l2, string.format(T("vento %d km/h"), math.floor(cur.wind + 0.5))) end
    local alert
    if plugin and plugin.getSetting and plugin:getSetting("weather_alerts") then
        alert = Weather.alert(data, now, plugin:getSetting("alert_hot"), plugin:getSetting("alert_cold"))
    end
    local rise, set = Weather.sunTimes(data, now)
    local l3 = rise and set and string.format(T("sol %s às %s"), os.date("%H:%M", rise), os.date("%H:%M", set)) or nil
    if today and today.uv then
        local uv = string.format("UV %d (%s)", math.floor(today.uv + 0.5), Weather.uvLevel(today.uv))
        l3 = l3 and (l3 .. " · " .. uv) or uv
    end
    for _, l in ipairs{ l1, l2 } do
        if #l > 0 then table.insert(col, text(table.concat(l, " · "), regular(0.027), c.muted, right_w)) end
    end
    if alert then table.insert(col, text(alert, bold(0.027), c.text, right_w)) end
    if rain_at then table.insert(col, text(rain_at, bold(0.027), c.text, right_w)) end
    if l3 then table.insert(col, text(l3, regular(0.027), c.muted, right_w)) end
    local block = HorizontalGroup:new{ align = "center" }
    if icon then
        table.insert(block, icon)
        table.insert(block, HorizontalSpan:new{ width = gap * 2 })
    end
    table.insert(block, col)
    table.insert(g, block)
    table.insert(g, hline(w, c))
    -- próximas horas: de 2 em 2 horas, uma coluna por hora (só com a previsão nova)
    local hours = Weather.nextHours(data, now, 6, 2)
    if #hours >= 3 then
        table.insert(g, sectionLabel(T("PRÓXIMAS HORAS"), w, c))
        local col_w = math.floor(w / #hours)
        local hf, tf = regular(0.024), bold(0.026)
        local isz = math.floor(hf.size * 1.8)
        local cols = HorizontalGroup:new{ align = "top" }
        for _, h in ipairs(hours) do
            local hcol = VerticalGroup:new{ align = "center",
                text(os.date("%H", h.time) .. "h", hf, c.muted, col_w) }
            local ic = h.code and DashboardView.icon(Weather.icon(h.code, Weather.isNight(data, h.time)), isz)
            table.insert(hcol, ic or VerticalSpan:new{ width = isz })
            table.insert(hcol, text(deg(h.temp), tf, c.text, col_w))
            table.insert(hcol, text(h.pop and string.format("%d%%", h.pop) or "–", hf, c.muted, col_w))
            table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = hcol:getSize().h }, hcol })
        end
        table.insert(g, cols)
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(g, hline(w, c))
    end
    -- gráfico das próximas 24 h: temperatura (pontos) e chance de chuva (barras)
    local okg, graph = pcall(Panels.hourGraph, data, now, w, c)
    if okg and graph then
        table.insert(g, graph)
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(g, hline(w, c))
    elseif not okg then
        logger.warn("Repouso: gráfico do clima:", graph)
    end
    table.insert(g, sectionLabel(T("PRÓXIMOS DIAS"), w, c))

    -- uma linha por dia: dia | ícone | condição | gota + chuva | máx / mín
    local row_face, small = regular(0.028), regular(0.024)
    local icon_s = math.floor(row_face.size * 1.9)
    local row_h = icon_s + Size.span.vertical_default * 2
    local day_w = math.floor(w * 0.2)
    local temp_w = math.floor(w * 0.23)
    local rain_w = math.floor(w * 0.17)
    local desc_w = w - day_w - icon_s - gap * 2 - rain_w - temp_w
    local n = 0
    for _, d in ipairs(data.daily or {}) do
        local diff = dayDiff(d.date, now)
        if diff >= 0 then
            n = n + 1
            local dt = os.date("*t", d.date)
            local label = diff == 0 and T("Hoje") or diff == 1 and T("Amanhã")
                or string.format("%s %d", WD_SHORT[dt.wday], dt.day)
            local drop = DashboardView.icon("gota", math.floor(small.size * 1.2))
            local rain = HorizontalGroup:new{ align = "center" }
            if drop then table.insert(rain, drop); table.insert(rain, HorizontalSpan:new{ width = 3 }) end
            table.insert(rain, text(d.pop and string.format("%d%%", d.pop) or "–", row_face, c.text))
            local temps = HorizontalGroup:new{ align = "center",
                text(deg(d.tmax), bold(0.028), c.text), text(" / " .. deg(d.tmin), row_face, c.muted) }
            local ic = DashboardView.icon(Weather.icon(d.code), icon_s) or HorizontalSpan:new{ width = icon_s }
            if n > 1 then
                table.insert(g, LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.bg })
            end
            table.insert(g, HorizontalGroup:new{ align = "center",
                LeftContainer:new{ dimen = Geom:new{ w = day_w, h = row_h },
                    text(label, diff == 0 and bold(0.028) or row_face, c.text, day_w) },
                CenterContainer:new{ dimen = Geom:new{ w = icon_s, h = row_h }, ic },
                HorizontalSpan:new{ width = gap * 2 },
                LeftContainer:new{ dimen = Geom:new{ w = desc_w, h = row_h },
                    text(Weather.describe(d.code, true), row_face, c.muted, desc_w) },
                LeftContainer:new{ dimen = Geom:new{ w = rain_w, h = row_h }, rain },
                RightContainer:new{ dimen = Geom:new{ w = temp_w, h = row_h }, temps },
            })
        end
    end
    return g
end

--- Gráfico das próximas 24 horas (nil sem a previsão por hora).
function Panels.hourGraph(data, now, w, c)
    local Weather = require("repouso_weather")
    local pts, lo, hi = Weather.graphPoints(data, now or os.time(), 24)
    if #pts < 12 then return nil end
    local g = VerticalGroup:new{ align = "left" }
    local lf = regular(0.022)
    -- rótulo e legenda na mesma linha (cabe na 1ª página da janela)
    local head = sectionLabel(T("PRÓXIMAS 24 HORAS"), w, c)
    local legend = text(string.format(T("%s a %s · barras: chuva"), deg(lo), deg(hi)), lf, c.muted, math.floor(w * 0.5))
    table.insert(g, OverlapGroup:new{ dimen = Geom:new{ w = w, h = head:getSize().h }, head,
        RightContainer:new{ dimen = Geom:new{ w = w, h = head:getSize().h }, legend } })
    local col_w = math.floor(w / #pts)
    local temp_h = math.floor(w * 0.11)
    local rain_h = math.floor(w * 0.06)
    local dot = math.max(4, math.floor(col_w * 0.45))
    local cols = HorizontalGroup:new{ align = "top" }
    for _, p in ipairs(pts) do
        local y = math.floor((1 - p.t) * (temp_h - dot) + 0.5)
        local bh = math.floor(rain_h * math.max(0, math.min(100, p.pop)) / 100 + 0.5)
        local col = VerticalGroup:new{ align = "center",
            VerticalSpan:new{ width = y },
            LineWidget:new{ dimen = Geom:new{ w = dot, h = dot }, background = c.text },
            VerticalSpan:new{ width = temp_h - dot - y + Size.span.vertical_default },
            VerticalSpan:new{ width = rain_h - bh },
        }
        if bh > 0 then
            table.insert(col, LineWidget:new{ dimen = Geom:new{ w = math.max(2, col_w - 2), h = bh }, background = c.muted })
        end
        table.insert(col, LineWidget:new{ dimen = Geom:new{ w = col_w, h = Size.line.thin }, background = c.line })
        table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    table.insert(g, cols)
    -- horas embaixo, de 6 em 6
    local labels = HorizontalGroup:new{ align = "top" }
    local i = 1
    while i <= #pts do
        local span = math.min(6, #pts - i + 1)
        table.insert(labels, LeftContainer:new{ dimen = Geom:new{ w = col_w * span, h = math.floor(lf.size * 1.5) },
            text(os.date("%H", pts[i].time) .. "h", lf, c.muted, col_w * span) })
        i = i + 6
    end
    table.insert(g, labels)
    return g
end

function Panels.showWeather(plugin)
    local Weather = require("repouso_weather")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local data = Weather.load(plugin:icsDir())
    local sub = {}
    if plugin:getSetting("weather_city") then table.insert(sub, plugin:getSetting("weather_city")) end
    if data and data.fetched_at then table.insert(sub, T("atualizado ") .. os.date("%d-%m-%Y %H:%M", data.fetched_at)) end
    if data and data.source == "pirate" then table.insert(sub, "Pirate Weather") end
    local content = Panels.weatherContent(plugin, w, c, data)
    local popup
    popup = Popup:new{
        title = T("Clima"),
        subtitle = table.concat(sub, " · "),
        colors = c,
        pages = Popup.paginate(content, Popup.contentHeight(), w),
        buttons = {
            { text = T("Atualizar"), enabled = plugin:weatherConfigured(), close = true, callback = function()
                plugin:downloadInteractive(false, true, function() Panels.showWeather(plugin) end)
            end },
            { text = T("Fechar"), close = true, callback = function() end },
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
    local free_until = startOfDay(now) + 6 * 86400
    local next_free = startOfDay(now)
    local function freeDays(before)
        if opts and opts.single_day then return end
        while next_free < before and next_free <= free_until do
            local diff = dayDiff(next_free, now)
            local dt = os.date("*t", next_free)
            local name = diff == 0 and T("Hoje") or diff == 1 and T("Amanhã") or WEEKDAYS[dt.wday]:gsub("^%l", string.upper)
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default }) end
            table.insert(items, LeftContainer:new{ dimen = Geom:new{ w = w, h = math.floor(regular(0.026).size * 1.7) },
                text(name .. "  " .. os.date("%d-%m", next_free) .. T(" · sem eventos"), regular(0.026), c.muted, w) })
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
            local name = diff == 0 and T("Hoje") or diff == 1 and T("Amanhã") or WEEKDAYS[dt.wday]:gsub("^%l", string.upper)
            local head = HorizontalGroup:new{ align = "center",
                text(name, bold(0.03), c.text),
                text("  " .. os.date("%d-%m-%Y", day_t), regular(0.026), c.muted) }
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            table.insert(items, { widget = LeftContainer:new{
                dimen = Geom:new{ w = w, h = math.floor(bold(0.03).size * 1.9) }, head }, keep_with_next = true })
        end
        local tt
        if e.all_day then tt = T("Dia todo")
        elseif e.start <= now and e.finish > now then tt = T("Agora")
        else tt = os.date("%H:%M", e.start) end
        local meta = {}
        if not e.all_day and (e.finish or e.start) > e.start then table.insert(meta, T("até ") .. os.date("%H:%M", e.finish)) end
        if e.location and e.location ~= "" then table.insert(meta, e.location) end
        if tags and e.calendar then table.insert(meta, e.calendar) end
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ bgcolor = c.bg, text = e.summary or "", face = title_face, width = title_w, fgcolor = c.text } }
        if #meta > 0 then table.insert(right, text(table.concat(meta, " · "), meta_face, c.muted, title_w)) end
        local rh = right:getSize().h + Size.span.vertical_default * 2
        local row = HorizontalGroup:new{ align = "top",
            LeftContainer:new{ dimen = Geom:new{ w = time_w, h = math.floor(title_face.size * 1.35) }, text(tt, time_face, c.text) },
            VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
        }
        if on_tap then
            -- FrameContainer guarda a posição ao pintar: é a área do toque
            local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, row }
            box.tap_callback = function() on_tap(e) end
            row = box
        end
        table.insert(items, row)
    end
    freeDays(free_until + 1)
    return items
end

local MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
    "agosto", "setembro", "outubro", "novembro", "dezembro" }

--- Quando: "sexta-feira, 11 de dezembro · 22:30–23:30", "Dia todo · ...",
--- "11 a 13 de dezembro (dia todo)", "11/12 22:30 até 12/12 01:00".
function Panels.eventWhen(e)
    local long = DashboardView.formatLongDate(e.start)
    if e.all_day then
        local last = (e.finish or e.start) - 1
        if startOfDay(last) <= startOfDay(e.start) then return "Dia todo · " .. long end
        local a, b = os.date("*t", e.start), os.date("*t", last)
        if a.month == b.month and a.year == b.year then
            return string.format("%d a %d de %s (dia todo)", a.day, b.day, MONTHS[b.month])
        end
        return string.format("%d de %s a %d de %s (dia todo)", a.day, MONTHS[a.month], b.day, MONTHS[b.month])
    end
    local finish = e.finish or e.start
    if finish <= e.start then return long .. " · " .. os.date("%H:%M", e.start) end
    if startOfDay(finish - 1) == startOfDay(e.start) then
        return long .. " · " .. os.date("%H:%M", e.start) .. "–" .. os.date("%H:%M", finish)
    end
    return os.date("%d/%m %H:%M", e.start) .. " até " .. os.date("%d/%m %H:%M", finish)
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
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = e.summary or "(sem título)", face = bold(0.032), width = w, fgcolor = c.text })
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = Panels.eventWhen(e), face = regular(0.027), width = w, fgcolor = c.text })
    local meta = {}
    if e.location and e.location ~= "" then meta[#meta + 1] = "Local: " .. e.location end
    if e.is_holiday then meta[#meta + 1] = "Feriado nacional"
    elseif e.calendar and e.calendar ~= "" then meta[#meta + 1] = "Calendário: " .. e.calendar end
    for _, m in ipairs(meta) do
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = m, face = regular(0.025), width = w, fgcolor = c.muted })
    end
    local desc = Panels.cleanDescription(e.description)
    if desc then
        table.insert(items, hline(w, c))
        -- parágrafos separados: a paginação pode quebrar entre eles
        for para in (desc .. "\n\n"):gmatch("(.-)\n\n") do
            if para ~= "" then
                table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = para, face = regular(0.027), width = w, fgcolor = c.text })
                table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
            end
        end
    end
    return items
end

--- Abre um item da agenda: tarefa do Mindwtr → detalhes da tarefa; evento → janela do evento.
--- `page`: página da agenda para onde "‹ Agenda" volta.
function Panels.showEvent(plugin, e, page)
    local back = { text = T("‹ Agenda"), callback = function() Panels.showAgenda(plugin, page) end }
    if e.is_task and e.task then
        local _, fetched = require("repouso_mindwtr").load(plugin:icsDir())
        return Panels.showTaskDetails(plugin, e.task, fetched, back)
    end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup = Popup:new{
        title = e.is_holiday and "Feriado" or "Evento",
        subtitle = e.is_holiday and nil or e.calendar,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.eventDetailItems(w, c, e), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            local b = { { text = back.text, close = true, callback = back.callback } }
            b[#b + 1] = { text = T("Fechar"), close = true, callback = function() end }
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

function Panels.showAgenda(plugin, page, opts)
    opts = opts or {}
    local days = opts.days or 14
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local events = plugin:eventsBetween(now, startOfDay(now) + days * 86400)
    local popup
    popup = Popup:new{
        title = opts.title or "Agenda",
        subtitle = string.format("próximos %d dias · toque num item", days),
        colors = c,
        fixed = true, -- sempre do mesmo tamanho, em todas as páginas
        pages = Popup.paginate(Panels.agendaItems(plugin, w, c, events, now, function(e)
            local current = popup and popup.page
            UIManager:close(popup)
            Panels.showEvent(plugin, e, current)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            local b = {}
            if opts.back then
                table.insert(b, { text = opts.back.text, close = true, callback = opts.back.callback })
            elseif plugin.mindwtrConfigured and plugin:mindwtrConfigured() then
                table.insert(b, { text = T("Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end })
            end
            table.insert(b, { text = T("Atualizar"), close = true, callback = function()
                plugin:downloadInteractive("agenda", false, function() Panels.showAgenda(plugin) end)
            end })
            table.insert(b, { text = T("Fechar"), close = true, callback = function() end })
            return b
        end)(),
    }
    UIManager:show(popup)
    if page and page > 1 and popup.goPage then pcall(popup.goPage, popup, math.min(page, #popup.pages)) end
    return popup
end

---------------------------------------------------------------------------
-- Tarefas do Mindwtr (só leitura)
---------------------------------------------------------------------------
--- Itens da janela de tarefas. `sel` vem de Mindwtr.select (ou nil: sem dados).
function Panels.taskItems(w, c, sel, now, hint, on_tap)
    local Mindwtr = require("repouso_mindwtr")
    now = now or os.time()
    local items = {}
    local title_face, meta_face, mark_face = regular(0.029), regular(0.024), bold(0.028)
    local mark_w = text("★", mark_face, c.text):getSize().w + Size.span.horizontal_default * 2
    local title_w = w - mark_w
    if not sel then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = hint or "Ainda não há tarefas. Conecte o Wi-Fi e toque em Atualizar." })
        return items
    end
    local function row(mark, it)
        local meta = {}
        local due = Mindwtr.dueLabel(it, now)
        if due then table.insert(meta, due) end
        if it.project and it.project ~= "" then table.insert(meta, it.project) end
        if it.status == "waiting" then table.insert(meta, "aguardando") end
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = title_face, width = title_w, fgcolor = c.text } }
        if #meta > 0 then
            table.insert(right, text(table.concat(meta, " · "), it.overdue and bold(0.024) or meta_face,
                it.overdue and c.text or c.muted, title_w))
        end
        local rh = right:getSize().h + Size.span.vertical_default * 2
        local line = HorizontalGroup:new{ align = "top",
            LeftContainer:new{ dimen = Geom:new{ w = mark_w, h = math.floor(title_face.size * 1.35) }, text(mark, mark_face, c.text) },
            VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
        }
        -- FrameContainer guarda a posição ao pintar (dimen): é a área do toque
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, line }
        if on_tap then box.tap_callback = function() on_tap(it) end end
        table.insert(items, box)
    end
    local function section(label, list, mark)
        if #list == 0 then return end
        if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
        table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        for _, it in ipairs(list) do row(mark, it) end
    end
    section("FOCO", sel.focus, "★")
    section("PARA HOJE", sel.today, "•")
    section("PRÓXIMAS AÇÕES", sel.next, "›")
    if sel.list then section(sel.list_label or "TAREFAS", sel.list, "›") end
    if #items == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = "Nada em foco, para hoje ou nas próximas ações." })
    end
    return items
end

local STATUS_PT = { inbox = "Caixa de entrada", next = "Próxima ação", waiting = "Aguardando", someday = "Algum dia" }
local PRIORITY_PT = { low = "baixa", medium = "média", high = "alta", urgent = "urgente" }
local ENERGY_PT = { low = "pouca", medium = "média", high = "muita" }
local RECURRENCE_PT = { daily = "todo dia", weekly = "toda semana", monthly = "todo mês", yearly = "todo ano" }

local function estimatePt(v)
    local m = v and v:match("^custom:(%d+)$")
    if m then
        m = tonumber(m)
        return m >= 60 and string.format("%dh%02d", math.floor(m / 60), m % 60) or (m .. " min")
    end
    return v and (v:gsub("hr", " h"):gsub("min", " min"))
end

--- Itens da janela de detalhes de uma tarefa (`it` de Mindwtr.select, `d` de loadDetails).
function Panels.taskDetailItems(w, c, it, d, now)
    local Mindwtr = require("repouso_mindwtr")
    d = d or {}
    local items = {}
    local face, meta_face = regular(0.028), regular(0.025)
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = bold(0.032), width = w, fgcolor = c.text })
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    local meta = {}
    local function add(label, value) if value and value ~= "" then table.insert(meta, label .. ": " .. value) end end
    if it.focused then table.insert(meta, "★ Em foco hoje") end
    add("Situação", STATUS_PT[it.status] or it.status)
    if it.due then
        local due = os.date(it.due_has_time and "%d-%m-%Y %H:%M" or "%d-%m-%Y", it.due)
        add("Prazo", due .. (it.overdue and " (atrasada)" or ""))
    end
    local start, start_time = Mindwtr.parseDate(it.start)
    if start then add("Início", os.date(start_time and "%d-%m-%Y %H:%M" or "%d-%m-%Y", start)) end
    add("Projeto", it.project)
    add("Contextos", d.contexts)
    add("Etiquetas", d.tags)
    add("Local", d.location)
    add("Prioridade", d.priority and (PRIORITY_PT[d.priority] or d.priority))
    add("Energia", d.energy and (ENERGY_PT[d.energy] or d.energy))
    add("Tempo estimado", estimatePt(d.estimate))
    add("Responsável", d.assigned)
    add("Repete", d.recurrence and (RECURRENCE_PT[d.recurrence] or d.recurrence))
    for _, m in ipairs(meta) do
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = m, face = meta_face, width = w, fgcolor = c.muted })
    end
    if d.checklist then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        local done = 0
        for _, ch in ipairs(d.checklist) do if ch.done then done = done + 1 end end
        table.insert(items, { widget = sectionLabel(string.format("LISTA %d/%d", done, #d.checklist), w, c), keep_with_next = true })
        for _, ch in ipairs(d.checklist) do
            table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = face, width = w,
                fgcolor = ch.done and c.muted or c.text, text = (ch.done and "✓ " or "○ ") .. ch.title })
        end
    end
    if d.description then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(items, { widget = sectionLabel(T("DESCRIÇÃO"), w, c), keep_with_next = true })
        -- um bloco por parágrafo (e parágrafos longos em pedaços) para a paginação
        for raw in (d.description .. "\n"):gmatch("(.-)\n") do
            local para = raw
            if para:match("%S") then
                while #para > 700 do
                    local cut = para:find("%s", 600) or #para
                    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = para:sub(1, cut), face = face, width = w, fgcolor = c.text })
                    para = para:sub(cut + 1)
                end
                if para:match("%S") then
                    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = para, face = face, width = w, fgcolor = c.text })
                end
            end
        end
    end
    if not d.checklist and not d.description then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(items, text("Sem descrição nem lista.", meta_face, c.muted, w))
    end
    return items
end

function Panels.showTaskDetails(plugin, it, fetched, back)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local d = Mindwtr.loadDetails(plugin:icsDir(), it.order, fetched)
    local popup = Popup:new{
        title = T("Tarefa"),
        subtitle = "Mindwtr",
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskDetailItems(w, c, it, d, now), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            local b = {
                back and { text = back.text, close = true, callback = back.callback }
                    or { text = T("‹ Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end },
            }
            local pending = d and d.id and require("repouso_mwqueue").pending(plugin, d.id)
            if pending then
                -- 5.2: já tem uma mudança esperando o Wi-Fi
                table.insert(b, { text = pending == "complete" and T("Feita: esperando o Wi-Fi") or T("Amanhã: esperando o Wi-Fi"),
                    enabled = false, callback = function() end })
            elseif d and d.id and plugin.mindwtrConfigured and plugin:mindwtrConfigured() then
                table.insert(b, { text = T("Feita ✓"), close = true, callback = function()
                    Panels.confirmTaskDone(plugin, it, d.id)
                end })
                table.insert(b, { text = T("Amanhã"), close = true, callback = function()
                    Panels.confirmTaskPostpone(plugin, it, d.id)
                end })
            else
                table.insert(b, { text = T("Fechar"), close = true, callback = function() end })
            end
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

--- Marca a tarefa como feita no Mindwtr (pergunta antes; liga o Wi-Fi se preciso).
--- Grava uma mudança no Mindwtr (liga o Wi-Fi se preciso): `write(dir,
--- url, user, pass)` devolve true ou nil, motivo. Mostra o resultado,
--- redesenha o painel e volta para as tarefas.
function Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text, queued)
    local InfoMessage = require("ui/widget/infomessage")
    -- 5.2: sem Wi-Fi, dá para deixar na fila e enviar quando conectar
    local okw, NM = pcall(require, "ui/network/manager")
    local online = okw and NM.isConnected and NM:isConnected()
    if queued and not online then
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = T("Sem Wi-Fi agora. Enviar ao Mindwtr quando o Wi-Fi conectar, ou ligar o Wi-Fi já?"),
            ok_text = T("Enviar depois"),
            cancel_text = T("Ligar Wi-Fi"),
            dismissable = false,
            ok_callback = require("repouso_safe").later("Mindwtr: fila", function()
                local ok, err = require("repouso_mwqueue").push(plugin, queued.op, queued.id, queued.title)
                require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "na fila" or tostring(err)))
                UIManager:show(InfoMessage:new{ timeout = ok and 4 or 6,
                    text = ok and T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.") or (fail_text .. tostring(err)) })
                Panels.showTasks(plugin)
            end),
            cancel_callback = require("repouso_safe").later("Mindwtr: ligar Wi-Fi", function()
                Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text)
            end),
        })
        return
    end
    local run = function()
        local msg = InfoMessage:new{ text = T("Gravando no Mindwtr…") }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local url, user, pass = plugin:mindwtrSource()
        local okc, ok, err = pcall(write, plugin:icsDir(), url, user, pass)
        UIManager:close(msg)
        if not okc then ok, err = nil, tostring(ok) end
        require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "ok" or tostring(err)))
        UIManager:show(InfoMessage:new{ text = ok and ok_text or (fail_text .. tostring(err)), timeout = ok and 3 or 6 })
        if ok and plugin.standby_screen and plugin.standby_screen.render then
            pcall(plugin.standby_screen.render, plugin.standby_screen)
            UIManager:setDirty(plugin.standby_screen, "ui")
        end
        Panels.showTasks(plugin)
    end
    local okn, NetworkMgr = pcall(require, "ui/network/manager")
    local Safe = require("repouso_safe")
    if okn and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap(label, run))
    else Safe.call(label, run) end
end

function Panels.confirmTaskDone(plugin, it, id)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Marcar como feita no Mindwtr?") .. "\n\n" .. tostring(it.title or ""),
        ok_text = T("Feita"),
        ok_callback = require("repouso_safe").later("marcar como feita", function()
            Panels.mindwtrWrite(plugin, "marcar como feita", function(dir, url, user, pass)
                return require("repouso_mindwtr").complete(dir, url, user, pass, id)
            end, T("Feita! A tarefa sai da lista e o Mindwtr recebe na próxima sincronização."), T("Não deu para marcar: "),
                { op = "complete", id = id, title = it.title })
        end),
    })
end

function Panels.confirmTaskPostpone(plugin, it, id)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Adiar para amanhã no Mindwtr?") .. "\n\n" .. tostring(it.title or ""),
        ok_text = T("Amanhã"),
        ok_callback = require("repouso_safe").later("adiar para amanhã", function()
            Panels.mindwtrWrite(plugin, "adiar para amanhã", function(dir, url, user, pass)
                return require("repouso_mindwtr").postpone(dir, url, user, pass, id)
            end, T("Adiada para amanhã. O Mindwtr recebe na próxima sincronização."), T("Não deu para adiar: "),
                { op = "postpone", id = id, title = it.title })
        end),
    })
end

--- Nova tarefa na Caixa de entrada do Mindwtr, pelo teclado.
function Panels.newTaskDialog(plugin)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Nova tarefa"),
        input = "",
        input_hint = T("O que precisa ser feito?"),
        description = T("Vai para a Caixa de entrada do Mindwtr."),
        buttons = Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Adicionar"), is_enter_default = true, callback = function()
                local title = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                if title == "" then return end
                Panels.mindwtrWrite(plugin, "nova tarefa", function(dir, url, user, pass)
                    return require("repouso_mindwtr").add(dir, url, user, pass, title)
                end, T("Tarefa adicionada à Caixa de entrada."), T("Não deu para adicionar: "),
                    { op = "add", title = title })
            end },
        }}, "Janela nova tarefa"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

function Panels.showTasks(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local tasks, fetched = Mindwtr.load(plugin:icsDir())
    local sel = tasks and Mindwtr.select(tasks, now) or nil
    local hint
    if not plugin:mindwtrConfigured() then
        hint = "Escolha o servidor do Mindwtr em Repouso › Agenda e tarefas › Tarefas (Mindwtr)."
    elseif plugin.diag and plugin.diag.mindwtr_error then
        hint = "Erro na última atualização: " .. plugin.diag.mindwtr_error
    end
    local sub = "Mindwtr"
    local popup
    if fetched then sub = sub .. " · atualizado " .. os.date("%d-%m-%Y %H:%M", fetched) end
    local waiting = #require("repouso_mwqueue").list(plugin)
    if waiting > 0 then sub = sub .. " · " .. string.format(T("%d esperando o Wi-Fi"), waiting) end
    popup = Popup:new{
        title = T("Tarefas"),
        subtitle = sub,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, sel, now, hint, function(it)
            UIManager:close(popup)
            Panels.showTaskDetails(plugin, it, fetched)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("+ Nova"), close = true, enabled = plugin:mindwtrConfigured() and true or false,
                callback = function() Panels.newTaskDialog(plugin) end },
            { text = T("Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
            { text = T("Agenda"), close = true, callback = function() Panels.showAgenda(plugin) end },
            { text = T("Atualizar"), close = true, callback = function()
                plugin:downloadInteractive("mindwtr", false, function() Panels.showTasks(plugin) end)
            end },
        },
    }
    UIManager:show(popup)
    return popup
end

-- Barra de progresso: parte cheia (texto) e o resto (filete)
--- Barra de progresso; `mark` (0..1) desenha um risco vertical (a meta).
local function bar(w, frac, c, mark)
    frac = math.max(0, math.min(1, frac or 0))
    local full = math.floor(w * frac + 0.5)
    local h = math.max(Size.line.thick or 2, Screen:scaleBySize(6))
    local tick_w = math.max(2, Screen:scaleBySize(2))
    local tick_h = h * 3
    local tick_x = mark and math.max(0, math.min(w - tick_w, math.floor(w * mark + 0.5) - math.floor(tick_w / 2)))
    local g = HorizontalGroup:new{ align = "center" }
    local function seg(x0, x1)
        local len = x1 - x0
        if len <= 0 then return end
        local filled = math.max(0, math.min(len, full - x0))
        if filled > 0 then table.insert(g, LineWidget:new{ dimen = Geom:new{ w = filled, h = h }, background = c.text }) end
        if len - filled > 0 then
            table.insert(g, CenterContainer:new{ dimen = Geom:new{ w = len - filled, h = mark and tick_h or h },
                LineWidget:new{ dimen = Geom:new{ w = len - filled, h = Size.line.thin }, background = c.line } })
        end
    end
    if tick_x then
        seg(0, tick_x)
        table.insert(g, LineWidget:new{ dimen = Geom:new{ w = tick_w, h = tick_h }, background = c.text })
        seg(tick_x + tick_w, w)
    else
        seg(0, w)
    end
    return g
end
Panels.bar = bar

--- Itens da janela de projetos: nome, "4 de 9 feitas" e barra; toque abre as tarefas.
function Panels.projectItems(w, c, list, on_tap)
    local items = {}
    if not list or #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = "Nenhum projeto ativo. Os projetos aparecem depois de atualizar as tarefas com Wi-Fi." })
        return items
    end
    local tf, mf = bold(0.028), regular(0.024)
    local Mindwtr = require("repouso_mindwtr")
    local function ctxText(contexts, max)
        local parts = {}
        for _, x in ipairs(Mindwtr.contextList(contexts)) do
            if #parts >= (max or 6) then break end
            parts[#parts + 1] = x.name .. " " .. x.n
        end
        return #parts > 0 and table.concat(parts, " · ") or nil
    end
    -- total de tarefas abertas por contexto, somando os projetos
    local all = {}
    for _, e in ipairs(list) do
        for name, n in pairs(e.contexts or {}) do all[name] = (all[name] or 0) + n end
    end
    local all_txt = ctxText(all, 8)
    if all_txt then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.024), width = w, fgcolor = c.muted,
            text = "Contextos: " .. all_txt })
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    end
    for _, e in ipairs(list) do
        local count = e.total > 0 and string.format("%d de %d feitas", e.done, e.total) or "sem tarefas"
        local right = text(count, mf, c.muted)
        local title = text(e.title, tf, c.text, w - right:getSize().w - Size.span.horizontal_default * 2)
        local head = HorizontalGroup:new{ align = "center", title,
            HorizontalSpan:new{ width = math.max(0, w - title:getSize().w - right:getSize().w) }, right }
        local g = VerticalGroup:new{ align = "left", head,
            VerticalSpan:new{ width = Size.span.vertical_default },
            bar(w, e.total > 0 and e.done / e.total or 0, c) }
        local cx = ctxText(e.contexts, 5)
        if cx then
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(g, text(cx, regular(0.022), c.muted, w))
        end
        local dl, late = Mindwtr.deadlineText(e.due, os.time())
        if dl then
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(g, text("Prazo " .. os.date("%d-%m", Mindwtr.parseDate(e.due)) .. " · " .. dl,
                late and bold(0.022) or regular(0.022), late and c.text or c.muted, w))
        end
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, g }
        if on_tap then box.tap_callback = function() on_tap(e) end end
        table.insert(items, box)
    end
    return items
end

function Panels.showProjects(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = Mindwtr.loadProjects(plugin:icsDir())
    local popup
    popup = Popup:new{
        title = T("Projetos"),
        subtitle = "Mindwtr · " .. (#list == 1 and "1 ativo" or (#list .. " ativos")),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.projectItems(w, c, list, function(e)
            UIManager:close(popup)
            Panels.showProject(plugin, e)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

function Panels.showProject(plugin, e)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local tasks, fetched = Mindwtr.load(plugin:icsDir())
    local sel = { focus = {}, today = {}, next = {}, list = Mindwtr.projectTasks(tasks, e.title, now), list_label = "A FAZER" }
    local popup
    popup = Popup:new{
        title = e.title,
        subtitle = e.total > 0 and string.format("%d de %d feitas", e.done, e.total) or "Mindwtr",
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, sel, now, nil, function(it)
            UIManager:close(popup)
            Panels.showTaskDetails(plugin, it, fetched)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Leitura da semana (estatísticas do KOReader)
---------------------------------------------------------------------------
function Panels.readingWeekItems(w, c, week, goal_min, finished)
    local Stats = require("repouso_extras").Stats
    local items = {}
    if not week then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = "Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco." })
        return items
    end
    local total = week.total or 0
    local summary = total > 0 and (Stats.formatDuration(total) .. " na semana · média "
        .. Stats.formatDuration(math.floor(total / 7)) .. " por dia") or "Nenhuma leitura nos últimos 7 dias."
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = bold(0.028), width = w, fgcolor = c.text, text = summary })
    goal_min = tonumber(goal_min) or 0
    if goal_min > 0 then
        local hit = 0
        for _, d in ipairs(week.days) do if d.secs >= goal_min * 60 then hit = hit + 1 end end
        table.insert(items, text(string.format("meta de %d min cumprida em %d de 7 dias", goal_min, hit), regular(0.024), c.muted, w))
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    local lf, vf = regular(0.026), regular(0.024)
    local label_w = math.max(text("sáb 30", lf, c.text):getSize().w, text("hoje", bold(0.026), c.text):getSize().w)
        + Size.span.horizontal_default * 3
    local val_w = text("10 h 59 min", vf, c.text):getSize().w + Size.span.horizontal_default
    local bar_w = w - label_w - val_w
    local best = math.max(week.best or 0, goal_min * 60, 1)
    local today = os.date("%Y%m%d")
    for _, d in ipairs(week.days) do
        local t = os.date("*t", d.day)
        local is_today = os.date("%Y%m%d", d.day) == today
        local label = is_today and "hoje" or (WD_SHORT[t.wday] .. " " .. t.day)
        local h = math.floor(lf.size * 1.9)
        table.insert(items, HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = label_w, h = h }, text(label, is_today and bold(0.026) or lf, c.text) },
            LeftContainer:new{ dimen = Geom:new{ w = bar_w, h = h },
                bar(bar_w, d.secs / best, c, goal_min > 0 and goal_min * 60 / best or nil) },
            RightContainer:new{ dimen = Geom:new{ w = val_w, h = h },
                text(d.secs > 0 and Stats.formatDuration(d.secs) or "—", vf, d.secs > 0 and c.text or c.muted) },
        })
    end
    if goal_min > 0 then
        table.insert(items, text("o risco marca a meta do dia", regular(0.022), c.muted, w))
    end
    if finished and #finished > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(items, text(#finished == 1 and "1 livro terminado este mês" or (#finished .. " livros terminados este mês"),
            bold(0.026), c.text, w))
        for i, title in ipairs(finished) do
            if i > 8 then
                table.insert(items, text(string.format("e mais %d", #finished - 8), regular(0.024), c.muted, w))
                break
            end
            table.insert(items, text("· " .. title, regular(0.024), c.text, w))
        end
    end
    return items
end

function Panels.showReadingWeek(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, week = pcall(Stats.week)
    local okf, finished = pcall(function() return require("repouso_bookadvisor").finishedThisMonth(os.time()) end)
    local popup = Popup:new{
        title = T("Leitura da semana"),
        subtitle = T("últimos 7 dias"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.readingWeekItems(w, c, ok and week or nil,
            plugin:getSetting("show_stats") and plugin:getSetting("daily_goal_min") or 0,
            okf and finished or nil), Popup.fixedBodyHeight(), w, true),
        buttons = { { text = T("Fechar"), close = true, callback = function() end } },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Cartões de leitura: cada um abre a sua janela
---------------------------------------------------------------------------
--- Números grandes lado a lado, com a legenda embaixo (como os cartões do painel).
-- tiles = { { value = "39 min", label = "lido hoje" }, ... }
function Panels.statTiles(w, c, tiles)
    local n = math.max(1, #tiles)
    local col = math.floor(w / n)
    local vf, lf = bold(0.040), regular(0.022)
    local cells = {}
    for _, t in ipairs(tiles) do
        local vh = math.floor(vf.size * 1.45)
        local lh = math.floor(lf.size * 1.5)
        cells[#cells + 1] = VerticalGroup:new{ align = "left",
            LeftContainer:new{ dimen = Geom:new{ w = col, h = vh }, text(t.value or "—", vf, c.text, col - 6) },
            LeftContainer:new{ dimen = Geom:new{ w = col, h = lh }, text(t.label or "", lf, c.muted, col - 6) },
        }
    end
    return HorizontalGroup:new(cells)
end

local function hm(t) return os.date("%H:%M", t) end

--- Itens da janela "Leitura de hoje".
function Panels.readingTodayItems(w, c, today, goal_min, streak)
    local Stats = require("repouso_extras").Stats
    local items = {}
    if not today then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco.") })
        return items
    end
    local total = today.total or 0
    table.insert(items, Panels.statTiles(w, c, {
        { value = total > 0 and Stats.formatDuration(total) or "0 min", label = T("lido hoje") },
        { value = tostring(today.pages or 0), label = (today.pages == 1) and T("página") or T("páginas") },
        { value = tostring(streak or 0), label = (streak == 1) and T("dia seguido") or T("dias seguidos") },
    }))
    goal_min = tonumber(goal_min) or 0
    if goal_min > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        local done = total >= goal_min * 60
        local left = math.max(0, goal_min * 60 - total)
        table.insert(items, text(done and string.format(T("Meta de %d min cumprida"), goal_min)
            or string.format(T("Faltam %s para a meta de %d min"), Stats.formatDuration(left), goal_min),
            bold(0.024), c.text, w))
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(items, bar(w, total / (goal_min * 60), c))
    end
    if today.first and today.last and total > 0 then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(items, text(string.format(T("primeira leitura às %s · última às %s"), hm(today.first), hm(today.last)),
            regular(0.022), c.muted, w))
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    if #(today.books or {}) == 0 then
        table.insert(items, text(T("Nenhum livro aberto hoje ainda."), regular(0.026), c.muted, w))
        return items
    end
    table.insert(items, text(DashboardView.upper(T("Livros de hoje")), bold(0.022), c.muted, w))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    local tf, mf = bold(0.026), regular(0.022)
    for _, b in ipairs(today.books) do
        local meta = Stats.formatDuration(b.secs or 0)
        if (b.pages or 0) > 0 then
            meta = meta .. " · " .. string.format((b.pages == 1) and T("%d página") or T("%d páginas"), b.pages)
        end
        table.insert(items, text(b.title, tf, c.text, w))
        table.insert(items, text(b.authors and b.authors ~= "" and (b.authors:gsub("\n.*", "") .. " · " .. meta) or meta,
            mf, c.muted, w))
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    end
    return items
end

function Panels.showReadingToday(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, today = pcall(Stats.today)
    local okg, st = pcall(Stats.get, { cards = true })
    local popup = Popup:new{
        title = T("Leitura de hoje"),
        subtitle = (function()
            local t = os.date("*t")
            return string.format("%s, %d/%02d", T(WEEKDAYS[t.wday]), t.day, t.month)
        end)(),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.readingTodayItems(w, c, ok and today or nil,
            plugin:getSetting("show_stats") and plugin:getSetting("daily_goal_min") or 0,
            okg and st and st.streak or 0), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Semana"), callback = function() Panels.showReadingWeek(plugin) end, close = true },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

--- Itens da janela "Sequência": números e as últimas 5 semanas em pontos.
function Panels.streakItems(w, c, info, now)
    local Stats = require("repouso_extras").Stats
    now = now or os.time()
    local items = {}
    if not info then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Sem estatísticas: ative o plugin Estatísticas do KOReader e leia um pouco.") })
        return items
    end
    local function days(nn) return nn == 1 and T("1 dia") or string.format(T("%d dias"), nn) end
    table.insert(items, Panels.statTiles(w, c, {
        { value = days(info.current or 0), label = T("sequência atual") },
        { value = days(info.best or 0), label = T("a maior") },
        { value = string.format("%d/30", info.last30 or 0), label = T("dias com leitura") },
    }))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    table.insert(items, text(DashboardView.upper(T("Últimas 5 semanas")), bold(0.022), c.muted, w))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    -- grade de 7 colunas (dom a sáb), a última linha termina na semana de hoje
    local col = math.floor(w / 7)
    local hf = bold(0.020)
    local head = {}
    for _, l in ipairs({ "D", "S", "T", "Q", "Q", "S", "S" }) do
        head[#head + 1] = CenterContainer:new{ dimen = Geom:new{ w = col, h = math.floor(hf.size * 1.8) }, text(T(l), hf, c.muted) }
    end
    table.insert(items, HorizontalGroup:new(head))
    local today0 = startOfDay(now) + 12 * 3600
    local wday = tonumber(os.date("%w", today0))
    local start = today0 - (wday + 28) * 86400
    local dot = math.max(8, math.floor(col * 0.42))
    local cell_h = math.floor(dot * 1.7)
    for wk = 0, 4 do
        local cells = {}
        for d = 0, 6 do
            local t = start + (wk * 7 + d) * 86400
            local inner
            if t > today0 + 3600 then
                inner = HorizontalSpan:new{ width = 1 } -- dias ainda por vir
            else
                local read = info.days[Stats.dayKey(t)] == true
                local is_today = math.abs(t - today0) < 3600
                inner = DashboardView.pill(dot, dot, read and c.text or c.line)
                if is_today then
                    inner = FrameContainer:new{ bordersize = math.max(1, Size.border.thin), color = c.text, padding = 2,
                        margin = 0, radius = math.floor(dot / 2) + 3, background = c.bg, inner }
                end
            end
            cells[#cells + 1] = CenterContainer:new{ dimen = Geom:new{ w = col, h = cell_h }, inner }
        end
        table.insert(items, HorizontalGroup:new(cells))
    end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(items, text(T("ponto cheio = dia com leitura · contorno = hoje"), regular(0.020), c.muted, w))
    return items
end

function Panels.showStreak(plugin)
    local Stats = require("repouso_extras").Stats
    local c = colors(plugin)
    local w = Popup.contentWidth()
    pcall(Stats.get, { cards = true }) -- garante os dias com leitura em memória
    local ok, info = pcall(Stats.streaks)
    local popup = Popup:new{
        title = T("Sequência"),
        subtitle = T("dias seguidos com leitura"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.streakItems(w, c, ok and info or nil), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Semana"), callback = function() Panels.showReadingWeek(plugin) end, close = true },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- O mês num calendário pequeno (toque no relógio)
---------------------------------------------------------------------------
--- Dados do mês `offset` (0 = este): { year, month, first, days, first_wday, marks = { [dia] = n } }.
function Panels.monthData(events, now, offset)
    local t = os.date("*t", now)
    local y, m = t.year, t.month + (offset or 0)
    while m > 12 do m = m - 12; y = y + 1 end
    while m < 1 do m = m + 12; y = y - 1 end
    local first = os.time{ year = y, month = m, day = 1, hour = 12 }
    local days = tonumber(os.date("*t", os.time{ year = y, month = m + 1, day = 0, hour = 12 }).day)
    local marks = {}
    for _, e in ipairs(events or {}) do
        -- cada dia que o evento ocupa (eventos de vários dias marcam todos)
        local last = math.max(e.finish or e.start, e.start + 1) - 1
        local d = os.date("*t", e.start)
        d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
        for _ = 1, 40 do
            local tt = os.time(d)
            if startOfDay(tt) > last then break end
            if d.year == y and d.month == m then marks[d.day] = (marks[d.day] or 0) + 1 end
            d = os.date("*t", tt + 86400)
            d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
        end
    end
    return { year = y, month = m, first = first, days = days,
        first_wday = tonumber(os.date("%w", first)), marks = marks,
        today = (t.year == y and t.month == m) and t.day or nil,
        title = (MONTHS[m]:gsub("^%l", string.upper)) .. " " .. y }
end

function Panels.monthItems(w, c, md, on_day)
    local items = {}
    local col = math.floor(w / 7)
    local hf, df, bf = bold(0.022), regular(0.028), bold(0.028)
    local cell_h = math.floor(df.size * 2.4)
    local head = HorizontalGroup:new{ align = "center" }
    for _, l in ipairs({ "D", "S", "T", "Q", "Q", "S", "S" }) do
        table.insert(head, CenterContainer:new{ dimen = Geom:new{ w = col, h = math.floor(hf.size * 2) }, text(l, hf, c.muted) })
    end
    table.insert(items, head)
    local row = HorizontalGroup:new{ align = "center" }
    for _ = 1, md.first_wday do table.insert(row, HorizontalSpan:new{ width = col }) end
    local filled = md.first_wday
    for day = 1, md.days do
        local has = md.marks[day]
        local past = md.today and day < md.today
        local is_today = md.today == day
        local num = text(tostring(day), (has or is_today) and bf or df,
            is_today and c.bg or (past and c.muted or c.text))
        local dot = text(has and "•" or " ", bf, is_today and c.bg or c.text)
        local inner = VerticalGroup:new{ align = "center", num,
            CenterContainer:new{ dimen = Geom:new{ w = col, h = math.floor(dot:getSize().h * 0.6) }, dot } }
        local cell = CenterContainer:new{ dimen = Geom:new{ w = col, h = cell_h }, inner }
        if is_today then
            cell = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.text,
                radius = Size.radius.default, cell }
        end
        if has and on_day then
            table.insert(row, TapRow:new{ callback = function() on_day(day) end, cell })
        else
            table.insert(row, cell)
        end
        filled = filled + 1
        if filled % 7 == 0 then
            table.insert(items, row)
            row = HorizontalGroup:new{ align = "center" }
        end
    end
    if filled % 7 ~= 0 then table.insert(items, row) end
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = "• dias com evento (de hoje em diante) · toque num dia para ver",
        face = regular(0.022), width = w, fgcolor = c.muted })
    return items
end

function Panels.showMonth(plugin, offset)
    offset = math.max(0, math.min(12, offset or 0))
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local md0 = Panels.monthData({}, now, offset)
    local from = math.max(startOfDay(now), startOfDay(md0.first))
    local to = os.time{ year = md0.year, month = md0.month + 1, day = 1, hour = 0 } - 1
    local events = {}
    if to > from then
        local ok, ev = pcall(plugin.eventsBetween, plugin, from, to)
        if ok and ev then events = ev end
    end
    local md = Panels.monthData(events, now, offset)
    local popup
    popup = Popup:new{
        title = md.title,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.monthItems(w, c, md, function(day)
            UIManager:close(popup)
            local d0 = os.time{ year = md.year, month = md.month, day = day, hour = 0 }
            local list = {}
            for _, e in ipairs(events) do
                if e.start < d0 + 86400 and math.max(e.finish or e.start, e.start + 1) > d0 then list[#list + 1] = e end
            end
            local p2 = Popup:new{
                title = DashboardView.formatLongDate(d0 + 12 * 3600), colors = c, fixed = true,
                pages = Popup.paginate(Panels.agendaItems(plugin, w, c, list, now, nil, { single_day = true }), Popup.fixedBodyHeight(), w, true),
                buttons = {
                    { text = "‹ " .. md.title, close = true, callback = function() Panels.showMonth(plugin, offset) end },
                    { text = T("Fechar"), close = true, callback = function() end },
                },
            }
            UIManager:show(p2)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = (function()
            local b = {}
            if offset > 0 then b[#b + 1] = { text = T("‹ Anterior"), close = true, callback = function() Panels.showMonth(plugin, offset - 1) end } end
            if offset < 12 then b[#b + 1] = { text = T("Próximo ›"), close = true, callback = function() Panels.showMonth(plugin, offset + 1) end } end
            -- os 7 dias em lista, sem tocar dia por dia
            b[#b + 1] = { text = T("Semana"), close = true, callback = function()
                Panels.showAgenda(plugin, nil, { days = 7, title = T("Semana"),
                    back = { text = T("‹ Mês"), callback = function() Panels.showMonth(plugin, offset) end } })
            end }
            b[#b + 1] = { text = T("Fechar"), close = true, callback = function() end }
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Resumo da manhã: o dia em letras grandes
---------------------------------------------------------------------------
function Panels.morningItems(w, c, data)
    local items = {}
    local big, mid = bold(0.034), regular(0.031)
    local function para(t, f, color)
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = t, face = f, width = w, fgcolor = color or c.text })
    end
    table.insert(items, sectionLabel(T("HOJE"), w, c))
    if #(data.events or {}) == 0 then
        para("Dia livre: nenhum evento hoje.", mid, c.muted)
    end
    for i, e in ipairs(data.events or {}) do
        if i > 8 then para(string.format("… e mais %d", #data.events - 8), mid, c.muted) break end
        local when = e.all_day and "Dia todo" or os.date("%H:%M", e.start)
        para(when .. "  " .. (e.summary or ""), mid)
    end
    if #(data.tasks or {}) > 0 then
        table.insert(items, hline(w, c))
        table.insert(items, sectionLabel(T("TAREFAS"), w, c))
        for i, it in ipairs(data.tasks) do
            if i > 6 then para(string.format("… e mais %d", #data.tasks - 6), mid, c.muted) break end
            para((it.overdue and "! " or "• ") .. (it.title or ""), mid)
        end
    end
    local d = data.today
    if d or data.rain then
        table.insert(items, hline(w, c))
        table.insert(items, sectionLabel(T("TEMPO"), w, c))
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
        buttons = { { text = T("Fechar"), close = true, callback = function() end } },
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
    table.insert(g, TextBoxWidget:new{ bgcolor = c.bg, text = info.title or "", face = bold(0.034), width = w, fgcolor = c.text })
    if info.author and info.author ~= "" then
        table.insert(g, text(info.author, regular(0.028), c.muted, w))
    end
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
    if info.quote then
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(g, sectionLabel(T("ÚLTIMO GRIFO"), w, c))
        table.insert(g, quoteBlock(info.quote, regular(0.026), w, c, 6))
    end
    return g
end

--- Janela do livro. is_current: o livro em leitura (sem "não sugerir").
function Panels.showBook(plugin, file, is_current, on_change)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local info = Panels.bookInfo(file)
    local buttons = {
        { text = T("Abrir"), close = true, callback = function()
            if plugin.standby_screen then
                plugin.standby_screen._skip_full_refresh = true
                UIManager:close(plugin.standby_screen)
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
    local okn, note_dir = pcall(function() return require("repouso_notes").dir() end)
    if okn and note_dir then
        table.insert(buttons, { text = T("Nota"), close = true, callback = function()
            Panels.showBookNote(plugin, file)
        end })
    else
        -- com "Nota" a linha já tem botões demais: fecha-se pelo × ou tocando fora
        table.insert(buttons, { text = T("Fechar"), close = true, callback = function() end })
    end
    local popup = Popup:new{
        title = is_current and "Lendo agora" or "Próxima leitura",
        colors = c,
        pages = Popup.paginate({ Panels.bookContent(w, c, info) }, Popup.contentHeight(), w),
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
        tiles[#tiles + 1] = { value = "★ " .. note.special, label = note.special == 1 and T("favorito") or T("favoritos") }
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
        table.insert(items, { widget = sectionLabel(DashboardView.upper(sec.title ~= "" and sec.title or T("Grifos")), w, c),
            keep_with_next = true })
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
            UIManager:show(InfoMessage:new{ timeout = 4, text = Notes.dir()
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
        buttons = { { text = T("Fechar"), close = true, callback = function() end } },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Notícias (RSS): manchetes guardadas, detalhe e escolha dos grupos
---------------------------------------------------------------------------
--- Itens da lista de notícias. hint: texto quando não há o que mostrar.
function Panels.newsItems(w, c, data, now, hint, on_tap)
    local RSS = require("repouso_rss")
    local items = {}
    local tf, mf = regular(0.026), regular(0.022)
    local list = data and data.items or {}
    if #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = hint or T("Ainda sem notícias. Conecte o Wi-Fi e toque em Atualizar."),
            face = regular(0.026), width = w, fgcolor = c.muted })
        return items
    end
    local last_day
    for _, it in ipairs(list) do
        local day = it.time and os.date("%Y-%m-%d", it.time) or "?"
        if day ~= last_day then
            last_day = day
            local label
            if not it.time then label = T("SEM DATA")
            elseif day == os.date("%Y-%m-%d", now) then label = T("HOJE")
            elseif day == os.date("%Y-%m-%d", now - 86400) then label = T("ONTEM")
            else label = os.date("%d-%m-%Y", it.time) end
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        end
        -- já lida: título mais claro e "✓" antes do feed
        local g = VerticalGroup:new{ align = "left", cappedBox(it.title, tf, w, it.read and c.muted or c.text, c.bg, 3) }
        local first = (it.read and "✓ " or "") .. (it.feed or "")
        local meta = first ~= "" and { first } or {}
        local ago = it.time and (it.time > now - 86400 and RSS.ago(it.time, now) or os.date("%H:%M", it.time))
        if ago then table.insert(meta, ago) end
        table.insert(g, text(table.concat(meta, " · "), mf, c.muted, w))
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default * 2 })
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, g }
        if on_tap then box.tap_callback = function() on_tap(it) end end
        table.insert(items, box)
    end
    return items
end

--- Notícias dos grupos escolhidos agora, na ordem da lista (nil sem dados).
--- Cada item ganha `read` (já aberta).
function Panels.newsShown(plugin)
    local RSS = require("repouso_rss")
    local data = RSS.load(plugin:icsDir())
    if not data then return nil end
    local chosen = plugin:getSetting("news_groups")
    local want = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do want[t] = true end
    local read = Panels.newsReadSet(plugin)
    local shown = { fetched_at = data.fetched_at, items = {} }
    for _, it in ipairs(data.items or {}) do
        if want[it.group] then
            it.read = read[RSS.newsKey(it)] or nil
            table.insert(shown.items, it)
        end
    end
    return shown
end

--- Notícias já abertas (guardadas nas configurações, as 50 mais recentes).
Panels.NEWS_READ_MAX = 50
function Panels.newsReadSet(plugin)
    local set = {}
    local list = plugin and plugin:getSetting("news_read")
    for _, k in ipairs(type(list) == "table" and list or {}) do set[k] = true end
    return set
end

function Panels.markNewsRead(plugin, it)
    local key = require("repouso_rss").newsKey(it)
    if key == "" then return false end
    local cur = plugin:getSetting("news_read")
    local list = {}
    for _, k in ipairs(type(cur) == "table" and cur or {}) do
        if k == key then return false end
        list[#list + 1] = k
    end
    list[#list + 1] = key
    while #list > Panels.NEWS_READ_MAX do table.remove(list, 1) end
    plugin:setSetting("news_read", list)
    it.read = true
    return true
end

function Panels.showNews(plugin)
    local RSS = require("repouso_rss")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local groups, source = RSS.groups(plugin:icsDir())
    -- só as manchetes dos grupos escolhidos agora
    local shown = Panels.newsShown(plugin)
    local hint
    if #groups == 0 then
        hint = T("Nenhum feed encontrado. As notícias usam a lista do plugin RSS Reader (os feeds locais dele) ou o arquivo repouso/feeds.txt, com uma URL por linha.")
    elseif not plugin:newsConfigured() then
        hint = T("Escolha em Grupos quais grupos de feeds aparecem aqui.")
    elseif plugin.diag and plugin.diag.news_error and not (shown and #shown.items > 0) then
        hint = T("Erro na última atualização: ") .. plugin.diag.news_error
    end
    local sub = source == "rssreader" and "RSS Reader" or "RSS"
    if shown and shown.fetched_at and shown.fetched_at > 0 then
        sub = sub .. " · " .. T("atualizado") .. " " .. os.date("%d-%m %H:%M", shown.fetched_at)
    end
    local popup
    popup = Popup:new{
        title = T("Notícias"),
        subtitle = sub,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.newsItems(w, c, shown, now, hint, function(it)
            UIManager:close(popup)
            Panels.showNewsItem(plugin, it)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Grupos"), close = true, enabled = #groups > 0, callback = function() Panels.showNewsGroups(plugin) end },
            { text = T("Atualizar"), close = true, enabled = plugin:newsConfigured(), callback = function()
                plugin:refreshNewsInteractive(function() Panels.showNews(plugin) end)
            end },
            { text = T("Salvas"), close = true, callback = function() Panels.showSaved(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

--- 5.3: comentário ao salvar uma notícia (pode ficar em branco).
function Panels.saveCommentDialog(done)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Salvar notícia"),
        input = "",
        input_hint = T("Comentário (opcional)"),
        description = T("Vai no topo da nota, como um destaque do Obsidian."),
        allow_newline = true,
        buttons = Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Sem comentário"), callback = function() UIManager:close(dialog); done(nil) end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local c = dialog:getInputText() or ""
                UIManager:close(dialog)
                done(c)
            end },
        }}, "Janela comentário da notícia"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- 5.3: nível da bateria por dia: rótulo, barra e porcentagem.
function Panels.batteryBars(w, c, daily)
    local f = regular(0.022)
    local label_w = math.floor(w * 0.16)
    local pct_w = math.floor(w * 0.14)
    local bar_w = w - label_w - pct_w - Size.span.horizontal_default * 2
    local group = VerticalGroup:new{ align = "left" }
    table.insert(group, text(T("NÍVEL POR DIA"), bold(0.022), c.muted, w))
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    for _, d in ipairs(daily) do
        local row = HorizontalGroup:new{ align = "center",
            text(d.day, f, c.muted, label_w),
            HorizontalSpan:new{ width = Size.span.horizontal_default },
            bar(bar_w, (tonumber(d.cap) or 0) / 100, c),
            HorizontalSpan:new{ width = Size.span.horizontal_default },
            text(string.format("%d%%", tonumber(d.cap) or 0), f, (tonumber(d.cap) or 0) < 15 and c.text or c.muted, pct_w),
        }
        table.insert(group, row)
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    end
    return group
end

--- 5.1: janela da bateria (previsão, ritmo, consumo do painel, por dia).
function Panels.showBattery(plugin)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local ok, lines = pcall(plugin.batteryLines, plugin)
    local items = {}
    for i, ln in ipairs(ok and lines or {}) do
        if ln.daily then
            -- 5.3: uma barra por dia, como os cartões do SimpleUI
            local okb, chart = pcall(Panels.batteryBars, w, c, ln.daily)
            if okb and chart then
                table.insert(items, chart)
            else
                table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.023), width = w, fgcolor = c.muted, text = ln.text })
            end
        else
            local f = i == 1 and bold(0.032) or regular(ln.muted and 0.023 or 0.027)
            table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = f, width = w,
                fgcolor = ln.muted and c.muted or c.text, text = ln.text })
        end
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    end
    local popup
    popup = Popup:new{
        title = T("Bateria"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

--- 5.1: lista das notícias salvas (notas .md na pasta escolhida).
function Panels.savedItems(w, c, list, on_tap)
    local items = {}
    local tf, mf = regular(0.027), regular(0.022)
    if #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = mf, width = w, fgcolor = c.muted,
            text = T("Nenhuma notícia salva. Na janela de uma notícia, toque em Salvar: ela vira uma nota em Markdown, para ler depois sem internet ou no Obsidian.") })
        return items
    end
    for _, e in ipairs(list) do
        local meta = {}
        if e.feed and e.feed ~= "" then meta[#meta + 1] = e.feed end
        if tonumber(e.saved) then meta[#meta + 1] = T("salva") .. " " .. os.date("%d-%m", tonumber(e.saved)) end
        local vg = VerticalGroup:new{ align = "left",
            cappedBox(tostring(e.title or ""), tf, w, c.text, c.bg, 3),
            text(table.concat(meta, " · "), mf, c.muted, w),
            VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        box.tap_callback = function() on_tap(e) end
        table.insert(items, box)
    end
    return items
end

function Panels.showSaved(plugin)
    local Saved = require("repouso_saved")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = Saved.list(plugin)
    local popup
    popup = Popup:new{
        title = T("Notícias salvas"),
        subtitle = string.format(T("%d nota(s)"), #list),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.savedItems(w, c, list, function(e)
            UIManager:close(popup)
            Panels.showSavedItem(plugin, e)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Notícias"), close = true, callback = function() Panels.showNews(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

function Panels.showSavedItem(plugin, e)
    local body, title, full, comment = require("repouso_saved").read(e)
    if body and comment then body = T("Seu comentário: ") .. comment:gsub("\n", " ") .. "\n" .. body end
    if not body then
        local InfoMessage = require("ui/widget/infomessage")
        UIManager:show(InfoMessage:new{ text = T("A nota não foi encontrada (apagada ou movida).") })
        return Panels.showSaved(plugin)
    end
    local it = { title = title or e.title, feed = e.feed, time = e.time, key = e.key }
    return Panels.showNewsText(plugin, it, body, full, e)
end

function Panels.confirmSavedRemove(plugin, e, pop)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Apagar esta nota da pasta das salvas?") .. "\n\n" .. tostring(e.title or ""),
        ok_text = T("Apagar"),
        cancel_text = T("Cancelar"),
        ok_callback = function()
            require("repouso_saved").remove(plugin, e.key)
            if pop then UIManager:close(pop) end
            Panels.showSaved(plugin)
        end,
    })
end

--- Tamanhos da letra na leitura das notícias (fração do lado menor da tela).
Panels.NEWS_FONTS = { 0.022, 0.024, 0.026, 0.029, 0.032, 0.036 }
Panels.NEWS_FONT_NAMES = { "Bem pequena", "Pequena", "Média", "Grande", "Maior", "Enorme" }
Panels.NEWS_FONT_DEFAULT = 3

function Panels.newsFontIndex(plugin)
    local i = math.floor(tonumber(plugin and plugin:getSetting("news_font")) or Panels.NEWS_FONT_DEFAULT)
    return math.max(1, math.min(#Panels.NEWS_FONTS, i))
end

--- Espaço entre linhas na leitura (fração da letra, como no KOReader).
Panels.NEWS_SPACINGS = { compact = 0.15, normal = 0.3, wide = 0.5 }

--- Estilo do texto da notícia: justificado e espaço entre linhas.
function Panels.newsStyle(plugin)
    local sp = plugin and plugin:getSetting("news_spacing")
    return {
        justified = plugin and plugin:getSetting("news_justify") and true or false,
        line_height = Panels.NEWS_SPACINGS[sp] or Panels.NEWS_SPACINGS.normal,
    }
end

--- Onde cortar `s` antes do byte `limit`: de preferência no fim de uma frase,
--- senão num espaço; sem espaço, num limite de caractere UTF-8.
local function breakBefore(s, limit)
    local sent, space
    local p = 1
    while true do
        local a, b = s:find("%s+", p)
        if not a or a > limit then break end
        if a > 1 and s:sub(a - 1, a - 1):match("[%.!?:;]") then sent = a end
        space = a
        p = b + 1
    end
    if sent and sent > limit * 0.6 then return sent end
    if space and space > 1 then return space end
    local cut = math.max(2, math.min(#s, limit))
    while cut > 2 and s:byte(cut) and s:byte(cut) >= 0x80 and s:byte(cut) < 0xC0 do cut = cut - 1 end
    return cut
end
Panels._breakBefore = breakBefore

--- Um parágrafo em caixas de texto que cabem numa página, medidas com a
--- fonte de verdade (com letra grande, um parágrafo pode passar de uma página;
--- antes ele era cortado com "…").
local function paragraphBoxes(para, f, w, fg, bg, max_h, out, depth, style)
    depth = depth or 0
    style = style or {}
    local guard = 0
    while para ~= "" and guard < 400 do
        guard = guard + 1
        local tb = TextBoxWidget:new{ bgcolor = bg, text = para, face = f, width = w, fgcolor = fg,
            justified = style.justified or nil, line_height = style.line_height }
        local h = tb:getSize().h
        if h <= max_h or #para < 8 or depth > 12 then
            table.insert(out, tb)
            return out
        end
        if tb.free then tb:free() end
        local limit = math.max(4, math.floor(#para * max_h / h * 0.92))
        local cut = breakBefore(para, limit)
        local head = para:sub(1, cut - 1):gsub("%s+$", "")
        if head == "" then head, cut = para:sub(1, cut), cut + 1 end
        paragraphBoxes(head, f, w, fg, bg, max_h, out, depth + 1, style)
        para = para:sub(cut):gsub("^%s+", "")
    end
    return out
end
Panels._paragraphBoxes = paragraphBoxes

--- Itens do detalhe de uma notícia. body: texto completo (ou o resumo);
--- full = false quando é só o resumo. font_i: índice em Panels.NEWS_FONTS.
function Panels.newsItemContent(w, c, it, now, body, full, font_i, page_h, style)
    local RSS = require("repouso_rss")
    local ratio = Panels.NEWS_FONTS[font_i or Panels.NEWS_FONT_DEFAULT] or Panels.NEWS_FONTS[Panels.NEWS_FONT_DEFAULT]
    page_h = page_h or Popup.fixedBodyHeight()
    local items = {}
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = it.title or "", face = bold(ratio + 0.004), width = w, fgcolor = c.text })
    local meta = { it.feed }
    if it.time then table.insert(meta, os.date("%d-%m-%Y %H:%M", it.time) .. " (" .. RSS.ago(it.time, now) .. ")") end
    table.insert(items, text(table.concat(meta, " · "), regular(0.022), c.muted, w))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    body = body or it.summary
    if body then
        local f = regular(ratio)
        local gap = math.max(Size.span.vertical_default, math.floor(f.size * 0.5))
        -- cada caixa cabe numa página, com folga para o espaço entre parágrafos
        local max_h = math.max(f.size * 2, page_h - gap)
        for line in (body .. "\n"):gmatch("([^\n]*)\n") do
            if line:match("%S") then
                paragraphBoxes((line:gsub("^%s+", ""):gsub("%s+$", "")), f, w, c.text, c.bg, max_h, items, 0, style)
                table.insert(items, VerticalSpan:new{ width = gap })
            end
        end
        if full == false and it.link then
            table.insert(items, text(T("Só o resumo: o texto completo não pôde ser carregado (sem Wi-Fi ou a página não deixou)."), regular(0.022), c.muted, w))
        end
    else
        table.insert(items, text(T("O feed não traz resumo desta notícia."), regular(0.024), c.muted, w))
    end
    return items
end

local function newsOnline()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return false end
    local ok2, on = pcall(NetworkMgr.isConnected, NetworkMgr)
    return ok2 and on and true or false
end

--- Abre uma notícia sempre com o texto completo: o guardado do feed, ou a
--- página dessa notícia baixada agora (só ela, com Wi-Fi ligado).
function Panels.showNewsItem(plugin, it)
    local RSS = require("repouso_rss")
    local dir = plugin:icsDir()
    local body = RSS.loadBody(dir, it)
    local full = body ~= nil and #body >= RSS.FULL_ENOUGH
    if not full and it.link and not it.tried and newsOnline() then
        local InfoMessage = require("ui/widget/infomessage")
        local msg = InfoMessage:new{ text = T("Carregando o texto completo…") }
        UIManager:show(msg)
        pcall(UIManager.forceRePaint, UIManager)
        local ok, b, f = pcall(RSS.fullText, dir, it)
        UIManager:close(msg)
        if ok then body, full = b, f end
    end
    return Panels.showNewsText(plugin, it, body, full)
end

--- Vizinhas de uma notícia na lista atual (anterior, próxima).
function Panels.newsNeighbors(plugin, it)
    local RSS = require("repouso_rss")
    local shown = Panels.newsShown(plugin)
    local list = shown and shown.items or {}
    local key = RSS.newsKey(it)
    for i, x in ipairs(list) do
        if RSS.newsKey(x) == key then return list[i - 1], list[i + 1] end
    end
    return nil, nil
end

--- Subtítulo da notícia: o grupo do feed, menos quando ele só repete o
--- título ("Notícia  Noticias" no grupo padrão do RSS Reader).
function Panels.newsSubtitle(group)
    if type(group) ~= "string" then return nil end
    local g = group:lower():gsub("\195[\128-\131\160-\163]", "a"):gsub("\195[\141\173]", "i"):gsub("%s+", "")
    if g == "" or g == "noticia" or g == "noticias" or g == "news" or g == "geral" or g == "default" then return nil end
    return group
end

function Panels.showNewsText(plugin, it, body, full, saved_entry)
    local c = colors(plugin)
    -- 5.3.1: a leitura ocupa a tela toda (continua popup: ×, Voltar e botões)
    local w = Popup.contentWidth(true)
    -- duas linhas de botões: notícias (anterior, lista, próxima) e letra
    local page_h = Popup.fixedBodyHeight(1, true)
    if not saved_entry then pcall(Panels.markNewsRead, plugin, it) end
    local function pagesFor()
        return Popup.paginate(Panels.newsItemContent(w, c, it, os.time(), body, full, Panels.newsFontIndex(plugin), page_h,
            Panels.newsStyle(plugin)), page_h, w, true)
    end
    local nav
    if saved_entry then
        -- lendo uma salva: volta à lista das salvas; Apagar pede confirmação
        nav = {
            { text = T("‹ Salvas"), close = true, callback = function() Panels.showSaved(plugin) end },
            { text = T("Apagar"), close = false, callback = function(pop) Panels.confirmSavedRemove(plugin, saved_entry, pop) end },
        }
    else
        local prev_it, next_it = Panels.newsNeighbors(plugin, it)
        local function open(other)
            return function() require("repouso_safe").call("notícia", Panels.showNewsItem, plugin, other) end
        end
        nav = {
            { text = T("‹ Anterior"), close = true, enabled = prev_it ~= nil, callback = prev_it and open(prev_it) or function() end },
            { text = T("Lista"), close = true, callback = function() Panels.showNews(plugin) end },
            { text = T("Próxima ›"), close = true, enabled = next_it ~= nil, callback = next_it and open(next_it) or function() end },
        }
    end
    -- a leitura é só aqui, na janela: A− / A+ mudam a letra (fica guardada)
    local smaller = { text = "A−", close = false }
    local bigger = { text = "A+", close = false }
    local tools = { smaller, bigger }
    if not full and it.link and not saved_entry then
        -- sem Wi-Fi agora: liga e carrega o texto completo
        table.insert(tools, { text = T("Completo"), close = true, callback = function()
            it.tried = nil
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            local was_on = plugin.wifiOn and plugin.wifiOn()
            local run = function()
                require("repouso_safe").call("notícia", Panels.showNewsItem, plugin, it)
                if plugin.saverWifiOff then plugin:saverWifiOff(was_on) end
            end
            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(run) else run() end
        end })
    end
    local function setEnabled()
        local i = Panels.newsFontIndex(plugin)
        smaller.enabled = i > 1
        bigger.enabled = i < #Panels.NEWS_FONTS
    end
    setEnabled()
    local popup
    if not saved_entry then
        -- 5.1: salvar para ler depois (nota em Markdown, também para o Obsidian)
        local Saved = require("repouso_saved")
        local done = Saved.isSaved(plugin, it)
        local save = { text = done and T("Salva ✓") or T("Salvar"), enabled = not done, close = false }
        local function doSave(comment)
            local InfoMessage = require("ui/widget/infomessage")
            local path, err = Saved.save(plugin, it, body, full, nil, comment)
            if path then
                save.text, save.enabled = T("Salva ✓"), false
                if popup then popup:build(); UIManager:setDirty("all", "ui") end
                UIManager:show(InfoMessage:new{ text = T("Salva em ") .. Saved.dir(plugin), timeout = 3 })
            else
                UIManager:show(InfoMessage:new{ text = T("Não deu para salvar: ") .. tostring(err) })
            end
        end
        save.callback = function()
            -- 5.3: comentário opcional, que vai no topo da nota
            if plugin:getSetting("news_save_comment") == false then return doSave(nil) end
            Panels.saveCommentDialog(doSave)
        end
        table.insert(tools, save)
    end
    local function resize(delta)
        local cur = Panels.newsFontIndex(plugin)
        local i = math.max(1, math.min(#Panels.NEWS_FONTS, cur + delta))
        if i == cur then return end
        plugin:setSetting("news_font", i)
        setEnabled()
        -- continua mais ou menos no mesmo ponto do texto
        local frac = (popup.page - 1) / math.max(1, #popup.pages)
        local old = popup.pages
        popup.pages = pagesFor()
        popup.page = math.max(1, math.min(#popup.pages, math.floor(frac * #popup.pages) + 1))
        popup:build()
        for _, pg in ipairs(old) do if pg.free then pcall(pg.free, pg) end end
        UIManager:setDirty("all", "ui")
    end
    smaller.callback = function() resize(-1) end
    bigger.callback = function() resize(1) end
    popup = Popup:new{
        title = T("Notícia"),
        subtitle = Panels.newsSubtitle(it.group),
        colors = c,
        fixed = true,
        fullscreen = true,
        tap_pages = true,
        pages = pagesFor(),
        buttons = { nav, tools },
    }
    UIManager:show(popup)
    return popup
end

--- Escolha dos grupos: toque para ligar/desligar (✓).
function Panels.newsGroupItems(w, c, groups, chosen, on_toggle)
    local items = {}
    local on = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do on[t] = true end
    local tf, mf = regular(0.027), regular(0.022)
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = mf, width = w, fgcolor = c.muted,
        text = T("Só os grupos marcados são baixados (com o Wi-Fi ligado, no máximo a cada 3 horas) e aparecem nas notícias.") })
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    for _, g in ipairs(groups) do
        local mark = on[g.title] and "✓" or "○"
        local names = {}
        for i, fd in ipairs(g.feeds) do if i <= 4 then table.insert(names, fd.title) end end
        if #g.feeds > 4 then table.insert(names, string.format("+%d", #g.feeds - 4)) end
        local vg = VerticalGroup:new{ align = "left",
            text(mark .. "  " .. g.title, on[g.title] and bold(0.027) or tf, c.text, w),
            cappedBox(table.concat(names, ", "), mf, w, c.muted, c.bg, 2),
            VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        box.tap_callback = function() on_toggle(g.title) end
        table.insert(items, box)
    end
    return items
end

function Panels.showNewsGroups(plugin, page)
    local RSS = require("repouso_rss")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local groups, source = RSS.groups(plugin:icsDir())
    local popup
    local function toggle(title)
        local cur = plugin:getSetting("news_groups")
        local list, found = {}, false
        for _, t in ipairs(type(cur) == "table" and cur or {}) do
            if t == title then found = true else table.insert(list, t) end
        end
        if not found then table.insert(list, title) end
        plugin:setSetting("news_groups", #list > 0 and list or nil)
        local p = popup and popup.page
        UIManager:close(popup)
        Panels.showNewsGroups(plugin, p)
    end
    local pages = Popup.paginate(Panels.newsGroupItems(w, c, groups, plugin:getSetting("news_groups"), toggle),
        Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{
        title = T("Grupos de notícias"),
        subtitle = source == "rssreader" and "RSS Reader" or "feeds.txt",
        colors = c,
        fixed = true,
        page = (page and page >= 1 and page <= #pages) and page or 1,
        pages = pages,
        buttons = {
            { text = T("‹ Notícias"), close = true, callback = function() Panels.showNews(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

return Panels
