--[[--
Bases do Obsidian (.base): o YAML, os filtros, as views e a tabela em Markdown; e a
troca dos blocos da nota pelos resultados (Q.expand).
Carregado por repouso_query.lua: require("repouso_query_base")(Q, P).
]]
return function(Q, P)
local eval = P.eval
local inlineList = P.inlineList
local newCtx = P.newCtx
local show = P.show
local sortRows = P.sortRows
local title = P.title
local trim = P.trim
local truthy = P.truthy
local unquote = P.unquote

-- YAML (o pouco que os .base usam: mapas, listas, textos entre aspas)
function Q.yaml(text)
    local lines = {}
    for line in (tostring(text or ""):gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do
        if line:match("%S") and not line:match("^%s*#") then
            lines[#lines + 1] = { ind = #line:match("^(%s*)"), s = line:gsub("^%s+", ""):gsub("%s+$", "") }
        end
    end
    local pos = 1
    local function value(v)
        if v:match("^%[.*%]$") then return inlineList(v) end
        local u = unquote(v)
        if u ~= v then return u end
        local n = tonumber(v)
        if n then return n end
        if v == "true" then return true elseif v == "false" then return false end
        return v
    end
    local block
    local function mapEntry(out, s, ind)
        local k, v = s:match("^([^:]+):%s*(.*)$")
        if not k then return false end
        k = unquote(k)
        if v == "" or v == "|" or v == ">" then
            local nxt = lines[pos]
            if v ~= "" and nxt and nxt.ind > ind then
                local buf = {}
                while lines[pos] and lines[pos].ind > ind do buf[#buf + 1] = lines[pos].s; pos = pos + 1 end
                out[k] = table.concat(buf, v == "|" and "\n" or " ")
            elseif nxt and (nxt.ind > ind or (nxt.ind == ind and nxt.s:sub(1, 2) == "- ")) then
                out[k] = block(nxt.ind)
            else out[k] = nil end
        else out[k] = value(v) end
        return true
    end
    block = function(ind)
        local first = lines[pos]
        if not first then return nil end
        if first.s == "-" or first.s:sub(1, 2) == "- " then
            local list = {}
            while lines[pos] and lines[pos].ind == ind and (lines[pos].s == "-" or lines[pos].s:sub(1, 2) == "- ") do
                local item = trim(lines[pos].s:sub(2))
                pos = pos + 1
                if item == "" then
                    list[#list + 1] = lines[pos] and lines[pos].ind > ind and block(lines[pos].ind) or nil
                elseif item:match("^[^\"'%[][^:]-:%s") or item:match("^[^\"'%[][^:]-:$") then
                    local m = {}
                    mapEntry(m, item, ind + 2)
                    while lines[pos] and lines[pos].ind > ind and lines[pos].s:sub(1, 2) ~= "- " do
                        local l = lines[pos]; pos = pos + 1
                        mapEntry(m, l.s, l.ind)
                    end
                    list[#list + 1] = m
                else
                    list[#list + 1] = value(item)
                end
            end
            return list
        end
        local map = {}
        while lines[pos] and lines[pos].ind == ind do
            local l = lines[pos]; pos = pos + 1
            if not mapEntry(map, l.s, ind) then break end
        end
        return map
    end
    local ok, res = pcall(block, 0)
    return ok and type(res) == "table" and res or {}
end

-- Bases
local function filterFn(node, ctx)
    if node == nil then return function() return true end end
    if type(node) == "string" or type(node) == "number" or type(node) == "boolean" then
        local tree, err = Q.parseExpr(tostring(node))
        if not tree then ctx.warn("filtro “" .. tostring(node) .. "”: " .. err); return function() return false end end
        return function() return truthy(eval(tree, ctx)) end
    end
    if type(node) == "table" then
        local function subs(list)
            local fs = {}
            for _, x in ipairs(type(list) == "table" and list or { list }) do fs[#fs + 1] = filterFn(x, ctx) end
            return fs
        end
        if node["and"] then
            local fs = subs(node["and"])
            return function() for _, f in ipairs(fs) do if not f() then return false end end return true end
        elseif node["or"] then
            local fs = subs(node["or"])
            return function() for _, f in ipairs(fs) do if f() then return true end end return false end
        elseif node["not"] then
            local fs = subs(node["not"])
            return function() for _, f in ipairs(fs) do if f() then return false end end return true end
        end
    end
    return function() return true end
end

--- Texto do .base → { views = { {name, type} }, base = tabela } (para escolher a vista).
function Q.parseBase(text)
    local b = Q.yaml(text)
    local views = {}
    for i, v in ipairs(type(b.views) == "table" and b.views or {}) do
        if type(v) == "table" then
            views[#views + 1] =
                { name = v.name and tostring(v.name) or ("Vista " .. i), type = tostring(v.type or "table"), def = v }
        end
    end
    if #views == 0 then views[1] = { name = "Tabela", type = "table", def = {} } end
    return { base = b, views = views }
end

--- Roda uma vista de um .base. Devolve { cols = {rótulos}, rows = { {rel, name, cells} },
--- kind = "table"|"cards"|"list", notes = {avisos} }.
function Q.runBase(parsed, view_i, dir, files, this_rel)
    local b = parsed.base
    local view = parsed.views[view_i or 1] or parsed.views[1]
    local def = view.def
    local this = this_rel and files and files[this_rel] and Q.page(dir, this_rel, files[this_rel]) or nil
    local ctx, warns = newCtx(this)
    -- fórmulas (com memória por nota e sem laço)
    local formulas = {}
    for k, v in pairs(type(b.formulas) == "table" and b.formulas or {}) do
        local tree, err = Q.parseExpr(tostring(v))
        if tree then formulas[k] = tree else ctx.warn("fórmula " .. k .. ": " .. err) end
    end
    ctx.formulas = formulas
    local fcache, busy = {}, {}
    ctx.formula = function(name)
        local key = ctx.page.rel .. "\0" .. name
        if fcache[key] ~= nil then return fcache[key] end
        local tree = formulas[name]
        if not tree or busy[name] then return nil end
        busy[name] = true
        local v = eval(tree, ctx)
        busy[name] = nil
        fcache[key] = v
        return v
    end
    local global, local_f = filterFn(b.filters, ctx), filterFn(def.filters, ctx)
    local rows, cut = Q.collect(dir, files, function(p, f)
        if p.rel == this_rel then return false end
        ctx.page, ctx.file = p, f
        return global() and local_f()
    end)
    local sorts = {}
    for _, s in ipairs(type(def.sort) == "table" and def.sort or {}) do
        local prop = type(s) == "table" and (s.property or s.column) or s
        local tree = prop and Q.parseExpr(tostring(prop))
        if tree then
            sorts[#sorts + 1] =
                { expr = tree, desc = type(s) == "table" and tostring(s.direction or ""):upper() == "DESC" }
    end
end
sortRows(rows, sorts, function(r)
    ctx.page, ctx.file = r.page, r.file
    return ctx
end)
    local limit = tonumber(def.limit)
    if limit and limit >= 0 then for i = #rows, limit + 1, -1 do rows[i] = nil end end
    -- colunas: a ordem da vista (sem file.name, que já é o título da linha)
    local props = type(b.properties) == "table" and b.properties or {}
    local cols, labels = {}, {}
    for _, name in ipairs(type(def.order) == "table" and def.order or {}) do
        name = tostring(name)
        if name ~= "file.name" and name ~= "file.basename" then
            local tree = Q.parseExpr(name)
            if tree then
                cols[#cols + 1] = tree
                local meta = props[name]
                local short = name:gsub("^note%.", ""):gsub("^formula%.", "")
                labels[#labels + 1] = type(meta) == "table" and meta.displayName and tostring(meta.displayName) or short
            end
        end
    end
    local out = {}
    for _, r in ipairs(rows) do
        ctx.page, ctx.file = r.page, r.file
        local cells = {}
        for i, tree in ipairs(cols) do cells[i] = show(eval(tree, ctx)) end
        out[#out + 1] = { rel = r.page.rel, name = r.file.name, cells = cells }
    end
    local notes = {}
    if cut then notes[#notes + 1] = cut end
    for _, w in ipairs(warns) do notes[#notes + 1] = w end
    local kind = view.type:lower()
    if kind ~= "table" and kind ~= "cards" and kind ~= "list" then
        notes[#notes + 1] = "vista “" .. view.type .. "” mostrada como tabela"
        kind = "table"
    end
    return { cols = labels, rows = out, kind = kind, notes = notes, name = view.name }
end

--- Resultado de runBase → Markdown (para ![[x.base]] dentro de uma nota).
function Q.baseMarkdown(res)
    local out = {}
    if res.kind == "table" and #res.cols > 0 then
        local head = { "Nota" }
        for _, l in ipairs(res.cols) do head[#head + 1] = l end
        out[#out + 1] = "| " .. table.concat(head, " | ") .. " |"
        out[#out + 1] = "|" .. string.rep(" --- |", #head)
        for _, r in ipairs(res.rows) do
            out[#out + 1] = "| [["
                .. r.rel:gsub("%.md$", "")
                .. "|"
                .. r.name
                .. "]] | "
                .. table.concat(r.cells, " | ")
                .. " |"
        end
    else
        for _, r in ipairs(res.rows) do
            local extra = {}
            for i, v in ipairs(r.cells) do
                if v ~= "" then extra[#extra + 1] = (res.cols[i] or "") .. ": " .. v end
            end
            out[#out + 1] = "- [["
                .. r.rel:gsub("%.md$", "")
                .. "|"
                .. r.name
                .. "]]"
                .. (#extra > 0 and (" · " .. table.concat(extra, " · ")) or "")
        end
    end
    if #res.rows == 0 then out = { "*Nenhuma nota encontrada.*" } end
    if #res.notes > 0 then out[#out + 1] = "\n*Bases: " .. table.concat(res.notes, "; ") .. "*" end
    return table.concat(out, "\n") .. "\n"
end

-- na nota: troca os blocos pelos resultados
--- Corpo da nota → corpo com ```dataview e ![[x.base]] já resolvidos, e o
--- mapa linha nova → linha original (para marcar tarefas na nota certa).
--- Sem nenhum desses, devolve o mesmo texto (nada é lido) e nil.
function Q.expand(body, dir, files, this_rel, read_base)
    body = tostring(body or "")
    if not body:find("```dataview", 1, true) and not body:find("%.base[#%]]") then return body, nil end
    local src = {}
    for l in (body .. "\n"):gmatch("(.-)\n") do src[#src + 1] = l end
    if src[#src] == "" then src[#src] = nil end
    local out, map, n = {}, {}, 0
    local function emit(text, orig)
        for l in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = l; map[#out] = orig end
    end
    local i = 1
    while i <= #src do
        local line = src[i]
        local fence = line:match("^%s*```%s*(dataviewjs)%s*$") or line:match("^%s*```%s*(dataview)%s*$")
        if fence then
            local j, buf = i + 1, {}
            while j <= #src and not src[j]:match("^%s*```%s*$") do buf[#buf + 1] = src[j]; j = j + 1 end
            n = n + 1
            local md
            if fence == "dataviewjs" then
                md = "> [!info] Dataview JS\n> Este bloco é JavaScript e não roda no Kindle (só no Obsidian)."
            elseif n > 5 then
                md = "> [!info] Dataview\n> Mais de 5 consultas numa nota: só as 5 primeiras rodam no Kindle."
            else
                local ok, res = pcall(Q.runDataview, table.concat(buf, "\n"), dir, files, this_rel)
                md = ok and res or ("> [!warning] Dataview\n> " .. tostring(res))
            end
            emit(md:gsub("\n+$", ""), nil)
            i = j + 1
        else
            local target, extra = line:match("^%s*!%[%[([^%]|#]-%.base)([^%]]*)%]%]%s*$")
            if target and read_base then
                n = n + 1
                local md
                local text, rel = read_base(target)
                if n > 5 then md = ""
                elseif not text then md = "> [!warning] Bases\n> " .. target .. " não está no Kindle."
                else
                    local parsed = Q.parseBase(text)
                    local want = extra:match("^#(.+)$")
                    local vi = 1
                    for k, v in ipairs(parsed.views) do if want and v.name == want then vi = k end end
                    local ok, res = pcall(Q.runBase, parsed, vi, dir, files, this_rel)
                    md = ok and ("**" .. title(rel or target) .. " · " .. res.name .. "**\n\n" .. Q.baseMarkdown(res))
                        or ("> [!warning] Bases\n> " .. tostring(res))
                end
                emit(md:gsub("\n+$", ""), nil)
            else
                out[#out + 1] = line
                map[#out] = i
            end
            i = i + 1
        end
    end
    return table.concat(out, "\n"), map
end

end
