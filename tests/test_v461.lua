-- 4.6.1: estabilidade fora do livro, tela de emergência com o livro e
-- texto completo das notícias (só na hora de abrir).
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local RSS = require("repouso_rss")
local Panels = require("repouso_panels")
local V = require("repouso_view")

local dir = S.dir .. "/v461"; lfs.mkdir(dir)

T.suite("4.6.1: texto completo das notícias")
local long = string.rep("Um parágrafo longo o bastante para contar como texto de artigo. ", 40)
local feed = [==[<rss><channel><title>X</title>
<item><title>Completa</title><link>https://n.exemplo/1</link><pubDate>Wed, 10 Mar 2027 12:00:00 +0000</pubDate>
<description>Resumo curto.</description><content:encoded><![CDATA[<p>]==] .. long .. [==[</p>]]></content:encoded></item>
<item><title>Curta</title><link>https://n.exemplo/2</link><pubDate>Wed, 10 Mar 2027 11:00:00 +0000</pubDate>
<description>Só o resumo.</description></item>
</channel></rss>]==]
local page = "<html><body><nav><p>" .. string.rep("menu ", 30) .. "</p></nav><article><h2>Título</h2><p>"
    .. long .. "</p><img src=x><p>Segundo parágrafo com texto suficiente para ser guardado aqui.</p></article><footer><p>"
    .. string.rep("rodapé ", 30) .. "</p></footer></body></html>"
local gets = {}
local http = { get = function(url)
    gets[#gets + 1] = url
    if url == "https://f.exemplo/rss" then return feed end
    if url == "https://n.exemplo/2" then return page end
    return nil, "HTTP 404"
end }
local n = RSS.fetch(dir, { { group = "G", title = "F", url = "https://f.exemplo/rss" } }, http, os.time())
T.eq(n, 1, "feed baixado")
T.eq(#gets, 1, "atualizar baixa só o feed (nenhuma página de notícia)")
local data = RSS.load(dir)
local full_it, short_it
for _, it in ipairs(data.items) do
    if it.title == "Completa" then full_it = it else short_it = it end
end
T.eq(full_it.body, nil, "o texto não fica na lista em memória")
local b1 = RSS.loadBody(dir, full_it)
T.ok(b1 and #b1 >= RSS.FULL_ENOUGH, "texto completo do feed guardado em disco")
local t1, f1 = RSS.fullText(dir, full_it, http)
T.ok(f1 and t1 == b1 and #gets == 1, "notícia completa abre sem baixar nada")
local t2, f2 = RSS.fullText(dir, short_it, http)
T.ok(f2, "notícia curta: baixa a página dela")
T.ok(t2:find("Segundo parágrafo", 1, true) and not t2:find("menu menu", 1, true) and not t2:find("rodapé", 1, true),
    "só o artigo, sem menu e rodapé")
T.eq(RSS.loadBody(dir, short_it), t2, "e guarda para a próxima vez")
gets = {}
local t3 = RSS.fullText(dir, short_it, http)
T.ok(t3 == t2 and #gets == 0, "segunda vez: do disco")
local off = { title = "Sem rede", link = "https://n.exemplo/3", summary = "Resumo.", key = RSS.key("x3") }
local t4, f4 = RSS.fullText(dir, off, http)
T.ok(t4 == "Resumo." and f4 == false, "página fora do ar: fica o resumo")
gets = {}
RSS.fullText(dir, off, http)
T.eq(#gets, 0, "não insiste na mesma notícia")

T.suite("4.6.1: páginas mal formadas não travam")
local bad = "<html><body>" .. string.rep("<p>sem fechar " .. string.rep("x", 30) .. " <img><div>", 6000) .. "</body></html>"
local t0 = os.clock()
local okb = pcall(RSS.extractArticle, bad)
T.ok(okb and os.clock() - t0 < 2, "página com milhares de tags abertas: rápido")
T.eq(RSS.extractArticle("<html><p>curto</p></html>"), nil, "sem artigo: nil")
T.eq(RSS.extractArticle(nil), nil, "nada: nil")
-- 7.18: aberturas sem fechamento: uma passada só (antes, minutos com 300 KB)
do
    local n, t0 = 60000, os.clock()
    for _, piece in ipairs({ "<", "<script", "<![CDATA[", "<style" }) do RSS.plain(piece:rep(n / #piece)) end
    for _, piece in ipairs({ "<!--", "<script ", "<nav>", "<figure>", "<img ", "<article>", "<main>", "<body" }) do
        RSS.extractArticle(piece:rep(n / #piece))
    end
    for _, piece in ipairs({ "<title>", "<link ", "<content>" }) do
        RSS.parse("<entry><title>x</title>" .. piece:rep(n / #piece) .. "</entry>")
    end
    T.ok(os.clock() - t0 < 2, "7.18: HTML malformado não trava: " .. string.format("%.2f s", os.clock() - t0))
    T.eq(RSS.plain("a<script>x</script>b<!%c <i>d</i> <b"), "a b d <b", "7.18: abertura sem fim fica como texto")
end

T.suite("4.6.1: janela da notícia")
local c = V.palette(false)
local plugin = { settings = {}, getSetting = function(self, k) return self.settings[k] end,
    isDarkRender = function() return false end, icsDir = function() return dir end }
local items = Panels.newsItemContent(400, c, full_it, os.time(), b1, true)
T.ok(#items > 4, "texto completo em vários blocos")
local p1 = Panels.showNewsText(plugin, short_it, "Resumo.", false)
local names = {}
for _, b in ipairs(require("repouso_popup").allActions(p1.buttons)) do names[#names + 1] = b.text end
T.ok(("," .. table.concat(names, ",") .. ","):find(",Texto completo,", 1, true), "só o resumo: Texto completo (7.3: no Mais…)")
local p2 = Panels.showNewsText(plugin, full_it, b1, true)
names = {}
for _, b in ipairs(require("repouso_popup").allActions(p2.buttons)) do names[#names + 1] = b.text end
T.ok(not ("," .. table.concat(names, ",") .. ","):find(",Texto completo,", 1, true), "texto completo: sem o botão")

T.suite("4.6.1: tela de emergência com o livro")
local bb = require("ffi/blitbuffer").new(120, 180)
local v1 = V.buildMinimal(os.time(), 80, { title = "Livro A", author = "Autora A", cover = bb })
T.ok(v1 and v1.repouso_hits, "com capa e título")
local v2 = V.buildMinimal(os.time(), 80, { title = "Só título" })
T.ok(v2 ~= nil, "só título")
local v3 = V.buildMinimal(os.time(), nil, { cover = {} })
T.ok(v3 ~= nil, "capa estranha não derruba")
T.ok(V.buildMinimal(os.time(), 50) ~= nil, "sem livro, como antes")
local v4 = V.buildMinimal(os.time(), 80, { title = "Livro A", author = "Autora A", cover = bb, cover_owned = true })
T.ok(pcall(v4.paintTo, v4, {}, 0, 0), "emergência com capa própria pinta sem erro")

T.suite("4.6.1: modo seguro desligado na versão nova")
local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
S.runScheduled()
d:setSetting("safe_checked_version", nil)
d:setSetting("safe_screensaver", "montando")
T.eq(Dashboard.resetSafeModeOnUpdate(), true, "ligado sozinho: desliga uma vez")
T.eq(d:getSetting("safe_screensaver"), nil, "modo seguro desligado")
d:setSetting("safe_screensaver", "montando")
T.eq(Dashboard.resetSafeModeOnUpdate(), false, "mesma versão: não mexe de novo")
d:setSetting("safe_checked_version", nil)
d:setSetting("safe_screensaver", "manual")
Dashboard.resetSafeModeOnUpdate()
T.eq(d:getSetting("safe_screensaver"), "manual", "ligado à mão: fica")
d:setSetting("safe_screensaver", nil)

T.suite("4.6.1: ícone das ações rápidas")
local f = assert(io.open("icons/repouso.svg")); local svg = f:read("*a"); f:close()
T.ok(svg:find("<rect", 1, true) and svg:find("<circle", 1, true) and not svg:find("moon", 1, true),
    "o leitor (não a lua, que confunde com o modo escuro)")

os.execute("rm -rf '" .. dir .. "'")

T.suite("4.6.2: erro ao desenhar o painel não fecha o KOReader")
local DashboardScreen = require("repouso_screen")
local d2 = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
S.runScheduled()
local scr = DashboardScreen:new{ plugin = d2, static = true }
scr[1] = { paintTo = function() error("pintura quebrada") end, getSize = function() return { w = 10, h = 10 } end, free = function() end }
local target = require("ffi/blitbuffer").new(600, 800)
local okp = pcall(scr.paintTo, scr, target, 0, 0)
T.ok(okp, "erro de pintura vira mensagem na tela")
T.ok(tostring(Dashboard.diag.last_error):find("pintura quebrada", 1, true), "erro guardado no diagnóstico")
d2:showStandby("teste")
T.ok(d2.standby_screen ~= nil, "painel abre com a origem anotada")

T.suite("4.6.3: grupos medidos antes de receber filhos")
local okc = pcall(function()
    local st = { today_secs = 1200, today_pages = 17, avg_daily_secs = 780, streak = 2, week_days = {} }
    local cards = V.readingCards({ stats = st, now = os.time(), daily_goal_min = 30 }, 560)
    if cards then cards:paintTo({}, 0, 0) end
end)
T.ok(okc, "cartões de leitura pintam (unidade incluída antes da medida)")

T.suite("4.7: rede de segurança das medidas")
local HG = require("ui/widget/horizontalgroup")
local TW = require("ui/widget/textwidget")
local f20 = require("ui/font"):getFace("x", 20)
local grp = HG:new{ align = "center", TW:new{ text = "a", face = f20 } }
grp:getSize()
grp[#grp + 1] = TW:new{ text = "b", face = f20 } -- incluído depois da medida
T.ok(not pcall(grp.paintTo, grp, {}, 0, 0), "sem a rede: a pintura quebraria (como no Kindle)")
V.relayout({ { grp } })
while #S.late_inserts > 0 and S.late_inserts[#S.late_inserts]:find("test_v461", 1, true) do table.remove(S.late_inserts) end -- de propósito
T.ok(pcall(grp.paintTo, grp, {}, 0, 0), "com a rede: mede de novo e pinta")
