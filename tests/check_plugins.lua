-- For developers: checks, in copies of the integrated plugins, whether everything
-- Repouso uses from each still exists. Read only, no network and without running
-- anything of theirs; not part of the tests. Run before publishing:
--     luajit tests/check_plugins.lua PASTA_DAS_CÓPIAS [PASTA_DO_KOREADER]
-- Exits with 1 if something is gone, and with 2 with nothing to check.
local lfs = require("lfs")
local root, koreader = arg[1], arg[2]

-- { folder, Repouso file, { name used, Lua pattern in its source [, where (if outside .lua)] }... }
-- The name must also be in the Repouso file: the list does not go stale silently.
local function method(name) return { name, "function [%w_]+[.:]" .. name .. "%s*%(" } end
local function event(name) return { name, "function [%w_]+:on" .. name .. "%s*%(" } end
local function word(name, pattern, file) return { name, pattern or (name:gsub("%p", "%%%0")), file } end
local XRAY = {
    method("isEntityVisibleAtCurrentPosition"), method("resolveEntityState"), method("getCurrentDocPage"),
    method("getCurrentChapterIndex"), word("characters", "self%.characters"),
}
local LIST = {
    { "ink-away", "repouso_inkaway", method("openCanvas"), method("onInkAwayOpen"), method("onInkAwayLibrary"),
        method("nbGoTo"), method("nbAddPage"), word("view.notebook", "self%.notebook = nb"),
        word("^ink[_ -]?away", "name%s*=%s*\"inkaway_view\"") },
    { "ink-away", "repouso_handnote_ink", word("ink/project", "function Project%.load%("), method("serializeNotebook"),
        method("loads"), word("ink/shapes", "function Shapes%.outlines%(") },
    { "ink-away", "repouso_handnote_lock", word("inkaway_library_dir"), word("ink away"), word("exports") },
    { "ink-away", "repouso_plugins", event("InkAwayAnnotations") },
    { "page_scrubber", "repouso_plugins", event("PageScrubberStudy"), word("srs_review_data.lua"),
        word("page_scrubber_review_mode"), word("page_scrubber_review_enabled"), word("page_scrubber_review_folder"),
        word("next_review", "next_review%s*="), word("cards", "\"cards\""),
        -- each card's identity: if it changes, the "for review" count goes wrong
        word("cardSignature", "p0 %.%. \"|\" %.%. p1 %.%. \"|\" %.%. txt %.%. \"|\" %.%. dt") },
    { "simpleui", "repouso_simpleui", word("features/sui_quickactions"), word("infra/sui_config"),
        method("register"), method("isNerdIcon"), method("invalidateTabsCache") },
    { "simpleui", "repouso_data", word("engines/sui_screen_engine"), event("SimpleUIGoHomescreen") },
    { "simpleui", "repouso_extras", word("infra/stats/sui_stats_streak"), method("getFrozenDatesInRange"),
        word("/simpleui/sui_settings.lua"), word("simpleui_streak_mode"), word("simpleui_streak_frozen_dates") },
    { "bookshelf", "repouso_bookshelf", event("BookshelfGoHome"), method("onHomeShelf"), method("setOnHomeShelf"),
        word("lib/bookshelf_module_kit"), word("lib/bookshelf_settings_store"),
        word("bookshelf_modules") },
    { "bookshelf", "repouso_cards", method("_reloadCellById"), event("BookshelfShelfModulesChanged"),
        word("Kit.plugin", "function Kit%.plugin%("), word("on_minute"), word("show_settings"), word("tap_feedback") },
    { "bookshelf", "repouso_shelffill", method("_storedLayout"), word("H.build", "function HeroModules%.build%("),
        word("_module_grid"), word("_hero_page"), word("lib/bookshelf_hero_modules"),
        word("lib/bookshelf_module_grid_session"), word("Session.commit", "function Session:commit%("),
        word("lib/bookshelf_underlay"), word("U.invalidate", "function M%.invalidate%(") },
    { "storefront", "repouso_memory", word("storefront_conductor"), word("API_VERSION"), method("registerPlugin"),
        method("isEnabled"), method("isManagingOtherPlugins") },
    { "storefront", "repouso_bg", method("requestSlot") },
    { "storefront", "repouso_games", method("addToMainMenu") },
    { "xray", "repouso_xray", unpack(XRAY) },
    { "xray", "repouso_plugins", event("ShowXRayCharacters") },
    { "offlinexray", "repouso_xray", unpack(XRAY) },
    { "offlinexray", "repouso_plugins", event("ShowXRayCharacters") },
    { "tomedown", "repouso_notes", word("clipboard/tomedown"), word("local_dir"), word("exports"),
        word("tomedown:begin"), word("tomedown:end") },
    { "rssreader", "repouso_rss", word("rssreader_local_defaults"), word("accounts") },
    { "assistant", "repouso_panels", event("AskAIRecap") },
}
-- from KOReader only what test_koreader_api does not see: its bundled plugins and the sleep screen
local KO = {
    { "plugins/statistics.koplugin/main.lua", "repouso_plugins", event("ShowCalendarView") },
    { "plugins/cloudstorage.koplugin/main.lua", "repouso_mindwtr", word("cs_servers"), word("/cloudstorage.lua") },
    { "frontend/ui/screensaver.lua", "repouso_lock", method("setup"), method("show"), method("close"),
        word("close_widget"), word("delayed_close"), word("screensaver_type") },
}

local function read(p)
    local f = io.open(p, "rb")
    if not f then return "" end
    local s = f:read("*a") or ""
    f:close()
    return s
end
local function isDir(p) return lfs.attributes(p, "mode") == "directory" end

--- The folder with the plugin's main.lua: itself or one inside it.
local function find(dir, name)
    local p = dir .. "/" .. name .. ".koplugin"
    if not isDir(p) then return nil end
    if lfs.attributes(p .. "/main.lua", "mode") then return p end
    return find(p, name)
end

--- All the plugin's .lua in a single text (except tests), with each one's name.
local function sources(dir, rel, out)
    for f in lfs.dir(dir .. rel) do
        local p = rel .. "/" .. f
        if f:sub(1, 1) ~= "." and not f:match("^tests?$") and f ~= "spec" then
            if (lfs.symlinkattributes or lfs.attributes)(dir .. p, "mode") == "directory" then sources(dir, p, out)
            elseif f:match("%.lua$") then out[#out + 1] = p .. "\n" .. read(dir .. p) .. "\n" end
        end
    end
    return out
end

if not root or not isDir(root) then
    print("uso: luajit tests/check_plugins.lua PASTA_DAS_CÓPIAS [PASTA_DO_KOREADER]")
    os.exit(2)
end
local here = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local cache, total, gone, seen = {}, 0, 0, 0

local function check(label, text, dir, entry)
    local ours = read(here .. "/lib/" .. entry[2] .. ".lua")
    for i = 3, #entry do
        local name, pattern, file = entry[i][1], entry[i][2], entry[i][3]
        total = total + 1
        if not ours:find(name, 1, true) then
            gone = gone + 1
            print("  LISTA VELHA: " .. entry[2] .. ".lua não usa mais \"" .. name .. "\" (" .. label .. ")")
        elseif not (file and read(dir .. "/" .. file) or text):find(pattern) then
            gone = gone + 1
            print("  SUMIU em " .. label .. ": " .. name .. " (usado em lib/" .. entry[2] .. ".lua)")
        end
    end
end

for _, entry in ipairs(LIST) do
    local name = entry[1]
    local c = cache[name]
    if c == nil then
        local dir = find(root, name)
        c = dir and { dir = dir, text = table.concat(sources(dir, "", {})) } or false
        cache[name] = c
        if c then
            seen = seen + 1
            print(name .. " " .. (read(dir .. "/_meta.lua"):match("version%s*=%s*\"([^\"]+)\"") or "?"))
        else print(name .. ": sem cópia em " .. root) end
    end
    if c then check(name, c.text, c.dir, entry) end
end
if koreader then
    for _, entry in ipairs(KO) do
        local text = read(koreader .. "/" .. entry[1])
        if text == "" then print("KOReader: não achei " .. entry[1]); gone = gone + 1
        else seen = seen + 1; check("KOReader (" .. entry[1] .. ")", text, koreader, entry) end
    end
end
print(string.format("%d ligações conferidas, %d com problema", total, gone))
os.exit(seen == 0 and 2 or gone > 0 and 1 or 0)
