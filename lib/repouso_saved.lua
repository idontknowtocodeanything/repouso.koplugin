--[[--
Notícias salvas para ler depois (5.1).

"Salvar" na janela da notícia grava uma nota em Markdown, com propriedades
no formato do Obsidian (title, source, url, published, saved, tags), numa
pasta escolhida: por padrão koreader/repouso/salvas; pode ser uma pasta do
cofre do Obsidian sincronizada com o Kindle (Syncthing, cabo...).

A nota é o próprio "ler depois": a lista das salvas lê os arquivos .md, que
continuam legíveis sem internet mesmo depois que a notícia sai do feed.
O Repouso só apaga uma nota quando você pede (botão Apagar, com confirmação).
]]
local lfs = require("libs/libkoreader-lfs")

local Saved = {}

Saved.MAX = 200          -- entradas na lista das salvas (as notas continuam na pasta)
Saved.NAME_MAX = 80      -- bytes do título no nome do arquivo

local function dataDir()
    local ok, DataStorage = pcall(require, "datastorage")
    return ok and DataStorage:getDataDir() or "."
end

function Saved.defaultDir()
    return dataDir() .. "/repouso/salvas"
end

function Saved.dir(plugin)
    local d = plugin and plugin:getSetting("news_save_dir")
    if type(d) == "string" and d ~= "" then return (d:gsub("/+$", "")) end
    -- 6.6: cofre sincronizado com o servidor: as salvas entram nele (e sobem)
    local v = plugin and plugin.vaultCloudRef and plugin:vaultCloudRef() and plugin:getSetting("obsidian_vault")
    if type(v) == "string" and v ~= "" then return (v:gsub("/+$", "")) .. "/Para ler depois" end
    return Saved.defaultDir()
end

--- Corta um texto em até `n` bytes sem partir um caractere UTF-8.
local function cutUtf8(s, n)
    if #s <= n then return s end
    local i = n
    while i > 0 do
        local b = s:byte(i + 1)
        if not b or b < 0x80 or b >= 0xC0 then break end
        i = i - 1
    end
    return s:sub(1, i)
end

--- Nome de arquivo seguro (FAT do Kindle e Obsidian): "AAAA-MM-DD Título.md".
function Saved.fileName(it, now)
    local title = tostring(it and it.title or "")
    title = title:gsub("[%c/\\:%*%?\"<>|#%^%[%]]", " "):gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    title = cutUtf8(title, Saved.NAME_MAX):gsub("[%s%.]+$", "")
    if title == "" then title = "Notícia" end
    return os.date("%Y-%m-%d", tonumber(it and it.time) or now or os.time()) .. " " .. title .. ".md"
end

local function yamlString(s)
    s = tostring(s or ""):gsub("[%c]", " ")
    return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
end

local function isoDate(t)
    return t and os.date("%Y-%m-%dT%H:%M", t) or nil
end

--- 6.5: um parágrafo da notícia como texto, não como Markdown: no Obsidian,
--- "# ..." virava título, "> ..." citação, "- ..." lista, "[[...]]" um link
--- para uma nota que não existe e "%%...%%" um comentário escondido.
function Saved.escape(para)
    para = para:gsub("%[%[", "\\[\\["):gsub("%%%%", "\\%%\\%%")
    if para:match("^[#>%-%+%*=|]") then
        para = "\\" .. para
    else
        para = para:gsub("^(%d+)([%.%)])", "%1\\%2")
    end
    return para
end

--- O contrário de Saved.escape (ao reler a nota no Kindle).
function Saved.unescape(line)
    line = line:gsub("^\\([#>%-%+%*=|])", "%1"):gsub("^(%d+)\\([%.%)])", "%1%2")
    return (line:gsub("\\%[\\%[", "[["):gsub("\\%%\\%%", "%%%%"))
end

--- Texto da nota em Markdown.
function Saved.markdown(it, body, full, now, comment)
    local out = { "---" }
    out[#out + 1] = "title: " .. yamlString(it.title)
    if it.feed and it.feed ~= "" then out[#out + 1] = "source: " .. yamlString(it.feed) end
    if it.link and it.link ~= "" then out[#out + 1] = "url: " .. yamlString(it.link) end
    if it.time then out[#out + 1] = "published: " .. isoDate(tonumber(it.time)) end
    out[#out + 1] = "saved: " .. isoDate(now or os.time())
    out[#out + 1] = "tags:"
    out[#out + 1] = "  - noticia"
    out[#out + 1] = "---"
    out[#out + 1] = ""
    out[#out + 1] = "# " .. tostring(it.title or ""):gsub("[%c]", " ")
    out[#out + 1] = ""
    -- 5.3: o seu comentário, num destaque do Obsidian logo abaixo do título
    comment = type(comment) == "string" and comment:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if comment ~= "" then
        out[#out + 1] = "> [!note] Meu comentário"
        for cl in (comment .. "\n"):gmatch("(.-)\n") do out[#out + 1] = "> " .. cl end
        out[#out + 1] = ""
    end
    for raw in tostring(body or ""):gmatch("[^\n]+") do
        local para = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if para ~= "" then
            out[#out + 1] = Saved.escape(para)
            out[#out + 1] = ""
        end
    end
    if not full then
        out[#out + 1] = "_Só o resumo: o texto completo não foi baixado._"
        out[#out + 1] = ""
    end
    if it.link and it.link ~= "" then
        out[#out + 1] = "[Notícia original]("
            .. it.link:gsub("[%s%)]", function(ch) return string.format("%%%02X", ch:byte()) end)
            .. ")"
    end
    return table.concat(out, "\n") .. "\n"
end

--- Texto para ler de volta: sem as propriedades, o título e o link.
function Saved.bodyOf(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    local rest = text:match("^%-%-%-\n.-\n%-%-%-\n(.*)$") or text
    local title, paras, full = nil, {}, true
    local comment, in_comment = {}, false
    for raw in (rest .. "\n"):gmatch("([^\n]*)\n") do
        local line = raw:gsub("%s+$", "")
        -- a linha em branco depois do destaque encerra o comentário
        if in_comment and not line:match("^>") then in_comment = false end
        local is_link = line:match("^%[Notícia original%]%(") ~= nil -- o link fica de fora do texto
        if not title and line:match("^# ") then
            title = line:sub(3)
        elseif #paras == 0 and #comment == 0 and not in_comment and line == "> [!note] Meu comentário" then
            in_comment = true -- o comentário: destaque logo abaixo do título
        elseif in_comment and line:match("^>") then
            comment[#comment + 1] = (line:gsub("^>%s?", ""))
        elseif line == "_Só o resumo: o texto completo não foi baixado._" then
            full = false
        elseif line ~= "" and not is_link then
            paras[#paras + 1] = Saved.unescape(line)
        end
    end
    local c = table.concat(comment, "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return table.concat(paras, "\n"), title, full, c ~= "" and c or nil
end

local function mkdirs(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local cur = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        cur = cur .. "/" .. part
        if lfs.attributes(cur, "mode") ~= "directory" then
            local ok, err = lfs.mkdir(cur)
            if not ok and lfs.attributes(cur, "mode") ~= "directory" then return nil, err end
        end
    end
    return true
end

local function writeFile(path, data)
    local tmp = path .. ".tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, err end
    local ok, werr = f:write(data)
    local Safe = require("repouso_safe")
    -- 7.19: a pasta pode ser a do cofre, que sobe para o servidor
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end
    local okc, cerr = f:close() -- com o disco cheio, quem falha é o close
    if not ok or not okc then os.remove(tmp); return nil, werr or cerr end
    -- a troca de nome substitui de uma vez; só se o sistema recusar, apaga antes
    local okr, rerr = os.rename(tmp, path)
    if not okr then os.remove(path); okr, rerr = os.rename(tmp, path) end
    if not okr then os.remove(tmp); return nil, rerr end
    pcall(Safe.syncDirs, { [path:match("^(.*)/[^/]*$") or "."] = true })
    return true
end

local function index(plugin)
    local cur = plugin:getSetting("news_saved")
    return type(cur) == "table" and cur or {}
end

local function keyOf(it)
    return require("repouso_rss").newsKey(it)
end

function Saved.entry(plugin, it)
    local key = keyOf(it)
    if key == "" then return nil end
    for _, e in ipairs(index(plugin)) do
        if e.key == key then return e end
    end
end

function Saved.isSaved(plugin, it)
    local e = Saved.entry(plugin, it)
    return e ~= nil and lfs.attributes(e.path or "", "mode") == "file"
end

--- Grava a nota e põe na lista. Devolve o caminho, ou nil e o motivo.
function Saved.save(plugin, it, body, full, now, comment)
    now = now or os.time()
    local key = keyOf(it)
    if key == "" or not it.title then return nil, "notícia sem título" end
    local dir = Saved.dir(plugin)
    local okd, derr = mkdirs(dir)
    if not okd then return nil, "não deu para criar a pasta: " .. tostring(derr) end
    local old = Saved.entry(plugin, it)
    -- a nota antiga foi apagada ou movida por fora: grava uma nova na pasta atual
    if old and lfs.attributes(old.path or "", "mode") ~= "file" then old = nil end
    local path = old and old.path or (dir .. "/" .. Saved.fileName(it, now))
    if not old and lfs.attributes(path, "mode") then
        -- outra notícia com o mesmo título no mesmo dia
        local base = path:sub(1, -4)
        for n = 2, 99 do
            path = string.format("%s (%d).md", base, n)
            if not lfs.attributes(path, "mode") then break end
        end
    end
    local okw, werr = writeFile(path, Saved.markdown(it, body, full, now, comment))
    if not okw then return nil, "não deu para gravar: " .. tostring(werr) end
    local list = { { key = key, path = path, title = it.title, feed = it.feed, time = it.time, saved = now } }
    for _, e in ipairs(index(plugin)) do
        if e.key ~= key and #list < Saved.MAX then list[#list + 1] = e end
    end
    plugin:setSetting("news_saved", list)
    return path
end

--- As salvas cujo arquivo ainda existe, da mais recente para a mais antiga.
--- Notas apagadas ou movidas por fora saem da lista.
function Saved.list(plugin)
    local out, changed = {}, false
    for _, e in ipairs(index(plugin)) do
        if type(e) == "table" and e.path and lfs.attributes(e.path, "mode") == "file" then
            out[#out + 1] = e
        else
            changed = true
        end
    end
    if changed then plugin:setSetting("news_saved", #out > 0 and out or nil) end
    return out
end

function Saved.read(e)
    local f = e and e.path and io.open(e.path, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return Saved.bodyOf(text)
end

--- 5.2: a pasta aceita gravar? (cria, grava e apaga um arquivo de teste)
function Saved.writable(plugin)
    local dir = Saved.dir(plugin)
    local okd, derr = mkdirs(dir)
    if not okd then return nil, "não deu para criar a pasta: " .. tostring(derr) end
    local probe = dir .. "/.repouso-teste"
    local okw, werr = writeFile(probe, "teste")
    os.remove(probe)
    if not okw then return nil, "não deu para gravar: " .. tostring(werr) end
    return dir
end

--- Apaga a nota (só pelo botão Apagar, com confirmação) e tira da lista.
function Saved.remove(plugin, key)
    local list = {}
    for _, e in ipairs(index(plugin)) do
        if e.key == key then
            if e.path then os.remove(e.path) end
        else
            list[#list + 1] = e
        end
    end
    plugin:setSetting("news_saved", #list > 0 and list or nil)
end

return Saved
