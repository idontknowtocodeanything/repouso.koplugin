--[[--
Janela "Dos seus plugins" (6.5): personagens do X-Ray (6.6), revisão do Page
Scrubber, nota do dia do Obsidian e as notícias salvas. Só leitura; os botões levam a cada lugar.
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

--- 6.6: o que cada estado quer dizer, em uma frase.
Panels.STUDY_HINTS = {
    off = "O modo Estudo está desligado. Ligue em Page Scrubber › Configurações › Estudo (em todos os livros ou numa pasta).",
    empty = "Este livro ainda não tem grifos nem notas: eles viram cartões de revisão.",
    done = "Revisão em dia: nada para hoje neste livro.",
    no_book = "Abra um livro para ver os grifos a revisar.",
}
Panels.XRAY_HINTS = {
    open_book = "Abra o livro: os personagens do capítulo aparecem aqui, só os que já surgiram até a página atual.",
    no_data = "O X-Ray ainda não analisou este livro. Abra o X-Ray no livro e gere a análise.",
    old_plugin = "Esta versão do X-Ray não informa o que já apareceu no livro; atualize o X-Ray.",
    none_yet = "Nenhum personagem apareceu até este ponto do livro.",
}

--- Itens da janela (widgets), a partir do resumo de repouso_plugins.
function Panels.pluginItems(w, c, data, vault_set)
    local items = {}
    local tf, mf = regular(0.026), regular(0.022)
    local function gap() items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large } end
    local function hint(t) items[#items + 1] = cappedBox(T(t), mf, w, c.muted, c.bg, 3) end
    local first = true
    local function section(label)
        if not first then gap() end
        first = false
        items[#items + 1] = { widget = sectionLabel(T(label), w, c), keep_with_next = true }
    end
    -- X-Ray (6.6)
    local x = data.xray
    if x then
        section("PERSONAGENS · X-RAY")
        if x.state == "people" then
            for _, pp in ipairs(x.list) do
                local line = tostring(pp.name) .. (pp.desc and (" — " .. tostring(pp.desc)) or "")
                items[#items + 1] = cappedBox(line, tf, w, c.text, c.bg, 2)
            end
            if x.where then items[#items + 1] = text(tostring(x.where), mf, c.muted, w) end
        else
            hint(Panels.XRAY_HINTS[x.state] or Panels.XRAY_HINTS.open_book)
        end
    end
    -- Page Scrubber
    local si = data.study_info
    if si then
        section("REVISAR GRIFOS · PAGE SCRUBBER")
        if si.state == "due" then
            items[#items + 1] = cappedBox(si.due == 1 and T("1 grifo para revisar hoje") or string.format(T("%d grifos para revisar hoje"), si.due), tf, w, c.text, c.bg, 2)
            items[#items + 1] = text(string.format(T("%s · %d no total"), tostring(si.title or ""), si.total), mf, c.muted, w)
        else
            hint(Panels.STUDY_HINTS[si.state] or Panels.STUDY_HINTS.no_book)
        end
    end
    -- Obsidian
    if vault_set or data.daily then
        section("NOTA DO DIA · OBSIDIAN")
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
            hint("Ainda não há nota de hoje no cofre.")
        end
    end
    -- salvas
    if data.saved then
        section("PARA LER DEPOIS")
        items[#items + 1] = text(data.saved == 1 and T("1 notícia salva") or string.format(T("%d notícias salvas"), data.saved), tf, c.text, w)
    end
    if first then
        hint("Nada por aqui ainda. Com o X-Ray ou o Page Scrubber instalados, ou com o cofre do Obsidian escolhido em Avançado › Cofre do Obsidian, esta janela mostra o que eles têm para você.")
    end
    return items
end

function Panels.showPlugins(plugin)
    local Plugins = require("repouso_plugins")
    Plugins.invalidate() -- a janela sempre mostra o estado de agora
    -- 6.6: com o livro aberto, os personagens de agora (mesmo com a seção
    -- desligada na tela de descanso)
    if plugin.isReading and plugin:isReading() and plugin.prepareXrayPeople then
        pcall(plugin.prepareXrayPeople, plugin)
    end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local okc, book = pcall(require("repouso_bookadvisor").current, plugin.ui)
    book = okc and book or nil
    local data = Plugins.summary(plugin, book, os.time())
    local xfile = data.xray and (data.xray.file or (book and book.file))
    local sfile = data.study_info and data.study_info.file
    local popup
    popup = Popup:new{
        title = T("Dos seus plugins"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.pluginItems(w, c, data, plugin:getSetting("obsidian_vault") ~= nil), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("X-Ray"), close = true, enabled = xfile ~= nil, callback = function()
                Plugins.openXray(plugin, xfile)
            end },
            { text = T("Estudar"), close = true, enabled = sfile ~= nil and data.study_info.state ~= "off", callback = function()
                Plugins.openStudy(plugin, sfile)
            end },
            { text = T("Salvas"), close = true, enabled = data.saved ~= nil, callback = function() Panels.showSaved(plugin) end },
            { text = T("Fechar"), close = true, callback = function() end },
        },
    }
    UIManager:show(popup)
    return popup
end

end
