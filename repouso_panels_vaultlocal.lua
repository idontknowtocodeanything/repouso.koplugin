--[==[--
7.2: o cofre do Obsidian pela cópia no Kindle (sem Wi-Fi): pastas com a
contagem de notas, o caminho no alto ("Cofre › Projetos"), "‹ Acima" que
volta à página onde você estava, notas fixadas e abertas há pouco, busca
pelo nome ou pelo texto, nota nova na pasta aberta e a nota do dia. Na nota:
os títulos (pular para um) e as ligações [[ ]] (e as notas que apontam para
ela). A lógica fica em repouso_vaultnav.lua.
Carregado por repouso_panels.lua: require("repouso_panels_vaultlocal")(Panels, P).
]==]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local Popup = P.Popup
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local bold = P.bold
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

local function scope(plugin)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc then failed(T("Escolha antes a pasta do cofre no Kindle (Ajustes da página Notas › Pasta no Kindle).")) end
    return sc
end

-- a página de cada pasta, para "‹ Acima" voltar aonde você estava
local positions = {}

local function when(mtime, now)
    if not mtime or mtime <= 0 then return nil end
    now = now or os.time()
    if os.date("%Y%m%d", mtime) == os.date("%Y%m%d", now) then return os.date("%H:%M", mtime) end
    if os.date("%Y", mtime) == os.date("%Y", now) then return os.date("%d/%m", mtime) end
    return os.date("%d/%m/%Y", mtime)
end

--- 7.2: uma linha tocável das listas do cofre: a marca (▸ pasta, · nota,
--- ★ fixada), o nome e, embaixo, um detalhe em letra menor.
function Panels.vaultRow(w, c, mark, name, meta, cb, muted)
    local name_face, meta_face, mark_face = regular(0.029), regular(0.022), bold(0.028)
    local mark_w = text("▸", mark_face, c.text):getSize().w + Size.span.horizontal_default * 2
    local name_w = w - mark_w
    local right = VerticalGroup:new{ align = "left",
        TextBoxWidget:new{ bgcolor = c.bg, text = name, face = name_face, width = name_w, fgcolor = muted and c.muted or c.text } }
    if meta and meta ~= "" then table.insert(right, text(meta, meta_face, c.muted, name_w)) end
    local rh = right:getSize().h + Size.span.vertical_default * 2
    local line = HorizontalGroup:new{ align = "top",
        LeftContainer:new{ dimen = Geom:new{ w = mark_w, h = math.floor(name_face.size * 1.35) }, text(mark, mark_face, c.text) },
        VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
    }
    local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, line }
    box.tap_callback = cb
    return box
end

local function noteMeta(n, now, folder)
    local bits = {}
    if folder then
        local p = require("repouso_vaultnav").parent(n.rel)
        if p ~= "" then bits[#bits + 1] = p end
    end
    local wt = when(n.mtime, now)
    if wt then bits[#bits + 1] = wt end
    return table.concat(bits, " · ")
end

--- Uma pasta da cópia do cofre no Kindle ("" = a raiz). `page`: a página
--- da lista (ao voltar).
function Panels.showVaultLocal(plugin, rel_dir, page)
    local sc = scope(plugin)
    if not sc then return nil end
    local Nav = require("repouso_vaultnav")
    rel_dir = rel_dir or ""
    local now = os.time()
    local files = Nav.index(sc.dir, now)
    local sort = plugin:getSetting("notes_sort") == "name" and "name" or "recent"
    local list = Nav.listDir(files, rel_dir, sort)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function here() return function() Panels.showVaultLocal(plugin, rel_dir, popup and popup.page) end end
    local function leave(fn)
        return function()
            positions[rel_dir] = popup and popup.page or 1
            if popup then UIManager:close(popup) end
            fn()
        end
    end
    local function openNote(rel) return leave(function() Panels.showNote(plugin, rel, { back = here() }) end) end
    local items = {}
    local function section(label)
        items[#items + 1] = { widget = sectionLabel(label, w, c), keep_with_next = true }
    end
    -- na raiz: as fixadas e as abertas há pouco, antes das pastas
    if rel_dir == "" then
        local pins = Nav.existing(files, plugin:getSetting("notes_pinned"))
        if #pins > 0 then
            section(T("FIXADAS"))
            for _, n in ipairs(pins) do items[#items + 1] = Panels.vaultRow(w, c, "★", n.name, noteMeta(n, now, true), openNote(n.rel)) end
        end
        local recent = Nav.existing(files, plugin:getSetting("notes_recent"))
        if #recent > 0 then
            section(T("ABERTAS HÁ POUCO"))
            for i = 1, math.min(5, #recent) do
                local n = recent[i]
                items[#items + 1] = Panels.vaultRow(w, c, "·", n.name, noteMeta(n, now, true), openNote(n.rel))
            end
        end
        if #items > 0 and (#list.dirs + #list.notes) > 0 then section(T("TODAS")) end
    end
    for _, d in ipairs(list.dirs) do
        local sub = rel_dir == "" and d.name or (rel_dir .. "/" .. d.name)
        items[#items + 1] = Panels.vaultRow(w, c, "▸", d.name .. "/",
            d.count == 1 and T("1 nota") or string.format(T("%d notas"), d.count),
            leave(function() Panels.showVaultLocal(plugin, sub, positions[sub]) end))
    end
    for _, n in ipairs(list.notes) do
        items[#items + 1] = Panels.vaultRow(w, c, "·", n.name, noteMeta(n, now), openNote(n.rel))
    end
    if #list.dirs + #list.notes == 0 then
        items[#items + 1] = text(T("Pasta vazia. Toque em + Nova aqui ou sincronize o cofre."), regular(0.024), c.muted, w)
    end
    local row1, row2 = {}, {}
    if rel_dir ~= "" then
        row1[#row1 + 1] = { text = T("‹ Acima"), close = true, callback = function()
            local up = Nav.parent(rel_dir)
            Panels.showVaultLocal(plugin, up, positions[up])
        end }
    end
    row1[#row1 + 1] = { text = T("Buscar"), close = true, callback = function() Panels.vaultSearch(plugin, here()) end }
    row1[#row1 + 1] = { text = T("+ Nova aqui"), close = true, callback = function() Panels.noteNew(plugin, rel_dir, here()) end }
    row1[#row1 + 1] = { text = sort == "name" and T("Ordem: nome") or T("Ordem: recentes"), close = true, callback = function()
        plugin:setSetting("notes_sort", sort == "name" and "recent" or "name")
        Panels.showVaultLocal(plugin, rel_dir)
    end }
    row2[#row2 + 1] = { text = T("Hoje"), close = true, callback = function() Panels.openDaily(plugin, here()) end }
    if plugin.vaultCloudRef and plugin:vaultCloudRef() then
        row2[#row2 + 1] = { text = T("No servidor"), close = true, callback = function() Panels.showVault(plugin, rel_dir) end }
    end
    row2[#row2 + 1] = { text = T("Fechar"), close = true, callback = function() end }
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(1), w, true)
    popup = Popup:new{
        title = rel_dir == "" and T("Cofre") or Nav.title(rel_dir),
        subtitle = (rel_dir == "" and T("no Kindle") or Nav.crumbs(rel_dir, T("Cofre"))) .. " · "
            .. string.format(T("%d pastas, %d notas"), #list.dirs, #list.notes),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        buttons = { row1, row2 },
    }
    UIManager:show(popup)
    return popup
end

--- 7.2: busca no cofre (cópia no Kindle). "Nome" é na hora; "Nome e texto"
--- lê as notas (até alguns segundos num cofre grande).
function Panels.vaultSearch(plugin, back, query)
    local sc = scope(plugin)
    if not sc then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local function run(content)
        local q = dialog:getInputText() or ""
        UIManager:close(dialog)
        pcall(Popup.markClosed, "caixa de texto")
        if not q:match("%S") then if back then back() end return end
        Panels.vaultResults(plugin, q, content, back)
    end
    dialog = InputDialog:new{
        title = T("Buscar no cofre"),
        input = query or "",
        input_hint = T("parte do nome ou do texto"),
        buttons = {{
            { text = T("Cancelar"), id = "close", callback = function()
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto")
                if back then back() end
            end },
            { text = T("Nome"), is_enter_default = true, callback = function() run(false) end },
            { text = T("Nome e texto"), callback = function() run(true) end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog
end

--- Os resultados da busca (o toque abre a nota; "‹ Voltar" na nota volta aqui).
function Panels.vaultResults(plugin, q, content, back, page)
    local sc = scope(plugin)
    if not sc then return nil end
    local Nav = require("repouso_vaultnav")
    local now = os.time()
    local hits, cut = Nav.search(sc.dir, Nav.index(sc.dir, now), q, content)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function again() Panels.vaultResults(plugin, q, content, back, popup and popup.page) end
    local items = {}
    for _, h in ipairs(hits) do
        local meta = h.snippet or noteMeta(h, now, true)
        items[#items + 1] = Panels.vaultRow(w, c, "·", h.name, meta, function()
            UIManager:close(popup)
            Panels.showNote(plugin, h.rel, { back = again })
        end)
    end
    if #hits == 0 then
        items[1] = text(content and T("Nada encontrado no nome nem no texto.")
            or T("Nada encontrado no nome. Tente \"Nome e texto\"."), regular(0.024), c.muted, w)
    end
    if cut then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        items[#items + 1] = text(T("Parou no limite: refine a busca para ver mais."), regular(0.022), c.muted, w)
    end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{
        title = string.format(T("Busca: %s"), q),
        subtitle = (content and T("no nome e no texto") or T("no nome")) .. " · "
            .. (#hits == 1 and T("1 nota") or string.format(T("%d notas"), #hits)),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        buttons = {
            { text = T("Nova busca"), close = true, callback = function() Panels.vaultSearch(plugin, back, q) end },
            { text = back and T("‹ Voltar") or T("Fechar"), close = true, callback = function() if back then back() end end },
        },
    }
    UIManager:show(popup)
    return popup
end

--- 7.2: a nota do dia (pasta, formato e modelo das Notas diárias do
--- Obsidian); cria se faltar e abre.
function Panels.openDaily(plugin, back)
    local sc = scope(plugin)
    if not sc then return nil end
    local rel, created_or_err = require("repouso_vaultnav").daily(sc.dir, os.time())
    if not rel then failed(T("Não deu para criar a nota do dia: ") .. tostring(created_or_err)); return nil end
    if created_or_err == true then
        pcall(function() require("repouso_plugins").invalidate() end)
        if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
    end
    return Panels.showNote(plugin, rel, { back = back })
end

--- 7.2: os títulos da nota: o toque abre a nota na página do título.
--- `heads`: { {text, level, page} }.
function Panels.noteOutline(plugin, rel, heads, reopen)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local items = {}
    for _, h in ipairs(heads) do
        local indent = string.rep("   ", math.max(0, math.min(h.level, 4) - 1))
        items[#items + 1] = Panels.vaultRow(w, c, h.level <= 1 and "#" or "·", indent .. h.text,
            string.format(T("página %d"), h.page), function()
                UIManager:close(popup)
                reopen(h.page)
            end)
    end
    if #items == 0 then items[1] = text(T("Esta nota não tem títulos (#)."), regular(0.024), c.muted, w) end
    popup = Popup:new{
        title = T("Títulos"),
        subtitle = require("repouso_vaultnav").title(rel),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = { { text = T("‹ Voltar"), close = true, callback = function() reopen() end } },
    }
    UIManager:show(popup)
    return popup
end

--- 7.2: as ligações [[ ]] da nota e, se pedido, as notas que apontam para
--- ela. O toque abre a nota ligada ("‹ Voltar" volta aqui).
function Panels.noteLinks(plugin, rel, reopen, backs)
    local sc = scope(plugin)
    if not sc then return nil end
    local Nav = require("repouso_vaultnav")
    local VN = require("repouso_vaultnotes")
    local now = os.time()
    local files = Nav.index(sc.dir, now)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function again() Panels.noteLinks(plugin, rel, reopen, backs) end
    local function open(target) return function()
        UIManager:close(popup)
        Panels.showNote(plugin, target, { back = again })
    end end
    local items = {}
    local links = Nav.links(VN.read(sc.dir, rel) or "")
    items[#items + 1] = { widget = sectionLabel(T("NESTA NOTA"), w, c), keep_with_next = true }
    for _, l in ipairs(links) do
        local target = Nav.resolve(files, l.target, rel)
        if target then
            items[#items + 1] = Panels.vaultRow(w, c, "›", l.label, Nav.parent(target) ~= "" and Nav.parent(target) or nil, open(target))
        else
            items[#items + 1] = Panels.vaultRow(w, c, "·", l.label, T("não está no Kindle"), nil, true)
        end
    end
    if #links == 0 then items[#items + 1] = text(T("Nenhuma ligação [[ ]] nesta nota."), regular(0.024), c.muted, w) end
    items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
    items[#items + 1] = { widget = sectionLabel(T("APONTAM PARA ESTA"), w, c), keep_with_next = true }
    if backs then
        for _, b in ipairs(backs.list) do
            items[#items + 1] = Panels.vaultRow(w, c, "‹", b.name, noteMeta(b, now, true), open(b.rel))
        end
        if #backs.list == 0 then items[#items + 1] = text(T("Nenhuma nota aponta para esta."), regular(0.024), c.muted, w) end
        if backs.cut then items[#items + 1] = text(T("Parou no limite: pode haver outras."), regular(0.022), c.muted, w) end
    else
        items[#items + 1] = Panels.vaultRow(w, c, "›", T("Procurar as notas que apontam para esta"),
            T("lê as notas do cofre: pode levar alguns segundos"), function()
                UIManager:close(popup)
                local list, cut = Nav.backlinks(sc.dir, files, rel)
                Panels.noteLinks(plugin, rel, reopen, { list = list, cut = cut })
            end)
    end
    popup = Popup:new{
        title = T("Ligações"),
        subtitle = Nav.title(rel),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = { { text = T("‹ Voltar"), close = true, callback = function() reopen() end } },
    }
    UIManager:show(popup)
    return popup
end

end
