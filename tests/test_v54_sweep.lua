-- 5.4: sweep. Opens each menu item (text, checked, enabled, action) and
-- each window in various states (empty, configured, dark theme, English).
-- None may fail.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Safe = require("repouso_safe")

-- KOReader windows the tests do not have: open and keep the data
for _, mod in ipairs({ "ui/widget/spinwidget", "ui/widget/pathchooser", "ui/widget/textviewer",
    "ui/widget/doublespinwidget", "ui/widget/datetimewidget", "ui/widget/multiinputdialog",
    "ui/widget/radiobuttonwidget", "ui/widget/keyvaluepage", "ui/widget/filechooser" }) do
    if not package.preload[mod] and not package.loaded[mod] then
        package.loaded[mod] = { new = function(_, o) o = o or {}; o.onCloseWidget = o.onCloseWidget or function() end; return o end,
            extend = function(self, o) return setmetatable(o or {}, { __index = self }) end }
    end
end

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

local errors = {}
-- an error swallowed by the protection also counts
local touched = 0
local function guard(where, fn, ...)
    touched = touched + 1
    Safe.last_error = nil
    local ok, err = xpcall(fn, debug.traceback, ...)
    if not ok then errors[#errors + 1] = where .. ": " .. tostring(err):sub(1, 400) end
    if Safe.last_error then errors[#errors + 1] = where .. " (engolido): " .. tostring(Safe.last_error):sub(1, 400) end
    return ok
end

-- actions that cannot run here (restart, open real files)
local SKIP = { ["Reiniciar o KOReader"] = true }

local function walk(items, path, depth, seen)
    if type(items) ~= "table" or depth > 9 then return end
    for i, it in ipairs(items) do
        if type(it) == "table" then
            local name = tostring(it.text or ("#" .. i))
            if it.text_func then guard(path .. " › text_func " .. name, function() name = tostring(it.text_func()) end) end
            local here = path .. " › " .. name
            if COLLECT then COLLECT[name] = true end -- luacheck: ignore
            if ALLPT then ALLPT[name] = true end -- luacheck: ignore
            if it.checked_func then guard(here .. " (marcado)", it.checked_func) end
            if it.enabled_func then guard(here .. " (ativo)", it.enabled_func) end
            if it.help_text_func then guard(here .. " (ajuda)", it.help_text_func) end
            local subs = it.sub_item_table
            if it.sub_item_table_func then guard(here .. " (submenu)", function() subs = it.sub_item_table_func() end) end
            if subs then
                walk(subs, here, depth + 1, seen)
            elseif it.callback and not SKIP[name] and not seen[it] then
                seen[it] = true
                local tm = { updateItems = function() end, closeMenu = function() end, backToUpperMenu = function() end,
                    item_table = items }
                guard(here .. " (toque)", it.callback, tm)
                if KEEP_LANG then require("repouso_i18n").setLanguage(KEEP_LANG) end -- luacheck: ignore
                S.runScheduled()
                -- windows opened by tap: triggers close and discards
                for _, w in ipairs(S.shown or {}) do
                    if type(w) == "table" and w.onCloseWidget then pcall(w.onCloseWidget, w) end
                end
                S.shown = {}
            end
            if it.hold_callback then guard(here .. " (toque longo)", it.hold_callback, { updateItems = function() end }) end
        end
    end
end

local function sweep(label)
    local mi = {}
    guard(label .. ": montar o menu", plug.addToMainMenu, plug, mi)
    if mi.repouso then walk(mi.repouso.sub_item_table, label, 0, {}) end
end

T.suite("5.4: todos os itens do menu, sem configuração")
sweep("vazio")
T.ok(touched > 200, "percorreu o menu: " .. touched .. " chamadas")
T.eq(#errors, 0, "nenhum erro: " .. table.concat(errors, "\n"))

T.suite("5.4: todos os itens do menu, configurado")
errors = {}
plug:setSetting("ics_urls", { "https://cal.exemplo/a.ics" })
plug:setSetting("weather_lat", -23.5); plug:setSetting("weather_lon", -46.6); plug:setSetting("weather_city", "Cidade")
plug:setSetting("mindwtr_url", "https://dav.exemplo/mw/")
plug:setSetting("lock_template_by_time", true)
plug:setSetting("theme", "dark")
plug:setSetting("battery_saver", true)
sweep("configurado")
T.eq(#errors, 0, "nenhum erro: " .. table.concat(errors, "\n"))

T.suite("5.4: menu em inglês")
errors = {}
local I18n = require("repouso_i18n")
I18n.setLanguage("en")
COLLECT = {} -- luacheck: ignore
KEEP_LANG = "en" -- luacheck: ignore
sweep("en")
KEEP_LANG = nil -- luacheck: ignore
local PT_HINT = { "ção", "ões", "ã", "é", "í", "ó", "ú", "ê", "ô", " de ", " do ", " da ", " em ", "Mostrar", "Usar",
                  "Atualizar", "Mostra", "livro", "Tarefas", "Notícias", "desligad", "ligad", "Quantidade", "Pasta" }
local untranslated = {}
for name in pairs(COLLECT) do -- luacheck: ignore
    for _, h in ipairs(PT_HINT) do
        if name:find(h, 1, true) then untranslated[#untranslated + 1] = name; break end
    end
end
table.sort(untranslated)
if os.getenv("SHOW_PT") then for _, n in ipairs(untranslated) do print("PT", n) end end
local leftover = {}
for _, n in ipairs(untranslated) do if n ~= "Português" then leftover[#leftover + 1] = n end end
T.eq(#leftover, 0, "menu inteiro em inglês: " .. table.concat(leftover, " | "))
COLLECT = nil -- luacheck: ignore
I18n.setLanguage("pt")
T.eq(#errors, 0, "nenhum erro: " .. table.concat(errors, "\n"))

T.suite("5.4: todas as janelas, com cada botão")
errors = {}
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local now = os.time()
local ev = { summary = "Reunião", start = now + 3600, finish = now + 7200, location = "Sala", description = "<b>x</b> &amp; y",
    calendar = "Trabalho" }
local item = { title = "Manchete", feed = "Jornal", group = "Esporte", link = "https://j.exemplo/1", key = "k1",
    time = now - 600, summary = "Resumo." }
local NET = { ["Atualizar"] = true, ["Completo"] = true, ["Feita ✓"] = true, ["Amanhã"] = true, ["Atualizar agora"] = true,
    ["Update"] = true }
local function pressAll(pop, label, depth)
    if type(pop) ~= "table" or depth > 1 then return end
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do
        if b.callback and b.enabled ~= false and not NET[b.text] then
            guard(label .. " › botão " .. tostring(b.text), b.callback, pop)
            S.runScheduled()
            S.shown = {}
        end
    end
    -- pagination and tap on the page items
    if pop.goPage then guard(label .. " › página 2", pop.goPage, pop, 2) end
    for _, w in ipairs(pop.pages and pop.pages[pop.page] or {}) do
        if type(w) == "table" and w.tap_callback then
            guard(label .. " › toque num item", w.tap_callback); S.runScheduled(); S.shown = {}
            break
        end
    end
end
local opens = {
    { "clima", function() return Panels.showWeather(plug) end },
    { "evento", function() return Panels.showEvent(plug, ev) end },
    { "agenda", function() return Panels.showAgenda(plug) end },
    { "livro", function() return Panels.showBook(plug, TESTDIR .. "/livro.epub", true) end },
    { "nota do livro", function() return Panels.showBookNote(plug, TESTDIR .. "/livro.epub") end },
    { "bateria", function() return Panels.showBattery(plug) end },
    { "notícias", function() return Panels.showNews(plug) end },
    { "salvas", function() return Panels.showSaved(plug) end },
    { "notícia", function() return Panels.showNewsText(plug, item, "Texto.\n\nOutro parágrafo.", true) end },
    { "grupos", function() return Panels.showNewsGroups(plug) end },
    { "semana", function() return Panels.showReadingWeek(plug) end },
    { "hoje", function() return Panels.showReadingToday(plug) end },
    { "sequência", function() return Panels.showStreak(plug) end },
    { "mês", function() return Panels.showMonth(plug, 0) end },
    { "mês anterior", function() return Panels.showMonth(plug, -1) end },
    { "tarefa", function() return Panels.showTaskDetails(plug, { title = "Lavar", order = 1 }, now) end },
    { "tarefas", function() return Panels.showTasks(plug) end },
    { "projetos", function() return Panels.showProjects(plug) end },
    { "projeto", function() return Panels.showProject(plug, { title = "Casa", done = 1, total = 3 }) end },
    { "atualização", function() return Panels.showUpdate(plug, "9.9.9", "5.4.0", "## 9.9.9\n- novidade", function() end) end },
}
for _, dark in ipairs({ false, true }) do
    plug:setSetting("theme", dark and "dark" or "light")
    for _, o in ipairs(opens) do
        local pop
        local label = (dark and "escuro " or "") .. o[1]
        guard(label, function() pop = o[2]() end)
        S.runScheduled()
        pressAll(pop, label, 0)
        if type(pop) == "table" and pop.onCloseWidget then guard(label .. " › fechar", pop.onCloseWidget, pop) end
        S.shown = {}
    end
end
T.eq(#errors, 0, "nenhum erro: " .. table.concat(errors, "\n"))

T.suite("5.4: todas as janelas, com dados")
errors = {}
local Weather = require("repouso_weather")
local Mindwtr = require("repouso_mindwtr")
local RSS = require("repouso_rss")
local HttpClient = require("repouso_http")
local Wsafe = require("repouso_safe")
local dir = plug:icsDir()
os.execute("mkdir -p '" .. dir .. "/.cache'")
-- agenda: a local .ics with an event today, tomorrow, all-day and recurring
local function ymd(t) return os.date("%Y%m%d", t) end
local function ymdhm(t) return os.date("%Y%m%dT%H%M00", t) end
Wsafe.writeFile(dir .. "/agenda.ics", table.concat({
    "BEGIN:VCALENDAR", "VERSION:2.0",
    "BEGIN:VEVENT", "UID:1", "SUMMARY:Reunião longa com nome comprido " .. string.rep("x", 60), "LOCATION:Sala 3",
    "DTSTART:" .. ymdhm(now + 3600), "DTEND:" .. ymdhm(now + 7200), "DESCRIPTION:Pauta\\nitem 1", "END:VEVENT",
    "BEGIN:VEVENT", "UID:2", "SUMMARY:Feriado", "DTSTART;VALUE=DATE:" .. ymd(now + 86400), "END:VEVENT",
    "BEGIN:VEVENT", "UID:3", "SUMMARY:Toda semana", "DTSTART:" .. ymdhm(now - 7 * 86400), "DURATION:PT1H",
    "RRULE:FREQ=WEEKLY", "END:VEVENT",
    "END:VCALENDAR" }, "\r\n"))
-- weather
local raw = {
    current = { temperature_2m = 22, weather_code = 61, relative_humidity_2m = 80, wind_speed_10m = 12, apparent_temperature = 24 },
    daily = { time = {}, temperature_2m_max = {}, temperature_2m_min = {}, precipitation_sum = {}, weather_code = {},
        precipitation_probability_max = {}, sunrise = {}, sunset = {} },
    hourly = { time = {}, temperature_2m = {}, precipitation_probability = {}, precipitation = {}, weather_code = {} },
}
for d = 0, 6 do
    local t = now + d * 86400
    raw.daily.time[#raw.daily.time + 1] = os.date("%Y-%m-%d", t)
    raw.daily.temperature_2m_max[#raw.daily.temperature_2m_max + 1] = 25 + d
    raw.daily.temperature_2m_min[#raw.daily.temperature_2m_min + 1] = 15
    raw.daily.precipitation_sum[#raw.daily.precipitation_sum + 1] = d
    raw.daily.weather_code[#raw.daily.weather_code + 1] = ({ 0, 2, 3, 45, 61, 80, 95 })[d + 1]
    raw.daily.precipitation_probability_max[#raw.daily.precipitation_probability_max + 1] = d * 15
    raw.daily.sunrise[#raw.daily.sunrise + 1] = os.date("%Y-%m-%dT06:00", t)
    raw.daily.sunset[#raw.daily.sunset + 1] = os.date("%Y-%m-%dT18:30", t)
end
for h = 0, 47 do
    local t = now + h * 3600
    raw.hourly.time[#raw.hourly.time + 1] = os.date("%Y-%m-%dT%H:00", t)
    raw.hourly.temperature_2m[#raw.hourly.temperature_2m + 1] = 18 + h % 10
    raw.hourly.precipitation_probability[#raw.hourly.precipitation_probability + 1] = (h * 7) % 100
    raw.hourly.precipitation[#raw.hourly.precipitation + 1] = h % 3
    raw.hourly.weather_code[#raw.hourly.weather_code + 1] = 61
end
local origDJ = HttpClient.decodeJSON
HttpClient.decodeJSON = function() return raw end
local wdata = Weather.parse("x", now)
HttpClient.decodeJSON = origDJ
local origWL = Weather.load
Weather.load = function() return wdata end
-- tasks
local today = os.date("%Y-%m-%d", now)
Wsafe.writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize({
    { focused = true, status = "next", due = today, start = "", project = "Casa", title = "Lavar a louça", id = "t1" },
    { focused = false, status = "inbox", due = "", start = "", project = "", title = string.rep("Tarefa comprida ", 10), id = "t2" },
    { focused = false, status = "waiting", due = os.date("%Y-%m-%d", now - 86400 * 3), start = "", project = "Trabalho", title = "Atrasada", id = "t3" },
}, now))
Mindwtr.invalidate()
-- news
Wsafe.writeFile(RSS.cachePath(dir), RSS.serialize({ fetched_at = now, items = {
    { group = "Esporte", feed = "Jornal", time = now - 600, title = "Manchete", summary = "Resumo", link = "https://j.exemplo/1", key = "k1" },
    { group = "Esporte", feed = "Jornal", time = now - 7200, title = string.rep("Longa ", 30), summary = "", link = "https://j.exemplo/2", key = "k2" },
} }))
pcall(RSS.invalidate)
require("repouso_calendarstore").invalidate()
for _, dark in ipairs({ false, true }) do
    plug:setSetting("theme", dark and "dark" or "light")
    for _, o in ipairs(opens) do
        local pop
        local label = "com dados " .. (dark and "escuro " or "") .. o[1]
        guard(label, function() pop = o[2]() end)
        S.runScheduled()
        pressAll(pop, label, 0)
        if type(pop) == "table" and pop.onCloseWidget then guard(label .. " › fechar", pop.onCloseWidget, pop) end
        S.shown = {}
    end
end
-- the panel and the sleep screen, all layouts and times
for _, tpl in ipairs({ "full", "cover", "minimal", "quote" }) do
    plug:setSetting("lock_template", tpl)
    for _, mode in ipairs({ "standby", "screensaver" }) do
        guard("contexto " .. tpl .. " " .. mode, function()
            local ctx = plug:buildContext(mode)
            require("repouso_view").build(ctx)
        end)
    end
end
plug:setSetting("lock_template", nil)
Weather.load = origWL
T.eq(#errors, 0, "nenhum erro: " .. table.concat(errors, "\n"))
-- the data reached the windows (otherwise the sweep above proves nothing)
Weather.load = function() return wdata end
local function textsOf(w, out, depth)
    out = out or {}; depth = depth or 0
    if type(w) ~= "table" or depth > 30 then return out end
    if type(w.text) == "string" then out[#out + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, out, depth + 1) end
    return out
end
local function allText(pop)
    local t = {}
    for _, pg in ipairs(pop and pop.pages or {}) do for _, x in ipairs(textsOf(pg)) do t[#t + 1] = x end end
    return table.concat(t, " | ")
end
local ag = Panels.showAgenda(plug)
T.ok(allText(ag):find("Reunião longa", 1, true), "agenda com o evento do .ics")
for _, b in ipairs(ag.buttons or {}) do T.ok(b.text ~= "Tarefas", "7.34: sem o botão Tarefas, que tem a sua aba") end
T.ok(ag.buttons and #ag.buttons == 1, "7.34: só Atualizar")
local tk = Panels.showTasks(plug)
T.ok(allText(tk):find("Lavar a louça", 1, true), "tarefas do cache")
plug:setSetting("news_groups", { "Esporte" })
local nw = Panels.showNews(plug)
T.ok(allText(nw):find("Manchete", 1, true), "notícias do cache")
local wt = Panels.showWeather(plug)
T.ok(#allText(wt) > 20, "clima com conteúdo")
Weather.load = origWL

T.suite("5.4: nomes de coleção em maiúsculas acentuadas")
local Tbr = require("repouso_tbr")
T.eq(Tbr._normalize("PRÓXIMAS LEITURAS"), "proximasleituras", "maiúsculas acentuadas viram minúsculas sem acento")
T.eq(Tbr._normalize("ÇÃO"), "cao", "Ç e Ã")

T.suite("5.4: tradução de textos montados na hora")
local I = require("repouso_i18n")
I.setLanguage("en")
T.eq(I.dynamic("Calor a partir de 32°"), "Heat from 32°", "número no meio")
T.eq(I.dynamic("Meta diária: 45 min"), "Daily goal: 45 min", "rótulo e valor com número")
T.eq(I.dynamic("Cidade: Lugar Qualquer"), "City: Lugar Qualquer", "valor do usuário fica como está")
T.eq(I.dynamic("Texto que não existe: x"), "Texto que não existe: x", "sem tradução fica inteiro")
T.eq(I.dynamic("Economia de bateria: automática (até 20%)"), "Battery saver: automatic (below 20%)", "porcentagem")
I.setLanguage("es")
T.eq(I.dynamic("Letra: com serifa (Noto Serif)"), "Letra: con serifa (Noto Serif)", "rótulo igual nas duas línguas")
I.setLanguage("pt")
T.eq(I.dynamic("Calor a partir de 32°"), "Calor a partir de 32°", "português não muda")

T.suite("5.4: configurações corrompidas (tipos errados) não quebram nada")
errors = {}
local BAD = { number = "abc", table = "x", boolean = "talvez", string = 42 }
for k, v in pairs(Main.DEFAULTS) do
    plug:setSetting(k, BAD[type(v)])
end
-- and those that have no default but are used
for _, k in ipairs({ "news_groups", "news_read", "hide_words", "hide_on_panel", "hide_on_lock", "battery_log",
                     "year_goal", "week_goal_min", "lock_template", "skipped_books", "mindwtr_queue", "news_keep_days" }) do
    plug:setSetting(k, "x")
end
sweep("corrompido")
for _, o in ipairs(opens) do
    local pop
    guard("corrompido " .. o[1], function() pop = o[2]() end)
    S.runScheduled()
    if type(pop) == "table" and pop.onCloseWidget then guard("corrompido " .. o[1] .. " › fechar", pop.onCloseWidget, pop) end
    S.shown = {}
end
for _, mode in ipairs({ "standby", "screensaver" }) do
    guard("corrompido contexto " .. mode, function()
        require("repouso_view").build(plug:buildContext(mode))
    end)
end
guard("corrompido bloqueio", function() plug:showAsScreensaver({}) end)
S.runScheduled()
if os.getenv("SHOW_ERR") then for _, e in ipairs(errors) do print("ERR", e:sub(1, 300)) end end
T.eq(#errors, 0, "nenhum erro: " .. #errors)

T.suite("5.4: caches corrompidos (gravação cortada, lixo) não quebram nada")
errors = {}
for k in pairs(Main.DEFAULTS) do plug:setSetting(k, nil) end
plug:setSetting("ics_urls", { "https://cal.exemplo/a.ics" })
plug:setSetting("weather_lat", -23.5); plug:setSetting("weather_lon", -46.6)
plug:setSetting("mindwtr_url", "https://dav.exemplo/mw/")
plug:setSetting("news_groups", { "Esporte" })
local paths = { Weather.cachePath(dir), RSS.cachePath(dir), Mindwtr.cachePath(dir), Mindwtr.projectsPath(dir),
                Mindwtr.detailsPath(dir), dir .. "/a.ics" }
local originals = {}
for i, p in ipairs(paths) do
    local f = io.open(p, "rb"); originals[i] = f and f:read("*a") or ""; if f then f:close() end
end
local variants = {
    function() return "" end,
    function(o) return o:sub(1, math.floor(#o / 2)) end,
    function() return "\0\255\254lixo\n\n{{{[[[\n" .. string.rep("x", 3000) end,
    function(o) return (o:gsub("%d", "9")) end,
}
for vi, make in ipairs(variants) do
    for i, p in ipairs(paths) do
        local f = io.open(p, "wb"); if f then f:write(make(originals[i])); f:close() end
    end
    pcall(Main.invalidateCaches)
    pcall(function() require("repouso_calendarstore").invalidate() end)
    for _, o in ipairs(opens) do
        local pop
        guard("cache " .. vi .. " " .. o[1], function() pop = o[2]() end)
        S.runScheduled()
        if type(pop) == "table" and pop.onCloseWidget then guard("cache " .. vi .. " " .. o[1] .. " › fechar", pop.onCloseWidget, pop) end
        S.shown = {}
    end
    for _, mode in ipairs({ "standby", "screensaver" }) do
        guard("cache " .. vi .. " contexto " .. mode, function()
            require("repouso_view").build(plug:buildContext(mode))
        end)
    end
    guard("cache " .. vi .. " bloqueio", function() plug:showAsScreensaver({}) end)
    guard("cache " .. vi .. " pré-cálculo", function() plug:warmCaches() end)
    S.runScheduled()
end
for i, p in ipairs(paths) do
    local f = io.open(p, "wb"); if f then f:write(originals[i]); f:close() end
end
if os.getenv("SHOW_ERR") then for _, e in ipairs(errors) do print("ERR", e:sub(1, 300)) end end
T.eq(#errors, 0, "nenhum erro: " .. #errors)

T.suite("5.4: janelas em inglês")
do
    I.setLanguage("en")
    local seen = {}
    local found = {}
    local DATA = { "Reunião", "livro" } -- test sample data, not plugin texts
    -- the holidays are Brazil's and appear with the local name, on the day they fall
    for y = 0, 1 do
        for _, h in ipairs(require("repouso_holidays").year(os.date("*t").year + y)) do DATA[#DATA + 1] = h.name end
    end
    for _, o in ipairs(opens) do
        local pop
        pcall(function() pop = o[2]() end)
        S.runScheduled()
        for _, x in ipairs(textsOf(pop)) do
            if type(x) == "string" and not seen[x] then
                for _, h in ipairs(PT_HINT) do
                    if x:find(h, 1, true) then
                        seen[x] = true
                        local data = false
                        for _, d in ipairs(DATA) do if x:find(d, 1, true) then data = true end end
                        if not data then found[#found + 1] = o[1] .. ": " .. x:sub(1, 80) end
                        break
                    end
                end
            end
        end
        if type(pop) == "table" then
            for _, b in ipairs(pop.buttons or {}) do
                if b.text and not seen[b.text] then
                    for _, h in ipairs(PT_HINT) do if b.text:find(h, 1, true) then seen[b.text] = true; found[#found + 1] = o[1] .. " botão " .. b.text; break end end
                end
            end
        end
        S.shown = {}
    end
    I.setLanguage("pt")
    T.eq(#found, 0, "janelas sem português: " .. table.concat(found, " | "))
end
