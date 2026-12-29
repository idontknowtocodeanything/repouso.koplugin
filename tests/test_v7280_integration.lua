-- 7.28: the "Handwritten note" card, the SimpleUI actions and the "Reading now" window.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")
local Panels, Popup, Plugins = require("repouso_panels"), require("repouso_popup"), require("repouso_plugins")
local lfs = require("libs/libkoreader-lfs")
I18n.setLanguage("pt")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("7.28: cartão Nota à mão")
local D = require("repouso_cards_data")
local HN, HNotes, UI = require("repouso_handnote"), require("repouso_handnote_notes"), require("repouso_handnote_ui")
local dir = plug:icsDir() .. "/maos"
lfs.mkdir(plug:icsDir()); lfs.mkdir(dir)
for _, id in ipairs(HN.list(dir)) do os.remove(HN.path(dir, id)) end
local function note(id)
    local f = assert(io.open(HN.path(dir, id), "wb")); f:write("x"); f:close()
end
local log = {}
local open0, ui0 = HNotes.open, UI.open
HNotes.open = function(_, rel) log[#log + 1] = rel; return true end
UI.open = function(_, o) log[#log + 1] = o and "com pedido" or "desenho novo" end
plug.openHandnote = function() log[#log + 1] = "caderno" end
plug.showStandby = function(_, origin, page) log[#log + 1] = "painel " .. tostring(page or origin) end
local function tap(v)
    log = {}
    D.note.tap(plug, { config = { get = function(_, k) if k == "tap" then return v end end } })
    return table.concat(log, ",")
end
D.reset()
T.eq(tap("open"), "caderno", "sem nota nenhuma: o caderno, como antes")
D.reset(); note("2026-12-01-100000"); note("2026-12-02-100000")
lfs.touch(HN.path(dir, "2026-12-01-100000"), 1000, 1000)
T.eq(tap("open"), "hand:2026-12-02-100000", "a mais nova")
T.eq(tap("new"), "desenho novo", "numa página nova: um desenho novo do Repouso, com ou sem o Ink Away")
T.ok(tap("panel"):find("^painel"), "o painel continua")
os.remove(HN.path(dir, "2026-12-02-100000"))
T.eq(tap("open"), "hand:2026-12-01-100000", "apagada há pouco: abre a que sobrou")
os.remove(HN.path(dir, "2026-12-01-100000"))
T.eq(tap("open"), "caderno", "apagada a última: o caderno")
HNotes.open, UI.open, plug.openHandnote, plug.showStandby = open0, ui0, nil, nil

T.suite("7.28: ações do SimpleUI")
local SUI = require("repouso_simpleui")
local reg = {}
package.loaded["features/sui_quickactions"] = { register = function(d) reg[#reg + 1] = d; reg[d.id] = d end }
local calls = {}
local fake = {
    openPage = function(_, p) calls[#calls + 1] = p end,
    openHandnote = function() calls[#calls + 1] = "mao" end,
    openStand = function() calls[#calls + 1] = "relogio" end,
}
local function labels()
    reg = {}
    SUI.register(function() return fake end)
    return reg.repouso_notes.label .. "|" .. reg.repouso_handnote.label .. "|" .. reg.repouso_stand.label
end
T.eq(labels(), "Notas|Nota à mão|Relógio de mesa", "em português")
local old = {}
for i = 1, 8 do old[i] = reg[i].id .. "=" .. reg[i].label end
T.eq(table.concat(old, " "), "repouso_standby=Repouso repouso_agenda=Agenda "
    .. "repouso_weather=Clima repouso_news=Notícias "
    .. "repouso_tasks=Tarefas repouso_new_task=Nova tarefa repouso_reading=Leitura "
    .. "repouso_book=Livro atual",
    "as de antes: mesmos ids, nomes e ordem")
for _, id in ipairs({ "repouso_notes", "repouso_handnote", "repouso_stand" }) do
    T.ok(lfs.attributes(reg[id].icon, "mode") == "file", id .. ": o ícone existe")
    reg[id].execute({})
end
S.runScheduled()
T.eq(table.concat(calls, " "), "notes mao relogio", "abrem o mesmo que os gestos")
I18n.setLanguage("en"); T.eq(labels(), "Notes|Handwritten note|Desk clock", "em inglês")
I18n.setLanguage("es"); T.eq(labels(), "Notas|Nota a mano|Reloj de mesa", "em espanhol")
I18n.setLanguage("pt")
package.loaded["features/sui_quickactions"] = nil

T.suite("7.28: Lendo agora")
local file = "/livros/A Ilha de Teste.epub"
local installed, active, ran = {}, true, nil
Plugins.installed = function(n) return installed[n] or false end
Plugins.studyActive = function() return active end
Plugins.openXray = function(_, f) ran = "xray " .. f end
Plugins.openStudy = function(_, f) ran = "estudar " .. f end
local ia = false
Panels.assistantFor = function() return ia end
local dir0 = require("repouso_notes").dir
require("repouso_notes").dir = function() return nil end
local function rows(current)
    local pop, out = Panels.showBook(plug, file, current ~= false), {}
    for _, l in ipairs(Popup.buttonRows(pop.buttons)) do
        local t = {}
        for _, b in ipairs(l) do t[#t + 1] = b.text end
        out[#out + 1] = table.concat(t, ",")
    end
    return table.concat(out, " / "), pop
end
T.eq(rows(), "Abrir", "sem os plugins: como antes")
installed.xray = true
T.eq(rows(), "Abrir,X-Ray", "só o X-Ray")
installed = { offlinexray = true, page_scrubber = true }
local s, pop = rows()
T.eq(s, "Abrir,X-Ray,Estudar", "o X-Ray offline e o Page Scrubber")
pop.buttons[2].callback(); T.eq(ran, "xray " .. file, "X-Ray abre neste livro")
pop.buttons[3].callback(); T.eq(ran, "estudar " .. file, "Estudar também")
active = false; T.eq(rows(), "Abrir,X-Ray", "modo Estudo desligado: sem um botão que não abre nada"); active = true
T.eq(rows(false), "Abrir,Hoje não,Nunca", "numa sugestão, nada muda")
ia = true; require("repouso_notes").dir = function() return "/notas" end
for _, lang in ipairs({ "pt", "en", "es" }) do
    I18n.setLanguage(lang)
    local _, p = rows()
    local r = Popup.buttonRows(p.buttons)
    T.eq(#r, 2, lang .. ": cinco botões em duas linhas")
    T.eq(#r[1] .. "+" .. #r[2], "3+2", lang .. ": os de antes em cima")
end
I18n.setLanguage("pt")
-- large font and lots of text: nothing exceeds the window height
local Style = require("repouso_style")
local info0 = Panels.bookInfo
Panels.bookInfo = function()
    local p = {}
    for i = 1, 5 do p[i] = { name = "Pessoa " .. i, desc = ("descrição inventada "):rep(12) } end
    return { title = ("Um título bem comprido "):rep(4), author = "Autora de Teste", percent = 0.4, people = p,
        quote = ("Um grifo inventado. "):rep(20) }
end
Style.setScale(1.3)
local _, big = rows()
T.ok(#big.pages > 1, "o texto que não cabe vai para outra página")
local n, max_h = 0, Popup.contentHeight(nil, 3)
for i, pg in ipairs(big.pages) do
    n = n + #pg
    T.ok(pg:getSize().h <= max_h, "página " .. i .. ": cabe com as duas linhas de botões")
end
T.ok(big.frame:getSize().h <= require("device").screen:getHeight(), "a janela inteira na tela")
T.ok(n > 10, "e o texto está todo lá")
Style.setScale(nil)
Panels.bookInfo, require("repouso_notes").dir = info0, dir0
