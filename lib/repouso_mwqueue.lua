--[[--
Fila do Mindwtr (5.2): "Feita", "Amanhã" e "+ Nova" sem Wi-Fi ficam aqui e
vão para o Mindwtr quando o Wi-Fi conectar (ou na próxima atualização das
tarefas), na ordem em que foram feitos.

O envio usa a mesma gravação segura de sempre (ETag, só a tarefa certa),
com todas as mudanças da fila de uma vez (5.3.1).
"Amanhã" vale a partir do dia em que você tocou, não do dia do envio; se o
envio atrasar tanto que esse amanhã já passou, a tarefa fica para hoje.
Uma tarefa nova leva um id já na fila: se o envio cair no meio e for
repetido, ela não aparece duas vezes.
]]
local Mindwtr = require("repouso_mindwtr")

local Queue = {}
Queue.MAX = 50
Queue.HOLD = 22 -- 7.22: segundos em que "Feita" e "Amanhã" ainda podem ser desfeitas

-- motivos que não melhoram tentando de novo: a mudança sai da fila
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

--- 7.22: ainda dá para desfazer (não vai para o servidor)? Com o relógio do
--- Kindle atrasado depois do toque, não espera para sempre.
local function held(it)
    local left = (tonumber(it.hold) or 0) - os.time()
    return left > 0 and left <= Queue.HOLD
end

--- O que já pode ir para o servidor.
function Queue.ready(plugin)
    local out = {}
    for _, it in ipairs(Queue.list(plugin)) do if not held(it) then out[#out + 1] = it end end
    return out
end

--- Tira da fila estas mudanças (as próprias, não outras iguais).
function Queue.drop(plugin, items)
    local gone, rest = {}, {}
    for _, it in ipairs(items or {}) do gone[it] = true end
    for _, it in ipairs(Queue.list(plugin)) do if not gone[it] then rest[#rest + 1] = it end end
    save(plugin, rest)
end

--- 7.22: desfaz uma mudança que ainda não foi. false: já foi.
function Queue.cancel(plugin, item)
    for _, it in ipairs(Queue.list(plugin)) do
        if it == item then Queue.drop(plugin, { item }); return true end
    end
    return false
end

--- Põe na fila. `op`: "complete" | "postpone" | "add". Devolve true e a
--- mudança, ou nil e o motivo (fila cheia, repetido). Em "add", `id` é o da
--- tarefa nova (o mesmo do envio direto), ou nil. `opts`: { order = nº da
--- tarefa na lista guardada, undo = true (espera Queue.HOLD segundos) }.
function Queue.push(plugin, op, id, title, now, opts)
    local list = Queue.list(plugin)
    if #list >= Queue.MAX then return nil, "fila cheia" end
    if op ~= "add" then
        if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
        for _, it in ipairs(list) do
            if it.op == op and it.id == id then return nil, "já está na fila" end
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

--- 7.5.3: um item da lista (checklist) marcado ou desmarcado. Fica só o
--- último toque de cada item (marcar e desmarcar de novo não vira duas).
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

--- Os itens da lista da tarefa `id` esperando envio: { ["nome\0n"] = feito }.
function Queue.checks(plugin, id)
    local out = {}
    for _, it in ipairs(Queue.list(plugin)) do
        if it.op == "check" and it.id == id then out[tostring(it.item) .. "\0" .. tostring(it.nth)] = it.done end
    end
    return out
end

--- A tarefa `id` tem mudança esperando o Wi-Fi? Devolve "complete"/"postpone".
function Queue.pending(plugin, id)
    if not id then return nil end
    for _, it in ipairs(Queue.list(plugin)) do
        if it.id == id and (it.op == "complete" or it.op == "postpone") then return it.op end
    end
end

--- 7.9: uma edição (nome, prazo...) esperando o Wi-Fi. Edições seguidas da
--- mesma tarefa viram uma só (os campos da última por cima).
function Queue.pushEdit(plugin, id, title, fields, now)
    if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
    local merged, out = {}, {}
    -- 7.9.2: um "Amanhã" tocado depois da edição velha fica entre as duas
    -- (juntar traria o prazo velho de volta)
    local list, from = Queue.list(plugin), 0
    for i, it in ipairs(list) do if it.op == "postpone" and it.id == id then from = i end end
    for i, it in ipairs(list) do
        if i > from and it.op == "edit" and it.id == id then
            for k, v in pairs(it.fields or {}) do merged[k] = v end
        else out[#out + 1] = it end
    end
    local base = {} -- os valores de antes da primeira edição (7.28: de cada campo)
    for k, v in pairs(merged) do if k:match("^base_") then base[k] = v end end
    for k, v in pairs(fields or {}) do merged[k] = v end
    for k, v in pairs(base) do merged[k] = v end
    -- 7.29: o que este Kindle já mandou, ou pode ter mandado (a resposta se perdeu): não é mudança do celular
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

--- Os campos editados da tarefa `id` que esperam o Wi-Fi (ou nil).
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

--- 7.9.2: a edição da tarefa `id` já foi gravada (com os campos da fila): sai.
--- 7.24: a tarefa nova também (`op` = "add").
function Queue.dropEdit(plugin, id, op)
    local rest = {}
    for _, it in ipairs(Queue.list(plugin)) do
        if not (it.op == (op or "edit") and it.id == id) then rest[#rest + 1] = it end
    end
    save(plugin, rest)
end

--- O motivo não melhora tentando de novo?
function Queue.isFinal(err) return isFinal(err) end

--- 7.28: o que você escreveu e não entrou no Mindwtr vai para uma nota local.
--- Devolve o nome dela, ou nil se não deu para gravar.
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
        -- um envio repetido não a escreve de novo
        if (VN.readEnd(dir, rel) or ""):find(text, 1, true) then return true end
        return VN.append(dir, rel, text)
    end)
    return ok and saved and name or nil
end

--- O texto de uma edição que saiu da fila (só as datas: não precisa de nota).
local function written(f)
    f = type(f) == "table" and f or {}
    local title = type(f.title) == "string" and f.title ~= f.base_title and f.title or nil
    local desc = type(f.description) == "string" and f.description ~= "" and f.description or nil
    return (title or desc) and { title = title, description = desc, due = f.due, start = f.start } or nil
end

function Queue.noticeText(name)
    return string.format(require("repouso_i18n").T("A tarefa mudou no Mindwtr. O que você escreveu está na nota local \"%s\"."), name)
end

--- Avisa onde ficou o texto, e deixa anotado para a janela Tarefas. `note`: o
--- nome (nil: nada a dizer). No processo separado, só anota (com a hora: a
--- mesma nota outra vez também volta para o KOReader, que avisa).
function Queue.notice(note)
    local D = package.loaded["repouso_main"]
    if type(D) ~= "table" or type(D.diag) ~= "table" then return end
    D.diag.mindwtr_queue_note = note and os.time() .. "\t" .. note or nil
    if note and not D._child then pcall(function() require("repouso_popup").brief(Queue.noticeText(note), 5) end) end
end

--- Par (edit, check) da mudança `it`, ou nil se o item for desconhecido.
local function opFor(it)
    if it.op == "complete" and type(it.id) == "string" and it.id ~= "" then
        return { Mindwtr.completeOp(it.id, it.at) }
    end
    if it.op == "postpone" and type(it.id) == "string" and it.id ~= "" then
        -- enviado dias depois: "amanhã" do toque já passou; fica no máximo para hoje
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

--- Envia as mudanças de `list`. 5.3.1: tudo numa gravação só (um download e um envio do
--- data.json, em vez de um par por mudança: no Kindle cada par levava
--- vários segundos com a tela parada). Uma mudança que não dá mais certo
--- (tarefa apagada, já feita) sai da fila; num erro de rede ou do
--- servidor a fila inteira fica para depois. Não mexe na fila: devolve
--- enviados, descartados, erro (ou nil), as posições que saem dela e (7.28) o
--- nome da nota onde ficou o que você escreveu e não entrou no Mindwtr.
function Queue.send(plugin, list, http)
    if #list == 0 then return 0, 0, nil, {} end
    local url, user, pass = plugin:mindwtrSource()
    if not url then return 0, 0, user or "Mindwtr não configurado", {} end
    local log = require("repouso_log")
    local ops, idx, dropped = {}, {}, 0
    for i, it in ipairs(list) do
        local op = opFor(it)
        if op then
            -- a mesma tarefa: só a última mudança é conferida no arquivo final
            op.key = it.op == "check" and table.concat({ it.id, tostring(it.item), tostring(it.nth) }, "\0") or it.id
            ops[#ops + 1] = op
            idx[#ops] = i
        else
            dropped = dropped + 1 -- item desconhecido ou sem título: sai da fila
        end
    end
    local result = {}
    local ok, err = nil, "nada a enviar"
    if #ops > 0 then
        local okc
        okc, ok, err = pcall(Mindwtr.writeMany, plugin:icsDir(), url, user, pass, ops, isFinal, http, result)
        if not okc then ok, err = nil, tostring(ok) end
    end
    local gone, note, stuck = {}, nil, nil -- gone: posições na lista que saem
    -- 7.28: sem conseguir guardar o texto, a edição continua na fila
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
            -- 7.24: a nova que já tinha chegado (a resposta é que se perdeu) não é um erro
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
        err = nil -- só havia mudanças que não valem mais
    end
    if stuck then err = err or "não deu para guardar o texto numa nota local (cartão cheio?)" end
    for i, it in ipairs(list) do
        if not opFor(it) then gone[i] = true end
    end
    local out = {}
    for i = 1, #list do if gone[i] then out[#out + 1] = i end end
    return sent, dropped, err, out, note
end

--- As mudanças nas posições `at` de `list`.
function Queue.pick(list, at)
    local out = {}
    for _, i in ipairs(at or {}) do out[#out + 1] = list[i] end
    return out
end

--- Envia o que já pode ir e tira da fila. Devolve enviados, descartados, erro (ou nil) e a nota.
function Queue.flush(plugin, http)
    local list = Queue.ready(plugin)
    local sent, dropped, err, gone, note = Queue.send(plugin, list, http)
    Queue.drop(plugin, Queue.pick(list, gone))
    return sent, dropped, err, note
end

return Queue
