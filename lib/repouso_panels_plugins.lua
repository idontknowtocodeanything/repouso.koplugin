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
local FrameContainer = P.FrameContainer

--- 7.28: os botões cabem numa linha, com o nome inteiro na letra normal deles?
local function fitsRow(list)
    local TextWidget = require("ui/widget/textwidget")
    local face = require("ui/font"):getFace((P.DashboardView.resolveFonts()), 20) -- a de Popup.tall
    local room = math.floor(Popup.outerWidth() / #list) - 2 * (Size.padding.button or 0) - 2 * (Size.line.medium or 1)
    for _, b in ipairs(list) do
        local tw = TextWidget:new{ text = b.text, face = face, bold = true }
        local need = tw:getSize().w
        if tw.free then tw:free() end
        if need > room then return false end
    end
    return true
end

--- 7.28: as páginas e os botões da janela do livro. No livro em leitura, também
--- X-Ray e Estudar, dos plugins instalados: ao lado dos outros ou, sem lugar,
--- numa segunda linha. O texto que não cabe com ela vai para outra página.
function Panels.bookLayout(plugin, file, is_current, body, buttons, w)
    local Plugins = require("repouso_plugins")
    local extra = {}
    if is_current and Plugins.xrayInstalled() then
        extra[1] = { text = T("X-Ray"), close = true, callback = function() Plugins.openXray(plugin, file) end }
    end
    -- com o modo Estudo desligado para este livro, o Page Scrubber não abriria nada
    if is_current and Plugins.installed("page_scrubber") and Plugins.studyActive(file) then
        extra[#extra + 1] = { text = T("Estudar"), close = true,
            callback = function() Plugins.openStudy(plugin, file) end }
    end
    if is_current and Plugins.installed("ink-away") then -- 7.29
        extra[#extra + 1] = { text = T("Anotações"), close = true,
            callback = function() Plugins.openAnnotations(plugin, file) end }
    end
    local rows = 1
    if #extra > 0 then
        local all = {}
        for _, l in ipairs({ buttons, extra }) do for _, b in ipairs(l) do all[#all + 1] = b end end
        if fitsRow(all) then buttons = all else buttons, rows = { buttons, extra }, 2 end
    end
    local max_h = Popup.contentHeight(nil, rows)
    if body:getSize().h <= max_h then return { body }, buttons end
    local items = {}
    for i, it in ipairs(body) do
        local before = body[i - 1]
        -- depois do respiro grande vem o título de uma parte: não fica sozinho no pé
        local head = before and getmetatable(before) == VerticalSpan and before.width == Size.span.vertical_large * 2
        items[i] = head and { widget = it, keep_with_next = true } or it
    end
    return Popup.paginate(items, max_h, w), buttons
end

--- 6.6: o que cada estado quer dizer, em uma frase.
Panels.STUDY_HINTS = {
    off = "O modo Estudo está desligado. Ligue em Page Scrubber › Configurações › Estudo (em todos os livros ou numa "
        .. "pasta).",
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
--- 7.3: `vault_path`: o caminho do ajuste do cofre (tabela de caminhos)
function Panels.pluginItems(w, c, data, vault_set, on_task, vault_path, on_daily)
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
            items[#items + 1] = cappedBox(
                si.due == 1 and T("1 grifo para revisar hoje")
                    or string.format(T("%d grifos para revisar hoje"), si.due),
                tf,
                w,
                c.text,
                c.bg,
                2
            )
            items[#items + 1] =
                text(string.format(T("%s · %d no total"), tostring(si.title or ""), si.total), mf, c.muted, w)
        else
            hint(Panels.STUDY_HINTS[si.state] or Panels.STUDY_HINTS.no_book)
        end
    end
    -- Obsidian
    -- 7.0.3: quem usa o TaskNotes e não tem nota do dia não vê o aviso da nota do dia
    if (vault_set and not data.tasknotes) or data.daily then
        local dn = data.daily
        section(dn and dn.is_local and "NOTA DO DIA" or "NOTA DO DIA · OBSIDIAN")
        -- 7.24: a data como se lê, e o toque abre a nota
        local name = dn and require("repouso_vaultnotes").shown(dn.name) or ""
        if dn and #dn.open > 0 then
            for i, t in ipairs(dn.open) do
                if i > require("repouso_plugins").TASKS_MAX then break end
                local box = cappedBox("□  " .. t, tf, w, c.text, c.bg, 2)
                items[#items + 1] = on_daily and Popup.row(box, c.bg, on_daily) or box
            end
            local done = dn.done or 0
            items[#items + 1] = text(name .. (done > 0 and " · " .. (done == 1 and T("1 feita")
                or string.format(T("%d feitas"), done)) or ""), mf, c.muted, w)
        elseif dn then
            local t = text(string.format(T("Nenhuma tarefa aberta em %s."), name), mf, c.muted, w)
            items[#items + 1] = on_daily and Popup.row(t, c.bg, on_daily) or t
        else
            hint("Ainda não há nota de hoje no cofre.")
        end
    end
    -- 7.0.3: TaskNotes (para hoje e atrasadas; o toque abre a tarefa)
    local tn = data.tasknotes
    if tn then
        section("PARA HOJE · TASKNOTES")
        if #tn.today == 0 then
            hint(tn.open > 0 and "Nada para hoje nem atrasado." or "Nenhuma tarefa aberta no TaskNotes.")
        end
        local Plugins = require("repouso_plugins")
        for i, t in ipairs(tn.today) do
            if i > Plugins.TASKS_MAX then
                items[#items + 1] =
                    text(string.format(T("+ %d tarefa(s)"), #tn.today - Plugins.TASKS_MAX), mf, c.muted, w)
                break
            end
            local meta = {}
            if t.late then meta[#meta + 1] = T("atrasada") .. " · " .. (t.due or t.when) end
            if t.priority == "high" or t.priority == "highest" then meta[#meta + 1] = T("prioridade alta") end
            if t.recurring then meta[#meta + 1] = T("recorrente") end
            if t.projects[1] then meta[#meta + 1] = t.projects[1] end
            local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg,
                P.VerticalGroup:new{ align = "left",
                    cappedBox("□  " .. t.title, tf, w, c.text, c.bg, 2),
                    #meta > 0 and text(table.concat(meta, " · "), mf, c.muted, w) or VerticalSpan:new{ width = 0 },
                    VerticalSpan:new{ width = Size.span.vertical_default } } }
            if on_task then box.tap_callback = function() on_task(t) end end
            items[#items + 1] = box
        end
        if tn.undated > 0 then
            items[#items + 1] = text(
                tn.undated == 1 and T("+ 1 sem data") or string.format(T("+ %d sem data"), tn.undated),
                mf,
                c.muted,
                w
            )
        end
    end
    -- salvas
    if data.saved then
        section("PARA LER DEPOIS")
        items[#items + 1] = text(
            data.saved == 1 and T("1 notícia salva") or string.format(T("%d notícias salvas"), data.saved),
            tf,
            c.text,
            w
        )
    end
    if first then
        -- 7.3: o caminho vem da tabela de caminhos (repouso_menu.lua)
        hint(
            string.format(
                T(
                    "Nada por aqui ainda. Com o X-Ray ou o Page Scrubber instalados, ou com o cofre do Obsidian "
                        .. "escolhido em %s, esta janela mostra o que eles têm para você."
                ),
                vault_path or "Repouso"
            )
        )
    end
    return items
end

--- 7.0.3: uma tarefa do TaskNotes: as datas, a prioridade e o projeto
--- (7.0.6: e o texto da nota, com o Markdown desenhado).
function Panels.taskNoteItems(plugin, t, w, c)
    local mf, tf = regular(0.024), regular(0.027)
    local items = {}
    local function row(label, value)
        if value and value ~= "" then items[#items + 1] = text(T(label) .. ": " .. value, mf, c.text, w) end
    end
    row("Status", t.status)
    row("Prazo", t.due)
    row("Marcada para", t.scheduled)
    row("Prioridade", t.priority)
    row("Projeto", table.concat(t.projects or {}, ", "))
    if t.recurring then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        items[#items + 1] = cappedBox(
            T("Tarefa recorrente: marque como feita no Obsidian (o TaskNotes calcula a próxima vez)."),
            tf,
            w,
            c.muted,
            c.bg,
            4
        )
    end
    local vault = plugin:getSetting("obsidian_vault")
    -- 7.0.6: o texto da tarefa (o corpo da nota), com o Markdown desenhado
    local okb, body = pcall(function()
        local VN = require("repouso_vaultnotes")
        return VN.body(VN.read(vault, t.rel) or "")
    end)
    if okb and type(body) == "string" and body:match("%S") then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        for _, it in ipairs(Panels.markdownItems(w, c, body, { empty = false })) do items[#items + 1] = it end
    end
    return items, vault
end

--- Conclui a tarefa na nota dela. true: gravou. 7.22: dá para desfazer.
function Panels.taskNoteDone(plugin, vault, t, undone)
    local ok, undo = require("repouso_tasknotes").complete(vault, t.rel)
    if not ok then
        Popup.brief(T("Não deu para marcar: ") .. tostring(undo), 6)
        return false
    end
    local function changed()
        require("repouso_plugins").invalidate()
        if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
        Panels.tasksChanged(plugin)
    end
    changed()
    if not undo then Popup.brief(T("Feita"))
    else
        require("repouso_undo").show(plugin, T("Feita") .. ": " .. tostring(t.title or ""), function()
            local oku, eu = undo()
            if not oku then return Popup.brief(T("Não deu para desfazer: ") .. tostring(eu), 6) end
            if undone then undone() end
            changed()
        end)
    end
    return true
end

--- Feita (não recorrente) grava na nota e a sincronização leva ao servidor.
--- `back`: nil volta à janela Dos seus plugins; false, ao painel.
function Panels.showTaskNote(plugin, t, back)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local items, vault = Panels.taskNoteItems(plugin, t, w, c)
    if back == nil then back = function() Panels.showPlugins(plugin) end end
    local buttons = {}
    if back then buttons[#buttons + 1] = { text = T("‹ Voltar"), close = true, callback = back } end
    buttons[#buttons + 1] =
        { text = T("Ver a nota"), close = true, callback = function() Panels.showNote(plugin, t.rel) end }
    if not t.recurring then
        buttons[#buttons + 1] = { text = T("Feita"), close = true, callback = function()
            if Panels.taskNoteDone(plugin, vault, t) and back then back() end
        end }
    end
    -- 7.3: sem "Fechar" (há o ×)
    local popup = Popup:new{
        title = t.title,
        subtitle = t.late and T("atrasada") or "TaskNotes",
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = buttons,
    }
    UIManager:show(popup)
    return popup
end

--- 7.0.3: "+ Nova tarefa" na página Tarefas pelo TaskNotes: o título no
--- teclado vira uma nota de tarefa na pasta do TaskNotes (sobe na sincronização).
function Panels.newTaskNote(plugin)
    local vault = plugin:getSetting("obsidian_vault")
    if type(vault) ~= "string" or vault == "" then return end
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local function close()
        UIManager:close(dialog)
        pcall(Popup.markClosed, "caixa de texto")
    end
    dialog = InputDialog:new{
        title = T("Nova tarefa (TaskNotes)"),
        input = "",
        buttons = Popup.tall{{
            { text = T("Cancelar"), id = "close", callback = close },
            { text = T("Criar"), is_enter_default = true, callback = function()
                local title = dialog:getInputText() or ""
                if not title:match("%S") then close(); return end
                local rel, err = require("repouso_tasknotes").create(vault, title)
                if not rel then -- 7.24: a caixa fica aberta: o que foi digitado não se perde
                    local okm, InfoMessage = pcall(require, "ui/widget/infomessage")
                    if okm then
                        UIManager:show(InfoMessage:new{
                            text = T("Não deu para criar a tarefa: ") .. tostring(err),
                            timeout = 6,
                        })
                    end
                    return
                end
                close()
                pcall(function() Popup.brief(T("Tarefa criada")) end)
                require("repouso_plugins").invalidate()
                if plugin.vaultChanged then pcall(plugin.vaultChanged, plugin) end
                pcall(plugin.refreshPanel, plugin)
            end },
        }},
    }
    UIManager:show(dialog)
    pcall(dialog.onShowKeyboard, dialog)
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
    local rel = Plugins.dailyRel(plugin, data.daily)
    local on_daily = rel and function()
        UIManager:close(popup)
        Panels.showNote(plugin, rel, { back = function() Panels.showPlugins(plugin) end })
    end or nil
    popup = Popup:new{
        title = T("Dos seus plugins"),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.pluginItems(w, c, data, plugin:getSetting("obsidian_vault") ~= nil, function(t)
            UIManager:close(popup)
            Panels.showTaskNote(plugin, t)
        end, plugin.menuPath and plugin.menuPath("vault"), on_daily), Popup.fixedBodyHeight(), w, true),
        buttons = {
            {
                text = T("X-Ray"),
                close = true,
                enabled = xfile ~= nil,
                callback = function() Plugins.openXray(plugin, xfile) end,
            },
            {
                text = T("Estudar"),
                close = true,
                enabled = sfile ~= nil and data.study_info.state ~= "off",
                callback = function() Plugins.openStudy(plugin, sfile) end,
            },
            {
                text = T("Salvas"),
                close = true,
                enabled = data.saved ~= nil,
                callback = function() Panels.showSaved(plugin) end,
            },
        },
    }
    UIManager:show(popup)
    return popup
end

end
