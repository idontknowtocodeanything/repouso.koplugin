-- 7.28: texts of the guided setup and what it opens, errors without the technical
-- text, Undo for 20 s, confirmations with tall buttons and the notice on the
-- rotated desk clock.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
local root = TESTDIR .. "/v7280_textos"
os.execute("rm -rf '" .. root .. "'; mkdir -p '" .. root .. "/.cache'")
plug:setSetting("ics_dir", root); plug:setSetting("bg_downloads", false)
local UIManager, I18n, Popup = require("ui/uimanager"), require("repouso_i18n"), require("repouso_popup")
local Mindwtr, Updater, Log = require("repouso_mindwtr"), require("repouso_updater"), require("repouso_log")
local function last() return S.shown[#S.shown] end
local function button(d, name)
    for _, r in ipairs(d.buttons) do for _, b in ipairs(r) do if b.text == name then return b end end end
    error("sem o botão " .. name)
end
local closed, real_close = {}, UIManager.close
UIManager.close = function(self, w, ...) closed[w] = true; return real_close(self, w, ...) end
local back, real_next = 0, plug.wizardNext
plug.wizardNext = function() back = back + 1 end
local logged, real_add, real_info = {}, Log.add, Log.info
Log.add = function(_, ...) logged[#logged + 1] = table.concat({ ... }, " ") end
Log.info = function(...) logged[#logged + 1] = table.concat({ ... }, " ") end
local function inLog(s) return table.concat(logged, "\n"):find(s, 1, true) ~= nil end

T.suite("7.28: senha recusada ou sem rede: só o aviso")
local real_list = Mindwtr.listFolder
local srv = { name = "Nuvem", address = "https://nuvem.exemplo/dav", username = "u", password = "p" }
for _, use in ipairs({ false, function() end }) do
    for err, want in pairs({
        ["usuário ou senha do WebDAV recusados (HTTP 401)"] = "Usuário ou senha recusados. Confira no Armazenamento em nuvem do KOReader.",
        ["host or service not provided, or not known"] = "Sem internet. Confira o Wi-Fi.",
        ["conexão fraca ou sem internet (tenta de novo em alguns minutos)"] = "Sem internet. Confira o Wi-Fi.",
        ["timeout"] = "O servidor demorou a responder. Tente de novo mais tarde." }) do
        Mindwtr.listFolder = function() return nil, err end
        back = 0
        plug:browseMindwtrFolder(srv, "/", nil, nil, use or nil)
        T.eq(last().text, want, "aviso: " .. err)
        T.ok(not last().buttons, "sem pedir o caminho")
        last().dismiss_callback(); T.eq(back, 1, "e volta à configuração guiada")
    end
    for _, err in ipairs({ "pasta não encontrada no servidor", "HTTP 405", "HTTP 500" }) do
        Mindwtr.listFolder = function() return nil, err end
        plug:browseMindwtrFolder(srv, "/x", nil, nil, use or nil)
        T.eq(last().description, "Não deu para listar as pastas. Digite o caminho.", "outro erro: pede o caminho, sem o técnico")
    end
    back = 0; button(last(), "Cancelar").callback(); T.eq(back, 1, "Cancelar o caminho volta à guiada")
    Mindwtr.listFolder = function() return { "Notas" }, false, false, {} end
    plug:browseMindwtrFolder(srv, "/", nil, nil, use or nil)
    back = 0; button(last(), "Cancelar").callback(); T.eq(back, 1, "Cancelar as pastas também")
end
Mindwtr.listFolder = real_list

T.suite("7.28: endereço errado mantém o que foi digitado")
local n0, real_all = #plug:calendarUrls(), plug.refreshAll
plug.refreshAll = function() end
plug:addUrlDialog()
local d = last(); d.input = "calendar.exemplo/basic.ics"
button(d, "Adicionar").callback()
T.eq(last().text, "O endereço deve começar com https://.", "diz o que falta")
T.ok(not closed[d] and #plug:calendarUrls() == n0, "a janela fica, e nada é guardado")
d.input = "https://calendar.exemplo/basic.ics"; button(d, "Adicionar").callback()
T.ok(closed[d] and #plug:calendarUrls() == n0 + 1, "corrigido: adiciona e fecha")
plug.refreshAll = real_all; plug:setSetting("ics_urls", nil)
plug:textSettingDialog("mindwtr_url", "Pasta WebDAV do Mindwtr", "", false)
d = last(); d.input = "nuvem.exemplo"; button(d, "Salvar").callback()
T.ok(not closed[d] and plug:getSetting("mindwtr_url") ~= "nuvem.exemplo", "a pasta WebDAV também")
plug:pirateKeyDialog(); d = last(); d.input = "chave com espaço!"; button(d, "Salvar").callback()
T.ok(not closed[d] and not plug:getSetting("pirate_key"), "e a chave do clima")

T.suite("7.28: atualização e notícias sem erro técnico")
local real_check, real_install, real_restore, real_backup = Updater.check, Updater.install, Updater.restore, Updater.backupVersion
local function clean(s) return not (s:find("HTTP") or s:find("%.lua") or s:find("reset") or s:find("service")) end
for err, want in pairs({ ["host or service not provided, or not known"] = "Sem internet. Confira o Wi-Fi.",
    ["HTTP 403"] = "O GitHub limitou os pedidos desta rede. Tente de novo daqui a uma hora.",
    ["connection reset by peer"] = "Não deu certo agora. Tente de novo mais tarde.",
    ["lib/repouso_updater.lua:9: x"] = "Não deu certo agora. Tente de novo mais tarde.",
    ["não consegui gravar na pasta do plugin"] = "Não deu para gravar no Kindle. Veja se há espaço livre." }) do
    logged = {}
    Updater.check = function() return nil, err end
    plug:checkUpdate(true)
    T.eq(last().text, "Não deu para verificar. " .. want, "procurar: " .. err)
    T.ok(inLog(err), "o original vai para o registro")
    Updater.install = function() return nil, err end
    plug:installUpdate()
    T.eq(last().text, "A atualização falhou e nada mudou.\n\n" .. want, "instalar")
end
Updater.backupVersion = function() return "7.1" end
Updater.restore = function() return nil, "a cópia guardada está incompleta" end
plug:restorePrevious(); last().ok_callback(); S.runScheduled()
T.eq(last().text, "Não deu para voltar e nada mudou.\n\nA versão guardada está incompleta.", "voltar à versão anterior")
Updater.check, Updater.install, Updater.restore, Updater.backupVersion = real_check, real_install, real_restore, real_backup
logged = {}
local line = plug:newsSummary(1, { "Folha: HTTP 404", "Outro: x" }, 3)
T.eq(line, "Notícias: 1 de 3 feed(s). Folha: a página não existe mais: confira o endereço (+1)", "notícias: qual feed e o que fazer")
T.ok(inLog("Folha: HTTP 404") and Main.diag.news_error:find("HTTP 404", 1, true), "o técnico fica no registro e no diagnóstico")
for _, e in ipairs({ "Folha: connection reset by peer", "Folha: closed", "Folha: host not found", "lib/x.lua:3: y",
    "Folha: conexão lenta: chegue mais perto do roteador e tente de novo" }) do
    T.ok(clean(plug.explainError(e, "news", "show")) and plug.explainError(e, "news", "show") ~= e or e:find("lenta"), "limpo: " .. e)
end
T.eq(plug.explainError("Folha: nenhuma notícia no feed", "news", "show"), "Folha: nenhuma notícia no feed", "o motivo nosso fica")
Main.diag.news_error = nil

T.suite("7.28: inglês e espanhol na configuração guiada")
local PT = "[áâãàéêíóôõúçÁÂÃÉÊÍÓÔÕÚÇ]"
local FILES = { "wizard", "settings", "sync", "versions", "checks", "news", "standpower", "neterror", "tls" }
local raw, missing = {}, {}
local function fmt(s)
    local out = {}
    for f in s:gsub("%%%%", ""):gmatch("%%[ds]") do out[#out + 1] = f end
    return table.concat(out)
end
-- menu items and choice lists are translated when the menu is built
local MENU = { ["Nenhum endereço cadastrado"] = true }
for _, name in ipairs(FILES) do
    local src = io.open("lib/repouso_" .. name .. ".lua"):read("*a"):gsub('"%s*%.%.%s*"', "")
    for s in src:gmatch('[^%w_]T%(%s*"(.-[^\\])"%s*%)') do
        s = s:gsub('\\"', '"'):gsub("\\n", "\n")
        for _, l in ipairs({ "en", "es" }) do
            I18n.lang = l
            local t = I18n.DICT[l][s]
            if not t or fmt(t) ~= fmt(s) then missing[#missing + 1] = name .. " (" .. l .. "): " .. s end
        end
    end
    -- window text (not a menu item) outside T()
    for kind, body in src:gmatch("(%u%a+):new(%b{})") do
        if kind:find("Dialog") or kind:find("Message") or kind:find("Box") then
            for key, s in body:gmatch('([%a_]+)%s*=%s*"([^"]*)"') do
                if (key == "text" or key == "title" or key == "description" or key:find("_text$") or key == "input_hint")
                    and (s:find(PT) or s:find("^%u%l+")) and s ~= "São Paulo" and not MENU[s] then
                    raw[#raw + 1] = name .. ": " .. s
                end
            end
        end
    end
end
T.eq(table.concat(missing, " | "), "", "tudo o que passa por T() tem inglês e espanhol, com os mesmos números")
T.eq(table.concat(raw, " | "), "", "nenhum texto cru nas janelas")
I18n.lang = "en"
plug:addUrlDialog(); T.ok(last().title == "Calendar address (.ics)" and button(last(), "Add"), "calendário em inglês")
plug:cityDialog(); T.ok(last().title == "City for the weather" and button(last(), "Search"), "cidade em inglês")
T.eq(I18n.list(plug.explainError("Work: HTTP 404", "calendar")), "Work: HTTP 404 → the page no longer exists: check the address", "Testar configuração")
T.eq(I18n.list("2 notas baixadas, 1 enviada"), "2 notes downloaded, 1 sent", "o resumo do cofre")
T.eq(plug.explainError("Work: HTTP 404", "calendar", "show"), "Work: the page no longer exists: check the address", "o erro na tela")
local all = table.concat(plug:testSetup({ get = function() return nil, "HTTP 404" end }), "\n")
    .. "\n" .. table.concat(plug:testLocal(), "\n")
T.ok(not all:find("ã") and not all:find("ç"), "o teste inteiro em inglês: " .. all)
for _, k in ipairs({ "city", "mindwtr" }) do
    local pt = (k == "city" and "escolha a cidade em " or "escolha o servidor em ") .. plug.menuPath(k, true)
    T.ok(I18n.T(pt):find(plug.menuPath(k), 1, true), "o caminho do menu é o mesmo: " .. k)
end
I18n.lang = "pt"

T.suite("7.28: Desfazer por 20 segundos")
local Undo, Queue = require("repouso_undo"), require("repouso_mwqueue")
T.eq(Undo.SECS, 20, "vinte segundos na tela")
T.ok(Queue.HOLD > Undo.SECS, "o envio espera mais que a faixa")
plug:setSetting("mindwtr_queue", nil)
local now, time = os.time(), os.time
os.time = function(t) return t and time(t) or now end -- luacheck: ignore
Queue.push(plug, "complete", "t1", "Regar as plantas", nil, { undo = true })
now = now + 19; T.eq(#Queue.ready(plug), 0, "aos 19 s ainda dá para desfazer")
now = now + 4; T.eq(#Queue.ready(plug), 1, "depois, vai")
-- closed or locked first: it is in the saved queue; on return, it goes
now = now + 1
plug:setSetting("mindwtr_queue", nil); Queue.push(plug, "complete", "t2", "Lavar a louça", nil, { undo = true })
now = now + 5
local Panels, soon = require("repouso_panels"), 0
local real_soon, real_online, real_conf = Panels.sendSoon, Panels.isOnline, plug.mindwtrConfigured
Panels.sendSoon = function() soon = soon + 1 end; Panels.isOnline = function() return true end
plug.mindwtrConfigured = function() return true end
plug:sendLeftover(); T.eq(soon, 0, "acordou aos 5 s: ainda espera")
now = now + 60
local again = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
again.mindwtrConfigured = plug.mindwtrConfigured
T.eq(#Queue.ready(again), 1, "o KOReader reabriu: a mudança continua na fila")
again:sendLeftover(); T.eq(soon, 1, "e vai")
Panels.sendSoon, Panels.isOnline, plug.mindwtrConfigured = real_soon, real_online, real_conf
os.time = time -- luacheck: ignore
plug:setSetting("mindwtr_queue", nil)
Undo.show(plug, "Feita: Regar as plantas", function() end)
package.preload["ui/event"] = package.preload["ui/event"] or function()
    return { new = function(_, name, ev) return { name = name, ev = ev } end }
end
local bar, sent, real_input = Undo.bar, 0, UIManager.handleInputEvent
UIManager.handleInputEvent = function() sent = sent + 1 end
bar:onGesture({ ges = "tap", pos = { x = 5, y = 5 } }); S.runScheduled()
T.ok(bar.done and Undo.bar == nil and sent == 1, "tocar fora fecha a faixa, e o toque segue para o painel")
UIManager.handleInputEvent = real_input

T.suite("7.28: confirmações com botões altos")
local CB, BT = require("ui/widget/confirmbox"), require("ui/widget/buttontable")
local cb_init, own_new = CB.init, rawget(BT, "new")
CB.init = function(box) -- like KOReader's: builds its own table
    box.table = BT:new{ width = 300, buttons = { { { text = box.cancel_text }, { text = box.ok_text } } } }
end
local did
local box = Popup.confirm({ text = "Apagar?", ok_text = "Apagar", ok_callback = function() did = true end })
CB.init = cb_init
T.ok(last() == box and box.text == "Apagar?" and box.cancel_text == "Cancelar", "a mesma pergunta, com Cancelar")
for _, b in ipairs(box.table.buttons[1]) do T.eq(b.height, Popup.touchRow(), "altura do botão " .. b.text) end
T.eq(rawget(BT, "new"), own_new, "a tabela de botões do KOReader volta ao que era")
box.ok_callback(); T.ok(did, "a mesma ação")
CB.init = function() error("quebrou") end
T.ok(not pcall(Popup.confirm, { text = "x" }) and rawget(BT, "new") == own_new, "também se a caixa falhar")
CB.init = cb_init
local p = io.popen("grep -l 'ui/widget/confirmbox' lib/*.lua main.lua")
T.eq(p:read("*a"):gsub("%s+$", ""), "lib/repouso_compat.lua\nlib/repouso_popup.lua", "todas as perguntas passam por ela"); p:close()

T.suite("7.28: aviso no relógio de mesa girado")
local Stand, got = require("repouso_stand"), {}
local in_clock, active = Undo.inClock, Stand.active
Undo.inClock = function(_, _, secs) got[#got + 1] = secs end
Stand.active = { angle = function() return 90 end }
T.eq(Popup.brief("Feita"), "relógio", "girado: o relógio desenha")
Popup.brief(("palavra "):rep(15)); Popup.brief("Feita", 9)
T.eq(got[1], 3, "curto: 3 s"); T.eq(got[2], 12, "120 letras: 12 s para ler"); T.eq(got[3], 9, "o tempo pedido, se maior")
Undo.inClock, Stand.active = in_clock, active

UIManager.close, plug.wizardNext, Log.add, Log.info = real_close, real_next, real_add, real_info
