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
-- Clima
---------------------------------------------------------------------------
function Panels.weatherContent(plugin, w, c, data, now)
    now = now or os.time()
    local Weather = require("repouso_weather")
    local g = VerticalGroup:new{ align = "left" }
    if not data then
        table.insert(g, TextBoxWidget:new{ bgcolor = c.bg,
            text = plugin:getSetting("weather_lat")
                and T("Ainda não há previsão. Conecte o Wi-Fi e toque em Atualizar.")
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
        subtitle = string.format(T("próximos %d dias · toque num item"), days),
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
    -- 6.0.3: de onde vêm o "~12 h" e os "~64 dias" (livro em leitura)
    local pace = info.pace
    if pace and tonumber(pace.left_secs) then
        local Stats = require("repouso_extras").Stats
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(g, sectionLabel(T("PARA TERMINAR"), w, c))
        local lines = { string.format(T("Faltam ~%s de leitura neste livro."), Stats.formatDuration(pace.left_secs)) }
        local ps = tonumber(pace.page_secs)
        if ps and ps > 0 then
            ps = math.floor(ps + 0.5)
            local per = ps >= 60 and string.format("%d min %02d s", math.floor(ps / 60), ps % 60) or string.format("%d s", ps)
            lines[#lines + 1] = string.format(T("É a sua média neste livro, %s por página, vezes as páginas que faltam (a mesma conta do SimpleUI)."), per)
        end
        local daily = tonumber(pace.avg_daily_secs) or 0
        if pace.days_left == 1 then
            lines[#lines + 1] = string.format(T("No seu ritmo das últimas 2 semanas (%s de leitura por dia, somando todos os livros), dá para terminar hoje."),
                Stats.formatDuration(daily))
        elseif pace.days_left then
            lines[#lines + 1] = string.format(T("No seu ritmo das últimas 2 semanas (%s de leitura por dia, somando todos os livros), termina em ~%d dias."),
                Stats.formatDuration(daily), pace.days_left)
        else
            lines[#lines + 1] = T("Os dias para terminar aparecem quando você lê, em média, 5 min ou mais por dia nas últimas 2 semanas.")
        end
        for _, l in ipairs(lines) do
            table.insert(g, TextBoxWidget:new{ bgcolor = c.bg, text = l, face = regular(0.025), width = w, fgcolor = c.muted })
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
function Panels.showBook(plugin, file, is_current, on_change)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local info = Panels.bookInfo(file)
    local pace = plugin._pace_info
    if is_current and type(pace) == "table" and pace.file == file then info.pace = pace end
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

-- 5.4: tarefas, leitura e notícias em arquivos próprios (este tinha 2.300
-- linhas). Se uma parte faltar, as outras janelas continuam funcionando.
do
    local P = { CenterContainer = CenterContainer, DashboardView = DashboardView, FrameContainer = FrameContainer, Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan, LeftContainer = LeftContainer, MONTHS = MONTHS, Popup = Popup, RightContainer = RightContainer, Size = Size, T = T, TapRow = TapRow, TextBoxWidget = TextBoxWidget, UIManager = UIManager, VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, WD_SHORT = WD_SHORT, WEEKDAYS = WEEKDAYS, bar = bar, bold = bold, cappedBox = cappedBox, colors = colors, regular = regular, sectionLabel = sectionLabel, startOfDay = startOfDay, text = text }
    for _, name in ipairs({ "repouso_panels_tasks", "repouso_panels_reading", "repouso_panels_news" }) do
        local ok, err = pcall(function() require(name)(Panels, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return Panels
