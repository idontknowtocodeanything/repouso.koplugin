--[[--
"Dos seus plugins" (6.5): uma linha discreta no painel com o que outros
plugins e o seu cofre do Obsidian têm para hoje, e a janela que ela abre.

- **Page Scrubber** (modo Estudo): quantos grifos do livro em leitura estão
  para revisar hoje. Lê o arquivo que o próprio Page Scrubber grava na pasta
  .sdr do livro (srs_review_data.lua) e os grifos do livro, sem alterar nada.
  A identidade de cada cartão segue a dele (posição + texto + data, em MD5).
- **Para ler depois**: as notícias salvas como notas.
- **Obsidian** (nota do dia): as tarefas "- [ ]" da nota de hoje, no cofre
  sincronizado com o Kindle. A pasta e o formato do nome vêm da configuração
  do próprio Obsidian (.obsidian/daily-notes.json), como no plugin "Notas
  diárias"; sem ela, AAAA-MM-DD.md na raiz do cofre.

Só leitura e só com o Kindle acordado (o painel); nunca no bloqueio. O
resultado fica guardado por alguns minutos: o relógio do painel não relê nada.
]]
local lfs = require("libs/libkoreader-lfs")

local Plugins = {}

Plugins.TTL = 300          -- segundos entre leituras (o painel redesenha a cada minuto)
Plugins.TASKS_MAX = 12     -- tarefas da nota do dia na janela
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
-- Page Scrubber: grifos para revisar
---------------------------------------------------------------------------

--- O modo Estudo do Page Scrubber vale para este livro?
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
    folder = folder:gsub("/+$", "")
    return file:sub(1, #folder + 1) == folder .. "/"
end

local function posToString(p)
    if type(p) == "table" then
        return string.format("%s:%.1f:%.1f", tostring(p.page or ""), tonumber(p.x) or 0, tonumber(p.y) or 0)
    end
    return tostring(p or "")
end

--- A mesma assinatura do Page Scrubber (srs.lua: SRS.getId), antes do MD5.
function Plugins.cardSignature(ann)
    if type(ann) ~= "table" then return nil end
    local p0 = posToString(ann.pos0 or ann.page)
    local p1 = posToString(ann.pos1)
    local txt = tostring(ann.text or "")
    local dt = tostring(ann.datetime or "")
    if p0 == "" and p1 == "" and txt == "" and dt == "" then return nil end
    return p0 .. "|" .. p1 .. "|" .. txt .. "|" .. dt
end

--- Grifos e notas que viram cartões no Page Scrubber.
function Plugins.isCard(ann)
    if type(ann) ~= "table" then return false end
    local hl = ann.drawer ~= nil or (ann.pos0 ~= nil and ann.pos1 ~= nil) or ann.highlight == true
    local note = ann.note ~= nil and ann.note ~= ""
    return hl or note
end

--- Quantos cartões estão para revisar: os que nunca foram estudados e os
--- que venceram. `hash(sig)` é o MD5 do KOReader (ffi/sha2).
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

--- { due, total, file, title } do livro em leitura, ou nil.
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

--- Abre o livro (se preciso) e o Estudo do Page Scrubber.
function Plugins.openStudy(plugin, file)
    local UIManager = require("ui/uimanager")
    local Event = require("ui/event")
    local function readerOn()
        local RUI = package.loaded["apps/reader/readerui"]
        local r = RUI and RUI.instance
        return r and r.document and r.document.file == file and r or nil
    end
    if readerOn() then
        UIManager:sendEvent(Event:new("PageScrubberStudy"))
        return true
    end
    if plugin and plugin.openBook then plugin:openBook(file) end
    -- o leitor demora um pouco para abrir: tenta por até 10 s
    local tries = 0
    local function try()
        tries = tries + 1
        if readerOn() then
            UIManager:sendEvent(Event:new("PageScrubberStudy"))
        elseif tries < 20 then
            UIManager:scheduleIn(0.5, try)
        end
    end
    UIManager:scheduleIn(0.5, try)
    return false
end

---------------------------------------------------------------------------
-- Obsidian: tarefas da nota do dia
---------------------------------------------------------------------------

--- Converte o formato do Moment.js (o do Obsidian) num nome de arquivo.
--- Entende YYYY, YY, MMMM, MMM, MM, M, DD, D, dddd, ddd e texto entre [ ].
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

--- { folder, format } do plugin Notas diárias do Obsidian (ou o padrão).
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

--- Caminho da nota do dia no cofre.
function Plugins.dailyPath(vault, now)
    local cfg = Plugins.dailyConfig(vault)
    local name = Plugins.momentFormat(cfg.format, now)
    local dir = cfg.folder ~= "" and (vault .. "/" .. cfg.folder) or vault
    return dir .. "/" .. name .. ".md"
end

-- marcas do plugin Tasks do Obsidian (cada uma inteira: os bytes de um
-- emoji não podem entrar numa classe de caracteres do Lua)
local TASK_MARKS = { "📅", "⏳", "🛫", "✅", "➕", "🔁", "⏫", "🔼", "🔽", "❌" }

--- Tarefas de um texto em Markdown: { open = { "texto", ... }, done = n }.
--- "[ ]" e "[/]" (em andamento) contam como abertas; "[x]" feitas; "[-]" canceladas ficam de fora.
function Plugins.parseTasks(text)
    local open, done = {}, 0
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local mark, body = line:match("^%s*[%-%*%+] %[(.)%]%s+(.-)%s*$")
        if not mark then mark, body = line:match("^%s*%d+[%.%)] %[(.)%]%s+(.-)%s*$") end
        if mark then
            if mark == " " or mark == "/" then
                -- tira datas e marcas do plugin Tasks (📅 2026-12-14, ⏫…) e os [[ ]] dos links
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

--- { path, name, open, done } da nota de hoje, ou nil (sem cofre ou sem nota).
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
-- Resumo para o painel
---------------------------------------------------------------------------

local cache = { at = -math.huge }

function Plugins.invalidate() cache = { at = -math.huge } end

--- Junta as três fontes. `book`: o livro em leitura ({ file, title }).
function Plugins.summary(plugin, book, now)
    now = now or os.time()
    local key = (type(book) == "table" and book.file or "") .. "|" .. tostring(plugin and plugin:getSetting("obsidian_vault"))
    if cache.key == key and now - cache.at < Plugins.TTL and now >= cache.at then return cache.data end
    local data = {}
    local oks, st = pcall(Plugins.study, book, now)
    if oks and st and st.due > 0 then data.study = st end
    local okv, dn = pcall(Plugins.daily, plugin and plugin:getSetting("obsidian_vault"), now)
    if okv and dn and not dn.missing then data.daily = dn end
    local oksv, saved = pcall(function() return #require("repouso_saved").list(plugin) end)
    if oksv and saved and saved > 0 then data.saved = saved end
    cache = { at = now, key = key, data = data }
    return data
end

--- "Revisar 4 grifos · Nota do dia: 3 tarefas · 2 salvas para ler" (nil sem nada).
--- `short`: "4 grifos · 3 tarefas · 2 salvas", para onde a inteira não cabe.
function Plugins.line(data, short)
    if type(data) ~= "table" then return nil end
    local bits = {}
    if short then
        if data.study then bits[#bits + 1] = data.study.due == 1 and T("1 grifo") or string.format(T("%d grifos"), data.study.due) end
        if data.daily and #data.daily.open > 0 then
            bits[#bits + 1] = #data.daily.open == 1 and T("1 tarefa") or string.format(T("%d tarefas"), #data.daily.open)
        end
        if data.saved then bits[#bits + 1] = data.saved == 1 and T("1 salva") or string.format(T("%d salvas"), data.saved) end
        return #bits > 0 and table.concat(bits, " · ") or nil
    end
    if data.study then
        bits[#bits + 1] = data.study.due == 1 and T("Revisar 1 grifo") or string.format(T("Revisar %d grifos"), data.study.due)
    end
    if data.daily and #data.daily.open > 0 then
        bits[#bits + 1] = #data.daily.open == 1 and T("Nota do dia: 1 tarefa")
            or string.format(T("Nota do dia: %d tarefas"), #data.daily.open)
    end
    if data.saved then
        bits[#bits + 1] = data.saved == 1 and T("1 salva para ler") or string.format(T("%d salvas para ler"), data.saved)
    end
    if #bits == 0 then return nil end
    return table.concat(bits, " · ")
end

return Plugins
