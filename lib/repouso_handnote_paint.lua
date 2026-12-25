--[[--
7.9.2: o desenho do caderno (separado de repouso_handnote_ui.lua): a folha de
opções aberta, as células, a barra, a página e a navegação embaixo.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local TextWidget = require("ui/widget/textwidget")
local HN = require("repouso_handnote")
local Tools = require("repouso_handnote_tools")
local Size = require("ui/size")
local Style = require("repouso_style")
local Screen = Device.screen

return function(NoteScreen, T)

-- ---------------------------------------------------------------- pintura
local function centered(bb, s, face, color, x, y, w, h)
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = w }
    local sz = tw:getSize()
    tw:paintTo(bb, x + math.floor((w - sz.w) / 2), y + math.floor((h - sz.h) / 2))
    tw:free()
end

NoteScreen.centered = centered

--- Embaixo do número da página: a data ou, nas folhas de uma nota, o nome dela.
function NoteScreen:pageName()
    if not self.note then return HN.idDate(self.id) end
    local VN = require("repouso_vaultnotes")
    return VN.shown(VN.title(self.note.rel))
end

--- A imagem da tela (7.20: em paisagem, o relógio de mesa a guarda girada).
function NoteScreen:newFrame(W, H) return Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8) end

--- Monta a imagem da tela inteira de novo (barra, folha, traços, páginas, folha de ajustes).
function NoteScreen:rebuild()
    local W, H = self.dimen.w, self.dimen.h
    if not self.frame then self.frame = self:newFrame(W, H) end
    local bb, c, m = self.frame, self.c, self.m
    bb:paintRect(0, 0, W, H, c.bg)
    self:paintCanvas()
    self:paintText()
    self:dropStrip()
    if not self.panel then self:paintStrip() end
    local bw, r, rule = Size.border.button or 2, Size.radius.window, Style.px(Style.RULE)
    local L, line = self.L, c.line or c.muted
    for _, b in ipairs(self.buttons) do
        if b.tool then
            -- aberta (a folha dela na tela): cheia; escolhida: negrito e o traço das abas
            local on = self:toolActive(b)
            local open = on and self.panel
            local fg = open and c.bg or c.text
            if open then bb:paintRoundedRect(b.x + 2, b.y + 2, b.w - 4, b.h - 4, c.text, r) end
            local lh = math.floor(self.f_tool.size * 1.5)
            local s = math.min(b.w * 0.42, b.h - lh - Screen:scaleBySize(14))
            Tools.icon(bb, b.tool, b.x + b.w / 2, b.y + (b.h - lh) / 2, s, fg, open)
            centered(
                bb,
                self:buttonLabel(b),
                on and self.f_tool_on or self.f_tool,
                fg,
                b.x,
                b.y + b.h - lh - 3,
                b.w,
                lh
            )
            if on and not open then
                local half = math.floor(m / 2)
                if L.side == "top" then
                    bb:paintRect(
                        b.x + math.floor(b.w / 4),
                        b.y + b.h + half - rule,
                        math.floor(b.w / 2),
                        rule,
                        c.text
                    )
                elseif L.side == "bottom" then
                    bb:paintRect(b.x + math.floor(b.w / 4), b.y - half, math.floor(b.w / 2), rule, c.text)
                elseif L.side == "left" then
                    bb:paintRect(
                        b.x + b.w + half - rule,
                        b.y + math.floor(b.h / 4),
                        rule,
                        math.floor(b.h / 2),
                        c.text
                    )
                else
                    bb:paintRect(b.x - half, b.y + math.floor(b.h / 4), rule, math.floor(b.h / 2), c.text)
                end
            end
        elseif b.action.info then
            local tool = self.folded
                    and self.tool ~= "pen"
                    and (" · " .. T(self.tool == "eraser" and "Borracha" or "Formas"))
                or ""
            centered(bb, self:buttonLabel(b), self.f_status, c.text, b.x, b.y, b.w, math.floor(b.h * 0.6))
            local nl, _, at = HN.Layers.count(self.page), HN.Layers.at(self.page)
            if nl > 1 then tool = " · " .. string.format(T("Camada %d"), at) end
            centered(
                bb,
                self:pageName() .. tool,
                self.f_label,
                c.subtle or c.muted,
                b.x,
                b.y + math.floor(b.h * 0.5),
                b.w,
                math.floor(b.h * 0.5)
            )
        elseif not ((b.action.prev or b.action.next) and self:isLoose()) then -- 7.26.1: num desenho solto, sem setas
            local off = self:pageEnd(b.action) -- na primeira e na última, apagado como nas janelas
            bb:paintBorder(b.x, b.y, b.w, b.h, bw, off and line or c.text, r)
            if b.action.zoom_bar then
                if self.strip_on and self.z == 1 then
                    bb:paintRoundedRect(b.x + 4, b.y + 4, b.w - 8, b.h - 8, c.text, r)
                end
                if self.z > 1 then
                    centered(bb, self:zoomLabel(), self.f_cell_on, c.text, b.x + 2, b.y, b.w - 4, b.h)
                else
                    Tools.icon(
                        bb,
                        "zoom",
                        b.x + b.w / 2,
                        b.y + b.h / 2,
                        b.h * 0.5,
                        self.strip_on and c.bg or c.text,
                        self.strip_on
                    )
                end
            elseif b.action.unfold then
                -- 7.21: a ferramenta em uso (os três traços são os do menu do relógio)
                Tools.icon(bb, self.tool, b.x + b.w / 2, b.y + b.h / 2, b.h * 0.5, c.text)
            else
                centered(bb, b.label, self.f_btn, off and line or c.text, b.x, b.y, b.w, b.h)
            end
        end
    end
    -- filetes finos e cinza entre as barras e a folha, como em cima das abas
    local thin, half = Size.line.thin, math.floor(m / 2)
    if L.bar then
        if L.side == "top" then bb:paintRect(m, L.bar.y + L.bar.h + half, W - 2 * m, thin, line)
        elseif L.side == "bottom" then bb:paintRect(m, L.bar.y - half - thin, W - 2 * m, thin, line)
        elseif L.side == "left" then bb:paintRect(L.bar.x + L.bar.w + half, L.bar.y, thin, L.bar.h, line)
        else bb:paintRect(L.bar.x - half - thin, L.bar.y, thin, L.bar.h, line) end
    end
    if self.paintHead then self:paintHead() end
    bb:paintRect(m, L.nav_line, W - 2 * m, thin, line)
    self:paintPanel()
end

function NoteScreen:paperGap()
    return math.floor(Style.px(32) * (Tools.GAPS[self.gap] or 1))
end

-- 7.10: um recorte da folha: cada retângulo é cortado nas bordas antes de ir
-- para a imagem. Não usa o viewport do KOReader: nele, um preenchimento da
-- largura toda do recorte (o papel, uma linha) apaga a linha inteira da imagem
-- de fora e, embaixo, passa do fim da memória dela.
local Clip = {}
Clip.__index = Clip
function Clip:paintRect(x, y, w, h, color)
    local x1, y1 = math.min(x + w, self.x1), math.min(y + h, self.y1)
    x, y = math.max(x, self.x0), math.max(y, self.y0)
    if x1 > x and y1 > y then self.bb:paintRect(self.ox + x, self.oy + y, x1 - x, y1 - y, color) end
end

--- Onde desenhar o que é da folha, em posições dela (0,0 é o canto da folha):
--- o que passa da borda, com zoom, não cai na barra. `x0..y1`: só um pedaço.
function NoteScreen:canvasTarget(x0, y0, x1, y1)
    local cv = self.canvas
    if not x0 and self.sub and self.sub.bb == self.frame and self.sub.cv == cv then return self.sub end
    local t = setmetatable({
        bb = self.frame,
        cv = cv,
        ox = cv.x,
        oy = cv.y,
        x0 = math.max(0, x0 or 0),
        y0 = math.max(0, y0 or 0),
        x1 = math.min(cv.w, x1 or cv.w),
        y1 = math.min(cv.h, y1 or cv.h),
    }, Clip)
    if not x0 then self.sub = t end
    return t
end

--- A folha e os traços (sem mexer no resto). 7.10: com o zoom e as camadas;
--- `x, y, w, h`: só aquele pedaço da folha à vista.
function NoteScreen:paintCanvas(x, y, w, h)
    local cv, z = self.canvas, self.z
    local t = x and self:canvasTarget(math.floor(x), math.floor(y), math.ceil(x + w), math.ceil(y + h))
        or self:canvasTarget()
    if t.x1 <= t.x0 or t.y1 <= t.y0 then return end
    t:paintRect(0, 0, cv.w, cv.h, self.c.bg)
    local ox, oy = -self.vx, -self.vy
    local clip = (x or z > 1) and { t.x0, t.y0, t.x1, t.y1 } or nil
    HN.drawPaper(
        t,
        ox,
        oy,
        math.floor(cv.w * z),
        math.floor(cv.h * z),
        self.paper,
        self:paperGap() * z,
        self.paper_color
    )
    HN.drawPage(t, ox, oy, self.page, self.ink, z, self.tone, clip)
end

function NoteScreen:paintPanel()
    local pn, bb, c = self.panel, self.frame, self.c
    if not pn then return end
    local bw, r = Size.border.window, Size.radius.window
    bb:paintRoundedRect(pn.x, pn.y, pn.w, pn.h, c.bg, r)
    bb:paintBorder(pn.x, pn.y, pn.w, pn.h, bw, c.text, r)
    for k, it in ipairs(pn.items) do
        if it.y + it.h > pn.y + pn.h then break end
        if it.cells then
            if it.head then -- a faixa do Repouso: o traço e o rótulo espaçado
                if it.y > pn.items[1].y then -- o primeiro de cada coluna fica sem traço
                    bb:paintRect(it.x, it.y, it.w, math.max(1, Size.line.medium or 2), c.text)
                end
                local ok, hw = pcall(self.trackedText, it.head, self.f_head, c.muted, it.w)
                if ok and hw then hw:paintTo(bb, it.x, it.y + Screen:scaleBySize(5)); hw:free() end
            end
            self:paintCells(it)
        else
            -- 7.9.2: as marcas dos Ajustes: ●/○ escolher um, ☑/☐ ligar, ▸ a página aberta
            local mark = it.radio and (it.on and "●  " or "○  ")
                or it.check and (it.on and "☑  " or "☐  ")
                or it.pick and (it.on and "▸ " or "   ")
                or ""
            local twd = TextWidget:new{
                text = mark .. it.label,
                face = it.on and self.f_item_on or self.f_item,
                fgcolor = c.text,
                max_width = it.w - (it.sample and math.floor(it.w * 0.3) or 0),
            }
            twd:paintTo(bb, it.x, it.y + math.floor((it.h - twd:getSize().h) / 2))
            twd:free()
            if it.sample then -- a caneta de verdade (espessura e cinza)
                local x1, y = it.x + it.w - it.sample / 2, it.y + math.floor(it.h / 2)
                local col = (it.gray and it.gray > 0) and self.tone(it.gray) or c.text
                HN.drawSegment(bb, 0, 0, x1 - math.floor(it.w * 0.26), y, x1, y, math.min(it.sample, it.h - 8), col)
            end
        end
    end
end

--- 7.9.2: as células de uma escolha, como Locais | Obsidian na página Notas
--- (cantos arredondados; a escolhida cheia, em negrito).
function NoteScreen:paintCells(it)
    local bb, c, r = self.frame, self.c, Size.radius.window
    local reg, bold = self.f_label, self.f_cell_on
    for _, cell in ipairs(it.cells) do -- um nome não cabe: a linha inteira com a letra menor
        if cell.label and reg ~= self.f_label_small then
            local probe = TextWidget:new{ text = cell.label, face = cell.on and bold or reg }
            if probe:getSize().w > cell.w - 8 then reg, bold = self.f_label_small, self.f_cell_on_small end
            probe:free()
        end
    end
    for _, cell in ipairs(it.cells) do
        local fg = cell.on and c.bg or c.text
        if cell.on then bb:paintRoundedRect(cell.x, cell.y, cell.w, cell.h, c.text, r)
        else bb:paintBorder(cell.x, cell.y, cell.w, cell.h, Size.border.thin, c.text, r) end
        if cell.dot then
            local cx, cy = cell.x + math.floor(cell.w / 2), cell.y + math.floor(cell.h / 2)
            HN.drawSegment(bb, 0, 0, cx, cy, cx, cy, math.min(cell.dot, cell.h - 6), fg)
        else
            self.centered(bb, cell.label, cell.on and bold or reg, fg, cell.x + 4, cell.y, cell.w - 8, cell.h)
        end
    end
end

end
