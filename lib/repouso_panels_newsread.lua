--[[--
Full screen reading of a news item: font, text in pages, figures and gallery.
Loaded by repouso_panels.lua: require("repouso_panels_newsread")(Panels, P).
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
local colors = P.colors
local regular = P.regular
local text = P.text

--- Font sizes in news reading (fraction of the screen's smaller side).
Panels.NEWS_FONTS = { 0.022, 0.024, 0.026, 0.029, 0.032, 0.036 }

Panels.NEWS_FONT_DEFAULT = 3

function Panels.newsFontIndex(plugin)
    local i = math.floor(tonumber(plugin and plugin:getSetting("news_font")) or Panels.NEWS_FONT_DEFAULT)
    return math.max(1, math.min(#Panels.NEWS_FONTS, i))
end

--- Line spacing in reading (fraction of the font, as in KOReader).
Panels.NEWS_SPACINGS = { compact = 0.15, normal = 0.3, wide = 0.5 }

--- Style of the news text: justified and line spacing.
function Panels.newsStyle(plugin)
    local sp = plugin and plugin:getSetting("news_spacing")
    return {
        justified = plugin and plugin:getSetting("news_justify") and true or false,
        line_height = Panels.NEWS_SPACINGS[sp] or Panels.NEWS_SPACINGS.normal,
    }
end

--- Where to cut `s` before byte `limit`: preferably at the end of a sentence,
--- otherwise at a space; with no space, at a UTF-8 character boundary.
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

--- A paragraph in text boxes that fit on a page, measured with the
--- real font (with large text, a paragraph can exceed a page;
--- before, it was cut with "…").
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

--- Items of a news item's detail. body: full text (or the summary);
--- full = false when it is only the summary. font_i: index in Panels.NEWS_FONTS.
function Panels.newsItemContent(w, c, it, now, body, full, font_i, page_h, style)
    local RSS = require("repouso_rss")
    local ratio = Panels.NEWS_FONTS[font_i or Panels.NEWS_FONT_DEFAULT] or Panels.NEWS_FONTS[Panels.NEWS_FONT_DEFAULT]
    page_h = page_h or Popup.fixedBodyHeight()
    local items = {}
    table.insert(
        items,
        TextBoxWidget:new{
            bgcolor = c.bg,
            text = it.title or "",
            face = bold(ratio + 0.004),
            width = w,
            fgcolor = c.text,
        }
    )
    local meta = { it.feed }
    if it.time then table.insert(meta, os.date("%d/%m/%Y %H:%M", it.time) .. " (" .. RSS.ago(it.time, now) .. ")") end
    table.insert(items, text(table.concat(meta, " · "), regular(0.022), c.muted, w))
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
    body = body or it.summary
    if body then
        local f = regular(ratio)
        local gap = math.max(Size.span.vertical_default, math.floor(f.size * 0.5))
        -- each box fits on a page, with slack for the space between paragraphs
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
            table.insert(
                items,
                text(
                    T(
                        "Só o resumo: sem Wi-Fi ou a página não deixou."
                    ),
                    regular(0.022),
                    c.muted,
                    w
                )
            )
        end
    else
        table.insert(items, text(T("O feed não traz resumo desta notícia."), regular(0.024), c.muted, w))
    end
    return items
end

--- 7.4: a figure of the news item. Loaded (in memory, `style.figures`): the
--- image and caption. Otherwise, a "▣ Figure · tap to view" line (with
--- Wi-Fi on, downloads only it, without saving; without Wi-Fi, only the caption).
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

--- 7.4: downloads a figure to memory (never to disk). Returns the
--- BlitBuffer already at screen size, or nil, error.
function Panels.fetchFigure(url, w, h, peer)
    local Http = require("repouso_http")
    local RSS = require("repouso_rss")
    local body, err = Http.request(url, { timeout = { 5, 20 }, accept = "image/*",
        max_body = RSS.MAX_FIGURE_BYTES, peer = peer })
    if not body then return nil, err end
    if #body > RSS.MAX_FIGURE_BYTES then return nil, "figura grande demais" end
    local ok, RenderImage = pcall(require, "ui/renderimage")
    if not ok then return nil, "sem leitor de imagens" end
    -- 7.5.1: fits in w×h without distorting. With the size in the header, already
    -- decodes at the right ratio; without it, decodes and shrinks afterwards.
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

--- 7.5.1: width and height read from the header (PNG, JPEG, GIF, WebP), without decoding.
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

--- 7.5: gallery of the news item's figures: one per page, full screen. Each
--- figure is only downloaded when its page opens (memory only; leaves together
--- with the news item, in `figures`). `list` = { {url, cap} }.
Panels.GALLERY_MAX = 12
function Panels.figureGallery(plugin, list, figures, start, peer)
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
        local bb, ferr = Panels.fetchFigure(f.url, w, img_h, peer)
        figures[f.url] = bb or false
        if not bb then pcall(function() require("repouso_log").add("aviso", "figura: " .. tostring(ferr)) end) end
    end
    local function pageOf(i)
        local f = list[i]
        return VerticalGroup:new{ align = "center",
            Panels.newsFigure(w, c, f.url, f.cap, img_h, { figures = figures }),
            text(
                string.format(T("Figura %d de %d"), i, n)
                    .. (figures[f.url] == nil and not newsOnline() and (" · " .. T("ligue o Wi-Fi")) or ""),
                nf,
                c.muted,
                w
            ),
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
    -- the next figure is downloaded on turning the page (one at a time)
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

--- Opens a news item always with the full text: the one stored from the feed, or the
--- page of that item downloaded now (only it, with Wi-Fi on).
--- force: tries to download the full text even on a weak network (Full button).
function Panels.showNewsItem(plugin, it, force)
    local RSS = require("repouso_rss")
    local dir = plugin:icsDir()
    local body = RSS.loadBody(dir, it)
    local full = body ~= nil and #body >= RSS.FULL_ENOUGH
    -- 6.4: with a weak network recently (repeated failures), does not wait for the page:
    -- opens the summary right away, and the Full button tries again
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

--- Neighbors of a news item in the current list (previous, next).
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

--- News subtitle: the feed's group, except when it only repeats the
--- title ("Notícia  Noticias" in RSS Reader's default group).
function Panels.newsSubtitle(group)
    if type(group) ~= "string" then return nil end
    local g = group:lower():gsub("\195[\128-\131\160-\163]", "a"):gsub("\195[\141\173]", "i"):gsub("%s+", "")
    if g == "" or g == "noticia" or g == "noticias" or g == "news" or g == "geral" or g == "default" then return nil end
    return group
end

function Panels.showNewsText(plugin, it, body, full, saved_entry)
    local c = colors(plugin)
    -- 5.3.1: reading takes the whole screen (still a popup: ×, Back and buttons)
    local w = Popup.contentWidth(true)
    -- 7.3: one row of buttons (‹ Previous · Save · More… · Next ›)
    local page_h = Popup.fixedBodyHeight(0, true)
    if not saved_entry then pcall(Panels.markNewsRead, plugin, it) end
    -- 7.4: figures, in memory only while the news item is open
    local figures = {}
    local style = Panels.newsStyle(plugin) or {}
    style.figures = figures
    local popup
    local function pagesFor()
        return Popup.paginate(
            Panels.newsItemContent(w, c, it, os.time(), body, full, Panels.newsFontIndex(plugin), page_h, style),
            page_h,
            w,
            true
        )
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
    local peer = require("repouso_rss").peerFor(plugin:icsDir(), it) -- 7.31
    local function loadFigures(urls)
        if not newsOnline() then Popup.brief(T("Ligue o Wi-Fi para ver as figuras."), 3); return end
        for _, url in ipairs(urls) do
            if figures[url] == nil then
                local bb, ferr = Panels.fetchFigure(url, w, page_h, peer)
                figures[url] = bb or false
                if not bb then
                    pcall(function() require("repouso_log").add("aviso", "figura: " .. tostring(ferr)) end)
                end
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
        -- reading a saved one: back to the saved list; Delete asks for confirmation
        nav = {
            { text = T("‹ Salvas"), close = true, callback = function() Panels.showSaved(plugin) end },
        }
    else
        local prev_it, next_it = Panels.newsNeighbors(plugin, it)
        local function open(other)
            return function() require("repouso_safe").call("notícia", Panels.showNewsItem, plugin, other) end
        end
        nav = {
            {
                text = T("‹ Anterior"),
                close = true,
                enabled = prev_it ~= nil,
                callback = prev_it and open(prev_it) or function() end,
            },
            {
                text = T("Próxima ›"),
                close = true,
                enabled = next_it ~= nil,
                callback = next_it and open(next_it) or function() end,
            },
        }
    end
    -- reading happens only here, in the window: A− / A+ change the font (it is saved)
    -- 7.3: they are in More… (keep: the news item stays open)
    local smaller = { text = T("Letra menor (A−)"), keep = true }
    local bigger = { text = T("Letra maior (A+)"), keep = true }
    local tools = { smaller, bigger }
    if not saved_entry then
        table.insert(tools, 1, { text = T("‹ Notícias"), callback = function() Panels.showNews(plugin) end })
    end
    if not full and it.link and not saved_entry then
        -- no Wi-Fi now: turns it on and loads the full text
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
        -- 5.1: save to read later (Markdown note, also for Obsidian)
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
                Popup.brief(T("Salva em ") .. (dir:match("([^/]+)$") or dir), 3)
            else
                UIManager:show(InfoMessage:new{ text = T("Não deu para salvar: ") .. tostring(err) })
            end
        end
        save.callback = function()
            -- 5.3: optional comment, which goes at the top of the note
            if not plugin:getSetting("news_save_comment") then return doSave(nil) end
            Panels.saveCommentDialog(doSave)
        end
        table.insert(nav, 2, save) -- 7.3: between Previous and Next
    end
    if saved_entry then
        -- reading a saved one: Delete asks for confirmation (last, in More…)
        tools[#tools + 1] = {
            text = T("Apagar…"),
            keep = true,
            callback = function(pop) Panels.confirmSavedRemove(plugin, saved_entry, pop) end,
        }
    end
    if #fig_urls > 0 then
        -- 7.5: gallery (one figure per page), no longer all in the middle of the text
        tools[#tools + 1] = { text = string.format(T("Ver as figuras (%d)"), #fig_urls), callback = function()
            if not newsOnline() then Popup.brief(T("Ligue o Wi-Fi para ver as figuras."), 3) end
            Panels.figureGallery(plugin, fig_list, figures, 1, peer)
        end }
    end
    -- 7.3: More… before "Next ›" (the last one stays on the right)
    table.insert(nav, saved_entry and #nav + 1 or #nav, Popup.moreButton(tools, T("Notícia")))
    local function resize(delta)
        local cur = Panels.newsFontIndex(plugin)
        local i = math.max(1, math.min(#Panels.NEWS_FONTS, cur + delta))
        if i == cur then return end
        plugin:setSetting("news_font", i)
        setEnabled()
        -- stays at more or less the same point in the text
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
        text_select = true, -- 7.4: long press selects (Copy, Translate)
        on_close = function()
            -- figures leave memory with the news item
            for k, bb in pairs(figures) do
                if bb and bb.free then pcall(bb.free, bb) end
                figures[k] = nil
            end
        end,
        pages = pagesFor(),
        buttons = nav,
    }
    UIManager:show(popup)
    return popup
end

Panels._breakBefore = breakBefore
end
