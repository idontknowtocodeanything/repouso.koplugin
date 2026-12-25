--[[--
7.28: a gravação dos ajustes (settings/repouso.lua), num caminho só.

O KOReader grava por cima do arquivo e não vê o cartão cheio: a primeira
gravação cortava os ajustes e a seguinte punha o arquivo cortado no lugar da
cópia (.old). Aqui o texto vai para um provisório, e só um provisório inteiro
troca de nome. O formato, os nomes e a regra dos 60 s da cópia são os do
KOReader (luasettings.lua), que continua lendo os dois.
]]
local lfs = require("libs/libkoreader-lfs")
local Safe = require("repouso_safe")

local Store = {}

--- O arquivo abre? Só uma vez por sessão: depois, é o que gravamos.
local function opens(path)
    local fn = loadfile(path)
    if not fn then return false end
    local ok, t = pcall(setfenv(fn, {}))
    return ok and type(t) == "table"
end

--- Grava `text` inteiro ou deixa tudo como estava. true ou false.
local function write(st, text)
    local path = st.file
    local tmp, old = path .. ".tmp", path .. ".old"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(text)
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end
    if not f:close() or not ok or lfs.attributes(tmp, "size") ~= #text then os.remove(tmp); return false end
    -- a cópia: o arquivo de antes, parado há mais de 60 s, e só se ele abre
    local at, moved = lfs.attributes(path, "modification"), false
    if at and at < os.time() - 60 and (st._opens or opens(path)) then moved = os.rename(path, old) end
    if not os.rename(tmp, path) then
        if moved then os.rename(old, path) end
        os.remove(tmp)
        return false
    end
    st._opens = true
    if Safe.syncDirs then pcall(Safe.syncDirs, { [path:match("^(.*)/[^/]*$") or "."] = true }) end
    return true
end

--- Troca o flush de `st` (LuaSettings) pelo seguro: devolve false se não gravou.
function Store.wrap(st)
    local before = st.flush
    function st.flush(self)
        local okd, dump = pcall(require, "dump")
        local okt, text = false, nil
        if okd and type(self.file) == "string" then okt, text = pcall(dump, self.data, nil, true) end
        if not okt or type(text) ~= "string" then return before(self) end -- outro KOReader: como ele fazia
        return write(self, "-- " .. self.file .. "\nreturn " .. text .. "\n") and self or false
    end
    return st
end

--- Grava os ajustes. Não deu: continuam valendo na memória, a pessoa fica
--- sabendo uma vez (até voltar a gravar) e o "gravar depois" tenta de novo.
function Store.save(D, st)
    local ok, res = pcall(st.flush, st)
    if ok and res ~= false then
        D._soft_dirty, D._save_told = nil, nil
        return true
    end
    D._soft_dirty = true
    if D.softLater then D.softLater(D.SOFT_DELAY) end
    if not D._save_told and not D._child and not D._suspended and not Safe.locking then
        D._save_told = true
        pcall(function()
            require("repouso_log").warn("ajustes não gravados: " .. (ok and "cartão cheio?" or tostring(res)))
        end)
        pcall(function()
            require("ui/uimanager"):show(require("ui/widget/infomessage"):new{ timeout = 10,
                text = require("repouso_i18n").T("Não deu para gravar os ajustes (cartão cheio?). Eles valem por "
                    .. "enquanto. Libere espaço: o Repouso tenta de novo sozinho.") })
        end)
    end
    return false
end

return Store
