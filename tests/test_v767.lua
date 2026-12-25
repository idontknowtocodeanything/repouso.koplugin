-- 7.6.7: highlights in the Folha design and optional EinkDashboard modules.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local function texts(x, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(x) ~= "table" or seen[x] then return acc end
    seen[x] = true
    if type(x.text) == "string" then acc[#acc + 1] = x.text end
    for _, c in ipairs(x) do texts(c, acc, seen) end
    return acc
end
local function all(x) return table.concat(texts(x), "\n") end

T.suite("7.6.7: grifos em faixas")
local t, a = V.highlightSource({ title = "Um Livro Comprido: com subtítulo enorme", author = "Ana Lins; Beto" })
T.ok(t == "Um Livro Comprido" and a == "Ana Lins", "livro sem subtítulo e o primeiro autor (" .. tostring(t) .. "|" .. tostring(a) .. ")")
t, a = V.highlightSource({ title = "", author = "Ana" })
T.ok(t == nil and a == "Ana", "só o autor")
local q = { text = "Um trecho curto do livro.", title = "Livro", author = "Ana" }
pcall(V.build, { mode = "standby", now = os.time(), events = {}, books = {} })
V.bands, V.einkHighlight = true, true
local before = #S.late_inserts
local band = V.highlightBand({ mode = "screensaver", quote = q }, 500, 300)
local s = band and all(band) or ""
T.ok(s:find("GRIFO DO DIA", 1, true) and s:find("Livro", 1, true) and s:find("· Ana", 1, true), "faixa: rótulo, trecho, livro · autor")
T.ok(not s:find("— Livro", 1, true), "sem o travessão de antes")
T.ok(V._buildQuote({ mode = "screensaver", quote = q }, 500, 300) ~= nil, "o bloco do grifo usa a faixa")
T.ok(V.highlightBand({ mode = "screensaver", quote = q }, 500, 30) == nil, "não cabe: nada")
local tpl = V._buildHighlightTemplate({ mode = "screensaver", now = os.time(), quote = q }, 560, 700)
T.ok(tpl and tpl:getSize().h <= 700, "modelo cabe na altura")
local ts = tpl and all(tpl) or ""
T.ok(ts:find("Livro", 1, true) and ts:find("Ana", 1, true) and ts:find("GRIFO DO DIA", 1, true), "modelo: rótulo, livro e autor")
T.eq(#S.late_inserts, before, "nenhum item incluído depois da medida")

T.suite("7.6.7: módulos opcionais")
V.einkHighlight = false
local old = V._buildQuote({ mode = "screensaver", quote = q }, 500, 300)
T.ok(old and all(old):find("— Livro, Ana", 1, true), "grifo desligado: o de antes")
V.einkHighlight = true
V.einkNotes = false
local w = V.noteRow({ text = "• 21:05 · Oi" }, { rf = { size = 20 }, hf = { size = 20 }, sf = { size = 16 } }, 400)
T.ok(w and w.text == "• 21:05 · Oi", "notas desligadas: o texto corrido")
V.einkNotes = true
plug:setSetting("countdown_list", { require("repouso_countdown").parseEntry("25/12 Natal") })
T.ok(plug:buildContext("screensaver").countdowns ~= nil, "contagem ligada")
plug:setSetting("countdown_show", false) -- 7.16: removed from the menu, whoever saved it keeps it
T.ok( plug:buildContext("screensaver").countdowns == nil, "contagem desligada some das telas")
T.ok(#plug:getSetting("countdown_list") == 1, "as datas ficam guardadas")
plug:setSetting("countdown_show", nil)
plug:setSetting("countdown_list", nil)
