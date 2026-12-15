--[[--
7.0: modos. Cada modo decide o que aparece na tela de descanso e no painel
(o modelo, as seções e a ordem). É a escolha principal do Repouso: no lugar
das listas de seções, das opções de cada modelo e do modelo por horário.
Escolher um modo grava os ajustes dele de uma vez (Dashboard:applyMode); o
resto do plugin continua lendo as mesmas configurações de antes.
Carregado por main.lua: require("repouso_modes")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local Safe = shared.Safe

-- seções que cada tela mostra; o resto fica escondido nela
local ALL = { "weather", "agenda", "week", "tasks", "books", "stats", "week_goal", "year_goal", "quote", "cards", "xray", "plugins" }

-- painéis comuns a mais de um modo
local PANEL_FULL = { "weather", "agenda", "week", "tasks", "books", "stats", "year_goal", "quote", "cards", "plugins" }
local PANEL_READING = { "weather", "agenda", "books", "stats", "year_goal", "quote", "cards", "plugins" }

Dashboard.MODES = {
    {
        key = "full", summary = "tudo nas duas telas: clima, agenda, tarefas e livros", name = "Completo",
        lock_text = "relógio, clima, agenda, tarefas, livros e o trecho do dia",
        panel_text = "clima, agenda e semana, tarefas, livros, sua leitura e trecho do dia",
        lock = { "weather", "agenda", "tasks", "books", "week_goal", "year_goal", "quote", "xray" },
        panel = PANEL_FULL,
        set = { lock_template = "full", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
    {
        key = "reading", summary = "o livro aberto no descanso; livros e sua leitura no painel", name = "Leitura",
        lock_text = "o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens",
        panel_text = "livros em cima, sua leitura em barras, trecho do dia, clima e agenda (sem tarefas)",
        lock = { "weather", "agenda", "books", "quote", "xray" },
        panel = PANEL_READING,
        set = { lock_template = "reading", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "agenda", summary = "compromissos em destaque; tarefas e agenda no painel", name = "Agenda",
        lock_text = "data, clima e os próximos compromissos em letra grande",
        panel_text = "tarefas em destaque, agenda e semana, clima (sem livros nem estatísticas)",
        lock = { "weather", "agenda", "tasks" },
        panel = { "weather", "agenda", "week", "tasks" },
        set = { lock_template = "minimal", lock_agenda_focus = true, section_order = "agenda", panel_focus = "tasks", side_tasks = false },
    },
    {
        key = "almanac", summary = "data, sol, estação e feriado; painel sem números", name = "Almanaque",
        lock_text = "data, clima, sol, estação, feriado, agenda do dia, trecho e capa",
        panel_text = "clima, agenda e semana, livros e trecho do dia (sem números)",
        lock = { "weather", "agenda", "books", "quote" },
        panel = { "weather", "agenda", "week", "books", "quote", "plugins" },
        set = { lock_template = "almanac", almanac_sun = true, almanac_season = true, almanac_holiday = true,
            lock_agenda_focus = false, section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "cover", summary = "a capa do livro no descanso; painel como no Leitura", name = "Capa",
        lock_text = "a capa do livro aberto, grande, com o progresso",
        panel_text = "como no modo Leitura",
        lock = { "books" },
        panel = PANEL_READING,
        set = { lock_template = "cover", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "calm", summary = "um trecho grifado no descanso; painel sem números", name = "Calmo",
        lock_text = "um trecho grifado grande, com a data e o clima",
        panel_text = "clima, agenda, livros e trecho do dia, sem metas nem números",
        lock = { "weather", "quote" },
        panel = { "weather", "agenda", "books", "quote" },
        set = { lock_template = "quote", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "auto", summary = "muda com a hora: Calmo, Agenda, Completo e Leitura", name = "Automático",
        lock_text = "de madrugada como o Calmo, de manhã como o Agenda, à tarde como o Completo e à noite como o Leitura",
        panel_text = "o mesmo da parte do dia: Agenda de manhã, Completo à tarde, Leitura à noite",
        auto = true,
    },
}
--- 7.0: o modo Automático troca de modo inteiro (tela de descanso e
--- painel) conforme a parte do dia (as faixas de Dashboard.LOCK_BANDS).
Dashboard.AUTO_BANDS = { late = "calm", morning = "agenda", afternoon = "full", evening = "reading" }
local BY_KEY = {}
for _, m in ipairs(Dashboard.MODES) do BY_KEY[m.key] = m end
Dashboard.MODE_BY_KEY = BY_KEY

--- 7.0.1: o modo de cada parte do dia no Automático (o seu, ou o padrão).
function Dashboard:autoBandMode(band)
    local t = self:getSetting("auto_bands")
    local k = type(t) == "table" and t[band] or nil
    if BY_KEY[k] and not BY_KEY[k].auto then return k end
    return Dashboard.AUTO_BANDS[band]
end

--- 7.0.1: escolhe o modo de uma parte do dia (no Automático, vale já).
function Dashboard:setAutoBandMode(band, key)
    if not (BY_KEY[key] and not BY_KEY[key].auto and Dashboard.AUTO_BANDS[band]) then return false end
    local t = {}
    for b, k in pairs(type(self:getSetting("auto_bands")) == "table" and self:getSetting("auto_bands") or {}) do t[b] = k end
    t[band] = key ~= Dashboard.AUTO_BANDS[band] and key or nil
    self:setSettings({ auto_bands = next(t) and t or Dashboard.NIL })
    if self:currentMode() == "auto" then self:applyMode("auto") end
    return true
end

-- ajustes que só os modos mudam (os que um modo não cita voltam ao padrão)
local MODE_KEYS = { "lock_template", "lock_template_by_time", "lock_tpl_late", "lock_tpl_morning", "lock_tpl_afternoon",
    "lock_tpl_evening", "lock_agenda_focus", "lock_section_order", "section_order", "panel_focus", "side_tasks",
    "screensaver_today_only", "panel_stats_style", "weather_graph", "show_tomorrow", "almanac_sun", "almanac_season",
    "almanac_holiday", "locked_clock", "show_today_line" }
Dashboard.MODE_KEYS = MODE_KEYS
local MODE_DEFAULTS = {
    lock_template_by_time = false, lock_agenda_focus = false, lock_section_order = "same", screensaver_today_only = false,
    panel_stats_style = "bars", weather_graph = true, show_tomorrow = false, locked_clock = "lock", show_today_line = true,
    almanac_sun = true, almanac_season = true, almanac_holiday = true,
}


local function set(list)
    local t = {}
    for _, k in ipairs(list or {}) do t[k] = true end
    return t
end

--- Vários ajustes de uma vez, gravando o arquivo uma vez só (o modo grava
--- uns 30). Dashboard.NIL apaga o ajuste.
Dashboard.NIL = Dashboard.NIL or {}
function Dashboard:setSettings(t)
    local st = Dashboard._store()
    for k, v in pairs(t) do
        if v == Dashboard.NIL then st:delSetting(k) else st:saveSetting(k, v) end
    end
    pcall(st.flush, st)
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
end

--- O modo em uso (nil: nenhum escolhido, ajustes antigos).
function Dashboard:currentMode()
    local k = self:getSetting("mode")
    return BY_KEY[k] and k or nil
end

--- Os ajustes que um modo grava (tabela chave -> valor; Dashboard.NIL apaga).
function Dashboard.modeSettings(m)
    local on_lock, on_panel = set(m.lock), set(m.panel)
    -- a opção geral de cada seção: ligada só se alguma tela mostra (nada a preparar à toa)
    local out, hl, hp = {}, {}, {}
    local master = {}
    for _, s in ipairs(Dashboard.SECTIONS or {}) do if s.master then master[s.key] = s.master end end
    for _, k in ipairs(ALL) do
        hl[k] = not on_lock[k]
        hp[k] = not on_panel[k]
        if master[k] then out[master[k]] = (on_lock[k] or on_panel[k]) and true or false end
    end
    out.hide_on_lock, out.hide_on_panel = hl, hp
    for _, k in ipairs(MODE_KEYS) do
        local v = m.set[k]
        if v == nil then v = MODE_DEFAULTS[k] end
        if v == nil then v = Dashboard.NIL end
        out[k] = v
    end
    return out
end

--- Grava os ajustes do modo. Devolve true se o modo existe. No Automático,
--- grava o modo da parte do dia de `now` e o modelo de cada parte do dia
--- (a tela de descanso acerta o modelo mesmo se o Kindle bloquear na virada).
function Dashboard:applyMode(key, now)
    local m = BY_KEY[key]
    if not m then return false end
    local t
    if m.auto then
        local band = Dashboard.lockBand(now or os.time()).key
        local sub = BY_KEY[self:autoBandMode(band)]
        t = Dashboard.modeSettings(sub)
        -- as seções de todas as partes do dia ficam ligadas: o que cada tela
        -- mostra vem de Dashboard.modeHides (mesmo no bloqueio, sem gravar)
        for b in pairs(Dashboard.AUTO_BANDS) do
            local other = Dashboard.modeSettings(BY_KEY[self:autoBandMode(b)])
            for _, sec in ipairs(Dashboard.SECTIONS or {}) do
                if sec.master and other[sec.master] == true then t[sec.master] = true end
            end
        end
        t.lock_template_by_time = true
        for b in pairs(Dashboard.AUTO_BANDS) do t["lock_tpl_" .. b] = BY_KEY[self:autoBandMode(b)].set.lock_template end
        t.mode_auto_applied = sub.key
    else
        t = Dashboard.modeSettings(m)
        t.mode_auto_applied = Dashboard.NIL
    end
    t.mode = key
    self:setSettings(t)
    pcall(function() BookAdvisor.invalidate() end)
    Dashboard._year_cache = nil
    return true
end

-- o que cada modo esconde em cada tela (calculado uma vez)
local HIDES = {}
--- 7.0: as seções escondidas pelo modo `key` na tela ("lock" ou "panel").
--- O Automático usa a do modo da parte do dia, sem esperar a troca gravada:
--- se o Kindle bloquear às 17:55, às 18:05 a tela já sai como a do Leitura.
function Dashboard.modeHides(key, screen)
    local m = BY_KEY[key]
    if not m or m.auto then return nil end
    local c = HIDES[key]
    if not c then
        local st = Dashboard.modeSettings(m)
        c = { lock = st.hide_on_lock, panel = st.hide_on_panel }
        HIDES[key] = c
    end
    return c[screen]
end

--- No Automático, troca para o modo da parte do dia quando ela muda.
--- Devolve true se trocou. Barato quando nada mudou (não grava nada).
function Dashboard:syncAutoMode(now)
    if self:getSetting("mode") ~= "auto" then return false end
    -- no bloqueio nada é gravado (o modelo de cada parte do dia já está gravado)
    if Safe and Safe.locking then return false end
    local want = self:autoBandMode(Dashboard.lockBand(now or os.time()).key)
    if self:getSetting("mode_auto_applied") == want then return false end
    return self:applyMode("auto", now)
end

--- O modo que vale agora (no Automático, o da parte do dia).
function Dashboard:activeMode(now)
    local k = self:currentMode()
    if k == "auto" then return self:autoBandMode(Dashboard.lockBand(now or os.time()).key) end
    return k
end

--- O modo mais parecido com os ajustes de antes da 7.0 (migração).
function Dashboard.guessMode(get)
    if get("lock_template_by_time") then return "auto" end
    local tpl = get("lock_template")
    if tpl == "reading" then return "reading" end
    if tpl == "cover" then return "cover" end
    if tpl == "almanac" then return "almanac" end
    if tpl == "quote" then return "calm" end
    if tpl == "minimal" then return "agenda" end
    if get("panel_focus") == "tasks" then return "agenda" end
    return "full"
end

--- 7.0.1: os modos do Automático numa linha ("Calmo, Agenda, Completo e Leitura").
function Dashboard:autoSummary(T)
    T = T or function(s) return s end
    local names = {}
    for _, b in ipairs(Dashboard.LOCK_BANDS) do names[#names + 1] = T(BY_KEY[self:autoBandMode(b.key)].name) end
    return T("muda com a hora") .. ": " .. table.concat(names, " · ")
end

--- Texto de ajuda do modo (menu e janela de Ajustes).
function Dashboard.modeHelp(m, T)
    T = T or function(s) return s end
    if m.auto then
        return T("Tela de descanso e painel mudam juntos, com o modo de cada parte do dia (escolha em Modo de cada horário).")
    end
    return T("Tela de descanso") .. ": " .. T(m.lock_text) .. ".\n" .. T("Painel") .. ": " .. T(m.panel_text) .. "."
end

--- Submenu "Modo": um por linha; a ajuda (toque longo) diz o que cada um mostra.
function Dashboard:modeMenu()
    local items = {}
    for _, m in ipairs(Dashboard.MODES) do
        items[#items + 1] = {
            text = m.name,
            radio = true,
            help_text = Dashboard.modeHelp(m),
            checked_func = function() return self:currentMode() == m.key end,
            callback = function()
                self:applyMode(m.key)
                self:refreshOpenPanel()
            end,
        }
    end
    -- 7.0.1: o modo de cada parte do dia (vale no Automático)
    local bands = {}
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        local band = b
        local choices = {}
        for _, m in ipairs(Dashboard.MODES) do
            if not m.auto then
                local key = m.key
                choices[#choices + 1] = {
                    text = m.name, radio = true,
                    checked_func = function() return self:autoBandMode(band.key) == key end,
                    callback = function()
                        self:setAutoBandMode(band.key, key)
                        self:refreshOpenPanel()
                    end,
                }
            end
        end
        bands[#bands + 1] = {
            text_func = function() return band.name .. ": " .. BY_KEY[self:autoBandMode(band.key)].name end,
            sub_item_table = choices,
        }
    end
    items[#items].separator = true
    items[#items + 1] = {
        text = "Modo de cada horário",
        help_text = "No modo Automático, o modo de cada parte do dia: madrugada, manhã, tarde e noite. A tela de descanso e o painel seguem o modo da hora.",
        sub_item_table = bands,
    }
    return {
        text_func = function()
            local m = BY_KEY[self:currentMode() or ""]
            if m and m.auto then
                -- traduzido aqui: o menu só traduz o que vem depois de "Modo: " inteiro
                local T = require("repouso_i18n").T
                local now_m = BY_KEY[self:activeMode() or ""]
                return "Modo: " .. T(m.name) .. (now_m and (" (" .. T("agora") .. " " .. T(now_m.name) .. ")") or "")
            end
            return "Modo: " .. (m and m.name or "escolha um")
        end,
        help_text = "O modo decide o que aparece na tela de descanso e no painel. Toque longo em cada um para ver o que ele mostra.",
        sub_item_table = items,
    }
end

--- O painel aberto (se houver) é montado de novo com os ajustes novos.
function Dashboard:refreshOpenPanel()
    local s = self.standby_screen
    if s and s.render then
        pcall(s.render, s)
        pcall(function() require("ui/uimanager"):setDirty(s, "full") end)
    end
end
end
