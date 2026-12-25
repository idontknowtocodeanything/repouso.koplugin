--[[--
7.29: entre atualizar e reiniciar, o que já estava aberto continua na versão
antiga, e um módulo aberto só depois vem do cartão, na nova. O que ele usa e a
antiga não tem é completado aqui. Quem é carregado só ao usar e depende disso
começa com require("repouso_compat").
]]
local Popup = require("repouso_popup")
if not Popup.confirm then -- da 7.28
    function Popup.confirm(o)
        local box = require("ui/widget/confirmbox"):new(o)
        require("ui/uimanager"):show(box)
        return box
    end
end
-- 7.28: a faixa Desfazer fica 20 s: a fila espera mais que isso
local Queue = package.loaded["repouso_mwqueue"]
if type(Queue) == "table" and (Queue.HOLD or 0) < 22 then Queue.HOLD = 22 end
return true
