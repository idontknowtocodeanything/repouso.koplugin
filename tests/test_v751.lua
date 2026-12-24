-- 7.5.1: botões das notícias, figuras sem distorção, Obsidian opcional,
-- ligações e grafo nas notas locais, ligações sublinhadas e a tela de
-- descanso acima das janelas.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")

T.suite("7.5.1: tamanho da figura lido do cabeçalho")
local function be32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
local function le16(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local pad = string.rep("\0", 40)
local png = "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(321) .. be32(123) .. pad
local gif = "GIF89a" .. le16(321) .. le16(123) .. pad
local jpg = "\255\216" .. "\255\224\0\16" .. string.rep("J", 14) .. "\255\192\0\17\8" .. string.char(0, 123, 1, 65) .. pad
local webp = "RIFF\0\0\0\0WEBPVP8 \0\0\0\0" .. "\0\0\0\157\1\42" .. le16(321) .. le16(123) .. pad
for name, img in pairs({ png = png, gif = gif, jpeg = jpg, webp = webp }) do
    local w, h = Panels.imageSize(img)
    T.ok(w == 321 and h == 123, name .. ": 321×123")
end
T.eq(Panels.imageSize("lixo" .. pad), nil, "formato desconhecido: nil")
T.eq(Panels.imageSize(nil), nil, "sem dados: nil")

T.suite("7.5.1: figura cabe na tela sem distorcer")
do
    local Http = require("repouso_http")
    local real_req = Http.request
    local asked
    local RI = { renderImageData = function(_, _, _, _, w, h)
        asked = { w = w, h = h }
        return { getWidth = function() return w or 2000 end, getHeight = function() return h or 1000 end }
    end, scaleBlitBuffer = function(_, _, w, h) return { getWidth = function() return w end, getHeight = function() return h end } end }
    package.loaded["ui/renderimage"] = RI
    Http.request = function() return png end
    local bb = Panels.fetchFigure("https://x.example/a.png", 600, 700)
    T.eq(asked.w, 321, "pequena: largura original")
    T.eq(asked.h, 123, "pequena: altura original")
    T.ok(bb ~= nil, "devolve a figura")
    Http.request = function() return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(1200) .. be32(400) .. pad end
    Panels.fetchFigure("u", 600, 700)
    T.ok(asked.w == 600 and asked.h == 200, "larga: 600×200 (3:1 mantido)")
    Http.request = function() return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(500) .. be32(1400) .. pad end
    Panels.fetchFigure("u", 600, 700)
    T.ok(asked.h == 700 and asked.w == 250, "alta: 250×700 (proporção mantida)")
    Http.request = function() return "\137PNG\r\n\26\n" .. be32(13) .. "IHDR" .. be32(8000) .. be32(8000) .. pad end
    local nb, err = Panels.fetchFigure("u", 600, 700)
    T.ok(nb == nil and tostring(err):find("grande", 1, true), "gigante: recusa antes de decodificar")
    -- sem tamanho no cabeçalho: decodifica e reduz na mesma proporção
    Http.request = function() return "????" .. pad end
    local fb = Panels.fetchFigure("u", 600, 700)
    T.ok(asked.w == nil and asked.h == nil, "sem cabeçalho: decodifica no tamanho dela")
    T.ok(fb:getWidth() == 600 and fb:getHeight() == 300, "e reduz para 600×300 (2:1)")
    Http.request = real_req
    package.loaded["ui/renderimage"] = nil
end

T.suite("7.5.1: integração com o Obsidian opcional")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
Dashboard.current = plug
plug.refreshPanel = function() end
local vdir = (os.getenv("TESTDIR") or "/tmp") .. "/v751cofre"
os.execute("rm -rf '" .. vdir .. "'; mkdir -p '" .. vdir .. "'")
plug:setSetting("obsidian_vault", vdir)
plug:setSetting("obsidian_cloud", { name = "K", address = "https://dav.example/dav" })
T.eq(plug:getSetting("obsidian_vault"), vdir, "ligada: o cofre aparece")
plug:setObsidianEnabled(false)
T.eq(plug:getSetting("obsidian_vault"), nil, "desligada: sem cofre")
T.eq(plug:vaultCloudRef(), nil, "desligada: sem servidor (não sincroniza)")
local VN = require("repouso_vaultnotes")
T.eq(VN.space(plug), "local", "desligada: só as notas locais")
local rows = Panels.panelSettingsRows(plug, "notes")
T.eq(#rows, 1, "ajustes da página Notas: só o interruptor")
T.ok(rows[1].on == false and rows[1].toggle, "interruptor desligado")
local d = VN.pageData(plug)
T.ok(d.obsidian_off and not d.has_vault, "a página sabe que está desligada")
local V = require("repouso_view")
local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return table.concat(acc, "\n") end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    for _, k in ipairs({ "widget", "pages" }) do if type(w[k]) == "table" then texts(w[k], acc, seen) end end
    return table.concat(acc, "\n")
end
local okb, pw = pcall(V.build, { mode = "standby", now = os.time(), pages = V.PAGES, page = "notes", notes = d, events = {}, books = {} })
local pt = okb and texts(pw) or ""
T.ok(okb, "a página Notas monta")
T.ok(not pt:find("Obsidian", 1, true) and not pt:find("Escolher a pasta do cofre", 1, true), "sem nada do Obsidian na página")
rows[1].toggle()
T.eq(plug:getSetting("obsidian_vault"), vdir, "ligada de novo: a pasta escolhida voltou")
T.ok(plug:vaultCloudRef() ~= nil, "e o servidor também")
local items = plug:vaultItems()
T.eq(items[#items].text, "Integração com o Obsidian", "no menu do cofre, o interruptor por último")
T.ok(items[#items].checked_func() == true, "marcado quando ligada")
plug:setSetting("obsidian_cloud", nil)

T.suite("7.5.1: ligações e grafo nas notas locais")
do
    plug:setObsidianEnabled(false)
    local ld = VN.localDir(plug)
    T.ok(ld ~= nil, "a pasta das notas locais")
    local function write(name, body) local f = io.open(ld .. "/" .. name, "w"); f:write(body); f:close() end
    write("Ideia.md", "Uma ideia que leva a [[Outra]].\n")
    write("Outra.md", "A outra nota.\n")
    require("repouso_vaultnav").invalidate()
    S.shown = {}
    local pop = Panels.showNote(plug, "Ideia.md")
    T.ok(pop ~= nil, "a nota local abre")
    local names = {}
    for _, b in ipairs(Popup.allActions(pop.buttons)) do names[b.text] = true end
    T.ok(names["Ligações"], "com Ligações")
    T.ok(not names["Grafo"], "7.23: o Grafo fica em Ligações")
    local Index = require("repouso_vaultindex")
    T.ok(Index.pathFor(plug, true) ~= Index.pathFor(plug), "índice próprio das notas locais")
    T.ok(tostring(Index.pathFor(plug, true)):find("local%-index%.lua$"), "local-index.lua")
    local ok = pcall(Panels.noteLinks, plug, "Ideia.md", function() end)
    T.ok(ok, "Ligações abre sem erro")
    T.ok(texts(S.shown[#S.shown].pages):find("Outra", 1, true), "mostra a nota ligada")
    plug:setObsidianEnabled(true)
end

T.suite("7.5.1: ligação sublinhada")
local Markdown = require("repouso_markdown")
local b = Markdown.blocks("Veja [[Nota|a nota]].\n\nDuas [[X]] e [[Y]].", { underline = true })
T.eq(b[1].link, "Nota", "a ligação que o toque abre")
T.ok(b[1].text:find("a\204\178 n\204\178o\204\178t\204\178a\204\178", 1, true), "sublinhada (U+0332), sem marcar os espaços")
T.eq(b[2].text, "Duas X e Y.", "duas ligações (sem toque): sem sublinhado")
T.eq(Markdown.blocks("[[Z]]")[1].text, "Z", "sem a opção: como antes")
T.eq(Markdown.mark_links, nil, "a marca não fica ligada")
T.eq(Markdown.plainText(Markdown.underline("ab")), "ab", "plainText tira o sublinhado")
do
    local p = Panels.showNewsText(plug, { title = "M", feed = "F", time = os.time(), link = "https://n.example/u" }, "texto", true)
    p:onTextSelected("a\204\178b\204\178 c")
    T.ok(p._select_dialog and p._select_dialog.buttons[1][1].text == "Copiar", "a seleção oferece Copiar")
    p._select_dialog.buttons[1][1].callback()
    T.eq(Popup.clipboard, "ab c", "copiar sai sem o sublinhado")
end

T.suite("7.5.1: tela de descanso acima das janelas do Repouso")
do
    local SSW = { modal = nil }
    package.loaded["ui/widget/screensaverwidget"] = SSW
    pcall(Dashboard.patchScreensaver)
    T.eq(SSW.modal, true, "a classe da tela de descanso fica modal")
    package.loaded["ui/widget/screensaverwidget"] = nil
end

T.suite("7.5.1: botões grandes na página Notícias")
do
    local news = { { title = "Manchete", feed = "F", time = os.time(), meta = "F" } }
    local okn, nw = pcall(V.build, { mode = "standby", now = os.time(), pages = V.PAGES, page = "news", news_items = news, events = {}, books = {} })
    T.ok(okn, "monta")
    local found = {}
    local function walk(w, seen)
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        if w.bordersize and w.bordersize > 0 then
            local t = texts(w)
            if t:find("Jornal do dia", 1, true) then found.j = true end
            if t:find("Atualizar", 1, true) then found.a = true end
        end
        for _, ch in ipairs(w) do walk(ch, seen) end
        if type(w.widget) == "table" then walk(w.widget, seen) end
    end
    walk(nw, {})
    T.ok(found.j and found.a, "Jornal do dia e Atualizar com borda")
end

T.suite("7.5.1: sem Destacar na seleção do Jornal do dia")
do
    local function reader(file)
        local removed = {}
        local hl = { removeFromHighlightDialog = function(_, idx) removed[#removed + 1] = idx end }
        return { ui = { document = { file = file }, highlight = hl } }, removed
    end
    local jp, removed = reader("/mnt/us/koreader/.cache/jornal/jornal-2026-12-17.html")
    Dashboard.hideJornal(jp)
    T.eq(table.concat(removed, ","), "02_highlight", "jornal: o botão Destacar sai")
    Dashboard.hideJornal(jp)
    T.eq(#removed, 1, "uma vez só")
    local other, r2 = reader("/mnt/us/livros/um livro.epub")
    Dashboard.hideJornal(other)
    T.eq(#r2, 0, "outro livro: Destacar continua")
end
