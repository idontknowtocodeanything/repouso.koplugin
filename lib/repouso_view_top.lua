--[[--
Top bar, clock with goals and the clock + weather block (6.1: moved out of repouso_view.lua).
Loaded by repouso_view.lua: require("repouso_view_top")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Device = P.Device
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Screen = P.Screen
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local function tophit(widget, action)
    local box = hitbox(widget, action)
    if box ~= widget then box.to_top = true end
    return box
end
local logger = P.logger
local mark = P.mark
---------------------------------------------------------------------------
-- Top bar (in the style of SimpleUI's top bar)
---------------------------------------------------------------------------
--[==[ 7.3 (Q5): empty state with a button: the text says what is missing and the button
     (52 px target, border of the other loose buttons) opens the right dialog ({ setup = "calendar" |
     "city" | "mindwtr" | "tasknotes" | "vault" }, repouso_actions.lua). On the sleep
     screen a tap unlocks: text only. ]==]
function DashboardView.emptyState(ctx, txt, buttons, width, f)
    local g = VerticalGroup:new{
        align = "left",
        TextBoxWidget:new{ text = txt, face = f, width = width, fgcolor = C.SUBTLE },
    }
    if ctx.mode == "screensaver" then return g end
    local bf = face(C.FACE_BOLD, fsize(0.026, 9))
    local h = require("repouso_style").touchMin()
    local pad = math.floor(bf.size * 1.2)
    local bb, gap = 2, require("repouso_style").px(12) -- 7.26
    for _, b in ipairs(buttons or {}) do
        g[#g + 1] = VerticalSpan:new{ width = gap }
        local tw = TextWidget:new{ text = b[1], face = bf, fgcolor = C.TEXT, max_width = width - 2 * pad - 2 * bb }
        g[#g + 1] = hitbox(
            FrameContainer:new{
                bordersize = bb,
                radius = Size.radius.window,
                color = C.TEXT,
                background = C.BG,
                padding = 0,
                margin = 0,
                CenterContainer:new{
                    dimen = Geom:new{ w = math.min(width - 2 * bb, tw:getSize().w + 2 * pad), h = h - 2 * bb },
                    tw,
                },
            },
            type(b[2]) == "table" and b[2] or { setup = b[2] }
        )
    end
    return g
end

--- 7.9.2: the actions at the top of a page (Tasks, Notes, News): bordered
--- buttons, of the same size and touch target. `acts` = { { text, action }, ... }.
function DashboardView.actionRow(acts, width)
    local f, bb = face(C.FACE_BOLD, fsize(0.026, 9)), Size.border.button or Size.border.thin * 2
    local gap, h = Size.span.horizontal_default, require("repouso_style").touchMin()
    if #acts > 3 then gap = Size.span.horizontal_small or 4 end
    local cell = math.floor((width - gap * (#acts - 1)) / #acts)
    -- 7.18: if a text does not fit comfortably in the equal cell, the width follows the text
    local texts, sum, widest = {}, 0, 0
    for i, a in ipairs(acts) do
        texts[i] = TextWidget:new{ text = a[1], face = f, fgcolor = C.TEXT }
        local w = texts[i]:getSize().w
        sum, widest = sum + w, math.max(widest, w)
    end
    local extra = math.floor((width - gap * (#acts - 1) - sum) / #acts)
    local by_text = widest > cell - 16 and extra >= 10
    local row, left = HorizontalGroup:new{ align = "center" }, width
    for i, a in ipairs(acts) do
        local cw = by_text and texts[i]:getSize().w + extra or cell
        if i == #acts and i > 1 then cw = left end
        left = left - cw - gap
        if not by_text then
            texts[i]:free()
            texts[i] = TextWidget:new{ text = a[1], face = f, fgcolor = C.TEXT, max_width = cw - 8 }
        end
        row[#row + 1] = hitbox(
            FrameContainer:new{
                bordersize = bb,
                color = C.TEXT,
                radius = Size.radius.window,
                padding = 0,
                margin = 0,
                background = C.BG,
                CenterContainer:new{
                    dimen = Geom:new{ w = cw - 2 * bb, h = h - 2 * bb },
                    texts[i],
                },
            },
            a[2]
        )
        if i < #acts then row[#row + 1] = HorizontalSpan:new{ width = gap } end
    end
    return row, h
end

-- 7.18: the actions on the title line (without data, the buttons of the empty page)
DashboardView.PAGE_ACTIONS = {
    tasks = function(ctx) return ctx.task_list and { { T("+ Tarefa"), { new_task = true } } } end,
    news = function(ctx) return #(ctx.news_items or {}) > 0 and
        { { T("Jornal do dia"), { news_digest = true } }, { T("Atualizar"), { news_refresh = true } } } end,
}

--- 7.18: the page title with the actions on the right, on the same line. The height
--- is that of the title with the two spacings (54 px or more). nil if it does not fit the width.
function DashboardView.titleRow(title, acts, width)
    local f, bb = face(C.FACE_BOLD, fsize(0.026, 9)), Size.border.button or Size.border.thin * 2
    local gap, pad = Size.span.horizontal_default, Size.padding.large or 10
    -- the frame is lower than the touch area (54 px), so as not to touch the top bar
    local th = require("repouso_style").px(54)
    local h = math.max(th, title:getSize().h + Size.span.vertical_large * 2)
    local bh = math.min(th, math.floor(f.size * 2.4))
    local row = HorizontalGroup:new{ align = "center" }
    for i, a in ipairs(acts) do
        local t = TextWidget:new{ text = a[1], face = f, fgcolor = C.TEXT }
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        local w = t:getSize().w + 2 * pad
        row[#row + 1] = hitbox(CenterContainer:new{ dimen = Geom:new{ w = w + 2 * bb, h = th },
            FrameContainer:new{ bordersize = bb, color = C.TEXT, radius = Size.radius.window, padding = 0, margin = 0,
                background = C.BG, CenterContainer:new{ dimen = Geom:new{ w = w, h = bh - 2 * bb }, t } } }, a[2])
    end
    if title:getSize().w + gap * 2 + row:getSize().w > width then row:free(); return nil end
    return OverlapGroup:new{ dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{ dimen = Geom:new{ w = width, h = h }, title },
        RightContainer:new{ dimen = Geom:new{ w = width, h = h }, row } }
end

local function buildTopBar(ctx, width)
    local small = face(C.FACE_REGULAR, fsize(0.025, 8))
    -- 7.3: bold notice with a 3 px rule on the left, at the bottom of the
    -- screen (a black band left ghosting on e-ink)
    local function ruleBar(txt, ratio)
        local h = small.size * 2
        local bf = face(C.FACE_BOLD, fsize(ratio or 0.025, 8))
        local Style = require("repouso_style")
        local rule_w = math.max(2, Style.px(Style.RULE))
        local gap = Size.padding.default
        local tw = width - rule_w - gap
        return FrameContainer:new{
            bordersize = 0, margin = 0, padding = 0, background = C.BG,
            HorizontalGroup:new{ align = "center",
                LineWidget:new{ dimen = Geom:new{ w = rule_w, h = h }, background = C.TEXT },
                HorizontalSpan:new{ width = gap },
                LeftContainer:new{ dimen = Geom:new{ w = tw, h = h },
                    TextWidget:new{ text = txt, face = bf, fgcolor = C.TEXT, bold = true, max_width = tw } },
            },
        }
    end
    -- locked with under 10%: the warning is the last thing seen before sleeping
    if ctx.mode == "screensaver" then
        local okp, powerd = pcall(function() return Device:getPowerDevice() end)
        local okc, cap = pcall(function() return powerd:getCapacity() end)
        local okg, charging = pcall(function() return powerd:isCharging() end)
        if okp and okc and tonumber(cap) and cap < 10 and not (okg and charging) then
            return ruleBar(string.format(T("Bateria %d%% · carregue o Kindle"), cap))
        end
    end
    -- reminder: an event starts in a few minutes (panel)
    if ctx.reminder then
        local bar = ruleBar(ctx.reminder, 0.024) -- 7.3: no black band
        return mark("reminder", hitbox(bar, { week = true }), ctx.reminder)
    end
    local battery_text, battery_low = nil, false
    if ctx.show_battery then
        local ok, powerd = pcall(function() return Device:getPowerDevice() end)
        if ok and powerd then
            local ok2, cap = pcall(powerd.getCapacity, powerd)
            local ok3, charging = pcall(powerd.isCharging, powerd)
            if ok2 and cap then
                if ok3 and charging then
                    battery_text = string.format(T("Carregando %d%%"), cap)
                elseif cap < 15 then
                    -- low battery: prominent warning, to charge before sleeping
                    battery_text = string.format(T("Bateria %d%% · carregue"), cap)
                    battery_low = true
                else
                    battery_text = string.format(T("Bateria %d%%"), cap)
                end
                if ctx.battery_days and not (ok3 and charging) then
                    battery_text = battery_text
                        .. string.format(
                            " · ~%d %s",
                            ctx.battery_days,
                            ctx.battery_days == 1 and T("dia") or T("dias")
                        )
                end
            end
        end
    end
    -- reading statistics (KOReader's Statistics plugin)
    local stat_parts = {}
    local st = ctx.stats
    if
        st
        and not ctx.reading_cards
        and ((st.today_secs or 0) > 0 or (st.streak or 0) >= 2 or (ctx.daily_goal_min or 0) > 0)
    then
        local Stats = require("repouso_extras").Stats
        local goal = Stats.goalLeft(st.today_secs, ctx.daily_goal_min)
        if goal then
            table.insert(stat_parts, goal)
        elseif (st.today_secs or 0) > 0 then
            table.insert(stat_parts, T("lido hoje ") .. Stats.formatDuration(st.today_secs))
        end
        if (st.streak or 0) >= 2 then table.insert(stat_parts, string.format(T("%d dias seguidos"), st.streak)) end
    end
    -- stale data (no Wi-Fi for hours) shows in place of the default text
    -- new plugin version: in bold, a tap opens the update notice
    -- 7.3: without the layout name and without "Toque para sair" (it was not true):
    -- stale data, new version, slow lock or "atualizado 21:10"; otherwise,
    -- empty (or the lock time, with the footer off)
    local right_text = ctx.stale_text or ctx.update_text or ctx.lock_text
    if not right_text then
        if ctx.mode == "screensaver" then
            right_text = DashboardView.lockedTopText(ctx) or ""
        else
            right_text = ctx.fresh_text or ""
        end
    end
    -- the whole text, unabbreviated; if it does not fit, the streak goes first
    -- 7.3: with the right side empty, the left side may use the full width
    local left_max = math.floor(width * (right_text == "" and 0.95 or 0.70))
    local left_text = ""
    -- 7.3: "Modo viagem" is a state of the device: it sits on
    -- the left, right after the battery ("Bateria 82% · Modo viagem")
    local state_text = ctx.travel_mode and T("Modo viagem") or nil
    local lead = battery_text
    if state_text then lead = lead and (lead .. " · " .. state_text) or state_text end
    local min_keep = lead and 0 or math.min(1, #stat_parts)
    for keep = #stat_parts, min_keep, -1 do
        local parts = { lead }
        for i = 1, keep do parts[#parts + 1] = stat_parts[i] end
        left_text = table.concat(parts, " · ")
        if keep == min_keep then break end
        local probe = TextWidget:new{ text = left_text, face = small, bold = battery_low }
        local fits = probe:getSize().w <= left_max
        probe:free()
        if fits then break end
    end
    local right_update = not ctx.stale_text and ctx.update_text ~= nil
    -- slow lock: in bold, draws attention (a tap opens the diagnostics)
    local right_lock = not ctx.stale_text and not right_update and ctx.lock_text ~= nil
    -- in the panel, "atualizado 21:10" (or stale data): a tap updates everything
    local right_refresh = ctx.mode ~= "screensaver" and not right_update and not right_lock
        and (right_text == ctx.stale_text or right_text == ctx.fresh_text) and right_text ~= nil
    local lock_bold = right_lock and ctx.lock_slow
    local h = small.size * 2
    return OverlapGroup:new{
        dimen = Geom:new{ w = width, h = h },
        LeftContainer:new{
            dimen = Geom:new{ w = width, h = h },
            (function()
                local color = battery_low and C.TEXT or C.MUTED
                local function area(txt, max_w, action, b)
                    local tw = TextWidget:new{ text = txt, face = small, fgcolor = color, bold = b, max_width = max_w }
                    return tophit(CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw }, action)
                end
                -- 6.0.2: each part opens its window: the battery opens the battery
                -- window; the statistics, the week's reading
                if not battery_text then
                    if #stat_parts == 0 or left_text == lead then
                        return TextWidget:new{ text = left_text, face = small, fgcolor = color, max_width = left_max }
                    end
                    return area(left_text, left_max, { reading = true })
                end
                local bat = area(battery_text, left_max, { battery = true }, battery_low)
                local rest = left_text:sub(#battery_text + 1)
                local room = left_max - bat:getSize().w
                if rest == "" or room < 20 then return bat end
                -- 7.3: state only (without statistics): text without tap
                if left_text == lead then
                    return HorizontalGroup:new{ align = "center", bat,
                        TextWidget:new{ text = rest, face = small, fgcolor = color, max_width = room } }
                end
                return HorizontalGroup:new{ align = "center", bat, area(rest, room, { reading = true }) }
            end)(),
        },
        RightContainer:new{
            dimen = Geom:new{ w = width, h = h },
            (function()
                local strong = right_update or lock_bold
                local tw = TextWidget:new{ text = right_text,
                    face = strong and face(C.FACE_BOLD, fsize(0.025, 8)) or small,
                    fgcolor = (ctx.stale_text or strong) and C.TEXT or C.MUTED,
                    bold = strong or nil, max_width = math.floor(width * 0.30) }
                if right_update then
                    return tophit(
                        CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw },
                        { update = true }
                    )
                end
                if right_lock then
                    return tophit(
                        CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw },
                        { diagnostic = true }
                    )
                end
                if right_refresh then
                    return tophit(
                        CenterContainer:new{ dimen = Geom:new{ w = tw:getSize().w, h = h }, tw },
                        { refresh = true }
                    )
                end
                return tw
            end)(),
        },
    }
end

--- Small text with a progress bar below (weekly and yearly goals).
local function goalBar(group, Container, width, txt, frac, action)
    local wf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local lbl = TextWidget:new{ text = txt, face = wf, fgcolor = C.MUTED, max_width = width }
    local bar_w = math.floor(math.min(width, math.max(lbl:getSize().w, width * 0.6)))
    local bar_h = math.max(3, Screen:scaleBySize(4))
    frac = math.max(0, math.min(1, tonumber(frac) or 0))
    local done = math.floor(bar_w * frac + 0.5)
    local bar = HorizontalGroup:new{ align = "center" }
    if done > 0 then
        table.insert(bar, LineWidget:new{ dimen = Geom:new{ w = done, h = bar_h }, background = C.TEXT })
    end
    if bar_w - done > 0 then
        table.insert(
            bar,
            LineWidget:new{ dimen = Geom:new{ w = bar_w - done, h = bar_h }, background = C.LINE }
        )
    end
    local block = VerticalGroup:new{
        align = "left",
        Container:new{ dimen = Geom:new{ w = width, h = lbl:getSize().h }, lbl },
        Container:new{ dimen = Geom:new{ w = width, h = bar_h + Size.padding.small }, bar },
    }
    table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
    table.insert(group, action and hitbox(block, action) or block)
end

---------------------------------------------------------------------------
-- 24h clock + date
---------------------------------------------------------------------------
local function buildClock(ctx, width, scales, align, date_ratio)
    local now = ctx.now
    scales = scales or { small = 0.15, medium = 0.19, large = 0.23 }
    align = align or "center"
    -- locked, the Kindle sleeps and the time stands still: "bloqueado às", no clock or the usual clock
    local lock_style = ctx.mode == "screensaver" and ctx.locked_clock or "clock"
    if lock_style ~= "lock" and lock_style ~= "none" then lock_style = "clock" end
    local Container = align == "left" and LeftContainer or CenterContainer
    local group = VerticalGroup:new{ align = align }
    if lock_style ~= "clock" then
        -- the date becomes the title; with "lock", the lock time goes on a discreet line
        local dface = face(C.FACE_BOLD, fsize((date_ratio or 0.036) * 1.6, 12))
        local dtext = DashboardView.formatLongDate(now)
        -- if it does not fit on one line, breaks after the comma ("sexta-feira," / "11 de dezembro")
        local probe = TextWidget:new{ text = dtext, face = dface }
        if probe:getSize().w > width then dtext = dtext:gsub(", ", ",\n", 1) end
        probe:free()
        local date = TextBoxWidget:new{
            text = dtext,
            face = dface,
            width = width, fgcolor = C.TEXT, alignment = align == "left" and "left" or "center",
        }
        table.insert(
            group,
            Container:new{ dimen = Geom:new{ w = width, h = date:getSize().h }, hitbox(date, { month = true }) }
        )
        -- 7.3: the lock time goes in the footer (or in the top bar, with the
        -- footer off): a single place in all layouts
    else
        local size = fsize(scales[ctx.clock_size] or scales.medium, 30)
        local clock_face = ctx.clock_bold and C.FACE_BOLD or C.FACE_REGULAR
        local clock
        -- 7.6.0: Plates (flip) or Modules style; both a little smaller
        local style = (ctx.clock_style == "flip" or ctx.clock_style == "module") and ctx.clock_style or nil
        if style then size = math.floor(size * 0.8) end
        -- 7.10.2: in a narrow column (beside the weather), the Large one takes the
        -- full width and the others, a part: the three remain different
        local max_w = width * 0.97 * (({ small = 0.72, large = 1 })[ctx.clock_size] or 0.87)
        -- shrinks if it does not fit (narrow screens / rotation / weather column)
        for i = 1, 8 do
            if style then
                clock = require("repouso_clockstyles").build(style, os.date("%H:%M", now), clock_face, size, {
                    C = C,
                    FrameContainer = FrameContainer,
                    HorizontalGroup = HorizontalGroup,
                    HorizontalSpan = HorizontalSpan,
                    OverlapGroup = OverlapGroup,
                    LineWidget = LineWidget,
                    CenterContainer = CenterContainer,
                    TextWidget = TextWidget,
                    Geom = Geom,
                    Size = Size,
                    face = face,
                })
            else
                clock = TextWidget:new{ text = os.date("%H:%M", now), face = face(clock_face, size), fgcolor = C.TEXT }
            end
            local cw = clock:getSize().w
            if i == 8 or cw <= max_w then break end
            clock:free()
            size = math.min(size - 1, math.floor(size * max_w / cw))
        end
        -- 7.31: on the Today tab, without part of the font slack above and below the numbers (the
        -- space goes to the touching lines)
        local cut = ctx.mode == "standby" and not style and math.floor(clock:getSize().h * 0.125) or 0
        local chit = hitbox(clock, { month = true })
        if cut > 0 and chit ~= clock then chit.up = -cut end
        -- tap on the clock: the month in a small calendar
        table.insert(
            group,
            mark(
                "clock",
                Container:new{
                    dimen = Geom:new{ w = width, h = clock:getSize().h - 2 * cut + (style and 2 * require("repouso_style").gap(0.010, 4, DashboardView.font_scale) or 0) },
                    chit,
                },
                clock.text,
                size .. ":" .. clock_face .. ":" .. (style or "")
            )
        )
        local dface = face(C.FACE_REGULAR, fsize(date_ratio or 0.036, 10))
        local dtext = DashboardView.fitLongDate(now, dface, width)
        local approx_line
        -- 7.4: weather on one line next to the date (layouts without the weather block)
        if ctx.weather_inline and not ctx.show_weather then
            local joined = dtext .. " · " .. ctx.weather_inline
            local probe = TextWidget:new{ text = joined, face = dface }
            if probe:getSize().w <= width then dtext = joined end
            probe:free()
        end
        if ctx.clock_approx then
            -- battery saving: the time advances every 5 minutes; says so
            -- next to the date (or on a small line, if it does not fit)
            local joined = dtext .. " · " .. T("relógio a cada 5 min")
            local probe = TextWidget:new{ text = joined, face = dface }
            if probe:getSize().w <= width then
                dtext = joined
            else
                approx_line = TextWidget:new{ text = T("relógio a cada 5 min"),
                    face = face(C.FACE_REGULAR, fsize(0.022, 8)), fgcolor = C.MUTED, max_width = width }
            end
            probe:free()
        end
        local date = TextWidget:new{
            text = dtext,
            face = dface,
            fgcolor = C.MUTED,
            max_width = width,
        }
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = date:getSize().h }, date })
        if approx_line then
            table.insert(
                group,
                Container:new{ dimen = Geom:new{ w = width, h = approx_line:getSize().h }, approx_line }
            )
        end
    end
    local function tapRow(w, cell_w, h, action, id, sig)
        if ctx.mode == "standby" and not ctx._low then h = math.max(h, DashboardView.rowMin()) end -- 7.31
        local cell = Container:new{ dimen = Geom:new{ w = math.min(width, cell_w), h = h }, w }
        local hit = hitbox(cell, action)
        local box = Container:new{ dimen = Geom:new{ w = width, h = h }, id and mark(id, hit, sig) or hit }
        table.insert(group, box)
    end
    -- the week: seven days with a dot where there is an event (tap opens the agenda)
    if ctx.week_strip and #ctx.week_strip == 7 then
        local lf = face(C.FACE_REGULAR, fsize(0.020, 8))
        local bf = face(C.FACE_BOLD, fsize(0.020, 8))
        local col_w = math.floor(math.min(width / 7, fsize(0.020, 8) * 3.2))
        local row = HorizontalGroup:new{ align = "top" }
        for _, d in ipairs(ctx.week_strip) do
            local lbl = TextWidget:new{ text = d.label, face = d.today and bf or lf,
                fgcolor = d.today and C.TEXT or C.MUTED, bold = d.today or nil, max_width = col_w }
            local dot = TextWidget:new{ text = d.has and "•" or " ", face = bf, fgcolor = C.TEXT }
            table.insert(row, VerticalGroup:new{ align = "center",
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = lbl:getSize().h }, lbl },
                CenterContainer:new{ dimen = Geom:new{ w = col_w, h = math.floor(dot:getSize().h * 0.7) }, dot },
            })
        end
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        local rs = row:getSize()
        tapRow(row, rs.w, rs.h, { week = true }, "week", DashboardView.weekStripText(ctx.week_strip))
    end
    -- at night, on the sleep screen: "Amanhã: 08:00 Reunião"
    if ctx.tomorrow_text and ctx.tomorrow_text ~= "" then
        local tt = TextWidget:new{ text = ctx.tomorrow_text, face = face(C.FACE_REGULAR, fsize(0.026, 9)),
            fgcolor = C.TEXT, max_width = width }
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, Container:new{ dimen = Geom:new{ w = width, h = tt:getSize().h },
            mark("tomorrow", hitbox(tt, { week = true }), ctx.tomorrow_text) })
    end
    local has_tasks = ctx.tasks_line and ctx.tasks_line ~= ""
    -- "Today in one line": how many events and which is next (tap opens the agenda)
    -- (7.26: `today_hidden`: the appointment is already in the page's agenda)
    if ctx.today_line and ctx.today_line ~= "" and not ctx.today_hidden then
        local tf = face(C.FACE_REGULAR, fsize(0.026, 9))
        -- on a single line, "próximo" goes before the event name is cut
        local today_text = ctx.today_line
        local lines_allowed = has_tasks and 1 or 2
        local probe = TextWidget:new{ text = today_text, face = tf }
        if probe:getSize().w > width * lines_allowed then
            today_text = today_text:gsub(" · próximo ", " · ", 1)
        end
        probe:free()
        local line = TextBoxWidget:new{
            text = today_text, face = tf, width = width, fgcolor = C.TEXT,
            alignment = align == "left" and "left" or "center",
            -- with the tasks button below, a single line (fits in the clock column)
            height = math.floor((1 + 0.3) * tf.size + 0.5) * (has_tasks and 1 or 2),
            height_overflow_show_ellipsis = true,
        }
        table.insert(group, VerticalSpan:new{ width = Size.span.vertical_default })
        table.insert(group, mark("today", hitbox(ctx.mode == "standby" and not ctx._low
            and Container:new{ dimen = Geom:new{ w = width, h = math.max(line:getSize().h, DashboardView.rowMin()) }, line }
            or line, { week = true }), ctx.today_line))
    end
    -- Mindwtr tasks: text of the same size, without bold or border; a tap opens the tasks
    if has_tasks then
        -- with an overdue task, in bold (the rest of the time, normal text)
        local late = (tonumber(ctx.tasks_late) or 0) > 0
        if not ctx.tasks_in_side then
            -- 7.28: the "›" only where one taps
            local label = P.fitLine(
                { text = ctx.tasks_line .. (ctx.mode == "screensaver" and "" or " ›"), fgcolor = C.TEXT,
                    max_width = width, bold = late or nil },
                late and C.FACE_BOLD or C.FACE_REGULAR, 0.028, 9
            )
            -- touch area a little taller than the text
            local ls = label:getSize()
            tapRow(label, ls.w + Size.padding.default, ls.h + 2 * Size.padding.small, { tasks = true })
        end
        -- list (checklist) of the focused task: only the pending items, on one line
        if ctx.checklist_line and ctx.checklist_line ~= "" then
            local lf = face(C.FACE_REGULAR, fsize(0.022, 8))
            -- the first form that fits: the whole line, the short one (5.4.3), the name and the next
            -- step; 7.26: if not even these two fit, only the task name, at full width
            local text
            local name = ctx.checklist_task and ctx.checklist_task.title
            for _, x in ipairs({ ctx.checklist_line, ctx.checklist_short or false, ctx.checklist_step or false }) do
                local probe = x and TextWidget:new{ text = x, face = lf }
                if probe and probe:getSize().w <= width then text = x end
                if probe then probe:free() end
                if text then break end
            end
            -- 7.28: only the name, with it already in "Tarefas de hoje": without the line
            text = text or name or ctx.checklist_short or ctx.checklist_line
            if ctx.tasks_in_side and text == name then text = nil end
            if text then
                local list = TextWidget:new{ text = text, face = lf, fgcolor = C.MUTED, max_width = width }
                -- a tap opens the task's own list (all items); without it, the tasks
                local ls2 = list:getSize()
                tapRow(list, ls2.w, ls2.h, ctx.checklist_task and { task = ctx.checklist_task } or { tasks = true })
            end
        end
    end
    -- 6.5: "Dos seus plugins": discreet, on one line; a tap opens the window
    if ctx.plugins_line and ctx.plugins_line ~= "" then
        local pf = face(C.FACE_REGULAR, fsize(0.024, 8))
        local ptext = ctx.plugins_line .. " ›"
        local probe = TextWidget:new{ text = ptext, face = pf }
        if probe:getSize().w > width and ctx.plugins_short then ptext = ctx.plugins_short .. " ›" end
        probe:free()
        local pl = TextWidget:new{ text = ptext, face = pf, fgcolor = C.MUTED, max_width = width }
        local ps = pl:getSize()
        tapRow(pl, ps.w + Size.padding.default, ps.h + 2 * Size.padding.small, ctx.plugins_action or { plugins = true },
            "plugins", ctx.plugins_line)
    end
    -- week's reading against the goal (sleep screen)
    if ctx.week_goal then
        local wg = ctx.week_goal
        local Stats = require("repouso_extras").Stats
        local txt = string.format(
            T("Semana: %s de %s"),
            Stats.formatDuration(wg.secs),
            Stats.formatDuration(wg.goal_secs)
        )
        goalBar(group, Container, width, txt, wg.secs / math.max(1, wg.goal_secs))
    end
    -- books finished in the year against the yearly goal
    if ctx.year_goal then
        local yg = ctx.year_goal
        local txt = string.format(
            T("%d: %d de %d livros"),
            yg.year or os.date("*t", now).year,
            yg.done or 0,
            yg.goal or 0
        )
        goalBar(group, Container, width, txt, (yg.done or 0) / math.max(1, yg.goal or 1), { reading = "year" })
    end
    return group
end

local function buildHero(ctx, width)
    local left_w = math.floor(width * 0.54)
    local gap = Size.span.horizontal_default * 3
    local right_w = width - left_w - 2 * gap - Size.line.thin
    local scales = { small = 0.14, medium = 0.17, large = 0.20 }
    -- 7.28: on the sleep screen, "Tarefas de hoje" (below) makes the "4 tarefas para hoje" line unnecessary
    local cctx = ctx.mode == "screensaver" and (ctx.tasks_line or "") ~= "" and ctx.side_tasks
        and setmetatable({ tasks_in_side = true }, { __index = ctx }) or ctx
    local clock = buildClock(cctx, left_w, scales, "left", 0.031)
    local ok, panel = pcall(DashboardView._buildWeatherPanel, ctx, right_w)
    if not ok then
        logger.warn("Repouso: erro ao montar clima:", panel)
        panel = TextWidget:new{
            text = T("Clima indisponível"),
            face = face(C.FACE_REGULAR, fsize(0.024, 8)),
            fgcolor = C.SUBTLE,
        }
    end
    panel = hitbox(panel, { weather = true })
    -- the weather is usually taller than the clock: the space left under the
    -- clock gets today's tasks by name (tap opens the task)
    local okside, side, listed = pcall(DashboardView.sideTasks, cctx, left_w, panel:getSize().h - clock:getSize().h)
    if cctx ~= ctx and not (okside and side) then -- the list did not fit: the line comes back
        clock:free()
        clock = buildClock(ctx, left_w, scales, "left", 0.031)
    end
    if okside and side then
        clock = VerticalGroup:new{ align = "left", clock, side }
    elseif not okside then
        logger.warn("Repouso: tarefas ao lado do clima:", side)
    end
    local h = math.max(clock:getSize().h, panel:getSize().h)
    return HorizontalGroup:new{
        align = "center",
        listed = okside and side and listed or nil, -- 7.28: the tasks shown by name
        LeftContainer:new{ dimen = Geom:new{ w = left_w, h = h }, clock },
        HorizontalSpan:new{ width = gap },
        LineWidget:new{ dimen = Geom:new{ w = Size.line.thin, h = math.floor(h * 0.85) }, background = C.BG },
        HorizontalSpan:new{ width = gap },
        LeftContainer:new{ dimen = Geom:new{ w = right_w, h = h }, panel },
    }
end

P.buildTopBar = buildTopBar

--[[ 6.4: the same information, in the same way, in all sleep screen
     layouts. The top bar is the same in all, without the layout
     name (7.24), with the battery on the left. The
     statistics are only in Complete (the other layouts have their own, or
     show no numbers). ]]
--- The top bar of the sleep screen in the layouts other than Complete.
function DashboardView.lockBar(ctx, width, template)
    local view = { stats = false }
    if template then view.template = template end
    return buildTopBar(setmetatable(view, { __index = ctx }), width)
end

--- The lock time, the same in all layouts (according to "Hora na tela
--- de descanso"): "bloqueado às 21:47", the stopped clock or nothing.
--- Returns the text and whether it is the large clock.
--- 7.3: with "bloqueado às", the time goes to the footer (or to the top
--- bar): the layouts no longer draw their own.
function DashboardView.lockedAtText(ctx)
    if ctx.locked_clock == "none" then return nil, false end
    if ctx.locked_clock == "clock" then return os.date("%H:%M", ctx.now), true end
    if ctx.mode == "screensaver" then return nil, false end
    return T("bloqueado às ") .. os.date("%H:%M", ctx.now), false
end

--- 7.3: "bloqueado às 21:47" on the right of the top bar, only when the
--- footer is off (with it, the time goes in the footer).
function DashboardView.lockedTopText(ctx)
    if ctx.mode ~= "screensaver" or ctx.lock_hint then return nil end
    if ctx.locked_clock ~= "lock" then return nil end
    return T("bloqueado às ") .. os.date("%H:%M", ctx.now or os.time())
end

--- Font of the discreet information (lock time, percentage, book).
function DashboardView.metaFace()
    return face(C.FACE_REGULAR, fsize(0.026, 9))
end
DashboardView._buildClock, DashboardView._buildHero = buildClock, buildHero

end
