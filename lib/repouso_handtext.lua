--[==[--
7.23: a nota escrita e a nota à mão, numa nota só. A folha do caderno
(<icsDir>/maos/<id>.tinta) entra no texto da nota como uma linha só dela,
`![[<id>.png]]`: no Obsidian é a imagem; aqui, o desenho da tinta.

Quem é de quem fica no ajuste `handnote_notes`:
  { ["local:Nota.md"] = { sig = "hora:tamanho", ids = { "2026-12-22-213005" } } }
O arquivo da nota é que vale: se ele mudou, as folhas são lidas de novo; se
a nota sumiu ou a linha saiu, a folha volta à lista como "À mão". A tinta
nunca é apagada daqui. Nada disto roda no bloqueio.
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
    local inner = tostring(line or ""):match("^%s*!%[%[([^%[%]]+)%]%]%s*$")
    local name = inner and inner:gsub("|.*$", ""):match("([^/]+)%.png%s*$")
    if not name then return nil end
    local tail = name:match("^%d%d%d%d%-%d%d%-%d%d%-%d%d%d%d%d%d(.*)$")
    if tail and (tail == "" or tail:match("^%-%d+$")) then return name end
end

--- As folhas do texto, na ordem, sem repetir.
function HT.ids(text)
    local out, seen = {}, {}
    text = tostring(text or "")
    if not text:find("![[", 1, true) then return out end
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        local id = HT.lineId(line)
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
                lines[#lines + 1] = line .. nl
            end
        end
    end
    if lines.gap then lines[#lines] = nil end -- era a última: a linha em branco de antes dela também sai
    return table.concat(lines), n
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

--- A folha vai ser apagada: a linha dela sai de todas as notas (antes da
--- tinta: uma queda no meio deixa a folha solta, não uma linha vazia).
function HT.drop(plugin, id)
    local VN = require("repouso_vaultnotes")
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
function HT.images(plugin, only)
    local out, seen = {}, {}
    local dir = HT.maos(plugin)
    for key in pairs(map(plugin)) do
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
