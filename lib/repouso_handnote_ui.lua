--[[--
7.6.9: a tela das notas à mão.
7.7: no arranjo do Ink Away: a barra das ferramentas (ícone e nome; o segundo
toque numa ferramenta abre os ajustes dela), a folha e a barra das páginas.
7.9: a barra inteira do Ink Away (Caneta, Borracha, Formas, Desfazer, Refazer,
Ajustes, Páginas, Arquivo, Sair) em qualquer lado e recolhível
(repouso_handnote_tools.lua); o dedo desenhado direto do toque, sem esperar
os gestos (repouso_handnote_raw.lua), com estabilizador; ponta redonda; e a
parte do traço atualizada em tons de cinza no fim (sem os restos do modo
rápido do e-ink).
O desenho fica numa imagem do tamanho da tela; cada trecho do traço é
pintado nela e só aquele pedaço da tela é atualizado. A página é gravada ao
trocar de página, ao fechar e antes de o Kindle dormir, nunca durante o
traço. Sem rede.
]]
require("repouso_compat")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local HN = require("repouso_handnote")
local Tools = require("repouso_handnote_tools")
local Style = require("repouso_style")
local Screen = Device.screen

local UI = {}

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and type(I18n) == "table" and I18n.T then return I18n.T(s) end
    return s
end

local PAPER_NAMES = Tools.PAPER_NAMES
UI.PAPER_NAMES = PAPER_NAMES
UI.ICONS = Tools.ICONS

local function gray(v, fallback)
    if Blitbuffer.Color8 then
        local ok, c = pcall(Blitbuffer.Color8, v)
        if ok and c then return c end
    end
    return fallback
end

local NoteScreen = InputContainer:extend{
    name = "repouso_handnote",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
}
UI.NoteScreen = NoteScreen
NoteScreen.TOOLS = Tools.TOOLS

local function pick(v, list, default) if list[v] then return v end return default end

function NoteScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local ok, V = pcall(require, "repouso_view")
    local reg, bold = "NotoSans-Regular.ttf", "NotoSans-Bold.ttf"
    local dark = self:isDark()
    if ok and V then
        local okf, r, b = pcall(V.resolveFonts)
        if okf and r and b then reg, bold = r, b end
        self.c = V.palette(dark)
        self.trackedText = V.trackedText
    end
    self.c = self.c
        or { bg = Blitbuffer.COLOR_WHITE, text = Blitbuffer.COLOR_BLACK, muted = Blitbuffer.COLOR_DARK_GRAY }
    self.ink = self.c.text
    self.tone = HN.toneFor(Blitbuffer, dark)
    self.paper_color = dark and gray(0x44, Blitbuffer.COLOR_DARK_GRAY) or gray(0xC8, Blitbuffer.COLOR_LIGHT_GRAY)
    self.reg, self.bold = reg, bold
    self.dir = self.plugin and self.plugin.icsDir and (self.plugin:icsDir() .. "/maos") or "maos"
    -- as escolhas (guardadas): caneta, tamanho, estabilizador, borracha, forma, barra, folha
    self.pen_kind = HN.PEN_BY_KEY[self:get("handnote_pen_kind") or ""] and self:get("handnote_pen_kind") or "fine"
    local old = tonumber(self:get("handnote_pen")) -- 7.9: a caneta de antes (fina, média, grossa)
    self.size = tonumber(self:get("handnote_size")) or (old and ({ 2, 3, 4 })[old]) or 3
    if not HN.SIZES[self.size] then self.size = 3 end
    self.stab = tonumber(self:get("handnote_stab")) or 2
    if not Tools.STAB[self.stab] then self.stab = 2 end
    self.eraser_mode = self:get("handnote_eraser_mode") == "area" and "area" or "stroke"
    self.eraser = tonumber(self:get("handnote_eraser")) or 2
    if not Tools.ERASERS[self.eraser] then self.eraser = 2 end
    self.shape = pick(self:get("handnote_shape"), Tools.SHAPE_NAMES, "line")
    self.straighten = self:get("handnote_straighten") ~= false
    self.side = pick(self:get("handnote_bar"), Tools.SIDE_NAMES, "top")
    self.folded = self:get("handnote_fold") == true
    self.paper = pick(self:get("handnote_paper"), PAPER_NAMES, "lines")
    self.gap = tonumber(self:get("handnote_gap")) or 2
    if not Tools.GAPS[self.gap] then self.gap = 2 end
    self.raw_wanted = self:get("handnote_raw") ~= false
    self.tool = "pen"
    self.erasing = false
    self.z, self.vx, self.vy = 1, 0, 0 -- 7.10: o zoom (repouso_handnote_view)
    self:layout()
    self:setGestures()
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.ids = self:listIds()
    self.had_note = self.note and self:noteThere() -- a nota ainda sem arquivo é criada na 1ª folha
    self:openPage(self:firstPage())
    self:installRaw()
end

--- 7.23: as folhas deste caderno: as da nota (`self.note`) ou, sem ela, as soltas.
function NoteScreen:listIds()
    if not (self.plugin and self.plugin.icsDir) then return HN.list(self.dir) end
    local HT = require("repouso_handtext")
    if self.note then return HT.sheets(self.plugin, self.note.sc, self.note.rel) end
    return HT.loose(self.plugin)
end

--- Nomes já usados: os de todas as folhas, também as das notas.
function NoteScreen:taken()
    local t = {}
    for _, id in ipairs(HN.list(self.dir)) do t[id] = true end
    for _, id in ipairs(self.ids) do t[id] = true end
    return t
end

function NoteScreen:noteThere()
    return require("libs/libkoreader-lfs").attributes(self.note.sc.dir .. "/" .. self.note.rel, "mode") == "file"
end

--- 7.23: a folha nova `id` entra no texto da nota. Não gravou: ela fica solta
--- na lista (a tinta já está no disco) e a próxima gravação tenta de novo.
function NoteScreen:noteSync(id)
    if not self.note then return end
    self.to_link = self.to_link or {}
    if id then self.to_link[#self.to_link + 1] = id end
    if #self.to_link == 0 then self.to_link = nil; return end
    local ok, done, err = pcall(require("repouso_handtext").write, self.plugin, self.note.sc, self.note.rel, self.to_link,
        self.had_note)
    if ok and done then self.to_link, self.had_note = nil, true; return end
    require("logger").warn("Repouso: a folha não entrou na nota:", tostring(ok and err or done))
end

--- A página em que o caderno abre (nil: uma nova).
--- 7.26.1: fora de uma nota, cada desenho é uma nota: sem um pedido (`start_id`), um novo.
function NoteScreen:firstPage()
    for i, id in ipairs(self.ids) do if id == self.start_id then return i end end
    if self:isLoose() then return nil end
    return #self.ids > 0 and #self.ids or nil
end

--- 7.26.1: um desenho solto (de nenhuma nota)? Os outros não são páginas dele.
--- (o do relógio de mesa continua um caderno, com as setas)
function NoteScreen:isLoose()
    return self.plugin ~= nil and self.plugin.icsDir ~= nil and not self.note and not self.stand
end

--- 7.28: os outros desenhos estão na aba Notas? (sem as abas, ou com uma nota só
--- para tudo, ela não os lista: o botão Desenhos continua)
function NoteScreen:inNotesList()
    if not self:isLoose() or self:get("panel_pages") == false then return false end
    local ok, sc = pcall(function() return require("repouso_vaultnotes").scope(self.plugin) end)
    return ok and sc and not sc.note or false
end

--- 7.28: as opções que a pessoa já mudou, as únicas raras que a folha mostra.
function NoteScreen:usedOptions()
    return { side = self:get("handnote_bar") ~= nil, gap = self:get("handnote_gap") ~= nil,
        raw = self:get("handnote_raw") ~= nil, layers = self:usesLayers() }
end

--- Há camadas nesta página ou em alguma outra? Procura uma vez só, no começo dos
--- arquivos, e guarda a resposta.
function NoteScreen:usesLayers()
    if self.page and self.page.layers then
        if self:get("handnote_layers") ~= true then self:set("handnote_layers", true) end
        return true
    end
    local seen = self:get("handnote_layers")
    if seen == nil then
        seen = false
        for _, id in ipairs(HN.list(self.dir)) do
            local f = io.open(HN.path(self.dir, id), "rb")
            local head = f and f:read(200) or ""
            if f then f:close() end
            if head:find("\ncamada %d") then seen = true; break end
        end
        self:set("handnote_layers", seen)
    end
    return seen
end

function NoteScreen:isDark() return self.plugin and self.plugin.isDarkRender and self.plugin:isDarkRender() or false end

function NoteScreen:setGestures()
    if not Device:isTouchDevice() then return end
    local cv = Geom:new{ x = self.canvas.x, y = self.canvas.y, w = self.canvas.w, h = self.canvas.h }
    self.ges_events = {
        TapNote = { GestureRange:new{ ges = "tap", range = self.dimen } },
        TouchNote = { GestureRange:new{ ges = "touch", range = cv } },
        PanNote = { GestureRange:new{ ges = "pan", range = cv } },
        HoldPanNote = { GestureRange:new{ ges = "hold_pan", range = cv } },
        PanReleaseNote = { GestureRange:new{ ges = "pan_release", range = self.dimen } },
        HoldReleaseNote = { GestureRange:new{ ges = "hold_release", range = self.dimen } },
        SwipeNote = { GestureRange:new{ ges = "swipe", range = cv } },
        HoldNote = { GestureRange:new{ ges = "hold", range = cv } },
        -- 7.9: dois dedos tocam = desfazer (como no Ink Away)
        TwoTapNote = { GestureRange:new{ ges = "two_finger_tap", range = cv } },
    }
end

--- 7.7: as funções de bloqueio e Ink Away (repouso_handnote_lock), se carregadas.
function NoteScreen:lockHelper()
    return self.plugin and self.plugin.HandnoteLock
end
function NoteScreen:get(k) return self.plugin and self.plugin.getSetting and self.plugin:getSetting(k) end
function NoteScreen:set(k, v) if self.plugin and self.plugin.setSetting then self.plugin:setSetting(k, v) end end

-- ---------------------------------------------------------------- medidas
function NoteScreen:layout()
    local W, H = self.dimen.w, self.dimen.h
    local m = Screen:scaleBySize(8)
    self.m = m
    local touch = Screen:scaleBySize(52)
    self.touch = touch
    -- 7.9.2: a escala de letra do Repouso (e o tamanho escolhido no menu)
    local function f(name, ratio, min) return Font:getFace(name, Style.fsize(ratio, min)) end
    self.f_label = f(self.reg, 0.024, 12)    -- as células e a data
    self.f_cell_on = f(self.bold, 0.024, 12)
    self.f_label_small, self.f_cell_on_small = f(self.reg, 0.020, 12), f(self.bold, 0.020, 12)
    self.f_head = f(self.reg, 0.020, 12)     -- rótulos espaçados
    self.f_status = f(self.bold, 0.028, 10)
    self.f_btn = f(self.bold, 0.028, 10)
    self.f_item, self.f_item_on = f(self.reg, 0.027, 9), f(self.bold, 0.027, 9)
    local L = Tools.layout{ W = W, H = H, m = m, touch = touch, side = self.side, folded = self.folded,
        head = self.head_h, no_pages = self:inNotesList() }
    self.L, self.buttons, self.canvas = L, L.buttons, L.canvas
    if self.head_h then -- 7.20: no relógio de mesa, o botão de voltar à hora, na faixa
        local w = math.floor(touch * 1.8)
        self.back = { x = W - m - w, y = math.floor((self.head_h - touch) / 2), w = w, h = touch, label = T("Fechar"),
            action = { close = true }, nav = true }
        L.buttons[#L.buttons + 1] = self.back
    end
    self.btn_h = L.bar and (L.vertical and L.buttons[1].h or L.bar.h) or touch
    self.nav_h = math.max(touch, math.floor(H * 0.066))
    -- a letra dos nomes cabe no mais comprido ("Borracha", "Desfazer")
    local tw = L.buttons[1] and L.buttons[1].tool and L.buttons[1].w or W
    local longest = 0
    for _, t in ipairs(Tools.TOOLS) do
        longest = math.max(longest, #T(t.label))
    end
    local size = math.max(
        Style.minFont(),
        math.min(Style.fsize(0.021, 12), math.floor((tw - 4) * 100 / math.max(1, longest * 0.58) / Screen:scaleBySize(100)))
    )
    self.f_tool, self.f_tool_on = Font:getFace(self.reg, size), Font:getFace(self.bold, size)
end

--- Mudou o lado da barra (ou recolheu): a folha muda de tamanho; a página é
--- ajustada ao novo tamanho (os traços guardados não se perdem).
function NoteScreen:relayout()
    self:savePage(true)
    self:layout()
    self:placeText()
    self:setGestures()
    if self.frame then self.frame:free(); self.frame = nil end
    self.page = HN.refit(self.page, self.canvas.w, self.canvas.h)
    self:resetView()
    self:rebuild()
    self:refresh("full")
end

-- ---------------------------------------------------------------- estado
--- A ferramenta aparece escolhida (uma por vez)?
function NoteScreen:toolActive(b)
    if not b.tool then return false end
    -- 7.9.1: com uma folha aberta, só o botão dela fica escolhido
    if self.panel then return self.panel.kind == b.tool end
    if Tools.MODES[b.tool] then return self.tool == b.tool end
    return false
end

function NoteScreen:buttonLabel(b)
    if b.action.info then
        if self:isLoose() then return self.index and T("À mão") or T("Desenho novo") end
        local n = #self.ids + (self.index and 0 or 1)
        return string.format(T("Página %d de %d"), self.index or n, n)
    end
    if b.tool == "pages" and self:isLoose() then return T("Desenhos") end -- 7.27: são outras notas, não páginas desta
    return T(b.label)
end

function NoteScreen:state()
    local p = self.plugin
    return {
        tool = self.tool,
        pen_kind = self.pen_kind,
        size = self.size,
        stab = self.stab,
        eraser_mode = self.eraser_mode,
        eraser = self.eraser,
        shape = self.shape,
        straighten = self.straighten,
        side = self.side,
        folded = self.folded,
        paper = self.paper,
        gap = self.gap,
        layers = HN.Layers.list(self.page),
        layer = HN.Layers.at(self.page),
        raw = self.raw_wanted,
        raw_ok = self.raw_supported,
        ids = self.ids,
        loose = self:isLoose(),
        index = self.index,
        pages_top = self.pages_top,
        clock = self.stand ~= nil,
        can_type = self:canType(),
        has_inkaway = p and p.inkAway and p:inkAway() and true or false,
    }
end

-- ---------------------------------------------------------------- folhas
--- Abre (ou fecha, se já aberta) a folha de ajustes de `kind`.
function NoteScreen:togglePanel(kind)
    if self.panel and self.panel.kind == kind then self.panel = nil; return end
    local st = self:state()
    if kind == "settings" or kind == "file" then st.used = self:usedOptions() end
    local items = Tools.panelItems(kind, st, T)
    if #items == 0 then self.panel = nil; return end
    self.panel = Tools.panelBox(self.L, kind, items, self.dimen.w, self.dimen.h, self.m, Style.px(54))
end

require("repouso_handnote_paint")(NoteScreen, T)
require("repouso_handnote_view")(NoteScreen)
require("repouso_handnote_text")(NoteScreen)

-- ---------------------------------------------------------------- páginas
--- Abre a página `i` da lista (nil: uma página nova, ainda sem arquivo).
function NoteScreen:openPage(i)
    if i and self.ids[i] then
        self.index, self.id = i, self.ids[i]
        self.page = HN.load(self.dir, self.id, self.L.canvas.w, self.L.canvas.h)
        self.unread = not self.page or nil -- não deu para ler: o arquivo fica
        self.page = self.page or HN.new(self.canvas.w, self.canvas.h)
    else
        self.unread = nil
        self.id = HN.newId(os.time(), self:taken())
        self.index = nil
        self.page = HN.new(self.L.canvas.w, self.L.canvas.h)
    end
    if self:placeText() then self:setGestures() end
    self.page = HN.refit(self.page, self.canvas.w, self.canvas.h)
    self.dirty = false
    self:resetView()
    self:rebuild()
end

--- 7.21: não há página para lá? Uma folha nova é só no "+".
function NoteScreen:pageEnd(a)
    if self:isLoose() then return (a.prev or a.next) and true or false end -- os outros desenhos: em Notas e em "Páginas"
    local at = self.index or #self.ids + 1
    return a.prev and at <= 1 or a.next and at >= #self.ids or false
end

--- Grava a página, se mudou (e a imagem PNG ao lado, para usar fora).
--- `light`: só a tinta (antes de dormir e na gravação automática); a imagem
--- PNG e a cópia para o Ink Away ficam para quando o caderno fechar.
function NoteScreen:savePage(light)
    if not self.dirty or not self.page then
        if not light and self.png_pending then self:exportPending() end
        return false
    end
    if HN.empty(self.page) and (self.unread or not self.index) then self.dirty = false; return false end
    if self.unread then -- a página nova fica no lugar; o arquivo que não abriu, ao lado
        os.rename(HN.path(self.dir, self.id), HN.path(self.dir, self.id, ".tinta.ruim"))
        self.unread = nil
    end
    local okc, saved = pcall(HN.save, self.dir, self.id, self.page)
    local ok = okc and saved ~= false
    local fresh = ok and not self.index
    if fresh then
        self.ids[#self.ids + 1] = self.id
        table.sort(self.ids)
        for k, id in ipairs(self.ids) do if id == self.id then self.index = k end end
    end
    if ok then
        self.saved_any, self.last_saved = true, self.id
        self:noteSync(fresh and self.id or nil)
        self.png_pending = self.png_pending or {}
        self.png_pending[self.id] = self.page
        if not light then self:exportPending() end
    else
        -- 7.7.1: não gravou: a página continua "por gravar" e a pessoa fica sabendo
        require("logger").warn("Repouso: nota à mão: não gravou", tostring(self.id), tostring(saved))
        if not self.warned_save then
            self.warned_save = true
            pcall(
                function()
                    UIManager:show(require("ui/widget/infomessage"):new{
                        text = T("Não deu para gravar a página (disco cheio?)."),
                        timeout = 4,
                    })
                end
            )
        end
    end
    self.dirty = not ok
    return ok
end

--- 7.9.2: pode sair desta página? (gravou, ou não havia o que gravar)
function NoteScreen:leavePage()
    if self.index and HN.empty(self.page) and not self.unread then self:dropPage(); return true end
    self.warned_save = nil -- avisa de novo a cada tentativa
    self:savePage()
    return not self.dirty
end

--- Tira a página da lista, do disco e da fila das imagens.
function NoteScreen:dropPage()
    if self.index then
        if self.plugin and self.plugin.icsDir then pcall(require("repouso_handtext").drop, self.plugin, self.id) end
        for i = #(self.to_link or {}), 1, -1 do
            if self.to_link[i] == self.id then table.remove(self.to_link, i) end
        end
        pcall(HN.delete, self.dir, self.id)
        if self.png_pending then self.png_pending[self.id] = nil end
        local HL = self:lockHelper()
        if HL then pcall(HL.removeFromInkAway, self.id) end
        table.remove(self.ids, self.index)
        self.saved_any, self.index = true, nil
    end
    self.dirty = false
end

--- A imagem PNG das páginas gravadas (e a cópia na biblioteca do Ink Away).
function NoteScreen:exportPending()
    local pend = self.png_pending
    self.png_pending = nil
    if not pend then return end
    local HL, ids = self:lockHelper(), {}
    for id, page in pairs(pend) do
        pcall(UI.exportPNG, page, HN.path(self.dir, id, ".png"))
        ids[#ids + 1] = id
    end
    -- 7.12: e o caderno do Repouso no Ink Away, com traços que ele edita
    table.sort(ids)
    if HL then pcall(HL.shareSaved, self.plugin, ids, function(id) return HN.path(self.dir, id, ".png") end) end
end

--- A página como imagem (fundo branco, tinta preta, cinzas em cinza), sem o papel.
function UI.exportPNG(page, path)
    page = HN.unfit(page)
    local img = Blitbuffer.new(page.w, page.h, Blitbuffer.TYPE_BB8)
    img:fill(Blitbuffer.COLOR_WHITE)
    local okd = pcall(HN.drawPage, img, 0, 0, page, Blitbuffer.COLOR_BLACK, 1, HN.toneFor(Blitbuffer, false))
    local ok = okd and pcall(img.writePNG, img, path)
    img:free()
    return ok and true or false
end

function NoteScreen:getSize() return self.dimen end

function NoteScreen:paintTo(bb, x, y)
    if self.frame then bb:blitFrom(self.frame, x, y, 0, 0, self.dimen.w, self.dimen.h) end
end

function NoteScreen:refresh(mode, rect)
    UIManager:setDirty(self, function() return mode or "ui", rect or self.dimen end)
end

require("repouso_handnote_touch")(NoteScreen)

-- as escolhas que ficam na folha aberta (o resto fecha a folha)
local KEEP_OPEN = {
    set_size = true,
    set_stab = true,
    set_emode = true,
    set_eraser = true,
    set_gap = true,
    set_paper = true,
    toggle_straight = true,
    toggle_raw = true,
    pages_top = true,
    set_layer = true,
    toggle_layer = true,
    add_layer = true,
    layer_up = true,
    layer_down = true,
    layer_merge = true,
    layer_remove = true,
}

--- Escolhe a ferramenta `tool`: se já era ela, abre (ou fecha) a folha dela.
function NoteScreen:pickTool(tool)
    if self.tool == tool then self:togglePanel(tool)
    else self.tool, self.panel = tool, nil end
    self.erasing = self.tool == "eraser"
end

function NoteScreen:press(a, from_panel)
    if a.close then return self:onClose() end
    -- 7.10: o nome da camada abre as camadas
    if a.info and HN.Layers.count(self.page) > 1 then a = { layers = true } end
    if a.info or a.noop then return end
    local reopen = from_panel and self.panel and self.panel.kind
    if from_panel then
        self.panel = nil
        -- 7.9.2: as escolhas que voltam antes do fim não deixam a folha pintada
        if a.new or a.duplicate or a.delete then self:rebuild(); self:refresh("ui") end
    end
    if self:pressView(a) or self:pressLayer(a) then self.panel = nil -- 7.10: zoom, mover e camadas
    elseif a.layers then self:togglePanel("layers")
    elseif a.pen then self:pickTool("pen")
    elseif a.eraser then self:pickTool("eraser")
    elseif a.shapes then self:pickTool("shapes")
    elseif a.settings or a.pages or a.file then
        self.pages_top = nil
        self:togglePanel(a.settings and "settings" or a.pages and "pages" or "file")
    elseif a.unfold or a.fold then
        self.folded = a.fold and true or false
        self:set("handnote_fold", self.folded)
        self.panel = nil
        return self:relayout()
    elseif a.set_side then
        self.side, self.folded = a.set_side, false
        self:set("handnote_bar", self.side); self:set("handnote_fold", false)
        return self:relayout()
    elseif a.set_pen then
        self.pen_kind, self.tool, self.erasing = a.set_pen, "pen", false
        self:set("handnote_pen_kind", self.pen_kind)
    elseif a.pages_top then
        self.pages_top = a.pages_top
    elseif a.set_size then
        self.size = a.set_size
        self:set("handnote_size", self.size)
    elseif a.set_stab then
        self.stab = a.set_stab
        self:set("handnote_stab", self.stab)
    elseif a.set_emode then
        self.eraser_mode = a.set_emode
        self:set("handnote_eraser_mode", self.eraser_mode)
    elseif a.set_eraser then
        self.eraser, self.tool, self.erasing = a.set_eraser, "eraser", true
        self:set("handnote_eraser", self.eraser)
    elseif a.set_shape then
        self.shape, self.tool, self.erasing = a.set_shape, "shapes", false
        self:set("handnote_shape", self.shape)
    elseif a.toggle_straight then
        self.straighten = not self.straighten
        self:set("handnote_straighten", self.straighten)
    elseif a.toggle_raw then
        self.raw_wanted = not self.raw_wanted
        self:set("handnote_raw", self.raw_wanted)
        if self.raw_wanted then self:installRaw() else self:uninstallRaw() end
    elseif a.set_paper then
        self.paper = a.set_paper
        self:set("handnote_paper", self.paper)
    elseif a.set_gap then
        self.gap = a.set_gap
        self:set("handnote_gap", self.gap)
    elseif a.clear then
        if HN.clear(self.page) then self.dirty = true end
    elseif a.send then
        -- 7.12: grava a página aberta e envia tudo o que falta; a janela fica
        self:savePage(true)
        if self.dirty then return self:afterFail() end
        self:rebuild(); self:refresh("ui")
        local r = self.plugin:sendHandnotes()
        -- 7.13: o que veio do Ink Away (a página aberta, ou outras)
        if type(r) == "table" and r.notes and #r.notes > 0 then
            self.ids = self:listIds()
            local at
            for i, id in ipairs(self.ids) do if id == self.id then at = i end end
            if at or #self.page.strokes == 0 then self:openPage(at or #self.ids); self:refresh("ui") end
        end
        return r
    elseif a.inkaway then
        self:savePage()
        local p = self.plugin
        local ia = p and p.inkAway and p:inkAway()
        UIManager:close(self)
        -- 7.7.1: a biblioteca dele direto
        if ia then UIManager:nextTick(function() pcall(ia.onInkAwayLibrary, ia) end) end
        return
    elseif a.undo then
        if HN.undo(self.page) then self.dirty = true end
    elseif a.redo then
        if HN.redo(self.page) then self.dirty = true end
    elseif a.open_page then
        local id = self.ids[a.open_page]
        if not self:leavePage() then return self:afterFail() end
        for k, v in ipairs(self.ids) do if v == id then a = { open_page = k } end end
        self:openPage(a.open_page)
        self:refresh("ui")
        return
    elseif a.duplicate then
        return self:duplicatePage()
    elseif a.export then
        self:savePage()
        local png = HN.path(self.dir, self.id, ".png")
        local has = self.index and not HN.empty(self.page)
        local done = has and UI.exportPNG(self.page, png)
        pcall(function()
            local msg = done and string.format(T("Imagem guardada: %s"), png)
                or has and T("Não deu para gravar a imagem.") or T("A página está vazia.")
            UIManager:show(require("ui/widget/infomessage"):new{ text = msg, timeout = 4 })
        end)
    elseif a.prev or a.next then
        if self:pageEnd(a) then return end
        local at = self.index
        if not self:leavePage() then return self:afterFail() end
        local n = #self.ids
        local i = self.index or (at and a.next and at - 1) or at or (n + 1)
        i = a.prev and i - 1 or i + 1
        if i < 1 or i > n then
            if at and not self.index then self:openPage(n > 0 and 1 or nil) else return end
        else
            self:openPage(i)
        end
        self:refresh("ui")
        return
    elseif a.new then
        local at = self.index
        if not self:leavePage() then return self:afterFail() end
        if at or not HN.empty(self.page) then self:openPage(nil) else self:rebuild() end
        self:refresh("ui")
        return
    elseif a.delete then
        return self:confirmDelete()
    elseif a.type_note then
        return self:typeNote()
    end
    -- os ajustes de tamanho, folha etc. deixam a folha aberta (para ver a mudança)
    if reopen and self:keepOpen(a) then self:togglePanel(reopen) end
    self:rebuild()
    self:refresh("ui")
end

--- 7.10: as ações da folha Camadas. true se era uma delas.
function NoteScreen:pressLayer(a)
    local L, p = HN.Layers, self.page
    local op
    if a.set_layer then L.select(p, a.set_layer)
    elseif a.toggle_layer then L.toggle(p, a.toggle_layer)
    elseif a.add_layer then L.add(p); self:set("handnote_layers", true)
    elseif a.layer_up then L.move(p, 1)
    elseif a.layer_down then L.move(p, -1)
    elseif a.layer_merge then op = L.mergeDown(p)
    elseif a.layer_remove then op = L.remove(p)
    else return false end
    if op then HN.pushOp(p, op); p.redo = {} end
    if not HN.empty(p) then self.dirty = true; self:saveLater() end
    return true
end

function NoteScreen:afterFail() self:rebuild(); self:refresh("ui") end -- a página fica (a tinta não se perde)

function NoteScreen:keepOpen(a)
    for k in pairs(a) do if KEEP_OPEN[k] then return true end end
    return false
end

--- 7.9: uma cópia desta página, como página nova (do Ink Away: Duplicar).
function NoteScreen:duplicatePage()
    self:savePage()
    if HN.empty(self.page) then return end
    local copy = HN.deserialize(HN.serialize(HN.unfit(self.page)))
    local id = HN.newId(os.time(), self:taken())
    if not copy or not HN.save(self.dir, id, copy) then return end
    self.ids[#self.ids + 1] = id
    table.sort(self.ids)
    self.saved_any = true
    self:noteSync(id)
    for k, v in ipairs(self.ids) do if v == id then self:openPage(k) end end
    self:refresh("ui")
end

--- 7.23: "Escrever com o teclado": a folha solta vira uma nota (ou entra na
--- nota única que sincroniza) e o teclado abre. 7.26: a da nota: edita o texto dela.
function NoteScreen:typeNote()
    self:savePage()
    if self.dirty then return self:afterFail() end
    if self.note then return self:typeHere() end
    if not self.index then self:rebuild(); return self:refresh("ui") end
    local VN, Panels = require("repouso_vaultnotes"), require("repouso_panels")
    local plugin, sc = self.plugin, VN.scope(self.plugin)
    local rel, err = sc and sc.note, nil
    if sc and not rel then rel, err = VN.create(sc.dir, "") end
    local ok = rel
    if rel then ok, err = require("repouso_handtext").write(plugin, sc, rel, { self.id }) end
    if not ok then
        self:rebuild(); self:refresh("ui")
        UIManager:show(require("ui/widget/infomessage"):new{
            text = T("Não deu para criar a nota: ") .. tostring(err), timeout = 5 })
        return
    end
    self.note, self.saved_any = { sc = sc, rel = rel }, true
    self.ids = self:listIds()
    self.done = function()
        Panels.noteAppend(plugin, rel, function() Panels.showNote(plugin, rel) end)
    end
    return self:onClose()
end

function NoteScreen:confirmDelete()
    -- 7.26.1: um desenho novo, em branco: não há o que apagar
    if self:isLoose() and not self.index and HN.empty(self.page) then return end
    require("repouso_popup").confirm({
        text = T("Apagar esta página?"),
        ok_text = T("Apagar"),
        ok_callback = function()
            local at = self.index
            self:dropPage()
            -- (solto: uma folha nova, nunca o desenho de outra nota)
            self:openPage(not self:isLoose() and #self.ids > 0 and math.min(at or #self.ids, #self.ids) or nil)
            self:refresh("full")
        end,
    })
end

function NoteScreen:onClose()
    self:endStroke()
    if not self:leavePage() and not self.leave_anyway then
        require("repouso_popup").confirm({
            text = T("Não deu para gravar a página (disco cheio?). Sair e perder o que mudou?"),
            ok_text = T("Sair"),
            ok_callback = function()
                self.leave_anyway = true
                self:onClose()
            end,
        })
        return true
    end
    self:uninstallRaw()
    self:noteSync() -- o que ficou por pôr na nota: mais uma vez
    if self.to_link then
        UIManager:show(require("ui/widget/infomessage"):new{
            text = T("Não deu para gravar na nota. O desenho está na lista, como À mão."), timeout = 5 })
    end
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    -- 7.23: de volta à nota, já com o desenho (e a sincronização, se mudou)
    local done, plugin, edited = self.done, self.plugin, self.note and self.saved_any
    if done or edited then
        self.done = nil
        UIManager:nextTick(function()
            if edited then pcall(require("repouso_panels").noteChanged, plugin) end
            if done then require("repouso_safe").call("voltar à nota", done) end
        end)
    end
    return true
end

function NoteScreen:onCloseWidget()
    self:uninstallRaw()
    -- 7.9.2: fechado por fora (sem o Sair): a tinta vai para o disco assim mesmo
    if self.dirty and not self.leave_anyway then pcall(function() self:endStroke(); self:savePage(true) end) end
    self:stopTimers()
    pcall(self.exportPending, self)
    self:panDone()
    self:dropStrip()
    self:dropText()
    if self.frame then self.frame:free(); self.frame = nil end
    -- 7.9: a página aparece na área de leitura da página Notas, logo ao voltar
    if self.saved_any then
        local show = self.index and self.id or self.last_saved
        local nt = self.note
        if nt then
            pcall(function()
                local VN = require("repouso_vaultnotes")
                local sc = VN.scope(self.plugin)
                if sc and sc.dir == nt.sc.dir then VN.setView(nt.rel) end
            end)
        end
        for _, id in ipairs(not nt and self.ids or {}) do
            if id == show then pcall(function() require("repouso_vaultnotes").setView("hand:" .. show) end) end
        end
        -- 7.7: a tela de descanso já encontra a página nova (acordado, logo depois);
        -- 7.10: e o painel, que a mostra, só se redesenha com ela pronta
        local pl = self.plugin
        UIManager:nextTick(function()
            if pl and pl.prepareLockHandnote then pcall(pl.prepareLockHandnote, pl, true) end
            if pl and pl.refreshPanel then pcall(pl.refreshPanel, pl) end
        end)
    end
end

function NoteScreen:stopTimers()
    for _, cb in ipairs({ "_hold_cb", "_settle_cb", "_save_cb", "_pan_cb" }) do
        if self[cb] then UIManager:unschedule(self[cb]) end
    end
end

-- antes de dormir, a página vai para o disco (e nada pinta por baixo do bloqueio)
function NoteScreen:onSuspend()
    pcall(function() self:endStroke(); self:savePage(true) end)
    self:stopTimers()
end

--- Abre o caderno na última página (ou numa nova, se não houver). 7.23: `opts`:
--- note = { sc, rel } (as folhas dessa nota), id (a folha) e done (ao fechar).
function UI.open(plugin, opts)
    opts = type(opts) == "table" and opts or {}
    -- 7.13: antes, o que mudou no caderno do Ink Away
    pcall(function() plugin.HandnoteLock.pullInk(plugin) end)
    local scr = NoteScreen:new{ plugin = plugin, note = opts.note, start_id = opts.id, done = opts.done }
    UIManager:show(scr, "full")
    return scr
end

return UI
