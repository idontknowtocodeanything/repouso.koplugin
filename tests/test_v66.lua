-- 6.6: cofre do Obsidian por WebDAV, X-Ray (original e offline), Page
-- Scrubber direto no leitor, estação no Almanaque, próximas leituras fora
-- do livro, painel que passa a vez sem a tela do SimpleUI e desbloqueio na hora.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a"); f:close()
    return s
end
local function writeFile(path, data)
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end
local function rmrf(path)
    local mode = lfs.attributes(path, "mode")
    if mode == "directory" then
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." then rmrf(path .. "/" .. name) end
        end
        lfs.rmdir(path)
    elseif mode then
        os.remove(path)
    end
end

---------------------------------------------------------------------------
-- Servidor WebDAV de mentira (em memória)
---------------------------------------------------------------------------
local function fakeDav(base_path)
    local dav = { files = {}, dirs = {}, log = {}, n = 0, etag_on_put = true, deny = false }
    local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
    local function encode(s) return (s:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
    function dav.put(rel, body)
        dav.n = dav.n + 1
        dav.files[rel] = { body = body, etag = "e" .. dav.n }
    end
    local function relOf(url)
        local path = decode(url:match("^%a+://[^/]*(.*)$") or url)
        path = path:gsub("/+$", "")
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
        return nil
    end
    local function entry(rel, is_dir, f)
        local href = encode(base_path .. (rel ~= "" and ("/" .. rel) or "")) .. (is_dir and "/" or "")
        if is_dir then
            return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop>"
                .. "<D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>"
        end
        return "<D:response><D:href>" .. href .. "</D:href><D:propstat><D:prop><D:resourcetype/>"
            .. "<D:getetag>\"" .. f.etag .. "\"</D:getetag><D:getcontentlength>" .. (f.size or #f.body)
            .. "</D:getcontentlength></D:prop></D:propstat></D:response>"
    end
    function dav.request(url, opts)
        local method = opts.method or "GET"
        dav.log[#dav.log + 1] = method .. " " .. url
        if dav.deny then return nil, "HTTP 401", 401 end
        local rel = relOf(url)
        if not rel then return nil, "HTTP 404", 404 end
        if method == "PROPFIND" then
            local parts = { '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">' }
            if dav.files[rel] then
                parts[#parts + 1] = entry(rel, false, dav.files[rel])
            else
                local prefix = rel == "" and "" or (rel .. "/")
                parts[#parts + 1] = entry(rel, true)
                local subdirs = {}
                for r, f in pairs(dav.files) do
                    if r:sub(1, #prefix) == prefix then
                        local rest = r:sub(#prefix + 1)
                        local sub = rest:match("^([^/]+)/")
                        if sub then subdirs[sub] = true else parts[#parts + 1] = entry(r, false, f) end
                    end
                end
                for d in pairs(dav.dirs) do
                    if d:sub(1, #prefix) == prefix and not d:sub(#prefix + 1):find("/") and d ~= rel then
                        subdirs[d:sub(#prefix + 1)] = true
                    end
                end
                for sub in pairs(subdirs) do parts[#parts + 1] = entry(prefix .. sub, true) end
            end
            parts[#parts + 1] = "</D:multistatus>"
            return table.concat(parts), nil, 207
        elseif method == "GET" then
            local f = dav.files[rel]
            if not f then return nil, "HTTP 404", 404 end
            return f.body, nil, 200
        elseif method == "PUT" then
            dav.put(rel, opts.body)
            return "", nil, 201, dav.etag_on_put and { etag = '"' .. dav.files[rel].etag .. '"' } or {}
        elseif method == "MKCOL" then
            dav.dirs[rel] = true
            return "", nil, 201
        end
        return nil, "HTTP 405", 405
    end
    function dav.count(method)
        local n = 0
        for _, l in ipairs(dav.log) do if l:sub(1, #method + 1) == method .. " " then n = n + 1 end end
        return n
    end
    return dav
end

local Vault = require("repouso_vault")

T.suite("6.6: cofre: o que entra na cópia")
T.ok(Vault.wanted("a.md"), "nota")
T.ok(Vault.wanted("Diário/2026-12-14.md"), "nota numa pasta")
T.ok(Vault.wanted(".obsidian/daily-notes.json"), "configuração das notas diárias")
T.ok(not Vault.wanted(".trash/x.md"), "lixeira do Obsidian fica de fora")
T.ok(not Vault.wanted("img.png"), "imagens ficam de fora")
T.ok(not Vault.wanted(".obsidian/workspace.json"), "o resto da configuração fica de fora")
T.ok(not Vault.wanted("Pergunta?.md"), "nome que o Kindle (FAT32) não aceita fica de fora")
T.ok(not Vault.wanted("a: b.md"), "dois-pontos também")
T.eq(Vault.url("https://dav.test/dav/Koofr", "/Obsidian", "Para ler depois/n.md"),
    "https://dav.test/dav/Koofr/Obsidian/Para%20ler%20depois/n.md", "endereço com espaço")
T.eq(Vault.url("https://dav.test/dav/Koofr/", "/", "", true), "https://dav.test/dav/Koofr/", "raiz do servidor")
T.eq(Vault.conflictName("pasta/a.md"), "pasta/a (Kindle).md", "nome da versão do Kindle")
T.eq(Vault.conflictName("a.md", function(n) return n == "a (Kindle).md" end), "a (Kindle 2).md", "sem repetir nome")
local list = Vault.parsePropfind('<d:multistatus xmlns:d="DAV:"><d:response><d:href>https://x.test/dav/O/a%20b.md</d:href>'
    .. '<d:propstat><d:prop><d:getetag>W/"abc"</d:getetag><d:getcontentlength>12</d:getcontentlength></d:prop></d:propstat></d:response></d:multistatus>')
T.eq(#list, 1, "uma entrada")
T.eq(list[1].path, "dav/O/a b.md", "endereço completo decodificado")
T.eq(Vault.sig(list[1]), "abc", "ETag fraco sem aspas")
T.eq(Vault.sig({ mod = "Mon", size = 3 }), "Mon|3", "sem ETag: data e tamanho")

T.suite("6.6: cofre: primeira cópia")
local root = TESTDIR .. "/cofre66"
rmrf(root)
lfs.mkdir(root)
local dir = root .. "/Obsidian"
local manifest = root .. "/obsidian-sync.lua"
local dav = fakeDav("/dav/Koofr/Obsidian")
dav.put("a.md", "# A\n- [ ] tarefa\n")
dav.put("Diário/2026-12-14.md", "- [ ] hoje\n")
dav.put(".obsidian/daily-notes.json", '{"folder":"Diário","format":"YYYY-MM-DD"}')
dav.put(".trash/velha.md", "x")
dav.put("img.png", "PNG")
dav.put("grande.md", "y")
dav.files["grande.md"].size = Vault.MAX_FILE + 1
local cfg = { address = "https://dav.test/dav/Koofr", folder = "/Obsidian", user = "u", pass = "p", dir = dir, manifest = manifest }
local res, err = Vault.sync(cfg, dav)
T.ok(res ~= nil, "sincronizou: " .. tostring(err))
T.eq(res.down, 3, "baixou 3 (notas e configuração)")
T.eq(res.up, 0, "nada a enviar")
T.eq(readAll(dir .. "/a.md"), "# A\n- [ ] tarefa\n", "nota baixada inteira")
T.eq(readAll(dir .. "/Diário/2026-12-14.md"), "- [ ] hoje\n", "subpasta criada")
T.ok(readAll(dir .. "/.obsidian/daily-notes.json") ~= nil, "configuração das notas diárias")
T.eq(readAll(dir .. "/.trash/velha.md"), nil, "lixeira não desce")
T.eq(readAll(dir .. "/img.png"), nil, "imagem não desce")
T.eq(readAll(dir .. "/grande.md"), nil, "arquivo grande demais não desce")
T.ok(lfs.attributes(manifest, "mode") == "file", "guardou o estado")
local okauth = false
for _, l in ipairs(dav.log) do if l:find("PROPFIND", 1, true) then okauth = true end end
T.ok(okauth, "listou com PROPFIND")
T.eq(Vault.summary(res), "3 notas baixadas", "resumo")

T.suite("6.6: cofre: sem mudanças, só lista")
dav.log = {}
res = Vault.sync(cfg, dav)
T.eq(Vault.summary(res), "em dia", "em dia")
T.eq(dav.count("GET"), 0, "nada baixado de novo")
T.eq(dav.count("PUT"), 0, "nada enviado")

T.suite("6.6: cofre: mudou no servidor")
dav.put("a.md", "# A\n- [x] tarefa\n- [ ] outra\n")
res = Vault.sync(cfg, dav)
T.eq(res.down, 1, "baixou a nota mudada")
T.eq(readAll(dir .. "/a.md"), "# A\n- [x] tarefa\n- [ ] outra\n", "versão nova no Kindle")

T.suite("6.6: cofre: novo no Kindle sobe (com a pasta)")
lfs.mkdir(dir .. "/Para ler depois")
writeFile(dir .. "/Para ler depois/Notícia.md", "# Notícia\n")
dav.log = {}
res = Vault.sync(cfg, dav)
T.eq(res.up, 1, "enviou 1")
T.eq(dav.files["Para ler depois/Notícia.md"] and dav.files["Para ler depois/Notícia.md"].body, "# Notícia\n", "chegou ao servidor")
T.ok(dav.count("MKCOL") >= 1, "criou a pasta no servidor")
dav.log = {}
res = Vault.sync(cfg, dav)
T.eq(Vault.summary(res), "em dia", "depois de enviar: em dia (ETag da resposta)")

T.suite("6.6: cofre: servidor sem ETag na resposta do envio")
dav.etag_on_put = false
writeFile(dir .. "/Para ler depois/Outra.md", "# Outra notícia\n")
res = Vault.sync(cfg, dav)
T.eq(res.up, 1, "enviou")
res = Vault.sync(cfg, dav)
T.eq(Vault.summary(res), "em dia", "perguntou a versão ao servidor: em dia")
dav.etag_on_put = true

T.suite("6.6: cofre: mudou no Kindle")
writeFile(dir .. "/a.md", "# A\n- [x] tarefa\n- [x] outra\n- [ ] do Kindle\n")
res = Vault.sync(cfg, dav)
T.eq(res.up, 1, "enviou a nota mudada")
T.eq(dav.files["a.md"].body, "# A\n- [x] tarefa\n- [x] outra\n- [ ] do Kindle\n", "servidor com a versão do Kindle")

T.suite("6.6: cofre: mudou dos dois lados — nada se perde")
dav.put("a.md", "versão do computador\n")
writeFile(dir .. "/a.md", "versão do Kindle, mais longa\n")
res = Vault.sync(cfg, dav)
T.eq(res.conflicts, 1, "um conflito")
T.eq(readAll(dir .. "/a.md"), "versão do computador\n", "a nota fica com a do servidor")
T.eq(readAll(dir .. "/a (Kindle).md"), "versão do Kindle, mais longa\n", "a do Kindle fica ao lado")
T.eq(dav.files["a (Kindle).md"] and dav.files["a (Kindle).md"].body, "versão do Kindle, mais longa\n", "e também no servidor")
res = Vault.sync(cfg, dav)
T.eq(Vault.summary(res), "em dia", "depois do conflito: em dia")

T.suite("6.6: cofre: apagados")
dav.files["Diário/2026-12-14.md"] = nil
res = Vault.sync(cfg, dav)
T.eq(res.removed, 1, "apagado no servidor sai do Kindle")
T.eq(readAll(dir .. "/Diário/2026-12-14.md"), nil, "saiu")
os.remove(dir .. "/a.md")
res = Vault.sync(cfg, dav)
T.eq(res.down, 1, "apagado só no Kindle volta do servidor")
T.ok(dav.files["a.md"] ~= nil, "o Kindle nunca apaga no servidor")
writeFile(dir .. "/b.md", "só aqui\n")
T.eq(Vault.sync(cfg, dav).up, 1, "nova no Kindle sobe")
dav.files["b.md"] = nil
writeFile(dir .. "/b.md", "só aqui, editada depois\n")
res = Vault.sync(cfg, dav)
T.eq(res.up, 1, "apagado lá mas editado aqui: sobe de novo")
T.eq(res.removed, 0, "não apaga o que mudou aqui")

T.suite("6.6: cofre: primeira vez com cópia dos dois lados")
os.remove(manifest)
dav.put("c.md", "do servidor\n")
writeFile(dir .. "/c.md", "do Kindle\n")
dav.log = {}
res = Vault.sync(cfg, dav)
T.eq(res.conflicts, 1, "diferentes: as duas versões")
T.eq(res.up, 1, "só a versão do Kindle sobe")
T.eq(readAll(dir .. "/c.md"), "do servidor\n", "a do servidor no lugar")
T.eq(readAll(dir .. "/c (Kindle).md"), "do Kindle\n", "a do Kindle ao lado")
T.eq(Vault.summary(Vault.sync(cfg, dav)), "em dia", "iguais: só anota")

T.suite("6.6: cofre: outra pasta no servidor começa do zero sem apagar")
local dav2 = fakeDav("/dav/Koofr/Outro")
local cfg2 = {}
for k, v in pairs(cfg) do cfg2[k] = v end
cfg2.folder = "/Outro"
res = Vault.sync(cfg2, dav2)
T.eq(res.removed, 0, "nada apagado no Kindle")
T.ok(res.up > 0, "a cópia sobe para a pasta nova")
T.ok(readAll(dir .. "/a.md") ~= nil, "a nota continua no Kindle")

T.suite("6.6: cofre: primeira cópia grande para no tempo e continua")
local dav3 = fakeDav("/dav/Koofr/Grande")
for i = 1, 30 do dav3.put(string.format("n%02d.md", i), "nota " .. i .. "\n") end
local cfg3 = { address = "https://dav.test/dav/Koofr", folder = "/Grande", dir = root .. "/Grande",
    manifest = root .. "/grande-sync.lua", budget = -1 }
res = Vault.sync(cfg3, dav3)
T.ok(res.partial, "parou no tempo")
T.ok(Vault.summary(res):find("continua na próxima", 1, true) ~= nil, "avisa")
cfg3.budget = nil
res = Vault.sync(cfg3, dav3)
T.eq(res.down, 30, "na próxima, o resto")
T.ok(not res.partial, "terminou")
local real_every = Vault.SAVE_EVERY
Vault.SAVE_EVERY = 5
for i = 31, 40 do dav3.put(string.format("n%02d.md", i), "nota " .. i .. "\n") end
local real_save, saves = Vault.saveManifest, 0
Vault.saveManifest = function(...) saves = saves + 1; return real_save(...) end
res = Vault.sync(cfg3, dav3)
Vault.saveManifest = real_save
T.eq(res.down, 10, "baixou as 10 novas")
T.ok(saves >= 3, "guardado gravado no meio do caminho (se o processo cair, não recomeça): " .. saves)
Vault.SAVE_EVERY = real_every

T.suite("6.6: cofre: erros")
dav.deny = true
res, err = Vault.sync(cfg, dav)
T.eq(res, nil, "sem sincronizar")
T.ok(tostring(err):find("senha", 1, true) ~= nil, "senha recusada: " .. tostring(err))
dav.deny = false
res, err = Vault.sync({ address = "https://dav.test/dav/Koofr", folder = "/Nada", dir = dir }, dav)
T.eq(res, nil, "pasta inexistente")
T.ok(tostring(err):find("não encontrado", 1, true) ~= nil, "avisa: " .. tostring(err))
T.eq(Vault.sync({}, dav), nil, "sem configuração")

T.suite("6.6: cofre: no plugin")
local Mindwtr = require("repouso_mindwtr")
local real_servers = Mindwtr.cloudServers
Mindwtr.cloudServers = function()
    return { { name = "Koofr", address = "https://dav.test/dav/Koofr", username = "u", password = "p", folder = "/" } }
end
T.eq(plug:vaultCloudRef(), nil, "sem servidor de início")
T.eq((plug:vaultSource()), nil, "nada a sincronizar")
local function vaultRows()
    local by, n = {}, 0
    for _, r in ipairs(require("repouso_panels").panelSettingsRows(plug, "notes")) do by[r.label], n = r, n + 1 end
    return by, n
end
local items, n_items = vaultRows()
T.eq(n_items, 3, "7.24: sem servidor, só a pasta, o servidor e a integração")
T.eq(items["Servidor WebDAV ›"].desc, "só no Kindle", "sincronização desligada")
local Saved = require("repouso_saved")
T.eq(Saved.dir(plug), Saved.defaultDir(), "salvas no lugar de sempre")
plug:useVaultCloud({ name = "Koofr", address = "https://dav.test/dav/Koofr" }, "Obsidian")
S.runScheduled()
T.eq(plug:getSetting("obsidian_remote"), "/Obsidian", "pasta do servidor normalizada")
T.ok(type(plug:getSetting("obsidian_vault")) == "string", "pasta no Kindle sugerida")
plug:setSetting("obsidian_vault", dir)
local src = plug:vaultSource()
T.ok(src ~= nil, "configurado")
T.eq(src.user, "u", "usuário vem do Armazenamento em nuvem")
T.eq(src.folder, "/Obsidian", "pasta escolhida")
T.ok(src.manifest:find("obsidian-sync.lua", 1, true) ~= nil, "estado guardado com os dados do plugin")
T.eq(plug:getSetting("obsidian_pass"), nil, "senha nunca nas configurações")
items, n_items = vaultRows()
T.eq(n_items, 5, "com servidor e pasta: Sincronizar agora e Esquecer a pasta")
T.eq(items["Servidor WebDAV ›"].desc, "Koofr · /Obsidian", "a linha mostra o servidor e a pasta")
T.ok(items["Sincronizar agora ›"] and items["Esquecer a pasta ›"], "as duas")
T.eq(Saved.dir(plug), dir .. "/Para ler depois", "salvas entram no cofre")
plug:setSetting("news_save_dir", root .. "/minhas")
T.eq(Saved.dir(plug), root .. "/minhas", "pasta escolhida pelo usuário vence")
plug:setSetting("news_save_dir", nil)
local keys = table.concat(Dashboard.exportKeys(), ",")
T.ok(keys:find("obsidian_cloud", 1, true) ~= nil, "servidor do cofre vai no arquivo de configurações")
T.ok(not keys:find("vault_last", 1, true), "estado da sincronização não vai")

-- Sincronizar agora, aqui mesmo, com o servidor de mentira
local Http = require("repouso_http")
local real_request = Http.request
Http.request = function(url, opts) return dav.request(url, opts) end
plug:setSetting("bg_downloads", false)
dav.put("nova.md", "nova\n")
local done = false
plug:download(false, "vault", false, function() done = true end)
for _ = 1, 20 do S.runScheduled() end
Http.request = real_request
T.ok(done, "etapa terminou")
T.eq(readAll(dir .. "/nova.md"), "nova\n", "baixou pelo Sincronizar agora")
T.ok(type(plug:getSetting("vault_last")) == "number", "anotou a hora")
T.ok(tostring(plug:vaultStatus()):find("hoje", 1, true) ~= nil, "status: " .. tostring(plug:vaultStatus()))
T.ok(tostring(vaultRows()["Sincronizar agora ›"].desc):find("hoje", 1, true) == 1, "a linha mostra a última vez")
plug:stopVaultSync()
T.eq(plug:vaultCloudRef(), nil, "parou de sincronizar")
T.eq(plug:getSetting("obsidian_vault"), dir, "a cópia continua no Kindle")
plug:setSetting("bg_downloads", nil)
plug:setSetting("obsidian_vault", nil)
Mindwtr.cloudServers = real_servers
rmrf(root)

---------------------------------------------------------------------------
T.suite("6.6: X-Ray original e offline")
T.eq(Dashboard.xrayModule(nil), nil, "sem leitor")
T.eq(Dashboard.xrayModule({}), nil, "sem o plugin")
local xo = { name = "offline" }
local m, xname = Dashboard.xrayModule({ offlinexray = xo })
T.eq(m, xo, "a versão offline")
T.eq(xname, "offlinexray", "com o nome dela")
local xu = { name = "original" }
T.eq((Dashboard.xrayModule({ xray = xu, offlinexray = xo })), xu, "as duas: a original primeiro")

local Plugins = require("repouso_plugins")
local pdir = TESTDIR .. "/plugins66"
rmrf(pdir)
lfs.mkdir(pdir)
Plugins.DIRS = { pdir }
local function settings(t)
    return { readSetting = function(_, k) return t[k] end, isTrue = function(_, k) return t[k] == true end }
end
T.ok(not Plugins.xrayInstalled(settings({})), "sem X-Ray instalado")
T.eq(Plugins.xrayInfo(plug, { file = "/b/x.epub" }, settings({})), nil, "sem o plugin: nada")
lfs.mkdir(pdir .. "/offlinexray.koplugin")
T.ok(Plugins.xrayInstalled(settings({})), "a versão offline conta")
T.ok(not Plugins.xrayInstalled(settings({ plugins_disabled = { offlinexray = true } })), "desativado não conta")
T.eq(Plugins.xrayInfo(plug, nil, settings({})).state, "open_book", "sem livro: abrir um livro")
plug._xray_people = { file = "/b/x.epub", list = { { name = "Ana" } }, where = "cap. 2" }
local xi = Plugins.xrayInfo(plug, { file = "/b/x.epub" }, settings({}))
T.eq(xi.state, "people", "personagens do capítulo")
T.eq(#xi.list, 1, "com a lista")
plug._xray_people = nil

T.suite("6.6: Page Scrubber: estado no painel")
T.eq(Plugins.studyInfo({ file = "/b/x.epub" }, os.time(), settings({})), nil, "sem o plugin: nada")
lfs.mkdir(pdir .. "/page_scrubber.koplugin")
T.eq(Plugins.studyInfo(nil, os.time(), settings({})).state, "no_book", "sem livro")
T.eq(Plugins.studyInfo({ file = "/b/x.epub" }, os.time(), settings({})).state, "off", "modo Estudo desligado")
local si = Plugins.studyInfo({ file = "/b/x.epub" }, os.time(), settings({ page_scrubber_review_mode = "all" }))
T.ok(si.state == "empty" or si.state == "done", "ligado, sem cartões: " .. tostring(si.state))
Plugins.DIRS = nil
rmrf(pdir)

T.suite("6.6: Estudar e X-Ray vão direto ao leitor aberto")
package.preload["ui/event"] = package.preload["ui/event"] or function()
    return { new = function(_, name, ...) return { name = name, handler = "on" .. name, args = { ... } } end }
end
local events, xr_called = {}, false
local reader = { document = { file = "/b/x.epub" },
    handleEvent = function(_, ev) events[#events + 1] = ev.handler or ev.name end,
    offlinexray = { onShowXRayCharacters = function() xr_called = true end } }
local real_rui = package.loaded["apps/reader/readerui"]
package.loaded["apps/reader/readerui"] = { instance = reader }
local closed_flag
plug.standby_screen = { handOff = function(scr, why) closed_flag = why end }
T.ok(Plugins.openStudy(plug, "/b/x.epub"), "livro já aberto")
S.runScheduled()
T.ok(#events == 1 and tostring(events[1]):find("PageScrubberStudy", 1, true) ~= nil,
    "evento entregue ao leitor: " .. tostring(events[1]))
T.ok(closed_flag ~= nil, "o painel passou a vez")
Plugins.openXray(plug, "/b/x.epub")
S.runScheduled()
T.ok(xr_called, "lista de personagens da versão offline")
package.loaded["apps/reader/readerui"] = real_rui
plug.standby_screen = nil

T.suite("6.6: painel passa a vez sem a tela inicial do SimpleUI")
local Screen = require("repouso_screen")
local fake = setmetatable({}, { __index = Screen })
fake.handOff(fake, "teste")
T.ok(fake._navbar_closing_intentionally == true, "marca de fechamento de propósito")
T.eq(fake._close_reason, "teste", "motivo anotado")

---------------------------------------------------------------------------
T.suite("6.6: estação do ano no Almanaque")
local function at(y, mo, d) return os.time{ year = y, month = mo, day = d, hour = 12 } end
local si2 = V.seasonInfo(at(2026, 12, 14), true)
T.eq(si2.name, "Primavera", "dezembro no sul: primavera")
T.eq(si2.next_name, "Verão", "depois vem o verão")
T.eq(si2.next_days, 7, "em 7 dias")
T.eq(V.seasonInfo(at(2026, 12, 14), false).name, "Outono", "no norte: outono")
T.eq(V.seasonInfo(at(2026, 1, 10), true).name, "Verão", "janeiro no sul: verão")
T.eq(V.seasonInfo(at(2026, 1, 10), true).next_name, "Outono", "virada de ano")
T.eq(V.seasonText(at(2026, 12, 20), true), "Primavera · verão amanhã", "amanhã")
T.eq(V.seasonText(at(2026, 12, 21), true), "Começa: verão", "no primeiro dia")
T.ok(V.seasonText(at(2026, 6, 1), true):find("Outono", 1, true) == 1, "junho no sul: outono")

T.suite("6.6: fora do livro, o espaço do X-Ray mostra as próximas leituras")
local list_, label_, _, kind_ = V.sideList({ aside = { label = "PRÓXIMAS LEITURAS", list = { { name = "Livro", desc = "Autora" } } } })
T.eq(#list_, 1, "a lista")
T.eq(kind_, "aside", "tipo")
T.ok(label_ ~= nil and label_ ~= "", "com o título")
local _, _, _, k2 = V.sideList({ xray_people = { { name = "Ana" } }, aside = { list = { { name = "L" } } } })
T.eq(k2, "people", "com personagens, eles vêm primeiro")
T.eq(V.sideList({}), nil, "sem nada: nada")

---------------------------------------------------------------------------
T.suite("6.6: migração e desbloqueio na hora")
local DEFAULTS = require("repouso_defaults")
T.eq(DEFAULTS.lock_tap_secs, 0, "padrão: fecha na hora")
T.eq(DEFAULTS.almanac_season, true, "estação ligada")
T.eq(DEFAULTS.almanac_moon, true, "7.0.6: a lua voltou (ligada)")
local function store(t)
    return { readSetting = function(_, k) return t[k] end, saveSetting = function(_, k, v) t[k] = v end,
        delSetting = function(_, k) t[k] = nil end, data = t }
end
local st = store({ almanac_moon = false, lock_tap_secs = 8 })
Dashboard.migrateOptions66(st)
T.eq(st.data.almanac_season, false, "lua desligada → estação desligada")
T.eq(st.data.almanac_moon, nil, "ajuste velho apagado")
T.eq(st.data.lock_tap_secs, nil, "8 s antigos → padrão novo (na hora)")
st = store({ lock_tap_secs = 15 })
Dashboard.migrateOptions66(st)
T.eq(st.data.lock_tap_secs, 15, "quem escolheu outro tempo continua com ele")
T.eq(st.data.almanac_season, nil, "estação no padrão")
