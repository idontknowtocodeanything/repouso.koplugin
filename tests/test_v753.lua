-- 7.5.3: itens da lista (checklist) de uma tarefa do Mindwtr marcados no Kindle.
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local HttpClient = require("repouso_http")
local Dashboard = require("main")
local Mindwtr = require("repouso_mindwtr")
local Queue = require("repouso_mwqueue")
local Panels = require("repouso_panels")

T.suite("7.5.3: marcar um item da lista no data.json")
local DOC = '{"version":3,"tasks":[{"id":"a","title":"Revisar","status":"next","rev":4,'
    .. '"checklist":[{"id":"c1","title":"Ler o comentário","isCompleted":false},'
    .. '{"id":"c2","title":"Item \\"citado\\"","isCompleted":false},{"id":"c3","title":"Dup"},{"id":"c4","title":"Dup","isCompleted":false}]},'
    .. '{"id":"b","title":"Outra","status":"next"}],"projects":[]}'
local new = Mindwtr.checkInText(DOC, "a", "Ler o comentário", 1, true, 0)
T.ok(new ~= nil, "marca")
local data = HttpClient.decodeJSON(new)
local t = data.tasks[1]
T.eq(t.checklist[1].isCompleted, true, "o item ficou feito")
T.eq(t.checklist[2].isCompleted, false, "os outros ficam iguais")
T.eq(t.rev, 5, "rev + 1 (o Mindwtr fica com a versão do Kindle)")
T.eq(t.revBy, "repouso-kindle", "revBy")
T.ok(new:find('{"id":"b","title":"Outra","status":"next"}', 1, true), "a outra tarefa fica byte a byte")
local n2 = Mindwtr.checkInText(DOC, "a", 'Item "citado"', 1, true, 0)
T.eq(HttpClient.decodeJSON(n2).tasks[1].checklist[2].isCompleted, true, "nome com aspas")
local n3 = Mindwtr.checkInText(DOC, "a", "Dup", 1, true, 0)
T.eq(HttpClient.decodeJSON(n3).tasks[1].checklist[3].isCompleted, true, "sem isCompleted: acrescenta")
local n4 = Mindwtr.checkInText(DOC, "a", "Dup", 2, true, 0)
local c4 = HttpClient.decodeJSON(n4).tasks[1].checklist
T.ok(c4[4].isCompleted == true and c4[3].isCompleted == nil, "nome repetido: a 2ª ocorrência")
local back = Mindwtr.checkInText(new, "a", "Ler o comentário", 1, false, 0)
T.eq(HttpClient.decodeJSON(back).tasks[1].checklist[1].isCompleted, false, "desmarca")
local nn, why = Mindwtr.checkInText(DOC, "a", "Não existe", 1, true, 0)
T.ok(nn == nil and why == "item não encontrado", "item que sumiu: não grava")
T.eq(select(2, Mindwtr.checkInText(DOC, "zz", "x", 1, true, 0)), "não encontrada", "tarefa que sumiu")
local edit, check = Mindwtr.checkOp("a", "Ler o comentário", 1, true, 0)
T.ok(check(HttpClient.decodeJSON(edit(DOC))), "a conferência aceita o texto novo")
T.ok(not check(HttpClient.decodeJSON(DOC)), "e recusa o antigo")

T.suite("7.5.3: fila dos itens da lista")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://dav.exemplo/mw/", "u", "p" end
plug:setSetting("mindwtr_queue", nil)
T.ok(Queue.pushCheck(plug, "a", "Revisar", "Ler o comentário", 1, true), "na fila")
T.ok(Queue.pushCheck(plug, "a", "Revisar", "Ler o comentário", 1, false), "tocou de novo")
T.eq(#Queue.list(plug), 1, "fica só o último toque do item")
T.eq(Queue.checks(plug, "a")["Ler o comentário\0" .. 1], false, "o estado esperando envio")
T.eq(Queue.pending(plug, "a"), nil, "não bloqueia Feita e Amanhã")
Queue.pushCheck(plug, "a", "Revisar", "Ler o comentário", 1, true)
local store = { text = DOC, puts = 0 }
local dav = { request = function(_, o)
    if o.method == "PUT" then store.puts = store.puts + 1; store.text = o.body; return "", nil, 204 end
    return store.text, nil, 200, { etag = '"1"' }
end }
local sent = Queue.flush(plug, dav)
T.eq(sent, 1, "a fila manda o item junto com as outras mudanças")
T.eq(HttpClient.decodeJSON(store.text).tasks[1].checklist[1].isCompleted, true, "gravado no Mindwtr")

T.suite("7.5.3: tocar no item da janela da tarefa")
do
    store.text, store.puts = DOC, 0
    plug:setSetting("mindwtr_queue", nil)
    plug:setSetting("bg_downloads", false)
    local real_load = Mindwtr.loadDetails
    Mindwtr.loadDetails = function()
        return { id = "a", checklist = { { title = "Ler o comentário", done = false }, { title = 'Item "citado"', done = false } } }
    end
    local it = { title = "Revisar", order = 1, status = "next" }
    local pop = Panels.showTaskDetails(plug, it, 1)
    local function rows(p)
        local out = {}
        local function walk(w, seen)
            if type(w) ~= "table" or seen[w] then return end
            seen[w] = true
            if w.tap_callback and w.exact_tap then out[#out + 1] = w end
            for _, ch in ipairs(w) do walk(ch, seen) end
        end
        walk(p.pages, {})
        return out
    end
    local function texts(w, acc, seen)
        acc, seen = acc or {}, seen or {}
        if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
        seen[w] = true
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, ch in ipairs(w) do texts(ch, acc, seen) end
        return table.concat(acc, "\n")
    end
    local r = rows(pop)
    T.eq(#r, 2, "cada item da lista responde ao toque")
    r[1].tap_callback()
    T.ok(texts(pop.pages):find("✓ Ler o comentário", 1, true), "marca na hora, na mesma janela")
    T.eq(#Queue.list(plug), 1, "e guarda para enviar")
    -- a janela de novo (antes do envio): o item continua marcado
    local pop2 = Panels.showTaskDetails(plug, it, 1)
    T.ok(texts(pop2.pages):find("✓ Ler o comentário", 1, true), "reaberta: continua marcado")
    -- sem Wi-Fi: fica na fila
    local real_nm = package.loaded["ui/network/manager"]
    local NM = { isConnected = function() return false end }
    package.loaded["ui/network/manager"] = NM
    Panels.sendChecks(plug, dav)
    T.eq(store.puts, 0, "sem Wi-Fi: nada sai")
    T.eq(#Queue.list(plug), 1, "e fica na fila")
    NM.isConnected = function() return true end
    Panels.sendChecks(plug, dav)
    T.eq(store.puts, 1, "com Wi-Fi: uma gravação")
    T.eq(HttpClient.decodeJSON(store.text).tasks[1].checklist[1].isCompleted, true, "no Mindwtr")
    T.eq(#Queue.list(plug), 0, "a fila esvazia")
    package.loaded["ui/network/manager"] = real_nm
    Mindwtr.loadDetails = real_load
    plug:setSetting("bg_downloads", nil)
end
