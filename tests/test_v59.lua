-- 5.9: downloads num processo separado (fork de verdade, memória própria).
local T = require("testlib")
local S = require("stubs")
local U = require("fakefork")
package.loaded["ffi/util"] = U
local Main = require("main")
local Bg = require("repouso_bg")
local CalendarStore = require("repouso_calendarstore")
local HttpClient = require("repouso_http")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

local function pump(cond, max)
    for _ = 1, max or 400 do
        if cond() then return true end
        S.runScheduled()
        U.sleep(5)
    end
    return cond()
end

T.suite("5.9: tarefa num processo separado")
T.ok(Bg.available(), "disponível com ffi/util e string.buffer")
SHARED_MARK = nil -- luacheck: ignore
local got
local h = Bg.run("teste", function()
    SHARED_MARK = "do filho" -- luacheck: ignore
    return { a = 1, b = { "x", "y" }, f = function() end }
end, function(ok, r) got = { ok = ok, r = r } end, 30)
T.ok(h ~= nil, "começou")
T.ok(pump(function() return got end), "terminou")
T.ok(got and got.ok and got.r.a == 1 and got.r.b[2] == "y", "o resultado volta")
T.eq(got and got.r.f, nil, "o que não atravessa (função) fica de fora")
T.eq(SHARED_MARK, nil, "a memória do KOReader não muda") -- luacheck: ignore

got = nil
Bg.run("erro", function() error("deu ruim") end, function(ok, r) got = { ok = ok, r = r } end, 30)
pump(function() return got end)
T.ok(got and got.ok == false and tostring(got.r):find("deu ruim", 1, true), "erro do filho volta como erro")

got = nil
local ffi = require("ffi")
Bg.run("caiu", function() ffi.C._exit(3) end, function(ok, r) got = { ok = ok, r = r } end, 30)
pump(function() return got end)
T.ok(got and got.ok == false and tostring(got.r):find("sem resposta", 1, true), "filho que cai: sem resposta, sem travar")

got = nil
Bg.run("lento", function() U.sleep(3000); return {} end, function(ok, r) got = { ok = ok, r = r } end, 0.5)
local t0 = os.time()
pump(function() return got end)
T.ok(got and got.ok == false and got.r == "tempo esgotado", "passou do tempo: encerrado")
T.ok(os.time() - t0 <= 2, "sem esperar o filho")
T.ok(next(Bg.running) == nil, "nada sobrando em execução")

T.suite("5.9: calendários baixados no processo separado")
local orig_dl = CalendarStore.downloadAll
local cache = TESTDIR .. "/bg-cal.ics"
os.remove(cache)
CalendarStore.downloadAll = function(_, urls)
    local f = io.open(cache, "w"); f:write("BEGIN:VCALENDAR\nEND:VCALENDAR\n"); f:close()
    SHARED_MARK = "baixou no filho" -- luacheck: ignore
    -- um ajuste gravado lá dentro não vai para o arquivo: volta com o resultado
    plug:setSetting("bg_test_child", "veio do filho")
    HttpClient.markDown("timeout")
    return 1, urls[1]:find("ruim") and { "Agenda X: HTTP 404" } or {}
end
local real_urls = plug.calendarUrls
plug.calendarUrls = function() return { "https://exemplo.invalido/a.ics", "https://exemplo.invalido/ruim.ics" } end
local real_set = Main.setSetting
HttpClient.markUp()
plug:setSetting("last_fetch", nil)
plug:setSetting("bg_test_child", nil)
local forks0 = U.forks
local finished = false
plug:download(true, "agenda", false, function() finished = true end)
T.ok(pump(function() return finished end, 2000), "atualização terminou")
T.eq(U.forks - forks0, 1, "um processo por etapa (a 2ª não tentou: rede marcada como ruim)")
T.ok(io.open(cache, "r") ~= nil, "o arquivo gravado pelo filho está lá")
T.eq(SHARED_MARK, nil, "a memória do KOReader não foi mexida pelo filho") -- luacheck: ignore
T.eq(Main.setSetting, real_set, "os ajustes do KOReader continuam os de sempre")
T.eq(plug:getSetting("bg_test_child"), "veio do filho", "o ajuste do filho é aplicado aqui")
T.ok(HttpClient.isDown(), "o estado da rede do filho chega aqui")
HttpClient.markUp()
-- rede boa: as duas etapas e o resumo depois da última
CalendarStore.downloadAll = function(_, urls)
    local f = io.open(cache, "w"); f:write("BEGIN:VCALENDAR\nEND:VCALENDAR\n"); f:close()
    if urls[1]:find("ruim") then return 0, { "Agenda X: HTTP 404" } end
    return 1, {}
end
finished = false
forks0 = U.forks
local logged = {}
local Log = require("repouso_log")
local real_add = Log.add
Log.add = function(level, ...) logged[#logged + 1] = table.concat({ tostring(level), ... }, " "); return real_add(level, ...) end
plug:download(true, "agenda", false, function() finished = true end)
pump(function() return finished end, 2000)
Log.add = real_add
T.eq(U.forks - forks0, 2, "duas etapas, dois processos")
local summary = table.concat(logged, "\n")
T.ok(summary:find("Calendários: 1 de 2 atualizado(s).", 1, true), "o resumo soma o que veio dos dois")
T.ok(summary:find("a página não existe mais: confira o endereço", 1, true), "o erro de um calendário aparece")
T.ok(plug:getSetting("last_fetch") ~= nil, "a hora da última atualização é anotada aqui")

T.suite("5.9: o que continua no KOReader")
plug:setSetting("bg_downloads", false)
finished = false
forks0 = U.forks
plug:download(true, "agenda", false, function() finished = true end)
pump(function() return finished end)
T.eq(U.forks - forks0, 0, "desligado no menu: do jeito de antes")
plug:setSetting("bg_downloads", nil)
-- 6.0: tarefas com mudanças na fila: também no processo separado; o que
-- foi posto na fila durante o envio continua lá
local real_conf, real_src = plug.mindwtrConfigured, plug.mindwtrSource
local Mw = require("repouso_mindwtr")
local real_fetch = Mw.fetch
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://exemplo.invalido/dav", "u", "p" end
plug.calendarUrls = function() return {} end
Mw.fetch = function() return true, 3 end
local A = { op = "complete", id = "a", at = 100 }
local B = { op = "postpone", id = "b", at = 200 }
plug:setSetting("mindwtr_queue", { A })
local real_flush = plug.flushMindwtrQueue
plug.flushMindwtrQueue = function(p)
    -- no filho: envia a única mudança da fila (demora um pouco)
    U.sleep(300)
    p:setSetting("mindwtr_queue", nil)
    Main.diag.mindwtr_queue = "fila do Mindwtr: 1 enviada(s)"
    return 1
end
finished = false
forks0 = U.forks
plug:download(true, "agenda", false, function() finished = true end)
T.eq(U.forks - forks0, 1, "fila do Mindwtr com mudanças: no processo separado")
T.ok(Main._mw_flushing, "enquanto isso, o KOReader não começa outro envio")
-- a pessoa marca outra tarefa durante o envio
plug:setSetting("mindwtr_queue", { A, B })
pump(function() return finished end)
local q = plug:getSetting("mindwtr_queue")
T.eq(type(q) == "table" and #q or 0, 1, "sai da fila só o que foi enviado")
T.eq(q and q[1] and q[1].id, "b", "a mudança feita durante o envio continua na fila")
T.ok(plug:getSetting("mindwtr_last") ~= nil, "e a hora das tarefas é anotada")
T.eq(Main.diag.mindwtr_queue, "fila do Mindwtr: 1 enviada(s)", "o diagnóstico do filho volta")
T.eq(Main._mw_flushing, nil, "envio terminado")
plug.flushMindwtrQueue = function() return 0 end
plug:setSetting("mindwtr_queue", nil)
plug:setSetting("mindwtr_last", nil)
finished = false
forks0 = U.forks
plug:download(true, "agenda", false, function() finished = true end)
pump(function() return finished end)
T.eq(U.forks - forks0, 1, "fila vazia: as tarefas no processo separado")
T.ok(plug:getSetting("mindwtr_last") ~= nil, "a hora das tarefas volta do filho")

T.suite("6.0: notícias no processo separado")
local real_nc, real_nf, real_fn, real_pf = plug.newsConfigured, plug.newsFeeds, plug.fetchNews, plug.prefetchNews
plug.newsConfigured = function() return true end
plug.newsFeeds = function() return { { url = "https://a.invalido/rss" }, { url = "https://b.invalido/rss" } } end
plug.fetchNews = function(p)
    U.sleep(100)
    p:setSoft("news_last", 12345) -- 7.3: como o fetchNews de verdade
    return "Notícias: 2 novas.", nil
end
local prefetched = false
plug.prefetchNews = function() prefetched = true end
finished = false
forks0 = U.forks
plug:download(false, false, false, function() finished = true end, true)
T.eq(U.forks - forks0, 1, "atualizar notícias: no processo separado")
T.ok(Main._news_running, "enquanto isso, a atualização automática não começa outra")
pump(function() return finished end)
T.eq(plug:getSetting("news_last"), 12345, "o ajuste do filho volta")
T.eq(Main._news_running, nil, "terminado")
finished = false
plug:download(true, false, false, function() finished = true end, true)
pump(function() return finished end)
for _ = 1, 10 do S.runScheduled() end
T.ok(prefetched, "automático: depois baixa o texto completo aos poucos (aqui no KOReader)")
plug.newsConfigured, plug.newsFeeds, plug.fetchNews, plug.prefetchNews = real_nc, real_nf, real_fn, real_pf

T.suite("5.9: cancelar a etapa em andamento")
Mw.fetch = function() U.sleep(3000); return true, 1 end
finished = false
plug:download(false, "agenda", false, function() finished = true end)
S.runScheduled()
local msg
for i = #S.shown, 1, -1 do
    local w = S.shown[i]
    if type(w) == "table" and w.dismiss_callback and tostring(w.text or ""):find("Toque para cancelar", 1, true) then msg = w; break end
end
T.ok(msg ~= nil, "a mensagem da etapa aparece")
if msg then msg.dismiss_callback() end
local t1 = os.time()
pump(function() return finished end)
T.ok(finished and os.time() - t1 <= 2, "o toque cancela na hora, sem esperar a rede")
T.ok(next(Bg.running) == nil, "o processo foi encerrado")

plug.mindwtrConfigured, plug.mindwtrSource, plug.flushMindwtrQueue = real_conf, real_src, real_flush
Mw.fetch = real_fetch
plug.calendarUrls = real_urls
CalendarStore.downloadAll = orig_dl
os.remove(cache)
HttpClient.markUp()
package.loaded["ffi/util"] = nil
