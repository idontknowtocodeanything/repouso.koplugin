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

function Dashboard:_warmCaches()
    if self._closed then return end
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
        if self:getSetting("show_stats") ~= false then pcall(Extras.Stats.get, {}) end
    end)
    -- 5.4.2: lendo: estatísticas do livro e capa atual prontos para o bloqueio
    pcall(self.warmReading, self)
    if not ok then logger.warn("Repouso: pré-cálculo:", err) end
    pcall(require, "repouso_popup") -- 7.24: o bloqueio pergunta por janelas abertas: já lido do disco
    -- 6.0: e o retrato do bloqueio (tudo o que a tela de descanso vai ler)
    pcall(self.prepareLockSnapshot, self)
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

function Dashboard:scheduleWarm(secs)
    expected(secs or 5)
    if self._warm_fn then UIManager:unschedule(self._warm_fn) end
    self._warm_fn = function() self._warm_fn = nil; Dashboard.whenIdle(function()
        -- fechou ou bloqueou enquanto esperava: o próximo agendamento refaz
        if self._closed or Dashboard._suspended then return end
        self:warmCaches()
    end) end
    UIManager:scheduleIn(secs or 5, self._warm_fn)
end

-- Ao fechar o livro a instância do leitor some: usa a que estiver viva depois.
function Dashboard.scheduleWarmAny(secs)
    expected(secs or 3)
    UIManager:scheduleIn(secs or 3, function()
        Dashboard.whenIdle(function()
            local p = Dashboard.findInstance()
            if p then p:warmCaches() end
        end)
    end)
end
end
