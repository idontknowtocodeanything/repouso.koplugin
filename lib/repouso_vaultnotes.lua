--[[--
6.6.1: as anotações do Obsidian no Kindle (página Notas do painel).

Lê e grava na cópia do cofre no Kindle (a pasta "Cofre do Obsidian"). A
sincronização (repouso_vault.lua) leva o que foi anotado aqui para o
Obsidian e traz o que mudou lá. Duas formas, escolhidas no menu:

- **uma nota só** (`obsidian_note`): a página mostra a nota; "Anotar"
  acrescenta o texto no fim dela, sem data nem hora;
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
    TAIL_BYTES = 4096,       -- nota enorme: lê só o fim para acrescentar
    VIEW_BLOCKS = 150,       -- 7.0: parágrafos na área de leitura da página (o resto, ao abrir)
    -- 7.0: a nota escolhida na página e o trecho visto: { rel, page, mtime }
    -- (só na memória: some ao reiniciar o KOReader)
    view = {},
}

-- 6.6.2: dias da semana do título de cada dia na nota (sem depender do
-- idioma do sistema, que no Kindle costuma ser o inglês)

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
--- 7.24: `from`: um arquivo que vem antes de `data` (copiado aos pedaços).
function VaultNotes.writeFile(path, data, from)
    local dir = path:match("^(.*)/[^/]*$")
    if dir then mkdirs(dir) end
    local tmp = path .. ".repouso-tmp"
    local f, err = io.open(tmp, "wb")
    if not f then return nil, tostring(err) end
    local ok, werr = true, nil
    if from then
        local src = io.open(from, "rb")
        local left = src and src:seek("end")
        ok = left and src:seek("set") and true
        while ok and left > 0 do
            local part = src:read(math.min(left, 65536))
            if not part then ok = false; break end
            left = left - #part
            ok, werr = f:write(part)
        end
        if src then src:close() end
    end
    if ok then ok, werr = f:write(data) end
    local Safe = require("repouso_safe")
    if ok and Safe.syncFile then ok = Safe.syncFile(f) end -- 7.19: uma queda de energia não corta a nota
    local okc = f:close()
    if not ok or not okc then os.remove(tmp); return nil, tostring(werr or "falha ao gravar") end
    -- a troca de nome substitui a nota antiga de uma vez (sem um instante
    -- em que ela não existe); só se o sistema recusar, apaga antes
    local okr, rerr = os.rename(tmp, path)
    if not okr and from then -- sem a troca de nome: só acrescenta, sem apagar nada
        os.remove(tmp)
        f = io.open(path, "ab")
        okr = f and f:write(data)
        okr = f and f:close() and okr
        if not okr then return nil, tostring(rerr) end
    end
    if not okr then
        os.remove(path)
        okr, rerr = os.rename(tmp, path)
    end
    if not okr then -- o antigo já saiu: grava direto, para não perder o texto
        f = io.open(path, "wb")
        okr = f and f:write(data)
        okr = f and f:close() and okr
        if not okr then return nil, tostring(rerr) end -- o texto fica no temporário
        os.remove(tmp)
    end
    if dir then pcall(Safe.syncDirs, { [dir] = true }) end
    -- 7.3.3: a lista das notas (guardada por 2 min) relê já: a nota gravada sobe
    pcall(function() require("repouso_vaultnav").invalidate() end)
    pcall(function() require("repouso_plugins").invalidate() end) -- 7.22.1: as tarefas da nota do dia, no painel
    return true
end

--- Onde estão as notas: { dir, note (nome do arquivo ou nil), cloud } ou nil.
--- 7.4: as notas locais (só no Kindle, nunca sincronizam): koreader/repouso/notas
function VaultNotes.localDir(plugin)
    local base = plugin and plugin.icsDir and plugin:icsDir()
    if type(base) ~= "string" then return nil end
    local dir = base:gsub("/+$", "") .. "/notas"
    if not VaultNotes._local_made then
        if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(base); lfs.mkdir(dir) end
        VaultNotes._local_made = lfs.attributes(dir, "mode") == "directory"
    end
    VaultNotes._local_dir = dir
    return dir
end

--- 7.4: qual seção da página Notas está aberta: "local" ou "vault" (o
--- cofre do Obsidian, se houver; sem cofre, sempre "local").
function VaultNotes.space(plugin)
    local v = plugin and plugin:getSetting("obsidian_vault")
    if type(v) ~= "string" or v == "" then return "local" end
    return plugin:getSetting("notes_space") == "local" and "local" or "vault"
end

--- A pasta das notas da seção aberta. `opts.vault`: sempre o cofre (nil sem
--- cofre). As notas locais não têm nota única nem servidor.
function VaultNotes.scope(plugin, opts)
    if not (opts and opts.vault) and VaultNotes.space(plugin) == "local" then
        local ld = VaultNotes.localDir(plugin)
        return ld and { dir = ld, is_local = true } or nil
    end
    local dir = plugin and plugin:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then return nil end
    local note = plugin:getSetting("obsidian_note")
    -- 7.0.4: a nota pode estar numa subpasta do cofre ("Diário/Kindle.md")
    if type(note) ~= "string" or not note:lower():match("%.md$") or note:find("..", 1, true) then note = nil end
    local cloud = plugin.vaultCloudRef and plugin:vaultCloudRef() or nil
    return { dir = (dir:gsub("/+$", "")), note = note, cloud = cloud }
end

--- "pasta/Minha nota.md" → "Minha nota"
function VaultNotes.title(rel)
    return ((tostring(rel or ""):match("([^/]+)$") or ""):gsub("%.[mM][dD]$", ""))
end

--- 7.23: a data do nome do arquivo (que não aceita "/") como se lê:
--- "2026-12-24" ou "24-12-2026" → "24/12/2026".
function VaultNotes.shown(name)
    local s = tostring(name or "")
    s = s:gsub("%f[%d](%d%d%d%d)%-(%d%d)%-(%d%d)%f[%D]", "%3/%2/%1")
    return (s:gsub("%f[%d](%d%d)%-(%d%d)%-(%d%d%d%d)%f[%D]", "%1/%2/%3"))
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
    local Md = require("repouso_markdown")
    s = Md.back(Md.near(s):gsub("%[%[([^%]|]-)|([^%]]-)%]%]", "%2"):gsub("%[%[([^%]]-)%]%]", "%1"))
    s = s:gsub("%*%*(.-)%*%*", "%1"):gsub("==(.-)==", "%1")
    return s
end

--- Blocos para mostrar: { text, heading = true|nil } (linhas vazias separam).
--- 7.2: as caixas de tarefa levam `task` ("open"/"done") e `line` (a linha
--- no texto inteiro, contando o cabeçalho de propriedades), para o toque
--- na área de leitura marcar a tarefa. 7.23: a folha à mão leva `hand` (o id).
function VaultNotes.blocks(text)
    local out = {}
    local body = VaultNotes.body(text)
    local offset = 0
    if body ~= tostring(text or ""):gsub("\r\n", "\n") then
        offset = require("repouso_vaultnav").frontLines(text)
    end
    local n = 0
    for line in (body .. "\n"):gmatch("(.-)\n") do
        n = n + 1
        local heading = line:match("^#+%s") ~= nil
        local mark = line:match("^%s*[-*+]%s+%[(.)%]") or line:match("^%s*%d+[.)]%s+%[(.)%]")
        local task = (mark == " " and "open") or ((mark == "x" or mark == "X") and "done") or nil
        local hand = line:find("![[", 1, true) and require("repouso_handtext").lineId(line) or nil
        local p = hand and require("repouso_i18n").T("Nota à mão") or VaultNotes.plain(line):gsub("%s+$", "")
        -- 7.6.6: linha recuada que não é item de lista continua o item de cima
        local cont = not heading
                and line:match("^%s+%S")
                and not line:match("^%s*[-*+]%s")
                and not line:match("^%s*%d+[.)]%s")
            or nil
        if p:match("%S") then
            out[#out + 1] = {
                text = p,
                heading = heading or nil,
                task = task,
                line = task and (offset + n) or nil,
                cont = cont and true or nil,
                hand = hand,
            }
        end
    end
    return out
end

--- 7.2: marca ou desmarca a caixa da linha `line` (do texto inteiro) e grava.
--- Devolve true e se ficou feita, ou nil, erro. Notas enormes ficam de fora
--- (só o começo delas é lido).
function VaultNotes.toggleTask(dir, rel, line)
    local a = lfs.attributes(dir .. "/" .. rel)
    if not a or a.mode ~= "file" then return nil, "a nota não está no Kindle" end
    if (a.size or 0) > VaultNotes.MAX_READ then return nil, "nota grande demais" end
    local text = readAll(dir .. "/" .. rel)
    if not text then return nil, "não deu para ler" end
    local new, done = require("repouso_vaultnav").toggleTask(text:gsub("\r\n", "\n"), tonumber(line) or 0)
    if not new then return nil, "a linha não é mais uma caixa" end
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, new)
    if not ok then return nil, err end
    return true, done
end

--- As notas da pasta, as mais recentes primeiro: { rel, name, mtime, size }.
function VaultNotes.list(dir, max)
    local Vault = require("repouso_vault")
    -- 7.3: o mesmo índice do navegador do cofre (2 min; esquecido a cada
    -- mudança): o painel não percorre o cofre inteiro a cada redesenho
    local okn, files = pcall(function() return require("repouso_vaultnav").index(dir) end)
    if not okn or type(files) ~= "table" then files = Vault.listLocal(dir) end
    local list = {}
    -- 7.0.4: as tarefas do TaskNotes ficam na página Tarefas, não aqui
    local tasks_dir
    pcall(function()
        local f = require("repouso_tasknotes").config(dir).tasksFolder
        if type(f) == "string" and f:gsub("^/+", ""):gsub("/+$", "") ~= "" then
            tasks_dir = f:gsub("^/+", ""):gsub("/+$", "") .. "/"
        end
    end)
    for rel, e in pairs(files) do
        if not Vault.CONFIGS[rel] and not (tasks_dir and rel:sub(1, #tasks_dir) == tasks_dir) then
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

--- 7.26: o mesmo, mas da nota enorme, o fim (onde se anota e onde está a folha à mão).
function VaultNotes.readEnd(dir, rel)
    local path = dir .. "/" .. rel
    if (lfs.attributes(path, "size") or 0) <= VaultNotes.MAX_READ then return VaultNotes.read(dir, rel) end
    local f = io.open(path, "rb")
    if not f then return nil end
    f:seek("end", -4 * VaultNotes.TAIL_BYTES)
    local s = f:read("*a")
    f:close()
    return s and s:gsub("^[^\n]*\n", "", 1) or nil
end

--- 7.23: o que "Anotar" acrescenta: só o texto, sem data nem hora.
function VaultNotes.entry(text)
    local t = tostring(text or ""):gsub("\r\n", "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return t ~= "" and t .. "\n" or nil
end

local function isItem(line) return line:match("^%s*[-*+]%s") ~= nil or line:match("^%s*%d+[.)]%s") ~= nil end

--- O que vai depois de `cur` (o texto atual, ou só o fim dele): uma linha em
--- branco e a anotação (um item de lista continua a lista de cima).
function VaultNotes.addition(cur, entry)
    if cur == "" then return entry end
    local pre = cur:sub(-1) ~= "\n" and "\n" or ""
    local above = cur:gsub("%s+$", ""):match("([^\n]*)$")
    local together = isItem(entry) and isItem(above)
    if not together and not (cur .. pre):match("\n\n$") then pre = pre .. "\n" end
    return pre .. entry
end

--- Acrescenta uma anotação no fim do texto da nota (cria a nota se não existir). Devolve true ou nil, erro.
function VaultNotes.append(dir, rel, text, now)
    local entry = VaultNotes.entry(text)
    if not entry then return nil, "anotação vazia" end
    local path = dir .. "/" .. rel
    local a = lfs.attributes(path)
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        -- nota enorme: lê só o fim e copia o resto aos pedaços (7.24: uma falha no meio não a estraga)
        local f, err = io.open(path, "rb")
        if not f then return nil, tostring(err) end
        f:seek("end", -VaultNotes.TAIL_BYTES)
        local tail = f:read("*a") or ""
        f:close()
        return VaultNotes.writeFile(path, VaultNotes.addition(tail, entry), path)
    end
    local cur = readAll(path)
    if not cur and a then return nil, "não deu para ler" end -- a nota existe: não a troca por uma vazia
    if not cur then cur = VaultNotes.template(VaultNotes.title(rel), now, dir) end
    -- 7.26: o texto entra acima das folhas à mão do fim: a tinta continua logo abaixo dele
    local HT = require("repouso_handtext")
    local head, sheets = cur, ""
    if not HT.lineId((entry:gsub("%s+$", ""))) then head, sheets = HT.split(cur) end
    return VaultNotes.writeFile(path, head .. VaultNotes.addition(head, entry) .. (sheets ~= "" and "\n" .. sheets or ""))
end

--- 6.6.2: o começo de uma nota nova (propriedades que o Obsidian mostra
--- e o título). A data, só nas propriedades (e em dd/mm/aaaa).
--- 7.25: nas notas locais (`dir` é a pasta delas), só o título: quem lê as
--- propriedades é o Obsidian, e elas não vão para lá.
function VaultNotes.template(name, now, dir)
    local head = "# " .. VaultNotes.shown(name) .. "\n"
    if dir and dir == VaultNotes._local_dir then return head end
    return "---\ncriada: " .. os.date("%d/%m/%Y", now or os.time()) .. "\norigem: Kindle\ntags:\n  - kindle\n---\n\n"
        .. head
end

--- Nome de arquivo seguro para o cartão do Kindle (FAT32) e para o Obsidian.
--- `max`: até quantos bytes (80; no Renomear, mais: nada do nome antigo se perde).
function VaultNotes.safeName(title, max)
    max = max or 80
    local t = tostring(title or ""):gsub("[%c]", " "):gsub('[\\/:%*%?"<>|#%^%[%]]', " ")
    t = t:gsub("%s+", " "):gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if #t > max then
        while max > 0 and (t:byte(max + 1) or 0) >= 0x80 and t:byte(max + 1) < 0xC0 do max = max - 1 end -- letra inteira
        t = t:sub(1, max):gsub("[%s%.]+$", "")
    end
    return t
end

--- Cria uma nota nova na raiz da pasta (7.2: ou na subpasta `sub`).
--- Devolve o caminho relativo ou nil, erro.
--- `make(nome)`: o texto dela (sem ele, só o título).
function VaultNotes.create(dir, title, now, sub, make)
    local name = VaultNotes.safeName(title)
    if name == "" then name = "Anotação " .. os.date("%d-%m-%Y", now or os.time()) end
    sub = tostring(sub or ""):gsub("^/+", ""):gsub("/+$", "")
    if sub:find("..", 1, true) then sub = "" end
    local pre = sub ~= "" and (sub .. "/") or ""
    local rel = pre .. name .. ".md"
    local i = 2
    while lfs.attributes(dir .. "/" .. rel, "mode") do
        rel = string.format("%s%s %d.md", pre, name, i)
        i = i + 1
    end
    local ok, err = VaultNotes.writeFile(dir .. "/" .. rel, (make or VaultNotes.template)(name, now, dir))
    if not ok then return nil, err end
    return rel
end

--- 7.29: cria a nota com o texto digitado: a 1ª linha dá o título. Se ela é comprida ou é um item de
--- lista, o nome sai dela, e ela também fica inteira no texto.
function VaultNotes.createFrom(dir, text, now, sub)
    text = tostring(text or ""):gsub("\r\n?", "\n"):gsub("^%s*\n", ""):gsub("%s+$", "")
    local first, rest = text:match("^([^\n]*)\n?(.*)$")
    local plain = first:gsub("^%s*#+%s+", "")
    local line = plain:gsub("^%s*[-*+]%s+", "")
    -- 7.30: "1. arroz" só é item se adiante há o 2 (ou outro 1): "2026. Um ano" é um título
    local num, dot = first:match("^%s*(%d+)([.)])%s+%S")
    for n, d in ("\n" .. rest):gmatch("\n%s*(%d+)([.)])%s") do
        if num and d == dot and (tonumber(n) == tonumber(num) or tonumber(n) == num + 1) then
            line = plain:gsub("^%s*%d+[.)]%s+", "")
            break
        end
    end
    line = line:gsub("^%[.%]%s+", "")
    local whole, name = VaultNotes.safeName(line, 1000), VaultNotes.safeName(line)
    if not name:match("[%w\128-\255]") then name = "" end -- só sinais: a data dá o nome
    local keep = line ~= plain or name ~= whole
    if name ~= whole and #name > 0 then name = name:match("^(.*%S)%s+%S*$") or name end -- sem palavra partida
    return VaultNotes.create(dir, name, now, sub, function(final, ...)
        local head = VaultNotes.template(final, ...)
        if not keep and plain:find("[^#%s]") then -- 7.30: só "#": a data fica como título
            local own = "# " .. VaultNotes.shown(final) .. "\n"
            head = head:sub(1, -#own - 1) .. "# " .. plain:match("^%s*(.-)%s*$") .. "\n"
        end
        local body = keep and text or rest:gsub("^%s*\n", "")
        return head .. (body:match("%S") and "\n" .. body .. "\n" or "")
    end)
end

--- Troca o texto inteiro da nota (Editar). Devolve true ou nil, erro.
function VaultNotes.save(dir, rel, text)
    text = tostring(text or ""):gsub("\r\n", "\n")
    if text ~= "" and text:sub(-1) ~= "\n" then text = text .. "\n" end
    return VaultNotes.writeFile(dir .. "/" .. rel, text)
end

--- 7.0.4: exclui a nota do Kindle; com servidor, ela entra na lista do que
--- sai de lá na próxima sincronização (`deletes`: o arquivo da lista).
--- 7.24: `renames`: se ela mudou de nome e o servidor ainda tem a de antes, é
--- essa que sai de lá. Devolve true ou nil, erro.
function VaultNotes.remove(dir, rel, deletes, renames)
    if type(rel) ~= "string" or rel == "" or rel:find("..", 1, true) then return nil, "nota inválida" end
    local path = dir .. "/" .. rel
    if lfs.attributes(path, "mode") == "file" then
        local ok, err = os.remove(path)
        if not ok then return nil, tostring(err) end
    end
    if deletes then
        local Vault, done = require("repouso_vault"), {}
        Vault.queueDelete(deletes, rel)
        for _, e in ipairs(renames and Vault.loadRenames(renames) or {}) do
            if e.to == rel then Vault.queueDelete(deletes, e.from); done[e.from] = rel end
        end
        if renames then Vault.dropRenames(renames, done) end
    end
    if VaultNotes.view.rel == rel then VaultNotes.view = {} end
    return true
end

--- Pode abrir no teclado para editar? (notas grandes: só Anotar)
function VaultNotes.editable(dir, rel)
    local a = lfs.attributes(dir .. "/" .. rel)
    return not a or (a.size or 0) <= VaultNotes.MAX_EDIT
end

--- 7.0: a nota para a área de leitura da página Notas: o nome, os
--- parágrafos (até VIEW_BLOCKS: o fim, numa nota de anotações, ou o começo)
--- e o trecho que você deixou aberto (se a nota não mudou desde então).
function VaultNotes.viewData(dir, rel, from_end)
    local text = VaultNotes.read(dir, rel)
    local a = lfs.attributes(dir .. "/" .. rel)
    local blocks = VaultNotes.blocks(text or "")
    local cut_before, cut_after = false, false
    local n = #blocks
    if n > VaultNotes.VIEW_BLOCKS then
        local keep = {}
        local first = from_end and (n - VaultNotes.VIEW_BLOCKS + 1) or 1
        for i = first, first + VaultNotes.VIEW_BLOCKS - 1 do keep[#keep + 1] = blocks[i] end
        blocks = keep
        cut_before, cut_after = from_end, not from_end
    end
    -- a hora e o tamanho: uma anotação nova no mesmo segundo também conta
    local mtime = a and string.format("%d:%d", a.modification or 0, a.size or 0) or "0"
    -- 7.2: nota grande demais para regravar: as caixas não marcam daqui
    if a and (a.size or 0) > VaultNotes.MAX_READ then
        for _, b in ipairs(blocks) do b.line = nil end
    end
    local v = VaultNotes.view
    local page = (v.rel == rel and v.mtime == mtime) and v.page or nil
    return { rel = rel, name = VaultNotes.title(rel), missing = text == nil, blocks = blocks,
        from_end = from_end, cut_before = cut_before, cut_after = cut_after, mtime = mtime, page = page }
end

--- 7.0: escolhe a nota (e o trecho) da área de leitura.
function VaultNotes.setView(rel, page, mtime)
    VaultNotes.view = { rel = rel, page = page, mtime = mtime }
end

--- Tudo o que a página Notas mostra: a lista (só nomes e datas; 7.2: as
--- fixadas primeiro) e o texto da nota escolhida. (7.2: os outros plugins
--- saíram desta página; continuam na linha do painel e no menu.)
function VaultNotes.pageData(plugin, now)
    now = now or os.time()
    local data = {}
    local sc = VaultNotes.scope(plugin)
    data.space = VaultNotes.space(plugin)
    local v = plugin and plugin:getSetting("obsidian_vault")
    data.has_vault = type(v) == "string" and v ~= ""
    data.obsidian_off = plugin and plugin:getSetting("obsidian_off") and true or nil -- 7.5.1
    if sc then
        data.configured = true
        data.cloud = sc.cloud and (sc.cloud.name or sc.cloud.address) or nil
        data.where = sc.cloud and plugin.vaultRemoteText and plugin:vaultRemoteText() or nil
        data.status = plugin.vaultStatus and plugin:vaultStatus(now) or nil
        if sc.note then
            data.mode = "note"
            data.note = VaultNotes.viewData(sc.dir, sc.note, true)
        else
            data.mode = "folder"
            -- 7.24: uma nota com folhas mudou de nome fora daqui (pelo USB)? As folhas vão com ela
            if plugin.icsDir then pcall(function() require("repouso_handtext").adopt(plugin) end) end
            -- 7.3.3: a ordem da lista (recentes ou nome), a mesma do navegador do cofre
            local by_name = plugin.getSetting and plugin:getSetting("notes_sort") == "name"
            data.sort = by_name and "name" or "recent"
            local recent, total = VaultNotes.list(sc.dir, by_name and math.huge or nil)
            if by_name then
                table.sort(recent, function(a, b)
                    local x, y = a.name:lower(), b.name:lower()
                    if x ~= y then return x < y end
                    return a.rel < b.rel
                end)
                for i = #recent, VaultNotes.MAX_LIST + 1, -1 do recent[i] = nil end
            end
            -- 7.2: as fixadas (no Kindle) vêm primeiro
            local list, seen = {}, {}
            local pins = plugin.getSetting and plugin:getSetting("notes_pinned")
            for _, rel in ipairs(type(pins) == "table" and pins or {}) do
                local a = type(rel) == "string" and not rel:find("..", 1, true) and lfs.attributes(sc.dir .. "/" .. rel)
                if a and a.mode == "file" and not seen[rel] then
                    seen[rel] = true
                    list[#list + 1] = { rel = rel, name = VaultNotes.title(rel), mtime = a.modification or 0,
                        size = a.size or 0, pinned = true }
                end
            end
            for _, it in ipairs(recent) do
                if not seen[it.rel] then seen[it.rel] = true; list[#list + 1] = it end
            end
            -- 7.0: a lista só tem o nome e a data; o texto, na área de leitura
            for _, it in ipairs(list) do
                it.when = os.date("%d/%m/%Y", it.mtime)
            end
            -- 7.9: as notas à mão (do Repouso e os cadernos do Ink Away) na mesma lista
            local okh, HNotes = pcall(require, "repouso_handnote_notes")
            local hand = okh and plugin.icsDir and select(2, pcall(HNotes.items, plugin, now))
            if type(hand) == "table" and #hand > 0 then
                list = HNotes.merge(list, hand, by_name, VaultNotes.MAX_LIST + #hand)
            end
            data.list, data.total = list, total
            -- 7.0: a nota escolhida (a primeira, se nenhuma) na área de leitura.
            -- 7.2: também uma nota fora das recentes (escolhida no navegador do
            -- cofre ou na janela da nota), se ela existe no Kindle
            local pick = list[1]
            local want = VaultNotes.view.rel
            if okh and HNotes.isHand(want) then
                for _, it in ipairs(list) do if it.rel == want then pick = it end end
                want = nil
            end
            if type(want) == "string" and not want:find("..", 1, true) then
                local found = false
                for _, it in ipairs(list) do
                    if it.rel == want then pick = it; found = true; break end
                end
                local a = not found and lfs.attributes(sc.dir .. "/" .. want)
                if a and a.mode == "file" then
                    pick =
                        { rel = want, name = VaultNotes.title(want), mtime = a.modification or 0, size = a.size or 0 }
                    pick.when = os.date("%d/%m/%Y", pick.mtime)
                    data.extra = pick
                end
            end
            if pick and pick.hand then
                data.note = { rel = pick.rel, name = pick.name, hand = pick.hand, plugin = plugin }
            elseif pick then
                data.note = VaultNotes.viewData(sc.dir, pick.rel, false)
                if data.note then data.note.can_pin, data.note.pinned = true, pick.pinned end -- 7.22.1
            end
        end
    end
    -- 7.23: as folhas à mão da nota (a hora da tinta entra na conta das páginas)
    if data.note and data.note.blocks and plugin.icsDir then
        data.note.plugin = plugin
        local HT, n = require("repouso_handtext"), 0
        for _, b in ipairs(data.note.blocks) do
            if b.hand then
                n = n + 1
                if n <= HT.MAX_SHOWN then b.stamp = HT.stamp(plugin, b.hand) end
            end
        end
    end
    return data
end

return VaultNotes
