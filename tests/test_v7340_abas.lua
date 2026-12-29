-- 7.34: Recipes, Games and the desk clock as optional tabs of the panel, and the More
-- window without the last game. The drawing of the two pages is in test_v7340_telas.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local V, Screen, Panels = require("repouso_view"), require("repouso_screen"), require("repouso_panels")
local Tabs, I18n, Games = require("repouso_tabs"), require("repouso_i18n"), require("repouso_games")
I18n.setLanguage("pt")
local KEYS = { "page_order", "page_extra", "recipes_sort", "games_last", "recipe_progress", "tap_actions" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local ORIG = "today,week,tasks,notes,news"
local ALL = { recipes = true, games = true, stand = true }
local function j(t) return table.concat(t, ",") end
local function panel(page)
    local s = Screen:new{ plugin = plug, mode = "standby", page = page }
    plug.standby_screen = s
    return s
end

T.suite("7.34: as páginas em uso")
T.ok(V.pagesIn(nil, nil) == V.PAGES and V.pagesIn(nil, {}) == V.PAGES, "sem escolha: a mesma lista de antes")
T.eq(j(V.pagesIn(nil, ALL)), ORIG .. ",recipes,games,stand", "ligadas entram no fim")
T.eq(j(V.PAGES), ORIG, "sem mexer na lista de fábrica")
T.eq(j(V.pagesIn({ "games", "today", "recipes" }, { games = true })), "games,today,week,tasks,notes,news", "na ordem, só a ligada")
for _, bad in ipairs({ "x", 3, { "recipes" }, { recipes = "sim", outra = true } }) do
    T.eq(j(V.pagesIn(nil, bad)), ORIG, "valor estranho: as de sempre")
end

T.suite("7.34: a janela Mais")
local function more()
    local o = {}
    for i, row in ipairs(plug:showPanelMore(nil).buttons) do
        local r = {}
        for k, b in ipairs(row) do r[k] = b.text:gsub(" ›", "") end
        o[i] = table.concat(r, "+")
    end
    table.remove(o) -- Modelos + Ajustes
    return (table.concat(o, "|"):gsub("^[^|+]+", "A"))
end
plug:setSetting("games_last", { own = "sudoku" })
T.eq(more(), "A+Relógio de mesa|Receitas+Jogos", "sem o último jogo")
for _, c in ipairs({
    { { stand = true }, "A|Receitas+Jogos" }, { { recipes = true }, "A+Relógio de mesa|Jogos" },
    { { games = true }, "A+Relógio de mesa|Receitas" }, { { recipes = true, games = true }, "A+Relógio de mesa" },
    { { stand = true, games = true }, "A|Receitas" }, { ALL, "A" },
}) do
    plug:setSetting("page_extra", c[1])
    T.eq(more(), c[2], "o que é aba não se repete, e nenhuma linha fica vazia")
end
T.eq(Games.last, nil, "e o que só servia ao botão saiu")

T.suite("7.34: a janela Abas")
plug:setSetting("page_extra", nil)
local rows
local show = Panels.showSettingsRows
Panels.showSettingsRows = function(p, s, r, o) rows = r; return show(p, s, r, o) end
local function build() Panels.showPageOrder(plug, nil, "today"); return rows end
local function names()
    local o = {}
    for i, r in ipairs(build()) do o[i] = (r.extra and (r.on and "+" or "-") or "") .. (r.page or r.extra or "volta") end
    return j(o)
end
local function tap(what, dir)
    for _, r in ipairs(build()) do if (dir and r.page or not dir and (r.extra or not r.page and "volta")) == what then return r.toggle(dir) end end
    error("sem a linha " .. what)
end
T.eq(names(), "-recipes,-games,-stand," .. ORIG, "as três em cima, desligadas")
T.eq(rows[3].label, "Relógio de mesa", "com o nome inteiro")
tap("games")
T.eq(names(), "-recipes,+games,-stand," .. ORIG .. ",games", "ligada: entra no fim, e a linha não sai do lugar")
T.eq(plug:getSetting("page_order"), nil, "sem guardar ordem nenhuma")
tap("games", -1); tap("games", -1)
T.eq(names(), "-recipes,+games,-stand,today,week,tasks,games,notes,news,volta", "e sobe")
tap("games")
T.eq(names(), "-recipes,-games,-stand," .. ORIG, "desligada: sai")
T.eq(plug:getSetting("page_extra"), nil, "sem nenhuma, nada guardado")
tap("tasks", -1); tap("games")
T.eq(names(), "-recipes,+games,-stand,today,tasks,week,games,notes,news,volta", "ligar de novo: no lugar em que estava, mesmo movendo outra no meio")
tap("volta")
T.eq(names(), "-recipes,+games,-stand," .. ORIG .. ",games", "Voltar à ordem original volta só a ordem")
Panels.showSettingsRows = show
for page, title in pairs({ recipes = "Ajustes · Receitas", games = "Ajustes · Jogos" }) do
    local w = Panels.showPanelSettings(plug, nil, nil, page)
    T.ok(w.title == title and w.buttons[1].text == "Abas", "Ajustes do painel: " .. title)
end

T.suite("7.34: o painel com as abas")
local keep = package.loaded["repouso_recipes"]
local reads, recipes, prog = 0, {}, {}
package.loaded["repouso_recipes"] = {
    list = function(o)
        reads = reads + 1
        local out = {}
        for i, r in ipairs(recipes) do out[i] = r end
        if o == "name" then table.sort(out, function(a, b) return a.title < b.title end) end
        return out
    end,
    progress = function(id) return prog[id] end,
}
recipes = { { id = "torta", title = "Torta", state = "ok", time_min = 40 }, { id = "bolo", title = "Bolo", state = "ok" },
    { id = "@x", title = "Sopa", state = "link" } }
prog.bolo = { step = 2, at = os.time() }
plug:setSetting("page_extra", ALL)
local seen
local build0 = V.build
V.build = function(ctx) seen = ctx; return build0(ctx) end
local s = panel()
T.eq(reads, 0, "abrir o painel não lê receita nenhuma")
s:onSwipePage(nil, { direction = "east" })
T.eq(s.page, "games", "deslizar pula o relógio")
s:onSwipePage(nil, { direction = "east" })
T.eq(s.page .. reads, "recipes1", "e a página lê ao aparecer")
local d = seen.tab_data.recipes
T.ok(d.started == 1 and d.rows[1].id == "bolo" and d.rows[1].cook and d.rows[1].note == "passo 2", "a começada vem primeiro")
T.ok(d.rows[2].note == "40 min" and not d.rows[2].cook and d.rows[3].note == "só o link" and d.sort == "recent" and type(d.receive) == "boolean", "as outras, com a nota de sempre")
s:render()
T.eq(reads, 1, "o minuto que passa não lê de novo")
Tabs.run(plug, { recipes_sort = true })
T.eq(seen.tab_data.recipes.rows[2].title .. seen.tab_data.recipes.sort, "Sopaname", "por nome, já na tela")
s.isCovered = function() return true end
recipes[4] = { id = "arroz", title = "Arroz", state = "ok" }
local n = reads
s._built = nil; s:returned()
T.eq(reads, n, "com uma janela por cima, nada se lê")
s.isCovered = nil
s:returned()
T.eq(#seen.tab_data.recipes.rows, 4, "fechou a janela: a receita nova aparece")
local renders, r0 = 0, s.render
s.render = function(x) renders = renders + 1; return r0(x) end
s:returned()
T.eq(renders, 0, "sem nada novo, a tela não se refaz")
s.render = nil
local Safe = require("repouso_safe")
Safe.locking = true
n = reads; s:returned(); T.eq(Tabs.data(plug, "recipes", { data = {}, page = 1 }), nil, "no bloqueio, não lê")
T.eq(reads, n, "nem ao pintar"); Safe.locking = false

T.suite("7.34: o relógio de mesa não é página")
local went = 0
plug.openStand = function() went = went + 1 end
s:goPage("stand")
T.ok(went == 1 and s.page == "recipes", "abre por cima, e a página fica")
plug.openStand = nil
for _, p in ipairs({ "stand", "reading", "x" }) do T.eq(panel(p).page, "today", "aberto em " .. p .. ": Hoje") end
s = panel("recipes"); plug:setSetting("page_extra", { games = true }); s:render()
T.eq(s.page, "today", "desligou a aba em que estava: Hoje")
s:goPage("recipes"); T.eq(s.page, "today", "atalho para a aba desligada: fica onde está")
plug:setSetting("page_extra", ALL)

T.suite("7.34: os toques das duas páginas")
panel("recipes")
local UI = require("repouso_recipe_ui")
local list0, lists = UI.list, 0
UI.list = function(...) lists = lists + 1; return list0(...) end
package.loaded["repouso_recipes"].get = function() return nil end
plug:runAction({ recipe = "sumiu" })
T.eq(lists, 0, "a receita que não abre volta à página, sem a janela Receitas")
package.loaded["repouso_recipes"].delete = function(id) table.remove(recipes, 1); return true, id end
n = #seen.tab_data.recipes.rows
UI.delete(plug, { id = "torta", title = "Torta" })
T.ok(lists == 0 and #seen.tab_data.recipes.rows == n - 1, "excluir: a página já sem ela")
plug:openRecipes(); T.eq(lists, 1, "pela ação do KOReader, a janela de sempre")
UI.delete(plug, { id = "bolo", title = "Bolo" }); T.eq(lists, 2, "e dela se volta a ela")
UI.list = list0
local Loader = package.loaded["pluginloader"]
local played, store = {}, 0
local function mod(id, item) return { path = "plugins/" .. id .. ".koplugin", name = id, addToMainMenu = function(_, m) m[id] = item end } end
local set = { hex = mod("hex", { text = "Hex", callback = function() played[#played + 1] = "hex" end }),
    storefront = mod("storefront", { text = "Loja", callback = function() store = store + 1 end }),
    puzzle = { path = "plugins/puzzle.koplugin", addToMainMenu = function() error("defeito") end } }
local asked = 0
set.calibre2 = { path = "x", addToMainMenu = function() asked = asked + 1 end }
package.loaded["pluginloader"] = { loaded_plugins = set }
plug:setSetting("games_last", nil)
s = panel("games")
local g = seen.tab_data.games
T.ok(#g.rows == 3 and g.store and not g.rows[1].note and g.rows[1].icon == "jogo_numeros", "os dois do Repouso e o instalado; o quebrado não derruba")
T.eq(asked, 0, "sem perguntar nada a quem não é jogo")
plug:runAction({ game = g.rows[3].key })
T.eq(played[1], "hex", "o toque abre o jogo")
s:returned()
T.ok(seen.tab_data.games.rows[1].title == "Hex" and seen.tab_data.games.rows[1].note == "último", "na volta, ele em primeiro")
plug:runAction({ games_store = true }); T.eq(store, 1, "a loja")
local GL, open = require("repouso_gamelist"), nil
local o0 = GL.open
GL.open = function(...) open = o0(...); return open end
plug:runAction({ games_choose = true })
T.ok(open.picking and #open.rest > 0, "Mostrar na lista abre direto nela")
open:onBack(); T.ok(open.closed or not open.picking or S.closed, "e Voltar fecha")
plug:runAction({ game = "nada" }); T.ok(open and not open.picking and #open.items == 3, "um jogo que sumiu: a lista")
GL.open = o0
local model = Games.model
Games.model = function(p, l, b) if not l then error("defeito") end; return model(p, l, b) end
T.eq(#Tabs.data(plug, "games", nil).rows, 2, "a lista estragada: os dois do Repouso")
Games.model = model
s.tabs.page = 1; plug:runAction({ tab_page = 1 }); T.eq(s.tabs.page, 1, "uma folha só: não passa dela")
plug:runAction({ tab_page = -9 }); T.eq(s.tabs.page, 1, "nunca antes da primeira")
plug:setSetting("tap_actions", false)
for _, k in ipairs({ "recipe", "recipes_sort", "recipes_sync", "recipes_receive", "game", "games_choose", "games_store", "tab_page" }) do
    T.ok(Screen.alwaysTap({ [k] = true }) and Tabs.handles({ [k] = true }), "botão é botão: " .. k)
end
package.loaded["pluginloader"], package.loaded["repouso_recipes"], V.build = Loader, keep, build0

T.suite("7.34: a barra com 6 a 10 células")
local TextWidget = require("ui/widget/textwidget")
for _, sz in ipairs({ { 600, 800 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = sz[1], sz[2]
    for _, lang in ipairs({ "pt", "en", "es" }) do
        I18n.setLanguage(lang)
        for n_extra = 0, 3 do
            local extra = {}
            for i = 1, n_extra do extra[V.EXTRA[i]] = true end
            local texts, new = {}, TextWidget.new
            TextWidget.new = function(c, o) if o.max_width then texts[#texts + 1] = o end; return new(c, o) end
            local dots = V.pageDots({ mode = "standby", page = "today", pages = V.pagesIn(nil, extra) }, math.floor(sz[1] * 0.88))
            TextWidget.new = new
            local one, fits = true, true
            for _, t in ipairs(texts) do
                one = one and t.face.size == texts[1].face.size
                local w = new(TextWidget, { text = t.text, face = t.face, bold = true })
                fits = fits and w:getSize().w <= t.max_width
            end
            T.ok(#texts == 7 + n_extra and one and fits, lang .. ": " .. #texts .. " nomes inteiros, na mesma letra")
            T.ok(texts[1].max_width >= require("repouso_style").px(54), "alvo de 54 px")
            T.eq(dots:getSize().w, math.floor(sz[1] * 0.88), "sem empurrar a página")
        end
    end
end
S.screen_w, S.screen_h = 600, 800
I18n.setLanguage("pt")

T.suite("7.34: um plugin que estraga a lista não impede o Sudoku")
do
    local G, Safe = require("repouso_games"), require("repouso_safe")
    local model, call, opened = G.model, Safe.call, nil
    G.model = function(p, loaded, tab) if not loaded then error("quebrado") end; return model(p, loaded, tab) end
    Safe.call = function(_, f) opened = f end
    local ok = pcall(G.play, plug, "repouso:sudoku")
    G.model, Safe.call = model, call
    T.ok(ok and type(opened) == "function", "abre o do Repouso")
    local Screen = require("repouso_screen")
    local s = setmetatable({ tabs = { data = { games = {} } }, page = "games", scheduleTick = function() end,
        render = function(x) x._built = true end }, { __index = Screen })
    local covered = true
    s.isCovered = function() return covered end
    s:onResume(); T.eq(s._built, nil, "coberto ao acordar: relê quando voltar a ser visto")
    covered = false
    s:onResume(); T.eq(s._built, true, "à vista e com dados: não relê")
    s.tabs.data = {}
    s:onResume(); T.eq(s._built, nil, "aberto bloqueado, sem dados: relê")
end

T.suite("7.34: exportar, importar e idiomas")
local keys = {}
for _, k in ipairs(Dashboard.exportKeys()) do keys[k] = true end
T.ok(keys.page_extra, "vai no Exportar")
plug:setSetting("page_extra", nil)
T.ok(plug:importSettings('return { ["page_extra"] = { ["recipes"] = true, ["velha"] = true } }'), "importa")
T.eq(j(V.pagesIn(nil, plug:getSetting("page_extra"))), ORIG .. ",recipes", "e a desconhecida não quebra")
for _, lang in ipairs({ "en", "es" }) do
    for _, t in ipairs({ "Abas", "Receitas", "Jogos", "Relógio", "Esta página não tem ajustes próprios." }) do
        T.ok(I18n.DICT[lang][t], lang .. ": " .. t)
    end
end
plug.standby_screen = nil
for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
