--[[--
Nota do livro: lê (só leitura) a nota em Markdown que o plugin Tomedown
grava para cada livro, para mostrar grifos e anotações numa janela.

Nada aqui escreve arquivos nem usa a rede. O caminho da nota vem do
registro do próprio Tomedown (tomedown.exports[arquivo].base); se faltar,
procura na pasta pelas propriedades (title/author) do cabeçalho YAML.
]]

local lfs = require("libs/libkoreader-lfs")

local Notes = {}

local MAX_BYTES = 512 * 1024   -- uma nota maior que isso é lida até aqui
local MAX_ITEMS = 400          -- grifos mostrados no máximo
local MAX_SCAN = 800           -- arquivos .md olhados na busca de reserva
local SKIP_DIRS = { covers = true, drawings = true, snapshots = true }

Notes._cache = {}              -- arquivo do livro -> caminho da nota (ou false)

local function tomedownSettings()
    if not G_reader_settings then return {} end
    local ok, s = pcall(G_reader_settings.readSetting, G_reader_settings, "tomedown")
    return (ok and type(s) == "table") and s or {}
end

--- Pasta das notas do Tomedown (nil quando não existe).
function Notes.dir()
    local s = tomedownSettings()
    local dir = type(s.local_dir) == "string" and s.local_dir ~= "" and s.local_dir or nil
    if not dir then
        local okd, DataStorage = pcall(require, "datastorage")
        if okd and DataStorage then
            local base
            if DataStorage.getFullDataDir then
                local okf, d = pcall(DataStorage.getFullDataDir, DataStorage)
                base = okf and d or nil
            end
            if not base and DataStorage.getDataDir then
                local okg, d = pcall(DataStorage.getDataDir, DataStorage)
                base = okg and d or nil
            end
            if base then dir = base .. "/clipboard/tomedown" end
        end
    end
    if dir then dir = dir:gsub("/+$", "") end
    if dir and lfs.attributes(dir, "mode") == "directory" then return dir end
    return nil
end

local function isFile(p) return p and lfs.attributes(p, "mode") == "file" end

local function readHead(path, n)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(n)
    f:close()
    return s
end

local function unquote(v)
    v = (v or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local q = v:match('^"(.*)"$') or v:match("^'(.*)'$")
    if q then v = q:gsub('\\"', '"') end
    return v
end

--- Lê o cabeçalho YAML (só campos simples "chave: valor").
function Notes.frontmatter(s)
    local fm = {}
    if type(s) ~= "string" then return fm, s end
    s = s:gsub("^\239\187\191", ""):gsub("\r\n", "\n")
    local body_start = 1
    if s:sub(1, 4) == "---\n" then
        local e = s:find("\n%-%-%-%s*\n", 4) or s:find("\n%-%-%-%s*$", 4)
        if e then
            local block = s:sub(5, e)
            for line in block:gmatch("[^\n]+") do
                local k, v = line:match("^([%w_]+):%s*(.-)%s*$")
                if k and v ~= "" then fm[k] = unquote(v) end
            end
            body_start = (s:find("\n", e + 1, true) or #s) + 1
        end
    end
    return fm, s:sub(body_start)
end

local function norm(t)
    t = tostring(t or ""):lower()
    t = t:gsub("\226\128[\144-\191]", "")   -- travessões, aspas curvas, reticências
    t = t:gsub("\194[\160-\191]", "")         -- espaço fixo, «», ¡, ¿
    t = t:gsub("[%s%p]+", "")
    return t
end

--- Encontra a nota de um livro: caminho ou nil.
--- meta: { title=, author= } (opcional, para a busca de reserva).
function Notes.find(file, meta)
    if not file then return nil end
    local cached = Notes._cache[file]
    if cached ~= nil then
        if cached and isFile(cached) then return cached end
        if cached == false then return nil end
    end
    local dir = Notes.dir()
    if not dir then return nil end
    -- caminho exato que o Tomedown registrou para o livro
    local rec = tomedownSettings().exports
    rec = type(rec) == "table" and rec[file] or nil
    if type(rec) == "table" and type(rec.base) == "string" and rec.base ~= "" then
        local p = dir .. "/" .. rec.base .. ".md"
        if isFile(p) then Notes._cache[file] = p; return p end
        local leaf = rec.base:match("([^/]+)$")
        if leaf and isFile(dir .. "/" .. leaf .. ".md") then
            Notes._cache[file] = dir .. "/" .. leaf .. ".md"
            return Notes._cache[file]
        end
    end
    -- reserva: o título (e autor) do cabeçalho de cada nota
    meta = meta or {}
    local want_t, want_a = norm(meta.title), norm(meta.author)
    if want_t == "" then Notes._cache[file] = false; return nil end
    local seen, found = 0, nil
    local function scan(d, depth)
        if found or seen >= MAX_SCAN then return end
        local okd, iter, state = pcall(lfs.dir, d)
        if not okd then return end
        for name in iter, state do
            if found or seen >= MAX_SCAN then break end
            if name ~= "." and name ~= ".." and name:sub(1, 1) ~= "." then
                local p = d .. "/" .. name
                local mode = lfs.attributes(p, "mode")
                if mode == "directory" then
                    if depth < 3 and not SKIP_DIRS[name:lower()] then scan(p, depth + 1) end
                elseif mode == "file" and name:match("%.md$") and not name:match("^00 %- ") then
                    seen = seen + 1
                    local fm = Notes.frontmatter(readHead(p, 2048) or "")
                    if fm.tomedown and norm(fm.title) == want_t
                            and (want_a == "" or fm.author == nil or norm(fm.author) == want_a) then
                        found = p
                    end
                end
            end
        end
    end
    scan(dir, 1)
    Notes._cache[file] = found or false
    return found
end

function Notes.forget() Notes._cache = {} end

local function clean(t)
    t = t or ""
    t = t:gsub("%^[%w%-]+%s*$", "")                    -- ^hl-xxxx
    t = t:gsub("!%[[^%]]*%]%([^%)]*%)", "")            -- imagens
    t = t:gsub("%[%[[^%]|]*|([^%]]*)%]%]", "%1")       -- [[alvo|texto]]
    t = t:gsub("%[%[([^%]]*)%]%]", "%1")               -- [[alvo]]
    t = t:gsub("%[([^%]]*)%]%([^%)]*%)", "%1")         -- [texto](url)
    t = t:gsub("%[%^[^%]]*%]", "")                     -- [^1]
    t = t:gsub("==", "")
    t = t:gsub("%*%*", ""):gsub("__", "")
    t = t:gsub("%f[%w%*]%*([^%*]+)%*", "%1")
    t = t:gsub("^%*(.-)%*$", "%1")
    t = t:gsub("<!%-%-.-%-%->", "")
    t = t:gsub("^%s+", ""):gsub("%s+$", "")
    return t
end
Notes.clean = clean

--- Interpreta o texto de uma nota do Tomedown.
--- Devolve { title, author, status, progress, highlights, special,
---           mynotes, sections = { { title, items = { {quote, page, note, special} } } } }
function Notes.parse(s)
    local fm, rest = Notes.frontmatter(s or "")
    local note = {
        title = fm.title, author = fm.author, status = fm.status, progress = fm.progress,
        highlights = tonumber(fm.highlights), special = tonumber(fm.special),
        rating = tonumber(fm.rating), sections = {}, count = 0,
    }
    rest = rest or ""
    -- "Minhas notas": o texto livre acima da zona gerada
    local zb = rest:find("<!%-%- tomedown:begin")
    local mine, body = nil, rest
    if zb then
        mine = rest:sub(1, zb - 1)
        body = rest:sub(zb)
    end
    if mine then
        local lines = {}
        for line in (mine .. "\n"):gmatch("([^\n]*)\n") do
            if not line:find("tomedown:notes", 1, true) then table.insert(lines, line) end
        end
        local txt = table.concat(lines, "\n"):gsub("<!%-%-.-%-%->", "")
        txt = txt:gsub("^%s+", ""):gsub("%s+$", "")
        if txt ~= "" then note.mynotes = txt end
    end

    local seen_title = false
    local sec, item
    local in_callout = false
    local function newItem()
        item = { quote_lines = {} }
        table.insert(sec.items, item)
        note.count = note.count + 1
    end
    for raw in (body .. "\n"):gmatch("([^\n]*)\n") do
        if note.count >= MAX_ITEMS then break end
        local line = raw:gsub("\r$", "")
        local h_level, h_text = line:match("^(#+)%s+(.-)%s*$")
        if line:find("tomedown:end", 1, true) then break end
        if h_level then
            in_callout = false
            if not seen_title and #h_level == 1 then
                seen_title = true
            elseif seen_title and (sec or #h_level <= 2) then
                sec = { title = clean(h_text), items = {} }
                table.insert(note.sections, sec)
                item = nil
            end
        elseif sec then
            local kind = line:match("^>%s*%[!([%w%-]+)%][%-+]?")
            if kind then
                kind = kind:lower()
                in_callout = true
                if kind == "note" and item then
                    item.in_note = true
                else
                    newItem()
                    item.special = (kind == "highlight" or kind == "important") or nil
                end
                local after = clean(line:gsub("^>%s*%[![^%]]+%][%-+]?%s*", ""))
                if after ~= "" and kind ~= "note" and not after:lower():match("^%a+$") then
                    table.insert(item.quote_lines, after)
                end
            elseif line:match("^>") then
                local t = line:gsub("^>%s?", "")
                if not in_callout and (not item or item.page or item.note) then newItem() end
                if not item then newItem() end
                if t:match("^%s*$") then
                    if item.in_note then item.note = (item.note or "") .. "\n" else
                        table.insert(item.quote_lines, "") end
                elseif item.in_note then
                    local c = clean(t:gsub("^%-%s+", ""))
                    if c ~= "" then item.note = item.note and (item.note .. "; " .. c) or c end
                else
                    if t:find("⭐", 1, true) then item.special = true; t = t:gsub("⭐%s*", "") end
                    table.insert(item.quote_lines, clean(t))
                end
            elseif line:match("^%-%s+%*%*[^%*]+%*%*") then
                in_callout = false
                -- metadados sem citação antes (ex.: nota manuscrita): item próprio
                if not item or item.page then newItem() end
                local pg = line:match("^%-%s+%*%*[^%d%*]*(%d+)[^%*]*%*%*")
                item.page = item.page or pg or line:match("^%-%s+%*%*([^%*]+)%*%*")
            elseif line:match("^%s+%-%s+%*%*[^%*]-%*%*") and item then
                local label, v = line:match("^%s+%-%s+%*%*([^%*]-)%*%*%s*[—%-:]*%s*(.*)$")
                if label and not label:find(":%s*$") then
                    v = clean(v)
                    if v ~= "" then item.note = item.note and (item.note .. " " .. v) or v end
                end
            elseif line:match("^%s*$") then
                in_callout = false
                if item then item.in_note = nil end
            end
        end
    end
    -- arruma os itens: junta as linhas, descarta vazios
    for _, s2 in ipairs(note.sections) do
        local keep = {}
        for _, it in ipairs(s2.items) do
            local q = table.concat(it.quote_lines, "\n"):gsub("\n\n+", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
            q = q:gsub("^[“\"](.*)[”\"]$", "%1")
            if it.note then it.note = it.note:gsub("%s+$", ""):gsub("^%s+", "") end
            local n = (it.note and it.note ~= "") and it.note or nil
            if q ~= "" or n then
                table.insert(keep, { quote = q ~= "" and q or nil, page = it.page, note = n, special = it.special })
            end
        end
        s2.items = keep
    end
    local secs = {}
    for _, s2 in ipairs(note.sections) do
        if #s2.items > 0 then table.insert(secs, s2) end
    end
    note.sections = secs
    return note
end

--- Lê e interpreta a nota de um livro. Devolve note, path (ou nil).
function Notes.load(file, meta)
    local path = Notes.find(file, meta)
    if not path then return nil end
    local s = readHead(path, MAX_BYTES)
    if not s then return nil end
    local ok, note = pcall(Notes.parse, s)
    if not ok then return nil end
    note.path = path
    return note, path
end

return Notes
