-- 5.0: confere, no código-fonte do KOReader, se os módulos e as funções que
-- o plugin usa existem (só leitura do código; nada do KOReader é executado).
-- Roda com KOREADER_SRC apontando para uma cópia do KOReader:
--     KOREADER_SRC=~/koreader luajit tests/run_all.lua test_koreader_api
-- Sem a variável (como no CI), só avisa que pulou.
local T = require("testlib")
local lfs = require("lfs")

T.suite("5.0: APIs do KOReader usadas pelo plugin")
local K = os.getenv("KOREADER_SRC")
if not K or K == "" or not lfs.attributes(K .. "/frontend", "mode") then
    -- no GitHub (KOREADER_REQUIRED) a falta do código é erro, não pulo
    T.ok(not os.getenv("KOREADER_REQUIRED"), "código do KOReader encontrado em KOREADER_SRC")
    return
end

local function read(p)
    local f = io.open(p, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

-- arquivos do plugin (sem os testes)
local sources = {}
for _, d in ipairs({ "", "lib/" }) do
    for name in lfs.dir("./" .. d) do
        if name:match("%.lua$") then sources[d .. name] = read(d .. name) end
    end
end

-- 1) todo require de módulo do KOReader aponta para um arquivo que existe
-- json, lfs, ffi e LuaSocket vêm do koreader-base, não do frontend
local OWN = { bit = true, json = true, lfs = true, ffi = true, ["ffi/util"] = true, ltn12 = true, socket = true, ["socket.http"] = true, ["socket.url"] = true, ssl = true, ["ssl.https"] = true, ["ssl.context"] = true }
local missing, checked = {}, 0
local function exists(mod)
    local path = mod:gsub("%.", "/")
    for _, base in ipairs({ K .. "/frontend/", K .. "/", K .. "/base/" }) do
        if lfs.attributes(base .. path .. ".lua", "mode") then return true end
    end
    -- módulos binários (libs/libkoreader-lfs, ffi/blitbuffer...) vêm do koreader-base
    return path:match("^libs/") or path:match("^ffi/") or path:match("^lib") ~= nil
end
for file, src in pairs(sources) do
    for mod in src:gmatch('require%(%s*"([%w_/%.%-]+)"%s*%)') do
        if not mod:match("^repouso") and mod ~= "main" and not OWN[mod] then
            checked = checked + 1
            if not exists(mod) then missing[#missing + 1] = file .. ": " .. mod end
        end
    end
end
T.ok(checked > 20, "módulos conferidos: " .. checked)
T.eq(table.concat(missing, " | "), "", "todos os módulos do KOReader existem")

-- 2) métodos chamados nos objetos principais existem no arquivo da classe
local CLASSES = {
    UIManager = { "frontend/ui/uimanager.lua", "UIManager" },
    NetworkMgr = { "frontend/ui/network/manager.lua", "NetworkMgr" },
    Screensaver = { "frontend/ui/screensaver.lua", "Screensaver" },
    Dispatcher = { "frontend/dispatcher.lua", "Dispatcher" },
    Font = { "frontend/ui/font.lua", "Font" },
}
local absent = {}
local total = 0
for alias, info in pairs(CLASSES) do
    local code = read(K .. "/" .. info[1]) or ""
    local defined = {}
    for name in code:gmatch("function%s+" .. info[2] .. "[:%.]([%w_]+)") do defined[name] = true end
    for name in code:gmatch("\n%s*" .. info[2] .. "%.([%w_]+)%s*=") do defined[name] = true end
    for name in code:gmatch("\n%s+([%w_]+)%s*=") do defined[name] = defined[name] or "field" end
    for file, src in pairs(sources) do
        local ours = {}
        -- o que o próprio plugin põe no objeto (embrulhos da tela de descanso)
        for name in src:gmatch(alias .. "%.([%w_]+)%s*=[^=]") do ours[name] = true end
        local seen = {}
        for name in src:gmatch(alias .. ":([%w_]+)%s*%(") do seen[name] = true end
        for name in src:gmatch(alias .. "%.([%w_]+)") do seen[name] = true end
        for name in pairs(seen) do
            if not ours[name] and not name:match("^_") then
                total = total + 1
                if not defined[name] then absent[#absent + 1] = file .. ": " .. alias .. "." .. name end
            end
        end
    end
end
table.sort(absent)
T.ok(total > 15, "funções conferidas: " .. total)
T.eq(table.concat(absent, " | "), "", "todas as funções usadas existem no KOReader")
