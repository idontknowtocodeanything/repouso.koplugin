--[==[--
7.2: the Obsidian vault via the copy on the Kindle (no Wi-Fi): folders with
note counts, the path at the top ("Cofre › Projetos"), "‹ Acima" which
returns to the page you were on, pinned and recently opened notes, search
by name or text, new note in the open folder and the day note. In a note:
the headings (jump to one) and [[ ]] links (and notes that point to
it). The logic is in repouso_vaultnav.lua.
7.3: tags, with the link index (repouso_vaultindex.lua),
updated incrementally.
Loaded by repouso_panels.lua: require("repouso_panels_vaultlocal")(Panels, P).
]==]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local CenterContainer = P.CenterContainer
local HorizontalSpan = P.HorizontalSpan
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

local function toast(msg) pcall(Popup.brief, msg) end
local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

local function scope(plugin)
    local VN = require("repouso_vaultnotes")
    -- 7.4: opening the vault means being in the Obsidian section of the Notes page
    if plugin:getSetting("notes_space") == "local" then plugin:setSetting("notes_space", "vault") end
    local sc = VN.scope(plugin, { vault = true })
    if not sc then
        failed(T("Escolha antes a pasta do cofre no Kindle (Ajustes da página Notas › Pasta no Kindle)."))
    end
    return sc
end

--- 7.5.1: links also apply to local notes (in the Locais section).
local function noteScope(plugin)
    local sc = require("repouso_vaultnotes").scope(plugin)
    if sc and sc.is_local then return sc end
    return scope(plugin)
end

-- each folder's page, so "‹ Acima" returns to where you were
local positions = {}

local function when(mtime)
    return mtime and mtime > 0 and os.date("%d/%m/%Y", mtime) or nil
end

--- 7.2: a tappable row of the vault lists: the mark (▸ folder, · note,
--- "pin" pinned, with the pushpin), the name and, below, a detail in smaller text.
--- 7.24: `side` (the date, the count) sits right of the name, on the same line; if the
--- name is long, it moves down to the detail (or does not appear, with `meta` full).
function Panels.vaultRow(w, c, mark, name, meta, cb, muted, side)
    local name_face, meta_face, mark_face = regular(0.029), regular(0.022), bold(0.028)
    local mark_w = text("▸", mark_face, c.text):getSize().w + Size.span.horizontal_default * 2
    local name_w = w - mark_w
    local date, gap = side and side ~= "" and text(side, meta_face, c.muted) or nil, Size.span.horizontal_default * 2
    if date then
        local full = text(require("repouso_vaultnotes").shown(name), name_face, c.text)
        local dw = date:getSize().w
        local fits = full:getSize().w + gap + dw + 2 <= name_w
        full:free()
        if fits then
            name_w = name_w - gap - dw
        else
            date:free()
            date = nil
            meta = (meta and meta ~= "") and meta or side
        end
    end
    local right = VerticalGroup:new{
        align = "left",
        TextBoxWidget:new{
            bgcolor = c.bg,
            text = require("repouso_vaultnotes").shown(name),
            face = name_face,
            width = name_w,
            fgcolor = muted and c.muted or c.text,
        },
    }
    if meta and meta ~= "" then table.insert(right, text(meta, meta_face, c.muted, name_w)) end
    -- 7.23: a row that opens something is at least 48 px (the finger and pen target)
    local pad = Size.span.vertical_default * 2
    if cb then pad = math.max(pad, require("repouso_style").px(48) - right:getSize().h) end
    local above = cb and math.floor(pad / 2) or 0
    local line = HorizontalGroup:new{
        align = "top",
        LeftContainer:new{
            dimen = Geom:new{ w = mark_w, h = math.floor(name_face.size * 1.35) },
            mark == "pin" and (require("repouso_view").icon("pin_on", math.floor(mark_face.size * 1.05))
                or text("·", mark_face, c.text)) or text(mark, mark_face, c.text),
        },
        right,
        date and HorizontalSpan:new{ width = gap },
        date and CenterContainer:new{ dimen = Geom:new{ w = date:getSize().w, h = math.floor(name_face.size * 1.35) }, date },
    }
    local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg,
        VerticalGroup:new{ align = "left", VerticalSpan:new{ width = above }, line, VerticalSpan:new{ width = pad - above } } }
    box.tap_callback = cb
    return box
end

--- "1 pasta, 21 notas"
function Panels.folderCount(dirs, notes)
    return (dirs == 1 and T("1 pasta") or string.format(T("%d pastas"), dirs)) .. ", "
        .. (notes == 1 and T("1 nota") or string.format(T("%d notas"), notes))
end

-- the folder (in lists of several) and a note's date
local function noteMeta(n, folder)
    local p = folder and require("repouso_vaultnav").parent(n.rel) or ""
    local wt = when(n.mtime)
    return p ~= "" and p or nil, wt ~= require("repouso_vaultnotes").shown(n.name) and wt or nil
end

--- A note's row in the lists: the folder below (if any), the date on the right.
local function noteRow(w, c, mark, n, cb, folder, snippet)
    local meta, date = noteMeta(n, folder)
    return Panels.vaultRow(w, c, mark, n.name, snippet or meta, cb, nil, date)
end

--- 7.28: loose drawings at the end of a list: the Notes tab only shows the first ones,
--- and the notebook no longer repeats them. `leave`: closes the window before opening one.
local function drawings(plugin, w, c, items, leave)
    local HNotes = require("repouso_handnote_notes")
    local ok, list = pcall(HNotes.items, plugin, os.time())
    if not ok or type(list) ~= "table" or #list == 0 then return end
    items[#items + 1] = { widget = sectionLabel(require("repouso_view").upper(T("Notas à mão")), w, c), keep_with_next = true }
    for _, it in ipairs(list) do
        items[#items + 1] = Panels.vaultRow(w, c, "·", it.name, nil, function()
            leave()
            require("repouso_safe").call("nota à mão", function() return HNotes.open(plugin, it.rel) end)
        end, nil, it.when)
    end
end

--- A folder of the vault copy on the Kindle ("" = the root). `page`: the list
--- page (on return).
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
    -- at the root: pinned and recently opened ones, before the folders
    if rel_dir == "" then
        local pins = Nav.existing(files, plugin:getSetting("notes_pinned"))
        if #pins > 0 then
            section(T("FIXADAS"))
            for _, n in ipairs(pins) do
                items[#items + 1] = noteRow(w, c, "pin", n, openNote(n.rel), true)
            end
        end
        local recent = Nav.existing(files, plugin:getSetting("notes_recent"))
        if #recent > 0 then
            section(T("ABERTAS HÁ POUCO"))
            for i = 1, math.min(5, #recent) do
                local n = recent[i]
                items[#items + 1] = noteRow(w, c, "·", n, openNote(n.rel), true)
            end
        end
        if #items > 0 and (#list.dirs + #list.notes) > 0 then section(T("TODAS")) end
    end
    for _, d in ipairs(list.dirs) do
        local sub = rel_dir == "" and d.name or (rel_dir .. "/" .. d.name)
        items[#items + 1] = Panels.vaultRow(w, c, "▸", d.name .. "/", nil,
            leave(function() Panels.showVaultLocal(plugin, sub, positions[sub]) end), nil,
            d.count == 1 and T("1 nota") or string.format(T("%d notas"), d.count))
    end
    for _, n in ipairs(list.notes) do
        items[#items + 1] = noteRow(w, c, "·", n, openNote(n.rel))
    end
    if #list.dirs + #list.notes == 0 then
        items[#items + 1] = text(T("Pasta vazia. Toque em + Nota ou sincronize o cofre."), regular(0.026), c.muted, w)
    end
    if rel_dir == "" then drawings(plugin, w, c, items, leave(function() end)) end
    local row1, row2 = {}, {}
    if rel_dir ~= "" then
        row1[#row1 + 1] = { text = T("‹ Pasta acima"), close = true, callback = function()
            local up = Nav.parent(rel_dir)
            Panels.showVaultLocal(plugin, up, positions[up])
        end }
    end
    row1[#row1 + 1] =
        { text = T("Buscar"), close = true, callback = function() Panels.vaultSearch(plugin, here()) end }
    row1[#row1 + 1] =
        { text = T("+ Nota"), close = true, callback = function() Panels.noteNew(plugin, rel_dir, here()) end }
    row1[#row1 + 1] = {
        text = sort == "name" and T("por nome ⇅") or T("recentes ⇅"),
        close = true,
        callback = function()
            plugin:setSetting("notes_sort", sort == "name" and "recent" or "name")
            Panels.showVaultLocal(plugin, rel_dir)
    end }
    row2[#row2 + 1] = { text = T("Hoje"), close = true, callback = function() Panels.openDaily(plugin, here()) end }
    -- 7.3: at the root, the notes' tags (#)
    if rel_dir == "" then
        row2[#row2 + 1] =
            { text = T("Etiquetas"), close = true, callback = function() Panels.vaultTags(plugin, here()) end }
    end
    if plugin.vaultCloudRef and plugin:vaultCloudRef() then
        row2[#row2 + 1] =
            { text = T("No servidor"), close = true, callback = function() Panels.showVault(plugin, rel_dir) end }
    end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(1), w, true)
    popup = Popup:new{
        title = rel_dir == "" and T("Cofre") or Nav.title(rel_dir),
        subtitle = (rel_dir == "" and T("no Kindle") or Nav.crumbs(rel_dir, T("Cofre"))) .. " · "
            .. Panels.folderCount(#list.dirs, #list.notes),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        buttons = { row1, row2 },
    }
    UIManager:show(popup)
    -- 7.3: the link index, if it fell behind (incrementally, later)
    pcall(Panels.vaultIndexRefresh, plugin, sc)
    return popup
end

--- "+ Nota". 7.29: a single screen, line 1 is the title. The note is created on Salvar; before that only
--- the draft exists. `sub`: the folder open in the vault ("" or nil: root); `back` returns to the window.
function Panels.noteNew(plugin, sub, back)
    local VN, Draft = require("repouso_vaultnotes"), require("repouso_notedraft")
    local sc = VN.scope(plugin)
    if not sc then return end
    sub = type(sub) == "string" and sub or ""
    local dialog
    local key = Draft.key("new", sc.dir .. "/" .. sub)
    local draft, at = Draft.load(key)
    local edited, watch = Draft.watch(function() return dialog end, key, "", function() return plugin._suspended end)
    local function leave()
        UIManager:close(dialog)
        pcall(Popup.markClosed, "caixa de texto")
        if back then pcall(back) end
    end
    local function drop() watch.stop(); Draft.clear(key); leave() end
    dialog = require("ui/widget/inputdialog"):new{
        title = sub ~= "" and string.format(T("Nova nota em %s"), sub) or T("Nova nota"),
        description = draft and Panels.draftNotice(at) or nil,
        input = draft or "",
        input_hint = T("A primeira linha é o título."),
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        edited_callback = edited,
        buttons = Popup.tall{ Draft.toolbarRow(function() return dialog end), {
            { text = T("Fechar"), id = "close", callback = function() Panels.draftClose(dialog, watch, key, "", leave) end },
            { text = T("Descartar"), callback = function()
                if not (dialog:getInputText() or ""):match("%S") then return drop() end
                Popup.confirm({ text = T("Descartar o que você digitou?"), ok_text = T("Descartar"),
                    cancel_text = T("Cancelar"), ok_callback = require("repouso_safe").later("descartar nota", drop) })
            end },
            { text = T("Salvar"), callback = function()
                local v = dialog:getInputText() or ""
                if not v:match("%S") then return drop() end
                local rel, err = VN.createFrom(sc.dir, v, nil, sub)
                -- not written: the box stays open, with the draft on
                if not rel then return failed(T("Não deu para criar a nota: ") .. tostring(err)) end
                pcall(function() require("repouso_handtext").learn(plugin, sc, rel) end)
                drop()
                toast(T("Nota salva"))
                Panels.noteChanged(plugin)
            end },
        } },
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog, watch
end

--- 7.2: search the vault (copy on the Kindle) or, 7.24, the local notes. 7.29: a single button: searches
--- names and, with no match, the text (up to a few seconds in a large vault).
function Panels.vaultSearch(plugin, back, query)
    local sc = noteScope(plugin)
    if not sc then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local function run()
        local q = dialog:getInputText() or ""
        UIManager:close(dialog)
        pcall(Popup.markClosed, "caixa de texto")
        if not q:match("%S") then if back then back() end return end
        Panels.vaultResults(plugin, q, nil, back)
    end
    dialog = InputDialog:new{
        title = sc.is_local and T("Buscar nas notas") or T("Buscar no cofre"),
        input = query or "",
        input_hint = T("parte do nome ou do texto"),
        buttons = Popup.tall{{
            { text = T("Cancelar"), id = "close", callback = function()
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto")
                if back then back() end
            end },
            { text = T("Buscar"), is_enter_default = true, callback = run },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog
end

--- 7.29: reads the notes, with a notice on screen meanwhile.
local function searchText(sc, files, q)
    local wait = require("ui/widget/infomessage"):new{ text = T("Buscando no texto…") }
    UIManager:show(wait)
    UIManager:forceRePaint()
    local ok, hits, cut = pcall(require("repouso_vaultnav").search, sc.dir, files, q, true)
    UIManager:close(wait)
    if not ok then require("repouso_safe").background("busca nas notas", error, hits, 0) end
    return ok and hits or {}, ok and cut
end

--- Results. `content`: in text; else name, then text (tap opens note; "‹ Voltar" there returns here).
function Panels.vaultResults(plugin, q, content, back, page)
    local sc = noteScope(plugin)
    if not sc then return nil end
    local Nav = require("repouso_vaultnav")
    local now = os.time()
    local files, hits, cut = Nav.index(sc.dir, now), nil, nil
    if not content then hits, cut = Nav.search(sc.dir, files, q) end
    if content or #hits == 0 then
        content = true
        hits, cut = searchText(sc, files, q)
    end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function again() Panels.vaultResults(plugin, q, content, back, popup and popup.page) end
    local items = {}
    for _, h in ipairs(hits) do
        items[#items + 1] = noteRow(w, c, "·", h, function()
            UIManager:close(popup)
            Panels.showNote(plugin, h.rel, { back = again })
        end, true, h.snippet)
    end
    if #hits == 0 then
        items[1] = text(T("Nada encontrado no nome nem no texto."), regular(0.026), c.muted, w)
    end
    if cut then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        items[#items + 1] = text(T("Parou no limite: refine a busca para ver mais."), regular(0.022), c.muted, w)
    end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
    local buttons = {
        { text = T("Nova busca"), close = true, callback = function() Panels.vaultSearch(plugin, back, q) end } }
    if not content then
        buttons[2] = { text = T("Buscar no texto"), close = true,
            callback = function() Panels.vaultResults(plugin, q, true, back) end }
    end
    -- 7.3: no "Fechar" (there is the ×); "‹ Voltar" stays, it navigates
    if back then table.insert(buttons, 1, { text = T("‹ Voltar"), close = true, callback = function() back() end }) end
    popup = Popup:new{
        title = string.format(T("Busca: %s"), q),
        subtitle = (content and T("no nome e no texto") or T("no nome")) .. " · "
            .. (#hits == 1 and T("1 nota") or string.format(T("%d notas"), #hits)),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end

--- 7.2: the day note; creates it if missing and opens. In the vault, folder, format and
--- template come from Obsidian's Daily notes. 7.22.1: with no vault, or in the Locais
--- section, it is a Kindle-only note ("2026-03-10.md").
function Panels.openDaily(plugin, back)
    local sc = noteScope(plugin)
    if not sc then return nil end
    local rel, created_or_err = require("repouso_vaultnav").daily(sc.dir, os.time())
    if not rel then failed(T("Não deu para criar a nota do dia: ") .. tostring(created_or_err)); return nil end
    if created_or_err == true then
        pcall(function() require("repouso_plugins").invalidate() end)
        if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
    end
    return Panels.showNote(plugin, rel, { back = back })
end

--- 7.2: the note's headings: tap opens the note at the heading's page.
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
    if #items == 0 then items[1] = text(T("Esta nota não tem títulos (#)."), regular(0.026), c.muted, w) end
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

--- 7.23: "Ligar a uma nota": picks another note from a list and puts the
--- [[ ]] link at the end of this one, without typing anything.
local last_link -- { path, before, after }: only the last one, in memory only
function Panels.linkUndo(sc, rel, run)
    local path = sc.dir .. "/" .. rel
    local l = last_link
    if not l or l.path ~= path then return false end
    local VN = require("repouso_vaultnotes")
    if VN.read(sc.dir, rel) ~= l.after then last_link = nil; return false end -- the note changed afterwards
    if not run then return true end
    last_link = nil
    local ok, err = VN.writeFile(path, l.before)
    if ok then toast(T("Ligação desfeita")) else failed(T("Não deu para salvar: ") .. tostring(err)) end
    return ok and true or false
end

--- The index notes, minus those in `skip`: newest first or by name.
local function allNotes(files, skip, by_name)
    local Nav, VN, all = require("repouso_vaultnav"), require("repouso_vaultnotes"), {}
    for r, e in pairs(files or {}) do
        if not (skip and skip[r]) and r:lower():match("%.md$") then
            all[#all + 1] = { rel = r, name = VN.shown(Nav.title(r)), mtime = e.mtime or 0 }
        end
    end
    table.sort(all, function(a, b)
        if by_name and a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        if not by_name and a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return a.rel < b.rel
    end)
    return all
end

--- 7.23: "Todas ›" in Locais (7.28: and loose drawings at the end): Notes page only shows the first ones.
function Panels.showLocalNotes(plugin, page)
    local sc = require("repouso_vaultnotes").scope(plugin)
    if not (sc and sc.is_local) then return nil end
    local c, w, popup, items, pins = colors(plugin), Popup.contentWidth(), nil, {}, {}
    local by_name = plugin:getSetting("notes_sort") == "name"
    local all = allNotes(require("repouso_vaultnav").index(sc.dir, os.time()), nil, by_name)
    for _, r in ipairs(plugin:getSetting("notes_pinned") or {}) do pins[r] = true end
    local function here()
        local at = popup and popup.page
        return function() Panels.showLocalNotes(plugin, at) end
    end
    for i, n in ipairs(all) do
        items[i] = noteRow(w, c, pins[n.rel] and "pin" or "·", n, function()
            local back = here()
            UIManager:close(popup)
            Panels.showNote(plugin, n.rel, { back = back })
        end, true)
    end
    drawings(plugin, w, c, items, function() UIManager:close(popup) end)
    if #items == 0 then items[1] = text(T("Nenhuma nota ainda. Toque em + Nota."), regular(0.026), c.muted, w) end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{ title = T("Notas"), subtitle = #all == 1 and T("1 nota") or string.format(T("%d notas"), #all),
        colors = c, fixed = true, pages = pages, page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        -- 7.24: the same buttons as the Vault
        buttons = {
            { text = T("Buscar"), close = true, callback = function() Panels.vaultSearch(plugin, here()) end },
            { text = T("+ Nota"), close = true, callback = function() Panels.noteNew(plugin, nil, here()) end },
            { text = by_name and T("por nome ⇅") or T("recentes ⇅"), close = true, callback = function()
                plugin:setSetting("notes_sort", by_name and "recent" or "name")
                Panels.showLocalNotes(plugin)
            end },
        } }
    UIManager:show(popup)
    return popup
end

--- `back` opens Links again, already with the result.
function Panels.noteLinkPick(plugin, rel, back)
    local sc = noteScope(plugin)
    if not sc then return nil end
    local Nav, VN = require("repouso_vaultnav"), require("repouso_vaultnotes")
    local files = Nav.index(sc.dir, os.time())
    local linked = { [rel] = true }
    for _, l in ipairs(Nav.links(VN.read(sc.dir, rel) or "")) do
        local t = Nav.resolve(files, l.target, rel)
        if t then linked[t] = true end
    end
    local all = allNotes(files, linked)
    local c, w, popup = colors(plugin), Popup.contentWidth(), nil
    local items = {}
    for i = 1, math.min(#all, Panels.LINK_PICK) do
        local n = all[i]
        items[i] = noteRow(w, c, "+", n, function()
            UIManager:close(popup)
            -- the name is enough, if it leads to this note; otherwise, with the folder
            local target = Nav.title(n.rel)
            if Nav.resolve(files, target, rel) ~= n.rel then target = n.rel:gsub("%.[mM][dD]$", "") end
            local before = VN.editable(sc.dir, rel) and VN.read(sc.dir, rel) or nil
            local ok, err = VN.append(sc.dir, rel, "[[" .. target .. "]]")
            last_link = ok and before
                and { path = sc.dir .. "/" .. rel, before = before, after = VN.read(sc.dir, rel) } or nil
            if not ok then failed(T("Não deu para salvar: ") .. tostring(err))
            elseif plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
            back()
        end)
    end
    if #items == 0 then items[1] = text(T("Não há outra nota para ligar."), regular(0.026), c.muted, w) end
    popup = Popup:new{
        title = T("Ligar a uma nota"),
        subtitle = #all > #items and string.format(T("as %d mais recentes"), #items) or VN.shown(Nav.title(rel)),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = { { text = T("‹ Voltar"), close = true, callback = back } },
    }
    UIManager:show(popup)
    return popup
end
Panels.LINK_PICK = 60

--- 7.2: the note's [[ ]] links and, if asked, the notes that point to
--- it. Tap opens the linked note ("‹ Voltar" returns here).
function Panels.noteLinks(plugin, rel, reopen, backs)
    local sc = noteScope(plugin)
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
    -- 7.3: with the index up to date, the ones pointing here already appear
    if not backs then
        pcall(function()
            local Index = require("repouso_vaultindex")
            Panels.vaultIndexReady(plugin, sc, rel) -- within 1 s; the rest later, incrementally
            if Index.fresh(sc.dir, files) then backs = { list = Nav.backlinks(sc.dir, files, rel), cut = false } end
        end)
    end
    local items = {}
    local links = Nav.links(VN.read(sc.dir, rel) or "")
    items[#items + 1] = { widget = sectionLabel(T("ESTA NOTA LEVA A"), w, c), keep_with_next = true }
    for _, l in ipairs(links) do
        local target = Nav.resolve(files, l.target, rel)
        if target then
            items[#items + 1] = Panels.vaultRow(
                w,
                c,
                "›",
                l.label,
                Nav.parent(target) ~= "" and Nav.parent(target) or nil,
                open(target)
            )
        else
            items[#items + 1] = Panels.vaultRow(w, c, "·", l.label,
                sc.is_local and T("apagada ou com outro nome") or T("não está no Kindle"), nil, true)
        end
    end
    if #links == 0 then items[#items + 1] = text(T("Nenhuma nota ainda. Toque em + Ligação."), regular(0.026), c.muted, w) end
    items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
    items[#items + 1] = { widget = sectionLabel(T("LEVAM A ESTA NOTA"), w, c), keep_with_next = true }
    if backs then
        for _, b in ipairs(backs.list) do
            items[#items + 1] = noteRow(w, c, "‹", b, open(b.rel), true)
        end
        if #backs.list == 0 then
            items[#items + 1] = text(T("Nenhuma nota ainda."), regular(0.026), c.muted, w)
        end
        if backs.cut then
            items[#items + 1] = text(T("Parou no limite: pode haver outras."), regular(0.022), c.muted, w)
        end
    else
        items[#items + 1] = Panels.vaultRow(w, c, "›", T("Procurar as notas que levam a esta"),
            T("lê as notas: pode levar alguns segundos"), function()
                UIManager:close(popup)
                local list, cut = Nav.backlinks(sc.dir, files, rel)
                Panels.noteLinks(plugin, rel, reopen, { list = list, cut = cut })
            end)
    end
    local buttons = { -- 7.24: "‹ Voltar" is always the first on the left
        { text = T("‹ Voltar"), close = true, callback = function() reopen() end },
        { text = T("+ Ligação"), close = true, callback = function() Panels.noteLinkPick(plugin, rel, again) end },
    }
    -- 7.23: the last link created can still be undone
    if Panels.linkUndo(sc, rel) then
        buttons[3] = { text = T("Desfazer"), close = true, callback = function()
            Panels.linkUndo(sc, rel, true)
            if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
            Panels.noteLinks(plugin, rel, reopen)
        end }
    end
    popup = Popup:new{
        title = T("Ligações"),
        subtitle = VN.shown(Nav.title(rel)),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end


---------------------------------------------------------------------------
-- 7.3: link and tag index


--- The link index ready to query: reads what changed, up to a
--- little now (`first` before the others); the rest is left for later,
--- incrementally. Returns Index, the copy's notes and how many remain to read.
local function indexReady(plugin, sc, first)
    local Index = require("repouso_vaultindex")
    local Nav = require("repouso_vaultnav")
    Index.load(Index.pathFor(plugin, sc.is_local))
    local files = Nav.index(sc.dir)
    local left = 0
    if not Index.fresh(sc.dir, files) then
        local res = Index.update(sc.dir, files, { first = first, max_files = 200, max_secs = 1.0 })
        left = res.pending
        if left > 0 then pcall(Panels.vaultIndexRefresh, plugin, sc) end
    end
    return Index, files, left
end
Panels.vaultIndexReady = indexReady

--- Updates the link index in the background, if it fell behind
--- (never with the Kindle locked or with a book open).
function Panels.vaultIndexRefresh(plugin, sc)
    sc = sc or require("repouso_vaultnotes").scope(plugin, { vault = true })
    if not sc then return false end
    local Index = require("repouso_vaultindex")
    return Index.refresh(plugin, sc.dir, Index.pathFor(plugin, sc.is_local))
end

--- The notes' tags (#), with how many notes each has (nested
--- ones, like a/b, indented below the outer one). Tap shows the notes.
function Panels.vaultTags(plugin, back, page)
    local sc = scope(plugin)
    if not sc then return nil end
    local Index, _, left = indexReady(plugin, sc)
    local tags = Index.tags()
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function again() Panels.vaultTags(plugin, back, popup and popup.page) end
    local items = {}
    for _, t in ipairs(tags) do
        local _, level = t.tag:gsub("/", "")
        local name = t.tag:match("([^/]+)$") or t.tag
        items[#items + 1] = Panels.vaultRow(w, c, "#", string.rep("   ", math.min(level, 4)) .. name,
            t.count == 1 and T("1 nota") or string.format(T("%d notas"), t.count), function()
                UIManager:close(popup)
                Panels.vaultTagNotes(plugin, t.tag, again)
            end)
    end
    if #tags == 0 then items[1] = text(T("Nenhuma etiqueta (#) nas notas do Kindle."), regular(0.026), c.muted, w) end
    if left > 0 then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        items[#items + 1] =
            text(T("Ainda lendo as notas: volte daqui a pouco para ver todas."), regular(0.022), c.muted, w)
    end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{
        title = T("Etiquetas"),
        subtitle = #tags == 1 and T("1 etiqueta") or string.format(T("%d etiquetas"), #tags),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        -- 7.3: no "Fechar" (there is the ×); "‹ Voltar" stays, it navigates
        buttons = back and { { text = T("‹ Voltar"), close = true, callback = function() back() end } } or {},
    }
    UIManager:show(popup)
    return popup
end

--- The notes with a tag (or one nested in it: #a catches #a/b).
function Panels.vaultTagNotes(plugin, tag, back, page)
    local sc = scope(plugin)
    if not sc then return nil end
    local Index, files = indexReady(plugin, sc)
    local Nav = require("repouso_vaultnav")
    local rels = Index.notesWithTag(tag)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function again() Panels.vaultTagNotes(plugin, tag, back, popup and popup.page) end
    local items = {}
    for _, r in ipairs(rels) do
        local e = files[r] or {}
        local n = { rel = r, name = Nav.title(r), mtime = e.mtime or 0 }
        items[#items + 1] = noteRow(w, c, "·", n, function()
            UIManager:close(popup)
            Panels.showNote(plugin, r, { back = again })
        end)
    end
    if #items == 0 then items[1] = text(T("Nenhuma nota com esta etiqueta."), regular(0.026), c.muted, w) end
    local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{
        title = "#" .. tostring(tag),
        subtitle = #rels == 1 and T("1 nota") or string.format(T("%d notas"), #rels),
        colors = c,
        fixed = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(page) or 1)),
        buttons = { { text = T("‹ Voltar"), close = true, callback = function() if back then back() end end } },
    }
    UIManager:show(popup)
    return popup
end

end
