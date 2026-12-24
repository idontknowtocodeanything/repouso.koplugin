--[[--
7.22.1: os módulos do Repouso ficam na pasta lib/ (na raiz, só o que o KOReader
e o GitHub precisam encontrar ali).

- install(): faz require("repouso_…") procurar em lib/. Só responde por esses
  nomes; o package.path, que é de todos os plugins, não muda.
- bridge(): até a 7.22 a atualização só conhecia os .lua da raiz e não baixa
  lib/. Quem vem dela recebe este main.lua sem os módulos: aqui a versão
  guardada em .anterior abre no lugar, já sabendo baixar a pasta, e a mesma
  janela de atualização aparece de novo para terminar.
]]
local DIR = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
local Load = { DIR = DIR }

local function read(path)
    local f = io.open(DIR .. "/" .. path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function has(path)
    local f = io.open(DIR .. "/" .. path, "rb")
    if f then f:close() end
    return f ~= nil
end

function Load.install()
    if package.loaded["repouso_carregar"] then return end
    package.loaded["repouso_carregar"] = Load
    table.insert(package.loaders, 2, function(name)
        if type(name) ~= "string" or not name:match("^repouso_[%w_]+$") then return nil end
        local path = DIR .. "/lib/" .. name .. ".lua"
        local f = io.open(path, "rb")
        if not f then return "\n\tno file '" .. path .. "'" end
        f:close()
        local fn, err = loadfile(path)
        if not fn then error(err, 0) end
        return fn
    end)
end

--- O main.lua é da época em que os módulos ficavam na raiz?
local function oldMain(path)
    local text = read(path)
    return text ~= nil and text:find("%S") ~= nil and not text:find("carregar.lua", 1, true)
end

--- "Voltar à versão anterior" pela 7.22 tira da raiz os módulos que esta não tem
--- ali: voltam da cópia guardada.
local function refill()
    local lfs = require("libs/libkoreader-lfs")
    if lfs.attributes(DIR .. "/.anterior", "mode") ~= "directory" then return end
    for name in lfs.dir(DIR .. "/.anterior") do
        local data = name:match("^repouso_[%w_]+%.lua$") and not has(name) and read(".anterior/" .. name)
        if data then
            local f = io.open(DIR .. "/" .. name .. ".novo", "wb")
            local ok = f and f:write(data)
            if f then ok = f:close() and ok end
            if ok then os.rename(DIR .. "/" .. name .. ".novo", DIR .. "/" .. name) end
        end
    end
end

--- Falta a segunda parte da atualização: avisa uma vez por sessão, mesmo sem
--- Wi-Fi (o botão pede a conexão). O aviso da 7.22 depende de o Wi-Fi já estar
--- ligado e não diz que a primeira parte ainda roda a versão anterior.
local function askSecond(plugin)
    if type(plugin) ~= "table" or type(plugin.notifyUpdateOnOpen) ~= "function"
        or type(plugin.installUpdate) ~= "function" then return end
    local usual, shown = plugin.notifyUpdateOnOpen, false
    function plugin.notifyUpdateOnOpen(self)
        if shown then return false end
        if type(self.isReading) == "function" and self:isReading() then
            plugin._update_deferred = true -- ao fechar o livro
            return false
        end
        local ok = pcall(function()
            local box = require("ui/widget/confirmbox"):new{
                text = "Falta a segunda parte da atualização do Repouso. Até lá, a versão anterior continua "
                    .. "funcionando, sem as correções da nova.\n\nAtualizar agora?",
                ok_text = "Atualizar", cancel_text = "Depois",
                ok_callback = function() self:installUpdate() end,
            }
            require("ui/uimanager"):show(box)
        end)
        shown = ok
        if not ok then return usual(self) end
        return true
    end
end

--- O plugin da versão anterior, quando faltam os módulos desta; senão nil.
function Load.bridge()
    if has(".update/.pronto") and has("repouso_updater.lua") then
        -- troca entre as duas arrumações interrompida: termina antes de escolher
        pcall(dofile, DIR .. (has("lib/repouso_updater.lua") and "/lib" or "") .. "/repouso_updater.lua")
    end
    if oldMain("main.lua") then return dofile(DIR .. "/main.lua") end
    if has("lib/repouso_updater.lua") then return nil end
    local saved = oldMain(".anterior/main.lua")
    if saved then pcall(refill) end
    if not has("repouso_updater.lua") then return nil end
    local plugin
    if saved then
        local ok, res = pcall(dofile, DIR .. "/.anterior/main.lua")
        plugin = ok and res or nil
    end
    local Updater = require("repouso_updater")
    local wanted = Updater.wanted
    function Updater.wanted(path) return path:match("^lib/[%w_%-]+%.lua$") ~= nil or wanted(path) end
    -- a versão que está rodando, e não a do _meta.lua que já foi trocado
    local installed = Updater.installed
    function Updater.installed(dir)
        if dir and dir ~= DIR then return installed(dir) end
        return Updater.parseVersion(read(".anterior/_meta.lua")) or "0"
    end
    -- .anterior já tem a versão completa; a pasta agora está pela metade
    function Updater.backup() return 0 end
    Load.bridged = true
    pcall(askSecond, plugin)
    return plugin
end

return Load
