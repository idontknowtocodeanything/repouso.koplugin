--[[--
Janela "Ajustes do painel" (6.6.7): uma janela flutuante, no estilo das
outras do Repouso, aberta pela aba Ajustes. Cada toque liga ou desliga na
hora e o painel por baixo é redesenhado em seguida. "Mais ajustes…" abre o
menu completo do Repouso.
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
local bold = P.bold
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- As linhas da janela: { label, on, enabled, toggle } (dados, sem widgets).
function Panels.panelSettingsRows(plugin)
    local rows = {}
    for _, s in ipairs(plugin.SECTIONS or {}) do
        if not s.lock_only then
            local key = s.key
            rows[#rows + 1] = {
                group = "sections",
                label = T(s.text),
                on = plugin:shows("standby", key) and true or false,
                enabled = plugin:sectionReady(key) and true or false,
                toggle = function() plugin:setSectionShown("standby", key, not plugin:shows("standby", key)) end,
            }
        end
    end
    local function flag(key, label)
        rows[#rows + 1] = { group = "panel", label = T(label), on = plugin:getSetting(key) and true or false, enabled = true,
            toggle = function() plugin:setSetting(key, not plugin:getSetting(key)) end }
    end
    local cards = plugin:getSetting("panel_stats_style") == "cards"
    rows[#rows + 1] = { group = "panel", enabled = true, choice = true,
        label = T("Sua leitura no painel") .. ": " .. (cards and T("cartões") or T("barras")),
        toggle = function() plugin:setSetting("panel_stats_style", cards and "bars" or "cards") end }
    if plugin:mindwtrConfigured() then
        local focus_on = plugin:getSetting("panel_focus") == "tasks"
        rows[#rows + 1] = { group = "panel", label = T("Painel com as tarefas em destaque"), on = focus_on, enabled = true,
            toggle = function() plugin:setSetting("panel_focus", focus_on and "normal" or "tasks") end }
    end
    flag("panel_tap_close", "Fechar com um toque fora das áreas")
    flag("morning_summary", "Resumo da manhã")
    -- 6.6.8: quais grupos de tarefas aparecem na página Hoje
    if plugin:mindwtrConfigured() and plugin.TASK_GROUPS then
        local tasks_on = plugin:shows("standby", "tasks")
        for _, g in ipairs(plugin.TASK_GROUPS) do
            local key = g.key
            rows[#rows + 1] = { group = "tasks", label = T(g.text), on = plugin:panelTaskGroupShown(key), enabled = tasks_on,
                toggle = function() plugin:setPanelTaskGroupShown(key, not plugin:panelTaskGroupShown(key)) end }
        end
    end
    return rows
end

function Panels.panelSettingsItems(w, c, rows, on_tap)
    local items = {}
    local tf, bf = regular(0.027), bold(0.027)
    local last
    for i, r in ipairs(rows) do
        if r.group ~= last then
            if last then items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
            local title = r.group == "sections" and T("O QUE APARECE NO PAINEL")
                or r.group == "tasks" and T("TAREFAS NA PÁGINA HOJE") or T("PAINEL")
            items[#items + 1] = sectionLabel(title, w, c)
            last = r.group
        end
        local mark = r.choice and "⇄" or (r.on and "✓" or "○")
        local vg = VerticalGroup:new{ align = "left",
            text(mark .. "  " .. r.label, (r.on and not r.choice) and bf or tf, r.enabled and c.text or c.muted, w),
            VerticalSpan:new{ width = Size.span.vertical_default * 2 },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, vg }
        if r.enabled then box.tap_callback = function() on_tap(i) end end
        items[#items + 1] = box
    end
    return items
end

--- Abre a janela. `screen`: o painel aberto (redesenhado a cada mudança).
function Panels.showPanelSettings(plugin, screen, page)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local rows = Panels.panelSettingsRows(plugin)
    local popup
    local function redraw()
        if screen and plugin.standby_screen == screen and screen.render then
            pcall(screen.render, screen)
            UIManager:setDirty(screen, "ui")
        end
    end
    local function tap(i)
        local r = rows[i]
        if not (r and r.toggle) then return end
        local ok, err = pcall(r.toggle)
        if not ok then plugin.diag.last_error = "ajustes do painel: " .. tostring(err) end
        pcall(function() require("repouso_bookadvisor").invalidate() end)
        plugin.diag.last_tap = "ajustes do painel: " .. tostring(r.label)
        local p = popup and popup.page
        popup._close_how = "ajuste trocado"
        UIManager:close(popup)
        redraw()
        Panels.showPanelSettings(plugin, screen, p)
    end
    popup = Popup:new{
        title = T("Ajustes do painel"),
        subtitle = T("toque para ligar ou desligar"),
        colors = c,
        fixed = true,
        page = page or 1,
        pages = Popup.paginate(Panels.panelSettingsItems(w, c, rows, tap), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Mais ajustes…"), close = true, callback = function() plugin:showFullSettings(screen) end },
            { text = T("Fechar"), close = true, callback = function() redraw() end },
        },
    }
    if popup.page > #(popup.pages or {}) then popup.page = 1 end
    UIManager:show(popup)
    return popup
end
end
