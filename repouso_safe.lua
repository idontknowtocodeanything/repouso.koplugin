--[[--
Execução protegida dos toques e botões do Repouso.

Um erro de Lua dentro de um evento do KOReader (toque, botão, temporizador)
fecha o KOReader e volta para a tela inicial do Kindle. Aqui o erro vira
uma mensagem na tela e uma linha no diagnóstico, e o KOReader continua.
]]

local Safe = { last_error = nil }

--[[ 6.0: durante o bloqueio o Repouso só usa o que já está na memória
(preparado com o aparelho acordado). `locking` fica ligado enquanto a tela de
descanso é montada; os módulos que leem arquivos devolvem a última leitura
sem consultar o disco. Sem nada na memória (primeiro bloqueio depois de
abrir o KOReader), leem do disco como antes e anotam em `lock_misses`, que
o Diagnóstico mostra. ]]
Safe.locking = false
Safe.lock_misses = nil
-- arquivos gravados pelo próprio Repouso: a memória de quem leu antes
-- deixa de valer (o bloqueio lê de novo)
Safe.gen = 0
Safe.written = {}

--- true se `path` não foi gravado depois da leitura feita em `gen`.
function Safe.unchanged(path, gen)
    return gen ~= nil and (Safe.written[path] or 0) <= gen
end

--- Anota que o bloqueio precisou ler `what` do disco.
function Safe.lockMiss(what)
    if not Safe.locking then return end
    local m = Safe.lock_misses or {}
    for _, w in ipairs(m) do if w == what then return end end
    m[#m + 1] = what
    Safe.lock_misses = m
end

local function toLog(msg)
    pcall(function() require("repouso_log").err(msg) end)
end

local function report(where, err)
    local msg = tostring(where) .. ": " .. tostring(err)
    Safe.last_error = msg
    toLog(msg)
    pcall(function() require("logger").warn("Repouso: erro em", msg) end)
    pcall(function()
        local main = package.loaded["repouso_main"]
        if type(main) == "table" and main.diag then main.diag.last_error = msg end
    end)
    pcall(function()
        local UIManager = require("ui/uimanager")
        local InfoMessage = require("ui/widget/infomessage")
        -- 7.3: frase simples; o erro inteiro fica só no registro
        local T = require("repouso_i18n").T
        UIManager:show(InfoMessage:new{ text = T("Repouso: algo deu errado, mas nada foi perdido.") .. "\n\n"
            .. T("Detalhes em Repouso › Atualização e ajuda › Registro do Repouso."), timeout = 6 })
    end)
end

--- 5.3.1: devolve uma função que roda fn(...) logo DEPOIS (protegida).
--- Para janelas de confirmação: o KOReader chama o ok_callback antes de
--- fechar a caixa, então um trabalho demorado ali deixava a caixa parada na
--- tela, como se o toque não tivesse pegado. Agendado, a caixa some antes.
function Safe.later(where, fn, delay)
    return function(...)
        local args = { n = select("#", ...), ... }
        local UIManager = require("ui/uimanager")
        UIManager:scheduleIn(delay or 0.1, function() Safe.call(where, fn, unpack(args, 1, args.n)) end)
    end
end

--- Chama fn(...) protegido. Em erro devolve `fallback` (padrão true:
--- o evento é considerado tratado e não segue para outras janelas).
function Safe.call(where, fn, ...)
    local res = { n = 0 }
    local function pack(...) res = { n = select("#", ...), ... } end
    pack(pcall(fn, ...))
    if res[1] then return unpack(res, 2, res.n) end
    report(where, res[2])
    return true
end

--- Para trabalho em segundo plano (downloads, pré-cálculo, temporizadores):
--- em erro só anota no log e no diagnóstico, sem janela (pode estar bloqueado).
function Safe.background(where, fn, ...)
    local ok, err = pcall(fn, ...)
    if ok then return end
    local msg = tostring(where) .. ": " .. tostring(err)
    Safe.last_error = msg
    toLog(msg)
    pcall(function() require("logger").warn("Repouso: erro em", msg) end)
    pcall(function()
        local main = package.loaded["repouso_main"]
        if type(main) == "table" and main.diag then main.diag.last_error = msg end
    end)
end

--- Como Safe.call, mas em erro devolve nil: para eventos do KOReader
--- (suspender, acordar, abrir livro) que outros plugins também precisam receber.
function Safe.quiet(where, fn, ...)
    local res = { n = 0 }
    local function pack(...) res = { n = select("#", ...), ... } end
    pack(pcall(fn, ...))
    if res[1] then return unpack(res, 2, res.n) end
    report(where, res[2])
    return nil
end

--- Protege os toques de um menu inteiro (callback e hold_callback de cada item).
function Safe.menu(items, prefix)
    for _, item in ipairs(items or {}) do
        if type(item) == "table" then
            local label = prefix .. " › " .. tostring(item.text or "item")
            if type(item.callback) == "function" then item.callback = Safe.wrap(label, item.callback) end
            if type(item.hold_callback) == "function" then item.hold_callback = Safe.wrap(label, item.hold_callback) end
            if type(item.sub_item_table) == "table" then Safe.menu(item.sub_item_table, label) end
        end
    end
    return items
end

--- Protege os botões de uma janela (lista de linhas de botões).
function Safe.buttons(rows, prefix)
    for _, row in ipairs(rows or {}) do
        for _, b in ipairs(row) do
            if type(b.callback) == "function" then b.callback = Safe.wrap(prefix .. " › " .. tostring(b.text), b.callback) end
        end
    end
    return rows
end

--- Grava um arquivo de forma atômica: escreve em "<path>.tmp" e renomeia.
--- Se o aparelho dormir ou desligar no meio, o arquivo antigo continua inteiro.
function Safe.writeFile(path, data)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    local closed = f:close()
    if not ok or not closed then os.remove(tmp) return false end
    local renamed = os.rename(tmp, path)
    if not renamed then os.remove(tmp) return false end
    Safe.gen = Safe.gen + 1
    Safe.written[path] = Safe.gen
    return true
end

--- Versão "embrulhada" de fn.
function Safe.wrap(where, fn)
    if type(fn) ~= "function" then return fn end
    return function(...) return Safe.call(where, fn, ...) end
end

--- Protege métodos de uma classe de widget.
function Safe.methods(class, names, prefix)
    for _, m in ipairs(names) do
        if type(class[m]) == "function" then
            class[m] = Safe.wrap((prefix or "") .. m, class[m])
        end
    end
    return class
end

return Safe
