--[[--
Menu: Livros e leitura, Tela e aparência.
Carregado por repouso_menu.lua: require("repouso_menu_looks")(Dashboard, P).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local InfoMessage = P.InfoMessage
local TbrList = P.TbrList
local UIManager = P.UIManager
local withText = P.withText

--- 6.2: opções dos modelos da tela de descanso. Cada uma liga e desliga
--- sozinha; as parecidas ficaram juntas (a linha do clima vale para quatro
--- modelos, a agenda em destaque para a Mínima e o Almanaque).
function Dashboard:lockTemplateOptionsMenu()
    local function almanacItem(key, text)
        return withText(self:toggle(key), text, {
            enabled_func = function() return self:usesLockTemplate("almanac") end,
        })
    end
    return {
        text = "Opções dos modelos",
        help_text = "Detalhes que se ligam e desligam em cada modelo da tela de descanso. O modelo em si se escolhe em Modelo.",
        sub_item_table = {
            withText(self:toggle("lock_weather_line"), "Clima numa linha (Leitura, Capa, Mínima e Grifo)", {
                help_text = "Uma linha discreta com o ícone, a temperatura, o céu e a máxima e a mínima do dia, embaixo da data. Usa a previsão já baixada (o bloqueio não usa a rede). Na Capa em tela cheia, o clima entra na linha de baixo.",
            }),
            withText(self:toggle("lock_agenda_focus"), "Agenda em destaque (Mínima e Almanaque)", {
                help_text = "Os 2 próximos compromissos de hoje em letra grande, para ler de longe (sem nenhum hoje, os de amanhã). Desligado, a Mínima mostra só o próximo compromisso em letra comum e o Almanaque até 3 compromissos.",
            }),
            withText(self:toggle("cover_full"), "Capa em tela cheia (modelo Capa)", {
                help_text = "A capa do livro ocupa a tela; embaixo, uma linha só com a hora, a porcentagem lida e o clima (se a linha do clima estiver ligada). Sem título, autor nem tempo para terminar.",
            }),
            withText(self:toggle("quote_rotate"), "Trocar o grifo a cada bloqueio", {
                help_text = "Em vez de um grifo por dia, cada bloqueio mostra outro trecho dos seus grifos (no modelo Grifo do dia, no Almanaque, no Leitura e no trecho do dia). A lista é preparada com o Kindle acordado; o bloqueio não abre livros. Com a Tela calma, o grifo fica no lugar das estatísticas.",
                callback = function()
                    self:setSetting("quote_rotate", not self:getSetting("quote_rotate"))
                    -- a lista do dia é refeita no próximo preparo
                    pcall(function() require("repouso_extras").Highlight.invalidate() end)
                    pcall(self.scheduleWarm, self, 3)
                end,
                separator = true,
            }),
            {
                text = "Almanaque: o que mostrar",
                help_text = "As linhas do modelo Almanaque. O nascer e o pôr do sol vêm da previsão do tempo; a lua e os feriados são calculados no próprio Kindle.",
                sub_item_table = {
                    almanacItem("almanac_weather", "Clima"),
                    almanacItem("almanac_sun", "Nascer e pôr do sol"),
                    almanacItem("almanac_moon", "Fase da lua"),
                    almanacItem("almanac_holiday", "Próximo feriado"),
                    almanacItem("almanac_agenda", "Agenda"),
                    almanacItem("almanac_quote", "Grifo do dia"),
                },
            },
        },
    }
end

function Dashboard:_menuBooks()
    return {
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
    }
end

function Dashboard:_menuLooks()
    return {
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
                    {
                        text_func = function()
                            local n = math.floor(tonumber(self:getSetting("quote_lines")) or 4)
                            return string.format("Tamanho do trecho: até %d linhas", n)
                        end,
                        help_text = "Quantas linhas o trecho do dia ocupa no máximo, no painel e na tela de descanso completa. Um trecho mais longo termina com \"…\".",
                        sub_item_table = {
                            self:radio("quote_lines", 2, "2 linhas"),
                            self:radio("quote_lines", 3, "3 linhas"),
                            self:radio("quote_lines", 4, "4 linhas"),
                        },
                    },
                    withText(self:toggle("quote_show_book"), "Livro e autor embaixo do trecho", {
                        help_text = "Mostra \"— Título, Autor\" embaixo do trecho do dia (também no modelo Grifo do dia).",
                    }),
                    withText(self:toggle("lock_xray"), "Personagens do capítulo (X-Ray)", {
                        help_text = "Com um livro aberto, a tela de descanso mostra até 3 personagens do capítulo atual, com uma linha de descrição. Vem do plugin X-Ray, só com o que ele já mostraria nesse ponto do livro (sem spoilers). Precisa do X-Ray com o livro já analisado. Na tela completa aparece só se sobrar espaço; no modelo Leitura aparece sempre, com espaço reservado (mesmo com esta opção desligada).",
                    }),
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
                        help_text = "Sob o relógio do painel, três cartões: Hoje (tempo e páginas lidas), Média diária (últimos 7 dias, com uma barrinha por dia) e Sequência (dias seguidos, com um ponto por dia da semana). Toque num cartão para ver a leitura da semana. Precisa das estatísticas de leitura ligadas.",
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
                    {
                        -- 6.1: no padrão do KOReader a tela de descanso fecha ao acordar e o toque nunca chegava
                        text_func = function()
                            local n = tonumber(self:getSetting("lock_tap_secs")) or 0
                            if n <= 0 then return "Ao acordar: fechar na hora" end
                            return string.format("Ao acordar: %d s para tocar", n)
                        end,
                        enabled_func = function() return self:getSetting("tap_actions") and true or false end,
                        help_text = "No Kindle, a tela de descanso fecha assim que você aperta o botão de ligar, e um toque nela não chegava a lugar nenhum. Com um tempo aqui, a tela do Repouso fica esses segundos depois de acordar: toque num livro, na agenda ou no clima para abrir; toque em outro lugar para voltar ao que estava aberto; o botão de ligar bloqueia de novo. Passado o tempo, volta sozinha. Não muda nada nas configurações do KOReader; se lá estiver \"tocar para sair\" ou \"manter por N segundos\", vale o ajuste do KOReader.",
                        sub_item_table = {
                            self:radio("lock_tap_secs", 0, "Fechar na hora (como o KOReader)"),
                            self:radio("lock_tap_secs", 5, "5 segundos"),
                            self:radio("lock_tap_secs", 8, "8 segundos"),
                            self:radio("lock_tap_secs", 15, "15 segundos"),
                        },
                    },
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
                            local names = Dashboard.LOCK_TEMPLATE_NAMES
                            local v = self:getSetting("lock_template")
                            local txt = "Modelo: " .. (names[v] or "completa")
                            -- 5.7.1: por horário, o que vale agora
                            if self:getSetting("lock_template_by_time") then
                                local okn, now_tpl = pcall(self.lockTemplate, self, os.time())
                                txt = txt .. " (conforme a hora; agora " .. (okn and names[now_tpl] or "?") .. ")"
                            end
                            return txt
                        end,
                        help_text = "Completa: tudo o que você escolheu em Seções e widgets. Capa: o livro em leitura em tamanho grande, com o progresso e a data. Mínima: só a data, a hora do bloqueio, o próximo compromisso e a bateria (a mais rápida). Grifo do dia: um trecho que você grifou, em letra grande, com a data e o livro (sem grifos ainda, mostra a mínima). Leitura: o livro em leitura, o tempo lido nos últimos 7 dias em barras e os personagens do capítulo (X-Ray), em letra maior. Almanaque: a data, o clima, o nascer e o pôr do sol, a fase da lua, o próximo feriado, a agenda e um grifo, sem metas nem números de leitura.",
                        sub_item_table = {
                            self:radio("lock_template", "full", "Completa"),
                            self:radio("lock_template", "reading", "Leitura (livro, barras e personagens)"),
                            self:radio("lock_template", "cover", "Capa do livro"),
                            self:radio("lock_template", "minimal", "Mínima"),
                            self:radio("lock_template", "quote", "Grifo do dia"),
                            withText(self:radio("lock_template", "almanac", "Almanaque"), "Almanaque (data, clima, sol, lua, feriado e agenda)", { separator = true }),
                            withText(self:toggle("lock_template_by_time"), "Mudar o modelo conforme a hora", {
                                help_text = "Escolha um modelo para cada parte do dia (por exemplo, Grifo do dia à noite e Completa de manhã). A parte sem escolha usa o modelo de cima.",
                            }),
                            {
                                text_func = function()
                                    return self:usingSuggestedLock() and "Usar a combinação sugerida ✓" or "Usar a combinação sugerida"
                                end,
                                help_text = "Madrugada: Mínima (o bloqueio mais rápido, ninguém está olhando). Manhã: Completa (agenda, tarefas e clima do dia). Tarde e noite: Leitura (o livro, a leitura da semana em barras e os personagens do X-Ray). Liga a mudança por horário. Dá para desfazer no item de baixo.",
                                keep_menu_open = true,
                                callback = function(touchmenu)
                                    local changed = self:applySuggestedLock()
                                    UIManager:show(InfoMessage:new{ timeout = 4, text = changed
                                        and Dashboard.SUGGESTED_LOCK_TEXT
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
                                local names = Dashboard.LOCK_TEMPLATE_NAMES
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
                                            self:radio(key, "reading", "Leitura"),
                                            self:radio(key, "cover", "Capa do livro"),
                                            self:radio(key, "minimal", "Mínima"),
                                            self:radio(key, "quote", "Grifo do dia"),
                                            self:radio(key, "almanac", "Almanaque"),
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
                    self:lockTemplateOptionsMenu(),
                    withText(self:toggle("lock_calm"), "Tela calma (sem metas nem números de leitura)", {
                        help_text = "Vale em todos os modelos da tela de descanso. Tira o que mede produtividade: meta do dia, sequência, minutos lidos, barras da semana, metas da semana e do ano, tarefas e atrasos, dias de bateria e o \"~64 dias no seu ritmo\". Ficam a hora, a data, o clima, a agenda, o livro com a página e a porcentagem, o grifo e os personagens. O painel não muda.",
                    }),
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
                    {
                        -- 6.0.3: um item só, que vai para a frente do menu (Essenciais)
                        repouso_essential = "keep_awake",
                        text_func = function()
                            local m = self:getSetting("keep_awake")
                            local label = m == "always" and "nunca bloqueia" or m == "never" and "bloqueia como o KOReader"
                                or "não bloqueia na tomada"
                            return "Painel aberto: " .. label
                        end,
                        help_text = "Com o painel aberto e parado, o KOReader bloqueia depois do tempo de \"suspender após\" (15 min, de início). Aqui você escolhe se o painel deixa isso acontecer. \"Nunca bloqueia\" gasta bateria: com a economia de bateria ligada, ele só vale na tomada. Livros, menus e a biblioteca continuam bloqueando normalmente.",
                        sub_item_table = {
                            self:radio("keep_awake", "never", "Bloquear como o KOReader"),
                            self:radio("keep_awake", "charging", "Não bloquear na tomada"),
                            self:radio("keep_awake", "always", "Nunca bloquear"),
                        },
                        separator = true,
                    },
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
                        help_text = "Com o painel aberto: o relógio avança de 5 em 5 minutos, o refresh completo (que pisca) acontece no máximo a cada hora, nada é baixado em segundo plano, \"Painel aberto: nunca bloqueia\" só vale na tomada e o Wi-Fi que o Repouso ligou para baixar é desligado depois. Automática: liga sozinha fora da tomada com pouca bateria.",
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
    }
end

end
