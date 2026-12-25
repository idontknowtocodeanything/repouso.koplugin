--[[--
Menu: Battery saving (up front) and, in Advanced, Books and reading, Screen and
font (with the theme and taps) and Language.
Loaded by repouso_menu.lua: require("repouso_menu_looks")(Dashboard, P).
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
            -- 6.3: the highlight of the day (where it appears is chosen in the layout)
            self:cycleRow("quote_source", "Grifo do dia vem de",
                { { "recent", "livros recentes" }, { "current", "livro atual" } },
                "Livros recentes: os grifos dos últimos livros abertos. Livro atual: só os do último livro aberto "
                    .. "(sem grifos nele, usa os recentes)."),
            -- 7.26: only the Day with covers uses it, when there is room: only for who changed it
            self:getSetting("quote_lines") ~= 4 and self:spinRow("quote_lines", "Tamanho do trecho: até %d linhas", "Tamanho do trecho (linhas)", 2, 4, 1,
                "Quantas linhas o trecho do dia ocupa no máximo. Um trecho mais longo termina com \"…\". (No modelo "
                    .. "Grifo, o trecho ocupa a tela.)"),
            -- 7.30: only for who turned it on
            rare("quote_rotate", false) and withText(self:toggle("quote_rotate"), "Trocar o grifo a cada bloqueio", {
                help_text = "Cada bloqueio mostra outro trecho dos seus grifos, em vez de um por dia.",
                callback = function()
                    self:setSetting("quote_rotate", not self:getSetting("quote_rotate"))
                    -- the day's list is redone at the next preparation
                    pcall(function() require("repouso_extras").Highlight.invalidate() end)
                    pcall(self.scheduleWarm, self, 3)
                end,
            })
        )
    end)
end

--- 7.24: the theme in a window (it was seven rows). "Fixed time" asks for the hours.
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
        help_text = "O pôr do sol vem da previsão do tempo (precisa da cidade em Clima); sem ela, escurece "
            .. "das 18 h às 6 h.",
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

--- What shows on each screen belongs to the layout; here, theme, font, dates, the
--- footer and taps. 7.24: the panel clock, morning summary and close with
--- one tap are in Settings · Today.
function Dashboard:_menuLooks()
    return self:liveMenu({
        text = "Tela e letra",
        help_text = "O que aparece em cada tela se escolhe em Modelo do painel e Modelo da tela de descanso; "
            .. "o relógio do painel, em Mais › Ajustes do painel.",
    }, function(live, rare)
        return Dashboard.rows(
            self:themeRow(),
            -- 7.3: changing the font also changes the windows at once (repouso_style.lua)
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
            -- 7.30: week numbers and footer height: only for who changed them
            rare("month_week_numbers", false) and withText(self:toggle("month_week_numbers"), "Números das semanas",
                { help_text = "No calendário do mês." }),
            withText(self:toggle("show_battery"), "Mostrar bateria", { separator = not rare("footer_lift", 0) or nil }),
            rare("footer_lift", 0) and self:spinRow("footer_lift", "Altura do rodapé: %d", "Altura do rodapé", 0, 5, 1,
                "Suba o rodapé (abas e \"Bloqueado\") se ele ficar perto demais da borda. 0 = na margem.",
                { separator = true }),
            -- 7.26: the two keys below only appear for who turned them off
            not self:getSetting("tap_actions") and self:liveToggle(live, "tap_actions", "Toques na tela", {
                help_text = "No painel e na tela de descanso, tocar num livro abre o livro; na agenda ou no clima, "
                    .. "abre a janela.",
            }),
            -- 6.1: by KOReader default the sleep screen closes on wake and the tap never arrived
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
                "Por quantos segundos a tela de descanso fica depois de acordar, para tocar num livro, "
                    .. "na agenda ou no clima. 0 = fecha na hora."
            )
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
        help_text = "As telas, as janelas e o menu em português, inglês ou espanhol.",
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

--- 7.24: everything that spends or saves battery in one place; the state shows in the main
--- menu and the first row toggles it.
function Dashboard:_menuBattery()
    local SAVER = { { "auto", "automática" }, { "on", "ligada" }, { "off", "desligada" } }
    local help = "O relógio do painel muda de 5 em 5 minutos, nada é baixado sozinho e o Wi-Fi que o "
        .. "Repouso ligou é desligado depois. Automática: liga com pouca bateria, fora da tomada."
    return self:liveMenu({
        text_func = self:cycleRow("battery_saver", "Economia de bateria", SAVER).text_func,
        help_text = help,
    }, function(live, rare)
        local saver = self:cycleRow("battery_saver", "Economia", SAVER, help)
        local cycle = saver.callback
        saver.callback = function(tm) cycle(live(tm)) end
        return Dashboard.rows(
            saver,
            -- 7.30: the level (20%) and panel time: only for who changed them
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
                help_text = "Sem clima e sem downloads automáticos, para a bateria durar mais. Um toque longo no "
                    .. "painel ainda atualiza tudo.",
                separator = true,
            }),
            self:cycleRow("keep_awake", "Painel aberto",
                { { "charging", "não bloqueia na tomada" }, { "never", "bloqueia como o KOReader" },
                    { "always", "nunca bloqueia" } },
                "Se o KOReader pode bloquear o Kindle com o painel aberto e parado. \"Nunca bloqueia\" gasta bateria: "
                    .. "com a economia de bateria ligada, ele só vale na tomada."),
            -- 7.1; 7.24: it was in Settings · Today, with the clock style row name
            rare("panel_clock_step", 1) and self:cycleRow("panel_clock_step", "Hora do painel",
                { { 1, "a cada minuto" }, { 5, "a cada 5 min" }, { 15, "a cada 15 min" } },
                "De quanto em quanto tempo o relógio do painel muda. Menos vezes gasta menos bateria.")
        )
    end)
end

end
