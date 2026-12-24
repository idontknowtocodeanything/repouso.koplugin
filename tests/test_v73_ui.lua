-- 7.3 (P0): medidas num lugar só e letra nas janelas, alvos de toque maiores,
-- "Mais…" nas janelas cheias de botões, sem "Fechar" onde há ×, nomes do
-- glossário e a tela de descanso com a hora do bloqueio num lugar só.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local Style = require("repouso_style")
local V = require("repouso_view")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end

local function lastShown() return S.shown[#S.shown] end

---------------------------------------------------------------------------
T.suite("7.3: medidas num lugar só (repouso_style)")
T.eq(Style.TOUCH_MIN, 52, "alvo de toque mínimo")
do -- 7.18: botões e linhas das janelas com a altura de um dedo
    local Pop = require("repouso_popup")
    local rows = Pop.tall({ { { text = "a" }, { text = "b", height = 80 } } })
    local pad = require("ui/size").padding.buttontable or 0
    T.ok(Pop.touchRow() >= 54 and rows[1][1].height + 2 * pad == Pop.touchRow(), "botão: 54 px tocáveis, com a folga do ButtonTable")
    T.eq(rows[1][2].height, 80, "quem já tem altura fica como está")
end
T.eq(Style.TAB_H, 64, "barra de abas")
T.eq(Style.RULE, 3, "régua")
T.eq(Style.SIZES.title, 22, "título")
T.eq(Style.px(52), 52, "600×800: px iguais")
-- com a letra média, a conta é exatamente a da 7.2 (painel, janelas e tela)
Style.setScale("medium")
local base = 600
local same = true
for i = 10, 90 do
    local r = i / 1000
    for _, min in ipairs({ 7, 8, 10, 14, 20 }) do
        if Style.fsize(r, min) ~= math.max(min, math.floor(base * r + 0.5)) then same = false end
    end
end
T.ok(same, "letra média: mesmos tamanhos da 7.2")

T.suite("7.3: a escala da letra vale nas janelas")
Style.setScale("large")
T.eq(Popup.titleFace().size, math.floor(base * 0.036 * 1.12 + 0.5), "grande: título da janela")
T.eq(Popup.subFace().size, math.floor(base * 0.026 * 1.12 + 0.5), "grande: subtítulo da janela")
local large = Popup.titleFace().size
Style.setScale("small")
local small = Popup.titleFace().size
Style.setScale("medium")
local medium = Popup.titleFace().size
T.ok(small < medium and medium < large, "pequena < média < grande")
T.eq(medium, math.floor(base * 0.036 + 0.5), "média: igual à 7.2")
-- janela aberta por gesto com o painel nunca aberto: lê o ajuste
plug:setSetting("font_size", "large")
Style.setScale(nil)
T.eq(Style.scale(), 1.12, "sem painel aberto: a escala vem do ajuste")
local n0 = #S.shown
local source0 = rawget(plug, "tasksSource")
plug.tasksSource = function() return "mindwtr" end -- 7.24: sem fonte escolhida, só um aviso
plug:onShowRepousoTasks(); plug.tasksSource = source0
local pop = lastShown()
T.ok(#S.shown > n0 and pop and pop.title, "tarefas abertas por gesto")
local function faceSizes(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.face) == "table" and w.face.size then acc[#acc + 1] = w.face.size end
    for _, c in ipairs(w) do faceSizes(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages", "content" }) do if type(w[k]) == "table" then faceSizes(w[k], acc, seen) end end
    return acc
end
local sizes = faceSizes(pop)
local has_large = false
for _, s in ipairs(sizes) do if s == large then has_large = true end end
T.ok(has_large, "o título da janela de tarefas já sai na letra grande")
-- mudar a letra no menu guarda a escala na hora
plug:setSetting("font_size", "medium")
Style.setScale("small")
T.eq(Style.scale(), 0.9, "escala guardada")
Style.setScale(nil)
T.eq(Style.scale(), 1, "volta ao ajuste (média)")
-- o painel montado guarda a escala do contexto (as janelas abertas depois seguem)
local ctx = plug:buildContext("standby")
ctx.font_scale = 1.12
V.build(ctx)
T.eq(Style.scale(), 1.12, "painel montado: as janelas seguem a mesma escala")
ctx.font_scale = 1
V.build(ctx)
T.eq(Style.scale(), 1, "e voltam com ele")

---------------------------------------------------------------------------
T.suite("7.3: alvos de toque de pelo menos 52 px")
local Geom = require("ui/geometry")
local A, B = { note = "a" }, { note = "b" }
-- duas linhas de ~27 px (lista de notas), com folga entre elas
local hits = { { action = A, hit = { x = 36, y = 100, w = 528, h = 27 } },
    { action = B, hit = { x = 36, y = 160, w = 528, h = 27 } } }
T.eq(Dashboard.hitAt(hits, { x = 200, y = 110 }), A, "toque exato")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 113 + 20 }), A, "20 px abaixo do meio da linha: abre a linha")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 165 }), B, "toque exato na vizinha: a vizinha")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 150 }), B, "na folga das duas: a de centro mais perto")
T.eq(Dashboard.hitAt(hits, { x = 200, y = 400 }), nil, "longe de tudo: nada")
-- linhas coladas: o toque exato sempre vence a folga
local glued = { { action = A, hit = { x = 0, y = 100, w = 600, h = 27 } }, { action = B, hit = { x = 0, y = 127, w = 600, h = 27 } } }
T.eq(Dashboard.hitAt(glued, { x = 10, y = 128 }), B, "coladas: toque exato na de baixo")
T.eq(Dashboard.hitAt(glued, { x = 10, y = 126 }), A, "coladas: toque exato na de cima")
-- ícone pequeno: a área cresce também na horizontal
local icon = { { action = A, hit = { x = 300, y = 300, w = 20, h = 20 } } }
T.eq(Dashboard.hitAt(icon, { x = 290, y = 290 }), A, "ícone de 20 px: toque a 10 px fora")
T.eq(Dashboard.hitAt(icon, { x = 270, y = 310 }), nil, "fora dos 52 px: nada")

-- janela: a mesma folga, e a posição vai junto
local tapped, tapped_pos = nil, nil
local function row(name, y)
    local w = { tap_callback = function(p) tapped, tapped_pos = name, p end, dimen = Geom:new{ x = 40, y = y, w = 500, h = 27 } }
    w.getSize = function() return { w = 500, h = 27 } end
    return w
end
local VG = require("ui/widget/verticalgroup")
local page = VG:new{ row("a", 200), row("b", 260) }
local pp = Popup:new{ title = "Notas", content = page }
pp.frame = pp.frame or {}
pp.frame.dimen = Geom:new{ x = 20, y = 100, w = 560, h = 500 }
pp.closed_by = nil
local closed = false
local orig_close = pp.close
pp.close = function(self, why) closed = why; return orig_close and orig_close(self, why) end
pp:onTapOutside(nil, { pos = { x = 100, y = 213 + 20 } })
T.eq(tapped, "a", "janela: 20 px abaixo do meio da linha abre a linha")
T.ok(tapped_pos and tapped_pos.y == 233, "janela: a posição do toque vai para tap_callback")
tapped = nil
pp:onTapOutside(nil, { pos = { x = 100, y = 265 } })
T.eq(tapped, "b", "janela: toque exato na vizinha")
tapped = nil
pp:onTapOutside(nil, { pos = { x = 100, y = 450 } })
T.eq(tapped, nil, "janela: longe das linhas não abre nada")
T.ok(not closed, "e dentro do cartão não fecha")
pp:onTapOutside(nil, { pos = { x = 5, y = 50 } })
T.ok(closed, "toque fora do cartão fecha")
T.ok(pp.close_box.w >= 52 and pp.close_box.h >= 52, "× com pelo menos 52 × 52 px")

-- abas: 64 px de altura e marcador de 3 px; a página Hoje cabe em todos os modelos
for _, m in ipairs(Dashboard.MODES) do
    if not m.auto then
        plug:applyMode(m.key)
        for _, fs in ipairs({ "small", "medium", "large" }) do
            plug:setSetting("font_size", fs)
            local c = plug:buildContext("standby")
            c.pages, c.page = V.PAGES, "today"
            local v = V.build(c)
            local inner = v[1] and v[1][1] and v[1][1][1]
            local sum = 0
            for _, ch in ipairs(inner or {}) do sum = sum + ch:getSize().h end
            local tabs = v.repouso_marks and v.repouso_marks.pages
            T.ok(inner and sum <= 725 and tabs and tabs:getSize().h >= 64,
                m.name .. " (" .. fs .. "): página Hoje com abas de 64 px cabe (" .. sum .. ")")
        end
    end
end
plug:setSetting("font_size", "medium")
plug:applyMode("full")
local c = plug:buildContext("standby")
c.pages, c.page = V.PAGES, "today"
local tabs = V.pageDots(c, 528)
local found_rule = false
local function walkRule(w, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    if w.dimen and w.background and w.dimen.h == 3 then found_rule = true end
    for _, ch in ipairs(w) do walkRule(ch, seen) end
end
walkRule(tabs)
T.ok(found_rule, "marcador da aba atual com 3 px")

---------------------------------------------------------------------------
T.suite("7.3: nomes do glossário e a tabela de caminhos")
local I18n = require("repouso_i18n")
local function menuTree()
    local mi = {}
    plug:addToMainMenu(mi)
    return mi.repouso.sub_item_table
end
local function label(it)
    local t = it.text
    if not t and type(it.text_func) == "function" then local ok, v = pcall(it.text_func); t = ok and v or nil end
    return t
end
local function subOf(it)
    if type(it.sub_item_table) == "table" then return it.sub_item_table end
    if type(it.sub_item_table_func) == "function" then local ok, v = pcall(it.sub_item_table_func); return ok and v or nil end
end
local function findPath(items, parts)
    for i, want in ipairs(parts) do
        local found
        for _, it in ipairs(items or {}) do
            local l = type(it) == "table" and label(it)
            if l and (l == want or l:sub(1, #want + 1) == want .. ":") then found = it break end
        end
        if not found then return false, want end
        if i < #parts then items = subOf(found) end
    end
    return true
end
local tree = menuTree()
local n_paths = 0
for key, parts in pairs(Dashboard.MENU_PATH) do
    n_paths = n_paths + 1
    local ok, missing = findPath(tree, parts)
    T.ok(ok, "o caminho " .. key .. " existe no menu" .. (ok and "" or (" (falta " .. tostring(missing) .. ")")))
end
T.eq(n_paths, 7, "sete caminhos na tabela")
T.eq(Dashboard.menuPath("city"), "Repouso › Avançado › Clima › Cidade", "caminho montado")
I18n.setLanguage("en")
T.eq(Dashboard.menuPath("city"), "Repouso › Advanced › Weather › City", "em inglês")
T.eq(Dashboard.menuPath("city", true), "Repouso › Avançado › Clima › Cidade", "sem traduzir (frases em português)")
I18n.setLanguage("pt")
-- dicas que citam um ajuste usam a tabela
local hint_ok = pcall(Panels.newTask, plug)
T.ok(hint_ok, "tarefa nova sem Mindwtr: avisa")
local info = S.infos and S.infos[#S.infos]
local itext = type(info) == "table" and (info.text or "") or tostring(info or "")
T.ok(itext:find(Dashboard.menuPath("mindwtr"), 1, true) ~= nil, "o aviso cita o caminho da tabela")
T.ok(Dashboard.explainError("cidade não definida", "weather"):find(Dashboard.menuPath("city", true), 1, true) ~= nil, "o erro explicado também")

-- todo texto novo tem inglês e espanhol
local NEW = { "Grifo", "Modelo do painel", "Modelo da tela de descanso",
    "cada tela com o seu modelo", "Todos os ajustes…", "GRIFO DO DIA",
    "+ Nota", "+ Tarefa", "‹ Pasta acima", "Nota do dia", "Anotar", "Completo", "Agenda",
    "Nenhuma nota ainda. Toque em + Nota ou em Sincronizar.", "Pasta vazia. Toque em + Nota ou sincronize o cofre.",
    "O painel está gastando bastante: ligue a economia de bateria (%s).", "Defina a cidade em %s.",
    "Configure o Mindwtr em %s, ou use o TaskNotes no cofre do Obsidian.",
    "Escolha o servidor do Mindwtr em %s para adicionar tarefas.", "Escolha o servidor do Mindwtr em %s.",
    "Tema escuro (o automático volta em %s).", "Tema claro (o automático volta em %s)." }
local missing_tr = {}
for _, s in ipairs(NEW) do
    if not (I18n.DICT.en[s] and I18n.DICT.es[s]) then missing_tr[#missing_tr + 1] = s end
end
T.eq(table.concat(missing_tr, " | "), "", "textos novos com inglês e espanhol")
for _, m in ipairs(Dashboard.MODES) do
    T.ok(I18n.DICT.en[m.name] and I18n.DICT.es[m.name], "nome do modelo traduzido: " .. m.name)
end

-- nenhum texto visível com os nomes velhos
local OLD = { "Modo do painel", "Modo da tela de descanso", "Calmo", "Automático", "Mínima", "+ Nova", "Trecho do dia", "TRECHO DO DIA", "Mais ajustes" }
local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do textsOf(ch, acc, seen) end
    for _, k in ipairs({ "widget", "pages", "buttons" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return acc
end
local function menuTexts(items, acc, depth)
    acc, depth = acc or {}, depth or 0
    for _, it in ipairs(items or {}) do
        if type(it) == "table" then
            local l = label(it)
            if l then acc[#acc + 1] = l end
            if depth < 4 then menuTexts(subOf(it), acc, depth + 1) end
        end
    end
    return acc
end
local function oldIn(list)
    local bad = {}
    for _, s in ipairs(list) do
        for _, o in ipairs(OLD) do if s:find(o, 1, true) then bad[#bad + 1] = s end end
    end
    return table.concat(bad, " | ")
end
T.eq(oldIn(menuTexts(menuTree())), "", "menu sem os nomes velhos")
local screens = {}
for _, m in ipairs(Dashboard.MODES) do
    plug:applyMode(m.key)
    for _, pg in ipairs({ "today", "tasks", "notes" }) do
        local cc = plug:buildContext("standby"); cc.pages, cc.page = V.PAGES, pg
        for _, s in ipairs(textsOf(V.build(cc))) do screens[#screens + 1] = s end
    end
    for _, s in ipairs(textsOf(V.build(plug:buildContext("screensaver")))) do screens[#screens + 1] = s end
end
T.eq(oldIn(screens), "", "painel e tela de descanso sem os nomes velhos")
local n1 = #S.shown
pcall(Panels.showPanelSettings, plug, nil, nil, "today")
local sp = S.shown[#S.shown]
T.ok(#S.shown > n1, "ajustes abertos")
T.eq(oldIn(textsOf(sp)), "", "janela de ajustes sem os nomes velhos")

-- quem gravou "calm" na 7.2 vê "Grifo", e o modelo continua funcionando
plug:setSetting("mode_lock", "calm")
pcall(plug.applyModes, plug)
T.ok(plug:modeLabel("lock"):find("Grifo", 1, true) ~= nil, "calm gravado pela 7.2: o menu diz Grifo")
T.eq(plug:lockTemplate(os.time()), "quote", "e a tela de descanso continua no modelo Grifo")
plug:applyMode("full")

---------------------------------------------------------------------------
T.suite("7.3: sem \"Fechar\" nas janelas que têm ×")
-- no código: só os diálogos do KOReader (sem ×) têm Fechar
local bad_src = {}
for f in io.popen("ls lib/repouso_panels*.lua lib/repouso_popup.lua"):lines() do
    local src = io.open(f):read("*a")
    local n = 0
    for line in src:gmatch("[^\n]+") do
        n = n + 1
        if line:find('T("Fechar")', 1, true) and not line:find('id = "close"', 1, true) then bad_src[#bad_src + 1] = f .. ":" .. n end
    end
end
T.eq(table.concat(bad_src, " "), "", "nenhuma janela com Fechar no código")
-- as janelas que se abrem por aí
local opened = {}
local seen_pop = {}
local function sweep(fn, ...)
    local s0 = #S.shown
    pcall(fn, ...)
    for i = s0 + 1, #S.shown do
        local w = S.shown[i]
        if type(w) == "table" and w.buttons and not seen_pop[w] then seen_pop[w] = true; opened[#opened + 1] = w end
    end
end
sweep(Panels.showAgenda, plug)
sweep(Panels.showWeather, plug)
sweep(Panels.showBattery, plug)
sweep(Panels.showTasks, plug)
sweep(Panels.showReadingWeek, plug)
sweep(Panels.showReadingToday, plug)
sweep(Panels.showStreak, plug)
sweep(Panels.showMonth, plug, 0)
sweep(Panels.showPlugins, plug)
sweep(Panels.showMorning, plug, { now = os.time(), events = {}, tasks = {} })
sweep(Panels.showPanelSettings, plug, nil, nil, "today")
sweep(Panels.showPanelSettings, plug, nil, nil, "notes")
sweep(Panels.showEvent, plug, { title = "Reunião", start = os.time() + 3600, calendar = "Casa" })
local with_close = {}
for _, w in ipairs(opened) do
    for _, b in ipairs(Popup.flatButtons(w.buttons)) do
        if b.text == "Fechar" then with_close[#with_close + 1] = tostring(w.title) end
    end
end
T.ok(#opened >= 10, "janelas abertas: " .. #opened)
T.eq(table.concat(with_close, ", "), "", "nenhuma janela aberta tem Fechar")
-- janela fixa sem botões: o corpo fica com a altura do rodapé
local VG2 = require("ui/widget/verticalgroup")
local function bodyH(p) return p.body and p.body[1] and p.body[1].dimen and p.body[1].dimen.h end
local p0b = Popup:new{ title = "A", fixed = true, content = VG2:new{}, buttons = {} }
local p1b = Popup:new{ title = "A", fixed = true, content = VG2:new{}, buttons = { { text = "Um", callback = function() end } } }
T.eq(bodyH(p0b) - bodyH(p1b), Popup.footerHeight(1), "sem botões: o corpo ganha a altura de uma linha de botões")

---------------------------------------------------------------------------
T.suite("7.3: \"Mais…\" nas janelas de nota, cofre e notícia")
local root = (os.getenv("TESTDIR") or "/tmp") .. "/v73ui"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/cofre/Pasta'")
local function put(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
put(root .. "/cofre/Pasta/Nota.md", "# Nota\n\nTexto [[Outra]].\n\n## Parte\n\nmais\n")
put(root .. "/cofre/Outra.md", "# Outra\n\n[[Pasta/Nota]]\n")
plug:setSetting("obsidian_vault", root .. "/cofre")
plug:setSetting("obsidian_note", nil)
plug:setSetting("obsidian_cloud", nil)
local function actionsOf(w)
    local out = {}
    for _, b in ipairs(Popup.allActions(w.buttons)) do out[b.text] = b end
    return out
end
local function checkRows(w, what)
    local rows = Popup.buttonRows(w.buttons)
    local total, ok_rows = 0, true
    for _, r in ipairs(rows) do
        if #r > 4 then ok_rows = false end
        total = total + #r
    end
    T.ok(ok_rows, what .. ": cada linha com no máximo 4 botões")
    T.ok(total <= 4, what .. ": no máximo 4 ações fora da paginação (" .. total .. ")")
end
local function moreOf(w)
    for _, b in ipairs(Popup.flatButtons(w.buttons)) do if b.more then return b end end
end
-- nota sem Voltar
local np = Panels.showNote(plug, "Pasta/Nota.md")
checkRows(np, "nota")
local na = actionsOf(np)
for _, name in ipairs({ "Anotar", "Editar", "Ligações", "Títulos", "Fixar", "Mostrar na aba Notas", "Excluir…", "Grafo" }) do
    T.ok(na[name] ~= nil, "nota: " .. name .. " alcançável")
end
local mb = moreOf(np)
T.ok(mb and mb.text == "Mais…", "nota: botão Mais…")
T.eq(mb.more[#mb.more].text, "Excluir…", "Excluir… por último no Mais…")
local row_names = {}
for _, b in ipairs(Popup.flatButtons(np.buttons)) do row_names[#row_names + 1] = b.text end
T.eq(table.concat(row_names, " · "), "Anotar · À mão · Editar · Mais…", "nota: a linha de botões")
-- 7.3.6: o Mais… abre a lista na própria janela (no lugar da página)
local closed_np = false
np.close = function() closed_np = true end
local s0 = #S.shown
mb.callback(np)
T.ok(#S.shown == s0 and np._more == mb.more, "Mais… abre a lista dentro da janela (nenhuma por cima)")
T.ok(not closed_np, "e a nota continua aberta")
local dlg = np.more_table
T.ok(type(dlg) == "table" and type(dlg.buttons) == "table", "lista de botões no corpo")
T.eq(#dlg.buttons, #mb.more, "um botão por linha")
np:onSwipePage(nil, { direction = "west" })
T.ok(np._more ~= nil, "deslizar não vira página com o Mais… aberto")
np:closeMore()
T.ok(np._more == nil, "‹ Voltar volta à página")
mb.callback(np)
dlg = np.more_table
-- Excluir… ainda pede confirmação
s0 = #S.shown
dlg.buttons[#dlg.buttons][1].callback()
local confirm = S.shown[#S.shown]
T.ok(closed_np, "escolher no Mais… fecha a nota")
T.ok(#S.shown > s0 and confirm and (confirm.ok_callback or confirm.ok_text), "Excluir… pede confirmação")
T.ok(io.open(root .. "/cofre/Pasta/Nota.md") ~= nil, "nada excluído sem confirmar")
-- nota com Voltar: Ligações vai para o Mais…
local nb2 = Panels.showNote(plug, "Pasta/Nota.md", { back = function() end })
checkRows(nb2, "nota com Voltar")
row_names = {}
for _, b in ipairs(Popup.flatButtons(nb2.buttons)) do row_names[#row_names + 1] = b.text end
T.eq(table.concat(row_names, " · "), "‹ Voltar · Anotar · À mão · Mais…", "nota com Voltar: a linha")
T.ok(actionsOf(nb2)["Ligações"] ~= nil, "Ligações no Mais…")
-- o Grafo abre o grafo da nota
s0 = #S.shown
actionsOf(nb2)["Grafo"].callback()
T.ok(#S.shown > s0, "Grafo abre uma janela")

-- notícia
local body_n = string.rep("Um parágrafo de notícia com bastante texto para quebrar.\n\n", 30)
local news_it = { title = "Notícia", feed = "Feed", group = "G", time = os.time(), link = "https://n.example/a" }
local nwp = Panels.showNewsText(plug, news_it, body_n, false)
checkRows(nwp, "notícia")
row_names = {}
for _, b in ipairs(Popup.flatButtons(nwp.buttons)) do row_names[#row_names + 1] = b.text end
T.eq(table.concat(row_names, " · "), "‹ Anterior · Salvar · Mais… · Próxima ›", "notícia: a linha")
local nwa = actionsOf(nwp)
for _, name in ipairs({ "Lista", "Letra menor (A−)", "Letra maior (A+)", "Texto completo" }) do
    T.ok(nwa[name] ~= nil, "notícia: " .. name .. " no Mais…")
end
local closed_nw = false
nwp.close = function() closed_nw = true end
local fbefore = Panels.newsFontIndex(plug)
local nmb = moreOf(nwp)
nmb.callback(nwp)
local ndlg = nwp.more_table
T.ok(nwp._more ~= nil, "7.3.6: Mais… da notícia abre dentro da leitura")
for _, drow in ipairs(ndlg.buttons) do
    if drow[1].text == "Letra maior (A+)" then drow[1].callback() end
end
T.ok(Panels.newsFontIndex(plug) == fbefore + 1, "A+ pelo Mais… muda a letra")
T.ok(not closed_nw, "e a notícia continua aberta")
T.ok(nwp._more == nil, "A+ volta ao texto")
plug:setSetting("news_font", nil)
-- notícia salva: ‹ Salvas · Mais… (Apagar… com confirmação)
local svp = Panels.showNewsText(plug, news_it, body_n, true, { path = root .. "/salva.md", title = "Notícia" })
checkRows(svp, "notícia salva")
row_names = {}
for _, b in ipairs(Popup.flatButtons(svp.buttons)) do row_names[#row_names + 1] = b.text end
T.eq(table.concat(row_names, " · "), "‹ Salvas · Mais…", "notícia salva: a linha")
s0 = #S.shown
actionsOf(svp)["Apagar…"].callback(svp)
T.ok(#S.shown > s0 and S.shown[#S.shown].ok_callback ~= nil, "Apagar… pede confirmação")

-- nota do servidor
local Mindwtr = require("repouso_mindwtr")
local Http = require("repouso_http")
local real_servers, real_request = Mindwtr.cloudServers, Http.request
Mindwtr.cloudServers = function()
    return { { name = "Koofr", address = "https://dav.exemplo.net/dav/Koofr", username = "u", password = "p", folder = "/" } }
end
Http.request = function() return "# Nota\n\nDo servidor.\n", nil, 200 end
plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://dav.exemplo.net/dav/Koofr" })
plug:setSetting("obsidian_remote", "/Obsidian")
s0 = #S.shown
Panels.showVaultNote(plug, "Pasta/Nota.md")
local vp = S.shown[#S.shown]
T.ok(#S.shown > s0 and vp.title, "nota do servidor aberta")
checkRows(vp, "nota do servidor")
row_names = {}
for _, b in ipairs(Popup.flatButtons(vp.buttons)) do row_names[#row_names + 1] = b.text end
T.eq(table.concat(row_names, " · "), "‹ Pasta · No Kindle · Mais…", "nota do servidor: a linha")
local va = actionsOf(vp)
T.ok(va["Mostrar na aba Notas"] and va["Excluir do servidor…"], "Mostrar na aba Notas e Excluir do servidor… no Mais…")
Mindwtr.cloudServers, Http.request = real_servers, real_request
plug:setSetting("obsidian_cloud", nil)
plug:setSetting("obsidian_vault", nil)
os.execute("rm -rf '" .. root .. "'")

---------------------------------------------------------------------------
T.suite("7.3: tela de descanso: a hora do bloqueio num lugar só")
local function allTexts(w)
    local out = {}
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        if type(x.text) == "string" then out[#out + 1] = x.text end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
    end
    walk(w, 0)
    return table.concat(out, "\n")
end
local function countOf(hay, needle)
    local n, p = 0, 1
    while true do
        local a, b = hay:find(needle, p, true)
        if not a then return n end
        n, p = n + 1, b + 1
    end
end
local lnow = os.time{ year = 2026, month = 12, day = 11, hour = 21, min = 47 }
local function lockCtx(extra)
    local lc = { mode = "screensaver", now = lnow, events = {}, show_agenda = true, books = {}, show_battery = true,
        lock_hint = plug.unlockHint(lnow, "lock"), locked_clock = "lock", show_covers = true,
        stats = { today_secs = 600, streak = 4 }, daily_goal_min = 30,
        current_book = { file = "/l/a.epub", title = "Livro", author_text = "Autora", percent = 0.62 },
        quote = { text = "A chuva chegou devagar.", title = "Livro", author = "Autora" }, quote_lines = 4,
        almanac = { moon = true, cover = true } }
    for k, v in pairs(extra or {}) do lc[k] = v end
    return lc
end
Style.setScale("medium")
local TPLS = { "full", "minimal", "reading", "cover", "almanac", "quote" }
for _, tpl in ipairs(TPLS) do
    local ok, w = pcall(V.build, lockCtx({ template = tpl }))
    T.ok(ok, tpl .. ": monta")
    local t = ok and allTexts(w) or ""
    T.eq(countOf(t, "loqueado às"), 1, tpl .. ": a hora do bloqueio aparece uma vez")
    T.ok(t:find("21:47", 1, true) ~= nil, tpl .. ": com a hora")
    local bar = allTexts(V.lockBar(lockCtx({ template = tpl }), 528))
    for _, tlabel in ipairs({ "Dia", "Livro", "Compromisso", "Grifo", "Nota à mão", "Calendário" }) do
        T.ok(not bar:find(tlabel, 1, true), tpl .. ": sem nome de modelo na barra (" .. tlabel .. ")")
    end
end
-- sem dica de desbloqueio (rodapé desligado): a hora vai para a barra de cima
local nohint = allTexts(V.build(lockCtx({ template = "full", lock_hint = false })))
T.eq(countOf(nohint, "loqueado às"), 1, "sem rodapé: a hora uma vez, na barra")
-- relógio: o relógio grande já é a hora, sem "bloqueado às"
local clock = allTexts(V.build(lockCtx({ template = "full", locked_clock = "clock",
    lock_hint = plug.unlockHint(lnow, "clock") })))
T.eq(countOf(clock, "loqueado às"), 0, "estilo relógio: sem \"bloqueado às\"")

T.suite("7.3: tela de descanso sem faixas pretas")
local function darkFrames(w)
    local n = 0
    local function walk(x, d)
        if type(x) ~= "table" or d > 60 then return end
        -- 7.3: faixa preta = fundo escuro com texto dentro (régua e barra de
        -- progresso não contam)
        if type(x.background) ~= "nil" and x.background == V.C.TEXT and allTexts(x) ~= "" then n = n + 1 end
        for _, ch in ipairs(x) do walk(ch, d + 1) end
        if type(x[1]) ~= "table" and type(x.widget) == "table" then walk(x.widget, d + 1) end
    end
    walk(w, 0)
    return n
end
S.battery = 7
for _, tpl in ipairs(TPLS) do
    local w = V.build(lockCtx({ template = tpl }))
    T.ok(allTexts(w):find("carregue o Kindle", 1, true) ~= nil, tpl .. ": o aviso de bateria aparece")
    T.eq(darkFrames(w), 0, tpl .. ": bateria acabando sem faixa preta")
end
S.battery = nil
local rem = V.build({ mode = "panel", now = lnow, events = {}, books = {}, template = "full",
    reminder = "Hora do remédio", show_battery = true })
T.ok(allTexts(rem):find("Hora do remédio", 1, true) ~= nil, "o lembrete aparece")
T.eq(darkFrames(rem), 0, "lembrete do painel sem faixa preta")

T.suite("7.3: o Grifo da Leitura só aparece inteiro")
local long_q = string.rep("Uma frase comprida que não acaba nunca. ", 23)
T.ok(#long_q >= 900, "trecho de 900 letras")
local lr = allTexts(V.build(lockCtx({ template = "reading",
    quote = { text = long_q, title = "Livro", author = "Autora" } })))
T.ok(not lr:find("Uma frase comprida", 1, true), "trecho longo demais: não aparece cortado")
local short_q = "A chuva chegou devagar, molhando os telhados e as janelas, e todos ficaram em casa ouvindo."
local sr = allTexts(V.build(lockCtx({ template = "reading",
    quote = { text = short_q, title = "Livro", author = "Autora" } })))
T.ok(sr:find("A chuva chegou", 1, true) and sr:find("ouvindo", 1, true), "trecho de 120 letras: inteiro")
T.ok(not sr:find("…", 1, true), "sem reticências")

T.suite("7.3: bloquear grava menos no disco e não usa a rede")
Http = require("repouso_http")
local real_open, real_set, real_req = io.open, Dashboard.setSetting, Http.request
local step_writes, flushes, http_calls = 0, 0, 0
plug:setSetting("safe_screensaver", nil)
Dashboard._step_written = nil
io.open = function(p, mode, ...) -- luacheck: ignore
    if mode and mode:find("w") and tostring(p):find("suspensao") then step_writes = step_writes + 1 end
    return real_open(p, mode, ...)
end
Dashboard.setSetting = function(...) flushes = flushes + 1; return real_set(...) end
Http.request = function() http_calls = http_calls + 1; return nil, "sem rede" end
local lok, lerr = pcall(plug.showAsScreensaver, plug, {})
io.open, Dashboard.setSetting, Http.request = real_open, real_set, real_req -- luacheck: ignore
S.runScheduled()
T.ok(lok, "bloqueou: " .. tostring(lerr))
T.ok(step_writes >= 1 and step_writes <= 2, "a marca de etapa é gravada no máximo 2 vezes (" .. step_writes .. ")")
T.eq(flushes, 0, "nenhum ajuste gravado na hora do bloqueio")
T.eq(http_calls, 0, "nenhuma chamada de rede no bloqueio")
-- um segundo bloqueio igual não regrava a mesma etapa à toa
step_writes = 0
io.open = function(p, mode, ...) -- luacheck: ignore
    if mode and mode:find("w") and tostring(p):find("suspensao") then step_writes = step_writes + 1 end
    return real_open(p, mode, ...)
end
pcall(plug.showAsScreensaver, plug, {})
io.open = real_open -- luacheck: ignore
S.runScheduled()
T.ok(step_writes <= 2, "segundo bloqueio: no máximo 2 gravações (" .. step_writes .. ")")

---------------------------------------------------------------------------
T.suite("7.3 (Q1): sem \"Toque para sair\"; estados à esquerda")
S.battery = 82
local function topParts(tc)
    -- a bateria e o resto são dois textos lado a lado: juntos sem quebra
    return (allTexts(V.build(tc)):gsub("\n", ""))
end
local ptxt = topParts({ mode = "standby", now = lnow, events = {}, books = {}, show_battery = true })
T.ok(not ptxt:find("Toque para sair", 1, true), "painel sem dados de rede: sem \"Toque para sair\"")
local tv = topParts({ mode = "standby", now = lnow, events = {}, books = {}, show_battery = true, travel_mode = true })
T.ok(tv:find("Bateria 82% · Modo viagem", 1, true) ~= nil, "modo viagem: \"Bateria 82% · Modo viagem\" à esquerda")
local fresh = topParts({ mode = "standby", now = lnow, events = {}, books = {}, show_battery = true,
    fresh_text = "↻ atualizado 21:10" })
T.ok(fresh:find("↻ atualizado 21:10", 1, true) ~= nil, "com dados: \"atualizado\" à direita")
for _, f in ipairs({ "lib/repouso_view_top.lua", "lib/repouso_view.lua", "lib/repouso_view_pages.lua", "lib/repouso_view_notes.lua", "lib/repouso_view_full.lua", "lib/repouso_context.lua" }) do
    local fh = io.open(f, "r")
    local src = fh and fh:read("*a") or ""
    if fh then fh:close() end
    T.ok(not src:find('T("Toque para sair")', 1, true), f .. ": sem \"Toque para sair\"")
end
S.battery = nil

---------------------------------------------------------------------------
T.suite("7.3 (Q2): os Ajustes trocam no lugar")
local UIM = require("ui/uimanager")
local function tapsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.tap_callback) == "function" then acc[#acc + 1] = w end
    for _, ch in ipairs(w) do tapsOf(ch, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then tapsOf(w[k], acc, seen) end end
    return acc
end
local function tapByText(wpop, needle)
    for _, t in ipairs(tapsOf(wpop.pages)) do
        if table.concat(textsOf(t), "\n"):find(needle, 1, true) then return t end
    end
end
local real_close, real_dirty2, real_show = UIM.close, UIM.setDirty, UIM.show
local closes, fulls, ui_pop, renders, shows = 0, 0, 0, 0, 0
local fscreen = { render = function() renders = renders + 1 end, page = "today" }
plug.standby_screen = fscreen
local qp
UIM.close = function(u, w) closes = closes + 1; return real_close(u, w) end
UIM.show = function(u, w) shows = shows + 1; return real_show(u, w) end
UIM.setDirty = function(_, w, how)
    if how == "full" then fulls = fulls + 1 end
    if w == qp and how == "ui" then ui_pop = ui_pop + 1 end
end
-- 7.24: as linhas do Almanaque aparecem com a faixa dele numa das telas
plug:applyMode("sheet", nil, "panel")
plug:setSetting("day_panel", { "weather", "almanac" }); plug:applyModes()
plug:setSetting("almanac_moon", false)
qp = plug:showPanelSettings(fscreen, nil, "today")
closes, fulls, ui_pop, renders, shows = 0, 0, 0, 0, 0
local moon = tapByText(qp, "☐  Lua")
T.ok(moon ~= nil, "desligado: ☐ (não ○)")
moon.tap_callback()
T.ok(plug:getSetting("almanac_moon") == true, "o toque liga")
T.eq(closes, 0, "sem fechar a janela")
T.eq(shows, 0, "sem abrir outra janela")
T.eq(ui_pop, 1, "a janela é atualizada uma vez (ui)")
T.eq(fulls, 0, "nenhum redesenho inteiro por toque")
T.eq(renders, 0, "o painel por baixo espera a janela fechar")
T.ok(tapByText(qp, "☑  Lua") ~= nil, "ligado: ☑ na mesma janela")
-- desliga de novo, ainda no lugar
tapByText(qp, "☑  Lua").tap_callback()
T.ok(not plug:getSetting("almanac_moon"), "o segundo toque desliga")
plug:setSetting("almanac_moon", nil)
T.eq(closes + shows, 0, "ainda na mesma janela")
-- fechar pelo botão de baixo depois de trocar: redesenha o painel
qp._close_how = "botão Todos os ajustes…"
qp:onCloseWidget()
T.eq(renders, 1, "ao fechar, o painel é redesenhado uma vez")
-- ciclo (Relógio do painel; 7.24: em Economia de bateria) também troca no lugar
plug:setSetting("day_panel", nil)
do -- a página Notícias, com um grupo de feeds
    local RSS = require("repouso_rss")
    local groups0 = RSS.groups
    RSS.groups = function() return { { title = "Jornais", feeds = {} } } end
    fscreen.page = "news"
    qp = plug:showPanelSettings(fscreen, nil, "news")
    closes, shows, ui_pop = 0, 0, 0
    local cyc = tapByText(qp, "Até 20 notícias por feed")
    T.ok(cyc, "a linha que troca de valor")
    if cyc then
        cyc.tap_callback()
        T.eq(plug:getSetting("news_per_feed"), 40, "o toque troca o valor (20 → 40)")
        T.eq(closes + shows, 0, "o ciclo troca no lugar")
        T.eq(ui_pop, 1, "e atualiza a janela uma vez")
    end
    plug:setSetting("news_per_feed", nil)
    RSS.groups = groups0; fscreen.page = "today"
end

T.suite("7.3 (Q2): o modelo se escolhe numa lista e volta sozinho")
plug:applyMode("full", nil, "panel")
qp = plug:showPanelSettings(fscreen, nil, "today")
require("repouso_panels").showModePicker(plug, fscreen, "panel") -- 7.24: por Mais
local picker = S.shown[#S.shown]
T.ok(tostring(picker.title):find("Modelo do painel", 1, true) ~= nil, "a linha do modelo abre a lista")
local leitura = tapByText(picker, "○  Livro")
T.ok(leitura ~= nil, "Leitura na lista (○)")
local toasts0 = #S.infos
closes = 0
leitura.tap_callback()
T.eq(plug:currentMode("panel"), "reading", "um toque escolhe")
local back_pop
for i = #S.shown, 1, -1 do if S.shown[i].pages then back_pop = S.shown[i]; break end end
T.ok(tostring(back_pop.title):find("Ajustes", 1, true) ~= nil, "e volta sozinha para Ajustes")
T.ok(closes >= 1, "a lista fecha")
local said = table.concat(S.infos, "\n", toasts0 + 1)
T.ok(said:find("Modelo do painel: Livro", 1, true) ~= nil, "com o aviso \"Modelo do painel: Livro\"")
T.ok(tapByText(back_pop, "Modelo da tela de descanso") ~= nil, "7.24: ali, só o da tela de descanso")
require("repouso_panels").showModePicker(plug, fscreen, "panel")
picker = S.shown[#S.shown]
T.ok(tapByText(picker, "Muda com a hora") == nil, "7.16: sem Muda com a hora")
T.ok(I18n.DICT.en["Modelo do painel: %s"] and I18n.DICT.es["Modelo da tela de descanso: %s"], "avisos traduzidos")
plug:applyMode("full", nil, "panel")
UIM.close, UIM.setDirty, UIM.show = real_close, real_dirty2, real_show
plug.standby_screen = nil

---------------------------------------------------------------------------
T.suite("7.3 (Q6): \"mais N ›\" quando a lista corta")
local function hitWithText(w, needle)
    for _, h in ipairs(w.repouso_hits or {}) do
        if allTexts(h):find(needle, 1, true) then return h end
    end
end
local many = {}
for i = 1, 20 do many[i] = { title = "Tarefa número " .. i } end
local tw = V.build({ mode = "standby", now = lnow, events = {}, books = {}, page = "tasks", pages = V.PAGES,
    task_list = { focus = {}, today = {}, inbox = many, next = {}, later = {}, waiting = {}, projects = {} } })
local tt = allTexts(tw)
local shown_tasks = countOf(tt, "Tarefa número ")
local more_n = tonumber(tt:match("mais (%d+) tarefas ›"))
T.ok(more_n ~= nil, "20 tarefas: a última linha é \"mais N tarefas ›\"")
T.ok(shown_tasks < 20 and shown_tasks > 0, "a lista cortou (" .. shown_tasks .. " de 20)")
T.eq((more_n or 0) + shown_tasks, 20, "a contagem bate")
local more_hit = hitWithText(tw, "tarefas ›")
T.ok(more_hit and more_hit.action and more_hit.action.tasks, "o toque abre a janela Tarefas")
T.ok(more_hit and more_hit:getSize().h >= 52, "alvo de pelo menos 52 px")
-- poucas tarefas: sem a linha
local few = allTexts(V.build({ mode = "standby", now = lnow, events = {}, books = {}, page = "tasks", pages = V.PAGES,
    task_list = { focus = {}, today = {}, inbox = { { title = "Só uma" } }, next = {}, later = {}, waiting = {}, projects = {} } }))
T.ok(few:find("Só uma", 1, true) and not few:find("mais ", 1, true), "lista inteira: sem \"mais\"")
-- agenda cortada
local evs = {}
for d = 0, 6 do
    for h = 8, 13 do
        local t = os.time{ year = 2026, month = 12, day = 11 + d, hour = h, min = 0 }
        evs[#evs + 1] = { summary = "Compromisso " .. d .. "-" .. h, start = t, finish = t + 1800 }
    end
end
local ww = V.build({ mode = "standby", now = lnow, events = evs, books = {}, page = "week", pages = V.PAGES })
local wtx = allTexts(ww)
local shown_ev = countOf(wtx, "Compromisso ")
local more_ev = tonumber(wtx:match("mais (%d+) compromissos ›"))
T.ok(more_ev ~= nil, "eventos cortados: \"mais N compromissos ›\"")
local in_range = 0
for _, e in ipairs(evs) do if e.start >= os.time{ year = 2026, month = 12, day = 11, hour = 0 } then in_range = in_range + 1 end end
T.eq((more_ev or 0) + shown_ev, in_range, "a contagem bate (" .. shown_ev .. " + " .. tostring(more_ev) .. ")")
local ev_hit = hitWithText(ww, "compromissos ›")
T.ok(ev_hit and ev_hit.action and ev_hit.action.week, "o toque abre a janela Agenda")
T.ok(I18n.DICT.en["mais %d tarefas"] and I18n.DICT.es["mais %d compromissos"], "traduzidos")

---------------------------------------------------------------------------
T.suite("7.3 (Q7): tocar no texto da nota vira a página; editar no toque longo")
local VN = require("repouso_vaultnotes")
local Screen = require("repouso_screen")
local lfs = require("libs/libkoreader-lfs")
local qd = TESTDIR .. "/cofre73q7"
os.execute("rm -rf '" .. qd .. "'")
lfs.mkdir(qd)
local qlong = {}
for i = 1, 120 do qlong[#qlong + 1] = "parágrafo " .. i .. " " .. string.rep("palavra ", 12) end
local qf = io.open(qd .. "/Gama.md", "wb"); qf:write("# Gama\n\n" .. table.concat(qlong, "\n\n") .. "\n"); qf:close()
plug:setSetting("obsidian_note", nil)
plug:setSetting("obsidian_vault", qd)
local qnow = os.time()
VN.setView(nil)
local qdata = VN.pageData(plug, qnow)
VN.setView("Gama.md", 2, qdata.note.mtime)
qdata = VN.pageData(plug, qnow)
local qctx = plug:buildContext("standby")
qctx.pages, qctx.page, qctx.notes = V.PAGES, "notes", qdata
local qv = V.build(qctx)
local holds, edits, fwd, back = {}, 0, nil, nil
for _, h in ipairs(qv.repouso_hits or {}) do
    local a = h.action or {}
    if a.note_edit then edits = edits + 1 end
    if a.note_hold and not a.note_task then
        holds[#holds + 1] = h
        if a.note_page and a.note_page.page == 3 then fwd = h end
        if a.note_page and a.note_page.page == 1 then back = h end
    end
end
T.eq(edits, 0, "nenhum toque simples abre a edição")
T.eq(#holds, 2, "o texto tem duas metades")
T.ok(fwd ~= nil and back ~= nil, "uma metade avança (página 3), a outra volta (página 1)")
if #holds == 2 then
    local w1, w2 = holds[1]:getSize().w, holds[2]:getSize().w
    T.ok(math.abs(w1 - w2) <= 1, "metades do mesmo tamanho")
    T.ok(holds[1]:getSize().h >= 52, "alvos altos")
end
-- tocar na metade direita: página +1 (mesmo com os toques nas áreas desligados)
plug:setSetting("tap_actions", false)
local q_refresh = 0
local real_rp = plug.refreshPanel
plug.refreshPanel = function() q_refresh = q_refresh + 1 end
local function fakeScreen(action)
    local f = setmetatable({}, { __index = Screen })
    f.plugin, f.mode, f.static = plug, "standby", false
    f.hitAt = function() return action end
    f.sincePopup = function() return nil end
    return f
end
local P7 = require("repouso_panels")
local real_edit, real_append = P7.noteEdit, P7.noteAppend
local edited
P7.noteEdit = function(_, rel) edited = "editar " .. tostring(rel) end
P7.noteAppend = function(_, rel) edited = "anotar " .. tostring(rel) end
if fwd then
    fakeScreen(fwd.action):onTapClose(nil, { pos = { x = 500, y = 400 } })
    S.runScheduled()
    T.eq(VN.view.page, 3, "metade direita: a página seguinte")
    T.ok(q_refresh >= 1, "o painel redesenha")
    T.eq(edited, nil, "e nada de teclado")
end
-- toque longo no texto: editar
if holds[1] then
    fakeScreen(holds[1].action):onHoldRefresh(nil, { pos = { x = 300, y = 400 } })
    S.runScheduled()
    T.ok(edited ~= nil and edited:find("Gama.md", 1, true), "o toque longo abre a edição (" .. tostring(edited) .. ")")
end
-- na primeira página, a metade esquerda não vira nada (e não fecha o painel)
VN.setView("Gama.md", 1, qdata.note.mtime)
qctx.notes = VN.pageData(plug, qnow)
local qv1 = V.build(qctx)
local left_noop = false
for _, h in ipairs(qv1.repouso_hits or {}) do
    local a = h.action or {}
    if a.note_hold and not a.note_task and not a.note_page then left_noop = true end
end
T.ok(left_noop, "primeira página: a metade esquerda só tem o toque longo")
T.ok(Screen.alwaysTap({ note_hold = "Gama.md" }), "a metade sem página conta como área (não fecha o painel)")
P7.noteEdit, P7.noteAppend = real_edit, real_append
plug.refreshPanel = real_rp
plug:setSetting("tap_actions", nil)
plug:setSetting("obsidian_vault", nil)
VN.setView(nil)
os.execute("rm -rf '" .. qd .. "'")

---------------------------------------------------------------------------
T.suite("7.3 (Q5): estados vazios com botão")
local function setupHits(w)
    local out = {}
    for _, h in ipairs(w.repouso_hits or {}) do
        if h.action and h.action.setup then out[h.action.setup] = h end
    end
    return out
end
local base5 = { now = lnow, events = {}, books = {}, pages = V.PAGES }
local function ctx5(extra)
    local c5 = {}
    for k, v in pairs(base5) do c5[k] = v end
    for k, v in pairs(extra) do c5[k] = v end
    return c5
end
T.eq(setupHits(V.build(ctx5({ mode = "standby", page = "tasks" }))).tasknotes, nil, "7.25: sem cofre, sem o TaskNotes")
local tk = V.build(ctx5({ mode = "standby", page = "tasks", has_vault = true }))
local th = setupHits(tk)
T.ok(th.mindwtr and th.tasknotes, "Tarefas sem fonte: Conectar o Mindwtr e Usar o TaskNotes")
T.ok(allTexts(tk):find("Suas tarefas aparecem aqui.", 1, true) ~= nil, "com o texto curto")
T.ok(th.mindwtr and th.mindwtr:getSize().h >= 52, "botão de 52 px")
local nt5 = V.build(ctx5({ mode = "standby", page = "notes", notes = { configured = false } }))
T.ok(setupHits(nt5).vault ~= nil, "Notas sem cofre: Escolher a pasta do cofre")
local ag = V.build(ctx5({ mode = "standby", show_agenda = true, calendar_empty_hint = "x" }))
T.ok(setupHits(ag).calendar ~= nil, "Hoje sem calendário: Adicionar calendário")
local wx = V.build(ctx5({ mode = "standby", show_weather = true, weather_hint = "x" }))
T.ok(setupHits(wx).city ~= nil, "clima sem cidade: Escolher a cidade")
for name, w in pairs({ tarefas = tk, notas = nt5, agenda = ag, clima = wx }) do
    T.ok(not allTexts(w):find("Repouso › Avançado", 1, true), name .. ": sem caminho de menu")
end
-- tela de descanso: o toque desbloqueia; só o texto
local ss5 = V.build(ctx5({ mode = "screensaver", show_agenda = true, calendar_empty_hint = "Adicione em Repouso › …",
    lock_hint = "x" }))
T.ok(next(setupHits(ss5)) == nil, "tela de descanso: sem botões")
-- o toque abre o diálogo certo (mesmo com os toques nas áreas desligados)
local opened5 = {}
local real5 = {}
for _, m in ipairs({ "addUrlDialog", "cityDialog", "chooseMindwtrServer", "chooseVaultDir" }) do
    real5[m] = plug[m]
    plug[m] = function() opened5[#opened5 + 1] = m end
end
plug:setSetting("tap_actions", false)
local function tapSetup(action)
    local f = setmetatable({}, { __index = Screen })
    f.plugin, f.mode, f.static = plug, "standby", false
    f.hitAt = function() return action end
    f.sincePopup = function() return nil end
    f:onTapClose(nil, { pos = { x = 100, y = 300 } })
    S.runScheduled()
    return opened5[#opened5]
end
T.eq(tapSetup(setupHits(ag).calendar.action), "addUrlDialog", "Adicionar calendário › abre a URL do calendário")
T.eq(tapSetup(setupHits(wx).city.action), "cityDialog", "Escolher a cidade › abre a cidade")
T.eq(tapSetup(th.mindwtr.action), "chooseMindwtrServer", "Conectar o Mindwtr › escolhe o servidor")
T.eq(tapSetup(setupHits(nt5).vault.action), "chooseVaultDir", "Escolher a pasta do cofre › abre a pasta")
plug:setSetting("obsidian_vault", nil)
T.eq(tapSetup(th.tasknotes.action), "chooseVaultDir", "Usar o TaskNotes › sem cofre: escolhe a pasta")
T.eq(plug:getSetting("tasks_source"), "tasknotes", "e o TaskNotes fica escolhido")
plug:setSetting("tasks_source", nil)
plug:setSetting("tap_actions", nil)
for m, fn in pairs(real5) do plug[m] = fn end
T.ok(I18n.DICT.en["Adicionar calendário ›"] and I18n.DICT.es["Escolher a cidade ›"], "traduzidos")
T.ok(wx:getSize().h <= 800 and ag:getSize().h <= 800 and tk:getSize().h <= 800, "as telas com botões cabem")

-- 7.3.2: a janela fica com todos os gestos (o SimpleUI por baixo abria o livro)
do
    local P = require("repouso_popup")
    local gp = setmetatable({}, { __index = P })
    T.ok(gp:onGesture({ ges = "hold", pos = { x = 10, y = 10 } }) == true, "toque longo não passa para baixo")
    T.ok(gp:onGesture({ ges = "touch", pos = { x = 10, y = 10 } }) == true, "toque inicial não passa para baixo")
    T.ok(gp:onGesture({ ges = "swipe", direction = "north", pos = { x = 10, y = 10 } }) == true, "deslizar não passa para baixo")
end

-- 7.3.5: com uma janela do Repouso aberta, o painel não recebe gestos
do
    local UIW = require("ui/uimanager")
    local P = require("repouso_popup")
    local DS = require("repouso_screen")
    local keep = UIW._window_stack
    UIW._window_stack = { { widget = { is_repouso_popup = true } } }
    T.ok(P.anyOpen(), "acha a janela aberta na pilha")
    local turned = false
    local fake = setmetatable({ onSwipePage = function() turned = true; return true end }, { __index = DS })
    T.ok(fake:onGesture({ ges = "swipe", direction = "west", pos = { x = 300, y = 400 } }) == true and not turned,
        "deslize com janela aberta não muda a página do painel")
    UIW._window_stack = {}
    T.ok(not P.anyOpen(), "sem janela: o painel volta a receber")
    UIW._window_stack = keep
end
