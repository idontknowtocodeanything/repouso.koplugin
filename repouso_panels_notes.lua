--[[--
6.6.1: janelas das anotações do Obsidian (página Notas do painel): ver a
nota, anotar (uma linha com a hora no fim, embaixo do título do dia), criar uma nota e editar.
Gravar é sempre inteiro ou nada (repouso_vaultnotes.lua); com o Wi-Fi
ligado, a sincronização com o servidor roda logo depois, em segundo plano.
Carregado por repouso_panels.lua: require("repouso_panels_notes")(Panels, P).
]]
return function(Panels, P)
local Popup = P.Popup
local T = P.T
local UIManager = P.UIManager
local VerticalSpan = P.VerticalSpan
local Size = P.Size
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local bold = P.bold
local text = P.text

local function toast(msg)
    pcall(function() Popup.toast(msg) end)
end

local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

--- 7.0.6: Markdown desenhado (repouso_markdown.lua): títulos maiores, listas
--- com recuo e marcador à parte, caixas de seleção, citações e avisos com
--- filete, código em fonte fixa, linhas e tabelas simples. `md` é o texto
--- sem as propriedades. Um item por bloco (a paginação corta entre eles).
function Panels.markdownItems(w, c, md, opts)
    opts = opts or {}
    local Markdown = require("repouso_markdown")
    local blocks = Markdown.blocks(md)
    local HorizontalGroup, HorizontalSpan = P.HorizontalGroup, P.HorizontalSpan
    local LineWidget, Geom = P.LineWidget, P.Geom
    local base = opts.size or 0.027
    local tf, sf = regular(base), regular(base * 0.92)
    local H = { bold(base * 1.3), bold(base * 1.15), bold(base * 1.05) }
    local unit = math.floor(tf.size * 1.2 + 0.5)
    local function mono()
        local ok, f = pcall(function() return require("ui/font"):getFace("infont", (sf.orig_size or sf.size)) end)
        return ok and f or sf
    end
    local function span(h) return VerticalSpan:new{ width = h } end
    local items = {}
    local function listRow(marker, t, indent, color, done)
        local left = indent * unit
        local mw = unit + math.floor(unit / 2)
        local body = cappedBox(t, tf, math.max(unit * 4, w - left - mw), done and c.muted or color or c.text, c.bg, 30)
        local row = HorizontalGroup:new{ align = "top" }
        if left > 0 then row[#row + 1] = HorizontalSpan:new{ width = left } end
        row[#row + 1] = cappedBox(marker, tf, mw, done and c.muted or c.text, c.bg, 1)
        row[#row + 1] = body
        return row
    end
    local prev
    for i, b in ipairs(blocks) do
        local k = b.kind
        -- respiro entre tipos diferentes (listas e linhas de tabela ficam juntas)
        if i > 1 and (k ~= prev or k == "p" or k == "quote" or k == "code") then
            items[#items + 1] = span(k == "h" and Size.span.vertical_large * 2 or Size.span.vertical_default)
        end
        prev = k
        if k == "h" then
            items[#items + 1] = { widget = cappedBox(b.text, H[math.min(b.level, 3)], w, b.level > 3 and c.muted or c.text, c.bg, 4), keep_with_next = true }
        elseif k == "p" then
            -- parágrafo longo em pedaços: a paginação corta entre eles
            local para = b.text
            while #para > 700 do
                local cut = para:find("%s", 600) or #para
                items[#items + 1] = cappedBox(para:sub(1, cut), b.strong and bold(base) or tf, w, c.text, c.bg, 30)
                para = para:sub(cut + 1)
            end
            if para:match("%S") then
                items[#items + 1] = cappedBox(para, b.strong and bold(base) or tf, w, c.text, c.bg, 30)
            end
        elseif k == "li" then
            items[#items + 1] = listRow(b.bullet, b.text, b.indent)
        elseif k == "task" then
            items[#items + 1] = listRow(b.done and "✓" or "○", b.text, b.indent, nil, b.done)
        elseif k == "quote" then
            local t = b.title and ((b.text ~= "" and (b.title .. "\n" .. b.text)) or b.title) or b.text
            items[#items + 1] = Panels.quoteBlock(t, sf, w, c, 20, b.title and c.text or c.muted)
        elseif k == "code" then
            local lines, chunk = {}, {}
            for l in (b.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
            for j, l in ipairs(lines) do
                chunk[#chunk + 1] = l
                if #chunk == 15 or j == #lines then
                    items[#items + 1] = cappedBox(table.concat(chunk, "\n"):match("%S") and table.concat(chunk, "\n") or " ", mono(), w, c.muted, c.bg, 20)
                    chunk = {}
                end
            end
        elseif k == "rule" then
            items[#items + 1] = LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line }
        elseif k == "row" then
            items[#items + 1] = cappedBox(table.concat(b.cells, "  ·  "), b.header and bold(base * 0.92) or sf, w, c.text, c.bg, 6)
        end
    end
    if #items == 0 and opts.empty ~= false then
        items[1] = text(opts.empty or T("A nota está vazia."), regular(0.024), c.muted, w)
    end
    return items
end

--- Itens da janela da nota (os blocos do texto, títulos em negrito).
function Panels.noteItems(w, c, blocks)
    local items = {}
    local tf, hf = regular(0.027), bold(0.027)
    for i, b in ipairs(blocks or {}) do
        if b.heading and i > 1 then items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
        items[#items + 1] = cappedBox(b.text, b.heading and hf or tf, w, c.text, c.bg, 30)
    end
    if #items == 0 then
        items[1] = text(T("A nota está vazia."), regular(0.024), c.muted, w)
    end
    return items
end

--- Janela de uma nota. Devolve o popup (ou nil).
function Panels.showNote(plugin, rel)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return nil end
    local body = VN.read(sc.dir, rel)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local lfs = require("libs/libkoreader-lfs")
    local mt = lfs.attributes(sc.dir .. "/" .. rel, "modification")
    local sub = mt and string.format(T("alterada %s"), os.date("%d/%m %H:%M", mt)) or T("ainda não está no Kindle")
    -- o teclado do KOReader fica por baixo de uma janela modal: a nota fecha
    -- antes e volta (já com a mudança) quando a caixa de texto fecha
    local function back() Panels.showNote(plugin, rel) end
    local buttons = {
        { text = T("Anotar"), close = true, callback = function() Panels.noteAppend(plugin, rel, back) end },
    }
    if body and VN.editable(sc.dir, rel) then
        buttons[#buttons + 1] = { text = T("Editar"), close = true, callback = function() Panels.noteEdit(plugin, rel, back) end }
    end
    -- 7.0.4: excluir (com confirmação)
    if body then
        buttons[#buttons + 1] = { text = T("Excluir"), close = true, callback = function() Panels.noteDelete(plugin, rel, back) end }
    end
    buttons[#buttons + 1] = { text = T("Fechar"), close = true, callback = function() end }
    local pages = Popup.paginate(Panels.markdownItems(w, c, VN.body(body or "")), Popup.fixedBodyHeight(), w, true)
    local popup = Popup:new{
        title = VN.title(rel),
        subtitle = sub,
        colors = c,
        fixed = true,
        pages = pages,
        page = #pages, -- abre na última página: as anotações mais recentes ficam no fim
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end

--- Depois de gravar: atualiza o painel e sincroniza com o servidor (se der).
local function changed(plugin)
    pcall(function() require("repouso_plugins").invalidate() end)
    if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
end

--- Fecha a caixa de texto. O toque repetido de quem fechou não cai no
--- painel (Popup.markClosed); `back` (se houver) reabre a janela de onde veio.
local function closeDialog(dialog, back)
    UIManager:close(dialog)
    pcall(Popup.markClosed, "caixa de texto")
    if back then pcall(back) end
end

--- O fim da nota (as últimas linhas com texto), para lembrar onde parou.
function Panels.noteContext(VN, body, n)
    local blocks = VN.blocks(body or "")
    if #blocks == 0 then return T("A nota está vazia: esta será a primeira anotação.") end
    local out = {}
    for i = math.max(1, #blocks - (n or 5) + 1), #blocks do
        local t = blocks[i].text
        if #t > 160 then t = t:sub(1, 160):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
        out[#out + 1] = t
    end
    return table.concat(out, "\n")
end

--- "Anotar": uma linha com a hora no fim da nota, embaixo do título do dia
--- (cria a nota se faltar).
--- `back`: reabre a janela de onde veio (salvando ou cancelando).
function Panels.noteAppend(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    -- 6.6.2: a tela inteira, como a de Editar, com o fim da nota em cima
    dialog = InputDialog:new{
        title = string.format(T("Anotar em %s"), VN.title(rel)),
        description = Panels.noteContext(VN, VN.read(sc.dir, rel)),
        input = "",
        input_hint = T("o que você quer guardar (a hora entra sozinha)"),
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        buttons = {{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog, back) end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local v = dialog:getInputText() or ""
                local ok, err = true, nil
                if v:match("%S") then ok, err = VN.append(sc.dir, rel, v) end
                if not ok then failed(T("Não deu para gravar a anotação: ") .. tostring(err)); return end
                closeDialog(dialog, back)
                if v:match("%S") then
                    toast(T("Anotado"))
                    changed(plugin)
                end
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
end

--- "+ Nova nota": pede o título e cria a nota na pasta (e abre a nota).
function Panels.noteNew(plugin)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = T("Nova nota"),
        input = "",
        input_hint = T("título da nota"),
        buttons = {{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog) end },
            { text = T("Criar"), is_enter_default = true, callback = function()
                local v = dialog:getInputText() or ""
                local rel, err = VN.create(sc.dir, v)
                if not rel then failed(T("Não deu para criar a nota: ") .. tostring(err)); return end
                closeDialog(dialog)
                changed(plugin)
                Panels.showNote(plugin, rel)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
end

--- 7.0.4: "Excluir": pergunta antes; a nota sai do Kindle e, com servidor,
--- de lá na próxima sincronização (se não mudou lá nesse meio-tempo).
--- `back`: reabre a nota se você desistir.
function Panels.noteDelete(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    local msg = string.format(T("Excluir a nota \"%s\"?"), VN.title(rel)) .. "\n\n"
        .. (sc.cloud and T("Ela sai do Kindle agora e do servidor na próxima sincronização. Se ela mudar no Obsidian antes disso, a versão de lá volta.")
            or T("Ela sai do Kindle."))
    if sc.note == rel then
        msg = msg .. "\n" .. T("É a nota das anotações: a próxima anotação cria outra, vazia.")
    end
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = msg,
        ok_text = T("Excluir"),
        cancel_text = T("Cancelar"),
        ok_callback = function()
            local ok, err = VN.remove(sc.dir, rel, sc.cloud and plugin:vaultDeletesPath() or nil)
            if not ok then failed(T("Não deu para excluir a nota: ") .. tostring(err)); return end
            toast(T("Nota excluída"))
            changed(plugin)
        end,
        cancel_callback = function() if back then pcall(back) end end,
    })
end

--- "Editar": a nota inteira no teclado (só notas pequenas).
function Panels.noteEdit(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    if not VN.editable(sc.dir, rel) then
        failed(T("Esta nota é grande demais para editar no Kindle. Use Anotar para acrescentar no fim."))
        if back then back() end
        return
    end
    local current = VN.read(sc.dir, rel) or ""
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = VN.title(rel),
        input = current,
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        buttons = {{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog, back) end },
            -- 7.0.4: excluir a nota daqui também (o toque no texto abre esta tela)
            { text = T("Excluir"), callback = function()
                closeDialog(dialog)
                Panels.noteDelete(plugin, rel, back)
            end },
            { text = T("Salvar"), callback = function()
                local v = dialog:getInputText() or ""
                if v == current then closeDialog(dialog, back); return end
                local ok, err = VN.save(sc.dir, rel, v)
                if not ok then failed(T("Não deu para gravar a nota: ") .. tostring(err)); return end
                current = nil
                closeDialog(dialog, back)
                toast(T("Nota salva"))
                changed(plugin)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
end

end
