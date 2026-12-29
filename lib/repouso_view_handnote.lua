--[[--
7.7: handwritten notes on the sleep screen, in the Sheet's style (spaced
label, rule, the page). The image comes ready from memory
(ctx.handnote, made in repouso_handnote_lock.lua): no disk here.

  - DashboardView.handnoteBand: the band of the Complete (and
    Custom) layout, when there is room left;
  - DashboardView._buildHandnoteTemplate: the Handwritten note layout, with the large
    page.
In the dark theme the image inverts along with the screen (light ink on dark
background), unlike covers.
Loaded by repouso_view.lua: require("repouso_view_handnote")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local Geom = P.Geom
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local Size = P.Size
local T = P.T
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize

local function rule(width)
    return LineWidget:new{ dimen = Geom:new{ w = width, h = math.max(1, Size.line.medium or 2) }, background = C.TEXT }
end

--- The page image, scaled down to fit in w×h (nil if nothing fits).
local function picture(hn, w, h)
    if not (hn and hn.bb) or w < 8 or h < 8 then return nil end
    local okd, bw, bh = pcall(function() return hn.bb:getWidth(), hn.bb:getHeight() end)
    if not okd or not bw or bw < 1 or bh < 1 then return nil end
    local scale = math.min(1, w / bw, h / bh)
    local iw, ih = math.max(1, math.floor(bw * scale)), math.max(1, math.floor(bh * scale))
    local ImageWidget = require("ui/widget/imagewidget")
    local ok, img = pcall(ImageWidget.new, ImageWidget, {
        image = hn.bb,
        image_disposable = false, -- the image is from Repouso's memory (lasts until the next one)
        -- 7.32: scaled to exactly this size (without scale_factor): with 0 it could come out 1 px
        -- narrower, and `invert` turned that column of dark background into a white line
        width = iw, height = ih,
        invert = C.dark or nil, -- 7.9.2: the dark theme drawn by the plugin
        original_in_nightmode = false, -- in the dark theme, light ink on dark background
    })
    if not ok then return nil end
    return img, iw, ih
end

local function title(hn)
    local t = T("NOTA À MÃO")
    if hn and hn.label and hn.label ~= "" then t = t .. " · " .. hn.label end
    return t
end

-- 7.10: on the panel, tapping the note opens the page in the notebook
local function tappable(ctx, w)
    if ctx.mode ~= "standby" then return w end
    local hn = ctx.handnote
    return P.hitbox(w, hn and hn.rel and { note = hn.rel } or { handnote = true })
end

--- The Complete layout's band: label and page, within `max_h`. nil if it does not fit
--- (less than a fifth of the page height gets too small to read).
function DashboardView.handnoteBand(ctx, width, max_h)
    local hn = ctx.handnote
    if not (hn and hn.bb) or not max_h then return nil end
    local lab = DashboardView.capsLabel(title(hn), width)
    local gap = Size.span.vertical_default
    local room = max_h - lab:getSize().h - gap
    local okd, bh = pcall(function() return hn.bb:getHeight() end)
    if not okd or room < math.min(fsize(0.03, 10) * 3, (bh or 0) / 5) then lab:free(); return nil end
    local img, _, ih = picture(hn, width, room)
    if not img then lab:free(); return nil end
    return tappable(ctx, VerticalGroup:new{ align = "left",
        lab,
        VerticalSpan:new{ width = gap },
        CenterContainer:new{ dimen = Geom:new{ w = width, h = ih }, img },
    })
end

--- The Handwritten note layout: date, time and weather on one line; the large page.
--- With no note yet: nil (the lock falls back to the minimum, with the clock).
function DashboardView._buildHandnoteTemplate(ctx, width, height)
    local hn = ctx.handnote
    if not (hn and hn.bb) then
        if ctx.mode ~= "standby" then return nil end
        -- 7.10: on the panel, an invitation (tap opens the notebook)
        return tappable(
            ctx,
            CenterContainer:new{
                dimen = Geom:new{ w = width, h = height },
                VerticalGroup:new{
                    align = "center",
                    TextWidget:new{
                        text = T("Nenhuma nota à mão ainda."),
                        face = face(C.FACE_BOLD, DashboardView.tsize("body")),
                        fgcolor = C.TEXT,
                        max_width = width,
                    },
                VerticalSpan:new{ width = Size.span.vertical_default },
                TextWidget:new{
                    text = T("Toque para escrever ›"),
                    face = face(C.FACE_REGULAR, DashboardView.tsize("label")),
                    fgcolor = C.SECONDARY or C.MUTED,
                    max_width = width,
                },
            },
        }
    )
    end
    local now = ctx.now or os.time()
    local pad = Size.span.vertical_large * 2
    local g = VerticalGroup:new{ align = "left" }
    g[#g + 1] = DashboardView.capsLabel(title(hn), width)
    local locked, is_clock = DashboardView.lockedAtText(ctx)
    local sub = DashboardView.formatLongDate(now)
    if ctx.mode ~= "screensaver" or is_clock then
        sub = sub .. " · " .. os.date("%H:%M", now)
    elseif locked then
        sub = sub .. " · " .. locked
    end
    g[#g + 1] = TextWidget:new{
        text = sub,
        face = face(C.FACE_BOLD, DashboardView.tsize("body")),
        fgcolor = C.TEXT,
        max_width = width,
    }
    -- 7.8: weather on the line below, in gray (on a single line, the condition got cut)
    local cur = type(ctx.weather) == "table" and ctx.weather.current
    if cur and cur.temp then
        local okd, desc = pcall(function() return require("repouso_weather").describe(cur.code) end)
        local wl = string.format("%d°", math.floor(cur.temp + 0.5))
            .. (okd and desc and desc ~= "" and (" · " .. desc) or "")
        g[#g + 1] = TextWidget:new{
            text = wl,
            face = face(C.FACE_REGULAR, DashboardView.tsize("label")),
            fgcolor = C.SECONDARY or C.MUTED,
            max_width = width,
        }
    end
    g[#g + 1] = VerticalSpan:new{ width = pad }
    g[#g + 1] = rule(width)
    g[#g + 1] = VerticalSpan:new{ width = pad }
    local room = height - DashboardView.heightOf(g)
    local img, _, ih = picture(hn, width, room)
    if not img then return nil end
    g[#g + 1] = tappable(ctx, CenterContainer:new{ dimen = Geom:new{ w = width, h = math.max(ih, room) }, img })
    return LeftContainer:new{ dimen = Geom:new{ w = width, h = height }, g }
end


--- 7.9: the reading area of the Notes page for a handwritten note (from Repouso or
--- an Ink Away notebook): the drawn page, the label below and "Abrir ›".
--- Tap opens in the notebook (or in Ink Away). Returns the widget and height.
function DashboardView.handnoteViewport(nt, width, room_h, f)
    local lab_h = math.floor(f.sf.size * 2)
    local room = room_h - lab_h
    if room < f.rf.size * 4 or width < 40 then return nil end
    local okh, HNotes = pcall(require, "repouso_handnote_notes")
    local bb, label
    if okh and nt.plugin then
        local ok, b, l = pcall(HNotes.preview, nt.plugin, nt.rel, width, room)
        if ok then bb, label = b, l end
    end
    local g = VerticalGroup:new{ align = "left" }
    local img, _, ih = picture(bb and { bb = bb }, width, room)
    if img then
        local at = nt.hand == "inkaway" and CenterContainer or LeftContainer
        g[#g + 1] = at:new{ dimen = Geom:new{ w = width, h = room }, VerticalGroup:new{ align = "left", img,
            P.VerticalSpan:new{ width = math.max(0, room - ih) } } }
    else
        local msg = nt.hand == "inkaway" and T("Abra no Ink Away para ver esta página.") or T("Página em branco.")
        g[#g + 1] = CenterContainer:new{ dimen = Geom:new{ w = width, h = math.floor(room / 2) },
            TextWidget:new{ text = msg, face = f.rf, fgcolor = C.SUBTLE or C.MUTED, max_width = width } }
    end
    local open = nt.hand == "inkaway" and T("Abrir no Ink Away ›") or T("Abrir ›")
    local foot = P.OverlapGroup:new{
        dimen = Geom:new{ w = width, h = lab_h },
        LeftContainer:new{
            dimen = Geom:new{ w = width, h = lab_h },
            TextWidget:new{
                text = label or "",
                face = f.sf,
                fgcolor = C.SUBTLE or C.MUTED,
                max_width = math.floor(width * 0.6),
            },
        },
        P.RightContainer:new{
            dimen = Geom:new{ w = width, h = lab_h },
            TextWidget:new{ text = open, face = f.af, fgcolor = C.TEXT },
        },
    }
    g[#g + 1] = foot
    local h = DashboardView.heightOf(g)
    return P.hitbox(g, { note = nt.rel }), h
end

end
