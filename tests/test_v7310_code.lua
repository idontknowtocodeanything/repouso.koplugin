-- 7.31: wrong-typed settings, the Kindle clock going back and many locks in a row.
local T = require("testlib")
local S = require("stubs")
local Main = require("main")
local Safe = require("repouso_safe")
local lfs = require("lfs")
local dir = TESTDIR .. "/rep"
lfs.mkdir(dir); lfs.mkdir(dir .. "/.cache")
local function open() return Main:new{ ui = { menu = { registerToMainMenu = function() end } } } end
local plug = open()
plug:setSetting("ics_dir", dir)
S.runScheduled()

---------------------------------------------------------------------------
T.suite("7.31: ajuste estragado não fecha o painel nem estraga o bloqueio")
local JUNK = { { "x", 5, true, {}, { title = "a", date = "z" } }, { x = 1, [3] = true, y = {} }, 0, 1.5, "", "\255a", true }
local function walk(items, depth)
    for _, it in ipairs(depth < 4 and type(items) == "table" and items or {}) do
        if it.text_func then assert(type(it.text_func()) == "string", "texto do menu") end
        if it.checked_func then it.checked_func() end
        walk(it.sub_item_table or it.sub_item_table_func and it.sub_item_table_func(), depth + 1)
    end
end
for _, key in ipairs({ "ics_urls", "panel_task_groups_hidden", "holiday_state", "known_calendars", "countdown_list",
    "notes_pinned", "skip_today", "stand_power", "obsidian_note", "mindwtr_url" }) do
    for i, bad in ipairs(JUNK) do
        plug:setSetting(key, bad)
        Main.diag.last_error = nil
        local ok, err = pcall(function()
            local p = open()
            p:buildView("standby"); p:buildView("standby", { page = "week" })
            p:showAsScreensaver({})
            local menu = {}
            p:addToMainMenu(menu)
            walk(menu.repouso.sub_item_table or menu.repouso.sub_item_table_func(), 0)
        end)
        T.eq(ok and tostring(Main.diag.last_error) or err, "nil", key .. " #" .. i)
        plug:setSetting(key, nil)
    end
end
plug:setSetting("ics_urls", { 7, "http://a.exemplo/b.ics", {} })
T.list((plug:calendarUrls()), { "http://a.exemplo/b.ics" }, "o endereço bom continua valendo")

---------------------------------------------------------------------------
T.suite("7.31: a hora do Kindle voltou")
local now = os.time()
local AHEAD = now + 400 * 86400
T.eq(Safe.since(now - 30, now), 30, "no passado: os segundos")
T.ok(Safe.since(now + 5, now) < 60, "acerto de segundos não conta")
T.eq(Safe.since(AHEAD, now), math.huge, "marca no futuro: velhíssima")
T.eq(Safe.since(0 / 0, now), math.huge, "marca que não é número")
plug:setSetting("last_fetch", AHEAD)
plug:setSetting("news_last", AHEAD)
T.ok(plug:staleParts(), "a agenda volta a atualizar")
T.ok(plug:newsStale(now), "as notícias também")
local Weather = require("repouso_weather")
S.write(Weather.cachePath(dir), "x")
lfs.touch(Weather.cachePath(dir), AHEAD, AHEAD)
T.eq(Weather.age(dir), math.huge, "e o clima")
local Http = require("repouso_http")
Http.markDown("timeout", AHEAD); Http.markDown("timeout", AHEAD)
T.ok(Http.isDown(AHEAD + 1) and Http.backoff(AHEAD + 1), "rede ruim: espera")
T.ok(not Http.isDown(now) and not Http.backoff(now), "com a hora de volta, não espera um ano")
Http.markUp(); Http.bad_streak, Http.bad_at = nil, nil
Main._vault_running = AHEAD
T.ok(not Main.vaultBusy(), "o cofre não fica preso")
Main._vault_running = nil
local ran = 0
Main.busy_until = AHEAD
Main.whenIdle(function() ran = ran + 1 end)
T.eq(ran, 1, "o trabalho em segundo plano não espera a hora alcançar")
Main.markBusy(10)
Main.whenIdle(function() ran = ran + 1 end)
T.eq(ran, 1, "ocupado de verdade: espera")
Main.busy_until = 0

---------------------------------------------------------------------------
T.suite("7.31: 300 bloqueios seguidos")
S.runScheduled()
local DV = require("repouso_view")
local real, freed = DV.build, 0
DV.build = function(ctx)
    local v = real(ctx)
    local free = v.free
    v.free = function(...) freed = freed + 1; return free(...) end
    return v
end
local function cycle(n)
    for _ = 1, n do
        Main.busy_until = 0
        plug:onSuspend()
        local ss = {}
        plug:showAsScreensaver(ss)
        ss.screensaver_widget.widget:free()
        plug:onResume()
        Main.busy_until = 0
        S.runScheduled()
        for i = #S.shown, 1, -1 do S.shown[i] = nil end
        for i = #S.icons, 1, -1 do S.icons[i] = nil end
        for i = #S.textboxes, 1, -1 do S.textboxes[i] = nil end
        for i = #S.infos, 1, -1 do S.infos[i] = nil end
        S.last_icon = nil
    end
    jit.flush() -- code compiled by LuaJIT also counts, and changes from one time to another
    collectgarbage(); collectgarbage()
    return collectgarbage("count"), #S.pending()
end
local mem, timers = cycle(700) -- (the log fills up to its limit and stops)
S.bb_created, S.bb_freed, freed = 0, 0, 0
local mem2, timers2 = cycle(300)
T.eq(S.bb_freed, S.bb_created, "nenhuma imagem fica para trás")
T.ok(freed >= 300, "os textos e ícones montados são soltos já no bloqueio")
T.ok(timers2 <= timers, "nenhum temporizador a mais: " .. timers .. " → " .. timers2)
T.ok(mem2 - mem < 100, string.format("memória parada: %.0f → %.0f KB", mem, mem2))
DV.build = real

---------------------------------------------------------------------------
T.suite("7.31: arquivo guardado estragado")
local VI, Vault, Popup = require("repouso_vaultindex"), require("repouso_vault"), require("repouso_popup")
local W = '{"daily":{"time":["2026-12-25"],"temperature_2m_max":7,"weather_code":true,"sunrise":{}},'
    .. '"hourly":{"time":["2026-12-25T10:00"],"temperature_2m":5,"weather_code":false},"current":{"temperature_2m":20}}'
package.loaded["json"] = package.loaded["json"] or require("json_mini")
local okw, w = pcall(Weather.parse, W, now)
T.ok(okw and w and w.current.temp == 20 and #w.daily == 1, "clima: o que serve continua valendo: " .. tostring(not okw and w))
S.write(dir .. "/indice.lua", "return {version=" .. VI.VERSION .. ",fold=1,dir='/x',notes={['a.md']={mtime=1,size=1,"
    .. "links={5,'B',{}},out={true,'B.md'},tags={{}},aliases=7},['B.md']=3}}")
T.ok(VI.load(dir .. "/indice.lua", true), "índice das notas: lê")
T.ok(pcall(VI.backlinks or VI.graph, "a.md"), "e responde")
VI.reset()
T.eq(Popup.updatedText(1e20), nil, "hora absurda: sem o 'atualizado'")

T.suite("7.31: guardado da sincronização estragado: nenhum dos dois textos se perde")
local cofre, man = TESTDIR .. "/c731", TESTDIR .. "/m731.lua"
local KEY = "https://x.test/d|"
local SEEN = '["a.md"]={sig="e0",lmtime=1,lsize=3}'
for i, bad in ipairs({ "", "return {key='" .. KEY .. "',files={[", "return 5", "\0\1\2",
    "return {key='" .. KEY .. "',files={['a.md']=5}}", "return {key='" .. KEY .. "',files={['a.md']={sig={},lmtime='x'}}}",
    "return {key={},gone='x',files={" .. SEEN .. "}}", "return {key='" .. KEY .. "',gone={},files={" .. SEEN .. ",[7]=1}}" }) do
    os.execute("rm -rf '" .. cofre .. "'")
    S.write(cofre .. "/a.md", "texto do Kindle"); S.write(man, bad)
    local srv = { ["a.md"] = "texto do servidor" }
    local dav = { request = function(url, o)
        local rel = url:match("^https://x%.test/d/?(.*)$"):gsub("%%20", " "):gsub("%%28", "("):gsub("%%29", ")")
        if o.method == "PROPFIND" then
            local t = { "<D:response><D:href>/d/</D:href><D:resourcetype><D:collection/></D:resourcetype></D:response>" }
            for r in pairs(srv) do t[#t + 1] = "<D:response><D:href>/d/" .. r
                .. "</D:href><D:resourcetype></D:resourcetype><D:getetag>e1</D:getetag></D:response>" end
            return table.concat(t)
        elseif o.method == "PUT" then srv[rel] = o.body; return "", nil, 201, {}
        elseif (o.method or "GET") == "GET" and srv[rel] then return srv[rel], nil, 200 end
        return nil, "HTTP 404", 404
    end }
    local ok, res = pcall(Vault.sync, { address = "https://x.test/d", folder = "/", dir = cofre, manifest = man }, dav)
    T.ok(ok and res, "sincroniza #" .. i .. ": " .. tostring(res))
    local all = {}
    for f in lfs.dir(cofre) do if f:match("%.md$") then all[#all + 1] = S.read(cofre .. "/" .. f) end end
    table.sort(all)
    T.list(all, { "texto do Kindle", "texto do servidor" }, "ficam os dois #" .. i)
end

---------------------------------------------------------------------------
T.suite("7.31: só leitura, cartão cheio e queda antes de trocar o nome")
local HN, Draft, Rec = require("repouso_handnote"), require("repouso_notedraft"), require("repouso_recipes")
local VN, Store, RSS = require("repouso_vaultnotes"), require("repouso_store"), require("repouso_rss")
local p1 = HN.deserialize("repouso-tinta 1 584 652\n4 1,1 5,5\n")
local p2 = HN.deserialize("repouso-tinta 1 584 652\n4 1,1 5,5\n4 9,9 50,50\n")
local n = TESTDIR .. "/g731"
package.preload["dump"] = package.preload["dump"] or function() return function(t)
    return string.format("{ [\"a\"] = %q }", tostring(t.a)) end end
local st = Store.wrap({ file = n .. "/ajustes.lua", data = { a = "um" }, flush = function() error("não") end })
local WORK = {
    { "nota", n .. "/a.md", function(v) return VN.writeFile(n .. "/a.md", v == 1 and "um" or "dois") end },
    { "anotação", n .. "/b.md", function(v)
        if v == 1 then return VN.writeFile(n .. "/b.md", "um\n") end
        return VN.append(n, "b.md", "dois", now)
    end },
    { "desenho", HN.path(n, "2026-12-25-101010"), function(v) return HN.save(n, "2026-12-25-101010", v == 1 and p1 or p2) end },
    { "rascunho", Draft.path("k731"), function(v) return Draft.save("k731", v == 1 and "um" or "dois") end },
    { "receita", n .. "/r.md", function(v) return Rec.write(n .. "/r.md", v == 1 and "um" or "dois") end },
    { "exclusões do cofre", n .. "/d.lua", function(v) return Vault.queueDelete(n .. "/d.lua", v == 1 and "x.md" or "y.md") end },
    { "nomes trocados", n .. "/t.lua", function(v) return Vault.queueRename(n .. "/t.lua", "a" .. v, "b" .. v) end },
    { "guardado do cofre", n .. "/m.lua", function(v) return Vault.saveManifest(n .. "/m.lua", { files = { ["a" .. v] = {} } }) end },
    { "feeds.txt", n .. "/feeds.txt", function(v) return RSS.addFeed(n, "https://f" .. v .. ".exemplo/a") end },
    { "fila das tarefas (ajustes)", n .. "/ajustes.lua", function(v) st.data.a = v == 1 and "um" or "dois"; return st:flush() end },
}
lfs.mkdir(n)
local ro, rr, rm = io.open, os.rename, os.remove
local FAIL = {
    { "só leitura", function()
        io.open = function(p, m) if m and m:find("[wa]") then return nil, "Read-only" end return ro(p, m) end
        os.rename = function() return nil, "Read-only" end
        os.remove = os.rename
    end },
    { "cartão cheio", function() io.open = function(p, m) return ro(m and m:find("[wa]") and "/dev/full" or p, m) end end },
    { "queda antes de trocar o nome", function() os.rename = function() error("QUEDA", 0) end end },
    { "troca de nome recusada", function() os.rename = function() return nil, "EIO" end end },
}
for _, x in ipairs(WORK) do
    for _, f in ipairs(FAIL) do
        local what = x[1] .. ", " .. f[1]
        rm(x[2])
        T.ok(x[3](1), what .. ": grava a primeira")
        local before = S.read(x[2])
        f[2]()
        local ok, res = pcall(x[3], 2)
        io.open, os.rename, os.remove = ro, rr, rm
        local after = S.read(x[2])
        if x[1] == "anotação" or x[1] == "nota" then -- without the swap, the note writes directly: the new or the old one holds, never nothing
            T.ok(after and (after == before or res and after:find("dois", 1, true)), what .. ": nada se perde")
        else
            T.eq(after, before, what .. ": a de antes continua inteira")
            T.ok(not (ok and res), what .. ": quem chamou fica sabendo")
        end
        T.ok(x[3](2) and S.read(x[2]) ~= before, what .. ": depois grava")
    end
end

---------------------------------------------------------------------------
T.suite("7.31: virada do dia e horário de verão")
local ffi = require("ffi")
ffi.cdef("int setenv(const char *, const char *, int); void tzset(void);")
local function zone(z) ffi.C.setenv("TZ", z, 1); ffi.C.tzset() end
local old_tz = os.getenv("TZ")
local CS, IP, Mi = require("repouso_calendarstore"), require("repouso_icsparser"), require("repouso_mindwtr")
local DV2, Agenda = require("repouso_view"), require("repouso_extras").Agenda
local real_time = os.time
local at_now
os.time = function(t) if t then return real_time(t) end return at_now or real_time() end -- luacheck: ignore
for _, z in ipairs({ { "Europe/Berlin", 2026, 3, 29, 23 }, { "Europe/Berlin", 2026, 10, 25, 25 },
    { "America/New_York", 2026, 3, 8, 23 }, { "America/New_York", 2026, 11, 1, 25 } }) do
    zone(z[1])
    local function at(d, h, m) return os.time{ year = z[2], month = z[3], day = z[4] + d, hour = h, min = m or 0 } end
    local tag = z[1] .. " " .. z[5] .. " h: "
    T.eq((at(1, 0) - at(0, 0)) / 3600, z[5], tag .. "é o dia da troca")
    local function day(d) return os.date("%Y-%m-%d", at(d, 12)) end
    -- tasks: due today at 23:30, tomorrow at 0:30, and all day
    local tasks = { { title = "tarde", status = "waiting", due = day(0) .. "T23:30" },
        { title = "madrugada", status = "waiting", due = day(1) .. "T00:30" }, { title = "hoje", status = "waiting", due = day(0) },
        { title = "começa amanhã", status = "next", start = day(1) }, { title = "começa hoje", status = "next", start = day(0) } }
    for _, h in ipairs({ 0, 12, 23 }) do
        local t = at(0, h, 5)
        local sel = Mi.select(tasks, t)
        local names = {}
        for _, it in ipairs(sel.today) do names[#names + 1] = it.title end
        table.sort(names)
        T.list(names, { "hoje", "tarde" }, tag .. "vencem hoje, às " .. h .. " h")
        T.eq(#sel.next, 1, tag .. "a que começa amanhã espera")
        local up = Mi.upcoming(tasks, t, 7)
        T.eq(#up, 1, tag .. "e está em Por vir")
        T.eq(Mi.dueLabel({ due = at(1, 0, 30), due_has_time = true }, t), os.date("%d/%m", at(1, 12)), tag .. "0h30 é amanhã")
        T.ok(Mi.dueLabel({ due = at(0, 23, 30), due_has_time = true }, t):find("23:30"), tag .. "23h30 é hoje")
    end
    local ev = Mi.dueEvents(tasks, at(0, 9), at(3, 0), at(0, 9))
    for _, e in ipairs(ev) do if e.summary == "hoje" then T.eq(e.finish, at(1, 0), tag .. "o dia todo acaba à meia-noite") end end
    -- agenda: the last appointment of the last day gets in; the next day's does not
    CS._events = IP.parse("BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:a\nDTSTART:20260101T233000\nDTEND:20260101T234500\n"
        .. "RRULE:FREQ=DAILY\nSUMMARY:Noite\nEND:VEVENT\nBEGIN:VEVENT\nUID:b\nDTSTART:20260101T003000\n"
        .. "DTEND:20260101T004500\nRRULE:FREQ=DAILY\nSUMMARY:Madrugada\nEND:VEVENT\nEND:VCALENDAR\n")
    for _, days in ipairs({ 1, 2, 7 }) do
        for back = 0, days - 1 do
            local occ, c = CS._occurrences(days, at(-back, 0, 10)), {}
            for _, o in ipairs(occ) do
                c[o.summary] = (c[o.summary] or 0) + 1
                T.ok(({ ["23:30"] = 1, ["00:30"] = 1 })[os.date("%H:%M", o.start)], tag .. "a hora do relógio não anda")
            end
            T.eq((c.Noite or 0) .. "," .. (c.Madrugada or 0), (days + 1) .. "," .. (days + 1), tag .. days .. " dia(s), " .. back .. " antes")
        end
    end
    local evs = { { summary = "Noite", start = at(0, 23, 30), finish = at(0, 23, 45) },
        { summary = "Madrugada", start = at(1, 0, 30), finish = at(1, 0, 45) } }
    T.ok((DV2.nextEventText(evs, at(0, 22)) or ""):find("Noite"), tag .. "o de hoje à noite aparece")
    T.eq(DV2.nextEventText(evs, at(0, 23, 50)), nil, tag .. "o da madrugada não é de hoje")
    local list = DV2.focusEvents(evs, at(0, 9), 2)
    T.eq(#list .. list[1].summary, "1Noite", tag .. "agenda em destaque: só hoje")
    list = DV2.focusEvents(evs, at(0, 23, 50), 2)
    T.eq(list and list[1].summary, "Madrugada", tag .. "depois, o de amanhã")
    local strip = DV2.weekStrip({ { start = at(-1, 23, 30), finish = at(1, 0, 10) } }, at(-1, 9))
    T.ok(strip[1].has ~= nil and strip[1].has == strip[2].has and strip[2].has == strip[3].has and strip[4].has ~= strip[3].has,
        tag .. "a faixa da semana marca os três dias")
    T.eq(DV2.newsDayLabel(at(0, 10), at(1, 0, 10)), DV2.newsDayLabel(at(-3, 10), at(-2, 10)), tag .. "ontem é ontem")
    for _, h in ipairs({ 0, 23 }) do
        for d = -1, 1 do
            local wd = { daily = {} }
            for k = -2, 3 do wd.daily[#wd.daily + 1] = { date = at(k, 12), tmax = k, tmin = k, sunrise = at(k, 6), sunset = at(k, 18) } end
            T.eq((Weather.sunTimes(wd, at(d, h, 20))), at(d, 6), tag .. "o sol do dia certo")
        end
    end
    -- the reminder counts real seconds, across the change too
    local r = Agenda.reminder({ { summary = "X", start = at(0, 4), finish = at(0, 5) } }, at(0, 4) - 600, 15)
    T.ok((r or ""):find("10 min"), tag .. "faltam 10 min: " .. tostring(r))
end
at_now = nil
os.time = real_time -- luacheck: ignore
zone(old_tz or "UTC")
