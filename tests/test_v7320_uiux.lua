-- 7.32 review: uiux
local T = require("testlib")
local S = require("stubs") -- luacheck: ignore
local Main = require("main")
local Popup = require("repouso_popup")
local BB = require("ffi/blitbuffer")

T.suite("7.32: a button label in two lines is drawn again in the dark theme")
local drawn = 0
-- as KOReader's TextBoxWidget: the text becomes an image when created; only update() draws it again
local two = { fgcolor = BB.COLOR_BLACK, bgcolor = BB.COLOR_WHITE }
function two:update() drawn = drawn + 1; self.ink, self.paper = self.fgcolor, self.bgcolor end
local c = { bg = BB.COLOR_BLACK, text = BB.COLOR_WHITE, line = BB.COLOR_WHITE }
local one = { fgcolor = BB.COLOR_BLACK }
Popup.darkenButtons({ { label_widget = two, frame = {}, enabled = true }, { label_widget = one, frame = {}, enabled = true } }, c)
T.eq(drawn, 1, "drawn again once")
T.ok(two.ink == c.text and two.paper == c.bg, "light text on the dark background")
T.ok(one.fgcolor == c.text, "a one-line label still only changes colour")

T.suite("7.32: a new sleep screen template is prepared right after being chosen")
local pl = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() pl:init() end)
local note, warm = 0, 0
pl.prepareLockHandnote = function(_, force) if force then note = note + 1 end end
pl.scheduleWarm = function() warm = warm + 1 end
T.ok(pl:applyMode("handnote", nil, "lock"), "handwritten note chosen")
T.ok(note == 1 and warm == 1, "the note is read now, the rest right after")
pl:applyMode("calm", nil, "lock")
T.ok(note == 1 and warm == 2, "another template: only the preparation")
pl:applyMode("full", nil, "panel")
T.eq(warm, 2, "the panel template does not prepare the lock")

T.suite("7.32: the handwritten note in the dark theme covers its whole area")
local V = require("repouso_view")
local IW, args = require("ui/widget/imagewidget"), nil
local o_new = IW.new
IW.new = function(cls, t) args = t; return o_new(cls, t) end
local now = os.time()
local okv = pcall(V.build, { mode = "standby", template = "handnote", now = now, dark = true, events = {},
    handnote = { bb = require("ffi/blitbuffer").new(761, 903), label = "x", rel = "hand:x" } })
IW.new = o_new
T.ok(okv and args and args.image and args.width and args.height, "the page is drawn")
-- KOReader with scale_factor 0: floor(size * scale); any smaller than the area leaves a white line
T.ok(args and args.scale_factor == nil, "the image is drawn at exactly the size of the area")
