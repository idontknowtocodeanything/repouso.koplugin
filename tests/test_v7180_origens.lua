-- 7.18: concluir, adiar e criar tarefa volta ao lugar de onde você saiu, com uma
-- janela só; e as linhas das listas com a mesma altura, encostadas.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7180"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
plug:setSetting("bg_downloads", false)
plug:setSetting("tasks_source", nil)
local M = require("repouso_mindwtr")
local Popup, Panels = require("repouso_popup"), require("repouso_panels")
local UIManager = require("ui/uimanager")

local day = os.date("%Y-%m-%d")
local function put(done)
    local data = { projects = { { id = "p1", title = "Casa", status = "active" } }, tasks = {
        { id = "a", title = "Pagar a luz", status = done and "done" or "next", projectId = "p1", dueDate = day, contexts = {}, completedAt = done and day or nil },
        { id = "b", title = "Regar", status = "next", projectId = "p1", contexts = {} } } }
    local list = assert(M.reduce(data))
    local function wr(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
    local at = os.time() - (done and 0 or 60)
    wr(M.detailsPath(root), M.serializeDetails(list, at)); wr(M.cachePath(root), M.serialize(list, at))
    wr(M.projectsPath(root), M.serializeProjects(M.projectStats(data)))
    M.invalidate()
end

T.suite("7.18: linhas das listas")
do
    local VG, VS = require("ui/widget/verticalgroup"), require("ui/widget/verticalspan")
    local c, w = Panels.colors and Panels.colors(plug) or require("repouso_view").palette(false), Popup.contentWidth()
    local function box(h) return VG:new{ VS:new{ width = h } } end
    T.eq(Popup.row(box(20), c.bg, function() end):getSize().h, Popup.listRow(), "uma linha de texto: a altura de um dedo")
    T.ok(Popup.listRow() >= 48 and Popup.touchRow() >= 54, "48 px nas listas, 54 nos botões")
    T.ok(Popup.row(box(60), c.bg, function() end):getSize().h > 60, "o texto alto ainda respira")
    T.ok(Popup.row(box(20), c.bg):getSize().h < Popup.listRow(), "sem toque, só o texto e a folga")
    local rows = {}
    for i = 1, 6 do rows[i] = { group = "panel", label = "Opção " .. i, desc = i % 2 == 0 and "curta" or nil, on = true, enabled = true } end
    local seen = {}
    for i, it in ipairs(Panels.panelSettingsItems(w, c, rows, function() end)) do if i > 1 then seen[it:getSize().h] = true end end
    T.ok(seen[Popup.listRow()] and next(seen, next(seen)) == nil, "ajustes: com ou sem descrição, a mesma altura")
    local pages = Popup.paginate({ box(80), VS:new{ width = 30 }, box(80), VS:new{ width = 30 }, box(80) }, 100, w, true)
    T.eq(#pages .. " " .. pages[2]:getSize().h, "3 80", "um respiro não abre página")
    local p = Popup:new{ title = "x", colors = c, fixed = true, pages = { box(10) }, buttons = { { text = "a", callback = function() end } } }
    local D = p.dimen
    T.ok(math.abs((D.h - p.frame:getSize().h) - (D.w - Popup.outerWidth())) <= 4, "a mesma margem dos lados em cima e embaixo")
end

-- uma pilha de janelas de verdade; a confirmação e o teclado ficam à mão
local o = { show = UIManager.show, close = UIManager.close, tick = UIManager.nextTick, stack = UIManager._window_stack,
    complete = M.complete, postpone = M.postpone, add = M.add, conf = plug.mindwtrConfigured, src = plug.mindwtrSource,
    from = plug.tasksSource, between = plug.eventsBetween, scr = plug.standby_screen, nm = package.loaded["ui/network/manager"],
    cards = package.loaded["repouso_cards"] }
local stack, ticks = {}, {}
UIManager._window_stack = stack
UIManager.show = function(_, w) stack[#stack + 1] = { widget = w } end
UIManager.close = function(_, w)
    for i = #stack, 1, -1 do if stack[i].widget == w then
        table.remove(stack, i)
        if w and w.is_repouso_popup then w:onCloseWidget() end
        return
    end end
end
UIManager.nextTick = function(_, f) ticks[#ticks + 1] = f end
local function settle() while ticks[1] do table.remove(ticks, 1)() end end
package.loaded["ui/network/manager"] = { isConnected = function() return true end, runWhenOnline = function(_, f) f() end }
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://exemplo.com", "u", "p" end
plug.tasksSource = function() return "mindwtr" end
plug.eventsBetween = function() return {} end
local during
local function write() settle(); if during then during() end; put(true); return true end
M.complete, M.postpone, M.add = write, write, write

local function popups()
    local out = {}
    for _, e in ipairs(stack) do if e.widget and e.widget.is_repouso_popup then out[#out + 1] = e.widget end end
    return out
end
local function titles() local t = {}; for _, p in ipairs(popups()) do t[#t + 1] = p.title end; return table.concat(t, "|") end
local function button(p, name) for _, b in ipairs(Popup.flatButtons(p.buttons)) do if b.text == name then return b end end end
local function press(p, name) local b = button(p, name); if b.close then p:close() end; b.callback(p) end
local function hasText(w, s)
    if type(w) ~= "table" then return false end
    if type(w.text) == "string" and w.text:find(s, 1, true) then return true end
    for _, k in ipairs(w) do if hasText(k, s) then return true end end
    return false
end
local function tapTask(p, s)
    for _, pg in ipairs(p.pages) do for _, it in ipairs(pg) do if it.tap_callback and hasText(it, s) then it.tap_callback(); return true end end end
end
local function top() local p = popups(); return p[#p] end
local function confirm() local d = stack[#stack].widget; UIManager:close(d); d.ok_callback(); S.runScheduled(); settle() end
local function clean() for i = #stack, 1, -1 do stack[i] = nil end; ticks = {}; put(false) end
local renders = 0
local function panel(page) plug.standby_screen = page and { page = page, render = function() renders = renders + 1 end } or nil; renders = 0 end

T.suite("7.18: concluir e adiar voltam para onde você estava")
for _, act in ipairs({ "Feita ✓", "Amanhã" }) do
    for _, page in ipairs({ "tasks", "today" }) do
        clean(); panel(page)
        Panels.showTaskDetails(plug, M.select(M.load(root), os.time()).today[1] or { title = "Pagar a luz", order = 1 }, select(2, M.load(root)))
        press(top(), act); T.eq(titles(), "Tarefa", "a janela espera a confirmação")
        confirm()
        T.ok(titles() == "" and renders == 1, act .. ", na página " .. page .. ": só a página, redesenhada")
    end
    clean(); panel("tasks"); Panels.showTasks(plug); T.ok(tapTask(top(), "Pagar a luz"), "toque na lista")
    press(top(), act); confirm(); T.eq(titles(), "Tarefas", act .. ", da lista: a lista, uma vez só")
    clean(); panel("tasks"); Panels.showProject(plug, M.loadProjects(root)[1]); T.eq(top().subtitle, "0 de 2 feitas", "projeto antes")
    tapTask(top(), "Pagar a luz"); press(top(), act); confirm()
    T.eq(titles() .. " " .. tostring(top() and top().subtitle), "Casa 1 de 2 feitas", act .. ", do projeto: o projeto, com a contagem de agora")
    local t = os.date("*t"); clean(); panel("today")
    Panels.showDay(plug, os.time{ year = t.year, month = t.month, day = t.day, hour = 0 }, { text = "‹ Mês", callback = function() end })
    T.ok(tapTask(top(), "Pagar a luz"), "toque no dia"); press(top(), act); confirm()
    T.ok(#popups() == 1 and top().title:find(os.date("%d/%m"), 1, true) and button(top(), "‹ Mês"), act .. ", do dia: o dia, que ainda volta ao mês")
end

T.suite("7.18: a gravação demorou e você já está noutro lugar")
clean(); panel("tasks"); Panels.showTasks(plug); tapTask(top(), "Pagar a luz"); press(top(), "Feita ✓")
during = function() during = nil; Panels.showTasks(plug) end
confirm(); T.eq(titles(), "Tarefas", "a lista não abre duas vezes")
clean(); panel("tasks"); Panels.showTasks(plug); tapTask(top(), "Pagar a luz"); press(top(), "Feita ✓")
during = function() during = nil; plug.standby_screen = nil end
confirm(); T.eq(titles(), "", "painel fechado: nada aparece por cima do livro")

T.suite("7.18: o relógio de mesa e o cartão mostram a mudança")
clean(); panel(nil)
local Stand = require("repouso_stand")
local st = Stand.open(plug)
local n, real = 0, st.changed
st.changed = function(...) n = n + 1; return real(...) end
Panels.showTaskDetails(plug, { title = "Pagar a luz", order = 1 }, select(2, M.load(root)))
press(top(), "Feita ✓"); confirm()
T.ok(titles() == "" and n == 1, "o relógio relê e redesenha na hora")
st:onCloseWidget(); T.eq(plug.stand_screen, nil, "fechado: o plugin solta o relógio")
clean()
local poked = 0
package.loaded["repouso_cards"] = { settle = function()
    local C = package.loaded["repouso_cards"]
    if C.touched and not Popup.anyOpen() then C.touched = nil; poked = poked + (M.load(root)[1].title == "Pagar a luz" and 0 or 1) end
end }
package.loaded["repouso_cards"].touched = plug
Panels.showTaskDetails(plug, { title = "Pagar a luz", order = 1 }, select(2, M.load(root)))
press(top(), "Feita ✓"); confirm()
T.eq(poked, 1, "cartão: conferido depois de gravar, e não só ao fechar a janela")

T.suite("7.18: tarefa nova")
local typed
local ID = require("ui/widget/inputdialog")
local o_new = ID.new
ID.new = function(_, d) d.getInputText = function() return typed end; d.onShowKeyboard = function() end; return d end
local function add(text, which)
    typed = text
    stack[#stack].widget.buttons[1][which].callback(); S.runScheduled(); settle()
end
clean(); panel("tasks"); Panels.newTask(plug); add("Comprar pão", 2)
T.ok(titles() == "" and renders == 1, "da aba: a aba redesenhada")
clean(); panel("tasks"); Panels.showTasks(plug); press(top(), "+ Tarefa"); add("Comprar pão", 2); T.eq(titles(), "Tarefas", "da lista: a lista")
clean(); panel("tasks"); Panels.showTasks(plug); press(top(), "+ Tarefa"); add("", 1); T.eq(titles(), "Tarefas", "e ao cancelar também")
ID.new = o_new

UIManager.show, UIManager.close, UIManager.nextTick, UIManager._window_stack = o.show, o.close, o.tick, o.stack
M.complete, M.postpone, M.add = o.complete, o.postpone, o.add
plug.mindwtrConfigured, plug.mindwtrSource, plug.tasksSource, plug.eventsBetween, plug.standby_screen = o.conf, o.src, o.from, o.between, o.scr
package.loaded["ui/network/manager"], package.loaded["repouso_cards"] = o.nm, o.cards
os.execute("rm -rf '" .. root .. "'")
