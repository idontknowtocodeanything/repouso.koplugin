--[[--
Preparo do bloqueio fora da hora: caches, adiamentos e agendamento.
Carregado por main.lua (mixin).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local CalendarStore = P.CalendarStore
local Extras = P.Extras
local Log = P.Log
local Mindwtr = P.Mindwtr
local RSS = P.RSS
local UIManager = P.UIManager
local Weather = P.Weather
local logger = P.logger

--[[ Pré-cálculo: varrer a pasta de livros e os grifos leva alguns segundos
     num Kindle. Fazemos isso logo depois de abrir/acordar/fechar um livro,
     para que a tela de descanso só leia o que já está pronto. ]]
--- 5.4: um lugar só para "esquecer o que foi calculado" (atualizar tudo,
--- importar configurações). O próximo uso relê dos arquivos; warmCaches
--- prepara de novo fora do bloqueio.
function Dashboard.invalidateCaches()
    Dashboard._prep = nil
    BookAdvisor.invalidate()
    Dashboard._tbr_memo = nil
    CalendarStore.invalidate()
    Weather.invalidate()
    pcall(Extras.Highlight.invalidate)
    Mindwtr.invalidate()
    pcall(RSS.invalidate)
end

--- Pré-cálculo com registro de atividade (5.5: se o KOReader fechar no meio,
--- a próxima abertura sabe que o Repouso estava preparando o bloqueio).
--- 5.6: antes de um preparo: pausado nesta sessão (o KOReader fechou no
--- meio de um preparo da vez passada) ou outro plugin ocupado / memória curta?
--- Ocupado: tenta de novo em 2 minutos, até 5 vezes; depois desiste até o
--- próximo gatilho (abrir/fechar livro, acordar). true = não preparar agora.
Dashboard.DEFER_SECS, Dashboard.DEFER_MAX = 120, 5
function Dashboard:holdWarm(kind)
    if Dashboard.quiet_session then return true end
    local okb, reason = pcall(Dashboard.othersBusy, self.ui)
    if not okb then reason = nil end
    local key = "_defer_" .. kind
    if not reason then self[key .. "_n"] = nil; return false end
    local n = (self[key .. "_n"] or 0) + 1
    local d = Dashboard.diag
    d.warm_deferred = { reason = reason, at = os.time(), n = (d.warm_deferred and d.warm_deferred.n or 0) + 1 }
    if n > Dashboard.DEFER_MAX then
        self[key .. "_n"] = nil
        Log.info("preparo deixado para depois (" .. reason .. ")")
        return true
    end
    self[key .. "_n"] = n
    pcall(logger.info, "Repouso: preparo adiado:", reason)
    if not self[key .. "_fn"] then
        self[key .. "_fn"] = function()
            self[key .. "_fn"] = nil
            Dashboard.whenIdle(function()
                if self._closed or Dashboard._suspended then return end
                if kind == "caches" then self:warmCaches() else self:warmReading() end
            end)
        end
        UIManager:scheduleIn(Dashboard.DEFER_SECS, self[key .. "_fn"])
    end
    return true
end

function Dashboard:warmCaches()
    if self._closed then return end
    if self:holdWarm("caches") then return end
    if type(self.withActivity) ~= "function" then return self:_warmCaches() end
    return self:withActivity("preparo do bloqueio", self._warmCaches, self)
end

--[[ 7.28: acordar só para ver a hora não refaz o preparo. Ele vale por até 10 min, se
     nada do que o bloqueio usa mudou. Na dúvida (nil), prepara. ]]
Dashboard.PREP_SECS = 600

--- O que o preparo leu, em um texto para comparar (umas poucas datas de arquivo).
--- nil: há algo que não dá para conferir sem ler tudo.
function Dashboard:prepSign(now)
    local d = Dashboard.diag
    if Dashboard.low_memory or Dashboard.quiet_session or self:getSetting("safe_screensaver") then return nil end
    if d.minimal or d.last_error or d.snapshot_error or #(d.lock_misses or {}) > 0 then return nil end
    if self:tasksSource() == "tasknotes" then return nil end -- as tarefas são notas do cofre
    local lfs = require("libs/libkoreader-lfs")
    local dir = self:icsDir()
    local out = {}
    local function add(v) out[#out + 1] = tostring(v) end
    local function mtime(path) add(lfs.attributes(path, "modification")) end
    -- a hora: o Dia muda às 20 h e à meia-noite
    add(os.date("%Y-%m-%d %H", now))
    add(Dashboard.settings_rev)
    add(require("repouso_safe").gen)
    -- a data da pasta muda com um arquivo novo ou trocado (também o do processo separado)
    mtime(dir)
    mtime(CalendarStore.cacheDir(dir))
    for _, name in ipairs({ "calendarios.txt", "feriados.txt" }) do mtime(dir .. "/" .. name) end
    if self:shows("screensaver", "handnote") or self:currentLockTemplate() == "handnote" then
        local HL = Dashboard.HandnoteLock
        if self:getSetting("handnote_lock_inkaway") ~= false and HL.inkAwayRoot() then return nil end
        mtime(dir .. "/maos")
        add(HL.rev)
    end
    if self:isReading(true) then
        local doc = self.ui and self.ui.document
        if not (doc and doc.file) then return nil end
        add(doc.file)
        local percent, page, pages = BookAdvisor.position(self.ui)
        add(percent); add(page); add(pages)
        local ann = self.ui.annotation and self.ui.annotation.annotations
        if type(ann) == "table" then
            add(#ann)
            local best = Extras.Highlight.latest(ann)
            add(type(best) == "table" and best.text or best)
        end
        local x = Dashboard.xrayModule(self.ui) -- o original ou o offline
        local people = x and x.characters
        add(type(people) == "table" and #people)
    else
        local memo = BookAdvisor._current_memo
        local file = memo and memo.meta and memo.meta.file
        if file then add(file); add(BookAdvisor.getStatus(file)) end
        if self:getSetting("next_source") ~= "algo" then
            add(table.concat((P.TbrList.get(self:getSetting("tbr_collection"))), "\n"))
        end
    end
    return table.concat(out, "\31")
end

--- O último preparo ainda serve? No fim, monta os dados de cada modelo que pode sair
--- como o bloqueio faria, só da memória: faltou algum, prepara.
function Dashboard:prepStillGood(now)
    now = now or os.time()
    local p, Safe = Dashboard._prep, require("repouso_safe")
    if not p or Safe.locking or now < p.at or now - p.at >= Dashboard.PREP_SECS then return false end
    local ok, sign = pcall(self.prepSign, self, now)
    if not ok or not sign or sign ~= p.sign then return false end
    local light, misses = Dashboard.lock_light, Safe.lock_misses
    Dashboard.lock_light = self:isReading(true) or nil
    Safe.locking, Safe.lock_misses = true, nil
    local okc, ctx = pcall(self.lockSnapshotContext, self)
    local missed = Safe.lock_misses
    Safe.locking, Safe.lock_misses, Dashboard.lock_light = false, misses, light
    self._auto_key = nil
    if not okc or missed then return false end
    local okv, ready = pcall(self.lockCoversReady, self, ctx)
    return okv and ready or false
end

function Dashboard:_warmCaches()
    if self._closed then return end
    Dashboard._prep = nil
    -- relê a lista "para ler" aqui (fora do bloqueio): coleções podem ter mudado
    Dashboard._tbr_memo = nil
    pcall(Dashboard.relieveMemory)
    local ok, err = pcall(function()
        pcall(self.taskSel, self, os.time()) -- 7.24: da fonte escolhida
        -- calendários: expande as repetições do dia agora, não na hora de bloquear
        if self:getSetting("show_agenda") then
            local urls, labels = self:calendarUrls()
            CalendarStore.upcoming(self:icsDir(), urls, self:getSetting("days_ahead"), os.time(), labels)
            -- agenda de 1 dia com "Amanhã" à noite: prepara também os 2 dias
            if Dashboard.agendaDays(self, 2) ~= tonumber(self:getSetting("days_ahead"))
                and (self:getSetting("show_tomorrow") or self:usesReadingTemplate()) then
                CalendarStore.upcoming(self:icsDir(), urls, 2, os.time(), labels)
            end
        end
        self:suggestions(false)
        pcall(self.yearGoal, self, os.time(), true)
        if self:lockWantsQuote() then
            self:todayQuote()
        end
        -- 5.3.1: estatísticas do dia (a 1ª consulta do dia varre 400 dias do
        -- banco de leitura): aqui, não no primeiro bloqueio do dia
        -- 7.28: uma consulta só: lendo, é a do livro (warmReading, abaixo); fora
        -- do livro, já com o que a tela de descanso mostra
        if self:getSetting("show_stats") ~= false and not self:isReading(true) then
            local opts = {}
            if self:shows("screensaver", "stats") then
                opts = self:statsOpts("screensaver", (self:currentAndExclude()))
            end
            pcall(Extras.Stats.get, opts)
        end
    end)
    -- 5.4.2: lendo: estatísticas do livro e capa atual prontos para o bloqueio
    pcall(self.warmReading, self)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
    pcall(require, "repouso_popup") -- 7.24: o bloqueio pergunta por janelas abertas: já lido do disco
    -- 6.0: e o retrato do bloqueio (tudo o que a tela de descanso vai ler)
    local oks, ctx = pcall(self.prepareLockSnapshot, self)
    if ok and oks and ctx then
        local at = os.time()
        local okg, sign = pcall(self.prepSign, self, at)
        Dashboard._prep = okg and sign and { at = at, sign = sign } or nil
    end
end


--[[ 4.6.1: o "ensaio" automático do bloqueio (4.5.0) saiu. Ele montava a
     tela de descanso inteira fora da tela logo depois de fechar um livro,
     junto com a tela inicial do SimpleUI, e no Kindle Basic 3 isso fechava
     o KOReader. O primeiro bloqueio volta a montar a tela na hora; o
     pré-cálculo acima (sugestões, agenda, trecho) continua. ]]

--- 7.24: um preparo do bloqueio está marcado: o Memory Conductor não o segura
--- (repouso_memory.lua).
local function expected(secs)
    Dashboard._prep_until = math.max(Dashboard._prep_until or 0, os.time() + secs + 30)
end

--- `wake`: ao acordar; não refaz o que ainda serve. Os outros pedidos sempre preparam
--- (e, se o Kindle for bloqueado antes, quem prepara é o próximo acordar).
function Dashboard:scheduleWarm(secs, wake)
    if not wake then Dashboard._prep = nil end
    expected(secs or 5)
    if self._warm_fn then UIManager:unschedule(self._warm_fn) end
    self._warm_fn = function() self._warm_fn = nil; Dashboard.whenIdle(function()
        -- fechou ou bloqueou enquanto esperava: o próximo agendamento refaz
        if self._closed or Dashboard._suspended then return end
        if wake and self:prepStillGood() then return end
        self:warmCaches()
    end) end
    UIManager:scheduleIn(secs or 5, self._warm_fn)
end

-- Ao fechar o livro a instância do leitor some: usa a que estiver viva depois.
function Dashboard.scheduleWarmAny(secs)
    Dashboard._prep = nil
    expected(secs or 3)
    UIManager:scheduleIn(secs or 3, function()
        Dashboard.whenIdle(function()
            local p = Dashboard.findInstance()
            if p and not Dashboard._suspended then p:warmCaches() end
        end)
    end)
end
end
