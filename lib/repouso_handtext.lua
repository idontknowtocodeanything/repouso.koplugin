--[==[--
7.23: a nota escrita e a nota à mão, numa nota só. A folha do caderno
(<icsDir>/maos/<id>.tinta) entra no texto da nota como uma linha só dela,
`![[<id>.png]]`: no Obsidian é a imagem; aqui, o desenho da tinta.

Quem é de quem fica no ajuste `handnote_notes`:
  { ["local:Nota.md"] = { sig = "hora:tamanho", ids = { "2026-12-22-213005" } } }
O arquivo da nota é que vale: se ele mudou, as folhas são lidas de novo; se
a nota sumiu ou a linha saiu, a folha volta à lista como "À mão". A tinta
nunca é apagada daqui. Nada disto roda no bloqueio.
7.24: a nota que mudou de nome (no Kindle, no Obsidian ou pelo USB) continua
com as folhas: `rename`, `arrived` (depois da sincronização) e `adopt`.
]==]
local HN = require("repouso_handnote")

local HT = {}

HT.KEY = "handnote_notes"
HT.MAX_CACHE = 4 -- desenhos prontos na memória
HT.MAX_SHOWN = 12 -- desenhos por nota aberta (os outros, só o nome, que abre a folha)

local function attrs(path)
    local ok, l = pcall(require, "libs/libkoreader-lfs")
    return ok and l.attributes(path) or nil
end

-- ---------------------------------------------------------------- o texto
--- A folha desta linha (`![[id.png]]`, também com a pasta ou o tamanho que o
--- Obsidian põe), ou nil. Outra imagem, ou uma linha com mais texto: nil.
function HT.lineId(line)
    return HT.nameId(tostring(line or ""):match("^%s*!%[%[([^%[%]]+)%]%]%s*$"))
end

--- A folha de um `![[inner]]`, ou nil.
function HT.nameId(inner)
    local name = inner and inner:gsub("|.*$", ""):match("([^/]+)%.png%s*$")
    if not name then return nil end
    local tail = name:match("^%d%d%d%d%-%d%d%-%d%d%-%d%d%d%d%d%d(.*)$")
    if tail and (tail == "" or tail:match("^%-%d+$")) then return name end
end

-- 7.26: `![[id.png]]` com texto na mesma linha (escrito ao lado dela no Obsidian, "- ![[…]]")
local EMBED = "!%[%[([^%[%]]+)%]%]"

--- As folhas do texto, na ordem, sem repetir (também as com texto ao lado:
--- senão "À mão" não acharia a tinta e começaria outra folha).
function HT.ids(text)
    local out, seen = {}, {}
    text = tostring(text or "")
    if not text:find("![[", 1, true) then return out end
    for inner in text:gmatch(EMBED) do
        local id = HT.nameId(inner)
        if id and not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    return out
end

--- O texto sem as linhas das folhas em `drop` (e sem a linha em branco que
--- sobraria); o resto fica byte por byte. Devolve o texto e quantas saíram.
function HT.without(text, drop)
    local lines, n = {}, 0
    for line, nl in tostring(text or ""):gmatch("([^\n]*)(\n?)") do
        if line ~= "" or nl ~= "" then
            local id = HT.lineId(line)
            if id and drop[id] then
                n = n + 1
                lines.gap = #lines > 0 and not lines[#lines]:match("%S") or nil
            elseif lines.gap and not line:match("%S") then
                lines.gap = nil -- uma só das duas em branco
            else
                lines.gap = nil
                if line:find("![[", 1, true) then
                    line = line:gsub(EMBED, function(inner)
                        if drop[HT.nameId(inner) or ""] then n = n + 1; return "" end
                    end)
                end
                lines[#lines + 1] = line .. nl
            end
        end
    end
    if lines.gap then lines[#lines] = nil end -- era a última: a linha em branco de antes dela também sai
    return table.concat(lines), n
end

--- 7.26: o texto e as folhas do fim dele (com as linhas em branco entre elas).
--- O que se escreve com o teclado entra entre os dois: a tinta fica sempre
--- logo abaixo do texto. Os dois juntos são o texto de antes, byte por byte.
function HT.split(text)
    text = tostring(text or "")
    if not text:find("![[", 1, true) then return text, "" end
    local cut
    local at = 1
    for line, nl in text:gmatch("([^\n]*)(\n?)") do
        if HT.lineId(line) then cut = cut or at
        elseif line:match("%S") then cut = nil end
        at = at + #line + #nl
    end
    if not cut then return text, "" end
    return text:sub(1, cut - 1), text:sub(cut)
end

--- O texto `head` com as folhas `tail` de novo embaixo (as que ele já tem não se repetem).
function HT.join(head, tail)
    local have = {}
    for _, id in ipairs(HT.ids(head)) do have[id] = true end
    if next(have) then tail = HT.without(tail, have) end
    if not tail:match("%S") then return head end
    if not head:match("%S") then return tail end
    return head:gsub("%s+$", "") .. "\n\n" .. tail
end

--- O texto logo acima e logo abaixo da folha `id`, até a folha vizinha.
--- Uma folha que ainda não está na nota vai para o fim: só o de cima.
function HT.around(text, id)
    local above, below, found = {}, {}, false
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        local other = HT.lineId(line)
        if other and found then break end
        if other then
            if other == id then found = true else above = {} end
        else
            local to = found and below or above
            to[#to + 1] = HT.without(line, { [id] = true }) -- a folha com texto ao lado: só o texto
        end
    end
    return table.concat(above, "\n"), table.concat(below, "\n")
end

-- ---------------------------------------------------------------- de quem é
function HT.maos(plugin) return plugin:icsDir() .. "/maos" end
function HT.key(sc, rel) return (sc.is_local and "local:" or "vault:") .. rel end

--- { sc, rel } da nota de `key`, ou nil (sem o cofre, por exemplo).
function HT.noteOf(plugin, key)
    local space, rel = tostring(key):match("^(%l+):(.+)$")
    if not rel or ("/" .. rel .. "/"):find("/../", 1, true) then return nil end -- "E agora....md" pode
    local VN = require("repouso_vaultnotes")
    local sc
    if space == "local" then
        local dir = VN.localDir(plugin)
        sc = dir and { dir = dir, is_local = true }
    elseif space == "vault" then
        sc = VN.scope(plugin, { vault = true })
    end
    return sc and { sc = sc, rel = rel } or nil
end

local function sigOf(path)
    local a = attrs(path)
    if not a or a.mode ~= "file" then return nil end
    return string.format("%d:%d", a.modification or 0, a.size or 0), a.size or 0
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function map(plugin)
    local m = plugin:getSetting(HT.KEY)
    return type(m) == "table" and m or {}
end

local function keep(plugin, m)
    if next(m) == nil then m = nil end
    if plugin.setSoft then plugin:setSoft(HT.KEY, m) else plugin:setSetting(HT.KEY, m) end
end

--- As folhas da nota, lidas dela e guardadas. `text`: o texto inteiro, se já lido.
function HT.learn(plugin, sc, rel, text)
    local path = sc.dir .. "/" .. rel
    local sig, size = sigOf(path)
    local m, key = map(plugin), HT.key(sc, rel)
    if not sig then return {} end
    local e = m[key]
    if type(e) == "table" and e.sig == sig and type(e.ids) == "table" then return e.ids end
    if type(text) ~= "string" or #text ~= size then text = readAll(path) end
    if not text then return type(e) == "table" and e.ids or {} end
    local ids = HT.ids(text)
    if #ids > 0 or e then
        m[key] = #ids > 0 and { sig = sig, ids = ids } or nil
        keep(plugin, m)
    end
    return ids
end

--- id → { key, sc, rel }: as folhas que são de uma nota que está no Kindle.
function HT.owned(plugin)
    local out, keys, m = {}, {}, map(plugin)
    for key in pairs(m) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local note = HT.noteOf(plugin, key)
        if note and sigOf(note.sc.dir .. "/" .. note.rel) then
            note.key = key
            for _, id in ipairs(HT.learn(plugin, note.sc, note.rel)) do out[id] = out[id] or note end
        end
    end
    return out
end

--- As folhas soltas (de nenhuma nota), da mais antiga à mais nova.
function HT.loose(plugin)
    local all = HN.list(HT.maos(plugin))
    if #all == 0 or next(map(plugin)) == nil then return all end
    local ok, owned = pcall(HT.owned, plugin)
    if not ok then return all end
    local out = {}
    for _, id in ipairs(all) do if not owned[id] then out[#out + 1] = id end end
    return out
end

--- As folhas de uma nota que têm tinta neste Kindle.
function HT.sheets(plugin, sc, rel)
    local mine, out = {}, {}
    for _, id in ipairs(HT.learn(plugin, sc, rel)) do mine[id] = true end
    for _, id in ipairs(HN.list(HT.maos(plugin))) do if mine[id] then out[#out + 1] = id end end
    return out
end

--- Põe as folhas `add` no fim da nota (as que faltam nela). true, ou nil e o
--- erro. `had`: a nota já existia; se sumiu (apagada ou com outro nome no
--- Obsidian), não volta: as folhas ficam soltas.
function HT.write(plugin, sc, rel, add, had)
    local VN = require("repouso_vaultnotes")
    local text = readAll(sc.dir .. "/" .. rel)
    if had and not attrs(sc.dir .. "/" .. rel) then return nil, "a nota não está mais no Kindle" end
    if not text and attrs(sc.dir .. "/" .. rel) then return nil, "não deu para ler" end
    local have = {}
    for _, id in ipairs(HT.ids(text)) do have[id] = true end
    for _, id in ipairs(add or {}) do
        if not have[id] then
            local ok, err = VN.append(sc.dir, rel, "![[" .. id .. ".png]]")
            if not ok then return nil, err end
        end
    end
    HT.learn(plugin, sc, rel)
    return true
end

-- ---------------------------------------------------------------- a nota mudou de nome
HT.ADOPT_SECS = 0.4 -- lendo notas por vez; o que faltar, na próxima
local read_sig = {} -- caminho → hora:tamanho das notas já lidas à toa (só na memória)

--- No processo da sincronização: { [rel] = { sig, ids } } das notas `rels`
--- (e `more`, da 2ª rodada) que chegaram, para o KOReader anotar.
function HT.scan(dir, rels, more)
    local out, all = nil, {}
    for _, list in ipairs({ rels or {}, more or {} }) do for _, rel in ipairs(list) do all[#all + 1] = rel end end
    for _, rel in ipairs(all) do
        local sig = rel:lower():match("%.md$") and sigOf(dir .. "/" .. rel)
        local ids = sig and HT.ids(readAll(dir .. "/" .. rel)) or {}
        if #ids > 0 then out = out or {}; out[rel] = { sig = sig, ids = ids } end
    end
    return out
end

--- Depois da sincronização do cofre: anota as folhas das notas que chegaram
--- (`found`, de HT.scan) e procura as das notas que sumiram.
function HT.arrived(plugin, found)
    local ids = {}
    if type(found) == "table" and next(found) then
        local m = map(plugin)
        for rel, e in pairs(found) do
            m["vault:" .. rel] = { sig = e.sig, ids = e.ids }
            for _, id in ipairs(e.ids) do ids[id] = true end
        end
        keep(plugin, m)
    end
    HT.adopt(plugin, ids)
end

--- As folhas de uma nota que sumiu: procura a nota que ficou com elas (mudou
--- de nome) e anota. Só faz algo se falta uma nota: lê primeiro a de mesma
--- hora e tamanho, depois as mais novas, até achar, e por pouco tempo. Se
--- ninguém ficou com elas, a nota sai do ajuste (as folhas ficam soltas).
--- `known`: folhas já achadas ({ [id] = true }). Devolve quantas notas leu.
function HT.adopt(plugin, known)
    if require("repouso_safe").locking or (plugin and plugin._suspended) then return 0 end
    local m, lost = map(plugin), {}
    for key, e in pairs(m) do
        local note = HT.noteOf(plugin, key)
        if note and type(e) == "table" and type(e.ids) == "table" and not sigOf(note.sc.dir .. "/" .. note.rel)
            and attrs(note.sc.dir) then
            local l = lost[note.sc.dir] or { sc = note.sc, keys = {}, sigs = {}, want = {} }
            lost[note.sc.dir] = l
            l.keys[#l.keys + 1] = key
            l.sigs[tostring(e.sig)] = true
            for _, id in ipairs(e.ids) do
                -- sem tinta aqui, não há o que seguir
                if not (known and known[id]) and attrs(HN.path(HT.maos(plugin), id)) then l.want[id] = true end
            end
        end
    end
    local n = 0
    for dir, l in pairs(lost) do
        local Nav = require("repouso_vaultnav")
        Nav.invalidate()
        local list, cut = {}, false
        for rel, f in pairs(Nav.index(dir)) do
            local sig = string.format("%d:%d", f.mtime or 0, f.size or 0)
            local mine = m[HT.key(l.sc, rel)]
            if mine then -- já anotada (aberta depois da troca)
                if l.sigs[sig] then for _, id in ipairs(mine.ids or {}) do l.want[id] = nil end end
            elseif rel:lower():match("%.md$") and read_sig[dir .. "/" .. rel] ~= sig then
                list[#list + 1] = { rel = rel, sig = sig, first = l.sigs[sig] or false, mtime = f.mtime or 0 }
            end
        end
        table.sort(list, function(a, b)
            if a.first ~= b.first then return a.first end
            if a.mtime ~= b.mtime then return a.mtime > b.mtime end
            return a.rel < b.rel
        end)
        local okc, socket = pcall(require, "socket")
        local clock = okc and socket.gettime or os.clock
        local t0 = clock()
        for _, it in ipairs(list) do
            if next(l.want) == nil then break end
            if clock() - t0 > HT.ADOPT_SECS then cut = true; break end
            local text = readAll(dir .. "/" .. it.rel)
            n = n + 1
            local ids = HT.ids(text)
            if #ids > 0 then
                HT.learn(plugin, l.sc, it.rel, text)
                for _, id in ipairs(ids) do l.want[id] = nil end
            else
                read_sig[dir .. "/" .. it.rel] = it.sig
            end
        end
        if not cut then
            m = map(plugin)
            for _, key in ipairs(l.keys) do m[key] = nil end
            keep(plugin, m)
        end
    end
    return n
end

--- A nota mudou de nome no Kindle: as folhas vão com ela.
function HT.rename(plugin, sc, rel, to)
    local m = map(plugin)
    local e = m[HT.key(sc, rel)]
    if e then
        m[HT.key(sc, rel)], m[HT.key(sc, to)] = nil, e
        keep(plugin, m)
    end
    HT.learn(plugin, sc, to)
end

--- A folha vai ser apagada: a linha dela sai de todas as notas (antes da
--- tinta: uma queda no meio deixa a folha solta, não uma linha vazia).
function HT.drop(plugin, id)
    local VN = require("repouso_vaultnotes")
    pcall(HT.adopt, plugin) -- 7.24: também da que mudou de nome
    for key in pairs(map(plugin)) do
        local note = HT.noteOf(plugin, key)
        local path = note and note.sc.dir .. "/" .. note.rel
        local text = path and readAll(path)
        if text then
            local new, n = HT.without(text, { [id] = true })
            if n > 0 and VN.writeFile(path, new) then HT.learn(plugin, note.sc, note.rel) end
        end
    end
end

--- A nota saiu do Kindle: sai daqui (as folhas voltam à lista).
function HT.forget(plugin, rel)
    local m, gone = map(plugin), false
    for _, space in ipairs({ "local:", "vault:" }) do
        local note = m[space .. rel] and HT.noteOf(plugin, space .. rel)
        if note and not sigOf(note.sc.dir .. "/" .. rel) then m[space .. rel], gone = nil, true end
    end
    if gone then keep(plugin, m) end
end

-- ---------------------------------------------------------------- o desenho
local cache = {} -- a mais nova no fim; quem sai só perde a referência (uma janela ainda pode mostrá-la)
function HT.release() cache = {} end
function HT.cached() return #cache end

--- A hora da tinta (0 sem ela): muda o desenho, muda a conta das páginas.
function HT.stamp(plugin, id)
    local a = attrs(HN.path(HT.maos(plugin), id))
    return a and a.modification or 0
end

--- A parte escrita da folha, em até w×h; nil sem tinta. A imagem é desta
--- função (não libere).
function HT.picture(plugin, id, w, h)
    if not (plugin and plugin.icsDir) or w < 8 or h < 8 then return nil end
    if require("repouso_safe").locking then return nil end
    local a = attrs(HN.path(HT.maos(plugin), id))
    if not a then return nil end
    local key = table.concat({ id, a.modification or 0, a.size or 0, w, h }, "|")
    for i, c in ipairs(cache) do
        if c.key == key then
            table.insert(cache, table.remove(cache, i))
            return c.bb
        end
    end
    local D = package.loaded["repouso_main"]
    local page = HN.load(HT.maos(plugin), id)
    local bb = page and plugin.HandnoteLock.thumb(page, w, h)
    if not bb then return nil end
    if not (type(D) == "table" and D.low_memory) then
        cache[#cache + 1] = { key = key, bb = bb }
        if #cache > HT.MAX_CACHE then table.remove(cache, 1) end
    end
    return bb
end

--- O desenho num widget, ou nil (sem tinta, em branco ou ilegível).
function HT.widget(plugin, id, w, h, dark)
    local ok, bb = pcall(HT.picture, plugin, id, w, h)
    if not ok or not bb then return nil end
    local oki, img = pcall(function()
        return require("ui/widget/imagewidget"):new{
            image = bb,
            image_disposable = false,
            width = bb:getWidth(),
            height = bb:getHeight(),
            scale_factor = 0,
            invert = dark or nil, -- tinta clara no fundo escuro
            original_in_nightmode = false,
        }
    end)
    return oki and img or nil
end

-- ---------------------------------------------------------------- Obsidian
-- vazia, ou um PNG sem o fim: uma queda ou o disco cheio cortaram a imagem
local function cut(path)
    local f = io.open(path, "rb")
    if not f then return true end
    local head = f:read(4)
    local tail = f:seek("end", -8) and f:read(8)
    f:close()
    return not head or head == "\137PNG" and tail ~= "IEND\174\66\96\130"
end

--- As imagens das folhas das notas do cofre, para o envio: { id, path, sig }.
--- `only`: a nota única que sincroniza. A imagem que falta (ou mais velha que
--- a tinta) é feita aqui. Só lê o ajuste: roda também no processo separado.
--- `found`: as que chegaram agora (HT.scan), ainda fora do ajuste.
function HT.images(plugin, only, found)
    local out, seen, keys = {}, {}, {}
    local dir = HT.maos(plugin)
    for key in pairs(map(plugin)) do keys[key] = true end
    for rel in pairs(found or {}) do keys["vault:" .. rel] = true end
    for key in pairs(keys) do
        local note = key:sub(1, 6) == "vault:" and (not only or key == "vault:" .. only) and HT.noteOf(plugin, key)
        local file = note and note.sc.dir .. "/" .. note.rel
        for _, id in ipairs(file and sigOf(file) and HT.ids(readAll(file)) or {}) do
            local ink, png = attrs(HN.path(dir, id)), HN.path(dir, id, ".png")
            if ink and not seen[id] then
                seen[id] = true
                local p = attrs(png)
                if not p or (p.modification or 0) < (ink.modification or 0) or cut(png) then
                    pcall(function()
                        local page = HN.load(dir, id)
                        if page and not HN.empty(page) then
                            require("repouso_handnote_ui").exportPNG(page, png)
                        end
                    end)
                end
                local sig = sigOf(png)
                if sig and not cut(png) then out[#out + 1] = { id = id, path = png, sig = sig } end
            end
        end
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

return HT
