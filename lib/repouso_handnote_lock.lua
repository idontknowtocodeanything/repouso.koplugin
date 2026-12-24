--[[--
7.7: as notas à mão na tela de descanso e a troca com o Ink Away.

Tela de descanso: a página mais nova vira uma imagem pequena na memória
(Dashboard._lock_handnote), feita com o aparelho acordado: no preparo do
retrato do bloqueio e ao fechar o caderno. No bloqueio o Repouso só usa essa
imagem: sem disco.

A página pode ser do caderno do Repouso (o arquivo .tinta, desenhado de novo
no tamanho certo, só com a parte escrita) ou uma imagem PNG que você exportou
no Ink Away (uma página ou um painel), na pasta "ink away/exports". O formato
dos cadernos do Ink Away é dele; o Repouso não lê.

Ink Away: com a pasta "ink away" no Kindle, cada página do caderno do Repouso
também vai como PNG para "ink away/Repouso". A biblioteca do Ink Away mostra
as imagens das pastas dela, em tela cheia.

Carregado por main.lua: require("repouso_handnote_lock")(Dashboard, P).
]]
return function(Dashboard, P)
local HN = require("repouso_handnote")

local HL = {}
Dashboard.HandnoteLock = HL
HL.INKAWAY_FOLDER = "Repouso"
HL.EXPORTS = "exports"

local function lfs()
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l or nil
end

local function mtime(path)
    local l = lfs()
    local m = l and l.attributes(path, "modification")
    return tonumber(m)
end

--- A pasta "ink away" do Kindle (a do Ink Away), ou nil se não existe.
function HL.inkAwayRoot()
    local l = lfs()
    if not l then return nil end
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage then return nil end
    local okd, data = pcall(DataStorage.getDataDir, DataStorage)
    if not okd or type(data) ~= "string" then return nil end
    local root = data .. "/ink away"
    if l.attributes(root, "mode") ~= "directory" then return nil end
    return root
end

--- 7.11.1: a pasta da biblioteca do Ink Away: a escolhida nos ajustes dele, se
--- ainda existe, ou a "ink away" (as exportações ficam sempre na "ink away").
function HL.inkAwayLibrary()
    local l = lfs()
    local ok, dir = pcall(function() return G_reader_settings:readSetting("inkaway_library_dir") end)
    if l and ok and type(dir) == "string" and l.attributes(dir, "mode") == "directory" then
        return (dir:gsub("/+$", ""))
    end
    return HL.inkAwayRoot()
end

--- Copia a imagem da página para a biblioteca do Ink Away. `on`: a opção.
function HL.copyToInkAway(png, id, on)
    if on == false then return false end
    local root = HL.inkAwayLibrary()
    if not root then return false end
    local l = lfs()
    local dir = root .. "/" .. HL.INKAWAY_FOLDER
    if l.attributes(dir, "mode") ~= "directory" then pcall(l.mkdir, dir) end
    local f = io.open(png, "rb")
    if not f then return false end
    local data = f:read("*a")
    f:close()
    local dest = dir .. "/" .. id .. ".png"
    local tmp = dest .. ".tmp"
    local o = io.open(tmp, "wb")
    if not o then return false end
    local okw = o:write(data)
    if not o:close() then okw = false end
    if not okw or not os.rename(tmp, dest) then os.remove(tmp); return false end
    return true
end

--- Tira a cópia da biblioteca do Ink Away (a página foi apagada).
function HL.removeFromInkAway(id)
    local root = HL.inkAwayLibrary()
    if root then os.remove(root .. "/" .. HL.INKAWAY_FOLDER .. "/" .. id .. ".png") end
end

--- 7.12: as imagens que versões antigas copiaram para lá (só as que são de
--- páginas do caderno do Repouso), e apagar, se você quiser.
function HL.oldCopies(dir)
    local l, root, out = lfs(), HL.inkAwayLibrary(), {}
    for _, id in ipairs(l and root and HN.list(dir) or {}) do
        local p = root .. "/" .. HL.INKAWAY_FOLDER .. "/" .. id .. ".png"
        if l.attributes(p, "mode") == "file" then out[#out + 1] = p end
    end
    return out
end

--- 7.12: acerta as notas com o caderno editável do Ink Away (7.13: nos dois
--- sentidos). `ids`: só estas vão; `auto`: sem ninguém pedir; `create`: faz o
--- caderno que faltar. Devolve o que Ink.sync devolve.
function HL.syncInk(plugin, ids, auto, create)
    local root = HL.inkAwayLibrary()
    if not root then return nil, "none" end
    local _, _, w, h = HL.box()
    if w > h then w, h = h, w end
    local gap = 32
    pcall(
        function()
            gap = require("repouso_style").px(32)
                * (require("repouso_handnote_tools").GAPS[tonumber(plugin:getSetting("handnote_gap")) or 2] or 1)
        end
    )
    local dir = plugin:icsDir() .. "/maos"
    local r, why, part = require("repouso_handnote_ink").sync(dir, {
        root = root,
        w = w,
        h = h,
        pw = math.floor(w * 0.93),
        ph = math.floor(h * 0.8),
        gap = math.floor(gap),
        paper = plugin:getSetting("handnote_paper") or "lines",
        only = ids,
        auto = auto,
        create = create,
        old = plugin:getSetting("handnote_inkaway_path"),
    })
    local came = (r or part or {}).notes or {}
    if #came > 0 then
        -- a imagem de fora acompanha, se já existia; a tela de descanso e os cartões, também
        for _, id in ipairs(came) do
            local png = HN.path(dir, id, ".png")
            if mtime(png) then
                local ok, page = pcall(HN.load, dir, id)
                if not (ok and page and pcall(require("repouso_handnote_ui").exportPNG, page, png)) then
                    os.remove(png)
            end
        end
    end
    require("ui/uimanager"):nextTick(function()
        if plugin.prepareLockHandnote and not plugin._closed then
            pcall(plugin.prepareLockHandnote, plugin, true)
        end
    end)
    end
    return r, why
end

--- 7.13: traz o que mudou no Ink Away, se o caderno mudou desde a última vez
--- (sem mudança, só a hora do arquivo é vista). Nunca com o Kindle bloqueando
--- nem com uma nota aberta na tela. true: chegou alguma coisa.
function HL.pullInk(plugin)
    if
        plugin:getSetting("handnote_to_inkaway") == false
        or Dashboard._suspended
        or Dashboard.low_memory
        or require("repouso_safe").locking
    then
        return false
    end
    local root = HL.inkAwayLibrary()
    local Ink = require("repouso_handnote_ink")
    if
        not root
        or not Ink.stale(
            plugin:icsDir() .. "/maos",
            root .. "/Repouso/" .. Ink.BOOK,
            plugin:getSetting("handnote_inkaway_path")
        )
    then
        return false
    end
    for _, w in ipairs(require("ui/uimanager")._window_stack or {}) do
        if type(w) == "table" and type(w.widget) == "table" and w.widget.name == "repouso_handnote" then
            return false
        end
    end
    local r = HL.syncInk(plugin, nil, true)
    return r ~= nil and #r.notes > 0
end

--- 7.13: o caderno comum, já acertado, para escrever no Ink Away; nil: não dá.
function HL.inkBook(plugin)
    if plugin:getSetting("handnote_to_inkaway") == false then return nil end
    local r, why = HL.syncInk(plugin, nil, true, true)
    if not r and why ~= "big" and why ~= "write" then return nil end
    local path = HL.inkAwayLibrary() .. "/Repouso/" .. require("repouso_handnote_ink").BOOK
    return mtime(path) and path or nil
end

--- 7.12: depois de gravar: o caderno editável; com o Ink Away desligado, a
--- imagem, como antes (ele a mostra quando voltar).
function HL.shareSaved(plugin, ids, png_of)
    if plugin:getSetting("handnote_to_inkaway") == false then return end
    local r, why = HL.syncInk(plugin, ids, true)
    if r or why ~= "off" then return r, why end
    for _, id in ipairs(ids) do HL.copyToInkAway(png_of(id), id) end
end

--- 7.11.1: manda para o Ink Away as páginas que já existiam (a cópia comum só
--- acontece quando uma página é gravada, e com o Ink Away ligado as antigas não
--- são mais abertas). Só a pedido, no menu: o que foi apagado lá não volta
--- sozinho. `render(page, png)`: faz a imagem que faltar.
--- Devolve { sent, same, failed, dir }, ou nil se não há a pasta do Ink Away.
function HL.sendAll(dir, render)
    local root = HL.inkAwayLibrary()
    if not root then return nil end
    local r = { sent = 0, same = 0, failed = 0, dir = root .. "/" .. HL.INKAWAY_FOLDER }
    for _, id in ipairs(HN.list(dir) or {}) do
        local ink, png = mtime(HN.path(dir, id)) or 0, HN.path(dir, id, ".png")
        local there = mtime(r.dir .. "/" .. id .. ".png")
        if there and there >= ink then
            r.same = r.same + 1
        else
            local have = (mtime(png) or -1) >= ink
            if not have then
                local okl, page = pcall(HN.load, dir, id)
                if okl and page and HN.empty(page) then
                    have = nil -- em branco: não vai
                elseif okl and page then
                    local okr, okw = pcall(render, page, png)
                    have = okr and okw and true or false
                end
            end
            if have ~= nil then
                local ok = have and HL.copyToInkAway(png, id)
                r[ok and "sent" or "failed"] = r[ok and "sent" or "failed"] + 1
            end
        end
    end
    return r
end

--- A imagem PNG mais nova em "ink away/exports" (e uma pasta abaixo):
--- path, mtime. nil se não há.
function HL.newestInkAwayExport()
    local root = HL.inkAwayRoot()
    local l = lfs()
    if not root or not l then return nil end
    local best, best_m
    local function scan(dir, depth)
        if l.attributes(dir, "mode") ~= "directory" then return end
        local okd, iter, st = pcall(l.dir, dir)
        if not okd then return end
        for name in iter, st do
            if name ~= "." and name ~= ".." then
                local p = dir .. "/" .. name
                local mode = l.attributes(p, "mode")
                if mode == "file" and name:lower():match("%.png$") then
                    local m = tonumber(l.attributes(p, "modification")) or 0
                    if not best_m or m > best_m then best, best_m = p, m end
                elseif mode == "directory" and depth > 0 then
                    scan(p, depth - 1)
                end
            end
        end
    end
    scan(root .. "/" .. HL.EXPORTS, 1)
    return best, best_m
end

--- A caixa da imagem no bloqueio: a largura da tela menos as margens, até
--- 70% da altura.
function HL.box()
    local w, h = 600, 800
    pcall(function()
        local Screen = require("device").screen
        w, h = Screen:getWidth(), Screen:getHeight()
    end)
    return math.floor(w * 0.92), math.floor(h * 0.7), w, h
end

--- A página mais nova (do Repouso ou exportada do Ink Away):
--- { kind = "repouso"|"inkaway", path, id, mtime }, ou nil.
function HL.newest(dir, with_inkaway, plugin)
    local cand
    -- 7.7.1: a mais nova é a última que mudou (não a última criada)
    for _, id in ipairs(HN.list(dir) or {}) do
        local p = HN.path(dir, id)
        local m = mtime(p) or 0
        if not cand or m >= cand.mtime then cand = { kind = "repouso", id = id, path = p, mtime = m } end
    end
    if with_inkaway ~= false then
        local p, m = HL.newestInkAwayExport()
        if p and (not cand or (m or 0) > cand.mtime) then
            cand = { kind = "inkaway", path = p, mtime = m or 0 }
        end
        -- 7.9: o caderno do Ink Away que o Repouso abre (a página mais nova dele)
        local okh, HNotes = pcall(require, "repouso_handnote_notes")
        local books = okh and plugin and HNotes.inkAwayBooks(plugin) or {}
        local b = books[1]
        if b and (not cand or b.mtime > cand.mtime) then
            cand = { kind = "notebook", path = b.path, mtime = b.mtime }
        end
    end
    return cand
end

--- A imagem de uma página do Repouso para o bloqueio: só a parte escrita
--- (com uma margem), reduzida para caber em maxw×maxh. Tinta preta, fundo
--- branco. Devolve o blitbuffer (seu) ou nil para uma página vazia.
function HL.thumb(page, maxw, maxh)
    if not page then return nil end
    local shown = HN.Layers.visible(page) -- 7.10: as camadas ocultas ficam de fora
    if #shown == 0 then return nil end
    local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
    for _, s in ipairs(shown) do
        local half = math.ceil((s.w or 1) / 2)
        for k = 1, #s - 1, 2 do
            if s[k] - half < x0 then x0 = s[k] - half end
            if s[k] + half > x1 then x1 = s[k] + half end
            if s[k + 1] - half < y0 then y0 = s[k + 1] - half end
            if s[k + 1] + half > y1 then y1 = s[k + 1] + half end
        end
    end
    local pad = math.floor(math.min(page.w, page.h) * 0.03)
    x0, y0 = math.max(0, x0 - pad), math.max(0, y0 - pad)
    x1, y1 = math.min(page.w, x1 + pad), math.min(page.h, y1 + pad)
    local bw, bh = math.max(1, x1 - x0), math.max(1, y1 - y0)
    local scale = math.min(1, maxw / bw, maxh / bh)
    local w, h = math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale))
    local Blitbuffer = require("ffi/blitbuffer")
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    -- 7.9: os cinzas (lápis, marcador) em cinza, o marcador embaixo
    HN.drawPage(bb, math.floor(-x0 * scale), math.floor(-y0 * scale), page, Blitbuffer.COLOR_BLACK, scale,
        function(g) return Blitbuffer.Color8(g) end)
    return bb
end

--- Uma imagem PNG reduzida para caber em maxw×maxh (nil se não abrir).
HL.MAX_PIXELS = 4 * 1000 * 1000 -- 7.7.1: maior que isso, nem abre (memória do Kindle)
--- Largura e altura de um PNG, lendo só o cabeçalho.
function HL.pngSize(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local head = f:read(24)
    f:close()
    if not head or #head < 24 or head:sub(2, 4) ~= "PNG" then return nil end
    local function u32(i) local a, b, c, d = head:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
    return u32(17), u32(21)
end

function HL.loadImage(path, maxw, maxh)
    local iw, ih = HL.pngSize(path)
    if not iw or iw * ih > HL.MAX_PIXELS then return nil end
    local ok, RenderImage = pcall(require, "ui/renderimage")
    if not ok then return nil end
    local okr, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false)
    if not okr or not bb then return nil end
    local bw, bh = bb:getWidth(), bb:getHeight()
    local scale = math.min(1, maxw / bw, maxh / bh)
    if scale < 1 then
        local oks, small = pcall(RenderImage.scaleBlitBuffer, RenderImage, bb,
            math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale)), true)
        if oks and small then bb = small end
    end
    return bb
end

local function release()
    local cur = Dashboard._lock_handnote
    if cur and cur.bb then pcall(cur.bb.free, cur.bb) end
    Dashboard._lock_handnote = nil
end
HL.release = release

--- Prepara a imagem do bloqueio (aparelho acordado; nunca no bloqueio).
--- `force`: refaz mesmo se a página não mudou.
function Dashboard:prepareLockHandnote(force)
    if self._closed or Dashboard._suspended then return nil end
    local Safe = package.loaded["repouso_safe"]
    if Safe and Safe.locking then return nil end
    if not self:shows("screensaver", "handnote") and self:currentLockTemplate() ~= "handnote"
        and not self:shows("standby", "handnote") and self:panelTemplate() ~= "handnote" then
        release()
        return nil
    end
    if Dashboard.low_memory then release(); return nil end
    local dir = self:icsDir() .. "/maos"
    local c = HL.newest(dir, self:getSetting("handnote_lock_inkaway") ~= false, self)
    if not c then release(); return nil end
    local key = c.path .. "@" .. tostring(c.mtime)
    local cur = Dashboard._lock_handnote
    if cur and cur.key == key and not force then return cur end
    -- 7.9.2: esta página não deu imagem (em branco): não lê o arquivo de novo
    if not force and Dashboard._lock_handnote_none == key then return nil end
    local maxw, maxh = HL.box()
    local bb
    if c.kind == "repouso" then
        local page = HN.load(dir, c.id) -- no tamanho em que foi escrita (thumb reduz sem esticar)
        bb = HL.thumb(page, maxw, maxh)
    elseif c.kind == "notebook" then
        local HNotes = require("repouso_handnote_notes")
        local data = HNotes.loadInkAway(c.path)
        local page = data and HNotes.newestPage(data)
        if page then
            local ok, img = pcall(
                HNotes.renderInkAway,
                page,
                tonumber(data.w) or 1000,
                tonumber(data.h) or 1400,
                maxw,
                maxh,
                true
            )
            bb = ok and img or nil
        end
    else
        bb = HL.loadImage(c.path, maxw, maxh)
    end
    release()
    Dashboard._lock_handnote_none = not bb and key or nil
    if not bb then return nil end
    local label = c.kind == "repouso" and HN.idLabel(c.id) or os.date("%d/%m · %H:%M", c.mtime)
    HL.rev = (HL.rev or 0) + 1
    Dashboard._lock_handnote = { key = key, bb = bb, label = label, kind = c.kind, rev = HL.rev,
        rel = c.kind == "repouso" and "hand:" .. c.id or c.kind == "notebook" and "ink:" .. c.path or nil }
    return Dashboard._lock_handnote
end

--- 7.10: a nota do painel: uma cópia da imagem (a do bloqueio é trocada assim que
--- a página muda, com o painel ainda na tela). Ninguém a apaga à mão: a memória
--- volta quando o painel não a usa mais.
function Dashboard:panelHandnote()
    local cur = self:prepareLockHandnote()
    if not cur then Dashboard._panel_handnote = nil; return nil end
    local mine = Dashboard._panel_handnote
    if mine and mine.rev == cur.rev then return mine end
    local ok, bb = pcall(cur.bb.copy, cur.bb)
    if not ok or not bb then Dashboard._panel_handnote = nil; return nil end
    mine = { bb = bb, rev = cur.rev, label = cur.label, kind = cur.kind, rel = cur.rel }
    Dashboard._panel_handnote = mine
    return mine
end

--- O modelo da tela de descanso em uso agora (para saber se é o "Nota à mão").
function Dashboard:currentLockTemplate()
    local ok, tpl = pcall(function()
        return self:lockTemplate()
    end)
    return ok and tpl or nil
end

--- O que o bloqueio usa (só memória): { bb, label, kind } ou nil.
function Dashboard.lockHandnote()
    local cur = Dashboard._lock_handnote
    if cur and cur.bb then return cur end
    return nil
end

end
