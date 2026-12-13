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

T.suite("4.8.4: sem framework, o serviço do bloqueio volta ao acordar")
local orig_getenv, orig_popen = os.getenv, io.popen
os.getenv = function(k) if k == "STOP_FRAMEWORK" then return "yes" end return orig_getenv(k) end -- luacheck: ignore
local Device = require("device")
local orig_isk = Device.isKindle
Device.isKindle = function() return true end
local probe = "com.lab126.powerd\n"
io.popen = function() return { read = function() return probe end, close = function() end } end -- luacheck: ignore
local registered = {}
package.loaded["liblipclua"] = { init = function(name)
    registered.name = name
    return { register_int_property = function(_, prop) registered.prop = prop; return {} end,
             close = function() registered.closed = true end }
end }
T.eq(Main.keepFrameworkFlag(), "recriado", "sumiu: recria")
T.eq(registered.name, "com.lab126.kaf", "com o nome do framework")
T.eq(registered.prop, "frameworkStarted", "e a marca de framework iniciado")
probe = "com.lab126.kaf\ncom.lab126.powerd\n"
T.eq(Main.keepFrameworkFlag(), "presente", "presente: não mexe")
Main.releaseFrameworkFlag()
T.ok(registered.closed, "solta o nosso antes de dormir")
probe = ""
T.eq(Main.keepFrameworkFlag(), "sem lipc-probe", "sem como conferir: não arrisca")
os.getenv, io.popen, Device.isKindle = orig_getenv, orig_popen, orig_isk -- luacheck: ignore
T.eq(Main.keepFrameworkFlag(), "com framework", "com framework: nada")
