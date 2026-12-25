-- 6.0: o bloqueio só usa o retrato preparado com o aparelho acordado.
-- Nada de disco (além da marca de etapa), banco de estatísticas, banco de
-- capas, histórico ou configurações de livros na hora de bloquear.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Safe = require("repouso_safe")
local lfs = require("lfs")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
local xray_calls
local RUI = {}
package.loaded["apps/reader/readerui"] = RUI
pcall(function() plug:init() end)
S.runScheduled()
plug:applyMode("full", nil, "lock") -- 7.27: instalação nova: Automática

local now = os.time()
local dir = plug:icsDir()
local CS = require("repouso_calendarstore")
local Mindwtr = require("repouso_mindwtr")
local Weather = require("repouso_weather")
CS.ensureDir(dir)

-- dados de tudo o que a tela de descanso pode mostrar
local url = "https://cal.exemplo/a.ics"
plug:setSetting("ics_urls", { url })
local function ics(summary)
    return "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:1\nDTSTART:" .. os.date("!%Y%m%dT%H%M%SZ", now + 3600)
        .. "\nDTEND:" .. os.date("!%Y%m%dT%H%M%SZ", now + 7200) .. "\nSUMMARY:" .. summary .. "\nEND:VEVENT\nEND:VCALENDAR\n"
end
Safe.writeFile(CS.cacheFileFor(dir, url), ics("Reunião"))
S.write(dir .. "/calendarios.txt", "# lista\n")
S.write(dir .. "/feriados.txt", os.date("%d/%m", now + 86400) .. " Feriado local\n")
local function weatherJson(t)
    return '{"latitude":-23.5,"current":{"temperature_2m":' .. t .. ',"weather_code":1},"daily":{"time":["'
        .. os.date("%Y-%m-%d", now) .. '"],"temperature_2m_max":[25],"temperature_2m_min":[15],"weather_code":[1],'
        .. '"precipitation_probability_max":[10],"sunrise":["06:00"],"sunset":["19:00"]}}'
end
-- (sem decodificador de JSON nos testes: o essencial do formato)
Weather.parse = function(text, at)
    local t = tostring(text):match('"temperature_2m":(%d+)')
    return t and { fetched_at = at, current = { temp = tonumber(t) }, daily = {}, hourly = {} } or nil
end
Safe.writeFile(Weather.cachePath(dir), weatherJson(20))
plug:setSetting("weather_lat", -23.5); plug:setSetting("weather_lon", -46.6)
plug:setSetting("mindwtr_url", "https://dav.exemplo/mw/")
Safe.writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize({
    { focused = true, status = "next", due = os.date("%Y-%m-%d", now), start = "", project = "Casa", title = "Lavar", id = "t1" },
}, now))
-- livros: um em leitura no histórico, com grifos e capa; outros para sugerir
local books = S.dir .. "/books"
local reading_file = books .. "/Autora - Em leitura.epub"
for i, f in ipairs({ reading_file, books .. "/Outra - Novo.epub", books .. "/Mais - Outro.epub" }) do
    S.write(f, "x")
    S.bookinfo[f] = { title = "Livro " .. i, authors = "Autora " .. i, has_cover = true,
        cover_bb = { getWidth = function() return 300 end, getHeight = function() return 450 end, free = function() end } }
end
S.history[1] = { file = reading_file, time = now - 600 }
require("repouso_bookadvisor").invalidate() -- a lista do início (sem livros) não vale
S.sidecars[reading_file] = { percent_finished = 0.4, doc_pages = 300,
    annotations = { { text = "Um grifo para o dia", pos0 = "a" } } }
for k, v in pairs({ screensaver_enabled = true, show_today_line = true, mindwtr_checklist_line = true,
    show_current = true, show_books = true, show_covers = true, show_stats = true, show_week_goal = true,
    daily_goal_min = 20, year_goal = 12, show_quote = true, show_tomorrow = true, show_battery_days = true }) do
    plug:setSetting(k, v)
end
S.write(S.dir .. "/settings/statistics.sqlite3", "SQLite format 3")
-- banco de estatísticas de mentira: conta as aberturas
local db_opens = 0
package.loaded["lua-ljsqlite3/init"] = { open = function()
    db_opens = db_opens + 1
    return { rowexec = function() return 900 end, exec = function() return { {} } end, close = function() end }
end }

-- o que conta como ler do disco no bloqueio
local ALLOWED = { "suspensao%.txt", "^/proc/", "%.log$", "repouso%-log" }
local function allowed(p)
    for _, pat in ipairs(ALLOWED) do if tostring(p):find(pat) then return true end end
    return false
end
local seen
local function watch()
    seen = {}
    local o_open, o_attr, o_dir = io.open, lfs.attributes, lfs.dir
    local DS, BIM, RH = require("docsettings"), require("bookinfomanager"), require("readhistory")
    local o_ds, o_has, o_bim = DS.open, DS.hasSidecarFile, BIM.getBookInfo
    local o_hist = RH.hist
    local function note(what) seen[#seen + 1] = what end
    io.open = function(p, ...) if not allowed(p) then note("io.open " .. tostring(p):gsub(S.dir, "~")) end return o_open(p, ...) end -- luacheck: ignore
    lfs.attributes = function(p, ...) if not allowed(p) then note("stat " .. tostring(p):gsub(S.dir, "~")) end return o_attr(p, ...) end
    lfs.dir = function(p) note("dir " .. tostring(p):gsub(S.dir, "~")); return o_dir(p) end
    DS.open = function(...) note("configurações de livro"); return o_ds(...) end
    DS.hasSidecarFile = function(...) note("configurações de livro"); return o_has(...) end
    BIM.getBookInfo = function(...) note("banco de capas"); return o_bim(...) end
    RH.hist = setmetatable({}, { __index = function(_, k) note("histórico"); return o_hist[k] end,
        __len = function() note("histórico"); return #o_hist end })
    return function()
        io.open, lfs.attributes, lfs.dir = o_open, o_attr, o_dir -- luacheck: ignore
        DS.open, DS.hasSidecarFile, BIM.getBookInfo, RH.hist = o_ds, o_has, o_bim, o_hist
    end
end
local function lock()
    local stop = watch()
    local ok, err = pcall(plug.showAsScreensaver, plug, {})
    stop()
    S.runScheduled()
    return ok, err
end

T.suite("6.0: primeiro bloqueio sem retrato: lê do disco e anota")
Main._step_dir_ok = true -- as pastas da marca de etapa já existem
local ok, err = lock()
T.ok(ok, "bloqueou: " .. tostring(err))
T.ok(#seen > 0, "sem retrato, leu do disco")
T.ok(type(Main.diag.lock_misses) == "table" and #Main.diag.lock_misses > 0, "o que faltou fica anotado")
T.eq(Safe.locking, false, "o modo de bloqueio termina junto")

local templates = { "full", "reading", "minimal", "quote", "cover" }
for _, where in ipairs({ "biblioteca", "livro aberto" }) do
    if where == "livro aberto" then
        plug.ui.document = { file = reading_file, getPageCount = function() return 300 end }
        plug.ui.getCurrentPage = function() return 150 end
        -- X-Ray simulado: cada chamada a ele é contada
        xray_calls = 0
        local function counted(fn) return function(...) xray_calls = xray_calls + 1; return fn(...) end end
        plug.ui.xray = {
            characters = { { name = "Ana", description = "A capitã." }, { name = "Beto", description = "O piloto." } },
            getCurrentDocPage = counted(function() return 150 end),
            getCurrentChapterIndex = counted(function() return 3 end),
            isEntityVisibleAtCurrentPosition = counted(function() return true end),
            resolveEntityState = counted(function(_, c) return "personagem", nil, c.description end),
        }
        plug:setSetting("lock_xray", true)
        RUI.instance = plug.ui -- o leitor está aberto
        T.ok(plug:isReading(), "lendo")
    end
    -- 6.6.5: estatísticas desligadas na tela de descanso de início; aqui ligadas
    plug:setHiddenIn("screensaver", "stats", false)
    for _, tpl in ipairs(templates) do
        plug:setSetting("lock_template", tpl)
        T.suite("6.0: " .. where .. ", modelo " .. tpl .. ": bloqueio só da memória")
        -- aparelho acordado: preparo (inclui o retrato do bloqueio)
        Main._snapshot_at = nil
        plug:_warmCaches()
        S.runScheduled()
        T.ok(Main._snapshot_at ~= nil, "retrato preparado")
        local xc = xray_calls
        ok, err = lock()
        T.ok(ok, "bloqueou: " .. tostring(err))
        T.eq(table.concat(seen, "; "), "", "nada lido do disco nem de bancos")
        if xc then T.eq(xray_calls, xc, "o X-Ray não é chamado no bloqueio") end
        T.eq(table.concat(Main.diag.lock_misses or {}, ","), "", "nada faltou")
        if tpl == "full" then
            -- o conteúdo continua lá, vindo da memória
            Safe.locking = true
            Main.lock_light = (where == "livro aberto") or nil
            local okc, ctx = pcall(plug.buildContext, plug, "screensaver")
            Main.lock_light = nil
            Safe.locking = false
            T.ok(okc, "contexto do bloqueio: " .. tostring(okc or ctx))
            if okc then
                T.ok(#ctx.events > 0, "agenda")
                T.ok(ctx.weather ~= nil, "clima")
                T.ok(ctx.current_book and ctx.current_book.title, "livro atual")
                T.ok(ctx.side_tasks or ctx.tasks_line, "tarefas")
                T.ok(ctx.stats ~= nil, "estatísticas (do preparo)")
                if where == "biblioteca" then
                    T.ok(#ctx.books > 0, "sugestões")
                    if ctx.books[1] then
                        Safe.locking = true
                        local c = ctx.getCover(ctx.books[1].file)
                        Safe.locking = false
                        T.ok(c ~= nil, "capa da sugestão pronta")
                    end
                else
                    T.eq(ctx.current_book.page, 150, "página atual vem do leitor")
                    T.ok(ctx.xray_people and #ctx.xray_people == 2, "personagens do X-Ray (preparados acordado)")
                end
            end
        end
    end
end

T.suite("6.0: dado novo gravado depois do retrato: o bloqueio lê o novo")
plug:_warmCaches(); S.runScheduled()
Safe.writeFile(Weather.cachePath(dir), weatherJson(31))
lock()
local misses = table.concat(Main.diag.lock_misses or {}, ",")
T.ok(misses:find("clima", 1, true) ~= nil, "o clima foi relido: " .. misses)
T.ok(Safe.unchanged(Weather.cachePath(dir), Weather._gen), "a memória ficou com o novo")
Safe.writeFile(CS.cacheFileFor(dir, url), ics("Outra reunião"))
lock()
misses = table.concat(Main.diag.lock_misses or {}, ",")
T.ok(misses:find("calendários", 1, true) ~= nil, "calendário regravado é relido: " .. misses)
Safe.locking = true
local evs = CS.upcoming(dir, { url }, 2, os.time())
Safe.locking = false
T.eq(evs[1] and evs[1].summary, "Outra reunião", "e mostra o evento novo")

T.suite("6.0: estatísticas no bloqueio sem livro aberto: nunca abre o banco")
plug.ui.document = nil
RUI.instance = nil
plug:_warmCaches(); S.runScheduled()
T.ok(db_opens > 0, "o preparo (acordado) consulta o banco")
local before = db_opens
for _ = 1, 3 do lock() end
T.eq(db_opens, before, "três bloqueios, nenhuma abertura do banco")

T.suite("6.0: diagnóstico")
plug:_warmCaches(); S.runScheduled()
lock()
local text = plug:diagnosticText()
T.ok(text:find("Retrato do bloqueio", 1, true) ~= nil, "linha do retrato no diagnóstico")
T.ok(text:find("tudo da memória", 1, true) ~= nil, "último bloqueio: tudo da memória")
Main.diag.lock_misses = { "clima" }
T.ok(plug:diagnosticText():find("lido na hora: clima", 1, true) ~= nil, "mostra o que foi lido na hora")

T.suite("6.0: configurações convertidas uma vez")
local store = Main._store()
local saved_data = {}
for k, v in pairs(store.data) do saved_data[k] = v end
for k in pairs(saved_data) do store.data[k] = nil end
T.eq(Main.migrateSettings(), 0, "instalação nova: convertida")
T.eq(store.data.language, nil, "instalação nova segue o idioma do KOReader")
T.eq(store.data.settings_version, Main.SETTINGS_VERSION, "versão guardada")
T.eq(Main.migrateSettings(), nil, "só uma vez")
for k in pairs(store.data) do store.data[k] = nil end
store.data.show_quote = true
store.data.countdowns = { 1 }
T.eq(Main.migrateSettings(), 0, "vindo de antes da 6.0: convertida")
T.eq(store.data.language, "pt", "quem já usava continua em português")
T.eq(store.data.countdowns, nil, "opção que saiu foi apagada")
T.eq(store.data.show_quote, true, "o resto fica")
for k in pairs(store.data) do store.data[k] = nil end
for k, v in pairs(saved_data) do store.data[k] = v end
