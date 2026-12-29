--[[--
Mindwtr queue (5.2): "Feita", "Amanhã" and "+ Nova" without Wi-Fi stay here and
go to Mindwtr when Wi-Fi connects (or at the next tasks
update), in the order they were made.

Sending uses the same safe saving as always (ETag, only the right task),
with all the queued changes at once (5.3.1).
"Amanhã" counts from the day you tapped, not the day of sending; if the
sending is so late that this tomorrow already passed, the task is for today.
A new task carries an id already in the queue: if sending fails midway and is
repeated, it does not appear twice.
]]
local Mindwtr = require("repouso_mindwtr")

local Queue = {}
Queue.MAX = 50
Queue.HOLD = 22 -- 7.22: seconds during which "Feita" and "Amanhã" can still be undone

-- reasons that do not improve by retrying: the change leaves the queue
local FINAL = {
    "não encontrada",
    "já feita",
    "repetida",
    "apagada no Mindwtr",
    "sem título",
    "já adicionada",
    "item não encontrado",
    "nada a mudar",
}

local function isFinal(err)
    for _, r in ipairs(FINAL) do
        if err == r or err == Mindwtr.reasonText(r) then return true end
    end
    return false
end

function Queue.list(plugin)
    local q = plugin and plugin:getSetting("mindwtr_queue")
    return type(q) == "table" and q or {}
end

local function save(plugin, list)
    plugin:setSetting("mindwtr_queue", #list > 0 and list or nil)
end

--- 7.22: can it still be undone (does not go to the server)? With the Kindle
--- clock set back after the tap, it does not wait forever.
local function held(it)
    local left = (tonumber(it.hold) or 0) - os.time()
    return left > 0 and left <= Queue.HOLD
end

--- What can already go to the server.
function Queue.ready(plugin)
    local out = {}
    for _, it in ipairs(Queue.list(plugin)) do if not held(it) then out[#out + 1] = it end end
    return out
end

--- Removes these changes from the queue (those very ones, not other equal ones).
function Queue.drop(plugin, items)
    local gone, rest = {}, {}
    for _, it in ipairs(items or {}) do gone[it] = true end
    for _, it in ipairs(Queue.list(plugin)) do if not gone[it] then rest[#rest + 1] = it end end
    save(plugin, rest)
end

--- 7.22: undoes a change that has not gone yet. false: it already went.
function Queue.cancel(plugin, item)
    for _, it in ipairs(Queue.list(plugin)) do
        if it == item then Queue.drop(plugin, { item }); return true end
    end
    return false
end

local function sameDay(a, b) return os.date("%Y%m%d", tonumber(a) or 0) == os.date("%Y%m%d", b) end

--- Queues. `op`: "complete" | "postpone" | "add". Returns true and the
--- change, or nil and the reason (queue full, repeated). In "add", `id` is that of the
--- new task (the same as in direct sending), or nil. `opts`: { order = number of the
--- task in the stored list, undo = true (waits Queue.HOLD seconds) }.
function Queue.push(plugin, op, id, title, now, opts)
    local list = Queue.list(plugin)
    if #list >= Queue.MAX then return nil, "fila cheia" end
    if op ~= "add" then
        if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
        -- 7.32: an "Amanhã" from another day, still without Wi-Fi, does not stop today's:
        -- the task is back on the list, and that one only brings it to today
        for _, it in ipairs(list) do
            if it.op == op and it.id == id and (op ~= "postpone" or sameDay(it.at, now)) then
                return nil, "já está na fila"
            end
        end
    end
    local item = { op = op, id = id, title = title, at = now or os.time() }
    if op == "add" then item.id = id or Mindwtr.newId() end
    if opts then item.order, item.hold = opts.order, opts.undo and os.time() + Queue.HOLD or nil end
    local out = {}
    for i, it in ipairs(list) do out[i] = it end
    out[#out + 1] = item
    save(plugin, out)
    return true, item
end

--- 7.5.3: a list (checklist) item checked or unchecked. Only the last
--- tap of each item stays (checking and unchecking again does not become two).
function Queue.pushCheck(plugin, id, task_title, item, nth, done, now)
    if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
    local out = {}
    for _, it in ipairs(Queue.list(plugin)) do
        if not (it.op == "check" and it.id == id and it.item == item and it.nth == nth) then out[#out + 1] = it end
    end
    if #out >= Queue.MAX then return nil, "fila cheia" end
    out[#out + 1] = { op = "check", id = id, title = task_title, item = item, nth = nth, done = done and true or false,
        at = now or os.time() }
    save(plugin, out)
    return true
end

--- The list items of task `id` waiting to be sent: { ["nome\0n"] = feito }.
function Queue.checks(plugin, id)
    local out = {}
    for _, it in ipairs(Queue.list(plugin)) do
        if it.op == "check" and it.id == id then out[tostring(it.item) .. "\0" .. tostring(it.nth)] = it.done end
    end
    return out
end

--- Does task `id` have a change waiting for Wi-Fi? Returns "complete"/"postpone".
--- 7.32: postponed on another day, it is back on the list and takes the buttons again.
function Queue.pending(plugin, id)
    if not id then return nil end
    for _, it in ipairs(Queue.list(plugin)) do
        if it.id == id and (it.op == "complete" or it.op == "postpone" and sameDay(it.at)) then return it.op end
    end
end

--- 7.9: an edit (name, due date...) waiting for Wi-Fi. Successive edits of the
--- same task become one (the fields of the last on top).
function Queue.pushEdit(plugin, id, title, fields, now)
    if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
    local merged, out = {}, {}
    -- 7.9.2: an "Amanhã" tapped after the old edit stays between the two
    -- (merging would bring the old due date back)
    local list, from = Queue.list(plugin), 0
    for i, it in ipairs(list) do if it.op == "postpone" and it.id == id then from = i end end
    for i, it in ipairs(list) do
        if i > from and it.op == "edit" and it.id == id then
            for k, v in pairs(it.fields or {}) do merged[k] = v end
        else out[#out + 1] = it end
    end
    local base = {} -- the values from before the first edit (7.28: of each field)
    for k, v in pairs(merged) do if k:match("^base_") then base[k] = v end end
    for k, v in pairs(fields or {}) do merged[k] = v end
    for k, v in pairs(base) do merged[k] = v end
    -- 7.29: what this Kindle already sent, or may have (the reply was lost): not a change from the phone
    for _, k in ipairs({ "title", "due", "start", "description" }) do
        if merged[k] ~= nil then
            local ours, known = {}, false
            for _, v in ipairs(type(merged["ours_" .. k]) == "table" and merged["ours_" .. k] or {}) do
                ours[#ours + 1], known = v, known or v == merged[k]
            end
            if not known then ours[#ours + 1] = merged[k] end
            merged["ours_" .. k] = ours
        end
    end
    if #out >= Queue.MAX then return nil, "fila cheia" end
    out[#out + 1] = { op = "edit", id = id, title = merged.title or title, fields = merged, at = now or os.time() }
    save(plugin, out)
    return true
end

--- The edited fields of task `id` waiting for Wi-Fi (or nil).
function Queue.edits(plugin, id)
    local out
    for _, it in ipairs(Queue.list(plugin)) do
        if it.op == "edit" and it.id == id then
            out = out or {}
            for k, v in pairs(it.fields or {}) do out[k] = v end
        end
    end
    return out
end

--- 7.9.2: the edit of task `id` was already saved (with the queue fields): leaves.
--- 7.24: the new task too (`op` = "add").
function Queue.dropEdit(plugin, id, op)
    local rest = {}
    for _, it in ipairs(Queue.list(plugin)) do
        if not (it.op == (op or "edit") and it.id == id) then rest[#rest + 1] = it end
    end
    save(plugin, rest)
end

--- Does the reason not improve by retrying?
function Queue.isFinal(err) return isFinal(err) end

--- 7.28: what you wrote that did not get into Mindwtr goes to a local note.
--- Returns its name, or nil if it could not be saved.
function Queue.keepText(plugin, title, fields, why)
    local T = require("repouso_i18n").T
    local VN = require("repouso_vaultnotes")
    local name = T("Edições do Mindwtr")
    local out = { "**" .. tostring(title or "") .. "** (" .. why .. ")" }
    for _, k in ipairs({ { "title", "Nome" }, { "due", "Prazo" }, { "start", "Começa" }, { "description", "Descrição" } }) do
        local v = fields[k[1]]
        if type(v) == "string" then
            if v == "" then v = T("vazio") elseif k[1] == "due" or k[1] == "start" then
                v = v:gsub("^(%d+)%-(%d+)%-(%d+)$", "%3/%2/%1")
            end
            out[#out + 1] = T(k[2]) .. ": " .. v
        end
    end
    local text = table.concat(out, "\n")
    local ok, saved = pcall(function()
        local dir, rel = VN.localDir(plugin), name .. ".md"
        -- a repeated send does not write it again
        if (VN.readEnd(dir, rel) or ""):find(text, 1, true) then return true end
        return VN.append(dir, rel, text)
    end)
    return ok and saved and name or nil
end

--- The text of an edit that left the queue (dates only: no note needed).
local function written(f)
    f = type(f) == "table" and f or {}
    local title = type(f.title) == "string" and f.title ~= f.base_title and f.title or nil
    local desc = type(f.description) == "string" and f.description ~= "" and f.description or nil
    return (title or desc) and { title = title, description = desc, due = f.due, start = f.start } or nil
end

function Queue.noticeText(name)
    return string.format(require("repouso_i18n").T("A tarefa mudou no Mindwtr. O que você escreveu está na nota local \"%s\"."), name)
end

--- Says where the text ended up, and records it for the Tasks window. `note`: the
--- name (nil: nothing to say). In the separate process, only records (with the time: the
--- same note again also returns to KOReader, which notifies).
function Queue.notice(note)
    local D = package.loaded["repouso_main"]
    if type(D) ~= "table" or type(D.diag) ~= "table" then return end
    D.diag.mindwtr_queue_note = note and os.time() .. "\t" .. note or nil
    if note and not D._child then pcall(function() require("repouso_popup").brief(Queue.noticeText(note), 5) end) end
end

--- Pair (edit, check) for change `it`, or nil if the item is unknown.
local function opFor(it)
    if it.op == "complete" and type(it.id) == "string" and it.id ~= "" then
        return { Mindwtr.completeOp(it.id, it.at) }
    end
    if it.op == "postpone" and type(it.id) == "string" and it.id ~= "" then
        -- sent days later: the tap's "tomorrow" already passed; becomes today at most
        local when = math.max(tonumber(it.at) or 0, os.time() - 86400)
        return { Mindwtr.postponeOp(it.id, when) }
    end
    if it.op == "check" and type(it.id) == "string" and it.id ~= "" and type(it.item) == "string" then
        return { Mindwtr.checkOp(it.id, it.item, it.nth, it.done, it.at) }
    end
    if it.op == "edit" and type(it.id) == "string" and it.id ~= "" and type(it.fields) == "table" then
        return { Mindwtr.editOp(it.id, it.fields, it.at) }
    end
    if it.op == "add" and type(it.title) == "string" and it.title ~= "" then
        return { Mindwtr.addOp(it.title, it.at, it.id) }
    end
end

--- Sends the changes of `list`. 5.3.1: all in one save (one download and one upload of
--- data.json, instead of a pair per change: on the Kindle each pair took
--- several seconds with the screen frozen). A change that no longer works
--- (task deleted, already done) leaves the queue; on a network or
--- server error the whole queue waits for later. Does not touch the queue: returns
--- sent, discarded, error (or nil), the positions that leave it and (7.28) the
--- name of the note holding what you wrote that did not get into Mindwtr.
function Queue.send(plugin, list, http)
    if #list == 0 then return 0, 0, nil, {} end
    local url, user, pass = plugin:mindwtrSource()
    if not url then return 0, 0, user or "Mindwtr não configurado", {} end
    local log = require("repouso_log")
    local ops, idx, dropped = {}, {}, 0
    for i, it in ipairs(list) do
        local op = opFor(it)
        if op then
            -- the same task: only the last change is checked in the final file
            op.key = it.op == "check" and table.concat({ it.id, tostring(it.item), tostring(it.nth) }, "\0") or it.id
            ops[#ops + 1] = op
            idx[#ops] = i
        else
            dropped = dropped + 1 -- unknown item or without title: leaves the queue
        end
    end
    local result = {}
    local ok, err = nil, "nada a enviar"
    if #ops > 0 then
        local okc
        okc, ok, err = pcall(Mindwtr.writeMany, plugin:icsDir(), url, user, pass, ops, isFinal, http, result)
        if not okc then ok, err = nil, tostring(ok) end
    end
    local gone, note, stuck = {}, nil, nil -- gone: positions in the list that leave
    -- 7.28: unable to keep the text, the edit stays in the queue
    local function keep(i, fields, why)
        if not fields or next(fields) == nil then return true end
        local it = list[idx[i]]
        local name = Queue.keepText(plugin, it.fields.base_title or it.title, fields, why)
        note, stuck = name or note, stuck or not name
        return name ~= nil
    end
    local T = require("repouso_i18n").T
    for _, d in ipairs(result.dropped or {}) do
        local it, lost = list[idx[d[1]]], ops[d[1]][3]
        local changed = lost and next(lost) ~= nil
        if it.op ~= "edit" or keep(d[1], changed and lost or written(it.fields),
                changed and T("mudou no Mindwtr antes do envio") or T("concluída ou apagada no Mindwtr antes do envio")) then
            gone[idx[d[1]]] = true
            -- 7.24: the new one that had already arrived (only the reply was lost) is not an error
            if it.op ~= "add" then dropped = dropped + 1 end
        end
        log.warn("Mindwtr (fila): " .. tostring(it.title or it.id) .. ": " .. tostring(d[2]))
    end
    local sent = 0
    if ok then
        for _, i in ipairs(result.applied or {}) do
            if keep(i, ops[i][3], T("mudou no Mindwtr antes do envio")) then gone[idx[i]] = true end
            sent = sent + 1
        end
        err = nil
    elseif #ops > 0 and #(result.applied or {}) == 0 and (err == "nada a enviar" or isFinal(err)) then
        err = nil -- there were only changes that no longer apply
    end
    if stuck then err = err or "não deu para guardar o texto numa nota local (cartão cheio?)" end
    for i, it in ipairs(list) do
        if not opFor(it) then gone[i] = true end
    end
    local out = {}
    for i = 1, #list do if gone[i] then out[#out + 1] = i end end
    return sent, dropped, err, out, note
end

--- The changes at positions `at` of `list`.
function Queue.pick(list, at)
    local out = {}
    for _, i in ipairs(at or {}) do out[#out + 1] = list[i] end
    return out
end

--- Sends what can go and removes it from the queue. Returns sent, discarded, error (or nil) and the note.
function Queue.flush(plugin, http)
    local list = Queue.ready(plugin)
    local sent, dropped, err, gone, note = Queue.send(plugin, list, http)
    Queue.drop(plugin, Queue.pick(list, gone))
    return sent, dropped, err, note
end

return Queue
