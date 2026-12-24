-- 7.0.6: pastas do Koofr (e de outros servidores em Go) reconhecidas no
-- WebDAV, o que trazia de volta o TaskNotes; Markdown desenhado nas janelas
-- de tarefa e de nota; a ficha do Almanaque muda com a hora (sol, lua,
-- estação e feriado) e cada linha é opcional.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Vault = require("repouso_vault")
local Mindwtr = require("repouso_mindwtr")
local TN = require("repouso_tasknotes")
local Markdown = require("repouso_markdown")
local Panels = require("repouso_panels")
local V = require("repouso_view")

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
local function readAll(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
local root = (os.getenv("TESTDIR") or "/tmp") .. "/v706"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
local function at(d, h, m) return os.time{ year = 2026, month = 12, day = d, hour = h, min = m or 0 } end

---------------------------------------------------------------------------
-- um servidor como o do Koofr: pasta com <D:collection xmlns:D="DAV:"/>
-- e endereço sem a barra no fim
local function goDav()
    local base_path = "/dav/Koofr"
    local dav = { files = {}, n = 0 }
    local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
    local function encode(s) return (s:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end)) end
    function dav.put(rel, body) dav.n = dav.n + 1; dav.files[rel] = { body = body, etag = "e" .. dav.n } end
    local function relOf(url)
        local path = decode(url:match("^%a+://[^/]*(.*)$") or url):gsub("/+$", "")
        if path == base_path then return "" end
        if path:sub(1, #base_path + 1) == base_path .. "/" then return path:sub(#base_path + 2) end
    end
    local function entry(rel, is_dir, f)
        local href = encode(base_path .. (rel ~= "" and ("/" .. rel) or ""))
        if is_dir then
            return '<D:response><D:href>' .. href .. '</D:href><D:propstat><D:prop><D:resourcetype><D:collection xmlns:D="DAV:"/></D:resourcetype>'
                .. '</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>'
        end
        return '<D:response><D:href>' .. href .. '</D:href><D:propstat><D:prop><D:resourcetype></D:resourcetype><D:getetag>"' .. f.etag
            .. '"</D:getetag><D:getcontentlength>' .. #f.body .. '</D:getcontentlength></D:prop></D:propstat></D:response>'
    end
    function dav.request(url, opts)
        local method = opts.method or "GET"
        local rel = relOf(url)
        if not rel then return nil, "HTTP 404", 404 end
        if method == "PROPFIND" then
            local parts = { '<?xml version="1.0" encoding="UTF-8"?><D:multistatus xmlns:D="DAV:">', entry(rel, true) }
            local prefix = rel == "" and "" or (rel .. "/")
            local subdirs = {}
            for r, f in pairs(dav.files) do
                if r:sub(1, #prefix) == prefix then
                    local sub = r:sub(#prefix + 1):match("^([^/]+)/")
                    if sub then subdirs[sub] = true else parts[#parts + 1] = entry(r, false, f) end
                end
            end
            for sub in pairs(subdirs) do parts[#parts + 1] = entry(prefix .. sub, true) end
            parts[#parts + 1] = "</D:multistatus>"
            return table.concat(parts), nil, 207
        elseif method == "GET" then
            local f = dav.files[rel]
            if not f then return nil, "HTTP 404", 404 end
            return f.body, nil, 200
        elseif method == "PUT" then
            dav.put(rel, opts.body)
            return "", nil, 201, { etag = '"' .. dav.files[rel].etag .. '"' }
        elseif method == "MKCOL" then return "", nil, 201 end
        return nil, "HTTP 405", 405
    end
    return dav
end

T.suite("7.0.6: pastas do Koofr no WebDAV")
T.ok(Vault.isCollection('<D:resourcetype><D:collection xmlns:D="DAV:"/></D:resourcetype>', "/a"), "collection com atributo")
T.ok(Vault.isCollection("<d:resourcetype><d:collection/></d:resourcetype>", "/a"), "collection simples")
T.ok(Vault.isCollection("<d:resourcetype><d:collection></d:collection></d:resourcetype>", "/a"), "collection aberta e fechada")
T.ok(Vault.isCollection("<d:getcontenttype>httpd/unix-directory</d:getcontenttype>", "/a"), "tipo de pasta")
T.ok(Vault.isCollection("<d:resourcetype/>", "/dav/Pasta/"), "barra no fim do endereço")
T.ok(not Vault.isCollection("<d:resourcetype/><d:getcontentlength>3</d:getcontentlength>", "/dav/a.md"), "arquivo não é pasta")
T.ok(not Vault.isCollection("<d:resourcetype></d:resourcetype>", "/dav/collection.md"), "nome com collection não engana")

local dav = goDav()
dav.put("MeuCofre/.obsidian/plugins/tasknotes/data.json", '{"tasksFolder":"TaskNotes/Tasks","taskTag":"task"}')
dav.put("MeuCofre/.obsidian/app.json", "{}")
dav.put("MeuCofre/Inicio.md", "# Início\n")
dav.put("MeuCofre/Kindle.md", "# Kindle\n")
dav.put("MeuCofre/Livros/Um.md", "um\n")
dav.put("MeuCofre/Imagens/foto.png", "png")
dav.put("MeuCofre/TaskNotes/Tasks/Regar as plantas.md", "---\nstatus: open\ndue: 2026-12-15\ntags:\n  - task\n---\n\n## Passos\n\n- [ ] encher o regador\n- [x] achar o regador\n\n**Importante:** de manhã.\n")
local c = { address = "https://dav.test/dav/Koofr", folder = "/MeuCofre", user = "u", pass = "p" }
local list = Vault.listDir(c, "", dav)
T.ok(list ~= nil, "lista a pasta")
T.eq(table.concat(list and list.dirs or {}, ","), "Imagens,Livros,TaskNotes", "as pastas aparecem (a .obsidian fica escondida)")
T.eq(#(list and list.notes or {}), 2, "e as duas notas")
T.eq(list and list.others, 0, "sem pastas contadas como \"arquivos que não são notas\"")
local sub = Vault.listDir(c, "Imagens", dav)
T.eq(sub and sub.others, 1, "dentro da pasta, o que não é nota")
local folders = Mindwtr.listFolder("https://dav.test/dav/Koofr", "u", "p", "MeuCofre", dav)
T.ok(type(folders) == "table" and table.concat(folders, ","):find("Imagens,Livros,TaskNotes", 1, true) ~= nil,
    "o seletor de pastas também vê as pastas: " .. table.concat(type(folders) == "table" and folders or {}, ","))
local r1, inner = Vault.findRoot({ address = c.address, folder = "/MeuCofre" }, dav)
T.eq(r1, "/MeuCofre", "a raiz do cofre (.obsidian) é achada")
T.eq(inner, "", "a pasta escolhida já é a raiz")

local dir = root .. "/copia"
local sc = { address = c.address, folder = "/MeuCofre", only = "Kindle.md", user = "u", pass = "p",
    dir = dir, manifest = root .. "/estado.lua", deletes = root .. "/excluir.lua" }
sc.extra = TN.syncDirs(dir)
local res, err = Vault.sync(sc, dav)
T.ok(res ~= nil, "sincronizou: " .. tostring(err))
T.ok(readAll(dir .. "/.obsidian/plugins/tasknotes/data.json") ~= nil, "a configuração do TaskNotes chegou")
sc.extra = TN.syncDirs(dir)
res = Vault.sync(sc, dav)
T.ok(res ~= nil and #res.errors == 0, "segunda sincronização sem erros")
T.ok(readAll(dir .. "/TaskNotes/Tasks/Regar as plantas.md") ~= nil, "as tarefas do TaskNotes chegaram (subpasta)")
T.eq(readAll(dir .. "/Livros/Um.md"), nil, "as outras pastas ficam no servidor")
TN.invalidate()
local sel = TN.pageSel(dir, at(15, 9))
T.eq(sel.today[1] and sel.today[1].title, "Regar as plantas", "a página Tarefas mostra o TaskNotes")
T.ok(not sel.missing, "sem o aviso de que faltam as tarefas")

---------------------------------------------------------------------------
T.suite("7.0.6: Markdown")
local md = table.concat({
    "# Título **forte**", "Texto com [[Nota|apelido]], [link](https://exemplo.test), `código`, *itálico* e nome_com_traço.",
    "segunda linha", "", "- item", "  - dentro", "- [ ] fazer", "- [x] feito", "3. terceiro",
    "> [!tip] Dica boa", "> corpo da dica", "", "> citação", "", "---", "| a | b |", "|---|---|", "| 1 | 2 |",
    "```lua", "local x = 1", "```", "**Tudo em negrito**", "", "%%escondido%%Visível ^bloco1" }, "\n")
local b = Markdown.blocks(md)
local kinds = {}
for _, x in ipairs(b) do kinds[#kinds + 1] = x.kind end
T.eq(table.concat(kinds, ","), "h,p,li,li,task,task,li,quote,quote,rule,row,row,code,p,p", "os tipos de bloco")
T.eq(b[1].text, "Título forte", "título sem as marcas")
T.eq(b[2].text, "Texto com apelido, link, código, itálico e nome_com_traço.\nsegunda linha", "marcas de linha e quebra")
T.eq(b[4].indent, 1, "item de dentro tem recuo")
T.ok(b[5].done == false and b[6].done == true, "caixas de seleção")
T.eq(b[7].bullet, "3.", "lista numerada")
T.eq(b[8].title, "Dica boa", "aviso do Obsidian com título")
T.eq(b[8].text, "corpo da dica", "e o corpo")
T.eq(b[9].title, nil, "citação comum")
T.ok(b[11].header and not b[12].header, "tabela: cabeçalho e linha")
T.eq(b[13].text, "local x = 1", "código fica como está")
T.ok(b[14].strong, "linha toda em negrito")
T.eq(b[15].text, "Visível", "comentário e id de bloco somem")
T.eq(#Markdown.blocks(string.rep("- x\n", 1000)), Markdown.MAX_BLOCKS, "limite de blocos")
T.eq(#Markdown.blocks(""), 0, "texto vazio")
T.ok(#Markdown.blocks("```\nsem fim") == 1, "código sem fechar não some")

local cc = { bg = 0, text = 1, muted = 2, line = 3 }
local items = Panels.markdownItems(400, cc, md)
T.ok(#items >= #b, "um item por bloco (e os respiros)")
local tx = textsOf(items)
for _, want in ipairs({ "Título forte", "•", "○", "✓", "3.", "Dica boa", "local x = 1", "a  ·  b" }) do
    T.ok(tx:find(want, 1, true) ~= nil, "desenha: " .. want)
end
local long = Panels.markdownItems(400, cc, string.rep("palavra ", 400))
T.ok(#long > 1, "parágrafo longo em pedaços (a paginação corta entre eles)")
T.ok(#Panels.markdownItems(400, cc, "", { empty = false }) == 0, "sem texto e sem aviso, quando pedido")
-- 7.4.1: parágrafo enorme nunca vira uma caixa de texto gigante (memória do Kindle)
do
    local TB = require("ui/widget/textboxwidget")
    local orig, maxlen = rawget(TB, "new"), 0
    TB.new = function(self, o)
        if o and o.text and #o.text > maxlen then maxlen = #o.text end
        return (orig or getmetatable(TB).__index.new)(self, o)
    end
    local big = Panels.markdownItems(400, cc, string.rep("palavra ", 20000))
    local nosp = Panels.markdownItems(400, cc, string.rep("ção", 8000))
    TB.new = orig
    T.ok(#big > 20 and #nosp > 5, "parágrafo enorme em muitos pedaços")
    T.ok(maxlen <= 1000, "nenhuma medida com o parágrafo inteiro (" .. maxlen .. " bytes)")
    for _, it in ipairs(nosp) do
        local t = it.text or (it.widget and it.widget.text)
        if t then T.ok(not t:match("^[\128-\191]") and t ~= "", "corte sem quebrar letra") break end
    end
end

-- a janela da tarefa do TaskNotes mostra o corpo da nota
plug:setSetting("obsidian_vault", dir)
local okp = pcall(Panels.showTaskNote, plug, sel.today[1].tasknote, false)
T.ok(okp, "a janela da tarefa abre")
local st = textsOf((Panels.taskNoteItems(plug, sel.today[1].tasknote, 400, cc)))
T.ok(st:find("encher o regador", 1, true) and st:find("Passos", 1, true) and st:find("Importante: de manhã.", 1, true),
    "o corpo da tarefa aparece desenhado")
T.ok(not st:find("**", 1, true) and not st:find("- [ ]", 1, true), "sem as marcas do Markdown")
plug:setSetting("obsidian_vault", nil)

-- a descrição do Mindwtr também
local ditems = Panels.taskDetailItems(400, cc, { title = "Uma" }, { description = "## Parte\n- [x] um\n- dois" }, os.time())
local dt = textsOf(ditems)
T.ok(dt:find("Parte", 1, true) and dt:find("✓", 1, true) and dt:find("dois", 1, true) and not dt:find("##", 1, true),
    "descrição do Mindwtr desenhada")

---------------------------------------------------------------------------
T.suite("7.0.6: a ficha do Almanaque muda com a hora")
-- luas conhecidas (UTC): cheia 24/12/2026 01:28, nova 9/12/2026 00:52
local full = 1798075680 -- 24/12/2026 01:28 UTC
local new = 1796777520 -- 9/12/2026 00:52 UTC
T.eq(V.moonInfo(full).event, "cheia", "lua cheia de 24/12/2026")
T.eq(V.moonInfo(new).event, "nova", "lua nova de 9/12/2026")
T.eq(V.moonText(full), "Lua cheia hoje", "texto da cheia")
local mid = V.moonText(full - 4 * 86400)
T.ok(mid:find("cheia em 4 dias", 1, true) ~= nil, "quatro dias antes: " .. mid)
T.eq(V.moonInfo(full - 7 * 86400).name, "Quarto crescente", "uma semana antes: quarto crescente")

local function weather(rise_h, set_h)
    local daily = {}
    for d = 14, 17 do
        daily[#daily + 1] = { date = at(d, 0), sunrise = at(d, rise_h, 12), sunset = at(d, set_h, 45 + (d - 14)) }
    end
    return { daily = daily, current = {} }
end
local w = weather(5, 19)
local before = V.sunNow(w, at(15, 4))
T.eq(before.phase, "before", "de madrugada: o nascer")
T.ok(before.text:find("nasce às 05:12, em 1 h 12", 1, true) ~= nil, before.text)
local day = V.sunNow(w, at(15, 18))
T.eq(day.phase, "day", "de tarde: o pôr")
T.ok(day.text:find("se põe às 19:46, em 1 h 46", 1, true) and day.text:find("dias crescendo (+1 min)", 1, true), day.text)
T.ok(day.soon, "pôr do sol perto")
local after = V.sunNow(w, at(15, 21))
T.eq(after.text, "se pôs às 19:46 · amanhã nasce às 05:12", "à noite: o de amanhã")
T.eq(V.sunNow(nil, at(15, 21)), nil, "sem previsão: nada")

local function labels(rows) local t = {} for _, r in ipairs(rows) do t[#t + 1] = r[1] end return table.concat(t, ",") end
local a = { sun = true, moon = true, season = true, south = true, holiday = { name = "Natal", start = at(25, 0), days = 10 } }
T.eq(labels(V.almanacFacts({ now = at(15, 18), weather = w }, a)), "SOL,ESTAÇÃO,FERIADO,LUA", "perto do pôr do sol: o sol primeiro (verão em 6 dias logo depois)")
T.eq(labels(V.almanacFacts({ now = at(15, 22), weather = w }, a)), "LUA,ESTAÇÃO,SOL,FERIADO", "à noite: a lua primeiro")
T.eq(labels(V.almanacFacts({ now = at(15, 12), weather = w }, a)), "ESTAÇÃO,SOL,FERIADO,LUA", "ao meio-dia: a estação perto, o sol; a lua por último")
a.holiday = { name = "Natal", start = at(25, 0), days = 1 }
T.eq(labels(V.almanacFacts({ now = at(24, 12), weather = w }, a)):sub(1, 7), "FERIADO", "feriado amanhã sobe")
T.eq(labels(V.almanacFacts({ now = at(21, 12), weather = w }, { season = true, south = true })), "ESTAÇÃO", "primeiro dia da estação")
T.eq(labels(V.almanacFacts({ now = at(15, 12), weather = w }, { moon = false, sun = false })), "", "tudo desligado: nada")
T.eq(V.holidayText({ name = "Natal", start = at(25, 0), days = 3 }), "Natal · sexta-feira, em 3 dias", "feriado na semana: o dia")

T.suite("7.0.6: cada linha do Almanaque é opcional")
local old = { mode = plug:getSetting("mode_panel"), day = plug:getSetting("day_panel") }
local function almanacRows()
    local n = 0
    for _, r in ipairs(Panels.panelSettingsRows(plug, "today")) do if r.group == "almanac" then n = n + 1 end end
    return n
end
plug:applyMode("full")
T.eq(almanacRows(), 0, "7.24: sem a faixa na tela, as linhas dela não aparecem")
plug:applyMode("sheet")
plug:setSetting("day_panel", { "weather", "almanac" }); plug:applyModes()
T.eq(almanacRows(), 0, "7.26: com tudo ligado, também não")
local FLAGS = { "almanac_sun", "almanac_moon", "almanac_season", "almanac_holiday" }
for _, k in ipairs(FLAGS) do plug:setSetting(k, false) end
local rows = Panels.panelSettingsRows(plug, "today")
for _, k in ipairs(FLAGS) do plug:setSetting(k, nil) end
plug:setSetting("mode_panel", old.mode); plug:setSetting("day_panel", old.day); plug:applyModes()
local found = {}
for _, r in ipairs(rows) do if r.group == "almanac" then found[#found + 1] = r.label end end
T.eq(#found, 4, "quem desligou Sol, Lua, Estação e Feriado os tem nos ajustes: " .. table.concat(found, ", "))
plug:setSetting("almanac_moon", false)
local opts = plug:almanacOptions(at(15, 22), {}, true, "screensaver")
T.eq(opts.moon, false, "lua desligada")
plug:applyMode("almanac")
T.eq(plug:getSetting("almanac_moon"), false, "o modo não religa")
plug:setSetting("almanac_moon", nil)
T.eq(plug:almanacOptions(at(15, 22), {}, true).moon, true, "ligada por padrão")
plug:applyMode("full")
