--[[--
Trecho grifado do dia e personagens (6.1: saíram do repouso_view.lua).
Carregado por repouso_view.lua: require("repouso_view_quote")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local RightContainer = P.RightContainer
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
---------------------------------------------------------------------------
-- Trecho grifado do dia
---------------------------------------------------------------------------
--- 5.4.3: texto do grifo limpo: sem quebras e espaços repetidos, sem as
--- aspas que já vinham no grifo (para não ficar ““…””), entre aspas curvas.
function DashboardView.quoteText(text)
    local t = tostring(text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local OPEN = { "“", "\"", "«", "‘", "'" }
    local CLOSE = { "”", "\"", "»", "’", "'" }
    for _ = 1, 2 do
        for i, o in ipairs(OPEN) do
            local c = CLOSE[i]
            if #t > #o + #c and t:sub(1, #o) == o and t:sub(-#c) == c then
                t = t:sub(#o + 1, -#c - 1):gsub("^ ", ""):gsub(" $", "")
            end
        end
    end
    if t == "" then return nil end
    return "“" .. t .. "”"
end

--- 5.4.3: de onde veio o grifo, curto: "— Título, Autor". Um título longo
--- perde o subtítulo ("Título. Subtítulo…", "Título: subtítulo").
function DashboardView.quoteSource(q)
    if type(q) ~= "table" then return "" end
    local title = tostring(q.title or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #title > 28 then
        for _, sep in ipairs({ ": ", ". ", " – ", " — ", " - " }) do
            local i = title:find(sep, 1, true)
            if i and i > 3 then title = title:sub(1, i - 1); break end
        end
    end
    -- vários autores (um por linha, ou com ";" e "&"): só o primeiro
    local author = tostring(q.author or ""):gsub("^%s+", "")
    author = (author:match("^([^\n;&]+)") or author):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if title == "" and author == "" then return "" end
    if title == "" then return "— " .. author end
    if author == "" then return "— " .. title end
    return "— " .. title .. ", " .. author
end

-- 6.6.5: max_lines (opcional) deixa o trecho mais longo ao lado da capa;
-- 6.6.6: label (opcional) troca o rótulo ("SEU ÚLTIMO GRIFO")
-- 7.3: whole (opcional): o grifo inteiro ou nada (nunca cortado com "…")
local function buildQuote(ctx, width, max_height, max_lines, label, whole)
    -- 7.6.7: com os títulos em faixas, o grifo no desenho da Folha
    if DashboardView.bands ~= false and DashboardView.einkHighlight ~= false and DashboardView.highlightBand then
        return DashboardView.highlightBand(ctx, width, max_height, max_lines, label, whole)
    end
    local q = ctx.quote
    if not q or not q.text then return nil end
    local qf = face(C.FACE_REGULAR, fsize(0.025, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local lh = math.floor((1 + 0.3) * qf.size + 0.5)
    local src_gap = math.floor(sf.size * 0.3)
    local src_h = math.floor(sf.size * 1.5)
    if ctx.quote_show_book == false then src_gap, src_h = 0, 0 end
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    -- com folga: rótulo + até 4 linhas; apertado: sem rótulo, 2 linhas
    local with_label = max_height - src_h - src_gap - label_h >= 3 * lh
    local lines = math.floor((max_height - src_h - src_gap - (with_label and label_h or 0)) / lh)
    if lines < 2 then return nil end
    lines = math.min(lines, max_lines or ctx.quote_lines or 4)
    local text = DashboardView.quoteText(q.text)
    if not text then return nil end
    -- 5.4.3: a altura acompanha o texto. Antes a caixa tinha sempre a
    -- altura máxima (getVisLineCount devolve as linhas que CABEM), e um
    -- trecho de 2 linhas deixava 2 linhas em branco antes da fonte.
    local box = TextBoxWidget:new{
        text = text, face = qf, width = width, fgcolor = C.MUTED,
        alignment = "left", height = lh * lines, height_overflow_show_ellipsis = true,
    }
    local ok, n = pcall(function() return box:getAllLineCount() end)
    if whole and (not ok or type(n) ~= "number" or n > lines) then
        box:free()
        return nil
    end
    if ok and type(n) == "number" and n > 0 and n < lines then
        box:free()
        box = TextBoxWidget:new{ text = text, face = qf, width = width,
            fgcolor = C.MUTED, alignment = "left", height = lh * n }
    end
    local src = ctx.quote_show_book == false and "" or DashboardView.quoteSource(q)
    local group = VerticalGroup:new{ align = "left" }
    if with_label then table.insert(group, sectionLabel(label or T("GRIFO DO DIA"), width)) end
    table.insert(group, box)
    if src ~= "" then
        -- a fonte encostada à direita, como a assinatura de uma citação
        table.insert(group, VerticalSpan:new{ width = src_gap })
        table.insert(group, RightContainer:new{
            dimen = Geom:new{ w = width, h = src_h },
            TextWidget:new{ text = src, face = sf, fgcolor = C.SUBTLE, max_width = width },
        })
    end
    -- 5.3: no painel, tocar no trecho mostra outro grifo
    if ctx.mode == "standby" then return hitbox(group, { quote = true }) end
    return group
end
DashboardView._buildQuote = buildQuote

--- 5.6: personagens do capítulo (X-Ray): rótulo e uma linha por pessoa,
-- palavras que não terminam uma frase encurtada ("a irmã de" → "a irmã")
local DANGLING = {}
for w in ("a o as os e ou de do da dos das em no na nos nas um uma uns umas com sem por pelo pela"
        .. " para que se seu sua seus suas ao aos à às mas the of and to in a an with for"
        .. " el la los las y del al con por para que su sus"):gmatch("%S+") do DANGLING[w] = true end

--- 6.0.2: `t` encurtado em palavras inteiras para caber em `max_w` com a
--- fonte `f`, sem "…": primeiro a primeira parte da frase (até a vírgula,
--- o ponto e vírgula, os dois-pontos, o travessão ou o parêntese), depois
--- palavra por palavra, sem terminar em "de", "a", "com"... nil se nem uma
--- palavra couber. `prefix` (ex.: " — ") entra na medida e não no resultado.
function DashboardView.fitPhrase(t, f, max_w, prefix)
    if type(t) ~= "string" then return nil end
    t = t:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""):gsub("[%.;,:]+$", "")
    if t == "" then return nil end
    prefix = prefix or ""
    local function fits(str)
        local w = TextWidget:new{ text = prefix .. str, face = f }
        local ok = w:getSize().w <= max_w
        w:free()
        return ok
    end
    if fits(t) then return t end
    local function clean(str)
        -- pontuação do fim; os travessões (– —) e o "·" são vários bytes: fora da
        -- classe de caracteres, para não comer o fim de um "Ó" ou "À"
        local prev
        repeat
            prev = str
            str = str:gsub("[%s%.;,:%-%(]+$", ""):gsub("\226\128[\147\148]$", ""):gsub("\194\183$", "")
        until str == prev
        local words = {}
        for w in str:gmatch("%S+") do words[#words + 1] = w end
        while #words > 1 and DANGLING[words[#words]:lower()] do words[#words] = nil end
        return table.concat(words, " ")
    end
    -- a primeira parte da frase que couber (a maior delas)
    local best
    for pos in t:gmatch("()[,;:%(]") do
        local cand = clean(t:sub(1, pos - 1))
        if cand:find(" ", 1, true) and fits(cand) then best = cand end
    end
    for _, sep in ipairs({ " — ", " – ", " - ", " · " }) do
        local i = t:find(sep, 1, true)
        if i then
            local cand = clean(t:sub(1, i - 1))
            if cand:find(" ", 1, true) and fits(cand) and (not best or #cand > #best) then best = cand end
        end
    end
    if best then return best end
    -- palavra por palavra
    local words = {}
    for w in t:gmatch("%S+") do words[#words + 1] = w end
    for k = #words - 1, 1, -1 do
        local cand = clean(table.concat(words, " ", 1, k))
        if cand ~= "" and fits(cand) then return cand end
    end
    return nil
end

--- "Nome — descrição curta". Só na sobra de espaço, como o trecho.
local function buildPeople(ctx, width, max_height)
    local list = ctx.xray_people
    if type(list) ~= "table" or #list == 0 then return nil end
    local nf = face(C.FACE_BOLD, fsize(0.022, 8))
    local df = face(C.FACE_REGULAR, fsize(0.022, 8))
    local line_h = math.floor(nf.size * 1.6)
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.026, 9)).size * 1.6)
    local n = math.min(#list, 3, math.floor((max_height - label_h) / line_h))
    if n < 1 then return nil end
    local group = VerticalGroup:new{ align = "left" }
    table.insert(group, sectionLabel(T("PERSONAGENS"), width))
    for i = 1, n do
        local p = list[i]
        local name = TextWidget:new{ text = tostring(p.name), face = nf, fgcolor = C.TEXT,
            max_width = math.floor(width * 0.45) }
        local row = HorizontalGroup:new{ align = "center", name }
        if p.desc and p.desc ~= "" then
            local rest = width - name:getSize().w
            local desc = rest > nf.size * 3 and DashboardView.fitPhrase(p.desc, df, rest, " — ")
            if desc then
                table.insert(row, TextWidget:new{ text = " — " .. desc, face = df, fgcolor = C.MUTED,
                    max_width = rest })
            end
        end
        table.insert(group, LeftContainer:new{ dimen = Geom:new{ w = width, h = line_h }, row })
    end
    return group
end
DashboardView._buildPeople = buildPeople


end
