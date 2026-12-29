-- 4.8.1: lock with a book open without KOReader's full-size cover,
-- in portrait, and books with cover on the panel with cards and agenda.
local T = require("testlib")
require("stubs")
local V = require("repouso_view")
local Main = require("main")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end }, document = { file = "/livro.epub" } } }
pcall(function() plug:init() end)
plug:setSetting("screensaver_enabled", true)
Main.current = plug

T.suite("4.8.1: preparo da tela de descanso")
local SS = require("ui/screensaver")
local setup_calls, inner_shows = {}, 0
SS.setup = function(ss, event, msg)
    setup_calls[#setup_calls + 1] = event or "suspensão"
    -- imitates KOReader with the book cover: large image
    ss.prefix = event and (event .. "_") or ""
    ss.image = { free = function(img) img.freed = true end }
end
SS.show = function() inner_shows = inner_shows + 1 end
Main._wrapper, Main._setup_wrapper = nil, nil
Main.patchScreensaver()
package.loaded["apps/reader/readerui"] = { instance = plug.ui }
local shown_ok = 0
local orig_show = plug.showAsScreensaver
plug.showAsScreensaver = function(_, ss)
    T.eq(ss.image, nil, "nenhuma capa do KOReader na memória ao montar")
    shown_ok = shown_ok + 1
end
SS:setup()
T.eq(#setup_calls, 0, "suspensão com o Repouso: o KOReader não renderiza a capa")
T.eq(SS.screensaver_type, "repouso", "preparo mínimo")
SS:show()
T.ok(shown_ok == 1 and inner_shows == 0, "tela do Repouso")

-- failed: the original preparation runs and the default protection appears
plug.showAsScreensaver = function() error("sem memória") end
SS:setup()
SS:show()
T.eq(setup_calls[#setup_calls], "suspensão", "falha: o preparo original roda")
T.eq(inner_shows, 1, "e a proteção padrão aparece")

-- turn off / restart: all with KOReader
setup_calls, inner_shows = {}, 0
plug.showAsScreensaver = function() shown_ok = shown_ok + 100 end
SS:setup("poweroff", "Desligado")
SS:show()
T.eq(setup_calls[1], "poweroff", "desligando: preparo do KOReader")
T.ok(inner_shows == 1 and shown_ok < 100, "desligando: proteção padrão")

-- image prepared by another plugin on top: the reference leaves, but the image
-- is NOT freed (may be from its cache; freeing would crash KOReader)
setup_calls, inner_shows = {}, 0
local img = { free = function(i) i.freed = true end }
SS.image = img
SS.prefix = ""
plug.showAsScreensaver = function(_, ss) T.eq(ss.image, nil, "capa solta antes de montar") end
SS:show()
T.ok(not img.freed, "imagem de outro plugin não é liberada por nós")

-- option off in the menu: all as KOReader
plug:setSetting("screensaver_enabled", false)
setup_calls, inner_shows = {}, 0
SS:setup()
SS:show()
T.ok(#setup_calls == 1 and inner_shows == 1, "tela de descanso desligada: KOReader inteiro")
plug:setSetting("screensaver_enabled", true)
plug.showAsScreensaver = orig_show

T.suite("4.8.1: tela de descanso sempre em retrato")
local Device = require("device")
local Screen = Device.screen
local rot = 1
Screen.getRotationMode = function() return rot end
Screen.setRotationMode = function(_, r) rot = r end
Screen.DEVICE_ROTATED_UPRIGHT = 0
local ss = {}
pcall(plug.showAsScreensaver, plug, ss)
T.eq(rot, 0, "lendo em paisagem: gira para retrato")
T.eq(Device.orig_rotation_mode, 1, "e guarda a rotação para voltar ao fechar")
rot = 0
Device.orig_rotation_mode = nil
pcall(plug.showAsScreensaver, plug, {})
T.ok(rot == 0 and Device.orig_rotation_mode == nil, "em retrato: nada muda")
Screen.getRotationMode, Screen.setRotationMode, Screen.DEVICE_ROTATED_UPRIGHT = nil, nil, nil

T.suite("4.8.1: livros com capa no painel com cartões e agenda")
local ctx = plug:buildContext("standby")
ctx.reading_cards = true
ctx.stats = { today_secs = 2340, today_pages = 17, avg7_secs = 780, streak = 2, week_days = { true, true, true, true, true, true, true } }
ctx.show_agenda = true
ctx.events = {}
for i = 1, 6 do ctx.events[i] = { summary = "Evento " .. i, start = os.time() + i * 3600, finish = os.time() + i * 3600 + 1800 } end
ctx.show_covers = true
ctx.current_book = { file = "/b/1.epub", title = "Livro A", author_text = "Autora A", percent = 0.05, left_text = "~22 h" }
ctx.books = { { file = "/b/2.epub", title = "Livro B", author_text = "Autor B", reason = "Quero ler" } }
local covers = 0
ctx.getCover = function() covers = covers + 1; return nil end
local okv, v = pcall(V.build, ctx)
T.ok(okv, "monta" .. (okv and "" or (": " .. tostring(v))))
local function count(w, pred, depth)
    depth = depth or 0
    if type(w) ~= "table" or depth > 40 then return 0 end
    local n = pred(w) and 1 or 0
    for _, ch in ipairs(w) do n = n + count(ch, pred, depth + 1) end
    return n
end
if okv then
    T.ok(covers >= 2, "pede as capas dos dois livros")
    local opens = 0
    for _, hb in ipairs(v.repouso_hits or {}) do if hb.action and hb.action.open then opens = opens + 1 end end
    T.ok(opens >= 2, "os dois livros são tocáveis")
    T.ok(pcall(v.paintTo, v, {}, 0, 0), "pinta")
    T.ok(count(v, function(w) return w.text == "Livro A" end) >= 1, "título do livro atual")
end
-- without covers in the menu: the list continues
ctx.show_covers = false
covers = 0
local okl = pcall(V.build, ctx)
T.ok(okl and covers == 0, "capas desligadas: lista sem capas")
