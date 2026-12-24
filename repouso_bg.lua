--[[--
5.9: tarefas em um processo separado (como o Trapper do KOReader).

Baixar um calendário, o clima ou as tarefas leva segundos e, rodando no
KOReader, prendia a tela (e um bloqueio no meio esperava o download acabar).
Aqui a tarefa roda num processo filho: o KOReader continua respondendo e só
confere de tempos em tempos se ela terminou. O filho só grava arquivos e
devolve uma tabela simples; quem chamou aplica o resultado.

Sem o recurso (KOReader antigo, sem string.buffer, fork recusado), `run`
devolve nil e quem chamou roda do jeito de antes.
]]

local Bg = {
    enabled = true,   -- desligável no menu (Atualização e ajuda › Testes e diagnóstico)
    POLL = 0.5,       -- confere a cada meio segundo
    running = {},     -- pid -> controle, para o diagnóstico e para cancelar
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
]]
function Bg.run(name, task, on_done, timeout)
    if not Bg.enabled then return nil end
    local fu, buf = ffiutil(), codec()
    if not (fu and buf) then return nil end
    local UIManager = require("ui/uimanager")
    local okf, pid, fd = pcall(fu.runInSubProcess, function(_, wfd)
        local okt, res = pcall(task)
        local out = { ok = okt, res = Bg.plain(res) }
        if not okt then out.res = tostring(res) end
        local oke, s = pcall(buf.encode, out)
        if not oke then s = buf.encode({ ok = false, res = "resultado ilegível" }) end
        fu.writeToFD(wfd, s, true)
    end, true)
    if not (okf and pid and fd) then return nil end
    local h = { pid = pid, name = name }
    local done, ticks = false, 0
    local limit = math.max(1, math.floor((timeout or 60) / Bg.POLL))
    Bg.running[pid] = h
    local function finish(ok, res)
        if done then return end
        done = true
        Bg.running[pid] = nil
        Bg.last = { name = name, ok = ok and true or false, secs = math.floor(ticks * Bg.POLL + 0.5),
            err = (not ok) and tostring(res) or nil, at = os.time() }
        local okc, err = pcall(on_done, ok, res)
        if not okc then
            pcall(function() require("repouso_log").err("depois de " .. tostring(name) .. ": " .. tostring(err)) end)
        end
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
    function h.cancel(why)
        if done then return end
        pcall(fu.terminateSubProcess, pid)
        local rfd = fd
        fd = nil
        reap(fu, pid, rfd)
        finish(false, why or "cancelada")
    end
    UIManager:scheduleIn(Bg.POLL, poll)
    return h
end

--- Encerra tudo que está rodando (ao fechar o KOReader).
function Bg.cancelAll(why)
    for _, h in pairs(Bg.running) do pcall(h.cancel, why or "encerrada") end
end

return Bg
