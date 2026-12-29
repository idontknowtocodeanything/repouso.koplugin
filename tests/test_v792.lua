-- 7.9.2: the Mindwtr queue that
-- stopped, and the notes fixes.
local T = require("testlib")
require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v792"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local HN = require("repouso_handnote")
local UIManager = require("ui/uimanager")

T.suite("7.9.2: fila do Mindwtr com duas mudanças na mesma tarefa")
local Q = require("repouso_mwqueue")
local M = require("repouso_mindwtr")
local Http = require("repouso_http")
local o_src = plug.mindwtrSource
plug.mindwtrSource = function() return "https://srv.invalid/dav/data.json", "u", "p" end
local body
local function reset()
    plug:setSetting("mindwtr_queue", nil)
    body = '{"tasks":[{"id":"t1","title":"Um","status":"next","dueDate":"2026-12-24","description":"antes","rev":3},'
        .. '{"id":"t2","title":"Dois","status":"next","rev":1}],"projects":[]}'
end
local http = setmetatable({ request = function(_, o)
    if o.method == "PUT" then body = o.body; return "", nil, 204, {} end
    return body, nil, 200, { etag = '"x"' }
end }, { __index = Http })
local function task(id) for _, t in ipairs(Http.decodeJSON(body).tasks) do if t.id == id then return t end end end
local now = os.time()
local y = os.date("*t", now)
local tomorrow = os.date("%Y-%m-%d", os.time{ year = y.year, month = y.month, day = y.day + 1, hour = 12 })
reset()
Q.pushEdit(plug, "t1", "Um", { due = "2027-01-20" }, now)
Q.push(plug, "postpone", "t1", "Um", now)
Q.push(plug, "complete", "t2", "Dois", now)
T.eq((Q.flush(plug, http)), 3, "prazo e depois Amanhã: a fila inteira vai")
T.eq(#Q.list(plug), 0, "e fica vazia")
T.eq(task("t1").dueDate, tomorrow, "vale o Amanhã, tocado por último")
T.eq(task("t2").status, "done", "a outra tarefa também foi")
reset()
Q.push(plug, "postpone", "t1", "Um", now)
Q.pushEdit(plug, "t1", "Um", { due = "2027-01-20" }, now)
Q.flush(plug, http)
T.eq(task("t1").dueDate, "2027-01-20", "Amanhã e depois prazo: vale o prazo")
reset()
Q.pushEdit(plug, "t1", "Um", { due = "2027-01-20" }, now)
Q.push(plug, "postpone", "t1", "Um", now)
Q.pushEdit(plug, "t1", "Um", { title = "Novo" }, now)
T.eq(Q.edits(plug, "t1").title, "Novo", "as duas edições contam")
Q.flush(plug, http)
T.eq(task("t1").dueDate .. " " .. task("t1").title, tomorrow .. " Novo", "mudar o nome depois não traz o prazo velho")
Q.pushEdit(plug, "t1", "Um", { title = "Velho" }, now)
Q.dropEdit(plug, "t1")
T.eq(#Q.list(plug), 0, "a edição gravada na hora tira a que esperava")
T.ok(Q.isFinal("não encontrada") and not Q.isFinal("tempo esgotado"), "erro de rede não é definitivo")

T.suite("7.9.2: a descrição mudou noutro aparelho")
reset()
local URL = "https://srv.invalid/dav/data.json"
M.edit(root, URL, "u", "p", "t1", { description = "daqui", base_description = "antes" }, http)
T.eq(task("t1").description, "daqui", "ninguém mexeu: a daqui entra")
M.edit(root, URL, "u", "p", "t1", { description = "outra daqui", base_description = "antes" }, http)
local d = task("t1").description
T.ok(d:find("^outra daqui") and d:find("\ndaqui$"), "mexeram: ficam as duas")

T.suite("7.9.2: janela de editar")
local Panels = require("repouso_panels")
local st = Panels.taskEditStart(plug, { title = "A", due_raw = "2026-12-12T01:30:00Z" }, { id = "x" })
T.eq(st.due, os.date("%Y-%m-%d", M.parseDate("2026-12-12T01:30:00Z")), "prazo em UTC: o dia daqui, como na lista")
plug.mindwtrSource = o_src

T.suite("7.9.2: recolher a barra não estica a letra")
local p = HN.new(500, 600)
HN.begin(p, 100, 100, 3); HN.extend(p, 300, 300); HN.finish(p)
local q = HN.refit(p, 480, 640)
T.ok(q == p and p.strokes[1][3] == 300 and #p.ops == 1, "cabe: os mesmos pontos, com o desfazer")
q = HN.refit(p, 200, 640)
local s = q.strokes[1]
T.eq(s[3] - s[1], s[4] - s[2], "não cabe: encolhe por igual")

T.suite("7.9.2: borracha")
p = HN.new(500, 600)
HN.begin(p, 50, 100, 3); HN.extend(p, 450, 100); HN.finish(p)
HN.eraseArea(p, 250, 100, 15, {})
T.eq(#p.strokes, 2, "Só a área: a linha fica em dois pedaços")
T.ok(p.strokes[1][3] < 250 and p.strokes[2][1] > 250, "com o buraco no meio")

T.suite("7.9.2: caderno do Ink Away em branco e grande")
local HNotes = require("repouso_handnote_notes")
local blank = root .. "/b.inkaway"
local f = io.open(blank, "w"); f:write("return {w=100,h=100,pages={{modified=1,ops={}}}}"); f:close()
local reads, o_load = 0, HNotes.loadInkAway
HNotes.loadInkAway = function(...) reads = reads + 1; return o_load(...) end
HNotes.release()
for _ = 1, 4 do HNotes.preview(plug, "ink:" .. blank, 200, 200) end
T.eq(reads, 1, "em branco: lido uma vez só")
HNotes.loadInkAway = o_load
T.ok(HNotes.MAX_FILE <= 3 * 1024 * 1024, "grande demais para a memória do Kindle: não lê")

T.suite("7.9.2: vigia do Ink Away")
local renders, o_ref, o_stack = 0, plug.refreshPanel, UIManager._window_stack
plug.refreshPanel = function() renders = renders + 1 end
UIManager._window_stack = { { widget = { name = "inkaway_view" } }, { widget = { name = "menu" } } }
plug:watchInkAwayClose()
local check = plug._ia_watch
check(); T.ok(renders == 0 and plug._ia_watch, "um menu por cima do Ink Away não conta como fechado")
UIManager._window_stack = {}
Dashboard._suspended = true
check(); T.eq(renders, 0, "bloqueado: não redesenha")
Dashboard._suspended = nil
check(); T.ok(renders == 1 and plug._ia_watch == nil, "fechou: redesenha uma vez e para")
plug.refreshPanel, UIManager._window_stack = o_ref, o_stack
local drawn = 0
plug.standby_screen = { render = function() drawn = drawn + 1 end }
Dashboard._suspended = true; plug:refreshPanel(); Dashboard._suspended = nil
T.eq(drawn, 0, "o painel nunca redesenha com o Kindle bloqueado")
plug.standby_screen = nil


