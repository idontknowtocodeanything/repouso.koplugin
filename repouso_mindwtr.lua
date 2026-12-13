--[[--
Tarefas do Mindwtr (app de GTD), lidas da sincronização WebDAV. Escritas:
marcar como feita (Mindwtr.complete), adiar para amanhã (Mindwtr.postpone)
e nova tarefa na Caixa de entrada (Mindwtr.add). Só os campos dessa tarefa
mudam no texto do data.json; o resto do arquivo fica igual, byte a byte.

O Mindwtr guarda tudo em `data.json` na pasta WebDAV configurada nele
(`<pasta>/data.json`). Com a criptografia da sincronização ligada o arquivo
vira `data.enc.json`, que o Kindle não consegue ler.

Para a tela de descanso não processar JSON na hora de bloquear, o download
já reduz o arquivo a uma lista pequena (título, situação, datas, foco e
projeto), gravada de forma atômica em `.cache/mindwtr.txt`.
]]

local T
do
    local ok, I18n = pcall(require, "repouso_i18n")
    T = ok and type(I18n) == "table" and I18n.T or function(x) return x end
end
local HttpClient = require("repouso_http")
local Ics = require("repouso_icsparser")

local Mindwtr = {}

local ACTIVE = { inbox = true, next = true, waiting = true, someday = true }
local CACHE_HEADER = "mindwtr1"

--- Endereço do data.json a partir do que o usuário digitou (igual ao Mindwtr):
--- uma pasta ganha "/data.json"; um endereço terminado em .json fica como está.
function Mindwtr.dataUrl(raw)
    raw = tostring(raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if raw == "" then return nil end
    local path, suffix = raw:match("^([^?#]*)(.*)$")
    path = path:gsub("/+$", "")
    if not path:lower():match("%.json$") then path = path .. "/data.json" end
    return path .. suffix
end

--- data.json → data.enc.json (para reconhecer a criptografia ligada).
function Mindwtr.encryptedUrl(data_url)
    return (data_url:gsub("%.json([?#]?.*)$", ".enc.json%1"))
end

--- Data ISO do Mindwtr → epoch local e se tem hora.
--- "2026-12-12" | "2026-12-12T14:00[:00[.000]]" | ...Z | ...-03:00
function Mindwtr.parseDate(s)
    if type(s) ~= "string" then return nil end
    local y, m, d, rest = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
    if not y then return nil end
    local H, M, S, tail = rest:match("^[T ](%d%d):(%d%d):?(%d?%d?)(.*)$")
    if not H then
        local dt = Ics.parseDateTime(y .. m .. d)
        return dt and dt.time, false
    end
    if S == "" then S = "00" end
    tail = tail:gsub("^%.%d+", "")
    local base = y .. m .. d .. "T" .. H .. M .. string.format("%02d", tonumber(S) or 0)
    if tail == "Z" or tail == "z" then
        local dt = Ics.parseDateTime(base .. "Z")
        return dt and dt.time, true
    end
    local sign, oh, om = tail:match("^([%+%-])(%d%d):?(%d%d)$")
    if sign then
        local dt = Ics.parseDateTime(base .. "Z")
        if not dt then return nil end
        local off = (tonumber(oh) * 3600 + tonumber(om) * 60) * (sign == "+" and 1 or -1)
        return dt.time - off, true
    end
    local dt = Ics.parseDateTime(base) -- hora local ("flutuante")
    return dt and dt.time, true
end

local function clean(s)
    return (tostring(s or ""):gsub("[\t\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

local DESC_MAX, CHECK_MAX = 4000, 60

--- Corta um texto UTF-8 sem partir um caractere no meio.
local function cutUtf8(s, max)
    if #s <= max then return s end
    s = s:sub(1, max)
    -- tira um caractere multibyte incompleto no fim
    local i = #s
    while i > 0 and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
    if i > 0 and s:byte(i) >= 0xC0 then
        local need = s:byte(i) >= 0xF0 and 4 or (s:byte(i) >= 0xE0 and 3 or 2)
        if #s - i + 1 < need then s = s:sub(1, i - 1) end
    end
    return s .. "…"
end

local function strList(v)
    local out = {}
    if type(v) == "table" then
        for _, x in ipairs(v) do if type(x) == "string" and clean(x) ~= "" then table.insert(out, clean(x)) end end
    end
    return out
end

--- Detalhes de uma tarefa (para a janela de detalhes; não vão para a tela de descanso).
function Mindwtr.taskDetails(t)
    local d = {}
    if type(t.description) == "string" then
        local desc = t.description:gsub("\r\n?", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
        if desc ~= "" then d.description = cutUtf8(desc, DESC_MAX) end
    end
    if type(t.checklist) == "table" then
        local list = {}
        for _, c in ipairs(t.checklist) do
            if #list >= CHECK_MAX then break end
            if type(c) == "table" and type(c.title) == "string" and clean(c.title) ~= "" then
                table.insert(list, { done = c.isCompleted == true, title = clean(c.title) })
            end
        end
        if #list > 0 then d.checklist = list end
    end
    local ctx, tags = strList(t.contexts), strList(t.tags)
    if #ctx > 0 then d.contexts = table.concat(ctx, " ") end
    if #tags > 0 then d.tags = table.concat(tags, " ") end
    for key, field in pairs({ location = "location", priority = "priority", energy = "energyLevel",
        estimate = "timeEstimate", assigned = "assignedTo" }) do
        if type(t[field]) == "string" and clean(t[field]) ~= "" then d[key] = clean(t[field]) end
    end
    local rec = t.recurrence
    if type(rec) == "table" then rec = rec.rule end
    if type(rec) == "string" and rec ~= "" then d.recurrence = rec end
    return next(d) and d or nil
end

--- Reduz o AppData do Mindwtr às tarefas ativas. Devolve lista ou nil, erro.
function Mindwtr.reduce(data)
    if type(data) ~= "table" or type(data.tasks) ~= "table" then
        return nil, "o arquivo não parece ser do Mindwtr (sem lista de tarefas)"
    end
    local projects = {}
    for _, p in ipairs(type(data.projects) == "table" and data.projects or {}) do
        if type(p) == "table" and p.id and not p.deletedAt then projects[p.id] = clean(p.title) end
    end
    local out = {}
    for _, t in ipairs(data.tasks) do
        if type(t) == "table" and type(t.title) == "string" and ACTIVE[t.status]
            and not t.deletedAt and not t.purgedAt and not t.completedAt
            and not t.cancelledAt and not t.archivedAt then
            table.insert(out, {
                details = Mindwtr.taskDetails(t),
                -- identificação para marcar como feita (não aparece na tela)
                id = (type(t.id) == "string" and t.id ~= "" and not t.id:find("[\t\n]")) and t.id or nil,
                title = clean(t.title),
                status = t.status,
                focused = t.isFocusedToday == true,
                due = type(t.dueDate) == "string" and t.dueDate or "",
                start = type(t.startTime) == "string" and t.startTime or "",
                project = t.projectId and projects[t.projectId] or "",
            })
        end
    end
    return out
end

function Mindwtr.cachePath(dir) return dir .. "/.cache/mindwtr.txt" end
function Mindwtr.projectsPath(dir) return dir .. "/.cache/mindwtr-projetos.txt" end

local DONE = { done = true, completed = true }

--- Progresso de cada projeto ativo: { title, done, total, open } em ordem de nome.
--- Conta as tarefas concluídas (não as apagadas, canceladas nem arquivadas sem conclusão).
function Mindwtr.projectStats(data)
    if type(data) ~= "table" or type(data.projects) ~= "table" then return {} end
    local by_id, list = {}, {}
    for _, p in ipairs(data.projects) do
        if type(p) == "table" and p.id and type(p.title) == "string" and not p.deletedAt
            and not p.completedAt and p.status ~= "archived" and p.status ~= "completed" then
            local due = p.dueDate or p.deadline or p.targetDate
            due = type(due) == "string" and due:match("^(%d%d%d%d%-%d%d%-%d%d)") or nil
            local e = { title = clean(p.title), done = 0, total = 0, open = 0, due = due }
            if e.title ~= "" then by_id[p.id] = e; list[#list + 1] = e end
        end
    end
    for _, t in ipairs(type(data.tasks) == "table" and data.tasks or {}) do
        local e = type(t) == "table" and t.projectId and by_id[t.projectId]
        if e and not t.deletedAt and not t.purgedAt and not t.cancelledAt then
            if t.completedAt or DONE[t.status] then
                e.done, e.total = e.done + 1, e.total + 1
            elseif ACTIVE[t.status] and not t.archivedAt then
                e.open, e.total = e.open + 1, e.total + 1
                for _, cx in ipairs(strList(t.contexts)) do
                    cx = cx:gsub("[\t,:]", " ")
                    e.contexts = e.contexts or {}
                    e.contexts[cx] = (e.contexts[cx] or 0) + 1
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.title:lower() < b.title:lower() end)
    return list
end

--- Contextos de um projeto em ordem (mais tarefas primeiro): { {name, n}, ... }.
function Mindwtr.contextList(contexts)
    local out = {}
    for name, n in pairs(contexts or {}) do out[#out + 1] = { name = name, n = n } end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return out
end

local function contextsField(c)
    local parts = {}
    for _, x in ipairs(Mindwtr.contextList(c)) do
        if #parts >= 12 then break end
        parts[#parts + 1] = x.name .. ":" .. x.n
    end
    return #parts > 0 and table.concat(parts, ",") or "-"
end

local function parseContexts(field)
    if not field or field == "-" then return nil end
    local c
    for name, n in field:gmatch("([^,:]+):(%d+)") do
        c = c or {}
        c[name] = tonumber(n)
    end
    return c
end

function Mindwtr.serializeProjects(list)
    local lines = { "mindwtrp3" }
    for _, e in ipairs(list or {}) do
        lines[#lines + 1] = string.format("%d\t%d\t%d\t%s\t%s\t%s", e.done, e.total, e.open,
            type(e.due) == "string" and e.due:match("^%d%d%d%d%-%d%d%-%d%d$") or "-", contextsField(e.contexts), clean(e.title))
    end
    return table.concat(lines, "\n") .. "\n"
end

function Mindwtr.parseProjects(text)
    if type(text) ~= "string" then return {} end
    local out = {}
    if text:match("^mindwtrp3\n") then
        for d, t, o, due, cx, title in text:gmatch("\n(%d+)\t(%d+)\t(%d+)\t([%d%-]+)\t([^\t\n]*)\t([^\n]+)") do
            out[#out + 1] = { done = tonumber(d), total = tonumber(t), open = tonumber(o), title = title,
                due = due:match("^%d%d%d%d%-%d%d%-%d%d$"), contexts = parseContexts(cx) }
        end
    elseif text:match("^mindwtrp2\n") then
        for d, t, o, due, title in text:gmatch("\n(%d+)\t(%d+)\t(%d+)\t([%d%-]+)\t([^\n]+)") do
            out[#out + 1] = { done = tonumber(d), total = tonumber(t), open = tonumber(o), title = title,
                due = due:match("^%d%d%d%d%-%d%d%-%d%d$") }
        end
    elseif text:match("^mindwtrp1\n") then
        for d, t, o, title in text:gmatch("\n(%d+)\t(%d+)\t(%d+)\t([^\n]+)") do
            out[#out + 1] = { done = tonumber(d), total = tonumber(t), open = tonumber(o), title = title }
        end
    end
    return out
end

--- Prazo de um projeto ("AAAA-MM-DD"): texto e se está atrasado.
function Mindwtr.deadlineText(due, now)
    local t = Mindwtr.parseDate(due)
    if not t then return nil end
    local n = os.date("*t", now or os.time())
    local today = os.time{ year = n.year, month = n.month, day = n.day, hour = 12 }
    local d = os.date("*t", t)
    local days = math.floor((os.time{ year = d.year, month = d.month, day = d.day, hour = 12 } - today) / 86400 + 0.5)
    if days < 0 then
        return days == -1 and "prazo venceu ontem" or string.format("atrasado há %d dias", -days), true
    elseif days == 0 then return "vence hoje", true
    elseif days == 1 then return "vence amanhã", false
    end
    return string.format("faltam %d dias", days), false
end

function Mindwtr.loadProjects(dir)
    local f = io.open(Mindwtr.projectsPath(dir), "rb")
    if not f then return {} end
    local text = f:read("*a"); f:close()
    return Mindwtr.parseProjects(text)
end

--- Serializa a lista reduzida (uma tarefa por linha, campos separados por TAB).
function Mindwtr.serialize(tasks, fetched_at)
    local lines = { CACHE_HEADER .. "\t" .. tostring(math.floor(fetched_at or os.time())) }
    for _, t in ipairs(tasks) do
        table.insert(lines, table.concat({ t.focused and "1" or "0", t.status, clean(t.due), clean(t.start),
            clean(t.project), clean(t.title) }, "\t"))
    end
    return table.concat(lines, "\n") .. "\n"
end

function Mindwtr.deserialize(text)
    if type(text) ~= "string" then return nil end
    local head, fetched = text:match("^([^\t\n]*)\t(%d+)\n")
    if head ~= CACHE_HEADER then return nil end
    local tasks = {}
    local first = true
    for line in text:gmatch("[^\n]+") do
        if first then first = false
        else
            local f, st, due, start, proj, title = line:match("^([01])\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            if f and title ~= "" then
                table.insert(tasks, { focused = f == "1", status = st, due = due, start = start,
                    project = proj, title = title })
            end
        end
    end
    return tasks, tonumber(fetched)
end

-- Detalhes: arquivo à parte (.cache/mindwtr-detalhes.txt), lido só ao tocar
-- numa tarefa. Linhas "<nº da tarefa>\t<campo>\t<valor>", valor escapado.
local DETAILS_HEADER = "mindwtrd1"

function Mindwtr.detailsPath(dir) return dir .. "/.cache/mindwtr-detalhes.txt" end

local function esc(v)
    return (tostring(v):gsub("\\", "\\\\"):gsub("\n", "\\n"):gsub("\t", "\\t"):gsub("\r", ""))
end
local UNESC = { n = "\n", t = "\t", ["\\"] = "\\" }
local function unesc(v)
    return (v:gsub("\\(.)", function(ch) return UNESC[ch] or ch end))
end

function Mindwtr.serializeDetails(tasks, fetched_at)
    local lines = { DETAILS_HEADER .. "\t" .. tostring(math.floor(fetched_at or os.time())) }
    for i, t in ipairs(tasks) do
        if t.id then table.insert(lines, i .. "\tid\t" .. esc(t.id)) end
        local d = t.details
        if d then
            for _, key in ipairs({ "description", "contexts", "tags", "location", "priority", "energy",
                "estimate", "assigned", "recurrence" }) do
                if d[key] then table.insert(lines, i .. "\t" .. key .. "\t" .. esc(d[key])) end
            end
            for _, c in ipairs(d.checklist or {}) do
                table.insert(lines, i .. "\tcheck\t" .. (c.done and "1" or "0") .. esc(c.title))
            end
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

--- Detalhes da tarefa nº `index` (ordem do cache), ou nil.
--- `fetched` (opcional) garante que o arquivo é do mesmo download da lista.
function Mindwtr.parseDetails(text, index, fetched)
    if type(text) ~= "string" then return nil end
    local head, stamp = text:match("^([^\t\n]*)\t(%d+)\n")
    if head ~= DETAILS_HEADER then return nil end
    if fetched and tonumber(stamp) ~= tonumber(fetched) then return nil end
    local want = tostring(index) .. "\t"
    local d
    for line in text:gmatch("[^\n]+") do
        if line:sub(1, #want) == want then
            local key, val = line:match("^%d+\t([%w]+)\t(.*)$")
            if key then
                d = d or {}
                if key == "check" then
                    d.checklist = d.checklist or {}
                    table.insert(d.checklist, { done = val:sub(1, 1) == "1", title = unesc(val:sub(2)) })
                else
                    d[key] = unesc(val)
                end
            end
        end
    end
    return d
end

function Mindwtr.loadDetails(dir, index, fetched)
    local f = io.open(Mindwtr.detailsPath(dir), "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    return Mindwtr.parseDetails(text, index, fetched)
end

-- a linha da lista é montada a cada minuto: lê o arquivo de detalhes só
-- quando muda o download ou a tarefa
local list_memo = {}

local PRIORITY_RANK = { urgent = 4, high = 3, medium = 2, low = 1 }

--- Lista (checklist) para a tela. Entre as tarefas em foco (ou, sem lista
--- nelas, as para hoje), só as com itens pendentes; vale o prazo mais
--- próximo, depois a prioridade do Mindwtr, depois a ordem do Mindwtr.
--- Uma lista: "Lista 2 de 5: Leite · Pão"; mais de uma:
--- "Mercado 2/5 (+1 lista): Leite · Pão". Ou nil.
function Mindwtr.checklistLine(dir, sel, fetched)
    if not sel then return nil end
    local orders = {}
    for _, group in ipairs({ sel.focus or {}, sel.today or {} }) do
        for _, it in ipairs(group) do if it.order then orders[#orders + 1] = it.order end end
    end
    if #orders == 0 then return nil end
    local key = tostring(fetched) .. ":" .. tostring(dir) .. ":" .. table.concat(orders, ",")
    if list_memo.key == key then return list_memo.line, list_memo.item end
    local f = io.open(Mindwtr.detailsPath(dir), "rb")
    local text = f and f:read("*a")
    if f then f:close() end
    local function candidates(group)
        local out = {}
        for _, it in ipairs(group or {}) do
            local d = text and it.order and Mindwtr.parseDetails(text, it.order, fetched)
            local cl = d and d.checklist
            if cl and #cl > 0 then
                local pending, done = {}, 0
                for _, c in ipairs(cl) do
                    if c.done then done = done + 1 elseif #pending < 8 then pending[#pending + 1] = c.title end
                end
                if #pending > 0 then
                    out[#out + 1] = { it = it, pending = pending, done = done, total = #cl,
                        rank = PRIORITY_RANK[d.priority] or 0 }
                end
            end
        end
        table.sort(out, function(a, b)
            local da, db = a.it.due, b.it.due
            if (da ~= nil) ~= (db ~= nil) then return da ~= nil end
            if da and db and da ~= db then return da < db end
            if a.rank ~= b.rank then return a.rank > b.rank end
            return a.it.order < b.it.order
        end)
        return out
    end
    local list = candidates(sel.focus)
    if #list == 0 then list = candidates(sel.today) end
    local line
    local top = list[1]
    if top then
        local items = table.concat(top.pending, " · ")
        if #list == 1 then
            line = string.format("Lista %d de %d: %s", top.done, top.total, items)
        else
            local title = tostring(top.it.title or "")
            if #title > 28 then title = title:sub(1, 26):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "") .. "…" end
            -- o "+N" vem antes dos itens: uma linha longa é cortada no fim
            line = string.format("%s %d/%d (+%d %s): %s", title, top.done, top.total,
                #list - 1, #list == 2 and "lista" or "listas", items)
        end
    end
    list_memo.key, list_memo.line, list_memo.item = key, line, top and top.it or nil
    return line, list_memo.item
end

local memo = { path = nil, mtime = nil, tasks = nil, fetched = nil }
function Mindwtr.invalidate() memo.path = nil end

--- Lista em cache (sem rede), com memória pela data do arquivo.
function Mindwtr.load(dir)
    local path = Mindwtr.cachePath(dir)
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok then ok, lfs = pcall(require, "lfs") end
    local mtime = ok and lfs.attributes(path, "modification") or nil
    if not mtime then return nil end
    if memo.path == path and memo.mtime == mtime then return memo.tasks, memo.fetched end
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    local tasks, fetched = Mindwtr.deserialize(text)
    memo.path, memo.mtime, memo.tasks, memo.fetched = path, mtime, tasks, fetched
    return tasks, fetched
end

--- Baixa o data.json do WebDAV e grava a lista reduzida. true ou nil, erro.
function Mindwtr.fetch(dir, raw_url, user, pass, http)
    http = http or HttpClient
    local url = Mindwtr.dataUrl(raw_url)
    if not url then return nil, "endereço WebDAV não definido" end
    local headers = (user and user ~= "") and HttpClient.basicAuth(user, pass) or nil
    local text, err, code = http.get(url, "application/json", 0, headers, Mindwtr.GET_TIMEOUT)
    if not text then
        if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
        if code == 404 then
            local enc = http.get(Mindwtr.encryptedUrl(url), "*/*", 0, headers)
            if enc then
                return nil, "a sincronização do Mindwtr está criptografada (data.enc.json): o Kindle não consegue ler. Desligue a criptografia da sincronização no Mindwtr para usar aqui."
            end
            return nil, "data.json não encontrado nesse endereço (confira a pasta WebDAV do Mindwtr)"
        end
        return nil, tostring(err)
    end
    local data = HttpClient.decodeJSON(text)
    if type(data) ~= "table" then return nil, "resposta não é JSON (o endereço é a pasta do Mindwtr?)" end
    local tasks, rerr = Mindwtr.reduce(data)
    if not tasks then return nil, rerr end
    return Mindwtr.store(dir, data, tasks)
end

--- Grava os caches a partir do AppData já decodificado. true, nº ou nil, erro.
function Mindwtr.store(dir, data, tasks)
    if not tasks then
        local rerr
        tasks, rerr = Mindwtr.reduce(data)
        if not tasks then return nil, rerr end
    end
    local Safe = require("repouso_safe")
    local cache_dir = dir .. "/.cache"
    pcall(function()
        local okl, lfs = pcall(require, "libs/libkoreader-lfs")
        if not okl then okl, lfs = pcall(require, "lfs") end
        if okl and lfs.attributes(cache_dir, "mode") ~= "directory" then lfs.mkdir(cache_dir) end
    end)
    local stamp = os.time()
    -- detalhes primeiro: a lista só muda depois que os detalhes do mesmo download estão gravados
    Safe.writeFile(Mindwtr.detailsPath(dir), Mindwtr.serializeDetails(tasks, stamp))
    pcall(function() Safe.writeFile(Mindwtr.projectsPath(dir), Mindwtr.serializeProjects(Mindwtr.projectStats(data))) end)
    if not Safe.writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize(tasks, stamp)) then
        return nil, "não foi possível gravar o cache das tarefas"
    end
    Mindwtr.invalidate()
    return true, #tasks
end

local function startOfDay(now)
    local t = os.date("*t", now)
    return os.time{ year = t.year, month = t.month, day = t.day, hour = 0 }
end

--- Tarefa no formato das janelas (o mesmo de select): título, prazo, atraso...
function Mindwtr.item(t, i, now)
    local due, due_time = Mindwtr.parseDate(t.due)
    return { title = t.title, project = t.project, status = t.status, due = due, due_raw = t.due,
        due_has_time = due_time, overdue = due and due < startOfDay(now or os.time()) or false, order = i,
        focused = t.focused, start = t.start }
end

--- Para a página Tarefas: além de foco/hoje/próximas, as tarefas com prazo
--- depois de hoje (por data) e as que aguardam alguém.
function Mindwtr.selectMore(tasks, sel, now)
    now = now or os.time()
    local eod = startOfDay(now) + 86400 - 1
    sel.later, sel.waiting = {}, {}
    for i, t in ipairs(tasks or {}) do
        local start = Mindwtr.parseDate(t.start)
        if not (start and start > eod) and not t.focused and t.status ~= "next" then
            local item = Mindwtr.item(t, i, now)
            if t.status == "waiting" then table.insert(sel.waiting, item)
            elseif item.due and item.due > eod then table.insert(sel.later, item) end
        end
    end
    table.sort(sel.later, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.order < b.order end)
    return sel
end

--- Separa as tarefas para hoje, no espírito da tela Foco do Mindwtr:
--- foco (estrela), para hoje (vence hoje ou atrasada) e próximas ações.
--- Tarefas com início no futuro (depois de hoje) ficam de fora.
function Mindwtr.select(tasks, now)
    now = now or os.time()
    local sod = startOfDay(now)
    local eod = sod + 86400 - 1
    local res = { focus = {}, today = {}, next = {} }
    for i, t in ipairs(tasks or {}) do
        local start = Mindwtr.parseDate(t.start)
        if not (start and start > eod) then
            local item = Mindwtr.item(t, i, now)
            local due = item.due
            if t.focused then table.insert(res.focus, item)
            elseif due and due <= eod then table.insert(res.today, item)
            elseif t.status == "next" then table.insert(res.next, item) end
        end
    end
    table.sort(res.today, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.order < b.order end)
    res.count_today = #res.focus + #res.today
    return res
end

--- Tarefas ativas de um projeto, no formato de Mindwtr.select (foco e
--- prazos primeiro, depois a ordem do Mindwtr).
function Mindwtr.projectTasks(tasks, project, now)
    now = now or os.time()
    local out = {}
    for i, t in ipairs(tasks or {}) do
        if t.project == project then
            local it = Mindwtr.item(t, i, now)
            it.project = ""
            out[#out + 1] = it
        end
    end
    table.sort(out, function(a, b)
        if (a.focused and true or false) ~= (b.focused and true or false) then return a.focused and true or false end
        if (a.due ~= nil) ~= (b.due ~= nil) then return a.due ~= nil end
        if a.due and b.due and a.due ~= b.due then return a.due < b.due end
        return a.order < b.order
    end)
    return out
end

--- Tarefas com prazo entre `from` e `to`, no formato de evento da agenda
--- (calendar = "Tarefa"). Atrasadas ficam de fora: já aparecem nas tarefas.
function Mindwtr.dueEvents(tasks, from, to, now)
    now = now or os.time()
    local sod = startOfDay(now)
    local out = {}
    for i, t in ipairs(tasks or {}) do
        local due, has_time = Mindwtr.parseDate(t.due)
        if due and due >= sod and due >= startOfDay(from) and due <= to then
            -- `task`: para abrir os detalhes da tarefa ao tocar na agenda
            local ev = { summary = t.title, calendar = "Tarefa", is_task = true, task = Mindwtr.item(t, i, now) }
            if has_time then
                ev.start, ev.finish, ev.all_day = due, due, false
            else
                local d0 = startOfDay(due)
                ev.start, ev.finish, ev.all_day = d0, d0 + 86400, true
            end
            table.insert(out, ev)
        end
    end
    return out
end

-- letras acentuadas (UTF-8) → sem acento, para comparar títulos
local FOLD = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a",
    ["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a",
    ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i",
    ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
    ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u",
    ["ç"] = "c", ["Ç"] = "c", ["ñ"] = "n", ["Ñ"] = "n",
}

--- Título comparável: minúsculo, sem acento, sem símbolos nas pontas
--- (☐, ✓, -, [ ]...) e com espaços simples.
function Mindwtr.normTitle(t)
    t = tostring(t or ""):gsub("[\xC3][\x80-\xBF]", FOLD):lower()
    t = t:gsub("%s+", " ")
    t = t:gsub("^[^%w]+", ""):gsub("[^%w]+$", "")
    return t
end

--- Chaves "dia|título" das tarefas com prazo (qualquer data).
function Mindwtr.dueKeys(tasks)
    local keys, n = {}, 0
    for _, t in ipairs(tasks or {}) do
        local due = Mindwtr.parseDate(t.due)
        local title = due and Mindwtr.normTitle(t.title)
        if title and title ~= "" then
            keys[os.date("%Y%m%d", due) .. "|" .. title] = true
            n = n + 1
        end
    end
    return keys, n
end

--- Tira do calendário os eventos que são tarefas do Mindwtr (mesmo título no
--- mesmo dia): o Mindwtr sincroniza as tarefas com o Google Agenda, e a
--- versão que vale é a do Mindwtr (com prazo, projeto e detalhes).
function Mindwtr.dropSynced(events, tasks)
    if not events or #events == 0 then return events end
    local keys, n = Mindwtr.dueKeys(tasks)
    if n == 0 then return events end
    local out = {}
    for _, e in ipairs(events) do
        local synced = not e.is_task and e.start
            and keys[os.date("%Y%m%d", e.start) .. "|" .. Mindwtr.normTitle(e.summary)]
        if not synced then out[#out + 1] = e end
    end
    return out
end

--- Junta eventos e tarefas em ordem (no mesmo dia, "dia todo" primeiro).
function Mindwtr.mergeEvents(events, extra)
    if not extra or #extra == 0 then return events end
    local all = {}
    for _, e in ipairs(events or {}) do all[#all + 1] = e end
    for _, e in ipairs(extra) do all[#all + 1] = e end
    local function key(e)
        return e.all_day and startOfDay(e.start) or e.start
    end
    for i, e in ipairs(all) do e._order = i end
    table.sort(all, function(a, b)
        local ka, kb = key(a), key(b)
        if ka ~= kb then return ka < kb end
        if (a.all_day and true or false) ~= (b.all_day and true or false) then return a.all_day and true or false end
        return a._order < b._order
    end)
    for _, e in ipairs(all) do e._order = nil end
    return all
end

--- "atrasada · 10-12" | "hoje 14:00" | "hoje" | "15-12"
function Mindwtr.dueLabel(item, now)
    if not item.due then return nil end
    local sod = startOfDay(now or os.time())
    if item.due < sod then return T("atrasada · ") .. os.date("%d-%m", item.due) end
    if item.due < sod + 86400 then
        return item.due_has_time and (T("hoje ") .. os.date("%H:%M", item.due)) or T("hoje")
    end
    return os.date("%d-%m", item.due)
end

--- Trecho para o resumo de hoje: "2 tarefas para hoje" (ou nil).
--- "3 tarefas para hoje" ou "3 tarefas para hoje · 1 atrasada"; o segundo
--- valor é o número de atrasadas (a tela destaca em negrito).
function Mindwtr.todayText(sel)
    local n = sel and sel.count_today or 0
    if n <= 0 then return nil end
    local late = 0
    for _, group in ipairs({ sel.focus or {}, sel.today or {} }) do
        for _, it in ipairs(group) do if it.overdue then late = late + 1 end end
    end
    local txt = n == 1 and T("1 tarefa para hoje") or string.format(T("%d tarefas para hoje"), n)
    if late > 0 then txt = txt .. (late == 1 and T(" · 1 atrasada") or string.format(T(" · %d atrasadas"), late)) end
    return txt, late
end

-- ---------------------------------------------------------------------------
-- Servidores do "Armazenamento em nuvem" do KOReader (plugin cloudstorage).
-- Só LEITURA de koreader/settings/cloudstorage.lua: o Repouso guarda apenas o
-- nome e o endereço do servidor escolhido, nunca uma cópia da senha.
-- ---------------------------------------------------------------------------

local function trimSlashes(s)
    return (tostring(s or ""):gsub("^/+", ""):gsub("/+$", ""))
end

local function urlDecode(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }
local function xmlUnescape(s)
    return (s:gsub("&(#?)(%w+);", function(num, name)
        if num == "#" then
            local n = tonumber(name) or tonumber(name:match("^x(%x+)$") or "", 16)
            return (n and n < 128) and string.char(n) or nil
        end
        return ENTITIES[name]
    end))
end

--- "/Minha pasta/mindwtr" → "/Minha%20pasta/mindwtr" (as barras ficam).
function Mindwtr.encodePath(p)
    return (tostring(p or ""):gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end))
end

--- Caminho de pasta normalizado: "/" ou "/a/b".
function Mindwtr.normFolder(p)
    local t = trimSlashes(p)
    return t == "" and "/" or ("/" .. t)
end

--- Endereço do servidor + pasta → URL da pasta (terminada em "/").
function Mindwtr.joinUrl(address, folder)
    local base = tostring(address or ""):gsub("/+$", "")
    local p = trimSlashes(folder)
    if p == "" then return base .. "/" end
    return base .. "/" .. Mindwtr.encodePath(p) .. "/"
end

function Mindwtr.cloudSettingsPath()
    local ok, DataStorage = pcall(require, "datastorage")
    if not ok or not DataStorage then return nil end
    return DataStorage:getSettingsDir() .. "/cloudstorage.lua"
end

--- Servidores WebDAV cadastrados no Armazenamento em nuvem (lista vazia se
--- não houver nenhum, se o arquivo faltar ou não puder ser lido).
function Mindwtr.cloudServers(path)
    path = path or Mindwtr.cloudSettingsPath()
    if not path then return {} end
    local f = io.open(path, "rb")
    if not f then return {} end
    f:close()
    local ok, list = pcall(function()
        return require("luasettings"):open(path):readSetting("cs_servers")
    end)
    local out = {}
    if not ok or type(list) ~= "table" then return out end
    for _, srv in ipairs(list) do
        if type(srv) == "table" and srv.type == "webdav" and type(srv.address) == "string"
            and srv.address:match("^https?://") then
            table.insert(out, {
                name = (type(srv.name) == "string" and srv.name ~= "") and srv.name or srv.address,
                address = srv.address,
                username = type(srv.username) == "string" and srv.username or nil,
                password = type(srv.password) == "string" and srv.password or nil,
                folder = Mindwtr.normFolder(type(srv.url) == "string" and srv.url or ""),
            })
        end
    end
    return out
end

--- Acha o servidor guardado ({name, address}): mesmo nome e endereço; senão,
--- só o endereço (o nome pode ter sido trocado no KOReader).
function Mindwtr.findCloud(ref, servers)
    if type(ref) ~= "table" then return nil end
    for _, s in ipairs(servers or {}) do
        if s.name == ref.name and s.address == ref.address then return s end
    end
    for _, s in ipairs(servers or {}) do
        if s.address == ref.address then return s end
    end
    return nil
end

--- Resposta do PROPFIND → subpastas (ordenadas), se há data.json e data.enc.json.
function Mindwtr.parsePropfind(xml, request_url)
    local req_path = trimSlashes(urlDecode(tostring(request_url or ""):match("^%a+://[^/]*(.*)$") or ""))
    local folders, has_data, has_enc, seen = {}, false, false, {}
    for item in tostring(xml or ""):gmatch("<[%w:]*response[%s>].-</[%w:]*response>") do
        local href = item:match("<[%w:]*href[^>]*>%s*(.-)%s*</[%w:]*href>")
        if href then
            href = urlDecode(xmlUnescape(href))
            local path = trimSlashes(href:match("^%a+://[^/]*(.*)$") or href)
            local name = path:match("([^/]+)$") or ""
            local is_dir = item:find("<[%w:]*collection%s*/>") or item:find("<[%w:]*collection>%s*</[%w:]*collection>")
            if is_dir then
                if path ~= req_path and name ~= "" and not seen[name] then
                    seen[name] = true
                    table.insert(folders, name)
                end
            elseif name == "data.json" then has_data = true
            elseif name == "data.enc.json" then has_enc = true end
        end
    end
    table.sort(folders, function(a, b) return a:lower() < b:lower() end)
    return folders, has_data, has_enc
end

local PROPFIND_BODY = '<?xml version="1.0" encoding="utf-8"?>'
    .. '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>'

--- Lista uma pasta do servidor WebDAV. folders, has_data, has_enc ou nil, erro.
function Mindwtr.listFolder(address, user, pass, folder, http)
    http = http or HttpClient
    local url = Mindwtr.joinUrl(address, folder)
    local headers = { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
    if user and user ~= "" then headers.Authorization = HttpClient.basicAuth(user, pass).Authorization end
    local text, err, code = http.request(url, { method = "PROPFIND", accept = "application/xml", headers = headers, body = PROPFIND_BODY })
    if not text then
        if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
        if code == 404 then return nil, "pasta não encontrada no servidor" end
        return nil, tostring(err)
    end
    return Mindwtr.parsePropfind(text, url)
end

---------------------------------------------------------------------------
-- Marcar como feita. O Mindwtr resolve conflitos de sincronização pela
-- revisão (rev) de cada tarefa: a maior vence. Fazemos o que o app faz ao
-- concluir: status "done", completedAt, sai do foco, updatedAt e rev + 1.
-- A gravação usa o ETag (If-Match): se o arquivo mudou entre baixar e
-- gravar (o celular sincronizou), o servidor recusa e tentamos de novo.
---------------------------------------------------------------------------
Mindwtr.REV_BY = "repouso-kindle"

-- Leitor mínimo de JSON só para achar posições (não monta tabelas).
local function skipWs(s, i)
    return s:find("[^ \t\r\n]", i) or #s + 1
end
local function strEnd(s, i) -- i no '"' de abertura; devolve o índice do '"' final
    local j = i + 1
    while true do
        local q = s:find('["\\]', j)
        if not q then return nil end
        if s:sub(q, q) == "\\" then j = q + 2 else return q end
    end
end
local function valueEnd(s, i) -- i no início do valor; devolve o último índice dele
    local ch = s:sub(i, i)
    if ch == '"' then return strEnd(s, i) end
    if ch == "{" or ch == "[" then
        local depth, j = 0, i
        while j <= #s do
            local k = s:find('[{}%[%]"]', j)
            if not k then return nil end
            local c = s:sub(k, k)
            if c == '"' then
                k = strEnd(s, k)
                if not k then return nil end
            elseif c == "{" or c == "[" then depth = depth + 1
            else
                depth = depth - 1
                if depth == 0 then return k end
            end
            j = k + 1
        end
        return nil
    end
    local e = s:find("[,}%] \t\r\n]", i)
    return e and e - 1 or #s
end

--- Membros de um objeto JSON (s:sub(i) começa em '{'): lista de
--- { key, kstart, vstart, vend } e o índice do '}' final.
function Mindwtr._members(s, i)
    local out = {}
    local j = skipWs(s, i + 1)
    if s:sub(j, j) == "}" then return out, j end
    while j <= #s do
        if s:sub(j, j) ~= '"' then return nil end
        local ke = strEnd(s, j)
        if not ke then return nil end
        local key = s:sub(j + 1, ke - 1)
        local c = skipWs(s, ke + 1)
        if s:sub(c, c) ~= ":" then return nil end
        local vs = skipWs(s, c + 1)
        local ve = valueEnd(s, vs)
        if not ve then return nil end
        out[#out + 1] = { key = key, kstart = j, vstart = vs, vend = ve }
        j = skipWs(s, ve + 1)
        local sep = s:sub(j, j)
        if sep == "}" then return out, j end
        if sep ~= "," then return nil end
        j = skipWs(s, j + 1)
    end
    return nil
end

--- Elementos de um array JSON (s:sub(i) começa em '['): { {start, end} }.
local function elements(s, i)
    local out = {}
    local j = skipWs(s, i + 1)
    if s:sub(j, j) == "]" then return out end
    while j <= #s do
        local e = valueEnd(s, j)
        if not e then return nil end
        out[#out + 1] = { j, e }
        j = skipWs(s, e + 1)
        local sep = s:sub(j, j)
        if sep == "]" then return out end
        if sep ~= "," then return nil end
        j = skipWs(s, j + 1)
    end
    return nil
end

local function jsonStr(v)
    return '"' .. tostring(v):gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
        return string.format("\\u%04x", c:byte())
    end) .. '"'
end

function Mindwtr.isoNow(t)
    return os.date("!%Y-%m-%dT%H:%M:%S.000Z", t or os.time())
end

--- Lista de tarefas do texto: posições do array "tasks" e dos elementos.
local function taskArray(text)
    local start = skipWs(text, 1)
    if text:sub(start, start) ~= "{" then return nil, "o arquivo não parece ser do Mindwtr" end
    local top = Mindwtr._members(text, start)
    if not top then return nil, "não deu para ler o arquivo do Mindwtr" end
    local arr
    for _, m in ipairs(top) do if m.key == "tasks" then arr = m end end
    if not arr or text:sub(arr.vstart, arr.vstart) ~= "[" then return nil, "o arquivo não tem lista de tarefas" end
    local els = elements(text, arr.vstart)
    if not els then return nil, "não deu para ler a lista de tarefas" end
    return arr, els
end

--- Muda só a tarefa `id` no TEXTO do data.json (o resto fica igual, byte a
--- byte). `change(raw, by)` recebe o valor bruto de cada campo e devolve
--- { campo = valor JSON }, a lista de campos a tirar, ou nil e o motivo.
--- Devolve o novo texto, ou nil e o motivo.
local function editTask(text, id, change)
    if type(text) ~= "string" or type(id) ~= "string" or id == "" then return nil, "dados inválidos" end
    local _, els = taskArray(text)
    if not _ then return nil, els end
    local want = jsonStr(id)
    for _, el in ipairs(els) do
        local a, b = el[1], el[2]
        local at = text:sub(a, a) == "{" and text:find(want, a, true)
        if at and at < b then
            local mem, close = Mindwtr._members(text, a)
            if not mem then return nil, "não deu para ler a tarefa" end
            local by = {}
            for _, m in ipairs(mem) do by[m.key] = m end
            if by.id and text:sub(by.id.vstart, by.id.vend) == want then
                local function raw(k) return by[k] and text:sub(by[k].vstart, by[k].vend) or nil end
                if raw("deletedAt") and raw("deletedAt") ~= "null" then return nil, "apagada no Mindwtr" end
                local set, drop = change(raw, by)
                if not set then return nil, drop end
                local edits, added = {}, {}
                local keys = {}
                for k in pairs(set) do keys[#keys + 1] = k end
                table.sort(keys) -- ordem fixa (o texto sai sempre igual)
                for _, k in ipairs(keys) do
                    if by[k] then edits[#edits + 1] = { by[k].vstart, by[k].vend, set[k] }
                    else added[#added + 1] = jsonStr(k) .. ":" .. set[k] end
                end
                local gone = {}
                for _, k in ipairs(drop or {}) do gone[k] = true end
                for idx, m in ipairs(mem) do
                    if gone[m.key] and idx > 1 then
                        -- da vírgula depois do membro anterior até o fim deste
                        edits[#edits + 1] = { mem[idx - 1].vend + 1, m.vend, "" }
                    end
                end
                -- substitui de trás para frente (as posições não mudam)
                table.sort(edits, function(x, y) return x[1] > y[1] end)
                local tail = #added > 0 and ("," .. table.concat(added, ",")) or ""
                local obj = text:sub(a, close - 1)
                for _, e in ipairs(edits) do
                    obj = obj:sub(1, e[1] - a) .. e[3] .. obj:sub(e[2] - a + 2)
                end
                return text:sub(1, a - 1) .. obj .. tail .. text:sub(close)
            end
        end
    end
    return nil, "não encontrada"
end

local function statusOf(raw) return (raw("status") or ""):match('^"(.-)"$') end
local function revNext(raw) return tostring(math.floor(tonumber(raw("rev") or "") or 0) + 1) end

--- Marca a tarefa `id` como feita no TEXTO do data.json. Devolve o novo
--- texto, ou nil e o motivo ("não encontrada", "já feita", "repetida"...).
function Mindwtr.completeInText(text, id, now)
    return editTask(text, id, function(raw)
        local status = statusOf(raw)
        if status == "done" or status == "archived" then return nil, "já feita" end
        local rec = raw("recurrence")
        if rec and rec ~= "null" and rec ~= '""' and rec ~= "{}" then return nil, "repetida" end
        local iso = jsonStr(Mindwtr.isoNow(now))
        -- como o app: cancelledAt e focusOrder somem (null confundiria a ordenação do foco)
        return { status = '"done"', completedAt = iso, updatedAt = iso, isFocusedToday = "false",
            rev = revNext(raw), revBy = jsonStr(Mindwtr.REV_BY) }, { "cancelledAt", "focusOrder" }
    end)
end

--- Data (texto do Mindwtr) levada para `day` (data local "AAAA-MM-DD"):
--- só a data ("2026-12-14") troca inteira; com hora local ("…T09:00") a hora
--- fica; em UTC ("…Z") anda dias inteiros até cair nesse dia local.
function Mindwtr.moveDate(value, day)
    if type(value) ~= "string" or not value:match("^%d%d%d%d%-%d%d%-%d%d") then return day end
    if not value:match("Z$") then return day .. value:sub(11) end
    local y, m, d, H, M, S = value:match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):?(%d*)")
    if not y then return day end
    local utc = { year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(H), min = tonumber(M), sec = tonumber(S) or 0 }
    local t = os.time(utc) -- como se fosse local...
    local off = os.time(os.date("!*t", t)) - t
    t = t - off -- ...corrigido para UTC
    local ty, tm, td = day:match("^(%d+)%-(%d+)%-(%d+)$")
    local target = os.time{ year = tonumber(ty), month = tonumber(tm), day = tonumber(td), hour = 12 }
    local cur = os.date("*t", t)
    local here = os.time{ year = cur.year, month = cur.month, day = cur.day, hour = 12 }
    local k = math.floor((target - here) / 86400 + 0.5)
    local frac = value:match("%.%d+Z$") or "Z"
    return os.date("!%Y-%m-%dT%H:%M:%S", t + k * 86400) .. frac
end

function Mindwtr.tomorrow(now)
    local d = os.date("*t", now or os.time())
    return os.date("%Y-%m-%d", os.time{ year = d.year, month = d.month, day = d.day + 1, hour = 12 })
end

--- Adia a tarefa `id` para amanhã no TEXTO do data.json: com prazo, o prazo
--- vai para amanhã (e conta mais um adiamento, como no app); sem prazo, ela
--- começa amanhã. Sai do foco de hoje.
--- `out` (opcional) recebe o campo mudado e o valor novo, para conferir.
function Mindwtr.postponeInText(text, id, now, out)
    out = out or {}
    return editTask(text, id, function(raw)
        local status = statusOf(raw)
        if status == "done" or status == "archived" then return nil, "já feita" end
        local day = Mindwtr.tomorrow(now)
        local iso = jsonStr(Mindwtr.isoNow(now))
        local set = { updatedAt = iso, isFocusedToday = "false", rev = revNext(raw), revBy = jsonStr(Mindwtr.REV_BY) }
        local due = (raw("dueDate") or ""):match('^"(.-)"$')
        if due and due ~= "" then
            local moved = Mindwtr.moveDate(due, day)
            set.dueDate = jsonStr(moved)
            out.field, out.value = "dueDate", moved
            if moved > due then set.pushCount = tostring(math.floor(tonumber(raw("pushCount") or "") or 0) + 1) end
        else
            set.startTime = jsonStr(day)
            out.field, out.value = "startTime", day
        end
        return set, { "focusOrder" }
    end)
end

--- Identificador novo (UUID v4, como o do app).
function Mindwtr.newId()
    local bytes
    local f = io.open("/dev/urandom", "rb")
    if f then bytes = f:read(16); f:close() end
    if not bytes or #bytes < 16 then
        local t = {}
        for i = 1, 16 do t[i] = string.char(math.random(0, 255)) end
        bytes = table.concat(t)
    end
    local b = { bytes:byte(1, 16) }
    b[7] = (b[7] % 16) + 0x40
    b[9] = (b[9] % 64) + 0x80
    local hex = {}
    for i = 1, 16 do hex[i] = string.format("%02x", b[i]) end
    local h = table.concat(hex)
    return h:sub(1, 8) .. "-" .. h:sub(9, 12) .. "-" .. h:sub(13, 16) .. "-" .. h:sub(17, 20) .. "-" .. h:sub(21, 32)
end

--- Acrescenta uma tarefa na Caixa de entrada, no fim da lista. Devolve o
--- novo texto, ou nil e o motivo.
function Mindwtr.addInText(text, title, now, id)
    if type(text) ~= "string" then return nil, "dados inválidos" end
    title = type(title) == "string" and title:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if title == "" then return nil, "sem título" end
    local arr, els = taskArray(text)
    if not arr then return nil, els end
    local iso = jsonStr(Mindwtr.isoNow(now))
    local obj = "{" .. table.concat({
        '"id":' .. jsonStr(id or Mindwtr.newId()),
        '"title":' .. jsonStr(title),
        '"status":"inbox"', '"taskMode":"task"', '"tags":[]', '"contexts":[]',
        '"pushCount":0', '"isFocusedToday":false',
        '"rev":1', '"revBy":' .. jsonStr(Mindwtr.REV_BY),
        '"createdAt":' .. iso, '"updatedAt":' .. iso,
    }, ",") .. "}"
    if #els == 0 then
        return text:sub(1, arr.vstart) .. obj .. text:sub(arr.vstart + 1)
    end
    local last = els[#els][2]
    return text:sub(1, last) .. "," .. obj .. text:sub(last + 1)
end

local REASONS = {
    ["não encontrada"] = "a tarefa não está mais no Mindwtr (apagada ou mudada em outro aparelho)",
    ["já feita"] = "a tarefa já estava feita",
    ["repetida"] = "tarefa repetida: conclua no app do Mindwtr, para ele criar a próxima",
    ["apagada no Mindwtr"] = "a tarefa foi apagada no Mindwtr",
    ["sem título"] = "escreva o nome da tarefa",
    ["já adicionada"] = "a tarefa já estava no Mindwtr",
}
function Mindwtr.reasonText(r) return REASONS[r] or r end

--- Baixa o data.json, aplica `edit(text) -> novo, motivo`, confere com
--- `check(data) -> bool` e grava de volta com o ETag (If-Match). Se o arquivo
--- mudou no meio (412), baixa e tenta de novo uma vez. Atualiza os caches.
--- true ou nil, motivo (texto para o usuário).
-- o data.json inteiro: 8 s parado já é rede morta, mas o total pode demorar
Mindwtr.GET_TIMEOUT = { 8, 45 }
Mindwtr.PUT_TIMEOUT = { 15, 60 }
function Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
    http = http or HttpClient
    local url = Mindwtr.dataUrl(raw_url)
    if not url then return nil, "endereço WebDAV não definido" end
    local auth = (user and user ~= "") and HttpClient.basicAuth(user, pass) or {}
    for _ = 1, 2 do
        local text, err, code, headers = http.request(url, { accept = "application/json", headers = auth, timeout = Mindwtr.GET_TIMEOUT })
        if not text then
            if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados" end
            return nil, "não deu para baixar as tarefas: " .. tostring(err)
        end
        local new, why = edit(text)
        if not new then
            if why == "já feita" or why == "não encontrada" or why == "apagada no Mindwtr" then
                -- o cache estava velho: atualiza com o que veio
                local data = HttpClient.decodeJSON(text)
                if type(data) == "table" then pcall(Mindwtr.store, dir, data) end
            end
            return nil, Mindwtr.reasonText(why)
        end
        -- confere antes de gravar: o texto novo é JSON e a mudança está lá
        local data = HttpClient.decodeJSON(new)
        if not (type(data) == "table" and type(data.tasks) == "table" and check(data)) then
            return nil, "a gravação foi cancelada (o arquivo ficaria inválido)"
        end
        local put_headers = { ["Content-Type"] = "application/json" }
        for k, v in pairs(auth) do put_headers[k] = v end
        local etag = headers and (headers.etag or headers.ETag or headers.Etag)
        if etag then put_headers["If-Match"] = etag end
        -- o arquivo inteiro sobe: no Wi-Fi do Kindle o envio leva mais que um download
        local okp, perr, pcode = http.request(url, { method = "PUT", body = new, headers = put_headers,
            ok_codes = { 201, 204 }, timeout = Mindwtr.PUT_TIMEOUT })
        if okp then
            -- solta o texto (centenas de KB) antes de gravar os caches
            text, new = nil, nil -- luacheck: ignore
            pcall(Mindwtr.store, dir, data)
            data = nil -- luacheck: ignore
            collectgarbage("collect")
            return true
        end
        if pcode ~= 412 then return nil, "o servidor não aceitou a gravação: " .. tostring(perr) end
        -- 412: o arquivo mudou entre baixar e gravar; baixa de novo
    end
    return nil, "o arquivo mudou enquanto gravava; tente de novo"
end

local function taskById(data, id)
    for _, t in ipairs(data.tasks) do
        if type(t) == "table" and t.id == id then return t end
    end
end

--- 5.3.1: cada mudança é um par (edit, check): `edit(text) -> novo, motivo`
--- e `check(data) -> bool`. Assim várias mudanças (a fila) vão numa
--- gravação só: um download e um envio, em vez de um par por mudança.
function Mindwtr.completeOp(id, now)
    return function(text) return Mindwtr.completeInText(text, id, now) end,
        function(data) local t = taskById(data, id); return t ~= nil and t.status == "done" end
end

function Mindwtr.postponeOp(id, now)
    local out = {}
    return function(text) return Mindwtr.postponeInText(text, id, now, out) end,
        function(data)
            local t = taskById(data, id)
            return t ~= nil and t.isFocusedToday == false and out.field ~= nil and t[out.field] == out.value
        end
end

function Mindwtr.addOp(title, now, id)
    id = id or Mindwtr.newId()
    return function(text)
            -- envio repetido (fila): a tarefa com esse id já chegou
            if type(text) == "string" and text:find('"id"%s*:%s*"' .. id:gsub("%p", "%%%0") .. '"') then return nil, "já adicionada" end
            return Mindwtr.addInText(text, title, now, id)
        end,
        function(data) local t = taskById(data, id); return t ~= nil and t.status == "inbox" end
end

local function badId(id) return type(id) ~= "string" or id == "" end

--- Marca como feita (baixa, muda, grava). true ou nil, motivo.
function Mindwtr.complete(dir, raw_url, user, pass, id, http, now)
    if badId(id) then return nil, "atualize as tarefas e tente de novo" end
    local edit, check = Mindwtr.completeOp(id, now)
    return Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
end

--- Adia para amanhã (baixa, muda, grava). true ou nil, motivo.
function Mindwtr.postpone(dir, raw_url, user, pass, id, http, now)
    if badId(id) then return nil, "atualize as tarefas e tente de novo" end
    local edit, check = Mindwtr.postponeOp(id, now)
    return Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
end

--- Nova tarefa na Caixa de entrada (baixa, acrescenta, grava). true ou nil, motivo.
function Mindwtr.add(dir, raw_url, user, pass, title, http, now, id)
    local edit, check = Mindwtr.addOp(title, now, id)
    return Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
end

--- Várias mudanças numa gravação só. `ops`: lista de { edit, check }.
--- `isFinal(motivo)`: mudança que não dá certo tentando de novo (sai).
--- Devolve true ou nil, motivo; e em `result`: applied (índices aplicados)
--- e dropped ({ índice, motivo }).
function Mindwtr.writeMany(dir, raw_url, user, pass, ops, isFinal, http, result)
    result = result or {}
    local edit = function(text)
        result.applied, result.dropped = {}, {}
        local stop
        for i, op in ipairs(ops) do
            if stop then break end
            local new, why = op[1](text)
            if new then
                text = new
                result.applied[#result.applied + 1] = i
            elseif isFinal(why) then
                result.dropped[#result.dropped + 1] = { i, Mindwtr.reasonText(why) }
            else
                stop = why -- este e os seguintes ficam para depois
            end
        end
        if #result.applied == 0 then return nil, stop or "nada a enviar" end
        return text
    end
    local check = function(data)
        for _, i in ipairs(result.applied) do
            if not ops[i][2](data) then return false end
        end
        return true
    end
    return Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
end

return Mindwtr
