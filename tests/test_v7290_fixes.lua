-- 7.29: consecutive edits in Mindwtr, modules of two versions until restart, and what "See now" shows.
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local UIManager = require("ui/uimanager")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current, plug._closed = plug, nil
plug:setSetting("language", "pt")

---------------------------------------------------------------------------
T.suite("7.29: a edição deste Kindle não é mudança do celular")
local Q, VN, Mindwtr = require("repouso_mwqueue"), require("repouso_vaultnotes"), require("repouso_mindwtr")
local Panels = require("repouso_panels")
plug.mindwtrSource = function() return "http://servidor.exemplo/data.json", "u", "p" end
local body, lose = nil, false
-- lose: the server writes, but no response comes back
local http = { request = function(_, o)
    if o.method == "PUT" then
        body = o.body
        if lose then lose = "caiu"; return nil, "timeout" end
        return ""
    end
    if lose == "caiu" then return nil, "timeout" end
    return body, nil, 200, { etag = '"1"' }
end }
local function server(fields)
    body = '{"tasks":[{"id":"t1",' .. fields .. ',"status":"next","rev":1}]}'
    plug:setSetting("mindwtr_queue", nil)
end
local function task() return require("json_mini").decode(body).tasks[1] end
local note = VN.localDir(plug) .. "/Edições do Mindwtr.md"
local function noteText() return S.read(note) or "" end
--- The fields as the Edit window joins them (the starting one and what is already waiting).
local function fieldsOf(new, base)
    local f = {}
    for k, v in pairs(new) do f[k] = v end
    for k, v in pairs(Q.edits(plug, "t1") or {}) do if f[k] == nil then f[k] = v end end
    for k, v in pairs(base) do if f[k] ~= nil and f["base_" .. k] == nil then f["base_" .. k] = v end end
    return f
end
local function edit(new, base) return Q.pushEdit(plug, "t1", "Horta", fieldsOf(new, base)) end
local function lost() lose = true; Q.flush(plug, http); lose = false end

server('"title":"Horta"')
edit({ title = "Horta nova" }, { title = "Horta" }); lost()
T.ok(task().title == "Horta nova" and #Q.list(plug) == 1, "gravou lá, a resposta se perdeu")
edit({ title = "Horta grande" }, { title = "Horta" })
local _, dropped, err, name = Q.flush(plug, http)
T.ok(task().title == "Horta grande" and dropped == 0 and not err and not name, "resposta perdida: vale a última edição")
T.eq(noteText(), "", "sem nota")

server('"title":"Horta"')
edit({ title = "Horta nova" }, { title = "Horta" })
local list = Q.ready(plug)
local _, _, _, gone = Q.send(plug, list, http)
edit({ title = "Horta grande" }, { title = "Horta" }) -- while the first one was going
Q.drop(plug, Q.pick(list, gone))
Q.flush(plug, http)
T.ok(task().title == "Horta grande" and #Q.list(plug) == 0, "editou durante o envio: vale a última")

server('"title":"Horta","dueDate":"2027-01-05"')
for _, t in ipairs({ "Um", "Dois" }) do edit({ title = t }, { title = "Horta" }); lost() end
edit({ title = "Três" }, { title = "Horta" })
Q.flush(plug, http)
T.eq(task().title, "Três", "três seguidas")
server('"title":"Um"')
Q.pushEdit(plug, "t1", "Horta", { title = "Um", base_title = "Horta" })
edit({ title = "Dois" }, { title = "Horta" }); edit({ title = "Três" }, { title = "Horta" })
Q.flush(plug, http)
T.eq(task().title, "Três", "três seguidas, só a primeira chegou lá")

server('"title":"Horta"')
edit({ title = "Horta nova" }, { title = "Horta" }); lost()
edit({ title = "Horta" }, { title = "Horta" })
Q.flush(plug, http)
T.eq(task().title, "Horta", "voltou ao nome de antes: vale também")

server('"title":"Horta","description":"velha"')
edit({ description = "nova" }, { description = "velha" }); lost()
edit({ description = "" }, { description = "velha" })
Q.flush(plug, http)
T.ok(task().description == nil and noteText() == "", "descrição apagada depois de uma edição perdida")
server('"title":"Horta","description":"velha"')
edit({ description = "nova" }, { description = "velha" }); lost()
edit({ description = "outra" }, { description = "velha" })
Q.flush(plug, http)
T.eq(task().description, "outra", "descrição trocada: a de antes não volta embaixo")

server('"title":"Horta"')
edit({ title = "Horta nova" }, { title = "Horta" }); lost()
local ok, e2, left = Mindwtr.edit(plug:icsDir(), "http://servidor.exemplo/data.json", "u", "p", "t1",
    fieldsOf({ title = "Horta grande" }, { title = "Horta" }), http)
T.ok(ok and not e2 and not left and task().title == "Horta grande", "a segunda com Wi-Fi, direto: vale")

server('"title":"Horta"')
edit({ title = "Horta nova" }, { title = "Horta" }); lost()
body = body:gsub("Horta nova", "Pomar")
edit({ title = "Horta grande" }, { title = "Horta" })
_, _, _, name = Q.flush(plug, http)
T.ok(task().title == "Pomar" and name and noteText():find("Nome: Horta grande", 1, true), "mudou no celular: fica o de lá, e o daqui na nota")
server('"title":"Horta","description":"do celular"')
edit({ description = "" }, { description = "velha" })
Q.flush(plug, http)
T.eq(task().description, "do celular", "descrição mudada no celular: não é apagada")
T.eq(Panels.taskEditDiff({ title = "a" }, { title = "a", ours_title = { "b" } }), nil, "a lista guardada não conta como mudança")

---------------------------------------------------------------------------
T.suite("7.29: atualizado e ainda não reiniciado")
local Popup = require("repouso_popup")
local confirm0, hold0 = Popup.confirm, Q.HOLD
for _, m in ipairs({ "repouso_handnote_ui", "repouso_recipe_ui", "repouso_undo" }) do
    Popup.confirm, Q.HOLD = nil, 10
    package.loaded[m], package.loaded["repouso_compat"] = nil, nil
    local okm, mod = pcall(require, m)
    T.ok(okm and Popup.confirm and Q.HOLD == 22, m .. ": completa o que falta")
    if m == "repouso_undo" then T.ok(mod.SECS < Q.HOLD, "a tarefa espera a faixa Desfazer sair") end
end
local shown
local show0 = UIManager.show
UIManager.show = function(_, w) shown = w end
Popup.confirm({ text = "Apagar esta página?", ok_text = "Apagar" })
UIManager.show = show0
T.ok(shown and shown.text == "Apagar esta página?", "a pergunta abre")
Popup.confirm, Q.HOLD = confirm0, hold0
package.loaded["repouso_compat"] = nil; require("repouso_compat")
T.ok(Popup.confirm == confirm0 and Q.HOLD == hold0, "com tudo na mesma versão, nada muda")

---------------------------------------------------------------------------
T.suite("7.29: Ver agora")
local function has(t)
    local m = plug:_menuSeeNow()
    for _, i in ipairs(m.sub_item_table or m.sub_item_table_func()) do
        if (i.text or i.text_func()) == t then return true end
    end
    return false
end
plug:applyMode("full", nil, "panel")
for k, v in pairs({ tap_actions = true, show_stats = true, weather_city = "Vila Nova", weather_lat = -10,
    weather_lon = -40, panel_focus = "normal" }) do plug:setSetting(k, v) end
T.ok(not has("Clima") and not has("Leitura da semana"), "o painel abre os dois: não se repetem")
plug:setSetting("travel_mode", true)
T.ok(has("Clima"), "Modo viagem: o painel não tem o clima, Ver agora tem")
plug:setSetting("travel_mode", false)
plug:setSetting("panel_focus", "tasks")
T.ok(not has("Leitura da semana"), "destaque sem fonte de tarefas: o painel mostra a leitura")
plug:setSetting("mindwtr_url", "https://dav.exemplo/mw/"); plug:setSetting("tasks_source", "mindwtr")
require("repouso_extras").Stats.get = function() return { today_secs = 300, streak = 1, week_secs = { 0, 600, 0, 1200, 0, 900, 300 } } end
T.ok(not plug:buildContext("standby").reading_cards and has("Leitura da semana"), "tarefas em destaque: a leitura está em Ver agora")
plug:setSetting("panel_focus", "normal")
T.ok(plug:buildContext("standby").reading_cards and not has("Leitura da semana"), "sem o destaque, volta ao painel")
S.screen_w, S.screen_h = 800, 600
T.ok(has("Leitura da semana") and not has("Clima"), "deitado, a leitura pode não caber: está em Ver agora")
S.screen_w, S.screen_h = nil, nil
