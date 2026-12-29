-- "Quero ler" list (collections / SimpleUI) and suggestions.
local T = require("testlib")
local S = require("stubs")
local B = S.dir .. "/books/"
for _, f in ipairs{ "Ana - Livro 1.epub", "Ana - Livro 2.epub", "sub/Bruno - Outro.pdf", "Carla - Novo.epub" } do
    S.write(B .. f, "x")
end
S.settings.home_dir = B
S.bookinfo[B .. "Ana - Livro 1.epub"] = { title = "Livro 1", authors = "Ana", series = "Saga", series_index = 1 }
S.bookinfo[B .. "Ana - Livro 2.epub"] = { title = "Livro 2", authors = "Ana", series = "Saga", series_index = 2 }
S.history[1] = { file = B .. "Ana - Livro 1.epub", time = os.time() - 100 }
S.sidecars[B .. "Ana - Livro 1.epub"] = { summary = { status = "complete" }, percent_finished = 1 }

local Tbr = require("repouso_tbr")
local BA = require("repouso_bookadvisor")

T.suite("lista Quero ler")
local files, label = Tbr.get(nil)
T.eq(label, nil, "sem lista, sem nome")
T.eq(#files, 0, "sem lista")
S.collections["Quero ler"] = { [B .. "sub/Bruno - Outro.pdf"] = { order = 2 }, [B .. "Carla - Novo.epub"] = { order = 1 } }
files, label = Tbr.get(nil)
T.eq(#files, 2, "coleção detectada pelo nome")
T.eq(label, "Coleção: Quero ler", "nome da coleção")
T.eq(files[1] and files[1]:match("[^/]+$"), "Carla - Novo.epub", "respeita a ordem da coleção")
for _, n in ipairs{ "To Be Read", "TBR", "Quero Ler", "para ler" } do
    T.ok(Tbr._isCollectionName(n), "nome reconhecido: " .. n)
end
T.ok(not Tbr._isCollectionName("Lidos"), "Lidos não é lista de leitura")

T.suite("sugestões")
local s = BA.suggest{ home_dir = B, count = 3, tbr = files, source = "auto" }
T.eq(s[1] and s[1].file, B .. "Carla - Novo.epub", "Quero ler vem primeiro")
local reasons = {}
for _, b in ipairs(s) do reasons[b.title] = b.reason end
T.ok(reasons["Livro 2"], "próximo da série aparece")
T.ok(not reasons["Livro 1"], "livro terminado não é sugerido")
BA.invalidate()
s = BA.suggest{ home_dir = B, count = 3, tbr = files, source = "tbr" }
T.eq(#s, 2, "só a lista")

T.suite("cache para a tela de descanso")
BA.invalidate()
local calls = 0
local orig = BA._compute
BA._compute = function(o) calls = calls + 1; return orig(o) end
local opts = { home_dir = B, count = 3, tbr = files, source = "auto" }
BA.suggest(opts)
BA.invalidate() -- e.g.: book closed
opts.allow_stale = true
local st = BA.suggest(opts)
T.eq(calls, 1, "com allow_stale não recalcula")
T.ok(#st > 0, "usa a última lista")
opts.allow_stale = nil
BA.suggest(opts)
T.eq(calls, 2, "sem allow_stale recalcula")
BA._compute = orig

T.suite("livro atual")
S.history[1] = { file = B .. "Carla - Novo.epub", time = os.time() }
S.sidecars[B .. "Carla - Novo.epub"] = { summary = { status = "reading" }, percent_finished = 0.25, doc_pages = 200 }
local cur = BA.current(nil)
T.eq(cur and cur.file, B .. "Carla - Novo.epub", "do histórico")
T.eq(cur and cur.page, 50, "página estimada")
local doc_ui = { document = { file = B .. "Ana - Livro 2.epub", getPageCount = function() return 300 end },
    getCurrentPage = function() return 30 end }
cur = BA.current(doc_ui)
T.eq(cur and cur.percent, 0.1, "documento aberto")
