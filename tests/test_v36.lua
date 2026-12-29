-- 3.6: version notice waits for the window to close (the countdown was removed in 4.0.2).
local T = require("testlib")
local S = require("stubs")
local UI = require("ui/uimanager")

local dir = S.dir .. "/v36"
os.execute("mkdir -p '" .. dir .. "/.cache'")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
plug:setSetting("ics_dir", dir)

T.suite("aviso de versão espera a janela fechar")
local top
UI.getTopmostVisibleWidget = function() return top end
plug.standby_screen = { name = "repouso_screen" }
top = plug.standby_screen
T.ok(not plug:popupOpen(), "só o painel: pode avisar")
top = { name = "popup" }
T.ok(plug:popupOpen(), "resumo da manhã aberto: espera")
top = { covers_fullscreen = true, name = "ReaderUI" }
T.ok(not plug:popupOpen(), "leitor ou biblioteca não contam como janela")
UI.getTopmostVisibleWidget = nil
T.ok(not plug:popupOpen(), "KOReader sem a função: como antes")
plug.standby_screen = nil
os.execute("rm -rf '" .. dir .. "'")
