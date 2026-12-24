-- 7.20: as notas à mão no relógio de mesa: a faixa da hora, a página de hoje, a
-- posição em paisagem, a palma da mão, o tamanho das páginas e o Pomodoro.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7200n"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local StandScreen, Focus = require("repouso_stand").StandScreen, require("repouso_standfocus")
local HN, UI, Raw = require("repouso_handnote"), require("repouso_handnote_ui"), require("repouso_handnote_raw")
local Note = require("repouso_standnote")
local dir = root .. "/maos"

local date, time = os.date, os.time
local base = time{ year = 2026, month = 3, day = 10, hour = 14, min = 30, sec = 20 }
local clock = base
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty,
    show = UIManager.show, close = UIManager.close, today = Data.todayTasks, weather = StandScreen.weatherText,
    top = UIManager.getTopmostVisibleWidget, next = UIManager.nextTick }
local queue, dirty, shown = {}, {}, nil
UIManager.scheduleIn = function(_, s, f) queue[f] = s end
UIManager.unschedule = function(_, f) queue[f] = nil end
UIManager.nextTick = function() end
UIManager.setDirty = function(_, w, mode, r)
    if type(mode) == "function" then mode, r = mode() end
    dirty[#dirty + 1] = { mode, r, w }
end
UIManager.show = function(_, w) shown = w end
UIManager.close = function(_, w)
    if w.onCloseWidget then w:onCloseWidget() end
    if shown == w then shown = nil end
end
UIManager.getTopmostVisibleWidget = function() return shown end
Data.todayTasks = function() return {} end
StandScreen.weatherText = function() return "24° · Nublado" end
plug.standEvents = function() return {} end

local st, nt
local function screenAt(x, y) -- da imagem para a tela
    if nt.angle == 90 then return y, nt.dimen.w - 1 - x elseif nt.angle == 270 then return nt.dimen.h - 1 - y, x end
    return x, y
end
local function menuTap(text)
    st.menu = true
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do
        if c.text == text then
            local x, y = c.x + 10, c.y + 10
            if st:angle() == 90 then x, y = y, st.view_w - 1 - x
            elseif st:angle() == 270 then x, y = st.view_h - 1 - y, x end
            return st:onTapStand(nil, { pos = { x = x, y = y } })
        end
    end
    error("sem " .. text)
end
local function open(angle, dark)
    plug:setSetting("stand_angle", angle); plug:setSetting("stand_dark", dark)
    st = plug:openStand(); st:onShow()
    menuTap("Nota à mão")
    nt = st.over
    return nt
end
local function line(x0, y0, x1, y1)
    nt:rawDown(nt.canvas.x + x0, nt.canvas.y + y0); nt:rawMove(nt.canvas.x + x1, nt.canvas.y + y1); nt:rawUp()
end
local function tapOn(b)
    local x, y = screenAt(b.x + math.floor(b.w / 2), b.y + math.floor(b.h / 2))
    return nt:onTapNote(nil, { pos = { x = x, y = y } })
end
local function button(k) for _, b in ipairs(nt.buttons) do if b.action[k] then return b end end end
local function extent(p)
    local mx, my = 0, 0
    for _, s in ipairs(p.strokes) do
        for k = 1, #s - 1, 2 do mx, my = math.max(mx, s[k]), math.max(my, s[k + 1]) end
    end
    return mx, my
end
local function wipe() os.execute("rm -rf '" .. dir .. "'") end

for _, a in ipairs({ 0, 90, 270 }) do
    T.suite("7.20: nota no relógio de mesa, posição " .. a)
    wipe(); clock = base
    open(a)
    T.ok(nt and shown == nt and not st.menu, "o menu abre a folha")
    local L, cv = nt.dimen, nt.canvas
    T.eq(L.w .. "x" .. L.h, a == 0 and "600x800" or "800x600", "o tamanho da imagem")
    T.ok(cv.y >= nt.head_h and cv.w * cv.h >= 0.65 * L.w * L.h, "a folha embaixo da faixa, com quase toda a tela")
    for _, b in ipairs(nt.buttons) do
        T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= L.w and b.y + b.h <= L.h and b.h >= 48, "um botão cabe")
    end
    T.ok(nt.folded and plug:getSetting("handnote_fold") == nil, "a barra recolhida só aqui")
    local vx, vy = nt:view(screenAt(123, 45))
    T.ok(vx == 123 and vy == 45, "ida e volta do toque")
    line(20, 20, 200, 60)
    T.eq(#nt.page.strokes, 1, "escreve")
    dirty = {}; clock = clock + 60; st:onTick()
    local r = dirty[1][2]
    T.ok(#dirty == 1 and dirty[1][3] == nt and r.w * r.h == L.w * nt.head_h, "o minuto: só a faixa")
    nt:rawDown(cv.x + 10, cv.y + 100); dirty = {}; clock = clock + 60; st:onTick()
    T.eq(#dirty, 0, "no meio do traço, espera")
    nt:rawMove(cv.x + 90, cv.y + 100); nt:rawUp()
    T.ok(not nt.head_late and #dirty > 0, "e mostra no fim dele")

    -- a barra, as folhas de ajustes e o apagar
    tapOn(button("unfold")); T.ok(not nt.folded and plug:getSetting("handnote_fold") == nil, "a barra abre")
    T.ok(button("pen") and button("file") and #nt.buttons == 14, "sem o Sair: quem sai é o Fechar")
    for _, k in ipairs({ "pen", "eraser", "shapes", "settings", "pages", "file", "layers" }) do
        nt.panel = nil; nt:togglePanel(k)
        local pn, last = nt.panel, 0
        for _, it in ipairs(pn.items) do last = math.max(last, it.y + it.h, it.x + it.w - 10000) end
        T.ok(pn.y >= nt.head_h and pn.y + pn.h <= L.h and pn.x + pn.w <= L.w, k .. ": na tela")
        T.ok(last <= pn.y + pn.h, k .. ": nenhuma opção cortada")
    end
    for _, it in ipairs(nt.panel.items) do
        T.ok(not (it.cells and it.cells[1].action.set_side), "sem o lado da barra")
    end
    nt.panel = nil
    nt:press({ delete = true })
    local yes, no
    for _, c in ipairs(nt.panel.items[1].cells) do if c.action.drop then yes = c else no = c end end
    tapOn(no); T.ok(nt.panel == nil and #nt.page.strokes == 2, "Cancelar: a página fica")
    nt:savePage(true); nt:press({ delete = true })
    for _, c in ipairs(nt.panel.items[1].cells) do if c.action.drop then yes = c end end
    tapOn(yes); T.ok(#nt.page.strokes == 0 and #HN.list(dir) == 0, "Apagar: some do disco")

    line(20, 20, 200, 60); nt:onSuspend(); T.eq(#HN.list(dir), 1, "dormir: já no disco")
    tapOn(nt.back)
    T.ok(shown == nil and st.over == nil and not nt._blink_cb, "Fechar volta à hora")
    menuTap("Nota à mão"); nt = st.over
    T.eq(#nt.page.strokes, 1, "no mesmo dia, a mesma página")
    nt:onClose(); clock = base + 86400; menuTap("Nota à mão"); nt = st.over
    T.ok(#nt.page.strokes == 0 and nt.index == nil, "no dia seguinte, uma página nova")
    nt:onClose(); T.eq(#HN.list(dir), 1, "vazia, não é gravada")
    st:onCloseWidget()
end

T.suite("7.20: a página não encolhe ao mudar de posição")
wipe(); clock = base
local p = HN.new(584, 690)
for i = 0, 6 do HN.begin(p, 10 + i, 10 + i * 100, 3, 0); HN.extend(p, 560, 10 + i * 100); HN.finish(p) end
HN.save(dir, "2026-03-10-080000", p)
local x0, y0 = extent(p)
for _ = 1, 4 do
    open(90)
    T.ok(nt.index == nil, "não cabe sem reduzir: uma página nova, e a cheia fica como está")
    nt:openPage(1)
    T.ok(nt.page.scale and nt.page.scale < 1 and #nt.page.strokes >= 7, "em paisagem, a página inteira à vista")
    line(30, 30, 90, 40); nt:onClose(); st:onCloseWidget()
end
local q = HN.load(dir, "2026-03-10-080000")
local x1, y1 = extent(q)
T.ok(math.abs(x1 - x0) <= 1 and math.abs(y1 - y0) <= 1 and #q.strokes == 11, "quatro idas e voltas: o mesmo tamanho")
T.ok(q.w == 584 and q.h == 690, "e a mesma folha")
local same = HN.new(100, 100)
T.eq(HN.unfit(same), same, "sem redução: a própria página")

wipe(); p = HN.new(584, 672) -- o caderno em pé e o relógio deitado, escrevendo sempre no canto
HN.begin(p, 20, 20, 3, 0); HN.extend(p, 560, 20); HN.finish(p); HN.save(dir, "2026-03-10-080000", p)
for i = 1, 6 do
    local w, h = 784, 434
    if i % 2 == 0 then w, h = 584, 672 end
    q = HN.load(dir, "2026-03-10-080000", w, h)
    HN.begin(q, w * 0.5, h * 0.8, 3, 0); HN.extend(q, w * 0.95, h * 0.95); HN.finish(q)
    HN.save(dir, "2026-03-10-080000", q)
end
local s1 = HN.load(dir, "2026-03-10-080000").strokes[1]
T.ok(math.abs(s1[#s1 - 1] - s1[1] - 540) <= 2, "entre o relógio e o caderno: o primeiro traço não muda")

T.suite("7.20: sem o toque direto, a faixa da hora não risca")
for _, a in ipairs({ 0, 90, 270 }) do
    wipe(); open(a)
    local function drag(ax, ay, bx, by)
        local x, y = screenAt(ax, ay); nt:onTouchNote(nil, { pos = { x = x, y = y } })
        x, y = screenAt(bx, by); nt:onPanNote(nil, { pos = { x = x, y = y } }); nt:onPanReleaseNote(nil, {})
    end
    nt.raw = nil
    drag(60, 20, 300, 25); T.eq(#nt.page.strokes, 0, a .. ": na faixa, nada")
    local cv = nt.canvas
    drag(cv.x + 40, cv.y + 40, cv.x + 200, cv.y + 60); T.eq(#nt.page.strokes, 1, a .. ": na folha, risca")
    tapOn(nt.back); T.ok(st.over == nil, a .. ": e o Fechar responde"); st:onCloseWidget()
end

T.suite("7.20: a palma da mão em paisagem")
for _, a in ipairs({ 0, 90, 270 }) do
    wipe(); open(a)
    local got = {}
    local gd = { getContact = function() end, feedEvent = function(_, t) got = t end }
    local tv = function(ms) return { sec = math.floor(ms / 1000), usec = ms % 1000 * 1000 } end
    local r = Raw.install(nt, { input = { gesture_detector = gd } }, nil)
    local function at(slot, id, x, y, ms) -- x, y na folha
        local sx, sy = screenAt(nt.canvas.x + x, nt.canvas.y + y)
        return { slot = slot, id = id, x = sx, y = sy, timev = tv(ms) }
    end
    gd:feedEvent({ at(0, 1, 200, 300, 1000) }) -- a mão, embaixo
    gd:feedEvent({ at(0, 1, 203, 302, 1300) })
    gd:feedEvent({ at(1, 2, 180, 100, 1600) }) -- o dedo, em cima
    for i = 1, 10 do gd:feedEvent({ at(1, 2, 180 + i * 8, 100, 1600 + i * 20) }) end
    gd:feedEvent({ { slot = 1, id = -1, timev = tv(2000) } }); gd:feedEvent({ { slot = 0, id = -1, timev = tv(2100) } })
    local _, low = extent(nt.page)
    T.ok(#nt.page.strokes == 1 and low < 150, a .. ": escreve o dedo, não a mão")
    Raw.uninstall(r); nt:onClose(); st:onCloseWidget()
end

T.suite("7.20: tema, Pomodoro e fechar por fora")
wipe(); open(0, true); T.eq(nt.c.dark, true, "o tema é o do relógio"); nt:onClose(); st:onCloseWidget()
open(90, false); T.ok(not nt.c.dark, "claro"); nt:onClose()
st._invert = true; menuTap("Nota à mão"); nt = st.over; st._invert = nil
T.ok(not nt.c.dark, "aberta enquanto o relógio pisca: o tema de sempre"); nt:onClose()
Focus.start(st); st:changed(); menuTap("Nota à mão"); nt = st.over
clock = clock + 25 * 60; st:onTick()
T.ok(st.focus.step == "pause" and nt._blink_cb and not st._blink, "fim do foco: a faixa pisca, a folha não")
line(20, 20, 60, 20); T.eq(#nt.page.strokes, 1, "e dá para escrever")
local n = 0
while nt._blink_cb and n < 20 do n = n + 1; nt._blink_cb() end
T.ok(n == Note.BLINKS + 1 and not nt.head_inv, "poucas vezes, e volta às cores certas")
clock = clock + 5 * 60; st:onTick(); T.eq(st.focus.step, "wait", "a pausa terminou")
nt:onClose(); T.ok(st.menu and st.menu.focus, "de volta à hora, o aviso espera um toque")
menuTap("Nota à mão"); nt = st.over; line(5, 5, 50, 5); clock = clock + 90 * 60; st:onResume()
T.ok(nt.page and st.over == nt, "acordar com a folha aberta")
st:onCloseWidget(); nt:onCloseWidget(); T.ok(#HN.list(dir) >= 1, "tudo fechado de uma vez: a tinta fica")
local init = UI.NoteScreen.init
UI.NoteScreen.init = function() error("estragado") end
open(0); T.ok(st.over == nil and not st.closed, "a folha com erro: o relógio continua")
UI.NoteScreen.init = init; st:onCloseWidget()

T.suite("7.20: arquivo que não abre, toque solto e piscada")
local today = "2026-03-10-090000"
local function put(id, text)
    os.execute("mkdir -p '" .. dir .. "'")
    local f = assert(io.open(dir .. "/" .. id .. ".tinta", "wb")); f:write(text); f:close()
end
local function has(name) local f = io.open(dir .. "/" .. name, "rb"); if f then f:close() end; return f ~= nil end
wipe(); clock = base; put(today, "estragado")
open(0); T.eq(nt.id, today, "abre na página de hoje")
nt:onClose(); T.ok(has(today .. ".tinta"), "só abrir e fechar não apaga o que não deu para ler")
st:onCloseWidget(); open(0); line(20, 20, 200, 60); nt:onClose()
T.ok(has(today .. ".tinta.ruim") and #HN.load(dir, today).strokes == 1, "escrever guarda o arquivo ruim ao lado")
st:onCloseWidget()
T.eq(HN.deserialize("repouso-tinta 1 580 600\n99999999 1,1 9,9\n").strokes[1].w, 100, "largura estragada: com teto")
wipe(); put("2026-03-09-090000", "repouso-tinta 1 580 600\n3 1,1 9,9\n")
local load_, reads = HN.load, 0
HN.load = function(...) reads = reads + 1; return load_(...) end
open(0); HN.load = load_
T.ok(reads == 0 and nt.index == nil, "a página de ontem não é lida só para abrir uma nova")
nt:onClose(); st._invert = true
nt = Note.open(st); T.eq(nt:isDark(), st:isDarkTheme(), "aberta durante a piscada: o tema de sempre")
nt.paintHead = function() error("estragado") end
nt:blinkHead(); T.ok(pcall(nt._blink_cb), "um erro na piscada não sai do temporizador")
nt.paintHead = nil; nt:onClose(); st:onCloseWidget()

os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = keep.sched, keep.un, keep.dirty
UIManager.show, UIManager.close, UIManager.nextTick = keep.show, keep.close, keep.next
UIManager.getTopmostVisibleWidget = keep.top
Data.todayTasks, StandScreen.weatherText, plug.standEvents = keep.today, keep.weather, nil
for _, k in ipairs({ "stand_angle", "stand_dark" }) do plug:setSetting(k, nil) end
os.execute("rm -rf '" .. root .. "'")
