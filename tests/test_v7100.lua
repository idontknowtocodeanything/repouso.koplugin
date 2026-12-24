-- 7.10: a palma apoiada, zoom e mover, camadas, a nota à mão no painel e o
-- relógio de mesa.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7100"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local HN = require("repouso_handnote")
local L = HN.Layers
local UI = require("repouso_handnote_ui")
local Raw = require("repouso_handnote_raw")

-- ---------------------------------------------------------------- a palma
-- `snow`: o Kindle Basic 3, que não avisa quando só um dedo sai
local function rig(snow)
    local o = { log = {}, undo = 0, strokes = 0, dropped = 0, contacts = {}, taps = {} }
    local gd = {}
    function gd:getContact(s) return o.contacts[s] end
    function gd:dropContact(c) o.contacts[c.slot] = nil; o.dropped = o.dropped + 1 end
    function gd:feedEvent(tevs)
        for _, t in ipairs(tevs) do
            if t.id < 0 then
                if o.contacts[t.slot] then o.taps[#o.taps + 1] = t.slot end
                o.contacts[t.slot] = nil
            else o.contacts[t.slot] = { slot = t.slot } end
        end
    end
    function gd.dropContacts() end
    local owner = { rawCanOwn = function(_, _, y) return y < 700 end,
        rawDown = function(_, x, y) o.log[#o.log + 1] = "D" .. x .. "," .. y end,
        rawMove = function(_, x, y) o.last = x .. "," .. y end,
        rawUp = function(_, cancel) o.log[#o.log + 1] = cancel and "X" or "U"; if not cancel then o.strokes = o.strokes + 1 end end,
        rawFlush = function() end, rawUndo = function() o.undo = o.undo + 1 end,
        rawPinchStart = function() o.log[#o.log + 1] = "P" end, rawPinch = function() o.pinched = true end,
        rawPinchEnd = function() if o.pinched then o.log[#o.log + 1] = "p" end; o.pinched = nil end }
    o.r = Raw.install(owner, { input = { gesture_detector = gd, snow_protocol = snow } }, nil)
    local ev = {}
    function o.frame(t, list)
        local mt = {}
        for _, e in ipairs(list) do
            local s = ev[e[1]] or { slot = e[1] }
            ev[e[1]] = s
            s.id, s.timev = e[2], { sec = math.floor(t / 1000), usec = (t % 1000) * 1000 }
            if e[3] then s.x, s.y = e[3], e[4] end
            mt[#mt + 1] = s
        end
        gd:feedEvent(mt)
    end
    function o.logs() return table.concat(o.log, " ") end
    return o
end

T.suite("7.10: a palma apoiada antes de escrever")
for _, snow in ipairs({ false, true }) do
    local tag = snow and "Kindle Basic 3: " or "outros: "
    local o = rig(snow)
    -- a mão pousa e fica; o dedo escreve três letras
    for t = 0, 600, 20 do o.frame(1000 + t, { { 0, 0, 400 + (t / 200) % 2, 600 } }) end
    T.eq(#o.log, 0, tag .. "a mão parada não desenha")
    local t = 1700
    for k = 1, 3 do
        for i = 0, 10 do o.frame(t + i * 15, { { 0, 0, 400, 601 }, { 1, 1, 200 + k * 40 + i * 2, 300 + i * 3 } }) end
        t = t + 165
        if not snow then o.frame(t, { { 1, -1 } }) end
        for i = 1, 8 do o.frame(t + i * 15, { { 0, 0, 400, 601 + i % 2 } }) end -- só a mão continua
        t = t + 140
    end
    T.eq(o.strokes, 3, tag .. "três letras, três traços")
    T.eq(o.log[1], "D240,300", tag .. "no lugar do dedo, não no da mão")
    T.ok(not o.logs():find("X"), tag .. "nada cancelado")
    if snow then o.frame(t, { { 0, -1 }, { 1, -1 } }) else o.frame(t, { { 0, -1 } }) end
    T.eq(o.strokes, 3, tag .. "a mão levanta: nenhum ponto")
    T.eq(o.undo, 0, tag .. "nem desfaz")
    T.ok(next(o.r.c) == nil or snow, tag .. "nada fica preso")
end

T.suite("7.10: outros jeitos de apoiar a mão")
local o = rig(true)
-- a mão pousa junto com o dedo (quase ao mesmo tempo)
o.frame(1000, { { 0, 0, 420, 600 } })
for i = 0, 10 do o.frame(1040 + i * 15, { { 0, 0, 420, 600 }, { 1, 1, 200 + i * 5, 300 } }) end
o.frame(1220, { { 0, -1 }, { 1, -1 } })
T.eq(o.logs(), "D200,300 U", "mão e dedo juntos: o traço é do dedo")
o = rig(true)
-- a mão escorrega um pouco antes de o dedo chegar
for i = 0, 12 do o.frame(1000 + i * 20, { { 0, 0, 420 + i * 2, 600 } }) end
for i = 0, 10 do o.frame(1300 + i * 15, { { 0, 0, 444, 600 }, { 1, 1, 200 + i * 5, 300 } }) end
o.frame(1500, { { 0, -1 }, { 1, -1 } })
T.eq(o.strokes, 1, "a mão que escorregou não deixa risco")
T.ok(o.logs():find("X D200,300", 1, true), "o risco dela some e o dedo escreve")
o = rig(true)
-- a mão na barra das páginas (fora da folha)
for i = 0, 10 do o.frame(1000 + i * 20, { { 0, 0, 300, 760 } }) end
for i = 0, 10 do o.frame(1300 + i * 15, { { 0, 0, 300, 760 }, { 1, 1, 200 + i * 5, 300 } }) end
T.eq(o.dropped, 1, "a mão sai dos gestos")
o.frame(1500, { { 0, -1 }, { 1, -1 } })
T.eq(#o.taps .. " " .. o.strokes, "0 1", "e não aperta ‹ › + ao levantar")
o = rig(true)
-- com a mão na folha, um toque num botão
for i = 0, 20 do o.frame(1000 + i * 20, { { 0, 0, 420, 600 } }) end
o.frame(1420, { { 0, 0, 420, 600 }, { 1, 1, 100, 750 } })
o.frame(1440, { { 0, 0, 420, 600 }, { 1, 1, 100, 750 } })
for i = 1, 6 do o.frame(1440 + i * 20, { { 0, 0, 420, 600 + i % 2 } }) end
T.eq(#o.taps, 1, "o botão responde com a mão ainda apoiada")
T.eq(#o.log, 0, "sem riscar")

T.suite("7.10: dois dedos")
o = rig(true)
o.frame(1000, { { 0, 0, 200, 300 } }); o.frame(1030, { { 0, 0, 200, 300 }, { 1, 1, 320, 290 } })
o.frame(1120, { { 0, -1 }, { 1, -1 } })
T.eq(o.undo .. " " .. #o.log, "1 0", "tocam e saem: desfaz, sem ponto")
for i = 0, 12 do o.frame(2000 + i * 15, { { 0, 0, 200 - i * 4, 300 }, { 1, 1, 320 + i * 4, 290 } }) end
o.frame(2300, { { 0, -1 }, { 1, -1 } })
T.eq(o.logs(), "P p", "os dois andam: zoom e mover, sem riscar")
for i = 0, 12 do o.frame(3000 + i * 15, { { 0, 0, 200 + i * 3, 300 } }) end
o.frame(3300, { { 0, -1 } })
T.eq(o.strokes, 1, "e depois a escrita continua")

-- ---------------------------------------------------------------- zoom
T.suite("7.10: zoom e mover")
local function at(scr, x, y) return { x = scr.canvas.x + x, y = scr.canvas.y + y } end
local function draw(scr, x, y, n)
    scr:startStroke(at(scr, x, y))
    for i = 1, n or 10 do scr:moveTo(at(scr, x + i * 9, y + (i % 2) * 5)) end
    scr:endStroke()
end
local scr = UI.NoteScreen:new{ plugin = plug }
local cv = scr.canvas
T.eq(scr.z, 1, "começa a 100%")
T.ok(scr:stripHit(at(scr, cv.w - 10, 10)) == nil, "sem os botões do canto")
scr:press({ zoom_bar = true })
T.ok(scr:stripHit(at(scr, cv.w - 10, 10)), "a lupa mostra os botões")
T.ok(not scr:rawCanOwn(cv.x + cv.w - 10, cv.y + 10), "e neles o dedo não risca")
scr:press({ hand = true })
T.eq(scr.tool, "pen", "Mover não liga a 100%")
scr:press({ zoom_in = true }); scr:press({ zoom_in = true })
T.eq(scr.z, 2, "+ duas vezes: 200%")
local mx, my = scr:toPage(at(scr, cv.w / 2, cv.h / 2))
T.ok(math.abs(mx - cv.w / 2) < 1 and math.abs(my - cv.h / 2) < 1, "o meio da folha fica no meio")
scr.stab = 1
draw(scr, 100, 100)
local s = scr.page.strokes[1]
T.eq(s[1], (100 + scr.vx) / 2, "o traço vai para o lugar certo da página")
T.eq(s[#s - 1] - s[1], 45, "e na metade do tamanho")
scr:press({ hand = true })
T.eq(scr.tool, "hand", "Mover liga com zoom")
local vx = scr.vx
scr:startStroke(at(scr, 300, 300)); scr:moveTo(at(scr, 260, 280)); scr:endStroke()
T.eq(scr.vx - vx, 40, "a folha anda com o dedo")
T.eq(#scr.page.strokes, 1, "sem riscar")
T.ok(scr.pan == nil, "e a foto da folha é solta no fim")
for _ = 1, 5 do scr:startStroke(at(scr, 10, 10)); scr:moveTo(at(scr, 400, 400)); scr:endStroke() end
T.eq(scr.vx .. "," .. scr.vy, "0,0", "não passa da borda")
scr:press({ zoom_fit = true })
T.eq(scr.z .. scr.tool, "1pen", "a porcentagem volta a 100% e à caneta")
scr:rawPinchStart(200, 300, 300, 300); scr:rawPinch(150, 300, 350, 300); scr:rawPinchEnd()
T.eq(scr.z, 2, "abrir dois dedos dá zoom")
scr:rawPinchStart(200, 300, 300, 300); scr:rawPinch(180, 280, 280, 280); scr:rawPinchEnd()
T.eq(scr.z, 2, "os dois juntos só movem")
local id = scr.id
scr:savePage(true)
local back = HN.load(root .. "/maos", id, cv.w, cv.h)
T.eq(back.strokes[1][1], s[1], "a posição de quarto de pixel volta do arquivo")
scr:press({ new = true })
T.eq(scr.z, 1, "outra página: 100%")
scr:onClose(); scr:onCloseWidget()

T.suite("7.10: nada fora da folha")
scr = UI.NoteScreen:new{ plugin = plug }
draw(scr, 5, 5, 40)
scr.z = 3; scr:viewChanged()
local c0, out = scr.canvas, 0
local real = scr.frame
scr.frame = setmetatable({ paintRect = function(_, x, y, w, h)
    if x < c0.x or y < c0.y or x + w > c0.x + c0.w or y + h > c0.y + c0.h or w <= 0 or h <= 0 then out = out + 1 end
end, viewport = function() error("o viewport do KOReader pinta fora do recorte") end }, { __index = real })
scr:paintCanvas(); scr:paintCanvas(-20, 30, 90, 5000); scr:paintCanvas(900, 900, 10, 10)
scr:drawPiece(-50, -50, 900, 900)
T.eq(out, 0, "com zoom, papel e traços param na borda da folha")
scr.frame = real
scr:onClose(); scr:onCloseWidget()

-- ---------------------------------------------------------------- camadas
T.suite("7.10: camadas")
local p = HN.new(500, 600)
local function dot(x) HN.begin(p, x, 50, 4); HN.finish(p) end
dot(10)
T.ok(p.layers == nil and not HN.serialize(p):find("camada"), "sem camadas: o arquivo de sempre")
T.ok(L.add(p), "uma camada nova")
dot(200)
T.eq(L.count(p) .. " " .. tostring(p.strokes[2].l), "2 2", "o traço vai para ela")
HN.eraseAt(p, 10, 50, 15, {})
T.eq(#p.strokes, 2, "a borracha não toca a de baixo")
L.toggle(p, 2)
T.eq(#L.visible(p), 1, "oculta: fica fora do desenho")
local q = HN.deserialize(HN.serialize(p))
T.eq(L.count(q) .. " " .. q.layer .. " " .. #L.visible(q), "2 2 1", "o arquivo guarda as camadas, a atual e a oculta")
T.ok(L.show(p) and #L.visible(p) == 2, "escrever nela a mostra de novo")
HN.pushOp(p, L.mergeDown(p))
T.eq(L.count(p) .. " " .. tostring(p.strokes[2].l), "1 nil", "Juntar: tudo na de baixo")
HN.undo(p)
T.eq(L.count(p) .. " " .. p.strokes[2].l, "2 2", "e o desfazer separa")
HN.redo(p); T.eq(L.count(p), 1, "refazer junta"); HN.undo(p)
HN.pushOp(p, L.remove(p))
T.eq(#p.strokes .. " " .. L.count(p), "1 1", "Apagar tira a camada e a tinta dela")
HN.undo(p); T.eq(#p.strokes, 2, "e o desfazer traz de volta")
L.select(p, 1); L.move(p, 1)
T.eq(p.layers[2].id, 1, "Subir troca a ordem")
T.ok(not L.covered(p), "a de cima não tem ninguém por cima")
for _ = 1, 9 do L.add(p) end
T.eq(L.count(p), 5, "no máximo cinco")
q = HN.refit(p, 10, 10)
T.eq(L.count(q), 5, "a folha menor mantém as camadas")
scr = UI.NoteScreen:new{ plugin = plug }
draw(scr, 50, 100)
scr:press({ layers = true })
T.eq(scr.panel and scr.panel.kind, "layers", "Arquivo › Camadas abre a folha")
scr:press({ add_layer = true }, true)
T.ok(scr.panel and scr.panel.kind == "layers", "que continua aberta")
scr.panel = nil
scr:press({ info = true })
T.eq(scr.panel and scr.panel.kind, "layers", "com camadas, a data embaixo também abre")
local pn = scr.panel
T.ok(pn.y + pn.h <= scr.canvas.y + scr.canvas.h, "e cabe na folha")
scr.panel = nil
scr:onClose(); scr:onCloseWidget()

-- ---------------------------------------------------------------- painel
T.suite("7.10: a nota à mão no painel")
local V = require("repouso_view")
plug:applyMode("handnote", nil, "panel")
T.eq(plug:panelTemplate(), "handnote", "o modelo Nota à mão vale no painel")
local ctx = plug:buildContext("standby")
T.ok(ctx.handnote and ctx.handnote.bb, "o painel recebe a imagem")
T.ok(ctx.handnote.bb ~= Dashboard._lock_handnote.bb, "uma cópia (a do bloqueio pode ser trocada)")
T.ok(plug:buildContext("standby").handnote == ctx.handnote, "feita uma vez por página")
ctx.page = "today"
local view = V.build(ctx)
local opens
for _, h in ipairs(view.repouso_hits or {}) do if h.action and h.action.note == ctx.handnote.rel then opens = true end end
T.ok(opens, "tocar abre essa página no caderno")
local sig = view.repouso_sig
plug:prepareLockHandnote(true)
local ctx2 = plug:buildContext("standby"); ctx2.page = "today"
T.ok(V.build(ctx2).repouso_sig ~= sig, "a página mudou: o painel atualiza a tela toda")
os.execute("rm -rf '" .. root .. "/maos'")
ctx = plug:buildContext("standby"); ctx.page = "today"
view = V.build(ctx)
opens = nil
for _, h in ipairs(view.repouso_hits or {}) do if h.action and h.action.handnote then opens = true end end
T.ok(ctx.handnote == nil and opens, "sem nota ainda: um convite para escrever")
plug:applyMode("sheet", nil, "panel")
T.ok(not plug:shows("standby", "handnote"), "Dia em faixas: desligada de início")
plug:setSetting("day_panel", { "weather", "agenda", "handnote" }); plug:applyModes()
T.ok(plug:shows("standby", "handnote"), "e dá para ligar a faixa")
plug:setSetting("day_panel", nil); plug:applyMode("full", nil, "panel")

-- ---------------------------------------------------------------- relógio de mesa
T.suite("7.10: relógio de mesa")
local PS = require("pluginshare")
local UIManager = require("ui/uimanager")
local scheduled
local o_in, o_un = UIManager.scheduleIn, UIManager.unschedule
UIManager.scheduleIn = function(_, secs, cb) scheduled = { secs, cb } end
UIManager.unschedule = function(_, cb) if scheduled and scheduled[2] == cb then scheduled = nil end end
local st = plug:openStand()
T.ok(st and st[1], "monta")
st:onShow()
T.ok(scheduled and scheduled[1] > 0 and scheduled[1] <= 60.3, "marca a virada do minuto")
T.ok(PS.pause_auto_suspend, "o Kindle não bloqueia")
local tick = scheduled[2]
tick()
T.ok(st.minutes == 1 and scheduled ~= nil, "a cada minuto, de novo")
local S = require("stubs")
if type(S) == "table" then
    S.battery = 9; tick()
    T.ok(not PS.pause_auto_suspend, "bateria fraca: volta a bloquear")
    S.battery = nil
end
for _, style in ipairs({ "classic", "flip" }) do
    for _, a in ipairs({ 0, 90, 270 }) do
        plug:setSetting("stand_style", style); plug:setSetting("stand_angle", a)
        T.ok(pcall(st.changed, st), style .. " " .. a)
        T.eq(st.view_w, a == 0 and 600 or 800, "a largura certa")
    end
end
plug:setSetting("stand_style", nil); plug:setSetting("stand_angle", nil)
-- 7.10.1: o arranjo do EinkDashboard
local function said(w, acc)
    acc = acc or {}
    if type(w) == "table" then
        if type(w.text) == "string" then acc[#acc + 1] = w.text end
        for _, k in ipairs(w) do said(k, acc) end
    end
    return acc
end
st.weatherText = function() return "24° · Nublado" end
plug:setSetting("weather_city", "Cidade Inventada, Brasil"); st:changed()
local words = table.concat(said(st), "|")
T.ok(words:find("Cidade Inventada", 1, true) and not words:find("Brasil", 1, true) and words:find("24° · Nublado", 1, true), "a cidade e o clima embaixo")
plug:setSetting("weather_city", nil); st:changed()
T.ok(table.concat(said(st), "|"):find("24° · Nublado", 1, true), "sem cidade: só o clima")
st.weatherText = function() return nil end
T.ok(pcall(st.changed, st), "sem clima: sem rodapé")
plug:setSetting("stand_style", "module"); st:changed()
T.ok(st:style() == "classic" and not table.concat(said(st), "|"):find("HORA LOCAL", 1, true), "7.20: Módulos saiu")
plug:setSetting("stand_style", nil)
-- 7.10.2: o menu é desenhado no próprio relógio e gira com ele
local function cellOf(text)
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do if c.text == text then return c end end
end
--- toca na casa `text`: do ponto da imagem deitada para o da tela
local function press(text)
    local c = assert(cellOf(text), text)
    local x, y, a = c.x + math.floor(c.w / 2), c.y + math.floor(c.h / 2), st:angle()
    if a == 90 then x, y = y, st.view_w - 1 - x elseif a == 270 then x, y = st.view_h - 1 - y, x end
    T.ok(x >= 0 and y >= 0 and x < 600 and y < 800, text .. ": dentro da tela")
    st:onTapStand(nil, { pos = { x = x, y = y } })
end
for _, a in ipairs({ 0, 90, 270 }) do
    plug:setSetting("stand_angle", a); st:changed()
    -- 7.20: pelo botão, no canto de cima
    local bx, by = st._btn.x + 5, st._btn.y + 5
    if a == 90 then bx, by = by, st.view_w - 1 - bx elseif a == 270 then bx, by = st.view_h - 1 - by, bx end
    st:onTapStand(nil, { pos = { x = bx, y = by } })
    T.ok(st.menu, a .. ": o botão abre o menu")
    local box, cells = st:menuLayout()
    T.ok(box.x >= 0 and box.y >= 0 and box.x + box.w <= st.view_w and box.y + box.h <= st.view_h, a .. ": o menu cabe")
    local fits = true
    for _, c in ipairs(cells) do fits = fits and c.h >= 48 and c.y + c.h <= box.y + box.h and c.x + c.w <= box.x + box.w end
    T.ok(fits, a .. ": casas grandes e dentro da janela")
    press("Placas"); T.eq(plug:getSetting("stand_style"), "flip", a .. ": Placas")
    T.ok(st:isBold() and not cellOf("Módulos"), "Placas: em negrito")
    plug:setSetting("stand_bold", true) -- 7.16: a escolha de antes não vale mais
    press("Clássico"); T.ok(not st:isBold() and not cellOf("Negrito") and not cellOf("Letra fina"), "Clássico: sempre em letra fina")
    press("Fechar"); T.ok(not st.menu, a .. ": Fechar")
    plug:setSetting("stand_bold", nil); plug:setSetting("stand_style", nil)
end
plug:setSetting("stand_angle", 90); st:changed(); st.menu = true
press("Girar"); press("Girar"); T.ok(st:angle() == 0 and st.menu, "mudar a posição: o menu continua, em pé")
st:onTapStand(nil, { pos = { x = 2, y = 2 } }); T.ok(not st.menu, "tocar fora fecha")
st.menu = true; st:onClose(); T.ok(not st.menu and not st.closed, "Voltar fecha o menu, não o relógio")
local before = plug:isDarkRender()
st.menu = true; press("Escuro"); T.ok(st:isDark() and plug:isDarkRender() == before, "o tema é só dele")
-- 7.11: só a área que mudou; o próximo compromisso; só a hora
do
    st.menu = nil
    local date, time, dirty = os.date, os.time, UIManager.setDirty
    local base = time{ year = 2026, month = 3, day = 10, hour = 12, min = 0 }
    local clock, areas = base, {}
    os.date = function(f, t2) return date(f, t2 or clock) end -- luacheck: ignore
    os.time = function(t2) return t2 and time(t2) or clock end -- luacheck: ignore
    UIManager.setDirty = function(_, _, mode, r) areas[#areas + 1] = { mode, r } end
    local timers = {}
    local sin, sun = UIManager.scheduleIn, UIManager.unschedule
    UIManager.scheduleIn = function(_, s, f) timers[f] = s end
    UIManager.unschedule = function(_, f) timers[f] = nil end
    local evs = { { start = base + 86400, summary = "Café da manhã" }, { start = base + 7200, all_day = true, summary = "Feriado" },
        { start = base + 120, summary = "Reunião" }, { start = base - 60, summary = "Já começou" } }
    plug.standEvents = function() return evs end
    local enabled = plug.sectionEnabled
    plug.sectionEnabled = function(p, k) return k == "agenda" or enabled(p, k) end
    plug:setSetting("countdown_list", { { date = "2026-03-20", title = "Viagem" } })
    st._events_at, st.minutes = nil, 0
    T.eq(st:nextText(), "12:02 · Reunião", "o mais perto que ainda não começou, sem os de dia todo")
    clock = base + 200
    T.eq(st:nextText(), "amanhã 12:00 · Café da manhã", "depois, o de amanhã")
    evs[1].start = base + 3 * 86400
    T.eq(st:nextText(), "Viagem · faltam 10 dias", "sem compromisso até amanhã: a contagem regressiva")
    plug:setSetting("countdown_list", nil)
    T.eq(st:nextText(), nil, "nada: sem linha")
    plug.standEvents = function() error("arquivo ruim") end
    st._events_at = nil
    T.eq(st:nextText(), nil, "agenda com erro: sem linha, o relógio segue")
    plug.standEvents = function() return {} end
    for _, a in ipairs({ 0, 90, 270 }) do
        plug:setSetting("stand_angle", a); clock = base; st.minutes = 0; st:changed()
        clock, areas = clock + 60, {}; tick()
        T.ok(#areas == 1 and areas[1][1] == "ui", a .. ": uma área por minuto")
        local r = areas[1][2]
        T.ok(r and r.w * r.h < 600 * 800 * 0.7 and r.x >= 0 and r.y >= 0 and r.x + r.w <= 600 and r.y + r.h <= 800, a .. ": só a da hora, dentro da tela")
        st.minutes = 14; clock, areas = clock + 60, {}; tick(); T.eq(areas[1][1], "flashui", a .. ": 15 min: pisca só a hora")
        st.minutes = 59; clock, areas = clock + 60, {}; tick()
        T.ok(areas[1][1] == "full" and not areas[1][2], a .. ": de hora em hora, a tela toda")
    end
    require("stubs").battery = 61; st.minutes = 1; clock, areas = clock + 60, {}; tick()
    T.eq(#areas, 2, "a bateria mudou: a faixa de cima também")
    plug:setSetting("stand_minimal", true); st:changed()
    T.ok(not table.concat(said(st), "|"):find("61%", 1, true), "Só a hora: sem data nem bateria")
    -- 7.16: as placas não viram mais: uma área só, sem quadros no meio
    plug:setSetting("stand_style", "flip"); plug:setSetting("stand_flip", true); st:changed(); st.minutes = 1
    clock, areas = clock + 60, {}; tick()
    T.ok(#areas == 1 and areas[1][1] == "ui", "Placas: só a área da hora")
    st.menu = true
    for _, k in ipairs({ "stand_next", "stand_minimal", "stand_flip", "stand_style", "stand_angle" }) do plug:setSetting(k, nil) end
    plug.standEvents, plug.sectionEnabled = nil, nil
    require("stubs").battery = nil
    os.date, os.time, UIManager.setDirty, UIManager.scheduleIn, UIManager.unschedule = date, time, dirty, sin, sun -- luacheck: ignore
    st:changed()
end
local closed; local o_close = UIManager.close
UIManager.close = function(_, w) closed = w end
press("Sair do relógio"); UIManager.close = o_close
T.ok(closed == st, "Sair do relógio")
plug:setSetting("stand_style", "flip")
local pdlg = plug:showClockPicker()
T.eq(pdlg.title, "Relógio do painel", "a janela do painel é só dele")
pdlg.buttons[1][3].callback()
T.eq(plug:getSetting("clock_style") .. " " .. plug:getSetting("stand_style"), "module flip", "e não muda o de mesa")
plug:setSetting("clock_style", nil); plug:setSetting("stand_dark", nil); plug:setSetting("stand_style", nil); plug:setSetting("stand_angle", nil)
st:onCloseWidget()
T.ok(scheduled == nil and not PS.pause_auto_suspend, "fechou: nada marcado, e o bloqueio volta")
tick()
T.ok(scheduled == nil, "nem depois")
UIManager.scheduleIn, UIManager.unschedule = o_in, o_un
plug.hasSources = function() return true end -- 7.24: sem nada configurado, é a configuração guiada
local more = plug:showPanelMore()
plug.hasSources = nil
local found
for _, r in ipairs(more.buttons) do for _, b in ipairs(r) do if b.text == "Relógio de mesa" then found = true end end end
T.ok(found, "o botão está em Mais")
local asked
local o_ref = plug.refreshAll
plug.refreshAll = function(_, silent) asked = silent end
T.eq(more.buttons[1][1].text, "Atualizar agora", "Mais: atualizar é o primeiro")
more.buttons[1][1].callback()
T.ok(asked == false, "e baixa tudo, pedindo o Wi-Fi se preciso")
plug.refreshAll = o_ref

-- ---------------------------------------------------------------- tarefas
T.suite("7.10: o Dia sem espaço vazio nas tarefas")
local function texts(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, k in ipairs(w) do texts(k, acc) end
    return acc
end
local nowt = os.time{ year = 2026, month = 12, day = 22, hour = 23, min = 26 }
local function day(n, extra)
    local tl = { total = n, group = {} }
    for i = 1, math.min(n, 12) do
        tl[i] = { title = "Tarefa " .. i }
        tl.group[i] = i == 1 and "Para hoje" or i < 7 and "Próximas ações" or "Caixa de entrada"
    end
    local c = { now = nowt, mode = "screensaver", template = "sheet", locked_clock = "clock", show_agenda = true,
        weather = { current = { temp = 27, code = 2 }, daily = {} },
        events = { { start = nowt - 80000, finish = nowt + 2000, all_day = true, summary = "Regar a planta" } },
        sheet_tasks = tl, sheet_book = { title = "Um Livro Inventado", percent = 0.57 } }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
local function shownTasks(all) local n = 0; for _ in all:gmatch("Tarefa %d+") do n = n + 1 end; return n end
local h = 760
local g = V._buildSheetTemplate(day(8), 540, h)
local all = table.concat(texts(g), "|")
T.ok(shownTasks(all) >= 4, "agenda curta: mais tarefas (" .. shownTasks(all) .. ")")
T.ok(all:find("Próximas ações", 1, true), "cada grupo com o seu nome")
T.ok(all:find("Um Livro Inventado", 1, true), "o livro continua embaixo")
local n = shownTasks(all)
T.ok(n == 8 or all:find("+" .. (8 - n), 1, true), "e o + conta só o que faltou")
T.ok(V.heightOf(g[1][1]) <= h, "sem passar da tela")
local evs = {}
for i = 1, 9 do evs[i] = { start = nowt + i * 60, finish = nowt + i * 60 + 60, summary = "Evento " .. i } end
local busy = V._buildSheetTemplate(day(8, { events = evs }), 540, h)
T.ok(V.heightOf(busy[1][1]) <= h and table.concat(texts(busy), "|"):find("Evento 3", 1, true), "agenda cheia: mantém o lugar dela")
T.ok(pcall(V._buildSheetTemplate, day(30), 540, 760), "doze tarefas ou mais")

T.suite("7.10.2: tamanho e negrito do relógio do painel")
do
    local DV = require("repouso_view")
    local function big(w, best)
        if type(w) ~= "table" then return best end
        if type(w.text) == "string" and w.text:match("^%d%d:?%d?%d?$") and w.face and (not best or w.face.size > best.size) then best = w.face end
        for _, k in ipairs(w) do best = big(k, best) end
        return best
    end
    for _, tpl in ipairs({ "sheet", "full" }) do
        for _, style in ipairs({ "classic", "flip", "module" }) do
            local got = {}
            for _, size in ipairs({ "small", "medium", "large" }) do
                local c = plug:buildContext("standby")
                c.page, c.template, c.clock_style, c.clock_size, c.clock_bold, c.locked_clock = "today", tpl, style, size, true, "clock"
                local ok, v = pcall(DV.build, c)
                local f = ok and big(v)
                got[#got + 1] = f and f.size or 0
            end
            T.ok(got[1] > 0 and got[1] < got[2] and got[2] < got[3], tpl .. " " .. style .. ": " .. table.concat(got, " < "))
            local faces = {}
            for _, b in ipairs({ true, false }) do
                local c = plug:buildContext("standby")
                c.page, c.template, c.clock_style, c.clock_bold, c.locked_clock = "today", tpl, style, b, "clock"
                local ok, v = pcall(DV.build, c)
                local f = ok and big(v)
                faces[#faces + 1] = tostring(f and (f.name or f.orig_font or f.font))
            end
            T.ok(faces[1] ~= faces[2], tpl .. " " .. style .. ": negrito muda a letra (" .. table.concat(faces, " / ") .. ")")
        end
    end
end

T.suite("7.10.2: sem o calendário da vida")
do
    local D = getmetatable(plug) and getmetatable(plug).__index or plug
    local data = { mode_lock = "life", mode_panel = "sheet", lock_template = "life", life_birth = "2000-01-01", life_years = 90,
        auto_bands = { lock = { night = "life", day = "sheet" } } }
    local sto = { readSetting = function(_, k) return data[k] end, saveSetting = function(_, k, v) data[k] = v end,
        delSetting = function(_, k) data[k] = nil end }
    local pend = D._pending_mode
    D.dropLife(sto); D._pending_mode = pend
    T.eq(data.mode_lock .. " " .. data.mode_panel .. " " .. data.lock_template .. " " .. data.auto_bands.lock.night, "month sheet month month", "a Vida vira Mês")
    T.ok(data.life_birth == nil and data.life_years == nil, "a data de nascimento sai dos ajustes")
    T.ok(D.MODE_BY_KEY.life == nil, "o modo saiu da lista")
    local U = require("repouso_updater")
    local dir = TESTDIR .. "/retired"
    os.execute("mkdir -p '" .. dir .. "/bookshelf_modules'")
    for _, f in ipairs({ "repouso_lifecal.lua", "bookshelf_modules/repouso_life.lua", "main.lua" }) do io.open(dir .. "/" .. f, "w"):close() end
    U.removeRetired(dir)
    T.ok(not io.open(dir .. "/bookshelf_modules/repouso_life.lua") and io.open(dir .. "/main.lua"), "só os arquivos que saíram são apagados")
    local C = require("repouso_countdown")
    T.ok(C.parseDate("29/02/2025") == nil and C.parseDate("2024-02-29") == 2024 and C.parseDate("x") == nil, "as datas da contagem continuam conferidas")
end

T.suite("7.10.2: nada por cima da tela de descanso")
do
    local Popup, UI, Device = require("repouso_popup"), require("ui/uimanager"), require("device")
    local old, oldmode = UI._window_stack, Device.screen_saver_mode
    local function names()
        local out = {}
        for _, w in ipairs(UI._window_stack) do out[#out + 1] = w.widget.id end
        return table.concat(out, " ")
    end
    local function stack(...)
        UI._window_stack = {}
        for _, w in ipairs({ ... }) do table.insert(UI._window_stack, { widget = w }) end
    end
    local panel, lock = { id = "painel" }, { id = "descanso", _repouso = true, modal = true }
    local pop, toast = setmetatable({ id = "janela", is_repouso_popup = true }, { __index = Popup }), { id = "aviso", toast = true }
    local pin = { id = "senha", modal = true }
    stack(panel, lock, pop, pin, toast)
    T.eq(Popup.belowLock(), 2, "a janela e o aviso descem")
    T.eq(names(), "painel janela aviso descanso senha", "na ordem de antes, e a senha de outro plugin fica por cima")
    T.eq(Popup.belowLock(), 0, "de novo: nada a fazer")
    Device.screen_saver_mode = true
    stack(panel, lock, pop); pop:onShow()
    T.eq(names(), "painel janela descanso", "a que abre depois do bloqueio fica por baixo")
    T.eq(Popup.brief("Salvo."), "bloqueado", "aviso com a tela bloqueada: só no registro")
    Device.screen_saver_mode = nil
    stack(panel, pop); T.eq(Popup.belowLock(), 0, "sem bloqueio, nada muda")
    UI._window_stack, Device.screen_saver_mode = old, oldmode
end
