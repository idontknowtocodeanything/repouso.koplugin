-- 7.9.2: o toque de dois dedos que prendia a tela, a fila do Mindwtr que
-- parava, e as correções do caderno. Com KOREADER_SRC (no GitHub e aqui), o
-- toque passa pelo detector de gestos de verdade do KOReader.
local T = require("testlib")
require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v792"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local HN = require("repouso_handnote")
local UI = require("repouso_handnote_ui")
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

T.suite("7.9.2: a página do caderno")
local function write(scr, x, y0)
    scr:startStroke({ x = scr.canvas.x + x, y = scr.canvas.y + y0 })
    for i = 1, 10 do scr:moveTo({ x = scr.canvas.x + x + i * 8, y = scr.canvas.y + y0 + (i % 2) * 20 }) end
    scr:endStroke()
end
local scr = UI.NoteScreen:new{ plugin = plug, isLoose = function() return false end }
write(scr, 50, 100); write(scr, 50, 200)
local o_save = HN.save
HN.save = function() return false end
scr:press({ new = true }); T.eq(#scr.page.strokes, 2, "disco cheio, página nova: a tinta fica")
scr:press({ prev = true }); T.eq(#scr.page.strokes, 2, "e ao voltar também")
scr:press({ fold = true }); T.eq(#scr.page.strokes, 2, "e ao recolher a barra")
HN.save = o_save
scr:press({ unfold = true })
scr:press({ new = true })
T.ok(HN.empty(scr.page) and #scr.ids == 1, "com espaço, grava e abre a nova")
local first = scr.ids[1]
scr:onClose(); scr:onCloseWidget()
local VN = require("repouso_vaultnotes")
T.eq(VN.view and VN.view.rel, "hand:" .. first, "depois de + e Sair, a nota escrita aparece em Notas")

scr = UI.NoteScreen:new{ plugin = plug, isLoose = function() return false end }
write(scr, 60, 300)
scr:onCloseWidget()
T.eq(#HN.load(root .. "/maos", first).strokes, 3, "fechado por fora: a tinta vai para o disco")

T.suite("7.9.2: recolher a barra não estica a letra")
local p = HN.new(500, 600)
HN.begin(p, 100, 100, 3); HN.extend(p, 300, 300); HN.finish(p)
local q = HN.refit(p, 480, 640)
T.ok(q == p and p.strokes[1][3] == 300 and #p.ops == 1, "cabe: os mesmos pontos, com o desfazer")
q = HN.refit(p, 200, 640)
local s = q.strokes[1]
T.eq(s[3] - s[1], s[4] - s[2], "não cabe: encolhe por igual")

T.suite("7.9.2: endireitar e borracha")
local curve = { 0, 0, 8, 25, 0, 50 }
T.ok(not HN.straighten(curve), "uma letra pequena não vira reta")
T.ok(HN.straighten({ 0, 0, 60, 1, 120, 0 }), "uma linha comprida, sim")
p = HN.new(500, 600)
HN.addShape(p, { 50, 100, 450, 100 }, 3)
HN.eraseArea(p, 250, 100, 15, {})
T.eq(#p.strokes, 2, "Só a área: a linha fica em dois pedaços")
T.ok(p.strokes[1][3] < 250 and p.strokes[2][1] > 250, "com o buraco no meio")
HN.undo(p); T.eq(#p.strokes, 1, "e volta com o desfazer")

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


-- o detector de gestos do KOReader de verdade
local KO = os.getenv("KOREADER_SRC")
local gf = KO and loadfile(KO .. "/frontend/device/gesturedetector.lua")
if not gf then return end
T.suite("7.9.2: dois dedos no detector do KOReader")
local G = {}
G.__index = G
function G:new(o) return setmetatable(o or {}, G) end
function G:copy() return G:new{ x = self.x, y = self.y, w = self.w, h = self.h } end
function G:distance(b) return math.sqrt((self.x - b.x) ^ 2 + (self.y - b.y) ^ 2) end
function G:midpoint(b) return G:new{ x = (self.x + b.x) / 2, y = (self.y + b.y) / 2, w = 0, h = 0 } end
local zero = function() return 0 end
local fake = { ["ui/geometry"] = G, ["ffi/posix_h"] = true,
    ["ffi"] = { C = { CLOCK_REALTIME = 0, CLOCK_MONOTONIC = 1, CLOCK_BOOTTIME = 7 } },
    ["ui/time"] = { s = function(v) return v * 1e6 end, ms = function(v) return v * 1e3 end, huge = math.huge,
        realtime_coarse = zero, monotonic_coarse = zero, boottime = zero, format_time = tostring, to_ms = function(v) return v / 1e3 end },
    ["logger"] = setmetatable({}, { __index = function() return function() end end }), ["util"] = {},
    ["optmath"] = { round = function(v) return math.floor(v + 0.5) end } }
local settings = { readSetting = function() end, isTrue = function() return false end, nilOrTrue = function() return true end }
setfenv(gf, setmetatable({ G_reader_settings = settings,
    require = function(n) if fake[n] ~= nil then return fake[n] end; return require(n) end }, { __index = _G }))
local GD = gf()
local Device = require("device")
local o_input = Device.input
local screen = setmetatable({ scaleByDPI = function(_, v) return v end, getTouchRotation = zero, getRotationMode = zero,
    DEVICE_ROTATED_UPRIGHT = 0, DEVICE_ROTATED_CLOCKWISE = 1, DEVICE_ROTATED_UPSIDE_DOWN = 2, DEVICE_ROTATED_COUNTER_CLOCKWISE = 3 },
    { __index = Device.screen })
local input = { disable_double_tap = true, main_finger_slot = 0, setTimeout = function() end, clearTimeout = function() end }
local gd = GD:new{ screen = screen, input = input }
gd.clock_id = 1
input.gesture_detector = gd
Device.input = input
local handlers = { touch = "onTouchNote", pan = "onPanNote", tap = "onTapNote", two_finger_tap = "onTwoTapNote",
    swipe = "onSwipeNote", pan_release = "onPanReleaseNote", hold = "onHoldNote" }
for _, raw in ipairs({ true, false }) do
    local tag = raw and "toque direto: " or "só gestos: "
    os.execute("rm -rf '" .. root .. "/maos'")
    plug:setSetting("handnote_raw", raw)
    scr = UI.NoteScreen:new{ plugin = plug, isLoose = function() return false end }
    T.eq(scr.raw ~= nil, raw, tag .. "ligado como pedido")
    local cv, ev, seen = scr.canvas, {}, {}
    local function frame(t, list) -- como o Input do KOReader: um quadro vivo por slot, só os que mudaram
        local mt = {}
        for _, e in ipairs(list) do
            local sl = ev[e[1]] or { slot = e[1] }
            ev[e[1]] = sl
            sl.id = e[2]
            if e[3] then sl.x, sl.y = cv.x + e[3], cv.y + e[4] end
            sl.timev = t * 1000
            mt[#mt + 1] = sl
        end
        for _, g in ipairs(gd:feedEvent(mt)) do
            seen[#seen + 1] = g.ges
            if handlers[g.ges] then scr[handlers[g.ges]](scr, nil, g) end
        end
    end
    local function stuck() local n = 0; for _ in pairs(gd.active_contacts) do n = n + 1 end; return n end
    local function stroke(t, y0)
        frame(t, { { 0, 1, 50, y0 } })
        for i = 1, 20 do frame(t + i * 10, { { 0, 1, 50 + i * 8, y0 + i * 4 } }) end
        frame(t + 300, { { 0, -1 } })
    end
    stroke(1000, 100); stroke(2000, 300)
    T.eq(#scr.page.strokes, 2, tag .. "dois traços")
    frame(3000, { { 0, 2, 100, 200 } }); frame(3030, { { 1, 3, 250, 200 } })
    frame(3100, { { 1, -1 } }); frame(3110, { { 0, -1 } })
    T.eq(#scr.page.strokes, 1, tag .. "dois dedos desfazem o último, sem deixar ponto")
    T.eq(stuck(), 0, tag .. "nenhum dedo fica preso")
    stroke(4000, 300)
    T.eq(#scr.page.strokes, 2, tag .. "e a escrita continua")
    if raw then
        frame(5000, { { 0, 4, 50, 100 } })
        for i = 1, 10 do frame(5000 + i * 10, { { 0, 4, 50 + i * 8, 100 + i * 4 } }) end
        seen = {}
        frame(5110, { { 1, 5, 400, 400 } })
        frame(5120, { { 0, 4, 200, 150 } })
        frame(5130, { { 1, -1 } }); frame(5140, { { 0, -1 } })
        T.eq(#scr.page.strokes, 3, "a palma no meio do traço não corta nem risca")
        T.eq(#seen, 0, "nem aperta botão")
        T.eq(stuck(), 0, "e nada fica preso")
    end
    scr:onClose(); scr:onCloseWidget()
end
Device.input = o_input
