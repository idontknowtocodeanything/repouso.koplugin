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
-- 5.6: nunca `cor == nil`: a cor do KOReader é cdata, e a comparação dela
-- (__eq) lê o outro lado como cor; contra nil quebra a tela inteira
-- ("blitbuffer.lua:601: attempt to index local 'color'").
local TextBoxWidget = { new = function(_, args)
    if not args.bgcolor then args.bgcolor = COLOR_BG end
    return RawTextBoxWidget:new(args)
end }

-- Paletas. A escura é a clara espelhada (mesmos contrastes sobre fundo preto).
-- No tema "seguir o modo noturno" usamos a clara: o KOReader inverte a tela
-- inteira e as capas (ImageWidget) são desinvertidas por ele.
local dark_render = false -- o plugin está desenhando o tema escuro?
-- 5.4: as mesmas cores numa tabela, para as partes em outros arquivos
-- (repouso_view_*.lua) lerem a paleta atual, não a do momento em que carregaram
local C = {}
DashboardView.C = C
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
    C.BG, C.TEXT, C.MUTED, C.SUBTLE = COLOR_BG, COLOR_TEXT, COLOR_MUTED, COLOR_SUBTLE
    C.LINE, C.CARD, C.PLACEHOLDER, C.dark = COLOR_LINE, COLOR_CARD, COLOR_PLACEHOLDER, dark_render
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
C.FACE_REGULAR, C.FACE_BOLD = FACE_REGULAR, FACE_BOLD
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
    C.FACE_REGULAR, C.FACE_BOLD = FACE_REGULAR, FACE_BOLD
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
                local color = battery_low and COLOR_TEXT or COLOR_MUTED
                local function area(txt, max_w, action, b)
                    local tw = TextWidget:new{ text = txt, face = small, fgcolor = color, bold = b, max_width = max_w }
                    return hitbox(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, action)
                end
                -- 6.0.2: cada parte abre a sua janela: a bateria abre a janela
                -- da bateria; as estatísticas, a leitura da semana
                if not battery_text then
                    if #stat_parts == 0 then
                        return TextWidget:new{ text = left_text, face = small, fgcolor = color, max_width = left_max }
                    end
                    return area(left_text, left_max, { reading = true })
                end
                local bat = area(battery_text, left_max, { battery = true }, battery_low)
                local rest = left_text:sub(#battery_text + 1)
                local room = left_max - bat:getSize().w
                if rest == "" or room < 20 then return bat end
                return HorizontalGroup:new{ align = "center", bat, area(rest, room, { reading = true }) }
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
            -- 5.4.3: a linha inteira não cabe: a forma curta ("Lista 2/5: itens")
            local text = ctx.checklist_line
            if ctx.checklist_short and ctx.checklist_short ~= text then
                local probe = TextWidget:new{ text = text, face = lf }
                if probe:getSize().w > width then text = ctx.checklist_short end
                probe:free()
            end
            local list = TextWidget:new{ text = text, face = lf, fgcolor = COLOR_MUTED, max_width = width }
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
--- 5.5: título do evento com o local, sem cortar o local no meio. Tenta o
--- local inteiro, depois sem as últimas partes ("Rua X, 10, Bairro, Cidade"
--- → "Rua X, 10" → "Rua X"); se nem a primeira parte couber, fica só o
--- título. `fits(text)` diz se o texto cabe.
function DashboardView.titleWithLocation(summary, location, fits)
    summary = summary or ""
    location = tostring(location or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if location == "" then return summary end
    local parts = {}
    for raw in location:gmatch("[^,]+") do
        local part = raw:gsub("^ ", ""):gsub(" $", "")
        if part ~= "" then parts[#parts + 1] = part end
    end
    for n = #parts, 1, -1 do
        local text = summary .. " · " .. table.concat(parts, ", ", 1, n)
        if fits(text) then return text end
    end
    return summary
end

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
    if ctx.show_location and ev.location and ev.location ~= "" then
        title = DashboardView.titleWithLocation(title, ev.location, function(t)
            local probe = TextWidget:new{ text = t, face = row_face }
            local fits = probe:getSize().w <= title_w
            probe:free()
            return fits
        end)
    end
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

--- 6.0.3: o tempo que falta do livro na forma mais longa que cabe em
--- `width` ("faltam ~12 h · ~64 dias no seu ritmo", depois mais curtas).
function DashboardView.leftText(book, f, width)
    local list = type(book.left_variants) == "table" and book.left_variants or nil
    if not (list and f and width) then return book.left_text end
    for i, t in ipairs(list) do
        if i == #list then return t end
        local w = TextWidget:new{ text = t, face = f }
        local fits = w:getSize().w <= width
        w:free()
        if fits then return t end
    end
    return book.left_text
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
            table.insert(group, linesBox(DashboardView.leftText(book, meta_face, card_w), meta_face, card_w, 1, COLOR_SUBTLE))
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
            if book.left_text then table.insert(col, linesBox(DashboardView.leftText(book, mf, text_w), mf, text_w, 1, COLOR_SUBTLE, nil, "left")) end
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
    local ok, panel = pcall(DashboardView._buildWeatherPanel, ctx, right_w)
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
--- 5.4.3: texto do grifo limpo: sem quebras e espaços repetidos, sem as
--- aspas que já vinham no grifo (para não ficar ““…””), entre aspas curvas.
function DashboardView.quoteText(text)
    local t = tostring(text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local OPEN = { "“", "\"", "«", "‘", "'" }
    local CLOSE = { "”", "\"", "»", "’", "'" }
    for _ = 1, 2 do
        for i, o in ipairs(OPEN) do
            local c = CLOSE[i]
            if #t > #o + #c and t:sub(1, #o) == o and t:sub(-#c) == c then
                t = t:sub(#o + 1, -#c - 1):gsub("^ ", ""):gsub(" $", "")
            end
        end
    end
    if t == "" then return nil end
    return "“" .. t .. "”"
end

--- 5.4.3: de onde veio o grifo, curto: "— Título, Autor". Um título longo
--- perde o subtítulo ("Título. Subtítulo…", "Título: subtítulo").
function DashboardView.quoteSource(q)
    if type(q) ~= "table" then return "" end
    local title = tostring(q.title or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #title > 28 then
        for _, sep in ipairs({ ": ", ". ", " – ", " — ", " - " }) do
            local i = title:find(sep, 1, true)
            if i and i > 3 then title = title:sub(1, i - 1); break end
        end
    end
    -- vários autores (um por linha, ou com ";" e "&"): só o primeiro
    local author = tostring(q.author or ""):gsub("^%s+", "")
    author = (author:match("^([^\n;&]+)") or author):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if title == "" and author == "" then return "" end
    if title == "" then return "— " .. author end
    if author == "" then return "— " .. title end
    return "— " .. title .. ", " .. author
end

local function buildQuote(ctx, width, max_height)
    local q = ctx.quote
    if not q or not q.text then return nil end
    local qf = face(FACE_REGULAR, fsize(0.025, 9))
    local sf = face(FACE_REGULAR, fsize(0.022, 8))
    local lh = math.floor((1 + 0.3) * qf.size + 0.5)
    local src_gap = math.floor(sf.size * 0.3)
    local src_h = math.floor(sf.size * 1.5)
    if ctx.quote_show_book == false then src_gap, src_h = 0, 0 end
    local label_h = math.floor(face(FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    -- com folga: rótulo + até 4 linhas; apertado: sem rótulo, 2 linhas
    local with_label = max_height - src_h - src_gap - label_h >= 3 * lh
    local lines = math.floor((max_height - src_h - src_gap - (with_label and label_h or 0)) / lh)
    if lines < 2 then return nil end
    lines = math.min(lines, ctx.quote_lines or 4)
    local text = DashboardView.quoteText(q.text)
    if not text then return nil end
    -- 5.4.3: a altura acompanha o texto. Antes a caixa tinha sempre a
    -- altura máxima (getVisLineCount devolve as linhas que CABEM), e um
    -- trecho de 2 linhas deixava 2 linhas em branco antes da fonte.
    local box = TextBoxWidget:new{
        text = text, face = qf, width = width, fgcolor = COLOR_MUTED,
        alignment = "left", height = lh * lines, height_overflow_show_ellipsis = true,
    }
    local ok, n = pcall(function() return box:getAllLineCount() end)
    if ok and type(n) == "number" and n > 0 and n < lines then
        box:free()
        box = TextBoxWidget:new{ text = text, face = qf, width = width,
            fgcolor = COLOR_MUTED, alignment = "left", height = lh * n }
    end
    local src = ctx.quote_show_book == false and "" or DashboardView.quoteSource(q)
    local group = VerticalGroup:new{ align = "left" }
    if with_label then table.insert(group, sectionLabel(T("TRECHO DO DIA"), width)) end
    table.insert(group, box)
    if src ~= "" then
        -- a fonte encostada à direita, como a assinatura de uma citação
        table.insert(group, VerticalSpan:new{ width = src_gap })
        table.insert(group, RightContainer:new{
            dimen = Geom:new{ w = width, h = src_h },
            TextWidget:new{ text = src, face = sf, fgcolor = COLOR_SUBTLE, max_width = width },
        })
    end
    -- 5.3: no painel, tocar no trecho mostra outro grifo
    if ctx.mode == "standby" then return hitbox(group, { quote = true }) end
    return group
end
DashboardView._buildQuote = buildQuote

--- 5.6: personagens do capítulo (X-Ray): rótulo e uma linha por pessoa,
-- palavras que não terminam uma frase encurtada ("a irmã de" → "a irmã")
local DANGLING = {}
for w in ("a o as os e ou de do da dos das em no na nos nas um uma uns umas com sem por pelo pela"
        .. " para que se seu sua seus suas ao aos à às mas the of and to in a an with for"
        .. " el la los las y del al con por para que su sus"):gmatch("%S+") do DANGLING[w] = true end

--- 6.0.2: `t` encurtado em palavras inteiras para caber em `max_w` com a
--- fonte `f`, sem "…": primeiro a primeira parte da frase (até a vírgula,
--- o ponto e vírgula, os dois-pontos, o travessão ou o parêntese), depois
--- palavra por palavra, sem terminar em "de", "a", "com"... nil se nem uma
--- palavra couber. `prefix` (ex.: " — ") entra na medida e não no resultado.
function DashboardView.fitPhrase(t, f, max_w, prefix)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):gsub("[%.;,:]+$", "")
    if t == "" then return nil end
    prefix = prefix or ""
    local function fits(str)
        local w = TextWidget:new{ text = prefix .. str, face = f }
        local ok = w:getSize().w <= max_w
        w:free()
        return ok
    end
    if fits(t) then return t end
    local function clean(str)
        -- pontuação do fim; os travessões (– —) são vários bytes: fora da
        -- classe de caracteres, para não comer o fim de um "Ó" ou "À"
        local prev
        repeat
            prev = str
            str = str:gsub("[%s%.;,:%-%(]+$", ""):gsub("\226\128[\147\148]$", "")
        until str == prev
        local words = {}
        for w in str:gmatch("%S+") do words[#words + 1] = w end
        while #words > 1 and DANGLING[words[#words]:lower()] do words[#words] = nil end
        return table.concat(words, " ")
    end
    -- a primeira parte da frase que couber (a maior delas)
    local best
    for pos in t:gmatch("()[,;:%(]") do
        local cand = clean(t:sub(1, pos - 1))
        if cand:find(" ", 1, true) and fits(cand) then best = cand end
    end
    for _, sep in ipairs({ " — ", " – ", " - " }) do
        local i = t:find(sep, 1, true)
        if i then
            local cand = clean(t:sub(1, i - 1))
            if cand:find(" ", 1, true) and fits(cand) and (not best or #cand > #best) then best = cand end
        end
    end
    if best then return best end
    -- palavra por palavra
    local words = {}
    for w in t:gmatch("%S+") do words[#words + 1] = w end
    for k = #words - 1, 1, -1 do
        local cand = clean(table.concat(words, " ", 1, k))
        if cand ~= "" and fits(cand) then return cand end
    end
    return nil
end

--- "Nome — descrição curta". Só na sobra de espaço, como o trecho.
local function buildPeople(ctx, width, max_height)
    local list = ctx.xray_people
    if type(list) ~= "table" or #list == 0 then return nil end
    local nf = face(FACE_BOLD, fsize(0.022, 8))
    local df = face(FACE_REGULAR, fsize(0.022, 8))
    local line_h = math.floor(nf.size * 1.6)
    local label_h = math.floor(face(FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    local n = math.min(#list, 3, math.floor((max_height - label_h) / line_h))
    if n < 1 then return nil end
    local group = VerticalGroup:new{ align = "left" }
    table.insert(group, sectionLabel(T("PERSONAGENS"), width))
    for i = 1, n do
        local p = list[i]
        local name = TextWidget:new{ text = tostring(p.name), face = nf, fgcolor = COLOR_TEXT,
            max_width = math.floor(width * 0.45) }
        local row = HorizontalGroup:new{ align = "center", name }
        if p.desc and p.desc ~= "" then
            local rest = width - name:getSize().w
            local desc = rest > nf.size * 3 and DashboardView.fitPhrase(p.desc, df, rest, " — ")
            if desc then
                table.insert(row, TextWidget:new{ text = " — " .. desc, face = df, fgcolor = COLOR_MUTED,
                    max_width = rest })
            end
        end
        table.insert(group, LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, row })
    end
    return group
end
DashboardView._buildPeople = buildPeople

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

function DashboardView._build(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, foot_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    if ctx.mode == "screensaver" and (ctx.template == "minimal" or ctx.template == "cover" or ctx.template == "quote"
        or ctx.template == "reading") then
        local content
        local footer
        local okf, f = pcall(DashboardView.lockFooter, ctx, width)
        if okf and f then footer = f end
        local foot_h = footer and (footer:getSize().h + foot_gap) or 0
        if ctx.template == "cover" then
            local ok, res = pcall(DashboardView._buildCoverTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo capa:", res) end
        end
        if ctx.template == "quote" then
            -- sem grifo nenhum ainda: cai na mínima
            local ok, res = pcall(DashboardView._buildQuoteTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo grifo:", res) end
        end
        if ctx.template == "reading" and DashboardView._buildReadingTemplate then
            local ok, res = pcall(DashboardView._buildReadingTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo leitura:", res) end
        end
        content = content or DashboardView._buildMinimalTemplate(ctx, width, height - foot_h)
        if footer then
            content = VerticalGroup:new{ align = "center",
                LeftContainer:new{ dimen = Geom:new{ w = width, h = height - foot_h }, content },
                VerticalSpan:new{ width = foot_h - footer:getSize().h },
                footer,
            }
        end
        return DashboardView._screenFrame(content, sw, sh, margin, margin_b, width, height)
    end
    if ctx.mode == "standby" and ctx.page and DashboardView._PAGE_BUILDERS[ctx.page] then
        return DashboardView._screenFrame(DashboardView._buildPage(ctx, width, height), sw, sh, margin, margin_b, width, height)
    end
    return DashboardView._buildFull(ctx)
end

function DashboardView._buildFull(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, dots_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    -- painel com páginas: os pontos ficam embaixo e tiram a altura deles
    local dots
    if ctx.mode == "standby" and ctx.pages then
        local okd, d = pcall(DashboardView.pageDots, ctx, width)
        if okd then
            dots = d
            height = height - d:getSize().h - dots_gap
        end
    elseif ctx.mode == "screensaver" and ctx.lock_hint then
        -- tela de descanso: o rodapé do bloqueio no lugar das abas
        local okf, f = pcall(DashboardView.lockFooter, ctx, width)
        if okf and f then
            dots = f
            height = height - f:getSize().h - dots_gap
        elseif not okf then
            logger.warn("Repouso: rodapé do bloqueio:", f)
        end
    end
    local show_agenda = ctx.show_agenda ~= false
    local show_books = ctx.show_books ~= false
    -- 5.7: tarefas em destaque no painel: os livros ficam para a tela de descanso
    local task_focus = ctx.mode == "standby" and ctx.task_focus ~= nil
    if task_focus then show_books = false end
    -- sem agenda, as tarefas do Mindwtr ocupam o meio (em vez de um vazio)
    local agenda_builder, agenda_action = buildAgenda, { week = true }
    if not show_agenda and ctx.fill_tasks then
        show_agenda, agenda_builder, agenda_action = true, DashboardView._buildTasksFill, { tasks = true }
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

    -- 5.7: tarefas em destaque: até metade da altura; a agenda fica com o resto
    local focus_tasks
    if task_focus then
        local okt, tw = pcall(DashboardView.buildTaskFocus, ctx, width,
            math.floor(avail * (show_agenda and 0.5 or 1)) - (ctx._shrink or 0))
        if okt and tw then
            focus_tasks = tw
            avail = avail - tw:getSize().h - sep_h
        elseif not okt then
            logger.warn("Repouso: tarefas em destaque:", tw)
        end
    end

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
    -- 5.7: agenda curta: a sobra volta para as tarefas em destaque
    if focus_tasks and spare > Size.span.vertical_large * 4 and not ctx._shrink then
        local old_h = focus_tasks:getSize().h
        local okt, tw = pcall(DashboardView.buildTaskFocus, ctx, width, old_h + spare)
        if okt and tw and tw:getSize().h > old_h and tw:getSize().h <= old_h + spare then
            pcall(focus_tasks.free, focus_tasks)
            spare = spare - (tw:getSize().h - old_h)
            focus_tasks = tw
        elseif okt and tw then
            pcall(tw.free, tw)
        end
    end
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

    -- 5.6: personagens do capítulo (X-Ray), também só na sobra
    local people
    if ctx.xray_people and spare > 0 and not ctx._shrink then
        local okp, pw = pcall(buildPeople, ctx, width, spare - Size.span.vertical_large * 2)
        if okp and pw then
            people = pw
            spare = spare - pw:getSize().h - Size.span.vertical_large * 2
        elseif not okp then
            logger.warn("Repouso: erro ao montar personagens:", pw)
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
    if focus_tasks then
        add(separator(width))
        add(focus_tasks)
    end
    local function addQuote()
        if quote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(quote)
        end
        if people then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(people)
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

-- 5.4: clima, tela de descanso e páginas do painel em arquivos próprios
-- (este tinha 2.600 linhas). As cores e fontes vêm de DashboardView.C.
do
    local P = { C = C, CenterContainer = CenterContainer, Device = Device, FrameContainer = FrameContainer, Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan, I18n = I18n, LeftContainer = LeftContainer, LineWidget = LineWidget, OverlapGroup = OverlapGroup, RightContainer = RightContainer, Screen = Screen, Size = Size, T = T, TextBoxWidget = TextBoxWidget, TextWidget = TextWidget, VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, WD_PT = WD_PT, Widget = Widget, applyPalette = applyPalette, buildTopBar = buildTopBar, coverWidget = coverWidget, eventRow = eventRow, face = face, fsize = fsize, hitbox = hitbox, linesBox = linesBox, logger = logger, mark = mark, progressLine = progressLine, sectionLabel = sectionLabel, startOfDay = startOfDay }
    for _, name in ipairs({ "repouso_view_weather", "repouso_view_lock", "repouso_view_pages", "repouso_view_reading" }) do
        local ok, err = pcall(function() require(name)(DashboardView, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return DashboardView
