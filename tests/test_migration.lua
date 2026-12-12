-- Migração de "dashboard.koplugin" para "repouso.koplugin".
local T = require("testlib")
local S = require("stubs")
S.write(S.dir .. "/settings/dashboard.lua", 'return { ics_urls = { "https://e.com/a.ics" }, book_count = 4 }')
S.write(S.dir .. "/dashboard/calendarios.txt", "https://e.com/b.ics\n")
S.write(S.dir .. "/dashboard/.cache/weather.json", "{}")
S.write(S.dir .. "/dashboard/aulas.ics", "BEGIN:VCALENDAR\nEND:VCALENDAR\n")

local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
T.suite("migração")
T.eq(d:getSetting("book_count"), 4, "configurações copiadas")
T.ok(S.read(S.dir .. "/repouso/calendarios.txt"), "calendarios.txt copiado")
T.ok(S.read(S.dir .. "/repouso/.cache/weather.json"), "cache do clima copiado")
T.ok(S.read(S.dir .. "/repouso/aulas.ics"), ".ics copiado")
local urls = d:calendarUrls()
T.eq(#urls, 2, "URLs do menu e do arquivo")
