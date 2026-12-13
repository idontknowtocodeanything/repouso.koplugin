-- 4.5: nota do livro (Tomedown), só leitura.
local T = require("testlib")
local S = require("stubs")
local lfs = require("lfs")
local Notes = require("repouso_notes")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")
local V = require("repouso_view")

local c = V.palette(false)
local plugin = {
    settings = {},
    getSetting = function(self, k) return self.settings[k] end,
    isDarkRender = function() return false end,
}

local NOTE = [==[
---
tomedown: "1.0"
title: "Grande Sertão: Veredas"
author: "João Guimarães Rosa"
status: "reading"
progress: "38%"
highlights: 4
special: 1
---
## Minhas notas... <!-- tomedown:notes -->
Ler junto com o [[Diário|diário]].

**Rever** a travessia.

<!-- tomedown:begin body hash=1 — não edite -->

# Grande Sertão: Veredas
### por João Guimarães Rosa

> [!book] Painel de leitura
> - **Status:** ● **Lendo** (38%)

> [!highlight]- ★ Grifos especiais (1)
> “Viver é muito perigoso.”
> — *Parte 1 · p. 3*

---

# Parte 1

> [!highlight]
> Viver é muito perigoso.

- **p. 3** · 16 nov 2026 | 10:20

> **O real** não está na saída nem na chegada. ^hl-abc123

- **p. 50** · 17 nov 2026 | 10:20
  - **Context:** *…antes. …depois.*
  - **Nota** — *ligar com o prólogo*

![Nota manuscrita · p. 60](drawings/x.svg) ^hl-1

- **p. 60** · 18 nov 2026 | 12:05 · ✍️ Nota manuscrita
  - **Nota** — *seta na margem*

> [!note] Nota pessoal
> - item solto

## Subcapítulo

> Linha um
>
> Linha dois

- **p. 90**

---

# Marcadores

> Rever o epílogo

- **p. 120**

<!-- tomedown:end body -->
depois do fim não conta
]==]

T.suite("4.5: lê a nota do Tomedown")
local n = Notes.parse(NOTE)
T.eq(n.title, "Grande Sertão: Veredas", "título")
T.eq(n.author, "João Guimarães Rosa", "autor")
T.eq(n.progress, "38%", "progresso")
T.eq(n.highlights, 4, "grifos")
T.eq(n.special, 1, "especiais")
T.ok(n.mynotes and n.mynotes:find("Ler junto", 1, true), "minhas notas")
T.ok(not n.mynotes:find("tomedown", 1, true), "sem o título técnico")
T.eq(#n.sections, 3, "seções: Parte 1, Subcapítulo, Marcadores (o painel do topo não entra)")
local p1 = n.sections[1]
T.eq(p1.title, "Parte 1", "capítulo")
T.eq(p1.items[1].quote, "Viver é muito perigoso.", "grifo especial")
T.eq(p1.items[1].special, true, "marcado como especial")
T.eq(p1.items[1].page, "3", "página")
T.eq(p1.items[2].quote, "O real não está na saída nem na chegada.", "sem negrito e sem ^id")
T.eq(p1.items[2].note, "ligar com o prólogo", "nota (o contexto fica de fora)")
T.eq(p1.items[3].quote, nil, "nota manuscrita sem citação")
T.eq(p1.items[3].page, "60", "página da manuscrita")
T.ok(p1.items[3].note and p1.items[3].note:find("seta na margem", 1, true), "nota da manuscrita")
T.eq(n.sections[2].items[1].quote, "Linha um\nLinha dois", "citação com dois parágrafos")
T.eq(n.sections[3].items[1].quote, "Rever o epílogo", "marcadores")
for _, s in ipairs(n.sections) do
    for _, it in ipairs(s.items) do
        T.ok(not (it.quote or ""):find("depois do fim", 1, true), "para no fim da zona")
    end
end
T.eq(Notes.clean("[[a|b]] e [[c]] e [d](http://x) e *i* e ==m== ^hl-1"), "b e c e d e i e m", "limpa o markdown")

T.suite("4.5: textos estranhos não quebram")
for _, s in ipairs({ "", "---", "---\n---\n", "# só título", "> solto\n", "<!-- tomedown:begin body -->\n# A\n# B\n> x",
        "---\ntitle: x\n", string.rep("> [!highlight]\n", 50), string.rep("# C\n> q\n- **p. 1**\n", 2000) }) do
    local ok, r = pcall(Notes.parse, s)
    T.ok(ok and type(r) == "table", "parse de texto estranho")
end
local big = Notes.parse("---\ntomedown: 1\n---\n# T\n# C\n" .. string.rep("> q\n- **p. 1**\n\n", 3000))
T.ok(big.count <= 400, "no máximo 400 grifos")

T.suite("4.5: acha a nota no Kindle")
local dir = S.dir .. "/tomedown"
lfs.mkdir(dir)
lfs.mkdir(dir .. "/João Guimarães Rosa")
lfs.mkdir(dir .. "/covers")
local function write(p, s) local f = assert(io.open(p, "w")); f:write(s); f:close() end
write(dir .. "/João Guimarães Rosa/João Guimarães Rosa - Grande Sertão.md", NOTE)
write(dir .. "/covers/falsa.md", NOTE:gsub("38%%", "99%%"))
write(dir .. "/00 - Index.md", "---\ntomedown: 1\ntitle: \"Grande Sertão: Veredas\"\n---\n")
S.settings.tomedown = { local_dir = dir }
Notes.forget()
T.eq(Notes.dir(), dir, "pasta do Tomedown")
local p = Notes.find("/livros/gsv.epub", { title = "Grande sertão — veredas", author = "João Guimarães Rosa" })
T.eq(p, dir .. "/João Guimarães Rosa/João Guimarães Rosa - Grande Sertão.md", "busca pelo cabeçalho (sem capas nem índice)")
T.eq(Notes.find("/livros/outro.epub", { title = "Outro livro" }), nil, "livro sem nota")
-- o registro do Tomedown tem prioridade
write(dir .. "/Registro.md", NOTE:gsub("38%%", "77%%"))
S.settings.tomedown = { local_dir = dir, exports = { ["/livros/reg.epub"] = { base = "Registro" } } }
Notes.forget()
local note = Notes.load("/livros/reg.epub", { title = "Nada a ver" })
T.eq(note and note.progress, "77%", "caminho do registro do Tomedown")
-- cache: a segunda busca não varre a pasta
Notes.find("/livros/outro.epub", { title = "Outro livro" })
local scans = 0
local real_dir = lfs.dir
lfs.dir = function(...) scans = scans + 1; return real_dir(...) end
Notes.find("/livros/outro.epub", { title = "Outro livro" })
lfs.dir = real_dir
T.eq(scans, 0, "resultado guardado na sessão")
S.settings.tomedown = { local_dir = S.dir .. "/nao-existe" }
T.eq(Notes.dir(), nil, "sem pasta: nil")

T.suite("4.5: janela da nota")
S.settings.tomedown = { local_dir = dir }
Notes.forget()
local w = Popup.contentWidth()
local items = Panels.bookNoteItems(w, c, n)
local maxh = Popup.fixedBodyHeight()
for _, it in ipairs(items) do
    local wd = it.widget or it
    T.ok(wd:getSize().h <= maxh, "nenhum item maior que a página")
end
S.shown = {}
local orig_info = Panels.bookInfo
Panels.bookInfo = function(f)
    if f:find("outro", 1, true) then return { file = f, title = "Outro livro" } end
    return { file = f, title = "Grande Sertão: Veredas", author = "João Guimarães Rosa" }
end
local pop = Panels.showBookNote(plugin, "/livros/gsv.epub")
T.ok(pop and pop.title == "Nota do livro", "abre a janela")
T.eq(pop and pop.subtitle, "Grande Sertão: Veredas", "subtítulo com o livro")
T.ok(pop and #pop.pages >= 1, "com páginas")
S.shown = {}
local none = Panels.showBookNote(plugin, "/livros/outro.epub")
T.eq(none, nil, "sem nota: sem janela")
T.ok(S.shown[1] and tostring(S.shown[1].text):find("Tomedown", 1, true), "avisa que não há nota")
-- nota vazia (só cabeçalho)
local empty = Panels.bookNoteItems(w, c, Notes.parse("---\ntomedown: 1\n---\n"))
T.ok(#empty >= 1, "nota sem grifos mostra aviso")
-- botão Nota na janela do livro
S.shown = {}
local bp = Panels.showBook(plugin, "/livros/gsv.epub", true)
local names = {}
for _, b in ipairs(bp.buttons) do table.insert(names, b.text) end
T.ok(table.concat(names, ","):find("Nota", 1, true), "botão Nota com o Tomedown instalado")
S.settings.tomedown = { local_dir = S.dir .. "/nao-existe" }
bp = Panels.showBook(plugin, "/livros/gsv.epub", true)
names = {}
for _, b in ipairs(bp.buttons) do table.insert(names, b.text) end
T.ok(not table.concat(names, ","):find("Nota", 1, true), "sem Tomedown, sem botão")
T.ok(table.concat(names, ","):find("Fechar", 1, true), "sem Tomedown, com Fechar")
Panels.bookInfo = orig_info
S.settings.tomedown = nil
Notes.forget()


T.suite("4.5: ensaio do primeiro bloqueio")
local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
S.runScheduled()
d:setSetting("screensaver_enabled", true)
local tests_run = 0
local orig_lt = Dashboard.lockTest
Dashboard.lockTest = function(self) tests_run = tests_run + 1; return orig_lt(self) end
Dashboard._rehearsed = nil
d:warmCaches()
T.eq(tests_run, 1, "o pré-cálculo ensaia a tela de descanso")
T.ok(Dashboard.diag.rehearsal ~= nil, "tempo do ensaio guardado no diagnóstico")
d:warmCaches()
T.eq(tests_run, 1, "uma vez só (por dia e configuração)")
d:setSetting("show_quote", true)
d:warmCaches()
T.eq(tests_run, 2, "de novo depois de mudar as configurações")
d:setSetting("screensaver_enabled", false)
d:warmCaches()
T.eq(tests_run, 2, "tela de descanso desligada: sem ensaio")
Dashboard.lockTest = function() error("falha no ensaio") end
d:setSetting("screensaver_enabled", true)
local okw = pcall(d.warmCaches, d)
T.ok(okw, "erro no ensaio não derruba o pré-cálculo")
Dashboard.lockTest = orig_lt

T.suite("4.5: caixas do tamanho do texto")
local qf = require("ui/font"):getFace("x", 20)
local short = Panels.cappedBox("Curto.", qf, 400, c.text, c.bg, 9)
local line = math.floor(1.3 * 20 + 0.5)
T.ok(short:getSize().h < line * 2, "grifo curto ocupa uma linha, não nove")
local long = Panels.cappedBox(string.rep("palavra comprida ", 400), qf, 400, c.text, c.bg, 9)
T.eq(long:getSize().h, line * 9, "grifo enorme para em nove linhas")
T.eq(long.height_overflow_show_ellipsis, true, "com reticências")
local few = Panels.bookNoteItems(w, c, Notes.parse(NOTE))
local total = 0
for _, it in ipairs(few) do total = total + (it.widget or it):getSize().h end
T.ok(#Popup.paginate(few, Popup.fixedBodyHeight(), w, true) <= 2, "nota pequena cabe em até duas páginas")
