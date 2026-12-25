-- 7.21: relógio em paisagem (compromisso, tarefa, linhas, clima), a tarefa do
-- Pomodoro, a bateria do relógio, as páginas do caderno e o certificado.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7210"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local UIManager, Data = require("ui/uimanager"), require("repouso_cards_data")
local StandScreen, Focus = require("repouso_stand").StandScreen, require("repouso_standfocus")
local Panels, Weather, Mindwtr = require("repouso_panels"), require("repouso_weather"), require("repouso_mindwtr")
local Day, Queue = require("repouso_standday"), require("repouso_mwqueue")

local date, time = os.date, os.time
local base = time{ year = 2026, month = 3, day = 10, hour = 14, min = 30, sec = 20 }
local clock = base
os.date = function(f, t) return date(f, t or clock) end -- luacheck: ignore
os.time = function(t) return t and time(t) or clock end -- luacheck: ignore
local keep = { sched = UIManager.scheduleIn, un = UIManager.unschedule, dirty = UIManager.setDirty,
    today = Data.todayTasks, weather = StandScreen.weatherText, load = Weather.load, mload = Mindwtr.load,
    details = Mindwtr.loadDetails, done = Panels.taskDone, later = Panels.taskTomorrow, note = Panels.taskNoteDone,
    items = Panels.taskNoteItems, push = Queue.pushCheck, pending = Queue.pending, checks = Queue.checks,
    conf = plug.mindwtrConfigured, send = Panels.sendSoon }
UIManager.scheduleIn, UIManager.unschedule = function() end, function() end
UIManager.setDirty = function() end
StandScreen.weatherText = function() return "24° · Nublado" end
local evs = { { start = base - 600, finish = base + 3600, summary = "Reunião", calendar = "Trabalho",
    location = "Sala 2", description = string.rep("Um parágrafo da pauta. ", 12):rep(1) },
    { start = base + 3 * 3600, summary = "Dentista" } }
plug.standEvents = function() return evs end
local note = { title = "Da nota", rel = "x.md" }
Data.todayTasks = function()
    return { { title = "Regar", order = 2 }, { title = "Revisar", order = 1, focused = true, status = "next" },
        { title = "Da nota", tasknote = note } }
end
Mindwtr.load = function() return {}, 5 end
local long = 0
Mindwtr.loadDetails = function(_, order)
    return { id = "t" .. order, checklist = { { title = "Um", done = true }, { title = "Dois" } },
        description = string.rep("Mais um parágrafo da descrição.\n\n", long) }
end
plug.mindwtrConfigured = function() return true end
Queue.pending, Queue.checks = function() end, function() return {} end
local pushed, wrote
Queue.pushCheck = function(_, id, _, title, nth, done) pushed = id .. title .. nth .. tostring(done); return true end
Panels.sendSoon = function() end
Panels.taskDone = function(_, it, id) wrote = "feita " .. it.title .. " " .. id end
Panels.taskTomorrow = function(_, it, id) wrote = "amanhã " .. it.title .. " " .. id end
Panels.taskNoteItems = function() return { require("ui/widget/verticalspan"):new{ width = 10 } }, "/cofre" end
Panels.taskNoteDone = function(_, v, t) wrote = "nota " .. v .. t.rel; return true end

local st
local function open(o)
    for _, k in ipairs({ "style", "angle", "layout", "day", "night", "minimal", "next", "dark" }) do
        plug:setSetting("stand_" .. k, o and o[k])
    end
    clock = base; st = plug:openStand(); st:onShow(); return st
end
local function words(w)
    local acc = {}
    local function walk(x)
        if type(x) ~= "table" then return end
        if type(x.text) == "string" then acc[#acc + 1] = x.text end
        for _, k in ipairs(x) do walk(k) end
    end
    walk(w or st[1])
    return table.concat(acc, "|")
end
local function has(s) return words():find(s, 1, true) ~= nil end
local function tap(x, y)
    if st:angle() == 90 then x, y = y, st.view_w - 1 - x
    elseif st:angle() == 270 then x, y = st.view_h - 1 - y, x end
    st:onTapStand(nil, { pos = { x = x, y = y } })
end
local function hits(k)
    local r = {}
    for _, h in ipairs(st._hits) do if h.item[k] then r[#r + 1] = h end end
    return r
end
local function press(h)
    for _, x in ipairs(st._hits) do x.y = nil end
    h.x, h.y, h.h = 60, 300, 48; tap(70, 324)
end
local function cell(text)
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do if c.text == text then return tap(c.x + 10, c.y + 10) end end
    error("sem " .. text)
end
-- o botão do título (o penúltimo é o que vem antes de Fechar)
local function button(back) local h = hits("fn"); return h[#h - (back or 0)] end

T.suite("7.21: compromisso e tarefa em paisagem")
for _, a in ipairs({ 90, 270 }) do
    for _, layout in ipairs({ "line", "stack" }) do
        for _, size in ipairs({ "small", "medium", "large" }) do
            require("repouso_style").setScale(size)
            local tag = a .. " " .. layout .. " " .. size
            local function fits()
                local z = st[1][1][1]:getSize()
                T.ok(z.w <= st.view_w and z.h <= st.view_h, tag .. ": cabe na tela")
            end
            open{ angle = a, layout = layout, day = true }
            for _, h in ipairs(hits("event")) do T.ok(h.pad >= 5, tag .. ": o vão também é da linha") end
            press(hits("event")[1])
            T.ok(st.page.kind == "item" and has("Evento") and has("Trabalho") and has("Sala 2"), tag .. ": compromisso")
            fits(); press(button()); T.ok(not st.page, "Fechar volta à hora")
            long, wrote, pushed = 0, nil, nil
            press(hits("task")[2])
            T.ok(has("Revisar") and has("✓ Um") and has("○ Dois") and has("Amanhã"), tag .. ": tarefa")
            fits()
            press(hits("fn")[2]); T.ok(pushed == "t1Dois1true" and has("✓ Dois"), "marca o item da lista")
            press(button(2))
            T.ok(wrote == "feita Revisar t1" and not st.page and st._reread, "7.22: sem pergunta, grava e volta à hora")
            press(hits("task")[2]); press(button(1)); T.eq(wrote, "amanhã Revisar t1", "adiar")
            long = 60
            press(hits("task")[2]); T.ok(has("›"), tag .. ": texto comprido: outra página"); fits()
            local n = 0
            while n < 30 and #hits("fn") > 0 do
                local before = st.page.offset
                press(button(before == 0 and 3 or 3))
                if st.page.offset <= before then break end
                n = n + 1; fits()
            end
            T.ok(n >= 1, tag .. ": vira as páginas")
            st:onClose(); T.ok(not st.page and not st.closed, "Voltar traz a hora")
            st:onCloseWidget()
        end
    end
end
require("repouso_style").setScale("medium")
long = 0; open{ angle = 90, day = true }
Queue.pending = function() return "complete" end
press(hits("task")[2])
T.ok(has("esperando o Wi-Fi") and not has("Feita ✓"), "já na fila: sem os botões")
Queue.pending = function() end; st:onClose()
press(hits("task")[3]); press(button(1)); T.eq(wrote, "nota /cofrex.md", "tarefa de uma nota")
note.recurring = true; press(hits("task")[3]); T.ok(not has("Feita ✓"), "que se repete: só na nota"); st:onClose()
plug.mindwtrConfigured = function() return false end
press(hits("task")[2]); T.ok(has("○ Dois") and not has("Feita ✓"), "sem servidor: só para ler"); st:onClose()
plug.mindwtrConfigured = function() return true end
Mindwtr.loadDetails = function() return nil end
press(hits("task")[2]); T.ok(has("Revisar") and has("Fechar"), "sem os detalhes guardados: abre"); st:onClose()
evs[1].description = string.rep("palavra ", 2500); press(hits("event")[1])
T.ok(has("›") and st[1][1][1]:getSize().h <= st.view_h, "um parágrafo mais alto que a tela é dividido")
st:onCloseWidget()

T.suite("7.21: linhas de 48 px, ›, clima e Pomodoro")
do
    local p = { short = 600, V = require("repouso_view"), hits = {} }
    p.c = p.V.palette(false); p.reg, p.bold = p.V.resolveFonts()
    local m = { events = { { lead = "15:00", hour = "15:00", text = "Um" }, { lead = "16:00", hour = "16:00",
        text = "Dois" } }, tasks = {} }
    local _, low = Day.strip(p, m, 400, 600, 1)
    local _, tall = Day.strip(p, m, 400, 600, 1, false, Day.ROW)
    T.ok(tall - low >= 2 * (Day.ROW - p.row_h - 4) and tall > low, "linhas mais altas em paisagem")
end
open{ angle = 90 }; T.ok(has("›") and has("Nublado ›"), "data e clima avisam que abrem")
Weather.load = function()
    local w = { fetched_at = base, current = { temp = 24, code = 2 }, hourly = {}, daily = {} }
    for i = 0, 40 do
        w.hourly[#w.hourly + 1] = { time = base - 1820 + i * 3600, temp = 20 + i % 5, code = 2, pop = 20 }
    end
    for i = 0, 6 do
        w.daily[#w.daily + 1] = { date = base + i * 86400, tmax = 27, tmin = 19, code = 2, pop = 30 }
    end
    return w
end
press(hits("weather")[1])
local text = words():gsub("|", "")
T.ok(text:find("PRÓXIMAS 24 HORAS", 1, true) < text:find("PRÓXIMOS DIAS", 1, true), "o gráfico embaixo das horas")
st:onCloseWidget()
for _, a in ipairs({ 0, 90 }) do
    open{ angle = a }; Focus.tap(st); st:changed()
    local rows = Focus.cardRows(st)
    T.eq(rows[2][1].text, "Revisar", a .. ": 7.23: para escolher, a tarefa em foco primeiro")
    st.menu = nil; rows[2][1].fn(); st:changed()
    T.ok(has("Foco 1 de 4") and has("Revisar") and not has("Regar"), a .. ": a tarefa escolhida no Pomodoro")
    T.ok(st._areas.strip.sig:find("Revisar", 1, true), "redesenha se ela mudar")
    st:onCloseWidget()
end
local list = Data.todayTasks
Data.todayTasks = function() return { { title = "Regar", order = 2 } } end
open{}; Focus.start(st, false); st:changed(); T.ok(has("Foco 1 de 4") and not has("Regar"), "7.23: só o tempo, sem tarefa"); st:onCloseWidget()
Data.todayTasks = function() error("estragado") end
open{}; Focus.start(st); st:changed(); T.ok(has("Foco 1 de 4"), "tarefas com erro: o Pomodoro segue"); st:onCloseWidget()
Data.todayTasks = list

T.suite("7.21: a bateria do relógio de mesa")
local Power = require("repouso_standpower")
plug:setSetting("stand_power", nil)
T.ok(Power.line(plug):find("ainda não medido", 1, true), "sem medida")
local function run(scr, minutes, from, to, charging)
    for i = 0, minutes do
        Power.read(scr, math.floor(from + (to - from) * i / minutes + 0.5), charging); clock = clock + 60
    end
end
local scr = { plugin = plug }
run(scr, 20, 80, 79); Power.finish(scr); T.eq(plug:getSetting("stand_power"), nil, "20 minutos não contam")
run(scr, 120, 80, 79); Power.finish(scr)
T.ok(Power.line(plug):find("0,5% da bateria por hora (medido em 2 horas)", 1, true), "1% em 2 horas")
run(scr, 60, 79, 77); run(scr, 60, 78, 90, true)
local d = plug:getSetting("stand_power")
T.ok(d.minutes == 180 and d.spent == 3 and scr._power == nil, "na tomada: guarda e para")
run(scr, 40, 50, 50); clock = clock + 7200; Power.read(scr, 40); T.eq(scr._power.cap, 40, "dormiu: recomeça")
T.eq(plug:getSetting("stand_power").spent, 3, "e o tempo dormindo não conta")
Power.read(scr, 45); T.eq(scr._power.cap, 45, "carregou: recomeça")
clock = clock - 9000; Power.read(scr, 45); T.eq(scr._power.at, clock, "relógio atrasado: recomeça")
Power.read(scr, nil); T.eq(scr._power, nil, "sem leitura: para")
plug:setSetting("stand_power", { spent = 40, minutes = Power.KEEP + 120 }); run(scr, 60, 50, 50); Power.finish(scr)
T.eq(plug:getSetting("stand_power").spent, 20, "as medidas antigas perdem peso")
plug:setSetting("stand_power", "estragado"); T.ok(Power.line(plug):find("ainda não", 1, true), "ajuste estragado")
T.ok(table.concat(plug:testLocal(), "\n"):find("Relógio de mesa", 1, true), "aparece em Testar configuração")
plug:setSetting("stand_power", nil)

T.suite("7.21: caderno")
do
    local HN, UI = require("repouso_handnote"), require("repouso_handnote_ui")
    local dir = root .. "/maos"
    os.execute("mkdir -p '" .. dir .. "'")
    local n = UI.NoteScreen:new{ plugin = plug, isLoose = function() return false end }
    local function off(a) return n:pageEnd(a) end
    T.ok(off({ next = true }) and off({ prev = true }), "caderno vazio: os dois apagados")
    for _ = 1, 2 do
        HN.begin(n.page, 100, 100, 4); HN.extend(n.page, 180, 160); HN.finish(n.page)
        n.dirty = true; clock = clock + 60; n:savePage(); n:press({ new = true })
    end
    T.eq(#n.ids, 2, "duas páginas")
    T.ok(n.index == nil and off({ next = true }) and not off({ prev = true }), "folha nova: só dá para voltar")
    n:press({ prev = true }); T.eq(n.index, 2, "volta à última")
    local id = n.id
    n:press({ next = true }); T.ok(n.index == 2 and n.id == id, "› na última não cria página")
    n:press({ prev = true }); T.ok(n.index == 1 and not off({ next = true }), "na primeira, › aceso")
    n:press({ next = true }); T.eq(n.index, 2, "e vira a página")
    for _, tool in ipairs({ "pen", "eraser", "shapes", "hand" }) do
        T.ok(require("repouso_handnote_tools").SVG[tool], "ícone de " .. tool)
    end
    n.closed = true
end

T.suite("7.21: o certificado antes de cada pedido")
do
    local Tls, Http = require("repouso_tls"), require("repouso_http")
    Tls.file = root .. "/certificados.txt"
    local world, sent, waited = {}, nil, nil
    local function names(...) local l = { ... }
        return { extensions = function() return { ["2.5.29.17"] = { dNSName = l } } end,
            digest = function() return "AB12" .. (world.name and "FF" or "") end }
    end
    local list_ok = true
    local deps = { http = {}, lfs = { attributes = function(p) return list_ok and p == "/etc/ssl/cert.pem" and "file" end,
        dir = function() return function() end end }, socket = { tcp = function()
        return { settimeout = function() return 1 end, close = function() end,
            connect = function(self, h) self.host = h; return not world.down and 1 or nil, "timeout" end }
    end }, ssl = { newcontext = function() return {} end, wrap = function(s)
        return { settimeout = function(_, v) waited = v; return 1 end, sni = function() end, close = function() end,
            send = function(_, x) sent = x; return #x end, dohandshake = function() return not world.fail, world.fail end,
            getpeercertificate = function() return names(s.host == "x" and "x" or world.name or s.host) end,
            getpeerverification = function() return not world.err, world.err and { { world.err } } end }
    end } }
    local function go(url, auth)
        collectgarbage()
        local create, state = Tls.guard(url, auth, 4, 8, deps)
        if not create then return "comum" end
        local c = create(); sent = nil
        local ok, err = c:connect("ignorado", 1)
        if ok then c:send("senha") end
        return ok and "ok" or state.refused and "parado" or err, sent
    end
    local mine = "https://dav.exemplo.org/x"
    T.eq(go("http://dav.exemplo.org/x", true), "comum", "sem https")
    T.eq(go("https://feeds.exemplo.org/x", false), "comum", "sem senha e sem histórico: como antes")
    T.eq(go("https://eu:senha@agenda.exemplo.org/x", false), "ok", "a senha no endereço também conta")
    world.err = "self-signed certificate"
    T.eq(go(mine, true), "parado", "7.31: nunca conferiu: para e pergunta")
    T.ok(not Tls.known("dav.exemplo.org", 443), "e não fica como conferido")
    world.err = nil; T.eq(go(mine, true), "ok", "conferiu")
    T.ok(Tls.known("dav.exemplo.org", 443) and waited == 8, "fica exigido, com tempo limite")
    go(mine, true)
    local f = io.open(Tls.file); local _, n = f:read("*a"):gsub("dav%.exemplo", ""); f:close()
    T.eq(n, 1, "uma linha só")
    world.err = "self-signed certificate"
    local r, s = go(mine, true); T.ok(r == "parado" and s == nil, "não confere mais: para antes da senha")
    T.eq(go(mine, false), "parado", "mesmo num pedido sem senha")
    world.err, world.name = nil, "outro.org"; T.eq(go(mine, true), "parado", "certificado de outro servidor")
    world.name = nil
    for _, e in ipairs({ "certificate has expired", "certificate is not yet valid" }) do
        world.err = e; T.eq(go(mine, true), "ok", "data: não para (" .. e .. ")")
    end
    world.err, world.fail = nil, "wantread"; T.eq(go(mine, true), "timeout", "rede lenta não é certificado")
    world.fail = "connection reset"; T.ok(go(mine, true) ~= "parado", "nem conexão cortada")
    world.fail, world.down = nil, true; T.eq(go(mine, true), "timeout", "sem rede"); world.down = nil
    T.eq(go("https://raw.githubusercontent.com/x", false), "ok", "GitHub")
    deps.http.PROXY = "http://p:1"; T.eq(go(mine, true), "comum", "com proxy: como antes"); deps.http.PROXY = nil
    deps.ssl.checkhostname = function() end; T.eq(go(mine, true), "comum", "KOReader que confere sozinho")
    deps.ssl.checkhostname = nil
    world.err = "self-signed certificate"
    -- em Testar configuração
    plug:setSetting("mindwtr_url", mine); plug:setSetting("obsidian_cloud", nil)
    local d2 = { now = base, socket = deps.socket, ssl = deps.ssl, lfs = deps.lfs }
    local screen, anon, _, refused = Tls.run(plug, d2)
    T.ok(table.concat(screen, "\n"):find("dav.exemplo.org: não confere (certificado feito pelo próprio servidor). O "
        .. "Repouso só usa este servidor se você confiar nele", 1, true), "explica")
    T.ok(not table.concat(anon, "\n"):find("exemplo", 1, true), "sem identificar no registro")
    local found
    for _, t in ipairs(refused) do found = found or t.host == "dav.exemplo.org" and t end
    T.ok(found, "e devolve o servidor parado")
    Tls.trust(found.host, found.port, found.fp); T.eq(go(mine, true), "ok", "Confiar neste servidor: volta")
    T.ok(Tls.known("agenda.exemplo.org", 443), "os outros continuam exigidos")
    list_ok = false; collectgarbage(); collectgarbage()
    T.eq(go("https://agenda.exemplo.org/x", true), "comum", "sem lista de certificados: como antes")
    -- o erro no pedido não conta como rede ruim
    local g, sh, lt, so = Tls.guard, package.loaded["socket.http"], package.loaded.ltn12, package.loaded.socket
    local none = function() return function() return 1 end end
    package.loaded.ltn12 = { sink = { table = none }, source = { string = none } } -- o GitHub não tem o LuaSocket
    package.loaded.socket = so or {}
    package.loaded["socket.http"] = { request = function(q) local ok, e = q.create():connect(); return ok, e end }
    Tls.guard = function() local state = {}
        return function() return { connect = function() state.refused = "motivo"; return nil, "x" end } end, state
    end
    Http.markUp()
    local body, err = Http.request("https://dav.exemplo.org/x", {})
    T.ok(body == nil and err:find("motivo", 1, true) and err:find("Testar configuração", 1, true), "diz onde ver")
    T.ok(not Http.isDown(), "sem abrir o disjuntor da rede")
    Tls.guard = function() error("quebrou") end
    local hs, asked = package.loaded["ssl.https"], false
    package.loaded["ssl.https"] = { request = function(q) asked = q.create == nil; return nil, "timeout" end }
    Http.request("https://dav.exemplo.org/x", {})
    T.ok(asked, "conferência com erro: o pedido segue como antes")
    Tls.guard = g; Http.markUp()
    package.loaded["ssl.https"], package.loaded["socket.http"] = hs, sh
    package.loaded.ltn12, package.loaded.socket = lt, so
end

os.date, os.time = date, time -- luacheck: ignore
UIManager.scheduleIn, UIManager.unschedule, UIManager.setDirty = keep.sched, keep.un, keep.dirty
Data.todayTasks, StandScreen.weatherText, Weather.load = keep.today, keep.weather, keep.load
Mindwtr.load, Mindwtr.loadDetails = keep.mload, keep.details
Panels.taskDone, Panels.taskTomorrow, Panels.taskNoteDone = keep.done, keep.later, keep.note
Panels.taskNoteItems, Panels.sendSoon = keep.items, keep.send
Queue.pushCheck, Queue.pending, Queue.checks = keep.push, keep.pending, keep.checks
plug.mindwtrConfigured = keep.conf
