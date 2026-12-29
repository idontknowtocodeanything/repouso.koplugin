-- 7.31: security and privacy (no network)
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Http, CalDav, Vault = require("repouso_http"), require("repouso_caldav"), require("repouso_vault")
local Mindwtr, Ics = require("repouso_mindwtr"), require("repouso_icsparser")

local function quick(what, fn)
    local t0 = os.clock()
    fn()
    local secs = os.clock() - t0
    T.ok(secs < 1, what .. ": " .. string.format("%.2f s", secs))
end

T.suite("7.31: dados de fora não travam a tela")
do
    local ev = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART:20270310T100000Z\nSUMMARY:%s\nEND:VEVENT\nEND:VCALENDAR\n"
    quick("evento com 100 mil espaços", function() Ics.parse((ev:format("a" .. (" "):rep(100000) .. "b"))) end)
    local e = Ics.parse((ev:format("a  b \\n \\n c\\nd")))
    e = e.events or e
    T.eq(e[1] and e[1].summary, "a  b c d", "o título continua igual")
    local open = ("<d:response><d:href>"):rep(40000)
    quick("cofre: 40 mil respostas abertas", function() T.eq(#Vault.parsePropfind(open), 0) end)
    quick("Mindwtr: 40 mil respostas abertas", function() Mindwtr.parsePropfind(open, "https://a.exemplo/") end)
    quick("CalDAV: 40 mil trechos abertos", function() T.eq(CalDav.mergeMultistatus(("<c:calendar-data>"):rep(40000)), nil) end)
    local two = Vault.parsePropfind("<d:response><d:href>/a.md</d:href></d:response>\n<response><href>/b/</href></response><response>")
    T.ok(#two == 2 and two[1].path == "a.md" and two[2].dir, "as respostas inteiras continuam lidas")
end

T.suite("7.31: CalDAV não manda às claras a senha de um servidor https")
do
    local function sent(url, address)
        local seen
        CalDav.fetch(url, { address = address, username = "ana", password = "SENHA" }, 0, 1, { request = function(u, o)
            seen = o.headers.Authorization and u or seen
            return nil, "HTTP 401", 401
        end })
        return seen
    end
    T.eq(sent("caldav+http://nuvem.exemplo/cal", "https://nuvem.exemplo/dav"), "https://nuvem.exemplo/cal", "vai por https")
    T.eq(sent("caldav+http://casa.exemplo/cal", "http://casa.exemplo/dav"), "http://casa.exemplo/cal", "cadastrado sem https: igual")
end

T.suite("7.31: nomes vindos do servidor")
do
    local e = Vault.parsePropfind("<response><href>/main.lua%00.md</href></response>")[1]
    T.ok(e and e.path:find("%z"), "o servidor consegue mandar um \\0")
    T.eq(Vault.wanted(e.path), false, "e ele é recusado")
    for _, p in ipairs({ "../a.md", "x/../../a.md", ".a/b.md", "a\nb.md" }) do T.eq(Vault.wanted(p), false, "recusa " .. p) end
    T.eq(Vault.wanted("Diário/Nota de hoje.md"), true, "uma nota comum entra")
end

T.suite("7.31: a figura da notícia para no limite")
do
    local real, max = Http.request, nil
    Http.request = function(_, o) max = o.max_body; return nil, Http.TOO_BIG end -- luacheck: ignore
    require("repouso_panels").fetchFigure("https://site.exemplo/a.jpg", 100, 100)
    Http.request = real -- luacheck: ignore
    T.eq(max, require("repouso_rss").MAX_FIGURE_BYTES, "o download não passa dele")
end

T.suite("7.31: Exportar não leva a senha dos calendários")
do
    local dir, urls = plug:getSetting("ics_dir"), plug:getSetting("ics_urls")
    plug:setSetting("ics_dir", TESTDIR)
    local full = "https://ana:SENHA@nuvem.exemplo/a.ics"
    plug:setSetting("ics_urls", { full, "https://outro.exemplo/b.ics" })
    plug:exportSettings()
    local f = io.open(plug:exportPath()); local text = f:read("*a"); f:close()
    T.ok(not text:find("SENHA", 1, true) and text:find("https://nuvem.exemplo/a.ics", 1, true), "vai só o endereço")
    T.eq(plug:getSetting("ics_urls")[1], full, "exportar não muda o ajuste")
    plug:importSettings(text)
    T.eq(plug:getSetting("ics_urls")[1], full, "importar aqui não perde a senha")
    T.eq(plug:getSetting("ics_urls")[2], "https://outro.exemplo/b.ics", "o outro continua")
    os.remove(plug:exportPath())
    plug:setSetting("ics_urls", urls); plug:setSetting("ics_dir", dir)
end

T.suite("7.31: um feed da internet não abre endereços da rede de casa")
do
    local RSS = require("repouso_rss")
    local dir, lookup = TESTDIR .. "/feeds-seg", Http.lookup
    os.execute("mkdir -p '" .. dir .. "/.cache'")
    local f = io.open(dir .. "/feeds.txt", "w")
    f:write("# G\nPúblico | https://jornal.exemplo/rss\nCasa | http://nas.exemplo:8080/rss\nNúmero | http://192.0.2.9/rss\n"
        .. "Roteador | http://192.168.1.5/rss\n"); f:close()
    Http.lookup = function(h) return h == "nas.exemplo" and { "192.168.1.9" } or { "93.184.216.34" } end -- luacheck: ignore
    local function peerOf(feed)
        local peer
        RSS.fullText(dir, { group = "G", feed = feed, link = "https://qualquer.exemplo/x", key = "k" }, { get = function(...)
            peer = select(6, ...)
            return nil, "HTTP 404"
        end })
        return peer
    end
    local pub, home, router = peerOf("Público"), peerOf("Casa"), peerOf("Roteador")
    for _, ip in ipairs({ "192.168.1.1", "10.0.0.1", "127.0.0.1", "169.254.1.1", "::1", "fe80::1" }) do
        T.eq(pub(ip), false, "feed público: recusa " .. ip)
        T.ok(home(ip) and router(ip), "feed de casa: como antes")
    end
    T.ok(pub("93.184.216.34"), "feed público: site público abre")
    T.eq(peerOf("Sumiu")("10.0.0.1"), false, "feed que saiu da lista: recusa")
    -- the feed itself: from the internet sent home, refuses; from home, follows
    local first
    RSS.fetch(dir, { { group = "G", title = "Público", url = "https://jornal.exemplo/rss" } }, { get = function(...)
        first = select(6, ...)
        return nil, "HTTP 404"
    end })
    T.ok(first("93.184.216.34") and not first("192.168.1.1"), "feed redirecionado para a rede de casa: recusa")
    RSS.fetch(dir, { { group = "G", title = "Casa", url = "http://nas.exemplo:8080/rss" } }, { get = function(...)
        first = select(6, ...)
        return nil, "HTTP 404"
    end })
    T.ok(first("192.168.1.9") and first("192.168.1.9"), "feed de casa: segue")
    Http.lookup = lookup -- luacheck: ignore
    os.execute("rm -rf '" .. dir .. "'")
end

T.suite("7.31: nota com milhares de [ seguidos")
do
    local Md, VN = require("repouso_markdown"), require("repouso_vaultnotes")
    for name, text in pairs({ abertos = ("["):rep(20000), duplos = ("![["):rep(7000), espacos = ("[ a "):rep(5000),
        ["fecho no fim"] = ("["):rep(20000) .. "a]]" }) do
        quick("leitura, " .. name, function() Md.blocks(text) end)
        quick("nota, " .. name, function() VN.blocks(text) end)
        quick("índice, " .. name, function() require("repouso_vaultindex").parse(text) end)
    end
    local far = ("palavra "):rep(300)
    T.eq(Md.inline("[a " .. far .. "[[Nota|apelido]] e [site](http://a.exemplo) [[B]] [fim"),
        "[a " .. far .. "apelido e site B [fim", "um [ solto longe não muda o resto")
    T.eq(VN.plain("[" .. far .. "[[Nota|x]] [[B]]"), "[" .. far .. "x B", "nem na nota do Kindle")
    T.eq(#require("repouso_vaultnav").links("[" .. far .. "[[A]] [[B|b]]"), 2, "as ligações continuam achadas")
end
