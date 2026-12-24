-- 7.6.6: notas no desenho da Folha (hora numa coluna, sem caixa).
local T = require("testlib")
require("stubs")
require("main")
local V = require("repouso_view")
local VN = require("repouso_vaultnotes")

T.suite("7.6.6: linhas da nota")
local l, r = V.noteSplit({ text = "• 21:05 · Terminei a segunda parte" })
T.ok(l == "21:05" and r == "Terminei a segunda parte", "hora na coluna (" .. tostring(l) .. "|" .. tostring(r) .. ")")
l, r = V.noteSplit({ text = "• 7h30 - Café" })
T.ok(l == "7h30" and r == "Café", "7h30 e traço")
l, r = V.noteSplit({ text = "• Comprar pão" })
T.ok(l == "•" and r == "Comprar pão", "marcador na coluna")
l, r = V.noteSplit({ text = "○ Ligar para a escola", task = "open" })
T.ok(l == "○" and r == "Ligar para a escola", "caixa de tarefa na coluna")
l, r = V.noteSplit({ text = "Texto corrido" })
T.ok(l == nil and r == "Texto corrido", "parágrafo sem coluna")
l, r = V.noteSplit({ text = "Diário", heading = true })
T.ok(l == nil and r == "Diário", "título inteiro")
local b = VN.blocks("- 18:40 · Ideia\n  Levar as páginas\n- [ ] Tarefa\n\nParágrafo")
T.ok(b[2] and b[2].cont == true, "linha recuada continua o item")
T.ok(b[1].cont == nil and b[3].cont == nil and b[4].cont == nil, "item, tarefa e parágrafo não")
T.ok(b[3].task == "open" and b[3].line == 3, "tarefa continua marcável")

local f = { rf = { size = 20 }, hf = { size = 20 }, sf = { size = 16 }, af = { size = 18 } }
pcall(V.build, { mode = "standby", now = os.time(), events = {}, books = {} })
V.bands = true
local w = V.noteRow({ text = "• 21:05 · Terminei" }, f, 400)
T.ok(type(w) == "table" and #w == 2, "com faixas: coluna e texto")
V.bands = false
local w2 = V.noteRow({ text = "• 21:05 · Terminei" }, f, 400)
T.ok(type(w2) == "table" and w2.text == "• 21:05 · Terminei", "sem faixas: o texto de antes")
V.bands = true
local vp = V.noteViewport({ rel = "a.md", mtime = "1", blocks = b }, 400, 500, f)
local function hasBorder(x, seen)
    seen = seen or {}
    if type(x) ~= "table" or seen[x] then return false end
    seen[x] = true
    if (x.bordersize or 0) > 0 and x.radius then return true end
    for _, ch in ipairs(x) do if hasBorder(ch, seen) then return true end end
    return false
end
T.ok(vp and not hasBorder(vp), "com faixas: sem a caixa")
V.bands = false
local vp2 = V.noteViewport({ rel = "a.md", mtime = "2", blocks = b }, 400, 500, f)
T.ok(vp2 and hasBorder(vp2), "sem faixas: a caixa de antes")
V.bands = true
