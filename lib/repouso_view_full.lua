--[[--
Tela inteira (página Hoje e modelo Completo): o que cabe, em que ordem, e a moldura.
Carregado por repouso_view.lua: require("repouso_view_full")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local buildTopBar = P.buildTopBar
local hitbox = P.hitbox
local logger = P.logger
local sectionLabel = P.sectionLabel

local function separator(width) return VerticalSpan:new{ width = Size.span.vertical_large * 2 } end
local function buildClock(...) return DashboardView._buildClock(...) end
local function buildHero(...) return DashboardView._buildHero(...) end
local function buildAgenda(...) return DashboardView._buildAgenda(...) end
local function cachedBooks(...) return DashboardView._cachedBooks(...) end
local function buildQuote(...) return DashboardView._buildQuote(...) end
local function buildPeople(...) return DashboardView._buildPeople(...) end

-- 7.28: o que as remontagens decidiram, por painel aberto (a chave é o cache dele): o minuto
-- seguinte já monta assim, uma vez só
local plans = setmetatable({}, { __mode = "k" })
local FLAGS = { "_lean", "_shrink", "_shrink_pass", "_today_line", "_no_graph", "_low", "_pin" }
-- mudam a cada minuto sem mudar as linhas: conta só se existem
local MOVING = { now = true, today_line = true, reminder = true }

-- Tudo o que muda o que cabe: ajustes, agenda, livros, tamanho, modelo; e a hora cheia (o clima).
local function planKey(ctx)
    local parts = {}
    for k, v in pairs(ctx) do
        local t, s = type(v), nil
        if t == "table" then
            s = table.concat({ #v, tostring(v.title), tostring(v.text), tostring(v.total) }, ",")
        elseif t ~= "function" then
            s = MOVING[k] and tostring(v ~= "") or tostring(v)
        end
        if s then parts[#parts + 1] = tostring(k) .. "=" .. s end
    end
    table.sort(parts)
    for _, e in ipairs(DashboardView.withoutPast(ctx).events or {}) do
        parts[#parts + 1] = table.concat({ tostring(e.summary), tostring(e.start), tostring(e.finish),
            tostring(e.all_day), tostring(e.location), tostring(e == ctx.today_event) }, "\2")
    end
    parts[#parts + 1] = DashboardView.booksKey(ctx, Screen:getWidth(), Screen:getHeight())
    parts[#parts + 1] = os.date("%Y%m%d%H", ctx.now)
    return table.concat(parts, "\1")
end

function DashboardView._buildFull(ctx)
    if ctx.mode == "standby" and ctx.section_cache and not ctx._plan then
        local key, plan = planKey(ctx), plans[ctx.section_cache]
        if not plan or plan.key ~= key then
            plan = { key = key }
            plans[ctx.section_cache] = plan
        end
        local view = { _plan = plan }
        for _, k in ipairs(FLAGS) do view[k] = plan[k] end
        ctx = setmetatable(view, { __index = ctx })
    end
    local sw, sh = Screen:getWidth(), Screen:getHeight()
    local margin, margin_b, dots_gap = DashboardView.footerMetrics(ctx)
    local width = sw - 2 * margin
    local height = sh - margin - margin_b
    -- painel com páginas: os pontos ficam embaixo e tiram a altura deles
    local dots
    if ctx.mode == "standby" and ctx.pages then
        local okd, d = pcall(DashboardView.pageDots, ctx, width)
        if okd then
            dots = d
            dots_gap = DashboardView.tabGap(d, dots_gap) -- 7.3: a barra cresceu, o espaço encolhe
            dots_gap = math.min(dots_gap, math.max(20, dots_gap - require("repouso_style").px(4))) -- 7.31
            height = height - d:getSize().h - dots_gap
        end
    elseif ctx.mode == "screensaver" and ctx.lock_hint then
        -- tela de descanso: o rodapé do bloqueio no lugar das abas
        local okf, f = pcall(DashboardView.lockFooter, ctx, width)
        if okf and f then
            dots = f
            height = height - f:getSize().h - dots_gap
        elseif not okf then
            logger.warn("Repouso: rodapé do bloqueio:", f)
        end
    end
    -- 7.24: pouca altura (deitado): sem as barras da leitura e só o livro aberto, numa
    -- linha; se ainda faltar, sem os livros e, por fim, sem as linhas miúdas do relógio (a
    -- lista da tarefa e os plugins). A agenda mostra ao menos um compromisso
    local lean = ctx._lean or 0
    if lean > 0 then
        local one = ctx.current_book == nil and (ctx.books or {})[1] or nil
        -- (em pé, a linha da meta fica)
        ctx = setmetatable({ reading_cards = ctx._no_graph and sh > sw and ctx.reading_cards or false, show_covers = false, compact_covers = false, short_books = true,
            books = { one }, show_books = lean < 2 and ctx.show_books ~= false and (one or ctx.current_book) ~= nil,
            checklist_line = lean < 3 and ctx.checklist_line, plugins_line = lean < 3 and ctx.plugins_line },
            { __index = ctx })
    end
    local show_agenda = ctx.show_agenda ~= false
    local show_books = ctx.show_books ~= false
    -- 5.7: tarefas em destaque no painel: os livros ficam para a tela de descanso
    local task_focus = ctx.mode == "standby" and ctx.task_focus ~= nil
    if task_focus then show_books = false end
    -- sem agenda, as tarefas do Mindwtr ocupam o meio (em vez de um vazio)
    local agenda_builder, agenda_action = buildAgenda, { week = true }
    if not show_agenda and ctx.fill_tasks then
        show_agenda, agenda_builder, agenda_action = true, DashboardView._buildTasksFill, { tasks = true }
    end

    -- 7.26: o compromisso que a agenda desta página mostra não se repete sob a data (7.28: nem
    -- na tela de descanso); se no fim ela não o mostrou, a página é remontada com a linha
    local hide_today = show_agenda and agenda_builder == buildAgenda
        and (ctx.today_line or "") ~= "" and not ctx._today_line
    if hide_today then ctx = setmetatable({ today_hidden = true }, { __index = ctx }) end

    local sep_h = Size.span.vertical_large * 2
    local top = buildTopBar(ctx, width)
    -- com clima: relógio à esquerda e clima à direita; sem clima: relógio centralizado
    local clock = ctx.show_weather and buildHero(ctx, width) or buildClock(ctx, width)
    -- o contexto da agenda; 7.28: no Dia com capas, a tarefa que "Tarefas de hoje" já mostra não se
    -- repete nela (se só havia tarefas, elas ficam)
    local actx = ctx
    if ctx.mode == "screensaver" and clock.listed then
        actx = DashboardView.withoutListed(ctx, clock.listed)
        if #(actx.events or {}) == 0 then actx = ctx end
    end
    -- 7.31: `_low`: nem com tudo o que podia sair já fora coube um compromisso (tela muito
    -- baixa): a altura de antes. Senão, no painel, linhas de pelo menos 48 px, que já trazem
    -- o respiro delas: os vãos em volta do relógio e antes dos livros não se somam
    local min_row = ctx.mode == "standby" and not ctx._low and DashboardView.rowMin() or nil
    local air = min_row and 0 or Size.span.vertical_large
    local fixed_h = top:getSize().h + clock:getSize().h + air * 2
    -- cartões de leitura logo abaixo do relógio (só no painel)
    local cards
    if ctx.reading_cards and ctx.mode == "standby" then
        -- 6.6.5: "Sua leitura" em barras, como no modelo Leitura (os cartões, se escolhidos)
        local okc, cw
        if ctx._no_graph or ctx.cards_style ~= "cards" and ctx.reading_week then
            okc, cw = pcall(DashboardView.readingStats, ctx, width, math.floor(height * 0.05), true)
        else
            okc, cw = pcall(DashboardView.readingCards, ctx, width)
        end
        if okc and cw then
            if min_row and cw:getSize().h < min_row then
                cw = DashboardView.tapLabel(cw, sep_h, { reading = true })
            end
            cards = cw
            fixed_h = fixed_h + cw:getSize().h + sep_h
        elseif not okc then
            logger.warn("Repouso: erro nos cartões de leitura:", cw)
        end
    end
    local n_sections = (show_agenda and 1 or 0) + (show_books and 1 or 0)
    local avail = height - fixed_h - math.max(1, n_sections) * sep_h

    -- 5.7: tarefas em destaque: até metade da altura; a agenda fica com o resto
    local focus_tasks
    if task_focus then
        local okt, tw, listed = pcall(DashboardView.buildTaskFocus, ctx, width,
            math.floor(avail * (show_agenda and 0.5 or 1)) - (ctx._shrink or 0), min_row)
        if okt and tw then
            focus_tasks = tw
            -- 7.24: quem está nas tarefas acima não se repete na agenda
            actx = DashboardView.withoutListed(ctx, listed)
            avail = avail - tw:getSize().h - sep_h
        elseif not okt then
            logger.warn("Repouso: tarefas em destaque:", tw)
        end
    end

    local books
    local bctx = ctx
    if show_books then
        -- tarefas no lugar da agenda: os livros mantêm o tamanho de sem agenda
        local share = (show_agenda and agenda_builder == buildAgenda) and 0.53 or 0.75
        -- 6.2: na tela de descanso as capas ficam maiores (a agenda cede um pouco)
        if ctx.mode == "screensaver" and share == 0.53 then share = 0.60 end
        -- com os cartões sobra menos altura: os livros viram lista (sem capas)
        -- e a agenda continua com várias linhas
        if cards and show_agenda then
            -- com capas: o formato compacto (capa pequena ao lado do texto)
            bctx = setmetatable({ compact_covers = ctx.show_covers or nil,
                -- só a primeira sugestão (o livro atual continua)
                books = ctx.books and #ctx.books > 1 and { ctx.books[1] } or ctx.books }, { __index = ctx })
            share = 0.30
        elseif ctx.mode == "screensaver" and ctx.books and #ctx.books > 2 then
            -- tela de descanso mais limpa: o livro atual e duas sugestões
            bctx = setmetatable({ books = { ctx.books[1], ctx.books[2] } }, { __index = ctx })
        end
        books = cachedBooks(bctx, width, math.floor(avail * share))
    end
    local books_h = books and books:getSize().h or 0
    -- 7.31: a última linha da agenda já tem respiro até os livros
    local joined = min_row and show_agenda and books and agenda_builder == buildAgenda
        and ctx.section_order ~= "books" and #(DashboardView.withoutPast(actx).events or {}) > 0
    if joined then avail = avail + sep_h end

    -- o trecho do dia nunca tira espaço da agenda: usa só a sobra
    local quote_reserve = 0
    local agenda
    local no_row = false -- há compromisso, mas nenhum coube
    if show_agenda then
        local room = avail - quote_reserve - (ctx._shrink or 0)
        local ok, res, shown = pcall(agenda_builder, actx, width, room - books_h, min_row)
        -- 7.13.2: nenhum compromisso coube ("+ 9 eventos" e mais nada): os
        -- livros encolhem antes de a agenda ficar vazia. 7.26: e ficam com a capa pequena, em
        -- vez de virar uma lista sem capas, se ainda couber um compromisso
        local listed = books and bctx.compact_covers and bctx.show_covers and not books.covers
        if ok and (shown == 0 or listed and shown) and books and bctx.compact_covers and #(actx.events or {}) > 0 then
            local tctx = setmetatable({ tight_books = true }, { __index = bctx })
            local okb, nb = pcall(cachedBooks, tctx, width, 0)
            if okb and nb and (nb:getSize().h < books_h or listed and nb.covers) then
                local ok2, res2, shown2 = pcall(agenda_builder, actx, width, room - nb:getSize().h, min_row)
                if ok2 and (shown2 or 0) > 0 then
                    if res.free then pcall(res.free, res) end
                    if books.free then pcall(books.free, books) end
                    res, books, books_h, shown = res2, nb, nb:getSize().h, shown2
                end
            end
        end
        no_row = ok and shown == 0 and agenda_builder == buildAgenda and #(actx.events or {}) > 0
        if ok and res == nil then
            agenda = nil
        elseif ok then
            agenda = hitbox(res, agenda_action)
        else
            logger.warn("Repouso: erro ao montar agenda:", res)
            agenda = sectionLabel(T("AGENDA INDISPONÍVEL"), width)
        end
    end
    local agenda_h = agenda and agenda:getSize().h or 0

    -- o trecho do dia ocupa a sobra, se couber
    local spare = avail - books_h - agenda_h
    -- 5.7: agenda curta: a sobra volta para as tarefas em destaque
    if focus_tasks and spare > Size.span.vertical_large * 4 and not ctx._shrink then
        local old_h = focus_tasks:getSize().h
        local okt, tw, listed = pcall(DashboardView.buildTaskFocus, ctx, width, old_h + spare, min_row)
        if okt and tw and tw:getSize().h > old_h and tw:getSize().h <= old_h + spare then
            pcall(focus_tasks.free, focus_tasks)
            spare = spare - (tw:getSize().h - old_h)
            focus_tasks = tw
            -- as que entraram agora também saem da agenda
            local nctx = DashboardView.withoutListed(ctx, listed)
            if agenda and agenda_builder == buildAgenda and #(nctx.events or {}) < #(actx.events or {}) then
                local oka, res = pcall(buildAgenda, nctx, width, agenda_h, min_row)
                if oka and res and res:getSize().h <= agenda_h then
                    pcall(agenda.free, agenda)
                    agenda, actx = hitbox(res, agenda_action), nctx
                    spare = spare + agenda_h - res:getSize().h
                end
            end
        elseif okt and tw then
            pcall(tw.free, tw)
        end
    end
    local quote
    if spare > 0 and not ctx._shrink then
        local okq, q = pcall(buildQuote, ctx, width, spare - Size.span.vertical_large * 2)
        if okq and q then
            quote = q
            spare = spare - q:getSize().h - Size.span.vertical_large * 2
        elseif not okq then
            logger.warn("Repouso: erro ao montar trecho:", q)
        end
    end

    -- 5.6: personagens do capítulo (X-Ray), também só na sobra
    local people
    if ctx.xray_people and spare > 0 and not ctx._shrink then
        local okp, pw = pcall(buildPeople, ctx, width, spare - Size.span.vertical_large * 2)
        if okp and pw then
            people = pw
            spare = spare - pw:getSize().h - Size.span.vertical_large * 2
        elseif not okp then
            logger.warn("Repouso: erro ao montar personagens:", pw)
        end
    end

    -- 7.7: a nota à mão mais nova, também na sobra (antes das capas crescerem)
    local handnote
    if ctx.handnote and spare > 0 and not ctx._shrink and DashboardView.handnoteBand then
        local okh, hw = pcall(DashboardView.handnoteBand, ctx, width, spare - Size.span.vertical_large * 2)
        if okh and hw then
            handnote = hw
            spare = spare - DashboardView.heightOf(hw) - Size.span.vertical_large * 2
        end
    end

    -- 7.25: em pé, a sobra aumenta as linhas de compromisso e de tarefa (o dedo); 7.28: antes das capas
    if ctx.mode == "standby" and height > width and spare > 0 and not ctx._shrink then
        local fb = { w = focus_tasks or {}, key = "task", build = function(h, row_h)
            return (DashboardView.buildTaskFocus(ctx, width, h, row_h))
        end }
        local ab = { w = agenda_builder == buildAgenda and agenda or {}, key = "event", build = function(h, row_h)
            return hitbox((buildAgenda(actx, width, h, row_h)), agenda_action)
        end }
        spare = DashboardView.growRows({ fb, ab }, spare)
        focus_tasks = focus_tasks and fb.w
        if agenda_builder == buildAgenda then agenda = agenda and ab.w end
    end

    -- sobrou espaço (agenda curta): as capas crescem até a proporção do cartão
    if books and spare > Size.span.vertical_large and bctx.show_covers and not ctx._shrink then
        local okb, nb = pcall(cachedBooks, bctx, width, books_h + spare)
        -- 7.13.2: o formato com capa não coube: tenta com o título numa linha
        if okb and nb and nb:getSize().h > books_h + spare and bctx.compact_covers then
            bctx = setmetatable({ tight_books = true }, { __index = bctx })
            okb, nb = pcall(cachedBooks, bctx, width, books_h + spare)
        end
        if okb and nb and nb:getSize().h <= books_h + spare then
            if books.free then pcall(books.free, books) end
            spare = spare - (nb:getSize().h - books_h)
            books = nb
        end
    end

    local content = VerticalGroup:new{
        align = "left",
        top,
        VerticalSpan:new{ width = air },
        clock,
        VerticalSpan:new{ width = air },
    }
    local function add(w) table.insert(content, w) end
    if cards then
        add(VerticalSpan:new{ width = sep_h })
        add(cards)
    end
    if focus_tasks then
        add(separator(width))
        add(focus_tasks)
    end
    local function addQuote()
        if quote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(quote)
        end
        if people then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(people)
        end
        if handnote then
            add(VerticalSpan:new{ width = Size.span.vertical_large * 2 })
            add(handnote)
        end
    end
    local function filler() add(VerticalSpan:new{ width = math.max(0, spare) }) end
    -- livros encostados na margem de baixo (a mesma distância da borda que a
    -- barra de cima tem): a sobra fica entre a agenda e o filete dos livros
    local function bottomBooks()
        filler()
        if not joined then add(separator(width)) end
        add(books)
    end

    if ctx.section_order == "books" and books then
        -- livros em cima, agenda embaixo
        add(separator(width)); add(books)
        if agenda then add(separator(width)); add(agenda) end
        addQuote()
        filler()
    elseif agenda and books then
        -- agenda em cima; livros centralizados no espaço que sobra embaixo
        add(separator(width)); add(agenda)
        addQuote()
        bottomBooks()
    elseif books then
        addQuote()
        bottomBooks()
    else
        local only = agenda or books
        if only then add(separator(width)); add(only) end
        addQuote()
        filler()
    end
    -- conferência final: com as fontes de verdade a soma pode passar da
    -- altura e empurrar as abas (ou o rodapé) para a borda. Mede os filhos
    -- (não o grupo, que guardaria o tamanho) e, se passou, remonta com a
    -- agenda mais curta e sem o trecho do dia (até 2 vezes).
    local used = 0
    for _, w in ipairs(content) do used = used + w:getSize().h end
    local over = used - height
    local names = agenda and (agenda.names or agenda[1] and agenda[1].names)
    -- 7.28: o compromisso com hora de hoje, que ainda não passou, ficou de fora (um feriado antes
    -- dele, por exemplo): primeiro sai o gráfico da leitura, e a linha da meta fica
    local missing = no_row
    local pin -- 7.31: esse compromisso, quando nem sem o gráfico ele cabe
    local crowd = false -- 7.29: há 2 ou mais por vir hoje e só 1 coube: o gráfico também dá o lugar
    if ctx.mode == "standby" and names and not missing then
        -- o próximo de hoje (ou, sem próximo, o que está acontecendo), dentro do limite de linhas
        local today, going, coming = os.date("%Y%m%d", ctx.now), nil, nil
        local later, fit = 0, 0
        for i, e in ipairs(DashboardView.withoutPast(actx).events or {}) do
            if i > (ctx.max_events or 8) then break end
            if not e.all_day and not e.is_task and os.date("%Y%m%d", e.start) == today then
                if e.start >= ctx.now then
                    coming, later, fit = coming or e, later + 1, fit + (names[e] and 1 or 0)
                elseif (e.finish or 0) > ctx.now then going = going or e end
            end
        end
        local ev = coming or going
        missing = ev ~= nil and not names[ev]
        pin = missing and next(names) and not ctx._pin and ev or nil
        crowd = later > 1 and fit < 2
    end
    local no_graph = (missing or crowd) and cards and height > width and not ctx._no_graph
    local leaner = (lean < 2 and (cards or books) or lean < 3 and (ctx.checklist_line or ctx.plugins_line))
        and (missing or over > 0 and (sw > sh or (ctx._shrink_pass or 0) >= 2))
    local low = missing and no_row and min_row and not no_graph and not leaner
    if no_graph or leaner or low or pin or over > 0 and (ctx._shrink_pass or 0) < 2 then
        logger.dbg("Repouso: conteúdo passou", over, "px; remontando mais curto")
        -- solta já a tentativa descartada (capas incluídas): no bloqueio a
        -- memória é curta e duas montagens inteiras de uma vez podiam fazer
        -- o Kindle fechar o KOReader. No painel, blocos guardados no cache
        -- não são soltos (o free deles não faz nada enquanto estão lá).
        if dots and dots.free then pcall(dots.free, dots) end
        pcall(content.free, content)
        collectgarbage("collect")
        if no_graph then
            return DashboardView._buildFull(setmetatable({ _no_graph = true, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if pin then -- um dia todo dá o lugar a ele (e conta no "+ N eventos")
            return DashboardView._buildFull(setmetatable({ _pin = pin, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if low then
            return DashboardView._buildFull(setmetatable({ _low = true, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        if leaner then
            return DashboardView._buildFull(setmetatable({ _lean = lean + 1, _shrink = false, _shrink_pass = 0 },
                { __index = ctx }))
        end
        return DashboardView._buildFull(setmetatable({
            _shrink = (ctx._shrink or 0) + over + Size.span.vertical_large,
            _shrink_pass = (ctx._shrink_pass or 0) + 1 }, { __index = ctx }))
    end
    if hide_today and not (names and (ctx.today_event and names[ctx.today_event] or not ctx.today_event and next(names))) then
        if dots and dots.free then pcall(dots.free, dots) end
        pcall(content.free, content)
        return DashboardView._buildFull(setmetatable({ _today_line = true, today_hidden = false }, { __index = ctx }))
    end
    if ctx._plan then for _, k in ipairs(FLAGS) do ctx._plan[k] = ctx[k] end end
    if dots then
        add(VerticalSpan:new{ width = dots_gap })
        add(dots)
        height = height + dots:getSize().h + dots_gap
    end

    return FrameContainer:new{
        width = sw,
        height = sh,
        bordersize = 0,
        padding = 0,
        padding_top = 0,
        margin = 0,
        background = C.BG,
        CenterContainer:new{
            -- área de altura `height`: `margin` em cima e `margin_b` embaixo
            dimen = Geom:new{ w = sw, h = sh - (margin_b - margin) },
            LeftContainer:new{
                dimen = Geom:new{ w = width, h = height },
                content,
            },
        },
    }
end
end
