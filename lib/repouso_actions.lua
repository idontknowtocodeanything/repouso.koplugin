--[[--
Ações: toques nas áreas da tela, janelas (clima, agenda), atualizar pedido pelo usuário e o resumo da manhã.
Carregado por main.lua: require("repouso_actions")(Dashboard, shared).
]]
return function(Dashboard, shared)
local CalendarStore = shared.CalendarStore
local Extras = shared.Extras
local InfoMessage = shared.InfoMessage
local Mindwtr = shared.Mindwtr
local Safe = shared.Safe
local T = shared.T
local UIManager = shared.UIManager
local Weather = shared.Weather
local isConnected = shared.isConnected
local logger = shared.logger
local wifiOn = shared.wifiOn

function Dashboard:downloadInteractive(do_cal, do_weather, done)
    local was_on = wifiOn()
    local run = function()
        self:download(false, do_cal, do_weather, function()
            self:saverWifiOff(was_on)
            if done then done() end
        end)
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run))
    else
        Safe.call("sem Wi-Fi", run)
    end
end

-- Popups
function Dashboard:showWeatherPopup() return require("repouso_panels").showWeather(self) end

--- 7.26: `first`: a janela abre na página dele ("mais N ›" do painel).
function Dashboard:showAgendaPopup(first)
    return require("repouso_panels").showAgenda(self, nil, first and { first = first })
end

--- 6.6.1: redesenha o painel aberto (ex.: depois de anotar).
function Dashboard:refreshPanel()
    local scr = self.standby_screen
    -- 7.9.2: nunca com o Kindle bloqueado (leria o disco e pintaria por baixo)
    if Dashboard._suspended or require("repouso_safe").locking then return end
    if scr and scr.render then
        pcall(scr.render, scr)
        UIManager:setDirty(scr, "ui")
        return -- ao fechar, o painel avisa os cartões
    end
    -- 7.24: sem o painel (o caderno aberto por um cartão do Bookshelf): os cartões
    local Cards = package.loaded["repouso_cards"]
    if type(Cards) == "table" and Cards.settle then
        Cards.touched = self
        UIManager:nextTick(function() pcall(Cards.settle) end)
    end
end

--- 7.24: uma página do painel: abre o painel nela ou, com ele aberto, vai até ela.
function Dashboard:openPage(page, origin)
    local scr = self.standby_screen
    if scr and scr.goPage then return scr:goPage(page) end
    return self:showStandby(origin or "gesto", page)
end

--- 7.24: as tarefas, da fonte escolhida: a janela do Mindwtr ou a página do TaskNotes.
--- 7.26: `first`: a janela abre na página dela.
function Dashboard:openTasks(first)
    local src = self:tasksSource()
    if src == "mindwtr" then return require("repouso_panels").showTasks(self, nil, first) end
    if src and first then return require("repouso_panels").showTaskNotes(self, nil, first) end
    if src then return self:openPage("tasks") end
    return self:noTasksSource()
end

--- 7.24: uma tarefa nova, na mesma fonte.
function Dashboard:newTask()
    local src = self:tasksSource()
    if src == "mindwtr" then return require("repouso_panels").newTask(self) end
    if src then return require("repouso_panels").newTaskNote(self) end
    return self:noTasksSource()
end

--- 7.26: nenhuma fonte ainda: a janela com os botões que ligam uma.
function Dashboard:noTasksSource() return require("repouso_panels").showTasks(self) end

--- 7.0.3: de onde vêm as tarefas: "mindwtr", "tasknotes" ou nil (nenhum).
--- 7.24: a ÚNICA resposta, para todas as telas (página Tarefas, Hoje, agenda,
--- resumo da manhã, bloqueio, relógio de mesa e cartões): quem mostra tarefas
--- usa taskSel ou datedTasks, logo abaixo, e nunca lê uma das fontes direto.
function Dashboard:tasksSource()
    local want = self:getSetting("tasks_source")
    local key = table.concat({ tostring(want), tostring(self:getSetting("obsidian_vault")),
        tostring(self:mindwtrConfigured()) }, "|")
    -- 7.28: uma resposta por montagem (ver TaskNotes.once, no fim deste arquivo)
    local TN = package.loaded["repouso_tasknotes"]
    local asked = type(TN) == "table" and TN.asked or nil
    if asked and asked.key == key then return asked.src end
    local memo = Dashboard._tasks_source
    -- no bloqueio, a última resposta, sem olhar o cofre
    if Safe.locking and memo and memo.key == key then return memo.src end
    local function tasknotes()
        local vault = self:getSetting("obsidian_vault")
        if type(vault) ~= "string" or vault == "" then return false end
        local ok, cfg = pcall(function() return require("repouso_tasknotes").config(vault) end)
        if not ok then return false end
        local lfs = require("libs/libkoreader-lfs")
        local root = cfg.tasksFolder ~= "" and (vault .. "/" .. cfg.tasksFolder) or vault
        return cfg.found or lfs.attributes(root, "mode") == "directory"
    end
    -- 7.0.4: escolhido o TaskNotes, vale mesmo antes de a pasta das tarefas
    -- chegar (a página diz para sincronizar); no automático, o TaskNotes
    -- encontrado no cofre vem antes do Mindwtr
    local vault = self:getSetting("obsidian_vault")
    if want == "tasknotes" then return (type(vault) == "string" and vault ~= "") and "tasknotes" or nil end
    if want == "mindwtr" then return self:mindwtrConfigured() and "mindwtr" or nil end
    if type(vault) == "string" and vault ~= "" then Safe.lockMiss("origem das tarefas") end
    local src = tasknotes() and "tasknotes" or self:mindwtrConfigured() and "mindwtr" or nil
    Dashboard._tasks_source = { key = key, src = src }
    if asked then asked.key, asked.src = key, src end
    return src
end

--- 7.24: as tarefas em grupos (focus, today, next, inbox; `more`: também
--- later, waiting, upcoming), da fonte escolhida e do que já está guardado.
--- Devolve sel (ou nil: sem dados), a fonte e quando foram baixadas.
function Dashboard:taskSel(now, more)
    local src = self:tasksSource()
    if src == "tasknotes" then
        local ok, sel = pcall(require("repouso_tasknotes").pageSel, self:getSetting("obsidian_vault"), now)
        if not ok then logger.warn("Repouso: tarefas do TaskNotes:", sel) end
        return ok and sel or nil, src
    elseif src == "mindwtr" then
        local ok, tasks, fetched = pcall(Mindwtr.load, self:icsDir())
        if not (ok and tasks) then return nil, src end
        local oks, sel = pcall(Mindwtr.select, tasks, now)
        if not oks then logger.warn("Repouso: tarefas:", sel); return nil, src end
        if more then pcall(Mindwtr.selectMore, tasks, sel, now) end
        return sel, src, fetched
    end
end

--- 7.24: os grupos de uma lista curta, na ordem: em foco, para hoje, as
--- próximas (no TaskNotes, as com data depois de hoje) e a caixa de entrada.
function Dashboard.taskGroups(sel)
    return { sel.focus or {}, sel.today or {}, (sel.source == "tasknotes" and sel.later or sel.next) or {},
        sel.inbox or {} }
end

--- 7.24: as tarefas com data: `tasks` ({ title, due }) para achar as repetidas
--- na agenda, e `between(from, to, now)`, elas como eventos.
function Dashboard:datedTasks(now)
    local src = self:tasksSource()
    if src == "tasknotes" then
        local list = require("repouso_tasknotes").dated(self:getSetting("obsidian_vault"), now)
        return list, function(from, to)
            local evs = Mindwtr.dueEvents(list, from, to, now)
            for _, e in ipairs(evs) do e.task = list[e.task.order].item end
            return evs
        end
    elseif src == "mindwtr" then
        local list = Mindwtr.load(self:icsDir())
        return list, list and function(from, to) return Mindwtr.dueEvents(list, from, to, now) end
    end
end

--- 7.24: com as tarefas no cofre, a lista que o bloqueio usa também em dia.
local function vaultTasks(self)
    if self:tasksSource() == "tasknotes" then pcall(self.taskSel, self, os.time()) end
end

--- 6.6.1: uma nota do cofre mudou no Kindle: o painel mostra já e, com o
--- Wi-Fi ligado, ela sobe para o servidor em segundo plano (sem Wi-Fi, sobe
--- na próxima sincronização).
function Dashboard:vaultChanged()
    vaultTasks(self)
    self:refreshPanel()
    if not self:vaultCloudRef() or not isConnected() then return end
    if Dashboard.vaultBusy() then Dashboard._vault_again = true; return end
    Dashboard._vault_force = true
    -- 7.3: no próximo giro (a janela que pediu já fechou e a tela já respondeu)
    UIManager:nextTick(function()
        Safe.background("cofre do Obsidian", self.download, self, true, "vault", false, function()
            pcall(function() require("repouso_vaultnav").invalidate() end)
            vaultTasks(self)
            self:refreshPanel()
        end)
    end)
end

--- 6.6.1: "Sincronizar" da página Notas (liga o Wi-Fi se precisar).
function Dashboard:syncVaultNow()
    if not self:vaultCloudRef() then return end
    local was_on = wifiOn()
    local run = function()
        self:download(false, "vault", false, function()
            self:saverWifiOff(was_on)
            pcall(function() require("repouso_vaultnav").invalidate() end) -- 7.2: o navegador relê a cópia
            vaultTasks(self)
            self:refreshPanel()
        end)
    end
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then
        NetworkMgr:runWhenOnline(Safe.wrap("cofre com Wi-Fi", run))
    else
        Safe.call("cofre", run)
    end
end

--- Executa a ação de uma área tocada (livro, agenda, clima).
--[==[ 7.3 (Q5): os botões dos estados vazios abrem o diálogo certo, com o
     painel aberto por baixo (ao fechar, o painel é redesenhado). ]==]
function Dashboard:runSetup(what)
    if what == "calendar" then self:addUrlDialog()
    elseif what == "city" then self:cityDialog()
    elseif what == "mindwtr" then self:chooseMindwtrServer()
    elseif what == "vault" then self:chooseVaultDir()
    elseif what == "news_groups" then require("repouso_panels").showNewsGroups(self)
    elseif what == "news_feed" then require("repouso_panels").addFeedDialog(self)
    elseif what == "tasknotes" then
        self:setSetting("tasks_source", "tasknotes")
        local vault = self:getSetting("obsidian_vault")
        if type(vault) ~= "string" or vault == "" then self:chooseVaultDir() else self:refreshPanel() end
    end
end

function Dashboard:runAction(action)
    if type(action) ~= "table" then return end
    local ok, err = pcall(function()
        if action.open then self:openBook(action.open)
        elseif action.tasks then self:openTasks(action.first)
        elseif action.new_task then self:newTask()
        elseif action.projects then require("repouso_panels").showProjects(self)
        elseif action.plugins then require("repouso_panels").showPlugins(self)
        -- 6.6.1: página Notas (anotações do Obsidian)
        elseif action.note and require("repouso_handnote_notes").isHand(action.note) then
            -- 7.9: a nota à mão abre no caderno (ou no Ink Away)
            local rel = action.note
            require("repouso_safe").call(
                "nota à mão",
                function() return require("repouso_handnote_notes").open(self, rel) end
            )
        elseif action.note then
            require("repouso_panels").showNote(self, action.note)
        -- 7.0: área de leitura da página Notas: escolher a nota, mudar o trecho
        elseif action.note_pick then
            require("repouso_vaultnotes").setView(action.note_pick)
            self:refreshPanel()
        -- 7.22.1: Fixar embaixo da nota; a nota à vista continua a mesma
        elseif action.note_pin then
            local VN, rel = require("repouso_vaultnotes"), action.note_pin
            local list, on = require("repouso_vaultnav").togglePin(self:getSetting("notes_pinned"), rel)
            self:setSetting("notes_pinned", #list > 0 and list or nil)
            if VN.view.rel ~= rel then VN.setView(rel) end
            self:refreshPanel()
            pcall(
                require("repouso_popup").brief,
                on and T("Fixada no alto da página Notas") or T("Não está mais fixada")
            )
        elseif action.note_page then
            local np = action.note_page
            require("repouso_vaultnotes").setView(np.rel, np.page, np.mtime)
            self:refreshPanel()
        -- 7.0.2: editar a nota da área de leitura (nota grande demais: Anotar
        -- no fim); 7.3: pelo toque longo no texto (o toque vira a página)
        elseif action.note_edit then
            local VN = require("repouso_vaultnotes")
            local sc = VN.scope(self)
            local P = require("repouso_panels")
            if sc and VN.editable(sc.dir, action.note_edit) then P.noteEdit(self, action.note_edit)
            else P.noteAppend(self, action.note_edit) end
        -- 7.2: caixa de tarefa na área de leitura: marca ou desmarca e grava
        elseif action.note_task then
            local VN = require("repouso_vaultnotes")
            local sc = VN.scope(self)
            local t = action.note_task
            local okt, done = nil, nil
            if sc then okt, done = VN.toggleTask(sc.dir, t.rel, t.line) end
            local Popup = require("repouso_popup")
            if okt then
                pcall(Popup.brief, done and T("Tarefa feita ✓") or T("Tarefa reaberta"))
                pcall(function() require("repouso_vaultnav").invalidate() end)
                if self.vaultChanged then self:vaultChanged() else self:refreshPanel() end
            else
                pcall(Popup.brief, T("Não deu para marcar: a nota mudou. Abra de novo."))
                self:refreshPanel()
            end
        elseif action.note_add then require("repouso_panels").noteAppend(self, action.note_add)
        elseif action.note_new then require("repouso_panels").noteNew(self)
        elseif action.note_hand then require("repouso_panels").noteHand(self, action.note_hand) -- 7.26
        elseif action.note_draw then -- 7.26.1: sempre aqui: o Ink Away abriria o caderno único dele, na última página
            Safe.call("nota à mão", function() return require("repouso_handnote_ui").open(self) end)
        elseif action.handnote then self:openHandnote() -- 7.7
        -- 7.2: a nota do dia (a do cofre ou a local), criada se faltar
        elseif action.note_daily then require("repouso_panels").openDaily(self)
        elseif action.vault_sync then self:syncVaultNow()
        -- 7.2: o cofre na cópia do Kindle, sem Wi-Fi (o servidor fica dentro)
        elseif action.vault_browse then
            local Panels = require("repouso_panels")
            if action.vault_browse == "local" then Panels.showLocalNotes(self) else Panels.showVaultLocal(self) end
        -- 7.0.2: o cofre inteiro no servidor, pasta por pasta
        elseif action.vault_remote then require("repouso_panels").showVault(self)
        elseif action.reading then
            -- cada cartão abre a sua janela: Hoje, Média diária (semana), Sequência
            local kind = type(action.reading) == "string" and action.reading or "week"
            local Panels = require("repouso_panels")
            if kind == "today" then Panels.showReadingToday(self)
            elseif kind == "streak" then Panels.showStreak(self)
            else Panels.showReadingWeek(self) end
        elseif action.quote then
            -- 5.3: toque no trecho do dia: o próximo grifo (até a meia-noite)
            self:nextQuote()
            if self.standby_screen and self.standby_screen.render then
                self.standby_screen:render()
                UIManager:setDirty(self.standby_screen, "ui")
            end
        elseif action.update then self:checkUpdate(true)
        elseif action.month then require("repouso_panels").showMonth(self, 0)
        elseif action.refresh then
            local scr = self.standby_screen
            local finished = false
            self:refreshAll(false, function()
                finished = true
                if scr and self.standby_screen == scr and scr.render then
                    scr:render()
                    UIManager:setDirty(scr, "full")
                end
            end)
            -- sem Wi-Fi (recusou ligar, ou não há rede): diz que os dados continuam os mesmos
            UIManager:scheduleIn(45, function()
                if finished or Dashboard._suspended or isConnected() then return end
                if scr and self.standby_screen ~= scr then return end -- já saiu do painel
                local okf, ft = pcall(self.freshText, self)
                UIManager:show(InfoMessage:new{
                    text = T("Sem internet: ") .. ((okf and ft) and ft:gsub("^atualizado", "dados de") or T(
                        "nada foi atualizado"
                    )) .. ".",
                    timeout = 4,
                })
            end)
        elseif action.diagnostic then UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
        elseif action.event then require("repouso_panels").showEvent(self, action.event.whole or action.event)
        elseif action.task and action.task.tasknote then
            require("repouso_panels").showTaskNote(self, action.task.tasknote, false)
        elseif action.task and action.task.pending then
            UIManager:show(InfoMessage:new{ timeout = 8,
                text = T("Guardada: vai para a Caixa de entrada do Mindwtr quando o Wi-Fi conectar.") })
        elseif action.task then
            local _, fetched = Mindwtr.load(self:icsDir())
            require("repouso_panels").showTaskDetails(self, action.task, fetched)
        elseif action.news_item then require("repouso_panels").showNewsItem(self, action.news_item)
        elseif action.news then require("repouso_panels").showNews(self)
        elseif action.news_digest then
            local P = require("repouso_panels")
            local shown = P.newsShown(self)
            if shown and #shown.items > 0 then P.openDigest(self, shown) else P.showNews(self) end
        elseif action.news_refresh then
            if self:newsConfigured() then self:refreshNewsInteractive(function() pcall(self.refreshPanel, self) end)
            else require("repouso_panels").showNews(self) end
        elseif action.battery then require("repouso_panels").showBattery(self)
        elseif action.week then self:showAgendaPopup(action.first)
        elseif action.weather then self:showWeatherPopup()
        elseif action.setup then self:runSetup(action.setup)
        elseif action.week_day then require("repouso_panels").showDay(self, action.week_day)
        elseif action.notes_space then
            -- 7.4: Locais ↔ Obsidian na página Notas
            if self:getSetting("notes_space") ~= action.notes_space then
                self:setSetting("notes_space", action.notes_space)
                self:refreshPanel()
            end
        elseif action.notes_sort then
            -- 7.3.3: ordem da lista da página Notas (recentes ↔ nome)
            self:setSetting("notes_sort", self:getSetting("notes_sort") == "name" and "recent" or "name")
            self:refreshPanel()
        end
    end)
    if not ok then
        Dashboard.diag.last_error = "toque: " .. tostring(err)
        logger.warn("Repouso: erro no toque", err)
        pcall(function() require("repouso_log").add("erro", "toque: " .. tostring(err)) end)
        UIManager:show(InfoMessage:new{ text = T("Repouso: algo deu errado, mas nada foi perdido.") .. "\n\n"
            .. T("Detalhes em Repouso › Atualização e ajuda › Testes e diagnóstico › Ver diagnóstico."), timeout = 14 })
    end
end

--- Área tocável sob um ponto (a menor, se houver sobreposição).
--- 7.3: sem acerto exato, vale a área ampliada até 52 px (repouso_style)
--- de centro mais perto; o toque exato continua vencendo.
function Dashboard.hitAt(hits, pos)
    if not hits or not pos then return nil end
    local best, best_area
    for _, box in ipairs(hits) do
        local r = box.hit
        if r and pos.x >= r.x and pos.x < r.x + r.w and pos.y >= r.y and pos.y < r.y + r.h then
            local area = r.w * r.h
            if not best_area or area < best_area then best, best_area = box.action, area end
        end
    end
    if best then return best end
    local Style = require("repouso_style")
    local m = Style.touchMin()
    local near, near_d
    for _, box in ipairs(hits) do
        local d = Style.nearDistance(box.hit, pos, m)
        if d and (not near_d or d < near_d) then near, near_d = box.action, d end
    end
    return near
end

function Dashboard:morningData(now)
    now = now or os.time()
    local data = { now = now, events = {}, tasks = {} }
    if self:shows("standby", "agenda") then
        local urls, labels = self:calendarUrls()
        local ok, evs = pcall(CalendarStore.upcoming, self:icsDir(), urls, Dashboard.agendaDays(self, 1), now, labels)
        if ok then
            evs = self:filterCalendars(self:dropSyncedEvents(evs), now)
            local d = os.date("*t", now); d.hour, d.min, d.sec, d.isdst = 0, 0, 0, nil
            local sod = os.time(d)
            evs = self:withHolidays(evs, sod, os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 0 } - 1)
            data.events = Extras.Agenda.today(evs, now)
        end
    end
    local sel = self:taskSel(now)
    for _, group in ipairs(sel and { sel.focus or {}, sel.today or {} } or {}) do
        for _, it in ipairs(group) do data.tasks[#data.tasks + 1] = it end
    end
    if self:shows("standby", "weather") and not self:getSetting("travel_mode") then
        local okw, w = pcall(Weather.load, self:icsDir())
        if okw and w then
            for _, day in ipairs(w.daily or {}) do
                if os.date("%Y-%m-%d", day.date) == os.date("%Y-%m-%d", now) then data.today = day end
            end
            local okr, rain = pcall(Weather.rainText, w, now)
            data.rain = okr and rain or nil
        end
    end
    return data
end

--- Aparece só uma vez por dia, de manhã, no painel.
function Dashboard:maybeMorning(now)
    now = now or os.time()
    if not self:getSetting("morning_summary") then return false end
    local h = os.date("*t", now).hour
    if h < 5 or h >= 11 then return false end
    local today = os.date("%Y-%m-%d", now)
    if self:getSetting("morning_shown_day") == today then return false end
    self:setSetting("morning_shown_day", today)
    local ok, err = pcall(require("repouso_panels").showMorning, self, self:morningData(now))
    if not ok then logger.warn("Repouso: resumo da manhã:", err) end
    return ok
end

-- 7.24: cada tela olha a pasta das tarefas (TaskNotes) uma vez só
for _, name in ipairs({ "buildView", "buildContext", "pageData", "standEvents", "eventsBetween", "morningData" }) do
    local fn = Dashboard[name]
    if fn then Dashboard[name] = function(...) return require("repouso_tasknotes").once(fn, ...) end end
end

end
