--[[--
7.1: "Daily paper": the already downloaded news in a single HTML file, opened
in the KOReader reader (pages, dictionary, highlights, font size).

Idea from E-Ink Feeder's "Daily Digest" and Deckle's morning paper (see
the README). Here it does not use the network: gathers what is already stored (the full
text, when downloaded; else the feed summary).
]]
local lfs = require("libs/libkoreader-lfs")

local T = require("repouso_i18n").T

local Digest = {}

Digest.MAX_ITEMS = 40

local function esc(s)
    return (tostring(s or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"))
end

--- Plain text into HTML paragraphs (blank line separates paragraphs).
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

--- 7.5: is the file Repouso's paper? (stays out of history)
function Digest.isJornal(file)
    return type(file) == "string" and file:match("/%.cache/jornal/jornal%-[^/]*%.html$") ~= nil
end

--- Deletes a small folder (the .sdr of an old paper), one level down.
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

--- Builds the HTML. `items`: the news (newest first); `body_of(it)`:
--- the stored text (or nil). Returns the HTML and how many items went in.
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
        "<title>" .. esc(title or T("Jornal do dia")) .. "</title>",
        "<style>h1{text-align:center;margin-bottom:0.2em} .data{text-align:center;font-style:italic}"
            .. " h2{page-break-before:always;margin-top:0} .meta{font-size:0.8em;font-style:italic}"
            .. " .indice li{margin-bottom:0.3em} p{text-indent:1.2em;margin:0.3em 0;text-align:justify}</style>",
        "</head><body>",
        "<h1>" .. esc(title or T("Jornal do dia")) .. "</h1>",
        '<p class="data">'
            .. esc(os.date("%d/%m/%Y, %H:%M", now))
            .. " · "
            .. (#list == 1 and T("1 notícia") or string.format(T("%d notícias"), #list))
            .. "</p>",
    }
    if #list == 0 then
        h[#h + 1] = "<p>" .. T("Nenhuma notícia guardada ainda.") .. "</p>"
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
                or "<p><i>" .. T("Sem texto guardado: abra a notícia no Repouso com Wi-Fi para baixar.") .. "</i></p>"
            if it.link then h[#h + 1] = '<p class="meta">' .. esc(it.link) .. "</p>" end
        end
    end
    h[#h + 1] = "</body></html>"
    return table.concat(h, "\n"), #list
end

--- Writes today's paper (one file per day; other days' ones are removed).
--- Returns the path and how many items, or nil and the reason.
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
            -- 7.5: and the reader data (progress, cover) of other days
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
