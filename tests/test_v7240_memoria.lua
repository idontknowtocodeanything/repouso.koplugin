-- 7.24: a vez pedida ao Memory Conductor do Storefront e a memória devolvida.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local UIM = require("ui/uimanager")
local Bg = require("repouso_bg")
local Memory = require("repouso_memory")
local Safe = require("repouso_safe")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

-- um relógio de mentira: cada temporizador roda na hora dele
local clock, timers = 1000, {}
UIM.scheduleIn = function(_, d, f) timers[#timers + 1] = { at = clock + d, f = f } end
UIM.nextTick = function(self, f) self:scheduleIn(0, f) end
UIM.unschedule = function(_, f)
    local hit = false
    for i = #timers, 1, -1 do if timers[i].f == f then table.remove(timers, i); hit = true end end
    return hit
end
UIM._window_stack = {}
local function advance(secs)
    local stop = clock + (secs or 0)
    for _ = 1, 5000 do
        local best
        for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
        if not best then break end
        local t = table.remove(timers, best)
        clock = math.max(clock, t.at)
        t.f()
    end
    clock = stop
end

-- processos de mentira: terminam quando o teste manda
local procs, forks, refuse = {}, 0, false
local U = {}
function U.runInSubProcess(fn)
    if refuse then return false end
    forks = forks + 1
    procs[forks] = { fn = fn }
    return forks, forks
end
local function finishProc(n) procs[n].fn(nil, n); procs[n].done = true end
function U.writeToFD(fd, s) procs[fd].out = s end
function U.getNonBlockingReadSize(fd) return procs[fd].out and #procs[fd].out or 0 end
function U.readAllFromFD(fd) local s = procs[fd].out; procs[fd].out = nil; return s or "" end
function U.isSubProcessDone(pid) return procs[pid].done == true end
function U.terminateSubProcess(pid) procs[pid].killed, procs[pid].done = true, true end
package.loaded["ffi/util"] = U

local function job(name, opts, timeout)
    local r = { n = 0 }
    r.h = Bg.run(name, function() return { v = name } end, function(ok, res, later)
        r.n, r.ok, r.res, r.later = r.n + 1, ok, res, later
    end, timeout or 30, opts)
    return r
end

-- um Conductor de mentira, que só anota
local function fake(version)
    local C = { API_VERSION = version, reqs = {}, released = 0, cancelled = 0, manage = false }
    function C.requestSlot(o) C.reqs[#C.reqs + 1] = o; return { cancel = function() C.cancelled = C.cancelled + 1 end } end
    function C.registerPlugin(o) C.reg = o; return true end
    function C.isEnabled() return true end
    function C.isManagingOtherPlugins() return C.manage end
    function C.go(i) C.reqs[i].run(function() C.released = C.released + 1 end) end
    package.loaded["storefront_conductor"] = C
    return C
end

T.suite("7.24: o cofre esperando a vez")
do
    local run0, ref0, opts = Bg.run, plug.vaultCloudRef, nil
    Bg.run = function(_, _, _, _, o) opts = o; return { cancel = function() end } end
    plug.vaultCloudRef = function() return { name = "x", address = "https://s", folder = "/v" } end
    plug:download(true, "vault", false)
    T.ok(opts and Main.vaultBusy(), "pedida: o cofre está ocupado")
    Main._vault_running = os.time() - 350 -- (esperou a vez)
    local offline0 = Main.offline
    Main.offline = function() return false end
    T.ok(opts.still() and os.time() - Main._vault_running < 5, "começou agora: o tempo dela conta daqui")
    Main.offline = function() return true end
    T.eq((opts.still()), false, "sem Wi-Fi: não começa")
    Main.offline, Bg.run, plug.vaultCloudRef = offline0, run0, ref0
    Main._vault_running, Main._downloads = nil, nil
end

T.suite("7.24: sem o Conductor, como antes")
package.loaded["storefront_conductor"] = nil
local r = job("a")
T.eq(forks, 1, "o processo abre na hora")
finishProc(1); advance(1)
T.ok(r.n == 1 and r.ok and r.res.v == "a", "e o resultado volta")
T.eq(Memory.text(50 * 1024), "Memory Conductor (Storefront): ausente · 50 MB livres", "Diagnóstico: ausente")
T.ok(package.loaded["storefront_conductor"] == nil, "o Repouso não carrega o do Storefront")

T.suite("7.24: Conductor velho, quebrado ou desligado")
local C = fake(1)
job("b"); T.eq(forks, 2, "API 1: não usa"); T.eq(#C.reqs, 0, "nem pede a vez")
T.ok(Memory.text():find("não usa", 1, true), "Diagnóstico diz que a versão não serve")
finishProc(2); advance(1)
C = fake(3); C.requestSlot = function() error("quebrou") end
r = job("c"); T.eq(forks, 3, "requestSlot com erro: o processo abre assim mesmo")
finishProc(3); advance(1); T.ok(r.ok and r.n == 1, "e o resultado volta uma vez")
C = fake(3); C.registerPlugin = function() error("quebrou") end; C.isManagingOtherPlugins = nil
T.ok(Memory.conductor() == C, "registerPlugin com erro não atrapalha")
T.ok(Memory.text():find("presente", 1, true), "nem uma função que falta no Diagnóstico")

for _, v in ipairs({ 2, 3 }) do
    T.suite("7.24: Conductor com a API " .. v)
    C = fake(v)
    local f0 = forks
    r = job("clima")
    T.eq(#C.reqs, 1, "pede a vez"); T.eq(forks, f0, "e não abre o processo antes dela")
    T.eq(C.reqs[1].priority, "idle_bg", "automático: em segundo plano")
    T.eq(C.reqs[1].plugin, "repouso", "com o nome do plugin")
    T.ok(Bg.busy(), "esperando a vez conta como ocupado")
    C.go(1); T.eq(forks, f0 + 1, "na vez, o processo abre")
    finishProc(forks); advance(1)
    T.ok(r.n == 1 and r.ok, "o resultado volta"); T.eq(C.released, 1, "e a vez é devolvida")
    advance(300); T.eq(C.released, 1, "uma vez só"); T.ok(not Bg.busy(), "nada esperando")

    r = job("lento", nil, 5); C.go(2); advance(10)
    T.ok(r.n == 1 and r.res == "tempo esgotado" and C.released == 2, "tempo esgotado: devolve a vez")
    r = job("cancelada"); C.go(3); r.h.cancel("cancelada"); advance(0)
    T.ok(r.n == 1 and r.res == "cancelada" and C.released == 3, "cancelada por você: devolve a vez")
    r = job("na fila"); r.h.cancel("cancelada"); advance(0)
    T.ok(r.n == 1 and r.res == "cancelada" and C.cancelled > 0, "cancelada na fila: sai dela")
    f0 = forks; C.go(4); T.eq(forks, f0, "e uma vez atrasada não abre o processo")

    r = job("para dormir"); C.go(5); C.reqs[5].cancel("suspend")
    T.eq(r.n, 0, "bloqueando: nada roda dentro do aviso do Conductor")
    T.ok(procs[forks].killed, "o processo para"); advance(0)
    T.ok(r.n == 1 and r.later and r.res == "Kindle bloqueado", "fica para depois")
    r = job("no fim"); C.go(6); finishProc(forks); C.reqs[6].cancel("low_memory"); advance(1)
    T.ok(r.ok and not procs[forks].killed, "a resposta que já tinha chegado vale")
    r = job("recusada"); C.reqs[7].on_rejected("low_memory"); C.reqs[7].on_rejected("low_memory"); advance(0)
    T.ok(r.n == 1 and r.later and r.res == "pouca memória", "recusada: um aviso só, para depois")
    f0 = forks
    r = job("acordado"); C.reqs[8].on_rejected("suspended")
    T.eq(forks, f0 + 1, "o Conductor ficou dormindo com o Kindle acordado: do jeito de antes")
    finishProc(forks); advance(1); T.ok(r.ok and r.n == 1, "e o resultado volta")
    Main._suspended = true
    r = job("dormindo"); C.reqs[9].on_rejected("suspended"); advance(0); Main._suspended = nil
    T.ok(r.later and r.n == 1, "dormindo mesmo: para depois")

    f0 = forks
    r = job("pedida", { asked = true }); T.eq(C.reqs[10].priority, "interactive_bg", "o que você pediu vem antes")
    advance(Bg.ASKED_WAIT - 1); T.eq(forks, f0, "espera a vez")
    advance(1); T.eq(forks, f0 + 1, "no máximo 20 s: começa assim mesmo")
    C.go(10); T.eq(forks, f0 + 1, "a vez atrasada não repete o trabalho")
    finishProc(forks); advance(1); T.ok(r.ok and r.n == 1, "e o resultado volta uma vez")
    r = job("espera"); advance(Bg.IDLE_WAIT)
    T.ok(r.n == 1 and r.later and forks == f0 + 1, "o automático sem vez fica para depois")
    r = job("igual"); local r2 = job("igual"); advance(0)
    T.ok(r2.later and r2.n == 1 and r.n == 0, "o mesmo trabalho automático espera uma vez só")
    local r3, r4 = job("Mindwtr: concluir", { asked = true }), job("Mindwtr: concluir", { asked = true }); advance(0)
    T.ok(r3.n == 0 and r4.n == 0, "dois pedidos seus com o mesmo nome continuam os dois")
    Bg.cancelAll("desligando"); advance(0)
    T.ok(r.n == 1 and r3.n == 1 and r4.n == 1 and not Bg.busy(), "desligando: a fila também sai")
    f0 = forks
    r = job("fora de hora", { still = function() return false, "livro aberto" end }); C.go(#C.reqs); advance(0)
    T.ok(forks == f0 and r.later and r.res == "livro aberto", "a vez veio com um livro aberto: para depois")
    refuse = true
    r = job("sem fork"); C.go(#C.reqs); advance(0)
    T.ok(r.n == 1 and not r.ok, "o processo não abriu na vez: avisa")
    C.requestSlot = function(o) o.run(function() C.released = C.released + 1 end); return {} end
    local rel = C.released
    r = job("sem fork na hora"); advance(200)
    T.ok(r.h == nil and r.n == 0 and C.released == rel + 1, "sem fila e sem fork: nil, e quem chamou roda aqui")
    refuse = false
end

T.suite("7.24: a atualização automática sem vez")
C = fake(3)
plug.calendarUrls = function() return { "https://exemplo.invalido/a.ics", "https://exemplo.invalido/b.ics" } end
local over, shown = false, #S.shown
plug:setSetting("last_fetch", nil)
plug:download(true, "agenda", false, function() over = true end)
T.eq(C.reqs[1] and C.reqs[1].priority, "idle_bg", "pede a vez para a primeira etapa")
C.reqs[1].on_rejected("low_memory"); advance(5)
T.ok(over and #C.reqs == 1, "sem vez: as outras etapas não tentam")
T.eq(tonumber(plug:getSetting("last_fetch")) or 0, 0, "e continua devendo: tenta na próxima atualização")
T.eq(#S.shown, shown, "sem mensagem na tela")
plug:download(false, "agenda", false)
T.eq(C.reqs[2].priority, "interactive_bg", "a que você pede vem antes")
Bg.cancelAll("cancelada"); advance(5)

T.suite("7.24: memória devolvida")
for _, m in ipairs({ "repouso_handtext", "repouso_handnote_notes", "repouso_vaultnav", "repouso_vaultindex", "repouso_rss",
    "repouso_cards_data" }) do require(m) end
local freed = {}
local function spy(mod, name)
    local m, real = package.loaded[mod], package.loaded[mod][name]
    T.ok(type(real) == "function", mod .. "." .. name .. " existe")
    m[name] = function(...) freed[name] = (freed[name] or 0) + 1; return real(...) end
end
spy("repouso_handtext", "release"); spy("repouso_handnote_notes", "forget"); spy("repouso_vaultnav", "invalidate")
spy("repouso_vaultindex", "release"); spy("repouso_rss", "invalidate"); spy("repouso_cards_data", "reset")
spy("repouso_main", "dropSpareCovers")
Main.current = plug
local tpl = "books"
plug.currentLockTemplate = function() return tpl end
local dirty = 0
UIM.setDirty = function() dirty = dirty + 1 end
Memory.reclaim("soft")
T.ok(freed.release == 2 and freed.forget and freed.invalidate == 2 and freed.reset and freed.dropSpareCovers,
    "soft: solta o que se refaz")
freed, tpl = {}, "almanac"; Memory.reclaim("soft")
T.eq(freed.invalidate, 1, "o Almanaque do bloqueio fica com as manchetes")
UIM._window_stack = { { widget = { name = "repouso_screen" } } }
freed = {}; Memory.reclaim("soft"); T.ok(next(freed) == nil, "soft com o painel aberto: nada")
Memory.reclaim("critical"); T.ok(freed.release == 1 and freed.forget, "critical: solta, menos o índice da janela aberta")
T.eq(dirty, 0, "e não redesenha nada")
T.ok(Memory.foreground(), "janela do Repouso aberta: em uso")
UIM._window_stack, Main._prep_until = {}, nil
T.ok(not Memory.foreground(), "sem janela nem preparo: não")
plug:scheduleWarm(5); T.ok(Memory.foreground(), "preparo do bloqueio marcado: em uso")
local auto, mine = job("automático"), job("meu", { asked = true })
T.eq(plug:onMemoryReclaim("critical"), nil, "o pedido de memória passa para os outros plugins")
advance(0)
T.ok(auto.later and auto.n == 1 and mine.n == 0, "critical: o automático para, o que você pediu continua")
Bg.cancelAll(); advance(0)
local Index = require("repouso_vaultindex")
Index.load(TESTDIR .. "/indice.lua"); T.ok(Index.release(), "índice sem nada por gravar: sai")
T.eq(Index.release(), false, "de novo: nada a fazer")

T.suite("7.24: capas: ficam as do bloqueio")
local ui0 = plug.ui
local BA, reads = require("repouso_bookadvisor"), {}
local real_cover = BA.getCover
BA.getCover = function(f) reads[f] = (reads[f] or 0) + 1; return { getWidth = function() return 10 end, getHeight = function() return 10 end } end
local function covers() for _, f in ipairs({ "/l/a", "/l/b", "/l/c" }) do Main._getCover(f) end end
covers(); Main._lock_files = nil; Main.dropSpareCovers(); covers()
T.eq(reads["/l/a"], 1, "sem retrato do bloqueio ainda: nenhuma sai")
Main._lock_files, plug.ui = { ["/l/a"] = true }, { document = { file = "/l/c" } }
Main.dropSpareCovers(); covers(); plug.ui = ui0
T.ok(reads["/l/a"] == 1 and reads["/l/c"] == 1, "a do bloqueio e a do livro aberto ficam")
T.eq(reads["/l/b"], 2, "as outras saem")
BA.getCover = real_cover

T.suite("7.24: as ações dos outros plugins, como o KOReader as guarda")
local function boxed(f) return setmetatable({}, { __call = function(_, ...) local ok, v = pcall(f, ...); return ok and v end }) end
T.ok(Safe.callable(boxed(print)) and Safe.callable(print) and not Safe.callable({}) and not Safe.callable("x"), "callable")
local calls = {}
local IA = { name = "filemanagerink-away", onInkAwayOpen = boxed(function(s) s:openCanvas() end),
    onInkAwayLibrary = boxed(function(s) s:openCanvas(true) end) }
function IA.openCanvas(_, lib) calls[#calls + 1] = tostring(lib) end
plug.ui = { ["ink-away"] = IA }
T.ok(plug:inkAway() == IA, "o Ink Away é encontrado")
plug.watchInkAwayClose = function() end
plug:openHandnote(true); T.eq(calls[1], "true", "abre a biblioteca dele")
local HU, own = require("repouso_handnote_ui"), 0
local real_open = HU.open
HU.open = function() own = own + 1; return true end
IA.openCanvas = function() error("quebrou") end
plug:openHandnote(true); T.eq(own, 1, "com erro no Ink Away, abre o caderno do Repouso")
HU.open = real_open
package.preload["ui/event"] = package.preload["ui/event"] or function()
    return { new = function(_, name) return { name = name } end }
end
local Panels = require("repouso_panels")
local answer = true
local AI = { onAskAIRecap = boxed(function() return true end), handleEvent = function() return answer end }
plug.ui = { document = { file = "/l/a.epub" }, assistant = AI }
T.ok(Panels.assistantFor(plug, "/l/a.epub") == AI and Panels.askAssistantRecap(plug, "/l/a.epub"), "AI Assistant: pede o resumo")
answer = false; shown = #S.shown
T.eq(Panels.askAssistantRecap(plug, "/l/a.epub"), false, "erro escondido pelo KOReader conta como erro")
T.eq(#S.shown, shown + 1, "com aviso")
plug.ui = ui0
local g = require("repouso_rss").groupsFromReader({ accounts = { Casa = {
    feeds = { { title = "Solto", url = "https://example.com/s.xml" } },
    groups = { { title = "Hortas", feeds = { { title = "Plantas", url = "https://example.com/p.xml" } } } } } } })
T.ok(#g == 2 and g[1].title == "Hortas" and g[2].title == "Casa" and g[2].feeds[1].title == "Solto", "RSS: feeds fora dos grupos")

T.suite("7.24: com o Conductor de verdade")
local dir
for _, d in ipairs({ os.getenv("STOREFRONT_DIR") or "", "../storefront.koplugin", "../ext/storefront.koplugin/storefront.koplugin" }) do
    local f = d ~= "" and io.open(d .. "/storefront_conductor.lua", "r")
    if f then f:close(); dir = dir or d end
end
if not dir then print("  (sem o Storefront ao lado: pulado)"); return end
package.path = package.path .. ";" .. dir .. "/?.lua"
package.loaded["json"] = package.loaded["json"] or require("json_mini")
package.loaded["storefront_conductor"] = nil
local okc, R = pcall(require, "storefront_conductor")
T.ok(okc, "carrega: " .. tostring(okc or R))
if not okc then return end
local mem = TESTDIR .. "/meminfo"
local function free(mb)
    local f = io.open(mem, "w")
    f:write(string.format("MemTotal: 1024000 kB\nMemFree: %d kB\nMemAvailable: %d kB\n", mb * 1024, mb * 1024)); f:close()
end
free(200)
R._setProcRoot(TESTDIR .. "/semproc"); R.setMeminfoPath(mem); R.setClock(function() return clock end)
R.setManageOtherPlugins(false); R.installHooks()
r = job("um"); local r2 = job("dois")
T.eq(R.getStats().slots_requested, 2, "as duas pedem a vez")
local base = forks
advance(5); T.eq(forks, base, "uma por vez")
finishProc(forks); advance(5); T.eq(forks, base + 1, "a segunda depois da primeira"); T.ok(r.ok, "com o resultado")
finishProc(forks); advance(5); T.ok(r2.ok and r2.n == 1, "e o dela")
T.eq(R.getActiveSubprocessCount(), 0, "nenhum processo esquecido")
free(10); r = job("apertado"); advance(1)
T.ok(r.later and r.n == 1 and forks == base + 1, "10 MB livres: o automático fica para depois")
r = job("pedido", { asked = true }); advance(Bg.ASKED_WAIT + 1)
T.eq(forks, base + 2, "o que você pediu roda"); finishProc(forks); advance(3); T.ok(r.ok, "até o fim")
free(200); advance(20)
r = job("dormir"); advance(3); local busy = forks
R.onSuspend(); T.ok(procs[busy].killed and r.n == 0, "bloqueou: o automático para, sem trabalho no meio do bloqueio")
advance(1); T.ok(r.later and r.n == 1, "e fica para depois"); R.onResume(); advance(5)
-- cuidando dos outros plugins: o relógio não espera
R.setManageOtherPlugins(true)
local Stand = assert(loadstring("local U, log, cost = ...; local function tick() cost(); log() end; return function(d) U:scheduleIn(d, tick) end",
    "@plugins/repouso.koplugin/lib/repouso_stand.lua"))
local fired
local arm = Stand(UIM, function() fired = clock end, function() clock = clock + 0.5 end)
UIM._window_stack, Main._prep_until = {}, nil
arm(60); advance(61) -- meio segundo para desenhar: aprendido como pesado
R.requestSlot({ plugin = "outro", task = "baixando", lease_s = 900, run = function() end }); advance(3)
arm(60); local due = clock + 60; advance(63)
T.ok(fired < due, "sem janela aberta, um temporizador pesado é segurado enquanto outro plugin trabalha")
advance(40); T.ok(fired >= due and fired <= due + 32, "por até 30 s")
UIM._window_stack = { { widget = { name = "repouso_stand" } } }
arm(60); due = clock + 60; advance(61); T.ok(math.abs(fired - due - 0.5) < 0.1, "relógio de mesa aberto: na hora")
UIM._window_stack = {}
Main._prep_until = os.time() + 60
arm(60); due = clock + 60; advance(61); T.ok(math.abs(fired - due - 0.5) < 0.1, "preparo do bloqueio: na hora")
