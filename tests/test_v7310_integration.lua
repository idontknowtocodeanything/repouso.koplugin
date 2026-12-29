-- 7.31: Repouso with the integrated plugins and services.
local T = require("testlib")
local S = require("stubs")
local lfs = require("libs/libkoreader-lfs")
package.preload["json"] = function() return require("json_mini") end

-- ------------------------------------------------ their files and modules
local DATA = TESTDIR
local INK = DATA .. "/ink away"
local FILES = {
    [DATA .. "/settings/simpleui/sui_settings.lua"] = 'return { simpleui_streak_frozen_dates = { "2026-12-01" }, simpleui_quero_ler = {} }',
    [DATA .. "/settings/bookshelf.lua"] = "return { shelves = {} }",
    [DATA .. "/settings/cloudstorage.lua"] = 'return { cs_servers = { { name = "Nuvem", type = "webdav", address = "https://n.exemplo/dav", username = "ana", password = "x", url = "/" } } }',
    [DATA .. "/books/Ilha.epub"] = "livro",
    [DATA .. "/books/Ilha.sdr/srs_review_data.lua"] = "return { cards = {} }",
    [INK .. "/Desenho.inkaway"] = "return { v = 2, w = 600, h = 800, pages = { { id = 1, ops = {} } } }",
    [INK .. "/exports/folha.png"] = "png",
    [DATA .. "/clipboard/tomedown/Ilha.md"] = "---\ntomedown: 1\ntitle: Ilha\n---\n",
    [DATA .. "/plugins/rssreader.koplugin/rssreader_local_defaults.lua"] = "return { accounts = {} }",
    [DATA .. "/plugins/page_scrubber.koplugin/main.lua"] = "",
    [DATA .. "/cache/Storefront/storefront_plugins.json"] = "{}",
}
for p, text in pairs(FILES) do S.write(p, text) end
local BOOK = DATA .. "/books/Ilha.epub"
for k, v in pairs({
    plugins_disabled = { terminal = true }, page_scrubber_review_mode = "all", inkaway_library_dir = INK,
    tomedown = { exports = { [BOOK] = { base = "Ilha" } } }, statistics = { is_enabled = true, max_sec = 120 },
    screensaver_type = "cover", screensaver_delay = "disable", bookshelf_hero = { a = 1 }, simpleui_bar = { "home" },
}) do S.settings[k] = v end
local saves = {}
for _, m in ipairs({ "saveSetting", "delSetting", "makeTrue", "makeFalse", "flipNilOrTrue", "toggle", "flush" }) do
    G_reader_settings[m] = function(_, k) saves[#saves + 1] = m .. " " .. tostring(k) end
end

-- everything written or deleted outside Repouso's folder and settings is recorded
local touched = {}
local function mine(p)
    p = tostring(p)
    return p:find(DATA .. "/repouso", 1, true) == 1 or p:find(DATA .. "/settings/repouso", 1, true) == 1
        or p:find(DATA, 1, true) ~= 1 -- (/tmp and the plugin folder itself)
end
local function spy(t, name, writes)
    local real = t[name]
    t[name] = function(p, a, ...)
        if (not writes or writes(a)) and not mine(p) then touched[#touched + 1] = name .. " " .. tostring(p) end
        return real(p, a, ...)
    end
end
spy(io, "open", function(mode) return type(mode) == "string" and mode:find("[wa+]") ~= nil end)
spy(os, "remove"); spy(os, "rename"); spy(lfs, "mkdir"); spy(lfs, "touch")

local quick, kit_calls = {}, 0
local MODS = {
    ["features/sui_quickactions"] = { register = function(d) quick[d.id] = d end },
    ["infra/sui_config"] = { isNerdIcon = function() return true end, invalidateTabsCache = function() end },
    ["infra/stats/sui_stats_streak"] = { getFrozenDatesInRange = function() return { "2026-12-01" } end },
    ["engines/sui_screen_engine"] = {},
    ["lib/bookshelf_module_kit"] = { plugin = function() end, onHomeShelf = function() return false end,
        setOnHomeShelf = function() kit_calls = kit_calls + 1 end },
    ["lib/bookshelf_settings_store"] = {},
    ["lib/bookshelf_hero_modules"] = { build = function() end, _storedLayout = function() end, _reloadCellById = function() end },
    ["lib/bookshelf_module_grid_session"] = { new = function() end, commit = function() end },
    ["storefront_conductor"] = { API_VERSION = 3, registerPlugin = function() return true end, isEnabled = function() return false end },
}
for k, m in pairs(MODS) do package.loaded[k] = m end

local ui = { menu = { registerToMainMenu = function() end }, document = { file = BOOK },
    statistics = { settings = S.settings.statistics, is_doc = true, onShowCalendarView = function() end },
    offlinexray = { characters = { { name = "Ana" } }, isEntityVisibleAtCurrentPosition = function() return true end,
        resolveEntityState = function() return "guia", "alive", "Guia da ilha." end,
        getCurrentDocPage = function() return 3 end, getCurrentChapterIndex = function() return 1 end } }

local function dump(v, seen)
    if type(v) ~= "table" then return tostring(v) end
    seen = seen or {}
    if seen[v] then return "…" end
    seen[v] = true
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for i, k in ipairs(keys) do keys[i] = tostring(k) .. "=" .. dump(v[k], seen) end
    return "{" .. table.concat(keys, ",") .. "}"
end
local function state()
    local o = {}
    for k, m in pairs(MODS) do o[k] = dump(m) end
    for _, k in ipairs({ "statistics", "offlinexray", "document" }) do o["ui." .. k] = dump(ui[k]) end
    o.settings = dump(S.settings)
    for p in pairs(FILES) do o[p] = tostring(S.read(p)) .. "|" .. tostring(lfs.attributes(p, "modification")) end
    return o
end
local before = state()

-- ------------------------------------------------ a day of use
T.suite("7.31: carregar, abrir, bloquear e fechar não muda nada dos outros plugins")
local Main = require("main")
local SS = require("ui/screensaver")
local plug = Main:new{ ui = ui }
ui.repouso = plug
local errs = {}
local function run(what, f, ...)
    local ok, e = pcall(f, ...)
    if not ok then errs[#errs + 1] = what .. ": " .. tostring(e) end
    S.runScheduled(); S.runScheduled()
end
run("init", plug.init, plug)
run("onReaderReady", plug.onReaderReady, plug)
run("onPageUpdate", plug.onPageUpdate, plug, 3)
run("painel", plug.showStandby, plug)
for _, page in ipairs({ "today", "week", "agenda", "weather", "news", "tasks", "notes", "reading", "book" }) do
    run(page, plug.openPage, plug, page)
end
run("plugins", function() require("repouso_plugins").summary(plug, { file = BOOK, title = "Ilha" }) end)
run("nota do livro", function() require("repouso_notes").find(BOOK, { title = "Ilha" }) end)
run("lista", function() require("repouso_tbr").get("") end)
run("servidores", function() require("repouso_mindwtr").cloudServers() end)
run("onSuspend", plug.onSuspend, plug)
run("bloqueio", function() SS.show(setmetatable({}, { __index = SS })) end)
run("onResume", plug.onResume, plug)
run("diagnóstico", plug.diagnosticText, plug)
run("onFlushSettings", plug.onFlushSettings, plug)
run("onCloseDocument", plug.onCloseDocument, plug)
run("onCloseWidget", plug.onCloseWidget, plug)
T.eq(table.concat(errs, "\n"), "", "o dia inteiro sem erro")
T.ok(#S.shown >= 2, "(o painel e as páginas abriram: " .. #S.shown .. ")")
T.eq(Main.diag.last_result, "tela de repouso exibida", "(e o bloqueio foi do Repouso)")
T.ok(quick.repouso_standby, "(as ações chegaram ao SimpleUI pela função pública dele)")
T.eq(table.concat(touched, "\n"), "", "nenhum arquivo deles gravado, apagado ou trocado")
T.eq(table.concat(saves, "\n"), "", "nenhum ajuste do KOReader gravado")
T.eq(kit_calls, 0, "a prateleira do Bookshelf só muda quando você escolhe")
-- the only function replaced in a plugin: Bookshelf, in memory (repouso_shelffill)
local H = MODS["lib/bookshelf_hero_modules"]
T.ok(H._repouso_follow and not H._repouso_fill, "Bookshelf: só o acompanhar a página, com a opção desligada")
local after = state()
for k, v in pairs(before) do
    if k ~= "lib/bookshelf_hero_modules" then T.eq(after[k], v, k:gsub(DATA, "") .. ": igual") end
end

T.suite("7.31: no Ink Away, só o caderno do Repouso")
do
    local Ink, HN = require("repouso_handnote_ink"), require("repouso_handnote")
    package.loaded["ink/project"] = {
        load = function() return nil end, loads = function() return true end,
        serializeNotebook = function() return "return {}" end,
    }
    local dir = plug:icsDir() .. "/maos"
    lfs.mkdir(plug:icsDir()); lfs.mkdir(dir)
    local p = HN.new(580, 640)
    HN.begin(p, 10, 20, 4, 0); HN.extend(p, 90, 20); HN.finish(p)
    HN.save(dir, "2026-01-02-101010", p)
    touched = {}
    local r = Ink.sync(dir, { root = INK, w = 600, h = 800, paper = "lines", gap = 32 })
    T.ok(r and r.sent == 1, "a nota foi")
    local other = {}
    for _, t in ipairs(touched) do
        if not t:find("/ink away/Repouso", 1, true) then other[#other + 1] = t end
    end
    T.ok(#touched > 0 and #other == 0, "só dentro de ink away/Repouso: " .. table.concat(other, " "))
    T.eq(S.read(INK .. "/Desenho.inkaway"), FILES[INK .. "/Desenho.inkaway"], "os seus cadernos ficam iguais")
    package.loaded["ink/project"] = nil
end

-- ------------------------------------------------ what can fail
T.suite("7.31: plugin ausente, antigo, com erro ou carregado depois")
do
    local SUI, Memory = require("repouso_simpleui"), require("repouso_memory")
    local BS, Fill = require("repouso_bookshelf"), require("repouso_shelffill")
    local function boom() error("erro do outro plugin") end
    local bad = setmetatable({}, { __index = boom })
    for label, m in pairs({ ausente = false, ["só true"] = true, vazio = {}, ["com erro"] = {
        register = boom, isNerdIcon = boom, invalidateTabsCache = boom, getFrozenDatesInRange = boom, API_VERSION = 9,
        requestSlot = boom, registerPlugin = boom, isEnabled = boom, setOnHomeShelf = boom, onHomeShelf = boom,
        plugin = boom, load = boom, serializeNotebook = boom, build = boom, _storedLayout = boom,
    } }) do
        for k in pairs(MODS) do package.loaded[k] = m or nil end
        package.loaded["ink/project"] = m or nil
        local ok, e = pcall(function()
            SUI.register(function() end)
            require("repouso_extras").Stats.simpleUIFrozen()
            Memory.conductor(); Memory.text(1000)
            BS.onHomeShelf(); BS.setOnHomeShelf(true)
            Fill.install(plug)
            require("repouso_handnote_ink").sync(plug:icsDir() .. "/maos", { root = INK, w = 600, h = 800 })
        end)
        T.ok(ok, label .. ": o Repouso segue " .. tostring(e or ""))
    end
    for k in pairs(MODS) do package.loaded[k] = nil end
    package.loaded["ink/project"] = nil
    -- the X-Ray that errors on everything
    local p2 = Main:new{ ui = { document = { file = BOOK }, xray = bad } }
    T.ok(pcall(p2.prepareXrayPeople, p2) and pcall(Main.othersBusy, p2.ui), "X-Ray com erro: segue")
    -- SimpleUI loaded after Repouso
    quick = {}
    local p3 = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
    p3:init()
    S.runScheduled()
    T.eq(next(quick), nil, "sem o SimpleUI ainda: nada")
    package.loaded["features/sui_quickactions"] = MODS["features/sui_quickactions"]
    S.runScheduled(); S.runScheduled()
    T.ok(quick.repouso_standby, "carregou depois: as ações entram na segunda tentativa")
    p3:onCloseWidget()
    package.loaded["features/sui_quickactions"] = nil
end

T.suite("7.31: dois plugins mexendo na tela de descanso")
do
    local s0, w0, r0, t0, f0 = SS.show, Main._wrapper, Main._rewraps, Main.takesOver, Main.findInstance
    local calls = {}
    SS.show = function() calls[#calls + 1] = "koreader" end
    Main._wrapper, Main._rewraps = nil, {}
    local a_in = SS.show -- A loaded before Repouso
    SS.show = function(...) calls[#calls + 1] = "A"; return a_in(...) end
    -- B puts itself back on top at each event, like Repouso
    local function b()
        local inner = SS.show
        SS.show = function(...) calls[#calls + 1] = "B"; return inner(...) end
    end
    for _ = 1, 20 do Main.patchScreensaver(); b() end
    local takes, drawn = true, 0
    Main.takesOver = function() return takes, "desligado" end
    Main.findInstance = function() return { ui = {}, showAsScreensaver = function() drawn = drawn + 1 end } end
    local ss = setmetatable({}, { __index = SS })
    SS.show(ss)
    T.eq(drawn, 1, "a tela do Repouso sai uma vez só, com qualquer número de voltas")
    for _, c in ipairs(calls) do T.ok(c == "B", "quem está por baixo não desenha: " .. c) end
    calls, takes = {}, false
    SS.show(ss)
    local n = {}
    for _, c in ipairs(calls) do n[c] = (n[c] or 0) + 1 end
    T.ok(n.koreader == 1 and n.A == 1 and drawn == 1, "Repouso desligado: a do KOReader e a do outro, uma vez")
    SS.show, Main._wrapper, Main._rewraps, Main.takesOver, Main.findInstance = s0, w0, r0, t0, f0
end

T.suite("7.31: X-Ray offline: a análise que chega refaz o preparo")
do
    local x = { characters = {} }
    local p = Main:new{ ui = { document = { file = BOOK }, offlinexray = x } }
    p.isReading = function() return true end
    local root0 = Main.HandnoteLock.inkAwayRoot
    Main.HandnoteLock.inkAwayRoot = function() end
    local one = p:prepSign(1000)
    x.characters = { { name = "Ana" } }
    T.ok(one and p:prepSign(1000) ~= one, "a assinatura do preparo muda também com o offline")
    Main.HandnoteLock.inkAwayRoot = root0
end

-- ------------------------------------------------ services
T.suite("7.31: CalDAV: acentos escritos em números")
do
    local C = require("repouso_caldav")
    local ics = C.mergeMultistatus("<d:multistatus><c:calendar-data>BEGIN:VCALENDAR&#13;\nBEGIN:VEVENT&#xD;\n"
        .. "SUMMARY:Reuni&#227;o &#x2014; caf&#xE9; &#128218; &lt;b&gt; &amp;amp;&#13;\nEND:VEVENT&#13;\nEND:VCALENDAR</c:calendar-data></d:multistatus>")
    T.eq(ics:match("SUMMARY:([^\n]*)"), "Reunião — café 📚 <b> &amp;", "o título inteiro")
end

T.suite("7.31: TaskNotes: aspas e barras no título")
do
    local TN = require("repouso_tasknotes")
    local vault = plug:icsDir() .. "/cofre731"
    os.execute("rm -rf '" .. vault .. "'; mkdir -p '" .. vault .. "/TaskNotes/Tasks'")
    local title = [[Ler "Ilha" em C:\novo]]
    local rel = TN.create(vault, title, 1000)
    local text = S.read(vault .. "/" .. rel)
    T.ok(text:find([[title: "Ler \"Ilha\" em C:\\novo"]], 1, true), "o cabeçalho é YAML válido para o Obsidian")
    T.eq(TN.task(TN.frontmatter(text), rel, TN.config(vault)).title, title, "e o título volta igual, sem barras a mais")
    T.eq(TN.frontmatter("---\ntitle: 'D''Ávila'\n---\n").title, "D'Ávila", "aspas simples do YAML")
end

T.suite("7.31: Obsidian: o nome da cópia")
do
    local V = require("repouso_vault")
    T.eq(V.conflictName("v1.2/a", function(n) return n == "v1.2/a (Kindle).md" end), "v1.2/a (Kindle 2).md", "ponto só na pasta")
end

T.suite("7.31: Mindwtr: servidor que não compara a ETag (fraca)")
do
    local M = require("repouso_mindwtr")
    local dir = plug:icsDir() .. "/mw731"
    os.execute("mkdir -p '" .. dir .. "/.cache'")
    local doc, etag, puts, other = '{"tasks":[]}', 'W/"e1"', {}, nil
    local http = { request = function(_, o)
        if (o.method or "GET") == "GET" then return doc, nil, 200, { etag = etag } end
        local m = o.headers["If-Match"]
        puts[#puts + 1] = m or "sem"
        if other then doc, etag = other, 'W/"e' .. #puts .. '-celular"' end
        if m then return nil, "HTTP 412", 412 end
        doc = o.body
        return "", nil, 204
    end }
    local ok, err = M.add(dir, "https://dav.exemplo/mindwtr/", "u", "p", "Café", http, 1000)
    T.ok(ok and doc:find("Café", 1, true), "a mesma versão recusada: grava na segunda vez " .. tostring(err))
    T.eq(table.concat(puts, " "), 'W/"e1" sem', "primeiro com a proteção")
    -- really changed midway: never writes over
    doc, etag, puts, other = '{"tasks":[]}', 'W/"e1"', {}, '{"tasks":[{"id":"cel","title":"Do celular"}]}'
    ok = M.add(dir, "https://dav.exemplo/mindwtr/", "u", "p", "Café", http, 1000)
    T.ok(not ok and doc == other, "o que o celular mudou não é perdido")
end
