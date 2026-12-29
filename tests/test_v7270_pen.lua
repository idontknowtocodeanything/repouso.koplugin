-- 7.27: no font smaller than 12.
local T = require("testlib")
require("stubs")
require("main")
local Style = require("repouso_style")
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
