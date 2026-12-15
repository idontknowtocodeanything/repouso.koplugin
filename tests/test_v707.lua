-- 7.0.7: bateria e rede. A simulação de vários dias achou gravações no disco
-- durante o bloqueio, downloads automáticos que seguiam depois de o Wi-Fi
-- cair e tentativas repetidas com a rede ruim. Aqui, cada correção.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local HttpClient = require("repouso_http")
local Safe = require("repouso_safe")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

---------------------------------------------------------------------------
-- espera crescente depois de várias quedas da rede
local saved = HttpClient.state()
HttpClient.bad_streak, HttpClient.bad_at = nil, nil
local t0 = 1800000000
T.ok(not HttpClient.backoff(t0), "sem quedas: não espera")
HttpClient.bad_streak, HttpClient.bad_at = 1, t0
T.ok(not HttpClient.backoff(t0 + 10), "uma queda só: o disjuntor de sempre basta")
HttpClient.bad_streak = 2
T.ok(HttpClient.backoff(t0 + 899), "2 quedas: espera 15 min")
T.ok(not HttpClient.backoff(t0 + 900), "e passa depois dos 15 min")
HttpClient.bad_streak = 3
T.ok(HttpClient.backoff(t0 + 1799), "3 quedas: 30 min")
T.ok(not HttpClient.backoff(t0 + 1800), "e passa depois")
HttpClient.bad_streak = 20
T.ok(HttpClient.backoff(t0 + 7199), "muitas quedas: até 2 h")
T.ok(not HttpClient.backoff(t0 + 7200), "nunca mais de 2 h")
HttpClient.bad_streak, HttpClient.bad_at = nil, nil
HttpClient.down_until = nil
for i = 1, 3 do
    HttpClient.fail_streak = 99
    HttpClient.markDown("timeout", t0 + i * 1000)
    HttpClient.down_until = nil
end
T.ok((HttpClient.bad_streak or 0) >= 2, "as quedas em seguida são contadas")
local st = HttpClient.state()
T.ok(st.bad_streak ~= nil and st.bad_at ~= nil, "a contagem passa de um processo ao outro")
HttpClient.applyState(saved)
HttpClient.bad_streak, HttpClient.bad_at = nil, nil

-- a atualização automática respeita a espera
local refreshed = 0
local old_download = plug.download
plug.download = function() refreshed = refreshed + 1 end
HttpClient.bad_streak, HttpClient.bad_at = 4, os.time()
local done = false
plug:autoRefresh(function() done = true end)
T.eq(refreshed, 0, "com a espera valendo, não baixa nada")
T.ok(done, "e avisa que terminou")
HttpClient.bad_streak, HttpClient.bad_at = nil, nil
plug.download = old_download

---------------------------------------------------------------------------
-- Wi-Fi desconectado segundo o KOReader
local NM_KEY = "ui/network/manager"
local old_nm = package.loaded[NM_KEY]
package.loaded[NM_KEY] = nil
T.ok(not Dashboard.offline() or old_nm ~= nil, "sem o gerenciador de rede: não se presume desconectado")
package.loaded[NM_KEY] = { isConnected = function() return nil end }
T.ok(not Dashboard.offline(), "resposta vaga: não se presume desconectado")
package.loaded[NM_KEY] = { isConnected = function() error("quebrou") end }
T.ok(not Dashboard.offline(), "erro no gerenciador: segue")
package.loaded[NM_KEY] = { isConnected = function() return false end }
T.ok(Dashboard.offline(), "desconectado de fato")

-- notícias em segundo plano param quando o Wi-Fi cai no meio
local RSS = require("repouso_rss")
local old_fetch, old_feeds = RSS.fetch, plug.newsFeeds
local ran = 0
RSS.fetch = function(_, feeds, _, _, schedule, _)
    for _ = 1, #feeds do schedule(function() ran = ran + 1 end) end
end
plug.newsFeeds = function() return { { url = "https://exemplo.org/a.xml" }, { url = "https://exemplo.org/b.xml" } } end
plug:setSetting("news_last", 123)
Dashboard._news_running = nil
plug:fetchNewsInBackground()
S.runScheduled()
T.eq(ran, 0, "sem Wi-Fi: nenhum feed pedido")
T.ok(not Dashboard._news_running, "e a fila fica livre")
T.eq(plug:getSetting("news_last"), 123, "a hora da última busca volta (tenta de novo depois)")
package.loaded[NM_KEY] = { isConnected = function() return true end }
Dashboard._suspended = true
plug:fetchNewsInBackground()
S.runScheduled()
T.eq(ran, 0, "bloqueado: também para")
Dashboard._suspended = nil
plug:fetchNewsInBackground()
S.runScheduled()
T.ok(ran >= 1, "acordado e com Wi-Fi: busca")
Dashboard._news_running = nil
RSS.fetch, plug.newsFeeds = old_fetch, old_feeds
package.loaded[NM_KEY] = old_nm

---------------------------------------------------------------------------
-- agendas novas não são gravadas durante o bloqueio
plug:setSetting("known_calendars", { Casa = true })
local writes = 0
local old_set = plug.setSetting
plug.setSetting = function(self, k, ...) if k == "known_calendars" then writes = writes + 1 end return old_set(self, k, ...) end
Safe.locking = true
plug:filterCalendars({ { calendar = "Trabalho", title = "x" } }, os.time())
Safe.locking = false
T.eq(writes, 0, "bloqueado: nada gravado")
plug:filterCalendars({ { calendar = "Lazer", title = "x" } }, os.time())
T.eq(writes, 1, "acordado: gravado")
plug.setSetting = old_set
