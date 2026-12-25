--[[--
Repouso default settings (6.1: moved out of main.lua).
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
    books_dir = nil,            -- nil = KOReader's home folder
    book_count = 3,
    show_covers = true,
    show_current = true,        -- "Reading now" widget
    next_source = "auto",       -- "auto" (Want to read + suggestions) | "tbr" (Want to read only) | "algo"
    tbr_collection = nil,       -- nil = detect (SimpleUI / "Quero ler" collection)
    theme = "auto",             -- "auto" (follows night mode) | "light" | "dark" | "sun" | "night_hours"
    night_from = 21,            -- dark theme at fixed hours: start
    night_to = 7,               -- ... and end
    max_scan = 400,
    keep_awake = "charging",    -- "never" | "charging" | "always"
    clock_size = "medium",
    clock_bold = true,
    clock_style = "classic",
    stand_style = "classic",    -- 7.10.1: desk clock: its style (with no choice, stand_dark follows Repouso)
    stand_next = true,         -- 7.11: desk clock: the next appointment line
    stand_minimal = false,     -- 7.11: desk clock: time only
    stand_angle = 0,            -- 7.10: desk clock: 0 upright, 90 or 270 landscape
    stand_layout = "line",      -- 7.16: desk clock: "line" (12:34) | "stack" (hours above minutes)
    stand_day = false,          -- 7.16: desk clock: the day band (today's appointments and tasks)
    stand_night = false,        -- 7.16: desk clock: night mode (dark, time only, low light)
    stand_night_from = 22,      -- ... from 22:00
    stand_night_to = 7,         -- ... to 7:00
    stand_night_light = 2,      -- ... and the light level
    lock_handnote = true,       -- 7.7: the newest handwritten note on the sleep screen
    handnote_lock_inkaway = true, -- 7.7: an image exported from Ink Away also counts
    handnote_to_inkaway = true, -- 7.7: copy of the pages in the Ink Away library
    handnote_inkaway_notebook = true, -- 7.7: in Ink Away, opens the Repouso notebook
    handnote_app = "auto",      -- 7.6.9: "auto" (Ink Away, if installed) | "repouso"
    handnote_paper = "lines",   -- 7.6.9: handwritten note: "lines" | "grid" | "dots" | "blank"
    handnote_pen = 2,           -- ... and the pen (1 fine, 2 medium, 3 thick)
    custom_lock = nil,          -- 7.6.8: Custom mode: sleep screen sections (list)
    custom_panel = nil,         -- ... and the panel's
    custom_order = "agenda",    -- ... and what comes first ("agenda" | "books")
    eink_notes = true,          -- 7.6.7: notes in the Folha design (time in a column, no box)
    eink_highlight = true,      -- 7.6.7: highlights in the Folha design
    sheet_quote = true,         -- 7.6.7: the highlight of the day in the Folha's spare room
    countdown_show = true,      -- 7.6.7: the countdown on the screens (Day in bands, Month)
    band_titles = true,         -- 7.6.3: section titles as bands (rule + grey label), as in Folha
    month_week_start = "sun",   -- 7.6.5: month calendar: week starts on Sunday ("sun") or Monday ("mon")
    month_week_numbers = false,
    -- 7.6.0: "serif" (Noto Serif, like EinkDashboard) | "ui" (KOReader's)    -- 7.6.0: "classic" | "flip" |
    -- "module"
    font_family = "serif",
    show_battery = true,
    show_weather = true,
    weather_city = nil,         -- displayed name
    weather_lat = nil,
    weather_lon = nil,
    weather_refresh_hours = 2,
    weather_provider = "auto",  -- "auto" (Pirate Weather if there is a key) | "openmeteo" | "pirate"
    pirate_key = nil,           -- typed on the Kindle; or in repouso/pirateweather.txt
    forecast_days = 3,          -- forecast columns (days after today)
    -- sections
    show_agenda = true,
    show_books = true,
    section_order = "agenda",   -- "agenda" (agenda on top) | "books" (books on top)
    show_stats = true,          -- time read today / streak / time left
    show_quote = true,          -- highlighted passage of the day
    show_calendar_tags = true,  -- calendar label on each event
    tap_actions = true,         -- tapping a book opens it; tapping the agenda shows the week
    -- 6.1: seconds to tap the sleep screen on wake (6.6: 0 = closes at once, the default)
    lock_tap_secs = 0,
    update_check = true,        -- check for a new plugin version (once a day, with Wi-Fi)
    show_icons = true,          -- weather icons
    daily_goal_min = 30,        -- daily reading goal (0 = off)
    show_today_line = true,     -- "3 events today · next 14:00 ..." under the date
    reminder_min = 15,          -- reminder before events (panel; 0 = off)
    screensaver_today_only = false, -- sleep screen: only today's agenda, larger text
    panel_stats_style = "bars", -- 6.6.5: panel: "bars" (Your reading as bars) or "cards"
    reading_cards = true,       -- panel: Today / Daily average / Streak cards
    show_plugins_line = true,   -- 6.5: panel: "Review 4 highlights · Daily note: 3 tasks · 2 saved"
    obsidian_vault = nil,       -- 6.5: Obsidian vault folder on the Kindle (daily note)
    obsidian_cloud = nil,       -- 6.6: Cloud storage server used to sync the vault: { name, address }
    obsidian_remote = nil,      -- 6.6: vault folder on that server ("/Obsidian")
    obsidian_note = nil,        -- 6.6.1: a single note from that folder ("Kindle.md"); nil = the whole folder
    weather_graph = true,       -- weather block: chart of the next 12 h instead of the days
    -- Mindwtr tasks (WebDAV sync; 7.3: reads and writes data.json through the queue)
    mindwtr_cloud = nil,        -- Cloud storage server: { name, address } (no password)
    mindwtr_folder = nil,       -- Mindwtr folder on that server ("/mindwtr")
    mindwtr_url = nil,          -- manual setup: Mindwtr WebDAV folder (or the data.json address)
    mindwtr_user = nil,
    mindwtr_pass = nil,
    mindwtr_today_line = true,  -- "2 tasks for today" in today's summary
    mindwtr_in_agenda = true,
    week_page_strip = true,     -- 7.0.2: 7-day band at the top of the Week page
    -- 7.0.2: projects (with progress) on the Tasks page   -- tasks with a due date also show in the agenda
    tasks_page_projects = true,
    mindwtr_checklist_line = true, -- pending items of the focused task's list, under the tasks
    show_holidays = true,       -- national holidays in the agenda (computed, no network)
    locked_clock = "lock",      -- sleep screen: "lock" (locked at), "none" (no time), "clock"
    weather_alerts = true,      -- heat/cold (and very high UV) warning instead of feels-like and humidity
    alert_hot = 35,
    alert_cold = 8,
    partial_clock = true,       -- panel: each minute refreshes only the clock band
    battery_saver = "auto",     -- panel: "off" | "on" | "auto" (unplugged and low on battery)
    battery_saver_below = 20,   -- "auto": turns on with battery at N % or less
    news_font = 3,              -- news reading font (index in Panels.NEWS_FONTS)
    news_justify = false,       -- news reading: justified text
    news_save_comment = false,  -- 5.3: Save asks for a comment (7.29: only for those who had turned it on)
    news_keep_days = 3,         -- 7.25: read only; there is a single age limit, in `news_max_age` (Dashboard:newsAge)
    news_prefetch = true,       -- gradually downloads the full text of new headlines (Wi-Fi already on)
    news_prefetch_max = 8,      -- ... up to this many at a time
    news_spacing = "normal",    -- news reading: "compact" | "normal" | "wide"
    mindwtr_last = 0,           -- last successful download
    -- 3.5
    morning_summary = false,    -- day summary on the first screen of the morning (7.25: off initially)
    show_week_goal = true,      -- sleep screen: the week's reading against the goal
    travel_mode = false,        -- no weather and no automatic downloads
    show_lock_time = false,     -- time of the last lock in the panel's corner
    lock_slow_ms = 2000,        -- above this, the warning shows even when off
    -- 3.7
    show_week_strip = true,     -- panel: the 7 days with a dot where there is an event
    side_tasks = true,          -- today's tasks (name) beside the weather, below the clock
    panel_focus = "normal",     -- 5.7: "tasks" = panel with tasks featured (without the books)
    footer_lift = 0,            -- footer: move up in steps of 2% of the height (0–5)
    footer_gap = 1,             -- space between content and footer: 0 small, 1 medium, 2 large
    task_reminder = true,       -- "In 10 min" reminder also for tasks with a time
    hide_words = nil,           -- text: words that hide events from the screen ("aniversário, …")
    hide_on_panel = nil,        -- { weather = true, ... }: sections hidden only on the panel
    hide_on_lock = nil,         -- ... and only on the sleep screen (locked)
    -- 3.9
    lock_section_order = "same", -- sleep screen: "same" (as on the panel) | "agenda" | "books"
    -- 3.10
    hide_declined = true,       -- hides invitations you declined
    show_tomorrow = false,      -- at night (18:00 to 5:00), on the sleep screen: "Tomorrow: 08:00 Meeting"
    show_battery_days = true,   -- "~12 days" beside the battery on the sleep screen
    battery_log = nil,          -- { {t, cap}, ... } samples on wake (unplugged)
    -- 4.0
    quote_source = "recent",    -- highlight of the day: "recent" (recent books) | "current" (current book only)
    quote_lines = 4,            -- 5.5: passage of the day with up to N lines (2, 3 or 4)
    quote_show_book = true,     -- 5.5: the book and author below the passage
    auto_quiet = true,          -- 5.6: crash in the middle of a preparation: pauses preparations until restart
    -- 5.6: chapter characters (X-Ray) on the sleep screen (6.3: on initially, like the other sections)
    lock_xray = true,
    -- 6.2: options of the sleep screen layouts
    lock_agenda_focus = false,  -- featured agenda: the next 2 appointments in large text (Minimal and Almanac)
    quote_rotate = false,       -- rotating highlight: a different passage at each lock (instead of one a day)
    almanac_sun = true,         -- Almanac: sunrise and sunset, moon phase and next holiday
    almanac_season = true,     -- 6.6: season of the year in the Almanac (instead of the moon)
    almanac_holiday = true,
    almanac_moon = true,       -- 7.0.6: the moon is back (at night and on full and new moons)
    almanac_news = true,       -- 7.0.5: news headlines (RSS) in the Almanac
    -- sleep screen: "full" | "cover" | "minimal" | "quote" (highlight of the day)
    lock_template = "full",
    font_size = "medium",       -- "small" | "medium" | "large"
    year_goal = 0,              -- books per year (0 = no goal)
    lock_open_book = true,      -- 7.9: the open book on one line on screens without a cover
    lock_hint = true,           -- 4.8: sleep screen with the "Locked · how to return" footer
    panel_tap_close = false,    -- 6.6.2: tapping outside the areas closes the panel (off: only Close on the tabs)
    language = "auto",          -- "auto" (KOReader's) | "pt" | "en" | "es"
}
