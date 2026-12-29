-- 7.32: the Kindle slept without telling KOReader, and the sleep lines of the diagnostics
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Device = require("device")
local UIManager = require("ui/uimanager")
local Log = require("repouso_log")

local function readTime(boottime) -- KOReader's own module, with fake clocks
    local mono, boot = 1000, 1000
    local t = { to_s = function(v) return v end, monotonic = function() return mono end }
    t.boottime = function() assert(boottime, "boottime() called without the clock"); return boot end
    t.boottime_or_monotonic = boottime and t.boottime or t.monotonic
    return t, function(awake, asleep) mono, boot = mono + awake, boot + awake + (asleep or 0) end
end

local saved = { time = package.loaded["ui/time"], hook = UIManager.event_hook, isk = Device.isKindle, warn = Log.warn,
    check = Main.checkFrameworkFlag, stack = UIManager._window_stack, total = Device.total_suspend_time,
    ssm = Device.screen_saver_mode, sched = UIManager.scheduleIn, last_call = Main.diag.last_call, watch = Main.sleep_watch }
local hooks, warned, checks, later = {}, {}, 0, {}
UIManager.event_hook = { register = function(_, name, f) hooks[#hooks + 1] = { name, f } end,
    execute = function() for _, h in ipairs(hooks) do h[2]() end end }
UIManager.scheduleIn = function(_, secs, f) later[#later + 1] = { secs, f } end
Log.warn = function(l) warned[#warned + 1] = l end
Main.checkFrameworkFlag = function() checks = checks + 1 end
Device.total_suspend_time = 0
local plug = setmetatable({ ui = {} }, { __index = function(_, k) return Main[k] or function() end end })
local function settle() -- only the confirmation (3 s) runs
    local list = later
    later = {}
    for _, l in ipairs(list) do if l[1] == Main.SLEEP_CONFIRM then l[2]() end end
end
local function touch() UIManager.event_hook:execute("InputEvent") end
local pass
local function start(kindle, boottime)
    hooks, warned, checks, later = {}, {}, 0, {}
    Main._suspended, Device.screen_saver_mode = nil, nil
    Main.sleep_watch = { n = 0 }
    Device.isKindle = function() return kindle end
    package.loaded["ui/time"], pass = readTime(boottime)
    return Main.watchSleep()
end

T.suite("7.32: o Kindle dormiu sem avisar")
do
    T.ok(start(true, true), "Kindle com os dois relógios: escuta")
    T.eq(hooks[1][1], "InputEvent", "a cada toque")
    Main.watchSleep()
    T.eq(#hooks, 1, "uma vez só, mesmo com livro e biblioteca")
    pass(3600); touch(); settle()
    T.eq(#warned, 0, "acordado uma hora: nada")
    pass(5, 45); touch(); settle()
    T.eq(#warned, 0, "menos de um minuto: nada")
    UIManager._window_stack = { { widget = { name = "ReaderUI" } }, { widget = { name = "janela_x", title = "segredo" } } }
    pass(10, 26 * 60); touch(); touch(); settle(); touch(); settle()
    T.eq(#warned, 1, "uma linha por vez que dormiu")
    T.ok(warned[1]:find("26 min", 1, true) and warned[1]:find("janela_x", 1, true), "com os minutos e a janela: " .. warned[1])
    T.ok(not warned[1]:find("segredo", 1, true), "só o nome da janela")
    T.eq(checks, 1, "o serviço é conferido uma vez")
    T.eq(Main.sleep_watch.n, 1, "contado")
    UIManager._window_stack = { { widget = {} } }
    pass(10, 120); Main.whenIdle(function() end); settle()
    T.eq(#warned, 2, "sem toque: o trabalho de tempo em tempo também percebe")
    pass(10, 120); touch(); Device.total_suspend_time = 120; settle()
    T.ok(warned[3] and warned[3]:find("só parte", 1, true), "diz quando algum aviso chegou")
end

T.suite("7.32: sono avisado não conta")
do
    start(true, true)
    plug:onSuspend(); pass(2, 8 * 3600); touch(); plug:onResume(); touch(); settle()
    T.eq(#warned, 0, "sono normal")
    T.ok(Main.sleep_watch.lock and Main.sleep_watch.wake, "guarda quando bloqueou e acordou")
    plug:onSuspend(); pass(2, 600); plug:onSuspend(); touch(); pass(1, 600); plug:onResume(); touch(); settle()
    T.eq(#warned, 0, "bloqueio duplo")
    -- busy while locking: the look comes before the notices of the same batch
    pass(90, 900); touch(); plug:onSuspend(); plug:onResume(); settle()
    T.eq(#warned, 0, "avisos que chegaram atrasados")
    pass(90, 900); touch(); plug:onSuspend(); settle(); plug:onResume(); touch(); settle()
    T.eq(#warned, 0, "atrasados, ainda bloqueado")
    pass(9, 900); touch(); Main.diag.last_call = (Main.diag.last_call or 0) + 1; settle()
    T.eq(#warned, 0, "a tela de descanso apareceu: outro plugin segurou o aviso")
    pass(9, 900); touch(); settle()
    T.eq(#warned, 1, "e o seguinte, sem aviso, conta")
    local real = os.time
    os.time = function(t) return t and real(t) or real() + 86400 end -- luacheck: ignore
    pass(30); touch(); settle()
    os.time = real -- luacheck: ignore
    T.eq(#warned, 1, "mudar a hora não conta")
    T.eq(checks, 1, "nem confere o serviço à toa")
end

T.suite("7.32: calado onde não dá para saber")
do
    T.eq(start(true, false), false, "kernel sem o relógio: não escuta")
    T.eq(#hooks, 0, "nada a cada toque")
    plug:onSuspend(); plug:onResume(); Main.whenIdle(function() end)
    T.ok(Main.sleep_watch.wake, "mas guarda bloqueio e acordar")
    T.ok(Main.sleepLines()[2]:find("não dá para saber", 1, true), "e o diagnóstico diz isso")
    T.eq(start(false, true), false, "fora do Kindle: não escuta")
    T.eq(#Main.sleepLines(), 1, "nem mostra as linhas do Kindle")
end

T.suite("7.32: diagnóstico do sono")
do
    start(true, true)
    T.eq(Main.sleepLines()[1], "Último bloqueio: nenhum · último acordar: nenhum", "nada ainda")
    T.eq(Main.sleepLines()[2], "Sono sem aviso: 0", "zero")
    pass(1, 300); touch(); settle()
    T.ok(Main.sleepLines()[2]:match("^Sono sem aviso: 1 %(último às %d%d:%d%d%)$"), "com a hora do último")
    T.ok(Main.diagnosticText(plug):find("Sono sem aviso: 1", 1, true), "aparece no diagnóstico")
    local root = TESTDIR .. "/proc"
    local function proc(pid, name, ppid, cmd)
        os.execute("mkdir -p " .. root .. "/" .. pid)
        local f = io.open(root .. "/" .. pid .. "/stat", "w"); f:write(pid, " (", name, ") S ", ppid, " 1 1"); f:close()
        f = io.open(root .. "/" .. pid .. "/cmdline", "w"); f:write(cmd); f:close()
    end
    T.eq(Main.noticeListeners(root .. "x"), nil, "sem /proc: não sabe")
    proc("self", "x", 1, ""); proc(100, "x", 1, "./luajit\0reader.lua\0")
    local f = io.open(root .. "/self/stat", "w"); f:write("100 (lua) jit) S 1 1"); f:close()
    proc(50, "lipc-wait-event", 1, "lipc-wait-event\0-m\0")
    T.eq(Main.noticeListeners(root), 0, "o de outro programa não conta")
    proc(101, "lua) jit", 100, "./luajit\0reader.lua\0")
    proc(102, "sh", 101, "sh\0-c\0lipc-wait-event -m\0")
    proc(103, "lipc-wait-event", 102, "/usr/bin/lipc-wait-event\0-m\0")
    T.eq(Main.noticeListeners(root), 1, "o do KOReader conta uma vez")
    proc(103, "lipc-wait-event", 102, "")
    T.eq(Main.noticeListeners(root), 0, "morto não conta")
    local real = Main.noticeListeners
    Main.noticeListeners = function() error("x") end
    T.ok(Main.sleepLines()[3]:find("não deu para conferir", 1, true), "erro ao ler não derruba")
    Main.noticeListeners = real
end

package.loaded["ui/time"], UIManager.event_hook, Device.isKindle, Log.warn = saved.time, saved.hook, saved.isk, saved.warn
Main.checkFrameworkFlag, UIManager._window_stack, Device.total_suspend_time = saved.check, saved.stack, saved.total
Device.screen_saver_mode, UIManager.scheduleIn, Main.diag.last_call = saved.ssm, saved.sched, saved.last_call
Main.sleep_watch, Main._suspended, Log.asleep = saved.watch, nil, nil
S.runScheduled()
