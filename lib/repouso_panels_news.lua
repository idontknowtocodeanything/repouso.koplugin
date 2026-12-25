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
        table.insert(
            items,
            TextBoxWidget:new{
                bgcolor = c.bg,
                text = hint or T("Ainda sem notícias. Conecte o Wi-Fi e toque em Atualizar."),
                face = regular(0.026),
                width = w,
                fgcolor = c.muted,
            }
        )
        return items
    end
    local last_day
    local n = os.date("*t", now)
    local yesterday = os.date("%Y-%m-%d", os.time{ year = n.year, month = n.month, day = n.day - 1, hour = 12 })
    for _, it in ipairs(list) do
        local day = it.time and os.date("%Y-%m-%d", it.time) or "?"
        if day ~= last_day then
            last_day = day
            local label
            if not it.time then label = T("SEM DATA")
            elseif day == os.date("%Y-%m-%d", now) then label = T("HOJE")
            elseif day == yesterday then label = T("ONTEM")
            else label = os.date("%d/%m/%Y", it.time) end
            if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
            table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        end
        -- já lida: título mais claro e "✓" antes do feed
        local g = VerticalGroup:new{
            align = "left",
            cappedBox(it.title, tf, w, it.read and c.muted or c.text, c.bg, 3),
        }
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
    -- 7.30: gravada junto com as próximas, minutos depois (ou ao sair do KOReader)
    if plugin.setSoft then plugin:setSoft("news_read", list) else plugin:setSetting("news_read", list) end
    local D = package.loaded["repouso_main"]
    if type(D) == "table" then D.settings_rev = (D.settings_rev or 0) + 1 end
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

--- 7.30: digitar o endereço de um feed. Ele vai para feeds.txt, o grupo dele
--- fica escolhido e as notícias são baixadas; `done`: depois disso.
function Panels.addFeedDialog(plugin, done)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Endereço das notícias (RSS)"),
        input = "",
        input_hint = "https://…/rss",
        description = T("Fica em koreader/repouso/feeds.txt. Muitos endereços? No computador, cole lá, um por linha."),
        buttons = Popup.tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Adicionar"), is_enter_default = true, callback = function()
                local group, why = require("repouso_rss").addFeed(plugin:icsDir(), dialog:getInputText())
                if not group then -- a janela fica, com o que foi digitado
                    Popup.brief(T(why == "url" and "O endereço deve começar com https://."
                        or "Não deu para gravar em feeds.txt."), 4)
                    return
                end
                UIManager:close(dialog)
                local list = {}
                for _, t in ipairs(plugin:getSetting("news_groups") or {}) do
                    if t ~= group then list[#list + 1] = t end
                end
                list[#list + 1] = group
                plugin:setSetting("news_groups", list)
                plugin:refreshPanel()
                plugin:refreshNewsInteractive(done)
            end },
        }}, "Janela endereço das notícias")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- Sem nenhum feed: onde pôr as listas (na janela e na aba).
function Panels.newsNoFeeds()
    return T(
        "Nenhum feed ainda. Adicione no plugin RSS Reader ou em koreader/repouso/feeds.txt, um endereço por linha."
    )
end

--- 7.25: aberta por cima da aba Notícias (com as abas ligadas), a janela não
--- repete Jornal do dia e Atualizar, que estão no alto da aba.
function Panels.overNewsTab(plugin)
    local scr = plugin and plugin.standby_screen
    return scr ~= nil and scr.page == "news" and scr.pagesOn ~= nil and scr:pagesOn() and true or false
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
        hint = Panels.newsNoFeeds()
    elseif not plugin:newsConfigured() then
        hint = T("Escolha em Grupos quais grupos de feeds aparecem aqui.")
    elseif plugin.diag and plugin.diag.news_error and not (shown and #shown.items > 0) then
        hint = T("Erro na última atualização: ") .. plugin.explainError(plugin.diag.news_error, "news", "quiet")
    end
    local sub = source == "rssreader" and "RSS Reader" or "RSS"
    local unread = Panels.newsUnread(shown)
    if shown and #shown.items > 0 then
        -- 6.4: quantas ainda não foram abertas
        sub = sub
            .. " · "
            .. (
                unread == 0 and T("todas lidas")
                or unread == 1 and T("1 nova")
                or string.format(T("%d novas"), unread)
            )
    end
    local upd = shown and Popup.updatedText(shown.fetched_at)
    if upd then sub = sub .. " · " .. upd end
    local groups_b = {
        text = T("Grupos"),
        close = true,
        enabled = #groups > 0,
        callback = function() Panels.showNewsGroups(plugin) end,
    }
    local saved_b = { text = T("Salvas"), close = true, callback = function() Panels.showSaved(plugin) end }
    -- 6.4: todas lidas de uma vez (as próximas novas ficam fáceis de ver)
    local read_b = { text = T("Lidas ✓"), close = true, enabled = unread > 0, callback = function()
        local n = Panels.markAllNewsRead(plugin, shown and shown.items)
        Panels.showNews(plugin)
        if (n or 0) > 0 then
            Popup.brief(n == 1 and T("1 marcada como lida") or string.format(T("%d marcadas como lidas"), n))
        end
    end }
    local buttons = { groups_b, saved_b, read_b }
    if not Panels.overNewsTab(plugin) or not (shown and #shown.items > 0) then
        buttons = {
            {
                groups_b,
                {
                    text = T("Atualizar"),
                    close = true,
                    enabled = plugin:newsConfigured(),
                    callback = function()
                        plugin:refreshNewsInteractive(function() Panels.showNews(plugin) end)
                    end,
                },
                saved_b,
            },
            {
                -- 7.1: todas as notícias num arquivo, no leitor do KOReader
                {
                    text = T("Jornal do dia"),
                    close = true,
                    enabled = shown ~= nil and #shown.items > 0,
                    callback = function() Panels.openDigest(plugin, shown) end,
                },
                read_b,
            },
        }
    end
    -- 7.30: sem feeds nem notícias, só o que dá para fazer (7.31: nem grupo escolhido)
    if #groups > 0 and not plugin:newsConfigured() and not (shown and #shown.items > 0) then
        buttons = { groups_b, saved_b }
    elseif #groups == 0 and not (shown and #shown.items > 0) then
        buttons = { { text = T("Adicionar endereço ›"), close = true, callback = function()
            Panels.addFeedDialog(plugin, function() Panels.showNews(plugin) end)
        end }, saved_b }
    end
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
        buttons = buttons,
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
    local I18n = require("repouso_i18n")
    local wd, mo = I18n.names("WEEKDAYS")[d.wday] or "", I18n.names("MONTHS")[d.month] or ""
    local list = {}
    for _, it in ipairs(items or {}) do
        if type(it.title) == "string" and it.title:match("%S") then list[#list + 1] = it end
    end
    local g = VerticalGroup:new{ align = "center" }
    local function add(w) g[#g + 1] = w end
    add(VerticalSpan:new{ width = math.floor(bh * 0.03) })
    add(box(T("Edição de") .. " " .. (I18n.lang == "en" and wd or wd:lower()), face(regular, 0.022), gray, "center", 1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
    add(box(T("Jornal do dia"), face(bold, 0.058), black, "center", 2))
    add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
    add(line(3)); add(VerticalSpan:new{ width = 3 }); add(line(1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.012) })
    add(
        box(
            I18n.lang == "en" and I18n.dayMonth(now) .. ", " .. d.year
                or string.format(T("%d de %s de %d"), d.day, mo, d.year),
            face(regular, 0.026),
            black,
            "center",
            1
        )
    )
    add(VerticalSpan:new{ width = math.floor(bh * 0.012) })
    add(line(1))
    add(VerticalSpan:new{ width = math.floor(bh * 0.025) })
    for i = 1, math.min(3, #list) do
        if i > 1 then
            add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
            add(LineWidget:new{ dimen = Geom:new{ w = math.floor(iw * 0.3), h = 1 }, background = gray })
            add(VerticalSpan:new{ width = math.floor(bh * 0.015) })
        end
        add(
            box(
                list[i].title,
                i == 1 and face(bold, 0.032) or face(regular, 0.027),
                black,
                "center",
                i == 1 and 4 or 3
            )
        )
    end
    local inner = FrameContainer:new{
        bordersize = 0, padding = 0, margin = 0, background = white,
        CenterContainer:new{ dimen = Geom:new{ w = iw, h = bh - 2 * pad - 4 - math.floor(bh * 0.06) }, g },
    }
    local foot = box(
        #list == 1 and T("1 notícia") or string.format(T("%d notícias"), #list),
        face(regular, 0.022),
        gray,
        "center",
        1
    )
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
    pcall(
        function()
            require("repouso_log").info(
                string.format(
                    "jornal: capa %dx%d · png %s · capa do livro %s",
                    bw,
                    bh,
                    okw and "ok" or ("falhou (" .. tostring(werr) .. ")"),
                    okc and tostring(cerr) or ("falhou (" .. tostring(cerr) .. ")")
                )
            )
        end
    )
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
    if not path then Popup.brief(T("Não deu para montar o jornal: ") .. tostring(n)); return nil end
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
        modal = true, -- a notícia continua aberta embaixo
        input = "",
        input_hint = T("Comentário (opcional)"),
        description = T("Vai no topo da nota, como um destaque do Obsidian."),
        allow_newline = true,
        buttons = Popup.tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Sem comentário"), callback = function() UIManager:close(dialog); done(nil) end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local c = dialog:getInputText() or ""
                UIManager:close(dialog)
                done(c)
            end },
        }}, "Janela comentário da notícia")),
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
        table.insert(
            items,
            TextBoxWidget:new{
                bgcolor = c.bg,
                face = regular(0.026),
                width = w,
                fgcolor = c.muted,
                text = T(
                    "Nenhuma notícia salva. Na janela de uma notícia, toque em Salvar: ela vira uma nota em "
                        .. "Markdown, para ler depois sem internet ou no Obsidian."
                ),
            }
        )
        return items
    end
    for _, e in ipairs(list) do
        local meta = {}
        if e.feed and e.feed ~= "" then meta[#meta + 1] = e.feed end
        if tonumber(e.saved) then meta[#meta + 1] = T("salva") .. " " .. os.date("%d/%m", tonumber(e.saved)) end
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
        subtitle = #list == 1 and T("1 nota") or string.format(T("%d notas"), #list),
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
    Popup.confirm({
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

--- Escolha dos grupos: toque para ligar/desligar (✓).
function Panels.newsGroupItems(w, c, groups, chosen, on_toggle)
    local items = {}
    local on = {}
    for _, t in ipairs(type(chosen) == "table" and chosen or {}) do on[t] = true end
    local tf, mf = regular(0.027), regular(0.022)
    table.insert(
        items,
        TextBoxWidget:new{
            bgcolor = c.bg,
            face = mf,
            width = w,
            fgcolor = c.muted,
            text = T(
                "Só os grupos marcados são baixados (com o Wi-Fi ligado, no máximo a cada 3 horas) e aparecem nas "
                    .. "notícias."
            ),
        }
    )
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    for _, g in ipairs(groups) do
        local mark = on[g.title] and "☑" or "☐"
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
        -- 7.24: aberta pela aba Notícias: ela se refaz quando a janela sair da frente
        if plugin.standby_screen then plugin.standby_screen._render_stale = true end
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
            -- 7.30: mais um endereço (com o RSS Reader, a lista é a dele)
            source ~= "rssreader" and { text = T("Adicionar endereço ›"), close = true, callback = function()
                Panels.addFeedDialog(plugin, function() Panels.showNews(plugin) end)
            end } or nil,
        },
    }
    UIManager:show(popup)
    return popup
end

end
