-- 4.7: séries e livros do Calibre.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local BA = require("repouso_bookadvisor")

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)

T.suite("4.7: séries")
T.eq(BA.seriesText({ series = "" }), nil, "sem série")
T.eq(BA.seriesText({ series = "Saga" }), "Saga", "série sem número")
T.eq(BA.seriesText({ series = "Saga", series_index = 3 }), "nº 3 · Saga", "sem o total")
BA._series_total = { saga = 5 }
T.eq(BA.seriesText({ series = "Saga", series_index = 3 }), "3 de 5 · Saga", "com o total")
T.eq(BA.seriesText({ series = "Saga", series_index = 2.5 }), "2.5 de 5 · Saga", "número fracionado")
T.eq(BA.seriesText({ series = "Saga", series_index = 5 }), "nº 5 · Saga", "último conhecido: sem 'de'")

local B = S.dir .. "/v47books"
local inbox = B .. "/calibre"
os.execute("mkdir -p '" .. inbox .. "/Autora'")
local function book(path, info)
    S.write(path, "x")
    S.bookinfo[path] = info
end
book(B .. "/s1.epub", { title = "Um", authors = "Rita", series = "Ciclo", series_index = 1 })
book(B .. "/s2.epub", { title = "Dois", authors = "Rita", series = "Ciclo", series_index = 2 })
book(B .. "/s3.epub", { title = "Três", authors = "Rita", series = "Ciclo", series_index = 3 })
book(B .. "/s5.epub", { title = "Cinco", authors = "Rita", series = "Ciclo", series_index = 5 })
book(B .. "/outro.epub", { title = "Outro", authors = "Zeca" })
for i = #S.history, 1, -1 do S.history[i] = nil end
S.history[1] = { file = B .. "/s1.epub", time = os.time() - 50 }
S.sidecars[B .. "/s1.epub"] = { summary = { status = "complete" }, percent_finished = 1 }
BA.invalidate()
local sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
T.ok(sug[1] and sug[1].file == B .. "/s2.epub", "primeiro: o próximo volume da série")
T.ok(sug[1] and sug[1].reason == "Próximo da série: 2 de 5 · Ciclo", "motivo com a posição na série")
T.eq(BA.getMeta(B .. "/s3.epub").series_text, "3 de 5 · Ciclo", "o livro atual também mostra a posição")

T.suite("4.7: livros que chegaram do Calibre")
book(inbox .. "/Autora/novo1.epub", { title = "Novo 1", authors = "Autora" })
book(inbox .. "/Autora/novo2.epub", { title = "Novo 2", authors = "Autora" })
-- datas explícitas (os testes também rodam com o relógio deslocado)
lfs.touch(inbox .. "/Autora/novo2.epub", os.time() - 60, os.time() - 60)
lfs.touch(inbox .. "/Autora/novo1.epub", os.time() - 3600, os.time() - 3600)
for _, f in ipairs({ "s1", "s2", "s3", "s5" }) do lfs.touch(B .. "/" .. f .. ".epub", os.time() - 20 * 86400, os.time() - 20 * 86400) end
lfs.touch(B .. "/outro.epub", os.time() - 30 * 86400, os.time() - 30 * 86400)
S.settings.inbox_dir = inbox
BA.invalidate()
sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
local cal
for _, s in ipairs(sug) do if s.reason and s.reason:find("Calibre", 1, true) then cal = s end end
T.ok(cal and cal.file == inbox .. "/Autora/novo2.epub", "o mais novo do Calibre entre as sugestões")
T.eq(cal and cal.reason, "Chegaram 2 do Calibre", "quantos chegaram")
T.eq(sug[1].file, B .. "/s2.epub", "a série continua em primeiro")
lfs.touch(inbox .. "/Autora/novo2.epub", os.time() - 10 * 86400, os.time() - 10 * 86400)
BA.invalidate()
sug = BA.suggest{ home_dir = B, count = 3, source = "algo" }
cal = nil
for _, s in ipairs(sug) do if s.reason and s.reason:find("Calibre", 1, true) then cal = s end end
T.eq(cal and cal.reason, "Chegou do Calibre", "um só nos últimos 7 dias")
S.settings.inbox_dir = B .. "/nao-existe"
T.eq(BA.calibreInbox(), nil, "pasta do Calibre apagada: ignora")
S.settings.inbox_dir = nil
BA.invalidate()

T.suite("4.7: painel com série no livro atual")
local V = require("repouso_view")
local ctx = plug:buildContext("standby")
ctx.current_book = { file = B .. "/s3.epub", title = "Três", author_text = "Rita", series_text = "3 de 5 · Ciclo", percent = 0.4 }
for _, covers in ipairs({ true, false }) do
    ctx.show_covers = covers
    local okv, view = pcall(V.build, ctx, 600, 800)
    T.ok(okv, "monta " .. (covers and "com capas" or "em lista") .. (okv and "" or (": " .. tostring(view))))
    if okv then
        local okp, err = pcall(view.paintTo, view, {}, 0, 0)
        T.ok(okp, "pinta " .. (covers and "com capas" or "em lista") .. (okp and "" or (": " .. tostring(err))))
    end
end
