--[[--
Menu do Repouso (Ferramentas › Repouso). Fica fora do main.lua para que
mudanças no menu não mexam no resto do plugin. Usa só métodos do plugin.
]]
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local BookAdvisor = require("repouso_bookadvisor")
local TbrList = require("repouso_tbr")
local Weather = require("repouso_weather")
local Safe = require("repouso_safe")
local Log = require("repouso_log")

local function withText(item, text, extra)
    item.text = text
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

--- Tira da árvore do menu o item com `field == value` e devolve o item.
local function takeItem(items, field, value, depth)
    depth = depth or 0
    if depth > 8 or type(items) ~= "table" then return nil end
    for i, it in ipairs(items) do
        if type(it) == "table" then
            if it[field] == value then
                table.remove(items, i)
                it.separator = nil
                return it
            end
            local sub = takeItem(it.sub_item_table, field, value, depth + 1)
            if sub then return sub end
        end
    end
end

return function(Dashboard)

--- 5.0: o essencial na frente (abrir, ver, configuração guiada, tela de
--- descanso, economia de bateria, modo viagem, tema) e o resto em Avançado.
--- As opções de notícias saem de "Ver agora" para Avançado › Notícias.
function Dashboard.organizeMenu(self, list)
    local by = {}
    for _, it in ipairs(list) do
        local key = type(it) == "table" and it.text
        if key then by[key] = it end
    end
    local view = by["Ver agora"]
    local news = {}
    if view and view.sub_item_table then
        local keep = {}
        for _, it in ipairs(view.sub_item_table) do
            if it.repouso_news then news[#news + 1] = it else keep[#keep + 1] = it end
        end
        view.sub_item_table = keep
    end
    local essentials = {}
    -- saem do lugar antigo (Tela de descanso, Painel) e vêm para a frente
    local ss = takeItem(list, "repouso_essential", "screensaver")
    if ss then essentials[#essentials + 1] = ss end
    local bat = takeItem(list, "repouso_essential", "battery")
    if bat then essentials[#essentials + 1] = bat end
    if by["Modo viagem"] then
        local mv = by["Modo viagem"]
        mv.separator = nil
        essentials[#essentials + 1] = mv
    end
    essentials[#essentials + 1] = {
        text_func = function()
            local names = { auto = "seguir o modo noturno", light = "claro", dark = "escuro", sun = "pôr do sol", night_hours = "horário fixo" }
            return "Tema: " .. (names[self:getSetting("theme")] or "seguir o modo noturno")
        end,
        help_text = "Claro, escuro ou automático. Mais opções (horário do tema escuro) em Avançado › Tela e aparência › Aparência.",
        sub_item_table = {
            self:radio("theme", "auto", "Seguir o modo noturno"),
            self:radio("theme", "light", "Sempre claro"),
            self:radio("theme", "dark", "Sempre escuro"),
            self:radio("theme", "sun", "Escuro do pôr ao nascer do sol"),
            self:radio("theme", "night_hours", "Escuro em horário fixo"),
        },
        separator = true,
    }
    local advanced = {}
    for _, name in ipairs({ "Agenda e tarefas", "Clima", "Livros e leitura" }) do
        if by[name] then advanced[#advanced + 1] = by[name] end
    end
    if #news > 0 then
        advanced[#advanced + 1] = { text = "Notícias", help_text = "Por quanto tempo guardar, texto completo, letra e espaço da leitura, e a pasta das notícias salvas.", sub_item_table = news }
    end
    if by["Tela e aparência"] then
        by["Tela e aparência"].separator = nil
        advanced[#advanced + 1] = by["Tela e aparência"]
    end
    local out = {}
    local used = { ["Ver agora"] = true, ["Modo viagem"] = true, ["Agenda e tarefas"] = true, ["Clima"] = true,
        ["Livros e leitura"] = true, ["Tela e aparência"] = true, ["Abrir o painel"] = true,
        ["Configuração guiada…"] = true, ["Atualização e ajuda"] = true }
    if by["Abrir o painel"] then out[#out + 1] = by["Abrir o painel"] end
    if view then out[#out + 1] = view end
    if by["Configuração guiada…"] then
        by["Configuração guiada…"].separator = true
        out[#out + 1] = by["Configuração guiada…"]
    end
    for _, it in ipairs(essentials) do out[#out + 1] = it end
    out[#out + 1] = { text = "Avançado", help_text = "Agenda e tarefas, clima, livros, notícias, tela e aparência.", sub_item_table = advanced }
    -- o que não foi reconhecido (versões futuras) continua no menu
    for _, it in ipairs(list) do
        if type(it) == "table" and not used[it.text or ""] then out[#out + 1] = it end
    end
    if by["Atualização e ajuda"] then out[#out + 1] = by["Atualização e ajuda"] end
    return out
end

function Dashboard:addToMainMenu(menu_items)
    menu_items.repouso = {
        text = "Repouso (dashboard)",
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = "Abrir o painel",
                callback = function(touchmenu)
                    if touchmenu then touchmenu:closeMenu() end
                    self:showStandby()
                end,
            },
            {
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
                },
            },
            withText(self:toggle("travel_mode"), "Modo viagem", {
                help_text = "Sem clima e sem downloads automáticos (calendários, tarefas, atualização do plugin): a tela mostra relógio, agenda e livros com o que já está guardado, e a bateria dura mais longe do Wi-Fi. Um toque longo no painel ainda atualiza tudo.",
                separator = true,
            }),
            {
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
                            withText(self:toggle("side_tasks"), "Tarefas de hoje ao lado do clima", {
                                help_text = "Na sobra embaixo do relógio, ao lado do clima, as tarefas de hoje do Mindwtr pelo nome (foco, para hoje e próximas). Toque numa para abrir e marcar como feita.",
                            }),
                            withText(self:toggle("show_week_strip"), "Faixa da semana sob a data", {
                                help_text = "No painel, os próximos 7 dias com um ponto nos dias que têm evento. Toque para abrir a agenda.",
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
                            withText(self:toggle("mindwtr_today_line"), "Mostrar no resumo de hoje", {
                                help_text = "Acrescenta \"2 tarefas para hoje\" (foco e prazos de hoje) à linha sob a data.",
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
            },
            {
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
                    withText(self:toggle("show_weather"), "Mostrar clima"),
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
            },
            {
                text = "Livros e leitura",
                sub_item_table = {
                    {
                        text = "Próximas leituras",
                        sub_item_table = {
                            {
                                text_func = function()
                                    local n = 0
                                    for _ in pairs(self:getSetting("never_suggest") or {}) do n = n + 1 end
                                    return n > 0 and string.format("Voltar a sugerir os %d livro(s) marcados \"Nunca\"", n)
                                        or "Nenhum livro marcado \"Nunca\""
                                end,
                                help_text = "No painel, toque longo numa capa abre os detalhes do livro, com \"Hoje não\" e \"Nunca\".",
                                enabled_func = function() return next(self:getSetting("never_suggest") or {}) ~= nil end,
                                keep_menu_open = true,
                                callback = function(tm) self:clearNeverSuggest(); if tm then tm:updateItems() end end,
                                separator = true,
                            },
                            {
                                text_func = function() return string.format("Quantidade: %d", self:getSetting("book_count")) end,
                                keep_menu_open = true,
                                callback = function(tm) self:spin(tm, "book_count", "Sugestões de livros", 1, 5) end,
                            },
                            {
                                text = "Fonte das próximas leituras",
                                sub_item_table = {
                                    self:radio("next_source", "auto", "Lista \"Quero ler\" + sugestões"),
                                    self:radio("next_source", "tbr", "Só a lista \"Quero ler\""),
                                    withText(self:radio("next_source", "algo", "Só sugestões automáticas"),
                                        "Só sugestões automáticas", { separator = true }),
                                    {
                                        text_func = function()
                                            local files, label = TbrList.get(self:getSetting("tbr_collection"))
                                            if not label then return "Lista \"Quero ler\": não encontrada" end
                                            return string.format("Lista: %s (%d)", label, #files)
                                        end,
                                        keep_menu_open = true,
                                        callback = function()
                                            local files, label = TbrList.get(self:getSetting("tbr_collection"))
                                            local text
                                            if label then
                                                local names = {}
                                                for i, f in ipairs(files) do
                                                    if i > 8 then table.insert(names, "…") break end
                                                    table.insert(names, (f:match("([^/]+)$") or f))
                                                end
                                                text = label .. "\n\n" .. table.concat(names, "\n")
                                            else
                                                text = "Nenhuma lista \"Quero ler\" encontrada.\n\n"
                                                    .. "Crie uma coleção chamada \"Quero ler\" (ou \"To Be Read\") "
                                                    .. "ou escolha uma coleção abaixo."
                                            end
                                            UIManager:show(InfoMessage:new{ text = text })
                                        end,
                                    },
                                    {
                                        text = "Escolher coleção…",
                                        sub_item_table_func = function()
                                            local items = {
                                                {
                                                    text = "Detectar automaticamente (SimpleUI)",
                                                    radio = true,
                                                    checked_func = function() return self:getSetting("tbr_collection") == nil end,
                                                    callback = function()
                                                        self:setSetting("tbr_collection", nil)
                                                        BookAdvisor.invalidate()
                                                    end,
                                                    separator = true,
                                                },
                                            }
                                            for _, name in ipairs(TbrList.collectionNames()) do
                                                table.insert(items, {
                                                    text = name == "favorites" and "Favoritos" or name,
                                                    radio = true,
                                                    checked_func = function() return self:getSetting("tbr_collection") == name end,
                                                    callback = function()
                                                        self:setSetting("tbr_collection", name)
                                                        BookAdvisor.invalidate()
                                                    end,
                                                })
                                            end
                                            return items
                                        end,
                                    },
                                },
                            },
                            withText(self:toggle("show_current"), "Mostrar livro atual (Lendo agora)", {
                                help_text = "Mostra o livro aberto, ou o último em leitura, com a barra de progresso.",
                            }),
                            withText(self:toggle("show_covers"), "Mostrar capas", {
                                help_text = "Usa o cache do Navegador de capas (o mesmo do SimpleUI). Livros sem capa no cache aparecem com o título.",
                            }),
                            {
                                text_func = function() return "Pasta de livros: " .. self:booksDir() end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    local PathChooser = require("ui/widget/pathchooser")
                                    UIManager:show(PathChooser:new{
                                        select_directory = true,
                                        select_file = false,
                                        path = self:booksDir(),
                                        onConfirm = function(path)
                                            self:setSetting("books_dir", path)
                                            BookAdvisor.invalidate()
                                            if tm then tm:updateItems() end
                                        end,
                                    })
                                end,
                            },
                            {
                                text = "Usar a pasta inicial do KOReader",
                                enabled_func = function() return self:getSetting("books_dir") ~= nil end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:setSetting("books_dir", nil)
                                    BookAdvisor.invalidate()
                                    if tm then tm:updateItems() end
                                end,
                            },
                            {
                                text = "Recalcular sugestões",
                                keep_menu_open = true,
                                callback = function()
                                    BookAdvisor.invalidate()
                                    UIManager:show(InfoMessage:new{ text = "Sugestões serão recalculadas.", timeout = 2 })
                                end,
                            },
                        },
                    },
                    {
                    text_func = function()
                        if not self:getSetting("focus_mode") then return "Modo foco de leitura: desligado" end
                        local from, to = tonumber(self:getSetting("focus_from")) or 20, tonumber(self:getSetting("focus_to")) or 23
                        if from == to then return string.format("Modo foco de leitura: início e fim às %02d h (sem efeito)", from) end
                        return string.format("Modo foco de leitura: %02d h às %02d h", from, to)
                    end,
                    help_text = "No horário escolhido, a tela mostra só o relógio, o clima e os livros: sem agenda e sem tarefas. No alto aparece \"Hora de ler\".",
                    sub_item_table = {
                        withText(self:toggle("focus_mode"), "Ligado", { separator = true }),
                        self:radio("focus_from", 19, "Começa às 19 h"),
                        self:radio("focus_from", 20, "Começa às 20 h"),
                        self:radio("focus_from", 21, "Começa às 21 h"),
                        withText(self:radio("focus_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                        self:radio("focus_to", 22, "Termina às 22 h"),
                        self:radio("focus_to", 23, "Termina às 23 h"),
                        self:radio("focus_to", 0, "Termina à meia-noite"),
                        self:radio("focus_to", 1, "Termina à 1 h"),
                    },
                },
                },
            },
            {
                text = "Tela e aparência",
                sub_item_table = {
                    {
                        text = "Seções e widgets",
                        sub_item_table = {
                            self:sectionsMenu("standby", "O que aparece no painel"),
                            self:sectionsMenu("screensaver", "O que aparece na tela de descanso", { separator = true }),
                            withText(self:toggle("show_agenda"), "Agenda"),
                            withText(self:toggle("show_books"), "Livros (Lendo agora e próximas)"),
                            withText(self:toggle("show_quote"), "Trecho grifado do dia", {
                                help_text = "Um grifo por dia, escolhido entre os livros do histórico. No painel, toque no trecho para ver outro (vale até a meia-noite).",
                            }),
                            {
                                text_func = function()
                                    return "Grifo do dia vem de: " .. (self:getSetting("quote_source") == "current" and "livro atual" or "livros recentes")
                                end,
                                help_text = "Livros recentes: os grifos dos últimos livros abertos. Livro atual: só os do último livro aberto (sem grifos nele, usa os recentes). Vale para o trecho do painel e para a tela de descanso Grifo do dia.",
                                sub_item_table = {
                                    self:radio("quote_source", "recent", "Livros recentes"),
                                    self:radio("quote_source", "current", "Só o livro atual"),
                                },
                            },
                            withText(self:toggle("show_stats"), "Estatísticas de leitura", {
                                help_text = "Tempo lido hoje, dias seguidos de leitura e tempo restante do livro atual. Usa o banco do plugin Estatísticas do KOReader.",
                            }),
                            {
                                text_func = function()
                                    local g = tonumber(self:getSetting("daily_goal_min")) or 0
                                    return g > 0 and string.format("Meta diária de leitura: %d min", g) or "Meta diária de leitura: desligada"
                                end,
                                sub_item_table = {
                                    self:radio("daily_goal_min", 0, "Desligada"),
                                    self:radio("daily_goal_min", 15, "15 min"),
                                    self:radio("daily_goal_min", 30, "30 min"),
                                    self:radio("daily_goal_min", 45, "45 min"),
                                    self:radio("daily_goal_min", 60, "1 hora"),
                                },
                            },
                            {
                                text_func = function()
                                    local g = tonumber(self:getSetting("year_goal")) or 0
                                    if g > 0 then return string.format("Meta do ano: %d livros", g) end
                                    local ri, src = self:effectiveYearGoal(os.date("*t").year)
                                    if ri and src == "ri" then return string.format("Meta do ano: %d livros (Reading Insights)", ri) end
                                    return "Meta do ano: desligada"
                                end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:spin(tm, "year_goal", "Livros por ano", 0, 200, 1,
                                        "Conta os livros marcados como terminados neste ano (abertos neste ano). 0 = desligada (ou a meta do Reading Insights, se ele estiver instalado e com meta).")
                                    Dashboard._year_cache = nil
                                end,
                            },
                            withText(self:toggle("reading_insights"), "Usar o Reading Insights", {
                                help_text = "Se o plugin Reading Insights estiver instalado: tocar nos cartões de leitura abre a janela dele, a meta do ano vem dele quando a do Repouso está em 0, e a contagem de livros terminados é a mesma que ele mostra. Só leitura: o Repouso não muda nada no Reading Insights. Sem ele, nada muda.",
                            }),
                            withText(self:toggle("reading_cards"), "Cartões de leitura no painel", {
                                help_text = "Sob o relógio do painel, três cartões: Hoje (tempo e páginas lidas), Média diária (últimos 7 dias) e Sequência (dias seguidos, com um ponto por dia da semana). Toque num cartão para ver a leitura da semana. Precisa das estatísticas de leitura ligadas.",
                                enabled_func = function() return self:getSetting("show_stats") end,
                            }),
                            withText(self:toggle("week_bars"), "Semana de leitura em barras", {
                                help_text = "Na página Semana do painel, embaixo dos dias: os minutos lidos em cada um dos últimos 7 dias, em barras, com o total e a média. Toque nas barras para ver a leitura da semana. Precisa das estatísticas de leitura ligadas.",
                                enabled_func = function() return self:getSetting("show_stats") end,
                            }),
                            withText(self:toggle("show_pace"), "Previsão de término do livro", {
                                help_text = "No livro atual: em quantos dias você termina, pela média de leitura das últimas duas semanas.",
                            }),
                            withText(self:toggle("show_calendar_tags"), "Etiqueta do calendário nos eventos", {
                                help_text = "Com mais de um calendário, mostra de qual veio cada evento. O nome vem do comentário acima da URL no calendarios.txt (ex.: # Trabalho) ou do próprio calendário.",
                                separator = true,
                            }),
                            self:radio("section_order", "agenda", "Ordem: agenda em cima"),
                            withText(self:radio("section_order", "books", "Ordem: livros em cima"), "Ordem: livros em cima", { separator = true }),
                            withText(self:toggle("tap_actions"), "Toques na tela", {
                                help_text = "Vale para o painel e para a tela de descanso: tocar num livro abre o livro; na agenda ou no clima abre a janela correspondente; em outro lugar fecha.",
                            }),
                        },
                    },
                    {
                        text = "Aparência",
                        sub_item_table = {
                            {
                                text = "Rodapé (abas e \"Bloqueado\")",
                                help_text = "Vale para todas as telas: Hoje, Semana, Tarefas e a tela de descanso. Suba o rodapé se ele ficar perto demais da borda, e ajuste o espaço entre o conteúdo e o rodapé.",
                                sub_item_table = {
                                    self:radio("footer_lift", 0, "Altura: na margem (padrão)"),
                                    self:radio("footer_lift", 1, "Altura: um pouco acima"),
                                    self:radio("footer_lift", 2, "Altura: acima"),
                                    self:radio("footer_lift", 3, "Altura: bem acima"),
                                    self:radio("footer_lift", 5, "Altura: máxima"),
                                    self:radio("footer_gap", 0, "Espaço acima: pequeno"),
                                    self:radio("footer_gap", 1, "Espaço acima: médio (padrão)"),
                                    self:radio("footer_gap", 2, "Espaço acima: grande"),
                                },
                            },
                            self:radio("theme", "auto", "Tema: seguir o modo noturno"),
                            self:radio("theme", "light", "Tema: sempre claro"),
                            self:radio("theme", "dark", "Tema: sempre escuro"),
                            withText(self:radio("theme", "sun", "Tema: escuro do pôr ao nascer do sol"), "Tema: escuro do pôr ao nascer do sol", {
                                help_text = "Usa os horários do sol da previsão do tempo (precisa da cidade em Clima). Sem previsão, escurece das 18h às 6h.",
                            }),
                            withText(self:radio("theme", "night_hours", "Tema: escuro em horário fixo"), "Tema: escuro em horário fixo", {
                                help_text = "Escuro entre o início e o fim escolhidos abaixo.",
                            }),
                            {
                                text_func = function()
                                    return string.format("Horário escuro: %02d h às %02d h",
                                        tonumber(self:getSetting("night_from")) or 21, tonumber(self:getSetting("night_to")) or 7)
                                end,
                                enabled_func = function() return self:getSetting("theme") == "night_hours" end,
                                separator = true,
                                sub_item_table = {
                                    self:radio("night_from", 19, "Começa às 19 h"),
                                    self:radio("night_from", 20, "Começa às 20 h"),
                                    self:radio("night_from", 21, "Começa às 21 h"),
                                    withText(self:radio("night_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                                    self:radio("night_to", 6, "Termina às 6 h"),
                                    self:radio("night_to", 7, "Termina às 7 h"),
                                    self:radio("night_to", 8, "Termina às 8 h"),
                                },
                            },
                            self:radio("clock_size", "small", "Relógio pequeno"),
                            self:radio("clock_size", "medium", "Relógio médio"),
                            withText(self:radio("clock_size", "large", "Relógio grande"), "Relógio grande", { separator = true }),
                            withText(self:toggle("clock_bold"), "Relógio em negrito"),
                            withText(self:toggle("show_battery"), "Mostrar bateria", { separator = true }),
                            {
                                text_func = function()
                                    local v = self:getSetting("font_size")
                                    return "Tamanho da letra: " .. (v == "small" and "pequena" or v == "large" and "grande" or "média")
                                end,
                                help_text = "Muda o tamanho de todos os textos do painel e da tela de descanso (o relógio acompanha).",
                                sub_item_table = {
                                    self:radio("font_size", "small", "Pequena"),
                                    self:radio("font_size", "medium", "Média"),
                                    self:radio("font_size", "large", "Grande"),
                                },
                            },
                            {
                                text_func = function()
                                    local v = self:getSetting("language")
                                    return "Idioma / Language: " .. (v == "pt" and "português" or v == "en" and "English" or v == "es" and "español" or "o do KOReader")
                                end,
                                help_text = "As telas, as janelas e os principais itens do menu em português, inglês ou espanhol. As explicações longas do menu continuam em português.",
                                sub_item_table = (function()
                                    local items = {}
                                    for _, it in ipairs({ { "auto", "O do KOReader / KOReader's" }, { "pt", "Português" }, { "en", "English" }, { "es", "Español" } }) do
                                        local item = self:radio("language", it[1], it[2])
                                        local base = item.callback
                                        item.callback = function()
                                            base()
                                            pcall(Dashboard.applyLanguage)
                                        end
                                        items[#items + 1] = item
                                    end
                                    return items
                                end)(),
                            },
                        },
                    },
                    {
                        text = "Tela de descanso",
                        help_text = "A tela que aparece quando o Kindle bloqueia. As seções ficam em Seções e widgets › O que aparece na tela de descanso.",
                        sub_item_table = {
                            withText(self:toggle("screensaver_enabled"), "Usar como tela de descanso", {
                                repouso_essential = "screensaver",
                                help_text = "Quando o Kindle bloqueia, mostra a tela de descanso do Repouso no lugar da imagem do KOReader. Desligado, volta a imagem do KOReader.",
                                separator = true,
                            }),
                            {
                                text_func = function()
                                    local v = self:getSetting("lock_template")
                                    return "Modelo: " .. (v == "cover" and "capa" or v == "minimal" and "mínima" or v == "quote" and "grifo do dia" or "completa")
                                        .. (self:getSetting("lock_template_by_time") and " (muda conforme a hora)" or "")
                                end,
                                help_text = "Completa: tudo o que você escolheu em Seções e widgets. Capa: o livro em leitura em tamanho grande, com o progresso e a data. Mínima: só a data, a hora do bloqueio, o próximo compromisso e a bateria (a mais rápida). Grifo do dia: um trecho que você grifou, em letra grande, com a data e o livro (sem grifos ainda, mostra a mínima).",
                                sub_item_table = {
                                    self:radio("lock_template", "full", "Completa"),
                                    self:radio("lock_template", "cover", "Capa do livro"),
                                    self:radio("lock_template", "minimal", "Mínima"),
                                    withText(self:radio("lock_template", "quote", "Grifo do dia"), "Grifo do dia", { separator = true }),
                                    withText(self:toggle("lock_template_by_time"), "Mudar o modelo conforme a hora", {
                                        help_text = "Escolha um modelo para cada parte do dia (por exemplo, Grifo do dia à noite e Completa de manhã). A parte sem escolha usa o modelo de cima.",
                                    }),
                                    {
                                        text_func = function()
                                            return self:usingSuggestedLock() and "Usar a combinação sugerida ✓" or "Usar a combinação sugerida"
                                        end,
                                        help_text = "Madrugada: Mínima (o bloqueio mais rápido, ninguém está olhando). Manhã e tarde: Completa (agenda, tarefas e clima do dia). Noite: Grifo do dia (mais calmo antes de dormir). Liga a mudança por horário. Dá para desfazer no item de baixo.",
                                        keep_menu_open = true,
                                        callback = function(touchmenu)
                                            local changed = self:applySuggestedLock()
                                            UIManager:show(InfoMessage:new{ timeout = 4, text = changed
                                                and "Pronto: madrugada Mínima, manhã e tarde Completa, noite Grifo do dia."
                                                or "A combinação sugerida já está em uso." })
                                            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
                                        end,
                                    },
                                    {
                                        text = "Desfazer a combinação sugerida",
                                        enabled_func = function() return type(self:getSetting("lock_tpl_undo")) == "table" end,
                                        keep_menu_open = true,
                                        callback = function(touchmenu)
                                            if self:undoSuggestedLock() then
                                                UIManager:show(InfoMessage:new{ timeout = 3, text = "Os modelos voltaram a ser os de antes." })
                                            end
                                            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
                                        end,
                                    },
                                    (function()
                                        local names = { full = "completa", cover = "capa", minimal = "mínima", quote = "grifo do dia" }
                                        local items = {}
                                        for _, band in ipairs(Dashboard.LOCK_BANDS) do
                                            local key = "lock_tpl_" .. band.key
                                            items[#items + 1] = {
                                                text_func = function()
                                                    return band.name .. ": " .. (names[self:getSetting(key)] or "a de cima")
                                                end,
                                                enabled_func = function() return self:getSetting("lock_template_by_time") and true or false end,
                                                sub_item_table = {
                                                    self:radio(key, nil, "A de cima"),
                                                    self:radio(key, "full", "Completa"),
                                                    self:radio(key, "cover", "Capa do livro"),
                                                    self:radio(key, "minimal", "Mínima"),
                                                    self:radio(key, "quote", "Grifo do dia"),
                                                },
                                            }
                                        end
                                        return {
                                            text = "Modelo por horário",
                                            enabled_func = function() return self:getSetting("lock_template_by_time") and true or false end,
                                            sub_item_table = items,
                                        }
                                    end)(),
                                },
                            },
                            {
                                text_func = function()
                                    local v = self:getSetting("locked_clock")
                                    return "Hora na tela de descanso: " .. (v == "clock" and "relógio" or v == "none" and "sem hora" or "bloqueado às")
                                end,
                                help_text = "Com o Kindle bloqueado, o aparelho dorme e a tela não muda: um relógio grande ficaria parado na hora do bloqueio. \"Bloqueado às\" mostra a data em destaque e \"bloqueado às 21:47\" numa linha discreta. No painel o relógio continua andando.",
                                sub_item_table = {
                                    self:radio("locked_clock", "lock", "Data e \"bloqueado às 21:47\" (recomendado)"),
                                    self:radio("locked_clock", "none", "Só a data"),
                                    self:radio("locked_clock", "clock", "Relógio grande (fica parado)"),
                                },
                            },
                            withText(self:toggle("show_week_goal"), "Meta da semana", {
                                help_text = "Com a meta diária ligada, \"Semana: 3 h 10 de 3 h 30\" com uma barrinha (últimos 7 dias contra 7 vezes a meta). De início só na tela de descanso; escolha onde em Seções e widgets.",
                                separator = true,
                            }),
                            self:radio("lock_section_order", "same", "Ordem: igual à do painel"),
                            self:radio("lock_section_order", "agenda", "Ordem: agenda em cima"),
                            withText(self:radio("lock_section_order", "books", "Ordem: livros em cima"), "Ordem: livros em cima", { separator = true }),
                            withText(self:toggle("lock_by_time"), "À noite, só livro e leitura", {
                                help_text = "No horário escolhido abaixo, a tela de descanso esconde clima, agenda, faixa da semana e tarefas: fica o livro, as estatísticas, a meta e o trecho do dia. De dia, tudo o que você escolheu.",
                            }),
                            {
                                text_func = function()
                                    return string.format("Noite: das %d h às %d h", tonumber(self:getSetting("lock_night_from")) or 21, tonumber(self:getSetting("lock_night_to")) or 6)
                                end,
                                enabled_func = function() return self:getSetting("lock_by_time") and true or false end,
                                sub_item_table = {
                                    self:radio("lock_night_from", 19, "Começa às 19 h"),
                                    self:radio("lock_night_from", 20, "Começa às 20 h"),
                                    self:radio("lock_night_from", 21, "Começa às 21 h"),
                                    withText(self:radio("lock_night_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                                    self:radio("lock_night_to", 5, "Termina às 5 h"),
                                    self:radio("lock_night_to", 6, "Termina às 6 h"),
                                    self:radio("lock_night_to", 7, "Termina às 7 h"),
                                },
                            },
                            withText(self:toggle("show_tomorrow"), "À noite, o primeiro compromisso", {
                                enabled_func = function() return self:getSetting("lock_by_time") and true or false end,
                                help_text = "Com \"À noite, só livro e leitura\", uma linha discreta: \"Amanhã: 08:00 Reunião\" (depois da meia-noite, \"Hoje: …\").",
                                separator = true,
                            }),
                            withText(self:toggle("show_battery_days"), "Bateria em dias", {
                                help_text = "Ao lado da bateria, \"~12 dias\": quanto ela ainda dura, pelo ritmo desde a última recarga. Aparece depois de 12 horas fora da tomada.",
                            }),
                            withText(self:toggle("lock_hint"), "Rodapé \"Bloqueado\"", {
                                help_text = "Embaixo da tela de descanso, um cadeado e como voltar (botão de ligar, toque ou gesto, conforme a configuração do KOReader). Separa à primeira vista a tela de descanso do painel, que tem as abas no mesmo lugar.",
                            }),
                        },
                    },
                    {
                        text = "Painel",
                        sub_item_table = {
                            self:radio("keep_awake", "never", "Deixar suspender normalmente"),
                            self:radio("keep_awake", "charging", "Manter acordado só carregando"),
                            withText(self:radio("keep_awake", "always", "Manter sempre acordado"), "Manter sempre acordado", { separator = true }),
                            withText(self:toggle("panel_pages"), "Páginas: Hoje, Semana, Tarefas", {
                                help_text = "Deslize o dedo para os lados no painel para trocar de página, ou toque nos nomes embaixo. Desligado, o painel tem só a página de hoje.",
                            }),
                            withText(self:toggle("morning_summary"), "Resumo da manhã", {
                                help_text = "A primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra por cima os eventos, as tarefas e o tempo de hoje em letras grandes. Toque para fechar.",
                            }),
                            withText(self:toggle("show_lock_time"), "Tempo do bloqueio no canto", {
                                help_text = "Mostra no canto de cima quanto a última tela de bloqueio levou para aparecer. Se passar de 2 segundos, o aviso aparece mesmo desligado (toque nele para ver o diagnóstico).",
                            }),
                            {
                                repouso_essential = "battery",
                                text_func = function()
                                    local m = self:getSetting("battery_saver")
                                    local label = m == "on" and "ligada" or m == "off" and "desligada"
                                        or string.format("automática (até %d%%)", tonumber(self:getSetting("battery_saver_below")) or 20)
                                    return "Economia de bateria: " .. label
                                end,
                                help_text = "Com o painel aberto: o relógio avança de 5 em 5 minutos, o refresh completo (que pisca) acontece no máximo a cada hora, nada é baixado em segundo plano, \"Manter sempre acordado\" só vale na tomada e o Wi-Fi que o Repouso ligou para baixar é desligado depois. Automática: liga sozinha fora da tomada com pouca bateria.",
                                sub_item_table = {
                                    {
                                        text = "Ver consumo da bateria",
                                        separator = true,
                                        callback = function(tm)
                                            if tm then tm:closeMenu() end
                                            require("repouso_panels").showBattery(self)
                                        end,
                                    },
                                    self:radio("battery_saver", "off", "Desligada"),
                                    self:radio("battery_saver", "auto", "Automática (fora da tomada, pouca bateria)"),
                                    withText(self:radio("battery_saver", "on", "Sempre ligada"), "Sempre ligada", { separator = true }),
                                    {
                                        text_func = function()
                                            return string.format("Automática a partir de: %d%%", tonumber(self:getSetting("battery_saver_below")) or 20)
                                        end,
                                        enabled_func = function() return self:getSetting("battery_saver") == "auto" end,
                                        keep_menu_open = true,
                                        callback = function(tm)
                                            self:spin(tm, "battery_saver_below", "Economia automática (%)", 5, 80, 5,
                                                "Fora da tomada, com a bateria nesse nível ou abaixo, a economia liga sozinha.")
                                        end,
                                    },
                                },
                            },
                            withText(self:toggle("partial_clock"), "Atualizar só o relógio a cada minuto", {
                                help_text = "Quando só os números da hora mudam, o e-ink atualiza apenas a faixa do relógio: menos piscadas e menos bateria. Agenda, clima e livros novos redesenham a tela toda.",
                            }),
                            {
                                text_func = function()
                                    local n = self:getSetting("full_refresh_every")
                                    return n > 0 and string.format("Refresh completo a cada %d min", n)
                                        or "Refresh completo: desligado"
                                end,
                                keep_menu_open = true,
                                callback = function(tm)
                                    self:spin(tm, "full_refresh_every", "Refresh completo (minutos)", 0, 120, 1,
                                        "Limpa o efeito fantasma do e-ink. 0 = nunca.")
                                end,
                            },
                        },
                    },
                },
                separator = true,
            },
            {
                text = "Configuração guiada…",
                help_text = "Cidade, calendários, tarefas do Mindwtr e fonte do clima, um passo de cada vez.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:startWizard()
                end,
            },
            {
                text = "Atualização e ajuda",
                sub_item_table = {
                    {
                        text_func = function()
                            local v = self:pendingUpdate()
                            return v and string.format("Atualizar plugin (%s disponível)", v) or "Atualizar plugin"
                        end,
                        sub_item_table = {
                            {
                                text_func = function()
                                    local v = self:pendingUpdate()
                                    return v and string.format("Instalar versão %s agora", v) or "Procurar atualização agora"
                                end,
                                callback = function(tm)
                                    if tm then tm:closeMenu() end
                                    if self:pendingUpdate() then self:installUpdate() else self:checkUpdate(true) end
                                end,
                            },
                            {
                                text_func = function()
                                    local ok, v = pcall(require("repouso_updater").backupVersion)
                                    return (ok and v) and string.format("Voltar à versão anterior (%s)", v) or "Voltar à versão anterior"
                                end,
                                help_text = "A cada atualização, o Repouso guarda a versão que estava instalada. Se a nova der problema, volte a ela aqui, sem internet. Configurações, calendários e notícias salvas não mudam.",
                                enabled_func = function()
                                    local ok, v = pcall(require("repouso_updater").backupVersion)
                                    return ok and v ~= nil
                                end,
                                callback = function(tm)
                                    if tm then tm:closeMenu() end
                                    self:restorePrevious()
                                end,
                            },
                            withText(self:toggle("auto_restart"), "Reiniciar sozinho depois de atualizar", {
                                help_text = "Se a atualização terminar com o painel aberto, o KOReader reinicia sozinho em 60 segundos (toque em Depois para cancelar). Com um livro aberto, só pergunta.",
                            }),
                            withText(self:toggle("update_check"), "Avisar quando houver nova versão", {
                                help_text = "Uma vez por dia, com o Wi-Fi já conectado, o plugin verifica se há versão nova no GitHub e mostra um aviso com o botão Atualizar.",
                            }),
                            {
                                text_func = function()
                                    local last = self:getSetting("last_update_check")
                                    return string.format("Instalada: %s%s", self:installedVersion(),
                                        last and (" · verificado " .. os.date("%d-%m-%Y %H:%M", last)) or "")
                                end,
                                enabled_func = function() return false end,
                                callback = function() end,
                            },
                        },
                    },
                    {
                        text = "Novidades desta versão",
                        keep_menu_open = true,
                        callback = function() self:showNews() end,
                        separator = true,
                    },
                    {
                        text = "Pré-visualizar tela de descanso",
                        callback = function(touchmenu)
                            if touchmenu then touchmenu:closeMenu() end
                            local ok, err = pcall(function()
                                local DashboardScreen = require("repouso_screen")
                                self.standby_screen = DashboardScreen:new{ plugin = self, mode = "screensaver", static = true }
                                UIManager:show(self.standby_screen, "full")
                            end)
                            if not ok then
                                UIManager:show(InfoMessage:new{ text = "Erro ao montar a tela:\n\n" .. tostring(err) })
                            end
                        end,
                    },
                    {
                        text = "Testar configuração",
                        keep_menu_open = true,
                        help_text = "Liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima, dizendo o que funciona (✓) e o que precisa de ajuste (✗). Não muda os dados da tela.",
                        callback = function() self:testSetupInteractive() end,
                    },
                    {
                        text = "Registro do Repouso",
                        keep_menu_open = true,
                        help_text = "Últimos eventos do plugin (início, bloqueios, atualizações e erros). Fica em koreader/repouso/.cache/repouso.log: mande esse arquivo junto com o crash.log se algo der errado.",
                        callback = function() self:showLog() end,
                    },
                    {
                        text = "Salvar relatório para enviar",
                        keep_menu_open = true,
                        help_text = "Grava versão, aparelho, memória, configurações, diagnóstico e registro em koreader/repouso/repouso-relatorio.txt. Endereços de calendário e do WebDAV aparecem só com o nome do servidor; senhas e a cidade não entram.",
                        callback = function() self:saveReport() end,
                    },
                    {
                        text = "Testes e diagnóstico",
                        help_text = "Para quando a tela de descanso demora ou não aparece: diagnóstico, medições e modo seguro.",
                        sub_item_table = {
                        {
                            text = "Diagnóstico da tela de descanso",
                            keep_menu_open = true,
                            callback = function()
                                Dashboard.patchScreensaver()
                                UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
                            end,
                        },
                        {
                            text = "Testar a velocidade do bloqueio",
                            keep_menu_open = true,
                            help_text = "Monta a tela de descanso fora da tela e mostra quanto tempo cada etapa levou, sem bloquear o aparelho.",
                            callback = function() self:lockTestInteractive() end,
                        },
                        {
                            text = "Medir o desempenho (10 vezes)",
                            keep_menu_open = true,
                            help_text = "Monta a tela de descanso 10 vezes com os seus dados reais e mostra a média, o melhor e o pior caso e a memória livre. Leva alguns segundos; nada muda na tela.",
                            callback = function() self:lockBenchmarkInteractive() end,
                        },
                        {
                            text = "Pausar a tela do Repouso até reiniciar o KOReader",
                            checked_func = function() return Dashboard.paused_session and true or false end,
                            help_text = "Para descobrir se um fechamento do KOReader vem do Repouso: enquanto pausada, o Kindle bloqueia com a tela de descanso do próprio KOReader (ou de outro plugin). Volta sozinha ao reiniciar o KOReader. Se o KOReader continuar fechando com ela pausada, a causa está em outro lugar (outro plugin ou o livro aberto).",
                            callback = function()
                                Dashboard.paused_session = not Dashboard.paused_session or nil
                                Log.add("info", Dashboard.paused_session and "tela do Repouso pausada até reiniciar o KOReader"
                                    or "tela do Repouso de volta")
                            end,
                        },
                        {
                            text_func = function()
                                local s = self:getSetting("safe_screensaver")
                                return s and ("Modo seguro da tela de descanso (parou em: " .. tostring(s) .. ")")
                                    or "Modo seguro da tela de descanso"
                            end,
                            checked_func = function() return self:getSetting("safe_screensaver") and true or false end,
                            help_text = "Mostra a tela de descanso sem ícones e sem capas. Liga sozinho se o aparelho reiniciar durante o bloqueio.",
                            callback = function()
                                self:setSetting("safe_screensaver", (not self:getSetting("safe_screensaver")) and "manual" or nil)
                            end,
                        },
                        },
                    },
                    {
                        text = "Cópia das configurações",
                        help_text = "Exportar e importar as configurações (repouso/repouso-config.lua), para reinstalar ou trocar de Kindle.",
                        sub_item_table = {
                        {
                            text = "Exportar configurações",
                            keep_menu_open = true,
                            help_text = "Salva as configurações em repouso/repouso-config.lua, para reinstalar ou trocar de Kindle. Senhas não vão para o arquivo.",
                            callback = function() self:exportInteractive() end,
                        },
                        {
                            text = "Importar configurações",
                            keep_menu_open = true,
                            help_text = "Lê repouso/repouso-config.lua (gerado por Exportar) e troca as configurações atuais pelas do arquivo.",
                            callback = function() self:importInteractive() end,
                        },
                        },
                    },
                },
            },
        },
    }
    menu_items.repouso.sub_item_table = Dashboard.organizeMenu(self, menu_items.repouso.sub_item_table)
    -- inglês/espanhol: traduz os itens que estão no dicionário (o resto fica em português)
    pcall(function()
        local I18n = require("repouso_i18n")
        if I18n.lang == "pt" then return end
        local function tr(items, depth)
            for _, item in ipairs(items or {}) do
                if type(item) == "table" and depth < 8 then
                    if type(item.text) == "string" then item.text = I18n.T(item.text) end
                    if type(item.sub_item_table) == "table" then tr(item.sub_item_table, depth + 1) end
                end
            end
        end
        tr(menu_items.repouso.sub_item_table, 0)
    end)
    Safe.menu(menu_items.repouso.sub_item_table, "Menu Repouso")
end

end
