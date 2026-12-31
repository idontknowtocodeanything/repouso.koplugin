-- 4.8.7: news reading only in the window (with font size) and
-- battery saving on the panel.
local T = require("testlib")
local S = require("stubs")
local UIManager = require("ui/uimanager")
local Main = require("main")
local Panels = require("repouso_panels")
local Popup = require("repouso_popup")

local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()

T.suite("4.8.7: onde cortar um parágrafo")
local bb = Panels._breakBefore
local s1 = "Primeira frase curta. Segunda frase um pouco maior que a outra"
local c1 = bb(s1, 30)
T.eq(s1:sub(c1 - 1, c1 - 1), ".", "prefere o fim de uma frase")
local s2 = "palavras sem ponto nenhum aqui seguidas de mais palavras"
local c2 = bb(s2, 30)
T.ok(s2:sub(c2, c2) == " " and c2 <= 30, "senão, num espaço antes do limite")
local s3 = string.rep("é", 40)
local c3 = bb(s3, 21)
T.ok(s3:byte(c3) ~= nil and not (s3:byte(c3) >= 0x80 and s3:byte(c3) < 0xC0), "sem espaço: não corta um caractere ao meio")

T.suite("4.8.7: letra grande não corta o texto")
local c = { bg = 0xFF, text = 0, muted = 0x55, line = 0x55 }
local para = {}
for i = 1, 120 do para[#para + 1] = "Frase número " .. i .. " da notícia, com algumas palavras." end
local body = table.concat(para, " ")
local w, page_h = Popup.contentWidth(), Popup.fixedBodyHeight()
for fi = 1, #Panels.NEWS_FONTS do
    S.textboxes = {}
    local items = Panels.newsItemContent(w, c, { title = "Título", feed = "Feed", time = os.time() }, os.time(), body, true, fi, page_h)
    local tall, capped, joined = 0, 0, {}
    for i, it in ipairs(items) do
        local h = it:getSize().h
        if h > page_h then tall = tall + 1 end
        if it.height then capped = capped + 1 end
        if i > 3 and it.text then joined[#joined + 1] = it.text end
    end
    T.eq(tall, 0, "letra " .. fi .. ": cada caixa cabe numa página")
    T.eq(capped, 0, "letra " .. fi .. ": nenhuma caixa cortada com …")
    T.eq((table.concat(joined, " "):gsub("%s+", " ")), (body:gsub("%s+", " ")), "letra " .. fi .. ": o texto inteiro, na ordem")
end
local small = Panels.newsItemContent(w, c, { title = "T" }, os.time(), body, true, 1, page_h)
local big = Panels.newsItemContent(w, c, { title = "T" }, os.time(), body, true, #Panels.NEWS_FONTS, page_h)
T.ok(#Popup.paginate(big, page_h, w, true) > #Popup.paginate(small, page_h, w, true), "letra maior: mais páginas")

T.suite("4.8.7: A− e A+ na janela da notícia")
plug:setSetting("news_font", nil)
local it = { title = "Notícia longa", feed = "Feed", group = "G", time = os.time() }
local pop = Panels.showNewsText(plug, it, body, true)
local by = {}
for _, b in ipairs(require("repouso_popup").allActions(pop.buttons)) do by[b.text] = b end -- 7.3: A−/A+ in Mais…
T.ok(by["Letra menor (A−)"] and by["Letra maior (A+)"], "botões A− e A+")
T.ok(not by["Ler artigo"] and not by["Fechar"], "sem abrir fora da janela")
T.ok(by["‹ Notícias"] and by["‹ Anterior"] and by["Próxima ›"], "anterior, lista e próxima")
T.eq(Panels.newsFontIndex(plug), Panels.NEWS_FONT_DEFAULT, "começa na letra média")
local n_before = #pop.pages
pop:goPage(2)
local closed = false
pop.close = function() closed = true end
by["Letra maior (A+)"].callback(pop)
T.eq(plug:getSetting("news_font"), Panels.NEWS_FONT_DEFAULT + 1, "A+ guarda a letra maior")
T.ok(#pop.pages >= n_before, "mais (ou as mesmas) páginas")
T.ok(pop.page >= 2, "continua perto do mesmo ponto do texto")
T.ok(not closed, "a janela continua aberta")
for _ = 1, 10 do by["Letra maior (A+)"].callback(pop) end
T.eq(plug:getSetting("news_font"), #Panels.NEWS_FONTS, "para no maior")
T.eq(by["Letra maior (A+)"].enabled, false, "A+ apagado no maior")
for _ = 1, 10 do by["Letra menor (A−)"].callback(pop) end
T.eq(plug:getSetting("news_font"), 1, "para no menor")
T.eq(by["Letra menor (A−)"].enabled, false, "A− apagado no menor")
T.ok(by["Letra maior (A+)"].enabled, "A+ volta a funcionar")
plug:setSetting("news_font", 99)
T.eq(Panels.newsFontIndex(plug), #Panels.NEWS_FONTS, "valor estranho: fica no limite")
plug:setSetting("news_font", nil)

T.suite("4.8.7: toque no texto vira a página")
local pp = Popup:new{ title = "x", fixed = true, tap_pages = true,
    pages = { Panels.newsItemContent(w, c, it, os.time(), "a", true)[1], Panels.newsItemContent(w, c, it, os.time(), "b", true)[1] } }
pp.frame.dimen = { x = 0, y = 0, w = 540, h = 700 }
pp.body.dimen = { x = 30, y = 80, w = 480, h = 500 }
pp:onTapOutside(nil, { pos = { x = 400, y = 300 } })
T.eq(pp.page, 2, "metade direita: avança")
pp.frame.dimen = { x = 0, y = 0, w = 540, h = 700 } -- the new page is painted again
pp.body.dimen = { x = 30, y = 80, w = 480, h = 500 }
pp:onTapOutside(nil, { pos = { x = 100, y = 300 } })
T.eq(pp.page, 1, "metade esquerda: volta")
pp.frame.dimen = { x = 0, y = 0, w = 540, h = 700 }
pp.body.dimen = { x = 30, y = 80, w = 480, h = 500 }
pp:onTapOutside(nil, { pos = { x = 400, y = 40 } })
T.eq(pp.page, 1, "no título: não vira")
local plain = Popup:new{ title = "x", fixed = true, pages = pp.pages }
plain.frame.dimen = pp.frame.dimen
plain.body.dimen = pp.body.dimen
plain:onTapOutside(nil, { pos = { x = 400, y = 300 } })
T.eq(plain.page, 1, "outras janelas: toque no texto não vira")

T.suite("4.8.7: economia de bateria liga quando deve")
plug:setSetting("battery_saver", "off")
T.eq(plug:batterySaverOn(), false, "desligada")
plug:setSetting("battery_saver", "on")
T.eq(plug:batterySaverOn(), true, "sempre ligada")
plug:setSetting("battery_saver", "auto")
S.battery, S.charging = 50, false
T.eq(plug:batterySaverOn(), false, "automática com bateria boa: desligada")
S.battery = 15
T.eq(plug:batterySaverOn(), true, "automática com pouca bateria: liga")
S.charging = true
T.eq(plug:batterySaverOn(), false, "na tomada: desligada")
S.charging, S.battery = false, 0
T.eq(plug:batterySaverOn(), false, "bateria desconhecida (0 %): não liga")
plug:setSetting("battery_saver_below", 60)
S.battery = 50
T.eq(plug:batterySaverOn(), true, "limite ajustável")
plug:setSetting("battery_saver_below", nil)
S.battery = nil

T.suite("4.8.7: painel com e sem economia (redesenhos, rede, sono)")
local Screen = require("repouso_screen")
local Widget = { getSize = function() return { w = 600, h = 800 } end, free = function() end, paintTo = function() end }
local function runPanel(saver_mode, keep, minutes)
    plug:setSetting("battery_saver", saver_mode)
    plug:setSetting("keep_awake", keep)
    local net, dirty = 0, { full = 0, other = 0 }
    local fake = setmetatable({
        buildView = function() return setmetatable({}, { __index = Widget }) end,
        whenIdle = function() net = net + 1 end,
        isDarkRender = function() return false end,
        diag = {},
    }, { __index = plug })
    local orig = UIManager.setDirty
    UIManager.setDirty = function(_, _, mode) if mode == "full" then dirty.full = dirty.full + 1 else dirty.other = dirty.other + 1 end end
    local scr = Screen:new{ plugin = fake, mode = "standby" }
    scr:onShow()
    local first_wait = scr.next_wait
    local step = scr._step
    local t = 0
    while t < minutes do
        scr:onTick()
        t = t + scr._step
    end
    UIManager.setDirty = orig
    local paused = require("pluginshare").pause_auto_suspend
    scr:onCloseWidget()
    return { renders = scr.counts and scr.counts.renders or 0, full = scr.counts and scr.counts.full or 0, turns = scr.counts and scr.counts.turns or 0,
        net = net, step = step, wait = first_wait, paused = paused, diag = fake.diag }
end
local normal = runPanel("off", "always", 60)
T.eq(normal.step, 1, "normal: relógio a cada minuto")
T.ok(normal.wait > 0 and normal.wait <= 60.2, "normal: espera até a virada do minuto")
T.eq(normal.renders, 60, "normal: 60 montagens por hora")
T.eq(normal.turns, 4, "normal: 4 por hora na conta do KOReader (a cada 15 min)")
T.eq(normal.net, 2, "normal: rede 2x por hora (Wi-Fi já ligado)")
T.eq(normal.paused, true, "normal + sempre acordado: não suspende")
local saver = runPanel("on", "always", 60)
T.eq(saver.step, 5, "economia: relógio de 5 em 5 minutos")
T.ok(saver.wait > 0 and saver.wait <= 300.2, "economia: espera até o próximo múltiplo de 5 min")
T.eq(saver.renders, 12, "economia: 12 montagens por hora (5x menos)")
T.eq(saver.turns, 1, "economia: 1 por hora na conta do KOReader")
T.eq(saver.net, 0, "economia: nada de rede em segundo plano")
T.eq(saver.paused, false, "economia + sempre acordado, fora da tomada: deixa suspender")
T.ok(saver.diag.panel_counts and saver.diag.panel_counts.renders == 12, "contadores no diagnóstico")
S.charging = true
local plugged = runPanel("on", "always", 10)
T.eq(plugged.paused, true, "economia na tomada: sempre acordado continua valendo")
S.charging = false
local diag = plug:diagnosticText()
T.ok(diag:find("Economia de bateria", 1, true), "diagnóstico mostra a economia")
plug:setSetting("battery_saver", nil); plug:setSetting("keep_awake", nil)

T.suite("4.8.7: Wi-Fi ligado só para baixar é desligado depois")
local wifi = { on = true, off_calls = 0 }
package.loaded["ui/network/manager"] = {
    isWifiOn = function() return wifi.on end,
    isConnected = function() return wifi.on end,
    disableWifi = function() wifi.off_calls = wifi.off_calls + 1; wifi.on = false end,
}
plug:setSetting("battery_saver", "on")
T.eq(Main.wifiOn(), true, "lê o estado do Wi-Fi")
local Wifi = require("repouso_wifi")
local NM487 = package.loaded["ui/network/manager"]
NM487.runWhenOnline = function(_, fn) wifi.on = true; fn() end
local function use() wifi.on = false; Wifi.run("teste", function() end) end
use(); S.runScheduled()
T.eq(wifi.off_calls, 1, "desliga depois de baixar")
wifi.on = true
Wifi.run("teste", function() end); S.runScheduled()
T.eq(wifi.off_calls, 1, "você tinha ligado: não mexe")
plug:setSetting("battery_saver", "off")
use()
Main._news_running = true
S.runScheduled()
T.eq(wifi.off_calls, 1, "notícias ainda baixando: espera")
Main._news_running = nil
S.runScheduled()
T.eq(wifi.off_calls, 2, "7.34.2: e desliga também sem a economia")
plug:setSetting("battery_saver", "on")
-- 7.18: another download in progress (connecting Wi-Fi starts the automatic update)
do
    local Bg = require("repouso_bg")
    local calls = wifi.off_calls
    use()
    Bg.running[1] = { name = "cofre do Obsidian" }
    S.runScheduled(); S.runScheduled()
    T.eq(wifi.off_calls, calls, "processo separado baixando: espera")
    Bg.running[1] = nil
    Main._downloads = 1
    S.runScheduled()
    T.eq(wifi.off_calls, calls, "entre duas etapas de outro download: espera")
    Main._downloads = 0
    S.runScheduled()
    T.eq(wifi.off_calls, calls + 1, "acabou: desliga")
    -- the download count returns to zero at all endings
    wifi.on = true
    local real_offline, urls = Main.offline, plug.calendarUrls
    plug.calendarUrls = function() return { "https://exemplo/x.ics" } end
    local ended = 0
    for _, how in ipairs({ "sem Wi-Fi", "bloqueado" }) do
        Main.offline = function() return how == "sem Wi-Fi" end
        Main._suspended = how == "bloqueado" or nil
        plug:download(true, "agenda", false, function() ended = ended + 1 end)
        T.eq(Main._downloads, 0, how .. ": nada em andamento no fim")
    end
    T.eq(ended, 2, "e quem pediu é avisado")
    Main.offline, plug.calendarUrls, Main._suspended = real_offline, urls, nil
    wifi.off_calls, wifi.on = 1, true
end
-- 7.18: the panel "Update" and the notes "Sync" too
do
    local real_dl, real_src, real_ref, NM = plug.download, plug.hasSources, plug.vaultCloudRef, package.loaded["ui/network/manager"]
    plug.download = function(_, _, _, _, cb) if cb then cb() end end
    plug.hasSources = function() return true end
    plug.vaultCloudRef = function() return { name = "x", address = "https://dav.exemplo" } end
    NM.runWhenOnline = function(_, fn) wifi.on = true; fn() end
    for _, name in ipairs({ "refreshAll", "syncVaultNow" }) do
        wifi.on = false
        local before = wifi.off_calls
        plug[name](plug, false); S.runScheduled()
        T.eq(wifi.off_calls, before + 1, name .. ": estava desligado, desliga no fim")
        wifi.on = true
        plug[name](plug, false); S.runScheduled()
        T.eq(wifi.off_calls, before + 1, name .. ": você tinha ligado, não mexe")
    end
    plug.download, plug.hasSources, plug.vaultCloudRef, NM.runWhenOnline = real_dl, real_src, real_ref, nil
    wifi.off_calls = 1
end
-- the news "Update" turns off at the end
wifi.on = false
package.loaded["ui/network/manager"].runWhenOnline = function(_, f) wifi.on = true; f() end
plug.fetchNews = function() return "Notícias: 1 nova.", nil end
local done = false
plug:refreshNewsInteractive(function() done = true end)
S.runScheduled()
T.ok(done and wifi.off_calls == 2, "Atualizar das notícias: baixa e desliga o Wi-Fi que ligou")
plug.fetchNews = nil
plug:setSetting("battery_saver", nil)
package.loaded["ui/network/manager"] = nil
