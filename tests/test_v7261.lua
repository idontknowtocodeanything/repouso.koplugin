-- 7.26.1: the book cover right after opening or waking, the drawing on the
-- note text page and each loose drawing as a note.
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
    T.ok(A.alwaysTap({ note_draw = true }), "À mão responde com os toques desligados") end

T.suite("7.26.1: notas longas")
do
    local HN = require("repouso_handnote")
    local base = TESTDIR .. "/v7261b"; os.execute("rm -rf '" .. base .. "'; mkdir -p '" .. base .. "/maos'")
    local dir0 = plug:getSetting("ics_dir")
    plug:setSetting("ics_dir", base)
    local function page(id, x2, y2)
        local pg = HN.new(500, 600); HN.begin(pg, 5, 5, 3); HN.extend(pg, x2, y2); HN.finish(pg); HN.save(base .. "/maos", id, pg)
    end
    local Panels, Popup = require("repouso_panels"), require("repouso_popup")
    local big = "2026-05-03-080000"; page(big, 490, 590)
    local moved, checked = 0, 0
    for n = 1, 30 do
        local t = {}
        for i = 1, n do t[i] = "linha " .. i end
        local items = Panels.markdownItems(500, { bg = 1, text = 2, muted = 3 },
            table.concat(t, "\n\n") .. "\n\n![[" .. big .. ".png]]", { max_h = 600, plugin = plug })
        local pages = Popup.paginate(items, 600)
        local last = pages[#pages]
        local lim = #pages > 1 and 600 - Popup.footerHeight(2) + Popup.footerHeight(1) or 600
        if #last == 1 and #pages > 1 then -- on its own: only if in the leftover space it would end up too small
            local u, h = 0, last[1]:getSize().h
            for _, w in ipairs(pages[#pages - 1]) do u = u + w:getSize().h end
            if lim - u >= h * require("repouso_view").NOTE_HAND_MIN then moved = moved + 1 end
        end
        checked = checked + 1
    end
    T.ok(checked == 30 and moved == 0, "o desenho só muda de página quando não cabe (" .. moved .. ")")
    plug:setSetting("ics_dir", dir0)
end
