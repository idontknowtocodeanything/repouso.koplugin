--[[--
6.2: tela de descanso "Almanaque" e as peças que os outros modelos também
usam: a linha discreta do clima, a estação e a agenda em destaque.
Informação do dia, sem números de produtividade: a data, o clima, o sol, a
estação, o próximo feriado, os compromissos e um grifo.
Carregado por repouso_view.lua: require("repouso_view_almanac")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local logger = P.logger
local mark = P.mark
local startOfDay = P.startOfDay

local function text(t, f, color, max_w, bold)
    return TextWidget:new{ text = t, face = f, fgcolor = color or C.TEXT, max_width = max_w, bold = bold }
end

local function deg(v)
    v = tonumber(v)
    if not v then return "—" end
    return string.format("%d°", math.floor(v + 0.5))
end

---------------------------------------------------------------------------
-- 6.6: estação do ano (no lugar da fase da lua, que saiu). Datas aproximadas dos
-- equinócios e solstícios (o dia certo varia um dia de ano para ano, o que
-- basta para uma linha de almanaque). Hemisfério pela cidade do clima.
---------------------------------------------------------------------------
local SEASON_STARTS = { { 3, 20 }, { 6, 21 }, { 9, 22 }, { 12, 21 } }
local SEASONS_SOUTH = { "Outono", "Inverno", "Primavera", "Verão" }
local SEASONS_NORTH = { "Primavera", "Verão", "Outono", "Inverno" }

--- { name, next_name, next_days } para `now`; `south` = hemisfério sul.
function DashboardView.seasonInfo(now, south)
    now = now or os.time()
    local t = os.date("*t", now)
    local today = os.time{ year = t.year, month = t.month, day = t.day, hour = 12 }
    local names = south and SEASONS_SOUTH or SEASONS_NORTH
    -- a estação de hoje: a última que começou (antes de 20/3: a de dezembro)
    local cur, nxt = 4, 1
    for i, d in ipairs(SEASON_STARTS) do
        local start = os.time{ year = t.year, month = d[1], day = d[2], hour = 12 }
        if today >= start then cur, nxt = i, i % 4 + 1 end
    end
    local d = SEASON_STARTS[nxt]
    local start = os.time{ year = t.year, month = d[1], day = d[2], hour = 12 }
    if start <= today then start = os.time{ year = t.year + 1, month = d[1], day = d[2], hour = 12 } end
    local days = math.floor((start - today) / 86400 + 0.5)
    local cs = SEASON_STARTS[cur]
    local began = os.time{ year = t.year, month = cs[1], day = cs[2], hour = 12 }
    return { name = names[cur], next_name = names[nxt], next_days = days, first_day = began == today }
end

--- "Primavera · verão em 7 dias" / "Começa o verão" / "Primavera · verão amanhã".
function DashboardView.seasonText(now, south)
    local s = DashboardView.seasonInfo(now, south)
    if s.first_day then return string.format(T("Começa: %s"), T(s.name):lower()) end
    local nxt = T(s.next_name):lower()
    if s.next_days == 1 then return T(s.name) .. " · " .. string.format(T("%s amanhã"), nxt) end
    return T(s.name) .. " · " .. string.format(T("%s em %d dias"), nxt, s.next_days)
end

--- "nasce 5:12 · se põe 19:45 · 14 h 33 min de sol" (da previsão em cache).
function DashboardView.sunText(weather, now)
    if type(weather) ~= "table" then return nil end
    local okw, Weather = pcall(require, "repouso_weather")
    if not okw then return nil end
    local ok, rise, set = pcall(Weather.sunTimes, weather, now)
    if not (ok and rise and set and set > rise) then return nil end
    local mins = math.floor((set - rise) / 60)
    return string.format(T("nasce %s · se põe %s · %d h %02d min de sol"),
        os.date("%H:%M", rise), os.date("%H:%M", set), math.floor(mins / 60), mins % 60)
end

---------------------------------------------------------------------------
-- 7.0.6: a ficha muda com a hora. O sol diz o que vem a seguir (nascer,
-- pôr, ou o de amanhã); a lua volta à noite e nas luas cheia e nova; o
-- feriado e a estação sobem quando estão perto. Só contas: nada de disco.
---------------------------------------------------------------------------
local function inTime(secs)
    local m = math.max(1, math.floor(secs / 60 + 0.5))
    if m < 60 then return string.format(T("em %d min"), m) end
    return string.format(T("em %d h %02d"), math.floor(m / 60), m % 60)
end

--- O sol agora: { text, phase = "before"|"day"|"after" }, ou nil sem previsão.
function DashboardView.sunNow(weather, now)
    if type(weather) ~= "table" then return nil end
    local okw, Weather = pcall(require, "repouso_weather")
    if not okw then return nil end
    now = now or os.time()
    local ok, rise, set = pcall(Weather.sunTimes, weather, now)
    if not (ok and rise and set and set > rise) then return nil end
    local mins = math.floor((set - rise) / 60)
    local len = string.format(T("%d h %02d min de sol"), math.floor(mins / 60), mins % 60)
    -- os dias crescem ou encurtam? (com a previsão de amanhã)
    local okt, rise2, set2 = pcall(Weather.sunTimes, weather, now + 86400)
    local trend
    if okt and rise2 and set2 and set2 > rise2 then
        local d = math.floor((set2 - rise2) / 60) - mins
        if d > 0 then trend = string.format(T("dias crescendo (+%d min)"), d)
        elseif d < 0 then trend = string.format(T("dias encurtando (%d min)"), d) end
    end
    if now < rise then
        return { phase = "before", soon = rise - now <= 2 * 3600,
            text = string.format(T("nasce às %s, %s"), os.date("%H:%M", rise), inTime(rise - now)) .. " · " .. len }
    elseif now < set then
        return { phase = "day", soon = set - now <= 2 * 3600,
            text = string.format(T("se põe às %s, %s"), os.date("%H:%M", set), inTime(set - now))
                .. " · " .. (trend or len) }
    end
    local t = string.format(T("se pôs às %s"), os.date("%H:%M", set))
    if okt and rise2 then t = t .. " · " .. string.format(T("amanhã nasce às %s"), os.date("%H:%M", rise2)) end
    return { phase = "after", text = t }
end

-- a lua: idade desde uma lua nova conhecida (6/1/2000 18:14 UTC)
local SYNODIC = 29.530588853
local NEW_MOON_2000 = 947182440
local MOON_NAMES = { "Lua nova", "Lua crescente", "Quarto crescente", "Crescente gibosa",
    "Lua cheia", "Minguante gibosa", "Quarto minguante", "Lua minguante" }

--- { name, age (dias), full_in, new_in (dias até a próxima cheia e nova), event = "cheia"|"nova"|nil }
function DashboardView.moonInfo(now)
    now = now or os.time()
    local age = ((now - NEW_MOON_2000) / 86400) % SYNODIC
    local idx = math.floor((age / SYNODIC) * 8 + 0.5) % 8 + 1
    local half = SYNODIC / 2
    local full_in = (half - age) % SYNODIC
    local new_in = (SYNODIC - age) % SYNODIC
    local event
    if math.abs(age - half) < 0.75 then event = "cheia"
    elseif age < 0.75 or SYNODIC - age < 0.75 then event = "nova" end
    return { name = MOON_NAMES[idx], age = age, full_in = full_in, new_in = new_in, event = event }
end

--- "Lua crescente · cheia em 4 dias", "Lua cheia hoje", "Lua nova amanhã".
function DashboardView.moonText(now)
    local m = DashboardView.moonInfo(now)
    if m.event == "cheia" then return T("Lua cheia hoje") end
    if m.event == "nova" then return T("Lua nova hoje") end
    local which, days = "cheia", m.full_in
    if m.new_in < m.full_in then which, days = "nova", m.new_in end
    local n = math.floor(days + 0.5)
    local nxt = which == "cheia" and T("cheia") or T("nova")
    if n <= 1 then return T(m.name) .. " · " .. string.format(T("%s amanhã"), nxt) end
    return T(m.name) .. " · " .. string.format(T("%s em %d dias"), nxt, n)
end

--- As linhas da ficha (sem o clima), da mais à menos importante agora:
--- { { label, value, score }, ... }. `a` = ctx.almanac.
function DashboardView.almanacFacts(ctx, a)
    a = a or ctx.almanac or {}
    local now = ctx.now or os.time()
    local hour = tonumber(os.date("%H", now)) or 12
    local rows = {}
    local sun = a.sun and DashboardView.sunNow(ctx.weather, now) or nil
    local night
    if sun then night = sun.phase ~= "day" else night = hour >= 18 or hour < 6 end
    if sun then
        rows[#rows + 1] = { T("SOL"), sun.text, sun.soon and 70 or (sun.phase == "day" and 30 or 20) }
    end
    if a.moon then
        local m = DashboardView.moonInfo(now)
        rows[#rows + 1] = { T("LUA"), DashboardView.moonText(now), m.event and 80 or (night and 45 or 8) }
    end
    if a.season then
        local si = DashboardView.seasonInfo(now, a.south)
        rows[#rows + 1] = { T("ESTAÇÃO"), DashboardView.seasonText(now, a.south),
            si.first_day and 95 or (si.next_days <= 7 and 40 or 5) }
    end
    if a.holiday then
        local ht = DashboardView.holidayText(a.holiday)
        local d = tonumber(a.holiday.days) or 99
        if ht then rows[#rows + 1] = { T("FERIADO"), ht, d <= 0 and 100 or d == 1 and 90 or d <= 7 and 50 or 10 } end
    end
    -- a mais importante primeiro (empate: a ordem de sempre)
    for i, r in ipairs(rows) do r[4] = i end
    table.sort(rows, function(x, y)
        if x[3] ~= y[3] then return x[3] > y[3] end
        return x[4] < y[4]
    end)
    return rows
end

--- "Natal · daqui a 11 dias (25/12)", "Hoje: Natal", "Amanhã: Natal".
function DashboardView.holidayText(h)
    if type(h) ~= "table" or not h.name then return nil end
    local d = tonumber(h.days) or 0
    if d <= 0 then return string.format(T("Hoje: %s"), h.name) end
    if d == 1 then return string.format(T("Amanhã: %s"), h.name) end
    -- 7.0.6: na mesma semana, o dia da semana
    if d < 7 and h.start then
        local wd = DashboardView.weekdayName and DashboardView.weekdayName(h.start)
        if wd then return string.format(T("%s · %s, em %d dias"), h.name, wd, d) end
    end
    return string.format(T("%s · daqui a %d dias (%s)"), h.name, d, os.date("%d/%m", h.start))
end

---------------------------------------------------------------------------
-- Clima numa linha (Leitura, Capa, Mínima e Grifo; e o rodapé da capa cheia)
---------------------------------------------------------------------------

--- Partes do clima de agora: { temp = "24°", desc, minmax = "27° / 19°", code, night }.
function DashboardView.weatherParts(ctx, long)
    local w = ctx.weather
    if type(w) ~= "table" or type(w.current) ~= "table" or not tonumber(w.current.temp) then return nil end
    local okw, Weather = pcall(require, "repouso_weather")
    if not okw then return nil end
    local cur = w.current
    local parts = { temp = deg(cur.temp), code = cur.code }
    local okd, desc = pcall(Weather.describe, cur.code, not long)
    if okd and desc and desc ~= "" and desc ~= "—" then parts.desc = desc end
    local okn, night = pcall(Weather.isNight, w, ctx.now)
    parts.night = okn and night or false
    local today = startOfDay(ctx.now)
    for _, d in ipairs(w.daily or {}) do
        if d.date and startOfDay(d.date) == today and tonumber(d.tmax) and tonumber(d.tmin) then
            parts.minmax = deg(d.tmax) .. " / " .. deg(d.tmin)
            break
        end
    end
    return parts
end

--- "24° Nublado · 27° / 19°" (nil sem previsão). `long`: a descrição inteira.
function DashboardView.weatherText(ctx, long)
    local p = DashboardView.weatherParts(ctx, long)
    if not p then return nil end
    local t = p.temp .. (p.desc and (" " .. p.desc) or "")
    if p.minmax then t = t .. " · " .. p.minmax end
    return t
end

--- Linha discreta do clima: ícone pequeno e o texto em cinza. `center`:
--- centralizada na largura (Mínima, Grifo, Capa); senão à esquerda.
function DashboardView.weatherLine(ctx, width, center)
    local p = DashboardView.weatherParts(ctx)
    if not p then return nil end
    local f = face(C.FACE_REGULAR, fsize(0.026, 9))
    local t = p.temp .. (p.desc and (" " .. p.desc) or "") .. (p.minmax and (" · " .. p.minmax) or "")
    local row = HorizontalGroup:new{ align = "center" }
    local okw, Weather = pcall(require, "repouso_weather")
    local icon = okw and DashboardView.icon(Weather.icon(p.code, p.night), math.floor(f.size * 1.5)) or nil
    local icon_w = 0
    if icon then
        table.insert(row, icon)
        table.insert(row, HorizontalSpan:new{ width = Size.span.horizontal_default })
        icon_w = icon:getSize().w + Size.span.horizontal_default
    end
    table.insert(row, text(t, f, C.MUTED, math.max(20, width - icon_w)))
    local h = row:getSize().h
    local box = center and CenterContainer:new{ dimen = Geom:new{ w = width, h = h }, row }
        or LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, row }
    return hitbox(box, { weather = true })
end

---------------------------------------------------------------------------
-- Agenda em destaque: os próximos compromissos em letra grande
---------------------------------------------------------------------------

--- Os próximos compromissos (até `n`): os de hoje que ainda não acabaram
--- (dia todo primeiro); sem nenhum, os de amanhã. Feriados ficam de fora
--- (o Almanaque tem a linha deles). Devolve (lista, "HOJE"|"AMANHÃ") ou nil.
function DashboardView.focusEvents(events, now, n)
    n = n or 2
    local sod = startOfDay(now)
    local function pick(from, to, only_future)
        local all_day, timed = {}, {}
        for _, ev in ipairs(events or {}) do
            if ev.start and not ev.is_holiday and ev.start < to then
                local finish = ev.finish or ev.start
                if ev.all_day then
                    if ev.start <= from + 43200 and finish > from then all_day[#all_day + 1] = ev end
                elseif ev.start >= from and (not only_future or finish > now) then
                    timed[#timed + 1] = ev
                end
            end
        end
        local out = {}
        for _, ev in ipairs(timed) do if #out < n then out[#out + 1] = ev end end
        -- compromisso com hora vem antes; o de dia todo completa
        for _, ev in ipairs(all_day) do if #out < n then out[#out + 1] = ev end end
        return out
    end
    local today = pick(sod, sod + 86400, true)
    if #today > 0 then return today, T("HOJE") end
    local tomorrow = pick(sod + 86400, sod + 2 * 86400, false)
    if #tomorrow > 0 then return tomorrow, T("AMANHÃ") end
    return nil
end

--- Bloco da agenda em destaque. `big`: letra grande (a opção "Agenda em
--- destaque"); senão, a letra comum e até 3 linhas. `center`: Mínima.
function DashboardView.agendaFocus(ctx, width, big, center, max_h)
    local list, label = DashboardView.focusEvents(ctx.events, ctx.now, big and 2 or 3)
    local lf = face(C.FACE_BOLD, fsize(0.021, 8))
    local tf = face(C.FACE_BOLD, fsize(big and 0.044 or 0.030, big and 14 or 10))
    local sf = face(C.FACE_REGULAR, fsize(big and 0.040 or 0.030, big and 13 or 10))
    local group = VerticalGroup:new{ align = center and "center" or "left" }
    -- a altura é somada à parte: o grupo só é medido depois de pronto
    local used = 0
    local function add(w)
        local h = w:getSize().h
        used = used + h
        if center then
            table.insert(group, CenterContainer:new{ dimen = Geom:new{ w = width, h = h }, w })
        else
            table.insert(group, w)
        end
    end
    local function space(h)
        used = used + h
        table.insert(group, VerticalSpan:new{ width = h })
    end
    if not list then
        add(text(T("Agenda livre hoje"), face(C.FACE_REGULAR, fsize(0.028, 9)), C.MUTED, width))
        return group
    end
    add(DashboardView.bands ~= false and DashboardView.capsLabel(label, width)
        or DashboardView.trackedText(label, lf, C.SUBTLE, width))
    space(Size.span.vertical_default)
    for i, ev in ipairs(list) do
        local when = ev.all_day and T("Dia todo") or os.date("%H:%M", ev.start)
        local summary = ev.summary or ""
        local w
        if big then
            -- hora em cima, o título embaixo (até 2 linhas): lê de longe
            local box = VerticalGroup:new{ align = center and "center" or "left",
                text(when, tf, C.TEXT, width, true) }
            local lh = math.floor((1 + 0.3) * sf.size + 0.5)
            table.insert(box, TextBoxWidget:new{ text = summary, face = sf, width = width, fgcolor = C.TEXT,
                alignment = center and "center" or "left", height = lh * 2, height_overflow_show_ellipsis = true })
            -- a caixa de 2 linhas fica com a altura de 1 se o título couber
            local okl, nl = pcall(function() return box[2]:getAllLineCount() end)
            if okl and nl == 1 then
                box[2]:free()
                box[2] = TextBoxWidget:new{ text = summary, face = sf, width = width, fgcolor = C.TEXT,
                    alignment = center and "center" or "left", height = lh }
            end
            w = box
        else
            local tw = text(when, tf, C.TEXT, math.floor(width * 0.3), true)
            local gap = Size.span.horizontal_default * 2
            w = HorizontalGroup:new{ align = "center", tw, HorizontalSpan:new{ width = gap },
                text(summary, sf, C.TEXT, math.max(20, width - tw:getSize().w - gap)) }
        end
        if max_h and used + w:getSize().h > max_h and i > 1 then
            w:free()
            break
        end
        add(w)
        if i < #list then space(Size.span.vertical_large) end
    end
    return mark("agenda_focus", hitbox(group, { week = true }), label)
end

---------------------------------------------------------------------------
-- 7.0.5: manchetes das notícias (RSS), como num jornal: o rótulo, e cada
-- manchete em até 2 linhas com o feed e a hora embaixo, em letra pequena.
---------------------------------------------------------------------------
function DashboardView.almanacNews(ctx, width, max_h)
    local list = ctx.news_headlines
    if type(list) ~= "table" or #list == 0 then return nil end
    local lf = face(C.FACE_BOLD, fsize(0.020, 8))
    local tf = face(C.FACE_REGULAR, fsize(0.027, 9))
    local mf = face(C.FACE_REGULAR, fsize(0.020, 7))
    local group = VerticalGroup:new{ align = "left" }
    local label = DashboardView.trackedText(T("MANCHETES"), lf, C.SUBTLE, width)
    local used = label:getSize().h + Size.span.vertical_default
    table.insert(group, label)
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    local lh = math.floor((1 + 0.3) * tf.size + 0.5)
    local n = 0
    for i, h in ipairs(list) do
        local box = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ text = h.title, face = tf, width = width, fgcolor = C.TEXT, alignment = "left",
                height = lh * 2, height_overflow_show_ellipsis = true } }
        -- a caixa de 2 linhas fica com a altura de 1 se a manchete couber
        local okl, nl = pcall(function() return box[1]:getAllLineCount() end)
        if okl and nl == 1 then
            box[1]:free()
            box[1] = TextBoxWidget:new{
                text = h.title,
                face = tf,
                width = width,
                fgcolor = C.TEXT,
                alignment = "left",
                height = lh,
            }
        end
        local when = h.time and require("repouso_rss").ago(h.time, ctx.now) or nil
        local meta = (h.feed or "") .. ((h.feed and when) and " · " or "") .. (when or "")
        if meta ~= "" then table.insert(box, text(meta, mf, C.SUBTLE, width)) end
        local gap = i > 1 and Size.span.vertical_large or 0
        local bh = box:getSize().h
        if max_h and used + gap + bh > max_h then box:free(); break end
        if gap > 0 then table.insert(group, VerticalSpan:new{ width = gap }) end
        table.insert(group, hitbox(box, h.item and { news_item = h.item } or { news = true }))
        used = used + gap + bh
        n = n + 1
    end
    if n == 0 then group:free(); return nil end
    return mark("news", group, list[1].title)
end

---------------------------------------------------------------------------
-- O modelo Almanaque
---------------------------------------------------------------------------

--- Uma linha da ficha: o rótulo pequeno à esquerda e o valor ao lado.
local function factRow(label, value, width, label_w, vf)
    local lf = face(C.FACE_BOLD, fsize(0.020, 8))
    local lw = DashboardView.trackedText(label, lf, C.SUBTLE, label_w)
    local vw = TextBoxWidget:new{
        text = value,
        face = vf,
        width = width - label_w,
        fgcolor = C.TEXT,
        alignment = "left",
    }
    local h = math.max(lw:getSize().h, vw:getSize().h)
    return HorizontalGroup:new{ align = "center",
        LeftContainer:new{ dimen = Geom:new{ w = label_w, h = h }, lw },
        vw }
end

local function rule(width)
    return LineWidget:new{ dimen = Geom:new{ w = width, h = Size.line.thin }, background = C.LINE }
end

--- 6.3: os próximos dias numa linha: "sáb 28°/20° · dom 25°/19° · seg 26°/19°".
function DashboardView.forecastText(ctx, n)
    local w = ctx.weather
    if type(w) ~= "table" or type(w.daily) ~= "table" then return nil end
    local I18n = P.I18n
    local names = (I18n and I18n.lang ~= "pt" and I18n.names) and I18n.names("WEEKDAYS_SHORT") or P.WD_PT
    local today = startOfDay(ctx.now)
    local out = {}
    for _, d in ipairs(w.daily) do
        if d.date and startOfDay(d.date) > today and tonumber(d.tmax) and tonumber(d.tmin) and #out < (n or 3) then
            local wd = names and names[tonumber(os.date("%w", d.date)) + 1] or os.date("%a", d.date)
            out[#out + 1] = wd .. " " .. deg(d.tmax) .. "/" .. deg(d.tmin)
        end
    end
    return #out > 0 and table.concat(out, " · ") or nil
end

--- A data (o dia da semana grande, o resto com o ano, a hora do bloqueio)
--- e, à direita, a capa pequena do livro em leitura com a barra de progresso.
local function almanacHeader(ctx, width, with_cover)
    local now = ctx.now
    local wd = DashboardView.formatLongDate(now)
    local comma = wd:find(",")
    local day_name = comma and wd:sub(1, comma - 1) or wd
    local rest = string.format(T("%s de %s"), comma and wd:sub(comma + 2) or "", os.date("%Y", now))
    local book = with_cover and ctx.show_covers ~= false and ctx.current_book or nil
    local df = face(C.FACE_BOLD, fsize(0.070, 20))
    local rf = face(C.FACE_REGULAR, fsize(0.036, 12))
    local lf = face(C.FACE_REGULAR, fsize(0.026, 9))
    -- a capa tem a altura do bloco da data (dia, data e hora) e um pouco mais
    local head_h = math.floor(df.size * 1.35) + math.floor(rf.size * 1.4) + math.floor(lf.size * 1.5)
    local cover_h = book and math.floor(head_h * 1.15) or 0
    local cover_w = math.floor(cover_h * 2 / 3)
    local gap = book and Size.span.horizontal_default * 4 or 0
    local tw = width - cover_w - gap
    local head = VerticalGroup:new{ align = "left", text(day_name, df, C.TEXT, tw) }
    table.insert(head, text(rest, rf, C.MUTED, tw))
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    if is_clock then
        table.insert(head, text(locked, face(C.FACE_BOLD, fsize(0.050, 16)), C.TEXT, tw))
    elseif locked then
        table.insert(head, text(locked, DashboardView.metaFace(), C.MUTED, tw))
    end
    if not book then return hitbox(head, { month = true }) end
    local col = VerticalGroup:new{
        align = "center",
        repouso_cover_h = cover_h,
        P.coverWidget(book, cover_w, cover_h, ctx),
    }
    if book.percent and DashboardView.progressPill then
        local okb, bar =
            pcall(DashboardView.progressPill, book.percent, cover_w, math.max(4, math.floor(lf.size * 0.3)))
        if okb and bar then
            table.insert(col, VerticalSpan:new{ width = Size.span.vertical_default })
            table.insert(col, bar)
        end
    end
    local h = math.max(head:getSize().h, col:getSize().h)
    return HorizontalGroup:new{ align = "top",
        hitbox(LeftContainer:new{ dimen = Geom:new{ w = tw, h = h }, head }, { month = true }),
        HorizontalSpan:new{ width = gap },
        hitbox(col, { open = book.file, current = true }),
    }
end

--[[ Almanaque. Os blocos entram por ordem de importância enquanto couberem
     (a ficha do dia, a agenda, os personagens do capítulo, o grifo); a sobra
     é repartida entre os espaços dos blocos (até o dobro), e o resto fica
     embaixo, para a barra de cima não sair do lugar. ]]
local function buildAlmanacTemplate(ctx, width, height)
    local a = ctx.almanac or {}
    local now = ctx.now
    local gap = Size.span.vertical_large * 2
    local sep = gap * 2 + Size.line.thin -- espaço, filete, espaço
    -- a barra de cima sem a meta e a sequência (o Almanaque é informação)
    local top = DashboardView.lockBar(ctx, width)
    local head = almanacHeader(ctx, width, a.cover)
    local used = top:getSize().h + gap + head:getSize().h
    local blocks = {}
    local function room() return height - used - sep end
    local function push(w)
        if not w then return end
        blocks[#blocks + 1] = w
        used = used + sep + w:getSize().h
    end

    -- a ficha do dia
    local vf = face(C.FACE_REGULAR, fsize(0.030, 10))
    local label_w = math.floor(width * 0.24)
    local rows = {}
    if a.weather then
        local wt = DashboardView.weatherText(ctx, true)
        if wt then
            local okr, rain = pcall(function() return require("repouso_weather").rainText(ctx.weather, now) end)
            if okr and rain and rain ~= "" then wt = wt .. " · " .. rain end
            rows[#rows + 1] = { T("CLIMA"), wt, { weather = true } }
            local okf, ft = pcall(DashboardView.forecastText, ctx, 3)
            if okf and ft then rows[#rows + 1] = { T("PREVISÃO"), ft, { weather = true } } end
        end
    end
    -- 7.0.6: sol, lua, estação e feriado na ordem do que importa agora
    local okfa, fact_rows = pcall(DashboardView.almanacFacts, ctx, a)
    if okfa then
        for _, r in ipairs(fact_rows) do rows[#rows + 1] = { r[1], r[2] } end
    else
        logger.warn("Repouso: almanaque, ficha:", fact_rows)
    end
    if #rows > 0 then
        local facts = VerticalGroup:new{ align = "left" }
        local fh = 0
        for i, r in ipairs(rows) do
            local okf, fw = pcall(factRow, r[1], r[2], width, label_w, vf)
            if okf and fw then
                local rg = i > 1 and Size.span.vertical_large or 0
                -- letra grande: as linhas que não cabem ficam de fora
                if fh + rg + fw:getSize().h > room() then fw:free(); break end
                if rg > 0 then table.insert(facts, VerticalSpan:new{ width = rg }) end
                table.insert(facts, r[3] and hitbox(fw, r[3]) or fw)
                fh = fh + rg + fw:getSize().h
            elseif not okf then
                logger.warn("Repouso: almanaque, linha:", fw)
            end
        end
        if fh > 0 then push(facts) end
    end

    -- a agenda (a lista "O que aparece na tela de descanso" decide)
    if a.agenda and ctx.show_agenda and room() > 60 then
        local oka, aw = pcall(DashboardView.agendaFocus, ctx, width, ctx.agenda_focus, false, room())
        if oka and aw and aw:getSize().h <= room() then push(aw)
        elseif not oka then logger.warn("Repouso: almanaque, agenda:", aw) end
    end

    -- 7.0.5: as manchetes das notícias (opção do Almanaque)
    if ctx.news_headlines and room() > 60 then
        local okn, nw = pcall(DashboardView.almanacNews, ctx, width, room())
        if okn and nw and nw:getSize().h <= room() then push(nw)
        elseif not okn then logger.warn("Repouso: almanaque, manchetes:", nw) end
    end

    -- os personagens do capítulo (X-Ray), com o livro aberto
    -- (6.6: sem livro aberto, as próximas leituras no mesmo lugar)
    if DashboardView.sideList and DashboardView.sideList(ctx) and room() > 60 and DashboardView.readingPeople then
        local okp, pw = pcall(DashboardView.readingPeople, ctx, width, room())
        if okp and pw and pw:getSize().h <= room() then push(pw)
        elseif not okp then logger.warn("Repouso: almanaque, personagens:", pw) end
    end

    -- o grifo
    if a.quote ~= false and ctx.quote and room() > 80 then
        local okq, qw = pcall(DashboardView._buildQuote, ctx, width, room())
        if okq and qw and qw:getSize().h <= room() then push(qw) end
    end

    -- a sobra: até o dobro do espaço em volta de cada filete; o resto embaixo
    local left = math.max(0, height - used)
    local extra = #blocks > 0 and math.min(gap, math.floor(left / (#blocks * 2))) or 0
    local group = VerticalGroup:new{ align = "left", top, VerticalSpan:new{ width = gap }, head }
    for _, w in ipairs(blocks) do
        table.insert(group, VerticalSpan:new{ width = gap + extra })
        table.insert(group, rule(width))
        table.insert(group, VerticalSpan:new{ width = gap + extra })
        table.insert(group, w)
    end
    local rest = left - extra * 2 * #blocks
    if rest > 0 then table.insert(group, VerticalSpan:new{ width = rest }) end
    return group
end

DashboardView._buildAlmanacTemplate = buildAlmanacTemplate

end
