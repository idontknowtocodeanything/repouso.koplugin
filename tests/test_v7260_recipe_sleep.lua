-- 7.26: the recipe on the sleep screen: only with a recipe open, on any
-- layout, no disk, without cutting text and without staying after closed.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local Recipe, Lock, I18n = require("repouso_recipe_cook"), require("repouso_recipe_lock"), require("repouso_i18n")
local UIM, Device = require("ui/uimanager"), require("device")
I18n.setLanguage("pt")

local function items(n, s) local t = {}; for i = 1, n do t[i] = s .. " " .. i end; return t end
local LONG = string.rep("Misture devagar até a massa soltar do fundo da panela. ", 30)
local short = { title = "Bolo", yield = "8", site = "a.example", ingredients = { { items = { "ovo", "fubá" } } },
    steps = { { items = { "Bata.", "Unte.", "Asse." } } } }
local big = { title = "Banquete", ingredients = { { group = "Massa", items = items(12, "farinha especial") } },
    steps = { { items = { "Comece.", LONG, "Junte.", LONG, "Sirva." } } } }

local texts
local BB = require("ffi/blitbuffer")
-- what was written on the sleep screen
local TB, TW = require("ui/widget/textboxwidget"), require("ui/widget/textwidget")
local old_tb, old_tw = TB.paintTo, TW.paintTo
local function lock()
    texts = {}
    TB.paintTo = function(w) texts[#texts + 1] = w end
    TW.paintTo = TB.paintTo
    local ss = {}
    local ok, err = pcall(plug.showAsScreensaver, plug, ss)
    TB.paintTo, TW.paintTo = old_tb, old_tw
    Device.screen_saver_mode = nil
    T.ok(ok, "bloqueia: " .. tostring(err))
    return ss.screensaver_widget
end
local function said(t) for _, w in ipairs(texts) do if tostring(w.text):find(t, 1, true) then return w end end end
local function open(class, r, o)
    o = o or {}
    o.plugin, o.recipe = plug, r
    local s = class:new(o)
    UIM:show(s)
    return s
end

T.suite("7.26: bloquear com a receita aberta")
lock()
T.ok(not said("Bata."), "sem receita aberta: o modelo de sempre")
local s = open(Recipe.Sheet, short, { checks = { ["1.1"] = true } })
local io_open, opened = io.open, {}
io.open = function(p, ...) if tostring(p):find("receit") then opened[#opened + 1] = p end return io_open(p, ...) end -- luacheck: ignore
local ctx0, built = plug.buildContext, 0
plug.buildContext = function(...) built = built + 1; return ctx0(...) end
T.ok(lock(), "mostra")
io.open = io_open -- luacheck: ignore
T.ok(said("☑") and said("ovo") and said("Bata.") and said("Unte.") and said("Asse."), "a receita inteira, com as marcas")
T.ok(said("Bloqueado às"), "a hora do bloqueio")
T.ok(not said("Continua no Repouso"), "coube tudo")
T.eq(built, 0, "antes de qualquer modelo: nem monta os dados da tela normal")
T.eq(#opened, 0, "sem abrir arquivo de receita")
for _, m in ipairs({ "smart", "sheet", "full" }) do
    plug:applyMode(m, nil, "lock")
    lock(); T.ok(said("Bata.") and built == 0, "com o modelo " .. m)
end
T.ok(not s.closed, "a tela continua aberta por baixo")
s:onSuspend(); s:onResume()
s:onClose()
lock()
T.ok(not said("Bata.") and built > 0, "fechou: o bloqueio seguinte é o normal")

T.suite("7.26: em Cozinhar")
local k = open(Recipe.Cook, short, { step = 2 })
lock()
T.eq(said("Bata.").fgcolor, k.c.secondary, "o passo feito fica cinza")
T.eq(said("Unte.").fgcolor, k.c.text, "o atual, preto")
k:onClose()
k = open(Recipe.Cook, big, { step = 1 })
lock()
T.ok(said("Comece.") and said("Continua no Repouso"), "não cabe inteira: o passo e o aviso")
k:press("next")
T.eq(k.step, 2, "passo longo")
lock()
T.ok(said(k.parts[1]), "a parte atual inteira")
for _, w in ipairs(texts) do T.ok(w.face.size >= 14, "letra de 14 ou mais: " .. w.face.size) end
k.step = 5; k:layout(); lock()
T.ok(said("Sirva.") and said("farinha especial 12") and not said("Continua"), "no fim, sobra lugar para os ingredientes")
k:press("peek"); lock()
T.ok(said("Sirva."), "vendo os ingredientes, também")
k:press("peek")

T.suite("7.26: nada sai da tela, nas duas posições")
for _, z in ipairs({ { 600, 800 }, { 1072, 1448 } }) do
    S.screen_w, S.screen_h = z[1], z[2]
    for _, a in ipairs({ 0, 90, 270 }) do
        plug:setSetting("recipe_angle", a ~= 0 and a or nil)
        for _, r in ipairs({ short, big, { title = string.rep("Nome ", 60), steps = { { items = { string.rep("á", 9000) } } } },
            { title = "Feira", ingredients = { { items = items(80, "um ingrediente comprido da feira") } }, steps = { { items = { "Vá." } } } } }) do
            for _, class in ipairs({ Recipe.Sheet, Recipe.Cook }) do
                local x = open(class, r)
                local W, H = z[1], z[2]
                if x:angle() ~= 0 then W, H = H, W end
                local low, wide, name = 0, 0, r.title:sub(1, 6) .. " " .. x.name .. " " .. a .. " " .. z[1]
                local paint = function(w, _, px, py)
                    local sz = w:getSize()
                    low, wide = math.max(low, py + sz.h), math.max(wide, px + sz.w)
                end
                TB.paintTo, TW.paintTo = paint, paint
                local made, freed = S.bb_created or 0, S.bb_freed or 0
                local _, p = Lock.build(plug, BB.COLOR_WHITE)
                TB.paintTo, TW.paintTo = old_tb, old_tw
                -- (with nothing that fits whole, the usual layout applies)
                T.eq(p ~= nil, not (r.title:find("^Nome") and class == Recipe.Sheet), name .. ": monta")
                T.ok(low <= H and wide <= W, name .. ": dentro da tela")
                if p then p:free() end
                T.eq((S.bb_created or 0) - made, (S.bb_freed or 0) - freed, name .. ": solta a memória")
                x:onClose()
            end
        end
    end
end
S.screen_w, S.screen_h = nil, nil
plug:setSetting("recipe_angle", nil)

T.suite("7.26: o que dá errado cai no modelo de sempre")
k:onClose()
k = open(Recipe.Cook, short)
Dashboard.low_memory = true
T.eq(Lock.build(plug, BB.COLOR_WHITE), nil, "pouca memória")
Dashboard.low_memory = nil
T.eq(Lock.build(plug, BB.COLOR_WHITE, "montando"), nil, "modo seguro")
local steps = k.steps; k.steps = { {} }
built = 0; lock()
T.ok(built > 0, "erro ao montar: o modelo normal aparece")
k.steps = steps
local stack = UIM._window_stack
UIM._window_stack = { { widget = k }, { widget = { covers_fullscreen = true } } }
T.eq(Lock.screen(), nil, "outra tela cheia por cima: não é a receita")
UIM._window_stack = { { widget = k }, { widget = { covers_fullscreen = true, is_repouso_popup = true } } }
T.eq(Lock.screen(), k, "uma janela por cima: é ela")
UIM._window_stack = stack
k:onClose()
T.eq(Lock.screen(), nil, "fechada")
plug.buildContext = nil
