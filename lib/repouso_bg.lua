--[[--
5.9: tarefas em um processo separado (como o Trapper do KOReader).

Baixar um calendário, o clima ou as tarefas leva segundos e, rodando no
KOReader, prendia a tela (e um bloqueio no meio esperava o download acabar).
Aqui a tarefa roda num processo filho: o KOReader continua respondendo e só
confere de tempos em tempos se ela terminou. O filho só grava arquivos e
devolve uma tabela simples; quem chamou aplica o resultado.

Sem o recurso (KOReader antigo, sem string.buffer, fork recusado), `run`
devolve nil e quem chamou roda do jeito de antes.

7.24: com o Memory Conductor do Storefront (repouso_memory.lua), a tarefa pede
a vez antes de abrir o processo: um por vez entre os plugins, com memória
livre. O que você pediu espera no máximo ASKED_WAIT e então começa de qualquer
jeito; o automático que não teve vez fica para a próxima atualização.
]]

local Bg = {
    enabled = true,   -- desligável no menu (Atualização e ajuda › Testes e diagnóstico)
    POLL = 0.5,       -- confere a cada meio segundo
    ASKED_WAIT = 20,  -- espera pela vez: o que você pediu (depois começa assim mesmo)
    IDLE_WAIT = 120,  -- e o automático (depois fica para a próxima)
    running = {},     -- pid -> controle, para o diagnóstico e para cancelar
    waiting = {},     -- controle -> true: esperando a vez
    last = nil,       -- { name, ok, secs, err } da última tarefa
}

local function ffiutil()
    local ok, fu = pcall(require, "ffi/util")
    if ok and type(fu) == "table" and type(fu.runInSubProcess) == "function"
        and type(fu.isSubProcessDone) == "function" and type(fu.readAllFromFD) == "function"
        and type(fu.getNonBlockingReadSize) == "function" and type(fu.writeToFD) == "function"
        and type(fu.terminateSubProcess) == "function" then
        return fu
    end
    return nil
end

local function codec()
    local ok, b = pcall(require, "string.buffer")
    if ok and type(b) == "table" and type(b.encode) == "function" and type(b.decode) == "function" then return b end
    return nil
end

function Bg.available()
    return Bg.enabled and ffiutil() ~= nil and codec() ~= nil
end

--- Copia `v` deixando só o que atravessa de um processo para o outro
--- (texto, número, booleano e tabelas disso). O resto vira nil.
function Bg.plain(v, depth)
    local t = type(v)
    if t == "string" or t == "number" or t == "boolean" then return v end
    if t ~= "table" or (depth or 0) > 6 then return nil end
    local out = {}
    for k, x in pairs(v) do
        local tk = type(k)
        if tk == "string" or tk == "number" then
            local y = Bg.plain(x, (depth or 0) + 1)
            if y ~= nil then out[k] = y end
        end
    end
    return out
end

--- Recolhe o processo que terminou (sem deixar zumbi), sem esperar.
local function reap(fu, pid, fd, tries)
    local UIManager = require("ui/uimanager")
    tries = tries or 0
    local okd, done = pcall(fu.isSubProcessDone, pid)
    if (okd and done) or tries > 120 then
        if fd then pcall(fu.readAllFromFD, fd) end -- fecha o nosso lado
        return
    end
    UIManager:scheduleIn(1, function() reap(fu, pid, fd, tries + 1) end)
end

--[[--
Roda `task()` num processo filho. `task` devolve uma tabela simples.
`on_done(ok, result_or_error)` roda no KOReader quando ela termina, dá erro,
passa de `timeout` segundos acordado ou é cancelada. Devolve um controle
{ cancel = function(why) }, ou nil se não deu para usar outro processo
(quem chamou roda do jeito antigo).
`opts`: { asked = true (você pediu, agora), still = function() (depois da
espera, ainda dá para começar? false, motivo) }. on_done(false, motivo, true): não começou ou parou para dar
lugar; vai na próxima vez.
]]
function Bg.run(name, task, on_done, timeout, opts)
    if not Bg.enabled then return nil end
    local fu, buf = ffiutil(), codec()
    if not (fu and buf) then return nil end
    local okm, C = pcall(function() return require("repouso_memory").conductor() end)
    if okm and C then
        local took, h = Bg._queued(C, fu, buf, name, task, on_done, timeout, opts or {})
        if took then return h end
    end
    return Bg._start(fu, buf, { name = name, asked = opts and opts.asked }, task, on_done, timeout)
end

local WHY = {
    lease_expired = "demorou demais", suspend = "Kindle bloqueado", suspended = "Kindle bloqueado",
    low_memory = "pouca memória", preempted = "pouca memória",
}

--[[--
A mesma tarefa, com a vez pedida ao Conductor `C`. Devolve se ele ficou com a
tarefa e o controle (nil: a vez veio, mas o processo não abriu). A vez é
devolvida uma vez só, antes de `on_done`, que nunca roda dentro de uma chamada
do Conductor: ele pode estar no meio do bloqueio ou de uma limpeza de memória.
]]
function Bg._queued(C, fu, buf, name, task, on_done, timeout, opts)
    local UIManager = require("ui/uimanager")
    local h = { name = name, asked = opts.asked }
    local ended, started, release, slot, late = false, false, nil, nil, nil
    local function finish(ok, res, later)
        if ended then return end
        ended = true
        Bg.waiting[h] = nil
        if late then UIManager:unschedule(late) end
        if release then pcall(release) end -- ela terminou
        if slot then pcall(slot.cancel) end -- ou nem começou (depois de terminar, não faz nada)
        UIManager:nextTick(function() Bg._deliver(name, on_done, ok, res, later) end)
    end
    local function begin()
        if ended or started then return false end
        if opts.still then
            local oks, still, why = pcall(opts.still)
            if oks and not still then finish(false, why or "cancelada", true); return true end
        end
        started = true
        Bg.waiting[h] = nil
        if late then UIManager:unschedule(late); late = nil end
        return Bg._start(fu, buf, h, task, finish, timeout, true) ~= nil
    end
    -- parou ou nem começou por causa do Conductor; o que já tem resposta, aproveita
    local function stop(reason)
        if ended then return end
        local why = WHY[reason] or "sem vez agora"
        if started then return h.cancel(why, not h.asked) end
        -- o Conductor ficou dormindo com o Kindle acordado: do jeito de antes
        if reason == "suspended" then
            local D = package.loaded["repouso_main"]
            if not (type(D) == "table" and D._suspended) and begin() then return end
        end
        finish(false, why, true)
    end
    function h.cancel(why, later) finish(false, why or "cancelada", later or nil) end -- _start põe o dele
    -- o mesmo trabalho automático já espera a vez: basta um. (A chave de repetidos
    -- do Conductor não serve: largaria este sem avisar quem pediu)
    for other in pairs(opts.asked and {} or Bg.waiting) do
        if other.name == name and not other.asked then
            finish(false, "já está na fila", true)
            return true, h
        end
    end
    Bg.waiting[h] = true
    local sync, failed = true, false
    local ok, res = pcall(C.requestSlot, {
        plugin = "repouso", task = name, subprocess = true, lease_s = (timeout or 60) + 30,
        priority = opts.asked and "interactive_bg" or "idle_bg",
        run = function(done)
            if ended or started then return done() end
            release = done
            if begin() then return end
            if sync then failed = true; done(); return end
            finish(false, "não deu para abrir outro processo")
        end,
        cancel = stop, on_rejected = stop,
    })
    sync = false
    if not ok or failed then -- erro do Conductor (sem começar), ou o fork não abriu
        if started and not failed then return true, h end
        Bg.waiting[h] = nil
        if ended then return true, h end
        ended = true
        return failed, nil
    end
    slot = type(res) == "table" and type(res.cancel) == "function" and res or nil
    if ended then
        if slot then pcall(slot.cancel) end
    elseif not started then
        late = function()
            late = nil
            if ended or started then return end
            if not opts.asked then return finish(false, "outro plugin está ocupado", true) end
            if slot then pcall(slot.cancel); slot = nil end
            if not begin() then finish(false, "não deu para abrir outro processo") end
        end
        UIManager:scheduleIn(opts.asked and Bg.ASKED_WAIT or Bg.IDLE_WAIT, late)
    end
    return true, h
end

--- Entrega o resultado a quem pediu a tarefa.
function Bg._deliver(name, on_done, ...)
    local okc, err = pcall(on_done, ...)
    if not okc then
        pcall(function() require("repouso_log").err("depois de " .. tostring(name) .. ": " .. tostring(err)) end)
    end
end

--- Abre o processo e acompanha. `h`: o controle, com o nome. `raw`: `on_done`
--- é o fim da vez no Conductor, não quem pediu a tarefa.
function Bg._start(fu, buf, h, task, on_done, timeout, raw)
    local UIManager = require("ui/uimanager")
    local name = h.name
    local okf, pid, fd = pcall(fu.runInSubProcess, function(_, wfd)
        local srv = package.loaded["repouso_recipe_server"] -- 7.26: as conexões do celular são do KOReader
        if srv then pcall(srv.inChild) end
        local okt, res = pcall(task)
        local out = { ok = okt, res = Bg.plain(res) }
        if not okt then out.res = tostring(res) end
        local oke, s = pcall(buf.encode, out)
        if not oke then s = buf.encode({ ok = false, res = "resultado ilegível" }) end
        fu.writeToFD(wfd, s, true)
    end, true)
    if not (okf and pid and fd) then return nil end
    h.pid = pid
    local done, ticks = false, 0
    local limit = math.max(1, math.floor((timeout or 60) / Bg.POLL))
    Bg.running[pid] = h
    local function finish(ok, res, later)
        if done then return end
        done = true
        Bg.running[pid] = nil
        Bg.last = { name = name, ok = ok and true or false, secs = math.floor(ticks * Bg.POLL + 0.5),
            err = (not ok) and tostring(res) or nil, at = os.time() }
        if raw then on_done(ok, res, later) else Bg._deliver(name, on_done, ok, res, later) end
    end
    local function readResult()
        local okr, s = pcall(fu.readAllFromFD, fd)
        fd = nil
        reap(fu, pid, nil)
        if not okr or type(s) ~= "string" or s == "" then return finish(false, "o processo terminou sem resposta") end
        local okd, t = pcall(buf.decode, s)
        if okd and type(t) == "table" then return finish(t.ok, t.res) end
        return finish(false, "resposta ilegível")
    end
    local function poll()
        if done then return end
        ticks = ticks + 1 -- conta só o tempo acordado (dormindo, nada roda)
        local oks, size = pcall(fu.getNonBlockingReadSize, fd)
        if oks and size and size ~= 0 then return readResult() end
        local okd, exited = pcall(fu.isSubProcessDone, pid)
        if okd and exited then
            -- terminou: o que ele escreveu continua no cano
            oks, size = pcall(fu.getNonBlockingReadSize, fd)
            if oks and size and size ~= 0 then
                local okr, s = pcall(fu.readAllFromFD, fd)
                fd = nil
                local okd2, t = pcall(buf.decode, okr and s or "")
                if okd2 and type(t) == "table" then return finish(t.ok, t.res) end
                return finish(false, "resposta ilegível")
            end
            pcall(fu.readAllFromFD, fd)
            fd = nil
            return finish(false, "o processo terminou sem resposta")
        end
        if ticks >= limit then return h.cancel("tempo esgotado") end
        UIManager:scheduleIn(Bg.POLL, poll)
    end
    --- `later`: para dar lugar (uma resposta que já chegou vale).
    function h.cancel(why, later)
        if done then return end
        if later ~= nil then
            local oks, size = pcall(fu.getNonBlockingReadSize, fd)
            if oks and size and size ~= 0 then return readResult() end
        end
        pcall(fu.terminateSubProcess, pid)
        local rfd = fd
        fd = nil
        reap(fu, pid, rfd)
        finish(false, why or "cancelada", later or nil)
    end
    UIManager:scheduleIn(Bg.POLL, poll)
    return h
end

--- Encerra tudo que está rodando (ao fechar o KOReader).
function Bg.cancelAll(why)
    for _, set in ipairs({ Bg.running, Bg.waiting }) do
        for a, b in pairs(set) do pcall((type(a) == "table" and a or b).cancel, why or "encerrada") end
    end
end

--- Há tarefa rodando ou esperando a vez?
function Bg.busy() return next(Bg.running) ~= nil or next(Bg.waiting) ~= nil end

--- 7.24: memória no fim: o automático para e fica para a próxima vez.
function Bg.cancelIdle(why)
    local list = {}
    for _, h in pairs(Bg.running) do if not h.asked then list[#list + 1] = h end end
    for h in pairs(Bg.waiting) do if not h.asked then list[#list + 1] = h end end
    for _, h in ipairs(list) do pcall(h.cancel, why, true) end
end

return Bg
