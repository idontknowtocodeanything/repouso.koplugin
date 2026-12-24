--[[--
7.23: Mais › Jogos › Escolher os jogos: o catálogo (repouso_gamecat.lua), no
desenho da tela dos jogos. A lista, um jogo com o desenho grande e, se o
repositório tem uma, a imagem do jogo. Uma peça só, pintada direto na tela; a
rede só entra com um toque em Instalar ou em Ver a tela do jogo.
]]
local Cat = require("repouso_gamecat")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Safe = require("repouso_safe")
local Size = require("ui/size")
local Style = require("repouso_style")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local View = require("repouso_view")
local T = require("repouso_i18n").T
local Screen = Device.screen

local CatUI = {}

local ROW, BTN, GAP = 64, 54, 8

local CatScreen = InputContainer:extend{
    name = "repouso_gamecat",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
    page = 1,
    game = nil, -- o jogo aberto; nil: a lista
    shot = nil, -- a imagem do jogo na tela (caminho)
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
    self:layout()
end

-- ---------------------------------------------------------------- medidas
local function height(face) -- de uma linha nesta letra
    local tw = TextWidget:new{ text = "Ág", face = face }
    local h = tw:getSize().h
    tw:free()
    return h
end

--- Os botões de baixo: `rows` = { { { texto, ação }, … }, … }. Um sem ação só diz algo.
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
                label = b[1], action = b[2] }
        end
        y = y + h + gap
    end
end

function CatScreen:layout()
    self.top = self.m + height(self.f_label) + height(self.f_title) + Style.px(8) -- a régua
    self.rows = {}
    if self.shot then return self:setButtons({ { { T("Voltar"), "back" } } }) end
    local e = self.game
    if e then
        local rows = { { { T("Voltar"), "back" } } }
        if not Cat.installed(e.folder) then
            rows[1][2] = { T("Instalar"), "install" }
        elseif Cat.fresh[e.folder] then
            rows[1][2] = { T("Reiniciar agora"), "restart" }
        end
        if e.shot then table.insert(rows, 1, { { T("Ver a tela do jogo"), "shot" } }) end
        return self:setButtons(rows)
    end
    local list, close = Cat.LIST, { T("Fechar"), "close" }
    self:setButtons({ { close } })
    local y0 = self.top + Style.px(6)
    local min_h = math.max(Style.px(ROW), height(self.f_name) + height(self.f_desc) + Style.px(8))
    local per = math.max(1, math.floor((self.bottom - y0) / min_h))
    self.pages = math.ceil(#list / per)
    self.page = math.max(1, math.min(self.page, self.pages))
    if self.pages > 1 then self:setButtons({ { { T("Anterior"), "prev" }, { T("Próxima"), "next" }, close } }) end
    local h = math.min(math.floor((self.bottom - y0) / math.min(per, #list)), Style.px(84))
    for i = 1, math.min(per, #list - (self.page - 1) * per) do
        self.rows[i] = { x = 0, y = y0 + (i - 1) * h, w = self.dimen.w, h = h, game = list[(self.page - 1) * per + i] }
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
    local ic = View.icon("jogo_" .. e.folder, size)
    View.icons_enabled = on
    if ic then ic:paintTo(bb, x, y); ic:free() end
end

function CatScreen:getSize() return self.dimen end

function CatScreen:paintTo(bb, x, y)
    local c, m, W = self.c, self.m, self.dimen.w
    bb:paintRect(x, y, W, self.dimen.h, c.bg)
    local e, w = self.game, W - 2 * m
    if self.shot then
        self:paintShot(bb, x, y)
    else
        local lab = View.trackedText(T("JOGOS"), self.f_label, c.secondary, w)
        lab:paintTo(bb, x + m, y + m)
        lab:free()
        local ty = y + m + height(self.f_label)
        if not e and self.pages > 1 then
            put(bb, self.page .. "/" .. self.pages, self.f_label, c.secondary, x + m, y + m, w, "right")
        end
        put(bb, T(e and e.name or "Escolher os jogos"), self.f_title, c.text, x + m, ty, w)
        bb:paintRect(x + m, y + self.top, w, math.max(1, Screen:scaleBySize(2)), c.text)
        if e then self:paintGame(bb, x, y, e) else self:paintList(bb, x, y) end
    end
    for _, b in ipairs(self.buttons) do
        local r = Size.radius.window
        local on = b.action == "install" or b.action == "restart"
        bb:paintRoundedRect(x + b.x, y + b.y, b.w, b.h, on and c.text or c.bg, r)
        bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.thin, c.text, r)
        put(bb, b.label, self.f_btn, on and c.bg or c.text, x + b.x + self.gap,
            y + b.y + math.floor((b.h - height(self.f_btn)) / 2), b.w - 2 * self.gap, "center")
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
        if Cat.installed(e.folder) then
            used = put(bb, T("instalado"), self.f_label, c.secondary, x + tx,
                ry + math.floor((r.h - hn - hd) / 2 + (hn - height(self.f_label)) * 0.8), w, "right").w + self.gap
        end
        local ty = ry + math.floor((r.h - hn - hd) / 2)
        put(bb, T(e.name), self.f_name, c.text, x + tx, ty, w - used)
        put(bb, T(e.desc), self.f_desc, c.muted, x + tx, ty + hn, w)
        if i < #self.rows then bb:paintRect(x + tx, ry + r.h - 1, w, 1, c.line) end
    end
end

--- Autor · licença · tamanho.
function CatUI.about(e)
    local size = e.kb < 1000 and e.kb .. " KB" or math.floor(e.kb / 1024 + 0.5) .. " MB"
    return e.author .. " · " .. e.licence .. " · " .. size
end

function CatScreen:paintGame(bb, x, y, e)
    local c, m, W = self.c, self.m, self.dimen.w
    local lines = { { T(e.desc), self.f_text, c.text }, { CatUI.about(e), self.f_desc, c.secondary },
        { "github.com/" .. e.repo, self.f_desc, c.secondary } }
    if Cat.installed(e.folder) then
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
    local side = math.min(w, wide and free or free - th - m, Style.px(340))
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
        if Style.inside(r, p) then self.game = r.game; self:refresh(); return true end
    end
    return true
end

function CatScreen:onSwipeCat(_, ges)
    local d = ges and ges.direction
    if not self.game and (d == "west" or d == "east") then self:press(d == "west" and "next" or "prev") end
    return true
end

function CatScreen:press(action)
    if action == "close" then return self:onClose() end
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
    end
end

--- Voltar: da imagem para o jogo, do jogo para a lista, e fecha.
function CatScreen:onBack()
    if self.shot then self:freeShot(); self:refresh("full"); return true end
    if self.game then self.game = nil; self:refresh(); return true end
    return self:onClose()
end

function CatScreen:onClose()
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    return true
end

function CatScreen:onCloseWidget()
    self.closed = true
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
        UIManager:show(require("ui/widget/confirmbox"):new{
            text = string.format(T("%s: instalado. Aparece em Mais › Jogos depois de reiniciar o KOReader."), T(e.name)),
            ok_text = T("Reiniciar agora"),
            cancel_text = T("Depois"),
            ok_callback = CatUI.restart,
        })
    end)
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
