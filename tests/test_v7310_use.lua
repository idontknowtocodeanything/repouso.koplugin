-- 7.31: the first steps without a dead end (city, tasks, vault, end of the guided
-- setup), short menu help texts and only with rows that exist.
local T = require("testlib")
local S = require("stubs")
local Dashboard, I18n = require("main"), require("repouso_i18n")
local Weather, Http = require("repouso_weather"), require("repouso_http")
local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
I18n.setLanguage("pt")
local function last() return S.shown[#S.shown] end

T.suite("7.31: a cidade")
local get, asked = Http.get, nil
Http.get = function(u) asked = u; return '{"results":[]}' end
for typed, want in pairs({ ["Vila Nova, SC"] = "Vila Nova", ["Vila Nova/SC"] = "Vila Nova", ["Vila Nova"] = "Vila Nova", [", SC"] = ", SC" }) do
    Weather.geocode(typed)
    T.ok(asked:find("?name=" .. Http.urlEncode(want) .. "&", 1, true) ~= nil, "busca: " .. typed)
end
I18n.setLanguage("en"); Weather.geocode("Vila")
T.ok(asked:find("language=en", 1, true) ~= nil, "os nomes no idioma do Repouso")
I18n.setLanguage("pt")
plug:cityDialog()
last().getInputText = function() return "Vilaa" end
last().buttons[1][2].callback()
T.ok(last().text:find("Nenhuma cidade", 1, true) ~= nil, "não achou")
last().dismiss_callback()
T.eq(last().input, "Vilaa", "a janela volta com o que foi digitado")
Http.get = get

T.suite("7.31: escolheu o servidor, já baixa")
local srv = { name = "Nuvem", address = "https://nuvem.exemplo/dav" }
local all, synced, real_all, real_sync = 0, 0, plug.refreshAll, plug.syncVaultNow
plug.refreshAll = function() all = all + 1 end
plug.syncVaultNow = function() synced = synced + 1 end
plug:useMindwtrCloud(srv, "/m")
T.eq(all, 1, "as tarefas"); T.eq(last().text, "Tarefas ligadas a Nuvem · /m.", "aviso curto")
plug:useVaultCloud(srv, "/Notas")
T.eq(last().ok_text, "Sincronizar agora", "o cofre pergunta"); T.eq(synced, 0, "e espera a resposta")
last().ok_callback(); S.runScheduled()
T.eq(synced, 1, "a primeira cópia, dali mesmo")
plug.refreshAll, plug.syncVaultNow = real_all, real_sync
for _, k in ipairs({ "mindwtr_cloud", "mindwtr_folder", "obsidian_cloud", "obsidian_remote", "obsidian_vault" }) do plug:setSetting(k, nil) end

T.suite("7.31: o fim da configuração guiada")
local opened, real_show = 0, plug.showStandby
plug.showStandby = function() opened = opened + 1 end
local function finish() plug:startWizard(); local b = last().buttons; b = b[#b][1]; b.callback(); return b.text end
T.eq(finish(), "Abrir o painel", "fora do painel"); T.eq(opened, 1, "abre")
plug.standby_screen = {}
T.eq(finish(), "Pronto", "com o painel aberto"); T.eq(opened, 1, "só fecha")
plug.standby_screen, plug.showStandby = nil, real_show

T.suite("7.31: as ajudas do menu")
local function walk(items, top)
    for _, it in ipairs(items or {}) do
        local h = it.help_text
        if h then
            T.ok(select(2, h:gsub("[^\128-\191]", "")) <= 210, "ajuda curta: " .. h:sub(1, 40))
            T.ok(not h:find("Ver agora › Agenda", 1, true) and not h:find("refresh", 1, true), "sem linha que saiu nem jargão")
        end
        local label = it.text or it.text_func()
        T.ok(not label:find("URL", 1, true), "endereço, não URL: " .. label)
        walk(it.sub_item_table or it.sub_item_table_func and it.sub_item_table_func())
    end
end
plug:setSetting("known_calendars", { Trabalho = true }) -- "Calendários na tela" appears
walk(plug:menuItems())
plug:setSetting("known_calendars", nil)

T.suite("7.31: a tela de descanso sem calendário diz onde ligar um")
I18n.setLanguage("en")
local up = require("repouso_calendarstore").hasSources
require("repouso_calendarstore").hasSources = function() return false end
local hint = plug:buildContext("screensaver").calendar_empty_hint
T.ok(hint and hint:find("No calendar yet", 1, true) and hint:find(plug.menuPath("calendar"), 1, true), "curto e no idioma: " .. tostring(hint))
require("repouso_calendarstore").hasSources = up
I18n.setLanguage("pt")

T.suite("7.31: toda ajuda do menu em inglês e espanhol")
local DICT = {}
for _, l in ipairs({ "en", "es" }) do DICT[l] = I18n.DICT[l] end
local function both(h, at)
    for _, l in ipairs({ "en", "es" }) do
        local t = DICT[l][h]
        T.ok(t, "sem tradução (" .. l .. ") " .. at .. ": " .. h)
        if t then T.ok(select(2, t:gsub("[^\128-\191]", "")) <= 215, "curta (" .. l .. "): " .. t) end
    end
end
-- those written in the code, also those that only show with some plugin or setting
local p = io.popen("ls lib/*.lua main.lua")
local n = 0
for file in p:lines() do
    local f = io.open(file, "rb"); local src = f:read("*a"); f:close()
    for at in src:gmatch("help_text%s*=%s*()\"") do
        local expr, pos = {}, at
        while true do
            local a, b = src:find('^"[^"\\]*"', pos)
            if not a then -- with escaped quotes
                local q = pos + 1
                while src:sub(q, q) ~= '"' do q = q + (src:sub(q, q) == "\\" and 2 or 1) end
                a, b = pos, q
            end
            expr[#expr + 1] = src:sub(a, b)
            local _, e = src:find('^%s*%.%.%s*()"', b + 1)
            if not e then break end
            pos = e
        end
        n = n + 1
        both(loadstring("return " .. table.concat(expr, ".."))(), file)
    end
end
p:close()
T.ok(n > 55, "ajudas achadas no código: " .. n)
-- and the composed ones (numbers, values, layouts), with the rare rows in view
local rare = { tap_actions = false, forecast_days = 0, quote_lines = 2, safe_screensaver = "manual",
    show_lock_time = true, known_calendars = { C = true }, never_suggest = { a = true }, pirate_key = "abc", month_week_numbers = true,
    footer_lift = 2, quote_rotate = true, hide_declined = false, battery_saver_below = 30, panel_clock_step = 5,
    news_save_comment = true, mindwtr_url = "https://a.exemplo/c", ics_urls = { "https://a.exemplo/c.ics" } }
local BS = require("repouso_bookshelf")
local present = BS.present
BS.present = function() return true end
local function each(items, fn)
    for _, it in ipairs(items or {}) do
        fn(it)
        each(it.sub_item_table or it.sub_item_table_func and it.sub_item_table_func(), fn)
    end
end
for round = 1, 2 do
    if round == 2 then for k, v in pairs(rare) do plug:setSetting(k, v) end end
    each(plug:menuItems(), function(it) if it.help_text then both(it.help_text, "menu") end end)
end
I18n.setLanguage("en")
local menu, left = {}, 0
plug:addToMainMenu(menu)
each(menu.repouso.sub_item_table, function(it) if it.help_text and DICT.en[it.help_text] and DICT.en[it.help_text] ~= it.help_text then left = left + 1 end end)
T.eq(left, 0, "no menu montado em inglês, nenhuma ajuda ficou em português")
I18n.setLanguage("pt")
for k in pairs(rare) do plug:setSetting(k, nil) end
BS.present = present

T.suite("7.31: Ver diagnóstico")
local bench, logged = 0, 0
plug.lockBenchmarkInteractive = function() bench = bench + 1 end
plug.showLog = function() logged = logged + 1 end
package.loaded["ui/widget/textviewer"] = { new = function(_, o) return o end }
plug:showDiagnostic()
local v = last()
T.ok(v.text:find("Tela de descanso", 1, true) or #v.text > 100, "o texto do diagnóstico")
local names = {}
for _, b in ipairs(v.buttons_table[1]) do names[#names + 1] = b.text; b.callback() end
T.eq(table.concat(names, "|"), "Registro|Medir velocidade|Fechar", "o registro e a velocidade dentro dele")
T.ok(bench == 1 and logged == 1, "e os dois respondem")
plug.lockBenchmarkInteractive, plug.showLog = nil, nil

T.suite("7.31: Nota à mão cabe nos botões da aba Notas")
local V = require("repouso_view")
T.eq(V.actionRow({ { "+ Note", {} }, { "Today's note", {} }, { "Handwritten note", {} }, { "Vault ›", {} } }, 528):getSize().w, 528, "a largura fecha certa")

T.suite("7.31: dias e meses em inglês")
I18n.setLanguage("en")
for caps, want in pairs({ ["MON, DEC 14"] = "Mon, Dec 14", ["AGENDA · SAT, MAY 2"] = "Agenda · Sat, May 2", ["NEXT READS"] = "Next reads", ["SUN, MOON AND HOLIDAYS"] = "Sun, moon and holidays" }) do
    T.eq(V.sentence(caps), want, want)
end
I18n.setLanguage("es"); T.eq(V.sentence("LUN, 14 DIC"), "Lun, 14 dic", "em espanhol, minúsculas")
I18n.setLanguage("pt"); T.eq(V.sentence("SEG, 14 DEZ"), "Seg, 14 dez", "e em português")
