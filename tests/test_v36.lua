-- 3.6: contagem regressiva pelo menu (data nas rodinhas) e a partir de um evento.
local T = require("testlib")
local S = require("stubs")
local Extras = require("repouso_extras")
local Countdown = Extras.Countdown
local UI = require("ui/uimanager")

local dir = S.dir .. "/v36"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)
plug:setSetting("countdowns", nil)
local y = os.date("*t").year + 1

T.suite("formato da contagem")
T.eq(Countdown.format({ day = 5, month = 3, year = 2027, name = "Prova" }), "05/03/2027 Prova", "com o ano")
T.eq(Countdown.format({ day = 15, month = 3, name = "Aniversário" }), "15/03 Aniversário", "todo ano")
local back = Countdown.parse(Countdown.format({ day = 5, month = 3, year = 2027, name = "Prova" }))[1]
T.ok(back.day == 5 and back.month == 3 and back.year == 2027 and back.name == "Prova", "ida e volta")

T.suite("criar e apagar pelo menu")
T.ok(plug:addCountdown(20, 1, y, "Viagem"), "cria")
T.ok(plug:addCountdown(15, 3, nil, "Aniversário"), "todo ano")
T.eq(#plug:countdownItems(), 2, "duas")
T.ok(plug:addCountdown(20, 1, y, "Viagem"), "repetida: não duplica")
T.eq(#plug:countdownItems(), 2, "continuam duas")
T.eq(select(2, plug:addCountdown(20, 1, y, "  ")), "falta o nome", "sem nome")
T.eq(select(2, plug:addCountdown(31, 2, y, "X")), "data inválida", "31 de fevereiro")
T.eq(select(2, plug:addCountdown(1, 1, 2020, "X")), "essa data já passou", "no passado")
T.ok(plug:addCountdown(20, 2, y, "Linha\nquebrada"), "nome numa linha só")
T.eq(plug:countdownItems()[3].name, "Linha quebrada", "quebra de linha vira espaço")
local menu = plug:countdownMenu()
T.eq(menu[1].text, "Nova contagem…", "primeiro item: nova")
T.ok(menu[2].text:find("Viagem · faltam", 1, true), "cada contagem no menu")
T.ok(menu[3].text:find("todo ano", 1, true), "as de todo ano marcadas")
T.ok(plug:removeCountdown(1), "apaga")
T.eq(plug:countdownItems()[1].name, "Aniversário", "a primeira saiu")
T.ok(not plug:removeCountdown(9), "índice que não existe")

T.suite("apagar pelo menu pede confirmação e atualiza a lista")
local shown = {}
local orig_show = UI.show
UI.show = function(_, w) table.insert(shown, w) end
local tm = { item_table = plug:countdownMenu(), updateItems = function(self) self.updated = true end }
local n_before = #tm.item_table
tm.item_table[2].callback(tm)
local box = shown[#shown]
T.ok(box and box.ok_callback and box.text:find("Aniversário", 1, true), "pergunta antes de apagar")
box.ok_callback()
T.ok(tm.updated and #tm.item_table == n_before - 1, "a lista do menu atualiza na hora")

T.suite("nova contagem: data e depois nome")
shown = {}
plug:newCountdown(tm)
local dtw = shown[#shown]
T.ok(dtw and dtw.callback and dtw.is_date, "abre o seletor de data")
dtw.callback({ year = y, month = 6, day = 10 })
local dlg = shown[#shown]
T.ok(dlg and dlg.title:find("10/06/" .. y, 1, true), "pede o nome com a data no título")
dlg.input = "Férias"
local save, yearly
for _, row in ipairs(dlg.buttons) do for _, b in ipairs(row) do
    if b.text == "Salvar" then save = b.callback elseif b.text == "Todo ano" then yearly = b.callback end
end end
save()
local last = plug:countdownItems()[#plug:countdownItems()]
T.ok(last.name == "Férias" and last.year == y and last.month == 6, "salva com o ano")
plug:newCountdown(tm)
shown[#shown].callback({ year = y, month = 7, day = 4 })
dlg = shown[#shown]; dlg.input = "Festa"
for _, row in ipairs(dlg.buttons) do for _, b in ipairs(row) do if b.text == "Todo ano" then yearly = b.callback end end end
yearly()
last = plug:countdownItems()[#plug:countdownItems()]
T.ok(last.name == "Festa" and last.year == nil, "\"Todo ano\": sem o ano")
shown[#shown] = nil
plug:newCountdown(tm)
shown[#shown].callback({})
T.ok(tostring(S.infos[#S.infos]):find("ler a data", 1, true), "data ilegível: avisa")

T.suite("contar os dias a partir de um evento")
plug:setSetting("countdowns", nil)
local start = os.time() + 10 * 86400
S.infos = {}
T.ok(plug:countdownFromEvent({ summary = "Congresso", start = start }), "cria")
T.eq(plug:countdownItems()[1].name, "Congresso", "com o nome do evento")
T.ok(tostring(S.infos[#S.infos]):find("Congresso · faltam", 1, true), "confirma com quantos dias faltam")
local P = require("repouso_panels")
local popup = P.showEvent(plug, { summary = "Congresso", start = start, finish = start + 3600 })
local has
for _, b in ipairs(popup.buttons) do if b.text == "Contar os dias" then has = true end end
T.ok(has, "botão na janela do evento")
popup = P.showEvent(plug, { summary = "Agora", start = os.time(), finish = os.time() + 3600 })
has = false
for _, b in ipairs(popup.buttons) do if b.text == "Contar os dias" then has = true end end
T.ok(not has, "evento de hoje: sem o botão")
UI.show = orig_show
plug:setSetting("countdowns", nil)

T.suite("aviso de versão espera a janela fechar")
local top
UI.getTopmostVisibleWidget = function() return top end
plug.standby_screen = { name = "repouso_screen" }
top = plug.standby_screen
T.ok(not plug:popupOpen(), "só a tela de descanso: pode avisar")
top = { name = "popup" }
T.ok(plug:popupOpen(), "resumo da manhã aberto: espera")
top = { covers_fullscreen = true, name = "ReaderUI" }
T.ok(not plug:popupOpen(), "leitor ou biblioteca não contam como janela")
UI.getTopmostVisibleWidget = nil
T.ok(not plug:popupOpen(), "KOReader sem a função: como antes")
plug.standby_screen = nil
os.execute("rm -rf '" .. dir .. "'")
