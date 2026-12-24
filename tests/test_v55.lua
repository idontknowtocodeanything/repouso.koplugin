-- 5.5: reserva quando o Repouso falha, prévia do bloqueio, registro de
-- atividade, trecho do dia ajustável e local dos eventos sem cortes.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local V = require("repouso_view")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("5.5: reserva quando a tela do Repouso falha")
local ss = { screensaver_type = "disable", ui = { bookinfo = {} } }
T.ok(Main.fallbackMessage(ss), "\"manter a tela como está\": liga a mensagem do KOReader")
T.ok(ss.show_message and ss.event_message and ss.event_message:find("Bloqueado", 1, true), "com o texto de bloqueio")
T.ok(Main.diag.fallback_message, "anotado no diagnóstico")
T.ok(plug:diagnosticSummary():find("mensagem do KOReader", 1, true) ~= nil, "aparece no resumo")
Main.diag.fallback_message = nil
ss = { screensaver_type = "disable", ui = { bookinfo = {} }, event_message = "Desligando" }
Main.fallbackMessage(ss)
T.eq(ss.event_message, "Desligando", "mensagem do evento (desligar, reiniciar) é mantida")
ss = { screensaver_type = "cover", ui = { bookinfo = {} } }
T.ok(not Main.fallbackMessage(ss) and not ss.show_message, "outro tipo de proteção: não mexe")
ss = { screensaver_type = "disable", ui = { bookinfo = {} }, show_message = true }
T.ok(not Main.fallbackMessage(ss), "mensagem já ligada: não mexe")
ss = { screensaver_type = "disable", ui = {} }
T.ok(not Main.fallbackMessage(ss) and not ss.show_message, "sem bookinfo: não arrisca")
T.ok(not Main.fallbackMessage(nil), "sem proteção: nada")

-- só quando o Repouso assumiu e falhou; quem escolheu outra coisa não muda
local Screensaver = require("ui/screensaver")
local shown
local real_show = Screensaver.show
Main._wrapper = nil
Screensaver.show = function(s) shown = { type = s.screensaver_type, msg = s.show_message } end
Main.patchScreensaver()
local V2 = require("repouso_view")
local orig_build, orig_min = V2.build, V2.buildMinimal
V2.build = function() error("quebrado") end
V2.buildMinimal = function() error("quebrado") end
plug:setSetting("screensaver_enabled", true)
local s1 = { screensaver_type = "disable", ui = { bookinfo = {} }, prefix = "" }
pcall(Screensaver.show, s1)
T.ok(shown and shown.msg, "tudo falhou: a proteção do KOReader mostra a mensagem")
V2.build, V2.buildMinimal = orig_build, orig_min
plug:setSetting("screensaver_enabled", false)
shown = nil
local s2 = { screensaver_type = "disable", ui = { bookinfo = {} }, prefix = "" }
pcall(Screensaver.show, s2)
T.ok(shown and not shown.msg, "Repouso desligado: \"manter a tela\" continua como o usuário quer")
plug:setSetting("screensaver_enabled", true)
Screensaver.show = real_show
Main._wrapper = nil
Main.diag.fallback_message = nil

T.suite("5.5: prévia da tela de descanso")
local w = plug:previewLock()
T.ok(w ~= nil, "mostra a prévia")
T.ok(w and w.covers_fullscreen, "em tela cheia")
T.eq(Main.lock_light, nil, "não deixa o modo leve ligado")
local closed = false
local UIManager = require("ui/uimanager")
local real_close = UIManager.close
UIManager.close = function(_, x) if x == w then closed = true end end
if w then w:onTap() end
UIManager.close = real_close
T.ok(closed, "um toque fecha")
local real_reading = plug.isReading
local seen
local real_bc = plug.buildContext
plug.isReading = function() return true end
plug.buildContext = function(p, mode) seen = Main.lock_light; return real_bc(p, mode) end
plug:previewLock()
T.ok(seen, "com livro aberto: monta no modo leve, como o bloqueio")
plug.buildContext = function() error("dados quebrados") end
T.eq(plug:previewLock(), nil, "erro ao montar: avisa e não mostra")
plug.buildContext, plug.isReading = real_bc, real_reading
T.eq(Main.lock_light, nil, "modo leve desligado mesmo com erro")

T.suite("5.5: registro de atividade")
local function readAct()
    local f = io.open(plug:activityFile(), "r")
    local t = f and f:read("*a"); if f then f:close() end
    return t
end
local during
local r = plug:withActivity("teste", function(a) during = readAct(); return a + 1 end, 41)
T.eq(r, 42, "devolve o resultado")
T.ok(during and during:find("^teste|%d+$") ~= nil, "durante: anota o nome e a hora")
T.eq(readAct(), "ok", "depois: ok")
local okE, errE = pcall(plug.withActivity, plug, "falha", function() error("bum", 0) end)
T.ok(not okE and errE == "bum", "erro volta para quem chamou")
T.eq(readAct(), "ok", "e o fim é anotado mesmo assim")
local inner_seen
plug:withActivity("fora", function()
    plug:withActivity("dentro", function() end)
    inner_seen = readAct()
end)
T.ok(inner_seen and inner_seen:find("^fora|") ~= nil, "atividade dentro de outra: quem começou anota o fim")
-- KOReader fechou no meio
local f = io.open(plug:activityFile(), "w"); f:write("preparo do bloqueio|" .. os.time()); f:close()
local res = plug:checkLastActivity()
T.ok(res and res.name == "preparo do bloqueio", "ao abrir: sabe o que o Repouso fazia")
T.ok(plug:diagnosticText():find("fechou", 1, true) ~= nil, "aparece no diagnóstico")
T.eq(readAct(), "ok", "anotado uma vez só")
T.eq(plug:checkLastActivity(), nil, "terminou direito: nada")
Main.diag.closed_during = nil
-- o preparo do bloqueio usa o registro
local act_in_warm
local real_wc = plug._warmCaches
plug._warmCaches = function() act_in_warm = readAct() end
plug:warmCaches()
plug._warmCaches = real_wc
T.ok(act_in_warm and act_in_warm:find("^preparo do bloqueio|") ~= nil, "preparo do bloqueio anotado")

T.suite("5.5: trecho do dia ajustável")
local long = string.rep("palavra comprida ", 40)
S.textboxes = {}
V._buildQuote({ quote = { text = long, title = "Livro", author = "Autora" }, mode = "screensaver", quote_lines = 2 }, 500, 400)
local qbox
for _, b in ipairs(S.textboxes) do if b.text and b.text:find("palavra", 1, true) then qbox = b end end
local lh = math.floor(1.3 * qbox.face.size + 0.5)
T.ok(qbox and qbox.height <= 2 * lh, "até 2 linhas")
local function hasSrc(g)
    local found = false
    local function scan(x) if type(x) ~= "table" then return end
        if type(x.text) == "string" and x.text:find("— Livro", 1, true) then found = true end
        for _, c in ipairs(x) do scan(c) end end
    scan(g); return found
end
V.einkHighlight = false -- 7.6.7: aqui o grifo de antes
local g1 = V._buildQuote({ quote = { text = "Curto.", title = "Livro" }, mode = "screensaver" }, 500, 400)
T.ok(hasSrc(g1), "com o livro por padrão")
local g2 = V._buildQuote({ quote = { text = "Curto.", title = "Livro" }, mode = "screensaver", quote_show_book = false }, 500, 400)
T.ok(not hasSrc(g2), "sem o livro quando desligado")
plug:setSetting("quote_lines", 9)
T.eq(plug:buildContext("standby").quote_lines, 4, "valor fora da faixa: 4")
plug:setSetting("quote_lines", 2)
T.eq(plug:buildContext("standby").quote_lines, 2, "2 linhas")
plug:setSetting("quote_lines", nil)
T.eq(plug:buildContext("standby").quote_lines, 4, "padrão: 4")
T.eq(plug:buildContext("standby").quote_show_book, true, "padrão: com o livro")

T.suite("5.5: local do evento sem cortes")
local function fitsN(n) return function(t) return #t <= n end end
T.eq(V.titleWithLocation("Consulta", "Rua Lauro, 2010, Trindade", fitsN(100)), "Consulta · Rua Lauro, 2010, Trindade", "cabe: inteiro")
T.eq(V.titleWithLocation("Consulta", "Rua Lauro, 2010, Trindade", fitsN(28)), "Consulta · Rua Lauro, 2010", "sem a última parte")
T.eq(V.titleWithLocation("Consulta", "Rua Lauro, 2010, Trindade", fitsN(22)), "Consulta · Rua Lauro", "só a primeira parte")
T.eq(V.titleWithLocation("Consulta", "Rua Lauro, 2010, Trindade", fitsN(12)), "Consulta", "nem isso: só o título")
T.eq(V.titleWithLocation("Consulta", "  ", fitsN(100)), "Consulta", "local vazio")
T.eq(V.titleWithLocation("Consulta", "A,,B", fitsN(100)), "Consulta · A, B", "partes vazias somem")

T.suite("5.5.1: botões da janela inteiros na tela")
local Popup = require("repouso_popup")
T.eq(Popup.footerHeight(3), 48 * 3 + 1, "altura real de 3 linhas de botões (medida)")
T.ok(Popup.footerHeight(1) >= 30 + 1, "nunca menos que a estimativa antiga")
local Panels = require("repouso_panels")
local it = { title = "Notícia longa", link = "https://exemplo/n1", feed = "Fonte", group = "Geral", time = os.time(),
    summary = string.rep("Texto da notícia com várias palavras. ", 200) }
local okn, pop = pcall(Panels.showNewsItem, plug, it)
T.ok(okn and pop, "janela da notícia abre")
if okn and pop then
    local total = 0
    local root = pop.frame and pop.frame[1]
    if root and not pop.footer_pinned then
        for _, part in ipairs(root) do total = total + part:getSize().h end
        T.ok(total <= (S.screen_h or 800), "título, texto e três linhas de botões cabem na tela")
    end
    T.ok(not pop.footer_pinned, "sem precisar prender os botões (a medida já cabe)")
end
-- conteúdo maior que a tela: os botões ficam presos embaixo
local big = Popup:new{ title = "Teste", fixed = false, fullscreen = true,
    pages = { require("ui/widget/verticalspan"):new{ width = 2000 } }, buttons = { { text = "A", callback = function() end } } }
T.ok(big.footer_pinned, "conteúdo passou da tela: botões presos à borda de baixo")

V.einkHighlight = true
