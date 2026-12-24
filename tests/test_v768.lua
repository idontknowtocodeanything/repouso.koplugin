-- 7.6.8: modo Personalizado (você escolhe as seções de cada tela).
local T = require("testlib")
require("stubs")
local Dashboard = require("main")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }

T.suite("7.6.8: modo Personalizado")
plug:applyMode("agenda")
T.ok(plug:getSetting("custom_lock") == nil, "sem escolha, nada gravado")
-- 7.8: o Personalizado é o Dia com capas, com as seções que você escolher
plug:applyMode("custom")
T.ok(plug:getSetting("custom_lock") == nil, "trocar de modo não grava seções")
T.eq(plug:currentMode("lock"), "full", "modo da tela de descanso: Dia com capas")
T.eq(plug:lockTemplate(), "full", "desenho do Completo")
T.ok(plug:hiddenIn("screensaver", "books") == false, "livros, como no Completo")
local menu = plug:customMenu("lock", "full")
local function find(text) for _, it in ipairs(menu.sub_item_table) do if it.text == text then return it end end end
local books = find("Livros (Lendo agora e próximas)")
T.ok(books and books.checked_func(), "livros marcados no menu")
books.callback()
T.ok(not books.checked_func(), "desmarcados")
T.ok(plug:hiddenIn("screensaver", "books") == true, "livros saem já")
books.callback()
T.ok(books.checked_func(), "marcados")
T.ok(plug:hiddenIn("screensaver", "books") == false, "livros aparecem já")
T.ok(plug:getSetting("show_books") == true, "a opção geral dos livros liga")
local weather = find("Clima"); weather.callback()
T.ok(plug:hiddenIn("screensaver", "weather") == true, "clima sai")
T.ok(find("Cartões de leitura") == nil and find("Personagens do capítulo (X-Ray)") ~= nil, "só as seções desta tela")
local pm = plug:customMenu("panel", "full")
local has_x = false
for _, it in ipairs(pm.sub_item_table) do if it.text == "Personagens do capítulo (X-Ray)" then has_x = true end end
T.ok(not has_x, "o painel não oferece o X-Ray")
local order = menu.sub_item_table[#menu.sub_item_table]
T.eq(order.text_func(), "Primeiro a agenda", "ordem: agenda")
order.callback()
T.eq(plug:getSetting("lock_section_order"), "books", "ordem: livros primeiro")
plug:setSetting("custom_lock", { "quote", "lixo", "quote" })
T.eq(table.concat(Dashboard.loadCustom(function(k) return plug:getSetting(k) end).lock, ","), "quote", "lista limpa (sem repetição nem chave estranha)")
T.ok(type(plug:buildContext("screensaver")) == "table", "monta o contexto")
plug:applyMode("full")
T.ok(plug:hiddenIn("screensaver", "books") == true, "7.8: o Dia com capas segue as seções escolhidas")
T.ok(plug:getSetting("custom_lock") ~= nil, "a escolha fica guardada")
