--[[--
Tela de descanso (Kindle bloqueado): interceptação da proteção de tela do
KOReader, montagem com proteção contra erros, modo seguro, tela de
emergência, medição do tempo e diagnóstico. Fica fora do main.lua para que
o caminho do bloqueio seja pequeno e fácil de revisar.
]]
local Blitbuffer = require("ffi/blitbuffer")
local CalendarStore = require("repouso_calendarstore")
local DashboardView = require("repouso_view")
local Device = require("device")
local InfoMessage = require("ui/widget/infomessage")
local Log = require("repouso_log")
local Safe = require("repouso_safe")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

return function(Dashboard)

---------------------------------------------------------------------------
-- Marcas da suspensão: cada etapa da tela de descanso grava onde está.
-- Se o aparelho reiniciar no meio, a próxima suspensão vê a etapa
-- incompleta e usa o modo seguro (sem ícones e sem capas).
---------------------------------------------------------------------------
function Dashboard:stepFile()
    return CalendarStore.cacheDir(self:icsDir()) .. "/suspensao.txt"
end

function Dashboard:markStep(step)
    pcall(function()
        -- as pastas só precisam ser criadas uma vez por sessão
        if not Dashboard._step_dir_ok then
            CalendarStore.ensureDir(self:icsDir())
            lfs.mkdir(CalendarStore.cacheDir(self:icsDir()))
            Dashboard._step_dir_ok = true
        end
        local f = io.open(self:stepFile(), "w")
        if f then f:write(step); f:close() end
    end)
end

--- Etapa em que a última suspensão parou, se não terminou ("ok").
function Dashboard:unfinishedStep()
    local f = io.open(self:stepFile(), "r")
    if not f then return nil end
    local step = f:read("*l")
    f:close()
    if step and step ~= "" and step ~= "ok" then return step end
    return nil
end

-- Relógio em milissegundos para medir o bloqueio (tempo real, não de CPU).
local okSocket, socket = pcall(require, "socket")
local gettime = okSocket and type(socket) == "table" and socket.gettime or nil
local function nowMs()
    if gettime then return gettime() * 1000 end
    return os.clock() * 1000
end
Dashboard.nowMs = nowMs

--[[--
Pinta a tela uma única vez numa imagem fora da tela. Um erro aparece aqui,
antes de mostrar qualquer coisa; e a imagem pronta é o que vai para a tela,
em vez de pintar tudo de novo (antes a tela era desenhada duas vezes).
]]
function Dashboard.prepaint(view, bg)
    local Screen = Device.screen
    local w, h = Screen:getWidth(), Screen:getHeight()
    local bb = Blitbuffer.new(w, h, Screen.bb and Screen.bb:getType() or nil)
    local ok, err = pcall(function()
        bb:fill(bg or Blitbuffer.COLOR_WHITE)
        view:paintTo(bb, 0, 0)
    end)
    if not ok then bb:free(); error(err, 0) end
    local Widget = require("ui/widget/widget")
    local Geom = require("ui/geometry")
    local pw = Widget:new{ dimen = Geom:new{ x = 0, y = 0, w = w, h = h }, bb = bb,
        repouso_hits = view.repouso_hits }
    function pw:getSize() return self.dimen end
    function pw:paintTo(target, x, y)
        if not self.bb then return end
        self.dimen.x, self.dimen.y = x, y
        target:blitFrom(self.bb, x, y, 0, 0, self.dimen.w, self.dimen.h)
    end
    function pw:free()
        if self.bb then self.bb:free(); self.bb = nil end
    end
    pw.onCloseWidget = pw.free
    return pw
end

function Dashboard:showAsScreensaver(ss)
    local ScreenSaverWidget = require("ui/widget/screensaverwidget")
    local t0 = nowMs()
    -- como o KOReader: a tela de descanso é em retrato. Lendo em paisagem,
    -- gira antes de montar; o ScreenSaverWidget devolve a rotação ao fechar.
    pcall(function()
        local Screen = Device.screen
        local rot = Screen:getRotationMode()
        if rot and rot % 2 == 1 and Screen.DEVICE_ROTATED_UPRIGHT then
            Device.orig_rotation_mode = rot
            Screen:setRotationMode(Screen.DEVICE_ROTATED_UPRIGHT)
        else
            Device.orig_rotation_mode = nil
        end
    end)
    -- pouca memória (livro grande aberto): solta o que dá antes de montar
    pcall(Dashboard.relieveMemory)
    -- 5.4: livro aberto e memória apertada: este bloqueio sai sem capas
    Dashboard.tight_memory = nil
    -- 5.4.2: livro aberto: bloqueio leve. Sem abrir o banco de estatísticas
    -- (o KOReader e outros plugins gravam nele ao bloquear) e sem decodificar
    -- capas: só o que foi preparado com o aparelho acordado.
    local reading = self:isReading()
    Dashboard.lock_light = reading or nil
    Dashboard.diag.lock_light = Dashboard.lock_light
    if reading then
        local okm, tight, mb = pcall(Dashboard.memoryTight)
        if okm and tight then
            Dashboard.tight_memory = true
            Dashboard.diag.tight_memory = mb
            Log.info(string.format("bloqueio com livro aberto e %s MB livres: sem capas desta vez", tostring(mb)))
        end
    end
    local timing = {}
    Dashboard.diag.timing, Dashboard.diag.timing_ms = nil, nil
    local function lap(name)
        local t = nowMs()
        table.insert(timing, { name, t - (timing.last or t0) })
        timing.last = t
    end
    local unfinished = self:unfinishedStep()
    if unfinished then
        -- fica ligado até ser desligado no menu
        self:setSetting("safe_screensaver", unfinished)
        logger.warn("Repouso: a última suspensão parou em", unfinished, "- usando modo seguro")
        Log.warn("a última suspensão parou em \"" .. tostring(unfinished) .. "\": modo seguro ligado")
    end
    unfinished = self:getSetting("safe_screensaver")
    Dashboard.diag.safe_mode = unfinished or nil
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local function simpleView()
        local ctx = self:buildContext("screensaver")
        ctx.current_book, ctx.show_covers, ctx.show_icons = nil, false, false
        return DashboardView.build(ctx)
    end
    -- último recurso antes da imagem do KOReader: data, hora do bloqueio e bateria
    local function minimalPaint(err)
        Dashboard.diag.last_error = tostring(err)
        Dashboard.diag.minimal = true
        Log.warn("bloqueio: versão simples também falhou, usando a de emergência: " .. tostring(err))
        self:markStep("montando (emergência)")
        local cap
        pcall(function() local pd = Device:getPowerDevice(); cap = pd and pd:getCapacity() end)
        bg = Blitbuffer.COLOR_WHITE
        -- o livro que está sendo lido: título (só de configurações já salvas)
        -- e capa (do cache do KOReader); cada passo protegido
        local book
        if self:getSetting("show_current") ~= false then
            pcall(function()
                local cur = require("repouso_bookadvisor").current(self.ui)
                if cur and cur.title then book = { title = cur.title, author = cur.author_text, file = cur.file } end
            end)
            if book and book.file and self:getSetting("show_covers") ~= false and not Dashboard.low_memory
                and not Dashboard.tight_memory and not Dashboard.lock_light then
                -- capa nova, direto do cache de capas do KOReader (como a tela
                -- de descanso do próprio KOReader), sem passar pelo cache do painel
                pcall(function()
                    local bb = require("repouso_bookadvisor").getCover(book.file)
                    if bb then book.cover, book.cover_owned = bb, true end
                end)
            end
        end
        local okv, v = pcall(DashboardView.buildMinimal, os.time(), cap, book)
        if okv then
            local okp, p = pcall(Dashboard.prepaint, v, bg)
            if okp then lap("emergência"); return v, p end
        end
        -- até o livro falhou: só data, hora e bateria
        v = DashboardView.buildMinimal(os.time(), cap)
        lap("emergência")
        return v, Dashboard.prepaint(v, bg)
    end
    local function simpleOrMinimal()
        local ok, v, p = pcall(function()
            local sv = simpleView()
            return sv, Dashboard.prepaint(sv, bg)
        end)
        if ok then return v, p end
        return minimalPaint(v)
    end
    Dashboard.diag.minimal = nil
    self:markStep("montando")
    local view, painted
    if unfinished then
        view, painted = simpleOrMinimal()
        lap("montagem e desenho")
    else
        local ok, err = pcall(function()
            local ctx = self:buildContext("screensaver")
            lap("dados")
            view = DashboardView.build(ctx)
            lap("montagem")
            painted = Dashboard.prepaint(view, bg)
            lap("desenho")
        end)
        if not ok then
            -- segunda tentativa, mínima: sem livro atual, capas e ícones
            Dashboard.diag.last_error = tostring(err)
            logger.warn("Repouso: erro ao montar a tela de descanso, tentando versão simples:", err)
            Log.warn("bloqueio: erro ao montar, usando a versão simples: " .. tostring(err))
            self:markStep("montando (simples)")
            view, painted = simpleOrMinimal()
            lap("versão simples")
        end
    end
    Device.screen_saver_mode = true
    self:markStep("exibindo")
    ss.screensaver_widget = ScreenSaverWidget:new{
        widget = painted,
        background = bg,
        covers_fullscreen = true,
    }
    ss.screensaver_widget.modal = true
    ss.screensaver_widget.dithered = true
    -- tocar num livro / na agenda / no clima ao desbloquear já abre o item
    if self:getSetting("tap_actions") then
        local widget, plugin = ss.screensaver_widget, self
        local orig_tap = widget.onTap
        widget.onTap = function(w, arg, ges)
            -- descobrir a área tocada é protegido; desbloquear acontece sempre
            local okh, action = pcall(Dashboard.hitAt, view.repouso_hits, ges and ges.pos)
            if not okh then action = nil end
            Dashboard.diag.last_tap = action and "tela de descanso: área tocada" or "tela de descanso: fora das áreas"
            local r = orig_tap and orig_tap(w, arg, ges)
            if action then
                -- logo depois que a proteção fechar (sem espera fixa)
                if action.open then Dashboard.markBusy(20) end
                UIManager:nextTick(function() Safe.call("toque na tela de descanso", plugin.runAction, plugin, action) end)
            end
            return r ~= false
        end
    end
    -- como o KOReader: toques liberados, para o fechamento não se confundir
    pcall(UIManager.setIgnoreTouchInput, UIManager, false)
    UIManager:show(ss.screensaver_widget, "full")
    -- garante que a tela seja pintada antes de o aparelho dormir
    pcall(UIManager.forceRePaint, UIManager)
    -- espera o e-ink terminar de desenhar: sem o framework do Kindle nada
    -- segura o sono, e outros plugins (ex.: exportação do Tomedown ao
    -- bloquear) ocupam o KOReader logo em seguida; sem esperar, o Kindle
    -- podia dormir com a página do livro ainda na tela
    pcall(UIManager.waitForVSync, UIManager)
    lap("tela")
    Dashboard.lock_light = nil
    self:markStep("ok")
    Dashboard.diag.timing_ms = nowMs() - t0
    Dashboard.diag.timing_at = os.time()
    Dashboard.diag.timing = Dashboard.timingText(timing, Dashboard.diag.timing_ms)
end

--- Monta a tela de descanso fora da tela e mede, sem bloquear o aparelho.
function Dashboard:lockTest()
    local t0 = nowMs()
    local timing, last = {}, t0
    local function lap(name) local t = nowMs(); timing[#timing + 1] = { name, t - last }; last = t end
    local ctx = self:buildContext("screensaver")
    lap("dados")
    local view = DashboardView.build(ctx)
    lap("montagem")
    local painted = Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
    lap("desenho")
    pcall(painted.free, painted)
    if view.free then pcall(view.free, view) end
    return Dashboard.timingText(timing, nowMs() - t0)
end

function Dashboard:lockTestInteractive()
    local ok, res = pcall(self.lockTest, self)
    local text
    if ok then
        text = "Tela de descanso montada em " .. res
            .. ".\n\nAo bloquear de verdade soma-se a atualização da tela (cerca de meio segundo no e-ink)."
        Log.info("teste do bloqueio: " .. res)
    else
        text = "Erro ao montar a tela de descanso:\n" .. tostring(res)
    end
    UIManager:show(InfoMessage:new{ text = text })
end

--- Monta a tela de descanso `n` vezes com os dados reais: média, melhor e
--- pior caso, e quanto de memória sobrou. Nada aparece na tela.
function Dashboard:lockBenchmark(n)
    n = n or 10
    local times = {}
    local before = Dashboard.memAvailableKB and Dashboard.memAvailableKB() or nil
    for i = 1, n do
        local t0 = nowMs()
        local ctx = self:buildContext("screensaver")
        local view = DashboardView.build(ctx)
        local painted = Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
        pcall(painted.free, painted)
        if view.free then pcall(view.free, view) end
        times[i] = nowMs() - t0
    end
    collectgarbage("collect")
    local after = Dashboard.memAvailableKB and Dashboard.memAvailableKB() or nil
    local sum, best, worst = 0, math.huge, 0
    for _, t in ipairs(times) do
        sum = sum + t
        best = math.min(best, t)
        worst = math.max(worst, t)
    end
    return { n = n, avg = sum / n, best = best, worst = worst, first = times[1],
        mem_before = before, mem_after = after }
end

function Dashboard.benchmarkText(r)
    local lines = {
        string.format("%d montagens da tela de descanso:", r.n),
        string.format("média %d ms · melhor %d ms · pior %d ms", math.floor(r.avg + 0.5), math.floor(r.best + 0.5), math.floor(r.worst + 0.5)),
        string.format("primeira %d ms (as seguintes reaproveitam o que já foi calculado)", math.floor(r.first + 0.5)),
    }
    if r.mem_before and r.mem_after then
        lines[#lines + 1] = string.format("memória livre: %d MB antes, %d MB depois", math.floor(r.mem_before / 1024), math.floor(r.mem_after / 1024))
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = r.worst > 2000 and "Lento: experimente desligar as capas ou os ícones do clima, ou o modelo Mínima."
        or "Tudo certo: ao bloquear soma-se cerca de meio segundo da atualização do e-ink."
    return table.concat(lines, "\n")
end

function Dashboard:lockBenchmarkInteractive()
    UIManager:show(InfoMessage:new{ text = "Medindo a tela de descanso (10 vezes)…", timeout = 1 })
    UIManager:scheduleIn(1.2, function()
        local ok, r = pcall(self.lockBenchmark, self, 10)
        local text = ok and Dashboard.benchmarkText(r) or ("Erro ao medir:\n" .. tostring(r))
        if ok then Log.info(string.format("desempenho: média %d ms, pior %d ms", math.floor(r.avg + 0.5), math.floor(r.worst + 0.5))) end
        UIManager:show(InfoMessage:new{ text = text })
    end)
end

--- "bloqueio: 420 ms (dados 120 · montagem 90 · desenho 60 · tela 150)"
function Dashboard.timingText(timing, total)
    local parts = {}
    for _, p in ipairs(timing) do
        table.insert(parts, string.format("%s %d", p[1], math.floor(p[2] + 0.5)))
    end
    return string.format("%d ms (%s)", math.floor(total + 0.5), table.concat(parts, " · "))
end

-- Diagnóstico da última suspensão (exibido no menu)
Dashboard.diag = { last_call = nil, last_result = nil, last_error = nil, where = nil }

--[[--
Envolve Screensaver.show e garante que o nosso invólucro seja o mais externo.
Se outro plugin envolver depois de nós, envolvemos de novo por cima: o nosso
trata a suspensão e só repassa para os demais quando estiver desligado.
]]
--- O Repouso assume esta tela de descanso? (motivo, para o diagnóstico)
-- Só na suspensão comum: desligar/reiniciar (event = "poweroff"/"reboot")
-- e "desbloquear com gesto" ficam com o KOReader.
function Dashboard.takesOver(plugin, event)
    if event then return false, "desligando/reiniciando: proteção padrão" end
    if not plugin then return false, "plugin não encontrado: proteção padrão" end
    if not plugin:getSetting("screensaver_enabled") then return false, "desligada no menu: proteção padrão" end
    if Dashboard.paused_session then return false, "pausada até reiniciar o KOReader: proteção padrão" end
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    if delay == "gesture" then return false, "modo \"desbloquear com gesto\": proteção padrão" end
    return true
end

function Dashboard.patchScreensaver()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    if not ok or type(Screensaver) ~= "table" or type(Screensaver.show) ~= "function" then return end
    -- preparo (setup): com o Repouso assumindo, o KOReader NÃO renderiza a
    -- capa do livro aberto em tamanho real (vários MB que ficavam na memória
    -- junto com a tela do Repouso e, com o livro aberto, esgotavam a RAM do
    -- Kindle). Se a tela do Repouso falhar, o preparo original roda antes da
    -- proteção padrão.
    if type(Screensaver.setup) == "function" and Screensaver.setup ~= Dashboard._setup_wrapper then
        local inner_setup = Screensaver.setup
        Dashboard._inner_setup = inner_setup
        local setup_wrapper
        setup_wrapper = function(ss, event, event_message, ...)
            ss._repouso_skipped_setup = nil
            local okt, takes = pcall(function() return Dashboard.takesOver(Dashboard.findInstance(), event) end)
            if not (okt and takes) or ss._repouso_passthrough then
                return inner_setup(ss, event, event_message, ...)
            end
            local okr, ReaderUI = pcall(require, "apps/reader/readerui")
            local okf, FileManager = pcall(require, "apps/filemanager/filemanager")
            ss.ui = (okr and ReaderUI.instance) or (okf and FileManager.instance) or nil
            if not ss.ui then return inner_setup(ss, event, event_message, ...) end
            ss.prefix, ss.event_message, ss.overlay_message = "", event_message, nil
            ss.show_message, ss.screensaver_type = false, "repouso"
            ss.image, ss.image_file = nil, nil
            ss._repouso_skipped_setup = { event, event_message }
        end
        Dashboard._setup_wrapper = setup_wrapper
        Screensaver.setup = setup_wrapper
    end
    if Screensaver.show == Dashboard._wrapper then return end
    local inner = Screensaver.show
    local wrapper
    wrapper = function(ss, ...)
        -- um invólucro nosso mais externo já decidiu repassar: este só repassa
        if ss._repouso_passthrough then
            return inner(ss, ...)
        end
        local diag = Dashboard.diag
        diag.last_call = os.time()
        local plugin = Dashboard.findInstance()
        diag.where = plugin and plugin.ui and plugin.ui.document and "livro aberto" or "biblioteca"
        local skipped = ss._repouso_skipped_setup
        ss._repouso_skipped_setup = nil
        local event = ss.prefix and ss.prefix ~= "" and ss.prefix:gsub("_$", "") or nil
        local takes, why = Dashboard.takesOver(plugin, event)
        if takes then
            -- uma imagem que outro plugin tenha preparado não vai ser usada, mas
            -- NÃO é liberada aqui: ela pode ser do cache desse plugin, e liberar
            -- memória que outro ainda usa derruba o KOReader (Segmentation fault).
            -- Só soltamos a referência; o coletor libera se ninguém mais usar.
            -- (O nosso preparo já não faz a capa do KOReader.)
            ss.image = nil
            local ok2, err = pcall(plugin.showAsScreensaver, plugin, ss)
            Dashboard.lock_light = nil -- mesmo se falhou: o painel acordado decodifica capas
            if ok2 then
                diag.last_result = diag.minimal and "tela de emergência exibida (a normal falhou)" or "tela de repouso exibida"
                Log.info("bloqueio (" .. diag.where .. "): tela de repouso"
                    .. (diag.safe_mode and " em modo seguro" or "")
                    .. (diag.timing and (" em " .. diag.timing) or ""))
                return
            end
            diag.last_error = tostring(err)
            diag.last_result = "erro: proteção padrão"
            Log.err("bloqueio: falhou, usando a proteção padrão: " .. tostring(err))
            logger.warn("Repouso: falha na tela de descanso, usando a padrão:", err)
            ss.screensaver_widget = nil
        else
            diag.last_result = why
        end
        ss._repouso_passthrough = true
        -- o preparo foi pulado: roda o original agora, para a proteção padrão ter o que mostrar
        if skipped and Dashboard._inner_setup then
            pcall(Dashboard._inner_setup, ss, skipped[1], skipped[2])
        end
        local ok3, r1, r2 = pcall(inner, ss, ...)
        ss._repouso_passthrough = nil
        if not ok3 then error(r1, 0) end
        return r1, r2
    end
    Dashboard._wrapper = wrapper
    Screensaver.show = wrapper
end

---------------------------------------------------------------------------
-- Modo sem framework: o Kindle só manda ao KOReader os avisos de bloquear
-- e acordar (e só obedece ao botão de ligar) enquanto existe o serviço
-- "com.lab126.kaf" com frameworkStarted = 1. O KOReader cria esse serviço
-- uma vez, ao abrir; o Kindle o derruba quando dorme. Depois do primeiro
-- sono, a tela de descanso não aparecia mais e o botão parava. Ao acordar
-- o Repouso confere e, se sumiu, cria de novo
-- (como o plugin SuspendHack).
---------------------------------------------------------------------------
Dashboard.kaf_state = {}

--- O serviço do framework existe agora? (lipc-probe; nil se não deu para ver)
function Dashboard.kafPresent()
    local p = io.popen("lipc-probe -l 2>/dev/null", "r")
    if not p then return nil end
    local out = p:read("*a") or ""
    p:close()
    if out == "" then return nil end
    if out:find("com.lab126.kaf", 1, true) then return true end
    -- 5.4.3: "ausente" só quando a lista veio de verdade (tem outros serviços
    -- do Kindle); uma lista vazia ou cortada não autoriza recriar
    if not out:find("com.lab126.", 1, true) then return nil end
    return false
end

--- Recria o serviço "framework iniciado" se ele sumiu. Devolve o que fez.
function Dashboard.keepFrameworkFlag()
    if not Dashboard.noFramework() then return "com framework" end
    if not (Device.isKindle and Device:isKindle()) then return "não é Kindle" end
    local st = Dashboard.kaf_state
    local present = Dashboard.kafPresent()
    if present ~= false then
        st.last = present and "presente" or "sem lipc-probe"
        return st.last
    end
    local okl, lipc = pcall(require, "liblipclua")
    if not okl or not lipc then st.last = "sem liblipclua"; return st.last end
    if st.handle then pcall(st.handle.close, st.handle); st.handle, st.prop = nil, nil end
    local h = lipc.init("com.lab126.kaf")
    if not h then st.last = "falhou ao registrar"; Log.warn("sem framework: não deu para recriar o serviço do framework"); return st.last end
    local prop = h:register_int_property("frameworkStarted", "r")
    prop.value = 1
    -- referências guardadas: sem elas o coletor de lixo derrubaria o serviço
    st.handle, st.prop = h, prop
    st.count = (st.count or 0) + 1
    st.last = "recriado"
    Log.info(string.format("sem framework: serviço do framework recriado (%dª vez) — bloqueio e botão de ligar voltam a funcionar", st.count))
    return st.last
end

--- Antes de dormir: solta o nosso (o Kindle derrubaria; recriamos ao acordar).
function Dashboard.releaseFrameworkFlag()
    local st = Dashboard.kaf_state
    if st.handle then
        pcall(st.handle.close, st.handle)
        st.handle, st.prop = nil, nil
    end
end

end
