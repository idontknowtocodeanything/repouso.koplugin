--[[--
Menu: Economia de bateria (na frente) e, em Avançado, Livros e leitura, Tela e
letra (com o tema e os toques) e Idioma.
Carregado por repouso_menu.lua: require("repouso_menu_looks")(Dashboard, P).
]]
return function(Dashboard, P)
local BookAdvisor = P.BookAdvisor
local TbrList = P.TbrList
local UIManager = P.UIManager
local withText = P.withText

function Dashboard:_menuBooks()
    return self:liveMenu({
        text = "Livros e leitura",
        help_text = "Próximas leituras, metas e o grifo do dia.",
    }, function(live, rare)
        return Dashboard.rows(
            {
                text_func = function()
                    local files, label = TbrList.get(self:getSetting("tbr_collection"))
                    if not label then return "Lista \"Quero ler\": não encontrada" end
                    return string.format("Lista \"Quero ler\": %s (%d)", label, #files)
                end,
                help_text = "A coleção de onde vêm as próximas leituras. Sem escolha, o Repouso procura uma chamada "
                    .. "\"Quero ler\" (ou \"To Be Read\").",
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
            self:cycleRow("next_source", "Próximas leituras",
                { { "auto", "lista e sugestões" }, { "tbr", "só a lista" }, { "algo", "só sugestões" } },
                "Toque para trocar: a lista \"Quero ler\" completada com sugestões, só a lista, ou só as sugestões "
                    .. "automáticas."),
            self:spinRow("book_count", "Quantidade: %d", "Sugestões de livros", 1, 5),
            {
                text_func = function()
                    local d = self:booksDir()
                    return "Pasta de livros: " .. (d:match("([^/]+)/*$") or d)
                end,
                help_text = "Onde o Repouso procura livros para sugerir. Toque longo: volta à pasta inicial do "
                    .. "KOReader.",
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
                hold_callback = self:confirmHold(
                    "Onde o Repouso procura livros para sugerir.",
                    "Usar a pasta inicial do KOReader",
                    function(tm)
                        self:setSetting("books_dir", nil)
                        BookAdvisor.invalidate()
                        if tm then tm:updateItems() end
                    end
                ),
            },
            next(self:getSetting("never_suggest") or {}) ~= nil and {
                text_func = function()
                    local n = 0
                    for _ in pairs(self:getSetting("never_suggest") or {}) do n = n + 1 end
                    return string.format("Voltar a sugerir os %d livro(s) marcados \"Nunca\"", n)
                end,
                help_text = "No painel, toque longo numa capa abre os detalhes do livro, com \"Hoje não\" e \"Nunca\".",
                keep_menu_open = true,
                callback = function(tm) self:clearNeverSuggest(); if tm then live(tm):updateItems() end end,
                separator = true,
            },
            self:spinRow(
                "daily_goal_min",
                function(g) return g > 0 and string.format("Meta diária: %d min", g) or "Meta diária: desligada" end,
                "Meta diária (minutos)",
                0,
                240,
                5,
                "A meta aparece nas barras de Sua leitura. 0 = desligada."
            ),
            self:spinRow(
                "year_goal",
                function(g)
                    return g > 0 and string.format("Meta do ano: %d livros", g) or "Meta do ano: desligada"
                end,
                "Livros por ano",
                0,
                200,
                1,
                "Conta os livros marcados como terminados neste ano (abertos neste ano). 0 = desligada.",
                { separator = true }
            ),
            -- 6.3: o grifo do dia (onde ele aparece se escolhe no modelo)
            self:cycleRow("quote_source", "Grifo do dia vem de",
                { { "recent", "livros recentes" }, { "current", "livro atual" } },
                "Livros recentes: os grifos dos últimos livros abertos. Livro atual: só os do último livro aberto "
                    .. "(sem grifos nele, usa os recentes)."),
            -- 7.26: só o Dia com capas o usa, quando sobra espaço: só para quem mudou
            self:getSetting("quote_lines") ~= 4 and self:spinRow("quote_lines", "Tamanho do trecho: até %d linhas", "Tamanho do trecho (linhas)", 2, 4, 1,
                "Quantas linhas o trecho do dia ocupa no máximo. Um trecho mais longo termina com \"…\". (No modelo "
                    .. "Grifo, o trecho ocupa a tela.)"),
            -- 7.30: só para quem o ligou
            rare("quote_rotate", false) and withText(self:toggle("quote_rotate"), "Trocar o grifo a cada bloqueio", {
                help_text = "Cada bloqueio mostra outro trecho dos seus grifos, em vez de um por dia.",
                callback = function()
                    self:setSetting("quote_rotate", not self:getSetting("quote_rotate"))
                    -- a lista do dia é refeita no próximo preparo
                    pcall(function() require("repouso_extras").Highlight.invalidate() end)
                    pcall(self.scheduleWarm, self, 3)
                end,
            })
        )
    end)
end

--- 7.24: o tema numa janela (eram sete linhas). "Horário fixo" pergunta as horas.
function Dashboard:themeRow()
    local names = { auto = "seguir o modo noturno", light = "claro", dark = "escuro", sun = "pôr do sol" }
    return {
        text_func = function()
            local v = self:getSetting("theme")
            if v == "night_hours" then
                return string.format("Tema: escuro das %d h às %d h", self:getSetting("night_from"),
                    self:getSetting("night_to"))
            end
            return "Tema: " .. (names[v] or names.auto)
        end,
        help_text = "Claro, escuro ou automático (o modo noturno do KOReader, o pôr do sol ou um horário fixo). O pôr "
            .. "do sol vem da previsão do tempo (precisa da cidade em Clima); sem ela, escurece das 18 h às 6 h.",
        keep_menu_open = true,
        callback = function(tm)
            self:choose(tm, "theme", "Tema", {
                { "auto", "Seguir o modo noturno" }, { "light", "Sempre claro" }, { "dark", "Sempre escuro" },
                { "sun", "Escuro do pôr ao nascer do sol" }, { "night_hours", "Escuro em horário fixo" },
            }, 1, function(v) if v == "night_hours" then self:themeHours(tm) end end)
        end,
    }
end

function Dashboard:themeHours(tm)
    local T = require("repouso_i18n").T
    UIManager:show(require("ui/widget/doublespinwidget"):new{
        title_text = T("Escuro em horário fixo"),
        left_text = T("Começa (h)"), left_value = self:getSetting("night_from"), left_min = 0, left_max = 23,
        left_wrap = true,
        right_text = T("Termina (h)"), right_value = self:getSetting("night_to"), right_min = 0, right_max = 23,
        right_wrap = true,
        cancel_text = T("Cancelar"), ok_text = T("Salvar"), ok_always_enabled = true,
        callback = function(from, to)
            self:setSettings({ night_from = from, night_to = to })
            if tm and tm.updateItems then tm:updateItems() end
        end,
    })
end

--- O que aparece em cada tela é do modelo; aqui, o tema, a letra, as datas, o
--- rodapé e os toques. 7.24: o relógio do painel, o resumo da manhã e fechar com
--- um toque ficam só em Ajustes · Hoje (sem as páginas do painel, aqui).
function Dashboard:_menuLooks()
    return self:liveMenu({
        text = "Tela e letra",
        help_text = "Tema, letra, datas, bateria e toques. O que aparece em cada tela se escolhe em Modelo do "
            .. "painel e Modelo da tela de descanso; o relógio do painel, em Mais › Ajustes do painel.",
    }, function(live, rare)
        local alone = self:getSetting("panel_pages") == false
        return Dashboard.rows(
            self:themeRow(),
            alone and {
                text = "Relógio do painel",
                help_text = "Estilo (clássico, placas ou módulos), tamanho e negrito.",
                keep_menu_open = true,
                callback = function() self:showClockPicker() end,
            },
            -- 7.3: mudar a letra muda na hora também as janelas (repouso_style.lua)
            self:cycleRow(
                "font_size",
                "Tamanho da letra",
                { { "small", "pequena" }, { "medium", "média" }, { "large", "grande" } },
                "O tamanho da letra muda todos os textos do painel e da tela de descanso (o relógio acompanha).",
                function(v)
                    pcall(function() require("repouso_style").setScale(v) end)
                end
            ),
            self:cycleRow(
                "font_family",
                "Letra",
                { { "serif", "com serifa (Noto Serif)" }, { "ui", "a do KOReader" } },
                "Com serifa: Noto Serif, que já vem com o KOReader. Toque para alternar com a letra da interface do "
                    .. "KOReader.",
                nil,
                { separator = true }
            ),
            self:cycleRow(
                "month_week_start",
                "Semana começa",
                { { "sun", "no domingo" }, { "mon", "na segunda" } },
                "No calendário do mês."
            ),
            -- 7.30: os números das semanas e a altura do rodapé: só para quem mudou
            rare("month_week_numbers", false) and withText(self:toggle("month_week_numbers"), "Números das semanas",
                { help_text = "No calendário do mês." }),
            withText(self:toggle("show_battery"), "Mostrar bateria", { separator = not rare("footer_lift", 0) or nil }),
            rare("footer_lift", 0) and self:spinRow("footer_lift", "Altura do rodapé: %d", "Altura do rodapé", 0, 5, 1,
                "Suba o rodapé (abas e \"Bloqueado\") se ele ficar perto demais da borda. 0 = na margem.",
                { separator = true }),
            -- 7.26: as duas chaves abaixo só aparecem para quem as desligou
            not self:getSetting("tap_actions") and self:liveToggle(live, "tap_actions", "Toques na tela", {
                help_text = "No painel e na tela de descanso, tocar num livro abre o livro; na agenda ou no clima, "
                    .. "abre a janela.",
            }),
            -- 6.1: no padrão do KOReader a tela de descanso fecha ao acordar e o toque nunca chegava
            self:getSetting("tap_actions") and self:spinRow(
                "lock_tap_secs",
                function(n)
                    return n > 0 and string.format("Ao acordar: %d s para tocar", n)
                        or "Ao acordar: fechar na hora"
                end,
                "Ao acordar (segundos)",
                0,
                30,
                1,
                "Por quantos segundos a tela do Repouso fica depois de acordar: toque num livro, na agenda ou no "
                    .. "clima para abrir; em outro lugar, volta ao que estava aberto. 0 = fecha na hora, como o "
                    .. "KOReader."
            ),
            alone and self:liveToggle(live, "panel_pages", "Páginas no painel (abas embaixo)", {
                help_text = "Deslize para os lados ou toque nos nomes embaixo para trocar de página. Desligado, o "
                    .. "painel tem só a página Hoje, um toque fora das áreas o fecha e os ajustes das páginas ficam "
                    .. "neste menu.",
            }),
            alone and withText(self:toggle("morning_summary"), "Resumo da manhã", {
                help_text = "Na primeira vez que o painel abre no dia, entre 5 h e 11 h, mostra os eventos, as "
                    .. "tarefas e o tempo de hoje em letras grandes. Toque para fechar.",
            })
        )
    end)
end

function Dashboard:_menuLanguage()
    return {
        text_func = function()
            local v = self:getSetting("language")
            return "Idioma / Language: "
                .. (
                    v == "pt" and "português"
                    or v == "en" and "English"
                    or v == "es" and "español"
                    or "o do KOReader"
                )
        end,
        help_text = "As telas, as janelas e os principais itens do menu em português, inglês ou espanhol. As "
            .. "explicações longas do menu continuam em português.",
        keep_menu_open = true,
        callback = function(tm)
            self:choose(tm, "language", "Idioma / Language", {
                { "auto", "O do KOReader / KOReader's" },
                { "pt", "Português" },
                { "en", "English" },
                { "es", "Español" },
            }, 1, function() pcall(Dashboard.applyLanguage) end)
        end,
    }
end

--- 7.24: tudo o que gasta ou poupa bateria num lugar; o estado aparece no menu
--- principal e a primeira linha o troca.
function Dashboard:_menuBattery()
    local SAVER = { { "auto", "automática" }, { "on", "ligada" }, { "off", "desligada" } }
    local help = "Com o painel aberto: relógio de 5 em 5 minutos, refresh completo no máximo a cada hora, nada baixado "
        .. "em segundo plano, e o Wi-Fi que o Repouso ligou é desligado depois. Automática: liga sozinha fora da "
        .. "tomada com pouca bateria."
    return self:liveMenu({
        text_func = self:cycleRow("battery_saver", "Economia de bateria", SAVER).text_func,
        help_text = help,
    }, function(live, rare)
        local saver = self:cycleRow("battery_saver", "Economia", SAVER, help)
        local cycle = saver.callback
        saver.callback = function(tm) cycle(live(tm)) end
        return Dashboard.rows(
            saver,
            -- 7.30: o nível (20%) e a hora do painel: só para quem mudou
            self:getSetting("battery_saver") == "auto" and rare("battery_saver_below", 20) and self:spinRow(
                "battery_saver_below",
                "Economia automática a partir de: %d%%",
                "Economia automática (%)",
                5,
                80,
                5,
                "Fora da tomada, com a bateria nesse nível ou abaixo, a economia liga sozinha."
            ),
            withText(self:toggle("travel_mode"), "Modo viagem", {
                help_text = "Sem clima e sem downloads automáticos: relógio, agenda e livros com o que já está "
                    .. "guardado, e a bateria dura mais longe do Wi-Fi. Um toque longo no painel ainda atualiza tudo.",
                separator = true,
            }),
            self:cycleRow("keep_awake", "Painel aberto",
                { { "charging", "não bloqueia na tomada" }, { "never", "bloqueia como o KOReader" },
                    { "always", "nunca bloqueia" } },
                "Se o KOReader pode bloquear o Kindle com o painel aberto e parado. \"Nunca bloqueia\" gasta bateria: "
                    .. "com a economia de bateria ligada, ele só vale na tomada."),
            -- 7.1; 7.24: vinha em Ajustes · Hoje, com o nome da linha do estilo do relógio
            rare("panel_clock_step", 1) and self:cycleRow("panel_clock_step", "Hora do painel",
                { { 1, "a cada minuto" }, { 5, "a cada 5 min" }, { 15, "a cada 15 min" } },
                "De quanto em quanto tempo o relógio do painel muda. Menos vezes gasta menos bateria.")
        )
    end)
end

end
