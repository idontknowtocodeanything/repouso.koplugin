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
-- 7.4: os modelos de leitura não repetem o bloco do clima no alto: o clima
-- vai numa linha curta junto da data ("22° · nublado"); o bloco grande fica
-- no Completo e no Agenda, onde ele ajuda a planejar o dia
local PANEL_READING = { "agenda", "books", "stats", "year_goal", "quote", "cards", "plugins" }

Dashboard.MODES = {
    {
        key = "full", summary = "tudo nas duas telas: clima, agenda, tarefas e livros", name = "Completo",
        lock_text = "relógio, clima, agenda, tarefas, livros e o grifo do dia",
        panel_text = "clima, agenda e semana, tarefas, livros, sua leitura e grifo do dia",
        lock = { "weather", "agenda", "tasks", "books", "week_goal", "year_goal", "quote", "xray" },
        panel = PANEL_FULL,
        set = { lock_template = "full", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
    {
        key = "reading", summary = "o livro aberto no descanso; livros e sua leitura no painel", name = "Leitura",
        lock_text = "o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens",
        panel_text = "livros em cima, sua leitura em barras, grifo do dia e agenda; o clima numa linha junto da data (sem tarefas)",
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
        key = "almanac", summary = "data, sol, lua, estação e feriado", name = "Almanaque",
        lock_text = "data, clima, sol, lua, estação, feriado, agenda do dia, manchetes, trecho e capa",
        panel_text = "o Almanaque: data, sol, lua, estação, feriado, agenda do dia, manchetes, trecho e capa",
        lock = { "weather", "agenda", "books", "quote" },
        panel = { "weather", "agenda", "week", "books", "quote", "plugins" },
        set = { lock_template = "almanac", lock_agenda_focus = false, section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "cover", summary = "a capa do livro aberto, grande", name = "Capa",
        lock_text = "a capa do livro aberto, grande, com o progresso",
        panel_text = "a capa do livro aberto, grande, com o progresso (as outras páginas continuam)",
        lock = { "books" },
        panel = PANEL_READING,
        set = { lock_template = "cover", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.3: o nome que se lê é "Grifo" (a chave continua "calm")
        key = "calm", summary = "um trecho grifado grande", name = "Grifo",
        lock_text = "um trecho grifado grande, com a data e o clima",
        panel_text = "um trecho grifado grande, com a data e o clima numa linha",
        lock = { "weather", "quote" },
        panel = { "agenda", "books", "quote" },
        set = { lock_template = "quote", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.3: o nome que se lê é "Muda com a hora" (a chave continua "auto")
        key = "auto", summary = "muda com a hora: Grifo, Agenda, Completo e Leitura", name = "Muda com a hora",
        lock_text = "de madrugada como o Grifo, de manhã como o Agenda, à tarde como o Completo e à noite como o Leitura",
        panel_text = "o mesmo da parte do dia: Agenda de manhã, Completo à tarde, Leitura à noite",
        auto = true,
    },
}
--- 7.0: o modo Automático troca de modo conforme a parte do dia (as
--- faixas de Dashboard.LOCK_BANDS). 7.0.2: a tela de descanso e o painel
--- têm cada um o seu modo (e, no Automático, o seu modo de cada horário).
Dashboard.AUTO_BANDS = { late = "calm", morning = "agenda", afternoon = "full", evening = "reading" }
local BY_KEY = {}
for _, m in ipairs(Dashboard.MODES) do BY_KEY[m.key] = m end
Dashboard.MODE_BY_KEY = BY_KEY

-- as duas telas e o ajuste do modo de cada uma
local SCREENS = { "lock", "panel" }
Dashboard.MODE_SCREENS = SCREENS
local MODE_SETTING = { lock = "mode_lock", panel = "mode_panel" }
local SCREEN_NAME = { lock = "Tela de descanso", panel = "Painel" }
Dashboard.MODE_SCREEN_NAME = SCREEN_NAME
local function screensOf(screen)
    if screen == nil or screen == "both" then return SCREENS end
    return { screen }
end

--- 7.0.1: o modo de cada parte do dia no Automático (o seu, ou o padrão).
--- 7.0.2: um para cada tela (`screen`: "lock" ou "panel"; nil = painel).
function Dashboard:autoBandMode(band, screen)
    local t = self:getSetting("auto_bands")
    local s = type(t) == "table" and type(t[screen or "panel"]) == "table" and t[screen or "panel"] or nil
    local k = s and s[band] or nil
    if BY_KEY[k] and not BY_KEY[k].auto then return k end
    return Dashboard.AUTO_BANDS[band]
end

--- Escolhe o modo de uma parte do dia (`screen` nil: nas duas telas). No
--- Automático, vale já.
function Dashboard:setAutoBandMode(band, key, screen)
    if not (BY_KEY[key] and not BY_KEY[key].auto and Dashboard.AUTO_BANDS[band]) then return false end
    local t = {}
    for scr, v in pairs(type(self:getSetting("auto_bands")) == "table" and self:getSetting("auto_bands") or {}) do
        if type(v) == "table" then
            t[scr] = {}
            for b, k in pairs(v) do t[scr][b] = k end
        end
    end
    for _, scr in ipairs(screensOf(screen)) do
        t[scr] = t[scr] or {}
        t[scr][band] = key ~= Dashboard.AUTO_BANDS[band] and key or nil
        if not next(t[scr]) then t[scr] = nil end
    end
    self:setSettings({ auto_bands = next(t) and t or Dashboard.NIL })
    if self:currentMode("lock") == "auto" or self:currentMode("panel") == "auto" then self:applyModes() end
    return true
end

-- ajustes que só os modos mudam (os que um modo não cita voltam ao padrão)
local MODE_KEYS = { "lock_template", "lock_template_by_time", "lock_tpl_late", "lock_tpl_morning", "lock_tpl_afternoon",
    "lock_tpl_evening", "lock_agenda_focus", "lock_section_order", "section_order", "panel_focus", "side_tasks",
    "lock_side_tasks", "screensaver_today_only", "panel_stats_style", "weather_graph", "show_tomorrow",
    "locked_clock", "show_today_line" }
Dashboard.MODE_KEYS = MODE_KEYS
-- os que valem só na tela de descanso (vêm do modo dela)
local LOCK_KEYS = { lock_template = true, lock_template_by_time = true, lock_tpl_late = true, lock_tpl_morning = true,
    lock_tpl_afternoon = true, lock_tpl_evening = true, lock_agenda_focus = true, lock_section_order = true,
    lock_side_tasks = true, screensaver_today_only = true, locked_clock = true }
local MODE_DEFAULTS = {
    lock_template_by_time = false, lock_agenda_focus = false, screensaver_today_only = false,
    panel_stats_style = "bars", weather_graph = true, show_tomorrow = false, locked_clock = "lock", show_today_line = true,
}


local function set(list)
    local t = {}
    for _, k in ipairs(list or {}) do t[k] = true end
    return t
end

--- Vários ajustes de uma vez, gravando o arquivo uma vez só (o modo grava
--- uns 30). Dashboard.NIL apaga o ajuste.
Dashboard.NIL = Dashboard.NIL or {}
--- 7.1: carimbos de hora (última busca, última verificação...) que não
--- precisam ir para o disco na hora: ficam na memória e são gravados juntos,
--- uma vez, alguns minutos depois (ou ao sair do KOReader). Se o KOReader
--- fechar antes, o pior que acontece é buscar de novo uma vez.
Dashboard.SOFT_DELAY = 300
function Dashboard:setSoft(key, value)
    local st = Dashboard._store()
    if value == nil then st:delSetting(key) else st:saveSetting(key, value) end
    Dashboard._soft_dirty = true
    if not Dashboard._soft_fn then
        Dashboard._soft_fn = function() Dashboard._soft_fn = nil; Dashboard.flushSoft() end
        require("ui/uimanager"):scheduleIn(Dashboard.SOFT_DELAY, Dashboard._soft_fn)
    end
end

--- Grava o que ficou pendente. Com o Kindle bloqueando, espera acordar
--- (`force`: ao sair do KOReader, grava de qualquer jeito).
function Dashboard.flushSoft(force)
    if not Dashboard._soft_dirty then return false end
    if not force and (Safe.locking or Dashboard._suspended) then
        if not Dashboard._soft_fn then
            Dashboard._soft_fn = function() Dashboard._soft_fn = nil; Dashboard.flushSoft() end
            require("ui/uimanager"):scheduleIn(60, Dashboard._soft_fn)
        end
        return false
    end
    Dashboard._soft_dirty = nil
    local st = Dashboard._store()
    pcall(st.flush, st)
    return true
end

function Dashboard:setSettings(t)
    local st = Dashboard._store()
    for k, v in pairs(t) do
        if v == Dashboard.NIL then st:delSetting(k) else st:saveSetting(k, v) end
    end
    pcall(st.flush, st)
    Dashboard._soft_dirty = nil -- o que estava pendente foi junto
    Dashboard.settings_rev = (Dashboard.settings_rev or 0) + 1
end

--- O modo em uso numa tela (`screen`: "lock" ou "panel"; nil = painel).
function Dashboard:currentMode(screen)
    local k = self:getSetting(MODE_SETTING[screen or "panel"] or "mode_panel")
    return BY_KEY[k] and k or nil
end

-- liga a opção geral das seções da lista (ligada só se alguma tela mostra)
local function addMasters(out, list)
    for _, s in ipairs(Dashboard.SECTIONS or {}) do
        if s.master and list[s.key] then out[s.master] = true end
    end
end

--- Os ajustes de um modo na tela de descanso (`m`) e de outro no painel
--- (`p`, de início o mesmo): tabela chave -> valor; Dashboard.NIL apaga.
function Dashboard.modeSettings(m, p)
    p = p or m
    local on_lock, on_panel = set(m.lock), set(p.panel)
    local out, hl, hp = {}, {}, {}
    for _, s in ipairs(Dashboard.SECTIONS or {}) do if s.master then out[s.master] = false end end
    for _, k in ipairs(ALL) do
        hl[k] = not on_lock[k]
        hp[k] = not on_panel[k]
    end
    addMasters(out, on_lock)
    addMasters(out, on_panel)
    out.hide_on_lock, out.hide_on_panel = hl, hp
    for _, k in ipairs(MODE_KEYS) do
        local v = (LOCK_KEYS[k] and m or p).set[k]
        if v == nil then v = MODE_DEFAULTS[k] end
        if v == nil then v = Dashboard.NIL end
        out[k] = v
    end
    -- a ordem e as tarefas ao lado do clima da tela de descanso vêm do modo dela
    out.lock_section_order = m.set.section_order or "agenda"
    out.lock_side_tasks = m.set.side_tasks and true or false
    return out
end

--- 7.0.4: o modelo da página Hoje do painel nos modos que têm um modelo
--- próprio (nos outros, nil: a página de sempre, com as seções do modo).
Dashboard.PANEL_TEMPLATES = { cover = "cover", almanac = "almanac", calm = "quote" }
function Dashboard:panelTemplate(now)
    return Dashboard.PANEL_TEMPLATES[self:activeMode(now, "panel") or "full"]
end

--- O modo que vale agora numa tela (no Automático, o da parte do dia).
function Dashboard:activeMode(now, screen)
    local k = self:currentMode(screen)
    if k == "auto" then return self:autoBandMode(Dashboard.lockBand(now or os.time()).key, screen) end
    return k
end

-- os modos de agora nas duas telas ("tela/painel"): o Automático troca quando muda
local function appliedKey(self, now)
    return tostring(self:activeMode(now, "lock")) .. "/" .. tostring(self:activeMode(now, "panel"))
end

--- Grava os ajustes dos modos das duas telas. No Automático, grava o modo da
--- parte do dia de `now`, o modelo de cada parte do dia (a tela de descanso
--- acerta o modelo mesmo se o Kindle bloquear na virada) e liga as seções de
--- todas as partes do dia (o que cada tela mostra vem de Dashboard.modeHides).
function Dashboard:applyModes(now)
    now = now or os.time()
    local lk, pk = self:currentMode("lock") or "full", self:currentMode("panel") or "full"
    local t = Dashboard.modeSettings(BY_KEY[self:activeMode(now, "lock") or "full"],
        BY_KEY[self:activeMode(now, "panel") or "full"])
    for _, scr in ipairs(SCREENS) do
        if (scr == "lock" and lk or pk) == "auto" then
            for b in pairs(Dashboard.AUTO_BANDS) do addMasters(t, set(BY_KEY[self:autoBandMode(b, scr)][scr])) end
        end
    end
    if lk == "auto" then
        t.lock_template_by_time = true
        for b in pairs(Dashboard.AUTO_BANDS) do t["lock_tpl_" .. b] = BY_KEY[self:autoBandMode(b, "lock")].set.lock_template end
    end
    t.mode_auto_applied = (lk == "auto" or pk == "auto") and appliedKey(self, now) or Dashboard.NIL
    self:setSettings(t)
    pcall(function() BookAdvisor.invalidate() end)
    Dashboard._year_cache = nil
end

--- Escolhe o modo de uma tela (`screen` "lock" ou "panel"; nil: das duas)
--- e grava os ajustes. Devolve true se o modo existe.
function Dashboard:applyMode(key, now, screen)
    if not BY_KEY[key] then return false end
    local t = {}
    for _, scr in ipairs(screensOf(screen)) do t[MODE_SETTING[scr]] = key end
    self:setSettings(t)
    self:applyModes(now)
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
    if self:currentMode("lock") ~= "auto" and self:currentMode("panel") ~= "auto" then return false end
    -- no bloqueio nada é gravado (o modelo de cada parte do dia já está gravado)
    if Safe and Safe.locking then return false end
    if self:getSetting("mode_auto_applied") == appliedKey(self, now) then return false end
    self:applyModes(now)
    return true
end

--- 7.0.2: o modo único das versões 7.0.0 e 7.0.1 vira o modo das duas telas
--- (e o modo de cada horário, o das duas). `st`: as configurações.
function Dashboard.migrateModes(st)
    local old = st:readSetting("mode")
    if old ~= nil then
        if st:readSetting("mode_lock") == nil then st:saveSetting("mode_lock", old) end
        if st:readSetting("mode_panel") == nil then st:saveSetting("mode_panel", old) end
        st:delSetting("mode")
    end
    local ab = st:readSetting("auto_bands")
    if type(ab) == "table" and ab.lock == nil and ab.panel == nil and next(ab) then
        local a, b = {}, {}
        for k, v in pairs(ab) do a[k], b[k] = v, v end
        st:saveSetting("auto_bands", { lock = a, panel = b })
    end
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

--- 7.0.1: os modos do Automático numa linha ("Calmo · Agenda · Completo · Leitura").
function Dashboard:autoSummary(T, screen)
    T = T or function(s) return s end
    local names = {}
    for _, b in ipairs(Dashboard.LOCK_BANDS) do names[#names + 1] = T(BY_KEY[self:autoBandMode(b.key, screen)].name) end
    return T("muda com a hora") .. ": " .. table.concat(names, " · ")
end

--- O que o modo mostra numa tela (menu e janela de Ajustes).
function Dashboard.modeText(m, screen, T)
    T = T or function(s) return s end
    if m.auto then return T("muda com a hora; escolha o modelo de cada horário") end
    return T(screen == "lock" and m.lock_text or m.panel_text)
end

--- Texto de ajuda do modo (menu).
function Dashboard.modeHelp(m, T)
    T = T or function(s) return s end
    if m.auto then
        return T("Muda com a parte do dia, com o modelo de cada horário (escolha em Modelo de cada horário).")
    end
    return T("Tela de descanso") .. ": " .. T(m.lock_text) .. ".\n" .. T("Painel") .. ": " .. T(m.panel_text) .. "."
end

--- "Modelo do painel: Muda com a hora (agora Agenda)" (traduzido aqui: o menu só
--- traduz o rótulo e um valor inteiro).
function Dashboard:modeLabel(screen)
    local T = require("repouso_i18n").T
    local m = BY_KEY[self:currentMode(screen) or ""]
    local head = T(screen == "lock" and "Modelo da tela de descanso" or "Modelo do painel") .. ": "
    if m and m.auto then
        local now_m = BY_KEY[self:activeMode(nil, screen) or ""]
        return head .. T(m.name) .. (now_m and (" (" .. T("agora") .. " " .. T(now_m.name) .. ")") or "")
    end
    return head .. (m and T(m.name) or T("escolha um"))
end

--- Submenu do modo de uma tela: um por linha (a ajuda diz o que cada um
--- mostra) e o modo de cada horário, para o Automático.
function Dashboard:modeMenu(screen)
    screen = screen or "panel"
    local items = {}
    for _, m in ipairs(Dashboard.MODES) do
        items[#items + 1] = {
            text = m.name,
            radio = true,
            help_text = Dashboard.modeText(m, screen),
            checked_func = function() return self:currentMode(screen) == m.key end,
            callback = function()
                self:applyMode(m.key, nil, screen)
                self:refreshOpenPanel()
            end,
        }
    end
    local bands = {}
    for _, b in ipairs(Dashboard.LOCK_BANDS) do
        local band = b
        local choices = {}
        for _, m in ipairs(Dashboard.MODES) do
            if not m.auto then
                local key = m.key
                choices[#choices + 1] = {
                    text = m.name, radio = true,
                    checked_func = function() return self:autoBandMode(band.key, screen) == key end,
                    callback = function()
                        self:setAutoBandMode(band.key, key, screen)
                        self:refreshOpenPanel()
                    end,
                }
            end
        end
        bands[#bands + 1] = {
            text_func = function() return band.name .. ": " .. BY_KEY[self:autoBandMode(band.key, screen)].name end,
            sub_item_table = choices,
        }
    end
    items[#items].separator = true
    items[#items + 1] = {
        text = "Modelo de cada horário",
        help_text = "No Muda com a hora, o modelo de cada parte do dia: madrugada, manhã, tarde e noite.",
        sub_item_table = bands,
    }
    return {
        text_func = function() return self:modeLabel(screen) end,
        help_text = screen == "lock" and "O que aparece na tela de descanso, quando o Kindle bloqueia."
            or "O que aparece no painel, quando você o abre.",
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

--- 7.4: painel nos modelos Leitura, Capa e Grifo sem o bloco do clima (vira
--- uma linha junto da data); quem quiser o bloco o liga de novo na lista.
function Dashboard.migrateWeather74(st)
    local mp = st:readSetting("mode_panel")
    if mp == "reading" or mp == "cover" or mp == "calm" then
        local h = st:readSetting("hide_on_panel")
        h = type(h) == "table" and h or {}
        h.weather = true
        st:saveSetting("hide_on_panel", h)
    end
end
end
