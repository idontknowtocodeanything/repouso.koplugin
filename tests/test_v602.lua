-- 6.0.2: count equal to SimpleUI's (remaining time with the per-page
-- limit, days only with reading time, frozen days of the streak) and the
-- chapter of the characters when the table of contents has only a number.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Extras = require("repouso_extras")
local Stats = Extras.Stats

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("6.0.2: limite de tempo por página")
local real_grs = G_reader_settings
T.eq(Stats.maxSecPerPage(), 120, "padrão do plugin Estatísticas: 120 s")
G_reader_settings = { readSetting = function(_, k) if k == "statistics" then return { max_sec = 90 } end end }
T.eq(Stats.maxSecPerPage(), 90, "o valor escolhido no plugin Estatísticas")
G_reader_settings = real_grs

T.suite("6.0.2: tempo restante como o SimpleUI")
local day = os.date("%Y-%m-%d")
Stats._cache = { today_secs = 600, streak = 2 }
Stats._cache_key = day .. "|x"
Stats._books = { abcd = { at = os.time(), cap = 120, avg_time = 80 } }
local r = Stats.get({ cache_only = true, md5 = "abcd", pages = 300, percent = 0.62 })
T.eq(r and r.left_secs, math.floor(80 * 300 * (1 - 0.62)), "média × páginas × parte que falta")
r = Stats.get({ cache_only = true, md5 = "abcd", pages = 300, page = 150 })
T.eq(r and r.left_secs, math.floor(80 * 300 * (1 - 150 / 300)), "sem a porcentagem: a página")
r = Stats.get({ cache_only = true, md5 = "abcd", pages = 300, percent = 1 })
T.eq(r and r.left_secs, nil, "livro no fim: nada")
Stats._books.abcd.avg_time = nil
r = Stats.get({ cache_only = true, md5 = "abcd", pages = 300, percent = 0.5, live_avg = 40 })
T.eq(r and r.left_secs, 6000, "sem a média do banco: a do plugin Estatísticas")
Stats._cache, Stats._cache_key, Stats._books = nil, nil, {}

T.suite("6.0.2: dias congelados do SimpleUI")
package.loaded["infra/stats/sui_stats_streak"] = { getFrozenDatesInRange = function() return { "2026-12-01" } end }
T.list(Stats.simpleUIFrozen(), { "2026-12-01" }, "SimpleUI carregado: pergunta a ele")
package.loaded["infra/stats/sui_stats_streak"] = { getFrozenDatesInRange = function() error("mudou") end }
local okf, fl = pcall(Stats.simpleUIFrozen)
T.ok(okf and type(fl) == "table", "erro no SimpleUI: sem quebrar")
package.loaded["infra/stats/sui_stats_streak"] = nil
local sdir = S.dir .. "/settings/simpleui"
os.execute("mkdir -p '" .. sdir .. "'")
S.write(sdir .. "/sui_settings.lua", 'return { ["simpleui_streak_frozen_dates"] = { "2026-12-03", "lixo", "2026-12-05" } }')
T.list(Stats.simpleUIFrozen(), { "2026-12-03", "2026-12-05" }, "sem o SimpleUI carregado: lê o arquivo dele (só datas válidas)")
S.write(sdir .. "/sui_settings.lua",
    'return { ["simpleui_streak_mode"] = "real", ["simpleui_streak_frozen_dates"] = { "2026-12-03" } }')
T.list(Stats.simpleUIFrozen(), {}, "modo só dias reais: nenhum")
os.remove(sdir .. "/sui_settings.lua")
T.list(Stats.simpleUIFrozen(), {}, "sem SimpleUI: nenhum")

T.suite("6.0.2: sequência com dias congelados")
local now = os.time{ year = 2026, month = 12, day = 12, hour = 21 }
local function k(back) return os.date("%Y-%m-%d", now - back * 86400) end
local queries = {}
package.loaded["lua-ljsqlite3/init"] = nil
package.preload["lua-ljsqlite3/init"] = function()
    return { open = function()
        return {
            rowexec = function(_, sql)
                queries[#queries + 1] = sql
                if sql:find("sum(duration) FROM page_stat_data WHERE start_time >= ", 1, true)
                    and not sql:find("AND start_time <", 1, true) then return 1200 end
                return 0
            end,
            exec = function(_, sql)
                queries[#queries + 1] = sql
                if sql:find("SELECT DISTINCT date", 1, true) then
                    -- yesterday and the day before read; 3 days ago frozen; 4 and 5 read
                    return { { k(1), k(2), k(4), k(5), k(40), k(41), k(42), k(43) } }
                end
            end,
            close = function() end,
        }
    end }
end
local db = S.dir .. "/settings/statistics.sqlite3"
S.write(db, "x")
package.loaded["infra/stats/sui_stats_streak"] = { getFrozenDatesInRange = function() return { k(3) } end }
Stats._day, Stats._cache_key = nil, nil
local st = Stats.get({ db_path = db, now = now })
T.eq(st and st.streak, 6, "o dia congelado liga a sequência (hoje + 5)")
T.ok(st and st.week_frozen and st.week_frozen[4] == true and st.week_days[4] == false, "o ponto do dia congelado é vazado")
local dq = false
for _, q in ipairs(queries) do if q:find("SELECT DISTINCT date", 1, true) and q:find("duration > 0", 1, true) then dq = true end end
T.ok(dq, "dias de leitura só com tempo de leitura (como o SimpleUI)")
local sk = Stats.streaks(now)
T.eq(sk and sk.current, 6, "janela Sequência: a mesma")
T.eq(sk and sk.best, 6, "a maior de todo o histórico")
T.eq(sk and sk.last30, 5, "dias com leitura nos 30: sem o congelado")
T.ok(sk and sk.frozen and sk.frozen[k(3)], "congelados à parte para a janela")
package.loaded["infra/stats/sui_stats_streak"] = { getFrozenDatesInRange = function() return {} end }
Stats._cache_key = nil
st = Stats.get({ db_path = db, now = now })
T.eq(st and st.streak, 3, "sem o congelado: hoje + 2")
package.loaded["infra/stats/sui_stats_streak"] = nil
Stats._day, Stats._cache, Stats._cache_key = nil, nil, nil

T.suite("6.0.2: janela Sequência e cartão com o dia congelado")
local Panels = require("repouso_panels")
local V = require("repouso_view")
local c = V.palette(false)
local days = { [k(0)] = true, [k(1)] = true, [k(3)] = true }
local items = Panels.streakItems(400, c, { current = 4, best = 4, last30 = 2, days = days, frozen = { [k(3)] = true } }, now)
local function has(w, s, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return false end
    seen[w] = true
    if type(w.text) == "string" and w.text:find(s, 1, true) then return true end
    for _, ch in ipairs(w) do if has(ch, s, seen) then return true end end
    return false
end
T.ok(has(items, "vazado = dia congelado"), "legenda do dia congelado")
local plain = Panels.streakItems(400, c, { current = 1, best = 1, last30 = 1, days = { [k(0)] = true } }, now)
T.ok(not has(plain, "vazado"), "sem congelados: sem legenda")
local cards = V.readingCards({ now = now, stats = { today_secs = 600, streak = 4,
    week_days = { false, false, false, false, true, false, true },
    week_frozen = { false, false, false, true, false, false, false } } }, 560)
T.ok(cards and pcall(function() cards:paintTo({}, 0, 0) end), "cartão Sequência com ponto vazado pinta")

T.suite("6.0.2: capítulo dos personagens")
local function person(name, chap) return { name = name, desc = "x.", states = { { chapter_index = chap } } } end
local xray = {
    characters = { person("Ana", 1) },
    getCurrentDocPage = function() return 10 end,
    getCurrentChapterIndex = function() return 1 end,
    isEntityVisibleAtCurrentPosition = function() return true end,
    resolveEntityState = function(_, e) return "papel", "status", e.desc end,
}
local real_reading = plug.isReading
plug.isReading = function() return true end
local function whereFor(title)
    plug.ui = { xray = xray, document = { file = "/l/livro.epub" },
        toc = { getTocTitleByPage = function() return title end }, menu = plug.ui.menu }
    Main._xray_people = nil
    plug:prepareXrayPeople()
    return Main._xray_people and Main._xray_people.where
end
T.eq(whereFor("1"), "cap. 1", "título só com número: cap. 1")
T.eq(whereFor(" 12. "), "cap. 12", "número com ponto")
T.eq(whereFor("iv"), "cap. IV", "numeral romano")
T.eq(whereFor("Capítulo 3"), "Capítulo 3", "título com palavras: como está")
T.eq(whereFor("Vida"), "Vida", "palavra que não é numeral romano fica")
T.eq(whereFor("Mil"), "Mil", "palavra só com letras romanas (Mil) fica")
T.eq(whereFor("Civil"), "Civil", "Civil fica")
T.eq(whereFor("XIV"), "cap. XIV", "XIV")
T.eq(whereFor("Mix"), "Mix", "maiúsculas e minúsculas misturadas: palavra")
T.eq(whereFor("mix"), "mix", "minúsculas com c, d ou m: palavra")
T.eq(whereFor("xii"), "cap. XII", "minúsculas i v x l: numeral")
plug.isReading = real_reading
plug.ui.xray, plug.ui.document, plug.ui.toc = nil, nil, nil
Main._xray_people, Main._xray_status, Main._xray_status_file = nil, nil, nil

T.suite("6.0.2: Caixa de entrada e Algum dia do Mindwtr")
local Mindwtr = require("repouso_mindwtr")
local now_m = os.time{ year = 2026, month = 12, day = 14, hour = 10 }
local mw = {
    { title = "Antiga na entrada", status = "inbox", due = "", start = "" },
    { title = "Próxima", status = "next", due = "", start = "" },
    { title = "Entrada com prazo", status = "inbox", due = "2026-12-20", start = "" },
    { title = "Um dia", status = "someday", due = "", start = "" },
    { title = "Entrada em foco", status = "inbox", due = "", start = "", focused = true },
    { title = "Esperando", status = "waiting", due = "", start = "" },
    { title = "Entrada futura", status = "inbox", due = "", start = "2026-12-30" },
    { title = "Nova na entrada", status = "inbox", due = "", start = "" },
}
local msel = Mindwtr.select(mw, now_m)
T.eq(#msel.inbox, 2, "caixa de entrada: sem prazo, sem foco e já começada")
T.eq(msel.inbox[1].title, "Nova na entrada", "a mais nova primeiro")
T.eq(msel.focus[1].title, "Entrada em foco", "em foco fica no foco (sem repetir)")
Mindwtr.selectMore(mw, msel, now_m)
T.eq(#msel.later, 1, "com prazo depois de hoje: próximos prazos")
T.eq(msel.later[1].title, "Entrada com prazo", "e não na caixa de entrada")
T.eq(#msel.someday, 1, "algum dia")
T.eq(#msel.waiting, 1, "aguardando")
local seen = {}
local dup = false
for _, g in ipairs({ msel.focus, msel.today, msel.inbox, msel.next, msel.later, msel.waiting, msel.someday }) do
    for _, it in ipairs(g) do if seen[it.title] then dup = true end; seen[it.title] = true end
end
T.ok(not dup, "nenhuma tarefa em duas listas")
T.ok(not seen["Entrada futura"], "começa depois: fica de fora")

local Popup = require("repouso_popup")
local pc = V.palette(false)
local labels = {}
local function scanLabels(w)
    if type(w) ~= "table" then return end
    if type(w.text) == "string" then labels[#labels + 1] = w.text end
    for _, ch in ipairs(w) do scanLabels(ch) end
    if w.widget then scanLabels(w.widget) end
end
for _, it in ipairs(Panels.taskItems(Popup.contentWidth(), pc, msel, now_m)) do scanLabels(it) end
local joined = table.concat(labels, "\n")
for _, l in ipairs({ "FOCO", "CAIXA DE ENTRADA", "PRÓXIMAS AÇÕES", "PRÓXIMOS PRAZOS", "AGUARDANDO", "ALGUM DIA" }) do
    T.ok(joined:find(l, 1, true), "janela Tarefas mostra " .. l)
end
T.ok(joined:find("Nova na entrada", 1, true), "a tarefa nova aparece na janela")

T.suite("6.0.2: + Nova com um toque")
plug.mindwtrConfigured = function() return false end
S.shown = {}
Panels.newTask(plug)
T.ok(S.shown[1] and S.shown[1].buttons and S.shown[1].buttons[1].text == "Conectar o Mindwtr ›", "7.26: sem Mindwtr: a janela com o botão que conecta")
plug.mindwtrConfigured = function() return true end
plug.mindwtrSource = function() return "https://dav.exemplo/mw/", "u", "p" end
plug:setSetting("mindwtr_queue", nil)
-- without Wi-Fi: goes straight to the queue, without the "Enviar depois / Ligar Wi-Fi" question
S.shown = {}
Panels.mindwtrWrite(plug, "nova tarefa", function() return true end, "ok", "falhou: ",
    { op = "add", title = "Ligar para o banco", auto = true, quiet = true })
local Queue = require("repouso_mwqueue")
T.eq(#Queue.list(plug), 1, "sem Wi-Fi: guardada na fila sem perguntar")
local asked = false
for _, w in ipairs(S.shown) do if w.ok_text then asked = true end end
T.ok(not asked, "nenhuma confirmação a mais")
local pend = Panels.pendingInbox(plug)
T.eq(#pend, 1, "a nova da fila aparece como item da Caixa de entrada")
T.ok(pend[1].pending and pend[1].title == "Ligar para o banco", "marcada como esperando o Wi-Fi")
plug:setSetting("mindwtr_queue", nil)
local SUI = require("repouso_simpleui")
local has_new = false
for _, a in ipairs(SUI.ACTIONS) do if a.id == "repouso_new_task" then has_new = true end end
T.ok(has_new, "ação rápida do SimpleUI: Nova tarefa")
T.eq(type(plug.onRepousoNewTask), "function", "ação para gesto: nova tarefa")

T.suite("6.0.2: página Tarefas do painel")
local VP = require("repouso_view")
local tctx = { mode = "standby", now = now_m, task_list = msel }
local pg = VP._PAGE_BUILDERS and VP._PAGE_BUILDERS.tasks
T.ok(pg ~= nil, "página Tarefas existe")
if pg then
    local okp, page = pcall(pg, tctx, 560, 500)
    T.ok(okp, "monta a página")
    labels = {}
    if okp then scanLabels(page) end
    joined = table.concat(labels, "\n")
    T.ok(joined:find("+ Tarefa", 1, true), "+ Tarefa no alto da página (7.3: era + Nova tarefa)")
    T.ok(joined:find("CAIXA DE ENTRADA", 1, true), "caixa de entrada no painel")
end

T.suite("6.0.2: frases dos personagens sem reticências")
local fit = VP.fitPhrase
local ff = require("ui/font"):getFace("cfont", 20)
T.eq(fit("Curta.", ff, 1000), "Curta", "cabe: inteira, sem o ponto final")
local long = "Pescador do rio, irmão de Ana, que guarda o barco da família desde a enchente"
local got = fit(long, ff, 200)
T.ok(got and not got:find("…", 1, true) and not got:find("%.%.%."), "nunca põe reticências")
T.ok(got and long:sub(1, #got) == got, "um começo da frase")
T.ok(got and not got:match("[,;:]$"), "sem vírgula pendurada no fim")
local w2 = fit("Amiga da avó e do avô — mora na ilha", ff, 1000)
T.eq(w2, "Amiga da avó e do avô — mora na ilha", "inteira quando cabe")
local cut = fit("Conhece o AVÓ — e mais coisas que não cabem aqui de jeito nenhum mesmo", ff, 150)
T.ok(cut == nil or cut:find("^Conhece"), "corta na parte certa")
T.ok(cut == nil or not cut:find("[\128-\191]$") or cut:find("Ó$"), "não deixa letra acentuada pela metade")
local dang = fit("Mora perto do porto e da praça central da cidade velha", ff, 160)
T.ok(dang and not (dang:match(" do$") or dang:match(" e$") or dang:match(" da$")), "não termina em palavra solta (do, e, da)")
T.eq(fit("", ff, 100), nil, "vazio: nada")
for w = 60, 500, 20 do -- 7.26: the weather line beside the cover ended in "26° ·"
    local rain = fit("24° → 26° · chuva às 19h (70%)", ff, w)
    T.ok(rain == nil or not rain:find("·$"), "sem o ponto do meio solto no fim (" .. w .. ")")
end

T.suite("6.0.2: página de referência (número lógico)")
local BA = require("repouso_bookadvisor")
local Safe = require("repouso_safe")
local was_locking = Safe.locking
Safe.locking = false
BA._current_memo = nil
local ui_pm = {
    document = { file = "/l/livro.epub", getPageCount = function() return 412 end },
    getCurrentPage = function() return 200 end,
    view = { footer = { percent_finished = 200 / 412 } },
    pagemap = { wantsPageLabels = function() return true end,
        getCurrentPageLabel = function() return "153" end, getLastPageLabel = function() return "320" end },
}
local okc, cur = pcall(BA.current, ui_pm)
T.ok(okc and cur, "livro atual")
if okc and cur then
    T.eq(cur.page_label, "153", "página lógica (a do livro impresso)")
    T.eq(cur.pages_label, "320", "total lógico")
    T.eq(cur.page, 200, "a página da tela continua para porcentagem e tempo")
    T.eq(cur.pages, 412, "o total da tela também")
end
ui_pm.pagemap.wantsPageLabels = function() return false end
BA._current_memo = nil
okc, cur = pcall(BA.current, ui_pm)
T.ok(okc and cur and cur.page_label == nil, "páginas de referência desligadas: sem número lógico")
BA._current_memo = nil
Safe.locking = was_locking
