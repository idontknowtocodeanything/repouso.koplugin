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
        help_text = "A hora na tela toda, com a data e o clima. O Kindle não bloqueia enquanto ele está "
            .. "aberto. Toque na tela para mudar o estilo ou sair.",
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

--- 7.6.9: Handwritten notes. 7.16: a single option for Ink Away. On (by default):
--- the notebook is Repouso's inside it, the notes are the same in both and an
--- image exported there counts on the sleep screen. Whoever had turned off one
--- of these parts stays without it until tapping here.
Dashboard.INK_KEYS = { "handnote_inkaway_notebook", "handnote_lock_inkaway", "handnote_to_inkaway" }
function Dashboard:setInkAway(on)
    self:setSetting("handnote_app", (not on) and "repouso" or nil)
    local v -- (nil = the default)
    if not on then v = false end
    for _, k in ipairs(Dashboard.INK_KEYS) do self:setSetting(k, v) end
    pcall(self.prepareLockHandnote, self, true)
end

--- 7.24: "Na tela de descanso" left here: the handwritten note is turned on in the sections of the
--- Day layout, like the others (they were two switches for the same thing). Without Ink
--- Away, one tap already opens the notebook.
function Dashboard:_menuHandnote()
    local function on() return self:getSetting("handnote_app") ~= "repouso" end
    local help = "Para escrever e desenhar com o dedo ou a caneta. Cada página fica no Kindle (pasta "
        .. "repouso/maos), com uma imagem PNG ao lado."
    local okl, lib = pcall(function() return Dashboard.HandnoteLock.inkAwayLibrary() end)
    if not (self:inkAway() or okl and lib) then
        return { text = "Notas à mão", help_text = help, callback = function(tm)
            if tm then tm:closeMenu() end
            self:openHandnote()
        end }
    end
    return {
        text = "Notas à mão",
        help_text = help,
        sub_item_table = {
            {
                text = "Abrir a nota à mão",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:openHandnote()
                end,
            },
            { text = "Usar o Ink Away, se instalado",
              help_text = "As notas à mão abrem no Ink Away, no caderno \"Notas do Repouso\", e são as mesmas nos "
                  .. "dois; apagar num lado não apaga no outro. Desligado, abrem no Repouso e nada é copiado.",
              checked_func = on,
              callback = function() self:setInkAway(not on()) end },
            { text = "Sincronizar com o Ink Away agora", -- 7.11.1
              help_text = "Leva para o Ink Away as notas que faltam lá e traz o que mudou no caderno \"Notas do "
                  .. "Repouso\".",
              enabled_func = on,
              callback = function() self:sendHandnotes() end },
        },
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

--- 7.6.9: Ink Away (ink-away.koplugin), if installed and enabled: its
--- module on this KOReader screen. The folder may have another name and KOReader
--- changes the `name` ("filemanagerinkaway"): found by the public actions (7.24).
function Dashboard:inkAway()
    local ui = self.ui
    if type(ui) ~= "table" then return nil end
    for _, v in pairs(ui) do
        if type(v) == "table" and v ~= self then
            local ok, hit = pcall(
                function()
                    local callable = Safe.callable
                    return callable(v.onInkAwayOpen) and callable(v.onInkAwayLibrary)
                end
            )
            if ok and hit then return v end
        end
    end
    return nil
end

--- 7.7: the Repouso notebook inside Ink Away, with its whole toolbar
--- (pen, eraser, shapes, text, lasso...). It goes in the "Repouso" folder of the
--- Ink Away library: created the first time, reopened the other times.
--- Uses Ink Away functions that are not a documented API (openCanvas,
--- newNotebook, doc_path, libraryDir): if they change, returns false and Ink Away
--- opens the ordinary way.
--- The Repouso folder of the Ink Away library, if it exists.
function Dashboard:inkAwayRepousoDir()
    local dir = self._inkaway_repouso_dir
    if not dir then
        local root = Dashboard.HandnoteLock.inkAwayLibrary() -- 7.11.1: also the folder chosen in Ink Away
        dir = root and root .. "/Repouso"
    end
    local lfs = require("libs/libkoreader-lfs")
    return dir and lfs.attributes(dir, "mode") == "directory" and dir or nil
end

--- 7.9: when Ink Away closes and the panel comes back to the front, the Notes
--- page is rebuilt (with the new page). Looks every 10 s, only while
--- Ink Away is open (even with one of its windows on top), and gives up
--- after an hour. With the Kindle locked, it just waits.
function Dashboard:watchInkAwayClose()
    if self._ia_watch then UIManager:unschedule(self._ia_watch) end
    local tries = 0
    local function check()
        tries = tries + 1
        if self._closed or tries > 360 then self._ia_watch = nil; return end
        local open = Dashboard._suspended or Safe.locking
        for _, w in ipairs(UIManager._window_stack or {}) do
            local name = type(w) == "table" and type(w.widget) == "table" and w.widget.name
            if type(name) == "string" and name:lower():find("^ink[_ -]?away") then open = true end
        end
        if open then UIManager:scheduleIn(10, self._ia_watch); return end
        self._ia_watch = nil
        -- 7.13: what you wrote there comes back to Repouso's notes
        pcall(Dashboard.HandnoteLock.pullInk, self)
        if self.refreshPanel then pcall(self.refreshPanel, self) end
    end
    self._ia_watch = check
    UIManager:scheduleIn(5, check)
end

function Dashboard:openInkAwayNotebook(ia)
    if self:getSetting("handnote_inkaway_notebook") == false then return false end
    if type(ia) ~= "table" or type(ia.openCanvas) ~= "function" then return false end
    -- 7.13: the same notebook as Repouso's notes, adjusted before opening
    local okb, book = pcall(Dashboard.HandnoteLock.inkBook, self)
    if okb and book then return (pcall(ia.openCanvas, ia, false, book)) end
    local lfs = require("libs/libkoreader-lfs")
    local path = self:getSetting("handnote_inkaway_path")
    if type(path) == "string" and lfs.attributes(path, "mode") == "file" then
        -- 7.7.1: it opened (even without returning the screen): does not open Ink Away again
        return (pcall(ia.openCanvas, ia, false, path))
    end
    -- 7.7.1: the notebook already exists in the Repouso folder, but the path was lost
    local okd, view0 = pcall(function()
        local dir = self:inkAwayRepousoDir()
        if not dir then return nil end
        for f in lfs.dir(dir) do
            -- 7.12: the notebook of sent notes is not the writing one
            if f:match("%.inkaway$") and f ~= require("repouso_handnote_ink").BOOK then return dir .. "/" .. f end
        end
    end)
    if okd and view0 then
        self:setSetting("handnote_inkaway_path", view0)
        return (pcall(ia.openCanvas, ia, false, view0))
    end
    local ok, view = pcall(ia.openCanvas, ia)
    if not ok or type(view) ~= "table" then return false end
    if type(view.newNotebook) ~= "function" then return true end -- opened Ink Away, only could not create the notebook
    pcall(function()
        local root = view.libraryDir and view:libraryDir()
        if type(root) ~= "string" then return end
        local dir = root .. "/Repouso"
        if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
        view:newNotebook(view.nb_style or "lines", dir)
        if type(view.doc_path) == "string" then self:setSetting("handnote_inkaway_path", view.doc_path) end
        self._inkaway_repouso_dir = dir
    end)
    return true
end

--- 7.12: matches the notes with the Repouso notebook in Ink Away (7.13: both
--- ways) and says what happened. With Ink Away off, they go as an image.
function Dashboard:sendHandnotes()
    local T = require("repouso_i18n").T
    local HL = Dashboard.HandnoteLock
    local dir = self:icsDir() .. "/maos"
    local r = Safe.call("nota à mão", function()
        local res, reason = HL.syncInk(self, nil, false)
        if not res and reason == "off" then res = HL.sendAll(dir, require("repouso_handnote_ui").exportPNG) end
        return res or { why = reason or "none" }
    end)
    if type(r) ~= "table" then return end -- it failed (the notice already showed)
    local WHY = {
        none = "A pasta do Ink Away não foi encontrada. Abra o Ink Away uma vez e tente de novo.",
        open = "O caderno \"Notas do Repouso\" está aberto no Ink Away. Feche-o e tente de novo.",
        big = "O caderno \"Notas do Repouso\" ficou grande demais para o Kindle. No Ink Away, mude o nome dele: a "
            .. "próxima sincronização começa outro.",
        damaged = "Não deu para ler o caderno \"Notas do Repouso\". Nada foi mudado nele. No Ink Away, mude o nome "
            .. "dele: a próxima sincronização começa outro.",
        write = "Não deu para gravar o caderno (disco cheio?). O que já estava lá continua como estava.",
    }
    local text
    if r.why then
        text = T(WHY[r.why] or WHY.write)
    elseif r.sent + (r.updated or 0) + (r.pulled or 0) + (r.came or 0) + r.same + r.failed == 0 then
        text = T("Não há notas à mão escritas no Repouso. O que você escreve no Ink Away já fica nele.")
    elseif r.dir then
        text = string.format(T("Enviadas como imagem: %d. Já estavam lá: %d. Com erro: %d."), r.sent, r.same, r.failed)
            .. "\n\n" .. T("Para enviar traços que dá para editar, ligue o Ink Away nos plugins do KOReader.")
    else
        text = string.format(T("Para o Ink Away: %d novas, %d atualizadas."), r.sent, r.updated)
            .. "\n"
            .. string.format(T("Do Ink Away: %d novas, %d atualizadas."), r.came, r.pulled)
        if (r.copied or 0) > 0 then
            text = text
                .. "\n"
                .. string.format(T("Páginas copiadas do caderno antigo: %d. O original continua lá."), r.copied)
        end
        if r.old_big then
            text = text
                .. "\n"
                .. T("O caderno antigo do Ink Away é grande demais para copiar. Ele continua como estava.")
        end
        if r.partial > 0 then
            text = text .. "\n" .. T("Textos, imagens e preenchimentos ficam só no Ink Away.")
        end
        if r.failed > 0 then text = text .. " " .. string.format(T("Com erro: %d."), r.failed) end
        if r.left > 0 then text = text .. "\n" .. string.format(T("Faltam %d: toque de novo."), r.left) end
        text = text .. "\n\n" .. T("No Ink Away: pasta Repouso, caderno \"Notas do Repouso\".")
    end
    -- the earlier images stay in the folder; deleting is your choice
    local old = r.path and HL.oldCopies(dir) or {}
    if #old > 0 then
        require("repouso_popup").confirm({
            text = text
                .. "\n\n"
                .. string.format(
                    T(
                        "As imagens enviadas antes (%d) continuam na mesma pasta. Apagar essas cópias? As páginas do "
                            .. "Repouso não são tocadas."
                    ),
                    #old
                ),
            ok_text = T("Apagar"),
            cancel_text = T("Deixar"),
            ok_callback = function()
                for _, p in ipairs(old) do
                    os.remove(p)
                end
            end,
        })
    else
        UIManager:show(require("ui/widget/infomessage"):new{ text = text })
    end
    return r
end

--- 7.6.9: opens the notebook: that of Ink Away, when installed (and you
--- did not choose Repouso's), or Repouso's light notebook.
--- `library`: in Ink Away, opens the library (the notebooks) instead of the sheet.
function Dashboard:openHandnote(library)
    local ia = self:getSetting("handnote_app") ~= "repouso" and self:inkAway() or nil
    if ia then
        -- if Ink Away fails, it is recorded and Repouso's notebook opens
        -- 7.24: through the function of its screen: in actions (on…) KOReader hides the
        -- error, and nothing opened
        local direct = type(ia.openCanvas) == "function"
        local ok, err = pcall(function()
            if library then
                if direct then ia:openCanvas(true) else ia:onInkAwayLibrary() end
            elseif not self:openInkAwayNotebook(ia) then
                if direct then ia:openCanvas() else ia:onInkAwayOpen() end
            end
        end)
        if ok then
            -- 7.9: back on the panel, the Notes page shows this notebook
            pcall(function()
                local p = self:getSetting("handnote_inkaway_path")
                -- the one you wrote in is the newest
                if self:getSetting("handnote_to_inkaway") ~= false then require("repouso_vaultnotes").setView(nil)
                elseif type(p) == "string" then require("repouso_vaultnotes").setView("ink:" .. p) end
                self:watchInkAwayClose()
            end)
            return true
        end
        require("logger").warn("Repouso: Ink Away:", err)
    end
    return Safe.call("nota à mão", function() return require("repouso_handnote_ui").open(self) end)
end

--- 7.28: "Modelo: Dia · Com capas ›"; where it does not fit half a window, "Modelo: Com capas ›".
function Dashboard.moreModelText(mode, T)
    if not mode then return T("Modelo") .. " ›" end
    local full = T("Modelo") .. ": " .. Dashboard.modeFullName(mode, T) .. " ›"
    local ok, fits = pcall(function()
        local Screen = require("device").screen
        local tw = require("ui/widget/textwidget"):new{ text = full, bold = true,
            face = require("ui/font"):getFace((require("repouso_view").resolveFonts()), 20) }
        local w = tw:getSize().w
        tw:free()
        return w <= math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.45) - Screen:scaleBySize(20)
    end)
    return ok and fits and full or T("Modelo") .. ": " .. T(mode.name) .. " ›"
end

--[[ 7.6.4: the "More" tab of the panel's bottom bar: the layout of the
Today page and the settings. The bar keeps the
same 7 slots; what is new goes in here, without squeezing the tabs. ]]
function Dashboard:showPanelMore(screen)
    local ButtonDialog = require("ui/widget/buttondialog")
    local T = require("repouso_i18n").T
    local dlg
    local function run(f) return function() UIManager:close(dlg); f() end end
    -- 7.17: few buttons; the layout is chosen in the list and the panel clock
    -- is in the Today settings
    local mode = Dashboard.MODE_BY_KEY[self:currentMode("panel") or ""]
    -- 7.26.1: in pairs; without "Nota à mão": it is the Handwrite button of the Notes tab
    local buttons = {
        {
            -- 7.24: nothing to download yet: the same place opens the guided setup
            self:hasSources()
                and { text = T("Atualizar agora"), callback = run(function() self:runAction({ refresh = true }) end) }
                or { text = T("Configuração guiada…"), callback = run(function() self:startWizard() end) },
            { text = T("Relógio de mesa"), callback = run(function() self:openStand() end) },
        },
        {
            { text = T("Receitas") .. " ›", callback = run(function() self:openRecipes() end) },
            { text = T("Jogos") .. " ›", callback = run(function() self:openGames() end) },
        },
        -- 7.26: without "Fechar" (the tabs one closes the panel): tap outside or Back
        {
            {
                text = Dashboard.moreModelText(mode, T),
                callback = run(
                    function() require("repouso_panels").showModePicker(self, screen, "panel", nil, true) end
                ),
            },
            { text = T("Ajustes do painel"), callback = run(function() self:showPanelSettings(screen) end) },
        },
    }
    -- 7.24: the last game opened, one tap away
    local ok, last, play = pcall(function() return require("repouso_games").last(self) end)
    if ok and last and play then
        table.insert(buttons, 3, { { text = last, callback = run(function() Safe.call("jogo", play) end) } })
    end
    dlg = ButtonDialog:new{
        -- 7.26: the repeated tap of whoever closed by tapping outside does not trigger what is below
        tap_close_callback = function() require("repouso_popup").markClosed("Mais") end,
        title = T("Mais"),
        title_align = "center", info_face = require("repouso_popup").titleFace(),
        buttons = require("repouso_popup").tall(buttons),
    }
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

--[[ 7.10: Today settings › Panel clock: style, size and bold (those of the
desk clock are in it, in repouso_stand.lua). Each tap applies at once, and the
clock changes behind the window. ]]
function Dashboard:showClockPicker(screen)
    local ButtonDialog = require("ui/widget/buttondialog")
    local T = require("repouso_i18n").T
    local dlg
    local function apply(fn)
        return function()
            UIManager:close(dlg)
            fn()
            if screen and self.standby_screen == screen and screen.render then
                pcall(screen.render, screen)
                UIManager:setDirty(screen, "ui")
            end
            self:showClockPicker(screen)
        end
    end
    local function choice(key, def, list)
        local cur = self:getSetting(key) or def
        local row = {}
        for _, o in ipairs(list) do
            row[#row + 1] = { text = (o[1] == cur and "● " or "") .. T(o[2]),
                callback = apply(function() self:setSetting(key, o[1]) end) }
        end
        return row
    end
    local bold = self:getSetting("clock_bold") ~= false
    dlg = ButtonDialog:new{
        title = T("Relógio do painel"),
        title_align = "center", info_face = require("repouso_popup").titleFace(),
        buttons = require("repouso_popup").tall({
            choice(
                "clock_style",
                "classic",
                { { "classic", "Clássico" }, { "flip", "Placas" }, { "module", "Módulos" } }
            ),
            choice(
                "clock_size",
                "medium",
                { { "small", "Pequeno" }, { "medium", "Médio" }, { "large", "Grande" } }
            ),
            -- 7.26: without the theme: a long press on the clock already switches it, and says how to go back
            {
                {
                    text = (bold and "☑  " or "☐  ") .. T("Negrito"),
                    callback = apply(function() self:setSetting("clock_bold", not bold) end),
                },
            },
        { { text = T("Fechar"), callback = function() UIManager:close(dlg) end } },
    }) }
    UIManager:show(dlg)
    return dlg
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
