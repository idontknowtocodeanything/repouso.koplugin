--[[--
Construção visual do Dashboard.

Estética alinhada ao SimpleUI: fundo branco, tipografia Noto Sans do
KOReader, rótulos de seção em versalete pequeno, separadores finos,
cartões com cantos arredondados e muito espaço em branco. Tudo em tons
de cinza pensados para e-ink (Kindle Basic 3: 600×800, 167 ppi).

DashboardView.build(ctx) devolve um widget de tela cheia, sem eventos
de toque, para que possa ser usado tanto dentro do ScreenSaverWidget
quanto dentro do painel interativo (DashboardScreen). As áreas
tocáveis (livros, agenda) ficam em `widget.repouso_hits`: cada uma guarda,
ao ser pintada, o retângulo que ocupa na tela.
]]

local Blitbuffer = require("ffi/blitbuffer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Widget = require("ui/widget/widget")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local RawTextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")
local Screen = Device.screen
-- traduções (inglês e espanhol); sem o arquivo, o texto fica em português
local T, I18n
do
    local ok, mod = pcall(require, "repouso_i18n")
    I18n = ok and type(mod) == "table" and mod or nil
    T = I18n and I18n.T or function(s) return s end
end

local DashboardView = {}

local WEEKDAYS = { "domingo", "segunda-feira", "terça-feira", "quarta-feira",
                   "quinta-feira", "sexta-feira", "sábado" }
local WEEKDAYS_SHORT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
local MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
                 "agosto", "setembro", "outubro", "novembro", "dezembro" }
local MONTHS_SHORT = { "jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago",
                       "set", "out", "nov", "dez" }

-- Hierarquia em três níveis de cinza (valores de 8 bits; 0x00 = preto):
--   COLOR_TEXT   destaque: relógio, temperatura, horários, eventos, títulos
--   COLOR_MUTED  apoio: data, rótulos de seção, dias, autor, detalhes do clima
--   COLOR_SUBTLE discreto: barra superior, atualização, chuva, motivo, avisos
-- No e-ink do Kindle Basic 3, cinzas claros em letra pequena ficam difíceis
-- de ler: os níveis de apoio ficam bem escuros (0x22 e 0x30); a barra do
-- alto usa o nível do meio, quase preto, em letra um pouco maior.
local function gray(v, fallback)
    local ok, c = pcall(function() return Blitbuffer.Color8(v) end)
    return ok and c or fallback
end
local COLOR_TEXT, COLOR_MUTED, COLOR_SUBTLE, COLOR_LINE, COLOR_CARD, COLOR_PLACEHOLDER, COLOR_BG

-- O TextBoxWidget do KOReader desenha num buffer próprio pintado de branco
-- (bgcolor padrão). No tema escuro isso vira um bloco branco atrás do texto:
-- todo texto de várias linhas recebe o fundo do tema.
local TextBoxWidget = { new = function(_, args)
    if args.bgcolor == nil then args.bgcolor = COLOR_BG end
    return RawTextBoxWidget:new(args)
end }

-- Paletas. A escura é a clara espelhada (mesmos contrastes sobre fundo preto).
-- No tema "seguir o modo noturno" usamos a clara: o KOReader inverte a tela
-- inteira e as capas (ImageWidget) são desinvertidas por ele.
local dark_render = false -- o plugin está desenhando o tema escuro?
DashboardView.icons_enabled = true
local function applyPalette(dark)
    dark_render = dark and true or false
    if dark then
        COLOR_BG = Blitbuffer.COLOR_BLACK
        COLOR_TEXT = Blitbuffer.COLOR_WHITE
        COLOR_MUTED = gray(0xE6, Blitbuffer.COLOR_LIGHT_GRAY)
        COLOR_SUBTLE = gray(0xD6, Blitbuffer.COLOR_LIGHT_GRAY)
        COLOR_LINE = gray(0x77, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_CARD = Blitbuffer.COLOR_BLACK
        COLOR_PLACEHOLDER = gray(0x33, Blitbuffer.COLOR_DARK_GRAY)
    else
        COLOR_BG = Blitbuffer.COLOR_WHITE
        COLOR_TEXT = Blitbuffer.COLOR_BLACK
        COLOR_MUTED = Blitbuffer.COLOR_BLACK -- SimpleUI: texto secundário também em preto
        COLOR_SUBTLE = gray(0x30, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_LINE = gray(0x99, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_CARD = Blitbuffer.COLOR_WHITE
        COLOR_PLACEHOLDER = Blitbuffer.COLOR_LIGHT_GRAY
    end
end
applyPalette(false)

--- Cores do tema (para os popups seguirem a mesma paleta).
function DashboardView.palette(dark)
    applyPalette(dark)
    return { bg = COLOR_BG, text = COLOR_TEXT, muted = COLOR_MUTED, subtle = COLOR_SUBTLE,
             line = COLOR_LINE, card = COLOR_CARD, placeholder = COLOR_PLACEHOLDER, dark = dark }
end

-- Pasta do plugin (para os ícones em icons/)
local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")) or "."
DashboardView.PLUGIN_DIR = PLUGIN_DIR

--- Ícone SVG do plugin (icons/<name>.svg), quadrado de lado `size`.
function DashboardView.icon(name, size)
    if not DashboardView.icons_enabled then return nil end
    local ok, IconWidget = pcall(require, "ui/widget/iconwidget")
    if not ok then return nil end
    local okw, w = pcall(IconWidget.new, IconWidget, {
        file = PLUGIN_DIR .. "/icons/" .. name .. ".svg",
        width = size, height = size,
        -- sem canal alfa: o ícone é desenhado sobre fundo sólido (caminho
        -- mais simples e mais seguro na tela de descanso com dithering)
        invert = dark_render or nil, -- tema escuro desenhado pelo plugin
    })
    return okw and w or nil
end

-- Faces padrão do KOReader (as mesmas usadas pelo SimpleUI e pelos menus)
-- Fontes: a da interface do KOReader, quando ela tem negrito de verdade (o
-- regular e o negrito ficam da mesma família, como no SimpleUI); senão,
-- NotoSans nos dois. Resolvidas a cada montagem (a fonte pode mudar no menu).
local FACE_REGULAR = "NotoSans-Regular.ttf"
local FACE_BOLD = "NotoSans-Bold.ttf"
function DashboardView.resolveFonts()
    local reg, bold
    pcall(function()
        reg = Font.fontmap and Font.fontmap.cfont
        bold = reg and Font.bold_font_variant and Font.bold_font_variant[reg]
    end)
    if type(reg) == "string" and type(bold) == "string" then
        FACE_REGULAR, FACE_BOLD = reg, bold
    else
        FACE_REGULAR, FACE_BOLD = "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
    end
    return FACE_REGULAR, FACE_BOLD
end

local function face(name, size)
    return Font:getFace(name, size)
end

-- Tamanho de fonte (pt KOReader) proporcional ao lado menor da tela.
-- tamanho da letra escolhido no menu (pequena 0,9 · média 1 · grande 1,12)
DashboardView.font_scale = 1
local function fsize(ratio, min)
    local short = math.min(Screen:getWidth(), Screen:getHeight())
    local base = short / Screen:scaleBySize(1)
    local scale = DashboardView.font_scale or 1
    return math.max(min or 8, math.floor(base * ratio * scale + 0.5))
end

-- Área tocável: repassa tudo ao filho e anota onde foi pintada.
local HitBox = WidgetContainer:extend{ action = nil }
function HitBox:getSize() return self[1]:getSize() end
function HitBox:_mark(x, y)
    local s = self[1]:getSize()
    self.hit = { x = x, y = y, w = s.w, h = s.h }
end
function HitBox:paintTo(bb, x, y)
    self:_mark(x, y)
    self[1]:paintTo(bb, x, y)
end
function HitBox:paintAt(x, y) -- usado pelo renderizador de prévias
    self:_mark(x, y)
    if self[1].paintAt then self[1]:paintAt(x, y) end
end

-- Marcas de faixas que mudam sozinhas (relógio, lembrete, resumo de hoje):
-- guardam onde foram desenhadas e o texto, para o painel
-- atualizar no e-ink só a faixa que mudou quando o resto é igual
local Mark = WidgetContainer:extend{ rect = nil, mark_id = nil, mark_text = nil, mark_extra = nil }
function Mark:getSize() return self[1]:getSize() end
function Mark:paintTo(bb, x, y)
    local s = self[1]:getSize()
    self.rect = { x = x, y = y, w = s.w, h = s.h }
    self[1]:paintTo(bb, x, y)
end
function Mark:paintAt(x, y)
    local s = self[1]:getSize()
    self.rect = { x = x, y = y, w = s.w, h = s.h }
    if self[1].paintAt then self[1]:paintAt(x, y) end
end
local current_marks

local function mark(id, widget, text, extra)
    if not current_marks then return widget end
    local m = Mark:new{ mark_id = id, mark_text = text, mark_extra = extra, widget }
    current_marks[id] = m
    return m
end

--- Assinatura do que está na tela, menos as faixas marcadas (só entram o
--- nome delas e o tamanho do relógio): textos da agenda, livros, clima e
--- barra. Igual de um minuto para o outro = só as faixas marcadas mudaram.
function DashboardView.signature(widget, ctx)
    local parts, seen = {}, {}
    local function walk(w, depth)
        if type(w) ~= "table" or seen[w] or depth > 40 then return end
        seen[w] = true
        if w.mark_id then
            parts[#parts + 1] = "@" .. w.mark_id .. ":" .. tostring(w.mark_extra)
            return
        end
        if type(w.text) == "string" then parts[#parts + 1] = w.text end
        if type(w.file) == "string" then parts[#parts + 1] = w.file end -- ícones (dia/noite)
        for _, c in ipairs(w) do walk(c, depth + 1) end
    end
    walk(widget, 0)
    parts[#parts + 1] = tostring(ctx and ctx.dark)
    return table.concat(parts, "\1")
end

local current_hits -- lista preenchida durante build()
local function hitbox(widget, action)
    if not current_hits then return widget end
    local box = HitBox:new{ action = action, widget }
    table.insert(current_hits, box)
    return box
end

local function startOfDay(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    d.isdst = nil
    return os.time(d)
end

function DashboardView.formatLongDate(t)
    if I18n and I18n.lang ~= "pt" then return I18n.longDate(t) end
    local d = os.date("*t", t)
    return string.format("%s, %d de %s", WEEKDAYS[d.wday], d.day, MONTHS[d.month])
end

function DashboardView.dayLabel(t, now)
    local today = startOfDay(now)
    local day = startOfDay(t)
    local diff = math.floor((day - today) / 86400 + 0.5)
    if diff <= 0 then return T("Hoje") end
    if diff == 1 then return T("Amanhã") end
    local d = os.date("*t", t)
    if I18n and I18n.lang ~= "pt" then
        local wd, mo = I18n.names("WEEKDAYS_SHORT")[d.wday], I18n.names("MONTHS_SHORT")[d.month]
        if I18n.lang == "en" then return string.format("%s, %s %d", wd, mo, d.day) end
        return string.format("%s, %d %s", wd, d.day, mo)
    end
    return string.format("%s, %d %s", WEEKDAYS_SHORT[d.wday], d.day, MONTHS_SHORT[d.month])
end

-- Rótulos como no SimpleUI: só a primeira letra maiúscula ("Próximas leituras"),
-- em negrito e na cor do texto. Os textos guardados continuam em maiúsculas.
local LOWER_ACC = { ["Á"] = "á", ["À"] = "à", ["Â"] = "â", ["Ã"] = "ã", ["É"] = "é", ["Ê"] = "ê", ["Í"] = "í",
    ["Ó"] = "ó", ["Ô"] = "ô", ["Õ"] = "õ", ["Ú"] = "ú", ["Ç"] = "ç", ["Ñ"] = "ñ", ["Ü"] = "ü" }
local UPPER_ACC = {}
for up, low in pairs(LOWER_ACC) do UPPER_ACC[low] = up end
function DashboardView.sentence(s)
    s = tostring(s or "")
    if s:find("%l") then return s end -- já tem minúsculas: fica como está
    s = s:lower():gsub("\195[\128-\159]", function(c) return LOWER_ACC[c] or c end)
    local first, rest = s:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
    if not first then return s end
    first = UPPER_ACC[first] or first:upper()
    return first .. rest
end

--- Rótulo em maiúsculas espaçadas, como o estilo "caps" do SimpleUI
--- ("LENDO AGORA"): uma letra por TextWidget com um respiro depois de cada
--- uma (TextWidget não tem espaçamento entre letras). Sem caber, texto simples.
function DashboardView.trackedText(text, f, color, max_width)
    local up = DashboardView.upper(text)
    local track = math.max(1, math.floor(f.size * 0.10))
    local chars = {}
    for ch in up:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    if #chars > 0 and #chars <= 40 then
        local group = HorizontalGroup:new{ align = "center" }
        for i, ch in ipairs(chars) do
            group[#group + 1] = TextWidget:new{ text = ch, face = f, fgcolor = color, padding = 0 }
            if i < #chars then group[#group + 1] = HorizontalSpan:new{ width = track } end
        end
        if not max_width or group:getSize().w <= max_width then
            group.text = up -- o texto inteiro, para busca e testes
            return group
        end
        group:free()
    end
    return TextWidget:new{ text = up, face = f, fgcolor = color, max_width = max_width }
end

local function sectionLabel(text, width, right_text)
    local f = face(FACE_BOLD, fsize(0.021, 8))
    local h = math.floor(f.size * 2.0)
    local left = DashboardView.trackedText(text, f, COLOR_TEXT, width)
    if not right_text or right_text == "" then
        return LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left }
    end
    local lw = left:getSize().w
    local gap = Size.span.horizontal_default * 2
    return OverlapGroup:new{
        dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
        RightContainer:new{
            dimen = Geom:new{ w = width, h = h },
            TextWidget:new{
                text = right_text,
                face = face(FACE_BOLD, fsize(0.024, 8)),
                fgcolor = COLOR_TEXT,
                max_width = math.max(10, width - lw - gap),
            },
        },
    }
end

-- Entre os blocos, só espaço (SimpleUI: módulos separados por respiro, sem filetes)
local function separator(width)
    return VerticalSpan:new{ width = Size.span.vertical_large * 2 }
end

---------------------------------------------------------------------------
-- Barra superior (estilo da top bar do SimpleUI)
---------------------------------------------------------------------------
local function buildTopBar(ctx, width)
    local small = face(FACE_REGULAR, fsize(0.025, 8))
    local function blackBar(txt)
        local h = small.size * 2
        local bf = face(FACE_BOLD, fsize(0.025, 8))
        return FrameContainer:new{
            bordersize = 0, margin = 0, padding = 0,
            padding_left = Size.padding.default, padding_right = Size.padding.default,
            background = COLOR_TEXT, radius = Size.radius.default,
            LeftContainer:new{ dimen = Geom:new{ w = width - 2 * Size.padding.default, h = h },
                TextWidget:new{ text = txt, face = bf, fgcolor = COLOR_BG, bold = true,
                    max_width = width - 2 * Size.padding.default } },
        }
    end
    -- bloqueado com menos de 10%: faixa preta, é a última coisa vista antes de dormir
    if ctx.mode == "screensaver" then
        local okp, powerd = pcall(function() return Device:getPowerDevice() end)
        local okc, cap = pcall(function() return powerd:getCapacity() end)
        local okg, charging = pcall(function() return powerd:isCharging() end)
        if okp and okc and tonumber(cap) and cap < 10 and not (okg and charging) then
            return blackBar(string.format(T("Bateria %d%% · carregue o Kindle"), cap))
        end
    end
    -- lembrete: um evento começa em poucos minutos (painel)
    if ctx.reminder then
        local h = small.size * 2
        local bf = face(FACE_BOLD, fsize(0.024, 8))
        local bar = FrameContainer:new{
            bordersize = 0, margin = 0, padding = 0,
            padding_left = Size.padding.default, padding_right = Size.padding.default,
            background = COLOR_TEXT, radius = Size.radius.default,
            LeftContainer:new{ dimen = Geom:new{ w = width - 2 * Size.padding.default, h = h },
                TextWidget:new{ text = ctx.reminder, face = bf, fgcolor = COLOR_BG, bold = true,
                    max_width = width - 2 * Size.padding.default } },
        }
        return mark("reminder", hitbox(bar, { week = true }), ctx.reminder)
    end
    local battery_text, battery_low = nil, false
    if ctx.show_battery then
        local ok, powerd = pcall(function() return Device:getPowerDevice() end)
        if ok and powerd then
            local ok2, cap = pcall(powerd.getCapacity, powerd)
            local ok3, charging = pcall(powerd.isCharging, powerd)
            if ok2 and cap then
                if ok3 and charging then
                    battery_text = string.format(T("Carregando %d%%"), cap)
                elseif cap < 15 then
                    -- bateria baixa: aviso em destaque, para carregar antes de dormir
                    battery_text = string.format(T("Bateria %d%% · carregue"), cap)
                    battery_low = true
                else
                    battery_text = string.format(T("Bateria %d%%"), cap)
                end
                if ctx.battery_days and not (ok3 and charging) then
                    battery_text = battery_text .. string.format(" · ~%d %s", ctx.battery_days, ctx.battery_days == 1 and T("dia") or T("dias"))
                end
            end
        end
    end
    -- estatísticas de leitura (plugin Estatísticas do KOReader)
    local stat_parts = {}
    local st = ctx.stats
    if st and not ctx.reading_cards and ((st.today_secs or 0) > 0 or (st.streak or 0) >= 2 or (ctx.daily_goal_min or 0) > 0) then
        local Stats = require("repouso_extras").Stats
        local goal = Stats.goalLeft(st.today_secs, ctx.daily_goal_min)
        if goal then
            table.insert(stat_parts, goal)
        elseif (st.today_secs or 0) > 0 then
            table.insert(stat_parts, T("lido hoje ") .. Stats.formatDuration(st.today_secs))
        end
        if (st.streak or 0) >= 2 then table.insert(stat_parts, string.format(T("%d dias seguidos"), st.streak)) end
    end
    -- o texto inteiro, sem abreviar; se não couber, sai primeiro a sequência
    local left_max = math.floor(width * 0.70)
    local left_text = ""
    local min_keep = battery_text and 0 or math.min(1, #stat_parts)
    for keep = #stat_parts, min_keep, -1 do
        local parts = { battery_text }
        for i = 1, keep do parts[#parts + 1] = stat_parts[i] end
        left_text = table.concat(parts, " · ")
        if keep == min_keep then break end
        local probe = TextWidget:new{ text = left_text, face = small, bold = battery_low }
        local fits = probe:getSize().w <= left_max
        probe:free()
        if fits then break end
    end
    -- dados velhos (sem Wi-Fi há horas) aparecem no lugar do texto padrão
    -- versão nova do plugin: em negrito, o toque abre o aviso de atualização
    local right_text = ctx.stale_text or ctx.update_text or ctx.lock_text or (ctx.focus_mode and T("Hora de ler"))
        or (ctx.travel_mode and T("Modo viagem"))
        or (ctx.mode == "screensaver" and T("Em repouso") or ctx.fresh_text or T("Toque para sair"))
    local right_update = not ctx.stale_text and ctx.update_text ~= nil
    -- bloqueio lento: em negrito, chama a atenção (o toque abre o diagnóstico)
    local right_lock = not ctx.stale_text and not right_update and ctx.lock_text ~= nil
    -- no painel, "atualizado 21:10" (ou dados velhos): o toque atualiza tudo
    local right_refresh = ctx.mode ~= "screensaver" and not right_update and not right_lock
        and (right_text == ctx.stale_text or right_text == ctx.fresh_text) and right_text ~= nil
    local lock_bold = right_lock and ctx.lock_slow
    local h = small.size * 2
    return OverlapGroup:new{
        dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{
            dimen = Geom:new{ w = width, h = h },
            (function()
                local tw = TextWidget:new{ text = left_text, face = small, fgcolor = battery_low and COLOR_TEXT or COLOR_MUTED,
                    bold = battery_low, max_width = left_max }
                -- com estatísticas, o toque abre a leitura da semana
                if #stat_parts > 0 then
                    return hitbox(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, { reading = true })
                end
                return tw
            end)(),
        },
        RightContainer:new{
            dimen = Geom:new{ w = width, h = h },
            (function()
                local strong = right_update or lock_bold
                local tw = TextWidget:new{ text = right_text,
                    face = strong and face(FACE_BOLD, fsize(0.025, 8)) or small,
                    fgcolor = (ctx.stale_text or strong) and COLOR_TEXT or COLOR_MUTED,
                    bold = strong or nil, max_width = math.floor(width * 0.30) }
                if right_update then
                    return hitbox(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, { update = true })
                end
                if right_lock then
                    return hitbox(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, { diagnostic = true })
                end
                if right_refresh then
                    return hitbox(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, { refresh = true })
                end
                return tw
            end)(),
        },
    }
end

--- Texto pequeno com uma barra de progresso embaixo (metas da semana e do ano).
local function goalBar(group, Container, width, txt, frac, action)
    local wf = face(FACE_REGULAR, fsize(0.022, 8))
    local lbl = TextWidget:new{ text = txt, face = wf, fgcolor = COLOR_MUTED, max_width = width }
    local bar_w = math.floor(math.min(width, math.max(lbl:getSize().w, width * 0.6)))
    local bar_h = math.max(3, Screen:scaleBySize(4))
    frac = math.max(0, math.min(1, tonumber(frac) or 0))
    local done = math.floor(bar_w * frac + 0.5)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = COLOR_TEXT }) end
    if bar_w - done > 0 then table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = COLOR_LINE }) end
    local block = VerticalGroup:new{ align = "left",
        Container:new{ dimen = Geom:new{ w = width, h = lbl:getSize().h }, lbl },
        Container:new{ dimen = Geom:new{ w = width, h = bar_h + Size.padding.small }, bar },
    }
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, action and hitbox(block, action) or block)
end

---------------------------------------------------------------------------
-- Relógio 24h + data
---------------------------------------------------------------------------
local function buildClock(ctx, width, scales, align, date_ratio)
    local now = ctx.now
    scales = scales or { small = 0.15, medium = 0.19, large = 0.23 }
    align = align or "center"
    -- bloqueado, o Kindle dorme e a hora não anda: "bloqueado às", sem relógio ou o relógio de sempre
    local lock_style = ctx.mode == "screensaver" and ctx.locked_clock or "clock"
    if lock_style ~= "lock" and lock_style ~= "none" then lock_style = "clock" end
    local Container = align == "left" and LeftContainer or CenterContainer
    local group = VerticalGroup:new{ align = align }
    if lock_style ~= "clock" then
        -- a data vira o título; com "lock", a hora do bloqueio vai numa linha discreta
        local dface = face(FACE_BOLD, fsize((date_ratio or 0.036) * 1.6, 12))
        local dtext = DashboardView.formatLongDate(now)
        -- se não cabe numa linha, quebra depois da vírgula ("sexta-feira," / "11 de dezembro")
        local probe = TextWidget:new{ text = dtext, face = dface }
        if probe:getSize().w > width then dtext = dtext:gsub(", ", ",\n", 1) end
        probe:free()
        local date = TextBoxWidget:new{
            text = dtext,
            face = dface,
            width = width, fgcolor = COLOR_TEXT, alignment = align == "left" and "left" or "center",
        }
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = date:getSize().h }, hitbox(date, { month = true }) })
        if lock_style == "lock" then
            local lbl = TextWidget:new{ text = T("bloqueado às ") .. os.date("%H:%M", now),
                face = face(FACE_REGULAR, fsize(0.026, 9)), fgcolor = COLOR_MUTED, max_width = width }
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = lbl:getSize().h }, lbl })
        end
    else
        local size = fsize(scales[ctx.clock_size] or scales.medium, 30)
        local clock_face = ctx.clock_bold and FACE_BOLD or FACE_REGULAR
        local clock
        -- encolhe se não couber (telas estreitas / rotação / coluna do clima)
        for i = 1, 8 do
            clock = TextWidget:new{
                text = os.date("%H:%M", now),
                face = face(clock_face, size),
                fgcolor = COLOR_TEXT,
            }
            if i == 8 or clock:getSize().w <= width * 0.97 then break end
            clock:free()
            size = math.floor(size * 0.9)
        end
        -- toque no relógio: o mês num calendário pequeno
        table.insert(group, mark("clock", Container:new{ dimen = Geom:new{ w = width, h = clock:getSize().h },
            hitbox(clock, { month = true }) }, clock.text, size .. ":" .. clock_face))
        local dface = face(FACE_REGULAR, fsize(date_ratio or 0.036, 10))
        local dtext = DashboardView.formatLongDate(now)
        local approx_line
        if ctx.clock_approx then
            -- economia de bateria: a hora anda de 5 em 5 minutos; diz isso
            -- junto da data (ou numa linha pequena, se não couber)
            local joined = dtext .. " · " .. T("relógio a cada 5 min")
            local probe = TextWidget:new{ text = joined, face = dface }
            if probe:getSize().w <= width then
                dtext = joined
            else
                approx_line = TextWidget:new{ text = T("relógio a cada 5 min"),
                    face = face(FACE_REGULAR, fsize(0.022, 8)), fgcolor = COLOR_MUTED, max_width = width }
            end
            probe:free()
        end
        local date = TextWidget:new{
            text = dtext,
            face = dface,
            fgcolor = COLOR_MUTED,
            max_width = width,
        }
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = date:getSize().h }, date })
        if approx_line then
            table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = approx_line:getSize().h }, approx_line })
        end
    end
    -- a semana: sete dias com um ponto onde há evento (toque abre a agenda)
    if ctx.week_strip and #ctx.week_strip == 7 then
        local lf = face(FACE_REGULAR, fsize(0.020, 8))
        local bf = face(FACE_BOLD, fsize(0.020, 8))
        local col_w = math.floor(math.min(width / 7, fsize(0.020, 8) * 3.2))
        local row = HorizontalGroup:new{ align = "top" }
        for _, d in ipairs(ctx.week_strip) do
            local lbl = TextWidget:new{ text = d.label, face = d.today and bf or lf,
                fgcolor = d.today and COLOR_TEXT or COLOR_MUTED, bold = d.today or nil, max_width = col_w }
            local dot = TextWidget:new{ text = d.has and "•" or " ", face = bf, fgcolor = COLOR_TEXT }
            table.insert(row, VerticalGroup:new{ align = "center",
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = lbl:getSize().h }, lbl },
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = math.floor(dot:getSize().h * 0.7) }, dot },
            })
        end
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = row:getSize().h },
            mark("week", hitbox(row, { week = true }), DashboardView.weekStripText(ctx.week_strip)) })
    end
    -- à noite, na tela de descanso: "Amanhã: 08:00 Reunião"
    if ctx.tomorrow_text and ctx.tomorrow_text ~= "" then
        local tt = TextWidget:new{ text = ctx.tomorrow_text, face = face(FACE_REGULAR, fsize(0.026, 9)),
            fgcolor = COLOR_TEXT, max_width = width }
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = tt:getSize().h },
            mark("tomorrow", hitbox(tt, { week = true }), ctx.tomorrow_text) })
    end
    local has_tasks = ctx.tasks_line and ctx.tasks_line ~= ""
    -- "Hoje em uma linha": quantos eventos e qual o próximo (toque abre a agenda)
    if ctx.today_line and ctx.today_line ~= "" then
        local tf = face(FACE_REGULAR, fsize(0.026, 9))
        -- numa linha só, "próximo" sai antes de cortar o nome do evento
        local today_text = ctx.today_line
        local lines_allowed = has_tasks and 1 or 2
        local probe = TextWidget:new{ text = today_text, face = tf }
        if probe:getSize().w > width * lines_allowed then
            today_text = today_text:gsub(" · próximo ", " · ", 1)
        end
        probe:free()
        local line = TextBoxWidget:new{
            text = today_text, face = tf, width = width, fgcolor = COLOR_TEXT,
            alignment = align == "left" and "left" or "center",
            -- com o botão das tarefas embaixo, uma linha só (cabe na coluna do relógio)
            height = math.floor((1 + 0.3) * tf.size + 0.5) * (has_tasks and 1 or 2),
            height_overflow_show_ellipsis = true,
        }
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, mark("today", hitbox(line, { week = true }), ctx.today_line))
    end
    -- tarefas do Mindwtr: texto do mesmo tamanho, sem negrito nem borda; o toque abre as tarefas
    if has_tasks then
        -- com tarefa atrasada, em negrito (o resto do tempo, texto normal)
        local late = (tonumber(ctx.tasks_late) or 0) > 0
        local bf = face(late and FACE_BOLD or FACE_REGULAR, fsize(0.028, 9))
        local label = TextWidget:new{ text = ctx.tasks_line .. "  ›", face = bf, fgcolor = COLOR_TEXT, max_width = width, bold = late or nil }
        -- área de toque um pouco mais alta que o texto
        local h = label:getSize().h + 2 * Size.padding.small
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = h },
            hitbox(Container:new{ dimen = Geom:new{ w = math.min(width, label:getSize().w + Size.padding.default), h = h }, label }, { tasks = true }) })
        -- lista (checklist) da tarefa em foco: só os itens pendentes, numa linha
        if ctx.checklist_line and ctx.checklist_line ~= "" then
            local lf = face(FACE_REGULAR, fsize(0.022, 8))
            local list = TextWidget:new{ text = ctx.checklist_line, face = lf, fgcolor = COLOR_MUTED, max_width = width }
            -- o toque abre a própria tarefa da lista (todos os itens); sem ela, as tarefas
            table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = list:getSize().h },
                hitbox(list, ctx.checklist_task and { task = ctx.checklist_task } or { tasks = true }) })
        end
    end
    -- leitura da semana contra a meta (tela de descanso)
    if ctx.week_goal then
        local wg = ctx.week_goal
        local Stats = require("repouso_extras").Stats
        local txt = string.format(T("Semana: %s de %s"), Stats.formatDuration(wg.secs), Stats.formatDuration(wg.goal_secs))
        goalBar(group, Container, width, txt, wg.secs / math.max(1, wg.goal_secs))
    end
    -- livros terminados no ano contra a meta anual
    if ctx.year_goal then
        local yg = ctx.year_goal
        local txt = string.format(T("%d: %d de %d livros"), yg.year or os.date("*t", now).year, yg.done or 0, yg.goal or 0)
        goalBar(group, Container, width, txt, (yg.done or 0) / math.max(1, yg.goal or 1), { reading = "year" })
    end
    return group
end

---------------------------------------------------------------------------
-- Agenda
---------------------------------------------------------------------------
local function eventRow(ev, ctx, width, row_face, time_w)
    local now = ctx.now
    local time_text
    if ev.all_day then
        time_text = T("Dia todo")
    elseif ev.start <= now and (ev.finish or ev.start) > now then
        time_text = T("Agora")
    else
        time_text = os.date("%H:%M", ev.start)
    end
    local title = ev.summary or ""
    if ctx.show_location and ev.location and ev.location ~= "" then
        title = title .. " · " .. ev.location
    end
    local h = math.floor(row_face.size * 1.55)
    -- etiqueta do calendário (só quando há mais de um)
    local tag, tag_w = nil, 0
    if ctx.calendar_tags and ev.calendar and ev.calendar ~= "" then
        -- símbolo (●, ◆…) no lugar do nome, se escolhido: ocupa menos e não corta o título
        local sym = ctx.calendar_symbols and ctx.calendar_symbols[ev.calendar]
        tag = TextWidget:new{ text = "  " .. (sym or ev.calendar), face = face(FACE_REGULAR, fsize(sym and 0.026 or 0.022, 8)),
                              fgcolor = sym and COLOR_TEXT or COLOR_SUBTLE, max_width = math.floor(width * 0.24) }
        tag_w = tag:getSize().w
    end
    local title_w = width - time_w - tag_w
    local row = HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = time_w, h = h },
            TextWidget:new{ text = time_text, face = row_face, bold = true,
                            fgcolor = COLOR_TEXT, max_width = time_w },
        },
        LeftContainer:new{
            dimen = Geom:new{ w = title_w, h = h },
            TextWidget:new{ text = title, face = row_face, fgcolor = COLOR_TEXT,
                            max_width = title_w },
        },
    }
    if tag then
        table.insert(row, RightContainer:new{ dimen = Geom:new{ w = tag_w, h = h }, tag })
    end
    return row, h
end

--- Faixa da semana como texto (para saber se mudou de um minuto para o outro).
function DashboardView.weekStripText(strip)
    local parts = {}
    for _, d in ipairs(strip or {}) do parts[#parts + 1] = d.label .. (d.today and "*" or "") .. (d.has and "." or "") end
    return table.concat(parts, " ")
end

--- Os próximos 7 dias a partir de hoje: { label = "sáb", today, has }.
local WD_PT = { "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }
function DashboardView.weekStrip(events, now)
    local d = os.date("*t", now)
    d.hour, d.min, d.sec, d.isdst = 12, 0, 0, nil
    local noon = os.time(d)
    local has = {}
    for _, ev in ipairs(events or {}) do
        local s = ev.start
        local f = math.max(ev.finish or s, s + 1) - 1
        local t = s
        local guard = 0
        while t <= f and guard < 8 do
            has[os.date("%Y-%m-%d", t)] = true
            t = t + 86400
            guard = guard + 1
        end
        has[os.date("%Y-%m-%d", f)] = true
    end
    local out = {}
    for i = 0, 6 do
        local t = noon + i * 86400
        out[#out + 1] = { label = ((I18n and I18n.lang ~= "pt") and I18n.names("WEEKDAYS_SHORT") or WD_PT)[tonumber(os.date("%w", t)) + 1], today = i == 0, has = has[os.date("%Y-%m-%d", t)] or false }
    end
    return out
end

--- Legenda dos símbolos: "● Pessoal  ◆ Trabalho" (só os que aparecem).
function DashboardView.symbolLegend(events, symbols)
    if not symbols then return nil end
    local seen, parts = {}, {}
    for _, ev in ipairs(events or {}) do
        local sym = ev.calendar and symbols[ev.calendar]
        if sym and not seen[ev.calendar] then
            seen[ev.calendar] = true
            parts[#parts + 1] = sym .. " " .. ev.calendar
        end
    end
    if #parts < 2 then return nil end
    return table.concat(parts, "   ")
end

local function buildAgenda(ctx, width, max_height)
    local group = VerticalGroup:new{ align = "left" }
    local legend = ctx.calendar_tags and DashboardView.symbolLegend(ctx.events, ctx.calendar_symbols)
    local label = sectionLabel(T("AGENDA"), width, legend)
    table.insert(group, label)
    local used = label:getSize().h
    local k = ctx.agenda_scale or 1 -- letras maiores na agenda só de hoje
    local row_face = face(FACE_REGULAR, fsize(0.03 * k, 10))
    local day_face = face(FACE_BOLD, fsize(0.028 * k, 9))
    local msg_face = face(FACE_REGULAR, fsize(0.028 * k, 9))

    local events = ctx.events or {}
    if #events == 0 then
        local text = ctx.calendar_empty_hint
            or string.format(T("Nenhum evento nos próximos %d dias."), ctx.days_ahead or 7)
        table.insert(group, TextBoxWidget:new{
            text = text, face = msg_face, width = width, fgcolor = COLOR_SUBTLE,
        })
        return group
    end

    local time_w = TextWidget:new{ text = T("Dia todo") .. "  ", face = row_face, bold = true }
    local time_width = time_w:getSize().w
    time_w:free()

    local shown, last_day = 0, nil
    local max_events = ctx.max_events or 8
    for _, ev in ipairs(events) do
        if shown >= max_events then break end
        local day_text = DashboardView.dayLabel(math.max(ev.start, startOfDay(ctx.now)), ctx.now)
        local need_header = day_text ~= last_day
        local header, header_h
        if need_header then
            header = LeftContainer:new{
                dimen = Geom:new{ w = width, h = math.floor(day_face.size * 1.6) },
                TextWidget:new{ text = day_text, face = day_face, fgcolor = COLOR_MUTED },
            }
            header_h = header:getSize().h
        end
        local row, row_h = eventRow(ev, ctx, width, row_face, time_width)
        local needed = row_h + (header_h or 0)
        if used + needed > max_height then
            local remaining = #events - shown
            if remaining > 0 and used + row_face.size * 1.6 <= max_height then
                table.insert(group, TextWidget:new{
                    text = remaining > 1 and string.format(T("+ %d eventos"), remaining) or T("+ 1 evento"),
                    face = msg_face, fgcolor = COLOR_SUBTLE,
                })
            end
            break
        end
        if header then
            table.insert(group, header)
            last_day = day_text
        end
        -- cada evento é tocável (abre os detalhes); o resto da agenda abre a semana
        table.insert(group, hitbox(row, { event = ev }))
        used = used + needed
        shown = shown + 1
    end
    return group
end

---------------------------------------------------------------------------
-- Próximas leituras
---------------------------------------------------------------------------
local function coverWidget(book, w, h, ctx)
    local ImageWidget = require("ui/widget/imagewidget")
    local inner
    local iw, ih = math.floor(w - 2 * Size.border.thin), math.floor(h - 2 * Size.border.thin)
    -- a capa já vem reduzida ao tamanho (e guardada): não reduz a cada minuto
    local bb = ctx.show_covers and ctx.getCover and ctx.getCover(book.file, iw, ih)
    if bb then
        local ok, img = pcall(ImageWidget.new, ImageWidget, {
            image = bb,
            image_disposable = false, -- o cache de capas é dono do blitbuffer
            width = iw,
            height = ih,
            scale_factor = 0, -- ajusta mantendo a proporção
        })
        if ok then inner = img end
    end
    if not inner then
        -- placeholder tipográfico, como no SimpleUI quando falta capa
        -- título (e autor, se couber) centralizados no lugar da capa
        local inner_w = w - 2 * Size.border.thin - 2 * Size.padding.default
        local inner_h = h - 2 * Size.border.thin - 2 * Size.padding.default
        local author_face = face(FACE_REGULAR, fsize(0.017, 7))
        local author_h = book.author_text and math.floor((1 + 0.3) * author_face.size + 0.5) or 0
        local show_author = author_h > 0 and inner_h > author_h * 4
        local ph = VerticalGroup:new{ align = "center",
            TextBoxWidget:new{
                text = book.title or "",
                face = face(FACE_BOLD, fsize(0.019, 7)),
                width = inner_w,
                alignment = "center",
                fgcolor = COLOR_TEXT,
                bgcolor = COLOR_PLACEHOLDER, -- mesmo fundo da capa sem imagem
                height = inner_h - (show_author and (author_h + Size.span.vertical_default) or 0),
                height_overflow_show_ellipsis = true,
            },
        }
        if show_author then
            table.insert(ph, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(ph, TextBoxWidget:new{
                text = book.author_text, face = author_face, width = inner_w, alignment = "center",
                fgcolor = COLOR_MUTED, bgcolor = COLOR_PLACEHOLDER, height = author_h,
                height_overflow_show_ellipsis = true,
            })
        end
        inner = CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * Size.border.thin, h = h - 2 * Size.border.thin },
            ph,
        }
    end
    return FrameContainer:new{
        bordersize = Size.border.thin,
        color = COLOR_MUTED,
        padding = 0,
        margin = 0,
        background = bb and COLOR_CARD or COLOR_PLACEHOLDER,
        CenterContainer:new{
            dimen = Geom:new{ w = w - 2 * Size.border.thin, h = h - 2 * Size.border.thin },
            inner,
        },
    }
end

local function linesBox(text, f, width, lines, color, bold, alignment)
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    return TextBoxWidget:new{
        text = text or "",
        face = f,
        bold = bold,
        width = width,
        alignment = alignment or "center",
        fgcolor = color or COLOR_TEXT,
        height = lh * lines,
        height_overflow_show_ellipsis = true,
    }
end

-- Barra de progresso fina (dois filetes) + porcentagem
local function progressLine(percent, width)
    local f = face(FACE_BOLD, fsize(0.022, 8))
    local label = TextWidget:new{ text = string.format(" %d%%", math.floor(percent * 100 + 0.5)),
                                  face = f, fgcolor = COLOR_TEXT }
    local bar_w = math.max(20, math.min(math.floor(width * 0.62), width - label:getSize().w))
    local bar_h = math.max(3, Screen:scaleBySize(4))
    local done = math.floor(bar_w * percent + 0.5)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then
        table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = COLOR_TEXT })
    end
    if bar_w - done > 0 then
        table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = COLOR_LINE })
    end
    local row = HorizontalGroup:new{ align = "center", bar, label }
    local lh = math.floor((1 + 0.3) * face(FACE_REGULAR, fsize(0.023, 8)).size + 0.5)
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = lh }, row }
end

-- Quantas linhas o título ocupa (1 ou 2) na largura do cartão.
local function titleLines(title, card_w)
    local f = face(FACE_BOLD, fsize(0.026, 9))
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    local ok, tb = pcall(TextBoxWidget.new, TextBoxWidget, { text = title or "", face = f, width = card_w })
    if not ok or not tb then return 2 end
    local h = tb:getSize().h
    if tb.free then pcall(tb.free, tb) end
    return h > lh * 1.5 and 2 or 1
end

-- Linhas reservadas para os títulos de uma fileira: a do maior título, para
-- que capas, títulos e autores fiquem na mesma altura em todos os cartões
-- (sem um buraco sob títulos de uma linha só).
local function rowTitleLines(list, card_w)
    local n = 1
    for _, b in ipairs(list) do
        if n == 2 then break end
        n = math.max(n, titleLines(b.title, card_w))
    end
    return n
end

local function bookCard(book, card_w, cover_h, ctx, title_lines)
    local title_face = face(FACE_BOLD, fsize(0.026, 9))
    local meta_face = face(FACE_REGULAR, fsize(0.023, 8))
    local cover_w = math.floor(cover_h * 2 / 3)
    if cover_w > card_w then
        cover_w = card_w
        cover_h = math.floor(card_w * 3 / 2)
    end
    local group = VerticalGroup:new{ align = "center" }
    table.insert(group, CenterContainer:new{
        dimen = Geom:new{ w = card_w, h = cover_h },
        coverWidget(book, cover_w, cover_h, ctx),
    })
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, linesBox(book.title, title_face, card_w, title_lines or 2, COLOR_TEXT))
    if book.author_text then
        table.insert(group, linesBox(book.author_text, meta_face, card_w, 1, COLOR_MUTED))
    end
    if book.is_current then
        if book.percent then
            table.insert(group, progressLine(book.percent, card_w))
        else
            table.insert(group, linesBox(T("em leitura"), meta_face, card_w, 1, COLOR_SUBTLE))
        end
        if book.left_text then
            table.insert(group, linesBox(book.left_text, meta_face, card_w, 1, COLOR_SUBTLE))
        end
        if book.series_text then
            table.insert(group, linesBox(book.series_text, meta_face, card_w, 1, COLOR_SUBTLE))
        end
    elseif book.reason then
        table.insert(group, linesBox(book.reason, meta_face, card_w, 1, COLOR_SUBTLE))
    end
    return group
end

local function bookListRow(book, width)
    local f = face(FACE_REGULAR, fsize(0.03, 10))
    local text = book.title or ""
    if book.author_text then text = text .. " — " .. book.author_text end
    local reason = book.reason and ("  " .. book.reason) or ""
    -- motivo limitado a 40% da linha (um motivo longo invadia o título)
    local reason_w = TextWidget:new{ text = reason, face = face(FACE_REGULAR, fsize(0.023, 8)),
                                     fgcolor = COLOR_SUBTLE, max_width = math.max(10, math.floor(width * 0.4)) }
    local rw = math.min(reason_w:getSize().w, math.floor(width * 0.4))
    local h = math.floor(f.size * 1.7)
    return HorizontalGroup:new{
        align = "center",
        LeftContainer:new{
            dimen = Geom:new{ w = width - rw, h = h },
            TextWidget:new{ text = text, face = f, fgcolor = COLOR_TEXT, max_width = width - rw },
        },
        RightContainer:new{ dimen = Geom:new{ w = rw, h = h }, reason_w },
    }
end

local function emptyBooksText(width)
    return TextBoxWidget:new{
        text = T("Sem sugestões por enquanto. Adicione livros à sua pasta de livros."),
        face = face(FACE_REGULAR, fsize(0.028, 9)),
        width = width, fgcolor = COLOR_SUBTLE,
    }
end

--- Livros compactos com capa (painel com cartões e agenda): até dois lado a
--- lado, cada um com a capa pequena à esquerda e título, autor e progresso
--- (ou o motivo) ao lado, como o "lendo agora" do SimpleUI. nil se não couber.
local function buildCompactBooks(ctx, width, max_height)
    local list = {}
    if ctx.current_book then list[#list + 1] = setmetatable({ is_current = true }, { __index = ctx.current_book }) end
    for _, b in ipairs(ctx.books or {}) do
        if #list >= 2 then break end
        list[#list + 1] = b
    end
    if #list == 0 then return nil end
    local gap = Size.span.horizontal_default * 4
    local cell_w = #list == 2 and math.floor((width - gap) / 2) or width
    local label_h = sectionLabel("X", cell_w):getSize().h + Size.span.vertical_default
    local tf = face(FACE_BOLD, fsize(0.024, 9))
    local mf = face(FACE_REGULAR, fsize(0.021, 8))
    local cover_h = math.min(math.floor(Screen:getHeight() * 0.16), max_height - label_h)
    if cover_h < math.floor(Screen:getHeight() * 0.08) then return nil end
    local cover_w = math.floor(cover_h * 2 / 3)
    local col_gap = Size.span.horizontal_default * 2
    local text_w = cell_w - cover_w - col_gap
    if text_w < 60 then return nil end
    local cells = {}
    for i, book in ipairs(list) do
        local label
        if book.is_current then
            label = ctx.continue_reading and T("CONTINUAR ›") or T("LENDO AGORA")
        else
            label = T("PRÓXIMA LEITURA")
        end
        -- coluna de texto montada inteira antes de entrar na linha
        local col = VerticalGroup:new{ align = "left",
            linesBox(book.title, tf, text_w, 2, COLOR_TEXT, true, "left") }
        if book.author_text then table.insert(col, linesBox(book.author_text, mf, text_w, 1, COLOR_MUTED, nil, "left")) end
        if book.is_current then
            if book.series_text then table.insert(col, linesBox(book.series_text, mf, text_w, 1, COLOR_SUBTLE, nil, "left")) end
            if book.percent then
                table.insert(col, VerticalSpan:new{ width = Size.span.vertical_default })
                table.insert(col, progressLine(book.percent, text_w))
            end
            if book.left_text then table.insert(col, linesBox(book.left_text, mf, text_w, 1, COLOR_SUBTLE, nil, "left")) end
        elseif book.reason then
            table.insert(col, linesBox(book.reason, mf, text_w, 1, COLOR_SUBTLE, nil, "left"))
        end
        local row_h = math.max(cover_h, col:getSize().h)
        local row = HorizontalGroup:new{ align = "top", coverWidget(book, cover_w, cover_h, ctx),
            HorizontalSpan:new{ width = col_gap },
            LeftContainer:new{ dimen = Geom:new{ w = text_w, h = row_h }, col } }
        local cell = VerticalGroup:new{ align = "left",
            sectionLabel(label, cell_w),
            VerticalSpan:new{ width = Size.span.vertical_default },
            row,
        }
        cells[#cells + 1] = hitbox(cell, { open = book.file, current = book.is_current or nil })
        if i < #list then cells[#cells + 1] = HorizontalSpan:new{ width = gap } end
    end
    cells.align = "top"
    return HorizontalGroup:new(cells)
end
DashboardView.buildCompactBooks = buildCompactBooks

local buildBooks
function buildBooks(ctx, width, max_height)
    local books = ctx.books or {}
    if ctx.compact_covers and ctx.show_covers then
        local okc, res = pcall(buildCompactBooks, ctx, width, max_height)
        if okc and res then return res end
        if not okc then logger.warn("Repouso: livros compactos:", res) end
        ctx = setmetatable({ show_covers = false, _covers_fallback = true }, { __index = ctx })
    end
    local current = ctx.current_book
    if current then
        current = setmetatable({ is_current = true }, { __index = current })
    end

    -- modo lista (sem capas)
    if not ctx.show_covers then
        local group = VerticalGroup:new{ align = "left" }
        if current then
            table.insert(group, ctx.continue_reading
                and hitbox(sectionLabel(T("CONTINUAR ›"), width), { open = current.file, current = true })
                or sectionLabel(T("LENDO AGORA"), width))
            local sub = current.author_text
            if current.series_text then sub = (sub and (sub .. " · ") or "") .. current.series_text end
            local row = bookListRow({ title = current.title, author_text = sub,
                reason = current.percent and string.format("%d%%", math.floor(current.percent * 100 + 0.5)) or nil }, width)
            table.insert(group, hitbox(row, { open = current.file, current = true }))
        end
        table.insert(group, sectionLabel(T("PRÓXIMAS LEITURAS"), width))
        if #books == 0 then table.insert(group, emptyBooksText(width)) end
        for _, b in ipairs(books) do table.insert(group, hitbox(bookListRow(b, width), { open = b.file })) end
        return group
    end

    -- capas pequenas demais (letra grande, tela cheia): a lista sem capas lê melhor
    local min_cover = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.09)
    local function tooSmall(h)
        return h < min_cover and not ctx._covers_fallback
    end
    local function asList()
        return buildBooks(setmetatable({ show_covers = false, _covers_fallback = true }, { __index = ctx }), width, max_height)
    end
    local gap = Size.span.horizontal_default * 3
    -- respiro entre o rótulo da seção e as capas
    local label_gap = Size.span.vertical_default * 2
    local label_h = sectionLabel("X", width):getSize().h + label_gap
    -- reserva espaço para título (2 linhas) + autor + motivo/progresso
    local meta_lines = 2 + ((current and current.left_text) and 1 or 0) + ((current and current.series_text) and 1 or 0)
    local function coverHeight(card_w, title_lines)
        local text_h = math.floor(face(FACE_BOLD, fsize(0.026, 9)).size * 1.3 * (title_lines or 2)
            + face(FACE_REGULAR, fsize(0.023, 8)).size * 1.3 * meta_lines + Size.span.vertical_default)
        return math.max(40, math.min(math.floor(card_w * 1.5), max_height - label_h - text_h))
    end
    -- centraliza só na horizontal (a fileira fica colada no rótulo, como à esquerda)
    local function hcenter(widget, w)
        local pad = math.max(0, math.floor((w - widget:getSize().w) / 2))
        if pad == 0 then return widget end
        return HorizontalGroup:new{ align = "top", HorizontalSpan:new{ width = pad }, widget }
    end

    if not current then
        local group = VerticalGroup:new{ align = "left" }
        table.insert(group, sectionLabel(T("PRÓXIMAS LEITURAS"), width))
        if #books == 0 then
            table.insert(group, emptyBooksText(width))
            return group
        end
        table.insert(group, VerticalSpan:new{ width = label_gap })
        local n = #books
        local card_w = math.floor((width - gap * (n - 1)) / n)
        local tl = rowTitleLines(books, card_w)
        local cover_h = coverHeight(card_w, tl)
        if tooSmall(math.min(cover_h, math.floor(card_w * 1.5))) then return asList() end
        local row = HorizontalGroup:new{ align = "top" }
        for i, b in ipairs(books) do
            if i > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
            table.insert(row, hitbox(bookCard(b, card_w, cover_h, ctx, tl), { open = b.file }))
        end
        table.insert(group, hcenter(row, width))
        return group
    end

    -- "Lendo agora" à esquerda | filete | "Próximas leituras" à direita.
    -- Só entram as sugestões que cabem com cartões de largura confortável.
    local divider_w = 2 * gap + Size.line.thin
    local min_card = math.floor(width * 0.26)
    local max_cards = math.max(1, math.floor((width - divider_w + gap) / (min_card + gap)))
    local k = math.min(#books, math.max(0, max_cards - 1))
    local card_w
    if k > 0 then
        card_w = math.floor((width - divider_w - (k - 1) * gap) / (k + 1))
    else
        card_w = math.floor(width * 0.34)
    end
    local shown = { current }
    for i = 1, k do shown[#shown + 1] = books[i] end
    local tl = rowTitleLines(shown, card_w)
    local cover_h = coverHeight(card_w, tl)
    if tooSmall(math.min(cover_h, math.floor(card_w * 1.5))) then return asList() end
    local right_w = width - card_w - divider_w

    local left_col = VerticalGroup:new{
        align = "left",
        ctx.continue_reading and hitbox(sectionLabel(T("CONTINUAR ›"), card_w), { open = current.file, current = true })
            or sectionLabel(T("LENDO AGORA"), card_w),
        VerticalSpan:new{ width = label_gap },
        hitbox(bookCard(current, card_w, cover_h, ctx, tl), { open = current.file, current = true }),
    }
    local right_col = VerticalGroup:new{ align = "left", sectionLabel(T("PRÓXIMAS LEITURAS"), right_w),
        VerticalSpan:new{ width = label_gap } }
    if k == 0 then
        table.insert(right_col, emptyBooksText(right_w))
    else
        local row = HorizontalGroup:new{ align = "top" }
        for i = 1, k do
            if i > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
            table.insert(row, hitbox(bookCard(books[i], card_w, cover_h, ctx, tl), { open = books[i].file }))
        end
        table.insert(right_col, hcenter(row, right_w))
    end
    local h = math.max(left_col:getSize().h, right_col:getSize().h)
    return HorizontalGroup:new{
        align = "top",
        left_col,
        HorizontalSpan:new{ width = gap },
        CenterContainer:new{
            dimen = Geom:new{ w = Size.line.thin, h = h },
            LineWidget:new{ dimen = Geom:new{ w = Size.line.thin, h = math.floor(h * 0.9) }, background = COLOR_BG },
        },
        HorizontalSpan:new{ width = gap },
        right_col,
    }
end

---------------------------------------------------------------------------
-- Clima (Open-Meteo, lido do cache) — painel à direita do relógio
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Reaproveitar o bloco dos livros entre um minuto e outro (painel)
---------------------------------------------------------------------------
local function bookKey(b)
    if not b then return "-" end
    return table.concat({ tostring(b.file), tostring(b.title), tostring(b.author_text), tostring(b.reason),
        tostring(b.percent), tostring(b.left_text) }, "\2")
end

--- Chave de tudo o que o bloco dos livros mostra; igual = mesmo desenho.
function DashboardView.booksKey(ctx, width, max_height)
    local parts = { tostring(width), tostring(max_height), tostring(ctx.show_covers), tostring(ctx.compact_covers), tostring(ctx.dark),
        tostring(ctx.show_icons), tostring(ctx.continue_reading), bookKey(ctx.current_book), tostring(Screen:getWidth()), tostring(Screen:getHeight()) }
    for _, b in ipairs(ctx.books or {}) do parts[#parts + 1] = bookKey(b) end
    return table.concat(parts, "\1")
end

--[[--
`ctx.section_cache` (só o painel passa) guarda blocos já montados.
Um bloco reaproveitado devolve também as áreas de toque que tinha. Quem é
dono da memória é o cache: `free()` do bloco não faz nada enquanto ele
estiver lá; `DashboardView.sweepCache` libera os que não foram usados.
]]
local function noop() end
local function cachedSection(ctx, name, key, fn)
    local cache = ctx.section_cache
    if not cache or not current_hits then return fn() end
    local id = name .. "\0" .. key
    local e = cache[id]
    if e then
        e.used = true
        -- posições antigas não valem: são anotadas de novo quando o bloco for pintado
        -- (um bloco reaproveitado que não aparecer não deixa área de toque velha)
        for _, hb in ipairs(e.hits) do hb.hit = nil; table.insert(current_hits, hb) end
        for mid, m in pairs(e.marks) do m.rect = nil; current_marks[mid] = m end
        return e.widget
    end
    local h0 = #current_hits
    local before = {}
    for mid in pairs(current_marks) do before[mid] = true end
    local w = fn()
    if type(w) ~= "table" then return w end
    local hits, marks = {}, {}
    for i = h0 + 1, #current_hits do hits[#hits + 1] = current_hits[i] end
    for mid, m in pairs(current_marks) do if not before[mid] then marks[mid] = m end end
    local real_free = w.free
    w.free = noop
    cache[id] = { widget = w, hits = hits, marks = marks, used = true,
        release = function() if real_free then pcall(real_free, w) end end }
    return w
end

--- Antes de montar: nada está em uso.
function DashboardView.beginCache(cache)
    for _, e in pairs(cache or {}) do e.used = false end
end

--- Depois de montar (e de liberar a tela anterior): solta o que não foi usado.
--- `all` = solta tudo (tela fechando).
function DashboardView.sweepCache(cache, all)
    for id, e in pairs(cache or {}) do
        if all or not e.used then
            cache[id] = nil
            e.release()
        end
    end
end

local function cachedBooks(ctx, width, max_height)
    return cachedSection(ctx, "books", DashboardView.booksKey(ctx, width, max_height), function()
        return buildBooks(ctx, width, max_height)
    end)
end

local function deg(v)
    if not v then return "--°" end
    return string.format("%d°", math.floor(v + 0.5))
end

local function weatherUpdatedLabel(fetched_at, now)
    if not fetched_at then return "" end
    if startOfDay(fetched_at) == startOfDay(now) then
        return os.date("%H:%M", fetched_at)
    end
    return os.date("%d-%m-%Y %H:%M", fetched_at)
end

local function centeredLine(text, f, color, col_w)
    local t = TextWidget:new{ text = text, face = f, fgcolor = color or COLOR_TEXT, max_width = col_w }
    return CenterContainer:new{ dimen = Geom:new{ w = col_w, h = math.floor(f.size * 1.45) }, t }
end

local function forecastColumn(day, label, col_w)
    local Weather = require("repouso_weather")
    local small = face(FACE_REGULAR, fsize(0.022, 8))
    local bold = face(FACE_BOLD, fsize(0.022, 8))
    local group = VerticalGroup:new{ align = "center", centeredLine(label, bold, COLOR_MUTED, col_w) }
    -- ícone pequeno no lugar do nome da condição (que cortava em colunas estreitas);
    -- sem ícones, volta o texto curto
    local isz = math.floor(bold.size * 1.8)
    local icon = DashboardView.icon(Weather.icon(day.code), isz)
    if icon then
        table.insert(group, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = isz + Size.span.vertical_default }, icon })
    else
        table.insert(group, centeredLine(Weather.describe(day.code, true), small, COLOR_MUTED, col_w))
    end
    table.insert(group, centeredLine(deg(day.tmax) .. " / " .. deg(day.tmin), bold, COLOR_TEXT, col_w))
    if day.pop then
        table.insert(group, centeredLine(string.format(T("chuva %d%%"), day.pop), small, COLOR_SUBTLE, col_w))
    end
    return group
end

local function buildWeatherPanel(ctx, width)
    local small = face(FACE_REGULAR, fsize(0.022, 8))
    local group = VerticalGroup:new{ align = "left" }
    local w = ctx.weather

    -- linha de cabeçalho: CLIMA · cidade · hora da última atualização
    local sub = {}
    if ctx.weather_city and ctx.weather_city ~= "" then table.insert(sub, ctx.weather_city) end
    if w then table.insert(sub, weatherUpdatedLabel(w.fetched_at, ctx.now)) end
    local label = DashboardView.trackedText(T("CLIMA"), face(FACE_BOLD, fsize(0.020, 8)), COLOR_TEXT)
    local hrow = HorizontalGroup:new{ align = "center", label }
    if #sub > 0 then
        table.insert(hrow, TextWidget:new{
            text = "  " .. table.concat(sub, " · "), face = small, fgcolor = COLOR_SUBTLE,
            max_width = math.max(10, width - label:getSize().w),
        })
    end
    table.insert(group, hrow)

    if not w then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, TextBoxWidget:new{
            text = ctx.weather_hint or T("Sem previsão ainda. Conecte o Wi-Fi e atualize."),
            face = face(FACE_REGULAR, fsize(0.024, 8)),
            width = width, fgcolor = COLOR_SUBTLE,
        })
        return group
    end
    local Weather = require("repouso_weather")
    local cur = w.current or {}
    local today = startOfDay(ctx.now)
    local today_fc, days = nil, {}
    for _, d in ipairs(w.daily or {}) do
        local sd = startOfDay(d.date)
        if sd == today then
            today_fc = d
        elseif sd > today and #days < (ctx.forecast_days or 3) then
            table.insert(days, d)
        end
    end

    -- 1ª linha: ícone + temperatura atual à esquerda; máxima e mínima de hoje à direita
    local temp = TextWidget:new{ text = deg(cur.temp), face = face(FACE_BOLD, fsize(0.08, 20)), fgcolor = COLOR_TEXT }
    local gap = Size.span.horizontal_default * 2
    local icon_size = math.floor(temp:getSize().h * 0.72)
    local icon = DashboardView.icon(Weather.icon(cur.code, Weather.isNight(ctx.weather, ctx.now)), icon_size)
    local left = HorizontalGroup:new{ align = "center" }
    if icon then
        table.insert(left, icon)
        table.insert(left, HorizontalSpan:new{ width = gap })
    end
    table.insert(left, temp)
    local minmax_inline = false
    local row_h = left:getSize().h
    local top_row = left
    if today_fc and today_fc.tmax then
        local mm_face = face(FACE_REGULAR, fsize(0.023, 8))
        local mm_bold = face(FACE_BOLD, fsize(0.023, 8))
        local function mmLine(lbl, v)
            return HorizontalGroup:new{ align = "center",
                TextWidget:new{ text = lbl .. " ", face = mm_face, fgcolor = COLOR_MUTED },
                TextWidget:new{ text = deg(v), face = mm_bold, fgcolor = COLOR_TEXT } }
        end
        local mm = VerticalGroup:new{ align = "right", mmLine(T("máx"), today_fc.tmax), mmLine(T("mín"), today_fc.tmin) }
        if left:getSize().w + gap + mm:getSize().w <= width then
            minmax_inline = true
            row_h = math.max(row_h, mm:getSize().h)
            top_row = OverlapGroup:new{
                dimen = Geom:new{ w = width, h = row_h },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = row_h }, left },
                RightContainer:new{ dimen = Geom:new{ w = width, h = row_h }, mm },
            }
        end
    end
    table.insert(group, top_row)

    -- 2ª: a condição, em negrito, na largura toda (até 2 linhas)
    local desc_face = face(FACE_BOLD, fsize(0.025, 8))
    local desc_text = Weather.describe(cur.code)
    if desc_text ~= "" then
        table.insert(group, TextBoxWidget:new{
            text = desc_text, face = desc_face, width = width, fgcolor = COLOR_TEXT, alignment = "left",
        })
    end

    -- detalhes em linhas curtas: chuva e umidade; sensação e vento
    local lines = {}
    if not minmax_inline and today_fc and today_fc.tmax then
        table.insert(lines, { deg(today_fc.tmax) .. " / " .. deg(today_fc.tmin) })
    end
    -- 1ª linha: a chuva (hora prevista nas próximas 12 h, ou chance e volume do dia)
    -- 2ª: sensação e umidade (o vento fica na janela do clima)
    local l1, l2 = {}, {}
    local rain_at = Weather.rainText and Weather.rainText(w, ctx.now)
    if rain_at then
        table.insert(l1, rain_at)
    elseif today_fc and today_fc.pop then
        table.insert(l1, string.format(T("chuva %d%%"), today_fc.pop))
        if today_fc.rain_mm and today_fc.rain_mm >= 1 then
            table.insert(l1, string.format("%d mm", math.floor(today_fc.rain_mm + 0.5)))
        end
    end
    -- aviso de calor/frio (ou UV muito alto) toma o lugar de sensação e umidade
    local alert = ctx.weather_alert
    if not alert then
        if cur.feels then table.insert(l2, T("sensação ") .. deg(cur.feels)) end
        if cur.humidity then table.insert(l2, string.format(T("umidade %d%%"), math.floor(cur.humidity + 0.5))) end
    end
    table.insert(lines, l1)
    table.insert(lines, l2)
    for _, l in ipairs(lines) do
        if #l > 0 then
            table.insert(group, TextWidget:new{
                text = table.concat(l, " · "), face = small, fgcolor = COLOR_MUTED, max_width = width,
            })
        end
    end
    if alert then
        table.insert(group, TextWidget:new{
            text = alert, face = face(FACE_BOLD, fsize(0.022, 8)), fgcolor = COLOR_TEXT, max_width = width,
        })
    end

    -- gráfico das próximas 12 horas no lugar dos próximos dias (se houver
    -- previsão por hora)
    if ctx.weather_graph then
        local okg, graph = pcall(DashboardView.miniHourGraph, ctx, width)
        if okg and graph then
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default * 2 })
            table.insert(group, graph)
            return group
        end
    end
    -- previsão dos próximos dias (só as colunas que cabem com folga), sob um filete
    local probe = TextWidget:new{ text = "chuva 99%", face = small }
    local min_col = probe:getSize().w + 2
    probe:free()
    local n = math.min(#days, math.max(0, math.floor(width / min_col)))
    if n > 0 then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = COLOR_BG })
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        local col_w = math.floor(width / n)
        local cols = HorizontalGroup:new{ align = "top" }
        for i = 1, n do
            local d = days[i]
            local lbl = DashboardView.dayLabel(d.date, ctx.now):match("^[^,]+")
            table.insert(cols, forecastColumn(d, lbl, col_w))
        end
        table.insert(group, cols)
    end
    return group
end

-- Relógio à esquerda + clima à direita, separados por um filete vertical
--- Tarefas de hoje (nome) para a sobra da coluna do relógio. nil se não cabe.
function DashboardView.sideTasks(ctx, width, room)
    local list = ctx.side_tasks
    if not list or #list == 0 or not room then return nil end
    local f = face(FACE_REGULAR, fsize(0.024, 8))
    local lf = face(FACE_BOLD, fsize(0.019, 7))
    local line_h = math.floor(f.size * 1.55)
    local gap = Size.span.vertical_large
    local label = TextWidget:new{ text = T("TAREFAS DE HOJE"), face = lf, fgcolor = COLOR_MUTED, max_width = width }
    local label_h = label:getSize().h + Size.span.vertical_default
    local n = math.floor((room - gap - label_h) / line_h)
    if n < 1 then label:free(); return nil end
    n = math.min(n, #list)
    local g = VerticalGroup:new{ align = "left",
        VerticalSpan:new{ width = gap },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = label_h }, label } }
    for i = 1, n do
        local it = list[i]
        local more = (i == n and #list > n) and string.format("  +%d", #list - n) or ""
        local tw = TextWidget:new{ text = "○ " .. tostring(it.title or "") .. more, face = f,
            fgcolor = COLOR_TEXT, max_width = width }
        table.insert(g, hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, tw },
            it.order and { task = it } or { tasks = true }))
    end
    return mark("side_tasks", g, tostring(n))
end

local function buildHero(ctx, width)
    local left_w = math.floor(width * 0.54)
    local gap = Size.span.horizontal_default * 3
    local right_w = width - left_w - 2 * gap - Size.line.thin
    local scales = { small = 0.14, medium = 0.17, large = 0.20 }
    local clock = buildClock(ctx, left_w, scales, "left", 0.031)
    local ok, panel = pcall(buildWeatherPanel, ctx, right_w)
    if not ok then
        logger.warn("Repouso: erro ao montar clima:", panel)
        panel = TextWidget:new{ text = T("Clima indisponível"), face = face(FACE_REGULAR, fsize(0.024, 8)), fgcolor = COLOR_SUBTLE }
    end
    panel = hitbox(panel, { weather = true })
    -- o clima costuma ser mais alto que o relógio: a sobra embaixo do
    -- relógio recebe as tarefas de hoje pelo nome (toque abre a tarefa)
    local okside, side = pcall(DashboardView.sideTasks, ctx, left_w, panel:getSize().h - clock:getSize().h)
    if okside and side then
        clock = VerticalGroup:new{ align = "left", clock, side }
    elseif not okside then
        logger.warn("Repouso: tarefas ao lado do clima:", side)
    end
    local h = math.max(clock:getSize().h, panel:getSize().h)
    return HorizontalGroup:new{
        align = "center",
        LeftContainer:new{ dimen = Geom:new{ w = left_w, h = h }, clock },
        HorizontalSpan:new{ width = gap },
        LineWidget:new{ dimen = Geom:new{ w = Size.line.thin, h = math.floor(h * 0.85) }, background = COLOR_BG },
        HorizontalSpan:new{ width = gap },
        LeftContainer:new{ dimen = Geom:new{ w = right_w, h = h }, panel },
    }
end

---------------------------------------------------------------------------
-- Trecho grifado do dia
---------------------------------------------------------------------------
local function buildQuote(ctx, width, max_height)
    local q = ctx.quote
    if not q or not q.text then return nil end
    local qf = face(FACE_REGULAR, fsize(0.025, 9))
    local sf = face(FACE_REGULAR, fsize(0.022, 8))
    local lh = math.floor((1 + 0.3) * qf.size + 0.5)
    local src_h = math.floor(sf.size * 1.5)
    local label_h = math.floor(face(FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    -- com folga: rótulo + até 4 linhas; apertado: sem rótulo, 2 linhas
    local with_label = max_height - src_h - label_h >= 3 * lh
    local lines = math.floor((max_height - src_h - (with_label and label_h or 0)) / lh)
    if lines < 2 then return nil end
    lines = math.min(lines, 4)
    local text = "“" .. q.text .. "”"
    local box = TextBoxWidget:new{
        text = text, face = qf, width = width, fgcolor = COLOR_MUTED,
        alignment = "left", height = lh * lines, height_overflow_show_ellipsis = true,
    }
    -- ajusta a altura ao texto quando ele é curto
    local ok, n = pcall(function() return box:getVisLineCount() end)
    if ok and type(n) == "number" and n > 0 and n < lines then
        box:free()
        box = TextBoxWidget:new{ text = text, face = qf, width = width,
            fgcolor = COLOR_MUTED, alignment = "left", height = lh * n }
    end
    local src = q.title or ""
    if q.author and q.author ~= "" then src = src .. " — " .. q.author end
    local group = VerticalGroup:new{ align = "left" }
    if with_label then table.insert(group, sectionLabel(T("TRECHO DO DIA"), width)) end
    table.insert(group, box)
    table.insert(group, LeftContainer:new{
        dimen = Geom:new{ w = width, h = src_h },
        TextWidget:new{ text = src, face = sf, fgcolor = COLOR_SUBTLE, max_width = width },
    })
    -- 5.3: no painel, tocar no trecho mostra outro grifo
    if ctx.mode == "standby" then return hitbox(group, { quote = true }) end
    return group
end

---------------------------------------------------------------------------
-- Montagem da página
---------------------------------------------------------------------------
--[[--
ctx = {
    mode = "screensaver" | "standby",
    now = os.time(),
    events = { ocorrências },
    books = { sugestões },
    current_book, stats, quote,
    getCover = function(file) -> Blitbuffer|nil,
    show_covers, show_battery, show_location, clock_bold, calendar_tags,
    show_agenda, show_books (nil = true), section_order = "agenda" | "books",
    clock_size = "small"|"medium"|"large",
    locked_clock = "lock"|"none"|"clock" (só no modo screensaver),
    days_ahead, max_events, calendar_empty_hint,
}
]]
--- Rede de segurança: apaga as medidas guardadas de todos os grupos da
--- árvore. O KOReader mede um grupo uma vez e guarda a posição de cada
--- filho; um filho incluído depois da medida ficava sem posição e a pintura
--- fechava o KOReader ("horizontalgroup.lua:51"). Com as medidas apagadas,
--- a pintura mede de novo com todos os filhos.
function DashboardView.relayout(w, seen, depth)
    seen, depth = seen or {}, depth or 0
    if type(w) ~= "table" or seen[w] or depth > 60 then return w end
    seen[w] = true
    if type(w.resetLayout) == "function" and w._offsets ~= nil then pcall(w.resetLayout, w) end
    for _, child in ipairs(w) do
        if type(child) == "table" then DashboardView.relayout(child, seen, depth + 1) end
    end
    return w
end

function DashboardView.build(ctx)
    applyPalette(ctx.dark)
    pcall(DashboardView.resolveFonts)
    DashboardView.icons_enabled = ctx.show_icons ~= false
    local fs = tonumber(ctx.font_scale)
    DashboardView.font_scale = (fs and fs >= 0.8 and fs <= 1.3) and fs or 1
    current_hits = {}
    current_marks = {}
    local hits, marks = current_hits, current_marks
    local ok_build, result = pcall(DashboardView._build, ctx)
    current_hits, current_marks = nil, nil
    if not ok_build then error(result, 0) end
    result.repouso_hits = hits
    result.repouso_marks = marks
    result.repouso_clock = marks.clock
    pcall(DashboardView.relayout, result)
    local oks, sig = pcall(DashboardView.signature, result, ctx)
    result.repouso_sig = oks and sig or nil
    return result
end

--- Tela de emergência: o livro que está sendo lido (capa e título), a data,
--- a hora do bloqueio e a bateria. Usada quando as outras versões falham.
--- `book` (opcional): { title, author, cover = blitbuffer }. Cada parte é
--- protegida: se a capa falhar fica só o título; se o título falhar, só a data.
function DashboardView.buildMinimal(now, battery, book)
    applyPalette(false)
    now = now or os.time()
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local w = math.floor(sw * 0.88)
    local group = VerticalGroup:new{ align = "center" }
    local gap = math.floor(sh * 0.015)
    local function line(text, f, color)
        local tw = TextWidget:new{ text = text, face = f, fgcolor = color or COLOR_TEXT, max_width = w }
        table.insert(group, tw)
        table.insert(group, VerticalSpan:new{ width = gap })
    end
    if type(book) == "table" then
        if book.cover then
            pcall(function()
                local ImageWidget = require("ui/widget/imagewidget")
                local ch = math.floor(sh * 0.36)
                local cw = math.floor(ch * 2 / 3)
                -- a capa vem do KOReader só para esta tela (book.cover_owned):
                -- o ImageWidget reduz e libera ao fechar
                local img = ImageWidget:new{ image = book.cover, image_disposable = book.cover_owned and true or false,
                    width = cw, height = ch, scale_factor = 0 }
                table.insert(group, FrameContainer:new{ bordersize = Size.border.thin, color = COLOR_LINE,
                    padding = 0, margin = 0, background = COLOR_BG, img })
                table.insert(group, VerticalSpan:new{ width = gap * 2 })
            end)
        end
        if type(book.title) == "string" and book.title ~= "" then
            pcall(line, book.title, face(FACE_BOLD, fsize(0.034, 11)))
            if type(book.author) == "string" and book.author ~= "" then
                pcall(line, book.author, face(FACE_REGULAR, fsize(0.026, 9)), COLOR_MUTED)
            end
            table.insert(group, VerticalSpan:new{ width = gap * 2 })
        end
    end
    line(DashboardView.formatLongDate(now), face(FACE_BOLD, fsize(0.045, 14)))
    line(T("bloqueado às ") .. os.date("%H:%M", now), face(FACE_REGULAR, fsize(0.030, 10)), COLOR_MUTED)
    if battery then line(string.format(T("Bateria %d%%"), battery), face(FACE_REGULAR, fsize(0.026, 9)), COLOR_MUTED) end
    local view = CenterContainer:new{ dimen = Geom:new{ w = sw, h = sh }, group }
    pcall(DashboardView.relayout, view)
    view.repouso_hits = {}
    view.repouso_marks = {}
    return view
end

---------------------------------------------------------------------------
-- 4.0: modelos da tela de descanso (Capa, Mínima) e páginas do painel
---------------------------------------------------------------------------
local function screenFrame(content, sw, sh, margin, margin_b, width, height)
    return FrameContainer:new{
        width = sw, height = sh, bordersize = 0, padding = 0, margin = 0, background = COLOR_BG,
        CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh - (margin_b - margin) },
            LeftContainer:new{ dimen = Geom:new{ w = width, h = height }, content },
        },
    }
end

local function centerLine(text, f, color, width, bold)
    local tw = TextWidget:new{ text = text, face = f, fgcolor = color or COLOR_TEXT, max_width = width, bold = bold }
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = tw:getSize().h }, tw }
end

--- Primeiro evento ainda por vir (ou em andamento) hoje: "14:00 Reunião".
function DashboardView.nextEventText(events, now)
    local eod = startOfDay(now) + 86400
    for _, ev in ipairs(events or {}) do
        if not ev.all_day and (ev.finish or ev.start) > now and ev.start < eod then
            return os.date("%H:%M", ev.start) .. " " .. (ev.summary or "")
        end
    end
    return nil
end

--- Mínima: a data grande, a hora do bloqueio, o próximo compromisso e a bateria.
local function buildMinimalTemplate(ctx, width, height)
    local now = ctx.now
    local group = VerticalGroup:new{ align = "center" }
    local gap = math.floor(height * 0.025)
    local wd = DashboardView.formatLongDate(now)
    local comma = wd:find(",")
    local day_name = comma and wd:sub(1, comma - 1) or wd
    local rest = comma and wd:sub(comma + 2) or ""
    table.insert(group, hitbox(centerLine(day_name, face(FACE_BOLD, fsize(0.075, 20)), COLOR_TEXT, width), { month = true }))
    if rest ~= "" then table.insert(group, centerLine(rest, face(FACE_REGULAR, fsize(0.045, 14)), COLOR_MUTED, width)) end
    table.insert(group, VerticalSpan:new{ width = gap })
    table.insert(group, centerLine(T("bloqueado às ") .. os.date("%H:%M", now), face(FACE_REGULAR, fsize(0.030, 10)), COLOR_MUTED, width))
    local next_text = ctx.tomorrow_text or DashboardView.nextEventText(ctx.events, now)
    if next_text and next_text ~= "" then
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, LineWidget:new{ dimen = Geom:new{ w = math.floor(width * 0.3), h = Size.line.thin }, background = COLOR_BG })
        table.insert(group, VerticalSpan:new{ width = gap * 2 })
        table.insert(group, mark("next", hitbox(centerLine(next_text, face(FACE_REGULAR, fsize(0.034, 11)), COLOR_TEXT, width), { week = true }), next_text))
    end
    if ctx.show_battery then
        local okp, cap = pcall(function() return Device:getPowerDevice():getCapacity() end)
        if okp and tonumber(cap) then
            local txt = string.format(T("Bateria %d%%"), cap)
            if ctx.battery_days then txt = txt .. string.format(" · ~%d %s", ctx.battery_days, ctx.battery_days == 1 and T("dia") or T("dias")) end
            table.insert(group, VerticalSpan:new{ width = gap * 2 })
            table.insert(group, centerLine(txt, face(FACE_REGULAR, fsize(0.024, 8)), cap < 15 and COLOR_TEXT or COLOR_MUTED, width, cap < 15 or nil))
        end
    end
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = height }, group }
end

--- Capa: o livro em leitura em tamanho grande, com título, progresso e a data.
local function buildCoverTemplate(ctx, width, height)
    local book = ctx.current_book or (ctx.books and ctx.books[1])
    if not book then return nil end
    local top = buildTopBar(ctx, width)
    local tf = face(FACE_BOLD, fsize(0.034, 11))
    local mf = face(FACE_REGULAR, fsize(0.026, 9))
    local date = DashboardView.formatLongDate(ctx.now) .. " · " .. T("bloqueado às ") .. os.date("%H:%M", ctx.now)
    -- texto embaixo: título (2 linhas), autor, progresso, faltam, data
    local text_h = math.floor(tf.size * 1.3) * 2 + math.floor(mf.size * 1.4) * 4 + Size.span.vertical_large * 3
    local cover_h = math.max(60, height - top:getSize().h - text_h - Size.span.vertical_large * 2)
    local cover_w = math.floor(cover_h * 2 / 3)
    if cover_w > width then cover_w = width; cover_h = math.floor(width * 3 / 2) end
    local group = VerticalGroup:new{ align = "center",
        top,
        VerticalSpan:new{ width = Size.span.vertical_large },
        hitbox(CenterContainer:new{ dimen = Geom:new{ w = width, h = cover_h }, coverWidget(book, cover_w, cover_h, ctx) },
            { open = book.file, current = ctx.current_book ~= nil }),
        VerticalSpan:new{ width = Size.span.vertical_large },
        linesBox(book.title, tf, width, 2, COLOR_TEXT),
    }
    if book.author_text then table.insert(group, linesBox(book.author_text, mf, width, 1, COLOR_MUTED)) end
    if ctx.current_book and book.percent then table.insert(group, progressLine(book.percent, width)) end
    if ctx.current_book and book.left_text then table.insert(group, linesBox(book.left_text, mf, width, 1, COLOR_SUBTLE)) end
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, linesBox(date, mf, width, 1, COLOR_MUTED))
    if ctx.tomorrow_text then table.insert(group, linesBox(ctx.tomorrow_text, mf, width, 1, COLOR_TEXT)) end
    return group
end

--- 5.1: grifo do dia. Um trecho grifado em letra grande no meio da tela,
--- com a data e a hora do bloqueio em cima e o livro embaixo. A letra é a
--- maior que deixa o trecho inteiro caber; trecho enorme: a menor, com "…".
DashboardView.QUOTE_SIZES = { 0.052, 0.046, 0.040, 0.035, 0.031, 0.028 }
local function buildQuoteTemplate(ctx, width, height)
    local q = ctx.quote
    if not (q and q.text and q.text ~= "") then return nil end
    local now = ctx.now
    local top = VerticalGroup:new{ align = "center" }
    table.insert(top, centerLine(DashboardView.formatLongDate(now), face(FACE_BOLD, fsize(0.036, 12)), COLOR_TEXT, width))
    if ctx.locked_clock == "clock" then
        table.insert(top, centerLine(os.date("%H:%M", now), face(FACE_BOLD, fsize(0.070, 20)), COLOR_TEXT, width))
    elseif ctx.locked_clock ~= "none" then
        table.insert(top, centerLine(T("bloqueado às ") .. os.date("%H:%M", now), face(FACE_REGULAR, fsize(0.026, 9)), COLOR_MUTED, width))
    end
    local sf = face(FACE_REGULAR, fsize(0.026, 9))
    local src = q.title or ""
    if q.author and q.author ~= "" then src = (src ~= "" and (src .. " — ") or "") .. q.author end
    local src_h = src ~= "" and math.floor(sf.size * 1.5) * 2 or 0
    local gap = math.floor(height * 0.04)
    local inner = math.floor(width * 0.9)
    local avail = height - top:getSize().h - src_h - gap * 3
    if avail < 40 then return nil end
    local text = "“" .. q.text .. "”"
    local box
    for _, r in ipairs(DashboardView.QUOTE_SIZES) do
        local qf = face(FACE_REGULAR, fsize(r, 10))
        local b = TextBoxWidget:new{ text = text, face = qf, width = inner, alignment = "center", fgcolor = COLOR_TEXT }
        if b:getSize().h <= avail then box = b; break end
        b:free()
    end
    if not box then
        local qf = face(FACE_REGULAR, fsize(DashboardView.QUOTE_SIZES[#DashboardView.QUOTE_SIZES], 10))
        local lh = math.floor((1 + 0.3) * qf.size + 0.5)
        box = linesBox(text, qf, inner, math.max(1, math.floor(avail / lh)), COLOR_TEXT)
    end
    local group = VerticalGroup:new{ align = "center",
        top,
        VerticalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = avail + gap }, box },
    }
    if src ~= "" then table.insert(group, linesBox(src, sf, inner, 2, COLOR_MUTED)) end
    if ctx.tomorrow_text then
        table.insert(group, VerticalSpan:new{ width = math.floor(gap / 2) })
        table.insert(group, linesBox(ctx.tomorrow_text, sf, width, 1, COLOR_TEXT))
    end
    return group
end
DashboardView._buildQuoteTemplate = buildQuoteTemplate

--- Pontos das páginas do painel ("● ○ ○ ○"); o toque num ponto vai à página.
-- (a página Leitura saiu na 4.5.0: cartões, barras da semana e a janela
-- "Leitura da semana" mostram o mesmo sem uma página a mais)
DashboardView.PAGES = { "today", "week", "tasks", "news" }
DashboardView.PAGE_TITLES = { today = "Hoje", week = "Semana", tasks = "Tarefas", news = "Notícias" }
-- Barra de abas embaixo, como a barra de navegação do SimpleUI: ícone (Solar)
-- e nome; a aba atual em negrito com um traço grosso em cima.
local NAV_ICONS = { today = "nav_hoje", week = "nav_semana", tasks = "nav_tarefas", news = "qa_noticias" }
local function pageDots(ctx, width)
    local pages = ctx.pages or DashboardView.PAGES
    local f = face(FACE_REGULAR, fsize(0.021, 8))
    local bf = face(FACE_BOLD, fsize(0.021, 8))
    local isz = math.floor(f.size * 1.25)
    local bar_h = math.max(2, Size.line.thick or 2)
    local row = HorizontalGroup:new{ align = "top" }
    local cell_w = math.floor(width / math.max(1, #pages))
    for _, p in ipairs(pages) do
        local cur = p == (ctx.page or "today")
        local tw = TextWidget:new{ text = T(DashboardView.PAGE_TITLES[p] or p),
            face = cur and bf or f, fgcolor = cur and COLOR_TEXT or COLOR_SUBTLE, bold = cur or nil, max_width = cell_w }
        local cell = VerticalGroup:new{ align = "center",
            LineWidget:new{ dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h }, background = cur and COLOR_TEXT or COLOR_BG },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(NAV_ICONS[p] or "nav_hoje", isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, tw)
        table.insert(row, hitbox(CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = cell:getSize().h }, cell }, { page = p }))
    end
    local group = VerticalGroup:new{ align = "left",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = COLOR_BG },
        row,
    }
    return mark("pages", group, ctx.page or "today")
end
DashboardView.pageDots = pageDots

--- Rodapé da tela de descanso: filete fino, cadeado e como voltar. É o que
--- separa à primeira vista a tela de descanso (Kindle bloqueado) do painel
--- (que tem as abas e áreas tocáveis no mesmo lugar).
local function lockFooter(ctx, width)
    if not ctx.lock_hint then return nil end
    local f = face(FACE_REGULAR, fsize(0.021, 8))
    local isz = math.floor(f.size * 1.15)
    local icon = DashboardView.icon("cadeado", isz)
    local gap = icon and math.max(4, math.floor(isz * 0.4)) or 0
    local tw = TextWidget:new{ text = ctx.lock_hint, face = f, fgcolor = COLOR_MUTED,
        max_width = width - (icon and (isz + gap) or 0) }
    local h = math.max(isz, tw:getSize().h)
    local row = icon and HorizontalGroup:new{ align = "center", icon, HorizontalSpan:new{ width = gap }, tw }
        or HorizontalGroup:new{ align = "center", tw }
    return VerticalGroup:new{ align = "center",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = COLOR_LINE },
        VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = h }, row },
    }
end
DashboardView.lockFooter = lockFooter

local ACCENTS = { ["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["é"] = "É", ["ê"] = "Ê", ["í"] = "Í",
    ["ó"] = "Ó", ["ô"] = "Ô", ["õ"] = "Õ", ["ú"] = "Ú", ["ç"] = "Ç", ["ñ"] = "Ñ", ["ü"] = "Ü" }
--- Maiúsculas também nas letras acentuadas ("amanhã" → "AMANHÃ").
function DashboardView.upper(s)
    s = tostring(s or ""):upper()
    return (s:gsub("\195[\128-\191]", function(c) return ACCENTS[c] or c end))
end

--- Semana: os próximos 7 dias, um bloco por dia.
--- Ponto ou barra de cantos arredondados (nada de tamanho zero).
local function pill(w, h, color)
    w, h = math.max(1, math.floor(w)), math.max(1, math.floor(h))
    -- o tamanho vem do filho: o FrameContainer do KOReader ignora width/height
    -- no getSize (só os usa para pintar)
    return FrameContainer:new{ width = w, height = h, bordersize = 0, padding = 0, margin = 0,
        radius = math.floor(math.min(w, h) / 2), background = color,
        Widget:new{ dimen = Geom:new{ w = w, h = h } } }
end
DashboardView.pill = pill

--- Barra de progresso arredondada: trilho cinza e a parte feita em preto.
local function progressPill(frac, width, h)
    frac = math.max(0, math.min(1, frac or 0))
    local done = math.floor(width * frac + 0.5)
    local track = pill(width, h, COLOR_LINE)
    if done < h then return track end -- menos que um ponto: só o trilho
    return OverlapGroup:new{ dimen = Geom:new{ w = width, h = h }, track, pill(done, h, COLOR_TEXT) }
end
DashboardView.progressPill = progressPill

--- Semana de leitura em barras (página Semana): minutos de cada um dos
--- últimos 7 dias, hoje por último e em negrito; total e média no rótulo.
function DashboardView.weekBars(ctx, width)
    local wk = ctx.reading_week
    if not wk or not wk.days or #wk.days ~= 7 then return nil end
    local Stats = require("repouso_extras").Stats
    local small = face(FACE_REGULAR, fsize(0.019, 7))
    local small_b = face(FACE_BOLD, fsize(0.019, 7))
    local day_f = face(FACE_REGULAR, fsize(0.021, 8))
    local day_b = face(FACE_BOLD, fsize(0.021, 8))
    local total = wk.total or 0
    local right = total > 0 and string.format(T("%s · média %s"), Stats.formatDuration(total),
        Stats.formatDuration(math.floor(total / 7))) or T("nada lido ainda")
    local g = VerticalGroup:new{ align = "left", sectionLabel(T("LEITURA DA SEMANA"), width, right) }
    local col_w = math.floor(width / 7)
    local bar_w = math.max(6, math.floor(col_w * 0.24))
    local bar_max = math.max(30, math.floor(width * 0.17))
    local val_h = math.floor(small.size * 1.5)
    local best = math.max(60, wk.best or 0)
    local wds = (I18n and I18n.lang ~= "pt") and I18n.names("WEEKDAYS_SHORT") or WD_PT
    local row = HorizontalGroup:new{ align = "bottom" }
    for i, d in ipairs(wk.days) do
        local secs = d.secs or 0
        local today = i == 7
        local read = secs >= 60
        -- altura da barra proporcional ao melhor dia; sem leitura, um traço
        local bh = read and math.max(bar_w, math.floor(bar_max * math.min(1, secs / best) + 0.5)) or 3
        local col = VerticalGroup:new{ align = "center", VerticalSpan:new{ width = bar_max - bh } }
        -- os minutos logo acima da barra
        if read then
            table.insert(col, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = val_h },
                TextWidget:new{ text = tostring(math.floor(secs / 60)), face = today and small_b or small,
                    fgcolor = COLOR_TEXT, max_width = col_w } })
        else
            table.insert(col, VerticalSpan:new{ width = val_h })
        end
        table.insert(col, pill(bar_w, bh, read and COLOR_TEXT or COLOR_LINE))
        table.insert(col, VerticalSpan:new{ width = 4 })
        local wd = wds[tonumber(os.date("%w", d.day or ctx.now)) + 1] or "?"
        table.insert(col, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = math.floor(day_f.size * 1.5) },
            TextWidget:new{ text = today and T("hoje") or wd, face = today and day_b or day_f,
                fgcolor = today and COLOR_TEXT or COLOR_SUBTLE, max_width = col_w } })
        table.insert(row, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    table.insert(g, row)
    return hitbox(g, { reading = true })
end

local function buildWeekPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(FACE_REGULAR, fsize(0.026, 9))
    local ff = face(FACE_REGULAR, fsize(0.024, 8))
    local time_w = TextWidget:new{ text = T("Dia todo") .. "  ", face = rf, bold = true }:getSize().w
    local by_day = {}
    local today = startOfDay(ctx.now)
    for _, ev in ipairs(ctx.events or {}) do
        local d = math.max(today, startOfDay(ev.start))
        if d < today + 14 * 86400 then
            by_day[d] = by_day[d] or {}
            table.insert(by_day[d], ev)
        end
    end
    local used = 0
    local label_h = sectionLabel("X", width):getSize().h
    local free_h = math.floor(ff.size * 1.8)
    -- a semana de leitura fica embaixo; os dias usam o resto da altura
    local bars
    if ctx.reading_week then
        local okb, b = pcall(DashboardView.weekBars, ctx, width)
        if okb and b then
            local bh = b:getSize().h + Size.span.vertical_large * 2
            if max_h - bh >= label_h * 4 then
                bars, max_h = b, max_h - bh
            else
                b:free()
            end
        elseif not okb then
            logger.warn("Repouso: semana em barras:", b)
        end
    end
    -- os 7 dias sempre aparecem (os livres numa linha discreta); com espaço
    -- sobrando, seguem os dias com eventos da semana seguinte
    local next_header = false
    for i = 0, 13 do
        local d = startOfDay(today + i * 86400 + 12 * 3600)
        local list = by_day[d]
        local name = DashboardView.upper(DashboardView.dayLabel(d + 12 * 3600, ctx.now))
        if i >= 7 and list and not next_header then
            if used + label_h * 3 > max_h then break end
            next_header = true
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large })
            table.insert(group, sectionLabel(T("SEMANA SEGUINTE"), width))
            used = used + label_h + Size.span.vertical_large
        end
        if list then
            if used + label_h * 2 > max_h then break end
            table.insert(group, sectionLabel(name, width))
            used = used + label_h
            for _, ev in ipairs(list) do
                local row, h = eventRow(ev, ctx, width, rf, time_w)
                if used + h > max_h then break end
                table.insert(group, hitbox(row, { event = ev }))
                used = used + h
            end
        elseif i < 7 then
            if used + free_h > max_h then break end
            table.insert(group, LeftContainer:new{ dimen = Geom:new{ w = width, h = free_h },
                TextWidget:new{ text = DashboardView.sentence(name) .. "  ·  " .. T("livre"), face = ff, fgcolor = COLOR_SUBTLE, max_width = width } })
            used = used + free_h
        end
    end
    if bars then
        table.insert(group, VerticalSpan:new{ width = math.max(0, max_h - used) + Size.span.vertical_large * 2 })
        table.insert(group, bars)
    end
    return group
end

local TASK_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "next", "PRÓXIMAS AÇÕES" },
    { "later", "PRÓXIMOS PRAZOS" }, { "waiting", "AGUARDANDO" },
}

--- Linhas de tarefas por grupo até `max_h`; `tap` = cada linha abre a tarefa.
local function taskRows(group, sel, width, max_h, parts, tap)
    local rf = face(FACE_REGULAR, fsize(0.027, 9))
    local sf = face(FACE_REGULAR, fsize(0.022, 8))
    local used, any = 0, false
    local label_h = sectionLabel("X", width):getSize().h
    for _, part in ipairs(parts) do
        local list = sel[part[1]] or {}
        if #list > 0 and used + label_h * 2 <= max_h then
            any = true
            table.insert(group, sectionLabel(T(part[2]), width))
            used = used + label_h
            for _, it in ipairs(list) do
                local h = math.floor(rf.size * 1.7)
                if used + h > max_h then break end
                local due = it.due_text
                local due_w = 0
                local due_widget
                if due then
                    due_widget = TextWidget:new{ text = "  " .. due, face = sf, fgcolor = it.overdue and COLOR_TEXT or COLOR_SUBTLE,
                        bold = it.overdue or nil, max_width = math.floor(width * 0.35) }
                    due_w = due_widget:getSize().w
                end
                local row = HorizontalGroup:new{ align = "center",
                    LeftContainer:new{ dimen = Geom:new{ w = width - due_w, h = h },
                        TextWidget:new{ text = "□  " .. (it.title or ""), face = rf, fgcolor = COLOR_TEXT, max_width = width - due_w } },
                }
                if due_widget then table.insert(row, RightContainer:new{ dimen = Geom:new{ w = due_w, h = h }, due_widget }) end
                table.insert(group, tap and hitbox(row, { task = it }) or row)
                used = used + h
            end
        end
    end
    return used, any
end

--- Tarefas: foco, para hoje, próximas, prazos, aguardando e projetos.
local function buildTasksPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(FACE_REGULAR, fsize(0.027, 9))
    local sel = ctx.task_list
    if not sel then
        table.insert(group, TextBoxWidget:new{ text = T("Configure o Mindwtr em Repouso › Agenda e tarefas para ver suas tarefas aqui."),
            face = rf, width = width, fgcolor = COLOR_SUBTLE })
        return group
    end
    local used, any = taskRows(group, sel, width, max_h, TASK_PARTS, true)
    -- projetos ativos com o andamento, no espaço que sobrar
    local projects = sel.projects or {}
    local label_h = sectionLabel("X", width):getSize().h
    local pf = face(FACE_REGULAR, fsize(0.025, 9))
    local ph = math.floor(pf.size * 1.45) + math.max(4, math.floor(pf.size * 0.32)) + math.floor(pf.size * 0.6)
    if #projects > 0 and used + label_h + ph <= max_h then
        any = true
        table.insert(group, sectionLabel(T("PROJETOS"), width))
        used = used + label_h
        -- cada projeto: nome à esquerda, "7 de 9" à direita e a barra embaixo
        local cf = face(FACE_REGULAR, fsize(0.021, 8))
        local bar_h = math.max(4, math.floor(pf.size * 0.32))
        local line_h = math.floor(pf.size * 1.45)
        local row_h = line_h + bar_h + math.floor(pf.size * 0.6)
        for _, pr in ipairs(projects) do
            if used + row_h > max_h then break end
            local done, total = pr.done or 0, math.max(pr.total or 0, pr.done or 0)
            local count = TextWidget:new{ text = string.format(T("%d de %d"), done, total), face = cf, fgcolor = COLOR_SUBTLE }
            local cw = count:getSize().w
            local head = OverlapGroup:new{ dimen = Geom:new{ w = width, h = line_h },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h },
                    TextWidget:new{ text = pr.title or "", face = pf, fgcolor = COLOR_TEXT, max_width = math.max(10, width - cw - 12) } },
                RightContainer:new{ dimen = Geom:new{ w = width, h = line_h }, count } }
            local item = VerticalGroup:new{ align = "left", head, VerticalSpan:new{ width = 2 },
                progressPill(total > 0 and done / total or 0, width, bar_h),
                VerticalSpan:new{ width = math.max(0, row_h - line_h - bar_h - 2) } }
            table.insert(group, hitbox(item, { projects = true }))
            used = used + row_h
        end
    end
    if not any then
        table.insert(group, TextBoxWidget:new{ text = T("Nenhuma tarefa para hoje."), face = rf, width = width, fgcolor = COLOR_SUBTLE })
    end
    return group
end

--- Painel sem agenda: as tarefas ocupam o meio (o toque abre a janela de tarefas).
local function buildTasksFill(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local _, any = taskRows(group, ctx.fill_tasks, width, max_h, TASK_PARTS, false)
    if not any then return nil end
    return group
end

--- Notícias: as manchetes guardadas dos grupos escolhidos (toque abre a notícia).
local function buildNewsPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local tf = face(FACE_REGULAR, fsize(0.026, 9))
    local mf = face(FACE_REGULAR, fsize(0.020, 7))
    local items = ctx.news_items or {}
    if #items == 0 then
        table.insert(group, TextBoxWidget:new{ text = ctx.news_hint or T("Nenhuma notícia guardada ainda."),
            face = tf, width = width, fgcolor = COLOR_SUBTLE })
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(group, hitbox(TextWidget:new{ text = T("Abrir Notícias ›"), face = face(FACE_BOLD, fsize(0.026, 9)),
            fgcolor = COLOR_TEXT, max_width = width }, { news = true }))
        return group
    end
    local lh = math.floor(tf.size * 1.3 + 0.5)
    local meta_h = math.floor(mf.size * 1.5)
    local row_h = 2 * lh + meta_h + Size.span.vertical_large
    local more_h = math.floor(tf.size * 1.8)
    local used = 0
    for i, it in ipairs(items) do
        if used + row_h + (i < #items and more_h or 0) > max_h then break end
        -- já lida: título mais claro e "✓" antes do feed
        local tcolor = it.read and COLOR_SUBTLE or COLOR_TEXT
        local title = TextBoxWidget:new{ text = it.title or "", face = tf, width = width, fgcolor = tcolor,
            alignment = "left", height = 2 * lh, height_overflow_show_ellipsis = true }
        local okn, nl = pcall(function() return title:getVisLineCount() end)
        if okn and nl == 1 then
            title:free()
            title = TextBoxWidget:new{ text = it.title or "", face = tf, width = width, fgcolor = tcolor,
                alignment = "left", height = lh }
        end
        local meta = TextWidget:new{ text = (it.read and "✓ " or "") .. (it.meta or ""), face = mf, fgcolor = COLOR_SUBTLE, max_width = width }
        local cell = VerticalGroup:new{ align = "left", title,
            LeftContainer:new{ dimen = Geom:new{ w = width, h = meta_h }, meta },
            VerticalSpan:new{ width = Size.span.vertical_large } }
        table.insert(group, hitbox(cell, { news_item = it }))
        used = used + cell:getSize().h
    end
    table.insert(group, hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = more_h },
        TextWidget:new{ text = T("Todas as notícias ›"), face = face(FACE_BOLD, fsize(0.024, 8)), fgcolor = COLOR_TEXT, max_width = width } },
        { news = true }))
    return group
end

local PAGE_BUILDERS = { week = buildWeekPage, tasks = buildTasksPage, news = buildNewsPage }

--- Margens de baixo e espaço acima do rodapé, iguais em TODAS as telas
--- (Hoje, Semana, Tarefas e os modelos da tela de descanso). Ajustáveis no
--- menu: subir o rodapé (0–5, passos de 2% da altura) e o espaço entre o
--- conteúdo e o rodapé (0 pequeno, 1 médio, 2 grande).
function DashboardView.footerMetrics(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin = math.floor(math.min(sw, sh) * 0.06)
    -- embaixo, um pouco mais: o texto da barra de cima já fica alguns pixels
    -- abaixo da margem; assim a tinta fica à mesma distância da borda
    local margin_b = margin + math.floor(margin * 0.11)
    local lift = math.max(0, math.min(5, math.floor(tonumber(ctx.footer_lift) or 0)))
    margin_b = margin_b + math.floor(sh * 0.02 * lift)
    local gap_k = ({ [0] = 0.022, [1] = 0.04, [2] = 0.06 })[math.floor(tonumber(ctx.footer_gap) or 1)] or 0.04
    local gap = math.max(Size.span.vertical_large * 2, math.floor(sh * gap_k))
    return margin, margin_b, gap
end

local function buildPage(ctx, width, height)
    local top = buildTopBar(ctx, width)
    local dots = pageDots(ctx, width)
    local title_f = face(FACE_BOLD, fsize(0.045, 14))
    local title = TextWidget:new{ text = T(DashboardView.PAGE_TITLES[ctx.page] or ""), face = title_f, fgcolor = COLOR_TEXT, max_width = width }
    local _, _, dots_gap = DashboardView.footerMetrics(ctx)
    local fixed = top:getSize().h + title:getSize().h + dots:getSize().h + Size.span.vertical_large * 3 + dots_gap
    local ok, body = pcall(PAGE_BUILDERS[ctx.page], ctx, width, height - fixed)
    if not ok then
        logger.warn("Repouso: erro ao montar página:", body)
        body = TextWidget:new{ text = T("Esta página não abriu."), face = face(FACE_REGULAR, fsize(0.026, 9)), fgcolor = COLOR_SUBTLE }
    end
    local spare = math.max(0, height - fixed - body:getSize().h)
    return VerticalGroup:new{ align = "left",
        top,
        VerticalSpan:new{ width = Size.span.vertical_large },
        title,
        VerticalSpan:new{ width = Size.span.vertical_large },
        body,
        VerticalSpan:new{ width = spare + dots_gap },
        dots,
    }
end

function DashboardView._build(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, foot_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    if ctx.mode == "screensaver" and (ctx.template == "minimal" or ctx.template == "cover" or ctx.template == "quote") then
        local content
        local footer
        local okf, f = pcall(lockFooter, ctx, width)
        if okf and f then footer = f end
        local foot_h = footer and (footer:getSize().h + foot_gap) or 0
        if ctx.template == "cover" then
            local ok, res = pcall(buildCoverTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo capa:", res) end
        end
        if ctx.template == "quote" then
            -- sem grifo nenhum ainda: cai na mínima
            local ok, res = pcall(buildQuoteTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo grifo:", res) end
        end
        content = content or buildMinimalTemplate(ctx, width, height - foot_h)
        if footer then
            content = VerticalGroup:new{ align = "center",
                LeftContainer:new{ dimen = Geom:new{ w = width, h = height - foot_h }, content },
                VerticalSpan:new{ width = foot_h - footer:getSize().h },
                footer,
            }
        end
        return screenFrame(content, sw, sh, margin, margin_b, width, height)
    end
    if ctx.mode == "standby" and ctx.page and PAGE_BUILDERS[ctx.page] then
        return screenFrame(buildPage(ctx, width, height), sw, sh, margin, margin_b, width, height)
    end
    return DashboardView._buildFull(ctx)
end

--- Cartões de leitura do painel, como os do SimpleUI: Hoje (tempo e páginas),
--- Média diária (últimos 7 dias) e Sequência (dias seguidos, com um ponto
--- por dia da semana). Usa só o que Stats.get já leu; nil sem estatísticas.
function DashboardView.readingCards(ctx, width)
    local st = ctx.stats
    if not st or not st.today_secs then return nil end
    local Stats = require("repouso_extras").Stats
    local gap = math.max(6, math.floor(width * 0.025))
    local card_w = math.floor((width - 2 * gap) / 3)
    local border = math.max(1, Size.border.thin or 1)
    local pad = math.max(6, math.floor(card_w * 0.08))
    local inner = card_w - 2 * pad - 2 * border
    local lab_f = face(FACE_REGULAR, fsize(0.021, 8))
    local big_f = face(FACE_BOLD, fsize(0.042, 12))
    local unit_f = face(FACE_REGULAR, fsize(0.022, 8))
    local cap_f = face(FACE_REGULAR, fsize(0.020, 8))
    local isz = math.floor(lab_f.size * 1.1)
    local cap_h = math.floor(cap_f.size * 1.45)

    local function card(label, icon_name, value, unit, bottom, action)
        local head_h = math.max(isz, math.floor(lab_f.size * 1.4))
        local head = OverlapGroup:new{ dimen = Geom:new{ w = inner, h = head_h },
            LeftContainer:new{ dimen = Geom:new{ w = inner, h = head_h },
                TextWidget:new{ text = label, face = lab_f, fgcolor = COLOR_TEXT, max_width = inner - isz - 4 } } }
        local ic = DashboardView.icon(icon_name, isz)
        if ic then table.insert(head, RightContainer:new{ dimen = Geom:new{ w = inner, h = head_h }, ic }) end
        -- mede o número antes de montar a linha: o KOReader guarda as medidas
        -- do grupo na primeira vez, e um filho incluído depois ficava sem
        -- posição (4.6.0: "horizontalgroup.lua:51" fechava o KOReader)
        local value_w = TextWidget:new{ text = value, face = big_f, fgcolor = COLOR_TEXT, max_width = inner }
        local used = value_w:getSize().w
        local vrow = HorizontalGroup:new{ align = "bottom", value_w }
        if unit and used + 10 < inner then
            table.insert(vrow, TextWidget:new{ text = " " .. unit, face = unit_f, fgcolor = COLOR_TEXT, max_width = inner - used })
        end
        local body = VerticalGroup:new{ align = "left",
            head,
            VerticalSpan:new{ width = math.floor(pad * 0.4) },
            vrow,
            VerticalSpan:new{ width = math.floor(pad * 0.3) },
            bottom or LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, HorizontalSpan:new{ width = 0 } },
        }
        local frame = FrameContainer:new{
            bordersize = border, radius = Size.radius.window or 7,
            padding = pad, padding_top = math.floor(pad * 0.9), padding_bottom = math.floor(pad * 0.9),
            margin = 0, color = COLOR_TEXT, background = COLOR_BG,
            body,
        }
        return action and hitbox(frame, action) or frame
    end
    local function caption(t)
        return LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h },
            TextWidget:new{ text = t, face = cap_f, fgcolor = COLOR_SUBTLE, max_width = inner } }
    end

    -- com meta: quanto falta ("faltam 12 min"); cumprida ou sem meta: as páginas
    local today_cap = Stats.goalLeft(st.today_secs, ctx.daily_goal_min, true)
    local goal_met = (tonumber(ctx.daily_goal_min) or 0) > 0 and (st.today_secs or 0) >= ctx.daily_goal_min * 60
    if (not today_cap or goal_met) and (st.today_pages or 0) > 0 then
        local pg = string.format(st.today_pages == 1 and T("%d página") or T("%d páginas"), st.today_pages)
        today_cap = goal_met and (T("meta cumprida") .. " · " .. pg) or pg
    end
    local today_val = (st.today_secs or 0) < 60 and "0 min" or Stats.formatDuration(st.today_secs)
    local c1 = card(T("Hoje"), "card_hoje", today_val, nil, caption(today_cap or T("lido hoje")), { reading = "today" })

    local avg = st.avg7_secs or 0
    local c2 = card(T("Média diária"), "card_media", avg < 60 and "0 min" or Stats.formatDuration(avg), nil,
        caption(T("últimos 7 dias")), { reading = "week" })

    -- um ponto por dia (o último é hoje): cheio com leitura, cinza sem
    local dots
    if st.week_days and #st.week_days == 7 then
        local d = math.max(5, math.min(cap_h - 4, math.floor((inner - 6 * 3) / 7 * 0.75)))
        local step = math.floor((inner - d) / 6)
        dots = HorizontalGroup:new{ align = "center" }
        for i, on in ipairs(st.week_days) do
            table.insert(dots, pill(d, d, on and COLOR_TEXT or COLOR_LINE))
            if i < 7 then table.insert(dots, HorizontalSpan:new{ width = step - d }) end
        end
        dots = LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, dots }
    end
    local streak = st.streak or 0
    local c3 = card(T("Sequência"), "card_sequencia", tostring(streak), streak == 1 and T("dia") or T("dias"),
        dots or caption(T("dias seguidos")), { reading = "streak" })

    -- todos com a altura do mais alto
    local h = math.max(c1:getSize().h, c2:getSize().h, c3:getSize().h)
    local row = HorizontalGroup:new{ align = "top", c1, HorizontalSpan:new{ width = gap }, c2,
        HorizontalSpan:new{ width = gap }, c3 }
    return LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, row }
end

--- Gráfico pequeno das próximas 12 horas para o bloco do clima: um ponto por
--- hora na altura da temperatura e, embaixo, barras da chance de chuva.
--- nil sem a previsão por hora (aí ficam os próximos dias).
function DashboardView.miniHourGraph(ctx, width)
    local Weather = require("repouso_weather")
    local okp, pts, lo, hi = pcall(Weather.graphPoints, ctx.weather, ctx.now, 12)
    if not okp or not pts or #pts < 8 then return nil end
    local small = face(FACE_REGULAR, fsize(0.019, 8))
    local bold_s = face(FACE_BOLD, fsize(0.019, 8))
    local line_h = math.floor(small.size * 1.4)
    local g = VerticalGroup:new{ align = "left" }
    local maxpop = 0
    for _, p in ipairs(pts) do maxpop = math.max(maxpop, p.pop or 0) end
    -- mede as partes antes de montar o grupo (o KOReader guarda as medidas
    -- do grupo na primeira vez: um filho incluído depois quebrava a pintura)
    local h1 = TextWidget:new{ text = T("próximas 12 h") .. "  ", face = small, fgcolor = COLOR_SUBTLE }
    local h2 = TextWidget:new{ text = deg(lo) .. " – " .. deg(hi), face = bold_s, fgcolor = COLOR_TEXT }
    local head_w = h1:getSize().w + h2:getSize().w
    local head = HorizontalGroup:new{ align = "center", h1, h2 }
    if maxpop > 0 then
        table.insert(head, TextWidget:new{ text = "  " .. string.format(T("chuva até %d%%"), maxpop), face = small,
            fgcolor = COLOR_SUBTLE, max_width = math.max(10, width - head_w) })
    end
    table.insert(g, LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, head })
    table.insert(g, VerticalSpan:new{ width = 3 })
    local col_w = math.floor(width / #pts)
    local temp_h = math.max(14, math.floor(width * 0.13))
    local rain_h = math.max(6, math.floor(width * 0.06))
    local dot = math.max(4, math.floor(col_w * 0.42))
    local cols = HorizontalGroup:new{ align = "top" }
    for _, p in ipairs(pts) do
        local y = math.floor((1 - p.t) * (temp_h - dot) + 0.5)
        local bh = math.floor(rain_h * math.max(0, math.min(100, p.pop or 0)) / 100 + 0.5)
        local col = VerticalGroup:new{ align = "center",
            VerticalSpan:new{ width = y },
            pill(dot, dot, COLOR_TEXT),
            VerticalSpan:new{ width = temp_h - dot - y + 2 },
            VerticalSpan:new{ width = rain_h - bh },
        }
        if bh > 0 then
            table.insert(col, LineWidget:new{ dimen = Geom:new{ w = math.max(2, col_w - 3), h = bh }, background = COLOR_SUBTLE })
        end
        table.insert(col, LineWidget:new{ dimen = Geom:new{ w = col_w, h = Size.line.thin }, background = COLOR_LINE })
        table.insert(cols, CenterContainer:new{ dimen = Geom:new{ w = col_w, h = col:getSize().h }, col })
    end
    table.insert(g, cols)
    local labels = HorizontalGroup:new{ align = "top" }
    local i = 1
    while i <= #pts do
        local span = math.min(4, #pts - i + 1)
        table.insert(labels, LeftContainer:new{ dimen = Geom:new{ w = col_w * span, h = line_h },
            TextWidget:new{ text = os.date("%H", pts[i].time) .. "h", face = small, fgcolor = COLOR_SUBTLE, max_width = col_w * span } })
        i = i + 4
    end
    table.insert(g, labels)
    return g
end

function DashboardView._buildFull(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, dots_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    -- painel com páginas: os pontos ficam embaixo e tiram a altura deles
    local dots
    if ctx.mode == "standby" and ctx.pages then
        local okd, d = pcall(pageDots, ctx, width)
        if okd then
            dots = d
            height = height - d:getSize().h - dots_gap
        end
    elseif ctx.mode == "screensaver" and ctx.lock_hint then
        -- tela de descanso: o rodapé do bloqueio no lugar das abas
        local okf, f = pcall(lockFooter, ctx, width)
        if okf and f then
            dots = f
            height = height - f:getSize().h - dots_gap
        elseif not okf then
            logger.warn("Repouso: rodapé do bloqueio:", f)
        end
    end
    local show_agenda = ctx.show_agenda ~= false
    local show_books = ctx.show_books ~= false
    -- sem agenda, as tarefas do Mindwtr ocupam o meio (em vez de um vazio)
    local agenda_builder, agenda_action = buildAgenda, { week = true }
    if not show_agenda and ctx.fill_tasks then
        show_agenda, agenda_builder, agenda_action = true, buildTasksFill, { tasks = true }
    end

    local sep_h = Size.span.vertical_large * 2
    local top = buildTopBar(ctx, width)
    -- com clima: relógio à esquerda e clima à direita; sem clima: relógio centralizado
    local clock = ctx.show_weather and buildHero(ctx, width) or buildClock(ctx, width)
    local fixed_h = top:getSize().h + clock:getSize().h + Size.span.vertical_large * 2
    -- cartões de leitura logo abaixo do relógio (só no painel)
    local cards
    if ctx.reading_cards and ctx.mode == "standby" then
        local okc, cw = pcall(DashboardView.readingCards, ctx, width)
        if okc and cw then
            cards = cw
            fixed_h = fixed_h + cw:getSize().h + sep_h
        elseif not okc then
            logger.warn("Repouso: erro nos cartões de leitura:", cw)
        end
    end
    local n_sections = (show_agenda and 1 or 0) + (show_books and 1 or 0)
    local avail = height - fixed_h - math.max(1, n_sections) * sep_h

    local books
    local bctx = ctx
    if show_books then
        -- tarefas no lugar da agenda: os livros mantêm o tamanho de sem agenda
        local share = (show_agenda and agenda_builder == buildAgenda) and 0.53 or 0.75
        -- com os cartões sobra menos altura: os livros viram lista (sem capas)
        -- e a agenda continua com várias linhas
        if cards and show_agenda then
            -- com capas: o formato compacto (capa pequena ao lado do texto)
            bctx = setmetatable({ compact_covers = ctx.show_covers or nil,
                -- só a primeira sugestão (o livro atual continua)
                books = ctx.books and #ctx.books > 1 and { ctx.books[1] } or ctx.books }, { __index = ctx })
            share = 0.30
        elseif ctx.mode == "screensaver" and ctx.books and #ctx.books > 2 then
            -- tela de descanso mais limpa: o livro atual e duas sugestões
            bctx = setmetatable({ books = { ctx.books[1], ctx.books[2] } }, { __index = ctx })
        end
        books = cachedBooks(bctx, width, math.floor(avail * share))
    end
    local books_h = books and books:getSize().h or 0

    -- o trecho do dia nunca tira espaço da agenda: usa só a sobra
    local quote_reserve = 0
    local agenda
    if show_agenda then
        local ok, res = pcall(agenda_builder, ctx, width, avail - books_h - quote_reserve - (ctx._shrink or 0))
        if ok and res == nil then
            agenda = nil
        elseif ok then
            agenda = hitbox(res, agenda_action)
        else
            logger.warn("Repouso: erro ao montar agenda:", res)
            agenda = sectionLabel(T("AGENDA INDISPONÍVEL"), width)
        end
    end
    local agenda_h = agenda and agenda:getSize().h or 0

    -- o trecho do dia ocupa a sobra, se couber
    local spare = avail - books_h - agenda_h
    local quote
    if spare > 0 and not ctx._shrink then
        local okq, q = pcall(buildQuote, ctx, width, spare - Size.span.vertical_large * 2)
        if okq and q then
            quote = q
            spare = spare - q:getSize().h - Size.span.vertical_large * 2
        elseif not okq then
            logger.warn("Repouso: erro ao montar trecho:", q)
        end
    end

    -- sobrou espaço (agenda curta): as capas crescem até a proporção do cartão
    if books and spare > Size.span.vertical_large and bctx.show_covers and not ctx._shrink then
        local okb, nb = pcall(cachedBooks, bctx, width, books_h + spare)
        if okb and nb and nb:getSize().h <= books_h + spare then
            if books.free then pcall(books.free, books) end
            spare = spare - (nb:getSize().h - books_h)
            books = nb
        end
    end

    local content = VerticalGroup:new{
        align = "left",
        top,
        VerticalSpan:new{ width = Size.span.vertical_large },
        clock,
        VerticalSpan:new{ width = Size.span.vertical_large },
    }
    local function add(w) table.insert(content, w) end
    if cards then
        add(VerticalSpan:new{ width = sep_h })
        add(cards)
    end
    local function addQuote()
        if quote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(quote)
        end
    end
    local function filler() add(VerticalSpan:new{ width = math.max(0, spare) }) end
    -- livros encostados na margem de baixo (a mesma distância da borda que a
    -- barra de cima tem): a sobra fica entre a agenda e o filete dos livros
    local function bottomBooks()
        filler()
        add(separator(width))
        add(books)
    end

    if ctx.section_order == "books" and books then
        -- livros em cima, agenda embaixo
        add(separator(width)); add(books)
        if agenda then add(separator(width)); add(agenda) end
        addQuote()
        filler()
    elseif agenda and books then
        -- agenda em cima; livros centralizados no espaço que sobra embaixo
        add(separator(width)); add(agenda)
        addQuote()
        bottomBooks()
    elseif books then
        addQuote()
        bottomBooks()
    else
        local only = agenda or books
        if only then add(separator(width)); add(only) end
        addQuote()
        filler()
    end
    -- conferência final: com as fontes de verdade a soma pode passar da
    -- altura e empurrar as abas (ou o rodapé) para a borda. Mede os filhos
    -- (não o grupo, que guardaria o tamanho) e, se passou, remonta com a
    -- agenda mais curta e sem o trecho do dia (até 2 vezes).
    local used = 0
    for _, w in ipairs(content) do used = used + w:getSize().h end
    local over = used - height
    if over > 0 and (ctx._shrink_pass or 0) < 2 then
        logger.dbg("Repouso: conteúdo passou", over, "px; remontando mais curto")
        -- solta já a tentativa descartada (capas incluídas): no bloqueio a
        -- memória é curta e duas montagens inteiras de uma vez podiam fazer
        -- o Kindle fechar o KOReader. No painel, blocos guardados no cache
        -- não são soltos (o free deles não faz nada enquanto estão lá).
        if dots and dots.free then pcall(dots.free, dots) end
        pcall(content.free, content)
        collectgarbage("collect")
        return DashboardView._buildFull(setmetatable({
            _shrink = (ctx._shrink or 0) + over + Size.span.vertical_large,
            _shrink_pass = (ctx._shrink_pass or 0) + 1 }, { __index = ctx }))
    end
    if dots then
        add(VerticalSpan:new{ width = dots_gap })
        add(dots)
        height = height + dots:getSize().h + dots_gap
    end

    return FrameContainer:new{
        width = sw,
        height = sh,
        bordersize = 0,
        padding = 0,
        padding_top = 0,
        margin = 0,
        background = COLOR_BG,
        CenterContainer:new{
            -- área de altura `height`: `margin` em cima e `margin_b` embaixo
            dimen = Geom:new{ w = sw, h = sh - (margin_b - margin) },
            LeftContainer:new{
                dimen = Geom:new{ w = width, h = height },
                content,
            },
        },
    }
end

return DashboardView
