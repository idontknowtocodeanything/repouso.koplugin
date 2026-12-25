-- Imitações mínimas dos módulos do KOReader usados pelo plugin.
-- Os widgets só calculam tamanhos (com medidas aproximadas de texto); o
-- sistema de arquivos é real (luafilesystem) dentro de uma pasta temporária.
local lfs_ok, lfs = pcall(require, "lfs")
assert(lfs_ok, "instale luafilesystem (luarocks install luafilesystem)")

local S = {}
TESTDIR = os.tmpname()
os.remove(TESTDIR)
lfs.mkdir(TESTDIR)
lfs.mkdir(TESTDIR .. "/settings")
S.dir = TESTDIR

function S.write(path, data)
    local dir = path:match("^(.*)/[^/]+$")
    local acc = ""
    for part in dir:gmatch("[^/]+") do
        acc = acc .. "/" .. part
        lfs.mkdir(acc)
    end
    local f = assert(io.open(path, "wb")); f:write(data); f:close()
end
function S.read(path)
    local f = io.open(path, "rb"); if not f then return nil end
    local d = f:read("*a"); f:close(); return d
end
function S.cleanup() os.execute("rm -rf '" .. TESTDIR .. "'") end

local P = {}
local function class(extra)
    local C = extra or {}
    C.__index = C
    function C:extend(o)
        o = o or {}
        for k, v in pairs(self) do if o[k] == nil and k ~= "__index" then o[k] = v end end
        o.__index = o
        return o
    end
    function C:new(o) o = o or {}; setmetatable(o, self); if o.init then o:init() end; return o end
    if not C.free then function C:free() end end
    if not C.handleEvent then function C:handleEvent() return false end end
    -- pintura simulada: percorre os filhos (detecta erros de pintura)
    if not C.paintTo then function C:paintTo(bb, x, y)
        if S.paint_error then error(S.paint_error) end
        for _, c in ipairs(self) do if type(c) == "table" and c.paintTo then c:paintTo(bb, x, y) end end
    end end
    return C
end
S.class = class
local function childSize(w) local c = w[1]; if c and c.getSize then return c:getSize() end; return { w = 0, h = 0 } end
local function mk(getSize) local C = class{}; C.getSize = getSize or function(s) return s.dimen or childSize(s) end; return C end

P["ui/geometry"] = { new = function(_, o) o.copy = function(s) local n = {} for k, v in pairs(s) do n[k] = v end return n end; return o end }
-- 5.6: as cores são cdata como no KOReader. A comparação (__eq) do
-- KOReader chama color:getColorRGB32() no outro lado, e o LuaJIT a usa
-- até contra nil: `cor == nil` quebra com "attempt to index local 'color'".
-- Com números no lugar das cores esse erro passava despercebido.
local Color8 = (function()
    local ok_ffi, ffi = pcall(require, "ffi")
    if not ok_ffi then return function(v) return v end end
    pcall(ffi.cdef, "typedef struct { uint8_t a; } RepousoStubColor8;")
    local ok_t, ct = pcall(ffi.metatype, "RepousoStubColor8", {
        __eq = function(s, color)
            local c = color:getColorRGB32()
            return s.a == c.a
        end,
        __tostring = function(s) return "Color8(" .. s.a .. ")" end,
        __index = { getColorRGB32 = function(s) return s end, getR = function(s) return s.a end },
    })
    if not ok_t then
        -- outro arquivo de teste já registrou o tipo neste processo
        ct = rawget(_G, "__repouso_stub_color8")
    end
    rawset(_G, "__repouso_stub_color8", ct)
    return function(v) return ct(v) end
end)()
S.Color8 = Color8
P["ffi/blitbuffer"] = { COLOR_BLACK = Color8(0), COLOR_WHITE = Color8(255), COLOR_DARK_GRAY = Color8(0x88),
    COLOR_LIGHT_GRAY = Color8(0xCC), COLOR_GRAY = Color8(0xAA), Color8 = Color8,
    new = function(w, h) S.bb_created = (S.bb_created or 0) + 1
        -- 7.6.9: e as funções de pintura (anotam o que foi pintado)
        return setmetatable({ w = w, h = h, rects = 0, fill = function(b, c) b.filled = c end,
            free = function() S.bb_freed = (S.bb_freed or 0) + 1 end,
            paintRect = function(b) b.rects = b.rects + 1 end,
            copy = function(b) return P["ffi/blitbuffer"].new(b.w, b.h) end, -- 7.10
            getWidth = function(b) return b.w end, getHeight = function(b) return b.h end,
            writePNG = function(_, path) local f = io.open(path, "wb"); if f then f:write("PNG"); f:close() end end },
            { __index = function() return function() end end }) end,
    TYPE_BB8 = 1 }
P["ui/size"] = { span = { vertical_large = 10, vertical_default = 5, horizontal_default = 5 },
    line = { thin = 1 }, border = { thin = 1, default = 1, window = 2, button = 2 }, padding = { default = 5, large = 10, small = 2 },
    radius = { window = 7, default = 2, button = 15 }, item = { height_default = 30 } }
P["ui/font"] = { getFace = function(_, name, size) return { name = name, size = size } end }
local Screen = { getWidth = function() return S.screen_w or 600 end, getHeight = function() return S.screen_h or 800 end,
    scaleBySize = function(_, x) return x end }
P["device"] = { screen = Screen, isTouchDevice = function() return true end, hasKeys = function() return false end,
    input = { group = { Back = {} } },
    getPowerDevice = function() return { getCapacity = function() return S.battery or 82 end, isCharging = function() return S.charging or false end } end }
S.warnings = {}
P["logger"] = { warn = function(...) table.insert(S.warnings, table.concat({ ... }, " ")) end,
    dbg = function() end, info = function() end }
-- texto: ~0,55 em de largura média por caractere (UTF-8 conta como 1)
local function textWidth(text, size)
    local n = #tostring(text):gsub("[\128-\191]", "")
    return math.floor(n * size * 0.55)
end
P["ui/widget/textwidget"] = mk(function(s)
    local w = textWidth(s.text, s.face.size)
    if s.max_width then w = math.min(w, s.max_width) end
    return { w = w, h = math.floor(s.face.size * 1.4) }
end)
P["ui/widget/textboxwidget"] = mk(function(s)
    if s.height then return { w = s.width, h = s.height } end
    local lines = math.max(1, math.ceil(textWidth(s.text, s.face.size) / s.width))
    return { w = s.width, h = math.floor(s.face.size * 1.3 * lines) }
end)
S.textboxes = {}
P["ui/widget/textboxwidget"].init = function(s) table.insert(S.textboxes, s) end
-- linhas que o texto ocupa (as que cabem ficam em getVisLineCount)
P["ui/widget/textboxwidget"].getAllLineCount = function(s)
    return math.max(1, math.ceil(textWidth(s.text, s.face.size) / s.width))
end
P["ui/widget/textboxwidget"].getVisLineCount = function(s)
    if s.height then return math.floor(s.height / math.floor(s.face.size * 1.3)) end
    return s:getAllLineCount()
end
P["ui/widget/verticalgroup"] = mk(function(s) local w, h = 0, 0 for _, c in ipairs(s) do local z = c:getSize() w = math.max(w, z.w) h = h + z.h end return { w = w, h = h } end)
P["ui/widget/horizontalgroup"] = mk(function(s) local w, h = 0, 0 for _, c in ipairs(s) do local z = c:getSize() h = math.max(h, z.h) w = w + z.w end return { w = w, h = h } end)
-- como no KOReader: o grupo guarda o tamanho (e a posição de cada filho) na
-- primeira medida; um filho incluído depois fica sem posição e a pintura
-- quebra ("verticalgroup.lua:51: attempt to index a nil value")
for _, name in ipairs({ "verticalgroup", "horizontalgroup" }) do
    local G = P["ui/widget/" .. name]
    local measure = G.getSize
    G.getSize = function(g)
        if not g._size then
            g._size = measure(g); g._counted = #g; g._offsets = {}
            local info = debug.getinfo(2, "Sl")
            g._measured_at = info and (info.short_src .. ":" .. tostring(info.currentline)) or "?"
        end
        return g._size
    end
    G.resetLayout = function(g) g._size = nil; g._counted = nil; g._offsets = nil end
    G.free = function(g) g._size = nil; g._counted = nil end
    G.paintTo = function(g, bb, x, y)
        if S.paint_error then error(S.paint_error) end
        g:getSize()
        if #g > g._counted then
            error("frontend/ui/widget/" .. name .. ".lua:51: attempt to index a nil value (filho incluído depois da medida em " .. tostring(g._measured_at) .. ")")
        end
        for _, c in ipairs(g) do if type(c) == "table" and c.paintTo then c:paintTo(bb, x, y) end end
    end
end
-- e a inclusão em si: anota toda vez que um grupo já medido recebe um filho
-- sem resetLayout (no Kindle isso quebra a pintura)
S.late_inserts = {}
do
    local raw_insert = table.insert
    local groups = { [P["ui/widget/verticalgroup"]] = true, [P["ui/widget/horizontalgroup"]] = true }
    table.insert = function(t, ...) -- luacheck: ignore
        if type(t) == "table" and t._size and groups[getmetatable(t)] then
            local info = debug.getinfo(2, "Sl")
            raw_insert(S.late_inserts, (info and (info.short_src .. ":" .. tostring(info.currentline)) or "?")
                .. " (medido em " .. tostring(t._measured_at) .. ")")
        end
        return raw_insert(t, ...)
    end
end
-- 7.6.7: e a inclusão por índice (g[#g + 1] = w), que o table.insert não via
for G in pairs({ [P["ui/widget/verticalgroup"]] = true, [P["ui/widget/horizontalgroup"]] = true }) do
    G.__newindex = function(t, k, v)
        if type(k) == "number" and rawget(t, "_size") then
            local info = debug.getinfo(2, "Sl")
            table.insert(S.late_inserts, (info and (info.short_src .. ":" .. tostring(info.currentline)) or "?")
                .. " (medido em " .. tostring(rawget(t, "_measured_at")) .. ")")
        end
        rawset(t, k, v)
    end
end
P["ui/widget/verticalspan"] = mk(function(s) return { w = 0, h = s.width } end)
P["ui/widget/horizontalspan"] = mk(function(s) return { w = s.width, h = 0 } end)
P["ui/widget/linewidget"] = mk()
P["ui/widget/overlapgroup"] = mk()
P["ui/widget/imagewidget"] = mk(function(s) return { w = s.width, h = s.height } end)
S.icons = {}
P["ui/widget/iconwidget"] = mk(function(s) return { w = s.width, h = s.height } end)
local IconInit = P["ui/widget/iconwidget"]
IconInit.init = function(s) table.insert(S.icons, s.file); S.last_icon = s end
-- como no Kindle: cada linha de botões é mais alta que um item de menu (30)
P["ui/widget/buttontable"] = mk(function(s) return { w = s.width, h = 48 * math.max(1, #(s.buttons or {})) } end)
P["ui/widget/buttontable"].init = function(s) S.last_button_rows = s.buttons end
P["ui/widget/buttondialog"] = class{}
P["ui/widget/inputdialog"] = class{ onShowKeyboard = function() end, getInputText = function(s) return s.input end }
P["ui/widget/datetimewidget"] = class{}
P["ui/widget/numberpickerwidget"] = mk(function(s) return { w = s.width or 100, h = 120 } end)
do
    local NP = P["ui/widget/numberpickerwidget"]
    function NP:getValue() return self.value end
    function NP:update() end
    function NP:getDaysInMonth(m, y)
        return os.date("*t", os.time{ year = y, month = m + 1, day = 0, hour = 12 }).day
    end
end
for _, n in ipairs{ "centercontainer", "leftcontainer", "rightcontainer", "bottomcontainer", "topcontainer" } do P["ui/widget/container/" .. n] = mk() end
P["ui/widget/container/framecontainer"] = mk(function(s)
    -- como no KOReader: width/height não entram no tamanho (só na pintura)
    local z = childSize(s); local b = (s.bordersize or 0) + (s.margin or 0); local p = s.padding or 0
    local w = z.w + 2 * b + (s.padding_left or p) + (s.padding_right or p)
    local h = z.h + 2 * b + (s.padding_top or p) + (s.padding_bottom or p)
    return { w = w, h = h }
end)
P["ui/widget/container/widgetcontainer"] = mk()
P["ui/widget/container/inputcontainer"] = mk()
P["ui/gesturerange"] = { new = function(_, o) return o end }
P["ui/widget/screensaverwidget"] = class{}
P["ui/widget/widget"] = mk()
P["ui/widget/confirmbox"] = class{}
S.infos = {}
P["ui/widget/infomessage"] = class{ init = function(s) table.insert(S.infos, s.text) end }
P["ui/screensaver"] = { show = function() end }
P["pluginshare"] = {}
P["dispatcher"] = { registerAction = function() end }
local scheduled, running = {}, nil
-- 7.24: como no KOReader, tira da fila todos os pedidos desta função (também os
-- que rodariam nesta mesma vez)
local function unschedule(_, f)
    for _, list in ipairs({ scheduled, running }) do
        for i = #list, 1, -1 do if list[i] == f then table.remove(list, i) end end
    end
end
S.shown = {}
P["ui/uimanager"] = {
    show = function(_, w) table.insert(S.shown, w); if w.onShow then w:onShow() end end,
    close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end,
    setDirty = function() end, forceRePaint = function() end,
    scheduleIn = function(_, _, f) table.insert(scheduled, f) end,
    nextTick = function(_, f) table.insert(scheduled, f) end,
    unschedule = unschedule,
}
function S.runScheduled()
    local list = {}
    for i, f in ipairs(scheduled) do list[i] = f end
    for i = #scheduled, 1, -1 do scheduled[i] = nil end
    running = list
    while list[1] do table.remove(list, 1)() end
    running = nil
end
--- O que ainda vai rodar: "arquivo.lua:linha" de cada função.
function S.pending()
    local out = {}
    for i, f in ipairs(scheduled) do
        local d = debug.getinfo(f, "S")
        out[i] = d.short_src:match("[^/]+$") .. ":" .. d.linedefined
    end
    return out
end
P["datastorage"] = { getDataDir = function() return TESTDIR end, getSettingsDir = function() return TESTDIR .. "/settings" end }

-- LuaSettings: guarda em memória, lê arquivos "return {...}"
local LuaSettings = {}
function LuaSettings:open(path)
    local data = {}
    local f = io.open(path, "rb")
    if f then
        local chunk = (loadstring or load)(f:read("*a")); f:close()
        if chunk then local ok, t = pcall(chunk); if ok and type(t) == "table" then data = t end end
    end
    local o = { file = path, data = data }
    function o:readSetting(k) return self.data[k] end
    function o:saveSetting(k, v) self.data[k] = v end
    function o:delSetting(k) self.data[k] = nil end
    function o:flush() end
    return o
end
P["luasettings"] = LuaSettings
P["libs/libkoreader-lfs"] = lfs

-- leitura: histórico, sidecars, coleções e capas configuráveis pelos testes
S.history = {}
S.sidecars = {}
S.bookinfo = {}
P["readhistory"] = { hist = S.history }
P["docsettings"] = {
    hasSidecarFile = function(_, f) return S.sidecars[f] ~= nil end,
    open = function(_, f)
        local data = S.sidecars[f] or {}
        return { readSetting = function(_, k) return data[k] end }
    end,
}
P["bookinfomanager"] = { getBookInfo = function(_, f) return S.bookinfo[f] end }
P["readcollection"] = { coll = {} }
S.collections = P["readcollection"].coll

S.settings = { home_dir = TESTDIR .. "/books", language = "pt_BR" }
G_reader_settings = {
    data = S.settings,
    isTrue = function(_, k) return S.settings[k] == true end,
    nilOrTrue = function(_, k) return S.settings[k] ~= false end,
    readSetting = function(_, k) return S.settings[k] end,
}

for k, v in pairs(P) do package.preload[k] = function() return v end end
S.P = P
return S
