--[[--
7.26: Receber do celular ›: nothing to install and no Koofr.

The window shows a QR code. The phone, on the same Wi-Fi, opens the page the
Kindle itself serves (repouso_recipe_server.lua): a box to paste the link or the
recipe text. Text is saved at once; a link is downloaded in the separate
process, and the page says whether it worked. Everything closes with the window.

7.31: also the calendar address. What changes between them (the page, what
to do with the text, the window) is in Receive.recipes and Receive.calendar.
]]
local Parse = require("repouso_recipe_parse")
local Popup = require("repouso_popup")
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local T = require("repouso_i18n").T
local UIManager = require("ui/uimanager")

local Receive = { active = nil } -- the window open now

local function inbox() return require("repouso_recipe_inbox") end
local function main() return package.loaded["repouso_main"] end

---------------------------------------------------------------------------
-- The phone page
---------------------------------------------------------------------------
local ENTITY = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }
local function html(s) return (tostring(s):gsub('[&<>"]', ENTITY)) end
-- text into a script or a reply: nothing closes the tag or the quotes
local function quote(s)
    return '"' .. tostring(s):gsub('[%c"\\<>&]', function(c) return string.format("\\u%04x", c:byte()) end)
        :gsub("\226\128[\168\169]", " ") .. '"'
end
local function json(t)
    local out = {}
    for k, v in pairs(t) do out[#out + 1] = quote(k) .. ":" .. (type(v) == "number" and tostring(v) or quote(v)) end
    return "{" .. table.concat(out, ",") .. "}"
end

-- luacheck: push no max line length
local PAGE = [[<!DOCTYPE html>
<html lang="$lang"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="icon" href="data:,"><title>$title</title>
<style nonce="$nonce">
:root{color-scheme:light dark}*{box-sizing:border-box}
body{margin:0 auto;padding:24px 20px;max-width:560px;font:18px/1.45 system-ui,sans-serif;background:#fff;color:#111}
h1{font-size:26px;line-height:1.2;margin:0 0 20px}label{display:block;margin:0 0 10px}
p{margin:0 0 16px}textarea,input{display:block;width:100%;padding:14px;font:inherit;color:inherit;background:transparent;border:2px solid #767676;border-radius:12px}
textarea{resize:none;height:36vh;min-height:150px}
button{display:block;width:100%;min-height:60px;margin:16px 0 0;font:600 20px system-ui,sans-serif;border:0;border-radius:12px;background:#111;color:#fff}
button:disabled{opacity:.5}
#r{margin:20px 0 0;min-height:3em}#r b{display:block;overflow-wrap:anywhere}#r.no{border-left:5px solid currentColor;padding-left:14px}
@media(prefers-color-scheme:dark){body{background:#121212;color:#eee}button{background:#eee;color:#111}}
</style></head><body><h1>$title</h1>$help
<label for="t">$label</label>$field
<button id="b" type="button">$send</button><div id="r" role="status" aria-live="polite"></div>
<script nonce="$nonce">
(function(){
var M=$words,home=location.pathname,t=document.getElementById("t"),b=document.getElementById("b"),r=document.getElementById("r"),old="";
function say(kind,text,name){r.className=kind;r.textContent="";if(name){var x=document.createElement("b");x.textContent=name;r.appendChild(x)}r.appendChild(document.createTextNode(text));b.disabled=kind==="wait"}
function ask(how,url,data,cb){var x=new XMLHttpRequest();x.open(how,url);x.timeout=20000;
x.onload=function(){var j=null;if(x.status===200){try{j=JSON.parse(x.responseText)}catch(e){}}cb(j,x.status)};
x.onerror=x.ontimeout=function(){cb(null,0)};x.send(data)}
function show(j,misses,since){
if(!j){if(misses>4)return say("no",M.gone);return later(null,misses+1,since)}
if(j.s==="wait"){if(Date.now()-since>120000){t.value="";return say("",M.slow,j.t)}say("wait",j.m,j.t);return later(j,0,since)}
old=j.s==="no"&&j.old?"/"+j.n:"";if(j.s==="ok"||j.old)t.value="";say(j.s,j.m,j.t)}
var last="";
function later(j,misses,since){if(j)last="/"+j.n;setTimeout(function(){ask("GET",home+last,null,function(x){show(x,misses,since)})},1500)}
b.onclick=function(){var v=t.value;if(!v.trim())return t.focus();
if(new Blob([v]).size>$max)return say("no",M.big);
say("wait",M.sending);ask("POST",home+old,v,function(j,code){
if(!j)return say("no",code===413?M.big:M.gone);show(j,0,Date.now())})};
})();
</script></body></html>
]]
-- luacheck: pop

function Receive.page(nonce, kind)
    kind = kind or Receive.recipes
    local p = kind.page()
    local v = { lang = require("repouso_i18n").lang == "pt" and "pt-BR" or require("repouso_i18n").lang, nonce = nonce,
        title = html(p.title), label = html(p.label), field = p.field, help = p.help and "<p>" .. html(p.help) .. "</p>" or "",
        send = html(T("Enviar")), max = tostring(require("repouso_recipe_server").MAX_BODY),
        words = json({ sending = T("Enviando…"), big = p.big, slow = p.slow or "",
            gone = T("O Kindle não respondeu. Veja se a janela do código continua aberta nele.") }) }
    return (PAGE:gsub("%$(%l+)", v))
end

Receive.recipes = {
    page = function()
        return { title = T("Receita para o Kindle"), label = T("Cole o link ou o texto da receita"),
            field = '<textarea id="t" autocapitalize="off" spellcheck="false"></textarea>',
            big = inbox().reason("grande"), slow = T("Ainda está baixando. O link ficou na lista do Kindle.") }
    end,
    hint = "Aponte a câmera do celular. Os dois precisam estar no mesmo Wi-Fi.",
    got = "Recebida:", button = "Abrir a receita",
}

-- 7.31: a calendar by address. It is not shown or written anywhere but the settings
Receive.calendar = {
    MAX = 2000,
    page = function()
        return { title = T("Calendário para o Kindle"),
            help = T("No computador, abra o Google Agenda: Configurações, a sua agenda, Endereço secreto no formato iCal."),
            label = T("Cole o endereço"), big = T("Este endereço é longo demais."),
            field = '<input id="t" type="url" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" '
                .. 'placeholder="https://…/basic.ics">' }
    end,
    hint = "Aponte a câmera do celular. O envio não é cifrado: use um Wi-Fi de confiança.",
    got = "Endereço recebido:", button = "Adicionar",
}

---------------------------------------------------------------------------
-- What arrives
---------------------------------------------------------------------------
--- A calendar address and its server, or nil and the reason for the page.
function Receive.calendar.read(text)
    local url = tostring(text):gsub("^%s+", ""):gsub("%s+$", "")
    if #url > Receive.calendar.MAX then return nil, T("Este endereço é longo demais.") end
    local CalDav = require("repouso_caldav")
    url = CalDav.normalize(url) or url:gsub("^%a+://", string.lower)
    local host = not url:find("[%s%c]") and (url:match("^https?://([^/?#]+)") or url:match("^webcal://([^/?#]+)")
        or CalDav.isCalDav(url) and CalDav.realUrl(url):match("^%a+://([^/?#]+)"))
    host = host and host:gsub("^.*@", ""):gsub(":%d*$", "")
    if not host or not host:find("^[%w%.%-]+$") then return nil, T("O endereço deve começar com https://.") end
    return url, host
end

--- Nothing is saved before the person confirms on the Kindle.
function Receive.calendar.take(session, job, text)
    local url, host = Receive.calendar.read(text)
    if not url then job.s, job.m = "no", host; return end
    job.s, job.m, job.text = "ok", T("Chegou. Agora toque em Adicionar no Kindle."), nil
    session.popup:received(host, function() session.accepted = url end)
end

-- what the page says when it didn't work; the link stays listed
local PASTE = { recusou = "O site não deixou baixar.", sem_receita = "Não achei uma receita nesta página.",
    fora_do_ar = "O site não respondeu.", nao_existe = "A página não existe mais.",
    grande = "A página é grande demais para o Kindle.",
    parou = "O download parou no meio.", sem_rede = "O Kindle está sem internet." }

local Session = {}
Session.__index = Session

function Session:finish(job, title, id)
    job.s, job.m, job.t = "ok", T("Recebida. Pode enviar outra."), title
    self.changed = true
    if self.closed then return self:tell() end
    self.popup:received(title, function() self.open_id = id end) -- 7.29: opens the last one that arrived
end

function Session:tell()
    if self.kind == Receive.calendar then return Safe.call("receber do celular", self.on_change, self.accepted) end
    if not self.changed then return end
    self.changed = false
    local id = self.open_id -- 7.29: "Abrir a receita"
    self.open_id = nil
    if self.on_change then Safe.call("receitas", self.on_change, id) end
end

--- A submission from the phone. Returns its number, for the page to ask later.
function Session:post(text, n)
    if self.last and self.last.text == text and self.last.s ~= "no" then return self.last.n end -- the same one again
    if self.last then self.last.text = nil end
    local job = { n = #self.jobs + 1, text = text }
    self.jobs[job.n], self.last = job, job
    pcall(function() UIManager.event_hook:execute("InputEvent") end) -- counts as use: the Kindle does not sleep midway
    if self.kind.take then self.kind.take(self, job, text) else self:recipe(job, text, n and self.jobs[n]) end
    return job.n
end

--- A recipe: text goes in now; a link is downloaded later. `before`: the submission that failed.
function Session:recipe(job, text, before)
    local Inbox = inbox()
    local ok, got, why = pcall(Inbox.take, text, before and before.s == "no" and before.entry or nil)
    if not ok then
        Safe.background("receber do celular", error, got, 0)
        got, why = nil, "gravar"
    end
    if not got then
        job.s, job.m = "no", why == "vazio" and T("Não achei um link nem uma receita neste texto.") or Inbox.reason(why)
        return
    end
    if got.id then return self:finish(job, got.title, got.id) end
    job.s, job.m, job.t, job.entry = "wait", T("Baixando do site…"), got.title, got.wait
    self.changed = true -- the link is already listed
    -- after replying to the page: starting the other process takes a moment
    UIManager:scheduleIn(0.3, function()
        Safe.background("receber do celular", Inbox.fetch, got.wait, function(res) self:downloaded(job, res) end,
            self.plugin, true)
    end)
end

function Session:downloaded(job, res)
    local R = require("repouso_recipes")
    if res.id then
        local r = R.get(res.id)
        return self:finish(job, r and r.title or job.t, res.id)
    end
    local e = R.inbox().entries[job.entry:sub(2)]
    local why = res.err or e and e.reason or "parou"
    job.s, job.m = "no", inbox().reason(why)
    if PASTE[why] and e then
        job.old = 1
        job.m = T(PASTE[why]) .. " " .. T("Copie o texto da receita no site e cole aqui. (O link ficou na lista.)")
    end
    self.changed = true
    if self.closed then self:tell() end
end

function Session:status(n)
    local job = self.jobs[n]
    return job and json({ n = job.n, s = job.s, m = job.m, t = job.t, old = job.old }) or nil
end

--- Closes the window, port and firewall; and releases the Wi-Fi only it was using.
function Session:close(why)
    if self.closed then return end
    self.closed = true
    if Receive.active == self then Receive.active = nil end
    if self.server then self.server:stop(why) end
    if self.popup and not self.popup.gone then UIManager:close(self.popup) end
    local D = main()
    D._downloads = math.max(0, (D._downloads or 1) - 1)
    if D.saverWifiOff then pcall(D.saverWifiOff, D, self.was_on) end
    -- (on the next turn: this may be the closing of the window itself)
    UIManager:nextTick(function() self:tell() end)
    if why == "rede" then Popup.brief(T("O Wi-Fi caiu.")) end
    if why == "erro" then Popup.brief(T("Algo deu errado. Abra de novo.")) end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- the code with the white margin the camera needs (4 little squares), already in the image: so it
-- stays black on white also in the dark theme and in KOReader's night mode
local function qrImage(text, side)
    local ok, w = pcall(function()
        local Blitbuffer = require("ffi/blitbuffer")
        local inner = math.floor(side * 0.8)
        local QR = require("ui/widget/qrwidget"):new{ text = text, width = inner, height = inner }
        local code = QR.image
        local n = code:getWidth()
        local bb = Blitbuffer.new(side, side)
        bb:fill(Blitbuffer.COLOR_WHITE)
        local at = math.floor((side - n) / 2)
        bb:blitFrom(code, at, at, 0, 0, n, n)
        code:free()
        return require("ui/widget/imagewidget"):new{ image = bb, width = side, height = side }
    end)
    return ok and w or nil
end

local function window(session, url)
    local View, Font = require("repouso_view"), require("ui/font")
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local VerticalGroup, VerticalSpan = require("ui/widget/verticalgroup"), require("ui/widget/verticalspan")
    local CenterContainer, Geom = require("ui/widget/container/centercontainer"), require("ui/geometry")
    local c, w = View.palette(session.plugin:isDarkRender()), Popup.contentWidth()
    local regular, bold = View.resolveFonts()
    local function text(t, k, font)
        return TextBoxWidget:new{ text = t, face = Font:getFace(font or regular, Style.fsize(k, 9)), width = w,
            alignment = "center", fgcolor = c.text, bgcolor = c.bg, line_height = 0.3 }
    end
    local hint = text(T(session.kind.hint), 0.034)
    local address = text((url:gsub("^http://", "")), 0.032, bold)
    local gap = Style.px(12)
    local room = Popup.contentHeight(false, 1) - hint:getSize().h - address:getSize().h - 3 * gap
    local side = math.floor(math.min(w, room, Style.px(460)))
    local qr = qrImage(url, side)
    local top = qr and CenterContainer:new{ dimen = Geom:new{ w = w, h = side }, qr } or VerticalSpan:new{ width = gap }
    local low = hint:getSize().h -- the window does not change size when a recipe arrives
    local content = VerticalGroup:new{ align = "left", top, VerticalSpan:new{ width = gap }, address,
        VerticalSpan:new{ width = gap }, hint, VerticalSpan:new{ width = 0 } }
    local popup
    popup = Popup:new{ title = T("Receber do celular"), colors = c, content = content,
        buttons = { { text = T("Cancelar"), callback = function() session:close("botão") end } },
        on_close = function() popup.gone = true; session:close("janela") end }
    function popup:received(title, accept)
        local t = text(T(session.kind.got) .. " " .. Parse.cut(title, 60), 0.034)
        content[5], content[6] = t, VerticalSpan:new{ width = math.max(0, low - t:getSize().h) }
        if content.resetLayout then content:resetLayout() end
        -- the × and a tap outside only close
        self.buttons[1] = { text = T(session.kind.button), callback = function()
            accept()
            session:close("botão")
        end }
        self:build()
        UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
    end
    -- locking, turning Wi-Fi off or leaving KOReader: closes first
    for ev, why in pairs({ onSuspend = "bloqueio", onNetworkDisconnecting = "rede", onNetworkDisconnected = "rede",
        onPowerOff = "saída", onReboot = "saída", onExit = "saída", onRestart = "saída" }) do
        popup[ev] = function() session:close(why) end
    end
    return popup
end

--- Can it receive here?
function Receive.available()
    return (pcall(require, "socket")) and (pcall(require, "ui/network/manager"))
end

--- Opens the window; asks for Wi-Fi if off (refused: nothing happens).
--- `on_change(id)`: list changed; `id`: recipe to open (on closing the window or after a later download).
--- `kind` (7.31): Receive.calendar: on_change(address), or none if nothing was accepted. No `kind`, recipes.
function Receive.open(plugin, on_change, kind)
    if Receive.active then return end
    local Recipes, D = require("repouso_recipes"), main()
    kind = kind or Receive.recipes
    if kind == Receive.recipes and #Recipes.files() >= Recipes.MAX then return Popup.brief(inbox().reason("cheio")) end
    local was_on = D.wifiOn and D.wifiOn()
    local function go()
        if Receive.active or D._suspended then return end -- (Wi-Fi took too long, and the Kindle was already locked)
        local s = setmetatable({ plugin = plugin, on_change = on_change, kind = kind, jobs = {}, was_on = was_on }, Session)
        local ok, srv = pcall(require("repouso_recipe_server").start, {
            page = function(nonce) return Receive.page(nonce, kind) end, post = function(text, n) return s:post(text, n) end,
            status = function(n) return s:status(n) end,
            -- outside the server's turn: closing a window there would touch the list KOReader is iterating
            on_stop = function(why) UIManager:nextTick(function() s:close(why) end) end,
        })
        if not ok or not srv then
            if not ok then Safe.background("receber do celular", error, srv, 0) end
            if D.saverWifiOff then pcall(D.saverWifiOff, D, was_on) end
            if kind == Receive.calendar then Safe.call("receber do celular", on_change) end
            return Popup.brief(T("Não deu para abrir. Veja se o Kindle está ligado ao Wi-Fi de casa."))
        end
        s.server, Receive.active = srv, s
        D._downloads = (D._downloads or 0) + 1 -- (saverWifiOff waits)
        local okw, popup = pcall(window, s, srv.url)
        if not okw then
            s:close("erro")
            return Safe.background("receber do celular", error, popup, 0)
        end
        s.popup = popup
        UIManager:show(popup)
    end
    local ok, NM = pcall(require, "ui/network/manager")
    local wait = ok and (NM.runWhenConnected or NM.runWhenOnline) -- the home network is enough
    if wait then wait(NM, Safe.wrap("receber do celular", go)) else go() end
end

return Receive
