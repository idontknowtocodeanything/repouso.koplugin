-- 5.0: Mindwtr (new task and postpone to tomorrow), full news a little
-- at a time, memory freed on closing windows and Essentials/Advanced menu.
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = require("json_mini")
local Mindwtr = require("repouso_mindwtr")
local HttpClient = require("repouso_http")

local DOC = [[{"version":3,"tasks":[
 {"id":"t1","title":"Comprar pão","status":"next","isFocusedToday":true,"dueDate":"2026-01-10","pushCount":2,"rev":4,"focusOrder":1,"updatedAt":"x"},
 {"id":"t2","title":"Reunião","status":"next","dueDate":"2026-01-10T09:30","updatedAt":"x"},
 {"id":"t3","title":"Ler","status":"inbox","updatedAt":"x"},
 {"id":"t4","title":"Velha","status":"done","updatedAt":"x"},
 {"id":"t5","title":"Chamada","status":"next","dueDate":"2026-01-10T12:00:00.000Z","updatedAt":"x"}
],"projects":[]}]]
local NOW = os.time{ year = 2026, month = 1, day = 10, hour = 15 }
local TOMORROW = os.date("%Y-%m-%d", os.time{ year = 2026, month = 1, day = 11, hour = 12 })
local function decode(s) return HttpClient.decodeJSON(s) end
local function byId(data, id) for _, t in ipairs(data.tasks) do if t.id == id then return t end end end

T.suite("5.0: adiar para amanhã")
T.eq(Mindwtr.tomorrow(NOW), TOMORROW, "amanhã é o dia seguinte local")
local new = Mindwtr.postponeInText(DOC, "t1", NOW)
local t1 = new and byId(decode(new), "t1")
T.ok(t1 ~= nil, "continua JSON válido")
T.eq(t1 and t1.dueDate, TOMORROW, "prazo vai para amanhã")
T.eq(t1 and t1.pushCount, 3, "conta mais um adiamento (como no app)")
T.ok(t1 and t1.isFocusedToday == false and t1.rev == 5 and t1.revBy == Mindwtr.REV_BY, "sai do foco, revisão + 1")
T.ok(not new:find('"focusOrder"', 1, true), "sem a ordem do foco")
T.eq(new:sub((new:find('{"id":"t2"', 1, true))), DOC:sub((DOC:find('{"id":"t2"', 1, true))), "as outras tarefas não mudam")
local t2 = byId(decode(Mindwtr.postponeInText(DOC, "t2", NOW)), "t2")
T.eq(t2.dueDate, TOMORROW .. "T09:30", "com hora: a hora fica")
T.eq(t2.pushCount, 1, "primeiro adiamento")
local t3 = byId(decode(Mindwtr.postponeInText(DOC, "t3", NOW)), "t3")
T.eq(t3.startTime, TOMORROW, "sem prazo: começa amanhã")
T.eq(t3.dueDate, nil, "sem inventar prazo")
T.eq(select(2, Mindwtr.postponeInText(DOC, "t4", NOW)), "já feita", "feita: não adia")
T.eq(select(2, Mindwtr.postponeInText(DOC, "zz", NOW)), "não encontrada", "inexistente")
-- UTC due date: falls on tomorrow by the Kindle clock (any time zone)
local t5 = byId(decode(Mindwtr.postponeInText(DOC, "t5", NOW)), "t5")
local y, m, d, H, M = t5.dueDate:match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+)")
local as_local = os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(H), min = tonumber(M) }
local utc_t = as_local - (os.time(os.date("!*t", as_local)) - as_local)
T.eq(os.date("%Y-%m-%d", utc_t), TOMORROW, "UTC: amanhã no fuso do Kindle")
T.ok(t5.dueDate:match("T12:00:00%.000Z$") ~= nil, "UTC: mesma hora e formato")
T.eq(Mindwtr.moveDate("lixo", TOMORROW), TOMORROW, "data estranha: só a de amanhã")

T.suite("5.0: nova tarefa na Caixa de entrada")
local id = Mindwtr.newId()
T.ok(id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-4%x%x%x%-[89ab]%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil, "identificador no formato do app (UUID v4)")
T.ok(Mindwtr.newId() ~= id, "um novo a cada vez")
local added = Mindwtr.addInText(DOC, '  Ligar para "Ana" \\ amanhã  ', NOW, "novo-1")
local data = decode(added)
local nt = data and byId(data, "novo-1")
T.ok(nt ~= nil, "acrescentada e o arquivo continua válido")
T.eq(nt and nt.title, 'Ligar para "Ana" \\ amanhã', "título com aspas e barra, sem espaços nas pontas")
T.ok(nt and nt.status == "inbox" and nt.taskMode == "task" and nt.rev == 1 and nt.pushCount == 0, "Caixa de entrada, revisão 1")
T.ok(nt and type(nt.tags) == "table" and type(nt.contexts) == "table" and nt.isFocusedToday == false, "campos que o app exige")
T.eq(#data.tasks, 6, "no fim da lista")
T.eq(added:sub(1, 200), DOC:sub(1, 200), "o começo do arquivo não muda")
T.ok(added:find('],"projects":[]}', 1, true) ~= nil, "o resto do arquivo continua")
local empty = Mindwtr.addInText('{"tasks":[],"x":1}', "Primeira", NOW, "p1")
T.ok(empty and byId(decode(empty), "p1") and decode(empty).x == 1, "lista vazia")
T.eq(select(2, Mindwtr.addInText(DOC, "   ", NOW)), "sem título", "sem título: não grava")
T.ok(Mindwtr.addInText("[1]", "x", NOW) == nil, "arquivo estranho: não grava")

T.suite("5.0: gravação (ETag) de nova tarefa e de adiar")
local dir = S.dir .. "/mw50"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local remote, etag, puts = DOC, '"e1"', {}
local http = { request = function(_, opts)
    if (opts.method or "GET") == "GET" then return remote, nil, 200, { etag = etag } end
    puts[#puts + 1] = opts
    if opts.headers["If-Match"] ~= etag then return nil, "HTTP 412", 412 end
    remote, etag = opts.body, '"e' .. (#puts + 1) .. '"'
    return "", nil, 204
end }
local ok, err = Mindwtr.add(dir, "https://dav.exemplo/mindwtr/", "u", "p", "Comprar café", http, NOW)
T.ok(ok, "nova tarefa gravada: " .. tostring(err))
local found
for _, t in ipairs(decode(remote).tasks) do if t.title == "Comprar café" then found = t end end
T.ok(found and found.status == "inbox", "o servidor recebeu a tarefa")
ok, err = Mindwtr.postpone(dir, "https://dav.exemplo/mindwtr/", "u", "p", "t1", http, NOW)
T.ok(ok, "adiada: " .. tostring(err))
T.eq(byId(decode(remote), "t1").dueDate, TOMORROW, "o servidor recebeu o prazo novo")
T.eq(#puts, 2, "uma gravação para cada")
ok, err = Mindwtr.postpone(dir, "https://dav.exemplo/mindwtr/", "u", "p", "t4", http, NOW)
T.ok(not ok and err:find("já estava feita", 1, true), "feita: explica")
ok, err = Mindwtr.add(dir, "https://dav.exemplo/mindwtr/", "u", "p", "", http, NOW)
T.ok(not ok and err:find("nome da tarefa", 1, true), "sem nome: explica")

T.suite("5.0: botões das tarefas")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://dav.exemplo/mindwtr/", "u", "p" end
local function names(pop)
    local out = {}
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do out[b.text] = b end
    return out
end
-- with Wi-Fi (without it, 5.2 asks whether to leave it in the queue)
package.loaded["ui/network/manager"] = { isConnected = function() return true end }
local tp = Panels.showTasks(plug)
T.ok(names(tp)["+ Tarefa"] ~= nil, "Tarefas: botão + Tarefa (7.3: era + Nova)")
local calls = {}
local real_add, real_post = Mindwtr.add, Mindwtr.postpone
Mindwtr.add = function(_, _, _, _, title) calls[#calls + 1] = "add:" .. title; return true end
Mindwtr.postpone = function(_, _, _, _, tid) calls[#calls + 1] = "post:" .. tid; return true end
local dlg = Panels.newTaskDialog(plug)
dlg.input = "  Regar as plantas "
for _, row in ipairs(dlg.buttons) do for _, b in ipairs(row) do if b.text == "Adicionar" then b.callback() end end end
T.eq(calls[1], "add:Regar as plantas", "Adicionar grava no Mindwtr")
-- task details: Feita ✓ and Amanhã
local real_details = Mindwtr.loadDetails
Mindwtr.loadDetails = function() return { id = "t1" } end
S.shown = {}
local det = Panels.showTaskDetails(plug, { title = "Comprar pão", order = 1 }, 0)
Mindwtr.loadDetails = real_details
if det then
    local nb = names(det)
    T.ok(nb["Feita ✓"] and nb["Amanhã"], "detalhes: Feita ✓ e Amanhã")
    S.shown = {}
    nb["Amanhã"].callback(det)
    T.eq(require("repouso_mwqueue").pending(plug, "t1"), "postpone", "7.22: sem pergunta, vai para a fila")
    T.ok(S.shown[#S.shown].fn, "e a faixa Desfazer aparece")
    S.shown[#S.shown].fn()
    T.eq(#require("repouso_mwqueue").list(plug), 0, "desfeita: nada a enviar")
else
    T.ok(false, "detalhes da tarefa abriram")
end
Mindwtr.add, Mindwtr.postpone = real_add, real_post
package.loaded["ui/network/manager"] = nil

T.suite("5.0: notícias completas baixadas aos poucos")
local RSS = require("repouso_rss")
local real_load, real_body, real_full = RSS.load, RSS.loadBody, RSS.fullText
RSS._prefetch_tried = {}
local long = string.rep("x", RSS.FULL_ENOUGH + 10)
RSS.load = function() return { items = {
    { key = "a", link = "https://n/a", summary = "curto" },
    { key = "b", link = "https://n/b", summary = long },          -- the feed already brought everything
    { key = "c", summary = "sem link" },                            -- nowhere to download from
    { key = "d", link = "https://n/d", summary = "curto", tried = true },
    { key = "e", link = "https://n/e", summary = "curto" },          -- already stored
    { key = "f", link = "https://n/f", summary = "curto" },
} } end
RSS.loadBody = function(_, it) return it.key == "e" and long or nil end
local keys = {}
for _, it in ipairs(RSS.prefetchList(TESTDIR, 8)) do keys[#keys + 1] = it.key end
T.eq(table.concat(keys, ","), "a,f", "só as que ainda não têm o texto completo")
T.eq(#RSS.prefetchList(TESTDIR, 1), 1, "respeita o limite por vez")
RSS.fullText = function(_, it) return "texto", it.key == "a" end
T.eq(RSS.prefetchOne(TESTDIR, { key = "a" }), true, "baixou o texto completo")
T.eq(#RSS.prefetchList(TESTDIR, 8), 1, "a que já tentou não volta para a fila")
RSS.fullText = function() error("rede caiu") end
T.eq(RSS.prefetchOne(TESTDIR, { key = "f" }), false, "erro na rede: só não guarda")

-- the panel: one at a time, and stops by itself
RSS._prefetch_tried = {}
local got = {}
RSS.fullText = function(_, it) got[#got + 1] = it.key; return "t", true end
local wifi = true
package.loaded["ui/network/manager"] = { isConnected = function() return wifi end, isWifiOn = function() return wifi end }
plug.newsConfigured = function() return true end
plug.isReading = function() return false end
Main._suspended = nil
plug:setSetting("battery_saver", "off")
T.eq(plug:prefetchNews(), 2, "duas na fila")
T.eq(#got, 1, "baixa uma de cada vez")
S.runScheduled(); S.runScheduled(); S.runScheduled()
T.eq(#got, 2, "e a outra depois de uma pausa")
T.ok(Main.diag.news_prefetch:find("2 de 2", 1, true), "diagnóstico: 2 de 2")
T.ok(not Main._prefetching, "terminou")
local function stops(setup, why)
    RSS._prefetch_tried, got = {}, {}
    setup()
    plug:prefetchNews()
    T.eq(#got, 0, why .. ": não baixa")
    T.ok((Main.diag.news_prefetch or ""):find(why, 1, true), "diagnóstico diz: " .. why)
    T.ok(not Main._prefetching, why .. ": libera para a próxima vez")
end
stops(function() wifi = false end, "sem Wi-Fi"); wifi = true
stops(function() plug:setSetting("battery_saver", "on") end, "economia de bateria"); plug:setSetting("battery_saver", "off")
stops(function() Main._suspended = true end, "Kindle bloqueado"); Main._suspended = nil
stops(function() plug.isReading = function() return true end end, "livro aberto"); plug.isReading = function() return false end
RSS._prefetch_tried, got = {}, {}
plug:setSetting("news_prefetch", false)
T.eq(plug:prefetchNews(), 0, "desligado no menu: nada")
plug:setSetting("news_prefetch", nil)
plug:setSetting("travel_mode", true)
T.eq(plug:prefetchNews(), 0, "modo viagem: nada")
plug:setSetting("travel_mode", nil); plug:setSetting("battery_saver", nil)
RSS.load, RSS.loadBody, RSS.fullText = real_load, real_body, real_full
package.loaded["ui/network/manager"] = nil

T.suite("5.0: janela fechada solta as páginas")
local UIManager = require("ui/uimanager")
local freed_pages = 0
local function page() return { getSize = function() return { w = 10, h = 10 } end, free = function() freed_pages = freed_pages + 1 end } end
local before = Popup.freed or 0
local p1 = Popup:new{ title = "A", pages = { page(), page() } }
UIManager:close(p1); UIManager:close(p1)
T.eq(freed_pages, 2, "cada página solta uma vez só")
T.eq((Popup.freed or 0) - before, 1, "conta no diagnóstico")
local p2 = Popup:new{ title = "B", pages = { page() }, keep_pages = true }
UIManager:close(p2)
T.eq(freed_pages, 2, "keep_pages: quem chamou ainda usa")

T.suite("5.0: menu com o essencial em cima")
local items = {}
plug:addToMainMenu(items)
local sub = items.repouso and items.repouso.sub_item_table or {}
local tops = {}
for _, mi in ipairs(sub) do
    local t = type(mi.text_func) == "function" and mi.text_func() or mi.text
    tops[#tops + 1] = tostring(t)
end
local function pos(pat) for i, t in ipairs(tops) do if t:find(pat) then return i end end end
T.ok(pos("^Abrir o painel") == 1, "1º: abrir o painel")
T.ok(pos("descanso") and pos("descanso") < pos("Avançado"), "tela de descanso antes do Avançado")
T.ok(pos("bateria") and pos("bateria") < pos("Avançado"), "economia de bateria antes do Avançado")
T.ok(pos("Atualização") and pos("Atualização") > pos("Avançado"), "atualização e ajuda no fim")
