--[[--
7.26: a caixa de entrada das receitas.

O celular deixa um link (ou a própria receita, em .md ou .txt) na pasta Receitas do
Koofr. Aqui o Kindle lê essa pasta, baixa a página, guarda a receita no cartão e só
então apaga o link do servidor. A ordem importa: uma queda em qualquer ponto deixa o
link lá, e a receita que já entrou é reconhecida pelo endereço, sem repetir.

- Usa o servidor que já está no Armazenamento em nuvem do KOReader; a senha só vai
  para ele, nunca para o site da receita.
- Só anda junto de uma atualização que já ligou o Wi-Fi, ou quando você pede.
- Só sites públicos: nada de endereço da rede de casa, nem num redirecionamento.
- Um site que recusa é respeitado: o link fica na lista, sem novas tentativas sozinho.
- Baixar é no processo separado; ele não mexe nos ajustes: devolve o que mudou.
]]
local Parse = require("repouso_recipe_parse")
local Recipes = require("repouso_recipes")
local T = require("repouso_i18n").T

local Inbox = {
    FOLDER = "Receitas",
    MAX_PAGE = 1536 * 1024,      -- uma página
    MAX_NOTE = 64 * 1024,        -- um arquivo da caixa
    MAX_FILES = 40,              -- arquivos lidos por vez
    PAGES_AUTO = 5, PAGES_ASKED = 15,
    MAX_TRIES = 3,               -- depois disto, só por "tentar de novo"
    EVERY = 900,                 -- no automático, no máximo de 15 em 15 min
    BUDGET = 150, FG_BUDGET = 40, -- segundos por vez (sem o processo separado, a tela espera)
    TIMEOUT = { 10, 30 },
    DROP_SECS = 30 * 86400,
    MAX_PHONE = 20,              -- links mandados direto do celular, à espera
}

---------------------------------------------------------------------------
-- Motivos (códigos para as telas) e os textos
---------------------------------------------------------------------------
local REASONS = {
    sem_koofr = "Falta o Koofr no Armazenamento em nuvem do KOReader.",
    no_cofre = "A pasta Receitas ficaria dentro do cofre do Obsidian. Escolha uma pasta só para o cofre.",
    senha = "O Koofr recusou o usuário ou a senha.",
    servidor = "O Koofr não respondeu direito. Tente mais tarde.",
    sem_rede = "Sem internet agora. Tente mais tarde.",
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
--- O texto de um motivo, no idioma da tela.
function Inbox.reason(code) return code and T(REASONS[code] or REASONS.parou) or nil end

-- não adianta tentar de novo sozinho
local FINAL = { recusou = true, nao_existe = true, grande = true, sem_receita = true, vazio = true, endereco = true }

---------------------------------------------------------------------------
-- Servidor
---------------------------------------------------------------------------
local function main() return package.loaded["repouso_main"] end
local function http() return require("repouso_http") end
local function pathOf(url) return (tostring(url):match("^%a+://[^/]*/*(.-)/*$") or "") end
local function under(path, dir) return dir == "" or path == dir or path:sub(1, #dir + 1) == dir .. "/" end

--- { address, user, pass }, ou nil e o motivo. Prefere um servidor do Koofr.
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
    -- a raiz da conta, mesmo que o endereço já aponte para uma pasta
    local address = srv.address:match("^(https?://[^/]*koofr[^/]*/dav/[^/]+)") or srv.address
    if vault_srv and Parse.host(vault_srv.address) == Parse.host(address) then
        local function join(a, b) return ((pathOf(a) .. "/" .. b):gsub("//+", "/"):gsub("^/", ""):gsub("/$", "")) end
        local v = join(vault_srv.address, tostring(D:getSetting("obsidian_remote") or vault_srv.folder or ""))
        local box = join(address, Inbox.FOLDER)
        if under(box, v) or under(v, box) then return nil, "no_cofre" end
    end
    local dir = D:getSetting("obsidian_vault") -- a cópia do cofre no Kindle também não pode conter as receitas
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

local function serverReason(code)
    if code == 401 or code == 403 then return "senha" end
    return code and "servidor" or "sem_rede"
end

local PROPFIND = '<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/>'
    .. "<d:getetag/><d:getlastmodified/><d:getcontentlength/></d:prop></d:propfind>"

--- Os arquivos da caixa: { {name, sig, size}… }, ou nil e o motivo. `create`: se a pasta não existe, cria.
local function listBox(src, create)
    local Vault = require("repouso_vault")
    local body, _, code = call(src, "", { method = "PROPFIND", accept = "application/xml", max_body = 2 * 1024 * 1024,
        headers = { Depth = "1", ["Content-Type"] = "application/xml; charset=utf-8" },
        body = PROPFIND })
    if code == 404 then
        if not create then return {} end
        local made, _, code2 = call(src, "", { method = "MKCOL", ok_codes = { 201, 204, 405 } })
        if not made then return nil, serverReason(code2) end
        return {}
    end
    if not body then return nil, serverReason(code) end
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

--- Tira o arquivo da caixa, só se ainda é o que o Kindle leu (`sig`): outro com
--- o mesmo nome, posto lá nesse meio-tempo, fica e entra na próxima.
--- 7.28: o que veio do celular vai já para o cartão (o setInbox espera uns minutos).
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
-- O site
---------------------------------------------------------------------------
local function privateIp(ip)
    local a, b, c = ip:match("^(%d+)%.(%d+)%.(%d+)%.%d+$")
    if a then
        a, b, c = tonumber(a), tonumber(b), tonumber(c)
        return a == 0 or a == 10 or a == 127 or a >= 224 or (a == 169 and b == 254)
            or (a == 100 and b >= 64 and b <= 127)
            or (a == 172 and b >= 16 and b <= 31) or (a == 192 and (b == 168 or b == 0 and (c == 0 or c == 2)))
            or (a == 198 and (b == 18 or b == 19 or b == 51 and c == 100)) or (a == 203 and b == 0 and c == 113)
    end
    ip = ip:lower() -- IPv6: só a faixa pública, sem os túneis que escondem um IPv4
    return not ip:match("^[23]%x%x%x:") or ip:match("^2002:") ~= nil or ip:match("^2001:0*:") ~= nil
        or ip:match("^2001:0?db8:") ~= nil
end

--- Os endereços de um nome (trocado nos testes).
function Inbox.lookup(host)
    local ok, list = pcall(function() return require("socket").dns.getaddrinfo(host) end)
    local out = {}
    for _, e in ipairs(ok and type(list) == "table" and list or {}) do out[#out + 1] = e.addr end
    return out
end

--- Um site público? true; ou false e o motivo. `quick`: só pela escrita, sem perguntar à rede.
function Inbox.allowed(url, quick)
    local auth = tostring(url):match("^https?://([^/?#\\]+)")
    if not auth or #url > 2000 or url:find("[%s%c\\]") or auth:find("@", 1, true) then return false, "endereco" end
    local host, port = auth:lower():match("^([%w%-%.]+):?(%d*)$")
    if not host or not (port == "" or port == "80" or port == "443") then return false, "endereco" end
    -- só nomes, nunca números ("127.0.0.1", "2130706433", "0x7f.1")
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

--- Baixa e lê a página: receita; ou nil, motivo e o texto da página.
local function fetchPage(url)
    local ok, why = Inbox.allowed(url)
    if not ok then return nil, why end
    local H, last = http(), url
    if H.background and H.isDown() then return nil, "sem_rede" end
    local state = H.state() -- um site fora do ar não faz o resto do Repouso achar que a rede caiu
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

--- O que veio num texto: a receita; ou nil, o link e o título dele; ou nil, nil e o motivo.
function Inbox.read(text)
    local url, rest = Parse.link(text)
    rest = rest:gsub('^%s*"', ""):gsub('"%s*$', "") -- o Chrome põe aspas no trecho compartilhado
    local r, fm = Parse.text(rest)
    -- a receita inteira (escrita ou selecionada no navegador), ou só o link com o título?
    if fm.fonte or #rest > 300 or #r.ingredients > 0 or (not url and #r.steps > 0) then
        r = Parse.text(fm.fonte and text or rest)
        r.url = r.url or url
        if Parse.key(r.url) == nil then r.url = nil end
        r.site = r.site or Parse.site(r.url)
        r.title = r.title or Parse.slugTitle(r.url)
        if #r.ingredients + #r.steps == 0 then return nil, nil, "vazio" end
        if r.cut then return nil, nil, "grande" end -- não coube inteira
        return r
    end
    if not url then return nil, nil, "vazio" end
    if not Parse.key(url) then return nil, nil, "endereco" end -- (não guarda: pode ter uma senha)
    local label = Parse.clean(rest):gsub("\n", " "):gsub('^[%s%-–|:"]+', ""):gsub('[%s%-–|:"]+$', "")
    return nil, url, #label > 2 and Parse.cut(label, 100) or Parse.slugTitle(url)
end

---------------------------------------------------------------------------
-- Uma passada pela caixa (no processo separado)
---------------------------------------------------------------------------
--- o: { src, asked, only = nome do arquivo, budget }. Devolve só o que mudou:
--- { new, failed, err, id, listed, seen, entries, dropped }. Quem chamou aplica (Inbox.apply).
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
        if e.phone then o.src = nil end -- veio direto do celular: o Koofr nem é consultado
        files = { { name = o.only, sig = e.sig, size = 0 } }
    else
        files, why = listBox(o.src, o.asked)
        if not files then res.err = why; return res end
        -- a pasta já existia, com arquivos: antes de tocar neles, a pessoa responde uma vez
        if not s.on and not o.accepted and #files > 0 then
            res.err, res.ask = "perguntar", #files
            return res
        end
        res.listed = true
    end

    -- guarda; só com o arquivo relido do cartão o link sai do servidor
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
    -- devolve o motivo que faz parar a passada inteira
    local function one(f)
        local drop = s.drop[f.name]
        if drop and drop.sig == f.sig and not o.only then -- você excluiu
            if removeLink(o.src, f.name, f.sig) then res.dropped[#res.dropped + 1] = f.name end
            return
        end
        res.seen[f.name] = true
        if by_file[f.name .. "|" .. f.sig] then -- já entrou; só faltou apagar o link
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
                return serverReason(code)
            end
            local r, url, label = Inbox.read(text)
            if r then -- a receita veio no próprio arquivo
                r.title = r.title or f.name:gsub("%.%w+$", "")
                local id, bad = keep(f, r)
                if bad == "grande" then return fail(f, e, bad) end
                return not id and bad or nil
            end
            if not url then return fail(f, e, label) end -- (grande: o arquivo fica no Koofr)
            e.url, e.title = url, label
        end
        if by_url[Parse.key(e.url)] then -- a mesma receita outra vez
            res.id = by_url[Parse.key(e.url)]
            removeLink(o.src, f.name, f.sig)
            res.entries[f.name] = false
            return
        end
        pages = pages + 1
        if pages > max_pages or os.time() + Inbox.TIMEOUT[2] > deadline then
            res.entries[f.name] = e -- fica como link para a próxima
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
        if bad == "sem_rede" then res.entries[f.name] = e; return bad end -- não conta como tentativa
        fail(f, e, bad, raw)
    end
    if #Recipes.files() >= Recipes.MAX then res.err = "cheio" end
    for _, f in ipairs(files) do
        if res.err or work >= Inbox.MAX_FILES or os.time() > deadline then
            res.seen[f.name] = true -- continua na lista; vai na próxima
        else
            res.err = one(f)
        end
    end
    return res
end

---------------------------------------------------------------------------
-- No KOReader: aplicar, pedir, contar
---------------------------------------------------------------------------
--- Junta aos ajustes o que a passada mudou. O que você excluiu enquanto isso continua excluído.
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
        for name, e in pairs(s.entries) do -- você apagou o link no Koofr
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
    if res.new > 0 or res.failed > 0 or res.err then -- sem endereço nem nome no registro
        require("repouso_log").info(string.format("receitas: %d nova(s), %d sem baixar%s", res.new, res.failed,
            res.err and " (" .. res.err .. ")" or ""))
    end
end

--- O processo separado caiu ou passou do tempo: depois de 3 vezes, só quando você pedir.
function Inbox.crashed()
    local s = Recipes.inbox()
    s.crash = (tonumber(s.crash) or 0) + 1
    Recipes.setInbox(s)
end

local busy, queue = nil, {}
local start
--- Uma passada por vez (a marca vence em 6 min: um processo morto não trava).
function Inbox.busy() return busy ~= nil and os.time() - busy < 360 end
function Inbox.mark(on)
    busy = on and os.time() or nil
    if not on and #queue > 0 then start(table.remove(queue, 1)) end
end

--- Entra nesta atualização? Só se a pessoa já usou as receitas (o 1º Sincronizar liga).
function Inbox.due(silent, now)
    local s = Recipes.inbox()
    if not s.on or Inbox.busy() then return false end
    if not silent then return Inbox.ready() end
    now = now or os.time()
    local age = now - (tonumber(s.last) or 0)
    if (s.crash or 0) >= 3 or (age >= 0 and age < Inbox.EVERY) or not main():canDoExtraNetwork() then return false end
    return Inbox.ready()
end

--- A etapa da atualização (repouso_sync.lua): roda no processo separado.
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

--- Depois da etapa, no KOReader.
function Inbox.finished(r)
    if type(r) == "table" and r.recipes then return Inbox.apply(r.recipes) end
    local last = require("repouso_bg").last or {}
    local err = last.name == "receitas" and last.err
    if err == "tempo esgotado" or err == "o processo terminou sem resposta" then Inbox.crashed() end
end

--- q: { only, cb, plugin, here = o Wi-Fi já está em uso }. Liga o Wi-Fi se preciso e roda no processo separado.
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
        D._downloads = (D._downloads or 0) + 1 -- (o saverWifiOff espera)
        local function done(ok, r)
            D._downloads = math.max(0, (D._downloads or 1) - 1)
            r = ok and type(r) == "table" and r or { new = 0, failed = 0, err = "parou" }
            if ok then Safe.background("receitas", Inbox.apply, r) end
            answer(r)
            if D.saverWifiOff then pcall(D.saverWifiOff, D, was_on) end
            Inbox.mark(false)
        end
        local function task(budget)
            return Inbox.run({ src = src, asked = true, only = q.only, accepted = q.accepted, budget = budget })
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

--- "Sincronizar ›": cb({ new, failed, err, id }). Se a pessoa não ligar o Wi-Fi, cb não é chamado.
--- Na primeira vez, com arquivos já na pasta: err = "perguntar" e ask = quantos; nada foi
--- lido nem apagado. `accepted`: a pessoa concordou.
function Inbox.sync(cb, plugin, accepted) start({ cb = cb, plugin = plugin, accepted = accepted }) end

--- Baixar agora um link da lista (também depois das 3 tentativas): cb({ new, failed, err, id }).
function Inbox.fetch(id, cb, plugin, here)
    local name = type(id) == "string" and id:match("^@(.+)$")
    local e = name and Recipes.inbox().entries[name]
    if not e then return cb and cb({ new = 0, failed = 0, err = "nao_existe" }) end
    if not e.url then return cb and cb({ new = 0, failed = 1, err = e.reason }) end
    start({ only = name, cb = cb, plugin = plugin, here = here })
end

--- Um texto ou link mandado direto do celular (repouso_recipe_receive.lua), sem o Koofr.
--- `old`: o link que o site recusou; a receita colada depois entra no lugar dele.
--- Devolve { id, title }; { wait = id, title }, um link que falta baixar (Inbox.fetch); ou nil e o motivo.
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
            if not e.phone then s.drop[name] = { sig = e.sig, at = os.time() } end -- (sai do Koofr na próxima vez)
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
        if Parse.key(m.url) == key then return { id = m.id, title = m.title } end -- já está no Kindle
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
    -- keep: a leitura da pasta do Koofr não o tira da lista
    s.entries[name] = { sig = "celular", url = url, title = label, at = os.time(), phone = true, keep = true }
    Recipes.setInbox(s)
    saveNow()
    return { wait = "@" .. name, title = label }
end

return Inbox
