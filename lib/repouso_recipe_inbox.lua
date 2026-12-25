--[[--
7.26: the recipe inbox.

The phone leaves a link (or the recipe itself, as .md or .txt) in the Receitas folder
on Koofr. Here the Kindle reads that folder, downloads the page, saves the recipe on the
card and only then deletes the link from the server. Order matters: a crash at any point
leaves the link there, and a recipe already in is recognized by its address, no repeats.

- Uses the server already in KOReader's Cloud storage; the password goes only
  to it, never to the recipe site.
- Only runs along with an update that already turned Wi-Fi on, or when you ask.
- Public sites only: no home network address, not even in a redirect.
- A site that refuses is respected: the link stays listed, with no automatic retries.
- Downloading is in the separate process; it doesn't touch settings: returns what changed.
]]
local Parse = require("repouso_recipe_parse")
local Recipes = require("repouso_recipes")
local T = require("repouso_i18n").T

local Inbox = {
    FOLDER = "Receitas",
    MAX_PAGE = 1536 * 1024,      -- a page
    MAX_NOTE = 64 * 1024,        -- a file from the inbox
    MAX_FILES = 40,              -- files read at a time
    PAGES_AUTO = 5, PAGES_ASKED = 15,
    MAX_TRIES = 3,               -- after this, only via "try again"
    EVERY = 900,                 -- on automatic, at most every 15 min
    BUDGET = 150, FG_BUDGET = 40, -- seconds per run (without the separate process, the screen waits)
    TIMEOUT = { 10, 30 },
    DROP_SECS = 30 * 86400,
    MAX_PHONE = 20,              -- links sent straight from the phone, waiting
}

---------------------------------------------------------------------------
-- Reasons (codes for the screens) and the texts
---------------------------------------------------------------------------
local REASONS = {
    sem_koofr = "Falta o Koofr no Armazenamento em nuvem do KOReader.",
    no_cofre = "A pasta Receitas ficaria dentro do cofre do Obsidian. Escolha uma pasta só para o cofre.",
    senha = "O Koofr recusou o usuário ou a senha.",
    servidor = "O Koofr não respondeu direito. Tente mais tarde.",
    sem_rede = "Sem internet agora. Tente mais tarde.",
    certificado = "O certificado do servidor não confere. Veja em Testar configuração.",
    recusou = "O site não deixou baixar. Copie o texto da receita e envie por Receber do celular.",
    nao_existe = "A página não existe mais.",
    fora_do_ar = "O site não respondeu. Tente mais tarde.",
    grande = "É grande demais para o Kindle.",
    sem_receita = "Não achei uma receita nesta página.",
    vazio = "O arquivo não tem link nem receita.",
    endereco = "Este endereço não é de um site público.",
    gravar = "Não deu para gravar. O Kindle pode estar sem espaço.",
    cheio = "Já há 30 receitas. Exclua alguma para receber outras.",
    parou = "Parou no meio. Tente de novo.",
    links = "Há links demais à espera. Exclua alguns na lista.",
}
--- The text of a reason, in the screen language.
function Inbox.reason(code) return code and T(REASONS[code] or REASONS.parou) or nil end

-- no use retrying on its own
local FINAL = { recusou = true, nao_existe = true, grande = true, sem_receita = true, vazio = true, endereco = true }

---------------------------------------------------------------------------
-- Server
---------------------------------------------------------------------------
local function main() return package.loaded["repouso_main"] end
local function http() return require("repouso_http") end
local function pathOf(url) return (tostring(url):match("^%a+://[^/]*/*(.-)/*$") or "") end
local function under(path, dir) return dir == "" or path == dir or path:sub(1, #dir + 1) == dir .. "/" end

--- { address, user, pass }, or nil and the reason. Prefers a Koofr server.
function Inbox.source(plugin)
    local D = plugin or main()
    local Mindwtr = require("repouso_mindwtr")
    local servers = Mindwtr.cloudServers()
    local vault = D:vaultCloudRef()
    local vault_srv = Mindwtr.findCloud(vault, servers)
    local mine, srv = { vault_srv or false, Mindwtr.findCloud(D:mindwtrCloudRef(), servers) or false }, nil
    for _, list in ipairs({ mine, servers }) do
        for _, s in ipairs(list) do
            if not srv and s and Parse.host(s.address):find("koofr", 1, true) then srv = s end
        end
    end
    srv = srv or mine[1] or mine[2] or (#servers == 1 and servers[1]) or nil
    if not srv then return nil, "sem_koofr" end
    -- the account root, even if the address already points to a folder
    local address = srv.address:match("^(https?://[^/]*koofr[^/]*/dav/[^/]+)") or srv.address
    if vault_srv and Parse.host(vault_srv.address) == Parse.host(address) then
        local function join(a, b) return ((pathOf(a) .. "/" .. b):gsub("//+", "/"):gsub("^/", ""):gsub("/$", "")) end
        local v = join(vault_srv.address, tostring(D:getSetting("obsidian_remote") or vault_srv.folder or ""))
        local box = join(address, Inbox.FOLDER)
        if under(box, v) or under(v, box) then return nil, "no_cofre" end
    end
    local dir = D:getSetting("obsidian_vault") -- the vault copy on the Kindle cannot contain the recipes either
    if type(dir) == "string" and dir ~= "" and under(Recipes.dir(), (dir:gsub("/+$", ""))) then
        return nil, "no_cofre"
    end
    return { address = address, user = srv.username, pass = srv.password }
end

function Inbox.ready(plugin)
    local ok, src, why = pcall(Inbox.source, plugin)
    if ok and src then return true end
    return false, ok and why or "sem_koofr"
end

local function call(src, name, o)
    local Vault = require("repouso_vault")
    local h = src.user and src.user ~= "" and http().basicAuth(src.user, src.pass) or {}
    for k, v in pairs(o.headers or {}) do h[k] = v end
    o.headers, o.timeout = h, Inbox.TIMEOUT
    return http().request(Vault.url(src.address, Inbox.FOLDER, name, name == ""), o)
end

local function serverReason(code, err)
    if tostring(err):find("certificado do servidor", 1, true) then return "certificado" end -- 7.31
    if code == 401 or code == 403 then return "senha" end
    return code and "servidor" or "sem_rede"
end

local PROPFIND = '<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/>'
    .. "<d:getetag/><d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>"

--- The inbox files: { {name, sig, size}… }, or nil and the reason. `create`: creates the folder if missing.
local function listBox(src, create)
    local Vault = require("repouso_vault")
    local body, err, code = call(src, "", { method = "PROPFIND", accept = "application/xml", max_body = 2 * 1024 * 1024,
        headers = { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" },
        body = PROPFIND })
    if code == 404 then
        if not create then return {} end
        local made, err2, code2 = call(src, "", { method = "MKCOL", ok_codes = { 201, 204, 405 } })
        if not made then return nil, serverReason(code2, err2) end
        return {}
    end
    if not body then return nil, serverReason(code, err) end
    if not body:find("multistatus", 1, true) then return nil, "servidor" end
    local out = {}
    for _, e in ipairs(Vault.parsePropfind(body)) do
        local name = e.path:match("([^/]+)$") or ""
        local ext = name:lower():match("%.(%a+)$")
        if not e.dir and (ext == "md" or ext == "txt") and name:sub(1, 1) ~= "." and #name <= 200
            and not name:find("[%c|]") and e.path:match("([^/]+)/[^/]+$") == Inbox.FOLDER then
            out[#out + 1] = { name = name, sig = Vault.sig(e):sub(1, 200), size = e.size or 0 }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

--- Removes the file from the inbox, only if it is still what the Kindle read (`sig`): another with
--- the same name, put there meanwhile, stays and goes in next time.
--- 7.28: what came from the phone goes to the card now (setInbox waits a few minutes).
local function saveNow() local D = main(); if D and D.flushSoft then pcall(D.flushSoft, true) end end

local function removeLink(src, name, sig)
    if not src then return false end
    local Vault = require("repouso_vault")
    local body, _, code0 = call(src, name, { method = "PROPFIND", accept = "application/xml", max_body = 64 * 1024,
        headers = { Depth = "0", ["Content-Type"] = "application/xml; charset=utf-8" }, body = PROPFIND })
    if not body then return code0 == 404 end
    local same = false
    for _, e in ipairs(Vault.parsePropfind(body)) do
        if not e.dir and e.path:match("([^/]+)$") == name then same = Vault.sig(e):sub(1, 200) == sig end
    end
    if not same then return false end
    local ok, _, code = call(src, name, { method = "DELETE", ok_codes = { 200, 202, 204 } })
    return ok ~= nil or code == 404
end

---------------------------------------------------------------------------
-- The site
---------------------------------------------------------------------------
local function privateIp(ip) return http().privateIp(ip) end

--- The addresses of a name (replaced in tests).
function Inbox.lookup(host) return http().lookup(host) end

--- A public site? true; or false and the reason. `quick`: by spelling only, without asking the network.
function Inbox.allowed(url, quick)
    local auth = tostring(url):match("^https?://([^/?#\\]+)")
    if not auth or #url > 2000 or url:find("[%s%c\\]") or auth:find("@", 1, true) then return false, "endereco" end
    local host, port = auth:lower():match("^([%w%-%.]+):?(%d*)$")
    if not host or not (port == "" or port == "80" or port == "443") then return false, "endereco" end
    -- names only, never numbers ("127.0.0.1", "2130706433", "0x7f.1")
    local tld = host:match("%.(%a[%w%-]*)%.?$")
    if not tld or tld == "local" or tld == "lan" or tld == "home" or tld == "internal" or tld == "localhost"
        or tld == "localdomain" or tld == "arpa" or tld == "corp" or tld == "intranet" then
        return false, "endereco"
    end
    if quick then return true end
    local ips = Inbox.lookup(host)
    if #ips == 0 then return false, "fora_do_ar" end
    for _, ip in ipairs(ips) do if privateIp(ip) then return false, "endereco" end end
    return true
end

--- Downloads and reads the page: recipe; or nil, reason and the page text.
local function fetchPage(url)
    local ok, why = Inbox.allowed(url)
    if not ok then return nil, why end
    local H, last = http(), url
    if H.background and H.isDown() then return nil, "sem_rede" end
    local state = H.state() -- a site that is down doesn't make the rest of Repouso think the network is down
    local body, err, code, headers = H.request(url, { accept = "text/html,application/xhtml+xml",
        timeout = Inbox.TIMEOUT, max_body = Inbox.MAX_PAGE, peer = function(ip)
            if privateIp(ip) then why = "endereco"; return false end
            return true
        end, follow = function(to)
            local good, bad = Inbox.allowed(to)
            if good then last = to else why = bad end
            return good
        end })
    H.applyState(state)
    if not body then
        if err == H.REFUSED then return nil, why end
        if err == H.TOO_BIG then return nil, "grande" end
        if code == 401 or code == 402 or code == 403 or code == 429 or code == 451 then return nil, "recusou" end
        if code == 404 or code == 410 then return nil, "nao_existe" end
        return nil, "fora_do_ar"
    end
    local kind = tostring(headers and (headers["content-type"] or headers["Content-Type"]) or "text/html"):lower()
    if not kind:find("html", 1, true) then return nil, "sem_receita" end
    local okp, r, raw = pcall(Parse.page, body, Parse.tidyUrl(last))
    body = nil -- luacheck: ignore
    collectgarbage("collect")
    if not okp then return nil, "sem_receita" end
    if not r then return nil, "sem_receita", raw end
    return r
end

--- What came in a text: the recipe; or nil, the link and its title; or nil, nil and the reason.
function Inbox.read(text)
    local url, rest = Parse.link(text)
    rest = rest:gsub('^%s*"', ""):gsub('"%s*$', "") -- Chrome puts quotes around the shared excerpt
    local r, fm = Parse.text(rest)
    -- the whole recipe (typed or selected in the browser), or only the link with the title?
    if fm.fonte or #rest > 300 or #r.ingredients > 0 or (not url and #r.steps > 0) then
        r = Parse.text(fm.fonte and text or rest)
        r.url = r.url or url
        if Parse.key(r.url) == nil then r.url = nil end
        r.site = r.site or Parse.site(r.url)
        r.title = r.title or Parse.slugTitle(r.url)
        if #r.ingredients + #r.steps == 0 then return nil, nil, "vazio" end
        if r.cut then return nil, nil, "grande" end -- did not fit whole
        return r
    end
    if not url then return nil, nil, "vazio" end
    if not Parse.key(url) then return nil, nil, "endereco" end -- (not stored: may contain a password)
    local label = Parse.clean(rest):gsub("\n", " "):gsub('^[%s%-–|:"]+', ""):gsub('[%s%-–|:"]+$', "")
    return nil, url, #label > 2 and Parse.cut(label, 100) or Parse.slugTitle(url)
end

---------------------------------------------------------------------------
-- One pass through the inbox (in the separate process)
---------------------------------------------------------------------------
--- o: { src, asked, only = file name, budget }. Returns only what changed:
--- { new, failed, err, id, listed, seen, entries, dropped }. The caller applies it (Inbox.apply).
function Inbox.run(o)
    local s = Recipes.inbox()
    local res = { new = 0, failed = 0, seen = {}, entries = {}, dropped = {} }
    local deadline, pages = os.time() + (o.budget or Inbox.BUDGET), 0
    local max_pages = o.asked and Inbox.PAGES_ASKED or Inbox.PAGES_AUTO
    Recipes.sweep()
    local by_url, by_file = {}, {}
    for _, m in ipairs(Recipes.files()) do
        local k = Parse.key(m.url)
        if k then by_url[k] = m.id end
        if m.inbox then by_file[m.inbox] = m.id end
    end
    local files, why
    if o.only then
        local e = s.entries[o.only]
        if not e then res.err = "nao_existe"; return res end
        if e.phone then o.src = nil end -- came straight from the phone: Koofr is not even queried
        files = { { name = o.only, sig = e.sig, size = 0 } }
    else
        files, why = listBox(o.src, o.asked)
        if not files then res.err = why; return res end
        -- the folder already existed, with files: before touching them, the person answers once
        if not s.on and not o.accepted and #files > 0 then
            res.err, res.ask = "perguntar", #files
            return res
        end
        res.listed = true
    end

    -- save; only with the file reread from the card does the link leave the server
    local function keep(f, r)
        local mine = s.entries[f.name]
        local id, bad = Recipes.save(r, { at = os.time(),
            inbox = not (mine and mine.phone) and f.name .. "|" .. f.sig or nil })
        if not id then return nil, bad end
        res.new, res.id = res.new + 1, id
        local k = Parse.key(r.url)
        if k then by_url[k] = id end
        res.entries[f.name] = false
        removeLink(o.src, f.name, f.sig)
        return id
    end
    local function fail(f, e, code, raw)
        e.reason, e.tries = code, (e.tries or 0) + 1
        if FINAL[code] then e.tries = Inbox.MAX_TRIES end
        e.raw = raw and Recipes.write(Recipes.rawPath(f.name), raw) or nil
        res.failed, res.entries[f.name] = res.failed + 1, e
    end
    local work = 0
    -- returns the reason that stops the whole pass
    local function one(f)
        local drop = s.drop[f.name]
        if drop and drop.sig == f.sig and not o.only then -- you deleted it
            if removeLink(o.src, f.name, f.sig) then res.dropped[#res.dropped + 1] = f.name end
            return
        end
        res.seen[f.name] = true
        if by_file[f.name .. "|" .. f.sig] then -- already in; only deleting the link was left
            removeLink(o.src, f.name, f.sig)
            res.entries[f.name] = false
            return
        end
        local old = s.entries[f.name]
        local e = {}
        if old and old.sig == f.sig then for k, v in pairs(old) do e[k] = v end end
        if e.sig and not o.only and (e.tries or 0) >= Inbox.MAX_TRIES then return end
        work = work + 1
        if not e.sig then
            e.sig, e.at = f.sig, os.time()
            if f.size > Inbox.MAX_NOTE then return fail(f, e, "grande") end
            local text, err, code = call(o.src, f.name, { max_body = Inbox.MAX_NOTE })
            if not text then
                if err == http().TOO_BIG then return fail(f, e, "grande") end
                if code == 404 then res.seen[f.name] = nil; return end
                return serverReason(code, err)
            end
            local r, url, label = Inbox.read(text)
            if r then -- the recipe came in the file itself
                r.title = r.title or f.name:gsub("%.%w+$", "")
                local id, bad = keep(f, r)
                if bad == "grande" then return fail(f, e, bad) end
                return not id and bad or nil
            end
            if not url then return fail(f, e, label) end -- (large: the file stays on Koofr)
            e.url, e.title = url, label
        end
        if by_url[Parse.key(e.url)] then -- the same recipe again
            res.id = by_url[Parse.key(e.url)]
            removeLink(o.src, f.name, f.sig)
            res.entries[f.name] = false
            return
        end
        pages = pages + 1
        if pages > max_pages or os.time() + Inbox.TIMEOUT[2] > deadline then
            res.entries[f.name] = e -- stays as a link for next time
            return
        end
        local r, bad, raw = fetchPage(e.url)
        if r then
            local k = Parse.key(r.url)
            if by_url[k] then
                res.id, res.entries[f.name] = by_url[k], false
                removeLink(o.src, f.name, f.sig)
                return
            end
            local id, stop = keep(f, r)
            if stop == "grande" then return fail(f, e, stop) end
            if not id then res.entries[f.name] = e end
            return not id and stop or nil
        end
        if bad == "sem_rede" then res.entries[f.name] = e; return bad end -- does not count as an attempt
        fail(f, e, bad, raw)
    end
    if #Recipes.files() >= Recipes.MAX then res.err = "cheio" end
    for _, f in ipairs(files) do
        if res.err or work >= Inbox.MAX_FILES or os.time() > deadline then
            res.seen[f.name] = true -- stays listed; goes next time
        else
            res.err = one(f)
        end
    end
    return res
end

---------------------------------------------------------------------------
-- In KOReader: apply, request, count
---------------------------------------------------------------------------
--- Merges into settings what the pass changed. What you deleted meanwhile stays deleted.
function Inbox.apply(res, now)
    now = now or os.time()
    local s = Recipes.inbox()
    s.crash = nil
    if res.listed then s.on, s.last = true, now end
    for _, name in ipairs(res.dropped or {}) do s.drop[name] = nil end
    for name, e in pairs(res.entries or {}) do
        if not e or s.drop[name] then
            s.entries[name] = nil
            os.remove(Recipes.rawPath(name))
        else
            s.entries[name] = e
        end
    end
    if res.listed then
        for name, e in pairs(s.entries) do -- you deleted the link on Koofr
            if not res.seen[name] and not e.keep then
                s.entries[name] = nil
                os.remove(Recipes.rawPath(name))
            end
        end
        for name, d in pairs(s.drop) do
            if now - (tonumber(d.at) or 0) > Inbox.DROP_SECS then s.drop[name] = nil end
        end
    end
    Recipes.setInbox(s)
    if res.new > 0 or res.failed > 0 or res.err then -- no address or name in the log
        require("repouso_log").info(string.format("receitas: %d nova(s), %d sem baixar%s", res.new, res.failed,
            res.err and " (" .. res.err .. ")" or ""))
    end
end

--- The separate process crashed or timed out: after 3 times, only when you ask.
function Inbox.crashed()
    local s = Recipes.inbox()
    s.crash = (tonumber(s.crash) or 0) + 1
    Recipes.setInbox(s)
end

local busy, queue = nil, {}
local start
--- One pass at a time (the mark expires in 6 min: a dead process does not lock).
function Inbox.busy() return busy ~= nil and require("repouso_safe").since(busy) < 360 end
function Inbox.mark(on)
    busy = on and os.time() or nil
    if not on and #queue > 0 then start(table.remove(queue, 1)) end
end

--- Goes in this update? Only if the person already used recipes (the 1st Sync turns it on).
function Inbox.due(silent, now)
    local s = Recipes.inbox()
    if not s.on or Inbox.busy() then return false end
    if not silent then return Inbox.ready() end
    now = now or os.time()
    local age = now - (tonumber(s.last) or 0)
    if (s.crash or 0) >= 3 or (age >= 0 and age < Inbox.EVERY) or not main():canDoExtraNetwork() then return false end
    return Inbox.ready()
end

--- The update step (repouso_sync.lua): runs in the separate process.
function Inbox.job(ctx, silent)
    local src, why = Inbox.source()
    local res = src and Inbox.run({ src = src, asked = not silent,
        budget = main()._child and Inbox.BUDGET or Inbox.FG_BUDGET }) or { new = 0, failed = 0, err = why }
    ctx.recipes = res
    if silent then return end
    if res.new > 0 then ctx.lines[#ctx.lines + 1] = string.format(T("Receitas novas: %d."), res.new) end
    if res.err then
        ctx.lines[#ctx.lines + 1] = T("Receitas") .. ": " .. Inbox.reason(res.err)
        ctx.has_error = true
    end
end

--- After the step, in KOReader.
function Inbox.finished(r)
    if type(r) == "table" and r.recipes then return Inbox.apply(r.recipes) end
    local last = require("repouso_bg").last or {}
    local err = last.name == "receitas" and last.err
    if err == "tempo esgotado" or err == "o processo terminou sem resposta" then Inbox.crashed() end
end

--- q: { only, cb, plugin, here = Wi-Fi already in use }. Turns Wi-Fi on if needed, runs in separate process.
start = function(q)
    local D = q.plugin or main()
    local Bg, Safe = require("repouso_bg"), require("repouso_safe")
    local function answer(res)
        if q.cb then
            Safe.call("receitas", q.cb, { new = res.new or 0, failed = res.failed or 0, err = res.err, id = res.id,
                ask = res.ask })
        end
    end
    local src, why = Inbox.source(q.plugin)
    if not src and not q.only then return answer({ err = why }) end
    local was_on = D.wifiOn and D.wifiOn()
    local function go()
        if Inbox.busy() then queue[#queue + 1] = q; return end
        Inbox.mark(true)
        D._downloads = (D._downloads or 0) + 1 -- (saverWifiOff waits)
        local function done(ok, r)
            D._downloads = math.max(0, (D._downloads or 1) - 1)
            r = ok and type(r) == "table" and r or { new = 0, failed = 0, err = "parou" }
            if ok then Safe.background("receitas", Inbox.apply, r) end
            for k, t in pairs(r.cert or {}) do require("repouso_tls").waiting[k] = t end
            answer(r)
            if D.saverWifiOff then pcall(D.saverWifiOff, D, was_on) end
            Inbox.mark(false)
        end
        local function task(budget)
            local r = Inbox.run({ src = src, asked = true, only = q.only, accepted = q.accepted, budget = budget })
            r.cert = r.err == "certificado" and require("repouso_tls").waiting or nil
            return r
        end
        local h = Bg.run("receitas", function()
            D.childMode(false)
            return task(Inbox.BUDGET)
        end, done, Inbox.BUDGET + 60, { asked = true, still = function()
            if D._suspended then return false, "Kindle bloqueado" end
            return true
        end })
        if not h then done(pcall(task, Inbox.FG_BUDGET)) end
    end
    if q.here then return go() end
    local ok, NM = pcall(require, "ui/network/manager")
    if ok and NM.runWhenOnline then NM:runWhenOnline(Safe.wrap("receitas com Wi-Fi", go)) else go() end
end

--- "Sincronizar ›": cb({ new, failed, err, id }). If the person doesn't turn Wi-Fi on, cb is not called.
--- The first time, with files already in the folder: err = "perguntar" and ask = how many; nothing was
--- read or deleted. `accepted`: the person agreed.
function Inbox.sync(cb, plugin, accepted) start({ cb = cb, plugin = plugin, accepted = accepted }) end

--- Download a link from the list now (also after the 3 attempts): cb({ new, failed, err, id }).
function Inbox.fetch(id, cb, plugin, here)
    local name = type(id) == "string" and id:match("^@(.+)$")
    local e = name and Recipes.inbox().entries[name]
    if not e then return cb and cb({ new = 0, failed = 0, err = "nao_existe" }) end
    if not e.url then return cb and cb({ new = 0, failed = 1, err = e.reason }) end
    start({ only = name, cb = cb, plugin = plugin, here = here })
end

--- A text or link sent straight from the phone (repouso_recipe_receive.lua), without Koofr.
--- `old`: the link the site refused; the recipe pasted later takes its place.
--- Returns { id, title }; { wait = id, title }, a link still to download (Inbox.fetch); or nil and reason.
function Inbox.take(text, old)
    local r, url, label = Inbox.read(text)
    local s, files = Recipes.inbox(), Recipes.files()
    if r then
        local name = type(old) == "string" and old:match("^@(.+)$")
        local e = name and s.entries[name]
        if e and not r.url then r.url, r.site = e.url, Parse.site(e.url) end
        r.title = r.title or e and e.title or T("Receita do celular")
        local id, bad = Recipes.save(r, { at = os.time() })
        if not id then return nil, bad end
        if e then
            s.entries[name] = nil
            if not e.phone then s.drop[name] = { sig = e.sig, at = os.time() } end -- (leaves Koofr next time)
            Recipes.setInbox(s)
            saveNow()
            os.remove(Recipes.rawPath(name))
        end
        return { id = id, title = r.title }
    end
    if not url then return nil, label end
    if not Inbox.allowed(url, true) then return nil, "endereco" end
    local key, waiting = Parse.key(url), 0
    for _, m in ipairs(files) do
        if Parse.key(m.url) == key then return { id = m.id, title = m.title } end -- already on the Kindle
    end
    for name, e in pairs(s.entries) do
        if Parse.key(e.url) == key then return { wait = "@" .. name, title = e.title } end
        if e.phone then waiting = waiting + 1 end
    end
    if #files >= Recipes.MAX then return nil, "cheio" end
    if waiting >= Inbox.MAX_PHONE then return nil, "links" end
    local n = 0
    local name
    repeat n = n + 1; name = "celular-" .. os.time() .. "-" .. n until not s.entries[name]
    -- keep: reading the Koofr folder does not remove it from the list
    s.entries[name] = { sig = "celular", url = url, title = label, at = os.time(), phone = true, keep = true }
    Recipes.setInbox(s)
    saveNow()
    return { wait = "@" .. name, title = label }
end

return Inbox
