--[==[--
What the Kindle leaves noted for the vault sync: deleted notes
(7.0.4) and renamed ones (7.24); and the sending of the handwritten sheets'
images (7.23).
Loaded by repouso_vault.lua: require("repouso_vaultqueue")(Vault, P).
]==]
local lfs = require("libs/libkoreader-lfs")

return function(Vault, P)
local writeFile, readAll, trim = P.writeFile, P.readAll, P.trim
local httpError, authHeaders = P.httpError, P.authHeaders

--- 7.24: almost everything vanished from the server at once (folder empty, or more than
--- half)? It may be a failure there: nothing leaves the Kindle until a sync
--- Vault.GONE_WAIT seconds later sees the same. How many stayed, or nil.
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

--- 7.0.4: notes deleted on the Kindle still to be removed from the server
--- (a file with the list: the Kindle writes, the sync removes).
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

--- Adds a note to the list (without repeating).
function Vault.queueDelete(path, rel)
    local list = Vault.loadDeletes(path)
    for _, r in ipairs(list) do if r == rel then return true end end
    list[#list + 1] = rel
    return saveDeletes(path, list)
end

--- Removes the resolved ones from the list (rereads: the Kindle may have added another).
function Vault.dropDeletes(path, done)
    local keep = {}
    for _, rel in ipairs(Vault.loadDeletes(path)) do if not done[rel] then keep[#keep + 1] = rel end end
    return saveDeletes(path, keep)
end

--- 7.24: notes renamed on the Kindle, for the server: { from, to, at }
--- (from: the name the server still has). The Kindle notes it BEFORE renaming;
--- the sync sends the new one and only then removes the old one.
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

--- Notes the change `from` → `to`. A→B and then B→C: A→C and B→C (the server may
--- already have B); back to name A, A no longer leaves the server.
function Vault.queueRename(path, from, to)
    local list, now = {}, os.time()
    for _, e in ipairs(Vault.loadRenames(path)) do
        if e.to == from then e.to = to end
        if e.from ~= to and e.from ~= from then list[#list + 1] = e end
    end
    list[#list + 1] = { from = from, to = to, at = now }
    return saveRenames(path, list)
end

--- Removes the resolved changes (`done`: { [from] = to }; rereads: there may be another).
function Vault.dropRenames(path, done)
    if next(done) == nil then return true end
    local keep = {}
    for _, e in ipairs(Vault.loadRenames(path)) do if done[e.from] ~= e.to then keep[#keep + 1] = e end end
    return saveRenames(path, keep)
end

--[[ 7.23: after the sync: the notes' handwritten sheets (`c.images`:
     { id, path, sig }) go to "Repouso/<id>.png" in the vault, only from here to there.
     `c.images_record`: what already went and with which time and size; only the
     changed one goes up again. Nothing is deleted on the server. ]]
Vault.IMAGES_DIR = "Repouso"
Vault.IMAGES_BUDGET = 60 -- seconds per turn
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
                    if not code or code == 401 or code == 403 then break end -- no network or no access: the others would not go either
                end
            end
        end
    end
    return res
end

end
