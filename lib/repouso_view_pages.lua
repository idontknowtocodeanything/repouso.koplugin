--[[--
Painel com páginas (Semana, Tarefas, Notícias), rodapé, pílulas e cartões de leitura.
Carregado por repouso_view.lua: require("repouso_view_pages")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local Widget = P.Widget
local buildTopBar = P.buildTopBar
local eventRow = P.eventRow
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local logger = P.logger
local mark = P.mark
local sectionLabel = P.sectionLabel
local startOfDay = P.startOfDay

--- Pontos das páginas do painel ("● ○ ○ ○"); o toque num ponto vai à página.
-- (a página Leitura saiu na 4.5.0: cartões, barras da semana e a janela
-- "Leitura da semana" mostram o mesmo sem uma página a mais)
-- 6.6.1: Notas (as anotações do Obsidian e os outros plugins)
DashboardView.PAGES = { "today", "week", "tasks", "notes", "news" }

--- 7.26: as páginas na ordem escolhida (`order`: ajuste page_order; nil, a de
--- sempre). Nome desconhecido ou repetido sai; página que falta vai para o fim.
function DashboardView.pagesIn(order)
    if type(order) ~= "table" then return DashboardView.PAGES end
    local known, out = {}, {}
    for _, p in ipairs(DashboardView.PAGES) do known[p] = true end
    for _, list in ipairs({ order, DashboardView.PAGES }) do
        for _, p in ipairs(list) do
            if known[p] then known[p] = nil; out[#out + 1] = p end
        end
    end
    return out
end

DashboardView.PAGE_TITLES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias" }

-- Barra de abas embaixo, como a barra de navegação do SimpleUI: ícone (Solar)
-- e nome; a aba atual em negrito com um traço grosso em cima.
local NAV_ICONS =
    { today = "nav_hoje", week = "nav_semana", tasks = "nav_tarefas", notes = "nav_notas", news = "qa_noticias" }

local function pageDots(ctx, width)
    local pages = ctx.pages or DashboardView.PAGES
    local f = face(C.FACE_REGULAR, fsize(0.021, 8))
    local bf = face(C.FACE_BOLD, fsize(0.021, 8))
    local isz = math.floor(f.size * 1.25)
    -- 7.3: marcador da aba atual com 3 px e célula de no mínimo 64 px (alvo de toque)
    local Style = require("repouso_style")
    local bar_h = math.max(2, Style.px(Style.RULE))
    local tab_h = Style.px(Style.TAB_H)
    local row = HorizontalGroup:new{ align = "top" }
    local extra = 0 -- 7.3: o que a barra cresceu para chegar a 64 px
    -- 6.6.2: a última aba fecha o painel (o toque fora das áreas não fecha mais)
    local close = ctx.mode == "standby"
    -- 6.6.6: e a penúltima abre os ajustes do Repouso por cima do painel
    local cell_w = math.floor(width / math.max(1, #pages + (close and 2 or 0)))
    for _, p in ipairs(pages) do
        local cur = p == (ctx.page or "today")
        local tw = TextWidget:new{
            text = T(DashboardView.PAGE_TITLES[p] or p),
            face = cur and bf or f,
            fgcolor = cur and C.TEXT or C.SUBTLE,
            bold = cur or nil,
            max_width = cell_w,
        }
        local cell = VerticalGroup:new{
            align = "center",
            LineWidget:new{
                dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h },
                background = cur and C.TEXT or C.BG,
            },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(NAV_ICONS[p] or "nav_hoje", isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, tw)
        extra = math.max(extra, tab_h - cell:getSize().h)
        table.insert(
            row,
            hitbox(
                CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell },
                { page = p }
            )
        )
    end
    local function plainCell(icon_name, label, action)
        local cell = VerticalGroup:new{ align = "center",
            LineWidget:new{ dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h }, background = C.BG },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(icon_name, isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, TextWidget:new{ text = T(label), face = f, fgcolor = C.SUBTLE, max_width = cell_w })
        table.insert(
            row,
            hitbox(
                CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell },
                action
            )
        )
    end
    if close then
        plainCell("nav_mais", "Mais", { panel_more = true }) -- 7.6.4: modelos, relógios e ajustes
        plainCell("nav_fechar", "Fechar", { close_panel = true })
    end
    local group = VerticalGroup:new{
        align = "left",
        LineWidget:new{
            dimen = Geom:new{ w = width, h = Size.line.thin },
            background = DashboardView.bands ~= false and C.LINE or C.BG,
        }, -- 7.6.4
        row,
    }
    local out = mark("pages", group, ctx.page or "today")
    out.tab_extra = extra
    return out
end

DashboardView.pageDots = pageDots

--- 7.3: a barra de abas cresceu até 64 px (o desenho fica no meio da
--- célula): o espaço acima dela encolhe a metade que cresceu em cima, nunca
--- a barra. O respiro entre o conteúdo e o traço da aba fica o da 7.2.
function DashboardView.tabGap(dots, gap)
    local extra = dots and tonumber(dots.tab_extra) or 0
    return math.max(Size.span.vertical_large or 0, gap - math.floor(extra / 2))
end

--- Rodapé da tela de descanso: filete fino, cadeado e como voltar. É o que
--- separa à primeira vista a tela de descanso (Kindle bloqueado) do painel
--- (que tem as abas e áreas tocáveis no mesmo lugar).
local function lockFooter(ctx, width)
    if not ctx.lock_hint then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.021, 8))
    local isz = math.floor(f.size * 1.15)
    local icon = DashboardView.icon("cadeado", isz)
    local gap = icon and math.max(4, math.floor(isz * 0.4)) or 0
    local tw = TextWidget:new{ text = ctx.lock_hint, face = f, fgcolor = C.MUTED,
        max_width = width - (icon and (isz + gap) or 0) }
    local h = math.max(isz, tw:getSize().h)
    local row = icon and HorizontalGroup:new{ align = "center", icon, HorizontalSpan:new{ width = gap }, tw }
        or HorizontalGroup:new{ align = "center", tw }
    return VerticalGroup:new{ align = "center",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.LINE },
        VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = h }, row },
    }
end

DashboardView.lockFooter = lockFooter

local ACCENTS = { ["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["é"] = "É", ["ê"] = "Ê", ["í"] = "Í",
    ["ó"] = "Ó", ["ô"] = "Ô", ["õ"] = "Õ", ["ú"] = "Ú", ["ç"] = "Ç", ["ñ"] = "Ñ", ["ü"] = "Ü" }

--- Maiúsculas também nas letras acentuadas ("amanhã" → "AMANHÃ").
function DashboardView.upper(s)
    s = tostring(s or ""):upper()
    return (s:gsub("\195[\128-\191]", function(c) return ACCENTS[c] or c end))
end

--- Semana: os próximos 7 dias, um bloco por dia.
--- Ponto ou barra de cantos arredondados (nada de tamanho zero).
local function pill(w, h, color)
    w, h = math.max(1, math.floor(w)), math.max(1, math.floor(h))
    -- o tamanho vem do filho: o FrameContainer do KOReader ignora width/height
    -- no getSize (só os usa para pintar)
    return FrameContainer:new{ width = w, height = h, bordersize = 0, padding = 0, margin = 0,
        radius = math.floor(math.min(w, h) / 2), background = color,
        Widget:new{ dimen = Geom:new{ w = w, h = h } } }
end

DashboardView.pill = pill

--- 6.0.2: ponto vazado (só o contorno): dia congelado da sequência do SimpleUI.
local function ring(d, color, bg)
    d = math.max(4, math.floor(d))
    local b = math.max(2, math.floor(d / 6))
    return FrameContainer:new{ bordersize = b, color = color, background = bg, padding = 0, margin = 0,
        radius = math.floor(d / 2), Widget:new{ dimen = Geom:new{ w = d - 2 * b, h = d - 2 * b } } }
end
DashboardView.ring = ring

--- Barra de progresso arredondada: trilho cinza e a parte feita em preto.
local function progressPill(frac, width, h)
    frac = math.max(0, math.min(1, frac or 0))
    local done = math.floor(width * frac + 0.5)
    local track = pill(width, h, C.LINE)
    if done < h then return track end -- menos que um ponto: só o trilho
    return OverlapGroup:new{ dimen = Geom:new{ w = width, h = h }, track, pill(done, h, C.TEXT) }
end

DashboardView.progressPill = progressPill


--[==[ 7.3: a linha "mais N tarefas ›" / "mais N compromissos ›" quando a
     lista corta (o toque abre a janela com tudo) ]==]
local function moreHeight()
    local f = face(C.FACE_BOLD, fsize(0.025, 9))
    return math.max(math.floor(f.size * 1.8), require("repouso_style").touchMin())
end
local function moreRow(n, one, many, width, action)
    local f = face(C.FACE_BOLD, fsize(0.025, 9))
    local h = moreHeight()
    local txt = n == 1 and T(one) or string.format(T(many), n)
    return hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = h },
        TextWidget:new{ text = txt .. " ›", face = f, fgcolor = C.TEXT, max_width = width } }, action), h
end

local function buildWeekPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local ff = face(C.FACE_REGULAR, fsize(0.024, 8))
    local time_w = DashboardView.timeWidth(rf)
    local by_day = {}
    local today = startOfDay(ctx.now)
    for _, ev in ipairs(ctx.events or {}) do
        local d = math.max(today, startOfDay(ev.start))
        if d < today + 14 * 86400 then
            by_day[d] = by_day[d] or {}
            table.insert(by_day[d], ev)
        end
    end
    local strip, strip_h
    if ctx.week_page_strip ~= false then
        local count = {}
        for d, list in pairs(by_day) do count[d] = #list end
        strip, strip_h = DashboardView.weekPageStrip(ctx, width, count)
    end
    local total = 0
    for _, list in pairs(by_day) do total = total + #list end
    -- 7.26: o compromisso número `n`, na ordem da página: a janela abre nele
    local function nextEvent(n)
        for i = 0, 13 do
            local list = by_day[startOfDay(today + i * 86400 + 12 * 3600)] or {}
            if n <= #list then return list[n] end
            n = n - #list
        end
    end
    local label_h = sectionLabel("X", width):getSize().h
    local free_h = math.floor(ff.size * 1.8)
    -- 7.25: a linha tem no mínimo 40 px, para o dedo; o que não couber fica em "mais N compromissos ›"
    local base_h = math.floor(rf.size * 1.55)
    local min_h = math.max(base_h, require("repouso_style").px(40))
    -- 7.30: sem calendário, o botão que liga um no lugar dos dias livres (os feriados ficam)
    local connect = ctx.calendar_empty_hint and ctx.mode ~= "screensaver" and DashboardView.emptyState(ctx,
        T("Ligue um calendário para ver seus compromissos aqui."),
        { { T("Adicionar calendário ›"), "calendar" } }, width, rf) or nil
    if connect then max_h = max_h - connect:getSize().h - Size.span.vertical_large end
    -- os 7 dias sempre aparecem (os livres numa linha discreta); com espaço
    -- sobrando, seguem os dias com eventos da semana seguinte
    -- 7.3: devolve também quantos compromissos couberam
    local function fill(limit, air, row_h)
        air = air or 0 -- 7.18: a sobra vira respiro entre os dias
        row_h = row_h or min_h
        local g = VerticalGroup:new{ align = "left" }
        local used, shown, days = 0, 0, 0
        if strip then
            table.insert(g, strip)
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
            used = strip_h + Size.span.vertical_large
        end
        local next_header = false
        local any_day = false
        for i = 0, 13 do
            local d = startOfDay(today + i * 86400 + 12 * 3600)
            local list = by_day[d]
            local name = DashboardView.upper(DashboardView.dayLabel(d + 12 * 3600, ctx.now))
            if i >= 7 and list and not next_header then
                if used + label_h * 3 > limit then break end
                next_header = true
                table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large })
                table.insert(g, sectionLabel(T("SEMANA SEGUINTE"), width))
                used = used + label_h + Size.span.vertical_large
            end
            if list then
                if used + label_h + math.max(label_h, row_h) + (any_day and Size.span.vertical_default + air or 0) > limit then
                    break
                end
                -- 7.0.2: um respiro entre os dias
                if any_day then
                    table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default + air })
                    used = used + Size.span.vertical_default + air
                end
                any_day, days = true, days + 1
                table.insert(g, sectionLabel(name, width, nil, true))
                used = used + label_h
                for _, ev in ipairs(list) do
                    local row, h = eventRow(ev, ctx, width, rf, time_w, row_h)
                    if used + h > limit then break end
                    table.insert(g, hitbox(row, { event = ev }))
                    used = used + h
                    shown = shown + 1
                end
            elseif i < 7 and not connect then
                if used + free_h > limit then break end
                table.insert(
                    g,
                    LeftContainer:new{
                        dimen = Geom:new{ w = width, h = free_h },
                        TextWidget:new{
                            text = DashboardView.sentence(name) .. "  ·  " .. T("livre"),
                            face = ff,
                            fgcolor = C.SUBTLE,
                            max_width = width,
                        },
                    }
                )
                used = used + free_h
            end
        end
        return g, shown, days, limit - used
    end
    local function airy(limit)
        local g, shown, days, spare = fill(limit)
        -- 7.24: cabe tudo: a linha cresce até o alvo de toque, como nas Tarefas
        local rh
        if shown == total and shown > 0 then
            rh = math.min(math.max(min_h, require("repouso_style").touchMin()), min_h + math.floor(spare / shown))
            local g1, shown1, _, spare1 = fill(limit, 0, rh)
            if shown1 == shown then g, spare = g1, spare1 else rh = nil end
        end
        local air = days > 1 and math.min(Size.span.vertical_large, math.floor(spare / days)) or 0
        if air < 2 then return g, shown end
        local g2, shown2 = fill(limit, air, rh)
        if shown2 < shown then return g, shown end
        return g2, shown2
    end
    local g, shown = airy(max_h)
    if shown < total then
        -- 7.3: a lista cortou: monta de novo com lugar para "mais N compromissos ›"
        g, shown = airy(max_h - moreHeight())
        if shown == 0 and min_h > base_h then -- tela baixa: a linha encolhe antes de não mostrar nenhum
            min_h = base_h
            g, shown = airy(max_h - moreHeight())
        end
        table.insert(g, (moreRow(total - shown, "mais 1 compromisso", "mais %d compromissos", width,
            { week = true, first = nextEvent(shown + 1) })))
    end
    table.insert(group, g)
    if connect then
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(group, connect)
    end
    return group
end

local TASK_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "upcoming", "POR VIR · PRÓXIMOS 7 DIAS", true }, { "later", "PRÓXIMOS PRAZOS" }, { "waiting", "AGUARDANDO" },
}

--- 6.0.2: "+ Nova tarefa" logo no alto: um toque abre o teclado.
local function newTaskRow(width)
    local row, h = DashboardView.actionRow(DashboardView.PAGE_ACTIONS.tasks({ task_list = true }), width)
    return VerticalGroup:new{ align = "left", row, VerticalSpan:new{ width = Size.span.vertical_large } },
        h + Size.span.vertical_large
end

--- Linhas de tarefas por grupo até `max_h`; `tap` = cada linha abre a tarefa.
--- `k` (5.7): escala da letra (1 = a da página Tarefas).
local function taskRows(group, sel, width, max_h, parts, tap, k, row_h)
    k = k or 1
    local rf = face(C.FACE_REGULAR, fsize(0.027 * k, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022 * k, 8))
    local used, any = 0, false
    local shown, total = 0, 0 -- 7.3: quantas couberam e quantas há
    local listed = {}
    local label_h = sectionLabel("X", width):getSize().h
    for _, part in ipairs(parts) do
        local list = sel[part[1]] or {}
        total = total + #list
        local h = row_h or math.floor(rf.size * 1.7)
        if #list > 0 and used + label_h + math.max(label_h, h) + (any and Size.span.vertical_default or 0) <= max_h then
            -- 7.0.2: um respiro entre os grupos
            if any then
                table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
                used = used + Size.span.vertical_default
            end
            any = true
            -- 7.0.3: o TaskNotes dá outros nomes aos grupos (sem data…)
            table.insert(
                group,
                sectionLabel(
                    T(sel.labels and sel.labels[part[1]] or part[2]) .. (part[3] and " (" .. #list .. ")" or ""),
                    width,
                    nil,
                    true
                )
            )
            used = used + label_h
            for _, it in ipairs(list) do
                if used + h > max_h then break end
                local due = it.due_text
                -- 7.26: em "Para hoje", só a hora ou o atraso (o "hoje" o título já diz)
                if part[1] == "today" and (due == "hoje" or due == T("hoje")) then due = nil end
                local due_w = 0
                local due_widget
                if due then
                    due_widget = TextWidget:new{
                        text = "  " .. due,
                        face = sf,
                        fgcolor = it.overdue and C.TEXT or C.SUBTLE,
                        bold = it.overdue or nil,
                        max_width = math.floor(width * 0.35),
                    }
                    due_w = due_widget:getSize().w
                end
                local row = HorizontalGroup:new{
                    align = "center",
                    LeftContainer:new{
                        dimen = Geom:new{ w = width - due_w, h = h },
                        TextWidget:new{
                            text = "□  " .. (it.title or ""),
                            face = rf,
                            fgcolor = C.TEXT,
                            max_width = width - due_w,
                        },
                    },
                }
                if due_widget then
                    table.insert(row, RightContainer:new{ dimen = Geom:new{ w = due_w, h = h }, due_widget })
                end
                table.insert(group, tap and hitbox(row, { task = it }) or row)
                used = used + h
                shown = shown + 1
                listed[shown] = it
            end
        end
    end
    return used, any, shown, total, listed
end


--- Tarefas: foco, para hoje, próximas, prazos, aguardando e projetos.
local function buildTasksPage(ctx, width, max_h, titled)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(C.FACE_REGULAR, fsize(0.027, 9))
    local sel = ctx.task_list
    if not sel then
        -- 7.3 (Q5): estado vazio com os botões que resolvem (sem caminho de menu)
        table.insert(group, DashboardView.emptyState(ctx, T("Suas tarefas aparecem aqui."),
            -- 7.25: o TaskNotes mora no cofre: sem cofre, o botão não teria o que mostrar
            { { T("Conectar o Mindwtr ›"), "mindwtr" }, ctx.has_vault and { T("Usar o TaskNotes ›"), "tasknotes" } or nil },
            width, rf))
        return group
    end
    local add_h = 0
    if not titled then group[1], add_h = newTaskRow(width) end
    -- 7.3: se a lista corta, monta de novo com lugar para "mais N tarefas ›"
    -- 7.25: a linha tem no mínimo 40 px, para o dedo
    local base_h = math.floor(rf.size * 1.7)
    local min_h = math.max(base_h, require("repouso_style").px(48)) -- 7.31: para o dedo
    local rows_g = VerticalGroup:new{ align = "left" }
    local used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h, TASK_PARTS, true, nil, min_h)
    local more_h = 0
    if shown == n_tasks and n_tasks > 0 then -- 7.9.2: com espaço, a linha cresce até o alvo de toque
        local spare = max_h
            - add_h
            - used
            - ((ctx.tasks_page_projects ~= false and #(sel.projects or {}) > 0) and rf.size * 6 or 0)
        local rh = math.min(
            math.max(min_h, require("repouso_style").touchMin()),
            math.floor(min_h + math.max(0, spare) / n_tasks)
        )
        rows_g = VerticalGroup:new{ align = "left" }
        used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h, TASK_PARTS, true, nil, rh)
    elseif shown < n_tasks then
        more_h = moreHeight()
        rows_g = VerticalGroup:new{ align = "left" }
        used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h - more_h, TASK_PARTS, true, nil, min_h)
        if shown == 0 and min_h > base_h then -- tela baixa: a linha encolhe antes de não mostrar nenhuma
            rows_g = VerticalGroup:new{ align = "left" }
            used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h - more_h, TASK_PARTS, true, nil, base_h)
        end
    end
    table.insert(group, rows_g)
    if shown < n_tasks then
        local n, first = shown + 1, nil -- 7.26: a primeira que ficou de fora: a janela abre nela
        for _, part in ipairs(TASK_PARTS) do
            local list = sel[part[1]] or {}
            if n >= 1 and n <= #list then first = list[n] end
            n = n - #list
        end
        table.insert(group, (moreRow(n_tasks - shown, "mais 1 tarefa", "mais %d tarefas", width,
            { tasks = true, first = first })))
        used = used + more_h
        -- o que sobrar fica vazio: os projetos não entram depois do "mais"
        max_h = used + add_h
    end
    used = used + add_h
    -- projetos ativos com o andamento, no espaço que sobrar
    -- 7.0.2: opcional (Ajustes da página Tarefas)
    local projects = ctx.tasks_page_projects ~= false and sel.projects or {}
    local label_h = sectionLabel("X", width):getSize().h
    local pf = face(C.FACE_REGULAR, fsize(0.025, 9))
    local ph = math.floor(pf.size * 1.45) + math.max(4, math.floor(pf.size * 0.32)) + math.floor(pf.size * 0.6)
    if #projects > 0 and used + label_h + ph + Size.span.vertical_default <= max_h then
        if any then
            table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
            used = used + Size.span.vertical_default
        end
        any = true
        table.insert(group, sectionLabel(T("PROJETOS"), width, nil, true))
        used = used + label_h
        -- cada projeto: nome à esquerda, "7 de 9" à direita e a barra embaixo
        local cf = face(C.FACE_REGULAR, fsize(0.021, 8))
        local bar_h = math.max(4, math.floor(pf.size * 0.32))
        local line_h = math.floor(pf.size * 1.45)
        local row_h = line_h + bar_h + math.floor(pf.size * 0.6)
        for _, pr in ipairs(projects) do
            if used + row_h > max_h then break end
            local done, total = pr.done or 0, math.max(pr.total or 0, pr.done or 0)
            local count =
                TextWidget:new{ text = string.format(T("%d de %d"), done, total), face = cf, fgcolor = C.SUBTLE }
            local cw = count:getSize().w
            local head = OverlapGroup:new{
                dimen = Geom:new{ w = width, h = line_h },
                LeftContainer:new{
                    dimen = Geom:new{ w = width, h = line_h },
                    TextWidget:new{
                        text = pr.title or "",
                        face = pf,
                        fgcolor = C.TEXT,
                        max_width = math.max(10, width - cw - 12),
                    },
                },
                RightContainer:new{ dimen = Geom:new{ w = width, h = line_h }, count },
            }
            local item = VerticalGroup:new{
                align = "left",
                head,
                VerticalSpan:new{ width = 2 },
                progressPill(total > 0 and done / total or 0, width, bar_h),
                VerticalSpan:new{ width = math.max(0, row_h - line_h - bar_h - 2) } }
            table.insert(group, hitbox(item, { projects = true }))
            used = used + row_h
        end
    end
    if not any then
        -- 7.0.4: TaskNotes escolhido, mas a pasta das tarefas ainda não chegou
        local msg = sel.missing
                and T(
                    "As tarefas do TaskNotes ainda não estão no Kindle. Sincronize o cofre (Ajustes desta página). "
                        .. "No servidor, a pasta do cofre precisa ser a de cima, a que tem a pasta .obsidian."
                )
            or T("Nenhuma tarefa.")
        table.insert(group, TextBoxWidget:new{ text = msg, face = rf, width = width, fgcolor = C.SUBTLE })
    end
    return group
end

--- Painel sem agenda: as tarefas ocupam o meio (o toque abre a janela de tarefas).
local function buildTasksFill(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local _, any = taskRows(group, ctx.fill_tasks, width, max_h, TASK_PARTS, false)
    if not any then return nil end
    return group
end

--- Texto em até `max` linhas, com "…" se passar; mede e usa só as linhas
--- que o texto ocupa (sem linha vazia embaixo).
local function boxLines(txt, f, color, width, max)
    local lh = math.floor((1 + 0.3) * f.size + 0.5)
    local box = TextBoxWidget:new{ text = txt or "", face = f, width = width, fgcolor = color,
        alignment = "left", height = max * lh, height_overflow_show_ellipsis = true }
    -- getAllLineCount: as linhas do texto inteiro (getVisLineCount devolve
    -- as que CABEM, sempre `max`: a manchete curta ficava com uma linha vazia)
    local okn, nl = pcall(function() return box:getAllLineCount() end)
    if okn and nl and nl >= 1 and nl < max then
        box:free()
        box = TextBoxWidget:new{ text = txt or "", face = f, width = width, fgcolor = color,
            alignment = "left", height = nl * lh }
    end
    return box
end

--- Rótulo do dia de uma notícia: HOJE, ONTEM ou a data.
function DashboardView.newsDayLabel(t, now)
    if not t then return T("SEM DATA") end
    local d = startOfDay(t)
    local today = startOfDay(now)
    if d >= today then return T("HOJE") end
    if d >= startOfDay(today - 43200) then return T("ONTEM") end
    return os.date("%d/%m", t)
end

--[[ Notícias (6.4; 7.5.1): em cima, os botões Jornal do dia e Atualizar;
     depois a contagem de novas e a hora da atualização e as manchetes,
     todas do mesmo tamanho, separadas por dia com os mesmos rótulos das
     outras páginas. O toque numa manchete abre a notícia. ]]
local function buildNewsPage(ctx, width, max_h, titled)
    local group = VerticalGroup:new{ align = "left" }
    local tf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local mf = face(C.FACE_REGULAR, fsize(0.020, 7))
    local items = ctx.news_items or {}
    if #items == 0 then
        -- 7.24: o botão do que falta (os grupos ou baixar); sem feeds, só o texto
        table.insert(group, DashboardView.emptyState(ctx, ctx.news_hint or T("Nenhuma notícia guardada ainda."),
            ctx.news_action and { ctx.news_action }, width, tf))
        return group
    end
    local gap = Size.span.vertical_large
    local more_h = math.floor(tf.size * 1.8)
    local used = more_h
    local function fits(w) return used + w:getSize().h <= max_h end
    local function add(w) table.insert(group, w); used = used + w:getSize().h end
    local function meta(it)
        return TextWidget:new{
            text = (it.read and "✓ " or "") .. (it.meta or ""),
            face = mf,
            fgcolor = C.SUBTLE,
            max_width = width,
        }
    end
    -- 7.5.1: Jornal do dia e Atualizar em cima, botões grandes com borda
    -- (um toque cada); embaixo, a manchete principal e as outras por dia
    -- 7.18: na linha do título, quando cabem
    if not titled then
        add((DashboardView.actionRow(DashboardView.PAGE_ACTIONS.news(ctx), width)))
        add(VerticalSpan:new{ width = gap })
    end
    if ctx.news_status then
        add(TextWidget:new{ text = ctx.news_status, face = mf, fgcolor = C.SUBTLE, max_width = width })
    end
    -- a manchete principal: a primeira não lida (todas lidas: nenhuma)
    local lead
    for _, it in ipairs(items) do if not it.read then lead = it; break end end
    if lead then
        local hg = math.floor(gap / 2)
        local cell = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap },
            boxLines(lead.title, face(C.FACE_BOLD, fsize(0.034, 11)), C.TEXT, width, 3) }
        if lead.summary and lead.summary ~= "" and lead.summary ~= lead.title then
            table.insert(cell, VerticalSpan:new{ width = hg })
            table.insert(cell, boxLines(lead.summary, tf, C.MUTED, width, 3))
        end
        table.insert(cell, VerticalSpan:new{ width = hg })
        table.insert(cell, meta(lead))
        table.insert(cell, VerticalSpan:new{ width = gap })
        if fits(cell) then
            add(hitbox(cell, { news_item = lead }))
        else
            cell:free()
            lead = nil
        end
    end
    local last_label
    for _, it in ipairs(items) do
        local label = it ~= lead and DashboardView.newsDayLabel(it.time, ctx.now or os.time())
        local cell = label and VerticalGroup:new{ align = "left" }
        if label and label ~= last_label then
            table.insert(cell, VerticalSpan:new{ width = gap })
            table.insert(cell, sectionLabel(label, width, nil, true))
        end
        if cell then
            table.insert(
                cell,
                hitbox(
                    VerticalGroup:new{
                        align = "left",
                        boxLines(it.title, tf, it.read and C.SUBTLE or C.TEXT, width, 2),
                        meta(it),
                        VerticalSpan:new{ width = gap },
                    },
                    { news_item = it }
                )
            )
            if not fits(cell) then
                cell:free()
                break
            end
            last_label = label
            add(cell)
        end
    end
    table.insert(
        group,
        hitbox(
            LeftContainer:new{
                dimen = Geom:new{ w = width, h = more_h },
                TextWidget:new{
                    text = T("Todas as notícias ›"),
                    face = face(C.FACE_BOLD, fsize(0.024, 8)),
                    fgcolor = C.TEXT,
                    max_width = width,
                },
            },
            { news = true }
        )
    )
    return group
end

-- a página Notas entra aqui por repouso_view_notes.lua
local PAGE_BUILDERS = { week = buildWeekPage, tasks = buildTasksPage, news = buildNewsPage }

--- Margens de baixo e espaço acima do rodapé, iguais em TODAS as telas
--- (Hoje, Semana, Tarefas e os modelos da tela de descanso). Ajustáveis no
--- menu: subir o rodapé (0–5, passos de 2% da altura) e o espaço entre o
--- conteúdo e o rodapé (0 pequeno, 1 médio, 2 grande).
function DashboardView.footerMetrics(ctx)
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin = math.floor(math.min(sw, sh) * 0.06)
    -- embaixo, um pouco mais: o texto da barra de cima já fica alguns pixels
    -- abaixo da margem; assim a tinta fica à mesma distância da borda
    local margin_b = margin + math.floor(margin * 0.11)
    local lift = math.max(0, math.min(5, math.floor(tonumber(ctx.footer_lift) or 0)))
    margin_b = margin_b + math.floor(sh * 0.02 * lift)
    local gap_k = ({ [0] = 0.022, [1] = 0.04, [2] = 0.06 })[math.floor(tonumber(ctx.footer_gap) or 1)] or 0.04
    local gap = math.max(Size.span.vertical_large * 2, math.floor(sh * gap_k))
    return margin, margin_b, gap
end

local function buildPage(ctx, width, height)
    local top = buildTopBar(ctx, width)
    local dots = pageDots(ctx, width)
    local title_f = face(C.FACE_BOLD, fsize(0.045, 14))
    local title = TextWidget:new{
        text = T(DashboardView.PAGE_TITLES[ctx.page] or ""),
        face = title_f,
        fgcolor = C.TEXT,
        max_width = width,
    }
    local _, _, dots_gap = DashboardView.footerMetrics(ctx)
    dots_gap = DashboardView.tabGap(dots, dots_gap)
    -- 6.0.1: os dois espaços que entram de fato (com 3, a página ficava
    -- mais curta e centralizada: lembrete e abas 5 px fora do lugar da Hoje)
    local fixed = top:getSize().h + title:getSize().h + dots:getSize().h + Size.span.vertical_large * 2 + dots_gap
    local acts = DashboardView.PAGE_ACTIONS[ctx.page] and DashboardView.PAGE_ACTIONS[ctx.page](ctx)
    local head = acts and DashboardView.titleRow(title, acts, width)
    local ok, body = pcall(PAGE_BUILDERS[ctx.page], ctx, width, height - fixed, head ~= nil)
    if not ok then
        logger.warn("Repouso: erro ao montar página:", body)
        body = TextWidget:new{
            text = T("Esta página não abriu."),
            face = face(C.FACE_REGULAR, fsize(0.026, 9)),
            fgcolor = C.SUBTLE,
        }
    end
    local spare = math.max(0, height - fixed - body:getSize().h)
    return VerticalGroup:new{ align = "left",
        top,
        head or VerticalGroup:new{ align = "left", VerticalSpan:new{ width = Size.span.vertical_large },
            title, VerticalSpan:new{ width = Size.span.vertical_large } },
        body,
        VerticalSpan:new{ width = spare + dots_gap },
        dots,
    }
end

--- 5.7: painel com as tarefas em destaque: foco, hoje, próximas ações e
--- prazos, em letra maior, logo abaixo do relógio e do clima. Cada linha
--- abre a tarefa; sem nada pendente, uma linha curta (e o resto é da agenda).
local FOCUS_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "later", "PRÓXIMOS PRAZOS" },
}
function DashboardView.buildTaskFocus(ctx, width, max_h, min_row)
    local sel = ctx.task_focus
    if type(sel) ~= "table" then return nil end
    local group = VerticalGroup:new{ align = "left" }
    local used, any, _, _, listed = taskRows(group, sel, width, max_h, FOCUS_PARTS, true, 1.12, min_row)
    if any then
        -- 6.0.2: + Nova tarefa no fim, se couber
        local add, add_h = newTaskRow(width, 1.12)
        if used + add_h <= max_h then table.insert(group, add) else add:free() end
        return group, listed
    end
    group:free()
    -- 6.6.8: grupos escondidos nos Ajustes: sem "Nada pendente" (pode haver tarefas neles)
    if ctx.task_groups_filtered then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.029, 10))
    local label = sectionLabel(T("TAREFAS"), width)
    local line = TextWidget:new{ text = T("Nada pendente para hoje ✓"), face = f, fgcolor = C.MUTED, max_width = width }
    if label:getSize().h + line:getSize().h > max_h then label:free(); line:free(); return nil end
    return hitbox(VerticalGroup:new{ align = "left", label,
        LeftContainer:new{ dimen = Geom:new{ w = width, h = math.floor(f.size * 1.7) }, line } }, { tasks = true })
end

DashboardView._PAGE_BUILDERS = PAGE_BUILDERS
DashboardView._buildPage = buildPage
DashboardView._buildTasksFill = buildTasksFill

end
