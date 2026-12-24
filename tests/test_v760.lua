-- 7.6.0: estilos do relógio.
local T = require("testlib")
require("stubs")
local View = require("repouso_view")

local now = os.time{ year = 2026, month = 12, day = 22, hour = 12 }

T.suite("7.6.0: relógio em placas e módulos")
local function texts(w, acc, seen)
    acc, seen = acc or {}, seen or {}
    if type(w) ~= "table" or seen[w] then return acc end
    seen[w] = true
    if type(w.text) == "string" then acc[#acc + 1] = w.text end
    for _, ch in ipairs(w) do texts(ch, acc, seen) end
    return acc
end
for _, style in ipairs({ "classic", "flip", "module" }) do
    local ctx = { now = now, mode = "standby", clock_style = style, locked_clock = "clock" }
    local ok, g = pcall(View._buildClock, ctx, 560)
    T.ok(ok and g, style .. ": monta")
    if ok and g then
        local all = table.concat(texts(g), "|")
        if style == "module" then T.ok(all:find("%d%d:%d%d"), "módulos: a hora inteira numa moldura") end
        if style == "flip" then T.ok(all:find("12|", 1, true) or all:find("|12", 1, true), "placas: horas numa placa") end
        T.ok(g:getSize().w <= 560, style .. ": cabe na largura")
    end
end
