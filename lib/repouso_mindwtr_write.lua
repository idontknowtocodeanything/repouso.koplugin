--[[--
Gravar no Mindwtr: marcar como feita, adiar, criar tarefa e a gravação
segura (ETag) de várias mudanças de uma vez.
Carregado por repouso_mindwtr.lua: require("repouso_mindwtr_write")(Mindwtr, P).
]]
return function(Mindwtr, P)
local HttpClient = P.HttpClient

---------------------------------------------------------------------------
-- 7.26: baixar "só se mudou". O arquivo .cache/mindwtr-visto.txt guarda o que
-- o servidor disse do último data.json (ETag, Last-Modified), de quem ele é e
-- a soma da cópia feita dele. Qualquer dúvida: baixa inteiro, como antes.
-- Quem grava (writeBack) nunca passa por aqui: lê sempre o arquivo do servidor.
---------------------------------------------------------------------------
Mindwtr.SEEN_MAX = 86400 -- uma vez por dia, inteiro de qualquer jeito

function Mindwtr.seenPath(dir) return dir .. "/.cache/mindwtr-visto.txt" end

-- a soma dos três arquivos guardados, ou nil se falta algum ou não são do mesmo download
local function copySum(dir)
    local all = {}
    for i, path in ipairs({ Mindwtr.cachePath(dir), Mindwtr.detailsPath(dir), Mindwtr.projectsPath(dir) }) do
        local f = io.open(path, "rb")
        if not f then return nil end
        all[i] = f:read("*a") or ""
        f:close()
    end
    local stamp = all[1]:match("^[^\t\n]*\t(%d+)\n")
    if not stamp or stamp ~= all[2]:match("^[^\t\n]*\t(%d+)\n") then return nil end
    return require("repouso_rss").key(table.concat(all, "\0"))
end

function Mindwtr.saveSeen(dir, who, headers)
    local v, sum = HttpClient.validatorsOf(headers), copySum(dir)
    if not (v and sum) then return end
    require("repouso_safe").writeFile(Mindwtr.seenPath(dir), table.concat({ os.time(),
        require("repouso_rss").key(who), sum, v.etag or "", v.lm or "" }, "\t") .. "\n")
end

--- { etag, lm } para pedir "só se mudou", e o nº de tarefas da cópia; ou nil.
local function lastSeen(dir, who)
    local f = io.open(Mindwtr.seenPath(dir), "rb")
    if not f then return nil end
    local line = f:read("*l") or ""
    f:close()
    local at, id, sum, etag, lm = line:match("^(%d+)\t(%x+)\t(%x+)\t([^\t]*)\t([^\t]*)$")
    local age = at and os.time() - tonumber(at)
    if not age or age < 0 or age >= Mindwtr.SEEN_MAX or etag .. lm == "" then return nil end
    if id ~= require("repouso_rss").key(who) or sum ~= copySum(dir) then return nil end
    local tasks = Mindwtr.load(dir)
    if not tasks then return nil end
    return { etag = etag, lm = lm }, #tasks
end

--- O pedido "só se mudou". Devolve o nº de tarefas (nada mudou), ou nil e o
--- data.json novo com os cabeçalhos dele. nil, nil: baixar inteiro. O 4º valor
--- é o erro de uma rede que nem respondeu (não vale tentar de novo já).
function Mindwtr.fetchChanged(dir, who, url, headers, http)
    local v, n = lastSeen(dir, who)
    if not v then return nil end
    local text, err, code, resp =
        http.get(url, "application/json", 0, HttpClient.conditionalHeaders(v, headers), Mindwtr.GET_TIMEOUT)
    if code == 304 then return n end
    if not text then return nil, nil, nil, not code and tostring(err) or nil end
    local data = HttpClient.decodeJSON(text)
    if type(data) ~= "table" or type(data.tasks) ~= "table" then return nil end
    return nil, data, resp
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
    local utc = {
        year = tonumber(y),
        month = tonumber(m),
        day = tonumber(d),
        hour = tonumber(H),
        min = tonumber(M),
        sec = tonumber(S) or 0,
    }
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

--- 7.5.3: marca ou desmarca um item da lista (checklist) da tarefa `id`.
--- O item é achado pelo nome (a `nth` ocorrência, para nomes repetidos);
--- só o "isCompleted" dele muda, o resto da lista fica igual.
local function cleanTitle(s) return (tostring(s or ""):gsub("[\t\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")) end
function Mindwtr.checkInText(text, id, item, nth, done, now)
    nth = tonumber(nth) or 1
    return editTask(text, id, function(raw)
        local cs = raw("checklist")
        if not cs or cs:sub(1, 1) ~= "[" then return nil, "item não encontrado" end
        local els = elements(cs, 1)
        if not els then return nil, "item não encontrado" end
        local seen = 0
        for _, el in ipairs(els) do
            local mem, close
            if cs:sub(el[1], el[1]) == "{" then mem, close = Mindwtr._members(cs, el[1]) end
            local title, flag
            for _, m in ipairs(mem or {}) do
                if m.key == "title" then
                    local arr = HttpClient.decodeJSON("[" .. cs:sub(m.vstart, m.vend) .. "]")
                    title = type(arr) == "table" and type(arr[1]) == "string" and cleanTitle(arr[1]) or nil
                elseif m.key == "isCompleted" then flag = m end
            end
            if title and title ~= "" and title == cleanTitle(item) then
                seen = seen + 1
                if seen == nth then
                    local v = done and "true" or "false"
                    local new = flag and (cs:sub(1, flag.vstart - 1) .. v .. cs:sub(flag.vend + 1))
                        or (cs:sub(1, close - 1) .. ',"isCompleted":' .. v .. cs:sub(close))
                    local iso = jsonStr(Mindwtr.isoNow(now))
                    return { checklist = new, updatedAt = iso, rev = revNext(raw), revBy = jsonStr(Mindwtr.REV_BY) }
                end
            end
        end
        return nil, "item não encontrado"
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
    ["item não encontrado"] = "o item da lista mudou no Mindwtr",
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
    local refused -- a versão (ETag) que o servidor não soube comparar
    for _ = 1, 2 do
        local text, err, code, headers =
            http.request(url, { accept = "application/json", headers = auth, timeout = Mindwtr.GET_TIMEOUT })
        if not text then
            if code == 401 or code == 403 then return nil, "usuário ou senha do WebDAV recusados" end
            return nil, "não deu para baixar as tarefas: " .. tostring(err)
        end
        local new, why = edit(text)
        if not new then
            -- 7.24: também a nova que já estava lá (a resposta do outro envio se perdeu)
            if why == "já feita" or why == "não encontrada" or why == "apagada no Mindwtr" or why == "já adicionada"
                or why == "nada a enviar" or why == "nada a mudar" then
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
        -- recusada, e a versão ainda é a mesma: o servidor não compara essa ETag (ex.: a fraca, W/)
        if etag and etag ~= refused then put_headers["If-Match"] = etag end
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
        refused = etag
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

function Mindwtr.checkOp(id, item, nth, done, now)
    return function(text) return Mindwtr.checkInText(text, id, item, nth, done, now) end,
        function(data)
            local t, seen = taskById(data, id), 0
            for _, c in ipairs(t and type(t.checklist) == "table" and t.checklist or {}) do
                if type(c) == "table" and cleanTitle(c.title) == cleanTitle(item) then
                    seen = seen + 1
                    if seen == (tonumber(nth) or 1) then return (c.isCompleted == true) == (done and true or false) end
                end
            end
            return false
        end
end

function Mindwtr.addOp(title, now, id)
    id = id or Mindwtr.newId()
    return function(text)
            -- envio repetido (fila): a tarefa com esse id já chegou
            if type(text) == "string" and text:find('"id"%s*:%s*"' .. id:gsub("%p", "%%%0") .. '"') then
                return nil, "já adicionada"
            end
            return Mindwtr.addInText(text, title, now, id)
        end,
        function(data) local t = taskById(data, id); return t ~= nil and t.status == "inbox" end
end

--- 7.9: muda o nome, o prazo, o início e a descrição da tarefa `id` no
--- TEXTO do data.json. `fields`: { title, due, start, description }; um
--- campo ausente fica como está; "" no prazo/início/descrição tira o campo.
--- Prazo e início: "AAAA-MM-DD" (a hora que já havia fica, como no adiar).
Mindwtr.EDIT_FIELDS = { title = "title", due = "dueDate", start = "startTime", description = "description" }
local function cleanText(s) return (tostring(s or ""):gsub("\r\n?", "\n"):gsub("^%s+", ""):gsub("%s+$", "")) end
function Mindwtr.editFields(fields)
    local out = {}
    if type(fields) ~= "table" then return out end
    if fields.title ~= nil then out.title = cleanTitle(fields.title) end
    for _, k in ipairs({ "due", "start" }) do
        local v = fields[k]
        if v ~= nil then out[k] = (type(v) == "string" and v:match("^%d%d%d%d%-%d%d%-%d%d$")) and v or "" end
    end
    if fields.description ~= nil then out.description = cleanText(fields.description) end
    return out
end
-- 7.28: o valor de um campo no servidor (`raw`: o texto dele), para comparar com o de partida
local function squash(s) return (cleanTitle(s):gsub("%s+", " ")) end
function Mindwtr.localDay(s)
    local d = type(s) == "string" and s:match("^(%d%d%d%d%-%d%d%-%d%d)") or ""
    local t = d ~= "" and Mindwtr.parseDate(s)
    return t and os.date("%Y-%m-%d", t) or d
end
local function valueOf(k, raw)
    local v = raw and raw ~= "null" and HttpClient.decodeJSON("[" .. raw .. "]")
    if raw and raw ~= "null" and type(v) ~= "table" then return nil end
    v = v and type(v[1]) == "string" and v[1] or ""
    if k == "title" then return squash(v) elseif k == "description" then return cleanText(v) end
    return Mindwtr.localDay(v)
end

--- 7.29: `cur` (do servidor) é um valor que este Kindle mandou (fields.ours_title...)?
local function sentHere(fields, k, cur)
    local ours = fields["ours_" .. k]
    for _, v in ipairs(type(ours) == "table" and ours or {}) do
        if k == "title" then v = squash(v) elseif k == "description" then v = cleanText(v) end
        if v == cur then return true end
    end
    return false
end

--- 7.30: a descrição do servidor sem o começo que este Kindle mandou e o envio juntou com a de lá.
local JOIN = "\n\n---\n\n"
local function withoutOurs(fields, there)
    local ours, cut = fields.ours_description, 0
    for _, v in ipairs(type(ours) == "table" and ours or {}) do
        local mine = cleanText(v) .. JOIN
        if #mine > #JOIN and #mine > cut and there:sub(1, #mine) == mine then cut = #mine end
    end
    return cut > 0 and cleanText(there:sub(cut + 1)) or there
end

--- 7.28: `fields.base_title` (_due, _start, _description): o que havia quando a
--- edição começou. Mudou no servidor desde então: fica o de lá, e o daqui vai
--- para `lost`. `orig`: o texto como veio do servidor (antes das outras da fila).
function Mindwtr.editInText(text, id, fields, now, out, orig, lost)
    out, lost = out or {}, lost or {}
    local f = Mindwtr.editFields(fields)
    if f.title == "" then return nil, "sem título" end
    if next(f) == nil then return nil, "nada a mudar" end
    local there
    if orig and orig ~= text then
        editTask(orig, id, function(raw)
            there = { revBy = raw("revBy") }
            for _, key in pairs(Mindwtr.EDIT_FIELDS) do there[key] = raw(key) end
            return nil, "nada a mudar"
        end)
    end
    return editTask(text, id, function(raw)
        local status = statusOf(raw)
        if status == "done" or status == "archived" then return nil, "já feita" end
        local function server(key) if there then return there[key] end return raw(key) end
        local ours = server("revBy") == jsonStr(Mindwtr.REV_BY)
        for k, key in pairs(Mindwtr.EDIT_FIELDS) do
            local base = fields["base_" .. k]
            local isdate = k == "due" or k == "start"
            -- a descrição escrita fica junto com a de lá (mais abaixo); a data que o próprio Kindle adiou não conta
            if f[k] and type(base) == "string" and not (k == "description" and f[k] ~= "") and not (isdate and ours) then
                local cur, was, want = valueOf(k, server(key)), base, f[k]
                if k == "title" then was, want = squash(was), squash(want) end
                if k == "description" then was = cleanText(was) end
                if not sentHere(fields, k, cur) and (cur and cur ~= "" and cur ~= was and cur ~= want
                        or cur == "" and isdate and was ~= "" and want ~= "") then
                    if want ~= was then lost[k] = f[k] end
                    f[k] = nil
                end
            end
        end
        if next(f) == nil then return nil, "nada a mudar" end
        local iso = jsonStr(Mindwtr.isoNow(now))
        local set, drop = { updatedAt = iso, rev = revNext(raw), revBy = jsonStr(Mindwtr.REV_BY) }, {}
        if f.title then set.title = jsonStr(f.title); out.title = f.title end
        for _, k in ipairs({ "due", "start" }) do
            local key = Mindwtr.EDIT_FIELDS[k]
            if f[k] == "" then
                if raw(key) then drop[#drop + 1] = key end
                out[key] = false
            elseif f[k] then
                local cur = (raw(key) or ""):match('^"(.-)"$')
                local v = Mindwtr.moveDate(cur, f[k])
                set[key] = jsonStr(v)
                out[key] = v
            end
        end
        if f.description == "" then
            if raw("description") then drop[#drop + 1] = "description" end
            out.description = false
        elseif f.description then
            -- 7.9.2: a descrição mudou noutro aparelho depois da cópia daqui:
            -- ficam as duas (a de lá embaixo), nada se perde
            local now_there = raw("description") and HttpClient.decodeJSON("[" .. raw("description") .. "]")
            now_there = cleanText(type(now_there) == "table" and type(now_there[1]) == "string" and now_there[1] or "")
            now_there = withoutOurs(fields, now_there)
            if type(fields.base_description) == "string" and now_there ~= "" and now_there ~= f.description
                    and now_there ~= cleanText(fields.base_description) and not sentHere(fields, "description", now_there) then
                f.description = f.description .. JOIN .. now_there
            end
            set.description = jsonStr(f.description); out.description = f.description
        end
        return set, drop
    end)
end

function Mindwtr.editOp(id, fields, now)
    local out, lost = {}, {}
    return function(text, orig)
            for _, t in ipairs({ out, lost }) do for k in pairs(t) do t[k] = nil end end -- (o envio pode se repetir)
            return Mindwtr.editInText(text, id, fields, now, out, orig, lost)
        end,
        function(data)
            local t = taskById(data, id)
            if not t then return false end
            for k, v in pairs(out) do
                if v == false then
                    if t[k] ~= nil and t[k] ~= "" then return false end
                elseif t[k] ~= v then return false end
            end
            return true
        end, lost
end

local function badId(id) return type(id) ~= "string" or id == "" end

function Mindwtr.edit(dir, raw_url, user, pass, id, fields, http, now)
    if badId(id) then return nil, "atualize as tarefas e tente de novo" end
    local edit, check, lost = Mindwtr.editOp(id, fields, now)
    local ok, err = Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
    if next(lost) == nil then return ok, err end
    if err == "nada a mudar" then ok, err = true, nil end -- tudo tinha mudado lá: fica o de lá
    return ok, err, ok and lost or nil -- 7.28: o que não entrou
end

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
        local stop, orig = nil, text
        for i, op in ipairs(ops) do
            if stop then break end
            local new, why = op[1](text, orig)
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
        -- 7.9.2: duas mudanças na mesma tarefa (editar o prazo e "Amanhã"): o
        -- arquivo final só mostra a última; conferir a primeira recusava tudo
        -- e a fila nunca mais andava
        local last = {}
        for _, i in ipairs(result.applied) do last[ops[i].key or i] = i end
        for _, i in pairs(last) do
            if not ops[i][2](data) then return false end
        end
        return true
    end
    return Mindwtr.writeBack(dir, raw_url, user, pass, edit, check, http)
end

end
