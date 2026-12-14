--[[--
Menu: Ver agora, Agenda e tarefas, Clima.
Carregado por repouso_menu.lua: require("repouso_menu_main")(Dashboard, MP).
]]
return function(Dashboard, MP)
local InfoMessage = MP.InfoMessage
local Safe = MP.Safe
local UIManager = MP.UIManager
local Weather = MP.Weather
local withText = MP.withText

function Dashboard:_menuSeeNow()
    return {
        text = "Ver agora",
        help_text = "Agenda, tarefas, previsão do tempo, notícias, leitura da semana e nota do livro, cada uma na sua janela.",
        sub_item_table = {
            {
                text = "Ver agenda (14 dias)",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showAgendaPopup()
                end,
            },
            {
                text = "Ver tarefas",
                enabled_func = function() return self:mindwtrConfigured() end,
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showTasks(self)
                end,
            },
            {
                text = "Ver previsão do tempo",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showWeatherPopup()
                end,
            },
            {
                text = "Notícias",
                help_text = "Manchetes dos grupos de feeds escolhidos (botão Grupos na janela). A lista de feeds vem do plugin RSS Reader (os feeds locais dele) ou de repouso/feeds.txt. Baixa com o Wi-Fi já ligado, no máximo a cada 3 horas, e funciona sem internet com o que já foi baixado. A notícia abre numa janela do Repouso, com letra ajustável.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showNews(self)
                end,
            },
            {
                text = "Bateria",
                help_text = "Quanto a bateria ainda dura, o ritmo desde a última recarga, quanto o painel gastou e o nível de cada dia.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showBattery(self)
                end,
            },
            {
                text = "Notícias salvas",
                help_text = "As notícias que você salvou (botão Salvar na janela da notícia), para ler depois sem internet.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showSaved(self)
                end,
            },
            withText(self:toggle("news_save_comment"), "Pedir um comentário ao salvar", {
                repouso_news = true,
                help_text = "Ao tocar em Salvar, abre uma janela para escrever um comentário (opcional), que vai no topo da nota. Desligado, salva direto.",
            }),
            {
                repouso_news = true,
                text_func = function()
                    local d = require("repouso_saved").dir(self)
                    return "Pasta das notícias salvas: " .. (d:match("([^/]+)$") or d)
                end,
                help_text = "Onde o botão Salvar grava cada notícia, como uma nota em Markdown (com título, fonte, link e datas nas propriedades). Escolha uma pasta do cofre do Obsidian sincronizada com o Kindle para as notas aparecerem lá. Padrão: koreader/repouso/salvas (toque longo volta a ele).",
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
                hold_callback = function(tm)
                    self:setSetting("news_save_dir", nil)
                    if tm then tm:updateItems() end
                end,
            },
            {
                repouso_news = true,
                text_func = function()
                    return string.format("Guardar notícias por: %d dia(s)", tonumber(self:getSetting("news_keep_days")) or 3)
                end,
                help_text = "As manchetes que saíram do feed continuam na lista (e o texto já baixado continua legível sem internet) por esse tempo, contado da data da notícia.",
                sub_item_table = (function()
                    local items = {}
                    for _, d in ipairs({ 1, 3, 7, 14 }) do
                        table.insert(items, {
                            text = d == 1 and "1 dia" or (d .. " dias"),
                            checked_func = function() return (tonumber(self:getSetting("news_keep_days")) or 3) == d end,
                            callback = function() self:setSetting("news_keep_days", d) end,
                        })
                    end
                    return items
                end)(),
            },
            {
                repouso_news = true,
                text_func = function()
                    local P = require("repouso_panels")
                    return "Letra da leitura: " .. P.NEWS_FONT_NAMES[P.newsFontIndex(self)]
                end,
                help_text = "Tamanho do texto ao ler uma notícia na janela. Também muda pelos botões A− e A+ da própria janela.",
                sub_item_table = (function()
                    local P = require("repouso_panels")
                    local items = {}
                    for i, name in ipairs(P.NEWS_FONT_NAMES) do
                        table.insert(items, {
                            text = name,
                            radio = true,
                            checked_func = function() return P.newsFontIndex(self) == i end,
                            callback = function() self:setSetting("news_font", i) end,
                        })
                    end
                    return items
                end)(),
            },
            withText(self:toggle("news_prefetch"), "Baixar o texto completo aos poucos", {
                repouso_news = true,
                help_text = "Depois de baixar as manchetes, com o Wi-Fi já ligado, o Repouso baixa o texto completo das mais novas (até 8 por vez), para ler depois sem internet. Para se o Kindle bloquear, um livro abrir ou a economia de bateria ligar.",
            }),
            withText(self:toggle("news_justify"), "Texto justificado", {
                repouso_news = true,
                help_text = "Na janela da notícia, as linhas ocupam a largura toda, como num livro.",
            }),
            {
                repouso_news = true,
                text_func = function()
                    local names = { compact = "pequeno", normal = "normal", wide = "grande" }
                    return "Espaço entre linhas: " .. (names[self:getSetting("news_spacing")] or "normal")
                end,
                sub_item_table = {
                    self:radio("news_spacing", "compact", "Pequeno"),
                    self:radio("news_spacing", "normal", "Normal"),
                    self:radio("news_spacing", "wide", "Grande"),
                },
            },
            {
                text = "Nota do livro atual",
                help_text = "Grifos e anotações do livro em leitura, lidos da nota que o plugin Tomedown gravou (só leitura, sem internet). Também abre pelo botão Nota ao tocar e segurar num livro do painel.",
                enabled_func = function()
                    local ok, d = pcall(function() return require("repouso_notes").dir() end)
                    return ok and d ~= nil
                end,
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    local okc, cur = pcall(require("repouso_bookadvisor").current, self.ui)
                    if okc and cur and cur.file then
                        require("repouso_panels").showBookNote(self, cur.file)
                    else
                        UIManager:show(InfoMessage:new{ text = "Nenhum livro em leitura." })
                    end
                end,
            },
            {
                text = "Leitura da semana",
                help_text = "Minutos lidos em cada um dos últimos 7 dias, total e média (plugin Estatísticas do KOReader). Também abre ao tocar nas estatísticas, no alto da tela.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showReadingWeek(self)
                end,
            },
            {
                text = "Dos seus plugins",
                help_text = "Numa janela: os grifos do livro em leitura para revisar hoje (modo Estudo do Page Scrubber), as tarefas abertas da nota de hoje do Obsidian e as notícias salvas. Também abre pela linha discreta do painel (lista O que aparece no painel). Só leitura.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    require("repouso_panels").showPlugins(self)
                end,
            },
            {
                text_func = function()
                    local d = self:getSetting("obsidian_vault")
                    return "Cofre do Obsidian: " .. (type(d) == "string" and (d:match("([^/]+)$") or d) or "nenhum")
                end,
                help_text = "A pasta do cofre do Obsidian sincronizada com o Kindle (Syncthing, por exemplo). O Repouso lê só a nota de hoje (a pasta e o formato do nome vêm das Notas diárias do Obsidian) e mostra as tarefas \"- [ ]\" ainda abertas. Nunca altera o cofre. Toque longo: nenhum cofre.",
                keep_menu_open = true,
                callback = function(tm)
                    local PathChooser = require("ui/widget/pathchooser")
                    local lfs = require("libs/libkoreader-lfs")
                    local start = self:getSetting("obsidian_vault")
                    if type(start) ~= "string" or lfs.attributes(start, "mode") ~= "directory" then
                        start = require("repouso_saved").dir(self)
                        while start:find("/", 2, true) and lfs.attributes(start, "mode") ~= "directory" do
                            start = start:match("^(.*)/[^/]*$")
                        end
                    end
                    UIManager:show(PathChooser:new{
                        select_directory = true,
                        select_file = false,
                        path = start,
                        onConfirm = function(path)
                            self:setSetting("obsidian_vault", path)
                            require("repouso_plugins").invalidate()
                            if tm then tm:updateItems() end
                        end,
                    })
                end,
                hold_callback = function(tm)
                    self:setSetting("obsidian_vault", nil)
                    require("repouso_plugins").invalidate()
                    if tm then tm:updateItems() end
                end,
            },
        },
    }
end

function Dashboard:_menuAgenda()
    return {
        text = "Agenda e tarefas",
        sub_item_table = {
            {
                text = "Calendário",
                sub_item_table = {
                    {
                        text = "Atualizar agora",
                        keep_menu_open = true,
                        callback = function()
                            local ok, NetworkMgr = pcall(require, "ui/network/manager")
                            local run = function() self:download(false, true, false) end
                            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
                        end,
                    },
                    {
                        text = "Adicionar URL…",
                        keep_menu_open = true,
                        callback = function(touchmenu) self:addUrlDialog(touchmenu) end,
                    },
                    {
                        text_func = function()
                            return string.format("URLs de calendário (%d)", #self:calendarUrls())
                        end,
                        sub_item_table_func = function() return self:urlItems() end,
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
                        separator = true,
                    },
                    {
                        text_func = function() return string.format("Dias à frente: %d", self:getSetting("days_ahead")) end,
                        keep_menu_open = true,
                        callback = function(tm) self:spin(tm, "days_ahead", "Dias à frente", 1, 60) end,
                    },
                    {
                        text_func = function() return string.format("Máximo de eventos: %d", self:getSetting("max_events")) end,
                        keep_menu_open = true,
                        callback = function(tm) self:spin(tm, "max_events", "Máximo de eventos", 1, 20) end,
                    },
                    {
                        text_func = function()
                            local h = self:getSetting("auto_refresh_hours")
                            return h > 0 and string.format("Atualização automática: %d h", h)
                                or "Atualização automática: desligada"
                        end,
                        keep_menu_open = true,
                        callback = function(tm)
                            self:spin(tm, "auto_refresh_hours", "Atualizar a cada (horas)", 0, 48, 1,
                                "Só baixa quando o Wi-Fi já está conectado. 0 = desligado.")
                        end,
                    },
                    withText(self:toggle("show_location"), "Mostrar local do evento"),
                    withText(self:toggle("show_today_line"), "Resumo de hoje sob a data", {
                        help_text = "Uma linha com quantos eventos há hoje e qual é o próximo: \"3 eventos hoje · próximo 14:00 Reunião\". Toque nela para abrir a agenda.",
                    }),
                    {
                        text_func = function()
                            local m = tonumber(self:getSetting("reminder_min")) or 0
                            return m > 0 and string.format("Lembrete antes do evento: %d min", m) or "Lembrete antes do evento: desligado"
                        end,
                        help_text = "No painel, uma faixa no topo avisa quando um evento com horário vai começar.",
                        sub_item_table = {
                            self:radio("reminder_min", 0, "Desligado"),
                            self:radio("reminder_min", 5, "5 min"),
                            self:radio("reminder_min", 15, "15 min"),
                            self:radio("reminder_min", 30, "30 min"),
                            self:radio("reminder_min", 60, "1 hora"),
                        },
                    },
                    withText(self:toggle("task_reminder"), "Lembrete também para tarefas com hora", {
                        help_text = "Tarefas do Mindwtr com prazo e horário ganham a mesma faixa: \"Em 10 min · Tarefa: Ligar para o banco\". Eventos da agenda têm preferência.",
                    }),
                    {
                        text = "Painel com as tarefas em destaque",
                        checked_func = function() return self:getSetting("panel_focus") == "tasks" end,
                        help_text = "No painel (página Hoje), as tarefas do Mindwtr (foco, para hoje, próximas ações e prazos) ficam logo abaixo do relógio e do clima, em letra maior, e a agenda vem depois, também maior. Os livros, os cartões de leitura e a barra \"Semana\" saem do painel: ficam para a tela de descanso (modelo Leitura). Toque numa tarefa para abrir e marcar como feita. Precisa do Mindwtr configurado.",
                        callback = function()
                            self:setSetting("panel_focus", self:getSetting("panel_focus") == "tasks" and "normal" or "tasks")
                        end,
                    },
                    withText(self:toggle("side_tasks"), "Tarefas de hoje ao lado do clima", {
                        help_text = "Na sobra embaixo do relógio, ao lado do clima, as tarefas de hoje do Mindwtr pelo nome (foco, para hoje e próximas). Toque numa para abrir e marcar como feita.",
                    }),
                    withText(self:toggle("screensaver_today_only"), "Tela de descanso: só a agenda de hoje", {
                        help_text = "Ao bloquear, mostra só os eventos de hoje, com letras maiores.",
                    }),
                },
            },
            {
                text = "Tarefas (Mindwtr)",
                sub_item_table = {
                    {
                        text = "Ver tarefas",
                        enabled_func = function() return self:mindwtrConfigured() end,
                        help_text = "Toque numa tarefa para ver a descrição, a lista de itens, contextos, etiquetas e prioridade.",
                        callback = function(tm)
                            if tm then tm:closeMenu() end
                            require("repouso_panels").showTasks(self)
                        end,
                        separator = true,
                    },
                    {
                        text_func = function()
                            local ref = self:mindwtrCloudRef()
                            if ref then
                                return "Servidor: " .. tostring(ref.name or ref.address) .. " · " .. tostring(self:getSetting("mindwtr_folder") or "/")
                            end
                            return "Servidor do KOReader…"
                        end,
                        keep_menu_open = true,
                        help_text = "Usa um servidor WebDAV já cadastrado em Ferramentas › Armazenamento em nuvem e deixa você navegar até a pasta do Mindwtr. Usuário e senha continuam só no Armazenamento em nuvem.",
                        callback = function(tm) self:chooseMindwtrServer(tm) end,
                    },
                    {
                        text = "Configurar à mão",
                        enabled_func = function() return not self:mindwtrCloudRef() end,
                        help_text = "Sem o Armazenamento em nuvem: digite a pasta WebDAV, o usuário e a senha. Ignorado quando há um servidor do KOReader escolhido.",
                        separator = true,
                        sub_item_table = {
                            {
                                text_func = function()
                                    local u = self:getSetting("mindwtr_url")
                                    return (type(u) == "string" and u ~= "") and ("Pasta WebDAV: " .. u) or "Pasta WebDAV…"
                                end,
                                keep_menu_open = true,
                                help_text = "A mesma pasta WebDAV configurada na sincronização do Mindwtr (o plugin lê <pasta>/data.json). Só leitura: o Kindle nunca altera as tarefas.",
                                callback = function(tm)
                                    self:textSettingDialog("mindwtr_url", "Pasta WebDAV do Mindwtr", "https://servidor/remote.php/dav/files/voce/mindwtr", false, tm)
                                end,
                            },
                            {
                                text_func = function()
                                    local u = self:getSetting("mindwtr_user")
                                    return (type(u) == "string" and u ~= "") and ("Usuário: " .. u) or "Usuário…"
                                end,
                                keep_menu_open = true,
                                callback = function(tm) self:textSettingDialog("mindwtr_user", "Usuário do WebDAV", "", false, tm) end,
                            },
                            {
                                text_func = function()
                                    local p = self:getSetting("mindwtr_pass")
                                    return (type(p) == "string" and p ~= "") and "Senha: ••••••" or "Senha…"
                                end,
                                keep_menu_open = true,
                                help_text = "Use uma senha de aplicativo do seu servidor WebDAV, se ele oferecer. Ela fica gravada no Kindle, em koreader/settings/repouso.lua.",
                                callback = function(tm) self:textSettingDialog("mindwtr_pass", "Senha do WebDAV", "", true, tm) end,
                            },
                        },
                    },
                    withText(self:toggle("mindwtr_in_agenda"), "Tarefas com prazo na agenda", {
                        help_text = "As tarefas com prazo hoje ou nos próximos dias aparecem na agenda, com a etiqueta \"Tarefa\". As atrasadas ficam só na janela de tarefas.",
                    }),
                    {
                        text = "Ver projetos",
                        enabled_func = function() return self:mindwtrConfigured() end,
                        help_text = "Cada projeto ativo com quantas tarefas já foram feitas; toque num projeto para ver o que falta.",
                        callback = function(tm)
                            if tm then tm:closeMenu() end
                            require("repouso_panels").showProjects(self)
                        end,
                    },
                    withText(self:toggle("mindwtr_checklist_line"), "Lista da tarefa em foco na tela", {
                        help_text = "Sob \"N tarefas para hoje\", os itens que faltam da lista (checklist) da tarefa em foco — ou da primeira para hoje: \"Lista 2 de 5: Leite · Pão\".",
                    }),
                    {
                        text = "Atualizar tarefas agora",
                        enabled_func = function() return self:mindwtrConfigured() end,
                        keep_menu_open = true,
                        callback = function() self:downloadInteractive(true, false) end,
                    },
                },
            },
            {
                text = "Calendários na tela",
                help_text = "Escolha, para cada calendário, se aparece sempre, só em dias úteis ou nunca no painel e na tela de descanso. A janela \"Ver agenda\" continua mostrando tudo.",
                sub_item_table_func = function() return self:calendarRulesMenu() end,
            },
            {
                text = "Feriados",
                sub_item_table_func = function() return self:holidayMenu() end,
            },
            {
                text_func = function()
                    local n = #self:hideWords()
                    return n > 0 and string.format("Esconder eventos por palavra (%d)", n) or "Esconder eventos por palavra"
                end,
                keep_menu_open = true,
                help_text = "Eventos cujo título tem uma destas palavras somem do painel e da tela de descanso (ex.: aniversário, folga). A janela \"Ver agenda\" continua mostrando tudo.",
                callback = function(tm) self:editHideWords(tm) end,
            },
            withText(self:toggle("hide_declined"), "Esconder convites recusados", {
                help_text = "Google Agenda: o endereço iCal secreto traz também os convites que você recusou. Com esta opção eles somem da tela e das janelas. O plugin reconhece a sua resposta pelo nome do calendário principal (o seu e-mail); nada é enviado.",
            }),
            {
                text_func = function()
                    return "Calendário de cada evento: " .. (self:getSetting("calendar_marker") == "symbol" and "símbolo" or "nome")
                end,
                help_text = "Com mais de um calendário, cada evento mostra à direita o nome do calendário ou um símbolo (● ◆ ▲ …), que ocupa menos espaço. Com símbolos, a legenda aparece ao lado de AGENDA.",
                sub_item_table = {
                    self:radio("calendar_marker", "name", "Nome do calendário"),
                    self:radio("calendar_marker", "symbol", "Símbolo (● ◆ ▲ …)"),
                },
            },
            withText(self:toggle("rain_reminder"), "Guarda-chuva no lembrete", {
                help_text = "Se um evento com local vai começar e a previsão indica chuva até o fim dele, o lembrete termina com \"leve guarda-chuva\".",
            }),
        },
    }
end

function Dashboard:_menuWeather()
    return {
        text = "Clima",
        sub_item_table = {
            {
                text = "Ver previsão do tempo",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:showWeatherPopup()
                end,
                separator = true,
            },
            withText(self:toggle("show_icons"), "Ícones do clima"),
            {
                text = "Aviso de calor e frio",
                help_text = "Quando a previsão passa dos limites, a linha \"sensação · umidade\" do painel vira um aviso em negrito (\"Calor forte hoje: até 36°\", \"Frio amanhã cedo: 6°\"). Sem aviso de temperatura, mostra UV muito alto (8 ou mais).",
                sub_item_table = {
                    withText(self:toggle("weather_alerts"), "Mostrar avisos", { separator = true }),
                    self:radio("alert_hot", 30, "Calor a partir de 30°"),
                    self:radio("alert_hot", 32, "Calor a partir de 32°"),
                    self:radio("alert_hot", 35, "Calor a partir de 35°"),
                    withText(self:radio("alert_hot", 38, "Calor a partir de 38°"), "Calor a partir de 38°", { separator = true }),
                    self:radio("alert_cold", 5, "Frio a partir de 5°"),
                    self:radio("alert_cold", 8, "Frio a partir de 8°"),
                    self:radio("alert_cold", 10, "Frio a partir de 10°"),
                    self:radio("alert_cold", 12, "Frio a partir de 12°"),
                },
            },
            {
                text_func = function()
                    return "Cidade: " .. (self:getSetting("weather_city") or "não definida")
                end,
                keep_menu_open = true,
                callback = function(tm) self:cityDialog(tm) end,
            },
            {
                text = "Coordenadas manuais…",
                keep_menu_open = true,
                callback = function(tm) self:coordsDialog(tm) end,
            },
            {
                text_func = function() return "Fonte: " .. self:weatherSourceText() end,
                sub_item_table = {
                    self:radio("weather_provider", "auto", "Automática (Pirate Weather se houver chave)"),
                    self:radio("weather_provider", "openmeteo", "Open-Meteo (sem chave)"),
                    self:radio("weather_provider", "pirate", "Pirate Weather"),
                    {
                        text_func = function()
                            if self:getSetting("pirate_key") then return "Chave do Pirate Weather: salva" end
                            local ok, fk = pcall(Weather.keyFromFile, self:icsDir())
                            return (ok and fk) and "Chave do Pirate Weather: no arquivo" or "Chave do Pirate Weather…"
                        end,
                        help_text = "Chave gratuita em pirateweather.net. Também pode ficar na primeira linha de repouso/pirateweather.txt. Se o Pirate Weather falhar, o clima vem do Open-Meteo.",
                        keep_menu_open = true,
                        separator = true,
                        callback = function(tm) self:pirateKeyDialog(tm) end,
                    },
                },
            },
            {
                text = "Atualizar agora",
                keep_menu_open = true,
                enabled_func = function() return self:weatherConfigured() end,
                callback = function()
                    local ok, NetworkMgr = pcall(require, "ui/network/manager")
                    local run = function() self:download(false, false, true) end
                    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(Safe.wrap("com Wi-Fi", run)) else Safe.call("sem Wi-Fi", run) end
                end,
                separator = true,
            },
            {
                text_func = function()
                    local h = self:getSetting("weather_refresh_hours")
                    return h > 0 and string.format("Atualização automática: %d h", h)
                        or "Atualização automática: desligada"
                end,
                keep_menu_open = true,
                callback = function(tm)
                    self:spin(tm, "weather_refresh_hours", "Atualizar clima a cada (horas)", 0, 24, 1,
                        "Só baixa quando o Wi-Fi já está conectado. 0 = desligado.")
                end,
            },
            {
                text_func = function() return string.format("Dias de previsão: %d", self:getSetting("forecast_days")) end,
                keep_menu_open = true,
                callback = function(tm) self:spin(tm, "forecast_days", "Dias de previsão (além de hoje)", 0, 4, 1,
                    "Colunas que não couberem na tela são omitidas.") end,
            },
            withText(self:toggle("weather_graph"), "Gráfico das próximas 12 horas", {
                help_text = "No bloco do clima, um ponto por hora na altura da temperatura e barras da chance de chuva, no lugar dos próximos dias. Sem a previsão por hora, voltam os dias.",
            }),
        },
    }
end

end
