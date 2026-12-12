-- Proteção de tela: nosso invólucro fica por cima de outros plugins.
local T = require("testlib")
local S = require("stubs")
local SS = require("ui/screensaver")
local UI = require("ui/uimanager")

local shown = {}
SS.show = function() table.insert(shown, "ORIGINAL") end
UI.show = function(_, w) if w.widget then table.insert(shown, "REPOUSO") end end
local doc = { file = S.dir .. "/books/x.epub", getPageCount = function() return 200 end }
local Dashboard = require("main")
local d = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end }, document = doc,
    getCurrentPage = function() return 10 end } }

-- outro plugin (ex.: SimpleUI) envolve depois e, com livro aberto, não repassa
local inner = SS.show
SS.show = function(self, ...) if d.ui.document then table.insert(shown, "OUTRO") return end return inner(self, ...) end
local function suspend() shown = {}; SS:show(); return table.concat(shown, ",") end

T.suite("ordem dos invólucros")
T.eq(suspend(), "OUTRO", "antes de reaplicar, o outro plugin ganha")
S.runScheduled() -- nextTick depois que todos os plugins carregaram
T.eq(suspend(), "REPOUSO", "depois de reaplicar, o Repouso aparece")
T.eq(suspend(), "REPOUSO", "e continua nas próximas suspensões")
T.eq(Dashboard.diag.where, "livro aberto", "diagnóstico sabe que havia livro aberto")

T.suite("desligado e erros")
d:setSetting("screensaver_enabled", false); d.ui.document = nil
T.eq(suspend(), "ORIGINAL", "desligado: repassa até a proteção padrão")
d:setSetting("screensaver_enabled", true); d.ui.document = doc
local V = require("repouso_view")
local orig = V.build
V.build = function(ctx) if ctx.current_book then error("falha simulada") end return orig(ctx) end
T.eq(suspend(), "REPOUSO", "erro no Lendo agora: versão simples ainda aparece")
T.ok(tostring(Dashboard.diag.last_error):find("falha simulada", 1, true), "erro registrado")
V.build = function() error("tudo quebrado") end
T.eq(suspend(), "OUTRO", "erro total: repassa para os outros")
V.build = orig
S.settings.screensaver_delay = "gesture"
T.eq(suspend(), "OUTRO", "desbloqueio por gesto: não intercepta")
S.settings.screensaver_delay = nil

T.suite("instância")
d._closed = true; Dashboard.current = nil
T.eq(suspend(), "OUTRO", "nenhuma instância viva: repassa aos outros")
local d2 = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
d2._closed = nil
Dashboard.current = nil
package.loaded["apps/reader/readerui"] = { instance = { repouso = d2 } }
T.eq(suspend(), "REPOUSO", "acha a instância do leitor aberto")
T.ok(d:diagnosticText():find("Interceptação: ativa", 1, true), "diagnóstico")

T.suite("toque na proteção de tela")
-- a proteção de tela de verdade fecha no toque (ScreenSaverWidget.onTap = onClose)
local SSW = require("ui/widget/screensaverwidget")
local closed = 0
SSW.onTap = function() closed = closed + 1; return true end
S.settings.screensaver_delay = nil
Dashboard.current = d2
local widget
UI.show = function(_, w) if w.widget then widget = w end end
SS:show()
T.ok(widget and widget.onTap ~= SSW.onTap, "toque interceptado")
local opened
d2.runAction = function(_, a) opened = a end
local hit
for _, h in ipairs(widget.widget.repouso_hits) do if h.action.week then hit = h end end
hit.hit = { x = 10, y = 300, w = 500, h = 100 }
widget:onTap(nil, { pos = { x = 50, y = 350 } })
T.eq(closed, 1, "a proteção fecha normalmente")
S.runScheduled()
T.ok(opened and opened.week, "e depois abre a agenda")
opened = nil
widget:onTap(nil, { pos = { x = 590, y = 5 } })
S.runScheduled()
T.eq(opened, nil, "toque fora das áreas só desbloqueia")
