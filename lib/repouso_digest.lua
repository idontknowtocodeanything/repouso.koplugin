--[[--
7.1: "Jornal do dia": as notícias já baixadas num único arquivo HTML, aberto
no leitor do KOReader (páginas, dicionário, grifos, tamanho da letra).

Ideia do "Daily Digest" do E-Ink Feeder e do jornal matinal do Deckle (veja
o README). Aqui não usa a rede: junta o que já está guardado (o texto
completo, quando baixado; senão, o resumo do feed).
]]
local lfs = require("libs/libkoreader-lfs")

local Digest = {}

Digest.MAX_ITEMS = 40

local function esc(s)
    return (tostring(s or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

--- Texto simples em parágrafos HTML (linha em branco separa parágrafos).
function Digest.paragraphs(text)
    local out = {}
    text = tostring(text or ""):gsub("\r", "")
    for raw in (text .. "\n\n"):gmatch("(.-)\n%s*\n") do
        local para = raw:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\n", " ")
        if para ~= "" then out[#out + 1] = "<p>" .. esc(para) .. "</p>" end
    end
    return table.concat(out, "\n")
end

function Digest.dir(dir) return dir .. "/.cache/jornal" end

--- 7.5: o arquivo é o jornal do Repouso? (fica fora do histórico)
function Digest.isJornal(file)
    return type(file) == "string" and file:match("/%.cache/jornal/jornal%-[^/]*%.html$") ~= nil
end

--- Apaga uma pasta pequena (a .sdr de um jornal antigo), um nível abaixo.
function Digest.removeDir(p)
    local ok, iter, dobj = pcall(lfs.dir, p)
    if ok then
        for f in iter, dobj do
            if f ~= "." and f ~= ".." then
                local q = p .. "/" .. f
                if lfs.attributes(q, "mode") == "directory" then Digest.removeDir(q) else os.remove(q) end
            end
        end
    end
    lfs.rmdir(p)
end

--- Monta o HTML. `items`: as notícias (mais novas primeiro); `body_of(it)`:
--- o texto guardado (ou nil). Devolve o HTML e quantas notícias entraram.
function Digest.build(items, body_of, now, title)
    now = now or os.time()
    local list = {}
    for _, it in ipairs(items or {}) do
        if #list >= Digest.MAX_ITEMS then break end
        if type(it.title) == "string" and it.title:match("%S") then list[#list + 1] = it end
    end
    local h = {
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<html xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="UTF-8"/>',
        "<title>" .. esc(title or "Jornal do dia") .. "</title>",
        "<style>h1{text-align:center;margin-bottom:0.2em} .data{text-align:center;font-style:italic}"
            .. " h2{page-break-before:always;margin-top:0} .meta{font-size:0.8em;font-style:italic}"
            .. " .indice li{margin-bottom:0.3em} p{text-indent:1.2em;margin:0.3em 0;text-align:justify}</style>",
        "</head><body>",
        "<h1>" .. esc(title or "Jornal do dia") .. "</h1>",
        '<p class="data">'
            .. esc(os.date("%d/%m/%Y, %H:%M", now))
            .. " · "
            .. #list
            .. (#list == 1 and " notícia" or " notícias")
            .. "</p>",
    }
    if #list == 0 then
        h[#h + 1] = "<p>Nenhuma notícia guardada ainda. Atualize as notícias com o Wi-Fi ligado.</p>"
    else
        h[#h + 1] = '<ol class="indice">'
        for i, it in ipairs(list) do
            h[#h + 1] = string.format(
                '<li><a href="#n%d">%s</a> <span class="meta">%s</span></li>',
                i,
                esc(it.title),
                esc(it.feed or "")
            )
        end
        h[#h + 1] = "</ol>"
        for i, it in ipairs(list) do
            local meta = {}
            if it.feed and it.feed ~= "" then meta[#meta + 1] = it.feed end
            if it.time then meta[#meta + 1] = os.date("%d/%m %H:%M", it.time) end
            h[#h + 1] = string.format('<h2 id="n%d">%s</h2>', i, esc(it.title))
            if #meta > 0 then h[#h + 1] = '<p class="meta">' .. esc(table.concat(meta, " · ")) .. "</p>" end
            local ok, body = pcall(body_of, it)
            local text = (ok and body) or it.summary or ""
            local p = Digest.paragraphs(text)
            h[#h + 1] = p ~= "" and p
                or "<p><i>Sem texto guardado: abra a notícia no Repouso com Wi-Fi para baixar.</i></p>"
            if it.link then h[#h + 1] = '<p class="meta">' .. esc(it.link) .. "</p>" end
        end
    end
    h[#h + 1] = "</body></html>"
    return table.concat(h, "\n"), #list
end

--- Grava o jornal de hoje (um arquivo por dia; os dos outros dias saem).
--- Devolve o caminho e quantas notícias, ou nil e o motivo.
function Digest.write(dir, items, body_of, now)
    now = now or os.time()
    local html, n = Digest.build(items, body_of, now)
    local d = Digest.dir(dir)
    lfs.mkdir(dir .. "/.cache")
    lfs.mkdir(d)
    local name = "jornal-" .. os.date("%Y-%m-%d", now) .. ".html"
    local ok, iter, dobj = pcall(lfs.dir, d)
    if ok then
        for f in iter, dobj do
            if f:match("^jornal%-.*%.html$") and f ~= name then os.remove(d .. "/" .. f) end
            -- 7.5: e os dados do leitor (progresso, capa) dos outros dias
            if f:match("^jornal%-.*%.sdr$") and f ~= name:gsub("%.html$", ".sdr") then
                Digest.removeDir(d .. "/" .. f)
            end
        end
    end
    local path = d .. "/" .. name
    if not require("repouso_safe").writeFile(path, html) then return nil, "não deu para gravar o jornal" end
    return path, n
end

return Digest
