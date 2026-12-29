--[[--
7.6.4: the games screen (Sudoku and Schulte Table), in the Sheet design:
spaced label in grey, status line in bold, rule and the board.
Everything is drawn directly on screen, in a single piece, and each tap redraws without
flashing (refresh "ui"); the full refresh is left for when the screen closes.
No network. Sudoku is saved in the settings on exit and before sleeping.
7.24: and, during the game, every SAVE_EVERY changes in a small file of its own
(some 500 bytes, the same safe way as note drafts), so a KOReader
crash does not lose the game. Saving the settings would rewrite the whole file.
7.23: back (removed in 7.16), under Mais › Jogos.
]]
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local Size = require("ui/size")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local Style = require("repouso_style")
local View = require("repouso_view")
local Screen = Device.screen

local Games = { SAVE_EVERY = 5, SAVE_WAIT = 0.5, RUN = "sudoku" }

local function T(s)
    local ok, I18n = pcall(require, "repouso_i18n")
    if ok and type(I18n) == "table" and I18n.T then return I18n.T(s) end
    return s
end
Games.T = T

-- seconds with fraction, on a clock that does not jump when the time is adjusted
local function now()
    local ok, t = pcall(function() local time = require("ui/time"); return time.to_s(time.monotonic()) end)
    if ok and type(t) == "number" then return t end
    return os.time()
end
Games.now = now

local LEVEL_NAMES = { easy = "FÁCIL", medium = "MÉDIO", hard = "DIFÍCIL" } -- already in uppercase (upper() does not know accents)

local GameScreen = InputContainer:extend{
    name = "repouso_game",
    covers_fullscreen = true,
    modal = false,
    plugin = nil,
    kind = "sudoku", -- "sudoku" | "schulte"
}
Games.GameScreen = GameScreen

function GameScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:isTouchDevice() then
        self.ges_events = { TapGame = { GestureRange:new{ ges = "tap", range = self.dimen } } }
    end
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.c = View.palette(self.plugin and self.plugin.isDarkRender and self.plugin:isDarkRender() or false)
    self.reg, self.bold = View.resolveFonts()
    self.opened_at = now()
    if self.kind == "sudoku" then self:initSudoku() else self:initSchulte() end
    self:layout()
end

-- ---------------------------------------------------------------- state
function GameScreen:get(k) return self.plugin and self.plugin.getSetting and self.plugin:getSetting(k) end
function GameScreen:set(k, v) if self.plugin and self.plugin.setSetting then return self.plugin:setSetting(k, v) end end

-- 7.24: the game in progress, in its file: one line per field
function Games.readRun()
    local ok, txt = pcall(function() return (require("repouso_notedraft").load(Games.RUN)) end)
    if not ok or type(txt) ~= "string" then return nil end
    local l = {}
    for x in (txt .. "\n"):gmatch("(.-)\n") do l[#l + 1] = x end
    if l[1] ~= "1" or #l < 8 then return nil end
    local t = { v = 1, level = l[2], puzzle = l[3], solution = l[4], values = l[5], notes = {},
        elapsed = tonumber(l[7]) or 0, checks = tonumber(l[8]) or 0 }
    for n in l[6]:gmatch("%d+") do t.notes[#t.notes + 1] = tonumber(n) end
    return require("repouso_sudoku").deserialize(t) and t or nil
end

--- `saved`: the one in settings; `run`: the file's, which only exists after a
--- crash. The newest wins. Another game in settings: it came later, from 7.23 (here,
--- New deletes the one there first).
function Games.newer(saved, run)
    if type(saved) ~= "table" or not run then return run or saved end
    if saved.puzzle ~= run.puzzle or (tonumber(saved.elapsed) or 0) > run.elapsed then return saved end
    return run
end

--- Adds to the game the time since last time.
function GameScreen:countTime()
    local g, t = self.game, now()
    g.elapsed = (g.elapsed or 0) + math.max(0, t - (self.opened_at or t))
    self.opened_at = t
end

--- The game changed: after a few changes (or `at_once`), saves to the file,
--- with the screen already drawn.
function GameScreen:changedGame(at_once)
    self.moves = self.moves + 1
    if not at_once and self.moves < Games.SAVE_EVERY then return end
    UIManager:unschedule(self._keep)
    UIManager:scheduleIn(Games.SAVE_WAIT, self._keep)
end

function GameScreen:keepRun()
    UIManager:unschedule(self._keep)
    if self.finished then return end
    self:countTime()
    local ok, done = pcall(function()
        local t = self.S.serialize(self.game)
        return require("repouso_notedraft").save(Games.RUN, table.concat({ "1", t.level, t.puzzle, t.solution, t.values,
            table.concat(t.notes, ","), t.elapsed, t.checks }, "\n"))
    end)
    if ok and done then self.moves = 0 end
end

function GameScreen:dropRun()
    UIManager:unschedule(self._keep)
    self.moves = 0
    pcall(function() require("repouso_notedraft").clear(Games.RUN) end)
end

--- On exit and before sleeping: into the settings, and the file goes. 7.34: only if they
--- were really written (full storage): otherwise it stays, with the last moves.
function GameScreen:store()
    if self.kind ~= "sudoku" or self.finished or not self.game then return end
    self:countTime()
    local ok, saved = pcall(function() return self:set("sudoku_save", self.S.serialize(self.game)) end)
    if ok and saved ~= false then self:dropRun() elseif self.moves > 0 then self:keepRun() end
end

function GameScreen:initSudoku()
    local S = require("repouso_sudoku")
    self.S = S
    self.moves = 0 -- changes not yet saved
    self._keep = function() self:keepRun() end
    self.game = S.deserialize(Games.newer(self:get("sudoku_save"), Games.readRun()))
    if not self.game then self.game = S.newGame(self:get("sudoku_level") or "easy") end
    self.sel = nil
    self.notes_mode = false
    self.wrong = {}
end

function GameScreen:initSchulte()
    self.S = require("repouso_schulte")
    self.game = self.S.new()
end

-- ---------------------------------------------------------------- measures
local function height(face) -- of one line in this font
    local tw = TextWidget:new{ text = "Ág", face = face }
    local h = tw:getSize().h
    tw:free()
    return h
end

-- font `px` tall on screen (Font:getFace already multiplies by the device scale)
local function pxface(name, px) return Font:getFace(name, math.max(Style.minFont(), math.floor(px * 100 / Screen:scaleBySize(100)))) end

--- The largest font, up to `size`, in which all texts fit in `w`.
local function fit(name, size, texts, w)
    while true do
        local face, widest = Font:getFace(name, size), 0
        for _, t in ipairs(texts) do
            local tw = TextWidget:new{ text = t, face = face }
            widest = math.max(widest, tw:getSize().w)
            tw:free()
        end
        if widest <= w or size <= Style.minFont() then return face end
        size = size - 1
    end
end

local ACTIONS = { -- the buttons with words
    notes = { "Notas", { notes = true } }, erase = { "Apagar", { erase = true } }, undo = { "Desfazer", { undo = true } },
    check = { "Conferir", { check = true } }, new = { "Novo", { new = true } }, close = { "Fechar", { close = true } },
}

--- Screen measures: label, status, rule, and the buttons at the foot.
--- Landscape, the board is on the left and the buttons on the right.
function GameScreen:layout()
    local W, H = self.dimen.w, self.dimen.h
    local m, gap = Style.px(16), Style.px(8)
    self.m = m
    self.f_label = Font:getFace(self.reg, Style.fsize(0.024, 9))
    self.title_size = Style.fsize(0.040, 13)
    self.top = m + height(self.f_label) + height(Font:getFace(self.bold, self.title_size)) + Style.px(8) -- the rule
    self.btn_h = Style.px(54)
    local sudoku, wide = self.kind == "sudoku", W > H
    local rows
    if not sudoku then
        -- "De novo" only with the table in progress (at the end, it is the start button itself)
        local st = self.game.state
        local keys = (st == "ready" or st == "done") and { "start", "close" } or { "start", "again", "close" }
        rows = { keys }
        if wide then for i, k in ipairs(keys) do rows[i] = { k } end end
    elseif wide then
        rows = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { "notes", "erase" }, { "undo", "check" }, { "new", "close" } }
    else
        rows = { { 1, 2, 3, 4, 5, 6, 7, 8, 9 }, { "notes", "erase", "undo" }, { "check", "new", "close" } }
    end
    local pad_h = #rows * self.btn_h + (#rows - 1) * gap
    local room = H - self.top - 2 * m -- from the rule to the bottom margin
    local side = wide and math.min(room, W - 3 * m - Style.px(220)) or math.min(W - 2 * m, room - pad_h - m)
    local cells = sudoku and 9 or self.S.SIZE
    side = side - side % cells
    self.cell = side / cells
    local spare = room - side - (wide and 0 or pad_h + m)
    self.board = { x = wide and m or math.floor((W - side) / 2), y = self.top + m + math.floor(spare / 2), w = side, h = side }
    self.buttons = {}
    local bx = wide and 2 * m + side or m
    local apart = wide and sudoku and math.max(0, side - pad_h) or 0 -- landscape: numbers at the top, words at the foot
    self:buttonRows(rows, bx, wide and self.board.y + side - pad_h - apart or H - m - pad_h, W - m - bx, gap, apart)
end

function GameScreen:buttonRows(rows, x, y, full, gap, apart)
    local words, narrow = { T("Começar"), T("Continuar"), T("Pausar"), T("De novo") }, full
    if self.kind == "sudoku" then words = {} end
    for _, row in ipairs(rows) do
        local w = math.floor((full - (#row - 1) * gap) / #row)
        for i, k in ipairs(row) do
            local left = math.floor((i - 1) * (full + gap) / #row + 0.5) -- the last one reaches the margin
            local b = { x = x + left, y = y, w = math.floor(i * (full + gap) / #row + 0.5) - gap - left, h = self.btn_h }
            if type(k) == "number" then
                b.label, b.action, b.face = tostring(k), { digit = k }, self:digitFace()
            else
                if k == "start" then b.label, b.action = "start", { toggle = true }
                elseif k == "again" then b.label, b.action = T("De novo"), { new = true }
                else b.label, b.action = T(ACTIONS[k][1]), ACTIONS[k][2] end
                if k ~= "start" then words[#words + 1] = b.label end
                narrow = math.min(narrow, w)
            end
            self.buttons[#self.buttons + 1] = b
        end
        y = y + self.btn_h + gap + (row[#row] == 9 and apart or 0)
    end
    self.f_btn = fit(self.bold, Style.fsize(0.031, 10), words, narrow - 2 * Style.px(6))
end

-- numbers are larger than words: they are what gets tapped most
function GameScreen:digitFace() return Font:getFace(self.reg, Style.fsize(0.046, 15)) end

-- ---------------------------------------------------------------- texts
function GameScreen:labelText()
    if self.kind == "sudoku" then
        return T("SUDOKU") .. " · " .. T(LEVEL_NAMES[self.game.level] or "FÁCIL")
    end
    local best = tonumber(self:get("schulte_best"))
    if best then return T("TABELA DE SCHULTE") .. " · " .. T("MELHOR") .. " " .. self.S.formatTime(best) end
    return T("TABELA DE SCHULTE")
end

function GameScreen:statusText()
    local g = self.game
    if self.kind == "sudoku" then
        if self.S.solved(g) then return T("Resolvido!") end
        if self.check_msg then return self.check_msg end
        if self.notes_mode then return T("Anotando: toque nos números") end
        local n = self.S.empty(g)
        return n == 1 and T("Falta 1 casa") or string.format(T("Faltam %d casas"), n)
    end
    if g.state == "ready" then return T("Toque em Começar e ache de 1 a 25") end
    if g.state == "paused" then return T("Pausado: o tempo não conta") end
    if g.state == "done" then
        local txt = string.format(T("Terminou em %s · erros: %d"), self.S.formatTime(g.elapsed), g.errors)
        if self.record then txt = txt .. " · " .. T("recorde!") end
        return txt
    end
    return string.format(T("Próximo: %d · erros: %d"), g.next, g.errors)
end

function GameScreen:buttonLabel(b)
    if b.label == "start" then
        local st = self.game.state
        return st == "running" and T("Pausar") or st == "paused" and T("Continuar") or st == "done" and T("De novo") or T("Começar")
    end
    return b.label
end

-- ---------------------------------------------------------------- painting
local function text(bb, s, face, color, x, y, max_w)
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = max_w }
    local sz = tw:getSize()
    tw:paintTo(bb, x, y)
    tw:free()
    return sz
end

local function centered(bb, s, face, color, x, y, w, h)
    local tw = TextWidget:new{ text = s, face = face, fgcolor = color, max_width = w }
    local sz = tw:getSize()
    tw:paintTo(bb, x + math.floor((w - sz.w) / 2), y + math.floor((h - sz.h) / 2))
    tw:free()
end

function GameScreen:getSize() return self.dimen end

function GameScreen:paintTo(bb, x, y)
    local c, m = self.c, self.m
    local w = self.dimen.w - 2 * m
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, c.bg)
    -- label, status and rule
    local lab = View.trackedText(self:labelText(), self.f_label, c.secondary, w)
    lab:paintTo(bb, x + m, y + m)
    lab:free()
    local status = self:statusText()
    text(bb, status, fit(self.bold, self.title_size, { status }, w), c.text, x + m, y + m + height(self.f_label), w)
    bb:paintRect(x + m, y + self.top, w, Size.line.medium, c.text)
    if self.kind == "sudoku" then self:paintSudoku(bb, x, y) else self:paintSchulte(bb, x, y) end
    for _, b in ipairs(self.buttons) do
        -- filled: Notes mode on and the button that starts the table
        local on = b.action.notes and self.notes_mode or b.action.toggle and self.game.state ~= "running"
        local r = Size.radius.window
        bb:paintRoundedRect(x + b.x, y + b.y, b.w, b.h, on and c.text or c.bg, r)
        bb:paintBorder(x + b.x, y + b.y, b.w, b.h, Size.border.button, c.text, r)
        centered(bb, self:buttonLabel(b), b.face or self.f_btn, on and c.bg or c.text, x + b.x, y + b.y, b.w, b.h)
    end
end

--- The grid lines: thin, and thick around and every `group` cells.
function GameScreen:paintGrid(bb, bx, by, n, group)
    local side, thin, thick = self.board.w, math.max(1, Style.px(1)), math.max(2, Style.px(3))
    for pass = 1, 2 do
        for k = 0, n do
            local strong = k % group == 0
            if strong == (pass == 2) then
                local w = strong and thick or thin
                local off = k * self.cell - (k == n and w or k > 0 and math.floor(w / 2) or 0)
                local color = strong and self.c.text or self.c.secondary
                bb:paintRect(bx + off, by, w, side, color)
                bb:paintRect(bx, by + off, side, w, color)
            end
        end
    end
end

function GameScreen:paintSudoku(bb, x, y)
    local c, g, S = self.c, self.game, self.S
    local bx, by, cell = x + self.board.x, y + self.board.y, self.cell
    local f_given, f_val = pxface(self.bold, cell * 0.55), pxface(self.reg, cell * 0.55)
    local f_note = pxface(self.reg, math.max(12, cell * 0.25))
    local wrong = {}
    for _, i in ipairs(self.wrong or {}) do wrong[i] = true end
    local selv = self.sel and g.values[self.sel] or 0
    for i = 1, 81 do
        local cx = bx + (S.COL[i] - 1) * cell
        local cy = by + (S.ROW[i] - 1) * cell
        local v = g.values[i]
        local sel = i == self.sel
        local ink = sel and c.bg or c.text
        -- the chosen cell, inverted; those with the same number, in light grey
        if sel then bb:paintRect(cx, cy, cell, cell, c.text)
        elseif v ~= 0 and v == selv then bb:paintRect(cx, cy, cell, cell, c.placeholder) end
        if v ~= 0 then
            centered(bb, tostring(v), S.isGiven(g, i) and f_given or f_val, ink, cx, cy, cell, cell)
            if wrong[i] then -- check: a diagonal stroke on the wrong ones
                local w, a = math.max(2, Style.px(2)), math.floor(cell * 0.14)
                for k = 0, cell - 2 * a - w do
                    bb:paintRect(cx + a + k, cy + cell - a - w - k, w, w, ink)
                end
            end
        elseif g.notes[i] ~= 0 then
            local edge = math.max(2, Style.px(3)) -- away from the thick lines
            local sub = (cell - 2 * edge) / 3
            for d = 1, 9 do
                if S.hasNote(g, i, d) then
                    centered(bb, tostring(d), f_note, ink, cx + edge + math.floor((d - 1) % 3 * sub),
                        cy + edge + math.floor(math.floor((d - 1) / 3) * sub), math.ceil(sub), math.ceil(sub))
                end
            end
        end
    end
    self:paintGrid(bb, bx, by, 9, 3)
end

function GameScreen:paintSchulte(bb, x, y)
    local c, g, S = self.c, self.game, self.S
    local n = S.SIZE
    local bx, by, cell = x + self.board.x, y + self.board.y, self.cell
    local face = pxface(self.bold, cell * 0.42)
    if g.state == "running" or g.state == "done" then
        for i = 1, n * n do
            local cx, cy = bx + (i - 1) % n * cell, by + math.floor((i - 1) / n) * cell
            local found = S.found(g, i) -- found ones are grey, with the number legible
            if found then bb:paintRect(cx, cy, cell, cell, c.placeholder) end
            centered(bb, tostring(g.cells[i]), face, c.text, cx, cy, cell, cell)
        end
    end
    if self.miss and g.state == "running" then -- the last tap was wrong: thick frame and a stroke in the cell
        local cx, cy = bx + (self.miss - 1) % n * cell, by + math.floor((self.miss - 1) / n) * cell
        local w, a = math.max(2, Style.px(2)), math.floor(cell * 0.14)
        bb:paintBorder(cx, cy, cell, cell, 3 * w, c.text, 0)
        for k = 0, cell - 2 * a - w do bb:paintRect(cx + a + k, cy + cell - a - w - k, w, w, c.text) end
    end
    self:paintGrid(bb, bx, by, n, n)
end

-- ---------------------------------------------------------------- taps
local function inside(r, p) return p.x >= r.x and p.x < r.x + r.w and p.y >= r.y and p.y < r.y + r.h end

--- `cells`: only these cells and the status line changed (the rest of the screen does not move).
function GameScreen:refresh(cells)
    if not cells then return UIManager:setDirty(self, function() return "ui", self.dimen end) end
    local n, side = self.kind == "sudoku" and 9 or self.S.SIZE, self.cell
    local head = Geom:new{ x = 0, y = 0, w = self.dimen.w, h = self.top }
    UIManager:setDirty(self, function() return "ui", head end)
    for _, i in ipairs(cells) do
        local r = Geom:new{ x = self.board.x + (i - 1) % n * side, y = self.board.y + math.floor((i - 1) / n) * side,
            w = side, h = side }
        UIManager:setDirty(self, function() return "ui", r end)
    end
end

function GameScreen:onTapGame(_, ges)
    local p = ges and ges.pos
    if not p then return true end
    local ok, err = pcall(function()
        if inside(self.board, p) then
            local col = math.floor((p.x - self.board.x) / self.cell)
            local row = math.floor((p.y - self.board.y) / self.cell)
            if self.kind == "sudoku" then self:tapCell(row * 9 + col + 1) else self:tapSchulte(row * self.S.SIZE + col + 1) end
            return
        end
        for _, b in ipairs(self.buttons) do
            if inside(b, p) then self:press(b.action); return end
        end
    end)
    if not ok then require("logger").warn("Repouso: jogo:", err) end
    return true
end

function GameScreen:tapCell(i)
    self.check_msg = nil
    self.sel = (self.sel == i) and nil or i
    self:refresh()
end

function GameScreen:press(a)
    if a.close then return self:onClose() end
    if self.kind == "sudoku" then return self:pressSudoku(a) end
    local S, g = self.S, self.game
    if a.new then
        self.game, self.record = S.new(), nil
        S.start(self.game, now())
    elseif a.toggle then
        if g.state == "running" then S.pause(g, now())
        elseif g.state == "done" then self.game, self.record = S.new(), nil; S.start(self.game, now())
        else S.start(g, now()) end
    end
    self.miss = nil
    self:layout()
    self:refresh()
end

function GameScreen:tapSchulte(i)
    local S, g = self.S, self.game
    local res = S.tap(g, i, now())
    if res == "done" then
        local best, rec = S.best(g, tonumber(self:get("schulte_best")))
        if rec then self:set("schulte_best", best) end
        self.record = rec
        self:layout()
    end
    if not res then return end
    local before = self.miss
    self.miss = res == "wrong" and i or nil
    if res == "done" then return self:refresh() end
    local cells = { i }
    if before and before ~= i then cells[2] = before end
    self:refresh(cells)
end

function GameScreen:pressSudoku(a)
    local S, g = self.S, self.game
    if S.solved(g) and not a.new then return end -- done: only Novo or Fechar
    self.check_msg = nil
    if a.notes then
        self.notes_mode = not self.notes_mode
    elseif a.undo then
        local i = S.undo(g)
        if i then self.sel, self.wrong = i, {}; self:changedGame() end
    elseif a.check then
        self.wrong = S.wrong(g)
        g.checks = (g.checks or 0) + 1
        self.check_msg = #self.wrong == 0 and T("Tudo certo até aqui")
            or string.format(T("Erradas: %d, com um traço"), #self.wrong)
    elseif a.new then
        return self:chooseLevel()
    elseif not self.sel or S.isGiven(g, self.sel) then
        self.check_msg = T("Toque antes numa casa vazia")
    else
        local changed
        if a.erase then changed = S.clear(g, self.sel)
        elseif a.digit then
            changed = self.notes_mode and S.toggleNote(g, self.sel, a.digit) or (not self.notes_mode and S.place(g, self.sel, a.digit))
        end
        if changed then self.wrong = {} end
        if S.solved(g) then self:won() elseif changed then self:changedGame() end
    end
    self:refresh()
end

function GameScreen:chooseLevel()
    local dlg
    if self.moves > 0 then self:changedGame(true) end
    local function pick(level)
        UIManager:close(dlg)
        self:set("sudoku_level", level)
        self.game = self.S.newGame(level)
        self.finished = nil -- after solving one, the new one is also saved
        self.sel, self.wrong, self.notes_mode, self.check_msg = nil, {}, false, nil
        self.opened_at = now()
        self:set("sudoku_save", nil)
        self:changedGame(true)
        UIManager:setDirty(self, "full")
    end
    local Popup = require("repouso_popup")
    dlg = Popup.dialog(self.plugin, {
        title = T("Novo Sudoku: quantos números dados?"),
        buttons = {
            { { text = T("Fácil · 42"), callback = function() pick("easy") end } },
            { { text = T("Médio · 35"), callback = function() pick("medium") end } },
            { { text = T("Difícil · 29"), callback = function() pick("hard") end } },
            { { text = T("Cancelar"), callback = function() UIManager:close(dlg) end } },
        },
    })
    UIManager:show(dlg)
end

function GameScreen:won()
    local g = self.game
    self:countTime()
    local mins = math.max(1, math.floor(g.elapsed / 60 + 0.5))
    local key = "sudoku_best_" .. g.level
    local best = tonumber(self:get(key))
    local rec = not best or g.elapsed < best
    if rec then self:set(key, math.floor(g.elapsed)) end
    self:set("sudoku_save", nil)
    self.finished = true
    self:dropRun()
    UIManager:show(require("ui/widget/infomessage"):new{ timeout = 4,
        text = string.format(T("Resolvido em %d min."), mins) .. (rec and (" " .. T("Seu melhor tempo neste nível.")) or "") })
end

--- Saves the Sudoku (if unfinished) and closes, with a full refresh.
function GameScreen:onClose()
    self:store()
    self.closed = true
    UIManager:close(self)
    UIManager:setDirty(nil, "full")
    return true
end

-- closed from outside (KOReader quitting): what was left to save
function GameScreen:onCloseWidget()
    if self.kind == "sudoku" and not self.closed then self:store() end
end

-- before sleeping, the Sudoku is saved; time asleep does not count
function GameScreen:onSuspend()
    if self.kind == "sudoku" then self:store()
    elseif self.game then pcall(self.S.pause, self.game, now()) end
end
function GameScreen:onResume() self.opened_at = now() end

--- Opens a game. `kind`: "sudoku" or "schulte".
function Games.open(plugin, kind)
    local scr = GameScreen:new{ plugin = plugin, kind = kind == "schulte" and "schulte" or "sudoku" }
    UIManager:show(scr, "full")
    return scr
end

require("repouso_safe").paint(GameScreen, "jogo")

return Games
