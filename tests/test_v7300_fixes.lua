-- 7.30: the numbered list in the new note, description without repeats, screen cleanup when cooking
-- and the group name never alone in a column.
local T = require("testlib")
local S = require("stubs")
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local UIManager = require("ui/uimanager")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

---------------------------------------------------------------------------
T.suite("7.30: a descrição juntada não se repete")
local Q, VN = require("repouso_mwqueue"), require("repouso_vaultnotes")
local Panels = require("repouso_panels")
plug.mindwtrSource = function() return "http://servidor.exemplo/data.json", "u", "p" end
local body, lose = nil, false
-- lose: the server writes, but no reply comes back
local http = { request = function(_, o)
    if o.method == "PUT" then
        body = o.body
        if lose then lose = "caiu"; return nil, "timeout" end
        return ""
    end
    if lose == "caiu" then return nil, "timeout" end
    return body, nil, 200, { etag = '"1"' }
end }
local function server(fields)
    body = '{"tasks":[{"id":"t1",' .. fields .. ',"status":"next","rev":1}]}'
    plug:setSetting("mindwtr_queue", nil)
end
local function task() return require("json_mini").decode(body).tasks[1] end
--- The fields as the Edit window joins them (the starting one and what already waits).
local function fieldsOf(new, base)
    local f = {}
    for k, v in pairs(new) do f[k] = v end
    for k, v in pairs(Q.edits(plug, "t1") or {}) do if f[k] == nil then f[k] = v end end
    for k, v in pairs(base) do if f[k] ~= nil and f["base_" .. k] == nil then f["base_" .. k] = v end end
    return f
end
local function edit(new, base) return Q.pushEdit(plug, "t1", "Horta", fieldsOf(new, base)) end
local function lost() lose = true; Q.flush(plug, http); lose = false end

local J = "\n\n---\n\n"

server('"title":"Horta","description":"do celular"')
edit({ description = "minha 1" }, { description = "velha" }); lost()
T.eq(task().description, "minha 1" .. J .. "do celular", "junta com a do celular; a resposta se perdeu")
edit({ description = "minha 2" }, { description = "velha" }); lost()
T.eq(task().description, "minha 2" .. J .. "do celular", "a edição seguinte troca só a daqui")
Q.flush(plug, http)
T.eq(task().description, "minha 2" .. J .. "do celular", "o envio repetido também não repete")
T.eq(#Q.list(plug), 0, "e sai da fila")
-- a value from here that is the start of another: the longer goes
server('"title":"Horta","description":"do celular"')
edit({ description = "a" }, { description = "velha" })
edit({ description = "a" .. J .. "b" }, { description = "velha" }); lost()
edit({ description = "c" }, { description = "velha" }); Q.flush(plug, http)
T.eq(task().description, "c" .. J .. "do celular", "tira o trecho inteiro que foi daqui")
-- only similar, or in the middle: it is the phone's text
for _, there in ipairs({ "minha 1 mudada" .. J .. "x", "antes minha 1" .. J .. "x", "minha 1\n\nx" }) do
    server('"title":"Horta","description":"' .. there:gsub("\n", "\\n") .. '"')
    edit({ description = "minha 1" }, { description = "velha" })
    edit({ description = "minha 2" }, { description = "velha" }); Q.flush(plug, http)
    T.eq(task().description, "minha 2" .. J .. there, "não começa pelo que foi daqui: fica inteiro")
end
plug:setSetting("mindwtr_queue", nil)

T.suite("7.30: + Nota: lista numerada e título vazio")
local dir = TESTDIR .. "/v7300notas"
os.execute("mkdir -p '" .. dir .. "'")
local function create(text)
    local rel = assert(VN.createFrom(dir, text))
    local s = S.read(dir .. "/" .. rel)
    return rel, s, Panels.untitled(VN.body(s), rel)
end
for _, c in ipairs({ { "1. arroz\n2. feijao", "arroz.md" }, { "1) caju\n2) manga", "caju.md" },
    { "1. pera\n1. uva", "pera.md" }, { "1. bolo\n   sem ovo\n\n2. suco", "bolo.md" },
    { "1. [ ] lixar\n2. [ ] pintar", "lixar.md" }, { "9. nono\n10. decimo", "nono.md" } }) do
    local rel, _, view = create(c[1])
    T.eq(rel, c[2], "o nome sem o número")
    T.ok(view:find(c[1], 1, true), "a lista inteira na janela: " .. view)
end
for _, c in ipairs({ { "2026. Um ano\ntexto", "2026. Um ano" }, { "3.5 km\n4. volta", "3.5 km" },
    { "2025. Outro ano\n1. plantar\n2. colher", "2025. Outro ano" }, { "1. sozinho", "1. sozinho" },
    { "1. ponto\n2) parentese", "1. ponto" } }) do
    local rel, s = create(c[1])
    T.eq(rel, c[2] .. ".md", "não é lista: o título como foi digitado")
    T.ok(s:find("# " .. c[2] .. "\n", 1, true), "e no texto da nota")
    local rest = c[1]:match("\n(.*)$")
    T.ok(not rest or s:find(rest, 1, true), "com o resto inteiro")
end
for _, text in ipairs({ "# \nfoo", "#\nfoo", "##  \nfoo" }) do
    local rel, s = create(text)
    T.ok(rel:find("^Anotação "), "sem título: a data dá o nome")
    T.ok(s:find("# Anotação %d%d/%d%d/%d%d%d%d\n\nfoo\n$"), "e o título da nota: " .. s)
end

T.suite("7.30: Cozinhar: a troca de tela conta na taxa do KOReader")
local Recipe = require("repouso_recipe_cook")
local sheet = Recipe.Sheet:new{ plugin = plug, recipe = { title = "Torta",
    ingredients = { { items = { "3 ovos", "sal" } } }, steps = { { items = { "Misture." } } } }, checks = {} }
local Screen = require("device").screen
local asked
local real_dirty, real_angle = UIManager.setDirty, sheet.angle
UIManager.setDirty = function(_, _, fn) local m, r = fn(); asked = { m, r } end
for _, a in ipairs({ 0, 90, 270 }) do
    sheet.angle = function() return a end
    sheet:refresh()
    T.ok(asked[1] == "partial" and asked[2] == nil, a .. "°: a tela toda, sem área")
    sheet:refresh({ x = 10, y = 20, w = 100, h = 30 })
    local want = a == 0 and { 10, 20, 100, 30 } or a == 90 and { 20, sheet.W - 110, 30, 100 }
        or { sheet.H - 50, 10, 30, 100 }
    local r = asked[2]
    T.ok(asked[1] == "ui" and r and r.x == want[1] and r.y == want[2] and r.w == want[3] and r.h == want[4],
        a .. "°: uma linha, só a área dela")
end
sheet:refresh(nil, "full")
T.ok(asked[1] == "full" and asked[2] == nil, "o fim do tempo pisca a tela toda")
sheet.angle = real_angle

local K = os.getenv("KOREADER_SRC")
local src = K and K ~= "" and io.open(K .. "/frontend/ui/uimanager.lua", "rb")
if src then
    local code = src:read("*a"); src:close()
    -- the real functions: the paint queue (with a window on top) and the count
    local from = assert(code:find("function UIManager:_refresh(mode, region, dither)", 1, true))
    local to = assert(code:find("\n--- Explicitly drain the paint", from, true))
    local function cook(avoid, above, rate)
        local got = {}
        local methods = setmetatable({}, { __index = function(_, m) return function(_, x, y, w, h)
            got[#got + 1] = { m = m, whole = x == 0 and y == 0 and w == Screen:getWidth() and h == Screen:getHeight() }
        end end })
        local U = { refresh_count = 0, _refresh_stack = {}, _dirty = {}, _refresh_func_stack = {}, FULL_REFRESH_COUNT = rate }
        local screen = setmetatable({ beforePaint = function() end, afterPaint = function() end }, { __index = Screen })
        local env = setmetatable({ UIManager = U, update_mode = function(a) return a end, update_dither = function() end,
            logger = { dbg = function() end }, dbg = { v = function() end }, Geom = require("ui/geometry"), Screen = screen,
            refresh_methods = methods, G_reader_settings = { isTrue = function(_, k) return k == "avoid_flashing_ui" and avoid end },
        }, { __index = _G })
        setfenv(assert(loadstring(code:sub(from, to))), env)() -- luacheck: ignore
        local painted = 0
        local over = { paintTo = function() painted = painted + 1 end }
        local fake = setmetatable({ paintTo = function() end }, { __index = sheet })
        U._window_stack = { { widget = fake, x = 0, y = 0 }, above and { widget = over, x = 0, y = 0 } or nil }
        UIManager.setDirty = function(_, w, fn) U._dirty[w] = true; table.insert(U._refresh_func_stack, fn) end
        fake.turns = 0
        for _ = 1, 12 do fake:refresh(); U:_repaint() end
        local full = {}
        for i, g in ipairs(got) do
            T.ok(g.whole, "a tela toda")
            if g.m == "full" then full[#full + 1] = i end
        end
        T.eq(#got, 12, "uma atualização por troca")
        T.eq(painted, above and 12 or 0, "a janela de cima se repinta junto")
        return table.concat(full, " ")
    end
    for _, avoid in ipairs({ false, true }) do
        for _, above in ipairs({ false, true }) do
            local name = "evitar piscar " .. tostring(avoid) .. ", coberta " .. tostring(above)
            T.eq(cook(avoid, above, 6), "5 11", name .. ": a cada 6")
            T.eq(cook(avoid, above, 0), "", name .. ": nunca")
            T.eq(cook(avoid, above, -1), "", name .. ": por capítulo")
        end
    end
end
UIManager.setDirty = real_dirty

T.suite("7.30: o nome do grupo não fica sozinho numa coluna")
local here = require("repouso_carregar").DIR
local f = assert(io.open(here .. "/lib/repouso_recipe_lock.lua", "rb"))
local columns = assert(loadstring(assert(f:read("*a"):match("(local function columns.-\nend)\n")) .. "\nreturn columns"))()
f:close()
local function best(blocks, n) -- the same search as Page:ingredients
    local low, high = 0, 0
    for _, b in ipairs(blocks) do low, high = math.max(low, b.h), high + b.h + 6 end
    while low < high do
        local mid = math.floor((low + high) / 2)
        if columns(blocks, n, mid, 6) then high = mid else low = mid + 1 end
    end
    return columns(blocks, n, high, 6)
end
local alone, lost_one, none = 0, 0, 0
for bits = 0, 3 ^ 7 - 1 do
    local list, v = {}, bits
    for i = 1, 7 do
        local d = v % 3; v = math.floor(v / 3)
        list[i] = { h = d == 2 and 60 or 30, label = d == 0 and "g" or nil }
    end
    for size = 1, 7 do
        local b = {}
        for i = 1, size do b[i] = list[i] end
        for n = 2, 3 do
            local cols, seen = best(b, n), 0
            if not cols then none = none + 1 else
                for i, c in ipairs(cols) do
                    for _, x in ipairs(c) do seen = seen + 1; if x.b ~= b[seen] then lost_one = lost_one + 1 end end
                    if i < #cols and c[#c].b.label and not cols[i + 1][1].b.label then alone = alone + 1 end
                end
                if seen ~= size then lost_one = lost_one + 1 end
            end
        end
    end
end
T.eq(alone, 0, "nunca sozinho no pé, nem numa coluna só dele")
T.ok(none == 0 and lost_one == 0, "e tudo cabe, na ordem")
