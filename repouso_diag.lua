--[[--
Diagnóstico, relatório e memória: o que aparece em Atualização e ajuda.
Carregado por main.lua: require("repouso_diag")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local Device = shared.Device
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local UIManager = shared.UIManager
local cover_cache = shared.cover_cache
local scaled_cache = shared.scaled_cache

--- Janela com as últimas linhas do registro do plugin.
-- Configurações que entram no relatório (nada de endereços, senhas ou local)
local REPORT_KEYS = { "screensaver_enabled", "theme", "night_from", "night_to", "keep_awake",
    "full_refresh_every", "battery_saver", "battery_saver_below", "news_font", "news_justify", "news_spacing", "clock_size", "show_battery", "show_agenda", "days_ahead", "max_events",
    "auto_refresh_hours", "show_today_line", "reminder_min", "screensaver_today_only", "show_calendar_tags",
    "show_weather", "weather_provider", "weather_refresh_hours", "forecast_days", "show_icons", "show_books", "book_count",
    "show_covers", "show_current", "next_source", "max_scan", "section_order", "show_stats", "show_pace",
    "daily_goal_min", "show_quote", "tap_actions", "update_check", "mindwtr_today_line", "mindwtr_in_agenda" }

--- Tira de um texto o que não deve sair do Kindle: endereços viram só o servidor.
function Dashboard.redact(text)
    text = tostring(text or "")
    text = text:gsub("(%a+://)[^%s/]*@", "%1") -- usuário:senha@ em URLs
    text = text:gsub("(%a+://[^%s/?#]+)[^%s]*", "%1/…")
    return text
end

--- Texto do relatório: versão, aparelho, memória, configurações, diagnóstico e registro.
function Dashboard:reportText()
    local out = {}
    local function add(l) out[#out + 1] = l end
    add("Relatório do Repouso " .. tostring(self:installedVersion()) .. " · " .. os.date("%d-%m-%Y %H:%M"))
    local okm, model = pcall(function() return Device.model end)
    add("Aparelho: " .. tostring(okm and model or "?"))
    local okv, ver = pcall(function() return require("version"):getCurrentRevision() end)
    if okv and ver then add("KOReader: " .. tostring(ver)) end
    add(string.format("Memória Lua: %.1f MB", collectgarbage("count") / 1024))
    local okb, bat = pcall(function() return Device:getPowerDevice():getCapacity() end)
    if okb and bat then add("Bateria: " .. tostring(bat) .. "%") end
    add("")
    add("== Configurações")
    for _, k in ipairs(REPORT_KEYS) do add(k .. " = " .. tostring(self:getSetting(k))) end
    add("calendários por URL = " .. #self:calendarUrls())
    add("clima configurado = " .. tostring(self:weatherConfigured()))
    add("fonte do clima = " .. self:weatherSourceText())
    add("Mindwtr = " .. (self:mindwtrCloudRef() and "servidor do KOReader"
        or (self:mindwtrConfigured() and "configuração manual" or "desligado")))
    add("")
    add("== Diagnóstico")
    local okd, diag = pcall(self.diagnosticText, self)
    add(okd and diag or ("erro ao montar o diagnóstico: " .. tostring(diag)))
    add("")
    add("== Registro (mais recente por último)")
    for _, l in ipairs(Log.tail(Log.MAX_LINES)) do add(l) end
    local text = Dashboard.redact(table.concat(out, "\n"))
    local city = self:getSetting("weather_city")
    if type(city) == "string" and #city >= 3 then
        local esc = city:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        text = text:gsub(esc, "(cidade)")
    end
    return text .. "\n"
end

--- Grava o relatório em <pasta do Repouso>/repouso-relatorio.txt (para mandar por USB).
function Dashboard:saveReport()
    local dir = self:icsDir()
    CalendarStore.ensureDir(dir)
    local path = dir .. "/repouso-relatorio.txt"
    local ok = Safe.writeFile(path, self:reportText())
    Log.info(ok and "relatório salvo" or "relatório: falha ao gravar")
    UIManager:show(InfoMessage:new{
        text = ok and ("Relatório salvo em:\n" .. path .. "\n\nLigue o Kindle no computador pelo USB e copie o arquivo.")
            or "Não foi possível gravar o relatório.",
    })
    return ok, path
end

function Dashboard:showLog()
    local lines = Log.tail(80)
    local text = #lines > 0 and table.concat(lines, "\n") or "O registro está vazio."
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok then
        UIManager:show(InfoMessage:new{ text = text })
        return
    end
    local viewer
    viewer = TextViewer:new{
        title = "Registro do Repouso",
        text = text,
        justified = false,
        buttons_table = Safe.buttons({{
            { text = "Apagar registro", callback = function()
                UIManager:close(viewer)
                Log.clear()
                Log.info("registro apagado pelo usuário")
            end },
            { text = "Salvar relatório", callback = function()
                UIManager:close(viewer)
                self:saveReport()
            end },
            { text = "Fechar", callback = function() UIManager:close(viewer) end },
        }}, "Registro"),
    }
    UIManager:show(viewer)
    -- mostra o fim (os eventos mais recentes)
    pcall(function() if viewer.scroll_text_w and viewer.scroll_text_w.scrollToBottom then viewer.scroll_text_w:scrollToBottom() end end)
end

--- "112 MB livres de 256 MB · plugin 1,4 MB" (ou só a parte do Lua, fora do Linux).
--- Memória disponível em kB (MemAvailable, ou livre + buffers + cache).
function Dashboard.memAvailableKB(meminfo)
    local text = meminfo
    if not text then
        local f = io.open("/proc/meminfo", "r")
        if f then text = f:read("*a"); f:close() end
    end
    if not text then return nil end
    local avail = tonumber(text:match("MemAvailable:%s*(%d+)"))
    if avail then return avail end
    local free = tonumber(text:match("MemFree:%s*(%d+)"))
    if not free then return nil end
    return free + (tonumber(text:match("Buffers:%s*(%d+)")) or 0) + (tonumber(text:match("\nCached:%s*(%d+)")) or 0)
end

--- Pouca memória: solta as capas guardadas (o coletor de lixo libera as que
--- nenhuma tela usa) e recolhe o lixo do Lua. true se precisou agir.
--- Limite de "pouca memória": 3% da RAM (entre 12 e 40 MB; 25 MB sem saber).
function Dashboard.memoryLimitMB(meminfo)
    local total = meminfo and tonumber(meminfo:match("MemTotal:%s*(%d+)"))
    if not total then return 25 end
    return math.max(12, math.min(40, math.floor(total / 1024 * 0.03 + 0.5)))
end

function Dashboard.relieveMemory(meminfo, limit_mb, now)
    if not meminfo then
        local f = io.open("/proc/meminfo", "r")
        if f then meminfo = f:read("*a"); f:close() end
    end
    local avail = Dashboard.memAvailableKB(meminfo)
    limit_mb = limit_mb or Dashboard.memoryLimitMB(meminfo)
    now = now or os.time()
    if not avail then return false end
    if avail / 1024 >= limit_mb then
        -- memória voltou (com folga): capas de novo
        if Dashboard.low_memory and avail / 1024 >= limit_mb + 10 then
            Dashboard.low_memory = nil
            Log.info("memória recuperada: capas de volta")
        end
        return false
    end
    -- já liberou há pouco e não adiantou: para de decodificar capas (sem vaivém)
    if Dashboard._relieved_at and now - Dashboard._relieved_at < 1800 then
        if not Dashboard.low_memory then
            Dashboard.low_memory = true
            Log.warn("memória continua baixa: telas sem capas até ela voltar")
        end
        for k in pairs(cover_cache) do cover_cache[k] = nil end
        for k in pairs(scaled_cache) do scaled_cache[k] = nil end
        return false
    end
    Dashboard._relieved_at = now
    for k in pairs(cover_cache) do cover_cache[k] = nil end
    for k in pairs(scaled_cache) do scaled_cache[k] = nil end
    collectgarbage("collect")
    Dashboard.diag.memory_relief = (Dashboard.diag.memory_relief or 0) + 1
    if not Dashboard._mem_logged then
        Dashboard._mem_logged = true
        Log.warn(string.format("pouca memória (%d MB livres): capas guardadas liberadas", math.floor(avail / 1024)))
    end
    return true
end

--- 5.4: memória apertada para o bloqueio com um livro aberto: menos que o
--- dobro do limite de "pouca memória". Nesse bloqueio as capas ficam de fora
--- (decodificar uma capa grande é o passo que mais pede memória).
function Dashboard.memoryTight(meminfo)
    if not meminfo then
        local f = io.open("/proc/meminfo", "r")
        if f then meminfo = f:read("*a"); f:close() end
    end
    local avail = Dashboard.memAvailableKB(meminfo)
    if not avail then return false end
    return avail / 1024 < 2 * Dashboard.memoryLimitMB(meminfo), math.floor(avail / 1024)
end

function Dashboard.memoryText(meminfo)
    local text = meminfo
    if not text then
        local f = io.open("/proc/meminfo", "r")
        if f then text = f:read("*a"); f:close() end
    end
    local parts = {}
    if text then
        local total = tonumber(text:match("MemTotal:%s*(%d+)"))
        local avail = tonumber(text:match("MemAvailable:%s*(%d+)"))
        if not avail then
            local free, buf, cached = tonumber(text:match("MemFree:%s*(%d+)")), tonumber(text:match("Buffers:%s*(%d+)")),
                tonumber(text:match("\nCached:%s*(%d+)"))
            if free then avail = free + (buf or 0) + (cached or 0) end
        end
        if total and avail then
            parts[#parts + 1] = string.format("%d MB livres de %d MB", math.floor(avail / 1024), math.floor(total / 1024))
        end
    end
    parts[#parts + 1] = string.format("Lua %.1f MB", collectgarbage("count") / 1024):gsub("%.", ",")
    return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- 5.5: atividade em andamento. O crash.log do KOReader só diz
-- "Segmentation fault", sem dizer quem. Cada trabalho mais pesado do Repouso
-- fora do bloqueio (preparo do bloqueio, preparo da leitura) anota no
-- crash.log e num arquivo pequeno quando começa e quando termina. Se o
-- KOReader fechar no meio, a próxima abertura sabe o que o Repouso fazia.
-- (O bloqueio já tem o mesmo com as etapas de suspensao.txt.)
---------------------------------------------------------------------------
function Dashboard:activityFile()
    return CalendarStore.cacheDir(self:icsDir()) .. "/atividade.txt"
end

local function writeActivity(self, text)
    pcall(function()
        local f = io.open(self:activityFile(), "w")
        if f then f:write(text); f:close() end
    end)
end

--- Roda `fn` anotando o começo e o fim. Erros de `fn` voltam para quem chamou
--- (o fim é anotado mesmo assim: um erro de Lua não fecha o KOReader).
function Dashboard:withActivity(name, fn, ...)
    -- dentro de outra atividade (o preparo do bloqueio chama o da leitura):
    -- só roda; quem começou anota o fim
    if (Dashboard._activity_depth or 0) > 0 then return fn(...) end
    local logger = require("logger")
    pcall(logger.info, "Repouso: começou:", name)
    writeActivity(self, name .. "|" .. os.time())
    local function pack(...) return { n = select("#", ...), ... } end
    Dashboard._activity_depth = 1
    local res = pack(pcall(fn, ...))
    Dashboard._activity_depth = 0
    writeActivity(self, "ok")
    pcall(logger.info, "Repouso: terminou:", name)
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2, res.n)
end

--- Ao abrir: o KOReader fechou no meio de uma atividade do Repouso?
--- Devolve { name, at } e anota no registro e no diagnóstico; ou nil.
function Dashboard:checkLastActivity()
    local f = io.open(self:activityFile(), "r")
    if not f then return nil end
    local text = f:read("*a") or ""
    f:close()
    local name, at = text:match("^(.-)|(%d+)$")
    writeActivity(self, "ok")
    if not name or name == "" then return nil end
    local res = { name = name, at = tonumber(at) }
    Dashboard.diag.closed_during = res
    Log.warn(string.format("o KOReader fechou enquanto o Repouso fazia: %s (%s)", name, os.date("%d-%m %H:%M", res.at)))
    return res
end

--- 5.4.2: outros plugins que trabalham ao bloquear com um livro aberto.
--- Devolve uma lista de avisos (vazia se nada a dizer). Só lê configurações.
function Dashboard.sleepConflicts()
    local notes = {}
    local loaded = package.loaded
    if type(loaded["css_settings"]) == "table" or type(loaded["css_config"]) == "table" then
        local ss_type = G_reader_settings and G_reader_settings:readSetting("screensaver_type")
        if ss_type == "customisable_ss" then
            notes[#notes + 1] = "Customisable Sleep Screen está escolhido como tela de descanso do KOReader:"
                .. " com o Repouso ligado ele pode aparecer no lugar do Repouso"
        end
        local okc, on = pcall(function()
            local v = loaded["css_settings"].plugin():readSetting("customisable_ss_export_trigger_suspend")
            return v == nil or v == true -- o padrão dele é ligado
        end)
        if okc and on then
            notes[#notes + 1] = "Customisable Sleep Screen exporta os dados do livro a cada bloqueio"
                .. " (grava no banco de leitura junto com o Repouso); se o bloqueio com livro aberto"
                .. " travar, desligue a exportação ao bloquear nele"
        end
    end
    return notes
end

--- Uma linha no topo do diagnóstico: "tudo certo" ou o que precisa de atenção.
function Dashboard:diagnosticSummary()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    local d = Dashboard.diag
    local issues = {}
    local function add(t) issues[#issues + 1] = t end
    if Dashboard._lock_error then add("a tela de descanso não carregou: reinstale o plugin") end
    if self:getSetting("screensaver_enabled") then
        if ok and Screensaver.show ~= Dashboard._wrapper then add("outro plugin está por cima da tela de descanso") end
        local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
        if delay == "gesture" then add("desbloqueio com gesto não é compatível") end
    end
    if d.safe_mode then add("modo seguro ligado (o aparelho reiniciou no bloqueio)") end
    if d.closed_during then add("o KOReader fechou durante: " .. tostring(d.closed_during.name)) end
    if d.fallback_message then add("o último bloqueio usou a mensagem do KOReader (a tela do Repouso falhou)") end
    if d.minimal then add("o último bloqueio usou a tela de emergência") end
    if d.last_result and tostring(d.last_result):find("erro", 1, true) then add("o último bloqueio falhou") end
    local slow = tonumber(self:getSetting("lock_slow_ms")) or 2000
    if d.timing_ms and d.timing_ms > slow then add(string.format("bloqueio lento (%.1f s)", d.timing_ms / 1000):gsub("%.", ",", 1)) end
    local okst, stale = pcall(self.staleText, self)
    if okst and stale then add("dados " .. stale) end
    if d.mindwtr_error then add("erro nas tarefas do Mindwtr") end
    if Dashboard.low_memory then add("pouca memória (capas desligadas)") end
    if Dashboard.tight_memory and not Dashboard.low_memory then
        add(string.format("último bloqueio sem capas (livro aberto, %s MB livres)", tostring(d.tight_memory or "?")))
    end
    if d.lock_light and d.last_result and tostring(d.last_result):find("erro", 1, true) then
        local okn, notes = pcall(Dashboard.sleepConflicts)
        if okn and #notes > 0 then add("outro plugin trabalha ao bloquear (veja abaixo)") end
    end
    if #issues == 0 then return "Resumo: tudo certo" end
    return "Resumo: " .. table.concat(issues, "; ")
end

function Dashboard:diagnosticText()
    local ok, Screensaver = pcall(require, "ui/screensaver")
    local d = Dashboard.diag
    local lines = {}
    do
        local oks, sum = pcall(self.diagnosticSummary, self)
        table.insert(lines, oks and sum or "Resumo: indisponível")
        table.insert(lines, "")
    end
    if d.news_prefetch then
        table.insert(lines, "Notícias completas: " .. d.news_prefetch)
    end
    do
        local okq, Q = pcall(require, "repouso_mwqueue")
        local n = okq and #Q.list(self) or 0
        if n > 0 or d.mindwtr_queue then
            table.insert(lines, string.format("Mindwtr: %d mudança(s) esperando o Wi-Fi", n)
                .. (d.mindwtr_queue and (" · última: " .. d.mindwtr_queue) or ""))
        end
    end
    do
        -- 5.3.1: rede fraca (o segundo plano espera) e o que o bloqueio pulou
        local okh, H = pcall(require, "repouso_http")
        if okh and H.isDown() then
            table.insert(lines, string.format("Rede: %s desde a última falha (%s); o automático tenta de novo em %d min",
                H.WEAK_TEXT, tostring(H.down_err), math.max(1, math.ceil((H.down_until - os.time()) / 60))))
        elseif okh and (H.down_count or 0) > 0 then
            table.insert(lines, string.format("Rede: %d queda(s) desde que o KOReader abriu; agora normal", H.down_count))
        end
        local BA, Ex = package.loaded["repouso_bookadvisor"], package.loaded["repouso_extras"]
        local miss_b = type(BA) == "table" and BA.missed or 0
        local miss_q = type(Ex) == "table" and Ex.Highlight and Ex.Highlight.missed or 0
        if miss_b > 0 or miss_q > 0 then
            table.insert(lines, string.format("Bloqueio: usou a lista pronta (%d sugestões, %d grifos ainda não calculados)", miss_b, miss_q))
        end
    end
    if Dashboard.paused_session then
        table.insert(lines, "Tela do Repouso PAUSADA até reiniciar o KOReader (Testes e diagnóstico)")
    end
    if Dashboard._missing_parts then
        table.insert(lines, "Partes que não carregaram (reinstale o plugin): " .. Dashboard._missing_parts)
    end
    table.insert(lines, "Interceptação: " .. ((ok and Screensaver.show == Dashboard._wrapper)
        and "ativa (por cima de outros plugins)" or "outro plugin está por cima"))
    table.insert(lines, "Tela de descanso no menu: " .. (self:getSetting("screensaver_enabled") and "ligada" or "desligada"))
    table.insert(lines, "Preparo do KOReader (capa em tamanho real): "
        .. ((ok and Screensaver.setup == Dashboard._setup_wrapper) and "pulado quando o Repouso assume" or "não interceptado"))
    if Dashboard.noFramework() then
        local st = Dashboard.kaf_state or {}
        table.insert(lines, "KOReader: sem framework · serviço do bloqueio: " .. tostring(st.last or "não conferido")
            .. (st.count and string.format(" (recriado %dx)", st.count) or ""))
    else
        table.insert(lines, "KOReader: com o framework do Kindle")
    end
    do
        local okb, on = pcall(self.batterySaverOn, self)
        local pc = d.panel_counts
        table.insert(lines, "Economia de bateria: " .. tostring(self:getSetting("battery_saver"))
            .. ((okb and on) and " (ligada agora)" or " (desligada agora)")
            .. (pc and string.format(" · painel: %d montagens, %d completas, %d parciais, %d só relógio, %d puladas",
                pc.renders or 0, pc.full or 0, pc.ui or 0, pc.partial or 0, pc.skipped or 0) or "")
            .. (d.saver_wifi_off and string.format(" · Wi-Fi desligado %dx", d.saver_wifi_off) or ""))
    end
    local ss_type = G_reader_settings and G_reader_settings:readSetting("screensaver_type")
    table.insert(lines, "Tipo da tela de descanso do KOReader: " .. tostring(ss_type or "padrão")
        .. (ss_type == "disable" and " (\"manter a tela como está\": troque por \"capa do livro\")" or ""))
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    table.insert(lines, "Desbloqueio do KOReader: " .. tostring(delay or "padrão")
        .. (delay == "gesture" and " (incompatível: use outro)" or ""))
    do
        local okn, notes = pcall(Dashboard.sleepConflicts)
        if okn then
            for _, n in ipairs(notes) do table.insert(lines, "Outro plugin: " .. n) end
        end
    end
    local SUI = package.loaded["repouso_simpleui"]
    table.insert(lines, "Ações rápidas do SimpleUI: " .. ((SUI and (SUI.registered or 0) > 0)
        and string.format("%d registradas", SUI.registered) or "SimpleUI não encontrado"))
    if d.safe_mode then
        table.insert(lines, "Modo seguro: a suspensão anterior parou em \"" .. d.safe_mode
            .. "\" (o aparelho reiniciou?). A tela foi mostrada sem ícones e sem capas.")
    end
    if d.last_call then
        table.insert(lines, string.format("Última suspensão: %s (%s)", os.date("%d-%m-%Y %H:%M", d.last_call), d.where or "?"))
        table.insert(lines, "Resultado: " .. tostring(d.last_result))
        if d.timing then table.insert(lines, "Tempo para mostrar: " .. d.timing) end
        if d.lock_light then
            table.insert(lines, "Bloqueio com livro aberto: leve (estatísticas e capas preparadas antes, sem banco ao bloquear)")
        end
    else
        table.insert(lines, "Última suspensão: o Repouso não foi chamado desde que o KOReader abriu")
    end
    if d.closed_during then
        table.insert(lines, string.format("Fechamento: o KOReader fechou às %s enquanto o Repouso fazia \"%s\"."
            .. " Se repetir, use Pausar a tela do Repouso para conferir se a causa é ele.",
            os.date("%d-%m %H:%M", d.closed_during.at or 0), tostring(d.closed_during.name)))
    end
    if d.last_tap then table.insert(lines, "Último toque: " .. d.last_tap) end
    if d.last_error then table.insert(lines, "Último erro: " .. d.last_error) end
    if self:mindwtrConfigured() then
        local last = self:getSetting("mindwtr_last") or 0
        table.insert(lines, "Tarefas do Mindwtr: " .. (d.mindwtr_error and ("erro: " .. d.mindwtr_error)
            or (last > 0 and ("atualizadas " .. os.date("%d-%m-%Y %H:%M", last)) or "ainda não baixadas")))
    end
    if self:newsConfigured() then
        local last = tonumber(self:getSetting("news_last")) or 0
        table.insert(lines, "Notícias: " .. (d.news_error and ("erro: " .. d.news_error)
            or (last > 0 and ("atualizadas " .. os.date("%d-%m-%Y %H:%M", last)) or "ainda não baixadas")))
    end
    local okv, kover = pcall(function() return require("version"):getCurrentRevision() end)
    table.insert(lines, "KOReader: " .. tostring(okv and kover or "?") .. " · Repouso " .. self:installedVersion())
    local okm, mem = pcall(Dashboard.memoryText)
    if okm and mem then table.insert(lines, "Memória: " .. mem) end
    local okz, bytes, files = pcall(CalendarStore.cacheSize, self:icsDir())
    if okz then
        local un = CalendarStore.unsupported_count or 0
        if un > 0 then
            table.insert(lines, string.format("Calendários: %d evento(s) com repetição que o plugin não expande (aparecem só na primeira data)", un))
        end
        table.insert(lines, string.format("Cache: %d arquivo(s), %s", files,
            bytes >= 1048576 and string.format("%.1f MB", bytes / 1048576) or string.format("%d KB", math.ceil(bytes / 1024))))
    end
    table.insert(lines, "Registro: Repouso › Atualização e ajuda › Registro do Repouso")
    return table.concat(lines, "\n")
end

end
