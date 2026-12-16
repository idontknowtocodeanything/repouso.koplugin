-- 7.0: a área de leitura da página Notas: o texto da nota escolhida no
-- próprio painel, uma página por vez, antes de abrir a nota.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local V = require("repouso_view")
local VN = require("repouso_vaultnotes")
local Screen = require("repouso_screen")
local lfs = require("libs/libkoreader-lfs")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
Dashboard.current = plug

local function writeFile(path, data)
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end
local function hitsOf(view)
    local out, list = {}, {}
    for _, h in ipairs(view.repouso_hits or {}) do
        for k in pairs(h.action or {}) do out[k] = (out[k] or 0) + 1 end
        list[#list + 1] = h.action
    end
    return out, list
end
local function textsOf(w, acc)
    acc = acc or {}
    if type(w) ~= "table" then return acc end
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, c in ipairs(w) do textsOf(c, acc) end
    return table.concat(acc, "\n"), acc
end
local function pageView(d)
    local ctx = plug:buildContext("standby")
    ctx.pages, ctx.page, ctx.notes = V.PAGES, "notes", d
    return V.build(ctx)
end
local function find(list, key)
    for _, a in ipairs(list) do if a[key] then return a end end
end

---------------------------------------------------------------------------
T.suite("7.0: páginas da área de leitura")
local P = V.notePages({ 10, 10, 10, 10, 10 }, 25, false)
T.eq(#P, 3, "do começo: 2 + 2 + 1")
T.eq(P[1][1] .. "-" .. P[1][2], "1-2", "primeira página")
T.eq(P[3][1] .. "-" .. P[3][2], "5-5", "a última, curta")
P = V.notePages({ 10, 10, 10, 10, 10 }, 25, true)
T.eq(P[#P][1] .. "-" .. P[#P][2], "4-5", "do fim: a última cheia")
T.eq(P[1][1] .. "-" .. P[1][2], "1-1", "e a primeira curta")
P = V.notePages({ 10, 99, 10 }, 25, false)
T.eq(#P, 3, "parágrafo maior que a área fica sozinho")
T.eq(#V.notePages({}, 25, false), 0, "sem parágrafos: sem páginas")
P = V.notePages({ 10, 10, 10, 10 }, 25, false, { [2] = true })
T.eq(P[1][1] .. "-" .. P[1][2], "1-1", "título no pé passa para a próxima página")
T.eq(P[2][1] .. "-" .. P[2][2], "2-3", "junto do texto dele")
P = V.notePages({ 10, 10, 10, 10 }, 25, true, { [2] = true })
T.eq(P[#P][1] .. "-" .. P[#P][2], "4-4", "do fim: o título leva o primeiro parágrafo")
T.eq(P[#P - 1][1] .. "-" .. P[#P - 1][2], "2-3", "título e texto juntos")

---------------------------------------------------------------------------
T.suite("7.0: pasta: escolher a nota e ver o texto")
local fd = TESTDIR .. "/cofre70"
os.execute("rm -rf '" .. fd .. "'")
lfs.mkdir(fd)
local now = os.time()
writeFile(fd .. "/Alfa.md", "# Alfa\n\ntexto da alfa\n")
writeFile(fd .. "/Beta.md", "# Beta\n\ntexto da beta\n")
lfs.touch(fd .. "/Alfa.md", now - 60)
lfs.touch(fd .. "/Beta.md", now - 3600)
local long = {}
for i = 1, 120 do long[#long + 1] = "parágrafo " .. i .. " " .. string.rep("palavra ", 12) end
writeFile(fd .. "/Gama.md", "# Gama\n\n" .. table.concat(long, "\n\n") .. "\n")
lfs.touch(fd .. "/Gama.md", now - 7200)
plug:setSetting("obsidian_note", nil)
plug:setSetting("obsidian_vault", fd)
VN.setView(nil)
local d = VN.pageData(plug, now)
T.eq(d.mode, "folder", "pasta")
T.eq(d.note.rel, "Alfa.md", "a mais recente escolhida de início")
local v = pageView(d)
local t = textsOf(v)
T.ok(t:find("▸ Alfa", 1, true) ~= nil, "o título escolhido marcado")
T.ok(t:find("texto da alfa", 1, true) ~= nil, "o texto dela sem abrir")
T.ok(t:find("texto da beta", 1, true) == nil, "o das outras não")
local h, list = hitsOf(v)
T.eq(h.note_pick, 2, "as outras duas: tocar escolhe")
T.eq(h.note_page, nil, "nota curta: sem páginas")
-- escolher a Gama pelo toque (mesmo com os toques nas áreas desligados)
plug:setSetting("tap_actions", false)
local refreshed = 0
local real_refresh = plug.refreshPanel
plug.refreshPanel = function() refreshed = refreshed + 1 end
local function tap(action)
    local f = setmetatable({}, { __index = Screen })
    f.plugin, f.mode, f.static = plug, "standby", false
    f.hitAt = function() return action end
    f.sincePopup = function() return nil end
    return f:onTapClose(nil, { pos = { x = 5, y = 300 } })
end
local pick
for _, a in ipairs(list) do if a.note_pick == "Gama.md" then pick = a end end
T.ok(pick ~= nil, "a Gama na lista")
T.ok(tap(pick), "toque tratado")
T.eq(VN.view.rel, "Gama.md", "a Gama escolhida")
T.eq(refreshed, 1, "o painel redesenha")
d = VN.pageData(plug, now)
T.eq(d.note.rel, "Gama.md", "a área mostra a Gama")
v = pageView(d)
t = textsOf(v)
T.ok(t:find("parágrafo 1 ", 1, true) ~= nil, "nota de pasta: do começo")
T.ok(t:find("parágrafo 120 ", 1, true) == nil, "o fim só nas páginas seguintes")
T.ok(t:find("1 / ", 1, true) ~= nil, "indicador da página")
h, list = hitsOf(v)
T.eq(h.note_page, 2, "só Abaixo (Acima apagado na primeira; 7.3: ▼ e a metade direita do texto)")
local down = find(list, "note_page")
T.eq(down.note_page.page, 2, "Abaixo vai à página 2")
tap(down)
T.eq(VN.view.page, 2, "página guardada")
d = VN.pageData(plug, now)
T.eq(d.note.page, 2, "e lida de volta")
v = pageView(d)
t = textsOf(v)
T.ok(t:find("2 / ", 1, true) ~= nil, "página 2")
T.ok(t:find("parágrafo 1 ", 1, true) == nil, "sem a primeira página")
h = hitsOf(v)
T.eq(h.note_page, 4, "Acima e Abaixo (7.3: botões e as duas metades do texto)")
-- a nota mudou: volta ao começo
writeFile(fd .. "/Gama.md", "# Gama\n\nnova\n\n" .. table.concat(long, "\n\n") .. "\n")
d = VN.pageData(plug, now)
T.eq(d.note.page, nil, "nota mudou: trecho esquecido")
-- página pedida além do fim: a última
VN.setView("Gama.md", 999, d.note.mtime)
d = VN.pageData(plug, now)
v = pageView(d)
t = textsOf(v)
T.ok(t:find("parágrafo 120 ", 1, true) ~= nil, "além do fim: a última página")
-- nota escolhida apagada: volta à mais recente
VN.setView("Sumiu.md")
local dz = VN.pageData(plug, now)
T.eq(dz.note.rel, dz.list[1].rel, "nota que sumiu: a mais recente")
-- cabe na tela
local okb, built = pcall(pageView, VN.pageData(plug, now))
T.ok(okb and built:getSize().h <= require("device").screen:getHeight(), "cabe na tela")

---------------------------------------------------------------------------
T.suite("7.0: nota só: do fim, com páginas")
writeFile(fd .. "/Gama.md", "# Gama\n\n" .. table.concat(long, "\n\n") .. "\n")
plug:setSetting("obsidian_note", "Gama.md")
VN.setView(nil)
d = VN.pageData(plug, now)
T.eq(d.mode, "note", "nota só")
v = pageView(d)
t = textsOf(v)
T.ok(t:find("parágrafo 120 ", 1, true) ~= nil, "o fim (o mais recente) primeiro")
T.ok(t:find("parágrafo 1 ", 1, true) == nil, "o começo nas páginas de cima")
h, list = hitsOf(v)
T.eq(h.note_page, 2, "só Acima na última página (7.3: ▲ e a metade esquerda)")
local up = find(list, "note_page")
T.ok(up.note_page.page < 999 and up.note_page.page >= 1, "Acima vai à anterior")
T.ok(h.note >= 1 and (h.note_hold or 0) >= 2, "o Abrir abre a nota; 7.3: o toque longo no texto, a edição")
-- nota enorme: só os últimos parágrafos na área (o resto, ao abrir)
local huge = {}
for i = 1, 400 do huge[#huge + 1] = "- item " .. i end
writeFile(fd .. "/Gama.md", table.concat(huge, "\n") .. "\n")
d = VN.pageData(plug, now)
T.eq(#d.note.blocks, VN.VIEW_BLOCKS, "até VIEW_BLOCKS parágrafos")
T.ok(d.note.cut_before and d.note.blocks[#d.note.blocks].text:find("400", 1, true) ~= nil, "os do fim")

plug.refreshPanel = real_refresh
plug:setSetting("tap_actions", nil)
plug:setSetting("obsidian_vault", nil)
plug:setSetting("obsidian_note", nil)
VN.setView(nil)
os.execute("rm -rf '" .. fd .. "'")
