--[[--
Janelas das tarefas do Mindwtr: lista, detalhes, Feita/Amanhã/+ Nova, projetos.
Carregado por repouso_panels.lua: require("repouso_panels_tasks")(Panels, P).
]]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local Popup = P.Popup
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local bar = P.bar
local bold = P.bold
local colors = P.colors
local regular = P.regular
local sectionLabel = P.sectionLabel
local text = P.text

--- Itens da janela de tarefas. `sel` vem de Mindwtr.select (ou nil: sem dados).
function Panels.taskItems(w, c, sel, now, hint, on_tap)
    local Mindwtr = require("repouso_mindwtr")
    now = now or os.time()
    local items = {}
    local title_face, meta_face, mark_face = regular(0.029), regular(0.024), bold(0.028)
    local mark_w = text("★", mark_face, c.text):getSize().w + Size.span.horizontal_default * 2
    local title_w = w - mark_w
    if not sel then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = hint or T("Ainda não há tarefas. Conecte o Wi-Fi e toque em Atualizar.") })
        return items
    end
    local function row(mark, it)
        local meta = {}
        local due = Mindwtr.dueLabel(it, now)
        if due then table.insert(meta, due) end
        if it.project and it.project ~= "" then table.insert(meta, it.project) end
        if it.status == "waiting" then table.insert(meta, "aguardando") end
        if it.starts then table.insert(meta, T("começa")) end
        if it.pending then table.insert(meta, T("esperando o Wi-Fi")) end
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = title_face, width = title_w, fgcolor = c.text } }
        if #meta > 0 then
            table.insert(right, text(table.concat(meta, " · "), it.overdue and bold(0.024) or meta_face,
                it.overdue and c.text or c.muted, title_w))
        end
        local rh = right:getSize().h + Size.span.vertical_default * 2
        local line = HorizontalGroup:new{ align = "top",
            LeftContainer:new{ dimen = Geom:new{ w = mark_w, h = math.floor(title_face.size * 1.35) }, text(mark, mark_face, c.text) },
            VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
        }
        -- FrameContainer guarda a posição ao pintar (dimen): é a área do toque
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, line }
        if on_tap then box.tap_callback = function() on_tap(it) end end
        table.insert(items, box)
    end
    local function section(label, list, mark)
        if #list == 0 then return end
        if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
        table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        for _, it in ipairs(list) do row(mark, it) end
    end
    section(T("FOCO"), sel.focus or {}, "★")
    section(T("PARA HOJE"), sel.today or {}, "•")
    -- 6.0.2: todas as listas do Mindwtr, não só foco e próximas ações
    section(T("CAIXA DE ENTRADA"), sel.inbox or {}, "+")
    section(T("PRÓXIMAS AÇÕES"), sel.next or {}, "›")
    section(T("PRÓXIMOS PRAZOS"), sel.later or {}, "›")
    section(T("AGUARDANDO"), sel.waiting or {}, "›")
    section(T("ALGUM DIA"), sel.someday or {}, "›")
    if sel.list then section(sel.list_label or "TAREFAS", sel.list, "›") end
    -- 7.5.4: por vir, um título por dia
    for _, d in ipairs(sel.days or {}) do
        section(require("repouso_view").dayLabel(d.day, now):upper(), d.list, d.day < now and "•" or "›")
    end
    if #items == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Nenhuma tarefa ativa no Mindwtr.") })
    end
    return items
end

local STATUS_PT = { inbox = "Caixa de entrada", next = "Próxima ação", waiting = "Aguardando", someday = "Algum dia" }

local PRIORITY_PT = { low = "baixa", medium = "média", high = "alta", urgent = "urgente" }

local ENERGY_PT = { low = "pouca", medium = "média", high = "muita" }

local RECURRENCE_PT = { daily = "todo dia", weekly = "toda semana", monthly = "todo mês", yearly = "todo ano" }

local function estimatePt(v)
    local m = v and v:match("^custom:(%d+)$")
    if m then
        m = tonumber(m)
        return m >= 60 and string.format("%dh%02d", math.floor(m / 60), m % 60) or (m .. " min")
    end
    return v and (v:gsub("hr", " h"):gsub("min", " min"))
end

--- Itens da janela de detalhes de uma tarefa (`it` de Mindwtr.select, `d` de loadDetails).
--- 7.5.3: `on_check(i)`: o toque num item da lista marca ou desmarca.
function Panels.taskDetailItems(w, c, it, d, now, on_check)
    local Mindwtr = require("repouso_mindwtr")
    d = d or {}
    local items = {}
    local face, meta_face = regular(0.028), regular(0.025)
    table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = bold(0.032), width = w, fgcolor = c.text })
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    local meta = {}
    local function add(label, value) if value and value ~= "" then table.insert(meta, label .. ": " .. value) end end
    if it.focused then table.insert(meta, "★ Em foco hoje") end
    add("Situação", STATUS_PT[it.status] or it.status)
    if it.due then
        local due = os.date(it.due_has_time and "%d-%m-%Y %H:%M" or "%d-%m-%Y", it.due)
        add("Prazo", due .. (it.overdue and " (atrasada)" or ""))
    end
    local start, start_time = Mindwtr.parseDate(it.start)
    if start then add("Início", os.date(start_time and "%d-%m-%Y %H:%M" or "%d-%m-%Y", start)) end
    add("Projeto", it.project)
    add("Contextos", d.contexts)
    add("Etiquetas", d.tags)
    add("Local", d.location)
    add("Prioridade", d.priority and (PRIORITY_PT[d.priority] or d.priority))
    add("Energia", d.energy and (ENERGY_PT[d.energy] or d.energy))
    add("Tempo estimado", estimatePt(d.estimate))
    add("Responsável", d.assigned)
    add("Repete", d.recurrence and (RECURRENCE_PT[d.recurrence] or d.recurrence))
    for _, m in ipairs(meta) do
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, text = m, face = meta_face, width = w, fgcolor = c.muted })
    end
    if d.checklist then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        local done = 0
        for _, ch in ipairs(d.checklist) do if ch.done then done = done + 1 end end
        table.insert(items, { widget = sectionLabel(string.format("LISTA %d/%d", done, #d.checklist), w, c), keep_with_next = true })
        for i, ch in ipairs(d.checklist) do
            local tb = TextBoxWidget:new{ bgcolor = c.bg, face = face, width = w,
                fgcolor = ch.done and c.muted or c.text, text = (ch.done and "✓ " or "○ ") .. ch.title }
            if on_check then
                -- uma linha inteira tocável, com folga em cima e embaixo
                local row = FrameContainer:new{ bordersize = 0, margin = 0, background = c.bg,
                    padding = 0, padding_top = Size.padding.small, padding_bottom = Size.padding.small, tb }
                row.tap_callback = function() on_check(i) end
                row.exact_tap = true
                table.insert(items, row)
            else
                table.insert(items, tb)
            end
        end
    end
    if d.description then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(items, { widget = sectionLabel(T("DESCRIÇÃO"), w, c), keep_with_next = true })
        -- 7.0.6: a descrição em Markdown, desenhada (repouso_markdown.lua)
        for _, md in ipairs(Panels.markdownItems(w, c, d.description, { empty = false })) do
            table.insert(items, md)
        end
    end
    if not d.checklist and not d.description then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        table.insert(items, text(T("Sem descrição nem lista."), meta_face, c.muted, w))
    end
    return items
end

function Panels.showTaskDetails(plugin, it, fetched, back)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local d = Mindwtr.loadDetails(plugin:icsDir(), it.order, fetched)
    local Queue = require("repouso_mwqueue")
    local popup
    -- 7.5.3: itens da lista com toque. O que espera envio aparece como você deixou.
    local can_check = d and d.id and d.checklist and plugin.mindwtrConfigured and plugin:mindwtrConfigured()
    local nths = {}
    if d and d.checklist then
        local seen, waiting = {}, (d.id and Queue.checks(plugin, d.id)) or {}
        for i, ch in ipairs(d.checklist) do
            seen[ch.title] = (seen[ch.title] or 0) + 1
            nths[i] = seen[ch.title]
            local q = waiting[ch.title .. "\0" .. nths[i]]
            if q ~= nil then ch.done = q end
        end
    end
    local onCheck
    local function pagesNow()
        return Popup.paginate(Panels.taskDetailItems(w, c, it, d, now, can_check and onCheck or nil), Popup.fixedBodyHeight(), w, true)
    end
    onCheck = function(i)
        local ch = d.checklist[i]
        if not ch then return end
        ch.done = not ch.done
        local ok, err = Queue.pushCheck(plugin, d.id, it.title, ch.title, nths[i], ch.done)
        if not ok then
            ch.done = not ch.done
            Popup.toast(T("Não deu para marcar: ") .. tostring(err), 4)
            return
        end
        local page = popup.page
        popup.pages = pagesNow()
        popup.page = math.min(page, #popup.pages)
        popup:build()
        UIManager:setDirty(popup, "ui")
        Panels.sendChecksSoon(plugin)
    end
    popup = Popup:new{
        title = T("Tarefa"),
        subtitle = "Mindwtr",
        colors = c,
        fixed = true,
        pages = pagesNow(),
        buttons = (function()
            local b = {
                back and { text = back.text, close = true, callback = back.callback }
                    or { text = T("‹ Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end },
            }
            local pending = d and d.id and require("repouso_mwqueue").pending(plugin, d.id)
            if pending then
                -- 5.2: já tem uma mudança esperando o Wi-Fi
                table.insert(b, { text = pending == "complete" and T("Feita: esperando o Wi-Fi") or T("Amanhã: esperando o Wi-Fi"),
                    enabled = false, callback = function() end })
            elseif d and d.id and plugin.mindwtrConfigured and plugin:mindwtrConfigured() then
                table.insert(b, { text = T("Feita ✓"), close = true, callback = function()
                    Panels.confirmTaskDone(plugin, it, d.id)
                end })
                table.insert(b, { text = T("Amanhã"), close = true, callback = function()
                    Panels.confirmTaskPostpone(plugin, it, d.id)
                end })
            end -- 7.3: sem "Fechar" (há o ×)
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

--- 7.5.3: envia os itens da lista marcados, alguns segundos depois do
--- último toque (vários toques, uma gravação só), no processo separado.
--- Sem Wi-Fi, ficam na fila e vão com a próxima atualização das tarefas.
Panels.CHECK_SEND_DELAY = 6
function Panels.sendChecksSoon(plugin)
    if Panels._check_task then UIManager:unschedule(Panels._check_task) end
    Panels._check_task = function()
        Panels._check_task = nil
        Panels.sendChecks(plugin)
    end
    UIManager:scheduleIn(Panels.CHECK_SEND_DELAY, Panels._check_task)
end

function Panels.sendChecks(plugin, http)
    local Queue, Mindwtr = require("repouso_mwqueue"), require("repouso_mindwtr")
    local Log = require("repouso_log")
    local okn, NM = pcall(require, "ui/network/manager")
    local online = okn and NM.isConnected and select(2, pcall(NM.isConnected, NM))
    local sent = {}
    for _, q in ipairs(Queue.list(plugin)) do if q.op == "check" then sent[#sent + 1] = q end end
    if #sent == 0 then return end
    if not online then
        if not Panels._check_offline_told then
            Panels._check_offline_told = true
            Popup.toast(T("Marcado. Vai para o Mindwtr quando o Wi-Fi conectar."), 3)
        end
        return
    end
    if Panels._check_running then return Panels.sendChecksSoon(plugin) end
    local url, user, pass = plugin:mindwtrSource()
    if not url then return end
    local dir = plugin:icsDir()
    local function write()
        local ops = {}
        for _, q in ipairs(sent) do ops[#ops + 1] = { Mindwtr.checkOp(q.id, q.item, q.nth, q.done, q.at) } end
        local isFinal = function(why) return why == "item não encontrado" or why == "não encontrada" or why == "apagada no Mindwtr" end
        local ok, err = Mindwtr.writeMany(dir, url, user, pass, ops, isFinal, http)
        return { ok = ok and true or false, err = err and tostring(err) or nil }
    end
    local function done(res)
        Panels._check_running = nil
        res = type(res) == "table" and res or { err = tostring(res) }
        Log[res.ok and "info" or "warn"]("Mindwtr: lista: " .. (res.ok and (#sent .. " item(ns) enviado(s)") or tostring(res.err)))
        if res.ok or res.err == Mindwtr.reasonText("item não encontrado") then Queue.dropChecks(plugin, sent) end
        pcall(function() plugin.invalidateCaches() end)
        if not res.ok then Popup.toast(T("A lista não foi para o Mindwtr agora; vai na próxima atualização."), 4) end
    end
    Panels._check_running = true
    local h = plugin:getSetting("bg_downloads") ~= false and require("repouso_bg").run("Mindwtr: lista", write,
        function(okb, res) done(okb and res or tostring(res)) end, 180)
    if h then return end
    local okc, res = pcall(write)
    done(okc and res or tostring(res))
end

--- Marca a tarefa como feita no Mindwtr (pergunta antes; liga o Wi-Fi se preciso).
--- Grava uma mudança no Mindwtr (liga o Wi-Fi se preciso): `write(dir,
--- url, user, pass)` devolve true ou nil, motivo. Mostra o resultado,
--- redesenha o painel e volta para as tarefas.
function Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text, queued)
    local InfoMessage = require("ui/widget/infomessage")
    -- 5.2: sem Wi-Fi, dá para deixar na fila e enviar quando conectar
    local okw, NM = pcall(require, "ui/network/manager")
    local online = okw and NM.isConnected and NM:isConnected()
    if queued and not online and queued.auto then
        -- 6.0.2: + Nova sem Wi-Fi vai direto para a fila (um toque a menos):
        -- acrescentar na Caixa de entrada não tem o que dar errado depois
        local ok, err = require("repouso_mwqueue").push(plugin, queued.op, queued.id, queued.title)
        require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "na fila" or tostring(err)))
        UIManager:show(InfoMessage:new{ timeout = ok and 3 or 6,
            text = ok and T("Guardada: vai para a Caixa de entrada do Mindwtr quando o Wi-Fi conectar.") or (fail_text .. tostring(err)) })
        if ok and plugin.standby_screen and plugin.standby_screen.render then
            pcall(plugin.standby_screen.render, plugin.standby_screen)
            UIManager:setDirty(plugin.standby_screen, "ui")
        end
        if not queued.quiet then Panels.showTasks(plugin) end
        return
    end
    if queued and not online then
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = T("Sem Wi-Fi agora. Enviar ao Mindwtr quando o Wi-Fi conectar, ou ligar o Wi-Fi já?"),
            ok_text = T("Enviar depois"),
            cancel_text = T("Ligar Wi-Fi"),
            dismissable = false,
            ok_callback = require("repouso_safe").later("Mindwtr: fila", function()
                local ok, err = require("repouso_mwqueue").push(plugin, queued.op, queued.id, queued.title)
                require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "na fila" or tostring(err)))
                UIManager:show(InfoMessage:new{ timeout = ok and 4 or 6,
                    text = ok and T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.") or (fail_text .. tostring(err)) })
                Panels.showTasks(plugin)
            end),
            cancel_callback = require("repouso_safe").later("Mindwtr: ligar Wi-Fi", function()
                Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text)
            end),
        })
        return
    end
    local function finish(msg, ok, err)
        UIManager:close(msg)
        require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "ok" or tostring(err)))
        -- 6.5: o sucesso num aviso curto (some sozinho); o erro, na janela de sempre
        if ok then Popup.toast(ok_text, 3) else UIManager:show(InfoMessage:new{ text = fail_text .. tostring(err), timeout = 6 }) end
        if ok and plugin.standby_screen and plugin.standby_screen.render then
            pcall(plugin.standby_screen.render, plugin.standby_screen)
            UIManager:setDirty(plugin.standby_screen, "ui")
        end
        Panels.showTasks(plugin)
    end
    local run = function()
        local msg = InfoMessage:new{ text = T("Gravando no Mindwtr…") }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local url, user, pass = plugin:mindwtrSource()
        local dir = plugin:icsDir()
        -- 7.3: baixar e regravar o data.json vai no processo separado (antes a
        -- tela ficava parada enquanto o servidor respondia, até minutos)
        local h = plugin:getSetting("bg_downloads") ~= false and require("repouso_bg").run("Mindwtr: " .. label, function()
            local okc, ok, err = pcall(write, dir, url, user, pass)
            if not okc then return { err = tostring(ok) } end
            return { ok = ok and true or false, err = err and tostring(err) or nil }
        end, function(okb, res)
            if not okb or type(res) ~= "table" then return finish(msg, nil, res) end
            -- o processo separado gravou arquivos: as cópias na memória ficam velhas
            pcall(function() plugin.invalidateCaches() end)
            finish(msg, res.ok, res.err)
        end, 180)
        if h then return end
        local okc, ok, err = pcall(write, dir, url, user, pass)
        if not okc then ok, err = nil, tostring(ok) end
        finish(msg, ok, err)
    end
    local okn, NetworkMgr = pcall(require, "ui/network/manager")
    local Safe = require("repouso_safe")
    if okn and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap(label, run))
    else Safe.call(label, run) end
end

function Panels.confirmTaskDone(plugin, it, id)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Marcar como feita no Mindwtr?") .. "\n\n" .. tostring(it.title or ""),
        ok_text = T("Feita"),
        ok_callback = require("repouso_safe").later("marcar como feita", function()
            Panels.mindwtrWrite(plugin, "marcar como feita", function(dir, url, user, pass)
                return require("repouso_mindwtr").complete(dir, url, user, pass, id)
            end, T("Feita! A tarefa sai da lista e o Mindwtr recebe na próxima sincronização."), T("Não deu para marcar: "),
                { op = "complete", id = id, title = it.title })
        end),
    })
end

function Panels.confirmTaskPostpone(plugin, it, id)
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = T("Adiar para amanhã no Mindwtr?") .. "\n\n" .. tostring(it.title or ""),
        ok_text = T("Amanhã"),
        ok_callback = require("repouso_safe").later("adiar para amanhã", function()
            Panels.mindwtrWrite(plugin, "adiar para amanhã", function(dir, url, user, pass)
                return require("repouso_mindwtr").postpone(dir, url, user, pass, id)
            end, T("Adiada para amanhã. O Mindwtr recebe na próxima sincronização."), T("Não deu para adiar: "),
                { op = "postpone", id = id, title = it.title })
        end),
    })
end

--- 6.0.2: "+ Nova" guardadas na fila (sem Wi-Fi), como itens da Caixa de
--- entrada (a mais nova primeiro).
function Panels.pendingInbox(plugin)
    local out = {}
    for _, q in ipairs(require("repouso_mwqueue").list(plugin)) do
        if type(q) == "table" and q.op == "add" and type(q.title) == "string" and q.title ~= "" then
            table.insert(out, 1, { title = q.title, status = "inbox", pending = true, project = "" })
        end
    end
    return out
end

--- 6.0.2: atalho de um toque (gesto, ação rápida do SimpleUI, painel):
--- abre direto o teclado da nova tarefa.
function Panels.newTask(plugin)
    if not (plugin.mindwtrConfigured and plugin:mindwtrConfigured()) then
        UIManager:show(require("ui/widget/infomessage"):new{ timeout = 5,
            text = string.format(T("Escolha o servidor do Mindwtr em %s para adicionar tarefas."),
                plugin.menuPath and plugin.menuPath("mindwtr") or "Repouso") }) -- 7.3: tabela de caminhos
        return
    end
    return Panels.newTaskDialog(plugin)
end

--- Nova tarefa na Caixa de entrada do Mindwtr, pelo teclado.
function Panels.newTaskDialog(plugin)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Nova tarefa"),
        input = "",
        input_hint = T("O que precisa ser feito?"),
        description = T("Vai para a Caixa de entrada do Mindwtr."),
        buttons = Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function()
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto") -- 6.6.1: o toque repetido não fecha o painel
            end },
            { text = T("Adicionar"), is_enter_default = true, callback = function()
                local title = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto")
                if title == "" then return end
                Panels.mindwtrWrite(plugin, "nova tarefa", function(dir, url, user, pass)
                    return require("repouso_mindwtr").add(dir, url, user, pass, title)
                end, T("Tarefa adicionada à Caixa de entrada."), T("Não deu para adicionar: "),
                    { op = "add", title = title, auto = true })
            end },
        }}, "Janela nova tarefa"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- 7.5.4: a linha "Próximos 7 dias · N ›" no alto da janela Tarefas.
function Panels.withUpcomingRow(plugin, w, c, tasks, now, items, close)
    if not tasks then return items end
    local _, total = require("repouso_mindwtr").upcoming(tasks, now, Panels.UPCOMING_DAYS)
    local label = T("Próximos 7 dias") .. " · " .. (total == 1 and T("1 tarefa") or string.format(T("%d tarefas"), total)) .. "  ›"
    local box = FrameContainer:new{ bordersize = Size.border.thin, color = c.line, radius = Size.radius.window,
        margin = 0, padding = Size.padding.default, background = c.bg, text(label, bold(0.026), c.text, w - 2 * Size.padding.default) }
    box.tap_callback = function() close(); Panels.showUpcoming(plugin) end
    table.insert(items, 1, VerticalSpan:new{ width = Size.span.vertical_large })
    table.insert(items, 1, box)
    return items
end

--- 7.5.4: por vir nos próximos 7 dias (hoje e os 7 seguintes), dia a dia.
Panels.UPCOMING_DAYS = 7
function Panels.showUpcoming(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local tasks, fetched = Mindwtr.load(plugin:icsDir())
    local days, total = Mindwtr.upcoming(tasks or {}, now, Panels.UPCOMING_DAYS)
    local popup
    local items
    if total == 0 then
        items = { TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = tasks and T("Nada com prazo ou início nos próximos 7 dias.") or T("Ainda não há tarefas. Conecte o Wi-Fi e toque em Atualizar.") } }
    else
        items = Panels.taskItems(w, c, { days = days }, now, nil, function(it)
            UIManager:close(popup)
            Panels.showTaskDetails(plugin, it, fetched, { text = T("‹ 7 dias"), callback = function() Panels.showUpcoming(plugin) end })
        end)
    end
    popup = Popup:new{
        title = T("Próximos 7 dias"),
        subtitle = "Mindwtr · " .. (total == 1 and T("1 tarefa") or string.format(T("%d tarefas"), total)),
        colors = c,
        fixed = true,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end },
            { text = T("Agenda"), close = true, callback = function() Panels.showAgenda(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

function Panels.showTasks(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local tasks, fetched = Mindwtr.load(plugin:icsDir())
    local sel = tasks and Mindwtr.select(tasks, now) or nil
    if sel then pcall(Mindwtr.selectMore, tasks, sel, now) end
    -- 6.0.2: tarefas novas ainda na fila (sem Wi-Fi) já aparecem na Caixa de entrada
    local okq, queued = pcall(Panels.pendingInbox, plugin)
    if okq and queued and #queued > 0 then
        sel = sel or { focus = {}, today = {}, next = {}, inbox = {} }
        sel.inbox = sel.inbox or {}
        for i = #queued, 1, -1 do table.insert(sel.inbox, 1, queued[i]) end
    end
    local hint
    if not plugin:mindwtrConfigured() then
        hint = string.format(T("Escolha o servidor do Mindwtr em %s."), plugin.menuPath and plugin.menuPath("mindwtr") or "Repouso")
    elseif plugin.diag and plugin.diag.mindwtr_error then
        hint = T("Erro na última atualização: ") .. plugin.diag.mindwtr_error
    end
    local sub = "Mindwtr"
    local popup
    local upd = Popup.updatedText(fetched)
    if upd then sub = sub .. " · " .. upd end
    local waiting = #require("repouso_mwqueue").list(plugin)
    -- 5.4: fila com erro ao enviar (não é falta de Wi-Fi): diz isso, discreto
    local qerr = plugin.diag and plugin.diag.mindwtr_queue_error
    if waiting > 0 and qerr then
        sub = sub .. " · " .. string.format(T("%d não enviada(s)"), waiting)
        hint = hint or (T("Não consegui enviar ao Mindwtr o que ficou na fila; tento de novo na próxima conexão. Erro: ") .. qerr)
    elseif waiting > 0 then
        sub = sub .. " · " .. string.format(T("%d esperando o Wi-Fi"), waiting)
    end
    local dropped = plugin.diag and plugin.diag.mindwtr_queue_dropped
    if dropped and not hint then
        hint = string.format(T("%d ação(ões) da fila descartada(s): a tarefa mudou ou sumiu no Mindwtr."), dropped)
    end
    popup = Popup:new{
        title = T("Tarefas"),
        subtitle = sub,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.withUpcomingRow(plugin, w, c, tasks, now, Panels.taskItems(w, c, sel, now, hint, function(it)
            if it.pending then
                UIManager:show(require("ui/widget/infomessage"):new{ timeout = 3,
                    text = T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.") })
                return
            end
            UIManager:close(popup)
            Panels.showTaskDetails(plugin, it, fetched)
        end), function() UIManager:close(popup) end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("+ Tarefa"), close = true, enabled = plugin:mindwtrConfigured() and true or false,
                callback = function() Panels.newTaskDialog(plugin) end },
            { text = T("Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
            { text = T("Agenda"), close = true, callback = function() Panels.showAgenda(plugin) end },
            { text = T("Atualizar"), close = true, callback = function()
                plugin:downloadInteractive("mindwtr", false, function() Panels.showTasks(plugin) end)
            end },
        },
    }
    UIManager:show(popup)
    return popup
end

--- Itens da janela de projetos: nome, "4 de 9 feitas" e barra; toque abre as tarefas.
function Panels.projectItems(w, c, list, on_tap)
    local items = {}
    if not list or #list == 0 then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = T("Nenhum projeto ativo. Os projetos aparecem depois de atualizar as tarefas com Wi-Fi.") })
        return items
    end
    local tf, mf = bold(0.028), regular(0.024)
    local Mindwtr = require("repouso_mindwtr")
    local function ctxText(contexts, max)
        local parts = {}
        for _, x in ipairs(Mindwtr.contextList(contexts)) do
            if #parts >= (max or 6) then break end
            parts[#parts + 1] = x.name .. " " .. x.n
        end
        return #parts > 0 and table.concat(parts, " · ") or nil
    end
    -- total de tarefas abertas por contexto, somando os projetos
    local all = {}
    for _, e in ipairs(list) do
        for name, n in pairs(e.contexts or {}) do all[name] = (all[name] or 0) + n end
    end
    local all_txt = ctxText(all, 8)
    if all_txt then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.024), width = w, fgcolor = c.muted,
            text = T("Contextos: ") .. all_txt })
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
    end
    for _, e in ipairs(list) do
        local count = e.total > 0 and string.format(T("%d de %d feitas"), e.done, e.total) or T("sem tarefas")
        local right = text(count, mf, c.muted)
        local title = text(e.title, tf, c.text, w - right:getSize().w - Size.span.horizontal_default * 2)
        local head = HorizontalGroup:new{ align = "center", title,
            HorizontalSpan:new{ width = math.max(0, w - title:getSize().w - right:getSize().w) }, right }
        local g = VerticalGroup:new{ align = "left", head,
            VerticalSpan:new{ width = Size.span.vertical_default },
            bar(w, e.total > 0 and e.done / e.total or 0, c) }
        local cx = ctxText(e.contexts, 5)
        if cx then
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(g, text(cx, regular(0.022), c.muted, w))
        end
        local dl, late = Mindwtr.deadlineText(e.due, os.time())
        if dl then
            table.insert(g, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(g, text("Prazo " .. os.date("%d-%m", Mindwtr.parseDate(e.due)) .. " · " .. dl,
                late and bold(0.022) or regular(0.022), late and c.text or c.muted, w))
        end
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, g }
        if on_tap then box.tap_callback = function() on_tap(e) end end
        table.insert(items, box)
    end
    return items
end

function Panels.showProjects(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = Mindwtr.loadProjects(plugin:icsDir())
    local popup
    popup = Popup:new{
        title = T("Projetos"),
        subtitle = "Mindwtr · " .. (#list == 1 and T("1 ativo") or string.format(T("%d ativos"), #list)),
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.projectItems(w, c, list, function(e)
            UIManager:close(popup)
            Panels.showProject(plugin, e)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

function Panels.showProject(plugin, e)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local tasks, fetched = Mindwtr.load(plugin:icsDir())
    local sel = { focus = {}, today = {}, next = {}, list = Mindwtr.projectTasks(tasks, e.title, now), list_label = "A FAZER" }
    local popup
    popup = Popup:new{
        title = e.title or T("Projeto"),
        subtitle = (tonumber(e.total) or 0) > 0 and string.format(T("%d de %d feitas"), tonumber(e.done) or 0, e.total) or "Mindwtr",
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, sel, now, nil, function(it)
            UIManager:close(popup)
            Panels.showTaskDetails(plugin, it, fetched)
        end), Popup.fixedBodyHeight(), w, true),
        buttons = {
            { text = T("‹ Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Leitura da semana (estatísticas do KOReader)
---------------------------------------------------------------------------

end
