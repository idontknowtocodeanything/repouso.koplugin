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
local ALL = {
    "weather",
    "agenda",
    "week",
    "tasks",
    "books",
    "stats",
    "week_goal",
    "year_goal",
    "quote",
    "cards",
    "xray",
    "plugins",
    "almanac",
    "handnote",
}

-- painéis comuns a mais de um modo
local PANEL_FULL = { "weather", "agenda", "week", "tasks", "books", "stats", "year_goal", "quote", "cards", "plugins" }
-- 7.4: os modelos de leitura não repetem o bloco do clima no alto: o clima
-- vai numa linha curta junto da data ("22° · nublado"); o bloco grande fica
-- no Completo e no Agenda, onde ele ajuda a planejar o dia
local PANEL_READING = { "agenda", "books", "stats", "year_goal", "quote", "cards", "plugins" }

Dashboard.MODES = {
    {
        -- 7.8: o Completo é o Dia com capas (e o Personalizado: as seções
        -- escolhidas em Seções do Dia com capas)
        key = "full",
        family = "day",
        summary = "o dia com capas, estatísticas e as seções que você escolher",
        name = "Com capas",
        lock_text = "relógio, clima, agenda, tarefas, livros com capa e o grifo do dia (as seções você escolhe)",
        panel_text = "clima, agenda e semana, tarefas, livros, sua leitura e grifo do dia (as seções você escolhe)",
        lock = { "weather", "agenda", "tasks", "books", "week_goal", "year_goal", "quote", "xray", "handnote" },
        panel = PANEL_FULL,
        set = { lock_template = "full", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
    {
        key = "reading",
        family = "book",
        summary = "o livro aberto no descanso; livros e sua leitura no painel",
        name = "Livro",
        lock_text = "o livro aberto (capa, capítulo, último grifo), a noite e amanhã, próximas leituras e personagens",
        panel_text = "livros em cima, sua leitura em barras, grifo do dia e agenda; o clima numa linha junto da data "
            .. "(sem tarefas)",
        lock = { "weather", "agenda", "books", "quote", "xray" },
        panel = PANEL_READING,
        set = { lock_template = "reading", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        key = "agenda",
        family = "focus",
        summary = "compromissos em destaque; tarefas e agenda no painel",
        name = "Compromisso",
        lock_text = "data, clima e os próximos compromissos em letra grande",
        panel_text = "tarefas em destaque, agenda e semana, clima (sem livros nem estatísticas)",
        lock = { "weather", "agenda", "tasks" },
        panel = { "weather", "agenda", "week", "tasks" },
        set = {
            lock_template = "minimal",
            lock_agenda_focus = true,
            section_order = "agenda",
            panel_focus = "tasks",
            side_tasks = false,
        },
    },
    {
        key = "cover", family = "book", summary = "a capa do livro aberto, grande", name = "Só a capa",
        lock_text = "a capa do livro aberto, grande, com o progresso",
        panel_text = "a capa do livro aberto, grande, com o progresso (as outras páginas continuam)",
        lock = { "books" },
        panel = PANEL_READING,
        set = { lock_template = "cover", section_order = "books", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.3: o nome que se lê é "Grifo" (a chave continua "calm")
        key = "calm", family = "focus", summary = "um trecho grifado grande", name = "Grifo",
        lock_text = "um trecho grifado grande, com a data e o clima",
        panel_text = "um trecho grifado grande, com a data e o clima numa linha",
        lock = { "weather", "quote" },
        panel = { "agenda", "books", "quote" },
        set = { lock_template = "quote", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.6.0: o layout do EinkDashboard: faixas com traços, relógio grande.
        -- 7.8: o Dia junta a Folha, o Completo, o Almanaque e o Personalizado:
        -- as faixas ligam e desligam em Faixas do Dia (custom_lock, custom_panel)
        key = "sheet",
        family = "day",
        summary = "o dia em faixas: relógio, clima, agenda, tarefas e o que você ligar",
        name = "Em faixas",
        lock_text = "o dia em faixas separadas por traços: relógio grande, clima, agenda, tarefas e, se você ligar, "
            .. "sol e lua, o livro, o grifo ou a nota à mão",
        panel_text = "a página Hoje nas mesmas faixas; as outras páginas continuam",
        lock = { "weather", "agenda", "tasks", "quote" },
        panel = {
            "weather",
            "agenda",
            "tasks",
            "quote",
            "week",
            "books",
            "stats",
            "year_goal",
            "cards",
            "plugins",
        },
        set = {
            lock_template = "sheet",
            locked_clock = "clock",
            section_order = "agenda",
            panel_focus = "normal",
            side_tasks = false,
        },
    },
    {
        -- 7.6.5: o calendário do mês do EinkDashboard
        key = "month",
        family = "calendar",
        summary = "o mês inteiro na grade, com os próximos compromissos",
        name = "Mês",
        lock_text = "o mês na grade (hoje cheio, um ponto nos dias com compromisso), a contagem regressiva e os "
            .. "próximos compromissos",
        panel_text = "a página Hoje com o calendário do mês; as outras páginas continuam",
        lock = { "weather", "agenda" },
        panel = PANEL_FULL,
        set = { lock_template = "month", section_order = "agenda", panel_focus = "normal", side_tasks = false },
    },
    {
        -- 7.7: a página mais nova das notas à mão, grande (a do Repouso ou uma
        -- imagem exportada do Ink Away)
        key = "handnote", family = "focus", summary = "a nota à mão mais nova, grande", name = "Nota à mão",
        lock_text = "a página mais nova das notas à mão, grande, com a data, a hora e o clima",
        panel_text = "a página mais nova das notas à mão, grande, na página Hoje; tocar abre o caderno",
        lock = { "weather", "handnote" },
        panel = PANEL_FULL,
        set = { lock_template = "handnote", section_order = "agenda", panel_focus = "normal", side_tasks = true },
    },
}
local BY_KEY = {}
for _, m in ipairs(Dashboard.MODES) do BY_KEY[m.key] = m end
Dashboard.MODE_BY_KEY = BY_KEY
-- 7.26: "Automática" (só na tela de descanso; repouso_autolock.lua). Fora de
-- MODES: não é um desenho, escolhe entre os outros. Sem relação com o "auto"
-- antigo, que mudava com a hora: esse nome continua valendo o Dia com capas.
BY_KEY.smart = {
    key = "smart",
    name = "Automática",
    lock_text = "a cada bloqueio, o mais útil: o compromisso até 3 h antes, o livro aberto ou o dia (à noite, amanhã)",
}
--- 7.8: os modos que viraram o Dia (os nomes antigos continuam valendo)
-- (7.10.2: a Vida saiu; 7.16: "auto", o que mudava com a hora, também)
Dashboard.MODE_ALIAS = { almanac = "sheet", custom = "full", life = "month", auto = "full" }
local ALIAS = Dashboard.MODE_ALIAS
local function norm(k) return ALIAS[k] or k end
--- 7.8: as quatro famílias do menu (e as variantes de cada uma)
Dashboard.MODE_FAMILIES = {
    { key = "day", name = "Dia", modes = { "sheet", "full" } },
    { key = "book", name = "Livro", modes = { "reading", "cover" } },
    { key = "focus", modes = { "calm", "agenda", "handnote" } }, -- (7.26: cada um com o seu nome só)
    { key = "calendar", name = "Calendário", modes = { "month" } },
}
local FAMILY_NAME = {}
for _, f in ipairs(Dashboard.MODE_FAMILIES) do FAMILY_NAME[f.key] = f.name end
Dashboard.FAMILY_NAME = FAMILY_NAME
--- "Livro · Só a capa"; "Dia" (`T` traduz)
function Dashboard.modeFullName(m, T)
    T = T or function(x) return x end
    local fam = m and m.family and FAMILY_NAME[m.family]
    if not m then return "" end
    -- 7.24: a família de um modelo só leva o nome dela ("Calendário")
    if not fam or fam == m.name or m.family == "calendar" then return T(fam or m.name) end
    return T(fam) .. " · " .. T(m.name)
end
--- 7.26: modelos que outra parte já cobre, por tela: só aparecem na lista de quem
--- os usa (e continuam funcionando). Compromisso: a Automática o mostra na hora
--- certa. No painel, os de uma coisa só: a aba Notas, o livro e o grifo do Dia (7.27: e a
--- agenda e o mês, que estão no Dia e na aba Semana).
Dashboard.MODE_COVERED = { lock = { agenda = true }, panel = { cover = true, calm = true, handnote = true,
    agenda = true, month = true } }
--- Os modelos a oferecer numa tela, na ordem do menu.
function Dashboard:modeList(screen)
    local cur, covered = self:currentMode(screen), Dashboard.MODE_COVERED[screen] or {}
    local out = { screen == "lock" and BY_KEY.smart or nil }
    for _, fam in ipairs(Dashboard.MODE_FAMILIES) do
        for _, k in ipairs(fam.modes) do
            if k == cur or not covered[k] then out[#out + 1] = BY_KEY[k] end
        end
    end
    return out
end
-- 7.8: as faixas do Dia e o que o painel sempre tem nas outras páginas
Dashboard.DAY_BANDS = { "weather", "agenda", "tasks", "almanac", "books", "quote", "handnote" }
local PANEL_EXTRAS = { "week", "stats", "year_goal", "cards", "plugins" }

-- 7.6.8: o Personalizado lê as seções escolhidas (custom_lock, custom_panel)
-- e a ordem (custom_order); `get`: lê um ajuste. Só listas conhecidas.
local VALID = {}
for _, k in ipairs(ALL) do VALID[k] = true end
local function cleanList(v)
    if type(v) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, k in ipairs(v) do if VALID[k] and not seen[k] then seen[k] = true; out[#out + 1] = k end end
    return out
end
local DAY_LOCK0, DAY_PANEL0 = BY_KEY.sheet.lock, BY_KEY.sheet.panel
local FULL_LOCK0, FULL_PANEL0 = BY_KEY.full.lock, BY_KEY.full.panel
--- 7.6.8/7.8: as seções do Dia com capas (custom_lock, custom_panel, a ordem
--- em custom_order: era o Personalizado) e as faixas do Dia em faixas
--- (day_lock, day_panel). No painel do Dia em faixas, as outras páginas
--- (semana, estatísticas, cartões...) continuam sempre.
function Dashboard.loadCustom(get)
    local f = BY_KEY.full
    local fl, fp = cleanList(get("custom_lock")), cleanList(get("custom_panel"))
    local order = get("custom_order") == "books" and "books" or "agenda"
    local fsig = table.concat(fl or {}, ",") .. "|" .. table.concat(fp or {}, ",") .. "|" .. order
    if f._sig ~= fsig then
        f._sig = fsig
        f.lock, f.panel = fl or FULL_LOCK0, fp or FULL_PANEL0
        f.set.section_order = order
    end
    local m = BY_KEY.sheet
    local l, p = cleanList(get("day_lock")), cleanList(get("day_panel"))
    local sig = table.concat(l or {}, ",") .. "|" .. table.concat(p or {}, ",")
    if m._sig == sig then return f end
    m._sig = sig
    m.lock = l or DAY_LOCK0
    if p then
        local out, seen = {}, {}
        for _, k in ipairs(p) do out[#out + 1] = k; seen[k] = true end
        for _, k in ipairs(PANEL_EXTRAS) do if not seen[k] then out[#out + 1] = k end end
        if seen.books == nil then
            -- a página Livros continua no painel; a faixa do livro é que sai da Hoje
            out[#out + 1] = "books"
            m.panel_no_book_band = true
        else
            m.panel_no_book_band = nil
        end
        m.panel = out
    else
        m.panel, m.panel_no_book_band = DAY_PANEL0, nil
    end
    return f
end

-- as duas telas e o ajuste do modo de cada uma
local SCREENS = { "lock", "panel" }
local MODE_SETTING = { lock = "mode_lock", panel = "mode_panel" }
local function screensOf(screen)
    if screen == nil or screen == "both" then return SCREENS end
    return { screen }
end

-- ajustes que só os modos mudam (os que um modo não cita voltam ao padrão)
local MODE_KEYS = {
    "lock_template",
    "lock_agenda_focus",
    "lock_section_order",
    "section_order",
    "panel_focus",
    "side_tasks",
    "lock_side_tasks",
    "screensaver_today_only",
    "panel_stats_style",
    "weather_graph",
    "show_tomorrow",
    "locked_clock",
    "show_today_line",
}
Dashboard.MODE_KEYS = MODE_KEYS
-- os que valem só na tela de descanso (vêm do modo dela)
local LOCK_KEYS = { lock_template = true, lock_agenda_focus = true, lock_section_order = true,
    lock_side_tasks = true, screensaver_today_only = true, locked_clock = true }
local MODE_DEFAULTS = {
    lock_agenda_focus = false,
    screensaver_today_only = false,
    panel_stats_style = "bars",
    weather_graph = true,
    show_tomorrow = false,
    locked_clock = "lock",
    show_today_line = true,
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
    local k = norm(self:getSetting(MODE_SETTING[screen or "panel"] or "mode_panel"))
    if k == "smart" and screen ~= "lock" then return nil end
    return BY_KEY[k] and k or nil
end

--- 7.26: o modelo cujos ajustes estão gravados na tela de descanso. Na
--- Automática, o Dia que se usou por último (de início, o do painel).
local function dayKey(k) return (k == "sheet" or k == "full") and k or nil end
function Dashboard:lockBaseMode()
    local k = self:currentMode("lock")
    if k ~= "smart" then return k or "full" end
    return dayKey(self:getSetting("auto_day")) or dayKey(self:currentMode("panel")) or "full"
end

--- 7.26: só os ajustes da tela de descanso de um modelo (nada é gravado).
function Dashboard.lockSettings(key)
    local out = Dashboard.modeSettings(BY_KEY[key])
    local lock = { hide_on_lock = out.hide_on_lock }
    for k in pairs(LOCK_KEYS) do if out[k] ~= Dashboard.NIL then lock[k] = out[k] end end
    return lock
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
Dashboard.PANEL_TEMPLATES = { cover = "cover", calm = "quote", sheet = "sheet", month = "month", handnote = "handnote" }
function Dashboard:panelTemplate()
    return Dashboard.PANEL_TEMPLATES[self:currentMode("panel") or "full"]
end

--- Grava os ajustes dos modos das duas telas.
function Dashboard:applyModes()
    Dashboard.loadCustom(function(k) return self:getSetting(k) end)
    local t = Dashboard.modeSettings(BY_KEY[self:lockBaseMode()], BY_KEY[self:currentMode("panel") or "full"])
    if self:currentMode("lock") == "smart" then
        -- o que os outros modelos da vez usam também fica ligado no geral
        for _, k in ipairs({ "agenda", self:autoBook() }) do addMasters(t, set(BY_KEY[k].lock)) end
    end
    self:setSettings(t)
    pcall(function() BookAdvisor.invalidate() end)
    Dashboard._year_cache = nil
end

--- Escolhe o modo de uma tela (`screen` "lock" ou "panel"; nil: das duas)
--- e grava os ajustes. Devolve true se o modo existe.
function Dashboard:applyMode(key, _, screen)
    -- 7.8: "keep": só regrava os ajustes dos modos que já estão escolhidos
    if key == "keep" then self:applyModes(); return true end
    local asked = key
    key = norm(key)
    if not BY_KEY[key] or key == "smart" and screen ~= "lock" then return false end
    local t = {}
    -- 7.26: o Dia de agora, para quando a Automática mostrar o dia
    if screen ~= "panel" then
        local was = self:currentMode("lock")
        t.auto_day = dayKey(was)
        -- 7.27: quem deixa Só a capa pela Automática continua com ela no livro aberto
        -- (e quem deixa o Livro, com os detalhes)
        if key == "smart" and (was == "cover" or was == "reading") then t.auto_book = was end
    end
    -- 7.8: pedir o Almanaque (gesto, configuração antiga) liga a faixa do sol e da lua no Dia
    if asked == "almanac" then
        for _, scr in ipairs(screensOf(screen)) do
            if self:getSetting("day_" .. scr) == nil then
                t["day_" .. scr] = { "weather", "agenda", "almanac", "quote" }
        end
    end
end
for _, scr in ipairs(screensOf(screen)) do
    t[MODE_SETTING[scr]] = key
end
    self:setSettings(t)
    self:applyModes()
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
    local tpl = get("lock_template")
    if tpl == "reading" then return "reading" end
    if tpl == "cover" then return "cover" end
    if tpl == "almanac" or tpl == "sheet" then return "sheet" end
    if tpl == "life" or tpl == "month" then return "month" end
    if tpl == "handnote" then return "handnote" end
    if tpl == "quote" then return "calm" end
    if tpl == "minimal" then return "agenda" end
    if get("panel_focus") == "tasks" then return "agenda" end
    return "full"
end

--- O que o modo mostra numa tela (menu e janela de Ajustes).
function Dashboard.modeText(m, screen, T)
    T = T or function(s) return s end
    return T(screen == "lock" and m.lock_text or m.panel_text)
end

--- "Modelo do painel: Dia · Com capas" (traduzido aqui: o menu só
--- traduz o rótulo e um valor inteiro).
function Dashboard:modeLabel(screen)
    local T = require("repouso_i18n").T
    local m = BY_KEY[self:currentMode(screen) or ""]
    local head = T(screen == "lock" and "Modelo da tela de descanso" or "Modelo do painel") .. ": "
    return head .. (m and Dashboard.modeFullName(m, T) or T("escolha um"))
end

--- Submenu do modo de uma tela. 7.16: uma lista só (um modelo por linha) e,
--- no fim, as seções do modelo em uso (só os do Dia têm o que escolher).
--- 7.26: montado ao abrir (os modelos da lista dependem do que está em uso).
function Dashboard:modeItems(screen)
    local T = require("repouso_i18n").T
    local items = {}
    if screen == "lock" then return self:lockModeItems() end -- 7.27 (repouso_autolock.lua)
    for _, m in ipairs(self:modeList(screen)) do
        items[#items + 1] = { radio = true,
            text = Dashboard.modeFullName(m, T),
            help_text = Dashboard.modeText(m, screen),
            checked_func = function() return self:currentMode(screen) == m.key end,
            callback = function() self:applyMode(m.key, nil, screen); self:refreshOpenPanel() end }
    end
    items[#items].separator = true
    items[#items + 1] = self:dayPartsItem(screen)
    return items
end

--- A linha que abre as partes do Dia de uma tela.
function Dashboard:dayPartsItem(screen)
    local function day() return dayKey(screen == "lock" and self:lockBaseMode() or self:currentMode(screen)) end
    return {
        text_func = function()
            local k = day()
            return k == "sheet" and "Faixas do Dia em faixas"
                or k == "full" and "Seções do Dia com capas"
                or "Seções (só nos modelos Dia)"
        end,
        help_text = "O que aparece nesta tela no modelo Dia. Uma parte só aparece se tiver o que mostrar (o clima "
            .. "precisa da cidade, as tarefas do Mindwtr...) e se couber.",
        enabled_func = function() return day() ~= nil end,
        sub_item_table_func = function() return self:customMenu(screen, day() or "full").sub_item_table end,
    }
end

function Dashboard:modeMenu(screen)
    screen = screen or "panel"
    local T = require("repouso_i18n").T
    return {
        text_func = function()
            if screen == "lock" and not self:getSetting("screensaver_enabled") then
                return T("Modelo da tela de descanso") .. ": " .. T("desligada")
            end
            return self:modeLabel(screen)
        end,
        help_text = screen == "lock" and "O que aparece na tela de descanso, quando o Kindle bloqueia."
            or "O que aparece no painel, quando você o abre.",
        sub_item_table_func = function() return self:modeItems(screen) end,
    }
end

--- 7.8: as faixas do Dia numa tela, ligadas e desligadas uma a uma (como
--- "Pick your widgets" do EinkDashboard). Era o modo Personalizado.
Dashboard.DAY_BAND_TEXT = {
    weather = "Clima", agenda = "Agenda", tasks = "Tarefas", almanac = "Sol, lua, estação e feriado",
    books = "O livro que você está lendo", quote = "Grifo do dia", handnote = "Nota à mão (a página mais nova)",
}
function Dashboard:customMenu(screen, which)
    if which == "full" then return self:fullSectionsMenu(screen) end
    local sk = "day_" .. screen
    local function list()
        Dashboard.loadCustom(function(k) return self:getSetting(k) end)
        local m = BY_KEY.sheet
        local out = {}
        for _, k in ipairs(m[screen] or {}) do
            if not (screen == "panel" and k == "books" and m.panel_no_book_band) then out[#out + 1] = k end
        end
        return out
    end
    local function has(key)
        for _, k in ipairs(list()) do if k == key then return true end end
        return false
    end
    local items = {}
    for _, key in ipairs(Dashboard.DAY_BANDS) do
        items[#items + 1] = {
            text = Dashboard.DAY_BAND_TEXT[key],
            checked_func = function() return has(key) end,
            callback = function()
                local out, found = {}, false
                for _, k in ipairs(list()) do
                    if k == key then found = true else out[#out + 1] = k end
                end
                if not found then out[#out + 1] = key end
                local clean = {}
                for _, k in ipairs(out) do
                    local band = false
                    for _, b in ipairs(Dashboard.DAY_BANDS) do if b == k then band = true end end
                    if band then clean[#clean + 1] = k end
                end
                self:setSettings({ [sk] = clean })
                self:applyModes()
                if key == "handnote" then pcall(self.prepareLockHandnote, self, true) end
                self:refreshOpenPanel()
            end,
        }
    end
    return { text = "Faixas do Dia em faixas", sub_item_table = items }
end

--- 7.6.8: as seções do Dia com capas (era o Personalizado), uma a uma, e o
--- que vem primeiro.
function Dashboard:fullSectionsMenu(screen)
    local sk = "custom_" .. screen
    local function list()
        Dashboard.loadCustom(function(k) return self:getSetting(k) end)
        return BY_KEY.full[screen]
    end
    local function has(key)
        for _, k in ipairs(list()) do if k == key then return true end end
        return false
    end
    local function changed(t)
        self:setSettings(t)
        self:applyModes()
        self:refreshOpenPanel()
    end
    local items = {}
    for _, s in ipairs(Dashboard.SECTIONS or {}) do
        if s.key ~= "almanac" and not (screen == "lock" and s.panel_only or screen == "panel" and s.lock_only) then
            local key = s.key
            items[#items + 1] = {
                -- 7.24: sem o nome do Mindwtr quando as tarefas são do TaskNotes
                text = key == "tasks" and self:tasksSource() == "tasknotes" and "Tarefas do dia" or s.text,
                checked_func = function() return has(key) end,
                callback = function()
                    local out, found = {}, false
                    for _, k in ipairs(list()) do
                        if k == key then found = true else out[#out + 1] = k end
                    end
                    if not found then out[#out + 1] = key end
                    changed({ [sk] = out })
                    if key == "handnote" then pcall(self.prepareLockHandnote, self, true) end
                end,
            }
        end
    end
    items[#items].separator = true
    items[#items + 1] = {
        text_func = function()
            return self:getSetting("custom_order") == "books" and "Primeiro os livros" or "Primeiro a agenda"
        end,
        help_text = "O que vem antes no Dia com capas: a agenda ou os livros. Vale para as duas telas.",
        keep_menu_open = true,
        callback = function(tm)
            changed({ custom_order = self:getSetting("custom_order") == "books" and "agenda" or "books" })
            if tm and tm.updateItems then tm:updateItems() end
        end,
    }
    return { text = "Seções do Dia com capas", sub_item_table = items }
end

--- O painel aberto (se houver) é montado de novo com os ajustes novos.
function Dashboard:refreshOpenPanel()
    local s = self.standby_screen
    if s and s.render then
        pcall(s.render, s)
        pcall(function() require("ui/uimanager"):setDirty(s, "full") end)
    end
end

--- Migrações depois da 7.0 (`from` ≥ 11): 7.4 (clima) e 7.6.0 (quem já
--- usava passa para o modo Folha, o layout do EinkDashboard).
function Dashboard.migrateLater(st, from)
    if from < 13 then Dashboard.migrateWeather74(st) end
    if from < 14 then Dashboard._pending_mode = "sheet" end
    if from < 15 then Dashboard.migrate78(st) end
    if from < 16 then Dashboard.dropLife(st) end
end

local function hasNote(list)
    for _, k in ipairs(list or {}) do if k == "handnote" then return true end end
    return false
end
-- as seções do modelo em uso numa tela mostram a nota? (o painel do modelo Nota
-- à mão a desenha pelo próprio modelo, sem a seção)
local function noteInUse(st, scr)
    Dashboard.loadCustom(function(k) return st:readSetting(k) end)
    local m = BY_KEY[norm(st:readSetting(MODE_SETTING[scr])) or "full"] or BY_KEY.full
    return hasNote(m[scr]), m.key
end

--[[ 7.24: a chave geral da nota à mão (`lock_handnote`, "Na tela de descanso")
     saiu do menu; quem manda são as seções de cada tela. Com a chave desligada,
     a nota sai das seções que ela escondia, para nunca voltar sozinha: as da
     tela de descanso (dos dois modelos Dia: não dá para saber em qual ela foi
     escondida) e as do modelo em uso no painel. O modelo Nota à mão é uma
     escolha à parte, que já valia com a chave desligada: fica como está.
     Rodar de novo dá no mesmo. Devolve true se havia o que acertar. ]]
function Dashboard.hideLockNote(st)
    if st:readSetting("lock_handnote") ~= false then return false end
    local function strip(key, default)
        local list = st:readSetting(key)
        if type(list) ~= "table" then list = default end
        if not hasNote(list) then return end
        local out = {}
        for _, k in ipairs(list) do if k ~= "handnote" then out[#out + 1] = k end end
        st:saveSetting(key, out)
    end
    strip("custom_lock", FULL_LOCK0)
    strip("day_lock", DAY_LOCK0)
    local shown, mode = noteInUse(st, "panel")
    if shown then strip(mode == "sheet" and "day_panel" or "custom_panel") end
    local function hide(key)
        local hidden = st:readSetting(key)
        hidden = type(hidden) == "table" and hidden or {}
        hidden.handnote = true
        st:saveSetting(key, hidden)
    end
    hide("hide_on_panel")
    if norm(st:readSetting("mode_lock")) == "handnote" then
        st:saveSetting("lock_handnote", true) -- o que o modelo pede
    else
        hide("hide_on_lock")
    end
    noteInUse(st, "lock") -- (relê as listas)
    return true
end

--- A chave desligada e a nota nas seções em uso: só acontece com quem voltou
--- à 7.23, a desligou lá e atualizou de novo.
function Dashboard.lockNoteMismatch(st)
    if st:readSetting("lock_handnote") ~= false then return false end
    return noteInUse(st, "lock") or noteInUse(st, "panel")
end

--- 7.16: as opções que saíram. Quem usava "Muda com a hora" passa para o Dia
--- com capas (o padrão); o símbolo do calendário volta ao nome; o resto só é
--- esquecido. Notas, tarefas, calendários e datas não são tocados.
Dashboard.REMOVED_716 = {
    "auto_bands",
    "mode_auto_applied",
    "lock_template_by_time",
    "lock_tpl_late",
    "lock_tpl_morning",
    "lock_tpl_afternoon",
    "lock_tpl_evening",
    "calendar_marker",
    "world_clocks",
    "focus_mode",
    "focus_from",
    "focus_to",
    "rain_reminder",
    "show_pace",
    "reading_insights",
    "stand_bold",
    "stand_flip",
}
function Dashboard.dropOptions716(st)
    local used = st:readSetting("lock_template_by_time") == true
    for _, key in ipairs({ "mode_lock", "mode_panel" }) do
        if st:readSetting(key) == "auto" then st:saveSetting(key, "full"); used = true end
    end
    if used and Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
    for _, k in ipairs(Dashboard.REMOVED_716) do st:delSetting(k) end
    pcall(Dashboard.hideLockNote, st) -- 7.24 (na atualização e ao importar um arquivo)
end

--- 7.10.2: o calendário da vida saiu: quem usava a Vida passa para o Mês, e
--- a data de nascimento é apagada dos ajustes.
function Dashboard.dropLife(st)
    for _, k in ipairs({ "birth", "years", "style", "memento", "heading" }) do st:delSetting("life_" .. k) end
    local used = false
    for _, key in ipairs({ "mode_lock", "mode_panel" }) do
        if st:readSetting(key) == "life" then st:saveSetting(key, "month"); used = true end
    end
    if st:readSetting("lock_template") == "life" then st:saveSetting("lock_template", "month"); used = true end
    local ab = st:readSetting("auto_bands")
    for _, t in pairs(type(ab) == "table" and ab or {}) do
        if type(t) == "table" then for b, k in pairs(t) do if k == "life" then t[b] = "month"; used = true end end end
    end
    if used then
        if type(ab) == "table" then st:saveSetting("auto_bands", ab) end
        if Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
    end
end

--- 7.8: o Almanaque vira o Dia em faixas (com a faixa do sol e da lua) e o
--- Personalizado, o Dia com capas (as mesmas seções). A Folha guarda as faixas
--- que mostrava. Não apaga nada: guarda os modos de antes em mode_before_78.
--- Rodar duas vezes dá no mesmo.
function Dashboard.migrate78(st)
    local lock, panel = st:readSetting("mode_lock"), st:readSetting("mode_panel")
    if st:readSetting("mode_before_78") == nil and (lock ~= nil or panel ~= nil) then
        st:saveSetting("mode_before_78", { lock = lock, panel = panel })
    end
    local BANDS = {
        sheet = { "weather", "agenda", "tasks", "quote" },
        almanac = { "weather", "agenda", "almanac", "quote" },
    }
    for scr, key in pairs({ lock = "mode_lock", panel = "mode_panel" }) do
        local old = st:readSetting(key)
        if ALIAS[old] then st:saveSetting(key, ALIAS[old]) end
        local dk = "day_" .. scr
        if st:readSetting(dk) == nil and BANDS[old] then
            local list = {}
            for _, k in ipairs(BANDS[old]) do
                local off = (k == "quote" and st:readSetting("sheet_quote") == false)
                    or (k == "weather" and st:readSetting("sheet_weather") == false)
                if not off then list[#list + 1] = k end
            end
            st:saveSetting(dk, list)
        end
    end
    local ab = st:readSetting("auto_bands")
    if type(ab) == "table" then
        local changed = false
        for _, t in pairs(ab) do
            if type(t) == "table" then
                for b, k in pairs(t) do if ALIAS[k] then t[b] = ALIAS[k]; changed = true end end
            end
        end
        if changed then st:saveSetting("auto_bands", ab) end
    end
    if Dashboard._pending_mode == nil then Dashboard._pending_mode = "keep" end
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
