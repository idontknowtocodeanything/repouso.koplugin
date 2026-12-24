-- Tarefas do Mindwtr (WebDAV, só leitura) e registro próprio do plugin.
local T = require("testlib")
local S = require("stubs")
local Mindwtr = require("repouso_mindwtr")
local HttpClient = require("repouso_http")
local Ics = require("repouso_icsparser")

T.suite("endereço do data.json")
T.eq(Mindwtr.dataUrl("https://dav.exemplo/mindwtr"), "https://dav.exemplo/mindwtr/data.json", "pasta")
T.eq(Mindwtr.dataUrl("https://dav.exemplo/mindwtr/ "), "https://dav.exemplo/mindwtr/data.json", "barra e espaço no fim")
T.eq(Mindwtr.dataUrl("https://dav.exemplo/m/data.json"), "https://dav.exemplo/m/data.json", "já é o arquivo")
T.eq(Mindwtr.dataUrl("https://dav.exemplo/m/outro.JSON"), "https://dav.exemplo/m/outro.JSON", "outro .json")
T.eq(Mindwtr.dataUrl("https://dav.exemplo/m?x=1"), "https://dav.exemplo/m/data.json?x=1", "com consulta")
T.eq(Mindwtr.dataUrl(""), nil, "vazio")
T.eq(Mindwtr.encryptedUrl("https://d/m/data.json"), "https://d/m/data.enc.json", "versão criptografada")

T.suite("datas do Mindwtr")
local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local t, has = Mindwtr.parseDate("2026-12-12")
T.ok(t == loc(2026, 12, 12) and has == false, "só a data: meia-noite local, sem hora")
t, has = Mindwtr.parseDate("2026-12-12T14:30")
T.ok(t == loc(2026, 12, 12, 14, 30) and has == true, "hora local sem fuso")
T.eq(Mindwtr.parseDate("2026-12-12T14:30:00.000"), loc(2026, 12, 12, 14, 30), "com milissegundos")
local utc = Ics.parseDateTime("20261212T120000Z").time
T.eq(Mindwtr.parseDate("2026-12-12T12:00:00.000Z"), utc, "UTC (Z)")
T.eq(Mindwtr.parseDate("2026-12-12T09:00:00-03:00"), utc, "com fuso -03:00")
T.eq(Mindwtr.parseDate("2026-12-12T13:00:00+0100"), utc, "com fuso +0100")
T.eq(Mindwtr.parseDate("ontem"), nil, "inválida")
T.eq(Mindwtr.parseDate(nil), nil, "ausente")

T.suite("redução do data.json")
local data = {
    projects = { { id = "p1", title = "Casa" }, { id = "p2", title = "Velho", deletedAt = "2026-01-01" } },
    tasks = {
        { id = "1", title = "Pagar a conta\tde luz", status = "next", dueDate = "2026-12-10", projectId = "p1" },
        { id = "2", title = "Ligar para o banco", status = "next", isFocusedToday = true },
        { id = "3", title = "Concluída", status = "done", completedAt = "2026-12-01" },
        { id = "4", title = "Apagada", status = "next", deletedAt = "2026-12-01" },
        { id = "5", title = "Reunião às 14h", status = "next", dueDate = "2026-12-12T14:00" },
        { id = "6", title = "Começa semana que vem", status = "next", startTime = "2026-12-20" },
        { id = "7", title = "Ler artigo", status = "next", projectId = "p2" },
        { id = "8", title = "Esperando resposta", status = "waiting", dueDate = "2026-12-12" },
        { id = "9", title = "Referência", status = "reference" },
        { id = "10", title = "Algum dia\nquem sabe", status = "someday" },
        "lixo", { id = "11", status = "next" },
    },
}
local tasks = Mindwtr.reduce(data)
T.eq(#tasks, 7, "só as ativas (sem concluídas, apagadas, referência e lixo)")
T.eq(tasks[1].project, "Casa", "nome do projeto")
T.eq(tasks[1].title, "Pagar a conta de luz", "TAB vira espaço")
T.eq(tasks[6].project, "", "projeto apagado fica sem nome")
T.eq(select(2, Mindwtr.reduce({ foo = 1 })) ~= nil, true, "arquivo que não é do Mindwtr dá erro")

T.suite("cache: gravar e ler")
local text = Mindwtr.serialize(tasks, 1797000000)
local back, fetched = Mindwtr.deserialize(text)
T.eq(#back, #tasks, "mesmo número de tarefas")
T.eq(fetched, 1797000000, "hora do download")
T.eq(back[7].title, "Algum dia quem sabe", "quebra de linha no título não estraga o arquivo")
T.ok(back[2].focused and not back[1].focused, "foco preservado")
T.eq(Mindwtr.deserialize("outra coisa"), nil, "arquivo estranho é ignorado")

T.suite("o que aparece hoje")
local now = loc(2026, 12, 12, 10, 0)
local sel = Mindwtr.select(back, now)
T.eq(#sel.focus, 1, "foco: 1")
T.eq(sel.focus[1].title, "Ligar para o banco", "tarefa com estrela")
T.eq(#sel.today, 3, "para hoje: atrasada, com hora e aguardando")
T.eq(sel.today[1].title, "Pagar a conta de luz", "atrasada primeiro")
T.ok(sel.today[1].overdue, "marcada como atrasada")
T.eq(Mindwtr.dueLabel(sel.today[1], now), "atrasada · 10/12", "rótulo da atrasada")
local timed
for _, it in ipairs(sel.today) do if it.title:find("Reunião") then timed = it end end
T.eq(Mindwtr.dueLabel(timed, now), "hoje 14:00", "rótulo com hora")
local names = {}
for _, it in ipairs(sel.next) do names[#names + 1] = it.title end
T.eq(table.concat(names, "|"), "Ler artigo", "próximas ações sem as de início futuro")
T.eq(sel.count_today, 4, "contagem para o resumo")
T.eq(Mindwtr.todayText(sel), "4 tarefas para hoje · 1 atrasada", "texto do resumo (com a atrasada)")
T.eq(Mindwtr.todayText({ count_today = 1 }), "1 tarefa para hoje", "singular")
T.eq(Mindwtr.todayText({ count_today = 0 }), nil, "nada para hoje")
local later = Mindwtr.select(back, loc(2026, 12, 21, 9))
local found = false
for _, it in ipairs(later.next) do if it.title:find("semana que vem") then found = true end end
T.ok(found, "a tarefa aparece quando a data de início chega")

T.suite("download pelo WebDAV")
local dir = S.dir .. "/mindwtr"
os.execute("mkdir -p '" .. dir .. "'")
local orig_decode = HttpClient.decodeJSON
HttpClient.decodeJSON = function(txt) if txt == "DATA" then return data end if txt == "OUTRO" then return { a = 1 } end return nil end
local seen = {}
local function fakeHttp(responses)
    return { get = function(url, accept, redirects, headers)
        seen[#seen + 1] = { url = url, headers = headers }
        local r = responses[url]
        if not r then return nil, "HTTP 404", 404 end
        return r[1], r[2], r[3]
    end }
end
local ok, n = Mindwtr.fetch(dir, "https://dav.exemplo/m", "ana", "segredo",
    fakeHttp({ ["https://dav.exemplo/m/data.json"] = { "DATA" } }))
T.ok(ok and n == 7, "baixa e reduz")
T.eq(seen[1].headers.Authorization, "Basic " .. HttpClient.base64("ana:segredo"), "manda usuário e senha")
local cached = Mindwtr.load(dir)
T.eq(cached and #cached, 7, "cache lido de volta")
local tmp = io.open(Mindwtr.cachePath(dir) .. ".tmp", "r")
T.ok(tmp == nil, "sem arquivo temporário sobrando")
if tmp then tmp:close() end
local ok2, err2 = Mindwtr.fetch(dir, "https://dav.exemplo/m", "ana", "errada",
    fakeHttp({ ["https://dav.exemplo/m/data.json"] = { nil, "HTTP 401", 401 } }))
T.ok(not ok2 and err2:find("senha", 1, true), "senha recusada")
local ok3, err3 = Mindwtr.fetch(dir, "https://dav.exemplo/m", "ana", "segredo",
    fakeHttp({ ["https://dav.exemplo/m/data.enc.json"] = { "xx" } }))
T.ok(not ok3 and err3:find("criptografada", 1, true), "criptografia ligada é reconhecida")
local ok4, err4 = Mindwtr.fetch(dir, "https://dav.exemplo/m", "", "", fakeHttp({}))
T.ok(not ok4 and err4:find("não encontrado", 1, true), "pasta errada")
local ok5, err5 = Mindwtr.fetch(dir, "https://dav.exemplo/m", "", "",
    fakeHttp({ ["https://dav.exemplo/m/data.json"] = { "OUTRO" } }))
T.ok(not ok5 and err5:find("Mindwtr", 1, true), "JSON que não é do Mindwtr")
T.eq(#Mindwtr.load(dir), 7, "erro não apaga o cache bom")
HttpClient.decodeJSON = orig_decode

T.suite("janela de tarefas")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local V = require("repouso_view")
local c = V.palette(true)
local w = Popup.contentWidth()
S.textboxes = {}
local items = Panels.taskItems(w, c, sel, now)
T.ok(#items >= 7, "seções e tarefas")
local all_dark = true
for _, tb in ipairs(S.textboxes) do if tb.bgcolor ~= c.bg then all_dark = false end end
T.ok(all_dark, "textos no fundo do tema escuro")
T.eq(#Panels.taskItems(w, c, nil, now, "Defina o endereço"), 1, "sem dados: uma mensagem")
T.eq(#Panels.taskItems(w, c, { focus = {}, today = {}, next = {} }, now), 1, "lista vazia: uma mensagem")
for _, pg in ipairs(Popup.paginate(items, Popup.fixedBodyHeight(), w, true)) do
    T.ok(pg:getSize().h <= Popup.fixedBodyHeight(), "página cabe")
end

T.suite("registro do plugin")
local Log = require("repouso_log")
local ldir = S.dir .. "/logdir"
Log.info("antes da pasta")
Log.setDir(ldir)
Log.err("algo", "deu", "errado\ncom quebra")
local lines = Log.tail(10)
T.eq(#lines, 2, "pendente gravado ao definir a pasta")
T.ok(lines[2]:find("[erro] algo deu errado | com quebra", 1, true), "linha com nível e sem quebra")
for i = 1, 400 do Log.info("linha " .. i) end
Log.setDir(ldir) -- apara ao abrir
local after = Log.tail(1000)
T.ok(#after <= Log.MAX_LINES + 1 and after[#after]:find("linha 400", 1, true), "aparado, com as mais recentes")
Log.clear()
T.eq(#Log.tail(5), 0, "apagado")

T.suite("resumo de hoje na tela")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("mindwtr_url", "https://dav.exemplo/m")
local pdir = plug:icsDir()
os.execute("mkdir -p '" .. pdir .. "/.cache'")
local real_now = os.time()
local one = { { focused = true, status = "next", due = "", start = "", project = "", title = "Tarefa em foco" } }
require("repouso_safe").writeFile(Mindwtr.cachePath(pdir), Mindwtr.serialize(one, real_now))
Mindwtr.invalidate()
local ctx = plug:buildContext("standby")
T.ok(ctx.tasks_line and ctx.tasks_line:find("1 tarefa", 1, true), "resumo de hoje mostra as tarefas")
T.ok(not (ctx.today_line or ""):find("tarefa", 1, true), "tarefas em linha própria, fora do resumo dos eventos")
local tview = plug:buildView("standby")
local task_hit
for _, hb in ipairs(tview.repouso_hits or {}) do if hb.action and hb.action.tasks then task_hit = hb end end
T.ok(task_hit ~= nil, "botão das tarefas é tocável")
local opened
local Panels_ = require("repouso_panels")
local orig_show = Panels_.showTasks
Panels_.showTasks = function() opened = true end
plug:runAction({ tasks = true })
Panels_.showTasks = orig_show
T.ok(opened, "toque no botão abre as tarefas (não a agenda)")
local okv, view = pcall(plug.buildView, plug, "standby")
T.ok(okv and view[1][1][1]:getSize().h <= 800 - 36 - 39, "a tela continua cabendo")
plug:setSetting("mindwtr_today_line", false)
ctx = plug:buildContext("standby")
T.ok(not ctx.tasks_line, "pode ser desligado")
plug:setSetting("mindwtr_today_line", nil)
plug:setSetting("mindwtr_url", nil)
T.ok(not plug:mindwtrConfigured(), "sem endereço: integração desligada")

T.suite("servidor do Armazenamento em nuvem do KOReader")
T.eq(Mindwtr.encodePath("/Minha pasta/ação"), "/Minha%20pasta/a%C3%A7%C3%A3o", "caminho codificado, barras mantidas")
T.eq(Mindwtr.normFolder(""), "/", "raiz")
T.eq(Mindwtr.normFolder("mindwtr//"), "/mindwtr", "pasta normalizada")
T.eq(Mindwtr.joinUrl("https://dav.exemplo/dav/", "/Minha pasta"), "https://dav.exemplo/dav/Minha%20pasta/", "endereço + pasta")
T.eq(Mindwtr.joinUrl("https://dav.exemplo/dav", "/"), "https://dav.exemplo/dav/", "endereço na raiz")
T.eq(Mindwtr.dataUrl(Mindwtr.joinUrl("https://dav.exemplo/dav", "/m")), "https://dav.exemplo/dav/m/data.json", "data.json da pasta escolhida")

local cs_path = S.dir .. "/settings/cloudstorage.lua"
T.eq(#Mindwtr.cloudServers(cs_path), 0, "sem arquivo: nenhum servidor")
S.write(cs_path, [[return { cs_servers = {
  { name = "Casa", type = "webdav", address = "https://dav.exemplo/remote.php/dav/files/ana", username = "ana", password = "pw", url = "/Livros" },
  { name = "Caixa", type = "dropbox", password = "x", url = "/" },
  { name = "Errado", type = "webdav", address = "ftp://x" },
  "lixo",
} }]])
local servers = Mindwtr.cloudServers(cs_path)
T.eq(#servers, 1, "só os WebDAV válidos")
T.eq(servers[1].folder, "/Livros", "pasta do servidor")
T.eq(servers[1].username, "ana", "usuário lido do KOReader")
S.write(cs_path .. ".ruim", "isto não é lua {{{")
T.eq(#Mindwtr.cloudServers(cs_path .. ".ruim"), 0, "arquivo corrompido não derruba")
T.eq(Mindwtr.findCloud({ name = "Antigo", address = servers[1].address }, servers), servers[1], "acha pelo endereço se o nome mudou")
T.ok(Mindwtr.findCloud({ name = "Casa", address = "https://outro" }, servers) == nil, "endereço diferente não confunde")

local xml = [[<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:">
 <d:response><d:href>/remote.php/dav/files/ana/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
 <d:response><d:href>/remote.php/dav/files/ana/mindwtr/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
 <d:response><d:href>/remote.php/dav/files/ana/Minha%20pasta/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat></d:response>
 <d:response><d:href>/remote.php/dav/files/ana/A&amp;B/</d:href><d:propstat><d:prop><d:resourcetype><d:collection></d:collection></d:resourcetype></d:prop></d:propstat></d:response>
 <d:response><d:href>/remote.php/dav/files/ana/data.json</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>
 <d:response><d:href>/remote.php/dav/files/ana/livro.epub</d:href><d:propstat><d:prop><d:resourcetype></d:resourcetype></d:prop></d:propstat></d:response>
</d:multistatus>]]
local folders, has_data, has_enc = Mindwtr.parsePropfind(xml, "https://dav.exemplo/remote.php/dav/files/ana/")
T.eq(table.concat(folders, "|"), "A&B|mindwtr|Minha pasta", "subpastas, sem a pasta atual")
T.ok(has_data and not has_enc, "data.json reconhecido")
local f2 = Mindwtr.parsePropfind([[<D:multistatus xmlns:D="DAV:"><D:response><D:href>https://dav.exemplo/x/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response><D:response><D:href>https://dav.exemplo/x/y/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response></D:multistatus>]], "https://dav.exemplo/x/")
T.eq(table.concat(f2, "|"), "y", "href com endereço completo e prefixo D:")
T.eq(#Mindwtr.parsePropfind("", "https://x/"), 0, "resposta vazia")

local req_seen
local fake_dav = { request = function(url, opts)
    req_seen = { url = url, opts = opts }
    if url:find("proibida") then return nil, "HTTP 401", 401 end
    return xml
end }
local lf, lhas = Mindwtr.listFolder("https://dav.exemplo/remote.php/dav/files/ana", "ana", "pw", "/", fake_dav)
T.ok(lf and #lf == 3 and lhas, "lista a pasta")
T.eq(req_seen.opts.method, "PROPFIND", "usa PROPFIND")
T.eq(req_seen.opts.headers.Depth, "1", "só um nível")
T.eq(req_seen.opts.headers.Authorization, "Basic " .. HttpClient.base64("ana:pw"), "credenciais do KOReader")
local lnil, lerr = Mindwtr.listFolder("https://dav.exemplo/proibida", "ana", "x", "/", fake_dav)
T.ok(lnil == nil and lerr:find("senha", 1, true), "senha recusada na listagem")

T.suite("plugin usando o servidor do KOReader")
plug:setSetting("mindwtr_cloud", { name = "Casa", address = servers[1].address })
plug:setSetting("mindwtr_folder", "/mindwtr")
local orig_cs = Mindwtr.cloudServers
Mindwtr.cloudServers = function() return orig_cs(cs_path) end
T.ok(plug:mindwtrConfigured(), "servidor do KOReader liga a integração")
local su, suser, spass = plug:mindwtrSource()
T.eq(su, servers[1].address .. "/mindwtr/", "endereço da pasta escolhida")
T.ok(suser == "ana" and spass == "pw", "usuário e senha vêm do Armazenamento em nuvem")
T.ok(plug:getSetting("mindwtr_pass") == nil, "senha não é copiada para o Repouso")
Mindwtr.cloudServers = function() return {} end
local snil, serr = plug:mindwtrSource()
T.ok(snil == nil and serr:find("Armazenamento em nuvem", 1, true), "servidor apagado no KOReader: erro claro")
Mindwtr.cloudServers = function() return orig_cs(cs_path) end

local orig_list = Mindwtr.listFolder
Mindwtr.listFolder = function() return { "mindwtr", "Outra" }, true, false end
S.shown = {}
plug:setSetting("mindwtr_cloud", nil)
plug:browseMindwtrFolder(servers[1], "/", nil)
local dlg = S.shown[#S.shown]
T.ok(dlg and dlg.buttons and dlg.title:find("data.json", 1, true), "janela de pastas aberta")
T.eq(dlg.buttons[1][1].text, "✓ Usar esta pasta", "pasta com data.json marcada")
T.eq(dlg.buttons[2][1].text, "mindwtr/", "raiz: sem \"pasta acima\"")
dlg.buttons[1][1].callback()
local ref = plug:getSetting("mindwtr_cloud")
T.ok(ref and ref.name == "Casa" and ref.password == nil, "servidor guardado sem senha")
T.eq(plug:getSetting("mindwtr_folder"), "/", "pasta guardada")
Mindwtr.listFolder = function() return nil, "HTTP 500" end
S.shown = {}
plug:browseMindwtrFolder(servers[1], "/mindwtr", nil)
T.ok(S.shown[#S.shown] and S.shown[#S.shown].input == "/mindwtr", "listagem falhou: pede o caminho")
Mindwtr.listFolder = function()
    local many = {}
    for i = 1, 20 do many[i] = string.format("p%02d", i) end
    return many, false, false
end
S.shown = {}
plug:browseMindwtrFolder(servers[1], "/a", nil, 3)
dlg = S.shown[#S.shown]
T.ok(dlg.title:find("(3/3)", 1, true), "paginação das pastas")
T.eq(dlg.buttons[2][1].text, "‹ Pasta acima", "subpasta: pode subir")
Mindwtr.listFolder = orig_list
Mindwtr.cloudServers = orig_cs
plug:setSetting("mindwtr_cloud", nil)
plug:setSetting("mindwtr_folder", nil)
T.ok(not plug:mindwtrConfigured(), "desligado de novo")

T.suite("detalhes da tarefa")
local rich = Mindwtr.reduce({ tasks = {
    { id = "a", title = "Sem nada", status = "next" },
    { id = "b", title = "Completa", status = "next", isFocusedToday = true, dueDate = "2026-12-12",
      description = "Primeira linha\r\ncom \\ barra\tTAB\n\nSegundo parágrafo ação",
      checklist = { { title = "passo 1", isCompleted = true }, { title = "passo\n2" }, { isCompleted = true }, "x" },
      contexts = { "@casa", "@telefone" }, tags = { "#urgente" }, location = "Centro",
      priority = "high", energyLevel = "low", timeEstimate = "custom:90", assignedTo = "Rui",
      recurrence = { rule = "weekly" } },
    { id = "c", title = "Longa", status = "next", description = string.rep("ação ", 2000) },
} })
T.ok(rich[1].details == nil, "tarefa simples não tem detalhes")
local det = rich[2].details
T.eq(#det.checklist, 2, "lista sem itens inválidos")
T.eq(det.contexts, "@casa @telefone", "contextos")
T.eq(det.recurrence, "weekly", "repetição")
T.ok(#rich[3].details.description <= 4000 + 3, "descrição longa é cortada")
T.ok(rich[3].details.description:match("…$") and not rich[3].details.description:find("[\195][^\128-\191]"), "corte não parte acentos")
local dtext = Mindwtr.serializeDetails(rich, 1797000000)
local nlines = 0
for _ in dtext:gmatch("\n") do nlines = nlines + 1 end
T.ok(not dtext:find("\r", 1, true), "sem CR no arquivo")
local back_d = Mindwtr.parseDetails(dtext, 2, 1797000000)
T.eq(back_d.description, "Primeira linha\ncom \\ barra\tTAB\n\nSegundo parágrafo ação", "descrição volta igual (quebras, TAB, barra)")
T.eq(back_d.checklist[1].done, true, "item feito")
T.eq(back_d.checklist[2].title, "passo 2", "item da lista")
T.eq(back_d.estimate, "custom:90", "tempo estimado")
do
    local d1 = Mindwtr.parseDetails(dtext, 1, 1797000000)
    local only_id = d1 == nil or (d1.id ~= nil and next(d1, next(d1)) == nil and next(d1) == "id")
    T.ok(only_id, "tarefa sem detalhes (só a identificação)")
end
T.ok(Mindwtr.parseDetails(dtext, 2, 1797000001) == nil, "detalhes de outro download são ignorados")
T.ok(Mindwtr.parseDetails("lixo", 2) == nil, "arquivo estranho não derruba")
T.ok(Mindwtr.parseDetails(dtext, 22, 1797000000) == nil, "nº 22 não confunde com 2")

-- o download grava os detalhes com a mesma marca da lista
HttpClient.decodeJSON = function() return { tasks = { { id = "b", title = "Com descrição", status = "next", description = "Texto" } } } end
local okd = Mindwtr.fetch(dir, "https://dav.exemplo/m", "", "", fakeHttp({ ["https://dav.exemplo/m/data.json"] = { "X" } }))
HttpClient.decodeJSON = orig_decode
local dl, dfetched = Mindwtr.load(dir)
T.ok(okd and dl and #dl == 1, "download com detalhes")
T.eq((Mindwtr.loadDetails(dir, 1, dfetched) or {}).description, "Texto", "detalhes lidos do mesmo download")

local now_d = loc(2026, 12, 12, 9)
local sel_d = Mindwtr.select(Mindwtr.deserialize(Mindwtr.serialize(rich, 1797000000)), now_d)
local it_b = sel_d.focus[1]
T.eq(it_b.title, "Completa", "tarefa em foco")
S.textboxes = {}
local ditems = Panels.taskDetailItems(w, c, it_b, back_d, now_d)
T.ok(#ditems > 0, "detalhes com conteúdo")
local alltext = {}
for _, tb in ipairs(S.textboxes) do table.insert(alltext, tb.text) end
alltext = table.concat(alltext, "\n")
for _, want in ipairs({ "Em foco", "Próxima ação", "Prazo: 12/12/2026", "@casa", "#urgente", "Prioridade: alta",
    "Energia: pouca", "Tempo estimado: 1h30", "Responsável: Rui", "Repete: toda semana", "✓ passo 1", "○ passo 2",
    "Segundo parágrafo" }) do
    T.ok(alltext:find(want, 1, true), "detalhe: " .. want)
end
local dark_ok = true
for _, tb in ipairs(S.textboxes) do if tb.bgcolor ~= c.bg then dark_ok = false end end
T.ok(dark_ok, "detalhes no fundo do tema escuro")
local long_items = Panels.taskDetailItems(w, c, sel_d.next[#sel_d.next], Mindwtr.parseDetails(dtext, 3, 1797000000), now_d)
local pgs = Popup.paginate(long_items, Popup.fixedBodyHeight(), w, true)
T.ok(#pgs > 1, "descrição longa vira várias páginas")
for _, pg in ipairs(pgs) do T.ok(pg:getSize().h <= Popup.fixedBodyHeight(), "página de detalhes cabe") end
T.eq(#Panels.taskDetailItems(w, c, sel_d.next[1], nil, now_d) > 0, true, "sem arquivo de detalhes: janela ainda abre")

-- toque numa tarefa abre os detalhes
local tapped
local titems = Panels.taskItems(w, c, sel_d, now_d, nil, function(it) tapped = it end)
local target
for _, x in ipairs(titems) do if x.tap_callback then target = x break end end
T.ok(target ~= nil, "tarefas são tocáveis")
local pop = Popup:new{ title = "Tarefas", colors = c, pages = { require("ui/widget/verticalgroup"):new{ target } } }
pop.frame = pop.frame or {}
pop.frame.dimen = { x = 0, y = 0, w = 600, h = 800 }
target.dimen = { x = 20, y = 100, w = 500, h = 40 }
pop:onTapOutside(nil, { pos = { x = 50, y = 110 } })
T.ok(tapped and tapped.title == "Completa", "toque chama a tarefa certa")
tapped = nil
pop:onTapOutside(nil, { pos = { x = 50, y = 400 } })
T.ok(tapped == nil, "toque fora da tarefa não abre nada")
