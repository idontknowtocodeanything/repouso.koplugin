-- 4.8.4: mark a task as done in Mindwtr (only the task's fields change).
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = require("json_mini")
local Mindwtr = require("repouso_mindwtr")
local HttpClient = require("repouso_http")

local DOC = [[{"version":3,"tasks":[
 {"id":"t1","title":"Comprar pão","status":"next","isFocusedToday":true,"updatedAt":"2026-01-01T00:00:00.000Z","rev":4,"revBy":"phone","checklist":[{"id":"c","title":"a \"x\" }","isCompleted":false,"updatedAt":"keep"}],"focusOrder":2},
 {"id":"t2","title":"Ligar {pro} banco","status":"inbox","createdAt":"2026-01-01T00:00:00.000Z","updatedAt":"2026-01-01T00:00:00.000Z"},
 {"id":"t3","title":"Regar","status":"next","recurrence":{"rule":"daily"},"updatedAt":"x"},
 {"id":"t4","title":"Velha","status":"done","completedAt":"2025-01-01T00:00:00.000Z","updatedAt":"x"}
],"projects":[{"id":"p","title":"Casa é","updatedAt":"y"}],"settings":{"a":[]}}]]

local NOW = 1797562800
local function decode(s) return HttpClient.decodeJSON(s) end
local function byId(data, id) for _, t in ipairs(data.tasks) do if t.id == id then return t end end end

T.suite("4.8.4: marcar como feita no texto do data.json")
local new, why = Mindwtr.completeInText(DOC, "t1", NOW)
T.ok(new ~= nil, "t1 marcada: " .. tostring(why))
local data = decode(new)
local t1 = data and byId(data, "t1")
T.ok(t1 and t1.status == "done", "status done")
T.ok(t1 and t1.rev == 5 and t1.revBy == Mindwtr.REV_BY, "revisão + 1 (vence na sincronização)")
T.ok(t1 and t1.isFocusedToday == false, "sai do foco de hoje")
T.eq(t1 and t1.completedAt, Mindwtr.isoNow(NOW), "completedAt agora")
T.eq(t1 and t1.updatedAt, Mindwtr.isoNow(NOW), "updatedAt agora")
T.eq(t1 and t1.checklist[1].updatedAt, "keep", "campos de dentro (lista) intactos")
T.ok(not new:find('"focusOrder"', 1, true), "focusOrder sai (como no app)")
T.eq(t1 and t1.checklist[1].title, 'a "x" }', "texto com aspas e chaves intacto")
-- the rest of the file stays the same, byte for byte
local a1 = DOC:find('{"id":"t2"', 1, true)
T.eq(new:sub((new:find('{"id":"t2"', 1, true))), DOC:sub(a1), "as outras tarefas e o resto do arquivo não mudam")
T.eq(new:sub(1, 30), DOC:sub(1, 30), "começo igual")

local n2 = Mindwtr.completeInText(DOC, "t2", NOW)
local nc = Mindwtr.completeInText('{"tasks":[{"id":"x","cancelledAt":"y","status":"next","focusOrder":1}]}', "x", NOW)
T.ok(nc and decode(nc) and not nc:find("cancelledAt", 1, true) and not nc:find("focusOrder", 1, true), "remove os dois campos e continua JSON válido")
local t2 = n2 and byId(decode(n2), "t2")
T.ok(t2 and t2.status == "done" and t2.rev == 1 and t2.revBy == Mindwtr.REV_BY, "sem rev: ganha rev 1 e os campos que faltam")
T.ok(t2 and t2.title == "Ligar {pro} banco", "título com chaves")

T.eq(select(2, Mindwtr.completeInText(DOC, "t3", NOW)), "repetida", "repetida: fica para o app (ele cria a próxima)")
T.eq(select(2, Mindwtr.completeInText(DOC, "t4", NOW)), "já feita", "já feita")
T.eq(select(2, Mindwtr.completeInText(DOC, "zz", NOW)), "não encontrada", "inexistente")
T.ok(Mindwtr.completeInText("[1,2]", "t1", NOW) == nil, "arquivo estranho: não grava")
T.ok(Mindwtr.completeInText('{"tasks":[{"id":"t1",', "t1", NOW) == nil, "arquivo cortado: não grava")

T.suite("4.8.4: gravação com ETag")
local dir = S.dir .. "/mw484"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local remote, etag, puts = DOC, '"e1"', {}
local http = { request = function(url, opts)
    if (opts.method or "GET") == "GET" then return remote, nil, 200, { etag = etag } end
    puts[#puts + 1] = opts
    if opts.headers["If-Match"] ~= etag then return nil, "HTTP 412", 412 end
    remote, etag = opts.body, '"e2"'
    return "", nil, 204
end }
local ok, err = Mindwtr.complete(dir, "https://dav.exemplo/mindwtr/", "u", "p", "t1", http, NOW)
T.ok(ok, "gravou: " .. tostring(err))
T.eq(puts[1].headers["If-Match"], '"e1"', "manda o ETag (não sobrescreve mudança de outro aparelho)")
T.ok(puts[1].headers.Authorization ~= nil, "com a senha do WebDAV")
T.ok(byId(decode(remote), "t1").status == "done", "servidor recebeu a tarefa feita")
local tasks = Mindwtr.load(dir)
local still = false
for _, t in ipairs(tasks or {}) do if t.title == "Comprar pão" then still = true end end
T.ok(tasks and not still, "sai da lista do Kindle na hora")

-- changed midway (412): downloads again and writes over the new version
remote, etag, puts = DOC, '"e5"', {}
local first = true
http.request = function(url, opts)
    if (opts.method or "GET") == "GET" then
        if first then first = false; return remote, nil, 200, { etag = '"velho"' } end
        return remote, nil, 200, { etag = etag }
    end
    puts[#puts + 1] = opts
    if opts.headers["If-Match"] ~= etag then return nil, "HTTP 412", 412 end
    remote = opts.body
    return "", nil, 204
end
ok = Mindwtr.complete(dir, "https://dav.exemplo/mindwtr/", "u", "p", "t2", http, NOW)
T.ok(ok and #puts == 2, "ETag velho: tenta de novo com o novo")
local okr, rerr = Mindwtr.complete(dir, "https://dav.exemplo/mindwtr/", "u", "p", "t3", http, NOW)
T.ok(not okr and rerr:find("app do Mindwtr", 1, true), "repetida: explica")

T.suite("4.8.4: notícias guardadas por um período")
local RSS = require("repouso_rss")
local now = 1797562800
local old = { fetched_at = now - 3600, items = {
    { key = "a", title = "Ontem", feed = "F", group = "G", time = now - 86400 },
    { key = "b", title = "Semana passada", feed = "F", group = "G", time = now - 8 * 86400 },
    { key = "c", title = "Ainda no feed", feed = "F", group = "G", time = now - 3600 },
    { title = "Sem data", feed = "F", group = "G" },
} }
local fresh = { { key = "c", title = "Ainda no feed", feed = "F", group = "G", time = now - 3600 },
                { key = "d", title = "Nova", feed = "F", group = "G", time = now } }
local merged = RSS.keepOld(fresh, old, now, 3)
local titles = {}
for _, it in ipairs(merged) do titles[it.title] = (titles[it.title] or 0) + 1 end
T.ok(titles["Ontem"] == 1 and titles["Nova"] == 1, "guarda as que saíram do feed dentro do prazo")
T.ok(titles["Semana passada"] == nil, "a de 8 dias sai (prazo de 3)")
T.eq(titles["Ainda no feed"], 1, "sem repetir")
T.eq(titles["Sem data"], 1, "sem data: conta a data do download")
T.eq(#RSS.keepOld({}, old, now, 14), 4, "14 dias: guarda todas")
T.eq(#RSS.keepOld({}, old, now, 0), 0, "prazo zero: nada")

T.suite("4.8.4: rodapé ajustável vale em todas as telas")
local V = require("repouso_view")
local _, mb0, g0 = V.footerMetrics({})
local _, mb2, g2 = V.footerMetrics({ footer_lift = 2, footer_gap = 2 })
T.ok(mb2 - mb0 == math.floor(800 * 0.04), "subir 2 passos: 4% da altura")
T.ok(g2 > g0, "espaço grande maior que o médio")
local _, mb9 = V.footerMetrics({ footer_lift = 99 })
T.eq(mb9 - mb0, math.floor(800 * 0.10), "limite de 5 passos")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
for _, page in ipairs({ "today", "week", "tasks" }) do
    plug:setSetting("footer_lift", 3)
    local okb = pcall(function() plug:buildView("standby", { page = page }) end)
    T.ok(okb, "painel " .. page .. " monta com o rodapé erguido")
end
plug:setSetting("footer_lift", 0)

T.suite("4.8.4: tarefas na sobra ao lado do clima")
local ctx = { side_tasks = { { title = "Tarefa A", order = 1 }, { title = "Tarefa B", order = 2 }, { title = "Tarefa C", order = 3 } } }
T.ok(V.sideTasks(ctx, 300, 10) == nil, "sem espaço: nada")
local side = V.sideTasks(ctx, 300, 400)
T.ok(side ~= nil and side:getSize().h <= 400, "com espaço: cabe na sobra")
local small = V.sideTasks(ctx, 300, 90)
T.ok(small == nil or small:getSize().h <= 90, "pouco espaço: só o que cabe")
T.ok(V.sideTasks({}, 300, 400) == nil, "sem tarefas: nada")

T.suite("4.8.6: aba Notícias no painel")
local Vn = require("repouso_view")
T.ok(Vn.PAGES[#Vn.PAGES] == "news" and Vn.PAGE_TITLES.news == "Notícias", "última aba (6.6.1: Notas antes dela)")
local ctxn = plug:buildContext("standby")
ctxn.pages, ctxn.page = Vn.PAGES, "news"
ctxn.news_items = {}
for i = 1, 25 do ctxn.news_items[i] = { title = "Manchete " .. i .. " com um texto que pode ocupar duas linhas na tela do Kindle", meta = "Feed · há 2 h", link = "https://x/" .. i } end
local vn = Vn.build(ctxn)
local n_items, n_all, n_dig, n_ref = 0, 0, 0, 0
for _, h in ipairs(vn.repouso_hits or {}) do
    if h.action and h.action.news_item then n_items = n_items + 1 end
    if h.action and h.action.news then n_all = n_all + 1 end
    if h.action and h.action.news_digest then n_dig = n_dig + 1 end
    if h.action and h.action.news_refresh then n_ref = n_ref + 1 end
end
T.ok(n_dig == 1 and n_ref == 1, "7.5: Jornal do dia e Atualizar com um toque")
T.ok(n_items >= 3 and n_items < 25, "manchetes tocáveis, só as que cabem (" .. n_items .. ")")
T.eq(n_all, 1, "'Todas as notícias' abre a janela")
ctxn.news_items, ctxn.news_hint, ctxn.news_action = {}, "Escolha os grupos", { "Escolher os grupos ›", "news_groups" }
local ve = Vn.build(ctxn)
local any_open = false
for _, h in ipairs(ve.repouso_hits or {}) do if h.action and h.action.setup == "news_groups" then any_open = true end end
T.ok(any_open, "vazio: explica e oferece escolher os grupos (7.24)")
