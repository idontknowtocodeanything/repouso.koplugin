--[==[--
7.5: consultas do Obsidian, só leitura, na cópia do cofre no Kindle: Dataview
simples (```dataview: LIST/TABLE, FROM "pasta"/#etiqueta, WHERE, SORT, LIMIT;
propriedades, "campo:: valor", file.*; dataviewjs só avisa) e Bases (.base:
filters and/or/not, file.inFolder/hasTag/hasLink, fórmulas simples, views
table/cards com order, sort, limit). Só ao abrir a nota, com limites (notas,
bytes, tempo); o que não é entendido vira nil e um aviso, nunca um erro.
Referências: https://github.com/blacksmithgu/obsidian-dataview e
https://help.obsidian.md/bases/syntax. Sem KOReader: testável no computador.
]==]
local Q = {
    MAX_NOTES = 600,     -- notas lidas por consulta
    READ_BYTES = 16384,  -- de cada nota, só o começo
    MAX_SECS = 2.5,      -- tempo máximo de leitura por consulta
    MAX_ROWS = 200,      -- linhas no resultado (antes do LIMIT)
    MAX_CACHE = 900,     -- notas guardadas na memória entre consultas
}

local cache, cache_n = {}, 0
function Q.reset() cache, cache_n = {}, 0 end

local function clock()
    local ok, socket = pcall(require, "socket")
    return ok and socket.gettime and socket.gettime() or os.clock()
end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function unquote(s)
    s = trim(s)
    local q = s:sub(1, 1)
    if (q == '"' or q == "'") and s:sub(-1) == q and #s >= 2 then
        s = s:sub(2, -2)
        if q == '"' then s = s:gsub('\\"', '"') else s = s:gsub("''", "'") end
    end
    return s
end
local function title(rel)
    return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", ""):gsub("%.base$", ""))
end
local function parent(rel) return tostring(rel or ""):match("^(.*)/[^/]+$") or "" end

-- valores
--- "2026-12-16", "16-12-2026", "16/12/2026" (e com hora) → "2026-12-16[ hh:mm]", ou nil.
function Q.dateKey(s)
    if type(s) ~= "string" then return nil end
    local y, m, d, rest = s:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)(.*)$")
    if not y then d, m, y, rest = s:match("^(%d%d)[%-/](%d%d)[%-/](%d%d%d%d)(.*)$") end
    if not y then return nil end
    local hm = rest and rest:match("^[T ](%d%d:%d%d)")
    return y .. "-" .. m .. "-" .. d .. (hm and (" " .. hm) or "")
end

local function scalar(v)
    v = unquote(v)
    if v == "" or v == "null" or v == "~" then return nil end
    if v == "true" then return true elseif v == "false" then return false end
    local n = tonumber(v)
    if n and v:match("^%-?[%d%.]+$") then return n end
    return v
end

local function inlineList(v)
    local out = {}
    for part in v:sub(2, -2):gmatch("[^,]+") do
        local x = scalar(part)
        if x ~= nil then out[#out + 1] = x end
    end
    return out
end

--- Propriedades (--- … ---): { [chave em minúsculas] = valor | lista } e o resto do texto.
function Q.props(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    local props = {}
    if text:sub(1, 4) ~= "---\n" then return props, text end
    local t = text .. "\n"
    local stop = t:find("\n%-%-%-[ \t]*\n", 4)
    if not stop then return props, text end
    local key
    for line in (text:sub(5, stop) .. "\n"):gmatch("(.-)\n") do
        local k, v = line:match("^([^%s:#][^:]-)%s*:%s*(.-)%s*$")
        if k and not line:match("^%s") then
            key = k:lower()
            if v == "" then props[key] = {}
            elseif v:match("^%[.*%]$") then props[key] = inlineList(v)
            else props[key] = scalar(v) end
        elseif key and type(props[key]) == "table" then
            local item = line:match("^%s*%-%s+(.-)%s*$")
            if item then props[key][#props[key] + 1] = scalar(item) end
        end
    end
    for k, v in pairs(props) do if type(v) == "table" and #v == 0 then props[k] = nil end end
    return props, t:sub(stop + 1):gsub("^%-%-%-[ \t]*\n", "", 1)
end

--- Campos "campo:: valor" (linha inteira, ou [campo:: valor] / (campo:: valor) no meio).
function Q.inlineFields(body, into)
    into = into or {}
    local in_code = false
    for line in (tostring(body or "") .. "\n"):gmatch("(.-)\n") do
        if line:match("^%s*```") then in_code = not in_code
        elseif not in_code and line:find("::", 1, true) then
            local k, v = line:match("^%s*[%-%*>]?%s*%**([%w_%-][%w_%- ]-)%**%s*::%s*(.-)%s*$")
            if k and not line:match("^%s*[%[%(]") then
                k = k:lower()
                if into[k] == nil then into[k] = scalar(v) end
            end
            for kk, vv in line:gmatch("[%[%(]([%w_%-][%w_%- ]-)::%s*([^%]%)]-)%s*[%]%)]") do
                kk = kk:lower()
                if into[kk] == nil then into[kk] = scalar(vv) end
            end
        end
    end
    return into
end

-- as notas
local function readHead(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(Q.READ_BYTES)
    f:close()
    return s
end

--- A "página" de uma nota (rel), com cache por hora e tamanho.
function Q.page(dir, rel, e)
    e = e or {}
    local c = cache[rel]
    if c and c.mtime == e.mtime and c.size == e.size and c.dir == dir then return c end
    local text = readHead(dir .. "/" .. rel)
    if not text then return nil end
    local props, body = Q.props(text)
    Q.inlineFields(body, props)
    local Index = require("repouso_vaultindex")
    local tags = Index.tagsOf(text)
    local links = {}
    local okN, Nav = pcall(require, "repouso_vaultnav")
    if okN then for _, l in ipairs(Nav.links(text)) do links[#links + 1] = l.target:lower() end end
    local p = { rel = rel, dir = dir, mtime = e.mtime, size = e.size, props = props, tags = tags, links = links }
    if not cache[rel] then
        if cache_n >= Q.MAX_CACHE then cache, cache_n = {}, 0 end
        cache_n = cache_n + 1
    end
    cache[rel] = p
    return p
end

local function fileObj(p)
    local mt = tonumber(p.mtime) or 0
    local created = p.props.created or p.props.criada or p.props.criado or p.props.date or p.props.data
    return {
        name = title(p.rel), basename = title(p.rel), path = p.rel, folder = parent(p.rel),
        ext = (p.rel:match("%.(%w+)$") or ""):lower(), size = p.size,
        mtime = mt > 0 and os.date("%Y-%m-%d %H:%M", mt) or nil,
        ctime = Q.dateKey(type(created) == "string" and created or nil)
            or (mt > 0 and os.date("%Y-%m-%d %H:%M", mt) or nil),
        tags = p.tags,
        link = "[[" .. p.rel:gsub("%.md$", "") .. "|" .. title(p.rel) .. "]]",
    }
end

-- expressões (as duas linguagens numa só: =/==, and/&&, or/||, !/not)
local function tokenize(s)
    local toks, i, n = {}, 1, #s
    while i <= n do
        local ch = s:sub(i, i)
        if ch:match("%s") then i = i + 1
        elseif ch == '"' or ch == "'" then
            local j, buf = i + 1, {}
            while j <= n and s:sub(j, j) ~= ch do
                if s:sub(j, j) == "\\" then j = j + 1 end
                buf[#buf + 1] = s:sub(j, j); j = j + 1
            end
            toks[#toks + 1] = { t = "str", v = table.concat(buf) }; i = j + 1
        elseif ch:match("%d") then
            local num = s:match("^%d+%.?%d*", i)
            toks[#toks + 1] = { t = "num", v = tonumber(num) }; i = i + #num
        elseif ch:match("[%a_\128-\255]") then
            local id = s:match("^[%w_\128-\255%-]+", i)
            -- "-" só no meio de um nome (minha-prop), não "a - b"
            id = id:gsub("%-+$", "")
            local low = id:lower()
            if low == "and" or low == "or" or low == "not" then toks[#toks + 1] = { t = "op", v = low }
            else toks[#toks + 1] = { t = "id", v = id } end
            i = i + #id
        else
            local two = s:sub(i, i + 1)
            if two == "==" or two == "!=" or two == "<=" or two == ">=" or two == "&&" or two == "||" then
                toks[#toks + 1] = { t = "op", v = (two == "&&" and "and") or (two == "||" and "or") or two }; i = i + 2
            elseif ch == "=" then toks[#toks + 1] = { t = "op", v = "==" }; i = i + 1
            elseif ch == "&" then toks[#toks + 1] = { t = "op", v = "and" }; i = i + 1
            elseif ch == "|" then toks[#toks + 1] = { t = "op", v = "or" }; i = i + 1
            elseif ch == "!" then toks[#toks + 1] = { t = "op", v = "not" }; i = i + 1
            elseif ("<>+-*/%(),.[]"):find(ch, 1, true) then toks[#toks + 1] = { t = "op", v = ch }; i = i + 1
            else return nil, "símbolo não entendido: " .. ch end
        end
    end
    return toks
end

local PREC = { ["or"] = 1, ["and"] = 2, ["=="] = 3, ["!="] = 3, ["<"] = 4, [">"] = 4, ["<="] = 4, [">="] = 4,
    ["+"] = 5, ["-"] = 5, ["*"] = 6, ["/"] = 6, ["%"] = 6 }

--- Texto da expressão → árvore, ou nil, erro.
function Q.parseExpr(s)
    local toks, err = tokenize(tostring(s or ""))
    if not toks then return nil, err end
    local pos = 1
    local function peek() return toks[pos] end
    local function take() pos = pos + 1; return toks[pos - 1] end
    local function isop(v) local t = toks[pos]; return t and t.t == "op" and t.v == v end
    local expr
    local function args()
        local list = {}
        if isop(")") then take(); return list end
        repeat list[#list + 1] = expr(0) until not (isop(",") and take())
        if not isop(")") then error("falta )") end
        take()
        return list
    end
    local function primary()
        local t = take()
        if not t then error("expressão incompleta") end
        local node
        if t.t == "num" then node = { k = "lit", v = t.v }
        elseif t.t == "str" then node = { k = "lit", v = t.v }
        elseif t.t == "op" and t.v == "(" then
            node = expr(0)
            if not isop(")") then error("falta )") end
            take()
        elseif t.t == "op" and t.v == "[" then
            local list = {}
            if not isop("]") then repeat list[#list + 1] = expr(0) until not (isop(",") and take()) end
            if not isop("]") then error("falta ]") end
            take()
            node = { k = "list", items = list }
        elseif t.t == "op" and (t.v == "not" or t.v == "-") then
            return { k = t.v == "not" and "not" or "neg", a = primary() }
        elseif t.t == "id" then
            local low = t.v:lower()
            if low == "true" then node = { k = "lit", v = true }
            elseif low == "false" then node = { k = "lit", v = false }
            elseif low == "null" then node = { k = "lit", v = nil }
            elseif isop("(") then take(); node = { k = "call", name = low, args = args() }
            else node = { k = "var", path = { t.v } } end
        else error("não esperava " .. tostring(t.v)) end
        -- .campo, .metodo(...), [i]
        while true do
            if isop(".") then
                take()
                local id = take()
                if not id or id.t ~= "id" then error("falta nome depois de .") end
                if isop("(") then
                    take()
                    node = { k = "method", obj = node, name = id.v:lower(), args = args() }
                elseif node.k == "var" then
                    node.path[#node.path + 1] = id.v
                else
                    node = { k = "field", obj = node, name = id.v }
                end
            elseif isop("[") then
                take()
                local idx = expr(0)
                if not isop("]") then error("falta ]") end
                take()
                node = { k = "index", obj = node, idx = idx }
            else break end
        end
        return node
    end
    expr = function(min)
        local left = primary()
        while true do
            local t = peek()
            local p = t and t.t == "op" and PREC[t.v]
            if not p or p <= min then break end
            take()
            left = { k = "bin", op = t.v, a = left, b = expr(p) }
        end
        return left
    end
    local ok, tree = pcall(expr, 0)
    if not ok then return nil, tostring(tree):gsub("^.-:%d+: ", "") end
    if pos <= #toks then return nil, "sobrou: " .. tostring(toks[pos].v) end
    return tree
end

local function lowerStr(v) return type(v) == "string" and v:lower() or v end
local function stripLink(v)
    if type(v) ~= "string" then return v end
    return (v:gsub("^%[%[(.-)%]%]$", "%1"):gsub("|.*$", ""))
end
local function cmpKey(v)
    if type(v) == "string" then return Q.dateKey(v) or stripLink(v):lower() end
    return v
end
local function equal(a, b)
    if type(a) == "table" then
        for _, x in ipairs(a) do if equal(x, b) then return true end end
        return false
    end
    if type(a) == "number" and type(b) == "string" then b = tonumber(b) or b end
    if type(b) == "number" and type(a) == "string" then a = tonumber(a) or a end
    return cmpKey(a) == cmpKey(b)
end
local function less(a, b)
    a, b = cmpKey(a), cmpKey(b)
    if type(a) == "number" and type(b) == "string" then b = tonumber(b) end
    if type(b) == "number" and type(a) == "string" then a = tonumber(a) end
    if a == nil or b == nil or type(a) ~= type(b) or type(a) == "boolean" or type(a) == "table" then return nil end
    return a < b
end
local function contains(hay, needle)
    if hay == nil or needle == nil then return false end
    if type(hay) == "table" then
        for _, x in ipairs(hay) do
            if equal(x, needle) or (type(x) == "string" and type(needle) == "string"
                and stripLink(x):lower() == stripLink(needle):lower()) then return true end
        end
        return false
    end
    return tostring(hay):lower():find(tostring(needle):lower(), 1, true) ~= nil
end
local function truthy(v)
    if type(v) == "table" then return #v > 0 end
    return v ~= nil and v ~= false and v ~= "" and v ~= 0
end
local function hasTag(tags, t)
    t = tostring(t or ""):gsub("^#", ""):lower()
    for _, x in ipairs(tags or {}) do
        local l = x:lower()
        if l == t or l:sub(1, #t + 1) == t .. "/" then return true end
    end
    return false
end
local function inFolder(rel, f)
    f = tostring(f or ""):gsub("^/+", ""):gsub("/+$", ""):lower()
    if f == "" then return true end
    local p = parent(rel):lower()
    return p == f or p:sub(1, #f + 1) == f .. "/"
end
local function today() return os.date("%Y-%m-%d") end

local eval
local function method(ctx, obj, name, args, node)
    local a1 = args[1] and eval(args[1], ctx)
    if node.obj.k == "var" and #node.obj.path == 1 and node.obj.path[1]:lower() == "file" then
        local p = ctx.page
        if name == "infolder" then return inFolder(p.rel, a1) end
        if name == "hastag" then
            for _, ex in ipairs(args) do if hasTag(p.tags, eval(ex, ctx)) then return true end end
            return false
        end
        if name == "haslink" then
            local t = stripLink(a1)
            t = type(t) == "string" and title(t):lower() or ""
            for _, l in ipairs(p.links or {}) do if title(l):lower() == t then return true end end
            return false
        end
        if name == "hasproperty" then return p.props[tostring(a1 or ""):lower()] ~= nil end
    end
    if name == "contains" or name == "containsany" then
        for _, ex in ipairs(args) do if contains(obj, eval(ex, ctx)) then return true end end
        return false
    end
    if name == "containsall" then
        for _, ex in ipairs(args) do if not contains(obj, eval(ex, ctx)) then return false end end
        return true
    end
    if name == "startswith" then
        return type(obj) == "string" and type(a1) == "string" and obj:lower():sub(1, #a1) == a1:lower()
    end
    if name == "endswith" then
        return type(obj) == "string" and type(a1) == "string" and obj:lower():sub(-#a1) == a1:lower()
    end
    if name == "lower" then return lowerStr(obj) end
    if name == "upper" then return type(obj) == "string" and obj:upper() or obj end
    if name == "isempty" then return not truthy(obj) end
    if name == "length" then return type(obj) == "table" and #obj or (type(obj) == "string" and #obj or nil) end
    if name == "tostring" then return obj ~= nil and tostring(obj) or nil end
    if name == "date" or name == "format" then return obj end
    ctx.warn("função não suportada: " .. name)
    return nil
end

local function var(ctx, path)
    local first = path[1]:lower()
    local p = ctx.page
    local v
    local rest = 2
    if first == "file" then
        v = ctx.file
    elseif first == "note" then
        v = path[2] and p.props[path[2]:lower()]; rest = 3
    elseif first == "formula" then
        v = path[2] and ctx.formula and ctx.formula(path[2]); rest = 3
    elseif first == "this" then
        v = ctx.this and ctx.this.props or {}
    else
        v = p.props[first]
        if v == nil and ctx.formula and ctx.formulas and ctx.formulas[path[1]] then v = ctx.formula(path[1]) end
    end
    for i = rest, #path do
        if type(v) ~= "table" then return nil end
        local k = path[i]
        v = v[k] ~= nil and v[k] or v[k:lower()]
    end
    return v
end

eval = function(node, ctx)
    local k = node.k
    if k == "lit" then return node.v end
    if k == "list" then
        local out = {}
        for _, x in ipairs(node.items) do out[#out + 1] = eval(x, ctx) end
        return out
    end
    if k == "var" then return var(ctx, node.path) end
    if k == "not" then return not truthy(eval(node.a, ctx)) end
    if k == "neg" then local v = tonumber(eval(node.a, ctx)); return v and -v end
    if k == "field" then local o = eval(node.obj, ctx); return type(o) == "table" and o[node.name] or nil end
    if k == "index" then
        local o, i = eval(node.obj, ctx), eval(node.idx, ctx)
        if type(o) ~= "table" then return nil end
        return type(i) == "number" and o[i + 1] or o[i]
    end
    if k == "method" then return method(ctx, eval(node.obj, ctx), node.name, node.args, node) end
    if k == "call" then
        local n = node.name
        local a = {}
        for i, x in ipairs(node.args) do a[i] = eval(x, ctx) end
        if n == "contains" then return contains(a[1], a[2]) end
        if n == "icontains" then return contains(a[1], a[2]) end
        if n == "length" then return type(a[1]) == "table" and #a[1] or (type(a[1]) == "string" and #a[1] or 0) end
        if n == "lower" then return lowerStr(a[1]) end
        if n == "default" then return a[1] == nil and a[2] or a[1] end
        if n == "choice" or n == "if" then if truthy(a[1]) then return a[2] end return a[3] end
        if n == "today" or n == "now" then return n == "now" and os.date("%Y-%m-%d %H:%M") or today() end
        if n == "date" then
            local v = a[1]
            if node.args[1] and node.args[1].k == "var" then
                local w = node.args[1].path[1]:lower()
                if w == "today" then return today() end
                if w == "now" then return os.date("%Y-%m-%d %H:%M") end
            end
            return Q.dateKey(v) or v
        end
        if n == "number" then return tonumber(a[1]) end
        if n == "link" then return a[1] end
        if n == "list" then return type(a[1]) == "table" and a[1] or { a[1] } end
        ctx.warn("função não suportada: " .. n)
        return nil
    end
    if k == "bin" then
        local op = node.op
        if op == "and" then return truthy(eval(node.a, ctx)) and truthy(eval(node.b, ctx)) end
        if op == "or" then return truthy(eval(node.a, ctx)) or truthy(eval(node.b, ctx)) end
        local a, b = eval(node.a, ctx), eval(node.b, ctx)
        if op == "==" then return equal(a, b) end
        if op == "!=" then return not equal(a, b) end
        if op == "<" then return less(a, b) == true end
        if op == ">" then return less(b, a) == true end
        if op == "<=" then return less(b, a) == false end
        if op == ">=" then return less(a, b) == false end
        local x, y = tonumber(a), tonumber(b)
        if op == "+" and (x == nil or y == nil) then
            if a == nil or b == nil then return a or b end
            return tostring(a) .. tostring(b)
        end
        if x == nil or y == nil then return nil end
        if op == "+" then return x + y elseif op == "-" then return x - y elseif op == "*" then return x * y end
        if y == 0 then return nil end
        if op == "/" then return x / y elseif op == "%" then return x % y end
    end
    return nil
end
Q.eval = eval

-- percorrer as notas
--- As páginas que passam em `keep(page, file)`: lista ordenada por nome,
--- e um aviso se parou num limite. `files` = Nav.index(dir).
function Q.collect(dir, files, keep, prefilter)
    local rels = {}
    for rel in pairs(files or {}) do
        if rel:lower():match("%.md$") and (not prefilter or prefilter(rel)) then rels[#rels + 1] = rel end
    end
    table.sort(rels)
    local out, cut, read = {}, nil, 0
    local t0 = clock()
    for _, rel in ipairs(rels) do
        if read >= Q.MAX_NOTES or clock() - t0 > Q.MAX_SECS then
            cut = string.format("parcial: %d de %d notas lidas", read, #rels)
            break
        end
        read = read + 1
        local p = Q.page(dir, rel, files[rel])
        if p then
            local f = fileObj(p)
            if keep(p, f) then
                out[#out + 1] = { page = p, file = f }
                if #out >= Q.MAX_ROWS then cut = "resultado cortado em " .. Q.MAX_ROWS; break end
            end
        end
    end
    return out, cut
end

local function show(v)
    if v == nil then return "" end
    if type(v) == "table" then
        local parts = {}
        for i, x in ipairs(v) do
            if i > 8 then parts[#parts + 1] = "…"; break end
            parts[#parts + 1] = show(x)
        end
        return table.concat(parts, ", ")
    end
    if type(v) == "number" then return (v == math.floor(v)) and tostring(math.floor(v)) or string.format("%.2f", v) end
    if type(v) == "boolean" then return v and "sim" or "não" end
    local s = tostring(v):gsub("[\r\n|]", " ")
    local dk = Q.dateKey(s)
    if dk then
        local y, m, d, hm = dk:match("^(%d+)%-(%d+)%-(%d+)(.*)$")
        s = d .. "/" .. m .. "/" .. y .. hm
    end
    return s
end
Q.show = show

local function sortRows(rows, sorts, ctxFor)
    if #sorts == 0 then return end
    for _, r in ipairs(rows) do
        r.keys = {}
        local ctx = ctxFor(r)
        for i, s in ipairs(sorts) do
            local v = eval(s.expr, ctx)
            if type(v) == "table" then v = v[1] end
            r.keys[i] = cmpKey(v)
        end
    end
    table.sort(rows, function(x, y)
        for i, s in ipairs(sorts) do
            local a, b = x.keys[i], y.keys[i]
            if a ~= b then
                if a == nil then return false end
                if b == nil then return true end
                if type(a) ~= type(b) then a, b = tostring(a), tostring(b) end
                if s.desc then return a > b end
                return a < b
            end
        end
        return x.page.rel < y.page.rel
    end)
end

-- Dataview
--- Texto do bloco → { kind = "LIST"|"TABLE", cols, from, where, sorts, limit } ou nil, erro.
function Q.parseDataview(src)
    local s = trim(tostring(src or ""):gsub("\r", ""):gsub("//[^\n]*", ""):gsub("\n", " "))
    local q = { cols = {}, sorts = {} }
    local kind, rest = s:match("^(%a+)%s*(.*)$")
    kind = kind and kind:upper()
    if kind ~= "LIST" and kind ~= "TABLE" then
        return nil,
            (kind == "TASK" or kind == "CALENDAR") and ("“" .. kind .. "” não é suportado no Kindle")
                or "só LIST e TABLE"
    end
    q.kind = kind
    -- corta nas palavras-chave (fora de aspas)
    local parts, cur, key = {}, {}, "HEAD"
    local i, n = 1, #rest
    local function flush() parts[#parts + 1] = { key = key, text = trim(table.concat(cur)) }; cur = {} end
    while i <= n do
        local ch = rest:sub(i, i)
        if ch == '"' then
            local j = rest:find('"', i + 1, true) or n
            cur[#cur + 1] = rest:sub(i, j); i = j + 1
        else
            local word = rest:match("^(%a+)", i)
            local up = word and word:upper()
            local before = i == 1 or rest:sub(i - 1, i - 1):match("%s")
            if
                before
                and (up == "FROM" or up == "WHERE" or up == "SORT" or up == "LIMIT" or up == "FLATTEN" or up == "GROUP")
                and (rest:sub(i + #word, i + #word)):match("^%s?$")
            then
                flush()
                key = up
                i = i + #word
            else
                cur[#cur + 1] = ch; i = i + 1
            end
        end
    end
    flush()
    for _, p in ipairs(parts) do
        if p.key == "HEAD" then
            local head = p.text:gsub("^WITHOUT%s+ID%s*", ""):gsub("^without%s+id%s*", "")
            if head ~= "" then
                for col in (head .. ","):gmatch("%s*(.-)%s*,") do
                    if col ~= "" then
                        local ex, label = col:match("^(.-)%s+[Aa][Ss]%s+(.+)$")
                        ex = ex or col
                        local tree, err = Q.parseExpr(ex)
                        if not tree then return nil, "coluna “" .. ex .. "”: " .. err end
                        q.cols[#q.cols + 1] = { expr = tree, label = label and unquote(label) or ex }
                    end
                end
            end
        elseif p.key == "FROM" then q.from = p.text
        elseif p.key == "WHERE" then
            local tree, err = Q.parseExpr(p.text)
            if not tree then return nil, "WHERE: " .. err end
            q.where = q.where and { k = "bin", op = "and", a = q.where, b = tree } or tree
        elseif p.key == "SORT" then
            for item in (p.text .. ","):gmatch("%s*(.-)%s*,") do
                if item ~= "" then
                    local ex, dir = item:match("^(.-)%s+(%a+)$")
                    local d = dir and dir:upper()
                    if d ~= "ASC" and d ~= "DESC" and d ~= "ASCENDING" and d ~= "DESCENDING" then
                        ex, d = item, "ASC"
                    end
                    local tree, err = Q.parseExpr(ex)
                    if not tree then return nil, "SORT: " .. err end
                    q.sorts[#q.sorts + 1] = { expr = tree, desc = d:sub(1, 4) == "DESC" }
                end
            end
        elseif p.key == "LIMIT" then q.limit = tonumber(p.text)
        else return nil, p.key .. " não é suportado no Kindle" end
    end
    return q
end

--- FROM "pasta" / #etiqueta (and, or, -) → função (page) → bool.
function Q.fromFilter(from)
    from = trim(from)
    if from == "" then return nil end
    local terms, ops = {}, {}
    local i = 1
    while i <= #from do
        local ch = from:sub(i, i)
        if ch:match("%s") then i = i + 1
        else
            local neg = false
            if ch == "-" or ch == "!" then neg = true; i = i + 1; ch = from:sub(i, i) end
            if ch == '"' then
                local j = from:find('"', i + 1, true) or #from
                terms[#terms + 1] = { neg = neg, folder = from:sub(i + 1, j - 1) }
                i = j + 1
            else
                local word = from:match("^[^%s]+", i)
                local low = word:lower()
                if low == "and" or low == "or" then ops[#terms] = low
                elseif word:sub(1, 1) == "#" then terms[#terms + 1] = { neg = neg, tag = word }
                elseif word:sub(1, 2) == "[[" then terms[#terms + 1] = { neg = neg, link = stripLink(word) } end
                i = i + #word
            end
        end
    end
    if #terms == 0 then return nil end
    return function(p)
        local acc
        for idx, t in ipairs(terms) do
            local hit
            if t.folder then
                local f = t.folder:gsub("%.md$", "")
                hit = inFolder(p.rel, f) or p.rel:lower() == (f .. ".md"):lower()
            elseif t.tag then hit = hasTag(p.tags, t.tag)
            else
                hit = false
                local want = title(t.link):lower()
                for _, l in ipairs(p.links or {}) do if title(l):lower() == want then hit = true end end
            end
            if t.neg then hit = not hit end
            if acc == nil then acc = hit
            elseif ops[idx - 1] == "or" then acc = acc or hit
            else acc = acc and hit end
        end
        return acc
    end
end

local function newCtx(this)
    local warns, seen = {}, {}
    local ctx = { this = this }
    ctx.warn = function(w) if not seen[w] then seen[w] = true; warns[#warns + 1] = w end end
    return ctx, warns
end

--- Roda um bloco dataview. Devolve Markdown (o resultado) — nunca erro.
function Q.runDataview(src, dir, files, this_rel)
    local q, err = Q.parseDataview(src)
    if not q then return "> [!warning] Dataview\n> " .. err .. "\n" end
    local this = this_rel and files and files[this_rel] and Q.page(dir, this_rel, files[this_rel]) or nil
    local ctx, warns = newCtx(this)
    local from = Q.fromFilter(q.from or "")
    local rows, cut = Q.collect(dir, files, function(p, f)
        if p.rel == this_rel then return false end
        if from and not from(p) then return false end
        if q.where then
            ctx.page, ctx.file = p, f
            return truthy(eval(q.where, ctx))
        end
        return true
    end)
    sortRows(rows, q.sorts, function(r) ctx.page, ctx.file = r.page, r.file; return ctx end)
    if q.limit and q.limit >= 0 then for i = #rows, q.limit + 1, -1 do rows[i] = nil end end
    local out = {}
    local function link(r) return "[[" .. r.page.rel:gsub("%.md$", "") .. "|" .. r.file.name .. "]]" end
    if q.kind == "LIST" then
        for _, r in ipairs(rows) do
            local extra = ""
            if q.cols[1] then
                ctx.page, ctx.file = r.page, r.file
                local v = show(eval(q.cols[1].expr, ctx))
                if v ~= "" then extra = ": " .. v end
            end
            out[#out + 1] = "- " .. link(r) .. extra
        end
    else
        local head = { "Nota" }
        for _, col in ipairs(q.cols) do head[#head + 1] = col.label end
        out[#out + 1] = "| " .. table.concat(head, " | ") .. " |"
        out[#out + 1] = "|" .. string.rep(" --- |", #head)
        for _, r in ipairs(rows) do
            ctx.page, ctx.file = r.page, r.file
            local cells = { link(r) }
            for _, col in ipairs(q.cols) do cells[#cells + 1] = show(eval(col.expr, ctx)) end
            out[#out + 1] = "| " .. table.concat(cells, " | ") .. " |"
        end
    end
    if #rows == 0 then out = { "*Nenhuma nota encontrada.*" } end
    local notes = {}
    if cut then notes[#notes + 1] = cut end
    for _, w in ipairs(warns) do notes[#notes + 1] = w end
    if #notes > 0 then out[#out + 1] = "\n*Dataview: " .. table.concat(notes, "; ") .. "*" end
    return table.concat(out, "\n") .. "\n"
end

-- Bases (.base) e a troca dos blocos na nota (Q.expand): repouso_query_base.lua
require("repouso_query_base")(Q, {
    eval = eval, inlineList = inlineList, newCtx = newCtx, show = show, sortRows = sortRows, title = title, trim = trim,
    truthy = truthy, unquote = unquote,
})

return Q
