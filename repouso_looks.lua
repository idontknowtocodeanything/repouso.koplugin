--[[--
Aparência: modelos da tela de descanso (por horário, combinação sugerida), grifo do dia, noite e tema escuro.
Carregado por main.lua: require("repouso_looks")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Extras = shared.Extras
local Weather = shared.Weather

--- 5.3: modelo da tela de descanso conforme a hora (faixas fixas). Cada
--- faixa sem escolha usa o modelo principal.
Dashboard.LOCK_BANDS = {
    { key = "late", from = 0, to = 5, name = "Madrugada (0 às 5 h)" },
    { key = "morning", from = 5, to = 12, name = "Manhã (5 às 12 h)" },
    { key = "afternoon", from = 12, to = 18, name = "Tarde (12 às 18 h)" },
    { key = "evening", from = 18, to = 24, name = "Noite (18 às 24 h)" },
}

Dashboard.LOCK_TEMPLATES = { full = true, cover = true, minimal = true, quote = true, reading = true, almanac = true }

function Dashboard.lockBand(now)
    local h = os.date("*t", now or os.time()).hour
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        if h >= b.from and h < b.to then return b end
    end
    return Dashboard.LOCK_BANDS[1]
end

function Dashboard:lockTemplate(now)
    local base = self:getSetting("lock_template")
    if not Dashboard.LOCK_TEMPLATES[base] then base = "full" end
    if not self:getSetting("lock_template_by_time") then return base end
    local v = self:getSetting("lock_tpl_" .. Dashboard.lockBand(now).key)
    return Dashboard.LOCK_TEMPLATES[v] and v or base
end

--- 5.7: o modelo Leitura está em uso (o de cima ou o de alguma parte do dia)?
function Dashboard:usesReadingTemplate()
    if self:getSetting("lock_template") == "reading" then return true end
    if not self:getSetting("lock_template_by_time") then return false end
    for _, band in ipairs(Dashboard.LOCK_BANDS) do
        if self:getSetting("lock_tpl_" .. band.key) == "reading" then return true end
    end
    return false
end

--- 5.3.1: combinação sugerida de modelos por horário. Guarda o que havia
--- antes para poder desfazer. 5.7.1: com o modelo Leitura, a tela de
--- descanso fica para a leitura ("a de cima", tarde e noite), a manhã fica
--- com a Completa (agenda e clima do dia) e a madrugada com a Mínima (o
--- bloqueio mais rápido). As tarefas ficam no painel.
Dashboard.SUGGESTED_LOCK = {
    { "lock_template", "reading" }, { "lock_template_by_time", true },
    { "lock_tpl_late", "minimal" }, { "lock_tpl_morning", "full" },
    { "lock_tpl_afternoon", nil }, { "lock_tpl_evening", nil },
}
Dashboard.SUGGESTED_LOCK_TEXT = "Pronto: madrugada Mínima, manhã Completa, tarde e noite Leitura."

--- Nome do modelo (menu e avisos).
Dashboard.LOCK_TEMPLATE_NAMES = { full = "completa", cover = "capa", minimal = "mínima",
    quote = "grifo do dia", reading = "leitura", almanac = "almanaque" }

local NIL = "__nada__"

function Dashboard:usingSuggestedLock()
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local cur = self:getSetting(kv[1])
        if kv[1] == "lock_template" and cur == nil then cur = "full" end
        if cur ~= kv[2] then return false end
    end
    return true
end

function Dashboard:applySuggestedLock()
    if self:usingSuggestedLock() then return false end
    local undo = {}
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local cur = self:getSetting(kv[1])
        undo[kv[1]] = cur == nil and NIL or cur
    end
    self:setSetting("lock_tpl_undo", undo)
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do self:setSetting(kv[1], kv[2]) end
    return true
end

function Dashboard:undoSuggestedLock()
    local undo = self:getSetting("lock_tpl_undo")
    if type(undo) ~= "table" then return false end
    for _, kv in ipairs(Dashboard.SUGGESTED_LOCK) do
        local v = undo[kv[1]]
        if v == NIL then v = nil end
        self:setSetting(kv[1], v)
    end
    self:setSetting("lock_tpl_undo", nil)
    return true
end

--- 5.3: grifo do dia com a origem escolhida e os "outro grifo" de hoje.
function Dashboard:quoteOptions(now)
    local opts = {}
    if self:getSetting("quote_source") == "current" then
        local okh, hist = pcall(BookAdvisor.history, 1)
        opts.only_file = okh and hist and hist[1] and hist[1].file or nil
    end
    local sk = self:getSetting("quote_skip")
    if type(sk) == "table" and sk.day == os.date("%Y-%m-%d", now or os.time()) then opts.skip = tonumber(sk.n) or 0 end
    -- 6.2: rodízio (a lista do dia fica pronta para trocar a cada bloqueio)
    if self:getSetting("quote_rotate") then opts.rotate = true end
    return opts
end

--- `cached_only` (bloqueio): não procura grifos, só usa o que já foi escolhido.
function Dashboard:todayQuote(force, now, cached_only)
    local opts = self:quoteOptions(now)
    opts.cached_only = cached_only and not force or nil
    -- só o que já está pronto: nem confere o histórico
    local history = opts.cached_only and {} or BookAdvisor.history(30)
    return Extras.Highlight.today(history, BookAdvisor.getMeta, BookAdvisor.dailyPick, force, opts)
end

--- Toque no trecho do dia (painel): o próximo grifo. Vale até a meia-noite.
function Dashboard:nextQuote(now)
    local day = os.date("%Y-%m-%d", now or os.time())
    local sk = self:getSetting("quote_skip")
    local n = (type(sk) == "table" and sk.day == day) and (tonumber(sk.n) or 0) or 0
    self:setSetting("quote_skip", { day = day, n = n + 1 })
    return n + 1
end

--- 6.2: a tela de descanso vai mostrar o grifo (algum modelo usa)?
function Dashboard:lockWantsQuote()
    if self:getSetting("show_quote") or self:usesLockTemplate("quote") then return true end
    return self:usesLockTemplate("almanac") and self:getSetting("almanac_quote") ~= false
end

--- 6.2: rodízio do grifo: ao acordar, o próximo trecho da lista do dia
--- (só memória). O bloqueio seguinte já mostra o novo.
function Dashboard:rotateQuote(now)
    if not self:getSetting("quote_rotate") then return nil end
    return Extras.Highlight.advance(now or os.time())
end

--- Algum horário usa este modelo? (para preparar o grifo antes do bloqueio)
function Dashboard:usesLockTemplate(name)
    if self:getSetting("lock_template") == name then return true end
    if not self:getSetting("lock_template_by_time") then return false end
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        if self:getSetting("lock_tpl_" .. b.key) == name then return true end
    end
    return false
end

function Dashboard:nightLock(now)
    if not self:getSetting("lock_by_time") then return false end
    local from, to = tonumber(self:getSetting("lock_night_from")) or 21, tonumber(self:getSetting("lock_night_to")) or 6
    local h = os.date("*t", now or os.time()).hour
    if from > to then return h >= from or h < to end
    return h >= from and h < to
end

--- O dashboard deve ser desenhado com cores invertidas?
--- "auto": não (o modo noturno do KOReader já inverte a tela inteira).
--- "dark": sim, a menos que o modo noturno já esteja invertendo.
--- "light": só se o modo noturno estiver ligado (inversão dupla = claro).
--- O tema escuro deveria estar ligado agora? (temas automáticos)
function Dashboard:wantsDark(now)
    now = now or os.time()
    local theme = self:getSetting("theme")
    if theme == "dark" then return true end
    if theme == "night_hours" or theme == "sun" then
        local from, to = tonumber(self:getSetting("night_from")) or 21, tonumber(self:getSetting("night_to")) or 7
        if theme == "sun" then
            local okw, data = pcall(Weather.load, self:icsDir())
            local rise, set = Weather.sunTimes(okw and data or nil, now)
            if rise and set then return now < rise or now >= set end
            from, to = 18, 6 -- sem previsão em cache: horário aproximado
        end
        local h = os.date("*t", now).hour
        if from > to then return h >= from or h < to end
        return h >= from and h < to
    end
    return false
end

function Dashboard:isDarkRender()
    local theme = self:getSetting("theme")
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    if theme == "auto" or theme == nil then return false end
    if theme == "light" then return night end
    -- escuro (fixo ou automático): se o modo noturno do KOReader já inverte
    -- a tela, o plugin desenha claro para o resultado continuar escuro
    local want = self:wantsDark()
    return want ~= night
end

---------------------------------------------------------------------------
-- 3.5: meta da semana, símbolos, tempo do bloqueio
---------------------------------------------------------------------------

--- Toque longo no relógio do painel: claro ↔ escuro (fixo; o automático
--- volta em Tela e aparência › Aparência).
function Dashboard:toggleTheme()
    -- o que se vê: o desenho do plugin, invertido de novo pelo modo noturno
    local night = G_reader_settings and G_reader_settings:isTrue("night_mode") or false
    local visible_dark = self:isDarkRender() ~= night
    self:setSetting("theme", visible_dark and "light" or "dark")
    return not visible_dark
end

end
