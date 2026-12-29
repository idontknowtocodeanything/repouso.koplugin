-- 7.24: what the code audit found: background network, saves,
-- the "current" weather, cut texts and clocks that would stay on.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local UIManager = require("ui/uimanager")
local Bg = require("repouso_bg")
local Http = require("repouso_http")

local net = true
package.loaded["ui/network/manager"] = { isConnected = function() return net end, isWifiOn = function() return net end,
    runWhenOnline = function() error("ligaria o Wi-Fi") end }
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
Dashboard.current = plug
local function drain(n)
    for _ = 1, n or 6 do Dashboard.busy_until = 0; S.runScheduled() end
end
drain()
plug:setSetting("update_check", false)
plug:setSetting("ics_urls", { "https://exemplo.org/a.ics", "https://exemplo.org/b.ics" })

-- the separate process, fake: keeps the request until `answer`
local real = { run = Bg.run, available = Bg.available, get = Http.get }
local jobs, avail = {}, true
Bg.available = function() return avail end
Bg.run = function(name, _, done)
    if not avail then return nil end
    jobs[#jobs + 1] = { name = name, done = done }
    return { cancel = function() end }
end
local here = 0
Http.get = function() here = here + 1; return nil, "timeout" end
local function answer(r) table.remove(jobs, 1).done(true, r or { lines = {}, cal_ok = 1 }) end
-- answers everything that comes, until the end
local function finishAll()
    for _ = 1, 20 do if jobs[1] then answer() end; drain(3) end
end

T.suite("7.24: uma atualização automática por vez")
do
    plug:setSetting("last_fetch", os.time() - 5 * 86400)
    local ended = {}
    plug:autoRefresh(function() ended[#ended + 1] = "a" end)
    plug:autoRefresh(function() ended[#ended + 1] = "b" end)
    plug:autoRefresh()
    T.eq(#jobs, 1, "acordar e o Wi-Fi conectar: um processo só")
    T.eq(Dashboard._downloads, 1, "uma na conta")
    T.eq(#ended, 0, "ninguém é avisado antes do fim")
    finishAll()
    T.eq(table.concat(ended), "ab", "no fim, os dois são avisados")
    T.ok(Dashboard._downloads == 0 and Dashboard._full_download == nil, "nada preso")
    -- the one the person asked for also counts
    plug:setSetting("last_fetch", os.time() - 5 * 86400)
    plug:download(false, true, true)
    plug:autoRefresh()
    T.eq(#jobs, 1, "com uma pedida em curso, a automática não abre outra")
    finishAll()
    -- vault only or queue only does not hold back the automatic one
    plug:setSetting("last_fetch", os.time() - 5 * 86400)
    plug:download(true, "vault", false)
    T.eq(Dashboard._full_download, nil, "só o cofre: não conta")
end

T.suite("7.24: um erro no meio não prende a conta")
do
    local saved, ended = plug.applyJobResult, 0
    plug.applyJobResult = function() error("quebrou") end
    plug:download(true, true, false, function() ended = ended + 1 end)
    pcall(answer); drain()
    plug.applyJobResult = saved
    finishAll()
    T.eq(ended, 1, "quem pediu é avisado uma vez")
    T.ok(Dashboard._downloads == 0 and Dashboard._full_download == nil, "a conta volta a zero")
end

T.suite("7.24: o painel aberto por cima de um livro atualiza")
do
    local RUI = { instance = { document = {} } }
    package.loaded["apps/reader/readerui"] = RUI
    local function old() plug:setSetting("last_fetch", os.time() - 5 * 86400) end
    -- what KOReader calls while reading: no network
    old()
    plug:autoRefresh(); plug:onResume(); plug:onNetworkConnected(); plug:onPageUpdate()
    drain()
    T.eq(#jobs, 0, "lendo: nenhum pedido (regra da 4.8.2)")
    local function open()
        plug.standby_screen = nil
        plug:showStandby("teste")
        local scr = plug.standby_screen
        drain(4)
        return scr
    end
    local scr = open()
    T.eq(#jobs, 1, "painel aberto com dados velhos: atualiza no processo separado")
    UIManager:close(scr)
    T.eq(plug.standby_screen, nil, "painel fechado")
    answer(); drain()
    T.eq(#jobs, 0, "de volta ao livro: a próxima etapa não começa")
    T.eq(Dashboard._downloads, 0, "e a atualização termina")
    -- what prevents it
    local function none(why, set, undo)
        old(); set()
        local s = open()
        T.eq(#jobs, 0, why)
        UIManager:close(s); undo(); drain()
        jobs = {}
    end
    none("Wi-Fi desligado: nada (e não liga)", function() net = false end, function() net = true end)
    none("sem processo separado: nada", function() avail = false end, function() avail = true end)
    none("processo separado desligado: nada", function() plug:setSetting("bg_downloads", false) end,
        function() plug:setSetting("bg_downloads", nil) end)
    none("modo viagem: nada", function() plug:setSetting("travel_mode", true) end,
        function() plug:setSetting("travel_mode", nil) end)
    none("economia de bateria: nada", function() plug:setSetting("battery_saver", "on") end,
        function() plug:setSetting("battery_saver", nil) end)
    none("dados de há pouco: nada", function() plug:setSetting("last_fetch", os.time() - 60) end, function() end)
    T.eq(here, 0, "nenhum pedido na tela")
    -- closed before the 4 s: does not even ask
    old()
    plug.standby_screen = nil; plug:showStandby("teste"); UIManager:close(plug.standby_screen); drain()
    T.eq(#jobs, 0, "aberto e fechado logo: nada")
    package.loaded["apps/reader/readerui"] = nil
    old()
    scr = open()
    T.eq(#jobs, 0, "sem livro: como antes (ao acordar e a cada 30 min)")
    UIManager:close(scr)
    plug:setSetting("last_fetch", os.time())
end

T.suite("7.24: a procura de versão não para a tela")
do
    local Upd = require("repouso_updater")
    local inst, offer = Upd.installed, Dashboard.offerUpdate
    local offers = {}
    Upd.installed = function() return "7.23" end
    Dashboard.offerUpdate = function(_, v, _, notes) offers[#offers + 1] = v .. "|" .. tostring(notes) end
    local function reset()
        jobs, offers, here = {}, {}, 0
        Dashboard._update_shown, Dashboard._checking_update, Dashboard._update_deferred = nil, nil, nil
        for _, k in ipairs({ "update_available", "update_notified", "last_update_try", "last_update_check" }) do
            plug:setSetting(k, nil)
        end
    end
    plug:setSetting("update_check", true)
    local new = { remote = "9.0", notes = "novo" }
    reset()
    T.ok(plug:notifyUpdateOnOpen(), "ao abrir o painel, procura")
    T.ok(#jobs == 1 and here == 0, "no processo separado; nenhum pedido na tela")
    plug:maybeCheckUpdate()
    T.eq(#jobs, 1, "a procura do dia espera a que já está em curso")
    answer(new)
    T.eq(offers[1], "9.0|novo", "a resposta abre o aviso, com as novidades")
    T.eq(#offers, 1, "um aviso só")
    -- already notified in another session: on opening notifies again; the day's one, no
    reset(); plug:setSetting("update_notified", "9.0")
    plug:maybeCheckUpdate(); answer(new)
    T.eq(#offers, 0, "a do dia não repete")
    reset(); plug:setSetting("update_notified", "9.0")
    plug:maybeCheckUpdate(); plug:notifyUpdateOnOpen(); answer(new)
    T.eq(#offers, 1, "abriu o painel no meio da procura do dia: avisa")
    -- the reply arrived with the book open, locked or with a window
    reset(); plug:notifyUpdateOnOpen()
    package.loaded["apps/reader/readerui"] = { instance = { document = {} } }
    answer(new)
    T.eq(#offers, 0, "livro aberto: não abre por cima")
    T.ok(Dashboard._update_deferred and plug:getSetting("update_available") == "9.0", "fica para quando ele fechar")
    package.loaded["apps/reader/readerui"] = nil
    reset(); plug:notifyUpdateOnOpen(); Dashboard._suspended = true; answer(new); Dashboard._suspended = nil
    T.eq(#offers, 0, "bloqueado: não abre")
    reset(); plug:notifyUpdateOnOpen()
    UIManager.getTopmostVisibleWidget = function() return { name = "janela" } end
    answer(new)
    T.eq(#offers, 0, "com uma janela aberta: espera")
    UIManager.getTopmostVisibleWidget = nil
    drain(1)
    T.eq(#offers, 1, "fechou: avisa")
    reset(); plug:notifyUpdateOnOpen(); table.remove(jobs, 1).done(false, "tempo esgotado")
    T.ok(plug:getSetting("last_update_try") and Dashboard._checking_update == nil, "sem resposta: anota a tentativa")
    reset(); plug:setSetting("battery_saver", "on")
    T.ok(not plug:notifyUpdateOnOpen() and #jobs == 0, "economia de bateria: não procura")
    plug:setSetting("battery_saver", nil)
    -- without the separate process: here, with the short timeout
    reset(); avail = false
    local limit
    local check = Upd.check
    Upd.check = function() limit = Http.default_timeout; return "9.0", nil, nil end
    T.ok(plug:notifyUpdateOnOpen() and #offers == 1, "sem ele, como antes")
    T.eq(limit, Dashboard.AUTO_TIMEOUT, "com o tempo curto")
    Upd.check, avail = check, true
    Upd.installed, Dashboard.offerUpdate = inst, offer
    reset(); plug:setSetting("update_check", false); drain()
end
Bg.run, Bg.available, Http.get = real.run, real.available, real.get

T.suite("7.24: uma gravação por etapa")
do
    local st, n = Dashboard._store(), 0
    local flush = st.flush
    st.flush = function(...) n = n + 1; return flush(...) end
    plug:setSetting("vault_text", "velho")
    plug:setSetting("mindwtr_queue", { { op = "add", id = "1", title = "a", at = 1 }, { op = "add", id = "2", title = "b", at = 2 } })
    n = 0
    plug:applyJobResult({ settings = { mindwtr_last = 1, vault_last = 2, news_last = 3, vault_text = Dashboard.BG_NIL,
        mindwtr_queue = Dashboard.BG_NIL }, queue_before = { { op = "add", id = "1", at = 1 } } }, {})
    T.eq(n, 1, "cinco ajustes, uma gravação")
    T.ok(plug:getSetting("mindwtr_last") == 1 and plug:getSetting("news_last") == 3, "os valores")
    T.eq(plug:getSetting("vault_text"), nil, "o apagado sai")
    local q = plug:getSetting("mindwtr_queue")
    T.ok(#q == 1 and q[1].id == "2", "a mudança feita durante o envio fica na fila")
    n = 0
    plug:applyJobResult({ settings = {} }, {})
    T.eq(n, 0, "sem ajustes: nenhuma")
    st.flush = flush
    plug:setSetting("mindwtr_queue", nil)
end

T.suite("7.24: nenhuma tela mostra o tempo de dias atrás como o de agora")
do
    local Weather = require("repouso_weather")
    local V = require("repouso_view")
    local now = os.time()
    local function data(age)
        local at = now - age
        local d = { fetched_at = at, current = { temp = 33, code = 0 }, hourly = {}, daily = {} }
        local h0 = at - at % 3600
        for i = 0, 47 do d.hourly[i + 1] = { time = h0 + i * 3600, temp = 11, code = 3 } end
        for i = 0, 6 do d.daily[i + 1] = { date = at + i * 86400, tmin = 5, tmax = 15, code = 3 } end
        return d
    end
    local wx
    local load = Weather.load
    Weather.load = function() return Weather.fresh(wx) end
    plug:setSetting("weather_lat", -27.6); plug:setSetting("weather_lon", -48.5); plug:setSetting("weather_city", "Cidade")
    local function texts(w, acc, seen)
        acc, seen = acc or {}, seen or {}
        if type(w) ~= "table" or seen[w] then return table.concat(acc, "|") end
        seen[w] = true
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, c in ipairs(w) do texts(c, acc, seen) end
        return table.concat(acc, "|")
    end
    local shown = 0
    for _, age in ipairs({ 60, 20 * 3600, 3 * 86400 }) do
        wx = data(age)
        for _, m in ipairs(Dashboard.MODES) do
            for _, scr in ipairs({ "lock", "panel" }) do
                plug:applyMode(m.key, nil, scr)
                local s = texts(V.build(plug:buildContext(scr == "lock" and "screensaver" or "standby")))
                local has = s:find("33°", 1, true) ~= nil
                if age == 60 then shown = shown + (has and 1 or 0)
                else T.ok(not has, string.format("%s (%s), %d h depois: sem os 33°", m.key, scr, age / 3600)) end
            end
        end
        local W = require("repouso_panels").showWeather(plug)
        local s = texts(W.pages)
        T.eq(s:find("33°", 1, true) ~= nil, age == 60, "janela Clima, " .. age / 3600 .. " h")
    end
    T.ok(shown >= 6, "recém-baixado, ele aparece (" .. shown .. " telas)")
    Weather.load = load
    plug:applyMode("full")
end

T.suite("7.24: textos cortados sem partir uma letra")
do
    local function whole(s)
        s = s:gsub("[%z\1-\127]", ""):gsub("[\194-\223][\128-\191]", ""):gsub("[\224-\239][\128-\191][\128-\191]", "")
        return s == ""
    end
    local H, X = require("repouso_holidays"), require("repouso_extras")
    for pad = 57, 60 do
        local name = H.parseCustom("01/02 " .. ("x"):rep(pad) .. "ção do bairro")[1][3]
        T.ok(#name <= 60 and #name >= pad and whole(name), "feriado com " .. pad .. " letras antes do acento")
    end
    T.eq(H.parseCustom("01/02 Fundação")[1][3], "Fundação", "o curto fica inteiro")
    local h = X.Highlight.latest({ { text = ("x"):rep(1199) .. "ção", datetime = "2026-01-01 10:00:00", drawer = "lighten" } })
    T.ok(h and #h.text == 1199 and whole(h.text), "o último grifo, com 1.200")
end

T.suite("7.24: o bloqueio já encontra as janelas lidas do disco")
do
    package.loaded["repouso_popup"] = nil
    plug:_warmCaches()
    T.ok(package.loaded["repouso_popup"] ~= nil, "o preparo, acordado, lê o módulo")
end

T.suite("7.24: telas fechadas não deixam relógio ligado")
do
    drain(8)
    T.eq(table.concat(S.pending(), " "), "", "antes, nada na fila")
    local P = require("repouso_panels")
    local function check(name, open)
        local n = #S.shown
        open()
        local waiting = #S.pending()
        for i = #S.shown, n + 1, -1 do UIManager:close(S.shown[i]) end
        T.eq(table.concat(S.pending(), " "), "", name)
        for _ = 1, 8 do Dashboard.busy_until = 0; S.runScheduled() end
        return waiting
    end
    -- the version notice belongs to the plugin, not the screen
    local notice = plug.scheduleUpdateNotice
    plug.scheduleUpdateNotice = function() end
    for _, pg in ipairs({ "today", "week", "tasks", "notes", "news" }) do
        local w = check("painel: " .. pg, function()
            plug.standby_screen = nil
            plug:showStandby("teste", pg)
            plug.standby_screen:onTick()
        end)
        T.ok(w >= 1, "(aberto, ele conta os minutos)")
    end
    plug.scheduleUpdateNotice = notice
    local Stand, Undo = require("repouso_stand"), require("repouso_undo")
    T.ok(check("relógio de mesa", function() Stand.open(plug):onTick() end) >= 1, "(aberto, conta)")
    check("relógio com o foco e a tela piscando", function()
        local s = Stand.open(plug)
        local F = require("repouso_standfocus")
        F.start(s, false); F.blink(s)
    end)
    check("relógio com a faixa Desfazer", function() Undo.inClock(Stand.open(plug), "x", 5, "y", function() end) end)
    check("faixa Desfazer", function() Undo.show(plug, "x", function() end) end)
    check("Sudoku", function() require("repouso_games_ui").open(plug, "sudoku"):changedGame(true) end)
    check("Schulte", function() require("repouso_games_ui").open(plug, "schulte") end)
    check("caderno", function() require("repouso_handnote_ui").open(plug):saveLater() end)
    for _, k in ipairs({ "showWeather", "showAgenda", "showTasks", "showNews", "showBattery", "showReadingWeek", "showStreak" }) do
        check(k, function() P[k](plug) end)
    end
    check("mês", function() P.showMonth(plug, 0) end)
    -- and the plugin itself, on switching screens (reader ↔ library)
    plug:scheduleWarm(5); plug:onPageUpdate()
    plug:onCloseWidget()
    T.eq(table.concat(S.pending(), " "), "", "o plugin fechado não deixa preparo na fila")
end
