-- 7.24: accessibility: nothing typed is lost without asking, tall text box
-- buttons, notices with time to read, right text size at any
-- DPI, states that don't rely on gray alone and clock menu without flashing.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local Panels, Popup, Style = require("repouso_panels"), require("repouso_popup"), require("repouso_style")
local VN, Draft = require("repouso_vaultnotes"), require("repouso_notedraft")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
require("repouso_i18n").setLanguage("pt")

local function last() return S.shown[#S.shown] end
local function button(d, name)
    for _, r in ipairs(d.buttons) do for _, b in ipairs(r) do if b.text == name then return b end end end
    error("sem o botão " .. name)
end
local closed = {}
local o_close = UIManager.close
UIManager.close = function(self, w) closed[w] = true; return o_close(self, w) end

T.suite("7.24: a nota em edição não se perde")
do
    local root = TESTDIR .. "/v7240acesso"
    os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "'")
    for k, v in pairs({ ics_dir = root, notes_space = "local" }) do plug:setSetting(k, v) end
    VN._local_made = nil
    local sc = VN.scope(plug)
    local file = sc.dir .. "/Horta.md"
    local function get() local f = io.open(file, "rb"); local s = f and f:read("*a"); if f then f:close() end; return s end
    local f = assert(io.open(file, "wb")); f:write("um\n"); f:close()
    local key, akey = Draft.key("edit", "Horta.md"), Draft.key("append", "Horta.md")
    local function edit(text)
        local d = Panels.noteEdit(plug, "Horta.md")
        if text then d.input = text; d.edited_callback() end
        return d
    end
    -- Delete and give up
    local d = edit("um e dois\n")
    button(d, "Excluir").callback()
    local ask = last()
    T.ok(ask.ok_text == "Excluir" and not closed[d], "Excluir pergunta por cima do texto")
    ask.cancel_callback(); S.runScheduled()
    T.ok(not closed[d] and d.input == "um e dois\n" and Draft.load(key) == "um e dois\n", "Cancelar: o texto continua, com rascunho")
    -- Discard asks
    button(d, "Fechar").callback()
    T.ok(closed[d], "Fechar fecha")
    d = edit()
    T.eq(d.input, "um e dois\n", "o rascunho volta")
    button(d, "Descartar").callback()
    T.ok(last().ok_text == "Descartar" and not closed[d] and Draft.load(key), "Descartar pergunta antes")
    last().ok_callback(); S.runScheduled()
    T.ok(closed[d] and last().input == "um\n" and not Draft.load(key), "confirmou: o texto salvo")
    button(last(), "Fechar").callback()
    -- Save that fails: the automatic draft continues
    local save, append = VN.save, VN.append
    VN.save = function() return nil, "cartão cheio" end
    d = edit("tres\n")
    button(d, "Salvar").callback()
    T.ok(not closed[d], "não gravou: a caixa fica")
    d.input = "tres e quatro\n"; d.edited_callback(); S.runScheduled()
    T.eq(Draft.load(key), "tres e quatro\n", "o que se digita depois da falha também vira rascunho")
    -- not even the draft saves
    local dsave = Draft.save
    Draft.save = function() return false end
    d.input = "cinco\n"
    button(d, "Fechar").callback()
    T.ok(last().ok_text == "Descartar" and not closed[d], "sem rascunho possível, Fechar pergunta")
    last().ok_callback(); S.runScheduled()
    T.ok(closed[d], "confirmou: fecha")
    Draft.save, VN.save = dsave, save
    Draft.clear(key)
    VN.append = function() return nil, "cartão cheio" end
    d = Panels.noteAppend(plug, "Horta.md"); d.input = "a"
    button(d, "Salvar").callback()
    d.input = "a e b"; d.edited_callback(); S.runScheduled()
    T.ok(not closed[d] and Draft.load(akey) == "a e b", "Anotar que falha: igual")
    VN.append = append
    button(d, "Salvar").callback()
    T.ok(closed[d] and get():find("a e b", 1, true) and not Draft.load(akey), "e grava quando dá")
    -- Delete for real
    d = edit("lixo")
    button(d, "Excluir").callback(); last().ok_callback(); S.runScheduled()
    T.ok(closed[d] and not get() and not Draft.load(key), "Excluir confirmado: a nota e o rascunho saem")
end

T.suite("7.24: a tarefa do TaskNotes que não gravou continua na caixa")
do
    local TN = require("repouso_tasknotes")
    local create, vault = TN.create, plug:getSetting("obsidian_vault")
    plug:setSetting("obsidian_vault", TESTDIR)
    TN.create = function() return nil, "cartão cheio" end
    Panels.newTaskNote(plug)
    local d = last(); d.input = "Comprar tinta"
    button(d, "Criar").callback()
    T.ok(not closed[d] and d.input == "Comprar tinta", "falhou: o texto fica")
    TN.create = function() return "Comprar tinta.md" end
    button(d, "Criar").callback()
    T.ok(closed[d], "criou: fecha")
    TN.create = create; plug:setSetting("obsidian_vault", vault)
end

T.suite("7.24: botões das caixas de texto")
do
    local n, low = 0, {}
    for f in io.popen("ls lib/*.lua"):lines() do
        local src = io.open(f):read("*a")
        for body in src:gmatch("nputDialog:new(%b{})") do
            n = n + 1
            if not body:find("buttons = [%w_%.%(%)\"]*tall") then low[#low + 1] = f end
        end
    end
    T.ok(n >= 14, "achou as caixas de texto: " .. n)
    T.eq(table.concat(low, " "), "", "todas com a altura das janelas")
end

T.suite("7.24: avisos com tempo de ler")
do
    local old, got = package.loaded["ui/widget/notification"], nil
    package.loaded["ui/widget/notification"] = { new = function(_, o) got = o; return o end }
    Popup.brief("Copiado.", 2); T.ok(got.timeout >= 2 and got.timeout <= 4, "curtinho: " .. got.timeout .. " s")
    Popup.brief("Não deu para desfazer: já foi para o Mindwtr"); T.ok(got.timeout >= 5, "44 letras: " .. got.timeout .. " s")
    Popup.brief("Curto", 6); T.eq(got.timeout, 6, "o tempo pedido vale, se é maior")
    package.loaded["ui/widget/notification"] = old
    Popup.brief(string.rep("palavra ", 15)); T.ok(last().timeout >= 12, "longo, na janela de sempre: " .. last().timeout .. " s")
end

T.suite("7.24: a letra em qualquer DPI")
do
    local scale = Screen.scaleBySize
    local function at(k) Screen.scaleBySize = function(_, x) return math.ceil(x * k) end; return Style.fsize(0.030, 1, 1) * k end
    local one = at(1)
    for _, k in ipairs({ 1.1, 1.25, 1.5, 1.79, 2 }) do
        T.ok(math.abs(at(k) - one) <= k, "escala " .. k .. ": o mesmo tamanho na tela (" .. at(k) .. " de " .. one .. ")")
    end
    Screen.scaleBySize = scale
end

T.suite("7.24: Sequência: dia sem leitura é um ponto pequeno")
do
    local V = require("repouso_view")
    local pill, sizes = V.pill, {}
    V.pill = function(w, h, color) sizes[#sizes + 1] = { w, color }; return pill(w, h, color) end
    local now = os.time{ year = 2026, month = 3, day = 14, hour = 12 }
    local days = { [require("repouso_extras").Stats.dayKey(now)] = true }
    local c = Popup.colors and Popup.colors() or { text = 1, bg = 0, muted = 2, line = 3 }
    pcall(Panels.streakItems, 500, c, { days = days, streak = 1, best = 1 }, now)
    V.pill = pill
    local big, small = 0, 0
    for _, z in ipairs(sizes) do if z[1] >= 12 then big = big + 1 else small = small + 1 end end
    T.ok(big == 1 and small >= 28, "um grande e o resto pequeno: " .. big .. "/" .. small)
end

T.suite("7.24: o menu do relógio não pisca ao folhear")
do
    local dirty, o_dirty = nil, UIManager.setDirty
    local o_in, o_un = UIManager.scheduleIn, UIManager.unschedule
    UIManager.scheduleIn, UIManager.unschedule = function() end, function() end
    UIManager.setDirty = function(_, _, mode) dirty = mode end
    local st = plug:openStand(); st:onShow()
    local function press(name)
        local _, cells = st:menuLayout()
        for _, c in ipairs(cells) do
            if c.text == name then
                dirty = nil
                st:onTapStand(nil, { pos = { x = c.x + math.floor(c.w / 2), y = c.y + math.floor(c.h / 2) } })
                return dirty
            end
        end
        error("sem " .. name)
    end
    st.menu = true
    T.eq(press("Noite ›"), "ui", "Noite"); T.eq(press("‹ Voltar"), "ui", "‹ Voltar")
    T.eq(press("Placas"), "full", "o mostrador mudou: tela inteira")
    dirty = nil; st:onTapStand(nil, { pos = { x = 2, y = 2 } }); T.eq(dirty, "ui", "tocar fora"); T.eq(st.menu, nil, "fechou")
    st.menu = true; dirty = nil
    st:onTapStand(nil, { pos = { x = 1, y = 1 } })
    T.ok(dirty == "ui" and not st.menu, "tocar fora")
    st:onClose()
    UIManager.setDirty, UIManager.scheduleIn, UIManager.unschedule = o_dirty, o_in, o_un
end
UIManager.close = o_close
