-- 3.4: menos trabalho por minuto e por bloqueio no Kindle.
local T = require("testlib")
local S = require("stubs")
local Store = require("repouso_calendarstore")
local Ics = require("repouso_icsparser")
local UI = require("ui/uimanager")

local function loc(y, m, d, H, M) return os.time{ year = y, month = m, day = d, hour = H or 0, min = M or 0, sec = 0 } end
local dir = S.dir .. "/v34"
os.execute("mkdir -p '" .. dir .. "/.cache'")

T.suite("eventos antigos saem da memória")
local function ev(uid, start, extra)
    return table.concat({ "BEGIN:VEVENT", "UID:" .. uid, "SUMMARY:" .. uid, "DTSTART:" .. start,
        "DTEND:" .. start:sub(1, 9) .. "235900", extra or "", "END:VEVENT" }, "\r\n")
end
local parsed = Ics.parse(table.concat({ "BEGIN:VCALENDAR",
    ev("velho", "20200101T090000"),
    ev("ontem", "20261211T090000"),
    ev("futuro", "20261220T090000"),
    ev("semanal", "20200106T090000", "RRULE:FREQ=WEEKLY"),
    ev("extra", "20200101T090000", "RDATE:20261222T090000"),
    "END:VCALENDAR" }, "\r\n"))
local kept = Ics.dropPast(parsed, loc(2026, 12, 12) - 2 * 86400)
local names = {}
for _, e in ipairs(kept) do names[#names + 1] = e.uid end
table.sort(names)
T.list(names, { "extra", "futuro", "ontem", "semanal" }, "só o evento único de 2020 sai")
-- instância alterada que foi para o passado continua escondendo a original
local moved = Ics.parse(table.concat({ "BEGIN:VCALENDAR",
    ev("r", "20261201T090000", "RRULE:FREQ=DAILY;COUNT=30"),
    "BEGIN:VEVENT", "UID:r", "SUMMARY:movida", "RECURRENCE-ID:20261215T090000",
    "DTSTART:20200101T090000", "DTEND:20200101T100000", "END:VEVENT",
    "END:VCALENDAR" }, "\r\n"))
local kept2 = Ics.dropPast(moved, loc(2026, 12, 12))
local occ = Ics.occurrences(kept2, loc(2026, 12, 15), loc(2026, 12, 15, 23))
T.eq(#occ, 0, "RECURRENCE-ID no passado: a ocorrência do dia 15 continua escondida")

T.suite("calendarios.txt só é relido quando muda")
S.write(dir .. "/calendarios.txt", "Casa | https://exemplo.org/a.ics\n")
local opens = 0
local orig_open = io.open
io.open = function(p, ...) -- luacheck: ignore
    if tostring(p):find("calendarios.txt", 1, true) then opens = opens + 1 end
    return orig_open(p, ...)
end
local u1, l1 = Store.fileUrls(dir)
local u2 = Store.fileUrls(dir)
T.eq(opens, 1, "segunda leitura vem da memória")
T.eq(u2[1], "https://exemplo.org/a.ics", "mesma lista")
T.eq(l1[u1[1]], "Casa", "rótulo")
u2[1] = "estragado"
T.eq(Store.fileUrls(dir)[1], "https://exemplo.org/a.ics", "cópia: quem recebe pode alterar")
S.write(dir .. "/calendarios.txt", "Casa | https://exemplo.org/a.ics\nTrabalho | https://exemplo.org/b.ics\n")
T.eq(#Store.fileUrls(dir), 2, "arquivo mudou: relê")
io.open = orig_open -- luacheck: ignore
os.remove(dir .. "/calendarios.txt")
T.eq(#Store.fileUrls(dir), 0, "arquivo apagado: lista vazia")

T.suite("lista para ler no painel")
local Main = require("main")
local TbrList = require("repouso_tbr")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
local reads = 0
local orig_get = TbrList.get
TbrList.get = function() reads = reads + 1; return {} end
Main._tbr_memo = nil
plug:suggestions(false)
plug:suggestions(false)
plug:suggestions(true)
T.eq(reads, 1, "lida uma vez a cada 10 min, não a cada minuto")
plug:warmCaches()
T.eq(reads, 3, "o pré-cálculo relê (coleções podem ter mudado) e anota a lista, para saber se mudou (7.28)")
TbrList.get = orig_get

T.suite("relógio com uma janela por cima")
local Screen = require("repouso_screen")
local dirty = {}
local orig_dirty, orig_top = UI.setDirty, UI.getTopmostVisibleWidget
UI.setDirty = function(_, w, m) table.insert(dirty, { w = w, m = m }) end
local top
UI.getTopmostVisibleWidget = function() return top end
local scr = Screen:new{ plugin = plug }
top = scr
dirty = {}
scr:onTick()
T.eq(#dirty, 1, "sem janela: atualiza o relógio")
top = { name = "clima" }
dirty = {}
scr:onTick()
T.eq(#dirty, 0, "janela aberta: não pisca a janela")
T.ok(scr[1] ~= nil, "mas a tela já fica montada para quando a janela fechar")
top = scr
dirty = {}
scr:onTick()
T.eq(dirty[1] and dirty[1].m, "ui", "janela fechou: atualiza a tela toda uma vez, sem piscar")
UI.getTopmostVisibleWidget = nil
dirty = {}
scr:onTick()
T.eq(#dirty, 1, "KOReader sem essa função: comportamento de antes")
UI.setDirty, UI.getTopmostVisibleWidget = orig_dirty, orig_top
scr:onCloseWidget()
os.execute("rm -rf '" .. dir .. "'")

T.suite("capas reduzidas uma vez só")
local fit = Main._fitSize
local a1, b1 = fit(600, 800, 80, 120)
T.ok(a1 == 80 and b1 == 107, "capa alta: largura exata, altura proporcional")
local a2, b2 = fit(800, 600, 80, 120)
T.ok(a2 == 80 and b2 == 60, "capa larga")
local a3, b3 = fit(300, 1200, 80, 120)
T.ok(a3 == 30 and b3 == 120, "capa estreita: altura exata")
local BA = require("repouso_bookadvisor")
local scales = 0
local src = { getWidth = function() return 600 end, getHeight = function() return 800 end }
package.loaded["ui/renderimage"] = { scaleBlitBuffer = function(_, bb, w, h)
    scales = scales + 1
    return { getWidth = function() return w end, getHeight = function() return h end, from = bb }
end }
local orig_cover = BA.getCover
BA.getCover = function() return src end
local captured
local V = require("repouso_view")
local orig_build = V.build
V.build = function(ctx) captured = ctx; return orig_build(ctx) end
plug:buildView("standby")
V.build = orig_build
local c1 = captured.getCover("/livro.epub", 80, 120)
local c2 = captured.getCover("/livro.epub", 80, 120)
T.eq(scales, 1, "a segunda tela reaproveita a capa reduzida")
T.ok(c1 == c2 and c1:getWidth() == 80 and c1:getHeight() == 107, "no tamanho certo")
T.ok(captured.getCover("/livro.epub") == src, "sem tamanho: a capa original")
package.loaded["ui/renderimage"] = { scaleBlitBuffer = function() error("sem memória") end }
T.ok(captured.getCover("/outro.epub", 50, 70) == src, "falha ao reduzir: usa a original")
BA.getCover = orig_cover
package.loaded["ui/renderimage"] = nil
