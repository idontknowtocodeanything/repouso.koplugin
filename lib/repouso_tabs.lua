--[[--
7.34: the optional tabs of the panel (Recipes, Games): their data and their taps.
The list is read when the page is first shown, kept while the panel is open and
read again when a window that was over it closes. Never with the Kindle locked.
The drawing is in repouso_view_tabs.lua.
]]
local UIManager = require("ui/uimanager")
local logger = require("logger")
local T = require("repouso_i18n").T

local Tabs = {}

-- what a tap on these pages may ask for
local ACTIONS = { "recipe", "recipes_sort", "recipes_sync", "recipes_receive", "game", "games_choose", "games_store",
    "tab_page" }

function Tabs.handles(action)
    for _, k in ipairs(ACTIONS) do if action[k] then return true end end
    return false
end

local READ = {}

--- { rows = { { id, title, note, cook } }, started, sort, cloud, receive }: the first `started` rows are
--- the recipes begun a short while ago; `cook`: opens on the step where it stopped.
function READ.recipes(plugin)
    local UI, Text = require("repouso_recipe_ui"), require("repouso_recipe_text")
    local list, started = UI.entries(plugin)
    if not list then error("repouso_recipes", 0) end
    local rows = {}
    for i, e in ipairs(list) do
        rows[i] = { id = e[1].id, title = Text.cut(Text.clean(e[1].title), 120), note = Text.side(e[1], e[2]),
            cook = e[2] ~= nil }
    end
    return { rows = rows, started = started, sort = UI.sortOf(plugin),
        cloud = UI.hasCloud(plugin) and true or false, receive = UI.receiver() ~= nil }
end

--- { rows = { { key, title, note, icon } }, store }: `icon` is the file in icons/, without ".svg".
function READ.games(plugin)
    local Games = require("repouso_games")
    local ok, list, _, last, store = pcall(Games.model, plugin, nil, true)
    if not ok then -- a plugin spoiled the list: Repouso's two are always there
        logger.warn("Repouso: jogos:", list)
        list, _, last = Games.model(plugin, {}, true)
        store = nil
    end
    local rows = {}
    for i, g in ipairs(list) do
        rows[i] = { key = g.key, title = g.text or "", icon = "jogo_" .. g.draw,
            note = i == 1 and last and T("último") or nil }
    end
    return { rows = rows, store = store and true or false }
end

local function locked(plugin)
    return plugin._suspended or require("repouso_safe").locking
end

--- The data of `page`. `state`: { data, page } of the open panel (repouso_screen.lua).
function Tabs.data(plugin, page, state)
    if not READ[page] then return nil end
    local data = state and state.data
    if data and data[page] then return data[page] end
    if locked(plugin) then return nil end
    local new = READ[page](plugin)
    if data then data[page] = new end
    return new
end

-- everything the page shows, to tell whether anything changed
local function signature(d)
    local out = { tostring(d.store), tostring(d.started), tostring(d.sort), tostring(d.cloud), tostring(d.receive) }
    for _, r in ipairs(d.rows) do
        out[#out + 1] = table.concat({ r.id or r.key or "", r.title, r.note or "" }, "\1")
    end
    return table.concat(out, "\2")
end

--- Reads the page on screen again; true if it changed (whoever calls redraws).
function Tabs.reread(scr)
    local state, page = scr.tabs, scr.page
    if not (state and READ[page]) or locked(scr.plugin) then return false end
    local old = state.data[page]
    local ok, new = pcall(READ[page], scr.plugin)
    state.data = {} -- (the other tab reads its own when shown)
    if not ok then logger.warn("Repouso: aba:", new); state.data[page] = old; return false end
    state.data[page] = new
    return not old or signature(old) ~= signature(new)
end

--- Is the open panel on this tab?
function Tabs.on(plugin, page)
    local scr = plugin.standby_screen
    return scr ~= nil and scr.page == page and scr.tabs ~= nil
end

--- Something changed what `page` shows: redraws it, if it is the one on screen.
function Tabs.update(plugin, page)
    if Tabs.on(plugin, page) and Tabs.reread(plugin.standby_screen) then plugin:refreshPanel() end
end

function Tabs.run(plugin, action)
    if action.recipe or action.recipes_receive or action.recipes_sync then
        return require("repouso_recipe_ui").fromTab(plugin, action)
    elseif action.recipes_sort then
        plugin:setSetting("recipes_sort", plugin:getSetting("recipes_sort") ~= "name" and "name" or nil)
        if Tabs.on(plugin, "recipes") then plugin.standby_screen.tabs.page = 1 end
        return Tabs.update(plugin, "recipes")
    elseif action.game then
        return require("repouso_games").play(plugin, action.game)
    elseif action.games_choose then
        return require("repouso_games").show(plugin, nil, true)
    elseif action.games_store then
        local open = require("repouso_games").store(plugin)
        return open and open()
    end
    local scr = plugin.standby_screen
    if not (scr and scr.tabs) then return end
    scr.tabs.page = math.max(1, scr.tabs.page + (tonumber(action.tab_page) or 0))
    scr:render()
    UIManager:setDirty(scr, "partial")
end

return Tabs
