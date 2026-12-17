--[[--
Janelas das notícias: lista, leitura em tela cheia, salvas, comentário e grupos.
Carregado por repouso_panels.lua: require("repouso_panels_news")(Panels, P).
]]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Popup = P.Popup
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local bold = P.bold
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- Itens da lista de notícias. hint: texto quando não há o que mostrar.
function Panels.newsItems(w, c, data, now, hint, on_tap)
    local RSS = require("repouso_rss")
    local items = {}
    local tf, mf = regular(0.026), regular(0.022)
    local list = data and data.items or {}
    if #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = hint or T("Ainda sem notícias. Conecte o Wi-Fi e toque em Atualizar."),
            face = regular(0.026), width = w, fgcolor = c.muted })
        return items
    end
    local last_day
    for _, it in ipairs(list) do
        local day = it.time and os.date("%Y-%m-%d", it.time) or "?"
        if day ~= last_day then
            last_day = day
            local label
            if not it.time then label = T("SEM DATA")
            elseif day == os.date("%Y-%m-%d", now) then label = T("HOJE")
            elseif day == os.date("%Y-%m-%d", now - 86400) then label = T("ONTEM")
            else label = os.date("%d-%m-%Y", it.time) end
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        end
        -- já lida: título mais claro e "✓" antes do feed
        local g = VerticalGroup:new{ align = "left", cappedBox(it.title, tf, w, it.read and c.muted or c.text, c.bg, 3) }
        local first = (it.read and "✓ " or "") .. (it.feed or "")
        local meta = first ~= "" and { first } or {}
        local ago = it.time and (it.time > now - 86400 and RSS.ago(it.time, now) or os.date("%H:%M", it.time))
        if ago then table.insert(meta, ago) end
        table.insert(g, text(table.concat(meta, " · "), mf, c.muted, w))
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default * 2 })
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, g }
        if on_tap then box.tap_callback = function() on_tap(it) end end
        table.insert(items, box)
    end
    return items
end

--- Notícias dos grupos escolhidos agora, na ordem da lista (nil sem dados).
--- Cada item ganha `read` (já aberta).
function Panels.newsShown(plugin)
    local RSS = require("repouso_rss")
    local data = RSS.load(plugin:icsDir())
    if not data then return nil end
    local chosen = plugin:getSetting("news_groups")
    local want = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do want[t] = true end
    local read = Panels.newsReadSet(plugin)
    local shown = { fetched_at = data.fetched_at, items = {} }
    for _, it in ipairs(data.items or {}) do
        if want[it.group] then
            it.read = read[RSS.newsKey(it)] or nil
            table.insert(shown.items, it)
        end
    end
    return shown
end

--- Notícias já abertas (guardadas nas configurações). 6.4: tantas quantas
--- manchetes a lista guarda (antes 50: lidas antigas voltavam como novas).
Panels.NEWS_READ_MAX = 300

function Panels.newsReadSet(plugin)
    local set = {}
    local list = plugin and plugin:getSetting("news_read")
    for _, k in ipairs(type(list) == "table" and list or {}) do set[k] = true end
    return set
end

function Panels.markNewsRead(plugin, it)
    local key = require("repouso_rss").newsKey(it)
    if key == "" then return false end
    local cur = plugin:getSetting("news_read")
    local list = {}
    for _, k in ipairs(type(cur) == "table" and cur or {}) do
        if k == key then return false end
        list[#list + 1] = k
    end
    list[#list + 1] = key
    while #list > Panels.NEWS_READ_MAX do table.remove(list, 1) end
    plugin:setSetting("news_read", list)
    it.read = true
    return true
end

--- 6.4: marca todas as notícias da lista como lidas (uma gravação só).
--- Devolve quantas eram novas.
function Panels.markAllNewsRead(plugin, items)
    local RSS = require("repouso_rss")
    local cur = plugin:getSetting("news_read")
    local list, have = {}, {}
    for _, k in ipairs(type(cur) == "table" and cur or {}) do
        if not have[k] then list[#list + 1] = k; have[k] = true end
    end
    local n = 0
    for _, it in ipairs(items or {}) do
        local key = RSS.newsKey(it)
        if key ~= "" and not have[key] then
            list[#list + 1] = key
            have[key] = true
            n = n + 1
        end
        it.read = true
    end
    while #list > Panels.NEWS_READ_MAX do table.remove(list, 1) end
    if n > 0 then plugin:setSetting("news_read", list) end
    return n
end

--- Quantas notícias da lista ainda não foram abertas.
function Panels.newsUnread(shown)
    local n = 0
    for _, it in ipairs(shown and shown.items or {}) do
        if not it.read then n = n + 1 end
    end
    return n
end

function Panels.showNews(plugin)
    local RSS = require("repouso_rss")
    local c = colors(plugin)
    local w = Popup.contentWidth(true) -- 7.4.1: lista em tela cheia, como a leitura
    local now = os.time()
    local groups, source = RSS.groups(plugin:icsDir())
    -- só as manchetes dos grupos escolhidos agora
    local shown = Panels.newsShown(plugin)
    local hint
    if #groups == 0 then
        hint = T("Nenhum feed encontrado. As notícias usam a lista do plugin RSS Reader (os feeds locais dele) ou o arquivo repouso/feeds.txt, com uma URL por linha.")
    elseif not plugin:newsConfigured() then
        hint = T("Escolha em Grupos quais grupos de feeds aparecem aqui.")
    elseif plugin.diag and plugin.diag.news_error and not (shown and #shown.items > 0) then
        hint = T("Erro na última atualização: ") .. plugin.diag.news_error
    end
    local sub = source == "rssreader" and "RSS Reader" or "RSS"
    local unread = Panels.newsUnread(shown)
    if shown and #shown.items > 0 then
        -- 6.4: quantas ainda não foram abertas
        sub = sub .. " · " .. (unread == 0 and T("todas lidas") or unread == 1 and T("1 nova") or string.format(T("%d novas"), unread))
    end
    local upd = shown and Popup.updatedText(shown.fetched_at)
    if upd then sub = sub .. " · " .. upd end
    local popup
    popup = Popup:new{
        title = T("Notícias"),
        subtitle = sub,
        colors = c,
        fixed = true,
        fullscreen = true,
        pages = Popup.paginate(Panels.newsItems(w, c, shown, now, hint, function(it)
            UIManager:close(popup)
            Panels.showNewsItem(plugin, it)
        end), Popup.fixedBodyHeight(0, true), w, true),
        buttons = {
            {
                { text = T("Grupos"), close = true, enabled = #groups > 0, callback = function() Panels.showNewsGroups(plugin) end },
                { text = T("Atualizar"), close = true, enabled = plugin:newsConfigured(), callback = function()
                    plugin:refreshNewsInteractive(function() Panels.showNews(plugin) end)
                end },
                { text = T("Salvas"), close = true, callback = function() Panels.showSaved(plugin) end },
            },
            {
                -- 7.1: todas as notícias num arquivo, no leitor do KOReader
                { text = T("Jornal do dia"), close = true, enabled = shown ~= nil and #shown.items > 0, callback = function()
                    Panels.openDigest(plugin, shown)
                end },
                -- 6.4: todas lidas de uma vez (as próximas novas ficam fáceis de ver)
                { text = T("Lidas ✓"), close = true, enabled = unread > 0, callback = function()
                    local n = Panels.markAllNewsRead(plugin, shown and shown.items)
                    Panels.showNews(plugin)
                    if (n or 0) > 0 then Popup.toast(n == 1 and T("1 marcada como lida") or string.format(T("%d marcadas como lidas"), n)) end
                end },
            },
        },
    }
    UIManager:show(popup)
    return popup
end

--- 7.5: a capa do jornal do dia (preto no branco, do tamanho da capa do
--- bloqueio): nome, data, quantas notícias e as três primeiras manchetes.
--- Devolve um Blitbuffer (de quem chamou) ou nil.
function Panels.jornalCover(items, now, bw, bh)
    local Blitbuffer = require("ffi/blitbuffer")
    local LineWidget, Geom, CenterContainer = P.LineWidget or require("ui/widget/linewidget"), P.Geom, P.CenterContainer
    local black, white, gray = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE, Blitbuffer.COLOR_DARK_GRAY
    local pad = math.floor(bw * 0.07)
    local iw = bw - 2 * pad - 4
    local scale = bh / 800
    local function face(f, r) return f(r * scale) end
    local function line(th) return LineWidget:new{ dimen = Geom:new{ w = iw, h = th }, background = black } end
    local function box(t, f, color, align, lines)
        local lh = math.floor((1 + 0.3) * f.size + 0.5)
        local tb = TextBoxWidget:new{ text = t, face = f, width = iw, fgcolor = color or black, bgcolor = white,
            alignment = align or "left" }
        if tb:getSize().h > lh * (lines or 2) then
            tb:free()
            tb = TextBoxWidget:new{ text = t, face = f, width = iw, fgcolor = color or black, bgcolor = white,
                alignment = align or "left", height = lh * (lines or 2), height_overflow_show_ellipsis = true }
        end
        return tb
    end
    local d = os.date("*t", now)
    local wd = P.WEEKDAYS and P.WEEKDAYS[d.wday] or ""
    local mo = P.MONTHS and P.MONTHS[d.month] or tostring(d.month)
    local list = {}
    for _, it in ipairs(items or {}) do
        if type(it.title) == "string" and it.title:match("%S") then list[#list + 1] = it end
    end
    local g = VerticalGroup:new{ align = "center" }
    local function add(w) g[#g + 1] = w end
    add(VerticalSpan:new{ width = math.floor(bh * 0.03) })
    add(box(T("Edição de") .. " " .. tostring(wd):lower(), face(regular, 0.022), gray, "center", 1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
    add(box(T("Jornal do dia"), face(bold, 0.058), black, "center", 2))
    add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
    add(line(3)); add(VerticalSpan:new{ width = 3 }); add(line(1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.012) })
    add(box(string.format(T("%d de %s de %d"), d.day, tostring(mo):lower(), d.year), face(regular, 0.026), black, "center", 1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.012) })
    add(line(1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.025) })
    for i = 1, math.min(3, #list) do
        if i > 1 then
            add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
            add(LineWidget:new{ dimen = Geom:new{ w = math.floor(iw * 0.3), h = 1 }, background = gray })
            add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
        end
        add(box(list[i].title, i == 1 and face(bold, 0.032) or face(regular, 0.027), black, "center", i == 1 and 4 or 3))
    end
    local inner = FrameContainer:new{
        bordersize = 0, padding = 0, margin = 0, background = white,
        CenterContainer:new{ dimen = Geom:new{ w = iw, h = bh - 2 * pad - 4 - math.floor(bh * 0.06) }, g },
    }
    local foot = box(#list == 1 and T("1 notícia") or string.format(T("%d notícias"), #list), face(regular, 0.022), gray, "center", 1)
    local frame = FrameContainer:new{
        bordersize = 2, color = black, background = white, margin = 0,
        padding = pad, padding_top = math.floor(pad / 2), padding_bottom = math.floor(pad / 2),
        dimen = Geom:new{ w = bw, h = bh },
        VerticalGroup:new{ align = "center", inner, foot },
    }
    local bb = Blitbuffer.new(bw, bh, Blitbuffer.TYPE_BB8)
    bb:fill(white)
    local ok = pcall(frame.paintTo, frame, bb, 0, 0)
    pcall(frame.free, frame)
    if not ok then bb:free(); return nil end
    return bb
end

--- 7.5: grava a capa ao lado do jornal (como a capa personalizada do
--- KOReader) e a guarda para a tela de bloqueio. Nada disso usa a rede.
function Panels.jornalSetCover(plugin, path, items, now)
    local bw, bh = plugin.lockCoverBox()
    local bb = Panels.jornalCover(items, now, bw, bh)
    if not bb then return false end
    local png = path:gsub("%.html$", "") .. "-capa.png"
    local okw, werr = pcall(bb.writePNG, bb, png)
    local okc, cerr = false, nil
    if okw then
        okc, cerr = pcall(function()
            local DocSettings = require("docsettings")
            local old = DocSettings:findCustomCoverFile(path)
            if old then os.remove(old) end
            return DocSettings:flushCustomCover(path, png)
        end)
        os.remove(png)
    end
    -- 7.5: no Registro, para saber no Kindle onde a capa parou
    pcall(function()
        require("repouso_log").info(string.format("jornal: capa %dx%d · png %s · capa do livro %s", bw, bh,
            okw and "ok" or ("falhou (" .. tostring(werr) .. ")"), okc and tostring(cerr) or ("falhou (" .. tostring(cerr) .. ")")))
    end)
    plugin.setLockCover(path, bb)
    return true
end

--- 7.1: "Jornal do dia": grava as notícias mostradas num HTML e abre no
--- leitor do KOReader (sem rede: o texto que já está guardado).
--- 7.5: com capa própria, fora do histórico e das estatísticas de leitura.
function Panels.openDigest(plugin, shown, open)
    local RSS = require("repouso_rss")
    local Digest = require("repouso_digest")
    local dir = plugin:icsDir()
    local now = os.time()
    local path, n = Digest.write(dir, shown and shown.items or {}, function(it) return RSS.loadBody(dir, it) end, now)
    if not path then Popup.toast(T("Não deu para montar o jornal: ") .. tostring(n)); return nil end
    -- o livro de antes volta a ser o "último livro" quando o jornal fechar
    local last = G_reader_settings and G_reader_settings:readSetting("lastfile")
    if not Digest.isJornal(last) then plugin.setJornalPrev(last) end
    pcall(Panels.jornalSetCover, plugin, path, shown and shown.items or {}, now)
    if open then open(path) else plugin:openBook(path) end
    return path, n
end

--- 5.3: comentário ao salvar uma notícia (pode ficar em branco).
function Panels.saveCommentDialog(done)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Salvar notícia"),
        input = "",
        input_hint = T("Comentário (opcional)"),
        description = T("Vai no topo da nota, como um destaque do Obsidian."),
        allow_newline = true,
        buttons = Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Sem comentário"), callback = function() UIManager:close(dialog); done(nil) end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local c = dialog:getInputText() or ""
                UIManager:close(dialog)
                done(c)
            end },
        }}, "Janela comentário da notícia"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- 5.1: lista das notícias salvas (notas .md na pasta escolhida).
function Panels.savedItems(w, c, list, on_tap)
    local items = {}
    local tf, mf = regular(0.027), regular(0.022)
    if #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = mf, width = w, fgcolor = c.muted,
            text = T("Nenhuma notícia salva. Na janela de uma notícia, toque em Salvar: ela vira uma nota em Markdown, para ler depois sem internet ou no Obsidian.") })
        return items
    end
    for _, e in ipairs(list) do
        local meta = {}
        if e.feed and e.feed ~= "" then meta[#meta + 1] = e.feed end
        if tonumber(e.saved) then meta[#meta + 1] = T("salva") .. " " .. os.date("%d-%m", tonumber(e.saved)) end
        local vg = VerticalGroup:new{ align = "left",
            cappedBox(tostring(e.title or ""), tf, w, c.text, c.bg, 3),
            text(table.concat(meta, " · "), mf, c.muted, w),
            VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        box.tap_callback = function() on_tap(e) end
        table.insert(items, box)
    end
    return items
end

function Panels.showSaved(plugin)
    local Saved = require("repouso_saved")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = Saved.list(plugin)
    local popup
    popup = Popup:new{
        title = T("Notícias salvas"),
        subtitle = string.format(T("%d nota(s)"), #list),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.savedItems(w, c, list, function(e)
            UIManager:close(popup)
            Panels.showSavedItem(plugin, e)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Notícias"), close = true, callback = function() Panels.showNews(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

function Panels.showSavedItem(plugin, e)
    local body, title, full, comment = require("repouso_saved").read(e)
    if body and comment then body = T("Seu comentário: ") .. comment:gsub("\n", " ") .. "\n" .. body end
    if not body then
        local InfoMessage = require("ui/widget/infomessage")
        UIManager:show(InfoMessage:new{ text = T("A nota não foi encontrada (apagada ou movida).") })
        return Panels.showSaved(plugin)
    end
    local it = { title = title or e.title, feed = e.feed, time = e.time, key = e.key }
    return Panels.showNewsText(plugin, it, body, full, e)
end

function Panels.confirmSavedRemove(plugin, e, pop)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Apagar esta nota da pasta das salvas?") .. "\n\n" .. tostring(e.title or ""),
        ok_text = T("Apagar"),
        cancel_text = T("Cancelar"),
        ok_callback = function()
            require("repouso_saved").remove(plugin, e.key)
            if pop then UIManager:close(pop) end
            Panels.showSaved(plugin)
        end,
    })
end

--- Tamanhos da letra na leitura das notícias (fração do lado menor da tela).
Panels.NEWS_FONTS = { 0.022, 0.024, 0.026, 0.029, 0.032, 0.036 }

Panels.NEWS_FONT_NAMES = { "Bem pequena", "Pequena", "Média", "Grande", "Maior", "Enorme" }

Panels.NEWS_FONT_DEFAULT = 3

function Panels.newsFontIndex(plugin)
    local i = math.floor(tonumber(plugin and plugin:getSetting("news_font")) or Panels.NEWS_FONT_DEFAULT)
    return math.max(1, math.min(#Panels.NEWS_FONTS, i))
end

--- Espaço entre linhas na leitura (fração da letra, como no KOReader).
Panels.NEWS_SPACINGS = { compact = 0.15, normal = 0.3, wide = 0.5 }

--- Estilo do texto da notícia: justificado e espaço entre linhas.
function Panels.newsStyle(plugin)
    local sp = plugin and plugin:getSetting("news_spacing")
    return {
        justified = plugin and plugin:getSetting("news_justify") and true or false,
        line_height = Panels.NEWS_SPACINGS[sp] or Panels.NEWS_SPACINGS.normal,
    }
end

--- Onde cortar `s` antes do byte `limit`: de preferência no fim de uma frase,
--- senão num espaço; sem espaço, num limite de caractere UTF-8.
local function breakBefore(s, limit)
    local sent, space
    local p = 1
    while true do
        local a, b = s:find("%s+", p)
        if not a or a > limit then break end
        if a > 1 and s:sub(a - 1, a - 1):match("[%.!?:;]") then sent = a end
        space = a
        p = b + 1
    end
    if sent and sent > limit * 0.6 then return sent end
    if space and space > 1 then return space end
    local cut = math.max(2, math.min(#s, limit))
    while cut > 2 and s:byte(cut) and s:byte(cut) >= 0x80 and s:byte(cut) < 0xC0 do cut = cut - 1 end
    return cut
end

--- Um parágrafo em caixas de texto que cabem numa página, medidas com a
--- fonte de verdade (com letra grande, um parágrafo pode passar de uma página;
--- antes ele era cortado com "…").
local function paragraphBoxes(para, f, w, fg, bg, max_h, out, depth, style)
    depth = depth or 0
    style = style or {}
    local guard = 0
    while para ~= "" and guard < 400 do
        guard = guard + 1
        local tb = TextBoxWidget:new{ bgcolor = bg, text = para, face = f, width = w, fgcolor = fg,
            justified = style.justified or nil, line_height = style.line_height }
        local h = tb:getSize().h
        if h <= max_h or #para < 8 or depth > 12 then
            table.insert(out, tb)
            return out
        end
        if tb.free then tb:free() end
        local limit = math.max(4, math.floor(#para * max_h / h * 0.92))
        local cut = breakBefore(para, limit)
        local head = para:sub(1, cut - 1):gsub("%s+$", "")
        if head == "" then head, cut = para:sub(1, cut), cut + 1 end
        paragraphBoxes(head, f, w, fg, bg, max_h, out, depth + 1, style)
        para = para:sub(cut):gsub("^%s+", "")
    end
    return out
end

--- Itens do detalhe de uma notícia. body: texto completo (ou o resumo);
--- full = false quando é só o resumo. font_i: índice em Panels.NEWS_FONTS.
function Panels.newsItemContent(w, c, it, now, body, full, font_i, page_h, style)
    local RSS = require("repouso_rss")
    local ratio = Panels.NEWS_FONTS[font_i or Panels.NEWS_FONT_DEFAULT] or Panels.NEWS_FONTS[Panels.NEWS_FONT_DEFAULT]
    page_h = page_h or Popup.fixedBodyHeight()
    local items = {}
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = it.title or "", face = bold(ratio + 0.004), width = w, fgcolor = c.text })
    local meta = { it.feed }
    if it.time then table.insert(meta, os.date("%d-%m-%Y %H:%M", it.time) .. " (" .. RSS.ago(it.time, now) .. ")") end
    table.insert(items, text(table.concat(meta, " · "), regular(0.022), c.muted, w))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    body = body or it.summary
    if body then
        local f = regular(ratio)
        local gap = math.max(Size.span.vertical_default, math.floor(f.size * 0.5))
        -- cada caixa cabe numa página, com folga para o espaço entre parágrafos
        local max_h = math.max(f.size * 2, page_h - gap)
        for line in (body .. "\n"):gmatch("([^\n]*)\n") do
            local fig_url, fig_cap = line:match("^%s*⟦img (%S+)%s?(.-)⟧%s*$")
            if fig_url then
                local fig = Panels.newsFigure(w, c, fig_url, fig_cap, max_h, style)
                if fig then
                    table.insert(items, fig)
                    table.insert(items, VerticalSpan:new{ width = gap })
                end
            elseif line:match("%S") then
                paragraphBoxes((line:gsub("^%s+", ""):gsub("%s+$", "")), f, w, c.text, c.bg, max_h, items, 0, style)
                table.insert(items, VerticalSpan:new{ width = gap })
            end
        end
        if full == false and it.link then
            table.insert(items, text(T("Só o resumo: o texto completo não pôde ser carregado (sem Wi-Fi ou a página não deixou)."), regular(0.022), c.muted, w))
        end
    else
        table.insert(items, text(T("O feed não traz resumo desta notícia."), regular(0.024), c.muted, w))
    end
    return items
end

--- 7.4: uma figura da notícia. Carregada (na memória, `style.figures`): a
--- imagem e a legenda. Senão, uma linha "▣ Figura · toque para ver" (com
--- Wi-Fi ligado, baixa só ela, sem guardar; sem Wi-Fi, só a legenda).
function Panels.newsFigure(w, c, url, cap, max_h, style)
    style = style or {}
    local bb = style.figures and style.figures[url]
    local cf = regular(0.021)
    local g = VerticalGroup:new{ align = "center" }
    if bb and bb ~= false then
        local ok, ImageWidget = pcall(require, "ui/widget/imagewidget")
        if ok then
            local cap_h = (cap and cap ~= "") and math.floor(cf.size * 3.2) or 0
            local iw, ih = bb:getWidth(), bb:getHeight()
            local scale = math.min(1, w / iw, math.max(40, max_h - cap_h) / ih)
            table.insert(g, ImageWidget:new{ image = bb, image_disposable = false,
                width = math.floor(iw * scale), height = math.floor(ih * scale) })
        end
        if cap and cap ~= "" then
            table.insert(g, TextBoxWidget:new{ bgcolor = c.bg, text = cap, face = cf, width = w, fgcolor = c.muted,
                height = math.floor(cf.size * 3.2), height_overflow_show_ellipsis = true })
        end
        return g
    end
    local label = bb == false and T("▣ Figura (não deu para carregar)") or T("▣ Figura · toque para ver")
    local box = VerticalGroup:new{ align = "left",
        text(label, bold(0.021), bb == false and c.muted or c.text, w) }
    if cap and cap ~= "" then
        table.insert(box, TextBoxWidget:new{ bgcolor = c.bg, text = cap, face = cf, width = w, fgcolor = c.muted,
            height = math.floor(cf.size * 2.6), height_overflow_show_ellipsis = true })
    end
    local frame = FrameContainer:new{ bordersize = Size.border.thin, color = c.line, radius = Size.radius.window,
        padding = Size.padding.default, margin = 0, background = c.bg, box }
    if bb ~= false and style.on_figure then frame.tap_callback = function() style.on_figure(url) end end
    return frame
end

--- 7.4: baixa uma figura para a memória (nunca para o disco). Devolve o
--- BlitBuffer já no tamanho da tela, ou nil, erro.
function Panels.fetchFigure(url, w, h)
    local Http = require("repouso_http")
    local RSS = require("repouso_rss")
    local body, err = Http.request(url, { timeout = { 5, 20 }, accept = "image/*" })
    if not body then return nil, err end
    if #body > RSS.MAX_FIGURE_BYTES then return nil, "figura grande demais" end
    local ok, RenderImage = pcall(require, "ui/renderimage")
    if not ok then return nil, "sem leitor de imagens" end
    -- 7.5.1: cabe em w×h sem distorcer. Com o tamanho no cabeçalho, já
    -- decodifica na proporção certa; sem ele, decodifica e reduz depois.
    local iw, ih = Panels.imageSize(body)
    if iw and iw * ih > Panels.FIGURE_MAX_PIXELS then return nil, "figura grande demais" end
    local tw, th
    if iw then
        local s = math.min(1, w / iw, h / ih)
        tw, th = math.max(1, math.floor(iw * s)), math.max(1, math.floor(ih * s))
    end
    local okr, bb = pcall(RenderImage.renderImageData, RenderImage, body, #body, false, tw, th)
    if not okr or not bb then return nil, okr and "imagem inválida" or tostring(bb) end
    if not iw then
        local bw, bh = bb:getWidth(), bb:getHeight()
        local s = math.min(1, w / bw, h / bh)
        if s < 1 then
            local oks, sb = pcall(RenderImage.scaleBlitBuffer, RenderImage, bb,
                math.max(1, math.floor(bw * s)), math.max(1, math.floor(bh * s)), true)
            if oks and sb then bb = sb end
        end
    end
    return bb
end

--- 7.5.1: largura e altura lidas do cabeçalho (PNG, JPEG, GIF, WebP), sem decodificar.
Panels.FIGURE_MAX_PIXELS = 12 * 1000 * 1000
local function be16(s, i) local a, b = s:byte(i, i + 1); return a and b and a * 256 + b end
local function le16(s, i) local a, b = s:byte(i, i + 1); return a and b and b * 256 + a end
function Panels.imageSize(s)
    if type(s) ~= "string" or #s < 30 then return nil end
    if s:sub(1, 8) == "\137PNG\r\n\26\n" then
        local w = be16(s, 17) * 65536 + be16(s, 19)
        local h = be16(s, 21) * 65536 + be16(s, 23)
        if w > 0 and h > 0 then return w, h end
    elseif s:sub(1, 3) == "GIF" then
        local w, h = le16(s, 7), le16(s, 9)
        if w > 0 and h > 0 then return w, h end
    elseif s:sub(1, 4) == "RIFF" and s:sub(9, 12) == "WEBP" then
        local kind = s:sub(13, 16)
        if kind == "VP8 " then
            local w, h = le16(s, 27) % 16384, le16(s, 29) % 16384
            if w > 0 and h > 0 then return w, h end
        elseif kind == "VP8L" then
            local b1, b2, b3, b4 = s:byte(22, 25)
            local w = 1 + b1 + (b2 % 64) * 256
            local h = 1 + math.floor(b2 / 64) + b3 * 4 + (b4 % 16) * 1024
            return w, h
        elseif kind == "VP8X" then
            local function le24(i) local a, b, c = s:byte(i, i + 2); return a + b * 256 + c * 65536 end
            return 1 + le24(25), 1 + le24(28)
        end
    elseif s:byte(1) == 0xFF and s:byte(2) == 0xD8 then
        local i, n = 3, #s
        while i + 8 < n do
            if s:byte(i) ~= 0xFF then return nil end
            local m = s:byte(i + 1)
            if m == 0xFF then i = i + 1
            elseif m == 0xD8 or m == 0x01 or (m >= 0xD0 and m <= 0xD7) then i = i + 2
            else
                if m >= 0xC0 and m <= 0xCF and m ~= 0xC4 and m ~= 0xC8 and m ~= 0xCC then
                    local h, w = be16(s, i + 5), be16(s, i + 7)
                    if w and h and w > 0 and h > 0 then return w, h end
                    return nil
                end
                local len = be16(s, i + 2)
                if not len or len < 2 then return nil end
                i = i + 2 + len
            end
        end
    end
    return nil
end

local function newsOnline()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if not ok then return false end
    local ok2, on = pcall(NetworkMgr.isConnected, NetworkMgr)
    return ok2 and on and true or false
end

--- 7.5: galeria das figuras da notícia: uma por página, em tela cheia. Cada
--- figura só é baixada quando a página dela abre (só na memória; sai junto
--- com a notícia, em `figures`). `list` = { {url, cap} }.
Panels.GALLERY_MAX = 12
function Panels.figureGallery(plugin, list, figures, start)
    local c = colors(plugin)
    local w = Popup.contentWidth(true)
    local page_h = Popup.fixedBodyHeight(0, true)
    local nf = regular(0.02)
    local img_h = page_h - math.floor(nf.size * 2.5)
    local n = math.min(#list, Panels.GALLERY_MAX)
    local function ensure(i)
        local f = list[i]
        if not f or figures[f.url] ~= nil then return end
        if not newsOnline() then return end
        local bb, ferr = Panels.fetchFigure(f.url, w, img_h)
        figures[f.url] = bb or false
        if not bb then pcall(function() require("repouso_log").add("aviso", "figura: " .. tostring(ferr)) end) end
    end
    local function pageOf(i)
        local f = list[i]
        return VerticalGroup:new{ align = "center",
            Panels.newsFigure(w, c, f.url, f.cap, img_h, { figures = figures }),
            text(string.format(T("Figura %d de %d"), i, n) .. (figures[f.url] == nil and not newsOnline() and (" · " .. T("ligue o Wi-Fi")) or ""),
                nf, c.muted, w),
        }
    end
    start = math.max(1, math.min(n, tonumber(start) or 1))
    ensure(start)
    local pages = {}
    for i = 1, n do pages[i] = pageOf(i) end
    local popup = Popup:new{
        title = T("Figuras"),
        subtitle = n < #list and string.format(T("as %d primeiras"), n) or nil,
        colors = c, fixed = true, fullscreen = true, tap_pages = true,
        pages = pages, page = start,
        buttons = { { text = T("‹ Notícia"), close = true, callback = function() end } },
    }
    -- a próxima figura é baixada ao virar a página (uma de cada vez)
    popup.goPage = function(self, k)
        if k >= 1 and k <= n and k ~= self.page then
            ensure(k)
            self.pages[k] = pageOf(k)
        end
        return Popup.goPage(self, k)
    end
    UIManager:show(popup)
    return popup
end

--- Abre uma notícia sempre com o texto completo: o guardado do feed, ou a
--- página dessa notícia baixada agora (só ela, com Wi-Fi ligado).
--- force: tenta baixar o texto completo mesmo com a rede fraca (botão Completo).
function Panels.showNewsItem(plugin, it, force)
    local RSS = require("repouso_rss")
    local dir = plugin:icsDir()
    local body = RSS.loadBody(dir, it)
    local full = body ~= nil and #body >= RSS.FULL_ENOUGH
    -- 6.4: com a rede fraca há pouco (falhas seguidas), não espera a página:
    -- abre o resumo na hora, e o botão Completo tenta de novo
    local okh, Http = pcall(require, "repouso_http")
    local weak = okh and Http.isDown and Http.isDown()
    if not full and it.link and not it.tried and (force or not weak) and newsOnline() then
        local InfoMessage = require("ui/widget/infomessage")
        local msg = InfoMessage:new{ text = T("Carregando o texto completo…") }
        UIManager:show(msg)
        pcall(UIManager.forceRePaint, UIManager)
        local ok, b, f = pcall(RSS.fullText, dir, it, nil, RSS.READ_TIMEOUT)
        UIManager:close(msg)
        if ok then body, full = b, f end
    end
    return Panels.showNewsText(plugin, it, body, full)
end

--- Vizinhas de uma notícia na lista atual (anterior, próxima).
function Panels.newsNeighbors(plugin, it)
    local RSS = require("repouso_rss")
    local shown = Panels.newsShown(plugin)
    local list = shown and shown.items or {}
    local key = RSS.newsKey(it)
    for i, x in ipairs(list) do
        if RSS.newsKey(x) == key then return list[i - 1], list[i + 1] end
    end
    return nil, nil
end

--- Subtítulo da notícia: o grupo do feed, menos quando ele só repete o
--- título ("Notícia  Noticias" no grupo padrão do RSS Reader).
function Panels.newsSubtitle(group)
    if type(group) ~= "string" then return nil end
    local g = group:lower():gsub("\195[\128-\131\160-\163]", "a"):gsub("\195[\141\173]", "i"):gsub("%s+", "")
    if g == "" or g == "noticia" or g == "noticias" or g == "news" or g == "geral" or g == "default" then return nil end
    return group
end

function Panels.showNewsText(plugin, it, body, full, saved_entry)
    local c = colors(plugin)
    -- 5.3.1: a leitura ocupa a tela toda (continua popup: ×, Voltar e botões)
    local w = Popup.contentWidth(true)
    -- 7.3: uma linha de botões (‹ Anterior · Salvar · Mais… · Próxima ›)
    local page_h = Popup.fixedBodyHeight(0, true)
    if not saved_entry then pcall(Panels.markNewsRead, plugin, it) end
    -- 7.4: as figuras, só na memória enquanto a notícia está aberta
    local figures = {}
    local style = Panels.newsStyle(plugin) or {}
    style.figures = figures
    local popup
    local function pagesFor()
        return Popup.paginate(Panels.newsItemContent(w, c, it, os.time(), body, full, Panels.newsFontIndex(plugin), page_h,
            style), page_h, w, true)
    end
    local function rebuild()
        if not popup then return end
        local cur, old = popup.page, popup.pages
        popup.pages = pagesFor()
        popup.page = math.max(1, math.min(#popup.pages, cur))
        popup:build()
        for _, pg in ipairs(old) do if pg.free then pcall(pg.free, pg) end end
        UIManager:setDirty("all", "ui")
    end
    local function loadFigures(urls)
        if not newsOnline() then Popup.toast(T("Ligue o Wi-Fi para ver as figuras."), 3); return end
        for _, url in ipairs(urls) do
            if figures[url] == nil then
                local bb, ferr = Panels.fetchFigure(url, w, page_h)
                figures[url] = bb or false
                if not bb then pcall(function() require("repouso_log").add("aviso", "figura: " .. tostring(ferr)) end) end
            end
        end
        rebuild()
    end
    style.on_figure = function(url) loadFigures({ url }) end
    local fig_urls = {}
    local fig_list = {}
    for inner in tostring(body or ""):gmatch("⟦img (.-)⟧") do
        local u, cap = inner:match("^(%S+)%s*(.*)$")
        u = u or inner
        fig_urls[#fig_urls + 1] = u
        fig_list[#fig_list + 1] = { url = u, cap = cap }
    end
    local nav
    if saved_entry then
        -- lendo uma salva: volta à lista das salvas; Apagar pede confirmação
        nav = {
            { text = T("‹ Salvas"), close = true, callback = function() Panels.showSaved(plugin) end },
        }
    else
        local prev_it, next_it = Panels.newsNeighbors(plugin, it)
        local function open(other)
            return function() require("repouso_safe").call("notícia", Panels.showNewsItem, plugin, other) end
        end
        nav = {
            { text = T("‹ Anterior"), close = true, enabled = prev_it ~= nil, callback = prev_it and open(prev_it) or function() end },
            { text = T("Próxima ›"), close = true, enabled = next_it ~= nil, callback = next_it and open(next_it) or function() end },
        }
    end
    -- a leitura é só aqui, na janela: A− / A+ mudam a letra (fica guardada)
    -- 7.3: ficam no Mais… (keep: a notícia continua aberta)
    local smaller = { text = T("Letra menor (A−)"), keep = true }
    local bigger = { text = T("Letra maior (A+)"), keep = true }
    local tools = { smaller, bigger }
    if not saved_entry then
        table.insert(tools, 1, { text = T("Lista"), callback = function() Panels.showNews(plugin) end })
    end
    if not full and it.link and not saved_entry then
        -- sem Wi-Fi agora: liga e carrega o texto completo
        table.insert(tools, { text = T("Texto completo"), callback = function()
            it.tried = nil
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            local was_on = plugin.wifiOn and plugin.wifiOn()
            local run = function()
                require("repouso_safe").call("notícia", Panels.showNewsItem, plugin, it, true)
                if plugin.saverWifiOff then plugin:saverWifiOff(was_on) end
            end
            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(run) else run() end
        end })
    end
    local function setEnabled()
        local i = Panels.newsFontIndex(plugin)
        smaller.enabled = i > 1
        bigger.enabled = i < #Panels.NEWS_FONTS
    end
    setEnabled()
    if not saved_entry then
        -- 5.1: salvar para ler depois (nota em Markdown, também para o Obsidian)
        local Saved = require("repouso_saved")
        local done = Saved.isSaved(plugin, it)
        local save = { text = done and T("Salva ✓") or T("Salvar"), enabled = not done, close = false }
        local function doSave(comment)
            local InfoMessage = require("ui/widget/infomessage")
            local path, err = Saved.save(plugin, it, body, full, nil, comment)
            if path then
                save.text, save.enabled = T("Salva ✓"), false
                if popup then popup:build(); UIManager:setDirty("all", "ui") end
                local dir = Saved.dir(plugin)
                Popup.toast(T("Salva em ") .. (dir:match("([^/]+)$") or dir), 3)
            else
                UIManager:show(InfoMessage:new{ text = T("Não deu para salvar: ") .. tostring(err) })
            end
        end
        save.callback = function()
            -- 5.3: comentário opcional, que vai no topo da nota
            if plugin:getSetting("news_save_comment") == false then return doSave(nil) end
            Panels.saveCommentDialog(doSave)
        end
        table.insert(nav, 2, save) -- 7.3: entre Anterior e Próxima
    end
    if saved_entry then
        -- lendo uma salva: Apagar pede confirmação (por último, no Mais…)
        tools[#tools + 1] = { text = T("Apagar…"), keep = true, callback = function(pop) Panels.confirmSavedRemove(plugin, saved_entry, pop) end }
    end
    if #fig_urls > 0 then
        -- 7.5: galeria (uma figura por página), não mais todas no meio do texto
        tools[#tools + 1] = { text = string.format(T("Ver as figuras (%d)"), #fig_urls), callback = function()
            if not newsOnline() then Popup.toast(T("Ligue o Wi-Fi para ver as figuras."), 3) end
            Panels.figureGallery(plugin, fig_list, figures, 1)
        end }
    end
    -- 7.3: Mais… antes de "Próxima ›" (a última fica à direita)
    table.insert(nav, saved_entry and #nav + 1 or #nav, Popup.moreButton(tools, T("Notícia")))
    local function resize(delta)
        local cur = Panels.newsFontIndex(plugin)
        local i = math.max(1, math.min(#Panels.NEWS_FONTS, cur + delta))
        if i == cur then return end
        plugin:setSetting("news_font", i)
        setEnabled()
        -- continua mais ou menos no mesmo ponto do texto
        local frac = (popup.page - 1) / math.max(1, #popup.pages)
        local old = popup.pages
        popup.pages = pagesFor()
        popup.page = math.max(1, math.min(#popup.pages, math.floor(frac * #popup.pages) + 1))
        popup:build()
        for _, pg in ipairs(old) do if pg.free then pcall(pg.free, pg) end end
        UIManager:setDirty("all", "ui")
    end
    smaller.callback = function() resize(-1) end
    bigger.callback = function() resize(1) end
    popup = Popup:new{
        title = T("Notícia"),
        subtitle = Panels.newsSubtitle(it.group),
        colors = c,
        fixed = true,
        fullscreen = true,
        tap_pages = true,
        text_select = true, -- 7.4: toque longo seleciona (Copiar, Anotar trecho)
        on_close = function()
            -- as figuras saem da memória com a notícia
            for k, bb in pairs(figures) do
                if bb and bb.free then pcall(bb.free, bb) end
                figures[k] = nil
            end
        end,
        select_actions = Panels.quoteSelectActions(plugin, it.title),
        pages = pagesFor(),
        buttons = nav,
    }
    UIManager:show(popup)
    return popup
end

--- Escolha dos grupos: toque para ligar/desligar (✓).
function Panels.newsGroupItems(w, c, groups, chosen, on_toggle)
    local items = {}
    local on = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do on[t] = true end
    local tf, mf = regular(0.027), regular(0.022)
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = mf, width = w, fgcolor = c.muted,
        text = T("Só os grupos marcados são baixados (com o Wi-Fi ligado, no máximo a cada 3 horas) e aparecem nas notícias.") })
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    for _, g in ipairs(groups) do
        local mark = on[g.title] and "✓" or "○"
        local names = {}
        for i, fd in ipairs(g.feeds) do if i <= 4 then table.insert(names, fd.title) end end
        if #g.feeds > 4 then table.insert(names, string.format("+%d", #g.feeds - 4)) end
        local vg = VerticalGroup:new{ align = "left",
            text(mark .. "  " .. g.title, on[g.title] and bold(0.027) or tf, c.text, w),
            cappedBox(table.concat(names, ", "), mf, w, c.muted, c.bg, 2),
            VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        box.tap_callback = function() on_toggle(g.title) end
        table.insert(items, box)
    end
    return items
end

function Panels.showNewsGroups(plugin, page)
    local RSS = require("repouso_rss")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local groups, source = RSS.groups(plugin:icsDir())
    local popup
    local function toggle(title)
        local cur = plugin:getSetting("news_groups")
        local list, found = {}, false
        for _, t in ipairs(type(cur) == "table" and cur or {}) do
            if t == title then found = true else table.insert(list, t) end
        end
        if not found then table.insert(list, title) end
        plugin:setSetting("news_groups", #list > 0 and list or nil)
        local p = popup and popup.page
        UIManager:close(popup)
        Panels.showNewsGroups(plugin, p)
    end
    local pages = Popup.paginate(Panels.newsGroupItems(w, c, groups, plugin:getSetting("news_groups"), toggle),
        Popup.fixedBodyHeight(), w, true)
    popup = Popup:new{
        title = T("Grupos de notícias"),
        subtitle = source == "rssreader" and "RSS Reader" or "feeds.txt",
        colors = c,
        fixed = true,
        page = (page and page >= 1 and page <= #pages) and page or 1,
        pages = pages,
        buttons = {
            { text = T("‹ Notícias"), close = true, callback = function() Panels.showNews(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

Panels._breakBefore = breakBefore
Panels._paragraphBoxes = paragraphBoxes

end
