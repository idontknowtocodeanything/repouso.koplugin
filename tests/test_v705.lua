-- 7.0.5: manchetes das notícias (RSS) no Almanaque, na tela de descanso e no
-- painel; no bloqueio, só o que já está na memória.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local RSS = require("repouso_rss")
local V = require("repouso_view")
local Safe = require("repouso_safe")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return table.concat(acc, "\n")
end
local now = os.time()
local dir = (os.getenv("TESTDIR") or "/tmp") .. "/v705"
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/.cache'")
local real_dir = plug:getSetting("ics_dir")
plug:setSetting("ics_dir", dir)
local function writeCache(items)
    local f = assert(io.open(RSS.cachePath(dir), "wb"))
    f:write(RSS.serialize({ fetched_at = now, items = items }))
    f:close()
    RSS.invalidate()
end
writeCache({
    { group = "Cidade", feed = "Jornal Exemplo", time = now - 7200, title = "Bibliotecas abrem aos sábados" },
    { group = "Cidade", feed = "Jornal Exemplo", time = now - 600, title = "Chuva forte até domingo" },
    { group = "Outros", feed = "Outro", time = now - 60, title = "De outro grupo" },
    { group = "Cidade", feed = "Rádio Teste", title = "Sem data" },
    { group = "Cidade", feed = "Rádio Teste", time = now - 90000, title = "Feira de livros na praça" },
})

---------------------------------------------------------------------------
T.suite("7.0.5: manchetes: as mais novas dos grupos escolhidos")
local h = RSS.headlines(dir, { Cidade = true }, 3)
T.eq(#h, 3, "três manchetes")
T.eq(h[1].title, "Chuva forte até domingo", "a mais nova primeiro")
T.eq(h[2].title, "Bibliotecas abrem aos sábados", "depois a seguinte")
T.eq(h[3].title, "Feira de livros na praça", "as sem data ficam por último")
for _, x in ipairs(h) do T.ok(x.title ~= "De outro grupo", "só os grupos escolhidos") end
T.eq(RSS.headlines(dir, {}, 3), nil, "nenhum grupo: nada")
RSS.invalidate()
T.eq(RSS.headlines(dir, { Cidade = true }, 3, true), nil, "no bloqueio, sem nada na memória: não lê o disco")
T.ok(RSS.headlines(dir, { Cidade = true }, 3) ~= nil, "fora do bloqueio, lê e guarda na memória")
T.eq(RSS.headlines(dir, { Cidade = true }, 3, true)[1].title, "Chuva forte até domingo", "e o bloqueio usa a da memória")

---------------------------------------------------------------------------
T.suite("7.0.5: no Almanaque (tela de descanso e painel)")
plug:setSetting("news_groups", { "Cidade" })
plug:applyMode("almanac", nil, "lock")
plug:applyMode("almanac", nil, "panel")
T.eq(plug:getSetting("almanac_news"), true, "ligada de início")
local ctx = plug:buildContext("screensaver")
T.eq(ctx.template, "almanac", "tela de descanso no Almanaque")
T.eq(ctx.news_headlines and ctx.news_headlines[1].title, "Chuva forte até domingo", "as manchetes vão junto")
local view = V.build(ctx)
local txt = textsOf(view)
T.ok(txt:find("MANCHETES", 1, true) ~= nil, "o bloco aparece")
T.ok(txt:find("Chuva forte até domingo", 1, true) ~= nil, "com a manchete")
T.ok(txt:find("Jornal Exemplo", 1, true) ~= nil, "e o feed")
-- no bloqueio, sem tocar no disco
Safe.locking = true
local okl, lctx = pcall(plug.buildContext, plug, "screensaver")
Safe.locking = false
T.ok(okl and lctx.news_headlines ~= nil, "no bloqueio, da memória")
local pctx = plug:buildContext("standby")
pctx.pages, pctx.page = V.PAGES, "today"
T.ok(textsOf(V.build(pctx)):find("MANCHETES", 1, true) ~= nil, "no painel, no Almanaque também")
-- a opção
plug:setSetting("almanac_news", false)
ctx = plug:buildContext("screensaver")
T.eq(ctx.news_headlines, nil, "desligada: sem manchetes")
T.ok(textsOf(V.build(ctx)):find("MANCHETES", 1, true) == nil, "e sem o bloco")
plug:setSetting("almanac_news", nil)
-- outros modos: nada
plug:applyMode("calm", nil, "lock")
T.eq(plug:buildContext("screensaver").news_headlines, nil, "só no Almanaque")
-- sem grupos escolhidos: nada
plug:applyMode("almanac", nil, "lock")
plug:setSetting("news_groups", nil)
T.eq(plug:buildContext("screensaver").news_headlines, nil, "sem grupos de notícias: nada")
-- os Ajustes
plug:setSetting("news_groups", { "Cidade" })
local Panels = require("repouso_panels")
local found = false
for _, r in ipairs(Panels.panelSettingsRows(plug, "today")) do
    if r.group == "almanac" and r.label:find("Manchetes", 1, true) then found = true; r.toggle() end
end
T.ok(found, "opção nos Ajustes da página Hoje")
T.eq(plug:getSetting("almanac_news"), false, "o toque desliga")
local found2 = false
local real_groups = RSS.groups
RSS.groups = function() return { { title = "Cidade", feeds = {} } } end
local news_rows = Panels.panelSettingsRows(plug, "news")
RSS.groups = real_groups
for _, r in ipairs(news_rows) do
    if r.label:find("Manchetes no Almanaque", 1, true) then found2 = true; r.toggle() end
end
T.ok(found2, "e na página Notícias")
T.eq(plug:getSetting("almanac_news"), true, "liga de novo")

plug:setSetting("news_groups", nil)
plug:setSetting("almanac_news", nil)
plug:setSetting("ics_dir", real_dir)
plug:applyMode("full")
RSS.invalidate()
os.execute("rm -rf '" .. dir .. "'")
