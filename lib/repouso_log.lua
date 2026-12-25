--[[--
Registro próprio do Repouso: koreader/repouso/.cache/repouso.log

Guarda os eventos que ajudam a entender um problema: início (com a versão),
bloqueios, downloads e erros. Cada linha é só acrescentada ao arquivo (barato
e seguro); o arquivo é aparado para as últimas linhas ao abrir o KOReader,
nunca na hora de bloquear. Nada aqui pode gerar erro para quem chama.
]]

local Log = { dir = nil, pending = {}, MAX_LINES = 200 }

function Log.path()
    return Log.dir and (Log.dir .. "/.cache/repouso.log") or nil
end

--- 7.1: com o Kindle bloqueando ou dormindo, nada vai para o disco: a linha
--- espera na memória e é gravada junto com a próxima, já acordado.
--- (`Log.asleep` é ligado pelo plugin ao bloquear e desligado ao acordar.)
local function quiet()
    if Log.asleep then return true end
    local Safe = package.loaded["repouso_safe"]
    return type(Safe) == "table" and Safe.locking and true or false
end

local hold = false -- 7.28: esta linha espera (Log.later)
local function append(line)
    local path = Log.path()
    if not path or (line and (hold or quiet())) then
        if line then
            table.insert(Log.pending, line)
            if #Log.pending > 50 then table.remove(Log.pending, 1) end
        end
        return
    end
    local f = io.open(path, "a")
    if not f then return end
    if #Log.pending > 0 then
        local pending = Log.pending
        Log.pending = {}
        for _, l in ipairs(pending) do f:write(l, "\n") end
    end
    if line then f:write(line, "\n") end
    f:close()
end

--- 7.1: grava o que esperou o Kindle acordar (nada, se não há pendentes).
function Log.flushPending()
    if #Log.pending == 0 or quiet() then return false end
    pcall(append, nil)
    return true
end

--- 7.24: sem o usuário e a senha de um endereço, com ou sem o "https://".
function Log.clean(text)
    return (tostring(text or ""):gsub("(%a+://)[^%s/]*@", "%1"):gsub("[^%s/(]+:[^%s/]*@", ""))
end

--- Acrescenta uma linha: "12-12-2026 14:03:05 [erro] texto".
function Log.add(level, ...)
    local n, args = select("#", ...), { ... }
    pcall(function()
        local parts = {}
        for i = 1, n do parts[#parts + 1] = tostring(args[i]) end
        local msg = Log.clean(table.concat(parts, " ")):gsub("[\r\n]+", " | ")
        if #msg > 400 then msg = msg:sub(1, 400) .. "…" end
        append(string.format("%s [%s] %s", os.date("%d-%m-%Y %H:%M:%S"), level or "info", msg))
    end)
end
function Log.info(...) Log.add("info", ...) end
function Log.warn(...) Log.add("aviso", ...) end
function Log.err(...) Log.add("erro", ...) end

--- 7.28: a linha espera a próxima gravação (não vale uma ida ao disco só por ela).
function Log.later(...)
    hold = true
    pcall(Log.add, "info", ...)
    hold = false
end

--- Últimas `n` linhas (mais recentes por último).
function Log.tail(n)
    Log.flushPending()
    local out = {}
    pcall(function()
        local path = Log.path()
        local f = path and io.open(path, "r")
        if not f then return end
        for line in f:lines() do
            out[#out + 1] = line
            if #out > (n or 30) * 2 then
                local keep = {}
                for i = #out - (n or 30) + 1, #out do keep[#keep + 1] = out[i] end
                out = keep
            end
        end
        f:close()
    end)
    local start = math.max(1, #out - (n or 30) + 1)
    local res = {}
    for i = start, #out do res[#res + 1] = out[i] end
    return res
end

--- Define a pasta, grava o que ficou pendente e apara o arquivo.
function Log.setDir(dir)
    pcall(function()
        Log.dir = dir
        local okl, lfs = pcall(require, "libs/libkoreader-lfs")
        if not okl then okl, lfs = pcall(require, "lfs") end
        if okl and lfs.attributes(dir .. "/.cache", "mode") ~= "directory" then
            if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
            lfs.mkdir(dir .. "/.cache")
        end
        -- apara: mantém as últimas MAX_LINES (gravação atômica)
        local lines = Log.tail(Log.MAX_LINES * 2)
        if #lines > Log.MAX_LINES * 1.5 then
            local keep = {}
            for i = #lines - Log.MAX_LINES + 1, #lines do keep[#keep + 1] = lines[i] end
            require("repouso_safe").writeFile(Log.path(), table.concat(keep, "\n") .. "\n")
        end
        if not quiet() then append(nil) end
    end)
end

function Log.clear()
    pcall(function() local p = Log.path(); if p then os.remove(p) end end)
end

return Log
