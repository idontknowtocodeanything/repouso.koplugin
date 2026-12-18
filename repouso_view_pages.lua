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

DashboardView.PAGE_TITLES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias" }

-- Barra de abas embaixo, como a barra de navegação do SimpleUI: ícone (Solar)
-- e nome; a aba atual em negrito com um traço grosso em cima.
local NAV_ICONS = { today = "nav_hoje", week = "nav_semana", tasks = "nav_tarefas", notes = "nav_notas", news = "qa_noticias" }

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
        local tw = TextWidget:new{ text = T(DashboardView.PAGE_TITLES[p] or p),
            face = cur and bf or f, fgcolor = cur and C.TEXT or C.SUBTLE, bold = cur or nil, max_width = cell_w }
        local cell = VerticalGroup:new{ align = "center",
            LineWidget:new{ dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h }, background = cur and C.TEXT or C.BG },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(NAV_ICONS[p] or "nav_hoje", isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, tw)
        extra = math.max(extra, tab_h - cell:getSize().h)
        table.insert(row, hitbox(CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell }, { page = p }))
    end
    local function plainCell(icon_name, label, action)
        local cell = VerticalGroup:new{ align = "center",
            LineWidget:new{ dimen = Geom:new{ w = math.floor(cell_w * 0.5), h = bar_h }, background = C.BG },
            VerticalSpan:new{ width = Size.span.vertical_default },
        }
        local icon = DashboardView.icon(icon_name, isz)
        if icon then table.insert(cell, icon) end
        table.insert(cell, TextWidget:new{ text = T(label), face = f, fgcolor = C.SUBTLE, max_width = cell_w })
        table.insert(row, hitbox(CenterContainer:new{ dimen = Geom:new{ w = cell_w, h = math.max(cell:getSize().h, tab_h) }, cell }, action))
    end
    if close then
        plainCell("nav_ajustes", "Ajustes", { panel_settings = true })
        plainCell("nav_fechar", "Fechar", { close_panel = true })
    end
    local group = VerticalGroup:new{ align = "left",
        LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.BG },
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
    local time_w = TextWidget:new{ text = T("Dia todo") .. "  ", face = rf, bold = true }:getSize().w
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
    local label_h = sectionLabel("X", width):getSize().h
    local free_h = math.floor(ff.size * 1.8)
    -- os 7 dias sempre aparecem (os livres numa linha discreta); com espaço
    -- sobrando, seguem os dias com eventos da semana seguinte
    -- 7.3: devolve também quantos compromissos couberam
    local function fill(limit)
        local g = VerticalGroup:new{ align = "left" }
        local used, shown = 0, 0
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
                if used + label_h * 2 > limit then break end
                -- 7.0.2: um respiro entre os dias
                if any_day then
                    table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
                    used = used + Size.span.vertical_default
                end
                any_day = true
                table.insert(g, sectionLabel(name, width))
                used = used + label_h
                for _, ev in ipairs(list) do
                    local row, h = eventRow(ev, ctx, width, rf, time_w)
                    if used + h > limit then break end
                    table.insert(g, hitbox(row, { event = ev }))
                    used = used + h
                    shown = shown + 1
                end
            elseif i < 7 then
                if used + free_h > limit then break end
                table.insert(g, LeftContainer:new{ dimen = Geom:new{ w = width, h = free_h },
                    TextWidget:new{ text = DashboardView.sentence(name) .. "  ·  " .. T("livre"), face = ff, fgcolor = C.SUBTLE, max_width = width } })
                used = used + free_h
            end
        end
        return g, shown
    end
    local g, shown = fill(max_h)
    if shown < total then
        -- 7.3: a lista cortou: monta de novo com lugar para "mais N compromissos ›"
        g, shown = fill(max_h - moreHeight())
        table.insert(g, (moreRow(total - shown, "mais 1 compromisso", "mais %d compromissos", width, { week = true })))
    end
    table.insert(group, g)
    return group
end

local TASK_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "upcoming", "POR VIR · PRÓXIMOS 7 DIAS", true }, { "later", "PRÓXIMOS PRAZOS" }, { "waiting", "AGUARDANDO" },
}

--- 6.0.2: "+ Nova tarefa" logo no alto: um toque abre o teclado.
local function newTaskRow(width, k)
    local f = face(C.FACE_BOLD, fsize(0.026 * (k or 1), 9))
    local h = math.floor(f.size * 1.8)
    return hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = h },
        TextWidget:new{ text = T("+ Tarefa"), face = f, fgcolor = C.TEXT, max_width = width } }, { new_task = true }), h
end

--- Linhas de tarefas por grupo até `max_h`; `tap` = cada linha abre a tarefa.
--- `k` (5.7): escala da letra (1 = a da página Tarefas).
local function taskRows(group, sel, width, max_h, parts, tap, k)
    k = k or 1
    local rf = face(C.FACE_REGULAR, fsize(0.027 * k, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022 * k, 8))
    local used, any = 0, false
    local shown, total = 0, 0 -- 7.3: quantas couberam e quantas há
    local label_h = sectionLabel("X", width):getSize().h
    for _, part in ipairs(parts) do
        local list = sel[part[1]] or {}
        total = total + #list
        if #list > 0 and used + label_h * 2 <= max_h then
            -- 7.0.2: um respiro entre os grupos
            if any then
                table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
                used = used + Size.span.vertical_default
            end
            any = true
            -- 7.0.3: o TaskNotes dá outros nomes aos grupos (sem data…)
            table.insert(group, sectionLabel(T(sel.labels and sel.labels[part[1]] or part[2]) .. (part[3] and " (" .. #list .. ")" or ""), width))
            used = used + label_h
            for _, it in ipairs(list) do
                local h = math.floor(rf.size * 1.7)
                if used + h > max_h then break end
                local due = it.due_text
                local due_w = 0
                local due_widget
                if due then
                    due_widget = TextWidget:new{ text = "  " .. due, face = sf, fgcolor = it.overdue and C.TEXT or C.SUBTLE,
                        bold = it.overdue or nil, max_width = math.floor(width * 0.35) }
                    due_w = due_widget:getSize().w
                end
                local row = HorizontalGroup:new{ align = "center",
                    LeftContainer:new{ dimen = Geom:new{ w = width - due_w, h = h },
                        TextWidget:new{ text = "□  " .. (it.title or ""), face = rf, fgcolor = C.TEXT, max_width = width - due_w } },
                }
                if due_widget then table.insert(row, RightContainer:new{ dimen = Geom:new{ w = due_w, h = h }, due_widget }) end
                table.insert(group, tap and hitbox(row, { task = it }) or row)
                used = used + h
                shown = shown + 1
            end
        end
    end
    return used, any, shown, total
end


--- Tarefas: foco, para hoje, próximas, prazos, aguardando e projetos.
local function buildTasksPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local rf = face(C.FACE_REGULAR, fsize(0.027, 9))
    local sel = ctx.task_list
    if not sel then
        -- 7.3 (Q5): estado vazio com os botões que resolvem (sem caminho de menu)
        table.insert(group, DashboardView.emptyState(ctx, T("Suas tarefas aparecem aqui."),
            { { T("Conectar o Mindwtr ›"), "mindwtr" }, { T("Usar o TaskNotes ›"), "tasknotes" } }, width, rf))
        return group
    end
    local add, add_h = newTaskRow(width)
    table.insert(group, add)
    -- 7.3: se a lista corta, monta de novo com lugar para "mais N tarefas ›"
    local rows_g = VerticalGroup:new{ align = "left" }
    local used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h, TASK_PARTS, true)
    local more_h = 0
    if shown < n_tasks then
        more_h = moreHeight()
        rows_g = VerticalGroup:new{ align = "left" }
        used, any, shown, n_tasks = taskRows(rows_g, sel, width, max_h - add_h - more_h, TASK_PARTS, true)
    end
    table.insert(group, rows_g)
    if shown < n_tasks then
        table.insert(group, (moreRow(n_tasks - shown, "mais 1 tarefa", "mais %d tarefas", width, { tasks = true })))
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
        table.insert(group, sectionLabel(T("PROJETOS"), width))
        used = used + label_h
        -- cada projeto: nome à esquerda, "7 de 9" à direita e a barra embaixo
        local cf = face(C.FACE_REGULAR, fsize(0.021, 8))
        local bar_h = math.max(4, math.floor(pf.size * 0.32))
        local line_h = math.floor(pf.size * 1.45)
        local row_h = line_h + bar_h + math.floor(pf.size * 0.6)
        for _, pr in ipairs(projects) do
            if used + row_h > max_h then break end
            local done, total = pr.done or 0, math.max(pr.total or 0, pr.done or 0)
            local count = TextWidget:new{ text = string.format(T("%d de %d"), done, total), face = cf, fgcolor = C.SUBTLE }
            local cw = count:getSize().w
            local head = OverlapGroup:new{ dimen = Geom:new{ w = width, h = line_h },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h },
                    TextWidget:new{ text = pr.title or "", face = pf, fgcolor = C.TEXT, max_width = math.max(10, width - cw - 12) } },
                RightContainer:new{ dimen = Geom:new{ w = width, h = line_h }, count } }
            local item = VerticalGroup:new{ align = "left", head, VerticalSpan:new{ width = 2 },
                progressPill(total > 0 and done / total or 0, width, bar_h),
                VerticalSpan:new{ width = math.max(0, row_h - line_h - bar_h - 2) } }
            table.insert(group, hitbox(item, { projects = true }))
            used = used + row_h
        end
    end
    if not any then
        -- 7.0.4: TaskNotes escolhido, mas a pasta das tarefas ainda não chegou
        local msg = sel.missing and T("As tarefas do TaskNotes ainda não estão no Kindle. Sincronize o cofre (Ajustes desta página). No servidor, a pasta do cofre precisa ser a de cima, a que tem a pasta .obsidian.")
            or T("Nenhuma tarefa para hoje.")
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
    if d >= today - 86400 and d < today then return T("ONTEM") end
    return os.date("%d/%m", t)
end

--[[ Notícias (6.4; 7.5.1): em cima, os botões Jornal do dia e Atualizar;
     depois a contagem de novas e a hora da atualização e as manchetes,
     todas do mesmo tamanho, separadas por dia com os mesmos rótulos das
     outras páginas. O toque numa manchete abre a notícia. ]]
local function buildNewsPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local tf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local mf = face(C.FACE_REGULAR, fsize(0.020, 7))
    local items = ctx.news_items or {}
    if #items == 0 then
        table.insert(group, TextBoxWidget:new{ text = ctx.news_hint or T("Nenhuma notícia guardada ainda."),
            face = tf, width = width, fgcolor = C.SUBTLE })
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(group, hitbox(TextWidget:new{ text = T("Abrir Notícias ›"), face = face(C.FACE_BOLD, fsize(0.026, 9)),
            fgcolor = C.TEXT, max_width = width }, { news = true }))
        return group
    end
    local gap = Size.span.vertical_large
    local more_h = math.floor(tf.size * 1.8)
    local used = more_h
    local function fits(w) return used + w:getSize().h <= max_h end
    local function add(w) table.insert(group, w); used = used + w:getSize().h end
    local function meta(it)
        return TextWidget:new{ text = (it.read and "✓ " or "") .. (it.meta or ""), face = mf, fgcolor = C.SUBTLE, max_width = width }
    end
    -- 7.5.1: Jornal do dia e Atualizar em cima, botões grandes com borda
    -- (um toque cada); embaixo, a manchete principal e as outras por dia
    local bf, bb = face(C.FACE_BOLD, fsize(0.028, 10)), Size.border.button or Size.border.thin * 2
    local half = math.floor((width - Size.span.horizontal_default) / 2)
    local function button(label, a)
        return hitbox(FrameContainer:new{ bordersize = bb, color = C.TEXT, radius = Size.radius.window, padding = 0, margin = 0,
            background = C.BG, CenterContainer:new{ dimen = Geom:new{ w = half - 2 * bb, h = math.floor(bf.size * 2.8) },
                TextWidget:new{ text = label, face = bf, fgcolor = C.TEXT, max_width = half - Size.span.horizontal_default * 2 } } }, a)
    end
    add(HorizontalGroup:new{ align = "center", button(T("Jornal do dia"), { news_digest = true }),
        HorizontalSpan:new{ width = width - 2 * half }, button(T("Atualizar"), { news_refresh = true }) })
    add(VerticalSpan:new{ width = gap })
    if ctx.news_status then add(TextWidget:new{ text = ctx.news_status, face = mf, fgcolor = C.SUBTLE, max_width = width }) end
    -- a manchete principal: a primeira não lida (todas lidas: nenhuma)
    local lead
    for _, it in ipairs(items) do if not it.read then lead = it; break end end
    if lead then
        local hg = math.floor(gap / 2)
        local cell = VerticalGroup:new{ align = "left", VerticalSpan:new{ width = gap },
            boxLines(lead.title, face(C.FACE_BOLD, fsize(0.034, 11)), C.TEXT, width, 3) }
        if lead.summary and lead.summary ~= "" and lead.summary ~= lead.title then
            table.insert(cell, VerticalSpan:new{ width = hg }); table.insert(cell, boxLines(lead.summary, tf, C.MUTED, width, 3))
        end
        table.insert(cell, VerticalSpan:new{ width = hg }); table.insert(cell, meta(lead)); table.insert(cell, VerticalSpan:new{ width = gap })
        if fits(cell) then add(hitbox(cell, { news_item = lead })) else cell:free(); lead = nil end
    end
    local last_label
    for _, it in ipairs(items) do
        local label = it ~= lead and DashboardView.newsDayLabel(it.time, ctx.now or os.time())
        local cell = label and VerticalGroup:new{ align = "left" }
        if label and label ~= last_label then
            table.insert(cell, VerticalSpan:new{ width = gap })
            table.insert(cell, sectionLabel(label, width))
        end
        if cell then
            table.insert(cell, hitbox(VerticalGroup:new{ align = "left", boxLines(it.title, tf, it.read and C.SUBTLE or C.TEXT, width, 2),
                meta(it), VerticalSpan:new{ width = gap } }, { news_item = it }))
            if not fits(cell) then cell:free(); break end
            last_label = label
            add(cell)
        end
    end
    table.insert(group, hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = more_h },
        TextWidget:new{ text = T("Todas as notícias ›"), face = face(C.FACE_BOLD, fsize(0.024, 8)), fgcolor = C.TEXT, max_width = width } },
        { news = true }))
    return group
end

--[[ 6.6.1: Notas. Em cima, as ações ("+ Anotar" numa nota só, ou "+ Nova" e
     "Hoje" numa pasta; "Cofre ›" e "Sincronizar"); depois a nota (as
     anotações mais recentes, que ficam no fim dela) ou as notas da pasta,
     as fixadas primeiro. 7.2: sem a seção dos outros plugins (a área de
     leitura ganhou o espaço). Cada toque abre a nota ou a janela. ]]
local function buildNotesPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local d = ctx.notes or {}
    local rf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local hf = face(C.FACE_BOLD, fsize(0.026, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local af = face(C.FACE_BOLD, fsize(0.026, 9))
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.021, 8)).size * 2.0)
    local gap = Size.span.vertical_large
    local avail = max_h
    local used = 0
    local function add(w, h)
        table.insert(group, w)
        used = used + (h or w:getSize().h)
    end
    local function hint(txt)
        local box = TextBoxWidget:new{ text = txt, face = rf, width = width, fgcolor = C.SUBTLE }
        add(box)
    end
    if not d.configured then
        add(DashboardView.emptyState(ctx, T("Suas notas do Obsidian aparecem aqui, e o que você anotar volta para ele."),
            { { T("Escolher a pasta do cofre ›"), "vault" } }, width, rf)) -- 7.3 (Q5)
        return group
    end
    -- 7.4: duas seções na mesma página: Locais (só no Kindle, anotações
    -- rápidas) e Obsidian (o cofre: sincroniza, servidor, grafo). O toque troca.
    local ah = math.floor(af.size * 1.9)
    if d.has_vault then
        local seg = HorizontalGroup:new{ align = "center" }
        local half = math.floor(width / 2)
        for i, sp in ipairs({ { "local", T("Locais") }, { "vault", T("Obsidian") } }) do
            local on = d.space == sp[1]
            local cw = i == 1 and half or (width - half)
            local t = TextWidget:new{ text = sp[2], face = on and af or rf, fgcolor = on and C.BG or C.TEXT, max_width = cw - 8 }
            local inner = CenterContainer:new{ dimen = Geom:new{ w = cw - 4, h = ah }, t }
            local box = FrameContainer:new{ bordersize = on and 0 or Size.border.thin, padding = 0, margin = 0,
                radius = Size.radius.window, background = on and C.TEXT or C.BG, color = C.TEXT, inner }
            table.insert(seg, hitbox(CenterContainer:new{ dimen = Geom:new{ w = cw, h = ah + 4 }, box }, { notes_space = sp[1] }))
        end
        add(seg, ah + 4)
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    end
    -- ações, em células iguais (7.2: "Nota do dia" abre a nota do dia; "Cofre ›",
    -- a cópia do cofre no Kindle, sem Wi-Fi; o servidor fica dentro dela)
    local acts = {}
    if d.mode == "note" then
        acts[#acts + 1] = { T("Anotar"), { note_add = d.note and d.note.rel } } -- 7.3: glossário
    else
        acts[#acts + 1] = { T("+ Nota"), { note_new = true } }
        acts[#acts + 1] = { T("Nota do dia"), { note_daily = true } }
    end
    if d.space ~= "local" then
        acts[#acts + 1] = { T("Cofre ›"), { vault_browse = true } }
        if d.cloud then acts[#acts + 1] = { T("Sincronizar"), { vault_sync = true } } end
    end
    -- 7.5.1: botões com borda, do mesmo tamanho (como os da página Notícias)
    local row = HorizontalGroup:new{ align = "center" }
    local bgap = Size.span.horizontal_small or 4
    local bb = Size.border.button or Size.border.thin
    local cell = math.floor((width - bgap * (#acts - 1)) / #acts)
    for i, a in ipairs(acts) do
        local cw = (i == #acts) and (width - (cell + bgap) * (#acts - 1)) or cell
        local t = TextWidget:new{ text = a[1], face = af, fgcolor = C.TEXT, max_width = cw - 8 }
        table.insert(row, hitbox(FrameContainer:new{ bordersize = bb, color = C.TEXT, radius = Size.radius.window,
            padding = 0, margin = 0, background = C.BG,
            CenterContainer:new{ dimen = Geom:new{ w = cw - 2 * bb, h = ah }, t } }, a[2]))
        if i < #acts then table.insert(row, HorizontalSpan:new{ width = bgap }) end
    end
    add(row, ah + 2 * bb)
    -- onde estão e quando sincronizou (7.5.1: Obsidian desligado, nada: as notas locais ocupam a página)
    if d.obsidian_off then
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    elseif d.space == "local" and not d.has_vault then
        -- sem cofre: as notas locais funcionam; o Obsidian é um toque adiante
        add(hitbox(LeftContainer:new{ dimen = Geom:new{ w = width, h = math.floor(sf.size * 1.8) },
            TextWidget:new{ text = T("Só no Kindle · Escolher a pasta do cofre ›"), face = sf, fgcolor = C.SUBTLE, max_width = width } },
            { setup = "vault" }), math.floor(sf.size * 1.8))
    else
        local where = d.space == "local" and T("só no Kindle, não sincroniza")
            or d.cloud and (tostring(d.cloud) .. " · " .. tostring(d.where or "/")) or T("só no Kindle (sem servidor)")
        if d.space ~= "local" and d.status then where = where .. " · " .. d.status end
        add(TextWidget:new{ text = where, face = sf, fgcolor = C.SUBTLE, max_width = width }, math.floor(sf.size * 1.8))
    end
    add(VerticalSpan:new{ width = gap }, gap)
    local nt = d.note
    if d.mode == "folder" then
        -- 7.0: os títulos (o escolhido com ▸, as fixadas com ★); o toque
        -- escolhe a nota e o texto dela aparece na área de leitura logo abaixo
        local list = d.list or {}
        local right = (d.total or 0) > #list and string.format(T("%d no total"), d.total) or nil
        -- 7.3.3: tocar no título da lista troca a ordem (recentes ↔ nome)
        local order = d.sort == "name" and T("por nome ⇅") or T("recentes ⇅")
        right = right and (right .. " · " .. order) or order
        add(hitbox(sectionLabel(T("NOTAS"), width, right), { notes_sort = true }), label_h)
        if #list == 0 then
            hint(d.space == "local" and T("Nenhuma nota ainda. Toque em + Nota.")
                or T("Nenhuma nota ainda. Toque em + Nota ou em Sincronizar."))
        end
        local nh = math.floor(rf.size * 1.7)
        -- a área de leitura fica com pelo menos metade do que sobra
        local fit = math.floor((avail - used) * 0.45 / nh)
        local shown = math.max(math.min(#list, fit, DashboardView.NOTE_TITLES), (#list > 0) and 1 or 0)
        local rows = {}
        for idx = 1, shown do rows[idx] = list[idx] end
        -- 7.2: a nota escolhida sempre aparece na lista (no lugar da última)
        local on_list = false
        for _, it in ipairs(rows) do if nt and it.rel == nt.rel then on_list = true end end
        if nt and not on_list and #rows > 0 then
            local chosen = d.extra
            for _, it in ipairs(list) do if it.rel == nt.rel then chosen = it end end
            if chosen then rows[#rows] = chosen end
        end
        for _, it in ipairs(rows) do
            local on = nt and it.rel == nt.rel
            local when = TextWidget:new{ text = it.when or "", face = sf, fgcolor = C.SUBTLE }
            local ww = when:getSize().w
            local lead = on and "▸ " or (it.pinned and "★ " or "   ")
            local name = TextWidget:new{ text = lead .. it.name, face = on and hf or rf,
                fgcolor = on and C.TEXT or C.MUTED, bold = on or nil, max_width = math.max(10, width - ww - 12) }
            local trow = OverlapGroup:new{ dimen = Geom:new{ w = width, h = nh },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = nh }, name },
                RightContainer:new{ dimen = Geom:new{ w = width, h = nh }, when } }
            -- tocar na nota já escolhida abre a nota
            add(hitbox(trow, on and { note = it.rel } or { note_pick = it.rel }), nh)
        end
        if nt then add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2)) end
    elseif nt then
        add(sectionLabel(DashboardView.upper(nt.name), width), label_h)
    end
    if nt then
        local vp, vh = DashboardView.noteViewport(nt, width, avail - used,
            { rf = rf, hf = hf, sf = sf, af = af }, d.mode == "folder")
        if vp then add(vp, vh) end
    end
    return group
end

--- 7.0: até quantos títulos a página Notas lista acima da área de leitura.
DashboardView.NOTE_TITLES = 5

--- 7.0: divide os parágrafos (alturas em `heights`) em páginas que cabem em
--- `room`: { {primeiro, último}, ... }. from_end: a última página fica cheia
--- (nas anotações, o mais recente está no fim). Um parágrafo maior que a
--- área fica sozinho numa página (cortado, com reticências).
function DashboardView.notePages(heights, room, from_end, heads)
    heads = heads or {}
    local pages, n = {}, #heights
    if from_end then
        local b = n
        while b >= 1 do
            local a, used = b, heights[b]
            while a > 1 and used + heights[a - 1] <= room do a = a - 1; used = used + heights[a] end
            -- um título não fecha a página de cima: o primeiro parágrafo dele vai junto
            if a > 1 and a < b and heads[a - 1] then a = a + 1 end
            table.insert(pages, 1, { a, b })
            b = a - 1
        end
    else
        local a = 1
        while a <= n do
            local b, used = a, heights[a]
            while b < n and used + heights[b + 1] <= room do b = b + 1; used = used + heights[b] end
            -- um título no pé da página passa para a próxima, junto do texto dele
            if b > a and b < n and heads[b] then b = b - 1 end
            pages[#pages + 1] = { a, b }
            a = b + 1
        end
    end
    return pages
end

-- as páginas da última nota medida (medir é o que custa: cada parágrafo
-- vira um TextBoxWidget); muda a nota, a largura ou a altura, mede de novo
local pages_cache = { key = nil, pages = nil }

--- 7.0: a área de leitura da página Notas: o texto da nota numa caixa, uma
--- página por vez, com "▲", "2 / 5", "▼" e "Abrir ›" embaixo (7.3: setas sem texto).
--- Tocar no texto também abre a nota. Devolve o widget e a altura (ou nil,
--- sem espaço).
function DashboardView.noteViewport(nt, width, room_h, f, from_start)
    local border = math.max(1, Size.border.thin or 1)
    local pad = math.floor(f.rf.size * 0.6)
    local nav_h = math.floor(f.af.size * 2.0)
    local inner_w = width - 2 * (border + pad)
    local inner_h = room_h - nav_h - 2 * (border + pad)
    if inner_h < f.rf.size * 3 or inner_w < 40 then return nil end
    local bgap = math.floor(f.rf.size * 0.45)
    local from_end = not from_start
    local function box(b, h)
        return TextBoxWidget:new{ text = b.text, face = b.heading and f.hf or f.rf, width = inner_w,
            fgcolor = C.TEXT, bold = b.heading or nil, height = h, height_overflow_show_ellipsis = h and true or nil }
    end
    local blocks = nt.blocks or {}
    local content = VerticalGroup:new{ align = "left" }
    local content_h = 0
    local pages, cur = {}, 1
    if nt.missing or #blocks == 0 then
        local hint = TextBoxWidget:new{ face = f.rf, width = inner_w, fgcolor = C.SUBTLE,
            text = nt.missing and T("A nota ainda não está no Kindle: toque em Sincronizar, ou em + Anotar para começar.")
                or T("A nota está vazia: toque em + Anotar.") }
        table.insert(content, hint)
        content_h = hint:getSize().h
    else
        local key = table.concat({ nt.rel, tostring(nt.mtime), inner_w, inner_h, #blocks, tostring(from_end) }, "\1")
        if pages_cache.key == key then
            pages = pages_cache.pages
        else
            local heights, heads = {}, {}
            for i, b in ipairs(blocks) do
                local w = box(b)
                heights[i] = w:getSize().h + bgap
                heads[i] = b.heading or nil
                w:free()
            end
            pages = DashboardView.notePages(heights, inner_h + bgap, from_end, heads)
            pages_cache.key, pages_cache.pages = key, pages
        end
        cur = tonumber(nt.page) or (from_end and #pages or 1)
        cur = math.max(1, math.min(#pages, cur))
        local pg = pages[cur]
        for i = pg[1], pg[2] do
            local w = box(blocks[i])
            local h = w:getSize().h
            if h > inner_h - content_h then
                -- sozinho não cabe: o começo dele, com reticências (o resto, ao abrir)
                w:free()
                h = math.max(f.rf.size, inner_h - content_h)
                w = box(blocks[i], h)
            end
            -- 7.2: o toque numa caixa marca a tarefa (área menor que a da
            -- caixa inteira, que abre a edição: vence no toque)
            local b = blocks[i]
            if b.task and b.line then w = hitbox(w, { note_task = { rel = nt.rel, line = b.line }, note_hold = nt.rel }) end
            table.insert(content, w)
            content_h = content_h + h
            if i < pg[2] then
                table.insert(content, VerticalSpan:new{ width = bgap })
                content_h = content_h + bgap
            end
        end
    end
    -- a caixa tem sempre a mesma altura: os botões não mudam de lugar
    if inner_h > content_h then table.insert(content, VerticalSpan:new{ width = inner_h - content_h }) end
    local frame = FrameContainer:new{ bordersize = border, radius = Size.radius.window or 7, padding = pad,
        margin = 0, color = C.TEXT, background = C.BG, content }
    --[==[ 7.3 (Q7): tocar no texto vira a página (metade direita: adiante;
         esquerda: volta), como no leitor de notícias; editar fica no toque
         longo (note_hold) e no Editar da janela da nota. Nenhum toque
         simples abre o teclado. ]==]
    local fs = frame:getSize()
    local half = math.floor(fs.w / 2)
    local function side(p, w)
        local act = { note_hold = nt.rel }
        if p and pages[p] and p ~= cur then act.note_page = { rel = nt.rel, page = p, mtime = nt.mtime } end
        return hitbox(CenterContainer:new{ dimen = Geom:new{ w = w, h = fs.h }, VerticalSpan:new{ width = 0 } }, act)
    end
    local out = VerticalGroup:new{ align = "left", OverlapGroup:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, frame,
        LeftContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur - 1, half) },
        RightContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur + 1, fs.w - half) } } }
    -- embaixo: as páginas e o Abrir
    local cell = math.floor(width / 4)
    local row = HorizontalGroup:new{ align = "center" }
    local function btn(text, action, container, w)
        local t = TextWidget:new{ text = text, face = f.af, fgcolor = action and C.TEXT or C.SUBTLE, max_width = w }
        local c = container:new{ dimen = Geom:new{ w = w, h = nav_h }, t }
        table.insert(row, action and hitbox(c, action) or c)
    end
    if #pages > 1 then
        local function go(p) return { note_page = { rel = nt.rel, page = p, mtime = nt.mtime } } end
        btn("▲", cur > 1 and go(cur - 1) or nil, LeftContainer, cell)
        local pc = TextWidget:new{ text = string.format("%d / %d", cur, #pages), face = f.sf, fgcolor = C.SUBTLE }
        table.insert(row, CenterContainer:new{ dimen = Geom:new{ w = cell, h = nav_h }, pc })
        btn("▼", cur < #pages and go(cur + 1) or nil, CenterContainer, cell)
        btn(T("Abrir ›"), { note = nt.rel }, RightContainer, width - 3 * cell)
    else
        btn(T("Abrir ›"), { note = nt.rel }, RightContainer, width)
    end
    table.insert(out, row)
    return out, room_h
end

DashboardView._buildNotesPage = buildNotesPage

local PAGE_BUILDERS = { week = buildWeekPage, tasks = buildTasksPage, notes = buildNotesPage, news = buildNewsPage }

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
    local title = TextWidget:new{ text = T(DashboardView.PAGE_TITLES[ctx.page] or ""), face = title_f, fgcolor = C.TEXT, max_width = width }
    local _, _, dots_gap = DashboardView.footerMetrics(ctx)
    dots_gap = DashboardView.tabGap(dots, dots_gap)
    -- 6.0.1: os dois espaços que entram de fato (com 3, a página ficava
    -- mais curta e centralizada: lembrete e abas 5 px fora do lugar da Hoje)
    local fixed = top:getSize().h + title:getSize().h + dots:getSize().h + Size.span.vertical_large * 2 + dots_gap
    local ok, body = pcall(PAGE_BUILDERS[ctx.page], ctx, width, height - fixed)
    if not ok then
        logger.warn("Repouso: erro ao montar página:", body)
        body = TextWidget:new{ text = T("Esta página não abriu."), face = face(C.FACE_REGULAR, fsize(0.026, 9)), fgcolor = C.SUBTLE }
    end
    local spare = math.max(0, height - fixed - body:getSize().h)
    return VerticalGroup:new{ align = "left",
        top,
        VerticalSpan:new{ width = Size.span.vertical_large },
        title,
        VerticalSpan:new{ width = Size.span.vertical_large },
        body,
        VerticalSpan:new{ width = spare + dots_gap },
        dots,
    }
end

--- Cartões de leitura do painel, como os do SimpleUI: Hoje (tempo e páginas),
--- Média diária (últimos 7 dias) e Sequência (dias seguidos, com um ponto
--- por dia da semana). Usa só o que Stats.get já leu; nil sem estatísticas.
function DashboardView.readingCards(ctx, width)
    local st = ctx.stats
    if not st or not st.today_secs then return nil end
    local Stats = require("repouso_extras").Stats
    local gap = math.max(6, math.floor(width * 0.025))
    local card_w = math.floor((width - 2 * gap) / 3)
    local border = math.max(1, Size.border.thin or 1)
    local pad = math.max(6, math.floor(card_w * 0.08))
    local inner = card_w - 2 * pad - 2 * border
    local lab_f = face(C.FACE_REGULAR, fsize(0.021, 8))
    local big_f = face(C.FACE_BOLD, fsize(0.042, 12))
    local unit_f = face(C.FACE_REGULAR, fsize(0.022, 8))
    local cap_f = face(C.FACE_REGULAR, fsize(0.020, 8))
    local isz = math.floor(lab_f.size * 1.1)
    local cap_h = math.floor(cap_f.size * 1.45)

    local function card(label, icon_name, value, unit, bottom, action)
        local head_h = math.max(isz, math.floor(lab_f.size * 1.4))
        local head = OverlapGroup:new{ dimen = Geom:new{ w = inner, h = head_h },
            LeftContainer:new{ dimen = Geom:new{ w = inner, h = head_h },
                TextWidget:new{ text = label, face = lab_f, fgcolor = C.TEXT, max_width = inner - isz - 4 } } }
        local ic = DashboardView.icon(icon_name, isz)
        if ic then table.insert(head, RightContainer:new{ dimen = Geom:new{ w = inner, h = head_h }, ic }) end
        -- mede o número antes de montar a linha: o KOReader guarda as medidas
        -- do grupo na primeira vez, e um filho incluído depois ficava sem
        -- posição (4.6.0: "horizontalgroup.lua:51" fechava o KOReader)
        local value_w = TextWidget:new{ text = value, face = big_f, fgcolor = C.TEXT, max_width = inner }
        local used = value_w:getSize().w
        local vrow = HorizontalGroup:new{ align = "bottom", value_w }
        if unit and used + 10 < inner then
            table.insert(vrow, TextWidget:new{ text = " " .. unit, face = unit_f, fgcolor = C.TEXT, max_width = inner - used })
        end
        local body = VerticalGroup:new{ align = "left",
            head,
            VerticalSpan:new{ width = math.floor(pad * 0.4) },
            vrow,
            VerticalSpan:new{ width = math.floor(pad * 0.3) },
            bottom or LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, HorizontalSpan:new{ width = 0 } },
        }
        local frame = FrameContainer:new{
            bordersize = border, radius = Size.radius.window or 7,
            padding = pad, padding_top = math.floor(pad * 0.9), padding_bottom = math.floor(pad * 0.9),
            margin = 0, color = C.TEXT, background = C.BG,
            body,
        }
        return action and hitbox(frame, action) or frame
    end
    local function caption(t)
        return LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h },
            TextWidget:new{ text = t, face = cap_f, fgcolor = C.SUBTLE, max_width = inner } }
    end

    -- com meta: quanto falta ("faltam 12 min"); cumprida ou sem meta: as páginas
    local today_cap = Stats.goalLeft(st.today_secs, ctx.daily_goal_min, true)
    local goal_met = (tonumber(ctx.daily_goal_min) or 0) > 0 and (st.today_secs or 0) >= ctx.daily_goal_min * 60
    if (not today_cap or goal_met) and (st.today_pages or 0) > 0 then
        local pg = string.format(st.today_pages == 1 and T("%d página") or T("%d páginas"), st.today_pages)
        today_cap = goal_met and (T("meta cumprida") .. " · " .. pg) or pg
    end
    local today_val = (st.today_secs or 0) < 60 and "0 min" or Stats.formatDuration(st.today_secs)
    local c1 = card(T("Hoje"), "card_hoje", today_val, nil, caption(today_cap or T("lido hoje")), { reading = "today" })

    -- 6.0.1: a média com os 7 dias em barrinhas (a altura pelo maior dia);
    -- sem os minutos de cada dia ou sem leitura, a legenda de antes
    local avg = st.avg7_secs or 0
    local mini
    if type(st.week_secs) == "table" and #st.week_secs == 7 then
        local best = 0
        for _, s in ipairs(st.week_secs) do best = math.max(best, tonumber(s) or 0) end
        if best >= 60 then
            -- finas, para lerem como barras (largas e baixas viravam bolinhas)
            local bw = math.max(4, math.min(math.floor(cap_h * 0.4), math.floor((inner - 6 * 3) / 7 * 0.45)))
            local step = math.floor((inner - bw) / 6)
            local bh_max = cap_h
            mini = HorizontalGroup:new{ align = "bottom" }
            for i, s in ipairs(st.week_secs) do
                s = tonumber(s) or 0
                local h = s >= 60 and math.max(3, math.floor(bh_max * s / best + 0.5)) or 2
                table.insert(mini, pill(bw, h, s >= 60 and C.TEXT or C.LINE))
                if i < 7 then table.insert(mini, HorizontalSpan:new{ width = step - bw }) end
            end
            mini = LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, mini }
        end
    end
    local c2 = card(T("Média diária"), "card_media", avg < 60 and "0 min" or Stats.formatDuration(avg), nil,
        mini or caption(T("últimos 7 dias")), { reading = "week" })

    -- um ponto por dia (o último é hoje): cheio com leitura, cinza sem
    local dots
    if st.week_days and #st.week_days == 7 then
        local d = math.max(5, math.min(cap_h - 4, math.floor((inner - 6 * 3) / 7 * 0.75)))
        local step = math.floor((inner - d) / 6)
        dots = HorizontalGroup:new{ align = "center" }
        for i, on in ipairs(st.week_days) do
            local fz = type(st.week_frozen) == "table" and st.week_frozen[i]
            table.insert(dots, fz and ring(d, C.TEXT, C.BG) or pill(d, d, on and C.TEXT or C.LINE))
            if i < 7 then table.insert(dots, HorizontalSpan:new{ width = step - d }) end
        end
        dots = LeftContainer:new{ dimen = Geom:new{ w = inner, h = cap_h }, dots }
    end
    local streak = st.streak or 0
    local c3 = card(T("Sequência"), "card_sequencia", tostring(streak), streak == 1 and T("dia") or T("dias"),
        dots or caption(T("dias seguidos")), { reading = "streak" })

    -- todos com a altura do mais alto
    local h = math.max(c1:getSize().h, c2:getSize().h, c3:getSize().h)
    local row = HorizontalGroup:new{ align = "top", c1, HorizontalSpan:new{ width = gap }, c2,
        HorizontalSpan:new{ width = gap }, c3 }
    return LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, row }
end

--- 5.7: painel com as tarefas em destaque: foco, hoje, próximas ações e
--- prazos, em letra maior, logo abaixo do relógio e do clima. Cada linha
--- abre a tarefa; sem nada pendente, uma linha curta (e o resto é da agenda).
local FOCUS_PARTS = {
    { "focus", "FOCO" }, { "today", "PARA HOJE" }, { "inbox", "CAIXA DE ENTRADA" }, { "next", "PRÓXIMAS AÇÕES" },
    { "later", "PRÓXIMOS PRAZOS" },
}
function DashboardView.buildTaskFocus(ctx, width, max_h)
    local sel = ctx.task_focus
    if type(sel) ~= "table" then return nil end
    local group = VerticalGroup:new{ align = "left" }
    local used, any = taskRows(group, sel, width, max_h, FOCUS_PARTS, true, 1.12)
    if any then
        -- 6.0.2: + Nova tarefa no fim, se couber
        local add, add_h = newTaskRow(width, 1.12)
        if used + add_h <= max_h then table.insert(group, add) else add:free() end
        return group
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
