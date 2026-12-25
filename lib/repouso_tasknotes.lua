--[[--
7.0.3: as tarefas do plugin TaskNotes do Obsidian, na cópia do cofre no Kindle.

No TaskNotes cada tarefa é uma nota: o título é o nome do arquivo (ou o
campo `title`), e o cabeçalho de propriedades guarda o status, o prazo
(`due`), a data marcada (`scheduled`), a prioridade e a etiqueta `task`.
O Repouso lê a configuração do próprio TaskNotes
(.obsidian/plugins/tasknotes/data.json: a pasta das tarefas, como uma nota
vira tarefa, os nomes dos campos e quais status contam como feitos); sem
ela, os padrões do TaskNotes (pasta TaskNotes/Tasks, etiqueta task, status
done = feita).

Ler é barato: cada nota só é lida de novo quando muda (data e tamanho), e
só o cabeçalho. "Feita" grava o status de feita e a data (completedDate) na
nota, inteira ou nada; a sincronização do cofre leva ao servidor.
Nunca roda no bloqueio.
]]
local lfs = require("libs/libkoreader-lfs")

local TaskNotes = {
    CONFIG = ".obsidian/plugins/tasknotes/data.json",
    MAX_FILES = 800,      -- notas percorridas na pasta das tarefas
    MAX_DIRS = 120,
    HEAD_BYTES = 8 * 1024, -- só o começo (o cabeçalho) de cada nota
    LIST_MAX = 40,
}

TaskNotes.DEFAULTS = {
    tasksFolder = "TaskNotes/Tasks",
    taskTag = "task",
    taskIdentificationMethod = "tag",
    taskPropertyName = "",
    taskPropertyValue = "",
    fieldMapping = {
        title = "title", status = "status", priority = "priority", due = "due", scheduled = "scheduled",
        completedDate = "completedDate", dateModified = "dateModified", recurrence = "recurrence",
        archiveTag = "archived", completeInstances = "complete_instances", projects = "projects",
    },
    customStatuses = {
        { value = "none" },
        { value = "open" },
        { value = "in-progress" },
        { value = "done", isCompleted = true },
    },
}

---------------------------------------------------------------------------
-- JSON (a configuração). No KOReader vem o rapidjson; este é só a reserva.
---------------------------------------------------------------------------

local function jsonDecode(s)
    local pos = 1
    local function ws() pos = s:find("[^ \t\r\n]", pos) or #s + 1 end
    local value
    local ESC = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
    local function str()
        local out = {}
        pos = pos + 1
        while true do
            local c = s:sub(pos, pos)
            if c == "" then error("texto sem fim") end
            if c == '"' then pos = pos + 1; break end
            if c == "\\" then
                local n = s:sub(pos + 1, pos + 1)
                if n == "u" then
                    local cp = tonumber(s:sub(pos + 2, pos + 5), 16) or 63
                    if cp < 0x80 then
                        out[#out + 1] = string.char(cp)
                    elseif cp < 0x800 then
                        out[#out + 1] = string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
                    else
                        out[#out + 1] =
                            string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
                    end
                    pos = pos + 6
                else
                    out[#out + 1] = ESC[n] or n
                    pos = pos + 2
                end
            else
                local stop = s:find('["\\]', pos) or #s + 1
                out[#out + 1] = s:sub(pos, stop - 1)
                pos = stop
            end
        end
        return table.concat(out)
    end
    function value()
        ws()
        local c = s:sub(pos, pos)
        if c == "{" then
            local t = {}
            pos = pos + 1; ws()
            if s:sub(pos, pos) == "}" then pos = pos + 1; return t end
            while true do
                ws()
                if s:sub(pos, pos) ~= '"' then error("chave") end
                local k = str()
                ws(); if s:sub(pos, pos) ~= ":" then error(":") end
                pos = pos + 1
                t[k] = value()
                ws()
                local d = s:sub(pos, pos); pos = pos + 1
                if d == "}" then return t end
                if d ~= "," then error(",") end
            end
        elseif c == "[" then
            local t = {}
            pos = pos + 1; ws()
            if s:sub(pos, pos) == "]" then pos = pos + 1; return t end
            while true do
                t[#t + 1] = value()
                ws()
                local d = s:sub(pos, pos); pos = pos + 1
                if d == "]" then return t end
                if d ~= "," then error(",") end
            end
        elseif c == '"' then return str()
        elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
        end
        local num = s:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
        if not num or num == "" then error("valor") end
        pos = pos + #num
        return tonumber(num)
    end
    local ok, v = pcall(value)
    return ok and v or nil
end
TaskNotes.jsonDecode = jsonDecode

local function readHead(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or "*a")
    f:close()
    return s
end

--- A configuração do TaskNotes no cofre (com os padrões no que faltar).
local cfg_cache = {}
function TaskNotes.config(vault)
    -- 7.0.4: lida de novo só quando o arquivo muda (a página Notas pergunta a cada desenho)
    local cpath = tostring(vault) .. "/" .. TaskNotes.CONFIG
    local ca = lfs.attributes(cpath)
    local ckey = ca and (tostring(ca.modification) .. ":" .. tostring(ca.size)) or "-"
    local hit = cfg_cache[cpath]
    if hit and hit.key == ckey then return hit.cfg end
    local cfg = TaskNotes._readConfig(vault)
    cfg_cache[cpath] = { key = ckey, cfg = cfg }
    return cfg
end

function TaskNotes._readConfig(vault)
    local D = TaskNotes.DEFAULTS
    local cfg = { fieldMapping = {} }
    for k, v in pairs(D) do if type(v) ~= "table" then cfg[k] = v end end
    for k, v in pairs(D.fieldMapping) do cfg.fieldMapping[k] = v end
    cfg.customStatuses = D.customStatuses
    local path = vault .. "/" .. TaskNotes.CONFIG
    if (lfs.attributes(path, "size") or 0) > 0 and (lfs.attributes(path, "size") or 0) <= 2 * 1024 * 1024 then
        local raw = readHead(path)
        local data
        local okh, Http = pcall(require, "repouso_http")
        if okh and Http.decodeJSON then data = Http.decodeJSON(raw) end
        if type(data) ~= "table" then data = jsonDecode(raw or "") end
        if type(data) == "table" then
            cfg.found = true
            for _, k in ipairs({
                "tasksFolder",
                "taskTag",
                "taskIdentificationMethod",
                "taskPropertyName",
                "taskPropertyValue",
            }) do
                if type(data[k]) == "string" then cfg[k] = data[k] end
            end
            if type(data.fieldMapping) == "table" then
                for k, v in pairs(data.fieldMapping) do
                    if type(v) == "string" and v ~= "" then cfg.fieldMapping[k] = v end
                end
            end
            if type(data.customStatuses) == "table" and #data.customStatuses > 0 then
                cfg.customStatuses = data.customStatuses
            end
        end
    end
    cfg.tasksFolder = tostring(cfg.tasksFolder or ""):gsub("^/+", ""):gsub("/+$", "")
    cfg.taskTag = tostring(cfg.taskTag or "task"):gsub("^#", "")
    cfg.done = {}
    for _, st in ipairs(cfg.customStatuses) do
        if type(st) == "table" and st.isCompleted and st.value then
            cfg.done[tostring(st.value)] = true
            cfg.done_value = cfg.done_value or tostring(st.value)
        end
    end
    if not cfg.done_value then cfg.done.done, cfg.done_value = true, "done" end
    return cfg
end

--- 7.0.3: as pastas que a sincronização de uma nota só traz junto: a
--- configuração do TaskNotes e a pasta das tarefas (a da configuração já
--- copiada, ou a padrão).
function TaskNotes.syncDirs(vault)
    local cfg = TaskNotes.config(vault)
    local out = { ".obsidian/plugins/tasknotes" }
    if cfg.tasksFolder ~= "" then out[#out + 1] = cfg.tasksFolder end
    return out
end

---------------------------------------------------------------------------
-- O cabeçalho de propriedades (YAML simples: o que o TaskNotes grava)
---------------------------------------------------------------------------

local function unquote(v)
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    local q = v:sub(1, 1)
    if (q == '"' or q == "'") and v:sub(-1) == q and #v >= 2 then
        v = v:sub(2, -2)
        -- as aspas de dentro, como o YAML as guarda: \" e ''
        if q == '"' then v = v:gsub('\\(["\\/])', "%1") else v = v:gsub("''", "'") end
    end
    return v
end

--- { chave = "texto" | { lista } } do cabeçalho (--- … ---), ou nil.
function TaskNotes.frontmatter(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text:sub(1, 4) ~= "---\n" then return nil end
    local stop = text:find("\n%-%-%-%s*\n", 4) or text:find("\n%-%-%-%s*$", 4)
    if not stop then return nil end
    local fm, last = {}, nil
    for line in (text:sub(5, stop) .. "\n"):gmatch("([^\n]*)\n") do
        local item = line:match("^%s+%-%s+(.*)$") or line:match("^%-%s+(.*)$")
        if item and last and type(fm[last]) == "table" then
            table.insert(fm[last], unquote(item))
        else
            local k, v = line:match("^([^%s:#][^:]-):%s*(.-)%s*$")
            if k then
                last = k
                if v == "" then fm[k] = {}
                elseif v:sub(1, 1) == "[" and v:sub(-1) == "]" then
                    local list = {}
                    for part in v:sub(2, -2):gmatch("[^,]+") do
                        local p = unquote(part)
                        if p ~= "" then list[#list + 1] = p end
                    end
                    fm[k] = list
                else
                    fm[k] = unquote(v)
                end
            end
        end
    end
    return fm
end

local function asList(v)
    if type(v) == "table" then return v end
    if type(v) == "string" and v ~= "" then return { v } end
    return {}
end

local function hasTag(fm, tag)
    tag = tag:lower()
    for _, t in ipairs(asList(fm.tags)) do
        t = tostring(t):gsub("^#", ""):lower()
        if t == tag or t:sub(1, #tag + 1) == tag .. "/" then return true end
    end
    return false
end

--- A nota é uma tarefa do TaskNotes? (pela etiqueta ou pela propriedade)
function TaskNotes.isTask(fm, cfg)
    if type(fm) ~= "table" then return false end
    if cfg.taskIdentificationMethod == "property" and cfg.taskPropertyName ~= "" then
        local v = fm[cfg.taskPropertyName]
        if v == nil then return false end
        if cfg.taskPropertyValue == "" then return v ~= "false" end
        if type(v) == "table" then
            for _, x in ipairs(v) do if tostring(x) == cfg.taskPropertyValue then return true end end
            return false
        end
        return tostring(v) == cfg.taskPropertyValue
    end
    return hasTag(fm, cfg.taskTag)
end

local function day(v)
    return type(v) == "string" and v:match("^(%d%d%d%d%-%d%d%-%d%d)") or nil
end

--- A tarefa de uma nota: { rel, title, status, due, scheduled, priority,
--- recurring, done, archived } (datas "AAAA-MM-DD").
function TaskNotes.task(fm, rel, cfg)
    local F = cfg.fieldMapping
    local title = type(fm[F.title]) == "string" and fm[F.title] ~= "" and fm[F.title]
        or (rel:match("([^/]+)%.[mM][dD]$") or rel)
    local status = type(fm[F.status]) == "string" and fm[F.status] or "open"
    local projects = {}
    for _, p in ipairs(asList(fm[F.projects])) do
        projects[#projects + 1] = (tostring(p):gsub("^%[%[", ""):gsub("%]%]$", ""):gsub("^.*/", ""):gsub("|.*$", ""))
    end
    return {
        rel = rel, title = title, status = status,
        due = day(fm[F.due]), scheduled = day(fm[F.scheduled]),
        priority = type(fm[F.priority]) == "string" and fm[F.priority] or nil,
        recurring = fm[F.recurrence] ~= nil and fm[F.recurrence] ~= "" or nil,
        instances = asList(fm[F.completeInstances]),
        done = cfg.done[status] and true or false,
        archived = hasTag(fm, F.archiveTag or "archived"),
        projects = projects,
    }
end

---------------------------------------------------------------------------
-- A lista (com cache por nota: só relê o que mudou)
---------------------------------------------------------------------------

local cache = { files = {} }

function TaskNotes.invalidate() cache = { files = {} }; cfg_cache = {} end

--- 7.24: fn(...) olhando a pasta das tarefas uma vez só (uma tela pergunta por
--- elas várias vezes: resumo, agenda, lista).
function TaskNotes.once(fn, ...)
    if cache.once then return fn(...) end
    cache.once = true
    TaskNotes.asked = {} -- 7.28: a origem das tarefas, também uma vez só (Dashboard:tasksSource)
    local res = { pcall(fn, ...) }
    cache.once, TaskNotes.asked = nil, nil
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2, table.maxn(res))
end

--- A nota mudou por aqui: relida na próxima vez, e certa já na memória.
local function noteChanged(rel, done)
    cache.files[rel] = nil
    for _, t in ipairs(cache.list or {}) do if t.rel == rel then t.done = done end end
end

local function scan(base, rel_dir, out, budget)
    local dir = rel_dir == "" and base or (base .. "/" .. rel_dir)
    local ok, iter, state = pcall(lfs.dir, dir)
    if not ok then return end
    local subdirs = {}
    for name in iter, state do
        if name ~= "." and name ~= ".." and name:sub(1, 1) ~= "." then
            local rel = rel_dir == "" and name or (rel_dir .. "/" .. name)
            local a = lfs.attributes(base .. "/" .. rel)
            if a and a.mode == "directory" then subdirs[#subdirs + 1] = rel
            elseif a and a.mode == "file" and name:lower():match("%.md$") then
                if #out >= TaskNotes.MAX_FILES then return end
                out[#out + 1] = { rel = rel, sig = tostring(a.modification) .. ":" .. tostring(a.size) }
            end
        end
    end
    for _, s in ipairs(subdirs) do
        budget.dirs = budget.dirs + 1
        if budget.dirs > TaskNotes.MAX_DIRS then return end
        scan(base, s, out, budget)
    end
end

--- Todas as tarefas da pasta do TaskNotes (abertas e feitas), ou nil se a
--- pasta não existe no Kindle.
function TaskNotes.tasks(vault, cfg)
    -- 7.24: no bloqueio, só a última lista lida, sem olhar a pasta
    local Safe = require("repouso_safe")
    if Safe.locking then
        if cache.list and cache.vault == vault then return cache.list, cache.cfg end
        Safe.lockMiss("tarefas do TaskNotes")
        return nil
    end
    if cache.once and cache.once ~= true and cache.once == cache.list and cache.vault == vault then
        return cache.list, cache.cfg
    end
    cfg = cfg or TaskNotes.config(vault)
    local root = cfg.tasksFolder ~= "" and (vault .. "/" .. cfg.tasksFolder) or vault
    if lfs.attributes(root, "mode") ~= "directory" then cache.list = nil; return nil, cfg end
    if cache.vault ~= vault then cache = { files = {}, vault = vault, once = cache.once } end
    local files = {}
    scan(vault, cfg.tasksFolder, files, { dirs = 0 })
    local list, seen = {}, {}
    for _, f in ipairs(files) do
        seen[f.rel] = true
        local c = cache.files[f.rel]
        if not c or c.sig ~= f.sig then
            local fm = TaskNotes.frontmatter(readHead(vault .. "/" .. f.rel, TaskNotes.HEAD_BYTES))
            c = { sig = f.sig, fm = fm }
            cache.files[f.rel] = c
        end
        if c.fm and TaskNotes.isTask(c.fm, cfg) then list[#list + 1] = TaskNotes.task(c.fm, f.rel, cfg) end
    end
    for rel in pairs(cache.files) do if not seen[rel] then cache.files[rel] = nil end end
    cache.list, cache.cfg = list, cfg
    if cache.once then cache.once = list end
    return list, cfg
end

local PRIO = { highest = 0, high = 1, medium = 2, normal = 2, low = 3, lowest = 4, none = 5 }

--- O resumo de hoje: { today = { tarefas para hoje ou atrasadas }, overdue,
--- open (abertas, no total), undated, cfg } (ou nil sem a pasta).
function TaskNotes.summary(vault, now)
    if type(vault) ~= "string" or vault == "" then return nil end
    if not require("repouso_safe").locking and lfs.attributes(vault, "mode") ~= "directory" then return nil end
    local list, cfg = TaskNotes.tasks(vault)
    if not list then return nil end
    local today = os.date("%Y-%m-%d", now or os.time())
    local out = { today = {}, later = {}, undated_list = {}, overdue = 0, open = 0, undated = 0, cfg = cfg }
    for _, t in ipairs(list) do
        if not t.done and not t.archived then
            -- recorrente: a vez de hoje já foi feita?
            local done_today = false
            if t.recurring then
                for _, d in ipairs(t.instances) do if day(d) == today then done_today = true end end
            end
            if not done_today then
                out.open = out.open + 1
                local when = t.due or t.scheduled
                if t.due and t.scheduled then when = t.due < t.scheduled and t.due or t.scheduled end
                if when and when <= today then
                    t.when = when
                    t.late = (t.due and t.due < today) or (not t.due and when < today) or false
                    if t.late then out.overdue = out.overdue + 1 end
                    out.today[#out.today + 1] = t
                elseif not when then
                    out.undated = out.undated + 1
                    out.undated_list[#out.undated_list + 1] = t
                else
                    t.when = when
                    out.later[#out.later + 1] = t
                end
            end
        end
    end
    table.sort(out.later, function(a, b)
        if a.when ~= b.when then return a.when < b.when end
        return a.title:lower() < b.title:lower()
    end)
    table.sort(out.undated_list, function(a, b)
        local pa, pb = PRIO[a.priority or "none"] or 5, PRIO[b.priority or "none"] or 5
        if pa ~= pb then return pa < pb end
        return a.title:lower() < b.title:lower()
    end)
    table.sort(out.today, function(a, b)
        if a.late ~= b.late then return a.late end
        local pa, pb = PRIO[a.priority or "none"] or 5, PRIO[b.priority or "none"] or 5
        if pa ~= pb then return pa < pb end
        if a.when ~= b.when then return a.when < b.when end
        return a.title:lower() < b.title:lower()
    end)
    return out
end

--- A tarefa como as telas a mostram. `order`: a nota (para não repetir a mesma).
local function item(t, now)
    local due_text
    if t.when then
        local y, m, d = t.when:match("^(%d+)%-(%d+)%-(%d+)$")
        due_text = t.late and string.format("%s/%s", d, m)
            or (t.when == os.date("%Y-%m-%d", now or os.time()) and "hoje" or string.format("%s/%s", d, m))
        if y == nil then due_text = nil end
    end
    return { title = t.title, due_text = due_text, overdue = t.late or nil, tasknote = t, order = t.rel }
end

--- 7.24: as abertas com data: { { title, due = "AAAA-MM-DD", item } }.
function TaskNotes.dated(vault, now)
    local sum, out = TaskNotes.summary(vault, now), {}
    for _, list in ipairs(sum and { sum.today, sum.later } or {}) do
        for _, t in ipairs(list) do out[#out + 1] = { title = t.title, due = t.when, item = item(t, now) } end
    end
    return out
end

--- 7.0.3: a página Tarefas pelo TaskNotes: os grupos que ela já desenha
--- (Para hoje, Próximas datas e, por último, Sem data), cada item com a
--- tarefa (`tasknote`) para o toque. nil sem a pasta das tarefas.
function TaskNotes.pageSel(vault, now)
    -- 7.0.4: sem a pasta das tarefas no Kindle: a página vazia, com o aviso
    local sum = TaskNotes.summary(vault, now) or { today = {}, later = {}, undated_list = {}, missing = true }
    local sel = {
        focus = {},
        today = {},
        inbox = {},
        next = {},
        later = {},
        waiting = {},
        projects = {},
        source = "tasknotes",
        labels = { today = "PARA HOJE", later = "PRÓXIMAS DATAS", waiting = "SEM DATA" },
        missing = sum.missing,
        count_today = #sum.today,
    }
    for _, t in ipairs(sum.today) do
        sel.today[#sel.today + 1] = item(t, now)
    end
    for i, t in ipairs(sum.later) do
        if i <= TaskNotes.LIST_MAX then sel.later[#sel.later + 1] = item(t, now) end
    end
    for i, t in ipairs(sum.undated_list) do
        if i <= TaskNotes.LIST_MAX then sel.waiting[#sel.waiting + 1] = item(t, now) end
    end
    return sel
end

--- 7.0.3: uma tarefa nova, como o TaskNotes cria: o título no nome do
--- arquivo, na pasta das tarefas, com o status e a prioridade padrão e a
--- etiqueta (ou a propriedade) que a faz ser tarefa. Devolve rel ou nil, erro.
function TaskNotes.create(vault, title, now)
    title = tostring(title or ""):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if title == "" then return nil, "tarefa sem título" end
    local cfg = TaskNotes.config(vault)
    local data
    if cfg.found then
        local raw = readHead(vault .. "/" .. TaskNotes.CONFIG)
        local okh, Http = pcall(require, "repouso_http")
        data = okh and Http.decodeJSON and Http.decodeJSON(raw) or nil
        if type(data) ~= "table" then data = jsonDecode(raw or "") end
    end
    data = type(data) == "table" and data or {}
    local status = type(data.defaultTaskStatus) == "string" and data.defaultTaskStatus or "open"
    local priority = type(data.defaultTaskPriority) == "string" and data.defaultTaskPriority or "normal"
    -- o nome do arquivo: sem os caracteres que o Kindle (e o Obsidian) não aceitam
    local name = title:gsub('[:%*%?"<>|\\/#%^%[%]]', " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = "Tarefa" end
    if #name > 120 then name = name:sub(1, 120):gsub("[\192-\255][\128-\191]*$", "") end
    local folder = cfg.tasksFolder
    local function relOf(n) return (folder ~= "" and (folder .. "/") or "") .. n .. ".md" end
    local rel, i = relOf(name), 2
    while lfs.attributes(vault .. "/" .. rel, "mode") do
        rel = relOf(name .. " " .. i)
        i = i + 1
    end
    local F = cfg.fieldMapping
    local t = now or os.time()
    local z = os.date("%z", t)
    z = z:match("^[%+%-]%d%d%d%d$") and (z:sub(1, 3) .. ":" .. z:sub(4)) or ""
    local stamp = os.date("%Y-%m-%dT%H:%M:%S", t) .. z
    local lines = { "---" }
    -- o título só no cabeçalho se o nome do arquivo não o guarda inteiro
    if name ~= title or data.storeTitleInFilename == false then
        lines[#lines + 1] = F.title .. ': "' .. title:gsub('["\\]', "\\%0") .. '"'
    end
    lines[#lines + 1] = F.status .. ": " .. status
    lines[#lines + 1] = F.priority .. ": " .. priority
    lines[#lines + 1] = "dateCreated: " .. stamp
    lines[#lines + 1] = F.dateModified .. ": " .. stamp
    if cfg.taskIdentificationMethod == "property" and cfg.taskPropertyName ~= "" then
        lines[#lines + 1] = cfg.taskPropertyName
            .. ": "
            .. (cfg.taskPropertyValue ~= "" and cfg.taskPropertyValue or "true")
    else
        lines[#lines + 1] = "tags:"
        lines[#lines + 1] = "  - " .. cfg.taskTag
    end
    lines[#lines + 1] = "---"
    lines[#lines + 1] = ""
    local ok, err = require("repouso_vaultnotes").save(vault, rel, table.concat(lines, "\n"))
    if not ok then return nil, err end
    return rel
end

---------------------------------------------------------------------------
-- Feita
---------------------------------------------------------------------------

--- O texto da nota com a tarefa feita (status de feita e completedDate).
--- nil se a nota não tem cabeçalho, ou nil, "recorrente".
function TaskNotes.completedText(text, cfg, now)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text:sub(1, 4) ~= "---\n" then return nil end
    local stop = text:find("\n%-%-%-%s*\n", 4) or text:find("\n%-%-%-%s*$", 4)
    if not stop then return nil end
    local head, rest = text:sub(5, stop), text:sub(stop + 1)
    local F = cfg.fieldMapping
    local today = os.date("%Y-%m-%d", now or os.time())
    local fm = TaskNotes.frontmatter(text) or {}
    local function esc(k) return (k:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    local function setLine(h, key, value)
        local pat = "\n" .. esc(key) .. ":[^\n]*"
        local h2, n = ("\n" .. h):gsub(pat, ("\n" .. key .. ": " .. value):gsub("%%", "%%%%"), 1)
        if n > 0 then return h2:sub(2) end
        return h .. key .. ": " .. value .. "\n"
    end
    -- recorrente: o TaskNotes calcula a próxima vez pela regra de repetição;
    -- o Kindle não imita isso (marque no Obsidian)
    if fm[F.recurrence] ~= nil and fm[F.recurrence] ~= "" then return nil, "recorrente" end
    do
        head = setLine(head, F.status, cfg.done_value)
        head = setLine(head, F.completedDate, today)
    end
    if fm[F.dateModified] then
        -- como o TaskNotes grava: 2026-12-15T21:05:00-03:00
        local t = now or os.time()
        local z = os.date("%z", t)
        z = z:match("^[%+%-]%d%d%d%d$") and (z:sub(1, 3) .. ":" .. z:sub(4)) or ""
        head = setLine(head, F.dateModified, os.date("%Y-%m-%dT%H:%M:%S", t) .. z)
    end
    return "---\n" .. head .. rest
end

--- Marca a tarefa como feita na cópia do cofre (inteiro ou nada). Devolve
--- true e (7.22) a função que desfaz, se a nota não mudou depois.
function TaskNotes.complete(vault, rel, now)
    local cfg = TaskNotes.config(vault)
    local path = vault .. "/" .. rel
    local text = readHead(path)
    if not text then return nil, "nota não encontrada" end
    local new, why = TaskNotes.completedText(text, cfg, now)
    if why == "recorrente" then return nil, "tarefa recorrente: marque no Obsidian (ele calcula a próxima vez)" end
    if not new then return nil, "a nota não tem o cabeçalho de uma tarefa" end
    if new == text then return true end
    local ok, err = require("repouso_vaultnotes").save(vault, rel, new)
    if not ok then return nil, err end
    noteChanged(rel, true)
    return true, function()
        if readHead(path) ~= new then return nil, "a nota mudou depois" end
        local oku, eu = require("repouso_vaultnotes").save(vault, rel, text)
        noteChanged(rel, not oku)
        return oku, eu
    end
end

return TaskNotes
