-- 5.1: saving news to read later (Markdown note, for Obsidian),
-- battery window and the "highlight of the day" sleep screen.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local UIManager = require("ui/uimanager")
local Main = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local Saved = require("repouso_saved")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local function names(pop)
    local out = {}
    for _, b in ipairs(Popup.allActions(pop.buttons)) do out[b.text] = b end -- 7.3: those in More… too
    return out
end

T.suite("5.1: nome do arquivo da nota")
local t0 = os.time{ year = 2026, month = 3, day = 4, hour = 12 }
T.eq(Saved.fileName({ title = 'Chuva: "alerta" / 3 cidades?', time = t0 }), "2026-03-04 Chuva alerta 3 cidades.md", "tira caracteres proibidos")
local long = Saved.fileName({ title = string.rep("ação ", 40), time = t0 })
T.ok(#long <= 11 + Saved.NAME_MAX + 3, "título longo é encurtado")
local function validUtf8(str)
    local i = 1
    while i <= #str do
        local c = str:byte(i)
        local n = c < 0x80 and 0 or c >= 0xF0 and 3 or c >= 0xE0 and 2 or c >= 0xC2 and 1 or -1
        if n < 0 then return false end
        for j = 1, n do local d = str:byte(i + j); if not d or d < 0x80 or d >= 0xC0 then return false end end
        i = i + n + 1
    end
    return true
end
T.ok(validUtf8(long), "sem cortar um caractere ao meio")
local cut = Saved.fileName({ title = "a" .. string.rep("é", 60), time = t0 })
T.ok(validUtf8(cut), "corte no meio de um é: recua um byte")
T.eq(Saved.fileName({ title = "...", time = t0 }), "2026-03-04 Notícia.md", "título vazio: Notícia")

T.suite("5.1: a nota em Markdown")
local it = { key = "k1", title = 'Título com "aspas"', feed = "Jornal", link = "https://n.example/a b)", time = t0 }
local md = Saved.markdown(it, "Primeiro parágrafo.\n\nSegundo parágrafo.", true, t0 + 60)
T.ok(md:find('^%-%-%-\ntitle: "Título com \\"aspas\\""\n'), "propriedades com o título escapado")
T.ok(md:find('\nsource: "Jornal"\n', 1, true) and md:find("\npublished: 2026-03-04T12:00\n", 1, true), "fonte e data")
T.ok(md:find("\ntags:\n  - noticia\n---\n", 1, true), "etiqueta noticia")
T.ok(md:find("\n# Título com \"aspas\"\n\nPrimeiro parágrafo.\n\nSegundo parágrafo.\n", 1, true), "título e parágrafos")
T.ok(md:find("[Notícia original](https://n.example/a%20b%29)", 1, true), "link sem quebrar o Markdown")
local body, title, full = Saved.bodyOf(md)
T.eq(body, "Primeiro parágrafo.\nSegundo parágrafo.", "lê de volta só o texto")
T.eq(title, 'Título com "aspas"', "e o título")
T.eq(full, true, "completo")
local _, _, f2 = Saved.bodyOf(Saved.markdown(it, "Resumo.", false, t0))
T.eq(f2, false, "só o resumo fica marcado")

T.suite("5.1: salvar, listar e apagar")
local dir = TESTDIR .. "/cofre/Notícias"
plug:setSetting("news_save_dir", dir .. "/")
T.eq(Saved.dir(plug), dir, "pasta escolhida (sem a barra do fim)")
T.ok(not Saved.isSaved(plug, it), "ainda não salva")
local path = Saved.save(plug, it, "Texto.", true, t0)
T.ok(path and lfs.attributes(path, "mode") == "file", "cria a pasta e grava a nota")
T.ok(not lfs.attributes(path .. ".tmp", "mode"), "sem arquivo temporário sobrando")
T.ok(Saved.isSaved(plug, it), "agora salva")
T.eq(Saved.save(plug, it, "Texto novo.", true, t0), path, "salvar de novo regrava a mesma nota")
local twin = { key = "k2", title = it.title, time = t0, feed = "Outro" }
local p2 = Saved.save(plug, twin, "Outra.", true, t0)
T.ok(p2 and p2 ~= path and p2:find("(2).md", 1, true), "mesmo título no mesmo dia: não sobrescreve")
local list = Saved.list(plug)
T.eq(#list, 2, "duas na lista")
T.eq(list[1].key, "k2", "a mais recente primeiro")
os.remove(p2)
T.eq(#Saved.list(plug), 1, "nota apagada por fora sai da lista")
T.eq(select(1, Saved.read(Saved.list(plug)[1])), "Texto novo.", "lê a nota")
T.eq(Saved.save(plug, { key = "x" }, "a", true), nil, "sem título: não grava")
local kept = Saved.list(plug)[1]
os.remove(kept.path)
os.execute("rm -rf '" .. dir .. "'")
local again = Saved.save(plug, { key = kept.key, title = "De novo", time = t0 }, "x", true, t0)
T.ok(again and lfs.attributes(again, "mode") == "file", "nota e pasta apagadas por fora: salva de novo")

T.suite("5.1: botões")
S.shown = {}
local pop = Panels.showNewsText(plug, { key = "k3", title = "Nova", feed = "F", link = "https://n/3", time = t0 }, "Corpo.", true)
local nb = names(pop)
T.ok(nb["Salvar"] and nb["Salvar"].enabled ~= false, "Salvar na janela da notícia")
S.shown = {}
plug:setSetting("news_save_comment", true) -- 7.29: off initially
nb["Salvar"].callback(pop)
plug:setSetting("news_save_comment", nil)
local cdlg = S.shown[#S.shown]
T.ok(cdlg and cdlg.title == "Salvar notícia", "5.3: pede um comentário")
cdlg.input = "Ler com calma"
for _, row in ipairs(cdlg.buttons) do for _, b in ipairs(row) do if b.text == "Salvar" then b.callback() end end end
nb = names(pop)
T.ok(nb["Salva ✓"] and nb["Salva ✓"].enabled == false, "vira Salva ✓")
T.ok(Saved.isSaved(plug, { key = "k3" }), "gravou")
local reopened = Panels.showNewsText(plug, { key = "k3", title = "Nova", time = t0 }, "Corpo.", true)
T.ok(names(reopened)["Salva ✓"], "reaberta: já aparece salva")
local np = names(Panels.showNews(plug))
T.ok(np["Salvas"], "Notícias: botão Salvas")
local sp = Panels.showSaved(plug)
T.eq(sp.subtitle, "2 notas", "lista das salvas")
local e = Saved.list(plug)[1]
local rp = Panels.showSavedItem(plug, e)
local rb = names(rp)
T.ok(rb["‹ Salvas"] and rb["Apagar…"], "lendo uma salva: ‹ Salvas e Apagar… (7.3: no Mais…)")
T.ok(not rb["Salvar"] and not rb["‹ Notícias"], "sem Salvar nem a navegação das notícias")
S.shown = {}
rb["Apagar…"].callback(rp)
local box = S.shown[#S.shown]
T.ok(box and box.ok_callback, "pede confirmação")
if box and box.ok_callback then box.ok_callback() end
T.eq(#Saved.list(plug), 1, "apagou só aquela")
T.ok(not lfs.attributes(e.path, "mode"), "e o arquivo")
local empty_dir = TESTDIR .. "/vazia"
plug:setSetting("news_save_dir", empty_dir)
plug:setSetting("news_saved", nil)
T.eq(Panels.showSaved(plug).subtitle, "0 notas", "lista vazia não quebra")
local miss = Panels.showSavedItem(plug, { key = "z", path = empty_dir .. "/nao.md", title = "x" })
T.ok(miss and miss.title == "Notícias salvas", "nota sumida: avisa e volta à lista")
plug:setSetting("news_save_dir", nil)
T.eq(Saved.dir(plug), Saved.defaultDir(), "padrão: repouso/salvas")

T.suite("5.1: janela da bateria (texto)")
local H = 3600
local now = os.time{ year = 2026, month = 3, day = 6, hour = 20 }
local log = { { now - 48 * H, 90 }, { now - 30 * H, 84 }, { now - 24 * H, 80 }, { now, 70 } }
local function join(lines) local t = {}; for _, l in ipairs(lines) do t[#t + 1] = l.text end; return table.concat(t, "\n") end
local r = join(Main.batteryReport(log, 70, false, { secs = 2 * H + 30 * 60, drop = 5 }, "Economia: x", now))
T.ok(r:find("Bateria 70% · fora da tomada", 1, true), "nível e tomada")
T.ok(r:find("Dura ainda cerca de 7 dias.", 1, true), "previsão: 20% em 2 dias → 7 dias")
T.ok(r:find("10.0% por dia (de 90% para 70% em 2.0 dias)", 1, true), "ritmo desde a recarga")
T.ok(r:find("Painel aberto: 2 h 30 min, 5% (2.0% por hora)", 1, true), "consumo do painel")
T.ok(r:find("Economia: x", 1, true), "estado da economia")
T.ok(r:find("Por dia: 04/03: 90% · 05/03: 80% · 06/03: 70%", 1, true), "nível de cada dia")
local r2 = join(Main.batteryReport({ { now, 70 } }, 70, false, nil, nil, now))
T.ok(r2:find("Ainda sem dados", 1, true), "pouco dado: explica")
T.ok(r2:find("O gasto por uso aparece depois de 10 minutos fora da tomada.", 1, true), "painel ainda sem medida")
T.ok(not r2:find("Por dia", 1, true), "um dia só: sem a linha por dia")
local r3 = join(Main.batteryReport(log, 70, true, nil, nil, now))
T.ok(r3:find("na tomada", 1, true) and r3:find("Carregando", 1, true) and not r3:find("Dura ainda", 1, true), "na tomada: sem previsão")
T.ok(#Main.batteryReport(nil, nil, false, "x", nil, now) >= 2, "dados estranhos não quebram")

T.suite("5.1: consumo do painel")
S.battery, S.charging = 80, false
plug:setSetting("battery_panel", nil)
plug:panelBattery("open", 1000)
S.battery = 78
plug:panelBattery("close", 1000 + 3600)
local acc = plug:getSetting("battery_panel")
T.ok(acc and acc.secs == 3600 and acc.drop == 2 and acc.n == 1, "soma 1 h e 2%")
plug:panelBattery("open", 5000); plug:panelBattery("close", 5030)
T.eq(plug:getSetting("battery_panel").n, 1, "menos de 1 min: não conta")
plug:panelBattery("open", 6000); S.charging = true; plug:panelBattery("close", 9000)
T.eq(plug:getSetting("battery_panel").n, 1, "ligou na tomada no meio: não conta")
S.charging = false
plug:panelBattery("close", 9999)
T.eq(plug:getSetting("battery_panel").n, 1, "fechar sem ter aberto: nada")
plug:panelBattery("open", 10000); S.battery = 90; plug:panelBattery("close", 13600)
T.eq(plug:getSetting("battery_panel").n, 1, "bateria subiu: não conta")
-- locked with the panel open: time asleep does not count
S.battery = 78
plug:panelBattery("open", os.time() - 600)
S.battery = 77
plug:onSuspend()
T.eq(plug:getSetting("battery_panel").n, 1, "7.0.7: no bloqueio, nada gravado")
T.ok(Main._battery_save ~= nil, "a medida fica para depois")
Main._battery_save()
Main._battery_save = nil
acc = plug:getSetting("battery_panel") -- 7.34.2: the battery rose above: the measure started over
T.ok(acc.n == 1 and acc.drop == 1 and acc.secs >= 600 and acc.secs < 700, "bloquear fecha a medida (gravada ao acordar)")
T.ok(not Main._panel_open, "e não fica aberta durante o sono")
Main._suspended = nil
S.charging = true
plug:recordBattery(20000)
T.eq(plug:getSetting("battery_panel"), nil, "recarregou: zera")
S.charging, S.battery = nil, nil
local bp = Panels.showBattery(plug)
T.ok(bp and #bp.pages >= 1 and bp.title == "Bateria", "janela abre")
local DS = require("repouso_screen")
local scr = DS:new{ plugin = plug, mode = "standby" }
UIManager:show(scr)
T.ok(Main._panel_open ~= nil, "abrir o painel começa a medida")
UIManager:close(scr)
T.ok(Main._panel_open == nil, "fechar termina")
local prev = DS:new{ plugin = plug, mode = "screensaver", static = true }
UIManager:show(prev); UIManager:close(prev)
T.ok(Main._panel_open == nil, "tela de descanso não conta como painel")

T.suite("5.1: tela de descanso grifo do dia")
local View = require("repouso_view")
local Screen = require("device").screen
local base = { mode = "screensaver", template = "quote", now = os.time(), locked_clock = "lock" }
local function ctxWith(q) local c = {}; for k, v in pairs(base) do c[k] = v end; c.quote = q; return c end
local w, h = Screen:getWidth() - 40, Screen:getHeight() - 60
S.textboxes = {}
local g = View._buildQuoteTemplate(ctxWith({ text = "Curto.", title = "Livro", author = "Autora" }), w, h)
T.ok(g and g:getSize().h <= h, "trecho curto cabe")
local short_size
for _, tb in ipairs(S.textboxes) do if tb.text == "“Curto.”" then short_size = tb.face.size end end
S.textboxes = {}
local long_q = string.rep("Uma frase bem longa do livro, ", 40)
local g2 = View._buildQuoteTemplate(ctxWith({ text = long_q, title = "Livro" }), w, h)
T.ok(g2 and g2:getSize().h <= h, "trecho longo também cabe")
local long_size
for _, tb in ipairs(S.textboxes) do if tb.text and tb.text:find("^“Uma frase") then long_size = tb.face.size end end
T.ok(short_size and long_size and short_size > long_size, "trecho longo: letra menor")
T.eq(View._buildQuoteTemplate(ctxWith(nil), w, h), nil, "sem grifo: nada (cai na mínima)")
local built = View.build(ctxWith(nil))
T.ok(built ~= nil, "tela inteira sem grifo: monta a mínima")
local full2 = View.build(ctxWith({ text = "Grifo.", title = "Livro" }))
T.ok(full2 ~= nil, "tela inteira com grifo")
plug:setSetting("lock_template", "quote")
local Extras = require("repouso_extras")
local real_today = Extras.Highlight.today
local asked = 0
Extras.Highlight.today = function() asked = asked + 1; return { text = "Grifo de teste", title = "Livro" } end
plug:setSetting("show_quote", false)
local okc, c2 = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc, "contexto monta: " .. tostring(not okc and c2 or ""))
T.eq(okc and c2.template, "quote", "modelo no contexto")
T.ok(okc and c2.quote and c2.quote.text == "Grifo de teste", "busca o grifo mesmo com a seção do trecho desligada")
Extras.Highlight.today = real_today
plug:setSetting("lock_template", nil); plug:setSetting("show_quote", nil)
