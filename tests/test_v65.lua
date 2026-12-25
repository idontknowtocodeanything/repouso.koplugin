-- 6.5: "From your plugins" (Page Scrubber, Obsidian, saved), short notices
-- and safe Markdown in saved notes.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function texts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local function writeFile(path, data)
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end

local Plugins = require("repouso_plugins")
local now = os.time{ year = 2026, month = 12, day = 14, hour = 9, min = 30 }

T.suite("6.5: Page Scrubber: modo Estudo")
local function settings(t)
    return { readSetting = function(_, k) return t[k] end, isTrue = function(_, k) return t[k] == true end }
end
T.ok(not Plugins.studyActive("/b/x.epub", settings({})), "desligado de início")
T.ok(Plugins.studyActive("/b/x.epub", settings({ page_scrubber_review_mode = "all" })), "em todos os livros")
T.ok(Plugins.studyActive("/b/x.epub", settings({ page_scrubber_review_enabled = true })), "ajuste antigo")
local fs = settings({ page_scrubber_review_mode = "folder", page_scrubber_review_folder = "/livros/estudo/" })
T.ok(Plugins.studyActive("/livros/estudo/a/x.epub", fs), "na pasta escolhida (e subpastas)")
T.ok(not Plugins.studyActive("/livros/estudos/x.epub", fs), "pasta de nome parecido não conta")

T.suite("6.5: Page Scrubber: cartões para revisar")
local id = function(s) return "#" .. s end
local anns = {
    { pos0 = "/a", pos1 = "/b", text = "um", datetime = "2026-12-01", drawer = "lighten" },
    { pos0 = "/c", pos1 = "/d", text = "dois", datetime = "2026-12-02", drawer = "lighten" },
    { pos0 = "/e", pos1 = "/f", text = "três", datetime = "2026-12-03", drawer = "lighten" },
    { page = "/g", datetime = "2026-12-04" }, -- page bookmark: not a card
    { page = { page = 3, x = 1, y = 2 }, note = "nota", datetime = "2026-12-05" }, -- PDF, with note
}
T.eq(Plugins.cardSignature(anns[1]), "/a|/b|um|2026-12-01", "mesma assinatura do Page Scrubber")
T.eq(Plugins.cardSignature(anns[5]), "3:1.0:2.0|||2026-12-05", "posição de PDF como texto estável")
local cards = {
    [id(Plugins.cardSignature(anns[1]))] = { next_review = now + 86400 }, -- reviewed, back tomorrow
    [id(Plugins.cardSignature(anns[2]))] = { next_review = now - 60 },    -- expired
}
local due, total = Plugins.dueCount(anns, cards, now, id)
T.eq(total, 4, "grifos e notas viram cartões; marcadores não")
T.eq(due, 3, "vencidos e nunca estudados")
T.eq(select(1, Plugins.dueCount(nil, nil, now, id)), 0, "sem grifos: zero")

-- the real book: highlights in .sdr and the Page Scrubber file beside it
local book = TESTDIR .. "/estudo.epub"
writeFile(book, "x")
S.sidecars[book] = { annotations = anns }
lfs.mkdir(TESTDIR .. "/estudo.sdr")
writeFile(TESTDIR .. "/estudo.sdr/srs_review_data.lua", "return { cards = { [\"" .. id(Plugins.cardSignature(anns[1]))
    .. "\"] = { next_review = " .. (now + 86400) .. " } } }")
package.loaded["ffi/sha2"] = { md5 = id }
S.settings.page_scrubber_review_mode = "all"
local st = Plugins.study({ file = book, title = "Livro de estudo" }, now)
T.ok(st and st.due == 3 and st.total == 4, "lê os grifos e o arquivo do Page Scrubber")
S.settings.page_scrubber_review_mode = nil
T.eq(Plugins.study({ file = book }, now), nil, "modo Estudo desligado: nada")

T.suite("6.5: Obsidian: nome da nota do dia")
T.eq(Plugins.momentFormat("YYYY-MM-DD", now), "2026-12-14", "padrão")
T.eq(Plugins.momentFormat("DD-MM-YY", now), "14-12-26", "dia, mês, ano curto")
T.eq(Plugins.momentFormat("YYYY/MM/[Diário] D", now), "2026/12/Diário 14", "subpastas e texto entre colchetes")
T.eq(Plugins.momentFormat("dddd, D [de] MMMM", now), "segunda-feira, 14 de dezembro", "dia da semana e mês por extenso")
T.eq(Plugins.momentFormat(nil, now), "2026-12-14", "sem formato: o padrão")

T.suite("6.5: Obsidian: tarefas")
local md = table.concat({
    "# 2026-12-14", "",
    "- [ ] Ligar para o banco",
    "- [x] Pagar a luz",
    "  - [ ] Comprar pão 📅 2026-12-14",
    "* [/] Revisar o [[Capítulo 3|capítulo]]",
    "- [-] Cancelada",
    "1. [ ] Ler [[Notas de leitura]] ⏫",
    "- [X] Feita também",
    "- nada", "texto - [ ] no meio",
}, "\n")
local tk = Plugins.parseTasks(md)
T.eq(#tk.open, 4, "abertas: [ ], [/] e numeradas")
T.eq(tk.done, 2, "feitas: [x] e [X]")
T.eq(tk.open[2], "Comprar pão", "sem a data do plugin Tasks")
T.eq(tk.open[3], "Revisar o capítulo", "link com apelido vira o apelido")
T.eq(tk.open[4], "Ler Notas de leitura", "link vira o nome; prioridade sai")
T.eq(Plugins.parseTasks("Café – manhã\n- [ ] Ir à feira – cedo").open[1], "Ir à feira – cedo", "travessão e acentos intactos")

local vault = TESTDIR .. "/cofre"
lfs.mkdir(vault)
T.eq(Plugins.daily(nil, now), nil, "sem cofre: nada")
local dn = Plugins.daily(vault, now)
T.ok(dn and dn.missing, "sem a nota de hoje: avisa")
writeFile(vault .. "/2026-12-14.md", md)
dn = Plugins.daily(vault, now)
T.ok(dn and not dn.missing and #dn.open == 4 and dn.name == "2026-12-14", "a nota na raiz do cofre")
lfs.mkdir(vault .. "/.obsidian")
lfs.mkdir(vault .. "/Diário")
writeFile(vault .. "/.obsidian/daily-notes.json", '{"folder":"Diário","format":"DD-MM-YYYY","template":""}')
T.eq(Plugins.dailyPath(vault, now), vault .. "/Diário/14-12-2026.md", "pasta e formato das Notas diárias")
writeFile(vault .. "/Diário/14-12-2026.md", "- [ ] Só esta\n")
dn = Plugins.daily(vault, now)
T.ok(dn and #dn.open == 1 and dn.open[1] == "Só esta", "lê a nota no lugar configurado")

T.suite("6.5: linha do painel")
T.eq(Plugins.line({}), nil, "nada: sem linha")
T.eq(Plugins.line({ study = { due = 4 }, daily = { open = { "a", "b", "c" } }, saved = 2 }),
    "Revisar 4 grifos · Nota do dia: 3 tarefas · 2 salvas para ler", "as três partes")
T.eq(Plugins.line({ study = { due = 1 }, daily = { open = {} }, saved = 1 }), "Revisar 1 grifo · 1 salva para ler",
    "singular; nota do dia sem tarefas fica de fora")

T.suite("6.5: resumo guardado por alguns minutos")
-- 6.6: only with Page Scrubber installed (the plugin folder exists)
lfs.mkdir(TESTDIR .. "/plugins")
lfs.mkdir(TESTDIR .. "/plugins/page_scrubber.koplugin")
Plugins.DIRS = { TESTDIR .. "/plugins" }
plug:setSetting("obsidian_vault", vault)
S.settings.page_scrubber_review_mode = "all"
Plugins.invalidate()
local sum = Plugins.summary(plug, { file = book, title = "Livro de estudo" }, now)
T.ok(sum.study and sum.study.due == 3 and sum.daily and #sum.daily.open == 1, "estudo e nota do dia")
writeFile(vault .. "/Diário/14-12-2026.md", "- [ ] Uma\n- [ ] Duas\n")
T.eq(#Plugins.summary(plug, { file = book }, now + 60).daily.open, 1, "um minuto depois: o mesmo (não relê)")
T.eq(#Plugins.summary(plug, { file = book }, now + Plugins.TTL + 1).daily.open, 2, "depois do intervalo: relê")
S.settings.page_scrubber_review_mode = nil

T.suite("6.5: no painel, nunca no bloqueio")
local function base(extra)
    local ctx = { mode = "standby", now = now, events = {}, books = {}, show_battery = true }
    for k, v in pairs(extra or {}) do ctx[k] = v end
    return ctx
end
local pw = texts(V.build(base({ plugins_line = "Revisar 4 grifos · 2 salvas para ler" })))
T.ok(pw:find("Revisar 4 grifos · 2 salvas para ler ›", 1, true), "a linha discreta no painel")
Plugins.invalidate()
local okc, sctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and sctx.plugins_line == nil, "o bloqueio não lê nada dos plugins")
local okp, pctx = pcall(plug.buildContext, plug, "standby")
T.ok(okp and pctx and (pctx.plugins_line == nil or type(pctx.plugins_line) == "string"), "o painel monta com ou sem a linha")
plug:setSetting("hide_on_panel", { plugins = true })
okp, pctx = pcall(plug.buildContext, plug, "standby")
T.ok(okp and pctx.plugins_line == nil, "desmarcada na lista do painel: some")
plug:setSetting("hide_on_panel", nil)

T.suite("6.5: janela Dos seus plugins")
local Panels = require("repouso_panels")
-- the window uses the device time: "today's" note is that of the real clock
writeFile(Plugins.dailyPath(vault, os.time()), "- [ ] Uma\n- [ ] Duas\n")
local pop = Panels.showPlugins(plug)
local pt = texts(pop)
T.ok(pt:find("Dos seus plugins", 1, true) and pt:find("NOTA DO DIA · OBSIDIAN", 1, true), "monta com as seções")
T.ok(pt:find("Uma", 1, true) and pt:find("Duas", 1, true), "as tarefas abertas da nota de hoje")
pop:onClose()
plug:setSetting("obsidian_vault", nil)
local pop2 = Panels.showPlugins(plug)
-- 6.6: without a vault, the Obsidian section disappears (only what is in use shows)
T.ok(not texts(pop2):find("NOTA DO DIA", 1, true), "sem cofre: sem a seção do Obsidian")
pop2:onClose()
local saved_dirs = Plugins.DIRS
Plugins.DIRS = { TESTDIR .. "/nenhum" }
pop2 = Panels.showPlugins(plug)
T.ok(texts(pop2):find("Cofre do Obsidian", 1, true), "nada instalado nem cofre: explica onde escolher")
pop2:onClose()
Plugins.DIRS = saved_dirs
local act = false
local real = Panels.showPlugins
Panels.showPlugins = function() act = true end
plug:runAction({ plugins = true })
Panels.showPlugins = real
T.ok(act, "o toque na linha abre a janela")
package.loaded["ffi/sha2"] = nil

T.suite("6.5: notas salvas: Markdown seguro no Obsidian")
local Saved = require("repouso_saved")
local body = table.concat({ "# Não é título", "> nem citação", "- nem lista", "1. nem lista numerada",
    "Veja [[isto]] e %%aquilo%%", "Texto normal com - no meio" }, "\n")
local mdn = Saved.markdown({ title = "Manchete", link = "https://ex.com/a" }, body, true, now)
T.ok(mdn:find("\n\\# Não é título\n", 1, true), "# escapado")
T.ok(mdn:find("\n\\> nem citação\n", 1, true), "> escapado")
T.ok(mdn:find("\n\\- nem lista\n", 1, true), "- escapado")
T.ok(mdn:find("\n1\\. nem lista numerada\n", 1, true), "1. escapado")
T.ok(mdn:find("Veja \\[\\[isto]] e \\%\\%aquilo\\%\\%", 1, true), "[[ e %% escapados")
T.ok(mdn:find("\nTexto normal com - no meio\n", 1, true), "texto comum intacto")
local back, title = Saved.bodyOf(mdn)
T.eq(title, "Manchete", "o título continua o da nota")
T.eq(back, body, "ao reler no Kindle, o texto volta igual")

T.suite("6.5: avisos curtos")
local Popup = require("repouso_popup")
local shown = {}
local UIM = require("ui/uimanager")
local show0 = UIM.show
UIM.show = function(_, w) shown[#shown + 1] = w end
package.loaded["ui/widget/notification"] = { new = function(_, o) o.toast = true; return o end }
T.eq(Popup.brief("Salva em salvas"), "toast", "curto: aviso que some sozinho")
T.ok(shown[1] and shown[1].text == "Salva em salvas" and shown[1].toast, "sempre visível (não depende das preferências)")
T.ok(shown[1].modal, "7.24: por cima da janela aberta")
T.ok(shown[1].timeout >= 3, "7.24: com tempo de ler")
T.eq(Popup.brief(string.rep("á", 45)), "info", "longo: a janela de sempre")
T.eq(Popup.brief("duas\nlinhas"), "info", "com quebra de linha: a janela de sempre")
package.loaded["ui/widget/notification"] = { }
T.eq(Popup.brief("curto"), "info", "KOReader sem Notification: a janela de sempre")
package.loaded["ui/widget/notification"] = nil

T.suite("7.24: o que abre sobre uma janela fica por cima dela")
-- KOReader reads these fields in every window: an equal name in the plugin changes its behavior
for _, name in ipairs({ "toast", "invisible", "dithered", "stop_events_propagation", "disable_double_tap",
    "tap_interval_override", "is_always_active", "active_widgets", "honor_silent_mode" }) do
    T.eq(rawget(Popup, name), nil, "a janela não tem o campo " .. name)
end
shown = {}
require("repouso_undo").show(setmetatable({ isDarkRender = function() return false end }, { __index = {} }), "Feita: Ler", function() end)
T.ok(shown[1] and shown[1].name == "repouso_undo" and shown[1].modal, "a faixa Desfazer")
shown[1]:finish()
shown = {}
pcall(require("repouso_panels").saveCommentDialog, function() end)
T.ok(shown[1] and shown[1].modal, "a caixa de comentário da notícia")
UIM.show = show0

T.suite("6.5: forma curta da linha")
T.eq(Plugins.line({ study = { due = 4 }, daily = { open = { "a", "b", "c" } }, saved = 3 }, true), "4 grifos · 3 tarefas · 3 salvas", "curta")
T.eq(Plugins.line({}, true), nil, "nada: sem linha")
local narrow = texts(V.build(base({ plugins_line = string.rep("Revisar 4 grifos · Nota do dia: 3 tarefas · ", 6),
    plugins_short = "4 grifos · 3 tarefas · 3 salvas" })))
T.ok(narrow:find("4 grifos · 3 tarefas · 3 salvas ›", 1, true), "não cabe: a forma curta inteira")
