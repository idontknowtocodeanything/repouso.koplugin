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
    if self:getSetting("panel_pages") == false then return {} end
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
        local alone = self:getSetting("panel_pages") == false -- 7.26: com as abas, elas já mostram as duas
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
            alone and self:mindwtrConfigured() and {
                text = "Tarefas",
                help_text = "Toque numa tarefa para ver a descrição, a lista de itens, contextos, etiquetas e "
                    .. "prioridade.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showTasks(self)
                end,
            },
            not open.weather and {
                text = "Clima",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showWeatherPopup()
                end,
            },
            alone and {
                text = "Notícias",
                help_text = "Manchetes dos grupos escolhidos (botão Grupos na janela). Os feeds vêm do plugin RSS "
                    .. "Reader (os locais dele) ou de repouso/feeds.txt. Baixa com o Wi-Fi já ligado, no máximo a "
                    .. "cada 3 horas; o que já foi baixado abre sem internet.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showNews(self)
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
        -- 7.24: sem as páginas do painel não há a página Semana: as linhas dela ficam aqui
        local alone = self:getSetting("panel_pages") == false
        return Dashboard.rows(
            {
                text_func = function() return string.format("Calendários por URL: %d", #self:calendarUrls()) end,
                help_text = "Adicione o endereço de um calendário (.ics ou CalDAV) ou toque num para tirar.",
                sub_item_table_func = function()
                    local items = self:urlItems()
                    table.insert(items, 1, { text = "Adicionar URL…", keep_menu_open = true, separator = true,
                        callback = function(tm) self:addUrlDialog(tm) end })
                    return items
                end,
            },
            {
                text = "Pasta de arquivos .ics",
                keep_menu_open = true,
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = "Copie arquivos .ics para:\n\n" .. self:icsDir()
                            .. "\n\nNo Kindle via USB: koreader/repouso/"
                            .. "\n\nPara URLs (ex.: endereço secreto do Google Agenda), crie "
                            .. "calendarios.txt nessa pasta com uma URL por linha.",
                    })
                end,
            },
            -- (sem nenhum visto ainda, não há o que escolher)
            (next(self:getSetting("known_calendars") or {}) or next(self:getSetting("calendar_rules") or {})) and {
                text = "Calendários na tela",
                help_text = "Para cada calendário: sempre, só em dias úteis ou nunca, no painel e na tela de "
                    .. "descanso. A janela \"Ver agora › Agenda\" continua mostrando tudo.",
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
            alone and withText(self:toggle("show_location"), "Local do evento"),
            alone and withText(self:toggle("show_calendar_tags"), "Calendário de cada evento", {
                help_text = "Com mais de um calendário, mostra de qual veio cada evento. O nome vem do comentário "
                    .. "acima da URL no calendarios.txt (ex.: # Trabalho) ou do próprio calendário.",
            }),
            alone and self:liveToggle(live, "show_holidays", "Feriados nacionais", {
                help_text = "Feriados do Brasil, calculados no próprio Kindle (com Carnaval, Sexta-feira Santa e "
                    .. "Corpus Christi). Para os da sua cidade, crie koreader/repouso/feriados.txt, com uma data por "
                    .. "linha: 23/03 Aniversário da cidade (todo ano) ou 15/08/2027 Ponte (só naquele ano).",
            }),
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
                help_text = "Eventos com uma destas palavras no título somem do painel e da tela de descanso (ex.: "
                    .. "aniversário, folga). A janela \"Ver agora › Agenda\" continua mostrando tudo.",
                callback = function(tm) self:editHideWords(tm) end,
            },
            -- 7.30: já vem ligado: só para quem o desligou
            rare("hide_declined", true) and withText(self:toggle("hide_declined"), "Esconder convites recusados", {
                help_text = "Google Agenda: o endereço iCal secreto traz também os convites que você recusou; com "
                    .. "esta opção, eles somem. A sua resposta é reconhecida pelo nome do calendário principal (o "
                    .. "seu e-mail); nada é enviado.",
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
--- fica para quem os preencheu à mão (ou sem as páginas do painel, pela agenda).
--- `live_up`: o de Avançado, para a linha virar submenu na hora.
function Dashboard:_menuTasks(live_up)
    if not self:mindwtrByHand() and self:getSetting("panel_pages") ~= false then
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
            },
            self:getSetting("panel_pages") == false and withText(self:toggle("mindwtr_in_agenda"),
                "Tarefas com prazo na agenda", {
                help_text = "As tarefas com prazo hoje ou nos próximos dias aparecem na agenda, com a etiqueta "
                    .. "\"Tarefa\". As atrasadas ficam só na janela de tarefas.",
            })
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
                help_text = "Quando a previsão passa dos limites, um aviso em negrito entra no lugar de \"sensação · "
                    .. "umidade\" no painel (\"Calor forte hoje: até 36°\"). Sem aviso de temperatura, mostra UV "
                    .. "muito alto (8 ou mais).",
            }),
            alerts and self:spinRow("alert_hot", "Calor a partir de %d°", "Calor a partir de (°C)", 25, 45, 1),
            alerts and self:spinRow("alert_cold", "Frio a partir de %d°", "Frio a partir de (°C)", -10, 20, 1)
        )
    end)
end

function Dashboard:_menuNews()
    local menu = {
        text = "Notícias",
        help_text = "Texto completo, espaço da leitura e pasta das salvas. O tamanho da letra muda na janela da "
            .. "notícia (A− e A+); o prazo para apagar, em Mais › Ajustes do painel, na página Notícias.",
        sub_item_table = {
            withText(self:toggle("news_prefetch"), "Baixar o texto completo aos poucos", {
                help_text = "Com o Wi-Fi já ligado, baixa também o texto completo das notícias mais novas (até 8 por "
                    .. "vez), para ler sem internet. Para se o Kindle bloquear, um livro abrir ou a economia de "
                    .. "bateria ligar.",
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
                    return "Pasta das notícias salvas: " .. (d:match("([^/]+)$") or d)
                end,
                help_text = "A pasta onde o botão Salvar grava cada notícia, em Markdown. Para vê-las no Obsidian, "
                    .. "escolha uma pasta do cofre sincronizada com o Kindle. Padrão: koreader/repouso/salvas (toque "
                    .. "longo volta a ele).",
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
        help_text = "A cópia do cofre do Obsidian no Kindle. O Repouso lê a nota de hoje (tarefas \"- [ ]\" abertas) "
            .. "e, com um servidor WebDAV (Koofr, por exemplo), mantém as duas cópias iguais: se uma nota mudou dos "
            .. "dois lados, ficam as duas versões.",
        keep_menu_open = true,
        callback = function(tm) require("repouso_panels").showVaultSettings(self, tm) end,
    }
end

end
