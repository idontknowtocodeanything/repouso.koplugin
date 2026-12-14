-- 6.6.2: o painel fecha só pelo Fechar (a última aba), modelo da nota do
-- Obsidian (título do dia, propriedades), o corpo das notas na lista e o
-- Anotar em tela cheia.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug._closed = nil

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a"); f:close()
    return s
end
local function writeFile(path, data)
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end
local function rmrf(path)
    local mode = lfs.attributes(path, "mode")
    if mode == "directory" then
        for name in lfs.dir(path) do
            if name ~= "." and name ~= ".." then rmrf(path .. "/" .. name) end
        end
        lfs.rmdir(path)
    elseif mode then
        os.remove(path)
    end
end
local function hitsOf(view)
    local out = {}
    for _, h in ipairs(view.repouso_hits or {}) do
        for k in pairs(h.action or {}) do out[k] = (out[k] or 0) + 1 end
    end
    return out
end
local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    return table.concat(acc, "\n"), acc
end

---------------------------------------------------------------------------
T.suite("6.6.2: aba Fechar")
T.eq(require("repouso_defaults").panel_tap_close, false, "toque fora não fecha (de início)")
local ctx = plug:buildContext("standby")
ctx.pages, ctx.page = V.PAGES, "week"
local view = V.build(ctx)
T.eq(hitsOf(view).close_panel, 1, "a aba Fechar")
T.ok(textsOf(view):find("Fechar", 1, true) ~= nil, "com o nome")
T.ok(lfs.attributes(S.PLUGIN_DIR and (S.PLUGIN_DIR .. "/icons/nav_fechar.svg") or "icons/nav_fechar.svg", "mode") == "file",
    "ícone no traço dos outros")
local hoje = plug:buildContext("standby")
hoje.pages, hoje.page = V.PAGES, "today"
T.eq(hitsOf(V.build(hoje)).close_panel, 1, "também na página de hoje")
local lock = plug:buildContext("screensaver")
T.eq(hitsOf(V.build(lock)).close_panel, nil, "a tela de descanso não tem aba Fechar")

T.suite("6.6.2: toque no painel")
local Screen = require("repouso_screen")
local Popup = require("repouso_popup")
Popup.last_closed = Popup.now() - 60
local closed_reason
local real_close = Screen.onCloseWidget
Screen.onCloseWidget = function(self) closed_reason = self._close_reason end
local function fakeScreen(hit)
    local f = setmetatable({}, { __index = Screen })
    f.plugin, f.mode, f.static = plug, "standby", false
    f.hitAt = function() return hit end
    return f
end
closed_reason = nil
T.ok(fakeScreen(nil):onTapClose(nil, { pos = { x = 5, y = 300 } }), "toque fora tratado")
T.eq(closed_reason, nil, "toque fora das áreas: o painel fica")
T.ok(tostring(plug.diag.last_tap):find("use Fechar", 1, true) ~= nil, "o diagnóstico explica")
fakeScreen({ close_panel = true }):onTapClose(nil, { pos = { x = 5, y = 790 } })
T.eq(closed_reason, "botão Fechar", "a aba Fechar fecha")
-- mesmo com os toques nas áreas desligados, as abas e o Fechar funcionam
plug:setSetting("tap_actions", false)
closed_reason = nil
fakeScreen({ close_panel = true }):onTapClose(nil, { pos = { x = 5, y = 790 } })
T.eq(closed_reason, "botão Fechar", "Fechar sem os toques nas áreas")
local went
local s2 = fakeScreen({ page = "tasks" })
s2.goPage = function(_, p) went = p end
s2:onTapClose(nil, { pos = { x = 5, y = 790 } })
T.eq(went, "tasks", "abas sem os toques nas áreas")
plug:setSetting("tap_actions", nil)
-- quem prefere o jeito antigo liga no menu
plug:setSetting("panel_tap_close", true)
closed_reason = nil
fakeScreen(nil):onTapClose(nil, { pos = { x = 5, y = 300 } })
T.eq(closed_reason, "toque fora das áreas", "ligado: o toque fora fecha")
plug:setSetting("panel_tap_close", nil)
-- sem as páginas não há aba Fechar: o toque fora continua fechando
plug:setSetting("panel_pages", false)
closed_reason = nil
fakeScreen(nil):onTapClose(nil, { pos = { x = 5, y = 300 } })
T.eq(closed_reason, "toque fora das áreas", "sem páginas: o toque fora fecha")
plug:setSetting("panel_pages", nil)
Screen.onCloseWidget = real_close
-- o menu tem a opção
local src = readAll("repouso_menu_looks.lua") or ""
T.ok(src:find('toggle("panel_tap_close")', 1, true) ~= nil, "opção no menu")

---------------------------------------------------------------------------
local VN = require("repouso_vaultnotes")
local root = TESTDIR .. "/cofre662"
rmrf(root)
lfs.mkdir(root)

T.suite("6.6.2: modelo da nota")
local mon = os.time{ year = 2026, month = 12, day = 14, hour = 9, min = 5 }
local tue = os.time{ year = 2026, month = 12, day = 15, hour = 7, min = 30 }
T.eq(VN.dayHeading(mon), "## 14/12/2026 · segunda", "título do dia em português")
T.eq(VN.dayHeading(os.time{ year = 2026, month = 12, day = 13, hour = 12 }), "## 13/12/2026 · domingo", "domingo")
T.eq(VN.lastHeading("# A\n## 1\nx\n## 2  \ny"), "## 2", "o último título do dia")
T.eq(VN.lastHeading("# A\nx"), nil, "sem título do dia")
local tpl = VN.template("Diário", mon)
T.ok(tpl:find("^%-%-%-\ncriada: 2026%-12%-14\norigem: Kindle\n") ~= nil, "propriedades no começo")
T.ok(tpl:find("\n# Diário\n$") ~= nil, "e o título")
T.eq(VN.body(tpl), "\n# Diário\n", "as propriedades não aparecem no Kindle")
-- várias anotações no mesmo dia: um título só
local rel = VN.create(root, "Diário", mon)
T.ok(VN.append(root, rel, "primeira", mon), "anotou")
T.ok(VN.append(root, rel, "segunda\ncom duas linhas", mon + 600), "anotou de novo")
T.ok(VN.append(root, rel, "outro dia", tue), "anotou no dia seguinte")
local txt = readAll(root .. "/" .. rel)
T.eq(VN.body(txt), "\n# Diário\n\n## 14/12/2026 · segunda\n\n- 09:05 · primeira\n- 09:15 · segunda\n  com duas linhas\n"
    .. "\n## 15/12/2026 · terça\n\n- 07:30 · outro dia\n", "um título por dia, as horas embaixo")
local _, count = txt:gsub("## 14/12/2026", "")
T.eq(count, 1, "o título de hoje não se repete")
-- nota enorme: lê só o fim para achar o título do dia
local big = string.rep("linha de texto comprida o bastante\n", math.ceil(VN.MAX_READ / 34) + 10)
writeFile(root .. "/Enorme.md", big .. "\n## 14/12/2026 · segunda\n\n- 08:00 · antes\n")
T.ok(VN.append(root, "Enorme.md", "depois", mon), "anotou na nota enorme")
local tail = readAll(root .. "/Enorme.md"):sub(-80)
T.ok(tail:find("%- 08:00 · antes\n%- 09:05 · depois\n$") ~= nil, "mesmo dia: sem outro título (" .. tail .. ")")
T.ok(VN.append(root, "Enorme.md", "amanhã", tue), "no dia seguinte")
tail = readAll(root .. "/Enorme.md"):sub(-60)
T.ok(tail:find("\n\n## 15/12/2026 · terça\n\n%- 07:30 · amanhã\n$") ~= nil, "novo título no fim")
-- o Obsidian lê as propriedades: sem tabs, com o formato YAML de lista
T.ok(not tpl:find("\t", 1, true), "sem tabulação nas propriedades")

T.suite("6.6.2: corpo da nota na lista")
T.eq(VN.excerpt("---\na: 1\n---\n# Ideias\n\nprimeira linha\n- [ ] tarefa\n", "Ideias"), "primeira linha\n○ tarefa",
    "sem o título repetido e sem Markdown")
T.eq(VN.excerpt("# Outro título\ntexto", "Ideias"), "Outro título\ntexto", "título diferente do nome fica")
T.eq(VN.excerpt("# Ideias\n\n", "Ideias"), nil, "só o título: sem corpo")
local long = VN.excerpt(string.rep("ação longa ", 200), "x")
T.ok(#long <= VN.EXCERPT_CHARS + 3 and long:sub(-3) == "…", "corpo longo cortado")
T.ok(not long:sub(1, -4):find("[\192-\255]$"), "sem cortar uma letra acentuada")
-- a página Notas mostra o corpo das notas (a mais recente com mais linhas)
local fd = root .. "/pasta"
lfs.mkdir(fd)
writeFile(fd .. "/Velha.md", "# Velha\n\num\ndois\ntrês\nquatro\n")
writeFile(fd .. "/Nova.md", "# Nova\n\nalfa\nbeta\ngama\ndelta\n")
lfs.touch(fd .. "/Velha.md", mon - 7200)
lfs.touch(fd .. "/Nova.md", mon - 60)
-- nota lida pela metade: a última linha (talvez partida) fica de fora
writeFile(fd .. "/Grande.md", "# Grande\n\n" .. string.rep("é", VN.PREVIEW_BYTES))
lfs.touch(fd .. "/Grande.md", mon - 9000)
plug:setSetting("obsidian_vault", fd)
plug:setSetting("obsidian_note", nil)
local d = VN.pageData(plug, mon)
T.eq(d.list[1].excerpt, "alfa\nbeta\ngama\ndelta", "corpo da mais recente")
T.eq(d.list[2].excerpt, "um\ndois\ntrês\nquatro", "corpo das outras")
T.eq(d.list[3].excerpt, nil, "linha partida de fora")
local pctx = plug:buildContext("standby")
pctx.pages, pctx.page, pctx.notes = V.PAGES, "notes", d
local pv = V.build(pctx)
local all = textsOf(pv)
T.ok(all:find("alfa\nbeta\ngama\ndelta", 1, true) ~= nil, "o corpo aparece sem abrir a nota")
T.ok(all:find("um\ndois", 1, true) ~= nil, "também das outras")
T.eq(hitsOf(pv).note, 3, "tocar abre a nota inteira")
-- muitas notas compridas: a página não passa da tela
for i = 1, 12 do
    writeFile(fd .. "/N" .. i .. ".md", "# N" .. i .. "\n\n" .. string.rep("texto comprido de uma nota ", 30) .. "\n")
end
local d2 = VN.pageData(plug, mon)
pctx = plug:buildContext("standby")
pctx.pages, pctx.page, pctx.notes = V.PAGES, "notes", d2
local okb, built = pcall(V.build, pctx)
T.ok(okb and built:getSize().h <= require("device").screen:getHeight(), "cabe na tela")

T.suite("6.6.2: Anotar em tela cheia")
local Panels = require("repouso_panels")
plug:setSetting("obsidian_vault", root)
plug:setSetting("obsidian_note", rel)
local real_changed = plug.vaultChanged
plug.vaultChanged = function() end
S.shown = {}
Panels.noteAppend(plug, rel, function() end)
local dlg = S.shown[#S.shown]
T.ok(dlg and dlg.fullscreen and dlg.add_scroll_buttons, "tela cheia, como Editar")
T.ok(dlg.allow_newline, "várias linhas")
T.ok(type(dlg.description) == "string" and dlg.description:find("outro dia", 1, true) ~= nil, "o fim da nota em cima")
T.ok(not dlg.description:find("criada:", 1, true), "sem as propriedades")
dlg.input = "pelo teste"
dlg.buttons[1][2].callback()
T.ok(readAll(root .. "/" .. rel):find("· pelo teste\n$") ~= nil, "gravou")
T.eq(Panels.noteContext(VN, ""), "A nota está vazia: esta será a primeira anotação.", "nota vazia")
local ctx5 = Panels.noteContext(VN, "a\nb\nc\nd\ne\nf\ng\n")
T.eq(ctx5, "c\nd\ne\nf\ng", "as cinco últimas linhas")
plug.vaultChanged = real_changed
plug:setSetting("obsidian_vault", nil)
plug:setSetting("obsidian_note", nil)
rmrf(root)

---------------------------------------------------------------------------
T.suite("6.6.2: Leitura: capa não sobe por cima do clima")
-- o caso da foto: capa grande e, ao lado dela, capítulo e "neste livro";
-- o bloco do livro tem de medir o texto todo (antes media sem essas linhas,
-- ficava mais baixo e o KOReader o centralizava: a capa subia)
local rctx = plug:buildContext("screensaver")
rctx.show_covers = true
rctx.current_book = { file = "/l/x.epub", title = "Um livro", author_text = "Autora", percent = 0.13,
    page = 48, pages = 332, left_text = "faltam ~10 h · ~52 dias no seu ritmo",
    chapter_text = "cap. 2", chapter_num = "2", chapter_left = 14, read_text = "2 h 10 lidos · em 4 dias" }
local before = #S.late_inserts
local function realH(w)
    V.relayout(w)
    return w:getSize().h
end
for _, ch in ipairs({ 150, 200, 260, 320, 400 }) do
    local bw = V.readingBook(rctx, 528, ch)
    local reported = bw:getSize().h
    local row = (bw.dimen and bw or bw[1])[1] -- LeftContainer › linha (capa e texto)
    local real = realH(row)
    T.ok(real <= reported, string.format("capa %d: o bloco mede o texto todo (%d ≤ %d)", ch, real, reported))
    T.ok(reported >= ch, "e a capa inteira")
end
T.eq(#S.late_inserts, before, "nenhuma linha incluída depois da medida")

---------------------------------------------------------------------------
T.suite("6.6.4: Leitura: próximas leituras e sem estatísticas")
local actx = plug:buildContext("screensaver")
actx.xray_people = nil
actx.aside = { label = "PRÓXIMAS LEITURAS", list = {
    { name = "Uma lembrança chamada Império", desc = "Arkady Martine", file = "/c" },
    { name = "Nós", desc = "Ievguêni Zamiátin", file = "/b" } } }
-- pouco espaço: uma linha por livro ("Título — Autor")
local pw = (V.readingPeople(actx, 528, 80))
local aside_txt = textsOf(pw)
T.ok(aside_txt:find("Uma lembrança chamada Império", 1, true) ~= nil, "o título do livro vem inteiro (" .. aside_txt:gsub("\n", " | ") .. ")")
local function maxWidthOf(w, want)
    if type(w) ~= "table" then return nil end
    if w.text == want then return w.max_width end
    for _, c in ipairs(w) do
        local m = maxWidthOf(c, want)
        if m then return m end
    end
end
local long_name = "Dona Cecília Albuquerque de Souza Lima"
local ppl = V.readingPeople({ xray_people = { { name = long_name, desc = "x" } }, xray_where = "cap. 1" }, 300, 60)
T.eq(maxWidthOf(ppl, long_name), math.floor(300 * 0.45), "o nome de um personagem ainda cede espaço para o papel")
T.eq(maxWidthOf(pw, "Uma lembrança chamada Império"), 528, "o título pode usar a linha inteira")
-- sem estatísticas, a capa fica maior (o espaço delas)
local sctx = plug:buildContext("screensaver")
sctx.template, sctx.show_covers = "reading", true
sctx.current_book = { file = "/l/x.epub", title = "Um livro", author_text = "Autora", percent = 0.13, page = 1, pages = 10 }
sctx.stats = { today_secs = 900, streak = 4, avg7_secs = 1320 }
sctx.reading_week = { days = {}, total = 0 }
for i = 1, 7 do sctx.reading_week.days[i] = { day = os.time() - (7 - i) * 86400, secs = i * 300 } end
local function coverH(c)
    local found
    local function walk(w, depth)
        if type(w) ~= "table" or depth > 40 or found then return end
        if w.bordersize and w[1] and w[1].dimen and w.color then found = w:getSize().h; return end
        for _, ch in ipairs(w) do walk(ch, depth + 1) end
        if w[1] == nil and w.widget then walk(w.widget, depth + 1) end
    end
    walk(V._buildReadingTemplate(c, 528, 690), 0)
    return found
end
local with_stats = coverH(sctx)
sctx.stats, sctx.reading_week = nil, nil
local without = coverH(sctx)
T.ok(with_stats and without and without > with_stats,
    string.format("sem estatísticas a capa cresce (%s → %s)", tostring(with_stats), tostring(without)))
