-- 5.7.1: os personagens do X-Ray acompanham a troca de capítulo, e a seção
-- some quando o X-Ray não tem personagens para mostrar.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("5.7.1: personagens a cada capítulo novo")
local prepared = 0
local real_prepare = plug.prepareXrayPeople
plug.prepareXrayPeople = function() prepared = prepared + 1 end
local real_reading = plug.isReading
plug.isReading = function() return true end
local real_busy = Main.othersBusy
local busy
Main.othersBusy = function() return busy end
-- capítulos: páginas 1–9 = 1, 10–19 = 2, 20+ = 3
local toc = { getTocIndexByPage = function(_, p) return p < 10 and 1 or p < 20 and 2 or 3 end }
plug.ui = { document = { file = "/l/livro.epub" }, toc = toc, menu = plug.ui.menu }
Main._xray_chap_key, Main.busy_until, Main.quiet_session = nil, 0, nil
plug._warm_reading_fn = function() end -- só o capítulo, não o preparo inteiro

plug:setSetting("lock_xray", nil)
plug:setSetting("lock_template", "full")
plug:onPageUpdate(3)
T.eq(plug._xray_chap_fn, nil, "personagens desligados: nada agendado")

plug:setSetting("lock_template", "reading")
plug:onPageUpdate(3)
T.ok(plug._xray_chap_fn ~= nil, "modelo Leitura: capítulo novo agendado")
S.runScheduled()
T.eq(prepared, 1, "a lista é refeita")
T.eq(Main._xray_chap_key, "/l/livro.epub#1", "capítulo marcado")
plug:onPageUpdate(5)
S.runScheduled()
T.eq(prepared, 1, "mesmo capítulo: não refaz a cada página")
plug:onPageUpdate(12)
S.runScheduled()
T.eq(prepared, 2, "capítulo seguinte: refaz")

-- X-Ray ocupado: deixa para a próxima página
busy = "X-Ray pré-gerando"
plug:onPageUpdate(21)
S.runScheduled()
T.eq(prepared, 2, "X-Ray ocupado: espera")
busy = nil
plug:onPageUpdate(22)
S.runScheduled()
T.eq(prepared, 3, "na próxima página, com o X-Ray livre, refaz")

-- preparos pausados (depois de uma queda): não mexe
Main.quiet_session = "manual"
plug:onPageUpdate(2)
T.eq(plug._xray_chap_fn, nil, "preparos pausados: nada agendado")
Main.quiet_session = nil

-- sem sumário: nada (e não quebra)
plug.ui.toc = nil
plug:onPageUpdate(2)
T.eq(plug._xray_chap_fn, nil, "livro sem sumário: nada agendado")
plug.ui.toc = { getTocIndexByPage = function() error("sumário quebrado") end }
T.ok(pcall(plug.onPageUpdate, plug, 2), "sumário com erro: não quebra a virada de página")
T.eq(plug._xray_chap_fn, nil, "e não agenda")

-- fechar o livro solta o agendado
plug.ui.toc = toc
plug:onPageUpdate(2)
T.ok(plug._xray_chap_fn ~= nil, "agendado")
plug:onCloseWidget()
T.eq(plug._xray_chap_fn, nil, "fechar o leitor solta o agendado")
plug._closed = nil

-- o preparo de verdade marca o capítulo da lista (sem repetir logo depois)
plug.prepareXrayPeople = real_prepare
local function person(name, chap) return { name = name, desc = "x.", states = { { chapter_index = chap } } } end
plug.ui.xray = {
    characters = { person("Ana", 1), person("Bruno", 2) },
    getCurrentDocPage = function() return 15 end,
    getCurrentChapterIndex = function() return 2 end,
    isEntityVisibleAtCurrentPosition = function() return true end,
    resolveEntityState = function(_, e) return "p", "s", e.desc end,
}
Main._xray_chap_key = nil
plug:prepareXrayPeople()
T.eq(Main._xray_chap_key, "/l/livro.epub#2", "o preparo anota o capítulo da lista")
plug:onPageUpdate(16)
T.eq(plug._xray_chap_fn, nil, "mesmo capítulo do preparo: não agenda")

T.suite("5.7.1: sem personagens, a seção some")
local ctx = { mode = "screensaver", now = os.time(), template = "reading",
    current_book = { file = "/l/a.epub", title = "Livro", percent = 0.3 },
    stats = { today_secs = 600, streak = 2, avg7_secs = 900 } }
local okv, view = pcall(V.build, ctx)
local function has(w, s, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return false end
    seen[w] = true
    if type(w.text) == "string" and w.text:find(s, 1, true) then return true end
    for _, c in ipairs(w) do if has(c, s, seen) then return true end end
    return false
end
T.ok(okv and not has(view, "PERSONAGENS") and has(view, "LENDO AGORA"), "X-Ray sem lista: tela sem a seção")
Main._xray_status, Main._xray_status_file = nil, nil
plug:setSetting("lock_template", "reading")
plug.ui.xray = nil
plug:prepareXrayPeople()
local okc, c2 = pcall(plug.buildContext, plug, "screensaver")
T.ok(okc and c2.xray_people == nil and c2.xray_hint == nil, "sem X-Ray: nada na tela")
T.ok(plug:diagnosticText():find("Instale e ative o plugin X-Ray", 1, true) ~= nil, "o motivo fica no Diagnóstico")

plug:setSetting("lock_template", nil)
plug.isReading = real_reading
Main.othersBusy = real_busy
plug.ui.xray, plug.ui.document, plug.ui.toc = nil, nil, nil
plug._warm_reading_fn = nil
Main._xray_people, Main._xray_status, Main._xray_status_file, Main._xray_chap_key = nil, nil, nil, nil

T.suite("5.7.1: modelos novos conforme a hora")
for _, k in ipairs({ "lock_template", "lock_template_by_time", "lock_tpl_late", "lock_tpl_morning", "lock_tpl_afternoon", "lock_tpl_evening", "lock_tpl_undo" }) do
    plug:setSetting(k, nil)
end
T.ok(plug:applySuggestedLock(), "combinação sugerida aplicada")
T.eq(plug:getSetting("lock_template"), "reading", "o modelo de cima é o Leitura")
T.ok(Main.SUGGESTED_LOCK_TEXT:find("Leitura", 1, true) ~= nil, "o aviso fala do Leitura")
-- o rótulo do menu mostra o modelo de agora
local mi = {}
plug:addToMainMenu(mi)
local label
local function walk(list, depth)
    if depth > 8 or type(list) ~= "table" then return end
    for _, it in ipairs(list) do
        local okt, txt = pcall(function() return it.text or (it.text_func and it.text_func()) end)
        if okt and type(txt) == "string" and txt:find("^Modelo: ") then label = txt end
        walk(it.sub_item_table, depth + 1)
    end
end
walk(mi.repouso.sub_item_table, 0)
local expect = Main.LOCK_TEMPLATE_NAMES[plug:lockTemplate(os.time())]
T.ok(label and label:find("conforme a hora; agora " .. expect, 1, true), "Modelo: leitura (conforme a hora; agora …) " .. tostring(label))
-- cada parte do dia aceita os modelos novos
for _, band in ipairs(Main.LOCK_BANDS) do
    plug:setSetting("lock_tpl_" .. band.key, "reading")
    local t = os.time{ year = 2026, month = 6, day = 2, hour = band.from, min = 10 }
    T.eq(plug:lockTemplate(t), "reading", band.key .. ": Leitura vale")
end
plug:undoSuggestedLock()
for _, k in ipairs({ "lock_template", "lock_template_by_time", "lock_tpl_late", "lock_tpl_morning", "lock_tpl_afternoon", "lock_tpl_evening", "lock_tpl_undo" }) do
    plug:setSetting(k, nil)
end

T.suite("5.7.1: tela Leitura presa no alto")
local g = V._buildReadingTemplate({ mode = "screensaver", now = os.time(), template = "reading",
    current_book = { file = "/l/a.epub", title = "Livro", percent = 0.3 } }, 500, 700)
T.eq(g and g:getSize().h, 700, "a sobra vai para baixo (a barra de cima não desce)")
