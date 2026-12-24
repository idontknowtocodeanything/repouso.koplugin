-- 7.6.1: cartão do Repouso para o Bookshelf (micro-módulo) e convivência.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")

T.suite("7.6.1: Bookshelf")
local BS = require("repouso_bookshelf")
T.ok(not BS.present(), "sem o Bookshelf: ausente")
T.ok(not BS.onHomeShelf() and not BS.setOnHomeShelf(true), "sem o Bookshelf: a prateleira não faz nada")
T.ok(BS.goHome() == false, "sem o Bookshelf: não volta a lugar nenhum")

-- um Bookshelf de mentira: só o kit dos módulos
local shelf = {}
local Font = require("ui/font")
local fake_plugin
local Kit = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1,
    sc = function(s) return function(n) return math.max(1, math.floor(n * (s or 100) / 100 + 0.5)) end end,
    face = function(size, s) return Font:getFace("cfont", math.floor(size * (s or 100) / 100)) end,
    plugin = function() return fake_plugin end,
    onHomeShelf = function(k) return shelf[k] == true end,
    setOnHomeShelf = function(k, on) shelf[k] = on; return true end,
}
package.loaded["lib/bookshelf_module_kit"] = Kit
T.ok(BS.present(), "com o Bookshelf: presente")
T.ok(BS.setOnHomeShelf(true) and BS.onHomeShelf(), "põe o cartão na prateleira")
BS.setOnHomeShelf(false)
T.ok(not BS.onHomeShelf(), "tira o cartão da prateleira")

local chunk = assert(loadfile("bookshelf_modules/repouso_today.lua"))
local spec = chunk("bookshelf_modules")
T.eq(spec.key, "repouso_today", "chave estável")
T.ok(type(spec.title) == "string" and type(spec.summary) == "string" and type(spec.render) == "function", "contrato do módulo")

local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end
local ok, g = pcall(spec.render, { width = 300, scale = 100, preview = true })
T.ok(ok and g, "prévia monta sem o Repouso")

-- com o Repouso: o resumo vem do que já está guardado
local opened
fake_plugin = setmetatable({
    icsDir = function() return TESTDIR .. "/bs_none" end,
    showStandby = function(_, origin) opened = origin end,
    sectionEnabled = function() return true end,
    calendarUrls = function() return {}, {} end,
    filterCalendars = function(_, e) return e end,
    dropSyncedEvents = function(_, e) return e end,
    mindwtrConfigured = function() return false end,
}, { __index = Dashboard })
BS._reset()
local now = os.time{ year = 2026, month = 12, day = 22, hour = 7, min = 30 }
local d = BS.summary(fake_plugin, now)
T.ok(type(d.date) == "string" and d.date ~= "", "data do dia")
T.eq(#d.events + #d.tasks, 0, "nada guardado: listas vazias")
T.ok(BS.summary(fake_plugin, now) == d, "o resumo fica na memória no mesmo minuto")
-- o relógio fica no mesmo dia do teste: num feriado, o cartão mostra o feriado
local real_time, real_date = os.time, os.date
os.time = function(x) if x then return real_time(x) end return now end
os.date = function(f, x) return real_date(f, x or now) end
BS._reset()
ok, g = pcall(spec.render, { width = 300, scale = 100 })
os.time, os.date = real_time, real_date
local all = ok and table.concat(texts(g), "|") or ""
T.ok(all:find("Nada pendente", 1, true) ~= nil, "cartão vazio diz que não há nada")

local real_sum = BS.summary
BS.summary = function() return { date = "terça-feira, 22 de dezembro", temp = "12°", desc = "Nublado",
    events = { { time = "09:00", title = "Reunião de equipe" }, { time = "", title = "Feriado", all_day = true } },
    tasks = { "Devolver os livros", "Regar a planta" } } end
ok, g = pcall(spec.render, { width = 300, scale = 100 })
all = ok and table.concat(texts(g), "|") or ""
BS.summary = real_sum
T.ok(all:find("12°", 1, true) and all:find("Reunião de equipe", 1, true) and all:find("Regar a planta", 1, true)
    and all:find("Dia todo", 1, true) and all:find("2.  ", 1, true), "cartão com clima, agenda e tarefas numeradas")
-- toque abre o painel (no próximo ciclo)
local UIManager = require("ui/uimanager")
local queued = {}
local real = UIManager.nextTick
UIManager.nextTick = function(_, f) queued[#queued + 1] = f end
spec.on_tap({})
UIManager.nextTick = real
for _, f in ipairs(queued) do f() end
T.eq(opened, "Bookshelf", "toque abre o painel do Repouso")

package.loaded["lib/bookshelf_module_kit"] = nil
BS._reset()
