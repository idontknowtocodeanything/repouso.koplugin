-- 7.27: the Pen sheet with only the essentials (what was removed stays for those who
-- use it), "Drawings" on a loose drawing and no font smaller than 12.
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local HN, Tools = require("repouso_handnote"), require("repouso_handnote_tools")
local UI, Style, I18n = require("repouso_handnote_ui"), require("repouso_style"), require("repouso_i18n")
local KEYS = { "ics_dir", "notes_space", "handnote_pen_kind", "handnote_size", "handnote_stab", "handnote_pen",
    "handnote_straighten", "handnote_fold", "handnote_bar" }
local old = {}
for _, k in ipairs(KEYS) do old[k] = plug:getSetting(k); plug:setSetting(k, nil) end
local root = TESTDIR .. "/v7270"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/maos'")
plug:setSetting("ics_dir", root); plug:setSetting("notes_space", "local")

--- The options of the open sheet: pens, sizes and the total that can be tapped.
local function options(scr)
    scr.panel = nil; scr:togglePanel("pen")
    local pens, sizes, checks, total = {}, {}, {}, 0
    for _, it in ipairs(scr.panel.items) do
        for _, c in ipairs(it.cells or { it }) do
            total = total + 1
            T.ok(c.h >= 48, "linha ou botão alto (" .. c.h .. ")")
            if c.action.set_pen then pens[#pens + 1] = c.action.set_pen
            elseif c.action.set_size then sizes[#sizes + 1] = c.action.set_size
            else checks[#checks + 1] = c end
        end
    end
    return table.concat(pens, ","), table.concat(sizes, ","), total, checks
end
local function open(kind, size, stab)
    plug:setSetting("handnote_pen_kind", kind); plug:setSetting("handnote_size", size)
    plug:setSetting("handnote_stab", stab)
    return UI.NoteScreen:new{ plugin = plug }
end

T.suite("7.27: a folha da Caneta")
local scr = open()
local pens, sizes, total, checks = options(scr)
T.eq(pens, "fine,pencil,marker", "três canetas que se distinguem na tela")
T.eq(sizes, "2,3,4", "três espessuras: 2, 4 e 7 px")
T.eq(total, 8, "oito opções (eram quinze)")
T.ok(checks[1].on and checks[1].label == "Alisar a linha tremida", "alisar vem ligado, como antes (leve)")
scr:press(checks[1].action, true); T.eq(plug:getSetting("handnote_stab"), 1, "um toque desliga")
T.ok(scr.panel and scr.panel.kind == "pen", "e a folha fica")
scr:press(select(4, options(scr))[1].action, true); T.eq(scr.stab, 2, "outro liga")
scr:onCloseWidget()

T.suite("7.27: quem já usava o que saiu")
scr = open("gel", 6, 3)
pens, sizes, total, checks = options(scr)
T.eq(pens, "fine,gel,pencil,marker", "o Gel aparece para quem o usa")
T.eq(sizes, "2,3,4,6", "e a espessura dele também")
T.eq(checks[1].label, "Alisar a linha tremida · forte", "o estabilizador forte continua")
T.eq(scr.pen_kind .. scr.size .. scr.stab, "gel63", "nada muda sozinho")
T.eq((HN.penStyle("gel", 6)), 15, "o traço dele é o de antes")
scr:press({ set_size = 3 }, true); scr:press({ set_pen = "fine" }, true)
pens, sizes = options(scr)
T.eq(pens .. " " .. sizes, "fine,pencil,marker 2,3,4", "escolheu outro: some da lista")
scr:onCloseWidget()
scr = open("ballpoint", 1)
pens, sizes = options(scr)
T.eq(pens .. " " .. sizes, "fine,ballpoint,pencil,marker 1,2,3,4", "Esferográfica e a mais fina, idem")
scr:onCloseWidget()

T.suite("7.27: os desenhos gravados não mudam")
local pg = HN.new(500, 600)
for i, k in ipairs({ "fine", "gel", "ballpoint", "pencil", "marker" }) do
    for s in ipairs(HN.SIZES) do
        local w, g, tip, under = HN.penStyle(k, s)
        HN.begin(pg, 10 * s, 50 * i, w, g, tip, under); HN.extend(pg, 10 * s + 100, 50 * i); HN.finish(pg)
    end
end
local back = HN.deserialize(HN.serialize(pg))
T.eq(#back.strokes, 30, "todos os traços")
local same = true
for i, s in ipairs(pg.strokes) do
    local b = back.strokes[i]
    if b.w ~= s.w or b.g ~= s.g or b.t ~= s.t then same = false end
end
T.ok(same, "espessura, cinza e ponta de cada um")

T.suite("7.27: Desenhos ou Páginas")
-- 7.28: a loose drawing only has this button with a single note for all
local VN = require("repouso_vaultnotes")
local real_scope = VN.scope
VN.scope = function() return { dir = root, note = "Tudo.md" } end
scr = open()
local pages
for _, b in ipairs(scr.buttons) do if b.tool == "pages" then pages = b end end
T.eq(scr:buttonLabel(pages), "Notas", "desenho solto: o botão diz Desenhos")
scr.note = { sc = { dir = root }, rel = "Lista de compras.md" }
T.eq(scr:buttonLabel(pages), "Páginas", "numa nota: Páginas")
scr.note = nil
local lang = I18n.lang
for l, w in pairs({ en = { "Notes", "Smooth shaky lines · strong" }, es = { "Notas", "Suavizar la línea temblorosa · fuerte" } }) do
    I18n.lang = l
    T.eq(scr:buttonLabel(pages), w[1], l .. ": o botão")
    T.eq(I18n.T("Alisar a linha tremida") .. " · " .. I18n.T("forte"), w[2], l .. ": alisar")
end
I18n.lang = lang
scr:onCloseWidget()
VN.scope = real_scope

T.suite("7.27: nenhuma letra menor que 12")
local scale = Style.scale()
for _, sz in ipairs({ "small", "medium", "large" }) do
    Style.setScale(sz)
    local ok = true
    for i = 5, 40 do if Style.fsize(i / 1000, 7) < 12 then ok = false end end
    T.ok(ok, sz .. ": 12 ou mais")
end
Style.setScale("small")
T.eq(Style.fsize(0.030, 8), 16, "pequena: o que já passava de 12 não muda")
T.eq(Style.gap(0.010, 4), 5, "um espaço não é letra")
Style.setScale("medium"); T.eq(Style.gap(0.010, 4), 6, "média: o espaço de antes")
Style.setScale(scale)
-- the tabs, with small font: every font requested from KOReader
local V, Font = require("repouso_view"), require("ui/font")
local get, least = Font.getFace, 99
Font.getFace = function(s, n, z, ...) if tonumber(z) then least = math.min(least, z) end return get(s, n, z, ...) end
V.font_scale = 0.9
local now = os.time()
for _, page in ipairs({ "today", "week", "tasks", "notes", "news" }) do
    least = 99
    local ok, err = pcall(function()
        V.build{ page = page, mode = "standby", now = now, font_scale = 0.9, width = 600, height = 800, events = {},
            pages = { "today", "week", "tasks", "notes", "news" }, notes = { configured = true, list = {} },
            news_items = { { title = "Notícia inventada", meta = "Jornal Exemplo · 10:00", t = now } } }
    end)
    T.ok(ok and least >= 12 and least < 99, page .. ": a menor letra é " .. least .. " " .. tostring(err))
end
Font.getFace = get
V.font_scale = 1; Style.setScale(scale)

for _, k in ipairs(KEYS) do plug:setSetting(k, old[k]) end
os.execute("rm -rf '" .. root .. "'")
