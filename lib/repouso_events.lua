--[[--
Agenda: filtros de calendários, feriados, tarefas com prazo, lembretes, "amanhã" e o frescor dos dados.
Carregado por main.lua: require("repouso_events")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local InfoMessage = shared.InfoMessage
local Mindwtr = shared.Mindwtr
local T = shared.T
local UIManager = shared.UIManager
local Weather = shared.Weather
local logger = shared.logger


-- O que está desatualizado? (calendários, clima)
--- "atualizado há 7 h" quando o dado mais velho (calendários por URL, clima,
--- tarefas) passou do limite: o dobro do intervalo automático, no mínimo 6 h.
--- À noite, na tela de descanso: o primeiro compromisso do próximo dia.
--- Depois da meia-noite (antes do meio-dia) o "próximo dia" é hoje.
--- Dias a expandir: os da agenda (para usar o mesmo cache), no mínimo `min`.
function Dashboard.agendaDays(self, min)
    return math.max(min or 1, tonumber(self:getSetting("days_ahead")) or 7)
end

function Dashboard:tomorrowText(now)
    now = now or os.time()
    local d = os.date("*t", now)
    local label = d.hour < 12 and "Hoje" or "Amanhã"
    d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
    local day_start = os.time(d)
    if label == "Amanhã" then
        local t = os.date("*t", day_start + 36 * 3600)
        t.hour, t.min, t.sec, t.isdst = 0, 0, 0, nil
        day_start = os.time(t)
    end
    local nd = os.date("*t", day_start + 36 * 3600)
    nd.hour, nd.min, nd.sec, nd.isdst = 0, 0, 0, nil
    local day_end = os.time(nd)
    local urls, labels = self:calendarUrls()
    -- os mesmos dias da agenda: reaproveita as repetições já expandidas (na
    -- hora de bloquear, expandir de novo deixaria o bloqueio lento)
    local ok, evs = pcall(CalendarStore.upcoming, self:icsDir(), urls, Dashboard.agendaDays(self, 2), now, labels)
    if not ok then return nil end
    evs = self:filterCalendars(self:dropSyncedEvents(evs), now)
    local timed, allday
    for _, e in ipairs(evs) do
        if e.start >= day_start and e.start < day_end then
            if e.all_day then allday = allday or e
            elseif e.start >= now and not timed then timed = e end
        elseif e.all_day and e.start < day_start and (e.finish or 0) > day_start then
            allday = allday or e
        end
    end
    label = T(label)
    if timed then return string.format("%s: %s %s", label, os.date("%H:%M", timed.start), timed.summary or "") end
    if allday then return string.format("%s: %s", label, allday.summary or "") end
    return label .. T(": agenda livre")
end

--- "atualizado 21:10" (ou "atualizado 10/12"): o dado mais velho entre
--- calendários por URL, tarefas e clima. nil sem nada que venha da rede.
function Dashboard:freshText(now)
    now = now or os.time()
    local oldest
    local function consider(t)
        t = tonumber(t) or 0
        if not oldest or t < oldest then oldest = t end
    end
    if #self:calendarUrls() > 0 then consider(self:getSetting("last_fetch")) end
    if self:tasksSource() == "mindwtr" then consider(self:getSetting("mindwtr_last")) end
    if self:weatherConfigured() and not self:getSetting("travel_mode") then
        local age = Weather.age(self:icsDir())
        consider(age == math.huge and 0 or (now - age))
    end
    if not oldest then return nil end
    if oldest <= 0 then return T("atualizar agora") end
    if os.date("%Y-%m-%d", oldest) == os.date("%Y-%m-%d", now) then
        return T("atualizado ") .. os.date("%H:%M", oldest)
    end
    return T("atualizado ") .. os.date("%d/%m", oldest)
end

--- Quantos segundos até os dados contarem como velhos (também o tempo "de agora").
function Dashboard:staleLimit()
    local hours = tonumber(self:getSetting("auto_refresh_hours")) or 0
    return math.max(6 * 3600, 2 * hours * 3600)
end
function Weather.staleAfter()
    local p = Dashboard.current
    return p and p.staleLimit and p:staleLimit() or 6 * 3600
end

function Dashboard:staleText(now)
    now = now or os.time()
    if self:getSetting("travel_mode") then return nil end
    local oldest
    local function consider(t)
        t = tonumber(t) or 0
        if not oldest or t < oldest then oldest = t end
    end
    if #self:calendarUrls() > 0 then consider(self:getSetting("last_fetch")) end
    if self:tasksSource() == "mindwtr" then consider(self:getSetting("mindwtr_last")) end
    if self:weatherConfigured() then
        local age = Weather.age(self:icsDir())
        consider(age == math.huge and 0 or (now - age))
    end
    if not oldest then return nil end
    local age = now - oldest
    if age < self:staleLimit() then return nil end
    if oldest <= 0 then return "não atualizado" end
    local h = math.floor(age / 3600)
    if h < 48 then return string.format("atualizado há %d h", h) end
    return string.format("atualizado há %d dias", math.floor(h / 24))
end

function Dashboard:staleParts()
    local cal, wea = false, false
    local hours = tonumber(self:getSetting("auto_refresh_hours")) or 0
    if #self:calendarUrls() > 0 and hours > 0
        and require("repouso_safe").since(self:getSetting("last_fetch")) >= hours * 3600 then
        cal = true
    end
    if self:tasksSource() == "mindwtr" and hours > 0
        and require("repouso_safe").since(self:getSetting("mindwtr_last")) >= hours * 3600 then
        cal = true
    end
    local whours = tonumber(self:getSetting("weather_refresh_hours")) or 0
    if self:weatherConfigured() and whours > 0 and Weather.age(self:icsDir()) >= whours * 3600 then
        wea = true
    end
    return cal, wea
end

--- Eventos entre dois instantes.
function Dashboard:eventsBetween(from, to)
    local urls, labels = self:calendarUrls()
    local ok, events = pcall(CalendarStore.between, self:icsDir(), urls, from, to, labels)
    if not ok then
        logger.warn("Repouso: agenda:", events)
        events = {}
    end
    events = self:dropSyncedEvents(events)
    if self:getSetting("hide_declined") then events = Dashboard.dropDeclined(events) end
    return self:withTaskEvents(self:withHolidays(events, from, to), from, to)
end

--[[ Regras por calendário só para o painel (a janela da agenda
     continua mostrando tudo): "weekdays" esconde no sábado e no domingo,
     "hide" nunca mostra. Os nomes vistos ficam guardados para o menu. ]]
--- Palavras do menu, já comparáveis (minúsculas, sem acento).
function Dashboard:hideWords()
    local out = {}
    for w in tostring(self:getSetting("hide_words") or ""):gmatch("[^,;\n]+") do
        local n = Mindwtr.normTitle(w)
        if n ~= "" then out[#out + 1] = n end
    end
    return out
end

--- Tira da tela os eventos cujo título tem alguma das palavras.
function Dashboard.hideByWords(events, words)
    if not words or #words == 0 then return events end
    local kept = {}
    for _, e in ipairs(events) do
        local t = " " .. Mindwtr.normTitle(e.summary) .. " "
        local hide = false
        for _, w in ipairs(words) do
            if t:find(w, 1, true) then hide = true; break end
        end
        if not hide then kept[#kept + 1] = e end
    end
    return kept
end

--- Convites que você recusou (Google Agenda: o calendário principal traz a
--- resposta de cada convidado; o seu e-mail é o nome do calendário).
function Dashboard.dropDeclined(events)
    local out = {}
    for _, e in ipairs(events or {}) do
        if not e.declined then out[#out + 1] = e end
    end
    return out
end

function Dashboard:filterCalendars(events, now)
    local ok, out = pcall(function()
        local known = self:getSetting("known_calendars") or {}
        local changed = false
        for _, e in ipairs(events) do
            local c = e.calendar
            if type(c) == "string" and c ~= "" and not known[c] then
                local n = 0
                for _ in pairs(known) do n = n + 1 end
                if n < 30 then known[c] = true; changed = true end
            end
        end
        -- 7.0.7: no bloqueio, nada de gravar (a próxima montagem acordada grava)
        if changed and not require("repouso_safe").locking then self:setSetting("known_calendars", known) end
        events = Dashboard.hideByWords(events, self:hideWords())
        if self:getSetting("hide_declined") then events = Dashboard.dropDeclined(events) end
        local rules = self:getSetting("calendar_rules")
        if type(rules) ~= "table" or next(rules) == nil then return events end
        local wday = os.date("*t", now).wday
        local weekend = wday == 1 or wday == 7
        local kept = {}
        for _, e in ipairs(events) do
            local r = e.calendar and rules[e.calendar]
            if not (r == "hide" or (r == "weekdays" and weekend)) then kept[#kept + 1] = e end
        end
        return kept
    end)
    if not ok then
        logger.warn("Repouso: filtro de calendários:", out)
        return events
    end
    return out
end

function Dashboard:calendarRulesMenu()
    local known = self:getSetting("known_calendars") or {}
    local names = {}
    for name in pairs(known) do names[#names + 1] = tostring(name) end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    if #names == 0 then
        return { { text = "Nenhum calendário visto ainda (atualize com Wi-Fi)", enabled = false } }
    end
    local WORDS = { weekdays = "só em dias úteis", hide = "escondido" }
    local function setRule(name, value)
        local rules = self:getSetting("calendar_rules") or {}
        rules[name] = value
        self:setSetting("calendar_rules", rules)
    end
    local function getRule(name)
        local rules = self:getSetting("calendar_rules") or {}
        return rules[name]
    end
    local items = {}
    for _, name in ipairs(names) do
        items[#items + 1] = {
            text_func = function()
                local r = getRule(name)
                return name .. (r and (" — " .. WORDS[r]) or "")
            end,
            sub_item_table = {
                {
                    text = "Sempre mostrar",
                    radio = true,
                    checked_func = function() return getRule(name) == nil end,
                    callback = function() setRule(name, nil) end,
                },
                {
                    text = "Esconder no fim de semana",
                    radio = true,
                    checked_func = function() return getRule(name) == "weekdays" end,
                    callback = function() setRule(name, "weekdays") end,
                },
                {
                    text = "Nunca mostrar na tela",
                    radio = true,
                    checked_func = function() return getRule(name) == "hide" end,
                    callback = function() setRule(name, "hide") end,
                },
            },
        }
    end
    items[#items].separator = true
    items[#items + 1] = {
        text = "Esquecer calendários vistos",
        keep_menu_open = true,
        callback = function()
            self:setSetting("known_calendars", nil)
            UIManager:show(InfoMessage:new{
                text = T("Lista limpa. Ela se refaz na próxima vez que a tela for montada."),
                timeout = 8,
            })
        end,
    }
    return items
end

--- Aviso de calor/frio da previsão em cache; sem ele, UV muito alto (≥ 8).
function Dashboard:weatherAlert(data, now)
    if not self:getSetting("weather_alerts") then return nil end
    return Weather.alert(data, now, self:getSetting("alert_hot"), self:getSetting("alert_cold"))
        or Weather.uvText(data, now, 8)
end

--- 7.16: o estado dos feriados, numa janela (eram 24 linhas de menu).
function Dashboard:chooseHolidayState(tm)
    local opts = { { nil, "Nenhum (só nacionais)", wide = true } }
    for _, uf in ipairs(require("repouso_holidays").states()) do opts[#opts + 1] = { uf, uf } end
    return self:choose(tm, "holiday_state", "Feriados estaduais", opts, 4)
end

--- Acrescenta os feriados nacionais do período (sem repetir os do calendário).
function Dashboard:withHolidays(events, from, to)
    if not self:getSetting("show_holidays") then return events end
    local ok, merged = pcall(function()
        local Holidays = require("repouso_holidays")
        local opts = { state = self:getSetting("holiday_state"), custom = Holidays.loadCustom(self:icsDir()) }
        local list = Holidays.missing(Holidays.between(from, to, opts), events, Mindwtr.normTitle)
        return Mindwtr.mergeEvents(events, list)
    end)
    if not ok then
        logger.warn("Repouso: feriados:", merged)
        return events
    end
    return merged
end

--- Tira os eventos do calendário que são tarefas sincronizadas com o Google
--- Agenda: a tarefa (da fonte escolhida) é a que aparece.
function Dashboard:dropSyncedEvents(events)
    if not (events and #events > 0 and self:getSetting("mindwtr_in_agenda") and self:tasksSource()) then
        return events
    end
    local ok, res = pcall(function()
        local tasks = self:datedTasks(os.time())
        return tasks and Mindwtr.dropSynced(events, tasks) or events
    end)
    if not ok then
        logger.warn("Repouso: tarefas sincronizadas:", res)
        return events
    end
    return res
end

--- Acrescenta as tarefas com prazo no período (só lê o que está guardado).
function Dashboard:withTaskEvents(events, from, to, now)
    if not (self:getSetting("mindwtr_in_agenda") and self:tasksSource()) then return events end
    local ok, merged = pcall(function()
        local tasks, between = self:datedTasks(now or os.time())
        if not tasks then return events end
        return Mindwtr.mergeEvents(events, between(from, to))
    end)
    if not ok then
        logger.warn("Repouso: tarefas na agenda:", merged)
        return events
    end
    return merged
end

end
