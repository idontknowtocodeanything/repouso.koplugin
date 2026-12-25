--[[--
Carrega calendários .ics de uma pasta local e de URLs (baixadas para cache).

Pasta padrão: <koreader>/repouso/   (no Kindle: /mnt/us/koreader/repouso/)
  * qualquer arquivo *.ics colocado ali é lido
  * URLs (https://, http://, webcal://, caldav https://) são baixadas para repouso/.cache/
]]

local HttpClient = require("repouso_http")
local CalDav = require("repouso_caldav")
local IcsParser = require("repouso_icsparser")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local CalendarStore = {
    _events = nil,      -- eventos brutos já interpretados
    _signature = nil,   -- detecta mudanças nos arquivos
}

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function writeFile(path, data)
    return require("repouso_safe").writeFile(path, data) -- atômico: nunca deixa um .ics cortado
end

local function mkdirp(path)
    if lfs.attributes(path, "mode") == "directory" then return true end
    local parent = path:match("^(.*)/[^/]+/?$")
    if parent and parent ~= "" then mkdirp(parent) end
    return lfs.mkdir(path)
end

function CalendarStore.cacheDir(dir)
    return dir .. "/.cache"
end

function CalendarStore.cacheFileFor(dir, url)
    -- nome estável a partir da URL (hash simples, sem dependências)
    local h = 5381
    for i = 1, #url do
        h = (h * 33 + url:byte(i)) % 4294967296
    end
    return string.format("%s/url_%08x.ics", CalendarStore.cacheDir(dir), h)
end

--[[ Limpeza do cache: apaga cópias de calendários cujas URLs saíram da lista
     (e que não mudam há 7 dias, por segurança) e arquivos .tmp esquecidos há
     mais de 1 hora. Devolve (arquivos apagados, bytes liberados). ]]
function CalendarStore.trimCache(dir, urls, now)
    now = now or os.time()
    local cache = CalendarStore.cacheDir(dir)
    if lfs.attributes(cache, "mode") ~= "directory" then return 0, 0 end
    local keep = {}
    for _, u in ipairs(urls or {}) do keep[CalendarStore.cacheFileFor(dir, u):match("[^/]+$")] = true end
    local victims = {}
    for entry in lfs.dir(cache) do
        local path = cache .. "/" .. entry
        local attr = lfs.attributes(path)
        if attr and attr.mode == "file" then
            local age = now - (attr.modification or now)
            if
                (
                    (entry:match("^url_%x+%.ics$") or entry:match("^url_%x+%.ics%.meta$"))
                    and not keep[entry:gsub("%.meta$", "")]
                    and age > 7 * 86400
                ) or (entry:match("%.tmp$") and age > 3600)
                or entry:match("^jogo_%w+_%x+%.%w+$") -- 7.31: as imagens do catálogo de jogos, que saiu
            then
                victims[#victims + 1] = { path = path, size = attr.size or 0 }
            end
        end
    end
    local n, bytes = 0, 0
    for _, v in ipairs(victims) do
        if os.remove(v.path) then n, bytes = n + 1, bytes + v.size end
    end
    return n, bytes
end

--- Tamanho do cache: (bytes, arquivos).
function CalendarStore.cacheSize(dir)
    local cache = CalendarStore.cacheDir(dir)
    if lfs.attributes(cache, "mode") ~= "directory" then return 0, 0 end
    local bytes, n = 0, 0
    for entry in lfs.dir(cache) do
        local attr = lfs.attributes(cache .. "/" .. entry)
        if attr and attr.mode == "file" then bytes, n = bytes + (attr.size or 0), n + 1 end
    end
    return bytes, n
end

--- URLs listadas em <dir>/calendarios.txt (uma por linha; # = comentário).
--- Facilita colar URLs longas (ex.: endereço secreto do Google) pelo USB.
--- Rótulos: "Trabalho | https://..." ou um comentário "# Trabalho" logo acima da URL.
--- Devolve (lista_de_urls, rótulos[url]).
local urls_memo = {}
local function readFileUrls(path)
    local urls, labels = {}, {}
    local f = io.open(path, "rb")
    if not f then return urls, labels end
    local pending
    for raw in f:lines() do
        local line = raw:gsub("^\239\187\191", ""):gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line == "" then
            pending = nil
        elseif line:sub(1, 1) == "#" then
            local c = line:gsub("^#+%s*", "")
            -- só comentários curtos viram rótulo (não frases de instrução)
            if c ~= "" and #c <= 24 and not c:find("://", 1, true) then pending = c else pending = nil end
        else
            local label, url = line:match("^(.-)%s*|%s*(.-)$")
            if not url or url == "" then label, url = nil, line end
            if label == "" then label = nil end
            local cd = CalDav.normalize(url)
            if cd then url = cd end
            if url:match("^https?://") or url:match("^webcal://") or CalDav.isCalDav(url) then
                table.insert(urls, url)
                labels[url] = label or pending
            end
            pending = nil
        end
    end
    f:close()
    return urls, labels
end

-- cópias: quem recebe pode alterar sem estragar a memória
local function copyUrls()
    local urls, labels = {}, {}
    for i, u in ipairs(urls_memo.urls or {}) do urls[i] = u end
    for k, v in pairs(urls_memo.labels or {}) do labels[k] = v end
    return urls, labels
end

-- O arquivo é lido a cada minuto pelo painel: só relê quando muda.
function CalendarStore.fileUrls(dir)
    local path = dir .. "/calendarios.txt"
    -- 6.0: no bloqueio, a última leitura
    local Safe = require("repouso_safe")
    if not (Safe.locking and urls_memo.path == path and Safe.unchanged(path, urls_memo.gen)) then
        Safe.lockMiss("lista de calendários")
        local gen = Safe.gen
        local a = lfs.attributes(path)
        if not a then urls_memo = { path = path, gen = gen, urls = {}, labels = {} }; return {}, {} end
        local sig = path .. ":" .. tostring(a.modification) .. ":" .. tostring(a.size)
        if urls_memo.sig ~= sig then
            local urls, labels = readFileUrls(path)
            urls_memo = { path = path, sig = sig, urls = urls, labels = labels }
        end
        urls_memo.path, urls_memo.gen = path, gen
    end
    return copyUrls()
end

--- Nome curto e seguro de uma URL para mensagens (sem o caminho secreto).
function CalendarStore.describeUrl(url, labels)
    if labels and labels[url] then return labels[url] end
    local host = (url:match("^[%a%+]+://([^/?#]+)") or "?"):gsub("^.*@", "") -- sem usuário:senha@
    return host .. "/…"
end

function CalendarStore.ensureDir(dir)
    mkdirp(dir)
    mkdirp(CalendarStore.cacheDir(dir))
end

-- Lista de {path, name} de todos os .ics a ler.
local function sources(dir, urls, labels)
    local list = {}
    if lfs.attributes(dir, "mode") == "directory" then
        for entry in lfs.dir(dir) do
            if entry:lower():match("%.ics$") and entry:sub(1, 1) ~= "." then
                table.insert(list, { path = dir .. "/" .. entry, file_name = (entry:gsub("%.[iI][cC][sS]$", "")) })
            end
        end
    end
    for _, url in ipairs(urls or {}) do
        local path = CalendarStore.cacheFileFor(dir, url)
        if lfs.attributes(path, "mode") == "file" then
            table.insert(list, { path = path, label = labels and labels[url], url = true,
                name = (labels and labels[url]) or nil })
        end
    end
    table.sort(list, function(a, b) return a.path < b.path end)
    return list
end

--- Ocorrências entre dois instantes quaisquer (ex.: visão da semana).
local memo = {}
local function memoized(key, fn)
    key = tostring(CalendarStore._signature) .. "#" .. key
    local hit = memo[key]
    if not hit then
        hit = fn()
        local n = 0
        for _ in pairs(memo) do n = n + 1 end
        if n > 12 then memo = {} end -- troca de dia, outro intervalo
        memo[key] = hit
    end
    -- cópia rasa: quem recebe pode reordenar/remover sem estragar a memória
    local copy = {}
    for i, v in ipairs(hit) do copy[i] = v end
    return copy
end

function CalendarStore.between(dir, urls, from, to, labels)
    CalendarStore.upcoming(dir, urls, 0, from, labels)
    return memoized("between:" .. from .. ":" .. to, function()
        return IcsParser.occurrences(CalendarStore._events or {}, from, to)
    end)
end

local function sourceKey(dir, urls)
    return tostring(dir) .. "\n" .. table.concat(urls or {}, "\n")
end

--- 6.0: no bloqueio, os eventos já lidos para estas fontes servem.
local function trusted(dir, urls)
    local Safe = require("repouso_safe")
    if not (Safe.locking and CalendarStore._events ~= nil and CalendarStore._source_key == sourceKey(dir, urls)) then
        return false
    end
    -- um calendário baixado aqui depois da leitura: lê de novo
    for _, url in ipairs(urls or {}) do
        if not Safe.unchanged(CalendarStore.cacheFileFor(dir, url), CalendarStore._source_gen) then return false end
    end
    return true
end

function CalendarStore.hasSources(dir, urls)
    if trusted(dir, urls) then return (CalendarStore._source_count or 0) > 0 end
    return #sources(dir, urls) > 0
end

--- Ocorrências entre agora (início do dia) e N dias à frente.
function CalendarStore.upcoming(dir, urls, days_ahead, now, labels)
    if trusted(dir, urls) then return CalendarStore._occurrences(days_ahead, now) end
    local Safe = require("repouso_safe")
    Safe.lockMiss("calendários")
    local gen = Safe.gen
    local list = sources(dir, urls, labels)
    local sig = {}
    for _, s in ipairs(list) do
        local a = lfs.attributes(s.path) or {}
        table.insert(sig, s.path .. ":" .. tostring(a.modification) .. ":" .. tostring(a.size))
    end
    for _, s in ipairs(list) do table.insert(sig, tostring(s.name)) end
    sig = table.concat(sig, "|")
    if sig ~= CalendarStore._signature or not CalendarStore._events then
        local events, names = {}, {}
        local unsupported = 0
        for _, s in ipairs(list) do
            local ok, parsed, meta = pcall(IcsParser.parse, readFile(s.path))
            if ok then
                unsupported = unsupported + ((meta and meta.unsupported) or 0)
                -- rótulo: o do calendarios.txt, senão X-WR-CALNAME, senão o arquivo
                local name = s.name or (meta and meta.name) or s.file_name or "Calendário"
                names[name] = true
                for _, ev in ipairs(parsed) do
                    ev.calendar = name
                    table.insert(events, ev)
                end
            else
                logger.warn("Repouso: erro ao ler", s.path, parsed)
            end
        end
        local n = 0
        for _ in pairs(names) do n = n + 1 end
        -- só o que ainda pode aparecer: eventos únicos já passados saem
        local okp, kept = pcall(IcsParser.dropPast, events, (now or os.time()) - 2 * 86400)
        if okp then events = kept end
        CalendarStore._events = events
        CalendarStore._signature = sig
        CalendarStore.calendar_count = n
        CalendarStore.unsupported_count = unsupported
    end
    CalendarStore._source_key, CalendarStore._source_gen = sourceKey(dir, urls), gen
    CalendarStore._source_count = #list
    return CalendarStore._occurrences(days_ahead, now)
end

--- Ocorrências dos eventos já lidos, de hoje até `days_ahead` dias.
function CalendarStore._occurrences(days_ahead, now)
    now = now or os.time()
    local d = os.date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    d.isdst = nil
    -- a partir de agora: eventos já terminados somem, os em andamento ficam
    -- expande o dia inteiro uma vez e filtra o que já terminou a cada chamada
    local day_start = os.time(d)
    local to = os.time{ year = d.year, month = d.month, day = d.day + (days_ahead or 7), hour = 0 }
    local all = memoized("upcoming:" .. day_start .. ":" .. to, function()
        return IcsParser.occurrences(CalendarStore._events, day_start, to)
    end)
    local out = {}
    for _, o in ipairs(all) do
        -- mesmo critério do parser: termina depois de agora
        if math.max(o.finish or o.start, o.start + 1) > now then
            out[#out + 1] = o
        end
    end
    return out
end

function CalendarStore.invalidate()
    memo = {}
    CalendarStore._events = nil
    CalendarStore._signature = nil
    CalendarStore._source_key, CalendarStore._source_count = nil, nil
    CalendarStore.calendar_count = nil
end

---------------------------------------------------------------------------
-- Download
---------------------------------------------------------------------------
--- Baixa todas as URLs. Retorna (sucessos, lista_de_erros).
function CalendarStore.downloadAll(dir, urls, labels)
    CalendarStore.ensureDir(dir)
    local okc, errors = 0, {}
    for _, url in ipairs(urls or {}) do
        local real = url:gsub("^webcal://", "https://")
        local ok, data, err, headers, meta
        if CalDav.isCalDav(url) then
            -- CalDAV: usuário e senha do Armazenamento em nuvem; só uma janela de datas
            local srv = CalDav.findServer(url, (CalendarStore.cloudServers or function()
                return require("repouso_mindwtr").cloudServers() end)())
            if not srv then
                ok, data, err =
                    true, nil, "cadastre este servidor no Armazenamento em nuvem do KOReader (usuário e senha)"
            else
                local now = os.time()
                ok, data, err = pcall(CalDav.fetch, url, srv, now - 14 * 86400, now + 400 * 86400)
            end
        else
            -- 7.1: com o calendário já guardado, pede só se mudou (304 = igual)
            local cache = CalendarStore.cacheFileFor(dir, url)
            local have = lfs.attributes(cache, "mode") == "file"
            local hdr = have and HttpClient.conditionalHeaders(HttpClient.readValidators(cache .. ".meta")) or nil
            local code
            ok, data, err, code, headers = pcall(HttpClient.get, real, "text/calendar, */*", nil, hdr)
            if ok and code == 304 and have then
                CalendarStore.unchanged = (CalendarStore.unchanged or 0) + 1
                okc = okc + 1
                goto continue
            end
            meta = cache .. ".meta"
        end
        if ok and data and data:find("BEGIN:VCALENDAR", 1, true) then
            if writeFile(CalendarStore.cacheFileFor(dir, url), data) then
                okc = okc + 1
                -- só depois do calendário no disco: senão, um 304 manteria o velho para sempre
                if meta then pcall(HttpClient.writeValidators, meta, HttpClient.validatorsOf(headers)) end
            else
                table.insert(errors, CalendarStore.describeUrl(url, labels) .. ": não foi possível gravar o cache")
            end
        else
            local msg = (not ok and tostring(data)) or err or "resposta não é um calendário"
            -- não mostra/registra a URL inteira: ela é secreta
            table.insert(errors, CalendarStore.describeUrl(url, labels) .. ": " .. msg)
            logger.warn("Repouso: falha ao baixar", CalendarStore.describeUrl(url, labels), msg)
        end
        ::continue::
    end
    CalendarStore.invalidate()
    return okc, errors
end

function CalendarStore.removeCache(dir, url)
    os.remove(CalendarStore.cacheFileFor(dir, url))
    CalendarStore.invalidate()
end

return CalendarStore
