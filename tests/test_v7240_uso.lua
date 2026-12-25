-- 7.24: uso: a tarefa digitada não se perde (servidor de mentira: recusado,
-- resposta perdida, 500), os erros em uma frase com o que fazer, e os botões
-- que levavam a nada (Atualizar agora, Mindwtr sem servidor, só feriados).
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Mindwtr, Queue = require("repouso_mindwtr"), require("repouso_mwqueue")
local Panels, Popup = require("repouso_panels"), require("repouso_popup")
local Http, NetError, I18n = require("repouso_http"), require("repouso_neterror"), require("repouso_i18n")
local real = { request = Http.request, nm = package.loaded["ui/network/manager"], toast = Popup.brief,
    max = Queue.MAX, bg = plug:getSetting("bg_downloads") }
I18n.setLanguage("pt")
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://ana:segredo@dav.exemplo/mw/", "ana", "segredo" end
plug:setSetting("bg_downloads", false)
plug:setSetting("mindwtr_queue", nil)

-- o servidor: guarda o arquivo; `mode` diz como ele falha
local srv = { doc = '{"tasks":[],"projects":[]}', rev = 1, puts = 0 }
Http.request = function(_, opts)
    if srv.mode == "refused" then return nil, "connection refused" end
    if srv.mode == "dns" then return nil, "host or service not provided, or not known" end
    if srv.mode == "500" then return nil, "HTTP 500", 500, {} end
    if opts.method ~= "PUT" then return srv.doc, nil, 200, { etag = '"' .. srv.rev .. '"' } end
    if opts.headers["If-Match"] ~= '"' .. srv.rev .. '"' then return nil, "HTTP 412", 412, {} end
    srv.doc, srv.rev, srv.puts = opts.body, srv.rev + 1, srv.puts + 1
    if srv.mode == "lost" then return nil, "timeout" end -- gravou, mas a resposta não chegou
    return "", nil, 204, {}
end
local online, runs = true, true
package.loaded["ui/network/manager"] = { isConnected = function() return online end,
    runWhenOnline = function(_, f) if runs then f() end end }
local toasts = {}
Popup.brief = function(t) toasts[#toasts + 1] = t end

local function count(title)
    local n = 0
    for _ in srv.doc:gmatch('"title"%s*:%s*"' .. title .. '"') do n = n + 1 end
    return n
end
local function add(title)
    S.shown, toasts = {}, {}
    local dlg = Panels.newTaskDialog(plug)
    dlg.getInputText = function() return title end
    dlg.buttons[1][2].callback()
end
local function said()
    local out = {}
    for _, w in ipairs(S.shown) do if type(w.text) == "string" then out[#out + 1] = w.text end end
    return table.concat(out, "\n")
end

T.suite("7.24: + Tarefa: deu certo")
add("Regar")
T.eq(count("Regar"), 1, "está no servidor")
T.eq(#Queue.list(plug), 0, "e saiu da fila")
T.eq(toasts[1], "Tarefa adicionada à Caixa de entrada.", "avisa")

for _, m in ipairs({ "refused", "500", "lost", "dns" }) do
    T.suite("7.24: + Tarefa: o servidor falhou (" .. m .. ")")
    local name = "Tarefa " .. m
    srv.mode, srv.puts = m, 0
    add(name)
    local q = Queue.list(plug)
    T.ok(#q == 1 and q[1].op == "add" and q[1].title == name, "o que foi digitado fica guardado")
    T.eq(Panels.pendingInbox(plug)[1].title, name, "e aparece na Caixa de entrada")
    local t = said()
    T.ok(t:find("Guardada no Kindle", 1, true), "diz que está guardada")
    for _, bad in ipairs({ "timeout", "refused", "HTTP", "not known", "segredo", "dav.exemplo", "Tente de novo" }) do
        T.ok(not t:find(bad, 1, true), "sem o texto técnico, a senha ou um pedido para repetir: " .. bad)
    end
    T.eq(count(name), m == "lost" and 1 or 0, "no servidor agora")
    -- ainda fora: continua guardada, uma vez só
    if m ~= "lost" then Queue.flush(plug); T.eq(#Queue.list(plug), 1, "nova tentativa sem sorte: continua guardada") end
    srv.mode, srv.puts = nil, 0
    local _, dropped, err = Queue.flush(plug)
    T.eq(count(name), 1, "de volta: uma vez só no servidor")
    T.eq(srv.puts, m == "lost" and 0 or 1, "uma gravação (nenhuma, se já tinha chegado)")
    T.ok(#Queue.list(plug) == 0 and dropped == 0 and err == nil, "a fila esvazia, sem aviso de descarte")
    local here = 0
    for _, it in ipairs(Mindwtr.load(plug:icsDir()) or {}) do if it.title == name then here = here + 1 end end
    T.eq(here, 1, "e continua na lista do Kindle")
    Queue.flush(plug)
    T.eq(count(name), 1, "outro envio não repete")
end

T.suite("7.24: + Tarefa: o Wi-Fi não respondeu, a fila cheia, dois envios")
runs = false
add("Sem resposta")
T.ok(#Queue.list(plug) == 1 and count("Sem resposta") == 0, "o envio nem começou: guardada")
runs = true
local real_add = Mindwtr.add
Mindwtr.add = function(...) -- a fila foi no meio do envio direto
    Queue.flush(plug)
    return real_add(...)
end
plug:setSetting("mindwtr_queue", nil)
add("Dois envios")
Mindwtr.add = real_add
T.eq(count("Dois envios"), 1, "dois envios juntos: uma vez só")
T.ok(#Queue.list(plug) == 0 and toasts[1] == "Tarefa adicionada à Caixa de entrada.", "e deu certo")
Queue.MAX, srv.mode = 0, "500"
add("Fila cheia")
local again = S.shown[#S.shown]
T.eq(again and again.input, "Fila cheia", "sem lugar na fila: a janela volta com o texto")
online = false
add("Fila cheia 2")
T.eq(S.shown[#S.shown].input, "Fila cheia 2", "sem Wi-Fi também")
online, srv.mode = true, nil
add("Fila cheia 3")
T.eq(count("Fila cheia 3"), 1, "com o servidor bom, vai direto")
Queue.MAX = real.max
plug:setSetting("mindwtr_queue", nil)

T.suite("7.24: erros em uma frase")
local RAW = { "host or service not provided, or not known", "não deu para baixar as tarefas: timeout", "sink timeout",
    "o servidor não aceitou a gravação: HTTP 503", "error:0A000086:SSL routines::certificate verify failed", "wantread", "closed",
    "usuário ou senha do WebDAV recusados", "o servidor não aceitou a gravação: Broken pipe", "HTTP 404", "HTTP 429",
    "lib/x.lua:12: attempt to index a nil value", "temporary failure in name resolution", "connection refused",
    "Network is unreachable" }
for _, lang in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(lang)
    for _, e in ipairs(RAW) do
        local t = NetError.text(e, { own = true })
        T.ok(#t <= 95 and t:find("%. %u") ~= nil, lang .. ": o que houve e o que fazer: " .. t)
        T.ok(not t:find("HTTP", 1, true) and not t:find("timeout", 1, true) and not t:find("lua", 1, true), "sem o técnico")
        if lang ~= "pt" then
            T.ok(not t:find("ão ", 1, true) and not t:find("servidor não", 1, true), lang .. ": traduzido")
        end
    end
end
I18n.setLanguage("en")
T.eq(NetError.text("HTTP 500", { queued = true }), "The server is down.", "já guardado: sem pedir para repetir")
I18n.setLanguage("pt")
T.eq(NetError.text("a tarefa já estava feita", { own = true }), "a tarefa já estava feita", "um motivo nosso fica")
T.eq(NetError.text(nil), "Não deu certo agora. Tente de novo mais tarde.", "sem motivo")
local ex = Dashboard.explainError("Trabalho: host or service not provided, or not known", "calendar")
T.eq(ex, "Trabalho: sem internet: confira o Wi-Fi", "na atualização: o calendário e a solução")
T.eq(Dashboard.explainError(ex, "calendar"), ex, "não repete")
T.eq(NetError.text(ex), "Sem internet. Confira o Wi-Fi.", "e a janela Tarefas entende essa frase")
T.eq(Dashboard.explainError("error:1:certificate failed"):find("error"), nil, "nem o prefixo do SSL")

T.suite("7.24: nada leva a lugar nenhum")
local function more()
    S.shown = {}
    plug:showPanelMore({})
    local dlg = S.shown[#S.shown]
    return dlg.buttons[1][1]
end
local has, wiz, act = plug.hasSources, plug.startWizard, plug.runAction
local went
plug.startWizard = function() went = "guiada" end
plug.runAction = function() went = "atualizar" end
plug.hasSources = function() return false end
local b = more(); b.callback()
T.ok(b.text == "Configuração guiada…" and went == "guiada", "Mais, sem nada configurado: a configuração guiada")
plug.hasSources = function() return true end
b = more(); b.callback()
T.ok(b.text == "Atualizar agora" and went == "atualizar", "configurado: Atualizar agora")
plug.hasSources, plug.startWizard, plug.runAction = has, wiz, act

local steps, nextw = 0, plug.wizardNext
plug.wizardNext = function() steps = steps + 1 end
local servers = Mindwtr.cloudServers
Mindwtr.cloudServers = function() return {} end
S.shown = {}
plug:chooseMindwtrServer()
local info = S.shown[#S.shown]
T.ok(info.text:find(Dashboard.menuPath("mindwtr", true), 1, true) and not info.text:find("embaixo", 1, true),
    "Mindwtr sem servidor: diz onde preencher")
info.dismiss_callback()
T.eq(steps, 1, "ao fechar o aviso, volta à configuração guiada")
Mindwtr.cloudServers = servers
S.shown = {}
plug:cityDialog()
S.shown[#S.shown].buttons[1][1].callback()
T.eq(steps, 2, "Cancelar na cidade também")
srv.mode, S.shown = "dns", {}
plug:cityDialog()
local city = S.shown[#S.shown]
city.getInputText = function() return "Cidade" end
city.buttons[1][2].callback()
info = S.shown[#S.shown]
T.eq(info.text, "A busca não deu certo. Sem internet. Confira o Wi-Fi.", "a busca da cidade sem internet")
info.dismiss_callback()
T.eq(S.shown[#S.shown].input, "Cidade", "7.31: a janela volta com o que foi digitado")
S.shown[#S.shown].buttons[1][1].callback()
T.eq(steps, 3, "e Cancelar volta")
srv.mode, plug.wizardNext = nil, nextw

T.suite("7.24: só feriados na agenda")
local V = require("repouso_view")
local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do texts(c, acc) end
    return acc
end
local now = os.time()
local hol = { start = now + 86400, stop = now + 2 * 86400, all_day = true, title = "Feriado", is_holiday = true }
local function agenda(ctx, h)
    ctx.now, ctx.days_ahead = now, 7
    local g = V._buildAgenda(ctx, 540, h or 600)
    T.ok(g:getSize().h <= (h or 600), "cabe")
    return table.concat(texts(g), "|"):find("Adicionar calendário", 1, true) ~= nil
end
T.ok(agenda({ events = { hol }, calendar_empty_hint = "x", mode = "standby" }), "o botão do calendário continua")
T.ok(not agenda({ events = { hol }, calendar_empty_hint = "x", mode = "screensaver" }), "não na tela de descanso")
T.ok(not agenda({ events = { hol }, mode = "standby" }), "nem com um calendário ligado")
local task = { start = now + 3600, stop = now + 7200, title = "Prazo" }
T.ok(not agenda({ events = { hol, task }, calendar_empty_hint = "x",
    mode = "standby" }), "nem com outra coisa na lista")
T.ok(not agenda({ events = { hol }, calendar_empty_hint = "x", mode = "standby" }, 110), "sem lugar: não aparece")

T.suite("7.24: os modelos na mesma ordem e com o mesmo nome")
local menu = {}
for _, it in ipairs(plug:modeItems("panel")) do
    if it.radio then menu[#menu + 1] = it.text end
end
local rows
local show = Panels.showSettingsRows
Panels.showSettingsRows = function(_, _, r) rows = r end
Panels.showModePicker(plug, {}, "panel")
Panels.showSettingsRows = show
local list = {}
for _, r in ipairs(rows) do list[#list + 1] = r.label end
T.eq(table.concat(list, "|"), table.concat(menu, "|"), "a janela e o menu")
T.eq(#list, #plug:modeList("panel"), "todos os modelos a oferecer")
T.eq(list[#list], "Livro", "um modelo só: o nome da família")

Http.request, Popup.brief, package.loaded["ui/network/manager"] = real.request, real.toast, real.nm
plug:setSetting("bg_downloads", real.bg)
plug:setSetting("mindwtr_queue", nil)
I18n.setLanguage("pt")
