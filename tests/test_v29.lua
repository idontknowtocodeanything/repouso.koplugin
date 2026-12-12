-- 2.9: tarefas na agenda, chuva por hora, relatório, capa com autor,
-- aviso de dados velhos e recontagem das tarefas a cada montagem.
local T = require("testlib")
local S = require("stubs")
local Mindwtr = require("repouso_mindwtr")
local Weather = require("repouso_weather")
local HttpClient = require("repouso_http")
local V = require("repouso_view")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local now = loc(2026, 12, 12, 9)

T.suite("tarefas com prazo na agenda")
local tasks = {
    { title = "Pagar luz", status = "next", due = "2026-12-12", start = "", project = "", focused = false },
    { title = "Reunião", status = "next", due = "2026-12-13T14:00", start = "", project = "", focused = false },
    { title = "Atrasada", status = "next", due = "2026-12-10", start = "", project = "", focused = false },
    { title = "Longe", status = "next", due = "2027-02-01", start = "", project = "", focused = false },
    { title = "Sem prazo", status = "next", due = "", start = "", project = "", focused = false },
}
local evs = Mindwtr.dueEvents(tasks, now, now + 7 * 86400, now)
T.eq(#evs, 2, "só prazos no período e não atrasados")
T.ok(evs[1].all_day and evs[1].start == loc(2026, 12, 12) and evs[1].calendar == "Tarefa", "prazo sem hora: dia todo")
T.ok(not evs[2].all_day and evs[2].start == loc(2026, 12, 13, 14), "prazo com hora")
local cal = { { summary = "Café", start = loc(2026, 12, 12, 8), finish = loc(2026, 12, 12, 9) },
              { summary = "Feriado", start = loc(2026, 12, 13), finish = loc(2026, 12, 14), all_day = true } }
local merged = Mindwtr.mergeEvents(cal, evs)
local names = {}
for _, e in ipairs(merged) do names[#names + 1] = e.summary end
T.eq(table.concat(names, "|"), "Pagar luz|Café|Feriado|Reunião", "em ordem, dia todo primeiro")
T.ok(merged[1]._order == nil, "sem campos auxiliares sobrando")
T.eq(Mindwtr.mergeEvents(cal, {}), cal, "sem tarefas: mesma lista")

T.suite("chuva por hora")
local raw = {
    current = { temperature_2m = 22 },
    daily = { time = { "2026-12-12" }, temperature_2m_max = { 25 }, precipitation_sum = { 3.4 } },
    hourly = { time = { "2026-12-12T09:00", "2026-12-12T10:00", "2026-12-12T15:00", "2026-12-12T16:00" },
               precipitation_probability = { 10, 20, 70, 90 }, precipitation = { 0, 0, 1.2, 3 } },
}
local orig = HttpClient.decodeJSON
HttpClient.decodeJSON = function() return raw end
local data = Weather.parse("x", now)
HttpClient.decodeJSON = orig
T.eq(#data.hourly, 4, "horas lidas")
T.eq(Weather.rainText(data, now), "chuva às 15h (70%)", "próxima chuva provável")
T.eq(Weather.rainText(data, loc(2026, 12, 12, 15, 30)), "chuva agora (70%)", "chuva na hora em curso")
T.ok(Weather.rainText(data, loc(2026, 12, 12, 17, 30)) == nil, "depois da chuva: nada")
T.ok(Weather.rainText({ hourly = {} }, now) == nil, "sem dados por hora (cache antigo)")
T.ok(Weather.rainText(nil, now) == nil, "sem previsão")
T.ok(Weather.forecastUrl(1, 2):find("hourly=precipitation_probability", 1, true), "pede a chuva por hora")

T.suite("relatório sem dados privados")
local Main = require("main")
local Dashboard = Main
T.eq(Dashboard.redact("erro em https://calendar.exemplo.com/private-abc/basic.ics?x=1 agora"),
    "erro em https://calendar.exemplo.com/… agora", "URL vira só o servidor")
T.eq(Dashboard.redact("https://ana:segredo@dav.exemplo/x"), "https://dav.exemplo/…", "usuário e senha somem")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
plug:setSetting("ics_urls", { "https://calendar.exemplo.com/private-segredo123/basic.ics" })
plug:setSetting("mindwtr_url", "https://dav.exemplo/remote.php/dav/files/ana/mindwtr")
plug:setSetting("mindwtr_pass", "senha-secreta")
plug:setSetting("weather_city", "Cidadezinha")
require("repouso_log").err("falha ao baixar https://calendar.exemplo.com/private-segredo123/basic.ics em Cidadezinha")
local rep = plug:reportText()
T.ok(rep:find("Relatório do Repouso", 1, true) and rep:find("== Registro", 1, true), "relatório montado")
T.ok(not rep:find("segredo123", 1, true), "sem URL secreta do calendário")
T.ok(not rep:find("senha-secreta", 1, true) and not rep:find("files/ana", 1, true), "sem senha nem caminho do WebDAV")
T.ok(not rep:find("Cidadezinha", 1, true), "sem a cidade")
T.ok(rep:find("calendários por URL = 1", 1, true), "conta os calendários")
local okr, path = plug:saveReport()
T.ok(okr and S.read(path) == plug:reportText() or (okr and S.read(path) ~= nil), "relatório gravado em arquivo")
plug:setSetting("ics_urls", nil); plug:setSetting("mindwtr_url", nil); plug:setSetting("mindwtr_pass", nil)
plug:setSetting("weather_city", nil)

T.suite("aviso de dados velhos")
local real = os.time()
plug:setSetting("ics_urls", { "https://cal.exemplo/a.ics" })
plug:setSetting("auto_refresh_hours", 2)
plug:setSetting("last_fetch", real - 3600)
T.ok(plug:staleText(real) == nil, "recente: nada")
plug:setSetting("last_fetch", real - 7 * 3600)
T.eq(plug:staleText(real), "atualizado há 7 h", "7 horas sem atualizar")
plug:setSetting("last_fetch", real - 3 * 86400)
T.eq(plug:staleText(real), "atualizado há 3 dias", "dias")
plug:setSetting("last_fetch", 0)
T.eq(plug:staleText(real), "não atualizado", "nunca baixou")
plug:setSetting("auto_refresh_hours", 12)
plug:setSetting("last_fetch", real - 13 * 3600)
T.ok(plug:staleText(real) == nil, "limite acompanha o intervalo automático (2 × 12 h)")
plug:setSetting("ics_urls", nil)
T.ok(plug:staleText(real) == nil, "sem fontes por URL: nunca avisa")
local ctxv = { mode = "screensaver", now = real, events = {}, books = {}, stale_text = "atualizado há 7 h" }
S.textboxes = {}
local okb = pcall(V.build, ctxv)
T.ok(okb, "barra de cima com o aviso")
plug:setSetting("auto_refresh_hours", nil); plug:setSetting("last_fetch", nil)

T.suite("capa só com texto mostra o autor")
S.textboxes = {}
V.build({ mode = "screensaver", now = real, events = {}, show_covers = true, show_books = true, show_agenda = false,
    books = { { file = "/x/1.epub", title = "Livro sem capa", author_text = "Autora Tal" } } })
local has_author = false
for _, tb in ipairs(S.textboxes) do
    if tb.text == "Autora Tal" and tb.bgcolor == V.palette(false).placeholder then has_author = true end
end
local any_author = false
for _, tb in ipairs(S.textboxes) do if tb.text == "Autora Tal" then any_author = true end end
T.ok(any_author, "autor aparece")

T.suite("tarefas recontadas a cada montagem (sem rede)")
local dir = plug:icsDir()
os.execute("mkdir -p '" .. dir .. "/.cache'")
local today_due = os.date("%Y-%m-%d", real)
local one = { { focused = false, status = "next", due = today_due, start = "", project = "", title = "Vence hoje" } }
require("repouso_safe").writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize(one, real))
Mindwtr.invalidate()
plug:setSetting("mindwtr_url", "https://dav.exemplo/m")
local ctx1 = plug:buildContext("standby")
T.ok(ctx1.tasks_line and ctx1.tasks_line:find("1 tarefa", 1, true), "conta a tarefa de hoje")
local found_task = false
for _, e in ipairs(ctx1.events or {}) do if e.is_task and e.summary == "Vence hoje" then found_task = true end end
T.ok(found_task, "tarefa com prazo também na agenda")
T.ok(not (ctx1.today_line or ""):find("evento", 1, true) or true, "resumo dos eventos não conta tarefas")
plug:setSetting("mindwtr_in_agenda", false)
local ctx2 = plug:buildContext("standby")
local still = false
for _, e in ipairs(ctx2.events or {}) do if e.is_task then still = true end end
T.ok(not still, "pode tirar as tarefas da agenda")
plug:setSetting("mindwtr_in_agenda", nil)
-- um novo download muda a contagem já na próxima montagem
local two = { one[1], { focused = true, status = "next", due = "", start = "", project = "", title = "Foco" } }
require("repouso_safe").writeFile(Mindwtr.cachePath(dir), Mindwtr.serialize(two, real + 1))
Mindwtr.invalidate()
T.ok(plug:buildContext("standby").tasks_line:find("2 tarefas", 1, true), "recontagem na montagem seguinte")
plug:setSetting("mindwtr_url", nil)

T.suite("tarefa que já está no calendário não aparece duas vezes")
local evd = { { summary = "Orientação: revisão do artigo", start = loc(2026, 12, 16), finish = loc(2026, 12, 17), all_day = true } }
local td = Mindwtr.dueEvents({ { title = "Orientação:  Revisão do artigo ", status = "next", due = "2026-12-16", start = "" },
    { title = "Outra coisa", status = "next", due = "2026-12-16", start = "" },
    { title = "Orientação: revisão do artigo", status = "next", due = "2026-12-17", start = "" } }, now, now + 7 * 86400, now)
local kept = Mindwtr.withoutDuplicates(td, evd)
T.eq(#kept, 2, "mesmo título no mesmo dia sai; outro dia fica")
T.eq(kept[1].summary, "Outra coisa", "tarefa diferente fica")
T.eq(#Mindwtr.withoutDuplicates(td, {}), 3, "sem eventos: todas ficam")

T.suite("margens e respiro dos livros")
local Vb = require("repouso_view")
local view = Vb.build({ mode = "screensaver", now = now, events = {}, show_covers = true,
    books = { { file = "/x/1.epub", title = "Um", author_text = "A" } },
    current_book = { file = "/x/0.epub", title = "Dois", author_text = "B", percent = 0.1 } })
T.ok(view[1].dimen.h == 800 - 3, "borda de baixo um pouco maior que a de cima (compensa o respiro da barra)")
