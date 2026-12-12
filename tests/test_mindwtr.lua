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
T.eq(Mindwtr.dueLabel(sel.today[1], now), "atrasada · 10-12", "rótulo da atrasada")
local timed
for _, it in ipairs(sel.today) do if it.title:find("Reunião") then timed = it end end
T.eq(Mindwtr.dueLabel(timed, now), "hoje 14:00", "rótulo com hora")
local names = {}
for _, it in ipairs(sel.next) do names[#names + 1] = it.title end
T.eq(table.concat(names, "|"), "Ler artigo", "próximas ações sem as de início futuro")
T.eq(sel.count_today, 4, "contagem para o resumo")
T.eq(Mindwtr.todayText(sel), "4 tarefas para hoje", "texto do resumo")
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
T.ok(ctx.today_line and ctx.today_line:find("1 tarefa", 1, true), "resumo de hoje mostra as tarefas")
local okv, view = pcall(plug.buildView, plug, "standby")
T.ok(okv and view[1][1][1]:getSize().h <= 800 - 2 * math.floor(600 * 0.06), "a tela continua cabendo")
plug:setSetting("mindwtr_today_line", false)
ctx = plug:buildContext("standby")
T.ok(not (ctx.today_line or ""):find("tarefa", 1, true), "pode ser desligado")
plug:setSetting("mindwtr_today_line", nil)
plug:setSetting("mindwtr_url", nil)
T.ok(not plug:mindwtrConfigured(), "sem endereço: integração desligada")
