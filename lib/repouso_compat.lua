--[[--
7.29: between updating and restarting, what was already open stays on the old
version, and a module opened only later comes from the card, in the new one. What it uses and the
old one lacks is completed here. Whoever is loaded only on use and depends on this
starts with require("repouso_compat").
]]
local Popup = require("repouso_popup")
if not Popup.confirm then -- from 7.28
    function Popup.confirm(o)
        local box = require("ui/widget/confirmbox"):new(o)
        require("ui/uimanager"):show(box)
        return box
    end
end
-- 7.28: the Desfazer band stays 20 s: the queue waits longer than that
local Queue = package.loaded["repouso_mwqueue"]
if type(Queue) == "table" and (Queue.HOLD or 0) < 22 then Queue.HOLD = 22 end
return true
