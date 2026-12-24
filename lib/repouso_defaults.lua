--[[--
Configurações padrão do Repouso (6.1: saíram do main.lua).
]]
return {
    screensaver_enabled = true,
    ics_dir = nil,              -- nil = <koreader>/repouso
    ics_urls = {},
    days_ahead = 7,
    max_events = 8,
    show_location = true,
    auto_refresh_hours = 6,
    last_fetch = 0,
    books_dir = nil,            -- nil = pasta inicial (home) do KOReader
    book_count = 3,
    show_covers = true,
    show_current = true,        -- widget "Lendo agora"
    next_source = "auto",       -- "auto" (Quero ler + sugestões) | "tbr" (só Quero ler) | "algo"
    tbr_collection = nil,       -- nil = detectar (SimpleUI / coleção "Quero ler")
    theme = "auto",             -- "auto" (segue o modo noturno) | "light" | "dark" | "sun" | "night_hours"
    night_from = 21,            -- tema escuro em horário fixo: início
    night_to = 7,               -- ... e fim
    max_scan = 400,
    keep_awake = "charging",    -- "never" | "charging" | "always"
    full_refresh_every = 15,    -- minutos
    clock_size = "medium",
    clock_bold = true,
    clock_style = "classic",
    stand_style = "classic",    -- 7.10.1: relógio de mesa: o estilo dele (sem escolha, stand_dark segue o Repouso)
    stand_next = true,         -- 7.11: relógio de mesa: a linha do próximo compromisso
    stand_minimal = false,     -- 7.11: relógio de mesa: só a hora
    stand_angle = 0,            -- 7.10: relógio de mesa: 0 em pé, 90 ou 270 deitado
    stand_layout = "line",      -- 7.16: relógio de mesa: "line" (12:34) | "stack" (a hora em cima dos minutos)
    stand_day = false,          -- 7.16: relógio de mesa: a faixa do dia (compromissos e tarefas de hoje)
    stand_night = false,        -- 7.16: relógio de mesa: modo noite (escuro, só a hora, luz baixa)
    stand_night_from = 22,      -- ... das 22 h
    stand_night_to = 7,         -- ... às 7 h
    stand_night_light = 2,      -- ... e o nível da luz
    lock_handnote = true,       -- 7.7: a nota à mão mais nova na tela de descanso
    handnote_lock_inkaway = true, -- 7.7: vale também uma imagem exportada do Ink Away
    handnote_to_inkaway = true, -- 7.7: cópia das páginas na biblioteca do Ink Away
    handnote_inkaway_notebook = true, -- 7.7: no Ink Away, abre o caderno do Repouso
    handnote_app = "auto",      -- 7.6.9: "auto" (o Ink Away, se instalado) | "repouso"
    handnote_paper = "lines",   -- 7.6.9: nota à mão: "lines" | "grid" | "dots" | "blank"
    handnote_pen = 2,           -- ... e a caneta (1 fina, 2 média, 3 grossa)
    custom_lock = nil,          -- 7.6.8: modo Personalizado: seções da tela de descanso (lista)
    custom_panel = nil,         -- ... e do painel
    custom_order = "agenda",    -- ... e o que vem primeiro ("agenda" | "books")
    eink_notes = true,          -- 7.6.7: notas no desenho da Folha (hora numa coluna, sem caixa)
    eink_highlight = true,      -- 7.6.7: grifos no desenho da Folha
    sheet_quote = true,         -- 7.6.7: o grifo do dia na sobra da Folha
    countdown_show = true,      -- 7.6.7: a contagem regressiva nas telas (Dia em faixas, Mês)
    band_titles = true,         -- 7.6.3: títulos de seção em faixas (traço + rótulo cinza), como na Folha
    month_week_start = "sun",   -- 7.6.5: calendário do mês: semana no domingo ("sun") ou na segunda ("mon")
    month_week_numbers = false,
    -- 7.6.0: "serif" (Noto Serif, como o EinkDashboard) | "ui" (a do KOReader)    -- 7.6.0: "classic" | "flip" |
    -- "module"
    font_family = "serif",
    show_battery = true,
    show_weather = true,
    weather_city = nil,         -- nome exibido
    weather_lat = nil,
    weather_lon = nil,
    weather_refresh_hours = 2,
    weather_provider = "auto",  -- "auto" (Pirate Weather se houver chave) | "openmeteo" | "pirate"
    pirate_key = nil,           -- digitada no Kindle; ou em repouso/pirateweather.txt
    forecast_days = 3,          -- colunas de previsão (dias seguintes a hoje)
    -- seções
    show_agenda = true,
    show_books = true,
    section_order = "agenda",   -- "agenda" (agenda em cima) | "books" (livros em cima)
    show_stats = true,          -- tempo lido hoje / sequência / tempo restante
    show_quote = true,          -- trecho grifado do dia
    show_calendar_tags = true,  -- etiqueta do calendário em cada evento
    tap_actions = true,         -- tocar em livro abre; tocar na agenda mostra a semana
    -- 6.1: segundos para tocar na tela de descanso ao acordar (6.6: 0 = fecha na hora, o padrão)
    lock_tap_secs = 0,
    update_check = true,        -- procurar nova versão do plugin (1x por dia, com Wi-Fi)
    show_icons = true,          -- ícones do clima
    daily_goal_min = 30,        -- meta diária de leitura (0 = desligada)
    show_today_line = true,     -- "3 eventos hoje · próximo 14:00 ..." sob a data
    reminder_min = 15,          -- lembrete antes de eventos (painel; 0 = desligado)
    screensaver_today_only = false, -- tela de descanso: só a agenda de hoje, letras maiores
    panel_stats_style = "bars", -- 6.6.5: painel: "bars" (Sua leitura em barras) ou "cards"
    reading_cards = true,       -- painel: cartões Hoje / Média diária / Sequência
    show_plugins_line = true,   -- 6.5: painel: "Revisar 4 grifos · Nota do dia: 3 tarefas · 2 salvas"
    obsidian_vault = nil,       -- 6.5: pasta do cofre do Obsidian no Kindle (nota do dia)
    obsidian_cloud = nil,       -- 6.6: servidor do Armazenamento em nuvem para sincronizar o cofre: { name, address }
    obsidian_remote = nil,      -- 6.6: pasta do cofre nesse servidor ("/Obsidian")
    obsidian_note = nil,        -- 6.6.1: uma nota só dessa pasta ("Kindle.md"); nil = a pasta inteira
    weather_graph = true,       -- bloco do clima: gráfico das próximas 12 h no lugar dos dias
    -- tarefas do Mindwtr (sincronização WebDAV; 7.3: lê e grava data.json pela fila)
    mindwtr_cloud = nil,        -- servidor do Armazenamento em nuvem: { name, address } (sem senha)
    mindwtr_folder = nil,       -- pasta do Mindwtr nesse servidor ("/mindwtr")
    mindwtr_url = nil,          -- configuração manual: pasta WebDAV do Mindwtr (ou endereço do data.json)
    mindwtr_user = nil,
    mindwtr_pass = nil,
    mindwtr_today_line = true,  -- "2 tarefas para hoje" no resumo de hoje
    mindwtr_in_agenda = true,
    week_page_strip = true,     -- 7.0.2: faixa dos 7 dias no alto da página Semana
    -- 7.0.2: projetos (com o andamento) na página Tarefas   -- tarefas com prazo também aparecem na agenda
    tasks_page_projects = true,
    mindwtr_checklist_line = true, -- itens pendentes da lista da tarefa em foco, sob as tarefas
    show_holidays = true,       -- feriados nacionais na agenda (calculados, sem rede)
    locked_clock = "lock",      -- tela de descanso: "lock" (bloqueado às), "none" (sem hora), "clock"
    weather_alerts = true,      -- aviso de calor/frio (e UV muito alto) no lugar de sensação e umidade
    alert_hot = 35,
    alert_cold = 8,
    partial_clock = true,       -- painel: a cada minuto atualiza só a faixa do relógio
    battery_saver = "auto",     -- painel: "off" | "on" | "auto" (fora da tomada e com pouca bateria)
    battery_saver_below = 20,   -- "auto": liga com a bateria em até N %
    news_font = 3,              -- letra da leitura das notícias (índice em Panels.NEWS_FONTS)
    news_justify = false,       -- leitura das notícias: texto justificado
    news_save_comment = true,   -- 5.3: Salvar pede um comentário opcional
    news_keep_days = 3,         -- 7.25: só lida; o prazo é um só, em `news_max_age` (Dashboard:newsAge)
    news_prefetch = true,       -- baixa aos poucos o texto completo das manchetes novas (Wi-Fi já ligado)
    news_prefetch_max = 8,      -- ... até tantas por vez
    news_spacing = "normal",    -- leitura das notícias: "compact" | "normal" | "wide"
    mindwtr_last = 0,           -- último download bem-sucedido
    -- 3.5
    morning_summary = false,    -- resumo do dia na primeira tela da manhã (7.25: desligado de início)
    show_week_goal = true,      -- tela de descanso: leitura da semana contra a meta
    travel_mode = false,        -- sem clima e sem downloads automáticos
    show_lock_time = false,     -- tempo do último bloqueio no canto do painel
    lock_slow_ms = 2000,        -- acima disso, o aviso aparece mesmo desligado
    -- 3.7
    show_week_strip = true,     -- painel: os 7 dias com um ponto onde há evento
    side_tasks = true,          -- tarefas de hoje (nome) ao lado do clima, embaixo do relógio
    panel_focus = "normal",     -- 5.7: "tasks" = painel com as tarefas em destaque (sem os livros)
    footer_lift = 0,            -- rodapé: subir em passos de 2% da altura (0–5)
    footer_gap = 1,             -- espaço entre o conteúdo e o rodapé: 0 pequeno, 1 médio, 2 grande
    task_reminder = true,       -- lembrete "Em 10 min" também para tarefas com hora
    hide_words = nil,           -- texto: palavras que escondem eventos da tela ("aniversário, …")
    hide_on_panel = nil,        -- { weather = true, ... }: seções escondidas só no painel
    hide_on_lock = nil,         -- ... e só na tela de descanso (bloqueado)
    -- 3.9
    lock_section_order = "same", -- tela de descanso: "same" (como no painel) | "agenda" | "books"
    -- 3.10
    hide_declined = true,       -- esconde convites que você recusou
    show_tomorrow = false,      -- à noite (18 às 5 h), na tela de descanso: "Amanhã: 08:00 Reunião"
    show_battery_days = true,   -- "~12 dias" ao lado da bateria na tela de descanso
    battery_log = nil,          -- { {t, cap}, ... } amostras ao acordar (fora da tomada)
    -- 4.0
    quote_source = "recent",    -- grifo do dia: "recent" (livros recentes) | "current" (só o livro atual)
    quote_lines = 4,            -- 5.5: trecho do dia com até N linhas (2, 3 ou 4)
    quote_show_book = true,     -- 5.5: o livro e o autor embaixo do trecho
    auto_quiet = true,          -- 5.6: queda no meio de um preparo: pausa os preparos até reiniciar
    -- 5.6: personagens do capítulo (X-Ray) na tela de descanso (6.3: ligado de início, como as outras seções)
    lock_xray = true,
    -- 6.2: opções dos modelos da tela de descanso
    lock_agenda_focus = false,  -- agenda em destaque: os 2 próximos compromissos em letra grande (Mínima e Almanaque)
    quote_rotate = false,       -- grifo em rodízio: outro trecho a cada bloqueio (em vez de um por dia)
    almanac_sun = true,         -- Almanaque: nascer e pôr do sol, fase da lua e próximo feriado
    almanac_season = true,     -- 6.6: estação do ano no Almanaque (no lugar da lua)
    almanac_holiday = true,
    almanac_moon = true,       -- 7.0.6: a lua volta (à noite e nas luas cheia e nova)
    almanac_news = true,       -- 7.0.5: manchetes das notícias (RSS) no Almanaque
    -- tela de descanso: "full" (completa) | "cover" (capa) | "minimal" | "quote" (grifo do dia)
    lock_template = "full",
    font_size = "medium",       -- "small" | "medium" | "large"
    year_goal = 0,              -- livros por ano (0 = sem meta)
    lock_open_book = true,      -- 7.9: o livro aberto numa linha nas telas sem capa
    lock_hint = true,           -- 4.8: tela de descanso com o rodapé "Bloqueado · como voltar"
    panel_tap_close = false,    -- 6.6.2: toque fora das áreas fecha o painel (desligado: só o Fechar das abas)
    panel_pages = true,         -- painel com páginas: Hoje, Semana, Tarefas
    language = "auto",          -- "auto" (o do KOReader) | "pt" | "en" | "es"
}
