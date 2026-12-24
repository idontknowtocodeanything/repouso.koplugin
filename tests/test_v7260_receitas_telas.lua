-- 7.26: as telas das receitas, com o lado dos dados de mentira (a API do contrato):
-- lista, receita com ☐, Cozinhar, ingredientes no passo, links que não viraram
-- receita, Desfazer, girar, tela acesa, e textos que não cabem.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
local I18n, Safe, Popup = require("repouso_i18n"), require("repouso_safe"), require("repouso_popup")
local Share = require("pluginshare")
I18n.setLanguage("pt")
local real = { r = package.loaded["repouso_recipes"], i = package.loaded["repouso_recipe_inbox"] }

local function items(n, s) local t = {}; for i = 1, n do t[i] = s .. " " .. i end; return t end
local LONG = string.rep("Misture devagar até a massa soltar do fundo da panela, sem parar de mexer. ", 40)
local DB = {
    bolo = { id = "bolo", title = "Bolo de fubá da serra", time_min = 50, site = "cozinha.example", yield = "8",
        ingredients = { { items = { "2 ovos", "1 xícara de fubá", "1 xícara de leite" } } },
        steps = { { items = { "Bata tudo.", "Unte a forma.", "Asse por 40 minutos.", "Sirva morno." } } } },
    torta = { id = "torta", title = "Torta de abóbora", time_min = 100, site = "cozinha.example", yield = "12 fatias",
        ingredients = { { group = "Massa", items = { "Farinha", "Manteiga" } }, { group = "Recheio", items = { "Abóbora" } } },
        steps = { { group = "Massa", items = { "Amasse." } }, { group = "Recheio", items = { LONG, "Recheie." } } } },
    feira = { id = "feira", title = "Sopa de feira", ingredients = { { items = items(60, "ingrediente da feira") } },
        steps = { { items = { "Cozinhe." } } } },
    seca = { id = "seca", title = "Sem passos", ingredients = { { items = { "Pão" } } }, steps = {} },
    crua = { id = "crua", title = "Sem ingredientes", ingredients = {}, steps = { { items = { "Só faça.", "E sirva." } } } },
    monstro = { id = "monstro", title = string.rep("Título enorme ", 40),
        ingredients = { { items = { string.rep("sal ", 3000), string.rep("x", 9000) } } },
        steps = { { items = { string.rep("á", 9000), LONG .. LONG } } } },
    ["@l"] = { id = "@l", title = "Link novo", state = "link", site = "site.example" },
    ["@f"] = { id = "@f", title = "Página difícil", state = "failed", site = "site.example", raw = "Texto da página." },
    ["@g"] = { id = "@g", title = "Página vazia", state = "failed", site = "site.example" },
    ["@h"] = { id = "@h", title = "Site fechado", state = "failed", site = "site.example", reason = "recusou" },
    ["@i"] = { id = "@i", title = "Site fora do ar", state = "failed", site = "site.example", reason = "fora_do_ar" },
}
local ORDER = { "torta", "bolo", "@l", "@f", "@g", "@h", "@i" }
local prog, log, got, wrong = {}, {}, {}, nil
local R = {
    list = function(o)
        if wrong == "list" then error("disco") end
        log.order = o
        local t = {}
        for _, id in ipairs(ORDER) do
            local r = DB[id]
            if r then t[#t + 1] = { id = id, title = r.title, time_min = r.time_min, state = r.state or "ok", site = r.site } end
        end
        return t
    end,
    get = function(id)
        got[#got + 1] = id
        if wrong == "get" then error("disco") end
        return DB[id], "nao_existe"
    end,
    delete = function(id) local r = DB[id]; DB[id] = nil; return r ~= nil, { id = id, r = r } end,
    restore = function(t) DB[t.id] = t.r; return true, t.id end,
    progress = function(id) return prog[id] end,
    setProgress = function(id, p) log.writes = (log.writes or 0) + 1; prog[id] = p end,
}
local Inbox = { ready = function() return not wrong, wrong end, reason = function(c) return c and "motivo " .. c end,
    sync = function(cb) log.cb = cb end, fetch = function(id, cb) log.fetch, log.cb = id, cb end }
package.loaded["repouso_recipes"], package.loaded["repouso_recipe_inbox"] = R, Inbox
local Receive = { available = function() return wrong ~= "sem_receber" end,
    open = function(_, cb) log.receive, log.change = (log.receive or 0) + 1, cb end }
package.loaded["repouso_recipe_receive"] = Receive
local UI = require("repouso_recipe_ui")

local UIM = require("ui/uimanager")
local dirty = {}
local old_dirty, old_flush, flushes = UIM.setDirty, Dashboard.flushSoft, 0
UIM.setDirty = function(_, w, m, r) if type(m) == "function" then m, r = m() end; dirty = { w, m, r } end
Dashboard.flushSoft = function() flushes = flushes + 1; return true end
local clock = 1000
local old_now, old_time = Popup.now, os.time
Popup.now = function() clock = clock + 1; return clock end
local shift = 0
os.time = function(t) return t and old_time(t) or old_time() + shift end -- luacheck: ignore

local function top() return S.shown[#S.shown] end
local BB = require("ffi/blitbuffer")
local bb = BB.new(600, 800)
local function paint(s) s:paintTo(bb, 0, 0) end
-- um toque de verdade no meio do botão, na posição em que a tela está
local function tapAt(s, x, y)
    local r = s:toScreen({ x = x, y = y, w = 1, h = 1 })
    s:onTapRecipe(nil, { pos = { x = r.x, y = r.y } })
end
local function button(s, a) for _, b in ipairs(s.buttons) do if b.action == a then return b end end end
local function tap(s, a) local b = button(s, a); tapAt(s, b.x + b.w / 2, b.y + b.h / 2) end
local function press(p, text)
    for _, b in ipairs(p.buttons) do
        if b.text == text then b.callback(p); return true end
        for _, m in ipairs(b.more or {}) do if m.text == text then m.callback(p); return true end end
    end
    T.ok(false, "botão " .. text)
end
-- as linhas de uma janela: { texto, ao tocar }
local function rows(p)
    local out = {}
    local function walk(w, cb, seen)
        if type(w) ~= "table" or seen[w] then return end
        seen[w] = true
        cb = w.tap_callback or cb
        if type(w.text) == "string" then out[#out + 1] = { w.text, cb } end
        for _, c in ipairs(w) do walk(c, cb, seen) end
    end
    for _, pg in ipairs(p.pages) do walk(pg, nil, {}) end
    return out
end
local function say(p) local t = {}; for _, r in ipairs(rows(p)) do t[#t + 1] = r[1] end; return table.concat(t, "|") end
local function tapRow(p, text) for _, r in ipairs(rows(p)) do if r[1] == text and r[2] then return r[2]() end end; T.ok(false, "linha " .. text) end
local function inbounds(s, what)
    for _, b in ipairs(s.buttons) do
        T.ok(b.x >= 0 and b.y >= 0 and b.x + b.w <= s.W and b.y + b.h <= s.H, what .. ": botão dentro da tela")
        T.ok(not b.action or b.h >= 54 and b.w >= 54, what .. ": botão de 54 ou mais")
    end
    for _, l in ipairs(s.rows or {}) do
        T.ok(l.y + l.h <= (button(s, "less") or button(s, "text") or button(s, "peek")).y, what .. ": linha acima dos botões")
        T.ok(l.it.label or l.h >= 48, what .. ": linha de 48 ou mais")
    end
end

local function names(p) local t = {}; for _, b in ipairs(p.buttons) do t[#t + 1] = b.text end return table.concat(t, "|") end
T.suite("7.26: Mais › Receitas e o gesto")
plug:showPanelMore(nil)
local more, where = top(), nil
for _, row in ipairs(more.buttons) do for _, b in ipairs(row) do if b.text == "Receitas ›" then where = b end end end
T.ok(where, "botão em Mais")
where.callback()
local list = top()
T.eq(list.title, "Receitas", "abre a lista")
T.eq(list.subtitle, "2 receitas", "quantas, sem os links")
T.eq(#got, 0, "a lista não abre nenhuma receita")
T.eq(plug:onRepousoRecipes(), true, "o gesto abre também")
list = top()

T.suite("7.26: a lista")
local text = say(list)
T.ok(text:find("1 h 40", 1, true) and text:find("só o link", 1, true) and text:find("não deu para ler", 1, true), "tempo e estados")
T.eq(log.order, "recent", "recentes primeiro")
press(list, "recentes ⇅")
T.ok(log.order == "name" and plug:getSetting("recipes_sort") == "name", "a ordem fica guardada")
press(top(), "por nome ⇅")
T.ok(log.order == "recent" and plug:getSetting("recipes_sort") == nil, "e volta")

T.suite("7.26: a receita e os ☐")
tapRow(top(), "Torta de abóbora")
local s = top()
T.eq(table.concat(got, ","), "torta", "só a receita tocada é aberta")
T.ok(s.name == "repouso_recipe" and #s.rows == 5 and s.rows[1].it.label == "Massa", "ingredientes em grupos")
paint(s); inbounds(s, "receita")
log.writes, flushes = 0, 0
local row = s.rows[5]
tapAt(s, row.x + 100, row.y + 10)
T.ok(s.checks["2.1"], "a linha inteira marca")
T.ok(dirty[2] == "ui" and dirty[3].h == row.h, "só a linha se redesenha")
tapAt(s, row.x + 1, row.y + row.h - 1)
T.ok(not s.checks["2.1"], "e desmarca")
tapAt(s, row.x + 1, row.y + 1)
T.ok(log.writes == 0 and flushes == 0, "marcar não grava")

T.suite("7.26: Cozinhar")
T.eq(button(s, "cook").label, "Cozinhar ›", "começa do 1")
tap(s, "cook")
local k = top()
T.ok(s.closed and s.items == nil and k.name == "repouso_recipe_cook", "a folha solta a memória")
T.eq(flushes, 0, "entre as duas telas nada vai para o cartão")
paint(k); inbounds(k, "passo")
T.ok(k.checks["2.1"], "a marca veio junto")
T.eq(k.f_step, k.sizes[1], "passo curto: letra maior")
tap(k, "next")
T.ok(k.step == 2 and #k.parts > 1 and k.f_step == k.sizes[3], "passo enorme: em partes")
T.eq((table.concat(k.parts, " "):gsub(" $", "")), (LONG:gsub(" $", "")), "nenhuma palavra se perde")
for _, p in ipairs(k.parts) do T.ok(k:tall(p, k.f_step, k.tw) <= k.after_y - k.text_y, "cada parte cabe"); T.ok(p:find("%.$"), "sem cortar frase") end
paint(k)
local n = #k.parts
for _ = 1, n do tap(k, "next") end
T.eq(k.step, 3, "depois da última parte, o passo seguinte")
T.eq(button(k, "next").label, "Terminar", "o último passo")
tap(k, "prev")
T.ok(k.step == 2 and k.part == n, "voltar cai na última parte")
tapAt(k, k.W - 60, k.text_y + 50)
T.eq(k.step, 3, "tocar na metade direita avança")
tapAt(k, 60, k.text_y + 50)
T.eq(k.step, 2, "na esquerda, volta")
Popup.now = function() return clock end
tap(k, "prev"); local part = k.part; tap(k, "prev")
T.eq(k.part, part, "dois toques colados contam como um")
Popup.now = function() clock = clock + 1; return clock end

T.suite("7.26: ingredientes no passo")
tap(k, "peek")
paint(k); inbounds(k, "ingredientes")
T.ok(#k.buttons == 1 and k.buttons[1].label == "‹ Voltar ao passo 2", "um botão só, o de voltar")
tapAt(k, k.rows[2].x + 5, k.rows[2].y + 5)
T.ok(k.checks["1.1"], "marca daqui também")
k:onClose()
T.ok(not k.peek and not k.closed, "a tecla Voltar volta ao passo")

T.suite("7.26: girar")
for _, a in ipairs({ 90, 270 }) do
    tap(k, "turn")
    T.eq(plug:getSetting("recipe_angle"), a, "gira e guarda: " .. a)
    T.ok(k.W == 800 and k.H == 600 and k.wide, "deitado")
    local before = (S.bb_created or 0) - (S.bb_freed or 0)
    paint(k); inbounds(k, "deitado " .. a)
    T.eq((S.bb_created or 0) - (S.bb_freed or 0), before, "a imagem girada é solta")
    local x, y = k:toView(k:toScreen({ x = 700, y = 100, w = 1, h = 1 }).x, k:toScreen({ x = 700, y = 100, w = 1, h = 1 }).y)
    T.ok(x == 700 and y == 100, "o toque cai no lugar certo")
    local st = k.step; tap(k, "next"); tap(k, "prev")
    T.eq(k.step, st, "os botões respondem deitado")
    tap(k, "peek"); paint(k); inbounds(k, "ingredientes deitado"); tap(k, "peek")
end
tap(k, "turn")
T.ok(plug:getSetting("recipe_angle") == nil and k.W == 600, "e volta a ficar em pé")

T.suite("7.26: a tela acesa")
T.eq(Share.pause_auto_suspend, true, "acesa enquanto cozinha")
shift = 1700; S.runScheduled()
T.ok(Share.pause_auto_suspend and k.awake, "28 min sem toque: ainda")
shift = 1900; S.runScheduled()
T.ok(not Share.pause_auto_suspend and not k.awake, "meia hora sem toque: solta")
local function beats() local c = 0; for _, f in ipairs(S.pending()) do if f:find("recipe_cook") then c = c + 1 end end; return c end
T.eq(beats(), 0, "e nada mais fica agendado")
tapAt(k, 60, k.text_y + 50)
T.ok(Share.pause_auto_suspend and beats() == 1, "um toque acende de novo")
local step = k.step
k:onSuspend()
T.ok(not Share.pause_auto_suspend and beats() == 0, "ao bloquear, solta")
T.ok(prog.torta and prog.torta.step == step and prog.torta.checks["2.1"] and flushes > 0, "e guarda o passo e as marcas")
k:onResume()
T.ok(Share.pause_auto_suspend and k.step == step and not k.closed, "ao acordar, o mesmo passo")
S.battery = 10; S.runScheduled()
T.eq(Share.pause_auto_suspend, false, "bateria fraca: pode dormir")
S.charging = true; S.runScheduled()
T.eq(Share.pause_auto_suspend, true, "na tomada: acesa")
S.battery, S.charging = nil, nil
local Stand = require("repouso_stand")
Stand.active = { awake = true }
tap(k, "back")
local page = top()
T.eq(page.name, "repouso_recipe", "× volta à receita")
page:onClose()
T.eq(Share.pause_auto_suspend, true, "com o relógio de mesa por baixo, a escolha dele continua")
Stand.active = nil

T.suite("7.26: retomar e terminar")
list = top()
text = say(list)
T.ok(text:upper():find("CONTINUAR", 1, true), "a seção Continuar")
T.ok(text:find("passo " .. step, 1, true), "a começada diz o passo")
T.eq(select(2, text:gsub("Torta de abóbora", "")), 1, "e aparece uma vez só")
tapRow(list, "Torta de abóbora")
k = top()
T.ok(k.name == "repouso_recipe_cook" and k.step == step, "e abre direto nele")
tap(k, "back"); s = top()
T.eq(button(s, "cook").label, step > 1 and "Passo " .. step .. " ›" or "Cozinhar ›", "na receita, o botão leva ao passo")
tap(s, "cook"); k = top()
while not k.at_end do tap(k, "next") end
tap(k, "next")
T.ok(k.closed and top().title == "Receitas" and prog.torta == nil, "Terminar volta à lista e esquece o passo")
T.eq(Share.pause_auto_suspend, false, "e solta a tela")
T.ok(not say(top()):find("Outras", 1, true), "sem nada começado, uma lista só")

T.suite("7.26: Texto todo e Excluir com Desfazer")
tapRow(top(), "Bolo de fubá da serra"); s = top()
T.eq(require("repouso_recipe_text").about(s.recipe), "8 porções · 50 min · cozinha.example", "a linha de baixo do título")
tap(s, "text")
local p = top()
T.ok(p.fullscreen and p.title == "Bolo de fubá da serra", "em tela cheia")
T.ok(say(p):find("Asse por 40 minutos", 1, true), "com o modo de preparo")
press(p, "‹ Voltar")
T.ok(not s.closed and s.awake, "a receita continua por baixo")
tap(s, "text"); press(top(), "Excluir")
T.ok(DB.bolo == nil and s.closed, "excluída")
local undo = top()
T.ok(undo.name == "repouso_undo" and undo.text:find("Bolo de fubá", 1, true), "com Desfazer")
undo.fn()
T.ok(DB.bolo and say(top()):find("Bolo de fubá", 1, true), "desfeito, volta à lista")

T.suite("7.26: só o link e o que não deu para ler")
tapRow(top(), "Link novo"); p = top()
T.ok(#p.buttons == 3 and say(p):find("Só o link chegou", 1, true) and say(p):find("site.example", 1, true), "o aviso e o site")
press(p, "Baixar ›")
T.eq(log.fetch, "@l", "baixa este")
log.cb({ err = "sem_rede" })
T.ok(top() ~= p and not p.gone, "sem rede: avisa e a janela fica")
DB["nova"] = { id = "nova", title = "Agora sim", ingredients = {}, steps = { { items = { "Faça." } } } }
log.cb({ new = 1, id = "nova" })
T.ok(p.gone and top().recipe.id == "nova", "baixou: abre a receita")
top():onClose()
tapRow(top(), "Página difícil"); p = top()
press(p, "Ler a página ›")
T.ok(say(top()):find("Texto da página", 1, true), "lê a página")
press(top(), "‹ Voltar"); p = top()
press(p, "Mais…")
T.eq(p._more[1].text, "Receber do celular ›", "ou manda o texto")
T.ok(p.body:getSize().h >= p.more_table:getSize().h, "as três linhas cabem na janela")
p._more[2].callback(p); T.ok(p._more[2].keep and not p.gone, "tentar de novo: a janela fica")
local cb = log.cb
press(p, "‹ Voltar")
local before = #S.shown
top():onClose()
cb({ new = 1, id = "nova" })
T.eq(#S.shown, before, "chegou depois que a pessoa saiu: nada se abre")
UI.open(plug); tapRow(top(), "Página vazia"); p = top()
T.ok(not say(p):find("Ler", 1, true) and p.buttons[3].text == "Receber ›", "sem texto: receber, ou o resto em Mais…")
p.buttons[2].more[2].callback(p); top().fn()
for id, want in pairs({ ["@h"] = "‹ Voltar|Mais…|Receber ›", ["@i"] = "‹ Voltar|Excluir|Tentar de novo" }) do
    p = UI.waiting(plug, DB[id])
    T.eq(names(p), want, "o que resolve cada um")
    p:onClose()
end
p = UI.waiting(plug, DB["@h"]); press(p, "Receber ›")
T.ok(p.gone and UI.open_list and log.receive == 1, "abre o código por cima da lista")
wrong = "sem_receber"; p = UI.waiting(plug, DB["@h"])
T.eq(names(p), "‹ Voltar|Excluir|Tentar de novo", "sem como receber: como antes"); p:onClose(); wrong = nil

T.suite("7.26: Receber")
UI.open(plug); p = top()
T.eq(names(p), "recentes ⇅|Sincronizar ›|Receber ›", "com o Koofr: os três")
press(p, "Receber ›")
DB["qr"] = { id = "qr", title = "Veio do celular", ingredients = {}, steps = { { items = { "Faça." } } } }
table.insert(ORDER, 1, "qr"); log.change()
T.ok(p ~= UI.open_list and say(UI.open_list):find("Veio do celular", 1, true), "chegou: a lista se refaz")
Receive.active = {}; p = UI.open_list; log.change()
T.ok(p == UI.open_list and Receive.active.changed, "com o código aberto de novo, espera ele fechar")
Receive.active = nil; UI.open_list:onClose(); log.change()
T.eq(UI.open_list, nil, "lista fechada: não reabre")
wrong = "sem_koofr"; UI.open(plug)
T.eq(names(top()), "recentes ⇅|Receber ›", "sem o Koofr: só Receber")
wrong = "no_cofre"; UI.open(plug)
T.eq(names(top()), "recentes ⇅|Sincronizar ›|Receber ›", "dentro do cofre: o botão diz por quê")
wrong = nil; UI.open_list:onClose()

T.suite("7.26: Sincronizar")
UI.open(plug)
press(top(), "Sincronizar ›")
S.infos = S.infos or {}
log.cb({ new = 2 })
local open = UI.open_list
T.ok(open and open.title == "Receitas", "chegou: a lista se refaz")
open:onClose()
log.cb({ new = 1 })
T.eq(UI.open_list, nil, "fechada, não reabre")
UI.open(plug); wrong = "no_cofre"; log.cb = nil
press(top(), "Sincronizar ›")
T.eq(log.cb, nil, "dentro do cofre, não busca")
wrong = nil; UI.open_list:onClose()
UI.recipe(plug, "bolo"); s = top(); before = #S.shown
UI.sync(plug); log.cb({ new = 1 })
T.eq(#S.shown, before, "com a receita aberta, nenhum aviso por cima")
s:onClose()

T.suite("7.26: vazia e com erro")
local keep = ORDER; ORDER = {}
UI.open(plug); p = top()
local lines = rows(p)
T.eq(#lines, 2, "duas linhas")
for _, l in ipairs(lines) do T.ok(#l[1] <= 64, "curtas") end
T.eq(names(p), "Fechar|Sincronizar ›|Receber ›", "com o Koofr")
wrong = "sem_koofr"; UI.open(plug); T.eq(names(top()), "Fechar|Receber ›", "sem o Koofr"); wrong = nil
ORDER = keep; wrong = "list"
T.ok(UI.open(plug) and say(top()):find("Não deu para abrir as receitas", 1, true), "erro na lista: diz e não cai")
wrong = nil; UI.open(plug); wrong = "get"
tapRow(top(), "Torta de abóbora")
T.ok(UI.open_list, "erro ao abrir: volta à lista")
wrong = nil
UI.recipe(plug, "sumiu"); T.ok(UI.open_list, "receita que sumiu: idem")
package.loaded["repouso_recipes"] = false
package.preload["repouso_recipes"] = function() error("sem módulo") end
T.ok(pcall(UI.open, plug), "sem o módulo de dados: não cai")
package.preload["repouso_recipes"], package.loaded["repouso_recipes"] = nil, R

T.suite("7.26: tamanhos difíceis")
local SIZES = { { 600, 800 }, { 800, 600 }, { 1072, 1448 } }
for _, z in ipairs(SIZES) do
    S.screen_w, S.screen_h = z[1], z[2]
    for _, id in ipairs({ "feira", "seca", "crua", "monstro", "torta" }) do
        UI.recipe(plug, id); s = top()
        local seen, what = 0, id .. " " .. z[1]
        for i = 1, #s.pages do
            paint(s); inbounds(s, what)
            for _, l in ipairs(s.rows) do if l.it.key then seen = seen + 1 end end
            if i < #s.pages then tap(s, "more") end
        end
        T.eq(seen, s.total, what .. ": todos os ingredientes, uma vez cada")
        T.eq(button(s, "cook") ~= nil, id ~= "seca", what .. ": Cozinhar só com passos")
        if id ~= "seca" then
            tap(s, "cook"); k = top()
            T.eq(not button(k, "peek").off, id ~= "crua", what .. ": Ingredientes só se houver")
            local turns = 0
            while not k.at_end and turns < 400 do
                paint(k); turns = turns + 1
                T.ok(k:tall(k.parts[k.part], k.f_step, k.tw) <= k.after_y - k.text_y, what .. ": a parte cabe")
                tap(k, "next")
            end
            T.ok(k.at_end, what .. ": chega ao fim")
            tap(k, "back")
        end
        top():onClose()
    end
end
S.screen_w, S.screen_h = nil, nil

T.suite("7.26: um erro ao pintar")
UI.recipe(plug, "bolo"); tap(top(), "cook"); k = top()
S.paint_error = "tinta"
T.ok(pcall(paint, k), "não derruba o KOReader")
S.paint_error = nil
T.ok(not Share.pause_auto_suspend, "solta a tela na hora")
S.runScheduled()
T.ok(k.closed and Safe.last_error:find("tinta", 1, true) and UI.open_list, "fecha, anota e volta à lista")
T.eq(beats(), 0, "sem nada agendado")

T.suite("7.26: tema escuro e idiomas")
local old_dark = plug.isDarkRender
plug.isDarkRender = function() return true end
UI.recipe(plug, "bolo"); s = top(); paint(s)
T.eq(tostring(s.c.bg), "Color8(0)", "fundo preto")
s:onClose()
plug.isDarkRender = old_dark
for lang, word in pairs({ en = "Next ›", es = "Siguiente ›" }) do
    I18n.setLanguage(lang); prog.torta = nil
    UI.recipe(plug, "torta"); tap(top(), "cook"); k = top()
    T.eq(button(k, "next").label, word, lang)
    paint(k); inbounds(k, lang); tap(k, "back"); top():onClose()
end
I18n.setLanguage("pt")

os.time, Popup.now, UIM.setDirty, Dashboard.flushSoft = old_time, old_now, old_dirty, old_flush -- luacheck: ignore
package.loaded["repouso_recipes"], package.loaded["repouso_recipe_inbox"] = real.r, real.i
package.loaded["repouso_recipe_ui"] = nil
plug:setSetting("recipe_angle", nil); plug:setSetting("recipes_sort", nil)
Share.pause_auto_suspend = false
S.runScheduled()
