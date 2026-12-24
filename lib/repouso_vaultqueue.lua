--[==[--
O que o Kindle deixa anotado para a sincronização do cofre: as notas
excluídas (7.0.4) e as que mudaram de nome (7.24); e o envio das imagens das
folhas à mão (7.23).
Carregado por repouso_vault.lua: require("repouso_vaultqueue")(Vault, P).
]==]
local lfs = require("libs/libkoreader-lfs")

return function(Vault, P)
local writeFile, readAll, trim = P.writeFile, P.readAll, P.trim
local httpError, authHeaders = P.httpError, P.authHeaders

--- 7.24: quase tudo sumiu do servidor de uma vez (a pasta vazia, ou mais da
--- metade)? Pode ser uma falha de lá: nada sai do Kindle até uma sincronização
--- de Vault.GONE_WAIT segundos depois ver o mesmo. Quantas ficaram, ou nil.
Vault.GONE_WAIT = 3600
function Vault.heldBack(man, remote, c, only)
    local n, total = 0, 0
    for rel in pairs(man.files) do
        total = total + 1
        if not remote[rel] and lfs.attributes(c.dir .. "/" .. rel, "mode") == "file" then n = n + 1 end
    end
    if not (n > 2 and n * 2 > total or n > 0 and not only and next(remote) == nil) then man.gone = nil; return nil end
    local now = os.time()
    if not man.gone or man.gone > now then man.gone = now end
    return now - man.gone < Vault.GONE_WAIT and n or nil
end

--- 7.0.4: as notas excluídas no Kindle que ainda faltam sair do servidor
--- (um arquivo com a lista: o Kindle grava, a sincronização tira).
function Vault.loadDeletes(path)
    local ok, t = pcall(dofile, path)
    local out = {}
    if ok and type(t) == "table" then
        for _, rel in ipairs(t) do if type(rel) == "string" and rel ~= "" then out[#out + 1] = rel end end
    end
    return out
end

local function saveDeletes(path, list)
    if #list == 0 then os.remove(path); return true end
    local rows = {}
    for _, rel in ipairs(list) do rows[#rows + 1] = string.format("%q,", rel) end
    return writeFile(path, "return {\n" .. table.concat(rows, "\n") .. "\n}\n")
end

--- Põe uma nota na lista (sem repetir).
function Vault.queueDelete(path, rel)
    local list = Vault.loadDeletes(path)
    for _, r in ipairs(list) do if r == rel then return true end end
    list[#list + 1] = rel
    return saveDeletes(path, list)
end

--- Tira da lista as já resolvidas (relê: o Kindle pode ter posto outra).
function Vault.dropDeletes(path, done)
    local keep = {}
    for _, rel in ipairs(Vault.loadDeletes(path)) do if not done[rel] then keep[#keep + 1] = rel end end
    return saveDeletes(path, keep)
end

--- 7.24: as notas que mudaram de nome no Kindle, para o servidor: { from, to, at }
--- (from: o nome que o servidor ainda tem). O Kindle anota ANTES de trocar o
--- nome; a sincronização envia a nova e só depois tira a antiga.
function Vault.loadRenames(path)
    local ok, t = pcall(dofile, path)
    local out = {}
    for _, e in ipairs(ok and type(t) == "table" and t or {}) do
        if type(e) == "table" and type(e.from) == "string" and type(e.to) == "string" and e.from ~= e.to then
            out[#out + 1] = { from = e.from, to = e.to, at = tonumber(e.at) or 0 }
        end
    end
    return out
end

local function saveRenames(path, list)
    if #list == 0 then os.remove(path); return true end
    local rows = {}
    for _, e in ipairs(list) do
        rows[#rows + 1] = string.format("{from=%q,to=%q,at=%d},", e.from, e.to, e.at or 0)
    end
    return writeFile(path, "return {\n" .. table.concat(rows, "\n") .. "\n}\n")
end

--- Anota a troca `from` → `to`. A→B e depois B→C: A→C e B→C (o servidor pode
--- já ter a B); de volta ao nome A, a A não sai mais do servidor.
function Vault.queueRename(path, from, to)
    local list, now = {}, os.time()
    for _, e in ipairs(Vault.loadRenames(path)) do
        if e.to == from then e.to = to end
        if e.from ~= to and e.from ~= from then list[#list + 1] = e end
    end
    list[#list + 1] = { from = from, to = to, at = now }
    return saveRenames(path, list)
end

--- Tira as trocas resolvidas (`done`: { [from] = to }; relê: pode haver outra).
function Vault.dropRenames(path, done)
    if next(done) == nil then return true end
    local keep = {}
    for _, e in ipairs(Vault.loadRenames(path)) do if done[e.from] ~= e.to then keep[#keep + 1] = e end end
    return saveRenames(path, keep)
end

--[[ 7.23: depois da sincronização: as folhas à mão das notas (`c.images`:
     { id, path, sig }) vão para "Repouso/<id>.png" no cofre, só daqui para lá.
     `c.images_record`: o que já foi e com que hora e tamanho; só sobe de novo
     a que mudou. Nada é apagado no servidor. ]]
Vault.IMAGES_DIR = "Repouso"
Vault.IMAGES_BUDGET = 60 -- segundos por vez
function Vault.sendImages(c, res, http)
    http = http or require("repouso_http")
    local list = c.images or {}
    if #list == 0 or res.partial then return res end
    local key = tostring(c.address) .. "|" .. trim(c.folder)
    local ok, rec = pcall(dofile, c.images_record)
    if not ok or type(rec) ~= "table" or rec.key ~= key or type(rec.sent) ~= "table" then rec = { sent = {} } end
    local stop, made = os.time() + Vault.IMAGES_BUDGET, false
    if c.deadline then stop = math.min(stop, c.deadline) end
    local function save()
        local rows = {}
        for id, sig in pairs(rec.sent) do rows[#rows + 1] = string.format("[%q]=%q,", id, tostring(sig)) end
        table.sort(rows)
        writeFile(c.images_record, string.format("return {key=%q,sent={\n%s\n}}\n", key, table.concat(rows, "\n")))
    end
    for _, it in ipairs(list) do
        if rec.sent[it.id] ~= it.sig then
            if os.time() > stop then res.partial = true; break end
            local rel = Vault.IMAGES_DIR .. "/" .. it.id .. ".png"
            local data = readAll(it.path)
            if data and data ~= "" then
                if not made then
                    http.request(Vault.url(c.address, c.folder, Vault.IMAGES_DIR, true), { method = "MKCOL",
                        headers = authHeaders(c.user, c.pass), ok_codes = { 201, 301, 405 }, timeout = Vault.TIMEOUT })
                    made = true
                end
                local body, e, code = http.request(Vault.url(c.address, c.folder, rel), { method = "PUT",
                    headers = authHeaders(c.user, c.pass, { ["Content-Type"] = "image/png" }),
                    body = data, ok_codes = { 201, 204 }, timeout = Vault.TIMEOUT })
                if body then
                    rec.sent[it.id] = it.sig
                    res.up = res.up + 1
                    save()
                else
                    res.errors[#res.errors + 1] = rel .. ": " .. httpError("enviar", e, code)
                    if not code or code == 401 or code == 403 then break end -- sem rede ou sem acesso: as outras também não iriam
                end
            end
        end
    end
    return res
end

end
