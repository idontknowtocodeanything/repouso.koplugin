-- 4.6: notícias (RSS/Atom) com a lista de feeds do RSS Reader.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local RSS = require("repouso_rss")
local Panels = require("repouso_panels")

local function write(p, s) local f = assert(io.open(p, "w")); f:write(s); f:close() end
local now = os.time{ year = 2027, month = 3, day = 10, hour = 21, min = 0 }

T.suite("4.6: datas dos feeds")
local base = RSS.parseDate("Wed, 10 Mar 2027 12:00:00 +0000")
T.ok(base ~= nil, "RFC 822 com fuso")
T.eq(RSS.parseDate("Wed, 10 Mar 2027 09:00:00 -0300"), base, "fuso -0300")
T.eq(RSS.parseDate("Wed, 10 Mar 2027 12:00:00 GMT"), base, "GMT")
T.eq(RSS.parseDate("10 Mar 2027 07:00:00 EST"), base, "sem dia da semana, EST")
T.eq(RSS.parseDate("2027-03-10T12:00:00Z"), base, "ISO com Z")
T.eq(RSS.parseDate("2027-03-10T09:00:00.000-03:00"), base, "ISO com fração e -03:00")
T.eq(RSS.parseDate("ontem à tarde"), nil, "data estranha: nil")
T.eq(RSS.parseDate(nil), nil, "sem data")

T.suite("4.6: lê RSS e Atom")
local rss2 = [==[<?xml version="1.0"?><rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel>
<title>Revista</title><link>https://revista.exemplo/</link>
<item><title><![CDATA[Cidades & bicicletas: o que muda]]></title><link>https://revista.exemplo/a?x=1&amp;y=2</link>
<pubDate>Wed, 10 Mar 2027 18:30:00 -0300</pubDate>
<description>&lt;p&gt;Primeiro &amp;amp; segundo parágrafo.&lt;/p&gt;&lt;p&gt;Outro &#8220;trecho&#8221;.&lt;/p&gt;</description></item>
<item><title>Sem link</title><guid>https://revista.exemplo/b</guid><pubDate>Tue, 09 Mar 2027 10:00:00 +0000</pubDate></item>
<item><title></title><link>https://revista.exemplo/vazio</link></item>
</channel></rss>]==]
local items = RSS.parse(rss2)
T.eq(#items, 2, "sem os itens sem título")
T.eq(items[1].title, "Cidades & bicicletas: o que muda", "CDATA")
T.eq(items[1].link, "https://revista.exemplo/a?x=1&y=2", "link com &amp;")
T.eq(items[1].time, RSS.parseDate("Wed, 10 Mar 2027 21:30:00 +0000"), "data")
T.eq(items[1].summary, "Primeiro & segundo parágrafo.\nOutro “trecho”.", "resumo sem HTML, com entidades")
T.eq(items[2].link, "https://revista.exemplo/b", "guid como link")
local atom = [==[<feed xmlns="http://www.w3.org/2005/Atom"><title>Blog</title>
<entry><title type="html">Novo &lt;em&gt;ensaio&lt;/em&gt;</title><link rel="alternate" type="text/html" href="https://blog.exemplo/e1"/>
<link rel="self" href="https://blog.exemplo/feed/e1"/><updated>2027-03-10T15:00:00Z</updated><summary>Resumo curto</summary></entry>
<entry><title>Dois</title><link href="https://blog.exemplo/e2"/><published>2027-03-08T10:00:00-03:00</published></entry></feed>]==]
local a = RSS.parse(atom)
T.eq(#a, 2, "Atom: duas entradas")
T.eq(a[1].title, "Novo ensaio", "título com HTML escapado")
T.eq(a[1].link, "https://blog.exemplo/e1", "link alternate")
T.eq(a[2].link, "https://blog.exemplo/e2", "link simples")
T.eq(a[1].summary, "Resumo curto", "summary")
local rdf = [==[<rdf:RDF><item rdf:about="x"><title>RSS 1.0</title><link>https://r.exemplo/1</link><dc:date>2027-03-10T10:00:00Z</dc:date></item></rdf:RDF>]==]
local r1 = RSS.parse(rdf)
T.ok(r1[1] and r1[1].time == RSS.parseDate("2027-03-10T10:00:00Z"), "RSS 1.0 com dc:date")
local many = { "<rss><channel>" }
for i = 1, 40 do many[#many + 1] = "<item><title>N" .. i .. "</title></item>" end
many[#many + 1] = "</channel></rss>"
T.eq(#RSS.parse(table.concat(many)), RSS.PER_FEED, "no máximo 6 por feed")
local long = RSS.parse("<rss><item><title>L</title><description>" .. string.rep("palavra ", 300) .. "</description></item></rss>")
T.ok(#long[1].summary <= 610 and long[1].summary:sub(-3) == "…", "resumo longo cortado")
for _, junk in ipairs({ "", "<html>erro</html>", "<item><title>sem fim", "<rss><item></item></rss>", string.rep("<", 5000) }) do
    local ok, r = pcall(RSS.parse, junk)
    T.ok(ok and type(r) == "table", "XML quebrado não dá erro")
end

T.suite("4.6: lista de feeds")
local reader_dir = S.dir .. "/plugins/rssreader.koplugin"
lfs.mkdir(S.dir .. "/plugins")
lfs.mkdir(reader_dir)
write(reader_dir .. "/rssreader_local_defaults.lua", [==[
return {
    accounts = {
        ["Feed RSS"] = {
            groups = {
                { title = "Cidades", feeds = {
                    { title = "Revista", url = "https://revista.exemplo/feed" },
                    { title = "Inválido", url = "ftp://nada" },
                } },
                { title = "Ciência", feeds = { { title = "Blog", url = "https://blog.exemplo/atom" } } },
                { title = "Vazio", feeds = {} },
            },
        },
    },
}
]==])
local groups, src = RSS.groups(S.dir .. "/repouso")
T.eq(src, "rssreader", "lista do RSS Reader")
T.eq(#groups, 2, "grupos com feeds válidos")
T.eq(groups[1].title, "Cidades", "nome do grupo")
T.eq(#groups[1].feeds, 1, "URL inválida fora")
local sel = RSS.selectedFeeds(groups, { "Ciência" })
T.eq(#sel, 1, "só os grupos escolhidos")
T.eq(sel[1].group, "Ciência", "grupo no feed")
T.eq(#RSS.selectedFeeds(groups, nil), 0, "nada escolhido: nada")
-- o arquivo do RSS Reader roda sem acesso a nada (nem os.execute)
write(reader_dir .. "/rssreader_local_defaults.lua", "os.execute('touch " .. S.dir .. "/pwned'); return { accounts = {} }")
local g2 = RSS.groups(nil)
T.eq(#g2, 0, "arquivo que tenta rodar comandos: ignorado")
T.eq(lfs.attributes(S.dir .. "/pwned"), nil, "e nada foi executado")
-- feeds.txt como reserva
os.remove(reader_dir .. "/rssreader_local_defaults.lua")
local rdir = S.dir .. "/rssdir"
lfs.mkdir(rdir)
write(rdir .. "/feeds.txt", "# Cidades\nRevista | https://revista.exemplo/feed\n\nhttps://outra.exemplo/rss\n# Vazio\n# Ciência\nhttps://blog.exemplo/atom\nlixo\n")
local g3, src3 = RSS.groups(rdir)
T.eq(src3, "arquivo", "lista do feeds.txt")
T.eq(#g3, 2, "dois grupos com feeds")
T.eq(g3[1].feeds[1].title, "Revista", "título | URL")
T.eq(g3[1].feeds[2].title, "outra.exemplo", "só a URL: nome do site")

T.suite("4.6: baixa e guarda")
local responses = {
    ["https://revista.exemplo/feed"] = rss2,
    ["https://blog.exemplo/atom"] = atom,
}
local fail = {}
local http = { get = function(url)
    if fail[url] then return nil, "HTTP 500" end
    return responses[url], responses[url] and nil or "HTTP 404"
end }
local feeds = RSS.selectedFeeds(g3, { "Cidades", "Ciência" })
local n, errs = RSS.fetch(rdir, feeds, http, now)
T.eq(n, 2, "dois feeds baixados")
T.eq(#errs, 1, "um com erro")
T.ok(errs[1]:find("outra.exemplo", 1, true) and errs[1]:find("404", 1, true), "erro diz qual feed")
local data = RSS.load(rdir)
T.eq(data.fetched_at, now, "hora do download")
T.eq(#data.items, 4, "manchetes juntas")
T.eq(data.items[1].title, "Cidades & bicicletas: o que muda", "mais nova primeiro")
T.eq(data.items[1].group, "Cidades", "grupo guardado")
T.eq(data.items[1].summary, "Primeiro & segundo parágrafo.\nOutro “trecho”.", "resumo com quebra de linha guardado")
-- um feed que falha depois guarda as manchetes antigas
fail["https://blog.exemplo/atom"] = true
RSS.fetch(rdir, feeds, http, now + 3600)
local d2 = RSS.load(rdir)
local blog = 0
for _, it in ipairs(d2.items) do if it.feed == "blog.exemplo" then blog = blog + 1 end end
T.eq(blog, 2, "feed fora do ar: mantém as manchetes de antes")
-- ida e volta do arquivo com tabulações e quebras
local rt = RSS.deserialize(RSS.serialize({ fetched_at = 5, items = { { group = "G\t1", feed = "F", time = 7, title = "T\\x", summary = "a\nb", link = "https://x" } } }))
T.ok(rt.items[1].group == "G 1" and rt.items[1].title == "T\\x" and rt.items[1].summary == "a\nb", "serialização segura")
T.eq(RSS.deserialize("lixo"), nil, "arquivo estranho: nil")
T.eq(RSS.ago(now - 120, now), "há 2 min", "há minutos")
T.eq(RSS.ago(now - 3 * 3600, now), "há 3 h", "há horas")
T.eq(RSS.ago(now - 30 * 3600, now), "ontem", "ontem")

T.suite("4.6: janelas de notícias")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", rdir)
S.shown = {}
local pop = Panels.showNews(plug)
local function texts()
    local all = {}
    for _, tb in ipairs(S.textboxes) do all[#all + 1] = tostring(tb.text) end
    return table.concat(all, "\n")
end
T.ok(pop and pop.title == "Notícias", "abre a janela")
S.textboxes = {}
Panels.showNews(plug)
T.ok(texts():find("Escolha em Grupos", 1, true), "sem grupos escolhidos: explica")
plug:setSetting("news_groups", { "Ciência" })
S.textboxes = {}
pop = Panels.showNews(plug)
T.ok(not texts():find("Cidades & bicicletas", 1, true), "só o grupo escolhido")
T.ok(texts():find("Novo ensaio", 1, true), "manchete do grupo")
-- toque abre o detalhe
local tapped
for _, p in ipairs(pop.pages) do
    for _, wd in ipairs(p) do if wd.tap_callback and not tapped then tapped = wd end end
end
T.ok(tapped ~= nil, "manchete tocável")
S.shown = {}
tapped.tap_callback()
local det = S.shown[#S.shown]
T.ok(det and det.title == "Notícia", "detalhe da notícia")
local names = {}
for _, b in ipairs(require("repouso_popup").flatButtons(det.buttons)) do names[#names + 1] = b.text end
T.ok(not table.concat(names, ","):find("Ler artigo", 1, true), "sem RSS Reader: sem Ler artigo")
-- 4.8.7: leitura só na janela, mesmo com o RSS Reader instalado
local opened
package.loaded["rssreader_external_api"] = { isAvailable = function() return true end,
    openSanitized = function(url, title) opened = url .. "|" .. title end }
local det2 = Panels.showNewsItem(plug, { title = "Novo ensaio", link = "https://blog.exemplo/e1", feed = "Blog", group = "Ciência", time = now })
local names2 = {}
for _, b in ipairs(require("repouso_popup").flatButtons(det2.buttons)) do names2[#names2 + 1] = b.text end
T.ok(not table.concat(names2, ","):find("Ler artigo", 1, true), "com RSS Reader: sem Ler artigo (só a janela)")
T.ok(opened == nil, "não abre fora da janela")
package.loaded["rssreader_external_api"] = nil
-- grupos: toque liga e desliga
local gp = Panels.showNewsGroups(plug)
local rows = {}
for _, p in ipairs(gp.pages) do for _, wd in ipairs(p) do if wd.tap_callback then rows[#rows + 1] = wd end end end
T.eq(#rows, 2, "um item por grupo")
rows[1].tap_callback()
local chosen = plug:getSetting("news_groups")
T.eq(#chosen, 2, "liga Cidades")
rows[2].tap_callback()
chosen = plug:getSetting("news_groups")
T.eq(#chosen, 1, "desliga Ciência")
T.eq(chosen[1], "Cidades", "fica Cidades")

T.suite("4.6: atualização das notícias")
plug:setSetting("news_last", nil)
T.ok(plug:newsStale(now), "nunca baixou: desatualizado")
plug:setSetting("news_last", now - 3600)
T.ok(not plug:newsStale(now), "baixou há 1 h: espera")
plug:setSetting("news_last", now - 4 * 3600)
T.ok(plug:newsStale(now), "há 4 h: baixa de novo")
local real_fetch = RSS.fetch
local fetched = 0
RSS.fetch = function() fetched = fetched + 1; return 1, {} end
plug:setSetting("news_last", os.time())
plug:download(true, true, false, nil)
T.eq(fetched, 0, "automático com notícias recentes: não baixa")
plug:download(false, true, false, nil)
T.eq(fetched, 1, "atualizar do usuário: baixa")
plug:setSetting("news_groups", nil)
plug:download(false, true, false, nil, true)
T.eq(fetched, 1, "sem grupos: nunca baixa")
RSS.fetch = real_fetch

T.suite("4.6: em segundo plano, um feed por vez")
local queue = {}
local got
RSS.fetch(rdir, feeds, http, now, function(fn) queue[#queue + 1] = fn end, function(n2, e2) got = { n2, #e2 } end)
T.eq(#queue, 1, "nada baixado antes do primeiro passo")
local steps = 0
while #queue > 0 do table.remove(queue, 1)(); steps = steps + 1 end
T.eq(steps, #feeds + 1, "um passo por feed, mais o fim")
T.ok(got and got[1] >= 1, "resultado no fim")
-- pelo plugin: usa o agendador do KOReader e registra no log
local H = require("repouso_http")
local real_get = H.get
local gets = 0
H.get = function(url, ...) gets = gets + 1; return http.get(url, ...) end
plug:setSetting("news_groups", { "Cidades", "Ciência" })
plug:setSetting("news_last", nil)
Main._news_running = nil
plug:download(true, false, false, nil, true)
T.eq(gets, 0, "não baixa na hora")
T.ok(Main._news_running, "marcado como em andamento")
plug:download(true, false, false, nil, true)
for _ = 1, 10 do S.runScheduled() end
T.eq(gets, #feeds, "baixa todos aos poucos, uma vez só")
T.eq(Main._news_running, nil, "terminou")
H.get = real_get
