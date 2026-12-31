-- 7.34.2: battery: Wi-Fi that Repouso turned on goes off, the desk clock with the saver,
-- three measures since the last recharge and Kindle restarts.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local UIManager = require("ui/uimanager")
local Wifi, Bg = require("repouso_wifi"), require("repouso_bg")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
S.runScheduled()
local KEYS = { "battery_saver", "battery_panel", "battery_usage", "battery_log" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local keep = { nm = package.loaded["ui/network/manager"], at = UIManager.scheduleIn, tick = UIManager.nextTick, un = UIManager.unschedule,
    grs = G_reader_settings, boot = Dashboard.BOOT_ID, up = Dashboard.UPTIME }

-- a clock and a queue of our own
local clock, queue = 0, {}
UIManager.scheduleIn = function(_, secs, f, ...) queue[#queue + 1] = { at = clock + secs, f = f, a = { ... } } end
UIManager.nextTick = function(_, f) UIManager:scheduleIn(0, f) end
UIManager.unschedule = function(_, f) for i = #queue, 1, -1 do if queue[i].f == f then table.remove(queue, i) end end end
local function pass(secs)
    local stop = clock + secs
    while true do
        local best
        for i, q in ipairs(queue) do if q.at <= stop and (not best or q.at < queue[best].at) then best = i end end
        if not best then break end
        local q = table.remove(queue, best)
        clock = math.max(clock, q.at); q.f(unpack(q.a))
    end
    clock = stop
end

-- KOReader's NetworkMgr on the Kindle, as far as it matters: events, connection check, turning off
local on, connects, flags, calls, action = false, true, {}, {}, "turn_on"
_G.G_reader_settings = setmetatable({ makeFalse = function(_, k) flags[k] = false end, makeTrue = function(_, k) flags[k] = true end }, { __index = keep.grs })
local function event(name) if plug["on" .. name] then plug["on" .. name](plug) end end
local NM = { isWifiOn = function() return on end, isConnected = function(s) return on and not s.pending_connection end }
function NM:turnOffWifi(cb) calls[#calls + 1] = "off"; on = false; if cb then UIManager:scheduleIn(2, cb) end end
function NM:disableWifi()
    calls[#calls + 1] = "disable"; self.pending_connection = false
    self:turnOffWifi(function() event("NetworkDisconnected") end)
end
function NM:setWifiState(v) self.state = v end
function NM:enableWifi(cb)
    if self.pending_connection then return end
    event("NetworkConnecting")
    self.pending_connection, on = true, true
    UIManager:scheduleIn(4, function()
        if not on or not self.pending_connection then return end
        if not connects then self.pending_connection = false; self.wifi_was_on = false; return self:turnOffWifi() end
        self.wifi_was_on, flags.wifi_was_on = true, true
        event("NetworkConnected")
        if cb then cb() end
        self.pending_connection = false
    end)
end
function NM:runWhenOnline(cb)
    if self:isConnected() then return cb() end
    if action == "turn_on" then self:enableWifi(cb)
    else UIManager:show({ ok_callback = function() UIManager:nextTick(function() self:enableWifi(cb) end) end }) end
end
function NM:unscheduleConnectivityCheck() self.unscheduled = true end
package.loaded["ui/network/manager"] = NM
local auto = Dashboard.autoRefresh
Dashboard.autoRefresh = function() end
local function start(state)
    Wifi.drop(); queue, calls, flags = {}, {}, {}; on, connects, action = state or false, true, "turn_on"
    NM.pending_connection, NM.wifi_was_on = false, false; Dashboard._downloads, Dashboard._suspended = 0, nil
end
local function offs() local n = 0; for _, c in ipairs(calls) do if c == "off" then n = n + 1 end end; return n end
local ran = 0
local function run() ran = ran + 1 end

T.suite("7.34.2: o Wi-Fi que o Repouso ligou é desligado")
plug:setSetting("battery_saver", "off")
start(); Wifi.run("teste", run); pass(5)
T.ok(ran == 1 and on and Wifi.mine, "ligou e baixou")
pass(40)
T.ok(not on and offs() == 1, "sem economia, desliga também")
T.ok(NM.wifi_was_on == false and flags.wifi_was_on == false, "e o KOReader não o religa ao acordar")
start(true); Wifi.run("teste", run); pass(600)
T.ok(on and #calls == 0, "já ligado pela pessoa: não mexe")

T.suite("7.34.2: a pessoa ou outro plugin também o quer")
start(); Wifi.run("teste", function() Dashboard._downloads = 1 end); pass(5)
event("InfoWifiOn"); Dashboard._downloads = 0; pass(600)
T.ok(on, "a pessoa pediu Wi-Fi durante o download: fica ligado")
start(); Wifi.run("teste", run); pass(5); NM:disableWifi(); pass(1); NM:enableWifi(); pass(600)
T.ok(on, "desligou e ligou no meio: agora é dela")
start(); Wifi.run("teste", function() Dashboard._downloads = 1 end); pass(5); event("NetworkConnecting"); Dashboard._downloads = 0; pass(600)
T.ok(on, "outro plugin pediu a rede: fica")
start(); action = "prompt"; Wifi.run("teste", run); pass(60); NM:enableWifi(); pass(600)
T.ok(on, "recusou o pedido do Repouso e ligou depois: é dela")
do
    start()
    local io_open, sent = io.open, 0
    NM.getNetworkInterfaceName = function() return "wlan0" end
    io.open = function(p, ...) -- luacheck: ignore
        if tostring(p):find("tx_packets", 1, true) then return { read = function() return sent end, close = function() end } end
        return io_open(p, ...)
    end
    Wifi.run("teste", run); pass(5)
    for _ = 1, 30 do sent = sent + 200; pass(5) end
    T.ok(on, "outro plugin baixando: espera")
    pass(20)
    T.ok(not on, "calou-se: desliga")
    io.open, NM.getNetworkInterfaceName = io_open, nil -- luacheck: ignore
end
start(); UIManager._window_stack = { { widget = { needs_wifi = true } } }
Wifi.run("teste", run); pass(300)
T.ok(on, "escolhendo a pasta no servidor: espera")
UIManager._window_stack = {}; pass(10)
T.ok(not on, "janela fechada: desliga")

T.suite("7.34.2: dois downloads, falha, bloqueio e reinício")
start(); Wifi.run("um", function() Dashboard._downloads = Dashboard._downloads + 1 end); pass(5)
Wifi.run("dois", function() Dashboard._downloads = Dashboard._downloads + 1 end)
T.eq(Dashboard._downloads, 2, "os dois baixam")
Dashboard._downloads = 1; pass(300)
T.ok(on, "um acabou, o outro ainda baixa")
Dashboard._downloads = 0; pass(10)
T.ok(not on and offs() == 1, "acabaram os dois: desliga uma vez")
start(); connects = false; ran = 0; Wifi.run("teste", run); pass(60)
T.ok(not on and ran == 0 and not Wifi.mine, "sem rede: o KOReader desliga")
connects = true; NM:enableWifi(); pass(600)
T.ok(on, "e o que a pessoa liga depois é dela")
do
    start(); local stopped
    Bg.running[7] = { cancel = function(why, later) stopped = why .. " " .. tostring(later); Bg.running[7] = nil end }
    Wifi.run("teste", run); pass(5)
    local io_open, files = io.open, 0
    io.open = function(...) files = files + 1; return io_open(...) end -- luacheck: ignore
    plug:onSuspend()
    io.open = io_open -- luacheck: ignore
    T.ok(not on and calls[1] == "off" and #calls == 1, "bloqueou: desliga na hora, sem avisar os outros plugins")
    T.eq(files, 0, "sem tocar no disco")
    T.ok(NM.wifi_was_on == false and not stopped, "e sem parar nada dentro do bloqueio")
    pass(0)
    T.eq(stopped, "Kindle bloqueado true", "o que baixava para e fica para depois")
    start(true); stopped = nil; Bg.running[7] = { cancel = function() stopped = true end }
    plug:onSuspend(); pass(1)
    T.ok(on and not stopped, "Wi-Fi da pessoa: o bloqueio não mexe nem nele nem no download")
    Bg.running[7] = nil
    start(); Wifi.run("teste", run); pass(1); plug:onSuspend(); pass(60)
    T.ok(not on, "bloqueou ainda conectando: desliga")
end

T.suite("7.34.2: a pergunta do KOReader, a conexão no meio e avisos atrasados")
local function ask(fn) action = "prompt"; Wifi.run("teste", fn or run); return S.shown[#S.shown].ok_callback end
local show0 = UIManager.show
start(); local yes = ask(); yes(); pass(1); plug:onSuspend()
T.ok(not on and not NM.pending_connection, "aceitou e bloqueou conectando: desliga")
start(); yes = ask(); yes(); plug:onSuspend(); pass(60)
T.ok(not on, "bloqueou entre aceitar e conectar: desliga")
start(); yes = ask(); plug:onSuspend(); pass(5); Dashboard._suspended = nil; ran = 0; yes(); pass(5)
T.ok(on and ran == 1 and Wifi.mine, "bloqueou antes de responder; aceitou ao acordar: baixa")
pass(60)
T.ok(not on, "e desliga")
start(); ask(); NM:enableWifi(); pass(1); plug:onSuspend(); pass(60)
T.ok(on, "a pessoa ligou por fora com a pergunta aberta, e bloqueou: fica")
start(); yes = ask(); NM:enableWifi(); pass(5); yes(); pass(600)
T.ok(on, "e aceitar a pergunta depois não o torna nosso")
T.eq(UIManager.show, show0, "a janela do KOReader só é olhada durante o pedido")
start(); NM.unscheduled = nil; Wifi.run("teste", run); pass(1); plug:onSuspend()
T.ok(NM.unscheduled and NM.pending_connection == false, "bloqueou conectando: o KOReader não fica 45 s esperando")
start(); local aborted = 0
NM._abortWifiConnection = function(self) aborted = aborted + 1; self.pending_connection, self.wifi_was_on = false, false end
NM.wifi_was_on = true; Wifi.run("teste", run); pass(1); plug:onSuspend()
T.ok(aborted == 1 and NM.wifi_was_on and flags.wifi_was_on and not on, "a tentativa em segundo plano do WifiIndicator também para, e a sua escolha fica guardada")
NM._abortWifiConnection = nil
start(); NM.unscheduled = nil; NM:enableWifi(); pass(1); plug:onSuspend()
T.ok(on and NM.pending_connection and not NM.unscheduled, "conexão da pessoa: nada é cancelado")
start(); connects = false; Wifi.run("teste", run); pass(60); connects = true; NM:enableWifi(); pass(1); plug:onSuspend(); pass(1)
T.ok(on, "a nossa falhou, a pessoa ligou e bloqueou logo: fica")
start(); Wifi.run("teste", run); pass(1); event("InfoWifiOn"); pass(600)
T.ok(on, "a pessoa pediu enquanto o nosso conectava: é dela")
start(); Wifi.run("teste", run); pass(5); NM:disableWifi(); Wifi.run("teste", run); pass(1); event("InfoWifiOn"); pass(600)
T.ok(on, "a pessoa desligou, o Repouso pediu de novo e ela também: é dela")
start(); Wifi.run("teste", function() Dashboard._downloads = 1 end); pass(5); event("NetworkDisconnected")
T.ok(Wifi.mine, "aviso atrasado, com o Wi-Fi ligado: continua nosso")
on = false; event("NetworkDisconnected")
T.ok(not Wifi.mine, "caiu mesmo: não é mais")

T.suite("7.34.2: bloqueado, nenhuma janela; reiniciar passa por aqui")
do
    local Log, run0, cal = require("repouso_log"), Bg.run, plug.calendarUrls
    local add0, noted = Log.add, nil
    plug.calendarUrls = function() return { "https://exemplo/x.ics" } end
    Log.add = function(_, text) noted = text end
    local offline = Dashboard.offline
    Dashboard.offline = function() return false end
    for _, locked in ipairs({ true, false }) do
        start(true)
        local stop
        Bg.run = function(_, _, done) stop = done; return { cancel = function() end } end
        plug:download(false, true, false, function() end)
        pass(1)
        local before = #S.shown
        Dashboard._suspended = locked or nil
        T.ok(stop, "baixando")
        if stop then stop(false, "Kindle bloqueado", true) end
        pass(1)
        T.eq(#S.shown > before, not locked, locked and "bloqueado: nenhuma janela" or "acordado: o aviso")
        T.ok(noted and noted:find("Kindle bloqueado", 1, true), "e está no log")
    end
    plug.calendarUrls, Log.add, Bg.run, Dashboard.offline = cal, add0, run0, offline
    start(); Wifi.run("teste", run); pass(5)
    local Popup = require("repouso_popup")
    local confirm, again0, seen = Popup.confirm, UIManager.restartKOReader, nil
    Popup.confirm = function(o) o.ok_callback() end
    UIManager.restartKOReader = function() seen = on end
    plug:offerRestart("x")
    T.eq(seen, false, "Reiniciar agora: o Wi-Fi nosso é desligado antes")
    T.eq((Dashboard._usage_now or {}).kind, "exit", "e as medidas gravadas")
    Popup.confirm, UIManager.restartKOReader = confirm, again0
end
Dashboard._usage_now = nil

start(); Wifi.run("teste", run); pass(5)
package.loaded["repouso_wifi"] = nil
local again = require("repouso_wifi") -- a new KOReader, with the Wi-Fi still on
Wifi.unwatch()
again.run("teste", run); pass(600)
T.ok(on and not again.mine and not again.lock() and on, "KOReader reiniciado no meio: não se sabe de quem é, fica ligado")
package.loaded["repouso_wifi"] = Wifi
start(); Wifi.run("teste", run); pass(5); plug:onExit()
T.ok(not on, "saindo do KOReader, desliga antes")

T.suite("7.34.2: ninguém liga o Wi-Fi por fora")
local p = io.popen("grep -l '[.:]runWhen\\(Online\\|Connected\\)' lib/*.lua main.lua bookshelf_modules/*.lua")
T.eq(p:read("*a"), "lib/repouso_wifi.lua\n", "todos os caminhos passam por repouso_wifi"); p:close()

T.suite("7.34.2: a fila não se perde ao bloquear")
do
    local Panels, run0 = require("repouso_panels"), Bg.run
    local push0, pushed = Panels.queuePush, nil
    Panels.queuePush = function(_, q) pushed = q.id; return true end
    Bg.run = function(_, _, done) done(false, "Kindle bloqueado", true); return {} end
    start(true)
    Panels.mindwtrWrite(plug, "concluir", function() end, "ok", "falhou: ", { op = "done", id = "t1", title = "Regar" })
    T.eq(pushed, "t1", "a tarefa concluída volta para a fila")
    Panels.queuePush, Bg.run = push0, run0
end

T.suite("7.34.2: o relógio de mesa com a economia")
do
    local Awake, Share = require("repouso_awake"), require("pluginshare")
    S.battery, S.charging = 80, false
    T.eq((Awake.hold(true)), false, "economia, fora da tomada: deixa bloquear")
    T.eq((Awake.hold(false)), true, "sem economia: como antes")
    S.battery = 10; T.eq((Awake.hold()), false, "menos de 15%: deixa bloquear")
    S.charging = true; T.eq((Awake.hold(true)), true, "na tomada: não bloqueia")
    S.battery, S.charging = 80, false
    local desk = setmetatable({ plugin = plug }, { __index = require("repouso_stand").StandScreen })
    plug:setSetting("battery_saver", "on"); desk:keepAwake()
    T.ok(Share.pause_auto_suspend == false and not desk.awake, "o relógio pergunta pela economia")
    plug:setSetting("battery_saver", "off"); desk:keepAwake()
    T.ok(Share.pause_auto_suspend and desk.awake, "desligada: segura")
    Share.pause_auto_suspend = false
end

T.suite("7.34.2: três medidas desde a recarga")
local H = 3600
local function usage() return plug:getSetting("battery_usage") or {} end
local function reset(cap)
    S.battery, S.charging = cap, false
    Dashboard._usage_now, Dashboard._usage_new, Dashboard._panel_open, Dashboard._battery_save = nil, {}, nil, nil
    for _, k in ipairs(KEYS) do plug:setSetting(k, nil) end
end
reset(90)
local t = os.time() - 40 * H
Dashboard.BOOT_ID, Dashboard.UPTIME = TESTDIR .. "/boot", TESTDIR .. "/uptime"
S.write(Dashboard.BOOT_ID, "aaa\n"); S.write(Dashboard.UPTIME, "60.0 1\n")
plug:startUsage(t)
S.battery = 88; plug:panelBattery("open", t + H)
S.battery = 80; plug:panelBattery("suspend", t + 3 * H); plug:usageTurn("locked", t + 3 * H)
T.ok(not plug:getSetting("battery_panel") and not usage().locked, "no bloqueio, só na memória")
S.battery = 75; plug:usageTurn("use", t + 13 * H)
Dashboard._battery_save(); Dashboard._battery_save = nil; plug:saveUsage()
local u, pn = usage(), plug:getSetting("battery_panel")
T.ok(pn.secs == 2 * H and pn.drop == 8, "painel: 2 h, 8%")
T.ok(u.use.secs == H and u.use.drop == 2, "outro uso: 1 h, 2%")
T.ok(u.locked.secs == 10 * H and u.locked.drop == 5, "bloqueado: 10 h, 5%")
T.eq(pn.drop + u.use.drop + u.locked.drop, 90 - u.cap, "a soma é a queda toda")
plug:panelBattery("open", t + 13 * H); S.battery = 74; plug:panelBattery("close", t + 13 * H + 30)
T.eq((Dashboard._usage_new.use or {}).drop, 1, "painel aberto por segundos: entra no outro uso, não some")
S.battery = 73; plug:usageTurn("locked", t + 14 * H); S.battery = 99; plug:usageTurn("use", t + 15 * H)
T.eq(Dashboard._usage_new.locked, nil, "carregou bloqueado: esse trecho não conta")
plug:setSetting("battery_log", { { t, 73 } }); plug:recordBattery(t + 15 * H)
u = usage()
T.ok(not u.locked and not u.use and next(Dashboard._usage_new) == nil and not plug:getSetting("battery_panel"), "recarregou: as três recomeçam")

reset(90); plug:startUsage(t); plug:usageTurn("locked", t + H)
S.battery = 60; plug:usageTurn("use", t + 13 * 24 * H); plug:saveUsage()
T.ok(usage().locked.secs == (13 * 24 - 1) * H and usage().locked.drop == 30, "12 dias bloqueado: conta inteiro")
S.battery = 58; plug:usageTurn("locked", t + 12 * 24 * H); plug:saveUsage(true)
T.ok(usage().use.drop == 2 and usage().use.secs == H, "o relógio andou para trás: só a queda conta")
reset(90); plug:startUsage(t); plug:recordBattery(t)
S.battery = 60; plug:usageTurn("locked", t + 10 * H); plug:saveUsage()
S.battery = 80; plug:usageTurn("use", t + 12 * H)
T.ok(usage().use.secs == 10 * H, "recarga parcial: no bloqueio e na volta, só na memória")
plug:recordBattery(t + 12 * H); plug:saveUsage()
u = usage()
T.ok(not u.use and not u.locked and u.cap == 80 and u.t == t + 12 * H, "60% → 80%, abaixo dos 90% de antes: recomeça, com o nível e a hora")
T.eq(#plug:getSetting("battery_log"), 1, "e o ritmo também")
S.battery = 79; plug:panelBattery("open", t + 12 * H); S.battery = 95; plug:usageTurn("locked", t + 12 * H + 60)
S.battery = 94; plug:panelBattery("open", t + 12 * H + 120); S.battery = 92; plug:panelBattery("close", t + 13 * H + 120)
T.eq((plug:getSetting("battery_panel") or {}).drop, 2, "o painel logo depois da recarga não é apagado com o resto")
reset(80); plug:startUsage(t + 12 * H)
S.battery = 78; plug:usageTurn("locked", t + 13 * H); plug:saveUsage(true)
T.eq(usage().use.drop, 2, "daí em diante, conta")

T.suite("7.34.2: o Kindle reiniciou")
local Log = require("repouso_log")
local warn, flush, logged, flushed = Log.warn, Dashboard.flushSoft, {}, 0
Log.warn = function(s) logged[#logged + 1] = s end
Dashboard.flushSoft = function() flushed = flushed + 1 end
-- a sudden cut: what was in memory goes, and nobody is told
local function newSession(cap, boot)
    Dashboard._usage_now, Dashboard._usage_new = nil, {}
    S.battery = cap; S.write(Dashboard.BOOT_ID, boot .. "\n"); logged, flushed = {}, 0
end
reset(96); plug:startUsage(t)
S.battery = 95; plug:usageTurn("locked", t + H); plug:usageTurn("use", t + 9 * H); plug:saveUsage(true)
plug:usageTurn("locked", t + 10 * H)
newSession(51, "bbb"); plug:startUsage(t + 20 * H)
u = usage()
T.ok(u.boots == 1 and flushed == 1, "contado e gravado já no início")
T.ok(u.use.drop == 45 and u.use.secs == 12 * H and u.locked.secs == 8 * H, "a queda e o tempo do reinício vão para o outro uso")
T.eq(u.use.drop + u.locked.drop, 96 - 51, "nada se perde")
T.ok(#logged == 1 and logged[1]:find(os.date("em %d/%m às %H:%M", t + 20 * H - 60), 1, true)
    and logged[1]:find("bateria 95% → 51%", 1, true), "no log: a hora e a bateria")
newSession(50, "bbb"); plug:startUsage(t + 21 * H)
T.ok(usage().boots == 1 and #logged == 0 and flushed == 0, "só o KOReader reiniciou: não conta")
T.eq(usage().use.drop, 46, "e a queda também não se perde")
newSession(49, "ccc"); plug:startUsage(t + 21 * H + 60)
newSession(49, "ddd"); plug:startUsage(t + 21 * H + 120)
T.ok(usage().boots == 3 and logged[1]:find("3ª vez", 1, true), "dois seguidos, sem nenhuma saída: contam os dois")
newSession(98, "eee"); plug:startUsage(t + 23 * H)
u = usage()
T.ok(not u.boots and not u.use and u.boot == "eee" and u.cap == 98 and #logged == 1, "recarregado: recomeça, e o log diz que reiniciou")
Log.warn, Dashboard.flushSoft = warn, flush
for secs, text in pairs({ ["125.5 9"] = "há 2 min", ["7260.0 1"] = "há 2 h 01 min", ["273600.1 1"] = "há 3 d 4 h" }) do
    S.write(Dashboard.UPTIME, secs .. "\n"); T.eq(Dashboard.uptimeText(), "Kindle ligado " .. text, "no log: " .. text)
end
do
    local info, dir, line = Log.info, Log.dir, nil
    Log.info = function(s) if s:find("^início") then line = s end end
    Log.dir, Dashboard._usage_now = nil, nil
    Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }:init()
    Log.info, Log.dir = info, dir
    T.ok(line and line:find("Kindle ligado há", 1, true) and Dashboard._usage_now, "na linha início, uma vez por sessão")
end

T.suite("7.34.2: a janela Bateria")
local function report(active, more)
    local o = {}
    local lines = Dashboard.batteryReport({ { t, 99 }, { t + 24 * H, 79 } }, 79, false, { secs = 2 * H, drop = 13 }, nil, active, more)
    for i, l in ipairs(lines) do o[i] = l.text end
    return table.concat(o, "\n"), lines
end
local all, lines = report(true, { usage = { locked = { secs = 80 * H, drop = 40 }, use = { secs = 4 * H, drop = 6 }, boots = 3 }, on = { "Wi-Fi", "luz 8" } })
local kinds = {}
for _, l in ipairs(lines) do if l.kind then kinds[#kinds + 1] = l.kind .. " " .. l.secs .. " " .. l.drop end end
T.eq(table.concat(kinds, "|"), "panel 7200 13|locked 288000 40|use 14400 6", "uma linha por medida, com tempo e queda")
T.ok(all:find("Bloqueado: 80 h 00 min, 40% (0.5% por hora)", 1, true), "e o texto dela")
T.ok(all:find("O Kindle reiniciou 3 vezes desde a recarga.", 1, true), "os reinícios")
T.ok(all:find("Ligado agora: Wi-Fi · luz 8", 1, true) and not all:find("ligue a economia", 1, true), "o que está ligado, sem o conselho")
all = report(false, { on = {} })
T.ok(all:find("ligue a economia", 1, true) and not all:find("Ligado agora", 1, true) and not all:find("reiniciou", 1, true),
    "economia desligada: o conselho; nada ligado, nenhuma linha")
local I18n = require("repouso_i18n")
for lang, word in pairs({ en = "The Kindle restarted once", es = "Encendido ahora: " }) do
    I18n.setLanguage(lang)
    T.ok(report(true, { usage = { boots = 1 }, on = { "Wi-Fi" } }):find(word, 1, true), lang)
end
I18n.setLanguage("pt")
reset(80); on = true
all = {}
for _, l in ipairs(plug:batteryLines()) do all[#all + 1] = l.text end
T.ok(table.concat(all, "\n"):find("Ligado agora: Wi-Fi", 1, true), "lido do aparelho")

Wifi.drop(); Dashboard.autoRefresh = auto
Dashboard._usage_now, Dashboard._usage_new, S.battery, S.charging = nil, {}, nil, nil
Dashboard.BOOT_ID, Dashboard.UPTIME, Dashboard._suspended = keep.boot, keep.up, nil
package.loaded["ui/network/manager"], _G.G_reader_settings = keep.nm, keep.grs
UIManager.scheduleIn, UIManager.nextTick, UIManager.unschedule, UIManager._window_stack = keep.at, keep.tick, keep.un, nil
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
