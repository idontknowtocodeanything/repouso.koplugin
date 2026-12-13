-- 4.8.3: nada empurra as abas ou o rodapé para a borda de baixo.
local T = require("testlib")
require("stubs")
local V = require("repouso_view")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)

-- soma das alturas dos filhos da coluna principal (o que vai na tela)
local function column(view)
    local w = view
    for _ = 1, 6 do
        if type(w) ~= "table" then return nil end
        if w.align == "left" and #w > 3 then return w end
        w = w[1]
    end
end

T.suite("4.8.3: o conteúdo cabe acima das abas")
for _, mode in ipairs({ "standby", "screensaver" }) do
    local ctx = plug:buildContext(mode)
    ctx.reading_cards = true
    ctx.stats = { today_secs = 1080, streak = 6, today_pages = 17, avg7_secs = 780, week_days = { true, true, false, true, true, true, true } }
    ctx.current_book = { file = "/b/1.epub", title = "Livro A com um título bem comprido que ocupa duas linhas", author_text = "Autora A", percent = 0.3, series_text = "2 de 5 · Saga", left_text = "~2 h" }
    ctx.books = { { file = "/b/2.epub", title = "Livro B", author_text = "Autor B", reason = "Quero ler" },
                  { file = "/b/3.epub", title = "Livro C", author_text = "Autor C", reason = "Mesmo autor" } }
    ctx.show_covers = true
    ctx.lock_hint = mode == "screensaver" and "Aperte o botão para desbloquear" or nil
    ctx.events = {}
    for i = 1, 30 do ctx.events[i] = { title = "Evento " .. i, start = ctx.now + i * 3600, stop = ctx.now + i * 3600 + 1800 } end
    local v = V.build(ctx)
    local col = column(v)
    T.ok(col ~= nil, "coluna encontrada (" .. mode .. ")")
    if col then
        local sum = 0
        for _, w in ipairs(col) do sum = sum + w:getSize().h end
        local margin = math.floor(600 * 0.06)
        T.ok(sum <= 800 - 2 * margin, string.format("cabe na altura útil (%s: %d px)", mode, sum))
    end
end

T.suite("4.8.3: remonta mais curto quando passa")
local ctx = plug:buildContext("standby")
ctx._shrink, ctx._shrink_pass = 5000, 2
local ok = pcall(V.build, ctx)
T.ok(ok, "agenda sem espaço nenhum não quebra o painel")
