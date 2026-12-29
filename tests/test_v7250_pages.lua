-- 7.25: the panel pages: the new local note with only the title and screens without
-- repeated buttons or texts, and lines of at least 40 px for the finger.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Screen = require("device").screen
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local VN, Nav = require("repouso_vaultnotes"), require("repouso_vaultnav")
local now = os.time{ year = 2026, month = 12, day = 24, hour = 10 }

local root = TESTDIR .. "/pag7250"
os.execute("rm -rf '" .. root .. "' && mkdir -p '" .. root .. "/cofre'")
local function readAll(p)
    local f = io.open(p, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
local function writeAll(p, s)
    local f = assert(io.open(p, "wb"))
    f:write(s)
    f:close()
end

T.suite("7.25: nota nova: sem o cabeçalho técnico só nas locais")
local old_dir = plug.icsDir
plug.icsDir = function() return root end
VN._local_made = nil
plug:setSetting("obsidian_vault", nil)
local ldir = VN.scope(plug).dir
T.eq(ldir, root .. "/notas", "as notas locais")
local HEAD = "---\ncriada: 24/12/2026\norigem: Kindle\ntags:\n  - kindle\n---\n\n"
local lrel = VN.create(ldir, "Ideias para a feira", now)
T.eq(readAll(ldir .. "/" .. lrel), "# Ideias para a feira\n", "+ Nota: só o título")
T.ok(VN.append(ldir, "Compras.md", "pão", now), "Anotar numa nota que falta")
T.eq(readAll(ldir .. "/Compras.md"), "# Compras\n\npão\n", "o título e a anotação")
local drel, made = Nav.daily(ldir, now)
T.ok(made, "a nota do dia")
T.eq(readAll(ldir .. "/" .. drel), "# 24/12/2026\n", "também só com o título")
T.eq(VN.body(readAll(ldir .. "/" .. lrel)), "# Ideias para a feira\n", "o texto é o arquivo inteiro")
-- the old note with a header stays as is
writeAll(ldir .. "/Antiga.md", HEAD .. "# Antiga\n\numa linha\n")
T.ok(VN.append(ldir, "Antiga.md", "outra", now), "anota na antiga")
local olds = readAll(ldir .. "/Antiga.md")
T.ok(olds:find(HEAD .. "# Antiga\n\numa linha\n", 1, true) == 1 and olds:find("outra\n$"), "sem mexer no cabeçalho dela")
-- in the vault, as always
plug:setSetting("obsidian_vault", root .. "/cofre")
plug:setSetting("notes_space", "vault")
local vdir = VN.scope(plug).dir
T.eq(readAll(vdir .. "/" .. VN.create(vdir, "Ideias", now)), HEAD .. "# Ideias\n", "cofre: + Nota com as propriedades")
T.ok(VN.append(vdir, "Compras.md", "pão", now), "cofre: Anotar")
T.eq(readAll(vdir .. "/Compras.md"), HEAD .. "# Compras\n\npão\n", "cofre: com as propriedades")
T.eq(readAll(vdir .. "/" .. (Nav.daily(vdir, now))), HEAD .. "# 24/12/2026\n", "cofre: a nota do dia também")

T.suite("7.25: Notas: a linha do servidor é o botão")
local V, Panels = require("repouso_view"), require("repouso_panels")
local function each(w, fn, seen)
    seen = seen or {}
    if type(w) ~= "table" or seen[w] then return end
    seen[w] = true
    fn(w)
    for _, x in ipairs(w) do each(x, fn, seen) end
end
local function texts(w)
    local t = {}
    each(w, function(x) if type(x.text) == "string" then t[#t + 1] = x.text end end)
    return "|" .. table.concat(t, "|") .. "|"
end
local function hit(w, key)
    local found
    each(w, function(x) if type(x.action) == "table" and x.action[key] ~= nil then found = found or x end end)
    return found
end
local function page(name, extra)
    local ctx = { mode = "standby", now = now, events = {}, books = {}, pages = V.PAGES, page = name }
    for k, v in pairs(extra) do ctx[k] = v end
    return V.build(ctx)
end
local some = { { rel = "A.md", name = "A", mtime = now, when = "24/12/2026" } }
local function notes(extra)
    local d = { configured = true, mode = "folder", list = some, total = 1, space = "local" }
    for k, v in pairs(extra) do d[k] = v end
    return page("notes", { notes = d })
end
local cloud = notes{ space = "vault", has_vault = true, cloud = "Koofr", where = "/Cofre", status = "hoje 14:42" }
local sync = hit(cloud, "vault_sync")
T.ok(sync and texts(sync) == "|Koofr · /Cofre · hoje 14:42|Sincronizar ›|", "o servidor, a hora e Sincronizar › numa linha")
T.ok(sync and sync:getSize().h >= require("repouso_style").touchMin(), "com a altura do dedo")
T.ok(not texts(cloud):find("|Sincronizar|", 1, true), "sem outro botão Sincronizar")
T.eq(hit(notes{ space = "vault", has_vault = true }, "vault_sync"), nil, "sem servidor, sem a linha")
T.eq(hit(notes{}, "setup"), nil, "com notas locais: sem o convite do Obsidian")
T.eq((hit(notes{ list = {}, total = 0 }, "setup") or { action = {} }).action.setup, "vault", "sem notas: com o convite")

T.suite("7.25: Tarefas sem fonte: o TaskNotes só com cofre")
local bare = page("tasks", {})
T.ok(hit(bare, "setup") and not texts(bare):find("TaskNotes", 1, true), "sem cofre: só o Mindwtr")
T.ok(texts(page("tasks", { has_vault = true })):find("Usar o TaskNotes ›", 1, true), "com cofre: os dois")

T.suite("7.25: Todas as notícias")
local RSS = require("repouso_rss")
os.execute("mkdir -p '" .. root .. "/.cache/news'")
local old_groups = plug:getSetting("news_groups")
plug:setSetting("news_groups", { "G" })
writeAll(RSS.cachePath(root), RSS.serialize{ fetched_at = now, items = {
    { group = "G", feed = "F", title = "Uma", link = "https://n.example/1", time = now, key = "a" } } })
RSS.invalidate()
local function names(pop)
    local t = {}
    for _, r in ipairs(pop.buttons) do
        for _, b in ipairs(r.text and { r } or r) do t[#t + 1] = b.text end
    end
    return table.concat(t, "|")
end
local ALL = "Grupos|Atualizar|Salvas|Jornal do dia|Marcar lidas"
T.eq(names(Panels.showNews(plug)), ALL, "do menu ou de um atalho: os cinco")
local scr = { page = "news", pagesOn = function() return true end }
plug.standby_screen = scr
T.eq(names(Panels.showNews(plug)), "Grupos|Salvas|Marcar lidas", "pela aba: sem os dois que já estão nela")
scr.page = "today"
T.eq(names(Panels.showNews(plug)), ALL, "por Hoje: os cinco")
scr.page, scr.pagesOn = "news", function() return false end
T.eq(names(Panels.showNews(plug)), ALL, "sem as abas: os cinco")
plug.standby_screen = nil
plug:setSetting("news_groups", old_groups)

T.suite("7.25: sem textos repetidos")
local ev = Panels.showEvent(plug, { summary = "Dentista", start = now, finish = now + 3600, calendar = "casa" })
local et = texts(ev.pages)
T.ok(not ev.subtitle and et:find("Calendário: casa", 1, true), "Evento: o calendário uma vez")
local steps = plug:wizardSteps()
S.shown = {}
plug:startWizard()
local dlg = S.shown[#S.shown]
T.ok(dlg.buttons[1][1].text == steps[1] and not dlg.title:find("1. Cidade", 1, true), "guiada: o estado nos botões")
plug._wizard_active = false

T.suite("7.25: linhas de no mínimo 40 px")
local px = require("repouso_style").px
local getW, getH = rawget(Screen, "getWidth"), rawget(Screen, "getHeight")
local function evs(n)
    local t = {}
    for i = 1, n do t[i] = { summary = "Reunião " .. i, start = now + i * 7200, finish = now + i * 7200 + 1800 } end
    return t
end
local function sel(n)
    local t = { focus = {}, today = {}, next = {}, inbox = {} }
    for i = 1, n do t.next[i] = { title = "Tarefa " .. i, order = i } end
    return t
end
-- the drawn lines: how many, the smallest height and the text of the "mais N" line
local function rows(w, key)
    local n, low = 0, math.huge
    each(w, function(x)
        if type(x.action) == "table" and x.action[key] then n, low = n + 1, math.min(low, x:getSize().h) end
    end)
    return n, low
end
for _, size in ipairs({ { 600, 800 }, { 800, 600 } }) do
    Screen.getWidth, Screen.getHeight = function() return size[1] end, function() return size[2] end
    local tag = size[1] .. "x" .. size[2] .. ": "
    for _, scale in ipairs({ 1, 1.15 }) do
        local week = page("week", { events = evs(30), font_scale = scale })
        local n, low = rows(week, "event")
        T.ok(n >= 1 and low >= px(40), tag .. "Semana: " .. n .. " de " .. tostring(low) .. " px")
        T.ok(texts(week):find("mais " .. (30 - n) .. " compromissos ›", 1, true), tag .. "e o que falta em mais N")
        T.ok(hit(week, "week") ~= nil, tag .. "que abre a agenda inteira")
        local tk = page("tasks", { task_list = sel(30), font_scale = scale })
        n, low = rows(tk, "task")
        T.ok(n >= 1 and low >= px(40), tag .. "Tarefas: " .. n .. " de " .. tostring(low) .. " px")
        T.ok(texts(tk):find("mais " .. (30 - n) .. " tarefas ›", 1, true) and hit(tk, "tasks"), tag .. "e mais N")
    end
end
-- little height: the line shrinks before the only event disappears
local build = V._PAGE_BUILDERS.week
local small = build({ now = now, events = evs(9), week_page_strip = false }, 540, 114)
T.ok(texts(small):find("Reunião 1", 1, true) ~= nil, "pouca altura: um compromisso sempre aparece")

T.suite("7.25: Hoje: as linhas só crescem na sobra")
local function today(template, size, n)
    Screen.getWidth, Screen.getHeight = function() return size[1] end, function() return size[2] end
    local list = sel(n).next
    list.total, list.group = n, {}
    for i = 1, n do list.group[i] = "Próximas ações" end
    return V.build({ mode = "standby", now = now, events = evs(n), books = {}, show_agenda = true, template = template,
        task_focus = not template and sel(n) or nil, sheet_tasks = template and list or nil })
end
for _, m in ipairs({ { false, "tarefas em destaque" }, { "sheet", "em faixas" } }) do
    local tpl = m[1] or nil
    local up, flat = today(tpl, { 600, 800 }, 2), today(tpl, { 800, 600 }, 2)
    local _, e1 = rows(up, "event")
    local _, t1 = rows(up, "task")
    local _, e2 = rows(flat, "event")
    T.ok(e1 == px(54) and t1 == px(54), m[2] .. ": em pé, com sobra, 54 px (7.31) (" .. e1 .. ", " .. t1 .. ")")
    T.ok(e2 >= px(48), m[2] .. ": deitado, 48 px ou mais (7.31) (" .. e2 .. ")")
    local full_n = rows(today(tpl, { 600, 800 }, 20), "event")
    T.ok(full_n >= 1, m[2] .. ": cheia, os compromissos ficam")
end
Screen.getWidth, Screen.getHeight = getW, getH

plug.icsDir = old_dir
VN._local_made, VN._local_dir = nil, nil
plug:setSetting("obsidian_vault", nil)
plug:setSetting("notes_space", nil)
S.shown = {}
os.execute("rm -rf '" .. root .. "'")
