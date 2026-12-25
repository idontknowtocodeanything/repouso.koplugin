-- 7.28: o trabalho de depois de acordar, a amostra de bateria, uma abertura do
-- banco por preparo e o preparo que não se refaz sem necessidade.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Safe = require("repouso_safe")
local lfs = require("lfs")
local BA, CS = require("repouso_bookadvisor"), require("repouso_calendarstore")
local Mindwtr, Weather = require("repouso_mindwtr"), require("repouso_weather")
local Extras, Http = require("repouso_extras"), require("repouso_http")
local UIManager = require("ui/uimanager")
local RUI = {}
package.loaded["apps/reader/readerui"] = RUI
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Main.current = plug

-- o relógio
local real_time, now = os.time, nil
local function at(h, m) return real_time{ year = 2026, month = 5, day = 12, hour = h, min = m or 0 } end
os.time = function(x) if x then return real_time(x) end return now end -- luacheck: ignore
now = at(10)

-- os temporizadores: { quando, função }
local timers, sched0, unsched0, next0 = {}, UIManager.scheduleIn, UIManager.unschedule, UIManager.nextTick
UIManager.scheduleIn = function(_, secs, fn) timers[#timers + 1] = { at = now + secs, fn = fn } end
UIManager.nextTick = function(_, fn) timers[#timers + 1] = { at = now, fn = fn } end
UIManager.unschedule = function(_, fn)
    for i = #timers, 1, -1 do if timers[i].fn == fn then table.remove(timers, i) end end
end
local function advance(secs)
    local stop = now + secs
    while true do
        local best
        for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
        if not best then break end
        local t = table.remove(timers, best)
        now = math.max(now, t.at)
        t.fn()
    end
    now = stop
end

-- os dados
local st = Main._store()
local flushes, flush0 = 0, st.flush
st.flush = function(...) flushes = flushes + 1; return flush0(...) end
local dir = plug:icsDir()
CS.ensureDir(dir)
local url = "https://cal.exemplo/ana.ics"
local function ics(title)
    return "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:1\nDTSTART:" .. os.date("!%Y%m%dT%H%M%SZ", at(18))
        .. "\nDTEND:" .. os.date("!%Y%m%dT%H%M%SZ", at(19)) .. "\nSUMMARY:" .. title .. "\nEND:VEVENT\nEND:VCALENDAR\n"
end
Safe.writeFile(CS.cacheFileFor(dir, url), ics("Ensaio do coral"))
Weather.parse = function(_, t) return { fetched_at = t, current = { temp = 20, code = 1 }, daily = {}, hourly = {} } end
Safe.writeFile(Weather.cachePath(dir), "{}")
Safe.writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize({ { focused = true, status = "next", due = "", start = "",
    project = "Horta", title = "Regar a horta", id = "t1" } }, now))
local books = S.dir .. "/books"
local cur = books .. "/Rosa Lima - O farol.epub"
for i, f in ipairs({ cur, books .. "/Rosa Lima - A ilha.epub", books .. "/Beto Reis - O rio.epub" }) do
    S.write(f, "x")
    S.bookinfo[f] = { title = "Livro " .. i, authors = "Rosa Lima", has_cover = true,
        cover_bb = { getWidth = function() return 300 end, getHeight = function() return 450 end, free = function() end } }
end
S.history[1] = { file = cur, time = now - 600 }
S.sidecars[cur] = { percent_finished = 0.4, doc_pages = 300, partial_md5_checksum = "abc123",
    annotations = { { text = "O mar não espera", pos0 = "a" } } }
BA.invalidate()
S.write(S.dir .. "/settings/statistics.sqlite3", "SQLite format 3")
local opens = 0
package.loaded["lua-ljsqlite3/init"] = { open = function()
    opens = opens + 1
    return { rowexec = function() return 900 end, exec = function() return { {}, {} } end, close = function() end }
end }
for k, v in pairs({ screensaver_enabled = true, ics_urls = { url }, weather_lat = -23.5, weather_lon = -46.6,
    mindwtr_url = "https://dav.exemplo/mw/", tasks_source = "mindwtr", lock_handnote = true, daily_goal_min = 20 }) do
    plug:setSetting(k, v)
end
plug:applyMode("full", nil, "panel"); plug:applyMode("full", nil, "lock"); plug:applyMode("smart", nil, "lock")
plug:setSetting("show_stats", true); plug:setSetting("show_week_goal", true)
Main.othersBusy = function() return nil end
Main.quiet_session, Main.low_memory, Main.diag.last_error, Main.diag.lock_misses = nil, nil, nil, nil
local page = 150
local function reading(on)
    plug.ui.document = on and { file = cur, getPageCount = function() return 300 end } or nil
    plug.ui.getCurrentPage = on and function() return page end or nil
    plug.ui.annotation = on and { annotations = { { text = "O mar não espera", datetime = "2026-05-01 10:00:00" } } } or nil
    RUI.instance = on and plug.ui or nil
end

---------------------------------------------------------------------------
T.suite("7.28: depois de acordar, um trabalho só e nunca bloqueado")
local ran = {}
local mocks = { "afterWake", "autoRefresh", "sendLeftover" }
for _, n in ipairs(mocks) do plug[n] = function() ran[#ran + 1] = n .. (Main._suspended and "!" or "") end end
for _ = 1, 3 do plug:onResume(); advance(3); plug:onSuspend(); advance(2) end
advance(120)
T.eq(table.concat(ran, " "), "", "bloqueou antes dos 20 s: nada roda")
plug:onResume(); advance(5); plug:onResume(); advance(60)
T.eq(table.concat(ran, " "), "afterWake autoRefresh sendLeftover", "no próximo acordar, uma vez só")
ran = {}
plug:onResume(); advance(15); Main.markBusy(30); advance(10); plug:onSuspend(); advance(5); plug:onResume(); advance(90)
T.eq(#ran, 3, "esperava a tela parar quando bloqueou: também uma vez só")
ran = {}
Http.down_until = now + 900
plug:onSuspend(); plug:onNetworkConnected(); advance(60)
T.eq(#ran, 0, "o Wi-Fi conectou com o Kindle bloqueado: nada de rede")
T.ok(not Http.isDown(), "mas a falha de antes já não conta")
plug:onResume(); advance(60)
T.eq(#ran, 3, "e vai ao acordar")
for _, n in ipairs(mocks) do plug[n] = nil end
local asked = 0
local quietly, nm = plug.checkQuietly, package.loaded["ui/network/manager"]
package.loaded["ui/network/manager"] = { isConnected = function() return true end, isOnline = function() return true end }
plug.checkQuietly = function() asked = asked + 1 end
plug:setSetting("update_check", true); plug:setSetting("last_update_check", nil); plug:setSetting("last_update_try", nil)
Main._suspended = true; plug:maybeCheckUpdate()
T.eq(asked, 0, "versão nova: não procura bloqueado")
Main._suspended = nil; plug:maybeCheckUpdate()
T.eq(asked, 1, "e procura acordado")
plug.checkQuietly = quietly
plug:setSetting("update_check", false)
package.loaded["ui/network/manager"] = nm
local warmed = 0
plug.warmCaches = function() warmed = warmed + 1 end
Main.scheduleWarmAny(3); Main._suspended = true; advance(10)
T.eq(warmed, 0, "fechou o livro e bloqueou: o preparo não roda bloqueado")
Main._suspended = nil; plug:onResume(); advance(30)
T.eq(warmed, 1, "e roda ao acordar")
plug.warmCaches = nil

---------------------------------------------------------------------------
T.suite("7.28: a bateria chega ao arquivo")
local list = { { 1000, 80 } }
local got = Main.addBatterySample(list, 1000 + 7200, 78, false)
T.ok(#got == 2 and #list == 1, "a lista de antes não muda")
local Device = require("device")
local power, cap = Device.getPowerDevice, 70
Device.getPowerDevice = function() return { getCapacity = function() return cap end, isCharging = function() return false end } end
advance(1000)
plug:setSetting("battery_log", { { now - 7200, 80 } })
flushes = 0
local rev = Main.settings_rev
plug:recordBattery(now)
T.eq(Main.settings_rev, rev, "nem conta como ajuste mudado")
T.eq(#plug:getSetting("battery_log"), 2, "a amostra entra")
T.eq(flushes, 0, "sem gravar na hora")
advance(Main.SOFT_DELAY + 1)
T.eq(flushes, 1, "e vai para o disco minutos depois")
plug:recordBattery(now); advance(Main.SOFT_DELAY + 1)
T.eq(flushes, 1, "sem amostra nova, nada é gravado")
plug:setSetting("battery_panel", nil)
flushes = 0
rev = Main.settings_rev
Main._panel_open = { t = now - 600, cap = 72, charging = false }
plug:panelBattery("suspend"); T.eq(plug:getSetting("battery_panel"), nil, "bloqueando, nada")
Main._panel_open = { t = now - 300, cap = 71, charging = false }
plug:panelBattery("suspend") -- bloqueou de novo antes de somar
plug:afterWake(now)
local acc = plug:getSetting("battery_panel")
T.ok(acc and acc.n == 2 and acc.secs == 900, "as duas medidas são somadas ao acordar")
T.eq(Main.settings_rev, rev, "o painel não redesenha a tela toda por isso")
advance(Main.SOFT_DELAY + 1)
T.eq(flushes, 1, "uma gravação só")
plug:recordBattery(now + 7200); Main._suspended = true; flushes = 0; advance(Main.SOFT_DELAY + 1)
T.eq(flushes, 0, "bloqueado: espera")
Main._suspended = nil; advance(61)
T.eq(flushes, 1, "acordou: grava")
Device.getPowerDevice = power

---------------------------------------------------------------------------
T.suite("7.28: o banco de estatísticas abre uma vez por preparo")
local function prep() opens = 0; Main._week_cache = nil; plug._stats_cache = nil; plug:_warmCaches(); return opens end
for _, on in ipairs({ false, true }) do
    reading(on)
    for _, shown in ipairs({ false, true }) do
        plug:setHiddenIn("screensaver", "stats", not shown)
        advance(1200)
        local ok = prep() == 1
        T.ok(ok, (on and "lendo" or "biblioteca") .. (shown and ", com" or ", sem") .. " estatísticas na tela: " .. opens)
    end
end
local Stats = Extras.Stats
local c = Stats._cache
T.ok(c and #c.week_secs == 7, "a semana vem junto")
c.week_secs = { 60, 0, 120, 0, 0, 1800, 900 }
T.eq(Stats.weekTotal(now), 2880, "a soma dos 7 dias")
T.eq(Stats.weekTotal(now + 601), nil, "velha: não serve")
Main._week_cache = nil
T.eq(plug:weekGoal(now).secs, 2880, "a meta da semana usa a soma")
c.left_secs, c.book_secs = 5, 6
local plain = Stats.get({})
T.ok(plain.left_secs == nil and plain.book_secs == nil and plain.today_secs == c.today_secs and c.left_secs == 5,
    "sem livro pedido: os números do livro não vão junto")

---------------------------------------------------------------------------
T.suite("7.28: acordar só para ver a hora não refaz o preparo")
local runs, real_warm = 0, Main._warmCaches
plug._warmCaches = function(...) runs = runs + 1; return real_warm(...) end
plug.afterWake, plug.autoRefresh, plug.sendLeftover = function() end, function() end, function() end
local function wake() runs = 0; plug:onSuspend(); advance(5); plug:onResume(); advance(40); return runs end
--- Um preparo novo, numa hora cheia de folga.
local function fresh(h, m)
    now, timers, Main.busy_until, Main._soft_fn = at(h or 10, m or 5), {}, 0, nil -- (o relógio pode voltar)
    plug:scheduleWarm(1); advance(30)
end
local function check(label, change, undo)
    fresh()
    T.eq(wake(), 0, label .. ": antes, nada a refazer")
    change()
    T.eq(wake(), 1, label .. ": prepara")
    if undo then undo() end
end
-- uma nota à mão, para a data da pasta
lfs.mkdir(dir .. "/maos")
for _, on in ipairs({ false, true }) do
    reading(on)
    fresh()
    T.ok(Main._prep ~= nil, "preparo anotado" .. (on and ", lendo" or ""))
    T.eq(wake(), 0, "nada mudou")
    T.eq(wake(), 0, "de novo")
    now = now + 600
    T.eq(wake(), 1, "10 min depois")
end
reading(false)
check("ajuste mudado", function() plug:setSetting("show_location", not plug:getSetting("show_location")) end)
check("tarefa feita", function() require("repouso_mwqueue").push(plug, "complete", "t1", "Regar a horta", now) end,
    function() plug:setSetting("mindwtr_queue", nil) end)
check("agenda nova", function() Safe.writeFile(CS.cacheFileFor(dir, url), ics("Ensaio geral")) end)
check("arquivo do processo separado", function() lfs.touch(CS.cacheDir(dir), now + 7, now + 7) end)
check("desenho novo", function() lfs.touch(dir .. "/maos", now + 9, now + 9) end)
check("memória pedida", function() plug:onMemoryReclaim("soft") end)
check("capas soltas", function() Main.relieveMemory("MemTotal: 512000 kB\nMemAvailable: 9000 kB\n", 25, now) end,
    function() Main._relieved_at, Main.low_memory = nil, nil end)
check("agenda fora da memória", function() CS.invalidate() end)
check("modo seguro", function() Main:setSoft("safe_screensaver", "montando") end,
    function() Main:setSoft("safe_screensaver", nil) end)
check("faltou algo no bloqueio", function() Main.diag.lock_misses = { "clima" } end, function() Main.diag.lock_misses = nil end)
check("um erro", function() Main.diag.last_error = "teste" end, function() Main.diag.last_error = nil end)
check("livro terminado", function() S.sidecars[cur].summary = { status = "complete" } end,
    function() S.sidecars[cur].summary = nil end)
check("abriu o livro", function() reading(true) end, function() reading(false) end)
for _, h in ipairs({ 19, 23 }) do
    fresh(h, 58); advance(85)
    T.eq(wake(), 1, h == 19 and "passou das 20 h" or "passou da meia-noite")
end
reading(true)
check("página virada", function() page = page + 1 end)
check("grifo novo", function() table.insert(plug.ui.annotation.annotations, { text = "A luz gira", datetime = "2026-05-12 10:00:00" }) end)
check("sem a capa do livro", function() Main._lock_cover = nil; plug.scheduleLockCover = function() end end,
    function() plug.scheduleLockCover = nil end)
reading(false)
plug:setSetting("tasks_source", "tasknotes"); plug:setSetting("obsidian_vault", S.dir .. "/cofre")
fresh(); T.eq(wake(), 1, "tarefas do cofre: sempre prepara")
plug:setSetting("tasks_source", "mindwtr"); plug:setSetting("obsidian_vault", nil)

-- um compromisso que chega perto: a Automática muda, com tudo já na memória
fresh(14, 56)
T.eq(plug:autoLockKey(now), "full", "às 14:56, o Dia")
fresh(15, 1); T.eq(wake(), 0, "nada a refazer")
Safe.locking, Safe.lock_misses = true, nil
local ctx = plug:buildContext("screensaver")
Safe.locking = false
T.ok(ctx.template == "minimal" and Safe.lock_misses == nil, "às 15 h, o Compromisso, sem ler nada")

-- o que a conferência custa e o que ela não toca
fresh()
local open0, attr0, BIM = io.open, lfs.attributes, require("bookinfomanager")
local bim0, n = BIM.getBookInfo, { open = 0, stat = 0, cover = 0 }
io.open = function(...) n.open = n.open + 1; return open0(...) end -- luacheck: ignore
lfs.attributes = function(...) n.stat = n.stat + 1; return attr0(...) end
BIM.getBookInfo = function(...) n.cover = n.cover + 1; return bim0(...) end
opens = 0
local why = { Main.diag.auto_lock, Main.diag.auto_at }
T.ok(plug:prepStillGood(now), "serve")
io.open, lfs.attributes, BIM.getBookInfo = open0, attr0, bim0 -- luacheck: ignore
T.ok(n.open == 0 and n.cover == 0 and opens == 0 and n.stat <= 8, "sem abrir arquivo, capa nem banco: " .. n.stat .. " datas")
T.ok(not Safe.locking and Safe.lock_misses == nil and plug._auto_key == nil, "nada fica preso")
T.ok(why[1] == Main.diag.auto_lock and why[2] == Main.diag.auto_at, "o Diagnóstico guarda o último bloqueio")
local turned = 0
plug.rotateQuote = function() turned = turned + 1 end
T.ok(wake() == 0 and turned == 1, "o grifo em rodízio anda mesmo assim")
plug.rotateQuote = nil
Main._prep.sign = nil
T.eq(wake(), 1, "sem o que comparar: prepara")
plug.lockSnapshotContext = function() error("teste") end
fresh(); T.eq(Main._prep, nil, "o preparo falhou: não vale para depois")
T.eq(Safe.locking, false, "e nada fica preso")
plug.lockSnapshotContext = nil

UIManager.scheduleIn, UIManager.unschedule, UIManager.nextTick = sched0, unsched0, next0
st.flush = flush0
os.time = real_time -- luacheck: ignore
