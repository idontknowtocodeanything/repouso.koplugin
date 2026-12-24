--[[--
7.10: relógio de mesa: a hora na tela toda, para deixar o Kindle em pé na mesa
(Mais › Relógio de mesa). Anda a cada minuto, sem rede e sem disco (o clima é
o já guardado, relido a cada meia hora). Tocar numa tarefa ou num compromisso
abre o item (7.17); na data, o mês; no clima, a previsão (7.20). O botão no alto
abre o menu: estilo, arranjo e posição, o que aparece com a hora, tema
e Sair; ao lado, só com os ícones, a caneta abre a Nota à mão e o tomate, o
Pomodoro (7.23, repouso_standfocus.lua).

7.10.1: o arranjo do relógio do EinkDashboard (einkdashboard.com/templates/
kindle-clock): a data em cima e a cidade com o clima embaixo, com traços
finos; Clássico em letra fina, Placas claras. A hora continua grande, para ler de longe. Só a ideia: nenhum código foi copiado.

7.11: só a área que mudou vai para o e-ink; linha do próximo compromisso e "Só a
hora".

7.16: opções: a hora empilhada (em cima dos minutos), a Faixa do dia e o Modo
noite (os dois em repouso_standday.lua; 7.24: à noite, a hora anda de 5 em 5
minutos); menu em quatro linhas. Saíram a escolha
do negrito (cada estilo tem o seu peso) e as placas que viravam.

Enquanto está aberto, o Kindle não bloqueia sozinho; com menos de 15% de
bateria e fora da tomada, volta a bloquear. Deitado, a imagem é girada aqui
mesmo: a rotação do KOReader não muda.
]]
local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Day = require("repouso_standday")
local Focus = require("repouso_standfocus")
local Page = require("repouso_standpage")
local Power = require("repouso_standpower")
local Undo = require("repouso_undo")
local Screen = Device.screen

-- FLASH_EVERY: de tantos em tantos minutos, só a área da hora pisca (tira a
-- sombra do e-ink); FULL_EVERY: a tela toda; NIGHT_EVERY: o passo da hora à noite;
-- IDLE: segundos sem toque que o aviso de cada passo da noite cobre com folga
local Stand = { LOW = 15, NIGHT_EVERY = 5, IDLE = 360, FLASH_EVERY = 15, FULL_EVERY = 60, WEATHER_EVERY = 30,
    ICONS = { note = "hn_caneta", focus = "tomate" } }

local function battery()
    local ok, cap, charging = pcall(function()
        local p = Device:getPowerDevice()
        return tonumber(p:getCapacity()), p:isCharging()
    end)
    if not ok then return nil, false end
    return cap, charging and true or false
end

local StandScreen = InputContainer:extend{
    name = "repouso_stand",
    covers_fullscreen = true,
    plugin = nil,
}
Stand.StandScreen = StandScreen

function StandScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = { TapStand = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.minutes, self._was = 0, 0
    self._tick = function()
        local ok, err = pcall(self.onTick, self)
        if not ok then
            require("logger").warn("Repouso: relógio de mesa:", err)
            self:scheduleTick() -- o relógio continua
        end
    end
    self._beat = function()
        if self.closed then return end
        self:keepAwake()
        UIManager:scheduleIn(60, self._beat)
    end
    self:render()
end

function StandScreen:get(k) return self.plugin and self.plugin:getSetting(k) end

--- A posição: 0 (em pé), 90 ou 270 (deitado, para um lado ou para o outro).
function StandScreen:angle()
    local a = tonumber(self:get("stand_angle"))
    return (a == 90 or a == 270) and a or 0
end

--- O estilo: "classic" ou "flip" (7.20: Módulos saiu; quem o usava volta ao Clássico).
function StandScreen:style() return self:get("stand_style") == "flip" and "flip" or "classic" end

--- 7.20: o fim de uma etapa do Pomodoro pisca a tela.
function StandScreen:isDark() return self:isDarkTheme() ~= (self._invert == true) end

--- O tema só dele (sem escolha, o do Repouso). `night`: o KOReader já inverte a tela.
function StandScreen:isDarkTheme()
    local own = self:get("stand_dark")
    if Day.isNight(self) then own = true end -- 7.16
    if own == nil then return self.plugin:isDarkRender() end
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    return own ~= night
end

--- 7.16: a hora em cima dos minutos?
function StandScreen:isStack() return self:get("stand_layout") == "stack" and not Focus.running(self) end

-- a agenda já guardada, relida a cada meia hora; sem rede
function StandScreen:events(now)
    if self._events_at and self.minutes - self._events_at < Stand.WEATHER_EVERY then return self._events end
    self._events_at, self._events = self.minutes, nil
    local ok, err = pcall(function()
        if not self.plugin:sectionEnabled("agenda") then return end
        local list = {}
        for _, e in ipairs(self.plugin:standEvents(now) or {}) do
            if type(e) == "table" and type(e.start) == "number" then list[#list + 1] = e end
        end
        self._events = list
    end)
    if not ok then require("logger").warn("Repouso: relógio de mesa, agenda:", err) end
    return self._events
end

--- 7.11: o próximo compromisso até o fim de amanhã ("14:00 · Reunião") ou, sem
--- nenhum, a data mais perto da contagem regressiva. 7.17: e o compromisso.
function StandScreen:nextText()
    if self:get("stand_next") == false then return nil end
    local T, now = require("repouso_i18n").T, os.time()
    local t = os.date("*t", now)
    local tomorrow = os.time{ year = t.year, month = t.month, day = t.day + 1, hour = 0 }
    local limit = os.time{ year = t.year, month = t.month, day = t.day + 2, hour = 0 }
    local best
    for _, e in ipairs(self:events(now) or {}) do
        if not e.all_day and e.start > now and e.start < limit and (not best or e.start < best.start) then best = e end
    end
    if best then
        return (best.start >= tomorrow and (T("amanhã") .. " ") or "")
            .. os.date("%H:%M", best.start)
            .. " · "
            .. (best.summary or ""),
            best
    end
    if self:get("countdown_show") ~= false then
        local ok, l = pcall(
            function() return require("repouso_countdown").upcoming(self:get("countdown_list"), now, 1, T) end
        )
        if ok and l and l[1] then return l[1].text end
    end
end

-- "22° · nublado", do que já está guardado
function StandScreen:weatherText()
    if self._weather_at and self.minutes - self._weather_at < Stand.WEATHER_EVERY then return self._weather end
    self._weather_at, self._weather = self.minutes, nil
    pcall(function()
        if not (self.plugin:sectionEnabled("weather") and self:get("weather_lat")) then return end
        local Weather = require("repouso_weather")
        local w = Weather.load(self.plugin:icsDir())
        local cur = w and w.current
        if not (cur and cur.temp) then return end
        local desc = Weather.describe(cur.code)
        self._weather = string.format("%d°", math.floor(cur.temp + 0.5))
            .. (desc and desc ~= "" and (" · " .. desc) or "")
    end)
    return self._weather
end

--- 7.16: o peso é o do estilo: o Clássico em letra fina, os outros em negrito.
function StandScreen:isBold() return self:style() ~= "classic" end

-- a hora no estilo escolhido. Placas: duas placas claras, com o corte em cinza
-- atrás dos números. No Pomodoro, os minutos que faltam.
function StandScreen:clock(size, fonts, c, probing)
    local style, txt = self:style(), os.date("%H:%M")
    local f = Font:getFace(self:isBold() and fonts.bold or fonts.reg, size)
    local stack, tight = self:isStack(), self._tight
    local function digits(t)
        if tight then return Day.digits(t, self:isBold() and fonts.bold or fonts.reg, size, c.text) end
        return TextWidget:new{ text = t, face = f, fgcolor = c.text }
    end
    local hh, mm = txt:match("^(%d+):(%d+)$")
    -- 7.16: empilhada: as horas em cima dos minutos, sem os dois-pontos
    local function face()
        if not stack then return digits(txt) end
        return VerticalGroup:new{
            align = "center",
            digits(hh),
            VerticalSpan:new{ width = math.floor(size * 0.09) },
            digits(mm),
        }
    end
    local left = Focus.running(self) and (probing and "00" or tostring(Focus.left(self)))
    if left and style ~= "flip" then return digits(left) end
    if style ~= "flip" then return face() end
    local border, radius = math.max(2, math.floor(size * 0.025)), math.floor(size * 0.1)
    local pad = math.floor(size * 0.16)
    local function frame(w, h, inner)
        return FrameContainer:new{ bordersize = border, color = c.text, background = c.bg, radius = radius,
            margin = 0, padding = 0, CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, inner } }
    end
    local probe = digits("00") -- as duas placas iguais, sem mexer a cada minuto
    local z = probe:getSize()
    if probe.free then probe:free() end
    local w, h = z.w + 2 * pad, z.h + (tight and 2 * pad or math.floor(pad / 2))
    local function tile(t)
        return frame(
            w,
            h,
            OverlapGroup:new{
                dimen = Geom:new{ w = w, h = h },
                CenterContainer:new{
                    dimen = Geom:new{ w = w, h = h },
                    LineWidget:new{
                        dimen = Geom:new{ w = w, h = math.max(1, math.floor(size * 0.015)) },
                        background = c.line,
                    },
                },
                CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, digits(t) },
            }
        )
    end
    local gap = math.floor(size * 0.08)
    if left then return tile(left) end
    if stack then return VerticalGroup:new{ align = "center", tile(hh), VerticalSpan:new{ width = gap }, tile(mm) } end
    return HorizontalGroup:new{ align = "center", tile(hh), HorizontalSpan:new{ width = gap }, digits(":"),
        HorizontalSpan:new{ width = gap }, tile(mm) }
end

--- O tamanho em que a hora cabe em `w` por `h`; devolve a altura dela.
function StandScreen:fitSize(w, h, fonts, c)
    -- se acha uma vez (e de novo quando o estilo muda)
    local key = table.concat({
        self:style(),
        tostring(Focus.running(self)),
        fonts.reg,
        tostring(self:isStack()),
        tostring(self._tight),
        w,
        h,
    }, "|")
    self._sizes = self._sizes or {}
    local found = self._sizes[key]
    if not found then
        local size, real = 100, 0
        for k = 1, 4 do -- as margens crescem com a letra: três contas bastam
            local probe = self:clock(size, fonts, c, true)
            local ps = probe:getSize()
            if probe.free then probe:free() end
            real = ps.h
            if k < 4 then
                size = math.max(20, math.floor(size * math.min(w / math.max(1, ps.w), h / math.max(1, ps.h))))
            end
        end
        found = { size, real }
        self._sizes[key] = found
    end
    self._size = found[1]
    return found[2]
end

--- Monta a tela: a data e a bateria em cima, a hora do tamanho que couber no
--- meio, a cidade e o clima embaixo.
function StandScreen:render()
    local V, T = require("repouso_view"), require("repouso_i18n").T
    local reg, bold = V.resolveFonts()
    local fonts = { reg = reg, bold = bold }
    local c = V.palette(self:isDark())
    local W, H = self.dimen.w, self.dimen.h
    if self:angle() ~= 0 then W, H = H, W else self.page = nil end
    local short = math.min(W, H)
    if self.page then
        return self:renderPage({ short = short, V = V, c = c, reg = reg, bold = bold, hits = {} }, W, H)
    end
    local m, gap = math.floor(short * 0.065), math.floor(short * 0.025)
    local width = W - 2 * m
    local function text(t, k, name, color, max_w)
        return TextWidget:new{
            text = t,
            face = Font:getFace(name, math.floor(short * k)),
            fgcolor = color,
            max_width = max_w,
        }
    end
    -- uma linha com um texto de cada lado
    local function bar(right, left)
        local rw = right and right:getSize().w or 0
        local l = left(width - rw - (rw > 0 and gap or 0))
        local h = math.max(l and l:getSize().h or 0, right and right:getSize().h or 0)
        local g = OverlapGroup:new{ dimen = Geom:new{ w = width, h = h } }
        if l then g[#g + 1] = LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, l } end
        if right then g[#g + 1] = RightContainer:new{ dimen = Geom:new{ w = width, h = h }, right } end
        return g, h
    end
    local function rule()
        return LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.medium or 1 }, background = c.line }
    end
    local cap, charging = battery()
    -- 7.11: "Só a hora": sem data, bateria, clima e compromisso (o aviso de
    -- bateria fraca continua)
    local night = Day.isNight(self)
    local focus = Focus.running(self)
    local only = focus or night or self:get("stand_minimal") == true
    -- 7.16: a faixa do dia; deitado e empilhada, o resto vai numa coluna ao lado
    local stack, day = self:isStack(), not only and self:get("stand_day") == true
    local side = stack and W > H and not only
    self._tight = stack or day or focus
    -- 7.16: o que divide o meio da tela com a hora
    local p = { short = short, V = V, c = c, reg = reg, bold = bold, hits = {} }
    -- 7.20: o botão do menu, no canto de cima
    local btn = { w = math.floor(short * 0.045), h = math.floor(short * 0.033) }
    -- 7.23: e, antes dele, a caneta (Nota à mão) e o tomate (Pomodoro)
    local pitch, icon = math.floor(short * 0.10), math.floor(short * 0.06)
    local btns_w = math.floor((btn.w + icon) / 2) + 2 * pitch + gap
    local model = day and Day.model(self, os.time(), Stand.WEATHER_EVERY) or nil
    local top, top_h = nil, 0
    if not only and not side then
        local right = HorizontalGroup:new{ align = "center" }
        if cap and W > H then right[1] = text(string.format("%d%%", cap), 0.036, reg, c.muted) end
        right[#right + 1] = HorizontalSpan:new{ width = btns_w }
        top, top_h = bar(right, function(w)
            local date = V.formatLongDate(os.time()) .. Day.MORE -- 7.21: "›": abre algo
            local l
            for _, k in ipairs({ 0.034, 0.032, 0.030, 0.028 }) do -- "SEGUNDA-FEIRA, 28 DE SETEMBRO": inteira
                l = text(V.upper(date), k, reg, c.muted)
                if l:getSize().w <= w then
                    if k == 0.034 then -- com lugar, as letras espaçadas
                        l:free()
                        l = V.trackedText(date, Font:getFace(reg, math.floor(short * k)), c.muted, w)
                    end
                    break
                end
                l:free()
                l = nil
            end
            l = l or text(V.upper(date), 0.028, reg, c.muted, w)
            return Day.tappable(p, { month = date }, l:getSize().w, l)
        end)
    end
    local head = only and btn.h + gap or 0 -- só a hora: a linha do botão fica livre
    local foot, foot_h = nil, 0
    local wt = not only and self:weatherText() or nil
    local city = self:get("weather_city")
    city = type(city) == "string" and city:gsub(",.*$", "") or ""
    if cap and cap < Stand.LOW and not charging then
        foot, foot_h = bar(
            nil,
            function(w)
                return text(
                    string.format(T("Bateria %d%% · o Kindle volta a bloquear sozinho"), cap),
                    0.036,
                    reg,
                    c.text,
                    w
                )
            end
        )
    elseif (wt or cap and W < H) and not only and not side then
        -- 7.23: em pé, a bateria fica aqui: em cima, os três botões precisam do lugar
        local place = wt and city or ""
        local bat = cap and W < H and string.format(T("Bateria %d%%"), cap) or nil
        local left = place .. (place ~= "" and bat and " · " or "") .. (bat or "")
        for _, k in ipairs({ 0.04, 0.037, 0.034 }) do -- encolhe um pouco antes de cortar a cidade
            local r = wt and text(wt .. Day.MORE, k, bold, c.text, math.floor(width * (left ~= "" and 0.7 or 1)))
            local l = left ~= "" and text(left, k, reg, c.text) or nil
            local room = width - (r and r:getSize().w + gap or 0)
            if l and l:getSize().w > room and k == 0.034 then -- nem assim: fica só a cidade
                l:free()
                l = text(place ~= "" and place or left, k, reg, c.text, room)
            end
            if not l or l:getSize().w <= room then
                foot, foot_h = bar(r, function() return l end)
                break
            end
            l:free()
            if r then r:free() end
        end
        if wt then foot = Day.tappable(p, { weather = wt, city = city }, width, foot) end
    end
    local line_h = Size.line.medium or 1
    local nxt, next_event
    if not only and not day then nxt, next_event = self:nextText() end
    local nx = nxt and not side and text(nxt, 0.042, reg, c.text, width) or nil
    local nx_h = nx and nx:getSize().h + gap or 0
    local mid = H - 2 * m - head - (top and top_h + gap + line_h or 0) - nx_h - (foot and foot_h + gap + line_h or 0)
    local cw, ch, fill = width, mid, 0.86
    local extra, area = nil, { x = 0, y = 0, w = 0, h = 0, sig = "" }
    if self._tight then fill = 0.95 end
    if side then
        cw = math.floor(width * 0.46)
        fill = 1
        local col = width - cw - 2 * gap
        local d = {
            date = V.formatLongDate(os.time()),
            weather = wt,
            city = wt and city or "",
            battery = cap and string.format("%d%%", cap) or nil,
            model = model,
            next = nxt,
            next_event = next_event,
            btn = btns_w,
        }
        extra = Day.side(p, col, mid, d)
        area = {
            x = W - m - col,
            w = col,
            h = mid,
            sig = table.concat(
                { d.date, tostring(wt), d.city, tostring(cap), tostring(nxt), model and Day.sigOf(model) or "" },
                "|"
            ),
        }
    elseif day then
        -- em pé numa linha, a largura manda na hora: a faixa fica com o resto
        local loose = not stack and W < H
        local max_h = math.floor(
            loose and mid - self:fitSize(width, mid * 0.5, fonts, c) - 3 * gap or stack and H * 0.35 or mid * 0.46
        )
        local strip_h
        extra, strip_h = Day.strip(p, model, width, max_h, W > H and 2 or 1, loose, W > H and Day.ROW or nil)
        strip_h = extra and strip_h + gap or 0
        ch = mid - strip_h
        fill = 0.92
        area = { x = m, w = width, h = strip_h, sig = Day.sigOf(model) }
    elseif focus then
        local strip_h, sig
        extra, strip_h, sig = Focus.strip(self, p, width)
        ch, fill = mid - strip_h - gap, 0.8
        area = { x = m, w = width, h = strip_h + gap, sig = sig }
    end
    self:fitSize(cw, ch * fill, fonts, c)
    local clock = self:clock(self._size, fonts, c)
    local g = VerticalGroup:new{ align = "center", VerticalSpan:new{ width = m + head } }
    local mid_y = m + head
    if top then
        g[#g + 1] = top
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = rule()
        mid_y = m + top_h + gap + line_h
    end
    local hour = CenterContainer:new{ dimen = Geom:new{ w = cw, h = ch }, clock }
    if side then
        g[#g + 1] = HorizontalGroup:new{ align = "center", hour, HorizontalSpan:new{ width = 2 * gap }, extra }
    else
        g[#g + 1] = hour
        if extra then
            g[#g + 1] = extra
            g[#g + 1] = VerticalSpan:new{ width = gap }
        end
    end
    area.y = mid_y + mid - area.h
    if nx then
        g[#g + 1] = Day.tappable(p, next_event and { event = next_event }, nx:getSize().w, nx)
        g[#g + 1] = VerticalSpan:new{ width = gap }
    end
    if foot then
        g[#g + 1] = rule()
        g[#g + 1] = VerticalSpan:new{ width = gap }
        g[#g + 1] = foot
    end
    -- 7.11: o que está em cada faixa, para só redesenhar a que mudou
    local cs = clock:getSize()
    self._areas = {
        clock = {
            x = m + math.floor((cw - cs.w) / 2),
            y = mid_y + math.floor((ch - cs.h) / 2),
            w = cs.w,
            h = cs.h,
            sig = os.date("%H:%M"),
        },
        top = {
            x = m,
            y = 0,
            w = width,
            h = mid_y,
            sig = only and "" or V.formatLongDate(os.time()) .. "|" .. tostring(W > H and cap),
        },
        foot = {
            x = m,
            y = mid_y + mid,
            w = width,
            h = H - mid_y - mid,
            sig = table.concat({
                tostring(nxt),
                tostring(wt),
                cap and cap < Stand.LOW and not charging and "fraca" .. cap or not only and W < H and tostring(cap) or "",
                mid,
            }, "|"),
        },
    }
    self._areas.strip = area
    self._hits = p.hits -- 7.17: o que o toque abre
    btn.x, btn.y = W - m - btn.w, m + math.floor((math.max(top_h, btn.h) - btn.h) / 2)
    btn.color, btn.reach = c.text, math.floor((pitch - btn.w) / 2)
    self._btn = btn
    self._quick = {}
    for k, name in ipairs({ "focus", "note" }) do -- da direita para a esquerda
        self._quick[k] = { name = name, x = btn.x + math.floor((btn.w - icon) / 2) - k * pitch,
            y = btn.y + math.floor((btn.h - icon) / 2), w = icon, h = icon, color = c.text }
    end
    local look = tostring(night) .. tostring(self:isDark())
    self._look_new, self._look = self._look and self._look ~= look, look -- a noite começou ou acabou
    if self[1] and self[1].free then self[1]:free() end
    self.view_w, self.view_h, self.bg = W, H, c.bg
    self[1] = FrameContainer:new{ width = W, height = H, bordersize = 0, margin = 0, padding = 0, background = c.bg,
        CenterContainer:new{ dimen = Geom:new{ w = W, h = H }, VerticalGroup:new{ align = "center", g,
            VerticalSpan:new{ width = m } } } }
end

--- 7.20: deitado, o clima ou o calendário no lugar da hora.
function StandScreen:renderPage(p, W, H)
    local content = Page.render(self, p, W, H)
    if self[1] and self[1].free then self[1]:free() end
    self._hits, self._btn, self._quick = p.hits, nil, nil
    self.view_w, self.view_h, self.bg = W, H, p.c.bg
    self[1] = FrameContainer:new{ width = W, height = H, bordersize = 0, margin = 0, padding = 0,
        background = p.c.bg, content }
end

function StandScreen:paintTo(bb, x, y)
    if not self[1] then return end
    local a = self:angle()
    if a == 0 then
        self[1]:paintTo(bb, x, y)
        self:paintButton(bb, x, y)
        self:paintMenu(bb, x, y)
        return Undo.paintClock(self, bb, x, y)
    end
    local flat = Blitbuffer.new(self.view_w, self.view_h, bb:getType())
    flat:fill(self.bg)
    self[1]:paintTo(flat, 0, 0)
    self:paintButton(flat, 0, 0)
    self:paintMenu(flat, 0, 0)
    Undo.paintClock(self, flat, 0, 0) -- 7.22: a faixa Desfazer e os avisos
    local turned = flat:rotatedCopy(a)
    flat:free()
    bb:blitFrom(turned, x, y, 0, 0, self.dimen.w, self.dimen.h)
    turned:free()
end

--- 7.20: o botão do menu: três traços no canto de cima.
function StandScreen:paintButton(bb, x, y)
    local b = self._btn
    if not b then return end -- numa página
    local t = math.max(2, math.floor(b.h * 0.16))
    for k = 0, 2 do bb:paintRect(x + b.x, y + b.y + math.floor(k * (b.h - t) / 2), b.w, t, b.color) end
    for _, q in ipairs(self._quick) do
        local V = require("repouso_view")
        local w = V.icon(Stand.ICONS[q.name], q.w)
        if w then
            w.invert = self:isDark() or nil -- o tema é o do relógio, não o do painel
            w:paintTo(bb, x + q.x, y + q.y)
            if w.free then w:free() end
        else -- sem ícones (modo seguro): a inicial
            local tw = TextWidget:new{ text = q.name == "note" and "N" or "P", face = Font:getFace(
                select(2, V.resolveFonts()), math.floor(q.h * 0.7)), fgcolor = q.color }
            local z = tw:getSize()
            tw:paintTo(bb, x + q.x + math.floor((q.w - z.w) / 2), y + q.y + math.floor((q.h - z.h) / 2))
            tw:free()
        end
    end
end

--- O toque caiu num deles? "menu", "focus" (o tomate) ou "note" (a caneta):
--- cada um vale até o meio do caminho para o vizinho.
function StandScreen:onButton(px, py)
    local b = self._btn
    if not b or py >= b.y + b.h + 2 * b.reach + b.w / 2 then return nil end
    if px >= b.x - b.reach then return "menu" end
    for _, q in ipairs(self._quick) do
        if px >= q.x + q.w / 2 - b.w / 2 - b.reach then return q.name end
    end
end

function StandScreen:getSize() return self.dimen end

--- 7.24: à noite, só com a hora na tela, o relógio anda de 5 em 5 minutos.
--- Pomodoro, menu, página, caderno e a faixa Desfazer pedem cada minuto.
function StandScreen:isSlow()
    return Day.isNight(self) and not (Focus.running(self) or self.menu or self.page or self.over or self.notice)
end

-- a suspensão automática ou o AutoDim do KOReader esperam menos que um passo da
-- noite? Aí o aviso de keepAwake continua a cada minuto, sem desenhar nada
local function shortIdle()
    local function secs(key, unit)
        local ok, v = pcall(function() return G_reader_settings:readSetting(key) end)
        v = (ok and tonumber(v) or 0) * unit
        return v > 0 and v < Stand.IDLE
    end
    return secs("auto_suspend_timeout_seconds", 1) or secs("autodim_starttime_minutes", 60)
end

--- Marca a próxima virada: a do minuto ou, à noite, a do múltiplo de 5 (as
--- horas em que a noite começa e acaba também são). `_step`: os minutos que ela
--- conta desde a última, mesmo que um toque a remarque no meio.
function StandScreen:scheduleTick()
    UIManager:unschedule(self._tick)
    UIManager:unschedule(self._beat)
    if self.closed then return end
    local min, sec = tonumber(os.date("%M")), tonumber(os.date("%S")) % 60
    local every, now = self:isSlow() and Stand.NIGHT_EVERY or 1, math.floor(os.time() / 60)
    local wait = every - min % every
    self._from = self._from or now
    self._step = math.max(1, math.min(Stand.NIGHT_EVERY, now + wait - self._from))
    UIManager:scheduleIn(60 * wait - sec + 0.2, self._tick)
    if wait > 1 and shortIdle() then UIManager:scheduleIn(60, self._beat) end
end

--- Depois de um toque: a hora certa na tela e a próxima virada no passo certo.
function StandScreen:afterTap()
    if self.closed then return end
    local old = self._areas
    if old and not self.page and not self.over and old.clock.sig ~= os.date("%H:%M") then
        self._was = self.minutes
        self:render()
        self:refreshChanged(old)
    end
    self:scheduleTick()
end

--- Nesta virada passou um múltiplo de `n` minutos?
function StandScreen:passed(n) return math.floor(self.minutes / n) > math.floor(self._was / n) end

--- Segura o Kindle acordado (o mesmo aviso de toque que o painel usa).
function StandScreen:keepAwake()
    local cap, charging = battery()
    local want = not (cap and cap < Stand.LOW and not charging)
    self.awake = want
    Power.read(self, cap, charging) -- 7.21
    require("pluginshare").pause_auto_suspend = want
    if want then pcall(function() UIManager.event_hook:execute("InputEvent") end) end
end

-- ao sair, a escolha do painel (Tela e bloqueio) volta a valer
function StandScreen:releaseAwake()
    local ok, D = pcall(require, "repouso_screen")
    local panel = ok and type(D) == "table" and D.active
    require("pluginshare").pause_auto_suspend = panel and panel._paused_autosuspend or false
end

function StandScreen:onShow()
    self:keepAwake()
    self:scheduleTick()
    Day.checkLight(self)
    UIManager:setDirty(self, "full")
    return true
end

function StandScreen:onTick()
    if self.closed then return end
    self._was, self.minutes = self.minutes, self.minutes + (self._step or 1)
    self._from, self._step = nil, nil
    Day.checkLight(self) -- 7.16
    if self._reread then -- 7.17: uma janela aberta daqui pode ter mudado algo
        self._events_at, self._tasks_at = nil, nil
        if self.minutes >= self._reread then self._reread = nil end
    end
    if self.over then -- 7.20: escrevendo: só a faixa da hora
        self.over:clockTick(Focus.advance(self))
        self:keepAwake()
        return self:scheduleTick()
    end
    local old, turned, back = self._areas, Focus.advance(self), Page.expire(self)
    if turned then self.page = nil end -- o fim de uma etapa do Pomodoro traz a hora de volta
    if back and not turned then self:changed()
    elseif not self.page then
        self:render()
        if turned then Focus.blink(self) else self:refreshChanged(old) end
    end
    self:keepAwake()
    self:scheduleTick()
end

--- Uma área da imagem deitada em posições da tela (o par de paintTo).
function StandScreen:toScreen(r)
    local a, W, H = self:angle(), self.view_w, self.view_h
    -- um respiro de 2 pontos, sem sair da tela
    local x, y = math.max(0, r.x - 2), math.max(0, r.y - 2)
    local w, h = math.min(W, r.x + r.w + 2) - x, math.min(H, r.y + r.h + 2) - y
    if a == 90 then return Geom:new{ x = y, y = W - x - w, w = h, h = w } end
    if a == 270 then return Geom:new{ x = H - y - h, y = x, w = h, h = w } end
    return Geom:new{ x = x, y = y, w = w, h = h }
end

--[[ 7.11: a cada minuto, só a área da hora vai para o e-ink (e a faixa de cima
ou a de baixo, se a data, a bateria, o clima ou o compromisso mudou). A cada 15
minutos essa área pisca para tirar a sombra; a tela toda, só de hora em hora. ]]
function StandScreen:refreshChanged(old)
    local new = self._areas
    if self:passed(Stand.FULL_EVERY) or self._look_new then
        return UIManager:setDirty(self, "full")
    end
    local oc, nc = old and old.clock, new.clock
    local was, ns = old and old.strip, new.strip
    if self.menu or not oc or oc.y ~= nc.y or oc.h ~= nc.h or was.x ~= ns.x or was.y ~= ns.y or was.h ~= ns.h then
        return UIManager:setDirty(self, "ui")
    end
    for _, k in ipairs({ "top", "foot", "strip" }) do
        if old[k].sig ~= new[k].sig and new[k].h > 0 then UIManager:setDirty(self, "ui", self:toScreen(new[k])) end
    end
    local x = math.min(oc.x, nc.x)
    local area = { x = x, y = nc.y, w = math.max(oc.x + oc.w, nc.x + nc.w) - x, h = nc.h }
    UIManager:setDirty(self, self:passed(Stand.FLASH_EVERY) and "flashui" or "ui", self:toScreen(area))
end

--[[ 7.10.2: os ajustes do relógio de mesa, desenhados aqui mesmo para girar
junto com ele (uma janela do KOReader sairia sempre em pé). Cada toque já vale;
tocar fora fecha. ]]
function StandScreen:menuRows()
    if self.menu == "night" then return Day.menuRows(self) end
    if type(self.menu) == "table" then
        return self.menu.focus and Focus.cardRows(self) or self.menu.rows
    end
    local T = require("repouso_i18n").T
    local function opt(text, on, set)
        return {
            text = T(text),
            on = on,
            fn = function()
                for k, v in pairs(set) do
                    self.plugin:setSetting(k, v)
                end
            end,
        }
    end
    local style, angle, stack = self:style(), self:angle(), self:get("stand_layout") == "stack"
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    local dark = self:get("stand_dark") -- a escolha, mesmo durante o Modo noite
    if dark == nil then dark = self.plugin:isDarkRender() ~= night end
    -- 7.16: quatro linhas. O que aparece com a hora é um só dos três
    local only, day = self:get("stand_minimal") == true, self:get("stand_day") == true
    return {
        {
            opt("Clássico", style == "classic", { stand_style = "classic" }),
            opt("Placas", style == "flip", { stand_style = "flip" }),
        },
        {
            opt("Uma linha", not stack, { stand_layout = "line" }),
            opt("Empilhada", stack, { stand_layout = "stack" }),
            opt("Girar", false, { stand_angle = angle == 0 and 90 or angle == 90 and 270 or 0 }),
        },
        {
            opt("Só a hora", only, { stand_minimal = true, stand_day = false }),
            opt(
                "Compromisso",
                not only and not day and self:get("stand_next") ~= false,
                { stand_minimal = false, stand_day = false, stand_next = true }
            ),
            opt("Dia", not only and day, { stand_minimal = false, stand_day = true }),
        },
        {
            opt("Claro", not dark, { stand_dark = false }),
            opt("Escuro", dark, { stand_dark = true }),
            { text = T("Noite ›"), on = self:get("stand_night") == true, page = "night" },
        },
        { { text = T("Sair do relógio"), exit = true }, { text = T("Fechar"), close = true } },
    }
end

--- As casas do menu, em posições da imagem (já deitada, se for o caso).
function StandScreen:menuLayout()
    local short = math.min(self.view_w, self.view_h)
    local w, h, gap, pad =
        self.view_w - 2 * math.floor(short * 0.065),
        math.max(48, math.floor(short * 0.095)),
        math.floor(short * 0.015),
        math.floor(short * 0.03)
    local rows = self:menuRows()
    local box = { w = w, h = 3 * pad + #rows * h + (#rows - 1) * gap }
    box.x, box.y = math.floor((self.view_w - w) / 2), math.floor((self.view_h - box.h) / 2)
    local cells, y = {}, box.y + pad
    for k, row in ipairs(rows) do
        if k == #rows then y = y + pad; box.rule = y - math.floor((pad + gap) / 2) end
        local parts, x = 0, box.x + pad
        for _, c in ipairs(row) do parts = parts + (c.wide or 1) end
        for _, c in ipairs(row) do
            local cw = math.floor((w - 2 * pad - (#row - 1) * gap) * (c.wide or 1) / parts)
            c.x, c.y, c.w, c.h = x, y, cw, h
            x = x + cw + gap
            cells[#cells + 1] = c
        end
        y = y + h + gap
    end
    return box, cells
end

function StandScreen:paintMenu(bb, x, y)
    if not self.menu then return end
    local V = require("repouso_view")
    local reg, bold = V.resolveFonts()
    local c = V.palette(self:isDark())
    local box, cells = self:menuLayout()
    local size, r, bw = math.floor(math.min(self.view_w, self.view_h) * 0.036), Size.radius.window, Size.border.window
    bb:paintRoundedRect(x + box.x, y + box.y, box.w, box.h, c.bg, r)
    bb:paintBorder(x + box.x, y + box.y, box.w, box.h, bw, c.text, r)
    if box.rule then bb:paintRect(x + box.x + r, y + box.rule, box.w - 2 * r, Size.line.medium or 1, c.line) end
    for i, cell in ipairs(cells) do
        local strong = cell.on or cell.label and i == 1 -- 7.23: o título do quadro em negrito
        local cx, cy = x + cell.x, y + cell.y
        if cell.on then bb:paintRoundedRect(cx, cy, cell.w, cell.h, c.text, r)
        elseif not cell.label then bb:paintBorder(cx, cy, cell.w, cell.h, Size.border.thin, c.text, r) end
        local tw, z
        for k = 0, 3 do -- um nome comprido (noutro idioma) encolhe antes de ser cortado
            if tw then tw:free() end
            tw = TextWidget:new{ text = cell.text, face = Font:getFace(strong and bold or reg, size - 2 * k),
                fgcolor = cell.on and c.bg or c.text, max_width = k == 3 and cell.w - 8 or nil }
            z = tw:getSize()
            if z.w <= cell.w - 16 then break end
        end
        tw:paintTo(bb, cx + math.floor((cell.w - z.w) / 2), cy + math.floor((cell.h - z.h) / 2))
        tw:free()
    end
end

--- Um ponto da tela em posições da imagem deitada (o contrário de paintTo).
function StandScreen:toView(px, py)
    local a = self:angle()
    if a == 90 then return self.view_w - 1 - py, px end
    if a == 270 then return py, self.view_h - 1 - px end
    return px, py
end

--- Um ajuste mudou (ou a tela apareceu de novo): 7.16: a luz da noite também.
function StandScreen:changed(mode)
    if self.over then return self.over:clockTick() end -- 7.20: por baixo do caderno, nada a pintar
    Day.checkLight(self)
    self:render()
    UIManager:setDirty(self, mode or "full")
end

--- 7.18: uma janela aberta daqui gravou algo: relê e redesenha já.
function StandScreen:reload()
    if self.closed then return end
    self._events_at, self._tasks_at = nil, nil
    if self.page then self.page.d = nil end
    self:changed("ui")
end

function StandScreen:tapMenu(pos)
    local px, py = self:toView(pos.x, pos.y)
    local box, cells = self:menuLayout()
    if px < box.x or py < box.y or px >= box.x + box.w or py >= box.y + box.h then
        self.menu = nil
        return self:changed("ui") -- 7.24: fechar ou folhear o menu não pisca a tela
    end
    for _, cell in ipairs(cells) do
        if px >= cell.x and py >= cell.y and px < cell.x + cell.w and py < cell.y + cell.h then
            if cell.exit then self.menu = nil; return self:onClose() end
            if cell.label then return end
            if cell.close then
                self.menu = nil
                if cell.fn then cell.fn() end
            elseif cell.page or cell.back then self.menu = cell.page or true
            else cell.fn() end
            return self:changed(cell.mode or (cell.page or cell.back or cell.close and not cell.fn) and "ui" or nil)
        end
    end
end

function StandScreen:onTapStand(_, ges)
    local ok, err = pcall(function()
        if not (ges and ges.pos) then return end
        if self.notice and Undo.tapClock(self, self:toView(ges.pos.x, ges.pos.y)) then return end
        if self.menu then return self:tapMenu(ges.pos) end
        -- 7.20: o botão abre os ajustes; um item, a janela dele; o resto, nada
        local px, py = self:toView(ges.pos.x, ges.pos.y)
        local button = self:onButton(px, py)
        if button then
            Undo.leaveClock(self)
            if button == "note" then return require("repouso_standnote").open(self) end
            if button == "menu" then self.menu = true else Focus.tap(self) end
            return self:changed(self.menu and "ui" or "full")
        end
        local item, dx = Day.itemAt(self, px, py)
        if self.page then self.page.at = self.minutes end
        if not item then return end
        if item.fn then
            item.fn(dx)
            return self:changed(not self.page and "full" or "ui")
        end
        if self:angle() == 0 then return Day.open(self, item) end
        Page.open(self, item) -- deitado, as janelas do KOReader sairiam em pé
        self:changed()
    end)
    if not ok then
        self.menu, self.page = nil, nil
        require("logger").warn("Repouso: relógio de mesa:", err)
    end
    require("repouso_safe").background("relógio de mesa", self.afterTap, self)
    return true
end

function StandScreen:onSuspend()
    Power.finish(self)
    UIManager:unschedule(self._tick)
    UIManager:unschedule(self._beat)
    self._from = nil
    Undo.leaveClock(self)
    Focus.unblink(self)
end
function StandScreen:onResume()
    if self.closed then return end
    require("repouso_safe").background("relógio de mesa", function()
        if Focus.advance(self) then self.page = nil end
        self:changed()
    end)
    self:keepAwake()
    self:scheduleTick()
end

function StandScreen:onClose()
    if self.menu or self.page then -- a tecla Voltar fecha o menu ou a página primeiro
        if self.menu then self.menu = nil else self.page = nil end
        self:changed()
        self:scheduleTick()
        return true
    end
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    return true
end

function StandScreen:onCloseWidget()
    self.closed = true
    if Stand.active == self then Stand.active = nil end
    Undo.leaveClock(self)
    if self.plugin.stand_screen == self then self.plugin.stand_screen = nil end
    UIManager:unschedule(self._tick)
    UIManager:unschedule(self._beat)
    Focus.stop(self)
    self._events, self._tasks = nil, nil
    Day.restoreLight(self)
    pcall(Power.finish, self)
    pcall(self.releaseAwake, self)
    if self[1] and self[1].free then pcall(self[1].free, self[1]) end
    self[1] = nil
end

function Stand.open(plugin)
    local scr = StandScreen:new{ plugin = plugin }
    plugin.stand_screen, Stand.active = scr, scr
    UIManager:show(scr, "full")
    return scr
end

return Stand
