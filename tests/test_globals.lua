-- No plugin file may read or write global variables outside the list.
-- A forgotten global (e.g. using "Extras" without the require) only fails at
-- tap time, and in KOReader such an error closes the program. This test catches it
-- beforehand, reading each file's bytecode (luajit -bl).
local T = require("testlib")
local lfs = require("lfs")

local ALLOWED = {}
for name in ([[
    require pairs ipairs type tostring tonumber string table math os io pcall xpcall
    error select unpack next setmetatable getmetatable rawget rawset rawequal print
    package assert loadstring load setfenv collectgarbage bit jit coroutine debug _G
    G_reader_settings G_defaults dofile loadfile
]]):gmatch("%S+") do ALLOWED[name] = true end

local interp = arg and arg[-1] or "luajit"
T.suite("sem globais esquecidos")
local files = {}
for _, d in ipairs({ "", "lib/", "bookshelf_modules/" }) do
    for f in lfs.dir("./" .. d) do if f:match("%.lua$") then table.insert(files, d .. f) end end
end
table.sort(files)
T.ok(#files >= 100, "encontrou os arquivos do plugin")
for _, f in ipairs(files) do
    local p = io.popen(string.format("%s -bl %s 2>&1", interp, f))
    local out = p:read("*a"); p:close()
    local bad = {}
    for line in out:gmatch("[^\n]+") do
        local name = line:match("G[GS]ET.-\"([%w_]+)\"")
        if name and not ALLOWED[name] then bad[name] = true end
    end
    local list = {}
    for k in pairs(bad) do table.insert(list, k) end
    table.sort(list)
    T.eq(table.concat(list, ", "), "", f .. " não usa globais desconhecidos")
end
