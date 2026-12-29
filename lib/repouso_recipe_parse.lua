--[[--
7.26: from a site page (or a text) to a recipe. Text only, no network.

Almost every recipe site carries, hidden in the page, the recipe in JSON-LD
(schema.org/Recipe), the same one search engines read. The name,
ingredients and steps come from it; from the rest of the page, only what is missing on two sites:

- TudoGostoso: the ingredient groups (Massa, Cobertura) are only in the HTML;
- Panelinha: the yield and time are only in the HTML.

Recipe: { title, yield, time_min, site, url, intro,
  ingredients = { {group, items} }, steps = { {group, items} } }.
A page may come with anything: everything here has a size limit, reads
forward only once and returns plain text, never HTML.
]]
local RSS = require("repouso_rss")

local Parse = {
    MAX_JSON = 512 * 1024, MAX_DEPTH = 40, MAX_BLOCKS = 40, MAX_NODES = 3000,
    MAX_INGREDIENTS = 120, MAX_STEPS = 100, MAX_ITEM = 400, MAX_STEP = 1200, MAX_GROUPS = 20,
    MAX_RAW = 40 * 1024, MAX_URL = 2000, MAX_LIST = 1000,
}

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
--- Cuts at up to `n` bytes without splitting an accented letter.
function Parse.cut(s, n)
    if #s <= n then return s end
    while n > 0 do
        local b = s:byte(n + 1)
        if b < 0x80 or b >= 0xC0 then break end
        n = n - 1
    end
    return s:sub(1, n)
end

local function validUtf8(s)
    local pos = s:find("[\128-\255]")
    while pos do
        local b = s:byte(pos)
        local n = b >= 0xC2 and b <= 0xDF and 1 or b >= 0xE0 and b <= 0xEF and 2 or b >= 0xF0 and b <= 0xF4 and 3
        if not n then return false end
        for i = 1, n do
            local c = s:byte(pos + i)
            if not c or c < 0x80 or c > 0xBF then return false end
        end
        pos = s:find("[\128-\255]", pos + n + 1)
    end
    return true
end

--- UTF-8 text; what is not, is read as Latin-1 (old pages).
function Parse.utf8(s)
    if validUtf8(s) then return s end
    return (s:gsub("[\128-\255]", function(c)
        local b = c:byte()
        return string.char(0xC0 + math.floor(b / 64), 0x80 + b % 64)
    end))
end

-- block end becomes line end: steps in a single block do not stick together
local BLOCK = { li = true, p = true, div = true, tr = true, h1 = true, h2 = true, h3 = true, h4 = true }

--- HTML (even double-escaped, as on TudoGostoso) → plain text, in lines.
function Parse.clean(v)
    if type(v) ~= "string" and type(v) ~= "number" then return "" end
    local s = Parse.cut(Parse.utf8(tostring(v)), 64 * 1024)
    for _ = 1, 3 do
        local t = RSS.decode(s)
        if t == s then break end
        s = t
    end
    s = s:gsub("<(/?)(%a+)", function(a, b) return "<" .. a .. b:lower() end)
    s = s:gsub("</(%a%w*)%s*>", function(n) return BLOCK[n] and "\n" or nil end)
    s = RSS.plain(s)
    s = s:gsub("\194\160", " "):gsub("\194\173", "") -- non-breaking space and soft hyphen
        :gsub("\226\128[\139-\143\170-\174]", ""):gsub("\226\129[\160-\175]", ""):gsub("\239\187\191", "")
        :gsub("[%z\1-\9\11-\31\127]", " "):gsub(" +", " ")
        :gsub(" ?\n ?", "\n"):gsub("\n+", "\n")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function line(v, max) return Parse.cut(Parse.clean(v):gsub("\n", " "), max or Parse.MAX_ITEM) end

local FOLD = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o",
    ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n", ["Á"] = "a", ["À"] = "a",
    ["Â"] = "a", ["Ã"] = "a", ["É"] = "e", ["Ê"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ô"] = "o", ["Õ"] = "o",
    ["Ú"] = "u", ["Ü"] = "u", ["Ç"] = "c", ["Ñ"] = "n",
}
local function fold(s) return (s:gsub("\195[\128-\191]", FOLD):lower()) end
Parse.fold = fold

--- "PT1H30M", "1h30", "Até 40 min", "2 horas" → minutes (nil: does not say).
function Parse.minutes(v)
    if type(v) ~= "string" then return nil end
    local s = fold(line(v, 60))
    local n
    if s:match("^p[%dt]") then
        local day, rest = s:match("^p([^t]*)t?(.*)$")
        n = (tonumber(day:match("([%d%.]+)d")) or 0) * 1440 + (tonumber(rest:match("([%d%.]+)h")) or 0) * 60
            + (tonumber(rest:match("([%d%.]+)m")) or 0)
    else
        -- 7.32: "2,5 horas", "1 1/2 hora", "1 hora e meia" and "meia hora"
        s = s:gsub("½", " 1/2"):gsub("¼", " 1/4"):gsub("¾", " 3/4")
        s = s:gsub("(%d*)%s*(%d)/([2-9])(%s*h)", function(w, a, b, u) return (tonumber(w) or 0) + a / b .. u end)
        s = s:gsub("(%d+),(%d+%s*h)", "%1.%2"):gsub("half an hour", "0.5 h"):gsub("meia hora", "0.5 h"):gsub("media hora", "0.5 h")
        local h, m = s:match("(%d+%.?%d*)%s*h%a*%s*e?%s*(%d*)")
        if h and (s:find("hora?s? [ey] me[di]") or s:find("hours? and a half")) then h = h + 0.5 end
        m = tonumber(m) or tonumber(s:match("(%d+)%s*m[i%s]") or s:match("(%d+)%s*m$") or s:match("(%d+)%s*'"))
        n = (tonumber(h) or 0) * 60 + (m or 0)
    end
    n = math.floor(n + 0.5)
    return n > 0 and n <= 10080 and n or nil
end

---------------------------------------------------------------------------
-- Addresses
---------------------------------------------------------------------------
local TRACK = { "^utm_", "^fbclid$", "^gclid$", "^igshid$", "^mc_", "^ref$", "^share" }

--- The address without the #fragment and without what apps tack on when sharing.
function Parse.tidyUrl(url)
    local base, query = url:gsub("#.*$", ""):match("^([^?]*)%??(.*)$")
    local keep = {}
    for part in query:gmatch("[^&]+") do
        local name, skip = part:match("^[^=]*"):lower(), false
        for _, p in ipairs(TRACK) do skip = skip or name:find(p) ~= nil end
        if not skip then keep[#keep + 1] = part end
    end
    return base .. (#keep > 0 and "?" .. table.concat(keep, "&") or "")
end

function Parse.host(url)
    return (tostring(url or ""):match("^%a+://([^/?#]*)") or ""):lower():gsub("^.*@", ""):gsub(":%d*$", "")
        :gsub("^www%.", ""):gsub("^m%.", ""):gsub("^amp%.", "")
end

--- The same recipe, from phone, computer or with trackers: the same key.
--- nil: not the address of a page, has user and password, or is too long.
function Parse.key(url)
    if type(url) ~= "string" or #url > Parse.MAX_URL or not url:match("^https?://[^/?#@]+") then return nil end
    if url:match("^%a+://[^/?#]*@") then return nil end
    local rest = Parse.tidyUrl(url):match("^%a+://[^/?]*(.*)$"):gsub("/+$", ""):gsub("/+%?", "?")
    return Parse.host(url) .. rest
end

local SITES = { ["tudogostoso.com.br"] = "TudoGostoso", ["panelinha.com.br"] = "Panelinha" }
function Parse.site(url)
    local h = Parse.host(url)
    return SITES[h] or (h ~= "" and h) or nil
end

--- ".../receita/23-bolo-de-fuba.html" → "Bolo de fuba" (until the page says the name).
function Parse.slugTitle(url)
    local s = (Parse.tidyUrl(tostring(url or "")):match("^%a+://[^/?]+/([^?]*)") or ""):gsub("/+$", ""):match("[^/]*$")
    s = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
        :gsub("%.%a+$", ""):gsub("^%d+%-", ""):gsub("[%-_+]+", " ")
    s = line(s, 100)
    if #s < 3 or not s:find("%a%a") then return Parse.site(url) end
    return (s:gsub("^%l", string.upper))
end

--- What the phone sent: the address (or nil) and the rest of the text.
--- "Bolo de fubá - https://site/x?utm_source=y" → "https://site/x", "Bolo de fubá".
function Parse.link(text)
    text = tostring(text or "")
    local a, b = text:find("[Hh][Tt][Tt][Pp][Ss]?://[^%s<>\"'%]|]+")
    if not a then return nil, text end
    if b - a > Parse.MAX_URL then return text:sub(a, b), text:sub(1, a - 1) .. "\n" .. text:sub(b + 1) end
    local url = text:sub(a, b)
    -- the sentence punctuation is not part of the address; ")" only if not opened inside it
    url = url:gsub("[%.,;:!]+$", "")
    if not url:find("(", 1, true) then url = url:gsub("%).*$", "") end
    url = url:gsub("^%a+", string.lower)
    return Parse.tidyUrl(url), text:sub(1, a - 1) .. "\n" .. text:sub(b + 1)
end

---------------------------------------------------------------------------
-- Groups (Massa, Recheio…) and items
---------------------------------------------------------------------------
local sectionOf

local function newGroups(max, max_len)
    local g, list, n = {}, { { items = {} } }, 0
    function g.group(name)
        name = name and name ~= "" and Parse.cut(name, 60) or nil
        if name and sectionOf(name) then name = nil end -- "Modo de preparo" is not a group
        local last = list[#list]
        if #last.items == 0 then last.group = name
        elseif last.group ~= name and #list < Parse.MAX_GROUPS then list[#list + 1] = { group = name, items = {} } end
    end
    function g.add(s)
        while s ~= "" and n < max do
            local part = s
            if #s > max_len then -- an endless step becomes more than one, cut between sentences
                part = Parse.cut(s, max_len)
                local at = part:match("^.*[%.!?;]() ") or part:match("^.*()%s")
                if at and at > max_len / 3 then part = s:sub(1, at - 1) end
            end
            s = s:sub(#part + 1):gsub("^%s+", "")
            n = n + 1
            table.insert(list[#list].items, part)
        end
        g.cut = g.cut or s ~= "" -- past the limit: the rest was left out
    end
    function g.done()
        if #list[#list].items == 0 then list[#list] = nil end
        return list
    end
    function g.count() return n end
    return g
end

local function unbullet(s)
    local t = s:gsub("^[%-%*+]%s+", ""):gsub("^•%s*", ""):gsub("^▢%s*", ""):gsub("^☐%s*", ""):gsub("^–%s+", "")
    return (t:gsub("^%[[ xX]?%]%s*", ""))
end

--- "Massa:" alone on the line is the name of a group.
local function heading(s)
    local h = s:match("^(.-)%s*:$")
    return h and h ~= "" and #h <= 60 and not h:match("^%d") and h or nil
end

local function unnumber(s)
    local low = fold(s)
    local _, e = low:find("^pas[so]o?%s+%d+%s*[:%.%-%)]*%s*") -- "Passo 1:", "Paso 1"
    if not e then _, e = low:find("^step%s+%d+%s*[:%.%-%)]*%s*") end
    if e and #low == #s then return s:sub(e + 1) end
    return (s:gsub("^%d+%s*[%.%)%-:]%s+", ""):gsub("^%d+%s*º%s+", ""))
end

local function addIngredient(g, s)
    s = unbullet(s)
    local h = heading(s)
    if h then g.group(h) else g.add(s) end
end

local function addStep(g, s)
    s = unnumber(unbullet(s))
    local h = heading(s)
    if h then g.group(h) else g.add(s) end
end

--- "1. Bata… 2. Asse…" on a single line → one line per step.
local function splitNumbered(s)
    if not s:match("^%s*1%s*[%.%)]%s") then return { s } end
    local out, pos, n = {}, 1, 1
    while true do
        local a = s:find("%s" .. (n + 1) .. "%s*[%.%)]%s", pos)
        if not a then break end
        out[#out + 1] = s:sub(pos, a - 1)
        pos, n = a + 1, n + 1
    end
    out[#out + 1] = s:sub(pos)
    return out
end

local function addStepText(g, text)
    local lines = {}
    for l in text:gmatch("[^\n]+") do lines[#lines + 1] = l end
    if #lines == 1 then lines = splitNumbered(lines[1]) end
    for _, l in ipairs(lines) do addStep(g, (l:gsub("^%s+", ""))) end
end

---------------------------------------------------------------------------
-- JSON-LD
---------------------------------------------------------------------------
--- Too deep? The JSON reader in C could overflow the stack.
function Parse.tooDeep(s)
    local pos, depth = 1, 0
    while true do
        local a = s:find('[%[%]{}"]', pos)
        if not a then return false end
        local c = s:byte(a)
        if c == 34 then -- skips the quoted text
            local p = a + 1
            while true do
                p = s:find('["\\]', p)
                if not p then return false end
                if s:byte(p) == 34 then break end
                p = p + 2
            end
            a = p
        elseif c == 91 or c == 123 then
            depth = depth + 1
            if depth > Parse.MAX_DEPTH then return true end
        else
            depth = depth - 1
        end
        pos = a + 1
    end
end

local function decodeJson(s)
    if #s > Parse.MAX_JSON then return nil end
    -- line breaks inside texts are common and JSON does not accept them (the
    -- consecutive spaces become one: otherwise, searches to the end restart at each)
    s = Parse.utf8(s):gsub("%c", " "):gsub("  +", " "):gsub("^%s*<!%-%-", ""):gsub("%-%->%s*$", "")
        :gsub("^%s*/?/?%s*<!%[CDATA%[", ""):gsub("/?/?%s*%]%]>%s*$", ""):match("^.*[%]}]")
    if not s then return nil end
    if Parse.tooDeep(s) then return nil end
    return require("repouso_http").decodeJSON(s)
end

--- The <script type="application/ld+json"> blocks, read once, forward.
local function ldBlocks(html)
    local out, pos = {}, 1
    while #out < Parse.MAX_BLOCKS do
        local a = html:find("<[Ss][Cc][Rr][Ii][Pp][Tt]", pos)
        local e = a and html:find(">", a, true)
        if not e then break end
        local c = html:find("</[Ss][Cc][Rr][Ii][Pp][Tt]", e + 1)
        if not c then break end
        if e - a < 1000 and html:sub(a, e):lower():find("ld+json", 1, true) then
            out[#out + 1] = html:sub(e + 1, c - 1)
        end
        pos = c + 8
    end
    return out
end

local function hasType(node, name)
    local t = node["@type"]
    if type(t) == "string" then return t:match("[^/#:]*$") == name end
    for _, x in ipairs(type(t) == "table" and t or {}) do
        if type(x) == "string" and x:match("[^/#:]*$") == name then return true end
    end
    return false
end

local function findRecipe(root)
    local nodes = 0
    local function walk(node, depth)
        nodes = nodes + 1
        if type(node) ~= "table" or depth > 8 or nodes > Parse.MAX_NODES then return nil end
        if hasType(node, "Recipe") and (node.recipeIngredient or node.ingredients or node.recipeInstructions) then
            return node
        end
        for _, x in ipairs(node) do
            local r = walk(x, depth + 1)
            if r then return r end
        end
        for _, k in ipairs({ "@graph", "mainEntity", "mainEntityOfPage", "hasPart" }) do
            local r = node[k] and walk(node[k], depth + 1)
            if r then return r end
        end
    end
    return walk(root, 0)
end

local function readSteps(node, g, named, depth)
    if type(node) == "string" then return addStepText(g, Parse.clean(node)) end
    if type(node) ~= "table" or depth > 8 then return end
    if node[1] ~= nil then
        if #node == 1 and type(node[1]) == "table" and type(node[1].text) == "string" then -- the whole recipe in one step
            return addStepText(g, Parse.clean(node[1].text))
        end
        for i, x in ipairs(node) do
            if i > Parse.MAX_LIST or g.count() >= Parse.MAX_STEPS then break end
            readSteps(x, g, named, depth + 1)
        end
        return
    end
    local inner = node.itemListElement or node.steps
    if hasType(node, "HowToSection") then
        g.group(line(node.name, 60))
        return readSteps(inner or node.text, g, false, depth + 1)
    end
    if type(node.item) == "table" then return readSteps(node.item, g, named, depth + 1) end
    if type(node.text) == "string" then
        if named and type(node.name) == "string" then g.group(line(node.name, 60)) end
        return addStep(g, line(node.text, 16384))
    end
    if inner and hasType(node, "HowToStep") then -- Panelinha: the text is one level down
        local parts = {}
        for _, x in ipairs(type(inner) == "table" and (inner[1] ~= nil and inner or { inner }) or {}) do
            local t = line(type(x) == "table" and (x.text or x.name) or x, 16384)
            if t ~= "" then parts[#parts + 1] = t end
        end
        return addStep(g, table.concat(parts, " "))
    end
    if inner then return readSteps(inner, g, named, depth + 1) end
    if type(node.name) == "string" then addStep(g, line(node.name, 16384)) end
end

--- TudoGostoso: the group titles, in the order the ingredients appear on the
--- page. Only valid if the ingredients are exactly the same as in JSON-LD.
local function tudoGostosoGroups(html, items)
    local out, pos, n = {}, 1, 0
    for _ = 1, 400 do
        local a, b, what = html:find("recipe%-ingredients%-(%a[%a%-]*)", pos)
        if not a then break end
        pos = b + 1
        if what == "subtitle" or what == "item-label" then
            local e = html:find(">", b, true)
            local c = e and html:find("</", e, true)
            if not c or c - e > 2000 then return nil end
            local text = line(html:sub(e + 1, c - 1))
            if what == "subtitle" then
                out[n + 1] = text
            else
                n = n + 1
                if items[n] ~= text then return nil end
            end
            pos = c
        end
    end
    return n == #items and next(out) and out or nil
end

local function attr(html, name)
    local _, e = html:find(name .. "=", 1, true)
    if not e then return nil end
    local q = html:sub(e + 1, e + 1)
    local v = html:sub(e + 1, e + 200)
    if q == '"' or q == "'" then return v:sub(2):match("^[^" .. q .. "]*") end
    return v:match("^[^%s>]*")
end

local function list(v)
    if type(v) == "string" then
        local out = {}
        for l in Parse.clean(v):gmatch("[^\n]+") do out[#out + 1] = l end
        return out
    end
    local out = {}
    for i, x in ipairs(type(v) == "table" and v or {}) do
        if i > Parse.MAX_LIST then break end
        local s = line(type(x) == "table" and (x.name or x.text) or x)
        if s ~= "" then out[#out + 1] = s end
    end
    return out
end

local function yieldOf(v)
    local best
    for _, x in ipairs(type(v) == "table" and v or { v }) do
        local s = line(x, 60)
        if s ~= "" and s ~= "0" and (not best or #s > #best) then best = s end
    end
    return best
end

--- The recipe of a page, or nil and its text (for "Ler a página"), if any.
function Parse.page(html, url)
    html = type(html) == "string" and html or ""
    local node
    for _, b in ipairs(ldBlocks(html)) do
        node = node or findRecipe(decodeJson(b))
    end
    local host = Parse.host(url)
    if node then
        local ing, steps = newGroups(Parse.MAX_INGREDIENTS, Parse.MAX_ITEM), newGroups(Parse.MAX_STEPS, Parse.MAX_STEP)
        local items = list(node.recipeIngredient or node.ingredients)
        local groups = host == "tudogostoso.com.br" and tudoGostosoGroups(html, items) or {}
        for i, s in ipairs(items) do
            if groups[i] then ing.group(groups[i]) end
            addIngredient(ing, s)
        end
        readSteps(node.recipeInstructions, steps, host == "tudogostoso.com.br", 0)
        if ing.count() + steps.count() > 0 then
            local prep, cook = Parse.minutes(node.prepTime), Parse.minutes(node.cookTime)
            local total = Parse.minutes(node.totalTime)
            -- a total smaller than one of the parts is wrong
            if not total or total < math.max(prep or 0, cook or 0) then total = (prep or 0) + (cook or 0) end
            local yield = yieldOf(node.recipeYield or node.yield)
            if host == "panelinha.com.br" then
                yield = yield or yieldOf(attr(html, "data-item-p-yield"))
                if total == 0 then total = Parse.minutes(attr(html, "data-item-p-total-time")) or 0 end
            end
            local title = line(node.name, 120)
            return { title = title ~= "" and title or Parse.slugTitle(url), yield = yield,
                time_min = total > 0 and total or nil, site = Parse.site(url), url = url,
                ingredients = ing.done(), steps = steps.done() }
        end
    end
    local ok, raw = pcall(RSS.extractArticle, html)
    raw = ok and type(raw) == "string" and Parse.clean(raw:gsub("⟦img[^\n]*", "")) or ""
    return nil, raw ~= "" and Parse.cut(raw, Parse.MAX_RAW) or nil
end

---------------------------------------------------------------------------
-- Loose text and the stored file
---------------------------------------------------------------------------
local ING = { "ingredientes", "ingrediente", "ingredients", "lista de ingredientes" }
local STEPS = { "modo de preparo", "modo de fazer", "modo de preparacion", "preparo", "preparacao", "preparacion",
    "instrucoes", "instrucciones", "instructions", "directions", "method", "steps", "passo a passo", "elaboracion",
    "como fazer" }
local YIELD = { "rendimento", "rende", "porcoes", "serve", "serves", "yield", "servings", "raciones", "rinde" }
local TIME = { "tempo", "tempo total", "tempo de preparo", "time", "total time", "tiempo", "tiempo total" }

local function isOne(s, words)
    for _, w in ipairs(words) do if s == w then return true end end
    return false
end

--- "## Ingredientes", "INGREDIENTES:", "**Modo de preparo**" → "ing" or "steps".
sectionOf = function(s)
    if #s > 80 then return nil end
    local f = fold(s):gsub("[%*_:]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return isOne(f, ING) and "ing" or isOne(f, STEPS) and "steps" or nil
end

local function unquote(v)
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    local q = v:match('^"(.*)"$')
    if q then return (q:gsub('\\(.)', "%1")) end
    return v:match("^'(.*)'$") or v
end

--- The properties at the start of the file, and where the text begins.
function Parse.front(text)
    local out = {}
    local e = text:match("^%-%-%-\n()")
    if not e then return out, 1 end
    for _ = 1, 40 do
        local l, nxt = text:match("^([^\n]*)\n?()", e)
        if l == "---" then return out, nxt end
        local k, v = l:match("^([%w_%-]+):%s*(.*)$")
        if k then out[k] = unquote(v) end
        if nxt == e then break end
        e = nxt
    end
    return {}, 1
end

--- A text (.md or .txt) → recipe. `own`: file written by Repouso, read
--- without guessing anything. Without the words Ingredientes or Preparo, each line is a step.
function Parse.text(text, own)
    text = tostring(text or ""):gsub("^\239\187\191", ""):gsub("\r\n?", "\n")
    local fm, at = Parse.front(text)
    text = text:sub(at)
    if not own then text = Parse.clean(text):gsub("%*%*", ""):gsub("__", "") end
    local ing, steps = newGroups(Parse.MAX_INGREDIENTS, Parse.MAX_ITEM), newGroups(Parse.MAX_STEPS, Parse.MAX_STEP)
    local title, where, intro = nil, nil, {}
    local r = { yield = fm.rende, time_min = tonumber(fm.minutos), url = fm.fonte, site = fm.site }
    for raw in text:gmatch("[^\n]+") do
        local l = raw:gsub("^%s+", ""):gsub("%s+$", "")
        local marks, h = l:match("^(#+)%s+(.*)$")
        local sec = not (own and marks ~= "##") and sectionOf(h or l) or nil
        if l:match("^[%-%*_]*$") then
            where = where -- empty line or a dash
        elseif sec then
            where = sec
        elseif h and not title and not where then
            title = h
        elseif not title and not where and not own then
            title = heading(l) or l
        elseif h and where then
            (where == "ing" and ing or steps).group(h)
        elseif where == "ing" then
            if own then ing.add((l:gsub("^%- ", ""))) else addIngredient(ing, l) end
        elseif where == "steps" then
            if own then steps.add((l:gsub("^%d+%. ", ""))) else addStep(steps, l) end
        else
            local k, v = l:match("^([^:]+):%s*(.+)$")
            k = k and not own and fold(k)
            if k and isOne(k, YIELD) then r.yield = r.yield or Parse.cut(v, 60)
            elseif k and isOne(k, TIME) and Parse.minutes(v) then r.time_min = r.time_min or Parse.minutes(v)
            else intro[#intro + 1] = h or l end
        end
    end
    if ing.count() + steps.count() == 0 then
        for _, l in ipairs(intro) do addStep(steps, l) end
        intro = {}
    end
    r.title = title and Parse.cut(title, 120) or nil
    r.intro = #intro > 0 and table.concat(intro, "\n") or nil
    r.ingredients, r.steps, r.cut = ing.done(), steps.done(), ing.cut or steps.cut
    return r, fm
end

local function yaml(s) return '"' .. tostring(s):gsub("%c", " "):gsub('[\\"]', "\\%0") .. '"' end

--- The recipe file, in Markdown. `extra`: { at = time, inbox = where it came from }.
function Parse.markdown(r, extra)
    extra = extra or {}
    local out = { "---", "tipo: receita" }
    local function prop(k, v) if v and v ~= "" then out[#out + 1] = k .. ": " .. yaml(v) end end
    prop("fonte", r.url)
    prop("site", r.site)
    prop("rende", r.yield)
    if r.time_min then out[#out + 1] = "minutos: " .. r.time_min end
    if extra.at then out[#out + 1] = "guardada: " .. os.date("%Y-%m-%dT%H:%M:%S", extra.at) end
    prop("caixa", extra.inbox)
    out[#out + 1] = "---"
    out[#out + 1] = "# " .. (r.title or "")
    if r.intro then out[#out + 1] = "\n" .. r.intro:gsub("\n#", "\n") end
    for _, s in ipairs({ { "Ingredientes", r.ingredients, false }, { "Preparo", r.steps, true } }) do
        local n = 0
        if #(s[2] or {}) > 0 then out[#out + 1] = "\n## " .. s[1] end
        for _, g in ipairs(s[2] or {}) do
            if g.group then out[#out + 1] = "\n### " .. g.group end
            for _, it in ipairs(g.items) do
                n = n + 1
                out[#out + 1] = (s[3] and n .. ". " or "- ") .. it
            end
        end
    end
    return table.concat(out, "\n") .. "\n"
end

return Parse
