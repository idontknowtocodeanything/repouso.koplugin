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
-- 7.3: a conta fica em repouso_style.lua (a mesma das janelas)
DashboardView.font_scale = 1
local Style = require("repouso_style")
local function fsize(ratio, min)
    return Style.fsize(ratio, min, DashboardView.font_scale)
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
    parts[#parts + 1] = tostring(ctx and ctx.settings_rev)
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

-- 6.1: barra de cima e relógio (repouso_view_top), agenda (repouso_view_agenda),
-- livros (repouso_view_books) e grifo/personagens (repouso_view_quote) em arquivos próprios
local P_shared -- (preenchido no fim do arquivo)
local function buildTopBar(...) return P_shared.buildTopBar(...) end
local function buildClock(...) return DashboardView._buildClock(...) end
local function buildHero(...) return DashboardView._buildHero(...) end
local function buildAgenda(...) return DashboardView._buildAgenda(...) end
local function cachedBooks(...) return DashboardView._cachedBooks(...) end
local function buildQuote(...) return DashboardView._buildQuote(...) end
local function buildPeople(...) return DashboardView._buildPeople(...) end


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
    local panel_tpl = ctx.mode == "standby" and (ctx.page or "today") == "today"
        and (ctx.template == "cover" or ctx.template == "quote" or ctx.template == "almanac")
    if panel_tpl or (ctx.mode == "screensaver" and (ctx.template == "minimal" or ctx.template == "cover" or ctx.template == "quote"
        or ctx.template == "reading" or ctx.template == "almanac")) then
        local content
        local footer
        local okf, f
        if panel_tpl then
            if ctx.pages then okf, f = pcall(DashboardView.pageDots, ctx, width) end
        else
            okf, f = pcall(DashboardView.lockFooter, ctx, width)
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
            local ok, res = pcall(DashboardView._buildQuoteTemplate, ctx, width, height - foot_h)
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
            dots_gap = DashboardView.tabGap(d, dots_gap) -- 7.3: a barra cresceu, o espaço encolhe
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
        -- 6.6.5: "Sua leitura" em barras, como no modelo Leitura (os cartões, se escolhidos)
        local okc, cw
        if ctx.cards_style ~= "cards" and ctx.reading_week then
            okc, cw = pcall(DashboardView.readingStats, ctx, width, math.floor(height * 0.05), true)
        else
            okc, cw = pcall(DashboardView.readingCards, ctx, width)
        end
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
        -- 6.2: na tela de descanso as capas ficam maiores (a agenda cede um pouco)
        if ctx.mode == "screensaver" and share == 0.53 then share = 0.60 end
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
    local P = { C = C, CenterContainer = CenterContainer, Device = Device, FrameContainer = FrameContainer, Geom = Geom, HorizontalGroup = HorizontalGroup, HorizontalSpan = HorizontalSpan, I18n = I18n, LeftContainer = LeftContainer, LineWidget = LineWidget, OverlapGroup = OverlapGroup, RightContainer = RightContainer, Screen = Screen, Size = Size, T = T, TextBoxWidget = TextBoxWidget, TextWidget = TextWidget, VerticalGroup = VerticalGroup, VerticalSpan = VerticalSpan, Widget = Widget, applyPalette = applyPalette, face = face, fsize = fsize, hitbox = hitbox, logger = logger, mark = mark, sectionLabel = sectionLabel, startOfDay = startOfDay, cachedSection = cachedSection }
    P_shared = P
    -- 6.1: as partes novas primeiro (elas põem em P o que as outras usam)
    for _, name in ipairs({ "repouso_view_top", "repouso_view_agenda", "repouso_view_books", "repouso_view_quote",
                            "repouso_view_weather", "repouso_view_lock", "repouso_view_pages", "repouso_view_reading",
                            "repouso_view_almanac" }) do
        local ok, err = pcall(function() require(name)(DashboardView, P) end)
        if not ok then logger.warn("Repouso:", name, "não carregou:", err) end
    end
end

return DashboardView
