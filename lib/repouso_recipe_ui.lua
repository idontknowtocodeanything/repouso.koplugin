--[[--
7.26: More › Recipes: the list, the open recipe, "Full text" and the notices of a
link that has not become a recipe yet. The cooking screens are in
repouso_recipe_cook.lua; saving and fetching, in repouso_recipes.lua and
repouso_recipe_inbox.lua. From the list only the tapped recipe is opened.
]]
require("repouso_compat")
local Count = require("repouso_recipe_count")
local Font = require("ui/font")
local Popup = require("repouso_popup")
local Recipe = require("repouso_recipe_cook")
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local Text = require("repouso_recipe_text")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local View = require("repouso_view")
local T = require("repouso_i18n").T

local UI = { MAX = 100, RESUME = 3 } -- list lines (recipes and links); recipes in "Continue"

-- the data side: nil if the module is missing or does not open
local function data(name)
    local ok, m = pcall(require, name)
    if ok and type(m) == "table" then return m end
    require("logger").warn("Repouso: receitas:", m)
end
-- calls Recipes[fn]; an error there becomes nil, and the warning goes to the log
local function ask(fn, ...)
    local R = data("repouso_recipes")
    if not R then return nil end
    local ok, a, b = pcall(R[fn], ...)
    if ok then return a, b end
    Safe.background("receitas", error, a, 0)
end

local function line(w, c, t, k, color)
    return TextBoxWidget:new{ text = t, face = Font:getFace((View.resolveFonts()), Style.fsize(k, 9)), width = w,
        fgcolor = color or c.text, bgcolor = c.bg, line_height = 0.4 }
end
local function stack(...)
    local g = VerticalGroup:new{ align = "left" }
    for _, x in ipairs({ ... }) do
        if #g > 0 then g[#g + 1] = VerticalSpan:new{ width = Style.px(12) } end
        g[#g + 1] = x
    end
    return g
end

local function close(p) if p then UIManager:close(p) end end
-- closes the window before opening another (Repouso's stay on top of the screens)
local function after(get, fn) return function() close(get()); fn() end end

-- 7.34: where to go back to: the Recipes tab, if it all started there, or the list
local function home(plugin)
    local Tabs = require("repouso_tabs")
    if UI.in_tab and Tabs.on(plugin, "recipes") then return Tabs.update(plugin, "recipes") end
    return UI.list(plugin)
end
-- something arrived: whatever is showing the recipes shows it too
local function arrived(plugin)
    if UI.open_list then UI.list(plugin, UI.open_list.page) end
    require("repouso_tabs").update(plugin, "recipes")
end

-- ------------------------------------------------------------------ the list
function UI.sortOf(plugin) return plugin:getSetting("recipes_sort") == "name" and "name" or "recent" end

-- the reason, in the words of whoever fetches
local function why(code)
    local Inbox = data("repouso_recipe_inbox")
    local ok, t = pcall(function() return Inbox.reason(code) end)
    return ok and t or T("Não deu para buscar agora. Tente de novo mais tarde.")
end

-- no standing notice over someone who is cooking
local function tell(t) if not Recipe.active or Popup.anyOpen() then Popup.brief(t) end end

local function plural(n, one, many) return n == 1 and T(one) or string.format(T(many), n) end

--- Fetches what is on Koofr. The list is only rebuilt if still open.
function UI.sync(plugin, accepted)
    local Inbox = data("repouso_recipe_inbox")
    if not Inbox then return tell(why()) end
    local ready, err = Inbox.ready(plugin)
    if not ready then return tell(why(err)) end
    tell(T("Buscando receitas…"))
    local Tls = require("repouso_tls")
    Tls.waiting = {}
    Inbox.sync(Safe.wrap("receitas", function(res)
        res = type(res) == "table" and res or {}
        local new, failed = tonumber(res.new) or 0, tonumber(res.failed) or 0
        if new > 0 or failed > 0 then arrived(plugin) end
        if res.ask then return UI.ask(plugin, res.ask) end
        if res.err == "certificado" and not Recipe.active and Tls.ask(plugin, { force = true, -- 7.31
            again = function() UI.sync(plugin, accepted) end }) then return end
        if res.err then return tell(why(res.err)) end
        if new > 0 then return tell(plural(new, "1 receita nova", "%d receitas novas")) end
        tell(failed > 0 and T("Chegou um link, mas não deu para ler a receita.") or T("Nenhuma receita nova."))
    end), plugin, accepted)
end

--- The Koofr folder already had files: the question, once, before touching them.
function UI.ask(plugin, n)
    if Recipe.active or require("device").screen_saver_mode then return end -- left for the next Sync
    Popup.confirm({ modal = true,
        text = plural(n, "A pasta Receitas do Koofr já tem 1 arquivo.", "A pasta Receitas do Koofr já tem %d arquivos.") .. " "
            .. T("O Repouso guarda as receitas no Kindle e apaga os arquivos de lá. Continuar?"),
        ok_text = T("Continuar"), cancel_text = T("Cancelar"),
        ok_callback = Safe.later("receitas", function() UI.sync(plugin, true) end),
    })
end

-- receiving by QR code: the module, or nil if it cannot receive here
function UI.receiver()
    local Receive = data("repouso_recipe_receive")
    local ok, yes = pcall(function() return Receive.available() end)
    return ok and yes and Receive or nil
end

--- The phone sends via the QR code. What arrives appears in the list, if it is open.
function UI.receive(plugin)
    local Receive = UI.receiver()
    if not Receive then return end
    Receive.open(plugin, function(id)
        -- a download that ended later, with the code open again: the list waits for it to close
        if Receive.active then Receive.active.changed = true; return end
        if id then close(UI.open_list); return UI.recipe(plugin, id) end
        arrived(plugin)
    end)
end

-- is there a Koofr to sync? (inside the vault counts: the button says why it cannot)
function UI.hasCloud(plugin)
    local Inbox = data("repouso_recipe_inbox")
    local ok, ready, err = pcall(function() return Inbox.ready(plugin) end)
    return ok and (ready or err ~= "sem_koofr")
end

--- What the list shows: { { recipe, step }, … }, with the recently started ones first; how many
--- of those, and how many are downloaded (the ones that count toward the limit). nil: did not open.
function UI.entries(plugin)
    local list = ask("list", UI.sortOf(plugin))
    if type(list) ~= "table" then return nil end
    local going, ready, up = {}, 0, {}
    for _, r in ipairs(list) do
        if r.state == "ok" then ready = ready + 1 end
        local p = r.state == "ok" and #going < UI.RESUME and ask("progress", r.id)
        if type(p) == "table" and (tonumber(p.step) or 0) >= 1 then
            going[#going + 1] = { r, p.step, tonumber(p.at) or 0 }
            up[r] = true
        end
    end
    table.sort(going, function(a, b) return a[3] > b[3] end)
    local out, started = going, #going
    for _, r in ipairs(list) do if not up[r] then out[#out + 1] = { r } end end
    return out, started, ready
end

function UI.list(plugin, page)
    local Panels = require("repouso_panels")
    local c, w, items, popup = View.palette(plugin:isDarkRender()), Popup.contentWidth(), {}, nil
    local function get() return popup end
    local sort = UI.sortOf(plugin)
    local list, started, ready = UI.entries(plugin)
    local broken = not list
    if broken then list, started, ready = {}, 0, 0 end
    local function section(t)
        items[#items + 1] = { keep_with_next = true, widget = VerticalGroup:new{ align = "left",
            VerticalSpan:new{ width = Style.px(10) },
            View.trackedText(t, Font:getFace((View.resolveFonts()), Style.fsize(0.026, 9)), c.secondary, w) } }
    end
    local function row(r, step)
        items[#items + 1] = Panels.vaultRow(w, c, step and "▸" or "·", Text.cut(Text.clean(r.title), 120), nil,
            after(get, function() UI.recipe(plugin, r.id, { cook = step ~= nil }) end), nil, Text.side(r, step))
    end
    if #list > 0 and started > 0 then section(T("Continuar")) end
    for i = 1, math.min(#list, UI.MAX) do
        if i == started + 1 and i > 1 then section(T("Outras")) end
        row(list[i][1], list[i][2])
    end
    local buttons = {}
    if UI.hasCloud(plugin) then buttons[1] = { text = T("Sincronizar ›"), callback = function() UI.sync(plugin) end } end
    if UI.receiver() then buttons[#buttons + 1] = { text = T("Receber ›"), callback = function() UI.receive(plugin) end } end
    if #list > 0 then
        table.insert(buttons, 1, { text = T(sort == "name" and "por nome ⇅" or "recentes ⇅"), callback = function()
            plugin:setSetting("recipes_sort", sort ~= "name" and "name" or nil)
            UI.list(plugin)
        end })
    else
        table.insert(buttons, 1, { text = T("Fechar"), callback = function() close(popup) end })
        items[1] = broken and line(w, c, T("Não deu para abrir as receitas."), 0.034)
            or stack(line(w, c, T("Nenhuma receita ainda."), 0.034),
                line(w, c, T("Toque em Receber e aponte a câmera do celular."), 0.030))
    end
    local old = UI.open_list
    UI.open_list, UI.in_tab = nil, nil
    close(old)
    popup = Popup:new{ title = T("Receitas"), colors = c, fixed = #list > 0, page = page,
        subtitle = ready > 0 and plural(ready, "1 receita", "%d receitas") or nil,
        pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true), buttons = buttons }
    popup.page = math.max(1, math.min(tonumber(page) or 1, #popup.pages))
    popup:build()
    local gone = popup.onCloseWidget
    popup.onCloseWidget = function(p)
        if UI.open_list == p then UI.open_list = nil end
        return gone(p)
    end
    UI.open_list = popup
    UIManager:show(popup)
    return popup
end

-- ------------------------------------------------------------------ a recipe
function UI.delete(plugin, r)
    local ok, token = ask("delete", r.id)
    home(plugin)
    if not ok then return Popup.brief(T("Não deu para excluir.")) end
    require("repouso_undo").show(plugin, string.format(T("Excluída: %s"), Text.cut(Text.clean(r.title), 60)), function()
        if not ask("restore", token or r.id) then return Popup.brief(T("Não deu para desfazer.")) end
        home(plugin)
    end)
end

--- The running text in full screen: the whole recipe or, without one, the site's page.
function UI.text(plugin, title, about, md, back, remove)
    local c, w, h = View.palette(plugin:isDarkRender()), Popup.contentWidth(true), Popup.fixedBodyHeight(0, true)
    local popup
    local up = function(fn) return function() close(popup); if fn then fn() end end end
    popup = Popup:new{ title = title, subtitle = about, colors = c, fixed = true, fullscreen = true, tap_pages = true,
        pages = Popup.paginate(require("repouso_panels").markdownItems(w, c, md, { max_h = h }), h, w, true),
        buttons = {
            { text = T("‹ Voltar"), callback = up(back) }, { text = T("Excluir"), callback = up(remove) },
        } }
    UIManager:show(popup)
    return popup
end

local PASTE = { recusou = true, sem_receita = true, nao_existe = true, grande = true }

--- Only the link arrived, or the site did not give the recipe.
function UI.waiting(plugin, r)
    local c, w, popup = View.palette(plugin:isDarkRender()), Popup.contentWidth(), nil
    local function get() return popup end
    local failed = r.state == "failed"
    local raw = type(r.raw) == "string" and r.raw:find("%S") and r.raw
    local function back() home(plugin) end
    local function remove() UI.delete(plugin, r) end
    local function fetch()
        local Inbox = data("repouso_recipe_inbox")
        if not Inbox then return Popup.brief(why()) end
        Popup.brief(T("Baixando a receita…"))
        Inbox.fetch(r.id, Safe.wrap("receitas", function(res)
            res = type(res) == "table" and res or {}
            if popup.gone then -- the person already left here: only the list, if it is open
                return arrived(plugin)
            end
            if res.err then return Popup.brief(why(res.err)) end
            close(popup)
            UI.recipe(plugin, res.id or r.id)
        end), plugin)
    end
    local buttons = { { text = T("‹ Voltar"), callback = after(get, back) } }
    local del = { text = T("Excluir"), callback = after(get, remove) }
    local again = { text = T("Tentar de novo"), callback = fetch, keep = true }
    -- the site does not give the recipe: its text, copied on the phone, solves it
    local paste = failed and PASTE[r.reason or "sem_receita"] and UI.receiver() and { text = T("Receber ›"),
        callback = after(get, function() home(plugin); UI.receive(plugin) end) }
    if failed and raw then
        buttons[2] = { text = T("Ler a página ›"), callback = after(get, function()
            UI.text(plugin, Text.clean(r.title), r.site, raw, function() UI.waiting(plugin, r) end, remove)
        end) }
        if paste then paste.text = T("Receber do celular") .. " ›" end
        buttons[3] = Popup.moreButton(paste and { paste, again, del } or { again, del })
    elseif paste then
        buttons[2], buttons[3] = Popup.moreButton({ again, del }), paste
    else
        buttons[2] = del
        buttons[3] = { text = failed and T("Tentar de novo") or T("Baixar ›"), callback = fetch }
    end
    popup = Popup:new{ title = Text.cut(Text.clean(r.title), 120), colors = c, buttons = buttons,
        content = stack(
            line(w, c, failed and why(r.reason or "sem_receita") or T("Só o link chegou. Falta baixar a receita."), 0.034),
            line(w, c, Text.clean(r.site), 0.028, c.secondary)) }
    local gone = popup.onCloseWidget
    popup.onCloseWidget = function(p) p.gone = true; return gone(p) end
    UIManager:show(popup)
    return popup
end

-- saves where it stopped, in memory; goes to the card on closing and before sleeping
local function keep(plugin, r)
    return function(scr)
        local step, how, p = scr.cooking and scr.step or nil, scr.how, nil
        if how ~= "done" and (step or next(scr.checks)) then p = { step = step, checks = scr.checks } end
        if p or scr.had then
            ask("setProgress", r.id, p)
            scr.had = p ~= nil
        end
        -- among recipe, text and steps, not yet
        local inside = how == "cook" or how == "back" and scr.name == "repouso_recipe_cook"
        if not inside and plugin.flushSoft then plugin.flushSoft(true) end
    end
end

--- Opens the recipe (or the notice, if it is only a link). opts.cook: straight to the step where it stopped.
function UI.recipe(plugin, id, opts)
    opts = opts or {}
    local r = ask("get", id)
    if type(r) ~= "table" then
        home(plugin)
        return Popup.brief(T("Não deu para abrir esta receita."))
    end
    if (r.state or "ok") ~= "ok" then return UI.waiting(plugin, r) end
    local p = ask("progress", id)
    p = type(p) == "table" and p or {}
    local step, checks = tonumber(p.step), type(p.checks) == "table" and p.checks or {}
    local save, had = keep(plugin, r), next(p) ~= nil -- had: there is something saved
    local page, cook, timer
    local function show(class, more)
        more.plugin, more.recipe, more.checks, more.save, more.had = plugin, r, checks, save, had
        more.timer = timer
        local scr = class:new(more)
        local store = scr.save
        scr.save = function(x) store(x); had = x.had end
        UIManager:show(scr)
        return scr
    end
    -- to the list; a time still counting ends, and it can be undone
    local function leave(again)
        home(plugin)
        local t = timer
        if not t then return end
        require("repouso_undo").show(plugin, string.format(T("Tempo encerrado: faltavam %s"), Count.left(t)), function()
            close(UI.open_list)
            timer = t
            again()
        end)
    end
    function page()
        return show(Recipe.Sheet, { step = step, cooking = step ~= nil, on_exit = function(how, scr)
            timer = scr.timer
            if how == "cook" then return cook() end
            if how ~= "delete" then leave(page) end
        end, on_text = function(scr)
            return UI.text(plugin, Text.clean(r.title), Text.about(r), Text.markdown(r), nil, function()
                scr.save = nil -- what is saved comes back with Undo
                scr:exit("delete")
                UI.delete(plugin, r)
            end)
        end })
    end
    function cook()
        return show(Recipe.Cook, { step = step or 1, cooking = true, on_exit = function(how, scr)
            step, timer = scr.step, scr.timer
            if how == "done" or how == "error" then return leave(cook) end
            page()
        end })
    end
    if opts.cook and Text.flat(r.steps)[1] then return cook() end
    return page()
end

--- 7.34: a tap on the Recipes tab (see repouso_tabs.lua): closing goes back to the tab.
function UI.fromTab(plugin, action)
    UI.in_tab = true
    if action.recipe then return UI.recipe(plugin, action.recipe, { cook = action.cook }) end
    if action.recipes_sync then return UI.sync(plugin) end
    return (UI.receiver() and UI.receive or UI.list)(plugin) -- (nothing to receive with: the list says so)
end

--- More › Recipes ›
function UI.open(plugin) return UI.list(plugin) end

return UI
