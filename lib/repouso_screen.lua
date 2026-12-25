--[[--
Painel interativo (aparelho acordado, ex.: num suporte carregando).

* relógio atualizado a cada virada de minuto (refresh "ui", sem piscar)
* refresh completo (com flash) a cada N minutos para limpar fantasmas do e-ink
* opcionalmente impede a suspensão automática (sempre / só carregando)
* toque num livro: abre o livro · agenda ou clima: abre a janela
* toque em outro lugar: fecha · toque longo: atualiza calendários, clima e sugestões
* a cada 30 min tenta atualizar clima/calendários (só com Wi-Fi já conectado)
* economia de bateria (sempre, ou fora da tomada com pouca bateria): relógio
  de 5 em 5 minutos, refresh completo no máximo a cada hora, nada de rede
  em segundo plano e "manter sempre acordado" só na tomada
]]

local Device = require("device")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local Screen = Device.screen

local DashboardScreen = InputContainer:extend{
    name = "repouso_screen",
    covers_fullscreen = true,
    -- NÃO modal: o KOReader coloca janelas comuns (teclado + caixa de texto,
    -- "ligar o Wi-Fi?", menus) por baixo das modais; com a tela modal elas
    -- ficavam escondidas atrás dela e o aparelho parecia travado
    modal = false,
    plugin = nil, -- instância do plugin (main.lua)
    mode = "standby", -- "screensaver" na pré-visualização
    static = false,   -- true: não atualiza o relógio (pré-visualização)
    page = "today",   -- página do painel: today | week | tasks | reading
}

function DashboardScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = {
            TapClose = { GestureRange:new{ ges = "tap", range = self.dimen } },
            HoldRefresh = { GestureRange:new{ ges = "hold", range = self.dimen } },
            SwipePage = { GestureRange:new{ ges = "swipe", range = self.dimen } },
        }
    end
    if Device:hasKeys() then
        self.key_events = { Close = { { Device.input.group.Back } } }
    end
    self.ticks = 0
    self._paused_autosuspend = false
    self._tick = function() self:onTick() end
    self:render()
end

function DashboardScreen:render()
    -- guarda a assinatura e onde estavam as faixas marcadas na montagem anterior
    local old = self[1]
    self._prev_sig = old and old.repouso_sig or nil
    local prev = {}
    for id, m in pairs(old and old.repouso_marks or {}) do
        if m.rect then prev[id] = { rect = m.rect, text = m.mark_text } end
    end
    self._prev_marks = prev
    -- blocos que não mudaram (os livros) são reaproveitados de um minuto para o outro
    local DashboardView = require("repouso_view")
    local cache
    if not self.static then
        self._sections = self._sections or {}
        cache = self._sections
        DashboardView.beginCache(cache)
    end
    if self[1] then
        self[1]:free()
        self[1] = nil
    end
    local ok, view = pcall(self.plugin.buildView, self.plugin, self.mode, { section_cache = cache, page = self.page })
    if cache then pcall(DashboardView.sweepCache, cache, not ok) end
    if not ok and self.static then error(view) end
    if not ok then
        logger.warn("Repouso: erro ao montar a tela:", view)
        local TextWidget = require("ui/widget/textwidget")
        local CenterContainer = require("ui/widget/container/centercontainer")
        view = CenterContainer:new{
            dimen = self.dimen:copy(),
            TextWidget:new{ text = os.date("%H:%M"), face = require("ui/font"):getFace("cfont", 60) },
        }
    end
    self[1] = view
end

--- Economia de bateria ligada agora? (guarda em self.saver)
function DashboardScreen:saverOn()
    local ok, on = pcall(function() return self.plugin.batterySaverOn and self.plugin:batterySaverOn() end)
    self.saver = (ok and on) and true or false
    return self.saver
end

DashboardScreen.SAVER_STEP = 5 -- minutos entre redesenhos com a economia ligada

--- Próxima virada de minuto (ou de 5 minutos, com a economia ligada).
function DashboardScreen:scheduleTick()
    UIManager:unschedule(self._tick)
    local t = os.date("*t")
    -- 7.1: o intervalo escolhido (1, 5 ou 15 min); com a economia, no mínimo 5
    local ok, user = pcall(function() return tonumber(self.plugin:getSetting("panel_clock_step")) end)
    user = ok and user and user >= 1 and math.floor(user) or 1
    local step = self:saverOn() and math.max(DashboardScreen.SAVER_STEP, user) or user
    self._step = step
    self.next_wait = (step - t.min % step) * 60 - t.sec + 0.2
    UIManager:scheduleIn(self.next_wait, self._tick)
end

--- Contadores do painel (diagnóstico e testes): montagens e atualizações do e-ink.
function DashboardScreen:count(kind)
    self.counts = self.counts or { renders = 0, full = 0, ui = 0, partial = 0, skipped = 0, net = 0 }
    self.counts[kind] = (self.counts[kind] or 0) + 1
    local ok, main = pcall(function() return self.plugin and self.plugin.diag end)
    if ok and type(main) == "table" then main.panel_counts = self.counts end
end

-- passou por um múltiplo de n minutos entre a e b?
local function crossed(a, b, n)
    return n > 0 and math.floor(b / n) > math.floor(a / n)
end

function DashboardScreen:updateKeepAwake()
    local mode = self.plugin:getSetting("keep_awake")
    local want = false
    if mode == "always" then
        want = true
    elseif mode == "charging" then
        local ok, charging = pcall(function() return Device:getPowerDevice():isCharging() end)
        want = ok and charging or false
    end
    -- economia de bateria: "sempre acordado" vale só na tomada
    if want and mode == "always" and self.saver then
        local ok, charging = pcall(function() return Device:getPowerDevice():isCharging() end)
        want = ok and charging or false
    end
    if want ~= self._paused_autosuspend then
        local PluginShare = require("pluginshare")
        PluginShare.pause_auto_suspend = want
        self._paused_autosuspend = want
    end
    -- 6.0.3: no Kindle, pause_auto_suspend não basta: o próprio sistema
    -- (powerd) bloqueia sozinho se o KOReader parar de adiar o prazo dele, e
    -- o KOReader só adia enquanto houve um toque há menos tempo que o
    -- "suspender após" (15 min). O aviso de toque que o próprio KOReader
    -- usa (event_hook "InputEvent") reinicia essa conta, a cada minuto
    -- (a cada 5 com a economia de bateria), só com o painel na frente
    -- 7.0.2: só com o painel na frente mesmo (uma janela esquecida por cima
    -- não segura o Kindle acordado)
    if want and not self.static and not self:isCovered() then
        local ok = pcall(function() UIManager.event_hook:execute("InputEvent") end)
        if ok then self.keepalive_pings = (self.keepalive_pings or 0) + 1 end
    end
end

function DashboardScreen:onShow()
    if self.static then
        UIManager:setDirty(self, "full")
        return true
    end
    DashboardScreen.active = self
    self:scheduleTick()
    self:updateKeepAwake()
    if self.mode == "standby" and self.plugin and self.plugin.panelBattery then
        pcall(self.plugin.panelBattery, self.plugin, "open")
    end
    -- 7.24: aberto por cima de um livro, com dados velhos: atualiza em silêncio,
    -- com a tela já desenhada
    if self.mode == "standby" and self.plugin and self.plugin.refreshOnOpen then
        self._net_fn = function()
            self._net_fn = nil
            self.plugin.whenIdle(function() self.plugin:refreshOnOpen(function(fresh) self:onNewData(fresh) end) end)
        end
        UIManager:scheduleIn(4, self._net_fn)
    end
    UIManager:setDirty(self, "full")
    return true
end

--- Há uma janela (clima, agenda, menu) por cima do painel?
function DashboardScreen:isCovered()
    local ok, top = pcall(function() return UIManager:getTopmostVisibleWidget() end)
    return ok and top ~= nil and top ~= self
end

function DashboardScreen:onTick()
    self.ticks = self.ticks + 1
    local prev = self.minutes or 0
    self.minutes = prev + (self._step or 1)
    local saver = self.saver
    -- 7.0.2 (bateria): coberto por uma janela (do Repouso, do SimpleUI, do
    -- KOReader), o painel não remonta a tela a cada minuto à toa: marca e
    -- remonta quando a janela do Repouso fechar (ou no minuto seguinte)
    local covered = self:isCovered()
    if covered then
        self._render_stale = true
        self:count("covered")
    else
        self._render_stale = nil
        self:render()
        self:count("renders")
    end
    -- 7.29: parado, 15 min (60 na economia) contam como uma página para o KOReader, que
    -- limpa a tela na vez dele (a taxa de "Tela de tinta")
    local mode = crossed(prev, self.minutes, saver and 60 or 15) and "partial" or "ui"
    -- o tema automático trocou (pôr do sol, horário): redesenho completo
    local dark = self.plugin:isDarkRender()
    if self._dark ~= nil and dark ~= self._dark then mode = "full" end
    self._dark = dark
    local rect = not covered and self:clockOnlyRect(mode)
    if covered then
        -- atualizar o e-ink agora só piscaria a janela aberta e gastaria bateria
        self.skipped_refreshes = (self.skipped_refreshes or 0) + 1
        self._stale_outside = true
        self:count("skipped")
    elseif self._stale_outside and mode == "ui" then
        -- depois de uma janela: atualiza a tela toda uma vez, sem piscar
        self._stale_outside = nil
        UIManager:setDirty(self, "ui")
        self:count("ui")
    elseif rect then
        -- só os dígitos mudaram: atualiza só a faixa do relógio (menos e-ink, menos bateria)
        UIManager:setDirty(self, function() return "ui", rect end)
        self:count("partial")
    else
        self._stale_outside = nil
        UIManager:setDirty(self, mode)
        self:count(mode == "partial" and "turns" or mode)
    end
    self:scheduleTick() -- antes de updateKeepAwake: confere a economia agora
    self:updateKeepAwake()
    -- a cada 10 min, confere a memória (aparelhos antigos com pouca RAM)
    if crossed(prev, self.minutes, 10) and self.plugin.relieveMemory then pcall(self.plugin.relieveMemory) end
    -- a cada 30 min, atualiza clima/calendários se o Wi-Fi estiver conectado
    -- (com a economia ligada, não: a rede fica para o toque longo ou o bloqueio)
    if crossed(prev, self.minutes, 30) and not saver then
        self:count("net")
        self.plugin.whenIdle(function() self.plugin:autoRefresh(function(fresh) self:onNewData(fresh) end) end)
    end
end

--- A atualização em segundo plano acabou. Sem nada novo, a tela fica como está.
function DashboardScreen:onNewData(fresh)
    if fresh == false then return end
    if self.plugin.standby_screen ~= self then return end -- já fechada
    -- 7.7.1: coberta (o caderno aberto, por exemplo): redesenha ao voltar
    if self:isCovered() then self._render_stale = true return end
    self:render()
    UIManager:setDirty(self, "ui")
end

--- Faixa a atualizar quando só o relógio (e talvez o lembrete ou o resumo
--- de hoje) mudou: junta as faixas que mudaram. Senão nil (tela toda).
function DashboardScreen:clockOnlyRect(mode)
    if mode ~= "ui" or not self.plugin:getSetting("partial_clock") then return nil end
    local view, prev = self[1], self._prev_marks
    if not (view and prev and prev.clock and view.repouso_sig and view.repouso_sig == self._prev_sig) then
        return nil
    end
    local top, bottom
    for id, m in pairs(view.repouso_marks or {}) do
        local p = prev[id]
        if not p then return nil end -- faixa nova: tela toda
        if id == "clock" or p.text ~= m.mark_text then
            top = math.min(top or p.rect.y, p.rect.y)
            bottom = math.max(bottom or 0, p.rect.y + p.rect.h)
        end
    end
    if not top then return nil end
    -- a largura toda da tela: "9:59" e "10:00" têm larguras diferentes
    return Geom:new{ x = 0, y = top, w = self.dimen.w, h = bottom - top }
end

-- Área tocável (livro / agenda / clima) sob o ponto, se houver.
function DashboardScreen:hitAt(pos)
    local view = self[1]
    return self.plugin.hitAt(view and view.repouso_hits, pos)
end

--- Páginas do painel ligadas? (desligadas: só a página de hoje, como antes)
function DashboardScreen:pagesOn()
    return not self.static and self.mode == "standby" and self.plugin:getSetting("panel_pages") ~= false
end

-- quanto da tela as capas, fotos e desenhos (não os ícones) ocupam, de 0 a 1
local function imageShare(w)
    local area = 0
    local function add(x)
        if type(x) ~= "table" then return end
        if x.image then
            local ok, z = pcall(x.getSize, x)
            if ok and z then area = area + z.w * z.h end
        end
        for _, y in ipairs(x) do add(y) end
    end
    add(w)
    return area / (Device.screen:getWidth() * Device.screen:getHeight())
end

--- 7.29: a limpeza ao trocar de aba é a de "Tela de tinta" do KOReader: ele conta as
--- "partial" e pisca na vez dele (nunca, toda página, a cada N; a taxa do modo noturno; "por
--- capítulo" não conta aqui). Pisca já se o tema mudou ou, com o ajuste dele das páginas com
--- imagens ligado, ao entrar ou sair de uma (a mesma medida de readerview.lua).
function DashboardScreen:turnMode(before, after, dark)
    if self._dark ~= nil and dark ~= self._dark then return "full" end
    local big = after >= 0.075 or math.abs(after - before) >= 0.075
    return big and G_reader_settings:nilOrTrue("refresh_on_pages_with_images") and "full" or "partial"
end

--- Vai para outra página ("week", "tasks"...) ou anda +1/-1.
function DashboardScreen:goPage(target)
    local pages = require("repouso_view").pagesIn(self.plugin:getSetting("page_order"))
    local idx = 1
    for i, p in ipairs(pages) do if p == self.page then idx = i end end
    if type(target) == "number" then
        idx = (idx - 1 + target) % #pages + 1
    else
        for i, p in ipairs(pages) do if p == target then idx = i end end
    end
    if pages[idx] == self.page then return end
    local before = imageShare(self[1])
    self.page = pages[idx]
    -- marcas no registro: "montando" vai na hora (se a página derrubar o KOReader, o relatório
    -- mostra qual); 7.28: "montada" e "pintada" esperam a próxima gravação
    local okl, Log = pcall(require, "repouso_log")
    Log = okl and Log or nil
    if Log then pcall(Log.info, "página " .. self.page .. ": montando") end
    self:render()
    if Log then pcall(Log.later, "página " .. self.page .. ": montada") end
    self._paint_note = self.page
    local dark = self.plugin:isDarkRender()
    UIManager:setDirty(self, self:turnMode(before, imageShare(self[1]), dark))
    self._dark = dark
end

function DashboardScreen:paintTo(bb, x, y)
    -- um erro ao desenhar (fora de qualquer pcall do KOReader) fecharia o
    -- KOReader: em vez disso aparece a mensagem e o erro vai para o registro
    local ok, err = pcall(InputContainer.paintTo, self, bb, x, y)
    if not ok then
        self:paintError(bb, x or 0, y or 0, err)
        return
    end
    if not self._painted_once then
        self._painted_once = true
        pcall(function() require("repouso_log").info("painel: pintado") end)
    end
    if self._paint_note then
        local page = self._paint_note
        self._paint_note = nil
        pcall(function() require("repouso_log").later("página " .. page .. ": pintada") end)
    end
end

--- Tela de erro no lugar do painel (só texto; toque fecha).
function DashboardScreen:paintError(bb, x, y, err)
    local msg = "painel: erro ao desenhar: " .. tostring(err)
    if self._paint_error ~= msg then
        self._paint_error = msg
        pcall(function() require("repouso_log").err(msg) end)
        pcall(function() logger.warn("Repouso:", msg) end)
        pcall(function()
            local main = package.loaded["repouso_main"]
            if type(main) == "table" and main.diag then main.diag.last_error = msg end
        end)
    end
    pcall(function()
        local Blitbuffer = require("ffi/blitbuffer")
        bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
        local TextBoxWidget = require("ui/widget/textboxwidget")
        local Font = require("ui/font")
        local tb = TextBoxWidget:new{
            text = "Repouso: o painel não pôde ser desenhado. Toque para fechar.\n\n" .. tostring(err),
            face = Font:getFace("cfont", 18), width = math.floor(self.dimen.w * 0.86), alignment = "center",
        }
        local sz = tb:getSize()
        tb:paintTo(bb, x + math.floor((self.dimen.w - sz.w) / 2), y + math.floor((self.dimen.h - sz.h) / 2))
        tb:free()
    end)
end

--- 7.3.5: com uma janela do Repouso aberta por cima, o painel não recebe
--- gesto nenhum (o deslize para mudar a página da janela mudava a do painel).
function DashboardScreen:onGesture(ev)
    local P = package.loaded["repouso_popup"]
    if type(P) == "table" and P.anyOpen and P.anyOpen() then return true end
    return InputContainer.onGesture(self, ev)
end

function DashboardScreen:onSwipePage(_, ges)
    if not self:pagesOn() or not ges then return false end
    if ges.direction == "west" then self:goPage(1); return true end
    if ges.direction == "east" then self:goPage(-1); return true end
    return false -- para cima/baixo: o KOReader segue com os gestos dele
end

--- 6.6.1: segundos desde que uma janela do Repouso fechou por cima do painel
--- (nil: nenhuma) e como ela fechou.
function DashboardScreen:sincePopup()
    local Popup = package.loaded["repouso_popup"]
    if type(Popup) ~= "table" or not Popup.sinceClosed then return nil end
    return Popup.sinceClosed()
end

--- 7.2: os botões da página Notas são botões: funcionam mesmo com os
--- toques nas áreas desligados (antes, "Abrir", "+ Anotar", "Cofre" e
--- "Sincronizar" não respondiam com "Toques na tela" desligado).
local ALWAYS = { "note", "note_pick", "note_page", "note_edit", "note_add", "note_pin", "note_new", "note_daily", "note_task",
    "vault_browse", "vault_sync", "vault_remote", "note_hold", "setup", "notes_sort", "week_day", "notes_space",
    "handnote", "note_draw", "note_hand", "new_task", "news_digest", "news_refresh", "news" }
function DashboardScreen.alwaysTap(hit)
    if type(hit) ~= "table" then return false end
    for _, k in ipairs(ALWAYS) do if hit[k] then return true end end
    return false
end

function DashboardScreen:onTapClose(_, ges)
    local hit = not self.static and self:hitAt(ges and ges.pos) or nil
    -- as abas, o Fechar e a área de leitura das notas funcionam mesmo com os
    -- toques nas áreas desligados
    local action = hit and (self.plugin:getSetting("tap_actions") or hit.page or hit.close_panel or hit.panel_settings
        or hit.panel_more or DashboardScreen.alwaysTap(hit))
        and hit or nil
    -- 6.6.1: o toque repetido de quem fechou uma janela não fecha o painel
    -- nem abre outra janela (ver Popup.GUARD_CLOSE)
    local since = self:sincePopup()
    if since and not self.static then
        local Popup = package.loaded["repouso_popup"]
        if since < (action and Popup.GUARD_ACTION or Popup.GUARD_CLOSE) then
            self.plugin.diag.last_tap =
                string.format("painel: toque ignorado (%.1f s depois de fechar uma janela)", since)
            return true
        end
    end
    self.plugin.diag.last_tap = action and "painel: área tocada" or "painel: fora das áreas"
    if action and action.page then
        self:goPage(action.page)
        return true
    end
    -- 7.24: em Hoje, a agenda e a linha das tarefas vão para a aba delas (sem abas, a janela)
    if action and self.page == "today" and self:pagesOn() and (action.week or action.tasks) then
        self:goPage(action.week and "week" or "tasks")
        return true
    end
    -- 6.6.6: os ajustes do Repouso por cima do painel (sem ir ao menu)
    if action and action.panel_settings then
        self.plugin:showPanelSettings(self)
        return true
    end
    if action and action.panel_more then -- 7.6.4
        self.plugin:showPanelMore(self)
        return true
    end
    if action and action.close_panel then
        self._close_reason = "botão Fechar"
        UIManager:close(self)
        return true
    end
    -- 6.6.2: com as abas (e o Fechar nelas), um toque fora das áreas não
    -- fecha o painel, a menos que você ligue isso no menu
    if not action and self:pagesOn() and self.plugin:getSetting("panel_tap_close") ~= true then
        self.plugin.diag.last_tap = "painel: fora das áreas (não fecha; use Fechar)"
        return true
    end
    if action and action.open then
        -- abre o livro já: sem redesenhar a biblioteca inteira com flash
        -- antes (o leitor desenha a tela dele em seguida)
        local plugin = self.plugin
        plugin.markBusy(20)
        self:handOff("abrindo um livro")
        plugin:runAction(action)
        return true
    elseif action then
        self.plugin:runAction(action) -- popup por cima do painel
        return true
    end
    self._close_reason = "toque fora das áreas"
    if since and since < 10 then
        local _, how = self:sincePopup()
        self._close_reason =
            string.format("toque fora das áreas, %.1f s depois de fechar uma janela (%s)", since, tostring(how))
    end
    UIManager:close(self)
    return true
end

function DashboardScreen:onClose()
    self._close_reason = self._close_reason or "botão voltar"
    UIManager:close(self)
    return true
end

--[[ 6.6: o painel sai da frente para outra tela (o leitor, um livro, o
     Page Scrubber, o X-Ray). Avisa o SimpleUI que o fechamento é de
     propósito (a mesma marca que ele usa nas telas dele): sem ela, a tela
     inicial do SimpleUI voltava por cima do que o painel acabou de abrir.
     Sem o SimpleUI a marca não faz nada. ]]
function DashboardScreen:handOff(reason)
    self._close_reason = reason or "abrindo outra tela"
    self._skip_full_refresh = true
    self._navbar_closing_intentionally = true
    UIManager:close(self)
end

function DashboardScreen:onHoldRefresh(_, ges)
    -- toque longo num livro: detalhes (abrir, não sugerir hoje / nunca)
    local action = (not self.static) and self:hitAt(ges and ges.pos) or nil
    -- toque longo no relógio ou na data: claro ↔ escuro
    if action and action.month and self.plugin.toggleTheme then
        local dark = self.plugin:toggleTheme()
        self:render()
        UIManager:setDirty(self, "full")
        local okI, I18n = pcall(require, "repouso_i18n")
        local T = okI and type(I18n) == "table" and I18n.T or function(x) return x end
        UIManager:show(require("ui/widget/infomessage"):new{
            -- 7.3: o caminho vem da tabela de caminhos (repouso_menu.lua)
            text = string.format(
                dark and T("Tema escuro (o automático volta em %s).") or T("Tema claro (o automático volta em %s)."),
                self.plugin and self.plugin.menuPath and self.plugin.menuPath("theme") or "Repouso › Avançado › Tela e letra › Tema"
            ),
            timeout = 9,
        })
        return true
    end
    -- 7.3 (Q7): toque longo no texto da área de leitura das notas: editar
    if action and action.note_hold then
        self.plugin:runAction({ note_edit = action.note_hold })
        return true
    end
    if action and action.open then
        require("repouso_panels").showBook(self.plugin, action.open, action.current, function()
            if self.plugin.standby_screen == self then
                self:render()
                UIManager:setDirty(self, "ui")
            end
        end)
        return true
    end
    self.plugin:refreshAll(true, function()
        if self.plugin.standby_screen ~= self then return end -- fechado enquanto baixava
        self:render()
        UIManager:setDirty(self, "full")
    end)
    return true
end

--- 7.0.2: a janela do Repouso que cobria o painel fechou: remonta já o que
--- ficou parado (o relógio) e atualiza o e-ink sem piscar.
function DashboardScreen:catchUp()
    if not self._render_stale or self.static or self:isCovered() then return end
    if self.plugin and self.plugin.standby_screen ~= self then return end
    self._render_stale = nil
    self:render()
    self:count("renders")
    self._stale_outside = nil
    UIManager:setDirty(self, "ui")
end

function DashboardScreen:onSuspend()
    UIManager:unschedule(self._tick)
end

function DashboardScreen:onResume()
    if self.static then return end
    -- o relógio ficou parado durante a suspensão: redesenha já
    self:render()
    UIManager:setDirty(self, "full")
    self:scheduleTick()
end

function DashboardScreen:onCloseWidget()
    UIManager:unschedule(self._tick)
    if self._net_fn then UIManager:unschedule(self._net_fn); self._net_fn = nil end
    if DashboardScreen.active == self then DashboardScreen.active = nil end
    -- 6.6: por que o painel fechou (Diagnóstico › registro), para achar quem o tirou da frente
    pcall(
        function()
            require("repouso_log").info(
                "painel: fechado (" .. tostring(self._close_reason or "por outra tela") .. ")"
            )
        end
    )
    if self.mode == "standby" and not self.static and self.plugin and self.plugin.panelBattery then
        pcall(self.plugin.panelBattery, self.plugin, "close")
    end
    if self._paused_autosuspend then
        require("pluginshare").pause_auto_suspend = false
        self._paused_autosuspend = false
    end
    if self.plugin and self.plugin.standby_screen == self then self.plugin.standby_screen = nil end
    if not self._skip_full_refresh then UIManager:setDirty(nil, "full") end
    -- libera a última montagem (capas e textos) já ao fechar
    if self[1] and self[1].free then pcall(self[1].free, self[1]) end
    if self._sections then pcall(require("repouso_view").sweepCache, self._sections, true) end
    local HNotes = self.mode == "standby" and not self.static and package.loaded["repouso_handnote_notes"]
    if HNotes then pcall(HNotes.release) end -- a imagem da nota à mão da página Notas
    local HT = self.mode == "standby" and not self.static and package.loaded["repouso_handtext"]
    if HT then HT.release() end -- 7.23: e os desenhos dentro das notas
    -- 7.12.1: os cartões do Bookshelf (se algum foi desenhado) mostram o que mudou
    local C = self.mode == "standby" and not self.static and package.loaded["repouso_cards"]
    if C then UIManager:nextTick(function() pcall(C.poke, self.plugin) end) end
end

-- 7.0.2: fechou uma janela do Repouso: o painel aberto põe o relógio em dia
-- (no próximo giro, quando a janela já saiu da pilha)
do
    local okp, Popup = pcall(require, "repouso_popup")
    if okp and type(Popup) == "table" then
        Popup.after_close = function()
            local s = DashboardScreen.active
            if s and s._render_stale then
                UIManager:nextTick(function() pcall(s.catchUp, s) end)
            end
        end
    end
end

-- erros nos toques e no relógio não fecham o KOReader
local Safe = require("repouso_safe")
Safe.methods(DashboardScreen, { "onTapClose", "onHoldRefresh", "onSwipePage" }, "painel: ")
local tick = DashboardScreen.onTick
DashboardScreen.onTick = function(self)
    local ok, err = pcall(tick, self)
    if not ok then
        require("logger").warn("Repouso: relógio:", err)
        pcall(self.scheduleTick, self) -- o relógio continua
    end
end

return DashboardScreen
