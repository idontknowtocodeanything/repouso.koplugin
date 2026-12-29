--[[--
7.34: the optional tabs Recipes and Games, in the design of Tasks and News.
Only draws: what to show comes ready in `ctx.tab_data` (repouso_tabs.lua).
Loaded by repouso_view.lua; `Tabs.recipes` and `Tabs.games` return the body of the page.
]]
local Tabs = {}

local function install(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
local Style = require("repouso_style")

-- with few games, the line and its drawing grow up to here
local GAME_MAX, DRAWING_MAX = 64, 48
local FOOT_GAP = 6 -- above each row of buttons

-- the title: one line, in smaller letters if needed (`single`), or up to two
local function titleBox(text, width, single)
    if single then return P.fitLine({ text = text, fgcolor = C.TEXT, max_width = width }, C.FACE_REGULAR, Style.TYPE.body[1], Style.TYPE.body[2]) end
    local f = face(C.FACE_REGULAR, DashboardView.tsize("body"))
    local one = TextWidget:new{ text = text, face = f, fgcolor = C.TEXT }
    if one:getSize().w <= width then return one end
    one:free()
    return TextBoxWidget:new{ text = text, face = f, width = width, fgcolor = C.TEXT, alignment = "left",
        height = 2 * math.floor((1 + 0.3) * f.size + 0.5), height_overflow_show_ellipsis = true }
end

--- One line, `h` tall: [drawing or mark] title, the note on the right.
local function line(it, width, h, action, lead, single)
    local gap = Style.px(12)
    local row, left = HorizontalGroup:new{ align = "center" }, width
    if lead then
        row[1], row[2] = lead, HorizontalSpan:new{ width = gap }
        left = left - lead:getSize().w - gap
    end
    local note = it.note and it.note ~= "" and TextWidget:new{ text = it.note,
        face = face(C.FACE_REGULAR, fsize(0.024, 8)), fgcolor = C.SUBTLE, max_width = math.floor(left * 0.4) }
    local nw = note and note:getSize().w + gap or 0
    row[#row + 1] = LeftContainer:new{ dimen = Geom:new{ w = left - nw, h = h }, titleBox(it.title or "", left - nw, single) }
    if note then row[#row + 1] = RightContainer:new{ dimen = Geom:new{ w = nw, h = h }, note } end
    return hitbox(row, action)
end

local function data(ctx, page)
    local d = type(ctx.tab_data) == "table" and ctx.tab_data[page]
    return type(d) == "table" and type(d.rows) == "table" and d or nil
end

local function message(ctx, text, buttons, width)
    return DashboardView.emptyState(ctx, text, buttons, width, face(C.FACE_REGULAR, fsize(0.027, 9)))
end

-- [ ‹ ]  2 / 3  [ › ]; the side with no page is empty
local function pager(page, pages, width, h)
    local f, side = face(C.FACE_BOLD, DashboardView.tsize("body")), math.floor(width / 4)
    local bb = Size.border.button or Size.border.thin * 2
    local function cell(text, w, step)
        local b = step and bb or 0
        local c = CenterContainer:new{ dimen = Geom:new{ w = w - 2 * b, h = h - 2 * b },
            TextWidget:new{ text = text, face = f, fgcolor = C.TEXT } }
        if not step then return c end
        return hitbox(FrameContainer:new{ bordersize = bb, color = C.TEXT, radius = Size.radius.window, padding = 0, margin = 0,
            background = C.BG, c }, { tab_page = step })
    end
    return HorizontalGroup:new{ align = "center",
        page > 1 and cell("‹", side, -1) or cell("", side),
        cell(page .. " / " .. pages, width - 2 * side),
        page < pages and cell("›", side, 1) or cell("", side),
    }
end

--- Puts the `items` ({ h, build, with_next }) on the current sheet and, at the bottom of
--- the page, the arrows (only when they do not all fit) and the buttons.
local function sheets(ctx, items, acts, width, height)
    local gap = Style.px(FOOT_GAP)
    local buttons, bh = DashboardView.actionRow(acts, width)
    local function split(room)
        local out, used = { { h = 0 } }, 0
        for i, it in ipairs(items) do
            local need = it.h + (it.with_next and items[i + 1] and items[i + 1].h or 0)
            if used + need > room and #out[#out] > 0 then out[#out + 1], used = { h = 0 }, 0 end
            used = used + it.h
            local sheet = out[#out]
            sheet[#sheet + 1], sheet.h = it, used
        end
        return out
    end
    local room = height - bh - gap
    local list, page = split(room), 1
    if #list > 1 then
        room = room - bh - gap
        list = split(room)
        page = math.max(1, math.min(#list, math.floor(tonumber(ctx.tab_page) or 1)))
    end
    ctx.tab_page = page -- main.lua keeps the sheet that was really drawn
    local group = VerticalGroup:new{ align = "left" }
    for _, it in ipairs(list[page]) do group[#group + 1] = it.build() end
    group[#group + 1] = VerticalSpan:new{ width = math.max(0, room - list[page].h) + gap }
    if #list > 1 then
        group[#group + 1] = pager(page, #list, width, bh)
        group[#group + 1] = VerticalSpan:new{ width = gap }
    end
    group[#group + 1] = buttons
    return group
end

--- Recipes: the started ones first, under "Continuar"; one tap goes back to the step.
function Tabs.recipes(ctx, width, height)
    local d = data(ctx, "recipes")
    if not d then return message(ctx, T("Não deu para abrir as receitas."), nil, width) end
    if #d.rows == 0 then
        local ways = {}
        if d.receive ~= false then ways[1] = { T("Receber do celular"), { recipes_receive = true } } end
        if d.cloud then ways[#ways + 1] = { T("Sincronizar ›"), { recipes_sync = true } } end
        return message(ctx, T("Envie a primeira receita pelo celular."), ways[1] and ways, width)
    end
    -- every line has room for a name of two lines: the sheets do not depend on the names
    local size = face(C.FACE_REGULAR, DashboardView.tsize("body")).size
    local h = math.max(Style.touchMin(), 2 * math.floor((1 + 0.3) * size + 0.5) + Style.px(8))
    local items, started = {}, math.min(tonumber(d.started) or 0, #d.rows)
    local label_h = started > 0 and sectionLabel("X", width, nil, true):getSize().h
    local function label(text)
        local above = #items > 0 and Style.px(5) or 0 -- the rule does not touch the name above
        items[#items + 1] = { h = above + label_h, with_next = true, build = function()
            return VerticalGroup:new{ align = "left", VerticalSpan:new{ width = above },
                sectionLabel(DashboardView.upper(T(text)), width, nil, true) }
        end }
    end
    for i, r in ipairs(d.rows) do
        if i == 1 and started > 0 then label("Continuar") elseif i == started + 1 and started > 0 then label("Outras") end
        items[#items + 1] = { h = h, build = function()
            local mark = i <= started and TextWidget:new{ text = "▸", face = face(C.FACE_BOLD, DashboardView.tsize("body")), fgcolor = C.TEXT }
            return line(r, width, h, { recipe = r.id, cook = r.cook and true or false }, mark or nil)
        end }
    end
    local acts = { { T(d.sort == "name" and "por nome ⇅" or "recentes ⇅"), { recipes_sort = true } } }
    if d.cloud then acts[2] = { T("Sincronizar ›"), { recipes_sync = true } } end
    if d.receive ~= false then acts[#acts + 1] = { T("Receber ›"), { recipes_receive = true } } end
    return sheets(ctx, items, acts, width, height)
end

-- the drawing shows even with the panel icons off, like in the game list
local function drawing(name, size)
    local on = DashboardView.icons_enabled
    DashboardView.icons_enabled = true
    local w = DashboardView.icon("jogo_" .. tostring(name or "outros"):gsub("^jogo_", ""), size)
    DashboardView.icons_enabled = on
    return w
end

--- Games: the last one opened first, each with its drawing.
function Tabs.games(ctx, width, height)
    local d = data(ctx, "games")
    if not d then return message(ctx, T("Esta página não abriu."), nil, width) end
    local acts = { { T("Mostrar na lista") .. " ›", { games_choose = true } } }
    if d.store then acts[2] = { T("Mais jogos no Storefront") .. " ›", { games_store = true } } end
    local min_h = Style.touchMin()
    local room = height - min_h - Style.px(FOOT_GAP) -- without the buttons
    local h = math.max(min_h, math.min(math.floor(room / math.max(1, #d.rows)), Style.px(GAME_MAX)))
    local side, items = math.min(h - Style.px(12), Style.px(DRAWING_MAX)), {}
    for i, g in ipairs(d.rows) do
        items[i] = { h = h, build = function() return line(g, width, h, { game = g.key }, drawing(g.icon, side), true) end }
    end
    return sheets(ctx, items, acts, width, height)
end

DashboardView._PAGE_BUILDERS.recipes, DashboardView._PAGE_BUILDERS.games = Tabs.recipes, Tabs.games
end

return setmetatable(Tabs, { __call = function(_, ...) return install(...) end })
