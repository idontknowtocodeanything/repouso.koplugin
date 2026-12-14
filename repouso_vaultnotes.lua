--[[--
6.6.1: as anotações do Obsidian no Kindle (página Notas do painel).

Lê e grava na cópia do cofre no Kindle (a pasta "Cofre do Obsidian"). A
sincronização (repouso_vault.lua) leva o que foi anotado aqui para o
Obsidian e traz o que mudou lá. Duas formas, escolhidas no menu:

- **uma nota só** (`obsidian_note`): a página mostra a nota; "Anotar"
  acrescenta uma linha com a hora no fim dela, embaixo do título do dia
  ("## 14/12/2026 · segunda", só quando muda o dia);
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
    PREVIEW_BYTES = 3072,    -- para a prévia, lê só o começo da nota
    PREVIEW_CHARS = 90,
    EXCERPT_CHARS = 600,     -- 6.6.2: o corpo da nota na lista (até umas linhas)
    TAIL_BYTES = 4096,       -- nota enorme: procura o título do dia só no fim
}

-- 6.6.2: dias da semana do título de cada dia na nota (sem depender do
-- idioma do sistema, que no Kindle costuma ser o inglês)
VaultNotes.WEEKDAYS = { "domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado" }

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

--- 6.6.2: o corpo da nota para a lista do painel, sem abri-la: as linhas
--- com texto (sem o título igual ao nome da nota), até EXCERPT_CHARS.
function VaultNotes.excerpt(text, name, max)
    max = max or VaultNotes.EXCERPT_CHARS
    local lines, size = {}, 0
    for i, b in ipairs(VaultNotes.blocks(text)) do
        local skip = i == 1 and b.heading and name and b.text:lower() == tostring(name):lower()
        if not skip and not b.text:match("^```") then
            lines[#lines + 1] = b.text
            size = size + #b.text + 1
            if size > max then break end
        end
    end
    if #lines == 0 then return nil end
    local s = table.concat(lines, "\n")
    if #s > max then
        s = s:sub(1, max):gsub("[\192-\255][\128-\191]*$", ""):gsub("%s+$", "") .. "…"
    end
    return s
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

--- Hora das anotações: "18:40" (o dia fica no título acima delas).
function VaultNotes.stamp(now)
    return os.date("%H:%M", now or os.time())
end

--- 6.6.2: o título de cada dia na nota: "## 14/12/2026 · segunda".
function VaultNotes.dayHeading(now)
    now = now or os.time()
    local wd = VaultNotes.WEEKDAYS[tonumber(os.date("%w", now)) + 1] or ""
    return "## " .. os.date("%d/%m/%Y", now) .. " · " .. wd
end

--- O último título "## …" do texto (ou nil).
function VaultNotes.lastHeading(text)
    local last
    for line in tostring(text or ""):gmatch("[^\n]+") do
        if line:match("^##%s") then last = line:gsub("%s+$", "") end
    end
    return last
end

--- A linha que "Anotar" acrescenta: "- 18:40 · texto" (as outras linhas do
--- texto ficam dentro do mesmo item da lista, recuadas).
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

--- O que vai depois de `cur` (o texto atual, ou só o fim dele): o título
--- do dia, se a última anotação não for de hoje, e a anotação.
function VaultNotes.addition(cur, entry, now)
    local head = VaultNotes.dayHeading(now)
    local pre = ""
    if cur ~= "" and cur:sub(-1) ~= "\n" then pre = "\n" end
    if VaultNotes.lastHeading(cur) == head then return pre .. entry end
    if cur ~= "" and not (cur .. pre):match("\n\n$") then pre = pre .. "\n" end
    return pre .. head .. "\n\n" .. entry
end

--- Acrescenta uma anotação no fim da nota, embaixo do título do dia (cria a
--- nota se não existir). Devolve true ou nil, erro.
function VaultNotes.append(dir, rel, text, now)
    local entry = VaultNotes.entry(text, now)
    if not entry then return nil, "anotação vazia" end
    local path = dir .. "/" .. rel
    local a = lfs.attributes(path)
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        -- nota enorme: lê só o fim e acrescenta sem reescrever o arquivo
        local f, err = io.open(path, "rb")
        if not f then return nil, tostring(err) end
        f:seek("end", -VaultNotes.TAIL_BYTES)
        local tail = f:read("*a") or ""
        f:close()
        f, err = io.open(path, "ab")
        if not f then return nil, tostring(err) end
        local ok, werr = f:write(VaultNotes.addition(tail, entry, now))
        local okc = f:close()
        if not ok or not okc then return nil, tostring(werr or "falha ao gravar") end
        return true
    end
    local cur = readAll(path)
    if not cur then cur = VaultNotes.template(VaultNotes.title(rel), now) end
    return VaultNotes.writeFile(path, cur .. VaultNotes.addition(cur, entry, now))
end

--- 6.6.2: o começo de uma nota nova (propriedades que o Obsidian mostra
--- e o título).
function VaultNotes.template(name, now)
    return "---\ncriada: " .. os.date("%Y-%m-%d", now or os.time()) .. "\norigem: Kindle\ntags:\n  - kindle\n---\n\n# "
        .. tostring(name or "") .. "\n"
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
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, VaultNotes.template(name, now))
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
                local head = readAll(sc.dir .. "/" .. it.rel, VaultNotes.PREVIEW_BYTES) or ""
                -- lido pela metade: sem a última linha (pode ter uma letra partida)
                if #head >= VaultNotes.PREVIEW_BYTES then head = head:match("^(.*\n)") or "" end
                it.preview = VaultNotes.preview(head)
                it.excerpt = VaultNotes.excerpt(head, it.name)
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
