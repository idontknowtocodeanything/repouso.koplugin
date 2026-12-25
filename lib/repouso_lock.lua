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
local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end

return function(Dashboard)

---------------------------------------------------------------------------
-- Marcas da suspensão: cada etapa da tela de descanso grava onde está.
-- Se o aparelho reiniciar no meio, a próxima suspensão vê a etapa
-- incompleta e usa o modo seguro (sem ícones e sem capas).
---------------------------------------------------------------------------
function Dashboard:stepFile()
    return CalendarStore.cacheDir(self:icsDir()) .. "/suspensao.txt"
end

--- 7.3: grava só quando a etapa muda ("montando" e "ok": 2 gravações por
--- bloqueio; antes eram 3, com "exibindo").
function Dashboard:markStep(step)
    if step == Dashboard._step_written then return end
    pcall(function()
        -- as pastas só precisam ser criadas uma vez por sessão
        if not Dashboard._step_dir_ok then
            CalendarStore.ensureDir(self:icsDir())
            lfs.mkdir(CalendarStore.cacheDir(self:icsDir()))
            Dashboard._step_dir_ok = true
        end
        local f = io.open(self:stepFile(), "w")
        if f then f:write(step); f:close(); Dashboard._step_written = step end
    end)
end

--[==[ 7.3: um lugar só para a hora do bloqueio: o rodapé diz "Bloqueado às
     21:47 · aperte o botão de ligar para voltar" (com a Hora na tela de
     descanso "bloqueado às"). Sem hora ("none") ou com o relógio grande
     ("clock", que já é a hora): "Bloqueado · …". O texto de como voltar vem
     do main.lua (Dashboard.unlockHint de antes). ]==]
do
    local baseHint = Dashboard.unlockHint
    if type(baseHint) == "function" and not Dashboard._unlock_hint_base then
        Dashboard._unlock_hint_base = baseHint
        function Dashboard.unlockHint(now, clock)
            local s = baseHint()
            if not now or (clock ~= nil and clock ~= "lock") then return s end
            local rest = type(s) == "string" and s:match("^.- · (.*)$")
            if not rest then return s end
            return string.format(T("Bloqueado às %s"), os.date("%H:%M", now)) .. " · " .. rest
        end
    end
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

--- 6.0: o bloqueio só usa o que está na memória (Safe.locking). O que
--- precisou ser lido na hora fica anotado para o Diagnóstico.
function Dashboard:showAsScreensaver(ss)
    Safe.locking, Safe.lock_misses = true, nil
    local ok, err = pcall(self._showAsScreensaver, self, ss)
    Safe.locking = false
    Dashboard.diag.lock_misses, Dashboard.diag.lock_at = Safe.lock_misses, os.time()
    Safe.lock_misses = nil
    if not ok then error(err, 0) end
end

function Dashboard:_showAsScreensaver(ss)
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
    local reading = self:isReading(true)
    Dashboard.lock_light = reading or nil
    Dashboard.diag.lock_light = Dashboard.lock_light
    if reading then
        local okm, tight, mb = pcall(Dashboard.memoryTight)
        if okm and tight then
            Dashboard.tight_memory = true
            Dashboard.diag.tight_memory = mb
            Log.info(string.format("bloqueio com livro aberto e %s MB livres: só capas já preparadas", tostring(mb)))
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
        -- 7.3: espera acordar para gravar (nada de disco antes de dormir)
        self:setSoft("safe_screensaver", unfinished)
        logger.warn("Repouso: a última suspensão parou em", unfinished, "- usando modo seguro")
        Log.warn("a última suspensão parou em \"" .. tostring(unfinished) .. "\": modo seguro ligado")
    end
    unfinished = self:getSetting("safe_screensaver")
    Dashboard.diag.safe_mode = unfinished or nil
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local function simpleView()
        -- 7.26.1: na Automática, a segunda tentativa é o Dia, não o modelo que falhou
        self._auto_key = self:lockBaseMode()
        Dashboard.diag.auto_lock, Dashboard.diag.auto_why = self._auto_key, "versão simples: a tela escolhida falhou ou modo seguro"
        Dashboard.diag.auto_at = os.time()
        local okc, ctx = pcall(self.buildContext, self, "screensaver")
        self._auto_key = nil
        if not okc then error(ctx, 0) end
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
            -- 5.8: a capa pequena preparada para o bloqueio (não é nossa: não libera)
            local lc = book and book.file and self:getSetting("show_covers") ~= false
                and Dashboard.lockCover and Dashboard.lockCover(book.file)
            if lc then
                book.cover, book.cover_owned = lc, false
            elseif book and book.file and self:getSetting("show_covers") ~= false and not Dashboard.low_memory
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
    -- 7.26: a receita aberta (quem a abriu já leu este módulo do disco)
    local RecipeLock, view, painted = package.loaded["repouso_recipe_lock"], nil, nil
    if RecipeLock then view, painted = RecipeLock.build(self, bg, unfinished) end
    if painted then
        lap("receita")
    elseif unfinished then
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
    -- 7.3: sem a marca "exibindo" (uma gravação a menos antes de dormir)
    ss.screensaver_widget = ScreenSaverWidget:new{
        widget = painted,
        background = bg,
        covers_fullscreen = true,
    }
    ss.screensaver_widget.modal = true
    ss.screensaver_widget.dithered = true
    ss.screensaver_widget._repouso = true -- 6.1: para a janela de toque ao acordar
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
                UIManager:nextTick(
                    function() Safe.call("toque na tela de descanso", plugin.runAction, plugin, action) end
                )
            end
            return r ~= false
        end
    end
    -- como o KOReader: toques liberados, para o fechamento não se confundir
    pcall(UIManager.setIgnoreTouchInput, UIManager, false)
    -- 7.5: "modal" põe a tela de descanso no topo: uma janela do Repouso
    -- aberta (que é modal) não fica mais por cima dela
    ss.screensaver_widget.modal = true
    UIManager:show(ss.screensaver_widget, "full")
    Dashboard.lockOnTop()
    -- garante que a tela seja pintada antes de o aparelho dormir
    pcall(UIManager.forceRePaint, UIManager)
    -- espera o e-ink terminar de desenhar: sem o framework do Kindle nada
    -- segura o sono, e outros plugins (ex.: exportação do Tomedown ao
    -- bloquear) ocupam o KOReader logo em seguida; sem esperar, o Kindle
    -- podia dormir com a página do livro ainda na tela
    pcall(UIManager.waitForVSync, UIManager)
    lap("tela")
    -- 7.31: a imagem pronta basta: os textos e ícones montados saem da memória já, não ao acordar
    if view and view.free then pcall(view.free, view) end
    Dashboard.lock_light = nil
    self:markStep("ok")
    Dashboard.diag.timing_ms = nowMs() - t0
    Dashboard.diag.timing_at = os.time()
    Dashboard.diag.timing = Dashboard.timingText(timing, Dashboard.diag.timing_ms)
end

--- 5.5: prévia da tela de descanso: monta como no bloqueio (com um livro
--- aberto, no modo leve) e mostra em tela cheia, sem bloquear o aparelho.
--- Um toque (ou qualquer botão) fecha. Não usa o ScreenSaverWidget do
--- KOReader, que ao fechar avisa os outros plugins de que o aparelho acordou.
function Dashboard:previewLock()
    local reading = self:isReading(true)
    Dashboard.lock_light = reading or nil
    -- 6.0: como no bloqueio, só o que está na memória
    Safe.locking = true
    local okv, view = pcall(function() return DashboardView.build(self:buildContext("screensaver")) end)
    Safe.locking = false
    Dashboard.lock_light = nil
    if not okv then
        UIManager:show(InfoMessage:new{ text = T("Erro ao montar a tela de descanso:") .. "\n" .. tostring(view) })
        return nil
    end
    local bg = self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE
    local okp, painted = pcall(Dashboard.prepaint, view, bg)
    if view.free then pcall(view.free, view) end
    if not okp then
        UIManager:show(InfoMessage:new{ text = T("Erro ao montar a tela de descanso:") .. "\n" .. tostring(painted) })
        return nil
    end
    local InputContainer = require("ui/widget/container/inputcontainer")
    local GestureRange = require("ui/gesturerange")
    local Geom = require("ui/geometry")
    local Screen = Device.screen
    local dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local w = InputContainer:new{
        dimen = dimen,
        covers_fullscreen = true,
        ges_events = Device:isTouchDevice() and {
            Tap = { GestureRange:new{ ges = "tap", range = dimen } },
        } or nil,
        key_events = Device:hasKeys() and { Close = { { Device.input.group.Any } } } or nil,
        painted,
    }
    w.onTap = function(widget) UIManager:close(widget, "full"); return true end
    w.onClose = w.onTap
    UIManager:show(w, "full")
    Log.info("prévia da tela de descanso" .. (reading and " (livro aberto, modo leve)" or ""))
    return w
end

--- Monta a tela de descanso fora da tela e mede, sem bloquear o aparelho.
function Dashboard:lockTest()
    local t0 = nowMs()
    local timing, last = {}, t0
    local function lap(name) local t = nowMs(); timing[#timing + 1] = { name, t - last }; last = t end
    -- 6.0: os dados como no bloqueio (da memória)
    Safe.locking = true
    local okc, ctx = pcall(self.buildContext, self, "screensaver")
    Safe.locking = false
    if not okc then error(ctx, 0) end
    lap("dados")
    local view = DashboardView.build(ctx)
    lap("montagem")
    local painted = Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
    lap("desenho")
    pcall(painted.free, painted)
    if view.free then pcall(view.free, view) end
    return Dashboard.timingText(timing, nowMs() - t0)
end

--- Monta a tela de descanso `n` vezes com os dados reais: média, melhor e
--- pior caso, e quanto de memória sobrou. Nada aparece na tela.
function Dashboard:lockBenchmark(n)
    n = n or 10
    local times = {}
    local before = Dashboard.memAvailableKB and Dashboard.memAvailableKB() or nil
    for i = 1, n do
        local t0 = nowMs()
        -- 6.0: os dados como no bloqueio (da memória)
        Safe.locking = true
        local okc, ctx = pcall(self.buildContext, self, "screensaver")
        Safe.locking = false
        if not okc then error(ctx, 0) end
        local view = DashboardView.build(ctx)
        local painted =
            Dashboard.prepaint(view, self:isDarkRender() and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE)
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
        string.format(
            "média %d ms · melhor %d ms · pior %d ms",
            math.floor(r.avg + 0.5),
            math.floor(r.best + 0.5),
            math.floor(r.worst + 0.5)
        ),
        string.format(
            "primeira %d ms (as seguintes reaproveitam o que já foi calculado)",
            math.floor(r.first + 0.5)
        ),
    }
    if r.mem_before and r.mem_after then
        lines[#lines + 1] = string.format(
            "memória livre: %d MB antes, %d MB depois",
            math.floor(r.mem_before / 1024),
            math.floor(r.mem_after / 1024)
        )
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = r.worst > 2000
            and "Lento: experimente desligar as capas ou os ícones do clima, ou o modelo Compromisso."
        or "Tudo certo: ao bloquear soma-se cerca de meio segundo da atualização do e-ink."
    return table.concat(lines, "\n")
end

function Dashboard:lockBenchmarkInteractive()
    UIManager:show(InfoMessage:new{ text = require("repouso_i18n").T("Medindo a tela de descanso (10 vezes)…"), timeout = 1 })
    UIManager:scheduleIn(1.2, function()
        -- uma montagem com o tempo de cada etapa, depois as 10
        local okt, steps = pcall(self.lockTest, self)
        local ok, r = pcall(self.lockBenchmark, self, 10)
        local text = ok and Dashboard.benchmarkText(r) or ("Erro ao medir:\n" .. tostring(r))
        if okt then text = "Uma montagem: " .. steps .. "\n\n" .. text end
        if ok then
            Log.info(
                string.format(
                    "desempenho: média %d ms, pior %d ms",
                    math.floor(r.avg + 0.5),
                    math.floor(r.worst + 0.5)
                )
            )
        end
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
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    if delay == "gesture" then return false, "modo \"desbloquear com gesto\": proteção padrão" end
    return true
end

--- 5.5: reserva para "manter a tela como está" quando o Repouso falhou.
--- Liga só a mensagem do KOReader (fundo e texto como o usuário configurou;
--- sem texto próprio, "Bloqueado"). Devolve true se ligou.
function Dashboard.fallbackMessage(ss)
    if type(ss) ~= "table" or ss.screensaver_type ~= "disable" or ss.show_message then return false end
    -- a mensagem do KOReader expande o texto com o bookinfo da tela aberta
    if not (ss.ui and ss.ui.bookinfo) then return false end
    ss.show_message = true
    ss.event_message = ss.event_message or T("Bloqueado · aperte o botão de ligar para voltar")
    Dashboard.diag.fallback_message = true
    Log.warn("bloqueio: a tela do Repouso falhou e a proteção do KOReader está em \"manter a tela como está\": "
        .. "mostrando a mensagem de bloqueio")
    return true
end

--- 5.8: quantas vezes o Repouso pode se pôr de novo por cima de outro plugin
--- que interceptou a tela de descanso depois dele. Sem limite, dois plugins
--- que querem ficar por cima se envolviam a cada bloqueio, e a cadeia de
--- chamadas crescia sem fim. Passado o limite, o outro fica por cima (e
--- chama o Repouso por baixo, como qualquer interceptação).
Dashboard.REWRAP_MAX = 3
Dashboard._rewraps = {}
function Dashboard.mayWrap(kind, previous)
    if not previous then return true end -- primeira vez nesta sessão
    local n = Dashboard._rewraps[kind] or 0
    if n >= Dashboard.REWRAP_MAX then
        if n == Dashboard.REWRAP_MAX then
            Dashboard._rewraps[kind] = n + 1
            Log.warn("outro plugin também intercepta a tela de descanso (" .. kind .. "): o Repouso deixa ele por cima")
            Dashboard.diag.rewrap_limit = kind
        end
        return false
    end
    Dashboard._rewraps[kind] = n + 1
    return true
end

--- 7.10.2: um aviso que já estava na tela desce para baixo da tela de
--- descanso; confere de novo 2 e 10 s depois (só memória, sem disco).
function Dashboard.lockOnTop()
    local function sweep()
        if not Device.screen_saver_mode then return end
        local ok, n, lock = pcall(function() return require("repouso_popup").belowLock() end)
        if ok and n > 0 and lock then UIManager:setDirty(lock, "ui") end
    end
    sweep()
    for _, s in ipairs({ 2, 10 }) do pcall(UIManager.scheduleIn, UIManager, s, sweep) end
end

function Dashboard.patchScreensaver()
    -- 7.5.1: toda tela de descanso (a do Repouso e a do próprio KOReader)
    -- fica acima das janelas modais do Repouso; a 7.5.0 só marcava a nossa
    local okW, SSW = pcall(require, "ui/widget/screensaverwidget")
    if okW and type(SSW) == "table" and SSW.modal ~= true then SSW.modal = true end
    local ok, Screensaver = pcall(require, "ui/screensaver")
    if not ok or type(Screensaver) ~= "table" or type(Screensaver.show) ~= "function" then return end
    -- preparo (setup): com o Repouso assumindo, o KOReader NÃO renderiza a
    -- capa do livro aberto em tamanho real (vários MB que ficavam na memória
    -- junto com a tela do Repouso e, com o livro aberto, esgotavam a RAM do
    -- Kindle). Se a tela do Repouso falhar, o preparo original roda antes da
    -- proteção padrão.
    if type(Screensaver.setup) == "function" and Screensaver.setup ~= Dashboard._setup_wrapper
        and Dashboard.mayWrap("setup", Dashboard._setup_wrapper) then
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
    Dashboard.patchScreensaverClose(Screensaver)
    if Screensaver.show == Dashboard._wrapper then return end
    if not Dashboard.mayWrap("show", Dashboard._wrapper) then return end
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
            -- 5.5: no crash.log, para saber se o Repouso estava no bloqueio
            logger.info("Repouso: bloqueio começou (" .. diag.where .. ")")
            local ok2, err = pcall(plugin.showAsScreensaver, plugin, ss)
            logger.info("Repouso: bloqueio terminou:", ok2 and "ok" or "erro")
            Dashboard.lock_light = nil -- mesmo se falhou: o painel acordado decodifica capas
            if ok2 then
                diag.last_result = diag.minimal and "tela de emergência exibida (a normal falhou)"
                    or "tela de repouso exibida"
                Log.info(
                    "bloqueio ("
                        .. diag.where
                        .. "): tela de repouso"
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
        -- 5.5: o Repouso falhou e a proteção do KOReader está em "manter a
        -- tela como está": sem isso ficava a página do livro e parecia que o
        -- bloqueio nem tinha acontecido. Mostra a mensagem de bloqueio do
        -- próprio KOReader (o ajuste do usuário não muda).
        if takes then pcall(Dashboard.fallbackMessage, ss) end
        local ok3, r1, r2 = pcall(inner, ss, ...)
        ss._repouso_passthrough = nil
        if ok3 and ss.screensaver_widget then pcall(Dashboard.lockOnTop) end
        if not ok3 then error(r1, 0) end
        return r1, r2
    end
    Dashboard._wrapper = wrapper
    Screensaver.show = wrapper
end

--[[ 6.1: janela de toque ao acordar. No padrão do KOReader (Proteção de tela
     › Manter a tela de descanso: "não manter"), a tela de descanso fecha no
     instante em que o aparelho acorda, e um toque nela nunca chegava: os
     toques no livro, na agenda e no clima eram ignorados. Com a tela do
     Repouso na frente, ela fica alguns segundos depois de acordar: um toque
     num item abre o item, um toque fora volta ao que estava aberto, e o
     botão de ligar bloqueia de novo, como no "manter por N segundos" do
     próprio KOReader (que é o caminho usado aqui). Nada muda nas
     configurações do KOReader. Devolve os segundos, ou nil para fechar na hora. ]]
function Dashboard.tapWindowSecs(ss)
    if type(ss) ~= "table" then return nil end
    local w = ss.screensaver_widget
    if type(w) ~= "table" or not w._repouso or ss.screensaver_lock_widget then return nil end
    if not (Device.isTouchDevice and Device:isTouchDevice()) then return nil end
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    -- "tocar para sair" e "manter por N s" já deixam tocar
    if delay ~= nil and delay ~= "disable" then return nil end
    local plugin = Dashboard.findInstance()
    if not plugin or not plugin:getSetting("tap_actions") then return nil end
    local secs = tonumber(plugin:getSetting("lock_tap_secs"))
    if not secs or secs <= 0 then return nil end
    return math.min(30, secs)
end

function Dashboard.patchScreensaverClose(Screensaver)
    if type(Screensaver.close) ~= "function" or type(Screensaver.close_widget) ~= "function" then return end
    if Screensaver.close == Dashboard._close_wrapper then return end
    if not Dashboard.mayWrap("close", Dashboard._close_wrapper) then return end
    local inner = Screensaver.close
    local wrapper = function(ss, ...)
        local okw, secs = pcall(Dashboard.tapWindowSecs, ss)
        if okw and secs then
            local oks = pcall(UIManager.scheduleIn, UIManager, secs, ss.close_widget, ss)
            if oks then
                ss.delayed_close = true
                Dashboard.diag.tap_window = secs
                return nil -- como no "manter por N s" do KOReader: a tela ainda está aberta
            end
        end
        return inner(ss, ...)
    end
    Dashboard._close_wrapper = wrapper
    Screensaver.close = wrapper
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

--- 5.8: o lipc-probe roda em segundo plano e é encerrado em 4 s. O KOReader
--- nunca espera por ele: antes ele era lido na hora (io.popen) e, se o
--- lipc-probe não respondesse ao acordar, o KOReader ficava parado na tela
--- de bloqueio até um reinício manual. A lista só vale se o lipc-probe
--- terminou sozinho (encerrado no meio, a lista podia vir cortada).
Dashboard.KAF_PROBE = "/tmp/repouso-kaf.txt"
Dashboard.KAF_WAIT = 5

function Dashboard.kafProbeCommand(path)
    return string.format("(rm -f %s %s.part; lipc-probe -l > %s.part 2>/dev/null & p=$!; "
        .. "(sleep 4; kill $p; sleep 1; kill -9 $p) >/dev/null 2>&1 & wait $p && mv -f %s.part %s; rm -f %s.part) "
        .. ">/dev/null 2>&1 &",
        path, path, path, path, path, path)
end

--- Lê (e apaga) a lista pronta do lipc-probe; nil se ele não terminou.
function Dashboard.readKafProbe(path)
    path = path or Dashboard.KAF_PROBE
    local f = io.open(path, "r")
    if not f then return nil end
    local out = f:read("*a")
    f:close()
    os.remove(path)
    return out
end

--- O serviço do framework está na lista `out` do lipc-probe? (nil se não dá para saber)
function Dashboard.kafPresent(out)
    if type(out) ~= "string" or out == "" then return nil end
    if out:find("com.lab126.kaf", 1, true) then return true end
    -- 5.4.3: "ausente" só quando a lista veio de verdade (tem outros serviços
    -- do Kindle); uma lista vazia ou cortada não autoriza recriar
    if not out:find("com.lab126.", 1, true) then return nil end
    return false
end

--- Recria o serviço "framework iniciado" se ele sumiu, pela lista `out`
--- do lipc-probe. Devolve o que fez.
function Dashboard.keepFrameworkFlag(out)
    if not Dashboard.noFramework() then return "com framework" end
    if not (Device.isKindle and Device:isKindle()) then return "não é Kindle" end
    local st = Dashboard.kaf_state
    local present = Dashboard.kafPresent(out)
    if present ~= false then
        st.last = present and "presente" or "sem lipc-probe"
        return st.last
    end
    local okl, lipc = pcall(require, "liblipclua")
    if not okl or not lipc then st.last = "sem liblipclua"; return st.last end
    if st.handle then pcall(st.handle.close, st.handle); st.handle, st.prop = nil, nil end
    local h = lipc.init("com.lab126.kaf")
    if not h then
        st.last = "falhou ao registrar"
        Log.warn("sem framework: não deu para recriar o serviço do framework")
        return st.last
    end
    local prop = h:register_int_property("frameworkStarted", "r")
    prop.value = 1
    -- referências guardadas: sem elas o coletor de lixo derrubaria o serviço
    st.handle, st.prop = h, prop
    st.count = (st.count or 0) + 1
    st.last = "recriado"
    Log.info(
        string.format(
            "sem framework: serviço do framework recriado (%dª vez) — bloqueio e botão de ligar voltam a funcionar",
            st.count
        )
    )
    return st.last
end

--- Ao acordar sem framework: dispara o lipc-probe em segundo plano e decide
--- `KAF_WAIT` segundos depois, com a lista pronta (sem nunca esperar por ele).
function Dashboard.checkFrameworkFlag()
    if not Dashboard.noFramework() then return "com framework" end
    if not (Device.isKindle and Device:isKindle()) then return "não é Kindle" end
    local ok = pcall(os.execute, Dashboard.kafProbeCommand(Dashboard.KAF_PROBE))
    if not ok then return "sem lipc-probe" end
    UIManager:scheduleIn(Dashboard.KAF_WAIT, function()
        if Dashboard._suspended then return end -- dormiu de novo: o próximo despertar confere
        local out = Dashboard.readKafProbe()
        if not out then
            Dashboard.kaf_state.last = "lipc-probe sem resposta"
            Log.warn("sem framework: o lipc-probe não respondeu em 4 s; nada foi mexido")
            return
        end
        pcall(Dashboard.keepFrameworkFlag, out)
    end)
    return "conferindo"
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
