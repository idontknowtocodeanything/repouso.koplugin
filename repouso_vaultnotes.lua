--[[--
6.6.1: as anotações do Obsidian no Kindle (página Notas do painel).

Lê e grava na cópia do cofre no Kindle (a pasta "Cofre do Obsidian"). A
sincronização (repouso_vault.lua) leva o que foi anotado aqui para o
Obsidian e traz o que mudou lá. Duas formas, escolhidas no menu:

- **uma nota só** (`obsidian_note`): a página mostra a nota; "Anotar"
  acrescenta uma linha com a data no fim dela;
- **uma pasta** (a do cofre inteiro ou uma subpasta): a página lista as
  notas mais recentes; "+ Nova nota" cria uma.

Toda gravação é inteira ou nada (arquivo temporário e troca de nome): o
Kindle nunca fica com uma nota pela metade. Nada aqui roda no bloqueio.
]]
local lfs = require("libs/libkoreader-lfs")

local VaultNotes = {
    MAX_LIST = 12,           -- notas na página (as mais recentes)
    MAX_READ = 512 * 1024,   -- notas maiores: só o começo na janela
    MAX_EDIT = 48 * 1024,    -- acima disso, só "Anotar" (o teclado do Kindle fica lento)
    PREVIEW_BYTES = 2048,    -- para a linha de prévia, lê só o começo da nota
    PREVIEW_CHARS = 90,
}

local function readAll(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or "*a")
    f:close()
    return s
end

local function mkdirs(path)
    local acc = path:sub(1, 1) == "/" and "" or "."
    for part in path:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        if lfs.attributes(acc, "mode") ~= "directory" then lfs.mkdir(acc) end
    end
end

--- Grava inteiro ou nada. Devolve true ou nil, erro.
function VaultNotes.writeFile(path, data)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, tostring(err) end
    local ok, werr = f:write(data)
    local okc = f:close()
    if not ok or not okc then os.remove(tmp); return nil, tostring(werr or "falha ao gravar") end
    -- a troca de nome substitui a nota antiga de uma vez (sem um instante
    -- em que ela não existe); só se o sistema recusar, apaga antes
    local okr, rerr = os.rename(tmp, path)
    if not okr then
        os.remove(path)
        okr, rerr = os.rename(tmp, path)
    end
    if not okr then os.remove(tmp); return nil, tostring(rerr) end
    return true
end

--- Onde estão as notas: { dir, note (nome do arquivo ou nil), cloud } ou nil.
function VaultNotes.scope(plugin)
    local dir = plugin and plugin:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then return nil end
    local note = plugin:getSetting("obsidian_note")
    if type(note) ~= "string" or not note:lower():match("%.md$") or note:find("/", 1, true) then note = nil end
    local cloud = plugin.vaultCloudRef and plugin:vaultCloudRef() or nil
    return { dir = (dir:gsub("/+$", "")), note = note, cloud = cloud }
end

--- "pasta/Minha nota.md" → "Minha nota"
function VaultNotes.title(rel)
    return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", ""))
end

--- Tira o cabeçalho de propriedades (--- … ---) do começo da nota.
function VaultNotes.body(text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text:sub(1, 4) == "---\n" then
        local stop = text:find("\n%-%-%-%s*\n", 4)
        if stop then
            local after = text:find("\n", stop + 1)
            text = after and text:sub(after + 1) or ""
        end
    end
    return text
end

--- Uma linha de Markdown como texto simples ("- [ ] x" → "○ x").
function VaultNotes.plain(line)
    local s = tostring(line or "")
    s = s:gsub("^%s*[-*+]%s+%[[xX]%]%s*", "✓ "):gsub("^%s*[-*+]%s+%[ %]%s*", "○ ")
    s = s:gsub("^%s*[-*+]%s+", "• "):gsub("^#+%s*", "")
    s = s:gsub("%[%[([^%]|]-)|([^%]]-)%]%]", "%2"):gsub("%[%[([^%]]-)%]%]", "%1")
    s = s:gsub("%*%*(.-)%*%*", "%1"):gsub("==(.-)==", "%1")
    return s
end

--- Primeira linha com texto (para a lista), sem Markdown e curta.
function VaultNotes.preview(text)
    for line in (VaultNotes.body(text) .. "\n"):gmatch("(.-)\n") do
        local p = VaultNotes.plain(line):gsub("^%s+", ""):gsub("%s+$", "")
        if p ~= "" and not p:match("^```") then
            if #p > VaultNotes.PREVIEW_CHARS then
                -- corta num espaço, sem partir uma letra acentuada
                local cut = p:sub(1, VaultNotes.PREVIEW_CHARS):match("^(.*)%s") or p:sub(1, VaultNotes.PREVIEW_CHARS)
                cut = cut:gsub("[\192-\255][\128-\191]*$", "")
                p = cut .. "…"
            end
            return p
        end
    end
    return nil
end

--- Blocos para mostrar: { text, heading = true|nil } (linhas vazias separam).
function VaultNotes.blocks(text)
    local out = {}
    for line in (VaultNotes.body(text) .. "\n"):gmatch("(.-)\n") do
        local heading = line:match("^#+%s") ~= nil
        local p = VaultNotes.plain(line):gsub("%s+$", "")
        if p:match("%S") then out[#out + 1] = { text = p, heading = heading or nil } end
    end
    return out
end

--- As notas da pasta, as mais recentes primeiro: { rel, name, mtime, size }.
function VaultNotes.list(dir, max)
    local Vault = require("repouso_vault")
    local files = Vault.listLocal(dir)
    local list = {}
    for rel, e in pairs(files) do
        if rel ~= Vault.CONFIG then
            list[#list + 1] = { rel = rel, name = VaultNotes.title(rel), mtime = e.mtime or 0, size = e.size or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        return a.rel < b.rel
    end)
    local total = #list
    for i = #list, (max or VaultNotes.MAX_LIST) + 1, -1 do list[i] = nil end
    return list, total
end

--- Texto da nota (ou nil). Notas enormes: só o começo.
function VaultNotes.read(dir, rel)
    return readAll(dir .. "/" .. rel, VaultNotes.MAX_READ)
end

--- Data das anotações: "14/12 18:40".
function VaultNotes.stamp(now)
    return os.date("%d/%m %H:%M", now or os.time())
end

--- A linha que "Anotar" acrescenta: "- 14/12 18:40 · texto" (as outras
--- linhas do texto ficam dentro do mesmo item da lista).
function VaultNotes.entry(text, now)
    local t = tostring(text or ""):gsub("\r\n", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    if t == "" then return nil end
    local first = true
    local out = {}
    for line in (t .. "\n"):gmatch("(.-)\n") do
        if first then
            out[#out + 1] = "- " .. VaultNotes.stamp(now) .. " · " .. line
            first = false
        else
            out[#out + 1] = "  " .. line
        end
    end
    return table.concat(out, "\n") .. "\n"
end

--- Acrescenta uma anotação no fim da nota (cria a nota se não existir).
--- Devolve true ou nil, erro.
function VaultNotes.append(dir, rel, text, now)
    local entry = VaultNotes.entry(text, now)
    if not entry then return nil, "anotação vazia" end
    local path = dir .. "/" .. rel
    local a = lfs.attributes(path)
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        -- nota enorme: acrescenta sem reescrever o arquivo inteiro
        local f, err = io.open(path, "ab")
        if not f then return nil, tostring(err) end
        f:write("\n" .. entry)
        f:close()
        return true
    end
    local cur = readAll(path) or ""
    if cur ~= "" and cur:sub(-1) ~= "\n" then cur = cur .. "\n" end
    return VaultNotes.writeFile(path, cur .. entry)
end

--- Nome de arquivo seguro para o cartão do Kindle (FAT32) e para o Obsidian.
function VaultNotes.safeName(title)
    local t = tostring(title or ""):gsub("[%c]", " "):gsub('[\\/:%*%?"<>|#%^%[%]]', " ")
    t = t:gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if #t > 80 then
        t = t:sub(1, 80):gsub("[\192-\255][\128-\191]*$", ""):gsub("%s+$", "")
    end
    return t
end

--- Cria uma nota nova na raiz da pasta. Devolve o caminho relativo ou nil, erro.
function VaultNotes.create(dir, title, now)
    local name = VaultNotes.safeName(title)
    if name == "" then name = "Anotação " .. os.date("%Y-%m-%d %H%M", now or os.time()) end
    local rel = name .. ".md"
    local i = 2
    while lfs.attributes(dir .. "/" .. rel, "mode") do
        rel = string.format("%s %d.md", name, i)
        i = i + 1
    end
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, "# " .. name .. "\n\n")
    if not ok then return nil, err end
    return rel
end

--- Troca o texto inteiro da nota (Editar). Devolve true ou nil, erro.
function VaultNotes.save(dir, rel, text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text ~= "" and text:sub(-1) ~= "\n" then text = text .. "\n" end
    return VaultNotes.writeFile(dir .. "/" .. rel, text)
end

--- Pode abrir no teclado para editar? (notas grandes: só Anotar)
function VaultNotes.editable(dir, rel)
    local a = lfs.attributes(dir .. "/" .. rel)
    return not a or (a.size or 0) <= VaultNotes.MAX_EDIT
end

--- Tudo o que a página Notas mostra. Só lê arquivos pequenos (o começo de
--- cada nota da lista) e o resumo dos plugins já guardado por alguns minutos.
function VaultNotes.pageData(plugin, now)
    now = now or os.time()
    local data = {}
    local sc = VaultNotes.scope(plugin)
    if sc then
        data.configured = true
        data.cloud = sc.cloud and (sc.cloud.name or sc.cloud.address) or nil
        data.where = sc.cloud and plugin.vaultRemoteText and plugin:vaultRemoteText() or nil
        data.status = plugin.vaultStatus and plugin:vaultStatus(now) or nil
        if sc.note then
            data.mode = "note"
            local text = VaultNotes.read(sc.dir, sc.note)
            data.note = { rel = sc.note, name = VaultNotes.title(sc.note), missing = text == nil,
                blocks = VaultNotes.blocks(text or "") }
        else
            data.mode = "folder"
            local list, total = VaultNotes.list(sc.dir)
            for _, it in ipairs(list) do
                it.preview = VaultNotes.preview(readAll(sc.dir .. "/" .. it.rel, VaultNotes.PREVIEW_BYTES) or "")
                it.when = os.date("%Y%m%d", it.mtime) == os.date("%Y%m%d", now) and os.date("%H:%M", it.mtime)
                    or os.date("%d/%m", it.mtime)
            end
            data.list, data.total = list, total
        end
    end
    -- os outros plugins (X-Ray, Page Scrubber, salvas), do mesmo resumo da linha do painel
    local okp, sum = pcall(function()
        local okb, book = pcall(require("repouso_bookadvisor").current, plugin.ui)
        return require("repouso_plugins").summary(plugin, okb and book or nil, now)
    end)
    if okp and type(sum) == "table" then data.plugins = sum end
    return data
end

return VaultNotes
