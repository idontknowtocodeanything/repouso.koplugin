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

--- 6.3: tudo do grifo do dia num lugar só.
function Dashboard:quoteMenu()
    return {
        text = "Grifo do dia",
        help_text = "Um trecho que você grifou, escolhido entre os livros do histórico. Onde ele aparece se escolhe nas listas acima (Grifo do dia) e no modelo Grifo. No painel, toque no trecho para ver outro (vale até a meia-noite).",
        sub_item_table = {
            {
                text_func = function()
                    return "Grifo do dia vem de: " .. (self:getSetting("quote_source") == "current" and "livro atual" or "livros recentes")
                end,
                help_text = "Livros recentes: os grifos dos últimos livros abertos. Livro atual: só os do último livro aberto (sem grifos nele, usa os recentes).",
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
                help_text = "Quantas linhas o trecho do dia ocupa no máximo, no painel, na tela de descanso completa e no Almanaque. Um trecho mais longo termina com \"…\". (No modelo Grifo do dia, o trecho ocupa a tela.)",
                sub_item_table = {
                    self:radio("quote_lines", 2, "2 linhas"),
                    self:radio("quote_lines", 3, "3 linhas"),
                    self:radio("quote_lines", 4, "4 linhas"),
                },
            },
            withText(self:toggle("quote_show_book"), "Livro e autor embaixo do trecho", {
                help_text = "Mostra \"— Título, Autor\" embaixo do trecho do dia (também no modelo Grifo do dia).",
            }),
            withText(self:toggle("quote_rotate"), "Trocar o grifo a cada bloqueio", {
                help_text = "Em vez de um grifo por dia, cada bloqueio mostra outro trecho dos seus grifos, em todos os lugares onde o grifo aparece. A lista é preparada com o Kindle acordado; o bloqueio não abre livros.",
                callback = function()
                    self:setSetting("quote_rotate", not self:getSetting("quote_rotate"))
                    -- a lista do dia é refeita no próximo preparo
                    pcall(function() require("repouso_extras").Highlight.invalidate() end)
                    pcall(self.scheduleWarm, self, 3)
                end,
            }),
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
            help_text = "No horário escolhido, a tela de descanso mostra só o relógio, o clima e os livros: sem agenda e sem tarefas. No alto aparece \"Hora de ler\". O painel não muda.",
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

--[[ 7.0: o que aparece em cada tela é do modo (Repouso › Modo). Aqui ficam
     só os ajustes que valem para todos os modos, agrupados por assunto. ]]
function Dashboard:_menuLooks()
    local function sub(text, items, extra)
        local it = { text = text, sub_item_table = items }
        for k, v in pairs(extra or {}) do it[k] = v end
        return it
    end
    -- 7.3: mudar a letra muda na hora também as janelas (repouso_style.lua)
    local function fontRadio(value, text)
        local it = self:radio("font_size", value, text)
        local set = it.callback
        it.callback = function()
            set()
            pcall(function() require("repouso_style").setScale(value) end)
        end
        return it
    end
    return {
        text = "Tela e aparência",
        help_text = "Grifo, metas, relógio, letra, idioma, toques e rodapé. O que aparece em cada tela se escolhe em Modelo do painel e Modelo da tela de descanso.",
        sub_item_table = {
            self:quoteMenu(),
            sub("Metas de leitura", {
                {
                    text_func = function()
                        local g = tonumber(self:getSetting("daily_goal_min")) or 0
                        return g > 0 and string.format("Meta diária: %d min", g) or "Meta diária: desligada"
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
                    separator = true,
                },
                withText(self:toggle("show_pace"), "Previsão de término do livro", {
                    help_text = "No livro atual: em quantos dias você termina, pela média de leitura das últimas duas semanas.",
                }),
                withText(self:toggle("reading_insights"), "Usar o Reading Insights", {
                    help_text = "Se o plugin Reading Insights estiver instalado: tocar nas estatísticas abre a janela dele, a meta do ano vem dele quando a do Repouso está em 0, e a contagem de livros terminados é a mesma que ele mostra. Só leitura: o Repouso não muda nada no Reading Insights.",
                }),
            }, { help_text = "A meta do dia aparece nas barras de Sua leitura; a do ano, embaixo delas." }),
            sub("Relógio e letra", {
                self:radio("clock_size", "small", "Relógio pequeno"),
                self:radio("clock_size", "medium", "Relógio médio"),
                withText(self:radio("clock_size", "large", "Relógio grande"), "Relógio grande", { separator = true }),
                withText(self:toggle("clock_bold"), "Relógio em negrito", { separator = true }),
                fontRadio("small", "Letra pequena"),
                fontRadio("medium", "Letra média"),
                fontRadio("large", "Letra grande"),
            }, { help_text = "O tamanho da letra muda todos os textos do painel e da tela de descanso (o relógio acompanha)." }),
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
                separator = true,
            },
            sub("Toques", {
                withText(self:toggle("tap_actions"), "Toques na tela", {
                    help_text = "Vale para o painel e para a tela de descanso: tocar num livro abre o livro; na agenda ou no clima abre a janela correspondente.",
                }),
                withText(self:toggle("panel_pages"), "Páginas no painel (abas embaixo)", {
                    help_text = "Deslize o dedo para os lados no painel para trocar de página, ou toque nos nomes embaixo. Desligado, o painel tem só a página Hoje.",
                }),
                withText(self:toggle("panel_tap_close"), "Fechar o painel com um toque fora das áreas", {
                    help_text = "Desligado (de início), o painel fecha só pelo Fechar, a última aba embaixo: um toque sem querer no meio da tela não o fecha. Sem as páginas, o toque fora das áreas sempre fecha.",
                    separator = true,
                }),
                {
                    -- 6.1: no padrão do KOReader a tela de descanso fecha ao acordar e o toque nunca chegava
                    text_func = function()
                        local n = tonumber(self:getSetting("lock_tap_secs")) or 0
                        if n <= 0 then return "Ao acordar: fechar na hora" end
                        return string.format("Ao acordar: %d s para tocar", n)
                    end,
                    enabled_func = function() return self:getSetting("tap_actions") and true or false end,
                    help_text = "Com um tempo aqui, a tela do Repouso fica esses segundos depois de acordar: toque num livro, na agenda ou no clima para abrir; toque em outro lugar para voltar ao que estava aberto. Não muda nada nas configurações do KOReader.",
                    sub_item_table = {
                        self:radio("lock_tap_secs", 0, "Fechar na hora (como o KOReader)"),
                        self:radio("lock_tap_secs", 5, "5 segundos"),
                        self:radio("lock_tap_secs", 8, "8 segundos"),
                        self:radio("lock_tap_secs", 15, "15 segundos"),
                    },
                },
            }),
            sub("Bateria e rodapé", {
                withText(self:toggle("show_battery"), "Mostrar bateria"),
                withText(self:toggle("show_battery_days"), "Bateria em dias (tela de descanso)", {
                    help_text = "Ao lado da bateria, \"~12 dias\": quanto ela ainda dura, pelo ritmo desde a última recarga. Aparece depois de 12 horas fora da tomada.",
                }),
                withText(self:toggle("lock_hint"), "Rodapé \"Bloqueado\" (tela de descanso)", {
                    help_text = "Embaixo da tela de descanso, um cadeado e como voltar. Separa à primeira vista a tela de descanso do painel, que tem as abas no mesmo lugar.",
                    separator = true,
                }),
                self:radio("footer_lift", 0, "Rodapé na margem (padrão)"),
                self:radio("footer_lift", 1, "Rodapé um pouco acima"),
                self:radio("footer_lift", 2, "Rodapé acima"),
                self:radio("footer_lift", 3, "Rodapé bem acima"),
                withText(self:radio("footer_lift", 5, "Rodapé no alto máximo"), "Rodapé no alto máximo", { separator = true }),
                self:radio("footer_gap", 0, "Espaço acima do rodapé: pequeno"),
                self:radio("footer_gap", 1, "Espaço acima do rodapé: médio"),
                self:radio("footer_gap", 2, "Espaço acima do rodapé: grande"),
            }, { help_text = "Suba o rodapé (abas e \"Bloqueado\") se ele ficar perto demais da borda." }),
            sub("Painel", {
                withText(self:toggle("morning_summary"), "Resumo da manhã", {
                    help_text = "A primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra por cima os eventos, as tarefas e o tempo de hoje em letras grandes. Toque para fechar.",
                }),
                withText(self:toggle("show_lock_time"), "Tempo do bloqueio no canto", {
                    help_text = "Mostra no canto de cima quanto a última tela de bloqueio levou para aparecer. Se passar de 2 segundos, o aviso aparece mesmo desligado.",
                    separator = true,
                }),
                withText(self:toggle("partial_clock"), "Atualizar só o relógio a cada minuto", {
                    help_text = "Quando só os números da hora mudam, o e-ink atualiza apenas a faixa do relógio: menos piscadas e menos bateria.",
                }),
                {
                    text_func = function()
                        local n = self:getSetting("full_refresh_every")
                        return n > 0 and string.format("Refresh completo a cada %d min", n) or "Refresh completo: desligado"
                    end,
                    keep_menu_open = true,
                    callback = function(tm)
                        self:spin(tm, "full_refresh_every", "Refresh completo (minutos)", 0, 120, 1,
                            "Limpa o efeito fantasma do e-ink. 0 = nunca.")
                    end,
                },
            }),
        },
        separator = true,
    }
end

--- 7.0: itens que o menu principal mostra na frente (tela de descanso,
--- bateria e painel aberto). Antes viviam dentro de Tela e aparência.
function Dashboard:_menuEssentials()
    return {
        withText(self:toggle("screensaver_enabled"), "Usar como tela de descanso", {
            help_text = "Quando o Kindle bloqueia, mostra a tela de descanso do Repouso no lugar da imagem do KOReader. Desligado, volta a imagem do KOReader.",
        }),
        {
            text_func = function()
                local m = self:getSetting("battery_saver")
                local label = m == "on" and "ligada" or m == "off" and "desligada"
                    or string.format("automática (até %d%%)", tonumber(self:getSetting("battery_saver_below")) or 20)
                return "Economia de bateria: " .. label
            end,
            help_text = "Com o painel aberto: o relógio avança de 5 em 5 minutos, o refresh completo acontece no máximo a cada hora, nada é baixado em segundo plano e o Wi-Fi que o Repouso ligou para baixar é desligado depois. Automática: liga sozinha fora da tomada com pouca bateria.",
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
        {
            text_func = function()
                local m = self:getSetting("keep_awake")
                local label = m == "always" and "nunca bloqueia" or m == "never" and "bloqueia como o KOReader"
                    or "não bloqueia na tomada"
                return "Painel aberto: " .. label
            end,
            help_text = "Com o painel aberto e parado, o KOReader bloqueia depois do tempo de \"suspender após\". Aqui você escolhe se o painel deixa isso acontecer. \"Nunca bloqueia\" gasta bateria: com a economia de bateria ligada, ele só vale na tomada.",
            sub_item_table = {
                self:radio("keep_awake", "never", "Bloquear como o KOReader"),
                self:radio("keep_awake", "charging", "Não bloquear na tomada"),
                self:radio("keep_awake", "always", "Nunca bloquear"),
            },
        },
    }
end

end
