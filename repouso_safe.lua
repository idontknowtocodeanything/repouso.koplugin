--[[--
Execução protegida dos toques e botões do Repouso.

Um erro de Lua dentro de um evento do KOReader (toque, botão, temporizador)
fecha o KOReader e volta para a tela inicial do Kindle. Aqui o erro vira
uma mensagem na tela e uma linha no diagnóstico, e o KOReader continua.
]]

local Safe = { last_error = nil }

local function report(where, err)
    local msg = tostring(where) .. ": " .. tostring(err)
    Safe.last_error = msg
    pcall(function() require("logger").warn("Repouso: erro em", msg) end)
    pcall(function()
        local main = package.loaded["main"]
        if type(main) == "table" and main.diag then main.diag.last_error = msg end
    end)
    pcall(function()
        local UIManager = require("ui/uimanager")
        local InfoMessage = require("ui/widget/infomessage")
        UIManager:show(InfoMessage:new{ text = "Repouso: algo deu errado, mas nada foi perdido.\n\n" .. msg, timeout = 6 })
    end)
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
