-- 7.32 review: otim
local T = require("testlib")
local S = require("stubs") -- luacheck: ignore
local lfs = require("libs/libkoreader-lfs")
T.suite("7.32: otim")

-- a server without ETag/Last-Modified sends the whole calendar every time
local CalendarStore = require("repouso_calendarstore")
local HttpClient = require("repouso_http")
local Safe = require("repouso_safe")
local root = (os.getenv("TESTDIR") or "/tmp") .. "/v7320_otim"
local url = "https://exemplo.org/agenda.ics"
os.execute("rm -rf '" .. root .. "'")
local ics = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:1\r\nDTSTART:20261215T100000Z\r\nSUMMARY:Teste\r\n"
    .. "END:VEVENT\r\nEND:VCALENDAR\r\n"
local body = ics
local old_get, real_write, real_invalidate = HttpClient.get, Safe.writeFile, CalendarStore.invalidate
HttpClient.get = function() return body, nil, 200, {} end
local writes, invalidated = 0, 0
Safe.writeFile = function(...) writes = writes + 1; return real_write(...) end
CalendarStore.invalidate = function() invalidated = invalidated + 1; return real_invalidate() end

T.eq((CalendarStore.downloadAll(root, { url })), 1, "1ª vez: baixou")
T.eq(writes, 1, "1ª vez: gravou")
T.eq(invalidated, 1, "1ª vez: relê a agenda")
local before = CalendarStore.unchanged or 0
T.eq((CalendarStore.downloadAll(root, { url })), 1, "igual: conta como atualizado")
T.eq(writes, 1, "igual: não grava de novo")
T.eq(invalidated, 1, "igual: não relê a agenda")
T.eq((CalendarStore.unchanged or 0) - before, 1, "igual: conta como sem mudança (como um 304)")

body = ics:gsub("Teste", "Novo")
T.eq((CalendarStore.downloadAll(root, { url })), 1, "mudou: baixou")
T.eq(writes, 2, "mudou: gravou")
T.eq(invalidated, 2, "mudou: relê a agenda")
local f = io.open(CalendarStore.cacheFileFor(root, url), "rb")
T.ok(f:read("*a"):find("SUMMARY:Novo", 1, true), "mudou: o arquivo tem o novo")
f:close()
T.ok(lfs.attributes(CalendarStore.cacheFileFor(root, url), "mode") == "file", "cópia no lugar")

HttpClient.get, Safe.writeFile, CalendarStore.invalidate = old_get, real_write, real_invalidate
os.execute("rm -rf '" .. root .. "'")
