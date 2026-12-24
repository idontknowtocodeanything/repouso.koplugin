-- 7.14.1: selecionar texto na leitura, como no KOReader.
-- Com KOREADER_SRC, as contas da marca são as da TextBoxWidget de verdade.
local T = require("testlib")
local S = require("stubs")
local Select = require("repouso_textselect")
local Popup = require("repouso_popup")

-- a TextBoxWidget do KOReader, só as funções da seleção (letras de 10 px, linhas de 20)
local real = {}
local src = os.getenv("KOREADER_SRC")
local f = src and io.open(src .. "/frontend/ui/widget/textboxwidget.lua")
if f then
    local code = f:read("*a"); f:close()
    local env = setmetatable({ TextBoxWidget = real, Geom = { new = function(_, o) return o end } }, { __index = _G })
    env.FIND_START, env.FIND_END = 1, 2
    env.util = {
        splitToChars = function(s) local o = {}; for ch in s:gmatch(".") do o[#o + 1] = ch end return o end,
        splitToWords = function(s) local o = {}; for w, sp in s:gmatch("(%S*)(%s*)") do if w ~= "" then o[#o + 1] = w end; if sp ~= "" then o[#o + 1] = sp end end return o end,
    }
    for name, body in code:gmatch("\nfunction TextBoxWidget:([%w_]+)(%b().-\nend)\n") do
        if name:match("Highlight") or name:match("^_findWordEdge$") or name:match("^_getLine") then
            local fn = loadstring("return function(self, " .. body:sub(2):gsub("^%)", "_)"))
            if fn then setfenv(fn, env); pcall(function() real[name] = fn() end) end
        end
    end
end
local drawn = 0
local function box(y, lines)
    local b = setmetatable({ dimen = { x = 20, y = y, w = 400, h = #lines * 20 }, width = 400, line_height_px = 20, virtual_line_num = 1,
        lines_per_page = #lines, charlist = {}, char_width = {}, idx_pad = {}, vertical_string_list = {}, alignment = "left", para_direction_rtl = false }, { __index = real })
    for i, l in ipairs(lines) do
        b.vertical_string_list[i] = { offset = #b.charlist + 1, end_offset = #b.charlist + #l, width = #l * 10 }
        for ch in l:gmatch(".") do b.charlist[#b.charlist + 1] = ch; b.char_width[ch] = 10 end
    end
    b.charpos = 1
    function b._updateLayout() drawn = drawn + 1 end
    if not real.updateHighlight then -- sem a fonte do KOReader: a letra debaixo do dedo
        function b:updateHighlight()
            if not self.hold_start_pos then
                local had = self.highlight_start_idx ~= nil
                self.highlight_start_idx, self.highlight_end_idx, self.highlight_rects = nil, nil, nil
                return had
            end
            local function at(p)
                local l = self.vertical_string_list[math.max(1, math.min(#lines, math.ceil(p.y / 20)))]
                return math.min(l.end_offset, l.offset + math.floor(p.x / 10))
            end
            local i, j = at(self.hold_start_pos), at(self.hold_end_pos)
            if i > j then i, j = j, i end
            while i > 1 and self.charlist[i - 1] ~= " " do i = i - 1 end
            while j < #self.charlist and self.charlist[j + 1] ~= " " do j = j + 1 end
            local same = i == self.highlight_start_idx and j == self.highlight_end_idx
            self.highlight_start_idx, self.highlight_end_idx = i, j
            self.highlight_rects = { { x = 0, y = 0, w = 10, h = #lines * 20 } }
            return not same
        end
    end
    return b
end

T.suite("seleção no próprio texto")
local a, m, z = box(100, { "primeira linha aqui ", "e a segunda" }), box(160, { "meio inteiro" }), box(200, { "ultimo paragrafo" })
local page = { a, { dimen = { w = 0, h = 20 } }, { m }, z }
local p = { colors = {} }
T.ok(Select.start(p, page, { x = 125, y = 110 }), "começa em cima de uma palavra")
T.eq(Select.finish(p, { x = 125, y = 110 }), "linha", "sem arrastar: a palavra")
T.ok(a.highlight_rects and #a.highlight_rects > 0, "a palavra fica marcada depois de soltar")
Select.clear(p)
T.ok(a.highlight_rects == nil and p._selection == nil, "desmarca")
Select.start(p, page, { x = 125, y = 110 })
Select.pan(p, { x = 60, y = 165 })
Select.pan(p, { x = 50, y = 210 })
T.eq(Select.finish(p, { x = 50, y = 210 }), "linha aqui e a segunda\nmeio inteiro\nultimo", "arrastar passa de um parágrafo para o outro")
local y0, y1 = Select.extent(p)
T.ok(y0 == 100 and y1 == 220, "o alto e o pé do trecho, para o lugar do menu")
Select.clear(p)
Select.start(p, page, { x = 50, y = 210 })
Select.pan(p, { x = 125, y = 110 })
T.eq(Select.finish(p, { x = 125, y = 110 }), "linha aqui e a segunda\nmeio inteiro\nultimo", "de baixo para cima dá no mesmo")
Select.clear(p)
Select.start(p, page, { x = 125, y = 110 })
Select.pan(p, { x = 50, y = 210 }); Select.pan(p, { x = 125, y = 110 })
T.eq(Select.finish(p), "linha", "voltar o dedo encolhe o trecho")
T.ok(m.highlight_rects == nil and z.highlight_rects == nil, "e desmarca os outros parágrafos")
Select.clear(p)
local n = drawn
Select.start(p, page, { x = 125, y = 110 }); local one = drawn - n
for _ = 1, 20 do Select.pan(p, { x = 126, y = 111 }) end
T.eq(drawn - n, one, "o dedo parado na mesma palavra não redesenha nada")
Select.clear(p)
T.ok(not Select.start(p, page, { x = 300, y = 700 }) and Select.finish(p) == nil, "fora do texto: nada")

T.suite("o menu ao lado do trecho")
local shown
local BD = package.loaded["ui/widget/buttondialog"] or require("ui/widget/buttondialog")
local build = Popup.build
Popup.build = function() end
local pop = Popup:new{ title = "T", pages = { page }, text_select = true, keep_pages = true }
Popup.build = build
pop.pages = { page }
pop:onHoldStartText(nil, { pos = { x = 125, y = 110 } })
pop:onHoldPanText(nil, { pos = { x = 50, y = 210 } })
pop:onHoldReleaseText(nil, { pos = { x = 50, y = 210 } })
shown = pop._select_dialog
T.ok(shown and shown.modal and #shown.buttons[1] == 2 and shown.buttons[1][1].text == "Copiar", "duas ações por linha, acima da leitura")
T.ok(not pop._more, "a página não sai da tela")
shown.getContentSize = function() return { w = 500, h = 120 } end
local at, down = shown.anchor()
T.ok(at.y > 220 and down, "abre embaixo do trecho")
shown.getContentSize = function() return { w = 500, h = 2000 } end
T.eq(shown.anchor(), nil, "sem lugar embaixo nem em cima: no meio")
shown.tap_close_callback()
T.ok(a.highlight_rects == nil and pop._selection == nil, "toque fora: desmarca")
pop:onHoldStartText(nil, { pos = { x = 125, y = 110 } })
pop:onHoldReleaseText(nil, { pos = { x = 125, y = 110 } })
pop._select_dialog.buttons[1][1].callback()
T.ok(Popup.clipboard == "linha" and pop._selection == nil, "Copiar copia e desmarca")
T.ok(BD ~= nil and S ~= nil, "fim")
T.eq(real.updateHighlight ~= nil, f ~= nil, "com a fonte do KOReader, as contas são as dele")
