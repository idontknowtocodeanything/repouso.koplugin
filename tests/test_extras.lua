-- Estatísticas, contagem regressiva e trecho do dia.
local T = require("testlib")
local S = require("stubs")
local Extras = require("repouso_extras")

T.suite("sequência de leitura")
local now = os.time{ year = 2026, month = 12, day = 12, hour = 9 }
local days = { ["2026-12-12"] = true, ["2026-12-11"] = true, ["2026-12-10"] = true, ["2026-12-08"] = true }
T.eq(Extras.Stats.streak(days, now), 3, "hoje + 2 dias anteriores")
days["2026-12-12"] = nil
T.eq(Extras.Stats.streak(days, now), 2, "sem leitura hoje conta a partir de ontem")
T.eq(Extras.Stats.streak({}, now), 0, "nenhum dia")
T.eq(Extras.Stats.formatDuration(30), "< 1 min", "menos de um minuto")
T.eq(Extras.Stats.formatDuration(42 * 60), "42 min", "minutos")
T.eq(Extras.Stats.formatDuration(2 * 3600 + 10 * 60), "2 h 10", "horas e minutos")
T.eq(Extras.Stats.get{ db_path = S.dir .. "/nao-existe.sqlite3" }, nil, "sem banco: nil")

T.suite("trecho do dia")
local B = S.dir .. "/books/"
local function ds(data) return { readSetting = function(_, k) return data[k] end } end
local texts = Extras.Highlight.fromDocSettings(ds{ annotations = {
    { text = "Curto", pos0 = "a" },
    { text = "Um trecho grifado longo o bastante para aparecer na tela.", pos0 = "a", drawer = "lighten" },
    { text = "Marcador de página sem posição, não é grifo nenhum aqui.", page = 3 },
} })
T.list(texts, { "Um trecho grifado longo o bastante para aparecer na tela." }, "só grifos com tamanho bom")
local old = Extras.Highlight.fromDocSettings(ds{ highlight = { [12] = { { text = "Formato antigo de grifo, ainda usado por livros velhos." } } } })
T.eq(#old, 1, "formato antigo")
S.sidecars[B .. "a.epub"] = { annotations = { { text = "A cidade só se revela a quem aceita cair nela.", pos0 = "x" } } }
local q = Extras.Highlight.today({ { file = B .. "a.epub" } },
    function() return { title = "Ruas", author_text = "M. D." } end,
    function(list) return list[1] end, true)
T.eq(q and q.title, "Ruas", "título do livro")
T.eq(q and q.text, "A cidade só se revela a quem aceita cair nela.", "texto")

T.suite("estatísticas (banco simulado)")
local db = S.dir .. "/settings/statistics.sqlite3"
S.write(db, "x")
local queries = {}
package.preload["lua-ljsqlite3/init"] = function()
    return { open = function()
        return {
            rowexec = function(_, sql)
                table.insert(queries, sql)
                if sql:find("FROM book WHERE md5 = 'abc123'", 1, true) then return 7 end
                -- 6.0.2: média por página como o SimpleUI (40 páginas, 90 s cada)
                if sql:find("sum(min(dur", 1, true) then return 40, 40 * 90 end
                if sql:find("count(DISTINCT page)", 1, true) then return 40 end
                if sql:find("id_book = 7", 1, true) then return 40 * 90 end -- 90 s por página
                if sql:find("sum(duration) FROM page_stat_data WHERE start_time", 1, true) then return 1500 end
            end,
            exec = function() return { { os.date("%Y-%m-%d"), os.date("%Y-%m-%d", os.time() - 86400) } } end,
            close = function() end,
        }
    end }
end
local st = Extras.Stats.get{ db_path = db, md5 = "abc123", page = 100, pages = 120 }
T.eq(st and st.today_secs, 1500, "tempo lido hoje")
T.eq(st and st.streak, 2, "dias seguidos")
T.eq(st and st.left_secs, math.floor(90 * 120 * (1 - 100 / 120)), "tempo restante como o SimpleUI: média × páginas × parte que falta")
local injected = false
Extras.Stats._cache_key = nil
Extras.Stats.get{ db_path = db, md5 = "x' OR 1=1 --", page = 1, pages = 9 }
for _, q in ipairs(queries) do if q:find("OR 1=1", 1, true) then injected = true end end
T.ok(not injected, "md5 é higienizado antes de ir para o SQL")

T.suite("estatísticas: bloqueio rápido")
Extras.Stats._cache_key = nil
Extras.Stats.get{ db_path = db, md5 = "abc123", page = 100, pages = 120 }
queries = {}
Extras.Stats._cache_key = nil
local st2 = Extras.Stats.get{ db_path = db, md5 = "abc123", page = 110, pages = 120 }
T.eq(#queries, 1, "página nova: só a consulta do tempo de hoje")
T.eq(st2 and st2.left_secs, math.floor(90 * 120 * (1 - 110 / 120)), "tempo restante segue a página atual")
T.eq(st2 and st2.streak, 2, "dias seguidos do cache do dia")
T.eq(st2 and st2.avg_daily_secs, math.floor((1500 + 1500) / 14), "ritmo = 2 semanas anteriores + hoje")
T.eq(st2 and st2.avg7_secs, math.floor((1500 + 1500) / 7), "média dos últimos 7 dias (hoje incluído)")
T.eq(st2 and st2.week_days and #st2.week_days, 7, "um dia por ponto da semana")
T.ok(st2 and st2.week_days[7] and st2.week_days[6] and not st2.week_days[5], "hoje e ontem com leitura")
T.eq(st2 and st2.today_pages, nil, "páginas de hoje só no painel")
queries = {}
Extras.Stats._cache_key = nil
local st3 = Extras.Stats.get{ db_path = db, cards = true }
T.ok(st3 and st3.today_pages ~= nil and #queries == 2, "painel com cartões: mais uma consulta (páginas de hoje)")
