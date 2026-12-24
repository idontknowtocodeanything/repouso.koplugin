-- 7.25: menos opções. As que saíram só aparecem para quem as tinha mudado, as
-- notícias têm um prazo só (e ele vale), os cartões juntam os detalhes num
-- ajuste e o resumo da manhã começa desligado para quem instala agora.
local T = require("testlib")
local S = require("stubs")
local Dashboard = require("main")
local I18n = require("repouso_i18n")
local Panels, RSS, UIM = require("repouso_panels"), require("repouso_rss"), require("ui/uimanager")

local plug = Dashboard:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)
S.runScheduled()
I18n.setLanguage("pt")
local st = Dashboard._store()

local function label(it) return it.text or (it.text_func and it.text_func()) or "?" end
local function find(items, start)
    for _, it in ipairs(items or {}) do
        if label(it):sub(1, #start) == start then return it end
        local r = find(it.sub_item_table or (it.sub_item_table_func and it.sub_item_table_func()), start)
        if r then return r end
    end
end

---------------------------------------------------------------------------
T.suite("7.25: linhas que saíram do menu")
T.eq(plug:getSetting("show_lock_time"), false, "de início, desligado")
T.ok(find(plug:menuItems(), "Tempo do bloqueio no canto") == nil, "sem o ajuste: sem a linha")
T.ok(find(plug:menuItems(), "Diagnóstico da tela de descanso") ~= nil, "as vizinhas continuam")
plug:setSetting("show_lock_time", true)
local lock = find(plug:menuItems(), "Tempo do bloqueio no canto")
T.ok(lock and lock.checked_func(), "ligado antes: a linha aparece, marcada")
lock.callback()
T.eq(plug:getSetting("show_lock_time"), false, "e ainda desliga")
T.ok(find(plug:menuItems(), "Tempo do bloqueio no canto") == nil, "desligado: a linha sai")
T.ok(find(plug:menuItems(), "Guardar notícias por") == nil, "o prazo das notícias saiu do menu")
plug:setSetting("news_keep_days", 11)
T.ok(find(plug:menuItems(), "Guardar notícias por") == nil, "também para quem o tinha mudado: está na página")
plug:setSetting("news_keep_days", nil)
local function offers() return find(plug:bookshelfCardItem().sub_item_table, "Quais oferecer") end
T.ok(offers() == nil, "nenhum cartão escondido: sem a lista")
plug:setSetting("bookshelf_cards_off", { news = true })
T.ok(offers() ~= nil, "um escondido: a lista fica")
local news = find(offers().sub_item_table, "Notícias")
T.ok(not news.checked_func(), "com ele desmarcado")
news.callback()
T.eq(plug:getSetting("bookshelf_cards_off"), nil, "marcado de volta: nada gravado")
T.ok(offers() == nil, "e a lista sai")
st:saveSetting("bookshelf_cards_off", "x")
T.ok(offers() == nil, "valor estragado: como nenhum")
st:delSetting("bookshelf_cards_off")

---------------------------------------------------------------------------
T.suite("7.25: um prazo só para as notícias, e ele vale")
local DAY = 86400
local NOW = os.time{ year = 2026, month = 12, day = 20, hour = 12 }
local dir = TESTDIR .. "/noticias25"
os.execute("rm -rf '" .. dir .. "'; mkdir -p '" .. dir .. "/.cache/news'")
-- o feed traz 6 manchetes (0, 1, 2, 5, 10 e 20 dias); outras já saíram dele
local IN, OUT = { 0, 1, 2, 5, 10, 20 }, { 2, 5, 10, 20, 40, 200 }
local function rfc(t) return os.date("!%a, %d %b %Y %H:%M:%S +0000", t) end
local function feed()
    local x = { "<rss><channel>" }
    for _, d in ipairs(IN) do
        x[#x + 1] = "<item><title>No feed " .. d .. "</title><link>https://e.org/n" .. d .. "</link><pubDate>"
            .. rfc(NOW - d * DAY - 60) .. "</pubDate></item>"
    end
    return table.concat(x) .. "</channel></rss>"
end
local HTTP = { get = function() return feed(), nil, 200, {} end }
--- As idades que ficam depois de um download: "0 1 2 / 2" (no feed / fora dele).
local function after(max_age, keep, both)
    if max_age ~= "igual" then
        plug:setSetting("news_max_age", max_age); plug:setSetting("news_keep_days", keep)
    end
    local old = {}
    for _, d in ipairs(OUT) do
        old[#old + 1] = { group = "G", feed = "F", title = "Saiu " .. d, key = "s" .. d, link = "https://e.org/s" .. d,
            time = NOW - d * DAY - 60 }
    end
    local f = io.open(RSS.cachePath(dir), "wb")
    f:write(RSS.serialize({ fetched_at = NOW - 3600, items = old })); f:close()
    os.remove(RSS.validatorsPath(dir)); RSS.invalidate()
    plug:applyNewsKeep()
    RSS.fetch(dir, { { group = "G", title = "F", url = "https://e.org/f" } }, HTTP, NOW)
    if both then RSS.prune(dir, NOW) end
    local a, b = {}, {}
    for _, it in ipairs(RSS.load(dir).items) do
        local n = it.title:match("^No feed (%d+)")
        if n then a[#a + 1] = n else b[#b + 1] = it.title:match("%d+") end
    end
    return table.concat(a, " ") .. " / " .. table.concat(b, " ")
end
T.eq(after(nil, nil), "0 1 2 5 10 / 2", "sem escolha: como antes, 3 dias fora do feed e 14 nele")
T.eq(after(7, nil), "0 1 2 5 / 2 5", "7 dias: os dois")
T.eq(after(14, nil), "0 1 2 5 10 / 2 5 10", "14 dias: os dois")
T.eq(after(30, nil), "0 1 2 5 10 20 / 2 5 10 20", "30 dias valem (antes: 3)")
T.eq(after(0, nil), "0 1 2 5 10 20 / 2 5 10 20 40 200", "nunca apagar vale (antes: 3)")
T.eq(after(0, nil, true), "0 1 2 5 10 20 / 2 5 10 20 40 200", "e a limpeza do dia também não apaga")
T.eq(after(nil, 11), "0 1 2 5 10 / 2 5 10", "\"Guardar por 11 dias\" de antes: igual")
T.eq(after(nil, 30), "0 1 2 5 10 20 / 2 5 10 20", "\"Guardar por 30 dias\" agora vale (antes: 14)")
T.eq(after(nil, 1), "0 1 2 5 10 / ", "\"Guardar por 1 dia\": igual")
T.eq(after(30, 1), "0 1 2 5 10 20 / 2 5 10 20", "com os dois, vale o da página")
plug:setSetting("news_per_feed", 10)
local n = 0
for _ in after(0, nil):gmatch("%d+") do n = n + 1 end
T.eq(n, 10, "nunca apagar: o limite por feed continua")
plug:setSetting("news_per_feed", nil)
local many = {}
for i = 1, 400 do many[i] = { group = "G", feed = "F" .. i, title = "x", time = NOW - i * DAY } end
plug:setSetting("news_max_age", 0); plug:applyNewsKeep()
T.eq(#RSS.cleanup(many, NOW), RSS.MAX_ITEMS, "e o limite total também")
plug:setSetting("news_max_age", nil)
for _, bad in ipairs({ -5, "abc" }) do
    st:saveSetting("news_max_age", bad)
    T.eq(after("igual"), "0 1 2 5 10 / 2", "valor estragado: o padrão")
end
st:delSetting("news_max_age")

local groups = RSS.groups
local function ageRow()
    RSS.groups = function() return { { title = "G", feeds = {} } }, "rss" end
    local rows = Panels.panelSettingsRows(plug, "news")
    RSS.groups = groups
    local clean = {}
    for _, r in ipairs(rows) do if r.group == "news_clean" then clean[#clean + 1] = r end end
    T.eq(#clean, 2, "duas linhas: por feed e o prazo")
    return clean[2]
end
local pruned = 0
local real_prune = plug.pruneNews
plug.pruneNews = function() pruned = pruned + 1 end
local seen = {}
for i = 1, 6 do
    local r = ageRow()
    seen[i] = r.label:match("(%d+)") or "guardar"
    if i == 1 then T.ok(r.desc:find("no feed ficam até 14 dias", 1, true) ~= nil, "a linha diz os 14 dias no feed") end
    if i == 3 then T.ok(r.desc:find("14 dias, e", 1, true) == nil, "escolhido: um prazo só") end
    if i < 6 then r.toggle() end
end
T.eq(table.concat(seen, " "), "3 7 14 30 guardar 3", "a volta toda")
T.eq(pruned, 5, "cada toque já limpa")
T.ok(st:readSetting("news_max_age") == nil and st:readSetting("news_keep_days") == nil, "de volta ao padrão: nada gravado")
plug:setSetting("news_keep_days", 11)
local r11 = ageRow()
T.eq(r11.label, "Apagar notícias com mais de 11 dias", "o prazo de antes aparece")
r11.toggle()
T.eq(plug:getSetting("news_max_age"), 14, "o toque vai ao seguinte")
T.eq(st:readSetting("news_keep_days"), nil, "e o de antes sai")
plug:setSetting("news_max_age", nil); plug:setSetting("news_keep_days", 1)
T.eq(ageRow().label, "Apagar notícias com mais de 1 dia", "no singular")
plug:setSetting("news_keep_days", nil)
plug.pruneNews = real_prune
for _, l in ipairs({ "en", "es" }) do
    I18n.setLanguage(l)
    local r = ageRow()
    T.ok(not r.label:find("Apagar", 1, true) and not r.desc:find("ainda estão", 1, true), l .. ": traduzida")
end
I18n.setLanguage("pt")
os.execute("rm -rf '" .. dir .. "'")

---------------------------------------------------------------------------
T.suite("7.25: ajustes dos cartões")
local D, Cards = require("repouso_cards_data"), require("repouso_cards")
local cfg, writes = {}, 0
local ctx = { config = {
    get = function(_, k, d) if cfg[k] == nil then return d end return cfg[k] end,
    set = function(_, k, v) writes = writes + 1; cfg[k] = v end,
    delete = function(_, k) writes = writes + 1; cfg[k] = nil end,
} }
local dlg
local o_show, o_close = UIM.show, UIM.close
UIM.show = function(_, w) dlg = w end
UIM.close = function() end
local function open(key, stored) cfg = stored or {}; writes = 0; Cards.settings(ctx, D[key].title, D[key].fields) end
local function btn(name)
    for _, b in ipairs(dlg.buttons) do if b[1].text:sub(1, #name + 1) == name .. ":" then return b[1] end end
end
local function val(name) local b = btn(name); return b and b.text:match(":%s+(.*)$") end

--- Todos os valores de um ajuste, tocando até voltar ao primeiro.
local function round(name)
    local out, first = {}, val(name)
    for _ = 1, 12 do
        out[#out + 1] = val(name)
        btn(name).callback()
        if val(name) == first or not val(name) then break end
    end
    return table.concat(out, "|")
end
for key, want in pairs({ agenda = 2, tasks = 4, note = 2, pin = 2 }) do
    open(key)
    local all = round("Ao tocar")
    local _, bars = all:gsub("|", "")
    T.eq(bars + 1, want, key .. ": quantos toques")
    T.ok(not ("|" .. all .. "|"):find("|o painel|", 1, true), key .. ": sem \"o painel\"")
end
for _, key in ipairs({ "weather", "news" }) do
    open(key); T.eq(btn("Ao tocar"), nil, key .. ": com um valor só, sem a linha")
end
for _, key in ipairs({ "today", "dates" }) do
    open(key); T.eq(val("Ao tocar"), "o painel", key .. ": continua abrindo o painel")
end
local went
local real_standby = plug.showStandby
plug.showStandby = function(_, _, page) went = page or "painel" end
for _, key in ipairs({ "agenda", "tasks", "weather", "news", "note", "pin" }) do
    open(key, { tap = "panel" })
    T.eq(val("Ao tocar"), "o painel", key .. ": quem escolheu continua vendo")
    went = nil; D[key].tap(plug, ctx)
    T.eq(went, "painel", key .. ": e o toque abre o painel")
    btn("Ao tocar").callback()
    T.eq(cfg.tap, nil, key .. ": o toque no ajuste volta ao padrão")
    T.ok(val("Ao tocar") ~= "o painel", key .. ": e \"o painel\" sai")
end
plug.showStandby = real_standby

T.suite("7.25: \"Detalhes\" nos cartões Agenda e Notícias")
local ev = { start = NOW + 600, finish = NOW + 4200, summary = "Reunião", location = "Sala 2", calendar = "Trabalho" }
local E = { rows = 4 }
plug.calendarUrls = function() return {}, {} end
plug.filterCalendars = function(_, e) return e end
plug.dropSyncedEvents = function(_, e) return e end
plug.newsConfigured = function() return true end
require("repouso_calendarstore").upcoming = function() return { ev } end
Panels.newsShown = function() return { items = { { title = "Manchete", feed = "Jornal", time = NOW - 7200 } } } end
local function note(key, stored)
    cfg = stored; D.reset()
    return D[key].model(plug, ctx, E, NOW).sections[1].rows[1].note or ""
end
local ends = "até " .. os.date("%H:%M", NOW + 4200)
T.eq(note("agenda", {}), "", "Agenda de início: sem detalhes")
T.eq(note("agenda", { finish = true, calendar = true }), ends .. " · Trabalho", "o que estava ligado continua")
T.eq(note("agenda", { details = true }), ends .. " · Sala 2 · Trabalho", "Detalhes: os três")
T.eq(note("agenda", { details = false, place = true }), "", "o novo vale mais que os de antes")
T.ok(note("news", {}):find("^Jornal · ") ~= nil, "Notícias de início: de onde e há quanto tempo")
T.eq(note("news", { age = false }), "Jornal", "o que estava desligado continua")
T.eq(note("news", { details = false }), "", "Detalhes desligado: nenhum")

local function check(key, stored, shown, next_shown, left)
    open(key, stored)
    T.eq(val("Detalhes"), shown, key .. ": " .. shown)
    T.eq(writes, 0, "abrir não grava")
    btn("Detalhes").callback()
    T.eq(val("Detalhes"), next_shown, key .. ": o toque passa a " .. next_shown)
    T.eq(cfg.details, left, "o ajuste novo")
    T.ok(cfg.finish == nil and cfg.place == nil and cfg.calendar == nil and cfg.feed == nil and cfg.age == nil,
        "os de antes saem")
end
check("agenda", {}, "não", "sim", true)
T.eq(writes, 1, "e só uma gravação")
check("agenda", { finish = true }, "alguns", "sim", true)
check("agenda", { finish = true, place = true, calendar = true }, "sim", "não", nil)
check("agenda", { details = true, finish = true }, "sim", "não", nil)
check("news", {}, "sim", "não", false)
check("news", { feed = false }, "alguns", "sim", nil)
check("news", { feed = false, age = false }, "não", "sim", nil)
for _, old in ipairs({ "A que horas acaba", "O lugar", "O nome do calendário" }) do
    open("agenda"); T.eq(btn(old), nil, "sem a linha " .. old)
end
for l, w in pairs({ en = { "Details", "some" }, es = { "Detalles", "algunos" } }) do
    I18n.setLanguage(l); open("agenda", { place = true }); T.eq(val(w[1]), w[2], l .. ": traduzido")
end
I18n.setLanguage("pt")
UIM.show, UIM.close = o_show, o_close

---------------------------------------------------------------------------
T.suite("7.25: o resumo da manhã")
local function start(data)
    for k in pairs(st.data) do st.data[k] = nil end
    for k, v in pairs(data) do st:saveSetting(k, v) end
    local from = Dashboard.migrateSettings()
    Dashboard._pending_mode = nil
    return from
end
start({})
T.eq(st:readSetting("morning_summary"), nil, "instalação nova: nada gravado")
T.eq(plug:getSetting("morning_summary"), false, "e começa desligado")
start({ safe_checked_version = "7.25" })
T.eq(plug:getSetting("morning_summary"), false, "só a marca da versão: também é nova")
start({ settings_version = 18 })
T.eq(plug:getSetting("morning_summary"), true, "quem já usava, sem mexer: continua ligado")
start({ settings_version = 18, morning_summary = false })
T.eq(plug:getSetting("morning_summary"), false, "quem desligou: desligado")
start({ weather_city = "X" })
T.eq(plug:getSetting("morning_summary"), true, "de antes da 6.0: ligado")
T.eq(st:readSetting("settings_version"), 19, "versão 19")
st:saveSetting("morning_summary", nil); st:delSetting("morning_summary")
T.eq(Dashboard.migrateSettings(), nil, "só uma vez")
T.eq(plug:getSetting("morning_summary"), false, "depois dela, sem valor é desligado")

T.suite("7.25: exportar e importar")
local keys = {}
for _, k in ipairs(Dashboard.exportKeys()) do keys[k] = true end
T.ok(keys.bookshelf_cards_off and keys.news_max_age and keys.news_keep_days and keys.morning_summary, "as chaves vão no arquivo")
plug:setSetting("bookshelf_cards_off", { news = true }); plug:setSetting("news_max_age", 0); plug:setSetting("morning_summary", true)
T.ok(plug:exportSettings(), "exporta")
local f = io.open(plug:exportPath(), "rb"); local text = f:read("*a"); f:close()
for _, k in ipairs({ "bookshelf_cards_off", "news_max_age", "morning_summary" }) do plug:setSetting(k, nil) end
T.ok(plug:importSettings(text), "importa")
T.eq(plug:getSetting("news_max_age"), 0, "o prazo volta (nunca apagar)")
T.ok((plug:getSetting("bookshelf_cards_off") or {}).news, "os cartões escondidos voltam")
T.eq(plug:getSetting("morning_summary"), true, "o resumo volta")
plug:importSettings("return { year_goal = 12 }")
T.eq(plug:getSetting("morning_summary"), true, "arquivo sem a chave: fica o daqui")
os.remove(plug:exportPath())
