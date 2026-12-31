--[[--
Repouso menu (Tools › Repouso). Kept out of main.lua so that
menu changes do not touch the rest of the plugin. Uses only plugin methods.
]]
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local BookAdvisor = require("repouso_bookadvisor")
local TbrList = require("repouso_tbr")
local Weather = require("repouso_weather")
local Safe = require("repouso_safe")
local Log = require("repouso_log")

local function withText(item, text, extra)
    item.text = text
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

return function(Dashboard)

--[==[ 7.3: path table. Every hint that cites a setting builds the path
     from here (Dashboard.menuPath), and a test checks that each path exists
     in the built menu. Each part is the item label (without the ": value"). ]==]
Dashboard.MENU_PATH = {
    mindwtr = { "Avançado", "Tarefas (Mindwtr)" },
    calendar = { "Avançado", "Calendário" },
    city = { "Avançado", "Clima", "Cidade" },
    vault = { "Avançado", "Cofre do Obsidian" },
    theme = { "Avançado", "Tela e letra", "Tema" },
    battery = { "Economia de bateria" },
    log = { "Atualização e ajuda", "Testes e diagnóstico", "Ver diagnóstico" },
}

--- 7.3: "Repouso › Avançado › Clima › Cidade", in the chosen language.
--- `plain`: without translating (sentences that stay in Portuguese).
function Dashboard.menuPath(key, plain)
    local parts = Dashboard.MENU_PATH[key]
    if not parts then return "Repouso" end
    local ok, I18n = pcall(require, "repouso_i18n")
    local T = (not plain) and ok and type(I18n) == "table" and I18n.T or function(s) return s end
    local out = { "Repouso" }
    for _, p in ipairs(parts) do out[#out + 1] = T(p) end
    return table.concat(out, " › ")
end

--- 7.24: the whole menu, on a single screen (10 rows): open, the layouts, write
--- and view, update, the battery and, under Advanced, the settings of each subject.
--- Each setting has a single place: what changes a panel page is in More ›
--- Panel settings, on the page.
function Dashboard:menuItems()
    local out = {}
    local function add(it) if it then out[#out + 1] = it end end
    add({
        text = "Abrir o painel",
        repouso_open_panel = true,
        callback = function(tm)
            if tm then tm:closeMenu() end
            self:showStandby()
        end,
    })
    -- 7.0.2: a layout for each screen
    for _, scr in ipairs({ "panel", "lock" }) do
        local ok, it = pcall(self.modeMenu, self, scr)
        add(ok and it)
    end
    add({
        text = "Relógio de mesa", -- 7.10
        help_text = "A hora na tela toda, com a data e o clima. Na tomada, o Kindle não bloqueia enquanto "
            .. "ele está aberto; fora dela, com a economia ligada, bloqueia. Toque na tela para mudar o estilo ou sair.",
        callback = function(tm) if tm then tm:closeMenu() end; self:openStand() end,
    })
    add(self:_menuHandnote())
    add(self:_menuSeeNow())
    -- 7.24: while there is nothing to download, the same place opens the guided setup
    add({
        text_func = function() return self:hasSources() and "Atualizar agora" or "Configuração guiada…" end,
        help_text = "Baixa tudo de uma vez, com o Wi-Fi: calendários, tarefas, clima, notícias e cofre do Obsidian. "
            .. "Sem nada configurado ainda, abre a configuração guiada.",
        keep_menu_open = true,
        callback = function(tm)
            if self:hasSources() then self:refreshEverything(); return end
            if tm and tm.closeMenu then tm:closeMenu() end
            self:startWizard()
        end,
    })
    local ok, bat = pcall(self._menuBattery, self)
    add(ok and bat)
    out[#out].separator = true
    -- 7.26: built on opening (Tasks is a row or a submenu, depending on what applies)
    add(self:liveMenu({
        text = "Avançado",
        help_text = "Calendário, tarefas, clima, livros, notícias, cofre do Obsidian, tema, letra e idioma.",
    }, function(live)
        return {
            self:_menuCalendar(),
            self:_menuTasks(live),
            self:_menuWeather(),
            self:_menuBooks(),
            self:_menuNews(),
            self:_menuVault(),
            self:_menuLooks(),
            self:_menuLanguage(),
            -- 7.6.1: only with Bookshelf installed (last in the list: nil opens no hole)
            require("repouso_bookshelf").present() and self:bookshelfCardItem() or nil,
        }
    end))
    add(self:_menuHelp())
    return out
end

--- 7.34.1: one line: the notebook in Ink Away (the notes are matched on opening and closing).
function Dashboard:_menuHandnote()
    return {
        text = "Nota à mão",
        help_text = "Para escrever e desenhar com o dedo ou a caneta, no Ink Away, no caderno \"Notas do Repouso\". As "
            .. "folhas aparecem também na aba Notas, nos cartões e na tela de descanso.",
        callback = function(tm)
            if tm then tm:closeMenu() end
            self:openHandnote()
        end,
    }
end

-- 5.4: the large sections of the menu are in repouso_menu_main (View now,
-- Calendar, Tasks, Weather, News, Vault), repouso_menu_looks (Books,
-- Screen and font, Battery saving) and repouso_menu_help (Update and help). If one is missing, the section
-- becomes a notice and the rest of the menu goes on.
do
    local P = { BookAdvisor = BookAdvisor, InfoMessage = InfoMessage, Log = Log, Safe = Safe, TbrList = TbrList,
        UIManager = UIManager, Weather = Weather, withText = withText }
    for _, part in ipairs({
        {
            "repouso_menu_main",
            { "_menuSeeNow", "_menuCalendar", "_menuTasks", "_menuWeather", "_menuNews", "_menuVault" },
        },
        { "repouso_menu_looks", { "_menuBooks", "_menuLooks", "_menuBattery", "_menuLanguage" } },
        { "repouso_menu_help", { "_menuHelp" } },
    }) do
        local ok, err = pcall(function() require(part[1])(Dashboard, P) end)
        if not ok then
            require("logger").warn("Repouso:", part[1], "não carregou:", err)
            for _, m in ipairs(part[2]) do
                Dashboard[m] = function()
                    return {
                        text = "Parte do menu faltando: reinstale o plugin",
                        keep_menu_open = true,
                        callback = function()
                            UIManager:show(
                                InfoMessage:new{ text = part[1] .. ".lua não carregou.\n\n" .. tostring(err) }
                            )
                        end,
                    }
                end
            end
        end
    end
end

--[[ 6.6.7: the Settings tab opens a floating window (repouso_panels_settings)
with what shows on the panel; "Mais ajustes…" opens the full menu. ]]
function Dashboard:showPanelSettings(screen)
    local ok, r = pcall(function() return require("repouso_panels").showPanelSettings(self, screen) end)
    if ok and r then return r end
    return self:showFullSettings(screen)
end

--[[ 7.6.4: the "More" tab of the panel's bottom bar: the layouts
and the settings. The bar keeps the
same 7 slots; what is new goes in here, without squeezing the tabs. ]]
function Dashboard:showPanelMore(screen)
    local T = require("repouso_i18n").T
    local dlg
    local function run(f) return function() UIManager:close(dlg); f() end end
    -- 7.34: what is a tab of the panel does not repeat here
    local extra = self:getSetting("page_extra") or {}
    local function unless(page, text, f)
        if extra[page] ~= true then return { text = text, callback = run(f) } end
    end
    -- 7.26.1: in pairs; without "Nota à mão": it is the Handwrite button of the Notes tab
    local buttons = {
        {
            -- 7.24: nothing to download yet: the same place opens the guided setup
            self:hasSources()
                and { text = T("Atualizar agora"), callback = run(function() self:runAction({ refresh = true }) end) }
                or { text = T("Configuração guiada…"), callback = run(function() self:startWizard() end) },
            unless("stand", T("Relógio de mesa"), function() self:openStand() end),
        },
        -- 7.26: without "Fechar" (the tabs one closes the panel): tap outside or Back
        {
            -- 7.32: both layouts in one place, the panel's and the sleep screen's
            { text = T("Modelos") .. " ›", callback = run(function() require("repouso_panels").showModels(self, screen) end) },
            { text = T("Ajustes do painel"), callback = run(function() self:showPanelSettings(screen) end) },
        },
    }
    local lists = {}
    lists[1] = unless("recipes", T("Receitas") .. " ›", function() self:openRecipes() end)
    lists[#lists + 1] = unless("games", T("Jogos") .. " ›", function() self:openGames() end)
    if lists[1] then table.insert(buttons, 2, lists) end
    dlg = require("repouso_popup").dialog(self, {
        -- 7.26: the repeated tap of whoever closed by tapping outside does not trigger what is below
        tap_close_callback = function() require("repouso_popup").markClosed("Mais") end,
        title = T("Mais"),
        title_align = "center",
        buttons = buttons,
    })
    UIManager:show(dlg)
    return dlg
end

--- 7.22.1: the games installed as KOReader plugins (repouso_games.lua).
function Dashboard:openGames()
    return Safe.call("jogos", function() return require("repouso_games").show(self) end)
end

--- 7.26: the recipes sent from the phone (repouso_recipe_ui.lua).
function Dashboard:openRecipes()
    return Safe.call("receitas", function() return require("repouso_recipe_ui").open(self) end)
end

--- 7.10: the desk clock (repouso_stand.lua), with protection.
function Dashboard:openStand()
    return Safe.call("relógio de mesa", function() return require("repouso_stand").open(self) end)
end

--[[ 6.6.6: the Tools › Repouso menu on top of the panel, without closing it.
On closing, the panel is redrawn with what changed. ]]
function Dashboard:showFullSettings(screen)
    local t = {}
    self:addToMainMenu(t)
    local items = { icon = "appbar.settings" }
    for _, it in ipairs(t.repouso and t.repouso.sub_item_table or {}) do
        if not it.repouso_open_panel then items[#items + 1] = it end
    end
    return self:menuOverPanel(items, "ajustes do painel", function()
        -- the panel returns with the changes (if still open)
        if screen and self.standby_screen == screen and screen.render then
            pcall(screen.render, screen)
            UIManager:setDirty(screen, "ui")
        end
    end)
end

--- A KOReader menu with `items` on top of the panel. `after`: on closing.
--- `items.row_h`: the minimum height of each row (without it, KOReader's).
function Dashboard:menuOverPanel(items, name, after)
    local Screen = require("device").screen
    local CenterContainer = require("ui/widget/container/centercontainer")
    local TouchMenu = require("ui/widget/touchmenu")
    local Geom = require("ui/geometry")
    local container = CenterContainer:new{ ignore = "height",
        dimen = Geom:new{ w = Screen:getWidth(), h = Screen:getHeight() } }
    local menu
    menu = TouchMenu:new{
        width = Screen:getWidth(),
        tab_item_table = { items },
        show_parent = container,
        item_height = math.max(items.row_h or 0, TouchMenu.item_height or 0),
        close_callback = function()
            UIManager:close(container)
            pcall(function() require("repouso_popup").markClosed(name) end)
            if after then after() end
        end,
    }
    container[1] = menu
    UIManager:show(container)
    return container
end

--- 7.27: a menu list ready for the screen: translated (what is not in the dictionary
--- stays in Portuguese) and with protected taps. Also applies to the list swapped on the fly.
function Dashboard.dressMenu(list)
    pcall(function()
        local I18n = require("repouso_i18n")
        if I18n.lang == "pt" then return end
        local function tr(items, depth)
            for _, item in ipairs(items or {}) do
                if type(item) == "table" and depth < 8 then
                    if type(item.text) == "string" then item.text = I18n.dynamic(item.text) end
                    if type(item.text_func) == "function" then
                        local f = item.text_func
                        item.text_func = function(...) return I18n.dynamic(f(...)) end
                    end
                    if type(item.help_text) == "string" then item.help_text = I18n.T(item.help_text) end -- 7.31
                    if type(item.sub_item_table) == "table" then tr(item.sub_item_table, depth + 1) end
                    if type(item.sub_item_table_func) == "function" then
                        local g = item.sub_item_table_func
                        item.sub_item_table_func = function(...)
                            local t = g(...)
                            if type(t) == "table" then pcall(tr, t, depth + 1) end
                            return t
                        end
                    end
                end
            end
        end
        tr(list, 0)
    end)
    return Safe.menu(list, "Menu Repouso")
end

function Dashboard:addToMainMenu(menu_items)
    menu_items.repouso = {
        text = "Repouso (dashboard)",
        sorting_hint = "tools",
        sub_item_table = Dashboard.dressMenu(self:menuItems()),
    }
end

end
