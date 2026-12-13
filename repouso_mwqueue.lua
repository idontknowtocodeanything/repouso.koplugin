--[[--
Fila do Mindwtr (5.2): "Feita", "Amanhã" e "+ Nova" sem Wi-Fi ficam aqui e
vão para o Mindwtr quando o Wi-Fi conectar (ou na próxima atualização das
tarefas), na ordem em que foram feitos.

Cada envio usa a mesma gravação segura de sempre (ETag, só a tarefa certa).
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

local function send(it, dir, url, user, pass, http)
    if it.op == "complete" then return Mindwtr.complete(dir, url, user, pass, it.id, http, it.at) end
    if it.op == "postpone" then
        -- enviado dias depois: "amanhã" do toque já passou; fica no máximo para hoje
        local when = math.max(tonumber(it.at) or 0, os.time() - 86400)
        return Mindwtr.postpone(dir, url, user, pass, it.id, http, when)
    end
    if it.op == "add" then return Mindwtr.add(dir, url, user, pass, it.title, http, it.at, it.id) end
    return nil, "sem título" -- item desconhecido: sai da fila
end

--- Envia a fila em ordem. Para no primeiro erro de rede ou do servidor (o
--- resto fica para depois). Devolve enviados, descartados, erro (ou nil).
function Queue.flush(plugin, http)
    local list = Queue.list(plugin)
    if #list == 0 then return 0, 0 end
    local url, user, pass = plugin:mindwtrSource()
    if not url then return 0, 0, user or "Mindwtr não configurado" end
    local dir = plugin:icsDir()
    local sent, dropped, stop_err = 0, 0, nil
    local rest = {}
    for _, it in ipairs(list) do
        if stop_err then
            rest[#rest + 1] = it
        else
            local okc, ok, err = pcall(send, it, dir, url, user, pass, http)
            if not okc then ok, err = nil, tostring(ok) end
            if ok then
                sent = sent + 1
            elseif isFinal(err) then
                dropped = dropped + 1
                require("repouso_log").warn("Mindwtr (fila): " .. tostring(it.title or it.id) .. ": " .. tostring(err))
            else
                stop_err = err
                rest[#rest + 1] = it -- este e os seguintes ficam, na mesma ordem
            end
        end
    end
    save(plugin, rest)
    return sent, dropped, stop_err
end

return Queue
