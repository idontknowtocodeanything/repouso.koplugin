--[[--
7.26: as receitas guardadas no Kindle.

Cada receita é um arquivo Markdown em koreader/repouso/receitas, fora das notas e
do cofre: não sincroniza, não entra na busca nem em Recentes. Os links que ainda
não viraram receita (ou que o site recusou) ficam no ajuste `recipes_inbox`,
cuidado por repouso_recipe_inbox.lua; o texto de uma página sem receita, em
receitas/.texto. Excluir leva o arquivo para receitas/.apagadas, só até a próxima.

O processo separado só grava receitas novas (Recipes.save); os ajustes, só o KOReader.
]]
local lfs = require("libs/libkoreader-lfs")
local Parse = require("repouso_recipe_parse")
local Safe = require("repouso_safe")

local Recipes = {
    MAX = 30,                -- receitas guardadas
    MAX_FILE = 128 * 1024,   -- um arquivo maior não é uma receita
    HEAD = 4096,             -- o que a lista lê de cada arquivo (o endereço tem até 2000)
    PROGRESS_SECS = 12 * 3600, PROGRESS_MAX = 5,
    STATE = "recipes_inbox", PROGRESS = "recipe_progress",
}

local function main() return package.loaded["repouso_main"] end

function Recipes.dir()
    local D = main()
    local base = D and D.icsDir and D:icsDir() or (require("datastorage"):getDataDir() .. "/repouso")
    return base .. "/receitas"
end

function Recipes.get_setting(k) local D = main(); return D and D:getSetting(k) end
local function set(k, v) local D = main(); if D then D:setSoft(k, v) end end

local function read(path, max)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read(max or Recipes.MAX_FILE)
    f:close()
    return s
end

local function mkdir(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local up = path:match("^(.+)/[^/]+$")
    if up and lfs.attributes(up, "mode") ~= "directory" then mkdir(up) end
    lfs.mkdir(path)
    return lfs.attributes(path, "mode") == "directory"
end

--- Grava inteiro ou não grava: arquivo ao lado, no cartão, e só então o nome.
function Recipes.write(path, data)
    local dir = path:match("^(.*)/[^/]*$")
    if not mkdir(dir) then return false end
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "wb")
    if not f then return false end
    local ok = f:write(data) and Safe.syncFile(f)
    if not f:close() then ok = false end -- com o disco cheio, quem falha é o close
    if not ok or not os.rename(tmp, path) then os.remove(tmp); return false end
    pcall(Safe.syncDirs, { [dir] = true })
    return true
end

local function validId(id)
    return type(id) == "string" and id ~= "" and not id:find("[/%z]") and id:sub(1, 1) ~= "."
end
local function pathOf(id) return Recipes.dir() .. "/" .. id .. ".md" end

local function hex(s) return (s:gsub("[^%w%-]", function(c) return string.format("_%02X", c:byte()) end)) end
--- O texto da página de um link que não virou receita.
function Recipes.rawPath(name) return Recipes.dir() .. "/.texto/" .. hex(name) .. ".txt" end

---------------------------------------------------------------------------
-- Lista
---------------------------------------------------------------------------
local memo = {} -- arquivo -> o que a lista mostra, enquanto ele não mudar

local function stamp(s)
    local y, m, d, h, mi, se = tostring(s or ""):match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):?(%d*)$")
    return y and os.time{ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = tonumber(h),
        min = tonumber(mi), sec = tonumber(se) or 0 } or nil
end

local function info(id, path, a)
    local m = memo[path]
    if m and m.mod == a.modification and m.size == a.size then return m end
    local text = (read(path, Recipes.HEAD) or ""):gsub("\r\n", "\n")
    local fm, at = Parse.front(text)
    local title = ("\n" .. text:sub(at)):match("\n#%s+([^\n]+)")
    m = { id = id, title = title and Parse.cut(title, 120) or id, time_min = tonumber(fm.minutos), state = "ok",
        site = fm.site or Parse.site(fm.fonte), url = fm.fonte, added = stamp(fm.guardada) or a.modification,
        inbox = fm.caixa, mod = a.modification, size = a.size }
    memo[path] = m
    return m
end

--- Os arquivos guardados (sem os links): { info... }.
function Recipes.files()
    local dir, out = Recipes.dir(), {}
    local ok, iter, st = pcall(lfs.dir, dir)
    if not ok then return out end
    for f in iter, st do
        local id = f:match("^([^%.].*)%.[mM][dD]$")
        local a = id and lfs.attributes(dir .. "/" .. f)
        if a and a.mode == "file" and f:sub(-3) == ".md" and a.size <= Recipes.MAX_FILE then
            out[#out + 1] = info(id, dir .. "/" .. f, a)
        end
    end
    return out
end

--- O estado da caixa de entrada: { on, last, crash, entries = { [arquivo] = … }, drop = { [arquivo] = … } }.
function Recipes.inbox()
    local s = Recipes.get_setting(Recipes.STATE)
    s = type(s) == "table" and s or {}
    s.entries = type(s.entries) == "table" and s.entries or {}
    s.drop = type(s.drop) == "table" and s.drop or {}
    return s
end
function Recipes.setInbox(s) set(Recipes.STATE, s) end

local function pending(name, e)
    return { id = "@" .. name, title = e.title or Parse.site(e.url) or name, state = e.reason and "failed" or "link",
        site = Parse.site(e.url), url = e.url, added = e.at or 0, reason = e.reason, tries = e.tries or 0 }
end

--- order: "name" ou "recent" (o padrão).
function Recipes.list(order)
    local out = {}
    for _, m in ipairs(Recipes.files()) do
        out[#out + 1] = { id = m.id, title = m.title, time_min = m.time_min, state = "ok", site = m.site, url = m.url,
            added = m.added }
    end
    for name, e in pairs(Recipes.inbox().entries) do out[#out + 1] = pending(name, e) end
    local key = {}
    for _, it in ipairs(out) do key[it] = Parse.fold(it.title) end
    table.sort(out, function(a, b)
        if order ~= "name" and a.added ~= b.added then return a.added > b.added end
        if key[a] ~= key[b] then return key[a] < key[b] end
        return a.id < b.id
    end)
    return out
end

--- Uma receita inteira; ou nil e o motivo.
function Recipes.get(id)
    if not validId(id) then return nil, "nao_existe" end
    if id:sub(1, 1) == "@" then
        local e = Recipes.inbox().entries[id:sub(2)]
        if not e then return nil, "nao_existe" end
        local r = pending(id:sub(2), e)
        r.ingredients, r.steps = {}, {}
        r.raw = e.raw and read(Recipes.rawPath(id:sub(2))) or nil
        return r
    end
    local text = read(pathOf(id), Recipes.MAX_FILE + 1)
    if not text then return nil, "nao_existe" end
    if #text > Recipes.MAX_FILE then return nil, "grande" end
    local _, fm = nil, Parse.front((text:gsub("\r\n?", "\n")))
    local r = Parse.text(text, fm.tipo == "receita")
    r.id, r.title, r.site, r.state = id, r.title or id, r.site or Parse.site(r.url), "ok"
    return r
end

---------------------------------------------------------------------------
-- Guardar, excluir e desfazer
---------------------------------------------------------------------------
local function fileName(title)
    local s = tostring(title or ""):gsub('[%c/\\:%*%?"<>|#%^%[%]]', " "):gsub("%s+", " ")
    return (Parse.cut(s:gsub("^[%s%.@]+", ""), 80):gsub("[%s%.]+$", ""))
end

--- Guarda uma receita nova. Só devolve o id depois de reler o arquivo do cartão.
function Recipes.save(r, extra)
    if #Recipes.files() >= Recipes.MAX then return nil, "cheio" end
    local base = fileName(r.title)
    if base == "" then base = "Receita" end
    local id, n = base, 1
    while lfs.attributes(pathOf(id), "mode") do n = n + 1; id = base .. " (" .. n .. ")" end
    local data = Parse.markdown(r, extra)
    if #data > Recipes.MAX_FILE then return nil, "grande" end
    if not Recipes.write(pathOf(id), data) or read(pathOf(id), #data + 1) ~= data then return nil, "gravar" end
    return id
end

--- Limpa o que uma queda deixou pela metade (com nenhuma gravação em andamento).
function Recipes.sweep()
    for _, dir in ipairs({ Recipes.dir(), Recipes.dir() .. "/.texto" }) do
        local ok, iter, st = pcall(lfs.dir, dir)
        local old = {}
        if ok then for f in iter, st do if f:match("%.tmp$") then old[#old + 1] = dir .. "/" .. f end end end
        for _, p in ipairs(old) do os.remove(p) end
    end
end

local function trash() return Recipes.dir() .. "/.apagadas" end

--- Exclui. Devolve true e o que Recipes.restore precisa para desfazer. A cópia
--- fica até a próxima exclusão. Um link sai também da caixa de entrada, na próxima vez.
function Recipes.delete(id)
    if not validId(id) then return false end
    local s = Recipes.inbox()
    local token = { id = id, progress = Recipes.progress(id) }
    if id:sub(1, 1) == "@" then
        local name = id:sub(2)
        token.entry = s.entries[name]
        if not token.entry then return false end
        s.entries[name] = nil
        if not token.entry.phone then s.drop[name] = { sig = token.entry.sig, at = os.time() } end
    else
        local path = pathOf(id)
        local a = lfs.attributes(path)
        if not a then return false end
        local name = info(id, path, a).inbox
        mkdir(trash())
        local ok, iter, st = pcall(lfs.dir, trash())
        local old = {}
        if ok then for f in iter, st do if f:sub(1, 1) ~= "." then old[#old + 1] = f end end end
        for _, f in ipairs(old) do os.remove(trash() .. "/" .. f) end
        if not os.rename(path, trash() .. "/" .. id .. ".md") then return false end
        memo[path] = nil
        -- o link dela pode ter ficado no servidor (caiu a rede): não volta como nova
        if name then
            token.drop = name:match("^[^|]*")
            s.drop[token.drop] = { sig = name:match("|(.*)$"), at = os.time() }
        end
    end
    Recipes.setInbox(s)
    Recipes.setProgress(id, nil)
    return true, token
end

--- Desfaz a última exclusão.
function Recipes.restore(token)
    if type(token) ~= "table" or not validId(token.id) then return false end
    local s, id = Recipes.inbox(), token.id
    if token.entry then
        token.entry.keep = true -- o arquivo pode já ter saído do servidor
        s.entries[id:sub(2)], s.drop[id:sub(2)] = token.entry, nil
    else
        local to, n = id, 1
        while lfs.attributes(pathOf(to), "mode") do n = n + 1; to = id .. " (" .. n .. ")" end
        if not os.rename(trash() .. "/" .. id .. ".md", pathOf(to)) then return false end
        id = to
        if token.drop then s.drop[token.drop] = nil end
    end
    Recipes.setInbox(s)
    if token.progress then Recipes.setProgress(id, token.progress) end
    return true, id
end

---------------------------------------------------------------------------
-- Onde a pessoa está em cada receita (nunca no arquivo)
---------------------------------------------------------------------------
local function fileMod(id) return validId(id) and lfs.attributes(pathOf(id), "modification") or nil end

--- { step, checks }, ou nil: nunca aberta, terminada, passou de 12 horas ou o arquivo mudou.
function Recipes.progress(id)
    local all = Recipes.get_setting(Recipes.PROGRESS)
    local p = type(all) == "table" and all[id]
    if type(p) ~= "table" then return nil end
    local age = os.time() - (tonumber(p.at) or 0)
    if age < -60 or age > Recipes.PROGRESS_SECS or p.mod ~= fileMod(id) then return nil end
    return { step = p.step, checks = p.checks or {}, at = p.at }
end

--- `p` = nil apaga. Vai pela gravação adiada: nada no cartão a cada toque.
function Recipes.setProgress(id, p)
    local old, list = Recipes.get_setting(Recipes.PROGRESS), {}
    if type(old) ~= "table" and not p then return end
    local now = os.time()
    for k, v in pairs(type(old) == "table" and old or {}) do
        if k ~= id and type(v) == "table" and now - (tonumber(v.at) or 0) <= Recipes.PROGRESS_SECS then
            list[#list + 1] = { k, v }
        end
    end
    table.sort(list, function(a, b) return a[2].at > b[2].at end)
    local out = {}
    for i = 1, math.min(#list, Recipes.PROGRESS_MAX - (p and 1 or 0)) do out[list[i][1]] = list[i][2] end
    if p then out[id] = { step = p.step, checks = p.checks, at = now, mod = fileMod(id) } end
    set(Recipes.PROGRESS, next(out) and out or nil)
end

return Recipes
