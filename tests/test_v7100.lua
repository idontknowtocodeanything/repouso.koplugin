-- 7.10: the handwritten note on the panel and the
-- desk clock.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7100"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
local HN = require("repouso_handnote")
do
    local pg = HN.new(500, 600)
    HN.begin(pg, 10, 10, 3); HN.extend(pg, 90, 90); HN.finish(pg)
    HN.save(root .. "/maos", "2026-03-01-080000", pg)
end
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

-- ---------------------------------------------------------------- desk clock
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
-- 7.10.1: the EinkDashboard arrangement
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
-- 7.10.2: the menu is drawn on the clock itself and rotates with it
local function cellOf(text)
    local _, cells = st:menuLayout()
    for _, c in ipairs(cells) do if c.text == text then return c end end
end
--- taps the cell `text`: from the landscape image point to the screen one
local function press(text)
    local c = assert(cellOf(text), text)
    local x, y, a = c.x + math.floor(c.w / 2), c.y + math.floor(c.h / 2), st:angle()
    if a == 90 then x, y = y, st.view_w - 1 - x elseif a == 270 then x, y = st.view_h - 1 - y, x end
    T.ok(x >= 0 and y >= 0 and x < 600 and y < 800, text .. ": dentro da tela")
    st:onTapStand(nil, { pos = { x = x, y = y } })
end
for _, a in ipairs({ 0, 90, 270 }) do
    plug:setSetting("stand_angle", a); st:changed()
    -- 7.20: by the button, in the top corner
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
    plug:setSetting("stand_bold", true) -- 7.16: the previous choice no longer applies
    press("Clássico"); T.ok(not st:isBold() and not cellOf("Negrito") and not cellOf("Letra fina"), "Clássico: sempre em letra fina")
    st:onTapStand(nil, { pos = { x = 2, y = 2 } }); T.ok(not st.menu, a .. ": tocar fora fecha")
    plug:setSetting("stand_bold", nil); plug:setSetting("stand_style", nil)
end
plug:setSetting("stand_angle", 90); st:changed(); st.menu = true
press("Girar"); press("Girar"); T.ok(st:angle() == 0 and st.menu, "mudar a posição: o menu continua, em pé")
st:onTapStand(nil, { pos = { x = 2, y = 2 } }); T.ok(not st.menu, "tocar fora fecha")
st.menu = true; st:onClose(); T.ok(not st.menu and not st.closed, "Voltar fecha o menu, não o relógio")
local before = plug:isDarkRender()
st.menu = true; press("Escuro"); T.ok(st:isDark() and plug:isDarkRender() == before, "o tema é só dele")
-- 7.11: only the area that changed; next appointment; time only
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
    -- 7.16: cards no longer flip: a single area, no intermediate frames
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
plug:setSetting("stand_dark", nil); plug:setSetting("stand_style", nil); plug:setSetting("stand_angle", nil)
st:onCloseWidget()
T.ok(scheduled == nil and not PS.pause_auto_suspend, "fechou: nada marcado, e o bloqueio volta")
tick()
T.ok(scheduled == nil, "nem depois")
UIManager.scheduleIn, UIManager.unschedule = o_in, o_un
plug.hasSources = function() return true end -- 7.24: with nothing set up, it is the guided setup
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

-- ---------------------------------------------------------------- tasks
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
