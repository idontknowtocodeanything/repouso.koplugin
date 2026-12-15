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
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local bold = P.bold
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- As linhas da janela: { group, label, desc, on, enabled, toggle } (dados, sem widgets).
--- 7.0: em cima, os modos (o que cada tela mostra); depois as tarefas da
--- página Hoje (quando o modo as mostra) e dois ajustes do painel.
function Panels.panelSettingsRows(plugin)
    local rows = {}
    local current = plugin.currentMode and plugin:currentMode()
    for _, m in ipairs(plugin.MODES or {}) do
        local key = m.key
        rows[#rows + 1] = { group = "mode", label = T(m.name), desc = T(m.summary), radio = true,
            on = current == key, enabled = true,
            toggle = function() plugin:applyMode(key) end }
    end
    -- quais grupos de tarefas aparecem na página Hoje (6.6.8)
    if plugin:mindwtrConfigured() and plugin.TASK_GROUPS and plugin:shows("standby", "tasks") then
        for _, g in ipairs(plugin.TASK_GROUPS) do
            local key = g.key
            rows[#rows + 1] = { group = "tasks", label = T(g.text), on = plugin:panelTaskGroupShown(key), enabled = true,
                toggle = function() plugin:setPanelTaskGroupShown(key, not plugin:panelTaskGroupShown(key)) end }
        end
    end
    local function flag(key, label)
        rows[#rows + 1] = { group = "panel", label = T(label), on = plugin:getSetting(key) and true or false, enabled = true,
            toggle = function() plugin:setSetting(key, not plugin:getSetting(key)) end }
    end
    flag("panel_tap_close", "Fechar com um toque fora das áreas")
    flag("morning_summary", "Resumo da manhã")
    return rows
end

local GROUP_TITLES = { mode = "MODO", tasks = "TAREFAS NA PÁGINA HOJE", panel = "PAINEL" }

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
        local mark = r.radio and (r.on and "●" or "○") or (r.on and "✓" or "○")
        local vg = VerticalGroup:new{ align = "left",
            text(mark .. "  " .. r.label, r.on and bf or tf, r.enabled and c.text or c.muted, w),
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
        else
            items[#items + 1] = box
        end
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
        subtitle = T("o modo decide o que aparece"),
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
