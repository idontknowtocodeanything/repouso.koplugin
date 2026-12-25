-- 7.29: menos toques: + Nota numa tela só, notícia guardada direto, um botão
-- Buscar, a receita que chegou abre dali, Tarefas sem repetir as abas, e os
-- botões Anotações (Ink Away) e Calendário (Estatísticas).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local sent = {}
local real_event = package.loaded["ui/event"]
package.loaded["ui/event"] = { new = function(_, n) return { name = n } end }
local ui = { menu = { registerToMainMenu = function() end },
    handleEvent = function(_, e) sent[#sent + 1] = e.handler or e.name or e[1] end }
local plug = Dashboard:new{ ui = ui }
local Panels, Popup, UIManager = require("repouso_panels"), require("repouso_popup"), require("ui/uimanager")
local VN, Draft, Plugins = require("repouso_vaultnotes"), require("repouso_notedraft"), require("repouso_plugins")
local KEYS = { "ics_dir", "notes_space", "obsidian_vault", "panel_pages", "news_save_comment", "mindwtr_url", "mindwtr_user" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7290uso"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/cofre/Projetos'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")
local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function names(pop)
    local out = {}
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do out[#out + 1] = b.text end
    return table.concat(out, "|")
end
local function press(pop, name)
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do
        if b.text == name then return b.callback(pop) or true end
    end
    T.ok(false, "sem o botão " .. name .. " em " .. names(pop))
end
local function count(dir)
    local n = 0
    for f in require("libs/libkoreader-lfs").dir(dir) do if f:match("%.md$") then n = n + 1 end end
    return n
end

T.suite("7.29: a 1ª linha vira o título")
local dir = root .. "/cofre"
local rel = VN.createFrom(dir, "Compras\nleite\npão")
T.eq(rel, "Compras.md", "o nome")
local s = read(dir .. "/" .. rel)
T.ok(s:find("\n# Compras\n\nleite\npão\n$") and s:find("^%-%-%-\ncriada"), "título, texto e propriedades: " .. s)
T.eq(VN.createFrom(dir, "Compras\noutra"), "Compras 2.md", "nome repetido ganha número")
T.eq(VN.createFrom(dir, "\n\n# Plano\r\nx"), "Plano.md", "linhas vazias e # do Markdown")
T.ok(select(2, read(dir .. "/Plano.md"):gsub("Plano", "")) == 1, "o título uma vez")
rel = VN.createFrom(dir, 'Feira: "lista" 1/2?')
T.eq(rel, "Feira lista 1 2.md", "sem o que o cartão não aceita")
s = read(dir .. "/" .. rel)
T.ok(s:find('# Feira: "lista" 1/2?', 1, true), "o título na nota fica como foi digitado")
T.ok(not Panels.untitled(VN.body(s), rel):find("Feira", 1, true), "e não se repete na janela")
local long = ("ideia para a oficina de março "):rep(6)
rel = VN.createFrom(dir, long)
T.ok(#rel <= 83 and rel:find("oficina") and not rel:find("%s%.md$"), "comprida: cortada em palavra inteira: " .. rel)
T.ok(read(dir .. "/" .. rel):find(long:gsub("%s+$", ""), 1, true), "e inteira no texto")
rel = VN.createFrom(dir, "- [ ] ligar para Lia\n- [ ] pagar")
T.eq(rel, "ligar para Lia.md", "item de lista: o nome sem a caixa")
T.ok(read(dir .. "/" .. rel):find("\n- [ ] ligar para Lia\n- [ ] pagar\n", 1, true), "a lista inteira")
T.ok(VN.createFrom(dir, "???\nx"):find("^Anotação "), "só sinais: a data")
T.ok(VN.createFrom(dir, "../../fora"):find("^fora") ~= nil or not VN.createFrom(dir, "../../fora"):find("/"), "não sai da pasta")
local ok = VN.createFrom(dir, ("é"):rep(200))
T.ok(ok and #ok <= 83, "uma palavra enorme também cabe")

T.suite("7.29: + Nota numa tela só")
local lc = VN.scope(plug).dir
local n0 = pcall(count, lc) and count(lc) or 0
local function amount() return pcall(count, lc) and count(lc) or 0 end
local backs = 0
local function back() backs = backs + 1 end
local dlg, watch = Panels.noteNew(plug, nil, back)
T.ok(dlg.fullscreen and dlg.allow_newline, "tela inteira")
T.eq(amount(), n0, "abrir não cria nada")
dlg.input = "Ideia\ncorpo"
T.ok(watch.flush(), "o rascunho vale antes de a nota existir")
T.eq(amount(), n0, "e ainda não há nota")
plug._suspended = true
dlg.input = "Ideia\ncorpo maior"
dlg.edited_callback()
plug._suspended = nil
dlg.buttons[2][1].callback()
T.eq(backs, 1, "Fechar volta à janela de onde veio")
T.eq(amount(), n0, "Fechar não cria a nota")
dlg = Panels.noteNew(plug, nil, back)
T.eq(dlg.input, "Ideia\ncorpo maior", "o que foi digitado volta")
T.ok(dlg.description, "com o aviso do rascunho")
local real_confirm, asked = Popup.confirm, nil
Popup.confirm = function(o) asked = o; return {} end
dlg.buttons[2][2].callback()
T.ok(asked and backs == 1, "Descartar pergunta antes")
local UIM = require("ui/uimanager")
local real_in_ = UIM.scheduleIn
UIM.scheduleIn = function(_, _, f) f() end
asked.ok_callback()
UIM.scheduleIn = real_in_
Popup.confirm = real_confirm
T.eq(amount(), n0, "Descartar não deixa nada")
T.eq(Draft.load(Draft.key("new", lc .. "/")), nil, "nem o rascunho")
dlg = Panels.noteNew(plug, nil, back)
T.eq(dlg.input, "", "a próxima começa vazia")
dlg.buttons[2][3].callback()
T.eq(amount(), n0, "Salvar sem texto não cria nada")
local real_write = VN.writeFile
dlg = Panels.noteNew(plug, nil, back)
dlg.input = "Sem lugar"
VN.writeFile = function() return nil, "cheio" end
local before = backs
dlg.buttons[2][3].callback()
VN.writeFile = real_write
T.eq(backs, before, "não gravou: a caixa continua aberta")
dlg.buttons[2][3].callback()
T.ok(read(lc .. "/Sem lugar.md") == "# Sem lugar\n" and backs == before + 1, "gravou em Locais, sem propriedades")
plug:setSetting("obsidian_vault", dir); plug:setSetting("notes_space", "vault")
dlg = Panels.noteNew(plug, "Projetos")
T.ok(dlg.title:find("Projetos", 1, true), "no cofre, diz a pasta")
dlg.input = "Barco\nremos"; dlg.buttons[2][3].callback()
T.ok((read(dir .. "/Projetos/Barco.md") or ""):find("# Barco\n\nremos\n", 1, true), "e grava nela")

T.suite("7.29: um botão Buscar")
require("repouso_vaultnav").invalidate()
local box = Panels.vaultSearch(plug, back)
T.eq(names({ buttons = box.buttons }), "Cancelar|Buscar", "um botão só")
box.input = "Barco"; box.buttons[1][2].callback()
local pop = S.shown[#S.shown]
T.eq(names(pop), "‹ Voltar|Nova busca|Buscar no texto", "achou no nome: o texto a um toque")
S.shown = {}
press(pop, "Buscar no texto")
T.eq(S.shown[1].text, "Buscando no texto…", "avisa enquanto lê")
pop = S.shown[#S.shown]
T.ok(pop.subtitle:find("no nome e no texto", 1, true) and names(pop) == "‹ Voltar|Nova busca", pop.subtitle)
pop = Panels.vaultResults(plug, "remos", nil, back)
T.ok(pop.subtitle:find("no nome e no texto · 1 nota", 1, true), "nada no nome: já veio do texto: " .. pop.subtitle)
T.eq(Panels.vaultResults(plug, "zzzz").subtitle, "no nome e no texto · 0 notas", "nada em lugar nenhum")

T.suite("7.29: notícia guardada com um toque")
T.eq(plug:getSetting("news_save_comment"), false, "de início, sem perguntar")
local function menuHas()
    for _, it in ipairs(plug:_menuNews().sub_item_table) do
        if (it.text or it.text_func and it.text_func() or ""):find("Pedir um comentário", 1, true) then return true end
    end
    return false
end
T.ok(not menuHas(), "a opção não aparece")
plug:setSetting("news_save_comment", true)
T.ok(menuHas(), "quem já usava continua com ela")
plug:setSetting("news_save_comment", nil)

T.suite("7.29: abrir a receita que chegou")
local Receive, RU = require("repouso_recipe_receive"), require("repouso_recipe_ui")
local real_open, real_recipe, real_list = Receive.open, RU.recipe, RU.list
local cb, opened, listed
local real_av = Receive.available
Receive.available = function() return true end
Receive.open = function(_, f) cb = f end
RU.recipe = function(_, id) opened = id end
RU.list = function() listed = true end
RU.receive(plug)
RU.open_list = { page = 2 }
cb("Sopa.md")
T.ok(opened == "Sopa.md" and not listed, "abre a receita, sem a lista por cima")
opened = nil; cb()
T.ok(listed and not opened, "só fechar: a lista se atualiza")
RU.open_list = nil
Receive.open, RU.recipe, RU.list, Receive.available = real_open, real_recipe, real_list, real_av

T.suite("7.29: Tarefas sem repetir as abas")
local M = require("repouso_mindwtr")
local real_conf, real_src, real_load = plug.mindwtrConfigured, plug.tasksSource, M.load
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return "mindwtr" end
M.load = function() return {}, os.time() end
T.eq(names(Panels.showTasks(plug)), "+ Tarefa|Projetos", "com as abas")
plug:setSetting("panel_pages", false)
T.eq(names(Panels.showTasks(plug)), "+ Tarefa|Projetos|Agenda|Atualizar", "sem elas, como antes")
plug:setSetting("panel_pages", nil)
plug.mindwtrConfigured, plug.tasksSource, M.load = real_conf, real_src, real_load

T.suite("7.29: Anotações do Ink Away e Calendário")
local real_inst, real_in = Plugins.installed, Plugins.inReader
local ink = false
Plugins.installed = function(n) return ink and n == "ink-away" end
Plugins.inReader = function(_, file, fn) fn({ handleEvent = function(_, e) sent[#sent + 1] = file .. ":" .. tostring(e.handler or e.name) end }) end
T.ok(not names(Panels.showBook(plug, "/livros/a.epub", true)):find("Anotações"), "sem o Ink Away, sem botão")
ink = true
T.ok(not names(Panels.showBook(plug, "/livros/a.epub", false)):find("Anotações"), "nem numa sugestão")
sent = {}
pop = Panels.showBook(plug, "/livros/a.epub", true)
press(pop, "Anotações")
T.ok(tostring(sent[1]):find("^/livros/a.epub:.*InkAwayAnnotations"), "o evento vai para o livro: " .. tostring(sent[1]))
Plugins.installed, Plugins.inReader = real_inst, real_in
T.eq(names(Panels.showReadingWeek(plug)), "", "sem o plugin Estatísticas, sem botão")
ui.statistics = { onShowCalendarView = function() end, settings = { is_enabled = false } }
T.eq(names(Panels.showReadingWeek(plug)), "", "nem com ele desligado")
ui.statistics.settings.is_enabled = true
sent = {}
pop = Panels.showReadingWeek(plug)
T.eq(names(pop), "Calendário", "ligado: um botão")
press(pop, "Calendário")
T.ok(tostring(sent[1]):find("ShowCalendarView"), "manda o evento: " .. tostring(sent[1]))
ui.statistics = nil

T.suite("7.29: em inglês e espanhol")
local I = require("repouso_i18n")
local lang = I.lang
for _, l in ipairs({ "en", "es" }) do
    I.setLanguage(l)
    for _, t in ipairs({ "A primeira linha é o título.", "Descartar o que você digitou?", "Buscar no texto",
        "Buscando no texto…", "Anotações", "Abrir a receita" }) do T.ok(I.T(t) ~= t, l .. ": " .. t) end
end
I.setLanguage(lang)
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
package.loaded["ui/event"] = real_event
UIManager:close(pop)
