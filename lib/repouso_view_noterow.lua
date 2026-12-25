--[[--
7.6.6: the note rows in the Folha (and EinkDashboard) design: no box,
the section title in bold (like the day in the agenda), the time in a gray
column ("21:05  Terminei a segunda parte…"), the "•" marker and task
checkboxes in the same column, and the continuation line aligned with the text.
With titles in bands off, it goes back to the earlier running text.
Loaded by repouso_view.lua: require("repouso_view_noterow")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget

--- Splits the block text: left column ("21:05", "•", "○") and the rest.
function DashboardView.noteSplit(b)
    local s = tostring(b.text or "")
    if b.heading then return nil, s end
    local mark, rest
    for _, m in ipairs({ "•", "○", "✓" }) do -- multibyte characters: one by one
        if s:sub(1, #m) == m then mark, rest = m, s:sub(#m + 1):gsub("^%s+", ""); break end
    end
    local body = rest or s
    local hh, after = body:match("^(%d%d?[:h]%d%d)%s+(.*)$")
    if hh then after = after:gsub("^·%s*", ""):gsub("^[%-–—]%s*", "") end
    if hh then return hh, after end
    if mark then return mark, rest end
    return nil, s
end

--- The widget of a block. `col_w`: column width (nil: measured here).
--- `h`: maximum height (with ellipsis), for a block that doesn't fit whole.
function DashboardView.noteRow(b, f, width, h, col_w)
    local w = DashboardView._noteRow(b, f, width, h, col_w)
    -- 7.6.9: the task row is at least a touch target high
    -- (the text sits in its middle), to check it without catching the neighbor row
    if b.task and w then
        local tall = DashboardView.taskRowHeight()
        local sz = w:getSize()
        if sz.h < tall and (not h or h >= tall) then
            return LeftContainer:new{ dimen = Geom:new{ w = width, h = tall }, w }
        end
    end
    return w
end

--- 7.6.9: minimum height of the task row (Repouso's touch target).
function DashboardView.taskRowHeight()
    local ok, m = pcall(function() return require("repouso_style").touchMin() end)
    return ok and tonumber(m) or 52
end

function DashboardView._noteRow(b, f, width, h, col_w)
    if DashboardView.bands == false or DashboardView.einkNotes == false then
        return TextBoxWidget:new{ text = b.text, face = b.heading and f.hf or f.rf, width = width,
            fgcolor = C.TEXT, bold = b.heading or nil, height = h, height_overflow_show_ellipsis = h and true or nil }
    end
    if b.heading then
        return TextBoxWidget:new{ text = b.text, face = f.hf, width = width, fgcolor = C.TEXT, bold = true,
            height = h, height_overflow_show_ellipsis = h and true or nil }
    end
    col_w = col_w or DashboardView.noteColumn(f)
    local left, rest = DashboardView.noteSplit(b)
    if not left and not b.cont then
        return TextBoxWidget:new{ text = rest, face = f.rf, width = width, fgcolor = C.TEXT,
            height = h, height_overflow_show_ellipsis = h and true or nil }
    end
    local tb = TextBoxWidget:new{
        text = rest,
        face = f.rf,
        width = math.max(20, width - col_w),
        fgcolor = b.task == "done" and C.MUTED or C.TEXT,
        height = h,
        height_overflow_show_ellipsis = h and true or nil,
    }
    local lh = math.floor(f.rf.size * 1.4)
    local lw = left
            and TextWidget:new{
                text = left,
                face = left:match("%d") and f.sf or f.rf,
                fgcolor = C.MUTED,
                max_width = col_w,
            }
        or nil
    return HorizontalGroup:new{
        align = "top",
        LeftContainer:new{ dimen = Geom:new{ w = col_w, h = lh }, lw or P.VerticalSpan:new{ width = 0 } },
        tb }
end

--- Width of the time column ("00:00" and a gap).
function DashboardView.noteColumn(f)
    local probe = TextWidget:new{ text = "00:00  ", face = f.sf }
    local w = probe:getSize().w
    probe:free()
    return w
end

end
