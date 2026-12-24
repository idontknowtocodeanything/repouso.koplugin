-- 5.2: voltar à versão anterior, conferência completa, fila do Mindwtr.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local Updater = require("repouso_updater")

local function write(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
local function plugin(dir, ver, extra)
    os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/icons'")
    write(dir .. "/_meta.lua", 'return { version = "' .. ver .. '" }')
    write(dir .. "/main.lua", "return " .. string.format("%q", "main " .. ver))
    write(dir .. "/repouso_a.lua", "return 1")
    write(dir .. "/icons/x.svg", "<svg>" .. ver .. "</svg>")
    write(dir .. "/notas.txt", "não é do plugin")
    if extra then write(dir .. "/" .. extra, "return 2") end
end

T.suite("5.2: guardar a versão instalada")
local D = TESTDIR .. "/plug"
plugin(D, "5.1.0")
T.eq(Updater.backupVersion(D), nil, "sem cópia ainda")
T.eq(Updater.restore(D, lfs), nil, "voltar sem cópia: recusa")
local n = Updater.backup(D, lfs)
T.eq(n, 4, "guarda os 4 arquivos do plugin")
T.eq(Updater.backupVersion(D), "5.1.0", "versão guardada")
T.eq(read(D .. "/.anterior/notas.txt"), nil, "arquivo que não é do plugin fica fora")
T.eq(read(D .. "/.anterior/icons/x.svg"), "<svg>5.1.0</svg>", "ícones também")
T.ok(not lfs.attributes(D .. "/.anterior.novo"), "sem pasta temporária sobrando")
local files = Updater.localFiles(D, lfs)
local listed = table.concat(files, ",")
T.ok(not listed:find(".anterior", 1, true), "a cópia não entra na lista do plugin")

T.suite("5.2: voltar e voltar de novo")
-- "atualiza" para a 5.2.0 (com um módulo novo)
write(D .. "/_meta.lua", 'return { version = "5.2.0" }')
write(D .. "/main.lua", 'return "main 5.2.0"')
write(D .. "/repouso_novo.lua", "return 3")
local v, c = Updater.restore(D, lfs)
T.eq(v, "5.1.0", "voltou para a 5.1.0")
T.ok(c and c >= 4, "copiou os arquivos")
T.eq(Updater.installed(D), "5.1.0", "_meta da 5.1.0")
T.eq(read(D .. "/main.lua"), 'return "main 5.1.0"', "main.lua da 5.1.0")
T.eq(Updater.backupVersion(D), "5.2.0", "a 5.2.0 ficou guardada")
T.ok(not lfs.attributes(D .. "/.anterior.voltar"), "sem pasta de troca sobrando")
T.eq(read(D .. "/notas.txt"), "não é do plugin", "não mexe no que não é do plugin")
T.eq(read(D .. "/repouso_novo.lua"), nil, "7.2: módulo que só a 5.2.0 tinha sai da pasta")
T.eq(read(D .. "/.anterior/repouso_novo.lua"), "return 3", "7.2: e segue guardado")
local v2 = Updater.restore(D, lfs)
T.eq(v2, "5.2.0", "e volta de novo à 5.2.0")
T.eq(read(D .. "/main.lua"), 'return "main 5.2.0"', "main.lua da 5.2.0")
T.eq(read(D .. "/repouso_novo.lua"), "return 3", "7.2: o módulo novo volta junto")

T.suite("5.2: cópia estragada não é usada")
write(D .. "/.anterior/repouso_a.lua", "isto não é lua (")
local bad, err = Updater.restore(D, lfs)
T.eq(bad, nil, "recusa")
T.ok(tostring(err):find("inválido", 1, true), "diz qual arquivo")
T.eq(Updater.installed(D), "5.2.0", "nada mudou")
T.eq(Updater.backupVersion(D), "5.1.0", "e a cópia continua lá")

T.suite("5.2: a atualização guarda antes de instalar")
plugin(D, "5.1.0")
local remote = { ["_meta.lua"] = 'return { version = "5.2.0" }', ["main.lua"] = 'return "main 5.2.0"' }
local http = {
    get = function(url)
        if url:find("/commits/", 1, true) then return string.rep("a", 40) end
        if url:find("/git/trees/", 1, true) then return "TREE" end
        local f = url:match("/([^/]+)$")
        return remote[f]
    end,
    decodeJSON = function() return { tree = { { type = "blob", path = "_meta.lua" }, { type = "blob", path = "main.lua" } } } end,
}
local iv = Updater.install(http, D, lfs)
T.eq(iv, "5.2.0", "instalou")
T.eq(Updater.backupVersion(D), "5.1.0", "guardou a 5.1.0 antes")
T.eq(read(D .. "/.anterior/main.lua"), 'return "main 5.1.0"', "com o main.lua antigo")
os.execute("rm -rf '" .. D .. "'")

T.suite("5.2: Testar configuração confere a gravação do Mindwtr")
local Main = require("main")
local calls = {}
local function fakeHttp(allow, opt_code, etag)
    return { request = function(url, o)
        calls[#calls + 1] = o.method or "GET"
        if o.method == "OPTIONS" then return allow and "" or nil, nil, opt_code or 200, allow and { allow = allow } or {} end
        return "{}", nil, 200, { etag = etag }
    end }
end
local out = Main.mindwtrWriteCheck(fakeHttp("OPTIONS, GET, PUT, PROPFIND"), "u", {}, { etag = '"1"' })
T.ok(out[1]:find("^✓") and out[1]:find("aceita gravação"), "PUT permitido")
T.ok(out[2]:find("^✓") and out[2]:find("ETag"), "ETag")
for _, m in ipairs(calls) do T.ok(m ~= "PUT", "nunca grava ao testar") end
out = Main.mindwtrWriteCheck(fakeHttp("OPTIONS, GET, PROPFIND"), "u", {}, nil)
T.ok(out[1]:find("^✗") and out[1]:find("só leitura"), "sem PUT: avisa")
T.ok(out[2]:find("^·") and out[2]:find("ETag"), "sem ETag: avisa")
out = Main.mindwtrWriteCheck(fakeHttp(nil, 403), "u", {}, nil)
T.ok(out[1]:find("sem permissão"), "403 no OPTIONS")
out = Main.mindwtrWriteCheck(fakeHttp(nil, 405), "u", {}, nil)
T.ok(out[1]:find("^·"), "servidor que não responde OPTIONS: só informa")

T.suite("5.2: Testar configuração confere pastas e grifos")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
plug:setSetting("news_save_dir", TESTDIR .. "/salvas-teste")
local Extras = require("repouso_extras")
local real = Extras.Highlight.today
Extras.Highlight.today = function() return { text = string.rep("palavra ", 20) } end
plug:setSetting("lock_template", "quote")
local lines = table.concat(plug:testLocal(), "\n")
T.ok(lines:find("✓ Notícias salvas: a pasta aceita gravar (salvas-teste)", 1, true), "pasta gravável")
T.ok(not lfs.attributes(TESTDIR .. "/salvas-teste/.repouso-teste"), "sem arquivo de teste sobrando")
T.ok(lines:find("✓ Grifo do dia: “palavra", 1, true) and lines:find("…”", 1, true), "grifo encurtado")
Extras.Highlight.today = function() return nil end
lines = table.concat(plug:testLocal(), "\n")
T.ok(lines:find("nenhum grifo", 1, true), "sem grifos: explica")
plug:setSetting("lock_template", nil)
plug:setSetting("show_quote", false)
lines = table.concat(plug:testLocal(), "\n")
T.ok(not lines:find("Grifo do dia", 1, true), "grifo desligado: nem testa")
plug:setSetting("show_quote", nil)
write(TESTDIR .. "/arquivo", "x")
plug:setSetting("news_save_dir", TESTDIR .. "/arquivo/sub")
lines = table.concat(plug:testLocal(), "\n")
T.ok(lines:find("✗ Notícias salvas", 1, true), "pasta impossível: ✗")
T.ok(lines:find("Versão anterior", 1, true), "fala da versão anterior")
Extras.Highlight.today = real
plug:setSetting("news_save_dir", nil)

T.suite("5.2: fila do Mindwtr")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Mindwtr = require("repouso_mindwtr")
local Queue = require("repouso_mwqueue")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://dav.exemplo/mw/", "u", "p" end
plug:setSetting("mindwtr_queue", nil)
local t_tap = os.time{ year = 2026, month = 5, day = 10, hour = 21 }
T.ok(Queue.push(plug, "complete", "t1", "Comprar pão", t_tap), "feita na fila")
T.eq(Queue.push(plug, "complete", "t1", "Comprar pão", t_tap), nil, "a mesma duas vezes: não")
T.ok(Queue.push(plug, "postpone", "t2", "Reunião", t_tap), "amanhã na fila")
T.ok(Queue.push(plug, "add", nil, "Regar", t_tap), "nova na fila")
T.eq(Queue.push(plug, "complete", "", "x"), nil, "sem id: não")
T.eq(#Queue.list(plug), 3, "três esperando")
T.eq(Queue.pending(plug, "t1"), "complete", "a tarefa sabe que está na fila")
local add_id = Queue.list(plug)[3].id
T.ok(type(add_id) == "string" and #add_id == 36, "nova já tem id")

-- 5.3.1: a fila vai numa gravação só (um GET e um PUT), num WebDAV de mentira
local QDOC = '{"version":3,"tasks":[{"id":"t1","title":"Comprar pão","status":"next"},'
    .. '{"id":"t2","title":"Reunião","status":"done"},{"id":"t5","title":"Ler","status":"next"}],"projects":[]}'
local qs = { text = QDOC, gets = 0, puts = 0, up = false }
local qdav = { request = function(_, o)
    if not qs.up then return nil, "timeout" end
    if o.method == "PUT" then qs.puts = qs.puts + 1; qs.text = o.body; return "", nil, 204 end
    qs.gets = qs.gets + 1
    return qs.text, nil, 200, { etag = '"' .. #qs.text .. '"' }
end }
-- sem rede: nada sai da fila, a ordem fica
local sent, _, ferr = Queue.flush(plug, qdav)
T.eq(sent, 0, "sem rede: nada enviado")
T.ok(ferr and ferr:find("timeout"), "diz o erro")
T.eq(#Queue.list(plug), 3, "e nada sai da fila")
qs.up = true
local dropped
sent, dropped, ferr = Queue.flush(plug, qdav)
T.eq(sent, 2, "com rede: feita e nova enviadas")
T.eq(dropped, 1, "adiar uma tarefa já feita: sai da fila")
T.eq(ferr, nil, "sem erro")
T.eq(#Queue.list(plug), 0, "fila vazia")
T.eq(plug:getSetting("mindwtr_queue"), nil, "nada guardado")
T.eq(qs.gets, 1, "um download só para a fila toda")
T.eq(qs.puts, 1, "e um envio só")
local qdata = require("repouso_http").decodeJSON(qs.text)
local byId = {}
for _, t in ipairs(qdata.tasks) do byId[t.id] = t end
T.eq(byId.t1.status, "done", "feita gravada")
T.ok(byId[add_id] and byId[add_id].status == "inbox" and byId[add_id].title == "Regar", "nova: com o mesmo id")
-- amanhã enviado meses depois: fica para hoje, não para o passado
plug:setSetting("mindwtr_queue", { { op = "postpone", id = "t5", at = t_tap } })
Queue.flush(plug, qdav)
local pout = {}
Mindwtr.postponeInText(QDOC, "t5", os.time() - 86400, pout)
qdata = require("repouso_http").decodeJSON(qs.text)
for _, t in ipairs(qdata.tasks) do byId[t.id] = t end
T.eq(byId.t5[pout.field], pout.value, "amanhã enviado meses depois: fica para hoje, não para o passado")
local recent = os.time() - 3600
plug:setSetting("mindwtr_queue", { { op = "postpone", id = "t5", at = recent } })
qs.text = QDOC
Queue.flush(plug, qdav)
pout = {}
Mindwtr.postponeInText(QDOC, "t5", recent, pout)
qdata = require("repouso_http").decodeJSON(qs.text)
for _, t in ipairs(qdata.tasks) do byId[t.id] = t end
T.eq(byId.t5[pout.field], pout.value, "envio no mesmo dia: amanhã a partir do toque")
-- erro do servidor no envio: a fila inteira fica
plug:setSetting("mindwtr_queue", { { op = "complete", id = "t5", at = recent } })
local realReq = qdav.request
qdav.request = function(u, o) if o.method == "PUT" then return nil, "HTTP 500", 500 end return realReq(u, o) end
sent = Queue.flush(plug, qdav)
T.eq(sent, 0, "servidor recusou: nada enviado")
T.eq(#Queue.list(plug), 1, "e a mudança continua na fila")
qdav.request = realReq
plug:setSetting("mindwtr_queue", nil)
local realMw = { c = Mindwtr.complete, p = Mindwtr.postpone, a = Mindwtr.add }

T.suite("5.2: tarefa nova enviada duas vezes não duplica")
local DOC = '{"version":3,"tasks":[{"id":"t1","title":"A","status":"next"}],"projects":[]}'
local store = { text = DOC, puts = 0 }
local dav = { request = function(url, o)
    if o.method == "PUT" then store.puts = store.puts + 1; store.text = o.body; return "", nil, 204 end
    return store.text, nil, 200, { etag = '"' .. #store.text .. '"' }
end }
local fixed = "11111111-2222-4333-8444-555555555555"
T.ok(Mindwtr.add(TESTDIR, "https://dav.exemplo/mw/", "u", "p", "Nova", dav, t_tap, fixed), "primeiro envio")
local again, why = Mindwtr.add(TESTDIR, "https://dav.exemplo/mw/", "u", "p", "Nova", dav, t_tap, fixed)
T.eq(again, nil, "segundo envio não grava")
T.eq(why, Mindwtr.reasonText("já adicionada"), "porque já chegou")
T.eq(store.puts, 1, "um PUT só")
local count, pos = 0, 1
while true do local a, b = store.text:find(fixed, pos, true); if not a then break end; count = count + 1; pos = b + 1 end
T.eq(count, 1, "a tarefa aparece uma vez")

T.suite("5.2: sem Wi-Fi, pergunta se deixa na fila")
local wifi = false
package.loaded["ui/network/manager"] = { isConnected = function() return wifi end,
    runWhenOnline = function(_, f) wifi = true; f() end }
local real_details = Mindwtr.loadDetails
Mindwtr.loadDetails = function() return { id = "t9" } end
S.shown = {}
Panels.confirmTaskDone(plug, { title = "Lavar" }, "t9")
local confirm = S.shown[#S.shown]
confirm.ok_callback(); S.runScheduled()
local ask = S.shown[#S.shown]
T.ok(ask and ask.ok_text == "Enviar depois" and ask.cancel_text == "Ligar Wi-Fi", "Enviar depois / Ligar Wi-Fi")
T.eq(ask.dismissable, false, "toque fora não decide sozinho")
ask.ok_callback(); S.runScheduled()
T.eq(Queue.pending(plug, "t9"), "complete", "Enviar depois: na fila")
local det = Panels.showTaskDetails(plug, { title = "Lavar", order = 1 }, 0)
local labels = {}
for _, b in ipairs(Popup.flatButtons(det.buttons)) do labels[#labels + 1] = b.text .. (b.enabled == false and "(x)" or "") end
T.eq(table.concat(labels, ","), "Tarefas,Feita: esperando o Wi-Fi(x)", "detalhes mostram que está esperando")
local tp = Panels.showTasks(plug)
T.ok(tp.subtitle:find("1 esperando o Wi-Fi", 1, true), "lista mostra a fila")
-- Ligar Wi-Fi: grava na hora
local wrote = 0
Mindwtr.postpone = function() wrote = wrote + 1; return true end
wifi = false
S.shown = {}
Panels.confirmTaskPostpone(plug, { title = "Lavar" }, "t9")
S.shown[#S.shown].ok_callback(); S.runScheduled()
S.shown[#S.shown].cancel_callback(); S.runScheduled()
T.eq(wrote, 1, "Ligar Wi-Fi: grava já")
T.eq(Queue.pending(plug, "t9"), "complete", "a fila continua com a outra")
Mindwtr.postpone = realMw.p
-- 7.18: depois de concluir, volta para onde a tarefa foi aberta
do
    local real_tasks, lists, back_n = Panels.showTasks, 0, 0
    Panels.showTasks = function() lists = lists + 1 end
    Mindwtr.postpone = function() return true end
    wifi = true
    local function finish(back)
        Mindwtr.loadDetails = function() return { id = "t8" } end
        local pop = Panels.showTaskDetails(plug, { title = "Varrer", order = 1 }, 0, back)
        local closed = 0
        pop.close = function() closed = closed + 1 end
        for _, b in ipairs(Popup.flatButtons(pop.buttons)) do
            if b.text == "Amanhã" then T.ok(not b.close, "a janela espera a confirmação"); b.callback(pop) end
        end
        T.eq(closed, 0, "perguntando: a tarefa continua aberta (Cancelar volta a ela)")
        S.shown[#S.shown].ok_callback(); S.runScheduled()
        T.eq(closed, 1, "confirmou: a janela da tarefa fecha")
    end
    finish(nil)
    T.eq(lists, 0, "aberta do painel, do relógio ou de um cartão: nenhuma lista por cima")
    finish({ text = "‹ Agenda", callback = function() back_n = back_n + 1 end })
    T.eq(back_n .. "," .. lists, "1,0", "aberta da agenda: volta à agenda")
    plug.standby_screen = { page = "tasks", render = function() end }
    local pop = Panels.showTaskDetails(plug, { title = "Varrer", order = 1 }, 0)
    T.eq(Popup.flatButtons(pop.buttons)[1].text, "Feita ✓", "na aba Tarefas: sem o botão que repete a lista")
    plug.standby_screen = nil
    Panels.showTasks, Mindwtr.postpone = real_tasks, realMw.p
end
-- conectou: envia sozinho
local realMany = Mindwtr.writeMany
Mindwtr.writeMany = function(_, _, _, _, ops, _, _, result)
    wrote = wrote + 10 * #ops
    result.applied, result.dropped = {}, {}
    for i = 1, #ops do result.applied[i] = i end
    return true
end
wifi = true
Main._suspended = true
T.eq(plug:flushMindwtrQueue(), nil, "Kindle bloqueado: espera")
Main._suspended = nil
local s2 = plug:flushMindwtrQueue()
T.eq(s2, 1, "Wi-Fi conectado: envia")
T.eq(wrote, 11, "a feita foi enviada")
T.ok(Main.diag.mindwtr_queue:find("1 enviada", 1, true), "diagnóstico")
T.eq(#Queue.list(plug), 0, "fila vazia")
plug:onNetworkConnected()
Mindwtr.writeMany = realMany
Mindwtr.loadDetails = real_details
package.loaded["ui/network/manager"] = nil
