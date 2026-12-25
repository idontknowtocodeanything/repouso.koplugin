--[[--
Integration with SimpleUI's Quick actions.

SimpleUI has a public API for external plugins
(`features/sui_quickactions`: QA.register{ id, label, icon, kind, execute }).
Registered actions appear in SimpleUI's quick actions list and can
be placed on the home, the bottom bar or the shortcuts.

The registration lives only in SimpleUI's memory, so it is redone at each start.
Repouso loads before SimpleUI (alphabetical order); so the registration
happens after all plugins have loaded.
]]

local SimpleUI = {}

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."

--- Actions offered. `run(plugin)` receives Repouso's live instance.
--- 6.5: `glyph` is the symbol of KOReader's icon font (nerdfonts/symbols.ttf)
--- that SimpleUI 3.x uses in its own shortcuts: same stroke and size as its
--- icons (tablet, calendar, cloud, RSS, list, +, bars, glasses). The SVG is
--- for SimpleUI versions that do not yet accept "nerd:XXXX".
SimpleUI.ACTIONS = {
    { id = "repouso_standby", label = "Repouso", icon = "repouso", glyph = "F10A",
      run = function(p) p:showStandby("ação rápida") end },
    { id = "repouso_agenda", label = "Agenda", icon = "qa_agenda", glyph = "E7ED",
      run = function(p) p:showAgendaPopup() end },
    { id = "repouso_weather", label = "Clima", icon = "qa_clima", glyph = "EC94",
      run = function(p) p:showWeatherPopup() end },
    { id = "repouso_news", label = "Notícias", icon = "qa_noticias", glyph = "F428",
      run = function(p) require("repouso_panels").showNews(p) end },
    { id = "repouso_tasks", label = "Tarefas", icon = "qa_tarefas", glyph = "EE54",
      run = function(p) p:openTasks() end },
    -- 6.0.2: one tap and the keyboard already opens (goes to the Inbox)
    { id = "repouso_new_task", label = "Nova tarefa", icon = "qa_nova_tarefa", glyph = "EE02",
      run = function(p) p:newTask() end },
    -- 6.1: the week's reading and the book being read (details, characters, summary)
    { id = "repouso_reading", label = "Leitura", icon = "qa_leitura", glyph = "F080",
      run = function(p) require("repouso_panels").showReadingWeek(p) end },
    { id = "repouso_book", label = "Livro atual", icon = "qa_livro", glyph = "E9A9",
      run = function(p) p:showCurrentBook() end },
    -- 7.28: the same as the gestures'
    { id = "repouso_notes", label = "Notas", icon = "nav_notas", glyph = "EA9A",
      run = function(p) p:openPage("notes") end },
    { id = "repouso_handnote", label = "Nota à mão", icon = "hn_caneta", glyph = "F040",
      run = function(p) p:openHandnote() end },
    { id = "repouso_stand", label = "Relógio de mesa", icon = "qa_relogio", glyph = "F017",
      run = function(p) p:openStand() end },
}

--- SimpleUI's quick actions module, if it is loaded.
function SimpleUI.module()
    local QA = package.loaded["features/sui_quickactions"]
    if type(QA) == "table" and type(QA.register) == "function" then return QA end
    return nil
end

--- An action's icon: SimpleUI's symbol when it accepts it, otherwise the SVG.
function SimpleUI.iconFor(a)
    local Config = package.loaded["infra/sui_config"]
    if a.glyph and type(Config) == "table" and type(Config.isNerdIcon) == "function" then
        local ref = "nerd:" .. a.glyph
        local ok, yes = pcall(Config.isNerdIcon, ref)
        if ok and yes then return ref end
    end
    return PLUGIN_DIR .. "/icons/" .. a.icon .. ".svg"
end

--- Registers the actions. `getPlugin()` returns Repouso's current instance.
--- Returns the number of registered actions (0 if SimpleUI is not present).
function SimpleUI.register(getPlugin)
    local QA = SimpleUI.module()
    if not QA then return 0 end
    local n = 0
    for _, a in ipairs(SimpleUI.ACTIONS) do
        local ok = pcall(QA.register, {
            id = a.id,
            label = require("repouso_i18n").T(a.label), -- 7.29: all in Repouso's language
            icon = SimpleUI.iconFor(a),
            kind = "dialog", -- opens a screen/window on top and leaves it open
            execute = function()
                -- runs after SimpleUI's tap has been fully handled,
                -- with memory already collected (its home screen is still open)
                local UIManager = require("ui/uimanager")
                UIManager:nextTick(function()
                    local plugin = getPlugin()
                    if not plugin then return end
                    collectgarbage("collect")
                    require("repouso_safe").call("ação rápida " .. a.id, a.run, plugin)
                end)
            end,
        })
        if ok then n = n + 1 end
    end
    -- SimpleUI's bottom bar caches the list of valid tabs;
    -- invalidates it so a saved "Repouso" tab is not discarded
    local Config = package.loaded["infra/sui_config"]
    if n > 0 and type(Config) == "table" and type(Config.invalidateTabsCache) == "function" then
        pcall(Config.invalidateTabsCache)
    end
    SimpleUI.registered = n
    return n
end

return SimpleUI
