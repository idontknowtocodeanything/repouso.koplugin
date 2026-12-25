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
        C.SECONDARY = gray(0xAA, Blitbuffer.COLOR_LIGHT_GRAY)
    else
        COLOR_BG = Blitbuffer.COLOR_WHITE
        COLOR_TEXT = Blitbuffer.COLOR_BLACK
        COLOR_MUTED = Blitbuffer.COLOR_BLACK -- SimpleUI: texto secundário também em preto
        COLOR_SUBTLE = gray(0x30, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_LINE = gray(0x99, Blitbuffer.COLOR_DARK_GRAY)
        COLOR_CARD = Blitbuffer.COLOR_WHITE
        COLOR_PLACEHOLDER = Blitbuffer.COLOR_LIGHT_GRAY
        -- 7.8: o cinza do texto secundário que se vê no e-ink (o 0x30 sai preto)
        C.SECONDARY = gray(0x66, Blitbuffer.COLOR_DARK_GRAY)
    end
    C.BG, C.TEXT, C.MUTED, C.SUBTLE = COLOR_BG, COLOR_TEXT, COLOR_MUTED, COLOR_SUBTLE
    C.LINE, C.CARD, C.PLACEHOLDER, C.dark = COLOR_LINE, COLOR_CARD, COLOR_PLACEHOLDER, dark_render
end
applyPalette(false)

--- Cores do tema (para os popups seguirem a mesma paleta).
function DashboardView.palette(dark)
    applyPalette(dark)
    return { bg = COLOR_BG, text = COLOR_TEXT, muted = COLOR_MUTED, subtle = COLOR_SUBTLE,
             line = COLOR_LINE, secondary = C.SECONDARY, card = COLOR_CARD, placeholder = COLOR_PLACEHOLDER, dark = dark }
end

-- Pasta do plugin (para os ícones em icons/)
local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."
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
local serif_ok
function DashboardView.hasSerif()
    if serif_ok == nil then
        serif_ok = false
        pcall(function()
            local dir = require("fontlist").fontdir
            for _, n in ipairs({ "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf" }) do
                local f = io.open(dir .. "/" .. n, "rb") or io.open(dir .. "/noto/" .. n, "rb")
                if not f then return end
                f:close()
            end
            serif_ok = true
        end)
    end
    return serif_ok
end
function DashboardView.resolveFonts()
    local reg, bold
    pcall(function()
        reg = Font.fontmap and Font.fontmap.cfont
        bold = reg and Font.bold_font_variant and Font.bold_font_variant[reg]
    end)
    -- 7.6.0: letra com serifa (Noto Serif, que vem com o KOReader), como no EinkDashboard
    local fam = DashboardView.font_family
    pcall(function()
        local D = package.loaded["repouso_main"]
        local st = type(D) == "table" and D._store and D._store()
        if not st then return end
        if fam == nil then fam = st:readSetting("font_family") end
        -- 7.6.3: títulos em faixas (7.16: sem linha no menu)
        DashboardView.bands = st:readSetting("band_titles") ~= false
        -- 7.6.7: cada módulo do desenho do EinkDashboard pode ser desligado
        DashboardView.einkNotes = st:readSetting("eink_notes") ~= false
        DashboardView.einkHighlight = st:readSetting("eink_highlight") ~= false
    end)
    if (fam or "serif") == "serif" and DashboardView.hasSerif() then
        reg, bold = "NotoSerif-Regular.ttf", "NotoSerif-Bold.ttf"
    end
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
-- 7.3: a conta fica em repouso_style.lua (a mesma das janelas)
DashboardView.font_scale = 1
local Style = require("repouso_style")
local function fsize(ratio, min)
    return Style.fsize(ratio, min, DashboardView.font_scale)
end
--- 7.24: um TextWidget de uma linha; se passa de `o.max_width`, a letra
--- diminui até caber (no mínimo 12), antes de cortar o fim.
local function fitLine(o, name, ratio, min)
    local size = fsize(ratio, min)
    while true do
        o.face = face(name, size)
        local probe = TextWidget:new{ text = o.text, face = o.face, bold = o.bold }
        local over = probe:getSize().w > o.max_width
        probe:free()
        if not over or size <= 12 then return TextWidget:new(o) end
        size = size - 1
    end
end
--- 7.8: os cinco tamanhos do desenho (rótulo, corpo, título, número, relógio)
function DashboardView.tsize(kind)
    local t = Style.TYPE[kind] or Style.TYPE.body
    return fsize(t[1], t[2])
end

-- Área tocável: repassa tudo ao filho e anota onde foi pintada.
local HitBox = WidgetContainer:extend{ action = nil }
function HitBox:getSize() return self[1]:getSize() end
function HitBox:_mark(x, y)
    local s = self[1]:getSize()
    self.hit = { x = x, y = y, w = s.w, h = s.h }
    if self.up then self.hit.y, self.hit.h = y - self.up, s.h + self.up + (self.down or self.up) end
    if self.to_top then self.hit.y, self.hit.h = 0, y + s.h end -- 7.31: a linha do alto: até a borda da tela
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
    parts[#parts + 1] = tostring(ctx and ctx.settings_rev)
    -- 7.10: a página mudou (a imagem não tem texto)
    parts[#parts + 1] = tostring(ctx and ctx.handnote and ctx.handnote.rev)
    return table.concat(parts, "\1")
end

local current_hits -- lista preenchida durante build()
local function hitbox(widget, action)
    if not current_hits then return widget end
    local box = HitBox:new{ action = action, widget }
    table.insert(current_hits, box)
    return box
end

--- 7.31: a menor linha de tocar da aba Hoje.
function DashboardView.rowMin() return Style.px(48) end
--- 7.31: na aba Hoje, um rótulo que se toca ("AGENDA · HOJE   + 5 eventos"): com o vão de
--- `above` px em cima dele, a área tem pelo menos rowMin(); o que faltar é respiro embaixo.
function DashboardView.tapLabel(w, above, action)
    local pad = DashboardView.rowMin() - above - w:getSize().h
    if pad > 0 then w = VerticalGroup:new{ align = "left", w, VerticalSpan:new{ width = pad } } end
    local box = hitbox(w, action)
    if box ~= w then box.up, box.down = above, 0 end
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

--- 7.26: a data numa linha de `width` px, nunca cortada: por extenso; se não couber,
--- "qui, 24 de dezembro".
function DashboardView.fitLongDate(t, f, width)
    local long = DashboardView.formatLongDate(t)
    local probe = TextWidget:new{ text = long, face = f }
    local over = probe:getSize().w > width
    probe:free()
    if not over then return long end
    local short = I18n and I18n.lang ~= "pt" and I18n.names("WEEKDAYS_SHORT") or WEEKDAYS_SHORT
    return short[os.date("*t", t).wday] .. long:sub((long:find(",", 1, true)))
end

--- 7.0.6: "quinta-feira" (no idioma das telas).
function DashboardView.weekdayName(t)
    local wday = os.date("*t", t).wday
    if I18n and I18n.lang ~= "pt" and I18n.names then
        local ok, names = pcall(I18n.names, "WEEKDAYS")
        if ok and type(names) == "table" and names[wday] then return names[wday] end
    end
    return WEEKDAYS[wday]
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
    s = first .. rest
    if I18n and I18n.lang == "en" then -- 7.31: "Mon, Dec 14": em inglês, o dia e o mês têm maiúscula
        for _, n in ipairs(I18n.names("MONTHS_SHORT")) do s = s:gsub("%f[%a]" .. n:lower() .. "( %d)", n .. "%1") end
        for _, n in ipairs(I18n.names("WEEKDAYS_SHORT")) do s = s:gsub("%f[%a]" .. n:lower() .. ", ", n .. ", ") end
    end
    return s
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

--- 7.6.3: títulos em faixas (o desenho da Folha e do EinkDashboard): um traço
--- na largura toda e, embaixo, o rótulo pequeno e espaçado em cinza.
--- `DashboardView.bands = false` volta aos títulos de antes (negrito, sem traço).
DashboardView.bands = true
DashboardView.einkNotes, DashboardView.einkHighlight = true, true
--- 7.18: `thin` = traço fino em cinza, entre grupos da mesma lista (a altura é a mesma).
function DashboardView.bandWrap(label, width, rule_color, thin)
    local full = math.max(1, Size.line.medium or 2)
    local h = thin and math.min(full, Size.line.thin or 1) or full
    local VG = VerticalGroup:new{ align = "left",
        LineWidget:new{ dimen = Geom:new{ w = width, h = h }, background = thin and C.LINE or rule_color },
        VerticalSpan:new{ width = Size.span.vertical_default + full - h },
        label }
    return VG
end

local function sectionLabel(text, width, right_text, thin)
    local bands = DashboardView.bands ~= false
    local f = bands and face(FACE_REGULAR, DashboardView.tsize("label")) or face(FACE_BOLD, fsize(0.021, 8))
    -- com o traço, o respiro do rótulo diminui: a altura total fica a de antes
    local hs = bands and fsize(0.020, 8) or f.size -- 7.9.2: a letra cresceu; a altura, não
    local h = math.floor(hs * 2.0)
    if bands then
        h = math.max(math.floor(hs * 1.4), h - math.max(1, Size.line.medium or 2) - Size.span.vertical_default)
    end
    local left = DashboardView.trackedText(text, f, bands and (C.SECONDARY or COLOR_MUTED) or COLOR_TEXT, width)
    if not right_text or right_text == "" then
        local w = LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left }
        return bands and DashboardView.bandWrap(w, width, COLOR_TEXT, thin) or w
    end
    if bands then
        local inner = OverlapGroup:new{
            dimen = Geom:new{ w = width, h = h },
            LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, left },
            RightContainer:new{ dimen = Geom:new{ w = width, h = h },
                TextWidget:new{ text = right_text, face = face(FACE_BOLD, fsize(0.024, 8)), fgcolor = COLOR_TEXT,
                    max_width = math.max(10, width - left:getSize().w - Size.span.horizontal_default * 2) } },
        }
        return DashboardView.bandWrap(inner, width, COLOR_TEXT, thin)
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

DashboardView.sectionLabel = sectionLabel -- 7.6.3: para os testes

--- 7.9.2: o rótulo pequeno espaçado ("AGENDA"), um só em todas as telas.
function DashboardView.capsLabel(text, width)
    return DashboardView.trackedText(
        text,
        face(FACE_REGULAR, DashboardView.tsize("label")),
        C.SECONDARY or COLOR_MUTED,
        width
    )
end

--- 7.6.7: a altura de um grupo que ainda vai crescer. O KOReader guarda o
--- tamanho (e a posição dos filhos) na primeira medida; um filho incluído
--- depois fica sem posição e a pintura quebra. Mede e esquece a medida.
function DashboardView.heightOf(g)
    local h = g:getSize().h
    if g.resetLayout then g:resetLayout() end
    return h
end

-- Entre os blocos, só espaço (SimpleUI: módulos separados por respiro, sem filetes)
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
    Style.setScale(DashboardView.font_scale) -- 7.3: as janelas abertas depois seguem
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
    -- 7.0.4: no painel, a página Hoje dos modos Capa, Almanaque e Calmo usa o
    -- modelo deles (as abas embaixo, no lugar do rodapé do bloqueio)
    local panel_tpl = ctx.mode == "standby"
        and (ctx.page or "today") == "today"
        and (
            ctx.template == "cover"
            or ctx.template == "quote"
            or ctx.template == "almanac"
            or ctx.template == "sheet"
            or ctx.template == "month"
            or ctx.template == "handnote"
        )
    if
        panel_tpl
        or (
            ctx.mode == "screensaver"
            and (
                ctx.template == "minimal"
                or ctx.template == "cover"
                or ctx.template == "quote"
                or ctx.template == "reading"
                or ctx.template == "almanac"
                or ctx.template == "sheet"
                or ctx.template == "month"
                or ctx.template == "handnote"
            )
        )
    then
        local content
        local footer
        local okf, f
        if panel_tpl then
            if ctx.pages then okf, f = pcall(DashboardView.pageDots, ctx, width) end
        else
            -- 7.9: com o livro aberto
            okf, f = pcall(DashboardView.lockFooterBook or DashboardView.lockFooter, ctx, width)
        end
        if okf and f then footer = f elseif okf == false then logger.warn("Repouso: rodapé:", f) end
        if panel_tpl and footer then foot_gap = DashboardView.tabGap(footer, foot_gap) end -- 7.3
        local foot_h = footer and (footer:getSize().h + foot_gap) or 0
        -- 6.4: a mesma barra de cima em todos os modelos (a Leitura e o
        -- Almanaque montam a sua, igual, junto com o resto)
        local own_bar = ctx.template == "reading" or ctx.template == "almanac"
        local bar_h = 0
        if not own_bar then
            local okb, probe = pcall(DashboardView.lockBar, ctx, width)
            if okb and probe then
                bar_h = probe:getSize().h + Size.span.vertical_large
                if probe.free then probe:free() end
            end
        end
        foot_h = foot_h + bar_h
        local shown = ctx.template
        if ctx.template == "cover" then
            local ok, res = pcall(DashboardView._buildCoverTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo capa:", res) end
        end
        if ctx.template == "quote" then
            -- sem grifo nenhum ainda: cai na mínima
            -- 7.6.7: com os títulos em faixas, no desenho da Folha
            local build = DashboardView.bands ~= false
                    and DashboardView.einkHighlight ~= false
                    and DashboardView._buildHighlightTemplate
                or DashboardView._buildQuoteTemplate
            local ok, res = pcall(build, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo grifo:", res) end
        end
        if ctx.template == "reading" and DashboardView._buildReadingTemplate then
            local ok, res = pcall(DashboardView._buildReadingTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo leitura:", res) end
        end
        if ctx.template == "almanac" and DashboardView._buildAlmanacTemplate then
            local ok, res = pcall(DashboardView._buildAlmanacTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo almanaque:", res) end
        end
        if ctx.template == "sheet" and DashboardView._buildSheetTemplate then
            local ok, res = pcall(DashboardView._buildSheetTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo folha:", res) end
        end
        if ctx.template == "month" and DashboardView._buildMonthTemplate then -- 7.6.5
            local ok, res = pcall(DashboardView._buildMonthTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo mês:", res) end
        end
        if ctx.template == "handnote" and DashboardView._buildHandnoteTemplate then -- 7.7
            local ok, res = pcall(DashboardView._buildHandnoteTemplate, ctx, width, height - foot_h)
            if ok then content = res else logger.warn("Repouso: modelo nota à mão:", res) end
        end
        if not content then shown = "minimal" end
        content = content or DashboardView._buildMinimalTemplate(ctx, width, height - foot_h)
        local bar
        if bar_h > 0 then
            local okb, b = pcall(DashboardView.lockBar, ctx, width, shown)
            if okb and b then bar = b else logger.warn("Repouso: barra de cima:", b) end
        end
        if footer or bar then
            local g = VerticalGroup:new{ align = "center" }
            if bar then
                table.insert(g, bar)
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
            end
            table.insert(g, LeftContainer:new{ dimen = Geom:new{ w = width, h = height - foot_h }, content })
            if footer then
                table.insert(g, VerticalSpan:new{ width = foot_h - bar_h - footer:getSize().h })
                table.insert(g, footer)
            end
            content = g
        end
        return DashboardView._screenFrame(content, sw, sh, margin, margin_b, width, height)
    end
    if ctx.mode == "standby" and ctx.page and DashboardView._PAGE_BUILDERS[ctx.page] then
        return DashboardView._screenFrame(
            DashboardView._buildPage(ctx, width, height),
            sw,
            sh,
            margin,
            margin_b,
            width,
            height
        )
    end
    return DashboardView._buildFull(ctx)
end

-- 5.4: clima, tela de descanso e páginas do painel em arquivos próprios
-- (este tinha 2.600 linhas). As cores e fontes vêm de DashboardView.C.
do
    local P = {
        C = C, CenterContainer = CenterContainer, Device = Device, FrameContainer = FrameContainer,
        Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan, I18n = I18n,
        LeftContainer = LeftContainer, LineWidget = LineWidget, OverlapGroup = OverlapGroup,
        RightContainer = RightContainer, Screen = Screen, Size = Size, T = T, TextBoxWidget = TextBoxWidget,
        TextWidget = TextWidget, VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, Widget = Widget,
        applyPalette = applyPalette, face = face, fsize = fsize, fitLine = fitLine, hitbox = hitbox, logger = logger, mark = mark,
        sectionLabel = sectionLabel, startOfDay = startOfDay, cachedSection = cachedSection,
    }
    -- 6.1: as partes novas primeiro (elas põem em P o que as outras usam)
    for _, name in ipairs({
        "repouso_view_top",
        "repouso_view_agenda",
        "repouso_view_books",
        "repouso_view_quote",
        "repouso_view_weather",
        "repouso_view_lock",
        "repouso_view_pages",
        "repouso_view_notes",
        "repouso_view_reading",
        "repouso_view_almanac",
        "repouso_view_sheet",
        "repouso_view_month",
        "repouso_view_noterow",
        "repouso_view_highlight",
        "repouso_view_handnote",
        "repouso_view_full",
    }) do
        local ok, err = pcall(function() require(name)(DashboardView, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return DashboardView
