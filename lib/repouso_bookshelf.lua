--[[--
7.6.1: coexistence with Bookshelf (github.com/AndyHazz/bookshelf.koplugin).

Bookshelf looks for the `bookshelf_modules/` folder in every installed plugin and
shows each file in it as a card (micro-module) on the home screen, in the
Start menu or on a shelf. Repouso brings the "Repouso" card (the day, the
weather, the next appointments and the tasks) and, since 7.12, one for each
subject: see repouso_cards.lua (the drawing) and repouso_cards_data.lua.

This file gathers the card's data only from what is already stored (calendar,
tasks and weather downloaded before): no network. Bookshelf draws the card
several times in a row to find the size; the summary stays in memory for a
minute, so the files are not read every time.
]]
local Bookshelf = { KEY = "repouso_today", MAX = 10 }

--- Is Bookshelf loaded?
function Bookshelf.present()
    return package.loaded["lib/bookshelf_settings_store"] ~= nil or package.loaded["lib/bookshelf_module_kit"] ~= nil
end

--- Returns to Bookshelf's home screen (like SimpleUI's SimpleUIGoHomescreen).
function Bookshelf.goHome()
    if not Bookshelf.present() then return false end
    local UIManager = require("ui/uimanager")
    return pcall(function() UIManager:broadcastEvent(require("ui/event"):new("BookshelfGoHome")) end)
end

local function kit()
    local ok, Kit = pcall(require, "lib/bookshelf_module_kit")
    if ok and type(Kit) == "table" and type(Kit.setOnHomeShelf) == "function" then return Kit end
    return nil
end

--- Is the "Repouso" card on Bookshelf's home shelf?
function Bookshelf.onHomeShelf(key)
    local Kit = kit()
    if not Kit then return false end
    local ok, on = pcall(Kit.onHomeShelf, key or Bookshelf.KEY)
    return ok and on == true
end

--- Puts or removes the card from the home shelf (only when you choose in the menu).
--- 7.7: returns true, or false and the reason ("old": Bookshelf lacks this
--- function; "refused": it did not find the card or a book shelf;
--- "error": it failed, with the message).
function Bookshelf.setOnHomeShelf(on, key)
    local okk, K = pcall(require, "lib/bookshelf_module_kit")
    if not okk or type(K) ~= "table" then return false, "absent" end
    if type(K.setOnHomeShelf) ~= "function" then return false, "old" end
    -- 7.33: a card put where another had just been taken off gets the same id, and Bookshelf
    -- showed the old one for up to 30 s (its shelf list is kept by id). Its own notice that a
    -- file changed (here, none of the reader's) makes the next drawing read the shelf again.
    local Repo = on and package.loaded["lib/bookshelf_book_repository"]
    if type(Repo) == "table" and type(Repo.invalidateProgressCache) == "function" then
        pcall(Repo.invalidateProgressCache, "/repouso.card")
    end
    local ok, res = pcall(K.setOnHomeShelf, key or Bookshelf.KEY, on and true or false)
    if not ok then return false, "error", tostring(res) end
    if res == false then return false, "refused" end
    return true
end

--- 7.7: the notice for each reason it did not work.
Bookshelf.WHY = {
    absent = "O Bookshelf não está carregado agora. Abra o Bookshelf uma vez e tente de novo.",
    old = "Esta versão do Bookshelf não deixa outro plugin pôr cartões na prateleira. Atualize o Bookshelf, ou ponha "
        .. "o cartão à mão: no Bookshelf, toque e segure uma prateleira › Módulos › Adicionar › Repouso.",
    refused = "O Bookshelf não achou onde pôr o cartão: ele vai na primeira prateleira de livros (não numa "
        .. "prateleira de prateleiras nem numa escondida), e os módulos do Bookshelf precisam estar ligados. Também "
        .. "dá para pôr à mão: no Bookshelf, toque e segure uma prateleira › Módulos › Adicionar › Repouso.",
    error = "O Bookshelf deu erro ao pôr o cartão. O erro ficou no Diagnóstico.",
}

local memo = { key = nil, data = nil }

--- Day summary for the card: { date, weather, events = { {time, title} },
--- tasks = { título... }, task_count }. `plugin`: the Repouso instance.
--- 7.33: events[i].tap and tasks.taps[i] name each one for the tap (repouso_cards_touch.lua).
function Bookshelf.summary(plugin, now)
    now = now or os.time()
    local key = math.floor(now / 60) .. ":" .. tostring(plugin and plugin.settings_rev or "")
    if memo.key == key and memo.data then return memo.data end
    -- 7.8: with the Kindle locking, only what was already in memory (no disk access)
    local okS, Safe = pcall(require, "repouso_safe")
    if okS and Safe and Safe.locking and memo.data then return memo.data end
    local out = { events = {}, tasks = {}, task_count = 0 }
    local okv, View = pcall(require, "repouso_view")
    if okv and View and View.formatLongDate then
        local okd, d = pcall(View.formatLongDate, now)
        if okd then out.date = d end
    end
    local dir = plugin and plugin.icsDir and plugin:icsDir()
    if not dir then memo.key, memo.data = key, out; return out end
    local Touch = require("repouso_cards_touch")
    -- weather already downloaded
    pcall(function()
        if plugin:sectionEnabled("weather") == false then return end
        local Weather = require("repouso_weather")
        local w = Weather.load(dir)
        local cur = w and w.current
        if cur and cur.temp then
            out.temp = string.format("%d°", math.floor(cur.temp + 0.5))
            out.desc = Weather.describe(cur.code)
            out.short = Weather.describe(cur.code, true)
            out.icon = Weather.icon(cur.code, Weather.isNight(w, now))
        end
    end)
    -- today's appointments still to come, in the Agenda card order (7.26: timed ones
    -- first; a multi-day one already started showed as "Amanhã")
    pcall(function()
        local evs = require("repouso_cards_data").todayEvents(plugin, now)
        out.events.total = #evs -- 7.8: for the "+N"
        for i = 1, math.min(#evs, Bookshelf.MAX) do
            local e = evs[i]
            out.events[i] = { title = e.summary or "", all_day = e.all_day or nil, tap = Touch.event(e),
                time = e.all_day and "" or e.start <= now and (e.finish or e.start) > now and "Agora"
                    or os.date("%H:%M", e.start) }
        end
    end)
    -- tasks: focus, for today and next, from the Tasks page source (7.24: Mindwtr or TaskNotes)
    pcall(function()
        local D = require("repouso_cards_data")
        out.task_count = #D.todayTasks(plugin, now)
        local all = D.allTasks(plugin, now)
        out.tasks.taps = {}
        for i = 1, math.min(#all, Bookshelf.MAX) do out.tasks[i], out.tasks.taps[i] = all[i].title, Touch.task(all[i]) end
        out.tasks.total = #all
    end)
    memo.key, memo.data = key, out
    return out
end

function Bookshelf._reset() memo.key, memo.data = nil, nil end

return Bookshelf
