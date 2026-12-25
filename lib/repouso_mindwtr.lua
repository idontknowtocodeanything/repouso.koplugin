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
local function readDate(s)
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

-- cada montagem lê o prazo de toda tarefa quatro vezes: as contas já feitas ficam
local dates, n_dates = {}, 0
function Mindwtr.parseDate(s)
    if type(s) ~= "string" then return nil end
    local d = dates[s]
    if not d then
        if n_dates >= 1000 then dates, n_dates = {}, 0 end
        d = { readDate(s) }
        dates[s], n_dates = d, n_dates + 1
    end
    return d[1], d[2]
end

-- as contas guardadas valem para um fuso (mudou no Kindle: a meia-noite é outra)
local day_of, day_start -- a última conta de startOfDay: cada tarefa pergunta pelo mesmo `now`
local zone
local function checkZone()
    local z = os.time { year = 2026, month = 1, day = 1, hour = 12 }
        .. "|"
        .. os.time { year = 2026, month = 7, day = 1, hour = 12 }
    if z ~= zone then
        zone, dates, n_dates, day_of = z, {}, 0, nil
    end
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
        lines[#lines + 1] = string.format(
            "%d\t%d\t%d\t%s\t%s\t%s",
            e.done,
            e.total,
            e.open,
            type(e.due) == "string" and e.due:match("^%d%d%d%d%-%d%d%-%d%d$") or "-",
            contextsField(e.contexts),
            clean(e.title)
        )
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
--- Uma lista: "Mercado 2/5: Leite · Pão"; mais de uma:
--- "Mercado 2/5 (+1 lista): Leite · Pão". Ou nil.
function Mindwtr.checklistLine(dir, sel, fetched)
    if not sel then return nil end
    local orders = {}
    for _, group in ipairs({ sel.focus or {}, sel.today or {} }) do
        for _, it in ipairs(group) do if it.order then orders[#orders + 1] = it.order end end
    end
    if #orders == 0 then return nil end
    local key = tostring(fetched) .. ":" .. tostring(dir) .. ":" .. table.concat(orders, ",")
    if list_memo.key == key then return list_memo.line, list_memo.item, list_memo.short, list_memo.step end
    require("repouso_safe").lockMiss("lista do Mindwtr")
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
    local line, short, step
    local top = list[1]
    if top then
        local items = table.concat(top.pending, " · ")
        local title = tostring(top.it.title or "")
        -- 7.24: sempre com o nome da tarefa ("Lista 1 de 3" não dizia de quê)
        line = string.format("%s %d/%d: %s", title, top.done, top.total, items)
        -- 5.4.3: a forma curta, para colunas estreitas, é sem o "+N"
        short = line
        -- 7.26: a mais curta: o nome inteiro e só o próximo passo
        step = string.format("%s %d/%d: %s", title, top.done, top.total, top.pending[1])
        if #list > 1 then
            -- o "+N" vem antes dos itens: uma linha longa é cortada no fim
            line = string.format("%s %d/%d (+%d %s): %s", title, top.done, top.total,
                #list - 1, #list == 2 and T("lista") or T("listas"), items)
        end
    end
    list_memo.key, list_memo.line, list_memo.item, list_memo.short = key, line, top and top.it or nil, short
    list_memo.step = step
    return line, list_memo.item, short, step
end

local memo = { path = nil, mtime = nil, tasks = nil, fetched = nil }
function Mindwtr.invalidate() memo.path, dates, n_dates = nil, {}, 0 end

--- 7.22: função que devolve a fila de mudanças (posta pelo plugin).
Mindwtr.queue = nil

-- uma tarefa concluída que ainda não foi para o servidor já sai das listas; uma
-- adiada, só no dia do toque (sem Wi-Fi, amanhã ela volta a aparecer)
local function markGone(tasks)
    if memo.marked then for _, t in ipairs(tasks or {}) do t.gone = nil end end
    memo.marked = nil
    local ok, list = pcall(Mindwtr.queue or error)
    local today = os.date("%Y%m%d")
    for _, q in ipairs(ok and type(list) == "table" and list or {}) do
        local hide = q.order and tasks and (q.op == "complete"
            or q.op == "postpone" and os.date("%Y%m%d", q.at) == today)
        local t = hide and tasks[q.order]
        if hide and not (t and t.title == q.title) then -- lista baixada de novo: a única com esse nome
            local n = 0
            for _, x in ipairs(tasks) do if x.title == q.title then t, n = x, n + 1 end end
            if n ~= 1 then t = nil end
        end
        if t then t.gone, memo.marked = q.op, true end
    end
    return tasks
end

--- Lista em cache (sem rede), com memória pela data do arquivo.
function Mindwtr.load(dir)
    checkZone()
    local path = Mindwtr.cachePath(dir)
    -- 6.0: no bloqueio, a última leitura (também "não há arquivo")
    local Safe = require("repouso_safe")
    if Safe.locking and memo.path == path and Safe.unchanged(path, memo.gen) then return memo.tasks, memo.fetched end
    Safe.lockMiss("tarefas")
    memo.gen = Safe.gen
    local ok, lfs = pcall(require, "libs/libkoreader-lfs")
    if not ok then ok, lfs = pcall(require, "lfs") end
    local mtime = ok and lfs.attributes(path, "modification") or nil
    if not mtime then
        memo.path, memo.mtime, memo.tasks, memo.fetched = path, false, nil, nil
        return nil
    end
    if memo.path == path and memo.mtime == mtime then return markGone(memo.tasks), memo.fetched end
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    local tasks, fetched = Mindwtr.deserialize(text)
    memo.path, memo.mtime, memo.tasks, memo.fetched = path, mtime, tasks, fetched
    return markGone(tasks), fetched
end

--- Baixa o data.json do WebDAV e grava a lista reduzida. true, nº ou nil, erro.
--- 7.26: `cheap`: pede só se mudou; sem mudança, true, nº, true e nada gravado.
function Mindwtr.fetch(dir, raw_url, user, pass, http, cheap)
    http = http or HttpClient
    local url = Mindwtr.dataUrl(raw_url)
    if not url then return nil, "endereço WebDAV não definido" end
    local headers = (user and user ~= "") and HttpClient.basicAuth(user, pass) or nil
    local who = url .. "\n" .. (user or "")
    local n, text, err, code, data, resp
    if cheap and Mindwtr.fetchChanged then n, data, resp, err = Mindwtr.fetchChanged(dir, who, url, headers, http) end
    if n or err then return n and true, n or err, n and true end
    if not data then text, err, code, resp = http.get(url, "application/json", 0, headers, Mindwtr.GET_TIMEOUT) end
    if not (text or data) then
        if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
        if code == 404 then
            local enc = http.get(Mindwtr.encryptedUrl(url), "*/*", 0, headers)
            if enc then
                return nil,
                    "a sincronização do Mindwtr está criptografada (data.enc.json): o Kindle não consegue ler. "
                        .. "Desligue a criptografia da sincronização no Mindwtr para usar aqui."
            end
            return nil, "data.json não encontrado nesse endereço (confira a pasta WebDAV do Mindwtr)"
        end
        return nil, tostring(err)
    end
    data = data or HttpClient.decodeJSON(text)
    if type(data) ~= "table" then return nil, "resposta não é JSON (o endereço é a pasta do Mindwtr?)" end
    local tasks, rerr = Mindwtr.reduce(data)
    if not tasks then return nil, rerr end
    local ok, count = Mindwtr.store(dir, data, tasks)
    if ok then pcall(Mindwtr.saveSeen, dir, who, resp) end
    return ok, count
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
    os.remove(dir .. "/.cache/mindwtr-visto.txt") -- a lista muda: o "só se mudou" recomeça no próximo download
    local stamp = os.time()
    -- detalhes primeiro: a lista só muda depois que os detalhes do mesmo download estão gravados
    Safe.writeFile(Mindwtr.detailsPath(dir), Mindwtr.serializeDetails(tasks, stamp))
    pcall(
        function() Safe.writeFile(Mindwtr.projectsPath(dir), Mindwtr.serializeProjects(Mindwtr.projectStats(data))) end
    )
    if not Safe.writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize(tasks, stamp)) then
        return nil, "não foi possível gravar o cache das tarefas"
    end
    Mindwtr.invalidate()
    return true, #tasks
end

local function startOfDay(now)
    if now and now == day_of then return day_start end
    local t = os.date("*t", now)
    local sod = os.time{ year = t.year, month = t.month, day = t.day, hour = 0 }
    if now then day_of, day_start = now, sod end
    return sod
end
-- a meia-noite seguinte a `sod` (na troca do horário de verão o dia tem 23 ou 25 h)
local function nextDay(sod) return os.date("%H", sod + 86400) == "00" and sod + 86400 or startOfDay(sod + 36 * 3600) end

--- Tarefa no formato das janelas (o mesmo de select): título, prazo, atraso...
function Mindwtr.item(t, i, now)
    local due, due_time = Mindwtr.parseDate(t.due)
    return { title = t.title, project = t.project, status = t.status, due = due, due_raw = t.due,
        due_has_time = due_time, overdue = due and due < startOfDay(now or os.time()) or false, order = i,
        focused = t.focused, start = t.start }
end

--- Para a página Tarefas: além de foco/hoje/próximas/caixa de entrada, as
--- tarefas com prazo depois de hoje (por data), as que aguardam alguém e
--- (6.0.2) as de Algum dia.
function Mindwtr.selectMore(tasks, sel, now)
    now = now or os.time()
    local eod = nextDay(startOfDay(now)) - 1
    sel.later, sel.waiting, sel.someday = {}, {}, {}
    for i, t in ipairs(tasks or {}) do
        local start = Mindwtr.parseDate(t.start)
        if not t.gone and not (start and start > eod) and not t.focused and t.status ~= "next" then
            local item = Mindwtr.item(t, i, now)
            if t.status == "waiting" then table.insert(sel.waiting, item)
            elseif item.due and item.due > eod then table.insert(sel.later, item)
            elseif t.status == "someday" and not item.due then table.insert(sel.someday, item) end
        end
    end
    table.sort(sel.later, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.order < b.order end)
    sel.upcoming = Mindwtr.upcoming(tasks, now, 7)
    return sel
end

--- 7.5.5: "Por vir · próximos 7 dias", como na tela Foco do Mindwtr
--- (getUpcomingDeferredTasks): próximas ações que começam depois de hoje e
--- até o fim do 7º dia seguinte, pela data de início e depois pelo título.
--- Cada item ganha `start_ts` e `start_has_time`. Devolve a lista e o total.
function Mindwtr.upcoming(tasks, now, days)
    now = now or os.time()
    local eod = nextDay(startOfDay(now)) - 1
    local last = nextDay(startOfDay(eod + 1 + (days or 7) * 86400 - 43200)) - 1
    local out = {}
    for i, t in ipairs(tasks or {}) do
        if t.status == "next" and not t.gone then
            local start, has_time = Mindwtr.parseDate(t.start)
            if start and start > eod and start <= last then
                local item = Mindwtr.item(t, i, now)
                item.start_ts, item.start_has_time = start, has_time
                out[#out + 1] = item
            end
        end
    end
    table.sort(out, function(a, b)
        if a.start_ts ~= b.start_ts then return a.start_ts < b.start_ts end
        local x, y = (a.title or ""):lower(), (b.title or ""):lower()
        if x ~= y then return x < y end
        return a.order < b.order
    end)
    return out, #out
end

--- Contextos e progresso da lista de várias tarefas, lendo o arquivo de
--- detalhes uma vez só: { [nº] = { contexts = "@a @b", done = 0, total = 6 } }.
function Mindwtr.detailsSummary(dir, orders, fetched)
    local want, out = {}, {}
    for _, n in ipairs(orders or {}) do want[tostring(n)] = true end
    if not next(want) then return out end
    local f = io.open(Mindwtr.detailsPath(dir), "rb")
    if not f then return out end
    local text = f:read("*a"); f:close()
    local head, stamp = text:match("^([^\t\n]*)\t(%d+)\n")
    if head ~= DETAILS_HEADER or (fetched and tonumber(stamp) ~= tonumber(fetched)) then return out end
    for line in text:gmatch("[^\n]+") do
        local n, key, val = line:match("^(%d+)\t(%w+)\t(.*)$")
        if n and want[n] and (key == "contexts" or key == "check") then
            local e = out[tonumber(n)] or { done = 0, total = 0 }
            out[tonumber(n)] = e
            if key == "contexts" then e.contexts = unesc(val)
            else e.total = e.total + 1; if val:sub(1, 1) == "1" then e.done = e.done + 1 end end
        end
    end
    return out
end

--- Separa as tarefas para hoje, no espírito da tela Foco do Mindwtr:
--- foco (estrela), para hoje (vence hoje ou atrasada) e próximas ações.
--- Tarefas com início no futuro (depois de hoje) ficam de fora.
function Mindwtr.select(tasks, now)
    now = now or os.time()
    local eod = nextDay(startOfDay(now)) - 1
    local res = { focus = {}, today = {}, next = {}, inbox = {} }
    for i, t in ipairs(tasks or {}) do
        local start = Mindwtr.parseDate(t.start)
        if not t.gone and not (start and start > eod) then
            local item = Mindwtr.item(t, i, now)
            local due = item.due
            if t.focused then table.insert(res.focus, item)
            elseif due and due <= eod then table.insert(res.today, item)
            elseif t.status == "next" then table.insert(res.next, item)
            -- 6.0.2: a Caixa de entrada (o que acabou de chegar, + Nova
            -- incluída); com prazo depois de hoje, fica em Próximos prazos
            elseif t.status == "inbox" and not due then table.insert(res.inbox, item) end
        end
    end
    table.sort(res.today, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.order < b.order end)
    -- a mais nova primeiro (o Mindwtr acrescenta no fim da lista)
    table.sort(res.inbox, function(a, b) return a.order > b.order end)
    res.count_today = #res.focus + #res.today
    return res
end

--- Tarefas ativas de um projeto, no formato de Mindwtr.select (foco e
--- prazos primeiro, depois a ordem do Mindwtr).
function Mindwtr.projectTasks(tasks, project, now)
    now = now or os.time()
    local out = {}
    for i, t in ipairs(tasks or {}) do
        if t.project == project and not t.gone then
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
    local first = math.max(startOfDay(now), startOfDay(from))
    local out = {}
    for i, t in ipairs(tasks or {}) do
        local due, has_time = Mindwtr.parseDate(t.due)
        if due and due >= first and due <= to and not t.gone then
            -- `task`: para abrir os detalhes da tarefa ao tocar na agenda
            local ev = { summary = t.title, calendar = "Tarefa", is_task = true, task = Mindwtr.item(t, i, now) }
            if has_time then
                ev.start, ev.finish, ev.all_day = due, due, false
            else
                local d0 = startOfDay(due)
                ev.start, ev.finish, ev.all_day = d0, nextDay(d0), true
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

--- Junta eventos e tarefas em ordem. No mesmo dia: os de dia todo, os com hora e,
--- por último, as tarefas sem hora (7.24: elas escondiam a reunião das 14:00).
function Mindwtr.mergeEvents(events, extra)
    if not extra or #extra == 0 then return events end
    local all = {}
    for _, e in ipairs(events or {}) do all[#all + 1] = e end
    for _, e in ipairs(extra) do all[#all + 1] = e end
    -- a chave de cada um uma vez só: calculada na comparação, gerava 1,2 MB de lixo
    local key, order = {}, {}
    for i, e in ipairs(all) do
        key[e] = not e.all_day and e.start or startOfDay(e.start) + (e.is_task and 86399 or 0)
        order[e] = i
    end
    table.sort(all, function(a, b)
        local ka, kb = key[a], key[b]
        if ka ~= kb then return ka < kb end
        if (a.all_day and true or false) ~= (b.all_day and true or false) then return a.all_day and true or false end
        return order[a] < order[b]
    end)
    return all
end

--- "atrasada · 10-12" | "hoje 14:00" | "hoje" | "15-12"
function Mindwtr.dueLabel(item, now)
    if not item.due then return nil end
    local sod = startOfDay(now or os.time())
    if item.due < sod then return T("atrasada · ") .. os.date("%d/%m", item.due) end
    if item.due < nextDay(sod) then
        return item.due_has_time and (T("hoje ") .. os.date("%H:%M", item.due)) or T("hoje")
    end
    return os.date("%d/%m", item.due)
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
    local files = {} -- 6.6.1: as notas (.md) da pasta, para o cofre do Obsidian
    for item in HttpClient.blocks(xml, "<[%w:]*response[%s>]", "</[%w:]*response>") do
        local href = item:match("<[%w:]*href[^>]*>%s*(.-)%s*</[%w:]*href>")
        if href then
            href = urlDecode(xmlUnescape(href))
            local path = trimSlashes(href:match("^%a+://[^/]*(.*)$") or href)
            local name = path:match("([^/]+)$") or ""
            local is_dir = require("repouso_vault").isCollection(item, href)
            if is_dir then
                if path ~= req_path and name ~= "" and not seen[name] then
                    seen[name] = true
                    table.insert(folders, name)
                end
            elseif name == "data.json" then has_data = true
            elseif name == "data.enc.json" then has_enc = true
            elseif name:lower():match("%.md$") and name:sub(1, 1) ~= "." then files[#files + 1] = name end
        end
    end
    table.sort(folders, function(a, b) return a:lower() < b:lower() end)
    table.sort(files, function(a, b) return a:lower() < b:lower() end)
    return folders, has_data, has_enc, files
end

local PROPFIND_BODY = '<?xml version="1.0" encoding="utf-8"?>'
    .. '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop></d:propfind>'

--- Lista uma pasta do servidor WebDAV. folders, has_data, has_enc, files (.md) ou nil, erro.
function Mindwtr.listFolder(address, user, pass, folder, http)
    http = http or HttpClient
    local url = Mindwtr.joinUrl(address, folder)
    local headers = { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" }
    if user and user ~= "" then headers.Authorization = HttpClient.basicAuth(user, pass).Authorization end
    local text, err, code = http.request(
        url,
        { method = "PROPFIND", accept = "application/xml", headers = headers, body = PROPFIND_BODY }
    )
    if not text then
        if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados (HTTP " .. code .. ")" end
        if code == 404 then return nil, "pasta não encontrada no servidor" end
        return nil, tostring(err)
    end
    return Mindwtr.parsePropfind(text, url)
end

-- 5.4: gravar no Mindwtr (Feita, Amanhã, + Nova, fila) fica em
-- repouso_mindwtr_write.lua (este arquivo fica só com a leitura).
do
    local ok, err = pcall(function() require("repouso_mindwtr_write")(Mindwtr, { HttpClient = HttpClient }) end)
    if not ok then
        require("logger").warn("Repouso: repouso_mindwtr_write não carregou:", err)
    end
end

return Mindwtr
