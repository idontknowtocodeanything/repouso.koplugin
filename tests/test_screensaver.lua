-- Tela de descanso: nosso invólucro fica por cima de outros plugins.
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
T.eq(suspend(), "REPOUSO", "erro nas duas versões: tela de emergência")
T.ok(Dashboard.diag.minimal and Dashboard.diag.last_result:find("emergência", 1, true), "diagnóstico conta a emergência")
local orig_min = V.buildMinimal
V.buildMinimal = function() error("nem a emergência") end
T.eq(suspend(), "OUTRO", "erro total: repassa para os outros")
V.buildMinimal = orig_min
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

T.suite("toque na tela de descanso")
-- a tela de descanso de verdade fecha no toque (ScreenSaverWidget.onTap = onClose)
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

T.suite("bloqueio seguro")
UI.show = function(_, w) if w.widget then table.insert(shown, "REPOUSO") end end
d2:setSetting("safe_screensaver", nil)
os.remove(d2:stepFile())
T.eq(suspend(), "REPOUSO", "bloqueio normal")
local f = io.open(d2:stepFile()); T.eq(f and f:read("*l"), "ok", "etapa final gravada"); if f then f:close() end
S.bb_created, S.bb_freed = 0, 0
local ssw
UI.show = function(_, w) if w.widget then ssw = w; table.insert(shown, "REPOUSO") end end
suspend()
T.eq(S.bb_created, 1, "a tela é desenhada uma vez só, fora da tela")
T.ok(ssw and ssw.widget.bb and ssw.widget.bb.filled == S.Color8(255), "a imagem pronta (com o fundo) vai para a tela")
local painted_to
ssw.widget:paintTo({ blitFrom = function(_, src) painted_to = src end }, 0, 0)
T.ok(painted_to == ssw.widget.bb, "pintar copia a imagem, sem desenhar de novo")
ssw.widget:onCloseWidget()
T.eq(S.bb_freed, 1, "ao desbloquear a memória da imagem é liberada")
ssw.widget:paintTo({ blitFrom = function() error("não devia pintar") end }, 0, 0)
T.ok(Dashboard.diag.timing and Dashboard.diag.timing:find("^%d+ ms %(dados"), "tempo de cada etapa medido")
T.ok(d2:diagnosticText():find("Tempo para mostrar:", 1, true), "tempo aparece no diagnóstico")
-- erro na pintura (não na montagem): versão simples
local V2 = require("repouso_view")
local orig2 = V2.build
V2.build = function(ctx)
    local v = orig2(ctx)
    if ctx.show_covers ~= false then v.paintTo = function() error("pintura quebrada") end end
    return v
end
T.eq(suspend(), "REPOUSO", "erro na pintura: versão simples aparece")
T.ok(tostring(Dashboard.diag.last_error):find("pintura quebrada", 1, true), "erro de pintura registrado")
V2.build = orig2
-- o aparelho reiniciou no meio do bloqueio anterior
local w = io.open(d2:stepFile(), "w"); w:write("exibindo"); w:close()
local seen
V2.build = function(ctx) seen = ctx; return orig2(ctx) end
T.eq(suspend(), "REPOUSO", "depois de reiniciar, ainda mostra a tela")
T.ok(seen and seen.show_icons == false and seen.show_covers == false, "modo seguro: sem ícones e sem capas")
T.eq(d2:getSetting("safe_screensaver"), "exibindo", "modo seguro fica ligado")
suspend()
T.ok(seen.show_icons == false, "e continua nas próximas")
T.ok(d2:diagnosticText():find("Modo seguro", 1, true), "diagnóstico avisa")
d2:setSetting("safe_screensaver", nil)
suspend()
T.ok(seen.show_icons ~= false, "desligado no menu: volta ao normal")
V2.build = orig2
