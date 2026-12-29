--[[--
Bookshelf cards: Handwritten note, Pinned note and Shortcuts.
Loaded by repouso_cards_data.lua: require("repouso_cards_notes")(D, P).
]]
return function(D, P)
local COUNT = P.COUNT
local Cards = P.Cards
local T = P.T
local cached = P.cached
local onOff = P.onOff
local PANEL = P.PANEL
local panel = P.panel
local panels = P.panels
local tapField = P.tapField

-- =========================================================== Handwritten note
-- the image stays in memory: only one, of the last note and last size
local pic = {}
local function gray(c, d)
    local ok, v = pcall(function() return c:getColor8().a end)
    return ok and tonumber(v) or d
end
local function noteImage(plugin, E, maxw, maxh, rel)
    local l = require("libs/libkoreader-lfs")
    local card = E.ctx.card or {}
    local ink, bg = gray(E.ink, 0), gray(card.bg or E.Kit.CARD_BG, 255)
    if math.abs(ink - bg) < 60 then ink, bg = 0, 255 end
    local HN = require("repouso_handnote")
    local dir = plugin:icsDir() .. "/maos"
    local path = rel:sub(1, 5) == "hand:" and HN.path(dir, rel:sub(6)) or rel:sub(5)
    local key = table.concat({ path, l.attributes(path, "modification") or 0, maxw, maxh, ink, bg }, "|")
    if pic.key == key then return pic.bb end
    if require("repouso_safe").locking then return nil end
    local bb
    if rel:sub(1, 5) == "hand:" then
        local page = HN.load(dir, rel:sub(6))
        bb = page and plugin.HandnoteLock.thumb(page, maxw, maxh)
    else
        local HNotes = require("repouso_handnote_notes")
        local data = HNotes.loadInkAway(path)
        local page = data and HNotes.newestPage(data)
        bb = page and HNotes.renderInkAway(page, tonumber(data.w) or 1000, tonumber(data.h) or 1400, maxw, maxh, true)
    end
    -- in the card's colors: the paper in its background, the ink in its text color
    if bb and not (ink == 0 and bg == 255) then
        local Color8 = require("ffi/blitbuffer").Color8
        local shade = {}
        for v = 0, 255 do shade[v] = Color8(math.floor(ink + (bg - ink) * v / 255 + 0.5)) end
        for y = 0, bb:getHeight() - 1 do
            for x = 0, bb:getWidth() - 1 do bb:setPixel(x, y, shade[bb:getPixel(x, y):getColor8().a]) end
        end
    end
    pic = { key = key, bb = bb } -- the previous one leaves memory when no card uses it anymore
    return bb
end
--- Does the card's note still exist?
local function onDisk(plugin, rel)
    local path = rel:sub(1, 5) == "hand:"
        and require("repouso_handnote").path(plugin:icsDir() .. "/maos", rel:sub(6)) or rel:sub(5)
    return require("libs/libkoreader-lfs").attributes(path, "mode") == "file"
end
D.note = {
    title = "Nota à mão",
    summary = "A nota à mão mais nova, do Repouso ou do Ink Away. Funciona sem rede.",
    category = "fun",
    fields = {
        onOff("caption", "A data", true),
        tapField { { "open", "esta nota" }, { "new", "uma nota à mão nova" }, PANEL },
    },
    newest = function(plugin, now)
        return cached(plugin, "note", now, function()
            local c = plugin.HandnoteLock.newest(plugin:icsDir() .. "/maos", false)
            local books = require("repouso_handnote_notes").inkAwayBooks(plugin)
            if books[1] and (not c or books[1].mtime > c.mtime) then
                return { rel = "ink:" .. books[1].path, mtime = books[1].mtime }
            end
            return c and { rel = "hand:" .. c.id, mtime = c.mtime, id = c.id } or false
        end) or nil
    end,
    signature = function(plugin) local n = D.note.newest(plugin, os.time()); return n and n.rel .. n.mtime or "" end,
    sampleImage = function(maxw, maxh)
        local HN = require("repouso_handnote")
        local p = HN.new(300, 160)
        for k = 0, 2 do
            HN.begin(p, 10, 30 + k * 45, 4, 0)
            for x = 10, 290 - k * 60, 6 do HN.extend(p, x, 30 + k * 45 + math.floor(12 * math.sin(x / 9 + k))) end
            HN.finish(p)
        end
        return require("repouso_main").HandnoteLock.thumb(p, maxw, maxh)
    end,
    render = function(E, plugin, ctx, now)
        local W = E.W
        local title = T("Nota à mão")
        local n = plugin and D.note.newest(plugin, now)
        if plugin and not n then
            return Cards.build(E, {
                kicker = title,
                big = "+",
                word = title,
                alt = T("Nota"),
                fixed = 2,
                line = { title, T("Toque para escrever") },
                empty = T("Toque para escrever"),
            })
        end
        local label = n and (n.id and require("repouso_handnote").idDate(n.id) or os.date("%d/%m/%Y", n.mtime))
            or title
        if E.level == "line" or (E.h and E.h < E.lineH(14, false, E.ref) * 2) then
            return Cards.build(E, { kicker = title, big = label:match("^%S+"), word = title, fixed = 2, line = { title, label } })
        end
        local cap_h = E.lineH(12, false, 100) + 4
        local caption = Cards.opt(ctx, "caption", true) and (not E.h or E.h > cap_h * 4) and E.cols >= 12
        local h = (E.h or math.floor(E.w * 0.7)) - (caption and cap_h or 0)
        local bb
        if n then
            local ok, b = pcall(noteImage, plugin, E, E.w, h, n.rel)
            bb = ok and b or nil
        else
            local ok, b = pcall(D.note.sampleImage, E.w, h)
            bb = ok and b or nil
        end
        if not bb then
            return Cards.build(
                E,
                { kicker = title, big = label:match("^%S+"), word = title, fixed = 2, line = { title, label }, empty = label }
            )
        end
        local g = W.VG:new{
            align = "center",
            require("ui/widget/imagewidget"):new{
                image = bb,
                image_disposable = false,
                width = bb:getWidth(),
                height = bb:getHeight(),
                original_in_nightmode = false,
            },
        }
        if caption then
            local s = E.s; E.s = 100 -- the caption doesn't grow over the note
            g[#g + 1] = E.text(label, 12, E.muted)
            E.s = s
        end
        return g
    end,
    tap = function(plugin, ctx)
        local t = Cards.opt(ctx, "tap", "open")
        if t == "panel" then return panel(plugin) end
        -- 7.28: as in the Notes tab: Ink Away would open its notebook, on the last page
        if t == "new" then return plugin:runAction({ note_draw = true }) end
        local n = D.note.newest(plugin, os.time())
        if n and not onDisk(plugin, n.rel) then -- deleted after the card was read: the newest remaining
            D.reset()
            n = D.note.newest(plugin, os.time())
        end
        if n then return require("repouso_handnote_notes").open(plugin, n.rel) end
        return plugin:openHandnote()
    end,
}

-- ========================================================== Pinned note
--- The first pinned note that is on the Kindle; with a single synced
--- note, that one. { rel, name, blocks, sig }.
local function pinned(plugin, now)
    return cached(plugin, "pin", now, function()
        local VN = require("repouso_vaultnotes")
        local lfs = require("libs/libkoreader-lfs")
        local sc = VN.scope(plugin)
        if not sc then return false end
        local pins = sc.note and { sc.note } or plugin:getSetting("notes_pinned")
        for _, rel in ipairs(type(pins) == "table" and pins or {}) do
            local a = type(rel) == "string"
                and not rel:find("..", 1, true)
                and rel:lower():match("%.md$")
                and lfs.attributes(sc.dir .. "/" .. rel)
            if a and a.mode == "file" then
                local v = VN.viewData(sc.dir, rel)
                return {
                    rel = rel,
                    name = VN.title(rel),
                    blocks = v.blocks or {},
                    cut = v.cut_after, -- a huge note: how many lines there are is not known
                    sig = rel .. (a.modification or 0) .. ":" .. (a.size or 0),
                }
            end
        end
        return false
    end) or nil
end
local function pinModel(n, opts)
    if not n then
        return {
            kicker = T("Nota fixada"),
            icon = "pin_on",
            big = T("Fixar"),
            word = T("Nota fixada"),
            line = { T("Nota fixada") },
            empty = T("Fixe uma nota na aba Notas do Repouso, com o botão Fixar"),
        }
    end
    -- 7.26: the name as on the other screens (dates with "/"), also to find the
    -- repeated title at the top of the note
    local VN = require("repouso_vaultnotes")
    local name = VN.shown(n.name)
    local function flat(s) return (VN.shown(s):gsub("[%s_]+", " "):gsub("^ ", ""):gsub(" $", "")) end
    local rows, open, total = {}, 0, 0
    for i, b in ipairs(n.blocks) do
        if b.task == "open" then open = open + 1 end
        -- the repeated title at the top of the note takes no room
        local skip = (i == 1 and b.heading and flat(b.text) == flat(name))
            or (opts.what == "open" and b.task ~= "open")
        if not skip then total = total + 1 end
        if not skip and #rows < 40 then
            local t = b.text
            if #t > 400 then t = t:sub(1, 400):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
            rows[#rows + 1] = { text = t }
        end
    end
    local m = {
        kicker = name,
        big = open > 0 and tostring(open) or T("Nota"),
        word = open > 0 and T("a fazer") or name,
        uncounted = n.cut,
        empty = opts.what == "open" and T("Nada a fazer nesta nota") or T("A nota está vazia."),
        sections = { { rows = rows, total = total, wrap = true } },
        line = { name },
        fixed = 1,
        more = not n.cut and total > 1 and total - 1 or 0,
    }
    if rows[1] then m.line[2] = rows[1].text end
    return m
end
D.pin = {
    title = "Nota fixada",
    summary = "O texto da nota que você fixou na aba Notas, com as caixas de marcar. Funciona sem rede.",
    category = "fun",
    fields = { COUNT,
        { key = "what", label = "Mostrar", default = "all", values = {
            { "all", "a nota toda" }, { "open", "só o que falta fazer" } } },
        tapField{ { "open", "esta nota" }, { "notes", "as Notas no painel" }, PANEL } },
    signature = function(plugin) local n = pinned(plugin, os.time()); return n and n.sig or "" end,
    model = function(plugin, ctx, _, now)
        return pinModel(pinned(plugin, now), { what = Cards.opt(ctx, "what", "all") })
    end,
    sample = function()
        return pinModel({ name = T("Lista da feira"), blocks = {
            { text = "○ " .. T("Comprar café"), task = "open" },
            { text = "✓ " .. T("Devolver os livros"), task = "done" },
            { text = "○ " .. T("Regar as plantas"), task = "open" },
        } }, {})
    end,
    tap = function(plugin, ctx)
        local t = Cards.opt(ctx, "tap", "open")
        local n = t == "open" and pinned(plugin, os.time())
        if n then return panels().showNote(plugin, n.rel) end
        return panel(plugin, t ~= "panel" and "notes" or nil)
    end,
}

-- ============================================================== Shortcuts
local SHORTCUTS = {
    { "panel", "Painel", "nav_hoje", function(p) return panel(p) end },
    { "note", "Nota à mão", "hn_caneta", function(p) return p:openHandnote() end },
    { "task", "Nova tarefa", "qa_nova_tarefa", function(p) return p:runAction({ new_task = true }) end },
    { "stand", "Relógio de mesa", "qa_relogio", function(p) return p:openStand() end },
    { "agenda", "Agenda", "qa_agenda", function(p) return p:showAgendaPopup() end },
    { "news", "Notícias", "qa_noticias", function(p) return panels().showNews(p) end },
    { "weather", "Clima", "qa_clima", function(p) return p:showWeatherPopup() end },
    { "games", "Jogos", "jogo_outros", function(p) return p:openGames() end }, -- 7.26
}
local SHORT_DEFAULT = { panel = true, note = true, task = true, stand = true }
D.shortcuts = {
    title = "Atalhos do Repouso",
    summary = "Abrem o painel, a nota à mão, uma tarefa nova, o relógio de mesa e mais.",
    category = "actions",
    fields = (function()
        local f = { onOff("names", "Os nomes", true) }
        for _, s in ipairs(SHORTCUTS) do f[#f + 1] = onOff("s_" .. s[1], s[2], SHORT_DEFAULT[s[1]] or false) end
        return f
    end)(),
    render = function(E, _, ctx)
        local W = E.W
        local list = {}
        for _, s in ipairs(SHORTCUTS) do
            if Cards.opt(ctx, "s_" .. s[1], SHORT_DEFAULT[s[1]] or false) then list[#list + 1] = s end
        end
        if #list == 0 then list[1] = SHORTCUTS[1] end
        -- each shortcut at least 9 mm on a side: when it doesn't fit, fewer go in
        local side = 59
        pcall(function() side = math.floor(require("device").screen:getDPI() * 9 / 25.4) end)
        local H = E.h or side * 2
        if E.free_h then H = math.min(H, math.floor(side * 1.7)) end
        local cols_max = math.max(1, math.floor(E.w / side))
        local rows_max = math.max(1, math.floor(H / side))
        local n = math.min(#list, cols_max * rows_max)
        -- the split with the squarest slots
        local cols, best = math.min(n, cols_max), nil
        for c = 1, math.min(n, cols_max) do
            local r = math.ceil(n / c)
            if r <= rows_max then
                local v = math.min(E.w / c, H / r)
                if not best or v > best or (v == best and n % c == 0) then best, cols = v, c end
            end
        end
        local rows = math.ceil(n / cols)
        local cw, ch = math.floor(E.w / cols), math.floor(H / rows)
        -- the name below, if it fits whole in all
        local names = Cards.opt(ctx, "names", true)
        -- and at the largest text size they fit in
        local ns = 100
        for _, try in ipairs({ 150, 135, 120, 110 }) do
            local fits = ch >= E.lineH(12, false, try) + side
            for i = 1, n do fits = fits and E.measure(T(list[i][2]), 12, false, try) <= cw - 6 end
            if fits then ns = try; break end
        end
        local lines, lh = {}, E.lineH(12, false, ns)
        local s = E.s; E.s = ns
        if names and ch >= lh * 2 + 24 then
            local most = 1
            for i = 1, n do
                lines[i] = E.wrap(T(list[i][2]), 12, E.ink, false, cw - 4, 2)
                most = math.max(most, #lines[i])
                for _, l in ipairs(lines[i]) do if E.measure(l.text, 12) > cw - 4 then names = false end end
            end
            if ch < lh * most + 28 then names = false end
            lh = lh * most
        else names = false end
        E.s = s
        local icon = math.max(16, math.min(math.floor(cw * 0.6), ch - (names and lh + 8 or 4), 110))
        local g, regions = W.VG:new{ align = "left" }, {}
        for r = 1, rows do
            local line = W.HG:new{ align = "center" }
            for c = 1, cols do
                local i = (r - 1) * cols + c
                if i <= n then
                    local cell = W.VG:new{ align = "center" }
                    cell[1] = E.icon(list[i][3], icon) or E.text(T(list[i][2]):sub(1, 1), 26, E.ink, true, cw)
                    if names then for _, l in ipairs(lines[i]) do cell[#cell + 1] = l end end
                    line[#line + 1] = W.Center:new{ dimen = W.Geom:new{ w = cw, h = ch }, cell }
                    regions[#regions + 1] = { id = list[i][1], x = (c - 1) * cw, y = (r - 1) * ch, w = cw, h = ch }
                end
            end
            g[#g + 1] = line
        end
        if ctx.set_tap_regions then ctx.set_tap_regions(regions) end
        return g
    end,
    tap = function(plugin, ctx)
        for _, s in ipairs(SHORTCUTS) do if s[1] == ctx.tapped_region then return s[4](plugin) end end
        return panel(plugin)
    end,
}
end
