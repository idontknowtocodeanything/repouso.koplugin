--[[--
Mindwtr task windows: list, details, Feita/Amanhã/+ Nova, projects.
Loaded by repouso_panels.lua: require("repouso_panels_tasks")(Panels, P).
]]
return function(Panels, P)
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

--- Items of the tasks window. `sel` comes from Mindwtr.select (or nil: no data).
function Panels.taskItems(w, c, sel, now, hint, on_tap)
    local Mindwtr = require("repouso_mindwtr")
    now = now or os.time()
    local items = {}
    local title_face, meta_face = regular(0.029), regular(0.024)
    local mark_w = text("□  ", title_face, c.text):getSize().w -- 7.26: the same sign as the page
    local title_w = w - mark_w
    if not sel then
        table.insert(items, TextBoxWidget:new{ bgcolor = c.bg, face = regular(0.028), width = w, fgcolor = c.muted,
            text = hint or T("Ainda não há tarefas. Conecte o Wi-Fi e toque em Atualizar.") })
        return items
    end
    local function row(it, group)
        local meta = {}
        -- 7.5.5: upcoming, as on the Mindwtr card: project · @context ·
        -- due date · checklist 0/6 and, below, "→ Início: Amanhã · 14:00"
        local due = it.start_ts and it.due and Panels.whenLabel(it.due, it.due_has_time, now)
            or Mindwtr.dueLabel(it, now)
        if it.tasknote and it.due_text then -- 7.26: TaskNotes already brings the date written out
            due = (it.overdue and T("atrasada · ") or "") .. T(it.due_text)
        end
        if group == "today" and due == T("hoje") then due = nil end -- 7.26: the group title already says it
        if it.start_ts then
            if it.project and it.project ~= "" then table.insert(meta, it.project) end
            if it.contexts then table.insert(meta, it.contexts) end
            if due then table.insert(meta, T("prazo") .. " " .. due) end
            if (it.check_total or 0) > 0 then
                table.insert(meta, string.format(T("lista %d/%d"), it.check_done or 0, it.check_total))
            end
        else
            if due then table.insert(meta, due) end
            if it.project and it.project ~= "" then table.insert(meta, it.project) end
        end
        if it.status == "waiting" and group ~= "waiting" then table.insert(meta, T("aguardando")) end
        if it.pending then table.insert(meta, T("esperando o Wi-Fi")) end
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = title_face, width = title_w, fgcolor = c.text } }
        if #meta > 0 then
            table.insert(right, text(table.concat(meta, " · "), it.overdue and bold(0.024) or meta_face,
                it.overdue and c.text or c.muted, title_w))
        end
        if it.start_ts then
            table.insert(
                right,
                text(
                    "→ " .. T("Início") .. ": " .. Panels.whenLabel(it.start_ts, it.start_has_time, now),
                    meta_face,
                    c.muted,
                    title_w
                )
            )
        end
        local line = HorizontalGroup:new{
            align = "top",
            LeftContainer:new{
                dimen = Geom:new{ w = mark_w, h = math.floor(title_face.size * 1.35) },
                text("□", title_face, c.text),
            },
            right,
        }
        local r = Popup.row(line, c.bg, on_tap and function() on_tap(it) end)
        r.entry = it
        table.insert(items, r)
    end
    local labels = sel.labels or {} -- TaskNotes gives the groups other names
    local function section(label, list, group)
        if #list == 0 then return end
        if #items > 0 then table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large }) end
        table.insert(items, { widget = sectionLabel(label, w, c), keep_with_next = true })
        for _, it in ipairs(list) do row(it, group) end
    end
    section(T("FOCO"), sel.focus or {})
    section(T("PARA HOJE"), sel.today or {}, "today")
    -- 6.0.2: all Mindwtr lists, not just focus and next actions
    section(T("CAIXA DE ENTRADA"), sel.inbox or {})
    section(T("PRÓXIMAS AÇÕES"), sel.next or {})
    if sel.upcoming and #sel.upcoming > 0 then
        section(T("POR VIR · PRÓXIMOS 7 DIAS") .. " (" .. #sel.upcoming .. ")", sel.upcoming)
    end
    section(T(labels.later or "PRÓXIMOS PRAZOS"), sel.later or {})
    section(T(labels.waiting or "AGUARDANDO"), sel.waiting or {}, "waiting")
    section(T("ALGUM DIA"), sel.someday or {})
    if sel.list then section(sel.list_label or "TAREFAS", sel.list) end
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

--- Items of a task's details window (`it` from Mindwtr.select, `d` from loadDetails).
--- 7.5.3: `on_check(i)`: tapping a checklist item checks or unchecks it.
--- 7.21: `wrap(widget, i)`: something else handles the tap (the landscape clock).
function Panels.taskDetailItems(w, c, it, d, now, on_check, wrap)
    local Mindwtr = require("repouso_mindwtr")
    d = d or {}
    local items = {}
    local face, meta_face = regular(0.028), regular(0.025)
    table.insert(
        items,
        TextBoxWidget:new{ bgcolor = c.bg, text = it.title, face = bold(0.032), width = w, fgcolor = c.text }
    )
    table.insert(items, VerticalSpan:new{ width = Size.span.vertical_default })
    local meta = {}
    local function add(label, value) if value and value ~= "" then table.insert(meta, T(label) .. ": " .. value) end end
    if it.focused then table.insert(meta, "★ " .. T("Em foco hoje")) end
    add("Situação", STATUS_PT[it.status] and T(STATUS_PT[it.status]) or it.status)
    if it.due then
        local due = os.date(it.due_has_time and "%d/%m/%Y %H:%M" or "%d/%m/%Y", it.due)
        add("Prazo", due .. (it.overdue and " (" .. T("atrasada") .. ")" or ""))
    end
    local start, start_time = Mindwtr.parseDate(it.start)
    if start then add("Início", os.date(start_time and "%d/%m/%Y %H:%M" or "%d/%m/%Y", start)) end
    add("Projeto", it.project)
    add("Contextos", d.contexts)
    add("Etiquetas", d.tags)
    add("Local", d.location)
    add("Prioridade", d.priority and (PRIORITY_PT[d.priority] and T(PRIORITY_PT[d.priority]) or d.priority))
    add("Energia", d.energy and (ENERGY_PT[d.energy] and T(ENERGY_PT[d.energy]) or d.energy))
    add("Tempo estimado", estimatePt(d.estimate))
    add("Responsável", d.assigned)
    add("Repete", d.recurrence and (RECURRENCE_PT[d.recurrence] and T(RECURRENCE_PT[d.recurrence]) or d.recurrence))
    for _, m in ipairs(meta) do
        table.insert(
            items,
            TextBoxWidget:new{ bgcolor = c.bg, text = m, face = meta_face, width = w, fgcolor = c.muted }
        )
    end
    if d.checklist then
        table.insert(items, VerticalSpan:new{ width = Size.span.vertical_large })
        local done = 0
        for _, ch in ipairs(d.checklist) do
            if ch.done then done = done + 1 end
        end
        table.insert(items, {
            widget = sectionLabel(string.format(T("LISTA %d/%d"), done, #d.checklist), w, c),
            keep_with_next = true,
        })
        for i, ch in ipairs(d.checklist) do
            local tb = TextBoxWidget:new{ bgcolor = c.bg, face = face, width = w,
                fgcolor = ch.done and c.muted or c.text, text = (ch.done and "✓ " or "○ ") .. ch.title }
            if wrap then
                table.insert(items, wrap(tb, i))
            elseif on_check then
                local row = Popup.row(tb, c.bg, function() on_check(i) end)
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
        -- 7.0.6: the Markdown description, drawn (repouso_markdown.lua)
        for _, md in ipairs(Panels.markdownItems(w, c, d.description, { empty = false })) do
            table.insert(items, md)
        end
    end
    return items
end

--- 7.21: a task's details and what can be done with it: d, can (Mindwtr
--- accepts changes), nths (which of the same-named items each one in the
--- checklist is). What is awaiting upload appears as you left it.
function Panels.taskDetails(plugin, it, fetched)
    local d = require("repouso_mindwtr").loadDetails(plugin:icsDir(), it.order, fetched)
    local can = d and d.id and plugin.mindwtrConfigured and plugin:mindwtrConfigured() or false
    local nths = {}
    if d and d.checklist then
        local seen, waiting = {}, (d.id and require("repouso_mwqueue").checks(plugin, d.id)) or {}
        for i, ch in ipairs(d.checklist) do
            seen[ch.title] = (seen[ch.title] or 0) + 1
            nths[i] = seen[ch.title]
            local q = waiting[ch.title .. "\0" .. nths[i]]
            if q ~= nil then ch.done = q end
        end
    end
    return d, can, nths
end

--- Checks or unchecks checklist item `i`; goes to the server right after. true: changed.
function Panels.toggleCheck(plugin, it, d, nths, i)
    local ch = d.checklist[i]
    if not ch then return false end
    ch.done = not ch.done
    local ok, err = require("repouso_mwqueue").pushCheck(plugin, d.id, it.title, ch.title, nths[i], ch.done)
    if not ok then
        ch.done = not ch.done
        Popup.brief(T("Não deu para marcar: ") .. tostring(err), 4)
        return false
    end
    Panels.sendSoon(plugin)
    return true
end

--- `back`: { text, callback } of the list the task was opened from. 7.18: without
--- `back` (panel, clock, card), completing or editing returns to where you were.
function Panels.showTaskDetails(plugin, it, fetched, back)
    -- 7.24: a TaskNotes one opens its note (and that is where "Feita" writes)
    if it.tasknote then return Panels.showTaskNote(plugin, it.tasknote, back and back.callback or false) end
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    local d, can, nths = Panels.taskDetails(plugin, it, fetched)
    local popup
    local after = back and back.callback
    local onCheck
    local function pagesNow()
        return Popup.paginate(
            Panels.taskDetailItems(w, c, it, d, now, can and d.checklist and onCheck or nil),
            Popup.fixedBodyHeight(),
            w,
            true
        )
    end
    onCheck = function(i)
        if not Panels.toggleCheck(plugin, it, d, nths, i) then return end
        local page = popup.page
        popup.pages = pagesNow()
        popup.page = math.min(page, #popup.pages)
        popup:build()
        UIManager:setDirty(popup, "ui")
    end
    popup = Popup:new{
        title = T("Tarefa"),
        subtitle = "Mindwtr",
        colors = c,
        fixed = true,
        pages = pagesNow(),
        buttons = (function()
            local b = {}
            local scr = plugin.standby_screen
            if back then b[1] = { text = back.text, close = true, callback = back.callback }
            elseif not (scr and scr.page == "tasks") then -- on the Tasks tab the list is already behind
                b[1] = { text = T("Tarefas"), close = true, callback = function() Panels.showTasks(plugin) end }
            end
            local pending = d and d.id and require("repouso_mwqueue").pending(plugin, d.id)
            if pending then
                -- 5.2: there is already a change waiting for Wi-Fi
                table.insert(b, {
                    text = pending == "complete" and T("Feita: esperando o Wi-Fi")
                        or T("Amanhã: esperando o Wi-Fi"),
                    enabled = false,
                    callback = function() end,
                })
            elseif can then
                table.insert(b, { text = T("Feita ✓"), close = true, callback = function()
                    Panels.taskDone(plugin, it, d.id, after)
                end })
                table.insert(b, { text = T("Amanhã"), close = true, callback = function()
                    Panels.taskTomorrow(plugin, it, d.id, after)
                end })
            end
            -- 7.9: edit the name, due date, start and description
            if not pending and can then
                table.insert(b, {
                    text = T("Editar"),
                    close = true,
                    callback = function()
                        Panels.editTask(
                            plugin,
                            it,
                            d,
                            function() Panels.showTaskDetails(plugin, it, fetched, back) end,
                            after
                        )
                    end,
                })
            end -- 7.3: no "Fechar" (there is the ×)
            return b
        end)(),
    }
    UIManager:show(popup)
    return popup
end

--- 7.5.3: sends the queued changes, a few seconds after the last tap
--- (several taps, a single write), in the separate process. Without Wi-Fi, they stay in
--- the queue and go when it connects. 7.22: also "Feita" and "Amanhã".
Panels.CHECK_SEND_DELAY = 6
function Panels.sendSoon(plugin, delay)
    if Panels._send_task then UIManager:unschedule(Panels._send_task) end
    Panels._send_task = function()
        Panels._send_task = nil
        require("repouso_safe").background("fila do Mindwtr", Panels.sendQueue, plugin) -- 7.32: an error in a timer closes KOReader
        local Queue = require("repouso_mwqueue")
        -- what can still be undone goes later
        if not plugin._suspended and #Queue.ready(plugin) < #Queue.list(plugin) then
            Panels.sendSoon(plugin, Queue.HOLD + 1)
        end
    end
    UIManager:scheduleIn(delay or Panels.CHECK_SEND_DELAY, Panels._send_task)
end

function Panels.sendQueue(plugin, http)
    local Queue, Log = require("repouso_mwqueue"), require("repouso_log")
    local list = Queue.ready(plugin)
    -- locked, no network: goes on wake-up (Dashboard:onResume)
    if #list == 0 or plugin._suspended then return end
    if not Panels.isOnline() then
        local check
        for _, q in ipairs(list) do check = check or q.op == "check" end
        if check and not Panels._check_offline_told then
            Panels._check_offline_told = true
            Popup.brief(T("Marcado. Vai para o Mindwtr quando o Wi-Fi conectar."), 3)
        end
        return
    end
    -- a send is already running (a lost one does not hold the queue forever)
    local since = Panels._sending and os.time() - Panels._sending
    if since and since >= 0 and since < 240 then return Panels.sendSoon(plugin, 30) end
    if not plugin:mindwtrSource() then return end
    local function write()
        local sent, dropped, err, gone, note = Queue.send(plugin, list, http)
        return { sent = sent, dropped = dropped, err = err and tostring(err) or nil, gone = gone, note = note }
    end
    local function done(res)
        Panels._sending = nil
        res = type(res) == "table" and res or { err = tostring(res) }
        Log[res.err and "warn" or "info"]("Mindwtr: fila: " .. (res.err
            or string.format("%d enviada(s), %d descartada(s)", res.sent or 0, res.dropped or 0)))
        Queue.drop(plugin, Queue.pick(list, res.gone))
        pcall(function() plugin.invalidateCaches() end)
        if res.err then Popup.brief(T("Não foi para o Mindwtr agora; vai na próxima atualização."), 4) end
        if res.note then Queue.notice(res.note) end
        local moved -- a completed or postponed task: the screens show the new list
        for _, q in ipairs(list) do moved = moved or q.op ~= "check" end
        if moved and not res.err then Panels.tasksChanged(plugin) end
    end
    Panels._sending = os.time()
    local h = plugin:getSetting("bg_downloads") ~= false and require("repouso_bg").run("Mindwtr: fila", write,
        function(okb, res) done(okb and res or tostring(res)) end, 180, { asked = true })
    if h then return end
    local okc, res = pcall(write)
    done(okc and res or tostring(res))
end

function Panels.isOnline()
    local ok, NM = pcall(require, "ui/network/manager")
    return ok and NM.isConnected and select(2, pcall(NM.isConnected, NM)) == true
end

--- The panel, the desk clock and the Bookshelf cards show the change.
function Panels.tasksChanged(plugin)
    local scr, stand = plugin.standby_screen, plugin.stand_screen
    if scr and scr.render then
        pcall(scr.render, scr)
        UIManager:setDirty(scr, "ui")
    end
    if stand then pcall(stand.reload, stand) end
    -- the cards, when the last window closes
    local Cards = package.loaded["repouso_cards"]
    if type(Cards) == "table" and Cards.settle then
        Cards.touched = plugin
        UIManager:nextTick(function() pcall(Cards.settle) end)
    end
end

--- 7.18: after writing: redraws the panel and returns to the list the
--- task was opened from (`after`); without a list, stays where you were. Writing
--- may take a while: if you already opened another window or changed screen (`from`: the
--- panel when it started), the list does not appear on top.
local function wentBack(plugin, after, from)
    Panels.tasksChanged(plugin)
    if after and plugin.standby_screen == from and not Popup.anyOpen() then return after() end
end

--- Writes a change to Mindwtr (turns on Wi-Fi if needed): `write(dir,
--- url, user, pass)` returns true or nil, reason (and the note with what did not go in). Shows the result,
--- redraws the panel and calls `after` (the list it came from, if any).
function Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text, queued, after)
    local InfoMessage = require("ui/widget/infomessage")
    local from = plugin.standby_screen
    local netText = require("repouso_neterror").text
    -- 5.2: without Wi-Fi, it can be queued and sent when connected
    local okw, NM = pcall(require, "ui/network/manager")
    local online = okw and NM.isConnected and NM:isConnected()
    if queued and not online and queued.auto then
        -- 6.0.2: + Nova without Wi-Fi goes straight to the queue (one tap fewer):
        -- adding to the Inbox has nothing that can go wrong later
        local ok, err = Panels.queuePush(plugin, queued)
        require("repouso_log")[ok and "info" or "warn"](
            "Mindwtr: " .. label .. ": " .. (ok and "na fila" or tostring(err))
        )
        UIManager:show(InfoMessage:new{
            timeout = 8,
            text = ok and T("Guardada: vai para a Caixa de entrada do Mindwtr quando o Wi-Fi conectar.")
                or (fail_text .. tostring(err)),
        })
        if not ok and queued.again then return queued.again() end
        wentBack(plugin, after, from)
        return
    end
    -- 7.24: the new task enters the queue before sending and only leaves when it
    -- succeeds: what was typed is not lost (the id is the same: no duplicates)
    local kept = queued and queued.op == "add" and queued.id and Panels.queuePush(plugin, queued)
    if queued and not online and not queued.now then
        Popup.confirm({
            text = T("Sem Wi-Fi agora. Enviar ao Mindwtr quando o Wi-Fi conectar, ou ligar o Wi-Fi já?"),
            ok_text = T("Enviar depois"),
            cancel_text = T("Ligar Wi-Fi"),
            dismissable = false,
            ok_callback = require("repouso_safe").later("Mindwtr: fila", function()
                local ok, err = Panels.queuePush(plugin, queued)
                require("repouso_log")[ok and "info" or "warn"](
                    "Mindwtr: " .. label .. ": " .. (ok and "na fila" or tostring(err))
                )
                UIManager:show(InfoMessage:new{
                    timeout = 7,
                    text = ok and T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.")
                        or (fail_text .. tostring(err)),
                })
                wentBack(plugin, after, from)
            end),
            cancel_callback = require("repouso_safe").later("Mindwtr: ligar Wi-Fi", function()
                queued.now = true -- already chose: connect and write (do not ask again)
                Panels.mindwtrWrite(plugin, label, write, ok_text, fail_text, queued, after)
            end),
        })
        return
    end
    local function finish(msg, ok, err, note)
        UIManager:close(msg)
        require("repouso_log")[ok and "info" or "warn"]("Mindwtr: " .. label .. ": " .. (ok and "ok" or tostring(err)))
        -- 6.5: success in a short notice (disappears by itself); error, in the usual window
        if queued and queued.op == "edit" then
            local Queue = require("repouso_mwqueue")
            if ok then Queue.dropEdit(plugin, queued.id)
            elseif not Queue.isFinal(err) and Panels.queuePush(plugin, queued) then
                -- 7.9.2: not written now (network, server): what was typed stays in the queue
                fail_text = T("Não deu para gravar agora; a edição ficou guardada e vai quando o Wi-Fi conectar. ")
                queued.kept = true
            end
        elseif kept then
            local Queue = require("repouso_mwqueue")
            if not ok and Queue.isFinal(err) then ok = true end -- another send already took this task
            if ok then Queue.dropEdit(plugin, queued.id, "add")
            else
                fail_text = T("Guardada no Kindle: vai para o Mindwtr na próxima atualização.") .. "\n\n"
                queued.kept = true
            end
        elseif queued and not ok and err == "Kindle bloqueado" and Panels.queuePush(plugin, queued) then
            -- 7.34.2: locked midway, and the send was stopped
            fail_text = T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.") .. "\n\n"
            queued.kept = true
        end
        if ok and note then require("repouso_mwqueue").notice(note)
        elseif ok then
            Popup.brief(ok_text, 3)
        else
            local why = netText(err, { own = true, queued = queued and queued.kept })
            -- 7.34.2: (locked: no window over the lock screen; the log has it)
            if not plugin._suspended then UIManager:show(InfoMessage:new{ text = fail_text .. why, timeout = 6 }) end
            if queued and queued.again and not queued.kept then return queued.again() end
        end
        wentBack(plugin, after, from)
    end
    local run = function()
        local msg = InfoMessage:new{ text = T("Gravando no Mindwtr…") }
        UIManager:show(msg)
        UIManager:forceRePaint()
        local url, user, pass = plugin:mindwtrSource()
        local dir = plugin:icsDir()
        -- 7.3: downloading and rewriting data.json runs in the separate process (before, the
        -- screen froze while the server responded, for up to minutes)
        local h = plugin:getSetting("bg_downloads") ~= false
            and require("repouso_bg").run("Mindwtr: " .. label, function()
                local okc, ok, err, note = pcall(write, dir, url, user, pass)
                if not okc then return { err = tostring(ok) } end
                return { ok = ok and true or false, err = err and tostring(err) or nil, note = note }
            end, function(okb, res)
                if not okb or type(res) ~= "table" then return finish(msg, nil, res) end
                -- the separate process wrote files: the in-memory copies are stale
                pcall(function() plugin.invalidateCaches() end)
                finish(msg, res.ok, res.err, res.note)
            end, 180, { asked = true })
        if h then return end
        local okc, ok, err, note = pcall(write, dir, url, user, pass)
        if not okc then ok, err = nil, tostring(ok) end
        finish(msg, ok, err, note)
    end
    require("repouso_wifi").run(label, run)
end

--- Queues the change (7.9: an edit keeps the fields).
function Panels.queuePush(plugin, queued)
    local Queue = require("repouso_mwqueue")
    if queued.op == "edit" then return Queue.pushEdit(plugin, queued.id, queued.title, queued.fields) end
    return Queue.push(plugin, queued.op, queued.id, queued.title)
end

--- 7.22: "Feita" and "Amanhã" without asking: the task leaves the list at once and,
--- for a few seconds, can be undone; only then does it go to Mindwtr.
--- `after`: the list the task was opened from (returns its window);
--- `undone`: called if undone.
local function change(plugin, op, it, id, after, undone)
    local Queue = require("repouso_mwqueue")
    local ok, q = Queue.push(plugin, op, id, it.title, nil, { order = it.order, undo = true })
    if not ok then
        Popup.brief(T("Não deu para marcar: ") .. tostring(q), 4)
        return false
    end
    local function redraw() pcall(function() plugin.invalidateCaches() end) end
    redraw()
    local list = wentBack(plugin, after, plugin.standby_screen)
    local name = T(op == "complete" and "Feita" or "Adiada para amanhã") .. ": " .. tostring(it.title or "")
    if not Panels.isOnline() then name = name .. "\n" .. T("Vai quando o Wi-Fi conectar.") end
    require("repouso_undo").show(plugin, name, function()
        if not Queue.cancel(plugin, q) then return Popup.brief(T("Já foi para o Mindwtr."), 3) end
        if undone then undone() end
        redraw()
        if type(list) == "table" then UIManager:close(list) end
        wentBack(plugin, after, plugin.standby_screen)
    end)
    Panels.sendSoon(plugin, Queue.HOLD + 1)
    return true
end
function Panels.taskDone(plugin, it, id, after, undone) return change(plugin, "complete", it, id, after, undone) end
function Panels.taskTomorrow(plugin, it, id, after) return change(plugin, "postpone", it, id, after) end

--- 7.22: what the "Feita ✓" button does with task `it`, or nil if it cannot
--- be completed from here (no record, TaskNotes recurring, already queued).
function Panels.doneAction(plugin, it)
    if it.tasknote then
        local t = it.tasknote
        if t.recurring then return nil end
        return function(undone) return Panels.taskNoteDone(plugin, plugin:getSetting("obsidian_vault"), t, undone) end
    end
    local list, fetched = require("repouso_mindwtr").load(plugin:icsDir())
    -- the list was downloaded again: there may now be another task in this spot
    local same = list and list[it.order]
    if not (same and same.title == it.title) then return nil end
    local d, can = Panels.taskDetails(plugin, it, fetched)
    if not can or require("repouso_mwqueue").pending(plugin, d.id) then return nil end
    return function(undone) return Panels.taskDone(plugin, it, d.id, nil, undone) end
end

--- 6.0.2: "+ Nova" entries kept in the queue (no Wi-Fi), as Inbox
--- items (newest first).
function Panels.pendingInbox(plugin)
    local out = {}
    for _, q in ipairs(require("repouso_mwqueue").list(plugin)) do
        if type(q) == "table" and q.op == "add" and type(q.title) == "string" and q.title ~= "" then
            table.insert(out, 1, { title = q.title, status = "inbox", pending = true, project = "" })
        end
    end
    return out
end

--- 6.0.2: one-tap shortcut (gesture, SimpleUI quick action, panel):
--- opens the new task keyboard directly.
function Panels.newTask(plugin)
    -- 7.26: nothing connected yet: the window with the button that connects
    if not (plugin.mindwtrConfigured and plugin:mindwtrConfigured()) then return Panels.showTasks(plugin) end
    return Panels.newTaskDialog(plugin)
end

--- New task in the Mindwtr Inbox, via keyboard. `after`: the list
--- it came from (7.18: also reopens on cancel); without it, stays where you were.
--- `typed`: what had already been typed (7.24: the queue was full and sending failed).
function Panels.newTaskDialog(plugin, after, typed)
    local InputDialog = require("ui/widget/inputdialog")
    local Safe = require("repouso_safe")
    local dialog
    dialog = InputDialog:new{
        title = T("Nova tarefa"),
        input = typed or "",
        input_hint = T("O que precisa ser feito?"),
        description = T("Vai para a Caixa de entrada do Mindwtr."),
        buttons = Popup.tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function()
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto") -- 6.6.1: a repeated tap does not close the panel
                if after then after() end
            end },
            { text = T("Adicionar"), is_enter_default = true, callback = function()
                local title = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                pcall(Popup.markClosed, "caixa de texto")
                if title == "" then return after and after() end
                local id = require("repouso_mindwtr").newId() -- 7.24: the same for sending and queuing
                Panels.mindwtrWrite(plugin, "nova tarefa", function(dir, url, user, pass)
                    return require("repouso_mindwtr").add(dir, url, user, pass, title, nil, nil, id)
                end, T("Tarefa adicionada à Caixa de entrada."), T("Não deu para adicionar: "),
                    { op = "add", id = id, title = title, auto = true,
                        again = function() Panels.newTaskDialog(plugin, after, title) end }, after)
            end },
        }}, "Janela nova tarefa")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--- 7.5.5: "Amanhã · 14:00", "Sáb, 20 dez" (day as in the agenda, time if any).
function Panels.whenLabel(t, has_time, now)
    local day = require("repouso_view").dayLabel(t, now or os.time())
    return has_time and (day .. " · " .. os.date("%H:%M", t)) or day
end

--- 7.5.5: contexts and checklist of upcoming tasks (a single file read).
function Panels.decorateUpcoming(plugin, list, fetched)
    if not list or #list == 0 then return end
    local orders = {}
    for _, it in ipairs(list) do orders[#orders + 1] = it.order end
    local ok, sum = pcall(require("repouso_mindwtr").detailsSummary, plugin:icsDir(), orders, fetched)
    for _, it in ipairs(list) do
        local e = ok and sum[it.order]
        if e then it.contexts, it.check_done, it.check_total = e.contexts, e.done, e.total end
    end
end

--- `first` (7.26): opens at this task's page.
function Panels.showTasks(plugin, page, first)
    local Mindwtr = require("repouso_mindwtr")
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local now = os.time()
    -- 7.26: with no source at all, the sentence and buttons of the empty page
    local unset = not plugin:mindwtrConfigured() or (plugin.tasksSource and not plugin:tasksSource())
    local tasks, fetched
    if not unset then tasks, fetched = Mindwtr.load(plugin:icsDir()) end
    local sel = tasks and Mindwtr.select(tasks, now) or nil
    if sel then pcall(Mindwtr.selectMore, tasks, sel, now); Panels.decorateUpcoming(plugin, sel.upcoming, fetched) end
    -- 6.0.2: new tasks still queued (no Wi-Fi) already show in the Inbox
    local okq, queued = pcall(Panels.pendingInbox, plugin)
    if okq and queued and #queued > 0 then
        sel = sel or { focus = {}, today = {}, next = {}, inbox = {} }
        sel.inbox = sel.inbox or {}
        for i = #queued, 1, -1 do table.insert(sel.inbox, 1, queued[i]) end
    end
    local hint
    if unset then
        hint = T("Suas tarefas aparecem aqui.")
    elseif plugin.diag and plugin.diag.mindwtr_error then
        hint = T("Erro na última atualização: ")
            .. require("repouso_neterror").text(plugin.diag.mindwtr_error, { own = true })
    end
    local sub = "Mindwtr"
    local popup, buttons
    if unset then
        buttons = { { text = T("Conectar o Mindwtr ›"), close = true, callback = function() plugin:runSetup("mindwtr") end } }
        if (plugin:getSetting("obsidian_vault") or "") ~= "" then
            buttons[2] = { text = T("Usar o TaskNotes ›"), close = true, callback = function()
                plugin:runSetup("tasknotes")
                plugin:openTasks()
            end }
        end
    end
    if not buttons then
        buttons = {
            { text = T("+ Tarefa"), close = true,
                callback = function() Panels.newTaskDialog(plugin, function() Panels.showTasks(plugin) end) end },
            { text = T("Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
        }
    end
    -- 7.26: an unchanged list is not written again: the last check time applies
    local upd = Popup.updatedText(fetched and math.max(fetched, tonumber(plugin:getSetting("mindwtr_last")) or 0))
    if upd then sub = sub .. " · " .. upd end
    local waiting = #require("repouso_mwqueue").ready(plugin)
    -- 5.4: queue with a send error (not lack of Wi-Fi): say so, discreetly
    local qerr = plugin.diag and plugin.diag.mindwtr_queue_error
    if waiting > 0 and qerr then
        sub = sub .. " · " .. string.format(T("%d não enviada(s)"), waiting)
        hint = hint
            or (
                T(
                    "Não consegui enviar ao Mindwtr o que ficou na fila; tento de novo na próxima conexão. Erro: "
                ) .. require("repouso_neterror").text(qerr, { own = true, queued = true })
            )
    elseif waiting > 0 then
        sub = sub .. " · " .. string.format(T("%d esperando o Wi-Fi"), waiting)
    end
    local dropped = plugin.diag and plugin.diag.mindwtr_queue_dropped
    local note = plugin.diag and tostring(plugin.diag.mindwtr_queue_note or ""):match("\t(.+)$")
    if note and not hint then hint = require("repouso_mwqueue").noticeText(note) end
    if dropped and not hint then
        hint = string.format(T("%d ação(ões) da fila descartada(s): a tarefa mudou ou sumiu no Mindwtr."), dropped)
    end
    popup = Popup:new{
        title = T("Tarefas"),
        subtitle = not unset and sub or nil,
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, sel, now, hint, function(it)
            if it.pending then
                UIManager:show(require("ui/widget/infomessage"):new{ timeout = 7,
                    text = T("Guardado: vai para o Mindwtr quando o Wi-Fi conectar.") })
                return
            end
            local at = popup.page
            UIManager:close(popup)
            Panels.showTaskDetails(
                plugin,
                it,
                fetched,
                { text = T("‹ Tarefas"), callback = function() return Panels.showTasks(plugin, at) end }
            )
        end),
        Popup.fixedBodyHeight(),
        w,
        true
    ),
        buttons = buttons,
    }
    UIManager:show(popup)
    page = page or Popup.pageOf(popup.pages, first)
    if page and page > 1 then popup:goPage(math.min(page, #popup.pages)) end
    return popup
end

--- 7.26: the whole TaskNotes list (the page's "mais N tarefas ›"), opened at the
--- page of task `first`. Create and update stay on the page, right behind.
function Panels.showTaskNotes(plugin, page, first)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local popup
    popup = Popup:new{
        title = T("Tarefas"),
        subtitle = "TaskNotes",
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, plugin:taskSel(os.time(), true), nil, nil, function(it)
            local at = popup.page
            UIManager:close(popup)
            Panels.showTaskNote(plugin, it.tasknote, function() return Panels.showTaskNotes(plugin, at) end)
        end), Popup.fixedBodyHeight(), w, true),
    }
    UIManager:show(popup)
    page = page or Popup.pageOf(popup.pages, first)
    if page and page > 1 then popup:goPage(math.min(page, #popup.pages)) end
    return popup
end

--- Items of the projects window: name, "4 de 9 feitas" and bar; tap opens the tasks.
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
    -- total open tasks per context, summing the projects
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
            table.insert(g, text(T("Prazo") .. " " .. os.date("%d/%m", Mindwtr.parseDate(e.due)) .. " · " .. dl,
                late and bold(0.022) or regular(0.022), late and c.text or c.muted, w))
        end
        table.insert(g, VerticalSpan:new{ width = Size.span.vertical_large * 2 })
        table.insert(items, Popup.row(g, c.bg, on_tap and function() on_tap(e) end)) -- 7.31: 48 px row
    end
    return items
end

-- 7.22: completed ones not yet sent to the server already count
local function projects(plugin)
    local Mindwtr = require("repouso_mindwtr")
    local list = Mindwtr.loadProjects(plugin:icsDir())
    for _, t in ipairs(Mindwtr.load(plugin:icsDir()) or {}) do
        for _, e in ipairs(t.gone == "complete" and list or {}) do
            if e.title == t.project and tonumber(e.done) then e.done = math.min(e.total or 0, e.done + 1) end
        end
    end
    return list
end

function Panels.showProjects(plugin)
    local c = colors(plugin)
    local w = Popup.contentWidth()
    local list = projects(plugin)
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
    -- 7.18: on return from a task, the current count
    for _, x in ipairs(projects(plugin)) do
        if x.title == e.title then e = x end
    end
    local sel = {
        focus = {},
        today = {},
        next = {},
        list = Mindwtr.projectTasks(tasks, e.title, now),
        list_label = "A FAZER",
    }
    local popup
    popup = Popup:new{
        title = e.title or T("Projeto"),
        subtitle = (tonumber(e.total) or 0) > 0
                and string.format(T("%d de %d feitas"), tonumber(e.done) or 0, e.total)
            or "Mindwtr",
        colors = c,
        fixed = true,
        pages = Popup.paginate(Panels.taskItems(w, c, sel, now, nil, function(it)
            UIManager:close(popup)
            Panels.showTaskDetails(
                plugin,
                it,
                fetched,
                { text = T("‹ Projeto"), callback = function() return Panels.showProject(plugin, e) end }
            )
        end),
        Popup.fixedBodyHeight(),
        w,
        true
    ),
        buttons = {
            { text = T("‹ Projetos"), close = true, callback = function() Panels.showProjects(plugin) end },
        },
    }
    UIManager:show(popup)
    return popup
end

---------------------------------------------------------------------------
-- Reading of the week (KOReader statistics)
---------------------------------------------------------------------------

end
