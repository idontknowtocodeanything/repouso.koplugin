--[[--
Janela "Ajustes do painel" (6.6.7): uma janela flutuante, no estilo das
outras do Repouso, aberta pela aba Ajustes. Cada toque liga ou desliga na
hora; 7.3: a janela é refeita no lugar e o painel por baixo é redesenhado
quando ela fecha. "Todos os ajustes…" abre o menu completo do Repouso.
Carregado por repouso_panels.lua: require("repouso_panels_settings")(Panels, P).
]]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Popup = P.Popup
local Size = P.Size
local T = P.T
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local bold = P.bold
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- As linhas da janela: { group, label, desc, on, enabled, toggle | action }
--- (dados, sem widgets). 7.0.1: cada página do painel tem os seus ajustes:
---   Hoje: o modo (e, no Automático, o modo de cada horário), os grupos de
---         tarefas e o painel; Semana: a agenda; Tarefas: o Mindwtr;
---   Notas: o cofre do Obsidian; Notícias: os grupos de feeds.
--- `toggle` muda na hora (7.3: a janela é refeita no lugar, sem fechar);
--- `action` fecha a janela e faz.
function Panels.panelSettingsRows(plugin, page)
    local rows = {}
    page = page or "today"
    local function flag(group, key, label, desc)
        rows[#rows + 1] = { group = group, label = T(label), desc = desc and T(desc), on = plugin:getSetting(key) and true or false,
            enabled = true, toggle = function() plugin:setSetting(key, not plugin:getSetting(key)) end }
    end
    local function action(group, label, fn, desc)
        rows[#rows + 1] = { group = group, label = T(label) .. "  ›", desc = desc and T(desc), enabled = true, action = fn }
    end
    --- 7.1: uma linha que troca de valor a cada toque (`after`: depois de trocar)
    local function cycle(group, key, def, values, fmt, desc, after)
        local cur = tonumber(plugin:getSetting(key)) or def
        local nxt = values[1]
        for i, v in ipairs(values) do if v == cur then nxt = values[i % #values + 1] end end
        rows[#rows + 1] = { group = group, label = fmt(cur), desc = desc and T(desc), enabled = true, cycle = true,
            toggle = function() plugin:setSetting(key, nxt ~= def and nxt or nil); if after then after() end end }
    end
    local function note(group, label)
        rows[#rows + 1] = { group = group, label = T(label), enabled = false, plain = true }
    end
    local mindwtr = plugin:mindwtrConfigured()
    if page == "today" then
        -- 7.0.2: o modo do painel e o da tela de descanso, cada um na sua janela
        for _, scr in ipairs({ "panel", "lock" }) do
            local m = plugin.MODE_BY_KEY[plugin:currentMode(scr) or "full"]
            local desc = m.auto and plugin:autoSummary(T, scr) or plugin.modeText(m, scr, T)
            rows[#rows + 1] = { group = "mode", label = plugin:modeLabel(scr) .. "  ›", desc = desc, enabled = true,
                action = function(screen) Panels.showModePicker(plugin, screen, scr) end }
        end
        -- quais grupos de tarefas aparecem na página Hoje (6.6.8)
        if mindwtr and plugin.TASK_GROUPS and plugin:shows("standby", "tasks") then
            for _, g in ipairs(plugin.TASK_GROUPS) do
                local key = g.key
                rows[#rows + 1] = { group = "tasks", label = T(g.text), on = plugin:panelTaskGroupShown(key), enabled = true,
                    toggle = function() plugin:setPanelTaskGroupShown(key, not plugin:panelTaskGroupShown(key)) end }
            end
        end
        -- 7.0.6: o que entra no Almanaque (tela de descanso e painel); a
        -- ficha muda com a hora e põe primeiro o que está perto
        flag("almanac", "almanac_sun", "Sol", "o próximo nascer ou pôr do sol")
        flag("almanac", "almanac_moon", "Lua", "à noite e nas luas cheia e nova")
        flag("almanac", "almanac_season", "Estação do ano")
        flag("almanac", "almanac_holiday", "Próximo feriado", "nos próximos 60 dias")
        -- 7.0.5: as manchetes no Almanaque
        if plugin.newsConfigured and plugin:newsConfigured() then
            flag("almanac", "almanac_news", "Manchetes das notícias", "das notícias RSS, as mais novas")
        end
        flag("panel", "panel_tap_close", "Fechar com um toque fora das áreas")
        flag("panel", "morning_summary", "Resumo da manhã")
        -- 7.1: menos redesenhos com o painel aberto muito tempo
        cycle("panel", "panel_clock_step", 1, { 1, 5, 15 }, function(v)
            return v == 1 and T("Relógio do painel: a cada minuto") or string.format(T("Relógio do painel: a cada %d min"), v) end,
            "toque para trocar: 1, 5 ou 15 min; menos redesenhos gastam menos bateria")
    elseif page == "week" then
        flag("agenda", "week_page_strip", "Faixa da semana no alto")
        flag("agenda", "show_holidays", "Feriados nacionais")
        flag("agenda", "show_calendar_tags", "Calendário de cada evento")
        flag("agenda", "hide_declined", "Esconder convites recusados")
        if mindwtr then flag("agenda", "mindwtr_in_agenda", "Tarefas com prazo na agenda") end
        action("agenda", "Atualizar os calendários agora", function() plugin:downloadInteractive("agenda", false,
            function() plugin:refreshPanel() end) end)
    elseif page == "tasks" then
        -- 7.0.3: de onde vêm as tarefas (Mindwtr ou TaskNotes do Obsidian)
        local src = plugin:tasksSource()
        local vault = plugin:getSetting("obsidian_vault")
        if mindwtr or (type(vault) == "string" and vault ~= "") then
            for _, o in ipairs({ { "mindwtr", "Mindwtr" }, { "tasknotes", "TaskNotes (Obsidian)" } }) do
                local key = o[1]
                rows[#rows + 1] = { group = "tasks_src", label = T(o[2]), radio = true, enabled = true, on = src == key,
                    toggle = function() plugin:setSetting("tasks_source", key) end }
            end
        end
        if src == "tasknotes" then
            action("tasks_page_tn", "Nova tarefa", function() Panels.newTaskNote(plugin) end)
            if plugin:vaultCloudRef() then
                action("tasks_page_tn", "Sincronizar o cofre agora", function() plugin:syncVaultNow() end)
            end
        elseif not mindwtr then
            -- 7.3: o caminho vem da tabela de caminhos (repouso_menu.lua)
            note("tasks_page", string.format(T("Configure o Mindwtr em %s, ou use o TaskNotes no cofre do Obsidian."),
                plugin.menuPath and plugin.menuPath("mindwtr") or "Repouso"))
        else
            action("tasks_page", "Nova tarefa", function() Panels.newTask(plugin) end)
            action("tasks_page", "Projetos", function() Panels.showProjects(plugin) end)
            action("tasks_page", "Atualizar as tarefas agora", function() plugin:downloadInteractive("mindwtr", false,
                function() plugin:refreshPanel() end) end)
            flag("tasks_page", "tasks_page_projects", "Projetos nesta página")
            flag("tasks_page", "mindwtr_in_agenda", "Tarefas com prazo na agenda")
        end
    elseif page == "notes" then
        -- 7.5.1: a integração com o Obsidian é opcional; desligada, a página
        -- fica só com as notas locais (a pasta e o servidor continuam guardados)
        local off = plugin:getSetting("obsidian_off") and true or false
        local function obsRow()
            rows[#rows + 1] = { group = "notes_obs", label = T("Integração com o Obsidian"), on = not off, enabled = true,
                desc = T(off and "desligada: só as notas locais" or "cofre, sincronização e TaskNotes"),
                toggle = function() plugin:setObsidianEnabled(off) end }
        end
        if off then obsRow(); return rows end
        local d = plugin:getSetting("obsidian_vault")
        action("notes", "Pasta no Kindle", function() plugin:chooseVaultDir() end,
            type(d) == "string" and (d:match("([^/]+)$") or d) or "nenhuma")
        action("notes", "Servidor WebDAV", function() plugin:chooseVaultServer() end,
            plugin.vaultRemoteText and plugin:vaultCloudRef() and plugin:vaultRemoteText() or "só no Kindle")
        if type(d) == "string" and d ~= "" then
            -- 7.2: o cofre pela cópia no Kindle (sem Wi-Fi), a busca e a nota do dia
            action("notes_nav", "Navegar no cofre", function() require("repouso_panels").showVaultLocal(plugin) end,
                "a cópia no Kindle, sem Wi-Fi")
            action("notes_nav", "Buscar no cofre", function() require("repouso_panels").vaultSearch(plugin) end,
                "pelo nome ou pelo texto")
            action("notes_nav", "Nota do dia", function() require("repouso_panels").openDaily(plugin) end,
                "pasta e formato das Notas diárias do Obsidian")
        end
        if plugin:vaultCloudRef() then
            action("notes", "Sincronizar agora", function() plugin:syncVaultNow() end,
                plugin.vaultStatus and plugin:vaultStatus(os.time()) or nil)
            -- 7.0.2: o cofre inteiro no servidor
            action("notes", "Navegar no servidor", function() require("repouso_panels").showVault(plugin) end,
                "pastas e notas no servidor (com Wi-Fi)")
        end
        obsRow()
    elseif page == "news" then
        local okr, groups = pcall(function() return (require("repouso_rss").groups(plugin:icsDir())) end)
        local chosen = {}
        for _, t in ipairs(type(plugin:getSetting("news_groups")) == "table" and plugin:getSetting("news_groups") or {}) do
            chosen[t] = true
        end
        for _, g in ipairs(okr and groups or {}) do
            local title = g.title
            rows[#rows + 1] = { group = "news", label = tostring(title), on = chosen[title] or false, enabled = true,
                toggle = function()
                    local list, found = {}, false
                    for _, t in ipairs(type(plugin:getSetting("news_groups")) == "table" and plugin:getSetting("news_groups") or {}) do
                        if t == title then found = true else list[#list + 1] = t end
                    end
                    if not found then list[#list + 1] = title end
                    plugin:setSetting("news_groups", #list > 0 and list or nil)
                end }
        end
        if not (okr and groups and #groups > 0) then
            note("news", "Nenhum grupo de feeds: instale o plugin RSS Reader e crie um grupo nele.")
        else
            action("news_more", "Atualizar as notícias agora", function()
                plugin:refreshNewsInteractive(function() plugin:refreshPanel() end) end)
            flag("news_more", "almanac_news", "Manchetes no Almanaque", "na tela de descanso e no painel, no modo Almanaque")
            -- 7.1: limpeza automática (um toque troca o valor; já limpa)
            local function prune() pcall(plugin.pruneNews, plugin, nil, true) end
            cycle("news_clean", "news_per_feed", 20, { 10, 20, 40 }, function(v) return string.format(T("Até %d notícias por feed"), v) end,
                "toque para trocar: 10, 20 ou 40 (as mais novas ficam)", prune)
            cycle("news_clean", "news_max_age", 14, { 7, 14, 30, 0 }, function(v)
                return v == 0 and T("Notícias antigas: guardar") or string.format(T("Apagar notícias com mais de %d dias"), v) end,
                "toque para trocar: 7, 14, 30 dias ou nunca; as 3 mais novas de cada feed sempre ficam", prune)
        end
    end
    return rows
end

local GROUP_TITLES = { mode = "MODELO", auto = "MODELO DE CADA HORÁRIO", tasks = "TAREFAS NA PÁGINA HOJE", panel = "PAINEL",
    agenda = "AGENDA", tasks_page = "TAREFAS (MINDWTR)", notes = "COFRE DO OBSIDIAN", news = "GRUPOS DE NOTÍCIAS",
    news_more = "NOTÍCIAS", news_clean = "LIMPEZA AUTOMÁTICA", band = "MODELO", tasks_src = "TAREFAS DE ONDE", tasks_page_tn = "TAREFAS (TASKNOTES)", almanac = "ALMANAQUE" }
Panels.SETTINGS_GROUP_TITLES = GROUP_TITLES

function Panels.panelSettingsItems(w, c, rows, on_tap)
    local items = {}
    local tf, bf = regular(0.027), bold(0.027)
    local df = regular(0.021)
    local last
    for i, r in ipairs(rows) do
        local head
        if r.group ~= last then
            -- o título vai junto com a primeira linha (nunca sozinho no fim da página)
            head = VerticalGroup:new{ align = "left" }
            if last then head[#head + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
            head[#head + 1] = sectionLabel(T(GROUP_TITLES[r.group] or "PAINEL"), w, c)
            last = r.group
        end
        -- 7.3: ☑/☐ para ligar e desligar; ●/○ só para escolher um
        local mark = (r.action or r.plain or r.cycle) and "" or r.radio and (r.on and "●  " or "○  ") or (r.on and "☑  " or "☐  ")
        local vg = VerticalGroup:new{ align = "left",
            r.plain and cappedBox(r.label, tf, w, c.muted, c.bg, 3)
                or text(mark .. r.label, r.on and bf or tf, r.enabled and c.text or c.muted, w),
        }
        if r.desc then
            -- a descrição recuada, embaixo do nome, em até 2 linhas
            local indent = math.floor(w * 0.06)
            vg[#vg + 1] = HorizontalGroup:new{ HorizontalSpan:new{ width = indent },
                cappedBox(r.desc, df, w - indent, c.muted, c.bg, 2) }
        end
        vg[#vg + 1] = VerticalSpan:new{ width = Size.span.vertical_default * 2 }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        if r.enabled then box.tap_callback = function() on_tap(i) end end
        if head then
            head[#head + 1] = box
            items[#items + 1] = head
        elseif r.keep and items[#items] and items[#items].keep_group == r.group then
            -- 7.0.1: o bloco fica inteiro numa página da janela
            local prev = items[#items]
            prev[#prev + 1] = box
            if prev.resetLayout then prev:resetLayout() end
        else
            items[#items + 1] = box
        end
        if head and r.keep then head.keep_group = r.group end
    end
    return items
end

local PAGE_NAMES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias" }

--- Abre uma janela de ajustes com `rows` (veja panelSettingsRows). `opts`:
--- title, subtitle, page (da janela), reopen (função que reabre depois de
--- um toggle), back (texto e função do botão da esquerda).
function Panels.showSettingsRows(plugin, screen, rows, opts)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    local function redraw()
        if screen and plugin.standby_screen == screen and screen.render then
            pcall(screen.render, screen)
            UIManager:setDirty(screen, "ui")
        end
    end
    local changed = false -- 7.3: algo mudou (o painel é redesenhado ao fechar)
    local tap
    local function pagesOf(list) return Popup.paginate(Panels.panelSettingsItems(w, c, list, tap), Popup.fixedBodyHeight(), w, true) end
    function tap(i)
        local r = rows[i]
        if not (r and (r.toggle or r.action)) then return end
        plugin.diag.last_tap = "ajustes do painel: " .. tostring(r.label)
        if r.action then
            popup._close_how = "ajuste: abrir"
            UIManager:close(popup)
            local ok, err = pcall(r.action, screen)
            if not ok then plugin.diag.last_error = "ajustes do painel: " .. tostring(err) end
            return
        end
        local ok, err = pcall(r.toggle)
        if not ok then plugin.diag.last_error = "ajustes do painel: " .. tostring(err) end
        pcall(function() require("repouso_bookadvisor").invalidate() end)
        changed = true
        -- 7.3: a escolha de modelo volta sozinha (opts.chosen); o resto troca
        -- no lugar: a janela é refeita sem fechar e reabrir (sem piscar)
        local after = opts.chosen and opts.chosen(r)
        if after then
            popup._close_how = "ajuste trocado"
            UIManager:close(popup)
            after()
            return
        end
        if opts.rows_fn then
            rows = opts.rows_fn()
            popup.pages = pagesOf(rows)
            if popup.page > #popup.pages then popup.page = #popup.pages end
            popup:build()
            UIManager:setDirty(popup, "ui")
            return
        end
        local p = popup and popup.page
        popup._close_how = "ajuste trocado"
        UIManager:close(popup)
        if opts.reopen then opts.reopen(p) end
    end
    popup = Popup:new{
        title = opts.title,
        subtitle = opts.subtitle,
        colors = c,
        fixed = true,
        page = opts.page or 1,
        pages = pagesOf(rows),
        buttons = {
            opts.back or { text = T("Todos os ajustes…"), close = true, callback = function() plugin:showFullSettings(screen) end },
        },
        -- 7.3: sem "Fechar": fechar pelo ×, tocando fora ou com Voltar redesenha
        -- o painel; depois de uma troca, qualquer jeito de fechar redesenha
        on_close = function()
            local how = popup and popup._close_how
            if changed or how == "×" or how == "toque fora" or how == "voltar" then redraw() end
        end,
    }
    if popup.page > #(popup.pages or {}) then popup.page = 1 end
    UIManager:show(popup)
    return popup
end

--- Abre a janela. `screen`: o painel aberto (redesenhado a cada mudança);
--- 7.0.1: os ajustes são os da página do painel que está na tela.
function Panels.showPanelSettings(plugin, screen, page, panel_page)
    panel_page = panel_page or (screen and screen.page) or "today"
    if not PAGE_NAMES[panel_page] then panel_page = "today" end
    return Panels.showSettingsRows(plugin, screen, Panels.panelSettingsRows(plugin, panel_page), {
        title = T("Ajustes") .. " · " .. T(PAGE_NAMES[panel_page]),
        subtitle = panel_page == "today" and T("cada tela com o seu modelo") or T("desta página"),
        page = page,
        rows_fn = function() return Panels.panelSettingsRows(plugin, panel_page) end,
    })
end

--- 7.0.2: escolher o modo de uma tela ("panel" ou "lock"); no Automático,
--- também o modo de cada horário. Volta aos Ajustes de Hoje.
function Panels.showModePicker(plugin, screen, scr, page)
    local function build()
        local rows = {}
        local cur = plugin:currentMode(scr)
        for _, m in ipairs(plugin.MODES or {}) do
            local key = m.key
            rows[#rows + 1] = { group = "mode", label = T(m.name), radio = true, enabled = true, on = cur == key,
                desc = m.auto and plugin:autoSummary(T, scr) or plugin.modeText(m, scr, T), mode_key = key,
                toggle = function() plugin:applyMode(key, nil, scr) end }
        end
        if cur == "auto" then
            for _, b in ipairs(plugin.LOCK_BANDS or {}) do
                local band = b
                local bm = plugin.MODE_BY_KEY[plugin:autoBandMode(band.key, scr)]
                rows[#rows + 1] = { group = "auto", keep = true, label = T(band.name) .. ":  " .. T(bm.name) .. "  ›",
                    enabled = true, action = function(sc) Panels.showAutoBand(plugin, sc, band, scr) end }
            end
        end
        return rows
    end
    local back = function() Panels.showPanelSettings(plugin, screen, nil, "today") end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T(scr == "lock" and "Modelo da tela de descanso" or "Modelo do painel"),
        page = page,
        rows_fn = build,
        -- 7.3: escolheu um modelo: volta sozinha para Ajustes e avisa qual
        -- ("Muda com a hora" fica aqui, para escolher o modelo de cada horário)
        chosen = function(r)
            local m = r.mode_key and plugin.MODE_BY_KEY[r.mode_key]
            if not m or m.auto then return nil end
            return function()
                back()
                Popup.toast(string.format(T(scr == "lock" and "Modelo da tela de descanso: %s" or "Modelo do painel: %s"), T(m.name)))
            end
        end,
        back = { text = T("‹ Ajustes"), close = true, callback = back },
    })
end

--- 7.0.1: escolher o modo de uma parte do dia (Automático) numa tela; volta
--- à escolha do modo dessa tela.
function Panels.showAutoBand(plugin, screen, band, scr)
    scr = scr or "panel"
    local rows = {}
    local cur = plugin:autoBandMode(band.key, scr)
    for _, m in ipairs(plugin.MODES or {}) do
        if not m.auto then
            local key = m.key
            rows[#rows + 1] = { group = "band", label = T(m.name), desc = plugin.modeText(m, scr, T), radio = true,
                enabled = true, on = cur == key, toggle = function() plugin:setAutoBandMode(band.key, key, scr) end }
        end
    end
    local back = function() Panels.showModePicker(plugin, screen, scr, 2) end
    return Panels.showSettingsRows(plugin, screen, rows, {
        title = T(band.name),
        subtitle = T(scr == "lock" and "tela de descanso" or "painel"),
        reopen = back,
        back = { text = T("‹ Voltar"), close = true, callback = back },
    })
end
end
