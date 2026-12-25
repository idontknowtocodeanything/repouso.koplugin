--[[--
6.6.1: janelas das anotações do Obsidian (página Notas do painel): ver a
nota, anotar (o texto no fim), criar uma nota e editar.
Gravar é sempre inteiro ou nada (repouso_vaultnotes.lua); com o Wi-Fi
ligado, a sincronização com o servidor roda logo depois, em segundo plano.
Carregado por repouso_panels.lua: require("repouso_panels_notes")(Panels, P).
]]
return function(Panels, P)
local Popup = P.Popup
local T = P.T
local UIManager = P.UIManager
local Safe = require("repouso_safe")
local VerticalSpan = P.VerticalSpan
local Size = P.Size
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local bold = P.bold
local text = P.text

local function toast(msg)
    pcall(function() Popup.brief(msg) end)
end

local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

--- 7.24: onde passa o sublinhado de uma TextBoxWidget: { {x, y, w} }, um traço
--- por linha do texto. `ranges`: { {primeira, última letra} }.
function Panels.underlineSpans(tb, ranges)
    local out = {}
    local lines, lh = tb.vertical_string_list, tb.line_height_px
    local gap = math.max(2, math.floor(tb.face.size * 0.12 + 0.5))
    for ln = 1, math.min(#lines, tb.lines_per_page or #lines) do
        local line = lines[ln]
        local last = line.end_offset or (lines[ln + 1] and lines[ln + 1].offset - 1) or #tb.charlist
        for _, r in ipairs(ranges) do
            local a, b = math.max(r[1], line.offset), math.min(r[2], last)
            local x0, x1
            if tb.use_xtext then
                if a <= b then tb:_shapeLine(line) end
                for _, g in ipairs(a <= b and line.xglyphs or {}) do
                    if g.is_cluster_start and g.text_index >= a and g.text_index <= b then
                        x0, x1 = math.min(x0 or g.x0, g.x0), math.max(x1 or g.x1, g.x1)
                    end
                end
            elseif a <= b then
                x0 = tb:_getXYForCharPos(a)
                x1 = tb:_getXYForCharPos(b) + (tb.char_width[tb.charlist[b]] or 0)
            end
            if x0 and x1 > x0 then
                out[#out + 1] = { x = x0, y = (ln - 1) * lh + tb:getBaseline() + gap, w = math.min(x1, tb.width) - x0 }
            end
        end
    end
    return out
end

--- Sublinha as ligações com uma linha só, contínua. (Antes, U+0332 depois de
--- cada letra: a fonte emendava traços de larguras diferentes, uns por cima
--- dos outros, e a linha saía falhada e dobrada.)
function Panels.underline(tb, ranges, color)
    if not (ranges and tb.paintTo) then return tb end
    local paint, spans = tb.paintTo, nil
    tb.paintTo = function(self, bb, x, y)
        paint(self, bb, x, y)
        if not spans then
            local ok, r = pcall(Panels.underlineSpans, self, ranges)
            spans = ok and r or {}
        end
        for _, l in ipairs(spans) do bb:paintRect(x + l.x, y + l.y, l.w, math.max(1, Size.line.thin or 1), color) end
    end
    return tb
end

--- 7.0.6: Markdown desenhado (repouso_markdown.lua): títulos maiores, listas
--- com recuo e marcador à parte, caixas de seleção, citações e avisos com
--- filete, código em fonte fixa, linhas e tabelas simples. `md` é o texto
--- sem as propriedades. Um item por bloco (a paginação corta entre eles).
function Panels.markdownItems(w, c, md, opts)
    opts = opts or {}
    local Markdown = require("repouso_markdown")
    local blocks = Markdown.blocks(md, { underline = opts.on_link and true or nil }) -- 7.5.1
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
    -- 7.3.6: nenhum bloco mais alto que a página da janela. Um parágrafo
    -- longo (comum no Obsidian) passava da altura do corpo, a janela saía da
    -- tela e os botões de baixo (Mais…) ficavam fora do lugar do toque.
    local line_h = math.floor((1 + 0.3) * tf.size + 0.5)
    local page_h = opts.max_h or (P.Popup and P.Popup.fixedBodyHeight and P.Popup.fixedBodyHeight()) or line_h * 20
    local max_lines = math.max(3, math.min(30, math.floor(page_h / line_h) - 1))
    -- 7.4.1: corta em pedaços de ~700 bytes ANTES de medir. A 7.3.6 media o
    -- parágrafo inteiro a cada passo (uma TextBoxWidget do texto todo), e um
    -- parágrafo enorme esgotava a memória do Kindle até ele reiniciar.
    local CHUNK = 700
    local function chunks(t)
        local out, i, n = {}, 1, #t
        while i <= n do
            if n - i + 1 <= CHUNK + 200 then out[#out + 1] = t:sub(i); break end
            local cut = t:find("%s", i + CHUNK - 100)
            if not cut or cut > i + CHUNK + 200 then
                cut = i + CHUNK - 1
                while cut > i and (t:byte(cut + 1) or 0) >= 0x80 and (t:byte(cut + 1) or 0) < 0xC0 do cut = cut - 1 end
            end
            out[#out + 1] = t:sub(i, cut)
            i = cut + 1
        end
        return out
    end
    local function fitText(t, face)
        local TB = P.TextBoxWidget
        local limit = max_lines * line_h
        while t and t:match("%S") do
            local probe = TB
                and #t >= 80
                and TB:new{ text = t, face = face, width = w, bgcolor = c.bg, fgcolor = c.text }
            local h = probe and probe:getSize().h or 0
            if probe and probe.free then probe:free() end
            if h <= limit or #t < 80 then
                items[#items + 1] = cappedBox(t, face, w, c.text, c.bg, max_lines)
                return
            end
            -- corta numa fração que caiba (com folga), sempre num espaço
            local n = math.max(60, math.floor(#t * limit / h * 0.85))
            local cut = t:find("%s", n) or #t
            if cut >= #t then cut = (t:sub(1, n):match(".*()%s") or n) end
            while cut > 1 and (t:byte(cut + 1) or 0) >= 0x80 and (t:byte(cut + 1) or 0) < 0xC0 do cut = cut - 1 end
            items[#items + 1] = cappedBox(t:sub(1, cut), face, w, c.text, c.bg, max_lines)
            t = t:sub(cut + 1)
        end
    end
    local function listRow(marker, t, indent, color, done, under)
        local left = indent * unit
        local mw = unit + math.floor(unit / 2)
        local body = cappedBox(
            t,
            tf,
            math.max(unit * 4, w - left - mw),
            done and c.muted or color or c.text,
            c.bg,
            max_lines
        )
        Panels.underline(body, under, done and c.muted or color or c.text)
        local row = HorizontalGroup:new{ align = "top" }
        if left > 0 then row[#row + 1] = HorizontalSpan:new{ width = left } end
        row[#row + 1] = cappedBox(marker, tf, mw, done and c.muted or c.text, c.bg, 1)
        row[#row + 1] = body
        return row
    end
    -- 7.5: trecho com uma ligação [[ ]]: o toque abre a nota
    local function linked(widget, b)
        if not (opts.on_link and b.link) then return widget end
        local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, widget }
        box.tap_callback = function() opts.on_link(b.link) end
        box.exact_tap = true
        return box
    end
    -- 7.23: a folha à mão da nota: o desenho; o toque abre a folha
    local hands = 0
    local function handItem(id, more)
        local HT = require("repouso_handtext")
        hands = hands + 1
        local img = opts.plugin and hands <= HT.MAX_SHOWN and HT.widget(opts.plugin, id, w, page_h, c.dark)
        if img then -- 7.26.1: na página do texto que vem antes, no espaço que sobra (o rodapé cresce com 2 páginas)
            local h, least = img:getSize().h, require("repouso_view").NOTE_HAND_MIN
            local function room(max, many)
                local pages = Popup.paginate(items, max, w, many)
                for _, it in ipairs(pages[#pages]) do max = max - it:getSize().h end
                return max, #pages
            end
            local left, n = room(page_h, true)
            if n > 1 or more or left < h * least then
                left = room(page_h - Popup.footerHeight(2) + Popup.footerHeight(1), true)
            end
            if h > left and left >= h * least then
                img = HT.widget(opts.plugin, id, w, left, c.dark) or img
            end
        end
        local tap = opts.on_hand and function() opts.on_hand(id) end
        local pad = 0
        if not img then
            img = cappedBox((tap and "› " or "") .. T("Nota à mão"), tf, w, c.muted, c.bg, 1)
            pad = tap and math.max(0, math.ceil((require("repouso_style").touchMin() - img:getSize().h) / 2)) or 0
        end
        local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, padding_top = pad,
            padding_bottom = pad, background = c.bg, img }
        if tap then box.tap_callback, box.exact_tap = tap, true end
        return box
    end
    local prev
    for i, b in ipairs(blocks) do
        local k = b.kind
        -- respiro entre tipos diferentes (listas e linhas de tabela ficam juntas)
        if i > 1 and (k ~= prev or k == "p" or k == "quote" or k == "code" or k == "hand") then
            items[#items + 1] = span(k == "h" and Size.span.vertical_large * 2 or Size.span.vertical_default)
        end
        prev = k
        if k == "h" then
            local hw = cappedBox(b.text, H[math.min(b.level, 3)], w, b.level > 3 and c.muted or c.text, c.bg, 4)
            -- 7.2: os títulos, para a lista "Títulos" achar a página de cada um
            if opts.heads then opts.heads[#opts.heads + 1] = { text = b.text, level = b.level, widget = hw } end
            items[#items + 1] = { widget = hw, keep_with_next = true }
        elseif k == "p" then
            -- parágrafo longo em pedaços: a paginação corta entre eles
            if b.text:match("%S") then
                local face = b.strong and bold(base) or tf
                for _, part in ipairs(chunks(b.text)) do fitText(part, face) end
                if b.link and opts.on_link then
                    Panels.underline(items[#items], b.under, c.text)
                    items[#items] = linked(items[#items], b)
                end
            end
        elseif k == "li" then
            items[#items + 1] = linked(
                listRow((b.link and opts.on_link and b.bullet == "•") and "›" or b.bullet, b.text, b.indent, nil, nil,
                    b.under),
                b
            )
        elseif k == "task" then
            local row = listRow(b.done and "✓" or "○", b.text, b.indent, nil, b.done, b.under)
            -- 7.2: o toque na caixa marca ou desmarca (grava na nota)
            if opts.on_task and b.line then
                -- 7.6.9: a altura de um alvo de toque, com o texto no meio
                local tall = require("repouso_style").touchMin()
                local rh = row:getSize().h
                local pad = rh < tall and math.floor((tall - rh) / 2) or 0
                local box = P.FrameContainer:new{ bordersize = 0, margin = 0, padding = 0,
                    padding_top = pad, padding_bottom = pad, background = c.bg, row }
                box.tap_callback = function() opts.on_task(b) end
                row = box
            end
            items[#items + 1] = row
        elseif k == "quote" then
            local t = b.title and ((b.text ~= "" and (b.title .. "\n" .. b.text)) or b.title) or b.text
            items[#items + 1] = Panels.quoteBlock(t, sf, w, c, max_lines, b.title and c.text or c.muted)
        elseif k == "code" then
            local lines, chunk = {}, {}
            for l in (b.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
            for j, l in ipairs(lines) do
                chunk[#chunk + 1] = l
                if #chunk == 15 or j == #lines then
                    items[#items + 1] = cappedBox(
                        table.concat(chunk, "\n"):match("%S") and table.concat(chunk, "\n") or " ",
                        mono(),
                        w,
                        c.muted,
                        c.bg,
                        max_lines
                    )
                    chunk = {}
                end
            end
        elseif k == "hand" then
            items[#items + 1] = handItem(b.id, i < #blocks)
        elseif k == "rule" then
            items[#items + 1] = LineWidget:new{ dimen = Geom:new{ w = w, h = Size.line.thin }, background = c.line }
        elseif k == "row" then
            local cells = cappedBox(table.concat(b.cells, "  ·  "), b.header and bold(base * 0.92) or sf, w, c.text, c.bg, 6)
            Panels.underline(cells, b.under, c.text)
            items[#items + 1] = linked(cells, b)
        end
    end
    if #items == 0 and opts.empty ~= false then
        items[1] = text(opts.empty or T("A nota está vazia."), regular(0.024), c.muted, w)
    end
    return items
end

--- Em que página de `pages` está cada título (`heads` de markdownItems).
function Panels.headPages(heads, pages)
    local out = {}
    for _, h in ipairs(heads or {}) do
        local pg = 1
        for i, page in ipairs(pages or {}) do
            local hit = false
            for _, wd in ipairs(page) do if wd == h.widget then hit = true; break end end
            if hit then pg = i; break end
        end
        out[#out + 1] = { text = h.text, level = h.level, page = pg }
    end
    return out
end

--- 7.5: um arquivo da cópia pelo nome ("Tarefas.base" ou "pasta/Tarefas.base").
function Panels.findFile(files, target)
    local t = tostring(target or ""):gsub("^/+", ""):lower()
    if t == "" then return nil end
    local best
    for r in pairs(files or {}) do
        local l = r:lower()
        if l == t then return r end
        if l:sub(-(#t + 1)) == "/" .. t and (not best or #r < #best) then best = r end
    end
    return best
end

--- 7.5: um .base (Obsidian Bases) em tela cheia: a vista em linhas (tabela)
--- ou cartões; o toque abre a nota; "Vista" troca entre as do arquivo.
function Panels.showBase(plugin, rel, opts)
    opts = type(opts) == "table" and opts or {}
    local VN = require("repouso_vaultnotes")
    local Nav = require("repouso_vaultnav")
    local Q = require("repouso_query")
    local sc = VN.scope(plugin)
    if not sc then return nil end
    local src = VN.read(sc.dir, rel)
    if not src then failed(T("Esse arquivo não está no Kindle.")); return nil end
    local parsed = Q.parseBase(src)
    local vi = math.max(1, math.min(#parsed.views, tonumber(opts.view) or 1))
    local okR, res = pcall(Q.runBase, parsed, vi, sc.dir, Nav.index(sc.dir), nil)
    if not okR then failed(T("Não deu para montar a vista: ") .. tostring(res)); return nil end
    local c = colors(plugin)
    local w = Popup.contentWidth(true)
    local page_h = Popup.fixedBodyHeight(0, true)
    local popup
    local function again(page) Panels.showBase(plugin, rel, { back = opts.back, view = vi, page = page }) end
    local function open(r) return function()
        local page = popup and popup.page
        if popup then UIManager:close(popup) end
        Panels.showNote(plugin, r, { back = function() again(page) end })
    end end
    local items = {}
    for _, r in ipairs(res.rows) do
        local bits = {}
        for i, v in ipairs(r.cells) do
            if v ~= "" then bits[#bits + 1] = (res.cols[i] and (res.cols[i] .. ": ") or "") .. v end
        end
        local row = Panels.vaultRow(w - (res.kind == "cards" and Size.padding.default * 2 + 2 or 0), c, "›", r.name,
            table.concat(bits, " · "), open(r.rel))
        if res.kind == "cards" then
            local card = P.FrameContainer:new{
                bordersize = Size.border.thin,
                color = c.line,
                radius = Size.radius and Size.radius.window or 0,
                padding = Size.padding.small,
                margin = 0,
                background = c.bg,
                row,
            }
            card.tap_callback = row.tap_callback
            items[#items + 1] = card
            items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_default }
        else
            items[#items + 1] = row
        end
    end
    if #res.rows == 0 then
        items[#items + 1] =
            cappedBox(T("Nenhuma nota passa nos filtros desta vista."), regular(0.024), w, c.muted, c.bg, 3)
    end
    for _, n in ipairs(res.notes) do
        items[#items + 1] = cappedBox("· " .. n, regular(0.02), w, c.muted, c.bg, 3)
    end
    local pages = Popup.paginate(items, page_h, w, true)
    local row = {}
    if opts.back then row[#row + 1] = { text = T("‹ Voltar"), close = true, callback = function() opts.back() end } end
    if #parsed.views > 1 then
        local list = {}
        for i, v in ipairs(parsed.views) do
            list[#list + 1] = { text = (i == vi and "● " or "") .. v.name, callback = function()
                if popup then UIManager:close(popup) end
                Panels.showBase(plugin, rel, { back = opts.back, view = i })
            end }
        end
        local vb = Popup.moreButton(list, T("Vistas"))
        vb.text = T("Vista…")
        row[#row + 1] = vb
    end
    local n = #res.rows
    popup = Popup:new{
        title = VN.title(rel):gsub("%.base$", ""),
        subtitle = res.name .. " · " .. (n == 1 and T("1 nota") or string.format(T("%d notas"), n)),
        colors = c, fixed = true, fullscreen = true, tap_pages = true,
        pages = pages, page = math.max(1, math.min(#pages, tonumber(opts.page) or 1)),
        buttons = row,
    }
    UIManager:show(popup)
    return popup
end

--- Janela de uma nota. Devolve o popup (ou nil).
--- 7.2: `opts.back` (função): "‹ Voltar" (volta ao cofre, à busca ou às
--- ligações); `opts.page`: abre nessa página (senão, na última: as
--- anotações mais recentes ficam no fim). 7.3: Anotar, Editar e Mais… (o
--- resto); o toque numa caixa "○" marca a tarefa. 7.23: À mão (as folhas da
--- nota); com "‹ Voltar", Editar vai para Mais….
--- 7.23: o título já está no alto da janela: a 1ª linha "# título" igual a ele não se repete
--- (fica uma linha vazia, para as caixas ○ continuarem na linha certa).
function Panels.untitled(md, rel)
    local VN = require("repouso_vaultnotes")
    local function flat(s) return (VN.shown(s):gsub("[%s_]+", " "):gsub(" $", "")) end
    return (md:gsub("^(%s*)#%s+([^\n]*)", function(gap, t)
        return flat(t) == flat(VN.title(rel)) and gap or nil
    end, 1))
end

function Panels.showNote(plugin, rel, opts)
    opts = type(opts) == "table" and opts or {}
    local VN = require("repouso_vaultnotes")
    local Nav = require("repouso_vaultnav")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return nil end
    -- 7.5: um .base (Obsidian Bases) abre como tabela ou cartões
    if rel:lower():match("%.base$") then return Panels.showBase(plugin, rel, opts) end
    local body = VN.read(sc.dir, rel)
    local c = colors(plugin)
    -- 7.4: leitura em tela cheia, como a das notícias (toque no texto vira a
    -- página; toque longo seleciona)
    local w = Popup.contentWidth(true)
    local page_h = Popup.fixedBodyHeight(0, true)
    local lfs = require("libs/libkoreader-lfs")
    local mt = lfs.attributes(sc.dir .. "/" .. rel, "modification")
    local sub = mt and string.format(T("alterada %s"), os.date("%d/%m/%Y", mt)) or T("ainda não está no Kindle")
    if Nav.parent(rel) ~= "" then sub = Nav.parent(rel) .. " · " .. sub end
    local popup
    -- o teclado do KOReader fica por baixo de uma janela modal: a nota fecha
    -- antes e volta (já com a mudança) quando a caixa de texto fecha
    local function reopen(page)
        Panels.showNote(plugin, rel, { back = opts.back, page = page or (popup and popup.page) })
    end
    local function back() reopen() end
    -- 7.2: abertas há pouco (na memória; vão para o disco junto com as outras)
    if body then
        local recent = Nav.touchRecent(plugin:getSetting("notes_recent"), rel)
        if plugin.setSoft then
            pcall(plugin.setSoft, plugin, "notes_recent", recent)
        else
            plugin:setSetting("notes_recent", recent)
        end
    end
    local heads = {}
    -- 7.5: consultas (```dataview e ![[x.base]]) viram o resultado, só aqui
    local shown, line_map = VN.body(body or ""), nil
    if body then
        local okE, t2, m2 = pcall(function()
            return require("repouso_query").expand(shown, sc.dir, Nav.index(sc.dir), rel, function(target)
                local to = Panels.findFile(Nav.index(sc.dir), target)
                return to and VN.read(sc.dir, to), to
            end)
        end)
        if okE and t2 then shown, line_map = t2, m2 end
    end
    shown = Panels.untitled(shown, rel)
    -- 7.5: o toque num trecho com [[ligação]] abre a nota (‹ Voltar volta aqui)
    local function onLink(target)
        local files = Nav.index(sc.dir)
        local to = target:lower():match("%.base$") and Panels.findFile(files, target) or Nav.resolve(files, target, rel)
        if not to then
            toast(sc.is_local and T("Nota apagada ou com outro nome") or T("Essa nota não está no Kindle"))
            return
        end
        if to == rel then return end
        local page = popup and popup.page
        if popup then UIManager:close(popup) end
        Panels.showNote(plugin, to, { back = function() reopen(page) end })
    end
    local function onTask(b)
        local raw = VN.read(sc.dir, rel)
        if not raw then return end
        local norm = raw:gsub("\r\n", "\n")
        local line = line_map and line_map[b.line] or (not line_map and b.line)
        if not line then return end
        local new, done = Nav.toggleTask(norm, Nav.frontLines(norm) + line)
        if not new then failed(T("Não deu para marcar: a nota mudou. Abra de novo.")); return end
        local okw, err = VN.writeFile(sc.dir .. "/" .. rel, new)
        if not okw then failed(T("Não deu para gravar a nota: ") .. tostring(err)); return end
        local page = popup and popup.page
        if popup then UIManager:close(popup) end
        toast(done and T("Tarefa feita ✓") or T("Tarefa reaberta"))
        Panels.noteChanged(plugin)
        reopen(page)
    end
    -- 7.23: as folhas à mão desta nota; na volta, a nota de novo (a folha nova está no fim)
    local HT = require("repouso_handtext")
    local okh, sheets = pcall(HT.learn, plugin, sc, rel, body)
    local function openHand(id)
        local page, n = popup and popup.page, okh and #sheets or 0
        Panels.noteHand(plugin, rel, id, function()
            local okn, now = pcall(HT.learn, plugin, sc, rel)
            Panels.showNote(plugin, rel, { back = opts.back, page = not (okn and #now > n) and page or nil })
        end)
    end
    local function onHand(id)
        if HT.stamp(plugin, id) == 0 then toast(T("Esta página não está neste Kindle")); return end
        if popup then UIManager:close(popup) end
        openHand(id)
    end
    local items = Panels.markdownItems(w, c, shown, { heads = heads, on_task = body and onTask or nil, max_h = page_h,
        on_link = body and onLink or nil, on_hand = body and onHand or nil, plugin = plugin })
    -- 7.5: quem aponta para esta (com o índice em dia; sem ler as notas)
    if body then -- 7.5.1: também nas notas locais (índice próprio)
        pcall(function()
            local Index = require("repouso_vaultindex")
            Index.load(Index.pathFor(plugin, sc.is_local))
            if not Index.fresh(sc.dir, Nav.index(sc.dir)) then return end
            local n = #(Index.backlinks(rel) or {})
            if n == 0 then return end
            items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
            items[#items + 1] = Panels.vaultRow(
                w,
                c,
                "‹",
                n == 1 and T("1 nota leva a esta") or string.format(T("%d notas levam a esta"), n),
                T("toque para ver as ligações"),
                function()
                    if popup then UIManager:close(popup) end
                    Panels.noteLinks(plugin, rel, reopen)
                end)
        end)
    end
    local pages = Popup.paginate(items, page_h, w, true) -- 7.3: uma linha de botões
    local pinned = false
    for _, r in
        ipairs(type(plugin:getSetting("notes_pinned")) == "table" and plugin:getSetting("notes_pinned") or {})
    do
        if r == rel then pinned = true end
    end
    --[==[ 7.3: uma linha só, com no máximo 4 ações. 7.23: Anotar · À mão ·
         Editar · Mais… ou ‹ Voltar · Anotar · À mão · Mais…. O resto fica em
         Mais… (Editar, Títulos, Ligações, Grafo, Fixar, Mostrar na aba Notas
         e, por último, Excluir…, que pede confirmação). ]==]
    local row = {}
    if opts.back then
        row[#row + 1] = { text = T("‹ Voltar"), close = true, callback = function() opts.back() end }
    end
    row[#row + 1] = { text = T("Anotar"), close = true, callback = function() Panels.noteAppend(plugin, rel, back) end }
    row[#row + 1] = { text = T("À mão"), close = true, callback = function() openHand() end }
    local more = {}
    if body and VN.editable(sc.dir, rel) then
        local edit = { text = T("Editar"), close = true, callback = function() Panels.noteEdit(plugin, rel, back) end }
        if opts.back then more[1] = edit else row[#row + 1] = edit end
    end
    if body and require("repouso_noterename").allowed(sc, rel) then
        more[#more + 1] = { text = T("Renomear"), callback = function()
            Panels.noteRename(plugin, rel, back, function(to)
                Panels.showNote(plugin, to, { back = opts.back, after_delete = opts.after_delete, page = popup.page })
            end)
        end }
    end
    more[#more + 1] = { text = T("Títulos"), callback = function()
        Panels.noteOutline(plugin, rel, Panels.headPages(heads, pages), reopen)
    end }
    -- 7.5.1: Ligações e Grafo também nas notas locais
    more[#more + 1] = { text = T("Ligações"), callback = function() Panels.noteLinks(plugin, rel, reopen) end }
    -- 7.23: o Grafo é só do cofre do Obsidian
    if Panels.noteGraph and not sc.is_local then
        more[#more + 1] = { text = T("Grafo"), callback = function() Panels.noteGraph(plugin, rel, back) end }
    end
    more[#more + 1] = { text = pinned and T("Desafixar") or T("Fixar"), callback = function()
        local list, on = Nav.togglePin(plugin:getSetting("notes_pinned"), rel)
        plugin:setSetting("notes_pinned", #list > 0 and list or nil)
        toast(on and T("Fixada no alto da página Notas") or T("Não está mais fixada"))
        pcall(plugin.refreshPanel, plugin)
        reopen()
    end }
    -- numa pasta: mostrar esta nota na área de leitura da página Notas
    if not sc.note and body then
        more[#more + 1] = { text = T("Mostrar na aba Notas"), callback = function()
            VN.setView(rel)
            pcall(plugin.refreshPanel, plugin)
            toast(T("Na área de leitura da página Notas"))
        end }
    end
    -- 7.0.4: excluir (com confirmação), sempre por último
    if body then
        more[#more + 1] = { text = T("Excluir…"), callback = function()
            Panels.noteDelete(plugin, rel, back, opts.after_delete or opts.back)
        end }
    end
    row[#row + 1] = Popup.moreButton(more, VN.shown(VN.title(rel)))
    popup = Popup:new{
        title = VN.shown(VN.title(rel)),
        subtitle = sub,
        colors = c,
        fixed = true,
        fullscreen = true,
        tap_pages = true,
        text_select = true,
        pages = pages,
        page = math.max(1, math.min(#pages, tonumber(opts.page) or #pages)),
        buttons = row,
    }
    UIManager:show(popup)
    return popup
end

--- 7.23: "À mão": as folhas da nota no caderno: a `id`, a última ou uma nova.
--- `back`: ao fechar o caderno.
function Panels.noteHand(plugin, rel, id, back)
    local sc = require("repouso_vaultnotes").scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    return Safe.call("nota à mão", function()
        return require("repouso_handnote_ui").open(plugin, { note = { sc = sc, rel = rel }, id = id, done = back })
    end)
end

--- Depois de gravar: atualiza o painel e sincroniza com o servidor (se der).
--- 7.3: depois de excluir `rel` (no Kindle ou no servidor): sai das fixadas,
--- das abertas há pouco, da área de leitura e dos rascunhos.
function Panels.forgetNote(plugin, rel)
    if type(rel) ~= "string" then return end
    local function drop(key)
        local list = plugin:getSetting(key)
        if type(list) ~= "table" then return end
        local keep, gone = {}, false
        for _, r in ipairs(list) do if r == rel then gone = true else keep[#keep + 1] = r end end
        if gone then plugin:setSetting(key, #keep > 0 and keep or nil) end
    end
    pcall(function() require("repouso_handtext").forget(plugin, rel) end) -- 7.23
    pcall(drop, "notes_pinned")
    pcall(drop, "notes_recent")
    pcall(function()
        local VN = require("repouso_vaultnotes")
        if VN.view and VN.view.rel == rel then VN.view = {} end
    end)
    pcall(function()
        local Draft = require("repouso_notedraft")
        Draft.clear(Draft.key("append", rel))
        Draft.clear(Draft.key("edit", rel))
    end)
    pcall(function() require("repouso_vaultnav").invalidate() end)
end

local function changed(plugin)
    pcall(function() require("repouso_plugins").invalidate() end)
    pcall(function() require("repouso_vaultnav").invalidate() end)
    if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
end
Panels.noteChanged = changed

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

--- "Anotar": o texto no fim da nota (cria a nota se faltar).
--- `back`: reabre a janela de onde veio (salvando ou cancelando).
function Panels.noteAppend(plugin, rel, back)
    local VN = require("repouso_vaultnotes")
    local Draft = require("repouso_notedraft")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    -- 7.1: o que você digitou volta, se a janela fechou sem salvar
    local key = Draft.key("append", rel)
    local draft, at = Draft.load(key)
    -- 7.24: poucas linhas do fim: com o teclado aberto, sobra lugar para escrever (deitado, menos ainda)
    local screen = require("device").screen
    local wide = screen:getWidth() > screen:getHeight()
    local context = Panels.noteContext(VN, require("repouso_handtext").split(VN.readEnd(sc.dir, rel)), wide and 1 or 3)
    if draft then context = Panels.draftNotice(at) .. (wide and "" or "\n\n" .. context) end
    local edited, watch = Draft.watch(function() return dialog end, key, "", function() return plugin._suspended end)
    local function save(again)
        local v = dialog:getInputText() or ""
        local ok, err = true, nil
        if v:match("%S") then ok, err = VN.append(sc.dir, rel, v) end
        if ok then pcall(require("repouso_handtext").learn, plugin, sc, rel) end
        -- 7.24: não gravou: a caixa fica aberta, com o rascunho automático ainda ligado
        if not ok then failed(T("Não deu para gravar a anotação: ") .. tostring(err)); return end
        watch.stop()
        Draft.clear(key)
        closeDialog(dialog, not again and back or nil)
        if v:match("%S") then
            toast(T("Anotado"))
            changed(plugin)
        end
        -- 7.1: "Salvar e nova": já abre outra anotação em branco
        if again then Panels.noteAppend(plugin, rel, back) end
    end
    -- 6.6.2: a tela inteira, como a de Editar, com o fim da nota em cima
    dialog = InputDialog:new{
        title = string.format(T("Anotar em %s"), VN.shown(VN.title(rel))),
        description = context,
        input = draft or "",
        input_hint = T("o que você quer guardar"),
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        edited_callback = edited,
        buttons = Popup.tall{
            Draft.toolbarRow(function() return dialog end),
            {
                { text = T("Fechar"), id = "close", callback = function()
                    Panels.draftClose(dialog, watch, key, "", function() closeDialog(dialog, back) end)
                end },
                { text = T("Salvar e nova"), callback = function() save(true) end },
                { text = T("Salvar"), is_enter_default = true, callback = function() save(false) end },
            },
        },
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog, watch
end

--- 7.1: "Rascunho de 14:32 recuperado".
function Panels.draftNotice(at)
    return string.format(T("Rascunho de %s recuperado (não salvo ainda)."), os.date("%H:%M", at or os.time()))
end

--- 7.1: ao fechar sem salvar: o texto fica como rascunho (ou o rascunho sai,
--- se você voltou ao texto de antes). `close` fecha a caixa; se o rascunho
--- não pôde ser gravado (cartão cheio), pergunta antes (7.24).
function Panels.draftClose(dialog, watch, key, base, close)
    local Draft = require("repouso_notedraft")
    pcall(watch.flush)
    local ok, v = pcall(dialog.getInputText, dialog)
    if ok and type(v) == "string" and v ~= base and v:match("%S") then
        if Draft.load(key) ~= v then
            return UIManager:show(require("ui/widget/confirmbox"):new{
                text = T("Não deu para guardar o rascunho. Descartar o que você digitou?"),
                ok_text = T("Descartar"),
                cancel_text = T("Cancelar"),
                ok_callback = Safe.later("fechar sem rascunho", function() watch.stop(); close() end),
            })
        end
        toast(T("Rascunho guardado: volta quando abrir de novo"))
    else
        Draft.clear(key)
    end
    watch.stop()
    close()
end

--- "+ Nova nota": pede o título, cria a nota na pasta e abre já em edição.
--- 7.2: `sub` é a pasta aberta no navegador do cofre ("" ou nil: a raiz);
--- `back` volta ao navegador (cancelando, ou depois na nota).
function Panels.noteNew(plugin, sub, back)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = (type(sub) == "string" and sub ~= "") and string.format(T("Nova nota em %s"), sub) or T("Nova nota"),
        input = "",
        input_hint = T("título da nota"),
        buttons = Popup.tall{{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog, back) end },
            { text = T("Criar"), is_enter_default = true, callback = function()
                local v = dialog:getInputText() or ""
                local rel, err = VN.create(sc.dir, v, nil, sub)
                if not rel then failed(T("Não deu para criar a nota: ") .. tostring(err)); return end
                closeDialog(dialog)
                changed(plugin)
                -- 7.4.1: um passo só: do título direto para a edição
                Panels.noteEdit(plugin, rel, back)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
end

--- 7.24: "Renomear": o título numa caixa de texto. `back`: a nota de novo, se
--- nada mudou; `done(to)`: a nota com o nome novo.
function Panels.noteRename(plugin, rel, back, done)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc then return end
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = T("Renomear a nota"),
        input = VN.title(rel),
        input_hint = T("título da nota"),
        buttons = Popup.tall{{
            { text = T("Cancelar"), id = "close", callback = function() closeDialog(dialog, back) end },
            { text = T("Renomear"), is_enter_default = true, callback = function()
                local Rename, wait = require("repouso_noterename"), nil
                if Rename.slow(plugin, sc) and Rename.target(sc.dir, rel, dialog:getInputText()) then
                    wait = require("ui/widget/infomessage"):new{ text = T("Atualizando as ligações…") }
                    UIManager:show(wait)
                    UIManager:forceRePaint()
                end
                local ok, to, n, left = pcall(Rename.run, plugin, sc, rel, dialog:getInputText())
                if wait then UIManager:close(wait) end
                if ok and not to and (n == "same" or n == "empty") then closeDialog(dialog, back); return end
                if not ok or not to then
                    failed(ok and n == "taken" and T("Já existe uma nota com esse nome.")
                        or T("Não deu para renomear a nota."))
                    return -- a caixa fica aberta: o que foi digitado não se perde
                end
                closeDialog(dialog)
                local msg = T("Nota renomeada")
                if n > 0 then
                    msg = msg .. " · " .. (n == 1 and T("ligação trocada em 1 nota")
                        or string.format(T("ligações trocadas em %d notas"), n))
                end
                if left > 0 then failed(msg .. ".\n" .. T("Pode ter ficado ligação com o nome antigo.")) else toast(msg) end
                changed(plugin)
                pcall(Panels.vaultIndexRefresh, plugin, sc)
                done(to)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog
end

--- 7.0.4: "Excluir": pergunta antes; a nota sai do Kindle e, com servidor,
--- de lá na próxima sincronização (se não mudou lá nesse meio-tempo).
--- `back`: reabre a nota se você desistir; `after` (7.2): depois de excluir.
function Panels.noteDelete(plugin, rel, back, after)
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin)
    if not sc or type(rel) ~= "string" then return end
    -- 7.3: com uma nota só sincronizada, as outras notas da pasta não vão ao
    -- servidor: a exclusão fica só no Kindle (antes prometia o servidor)
    local remote = sc.cloud and (not sc.note or sc.note == rel)
    local msg = string.format(T("Excluir a nota \"%s\"?"), VN.shown(VN.title(rel))) .. "\n\n"
        .. (remote and T("Ela sai do Kindle agora e do servidor na próxima sincronização. Se ela mudar no Obsidian "
            .. "antes disso, a versão de lá volta.")
            or T("Ela sai do Kindle."))
    if sc.note == rel then
        msg = msg .. "\n" .. T("É a nota das anotações: a próxima anotação cria outra, vazia.")
    end
    local okh, sheets = pcall(require("repouso_handtext").sheets, plugin, sc, rel)
    if okh and #sheets > 0 then
        msg = msg .. "\n" .. T("As páginas à mão dela continuam na lista, como \"À mão\".")
    end
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = msg,
        ok_text = T("Excluir"),
        cancel_text = T("Cancelar"),
        -- 7.3: o trabalho roda depois que a caixa fecha (o KOReader chama o
        -- ok_callback com a caixa ainda na tela)
        ok_callback = Safe.later("excluir nota", function()
            pcall(Popup.markClosed, "confirmação")
            local ok, err = VN.remove(sc.dir, rel, remote and plugin:vaultDeletesPath() or nil,
                remote and plugin.vaultRenamesPath and plugin:vaultRenamesPath() or nil)
            if not ok then failed(T("Não deu para excluir a nota: ") .. tostring(err)); return end
            Panels.forgetNote(plugin, rel)
            toast(T("Nota excluída"))
            changed(plugin)
            -- 7.2: aberta pelo cofre ou pela busca: volta para lá
            if after then pcall(after) end
        end),
        cancel_callback = function()
            pcall(Popup.markClosed, "confirmação")
            if back then pcall(back) end
        end,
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
    -- 7.26: as folhas à mão do fim ficam fora da caixa: não se apagam por engano, e o texto cresce acima delas
    local HT = require("repouso_handtext")
    local raw = VN.read(sc.dir, rel) or ""
    local current, sheets = HT.split(raw)
    if sheets ~= "" then current = current:gsub("%s+$", "") .. (current:match("%S") and "\n" or "") end
    local lfs = require("libs/libkoreader-lfs")
    local InputDialog = require("ui/widget/inputdialog")
    local Draft = require("repouso_notedraft")
    local dialog
    -- 7.1: rascunho automático (volta se a janela fechou sem salvar)
    local key = Draft.key("edit", rel)
    local draft, at, mark = Draft.load(key)
    if draft == current or draft == raw then
        Draft.clear(key)
        draft = nil
    end
    -- 7.24: a marca do texto de que a edição partiu (num rascunho de antes, sem ela: pela hora)
    local base = Draft.mark(raw)
    if draft and not mark and (lfs.attributes(sc.dir .. "/" .. rel, "modification") or 0) > at then mark = "0" end
    mark = draft and mark or base
    local edited, watch = Draft.watch(
        function() return dialog end,
        key,
        current,
        function() return plugin._suspended end,
        mark
    )
    local row = {
        { text = T("Fechar"), id = "close", callback = function()
            Panels.draftClose(dialog, watch, key, current, function() closeDialog(dialog, back) end)
        end },
        -- 7.0.4: excluir a nota daqui também (7.3: o toque longo no texto abre esta tela)
        -- 7.24: a caixa só fecha quando a nota sai: Cancelar volta ao que estava escrito
        { text = T("Excluir"), callback = function()
            Panels.noteDelete(plugin, rel, nil, function()
                watch.stop()
                Draft.clear(key)
                closeDialog(dialog)
            end)
        end },
    }
    if draft then
        row[#row + 1] = { text = T("Descartar"), callback = function()
            UIManager:show(require("ui/widget/confirmbox"):new{
                text = T("Descartar o rascunho e voltar ao texto salvo?"),
                ok_text = T("Descartar"),
                cancel_text = T("Cancelar"),
                ok_callback = Safe.later("descartar rascunho", function()
                    watch.stop()
                    Draft.clear(key)
                    closeDialog(dialog)
                    Panels.noteEdit(plugin, rel, back)
                end),
            })
        end }
    end
    row[#row + 1] = { text = T("Salvar"), callback = function()
        local v = dialog:getInputText() or ""
        -- 7.24: a nota mudou desde então (a sincronização, por exemplo)? As duas ficam
        local now, to, full = VN.read(sc.dir, rel), rel, HT.join(v, sheets)
        if full == now then v = current end
        if v == current then watch.stop(); Draft.clear(key); closeDialog(dialog, back); return end
        if now and Draft.mark(now) ~= mark then
            to = require("repouso_vault").conflictName(rel, function(n)
                return lfs.attributes(sc.dir .. "/" .. n, "mode")
            end)
        end
        local ok, err = VN.save(sc.dir, to, full)
        if not ok then failed(T("Não deu para gravar a nota: ") .. tostring(err)); return end
        watch.stop()
        Draft.clear(key)
        pcall(HT.learn, plugin, sc, to)
        current = nil
        closeDialog(dialog, back)
        if to == rel then toast(T("Nota salva")) else
            failed(string.format(
                T("A nota mudou enquanto você escrevia. As duas ficaram: a sua é \"%s\"."), VN.title(to)))
        end
        changed(plugin)
    end }
    dialog = InputDialog:new{
        title = VN.shown(VN.title(rel)),
        description = draft and (Panels.draftNotice(at) .. " " .. T("Descartar volta ao texto salvo.")
            .. (mark ~= base and " " .. T("A nota mudou depois dele: Salvar guarda as duas.") or "")) or nil,
        input = draft or current,
        allow_newline = true,
        fullscreen = true,
        condensed = true,
        add_scroll_buttons = true,
        edited_callback = edited,
        buttons = Popup.tall{ Draft.toolbarRow(function() return dialog end), row },
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
    return dialog, watch
end

end
