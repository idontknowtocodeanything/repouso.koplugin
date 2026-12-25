--[[--
7.26: "Automática", o modelo da tela de descanso que escolhe, a cada bloqueio,
um dos modelos que já existem. O primeiro que servir:
  1. um compromisso com hora em andamento, ou que começa em até 3 horas: Compromisso;
  2. um livro aberto: Livro;
  3. senão, o Dia (com capas ou em faixas: o último usado). Das 20 h em diante,
     sem os itens de dia todo de hoje: sem mais nada hoje, amanhã vem primeiro.
Decidido só com o que está na memória, na hora de montar (bloqueio, prévia ou
retrato); com o Kindle bloqueado nada muda sozinho. Os ajustes gravados são os
do Dia: um erro aqui, ou uma versão anterior, mostra o Dia.
(O antigo "modelo por horário" pedia uma escolha para cada parte do dia; aqui
não há o que ajustar.)
Carregado por main.lua, depois de repouso_context e repouso_modes.
]]
return function(Dashboard)
local View = require("repouso_view")

Dashboard.AUTO_SOON = 3 * 3600 -- "daqui a pouco"
Dashboard.AUTO_EVENING = 20 -- a hora em que o dia todo de hoje já passou

--- O modelo da vez. `day`: o Dia escolhido ("sheet" ou "full").
--- focusEvents é quem desenha o Compromisso: decide-se pelo que ele mostraria.
function Dashboard.autoPick(events, now, reading, day)
    local first = (View.focusEvents(events, now, 2) or {})[1]
    if first and not first.all_day and first.start <= now + Dashboard.AUTO_SOON then return "agenda" end
    return reading and "reading" or day
end

--- A agenda do Dia à noite: saem os itens de dia todo de hoje (as tarefas com
--- prazo ficam); o que continua amanhã passa para amanhã.
function Dashboard.autoEvening(events, now)
    local d = os.date("*t", now)
    if d.hour < Dashboard.AUTO_EVENING then return events end
    local tomorrow = os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 }
    local today, later = {}, {}
    for _, e in ipairs(events or {}) do
        if (e.start or 0) >= tomorrow then
            later[#later + 1] = e
        elseif not e.all_day or e.is_task then
            today[#today + 1] = e
        elseif (e.finish or e.start) > tomorrow then
            -- (`whole`: o toque abre o compromisso com as datas dele)
            table.insert(later, 1, setmetatable({ start = tomorrow, whole = e }, { __index = e }))
        end
    end
    for _, e in ipairs(later) do today[#today + 1] = e end
    return today
end

--- O modelo que vale agora, com os dados da memória. Qualquer erro: o Dia.
function Dashboard:autoLockKey(now)
    local day = self:lockBaseMode()
    local ok, key = pcall(function()
        local events = {}
        if self:sectionEnabled("agenda") then
            local urls, labels = self:calendarUrls()
            local days = self:getSetting("days_ahead")
            events = require("repouso_calendarstore").upcoming(self:icsDir(), urls, days, now, labels)
            events = self:filterCalendars(self:dropSyncedEvents(events), now)
            events = self:withTaskEvents(events, now, now + Dashboard.AUTO_SOON, now)
        end
        return Dashboard.autoPick(events, now, self:isReading(true), day)
    end)
    if not ok then require("logger").warn("Repouso: tela de descanso automática:", key) end
    return ok and key or day
end

local build = Dashboard.buildContext
--- Os dados da tela com os ajustes de outro modelo, sem gravar nada.
local function buildAs(self, key)
    local over = Dashboard.lockSettings(key)
    local own, base = rawget(self, "getSetting"), self.getSetting
    self._lock_over = over
    self.getSetting = function(p, k)
        if over[k] ~= nil then return over[k] end
        return base(p, k)
    end
    local ok, ctx = pcall(build, self, "screensaver")
    self.getSetting, self._lock_over = own, nil
    if not ok then error(ctx, 0) end
    return ctx
end

--- (`_auto_key`: o retrato pede um modelo de cada vez)
function Dashboard:buildContext(mode)
    if mode ~= "screensaver" or self:currentMode("lock") ~= "smart" then return build(self, mode) end
    local now = os.time()
    local key = self._auto_key or self:autoLockKey(now)
    Dashboard.diag.auto_lock = key
    if key == "agenda" or key == "reading" then
        local ok, ctx = pcall(buildAs, self, key)
        if ok then return ctx end
        require("logger").warn("Repouso: tela de descanso automática:", ctx)
        Dashboard.diag.auto_lock = self:lockBaseMode()
    end
    local ctx = build(self, mode)
    local ok, events = pcall(Dashboard.autoEvening, ctx.events, ctx.now or now)
    if ok then ctx.events = events end
    return ctx
end

--- O retrato do bloqueio (acordado): deixa na memória o que cada modelo que
--- pode sair vai usar; o Dia por último, com as capas dele.
function Dashboard:lockSnapshotContext()
    if self:currentMode("lock") ~= "smart" then return self:buildContext("screensaver") end
    local keys = { "agenda", self:lockBaseMode() }
    if self:isReading(true) then table.insert(keys, 2, "reading") end
    local ok, ctx
    for _, key in ipairs(keys) do
        self._auto_key = key
        ok, ctx = pcall(self.buildContext, self, "screensaver")
    end
    self._auto_key = nil
    if not ok then error(ctx, 0) end
    return ctx
end

--- A tela de descanso pode mostrar esta parte (em algum dos modelos)? Para os preparos.
function Dashboard:lockMayShow(key)
    if self:shows("screensaver", key) then return true end
    if self:currentMode("lock") ~= "smart" or not self:sectionEnabled(key) then return false end
    for _, k in ipairs(Dashboard.MODE_BY_KEY.reading.lock) do if k == key then return true end end
    return false
end
end
