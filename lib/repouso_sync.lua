--[[--
Downloads (calendários, clima, tarefas, notícias, cofre), com as mensagens de
erro explicadas. A atualização do plugin: repouso_versions.lua.
Carregado por main.lua: require("repouso_sync")(Dashboard, shared).
]]
return function(Dashboard, shared)
-- 5.4.1: se a atualização cair no meio, este arquivo pode rodar com o
-- main.lua da versão anterior. O que a 5.4 acrescentou ao main.lua e às
-- partes novas ganha aqui uma versão simples, para nada quebrar até a troca
-- terminar (na próxima abertura).
if not Dashboard.invalidateCaches then
    function Dashboard.invalidateCaches()
        for _, m in ipairs({
            "repouso_bookadvisor",
            "repouso_calendarstore",
            "repouso_weather",
            "repouso_mindwtr",
            "repouso_rss",
        }) do
            local mod = package.loaded[m]
            if type(mod) == "table" and mod.invalidate then pcall(mod.invalidate) end
        end
        local Ex = package.loaded["repouso_extras"]
        if type(Ex) == "table" and Ex.Highlight and Ex.Highlight.invalidate then pcall(Ex.Highlight.invalidate) end
        Dashboard._tbr_memo = nil
    end
end
if not Dashboard.charging then
    function Dashboard.charging()
        local ok, c = pcall(function() return require("device"):getPowerDevice():isCharging() end)
        return (ok and c) and true or false
    end
end
if not Dashboard.canDoExtraNetwork then
    function Dashboard:canDoExtraNetwork()
        local ok, on = pcall(function() return self.batterySaverOn and self:batterySaverOn() end)
        return not (ok and on) or Dashboard.charging()
    end
end
local CalendarStore = shared.CalendarStore
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Mindwtr = shared.Mindwtr
local Safe = shared.Safe
local UIManager = shared.UIManager
local Weather = shared.Weather
local isConnected = shared.isConnected
local logger = shared.logger
local I18n = require("repouso_i18n")
local T = I18n.T

--- Há um livro aberto na tela (e não a tela do Repouso por cima)?
--- 7.26.1: `lock`: para a tela de descanso, o painel aberto por cima não
--- esconde o livro (a Automática mostrava o Dia, sem a capa).
function Dashboard:isReading(lock)
    if self.standby_screen and not lock then return false end
    return Dashboard.bookOpen()
end

--- Há um livro aberto, mesmo com o painel por cima?
function Dashboard.bookOpen()
    local ok, ReaderUI = pcall(require, "apps/reader/readerui")
    local inst = ok and type(ReaderUI) == "table" and ReaderUI.instance
    return inst and inst.document ~= nil or false
end


--- 7.0.7: o KOReader diz que o Wi-Fi está desconectado (sem a resposta dele: não).
function Dashboard.offline()
    local ok, NM = pcall(require, "ui/network/manager")
    if not ok or type(NM) ~= "table" or not NM.isConnected then return false end
    local ok2, c = pcall(NM.isConnected, NM)
    return ok2 and c == false
end

--- Atualização silenciosa: só se o Wi-Fi já estiver conectado.
--- `done_cb(novo)`: false se não veio nada novo.
function Dashboard:autoRefresh(done_cb)
    -- modo viagem: nada de downloads automáticos (o toque longo ainda atualiza)
    if self:getSetting("travel_mode") then
        if done_cb then done_cb(false) end
        return
    end
    -- lendo: nada de rede em segundo plano (logo depois de acordar o Wi-Fi
    -- diz "conectado" antes de funcionar, e cada pedido prendia a tela).
    -- Atualiza ao fechar o livro ou ao abrir o painel (refreshOnOpen).
    if self:isReading() then
        Dashboard.diag.refresh_skipped = os.time()
        if done_cb then done_cb(false) end
        return
    end
    -- 5.3.1: a rede falhou há pouco (conexão fraca): espera uns minutos em
    -- vez de prender a tela de novo a cada vez que o Kindle acorda
    -- 7.0.7: e, se a rede falhou em vários despertares seguidos, espera cada
    -- vez mais (15 min, 30 min, 1 h, até 2 h) antes de tentar de novo
    if require("repouso_http").isDown() or require("repouso_http").backoff() then
        Dashboard.diag.refresh_skipped = os.time()
        if done_cb then done_cb(false) end
        return
    end
    -- 7.24: acordar, o Wi-Fi conectar e fechar o livro chamam isto quase juntos:
    -- uma atualização por vez; quem chegou depois é avisado no fim dela
    local full = Dashboard._full_download
    if full and Safe.since(full.at) < 1800 then
        full.waiting[#full.waiting + 1] = done_cb
        return
    end
    UIManager:scheduleIn(5, function() Safe.background("verificar atualização", self.maybeCheckUpdate, self) end)
    local cal, wea = self:staleParts()
    local news = self:newsConfigured() and self:newsStale()
    if (cal or wea or news) and isConnected() then
        self:download(true, cal, wea, done_cb, news)
    elseif done_cb then
        done_cb(false)
    end
end

--- 7.24: o painel aberto por cima de um livro: quem sempre bloqueia lendo não
--- tinha outro momento de atualizar. Só com dados velhos, o Wi-Fi já ligado e o
--- processo separado; fechado o painel, a próxima etapa não começa.
--- Devolve true se vai atualizar.
function Dashboard:refreshOnOpen(done_cb)
    if not self.standby_screen or not Dashboard.bookOpen() or not isConnected() then return false end
    if self:getSetting("bg_downloads") == false or not require("repouso_bg").available() then return false end
    if self:getSetting("travel_mode") or not self:canDoExtraNetwork() then return false end
    local cal, wea = self:staleParts()
    if not (cal or wea or (self:newsConfigured() and self:newsStale())) then return false end
    self:autoRefresh(done_cb)
    return true
end

-- O que fazer para cada tipo de erro (o mais específico primeiro)
local FIXES = {
    -- (o terceiro texto, se há, é o da tela: diz também o que aconteceu)
    { "chave do Pirate Weather recusada", "confira a chave em Repouso › Avançado › Clima › Chave do Pirate Weather",
        "chave do Pirate Weather recusada: confira em Repouso › Avançado › Clima" },
    { "limite de consultas", "aumente o intervalo em Repouso › Avançado › Calendário › Atualização automática",
        "limite de consultas atingido: aumente o intervalo em Repouso › Avançado › Calendário" },
    { "usuário ou senha", "confira o usuário e a senha em Armazenamento em nuvem",
        "usuário ou senha recusados: confira no Armazenamento em nuvem" },
    -- 7.3: os caminhos vêm da tabela de caminhos (repouso_menu.lua)
    { "cidade não definida", function() return "escolha a cidade em " .. Dashboard.menuPath("city", true) end },
    {
        "endereço WebDAV não definido",
        function() return "escolha o servidor em " .. Dashboard.menuPath("mindwtr", true) end,
    },
    {
        "HTTP 40[13]",
        {
            calendar = "o endereço secreto pode ter mudado: copie de novo nas configurações do Google Agenda",
            default = "acesso recusado pelo servidor",
        },
    },
    {
        "HTTP 404",
        {
            mindwtr = "confira a pasta do Mindwtr (precisa ter o data.json)",
            default = "a página não existe mais: confira o endereço",
        },
    },
    { "HTTP 429", "muitas consultas: tente mais tarde" },
    { "HTTP 5%d%d", "servidor fora do ar: tente mais tarde" },
    { "[Tt]imeout", "conexão lenta: chegue mais perto do roteador e tente de novo" },
    { "[Cc]ertificate", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "[Hh]andshake", "confira a data e a hora do Kindle (o certificado depende delas)" },
    -- 7.24: os textos do LuaSocket (o "FIX_ONLY" abaixo tira o técnico da frase)
    { "host or service not provided", "sem internet: confira o Wi-Fi" },
    { "[Tt]emporary failure", "sem internet: confira o Wi-Fi" },
    { "[Nn]o route", "sem internet: confira o Wi-Fi" },
    { "host not found", "sem internet: confira o Wi-Fi" },
    { "[Nn]ame or service not known", "sem internet: confira o Wi-Fi" },
    { "[Nn]etwork is unreachable", "sem internet: confira o Wi-Fi" },
    { "[Cc]onnection refused", "o servidor recusou a conexão: confira o endereço" },
    { "falha de rede", "sem internet: confira o Wi-Fi" },
    { "não foi possível gravar", "o Kindle pode estar sem espaço: apague arquivos que não usa" },
}

-- 7.24: em inglês, da biblioteca de rede: fica só a solução (o texto, no registro)
local FIX_ONLY = { ["[Tt]imeout"] = true, ["[Cc]ertificate"] = true, ["[Hh]andshake"] = true, ["host not found"] = true,
    ["[Nn]ame or service not known"] = true, ["[Nn]etwork is unreachable"] = true, ["[Cc]onnection refused"] = true,
    ["host or service not provided"] = true, ["[Tt]emporary failure"] = true, ["[Nn]o route"] = true }

-- 7.28: os motivos do próprio Repouso que valem na tela
local OWN = {
    { "nenhuma notícia no feed", "nenhuma notícia no feed" },
    { "certificado do servidor", "o certificado do servidor não confere: veja em Testar configuração" },
    { "para outro endereço", "o servidor mandou para outro endereço: confira o endereço" },
    { "com uma página", "abre uma página, não um arquivo: confira o endereço" },
    { "não é um calendário", "não é um calendário: confira o endereço" },
    { "calendário não encontrado", "calendário não encontrado: confira o endereço" },
    { "como CalDAV", "o servidor não respondeu como CalDAV: confira o endereço" },
    { "como WebDAV", "o servidor não respondeu como WebDAV: confira o endereço" },
    { "data%.json", "confira a pasta do Mindwtr (precisa ter o data.json)" },
    { "não é JSON", "confira a pasta do Mindwtr (precisa ter o data.json)" },
    { "ser do Mindwtr", "confira a pasta do Mindwtr (precisa ter o data.json)" },
    { "não está mais no", "o servidor escolhido não está mais no Armazenamento em nuvem: escolha outro" },
    { "não encontrado no servidor", "pasta não encontrada no servidor: confira a pasta escolhida" },
    { "listar o cofre", "o cofre é grande: continua na próxima sincronização" },
    { "confira a data e a hora", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "recusou a conexão", "o servidor recusou a conexão: confira o endereço" },
    { "sem internet", "sem internet: confira o Wi-Fi" },
    { "conexão lenta", "conexão lenta: chegue mais perto do roteador e tente de novo" },
    { "tempo esgotado", "conexão lenta: chegue mais perto do roteador e tente de novo" },
    { "closed", "conexão lenta: chegue mais perto do roteador e tente de novo" },
}

--- 7.28: o erro como a tela mostra: de quem é ("Feed: ") e o que fazer, no
--- idioma escolhido. O texto técnico vai só para o registro.
local function shownError(err, kind, quiet)
    if not quiet then Log.info("erro na atualização: " .. err) end
    local at, fix
    for _, f in ipairs(FIXES) do
        at = err:find(f[1])
        if at then
            fix = f[3] or f[2]
            if type(fix) == "table" then fix = fix[kind] or fix.default end
            if type(fix) == "function" then local okf, v = pcall(fix); fix = okf and v or nil end
            break
        end
    end
    if not fix then
        for _, o in ipairs(OWN) do
            at = err:find(o[1])
            if at then fix = o[2]; break end
        end
    end
    local name = err:sub(1, at and at - 1 or -1):match("^([^:]+): ")
    if name and name:find("error", 1, true) then name = nil end
    return (name and T(name) .. ": " or "") .. T(fix or "não deu certo agora: tente mais tarde")
end

--- Acrescenta ao erro o que o usuário pode fazer ("… → confira o Wi-Fi").
--- `kind`: "calendar" | "mindwtr" | "weather" | "news". `show` (7.28): o texto
--- da tela, sem o técnico ("quiet": sem repetir no registro).
function Dashboard.explainError(err, kind, show)
    err = tostring(err or "")
    if show then return shownError(err, kind, show == "quiet") end
    for _, f in ipairs(FIXES) do
        if err:find(f[1]) then
            local fix = f[2]
            if type(fix) == "table" then fix = fix[kind] or fix.default end
            if type(fix) == "function" then local okf, v = pcall(fix); fix = okf and v or nil end
            if fix and FIX_ONLY[f[1]] then
                Log.info("rede: " .. err)
                local label = err:sub(1, err:find(f[1]) - 1):match("^[^:]+: ") or ""
                return (label:find("error", 1, true) and "" or label) .. fix
            end
            if fix and not err:find(fix, 1, true) then return err .. " → " .. fix end
            return err
        end
    end
    return err
end

--- Limpa o cache no máximo uma vez por dia (depois de baixar os calendários).
function Dashboard:trimCacheDaily(urls, now)
    now = now or os.time()
    local last = tonumber(self:getSetting("cache_trim_at")) or 0
    if now - last < 86400 and now >= last then return end
    self:setSoft("cache_trim_at", now)
    local ok, n, bytes = pcall(CalendarStore.trimCache, self:icsDir(), urls, now)
    if not ok then
        logger.warn("Repouso: limpeza do cache:", n)
    elseif n > 0 then
        Log.add("info", string.format("cache: %d arquivo(s) antigo(s) apagado(s) (%d KB)", n, math.floor(bytes / 1024)))
    end
end

--- 5.9: o que uma etapa deixa para o KOReader aplicar (o mesmo rodando aqui
--- ou num processo separado): linhas da mensagem, ajustes, diagnóstico e o
--- estado da rede. `ctx.settings[k] = NIL` apaga o ajuste.
Dashboard.BG_NIL = "\0nil"
local function newCtx()
    return { lines = {}, settings = {}, diag = {}, has_error = false, cal_ok = 0 }
end

--- Aplica o resultado de uma etapa (venha de onde vier).
function Dashboard:applyJobResult(r, lines)
    if type(r) ~= "table" then return false end
    local HttpClient = require("repouso_http")
    for _, l in ipairs(r.lines or {}) do lines[#lines + 1] = tostring(l) end
    local settings_in = r.settings or {}
    if type(r.queue_before) == "table" then
        -- 6.0: a fila do Mindwtr não é trocada pela do processo separado: sai
        -- da fila de agora só o que ele enviou ou descartou
        local after = settings_in.mindwtr_queue
        settings_in.mindwtr_queue = nil
        local function key(it) return tostring(it.op) .. "|" .. tostring(it.id) .. "|" .. tostring(it.at) end
        local kept = {}
        for _, it in ipairs(type(after) == "table" and after or {}) do kept[key(it)] = true end
        local done = {}
        for _, it in ipairs(r.queue_before) do
            if type(it) == "table" and not kept[key(it)] then done[key(it)] = true end
        end
        local out = {}
        for _, it in ipairs(require("repouso_mwqueue").list(self)) do
            if not done[key(it)] then out[#out + 1] = it end
        end
        settings_in.mindwtr_queue = #out > 0 and out or Dashboard.BG_NIL
    end
    -- 7.24: uma gravação só do arquivo de ajustes, com tudo
    if next(settings_in) ~= nil then
        local t = {}
        for k, v in pairs(settings_in) do t[k] = v == Dashboard.BG_NIL and Dashboard.NIL or v end
        self:setSettings(t)
    end
    for k, v in pairs(r.diag or {}) do
        if v == Dashboard.BG_NIL then Dashboard.diag[k] = nil else Dashboard.diag[k] = v end
    end
    -- 7.28: o que não entrou no Mindwtr ficou numa nota local: diz qual
    local note = type((r.diag or {}).mindwtr_queue_note) == "string" and r.diag.mindwtr_queue_note:match("\t(.+)$")
    if note then require("repouso_mwqueue").notice(note) end
    if type(r.http) == "table" then HttpClient.applyState(r.http) end
    -- o processo separado gravou arquivos novos: a memória relê
    if r.files then
        pcall(CalendarStore.invalidate)
        pcall(function() require("repouso_weather").invalidate() end)
        pcall(Mindwtr.invalidate)
        pcall(function() require("repouso_rss").invalidate() end)
    end
    return r.has_error and true or false
end

--- 6.6.1: o cofre está sincronizando agora? (marca com a hora: um processo
--- que morreu não trava o cofre por mais de 6 minutos)
function Dashboard.vaultBusy()
    local t = Dashboard._vault_running
    return t ~= nil and Safe.since(t) < 360
end

--- 5.9: dentro do processo separado. Os ajustes NÃO são gravados no arquivo
--- (o KOReader pode estar gravando o mesmo arquivo): ficam numa tabela que
--- volta com o resultado e é aplicada pelo KOReader. Devolve essa tabela.
function Dashboard.childMode(silent)
    local HttpClient = require("repouso_http")
    local overlay = {}
    local real_get = Dashboard.getSetting
    Dashboard.setSetting = function(_, k, v) overlay[k] = (v == nil) and Dashboard.BG_NIL or v end
    -- 7.3: o "gravar depois" (setSoft) também volta com o resultado; antes
    -- ficava só no processo separado (a hora das notícias se perdia e toda
    -- atualização automática baixava os feeds de novo)
    Dashboard.setSoft = Dashboard.setSetting
    Dashboard.getSetting = function(plugin, k)
        local o = overlay[k]
        if o == Dashboard.BG_NIL then return nil end
        if o ~= nil then return o end
        return real_get(plugin, k)
    end
    Dashboard._child = true
    HttpClient.background = silent and true or nil
    HttpClient.default_timeout = silent and Dashboard.AUTO_TIMEOUT or Dashboard.USER_TIMEOUT
    return overlay
end

--- `do_cal`: true (calendários, Mindwtr, notícias e cofre), "agenda"
--- (calendários e Mindwtr), "mindwtr" (só as tarefas, ex.: o Atualizar das
--- Tarefas) ou "vault" (só o cofre do Obsidian).
function Dashboard:download(silent, do_cal, do_weather, done_cb, do_news)
    local HttpClient = require("repouso_http")
    local Bg = require("repouso_bg")
    local Tls = require("repouso_tls")
    if not silent then Tls.waiting = {} end -- 7.31: só os servidores que pararem agora
    local urls = (do_cal == true or do_cal == "agenda") and self:calendarUrls() or {}
    local lines, has_error = {}, false
    local cal_ok = 0
    local timeouts = silent and Dashboard.AUTO_TIMEOUT or Dashboard.USER_TIMEOUT
    -- cada parte é uma etapa: uma por vez, com a tela respondendo entre elas.
    -- 5.9: as que só baixam e gravam arquivos (`bg`) rodam num processo
    -- separado: a tela nem para enquanto esperam a rede.
    local jobs = {}
    -- `timeout`: limite próprio no processo separado (segundos acordado)
    local function add(label, run, bg, after, timeout)
        jobs[#jobs + 1] = { label = label, run = run, bg = bg, after = after, timeout = timeout }
    end
    if #urls > 0 then
        for i, url in ipairs(urls) do
            add(#urls > 1 and string.format("calendário %d de %d", i, #urls) or "calendário", function(ctx)
                -- 7.26: `files` só com arquivo novo: sem ele a memória continua valendo
                local same = CalendarStore.unchanged or 0
                local okc, errors = CalendarStore.downloadAll(self:icsDir(), { url }, self._cal_labels)
                ctx.cal_ok = okc
                ctx.files = okc > (CalendarStore.unchanged or 0) - same
                for _, e in ipairs(errors) do
                    table.insert(ctx.lines, Dashboard.explainError(e, "calendar", "show"))
                    ctx.has_error = true
                end
            end, true, i == #urls and function()
                -- depois do último calendário, aqui no KOReader (rápido)
                if cal_ok > 0 then self:setSoft("last_fetch", os.time()) end
                self:trimCacheDaily(urls)
                table.insert(lines, 1, string.format(T("Calendários: %d de %d atualizado(s)."), cal_ok, #urls))
            end or nil)
        end
    end
    if do_cal and do_cal ~= "vault" and self:mindwtrConfigured() then
        -- 6.0: também com mudanças na fila. O processo separado devolve a fila
        -- como estava ao começar; o KOReader tira da fila de agora só o que
        -- foi enviado (uma mudança feita durante o envio não se perde)
        add("tarefas do Mindwtr", function(ctx)
            CalendarStore.ensureDir(self:icsDir())
            if Dashboard._child then
                local q = require("repouso_mwqueue").list(self)
                if #q > 0 then ctx.queue_before = q end
            end
            local okm, n
            local src_url, src_user, src_pass = self:mindwtrSource()
            if src_url then
                -- 5.2: manda antes o que ficou na fila, para baixar já com as mudanças
                local Queue = require("repouso_mwqueue")
                local had = #Queue.list(self) > 0 -- o envio também grava a lista
                local okf, sent = pcall(self.flushMindwtrQueue, self)
                if okf and (sent or 0) > 0 then ctx.queue_sent = sent end
                if okf and (sent or 0) > 0 and #Queue.list(self) == 0 then
                    -- 5.3.1: o envio já gravou a lista nova: não baixa tudo de novo
                    local tasks = Mindwtr.load(self:icsDir())
                    okm, n = true, tasks and #tasks or 0
                    ctx.files = true
                else
                    -- 7.26: a automática pede só se mudou; a sua, ou com algo na fila, baixa inteiro
                    local same
                    okm, n, same = Mindwtr.fetch(self:icsDir(), src_url, src_user, src_pass, nil, silent and not had)
                    ctx.files = had or okm and not same
                end
                -- o data.json decodificado pode ser grande: devolve a memória já
                collectgarbage("collect")
            else
                okm, n = nil, src_user
            end
            if okm then
                ctx.settings.mindwtr_last = os.time()
                ctx.diag.mindwtr_error = Dashboard.BG_NIL
                table.insert(ctx.lines, string.format(T("Tarefas do Mindwtr: %d ativa(s)."), n or 0))
            else
                ctx.diag.mindwtr_error = Dashboard.explainError(n, "mindwtr")
                table.insert(ctx.lines, T("Tarefas do Mindwtr") .. ": " .. Dashboard.explainError(n, "mindwtr", "show"))
                ctx.has_error = true
            end
        end, true, function(r)
            -- tarefas enviadas: o painel aberto mostra a lista nova
            if r and r.queue_sent and self.standby_screen and self.standby_screen.render then
                pcall(self.standby_screen.render, self.standby_screen)
                UIManager:setDirty(self.standby_screen, "ui")
            end
        end, 180) -- data.json grande: até 45 s para baixar e 60 s para enviar
    end
    if do_weather and self:weatherConfigured() then
        add("clima", function(ctx)
            CalendarStore.ensureDir(self:icsDir())
            local ok, err = Weather.fetch(self:icsDir(), self:getSetting("weather_lat"), self:getSetting("weather_lon"),
                { key = self:pirateKey() })
            ctx.files = ok
            if ok then
                table.insert(
                    ctx.lines,
                    err and string.format(T("Clima atualizado (%s)."), Dashboard.explainError(err, "weather", "show"))
                        or T("Clima atualizado.")
                )
                if err then ctx.has_error = true end
            else
                table.insert(ctx.lines, T("Clima") .. ": " .. Dashboard.explainError(err, "weather", "show"))
                ctx.has_error = true
            end
        end, true)
    end
    -- notícias: no "atualizar" do usuário sempre (agora); no automático, a
    -- cada 3 h e aos poucos, em segundo plano (já agenda as próprias etapas)
    if (do_news or (do_cal == true and (not silent or self:newsStale()))) and self:newsConfigured() then
        local nfeeds = #self:newsFeeds()
        add("notícias", function(ctx)
            if silent and not Dashboard._child then
                -- aqui mesmo: um feed por vez, esperando o usuário parar de mexer
                self:fetchNewsInBackground()
            else
                -- 6.0: no processo separado, todos de uma vez (a tela não para)
                local line, err = self:fetchNews()
                ctx.files, ctx.news = true, true
                if line and not silent then table.insert(ctx.lines, line) end
                if line and silent then Log.add(err and "aviso" or "info", "atualização automática: " .. line) end
                if err then ctx.has_error = not silent end
            end
        end, true, function(r)
            -- com o Wi-Fi ainda ligado: o texto completo das manchetes novas, aos poucos
            if r and r.news and silent then
                UIManager:scheduleIn(3, function()
                    Dashboard.whenIdle(function() pcall(self.prefetchNews, self) end)
                end)
            end
        end, math.min(300, nfeeds * (timeouts[2] or 20) + 15))
    end
    -- 6.6: o cofre do Obsidian com o servidor WebDAV (no automático, 1x por hora)
    -- (6.6.1: logo depois de uma anotação no Kindle, mesmo no automático)
    local vault_force = Dashboard._vault_force
    Dashboard._vault_force = nil
    local want_vault = (do_cal == true or do_cal == "vault") and self:vaultCloudRef()
        and (not silent or vault_force or Safe.since(self:getSetting("vault_last")) >= 3600)
    if want_vault and Dashboard.vaultBusy() then
        -- 6.6.1: uma sincronização do cofre por vez; esta fica para o fim da que está rodando
        Dashboard._vault_again = true
        want_vault = false
        if not silent then table.insert(lines, T("Cofre do Obsidian: sincronizando; depois vai de novo.")) end
    end
    if want_vault then
        add("cofre do Obsidian", function(ctx)
            local Vault = require("repouso_vault")
            local src, err = self:vaultSource()
            local res
            local t0 = os.time()
            -- 7.2.1: fora do processo separado (o Kindle não conseguiu abrir
            -- outro, p. ex. com pouca memória), a tela fica parada enquanto
            -- sincroniza: no máximo 45 s por vez (era o limite de 240 s)
            if src and not Dashboard._child then
                src.budget = Dashboard.FG_VAULT_SECS
                src.deadline = os.time() + Dashboard.FG_VAULT_SECS -- 7.3: também a lista e as exclusões
            end
            if src then
                CalendarStore.ensureDir(self:icsDir())
                -- 7.0.4: uma nota só, numa subpasta: a sincronização passa a
                -- partir da raiz do cofre (a pasta com .obsidian), para o
                -- TaskNotes e as notas diárias acharem a configuração deles
                pcall(function()
                    local moved = Vault.adoptRoot(src, self:getSetting("vault_root_checked"))
                    if moved then
                        ctx.settings.vault_root_checked = moved.checked
                        if moved.folder then
                            ctx.settings.obsidian_remote = moved.folder
                            ctx.settings.obsidian_note = moved.only
                            src.extra = require("repouso_tasknotes").syncDirs(src.dir)
                        end
                    end
                end)
                res, err = Vault.sync(src)
                -- 7.0.6: a configuração do TaskNotes acabou de chegar e aponta
                -- outra pasta de tarefas: mais uma rodada, já com ela
                if res and src.only then
                    pcall(function()
                        local TN = require("repouso_tasknotes")
                        TN.invalidate()
                        local again = TN.syncDirs(src.dir)
                        if table.concat(again, "|") ~= table.concat(src.extra or {}, "|") then
                            src.extra = again
                            local res2 = Vault.sync(src)
                            if res2 then
                                for _, k in ipairs({ "down", "up", "removed", "conflicts", "deleted" }) do
                                    if type(res2[k]) == "number" then res[k] = (tonumber(res[k]) or 0) + res2[k] end
                                end
                                res.hand2 = res2.hand
                                for _, e in ipairs(res2.errors or {}) do res.errors[#res.errors + 1] = e end
                            end
                        end
                    end)
                end
            end
            if res then -- 7.23: os desenhos das notas, depois delas
                local oki, e = pcall(function()
                    -- a etapa inteira tem 300 s: cortada no meio, o resultado das notas se perderia
                    src.deadline = src.deadline or t0 + 240
                    local HT = require("repouso_handtext")
                    ctx.hand = HT.scan(src.dir, res.hand, res.hand2)
                    src.images = HT.images(self, src.only, ctx.hand)
                    src.images_record = self:icsDir() .. "/obsidian-imagens.lua"
                    Vault.sendImages(src, res)
                end)
                if not oki then res.errors[#res.errors + 1] = "notas à mão: " .. tostring(e) end
            end
            ctx.files = true
            if res then
                local text = Vault.summary(res)
                ctx.settings.vault_last = os.time()
                ctx.settings.vault_text = text
                table.insert(ctx.lines, T("Cofre do Obsidian") .. ": " .. I18n.list(text) .. ".")
                if #res.errors > 0 or res.held then
                    local why = table.concat(res.errors, "; ", 1, math.min(3, #res.errors))
                    Log.add("aviso", "cofre do Obsidian: " .. (why ~= "" and why or text))
                    ctx.has_error = true
                end
            else
                ctx.settings.vault_text = "erro: " .. tostring(err)
                table.insert(ctx.lines, T("Cofre do Obsidian") .. ": " .. Dashboard.explainError(err, "vault", "show"))
                ctx.has_error = true
            end
        end, true, function(r)
            -- nota do dia e salvas relidas do cofre novo
            pcall(function() require("repouso_plugins").invalidate() end)
            -- 7.3: o índice das ligações relê o que mudou (aos poucos, depois)
            if type(r) == "table" then
                pcall(function() require("repouso_handtext").arrived(self, r.hand) end) -- 7.24: as folhas seguem a nota
                pcall(function()
                    require("repouso_vaultnav").invalidate()
                    require("repouso_panels").vaultIndexRefresh(self)
                end)
            end
        end, 300)
    end
    -- 7.26: os links de receitas, por último e só se já usadas; no automático, nunca fora do processo separado
    local Inbox = self:getSetting("recipes_inbox") and require("repouso_recipe_inbox")
    if Inbox and (do_cal == true or do_weather or do_news) and Inbox.due(silent) then
        add("receitas", function(ctx)
            if silent and not Dashboard._child then return end
            Inbox.job(ctx, silent)
        end, true, function(r) Inbox.finished(r) end, Inbox.BUDGET + 60)
    end
    local function markVault(job, on)
        if job and job.label == "receitas" then Inbox.mark(on) end
        if job and job.label == "cofre do Obsidian" then
            Dashboard._vault_running = on and os.time() or nil
            if not on and Dashboard._vault_again then
                -- 6.6.1: anotou durante a sincronização: mais uma rodada
                Dashboard._vault_again = nil
                UIManager:scheduleIn(2, function() pcall(self.vaultChanged, self) end)
            end
        end
    end
    local msg
    local cancelled = false
    local running -- etapa no processo separado
    local function closeMsg()
        if msg then
            msg.dismiss_callback = nil -- fechar daqui não é "cancelar"
            UIManager:close(msg)
            msg = nil
        end
    end
    local full = do_cal == true or do_weather or do_news -- (só a fila ou só o cofre não conta)
    local ended, fresh = false, false -- fresh: alguma etapa trouxe dados novos
    local function report(stopped)
        closeMsg()
        HttpClient.background, HttpClient.default_timeout = nil, nil
        if stopped then
            table.insert(lines, string.format(T("interrompida (%s)"), T(stopped)))
            if stopped ~= "cancelada" then has_error = true end
        end
        if #lines > 0 then
            Log.add(
                has_error and "aviso" or "info",
                (silent and "atualização automática: " or "atualização: ") .. table.concat(lines, " ")
            )
        end
        if not silent then
            if #lines == 0 then
                table.insert(
                    lines,
                    T("Nada para atualizar: adicione um calendário, defina a cidade ou o WebDAV do Mindwtr.")
                )
            end
            local function tell()
                UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n"), timeout = (not has_error) and 3 or nil })
            end
            -- 7.31: um certificado que não confere: a pergunta no lugar do erro; confiou, baixa de novo
            local function again() self:download(false, do_cal, do_weather, done_cb, do_news) end
            if not Tls.ask(self, { no = tell, again = function()
                local okn, NM = pcall(require, "ui/network/manager")
                if okn and NM.runWhenOnline then NM:runWhenOnline(Safe.wrap("download", again)) else again() end
            end }) then tell() end
        end
        -- 6.0: dados novos: o retrato do bloqueio é refeito com o aparelho parado
        -- (7.3: não depois de só sincronizar o cofre: nada do bloqueio mudou)
        if #jobs > 0 and not self._closed and do_cal ~= "vault" then pcall(self.scheduleWarm, self, 5) end
    end
    local function finish(stopped)
        if ended then return end
        ended = true
        -- antes de tudo: um erro no aviso não deixa a conta presa
        Dashboard._downloads = math.max(0, (Dashboard._downloads or 1) - 1)
        local ok, err = pcall(report, stopped)
        if not ok then Log.warn("atualização: " .. tostring(err)) end
        local mine = full and Dashboard._full_download
        if mine then
            mine.n = mine.n - 1
            if mine.n > 0 then mine = nil else Dashboard._full_download = nil end
        end
        if done_cb then done_cb(fresh) end
        for _, fn in ipairs(mine and mine.waiting or {}) do Safe.call("depois de atualizar", fn, fresh) end
    end
    -- 5.3.1: no Atualizar do usuário a mensagem mostra a etapa e um toque nela
    -- cancela o resto (5.9: inclusive a que está baixando agora); na 1ª falha
    -- de rede ruim as outras etapas nem tentam.
    local function progress(i)
        if silent then return end
        closeMsg()
        local label = I18n.dynamic(jobs[i] and jobs[i].label or "")
        local text = #jobs > 1 and string.format(T("Atualizando %s… (%d de %d)\nToque para cancelar."), label, i, #jobs)
            or string.format(T("Atualizando %s…\nToque para cancelar."), label)
        msg = InfoMessage:new{ text = text, dismiss_callback = function()
            cancelled = true
            msg = nil
            if running then running.cancel("cancelada") end
        end }
        UIManager:show(msg)
        UIManager:forceRePaint()
    end
    if silent then
        -- marca no registro (gravada na hora): se a tela congelar, mostra que foi aqui
        Log.info(string.format("atualização automática: começando (%d etapa(s))", #jobs))
    end
    local mark = HttpClient.mark()
    local i = 0
    local step
    local function afterJob(job, r)
        markVault(job, false)
        if type(r) == "table" then
            cal_ok = cal_ok + (tonumber(r.cal_ok) or 0)
            fresh = fresh or r.files and true or false
            local ok, bad = pcall(self.applyJobResult, self, r, lines)
            if not ok then lines[#lines + 1] = Dashboard.explainError(bad, nil, "show") end
            if bad then has_error = true end
        end
        if job.after then
            local ok, err = pcall(job.after, r)
            if not ok then table.insert(lines, Dashboard.explainError(err, nil, "show")); has_error = true end
        end
        if silent then
            UIManager:scheduleIn(1, function() Dashboard.whenIdle(step) end)
        else
            -- deixa a tela desenhar e o toque de cancelar chegar
            UIManager:scheduleIn(0.2, step)
        end
    end
    local function nextStep()
        i = i + 1
        if i > #jobs then return finish() end
        if cancelled then return finish("cancelada") end
        if Dashboard._suspended then return finish("Kindle bloqueado") end
        if silent and self:isReading() then return finish("livro aberto") end
        -- 7.0.7: o Wi-Fi caiu no meio: as próximas etapas esperam (7.1: também
        -- na atualização pedida por você, em vez de esperar cada tempo-limite)
        if Dashboard.offline() then return finish("sem Wi-Fi") end
        if HttpClient.failedSince(mark) or (silent and HttpClient.isDown()) then
            return finish(string.format(T("%s; %d etapa(s) não tentada(s)"), T(HttpClient.WEAK_TEXT), #jobs - i + 1))
        end
        progress(i)
        local job = jobs[i]
        markVault(job, true)
        if job.bg and self:getSetting("bg_downloads") ~= false then
            -- 5.9: no processo separado; o resultado volta como uma tabela
            running = Bg.run(job.label, function()
                local ctx = newCtx()
                local overlay = Dashboard.childMode(silent)
                -- o que a etapa anotar no diagnóstico volta junto
                local diag0 = {}
                for k, v in pairs(Dashboard.diag) do diag0[k] = v end
                job.run(ctx)
                for k, v in pairs(overlay) do
                    if ctx.settings[k] == nil then ctx.settings[k] = v end
                end
                for k, v in pairs(Dashboard.diag) do
                    if diag0[k] ~= v and ctx.diag[k] == nil then ctx.diag[k] = v end
                end
                for k in pairs(diag0) do
                    if Dashboard.diag[k] == nil and ctx.diag[k] == nil then ctx.diag[k] = Dashboard.BG_NIL end
                end
                ctx.http = HttpClient.state()
                return ctx
            end, function(ok, r, later)
                running = nil
                if job.label == "tarefas do Mindwtr" then Dashboard._mw_flushing = nil end
                if job.label == "notícias" then Dashboard._news_running = nil end
                if later then -- 7.24: sem lugar agora: esta etapa e as outras vão na próxima atualização
                    markVault(job, false)
                    if job.label == "cofre do Obsidian" then Dashboard._vault_force = vault_force end
                    return finish(string.format(T("%s; %d etapa(s) para depois"), T(tostring(r)), #jobs - i + 1))
                end
                if not ok then
                    local why = tostring(r or "falhou")
                    r = newCtx()
                    if not cancelled then
                        r.lines[1] = I18n.dynamic(job.label) .. ": " .. Dashboard.explainError(why, nil, "show")
                        r.has_error = true
                        -- passou do tempo: a rede está ruim (as próximas esperam)
                        if why == "tempo esgotado" then HttpClient.markDown("timeout") end
                    end
                end
                afterJob(job, r)
            end, job.timeout or ((timeouts[2] or 20) * 2 + 10), { asked = not silent, still = function()
                if Dashboard._suspended then return false, "Kindle bloqueado" end
                if silent and self:isReading() then return false, "livro aberto" end
                if Dashboard.offline() then return false, "sem Wi-Fi" end
                markVault(job, true) -- a espera pela vez não conta no tempo do cofre (vaultBusy)
                return true
            end })
            if running then
                -- enquanto o processo separado envia a fila ou baixa as
                -- notícias, o KOReader não começa o mesmo envio por outro caminho
                if job.label == "tarefas do Mindwtr" then Dashboard._mw_flushing = true end
                if job.label == "notícias" then Dashboard._news_running = true end
                return
            end
        end
        -- 7.2.1: sincronização automática do cofre (logo depois de excluir ou
        -- anotar) sem o processo separado: fica para depois, para a tela
        -- não congelar. A que você pede em Sincronizar roda aqui, limitada.
        if job.bg and silent and job.label == "cofre do Obsidian" then
            table.insert(lines, T("cofre do Obsidian: adiada (sem processo separado)"))
            Dashboard._vault_skipped = os.time()
            return afterJob(job, nil)
        end
        -- do jeito de antes, aqui mesmo (sem o recurso, ou etapa que mexe em ajustes)
        HttpClient.background = silent and true or nil
        HttpClient.default_timeout = timeouts
        local ctx = newCtx()
        local ok, err = pcall(job.run, ctx)
        HttpClient.background, HttpClient.default_timeout = nil, nil
        if not ok then table.insert(ctx.lines, Dashboard.explainError(err, nil, "show")); ctx.has_error = true end
        fresh, ctx.files = fresh or ctx.files and true or false, nil -- aqui mesmo: a memória já está em dia
        afterJob(job, ctx)
    end
    step = function()
        local ok, err = pcall(nextStep)
        if not ok then
            lines[#lines + 1] = Dashboard.explainError(err, nil, "show")
            finish("erro")
        end
    end
    Dashboard._downloads = (Dashboard._downloads or 0) + 1 -- (o saverWifiOff espera todos)
    if full then
        local f = Dashboard._full_download or { n = 0, waiting = {} }
        f.n, f.at = f.n + 1, os.time()
        Dashboard._full_download = f
    end
    if #jobs == 0 then return finish() end
    step()
end
-- 5.3.1: tempos mais curtos. Automático: até 5 s parado (link morto falha
-- logo) e 15 s no total por pedido; pedido do usuário: 8 s e 20 s. Arquivos
-- grandes (data.json do Mindwtr) têm tempo próprio.
Dashboard.AUTO_TIMEOUT = { 5, 15 }
Dashboard.FG_VAULT_SECS = 45 -- 7.2.1: cofre sincronizado sem o processo separado
Dashboard.USER_TIMEOUT = { 8, 20 }

--- Recalcula sugestões e baixa calendários + clima.
--- Interativo: liga o Wi-Fi se preciso. Silencioso: só se já conectado.
--- Há algo para baixar (calendário, clima, tarefas, notícias ou cofre)?
function Dashboard:hasSources()
    return #self:calendarUrls() > 0 or self:weatherConfigured() or self:mindwtrConfigured() or self:newsConfigured()
        or self:vaultCloudRef() ~= nil
end

--- 7.16: "Atualizar agora", do menu: uma vez só, para tudo.
function Dashboard:refreshEverything()
    if not self:hasSources() then
        Dashboard.invalidateCaches()
        UIManager:show(InfoMessage:new{
            text = require("repouso_i18n").T("Nada para baixar ainda. Comece pela Configuração guiada."),
        })
        return false
    end
    self:runAction({ refresh = true })
    return true
end

function Dashboard:refreshAll(silent, done_cb)
    Dashboard.invalidateCaches()
    self:scheduleWarm(1)
    if not self:hasSources() or (silent and not isConnected()) then
        if done_cb then done_cb() end
        return
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    -- 7.3: silencioso (já conectado): direto. O runWhenOnline do KOReader
    -- consulta o DNS aqui na tela e, sem internet, pode perguntar pelo Wi-Fi
    -- sem nunca chamar de volta (o painel não se redesenhava)
    if silent then
        Safe.background("download", self.download, self, silent, true, true, done_cb)
    elseif ok and NetworkMgr.runWhenOnline then
        local was_on = Dashboard.wifiOn()
        local function done(...)
            if self.saverWifiOff then self:saverWifiOff(was_on) end
            if done_cb then done_cb(...) end
        end
        NetworkMgr:runWhenOnline(
            function() Safe.background("download", self.download, self, silent, true, true, done) end
        )
    else
        self:download(silent, true, true, done_cb)
    end
end

-- a procura e a troca de versão: repouso_versions.lua (pedido daqui para valer
-- também com o main.lua da versão anterior)
require("repouso_versions")(Dashboard, shared)
end
