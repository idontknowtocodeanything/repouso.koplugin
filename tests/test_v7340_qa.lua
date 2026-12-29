-- 7.34: what the QA round found: windows left on yesterday after a night locked, the news
-- card's hour, a calendar cut on the way, due dates of another year and the game on a full card.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local UIManager, Device = require("ui/uimanager"), require("device")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Popup, Panels, Safe = require("repouso_popup"), require("repouso_panels"), require("repouso_safe")
local I18n = require("repouso_i18n")
I18n.setLanguage("pt")
-- luacheck: globals os
local rdate, rtime = os.date, os.time
local shift = 0
os.time = function(t) return t and rtime(t) or rtime() + shift end
os.date = function(f, t) return rdate(f, t or os.time()) end

T.suite("7.34: acordar noutro dia com uma lista aberta")
local close0, stack0 = UIManager.close, UIManager._window_stack
local gone = {}
UIManager.close = function(u, w)
    gone[w] = true
    for i, x in ipairs(u._window_stack) do if x.widget == w then table.remove(u._window_stack, i) break end end
    return close0(u, w)
end
local function open(make)
    local w = make()
    UIManager._window_stack = { { widget = { name = "atras" } }, { widget = w } }
    return w
end
local function night(w) shift = shift + 86400; w:onResume() end
for name, make in pairs({
    agenda = function() return Panels.showAgenda(plug) end, clima = function() return Panels.showWeather(plug) end,
    noticias = function() return Panels.showNews(plug) end, mes = function() return Panels.showMonth(plug, 0) end,
    leitura = function() return Panels.showReadingToday(plug) end, semana = function() return Panels.showReadingWeek(plug) end,
    sequencia = function() return Panels.showStreak(plug) end,
}) do
    local w = open(make)
    S.runScheduled(); w:onResume(); S.runScheduled()
    T.ok(not gone[w], name .. ": no mesmo dia, fica")
    night(w)
    T.ok(not gone[w], name .. ": nada durante a retomada")
    S.runScheduled()
    T.ok(gone[w] and w._close_how == "mudou o dia", name .. ": depois dela, fecha")
end
local text = open(function() local p = Popup:new{ title = "Nota", pages = { require("ui/widget/verticalgroup"):new{} } }; return p end)
night(text); S.runScheduled()
T.ok(not gone[text], "texto e edição nunca fecham")

local bb = setmetatable({}, { __index = function() return function() return 600 end end })
local w = open(function() return Panels.showMonth(plug, 0) end)
local over = { name = "caixa" }
table.insert(UIManager._window_stack, { widget = over })
night(w); S.runScheduled()
T.ok(not gone[w], "com outra janela por cima, espera")
table.remove(UIManager._window_stack)
pcall(w.paintTo, w, bb, 0, 0); S.runScheduled()
T.ok(gone[w], "e fecha quando ela sai")
w = open(function() return Panels.showMonth(plug, 0) end)
table.insert(UIManager._window_stack, { widget = { toast = true } })
night(w); S.runScheduled()
T.ok(gone[w], "um aviso passageiro não a segura")
w = open(function() return Panels.showMonth(plug, 0) end)
Device.screen_saver_mode = true
night(w); S.runScheduled(); T.ok(not gone[w], "com a tela de descanso à frente, nada")
Device.screen_saver_mode, Safe.locking = false, true
pcall(w.paintTo, w, bb, 0, 0); S.runScheduled(); T.ok(not gone[w], "nem durante o bloqueio")
Safe.locking = false
pcall(w.paintTo, w, bb, 0, 0); w:onSuspend(); S.runScheduled()
T.ok(not gone[w], "bloqueou de novo antes: fica para a próxima")
w:onResume(); S.runScheduled(); T.ok(gone[w], "e fecha nela")
UIManager.close, UIManager._window_stack, shift = close0, stack0, 0

T.suite("7.34: o cartão de notícias e a hora")
local D = require("repouso_cards_data")
local sig = D.signature
local now = os.time{ year = 2026, month = 12, day = 29, hour = 10, min = 5 }
shift = now - rtime()
local first = sig(plug, "news")
shift = shift + 600; T.eq(sig(plug, "news"), first, "na mesma hora, o mesmo cartão")
shift = shift + 3600; T.ok(sig(plug, "news") ~= first, "uma hora depois, refaz")
shift = 0

T.suite("7.34: o calendário que chegou pela metade")
local CS, Http = require("repouso_calendarstore"), require("repouso_http")
local dir, url = S.dir .. "/qa_ics", "https://agenda.exemplo/a.ics"
CS.ensureDir(dir)
local body, asked
local get0 = Http.get
Http.get = function(_, _, _, h) asked = h; return body, nil, 200, { ETag = '"' .. #body .. '"' } end
local function ics(t) return "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:" .. t .. "\r\nDTSTART:20261229T100000Z\r\nEND:VEVENT\r\n" end
local path = CS.cacheFileFor(dir, url)
local function stored(p) local f = io.open(p, "rb"); if not f then return end local s = f:read("*a"); f:close(); return s end
for _, tail in ipairs({ "END:VCALENDAR", "END:VCALENDAR\r\n", "end:vcalendar \n\n", "END:VCALENDAR\0\0", "END:VCALENDAR\r\n\239\187\191" }) do
    body = ics("bom") .. tail
    local n = CS.downloadAll(dir, { url })
    T.ok(n == 1 and stored(path) == body, "inteiro: " .. #tail)
end
local good, etag = stored(path), stored(path .. ".meta")
T.ok(etag, "com o ETag guardado")
for _, cut in ipairs({ ics("novo"), ics("novo") .. "END:VCAL", "BEGIN:VCALENDAR\r\n" }) do
    body = cut
    local n, errs = CS.downloadAll(dir, { url })
    T.ok(n == 0 and stored(path) == good, "cortado: fica o bom")
    T.eq(stored(path .. ".meta"), etag, "e o ETag dele")
    T.ok(errs[1]:find(": closed", 1, true), "a mensagem de quando a conexão cai no meio")
end
S.write(path, ics("velho")); body = ics("novo") .. "END:VCALENDAR"
CS.downloadAll(dir, { url })
T.ok(asked == nil and stored(path) == body, "o que uma versão antiga guardou cortado é pedido inteiro")
Http.get = get0

T.suite("7.34: o prazo de outro ano")
local M, TN = require("repouso_mindwtr"), require("repouso_tasknotes")
local function at(y, m, d) return os.time{ year = y, month = m, day = d, hour = 12 } end
T.eq(M.dueLabel({ due = at(2025, 12, 30) }, now), "atrasada · 30/12/2025", "atrasada de outro ano")
T.eq(M.dueLabel({ due = at(2028, 1, 5) }, now), "05/01/2028", "e a que ainda vem")
T.eq(M.dueLabel({ due = at(2026, 12, 28) }, now), "atrasada · 28/12", "do mesmo ano, como antes")
T.eq(M.dueLabel({ due = at(2026, 12, 31) }, now), "31/12", "idem")
local vault = S.dir .. "/qa_cofre"
os.execute("mkdir -p '" .. vault .. "/TaskNotes/Tasks'")
for name, due in pairs({ velha = "2025-12-30", nova = "2027-01-05", perto = "2026-12-31", hoje = "2026-12-29" }) do
    S.write(vault .. "/TaskNotes/Tasks/" .. name .. ".md", "---\ntags: [task]\ntitle: " .. name .. "\nstatus: open\ndue: " .. due .. "\n---\n")
end
local got = {}
for _, t in ipairs(TN.dated(vault, now)) do got[t.title] = t.item.due_text end
T.eq(got.velha, "30/12/2025", "TaskNotes: atrasada"); T.eq(got.nova, "05/01/2027", "a que vem")
T.eq(got.perto, "31/12", "do mesmo ano"); T.eq(got.hoje, "hoje", "e hoje")

T.suite("7.34: a partida com o cartão cheio")
local GUI, Draft = require("repouso_games_ui"), require("repouso_notedraft")
plug:setSetting("sudoku_save", nil); Draft.clear(GUI.RUN)
local g = GUI.open(plug, "sudoku")
g:changedGame(true); S.runScheduled()
T.ok(GUI.readRun(), "a partida está no arquivo")
local save0 = Dashboard.saveStore
Dashboard.saveStore = function() return false end
g:store()
T.ok(GUI.readRun(), "os ajustes não foram gravados: o arquivo fica")
Dashboard.saveStore = save0
g:store()
T.ok(not GUI.readRun() and plug:getSetting("sudoku_save"), "gravados: o arquivo sai")
plug:setSetting("sudoku_save", nil)

T.suite("7.34: o ano no cartão estreito")
local f = io.open("lib/repouso_cards.lua"); local src = f:read("*a"); f:close()
T.ok(src:find("r.date and E.measure(r.due", 1, true), "a data inteira no lugar da frase cortada")
os.date, os.time = rdate, rtime
