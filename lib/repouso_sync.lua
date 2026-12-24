--[[--
Atualização do plugin e downloads (calendários, clima, tarefas, notícias),
com as mensagens de erro explicadas.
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
local Updater = shared.Updater
local Weather = shared.Weather
local isConnected = shared.isConnected
local logger = shared.logger

---------------------------------------------------------------------------
-- Atualização do plugin
---------------------------------------------------------------------------
function Dashboard:installedVersion()
    return Updater.installed() or "?"
end

--- Versão nova já encontrada (e ainda não instalada), ou nil.
function Dashboard:pendingUpdate()
    local v = self:getSetting("update_available")
    if v and Updater.compare(v, self:installedVersion()) > 0 then return v end
    return nil
end

--- Procura nova versão. interactive = mensagem com o resultado.
--- opts.notify: mostra o aviso mesmo que esta versão já tenha sido avisada
--- (ao abrir o plugin), mas só uma vez por sessão do KOReader.
function Dashboard:checkUpdate(interactive, done_cb, opts)
    opts = opts or {}
    local function run()
        local msg
        if interactive then
            msg = InfoMessage:new{ text = "Procurando atualização…" }
            UIManager:show(msg)
            UIManager:forceRePaint()
        end
        local ok, remote, err, sha, pre_notes
        if opts.result then
            -- 7.3: já veio do processo separado
            ok, remote, err, sha, pre_notes =
                true, opts.result.remote, opts.result.err, opts.result.sha, opts.result.notes
        else
            ok, remote, err, sha = pcall(Updater.check)
        end
        if msg then UIManager:close(msg) end
        if not ok then remote, err = nil, remote end
        -- só conta como verificado se deu certo; se falhou, tenta de novo em 2 h
        self:setSoft("last_update_try", os.time())
        if remote then self:setSoft("last_update_check", os.time()) end
        local installed = self:installedVersion()
        if remote then
            self:setSetting("update_available", remote)
        end
        if remote and Updater.compare(remote, installed) > 0 then
            local again = opts.notify and Dashboard._update_shown ~= remote
            if interactive or again or self:getSetting("update_notified") ~= remote then
                self:setSetting("update_notified", remote)
                Dashboard._update_shown = remote
                local okc, notes = true, pre_notes
                if not notes then okc, notes = pcall(Updater.changes, installed, nil, sha) end
                self:offerUpdate(remote, installed, okc and notes or nil)
            end
        elseif interactive then
            UIManager:show(InfoMessage:new{ text = remote
                and string.format("O Repouso está atualizado (versão %s).", installed)
                or ("Não foi possível verificar:\n" .. tostring(err)) })
        end
        if done_cb then done_cb(remote) end
    end
    if interactive then
        local okn, NetworkMgr = pcall(require, "ui/network/manager")
        if okn and NetworkMgr.runWhenOnline then
            NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run))
        else
            Safe.call("sem Wi-Fi", run)
        end
    else
        run()
    end
end

--- Alerta de nova versão, com botão para atualizar agora.
function Dashboard:offerUpdate(remote, installed, notes)
    local ok, err = pcall(
        require("repouso_panels").showUpdate,
        self,
        remote,
        installed or self:installedVersion(),
        notes,
        function() self:installUpdate() end
    )
    if not ok then
        -- reserva: o aviso simples de antes, sem a lista de novidades
        logger.warn("Repouso: janela de atualização:", err)
        local ConfirmBox = require("ui/widget/confirmbox")
        UIManager:show(ConfirmBox:new{
            text = string.format(
                "Nova versão do Repouso disponível: %s\n(instalada: %s)\n\nAtualizar agora? Calendários e "
                    .. "configurações são mantidos.",
                remote,
                installed or self:installedVersion()
            ),
            ok_text = "Atualizar",
            cancel_text = "Depois",
            ok_callback = Safe.later("atualizar", function() self:installUpdate() end),
        })
    end
end

function Dashboard:installUpdate()
    local function run()
        local msg = InfoMessage:new{ text = "Baixando a nova versão do Repouso…" }
        UIManager:show(msg)
        UIManager:forceRePaint()
        -- 6.6.6: a tela fica parada durante o download; os toques feitos nela
        -- esperavam na fila e, no fim, caíam na tela de baixo (o botão de
        -- configurações do SimpleUI abria por cima do aviso). Ignorados até
        -- 1 s depois do fim (e destravados de qualquer jeito em 5 s).
        local function touch(on) pcall(UIManager.setIgnoreTouchInput, UIManager, not on) end
        touch(false)
        local ok, version, count = pcall(Updater.install)
        UIManager:close(msg)
        UIManager:scheduleIn(1, function() touch(true) end)
        UIManager:scheduleIn(5, function() touch(true) end)
        if not ok or not version then
            local err = ok and count or version
            Dashboard.diag.last_error = "atualização: " .. tostring(err)
            UIManager:show(InfoMessage:new{ text = "A atualização falhou e nada foi alterado.\n\n" .. tostring(err) })
            return
        end
        self:setSetting("update_available", version)
        local text = string.format(
            "Repouso atualizado para a versão %s (%d arquivos).\nReinicie o KOReader para usar a nova versão.",
            version,
            count
        )
        -- 7.5: nunca reinicia sozinho (na 7.4 o reinício automático em 60 s
        -- parecia o Kindle reiniciando); a pessoa toca quando quiser
        if self.standby_screen and UIManager.restartKOReader then
            self:offerRestart(text)
        elseif UIManager.askForRestart then
            UIManager:askForRestart(text)
        else
            UIManager:show(InfoMessage:new{ text = text })
        end
    end
    local okn, NetworkMgr = pcall(require, "ui/network/manager")
    if okn and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run))
    else
        Safe.call("sem Wi-Fi", run)
    end
end

--- 5.2: volta à versão guardada antes da última atualização (sem internet).
function Dashboard:restorePrevious()
    local prev = Updater.backupVersion()
    if not prev then
        UIManager:show(InfoMessage:new{
            text = "Não há versão anterior guardada. Ela é guardada a cada atualização a partir da 5.2.",
        })
        return
    end
    local ConfirmBox = require("ui/widget/confirmbox")
    UIManager:show(ConfirmBox:new{
        text = string.format(
            "Voltar do Repouso %s para o %s?\n\nSuas configurações, calendários e notícias salvas não mudam. Depois "
                .. "dá para voltar ao %s pelo mesmo item.",
            self:installedVersion(),
            prev,
            self:installedVersion()
        ),
        ok_text = "Voltar",
        cancel_text = "Cancelar",
        ok_callback = Safe.later("voltar versão", function()
            local msg = InfoMessage:new{ text = "Voltando à versão anterior…" }
            UIManager:show(msg)
            UIManager:forceRePaint()
            local ok, version, count = pcall(Updater.restore)
            UIManager:close(msg)
            if not ok or not version then
                local err = ok and count or version
                Dashboard.diag.last_error = "voltar versão: " .. tostring(err)
                UIManager:show(
                    InfoMessage:new{ text = "Não deu para voltar e nada foi alterado.\n\n" .. tostring(err) }
                )
                return
            end
            Log.add("info", "voltou para a versão " .. tostring(version))
            local text = string.format(
                "Repouso voltou para a versão %s (%d arquivos).\nReinicie o KOReader para usá-la.",
                version,
                count
            )
            if UIManager.askForRestart then
                UIManager:askForRestart(text)
            else
                UIManager:show(InfoMessage:new{ text = text })
            end
        end),
    })
end

--- No painel: pergunta se reinicia agora. 7.5: sem contagem; só reinicia
--- com o toque em "Reiniciar agora" (Depois, ou tocar fora, só fecha).
function Dashboard:offerRestart(text)
    local ConfirmBox = require("ui/widget/confirmbox")
    local box = ConfirmBox:new{
        text = text .. "\n\nReinicie quando quiser; nada muda até lá.",
        ok_text = "Reiniciar agora",
        cancel_text = "Depois",
        ok_callback = function()
            Log.info("atualização: reiniciando (pedido no aviso)")
            UIManager:restartKOReader()
        end,
    }
    UIManager:show(box)
    return box
end

--[[ Ao abrir o plugin (painel, início do KOReader) com internet:
     avisa da versão nova, uma vez por sessão. Já sabendo de uma versão nova,
     mostra o aviso (com as novidades); senão, verifica se faz mais de 1 hora. ]]
--- Há um livro aberto na tela (e não a tela do Repouso por cima)?
function Dashboard:isReading()
    if self.standby_screen then return false end
    local ok, ReaderUI = pcall(require, "apps/reader/readerui")
    local inst = ok and type(ReaderUI) == "table" and ReaderUI.instance
    return inst and inst.document ~= nil or false
end

function Dashboard:notifyUpdateOnOpen()
    if not self:getSetting("update_check") or not isConnected() then return false end
    if self:getSetting("travel_mode") then return false end
    -- lendo: não interrompe; avisa quando o livro for fechado
    if self:isReading() then
        Dashboard._update_deferred = true
        return false
    end
    Dashboard._update_deferred = nil
    local pending = self:pendingUpdate()
    if pending then
        if Dashboard._update_shown == pending then return false end
    elseif os.time() - (self:getSetting("last_update_try") or 0) < 3600 then
        return false
    end
    self:checkUpdate(false, nil, { notify = true })
    return true
end

--- Há uma janela do usuário aberta (resumo da manhã, clima, menu…)?
function Dashboard:popupOpen()
    local ok, top = pcall(function() return UIManager:getTopmostVisibleWidget() end)
    if not ok or not top then return false end
    return top ~= self.standby_screen and top.name ~= "repouso_screen" and top.covers_fullscreen ~= true
end

function Dashboard:scheduleUpdateNotice(delay, tries)
    tries = tries or 0
    UIManager:scheduleIn(delay or 3, function()
        Dashboard.whenIdle(function()
            if self._closed then return end
            -- não abre por cima de outra janela: espera ela fechar (até ~10 min)
            if tries < 20 and self:popupOpen() then
                self:scheduleUpdateNotice(30, tries + 1)
                return
            end
            Safe.background("aviso de atualização", self.notifyUpdateOnOpen, self)
        end)
    end)
end

--- Verificação automática: 1x por dia, só com Wi-Fi já conectado.
function Dashboard:maybeCheckUpdate()
    if not self:getSetting("update_check") or not isConnected() then return end
    if self:getSetting("travel_mode") then return end
    -- 5.4: economia de bateria ligada: procura só na tomada
    if not self:canDoExtraNetwork() then return end
    local now = os.time()
    if now - (self:getSetting("last_update_check") or 0) < 20 * 3600 then return end
    if now - (self:getSetting("last_update_try") or 0) < 2 * 3600 then return end
    -- 7.3: os pedidos ao GitHub vão no processo separado (antes a tela
    -- podia ficar parada até 30 s logo depois de acordar)
    local installed = self:installedVersion()
    local h = self:getSetting("bg_downloads") ~= false and require("repouso_bg").run("verificar atualização", function()
        local HttpClient = require("repouso_http")
        HttpClient.background, HttpClient.default_timeout = true, Dashboard.AUTO_TIMEOUT
        local ok, remote, err, sha = pcall(Updater.check)
        if not ok then return { err = tostring(remote) } end
        local notes
        if remote and Updater.compare(remote, installed) > 0 then
            local okc, n = pcall(Updater.changes, installed, nil, sha)
            notes = okc and n or nil
        end
        return { remote = remote, err = err, sha = sha, notes = notes }
    end, function(okb, res)
        if self._closed then return end
        if not okb or type(res) ~= "table" then
            self:setSoft("last_update_try", os.time())
            return
        end
        Safe.call("verificar atualização", self.checkUpdate, self, false, nil, { result = res })
    end, 60)
    if h then return end
    Dashboard.whenIdle(function()
        pcall(require("repouso_http").inBackground, Dashboard.AUTO_TIMEOUT, self.checkUpdate, self, false)
    end)
end

--- 7.0.7: o KOReader diz que o Wi-Fi está desconectado (sem a resposta dele: não).
function Dashboard.offline()
    local ok, NM = pcall(require, "ui/network/manager")
    if not ok or type(NM) ~= "table" or not NM.isConnected then return false end
    local ok2, c = pcall(NM.isConnected, NM)
    return ok2 and c == false
end

--- Atualização silenciosa: só se o Wi-Fi já estiver conectado.
function Dashboard:autoRefresh(done_cb)
    -- modo viagem: nada de downloads automáticos (o toque longo ainda atualiza)
    if self:getSetting("travel_mode") then
        if done_cb then done_cb() end
        return
    end
    -- lendo: nada de rede em segundo plano (logo depois de acordar o Wi-Fi
    -- diz "conectado" antes de funcionar, e cada pedido prendia a tela).
    -- Atualiza ao fechar o livro ou ao abrir o painel.
    if self:isReading() then
        Dashboard.diag.refresh_skipped = os.time()
        if done_cb then done_cb() end
        return
    end
    -- 5.3.1: a rede falhou há pouco (conexão fraca): espera uns minutos em
    -- vez de prender a tela de novo a cada vez que o Kindle acorda
    -- 7.0.7: e, se a rede falhou em vários despertares seguidos, espera cada
    -- vez mais (15 min, 30 min, 1 h, até 2 h) antes de tentar de novo
    if require("repouso_http").isDown() or require("repouso_http").backoff() then
        Dashboard.diag.refresh_skipped = os.time()
        if done_cb then done_cb() end
        return
    end
    UIManager:scheduleIn(5, function() Safe.background("verificar atualização", self.maybeCheckUpdate, self) end)
    local cal, wea = self:staleParts()
    local news = self:newsConfigured() and self:newsStale()
    if (cal or wea or news) and isConnected() then
        self:download(true, cal, wea, done_cb, news)
    elseif done_cb then
        done_cb()
    end
end

-- O que fazer para cada tipo de erro (o mais específico primeiro)
local FIXES = {
    { "chave do Pirate Weather recusada", "confira a chave em Clima › Fonte" },
    { "limite de consultas", "aumente o intervalo em Clima › Atualização automática" },
    { "usuário ou senha", "confira o usuário e a senha em Armazenamento em nuvem" },
    -- 7.3: os caminhos vêm da tabela de caminhos (repouso_menu.lua)
    { "cidade não definida", function() return "escolha a cidade em " .. Dashboard.menuPath("city", true) end },
    {
        "endereço WebDAV não definido",
        function() return "escolha o servidor em " .. Dashboard.menuPath("mindwtr", true) end,
    },
    {
        "HTTP 40[13]",
        {
            calendar = "a URL secreta pode ter mudado: copie de novo nas configurações do Google Agenda",
            default = "acesso recusado pelo servidor",
        },
    },
    {
        "HTTP 404",
        {
            mindwtr = "confira a pasta do Mindwtr (precisa ter o data.json)",
            default = "o endereço não existe mais: confira a URL",
        },
    },
    { "HTTP 429", "muitas consultas: tente mais tarde" },
    { "HTTP 5%d%d", "servidor fora do ar: tente mais tarde" },
    { "[Tt]imeout", "conexão lenta: chegue mais perto do roteador e tente de novo" },
    { "[Cc]ertificate", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "[Hh]andshake", "confira a data e a hora do Kindle (o certificado depende delas)" },
    { "host not found", "sem internet: confira o Wi-Fi" },
    { "[Nn]ame or service not known", "sem internet: confira o Wi-Fi" },
    { "[Nn]etwork is unreachable", "sem internet: confira o Wi-Fi" },
    { "[Cc]onnection refused", "o servidor recusou a conexão: confira o endereço" },
    { "falha de rede", "sem internet: confira o Wi-Fi" },
    { "não foi possível gravar", "o Kindle pode estar sem espaço: apague arquivos que não usa" },
}

--- Acrescenta ao erro o que o usuário pode fazer ("… → confira o Wi-Fi").
--- `kind`: "calendar" | "mindwtr" | "weather".
function Dashboard.explainError(err, kind)
    err = tostring(err or "")
    for _, f in ipairs(FIXES) do
        if err:find(f[1]) then
            local fix = f[2]
            if type(fix) == "table" then fix = fix[kind] or fix.default end
            if type(fix) == "function" then local okf, v = pcall(fix); fix = okf and v or nil end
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
        self:setSetting("mindwtr_queue", #out > 0 and out or nil)
    end
    for k, v in pairs(settings_in) do
        if v == Dashboard.BG_NIL then self:setSetting(k, nil) else self:setSetting(k, v) end
    end
    for k, v in pairs(r.diag or {}) do
        if v == Dashboard.BG_NIL then Dashboard.diag[k] = nil else Dashboard.diag[k] = v end
    end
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
    return t ~= nil and os.time() - t < 360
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
                local okc, errors = CalendarStore.downloadAll(self:icsDir(), { url }, self._cal_labels)
                ctx.cal_ok = okc
                ctx.files = true
                for _, e in ipairs(errors) do
                    table.insert(ctx.lines, Dashboard.explainError(e, "calendar"))
                    ctx.has_error = true
                end
            end, true, i == #urls and function()
                -- depois do último calendário, aqui no KOReader (rápido)
                if cal_ok > 0 then self:setSoft("last_fetch", os.time()) end
                self:trimCacheDaily(urls)
                table.insert(lines, 1, string.format("Calendários: %d de %d atualizado(s).", cal_ok, #urls))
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
                local okf, sent = pcall(self.flushMindwtrQueue, self)
                local Queue = require("repouso_mwqueue")
                if okf and (sent or 0) > 0 then ctx.queue_sent = sent end
                if okf and (sent or 0) > 0 and #Queue.list(self) == 0 then
                    -- 5.3.1: o envio já gravou a lista nova: não baixa tudo de novo
                    local tasks = Mindwtr.load(self:icsDir())
                    okm, n = true, tasks and #tasks or 0
                    ctx.files = true
                else
                    okm, n = Mindwtr.fetch(self:icsDir(), src_url, src_user, src_pass)
                    ctx.files = true
                end
                -- o data.json decodificado pode ser grande: devolve a memória já
                collectgarbage("collect")
            else
                okm, n = nil, src_user
            end
            if okm then
                ctx.settings.mindwtr_last = os.time()
                ctx.diag.mindwtr_error = Dashboard.BG_NIL
                table.insert(ctx.lines, string.format("Tarefas do Mindwtr: %d ativa(s).", n or 0))
            else
                local e = Dashboard.explainError(n, "mindwtr")
                ctx.diag.mindwtr_error = e
                table.insert(ctx.lines, "Tarefas do Mindwtr: " .. e)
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
            ctx.files = true
            if ok then
                table.insert(
                    ctx.lines,
                    err and ("Clima atualizado (" .. Dashboard.explainError(err, "weather") .. ").")
                        or "Clima atualizado."
                )
                if err then ctx.has_error = true end
            else
                table.insert(ctx.lines, "Clima: " .. Dashboard.explainError(err, "weather"))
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
        and (not silent or vault_force or os.time() - (tonumber(self:getSetting("vault_last")) or 0) >= 3600)
    if want_vault and Dashboard.vaultBusy() then
        -- 6.6.1: uma sincronização do cofre por vez; esta fica para o fim da que está rodando
        Dashboard._vault_again = true
        want_vault = false
        if not silent then table.insert(lines, "Cofre do Obsidian: sincronizando; depois vai de novo.") end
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
                    src.images = require("repouso_handtext").images(self, src.only)
                    src.images_record = self:icsDir() .. "/obsidian-imagens.lua"
                    Vault.sendImages(src, res)
                end)
                if not oki then res.errors[#res.errors + 1] = "desenhos: " .. tostring(e) end
            end
            ctx.files = true
            if res then
                local text = Vault.summary(res)
                ctx.settings.vault_last = os.time()
                ctx.settings.vault_text = text
                table.insert(ctx.lines, "Cofre do Obsidian: " .. text .. ".")
                if #res.errors > 0 then
                    Log.add(
                        "aviso",
                        "cofre do Obsidian: " .. table.concat(res.errors, "; ", 1, math.min(3, #res.errors))
                    )
                    ctx.has_error = true
                end
            else
                ctx.settings.vault_text = "erro: " .. tostring(err)
                table.insert(ctx.lines, "Cofre do Obsidian: " .. tostring(err))
                ctx.has_error = true
            end
        end, true, function(r)
            -- nota do dia e salvas relidas do cofre novo
            pcall(function() require("repouso_plugins").invalidate() end)
            -- 7.3: o índice das ligações relê o que mudou (aos poucos, depois)
            if type(r) == "table" then
                pcall(function()
                    require("repouso_vaultnav").invalidate()
                    require("repouso_panels").vaultIndexRefresh(self)
                end)
            end
        end, 300)
    end
    local function markVault(job, on)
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
    local function finish(stopped)
        closeMsg()
        HttpClient.background, HttpClient.default_timeout = nil, nil
        if stopped then
            table.insert(lines, "interrompida (" .. stopped .. ")")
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
                    "Nada para atualizar: adicione um calendário, defina a cidade ou o WebDAV do Mindwtr."
                )
            end
            UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n"), timeout = (not has_error) and 3 or nil })
        end
        -- 6.0: dados novos: o retrato do bloqueio é refeito com o aparelho parado
        -- (7.3: não depois de só sincronizar o cofre: nada do bloqueio mudou)
        if #jobs > 0 and not self._closed and do_cal ~= "vault" then pcall(self.scheduleWarm, self, 5) end
        Dashboard._downloads = math.max(0, (Dashboard._downloads or 1) - 1)
        if done_cb then done_cb() end
    end
    -- 5.3.1: no Atualizar do usuário a mensagem mostra a etapa e um toque nela
    -- cancela o resto (5.9: inclusive a que está baixando agora); na 1ª falha
    -- de rede ruim as outras etapas nem tentam.
    local function progress(i)
        if silent then return end
        closeMsg()
        local label = jobs[i] and jobs[i].label or ""
        local text = #jobs > 1 and string.format("Atualizando %s… (%d de %d)\nToque para cancelar.", label, i, #jobs)
            or string.format("Atualizando %s…\nToque para cancelar.", label)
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
            if self:applyJobResult(r, lines) then has_error = true end
        end
        if job.after then
            local ok, err = pcall(job.after, r)
            if not ok then table.insert(lines, tostring(err)); has_error = true end
        end
        if silent then
            UIManager:scheduleIn(1, function() Dashboard.whenIdle(step) end)
        else
            -- deixa a tela desenhar e o toque de cancelar chegar
            UIManager:scheduleIn(0.2, step)
        end
    end
    step = function()
        i = i + 1
        if i > #jobs then return finish() end
        if cancelled then return finish("cancelada") end
        if Dashboard._suspended then return finish("Kindle bloqueado") end
        if silent and self:isReading() then return finish("livro aberto") end
        -- 7.0.7: o Wi-Fi caiu no meio: as próximas etapas esperam (7.1: também
        -- na atualização pedida por você, em vez de esperar cada tempo-limite)
        if Dashboard.offline() then return finish("sem Wi-Fi") end
        if HttpClient.failedSince(mark) or (silent and HttpClient.isDown()) then
            return finish(string.format("%s; %d etapa(s) não tentada(s)", HttpClient.WEAK_TEXT, #jobs - i + 1))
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
            end, function(ok, r)
                running = nil
                if job.label == "tarefas do Mindwtr" then Dashboard._mw_flushing = nil end
                if job.label == "notícias" then Dashboard._news_running = nil end
                if not ok then
                    local why = tostring(r or "falhou")
                    r = newCtx()
                    if not cancelled then
                        r.lines[1] = job.label .. ": " .. why
                        r.has_error = true
                        -- passou do tempo: a rede está ruim (as próximas esperam)
                        if why == "tempo esgotado" then HttpClient.markDown("timeout") end
                    end
                end
                afterJob(job, r)
            end, job.timeout or ((timeouts[2] or 20) * 2 + 10))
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
            table.insert(lines, "cofre do Obsidian: adiada (sem processo separado)")
            Dashboard._vault_skipped = os.time()
            return afterJob(job, nil)
        end
        -- do jeito de antes, aqui mesmo (sem o recurso, ou etapa que mexe em ajustes)
        HttpClient.background = silent and true or nil
        HttpClient.default_timeout = timeouts
        local ctx = newCtx()
        local ok, err = pcall(job.run, ctx)
        HttpClient.background, HttpClient.default_timeout = nil, nil
        if not ok then table.insert(ctx.lines, tostring(err)); ctx.has_error = true end
        ctx.files = nil -- aqui mesmo: a memória já está em dia
        afterJob(job, ctx)
    end
    Dashboard._downloads = (Dashboard._downloads or 0) + 1 -- (o saverWifiOff espera todos)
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

--- 7.16: "Atualizar tudo agora", do menu: uma vez só, para tudo.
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

end
