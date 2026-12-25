-- 7.26: recipes: read the page, save on the Kindle and the inbox on Koofr
-- (simulated server and sites; made-up pages, names and passwords).
local T = require("testlib")
require("stubs")
package.loaded["json"] = require("json_mini")
local HAS_SOCKET = pcall(require, "socket") and pcall(require, "ltn12")
if not HAS_SOCKET then -- GitHub has no LuaSocket: the minimum for the simulated server
    package.loaded.socket = { tcp = function() return nil end }
    package.loaded.ltn12 = {
        sink = { table = function(to) return function(c) if c then to[#to + 1] = c end return 1 end end },
        source = { string = function(s) return function() local r = s; s = nil; return r end end },
    }
end
local lfs = require("lfs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Parse, Recipes, Inbox = require("repouso_recipe_parse"), require("repouso_recipes"), require("repouso_recipe_inbox")
local Http, Mindwtr, I18n = require("repouso_http"), require("repouso_mindwtr"), require("repouso_i18n")
local Bg, UIManager = require("repouso_bg"), require("ui/uimanager")

local function ld(json) return '<script type="application/ld+json">' .. json .. "</script>" end
local function page(body, head) return "<!DOCTYPE html><html><head>" .. (head or "") .. "</head><body>" .. body .. "</body></html>" end
local function names(groups)
    local out = {}
    for _, g in ipairs(groups) do out[#out + 1] = (g.group or "-") .. "=" .. table.concat(g.items, "/") end
    return table.concat(out, " ; ")
end

-- =============================================================== the page
T.suite("7.26: TudoGostoso: grupos, entidades duas vezes, tempos")
local TG = "https://www.tudogostoso.com.br/receita/99-bolo-inventado.html"
local function tgItem(s) return '<li class="recipe-ingredients-item"><img src="x"><span class="recipe-ingredients-item-label">' .. s .. "</span></li>" end
local function tgPage(second)
    return page('<h3 class="recipe-ingredients-subtitle">Massa</h3>' .. tgItem("2 ovos") .. tgItem("1 x&iacute;cara de a&ccedil;&uacute;car")
        .. '<h3 class="recipe-ingredients-subtitle">Cobertura</h3>' .. tgItem(second or "3 colheres de cacau"), ld([[
{"@context":"https://schema.org","@type":"ItemList","itemListElement":[]}]]) .. ld([[
{"@context":"https://schema.org","@type":"Recipe","name":"Bolo inventado","prepTime":"PT10M","cookTime":"PT40M","totalTime":"PT30M",
"recipeYield":"12 porções","recipeIngredient":["2 ovos","1 xícara de açúcar","3 colheres de cacau"],"recipeInstructions":[
{"@type":"HowToStep","name":"Massa","text":"Bata os ovos com o a&amp;ccedil;&amp;uacute;car."},
{"@type":"HowToStep","text":"Asse a 180&amp;deg;C&amp;nbsp;por 40 min."},
{"@type":"HowToStep","name":"Cobertura","text":"Misture tudo."}]}]]))
end
local r = Parse.page(tgPage(), TG)
T.eq(r.title, "Bolo inventado", "nome")
T.eq(names(r.ingredients), "Massa=2 ovos/1 xícara de açúcar ; Cobertura=3 colheres de cacau", "ingredientes por grupo")
T.eq(names(r.steps), "Massa=Bata os ovos com o açúcar./Asse a 180°C por 40 min. ; Cobertura=Misture tudo.", "passos por grupo")
T.ok(r.yield == "12 porções" and r.site == "TudoGostoso" and r.time_min == 50, "um total menor que o forno está errado: soma")
T.eq(names(Parse.page(tgPage("outra coisa"), TG).ingredients), "-=2 ovos/1 xícara de açúcar/3 colheres de cacau",
    "o HTML não bate com a receita: sem grupos, sem inventar")

T.suite("7.26: Panelinha: o texto um nível abaixo, tempo e rendimento no HTML")
local PL = "https://panelinha.com.br/receita/sopa-inventada"
local plHead = ld([[{"@type":"Recipe","name":"Sopa inventada","recipeIngredient":["⅓ de xícara de lentilha","1½ colher de azeite"],
"recipeInstructions":[{"@type":"HowToStep","position":1,"itemListElement":{"@type":"HowToDirection","text":"Lave."}},
{"@type":"HowToStep","position":2,"itemListElement":[{"@type":"HowToDirection","text":"Refogue."},{"@type":"HowToTip","text":"Mexa."}]}]}]])
r = Parse.page(page('<main data-item-p-yield="Até 4 porções" data-item-p-total-time=\'Até 1h30\'>', plHead), PL)
T.eq(names(r.steps), "-=Lave./Refogue. Mexa.", "passos")
T.eq(names(r.ingredients), "-=⅓ de xícara de lentilha/1½ colher de azeite", "frações")
T.ok(r.yield == "Até 4 porções" and r.time_min == 90 and r.site == "Panelinha", "tempo e rendimento")
r = Parse.page(page("<main data-item-p-total-time=Rapidinho data-item-p-yield=>", plHead), PL)
T.ok(r and r.time_min == nil and r.yield == nil, "sem minutos: não inventa")

T.suite("7.26: outros sites com JSON-LD")
local G = "https://cozinha.exemplo.com/r/1"
r = Parse.page(page("", ld([[<!-- {"@graph":[{"@type":"WebPage"},{"@type":["Thing","Recipe"],"name":"Torta","totalTime":"P0DT1H5M","recipeYield":["6","6 fatias"],
"recipeIngredient":["Para a massa:","- 1 xícara de farinha","Recheio:","2 ovos"],"recipeInstructions":[
{"@type":"HowToSection","name":"Modo de preparo","itemListElement":[{"@type":"HowToStep","text":"Passo 1: Abra
a massa."}]},{"@type":"HowToSection","name":"Recheio","itemListElement":[{"@type":"HowToStep","name":"Bata os ovos."}]}]}]} -->]])), G)
T.eq(names(r.ingredients), "Para a massa=1 xícara de farinha ; Recheio=2 ovos", "grupos escritos na lista")
T.eq(names(r.steps), "-=Abra a massa. ; Recheio=Bata os ovos.", "seções, numeração e quebra de linha no JSON")
T.ok(r.time_min == 65 and r.yield == "6 fatias" and r.site == "cozinha.exemplo.com", "tempo e rendimento")
local function steps(v)
    return names(Parse.page(page("", ld('{"@type":"Recipe","name":"X","totalTime":"PT0M","recipeInstructions":' .. v .. "}")), G).steps)
end
T.eq(steps('"<p>Bata.</p><p>Asse.</p>"'), "-=Bata./Asse.", "um bloco de HTML")
T.eq(steps('"<ol><li>Bata.</li><li>Asse.</li></ol>"'), "-=Bata./Asse.", "uma lista em HTML")
T.eq(steps('"1. Bata 2 ovos. 2. Asse. 3. Sirva."'), "-=Bata 2 ovos./Asse./Sirva.", "numerado numa linha só")
T.eq(steps('["Bata.","","Asse."]'), "-=Bata./Asse.", "lista de textos")
for v, want in pairs({ PT1H30M = 90, PT90M = 90, P1D = 1440, PT0M = false, ["2 horas"] = 120, ["1 hora e 20 minutos"] = 80,
    ["Até 40 min"] = 40, ["1h"] = 60, ["Pá-Pum"] = false, P900D = false, [""] = false }) do
    T.eq(Parse.minutes(v) or false, want, "tempo: " .. v)
end
local latin = page("", ld('{"@type":"Recipe","name":"P\227o","recipeIngredient":["a\231\250car"]}'))
T.ok(Parse.page(latin, G).title == "Pão" and names(Parse.page(latin, G).ingredients) == "-=açúcar", "página antiga em Latin-1")

T.suite("7.26: páginas hostis")
r = Parse.page(page("", ld([[{"@type":"Recipe","name":"<b>Oi</b><script>alert(1)<\/script>","recipeIngredient":["&lt;img src=x onerror=y&gt;sal","a\u200bb\u202ec"],
"recipeInstructions":"&amp;lt;SCRIPT&amp;gt;roubar()&amp;lt;/SCRIPT&amp;gt;Mexa."}]])), G)
T.ok(r.title == "Oi" and names(r.ingredients):find("^%-=sal/a") and names(r.steps) == "-=Mexa.", "só texto puro: " .. names(r.steps))
T.ok(not Parse.markdown(r):find("[<>]"), "nada de HTML no arquivo")
local function bad(name, html)
    local t = os.clock()
    local ok, x = pcall(Parse.page, html, G)
    local secs = os.clock() - t
    T.ok(ok and secs < 3, string.format("%s: sem erro e sem travar (%.2f s)", name, secs))
    return x
end
local big = 1400 * 1024
bad("vazia", ""); bad("nil", nil); bad("bytes soltos", ("\255\0\128<"):rep(5000))
bad("<script sem fim", ("<script"):rep(big / 7)); bad("<script> sem fechar", ("<script>"):rep(big / 8))
bad("< sem fim", ("<"):rep(big)); bad("&amp; sem fim", ld('{"@type":"Recipe","name":"' .. ("&amp;"):rep(50000) .. '","recipeIngredient":["x"]}'))
T.eq(bad("JSON fundo demais", page("", ld(("["):rep(200000)))), nil, "nem chega ao leitor de JSON")
T.ok(Parse.tooDeep(("["):rep(41)) and not Parse.tooDeep('{"a":"' .. ("["):rep(99) .. '\\"["}'), "só conta fora das aspas")
bad("JSON quebrado", page("", ld('{"@type":"Recipe","name":') .. ld("nada") .. ld("")))
bad("tipos trocados", page("", ld('{"@type":"Recipe","name":{"a":[1]},"recipeYield":{"x":{}},"totalTime":[1],"recipeIngredient":{"a":1},"recipeInstructions":[1,[[[]]],{"text":{}},{"item":3},null]}')))
bad("classes repetidas", page(("recipe-ingredients-subtitle"):rep(50000), ld('{"@type":"Recipe","name":"X","recipeIngredient":["a"]}')))
local many = {}
for i = 1, 300 do many[i] = '"' .. ("coisa "):rep(200) .. i .. '"' end
r = bad("ingredientes demais", page("", ld('{"@type":"Recipe","name":"X","recipeIngredient":[' .. table.concat(many, ",") .. "]}")))
T.ok(#r.ingredients[1].items == Parse.MAX_INGREDIENTS and #r.ingredients[1].items[1] <= Parse.MAX_ITEM, "com limite")
local long = ("Mexa bem até engrossar. "):rep(200)
r = Parse.page(page("", ld('{"@type":"Recipe","name":"X","recipeInstructions":"' .. long .. '"}')), G)
T.ok(#r.steps[1].items > 3 and table.concat(r.steps[1].items, " ") == long:sub(1, -2), "um passo enorme vira vários, sem perder texto")
local none, raw = Parse.page(page("<article><p>" .. ("Um texto comum sobre cozinha, sem receita. "):rep(30) .. "</p></article>"), G)
T.ok(none == nil and raw:find("Um texto comum", 1, true), "sem receita: devolve o texto da página")

-- =============================================================== text and addresses
T.suite("7.26: o que o celular manda")
local function link(s) local u, rest = Parse.link(s); return tostring(u) .. "|" .. rest:gsub("%s+", " ") end
T.eq(link("https://a.com/x"), "https://a.com/x| ", "só o link")
T.eq(link("Bolo de fubá - HTTPS://a.com/x?utm_source=app&id=3#topo"), "https://a.com/x?id=3|Bolo de fubá - ", "título antes, sem rastreador")
T.eq(link("Veja (https://a.com/x). Bom!"), "https://a.com/x|Veja ( Bom!", "pontuação da frase")
T.eq(link("sem link"), "nil|sem link", "sem link")
T.eq(Parse.key("http://m.Site.com/r/1/?utm_campaign=x"), Parse.key("https://www.site.com/r/1"), "celular e computador: a mesma")
T.ok(Parse.key("https://site.com/r?id=1") ~= Parse.key("https://site.com/r?id=2"), "o que vale no endereço fica")
T.eq(Parse.slugTitle("https://a.com/receita/23-bolo-de-fuba.html"), "Bolo de fuba", "nome tirado do endereço")
r = Parse.text("Bolo da vizinha\nRendimento: 8 fatias\nTempo: 1h\nINGREDIENTES:\n- [ ] 2 ovos\n• sal\nCalda:\n1 limão\n**Modo de Preparo**\n1) Bata.\n2. Asse.\n")
T.eq(r.title .. "|" .. r.yield .. "|" .. r.time_min, "Bolo da vizinha|8 fatias|60", "texto solto: cabeçalho")
T.eq(names(r.ingredients) .. " # " .. names(r.steps), "-=2 ovos/sal ; Calda=1 limão # -=Bata./Asse.", "texto solto: listas")
r = Parse.text("---\r\nfonte: https://a.com/x\r\n---\r\n# Pie\r\n\r\n## Ingredients\r\n* flour\r\n### Filling\r\n* eggs\r\n## Instructions\r\n1. Mix.\r\n")
T.eq(names(r.ingredients) .. names(r.steps) .. tostring(r.url), "-=flour ; Filling=eggs-=Mix.https://a.com/x", "Markdown em inglês, CRLF")
r = Parse.text("Dica\nFerva a água.\nJunte o arroz.")
T.eq(names(r.steps), "-=Ferva a água./Junte o arroz.", "sem as palavras de sempre: cada linha, um passo")
T.suite("7.26: o arquivo guarda e devolve a mesma receita")
local odd = { title = 'Pão "da" casa: \\ 100%', yield = 'x"y\\', time_min = 5, url = "https://a.com/x", site = "a.com", intro = "Da família.",
    ingredients = { { items = { "# 1 ovo", "- sal", "Massa:" } }, { group = "Creme", items = { "**leite**" } } },
    steps = { { items = { "2. Bata", "### Asse", "## Preparo" } }, { group = "Fim", items = { "Sirva: já" } } } }
r = Parse.text(Parse.markdown(odd, { at = 0, inbox = "a|b" }), true)
T.ok(r.title == odd.title and r.yield == odd.yield and r.time_min == 5 and r.url == odd.url and r.intro == odd.intro, "propriedades")
T.eq(names(r.ingredients) .. names(r.steps), names(odd.ingredients) .. names(odd.steps), "itens que parecem Markdown")

-- =============================================================== the simulated server
local USER, PASS = "ana@exemplo.com", "SENHA-INVENTADA"
local AUTH = Http.basicAuth(USER, PASS).Authorization
local box, folder, sites, log, down -- files, does the folder exist?, pages, requests, server down
local on_request = function() end
local function reset()
    box, folder, sites, log, down = {}, true, {}, {}, nil
    plug:setSetting(Recipes.STATE, { on = true }); plug:setSetting(Recipes.PROGRESS, nil) -- on: already accepts
    os.execute("rm -rf '" .. Recipes.dir() .. "'")
    Http.markUp(); Http.bad_streak = nil
end
local IPS = { ["app.koofr.net"] = "8.8.8.8" }
Inbox.lookup = function(host) local ip = IPS[host]; return ip == false and {} or type(ip) == "table" and ip or { ip or "93.184.216.34" } end
local function fake(q)
    on_request(q)
    local method, sent = q.method or "GET", q.headers or {}
    log[#log + 1] = { url = q.url, method = method, auth = sent.Authorization, agent = sent["User-Agent"] }
    local function reply(code, body, headers)
        if body then
            for i = 1, #body, 8192 do
                local ok, err = q.sink(body:sub(i, i + 8191))
                if not ok then return nil, err end
            end
        end
        return 1, code, headers or {}
    end
    local name = q.url:match("^https://app%.koofr%.net/dav/Koofr/Receitas/?(.*)$")
    if q.url:find("app.koofr.net", 1, true) then
        if down then return nil, "timeout" end
        if sent.Authorization ~= AUTH then return reply(401) end
        if not name then return reply(404) end
        name = name:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
        if method == "MKCOL" then folder = true; return reply(201) end
        if not folder then return reply(404) end
        if method == "PROPFIND" then
            local out = { '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:"><D:response><D:href>/dav/Koofr/Receitas/</D:href><D:resourcetype><D:collection/></D:resourcetype></D:response>' }
            for n, f in pairs(box) do
                out[#out + 1] = "<D:response><D:href>/dav/Koofr/Receitas/" .. Http.urlEncode(n) .. "</D:href><D:resourcetype/><D:getetag>\"" .. #f .. "x\"</D:getetag><D:getcontentlength>" .. #f .. "</D:getcontentlength></D:response>"
            end
            return reply(207, table.concat(out) .. "</D:multistatus>")
        end
        if method == "DELETE" then
            if box[name] == nil then return reply(404) end
            box[name] = nil
            return reply(204)
        end
        if box[name] then return reply(200, box[name]) end
        return reply(404)
    end
    local s = sites[q.url]
    if type(s) == "function" then s = s() end
    if s == nil then return reply(404, "nada") end
    if s == "timeout" then return nil, "timeout" end
    if type(s) == "string" then return reply(200, s, { ["content-type"] = "text/html; charset=utf-8" }) end
    return reply(s[1], s[2], s[3])
end
package.loaded["ssl.https"], package.loaded["socket.http"] = { request = fake }, { request = fake }
Mindwtr.cloudServers = function() return { { name = "Koofr", address = "https://app.koofr.net/dav/Koofr", username = USER, password = PASS, folder = "" } } end
Bg.enabled = false
UIManager.show = function() end
UIManager.scheduleIn = function(_, _, f) if f then f() end end
local function sync() local got; Inbox.sync(function(x) got = x end, plug); return got or {} end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end return n end
local function to(host) local n = 0; for _, q in ipairs(log) do if q.url:find(host, 1, true) then n = n + 1 end end return n end
local function auto() -- as in the automatic update
    local res = Inbox.run({ src = Inbox.source(plug), asked = false }); Inbox.apply(res); return res
end

T.suite("7.26: do link à receita")
reset(); folder = false; plug:setSetting(Recipes.STATE, nil)
T.ok(Inbox.ready(plug), "com o Koofr no Armazenamento em nuvem, está pronto")
T.ok(not Inbox.due(true) and not Inbox.due(false), "sem nunca ter usado: a atualização não procura receitas")
local x = sync()
T.ok(x.new == 0 and not x.err and folder, "o primeiro Sincronizar cria a pasta no Koofr")
box["1.md"] = "Bolo inventado\n" .. TG .. "?utm_source=celular"
sites[TG] = tgPage()
x = sync()
T.ok(x.new == 1 and x.failed == 0 and x.id == "Bolo inventado", "uma receita nova")
T.eq(count(box), 0, "o link saiu do Koofr")
local list = Recipes.list()
T.ok(#list == 1 and list[1].state == "ok" and list[1].time_min == 50 and list[1].site == "TudoGostoso", "na lista")
r = Recipes.get(list[1].id)
T.ok(r.yield == "12 porções" and #r.ingredients == 2 and #r.steps == 2 and r.url == TG, "inteira")
for _, q in ipairs(log) do
    T.ok(q.url:find("app.koofr.net", 1, true) or not q.auth, "a senha do Koofr não vai para o site")
    T.ok(q.agent:find("^KOReader%-Repouso/"), "diz quem é")
end
box["2.txt"] = "https://m.tudogostoso.com.br/receita/99-bolo-inventado.html"
x = sync()
T.ok(x.new == 0 and x.id == "Bolo inventado" and #Recipes.list() == 1 and count(box) == 0, "o mesmo endereço: não repete")
box["3.md"] = "# Pudim da casa\n\n## Ingredientes\n- 3 ovos\n\n## Preparo\n1. Bata.\n"
box["4.txt"] = '"Arroz solto\nIngredientes\n1 xícara de arroz\nModo de preparo\nRefogue.\nCozinhe."\n\n' .. "https://recusa.exemplo.com/arroz#:~:text=Arroz"
box["5.txt"] = "Só um lembrete sem receita e sem link"
box["foto.jpg"], box[".oculto.md"] = "x", "x"
x = sync()
T.ok(x.new == 2 and to("recusa.exemplo.com") == 0, "receita pronta em .md e em .txt, sem baixar nada (" .. x.new .. ")")
r = Recipes.get("Arroz solto")
T.ok(r and names(r.steps) == "-=Refogue./Cozinhe." and r.url == "https://recusa.exemplo.com/arroz", "o texto selecionado no navegador")
T.ok(box["foto.jpg"] and box[".oculto.md"], "o que não é receita fica no Koofr")

T.suite("7.26: um site que recusa, e as tentativas")
reset()
local NO = "https://recusa.exemplo.com/bolo-de-lua"
box["a.md"], sites[NO] = "Bolo de lua: " .. NO, { 403, "<html>não</html>" }
x = sync()
T.ok(x.new == 0 and x.failed == 1 and box["a.md"], "o link fica no Koofr")
list = Recipes.list()
T.ok(list[1].state == "failed" and list[1].title == "Bolo de lua" and list[1].reason == "recusou", "na lista, com o motivo")
sync(); auto()
T.eq(to("recusa.exemplo.com"), 1, "recusou uma vez: não insiste sozinho")
Inbox.fetch(list[1].id, function(y) x = y end, plug)
T.ok(to("recusa.exemplo.com") == 2 and x.failed == 1, "só quando você pede")
sites[NO] = page("", plHead)
Inbox.fetch(list[1].id, function(y) x = y end, plug)
T.ok(x.new == 1 and x.id == "Sopa inventada" and count(box) == 0 and #Recipes.list() == 1, "deu certo: vira receita e o link sai")
reset()
local SLOW = "https://lento.exemplo.com/x"
box["a.md"], sites[SLOW] = SLOW, "timeout"
for _ = 1, 6 do auto() end
T.ok(to("lento.exemplo.com") == 3 and Recipes.list()[1].reason == "fora_do_ar", "sem resposta: 3 tentativas e para")
T.ok(not Http.isDown() and not Http.backoff(), "e o resto do Repouso não acha que a rede caiu")
box["a.md"] = nil; sync()
T.eq(#Recipes.list(), 0, "apagou o link no Koofr: sai da lista")
box["a.md"], sites["https://blog.exemplo.com/a"] = "https://blog.exemplo.com/a", page("<article><p>" .. ("Texto comum sem receita nenhuma aqui. "):rep(30) .. "</p></article>")
sync(); r = Recipes.get("@a.md")
T.ok(r.reason == "sem_receita" and r.raw:find("Texto comum", 1, true) and r.steps[1] == nil, "sem receita: o texto da página para ler")
reset()
for i = 1, 8 do box[i .. ".md"] = "https://a.exemplo.com/" .. i; sites["https://a.exemplo.com/" .. i] = page("", (plHead:gsub("Sopa", "Sopa " .. i))) end
x = auto()
T.ok(x.new == 5 and count(box) == 3 and #Recipes.list() == 8 and Recipes.list()[1].state, "sozinho: 5 páginas por vez; as outras aparecem como link")
auto(); T.eq(count(box), 0, "e vão na próxima")

T.suite("7.26: só sites públicos")
reset()
IPS["interno.exemplo.com"], IPS["misto.exemplo.com"], IPS["some.exemplo.com"] = "192.168.0.1", { "93.184.216.34", "127.0.0.1" }, false
for _, u in ipairs({ "http://127.0.0.1/x", "http://localhost/x", "http://192.168.0.1/", "http://2130706433/", "http://0x7f.0.0.1/", "http://[::1]/",
    "http://roteador.local/", "https://a:b@site.com/", "https://site.com:8080/", "file:///etc/passwd", "ftp://site.com/x", "https://interno.exemplo.com/",
    "https://misto.exemplo.com/", "https://site.com\\@127.0.0.1/", "https:///x", "http://caixa/", "https://site.com/" .. ("a"):rep(3000) }) do
    local ok, why = Inbox.allowed(u)
    T.ok(not ok and why == "endereco", "recusa " .. u:sub(1, 50))
end
for _, ip in ipairs({ "10.1.1.1", "172.20.0.1", "169.254.169.254", "100.100.0.1", "0.0.0.0", "224.0.0.1", "::1", "fe80::1", "fd00::1", "::ffff:10.0.0.1", "2002:7f00:1::" }) do
    IPS["ip.exemplo.com"] = ip
    T.ok(not Inbox.allowed("https://ip.exemplo.com/"), "o nome aponta para " .. ip)
end
IPS["ip.exemplo.com"] = "2606:4700::1"
T.ok(Inbox.allowed("https://ip.exemplo.com/") and Inbox.allowed(TG) and Inbox.allowed("http://site.com:80/a?b=c"), "os públicos passam")
T.eq(select(2, Inbox.allowed("https://some.exemplo.com/")), "fora_do_ar", "nome que não existe")
local HOP = "https://curto.exemplo.com/abc"
box["a.md"], sites[HOP] = HOP, { 302, nil, { location = "http://192.168.0.1/admin" } }
sync()
T.ok(Recipes.list()[1].reason == "endereco" and to("192.168") == 0, "redirecionou para a rede de casa: nem pede")
reset()
box["a.md"], sites[HOP], sites[TG] = HOP, { 302, nil, { location = TG } }, tgPage()
x = sync()
T.ok(x.new == 1 and Recipes.get(x.id).url == TG and Recipes.get(x.id).site == "TudoGostoso", "link curto: vale o endereço final")
box["b.md"] = HOP
x = sync()
T.ok(x.new == 0 and #Recipes.list() == 1 and count(box) == 0, "e o mesmo destino não repete")
reset()
box["a.md"], sites[HOP] = HOP, { 302, nil, { location = HOP } }
x = sync(); T.ok(x.failed == 1 and to("curto") <= 7, "redirecionamento em círculo")
box["b.md"], sites["https://g.exemplo.com/"] = "https://g.exemplo.com/", ("x"):rep(Inbox.MAX_PAGE + 9000)
box["c.md"] = ("x"):rep(Inbox.MAX_NOTE + 1)
box["d.md"], sites["https://pdf.exemplo.com/"] = "https://pdf.exemplo.com/", { 200, "%PDF", { ["content-type"] = "application/pdf" } }
sync()
local why = {}
for _, it in ipairs(Recipes.list("name")) do why[it.id] = it.reason end
T.ok(why["@b.md"] == "grande" and why["@c.md"] == "grande" and why["@d.md"] == "sem_receita", "página, arquivo e tipo fora do limite")

T.suite("7.26: excluir e desfazer")
reset()
box["a.md"], sites[TG] = TG, tgPage(); sync()
Recipes.setProgress("Bolo inventado", { step = 2, checks = { ["1.2"] = true } })
T.ok(Recipes.progress("Bolo inventado").step == 2, "o passo e as marcas")
local before = Parse.markdown(Recipes.get("Bolo inventado"))
local ok, token = Recipes.delete("Bolo inventado")
T.ok(ok and #Recipes.list() == 0 and Recipes.get("Bolo inventado") == nil and not Recipes.progress("Bolo inventado"), "excluída")
T.ok(Recipes.restore(token) and Parse.markdown(Recipes.get("Bolo inventado")) == before, "de volta, igual")
T.ok(Recipes.progress("Bolo inventado").checks["1.2"], "com o passo e as marcas")
T.ok(not Recipes.restore(token) and #Recipes.list() == 1, "desfazer duas vezes não repete")
Recipes.delete("Bolo inventado"); box["a.md"] = TG; sync()
T.ok(#Recipes.list() == 0 and count(box) == 0, "o link tinha ficado no Koofr: a excluída não volta")
box["b.md"] = TG; sync()
T.eq(#Recipes.list(), 1, "mandar de novo, depois de excluir, vale")
reset(); box["a.md"], sites[NO] = NO, { 403 }; sync()
ok, token = Recipes.delete("@a.md")
T.ok(ok and #Recipes.list() == 0, "exclui um link")
Recipes.restore(token); sync(); T.ok(#Recipes.list() == 1 and box["a.md"], "desfaz")
Recipes.delete("@a.md"); sync(); T.ok(#Recipes.list() == 0 and count(box) == 0, "e o link sai do Koofr na próxima vez")
for _, id in ipairs({ "../segredo", "a/b", "", ".oculta", "@nada", "nada" }) do
    T.ok(Recipes.get(id) == nil and not Recipes.delete(id), "nome estranho: " .. id)
end
T.ok(not Recipes.get(5) and not Recipes.restore(nil) and not Recipes.restore({ id = "../x" }), "nem tipo trocado")
for i = 1, 9 do Recipes.setProgress("r" .. i, { step = i }) end
T.ok(count(plug:getSetting(Recipes.PROGRESS)) <= Recipes.PROGRESS_MAX, "guarda poucas posições")
local time = os.time
os.time = function(t) return t and time(t) or time() + 13 * 3600 end -- luacheck: ignore
T.eq(Recipes.progress("r9"), nil, "12 horas depois, começa do zero")
os.time = time -- luacheck: ignore

T.suite("7.26: a queda de energia em cada passo")
do
    local open, rename, remove, mkdir = io.open, os.rename, os.remove, lfs.mkdir
    local at, n = nil, 0
    local function tick() n = n + 1; if n >= at then error("queda", 0) end end
    local function hook(on)
        if not on then io.open, os.rename, os.remove, lfs.mkdir, on_request = open, rename, remove, mkdir, function() end; return end -- luacheck: ignore
        io.open = function(p, m) if (m or "r"):find("w") then tick() end return open(p, m) end -- luacheck: ignore
        os.rename = function(...) tick(); return rename(...) end -- luacheck: ignore
        os.remove = function(...) tick(); return remove(...) end -- luacheck: ignore
        lfs.mkdir = function(...) tick(); return mkdir(...) end -- luacheck: ignore
        on_request = tick
    end
    local bad_steps, total = {}, nil
    for step = 1, 60 do
        reset()
        box["a.md"], sites[TG] = TG, tgPage()
        box["b.md"] = "# Pudim\n## Ingredientes\n- 3 ovos\n## Preparo\n1. Bata.\n"
        at, n = step, 0
        hook(true)
        pcall(Inbox.run, { src = Inbox.source(plug), asked = true })
        hook(false)
        local fine = n < at
        Http.markUp(); Http.bad_streak = nil
        -- right after the power cut: each recipe is on Koofr or whole on the Kindle
        local have = {}
        for _, it in ipairs(Recipes.list()) do local q = Recipes.get(it.id); if q and #q.steps > 0 then have[it.title] = true end end
        local lost = not (box["a.md"] or have["Bolo inventado"]) or not (box["b.md"] or have["Pudim"])
        sync()
        local left = {}
        for f in lfs.dir(Recipes.dir()) do if f:sub(1, 1) ~= "." then left[#left + 1] = f end end
        table.sort(left)
        if lost or count(box) > 0 or table.concat(left, ",") ~= "Bolo inventado.md,Pudim.md" then bad_steps[#bad_steps + 1] = step end
        if fine then total = step - 1; break end
    end
    T.ok(total and total > 8, "quedas testadas: " .. tostring(total))
    T.eq(table.concat(bad_steps, ","), "", "nada se perde, nada se repete, nada pela metade")
    reset(); box["a.md"], sites[TG] = TG, tgPage()
    io.open = function(p, m) if p:find("receitas/", 1, true) and (m or ""):find("w") then return nil end return open(p, m) end -- luacheck: ignore
    x = sync(); io.open = open -- luacheck: ignore
    T.ok(x.err == "gravar" and box["a.md"], "sem espaço: avisa e o link fica")
    x = sync(); T.ok(x.new == 1 and count(box) == 0, "com espaço, vai")
end

T.suite("7.26: o servidor falha")
reset(); down = true
T.eq(sync().err, "sem_rede", "sem resposta"); down = nil; Http.markUp()
local pass = PASS; PASS = "outra"; T.eq(sync().err, "senha", "senha recusada"); PASS = pass
local servers = Mindwtr.cloudServers
Mindwtr.cloudServers = function() return {} end
T.eq(select(2, Inbox.ready(plug)), "sem_koofr", "sem servidor")
T.eq(sync().err, "sem_koofr", "e o Sincronizar diz")
Mindwtr.cloudServers = servers
plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://app.koofr.net/dav/Koofr" })
plug:setSetting("obsidian_vault", TESTDIR .. "/cofre")
for remote, want in pairs({ Obsidian = true, ["Receitas de casa"] = true, [""] = false, Receitas = false, ["Receitas/cofre"] = false }) do
    plug:setSetting("obsidian_remote", remote)
    T.eq((Inbox.ready(plug)), want, "cofre na pasta \"" .. remote .. "\"")
end
plug:setSetting("obsidian_remote", "Obsidian"); plug:setSetting("obsidian_vault", plug:icsDir())
T.eq(select(2, Inbox.ready(plug)), "no_cofre", "a cópia do cofre no Kindle não pode conter as receitas")
for _, k in ipairs({ "obsidian_cloud", "obsidian_remote", "obsidian_vault" }) do plug:setSetting(k, nil) end
reset()
local big_box = Recipes.MAX
Recipes.MAX = 1
box["a.md"], box["b.md"], sites[TG], sites[PL] = TG, PL, tgPage(), page("", plHead)
x = sync()
T.ok(x.new == 1 and x.err == "cheio" and box["b.md"], "cheio: avisa e o resto espera no Koofr")
Recipes.MAX = big_box

T.suite("7.26: na atualização, sem relógio próprio")
reset(); sync()
T.ok(not Inbox.due(true), "acabou de olhar")
local s = Recipes.inbox(); s.last = os.time() - 1000; Recipes.setInbox(s)
T.ok(Inbox.due(true) and Inbox.due(false), "15 minutos depois, junto da próxima atualização")
local saver = Dashboard.canDoExtraNetwork
Dashboard.canDoExtraNetwork = function() return false end
T.ok(not Inbox.due(true), "economia de bateria: espera"); Dashboard.canDoExtraNetwork = saver
for _ = 1, 3 do Inbox.crashed() end
T.ok(not Inbox.due(true) and Inbox.due(false), "caiu 3 vezes: só quando você pedir")
Inbox.mark(true); T.ok(not Inbox.due(false), "uma por vez"); Inbox.mark(false)
box["a.md"], sites[TG] = TG, tgPage()
local done = false
plug:download(false, true, false, function() done = true end)
T.ok(done and #Recipes.list() == 1 and not Inbox.busy(), "Atualizar tudo traz as receitas")
s = Recipes.inbox(); s.last = 0; Recipes.setInbox(s); box["b.md"] = PL; sites[PL] = page("", plHead)
plug:download(true, true, false)
T.ok(box["b.md"], "sozinha, sem o processo separado: não prende a tela")

T.suite("7.26: no processo separado de verdade")
do
    local fork = require("fakefork")
    local fu, sb, sched = package.loaded["ffi/util"], package.loaded["string.buffer"], UIManager.scheduleIn
    local okb, buffer = pcall(require, "string.buffer")
    if not okb then -- LuaJIT without string.buffer: a simple substitute
        local function enc(v)
            if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
            local out = {}
            for k, y in pairs(v) do out[#out + 1] = "[" .. enc(k) .. "]=" .. enc(y) end
            return "{" .. table.concat(out, ",") .. "}"
        end
        buffer = { encode = enc, decode = function(t) return assert(loadstring("return " .. t))() end }
    end
    package.loaded["ffi/util"], package.loaded["string.buffer"] = fork, buffer
    local jobs = {}
    UIManager.scheduleIn = function(_, _, f) jobs[#jobs + 1] = f end
    Bg.enabled = true
    local got
    Inbox.sync(function(y) got = y end, plug)
    for _ = 1, 4000 do
        if got then break end
        local f = table.remove(jobs, 1)
        if f then f() end
        os.execute("sleep 0.002")
    end
    T.ok(fork.forks >= 1 and got and got.new == 1 and #Recipes.list() == 2, "baixou lá, aplicou aqui")
    T.ok(not Inbox.busy() and plug:getSetting(Recipes.STATE).last, "e o estado foi guardado pelo KOReader")
    Bg.enabled = false
    package.loaded["ffi/util"], package.loaded["string.buffer"], UIManager.scheduleIn = fu, sb, sched
end

T.suite("7.26: fora das notas, dentro da cópia, sem segredos")
local VN = require("repouso_vaultnotes")
local okn, notes = pcall(VN.list, plug)
for _, it in ipairs(okn and type(notes) == "table" and notes or {}) do
    T.ok(not tostring(it.path or it.rel or it.name):find("receitas", 1, true), "não aparece em Notas")
end
local files, _, nn, _, nr = plug:notesFiles()
local zipped = {}
for _, f in ipairs(files) do zipped[#zipped + 1] = f.name end
T.ok(nr == 2 and nn == 0 and table.concat(zipped, ","):find("receitas/Bolo inventado.md", 1, true), "Exportar leva as receitas")
T.ok(not table.concat(zipped, ","):find("/.", 1, true), "sem as apagadas nem o texto das páginas")
local keys = table.concat(Dashboard.exportKeys(), ",")
T.ok(not keys:find(Recipes.STATE, 1, true) and not keys:find(Recipes.PROGRESS, 1, true), "os links e os passos não vão no arquivo de ajustes")
local Log = require("repouso_log")
local tail = table.concat(Log.tail(200) or {}, "\n")
T.ok(not tail:find("SENHA", 1, true) and not tail:find("tudogostoso", 1, true) and not tail:find("ana@", 1, true), "registro: nem senha nem endereço")

T.suite("7.26: os motivos nos três idiomas")
local lang, codes = I18n.lang, { "sem_koofr", "no_cofre", "senha", "servidor", "sem_rede", "recusou", "nao_existe", "fora_do_ar", "grande",
    "sem_receita", "vazio", "endereco", "gravar", "cheio", "parou" }
for _, c in ipairs(codes) do
    I18n.lang = "pt"; local pt = Inbox.reason(c)
    I18n.lang = "en"; local en = Inbox.reason(c)
    I18n.lang = "es"; local es = Inbox.reason(c)
    T.ok(pt and en ~= pt and es ~= pt and en ~= es, c)
end
I18n.lang = lang
T.eq(Inbox.reason(nil), nil, "sem motivo, sem texto")

T.suite("7.26: segurança: só sai do Koofr o que o Kindle leu")
reset(); Mindwtr.cloudServers = servers
box["a.txt"] = TG
sites[TG] = function() box["a.txt"] = "Outra receita: " .. PL; return tgPage() end -- swapped during the download
sites[PL] = page("", plHead)
x = sync()
T.ok(x.new == 1 and box["a.txt"] == "Outra receita: " .. PL, "o arquivo mudou nesse meio-tempo: fica")
x = sync()
T.ok(x.new == 1 and count(box) == 0 and #Recipes.list() == 2, "e entra na próxima")
reset()
box["a.txt"], sites[NO] = NO, { 403 }; sync()
box["a.txt"], sites[NO] = "Lembrar do pão, das velas e do bolo que a tia pediu", page("", plHead)
Inbox.fetch("@a.txt", function(y) x = y end, plug)
T.ok(x.new == 1 and box["a.txt"], "tentar de novo um link antigo não apaga o arquivo novo de mesmo nome")
reset()
local lines = {}
for i = 1, Parse.MAX_STEPS + 5 do lines[i] = i .. ". Passo número " .. i end
box["longa.md"] = "# Longa\n## Preparo\n" .. table.concat(lines, "\n")
x = sync()
T.ok(x.new == 0 and box["longa.md"] and Recipes.list()[1].reason == "grande", "não coube inteira: o arquivo fica, com o motivo")
box["longa.md"] = nil
os.execute("mkdir -p '" .. Recipes.dir() .. "'")
local f = io.open(Recipes.dir() .. "/De fora.md", "w")
f:write('---\ntipo: receita\ncaixa: "../Obsidian/nota.md"\n---\n# De fora\n\n## Preparo\n1. Bata.\n'); f:close()
box["nota.md"] = "Lembrete solto, que não é receita"
Recipes.delete("De fora"); log = {}; sync()
for _, q in ipairs(log) do T.ok(q.method ~= "DELETE", "o que um arquivo de fora diz não apaga nada: " .. q.url) end
-- the server won't let it delete: doesn't come in again, even with a long address
reset()
local LONG = "https://longo.exemplo.com/" .. ("%C3%A7"):rep(320)
box["l.txt"], sites[LONG] = LONG, page("", plHead)
on_request = function(q) if q.method == "DELETE" then error("sem permissão", 0) end end
for _ = 1, 3 do sync(); Http.markUp() end
on_request = function() end
T.ok(#Recipes.list() == 1 and Recipes.list()[1].state == "ok" and box["l.txt"], "uma só, com o link ainda lá")

T.suite("7.26: segurança: endereços")
reset()
box["u.txt"] = "https://ana:SEGREDO@site.exemplo.com/x"
box["v.md"] = "# Bolo\nhttps://ana:SEGREDO@site.exemplo.com/x\n## Ingredientes\n- sal\n## Preparo\n1. Bata.\n"
box["w.md"] = "---\nfonte: file:///etc/passwd\n---\n# Pudim\n## Preparo\n1. Bata.\n"
sync()
local why2 = Recipes.inbox().entries["u.txt"]
T.ok(why2.reason == "endereco" and why2.url == nil and to("site.exemplo") == 0, "com usuário e senha: nem pede nem guarda")
T.ok(Recipes.get("Bolo").url == nil and Recipes.get("Pudim").url == nil, "nem na receita")
if HAS_SOCKET then -- the number the connection reached, with real LuaSocket
    local socket = require("socket")
    local srv = socket.bind("127.0.0.1", 0)
    local _, port = srv:getsockname()
    local real, seen, ip = require("socket.http"), 0, nil
    package.loaded["socket.http"] = { request = function(q)
        local c = socket.tcp()
        c:settimeout(2)
        local ok2, err = c:connect("127.0.0.1", port)
        if not ok2 then return nil, err end
        seen = seen + 1; c:close(); q.sink("oi")
        return 1, 200, {}
    end }
    local connect = getmetatable(socket.tcp()).__index.connect
    local body, err = Http.request("http://a.exemplo.com/", { peer = function(n) ip = n; return false end })
    T.ok(body == nil and err == Http.REFUSED and seen == 0 and ip == "127.0.0.1", "o nome mudou de número depois de conferido: nada é pedido")
    T.ok(not Http.isDown() and getmetatable(socket.tcp()).__index.connect == connect, "e o resto do Kindle não muda")
    T.ok(Http.request("http://a.exemplo.com/", { peer = function() return true end }) == "oi" and seen == 1, "número público: segue")
    package.loaded["socket.http"] = real
    srv:close()
end
for _, u in ipairs({ " ", ";", "//", "]]", "-->" }) do
    bad("\"" .. u .. "\" sem fim", ld('{"@type":"Recipe"' .. u:rep(math.floor(500000 / #u)) .. "x"))
end
T.ok(Parse.page(page("", ld('//<![CDATA[\n{"@type":"Recipe","name":"X]]","recipeIngredient":["a"]};\n//]]>')), G).title == "X]]", "CDATA e ponto e vírgula")

T.suite("7.26: a pasta já tinha arquivos: pergunta antes")
reset(); plug:setSetting(Recipes.STATE, nil)
box["1.md"], box["velho.txt"], box["foto.jpg"] = TG, "Receita da avó, escrita à mão", "x"
sites[TG] = tgPage()
local function untouched() return count(box) == 3 and #Recipes.list() == 0 and to("tudogostoso") == 0 end
x = auto()
T.ok(x.ask == 2 and untouched() and not Recipes.inbox().on, "a atualização sozinha não toca em nada")
local boxes, old_show = {}, UIManager.show
UIManager.show = function(_, w) boxes[#boxes + 1] = w; if w.onShow then w:onShow() end end
package.loaded["repouso_recipe_ui"] = nil
local UI, Cook = require("repouso_recipe_ui"), require("repouso_recipe_cook")
local function last() return boxes[#boxes] end
local function pressed(p, t) for _, b in ipairs(p.buttons) do if b.text == t then b.callback(p) end end end
UI.open(plug); pressed(last(), "Sincronizar ›")
local ask = last()
T.eq(ask.text, "A pasta Receitas do Koofr já tem 2 arquivos. O Repouso guarda as receitas no Kindle e apaga os arquivos de lá. Continuar?", "a pergunta")
T.ok(ask.modal and ask.ok_text == "Continuar" and ask.cancel_text == "Cancelar", "por cima da lista, com Cancelar")
for _, q in ipairs(log) do T.ok(q.method ~= "GET" and q.method ~= "DELETE", "só a lista foi pedida") end
T.ok(untouched() and not Inbox.due(true) and not Inbox.due(false), "sem resposta ou com Cancelar: tudo no lugar, e nada automático")

T.suite("7.26: do link no Koofr até a panela, com os módulos de verdade")
ask.ok_callback()
T.ok(Recipes.inbox().on and box["1.md"] == nil and box["foto.jpg"], "aceita: guarda e tira do Koofr só o que leu")
T.ok(Recipes.get("Bolo inventado"), "a receita está no Kindle")
box["3.txt"] = "https://outro.exemplo.com/nada"
before = #boxes
UI.sync(plug)
for i = before + 1, #boxes do T.ok(not boxes[i].ok_callback, "não pergunta de novo") end
UIManager.scheduleIn = function() end
UI.recipe(plug, "Bolo inventado")
local scr = last()
T.ok(scr.name == "repouso_recipe" and scr.total == 3 and scr.rows[1].it.label == "Massa", "ingredientes em grupos")
scr.checks["1.2"] = true
scr:press("cook"); scr = last()
T.ok(scr.name == "repouso_recipe_cook" and #scr.steps == 3 and scr.steps[3].group == "Cobertura", "cozinhar")
local now0, tick = require("repouso_popup").now, 0
require("repouso_popup").now = function() tick = tick + 1; return tick end
scr:press("next")
T.eq(scr.steps[2].text, "Asse a 180°C por 40 min.", "o segundo passo")
T.eq(require("repouso_recipe_count").offer(scr, scr.steps[2]), 40, "com o tempo lido")
scr:onSuspend()
local pr = Recipes.progress("Bolo inventado")
T.ok(pr.step == 2 and pr.checks["1.2"], "bloquear guarda o passo e as marcas")
scr:onClose(); scr = last()
scr:press("text"); pressed(last(), "Excluir")
T.eq(Recipes.get("Bolo inventado"), nil, "excluída")
last().fn()
T.ok(Recipes.get("Bolo inventado") and Recipes.progress("Bolo inventado").step == 2, "Desfazer traz a receita e o passo")
Recipes.MAX = 1
box["4.txt"] = "# Outra\n## Ingredientes\n- sal\n"
before = #boxes
UI.sync(plug)
local full = false
for i = before + 1, #boxes do full = full or tostring(boxes[i].text):find("Já há 30 receitas", 1, true) end
T.ok(full and #Recipes.files() == 1 and box["4.txt"], "cheia: avisa, e nada se apaga")
Recipes.MAX = 30
require("repouso_popup").now, UIManager.show = now0, old_show
if Cook.active then Cook.active:onClose() end
package.loaded["repouso_recipe_ui"] = nil
