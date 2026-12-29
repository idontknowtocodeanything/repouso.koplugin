-- 7.32: agenda: the label of what did not fit, the days of a trip, the weather without repeats,
-- the note of an appointment, whole days ahead and the repeats not understood.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V, Style = require("repouso_view"), require("repouso_style")
local Panels, Popup = require("repouso_panels"), require("repouso_popup")
local VN, EN, CS = require("repouso_vaultnotes"), require("repouso_eventnote"), require("repouso_calendarstore")
local I18n = require("repouso_i18n")
local function at(d, h, mi) return os.time{ year = 2026, month = 12, day = d, hour = h or 0, min = mi or 0 } end
local function each(w, fn, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    fn(w)
    for _, x in ipairs(w) do each(x, fn, seen) end
end
local function texts(w)
    local o = {}
    each(w, function(x) if type(x.text) == "string" then o[#o + 1] = x.text end end)
    return "|" .. table.concat(o, "|") .. "|"
end
local function ev(d, h, name) return { start = at(d, h), finish = at(d, h, 30), summary = name } end

T.suite("7.32: o rótulo da agenda")
do
    local now = at(11, 9)
    local today, week = {}, { ev(11, 10, "Um") }
    for i = 1, 6 do today[i] = ev(11, 9 + i, "Hoje " .. i); week[#week + 1] = ev(12 + i, 9, "Depois " .. i) end
    today[7] = ev(12, 9, "Amanhã")
    for name, build in pairs({ capas = V._buildAgenda, faixas = V._sheetAgenda }) do
        for mode, back in pairs({ standby = " ›", screensaver = "" }) do
            local function label(evs, h)
                local row = Style.px(48)
                local g, shown = build({ mode = mode, now = now, events = evs, days_ahead = 7 }, 528, h, row)
                return texts(g), shown
            end
            local tag = name .. " " .. mode .. ": "
            local t, shown = label(today, 200)
            T.ok(shown >= 1 and shown < 6 and t:find("|+ " .. (6 - shown) .. " hoje" .. back .. "|", 1, true), tag .. "os de hoje que faltam: " .. t)
            t = label(week, 200)
            T.eq(t:find("|Semana ›|", 1, true) ~= nil, mode == "standby", tag .. "só faltam os outros dias: " .. t)
            T.ok(not t:find("hoje", 1, true) and not t:find("evento", 1, true), tag .. "sem número")
            t = label({ week[1] }, 400)
            T.ok(not t:find("›", 1, true) and not t:find("+", 1, true), tag .. "tudo coube: nada")
        end
    end
end

T.suite("7.32: Semana: o dia de uma viagem abre o evento")
do
    local trip = { summary = "Viagem", start = at(11), finish = at(15), all_day = true }
    local v = V.build({ mode = "standby", now = at(11, 9), events = { trip }, books = {}, page = "week", pages = V.PAGES })
    local rows, low = 0, 999
    each(v, function(x)
        if type(x.action) == "table" and x.action.event == trip and x.getSize then
            rows, low = rows + 1, math.min(low, x:getSize().h)
        end
    end)
    T.eq(rows, 4, "o primeiro dia e os três seguintes")
    T.ok(low >= Style.px(48), "linha de " .. low)
end

T.suite("7.32: clima sem repetição")
do
    local now, hourly = at(11, 10), {}
    for i = 0, 14 do hourly[i + 1] = { time = at(11, 10 + i), temp = 19 + i % 8, pop = i > 5 and 60 or 0, code = 2 } end
    local function panel(o)
        local c = { now = now, mode = "standby", weather_city = "Vila Nova", weather_graph = true, forecast_days = 3,
            weather = { fetched_at = at(11, 9, 40), current = { temp = 24, code = 2 }, daily = {}, hourly = hourly } }
        for k, x in pairs(o) do c[k] = x end
        return texts(V._buildWeatherPanel(c, 300))
    end
    local fresh = { fresh_text = "atualizado 09:40", fresh_at = at(11, 9, 40) }
    local t = panel(fresh)
    T.ok(t:find("|  Vila Nova|", 1, true), "a hora já está no alto: " .. t)
    T.ok(t:find("próximas 12 h", 1, true) and t:find("chuva", 1, true) and not t:find(" – ", 1, true), "gráfico sem a faixa")
    T.ok(panel({ fresh_text = "x", fresh_at = at(11, 9, 55) }):find("Vila Nova · 09:40", 1, true), "clima mais velho que o do alto: a hora fica")
    T.ok(panel({ fresh_text = "x", fresh_at = at(11, 9, 40), update_text = "nova versão" }):find("09:40", 1, true), "o alto mostra outra coisa: a hora fica")
    T.ok(not panel({ stale_text = "atualizado há 7 h" }):find("09:40", 1, true), "o alto diz há quanto tempo")
    T.ok(panel({ mode = "screensaver" }):find("Vila Nova · 09:40", 1, true), "na tela de descanso fica")
end

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local KEYS = { "ics_dir", "notes_space", "obsidian_vault", "days_ahead", "ics_urls", "show_holidays" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7320agenda"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/cofre/Trabalho'")
plug:setSetting("ics_dir", root)
plug:setSetting("show_holidays", false)
VN._local_made = nil
local function read(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local function button(pop, name)
    for _, b in ipairs(Popup.flatButtons(pop.buttons)) do if b.text == name then return b end end
end
local function count(dir)
    local n = 0
    for f in require("libs/libkoreader-lfs").dir(dir) do if f:match("%.md$") then n = n + 1 end end
    return n
end

T.suite("7.32: a nota do compromisso")
do
    local e = { summary = "Reunião de planejamento", start = at(11, 10), finish = at(11, 11), uid = "a" }
    local pop = Panels.showEvent(plug, e, { text = "‹ Agenda", callback = function() end })
    T.ok(button(pop, "Nota") and button(pop, "‹ Agenda"), "o botão na janela do evento")
    T.eq(#Popup.flatButtons(Panels.showEvent(plug, { summary = "Natal", start = at(25), finish = at(26), all_day = true, is_holiday = true }).buttons),
        1, "feriado: sem ele")
    -- no vault: a local note, as in "+ Nota"
    button(pop, "Nota").callback(pop)
    local loc = root .. "/notas/2026-12-11 Reunião de planejamento.md"
    T.eq(read(loc), "# 11/12/2026 Reunião de planejamento\n", "criada nas notas do Kindle")
    local note = S.shown[#S.shown]
    T.eq(note.title, "11/12/2026 Reunião de planejamento", "e aberta")
    button(note, "‹ Voltar").callback(note)
    pop = S.shown[#S.shown]
    T.ok(pop.title == "Evento" and button(pop, "‹ Agenda"), "Voltar: o evento, com a mesma volta dele")
    T.ok(button(pop, "Nota ›"), "e agora a nota existe")
    local listed = false
    for _, n in ipairs(VN.list(root .. "/notas")) do listed = listed or (n.rel or n.name or ""):find("Reunião de planejamento", 1, true) end
    T.ok(listed, "está na lista Notas")
    -- what was written stays; the new time and the same title: the same note
    put(loc, "# 11/12/2026 Reunião de planejamento\n\nlevar o mapa\n")
    e.start, e.finish = at(11, 15), at(11, 16)
    EN.open(plug, e)
    T.ok(read(loc):find("levar o mapa", 1, true) and count(root .. "/notas") == 1, "mudou de hora: a mesma, intacta")
    -- with a vault: new ones go to it; the one from before is still the one that opens
    plug:setSetting("obsidian_vault", root .. "/cofre")
    EN.open(plug, e)
    T.ok(count(root .. "/cofre") == 0 and VN.space(plug) == "local", "já havia nas locais: abre a de lá")
    plug:setSetting("notes_space", "vault")
    local changed = 0
    plug.vaultChanged = function() changed = changed + 1 end
    for _, d in ipairs({ 14, 21, 14 }) do EN.open(plug, ev(d, 9, "Aula")) end
    plug.vaultChanged = nil
    T.ok(read(root .. "/cofre/2026-12-14 Aula.md") and read(root .. "/cofre/2026-12-21 Aula.md") and count(root .. "/cofre") == 2,
        "evento repetido: cada data tem a sua")
    T.eq(changed, 2, "o cofre sabe das duas criadas (sincronização)")
    T.ok(read(root .. "/cofre/2026-12-14 Aula.md"):find("^%-%-%-\ncriada"), "com as propriedades do Obsidian")
    os.rename(root .. "/cofre/2026-12-21 Aula.md", root .. "/cofre/Trabalho/2026-12-21 Aula.md")
    require("repouso_vaultnav").invalidate()
    local sc, rel, exists = EN.find(plug, ev(21, 9, "Aula"), true)
    T.ok(exists and rel == "Trabalho/2026-12-21 Aula.md" and sc.dir == root .. "/cofre", "movida para uma pasta: encontrada")
    -- names
    local function name(s) return EN.name({ summary = s, start = at(11) }) end
    T.eq(name('Reunião: prazos / "obra"? #3 [x]'), "2026-12-11 Reunião prazos obra 3 x", "sem o que o cartão e o Obsidian não aceitam")
    T.eq(name("../../etc"), "2026-12-11 etc", "nem sai da pasta")
    T.eq(name("???"), "2026-12-11 Evento", "só sinais")
    T.eq(name(""), "2026-12-11 (sem título)", "vazio")
    T.eq(name(nil), name("(sem título)"), "ou sem título")
    local long = ("conversa sobre a manutenção "):rep(20)
    local n = name(long)
    T.ok(#n <= 170 and long:find(n:sub(12), 1, true) == 1 and long:sub(#n - 10, #n - 10) == " ", "comprido: palavra inteira: " .. n)
    I18n.setLanguage("en")
    T.eq(name("Semana"), "2026-12-11 Semana", "o título da pessoa não é traduzido")
    I18n.setLanguage("pt")
    local full = { summary = "Reunião: prazos", start = at(11, 9) }
    EN.open(plug, full)
    local body = read(root .. "/cofre/2026-12-11 Reunião prazos.md")
    T.ok(body:find("\n# 11/12/2026 Reunião: prazos\n$"), "o título inteiro na nota")
    T.ok(not Panels.untitled(VN.body(body), "2026-12-11 Reunião prazos.md"):find("prazos", 1, true), "sem repetir na janela")
    -- it cannot be written: nothing opens but the notice
    local real, back = VN.writeFile, 0
    VN.writeFile = function() return nil, "cheio" end
    T.eq(EN.open(plug, ev(30, 9, "Outra"), function() back = back + 1 end), nil, "não gravou: não abre")
    T.eq(back, 1, "volta ao evento, com o aviso")
    VN.writeFile = real
end

T.suite("7.32: dias à frente são dias inteiros; repetição não entendida")
do
    local function vev(uid, body) return "BEGIN:VEVENT\nUID:" .. uid .. "\n" .. body .. "\nEND:VEVENT\n" end
    put(root .. "/a.ics", "BEGIN:VCALENDAR\n"
        .. vev(1, "SUMMARY:Cedo\nDTSTART:20261213T000000") .. vev(2, "SUMMARY:Tarde\nDTSTART:20261213T233000")
        .. vev(3, "SUMMARY:Dia\nDTSTART;VALUE=DATE:20261213") .. vev(4, "SUMMARY:Fora\nDTSTART:20261214T000000")
        .. vev(5, "SUMMARY:Fora também\nDTSTART;VALUE=DATE:20261214")
        .. vev(6, "SUMMARY:Remédio\nDTSTART:20261201T090000\nRRULE:FREQ=DAILY;BYHOUR=9,15")
        .. vev(7, "SUMMARY:Antigo\nDTSTART:20250101T090000\nRRULE:FREQ=HOURLY;UNTIL=20250201T000000")
        .. vev(8, "SUMMARY:Cancelado\nSTATUS:CANCELLED\nDTSTART:20261201T090000\nRRULE:FREQ=HOURLY") .. "END:VCALENDAR\n")
    CS.invalidate()
    local got = {}
    for _, o in ipairs(CS.upcoming(root, {}, 2, at(11, 22))) do got[#got + 1] = o.summary end
    T.list(got, { "Dia", "Cedo", "Tarde" }, "com 2, o dia 13 inteiro e nada do 14")
    T.eq(os.date("%d %H:%M:%S", CS.horizon(at(11, 22), 2)), "13 23:59:59", "o fim do último dia")
    T.list(CS.partial_repeats, { "Remédio" }, "a que pode faltar; nem a que acabou, nem a cancelada")
    local c = Popup.colors and Popup.colors(plug) or {}
    T.ok(texts(Panels.withPartialRepeats(400, c, {})):find("1 evento repetido pode estar incompleto: Remédio", 1, true), "dito na janela Agenda")
    CS.partial_repeats = { "A", "B", "C", "D" }
    T.ok(texts(Panels.withPartialRepeats(400, c, {})):find("4 eventos repetidos podem estar incompletos: A, B, C…", 1, true), "vários")
    CS.partial_repeats = {}
    T.eq(#Panels.withPartialRepeats(400, c, {}), 0, "nenhum: nada")
end
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
VN._local_made = nil
CS.invalidate()
