--[[--
7.0.6: Markdown para as janelas do painel (tarefas e notas). Só o texto:
transforma a nota em blocos ({ kind, text, ... }) que repouso_panels_notes.lua
desenha (títulos maiores e em negrito, listas com recuo, caixas de seleção,
citações com filete, código em fonte fixa, linhas, tabelas simples).
Sem nada do KOReader aqui: dá para testar no computador.
]]
local Markdown = {}

Markdown.MAX_BLOCKS = 400

--- Marcas de um trecho de linha → texto limpo.
--- 7.5.1: com `Markdown.mark_links`, o nome de cada [[ligação]] vem entre
--- \1 e \2 (blocks() sublinha ou tira a marca).
local function lbl(s) return Markdown.mark_links and ("\1" .. s .. "\2") or s end

--- 7.31: um "[" sem o fecho por perto (nota estragada, milhares seguidos) fazia
--- cada busca de ligação ir até o fim do texto. Os que estão a mais de FAR bytes
--- do próximo `close` viram \3; Markdown.back os devolve.
Markdown.FAR = 1000
function Markdown.near(s, close)
    if #s <= Markdown.FAR or not s:find("[", 1, true) then return s end
    local out, pos = {}, 1
    while pos <= #s do
        local a, b = s:find(close or "]", pos, true)
        local cut = a and a - Markdown.FAR or #s + 1
        if cut > pos then out[#out + 1] = (s:sub(pos, cut - 1):gsub("%[", "\3")) else cut = pos end
        out[#out + 1] = s:sub(cut, b or #s)
        pos = (b or #s) + 1
    end
    return table.concat(out)
end
function Markdown.back(s) return (s:gsub("\3", "[")) end

function Markdown.inline(s)
    s = tostring(s or "")
    s = s:gsub("%%%%.-%%%%", "")                                  -- %%comentário%%
    s = s:gsub("<[bB][rR]%s*/?>", "\n"):gsub("</?%a[^<>]*>", "")   -- HTML simples
    s = Markdown.near(s)
    s = s:gsub("!%[%[([^%]|]-)|([^%]]-)%]%]", "%2")                 -- ![[anexo|x]]
    s = s:gsub("!%[%[([^%]]-)%]%]", "[%1]")                         -- ![[anexo]]
    s = s:gsub("!%[([^%]]*)%]%b()", "%1")                           -- ![alt](imagem)
    s = s:gsub("%[%[([^%]|]-)|([^%]]-)%]%]", function(_, a) return lbl(a) end) -- [[nota|apelido]]
    s = s:gsub("%[%[([^%]]-)%]%]", function(l) return lbl((l:gsub("#%^?", " › "))) end)
    s = s:gsub("%[([^%]]+)%]%b()", "%1")                            -- [texto](link)
    s = Markdown.back(s)
    s = s:gsub("`([^`]+)`", "%1")
    s = s:gsub("%*%*%*(.-)%*%*%*", "%1"):gsub("%*%*(.-)%*%*", "%1"):gsub("__(.-)__", "%1")
    s = s:gsub("~~(.-)~~", "%1"):gsub("==(.-)==", "%1")
    s = s:gsub("%f[%w%*]%*([^%*%s][^%*]-)%*", "%1")                 -- *itálico*
    s = s:gsub("%f[%w_]_([^_%s][^_]-)_%f[^%w_]", "%1")              -- _itálico_
    s = s:gsub("%s+%^[%w%-]+%s*$", "")                              -- ^id-do-bloco
    s = s:gsub("\\([%p])", "%1")                                    -- \* escapado
    return s
end

--- A linha inteira está em negrito ("**Assim**")?
local function allBold(s)
    return s:match("^%*%*[^%*].-%*%*$") ~= nil or s:match("^__[^_].-__$") ~= nil
end

local function indentOf(spaces)
    local n = 0
    for ch in spaces:gmatch(".") do n = n + (ch == "\t" and 4 or 1) end
    return math.min(4, math.floor(n / 2))
end

--- 7.5: a ligação [[ ]] de um trecho, se houver uma só (o toque abre a nota).
function Markdown.oneLink(raw)
    local found
    for bang, inner in Markdown.near(tostring(raw or ""), "]]"):gmatch("(!?)%[%[(.-)%]%]") do
        local ext = (inner:match("^([^|#]*)") or ""):lower():match("%.(%w+)$")
        if bang == "" or not ext or ext == "md" then
            if found then return nil end
            found = (inner:match("^(.-)|") or inner):match("^(.-)#") or (inner:match("^(.-)|") or inner)
        end
    end
    return found and found ~= "" and found or nil
end

-- 7.5: as células cruas; "|" dentro de [[nota|apelido]] (ou escapado \|) não divide
local function rawCells(line)
    line = line:gsub("^%s*|", ""):gsub("|%s*$", "")
    local out, buf, depth, i = {}, {}, 0, 1
    while i <= #line do
        local ch, two = line:sub(i, i), line:sub(i, i + 1)
        if two == "[[" then depth = depth + 1; buf[#buf + 1] = two; i = i + 2
        elseif two == "]]" and depth > 0 then depth = depth - 1; buf[#buf + 1] = two; i = i + 2
        elseif two == "\\|" then buf[#buf + 1] = "|"; i = i + 2
        elseif ch == "|" and depth == 0 then out[#out + 1] = table.concat(buf); buf = {}; i = i + 1
        else buf[#buf + 1] = ch; i = i + 1 end
    end
    out[#out + 1] = table.concat(buf)
    return out
end

local function cells(line)
    local out = {}
    for _, cell in ipairs(rawCells(line)) do
        out[#out + 1] = Markdown.inline((cell:gsub("^%s+", ""):gsub("%s+$", "")))
    end
    return out
end

--- Texto (sem as propriedades) → lista de blocos:
---   { kind = "h", level = 1..6, text }
---   { kind = "p", text, strong = true|nil }
---   { kind = "li", text, bullet = "•"|"3.", indent = 0..4 }
---   { kind = "task", text, done = bool, indent = 0..4, line = n (7.2: a linha no texto) }
---   { kind = "quote", text, title = "Atenção"|nil }
---   { kind = "code", text }
---   { kind = "rule" }
---   { kind = "row", cells = {...}, header = bool }
---   { kind = "hand", id = "2026-12-22-213005" } (7.23: a folha à mão desta nota)

local blocksOf
-- 7.31: as consultas do Obsidian não rodam no Kindle: uma linha no lugar do código
local QUERIES = { dataview = true, dataviewjs = true, base = true }
local function queryFence(line) return QUERIES[(line:match("^%s*[`~][`~][`~]+%s*([%w_%-]+)") or ""):lower()] end
function Markdown.queryText() return require("repouso_i18n").T("Consulta do Obsidian: abra no computador") end
-- o texto sem as marcas e onde estava cada uma: { {primeira, última letra} }
local function marked(t)
    local out, ranges, n, from = {}, {}, 0, nil
    for ch in t:gmatch("[%z\1-\127\192-\255][\128-\191]*") do
        if ch == "\1" then from = n + 1
        elseif ch == "\2" then
            if from and n >= from then ranges[#ranges + 1] = { from, n } end
            from = nil
        else n = n + 1; out[n] = ch end
    end
    return table.concat(out), #ranges > 0 and ranges or nil
end

--- `opts.underline`: a ligação que o toque abre (b.link) vem sublinhada: as
--- letras dela em b.under (7.24: quem desenha faz o traço).
function Markdown.blocks(text, opts)
    if not (opts and opts.underline) then return blocksOf(text) end
    Markdown.mark_links = true
    local ok, out = pcall(blocksOf, text)
    Markdown.mark_links = nil
    if not ok then error(out, 0) end
    local function strip(t) return t and (t:gsub("\1(.-)\2", "%1")) end
    for _, b in ipairs(out) do
        local src = b.link and (b.cells and b.cells[1] or b.text)
        if src then src, b.under = marked(src) end
        b.text, b.title = not b.cells and src or strip(b.text), strip(b.title)
        for k, v in ipairs(b.cells or {}) do b.cells[k] = k == 1 and src or strip(v) end
    end
    return out
end

blocksOf = function(text)
    local out = {}
    local para, quote, code, query = nil, nil, nil, nil
    local function push(b)
        if #out < Markdown.MAX_BLOCKS then out[#out + 1] = b end
    end
    local function flushPara()
        if para then
            local t = table.concat(para, "\n")
            if t:match("%S") then
                push({ kind = "p", text = Markdown.inline(t), strong = (#para == 1 and allBold(para[1])) or nil,
                    link = #t <= 140 and Markdown.oneLink(t) or nil })
            end
            para = nil
        end
    end
    local function flushQuote()
        if quote then
            local t = Markdown.inline(table.concat(quote.lines, "\n")):gsub("^%s+", ""):gsub("%s+$", "")
            if t ~= "" or quote.title then push({ kind = "quote", text = t, title = quote.title }) end
            quote = nil
        end
    end
    local function flushCode()
        push(query and { kind = "quote", text = Markdown.queryText() } or { kind = "code", text = table.concat(code, "\n") })
        code = nil
    end
    local lines = {}
    for line in (tostring(text or ""):gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    local i = 1
    while i <= #lines do
        local line = lines[i]
        if code then
            if line:match("^%s*```") or line:match("^%s*~~~") then
                flushCode()
            else
                code[#code + 1] = line
            end
        elseif line:match("^%s*```") or line:match("^%s*~~~") then
            flushPara(); flushQuote()
            code, query = {}, queryFence(line)
        elseif line:match("^%s*>") then
            flushPara()
            local body = line:gsub("^%s*>%s?", "")
            local kind, title = body:match("^%[!(%w+)%][%+%-]?%s*(.*)$")
            if kind then
                flushQuote()
                quote = {
                    lines = {},
                    title = title ~= "" and Markdown.inline(title) or (kind:sub(1, 1):upper() .. kind:sub(2):lower()),
                }
            elseif quote and quote.query then
                quote.query = not body:match("^%s*```") -- a consulta dentro de um aviso
            else
                quote = quote or { lines = {} }
                quote.query = queryFence(body)
                quote.lines[#quote.lines + 1] = quote.query and Markdown.queryText() or body
            end
        else
            flushQuote()
            local hashes, htext = line:match("^%s*(#+)%s+(.-)%s*#*%s*$")
            local sp_task, mark, ttext = line:match("^(%s*)[-*+]%s+%[(.)%]%s+(.*)$")
            local sp_li, ltext = line:match("^(%s*)[-*+]%s+(.*)$")
            local sp_num, num, ntext = line:match("^(%s*)(%d+)[.)]%s+(.*)$")
            local hand = line:find("![[", 1, true) and require("repouso_handtext").lineId(line)
            if not line:match("%S") then
                flushPara()
            elseif hand then
                flushPara()
                push({ kind = "hand", id = hand })
            elseif line:lower():match("^%s*!%[%[[^%]|#]-%.base[^%]]*%]%]%s*$") then
                flushPara()
                push({ kind = "quote", text = Markdown.queryText() })
            elseif hashes and #hashes <= 6 then
                flushPara()
                push({ kind = "h", level = #hashes, text = Markdown.inline(htext) })
            elseif line:match("^%s*[-*_]%s*[-*_]%s*[-*_][-*_%s]*$") then
                flushPara()
                push({ kind = "rule" })
            elseif sp_task then
                flushPara()
                push({
                    kind = "task",
                    text = Markdown.inline(ttext),
                    done = mark ~= " ",
                    indent = indentOf(sp_task),
                    line = i,
                })
            elseif sp_li then
                flushPara()
                push({
                    kind = "li",
                    text = Markdown.inline(ltext),
                    bullet = "•",
                    indent = indentOf(sp_li),
                    link = Markdown.oneLink(ltext),
                })
            elseif sp_num then
                flushPara()
                push({
                    kind = "li",
                    text = Markdown.inline(ntext),
                    bullet = num .. ".",
                    indent = indentOf(sp_num),
                    link = Markdown.oneLink(ntext),
                })
            elseif line:match("^%s*|.*|%s*$") then
                flushPara()
                local nxt = lines[i + 1] or ""
                local sep = nxt:match("^%s*|[%s:|%-]+|%s*$") ~= nil and nxt:find("-", 1, true)
                if not line:match("^%s*|[%s:|%-]+|%s*$") then
                    push({
                        kind = "row",
                        cells = cells(line),
                        header = sep and true or false,
                        link = Markdown.oneLink(rawCells(line)[1]),
                    })
                end
                if sep then i = i + 1 end
            else
                para = para or {}
                para[#para + 1] = (line:gsub("^%s+", ""):gsub("%s+$", ""))
            end
        end
        i = i + 1
    end
    if code then flushCode() end
    flushPara(); flushQuote()
    return out
end

--- Texto simples de um bloco (para contar, procurar, mostrar em uma linha).
function Markdown.plain(b)
    if b.kind == "task" then return (b.done and "✓ " or "○ ") .. b.text end
    if b.kind == "li" then return b.bullet .. " " .. b.text end
    if b.kind == "row" then return table.concat(b.cells, " · ") end
    if b.kind == "rule" then return "" end
    if b.kind == "quote" and b.title then return b.title .. (b.text ~= "" and (": " .. b.text) or "") end
    return b.text or ""
end

return Markdown
