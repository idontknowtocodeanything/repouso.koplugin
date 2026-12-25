--[[--
Janela (popup) no estilo do SimpleUI: cartão branco com cantos arredondados
e borda fina, título em negrito com subtítulo discreto, botão de fechar,
conteúdo com bastante respiro e botões planos do próprio KOReader no rodapé.

Uso:
    Popup:new{
        title = "Agenda", subtitle = "próximos 14 dias",
        pages = { widget1, widget2 },      -- ou content = widget
        buttons = { { text = "Atualizar", callback = fn } },
        dark = false,
    }
O conteúdo de cada página é montado por quem chama, com a largura
`Popup.contentWidth()` e a altura `Popup.contentHeight()`.
Toque fora do cartão ou no × fecha. ‹ › trocam de página.
]]

local Blitbuffer = require("ffi/blitbuffer")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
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
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local Select = require("repouso_textselect")
local Screen = Device.screen

local Popup = InputContainer:extend{
    name = "repouso_popup",
    modal = true,
    is_repouso_popup = true,
    title = "",
    subtitle = nil,
    pages = nil,
    content = nil,
    buttons = nil,     -- { {text=, callback=}, ... } (uma linha) ou { {linha 1}, {linha 2} }
    dark = false,
    colors = nil,      -- paleta (DashboardView.palette)
    page = 1,
    on_close = nil,
    tap_pages = false, -- leitura: toque na metade direita do texto avança, na esquerda volta
    keep_pages = false, -- true: quem chamou reaproveita as páginas depois de fechar
    fullscreen = false, -- 5.3.1: ocupa a tela toda (leitura), mas continua popup: ×, Voltar e botões fecham
}

local function short() return math.min(Screen:getWidth(), Screen:getHeight()) end

function Popup.outerWidth(full)
    if full then return Screen:getWidth() end
    -- 7.26: a margem é a do lado menor: deitado, a janela também cobre o painel
    return Screen:getWidth() - (short() - math.floor(short() * 0.9))
end

function Popup.padding()
    return math.floor(short() * 0.045)
end
--- 7.18: o respiro entre o título, o corpo e os botões.
function Popup.gap() return math.floor(Popup.padding() / 3) end

--- 7.18: altura mínima do que se toca numa janela: botões e linhas das listas.
function Popup.touchRow() return Style.px(54) end
function Popup.listRow() return Style.px(48) end
--- Uma linha de lista: o conteúdo no meio da altura; as linhas encostam uma na
--- outra. A FrameContainer guarda a posição ao pintar (dimen): é a área do toque.
function Popup.row(w, bg, on_tap)
    local spare = math.max(Size.span.vertical_default * 2, on_tap and Popup.listRow() - w:getSize().h or 0)
    local top = math.floor(spare / 2)
    local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, padding_top = top,
        padding_bottom = spare - top, background = bg, w }
    box.tap_callback = on_tap
    return box
end
local function fontNames()
    local ok, V = pcall(require, "repouso_view")
    if ok and V and V.resolveFonts then
        local ok2, r, b = pcall(V.resolveFonts)
        if ok2 and r and b then return r, b end
    end
    return "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
end
--- Linhas de um ButtonTable ou ButtonDialog nessa altura (a do KOReader, com a
--- letra dos botões, dá uns 36 px tocáveis num Kindle de 600 px). Devolve `rows`.
function Popup.tall(rows)
    local h = math.max(1, Popup.touchRow() - 2 * (Size.padding.buttontable or 0))
    local face = fontNames() -- 7.24: a letra das janelas em todos os quadros
    for _, r in ipairs(rows) do
        for _, b in ipairs(r) do b.height, b.font_face = b.height or h, b.font_face or face end
    end
    return rows
end

--- 7.28: a pergunta do KOReader (ConfirmBox) com os botões nessa altura. Os
--- campos são os dela; ela monta os botões sozinha, então a tabela é ajustada
--- só enquanto a caixa se monta.
function Popup.confirm(o)
    local ConfirmBox = require("ui/widget/confirmbox")
    local ButtonTable = require("ui/widget/buttontable")
    o.cancel_text = o.cancel_text or require("repouso_i18n").T("Cancelar")
    o.init = function(box)
        if not ConfirmBox.init then return end
        local own, new = rawget(ButtonTable, "new"), ButtonTable.new
        ButtonTable.new = function(class, t)
            if t and t.buttons then Popup.tall(t.buttons) end
            return new(class, t)
        end
        local ok, err = pcall(ConfirmBox.init, box)
        ButtonTable.new = own -- (nil: volta a valer a herdada)
        if not ok then error(err, 0) end
    end
    local box = ConfirmBox:new(o)
    UIManager:show(box)
    return box
end

local function border(full) return full and 0 or Size.border.window end

function Popup.contentWidth(full)
    return Popup.outerWidth(full) - 2 * Popup.padding() - 2 * border(full)
end

--- 5.5.1: altura real de `rows` linhas de botões (com o filete de cima),
--- medida numa ButtonTable do próprio KOReader. Antes era estimada com a
--- altura de um item de menu, menor que a de um botão: com três linhas
--- (páginas, navegação, letra) a última saía cortada na borda da tela.
local footer_cache = {}
function Popup.footerHeight(rows)
    rows = math.max(0, rows or 1)
    if rows == 0 then return 0 end
    local key = rows .. "|" .. Screen:getWidth() .. "x" .. Screen:getHeight()
    if footer_cache[key] then return footer_cache[key] end
    local estimate = Size.item.height_default * rows + Size.line.thin
    local ok, h = pcall(function()
        local ButtonTable = require("ui/widget/buttontable")
        local list = {}
        for i = 1, rows do
            list[i] = { { text = "Ag", callback = function() end } }
        end
        local bt = ButtonTable:new{ width = Popup.outerWidth(true), buttons = Popup.tall(list), zero_sep = true }
        local hh = bt:getSize().h
        if bt.free then pcall(bt.free, bt) end
        return hh
    end)
    local res = (ok and type(h) == "number" and h > 0) and (h + Size.line.thin) or estimate
    -- nunca menos que a estimativa antiga (ela já era usada e cabia nas janelas menores)
    res = math.max(res, estimate)
    footer_cache[key] = res
    return res
end

-- Altura útil do conteúdo: tela menos margens, título e rodapé.
-- `rows`: linhas de botões embaixo (padrão 1). As medidas seguem as do build.
function Popup.contentHeight(full, rows)
    local sh = Screen:getHeight()
    -- barra do título (padding em cima, respiro embaixo) + filete + os dois respiros do corpo
    local chrome = math.floor(Popup.titleFace().size * 1.6) + Popup.padding() + Popup.gap() * 3 + Size.line.thin
    local footer_h = Popup.footerHeight(rows or 1)
    if full then
        -- tela cheia: só o título, o corpo e o rodapé (sem margem em volta)
        return sh - chrome - footer_h
    end
    -- 7.18: a mesma margem dos lados em cima e embaixo: cobre a barra do alto e as abas por inteiro
    return sh - (Screen:getWidth() - Popup.outerWidth()) - chrome - footer_h - 2 * border(full)
end

--- 6.5: aviso curto que some sozinho e não pede toque (a Notification do
--- KOReader, no alto da tela, como os avisos do próprio KOReader e do
--- SimpleUI). Texto longo, que não caberia numa linha, ou erro: a janela de
--- aviso de sempre, com o tempo dado.
Popup.TOAST_MAX = 44 -- caracteres
-- Não se chama "toast": o KOReader lê widget.toast e trataria toda janela como aviso passageiro.
function Popup.brief(text, timeout)
    text = tostring(text or "")
    if Device.screen_saver_mode and Popup.lockAt() then -- 7.10.2: bloqueado: só no registro
        pcall(function() require("repouso_log").info("aviso com a tela bloqueada: " .. text) end)
        return "bloqueado"
    end
    local len = 0
    for _ in text:gmatch("[^\128-\191]") do len = len + 1 end
    timeout = math.max(timeout or 3, math.ceil(2 + len / 12)) -- 7.24: tempo de ler
    -- 7.22: sobre o relógio de mesa deitado, o aviso é desenhado por ele, na posição dele
    local stand = package.loaded["repouso_stand"]
    local scr = type(stand) == "table" and stand.active
    if scr and not scr.closed and not scr.over and scr:angle() ~= 0 and not Popup.anyOpen() then
        require("repouso_undo").inClock(scr, text, timeout)
        return "relógio"
    end
    if len <= Popup.TOAST_MAX and not text:find("\n", 1, true) then
        local ok = pcall(function()
            local Notification = require("ui/widget/notification")
            -- modal: sem isso o KOReader o põe atrás de uma janela aberta
            UIManager:show(Notification:new{ text = text, modal = true, timeout = timeout })
        end)
        if ok then return "toast" end
    end
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = text, timeout = timeout })
    return "info"
end

--- 6.4: "atualizado 21:10" (hoje) ou "atualizado 11/12 21:10": o mesmo
--- formato no subtítulo de todas as janelas e na página de notícias.
function Popup.updatedText(ts, now)
    ts = tonumber(ts)
    if not ts or ts <= 0 or ts > 4e9 then return nil end -- (hora de um arquivo estragado)
    now = now or os.time()
    local ok, I18n = pcall(require, "repouso_i18n")
    local T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
    if os.date("%Y-%m-%d", ts) == os.date("%Y-%m-%d", now) then
        return T("atualizado") .. " " .. os.date("%H:%M", ts)
    end
    return T("atualizado") .. " " .. os.date("%d/%m %H:%M", ts)
end

-- 7.3: título e subtítulo na escala da letra escolhida (repouso_style.lua)
function Popup.titleFace() return Font:getFace(select(2, fontNames()), Style.fsize(0.036, 1)) end
function Popup.subFace() return Font:getFace((fontNames()), Style.fsize(0.026, 1)) end

function Popup:init()
    self.colors = self.colors or {
        bg = Blitbuffer.COLOR_WHITE, text = Blitbuffer.COLOR_BLACK,
        muted = Blitbuffer.COLOR_DARK_GRAY, line = Blitbuffer.COLOR_DARK_GRAY,
    }
    if not self.pages then self.pages = { self.content } end
    -- tela cheia: o KOReader não repinta o que está por baixo (mais rápido)
    if self.fullscreen then self.covers_fullscreen = true end
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapOutside = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipePage = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
        -- 7.4: toque longo seleciona palavras no texto (como no TextViewer do
        -- KOReader); ao soltar, Copiar e as ações de quem abriu a janela
        if self.text_select then
            self.ges_events.HoldStartText = { GestureRange:new{ ges = "hold", range = self.dimen } }
            self.ges_events.HoldPanText = { GestureRange:new{ ges = "hold_pan", range = self.dimen } }
            self.ges_events.HoldReleaseText = { GestureRange:new{ ges = "hold_release", range = self.dimen } }
        end
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self:build()
end

function Popup:build()
    local c = self.colors
    local pad, gap = Popup.padding(), Popup.gap()
    local full = self.fullscreen
    local inner_w = Popup.outerWidth(full) - 2 * border(full)
    local cw = Popup.contentWidth(full)

    -- título + subtítulo à esquerda, × à direita
    local tface, sface = Popup.titleFace(), Popup.subFace()
    local close_face = Font:getFace("cfont", math.floor(tface.size * 1.25))
    local close = TextWidget:new{ text = "×", face = close_face, fgcolor = c.text }
    local close_w = close:getSize().w + pad
    -- sem subtítulo o título usa a largura toda (ex.: "domingo, 13 de dezembro")
    local has_sub = self.subtitle and self.subtitle ~= ""
    local title_max = has_sub and math.floor((cw - close_w) * 0.6) or math.max(10, cw - close_w - pad)
    local head = HorizontalGroup:new{ align = "center",
        TextWidget:new{ text = self.title, face = tface, fgcolor = c.text, max_width = title_max } }
    if has_sub then
        local used = head:getSize().w
        head = HorizontalGroup:new{ align = "center", head[1],
            TextWidget:new{ text = "  " .. self.subtitle, face = sface, fgcolor = c.muted,
                max_width = math.max(10, cw - close_w - used) } }
    end
    local title_h = math.floor(tface.size * 1.6)
    -- área generosa (7.3: no mínimo 52 × 52 px)
    self.close_box =
        { w = math.max(close_w + pad, Style.touchMin()), h = math.max(title_h + pad + 2 * gap, Style.touchMin()) }
    local title_bar = FrameContainer:new{
        bordersize = 0, margin = 0, padding = pad, padding_bottom = gap,
        background = c.bg,
        OverlapGroup:new{
            dimen = Geom:new{ w = cw, h = title_h },
            LeftContainer:new{ dimen = Geom:new{ w = cw, h = title_h }, head },
            RightContainer:new{ dimen = Geom:new{ w = cw, h = title_h }, close },
        },
    }

    -- 7.3.6: o Mais… abre na própria janela, no lugar da página
    local page = self._more and self:moreList(cw) or self.pages[self.page] or VerticalSpan:new{ width = 0 }
    -- altura do corpo: fixa (janela sempre do mesmo tamanho) ou a da maior
    -- página, para a janela não encolher ao virar a página
    local body_h = 0
    if self.fixed then
        local nrows = #Popup.buttonRows(self.buttons)
        -- 7.3: sem botões (só o ×), o corpo ganha a altura do rodapé
        body_h = Popup.contentHeight(full, nrows + 1)
        -- 6.4: com uma página só, sem a linha "‹ 1 / 1 ›" (botões apagados
        -- não dizem nada); o espaço dela fica no corpo e a janela não muda
        if #self.pages <= 1 then
            body_h = body_h + math.max(0, Popup.footerHeight(nrows + 1) - Popup.footerHeight(nrows))
        end
    else
        for _, p in ipairs(self.pages) do body_h = math.max(body_h, p:getSize().h) end
        if self._more then body_h = math.max(body_h, page:getSize().h) end -- a lista do Mais… inteira
    end
    local page_h = page:getSize().h
    local body = FrameContainer:new{
        bordersize = 0, margin = 0, background = c.bg,
        padding = pad, padding_top = gap, padding_bottom = gap,
        LeftContainer:new{ dimen = Geom:new{ w = cw, h = body_h },
            VerticalGroup:new{ align = "left", page,
                VerticalSpan:new{ width = math.max(0, body_h - page_h) } } },
    }

    self.body = body
    local vg = VerticalGroup:new{ align = "left",
        title_bar,
        LineWidget:new{ dimen = Geom:new{ w = inner_w, h = Size.line.thin }, background = c.bg },
        body,
    }

    -- rodapé: paginação numa linha própria (‹ 1 / 2 ›) e botões do chamador
    -- tela cheia: espaço entre o corpo e o rodapé (a altura vem depois)
    local filler
    if full then
        filler = VerticalSpan:new{ width = 0 }
        table.insert(vg, filler)
    end
    local rows = {}
    if self._more then
        local okI, I18n = pcall(require, "repouso_i18n")
        local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
        table.insert(rows, { { text = T("‹ Voltar"), callback = function() self:closeMore() end } })
    elseif #self.pages > 1 then
        table.insert(rows, {
            { text = "‹", enabled = self.page > 1, callback = function() self:goPage(self.page - 1) end },
            { text = string.format("%d / %d", self.page, #self.pages), id = "page_count", enabled = false, callback = function() end },
            { text = "›", enabled = self.page < #self.pages, callback = function() self:goPage(self.page + 1) end },
        })
    end
    for _, list in ipairs(self._more and {} or Popup.buttonRows(self.buttons)) do
        local row = {}
        for _, b in ipairs(list) do
            table.insert(row, {
                text = b.text,
                enabled = b.enabled ~= false,
                callback = Safe.wrap("botão " .. tostring(b.text), function()
                    if b.close then self:close("botão " .. tostring(b.text)) end
                    b.callback(self)
                end),
            })
        end
        if #row > 0 then table.insert(rows, row) end
    end
    local footer
    if #rows > 0 then
        local ok, ButtonTable = pcall(require, "ui/widget/buttontable")
        if ok then
            footer = VerticalGroup:new{ align = "left" }
            table.insert(
                footer,
                LineWidget:new{ dimen = Geom:new{ w = inner_w, h = Size.line.thin }, background = c.bg }
            )
            if c.dark then
                -- o Button do KOReader tem fundo branco e texto preto fixos:
                -- no tema escuro, fundo do tema (via `background`) e texto claro
                for _, r in ipairs(rows) do
                    for _, b in ipairs(r) do b.background = c.bg end
                end
            end
            local bt = ButtonTable:new{
                width = inner_w,
                buttons = Popup.tall(rows),
                zero_sep = true,
                show_parent = self,
            }
            if c.dark then Popup.darkenButtons(bt, c) end
            local count = bt.getButtonById and bt:getButtonById("page_count")
            if count and count.label_widget then count.label_widget.fgcolor = c.text end -- 7.24: informação, não botão apagado
            Popup.hideRules(bt, c)
            table.insert(footer, bt)
        end
    end

    local content = vg
    if full then
        -- tela cheia: os botões ficam colados embaixo
        -- soma das partes (medir o grupo antes de incluir o rodapé faria o
        -- KOReader guardar a medida errada e quebrar a pintura)
        local top_h = 0
        for _, part in ipairs(vg) do top_h = top_h + part:getSize().h end
        local foot_h = footer and footer:getSize().h or 0
        local rest = self.dimen.h - top_h - foot_h
        if rest >= 0 then
            filler.width = rest
            if footer then table.insert(vg, footer) end
            if vg.resetLayout then vg:resetLayout() end
        elseif footer then
            -- 5.5.1: o conteúdo passou da tela: os botões ficam presos à borda
            -- de baixo, inteiros e por cima do texto (antes saíam cortados)
            local screen = Geom:new{ w = self.dimen.w, h = self.dimen.h }
            content = OverlapGroup:new{ dimen = screen, vg,
                BottomContainer:new{ dimen = screen:copy(),
                    FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, footer } } }
            self.footer_pinned = true
        end
    elseif footer then
        table.insert(vg, footer)
    end
    self.frame = FrameContainer:new{
        radius = (not full) and Size.radius.window or nil,
        bordersize = border(full),
        -- tela cheia: o fundo cobre a tela toda, mesmo que o conteúdo sobre um pouco
        width = full and self.dimen.w or nil,
        height = full and self.dimen.h or nil,
        color = c.text,
        background = c.bg,
        padding = 0,
        margin = 0,
        content,
    }
    -- medidas guardadas apagadas antes de pintar (ver DashboardView.relayout)
    pcall(function() require("repouso_view").relayout(content) end)
    self[1] = full and self.frame or CenterContainer:new{ dimen = self.dimen:copy(), self.frame }
end

--- Pinta o texto dos botões de uma ButtonTable com as cores do tema escuro.
--- Sem filetes, como no SimpleUI: as linhas entre os botões do ButtonTable
--- do KOReader ficam da cor do fundo (o espaço que ocupam continua igual).
function Popup.hideRules(widget, c, depth)
    depth = depth or 0
    if type(widget) ~= "table" or depth > 12 then return end
    if getmetatable(widget) == LineWidget then
        widget.background = c.bg
        return
    end
    if widget.label_widget then return end
    for _, child in ipairs(widget) do Popup.hideRules(child, c, depth + 1) end
    if widget.container and widget.container ~= widget[1] then Popup.hideRules(widget.container, c, depth + 1) end
end

function Popup.darkenButtons(widget, c, depth)
    depth = depth or 0
    if type(widget) ~= "table" or depth > 12 then return end
    if widget.label_widget and widget.frame then
        local lw = widget.label_widget
        lw.fgcolor = (widget.enabled == false) and c.line or c.text
        if lw.bgcolor then lw.bgcolor = c.bg end -- 5.6: sem `~= nil` (cor é cdata)
        widget.frame.background = c.bg
        return
    end
    for _, child in ipairs(widget) do Popup.darkenButtons(child, c, depth + 1) end
    if widget.container then Popup.darkenButtons(widget.container, c, depth + 1) end
end

function Popup:goPage(n)
    if self._more then return end
    if n < 1 or n > #self.pages or n == self.page then return end
    self.page = n
    self:build()
    -- redesenha também o que está por baixo: nada da página anterior sobra
    UIManager:setDirty("all", "ui")
end

--[==[ 7.3: "Mais…": as ações que não cabem na janela (no máximo 4 por
     janela) num ButtonDialog do KOReader, um botão por linha. `entries`:
     { text, callback(parent), enabled, keep } (keep: não fecha a janela de
     baixo). Um toque fora fecha só o Mais…. O botão guarda as entradas em
     `more` (para procurar uma ação pelo nome). ]==]
function Popup.moreButton(entries, title)
    local okI, I18n = pcall(require, "repouso_i18n")
    local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
    local list = {}
    for _, e in ipairs(entries or {}) do if type(e) == "table" and e.text then list[#list + 1] = e end end
    return { text = T("Mais…"), more = list, callback = function(parent)
        -- 7.3.6: dentro da janela (lista no lugar da página, "‹ Voltar"
        -- embaixo). Um ButtonDialog por cima não respondia nas janelas de
        -- várias páginas e na leitura em tela cheia; e no e-ink uma janela
        -- só é um redesenho a menos.
        if type(parent) == "table" and parent.openMore then
            parent:openMore(list, title)
            return
        end
        local ButtonDialog = require("ui/widget/buttondialog")
        local dialog
        local rows = {}
        for _, e in ipairs(list) do
            rows[#rows + 1] = { { text = e.text, enabled = e.enabled ~= false,
                callback = Safe.wrap("Mais… › " .. tostring(e.text), function()
                    UIManager:close(dialog)
                    e.callback(parent)
                end) } }
        end
        dialog = ButtonDialog:new{ title = title, info_face = Popup.titleFace(), buttons = Popup.tall(rows), modal = true }
        UIManager:show(dialog)
    end }
end

function Popup:openMore(list, title)
    self._more = list
    self._more_title = title
    self:build()
    UIManager:setDirty("all", "ui")
end

function Popup:closeMore()
    if not self._more then return end
    self._more = nil
    self:build()
    UIManager:setDirty("all", "ui")
end

--- As ações do Mais…, uma por linha, botões largos (alvo de toque grande).
function Popup:moreList(cw)
    local c = self.colors
    local rows = {}
    for _, e in ipairs(self._more or {}) do
        rows[#rows + 1] = { { text = e.text, enabled = e.enabled ~= false, align = "left",
            callback = Safe.wrap("Mais… › " .. tostring(e.text), function()
                self._more = nil
                if e.keep then
                    self:build()
                    UIManager:setDirty("all", "ui")
                else
                    self:close("Mais… › " .. tostring(e.text))
                end
                e.callback(self)
            end) } }
    end
    local ok, ButtonTable = pcall(require, "ui/widget/buttontable")
    if not ok or #rows == 0 then return VerticalSpan:new{ width = 0 } end
    local bt = ButtonTable:new{ width = cw, buttons = Popup.tall(rows), zero_sep = true, show_parent = self }
    if c.dark then Popup.darkenButtons(bt, c) end
    self.more_table = bt
    -- o nome da lista (ou o trecho selecionado) em cima, discreto
    if type(self._more_title) == "string" and self._more_title ~= "" and self._more_title ~= self.title then
        local okT, TB = pcall(require, "ui/widget/textboxwidget")
        if okT then
            return VerticalGroup:new{
                align = "left",
                TB:new{
                    text = self._more_title,
                    face = Popup.subFace(),
                    width = cw,
                    fgcolor = c.muted,
                    bgcolor = c.bg,
                },
                VerticalSpan:new{ width = Size.span.vertical_large },
                bt,
            }
        end
    end
    return bt
end

--- 7.3: todas as ações de uma janela, as do Mais… incluídas (testes, busca).
function Popup.allActions(buttons)
    local out = {}
    for _, b in ipairs(Popup.flatButtons(buttons)) do
        out[#out + 1] = b
        for _, e in ipairs(b.more or {}) do out[#out + 1] = e end
    end
    return out
end

--- Botões em linhas: uma lista simples é uma linha só.
function Popup.buttonRows(buttons)
    if type(buttons) ~= "table" or #buttons == 0 then return {} end
    if type(buttons[1]) == "table" and buttons[1].text == nil and type(buttons[1][1]) == "table" then
        return buttons
    end
    return { buttons }
end

--- Todos os botões numa lista só (para procurar um pelo texto).
function Popup.flatButtons(buttons)
    local out = {}
    for _, row in ipairs(Popup.buttonRows(buttons)) do
        for _, b in ipairs(row) do out[#out + 1] = b end
    end
    return out
end

--- Altura do corpo nas janelas de tamanho fixo (já descontada a linha "‹ 1 / 2 ›").
--- extra_rows: linhas de botões além da primeira.
function Popup.fixedBodyHeight(extra_rows, full)
    -- a linha "‹ 1 / 2 ›" + a primeira linha de botões + as extras
    return Popup.contentHeight(full, 2 + (extra_rows or 0))
end

--[[ 7.10.2: com a tela de descanso na frente, nenhuma janela do Repouso (nem
     aviso de linha única) fica por cima dela: o que abriu depois do bloqueio,
     por exemplo um download que terminou, desce para baixo da tela e aparece ao
     desbloquear. Só mexe nas janelas do Repouso e nos avisos passageiros; a
     tela de senha de outro plugin continua por cima. Devolve quantas desceram. ]]
local function lockAt()
    local stack = UIManager._window_stack
    for i = 1, type(stack) == "table" and #stack or 0 do
        local w = type(stack[i]) == "table" and stack[i].widget
        if type(w) == "table" and (w._repouso or w.name == "ScreenSaver") then return i, stack end
    end
end
Popup.lockAt = lockAt
function Popup.belowLock()
    local at, stack = lockAt()
    if not at then return 0 end
    local n = 0
    for i = at + 1, #stack do
        local w = stack[i].widget
        if type(w) == "table" and (w.is_repouso_popup or w.toast) then
            table.insert(stack, at + n, table.remove(stack, i))
            n = n + 1
        end
    end
    return n, stack[at + n].widget
end

function Popup:onShow()
    if Device.screen_saver_mode then
        local ok, n = pcall(Popup.belowLock)
        if ok and n > 0 then return true end -- nada a pintar agora
    end
    UIManager:setDirty(self, "full")
    return true
end

--- `how`: como fechou (vai para o registro quando o painel fecha logo depois)
function Popup:close(how)
    self._close_how = self._close_how or how
    UIManager:close(self)
end

function Popup:onClose()
    self:close("voltar")
    return true
end

--[[ 6.6.1: o toque que fecha uma janela às vezes chega duas vezes ao
     Kindle (ou a tela demora e o dedo toca de novo): o segundo caía no
     painel, fora das áreas, e fechava o painel também, voltando à tela do
     SimpleUI. O painel ignora toques logo depois de uma janela fechar. ]]
Popup.GUARD_CLOSE = 1.0  -- s: toque fora das áreas (fecharia o painel)
Popup.GUARD_ACTION = 0.5 -- s: toque numa área (abriria outra janela)
local okSocket, socket = pcall(require, "socket")
local gettime = okSocket and type(socket) == "table" and socket.gettime or nil
function Popup.now() return gettime and gettime() or os.time() end

--- Para as caixas do KOReader abertas sobre o painel (teclado, confirmação):
--- conta como uma janela que acabou de fechar.
function Popup.markClosed(how)
    Popup.last_closed, Popup.last_how = Popup.now(), how or "caixa de texto"
end

--- Segundos desde que a última janela fechou (nil: nenhuma fechou ainda) e como.
--- 7.3.5: há uma janela do Repouso aberta (na pilha de janelas do KOReader)?
function Popup.anyOpen()
    local stack = UIManager._window_stack
    if type(stack) ~= "table" then return false end
    for _, w in ipairs(stack) do
        if type(w) == "table" and type(w.widget) == "table" and w.widget.is_repouso_popup then return true end
    end
    return false
end

function Popup.sinceClosed()
    if not Popup.last_closed then return nil end
    return math.max(0, Popup.now() - Popup.last_closed), Popup.last_how
end

function Popup:onCloseWidget()
    Popup.last_closed, Popup.last_how = Popup.now(), self._close_how or "pelo Repouso"
    -- 5.3.1: limpa só a área da janela (antes: a tela inteira piscava)
    local region = self.frame and self.frame.dimen
    if region and region.w and region.w > 0 then
        region = region:copy()
        UIManager:setDirty(nil, function() return "flashui", region end)
    else
        UIManager:setDirty(nil, "full")
    end
    if self.on_close then self.on_close() end
    -- 7.0.2: o painel por baixo remonta o que ficou parado (repouso_screen.lua)
    if Popup.after_close then pcall(Popup.after_close) end
    -- 7.15: aberta por um cartão do Bookshelf: ele mostra o que mudou
    local C = package.loaded["repouso_cards"]
    if type(C) == "table" and C.touched then UIManager:nextTick(function() pcall(C.settle) end) end
    -- solta a memória das páginas (textos e caixas) já ao fechar: no Kindle
    -- com pouca RAM, várias janelas abertas e fechadas somavam até o coletor
    -- passar. Ícones vêm do cache do KOReader e não são soltos aqui.
    if not self.keep_pages and not self._freed then
        self._freed = true
        Popup.freed = (Popup.freed or 0) + 1
        for _, pg in ipairs(self.pages or {}) do
            if type(pg) == "table" and pg.free then pcall(pg.free, pg) end
        end
        collectgarbage("step", 0)
    end
end

--- 7.3.2: a janela fica com todos os gestos (toque, toque longo, arrastar...).
--- O KOReader passa o gesto que ninguém usou aos widgets "sempre ativos" de
--- baixo, e a tela inicial do SimpleUI abria o livro tocado por baixo da janela.
function Popup:onGesture(ev)
    local ok, handled = pcall(InputContainer.onGesture, self, ev)
    if ok and handled then return handled end
    return true
end

-- 7.14.1: a seleção marca o próprio texto (repouso_textselect.lua)
function Popup:onHoldStartText(_, ges)
    if not self._more and ges and ges.pos then
        Select.start(self, self.pages and self.pages[self.page], ges.pos)
    end
    return true
end
function Popup:onHoldPanText(_, ges)
    if ges and ges.pos then Select.pan(self, ges.pos) end
    return true
end
function Popup:onHoldReleaseText(_, ges)
    local text = Select.finish(self, ges and ges.pos)
    if text then self:onTextSelected(text) end
    return true
end

--- O que fazer com o texto selecionado, num menu perto dele.
function Popup:onTextSelected(text)
    if type(text) ~= "string" or not text:match("%S") then return end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local okI, I18n = pcall(require, "repouso_i18n")
    local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
    local list = { { text = T("Copiar"), callback = function()
        local okD, Device2 = pcall(require, "device")
        if okD and Device2.input and Device2.input.setClipboardText then pcall(Device2.input.setClipboardText, text) end
        Popup.clipboard = text
        Popup.brief(T("Copiado."), 2)
    end } }
    -- 7.5: como no KOReader: Dicionário e Traduzir. A janela deixa de ser
    -- "modal" por um instante, para a resposta aparecer por cima dela.
    local function above(fn)
        return function()
            self.modal = false
            pcall(fn)
            UIManager:scheduleIn(20, function() self.modal = true end) -- a tradução pode demorar
        end
    end
    local RUI, FM = package.loaded["apps/reader/readerui"], package.loaded["apps/filemanager/filemanager"]
    local ui = (RUI and RUI.instance) or (FM and FM.instance)
    if ui and ui.dictionary and ui.dictionary.onLookupWord then
        list[#list + 1] = { text = T("Dicionário"), callback = above(function() ui.dictionary:onLookupWord(text) end) }
    end
    list[#list + 1] = {
        text = T("Traduzir"),
        callback = above(function() require("ui/translator"):showTranslation(text, true) end),
    }
    return Select.menu(self, list)
end

function Popup:onTapOutside(_, ges)
    local f = self.frame and self.frame.dimen
    local pos = ges and ges.pos
    if not f or not pos then self:close("toque fora") return true end
    if pos.x < f.x or pos.x >= f.x + f.w or pos.y < f.y or pos.y >= f.y + f.h then
        self:close("toque fora") -- fora do cartão
        return true
    end
    -- canto superior direito: ×
    if self.close_box and pos.x >= f.x + f.w - self.close_box.w and pos.y < f.y + self.close_box.h then
        self:close("×")
        return true
    end
    -- itens tocáveis da página (ex.: uma tarefa): têm tap_callback e dimen (da pintura)
    -- (7.0: também um nível abaixo, para um título agrupado com a 1ª linha)
    if self._more then return true end -- a lista do Mais… responde pelos próprios botões
    local page = self.pages and self.pages[self.page]
    -- 7.3: sem acerto exato, a área ampliada até 52 px de centro mais perto
    local m, near, near_d = Style.touchMin(), nil, nil
    local function hitIn(list, depth)
        for _, w in ipairs(list or {}) do
            if type(w) == "table" then
                local d = w.tap_callback and w.dimen
                if d and d.x and pos.x >= d.x and pos.x < d.x + d.w and pos.y >= d.y and pos.y < d.y + d.h then
                    return w
                end
                -- 7.5: ligações no texto só pelo toque exato (o resto vira a página)
                local nd = d and d.x and not w.exact_tap and Style.nearDistance(d, pos, m)
                if nd and (not near_d or nd < near_d) then near, near_d = w, nd end
                if depth < 1 and not w.tap_callback then
                    local inner = hitIn(w, depth + 1)
                    if inner then return inner end
                end
            end
        end
    end
    local hit = hitIn(page, 0) or near
    if hit then
        -- 7.3: a posição do toque vai junto (quem desenha sabe onde foi)
        hit.tap_callback(pos)
        return true
    end
    -- leitura: toque no texto vira a página (metade direita avança)
    local b = self.tap_pages and #self.pages > 1 and self.body and self.body.dimen
    if b and b.x and pos.x >= b.x and pos.x < b.x + b.w and pos.y >= b.y and pos.y < b.y + b.h then
        if pos.x >= b.x + b.w / 2 then self:goPage(self.page + 1) else self:goPage(self.page - 1) end
        return true
    end
    return true
end

function Popup:onSwipePage(_, ges)
    if self._more then return true end
    if #self.pages <= 1 or not ges then return false end
    if ges.direction == "west" then self:goPage(self.page + 1) return true end
    if ges.direction == "east" then self:goPage(self.page - 1) return true end
    return false
end

--- Divide uma lista de widgets em páginas que caibam em `max_h`.
--- `items` pode conter { widget, keep_with_next = true } para cabeçalhos.
function Popup.paginate(items, max_h, width, paging_reserved)
    local pages, cur, used = {}, VerticalGroup:new{ align = "left" }, 0
    local function flush()
        if #cur > 0 then table.insert(pages, cur) end
        cur, used = VerticalGroup:new{ align = "left" }, 0
    end
    local i = 1
    while i <= #items do
        local it = items[i]
        local w = it.widget or it
        local h = w:getSize().h
        local extra = 0
        if it.keep_with_next and items[i + 1] then
            local nx = items[i + 1]
            extra = (nx.widget or nx):getSize().h
        end
        if used > 0 and used + h + extra > max_h then flush() end
        -- 7.18: um respiro não abre página (ela começaria mais baixa que as outras)
        if #pages == 0 or used > 0 or getmetatable(w) ~= VerticalSpan then
            table.insert(cur, w)
            used = used + h
        end
        i = i + 1
    end
    flush()
    if #pages == 0 then table.insert(pages, VerticalGroup:new{ align = "left" }) end
    -- com mais de uma página o rodapé ganha a linha "‹ 1 / 2 ›": refaz com essa altura a menos
    if #pages > 1 and not paging_reserved then
        return Popup.paginate(items, max_h - Popup.footerHeight(2) + Popup.footerHeight(1), width, true)
    end
    return pages
end

--- 7.26: a página onde está a linha de `entry` (o "mais N ›" do painel abre a
--- janela no primeiro item que ele não mostrou). As linhas levam `entry`.
function Popup.pageOf(pages, entry)
    if type(entry) ~= "table" then return nil end
    for n, page in ipairs(pages) do
        for _, row in ipairs(page) do
            local e = row.entry
            if e and (e == entry or (e.order == entry.order and e.start == entry.start
                    and e.title == entry.title and e.summary == entry.summary)) then
                return n
            end
        end
    end
end

Safe.methods(
    Popup,
    { "onTapOutside", "onSwipePage", "onHoldStartText", "onHoldPanText", "onHoldReleaseText" },
    "janela: "
)

return Popup
