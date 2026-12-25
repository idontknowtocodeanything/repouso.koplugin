-- 7.1: limpeza automática das notícias, rascunho automático das notas
-- (com "Salvar e nova" e a barra de Markdown), jornal do dia, pedidos
-- condicionais (ETag / Last-Modified), carimbos gravados juntos e o
-- intervalo do relógio do painel.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local RSS = require("repouso_rss")
local HttpClient = require("repouso_http")
local Draft = require("repouso_notedraft")
local Digest = require("repouso_digest")
local Panels = require("repouso_panels")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local root = (os.getenv("TESTDIR") or "/tmp") .. "/v71"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local function writeAll(p, s) local f = assert(io.open(p, "wb")); f:write(s); f:close() end
local NOW = 1800000000
local DAY = 86400

---------------------------------------------------------------------------
T.suite("7.1: limpeza das notícias")
local function item(feed, n, age_days)
    return { group = "G", feed = feed, title = feed .. " " .. n, key = feed .. n, link = "https://exemplo.org/" .. feed .. n,
        time = NOW - age_days * DAY - n }
end
RSS.per_feed_max, RSS.max_age_days = 20, 14
local items = {}
for n = 1, 30 do items[#items + 1] = item("A", n, 0) end
for n = 1, 5 do items[#items + 1] = item("B", n, 40) end -- feed parado, tudo velho
items[#items + 1] = { group = "G", feed = "C", title = "sem data" }
local kept, removed = RSS.cleanup(items, NOW)
local per = {}
for _, it in ipairs(kept) do per[it.feed] = (per[it.feed] or 0) + 1 end
T.eq(per.A, 20, "no máximo 20 por feed")
T.eq(per.B, RSS.KEEP_MIN, "feed parado: ficam só as 3 mais novas")
T.eq(per.C, 1, "notícia sem data não sai pela idade")
T.eq(removed, 10 + 2, "quantas saíram")
T.eq(kept[1].title, "A 1", "as mais novas primeiro")
T.ok(kept[#kept].time == nil, "sem data, no fim")
RSS.max_age_days = 0
local _, r0 = RSS.cleanup({ item("B", 1, 400), item("B", 2, 400), item("B", 3, 400), item("B", 4, 400) }, NOW)
T.eq(r0, 0, "idade 0: nada sai pela idade")
RSS.max_age_days = 14

-- sem rede, uma vez por dia: regrava a lista e apaga textos e marcas que sobraram
local dir = root .. "/ics"
os.execute("mkdir -p '" .. dir .. "/.cache/news'")
local cache = {}
for n = 1, 25 do cache[#cache + 1] = item("A", n, 0) end
writeAll(RSS.cachePath(dir), RSS.serialize({ fetched_at = NOW, items = cache }))
RSS.invalidate()
writeAll(RSS.bodyDir(dir) .. "/A1.txt", "texto um")
writeAll(RSS.bodyDir(dir) .. "/A25.txt", "texto velho")
writeAll(RSS.bodyDir(dir) .. "/x.txt.tmp", "resto")
writeAll(RSS.bodyDir(dir) .. "/sumiu.txt", "de uma notícia que saiu")
local res = RSS.prune(dir, NOW)
T.eq(res.items, 5, "saíram as 5 além do limite")
T.eq(res.files, 3, "textos sem notícia e restos .tmp apagados")
T.ok(readAll(RSS.bodyDir(dir) .. "/A1.txt") ~= nil, "o texto de uma notícia que ficou continua")
RSS.invalidate()
T.eq(#RSS.load(dir).items, 20, "a lista regravada")
local res2 = RSS.prune(dir, NOW)
T.eq(res2.items + res2.files, 0, "de novo: nada a fazer (sem regravar)")

-- pelo plugin: marcas de "lida" de notícias que já saíram também somem
local old_dir, old_conf = plug.icsDir, plug.newsConfigured
plug.icsDir = function() return dir end
plug.newsConfigured = function() return true end
plug:setSetting("news_read", { "A1", "A2", "sumiu-faz-tempo" })
plug:setSetting("news_per_feed", 10)
Dashboard._news_pruned = nil
local pr = plug:pruneNews(NOW)
T.eq(pr.items, 10, "o limite escolhido vale (10 por feed)")
T.eq(pr.read, 1, "a marca de uma notícia que saiu some")
T.eq(#plug:getSetting("news_read"), 2, "as outras ficam")
T.eq(plug:pruneNews(NOW), nil, "uma vez por dia")
require("repouso_safe").locking = true
T.eq(plug:pruneNews(NOW + DAY), nil, "no bloqueio: nada")
require("repouso_safe").locking = false
plug:setSetting("news_per_feed", nil)

-- ajustes da página Notícias
local old_groups = RSS.groups
RSS.groups = function() return { { title = "G", feeds = {} } }, "rss" end
local rows = Panels.panelSettingsRows(plug, "news")
RSS.groups = old_groups
local clean = {}
for _, r in ipairs(rows) do if r.group == "news_clean" then clean[#clean + 1] = r end end
T.eq(#clean, 2, "Ajustes: limite por feed e idade")
T.ok(clean[1].label:find("20", 1, true) ~= nil, "padrão: 20 por feed")
T.ok(clean[2].label:find("mais de 3 dias", 1, true) ~= nil and clean[2].desc:find("14", 1, true) ~= nil,
    "padrão: 3 dias, e 14 no feed (7.25: a linha diz os dois)")
clean[1].toggle()
T.eq(plug:getSetting("news_per_feed"), 40, "um toque troca o valor")
plug:setSetting("news_per_feed", nil)

---------------------------------------------------------------------------
T.suite("7.1: jornal do dia")
local html, n = Digest.build({ { title = "Chuva <forte>", feed = "Feed A", time = NOW, link = "https://exemplo.org/1" },
    { title = "Outra", feed = "Feed B", summary = "Resumo curto." } }, function(it)
    if it.title == "Outra" then return nil end
    return "Primeiro parágrafo.\n\nSegundo & último." end, NOW)
T.eq(n, 2, "as duas notícias")
T.ok(html:find("Chuva &lt;forte&gt;", 1, true) ~= nil, "título escapado")
T.ok(html:find("<p>Segundo &amp; último.</p>", 1, true) ~= nil, "parágrafos do texto guardado")
T.ok(html:find("<p>Resumo curto.</p>", 1, true) ~= nil, "sem texto guardado: o resumo")
T.ok(html:find('href="#n2"', 1, true) ~= nil, "índice com links")
local opened
local path = Panels.openDigest(plug, { items = RSS.load(dir).items }, function(p) opened = p end)
T.ok(path and opened == path, "abre no leitor")
T.ok(path and path:find("/.cache/jornal/jornal-", 1, true) ~= nil, "um arquivo por dia, dentro do cache")
writeAll(Digest.dir(dir) .. "/jornal-2000-01-01.html", "velho")
Digest.write(dir, {}, function() end, NOW)
T.eq(readAll(Digest.dir(dir) .. "/jornal-2000-01-01.html"), nil, "o jornal de outro dia sai")
-- 7.5: capa própria, fora do histórico e das estatísticas
T.ok(Digest.isJornal(path) and not Digest.isJornal("/livros/jornal-2000.html"), "reconhece o jornal do Repouso")
T.ok(Dashboard.lockCover(path) ~= nil, "a capa do jornal fica pronta para o bloqueio")
lfs.mkdir(Digest.dir(dir) .. "/jornal-2000-01-02.sdr")
writeAll(Digest.dir(dir) .. "/jornal-2000-01-02.sdr/metadata.html.lua", "return {}")
Digest.write(dir, {}, function() end, NOW)
T.eq(lfs.attributes(Digest.dir(dir) .. "/jornal-2000-01-02.sdr", "mode"), nil, "os dados do jornal velho saem")
do
    local flushed = 0
    local real = root .. "/livro.epub"
    -- 7.5: o histórico guarda o caminho "real" (sem //): sai mesmo assim
    local RH = { hist = { { file = (path:gsub("/%.cache", "//.cache")) }, { file = real } },
        _flush = function() flushed = flushed + 1 end, ensureLastFile = function() end }
    package.loaded["readhistory"] = RH
    writeAll(real, "x")
    Dashboard.setJornalPrev(real)
    local gsave = G_reader_settings.saveSetting
    local last
    G_reader_settings.saveSetting = function(_, k, v) if k == "lastfile" then last = v end end
    local st = { settings = { is_enabled = true, keep = 1 }, is_doc = true, id_curr_book = 7 }
    local jp = { ui = { document = { file = path }, statistics = st } }
    Dashboard.hideJornal(jp)
    T.ok(#RH.hist == 1 and RH.hist[1].file == real and flushed == 1, "sai do histórico de leitura (mesmo com outro caminho)")
    local saved = last
    G_reader_settings.saveSetting = gsave
    T.eq(saved, real, "o último livro volta a ser o de antes")
    T.ok(st.settings.is_enabled == false and st.settings.keep == 1 and st.id_curr_book == nil, "estatísticas desligadas só para o jornal")
    local other = { ui = { document = { file = real }, statistics = { settings = { is_enabled = true } } } }
    Dashboard.hideJornal(other)
    T.ok(#RH.hist == 1 and flushed == 1, "um livro de verdade não é tocado")
    package.loaded["readhistory"] = nil
end
plug.icsDir, plug.newsConfigured = old_dir, old_conf

---------------------------------------------------------------------------
T.suite("7.1: rascunho automático das notas")
local key = Draft.key("edit", "Pasta/Nota.md")
T.ok(key:match("^edit%-%x+$") ~= nil, "nome do rascunho sem o caminho da nota")
T.ok(Draft.key("edit", "Outra.md") ~= key, "uma por nota")
Draft.clear(key)
local fake = { input = "base", getInputText = function(self) return self.input end }
local edited, watch = Draft.watch(function() return fake end, key, "base")
fake.input = "base + mais"
edited()
T.eq(Draft.load(key), nil, "não grava a cada tecla")
S.runScheduled()
T.eq(Draft.load(key), "base + mais", "grava uns segundos depois de parar de digitar")
fake.input = "base + mais e mais"
edited(); edited(); edited()
S.runScheduled()
T.eq(watch.writes, 2, "várias teclas seguidas: uma gravação só")
fake.input = "base"
edited()
S.runScheduled()
T.eq(Draft.load(key), nil, "de volta ao texto salvo: o rascunho sai")
-- bloqueado: espera acordar
fake.input = "no bloqueio"
local asleep = true
local e2, w2 = Draft.watch(function() return fake end, key, "base", function() return asleep end)
e2()
S.runScheduled()
T.eq(Draft.load(key), nil, "dormindo: nada no disco")
asleep = false
S.runScheduled()
T.eq(Draft.load(key), "no bloqueio", "acordou: grava")
w2.stop()
Draft.clear(key)
-- rascunho esquecido some
Draft.save(key, "velho")
local mt = lfs.attributes(Draft.path(key), "modification")
T.eq(Draft.prune(mt + 29 * DAY), 0, "com menos de 30 dias, fica")
T.eq(Draft.load(key), "velho", "e abre normalmente")
T.eq(Draft.prune(mt + 31 * DAY), 0, "mais de 30 dias: a limpeza diária só anota (7.28: pode ser o relógio)")
T.eq(Draft.prune(mt + 62 * DAY), 1, "30 dias depois, apaga")
T.eq(Draft.load(key), nil, "e some")

-- barra de Markdown
local ins = {}
local dlg = { _input_widget = { charlist = { "a", "b" }, charpos = 3, leftChar = function() ins[#ins + 1] = "←" end },
    addTextToInput = function(_, s) ins[#ins + 1] = s end }
Draft.insert(dlg, Draft.TOOLBAR[1])
T.eq(table.concat(ins, ""), "****←←", "negrito: o cursor fica no meio")
ins = {}
Draft.insert(dlg, Draft.TOOLBAR[5])
T.eq(table.concat(ins, ""), "\n- [ ] ", "caixa de tarefa começa uma linha nova")
ins = {}
dlg._input_widget.charlist = { "a", "\n" }
Draft.insert(dlg, Draft.TOOLBAR[4])
T.eq(table.concat(ins, ""), "- ", "no começo da linha, sem quebra extra")

-- no editor de verdade
local VN = require("repouso_vaultnotes")
local ndir = root .. "/notas"
os.execute("mkdir -p '" .. ndir .. "'")
writeAll(ndir .. "/Diário.md", "# Diário\n")
local old_scope = VN.scope
VN.scope = function() return { dir = ndir } end
local old_changed = plug.vaultChanged
plug.vaultChanged = function() end
S.shown = {}
local d1 = Panels.noteAppend(plug, "Diário.md")
T.eq(#d1.buttons, 2, "Anotar: barra de Markdown e botões")
T.eq(d1.buttons[2][2].text, "Salvar e nova", "Salvar e nova")
T.ok(type(d1.edited_callback) == "function", "rascunho ligado")
d1.input = "primeira"
d1.buttons[2][2].callback()
T.ok(readAll(ndir .. "/Diário.md"):find("\nprimeira", 1, true) ~= nil, "gravou")
local d2 = S.shown[#S.shown]
T.ok(d2 ~= d1 and d2.input == "", "e abriu outra em branco")
d2.input = "esqueci de salvar"
d2.edited_callback()
S.runScheduled()
d2.buttons[2][1].callback() -- Fechar
local d3 = Panels.noteAppend(plug, "Diário.md")
T.eq(d3.input, "esqueci de salvar", "o texto volta ao abrir de novo")
T.ok(d3.description:find("Rascunho", 1, true) ~= nil, "com o aviso de rascunho")
d3.buttons[2][3].callback() -- Salvar
T.eq(Draft.load(Draft.key("append", "Diário.md")), nil, "salvou: o rascunho sai")
-- editar: rascunho e Descartar
local e1 = Panels.noteEdit(plug, "Diário.md")
e1.input = "# Diário\n\nmudado"
e1.edited_callback()
S.runScheduled()
e1.buttons[2][1].callback() -- Fechar
local e2b = Panels.noteEdit(plug, "Diário.md")
T.eq(e2b.input, "# Diário\n\nmudado", "editor: o rascunho volta")
local labels = {}
for _, b in ipairs(e2b.buttons[2]) do labels[#labels + 1] = b.text end
T.eq(table.concat(labels, ","), "Fechar,Excluir,Descartar,Salvar", "com Descartar")
e2b.buttons[2][3].callback() -- Descartar (7.24: pergunta antes)
S.shown[#S.shown].ok_callback(); S.runScheduled()
local e3 = S.shown[#S.shown]
T.ok(e3.input:find("mudado", 1, true) == nil, "descartar volta ao texto salvo")
T.eq(Draft.load(Draft.key("edit", "Diário.md")), nil, "e apaga o rascunho")
VN.scope = old_scope
plug.vaultChanged = old_changed

---------------------------------------------------------------------------
T.suite("7.1: pedidos condicionais")
local h = HttpClient.conditionalHeaders({ etag = '"abc"', lm = "Tue, 15 Dec 2026 10:00:00 GMT" })
T.eq(h["If-None-Match"], '"abc"', "ETag vai junto")
T.eq(h["If-Modified-Since"], "Tue, 15 Dec 2026 10:00:00 GMT", "Last-Modified vai junto")
T.eq(HttpClient.conditionalHeaders(nil), nil, "sem validadores: pedido comum")
local v = HttpClient.validatorsOf({ ETag = '"x"\r\n', ["Last-Modified"] = "ontem" })
T.eq(v.etag, '"x"', "lê o ETag (sem quebras)")
local vp = root .. "/v.meta"
HttpClient.writeValidators(vp, v)
T.eq(HttpClient.readValidators(vp).lm, "ontem", "guarda e lê")

-- feeds: 304 mantém as manchetes de antes, sem baixar de novo
local fdir = root .. "/feeds"
os.execute("mkdir -p '" .. fdir .. "'")
local sent, served = {}, 0
local xml = '<?xml version="1.0"?><rss><channel><title>F</title><item><title>Manchete</title><link>https://exemplo.org/m</link></item></channel></rss>'
local fhttp = { get = function(url, _, _, hdr)
    sent[#sent + 1] = hdr and hdr["If-None-Match"] or "-"
    if hdr and hdr["If-None-Match"] == '"v1"' then return "", nil, 304, {} end
    served = served + 1
    return xml, nil, 200, { etag = '"v1"' }
end }
local feeds = { { url = "https://exemplo.org/feed.xml", group = "G", title = "Feed" } }
RSS.fetch(fdir, feeds, fhttp, NOW)
local n2 = RSS.fetch(fdir, feeds, fhttp, NOW + 3600)
T.eq(sent[1], "-", "1ª vez: pedido comum")
T.eq(sent[2], '"v1"', "2ª vez: pergunta se mudou")
T.eq(served, 1, "não mudou: o feed não vem de novo")
T.eq(n2, 1, "conta como atualizado")
RSS.invalidate()
T.eq(RSS.load(fdir).items[1].title, "Manchete", "as manchetes continuam")
T.eq(RSS.last_unchanged, 1, "anotado: sem mudança")
-- lista apagada: pede o arquivo inteiro de novo (não confia no 304)
os.remove(RSS.cachePath(fdir)); RSS.invalidate()
RSS.fetch(fdir, feeds, fhttp, NOW + 7200)
T.eq(sent[3], "-", "sem as manchetes guardadas: pedido comum")

-- calendários
local CalendarStore = require("repouso_calendarstore")
local cdir = root .. "/cal"
local ics = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:1\r\nDTSTART:20261215T100000Z\r\nSUMMARY:Teste\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
local old_get = HttpClient.get
local csent = {}
HttpClient.get = function(_, _, _, hdr)
    csent[#csent + 1] = hdr and hdr["If-None-Match"] or "-"
    if hdr and hdr["If-None-Match"] == '"c1"' then return "", nil, 304, {} end
    return ics, nil, 200, { ETag = '"c1"' }
end
local url = "https://exemplo.org/agenda.ics"
T.eq((CalendarStore.downloadAll(cdir, { url })), 1, "1ª vez: baixou")
local file = CalendarStore.cacheFileFor(cdir, url)
local m1 = lfs.attributes(file, "modification")
local ok2, errs2 = CalendarStore.downloadAll(cdir, { url })
T.eq(ok2, 1, "2ª vez: conta como atualizado")
T.eq(#errs2, 0, "sem erro")
T.eq(csent[2], '"c1"', "perguntou se mudou")
-- 7.18: o ETag novo só vale com o calendário novo no disco
do
    local Safe = require("repouso_safe")
    local real_write, fresh = Safe.writeFile, HttpClient.get
    HttpClient.get = function() return ics, nil, 200, { ETag = '"c2"' } end
    Safe.writeFile = function() return false end
    local okw = CalendarStore.downloadAll(cdir, { url })
    Safe.writeFile, HttpClient.get = real_write, fresh
    T.eq(okw, 0, "7.18: disco cheio: não conta como atualizado")
    T.eq(HttpClient.readValidators(file .. ".meta").etag, '"c1"', "7.18: e na próxima pede o arquivo de novo")
end
T.eq(CalendarStore.describeUrl("https://ana:segredo@nuvem.exemplo/a.ics"), "nuvem.exemplo/…", "7.18: a senha do endereço não vai para o registro")
T.eq(CalendarStore.describeUrl("https://nuvem.exemplo?token=abc"), "nuvem.exemplo/…", "7.18: nem o que vem depois de ?")
T.eq(lfs.attributes(file, "modification"), m1, "não regravou o arquivo (nem reprocessa a agenda)")
HttpClient.get = old_get

---------------------------------------------------------------------------
T.suite("7.1: carimbos gravados juntos")
local st = Dashboard._store()
local flushes = 0
local real_flush = st.flush
st.flush = function(...) flushes = flushes + 1; return real_flush(...) end
Dashboard._soft_dirty, Dashboard._soft_fn = nil, nil
plug:setSoft("news_last", 1)
plug:setSoft("last_fetch", 2)
T.eq(flushes, 0, "nada no disco na hora")
T.eq(plug:getSetting("last_fetch"), 2, "mas vale na memória")
Dashboard._suspended = true
S.runScheduled()
T.eq(flushes, 0, "dormindo: espera")
Dashboard._suspended = nil
S.runScheduled()
T.eq(flushes, 1, "acordado: uma gravação só para os dois")
plug:setSoft("news_last", 3)
plug:setSetting("outra", true)
local before = flushes
Dashboard.flushSoft()
T.eq(flushes, before, "uma gravação comum leva os pendentes junto")
plug:setSetting("outra", nil)
plug:setSoft("news_last", 4)
plug:onCloseWidget()
T.eq(flushes, before + 2, "ao sair do KOReader, grava o que faltava")
st.flush = real_flush
S.runScheduled()

---------------------------------------------------------------------------
T.suite("7.1: relógio do painel")
local Screen = require("repouso_screen")
local fake_screen = setmetatable({ plugin = plug, saverOn = function() return false end }, { __index = Screen })
plug:setSetting("panel_clock_step", 15)
fake_screen:scheduleTick()
T.eq(fake_screen._step, 15, "a cada 15 min")
T.ok(fake_screen.next_wait <= 15 * 60 + 1, "espera no máximo 15 min")
plug:setSetting("panel_clock_step", nil)
fake_screen:scheduleTick()
T.eq(fake_screen._step, 1, "padrão: a cada minuto")
fake_screen.saverOn = function() return true end
fake_screen:scheduleTick()
T.eq(fake_screen._step, 5, "com a economia de bateria: 5 min")
S.runScheduled()

---------------------------------------------------------------------------
T.suite("7.1: excluir nota sincronizada pelo navegador do cofre")
local Vault = require("repouso_vault")
local vdir = root .. "/cofre"
os.execute("mkdir -p '" .. vdir .. "/Pasta'")
writeAll(vdir .. "/Pasta/Velha.md", "# Velha\n")
local man = root .. "/obsidian-sync.lua"
Vault.saveManifest(man, { key = "k", files = { ["Pasta/Velha.md"] = { sig = "x" }, ["Outra.md"] = { sig = "y" } } })
local calls = {}
local vhttp = { request = function(u, opts)
    calls[#calls + 1] = (opts.method or "GET") .. " " .. u
    if u:find("Falha", 1, true) then return nil, "HTTP 403", 403 end
    return "", nil, 204
end }
local srv = { address = "https://dav.exemplo.org/dav", folder = "/Cofre", user = "u", pass = "p" }
T.ok(Vault.remove(srv, "Pasta/Velha.md", vhttp, vdir, man), "excluiu")
T.ok(calls[1]:find("^DELETE https://dav.exemplo.org/dav/Cofre/Pasta/Velha.md") ~= nil, "DELETE no servidor, no endereço da nota")
T.eq(readAll(vdir .. "/Pasta/Velha.md"), nil, "a cópia no Kindle sai junto")
local m2 = Vault.loadManifest(man)
T.ok(m2.files["Pasta/Velha.md"] == nil and m2.files["Outra.md"] ~= nil, "o guardado esquece só essa nota")
writeAll(vdir .. "/Falha.md", "fica\n")
local okf, ferr = Vault.remove(srv, "Falha.md", vhttp, vdir, man)
T.ok(not okf and tostring(ferr):find("403", 1, true) ~= nil, "o servidor recusou: avisa o motivo")
T.eq(readAll(vdir .. "/Falha.md"), "fica\n", "e a cópia no Kindle fica")
T.ok(not Vault.remove(srv, "Pasta", vhttp), "pasta não se exclui por aqui")
local n404 = { request = function() return nil, "HTTP 404", 404 end }
T.ok(Vault.remove(srv, "Sumiu.md", n404), "já não estava no servidor: conta como excluída")

---------------------------------------------------------------------------
T.suite("7.1.1: registro sem gravar no disco com o Kindle bloqueado")
local Log = require("repouso_log")
local Safe = require("repouso_safe")
local ldir = root .. "/log"
os.execute("mkdir -p '" .. ldir .. "/.cache'")
local log_dir0, old_pending = Log.dir, Log.pending
Log.dir, Log.pending = ldir, {}
local lpath = ldir .. "/.cache/repouso.log"
os.remove(lpath)
Log.info("acordado")
T.ok((readAll(lpath) or ""):find("acordado", 1, true) ~= nil, "acordado: grava na hora")
local log_before = readAll(lpath)
pcall(plug.onSuspend, plug)
T.ok(Log.asleep == true, "ao bloquear o registro passa a esperar")
Log.warn("download parou: Kindle bloqueado")
T.eq(readAll(lpath), log_before, "dormindo: nada vai para o disco")
T.eq(#Log.pending, 1, "a linha espera na memória")
Log.asleep = nil
Safe.locking = true
Log.err("durante o bloqueio")
T.eq(readAll(lpath), log_before, "bloqueando: nada vai para o disco")
Safe.locking = nil
T.ok(Log.flushPending(), "acordado: grava o que esperou")
local after = readAll(lpath) or ""
T.ok(after:find("Kindle bloqueado", 1, true) and after:find("durante o bloqueio", 1, true), "as duas linhas chegaram, em ordem")
T.ok(after:find("Kindle bloqueado", 1, true) < after:find("durante o bloqueio", 1, true), "na ordem em que aconteceram")
T.eq(#Log.pending, 0, "nada mais pendente")
T.ok(not Log.flushPending(), "sem pendentes não abre o arquivo")
for i = 1, 60 do Log.asleep = true; Log.info("linha " .. i) end
T.eq(#Log.pending, 50, "a espera guarda no máximo 50 linhas")
Log.asleep = nil
pcall(plug.onResume, plug)
S.runScheduled()
T.ok(Log.asleep == nil, "ao acordar o registro volta a gravar")
Log.flushPending()
T.ok((readAll(lpath) or ""):find("linha 60", 1, true) ~= nil, "as mais recentes ficam")
T.ok((readAll(lpath) or ""):find("linha 10\n", 1, true) == nil, "as mais antigas saem")
Log.dir, Log.pending = log_dir0, old_pending
