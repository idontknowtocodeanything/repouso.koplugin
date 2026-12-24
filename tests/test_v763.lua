-- 7.6.3: títulos em faixas no painel e nas janelas.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local View = require("repouso_view")
local Panels = require("repouso_panels")

T.suite("7.6.3: títulos em faixas")
pcall(View.build, { mode = "screensaver", now = os.time(), events = {}, books = {} }) -- aplica as cores
local function find(w, pred, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return nil end
    seen[w] = true
    if pred(w) then return w end
    for _, ch in ipairs(w) do local r = find(ch, pred, seen); if r then return r end end
    return nil
end
local isRule = function(w) return w.dimen and type(w.background) ~= "nil" and w.dimen.w == 400 and (w.dimen.h or 0) <= 3 end
View.bands = true
local band = View.sectionLabel("AGENDA", 400)
T.ok(find(band, isRule) ~= nil, "painel: traço na largura toda")
local old_h
View.bands = false
local plain = View.sectionLabel("AGENDA", 400)
old_h = plain:getSize().h
T.ok(find(plain, isRule) == nil, "desligado: sem traço")
View.bands = true
T.ok(band:getSize().h <= old_h + 1, "a altura fica a de antes (" .. band:getSize().h .. " ≤ " .. old_h .. ")")
local with_right = View.sectionLabel("NOTAS", 400, "A–Z")
T.ok(find(with_right, isRule) ~= nil, "com texto à direita também")
local c = View.palette(false)
local pl = Panels._sectionLabel("FOCO", 400, c)
T.ok(find(pl, isRule) ~= nil, "janelas: traço na largura toda")

-- a configuração liga e desliga
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
T.ok(plug:getSetting("band_titles") == true, "ligado por padrão")
plug:setSetting("band_titles", false)
pcall(View.resolveFonts)
T.ok(View.bands == false, "Aparência: desligar volta aos títulos de antes")
plug:setSetting("band_titles", true)
pcall(View.resolveFonts)
T.ok(View.bands == true, "e religar")

-- 7.18: traço fino entre os grupos da mesma lista, sem mudar a altura
local thin, strong = View.sectionLabel("FOCO", 400, nil, true), View.sectionLabel("FOCO", 400)
T.eq(thin:getSize().h, strong:getSize().h, "traço fino: a mesma altura")
T.ok(find(thin, isRule).dimen.h <= find(strong, isRule).dimen.h, "traço fino: não passa do forte")

-- 7.18: as ações na linha do título, com a área de toque inteira
local TW = require("ui/widget/textwidget")
local face = require("ui/font"):getFace("cfont", 24)
local touch = require("repouso_style").px(54)
local function title() return TW:new{ text = "Tarefas", face = face } end
local acts = { { "+ Tarefa", { new_task = true } } }
local row = View.titleRow(title(), acts, 528)
T.ok(row ~= nil and row:getSize().w == 528, "linha do título na largura toda")
local page = View.build({ mode = "standby", page = "tasks", now = os.time(), events = {}, books = {},
    task_list = { focus = { { title = "Regar as plantas" } } } })
local hit
for _, h in ipairs(page.repouso_hits or {}) do if h.action and h.action.new_task then hit = h end end
T.ok(hit ~= nil and hit:getSize().h >= touch, "+ Tarefa na página, com a altura de toque")
T.ok(View.titleRow(title(), acts, 90) == nil, "sem lugar: nada (o botão fica embaixo do título)")

-- 7.18: textos compridos: a fileira continua na largura exata, sem cortar
local long = { { "+ Nota", {} }, { "Nota do dia", {} }, { "À mão", {} }, { "Cofre ›", {} }, { "Sincronizar", {} } }
T.eq(View.actionRow(long, 528):getSize().w, 528, "ações: a largura fecha certa")
