--[[--
Janela "Dos seus plugins" (6.5): revisão do Page Scrubber, nota do dia do
Obsidian e as notícias salvas. Só leitura; os botões levam a cada lugar.
Carregado por repouso_panels.lua: require("repouso_panels_plugins")(Panels, P).
]]
return function(Panels, P)
local Popup = P.Popup
local T = P.T
local UIManager = P.UIManager
local VerticalSpan = P.VerticalSpan
local Size = P.Size
local cappedBox = P.cappedBox
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- Itens da janela (widgets), a partir do resumo de repouso_plugins.
function Panels.pluginItems(w, c, data, vault_set)
    local items = {}
    local tf, mf = regular(0.026), regular(0.022)
    local function gap() items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
    -- Page Scrubber
    items[#items + 1] = { widget = sectionLabel(T("REVISAR GRIFOS · PAGE SCRUBBER"), w, c), keep_with_next = true }
    if data.study then
        local s = data.study
        items[#items + 1] = cappedBox(s.due == 1 and T("1 grifo para revisar hoje") or string.format(T("%d grifos para revisar hoje"), s.due), tf, w, c.text, c.bg, 2)
        items[#items + 1] = text(string.format(T("%s · %d no total"), tostring(s.title or ""), s.total), mf, c.muted, w)
    else
        items[#items + 1] = cappedBox(T("Nada para revisar no livro em leitura. O modo Estudo do Page Scrubber transforma os seus grifos em cartões de revisão."), mf, w, c.muted, c.bg, 3)
    end
    gap()
    -- Obsidian
    items[#items + 1] = { widget = sectionLabel(T("NOTA DO DIA · OBSIDIAN"), w, c), keep_with_next = true }
    local dn = data.daily
    if dn and #dn.open > 0 then
        for i, t in ipairs(dn.open) do
            if i > require("repouso_plugins").TASKS_MAX then break end
            items[#items + 1] = cappedBox("○  " .. t, tf, w, c.text, c.bg, 2)
        end
        items[#items + 1] = text(string.format(T("%s · %d feita(s)"), tostring(dn.name or ""), dn.done or 0), mf, c.muted, w)
    elseif dn then
        items[#items + 1] = text(string.format(T("Nenhuma tarefa aberta em %s."), tostring(dn.name or "")), mf, c.muted, w)
    else
        items[#items + 1] = cappedBox(vault_set and T("Ainda não há nota de hoje no cofre.")
            or T("Escolha a pasta do cofre (sincronizada com o Kindle) em Ver agora › Cofre do Obsidian para ver as tarefas da nota de hoje."), mf, w, c.muted, c.bg, 3)
    end
    gap()
    -- salvas
    items[#items + 1] = { widget = sectionLabel(T("PARA LER DEPOIS"), w, c), keep_with_next = true }
    items[#items + 1] = text(data.saved and (data.saved == 1 and T("1 notícia salva") or string.format(T("%d notícias salvas"), data.saved))
        or T("Nenhuma notícia salva."), tf, data.saved and c.text or c.muted, w)
    return items
end

function Panels.showPlugins(plugin)
    local Plugins = require("repouso_plugins")
    Plugins.invalidate() -- a janela sempre mostra o estado de agora
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local okc, book = pcall(require("repouso_bookadvisor").current, plugin.ui)
    local data = Plugins.summary(plugin, okc and book or nil, os.time())
    local popup
    popup = Popup:new{
        title = T("Dos seus plugins"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.pluginItems(w, c, data, plugin:getSetting("obsidian_vault") ~= nil), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("Estudar"), close = true, enabled = data.study ~= nil, callback = function()
                Plugins.openStudy(plugin, data.study.file)
            end },
            { text = T("Salvas"), close = true, enabled = data.saved ~= nil, callback = function() Panels.showSaved(plugin) end },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

end
