-- 3.7: faixa da semana, mês no toque do relógio, lembrete de tarefa,
-- esconder eventos por palavra, reiniciar sozinho, teste do bloqueio,
-- memória baixa e aviso de bloqueio lento que expira.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")
local UI = require("ui/uimanager")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9) -- sábado
local dir = S.dir .. "/v37"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("faixa da semana")
local evs = {
    { summary = "A", start = loc(2026, 12, 12, 14), finish = loc(2026, 12, 12, 15) },
    { summary = "Viagem", start = loc(2026, 12, 14), finish = loc(2026, 12, 16), all_day = true },
}
local ws = V.weekStrip(evs, now)
T.eq(#ws, 7, "sete dias")
T.ok(ws[1].label == "sáb" and ws[1].today and ws[1].has, "hoje, com evento")
T.ok(not ws[2].has, "domingo livre")
T.ok(ws[3].has and ws[4].has, "evento de dois dias marca os dois")
T.ok(not ws[5].has, "termina à meia-noite: não marca o dia seguinte")
T.eq(V.weekStripText(ws), "sáb*. dom seg. ter. qua qui sex", "texto da faixa")
local v = V.build({ mode = "standby", now = now, events = evs, books = {}, week_strip = ws })
T.ok(v.repouso_marks.week, "faixa marcada (atualiza sozinha à meia-noite)")
local week_hit
for _, h in ipairs(v.repouso_hits) do if h.action.week and h[1] and h[1].align == "top" then week_hit = true end end
T.ok(week_hit, "toque abre a agenda")
T.ok(plug:buildContext("standby").week_strip ~= nil, "na tela acordada")
T.eq(plug:buildContext("screensaver").week_strip, nil, "não na proteção de tela")
plug:setSetting("show_week_strip", false)
T.eq(plug:buildContext("standby").week_strip, nil, "desligada no menu")
plug:setSetting("show_week_strip", nil)

T.suite("toque no relógio abre o mês")
local vc = V.build({ mode = "standby", now = now, events = {}, books = {} })
local month_hit
for _, h in ipairs(vc.repouso_hits) do if h.action.month then month_hit = true end end
T.ok(month_hit, "relógio tocável")
local vl = V.build({ mode = "screensaver", locked_clock = "lock", now = now, events = {}, books = {} })
month_hit = false
for _, h in ipairs(vl.repouso_hits) do if h.action.month then month_hit = true end end
T.ok(month_hit, "na proteção de tela, a data também")
local P = require("repouso_panels")
local md = P.monthData(evs, now, 0)
T.eq(md.title, "Dezembro 2026", "título")
T.eq(md.days, 31, "31 dias")
T.eq(md.first_wday, 2, "1º de dezembro de 2026 é terça")
T.eq(md.today, 12, "hoje")
T.ok(md.marks[12] and md.marks[14] and md.marks[15] and not md.marks[16], "dias com evento")
local jan = P.monthData({}, now, 1)
T.ok(jan.title == "Janeiro 2027" and jan.today == nil, "próximo mês vira o ano")
local orig_eb = plug.eventsBetween
plug.eventsBetween = function() return evs end
local pop = P.showMonth(plug, 0)
local labels = {}
for _, b in ipairs(pop.buttons) do labels[#labels + 1] = b.text end
T.eq(table.concat(labels, "|"), "Próximo ›|Fechar", "este mês: sem anterior")
pop = P.showMonth(plug, 1)
labels = {}
for _, b in ipairs(pop.buttons) do labels[#labels + 1] = b.text end
T.eq(table.concat(labels, "|"), "‹ Anterior|Próximo ›|Fechar", "meses seguintes: dá para voltar")
plug.eventsBetween = orig_eb
local opened
local orig_month = P.showMonth
P.showMonth = function(_, o) opened = o end
plug:runAction({ month = true })
T.eq(opened, 0, "o toque abre o mês atual")
P.showMonth = orig_month

T.suite("lembrete também para tarefas com hora")
local Mindwtr = require("repouso_mindwtr")
plug:setSetting("mindwtr_url", "https://exemplo.org/dav")
local soon = os.time() + 8 * 60
S.write(dir .. "/.cache/mindwtr.txt", Mindwtr.serialize({
    { status = "next", title = "Ligar para o banco", due = os.date("%Y-%m-%dT%H:%M", soon) } }, os.time()))
Mindwtr.invalidate()
local ctx = plug:buildContext("standby")
T.ok(ctx.reminder and ctx.reminder:find("Tarefa: Ligar para o banco", 1, true), "faixa da tarefa")
plug:setSetting("task_reminder", false)
T.eq(plug:buildContext("standby").reminder, nil, "desligado no menu")
plug:setSetting("task_reminder", nil)
T.eq(plug:buildContext("screensaver").reminder, nil, "não na proteção de tela")
plug:setSetting("mindwtr_url", nil)

T.suite("esconder eventos por palavra")
local list = {
    { summary = "Aniversário da Ana" }, { summary = "ANIVERSARIO do João" },
    { summary = "Reunião" }, { summary = "Folga coletiva" },
}
plug:setSetting("hide_words", "aniversário, folga ,")
local words = plug:hideWords()
T.eq(#words, 2, "duas palavras (vazias saem)")
local kept = Main.hideByWords(list, words)
T.eq(#kept, 1, "maiúsculas e acentos não importam")
T.eq(kept[1].summary, "Reunião", "o resto fica")
T.eq(#plug:filterCalendars(list, now), 1, "vale para a tela")
plug:setSetting("hide_words", nil)
T.eq(#plug:filterCalendars(list, now), 4, "sem palavras: tudo")

T.suite("reiniciar sozinho depois de atualizar")
local shown, scheduled = {}, {}
local orig_show, orig_sched, orig_close = UI.show, UI.scheduleIn, UI.close
UI.show = function(_, w) table.insert(shown, w) end
UI.scheduleIn = function(_, secs, f) table.insert(scheduled, { secs = secs, f = f }) end
UI.close = function(_, w) if w and w.onCloseWidget then w:onCloseWidget() end end
local restarted = 0
UI.restartKOReader = function() restarted = restarted + 1 end
plug.standby_screen = { name = "repouso_screen" }
local box = plug:offerRestart("Atualizado.", 60)
T.ok(box.text:find("60 segundos", 1, true), "avisa quanto falta")
T.eq(scheduled[#scheduled].secs, 60, "espera 60 s")
scheduled[#scheduled].f()
T.eq(restarted, 1, "ninguém mexeu: reinicia")
box = plug:offerRestart("Atualizado.", 60)
box:onCloseWidget() -- "Depois" (ou tocar fora) fecha a janela
scheduled[#scheduled].f()
T.eq(restarted, 1, "\"Depois\": não reinicia")
plug:offerRestart("Atualizado.", 60)
plug.standby_screen = nil
scheduled[#scheduled].f()
T.eq(restarted, 1, "saiu da tela de descanso: não reinicia")
UI.show, UI.scheduleIn, UI.close = orig_show, orig_sched, orig_close
UI.restartKOReader = nil

T.suite("teste da velocidade do bloqueio")
S.bb_created, S.bb_freed = 0, 0
local res = plug:lockTest()
T.ok(res:find("^%d+ ms %(dados %d+ · montagem %d+ · desenho %d+%)$"), "tempo por etapa: " .. res)
T.eq(S.bb_created, S.bb_freed, "a imagem de teste é liberada")
S.infos = {}
plug:lockTestInteractive()
T.ok(S.infos[#S.infos]:find("Proteção de tela montada em", 1, true), "mostra o resultado")

T.suite("memória baixa")
local low = "MemTotal: 262144 kB\nMemAvailable: 10240 kB\n"
local ok_mem = "MemTotal: 262144 kB\nMemAvailable: 102400 kB\n"
T.eq(Main.memAvailableKB(low), 10240, "lê MemAvailable")
T.eq(Main.memAvailableKB("MemFree: 1000 kB\nBuffers: 200 kB\nCached: 300 kB\n"), 1500, "kernel antigo")
T.ok(not Main.relieveMemory(ok_mem), "memória boa: nada")
T.ok(Main.relieveMemory(low), "pouca memória: solta as capas")
T.ok((Main.diag.memory_relief or 0) >= 1, "anotado no diagnóstico")

T.suite("aviso de bloqueio lento expira")
Main.diag.timing_ms, Main.diag.timing_at = 2600, os.time()
T.ok(plug:lockText() ~= nil, "logo depois: aparece")
Main.diag.timing_at = os.time() - 4 * 3600
T.eq(plug:lockText(), nil, "4 horas depois: some")
plug:setSetting("show_lock_time", true)
T.ok(plug:lockText() ~= nil, "com a opção ligada, continua")
plug:setSetting("show_lock_time", nil)
Main.diag.timing_ms, Main.diag.timing_at = nil, nil
os.execute("rm -rf '" .. dir .. "'")

T.suite("painel pessoal fora da leitura")
local dir2 = S.dir .. "/v37b"
os.execute("mkdir -p '" .. dir2 .. "/.cache'")
local lib = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
lib:setSetting("ics_dir", dir2)
lib._closed = nil
Main.current = lib
local opens = 0
local orig_standby = lib.showStandby
lib.showStandby = function() opens = opens + 1 end
local queue = {}
local orig_sched2 = UI.scheduleIn
UI.scheduleIn = function(_, _, f) table.insert(queue, f) end
local function run() local q = queue; queue = {}; for _, f in ipairs(q) do f() end end
-- sem o SimpleUI (outros testes deixam um SimpleUI de mentira carregado)
local sui_saved = {}
for name, mod in pairs(package.loaded) do
    if type(name) == "string" and (not name:find("^repouso") and (name:find("^features/sui_") or name:find("^infra/sui_") or name:lower():find("simpleui", 1, true))) then
        sui_saved[name] = mod
    end
end
for name in pairs(sui_saved) do package.loaded[name] = nil end
package.loaded["apps/reader/readerui"] = { instance = nil }
lib:onCloseDocument(); run()
T.eq(opens, 0, "desligado: fechar o livro volta para a biblioteca")
lib:setSetting("open_on_close", true)
lib:onCloseDocument(); run()
T.eq(opens, 1, "ligado: fechar o livro abre a tela de descanso")
package.loaded["apps/reader/readerui"] = { instance = { document = {} } }
lib:onCloseDocument(); run()
T.eq(opens, 1, "abriu outro livro em seguida: não abre")
package.loaded["apps/reader/readerui"] = { instance = nil }
lib:setSetting("open_on_resume", true)
lib:onResume(); run()
T.eq(opens, 2, "acordou na biblioteca: abre")
lib.standby_screen = {}
lib:onResume(); run()
T.eq(opens, 2, "já aberta: não abre outra")
lib.standby_screen = nil
package.loaded["apps/reader/readerui"] = { instance = { document = {} } }
lib:onResume(); run()
T.eq(opens, 2, "acordou lendo: volta para o livro")
-- com o SimpleUI: nunca abre por cima dele
package.loaded["apps/reader/readerui"] = { instance = nil }
package.loaded["features/sui_quickactions"] = { register = function() end }
T.ok(require("repouso_simpleui").present(), "SimpleUI detectado")
lib:onCloseDocument(); run()
lib:onResume(); run()
T.eq(opens, 2, "com o SimpleUI: não abre por cima da tela dele")
package.loaded["features/sui_quickactions"] = nil
for name, mod in pairs(sui_saved) do package.loaded[name] = mod end
package.loaded["apps/reader/readerui"] = nil
UI.scheduleIn = orig_sched2
lib.showStandby = orig_standby
lib:setSetting("open_on_close", nil); lib:setSetting("open_on_resume", nil)

T.suite("proteção de tela só fora da leitura")
local SS = require("ui/screensaver")
local shown2 = {}
local orig_ui_show = UI.show
UI.show = function(_, w) if w.widget then table.insert(shown2, "REPOUSO") end end
local inner_calls = 0
local base = function() inner_calls = inner_calls + 1 end
SS.show = base
Main._wrapper = nil
Main.patchScreensaver()
lib.ui.document = { file = "/x.epub" }
lib:setSetting("screensaver_not_reading", true)
SS:show()
T.ok(inner_calls == 1 and #shown2 == 0, "livro aberto: proteção do KOReader")
T.ok(Main.diag.last_result:find("só fora da leitura", 1, true), "diagnóstico explica")
lib.ui.document = nil
SS:show()
T.eq(#shown2, 1, "sem livro: tela do Repouso")
lib:setSetting("screensaver_not_reading", nil)
UI.show = orig_ui_show
os.execute("rm -rf '" .. dir2 .. "'")
