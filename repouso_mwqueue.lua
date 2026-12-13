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

-- motivos que não melhoram tentando de novo: a mudança sai da fila
local FINAL = { "não encontrada", "já feita", "repetida", "apagada no Mindwtr", "sem título", "já adicionada" }

function Queue.list(plugin)
    local q = plugin and plugin:getSetting("mindwtr_queue")
    return type(q) == "table" and q or {}
end

local function save(plugin, list)
    plugin:setSetting("mindwtr_queue", #list > 0 and list or nil)
end

--- Põe na fila. `op`: "complete" | "postpone" | "add". Devolve true, ou
--- nil e o motivo (fila cheia, repetido).
function Queue.push(plugin, op, id, title, now)
    local list = Queue.list(plugin)
    if #list >= Queue.MAX then return nil, "fila cheia" end
    if op ~= "add" then
        if type(id) ~= "string" or id == "" then return nil, "atualize as tarefas e tente de novo" end
        for _, it in ipairs(list) do
            if it.op == op and it.id == id then return nil, "já está na fila" end
        end
    end
    local item = { op = op, id = id, title = title, at = now or os.time() }
    if op == "add" then item.id = Mindwtr.newId() end
    local out = {}
    for i, it in ipairs(list) do out[i] = it end
    out[#out + 1] = item
    save(plugin, out)
    return true
end

--- A tarefa `id` tem mudança esperando o Wi-Fi? Devolve "complete"/"postpone".
function Queue.pending(plugin, id)
    if not id then return nil end
    for _, it in ipairs(Queue.list(plugin)) do
        if it.id == id and it.op ~= "add" then return it.op end
    end
end

local function isFinal(err)
    for _, r in ipairs(FINAL) do
        if err == r or err == Mindwtr.reasonText(r) then return true end
    end
    return false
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
    if it.op == "add" and type(it.title) == "string" and it.title ~= "" then
        return { Mindwtr.addOp(it.title, it.at, it.id) }
    end
end

--- Envia a fila. 5.3.1: tudo numa gravação só (um download e um envio do
--- data.json, em vez de um par por mudança: no Kindle cada par levava
--- vários segundos com a tela parada). Uma mudança que não dá mais certo
--- (tarefa apagada, já feita) sai da fila; num erro de rede ou do
--- servidor a fila inteira fica para depois. Devolve enviados,
--- descartados, erro (ou nil).
function Queue.flush(plugin, http)
    local list = Queue.list(plugin)
    if #list == 0 then return 0, 0 end
    local url, user, pass = plugin:mindwtrSource()
    if not url then return 0, 0, user or "Mindwtr não configurado" end
    local log = require("repouso_log")
    local ops, idx, dropped = {}, {}, 0
    for i, it in ipairs(list) do
        local op = opFor(it)
        if op then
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
    local gone = {} -- posições na lista que saem
    for _, d in ipairs(result.dropped or {}) do
        gone[idx[d[1]]] = true
        dropped = dropped + 1
        log.warn("Mindwtr (fila): " .. tostring(list[idx[d[1]]].title or list[idx[d[1]]].id) .. ": " .. tostring(d[2]))
    end
    local sent = 0
    if ok then
        for _, i in ipairs(result.applied or {}) do gone[idx[i]] = true; sent = sent + 1 end
        err = nil
    elseif #ops > 0 and #(result.applied or {}) == 0 and (err == "nada a enviar" or isFinal(err)) then
        err = nil -- só havia mudanças que não valem mais
    end
    for i, it in ipairs(list) do
        if not opFor(it) then gone[i] = true end
    end
    local rest = {}
    for i, it in ipairs(list) do
        if not gone[i] then rest[#rest + 1] = it end
    end
    save(plugin, rest)
    return sent, dropped, err
end

return Queue
