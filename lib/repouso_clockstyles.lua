--[[--
7.6.0: estilos do relógio (Clássico, Placas, Módulos).
]]
local ClockStyles = {}

ClockStyles.STYLES = { "classic", "flip", "module" }

--- Relógio em placas (flip) ou módulos. `W` = widgets do KOReader e cores:
--- { C, FrameContainer, HorizontalGroup, HorizontalSpan, OverlapGroup,
---   LineWidget, CenterContainer, TextWidget, Geom, Size, face }.
--- Placas: "21" e "45" em placas escuras com um corte no meio.
--- Módulos: a hora inteira numa moldura.
function ClockStyles.build(style, text, face_name, size, W)
    local C, Geom, Size = W.C, W.Geom, W.Size
    local f = W.face(face_name, size)
    local row = W.HorizontalGroup:new{ align = "center" }
    local gap = math.max(2, math.floor(size * 0.08))
    local function colon()
        row[#row + 1] = W.HorizontalSpan:new{ width = gap }
        row[#row + 1] = W.TextWidget:new{ text = ":", face = f, fgcolor = C.TEXT }
        row[#row + 1] = W.HorizontalSpan:new{ width = gap }
    end
    local function tile(chars, dark)
        local t = W.TextWidget:new{ text = chars, face = f, fgcolor = dark and C.BG or C.TEXT }
        local ts = t:getSize()
        local pad = math.floor(size * (dark and 0.12 or 0.2))
        local w, h = ts.w + 2 * pad, ts.h + math.floor(pad / 2)
        local inner = W.CenterContainer:new{ dimen = Geom:new{ w = w, h = h }, t }
        local frame = W.FrameContainer:new{
            bordersize = dark and 0 or math.max(1, Size.line.thick or 2), color = C.TEXT,
            background = dark and C.TEXT or C.BG, radius = math.floor(size * 0.12),
            margin = 0, padding = 0, inner }
        if not dark then return frame end
        -- o corte horizontal das placas de virar
        local fs = frame:getSize()
        local cut = math.max(1, math.floor(size * 0.03))
        return W.OverlapGroup:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, frame,
            W.CenterContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h },
                W.LineWidget:new{ dimen = Geom:new{ w = fs.w, h = cut }, background = C.BG } } }
    end
    local hh, mm = text:match("^(%d+):(%d+)$")
    if not hh then return W.TextWidget:new{ text = text, face = f, fgcolor = C.TEXT } end
    if style == "flip" then
        row[#row + 1] = tile(hh, true); colon(); row[#row + 1] = tile(mm, true)
    else
        -- 7.10.2: uma moldura só com a hora inteira, como no EinkDashboard
        row[#row + 1] = tile(text, false)
    end
    row.text = text
    return row
end

return ClockStyles
