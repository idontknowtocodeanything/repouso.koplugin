--[[--
Configurações de versões antigas: o que muda uma vez ao atualizar.
Carregado por main.lua (mixin).
]]
return function(Dashboard, P)
local Log = P.Log
local Updater = P.Updater
local loadSettings = P.loadSettings

-- opções que saíram (3.7.0 "Fora da leitura"): apagadas uma vez
local REMOVED_KEYS = { "open_on_close", "open_on_resume", "open_on_start", "screensaver_not_reading",
    "countdowns", "countdown_days", -- a contagem regressiva saiu na 4.0.2
    "mindwtr_write" } -- 4.5.0: tarefas só leitura (marcar como feita saiu)

--- Versão nova: o modo seguro ligado sozinho (depois de uma falha) é
--- desligado uma vez, para a versão corrigida mostrar a tela completa.
--- O ligado à mão no menu ("manual") fica como está.
function Dashboard.resetSafeModeOnUpdate()
    local st = loadSettings()
    local ver = tostring(Updater.installed() or "?")
    if st:readSetting("safe_checked_version") == ver then return false end
    st:saveSetting("safe_checked_version", ver)
    local safe = st:readSetting("safe_screensaver")
    local cleared = false
    if safe and safe ~= "manual" then
        st:delSetting("safe_screensaver")
        cleared = true
    end
    Dashboard.saveStore(st)
    return cleared
end

--[[ 6.0: configurações migradas uma vez. `settings_version` diz até onde
o arquivo já foi convertido; cada passo roda uma só vez por instalação e
instalações novas começam na versão atual. Antes, as conversões rodavam a
cada abertura do KOReader. ]]
Dashboard.SETTINGS_VERSION = 19
Dashboard._store = function() return loadSettings() end -- (para os testes)

--- Converte o arquivo de configurações até a versão atual. Devolve a
--- versão encontrada (0 = anterior à 6.0) ou nil se já estava em dia.
function Dashboard.migrateSettings()
    local st = loadSettings()
    local from = tonumber(st:readSetting("settings_version")) or 0
    if from >= Dashboard.SETTINGS_VERSION then
        local ok, bad = pcall(Dashboard.lockNoteMismatch, st)
        if ok and bad then pcall(Dashboard.hideLockNote, st); Dashboard.saveStore(st) end
        return nil
    end
    -- 7.25: o resumo da manhã começa desligado; quem já usava continua com ele
    -- (visto antes dos outros passos, que também gravam)
    if st:readSetting("morning_summary") == nil then
        local used = from > 0
        for k in pairs(st.data or {}) do used = used or k ~= "safe_checked_version" end
        if used then st:saveSetting("morning_summary", true) end
        -- 7.27: só uma instalação nova começa na Automática
        Dashboard._pending_smart = not used or nil
    end
    if from < 6 then
        -- quem já usava (configurações guardadas, sem idioma escolhido, de
        -- antes da 4.0) continua em português; instalação nova segue o KOReader
        if st:readSetting("language") == nil then
            for k in pairs(st.data or {}) do
                if k ~= "safe_checked_version" then st:saveSetting("language", "pt"); break end
            end
        end
        -- opções que saíram em versões antigas
        for _, k in ipairs(REMOVED_KEYS) do st:delSetting(k) end
    end
    -- 6.0.1: a semana de leitura saiu da página Semana do painel
    if from < 7 then st:delSetting("week_bars") end
    if from < 8 then Dashboard.migrateOptions63(st) end
    if from < 9 then Dashboard.migrateOptions66(st) end
    -- 6.6.5: as estatísticas saem da tela de descanso (ficam no painel);
    -- quem quiser as liga de novo em Tela de descanso, Estatísticas de leitura
    if from < 10 then
        local h = st:readSetting("hide_on_lock")
        h = type(h) == "table" and h or {}
        h.stats = true
        st:saveSetting("hide_on_lock", h)
    end
    -- 7.0: os modos. Quem já usava ganha o modo mais parecido com o que via
    -- (e os ajustes dele); instalação nova começa no Completo.
    if from < 11 and st:readSetting("mode") == nil then
        Dashboard._pending_mode = Dashboard.guessMode(function(k) return st:readSetting(k) end)
    end
    -- 7.0.2: um modo para cada tela (o de antes vale nas duas)
    if from < 12 then pcall(Dashboard.migrateModes, st) end
    if from >= 11 and from < 16 then pcall(Dashboard.migrateLater, st, from) end
    -- 7.24: o Ink Away volta a ser encontrado; quem já usava o Repouso continua
    -- no caderno que via (troca em Notas à mão, Usar o Ink Away)
    if from >= 6 and from < 18 and st:readSetting("handnote_app") == nil then
        st:saveSetting("handnote_app", "repouso")
    end
    pcall(Dashboard.dropOptions716, st) -- 7.16: as opções que saíram; 7.24: a chave da nota à mão
    st:saveSetting("settings_version", Dashboard.SETTINGS_VERSION)
    Dashboard.saveStore(st)
    pcall(function()
        Log.info(string.format("configurações convertidas da versão %d para a %d", from, Dashboard.SETTINGS_VERSION))
    end)
    return from
end

--[[ 6.3: opções repetidas saíram; o que cada uma fazia passa para o lugar
     único (as listas "O que aparece…"):
     - Tela calma → metas, estatísticas e tarefas fora da tela de descanso
       (e a bateria em dias desligada);
     - "À noite, só livro e leitura" saiu (7.16); o "primeiro compromisso de
       amanhã" continua, à noite;
     - o modelo Leitura mostrava os personagens sem a opção: quem usa o
       modelo fica com "Personagens" ligado;
     - clima numa linha, capa em tela cheia e as linhas clima, agenda e
       grifo do Almanaque: agora seguem a lista (e a Capa é sempre grande). ]]
function Dashboard.migrateOptions63(st)
    local function hide(key)
        local h = st:readSetting("hide_on_lock")
        h = type(h) == "table" and h or {}
        h[key] = true
        st:saveSetting("hide_on_lock", h)
    end
    if st:readSetting("lock_calm") == true then
        for _, k in ipairs({ "stats", "week_goal", "year_goal", "tasks" }) do hide(k) end
        st:saveSetting("show_battery_days", false)
    end
    if st:readSetting("lock_by_time") == true then
        -- o padrão antigo mostrava "Amanhã: …" à noite
        if st:readSetting("show_tomorrow") == nil then st:saveSetting("show_tomorrow", true) end
    end
    if st:readSetting("lock_template") == "reading" then st:saveSetting("lock_xray", true) end
    for _, k in ipairs({ "lock_calm", "lock_by_time", "lock_night_from", "lock_night_to", "lock_weather_line",
        "cover_full", "almanac_weather", "almanac_agenda", "almanac_quote" }) do
        st:delSetting(k)
    end
end

--[[ 6.6: - a linha da lua do Almanaque virou a da estação (quem tinha
       desligado a lua fica com a estação desligada);
     - desbloquear fecha a tela de descanso na hora (padrão novo): os 8 s
       antigos para tocar num item deixavam o desbloqueio lento. Quem escolheu
       outro tempo (5 ou 15 s) continua com ele. ]]
function Dashboard.migrateOptions66(st)
    if st:readSetting("almanac_moon") == false then st:saveSetting("almanac_season", false) end
    st:delSetting("almanac_moon")
    if tonumber(st:readSetting("lock_tap_secs")) == 8 then st:delSetting("lock_tap_secs") end
    st:delSetting("lock_tpl_undo") -- a combinação sugerida saiu do menu
end
end
