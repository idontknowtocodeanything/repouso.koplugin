--[[--
"Dos seus plugins" (6.5): a discreet line on the panel with what other
plugins and your Obsidian vault have for today, and the window it opens.
6.6: also the chapter characters (X-Ray), and the line stays on the panel
whenever X-Ray, Page Scrubber or the vault exist (even without numbers).

- **Page Scrubber** (Study mode): how many highlights of the current book are
  due for review today. Reads the file Page Scrubber itself writes in the book's
  .sdr folder (srs_review_data.lua) and the book's highlights, changing nothing.
  Each card's identity follows its own (position + text + date, in MD5).
- **Read later**: news saved as notes.
- **Obsidian** (daily note): the "- [ ]" tasks of today's note, in the vault
  synced with the Kindle. The folder and name format come from Obsidian's
  own settings (.obsidian/daily-notes.json), as in the "Daily
  notes" plugin; without it, AAAA-MM-DD.md at the vault root.
- **TaskNotes** (7.0.3): tasks for today and overdue (repouso_tasknotes.lua).

Read only and only with the Kindle awake (the panel); never on the lock. The
result is kept for a few minutes: the panel clock rereads nothing.
]]
local lfs = require("libs/libkoreader-lfs")

local Plugins = {}

Plugins.TTL = 300          -- seconds between reads (the panel redraws every minute)
Plugins.TASKS_MAX = 12     -- daily note tasks in the window
Plugins.FILE_MAX = 512 * 1024

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    return ok and type(I18n) == "table" and I18n.T and I18n.T(s) or s
end

local function readFile(path, max)
    if type(path) ~= "string" or lfs.attributes(path, "mode") ~= "file" then return nil end
    local size = lfs.attributes(path, "size") or 0
    if size > (max or Plugins.FILE_MAX) then return nil end
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

---------------------------------------------------------------------------
-- 6.6: installed plugins (KOReader folders, minus the disabled ones)
---------------------------------------------------------------------------

Plugins.DIRS = nil -- (for the tests)

local function pluginDirs()
    if Plugins.DIRS then return Plugins.DIRS end
    local dirs = { "plugins" }
    local ok, DataStorage = pcall(require, "datastorage")
    if ok and DataStorage and DataStorage.getDataDir then
        local okd, d = pcall(DataStorage.getDataDir, DataStorage)
        if okd and type(d) == "string" then dirs[#dirs + 1] = d .. "/plugins" end
    end
    return dirs
end

--- Is plugin `name` (folder name without ".koplugin") installed and active?
function Plugins.installed(name, settings)
    settings = settings or G_reader_settings
    local disabled = settings and settings:readSetting("plugins_disabled")
    if type(disabled) == "table" and disabled[name] then return false end
    for _, dir in ipairs(pluginDirs()) do
        if lfs.attributes(dir .. "/" .. name .. ".koplugin", "mode") == "directory" then return true end
    end
    return false
end

Plugins.XRAY_PLUGINS = { "xray", "offlinexray" }

function Plugins.xrayInstalled(settings)
    for _, n in ipairs(Plugins.XRAY_PLUGINS) do
        if Plugins.installed(n, settings) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Page Scrubber: highlights to review
---------------------------------------------------------------------------

--- Does Page Scrubber's Study mode apply to this book?
function Plugins.studyActive(file, settings)
    settings = settings or G_reader_settings
    if not settings or type(file) ~= "string" then return false end
    local mode = settings:readSetting("page_scrubber_review_mode")
    if mode ~= "off" and mode ~= "all" and mode ~= "folder" then
        mode = settings:isTrue("page_scrubber_review_enabled") and "all" or "off"
    end
    if mode == "all" then return true end
    if mode ~= "folder" then return false end
    local folder = settings:readSetting("page_scrubber_review_folder")
    if type(folder) ~= "string" or folder == "" then return false end
    -- 6.6: like Page Scrubber, compare real paths (Kindle links)
    local function norm(p)
        local ok, ffiUtil = pcall(require, "ffi/util")
        local rp = ok and type(ffiUtil) == "table" and ffiUtil.realpath and ffiUtil.realpath(p) or nil
        return ((rp or p):gsub("/+$", ""))
    end
    folder = norm(folder)
    local dir = norm(file:match("^(.*)/[^/]*$") or file)
    return dir == folder or dir:sub(1, #folder + 1) == folder .. "/"
end

local function posToString(p)
    if type(p) == "table" then
        return string.format("%s:%.1f:%.1f", tostring(p.page or ""), tonumber(p.x) or 0, tonumber(p.y) or 0)
    end
    return tostring(p or "")
end

--- The same signature as Page Scrubber (srs.lua: SRS.getId), before the MD5.
function Plugins.cardSignature(ann)
    if type(ann) ~= "table" then return nil end
    local p0 = posToString(ann.pos0 or ann.page)
    local p1 = posToString(ann.pos1)
    local txt = tostring(ann.text or "")
    local dt = tostring(ann.datetime or "")
    if p0 == "" and p1 == "" and txt == "" and dt == "" then return nil end
    return p0 .. "|" .. p1 .. "|" .. txt .. "|" .. dt
end

--- Highlights and notes that become cards in Page Scrubber.
function Plugins.isCard(ann)
    if type(ann) ~= "table" then return false end
    local hl = ann.drawer ~= nil or (ann.pos0 ~= nil and ann.pos1 ~= nil) or ann.highlight == true
    local note = ann.note ~= nil and ann.note ~= ""
    return hl or note
end

--- How many cards are due for review: those never studied and those
--- that are due. `hash(sig)` is KOReader's MD5 (ffi/sha2).
function Plugins.dueCount(annotations, cards, now, hash)
    local n, total, seen = 0, 0, {}
    cards = type(cards) == "table" and cards or {}
    for _, ann in ipairs(type(annotations) == "table" and annotations or {}) do
        if Plugins.isCard(ann) then
            local sig = Plugins.cardSignature(ann)
            local id = sig and hash(sig)
            if id and not seen[id] then
                seen[id] = true
                total = total + 1
                local s = cards[id]
                if type(s) ~= "table" or (tonumber(s.next_review) or 0) <= now then n = n + 1 end
            end
        end
    end
    return n, total
end

local function md5()
    local ok, sha2 = pcall(require, "ffi/sha2")
    if ok and type(sha2) == "table" and type(sha2.md5) == "function" then return sha2.md5 end
    return nil
end

--- { due, total, file, title } of the current book, or nil.
function Plugins.study(book, now)
    local file = type(book) == "table" and book.file or nil
    if type(file) ~= "string" or not Plugins.studyActive(file) then return nil end
    local hash = md5()
    if not hash then return nil end
    local DocSettings = require("docsettings")
    local okd, ds = pcall(DocSettings.open, DocSettings, file)
    if not okd or not ds then return nil end
    local anns = ds:readSetting("annotations")
    local dir
    if DocSettings.getSidecarDir then
        local okg, d = pcall(DocSettings.getSidecarDir, DocSettings, file)
        if okg then dir = d end
    end
    if type(dir) ~= "string" or dir == "" then dir = file:gsub("%.[^%./\\]+$", "") .. ".sdr" end
    local cards = {}
    local path = dir .. "/srs_review_data.lua"
    if lfs.attributes(path, "mode") == "file" then
        local okl, ls = pcall(function() return require("luasettings"):open(path) end)
        local c = okl and ls and ls:readSetting("cards")
        if type(c) == "table" then cards = c end
    end
    local due, total = Plugins.dueCount(anns, cards, now, hash)
    if total == 0 then return nil end
    return { due = due, total = total, file = file, title = book.title }
end

--- Open the book (if needed) and Page Scrubber's Study.
--- 6.6: run `fn(reader)` with the book `file` open in the reader. The panel
--- closes first (the reader comes to the front); if the book isn't open, open it and try
--- for up to 10 s. Before, 6.5 sent the event to the top window (the
--- panel), and Page Scrubber never received it: now it goes straight to the reader.
function Plugins.inReader(plugin, file, fn)
    local UIManager = require("ui/uimanager")
    local function readerOn()
        local RUI = package.loaded["apps/reader/readerui"]
        local r = RUI and RUI.instance
        return r and r.document and r.document.file == file and r or nil
    end
    local scr = plugin and plugin.standby_screen
    if scr then
        if scr.handOff then pcall(scr.handOff, scr, "abrindo no leitor")
        else UIManager:close(scr) end
    end
    if readerOn() then
        UIManager:nextTick(function()
            local r = readerOn()
            if r then pcall(fn, r) end
        end)
        return true
    end
    if plugin and plugin.openBook then plugin:openBook(file) end
    local tries = 0
    local function try()
        tries = tries + 1
        local r = readerOn()
        if r then
            -- wait for the reader to finish opening (the plugin itself loads the data)
            UIManager:scheduleIn(1, function() if readerOn() then pcall(fn, r) end end)
        elseif tries < 20 then
            UIManager:scheduleIn(0.5, try)
        end
    end
    UIManager:scheduleIn(0.5, try)
    return false
end

function Plugins.openStudy(plugin, file)
    return Plugins.inReader(plugin, file, function(r)
        r:handleEvent(require("ui/event"):new("PageScrubberStudy"))
    end)
end

--- 7.29: the book's annotations in Ink Away.
function Plugins.openAnnotations(plugin, file)
    return Plugins.inReader(plugin, file, function(r)
        r:handleEvent(require("ui/event"):new("InkAwayAnnotations"))
    end)
end

--- 7.29: the reading calendar of the Statistics plugin, over the panel; nil if it is
--- disabled (the plugin or just the counting).
function Plugins.calendar(plugin)
    local ui = plugin and plugin.ui
    local st = type(ui) == "table" and ui.statistics
    if type(st) ~= "table" or not st.onShowCalendarView then return nil end
    if type(st.settings) == "table" and st.settings.is_enabled == false then return nil end
    return function() ui:handleEvent(require("ui/event"):new("ShowCalendarView")) end
end

--- 6.6: X-Ray's own character list (original or offline).
function Plugins.openXray(plugin, file)
    return Plugins.inReader(plugin, file, function(r)
        local x = plugin and plugin.xrayModule and plugin.xrayModule(r)
        if x and require("repouso_safe").callable(x.onShowXRayCharacters) then
            x:onShowXRayCharacters()
        else
            r:handleEvent(require("ui/event"):new("ShowXRayCharacters"))
        end
    end)
end

---------------------------------------------------------------------------
-- Obsidian: daily note tasks
---------------------------------------------------------------------------

--- Convert the Moment.js format (Obsidian's) into a file name.
--- Understands YYYY, YY, MMMM, MMM, MM, M, DD, D, dddd, ddd and text in [ ].
function Plugins.momentFormat(fmt, t)
    fmt = (type(fmt) == "string" and fmt ~= "") and fmt or "YYYY-MM-DD"
    local d = os.date("*t", t)
    local MONTHS = { "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho",
        "agosto", "setembro", "outubro", "novembro", "dezembro" }
    local DAYS = { "domingo", "segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado" }
    local tokens = {
        { "YYYY", function() return string.format("%04d", d.year) end },
        { "YY", function() return string.format("%02d", d.year % 100) end },
        { "MMMM", function() return MONTHS[d.month] end },
        { "MMM", function() return MONTHS[d.month]:sub(1, 3) end },
        { "MM", function() return string.format("%02d", d.month) end },
        { "M", function() return tostring(d.month) end },
        { "DD", function() return string.format("%02d", d.day) end },
        { "D", function() return tostring(d.day) end },
        { "dddd", function() return DAYS[d.wday] end },
        { "ddd", function() return DAYS[d.wday]:sub(1, 3) end },
    }
    local out, i = {}, 1
    while i <= #fmt do
        local c = fmt:sub(i, i)
        if c == "[" then
            local j = fmt:find("]", i + 1, true)
            if not j then out[#out + 1] = fmt:sub(i + 1); break end
            out[#out + 1] = fmt:sub(i + 1, j - 1)
            i = j + 1
        else
            local hit
            for _, tk in ipairs(tokens) do
                if fmt:sub(i, i + #tk[1] - 1) == tk[1] then hit = tk; break end
            end
            if hit then
                out[#out + 1] = hit[2]()
                i = i + #hit[1]
            else
                out[#out + 1] = c
                i = i + 1
            end
        end
    end
    return table.concat(out)
end

--- { folder, format } from Obsidian's Daily notes plugin (or the default).
function Plugins.dailyConfig(vault)
    local cfg = { folder = "", format = "YYYY-MM-DD" }
    local raw = readFile(vault .. "/.obsidian/daily-notes.json", 64 * 1024)
    if raw then
        local folder = raw:match('"folder"%s*:%s*"(.-)"')
        local format = raw:match('"format"%s*:%s*"(.-)"')
        if folder then cfg.folder = folder:gsub("\\/", "/"):gsub("^/+", ""):gsub("/+$", "") end
        if format and format ~= "" then cfg.format = format:gsub("\\/", "/") end
    end
    return cfg
end

--- Path of the daily note in the vault.
function Plugins.dailyPath(vault, now)
    local cfg = Plugins.dailyConfig(vault)
    local name = Plugins.momentFormat(cfg.format, now)
    local dir = cfg.folder ~= "" and (vault .. "/" .. cfg.folder) or vault
    return dir .. "/" .. name .. ".md"
end

-- marks of Obsidian's Tasks plugin (each one whole: the bytes of an
-- emoji can't go in a Lua character class)
local TASK_MARKS = { "📅", "⏳", "🛫", "✅", "➕", "🔁", "⏫", "🔼", "🔽", "❌" }

--- Tasks of a Markdown text: { open = { "texto", ... }, done = n }.
--- "[ ]" and "[/]" (in progress) count as open; "[x]" done; "[-]" cancelled are left out.
function Plugins.parseTasks(text)
    local open, done = {}, 0
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local mark, body = line:match("^%s*[%-%*%+] %[(.)%]%s+(.-)%s*$")
        if not mark then mark, body = line:match("^%s*%d+[%.%)] %[(.)%]%s+(.-)%s*$") end
        if mark then
            if mark == " " or mark == "/" then
                -- strip dates and marks of the Tasks plugin (📅 2026-12-14, ⏫…) and the [[ ]] of links
                for _, e in ipairs(TASK_MARKS) do
                    body = body:gsub("%s*" .. e .. "%s*[%d%-]*", "")
                end
                body = body:gsub("%[%[([^%]|]-)|([^%]]-)%]%]", "%2"):gsub("%[%[([^%]]-)%]%]", "%1"):gsub("%s+$", "")
                if body ~= "" then open[#open + 1] = body end
            elseif mark == "x" or mark == "X" then
                done = done + 1
            end
        end
    end
    return { open = open, done = done }
end

--- { path, name, open, done } of today's note, or nil (no vault or no note).
function Plugins.daily(vault, now)
    if type(vault) ~= "string" or vault == "" or lfs.attributes(vault, "mode") ~= "directory" then return nil end
    local path = Plugins.dailyPath(vault, now)
    local text = readFile(path)
    if not text then return { path = path, missing = true, open = {}, done = 0 } end
    local r = Plugins.parseTasks(text)
    r.path, r.name = path, path:match("([^/]+)%.md$")
    return r
end

---------------------------------------------------------------------------
-- Summary for the panel
---------------------------------------------------------------------------

local cache = { at = -math.huge }

function Plugins.invalidate() cache = { at = -math.huge } end

--- 6.6: Page Scrubber's state for the book: { state, due, total, file, title }.
--- state: "due" (there are cards for today), "done" (up to date), "empty" (no
--- highlights), "off" (Study mode off), "no_book". nil without the plugin.
function Plugins.studyInfo(book, now, settings)
    if not Plugins.installed("page_scrubber", settings) then return nil end
    local file = type(book) == "table" and book.file or nil
    if type(file) ~= "string" then return { state = "no_book" } end
    if not Plugins.studyActive(file, settings) then return { state = "off", file = file, title = book.title } end
    local ok, st = pcall(Plugins.study, book, now)
    if not ok or not st then return { state = "empty", file = file, title = book.title } end
    st.state = st.due > 0 and "due" or "done"
    return st
end

--- 6.6: the book's chapter characters (X-Ray): { state, list, where, file }.
--- state: "people", "open_book" (book closed), or X-Ray's reason
--- (no_data, old_plugin, none_yet). nil without the plugin.
function Plugins.xrayInfo(plugin, book, settings)
    if not Plugins.xrayInstalled(settings) then return nil end
    local file = type(book) == "table" and book.file or nil
    if not file then return { state = "open_book" } end
    local p = plugin and plugin._xray_people
    if type(p) == "table" and p.file == file and type(p.list) == "table" and #p.list > 0 then
        return { state = "people", list = p.list, where = p.where, file = file }
    end
    local reading = plugin and plugin.isReading and plugin:isReading()
    local st = plugin and plugin._xray_status
    if reading and type(st) == "table" and plugin._xray_status_file == file and st.key ~= "no_plugin" then
        return { state = st.key, file = file }
    end
    return { state = "open_book", file = file }
end

--- 7.24: the daily note path within the notes the panel opens now (the vault or
--- the local ones), or nil: the tap opens the existing note, never creates another.
function Plugins.dailyRel(plugin, dn)
    local sc = dn and dn.path and require("repouso_vaultnotes").scope(plugin)
    if sc and dn.path:sub(1, #sc.dir + 1) == sc.dir .. "/" then return dn.path:sub(#sc.dir + 2) end
end

--- Where the panel line leads: with only the daily note, the note itself.
function Plugins.lineAction(plugin, data)
    local d = type(data) == "table" and data or {}
    local other = d.study or d.saved or d.xray and d.xray.state == "people" or d.tasknotes and #d.tasknotes.today > 0
    local rel = not other and d.daily and #d.daily.open > 0 and Plugins.dailyRel(plugin, d.daily)
    return rel and { note = rel } or { plugins = true }
end

--- Joins the sources. `book`: the current book ({ file, title }).
function Plugins.summary(plugin, book, now)
    now = now or os.time()
    local key = (type(book) == "table" and book.file or "")
        .. "|"
        .. tostring(plugin and plugin:getSetting("obsidian_vault"))
    if cache.key == key and now - cache.at < Plugins.TTL and now >= cache.at then return cache.data end
    local data = {}
    local oki, info = pcall(Plugins.studyInfo, book, now)
    if oki and info then
        data.study_info = info
        if info.state == "due" then data.study = info end
    end
    local okx, xi = pcall(Plugins.xrayInfo, plugin, book)
    if okx and xi then data.xray = xi end
    local okv, dn = pcall(Plugins.daily, plugin and plugin:getSetting("obsidian_vault"), now)
    if not okv or not dn or dn.missing then -- 7.22.1: with no note today in the vault, the local notes one
        okv, dn = pcall(function() return Plugins.daily(require("repouso_vaultnotes").localDir(plugin), now) end)
        if okv and dn then dn.is_local = true end
    end
    if okv and dn and not dn.missing then data.daily = dn end
    -- 7.0.3: TaskNotes tasks (for today and overdue)
    local okt, tn = pcall(function()
        return require("repouso_tasknotes").summary(plugin and plugin:getSetting("obsidian_vault"), now)
    end)
    if okt and tn then data.tasknotes = tn end
    local oksv, saved = pcall(function() return #require("repouso_saved").list(plugin) end)
    if oksv and saved and saved > 0 then data.saved = saved end
    -- something to show in the window (even without numbers: plugin installed or vault)
    data.any = (data.study_info or data.xray or data.daily or data.tasknotes or data.saved
        or (plugin and plugin:getSetting("obsidian_vault"))) and true or nil
    cache = { at = now, key = key, data = data }
    return data
end

--- "Revisar 4 grifos · Nota do dia: 3 tarefas · 2 salvas para ler" (nil with nothing).
--- `short`: "4 grifos · 3 tarefas · 2 salvas", for where the whole one doesn't fit.
function Plugins.line(data, short)
    if type(data) ~= "table" then return nil end
    local bits = {}
    local people = data.xray and data.xray.state == "people" and #data.xray.list or nil
    if short then
        if people then
            bits[#bits + 1] = people == 1 and T("1 personagem") or string.format(T("%d personagens"), people)
        end
        if data.study then
            bits[#bits + 1] = data.study.due == 1 and T("1 grifo") or string.format(T("%d grifos"), data.study.due)
        end
        local n = (data.daily and #data.daily.open or 0) + (data.tasknotes and #data.tasknotes.today or 0)
        if n > 0 then bits[#bits + 1] = n == 1 and T("1 tarefa") or string.format(T("%d tarefas"), n) end
        if data.saved then
            bits[#bits + 1] = data.saved == 1 and T("1 salva") or string.format(T("%d salvas"), data.saved)
        end
        if #bits == 0 and data.any then return T("Dos seus plugins") end
        return #bits > 0 and table.concat(bits, " · ") or nil
    end
    if people then
        bits[#bits + 1] = people == 1 and T("1 personagem no capítulo")
            or string.format(T("%d personagens no capítulo"), people)
    end
    if data.study then
        bits[#bits + 1] = data.study.due == 1 and T("Revisar 1 grifo")
            or string.format(T("Revisar %d grifos"), data.study.due)
    end
    if data.daily and #data.daily.open > 0 then
        bits[#bits + 1] = #data.daily.open == 1 and T("Nota do dia: 1 tarefa")
            or string.format(T("Nota do dia: %d tarefas"), #data.daily.open)
    end
    local tn = data.tasknotes
    if tn and #tn.today > 0 then
        local s = #tn.today == 1 and T("TaskNotes: 1 para hoje")
            or string.format(T("TaskNotes: %d para hoje"), #tn.today)
        if tn.overdue > 0 then
            s = s
                .. " ("
                .. (tn.overdue == 1 and T("1 atrasada") or string.format(T("%d atrasadas"), tn.overdue))
                .. ")"
        end
        bits[#bits + 1] = s
    end
    if data.saved then
        bits[#bits + 1] = data.saved == 1 and T("1 salva para ler")
            or string.format(T("%d salvas para ler"), data.saved)
    end
    -- 6.6: no numbers, but with X-Ray, Page Scrubber or vault: the entry stays there
    if #bits == 0 then return data.any and T("Dos seus plugins: X-Ray, Page Scrubber e Obsidian") or nil end
    return table.concat(bits, " · ")
end

return Plugins
