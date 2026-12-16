-- 7.0.2: um modo para o painel e outro para a tela de descanso; o texto da
-- nota na página Notas abre a edição; o cofre inteiro no servidor (navegador).
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug

local function at(h) return os.time{ year = 2026, month = 12, day = 15, hour = h, min = 10 } end
local function textsOf(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n"), acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then textsOf(w[k], acc, seen) end end
    return table.concat(acc, "\n"), acc
end
local function findTaps(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.tap_callback) == "function" then acc[#acc + 1] = w end
    for _, c in ipairs(w) do findTaps(c, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then findTaps(w[k], acc, seen) end end
    return acc
end
local function tapText(pop, needle)
    for _, t in ipairs(findTaps(pop.pages)) do
        if textsOf(t):find(needle, 1, true) then t.tap_callback(); return true end
    end
    return false
end
local function lastShown() return S.shown[#S.shown] end

---------------------------------------------------------------------------
T.suite("7.0.2: um modo em cada tela")
plug:applyMode("full", at(10))
T.eq(plug:currentMode("lock"), "full", "sem tela: as duas")
T.eq(plug:currentMode("panel"), "full", "as duas no Completo")
plug:applyMode("calm", at(10), "lock")
T.eq(plug:currentMode("lock"), "calm", "tela de descanso no Calmo")
T.eq(plug:currentMode("panel"), "full", "o painel continua no Completo")
T.eq(plug:getSetting("lock_template"), "quote", "o modelo do Calmo na tela de descanso")
T.ok(not plug:hiddenIn("standby", "weather", at(10)), "o painel mostra o clima (Completo)")
T.ok(plug:hiddenIn("screensaver", "books", at(10)), "a tela de descanso do Calmo não mostra livros")
T.ok(not plug:hiddenIn("standby", "books", at(10)), "o painel mostra os livros")
T.eq(plug:getSetting("show_books"), true, "a seção fica ligada se alguma tela mostra")
plug:applyMode("almanac", at(10), "panel")
T.eq(plug:currentMode("lock"), "calm", "trocar o painel não mexe na tela de descanso")
T.eq(plug:getSetting("lock_template"), "quote", "o modelo continua o do Calmo")
-- as tarefas ao lado do clima: a tela de descanso segue o modo dela
plug:applyMode("full", at(10), "lock")
plug:applyMode("reading", at(10), "panel")
T.eq(plug:getSetting("lock_side_tasks"), true, "Completo na tela de descanso: tarefas ao lado do clima")
T.eq(plug:getSetting("side_tasks"), false, "Leitura no painel: sem")
T.eq(plug:getSetting("lock_template"), "full", "modelo do Completo")

T.suite("7.0.2: Automático numa tela só")
plug:applyMode("auto", at(9), "lock")
plug:applyMode("agenda", at(9), "panel")
T.eq(plug:getSetting("lock_template_by_time"), true, "a tela de descanso muda com a hora")
T.eq(plug:activeMode(at(21), "lock"), "reading", "à noite, Leitura na tela de descanso")
T.eq(plug:activeMode(at(21), "panel"), "agenda", "o painel fica na Agenda")
plug:setAutoBandMode("evening", "calm", "lock")
T.eq(plug:autoBandMode("evening", "lock"), "calm", "o horário da tela de descanso")
T.eq(plug:autoBandMode("evening", "panel"), "reading", "o do painel continua o padrão")
T.eq(plug:getSetting("lock_tpl_evening"), "quote", "o modelo da noite já gravado")
plug:applyMode("auto", at(9), "panel")
plug:setAutoBandMode("evening", "almanac", "panel")
T.eq(plug:activeMode(at(21), "panel"), "almanac", "à noite o painel no Almanaque")
T.eq(plug:activeMode(at(21), "lock"), "calm", "e a tela de descanso no Calmo")
local now = os.time()
T.eq(plug:getSetting("mode_auto_applied"), plug:activeMode(now, "lock") .. "/" .. plug:activeMode(now, "panel"),
    "o Automático anota o modo das duas telas")
-- voltar a um modo fixo apaga a marca
plug:applyMode("full", at(9))
T.eq(plug:getSetting("mode_auto_applied"), nil, "sem Automático, sem marca")
T.eq(plug:getSetting("lock_template_by_time"), false, "nem modelo por hora")

T.suite("7.0.2: migração do modo único")
local function fakeStore(t)
    return { readSetting = function(_, k) return t[k] end, saveSetting = function(_, k, v) t[k] = v end,
        delSetting = function(_, k) t[k] = nil end }
end
local st = { mode = "auto", auto_bands = { morning = "almanac", evening = "cover" } }
Dashboard.migrateModes(fakeStore(st))
T.eq(st.mode, nil, "o modo único sai")
T.eq(st.mode_lock, "auto", "vira o da tela de descanso")
T.eq(st.mode_panel, "auto", "e o do painel")
T.eq(st.auto_bands.lock.morning, "almanac", "os horários valem para a tela de descanso")
T.eq(st.auto_bands.panel.evening, "cover", "e para o painel")
local st2 = { mode_lock = "calm", mode_panel = "full", auto_bands = { lock = { late = "calm" } } }
Dashboard.migrateModes(fakeStore(st2))
T.eq(st2.mode_lock, "calm", "já migrado: nada muda")
T.eq(st2.auto_bands.lock.late, "calm", "nem os horários")
T.eq(st2.auto_bands.panel, nil, "nada inventado")

T.suite("7.0.2: menus de cada tela")
T.ok(plug:modeMenu("panel").text_func():find("^Modelo do painel: ") ~= nil, "menu do painel")
T.ok(plug:modeMenu("lock").text_func():find("^Modelo da tela de descanso: ") ~= nil, "menu da tela de descanso")

---------------------------------------------------------------------------
T.suite("7.0.2: o texto da nota abre a edição")
local root = os.getenv("TESTDIR") or "/tmp"
local dir = root .. "/v702_cofre"
os.execute("rm -rf '" .. dir .. "' && mkdir -p '" .. dir .. "/Diário'")
local function write(p, s) local f = assert(io.open(p, "w")); f:write(s); f:close() end
write(dir .. "/Kindle.md", "# Kindle\n\nlinha um\n")
write(dir .. "/Diário/Grande.md", string.rep("x", 60 * 1024))
plug:setSetting("obsidian_vault", dir)
local n0 = #S.shown
plug:runAction({ note_edit = "Kindle.md" })
local d = lastShown()
T.ok(#S.shown == n0 + 1 and d.input == "# Kindle\n\nlinha um\n", "a nota inteira no teclado")
n0 = #S.shown
plug:runAction({ note_edit = "Diário/Grande.md" })
d = lastShown()
T.ok(#S.shown == n0 + 1 and d.input ~= nil and #d.input < 1000, "nota grande: Anotar no fim, não a nota inteira")

---------------------------------------------------------------------------
T.suite("7.0.2: o cofre no servidor (navegador)")
local Vault = require("repouso_vault")
local base = "/dav/Koofr/Obsidian"
local tree = {
    [""] = { dirs = { "Projetos", ".obsidian", "Diário" }, files = { { "Kindle.md", 20 }, { "foto.png", 900 }, { "Abacate.md", 3000 } } },
    ["Projetos"] = { dirs = {}, files = { { "Tese.md", 10 } } },
    ["Diário"] = { dirs = {}, files = {} },
}
local bodies = { ["Kindle.md"] = "# Kindle\n\nno servidor\n", ["Projetos/Tese.md"] = "# Tese\n\ncapítulo 2\n" }
local function enc(p) return (p:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
local log = {}
local function http_request(url, opts)
    local method = opts.method or "GET"
    log[#log + 1] = method .. " " .. url
    local path = url:match("^https?://[^/]+(.*)$")
    path = path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end):gsub("/+$", "")
    if path:sub(1, #base) ~= base then return nil, "HTTP 404", 404 end
    local rel = path:sub(#base + 2)
    if method == "PROPFIND" then
        local t = tree[rel]
        if not t then return nil, "HTTP 404", 404 end
        local pre = base .. (rel ~= "" and ("/" .. rel) or "")
        local parts = { '<?xml version="1.0"?><D:multistatus xmlns:D="DAV:">',
            "<D:response><D:href>" .. enc(pre) .. "/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>" }
        for _, dn in ipairs(t.dirs) do
            parts[#parts + 1] = "<D:response><D:href>" .. enc(pre .. "/" .. dn) .. "/</D:href><D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat></D:response>"
        end
        for _, f in ipairs(t.files) do
            parts[#parts + 1] = "<D:response><D:href>" .. enc(pre .. "/" .. f[1]) .. "</D:href><D:propstat><D:prop><D:resourcetype/><D:getcontentlength>"
                .. f[2] .. "</D:getcontentlength></D:prop></D:propstat></D:response>"
        end
        parts[#parts + 1] = "</D:multistatus>"
        return table.concat(parts), nil, 207
    end
    local b = bodies[rel]
    if not b then return nil, "HTTP 404", 404 end
    return b, nil, 200
end
local c = { address = "https://dav.exemplo.net/dav/Koofr", folder = "/Obsidian", user = "u", pass = "p" }
local list = Vault.listDir(c, "", { request = http_request })
T.eq(table.concat(list.dirs, ","), "Diário,Projetos", "pastas em ordem, sem as ocultas")
T.eq(#list.notes, 2, "só as notas .md")
T.eq(list.notes[1].name, "Abacate.md", "notas em ordem")
T.eq(list.notes[2].rel, "Kindle.md", "caminho dentro do cofre")
T.eq(list.others, 1, "o resto só contado")
local sub = Vault.listDir(c, "Projetos", { request = http_request })
T.eq(sub.notes[1].rel, "Projetos/Tese.md", "caminho com a pasta")
T.eq(Vault.listDir(c, "Nada", { request = http_request }), nil, "pasta que não existe: nil")
T.eq(Vault.fetch(c, "Projetos/Tese.md", { request = http_request }), bodies["Projetos/Tese.md"], "baixa o texto")
local okb, errb = Vault.fetch(c, "sumiu.md", { request = http_request })
T.ok(okb == nil and tostring(errb):find("não encontrado", 1, true) ~= nil, "nota que sumiu: erro claro")

-- a janela, com o servidor do Armazenamento em nuvem de mentira
local Mindwtr = require("repouso_mindwtr")
local Http = require("repouso_http")
local real_servers, real_request = Mindwtr.cloudServers, Http.request
Mindwtr.cloudServers = function()
    return { { name = "Koofr", address = "https://dav.exemplo.net/dav/Koofr", username = "u", password = "p", folder = "/" } }
end
Http.request = http_request
local Panels = require("repouso_panels")
plug:setSetting("obsidian_cloud", nil)
n0 = #S.infos
Panels.showVault(plug)
T.eq(#S.infos, n0 + 1, "sem servidor: um aviso, nada de janela")
plug:setSetting("obsidian_cloud", { name = "Koofr", address = "https://dav.exemplo.net/dav/Koofr" })
plug:setSetting("obsidian_remote", "/Obsidian")
plug:runAction({ vault_remote = true })
local pop = lastShown()
T.eq(pop.title, "Cofre no servidor", "a raiz do cofre")
local tx = textsOf(pop.pages)
T.ok(tx:find("Projetos/", 1, true) and tx:find("Abacate", 1, true) and not tx:find(".obsidian", 1, true),
    "pastas e notas, sem as ocultas")
T.ok(tostring(pop.subtitle):find("2 pastas, 2 notas", 1, true) ~= nil, "contagem: " .. tostring(pop.subtitle))
T.ok(tapText(pop, "Projetos/"), "toca na pasta")
pop = lastShown()
T.eq(pop.title, "Projetos", "entrou na pasta")
T.eq(pop.buttons[1].text, "‹ Pasta acima", "dá para subir (7.3: era ‹ Acima)")
T.ok(tapText(pop, "Tese"), "toca na nota")
pop = lastShown()
T.eq(pop.title, "Tese", "a nota aberta")
T.ok(textsOf(pop.pages):find("capítulo 2", 1, true) ~= nil, "o texto do servidor")
T.ok(tostring(pop.subtitle):find("só no servidor", 1, true) ~= nil, "sem cópia no Kindle")
-- a nota com cópia no Kindle vai para a página Notas
Panels.showVaultNote(plug, "Kindle.md")
pop = lastShown()
T.ok(tostring(pop.subtitle):find("também no Kindle", 1, true) ~= nil, "com cópia no Kindle")
local to_page
for _, b in ipairs(require("repouso_popup").allActions(pop.buttons)) do if b.text == "Mostrar na aba Notas" then to_page = b end end
T.ok(to_page ~= nil, "Mostrar na aba Notas (7.3: no Mais…)")
local real_refresh = plug.refreshPanel
plug.refreshPanel = function() end
to_page.callback()
plug.refreshPanel = real_refresh
T.eq(require("repouso_vaultnotes").view.rel, "Kindle.md", "a página Notas mostra essa nota")
-- só leitura: nada foi gravado no servidor
local wrote = false
for _, l in ipairs(log) do if l:find("^PUT") or l:find("^MKCOL") or l:find("^DELETE") then wrote = true end end
T.ok(not wrote, "o navegador nunca grava no servidor")
Mindwtr.cloudServers, Http.request = real_servers, real_request
plug:setSetting("obsidian_cloud", nil)
plug:setSetting("obsidian_remote", nil)
plug:setSetting("obsidian_vault", nil)
os.execute("rm -rf '" .. dir .. "'")

---------------------------------------------------------------------------
T.suite("7.0.2: faixa da semana na página Semana; projetos opcionais")
local V = require("repouso_view")
local function weekdays(w)
    local t = textsOf(w)
    local n = 0
    for _, lbl in ipairs({ "dom", "seg", "ter", "qua", "qui", "sex", "sáb" }) do
        if t:find("\n" .. lbl .. "\n", 1, true) then n = n + 1 end
    end
    return n
end
plug:setSetting("week_page_strip", nil)
local wctx = plug:buildContext("standby")
wctx.pages, wctx.page = V.PAGES, "week"
T.eq(weekdays(V.build(wctx)), 7, "os 7 dias no alto da página Semana")
plug:setSetting("week_page_strip", false)
wctx = plug:buildContext("standby")
wctx.pages, wctx.page = V.PAGES, "week"
T.eq(wctx.week_page_strip, false, "desligada nos Ajustes da página")
T.eq(weekdays(V.build(wctx)), 0, "sem a faixa")
plug:setSetting("week_page_strip", nil)
local tctx = plug:buildContext("standby")
tctx.pages, tctx.page = V.PAGES, "tasks"
tctx.task_list = { focus = {}, today = { { title = "Tarefa A" } }, projects = { { title = "Projeto Beta", done = 1, total = 3 } } }
T.ok(textsOf(V.build(tctx)):find("Projeto Beta", 1, true) ~= nil, "projetos aparecem (de início)")
tctx.tasks_page_projects = false
T.ok(textsOf(V.build(tctx)):find("Projeto Beta", 1, true) == nil, "desligados: somem")
T.ok(textsOf(V.build(tctx)):find("Tarefa A", 1, true) ~= nil, "as tarefas continuam")

---------------------------------------------------------------------------
T.suite("7.0.2: bateria: painel coberto não remonta à toa")
local DashboardScreen = require("repouso_screen")
local Popup = require("repouso_popup")
local renders, covered, pings = 0, true, 0
local UIManager = require("ui/uimanager")
local fake = setmetatable({ plugin = plug, ticks = 0, minutes = 0, render = function() renders = renders + 1 end,
    count = function() end, clockOnlyRect = function() end, isCovered = function() return covered end,
    scheduleTick = function() end }, { __index = DashboardScreen })
plug.standby_screen = fake
DashboardScreen.onTick(fake)
T.eq(renders, 0, "coberto: não monta a tela")
T.eq(fake._render_stale, true, "fica marcado para depois")
-- a janela do Repouso fecha: o painel põe o relógio em dia
covered = false
DashboardScreen.active = fake
local before = #S.shown
Popup.after_close()
S.runScheduled()
T.eq(renders, 1, "fechou a janela: monta uma vez")
T.eq(fake._render_stale, nil, "em dia")
Popup.after_close()
S.runScheduled()
T.eq(renders, 1, "nada parado: não monta de novo")
T.eq(#S.shown, before, "sem janela nova")
-- sempre acordado: o aviso de toque só com o painel na frente
plug:setSetting("keep_awake", "always")
local real_hook = UIManager.event_hook
UIManager.event_hook = { execute = function() pings = pings + 1 end }
fake.saver = false
covered = true
DashboardScreen.updateKeepAwake(fake)
T.eq(pings, 0, "coberto: não segura o Kindle acordado")
covered = false
DashboardScreen.updateKeepAwake(fake)
T.eq(pings, 1, "na frente: segura")
UIManager.event_hook = real_hook
plug:setSetting("keep_awake", nil)
require("pluginshare").pause_auto_suspend = false
DashboardScreen.active = nil
plug.standby_screen = nil
