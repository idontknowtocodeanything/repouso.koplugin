-- 7.34.1: handwriting only in Ink Away: one door, sheets deleted there, and no data lost.
-- INKAWAY_SRC=<Ink Away folder>: uses its real reading and writing.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local HN, Ink = require("repouso_handnote"), require("repouso_handnote_ink")
local HL = Dashboard.HandnoteLock
local lfs = require("libs/libkoreader-lfs")
local UIManager = require("ui/uimanager")
local function read(p) local f = io.open(p, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end
local src = os.getenv("INKAWAY_SRC")
if src then package.path = package.path .. ";" .. src .. "/?.lua"
else
    local function ser(v)
        if type(v) == "number" then return string.format(v == math.floor(v) and "%d" or "%.17g", v) end
        if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
        local o = {}
        for _, x in ipairs(v) do o[#o + 1] = ser(x) end
        for k, x in pairs(v) do if type(k) == "string" then o[#o + 1] = string.format("[%q]=", k) .. ser(x) end end
        return "{" .. table.concat(o, ",") .. "}"
    end
    package.loaded["ink/project"] = {
        serializeNotebook = function(nb, _, extra)
            local r = { v = 2, w = nb.w, h = nb.h, template = nb.template, pages = nb.pages }
            for k, v in pairs(extra or {}) do r[k] = v end
            return "return " .. ser(r)
        end,
        load = function(f) local s = read(f); local c = s and load(s, "x", "t", {}); return c and c() end,
    }
end
local Project = require("ink/project")
local base = TESTDIR .. "/ink7341"
os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos' '" .. base .. "/lib/Repouso'")
local dir, root = base .. "/maos", base .. "/lib"
local book = root .. "/Repouso/" .. Ink.BOOK
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local ics0 = plug:getSetting("ics_dir")
plug:setSetting("ics_dir", base)
local lib0 = HL.inkAwayLibrary
HL.inkAwayLibrary = function() return root end
local tick = os.time() - 5000
local function age(p) tick = tick + 10; os.execute(string.format("touch -d @%d '%s'", tick, p)) end
local function note(id, x)
    local p = HN.new(500, 600)
    HN.begin(p, x, 20, 4); HN.extend(p, x + 60, 90); HN.finish(p)
    HN.save(dir, id, p); age(HN.path(dir, id))
end
local function stroke(x) return { kind = "ink", width = 4, pts = { x, 300, x + 50, 340 } } end
local function there(fn) -- what Ink Away does with the notebook closed by us
    local d = Project.load(book); fn(d.pages)
    local f = io.open(book, "wb"); f:write(Project.serializeNotebook(d, nil, {})); f:close(); age(book)
end
local function shown() return table.concat(Ink.shown(dir), " ") end
local function where(id) -- the position, in the notebook, of the sheet of a note
    for i, p in ipairs(Project.load(book).pages) do if p.id == HL.inkPage(plug, id) then return i end end
end
local function last() local w = S.shown[#S.shown]; return w and tostring(w.text or "") or "" end
local A, B, C = "2026-02-01-080000", "2026-02-02-080000", "2026-02-03-080000"
note(A, 20); note(B, 60); note(C, 100)

-- Ink Away's window, as far as Repouso uses it
local calls, view = {}, nil
local IA = { onInkAwayOpen = function() calls[#calls + 1] = "abrir" end, onInkAwayLibrary = function() end }
function IA:openCanvas(library, path)
    calls[#calls + 1] = library and "biblioteca" or path and "caderno" or "último"
    local d = path and Project.load(path)
    view = { notebook = d, at = 1 }
    function view.nbGoTo(v, i) v.at = i end
    function view.nbAddPage(v) table.insert(d.pages, { id = 900, ops = {} }); v.at = #d.pages end
    return view
end
local function open(o) calls = {}; local r = plug:openHandnote(o); return table.concat(calls, ","), r end

T.suite("7.34.1: sem o Ink Away")
local n = #S.shown
local c, r = open({ new = true })
T.ok(c == "" and r == false and #S.shown == n + 1, "só um aviso")
T.ok(last():find("As notas à mão usam o Ink Away. Instale-o ou ligue-o", 1, true), "que diz o que fazer")
T.eq(shown(), A .. " " .. B .. " " .. C, "as notas de antes continuam na lista")
T.ok(not lfs.attributes(book), "e nada foi gravado")
for _, m in ipairs({ "repouso_handnote_ui", "repouso_handnote_touch", "repouso_handnote_raw", "repouso_standnote" }) do
    T.ok(not pcall(require, m), m .. " saiu")
end

T.suite("7.34.1: uma porta só")
plug.ui.inkaway = IA
c, r = open()
T.ok(c == "caderno" and r and #Project.load(book).pages == 3, "na primeira abertura, as notas de antes vão para o caderno")
T.eq(view.at, 1, "sem pedir folha, fica onde o Ink Away abre")
c = open({ id = B })
T.ok(c == "caderno" and view.at == where(B), "tocar numa nota abre a folha dela")
open({ id = "2026-09-09-090909" })
T.eq(view.at, 1, "nota sem folha: abre o caderno")
open({ new = true })
T.ok(view.at == 4 and #view.notebook.pages == 4, "folha nova no fim")
there(function(p) p[4] = { id = 4, ops = {}, created = os.time() } end)
open({ new = true })
T.ok(view.at == 4 and #view.notebook.pages == 4, "a última já está em branco: é ela")
T.eq(#Ink.shown(dir), 3, "uma folha em branco não vira nota")
there(function(p) p[4] = nil end)
T.eq(open({ path = base .. "/lib/outro.ink" }), "caderno", "outro caderno dele abre direto")
plug.openHandnote = function(_, o) calls = { o and o.new and "nova" or "outra" } end
plug:runAction({ note_draw = true })
T.eq(calls[1], "nova", "o botão Nota à mão começa uma folha")
plug.openHandnote = nil

T.suite("7.34.1: outra versão do Ink Away")
local real = IA.openCanvas
IA.openCanvas = function(self, l, p) real(self, l, p); view.nbGoTo, view.nbAddPage = nil, nil; return view end
c, r = open({ new = true })
T.ok(c == "caderno" and r, "sem as funções das folhas, abre o caderno")
IA.openCanvas = function(self, l, p) real(self, l, p); view.nbGoTo = function() error("mudou") end; return view end
c, r = open({ id = A })
T.ok(c == "caderno" and r, "se uma delas falha, também")
IA.openCanvas = function() calls[#calls + 1] = "caderno" end
T.eq(open({ new = true }), "caderno", "e sem devolver a janela")
IA.openCanvas = nil
T.eq(open({ new = true }), "abrir", "sem openCanvas: a ação pública dele")
IA.openCanvas = real

T.suite("7.34.1: a pasta dele ainda não existe")
HL.inkAwayLibrary = function() end
IA.openCanvas = function(self, l, p) if not p then HL.inkAwayLibrary = function() return root end end; return real(self, l, p) end
T.eq(open({ id = C }), "último,caderno", "abre uma vez para ele criar a pasta, e depois o caderno")
T.eq(view.at, where(C), "na folha pedida")
IA.openCanvas = real

T.suite("7.34.1: folha apagada no Ink Away")
local saved = {}
for _, id in ipairs({ A, B, C }) do saved[id] = read(HN.path(dir, id)) end
local gone
there(function(p) gone = table.remove(p, where(C)) end)
T.ok(HL.pullInk(plug, true), "ao fechar o Ink Away, o painel se refaz")
T.eq(shown(), A .. " " .. B, "ela sai da lista")
T.eq(HL.newest(dir, false).id, B, "e da tela de descanso")
T.ok(require("repouso_handtext").loose and not table.concat(require("repouso_handtext").loose(plug), " "):find(C, 1, true), "e da aba Notas")
T.eq(read(HN.path(dir, C)), saved[C], "o arquivo dela fica, igual")
open()
T.ok(#Project.load(book).pages == 2 and shown() == A .. " " .. B, "e não é mandada de volta")
note(C, 130); saved[C] = read(HN.path(dir, C)); open()
T.eq(#Project.load(book).pages, 2, "nem se o arquivo daqui mudar")
-- the number of a deleted page goes to the next new one
there(function(p) p[3] = { id = gone.id, ops = { stroke(222) }, created = os.time(), modified = os.time() } end)
HL.pullInk(plug, true)
T.eq(read(HN.path(dir, C)), saved[C], "um desenho novo com o número dela não é gravado por cima")
T.eq(#Ink.shown(dir), 3, "ele vira outra nota")
there(function(p) gone.id = 77; p[4] = gone end)
HL.pullInk(plug, true)
T.ok(shown():find(C, 1, true) and #HN.list(dir) == 4, "recuperada da lixeira, mesmo com outro número, volta a aparecer")

T.suite("7.34.1: nada some sem certeza")
local function trash(id) there(function(p) table.remove(p, where(id)) end) end
local all = shown()
os.rename(book, book .. ".fora")
HL.pullInk(plug, true)
T.eq(shown(), all, "caderno ausente: tudo aparece")
os.rename(book .. ".fora", book)
local good = read(book)
local f = io.open(book, "wb"); f:write("estragado {{{"); f:close(); age(book)
HL.pullInk(plug, true)
T.eq(shown(), all, "ilegível: tudo aparece")
n = #S.shown
c = open({ new = true })
T.ok(c == "biblioteca" and #S.shown == n + 1 and last():find("Não deu para ler o caderno", 1, true), "e a pessoa fica sabendo")
T.eq(read(book), "estragado {{{", "ele não é tocado")
f = io.open(book, "wb"); f:write(good); f:close(); age(book)
local max = Ink.MAX_FILE
Ink.MAX_FILE = 10
n = #S.shown
c = open()
T.ok(c == "caderno" and #S.shown == n + 1 and last():find("grande demais", 1, true), "grande demais: abre, com um aviso")
open()
T.ok(#S.shown == n + 1 and shown() == all and read(book) == good, "um aviso por vez, e nada muda")
Ink.MAX_FILE = max
trash(A)
local wins = UIManager._window_stack
local wrap = { widget = { name = "inkaway_canvas", doc_path = book, notebook = { pages = {} } } }
UIManager._window_stack = { wrap }
local state = read(dir .. "/" .. Ink.STATE)
local _, why = HL.syncInk(plug, false)
T.ok(why == "open" and read(dir .. "/" .. Ink.STATE) == state, "aberto: espera ele fechar")
UIManager._window_stack = wins
HL.pullInk(plug, true)
T.ok(not shown():find(A, 1, true) and read(HN.path(dir, A)) == saved[A], "fechado e lido inteiro: só então sai da lista")

T.suite("7.34.1: o bloqueio não lê o disco")
trash(B)
local io_open, att, hits = io.open, lfs.attributes, 0
io.open = function(...) hits = hits + 1; return io_open(...) end -- luacheck: ignore
lfs.attributes = function(...) hits = hits + 1; return att(...) end
Dashboard._suspended = true
local pulled = HL.pullInk(plug, true)
Dashboard._suspended = nil
io.open, lfs.attributes = io_open, att -- luacheck: ignore
T.ok(pulled == false and hits == 0, "nada é conferido com o Kindle bloqueado")

T.suite("7.34.1: caderno trocado, corte de energia e disco cheio")
local function fresh() -- three notes, already in the notebook
    os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. dir .. "' '" .. root .. "/Repouso'")
    note(A, 20); note(B, 60); note(C, 100); open()
end
fresh()
there(function(p) p[3], p[2] = nil, nil; p[1] = { id = 1, ops = {}, created = os.time(), modified = os.time() } end)
HL.pullInk(plug, true); open()
T.ok(shown() == A .. " " .. B .. " " .. C and where(A) and where(B) and where(C), "outro caderno, em branco, com o mesmo nome: as notas aparecem e vão para ele")
fresh()
there(function(p) p[4] = { id = 4, ops = { stroke(222) }, created = os.time(), modified = os.time() } end)
os.rename(book, book .. ".tmp")
open()
T.ok(#Project.load(book).pages == 4 and #HN.list(dir) == 4 and not lfs.attributes(book .. ".tmp"), "só sobrou o temporário do Ink Away: é ele o caderno")
fresh()
there(function(p) p[4] = { id = 4, ops = { stroke(222) }, created = os.time(), modified = os.time() } end)
local save0 = HN.save
HN.save = function() return nil end
HL.pullInk(plug, true)
HN.save = save0
HL.pullInk(plug, true)
T.eq(#Ink.shown(dir), 4, "a folha que não coube no disco vem na vez seguinte, sem mexer no caderno")
os.execute("rm -f '" .. dir .. "/" .. Ink.STATE .. "'")
there(function(p) p[5] = { id = 5, ops = { stroke(333) }, created = os.time() + 9, modified = os.time() } end)
note("2026-02-04-080000", 140)
local open0 = io.open
io.open = function(f, m) if m == "wb" and tostring(f):find("inkaway.tmp", 1, true) then return nil, "ENOSPC" end return open0(f, m) end -- luacheck: ignore
local okw, rw, whyw = pcall(HL.syncInk, plug, true)
io.open = open0 -- luacheck: ignore
T.ok(okw and rw == nil and whyw == "write", "disco cheio, sem o estado: o aviso certo")

T.suite("7.34.1: o painel com a nota, ao acordar")
local pic = { rev = 1 }
Dashboard._panel_handnote, Dashboard._suspended = pic, true
T.eq(plug:panelHandnote(), pic, "enquanto acorda, fica a imagem de antes")
Dashboard._panel_handnote, Dashboard._suspended = nil, nil

T.suite("7.34.1: os ajustes da tela que saiu")
for k, v in pairs({ handnote_app = "repouso", handnote_pen = 2, handnote_raw = true, handnote_bar = "bottom" }) do plug:setSetting(k, v) end
plug:setSetting("settings_version", 19)
Dashboard.migrateSettings()
for _, k in ipairs({ "handnote_app", "handnote_pen", "handnote_raw", "handnote_bar" }) do T.eq(plug:getSetting(k), nil, k .. " é apagado") end

HL.inkAwayLibrary = lib0
if plug._ia_watch then UIManager:unschedule(plug._ia_watch) end
plug:setSetting("ics_dir", ics0)
os.execute("rm -rf '" .. base .. "'")
