--[[--
Conteúdo dos popups do Repouso (clima, agenda e contagem regressiva),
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
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local RightContainer = require("ui/widget/container/rightcontainer")
local LineWidget = require("ui/widget/linewidget")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Screen = Device.screen

local Popup = require("repouso_popup")
local DashboardView = require("repouso_view")

local Panels = {}

local WEEKDAYS = { "domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado" }
local WD_SHORT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
local MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
                 "agosto", "setembro", "outubro", "novembro", "dezembro" }
local MON_SHORT = { "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez" }

local function fsize(ratio)
    local short = math.min(Screen:getWidth(), Screen:getHeight())
    return math.max(8, math.floor(short / Screen:scaleBySize(1) * ratio + 0.5))
end
local function regular(r) return Font:getFace("cfont", fsize(r)) end
local function bold(r) return Font:getFace("NotoSans-Bold.ttf", fsize(r)) end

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

local function hline(w, c)
    return CenterContainer:new{
        dimen = Geom:new{ w = w, h = Size.span.vertical_large * 2 },
        LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line },
    }
end

local function sectionLabel(t, w, c)
    local f = bold(0.024)
    return LeftContainer:new{ dimen = Geom:new{ w = w, h = math.floor(f.size * 1.8) },
        text(t, f, c.muted, w) }
end

-- Linha tocável dentro do popup
local TapRow = InputContainer:extend{ callback = nil }
function TapRow:init()
    self.ges_events = { Tap = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } } }
end
function TapRow:onTap()
    if self.callback then self.callback() end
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
-- Clima
---------------------------------------------------------------------------
function Panels.weatherContent(plugin, w, c, data, now)
    now = now or os.time()
    local Weather = require("repouso_weather")
    local g = VerticalGroup:new{ align = "left" }
    if not data then
        table.insert(g, TextBoxWidget:new{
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
    local icon = DashboardView.icon(Weather.icon(cur.code), big)
    local right_w = w - (icon and (big + gap * 2) or 0)
    local temp = text(deg(cur.temp), bold(0.075), c.text)
    local col = VerticalGroup:new{ align = "left",
        HorizontalGroup:new{ align = "center", temp, HorizontalSpan:new{ width = gap },
            text(Weather.describe(cur.code), bold(0.03), c.text, math.max(10, right_w - temp:getSize().w - gap)) },
    }
    local l1, l2 = {}, {}
    if today then
        table.insert(l1, "mín " .. deg(today.tmin))
        table.insert(l1, "máx " .. deg(today.tmax))
        if today.pop then table.insert(l1, string.format("chuva %d%%", today.pop)) end
    end
    if cur.feels then table.insert(l2, "sensação " .. deg(cur.feels)) end
    if cur.humidity then table.insert(l2, string.format("umidade %d%%", math.floor(cur.humidity + 0.5))) end
    if cur.wind then table.insert(l2, string.format("vento %d km/h", math.floor(cur.wind + 0.5))) end
    for _, l in ipairs{ l1, l2 } do
        if #l > 0 then table.insert(col, text(table.concat(l, " · "), regular(0.027), c.muted, right_w)) end
    end
    local block = HorizontalGroup:new{ align = "center" }
    if icon then
        table.insert(block, icon)
        table.insert(block, HorizontalSpan:new{ width = gap * 2 })
    end
    table.insert(block, col)
    table.insert(g, block)
    table.insert(g, hline(w, c))
    table.insert(g, sectionLabel("PRÓXIMOS DIAS", w, c))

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
            local label = diff == 0 and "Hoje" or diff == 1 and "Amanhã"
                or string.format("%s %d", WD_SHORT[dt.wday], dt.day)
            local drop = DashboardView.icon("gota", math.floor(small.size * 1.2))
            local rain = HorizontalGroup:new{ align = "center" }
            if drop then table.insert(rain, drop); table.insert(rain, HorizontalSpan:new{ width = 3 }) end
            table.insert(rain, text(d.pop and string.format("%d%%", d.pop) or "–", row_face, c.text))
            local temps = HorizontalGroup:new{ align = "center",
                text(deg(d.tmax), bold(0.028), c.text), text(" / " .. deg(d.tmin), row_face, c.muted) }
            local ic = DashboardView.icon(Weather.icon(d.code), icon_s) or HorizontalSpan:new{ width = icon_s }
            if n > 1 then
                table.insert(g, LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line })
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

function Panels.showWeather(plugin)
    local Weather = require("repouso_weather")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local data = Weather.load(plugin:icsDir())
    local sub = {}
    if plugin:getSetting("weather_city") then table.insert(sub, plugin:getSetting("weather_city")) end
    if data and data.fetched_at then table.insert(sub, "atualizado " .. os.date("%d-%m-%Y %H:%M", data.fetched_at)) end
    local content = Panels.weatherContent(plugin, w, c, data)
    local popup
    popup = Popup:new{
        title = "Clima",
        subtitle = table.concat(sub, " · "),
        colors = c,
        pages = Popup.paginate(content, Popup.contentHeight(), w),
        buttons = {
            { text = "Atualizar", enabled = plugin:weatherConfigured(), close = true, callback = function()
                plugin:downloadInteractive(false, true, function() Panels.showWeather(plugin) end)
            end },
            { text = "Fechar", close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Agenda
---------------------------------------------------------------------------
function Panels.agendaItems(plugin, w, c, events, now)
    now = now or os.time()
    local items = {}
    local time_face, title_face, meta_face = bold(0.028), regular(0.029), regular(0.024)
    local probe = text("Dia todo", time_face, c.text)
    local time_w = probe:getSize().w + Size.span.horizontal_default * 3
    local title_w = w - time_w
    local tags = plugin and (require("repouso_calendarstore").calendar_count or 0) > 1
    local last
    if #events == 0 then
        table.insert(items, TextBoxWidget:new{ text = "Nenhum evento nos próximos 14 dias.",
            face = regular(0.028), width = w, fgcolor = c.muted })
        return items
    end
    for _, e in ipairs(events) do
        local day_t = math.max(e.start, startOfDay(now))
        local key = os.date("%Y%m%d", day_t)
        if key ~= last then
            last = key
            local diff = dayDiff(day_t, now)
            local dt = os.date("*t", day_t)
            local name = diff == 0 and "Hoje" or diff == 1 and "Amanhã" or WEEKDAYS[dt.wday]:gsub("^%l", string.upper)
            local head = HorizontalGroup:new{ align = "center",
                text(name, bold(0.03), c.text),
                text("  " .. os.date("%d-%m-%Y", day_t), regular(0.026), c.muted) }
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            table.insert(items, { widget = LeftContainer:new{
                dimen = Geom:new{ w = w, h = math.floor(bold(0.03).size * 1.9) }, head }, keep_with_next = true })
        end
        local tt
        if e.all_day then tt = "Dia todo"
        elseif e.start <= now and e.finish > now then tt = "Agora"
        else tt = os.date("%H:%M", e.start) end
        local meta = {}
        if not e.all_day and e.finish > e.start then table.insert(meta, "até " .. os.date("%H:%M", e.finish)) end
        if e.location and e.location ~= "" then table.insert(meta, e.location) end
        if tags and e.calendar then table.insert(meta, e.calendar) end
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ text = e.summary or "", face = title_face, width = title_w, fgcolor = c.text } }
        if #meta > 0 then table.insert(right, text(table.concat(meta, " · "), meta_face, c.muted, title_w)) end
        local rh = right:getSize().h + Size.span.vertical_default * 2
        table.insert(items, HorizontalGroup:new{ align = "top",
            LeftContainer:new{ dimen = Geom:new{ w = time_w, h = math.floor(title_face.size * 1.35) }, text(tt, time_face, c.text) },
            VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
        })
    end
    return items
end

function Panels.showAgenda(plugin)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local events = plugin:eventsBetween(now, startOfDay(now) + 14 * 86400)
    local popup = Popup:new{
        title = "Agenda",
        subtitle = "próximos 14 dias",
        colors = c,
        pages = Popup.paginate(Panels.agendaItems(plugin, w, c, events, now), Popup.contentHeight(), w),
        buttons = {
            { text = "Atualizar", close = true, callback = function()
                plugin:downloadInteractive(true, false, function() Panels.showAgenda(plugin) end)
            end },
            { text = "Contagens", close = true, callback = function() Panels.showCountdowns(plugin) end },
            { text = "Fechar", close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Contagem regressiva
---------------------------------------------------------------------------
local function longDate(t)
    local d = os.date("*t", t)
    return string.format("%s, %s", WEEKDAYS[d.wday], os.date("%d-%m-%Y", t))
end
Panels.longDate = longDate

function Panels.countdownRows(plugin, w, c, list, on_tap)
    local items = {}
    if #list == 0 then
        table.insert(items, TextBoxWidget:new{
            text = "Nenhuma contagem ainda.\n\nToque em Adicionar e escolha a data no calendário. "
                .. "Você também pode escrever " .. (plugin:getSetting("countdown_keyword") or "#contagem")
                .. " no título de um evento da sua agenda.",
            face = regular(0.027), width = w, fgcolor = c.muted })
        return items
    end
    local num_face, unit_face = bold(0.055), regular(0.022)
    local num_w = math.floor(w * 0.22)
    local gap = Size.span.horizontal_default * 2
    local text_w = w - num_w - gap
    for i, it in ipairs(list) do
        local num, unit
        if it.days < 0 then num, unit = "fim", "encerrada"
        elseif it.days == 0 then num, unit = "Hoje", ""
        else num, unit = tostring(it.days), it.days == 1 and "dia" or "dias" end
        local nf = (#num > 3) and bold(0.034) or num_face
        local left = VerticalGroup:new{ align = "center",
            CenterContainer:new{ dimen = Geom:new{ w = num_w, h = math.floor(num_face.size * 1.25) },
                text(num, nf, it.days < 0 and c.muted or c.text) },
        }
        if unit ~= "" then
            table.insert(left, CenterContainer:new{ dimen = Geom:new{ w = num_w, h = math.floor(unit_face.size * 1.5) },
                text(unit, unit_face, c.muted) })
        end
        local src = it.source == "calendar" and ("do calendário" .. (it.calendar and (" · " .. it.calendar) or ""))
            or "toque para editar"
        local right = VerticalGroup:new{ align = "left",
            text(it.title or "Contagem", bold(0.03), it.days < 0 and c.muted or c.text, text_w),
            text(longDate(it.time), regular(0.025), c.muted, text_w),
            text(src, regular(0.022), c.subtle or c.muted, text_w),
        }
        local h = math.max(left:getSize().h, right:getSize().h) + Size.span.vertical_large
        local row = HorizontalGroup:new{ align = "center",
            CenterContainer:new{ dimen = Geom:new{ w = num_w, h = h }, left },
            HorizontalSpan:new{ width = gap },
            LeftContainer:new{ dimen = Geom:new{ w = text_w, h = h }, right },
        }
        if i > 1 then table.insert(items, LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line }) end
        table.insert(items, TapRow:new{ callback = function() on_tap(it) end, row })
    end
    return items
end

function Panels.showCountdowns(plugin)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = plugin:countdownList(true)
    local popup
    local function reopen() Panels.showCountdowns(plugin) end
    local function onTap(it)
        if it.source == "calendar" then
            UIManager:show(InfoMessage:new{ text = string.format(
                "\"%s\" vem da sua agenda (%s no título ou na descrição).\n\nPara mudar, edite o evento no calendário.",
                it.title or "", plugin:getSetting("countdown_keyword") or "#contagem") })
            return
        end
        Panels.editCountdown(plugin, it.index, function() if popup then popup:close() end reopen() end)
    end
    local has_past = false
    for _, it in ipairs(list) do if it.days < 0 then has_past = true end end
    local buttons = {
        { text = "Adicionar", close = true, callback = function() Panels.addCountdown(plugin, reopen) end },
    }
    if has_past then
        table.insert(buttons, { text = "Limpar encerradas", close = true, callback = function()
            plugin:removePastCountdowns(); reopen()
        end })
    end
    table.insert(buttons, { text = "Fechar", close = true, callback = function() end })
    popup = Popup:new{
        title = "Contagem regressiva",
        colors = c,
        pages = Popup.paginate(Panels.countdownRows(plugin, w, c, list, onTap), Popup.contentHeight(), w),
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end

-- Escolhe a data num seletor (sem digitar) e depois o nome.
--- Seletor de data na ordem dia – mês – ano (DD-MM-AAAA).
--- O DateTimeWidget do KOReader mostra sempre ano – mês – dia; por isso a
--- janela é montada aqui com os mesmos seletores numéricos.
function Panels.pickDate(title, initial, callback)
    local d = os.date("*t", initial or (os.time() + 30 * 86400))
    local ok, NumberPickerWidget = pcall(require, "ui/widget/numberpickerwidget")
    if not ok then
        local DateTimeWidget = require("ui/widget/datetimewidget")
        UIManager:show(DateTimeWidget:new{
            year = d.year, month = d.month, day = d.day,
            year_min = os.date("*t").year, year_max = os.date("*t").year + 20,
            title_text = title, ok_text = "Escolher",
            callback = function(t) callback(os.time{ year = t.year, month = t.month, day = t.day, hour = 12 }) end,
        })
        return
    end
    local c = DashboardView.palette(false)
    local Screen = Device.screen
    local pw = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.2)
    local this_year = os.date("*t").year
    local popup = Popup:new{ title = title, subtitle = "dia – mês – ano", colors = c, pages = { VerticalSpan:new{ width = 0 } } }
    local day_w, month_w, year_w
    local function clampDay()
        local max = day_w:getDaysInMonth(month_w:getValue(), year_w:getValue())
        if day_w:getValue() > max then
            day_w.value = max
            day_w:update()
        end
    end
    year_w = NumberPickerWidget:new{ show_parent = popup, value = math.max(d.year, this_year),
        value_min = this_year, value_max = this_year + 20, value_step = 1, value_hold_step = 4,
        width = pw, picker_updated_callback = function() clampDay() end }
    month_w = NumberPickerWidget:new{ show_parent = popup, value = d.month, value_min = 1, value_max = 12,
        value_step = 1, value_hold_step = 3, wrap = true, width = pw,
        picker_updated_callback = function() clampDay() end }
    day_w = NumberPickerWidget:new{ show_parent = popup, value = d.day, value_min = 1, value_max = 31,
        value_step = 1, value_hold_step = 3, wrap = true, width = pw,
        date_month = month_w, date_year = year_w }
    local sep_face = Font:getFace("NotoSans-Bold.ttf", fsize(0.04))
    local function sep() return text("–", sep_face, c.text) end
    local function label(t) return CenterContainer:new{ dimen = Geom:new{ w = pw, h = regular(0.024).size * 2 },
        text(t, regular(0.024), c.muted) } end
    local sep_w = sep():getSize().w
    local labels = HorizontalGroup:new{ align = "center", label("dia"), HorizontalSpan:new{ width = sep_w },
        label("mês"), HorizontalSpan:new{ width = sep_w }, label("ano") }
    local pickers = HorizontalGroup:new{ align = "center", day_w, sep(), month_w, sep(), year_w }
    local w = Popup.contentWidth()
    local content = VerticalGroup:new{ align = "center",
        CenterContainer:new{ dimen = Geom:new{ w = w, h = labels:getSize().h }, labels },
        CenterContainer:new{ dimen = Geom:new{ w = w, h = pickers:getSize().h }, pickers },
    }
    popup.pages = { content }
    popup.buttons = {
        { text = "Cancelar", close = true, callback = function() end },
        { text = "Escolher", close = true, callback = function()
            callback(os.time{ year = year_w:getValue(), month = month_w:getValue(), day = day_w:getValue(), hour = 12 })
        end },
    }
    popup:build()
    UIManager:show(popup)
    return popup, day_w, month_w, year_w
end

function Panels.askTitle(title, initial, callback)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = title,
        input = initial or "",
        input_hint = "ex.: Viagem, Prova, Aniversário da Ana",
        buttons = {{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local v = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                callback(v ~= "" and v or "Contagem")
            end },
        }},
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Panels.addCountdown(plugin, done)
    Panels.pickDate("Data da contagem", nil, function(t)
        Panels.askTitle("Nome da contagem", "", function(name)
            plugin:addCountdown(name, Extras.Countdown.formatDate(t))
            if done then done() end
        end)
    end)
end

function Panels.editCountdown(plugin, index, done)
    local item = plugin:getSetting("countdowns")[index]
    if not item then return end
    local ButtonDialog = require("ui/widget/buttondialog")
    local Extras = require("repouso_extras")
    local dialog
    dialog = ButtonDialog:new{
        title = string.format("%s\n%s", item.title or "", longDate(Extras.Countdown.parseDate(item.date) or os.time())),
        title_align = "center",
        buttons = {
            {{ text = "Renomear", callback = function()
                UIManager:close(dialog)
                Panels.askTitle("Nome da contagem", item.title, function(v)
                    plugin:updateCountdown(index, { title = v }); if done then done() end
                end)
            end },
            { text = "Mudar data", callback = function()
                UIManager:close(dialog)
                Panels.pickDate("Nova data", Extras.Countdown.parseDate(item.date), function(t)
                    plugin:updateCountdown(index, { date = Extras.Countdown.formatDate(t) }); if done then done() end
                end)
            end }},
            {{ text = "Remover", callback = function()
                UIManager:close(dialog)
                plugin:removeCountdown(index); if done then done() end
            end },
            { text = "Cancelar", callback = function() UIManager:close(dialog) end }},
        },
    }
    UIManager:show(dialog)
end

return Panels
