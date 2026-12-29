-- 5.6: colours compared with nil (blitbuffer.lua:601), preparation that waits for
-- other plugins, pause after a crash, last freeze in the
-- diagnostics and chapter characters (X-Ray) on the sleep screen.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")
local Blitbuffer = require("ffi/blitbuffer")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

---------------------------------------------------------------------------
T.suite("5.6: cores nunca comparadas com nil")
-- the test colour behaves like KOReader's: comparing with nil breaks
T.ok(not pcall(function() return Blitbuffer.COLOR_WHITE == nil end), "a cor dos testes quebra como no Kindle")
-- text with chosen background (the log case: sleep screen theme)
S.textboxes = {}
local okq = pcall(V._buildQuote, { quote = { text = "Um trecho qualquer para o teste.", title = "Livro" },
    mode = "screensaver", dark = true }, 400, 300)
T.ok(okq, "trecho monta com a cor do tema")
local all_bg = #S.textboxes > 0
for _, b in ipairs(S.textboxes) do if not b.bgcolor then all_bg = false end end
T.ok(all_bg, "todo texto recebe a cor de fundo")
-- buttons in dark: the label with its own background colour
local Popup = require("repouso_popup")
local lbl = { bgcolor = Blitbuffer.COLOR_WHITE }
local btn = { label_widget = lbl, frame = {} }
local okd = pcall(Popup.darkenButtons, { btn }, { bg = Blitbuffer.COLOR_BLACK, text = Blitbuffer.COLOR_WHITE,
    line = Blitbuffer.COLOR_GRAY })
T.ok(okd and lbl.bgcolor == Blitbuffer.COLOR_BLACK, "botão escuro com fundo próprio: troca sem quebrar")
-- check in the code: no colour comparison with nil
local bad = {}
local p = io.popen("ls *.lua lib/*.lua 2>/dev/null")
for file in (p and p:read("*a") or ""):gmatch("[^\n]+") do
    local f = io.open(file, "r")
    local n = 0
    for line in (f and f:read("*a") or ""):gmatch("[^\n]*") do
        n = n + 1
        local code = line:gsub("%-%-.*$", "")
        if code:find("[%w_]*colou?r[%w_]*%s*[=~]=%s*nil") or code:find("background%s*[=~]=%s*nil")
            or code:find("nil%s*[=~]=%s*[%w_.]*colou?r") then
            bad[#bad + 1] = file .. ":" .. n
        end
    end
    if f then f:close() end
end
if p then p:close() end
T.eq(table.concat(bad, ", "), "", "código sem `cor == nil` / `cor ~= nil`")
-- the whole sleep screen, light and dark, with an open book
for _, dark in ipairs({ false, true }) do
    local ctx = { mode = "screensaver", width = 600, height = 800, dark = dark, show_covers = false,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.3 },
        quote = { text = "Trecho.", title = "Livro" }, events = {}, books = {} }
    local okb, err = pcall(V.build, ctx)
    T.ok(okb, (dark and "escura" or "clara") .. ": monta sem erro de cor " .. tostring(not okb and err or ""))
end

---------------------------------------------------------------------------
T.suite("5.6: preparo espera outros plugins")
local MEM_OK = "MemTotal: 500000 kB\nMemAvailable: 300000 kB\n"
local MEM_LOW = "MemTotal: 500000 kB\nMemAvailable: 9000 kB\n"
T.eq(Main.othersBusy({}, MEM_OK), nil, "nada ocupado")
T.ok((Main.othersBusy({}, MEM_LOW) or ""):find("pouca memória", 1, true), "memória curta")
T.ok((Main.othersBusy({ xray = { is_sequential_scan_active = true } }, MEM_OK) or ""):find("pré-gerando", 1, true),
    "X-Ray pré-gerando")
T.ok((Main.othersBusy({ xray = { _entity_scan_in_progress = true } }, MEM_OK) or ""):find("X-Ray", 1, true),
    "X-Ray escaneando")
T.eq(Main.othersBusy({ xray = { characters = {} } }, MEM_OK), nil, "X-Ray parado: livre")
T.eq(Main.othersBusy({ xray = setmetatable({}, { __index = function() error("quebrado") end }) }, MEM_OK), nil,
    "X-Ray estranho: não quebra")

local real_busy = Main.othersBusy
local busy_reason
Main.othersBusy = function() return busy_reason end
local ran = 0
local real_wc = plug._warmCaches
plug._warmCaches = function() ran = ran + 1 end
busy_reason = "X-Ray pré-gerando o livro"
Main.diag.warm_deferred = nil
plug:warmCaches()
T.eq(ran, 0, "ocupado: não prepara agora")
T.ok(Main.diag.warm_deferred and Main.diag.warm_deferred.reason == busy_reason, "anota o motivo")
T.ok(plug._defer_caches_fn ~= nil, "tenta de novo mais tarde")
S.runScheduled() -- the retry, still busy
T.eq(ran, 0, "ainda ocupado: continua esperando")
busy_reason = nil
S.runScheduled()
T.eq(ran, 1, "livre: prepara")
T.eq(plug._defer_caches_n, nil, "contagem zerada")
-- gives up after 5 attempts
busy_reason = "pouca memória (9 MB livres)"
plug:warmCaches()
for _ = 1, Main.DEFER_MAX + 2 do S.runScheduled() end
T.eq(ran, 1, "continua sem preparar")
T.eq(plug._defer_caches_fn, nil, "depois de 5 tentativas desiste até o próximo gatilho")
T.ok(plug:diagnosticText():find("Preparo adiado", 1, true) ~= nil, "aparece no diagnóstico")
busy_reason = nil
Main.diag.warm_deferred = nil
-- session pause
Main.quiet_session = "manual"
plug:warmCaches()
T.eq(ran, 1, "preparos pausados: não prepara")
T.ok(plug:diagnosticText():find("pausa ligada no menu", 1, true) ~= nil, "pausa à mão: o diagnóstico diz")
Main.quiet_session = nil
plug:warmCaches()
T.eq(ran, 2, "de volta")
plug._warmCaches = real_wc
Main.othersBusy = real_busy

---------------------------------------------------------------------------
T.suite("5.6: pausa depois de uma queda")
local function initWithActivity(text, auto)
    local f = io.open(plug:activityFile(), "w"); f:write(text); f:close()
    Main._activity_checked, Main.quiet_session, Main.diag.quiet_session, Main.diag.closed_during = nil, nil, nil, nil
    plug:setSetting("auto_quiet", auto)
    local p2 = Main:new{ ui = { menu = { registerToMainMenu = function() end } } } -- new already runs init
    p2:onCloseWidget()
    return p2
end
initWithActivity("preparo da leitura|" .. os.time(), nil)
T.eq(Main.quiet_session, "preparo da leitura", "caiu no meio de um preparo: pausa nesta sessão")
T.ok(plug:diagnosticSummary():find("preparos pausados", 1, true) ~= nil, "aparece no resumo")
T.ok(plug:diagnosticText():find("Preparos em segundo plano: pausados", 1, true) ~= nil, "e no diagnóstico")
initWithActivity("ok", nil)
T.eq(Main.quiet_session, nil, "terminou direito: nada muda")
initWithActivity("preparo do bloqueio|" .. os.time(), false)
T.eq(Main.quiet_session, nil, "opção desligada: não pausa")
plug:setSetting("auto_quiet", nil)
Main.diag.closed_during = nil

---------------------------------------------------------------------------
T.suite("5.6: último travamento")
local function banner() return "                launching...\n KOReader\n" end
local function ts(hms, tag, msg) return "12/13/26-" .. hms .. " INFO  " .. tag .. ": " .. msg .. "\n" end
local log1 = banner()
    .. ts("10:00:01", "Repouso", "versão 5.6.0")
    .. ts("10:01:00", "Repouso", "começou: preparo da leitura")
    .. ts("10:01:01", "Repouso", "terminou: preparo da leitura")
    .. ts("10:02:00", "ChapterAnalyzer", "Total characters extracted for analysis: 20000")
    .. ts("10:02:30", "XRayPlugin", "Series: detectSeries: title=Um Livro Secreto, author=Alguém")
    .. ts("10:02:31", "CacheManager", "Started cooperative async save to: /mnt/us/livros/Um Livro Secreto.sdr/x.lua")
    .. "Segmentation fault\n---------------------------------------------\n"
    .. banner() .. ts("10:05:00", "Repouso", "versão 5.6.0")
local info = Main.parseCrash(log1)
T.ok(info and info.kind == "Segmentation fault", "acha a queda")
T.eq(info and info.when, "13/12 10:02", "com a hora")
T.eq(info and info.launches_after, 1, "na sessão anterior")
T.eq(info and info.last[1] and info.last[1].owner, "X-Ray", "último a escrever: X-Ray")
T.eq(info and info.repouso, nil, "o Repouso tinha terminado")
local all = table.concat(Main.crashLines(info), "\n")
T.ok(not all:find("Secreto", 1, true) and not all:find("/mnt", 1, true) and not all:find("Alguém", 1, true),
    "sem caminhos nem títulos de livros")
T.ok(all:find("Logo antes: X-Ray", 1, true) ~= nil, "diz quem escreveu por último")
-- Repouso in the middle of a preparation
local log2 = banner() .. ts("11:00:00", "Repouso", "começou: preparo do bloqueio") .. "Segmentation fault\n"
local info2 = Main.parseCrash(log2)
T.eq(info2 and info2.repouso, "preparo do bloqueio", "o Repouso estava trabalhando")
T.ok(table.concat(Main.crashLines(info2), "\n"):find("O Repouso estava fazendo", 1, true) ~= nil, "e diz o quê")
local log3 = banner() .. ts("11:00:00", "Repouso", "bloqueio começou (livro)") .. "Segmentation fault\n"
T.eq((Main.parseCrash(log3) or {}).repouso, "tela de descanso", "no meio do bloqueio")
-- broken KOReader file (the sha2.lua case)
local log4 = log1 .. "./luajit: error loading module 'ffi/sha2' from file './ffi/sha2.lua':\n"
    .. "\t./ffi/sha2.lua:5619: unexpected symbol near ','\n"
local info4 = Main.parseCrash(log4)
T.ok(info4 and info4.kind:find("ffi/sha2.lua com defeito", 1, true), "arquivo do KOReader com defeito")
T.eq(Main.parseCrash(banner() .. ts("09:00:00", "Repouso", "versão 5.6.0")), nil, "sem queda: nada")
T.eq(Main.parseCrash(""), nil, "vazio: nada")
T.eq(Main.parseCrash(nil), nil, "sem arquivo: nada")
-- old: several openings later
local info5 = Main.parseCrash(log1 .. banner() .. banner())
T.ok(table.concat(Main.crashLines(info5), "\n"):find("há 2 aberturas", 1, true) ~= nil, "queda antiga")
-- reads the real file, once per session
S.write(TESTDIR .. "/crash.log", string.rep("linha antiga sem nada\n", 5000) .. log1)
Main._crash_info = nil
local li = Main.lastCrash()
T.ok(li and li.kind == "Segmentation fault", "lê só o fim do crash.log")
T.ok(plug:diagnosticText():find("Último travamento", 1, true) ~= nil, "aparece no diagnóstico")
T.ok(plug:diagnosticSummary():find("caiu na última vez (último a escrever: X-Ray)", 1, true) ~= nil, "e no resumo")
os.remove(TESTDIR .. "/crash.log")
T.eq(Main.lastCrash(), li, "guardado: não relê a cada vez")
Main._crash_info = nil
T.eq(Main.lastCrash(), nil, "sem crash.log: nada")
Main._crash_info = nil

---------------------------------------------------------------------------
T.suite("5.6: personagens do capítulo (X-Ray)")
local function person(name, desc, chap, secret)
    return { name = name, desc = desc, secret = secret, states = { { chapter_index = chap } } }
end
local xray = {
    characters = {
        person("Ana", "Pilota. Tem um segredo.", 2),
        person("Bruno", "Hacker do capítulo atual.", 5),
        person("Clara", "Aparece só depois.", 9, true),
        person("Davi", "Comerciante.", 4),
        person("Eva", "Chefe.", 1),
        "lixo", { name = "" },
    },
    book_data = { last_fetch_page = 50 }, -- 7.34: analysed up to here
    getCurrentDocPage = function() return 50 end,
    getCurrentChapterIndex = function() return 5 end,
    isEntityVisibleAtCurrentPosition = function(_, e) return not e.secret end,
    resolveEntityState = function(_, e) return "papel", "status", e.desc end,
}
local real_reading = plug.isReading
plug.isReading = function() return true end
plug.ui = { xray = xray, document = { file = "/l/livro.epub" }, menu = plug.ui.menu }
plug:setSetting("lock_xray", true)
local list = plug:prepareXrayPeople()
T.eq(list and #list, 4, "até 4 personagens (5.7: a tela completa mostra 3)")
T.eq(list and list[1].name, "Bruno", "quem mudou no capítulo atual vem primeiro")
T.eq(list and list[2].name, "Davi", "depois os capítulos mais recentes")
local names = {}
for _, p2 in ipairs(list or {}) do names[#names + 1] = p2.name end
T.ok(not table.concat(names, ","):find("Clara", 1, true), "quem o X-Ray esconde (spoiler) não aparece")
T.eq(list and list[3].desc, "Pilota.", "descrição curta: a primeira frase")
T.eq(plug:xrayPeopleFor("screensaver"), list, "a tela de descanso usa a lista pronta")
T.eq(plug:xrayPeopleFor("standby"), nil, "no painel não")
plug.ui.document = { file = "/l/outro.epub" }
T.eq(plug:xrayPeopleFor("screensaver"), nil, "outro livro aberto: não usa a lista velha")
plug.ui.document = { file = "/l/livro.epub" }
plug:setSetting("lock_xray", false)
T.eq(plug:xrayPeopleFor("screensaver"), nil, "opção desligada: nada")
plug:setSetting("lock_xray", true)
-- X-Ray without the spoiler functions (another version): does not risk it
local saved_vis = xray.isEntityVisibleAtCurrentPosition
xray.isEntityVisibleAtCurrentPosition = nil
T.eq(plug:prepareXrayPeople(), nil, "X-Ray sem a função de spoiler: não mostra")
xray.isEntityVisibleAtCurrentPosition = function() error("quebrado") end
T.eq(plug:prepareXrayPeople(), nil, "função do X-Ray com erro: não mostra e não quebra")
xray.isEntityVisibleAtCurrentPosition = saved_vis
plug.ui.xray = nil
T.eq(plug:prepareXrayPeople(), nil, "sem X-Ray: nada")
plug.ui.xray = xray
plug:prepareXrayPeople()
-- drawing
local pw = V._buildPeople({ xray_people = list }, 500, 400)
local texts = {}
local function scan(w) if type(w) ~= "table" then return end
    if type(w.text) == "string" then texts[#texts + 1] = w.text end
    for _, c in ipairs(w) do scan(c) end end
scan(pw)
local joined = table.concat(texts, "|")
T.ok(joined:find("PERSONAGENS", 1, true) and joined:find("Bruno", 1, true) and joined:find("Hacker", 1, true),
    "rótulo, nome e descrição")
T.eq(V._buildPeople({ xray_people = list }, 500, 10), nil, "sem espaço: some")
T.eq(V._buildPeople({}, 500, 400), nil, "sem lista: nada")
-- on the sleep screen built by the plugin
local okc, ctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and ctx.xray_people ~= nil and ctx.xray_people == Main._xray_people.list,
    "a tela de descanso recebe os personagens " .. tostring(not okc and ctx or ""))
-- the reading preparation builds the list
Main._xray_people = nil
plug:_warmReading()
T.ok(Main._xray_people ~= nil, "o preparo da leitura deixa pronto")
plug:setSetting("lock_xray", nil)
plug.isReading = real_reading
plug.ui.xray, plug.ui.document = nil, nil
Main._xray_people = nil
-- on the whole sleep screen (with room to spare)
do
    local ctx2 = { mode = "screensaver", width = 600, height = 800, show_covers = false, events = {},
        current_book = { file = "/l/livro.epub", title = "Livro", author_text = "Autora", percent = 0.3 },
        books = {}, xray_people = { { name = "Bruno", desc = "Hacker." } } }
    local okb, page = pcall(V.build, ctx2)
    local found = false
    local seen = {}
    local function scan2(w) if type(w) ~= "table" or seen[w] then return end; seen[w] = true
        if w.text == "Bruno" then found = true end
        for _, c in ipairs(w) do scan2(c) end
        for _, k in ipairs({ "widget", "container", "content" }) do if type(w[k]) == "table" then scan2(w[k]) end end
    end
    scan2(page)
    T.ok(okb and found, "aparecem na tela de descanso montada")
end
