-- 5.8: the lock never waits for lipc-probe, Repouso doesn't fight endlessly
-- to be on top of the sleep screen and the open book's cover shows on lock.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

local function fakeBB(w, h)
    local bb = { w = w, h = h }
    function bb.getWidth(self) return self.w end
    function bb.getHeight(self) return self.h end
    function bb.free(self) self.freed = true end
    return bb
end

T.suite("5.8: sem framework, o lipc-probe roda em segundo plano")
local Device = require("device")
local real_getenv, real_exec, real_isk = os.getenv, os.execute, Device.isKindle
os.getenv = function(k) if k == "STOP_FRAMEWORK" then return "yes" end return real_getenv(k) end -- luacheck: ignore
Device.isKindle = function() return true end
local cmds = {}
os.execute = function(c) cmds[#cmds + 1] = c; return 0 end -- luacheck: ignore
local probe = os.tmpname()
local real_path = Main.KAF_PROBE
Main.KAF_PROBE = probe
local real_path_fn, real_look = Main.kafPath, Main.KAF_LOOK
Main.kafPath = function() return probe end -- 7.32: one file per attempt; here, always the same
Main.KAF_LOOK = Main.KAF_WAIT -- (and one look per attempt)
os.remove(probe)
local decided
local real_keep = Main.keepFrameworkFlag
Main.keepFrameworkFlag = function(out) decided = out; return "ok" end
T.eq(Main.checkFrameworkFlag(), "conferindo", "dispara e volta na hora")
T.ok(cmds[1] and cmds[1]:find("lipc-probe -l", 1, true) and cmds[1]:find("&$"), "comando em segundo plano")
T.ok(cmds[1]:find("kill -9", 1, true) and cmds[1]:find("wait $p && mv", 1, true), "encerrado em 4 s; lista só se terminou sozinho")
S.runScheduled()
T.eq(decided, nil, "sem resposta: nada é mexido")
T.ok((Main.kaf_state.last or ""):find("sem resposta", 1, true), "anotado no diagnóstico")
Main.checkFrameworkFlag()
local f = io.open(probe, "w"); f:write("com.lab126.powerd\ncom.lab126.kaf\n"); f:close()
S.runScheduled()
T.ok(decided and decided:find("com.lab126.kaf", 1, true), "com a lista pronta: decide por ela")
T.eq(io.open(probe, "r"), nil, "a lista é apagada depois de lida")
Main._suspended = true
Main.checkFrameworkFlag()
f = io.open(probe, "w"); f:write("x"); f:close()
decided = nil
S.runScheduled()
T.eq(decided, nil, "dormiu de novo antes de decidir: fica para o próximo despertar")
Main._suspended = nil
-- 7.31.4: an attempt without an answer is repeated
for _ = 1, 3 do S.runScheduled() end
os.remove(probe)
local function list(t) local h = io.open(probe, "w"); h:write(t); h:close() end
local answers = { "falhou ao registrar", "recriado" }
local asked = 0
Main.keepFrameworkFlag = function() asked = asked + 1; return answers[asked] end
cmds = {}
Main.checkFrameworkFlag()
S.runScheduled(); T.eq(#cmds, 1, "sem resposta: espera antes de repetir")
S.runScheduled(); T.eq(#cmds, 2, "e pergunta de novo")
list("x"); S.runScheduled(); S.runScheduled(); T.eq(#cmds, 3, "não deu para registrar: outra vez")
list("x"); S.runScheduled(); S.runScheduled(); S.runScheduled(); T.eq(#cmds .. " " .. asked, "3 2", "recriado: para")
do -- the answer goes to the log
    local Log, said = require("repouso_log"), {}
    local info, keep = Log.info, Main.keepFrameworkFlag
    Log.info = function(t) said[#said + 1] = t end
    Main.keepFrameworkFlag = function() return "presente" end
    cmds = {}
    Main.checkFrameworkFlag(); list("x"); for _ = 1, 5 do S.runScheduled() end
    Log.info, Main.keepFrameworkFlag = info, keep
    T.eq(#cmds .. " " .. table.concat(said, "|"), "1 sem framework: serviço do bloqueio presente", "presente: anota e para")
end
cmds = {}
Main.checkFrameworkFlag()
for _ = 1, 20 do S.runScheduled() end
T.eq(#cmds, 4, "nunca responde: quatro tentativas e desiste")
cmds = {}
Main.checkFrameworkFlag(); S.runScheduled(); Main._suspended = true; S.runScheduled(); Main._suspended = nil
for _ = 1, 5 do S.runScheduled() end
T.eq(#cmds, 1, "dormiu entre as tentativas: para")
cmds = {}
Main.checkFrameworkFlag(); S.runScheduled(); Main.checkFrameworkFlag()
for _ = 1, 20 do S.runScheduled() end
T.eq(#cmds, 5, "acordou de novo: só a rodada nova continua")
os.remove(probe)
Main.keepFrameworkFlag, Main.KAF_PROBE = real_keep, real_path
Main.kafPath, Main.KAF_LOOK = real_path_fn, real_look
os.getenv, os.execute, Device.isKindle = real_getenv, real_exec, real_isk -- luacheck: ignore
T.eq(Main.checkFrameworkFlag(), "com framework", "com framework: nada")

T.suite("5.8: por cima de outro plugin só algumas vezes")
local SS = require("ui/screensaver")
local real_show, real_setup = SS.show, SS.setup
local saved = { w = Main._wrapper, sw = Main._setup_wrapper, r = Main._rewraps }
Main._rewraps = {}
Main.patchScreensaver()
local depth = 0
for _ = 1, 10 do
    -- another plugin puts itself on top every time
    local inner = SS.show
    SS.show = function(...) return inner(...) end
    depth = depth + 1
    Main.patchScreensaver()
end
T.eq(Main._rewraps.show, Main.REWRAP_MAX + 1, "parou depois de " .. Main.REWRAP_MAX .. " vezes")
T.ok(SS.show ~= Main._wrapper, "o outro fica por cima")
T.eq(Main.mayWrap("show", Main._wrapper), false, "e não tenta mais nesta sessão")
T.eq(Main.mayWrap("novo", nil), true, "a primeira vez sempre pode")
SS.show, SS.setup = real_show, real_setup
Main._wrapper, Main._setup_wrapper, Main._rewraps = saved.w, saved.sw, saved.r

T.suite("5.8: capa do livro aberto para o bloqueio")
local BA = require("repouso_bookadvisor")
local real_bacover = BA.getCover
local real_ri = package.loaded["ui/renderimage"]
local scaled = {}
package.loaded["ui/renderimage"] = { scaleBlitBuffer = function(_, bb, w, h, free_orig)
    scaled[#scaled + 1] = { w = w, h = h }
    if free_orig then bb:free() end
    return fakeBB(w, h)
end }
local real_reading = plug.isReading
plug.isReading = function() return true end
local doc_bb = fakeBB(1200, 1800)
local doc_calls = 0
plug.ui = { menu = plug.ui.menu, document = { file = "/l/aberto.epub",
    getCoverPageImage = function() doc_calls = doc_calls + 1; return doc_bb end } }
BA.getCover = function() return nil end -- KOReader's cache doesn't have the cover
Main._lock_cover, Main.low_memory = nil, nil
plug:setSetting("show_covers", true)
plug:setSetting("show_current", true)
local bb = plug:prepareLockCover()
T.ok(bb and bb.h <= 560 and bb.w <= 360, "sem capa no cache: a do documento, reduzida (" .. tostring(bb and bb.w) .. "×" .. tostring(bb and bb.h) .. ")")
T.ok(doc_bb.freed, "a original grande é liberada na hora")
plug:prepareLockCover()
T.eq(doc_calls, 1, "uma vez por livro")
T.eq(Main.lockCover("/l/aberto.epub"), bb, "fica guardada para o bloqueio")
T.eq(Main.lockCover("/l/outro.epub"), nil, "nunca a de outro livro")
-- memory cleanup and panel without books don't discard it
pcall(Main.relieveMemory, "MemTotal: 512000 kB\nMemAvailable: 1000 kB\n", 25, os.time())
T.eq(Main.lockCover("/l/aberto.epub"), bb, "sobrevive à limpeza de memória")
Main.low_memory, Main._relieved_at = nil, nil
-- light lock (book open): uses the ready cover, decoding nothing
Main.lock_light = true
local ctx = plug:buildContext("screensaver")
T.ok(ctx.show_covers, "bloqueio com o livro aberto: capas ligadas")
local got = ctx.getCover("/l/aberto.epub", 180, 270)
T.ok(got and got.w <= 180 and got.h <= 270, "a capa do bloqueio no tamanho pedido")
T.eq(ctx.getCover("/l/outro.epub", 180, 270), nil, "outro livro: nada é decodificado")
Main.lock_light = nil
-- book with no cover at all: 7.26.1: three times (before, once)
plug.ui.document = { file = "/l/semcapa.epub", getCoverPageImage = function() doc_calls = doc_calls + 1; return nil end }
doc_calls = 0
T.eq(plug:prepareLockCover(), nil, "sem capa: nada")
for _ = 1, 9 do plug:prepareLockCover() end
T.eq(doc_calls, Main.LOCK_COVER_TRIES, "e não tenta de novo para sempre")
-- covers off: doesn't prepare
Main._lock_cover = nil
plug:setSetting("show_covers", false)
T.eq(plug:prepareLockCover(), nil, "capas desligadas: não prepara")
plug:setSetting("show_covers", true)
-- on opening the book: scheduled, with the reader idle
Main._lock_cover, Main.busy_until = nil, 0
plug.ui.document = { file = "/l/aberto.epub", getCoverPageImage = function() return fakeBB(300, 450) end }
plug._lock_cover_fn = nil
plug:onReaderReady()
T.ok(plug._lock_cover_fn ~= nil, "agendada ao abrir o livro")
Main.busy_until = 0
for _ = 1, 4 do S.runScheduled() end
T.ok(Main.lockCover("/l/aberto.epub") ~= nil, "pronta depois de alguns segundos")
-- low memory: the sleep screen still shows the ready cover; the panel goes without
Main.low_memory = true
local lctx = plug:buildContext("screensaver")
T.ok(lctx.show_covers and lctx.getCover("/l/aberto.epub", 120, 180) ~= nil, "pouca memória: a capa pronta aparece no bloqueio")
T.eq(lctx.getCover("/l/outro.epub", 120, 180), nil, "pouca memória: nada novo é decodificado")
T.ok(not plug:buildContext("standby").show_covers, "pouca memória: o painel fica sem capas")
Main.low_memory = nil
plug:onCloseWidget()
T.eq(plug._lock_cover_fn, nil, "fechar o leitor solta o agendamento")
plug._closed = nil
plug.isReading = real_reading
BA.getCover = real_bacover
package.loaded["ui/renderimage"] = real_ri
Main._lock_cover = nil

T.suite("5.8: nada no plugin espera um comando do sistema")
local popen, sync_exec = {}, {}
for _, file in ipairs((function()
    local list, p = {}, io.popen("ls *.lua lib/*.lua 2>/dev/null")
    for l in p:lines() do list[#list + 1] = l end
    p:close()
    return list
end)()) do
    local fh = io.open(file, "r")
    local src = fh:read("*a")
    fh:close()
    local n = 0
    for line in src:gmatch("[^\n]+") do
        n = n + 1
        if line:find("io%.popen%s*%(") and not line:find("^%s*%-%-") then popen[#popen + 1] = file .. ":" .. n end
        if line:find("os%.execute") and not line:find("^%s*%-%-") and not line:find("kafProbeCommand", 1, true)
            and not line:find("end -- firewall", 1, true) then -- 7.26: iptables, only on opening and closing "Receber do celular"
            sync_exec[#sync_exec + 1] = file .. ":" .. n
        end
    end
end
T.eq(table.concat(popen, ", "), "", "nenhum io.popen (ler a saída de um comando faz o KOReader esperar)")
T.eq(table.concat(sync_exec, ", "), "", "os.execute só para o lipc-probe, em segundo plano, e para o firewall")
