-- 7.15: the Pinned note card and checking a task from the card.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local Font = require("ui/font")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local base = TESTDIR .. "/cards715"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/.cache' '" .. base .. "/maos'")
plug.icsDir = function() return base end
local alive = plug
local sizes = {}
package.loaded["lib/bookshelf_module_kit"] = {
    COLOR_PRIMARY = 0, COLOR_MUTED = 1, CARD_BG = 2,
    sc = function(s) return function(x) return math.max(1, math.floor(x * (s or 100) / 100 + 0.5)) end end,
    face = function(size, s)
        local px = math.floor(size * (s or 100) / 100 + 0.5)
        sizes[#sizes + 1] = px
        return Font:getFace("cfont", px)
    end,
    plugin = function() return alive end,
}
local D = require("repouso_cards_data")
local Cards = require("repouso_cards")
local now = os.time()
local events, sel, news, wx
require("repouso_calendarstore").upcoming = function() return events end
plug.calendarUrls = function() return { "x" }, {} end
plug.filterCalendars = function(_, e) return e end
plug.dropSyncedEvents = function(_, e) return e end
plug.sectionEnabled = function() return true end
plug.mindwtrConfigured = function() return true end
plug.tasksSource = function() return "mindwtr" end
plug.newsConfigured = function() return true end
require("repouso_mindwtr").load = function() return {} end
require("repouso_mindwtr").select = function() return sel end
require("repouso_weather").load = function() return wx end
require("repouso_panels").newsShown = function() return news end

local lfs = require("libs/libkoreader-lfs")
local P = require("repouso_panels")
local VN = require("repouso_vaultnotes")
local dir = base .. "/notas"
os.execute("mkdir -p '" .. dir .. "'")
VN.scope = function() return { dir = dir, is_local = true } end
local function write(name, text) local f = io.open(dir .. "/" .. name, "w"); f:write(text); f:close() end
local E = setmetatable({ rows = 9 }, { __index = function() return nil end })
local function pin(cfg) D.reset(); return D.pin.model(plug, { config = { get = function(_, k, d) local v = (cfg or {})[k]; if v == nil then return d end return v end } }, E, now) end
events, sel, news, wx = {}, {}, { items = {} }, nil

T.suite("nota fixada")
plug:setSetting("notes_pinned", nil)
T.ok(pin().empty:find("Fixe uma nota", 1, true) and not pin().sections, "sem nota fixada: diz como fixar")
write("Lista.md", "# Lista\n- [ ] pão\n- [x] café\n- [ ] frutas\n\nUm parágrafo comum.\n")
plug:setSetting("notes_pinned", { "Sumiu.md", "../fora.md", "Lista.md" })
local m = pin()
local got = {}
for i, r in ipairs(m.sections[1].rows) do got[i] = r.text end
T.eq(m.kicker .. ": " .. table.concat(got, " | "), "Lista: ○ pão | ✓ café | ○ frutas | Um parágrafo comum.", "a primeira que existe, sem repetir o título")
T.eq(m.big .. " " .. m.word, "2 a fazer", "na célula mínima, quantas faltam")
T.eq(#pin({ what = "open" }).sections[1].rows, 2, "só o que falta fazer")
local s1 = D.pin.signature(plug)
write("Lista.md", "# Lista\n- [x] pão\n- [x] café\n- [x] frutas\n")
D.reset()
T.ok(D.pin.signature(plug) ~= s1, "a nota mudou: o cartão sabe que ficou velho")
T.ok(pin({ what = "open" }).empty == "Nada a fazer nesta nota", "tudo feito")
write("Lista.md", ("ã"):rep(3000))
T.ok(#pin().sections[1].rows[1].text <= 404, "parágrafo enorme não pesa no desenho")
local opened
P.showNote = function(_, rel) opened = rel end
D.pin.tap(plug, {})
T.eq(opened, "Lista.md", "o toque abre a nota")
T.ok(lfs ~= nil, "fim da nota")

T.suite("marcar a tarefa")
local dlg
local UIManager = require("ui/uimanager")
local show = UIManager.show
UIManager.show = function(_, w) dlg = w end
local M = require("repouso_mindwtr")
M.load = function() return { { title = "Livros" }, { title = "Sem ficha" } } end
P.taskDetails = function(_, it) if it.order == 1 then return { id = "t1" }, true end end
local confirmed, details, tasknote
P.taskDone = function(_, it, id) confirmed = id .. it.title end
P.showTaskDetails = function(_, it) details = it.title end
P.showTaskNote = function(_, t) tasknote = (tasknote or "") .. t.title end
P.taskNoteDone = function(_, _, t) tasknote = (tasknote or "") .. "feita " .. t.title .. "," end
sel = { focus = { { title = "Livros", order = 1 } }, today = { { title = "Sem ficha", order = 2 } }, next = { { title = "Nota", tasknote = { title = "Nota" } },
    { title = "Toda semana", tasknote = { title = "Toda semana", recurring = true } } } }
D.reset()
local ctx = { config = { get = function(_, k, d) if k == "tap" then return "done" end return d end } }
D.tasks.tap(plug, ctx)
T.eq(#dlg.buttons, 5, "uma linha para cada tarefa, e Fechar")
dlg.buttons[1][1].callback(); dlg.buttons[2][1].callback(); dlg.buttons[3][1].callback(); dlg.buttons[4][1].callback()
T.eq(tostring(confirmed) .. "/" .. tostring(details) .. "/" .. tostring(tasknote), "t1Livros/Sem ficha/feita Nota,Toda semana",
    "marca a tarefa certa, também no TaskNotes (7.26); sem ficha ou recorrente, abre a tarefa")
UIManager.show = show

T.suite("o cartão se atualiza ao fechar a janela")
local poked = 0
local poke, any = Cards.poke, require("repouso_popup").anyOpen
Cards.poke = function() poked = poked + 1 end
Cards.touched = plug
require("repouso_popup").anyOpen = function() return true end; Cards.settle()
T.eq(poked, 0, "ainda há janela aberta: espera")
require("repouso_popup").anyOpen = function() return false end; Cards.settle(); Cards.settle()
T.eq(poked, 1, "fechou a última: uma vez só")
Cards.poke = poke; require("repouso_popup").anyOpen = any
package.loaded["lib/bookshelf_module_kit"] = nil
os.execute("rm -rf '" .. base .. "'")
