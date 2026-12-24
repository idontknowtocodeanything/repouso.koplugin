-- 7.24: o Sudoku guardado durante o jogo, os focos de hoje, a noite de 5 em 5
-- minutos, a volta do catálogo e os jogos com menos toques.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7240"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local I18n = require("repouso_i18n")
local StandScreen, Focus = require("repouso_stand").StandScreen, require("repouso_standfocus")
local GUI, S, Draft = require("repouso_games_ui"), require("repouso_sudoku"), require("repouso_notedraft")
local Games, Panels = require("repouso_games"), require("repouso_panels")
local SET = { "ics_dir", "sudoku_save", "sudoku_level", "sudoku_best_easy", "focus_today", "games_last", "games_picked",
    "stand_night", "stand_angle", "stand_day", "stand_layout", "stand_minimal" }
local old = {}
for _, k in ipairs(SET) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
plug:setSetting("ics_dir", root)

local date, time = os.date, os.time
local function at(h, m, s, d) return time{ year = 2026, month = 3, day = d or 10, hour = h, min = m or 0, sec = s or 0 } end
local clock = at(14, 30, 20)
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty, now = GUI.now,
    show = UIManager.show, close = UIManager.close, today = Data.todayTasks, weather = StandScreen.weatherText,
    done = Panels.doneAction, grs = G_reader_settings }
local queue, dirty, shown = {}, {}, {}
UIManager.scheduleIn = function(_, s, f) queue[f] = s end
UIManager.unschedule = function(_, f) queue[f] = nil end
UIManager.setDirty = function(_, _, mode, area) dirty[#dirty + 1] = { mode, area } end
UIManager.show = function(_, w) shown[#shown + 1] = w end
UIManager.close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end
local function run(f) local s = queue[f]; queue[f] = nil; f(); return s end

-- ------------------------------------------------------------------ Sudoku
T.suite("7.24: Sudoku: guardado durante o jogo")
local saves, save0 = 0, Draft.save
Draft.save = function(...) saves = saves + 1; return save0(...) end
Draft.clear("sudoku")
local function free(scr) local l = {}; for i = 1, 81 do if scr.game.values[i] == 0 then l[#l + 1] = i end end return l end
local function put(scr, i, v) scr.sel = i; scr:press({ digit = v or scr.game.solution[i] }) end
local scr = GUI.open(plug, "sudoku")
local cells = free(scr)
for k = 1, 4 do put(scr, cells[k]) end
T.ok(not queue[scr._keep] and saves == 0, "quatro mudanças: ainda não")
put(scr, cells[5])
T.ok(queue[scr._keep] and queue[scr._keep] > 0 and saves == 0, "na quinta, marca, sem segurar o toque")
local rev = Dashboard.settings_rev
scr.opened_at = scr.opened_at - 90
run(scr._keep)
T.eq(saves, 1, "e grava")
T.ok(plug:getSetting("sudoku_save") == nil and Dashboard.settings_rev == rev, "os ajustes não são reescritos")
-- o KOReader caiu: outra tela, sem fechar a primeira
local back = GUI.GameScreen:new{ plugin = plug, kind = "sudoku" }
local same = true
for i = 1, 81 do same = same and back.game.values[i] == scr.game.values[i] end
T.ok(same and #free(back) == #cells - 5, "depois de uma queda, volta com as cinco")
T.ok(back.game.elapsed >= 90 and back.game.elapsed < 95, "e com o tempo (" .. back.game.elapsed .. ")")
back:press({ notes = true }); put(back, cells[6], 3)
back.opened_at = back.opened_at - 30
back:onSuspend()
local s1 = plug:getSetting("sudoku_save")
T.ok(type(s1) == "table" and s1.elapsed >= 120 and s1.elapsed < 126 and s1.notes[cells[6]] ~= 0, "ao dormir: nos ajustes, com as anotações e o tempo")
T.eq(Draft.load("sudoku"), nil, "e o arquivo sai")
back.opened_at = back.opened_at - 3600; back:onResume(); back:onClose()
T.ok(plug:getSetting("sudoku_save").elapsed < 130, "o tempo dormindo não conta")
-- Novo
scr = GUI.open(plug, "sudoku")
put(scr, cells[7], 1); scr:press({ notes = false, undo = true })
T.ok(scr.moves == 2, "Desfazer também é uma mudança")
scr:press({ new = true })
T.ok(queue[scr._keep], "Novo: guarda o que faltava antes da pergunta"); run(scr._keep)
shown[#shown].buttons[1][1].callback()
T.ok(plug:getSetting("sudoku_save") == nil and queue[scr._keep], "nível escolhido: o antigo sai e o novo é gravado")
run(scr._keep)
local fresh = GUI.GameScreen:new{ plugin = plug, kind = "sudoku" }
T.eq(S.serialize(fresh.game).puzzle, S.serialize(scr.game).puzzle, "e volta depois de uma queda")
-- resolvido
local left = free(scr)
for k = 1, #left do put(scr, left[k]) end
T.ok(scr.finished and Draft.load("sudoku") == nil and plug:getSetting("sudoku_save") == nil and not queue[scr._keep], "resolvido: nada guardado")
scr:onClose(); T.eq(plug:getSetting("sudoku_save"), nil, "nem ao sair")
-- fechada por fora
scr = GUI.open(plug, "sudoku"); put(scr, free(scr)[1]); scr:onCloseWidget()
T.ok(plug:getSetting("sudoku_save") and not queue[scr._keep], "fechada por fora: guarda o que faltava")
-- qual é o mais novo
local a, b = { puzzle = "a", elapsed = 50 }, { puzzle = "a", elapsed = 80 }
T.ok(GUI.newer(a, b) == b and GUI.newer(b, a) == b and GUI.newer(nil, a) == a and GUI.newer(a, nil) == a, "vale o mais adiantado")
T.eq(GUI.newer({ puzzle = "c", elapsed = 1 }, b).puzzle, "c", "outro jogo nos ajustes (da 7.23): veio depois")
for _, bad in ipairs({ "", "1\neasy", "2\n" .. ("x\n"):rep(9), "1\neasy\n12\n34\n56\n0,0\n5\n0" }) do
    save0("sudoku", bad); T.eq(GUI.readRun(), nil, "arquivo estragado: ignorado")
end
Draft.clear("sudoku"); Draft.save = save0
Draft.save = function() return false end
scr = GUI.open(plug, "sudoku"); left = free(scr)
for k = 1, 5 do put(scr, left[k]) end
run(scr._keep); T.eq(scr.moves, 5, "disco cheio: tenta de novo na próxima"); scr:onClose()
T.ok(plug:getSetting("sudoku_save"), "e ao sair vai para os ajustes")
Draft.save = save0

-- ------------------------------------------------------------------- focos
T.suite("7.24: os focos de hoje")
local list = { { title = "Revisar o capítulo", id = "t1" }, { title = "Regar as plantas" } }
Data.todayTasks = function() return list end
StandScreen.weatherText = function() return "24° · Nublado" end
Panels.doneAction = function() return function() end end
plug.standEvents = function() return {} end
local st
local function words()
    local acc = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if type(x.text) == "string" then acc[#acc + 1] = x.text end
        for _, k in ipairs(x) do walk(k) end
    end
    walk(st[1])
    return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local function open(o)
    for _, k in ipairs({ "night", "angle", "day", "layout", "minimal" }) do plug:setSetting("stand_" .. k, o and o[k]) end
    st = plug:openStand(); st:onShow(); dirty = {}; return st
end
local function tick() run(st._tick); if st._blink then Focus.unblink(st) end end
local function focus(task) Focus.start(st, task); st:changed(); clock = st.focus.stop; tick(); st:changed() end
local t1, t2 = { title = list[1].title, task = list[1] }, { title = list[2].title, task = list[2] }
open()
Focus.tap(st)
T.eq(Focus.cardRows(st)[1][1].text, "Pomodoro · 25 min", "nenhum foco: nada escrito")
st.menu = nil; focus(t1)
T.ok(st.focus.step == "pause" and has("1 foco hoje") and not has("nesta tarefa"), "na pausa, no singular")
Focus.start(st, nil); st:changed(); T.ok(not has("foco hoje"), "no foco, nada")
clock = clock + 600; Focus.stop(st); st:changed()
T.eq(plug:getSetting("focus_today").total, 1, "interrompido: não conta")
focus(t2); T.ok(has("2 focos hoje · 1 nesta tarefa"), "outra tarefa, sem id: pelo título")
focus(false); T.ok(has("3 focos hoje") and not has("nesta tarefa"), "Só o tempo: o total")
local d = plug:getSetting("focus_today")
T.ok(d.total == 3 and d.by["id:t1"] == 1 and d.by["t:Regar as plantas"] == 1 and d.day == "2026-03-10", "o que fica guardado")
focus(t1); T.ok(has("4 focos hoje · 2 nesta tarefa"), "a conta da tarefa segue")
for _, h in ipairs(st._hits) do if h.item.fn then h.item.fn() end end
st:changed(); T.ok(has("2 focos hoje · Revisar o capítulo"), "Feita: a conta fica, com o nome")
Focus.stop(st); Focus.tap(st)
T.eq(Focus.cardRows(st)[1][1].text, "Pomodoro · 25 min · 4 focos hoje", "na escolha, o total, na mesma linha")
st.menu = nil
-- a tarefa fica pronta por fora no meio do foco: conta para ela
Focus.start(st, t1); st:changed(); list = { list[2] }; st._tasks_at = nil; clock = st.focus.stop; tick()
T.eq(plug:getSetting("focus_today").by["id:t1"], 3, "pronta no meio do foco: conta")
-- a meia-noite
clock = at(0, 1, 0, 11); Focus.stop(st); Focus.tap(st)
T.eq(Focus.cardRows(st)[1][1].text, "Pomodoro · 25 min", "outro dia: do zero")
T.eq(plug:getSetting("focus_today"), nil, "e o de ontem some")
clock = at(23, 10, 0, 11); st.menu = nil; Focus.start(st, t2); st:changed(); clock = at(8, 0, 0, 12)
Focus.advance(st); T.eq(plug:getSetting("focus_today"), nil, "acabou ontem, com o Kindle dormindo: não é de hoje")
Focus.unblink(st); Focus.stop(st)
plug:setSetting("focus_today", { day = "2026-03-12" }); st.menu = nil; focus(t2)
T.eq(plug:getSetting("focus_today").total, 1, "dado estragado: recomeça")
for _, l in ipairs({ { "en", "1 focus today" }, { "es", "1 enfoque hoy" } }) do
    I18n.setLanguage(l[1]); st:changed(); T.ok(has(l[2]), l[1])
end
I18n.setLanguage("pt")
st:onCloseWidget()
-- título comprido, em pé e deitado: tudo cabe
list = { { title = ("Ler e fichar o artigo sobre as praças "):rep(4), id = "t9" } }
for _, angle in ipairs({ 0, 90 }) do
    open{ angle = angle }
    focus({ title = list[1].title, task = list[1] })
    local function check(what)
        local z = st[1][1][1]:getSize()
        T.ok(z.w <= st.view_w and z.h <= st.view_h, what .. ", posição " .. angle)
    end
    check("nome comprido")
    local feita
    for _, h in ipairs(st._hits) do if h.item.fn then feita = h.item.fn end end -- o último botão
    feita()
    st:changed(); T.ok(has("focos hoje · Ler e fichar") or has("foco hoje · Ler e fichar"), "com o nome"); check("feita")
    st:onCloseWidget()
end
plug:setSetting("focus_today", nil)

-- ------------------------------------------------------------------- noite
T.suite("7.24: à noite, de 5 em 5 minutos")
list = { { title = "Revisar o capítulo", id = "t1" } }
clock = at(21, 58, 30); open{ night = true, day = true }
T.eq(queue[st._tick], 30.2, "de dia, cada minuto")
clock = at(21, 59); tick(); T.eq(queue[st._tick], 60.2, "até a última virada antes da noite")
clock = at(22, 0); tick()
T.ok(has("22:00") and st:isDark() and queue[st._tick] == 300.2, "às 22:00 a noite começa na hora")
local m = st.minutes
clock = at(22, 5); dirty = {}; tick()
T.ok(has("22:05") and st.minutes == m + 5 and #dirty == 1, "cinco minutos numa virada só")
clock = at(22, 7, 10); dirty = {}
st:onTapStand(nil, { pos = { x = 300, y = 500 } })
T.ok(has("22:07") and #dirty == 1 and dirty[1][1] == "ui" and dirty[1][2] ~= nil, "um toque em qualquer lugar: a hora certa")
T.eq(queue[st._tick], 170.2, "e a virada seguinte continua às 22:10")
clock = at(22, 10); tick(); T.eq(st.minutes, m + 10, "sem perder minutos na conta")
clock = at(22, 10, 5); dirty = {}; st:onTapStand(nil, { pos = { x = 300, y = 500 } }); T.eq(#dirty, 0, "hora já certa: nada a redesenhar")
-- a piscada de 15 em 15 e a tela toda de hora em hora
st.minutes = 10; clock = at(22, 15); dirty = {}; tick(); T.eq(dirty[1][1], "flashui", "15 minutos: a área da hora pisca")
st.minutes = 58; clock = at(22, 20); dirty = {}; tick(); T.ok(dirty[1][1] == "full", "uma hora: a tela toda, mesmo sem cair no número certo")
-- o que pede cada minuto
local function tap(btn) st:onTapStand(nil, { pos = { x = btn.x + 5, y = btn.y + 5 } }) end
clock = at(22, 21, 0); tap(st._btn); T.ok(st.menu and queue[st._tick] == 60.2, "menu aberto: cada minuto")
st:onClose(); T.ok(not st.menu and queue[st._tick] == 240.2, "fechado com a tecla Voltar: de novo de 5 em 5")
tap(st._quick[1]); T.eq(queue[st._tick], 60.2, "a escolha do Pomodoro")
Focus.start(st, false); st.menu = nil; st:changed(); st:scheduleTick(); T.eq(queue[st._tick], 60.2, "Pomodoro correndo")
clock = at(22, 22); tick(); T.ok(queue[st._tick] == 60.2 and has("22:22"), "e segue a cada minuto")
Focus.stop(st); st.notice = { text = "x" }; st:scheduleTick(); T.eq(queue[st._tick], 60.2, "faixa Desfazer")
st.notice = nil; st.over = { clockTick = function() end }; st:scheduleTick(); T.eq(queue[st._tick], 60.2, "caderno aberto")
st.over = nil; st.page = {}; st:scheduleTick(); T.eq(queue[st._tick], 60.2, "página em paisagem"); st.page = nil
-- dormir e acordar
clock = at(23, 1); st:onSuspend(); T.eq(queue[st._tick], nil, "dormindo: nada marcado")
clock = at(3, 33, 0, 11); dirty = {}; st:onResume()
T.ok(has("03:33") and dirty[1][1] == "full" and queue[st._tick] == 120.2, "ao acordar: a hora certa e a próxima às 3:35")
m = st.minutes; clock = at(3, 35, 0, 11); tick(); T.eq(st.minutes, m + 2, "o tempo dormindo não entra na conta")
-- a noite acaba na hora
clock = at(6, 55, 0, 11); tick(); T.eq(queue[st._tick], 300.2, "a última da noite")
clock = at(7, 0, 0, 11); tick()
T.ok(has("07:00") and has("Revisar o capítulo"), "às 7:00, o dia volta")
T.ok(not st:isDark() and queue[st._tick] == 60.2, "claro e a cada minuto")
-- ajustes do KOReader que esperam menos de 6 minutos
local grs = { auto_suspend_timeout_seconds = 900, autodim_starttime_minutes = -1 }
G_reader_settings = { readSetting = function(_, k) return grs[k] end, isTrue = function() return false end }
clock = at(23, 0); st:scheduleTick(); T.eq(queue[st._beat], nil, "15 minutos para dormir: basta o aviso de cada virada")
grs.auto_suspend_timeout_seconds = 120; st:scheduleTick(); T.eq(queue[st._beat], 60, "2 minutos: o aviso continua a cada minuto")
dirty = {}; clock = at(23, 1); run(st._beat); T.ok(#dirty == 0 and queue[st._beat] == 60 and queue[st._tick], "sem desenhar nada")
grs.auto_suspend_timeout_seconds, grs.autodim_starttime_minutes = -1, 5; st:scheduleTick(); T.eq(queue[st._beat], 60, "o AutoDim também")
G_reader_settings = keep.grs
local rows = require("repouso_standday").menuRows(st)
T.ok(rows[#rows - 1][1].text:find("5 em 5", 1, true) and rows[#rows - 1][1].label, "o menu Noite conta")
st:onCloseWidget(); T.ok(not queue[st._tick] and not queue[st._beat], "fechado: nada marcado")
-- uma noite inteira
clock = at(21, 59, 59); open{ night = true }
local n, stop = 0, at(7, 0, 0, 11)
clock = at(22, 0); tick()
while clock < stop do clock = clock + math.floor(queue[st._tick] + 0.5); tick(); n = n + 1 end
T.eq(n, 108, "das 22:00 às 7:00: 108 viradas em vez de 540")
st:onCloseWidget()

-- ----------------------------------------------------------- jogos e catálogo
T.suite("7.24: Voltar do catálogo")
local lists, menu0 = 0, plug.openGames
plug.openGames = function() lists = lists + 1 end
local cat = require("repouso_gamecat_ui").open(plug)
T.ok(cat.buttons[#cat.buttons].action == "back", "o botão é Voltar")
for _, x in ipairs(cat.buttons) do T.ok(x.action ~= "close", "sem Fechar") end
cat.game = require("repouso_gamecat").LIST[1]; cat:onBack()
T.ok(not cat.closed and lists == 0, "do jogo, volta ao catálogo")
cat:onBack(); T.ok(cat.closed and lists == 1, "do catálogo (também com a tecla), à lista de jogos")
plug.openGames = menu0

T.suite("7.24: o último jogo")
local played = {}
local function mod(id, item) return { path = "plugins/" .. id .. ".koplugin", name = id, addToMainMenu = function(_, mm) mm[id] = item end } end
local function simple(id, text) return mod(id, { text = text, callback = function() played[#played + 1] = id end }) end
local set = { hex = simple("hex", "Hex"), solitaire = simple("solitaire", "Solitaire"),
    slidepuzzle = mod("slidepuzzle", { text = "Slide puzzle", sub_item_table_func = function() return {
        { text = "Tamanho", checked_func = function() return true end, callback = function() end },
        { text = "Jogar", callback = function() played[#played + 1] = "slide" end },
        { text = "Ajuda", callback = function() end } } end }) }
for k = 1, 3 do set["puzzle" .. k] = simple("puzzle" .. k, "Puzzle " .. k) end
local over
local GL = require("repouso_gamelist")
local open0 = GL.open
GL.open = function(...) over = open0(...); return over end
local function texts() local o = {}; for i, it in ipairs(over.items) do o[i] = it.text end return table.concat(o, "|") end
local function item(t) for i, it in ipairs(over.items) do if it.text == t then return { open = function() over:play(i) end } end end end
local Loader = package.loaded["pluginloader"]
package.loaded["pluginloader"] = { loaded_plugins = set }
local function more()
    local dlg = plug:showPanelMore(nil)
    return dlg.buttons, dlg
end
local r = more()
T.ok(#r == 4 and r[3][1].text == "Receitas ›" and r[3][2].text:find("^Jogos"), "nenhum aberto ainda: Receitas ao lado de Jogos")
T.eq(Games.last(plug), nil, "e nada a abrir")
Games.show(plug)
T.eq(texts(), "Sudoku|Tabela de Schulte|Hex|Paciência|Puzzle 1|Puzzle 2|Puzzle 3|Quebra-cabeça de deslizar", "a ordem de sempre")
T.ok(over.pages == 1 and #over.rows == 8 and over.rows[1].h >= 56 and not over.last, "oito jogos numa página, com linhas altas")
item("Paciência").open()
T.ok(texts():find("^Paciência|Sudoku") and over.last and not over.closed, "a lista fica embaixo, com ele em primeiro")
T.ok(played[1] == "solitaire" and plug:getSetting("games_last").name == "solitaire", "aberto: anotado")
Games.show(plug); T.ok(texts():find("^Paciência|Sudoku|Tabela de Schulte|Hex|Puzzle 1") ~= nil, "na lista, vem primeiro")
r = more()
T.ok(#r == 4 and r[3][1].text == "Paciência" and r[3][2].text:find("^Jogos"), "em Mais, ao lado de Jogos, nas mesmas quatro linhas")
r[3][1].callback(); T.eq(played[2], "solitaire", "um toque e o jogo abre")
-- com submenu
Games.show(plug)
item("Quebra-cabeça de deslizar").open()
T.ok(played[#played] == "slide" and plug:getSetting("games_last").name == "slidepuzzle", "um submenu com Jogar: o jogo começa direto")
local under
plug.menuOverPanel = function(_, items) under = items end
set.puzzle1.addToMainMenu = function(_, mm) mm.p = { text = "Puzzle 1", sub_item_table = { { text = "Som", checked_func = function() end, callback = function() end } } } end
Games.show(plug); item("Puzzle 1").open()
T.ok(under and under[1].text == "Som" and plug:getSetting("games_last").name == "slidepuzzle", "sem um começo claro: o submenu do KOReader")
plug.menuOverPanel, set.puzzle1 = nil, simple("puzzle1", "Puzzle 1")
r = more(); r[3][1].callback(); T.ok(r[3][1].text == "Quebra-cabeça de deslizar" and played[#played] == "slide", "e o botão começa o jogo")
-- os do Repouso
Games.show(plug); shown = {}; item("Sudoku").open()
T.ok(plug:getSetting("games_last").own == "sudoku" and shown[1].kind == "sudoku", "o Sudoku também"); shown[1]:onClose()
r = more(); T.eq(r[3][1].text, "Sudoku", "e aparece em Mais")
Games.show(plug); T.ok(texts():find("^Sudoku|Tabela de Schulte|Hex") ~= nil, "sem repetir na lista")
local soft, writes = plug.setSoft, 0
plug.setSoft = function(...) writes = writes + 1; return soft(...) end
item("Sudoku").open(); T.eq(writes, 0, "o mesmo jogo de novo: nada a gravar"); shown[#shown]:onClose(); plug.setSoft = nil
-- desligado, apagado ou escondido
plug:setSetting("games_last", { name = "hex", text = "Hex" }); T.eq((Games.last(plug)), "Hex", "ligado: aparece")
plug:setSetting("games_picked", { hex = false }); T.eq(Games.last(plug), nil, "tirado da lista: some")
plug:setSetting("games_picked", nil); local hex = set.hex; set.hex = nil
T.eq(Games.last(plug), nil, "apagado ou desligado: some"); T.eq(more()[3][1].text, "Receitas ›", "sem botão morto")
set.hex = hex
-- montar Mais não pede o menu de nenhum jogo
local asked, keep_add = 0, {}
for k, x in pairs(set) do keep_add[k] = x.addToMainMenu; x.addToMainMenu = function(...) asked = asked + 1; return keep_add[k](...) end end
r = more(); T.eq(asked, 0, "abrir Mais não pergunta nada aos jogos")
r[3][1].callback(); T.ok(asked == 1 and played[#played] == "hex", "o toque pergunta só a um")
hex.addToMainMenu = function() end; over = nil; r[3][1].callback(); T.ok(over and #over.items > 3, "o jogo mudou: abre a lista")
hex.addToMainMenu = function() error("defeito") end; over = nil; r[3][1].callback(); T.ok(over and #over.items > 3, "com defeito: a lista")
for _, bad in ipairs({ {}, { name = 3, text = "x" }, { name = "hex" }, { own = "nada" } }) do
    plug:setSetting("games_last", bad); T.eq(Games.last(plug), nil, "dado estragado: nada")
end
package.loaded["pluginloader"] = Loader

T.suite("7.24: a ação Repouso: jogos")
local acts, disp = {}, require("dispatcher").registerAction
require("dispatcher").registerAction = function(_, k, v) acts[k] = v end
plug:onDispatcherRegisterActions(); require("dispatcher").registerAction = disp
T.ok(acts.repouso_games and acts.repouso_games.title == "Repouso: jogos" and plug["on" .. acts.repouso_games.event], "registrada, com quem atende")
over = nil; T.eq(plug:onRepousoGames(), true, "atendida"); T.ok(over and over.items[1], "abre a lista")
GL.open = open0

T.suite("7.24: a lista de jogos, no desenho do Repouso")
local bb = setmetatable({}, { __index = function() return function() return 600 end end })
local many = {}
for k = 1, 14 do many["puzzle" .. k] = simple("puzzle" .. k, ("Puzzle %02d com um nome comprido demais para uma linha só"):format(k)) end
plug:setSetting("games_last", nil)
for _, sz in ipairs({ { 600, 800 }, { 800, 600 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = sz[1], sz[2]
    for _, lang in ipairs({ "pt", "en", "es" }) do
        require("repouso_i18n").setLanguage(lang)
        local l = Games.show(plug, many)
        local ok, n = true, 0
        for page = 1, l.pages do
            ok = ok and pcall(l.paintTo, l, bb, 0, 0)
            for _, r2 in ipairs(l.rows) do n = n + 1; ok = ok and r2.h >= 56 and r2.y + r2.h <= l.bottom end
            for i, b in ipairs(l.buttons) do ok = ok and b.h >= 54 and b.w >= 54 and b.x + b.w <= l.dimen.w and b.y >= l.bottom and (i == 1 or b.y ~= l.buttons[i - 1].y or b.x >= l.buttons[i - 1].x + l.buttons[i - 1].w) end
            if page < l.pages then l:onSwipeCat(nil, { direction = "west" }) end
        end
        T.ok(ok and n == 16 and l.pages > 1, "dezesseis jogos em páginas, " .. sz[1] .. "x" .. sz[2] .. " " .. lang)
        l:press("pick"); T.ok(pcall(l.paintTo, l, bb, 0, 0) and l.page == 1, "a página de escolher")
        T.ok(l:onBack() and not l.closed and not l.picking, "Voltar: aos jogos"); l:onBack(); l:onCloseWidget(); T.ok(l.closed, "e fecha")
    end
end
S.screen_w, S.screen_h = nil, nil
require("repouso_i18n").setLanguage("pt")
local l = Games.show(plug, { solitaire = set.solitaire, puzzle1 = set.puzzle1 })
T.eq(l.items[3].draw .. " " .. l.items[4].draw, "solitaire outros", "o desenho do catálogo ou o do tipo")
local cat2, open2 = nil, require("repouso_gamecat_ui").open
require("repouso_gamecat_ui").open = function(p) cat2 = p end
l:press("catalog"); T.eq(cat2, plug, "Escolher os jogos abre o catálogo"); require("repouso_gamecat_ui").open = open2

T.suite("7.24: reiniciar depois de instalar")
local Cat, CatUI = require("repouso_gamecat"), require("repouso_gamecat_ui")
local inst, restart0, again = Cat.install, UIManager.restartKOReader, 0
Cat.install = function() return true end
UIManager.restartKOReader = function() again = again + 1 end
cat = CatUI.open(plug); cat.online = function(_, work, done) return done(work()) end
shown = {}; cat:install(Cat.LIST[1])
T.ok(shown[1].ok_text == "Reiniciar agora" and shown[1].cancel_text == "Depois" and again == 0, "pergunta, sem reiniciar sozinho")
shown[1].ok_callback(); T.eq(again, 1, "pelo caminho do KOReader, o mesmo da atualização")
Cat.install, UIManager.restartKOReader = inst, restart0; cat:onCloseWidget()

os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = keep.sched, keep.un, keep.dirty
UIManager.show, UIManager.close = keep.show, keep.close
Data.todayTasks, StandScreen.weatherText, Panels.doneAction = keep.today, keep.weather, keep.done
plug.standEvents = nil
for _, k in ipairs(SET) do plug:setSetting(k, old[k]) end
