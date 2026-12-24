--[[--
Página Notas do painel: as ações, a nota (em páginas) e as notas da pasta.
Carregado por repouso_view.lua: require("repouso_view_notes")(DashboardView, P).
]]
return function(DashboardView, P)
local C = P.C
local CenterContainer = P.CenterContainer
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local HorizontalSpan = P.HorizontalSpan
local LeftContainer = P.LeftContainer
local LineWidget = P.LineWidget
local OverlapGroup = P.OverlapGroup
local RightContainer = P.RightContainer
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local TextWidget = P.TextWidget
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local face = P.face
local fsize = P.fsize
local hitbox = P.hitbox
local sectionLabel = P.sectionLabel
local function shownName(name) return require("repouso_vaultnotes").shown(name) end

--[[ 6.6.1: Notas. Em cima, as ações ("+ Anotar" numa nota só, ou "+ Nova" e
     "Hoje" numa pasta; "Cofre ›") e a linha do servidor ("Sincronizar ›"); depois a nota (as
     anotações mais recentes, que ficam no fim dela) ou as notas da pasta,
     as fixadas primeiro. 7.2: sem a seção dos outros plugins (a área de
     leitura ganhou o espaço). Cada toque abre a nota ou a janela. ]]
local function buildNotesPage(ctx, width, max_h)
    local group = VerticalGroup:new{ align = "left" }
    local d = ctx.notes or {}
    local rf = face(C.FACE_REGULAR, fsize(0.026, 9))
    local hf = face(C.FACE_BOLD, fsize(0.026, 9))
    local sf = face(C.FACE_REGULAR, fsize(0.022, 8))
    local af = face(C.FACE_BOLD, fsize(0.026, 9))
    local label_h = math.floor(face(C.FACE_BOLD, fsize(0.021, 8)).size * 2.0)
    local gap = Size.span.vertical_large
    local avail = max_h
    local used = 0
    local function add(w, h)
        table.insert(group, w)
        used = used + (h or w:getSize().h)
    end
    local function hint(txt)
        local box = TextBoxWidget:new{ text = txt, face = rf, width = width, fgcolor = C.SUBTLE }
        add(box)
    end
    if not d.configured then
        add(
            DashboardView.emptyState(
                ctx,
                T("Suas notas do Obsidian aparecem aqui, e o que você anotar volta para ele."),
                { { T("Escolher a pasta do cofre ›"), "vault" } },
                width,
                rf
            )
        ) -- 7.3 (Q5)
        return group
    end
    -- 7.4: duas seções na mesma página: Locais (só no Kindle, anotações
    -- rápidas) e Obsidian (o cofre: sincroniza, servidor, grafo). O toque troca.
    local ah = math.floor(af.size * 1.9)
    if d.has_vault then
        local seg = HorizontalGroup:new{ align = "center" }
        local half = math.floor(width / 2)
        for i, sp in ipairs({ { "local", T("Locais") }, { "vault", T("Obsidian") } }) do
            local on = d.space == sp[1]
            local cw = i == 1 and half or (width - half)
            local t = TextWidget:new{
                text = sp[2],
                face = on and af or rf,
                fgcolor = on and C.BG or C.TEXT,
                max_width = cw - 8,
            }
            local inner = CenterContainer:new{ dimen = Geom:new{ w = cw - 4, h = ah }, t }
            local box = FrameContainer:new{
                bordersize = on and 0 or Size.border.thin,
                padding = 0,
                margin = 0,
                radius = Size.radius.window,
                background = on and C.TEXT or C.BG,
                color = C.TEXT,
                inner,
            }
            table.insert(
                seg,
                hitbox(
                    CenterContainer:new{ dimen = Geom:new{ w = cw, h = ah + 4 }, box },
                    { notes_space = sp[1] }
                )
            )
        end
        add(seg, ah + 4)
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    end
    -- ações, em células iguais (7.2: "Nota do dia" abre a nota do dia; "Cofre ›",
    -- a cópia do cofre no Kindle, sem Wi-Fi; o servidor fica dentro dela)
    local acts = {}
    if d.mode == "note" then
        acts[#acts + 1] = { T("Anotar"), { note_add = d.note and d.note.rel } } -- 7.3: glossário
    else
        acts[#acts + 1] = { T("+ Nota"), { note_new = true } }
        acts[#acts + 1] = { T("Nota do dia"), { note_daily = true } }
    end
    -- 7.7: o caderno; 7.26: com uma nota na área de leitura, a folha dela
    local own = d.note and not d.note.hand and tostring(d.note.rel) or ""
    own = own:lower():match("%.md$") and own -- num .base (tabela do Obsidian), a linha da folha estragaria o arquivo
    acts[#acts + 1] = { T("À mão"), own and { note_hand = own } or { handnote = true } }
    if d.space ~= "local" then
        acts[#acts + 1] = { T("Cofre ›"), { vault_browse = true } }
    elseif d.mode == "folder" and (d.total or 0) > 3 then
        acts[#acts + 1] = { T("Todas ›"), { vault_browse = "local" } } -- 7.23: as que não cabem na lista
    end
    add(DashboardView.actionRow(acts, width))
    add(VerticalSpan:new{ width = Size.span.vertical_default }, Size.span.vertical_default)
    -- onde estão e quando sincronizou (7.5.1: Obsidian desligado, nada: as notas locais ocupam a página;
    -- 7.25: com notas, nem o convite: a pasta do cofre se escolhe em Mais › Ajustes e no menu)
    if d.obsidian_off or (d.space == "local" and not d.has_vault and (d.total or 0) > 0) then
        add(VerticalSpan:new{ width = math.floor(gap / 2) }, math.floor(gap / 2))
    elseif d.space == "local" and not d.has_vault then
        -- sem cofre: as notas locais funcionam; o Obsidian é um toque adiante
        add(
            hitbox(
                LeftContainer:new{
                    dimen = Geom:new{ w = width, h = math.floor(sf.size * 1.8) },
                    TextWidget:new{
                        text = T("Só no Kindle · Usar o Obsidian ›"),
                        face = sf,
                        fgcolor = C.SUBTLE,
                        max_width = width,
                    },
                },
                { setup = "vault" }
            ),
            math.floor(sf.size * 1.8)
        )
    elseif d.space ~= "local" and d.cloud then
        -- 7.25: a linha do servidor é o botão: de onde vem, quando sincronizou e "Sincronizar ›"
        local lh = require("repouso_style").touchMin()
        local go = TextWidget:new{ text = T("Sincronizar ›"), face = af, fgcolor = C.TEXT, max_width = math.floor(width / 2) }
        local gw = go:getSize().w + Size.span.horizontal_default * 2
        local where = tostring(d.cloud) .. " · " .. tostring(d.where or "/") .. (d.status and (" · " .. d.status) or "")
        add(hitbox(HorizontalGroup:new{ align = "center",
            LeftContainer:new{ dimen = Geom:new{ w = width - gw, h = lh },
                TextWidget:new{ text = where, face = sf, fgcolor = C.SUBTLE, max_width = width - gw } },
            P.RightContainer:new{ dimen = Geom:new{ w = gw, h = lh }, go } }, { vault_sync = true }), lh)
        gap = 0
    else
        local where = d.space == "local" and T("só no Kindle, não sincroniza") or T("só no Kindle (sem servidor)")
        if d.space ~= "local" and d.status then where = where .. " · " .. d.status end
        add(TextWidget:new{ text = where, face = sf, fgcolor = C.SUBTLE, max_width = width }, math.floor(sf.size * 1.8))
    end
    add(VerticalSpan:new{ width = gap }, gap)
    local nt = d.note
    if d.mode == "folder" then
        -- 7.0: os títulos (o escolhido com ▸, as fixadas com o alfinete); o toque
        -- escolhe a nota e o texto dela aparece na área de leitura logo abaixo
        local list = d.list or {}
        local files = 0 -- 7.24: as folhas à mão estão em À mão, não no total das notas
        for _, it in ipairs(list) do if not it.hand then files = files + 1 end end
        local right = (d.total or 0) > files and string.format(T("%d no total"), d.total) or nil
        -- 7.3.3: tocar no título da lista troca a ordem (recentes ↔ nome)
        local order = d.sort == "name" and T("por nome ⇅") or T("recentes ⇅")
        right = right and (right .. " · " .. order) or order
        add(hitbox(sectionLabel(T("NOTAS"), width, right), { notes_sort = true }), label_h)
        if #list == 0 then
            hint((d.space == "local" or not d.cloud) and T("Nenhuma nota ainda. Toque em + Nota.")
                or T("Nenhuma nota ainda. Toque em + Nota ou em Sincronizar."))
        end
        local nh = math.max(math.floor(rf.size * 2.2), require("repouso_style").px(48)) -- 7.23: linhas mais altas, para o dedo
        -- a área de leitura fica com pelo menos metade do que sobra
        local fit = math.floor((avail - used) * 0.45 / nh)
        local shown = math.max(math.min(#list, fit, DashboardView.NOTE_TITLES), (#list > 0) and 1 or 0)
        local rows = {}
        for idx = 1, shown do rows[idx] = list[idx] end
        -- 7.2: a nota escolhida sempre aparece na lista (no lugar da última)
        local on_list = false
        for _, it in ipairs(rows) do if nt and it.rel == nt.rel then on_list = true end end
        if nt and not on_list and #rows > 0 then
            local chosen = d.extra
            for _, it in ipairs(list) do if it.rel == nt.rel then chosen = it end end
            if chosen then rows[#rows] = chosen end
        end
        for _, it in ipairs(rows) do
            local on = nt and it.rel == nt.rel
            local when = TextWidget:new{ text = it.when ~= shownName(it.name) and it.when or "", face = sf, fgcolor = C.SUBTLE }
            if it.pinned then -- 7.23: o alfinete antes da data, também na escolhida
                local mark = DashboardView.icon("pin_on", math.floor(sf.size * 1.2))
                    or TextWidget:new{ text = T("fixada") .. " ·", face = sf, fgcolor = C.SUBTLE }
                when = HorizontalGroup:new{ align = "center", mark, HorizontalSpan:new{ width = 6 }, when }
            end
            local ww = when:getSize().w
            local lead = on and "▸ " or "   "
            local name = TextWidget:new{ text = lead .. shownName(it.name), face = on and hf or rf,
                fgcolor = on and C.TEXT or C.MUTED, bold = on or nil, max_width = math.max(10, width - ww - 12) }
            local trow = OverlapGroup:new{ dimen = Geom:new{ w = width, h = nh },
                LeftContainer:new{ dimen = Geom:new{ w = width, h = nh }, name },
                RightContainer:new{ dimen = Geom:new{ w = width, h = nh }, when } }
            -- tocar na nota já escolhida abre a nota
            add(hitbox(trow, on and { note = it.rel } or { note_pick = it.rel }), nh)
        end
        if nt then -- 7.18: um traço fino separa a lista do texto da nota
            local lh = Size.line.thin or 1
            add(VerticalGroup:new{ align = "left", VerticalSpan:new{ width = math.floor(gap / 2) },
                LineWidget:new{ dimen = Geom:new{ w = width, h = lh }, background = C.LINE },
                VerticalSpan:new{ width = math.floor(gap / 2) } }, math.floor(gap / 2) * 2 + lh)
        end
    elseif nt then
        add(sectionLabel(DashboardView.upper(shownName(nt.name)), width), label_h)
    end
    if nt then
        local vp, vh = DashboardView.noteViewport(nt, width, avail - used,
            { rf = rf, hf = hf, sf = sf, af = af }, d.mode == "folder")
        if vp then add(vp, vh) end
    end
    return group
end

--- 7.0: até quantos títulos a página Notas lista acima da área de leitura.
DashboardView.NOTE_TITLES = 5

--- 7.0: divide os parágrafos (alturas em `heights`) em páginas que cabem em
--- `room`: { {primeiro, último}, ... }. from_end: a última página fica cheia
--- (nas anotações, o mais recente está no fim). Um parágrafo maior que a
--- área fica sozinho numa página (cortado, com reticências).
function DashboardView.notePages(heights, room, from_end, heads)
    heads = heads or {}
    local pages, n = {}, #heights
    if from_end then
        local b = n
        while b >= 1 do
            local a, used = b, heights[b]
            while a > 1 and used + heights[a - 1] <= room do a = a - 1; used = used + heights[a] end
            -- um título não fecha a página de cima: o primeiro parágrafo dele vai junto
            if a > 1 and a < b and heads[a - 1] then a = a + 1 end
            table.insert(pages, 1, { a, b })
            b = a - 1
        end
    else
        local a = 1
        while a <= n do
            local b, used = a, heights[a]
            while b < n and used + heights[b + 1] <= room do b = b + 1; used = used + heights[b] end
            -- um título no pé da página passa para a próxima, junto do texto dele
            if b > a and b < n and heads[b] then b = b - 1 end
            pages[#pages + 1] = { a, b }
            a = b + 1
        end
    end
    return pages
end

-- as páginas da última nota medida (medir é o que custa: cada parágrafo
-- vira um TextBoxWidget); muda a nota, a largura ou a altura, mede de novo
local pages_cache = { key = nil, pages = nil }

--- 7.0: a área de leitura da página Notas: o texto da nota numa caixa, uma
--- página por vez, com "▲", "2 / 5", "▼" e "Abrir ›" embaixo (7.3: setas sem texto).
--- Tocar no texto também abre a nota. Devolve o widget e a altura (ou nil,
--- sem espaço).
local function flatName(s)
    return (require("repouso_vaultnotes").shown(s):gsub("[%s_]+", " "):gsub("^ ", ""):gsub(" $", ""))
end
function DashboardView.noteViewport(nt, width, room_h, f, from_start)
    if nt.hand then return DashboardView.handnoteViewport(nt, width, room_h, f) end -- 7.9 (repouso_view_handnote)
    local flat = DashboardView.bands ~= false and DashboardView.einkNotes ~= false -- 7.6.6: sem caixa, como na Folha
    local border = flat and 0 or math.max(1, Size.border.thin or 1)
    local pad = flat and 0 or math.floor(f.rf.size * 0.6)
    local nav_h = math.floor(f.af.size * 2.5)
    -- 7.23: Fixar e Abrir com a altura de um botão (7.24: também deitado, se ainda couber o texto)
    local touch = require("repouso_style").touchMin()
    if room_h - touch - 2 * (border + pad) >= f.rf.size * 3 then nav_h = math.max(nav_h, touch) end
    local inner_w = width - 2 * (border + pad)
    local inner_h = room_h - nav_h - 2 * (border + pad)
    if inner_h < f.rf.size * 3 or inner_w < 40 then return nil end
    local bgap = math.floor(f.rf.size * 0.45)
    local from_end = not from_start
    local col_w = DashboardView.noteColumn(f) -- 7.6.6: no desenho da Folha (repouso_view_noterow)
    -- 7.23: a folha à mão da nota é o desenho dela (sem tinta aqui, o nome)
    local function box(b, h)
        local img = b.stamp and nt.plugin
            and require("repouso_handtext").widget(nt.plugin, b.hand, inner_w, inner_h, C.dark)
        return img or DashboardView.noteRow(b, f, inner_w, h, col_w)
    end
    local blocks = nt.blocks or {}
    -- 7.24: o nome já está na lista de cima: a 1ª linha "# título" igual a ele não se repete
    if #blocks > 1 and blocks[1].heading and not nt.cut_before
        and flatName(blocks[1].text) == flatName(nt.name) then
        blocks = { unpack(blocks, 2) }
    end
    local stamps = {}
    for _, b in ipairs(blocks) do stamps[#stamps + 1] = b.stamp end
    local content = VerticalGroup:new{ align = "left" }
    local content_h = 0
    local pages, cur = {}, 1
    if nt.missing or #blocks == 0 then
        local hint = TextBoxWidget:new{ face = f.rf, width = inner_w, fgcolor = C.SUBTLE,
            text = nt.missing and T("A nota ainda não está no Kindle: toque em Sincronizar, ou em Anotar para começar.")
                or T("A nota está vazia: toque em Abrir.") }
        table.insert(content, hint)
        content_h = hint:getSize().h
    else
        local key = table.concat(
            { nt.rel, tostring(nt.mtime), inner_w, inner_h, #blocks, tostring(from_end), tostring(flat),
                table.concat(stamps, ",") },
            "\1"
        )
        if pages_cache.key == key then
            pages = pages_cache.pages
        else
            local heights, heads = {}, {}
            for i, b in ipairs(blocks) do
                local w = box(b)
                heights[i] = w:getSize().h + bgap
                heads[i] = b.heading or nil
                w:free()
            end
            pages = DashboardView.notePages(heights, inner_h + bgap, from_end, heads)
            pages_cache.key, pages_cache.pages = key, pages
        end
        cur = tonumber(nt.page) or (from_end and #pages or 1)
        cur = math.max(1, math.min(#pages, cur))
        local pg = pages[cur]
        for i = pg[1], pg[2] do
            local w = box(blocks[i])
            local h = w:getSize().h
            if h > inner_h - content_h then
                -- sozinho não cabe: o começo dele, com reticências (o resto, ao abrir)
                w:free()
                h = math.max(f.rf.size, inner_h - content_h)
                w = box(blocks[i], h)
            end
            -- 7.2: o toque numa caixa marca a tarefa (área menor que a da
            -- caixa inteira, que abre a edição: vence no toque)
            local b = blocks[i]
            if b.task and b.line then
                w = hitbox(w, { note_task = { rel = nt.rel, line = b.line }, note_hold = nt.rel })
            end
            table.insert(content, w)
            content_h = content_h + h
            if i < pg[2] then
                table.insert(content, VerticalSpan:new{ width = bgap })
                content_h = content_h + bgap
            end
        end
    end
    -- a caixa tem sempre a mesma altura: os botões não mudam de lugar
    if inner_h > content_h then table.insert(content, VerticalSpan:new{ width = inner_h - content_h }) end
    local frame = FrameContainer:new{ bordersize = border, radius = Size.radius.window or 7, padding = pad,
        margin = 0, color = C.TEXT, background = C.BG, content }
    --[==[ 7.3 (Q7): tocar no texto vira a página (metade direita: adiante;
         esquerda: volta), como no leitor de notícias; editar fica no toque
         longo (note_hold) e no Editar da janela da nota. Nenhum toque
         simples abre o teclado. ]==]
    local fs = frame:getSize()
    local half = math.floor(fs.w / 2)
    local function side(p, w)
        local act = { note_hold = nt.rel }
        if p and pages[p] and p ~= cur then act.note_page = { rel = nt.rel, page = p, mtime = nt.mtime } end
        return hitbox(CenterContainer:new{ dimen = Geom:new{ w = w, h = fs.h }, VerticalSpan:new{ width = 0 } }, act)
    end
    local out = VerticalGroup:new{ align = "left", OverlapGroup:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, frame,
        LeftContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur - 1, half) },
        RightContainer:new{ dimen = Geom:new{ w = fs.w, h = fs.h }, side(cur + 1, fs.w - half) } } }
    -- embaixo: as páginas, Fixar (7.22.1, nas listas de notas) e o Abrir
    local cell = math.floor(width * (nt.can_pin and 0.17 or 0.25))
    local pin_w = nt.can_pin and math.floor(width * 0.26) or 0
    local row = HorizontalGroup:new{ align = "center" }
    local function btn(text, action, container, w)
        local t = TextWidget:new{ text = text, face = f.af, fgcolor = action and C.TEXT or C.SUBTLE, max_width = w }
        local c = container:new{ dimen = Geom:new{ w = w, h = nav_h }, t }
        table.insert(row, action and hitbox(c, action) or c)
    end
    local function pinButton()
        if not nt.can_pin then return end
        -- 7.23: um botão com moldura (a dos de cima), o alfinete e o que o toque faz
        local b, side_w = Size.border.button or Size.border.thin * 2, math.floor(f.af.size * 1.15)
        local label = HorizontalGroup:new{ align = "center" }
        local ic = DashboardView.icon(nt.pinned and "pin_on" or "pin", side_w)
        if ic then label[1] = ic; label[2] = HorizontalSpan:new{ width = 6 } end
        label[#label + 1] = TextWidget:new{ text = nt.pinned and T("Desafixar") or T("Fixar"), face = f.af,
            fgcolor = C.TEXT, max_width = pin_w - side_w - 20 }
        local dim = Geom:new{ w = pin_w - 2 * b, h = nav_h - 8 - 2 * b }
        local frame_btn = FrameContainer:new{ bordersize = b, margin = 0, padding = 0, radius = Size.radius.window or 7,
            color = C.TEXT, background = C.BG, CenterContainer:new{ dimen = dim, label } }
        table.insert(row, hitbox(CenterContainer:new{ dimen = Geom:new{ w = pin_w, h = nav_h }, frame_btn },
            { note_pin = nt.rel }))
    end
    if #pages > 1 then
        local function go(p) return { note_page = { rel = nt.rel, page = p, mtime = nt.mtime } } end
        btn("▲", cur > 1 and go(cur - 1) or nil, LeftContainer, cell)
        local pc = TextWidget:new{ text = string.format("%d / %d", cur, #pages), face = f.sf, fgcolor = C.SUBTLE }
        table.insert(row, CenterContainer:new{ dimen = Geom:new{ w = cell, h = nav_h }, pc })
        btn("▼", cur < #pages and go(cur + 1) or nil, CenterContainer, cell)
        pinButton()
        btn(T("Abrir ›"), { note = nt.rel }, RightContainer, width - 3 * cell - pin_w)
    else
        if nt.can_pin then table.insert(row, HorizontalSpan:new{ width = 3 * cell }) end
        pinButton()
        btn(T("Abrir ›"), { note = nt.rel }, RightContainer, nt.can_pin and width - 3 * cell - pin_w or width)
    end
    table.insert(out, row)
    return out, room_h
end

DashboardView._buildNotesPage = buildNotesPage
DashboardView._PAGE_BUILDERS.notes = buildNotesPage
end
