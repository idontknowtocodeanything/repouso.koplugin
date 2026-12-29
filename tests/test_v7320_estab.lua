-- 7.32 review: estab
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local UIManager = require("ui/uimanager")

T.suite("7.32: bloquear de novo durante a espera pelo toque")
do
    local Screensaver = require("ui/screensaver")
    local real_sched, real_un = UIManager.scheduleIn, UIManager.unschedule
    local timers = {}
    UIManager.scheduleIn = function(_, _, f) timers[#timers + 1] = f end
    UIManager.unschedule = function(_, f)
        for i = #timers, 1, -1 do if timers[i] == f then table.remove(timers, i) end end
    end
    local function count(f)
        local n = 0
        for _, g in ipairs(timers) do if g == f then n = n + 1 end end
        return n
    end
    local close = function() end
    local old = { Screensaver.close_widget, Screensaver.screensaver_widget, Screensaver.delayed_close }
    local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
    local function waiting(ours)
        Screensaver.close_widget, Screensaver.delayed_close = close, true
        Screensaver.screensaver_widget = { _repouso = ours }
        timers = { close }
    end
    waiting(true)
    plug:onSuspend()
    T.eq(count(close), 0, "bloqueado: a tela de descanso não se fecha sozinha")
    T.ok(Screensaver.screensaver_widget, "e continua na frente")
    waiting(nil)
    plug:onSuspend()
    T.eq(count(close), 1, "tela de outro: não mexe")
    Screensaver.close_widget, Screensaver.screensaver_widget, Screensaver.delayed_close = old[1], old[2], old[3]
    UIManager.scheduleIn, UIManager.unschedule = real_sched, real_un
    Main._suspended = nil
    require("repouso_log").asleep = nil
end

T.suite("7.32: serviço do bloqueio sem o framework")
do
    local Device = require("device")
    local real_getenv, real_exec, real_isk = os.getenv, os.execute, Device.isKindle
    local real_probe, real_keep = Main.KAF_PROBE, Main.keepFrameworkFlag
    os.getenv = function(k) if k == "STOP_FRAMEWORK" then return "yes" end return real_getenv(k) end -- luacheck: ignore
    Device.isKindle = function() return true end
    for _ = 1, 20 do S.runScheduled() end
    local cmds, got = {}, {}
    os.execute = function(c) cmds[#cmds + 1] = c; return 0 end -- luacheck: ignore
    Main.KAF_PROBE = TESTDIR .. "/kaf.txt"
    Main.keepFrameworkFlag = function(out) got[#got + 1] = out; return "recriado" end
    local function fileOf(c) return c:match("^%(rm %-f (%S+)") end
    local function put(path, text) local f = io.open(path, "w"); f:write(text); f:close() end

    Main.checkFrameworkFlag()
    put(fileOf(cmds[1]), "lista A")
    S.runScheduled()
    T.eq(got[1], "lista A", "a resposta vale no primeiro segundo, sem esperar os 5")

    -- slept and woke up in the middle of an attempt: the old list arrives late
    got = {}
    Main.checkFrameworkFlag()
    Main.checkFrameworkFlag()
    T.ok(fileOf(cmds[2]) ~= fileOf(cmds[3]), "cada tentativa com o seu arquivo")
    put(fileOf(cmds[2]), "velha")
    S.runScheduled()
    T.eq(#got, 0, "a lista de antes de dormir não responde pela de agora")
    T.eq(io.open(fileOf(cmds[2])), nil, "e não fica no disco")
    put(fileOf(cmds[3]), "nova")
    S.runScheduled()
    T.eq(table.concat(got, "|"), "nova", "vale a de agora")
    local n = #cmds
    Main.checkFrameworkFlag()
    for _ = 1, 4 do S.runScheduled() end
    T.eq(#cmds - n, 1, "sem resposta: olha de novo sem perguntar de novo")
    Main._suspended = true
    for _ = 1, 8 do S.runScheduled() end
    Main._suspended = nil
    T.eq(#cmds - n, 1, "bloqueou: para")

    -- the mark refused: the name is released, or the next attempts would fail too
    Main.keepFrameworkFlag = real_keep
    local real_lipc = package.loaded["liblipclua"]
    local open, refuse = 0, true
    package.loaded["liblipclua"] = { init = function()
        if open > 0 then return nil end
        open = open + 1
        return { register_int_property = function() if refuse then error("recusou") end return {} end,
            close = function() open = open - 1 end }
    end }
    Main.kaf_state.handle = nil
    T.eq(select(2, pcall(Main.keepFrameworkFlag, "com.lab126.powerd\n")), "falhou ao registrar", "marca recusada: diz que falhou")
    refuse = false
    T.eq(Main.keepFrameworkFlag("com.lab126.powerd\n"), "recriado", "e a próxima tentativa consegue")
    Main.releaseFrameworkFlag()
    package.loaded["liblipclua"] = real_lipc
    Main.KAF_PROBE = real_probe
    os.getenv, os.execute, Device.isKindle = real_getenv, real_exec, real_isk -- luacheck: ignore
end

T.suite("7.32: erro ao desenhar não fecha o KOReader")
do
    local Safe = require("repouso_safe")
    local real_close, closed = UIManager.close, nil
    UIManager.close = function(_, w) closed = w end
    local calls = 0
    local class = Safe.paint({ paintTo = function() calls = calls + 1; error("quebrou") end }, "janela")
    local w = setmetatable({}, { __index = class })
    T.ok(pcall(w.paintTo, w, {}, 0, 0), "o erro não sobe")
    w:paintTo({}, 0, 0)
    T.eq(calls, 1, "não tenta de novo")
    S.runScheduled()
    T.eq(closed, w, "a janela fecha")
    T.ok((Safe.last_error or ""):find("janela: ", 1, true), "e o erro fica anotado")
    UIManager.close, Safe.last_error, Main.diag.last_error = real_close, nil, nil
    for _, n in ipairs({ "repouso_popup", "repouso_stand", "repouso_games_ui", "repouso_gamelist" }) do
        local f = io.open("lib/" .. n .. ".lua"); local src = f:read("*a"); f:close()
        T.ok(src:find("%.paint%(") or src:find("%)%.paint%("), n .. ": protegido")
    end
end
