--[[--
7.23: Mais › Jogos › Escolher os jogos: o catálogo (repouso_gamecat.lua), no
desenho da tela dos jogos. A lista, um jogo com o desenho grande e, se o
repositório tem uma, a imagem do jogo. Uma peça só, pintada direto na tela; a
rede só entra com um toque em Instalar ou em Ver a tela do jogo.
7.24: depois dos nossos, testados, vêm os jogos do catálogo do Storefront
(repouso_gamestore.lua), que é quem os instala. 7.26: ordem, tipo e busca, num
botão só.
]]
require("repouso_compat")
local Cat = require("repouso_gamecat")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Safe = require("repouso_safe")
local Size = require("ui/size")
local Store = require("repouso_gamestore")
local Style = require("repouso_style")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local View = require("repouso_view")
local T = require("repouso_i18n").T
local Screen = Device.screen

local CatUI = {}

local ROW, BTN, GAP = 64, 54, 8
CatUI.SEARCH_MIN = 60 -- com menos jogos que isto (umas seis páginas), sem busca

local CatScreen = InputContainer:extend{
    name = "repouso_gamecat",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
    page = 1,
    game = nil, -- o jogo aberto; nil: a lista
    shot = nil, -- a imagem do jogo na tela (caminho)
    list = nil, -- os nossos e os do Storefront; só enquanto a tela está aberta
    store = nil, -- o Storefront ligado
    order = "stars", -- um de Store.ORDERS. A ordem e o tipo ficam guardados (games_view)
    kind = nil, -- só os jogos deste tipo (Store.KINDS); nil: todos
    query = nil, -- só os que têm isto no nome ou na descrição; não fica guardado
    choosing = nil, -- a página de ordem e tipo está na tela
}
CatUI.CatScreen = CatScreen

function CatScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapCat = { GestureRange:new{ ges = "tap", range = self.dimen } },
            SwipeCat = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    if Device:hasKeys() then self.key_events = { Back = { { Device.input.group.Back } } } end
    self.c = View.palette(self.plugin and self.plugin.isDarkRender and self.plugin:isDarkRender() or false)
    local reg, bold = View.resolveFonts()
    self.m, self.gap, self.btn_h = Style.px(16), Style.px(GAP), Style.px(BTN)
    self.f_label = Font:getFace(reg, Style.fsize(0.024, 9))
    self.f_title = Font:getFace(bold, Style.fsize(0.040, 13))
    self.f_name = Font:getFace(bold, Style.fsize(0.031, 10))
    self.f_desc = Font:getFace(reg, Style.fsize(0.026, 9))
    self.f_text = Font:getFace(reg, Style.fsize(0.032, 10))
    self.f_btn = Font:getFace(bold, Style.fsize(0.031, 10))
    self:load()
    self:layout()
end

--- Os nossos jogos e, com o Storefront ligado, os do catálogo dele.
function CatScreen:load()
    local list, ours = {}, {}
    for i, e in ipairs(Cat.LIST) do list[i] = e; ours[e.repo:lower()] = true end
    local ok, mod = pcall(Store.find, self.plugin)
    self.store = ok and mod or nil
    local okl, more, dates = pcall(Store.list, self.store or {}, ours)
    if not (self.store and okl) then more = nil end
    for _, e in ipairs(more or {}) do list[#list + 1] = e end
    self.all, self.counts = list, {}
    for _, e in ipairs(more and more[1] and list or {}) do -- só os nossos: uma página, sem tipos
        local k = Store.kind(e)
        self.counts[k] = (self.counts[k] or 0) + 1
    end
    self.list, self.lost = list, self.store and not (more and more[1]) or false
    self.note = not self.store and T("Com o plugin Storefront instalado, aparecem mais jogos aqui.")
        or self.lost and T("Não deu para ler o catálogo do Storefront.") or nil
    self.first = {} -- pasta → o primeiro da lista que a usa
    for _, e in ipairs(list) do
        local k = e.folder:lower()
        self.first[k] = self.first[k] or e
    end
    self.dates = okl and dates or {} -- as dos nossos
    if not next(self.counts) then return end
    local v = self.plugin and self.plugin.getSetting and self.plugin:getSetting("games_view")
    v = type(v) == "table" and v or {}
    for _, o in ipairs(Store.ORDERS) do if v.order == o then self.order = o end end
    for _, k in ipairs(Store.KINDS) do if v.kind == k then self.kind = k end end
    self:filter()
end

--- "in": instalado; "other": a pasta dele é de outro jogo; nil: não instalado.
--- Sem anotação do Storefront, a pasta é do primeiro da lista com esse nome.
function CatScreen:state(e)
    local dirs, repos = self.dirs or {}, self.repos or {}
    local repo, folder = e.repo:lower(), e.folder:lower()
    if repos[repo] and Cat.installed(repos[repo]) then return "in" end
    if not Cat.installed(e.folder) then return nil end
    if dirs[folder] then return dirs[folder] == repo and "in" or "other" end
    return self.first[folder] == e and "in" or "other"
end

--- O jogo que acabou de entrar aparece em Mais › Jogos mesmo que o nome dele
--- não diga que é um jogo; a escolha já feita em "Mostrar na lista" fica.
function CatScreen:keep(e)
    local folder = self.repos[e.repo:lower()] or e.folder
    if require("repouso_games").isGame(folder) then return end
    local p = self.plugin:getSetting("games_picked")
    p = type(p) == "table" and p or {}
    if p[folder] == nil then p[folder] = true; self.plugin:setSetting("games_picked", p) end
end

local KIND = { board = "Tabuleiro", number = "Números", word = "Palavras", card = "Cartas", other = "Outros" }
local ORDER = { stars = "Mais estrelas", date = "Atualizados há pouco", name = "Nome, de A a Z" }
local SHORT = { stars = "Estrelas", date = "Recentes", name = "A–Z" } -- no botão

local function name(e) return e.store and e.name or T(e.name) end
local function describe(e) return e.store and e.desc or T(e.desc) end

--- Quando o repositório do jogo mudou ("2026-03-09"), ou nil.
function CatScreen:date(e)
    if e.store then return e.pushed end
    return self.dates[e.repo:lower()]
end

function CatScreen:filter()
    self.list = Store.view(self.all, self, name, describe, function(e) return self:date(e) end)
end

--- Muda a ordem, o tipo ou a busca e mostra a lista, da primeira página.
function CatScreen:show(order, kind, query)
    self.order, self.kind, self.query = order, kind, query
    self.choosing, self.page = nil, 1
    self:filter()
    local v = self.plugin:getSetting("games_view")
    v = type(v) == "table" and v or {}
    if (v.order or "stars") ~= order or v.kind ~= kind then
        self.plugin:setSetting("games_view", (order ~= "stars" or kind) and { order = order, kind = kind } or nil)
    end
    self:refresh()
end

local function dmy(d) return d:sub(9, 10) .. "/" .. d:sub(6, 7) .. "/" .. d:sub(1, 4) end

-- a segunda linha de um jogo na lista; na ordem das datas, começa pela data
function CatScreen:under(e)
    local out, d = {}, self:date(e)
    if self.order == "date" then out[1] = d and string.format(T("mudou em %s"), dmy(d)) or T("sem data") end
    if e.store then out[#out + 1] = e.author end
    if e.desc ~= "" then out[#out + 1] = describe(e) end
    return table.concat(out, " · ")
end

-- ---------------------------------------------------------------- medidas
local function height(face) -- de uma linha nesta letra
    local tw = TextWidget:new{ text = "Ág", face = face }
    local h = tw:getSize().h
    tw:free()
    return h
end

--- Os botões de baixo: `rows` = { { { texto, ação, ligado }, … }, … }. Um sem ação só diz algo.
function CatScreen:setButtons(rows)
    self.buttons = {}
    local W, m, gap, h = self.dimen.w, self.m, self.gap, self.btn_h
    local y = self.dimen.h - m - #rows * h - (#rows - 1) * gap
    self.bottom = y - m -- até onde o conteúdo pode ir
    for _, row in ipairs(rows) do
        local step = (W - 2 * m + gap) / #row
        for i, b in ipairs(row) do
            local left = math.floor((i - 1) * step + 0.5) -- o último chega à margem
            self.buttons[#self.buttons + 1] = { x = m + left, y = y, w = math.floor(i * step + 0.5) - gap - left, h = h,
                label = b[1], action = b[2], off = b[3] == false }
        end
        y = y + h + gap
    end
end

function CatScreen:layout()
    self.top = self.m + height(self.f_label) + height(self.f_title) + Style.px(8) -- a régua
    self.rows = {}
    self.dirs, self.repos = Store.records()
    self.now = self.game and self:state(self.game)
    if self.shot then return self:setButtons({ { { T("‹ Voltar"), "back" } } }) end
    local e = self.game
    if e then
        local rows = { { { T("‹ Voltar"), "back" } } }
        if not self.now then
            if e.store then table.insert(rows, 1, { { T("Instalar pelo Storefront"), "store" } })
            else rows[1][2] = { T("Instalar"), "install" } end
        elseif self.now == "in" and Cat.fresh[e.folder] then
            rows[1][2] = { T("Reiniciar agora"), "restart" }
        end
        if e.shot then table.insert(rows, 1, { { T("Ver a tela do jogo"), "shot" } }) end
        return self:setButtons(rows)
    end
    local list, close = self.list, { T("‹ Voltar"), "back" } -- 7.24: à lista Mais › Jogos
    if self.choosing then return self:layoutKinds(close) end
    local function buttons(row)
        self:setButtons(self.lost and { { { T("Abrir o Storefront"), "open" } }, row }
            or not list[1] and { { { T("Mostrar todos"), "all" } }, row } or { row })
        self.note_y = self.bottom
        if self.note then self.note_y = self.bottom - height(self.f_desc); self.bottom = self.note_y end
        if not next(self.counts) then return end
        -- no alto, à direita do título: não tira linha dos jogos
        local label = T(SHORT[self.order]) .. " · " .. (self.query and "“" .. Store.clean(self.query, 12) .. "”"
            or T(self.kind and KIND[self.kind] or "Todos"):lower()) .. " ›"
        local tw = TextWidget:new{ text = label, face = self.f_btn }
        local w = math.min(tw:getSize().w + 4 * self.gap, math.floor(self.dimen.w / 2))
        tw:free()
        self.top = math.max(self.top, self.btn_h + 2 * self.gap)
        self.buttons[#self.buttons + 1] = { x = self.dimen.w - self.m - w, y = self.top - self.btn_h - self.gap, w = w, h = self.btn_h,
            label = label, action = "kinds" }
    end
    buttons({ close })
    local y0 = self.top + Style.px(6)
    local min_h = math.max(Style.px(ROW), height(self.f_name) + height(self.f_desc) + Style.px(8))
    local per = math.max(1, math.floor((self.bottom - y0) / min_h))
    self.pages = math.max(1, math.ceil(#list / per))
    self.page = math.max(1, math.min(self.page, self.pages))
    if self.pages > 1 then -- como nas janelas: o número da página entre as setas
        buttons({ close, { "‹", "prev", self.page > 1 }, { self.page .. " / " .. self.pages }, { "›", "next", self.page < self.pages } })
    end
    local h = math.min(math.floor((self.bottom - y0) / math.max(1, math.min(per, #list))), Style.px(84))
    for i = 1, math.min(per, #list - (self.page - 1) * per) do
        self.rows[i] = { x = 0, y = y0 + (i - 1) * h, w = self.dimen.w, h = h, game = list[(self.page - 1) * per + i] }
    end
end

--- A página do botão do alto: a ordem e os tipos, com quantos jogos há em cada um
--- (os vazios não aparecem). Deitado, lado a lado.
function CatScreen:layoutKinds(close)
    self:setButtons({ #self.all >= CatUI.SEARCH_MIN and { close, { T("Buscar") .. " ›", "search" } } or { close } })
    self.pages = 1
    local orders, kinds = { head = "Ordem" }, { head = "Tipo", { n = #self.all, text = "Todos", draw = "outros", on = not (self.kind or self.query) } }
    for i, o in ipairs(Store.ORDERS) do orders[i] = { order = o, text = ORDER[o], on = o == self.order } end
    for _, k in ipairs(Store.KINDS) do
        if self.counts[k] then
            kinds[#kinds + 1] = { kind = k, n = self.counts[k], text = KIND[k], draw = Store.KIND_DRAW[k], on = k == self.kind and not self.query }
        end
    end
    local wide, W = self.dimen.w > self.dimen.h, self.dimen.w
    local head, y0 = height(self.f_label) + Style.px(8), self.top + Style.px(6)
    local free = self.bottom - y0
    local h = math.min(Style.px(84), wide and math.floor((free - head) / math.max(#orders, #kinds))
        or math.floor((free - 2 * head) / (#orders + #kinds)))
    self.heads = {}
    local x, y, w = 0, y0, wide and math.floor(W / 2) or W
    for _, group in ipairs({ orders, kinds }) do
        self.heads[#self.heads + 1] = { x = x + self.m, y = y + Style.px(4), text = group.head }
        y = y + head
        for i, k in ipairs(group) do
            self.rows[#self.rows + 1] = { x = x, y = y, w = w, h = h, pick = k, last = i == #group }
            y = y + h
        end
        if wide then x, y = w, y0 end
    end
end

-- ---------------------------------------------------------------- pintura
local function put(bb, s, face, color, x, y, w, how) -- how: "center" ou "right" em `w`
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = w }
    local sz = tw:getSize()
    if how then x = x + math.floor((w - sz.w) / (how == "center" and 2 or 1)) end
    tw:paintTo(bb, x, y)
    tw:free()
    return sz
end

local function drawing(bb, e, x, y, size)
    local on = View.icons_enabled -- o desenho aparece mesmo com os ícones do painel desligados
    View.icons_enabled = true
    local ic = View.icon("jogo_" .. (e.draw or e.folder), size)
    View.icons_enabled = on
    if ic then ic:paintTo(bb, x, y); ic:free() end
end

function CatScreen:getSize() return self.dimen end

function CatScreen:paintTo(bb, x, y)
    local c, m, W = self.c, self.m, self.dimen.w
    if self.game and not self.now then -- o Storefront acabou de instalar este?
        self.dirs, self.repos = Store.records()
        if self:state(self.game) == "in" then
            Cat.fresh[self.game.folder] = true
            self:keep(self.game)
            self:layout()
            UIManager:nextTick(function() if not self.closed then self:refresh() end end)
        end
    end
    bb:paintRect(x, y, W, self.dimen.h, c.bg)
    local e, w = self.game, W - 2 * m
    if self.shot then
        self:paintShot(bb, x, y)
    else
        local kinds = self.buttons[#self.buttons].action == "kinds" and self.buttons[#self.buttons]
        local lab = View.trackedText(T("JOGOS"), self.f_label, c.secondary, w)
        lab:paintTo(bb, x + m, y + m)
        lab:free()
        local ty = y + m + height(self.f_label)
        put(bb, e and name(e) or T(self.choosing and "Ordem e tipo" or "Escolher os jogos"), self.f_title, c.text, x + m, ty,
            kinds and kinds.x - m - self.gap or w)
        bb:paintRect(x + m, y + self.top, w, Size.line.medium, c.text)
        if e then self:paintGame(bb, x, y, e)
        elseif self.choosing then self:paintKinds(bb, x, y)
        else self:paintList(bb, x, y) end
    end
    for _, b in ipairs(self.buttons) do
        local r = Size.radius.window
        local on = b.action == "install" or b.action == "store" or b.action == "restart"
        if on then bb:paintRoundedRect(x + b.x, y + b.y, b.w, b.h, c.text, r) end
        if b.action then bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.button, b.off and c.line or c.text, r) end
        put(bb, b.label, self.f_btn, on and c.bg or b.off and c.line or c.text, x + b.x + self.gap,
            y + b.y + math.floor((b.h - height(self.f_btn)) / 2), b.w - 2 * self.gap, "center")
    end
end

function CatScreen:paintKinds(bb, x, y)
    local c, m = self.c, self.m
    for _, t in ipairs(self.heads) do
        local lab = View.trackedText(T(t.text), self.f_label, c.secondary, self.dimen.w)
        lab:paintTo(bb, x + t.x, y + t.y)
        lab:free()
    end
    for _, r in ipairs(self.rows) do
        local k, rx, ry, tx = r.pick, x + r.x, y + r.y, m
        if k.draw then
            local side = math.min(r.h, Style.px(64)) - Style.px(10)
            drawing(bb, k, rx + m, ry + math.floor((r.h - side) / 2), side)
            tx = m + side + Style.px(14)
        end
        local w, ty = r.w - tx - m, ry + math.floor((r.h - height(self.f_name)) / 2)
        local used = k.n and put(bb, tostring(k.n), self.f_name, c.secondary, rx + tx, ty, w, "right").w + self.gap or 0
        put(bb, (k.on and "● " or "") .. T(k.text), self.f_name, c.text, rx + tx, ty, w - used)
        if not r.last then bb:paintRect(rx + tx, ry + r.h - 1, w, 1, c.line) end
    end
end

function CatScreen:paintList(bb, x, y)
    local c, m = self.c, self.m
    local hn, hd = height(self.f_name), height(self.f_desc)
    for i, r in ipairs(self.rows) do
        local e, ry = r.game, y + r.y
        local side = r.h - Style.px(10)
        drawing(bb, e, x + m, ry + Style.px(5), side)
        local tx = m + side + Style.px(14)
        local w, used = r.w - tx - m, 0
        local mark = self:state(e) == "in" and T("instalado") or not e.store and T("testado")
        if mark then
            used = put(bb, mark, self.f_label, c.secondary, x + tx,
                ry + math.floor((r.h - hn - hd) / 2 + (hn - height(self.f_label)) * 0.8), w, "right").w + self.gap
        end
        local ty = ry + math.floor((r.h - hn - hd) / 2)
        put(bb, name(e), self.f_name, c.text, x + tx, ty, w - used)
        put(bb, self:under(e), self.f_desc, c.muted, x + tx, ty + hn, w)
        if i < #self.rows then bb:paintRect(x + tx, ry + r.h - 1, w, 1, c.line) end
    end
    if not self.list[1] then
        local text = self.query and string.format(T("Nenhum jogo com “%s”."), Store.clean(self.query, 30)) or T("Nenhum jogo deste tipo agora.")
        put(bb, text, self.f_text, c.text, x + m, y + math.floor((self.top + self.bottom) / 2) - height(self.f_text), self.dimen.w - 2 * m, "center")
    end
    if self.note then put(bb, self.note, self.f_desc, c.secondary, x + m, y + self.note_y, self.dimen.w - 2 * m, "center") end
end

--- Autor · licença · tamanho; dos do Storefront, autor · estrelas · mudança.
function CatUI.about(e)
    if e.store then
        local out = { e.author }
        if e.stars > 0 then out[2] = e.stars == 1 and T("1 estrela") or string.format(T("%d estrelas"), e.stars) end
        if e.pushed then out[#out + 1] = string.format(T("mudou em %s"), dmy(e.pushed)) end
        return table.concat(out, " · ")
    end
    local size = e.kb < 1000 and e.kb .. " KB" or math.floor(e.kb / 1024 + 0.5) .. " MB"
    return e.author .. " · " .. e.licence .. " · " .. size
end

function CatScreen:paintGame(bb, x, y, e)
    local c, m, W = self.c, self.m, self.dimen.w
    local lines = { { CatUI.about(e), self.f_desc, c.secondary }, { "github.com/" .. e.repo, self.f_desc, c.secondary },
        { e.store and T("O Repouso não testou este jogo.") or T("Testado com o Repouso."), self.f_desc, e.store and c.text or c.secondary } }
    if e.desc ~= "" then table.insert(lines, 1, { e.store and e.desc or T(e.desc), self.f_text, c.text }) end
    if self.now == "other" then
        lines[#lines + 1] = { string.format(T("Já há outro jogo na pasta %s: para instalar este, apague o outro antes."), e.folder), self.f_desc, c.text }
    elseif self.now then
        local fresh = Cat.fresh[e.folder]
        lines[#lines + 1] = { fresh and T("Instalado: reinicie o KOReader") or T("Instalado"), self.f_name, c.text }
        if not fresh then lines[#lines + 1] = { T("Abra em Mais › Jogos. Para ligar ou desligar: Gerenciamento de plugin, no KOReader."), self.f_desc, c.muted } end
    end
    local y0, free = self.top + m, self.bottom - self.top - m
    local wide = W > self.dimen.h
    local w = wide and math.floor((W - 3 * m) / 2) or W - 2 * m
    -- o texto, medido antes: o desenho fica com o que sobra
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local boxes, th = {}, 0
    for i, l in ipairs(lines) do
        boxes[i] = TextBoxWidget:new{ text = l[1], face = l[2], fgcolor = l[3], bgcolor = c.bg, width = w,
            alignment = wide and "left" or "center" }
        th = th + boxes[i]:getSize().h + self.gap
    end
    local side = math.min(w, wide and free or free - th - m, Style.px(200))
    local tx, ty = m, y0 + side + m
    if wide then
        drawing(bb, e, x + m + math.floor((w - side) / 2), y + y0, side)
        tx, ty = 2 * m + w, y0
    else
        ty = ty + math.max(0, math.floor((free - side - m - th) / 3))
        drawing(bb, e, x + math.floor((W - side) / 2), y + ty - side - m, side)
    end
    for _, b in ipairs(boxes) do
        b:paintTo(bb, x + tx, y + ty)
        ty = ty + b:getSize().h + self.gap
        b:free()
    end
end

function CatScreen:paintShot(bb, x, y)
    local w, h = self.dimen.w - 2 * self.m, self.bottom - self.m
    if not self.shot_w then
        self.shot_w = require("ui/widget/imagewidget"):new{ file = self.shot, file_do_cache = false,
            width = w, height = h, scale_factor = 0 }
    end
    local sz = self.shot_w:getSize()
    self.shot_w:paintTo(bb, x + self.m + math.floor((w - sz.w) / 2), y + self.m + math.floor((h - sz.h) / 2))
end

function CatScreen:freeShot()
    if self.shot_w then self.shot_w:free() end
    self.shot, self.shot_w = nil, nil
end

-- ---------------------------------------------------------------- toques
function CatScreen:refresh(mode)
    self:layout()
    UIManager:setDirty(self, function() return mode or "ui", self.dimen end)
end

function CatScreen:onTapCat(_, ges)
    local p = ges and ges.pos
    if not p then return true end
    for _, b in ipairs(self.buttons) do
        if Style.inside(b, p) then Safe.call("catálogo de jogos", self.press, self, b.action); return true end
    end
    for _, r in ipairs(self.rows) do
        if Style.inside(r, p) then
            local k = r.pick
            if not k then self.game = r.game; self:refresh()
            elseif k.order then self:show(k.order, self.kind, self.query)
            else self:show(self.order, k.kind) end -- um tipo desfaz a busca
            return true
        end
    end
    return true
end

function CatScreen:onSwipeCat(_, ges)
    local d = ges and ges.direction
    if not self.game and (d == "west" or d == "east") then self:press(d == "west" and "next" or "prev") end
    return true
end

function CatScreen:press(action)
    if action == "back" then return self:onBack() end
    if action == "prev" or action == "next" then
        local page = self.page + (action == "next" and 1 or -1)
        if page >= 1 and page <= self.pages then self.page = page; self:refresh() end
    elseif action == "restart" then
        CatUI.restart()
    elseif action == "install" then
        self:install(self.game)
    elseif action == "shot" then
        self:openShot(self.game)
    elseif action == "store" then
        if not Store.install(self.store, self.game) then self:openStore(name(self.game)) end
    elseif action == "kinds" then
        self.choosing = true
        self:refresh()
    elseif action == "all" then
        self:show(self.order)
    elseif action == "search" then
        self:search()
    elseif action == "open" then
        self:openStore()
    end
end

--- Busca no nome e na descrição, em todos os tipos.
function CatScreen:search()
    local dialog
    local function go()
        local s = Store.clean(dialog:getInputText() or "", 40)
        UIManager:close(dialog)
        if not self.closed and s ~= "" then self:show(self.order, nil, s) end
    end
    dialog = require("ui/widget/inputdialog"):new{
        title = T("Buscar um jogo"),
        input = self.query or "",
        input_hint = T("Nome ou descrição"),
        buttons = require("repouso_popup").tall(Safe.buttons({ {
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Buscar"), is_enter_default = true, callback = go },
        } }, "Buscar um jogo")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Voltar: da imagem para o jogo, do jogo para o catálogo, de uma busca para todos, e daí para Mais › Jogos.
function CatScreen:onBack()
    if self.shot then self:freeShot(); self:refresh("full"); return true end
    if self.game then self.game = nil; self:refresh(); return true end
    if self.choosing then self.choosing = nil; self:refresh(); return true end
    if self.query then self:show(self.order, self.kind); return true end
    self:onClose()
    if self.plugin.openGames then self.plugin:openGames() end
    return true
end

function CatScreen:onClose()
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    return true
end

function CatScreen:onCloseWidget()
    self.closed, self.list, self.all, self.first, self.dates = true, {}, {}, {}, {}
    self:freeShot()
end

--- Com internet (o KOReader pede o Wi-Fi se preciso) e um aviso na tela, roda
--- `work`, que devolve o resultado, ou nil, o motivo e o detalhe. Depois, `done`.
function CatScreen:online(work, done)
    local InfoMessage = require("ui/widget/infomessage")
    local function run()
        if self.closed then return end
        local msg = InfoMessage:new{ text = T("Baixando…") }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local ok, res, why, detail = pcall(work)
        UIManager:close(msg)
        if not ok then why, detail, res = "net", res, nil end
        if res then return done(res) end
        pcall(function() require("repouso_log").add("aviso", "jogos: " .. tostring(why) .. ": " .. tostring(detail)) end)
        UIManager:show(InfoMessage:new{ text = T(Cat.ERR[why] or Cat.ERR.net) })
        self:refresh()
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    run = Safe.wrap("catálogo de jogos", run)
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(run) else run() end
end

function CatUI.restart()
    if UIManager.restartKOReader then return UIManager:restartKOReader() end
    if UIManager.askForRestart then UIManager:askForRestart() end
end

function CatScreen:install(e)
    self:online(function() return Cat.install(e) end, function()
        self:refresh()
        require("repouso_popup").confirm({
            text = string.format(T("%s: instalado. Aparece em Mais › Jogos depois de reiniciar o KOReader."), T(e.name)),
            ok_text = T("Reiniciar agora"),
            cancel_text = T("Depois"),
            ok_callback = CatUI.restart,
        })
    end)
end

--- Abre o Storefront por cima daqui; `what`: o jogo a procurar nele.
function CatScreen:openStore(what)
    local text = not Store.open(self.store) and T("Não deu para abrir o Storefront.")
        or what and string.format(T("Este Storefront não instala por aqui. Procure %s nele."), what)
    if text then UIManager:show(require("ui/widget/infomessage"):new{ text = text }) end
end

function CatScreen:shotDir()
    return require("repouso_calendarstore").cacheDir(self.plugin:icsDir())
end

function CatScreen:showShot(path)
    self.shot = path
    self:refresh("full")
end

function CatScreen:openShot(e)
    local dir = self:shotDir()
    local path = Cat.shotPath(e, dir)
    if require("libs/libkoreader-lfs").attributes(path, "mode") == "file" then return self:showShot(path) end
    self:online(function() return Cat.fetchShot(e, dir) end, function(p)
        if self.game == e then self:showShot(p) end
    end)
end

function CatUI.open(plugin)
    pcall(Cat.clean)
    local scr = CatScreen:new{ plugin = plugin }
    UIManager:show(scr, "full")
    return scr
end

return CatUI
