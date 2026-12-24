-- 7.26: nada de trabalho repetido: o painel sem dado novo, as tarefas que não
-- mudaram e a memória depois de uma falha de rede.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Bg = require("repouso_bg")
local Mindwtr = require("repouso_mindwtr")

package.loaded["ui/network/manager"] = { isConnected = function() return true end, isWifiOn = function() return true end }
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
Dashboard.current = plug
local function drain(n)
    for _ = 1, n or 6 do Dashboard.busy_until = 0; S.runScheduled() end
end
drain()
plug:setSetting("update_check", false)
plug:setSetting("ics_urls", { "https://exemplo.org/a.ics" })
local real = { run = Bg.run, available = Bg.available }
local jobs = {}
Bg.available = function() return true end
Bg.run = function(_, _, done) jobs[#jobs + 1] = done; return { cancel = function() end } end

T.suite("7.26: painel aberto: sem dado novo, não se refaz")
do
    plug.standby_screen = nil
    plug:showStandby("teste")
    local scr, n = plug.standby_screen, 0
    scr.scheduleTick = function() end -- o próximo minuto não chega aqui
    require("ui/uimanager"):unschedule(scr._tick)
    drain()
    local render = scr.render
    scr.render = function(...) n = n + 1; return render(...) end
    local function half(age) -- o minuto 30, com calendários de `age` segundos
        plug:setSetting("last_fetch", os.time() - age)
        jobs, n, scr.minutes, scr._step = {}, 0, 29, 1
        scr:onTick(); Dashboard.busy_until = 0; drain(1)
    end
    half(60)
    T.ok(n == 1 and #jobs == 0, "nada velho: uma montagem, a do minuto")
    plug:setSetting("travel_mode", true)
    half(5 * 86400)
    T.ok(n == 1 and #jobs == 0, "modo viagem: idem")
    plug:setSetting("travel_mode", nil)
    half(5 * 86400)
    T.eq(#jobs, 1, "dados velhos: baixa")
    n = 0; jobs[1](true, { lines = {}, cal_ok = 1, files = true })
    for _ = 1, 4 do if n == 0 then drain(1) end end
    T.eq(n, 1, "chegou coisa nova: mostra na hora")
    half(5 * 86400)
    n = 0
    local shown
    local new = scr.onNewData
    scr.onNewData = function(self, fresh) shown = fresh; return new(self, fresh) end
    jobs[1](true, { lines = { "falhou" }, cal_ok = 0, has_error = true })
    drain(1); drain(1)
    T.eq(shown, false, "a rede falhou: a tela é avisada de que nada mudou")
    scr.onNewData = nil
    require("ui/uimanager"):close(scr)
    plug:setSetting("last_fetch", os.time())
    drain()
end
Bg.run, Bg.available = real.run, real.available

T.suite("7.26: rede que falha não apaga a memória")
-- as etapas de verdade, como no processo separado; `net(url)` responde
local Http = require("repouso_http")
local root = TESTDIR .. "/enxuto"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root)
plug:setSetting("tasks_source", "mindwtr"); plug:setSetting("mindwtr_url", "https://exemplo.org/m/data.json")
plug:setSetting("weather_lat", -10); plug:setSetting("weather_lon", -50); plug:setSetting("weather_city", "Vila Nova")
local answer, asked = nil, {}
local get, request = Http.get, Http.request
Http.get = function(url, accept, _, headers) asked[#asked + 1] = { url = url, h = headers or {} }; return answer(url, headers or {}, accept) end
Http.request = function(url, o) return Http.get(url, o and o.accept, 0, o and o.headers) end
plug:setSetting("bg_downloads", false) -- as etapas rodam aqui mesmo
local function run(silent, do_cal, do_weather) -- true: veio arquivo novo
    local fresh
    asked = {}
    plug:download(silent, do_cal, do_weather, function(f) fresh = f end)
    drain(8)
    return fresh
end
local function down() return nil, "HTTP 500", 500 end
do
    plug:setSetting("tasks_source", nil); plug:setSetting("mindwtr_url", nil)
    answer = down
    T.ok(run(true, "agenda", true) == false and #asked >= 2, "calendário e clima fora do ar: nada novo")
    answer = function(url, _, accept)
        if accept:find("calendar", 1, true) then
            return "BEGIN:VCALENDAR\nEND:VCALENDAR\n", nil, 200, { ETag = '"c1"' }
        end
        return nil, "HTTP 500", 500
    end
    T.eq(run(true, "agenda", false), true, "calendário baixado: novo")
    answer = function(_, h) return h["If-None-Match"] == '"c1"' and "" or nil, nil, 304 end
    T.eq(run(true, "agenda", false), false, "calendário igual (304): nada novo")
end

T.suite("7.26: tarefas do Mindwtr: só se mudou")
do
    local URL = "https://exemplo.org/m/data.json"
    plug:setSetting("ics_urls", {})
    plug:setSetting("weather_lat", nil); plug:setSetting("weather_lon", nil)
    plug:setSetting("tasks_source", "mindwtr"); plug:setSetting("mindwtr_url", URL)
    plug:setSetting("mindwtr_queue", nil)
    local decode = Http.decodeJSON
    local titles
    Http.decodeJSON = function(text)
        titles = text:match("^LISTA (.*)$")
        if not titles then return nil end
        local t = {}
        for name in titles:gmatch("%S+") do t[#t + 1] = { id = "id-" .. name, title = name, status = "next" } end
        return { tasks = t, projects = {} }
    end
    local body, tag, status = "LISTA pao cafe", { ETag = '"t1"' }, nil
    local function asks() return asked[#asked].h["If-None-Match"] or asked[#asked].h["If-Modified-Since"] end
    answer = function(_, h)
        if status then return nil, "HTTP " .. status, status end
        if tag and (h["If-None-Match"] or h["If-Modified-Since"]) and h["If-None-Match"] == tag.ETag
            and h["If-Modified-Since"] == tag["Last-Modified"] then return "", nil, 304, {} end
        return body, nil, 200, tag
    end
    local function names()
        local t = {}
        for _, x in ipairs(Mindwtr.load(root) or {}) do t[#t + 1] = x.title end
        table.sort(t)
        return table.concat(t, " ")
    end
    local function read(p) local f = io.open(p, "rb"); if not f then return nil end; local s = f:read("*a"); f:close(); return s end
    local function write(p, s) local f = io.open(p, "wb"); f:write(s); f:close() end
    local files = { Mindwtr.cachePath(root), Mindwtr.detailsPath(root), Mindwtr.projectsPath(root) }
    local function auto() return run(true, "agenda", false) end
    -- lib: baixa inteiro (um pedido, sem condição) e a lista é a do servidor
    local function whole(why)
        local first = auto()
        T.ok(first and #asked == 1 and not asks(), why)
        T.eq(names(), "cafe pao", why .. ": lista certa")
    end
    whole("a primeira vez: inteiro")
    local before = read(files[1])
    plug:setSetting("mindwtr_last", 0)
    T.eq(auto(), false, "igual: nada novo")
    T.ok(#asked == 1 and asks() == '"t1"', "um pedido só, condicional")
    T.eq(read(files[1]), before, "a lista não é gravada de novo")
    T.ok(plug:getSetting("mindwtr_last") > 0 and names() == "cafe pao", "conta como conferida")
    T.ok(run(false, "agenda", false) and not asks(), "a pedida por você: inteiro")
    -- mudou: a nova entra com um pedido só
    body, tag = "LISTA pao cafe leite", { ETag = '"t2"' }
    T.ok(auto() == true and #asked == 1 and names() == "cafe leite pao", "mudou: a lista nova, num pedido só")
    body, tag = "LISTA pao cafe", { ETag = '"t1"' }
    auto()
    -- cópia que falta ou estragada
    for i, path in ipairs(files) do
        os.remove(path); whole("sem o arquivo " .. i)
        local s = read(path)
        write(path, s:sub(1, #s - 3)); whole("arquivo cortado " .. i)
    end
    write(Mindwtr.seenPath(root), "lixo"); whole("anotação estragada")
    write(Mindwtr.seenPath(root), (read(Mindwtr.seenPath(root)):gsub("^%d+", tostring(os.time() - Mindwtr.SEEN_MAX))))
    whole("uma vez por dia")
    write(Mindwtr.seenPath(root), (read(Mindwtr.seenPath(root)):gsub("^%d+", tostring(os.time() + 9999))))
    whole("relógio atrasado")
    -- os detalhes não couberam no cartão: a cópia não serve para o "só se mudou"
    local Safe = require("repouso_safe")
    local wf = Safe.writeFile
    Safe.writeFile = function(path, s) if path == files[2] then return false end; return wf(path, s) end
    write(files[2], (read(files[2]):gsub("\t%d+\n", "\t1\n", 1)))
    whole("sem gravar os detalhes")
    Safe.writeFile = wf
    whole("e a próxima também")
    -- outro endereço ou outra pessoa
    plug:setSetting("mindwtr_url", "https://exemplo.org/outra/data.json"); whole("outro endereço")
    plug:setSetting("mindwtr_user", "ana"); plug:setSetting("mindwtr_pass", "segredo"); whole("outro usuário")
    T.ok(not read(Mindwtr.seenPath(root)):find("segredo", 1, true) and not read(Mindwtr.seenPath(root)):find("exemplo", 1, true),
        "nem senha nem endereço na anotação")
    plug:setSetting("mindwtr_user", nil); plug:setSetting("mindwtr_pass", nil)
    -- mudança na fila
    auto()
    local flush = plug.flushMindwtrQueue
    plug.flushMindwtrQueue = function() return 0, 0, "HTTP 500" end
    plug:setSetting("mindwtr_queue", { { op = "done", id = "id-pao", title = "pao", at = os.time() } })
    T.ok(auto() and #asked == 1 and not asks(), "mudança à espera: inteiro")
    plug:setSetting("mindwtr_queue", nil)
    plug.flushMindwtrQueue = flush
    -- respostas estranhas
    auto()
    local good = answer
    answer = function(url, h, a) if asks() then return "<html>", nil, 200, tag end; return good(url, h, a) end
    T.ok(auto() and #asked == 2 and not asks() and names() == "cafe pao", "resposta estranha: pede inteiro")
    answer = function(url, h, a) if asks() then return nil, "HTTP 412", 412 end; return good(url, h, a) end
    T.ok(auto() and #asked == 2 and not asks(), "erro no pedido condicional: pede inteiro")
    answer = function() return nil, "timeout" end
    T.ok(auto() == false and #asked == 1 and names() == "cafe pao", "rede caída: um pedido, a lista fica")
    answer = good
    tag = nil; run(false, "agenda", false); whole("servidor sem ETag nem data"); whole("e de novo")
    tag = { ["Last-Modified"] = "Thu, 01 Oct 2026 10:00:00 GMT" }
    auto()
    T.ok(auto() == false and asks() == tag["Last-Modified"], "só com a data: também serve")
    -- gravar lê sempre o arquivo do servidor, e a lista gravada recomeça
    asked = {}
    T.ok(read(Mindwtr.seenPath(root)) ~= nil, "há anotação")
    local other = { tasks = { { id = "a", title = "nova", status = "next" } }, projects = {} }
    Mindwtr.store(root, other, Mindwtr.reduce(other))
    T.eq(read(Mindwtr.seenPath(root)), nil, "lista gravada por outro caminho: a anotação sai")
    whole("depois de gravar")
    Mindwtr.complete(root, URL, nil, nil, "id-pao")
    T.ok(#asked >= 1, "marcar como feita: pede o arquivo")
    for _, a in ipairs(asked) do T.eq(a.h["If-None-Match"] or a.h["If-Modified-Since"], nil, "sem condição") end
    Http.decodeJSON = decode
end
Http.get, Http.request = get, request
plug:setSetting("bg_downloads", nil)

T.suite("7.26: traduções que nada usa")
do
    local I18n = require("repouso_i18n")
    local lang = I18n.lang
    I18n.lang = "en"
    for _, old in ipairs({ "TRECHO DO DIA", "DOS SEUS PLUGINS", "Navegar no cofre", "Painel e toques", "pautada" }) do
        T.eq(I18n.DICT.en[old], nil, old .. ": fora")
    end
    -- montadas em pedaços: continuam traduzidas
    T.eq(I18n.dynamic("Painel aberto: bloqueia como o KOReader"), "Open panel: locks like KOReader", "linha do menu")
    T.eq(I18n.dynamic("Relógio do painel: a cada 5 min"), "Panel clock: every 5 min", "rótulo e valor à parte")
    I18n.lang = lang
end
