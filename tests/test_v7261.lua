-- 7.26.1: a capa do livro logo depois de abrir ou de acordar, o desenho na
-- página do texto da nota e cada desenho solto como uma nota.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")
local BA = require("repouso_bookadvisor")
local UIManager = require("ui/uimanager")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("7.26.1: a capa do livro aberto")
local function fakeBB() return { getWidth = function() return 200 end, getHeight = function() return 300 end, free = function() end } end
local old_get, cover = BA.getCover, nil
BA.getCover = function() return cover end
local old_ui = plug.ui
plug.ui = { menu = old_ui.menu, document = { file = "/l/a.epub" } }
local reading0 = plug.isReading
plug.isReading = function() return true end
Main._lock_cover, Main.low_memory, Main._suspended = nil, nil, nil
plug:setSetting("show_covers", true); plug:setSetting("show_current", true)
local waits, sched0 = {}, UIManager.scheduleIn
UIManager.scheduleIn = function(_, secs, fn) waits[#waits + 1] = { secs = secs, fn = fn } end
local function next_() local w = table.remove(waits, 1); if w then w.fn() end; return w end
plug._lock_cover_fn = nil
plug:scheduleLockCover()
T.ok(waits[1].secs <= 3, "poucos segundos depois de abrir o livro")
plug:scheduleLockCover()
T.eq(#waits, 1, "um preparo por vez")
Main._suspended = true; next_()
T.ok(not Main.lockCover("/l/a.epub") and #waits == 0, "bloqueou antes: nada é lido")
Main._suspended = nil
plug:scheduleLockCover(); next_()
T.ok(#waits == 1 and waits[1].secs == Main.LOCK_COVER_AGAIN, "falhou: tenta de novo mais tarde")
cover = fakeBB(); next_()
T.ok(Main.lockCover("/l/a.epub") and #waits == 0, "e a capa fica pronta")
T.eq(plug:lockCoverText(), "pronta", "no Diagnóstico")
plug:scheduleLockCover()
T.eq(#waits, 0, "pronta: ao acordar não faz nada")
Main._lock_cover, cover = nil, nil
plug:scheduleLockCover()
local n = 0
while next_() do n = n + 1; if n > 9 then break end end
T.eq(n, Main.LOCK_COVER_TRIES, "livro sem capa: desiste")
local asked, sc0 = nil, plug.scheduleLockCover
plug.scheduleLockCover = function() asked = true end
plug:onResume()
T.ok(asked, "ao acordar, marca de novo")
plug.scheduleLockCover = sc0
UIManager.scheduleIn, BA.getCover, plug.ui, Main._lock_cover = sched0, old_get, old_ui, nil
plug.isReading = reading0

T.suite("7.26.1: o desenho na página do texto")
local function pages(h, room, fe, flex) local p = V.notePages(h, room, fe, {}, flex); return p, h end
for _, fe in ipairs({ false, true }) do
    local p, h = pages({ 30, 400 }, 400, fe, { [2] = 160 })
    T.ok(#p == 1 and h[2] == 370, "uma linha de texto: o desenho usa o resto")
    p, h = pages({ 100, 100, 100, 400 }, 400, fe, { [4] = 160 })
    T.ok(#p == 2 and h[4] == 400, "sobra pouco: página seguinte, no tamanho dele")
    p, h = pages({ 30, 100 }, 400, fe, { [2] = 40 })
    T.ok(#p == 1 and h[2] == 100, "o que cabe não muda")
    p = pages({ 30, 400 }, 400, fe)
    T.eq(#p, 2, "texto não encolhe")
end
local p, h = pages({ 30, 400, 400 }, 400, false, { [2] = 160, [3] = 160 })
T.ok(#p == 2 and h[2] == 370 and h[3] == 400, "dois desenhos: o segundo na outra página")

T.suite("7.26.1: cada desenho solto é uma nota")
local HN, UI = require("repouso_handnote"), require("repouso_handnote_ui")
local root = TESTDIR .. "/v7261"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos'")
local old = plug:getSetting("ics_dir")
plug:setSetting("ics_dir", root)
local A, B = "2026-05-01-080000", "2026-05-02-080000"
for _, id in ipairs({ A, B }) do
    local pg = HN.new(500, 600)
    HN.begin(pg, 20, 20, 3); HN.extend(pg, 90, 90); HN.finish(pg)
    HN.save(root .. "/maos", id, pg)
end
local show0, close0 = UIManager.show, UIManager.close
UIManager.show = function() end
UIManager.close = function() end
local s = UI.open(plug)
T.ok(not s.index and HN.empty(s.page), "À mão: um desenho novo, não o último")
T.eq(s:buttonLabel({ action = { info = true } }), "Nota à mão nova", "e a barra diz isso")
s:onClose()
T.eq(#HN.list(root .. "/maos"), 2, "em branco: nada é criado")
local got, ink0 = nil, plug.inkAway
UIManager.show = function(_, w) got = w end
plug.inkAway = function() return { openCanvas = function() error("não era para abrir") end, onInkAwayOpen = function() end } end
plug:runAction({ note_draw = true })
T.ok(got and got.isLoose and got:isLoose() and not got.index, "com o Ink Away ligado, também: um desenho novo aqui")
got:onClose(); plug.inkAway = ink0; UIManager.show = function() end
s = UI.open(plug, { id = A })
T.ok(s.id == A and s:buttonLabel({ action = { info = true } }) == "Nota à mão", "o escolhido abre sozinho, sem Página 1 de 2")
T.ok(s:pageEnd({ next = true }) and not s:pageEnd({ new = true }) and not s:pageEnd({ zoom_bar = true }), "o + e a lupa continuam acesos")
s:press({ next = true })
T.eq(s.id, A, "sem passar para o desenho de outra nota")
s:press({ open_page = 2 })
T.eq(s.id, B, "pela lista Páginas, sim")
s:onClose()
UIManager.show, UIManager.close = show0, close0
plug:setSetting("ics_dir", old)

T.suite("7.26.1: o painel por cima do livro")
local book0, stand0 = Main.bookOpen, plug.standby_screen
Main.bookOpen = function() return true end
plug.standby_screen = {}
T.ok(not plug:isReading() and plug:isReading(true), "no painel, não; para a tela de descanso, sim")
plug:applyMode("smart", nil, "lock")
local up0 = require("repouso_calendarstore").upcoming
require("repouso_calendarstore").upcoming = function() return {} end
T.eq(plug:autoLockKey(os.time()), "reading", "a Automática mostra o livro")
Main.bookOpen = function() return false end
T.ok(plug:autoLockKey(os.time()) ~= "reading", "sem livro, o Dia")
require("repouso_calendarstore").upcoming = up0
plug:applyMode("full", nil, "lock")
Main.bookOpen, plug.standby_screen = book0, stand0
do local A = require("repouso_screen"); A = A.DashboardScreen or A
    T.ok(A.alwaysTap({ note_draw = true }) and A.alwaysTap({ note_hand = "x.md" }), "À mão responde com os toques desligados") end

T.suite("7.26.1: apagar um desenho solto e notas longas")
do
    local HN, UIx, UM = require("repouso_handnote"), require("repouso_handnote_ui"), require("ui/uimanager")
    local base = TESTDIR .. "/v7261b"; os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos'")
    local dir0, show0, close0 = plug:getSetting("ics_dir"), UM.show, UM.close
    plug:setSetting("ics_dir", base)
    local function page(id, x2, y2)
        local pg = HN.new(500, 600); HN.begin(pg, 5, 5, 3); HN.extend(pg, x2, y2); HN.finish(pg); HN.save(base .. "/maos", id, pg)
    end
    local a, b = "2026-05-01-080000", "2026-05-02-080000"
    page(a, 90, 90); page(b, 90, 90)
    local conf; UM.show = function(_, w) conf = w end; UM.close = function() end
    local s = UIx.open(plug); conf = nil
    s:confirmDelete()
    T.ok(conf == nil and #HN.list(base .. "/maos") == 2, "em branco: nada a apagar, nem pergunta")
    s = UIx.open(plug, { id = a })
    T.eq(s.id, a, "o desenho escolhido"); s:confirmDelete(); conf.ok_callback()
    T.ok(s.index == nil and HN.empty(s.page) and s.id ~= b, "apagado: uma folha nova, não o desenho de outra nota")
    T.eq(table.concat(HN.list(base .. "/maos"), ","), b, "e o outro continua")
    local Panels, Popup = require("repouso_panels"), require("repouso_popup")
    local big = "2026-05-03-080000"; page(big, 490, 590)
    local moved, checked = 0, 0
    for n = 1, 30 do
        local t = {}
        for i = 1, n do t[i] = "linha " .. i end
        local items = Panels.markdownItems(500, { bg = 1, text = 2, muted = 3 },
            table.concat(t, "\n\n") .. "\n\n![[" .. big .. ".png]]", { max_h = 600, plugin = plug, on_hand = function() end })
        local pages = Popup.paginate(items, 600)
        local last = pages[#pages]
        local lim = #pages > 1 and 600 - Popup.footerHeight(2) + Popup.footerHeight(1) or 600
        if #last == 1 and #pages > 1 then -- sozinho: só se no espaço que sobrou ele fosse ficar pequeno demais
            local u, h = 0, last[1]:getSize().h
            for _, w in ipairs(pages[#pages - 1]) do u = u + w:getSize().h end
            if lim - u >= h * require("repouso_view").NOTE_HAND_MIN then moved = moved + 1 end
        end
        checked = checked + 1
    end
    T.ok(checked == 30 and moved == 0, "o desenho só muda de página quando não cabe (" .. moved .. ")")
    plug:setSetting("ics_dir", dir0); UM.show, UM.close = show0, close0
end
