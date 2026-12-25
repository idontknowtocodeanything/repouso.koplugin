--[[--
7.26: "Automática", o modelo da tela de descanso que escolhe, a cada bloqueio,
um dos modelos que já existem. O primeiro que servir:
  1. um compromisso com hora em andamento, ou que começa em até 3 horas: Compromisso;
  2. um livro aberto: Livro, com detalhes ou só a capa (7.27: `auto_book`; "day": pula para o 3);
  3. senão, o Dia (com capas ou em faixas: o último usado). Das 20 h em diante,
     sem os itens de dia todo de hoje: sem mais nada hoje, amanhã vem primeiro.
Decidido só com o que está na memória, na hora de montar (bloqueio, prévia ou
retrato); com o Kindle bloqueado nada muda sozinho. Os ajustes gravados são os
do Dia: um erro aqui, ou uma versão anterior, mostra o Dia.
Carregado por main.lua, depois de repouso_context e repouso_modes.
]]
return function(Dashboard)
local View = require("repouso_view")

Dashboard.AUTO_SOON = 3 * 3600 -- "daqui a pouco"
Dashboard.AUTO_EVENING = 20 -- a hora em que o dia todo de hoje já passou

--- O modelo da vez. `day`: o Dia escolhido ("sheet" ou "full").
--- focusEvents é quem desenha o Compromisso: decide-se pelo que ele mostraria.
--- `book`: o modelo do livro aberto. Devolve também o porquê (para o Diagnóstico).
function Dashboard.autoPick(events, now, reading, day, book)
    local first = (View.focusEvents(events, now, 2) or {})[1]
    if first and not first.all_day and first.start <= now + Dashboard.AUTO_SOON then
        return "agenda", (first.start <= now and "compromisso em andamento, desde " or "compromisso às ")
            .. os.date("%H:%M", first.start)
    end
    if reading and book ~= day then return book or "reading", "livro aberto" end
    return day, reading and "livro aberto, com \"o Dia\" escolhido" or "nenhum compromisso em até 3 h nem livro aberto"
end

--- 7.27: o que a Automática mostra com um livro aberto: "reading", "cover" ou o Dia.
function Dashboard:autoBook()
    local v = self:getSetting("auto_book")
    if v == "day" then return self:lockBaseMode() end
    return v == "cover" and "cover" or "reading"
end

--- 7.27: perto da meia-noite, "1 dia à frente" também tem de ver a madrugada (e, à noite, amanhã).
local function daysAhead(self, now)
    local days = tonumber(self:getSetting("days_ahead")) or 7
    return os.date("*t", now).hour >= Dashboard.AUTO_EVENING and math.max(2, days) or days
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
    local ok, key, why = pcall(function()
        local events = {}
        if self:sectionEnabled("agenda") then
            local urls, labels = self:calendarUrls()
            local days = daysAhead(self, now)
            events = require("repouso_calendarstore").upcoming(self:icsDir(), urls, days, now, labels)
            events = self:filterCalendars(self:dropSyncedEvents(events), now)
            events = self:withTaskEvents(events, now, now + Dashboard.AUTO_SOON, now)
        end
        return Dashboard.autoPick(events, now, self:isReading(true), day, self:autoBook())
    end)
    if not ok then require("logger").warn("Repouso: tela de descanso automática:", key) end
    return ok and key or day, ok and why or "erro ao escolher"
end

local build = Dashboard.buildContext
--- Os dados da tela com os ajustes de outro modelo (`key`; nil: os gravados), sem gravar nada.
local function buildAs(self, key, now)
    local over = key and Dashboard.lockSettings(key) or {}
    over.days_ahead = daysAhead(self, now)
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
    local key = self._auto_key
    if not key then
        local why
        key, why = self:autoLockKey(now)
        Dashboard.diag.auto_lock, Dashboard.diag.auto_why, Dashboard.diag.auto_at = key, why, now
    end
    if key ~= self:lockBaseMode() then
        local ok, ctx = pcall(buildAs, self, key, now)
        if ok then return ctx end
        require("logger").warn("Repouso: tela de descanso automática:", ctx)
        if not self._auto_key then
            Dashboard.diag.auto_lock, Dashboard.diag.auto_why = self:lockBaseMode(), "erro no modelo escolhido"
        end
    end
    local ctx = buildAs(self, nil, now)
    local ok, events = pcall(Dashboard.autoEvening, ctx.events, ctx.now or now)
    if ok then ctx.events = events end
    return ctx
end

--- O retrato do bloqueio (acordado): deixa na memória o que cada modelo que
--- pode sair vai usar; o Dia por último, com as capas dele.
function Dashboard:lockSnapshotContext()
    if self:currentMode("lock") ~= "smart" then return self:buildContext("screensaver") end
    local keys = { "agenda", self:lockBaseMode() }
    local book = self:autoBook()
    if self:isReading(true) and book ~= keys[2] then table.insert(keys, 2, book) end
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
    for _, k in ipairs((Dashboard.MODE_BY_KEY[self:autoBook()] or {}).lock or {}) do if k == key then return true end end
    return false
end

--- 7.27: para o Diagnóstico: o que a Automática escolheu por último, e por quê.
function Dashboard:autoLockText()
    if self:currentMode("lock") ~= "smart" then return nil end
    local d = Dashboard.diag
    local m = Dashboard.MODE_BY_KEY[d.auto_lock or ""]
    if not m then return "ainda não escolheu" end
    return string.format("%s, às %s (%s)", Dashboard.modeFullName(m), os.date("%H:%M", d.auto_at or os.time()),
        d.auto_why or "?")
end

---------------------------------------------------------------- 7.27: o menu
Dashboard.AUTO_BOOK = { { "reading", "Com detalhes" }, { "cover", "Só a capa" }, { "day", "O Dia" } }
Dashboard.AUTO_DAY = { { "sheet", "Em faixas" }, { "full", "Com capas" } }

function Dashboard:autoBookKey()
    local v = self:getSetting("auto_book")
    return (v == "cover" or v == "day") and v or "reading"
end
--- O Dia da tela de descanso: o da Automática, ou o modelo fixo se for um Dia (senão, nil).
function Dashboard:lockDayKey()
    local k = self:lockBaseMode()
    return (k == "sheet" or k == "full") and k or nil
end
function Dashboard:setAutoBook(v)
    self:setSetting("auto_book", v)
    self:applyModes()
end
function Dashboard:setLockDay(k)
    if self:currentMode("lock") ~= "smart" then self:applyMode(k, nil, "lock"); return end
    self:setSetting("auto_day", k)
    self:applyModes()
end
--- 7.28: os modelos de Sempre o mesmo. O Dia é um só: faixas ou capas se escolhe na
--- linha Dia (aqui, vale o último usado).
function Dashboard:fixedList()
    local out, day, cur = {}, nil, self:currentMode("lock")
    for _, m in ipairs(self:modeList("lock")) do
        if m.family ~= "day" and m.key ~= "smart" then
            out[#out + 1] = { key = m.key, model = m, on = cur == m.key }
        elseif m.family == "day" and not day then
            day = { day = true, on = cur == "sheet" or cur == "full" }
            day.key = day.on and cur or self:lastLockDay()
            day.model = Dashboard.MODE_BY_KEY[day.key]
            out[#out + 1] = day
        end
    end
    return out
end
--- O nome de um modelo em Sempre o mesmo ("Dia", "Livro · Só a capa"...).
function Dashboard.fixedName(m, T)
    return m.family == "day" and (T and T("Dia") or "Dia") or Dashboard.modeFullName(m, T)
end
local function nameOf(list, key)
    for _, o in ipairs(list) do if o[1] == key then return o[2] end end
end
--- As três linhas abaixo da Automática: { nome, valor }, já traduzidos.
function Dashboard:autoLines()
    local T = require("repouso_i18n").T
    local cur = self:currentMode("lock")
    local fixed = cur ~= "smart" and Dashboard.MODE_BY_KEY[cur or ""]
    local day = nameOf(Dashboard.AUTO_DAY, self:lockDayKey())
    return { { T("Livro aberto"), T(nameOf(Dashboard.AUTO_BOOK, self:autoBookKey())) },
        { T("Dia"), day and T(day) or "—" },
        { T("Sempre o mesmo"), fixed and Dashboard.fixedName(fixed, T) or T("não") } }
end

--- O menu "Modelo da tela de descanso": a Automática, os dois ajustes dela e o
--- modelo fixo (antes, os oito modelos numa lista só).
function Dashboard:lockModeItems()
    local T = require("repouso_i18n").T
    local function smart() return self:currentMode("lock") == "smart" end
    local function line(n) return function() local l = self:autoLines()[n]; return l[1] .. ": " .. l[2] end end
    local function radios(list, get, put)
        local out = {}
        for _, o in ipairs(list) do
            out[#out + 1] = { radio = true, text = o[2], checked_func = function() return get() == o[1] end,
                callback = function() put(o[1]); self:refreshOpenPanel() end }
        end
        return out
    end
    local BY_KEY = Dashboard.MODE_BY_KEY
    local on = self:toggle("screensaver_enabled")
    -- 7.24: a chave da tela de descanso fica na primeira linha dela
    on.text = "Usar como tela de descanso"
    on.help_text = "Ao bloquear, mostra a tela de descanso do Repouso no lugar da imagem do KOReader."
    on.separator = true
    -- (o que não vale agora não aparece; a troca remonta a lista na hora)
    local out = { on,
        { radio = true, text = T("Automática") .. " · " .. T("o mais útil na hora"), help_text = BY_KEY.smart.lock_text,
            checked_func = smart, callback = function(tm)
                self:applyMode("smart", nil, "lock")
                self:refreshOpenPanel()
                if tm and tm.updateItems then tm.item_table = Dashboard.dressMenu(self:lockModeItems()); tm:updateItems() end
            end },
        smart() and { text_func = line(1), enabled_func = smart,
            help_text = "O que a Automática mostra quando você bloqueia com um livro aberto.",
            sub_item_table_func = function()
                return radios(Dashboard.AUTO_BOOK, function() return self:autoBookKey() end,
                    function(k) self:setAutoBook(k) end)
            end },
        self:lockDayKey() and { text_func = line(2), enabled_func = function() return self:lockDayKey() ~= nil end,
            help_text = "O desenho do Dia e o que aparece nele.",
            sub_item_table_func = function()
                local out = radios(Dashboard.AUTO_DAY, function() return self:lockDayKey() end,
                    function(k) self:setLockDay(k) end)
                out[#out].separator = true
                out[#out + 1] = self:dayPartsItem("lock")
                return out
            end },
        { text_func = line(3),
            help_text = "Um modelo só, a qualquer hora. Para voltar atrás, escolha Automática.",
            sub_item_table_func = function()
                local out = {}
                for i, f in ipairs(self:fixedList()) do
                    out[i] = { radio = true, text = Dashboard.fixedName(f.model, T),
                        help_text = Dashboard.modeText(f.model, "lock"),
                        checked_func = function()
                            local cur = self:currentMode("lock")
                            if f.day then return cur == "sheet" or cur == "full" end
                            return cur == f.key
                        end,
                        callback = function()
                            self:applyMode(f.day and (self:lockDayKey() or self:lastLockDay()) or f.key, nil, "lock")
                            self:refreshOpenPanel()
                        end }
                end
                return out
            end } }
    local items = {}
    for n = 1, 5 do if out[n] then items[#items + 1] = out[n] end end
    -- (ao voltar de Sempre o mesmo, o KOReader remonta esta lista)
    items.needs_refresh = true
    items.refresh_func = function() return Dashboard.dressMenu(self:lockModeItems()) end
    return items
end
end
