--[[--
7.24: Mais › Jogos, no desenho do Repouso: um jogo por linha, com o desenho, e
um toque abre. A página de "Mostrar na lista" é a mesma, com ☑/☐. Usa as letras,
os toques e os botões da tela do catálogo (repouso_gamecat_ui.lua); quem sabe
quais são os jogos é repouso_games.lua.
]]
local Safe = require("repouso_safe")
local Size = require("ui/size")
local Style = require("repouso_style")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local View = require("repouso_view")
local T = require("repouso_i18n").T

local ROW, MAX = 56, 84

local CatScreen = require("repouso_gamecat_ui").CatScreen
local List = CatScreen:extend{
    name = "repouso_gamelist",
    items = nil, -- { text, draw, item }, na ordem da tela
    rest = nil, -- os plugins de "Mostrar na lista": { text, on, toggle }
    last = nil, -- o primeiro é o último jogo aberto
    picking = nil, -- a página de "Mostrar na lista"
    model = nil, -- de onde vêm os três primeiros
}

local function measure(s, face)
    local tw = TextWidget:new{ text = s, face = face }
    local sz = tw:getSize()
    tw:free()
    return sz
end

local function put(bb, s, face, color, x, y, w, right)
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = w }
    tw:paintTo(bb, right and x + w - tw:getSize().w or x, y)
    local used = tw:getSize().w
    tw:free()
    return used
end

function List:load() self.items, self.rest, self.last = self.model() end

-- os botões de uma linha, cada um na medida do seu texto
function List:buttonRow(y, row)
    local free, w = self.dimen.w - 2 * self.m - (#row - 1) * self.gap, {}
    for i, b in ipairs(row) do w[i] = measure(b[1], self.f_btn).w; free = free - w[i] end
    local x = self.m
    for i, b in ipairs(row) do
        local bw = i == #row and self.dimen.w - self.m - x or w[i] + math.floor(free / #row)
        self.buttons[#self.buttons + 1] = { x = x, y = y, w = bw, h = self.btn_h, label = b[1], action = b[2], off = b[3] == false }
        x = x + bw + self.gap
    end
end

function List:layout()
    local list = self.picking and self.rest or self.items
    self.rows, self.buttons = {}, {}
    self.top = self.m + measure("Ág", self.f_title).h + Style.px(8)
    local y, y0 = self.dimen.h - self.m - self.btn_h, self.top + Style.px(6)
    local row = { { T("‹ Voltar"), "back" } }
    if not self.picking then
        row[2] = { T("Escolher os jogos") .. " ›", "catalog" }
        if self.rest[1] then row[3] = { T("Mostrar na lista") .. " ›", "pick" } end
    end
    self:buttonRow(y, row)
    self.bottom = y - Style.px(8)
    local min_h = math.max(Style.px(ROW), measure("Ág", self.f_name).h + Style.px(8))
    local function fits() return math.max(1, math.floor((self.bottom - y0) / min_h)) end
    local per = fits()
    self.pages = 1
    if #list > per then
        self.bottom = self.bottom - self.btn_h - self.gap
        per = fits()
        self.pages = math.ceil(#list / per)
        self.page = math.max(1, math.min(self.page, self.pages))
        self:buttonRow(y - self.btn_h - self.gap, { { "‹", "prev", self.page > 1 }, { self.page .. " / " .. self.pages }, { "›", "next", self.page < self.pages } })
    else
        self.page = 1
    end
    local h = math.min(math.floor((self.bottom - y0) / math.min(per, math.max(1, #list))), Style.px(MAX))
    for i = 1, math.min(per, #list - (self.page - 1) * per) do
        self.rows[i] = { x = 0, y = y0 + (i - 1) * h, w = self.dimen.w, h = h, n = (self.page - 1) * per + i }
    end
end

function List:paintTo(bb, x, y)
    local c, m, w = self.c, self.m, self.dimen.w - 2 * self.m
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, c.bg)
    put(bb, T(self.picking and "Mostrar na lista" or "Jogos"), self.f_title, c.text, x + m, y + m, w)
    bb:paintRect(x + m, y + self.top, w, Size.line.medium, c.text)
    local hn = measure("Ág", self.f_name).h
    for i, r in ipairs(self.rows) do
        local e, ry, side = (self.picking and self.rest or self.items)[r.n], y + r.y, r.h - Style.px(10)
        local ty = ry + math.floor((r.h - hn) / 2)
        local tx = m + side + Style.px(14)
        local tw, used = r.w - tx - m, 0
        if self.picking then
            tx = m + put(bb, e.on and "☑" or "☐", self.f_name, c.text, x + m, ty, side) + Style.px(14)
            tw = r.w - tx - m
        else
            local on = View.icons_enabled -- o desenho aparece mesmo com os ícones do painel desligados
            View.icons_enabled = true
            local ic = View.icon("jogo_" .. e.draw, side)
            View.icons_enabled = on
            if ic then ic:paintTo(bb, x + m, ry + Style.px(5)); ic:free() end
            if self.last and r.n == 1 then
                used = put(bb, T("último"), self.f_desc, c.secondary, x + tx, ty + math.floor((hn - measure("Ág", self.f_desc).h) * 0.8), tw, true) + self.gap
            end
        end
        put(bb, e.text, self.f_name, c.text, x + tx, ty, tw - used)
        if i < #self.rows then bb:paintRect(x + tx, ry + r.h - 1, tw, 1, c.line) end
    end
    for _, b in ipairs(self.buttons) do
        if b.action then bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.button, b.off and c.line or c.text, Size.radius.window) end
        local lw = math.min(measure(b.label, self.f_btn).w, b.w - self.gap)
        put(bb, b.label, self.f_btn, b.off and c.line or c.text, x + b.x + math.floor((b.w - lw) / 2),
            y + b.y + math.floor((b.h - hn) / 2), lw)
    end
end

function List:onTapCat(_, ges)
    local p = ges and ges.pos
    if not p then return true end
    for _, b in ipairs(self.buttons) do
        if Style.inside(b, p) then Safe.call("jogos", self.press, self, b.action); return true end
    end
    for _, r in ipairs(self.rows) do
        if Style.inside(r, p) then
            if self.picking then
                Safe.call("jogos", self.rest[r.n].toggle)
                self:refresh()
            else
                Safe.call("jogo", self.play, self, r.n)
            end
            return true
        end
    end
    return true
end

--- Abre o jogo por cima da lista: ao fechar, ela está embaixo, com ele em primeiro.
function List:play(n)
    local e = table.remove(self.items, n)
    table.insert(self.items, 1, e)
    self.last, self.page = true, 1
    self:refresh()
    e.open()
end

function List:press(action)
    if action == "catalog" then
        self:onClose()
        return require("repouso_gamecat_ui").open(self.plugin) -- o Voltar dele abre esta lista de novo
    elseif action == "pick" then
        self.picking, self.page = true, 1
        return self:refresh()
    end
    if action then return CatScreen.press(self, action) end
end

--- Voltar: de "Mostrar na lista" para os jogos, já com a escolha; daí, fecha.
function List:onBack()
    if not self.picking then return self:onClose() end
    self.picking, self.page = nil, 1
    self:load()
    self:refresh()
    return true
end

function List:onCloseWidget() self.closed, self.items, self.rest = true, {}, {} end

--- `model()`: os jogos, os plugins a escolher e se o primeiro é o último aberto.
function List.open(plugin, model)
    local scr = List:new{ plugin = plugin, model = model }
    UIManager:show(scr, "full")
    return scr
end

return List
