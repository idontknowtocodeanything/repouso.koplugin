--[==[--
7.3: índice das ligações do cofre (a cópia no Kindle), guardado num arquivo
e atualizado aos poucos: só relê as notas cuja hora ou tamanho mudou.

Para cada nota: { mtime, size, links = alvos [[ ]] como escritos, out = notas
ligadas (rel), tags = etiquetas
(#etiqueta no texto, inclusive a/b, e tags: das propriedades), aliases =
apelidos (aliases: das propriedades) }. Daí saem, na memória: nome → notas,
apelido → nota e quem aponta para cada nota (ligações de volta na hora).

Quem chama confere antes que o Kindle não está bloqueado; Index.refresh
confere de novo a cada pedaço. O arquivo só é gravado quando algo mudou
(arquivo temporário e troca: nunca fica pela metade).
]==]
local lfs = require("libs/libkoreader-lfs")

local Index = {
    VERSION = 1,
    READ_BYTES = 256 * 1024, -- de cada nota, só o começo (como a busca)
    CHUNK_FILES = 40,        -- notas lidas por pedaço
    CHUNK_SECS = 0.3,        -- e no máximo este tempo por pedaço
    CHUNK_GAP = 0.2,         -- s entre um pedaço e outro (a tela responde)
}

-- o índice na memória (um cofre por vez)
local st = { path = nil, dir = nil, notes = {}, unsaved = false, derived = nil }

local function clock()
    local ok, socket = pcall(require, "socket")
    return ok and socket.gettime and socket.gettime() or os.clock()
end

local function readHead(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or Index.READ_BYTES)
    f:close()
    return s
end

local function title(rel) return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", "")) end
local function parent(rel) return tostring(rel or ""):match("^(.*)/[^/]+$") or "" end

local function low(s) return require("repouso_vaultnav").low(s) end -- 7.24: também "Á" → "á"

--- Esquece o índice da memória (os testes usam; o arquivo fica).
function Index.reset()
    st = { path = nil, dir = nil, notes = {}, unsaved = false, derived = nil }
end

--- 7.24: solta o índice se nada se perde com isso (o próximo uso lê o arquivo).
function Index.release()
    if not st.path or st.unsaved or Index.busy() then return false end
    Index.reset()
    return true
end

local function texts(t)
    local out = {}
    for _, v in ipairs(type(t) == "table" and t or {}) do if type(v) == "string" then out[#out + 1] = v end end
    return out
end

--- Lê o índice guardado em `path` (uma vez; `force` lê de novo).
function Index.load(path, force)
    if not path then return false end
    if st.path == path and not force then return true end
    if st.path and st.path ~= path and st.unsaved then pcall(Index.save) end -- 7.5.1: troca cofre ↔ locais
    st.path, st.notes, st.dir, st.unsaved, st.derived = path, {}, nil, false, nil
    local chunk = loadfile(path)
    if not chunk then return false end
    if setfenv then setfenv(chunk, {}) end
    local ok, t = pcall(chunk)
    if not ok or type(t) ~= "table" or t.version ~= Index.VERSION or type(t.notes) ~= "table" then return false end
    st.dir = type(t.dir) == "string" and t.dir or nil
    for rel, e in pairs(t.notes) do
        if type(rel) == "string" and type(e) == "table" then
            st.notes[rel] = { mtime = tonumber(e.mtime) or 0, size = tonumber(e.size) or 0, links = texts(e.links),
                out = texts(e.out), tags = texts(e.tags), aliases = texts(e.aliases) }
        end
    end
    -- as ligações já vieram resolvidas: só os mapas são refeitos
    st.derived = nil
    -- (7.24: um índice de antes tem as ligações com "Á" por resolver: de novo, sem reler as notas)
    st.resolved = t.fold == 1
    return true
end

---------------------------------------------------------------------------
-- leitura de uma nota: ligações, etiquetas e apelidos

local function strip(s)
    s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
    return s
end

-- "[a, b]" → { "a", "b" }; "a, b" → { "a", "b" }
local function splitList(v, by_space)
    local out = {}
    v = strip(v)
    if v == "" then return out end
    v = v:gsub("^%[", ""):gsub("%]$", "")
    for part in v:gmatch("[^,]+") do
        if by_space then
            for p in part:gmatch("%S+") do out[#out + 1] = strip(p) end
        else
            out[#out + 1] = strip(part)
        end
    end
    return out
end

--- As propriedades (--- … ---) no começo do texto: { tags = {}, aliases = {} } e o resto.
function Index.frontmatter(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    local res = { tags = {}, aliases = {} }
    if text:sub(1, 4) ~= "---\n" then return res, text end
    local t = text .. "\n"
    local stop = t:find("\n%-%-%-[ \t]*\n", 4) or t:find("\n%.%.%.[ \t]*\n", 4)
    if not stop then return res, text end
    local head = text:sub(5, stop)
    local body = t:sub(stop + 1):gsub("^[%-%.]+[ \t]*\n", "", 1)
    local key
    for line in (head .. "\n"):gmatch("(.-)\n") do
        local k, v = line:match("^([%w_%-]+)%s*:%s*(.-)%s*$")
        if k then
            k = k:lower()
            key = (k == "tags" or k == "tag") and "tags" or ((k == "aliases" or k == "alias") and "aliases") or nil
            if key and v ~= "" then
                for _, x in ipairs(splitList(v, key == "tags")) do res[key][#res[key] + 1] = x end
            end
        elseif key then
            local item = line:match("^%s*%-%s+(.-)%s*$")
            if item then
                res[key][#res[key] + 1] = strip(item)
            elseif line:match("%S") then
                key = nil
            end
        end
    end
    return res, body
end

local function addTag(list, seen, t)
    t = tostring(t or ""):gsub("^#", ""):gsub("/+$", "")
    if t == "" or t:match("^[%d/]+$") then return end
    local k = t:lower()
    if not seen[k] then seen[k] = true; list[#list + 1] = t end
end

--- Etiquetas (#etiqueta no texto e tags: das propriedades), sem repetir.
function Index.tagsOf(text)
    local fm, body = Index.frontmatter(text)
    local out, seen = {}, {}
    for _, t in ipairs(fm.tags) do addTag(out, seen, t) end
    local in_code = false
    for line in (body .. "\n"):gmatch("(.-)\n") do
        if line:match("^%s*```") or line:match("^%s*~~~") then
            in_code = not in_code
        elseif not in_code then
            -- sem código `assim` e sem [[ligações#título]]
            local l = " " .. require("repouso_markdown").near(line:gsub("`[^`]*`", " "), "]]"):gsub("%[%[.-%]%]", " ")
            for t in l:gmatch("%s#([%w_/%-\128-\255]+)") do addTag(out, seen, t) end
        end
    end
    return out, fm.aliases
end

--- Lê uma nota (o começo) e devolve a entrada do índice (sem out).
function Index.parse(text)
    local Nav = require("repouso_vaultnav")
    local links, seen = {}, {}
    for _, l in ipairs(Nav.links(text)) do
        local k = l.target:lower()
        if not seen[k] then seen[k] = true; links[#links + 1] = l.target end
    end
    local tags, aliases = Index.tagsOf(text)
    local al = {}
    for _, a in ipairs(aliases) do if a ~= "" then al[#al + 1] = a end end
    return { links = links, tags = tags, aliases = al }
end

---------------------------------------------------------------------------
-- mapas na memória (refeitos quando algo mudou, só quando alguém pergunta)

local function derive()
    if st.derived then return st.derived end
    local d = { lower = {}, base = {}, alias = {}, inl = {}, tags = nil }
    local rels = {}
    for rel in pairs(st.notes) do rels[#rels + 1] = rel end
    table.sort(rels)
    for _, rel in ipairs(rels) do
        local l = low(rel)
        d.lower[l] = rel
        local b = l:match("([^/]+)$")
        d.base[b] = d.base[b] or {}
        table.insert(d.base[b], rel)
    end
    for _, rel in ipairs(rels) do
        for _, a in ipairs(st.notes[rel].aliases or {}) do
            local k = low(a)
            if d.alias[k] == nil then d.alias[k] = rel end
        end
    end
    st.derived = d
    -- resolve de novo as ligações (as notas mudaram desde a última vez)
    if not st.resolved then
        for _, rel in ipairs(rels) do
            local e = st.notes[rel]
            local out, seen = {}, {}
            for _, target in ipairs(e.links or {}) do
                local to = Index.resolve(target, rel)
                if to and to ~= rel and not seen[to] then seen[to] = true; out[#out + 1] = to end
            end
            e.out = out
        end
        st.resolved = true
    end
    for _, rel in ipairs(rels) do
        for _, to in ipairs(st.notes[rel].out or {}) do
            if st.notes[to] then
                d.inl[to] = d.inl[to] or {}
                d.inl[to][rel] = true
            end
        end
    end
    return d
end

local function changed()
    st.derived, st.resolved, st.unsaved = nil, false, true
end

---------------------------------------------------------------------------
-- atualização aos poucos

--- O índice está em dia com `files` (o índice do Nav: { [rel] = {mtime, size} })?
function Index.fresh(dir, files)
    if st.dir ~= dir or type(files) ~= "table" then return false end
    for rel, f in pairs(files) do
        local e = st.notes[rel]
        if not e or e.mtime ~= (f.mtime or 0) or e.size ~= (f.size or 0) then return false end
    end
    for rel in pairs(st.notes) do if not files[rel] then return false end end
    return true
end

--- Relê as notas que mudaram (hora ou tamanho), até `opts.max_files` notas
--- e `opts.max_secs` segundos por vez; `opts.first`: esta nota antes das
--- outras; `opts.stop()`: true para parar já. Devolve { done, read,
--- pending, changed }. Com tudo em dia e algo mudado, grava o arquivo.
function Index.update(dir, files, opts)
    opts = opts or {}
    files = files or {}
    local max_files = opts.max_files or Index.CHUNK_FILES
    local max_secs = opts.max_secs or Index.CHUNK_SECS
    local removed = 0
    if st.dir ~= dir then
        st.dir, st.notes = dir, {}
        changed()
    end
    -- as que saíram da cópia
    for rel in pairs(st.notes) do
        if not files[rel] then st.notes[rel] = nil; removed = removed + 1 end
    end
    if removed > 0 then changed() end
    local pending = {}
    for rel, f in pairs(files) do
        local e = st.notes[rel]
        if not e or e.mtime ~= (f.mtime or 0) or e.size ~= (f.size or 0) then pending[#pending + 1] = rel end
    end
    table.sort(pending)
    if opts.first and files[opts.first] then
        for i, rel in ipairs(pending) do
            if rel == opts.first then table.remove(pending, i); table.insert(pending, 1, rel); break end
        end
    end
    local t0, read = clock(), 0
    for _, rel in ipairs(pending) do
        if read >= max_files or (read > 0 and clock() - t0 > max_secs) then break end
        if opts.stop and opts.stop() then break end
        local f = files[rel]
        local text = readHead(dir .. "/" .. rel) or ""
        local e = Index.parse(text)
        e.mtime, e.size, e.out = f.mtime or 0, f.size or 0, {}
        st.notes[rel] = e
        read = read + 1
        changed()
    end
    local left = #pending - read
    if left == 0 and st.unsaved then
        derive()
        Index.save()
    end
    return { done = left == 0, read = read, pending = left, changed = read + removed > 0 }
end

local function ser(v)
    if type(v) == "number" then return string.format("%d", v) end
    if type(v) == "string" then return string.format("%q", v) end
    local parts = {}
    for _, x in ipairs(v) do parts[#parts + 1] = string.format("%q", tostring(x)) end
    return "{" .. table.concat(parts, ",") .. "}"
end

--- Grava o índice (só se algo mudou). Devolve true se gravou.
function Index.save()
    if not st.path or not st.unsaved then return false end
    derive()
    local rows = {}
    for rel, e in pairs(st.notes) do
        rows[#rows + 1] = string.format("[%q]={mtime=%s,size=%s,links=%s,out=%s,tags=%s,aliases=%s},",
            rel, ser(e.mtime or 0), ser(e.size or 0), ser(e.links or {}), ser(e.out or {}), ser(e.tags or {}),
            ser(e.aliases or {}))
    end
    table.sort(rows)
    local data = "return {version=" .. Index.VERSION .. ",fold=1,dir=" .. string.format("%q", tostring(st.dir or ""))
        .. ",notes={\n" .. table.concat(rows, "\n") .. "\n}}\n"
    local d = st.path:match("^(.*)/[^/]*$")
    if d and lfs.attributes(d, "mode") ~= "directory" then
        local acc = d:sub(1, 1) == "/" and "" or "."
        for part in d:gmatch("[^/]+") do
            acc = acc .. "/" .. part
            if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
        end
    end
    local tmp = st.path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data)
    if not f:close() or not ok then os.remove(tmp); return false end
    if not os.rename(tmp, st.path) then os.remove(tmp); return false end
    st.unsaved = false
    Index.writes = (Index.writes or 0) + 1
    return true
end

---------------------------------------------------------------------------
-- perguntas (o índice responde sem ler as notas)

--- Para qual nota aponta [[target]] escrita em `from_rel`? A ordem do
--- gitnotes (caminho exato a partir da raiz, a mesma pasta, o caminho mais
--- curto), pelo mapa de nomes; por último, um apelido (aliases:).
function Index.resolve(target, from_rel)
    local d = derive()
    local t = low((tostring(target or ""):gsub("^/+", ""):gsub("%.[mM][dD]$", "")))
    if t == "" then return nil end
    local want = t .. ".md"
    if d.lower[want] then return d.lower[want] end
    local cands = {}
    for _, rel in ipairs(d.base[want:match("([^/]+)$")] or {}) do
        local l = low(rel)
        if l == want or l:sub(-(#want + 1)) == "/" .. want then cands[#cands + 1] = rel end
    end
    if #cands == 0 then return d.alias[t] end
    local here = low(parent(from_rel or ""))
    for _, rel in ipairs(cands) do
        if low(parent(rel)) == here then return rel end
    end
    table.sort(cands, function(a, b)
        if #a ~= #b then return #a < #b end
        return a < b
    end)
    return cands[1]
end

--- As notas que apontam para `rel` (lista de rels, na ordem do nome).
function Index.backlinks(rel)
    local d = derive()
    local out = {}
    for r in pairs(d.inl[rel] or {}) do out[#out + 1] = r end
    table.sort(out)
    return out
end

--- A entrada de uma nota (ou nil).
function Index.note(rel) return st.notes[rel] end

--- Quantas notas o índice tem.
function Index.count()
    local n = 0
    for _ in pairs(st.notes) do n = n + 1 end
    return n
end

--- Etiquetas com quantas notas cada uma tem (as de cima contam as de baixo:
--- "a" conta as notas com "a/b"), na ordem do nome: { {tag, count} }.
function Index.tags()
    local d = derive()
    if d.tags then return d.tags end
    local count, shown = {}, {}
    local rels = {}
    for rel in pairs(st.notes) do rels[#rels + 1] = rel end
    table.sort(rels)
    for _, rel in ipairs(rels) do
        local mine = {}
        for _, t in ipairs(st.notes[rel].tags or {}) do
            local acc
            for part in t:gmatch("[^/]+") do
                acc = acc and (acc .. "/" .. part) or part
                local k = acc:lower()
                if not mine[k] then
                    mine[k] = true
                    count[k] = (count[k] or 0) + 1
                    shown[k] = shown[k] or acc
                end
            end
        end
    end
    local list = {}
    for k, n in pairs(count) do list[#list + 1] = { tag = shown[k], count = n, key = k } end
    table.sort(list, function(a, b) return a.key < b.key end)
    d.tags = list
    return list
end

--- As notas com a etiqueta `tag` (ou uma abaixo dela: "a" pega "a/b").
function Index.notesWithTag(tag)
    local k = tostring(tag or ""):gsub("^#", ""):lower()
    local out = {}
    if k == "" then return out end
    for rel, e in pairs(st.notes) do
        for _, t in ipairs(e.tags or {}) do
            local l = t:lower()
            if l == k or l:sub(1, #k + 1) == k .. "/" then out[#out + 1] = rel; break end
        end
    end
    table.sort(out, function(a, b)
        local ta, tb = title(a):lower(), title(b):lower()
        if ta ~= tb then return ta < tb end
        return a < b
    end)
    return out
end

---------------------------------------------------------------------------
-- atualização em segundo plano, em pedaços

local running

--- Atualiza o índice aos poucos (pedaços de CHUNK_FILES notas ou CHUNK_SECS
--- segundos, com CHUNK_GAP entre eles). Para se o Kindle bloquear, se um
--- livro abrir ou se o plugin fechar. Devolve true se começou.
function Index.refresh(plugin, dir, path, done_cb)
    if not dir or not path then return false end
    local now = os.time()
    local Safe = require("repouso_safe")
    if running and Safe.since(running, now) < 120 then return false end
    local function blocked()
        if not plugin or plugin._closed or plugin._suspended or Safe.locking then return true end
        local okr, reading = pcall(function() return plugin.isReading and plugin:isReading() end)
        return okr and reading or false
    end
    if blocked() then return false end
    Index.load(path)
    local UIManager = require("ui/uimanager")
    running = now
    local files
    local function step()
        if blocked() then running = nil; return end
        running = os.time()
        Index.load(path) -- 7.5.1: as ligações das notas locais podem ter trocado o índice aberto
        -- a lista das notas, uma vez (o Nav guarda por 2 min)
        if not files then
            files = require("repouso_vaultnav").index(dir)
            if Index.fresh(dir, files) then running = nil; return end
            return UIManager:scheduleIn(Index.CHUNK_GAP, step)
        end
        local ok, res = pcall(Index.update, dir, files, { stop = blocked })
        if not ok then
            running = nil
            pcall(function() require("repouso_log").add("aviso", "índice do cofre: " .. tostring(res)) end)
            return
        end
        if res.done then
            running = nil
            if done_cb then pcall(done_cb, res) end
            return
        end
        UIManager:scheduleIn(Index.CHUNK_GAP, step)
    end
    UIManager:scheduleIn(Index.CHUNK_GAP, step)
    return true
end

--- Está atualizando em segundo plano?
function Index.busy() return running ~= nil end

--- O caminho do arquivo do índice deste plugin.
function Index.pathFor(plugin, is_local)
    local ok, d = pcall(plugin.icsDir, plugin)
    -- 7.5.1: as notas locais têm o índice delas
    return ok and d and (d .. (is_local and "/local-index.lua" or "/vault-index.lua")) or nil
end

return Index
