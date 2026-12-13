-- 5.3: modelo por horário, grifo ajustável, comentário ao salvar e gráfico
-- da bateria.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local Saved = require("repouso_saved")
local Extras = require("repouso_extras")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
local function at(h) return os.time{ year = 2026, month = 6, day = 2, hour = h, min = 30 } end

T.suite("5.3: modelo da tela de descanso por horário")
plug:setSetting("lock_template", "cover")
T.eq(plug:lockTemplate(at(23)), "cover", "desligado: sempre o principal")
plug:setSetting("lock_tpl_evening", "quote")
T.eq(plug:lockTemplate(at(23)), "cover", "escolha por horário só vale ligada")
plug:setSetting("lock_template_by_time", true)
T.eq(plug:lockTemplate(at(23)), "quote", "noite: grifo do dia")
T.eq(plug:lockTemplate(at(18)), "quote", "18 h já é noite")
T.eq(plug:lockTemplate(at(9)), "cover", "manhã sem escolha: o principal")
plug:setSetting("lock_tpl_late", "minimal")
T.eq(plug:lockTemplate(at(3)), "minimal", "madrugada: mínima")
T.eq(plug:lockTemplate(at(5)), "cover", "5 h já é manhã")
plug:setSetting("lock_tpl_morning", "bobagem")
T.eq(plug:lockTemplate(at(9)), "cover", "valor estranho: o principal")
plug:setSetting("lock_template", "bobagem")
T.eq(plug:lockTemplate(at(9)), "full", "principal estranho: completa")
T.eq(Main.lockBand(at(0)).key, "late", "meia-noite: madrugada")
T.ok(plug:usesLockTemplate("quote"), "algum horário usa o grifo")
plug:setSetting("lock_template_by_time", false)
T.ok(not plug:usesLockTemplate("quote"), "desligado: não")
plug:setSetting("lock_template_by_time", true)
local c = plug:buildContext("screensaver")
T.eq(c.template, plug:lockTemplate(c.now), "a tela usa o modelo do horário")
for _, k in ipairs({ "lock_template", "lock_template_by_time", "lock_tpl_evening", "lock_tpl_late", "lock_tpl_morning" }) do plug:setSetting(k, nil) end

T.suite("5.3: grifo do dia ajustável")
local DocSettings = package.loaded["docsettings"]
local real_open, real_from = DocSettings and DocSettings.open, Extras.Highlight.fromDocSettings
package.loaded["docsettings"] = { open = function(_, file) return { file = file } end }
Extras.Highlight.fromDocSettings = function(ds)
    if ds.file == "/a.epub" then return { "a1", "a2", "a3" } end
    if ds.file == "/b.epub" then return { "b1" } end
    return {}
end
local hist = { { file = "/b.epub" }, { file = "/a.epub" } }
local pick = function(list) return list[1] end
local q0 = Extras.Highlight.today(hist, nil, pick, true)
T.eq(q0.text, "b1", "recentes: o primeiro da lista")
local q1 = Extras.Highlight.today(hist, nil, pick, true, { only_file = "/a.epub" })
T.eq(q1.text, "a1", "só o livro atual")
local q2 = Extras.Highlight.today(hist, nil, pick, true, { only_file = "/a.epub", skip = 1 })
T.eq(q2.text, "a2", "outro grifo: o próximo")
local q4 = Extras.Highlight.today(hist, nil, pick, true, { only_file = "/a.epub", skip = 3 })
T.eq(q4.text, "a1", "dá a volta")
local qn = Extras.Highlight.today(hist, nil, pick, true, { only_file = "/vazio.epub" })
T.eq(qn.text, "b1", "livro atual sem grifos: os recentes")
local qc = Extras.Highlight.today(hist, nil, pick, false, { only_file = "/a.epub", skip = 1 })
T.eq(qc.text, "a2", "guardado durante o dia")
local qd = Extras.Highlight.today(hist, nil, pick, false, { only_file = "/a.epub", skip = 2 })
T.eq(qd.text, "a3", "pedir outro não usa o guardado")
plug:setSetting("quote_skip", nil)
local now = os.time()
T.eq(plug:quoteOptions(now).skip, nil, "sem pedido de outro")
T.eq(plug:nextQuote(now), 1, "outro grifo")
T.eq(plug:nextQuote(now), 2, "e mais um")
T.eq(plug:quoteOptions(now).skip, 2, "conta os de hoje")
T.eq(plug:quoteOptions(now + 2 * 86400).skip, nil, "no outro dia volta ao normal")
plug:setSetting("quote_source", "current")
local BA = require("repouso_bookadvisor")
local real_hist = BA.history
BA.history = function() return { { file = "/a.epub" } } end
T.eq(plug:quoteOptions(now).only_file, "/a.epub", "livro atual: o último aberto")
BA.history = real_hist
plug:setSetting("quote_source", nil); plug:setSetting("quote_skip", nil)
-- toque no trecho do painel
local shown_render = 0
plug.standby_screen = { render = function() shown_render = shown_render + 1 end }
plug:runAction({ quote = true })
T.eq(plug:getSetting("quote_skip").n, 1, "toque no trecho: outro grifo")
T.eq(shown_render, 1, "e redesenha o painel")
plug.standby_screen = nil
plug:setSetting("quote_skip", nil)
local View = require("repouso_view")
S.textboxes = {}
local ctx = { mode = "standby", now = now, quote = { text = "Grifo", title = "Livro" }, show_quote = true }
local okb = pcall(View.build, ctx)
T.ok(okb, "painel com trecho monta")
Extras.Highlight.fromDocSettings = real_from
package.loaded["docsettings"] = DocSettings
if DocSettings then DocSettings.open = real_open end
Extras.Highlight.invalidate()

T.suite("5.3: comentário na nota salva")
local it = { key = "c1", title = "Notícia", feed = "F", link = "https://n/c1", time = now }
local md = Saved.markdown(it, "Primeiro.\nSegundo.", true, now, "  Ler de novo.\nCitar na tese.  ")
T.ok(md:find("# Notícia\n\n> [!note] Meu comentário\n> Ler de novo.\n> Citar na tese.\n\nPrimeiro.", 1, true), "destaque do Obsidian abaixo do título")
local body, title, full, comment = Saved.bodyOf(md)
T.eq(body, "Primeiro.\nSegundo.", "o texto lido de volta não leva o comentário")
T.eq(comment, "Ler de novo.\nCitar na tese.", "o comentário volta separado")
T.eq(title, "Notícia", "título")
T.eq(full, true, "completo")
local _, _, _, none = Saved.bodyOf(Saved.markdown(it, "Texto.", true, now, "   "))
T.eq(none, nil, "comentário em branco: nada")
local quoted = Saved.bodyOf(Saved.markdown(it, "> citação no texto\nfim", true, now))
T.eq(quoted, "> citação no texto\nfim", "citação do próprio texto não vira comentário")
local b2, _, _, c2 = Saved.bodyOf(Saved.markdown(it, "> citação logo no começo\nfim", true, now, "Meu"))
T.eq(c2, "Meu", "comentário e citação: o comentário fica só o seu")
T.eq(b2, "> citação logo no começo\nfim", "e a citação continua no texto")
plug:setSetting("news_save_dir", TESTDIR .. "/salvas53")
S.shown = {}
local pop = Panels.showNewsText(plug, it, "Corpo.", true)
local save
for _, b in ipairs(Popup.flatButtons(pop.buttons)) do if b.text == "Salvar" then save = b end end
save.callback(pop)
local dlg = S.shown[#S.shown]
T.eq(dlg.title, "Salvar notícia", "pergunta o comentário")
for _, row in ipairs(dlg.buttons) do for _, b in ipairs(row) do if b.text == "Sem comentário" then b.callback() end end end
T.ok(Saved.isSaved(plug, it), "Sem comentário: salva")
local e = Saved.entry(plug, it)
local _, _, _, c0 = Saved.read(e)
T.eq(c0, nil, "sem comentário na nota")
plug:setSetting("news_save_comment", false)
local it2 = { key = "c2", title = "Outra", time = now }
S.shown = {}
pop = Panels.showNewsText(plug, it2, "Corpo.", true)
for _, b in ipairs(Popup.flatButtons(pop.buttons)) do if b.text == "Salvar" then b.callback(pop) end end
T.ok(Saved.isSaved(plug, it2), "pedido desligado: salva direto")
plug:setSetting("news_save_comment", nil)
Saved.save(plug, { key = "c3", title = "Com", time = now }, "Texto da nota.", true, now, "Meu ponto")
local rp = Panels.showSavedItem(plug, Saved.entry(plug, { key = "c3" }))
local joined = {}
for _, tb in ipairs(S.textboxes) do if tb.text then joined[#joined + 1] = tb.text end end
T.ok(rp and table.concat(joined, "\n"):find("Seu comentário: Meu ponto", 1, true), "ao reler, o comentário aparece")
plug:setSetting("news_save_dir", nil); plug:setSetting("news_saved", nil)

T.suite("5.3: gráfico e sugestão na janela da bateria")
local H = 3600
local t = os.time{ year = 2026, month = 3, day = 6, hour = 20 }
local log = { { t - 72 * H, 95 }, { t - 48 * H, 85 }, { t - 24 * H, 70 }, { t, 12 } }
local daily = Main.batteryDaily(log, 7)
T.eq(#daily, 4, "um ponto por dia")
T.eq(daily[4].cap, 12, "o último nível do dia")
T.eq(#Main.batteryDaily(log, 2), 2, "só os últimos dias")
T.eq(#Main.batteryDaily({ "x", { "a" } }, 7), 0, "dados estranhos: vazio")
local function texts(r) local o = {}; for _, l in ipairs(r) do o[#o + 1] = l.text end; return table.concat(o, "\n") end
local heavy = { secs = 2 * H, drop = 8 }
local r = Main.batteryReport(log, 12, false, heavy, nil, false)
T.ok(texts(r):find("ligue a economia", 1, true), "painel gastando 4%/h: sugere a economia")
T.ok(not texts(Main.batteryReport(log, 12, false, heavy, nil, true)):find("ligue a economia", 1, true), "economia já ligada: não sugere")
T.ok(not texts(Main.batteryReport(log, 12, false, { secs = 2 * H, drop = 2 }, nil, false)):find("ligue a economia", 1, true), "1%/h: não sugere")
local has_daily
for _, l in ipairs(r) do if l.daily then has_daily = l end end
T.ok(has_daily and #has_daily.daily == 4, "linha com os dias para o gráfico")
S.textboxes = {}
local chart = Panels.batteryBars(400, { bg = 0xFF, text = 0, muted = 0x55, line = 0x55 }, daily)
T.ok(chart and chart:getSize().h > 0 and chart:getSize().w <= 400, "gráfico cabe na largura")
plug:setSetting("battery_log", log)
local bp = Panels.showBattery(plug)
T.ok(bp and #bp.pages >= 1, "janela abre com o gráfico")
plug:setSetting("battery_log", nil)
