--[[--
Menu: Ver agora e, em Avançado, Calendário, Tarefas, Clima, Notícias e Cofre.
Carregado por repouso_menu.lua: require("repouso_menu_main")(Dashboard, MP).
7.16: uma linha por ajuste (número numa janela, ou um toque que troca o valor).
]]
return function(Dashboard, MP)
local InfoMessage = MP.InfoMessage
local T = require("repouso_i18n").T
local UIManager = MP.UIManager
local Weather = MP.Weather
local withText = MP.withText

--- 7.28: o que o painel abre com um toque, como ele está agora (as abas, os toques,
--- as partes à vista e o modelo da página Hoje).
local WEATHER_IN = { full = true, sheet = true, agenda = true } -- modelos com o bloco do clima
local READING_IN = { full = true, reading = true } -- ... e com os cartões da leitura
function Dashboard:panelOpens()
    local mode = self:currentMode("panel") or "full"
    local function shows(k) return self:shows("standby", k) end
    local tap = self:getSetting("tap_actions") and true or false
    -- 7.29: o Modo viagem tira o clima; as tarefas em destaque e o painel deitado podem tirar a leitura
    local Screen = require("device").screen
    local no_reading = Screen:getWidth() > Screen:getHeight()
        or self:getSetting("panel_focus") == "tasks" and shows("tasks") and self:tasksSource() ~= nil
    return {
        agenda = shows("agenda"), -- a aba Semana, que não depende dos toques
        weather = tap and not self:getSetting("travel_mode") and shows("weather") and self:getSetting("weather_city") ~= nil and WEATHER_IN[mode] or false,
        reading = tap and not no_reading and shows("cards") and shows("stats") and READING_IN[mode] or false,
        battery = tap and self:getSetting("show_battery") and true or false,
    }
end

function Dashboard:_menuSeeNow()
    -- 7.24: só o que dá para ver (sem o Mindwtr ou sem a nota do livro, a linha não aparece)
    local function hasBookNotes()
        local ok, d = pcall(function() return require("repouso_notes").dir() end)
        return ok and d ~= nil
    end
    return self:liveMenu({
        text = "Ver agora",
        help_text = "A tela de descanso, os dados dos seus plugins e a nota do livro. O resto se abre no painel: toque "
            .. "no clima, na leitura ou na bateria. O que estiver escondido lá aparece aqui.",
    }, function()
        local open = self:panelOpens() -- 7.28: o que um toque no painel já abre não se repete aqui
        return Dashboard.rows(
            {
                -- 6.0: uma só prévia, montada como no bloqueio de verdade
                text = "Tela de descanso",
                keep_menu_open = true,
                help_text = "Mostra a tela de descanso como ela sairia ao bloquear agora, sem bloquear o Kindle. "
                    .. "Toque para fechar.",
                callback = function() self:previewLock() end,
            },
            not open.agenda and {
                text = "Agenda",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showAgendaPopup()
                end,
            },
            not open.weather and {
                text = "Clima",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showWeatherPopup()
                end,
            },
            not open.reading and {
                text = "Leitura da semana",
                help_text = "Minutos lidos em cada um dos últimos 7 dias, total e média (plugin Estatísticas do "
                    .. "KOReader).",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showReadingWeek(self)
                end,
            },
            not open.battery and {
                text = "Bateria",
                help_text = "Quanto a bateria ainda dura, o ritmo desde a última recarga, quanto o painel gastou e o "
                    .. "nível de cada dia.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showBattery(self)
                end,
            },
            {
                text = "Dos seus plugins",
                help_text = "Os personagens do capítulo (X-Ray), os grifos para revisar hoje (Page Scrubber), as "
                    .. "tarefas abertas da nota de hoje do Obsidian e as notícias salvas.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showPlugins(self)
                end,
            },
            hasBookNotes() and {
                text = "Nota do livro atual",
                help_text = "Grifos e anotações do livro em leitura, da nota que o plugin Tomedown gravou (só "
                    .. "leitura, sem internet). Também abre por Nota, ao tocar e segurar num livro do painel.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    local okc, cur = pcall(require("repouso_bookadvisor").current, self.ui)
                    if okc and cur and cur.file then
                        require("repouso_panels").showBookNote(self, cur.file)
                    else
                        UIManager:show(InfoMessage:new{ text = T("Nenhum livro em leitura.") })
                    end
                end,
            }
        )
    end)
end

function Dashboard:_menuCalendar()
    return self:liveMenu({
        text = "Calendário",
        help_text = "De onde vêm os eventos, os lembretes e as suas datas. O que a agenda mostra está em Mais › "
            .. "Ajustes do painel, na página Semana.",
    }, function(live, rare)
        return Dashboard.rows(
            {
                text_func = function() return string.format("Calendários por endereço: %d", #self:calendarUrls()) end,
                help_text = "Adicione o endereço de um calendário (.ics ou CalDAV) ou toque num para tirar.",
                sub_item_table_func = function()
                    local items = self:urlItems()
                    table.insert(items, 1, { text = "Adicionar endereço…", keep_menu_open = true, separator = true,
                        callback = function(tm) self:addUrlDialog(tm) end })
                    return items
                end,
            },
            {
                text = "Pasta de arquivos .ics",
                keep_menu_open = true,
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = string.format(T("Copie os arquivos .ics para:\n%s\n\nPelo cabo USB, é a pasta koreader/repouso. Para "
                            .. "endereços longos, como o do Google Agenda, crie nela o arquivo calendarios.txt, com um "
                            .. "por linha."), self:icsDir()),
                    })
                end,
            },
            -- (sem nenhum visto ainda, não há o que escolher)
            (next(self:getSetting("known_calendars") or {}) or next(self:getSetting("calendar_rules") or {})) and {
                text = "Calendários na tela",
                help_text = "Para cada calendário: sempre, só em dias úteis ou nunca, no painel e na tela de "
                    .. "descanso. Ao tocar num dia do mês, tudo aparece.",
                sub_item_table_func = function() return self:calendarRulesMenu() end,
                separator = true,
            },
            self:spinRow("days_ahead", "Dias à frente: %d", "Dias à frente", 1, 60),
            self:spinRow(
                "auto_refresh_hours",
                function(h)
                    return h > 0 and string.format("Atualização automática: %d h", h)
                        or "Atualização automática: desligada"
                end,
                "Atualizar a cada (horas)",
                0,
                48,
                1,
                "Só baixa quando o Wi-Fi já está conectado. 0 = desligado."
            ),
            self:spinRow(
                "reminder_min",
                function(m)
                    return m > 0 and string.format("Lembrete antes do evento: %d min", m)
                        or "Lembrete antes do evento: desligado"
                end,
                "Lembrete antes do evento (minutos)",
                0,
                120,
                5,
                "No painel, uma faixa no topo avisa quando um evento (ou uma tarefa com hora) vai começar. 0 = "
                    .. "desligado.",
                { separator = true }
            ),
            self:getSetting("show_holidays") and {
                text_func = function()
                    return "Feriados estaduais: " .. (self:getSetting("holiday_state") or "nenhum")
                end,
                help_text = "Acrescenta os feriados estaduais de data fixa. A lista pode ter falhas: confira com o "
                    .. "calendário oficial do seu estado.",
                keep_menu_open = true,
                callback = function(tm) self:chooseHolidayState(tm) end,
            },
            {
                text_func = function()
                    local n = #self:hideWords()
                    return n > 0 and string.format("Esconder eventos por palavra (%d)", n)
                        or "Esconder eventos por palavra"
                end,
                keep_menu_open = true,
                help_text = "Eventos com uma destas palavras no título (ex.: aniversário, folga) somem do painel e "
                    .. "da tela de descanso. Ao tocar num dia do mês, tudo aparece.",
                callback = function(tm) self:editHideWords(tm) end,
            },
            -- 7.30: já vem ligado: só para quem o desligou
            rare("hide_declined", true) and withText(self:toggle("hide_declined"), "Esconder convites recusados", {
                help_text = "O endereço secreto do Google traz também os convites que você recusou; com esta opção, "
                    .. "eles somem.",
            }),
            self:countdownMenu() -- 7.6.5; 7.24: vinha em Tela e letra
        )
    end)
end

--- A pasta, o usuário ou a senha do WebDAV preenchidos à mão, sem um servidor do KOReader?
function Dashboard:mindwtrByHand()
    if self:mindwtrCloudRef() then return false end
    for _, k in ipairs({ "mindwtr_url", "mindwtr_user", "mindwtr_pass" }) do
        local v = self:getSetting(k)
        if type(v) == "string" and v ~= "" then return true end
    end
    return false
end

--- 7.26: um toque escolhe o servidor. O submenu, com a pasta, o usuário e a senha,
--- fica para quem os preencheu à mão.
--- `live_up`: o de Avançado, para a linha virar submenu na hora.
function Dashboard:_menuTasks(live_up)
    if not self:mindwtrByHand() then
        return {
            text_func = function()
                local ref = self:mindwtrCloudRef()
                return "Tarefas (Mindwtr): " .. (ref and (tostring(ref.name or ref.address) .. " · "
                    .. tostring(self:getSetting("mindwtr_folder") or "/")) or "nenhum servidor")
            end,
            keep_menu_open = true,
            help_text = "Escolhe um servidor WebDAV de Ferramentas › Armazenamento em nuvem e, nele, a pasta do "
                .. "Mindwtr. Usuário e senha continuam só no Armazenamento em nuvem.",
            callback = function(tm) self:chooseMindwtrServer(live_up and live_up(tm) or tm) end,
        }
    end
    return self:liveMenu({ text = "Tarefas (Mindwtr)" }, function(live)
        -- 7.24: com um servidor escolhido, a configuração à mão não vale e não aparece
        local manual = self:mindwtrByHand()
        return Dashboard.rows(
            {
                text_func = function()
                    local ref = self:mindwtrCloudRef()
                    if ref then
                        return "Servidor: "
                            .. tostring(ref.name or ref.address)
                            .. " · "
                            .. tostring(self:getSetting("mindwtr_folder") or "/")
                    end
                    return "Servidor do KOReader…"
                end,
                keep_menu_open = true,
                help_text = "Escolhe um servidor WebDAV de Ferramentas › Armazenamento em nuvem e, nele, a pasta do "
                    .. "Mindwtr. Usuário e senha continuam só no Armazenamento em nuvem.",
                callback = function(tm) self:chooseMindwtrServer(live(tm)) end,
            },
            manual and {
                text_func = function()
                    local u = self:getSetting("mindwtr_url")
                    return (type(u) == "string" and u ~= "") and ("Pasta WebDAV: " .. u) or "Pasta WebDAV…"
                end,
                keep_menu_open = true,
                help_text = "Sem o Armazenamento em nuvem: a mesma pasta WebDAV da sincronização do Mindwtr. O "
                    .. "Repouso lê e grava <pasta>/data.json: marcar como feita, adiar e criar tarefas.",
                callback = function(tm)
                    self:textSettingDialog(
                        "mindwtr_url",
                        "Pasta WebDAV do Mindwtr",
                        "https://servidor/remote.php/dav/files/voce/mindwtr",
                        false,
                        tm
                    )
                end,
            },
            manual and {
                text_func = function()
                    local u = self:getSetting("mindwtr_user")
                    return (type(u) == "string" and u ~= "") and ("Usuário: " .. u) or "Usuário…"
                end,
                keep_menu_open = true,
                callback = function(tm)
                    self:textSettingDialog("mindwtr_user", "Usuário do WebDAV", "", false, tm)
                end,
            },
            manual and {
                text_func = function()
                    local p = self:getSetting("mindwtr_pass")
                    return (type(p) == "string" and p ~= "") and "Senha: ••••••" or "Senha…"
                end,
                keep_menu_open = true,
                help_text = "Use uma senha de aplicativo do seu servidor WebDAV, se ele oferecer. Ela fica "
                    .. "gravada no Kindle, em koreader/settings/repouso.lua.",
                callback = function(tm)
                    self:textSettingDialog("mindwtr_pass", "Senha do WebDAV", "", true, tm)
                end,
            }
        )
    end)
end

function Dashboard:_menuWeather()
    return self:liveMenu({ text = "Clima" }, function(live)
        local okf, file_key = pcall(Weather.keyFromFile, self:icsDir())
        -- 7.24: sem chave só há uma fonte (Open-Meteo): não há o que escolher
        local pick = self:getSetting("pirate_key") or okf and file_key
            or (self:getSetting("weather_provider") or "auto") ~= "auto"
        local alerts = self:getSetting("weather_alerts")
        return Dashboard.rows(
            {
                text_func = function() return "Cidade: " .. (self:getSetting("weather_city") or "não definida") end,
                keep_menu_open = true,
                callback = function(tm) self:cityDialog(tm) end,
            },
            pick and {
                text_func = function() return "Fonte: " .. self:weatherSourceText() end,
                help_text = "Automática: Pirate Weather se houver chave; senão, Open-Meteo (sem chave). Se o Pirate "
                    .. "Weather falhar, o clima vem do Open-Meteo.",
                keep_menu_open = true,
                callback = function(tm)
                    local nxt = { auto = "openmeteo", openmeteo = "pirate", pirate = "auto" }
                    self:setSetting("weather_provider", nxt[self:getSetting("weather_provider")] or "auto")
                    if tm and tm.updateItems then tm:updateItems() end
                end,
            },
            {
                text_func = function()
                    if self:getSetting("pirate_key") then return "Chave do Pirate Weather: salva" end
                    local ok, fk = pcall(Weather.keyFromFile, self:icsDir())
                    return (ok and fk) and "Chave do Pirate Weather: no arquivo" or "Chave do Pirate Weather…"
                end,
                help_text = "Chave gratuita em pirateweather.net. Também pode ficar na primeira linha de "
                    .. "repouso/pirateweather.txt. Se o Pirate Weather falhar, o clima vem do Open-Meteo.",
                keep_menu_open = true,
                separator = true,
                callback = function(tm) self:pirateKeyDialog(live(tm)) end,
            },
            -- 7.26: as próximas 12 h ocupam o lugar destas colunas: só para quem mudou
            self:getSetting("forecast_days") ~= 3 and self:spinRow("forecast_days", "Dias de previsão: %d", "Dias de previsão (além de hoje)", 0, 4, 1,
                "Colunas que não couberem na tela são omitidas. Em 3, o de sempre, esta linha sai do menu."),
            self:liveToggle(live, "weather_alerts", "Aviso de calor e frio", {
                help_text = "Quando a previsão passa dos limites, um aviso entra no lugar de \"sensação · umidade\" "
                    .. "no painel. Sem ele, aparece o UV de 8 ou mais.",
            }),
            alerts and self:spinRow("alert_hot", "Calor a partir de %d°", "Calor a partir de (°C)", 25, 45, 1),
            alerts and self:spinRow("alert_cold", "Frio a partir de %d°", "Frio a partir de (°C)", -10, 20, 1)
        )
    end)
end

function Dashboard:_menuNews()
    local menu = {
        text = "Notícias",
        help_text = "O tamanho da letra muda na própria notícia (A− e A+); o prazo para apagar, em Mais › "
            .. "Ajustes do painel, na página Notícias.",
        sub_item_table = {
            withText(self:toggle("news_prefetch"), "Baixar o texto completo aos poucos", {
                help_text = "Com o Wi-Fi já ligado, guarda o texto das notícias mais novas (até 8 por vez) para ler "
                    .. "sem internet.",
            }),
            withText(self:toggle("news_justify"), "Texto justificado", {
                help_text = "Na janela da notícia, as linhas ocupam a largura toda, como num livro.",
            }),
            self:cycleRow(
                "news_spacing",
                "Espaço entre linhas",
                { { "compact", "pequeno" }, { "normal", "normal" }, { "wide", "grande" } }
            ),
            {
                text_func = function()
                    local d = require("repouso_saved").dir(self)
                    return "Pasta das notícias salvas: "
                        .. (self:getSetting("news_save_dir") and (d:match("([^/]+)$") or d) or "padrão")
                end,
                help_text = "Onde o botão Salvar grava cada notícia. Para lê-las no Obsidian, escolha uma pasta do "
                    .. "cofre. O toque longo volta à pasta padrão.",
                keep_menu_open = true,
                callback = function(tm)
                    local PathChooser = require("ui/widget/pathchooser")
                    UIManager:show(PathChooser:new{
                        select_directory = true,
                        select_file = false,
                        path = (function()
                            local d = require("repouso_saved").dir(self)
                            local lfs = require("libs/libkoreader-lfs")
                            while d:find("/", 2, true) and lfs.attributes(d, "mode") ~= "directory" do
                                d = d:match("^(.*)/[^/]*$")
                            end
                            return d
                        end)(),
                        onConfirm = function(path)
                            self:setSetting("news_save_dir", path)
                            if tm then tm:updateItems() end
                        end,
                    })
                end,
                hold_callback = self:confirmHold("Volta a guardar as notícias na pasta padrão.",
                    "Usar a pasta padrão", function(tm)
                    self:setSetting("news_save_dir", nil)
                    if tm then tm:updateItems() end
                end),
            },
        },
    }
    -- 7.29: só para quem usa: sem ele, Salvar guarda com um toque
    if self:getSetting("news_save_comment") then
        table.insert(menu.sub_item_table, 4, withText(self:toggle("news_save_comment"), "Pedir um comentário ao salvar", {
            help_text = "Ao tocar em Salvar, pede um comentário (opcional), que vai no topo da nota. Desligado, "
                .. "salva direto.",
        }))
    end
    return menu
end

--- 7.26: um toque abre a janela de Ajustes · Notas (era um submenu com as mesmas linhas).
function Dashboard:_menuVault()
    return {
        text_func = function()
            if self:getSetting("obsidian_off") then return "Cofre do Obsidian: desligado" end
            local d = self:getSetting("obsidian_vault")
            return "Cofre do Obsidian: " .. (type(d) == "string" and (d:match("([^/]+)$") or d) or "nenhum")
                .. (self:vaultCloudRef() and " ⇅" or "")
        end,
        help_text = "A cópia do cofre no Kindle e o servidor WebDAV (Koofr, por exemplo) que mantém as duas "
            .. "iguais. Se uma nota mudou dos dois lados, ficam as duas versões.",
        keep_menu_open = true,
        callback = function(tm) require("repouso_panels").showVaultSettings(self, tm) end,
    }
end

end
