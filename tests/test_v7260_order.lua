-- 7.26: the order of the panel tabs: the bar and the swipe follow the same order,
-- a strange order never breaks the panel, and untouched nothing changes.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local V, Screen, Panels = require("repouso_view"), require("repouso_screen"), require("repouso_panels")
local I18n, Style = require("repouso_i18n"), require("repouso_style")
I18n.setLanguage("pt")
local KEYS = { "page_order", "obsidian_vault" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local ORIG = "today,week,tasks,notes,news"
local function j(t) return table.concat(t, ",") end

-- the tabs the bar draws, from left to right
local function bar()
    local v, out = plug:buildView("standby"), {}
    local function walk(w, seen)
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if type(w.action) == "table" and w.action.page then out[#out + 1] = w.action.page end
        for _, c in ipairs(w) do walk(c, seen) end
    end
    walk(v, {})
    return j(out)
end

T.suite("7.26: a ordem guardada")
T.eq(j(V.pagesIn(nil)), ORIG, "sem mexer: a de sempre")
T.ok(V.pagesIn(nil) == V.PAGES, "a mesma lista")
T.eq(j(V.pagesIn({ "news", "today" })), "news,today,week,tasks,notes", "página que falta vai para o fim")
T.eq(j(V.pagesIn({ "reading", "tasks", "tasks", 7, "x" })), "tasks,today,week,notes,news", "desconhecida ou repetida sai")
T.eq(j(V.pagesIn({})), ORIG, "vazia")
T.eq(j(V.pagesIn("tasks")), ORIG, "tipo errado")
T.eq(j(V.PAGES), ORIG, "a lista original não muda")

T.suite("7.26: a barra e o deslize")
T.eq(bar(), ORIG, "sem mexer, a barra de sempre")
plug:setSetting("page_order", { "tasks", "today", "notes", "week", "news" })
T.eq(bar(), "tasks,today,notes,week,news", "a barra na ordem escolhida")
local scr = Screen:new{ plugin = plug, mode = "standby" }
T.eq(scr.page, "today", "o painel continua abrindo em Hoje")
scr:onSwipePage(nil, { direction = "west" })
T.eq(scr.page, "notes", "deslizar: a vizinha da direita")
scr:onSwipePage(nil, { direction = "east" }); scr:onSwipePage(nil, { direction = "east" })
T.eq(scr.page, "tasks", "e a da esquerda")
scr:onSwipePage(nil, { direction = "east" })
T.eq(scr.page, "news", "da primeira, dá a volta")
scr:goPage("week")
T.eq(scr.page, "week", "tocar na aba vai a ela")
scr:goPage("receitas")
T.eq(scr.page, "week", "página que não existe: fica onde está")
for _, bad in ipairs({ { "x" }, { 1, 2 }, "tasks", 3, { news = true } }) do
    plug:setSetting("page_order", bad)
    T.eq(bar(), ORIG, "ordem estranha: o painel abre com as abas de sempre")
    local s = Screen:new{ plugin = plug, mode = "standby" }
    T.ok(pcall(s.onSwipePage, s, nil, { direction = "west" }) and s.page == "week", "e desliza")
end

T.suite("7.26: a janela Abas")
plug:setSetting("page_order", nil)
local function orderButton(page)
    local w = Panels.showPanelSettings(plug, nil, nil, page)
    for _, b in ipairs(w.buttons) do if b.text == "Abas" then return b, w end end
    return nil, w
end
for _, page in ipairs(V.PAGES) do T.ok(orderButton(page), "nos ajustes de qualquer página: " .. page) end
local pop = Panels.showPageOrder(plug, nil, "tasks")
-- the buttons of each row: { name, up, down }
local function lines()
    local out, extra = {}, nil
    local all = {}
    for _, pg in ipairs(pop.pages) do for _, row in ipairs(pg) do all[#all + 1] = row end end
    for _, row in ipairs(all) do
        local bs = {}
        if type(row[2]) == "table" and row[2][1] and not row.tap_callback then row = row[#row] end -- (under the label)
        for _, w in ipairs(row) do
            if type(w) == "table" and w.bordersize then bs[#bs + 1] = w end
        end
        if #bs == 2 then out[#out + 1] = { row[1].text, bs[1], bs[2] } elseif row.tap_callback and #out > 0 then extra = row end -- (the switches come before)
    end
    return out, extra
end
local function names() local t = {}; for _, l in ipairs(lines()) do t[#t + 1] = l[1] end; return j(t) end
T.eq(names(), "Hoje,Semana,Tarefas,Notas,Notícias", "as cinco páginas")
local l, extra = lines()
T.ok(not l[1][2].tap_callback and l[1][3].tap_callback and l[5][2].tap_callback and not l[5][3].tap_callback,
    "a primeira não sobe e a última não desce")
T.ok(not extra, "sem Voltar à ordem original enquanto ela é a original")
local sz = l[2][2]:getSize()
T.ok(sz.w >= Style.px(54) and sz.h >= Style.px(54), "botões de pelo menos 54 px")
T.eq(#pop.pages, 1, "tudo numa página")
S.shown = {}
pop.buttons[1].callback()
T.eq(S.shown[1].title, "Ajustes · Tarefas", "‹ Ajustes volta aos da página de onde veio")
l[3][2].tap_callback()
T.eq(names(), "Hoje,Tarefas,Semana,Notas,Notícias", "▲ sobe uma")
T.eq(j(plug:getSetting("page_order")), "today,tasks,week,notes,news", "guardada")
lines()[4][3].tap_callback()
T.eq(names(), "Hoje,Tarefas,Semana,Notícias,Notas", "▼ desce uma")
T.eq(bar(), "today,tasks,week,news,notes", "e a barra segue")
extra = select(2, lines())
T.ok(extra, "Voltar à ordem original aparece")
extra.tap_callback()
T.ok(names() == "Hoje,Semana,Tarefas,Notas,Notícias" and plug:getSetting("page_order") == nil, "e desfaz tudo")
lines()[1][3].tap_callback(); lines()[2][2].tap_callback()
T.eq(plug:getSetting("page_order"), nil, "voltar à mão à ordem original não deixa nada guardado")

T.suite("7.26: exportar, importar e idiomas")
local keys = {}
for _, k in ipairs(Dashboard.exportKeys()) do keys[k] = true end
T.ok(keys.page_order, "vai no Exportar")
T.ok(plug:importSettings('return { ["page_order"] = { [1] = "news", [2] = "velha" } }'), "importa")
T.eq(bar(), "news,today,week,tasks,notes", "e um arquivo com uma página que saiu não quebra")
for _, lang in ipairs({ "en", "es" }) do
    for _, s in ipairs({ "Abas", "ORDEM, DA ESQUERDA PARA A DIREITA", "Voltar à ordem original" }) do
        T.ok(I18n.DICT[lang][s], lang .. ": " .. s)
    end
end
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
