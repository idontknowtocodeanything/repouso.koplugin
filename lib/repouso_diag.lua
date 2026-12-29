--[[--
Diagnostics, report and memory: what appears in Update and help.
Loaded by main.lua: require("repouso_diag")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local Device = shared.Device
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local T = require("repouso_i18n").T
local UIManager = shared.UIManager
local cover_cache = shared.cover_cache
local scaled_cache = shared.scaled_cache

--- Window with the last lines of the plugin log.
-- Settings that go into the report (no addresses, passwords or location)
local REPORT_KEYS = { "screensaver_enabled", "theme", "night_from", "night_to", "keep_awake",
    "battery_saver", "battery_saver_below", "news_font", "news_justify", "news_spacing",
    "clock_size", "clock_style", "show_battery", "show_agenda", "days_ahead", "max_events",
    "auto_refresh_hours", "show_today_line", "reminder_min", "screensaver_today_only", "show_calendar_tags",
    "show_weather", "weather_provider", "weather_refresh_hours", "forecast_days", "show_icons", "show_books",
    "book_count",
    "show_covers", "show_current", "next_source", "max_scan", "section_order", "show_stats",
    "daily_goal_min", "show_quote", "tap_actions", "update_check", "mindwtr_today_line", "mindwtr_in_agenda" }

--- Removes from a text what must not leave the Kindle: addresses become just the server.
function Dashboard.redact(text)
    text = Log.clean(text) -- user:password@
    text = text:gsub("(%a+://[^%s/?#]+)[^%s]*", "%1/…")
    return text
end

--- Report text: version, device, memory, settings, diagnostics and log.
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

--- Writes the report to <Repouso folder>/repouso-relatorio.txt (to send over USB).
function Dashboard:saveReport()
    local dir = self:icsDir()
    CalendarStore.ensureDir(dir)
    local path = dir .. "/repouso-relatorio.txt"
    local ok = Safe.writeFile(path, self:reportText())
    Log.info(ok and "relatório salvo" or "relatório: falha ao gravar")
    UIManager:show(InfoMessage:new{
        text = ok
                and ("Relatório salvo em:\n" .. path .. "\n\nLigue o Kindle no computador pelo USB e copie o arquivo.")
            or "Não foi possível gravar o relatório.",
    })
    return ok, path
end

--- 7.31: the diagnostics, with the log and lock speed as buttons.
function Dashboard:showDiagnostic()
    Dashboard.patchScreensaver()
    local text = self:diagnosticText()
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok then UIManager:show(InfoMessage:new{ text = text }); return end
    local viewer
    viewer = TextViewer:new{ title = T("Ver diagnóstico"), text = text, justified = false,
        buttons_table = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Registro"), callback = function() self:showLog() end },
            { text = T("Medir velocidade"), callback = function() self:lockBenchmarkInteractive() end },
            { text = T("Fechar"), callback = function() UIManager:close(viewer) end },
        }}, "Diagnóstico")) }
    UIManager:show(viewer)
end

function Dashboard:showLog()
    local lines = Log.tail(80)
    local text = #lines > 0 and table.concat(lines, "\n") or T("O registro está vazio.")
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok then
        UIManager:show(InfoMessage:new{ text = text })
        return
    end
    local viewer
    viewer = TextViewer:new{
        title = T("Registro do Repouso"),
        text = text,
        justified = false,
        buttons_table = Safe.buttons(require("repouso_popup").tall({{
            { text = T("Apagar registro"), callback = function()
                UIManager:close(viewer)
                Log.clear()
                Log.info("registro apagado pelo usuário")
            end },
            { text = T("Salvar relatório"), callback = function()
                UIManager:close(viewer)
                self:saveReport()
            end },
            { text = T("Fechar"), callback = function() UIManager:close(viewer) end },
        }}), "Registro"),
    }
    UIManager:show(viewer)
    -- shows the end (the most recent events)
    pcall(function()
        if viewer.scroll_text_w and viewer.scroll_text_w.scrollToBottom then
            viewer.scroll_text_w:scrollToBottom()
        end
    end)
end

--- "112 MB livres de 256 MB · plugin 1,4 MB" (or just the Lua part, outside Linux).
--- Available memory in kB (MemAvailable, or free + buffers + cache).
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

--- Low memory: releases stored covers (the garbage collector frees those no
--- screen uses) and collects Lua garbage. true if it had to act.
--- "Low memory" limit: 3% of RAM (between 12 and 40 MB; 25 MB if unknown).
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
        -- memory came back (with slack): covers again
        if Dashboard.low_memory and avail / 1024 >= limit_mb + 10 then
            Dashboard.low_memory = nil
            Log.info("memória recuperada: capas de volta")
        end
        return false
    end
    -- already freed recently and it did not help: stops decoding covers (no back and forth)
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

--- 5.4: tight memory for locking with a book open: less than
--- twice the "low memory" limit. On that lock the covers are left out
--- (decoding a large cover is the step that needs the most memory).
function Dashboard.memoryTight(meminfo)
    if not meminfo then
        local f = io.open("/proc/meminfo", "r")
        if f then meminfo = f:read("*a"); f:close() end
    end
    local avail = Dashboard.memAvailableKB(meminfo)
    if not avail then return false end
    return avail / 1024 < 2 * Dashboard.memoryLimitMB(meminfo), math.floor(avail / 1024)
end

--- 7.5: one log line on each wake, with free memory: if the
--- Kindle restarts while asleep, the log shows how it was before.
function Dashboard.logWake()
    Log.info("acordou · " .. Dashboard.memoryText())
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
            local free, buf, cached =
                tonumber(text:match("MemFree:%s*(%d+)")),
                tonumber(text:match("Buffers:%s*(%d+)")),
                tonumber(text:match("\nCached:%s*(%d+)"))
            if free then avail = free + (buf or 0) + (cached or 0) end
        end
        if total and avail then
            parts[#parts + 1] =
                string.format("%d MB livres de %d MB", math.floor(avail / 1024), math.floor(total / 1024))
        end
    end
    parts[#parts + 1] = string.format("Lua %.1f MB", collectgarbage("count") / 1024):gsub("%.", ",")
    return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- 5.5: activity in progress. KOReader's crash.log only says
-- "Segmentation fault", without saying who. Each heavier Repouso job
-- outside the lock (lock preparation, reading preparation) notes in
-- crash.log and in a small file when it starts and when it ends. If
-- KOReader closes midway, the next start knows what Repouso was doing.
-- (The lock already has the same with the steps in suspensao.txt.)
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

--- Runs `fn` noting start and end. Errors from `fn` go back to the caller
--- (the end is noted anyway: a Lua error does not close KOReader).
function Dashboard:withActivity(name, fn, ...)
    -- inside another activity (lock preparation calls the reading one):
    -- just run; whoever started notes the end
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

--- On open: did KOReader close in the middle of a Repouso activity?
--- Returns { name, at } and notes it in the log and diagnostics; or nil.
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

--- 5.4.2: other plugins that work on lock with a book open.
--- Returns a list of warnings (empty if nothing to say). Only reads settings.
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
            return v == nil or v == true -- its default is on
        end)
        if okc and on then
            notes[#notes + 1] = "Customisable Sleep Screen exporta os dados do livro a cada bloqueio"
                .. " (grava no banco de leitura junto com o Repouso); se o bloqueio com livro aberto"
                .. " travar, desligue a exportação ao bloquear nele"
        end
    end
    return notes
end

--- One line at the top of the diagnostics: "all fine" or what needs attention.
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
    if Dashboard.quiet_session then add("preparos pausados até reiniciar o KOReader") end
    do -- 5.6: crash last time, caused by another (only reads crash.log when asked)
        local okc, info = pcall(Dashboard.lastCrash)
        if okc and info and info.launches_after <= 1 and not info.repouso then
            local who = info.last[1] and info.last[1].owner
            add(
                "o KOReader caiu na última vez"
                    .. (who and who ~= "Repouso" and (" (último a escrever: " .. who .. ")") or "")
            )
        end
    end
    if d.fallback_message then add("o último bloqueio usou a mensagem do KOReader (a tela do Repouso falhou)") end
    if d.minimal then add("o último bloqueio usou a tela de emergência") end
    if d.last_result and tostring(d.last_result):find("erro", 1, true) then add("o último bloqueio falhou") end
    local slow = tonumber(self:getSetting("lock_slow_ms")) or 2000
    if d.timing_ms and d.timing_ms > slow then
        add(string.format("bloqueio lento (%.1f s)", d.timing_ms / 1000):gsub("%.", ",", 1))
    end
    local okst, stale = pcall(self.staleText, self)
    if okst and stale then add("dados " .. stale) end
    if d.mindwtr_error then add("erro nas tarefas do Mindwtr") end
    if d.rewrap_limit then add("outro plugin também intercepta a tela de descanso (o Repouso parou de disputar)") end
    if Dashboard.low_memory then add("pouca memória (capas desligadas)") end
    if Dashboard.tight_memory and not Dashboard.low_memory then
        add(
            string.format(
                "último bloqueio com pouca memória: só capas já preparadas (livro aberto, %s MB livres)",
                tostring(d.tight_memory or "?")
            )
        )
    end
    if d.lock_light and d.last_result and tostring(d.last_result):find("erro", 1, true) then
        local okn, notes = pcall(Dashboard.sleepConflicts)
        if okn and #notes > 0 then add("outro plugin trabalha ao bloquear (veja abaixo)") end
    end
    if #issues == 0 then return "Resumo: tudo certo" end
    return "Resumo: " .. table.concat(issues, "; ")
end

--- 7.32: the process through which KOReader hears the Kindle's notices. Its log names it on
--- closing ("lipc-wait-event exited"); KOReader's own code starts it, so only descendants of
--- this process count (the Kindle's scripts run others). Returns how many; nil: /proc unreadable.
function Dashboard.noticeListeners(root)
    root = root or "/proc"
    local function slurp(path)
        local f = io.open(path, "r")
        if not f then return nil end
        local out = f:read("*a")
        f:close()
        return out
    end
    -- "pid (name) state ppid ...": the name may have spaces and parentheses
    local function parent(pid) return tonumber((slurp(root .. "/" .. pid .. "/stat") or ""):match("^.*%) %a (%d+)")) end
    local me = tonumber((slurp(root .. "/self/stat") or ""):match("^(%d+)"))
    if not me then return nil end
    local n = 0
    for pid in require("libs/libkoreader-lfs").dir(root) do
        local cmd = pid:match("^%d+$") and slurp(root .. "/" .. pid .. "/cmdline")
        local exe = cmd and cmd:match("^%Z+") -- the program itself, not the shell that started it
        if exe and exe:match("[^/]+$") == "lipc-wait-event" then
            local up, steps = parent(pid), 0
            while up and up > 1 and up ~= me and steps < 8 do up, steps = parent(up), steps + 1 end
            if up == me then n = n + 1 end
        end
    end
    return n
end

--- 7.32: what the Kindle told KOReader about sleeping (short lines).
function Dashboard.sleepLines()
    local w, lines = Dashboard.sleep_watch or {}, {}
    local function at(t) return t and os.date("%H:%M", t) or "nenhum" end
    lines[1] = "Último bloqueio: " .. at(w.lock) .. " · último acordar: " .. at(w.wake)
    if not (Device.isKindle and Device:isKindle()) then return lines end
    lines[2] = "Sono sem aviso: " .. (w.on and tostring(w.n) .. (w.last and " (último às " .. at(w.last) .. ")" or "")
        or "não dá para saber neste Kindle")
    local ok, n = pcall(Dashboard.noticeListeners)
    lines[3] = "Escuta dos avisos do Kindle: " .. (not (ok and n) and "não deu para conferir"
        or n > 0 and "ativa" or "não encontrada (se o botão de ligar falhar, reinicie o KOReader)")
    return lines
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
        -- 5.3.1: weak network (background waits) and what the lock skipped
        local okh, H = pcall(require, "repouso_http")
        if okh and H.isDown() then
            table.insert(
                lines,
                string.format(
                    "Rede: %s desde a última falha (%s); o automático tenta de novo em %d min",
                    H.WEAK_TEXT,
                    tostring(H.down_err),
                    math.max(1, math.ceil((H.down_until - os.time()) / 60))
                )
            )
        elseif okh and (H.down_count or 0) > 0 then
            table.insert(
                lines,
                string.format("Rede: %d queda(s) desde que o KOReader abriu; agora normal", H.down_count)
            )
        end
        local BA, Ex = package.loaded["repouso_bookadvisor"], package.loaded["repouso_extras"]
        local miss_b = type(BA) == "table" and BA.missed or 0
        local miss_q = type(Ex) == "table" and Ex.Highlight and Ex.Highlight.missed or 0
        if miss_b > 0 or miss_q > 0 then
            table.insert(
                lines,
                string.format(
                    "Bloqueio: usou a lista pronta (%d sugestões, %d grifos ainda não calculados)",
                    miss_b,
                    miss_q
                )
            )
        end
    end
    if Dashboard._missing_parts then
        table.insert(lines, "Partes que não carregaram (reinstale o plugin): " .. Dashboard._missing_parts)
    end
    table.insert(
        lines,
        "Interceptação: "
            .. (
                (ok and Screensaver.show == Dashboard._wrapper) and "ativa (por cima de outros plugins)"
                or "outro plugin está por cima"
            )
    )
    table.insert(
        lines,
        "Tela de descanso no menu: " .. (self:getSetting("screensaver_enabled") and "ligada" or "desligada")
    )
    table.insert(
        lines,
        "Preparo do KOReader (capa em tamanho real): "
            .. (
                (ok and Screensaver.setup == Dashboard._setup_wrapper) and "pulado quando o Repouso assume"
                or "não interceptado"
            )
    )
    do -- 6.0: the lock only uses memory
        local at = Dashboard._snapshot_at
        local m = d.lock_misses
        table.insert(lines, "Retrato do bloqueio: "
            .. (at and ("preparado às " .. os.date("%H:%M", at)) or "ainda não preparado")
            .. (d.lock_at and (" · último bloqueio: " .. (m and #m > 0 and ("lido na hora: " .. table.concat(m, ", "))
                or "tudo da memória")) or "")
            .. (d.snapshot_error and (" · erro: " .. tostring(d.snapshot_error)) or ""))
    end
    local auto = self:autoLockText() -- 7.27
    if auto then table.insert(lines, "Tela de descanso automática: " .. auto) end
    table.insert(lines, "Capa do livro aberto no bloqueio: " .. self:lockCoverText()) -- 7.26.1
    do -- 5.9: downloads in a separate process
        local okb, Bg = pcall(require, "repouso_bg")
        local on = self:getSetting("bg_downloads") ~= false
        local avail = okb and Bg.available()
        local l = okb and Bg.last
        table.insert(lines, "Downloads em processo separado: "
            .. (not on and "desligado no menu" or avail and "ligado" or "indisponível neste KOReader (roda no "
                .. "próprio KOReader)")
            .. (
                l
                    and string.format(
                        " · último: %s, %s em %d s",
                        tostring(l.name),
                        l.ok and "ok" or ("erro: " .. tostring(l.err)),
                        l.secs or 0
                    )
                or ""
            )
    )
    end
    table.insert(lines, require("repouso_memory").text(Dashboard.memAvailableKB()))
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
            .. (pc and string.format(" · painel: %d montagens, %d completas, %d contadas pelo KOReader, %d parciais, %d só relógio, %d puladas",
                pc.renders or 0, pc.full or 0, pc.turns or 0, pc.ui or 0, pc.partial or 0, pc.skipped or 0) or "")
            .. (d.saver_wifi_off and string.format(" · Wi-Fi desligado %dx", d.saver_wifi_off) or ""))
    end
    local ss_type = G_reader_settings and G_reader_settings:readSetting("screensaver_type")
    table.insert(lines, "Tipo da tela de descanso do KOReader: " .. tostring(ss_type or "padrão")
        .. (ss_type == "disable" and " (\"manter a tela como está\": troque por \"capa do livro\")" or ""))
    local delay = G_reader_settings and G_reader_settings:readSetting("screensaver_delay")
    table.insert(lines, "Desbloqueio do KOReader: " .. tostring(delay or "padrão")
        .. (delay == "gesture" and " (incompatível: use outro)" or "")
        .. ((delay == nil or delay == "disable") and string.format(" · toque ao acordar: %s",
            ((tonumber(self:getSetting("lock_tap_secs")) or 0) > 0 and self:getSetting("tap_actions"))
                and (tostring(self:getSetting("lock_tap_secs")) .. " s") or "desligado") or "")
        .. (Dashboard.diag.tap_window and " (usado no último desbloqueio)" or ""))
    do
        local okn, notes = pcall(Dashboard.sleepConflicts)
        if okn then
            for _, n in ipairs(notes) do table.insert(lines, "Outro plugin: " .. n) end
        end
    end
    -- 6.1: AI Assistant (plugin "assistant"): Repouso only uses its public action
    -- (AI Recaps) and does not touch what it changes in KOReader
    do
        local a = self.ui and self.ui.assistant
        table.insert(lines, "AI Assistant: " .. (type(a) == "table"
            and ("ativo" .. ((self.ui and self.ui.document) and " · \"Resumo (IA)\" nos detalhes do livro em leitura"
                or ""))
            or "não encontrado"))
    end
    local SUI = package.loaded["repouso_simpleui"]
    table.insert(lines, "Ações rápidas do SimpleUI: " .. ((SUI and (SUI.registered or 0) > 0)
        and string.format("%d registradas", SUI.registered) or "SimpleUI não encontrado"))
    -- 7.6.2: only whether there is a date (the date itself does not go into the report)
    table.insert(
        lines,
        "Contagem regressiva: "
            .. #(type(self:getSetting("countdown_list")) == "table" and self:getSetting("countdown_list") or {})
            .. " data(s)"
    )
    pcall(function()
        local BS = require("repouso_bookshelf")
        table.insert(
            lines,
            "Bookshelf: "
                .. (
                    BS.present()
                        and ("presente · cartão " .. (BS.onHomeShelf() and "na prateleira" or "fora da prateleira"))
                    or "não encontrado"
                )
        )
    end)
    if d.safe_mode then
        table.insert(lines, "Modo seguro: a suspensão anterior parou em \"" .. d.safe_mode
            .. "\" (o aparelho reiniciou?). A tela foi mostrada sem ícones e sem capas.")
    end
    if d.last_call then
        table.insert(
            lines,
            string.format("Última suspensão: %s (%s)", os.date("%d-%m-%Y %H:%M", d.last_call), d.where or "?")
        )
        table.insert(lines, "Resultado: " .. tostring(d.last_result))
        if d.timing then table.insert(lines, "Tempo para mostrar: " .. d.timing) end
        if d.lock_light then
            table.insert(
                lines,
                "Bloqueio com livro aberto: leve (estatísticas e capas preparadas antes, sem banco ao bloquear)"
            )
        end
    else
        table.insert(lines, "Última suspensão: o Repouso não foi chamado desde que o KOReader abriu")
    end
    do
        local oks, sl = pcall(Dashboard.sleepLines)
        for _, l in ipairs(oks and sl or {}) do table.insert(lines, l) end
    end
    if d.closed_during then
        table.insert(lines, string.format("Fechamento: o KOReader fechou às %s enquanto o Repouso fazia \"%s\"."
            .. " Se repetir, desligue Usar como tela de descanso, em Modelo da tela de descanso, para conferir se a "
            .. "causa é ele.",
            os.date("%d-%m %H:%M", d.closed_during.at or 0), tostring(d.closed_during.name)))
    end
    if Dashboard.quiet_session then
        table.insert(lines, "Preparos em segundo plano: pausados até reiniciar o KOReader ("
            .. (Dashboard.quiet_session == "manual" and "pausa ligada no menu"
                or ("ele fechou durante \"" .. tostring(Dashboard.quiet_session) .. "\""))
            .. "). A tela de descanso funciona igual, montada na hora.")
    end
    if d.warm_deferred then
        local w = d.warm_deferred
        table.insert(lines, string.format("Preparo adiado %d vez(es): %s (última às %s)", w.n or 1, tostring(w.reason),
            os.date("%H:%M", w.at or 0)))
    end
    -- 5.7: X-Ray characters: how many were ready, or why not
    if Dashboard._xray_status then
        local st = Dashboard._xray_status
        local why = st.key == "ok" and string.format("%d personagem(ns) prontos", st.n or 0)
            or (Dashboard.XRAY_HINTS and Dashboard.XRAY_HINTS[st.key]) or tostring(st.key)
        table.insert(lines, string.format("X-Ray (%s): %s", os.date("%H:%M", st.at or 0), why))
    end
    do
        local okc, info = pcall(Dashboard.lastCrash)
        if okc and info then
            for _, l in ipairs(Dashboard.crashLines(info)) do table.insert(lines, l) end
        end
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
    table.insert(lines, self:getSetting("tls_text") or "Certificados HTTPS: não testados (use Testar configuração)")
    local okv, kover = pcall(function() return require("version"):getCurrentRevision() end)
    table.insert(lines, "KOReader: " .. tostring(okv and kover or "?") .. " · Repouso " .. self:installedVersion())
    local okm, mem = pcall(Dashboard.memoryText)
    if okm and mem then table.insert(lines, "Memória: " .. mem) end
    local okz, bytes, files = pcall(CalendarStore.cacheSize, self:icsDir())
    if okz then
        local un = CalendarStore.unsupported_count or 0
        if un > 0 then
            table.insert(
                lines,
                string.format(
                    "Calendários: %d evento(s) com repetição que o plugin não expande (aparecem só na primeira data)",
                    un
                )
            )
        end
        table.insert(
            lines,
            string.format(
                "Cache: %d arquivo(s), %s",
                files,
                bytes >= 1048576 and string.format("%.1f MB", bytes / 1048576)
                    or string.format("%d KB", math.ceil(bytes / 1024))
            )
        )
    end
    table.insert(lines, "Registro: Repouso › Atualização e ajuda › Testes e diagnóstico › Ver diagnóstico")
    return table.concat(lines, "\n")
end


---------------------------------------------------------------------------
-- 5.6: coexistence with other plugins and the last crash.
---------------------------------------------------------------------------

--- Another plugin working hard right now, or low memory? Returns the reason
--- (short text) or nil. Only reads: public X-Ray indicators in the reader and
--- free memory. Never calls anything from another plugin.
local XRAY_BUSY = {
    { "is_sequential_scan_active", "X-Ray pré-gerando o livro" },
    { "_entity_scan_in_progress", "X-Ray escaneando nomes" },
    { "_unit_scan_in_progress", "X-Ray escaneando unidades" },
    { "_story_presence_scanning", "X-Ray escaneando o livro" },
    { "bg_fetch_active", "X-Ray buscando em segundo plano" },
    { "_book_type_detecting", "X-Ray analisando o livro" },
}
function Dashboard.othersBusy(ui, meminfo)
    local okm, tight, mb = pcall(Dashboard.memoryTight, meminfo)
    if okm and tight then return string.format("pouca memória (%s MB livres)", tostring(mb or "?")) end
    local okx, x = pcall(function() return Dashboard.xrayModule and Dashboard.xrayModule(ui) end)
    if okx and type(x) == "table" then
        for _, f in ipairs(XRAY_BUSY) do
            local okf, v = pcall(function() return x[f[1]] end)
            if okf and v then return f[2] end
        end
    end
    return nil
end

--- KOReader's crash.log (KOReader folder). Read only.
function Dashboard.crashLogPaths()
    local paths, seen = {}, {}
    local function add(p) if p and not seen[p] then seen[p] = true; paths[#paths + 1] = p end end
    pcall(function() add(require("datastorage"):getDataDir() .. "/crash.log") end)
    add("crash.log")
    return paths
end

local function readTail(path, bytes)
    local f = io.open(path, "rb")
    if not f then return nil end
    local size = f:seek("end") or 0
    f:seek("set", math.max(0, size - bytes))
    local text = f:read("*a")
    f:close()
    return text
end

-- Who wrote the line (by the start of the message) -> plugin name.
local CRASH_OWNERS = {
    { "^XRay", "X-Ray" }, { "^CacheManager", "X-Ray" }, { "^ChapterAnalyzer", "X-Ray" }, { "^EntityScanner", "X-Ray" },
    { "^Storefront", "Storefront" }, { "^tomedown", "Tomedown" }, { "^Repouso", "Repouso" },
    { "^%[readinglog", "Reading Log" }, { "^simpleui", "SimpleUI" }, { "^KindleFetch", "KindleFetch" },
    { "^Annas", "Annas" }, { "^Assistant", "Assistant" }, { "^bookends", "Bookends" },
}

--- A log line without anything personal: paths, titles (after
--- "/", "=" or quotes) vanish; at most 80 letters.
function Dashboard.crashLineText(msg)
    msg = tostring(msg or ""):gsub("%s+$", "")
    local cut = msg:find("[/=\"']")
    if cut then msg = msg:sub(1, cut - 1):gsub("[%s:,%(]+$", "") .. " …" end
    if #msg > 80 then msg = msg:sub(1, 77):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…" end
    return msg
end

--- Reads the end of crash.log and describes the last crash: { kind, when, last =
--- { {owner, text}... }, repouso = activity or nil, launches_after }. nil if
--- there is no crash in the part read.
function Dashboard.parseCrash(text)
    if type(text) ~= "string" or text == "" then return nil end
    local best, kind
    local function scan(marker, label)
        local pos, from = nil, 1
        while true do
            local a = text:find(marker, from, true)
            if not a then break end
            pos, from = a, a + 1
        end
        if pos and (not best or pos > best) then best, kind = pos, label end
    end
    scan("Segmentation fault", "Segmentation fault")
    scan("\nAborted", "Aborted")
    scan("\nBus error", "Bus error")
    scan("./luajit: ", "erro do Lua")
    if not best then return nil end
    local info = { kind = kind, last = {}, launches_after = 0 }
    if kind == "erro do Lua" then
        local line = text:sub(best):match("^%./luajit: ([^\n]*)") or ""
        local mod = line:match("error loading module '([^']+)'")
        info.kind = mod and ("o KOReader não abriu: arquivo " .. mod .. ".lua com defeito")
            or ("erro do Lua: " .. Dashboard.crashLineText(line))
    end
    local from = best
    while true do
        local a = text:find("launching...", from, true)
        if not a then break end
        info.launches_after, from = info.launches_after + 1, a + 1
    end
    -- crash session: from the last "launching..." before it up to the crash
    local before = text:sub(1, best - 1)
    local start = 1
    do
        local from2 = 1
        while true do
            local a = before:find("launching...", from2, true)
            if not a then break end
            start, from2 = a, a + 1
        end
    end
    local session = before:sub(start)
    local lines = {}
    for l in session:gmatch("[^\n]+") do lines[#lines + 1] = l end
    local state
    for i = #lines, 1, -1 do
        local d, t, msg = lines[i]:match("^(%d%d/%d%d)/%d%d%-(%d%d:%d%d):%d%d%s+%u+%s+(.*)$")
        if d then
            if not info.when then
                local mo, dd = d:match("(%d%d)/(%d%d)")
                info.when = string.format("%s/%s %s", dd, mo, t)
            end
            if #info.last < 3 then
                local owner
                for _, o in ipairs(CRASH_OWNERS) do
                    if msg:find(o[1]) then owner = o[2]; break end
                end
                info.last[#info.last + 1] = { owner = owner, text = Dashboard.crashLineText(msg) }
            end
            -- back to front: the first "terminou" says it was idle;
            -- the first "começou" without an end, that it was in the middle of that
            if state == nil then
                if msg:find("^Repouso: terminou: ") or msg:find("^Repouso: bloqueio terminou") then
                    state = false
                else
                    local b = msg:match("^Repouso: começou: (.+)$")
                    if b then state = b
                    elseif msg:find("^Repouso: bloqueio começou") then state = "tela de descanso" end
                end
            end
        end
    end
    info.repouso = state or nil
    return info
end

--- The last recorded crash (read once per session, only when asked).
function Dashboard.lastCrash(force)
    if Dashboard._crash_info ~= nil and not force then return Dashboard._crash_info or nil end
    local info
    for _, p in ipairs(Dashboard.crashLogPaths()) do
        local ok, text = pcall(readTail, p, 64 * 1024)
        if ok and text then
            local okp, res = pcall(Dashboard.parseCrash, text)
            info = okp and res or nil
            break
        end
    end
    Dashboard._crash_info = info or false
    return info
end

--- Diagnostics lines about the last crash (empty if none).
function Dashboard.crashLines(info)
    if not info then return {} end
    local out = {}
    local quando = info.launches_after <= 1 and "na última vez que o KOReader esteve aberto"
        or string.format("há %d aberturas", info.launches_after - 1)
    out[#out + 1] = string.format("Último travamento: %s%s (%s).", info.kind,
        info.when and (" às " .. info.when) or "", quando)
    for i, l in ipairs(info.last) do
        out[#out + 1] = string.format("%s %s%s", i == 1 and "Logo antes:" or "Antes disso:",
            l.owner and (l.owner .. " · ") or "", l.text)
    end
    if info.repouso then
        out[#out + 1] = "O Repouso estava fazendo: " .. info.repouso
    else
        out[#out + 1] = "O Repouso não estava trabalhando nessa hora."
    end
    return out
end

end
