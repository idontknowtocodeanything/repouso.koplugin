--[[--
Atualização do próprio plugin: procurar, avisar, instalar e voltar à versão
anterior. (Baixar e trocar os arquivos: repouso_updater.lua.)
Carregado por repouso_sync.lua: require("repouso_versions")(Dashboard, shared).
]]
return function(Dashboard, shared)
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local UIManager = shared.UIManager
local Updater = shared.Updater
local isConnected = shared.isConnected
local logger = shared.logger
local T = require("repouso_i18n").T

--- 7.28: por que não deu, sem o texto técnico (que vai para o registro).
local function reason(where, err)
    err = tostring(err)
    Log.add("aviso", where .. ": " .. err)
    if err == require("repouso_tls").GITHUB_TEXT then return T(err) end
    if err:find("gravar", 1, true) or err:find("guardar a versão", 1, true) or err:find("[Nn]o space") then
        return T("Não deu para gravar no Kindle. Veja se há espaço livre.")
    end
    if err:find("cópia guardada", 1, true) then return T("A versão guardada está incompleta.") end
    if err:find("HTTP %d") or err:find("conteúdo diferente", 1, true) then return T("O GitHub não respondeu direito. Tente de novo mais tarde.") end
    return require("repouso_neterror").text(err)
end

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
            msg = InfoMessage:new{ text = T("Procurando atualização…") }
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
                and string.format(T("O Repouso está atualizado (versão %s)."), installed)
                or (T("Não deu para verificar.") .. " " .. reason("procurar atualização", err)) })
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
        require("repouso_popup").confirm({
            text = string.format(
                T("Nova versão do Repouso disponível: %s\n(instalada: %s)\n\nAtualizar agora? Calendários e "
                    .. "configurações são mantidos."),
                remote,
                installed or self:installedVersion()
            ),
            ok_text = T("Atualizar"),
            cancel_text = T("Depois"),
            ok_callback = Safe.later("atualizar", function() self:installUpdate() end),
        })
    end
end

function Dashboard:installUpdate()
    local function locked() return Dashboard._suspended or Safe.locking or false end
    local function run()
        if locked() then return end -- o Wi-Fi ligou com o Kindle já bloqueado
        local msg
        local function say(text)
            if msg then UIManager:close(msg) end
            msg = InfoMessage:new{ text = text }
            UIManager:show(msg)
            UIManager:forceRePaint()
        end
        local function waiting(on, busy)
            say(not on and T("Baixando a nova versão do Repouso…")
                or busy and T("GitHub ocupado, tentando de novo…") or T("A conexão falhou, tentando de novo…"))
        end
        waiting(false)
        -- 6.6.6: a tela fica parada durante o download; os toques feitos nela
        -- esperavam na fila e, no fim, caíam na tela de baixo (o botão de
        -- configurações do SimpleUI abria por cima do aviso). Ignorados até
        -- 1 s depois do fim (e destravados de qualquer jeito em 5 s).
        local function touch(on) pcall(UIManager.setIgnoreTouchInput, UIManager, not on) end
        touch(false)
        local ok, version, count, kept = pcall(Updater.install, nil, nil, nil, { stop = locked, waiting = waiting })
        UIManager:close(msg)
        UIManager:scheduleIn(1, function() touch(true) end)
        UIManager:scheduleIn(5, function() touch(true) end)
        if not ok or not version then
            local err = ok and count or version
            Dashboard.diag.last_error = "atualização: " .. tostring(err)
            -- 7.30: parou no meio da troca (a marca ficou): não é "nada mudou"
            local half = Updater.halfway()
            local text = half and T("O espaço acabou no meio da troca. Libere espaço no Kindle e reinicie o KOReader: a atualização termina sozinha.")
                or T("A atualização falhou e nada mudou.") .. "\n\n" .. reason("atualização", err)
            if ok and (kept or 0) > 0 then
                text = text .. "\n\n" .. T("O que já foi baixado está guardado: tentando de novo, continua de onde parou.")
            end
            UIManager:show(InfoMessage:new{ text = text })
            return
        end
        self:setSetting("update_available", version)
        local text = string.format(
            T("Repouso atualizado para a versão %s (%d arquivos).\nReinicie o KOReader para usar a nova versão."),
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
            text = T("Não há versão anterior guardada. Ela é guardada a cada atualização."),
        })
        return
    end
    require("repouso_popup").confirm({
        text = string.format(
            T("Voltar do Repouso %s para o %s?\n\nSuas configurações, calendários e notícias salvas não mudam. Depois "
                .. "dá para voltar ao %s pelo mesmo item."),
            self:installedVersion(),
            prev,
            self:installedVersion()
        ),
        ok_text = T("Voltar"),
        cancel_text = T("Cancelar"),
        ok_callback = Safe.later("voltar versão", function()
            local msg = InfoMessage:new{ text = T("Voltando à versão anterior…") }
            UIManager:show(msg)
            UIManager:forceRePaint()
            local ok, version, count = pcall(Updater.restore)
            UIManager:close(msg)
            if not ok or not version then
                local err = ok and count or version
                Dashboard.diag.last_error = "voltar versão: " .. tostring(err)
                UIManager:show(
                    InfoMessage:new{ text = T("Não deu para voltar e nada mudou.") .. "\n\n" .. reason("voltar versão", err) }
                )
                return
            end
            Log.add("info", "voltou para a versão " .. tostring(version))
            local text = string.format(
                T("Repouso voltou para a versão %s (%d arquivos).\nReinicie o KOReader para usá-la."),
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
    return require("repouso_popup").confirm({
        text = text .. "\n\n" .. T("Reinicie quando quiser; nada muda até lá."),
        ok_text = T("Reiniciar agora"),
        cancel_text = T("Depois"),
        ok_callback = function()
            Log.info("atualização: reiniciando (pedido no aviso)")
            UIManager:restartKOReader()
        end,
    })
end

--[[ Ao abrir o plugin (painel, início do KOReader) com internet:
     avisa da versão nova, uma vez por sessão. Já sabendo de uma versão nova,
     mostra o aviso (com as novidades); senão, verifica se faz mais de 1 hora. ]]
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
    elseif Safe.since(self:getSetting("last_update_try")) < 3600 then
        return false
    end
    -- 7.24: economia de bateria: procura só na tomada, como a de cada dia
    if not self:canDoExtraNetwork() then return false end
    self:checkQuietly(true)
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

--- 7.3 / 7.24: os pedidos ao GitHub vão no processo separado (antes a tela podia
--- ficar parada até 30 s). `notify`: mostra o aviso mesmo que a versão já tenha
--- sido avisada. Uma procura por vez.
function Dashboard:checkQuietly(notify)
    local now, busy = os.time(), Dashboard._checking_update
    if busy and Safe.since(busy.at, now) < 120 then
        busy.notify = busy.notify or notify
        return
    end
    local mark = { at = now, notify = notify }
    local installed = self:installedVersion()
    Dashboard._checking_update = mark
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
    end, function(okb, res, later)
        Dashboard._checking_update = nil
        if self._closed or later then return end
        if not okb or type(res) ~= "table" then
            self:setSoft("last_update_try", os.time())
            return
        end
        self:showChecked(res, mark.notify)
    end, 60)
    if h then return end
    Dashboard._checking_update = nil
    -- sem outro processo: aqui mesmo, com o tempo curto
    local function here()
        pcall(require("repouso_http").inBackground, Dashboard.AUTO_TIMEOUT, self.checkUpdate, self, false, nil,
            { notify = notify })
    end
    if notify then here() else Dashboard.whenIdle(here) end
end

--- A resposta chegou segundos depois: não abre por cima de uma janela (espera
--- até ~10 min), nem do livro ou da tela de descanso (avisa ao fechar o livro).
function Dashboard:showChecked(res, notify, tries)
    if self._closed then return end
    tries = tries or 0
    local new = res.remote and Updater.compare(res.remote, self:installedVersion()) > 0
    if new and (Dashboard._suspended or self:isReading()) then
        self:setSettings({ update_available = res.remote, last_update_try = os.time(), last_update_check = os.time() })
        Dashboard._update_deferred = true
        return
    end
    if new and tries < 20 and self:popupOpen() then
        UIManager:scheduleIn(30, function() self:showChecked(res, notify, tries + 1) end)
        return
    end
    Safe.call("verificar atualização", self.checkUpdate, self, false, nil, { result = res, notify = notify })
end

--- Verificação automática: 1x por dia, só com Wi-Fi já conectado.
function Dashboard:maybeCheckUpdate()
    if Dashboard._suspended then return end -- bloqueado, nada de rede: vai ao acordar
    if not self:getSetting("update_check") or not isConnected() then return end
    if self:getSetting("travel_mode") then return end
    -- 5.4: economia de bateria ligada: procura só na tomada
    if not self:canDoExtraNetwork() then return end
    local now = os.time()
    if Safe.since(self:getSetting("last_update_check"), now) < 20 * 3600 then return end
    if Safe.since(self:getSetting("last_update_try"), now) < 2 * 3600 then return end
    self:checkQuietly(false)
end
end
