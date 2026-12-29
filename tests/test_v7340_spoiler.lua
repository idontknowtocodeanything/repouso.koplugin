-- 7.34: the characters never tell anything from beyond the page being read, whatever X-Ray's
-- own setting, the way its analysis was made, or a step back in the book.
local T = require("testlib")
require("stubs")
local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
local real_reading = plug.isReading
plug.isReading = function() return true end

local here, pages = 50, 100
local function chapterOf(p) return math.floor((p - 1) / 10) + 1 end -- ten pages each: page 50 is chapter 5
local function gate(p) return { chapter_index = chapterOf(p), page_hint = p } end
local function state(p, text, role) local g = gate(p); g.description, g.role = text, role; return g end
-- as X-Ray does it: "full book" opens everything
local function full(x) return x.ai_helper.settings.spoiler_setting == "full_book" end
local X = {}
function X:getCurrentDocPage() return here end
function X:getCurrentChapterIndex(p) return chapterOf(p or here) end
function X:isEntityVisibleAtCurrentPosition(c, _, page)
    return full(self) or not c.visible_from or c.visible_from.page_hint <= page
end
function X:resolveEntityState(c, _, page)
    if full(self) and c.states then local s = c.states[#c.states]; return s.role, nil, s.description end
    local best
    for _, s in ipairs(c.states or {}) do if s.page_hint <= page then best = s end end
    return best and best.role or c.role, nil, best and best.description or c.description
end
function X:getDisplayName(c, page)
    local n = c.name
    for _, h in ipairs(c.name_history or {}) do if full(self) or not h.from or h.from.page_hint <= page then n = h.name end end
    return n
end
local function book(list, setting, reach)
    plug.ui = { document = { file = "/l/livro.epub", getPageCount = function() return pages end },
        getCurrentPage = function() return here end, menu = plug.ui.menu,
        xray = setmetatable({ characters = list, book_data = { last_fetch_page = reach },
            ai_helper = { settings = { spoiler_setting = setting } } }, { __index = X }) }
    Main._xray_people = nil
    local out = {}
    for _, p in ipairs(plug:prepareXrayPeople() or {}) do out[#out + 1] = p.name .. "=" .. tostring(p.desc) end
    return table.concat(out, "|")
end
local ana = { name = "Ana", visible_from = gate(12), role = "FIM", description = "FIM: é a culpada.",
    states = { state(12, "Vizinha da casa azul."), state(35, "Guarda as cartas."), state(80, "FIM: é a culpada.") } }
local bento = { name = "Bento", visible_from = gate(70), states = { state(70, "FIM: volta da guerra.") } }
local solto = { name = "Solto", role = "FIM", description = "FIM: morre." }

T.suite("7.34: personagens sem spoiler")
T.eq(book({ ana, bento, solto }, "spoiler_free", 90), "Ana=Guarda as cartas.", "análise adiantada: só o que já foi lido")
T.eq(book({ ana, bento, solto }, "full_book", 100), "Ana=nil", "livro inteiro: só o nome de quem já apareceu")
T.eq(plug.ui.xray.ai_helper.settings.spoiler_setting, "full_book", "o ajuste do X-Ray não muda")
T.eq(book({ ana, bento, solto }, "spoiler_free", 50), "Ana=nil", "diz que leu até aqui, mas fala do fim: não confia")
T.eq(book({ { name = "Solto", description = "Carteiro." } }, "spoiler_free", 50), "Solto=Carteiro.",
    "analisado só até aqui: tudo o que ele diz já foi lido")
T.eq(book({ solto }, "spoiler_free", nil), "", "sem saber até onde foi a análise: nada")
T.eq(book({ { name = "Davi", visible_from = gate(44), states = { state(44, "FIM do capítulo.") } } }, "spoiler_free", 90), "Davi=nil",
    "do capítulo em curso, analisado até o fim: só o nome")
local prov = gate(41); prov.provisional = true
T.eq(book({ { name = "Eva", visible_from = prov, states = { state(41, "x") } } }, "spoiler_free", 90), "",
    "lugar ainda provisório: espera")
T.eq(book({ { name = "O Conde", visible_from = gate(5), name_history = { { name = "O viajante" }, { name = "O Conde", from = gate(88) } },
    states = { state(5, "Chega à vila.") } } }, "full_book", 90), "O viajante=nil", "quem só depois se revela: o nome de agora")
for _, kind in ipairs({ "spoiler_free", "full_book" }) do
    for at = 1, 100 do
        here = at
        local s = book({ ana, bento, solto }, kind, 100)
        -- (each chapter ends at a multiple of 10: its text is good from the next page on)
        if s:find("culpada") and at < 81 or s:find("volta") and at < 71 or s:find("Bento") and at < 70
            or s:find("cartas") and at < 41 or s:find("Solto") and at < 100 or kind == "full_book" and s:find("FIM") then
            T.ok(false, kind .. ", página " .. at .. ": " .. s)
        end
    end
end
T.ok(true, "página a página, nos dois modos")

T.suite("7.34: voltar no livro esconde a lista feita mais adiante")
here = 50; book({ ana }, "spoiler_free", 90)
T.ok(plug:xrayPeopleFor("screensaver") and Main.xrayReady(plug, "/l/livro.epub"), "na página em que foi feita")
here = 30
T.eq(plug:xrayPeopleFor("screensaver"), nil, "atrás dela: nada na tela de descanso")
T.eq(Main.xrayReady(plug, "/l/livro.epub"), nil, "nem na janela do livro e em Dos seus plugins")
here = 50; pages = 180
T.eq(plug:xrayPeopleFor("screensaver"), nil, "outra letra, outras páginas: espera a lista nova")
pages = 100
plug.ui.document.getPageFromXPointer = function() return 95 end
plug.ui.xray.book_data = { last_fetch_page = 40, last_fetch_xpointer = "/p" }
plug.ui.xray.characters = { solto }
T.eq(plug:prepareXrayPeople(), nil, "o alcance da análise vale nas páginas de hoje")
plug.isReading = real_reading
Main._xray_people, Main._xray_status, Main._xray_status_file, Main._xray_chap_key = nil, nil, nil, nil
