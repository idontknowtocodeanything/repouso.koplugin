-- 6.3: opções unificadas (as listas "O que aparece" são o único lugar de
-- ligar e desligar), Almanaque com capa, previsão e personagens, Capa maior.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function texts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local function find(w, key)
    local found
    local function walk(x, d)
        if found or type(x) ~= "table" or d > 60 then return end
        if x[key] ~= nil then found = x[key]; return end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return found
end
local function memSettings(init)
    local mem = init or {}
    return mem, { readSetting = function(_, k) return mem[k] end, saveSetting = function(_, k, v) mem[k] = v end,
        delSetting = function(_, k) mem[k] = nil end }
end

local now = os.time{ year = 2026, month = 12, day = 11, hour = 21, min = 47 }
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h, min = m or 0 } end
local function weather()
    return { fetched_at = now - 600, current = { temp = 24.3, code = 2, humidity = 78 },
        daily = {
            { date = at(11, 12), code = 2, tmax = 27.4, tmin = 19.4, sunrise = at(11, 5, 12), sunset = at(11, 19, 45) },
            { date = at(12, 12), code = 61, tmax = 28.2, tmin = 20.1 },
            { date = at(13, 12), code = 3, tmax = 25.0, tmin = 19.0 },
            { date = at(14, 12), code = 1, tmax = 26.0, tmin = 18.6 },
            { date = at(15, 12), code = 1, tmax = 30.0, tmin = 21.0 },
        } }
end
local function base(extra)
    local c = { mode = "screensaver", now = now, events = {}, show_agenda = true, books = {}, weather = weather(),
        lock_hint = "Bloqueado", show_covers = true,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.62 },
        quote = { text = "A chuva chegou devagar.", title = "Livro", author = "Autora" }, quote_lines = 4 }
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end

T.suite("6.3: migração das opções que sumiram")
local mem, st = memSettings({ lock_calm = true, lock_by_time = true, lock_template = "full",
    cover_full = true, almanac_weather = false, almanac_agenda = true, almanac_quote = true, lock_weather_line = true,
    lock_night_from = 19, lock_night_to = 6 })
Dashboard.migrateOptions63(st)
T.ok(mem.hide_on_lock and mem.hide_on_lock.stats and mem.hide_on_lock.tasks, "Tela calma: vira itens desmarcados na lista")
T.eq(mem.lock_template_by_time, true, "\"À noite, só livro e leitura\": vira o modelo por horário")
T.eq(mem.lock_tpl_evening, "reading", "noite: Leitura")
T.eq(mem.lock_tpl_late, "reading", "madrugada: Leitura")
T.eq(mem.show_tomorrow, true, "e o compromisso de amanhã continua aparecendo")
T.eq(mem.lock_xray, true, "Leitura nalguma faixa: personagens ligados")
for _, k in ipairs({ "lock_calm", "lock_by_time", "lock_night_from", "lock_night_to", "lock_weather_line", "cover_full",
    "almanac_weather", "almanac_agenda", "almanac_quote" }) do
    T.eq(mem[k], nil, "apagada: " .. k)
end
local mem2, st2 = memSettings({ lock_by_time = true, lock_tpl_evening = "minimal", show_tomorrow = false })
Dashboard.migrateOptions63(st2)
T.eq(mem2.lock_tpl_evening, "minimal", "faixa já escolhida: não muda")
T.eq(mem2.show_tomorrow, false, "escolha do amanhã: não muda")
local mem3, st3 = memSettings({ lock_template = "cover" })
Dashboard.migrateOptions63(st3)
T.eq(mem3.lock_xray, nil, "sem Leitura: os personagens seguem o padrão")
T.eq(mem3.hide_on_lock, nil, "sem Tela calma: a lista não muda")
T.ok(Dashboard.SETTINGS_VERSION >= 8, "a migração tem a sua versão")

T.suite("6.3: as listas são o único interruptor")
local function reset()
    for _, k in ipairs({ "show_weather", "show_quote", "lock_xray", "reading_cards", "show_stats",
        "hide_on_lock", "hide_on_standby" }) do plug:setSetting(k, nil) end
end
reset()
plug:setSetting("show_weather", false)
T.ok(not plug:shows("standby", "weather") and not plug:shows("screensaver", "weather"), "clima desligado: nenhuma tela")
plug:setSectionShown("screensaver", "weather", true)
T.eq(plug:getSetting("show_weather"), true, "marcar na tela de descanso liga o clima")
T.ok(plug:shows("screensaver", "weather"), "aparece na tela de descanso")
T.ok(not plug:shows("standby", "weather"), "e o painel continua sem")
plug:setSectionShown("standby", "weather", true)
T.ok(plug:shows("standby", "weather"), "marcar no painel: as duas telas")
plug:setSectionShown("screensaver", "weather", false)
T.ok(plug:shows("standby", "weather") and not plug:shows("screensaver", "weather"), "desmarcar numa tela não mexe na outra")
T.eq(plug:getSetting("show_weather"), true, "uma tela ainda mostra: o clima continua sendo baixado")
plug:setSectionShown("standby", "weather", false)
T.eq(plug:getSetting("show_weather"), false, "nenhuma tela mostra: desliga (nada a baixar)")
plug:setSectionShown("screensaver", "weather", true)
T.ok(plug:shows("screensaver", "weather") and not plug:shows("standby", "weather"), "religar numa tela só")
reset()

T.suite("6.3: itens de uma tela só")
T.ok(plug:shows("screensaver", "xray"), "personagens: ligados de início na tela de descanso")
T.ok(not plug:shows("standby", "xray"), "nunca no painel")
plug:setSectionShown("screensaver", "xray", false)
T.eq(plug:getSetting("lock_xray"), false, "desmarcar: desliga de vez (nada a preparar)")
plug:setSectionShown("screensaver", "xray", true)
T.eq(plug:getSetting("lock_xray"), true, "marcar de novo: liga")
T.ok(not plug:shows("screensaver", "cards"), "cartões de leitura: nunca na tela de descanso")
plug:setSetting("reading_cards", true); plug:setSetting("show_stats", true)
T.ok(plug:shows("standby", "cards"), "no painel, com as estatísticas")
plug:setSetting("show_stats", false)
T.ok(not plug:sectionReady("cards"), "sem estatísticas: o item fica cinza")
reset()
local okl, lock_list = pcall(plug.sectionsMenu, plug, "screensaver", "x")
local okp, panel_list = pcall(plug.sectionsMenu, plug, "standby", "x")
local function names(m)
    local out = {}
    for _, it in ipairs(m and m.sub_item_table or {}) do out[#out + 1] = tostring(it.text) end
    return table.concat(out, "|")
end
T.ok(okl and names(lock_list):find("Personagens", 1, true) and not names(lock_list):find("Cartões", 1, true),
    "lista da tela de descanso: personagens, sem cartões")
T.ok(okp and names(panel_list):find("Cartões", 1, true) and not names(panel_list):find("Personagens", 1, true),
    "lista do painel: cartões, sem personagens")

T.suite("6.3: sem interruptores repetidos no menu")
local seen = {}
local function walk(items, d)
    for _, it in ipairs(items or {}) do
        if type(it) == "table" and d < 9 then
            local t = it.text or (it.text_func and select(2, pcall(it.text_func)))
            if type(t) == "string" then seen[t] = (seen[t] or 0) + 1 end
            local subs = it.sub_item_table
            if it.sub_item_table_func then local ok, s = pcall(it.sub_item_table_func); if ok then subs = s end end
            walk(subs, d + 1)
        end
    end
end
local menu_items = {}
pcall(plug.addToMainMenu, plug, menu_items)
walk(menu_items.repouso and menu_items.repouso.sub_item_table, 0)
for _, gone in ipairs({ "Tela calma", "Capa em tela cheia (modelo Capa)", "Mostrar clima", "Faixa da semana sob a data",
    "Mostrar personagens do capítulo (X-Ray)", "Clima numa linha (Leitura, Capa, Mínima e Grifo)", "Almanaque: o que mostrar" }) do
    T.eq(seen[gone], nil, "fora do menu: " .. gone)
end
T.eq(seen["Grifo do dia"] and seen["Grifo do dia"] >= 1, true, "as opções do grifo num submenu só")
local q = plug:quoteMenu()
T.eq(#q.sub_item_table, 4, "Grifo do dia: fonte, tamanho, livro e rodízio")
plug:setSetting("quote_rotate", nil)
q.sub_item_table[4].callback()
T.eq(plug:getSetting("quote_rotate"), true, "rodízio liga pelo submenu")
plug:setSetting("quote_rotate", nil)

T.suite("6.3: noite (compromisso de amanhã e modelo por horário)")
T.ok(plug:eveningLock(at(11, 21)), "21 h: noite")
T.ok(plug:eveningLock(at(12, 2)), "2 h: madrugada")
T.ok(not plug:eveningLock(at(11, 10)), "10 h: não")

T.suite("6.3: Almanaque com capa, previsão e personagens")
T.eq(V.forecastText(base(), 3), "sáb 28°/20° · dom 25°/19° · seg 26°/19°", "os 3 próximos dias, sem hoje")
T.eq(V.forecastText(base({ weather = { current = {} } }), 3), nil, "sem previsão: nada")
local actx = base({ template = "almanac",
    almanac = { weather = true, sun = true, moon = true, agenda = false, quote = true, cover = true },
    xray_people = { { name = "Lia", desc = "A irmã" }, { name = "Tomás", desc = "O barqueiro" } }, xray_where = "cap. 2" })
local okA, aw = pcall(V.build, actx)
T.ok(okA and aw, "monta")
local at_ = okA and texts(aw) or ""
for _, want in ipairs({ "PREVISÃO", "sáb 28°/20°", "PERSONAGENS", "Lia", "Tomás" }) do
    T.ok(at_:find(want, 1, true), "mostra: " .. want)
end
local ch = okA and find(aw, "repouso_cover_h")
T.ok(ch and ch > 60 and ch < 250, "capa pequena à direita da data (" .. tostring(ch) .. ")")
local nocov = V.build(base({ template = "almanac", almanac = { cover = false, moon = true } }))
T.eq(find(nocov, "repouso_cover_h"), nil, "Livros desmarcados na tela de descanso: sem a capa")
local nbctx = base({ template = "almanac", almanac = { cover = true, moon = true } })
nbctx.current_book = nil
local nob = V.build(nbctx)
T.eq(find(nob, "repouso_cover_h"), nil, "nenhum livro em leitura: sem a capa")
local okS, sw = pcall(V.build, base({ template = "almanac", font_scale = 1.3, xray_people = actx.xray_people,
    almanac = { weather = true, sun = true, moon = true, quote = true, cover = true, agenda = true,
        holiday = { name = "Natal", start = at(25, 0), days = 14 } } }))
T.ok(okS and sw, "letra grande e tudo ligado: monta (o que não cabe fica de fora)")
local okD, dw = pcall(V.build, base({ template = "almanac", dark = true, almanac = { moon = true, cover = true } }))
T.ok(okD and dw, "escuro: monta")

T.suite("6.3: Capa maior")
local cw = V.build(base({ template = "cover" }))
local cov_h = find(cw, "repouso_cover_h")
T.ok(cov_h and cov_h >= 520, "a capa ocupa a maior parte da altura, com a barra de cima da 6.4 (" .. tostring(cov_h) .. " de 800)")
local ct = texts(cw)
T.ok(ct:find("Livro", 1, true) and ct:find("62%", 1, true), "embaixo: título e progresso")
local cw2 = V.build(base({ template = "cover", weather_line = true, tomorrow_text = "Amanhã: 08:00 Reunião" }))
local cov_h2 = find(cw2, "repouso_cover_h")
T.ok(cov_h2 and cov_h2 < cov_h and cov_h2 >= 420, "com clima e amanhã: as linhas cabem e a capa encolhe um pouco")
T.ok(texts(cw2):find("Amanhã: 08:00 Reunião", 1, true), "o compromisso de amanhã aparece")

T.suite("6.3: contexto do bloqueio segue a lista")
plug:setSetting("lock_template", "almanac")
plug:setSetting("hide_on_lock", { books = true })
local okc, sctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and sctx.almanac and sctx.almanac.cover == false, "Livros desmarcados: o Almanaque sem a capa")
plug:setSetting("hide_on_lock", nil)
okc, sctx = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and sctx.almanac and sctx.almanac.cover == true and sctx.almanac.quote, "marcados: capa e grifo")
plug:setSetting("lock_template", nil)
