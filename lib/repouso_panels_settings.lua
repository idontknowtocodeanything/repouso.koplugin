--[[--
Janela "Ajustes do painel" (6.6.7): uma janela flutuante, no estilo das
outras do Repouso, aberta pela aba Ajustes. Cada toque liga ou desliga na
hora; 7.3: a janela é refeita no lugar e o painel por baixo é redesenhado
quando ela fecha. "Todos os ajustes…" abre o menu completo do Repouso.
Carregado por repouso_panels.lua: require("repouso_panels_settings")(Panels, P).
]]
return function(Panels, P)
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
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local Style = require("repouso_style")

-- 7.26: das chaves que só aparecem fora do padrão, as trocadas nesta janela (ficam até ela fechar)
local touched = {}

--- As linhas da janela: { group, label, desc, on, enabled, toggle | action }
--- (dados, sem widgets). 7.0.1: cada página do painel tem os seus ajustes:
---   Hoje: o modelo de cada tela, os grupos de tarefas e o painel; Semana: a agenda; Tarefas: o Mindwtr;
---   Notas: o cofre do Obsidian; Notícias: a limpeza.
--- `toggle` muda na hora (7.3: a janela é refeita no lugar, sem fechar);
--- `action` fecha a janela e faz.
--- `tm` (7.26): o menu por trás da janela do cofre, redesenhado depois de uma escolha.
--- A linha do modelo da tela de descanso (7.28: nos Ajustes de qualquer aba).
function Panels.lockModeRow(plugin)
    return { group = "mode", label = plugin:modeLabel("lock") .. " ›", enabled = true,
        action = function(screen) Panels.showModePicker(plugin, screen, "lock") end }
end

function Panels.panelSettingsRows(plugin, page, tm)
    local rows = {}
    page = page or "today"
    local function flag(group, key, label, desc)
        rows[#rows + 1] = {
            group = group,
            label = T(label),
            desc = desc and T(desc),
            on = plugin:getSetting(key) and true or false,
            enabled = true,
            toggle = function() plugin:setSetting(key, not plugin:getSetting(key)) end,
        }
    end
    --- 7.26: uma chave que quase ninguém muda: só aparece fora do padrão (`def`)
    local function rare(group, key, def, label, desc)
        if (plugin:getSetting(key) and true or false) == def and not touched[key] then return end
        flag(group, key, label, desc)
        local flip = rows[#rows].toggle
        rows[#rows].toggle = function() touched[key] = true; flip() end
    end
    local function action(group, label, fn, desc)
        rows[#rows + 1] =
            { group = group, label = T(label) .. " ›", desc = desc and T(desc), enabled = true, action = fn }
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
        -- 7.0.2: o modelo da tela de descanso. 7.18: só o nome; a descrição está
        -- na janela que abre. 7.24: o do painel se escolhe em Mais, ao lado
        rows[#rows + 1] = Panels.lockModeRow(plugin)
        action(
            "panel",
            "Relógio do painel",
            function(screen) plugin:showClockPicker(screen) end,
            "estilo, tamanho e negrito"
        ) -- 7.17: vinha em Mais
        -- 7.26: a aba Fechar já fecha com um toque: só para quem ligou
        rare("panel", "panel_tap_close", false, "Fechar com um toque fora das áreas")
        flag("panel", "morning_summary", "Resumo da manhã")
        -- quais grupos de tarefas aparecem na página Hoje (6.6.8)
        if plugin:tasksSource() == "mindwtr" and plugin.TASK_GROUPS and plugin:shows("standby", "tasks") then
            for _, g in ipairs(plugin.TASK_GROUPS) do
                local key = g.key
                rows[#rows + 1] = {
                    group = "tasks",
                    label = T(g.text),
                    on = plugin:panelTaskGroupShown(key),
                    enabled = true,
                    toggle = function() plugin:setPanelTaskGroupShown(key, not plugin:panelTaskGroupShown(key)) end,
                }
            end
        end
        -- 7.0.6: o que entra no Almanaque (tela de descanso e painel); a
        -- ficha muda com a hora e põe primeiro o que está perto
        -- 7.24: só com a faixa "Sol, lua, estação e feriado" ligada numa das telas
        local band = plugin:currentMode("panel") == "sheet" and plugin:shows("standby", "almanac")
            or plugin:lockBaseMode() == "sheet" and plugin:shows("screensaver", "almanac")
        -- 7.26: a faixa já escolhe o que mostrar pela hora: cada linha só para quem a desligou
        if band then
            rare("almanac", "almanac_sun", true, "Sol", "o próximo nascer ou pôr do sol")
            rare("almanac", "almanac_moon", true, "Lua", "à noite e nas luas cheia e nova")
            rare("almanac", "almanac_season", true, "Estação do ano")
            rare("almanac", "almanac_holiday", true, "Próximo feriado", "nos próximos 60 dias")
        end
        -- 7.0.5: as manchetes no Almanaque
        if band and plugin.newsConfigured and plugin:newsConfigured() then
            rare("almanac", "almanac_news", true, "Manchetes das notícias", "das notícias RSS, as mais novas")
        end
    elseif page == "week" then
        flag("agenda", "week_page_strip", "Faixa da semana no alto")
        flag("agenda", "show_holidays", "Feriados nacionais")
        flag("agenda", "show_calendar_tags", "Calendário de cada evento")
        flag("agenda", "show_location", "Local do evento")
        if plugin:tasksSource() then flag("agenda", "mindwtr_in_agenda", "Tarefas com prazo na agenda") end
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
        -- (7.26: com o TaskNotes, Mais › Atualizar agora já inclui o cofre)
        if src ~= "tasknotes" and not mindwtr then
            -- 7.3: o caminho vem da tabela de caminhos (repouso_menu.lua)
            note("tasks_page", string.format(T("Configure o Mindwtr em %s, ou use o TaskNotes no cofre do Obsidian."),
                plugin.menuPath and plugin.menuPath("mindwtr") or "Repouso"))
        elseif src ~= "tasknotes" then
            action("tasks_page", "Projetos", function() Panels.showProjects(plugin) end)
            flag("tasks_page", "tasks_page_projects", "Projetos nesta página")
        end
    elseif page == "notes" then
        -- 7.5.1: a integração com o Obsidian é opcional; desligada, a página
        -- fica só com as notas locais (a pasta e o servidor continuam guardados)
        local off = plugin:getSetting("obsidian_off") and true or false
        local function obsRow()
            rows[#rows + 1] = { group = "notes", label = T("Integração com o Obsidian"), on = not off, enabled = true,
                desc = T(off and "desligada: só as notas locais" or "cofre, sincronização e TaskNotes"),
                toggle = function() plugin:setObsidianEnabled(off) end }
        end
        if off then obsRow(); return rows end
        local d = plugin:getSetting("obsidian_vault")
        action("notes", "Pasta no Kindle", function() plugin:chooseVaultDir(tm) end,
            type(d) == "string" and (d:match("([^/]+)$") or d) or "nenhuma")
        local ref = plugin:vaultCloudRef() -- (7.26: com o nome dele, que só o menu mostrava)
        action("notes", "Servidor WebDAV", function() plugin:chooseVaultServer(tm) end,
            ref and plugin.vaultRemoteText and (ref.name and ref.name .. " · " or "") .. plugin:vaultRemoteText()
                or "só no Kindle")
        -- 7.18: navegar, buscar e a nota do dia ficam só na aba e na janela Cofre
        if plugin:vaultCloudRef() then
            action("notes", "Sincronizar agora", function() plugin:syncVaultNow() end,
                plugin.vaultStatus and plugin:vaultStatus(os.time()) or nil)
            -- (com as abas, ele está em Notas › Cofre › No servidor)
            if plugin:getSetting("panel_pages") == false then
                action("notes", "Cofre no servidor (Wi-Fi)", function() Panels.showVault(plugin) end)
            end
        end
        -- 7.26: era o toque longo do submenu do cofre
        if type(d) == "string" and d ~= "" then
            action("notes", "Esquecer a pasta", function() plugin:forgetVaultDir(tm) end)
        end
        obsRow()
    elseif page == "news" then
        local okr, groups = pcall(function() return (require("repouso_rss").groups(plugin:icsDir())) end)
        -- 7.26: os grupos se escolhem só em Todas as notícias › Grupos (eram duas listas iguais)
        if not (okr and groups and #groups > 0) then
            note("news", "Nenhum grupo de feeds: instale o plugin RSS Reader e crie um grupo nele.")
        else
            -- 7.1: limpeza automática (um toque troca o valor; já limpa)
            local function prune() pcall(plugin.pruneNews, plugin, nil, true) end
            cycle(
                "news_clean",
                "news_per_feed",
                20,
                { 10, 20, 40 },
                function(v) return string.format(T("Até %d notícias por feed"), v) end,
                "toque para trocar: 10, 20 ou 40 (as mais novas ficam)",
                prune
            )
            -- 7.25: um prazo só (o "Guardar notícias por" do menu entrou aqui)
            local keep, age = plugin:newsAge()
            local nxt = keep > 0 and 0 or 3
            for _, v in ipairs({ 30, 14, 7, 3 }) do if keep > 0 and v > keep then nxt = v end end
            rows[#rows + 1] = { group = "news_clean", enabled = true, cycle = true,
                label = keep == 0 and T("Notícias antigas: guardar") or keep == 1 and T("Apagar notícias com mais de 1 dia")
                    or string.format(T("Apagar notícias com mais de %d dias"), keep),
                desc = age > keep and T("toque para trocar; as que ainda estão no feed ficam até 14 dias, e as 3 mais novas sempre")
                    or T("toque para trocar: 3, 7, 14, 30 dias ou nunca; as 3 mais novas de cada feed ficam"),
                toggle = function()
                    plugin:setSetting("news_max_age", nxt ~= 3 and nxt or nil)
                    plugin:setSetting("news_keep_days", nil)
                    prune()
                end }
        end
    end
    return rows
end

local GROUP_TITLES = {
    mode = "MODELO",
    tasks = "TAREFAS NA PÁGINA HOJE",
    panel = "PAINEL",
    agenda = "AGENDA",
    tasks_page = "TAREFAS (MINDWTR)",
    notes = "COFRE DO OBSIDIAN",
    news = "GRUPOS DE NOTÍCIAS",
    news_clean = "LIMPEZA AUTOMÁTICA",
    tasks_src = "TAREFAS DE ONDE",
    almanac = "SOL, LUA E FERIADOS",
}

--- 7.26: uma linha que sobe e desce: o nome e dois botões (▲ ▼) à direita.
local function moveRow(r, i, w, c, on_tap)
    local size, b, gap = Style.px(56), Size.border.button or Size.border.thin * 2, Size.span.horizontal_default * 2
    local row = HorizontalGroup:new{ align = "center" }
    local name = text(r.label, regular(0.030), c.text, w - 2 * (size + gap))
    row[1], row[2] = name, HorizontalSpan:new{ width = w - 2 * size - gap - name:getSize().w }
    for k, dir in ipairs({ -1, 1 }) do
        local can = r.can[dir]
        local btn = FrameContainer:new{ bordersize = b, margin = 0, padding = 0, radius = Size.radius.window,
            color = can and c.text or c.bg, background = c.bg,
            CenterContainer:new{ dimen = Geom:new{ w = size - 2 * b, h = size - 2 * b },
                text(can and (dir < 0 and "▲" or "▼") or " ", bold(0.030), c.text) } }
        btn.tap_callback = can and function() on_tap(i, dir) end or nil
        if k == 2 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        row[#row + 1] = btn
    end
    -- a folga entre as linhas (os botões ficam soltos no grupo: a janela acha o toque neles)
    row[#row + 1] = VerticalSpan:new{ width = size + 2 * Size.span.vertical_default }
    return row
end

--- `titled`: o grupo que já é o título da janela, sem outro rótulo.
function Panels.panelSettingsItems(w, c, rows, on_tap, titled)
    local items = {}
    local tf, bf = regular(0.027), bold(0.027)
    local df = regular(0.021)
    local gap = Size.span.horizontal_default * 2
    local last
    for i, r in ipairs(rows) do
        local head
        if r.group == "mode" or r.group == titled then last = r.group -- 7.25: "Modelo do painel" já é o título da janela
        elseif r.group ~= last then
            -- o título vai junto com a primeira linha (nunca sozinho no fim da página)
            if last then items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
            head = VerticalGroup:new{ align = "left", sectionLabel(T(GROUP_TITLES[r.group] or "PAINEL"), w, c) }
            last = r.group
        end
        -- 7.3: ☑/☐ para ligar e desligar; ●/○ só para escolher um
        local mark = (r.action or r.plain or r.cycle) and ""
            or r.radio and (r.on and "●  " or "○  ")
            or (r.on and "☑  " or "☐  ")
        local vg = VerticalGroup:new{
            align = "left",
            r.plain and cappedBox(r.label, tf, w, c.muted, c.bg, 3)
                or text(mark .. r.label, r.on and bf or tf, r.enabled and c.text or c.muted, w),
        }
        local side = r.desc and text(r.desc, df, c.muted)
        local free = side and w - vg[1]:getSize().w - side:getSize().w or 0
        if side and free >= gap then
            -- 7.18: a descrição à direita, na linha do nome: as linhas ficam da mesma altura
            vg = HorizontalGroup:new{ align = "center", vg, HorizontalSpan:new{ width = free }, side }
        elseif side then
            side:free()
            -- não coube: recuada, embaixo do nome, em até 2 linhas
            local indent = math.floor(w * 0.06)
            vg[#vg + 1] = HorizontalGroup:new{ HorizontalSpan:new{ width = indent },
                cappedBox(r.desc, df, w - indent, c.muted, c.bg, 2) }
        end
        local box = r.can and moveRow(r, i, w, c, on_tap)
            or Popup.row(vg, c.bg, r.enabled and function() on_tap(i) end or nil)
        if head then
            head[#head + 1] = box
            items[#items + 1] = head
        else
            items[#items + 1] = box
        end
    end
    return items
end

local PAGE_NAMES = { today = "Hoje", week = "Semana", tasks = "Tarefas", notes = "Notas", news = "Notícias" }

--- Abre uma janela de ajustes com `rows` (veja panelSettingsRows). `opts`:
--- title, subtitle, page (da janela), reopen (função que reabre depois de
--- um toggle), back (texto e função do botão da esquerda), extra (um botão antes).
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
    local function pagesOf(list)
        return Popup.paginate(Panels.panelSettingsItems(w, c, list, tap, opts.titled), Popup.fixedBodyHeight(), w, true)
    end
    function tap(i, dir)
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
        local ok, err = pcall(r.toggle, dir)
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
    local buttons = { opts.back or { text = T("Todos os ajustes…"), close = true,
        callback = function() plugin:showFullSettings(screen) end } }
    if opts.extra then table.insert(buttons, 1, opts.extra) end
    popup = Popup:new{
        title = opts.title,
        subtitle = opts.subtitle,
        colors = c,
        fixed = true,
        page = opts.page or 1,
        pages = pagesOf(rows),
        buttons = buttons,
        -- 7.3: sem "Fechar": fechar pelo ×, tocando fora ou com Voltar redesenha
        -- o painel; depois de uma troca, qualquer jeito de fechar redesenha
        on_close = function()
            local how = popup and popup._close_how
            if changed or how == "×" or how == "toque fora" or how == "voltar" then redraw() end
            if opts.on_close then opts.on_close() end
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
    touched = {}
    local function build()
        local rows = Panels.panelSettingsRows(plugin, panel_page)
        if panel_page ~= "today" then table.insert(rows, 1, Panels.lockModeRow(plugin)) end -- (em Hoje, já vem)
        return rows
    end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T("Ajustes") .. " · " .. T(PAGE_NAMES[panel_page]),
        page = page,
        rows_fn = build,
        -- 7.26: vale para a barra toda: o mesmo botão nos ajustes de qualquer página
        extra = plugin:getSetting("panel_pages") ~= false and { text = T("Ordem das abas"), close = true,
            callback = function() Panels.showPageOrder(plugin, screen, panel_page) end } or nil,
    })
end

--- 7.26: Avançado › Cofre do Obsidian abre os ajustes da página Notas (era um
--- submenu com as mesmas linhas). `tm`: o menu, que fica por trás.
function Panels.showVaultSettings(plugin, tm)
    local function build() return Panels.panelSettingsRows(plugin, "notes", tm) end
    return Panels.showSettingsRows(plugin, nil, build(), {
        title = T("Cofre do Obsidian"), titled = "notes",
        rows_fn = build,
        back = { text = T("‹ Voltar"), close = true, callback = function() end },
        on_close = function() if tm and tm.updateItems then tm:updateItems() end end,
    })
end

--- 7.26: a ordem das abas do painel. Mais e Fechar ficam no fim, e o painel
--- continua abrindo em Hoje, em qualquer lugar da barra.
function Panels.showPageOrder(plugin, screen, from)
    local View = require("repouso_view")
    local function build()
        local pages, rows = View.pagesIn(plugin:getSetting("page_order")), {}
        for i, p in ipairs(pages) do
            rows[i] = { group = "mode", label = T(View.PAGE_TITLES[p]), enabled = true, page = p,
                can = { [-1] = i > 1, [1] = i < #pages },
                toggle = function(dir)
                    local out = {}
                    for k, v in ipairs(pages) do out[k] = v end
                    if not out[i + dir] then return end
                    out[i], out[i + dir] = out[i + dir], out[i]
                    local same = table.concat(out, ",") == table.concat(View.PAGES, ",")
                    plugin:setSetting("page_order", not same and out or nil)
                end }
        end
        if table.concat(pages, ",") ~= table.concat(View.PAGES, ",") then
            rows[#rows + 1] = { group = "mode", label = T("Voltar à ordem original"), enabled = true, cycle = true,
                toggle = function() plugin:setSetting("page_order", nil) end }
        end
        return rows
    end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T("Ordem das abas"),
        subtitle = T("da esquerda para a direita"),
        rows_fn = build,
        back = { text = T("‹ Ajustes"), close = true,
            callback = function() Panels.showPanelSettings(plugin, screen, nil, from) end },
    })
end

--- 7.0.2: escolher o modelo de uma tela ("panel" ou "lock"). Volta aos Ajustes da aba aberta
--- (7.17: `more`: aberta em Mais, mostra a página Hoje com o modelo escolhido).
--- 7.27: na tela de descanso, a Automática e os ajustes dela; `fixed`: a lista de Sempre o mesmo.
function Panels.showModePicker(plugin, screen, scr, page, more, fixed)
    local function auto()
        local l = plugin:autoLines()
        local smart = plugin:currentMode("lock") == "smart"
        local function after(list, cur)
            for i, o in ipairs(list) do if o[1] == cur then return list[i % #list + 1][1] end end
            return list[1][1]
        end
        local out = {
            { group = "mode", label = T("Automática"), radio = true, enabled = true, on = smart, mode_key = "smart",
                desc = plugin.modeText(plugin.MODE_BY_KEY.smart, "lock", T),
                toggle = function() plugin:applyMode("smart", nil, "lock") end },
            smart and { group = "mode", label = l[1][1] .. ": " .. l[1][2], cycle = true, enabled = true,
                toggle = function() plugin:setAutoBook(after(plugin.AUTO_BOOK, plugin:autoBookKey())) end },
            plugin:lockDayKey() and { group = "mode", label = l[2][1] .. ": " .. l[2][2], cycle = true, enabled = true,
                toggle = function() plugin:setLockDay(after(plugin.AUTO_DAY, plugin:lockDayKey())) end },
            { group = "mode", label = l[3][1] .. ": " .. l[3][2] .. " ›", enabled = true,
                action = function() Panels.showModePicker(plugin, screen, "lock", nil, more, true) end },
        }
        local rows = {}
        for n = 1, 4 do if out[n] then rows[#rows + 1] = out[n] end end
        return rows
    end
    local function build()
        if scr == "lock" and not fixed then return auto() end
        local rows = {}
        if fixed then
            for _, f in ipairs(plugin:fixedList()) do
                rows[#rows + 1] = { group = "mode", label = plugin.fixedName(f.model, T), radio = true, enabled = true,
                    on = f.on, desc = plugin.modeText(f.model, "lock", T), mode_key = f.key,
                    toggle = function() plugin:applyMode(f.key, nil, "lock") end }
            end
            return rows
        end
        local cur = plugin:currentMode(scr)
        for _, m in ipairs(plugin:modeList(scr)) do -- 7.24: na ordem do menu
            local key = m.key
            rows[#rows + 1] = {
                group = "mode",
                label = plugin.modeFullName(m, T),
                radio = true,
                enabled = true,
                on = cur == key,
                desc = plugin.modeText(m, scr, T),
                mode_key = key,
                toggle = function() plugin:applyMode(key, nil, scr) end,
            }
        end
        return rows
    end
    local back = fixed and function() Panels.showModePicker(plugin, screen, "lock", nil, more) end
        or more and function() plugin:showPanelMore(screen) end
        or function() Panels.showPanelSettings(plugin, screen) end
    return Panels.showSettingsRows(plugin, screen, build(), {
        title = T(fixed and "Sempre o mesmo" or scr == "lock" and "Modelo da tela de descanso" or "Modelo do painel"),
        page = page,
        rows_fn = build,
        -- 7.3: escolheu um modelo: volta sozinha para Ajustes e avisa qual
        chosen = function(r)
            local m = r.mode_key and plugin.MODE_BY_KEY[r.mode_key]
            if not m then return nil end
            return function()
                if not more then back()
                elseif screen and plugin.standby_screen == screen then
                    screen.page = "today"
                    pcall(screen.render, screen)
                    UIManager:setDirty(screen, "full")
                end
                Popup.brief(
                    string.format(
                        T(scr == "lock" and "Modelo da tela de descanso: %s" or "Modelo do painel: %s"),
                        plugin.modeFullName(m, T)
                    )
                )
            end
        end,
        back = { text = T(fixed and "‹ Voltar" or more and "‹ Mais" or "‹ Ajustes"), close = true, callback = back },
    })
end
end
