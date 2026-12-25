--[[--
7.26: Receber do celular ›: sem instalar nada e sem o Koofr.

A janela mostra um código QR. O celular, no mesmo Wi-Fi, abre a página que o
próprio Kindle serve (repouso_recipe_server.lua): uma caixa para colar o link ou o
texto da receita. O texto é guardado na hora; o link é baixado no processo
separado, e a página conta se deu certo. Tudo fecha com a janela.

7.31: também o endereço do calendário. O que muda de um para o outro (a página, o
que fazer com o texto, a janela) está em Receive.recipes e Receive.calendar.
]]
local Parse = require("repouso_recipe_parse")
local Popup = require("repouso_popup")
local Safe = require("repouso_safe")
local Style = require("repouso_style")
local T = require("repouso_i18n").T
local UIManager = require("ui/uimanager")

local Receive = { active = nil } -- a janela aberta agora

local function inbox() return require("repouso_recipe_inbox") end
local function main() return package.loaded["repouso_main"] end

---------------------------------------------------------------------------
-- A página do celular
---------------------------------------------------------------------------
local ENTITY = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }
local function html(s) return (tostring(s):gsub('[&<>"]', ENTITY)) end
-- texto para dentro de um script ou de uma resposta: nada fecha a tag nem as aspas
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

-- 7.31: um calendário por endereço. Ele não é mostrado nem escrito em lugar nenhum além dos ajustes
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
-- O que chega
---------------------------------------------------------------------------
--- O endereço de um calendário e o servidor dele, ou nil e o motivo para a página.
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

--- Nada é gravado antes de a pessoa confirmar no Kindle.
function Receive.calendar.take(session, job, text)
    local url, host = Receive.calendar.read(text)
    if not url then job.s, job.m = "no", host; return end
    job.s, job.m, job.text = "ok", T("Chegou. Agora toque em Adicionar no Kindle."), nil
    session.popup:received(host, function() session.accepted = url end)
end

-- o que a página diz quando não deu certo; o link continua na lista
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
    self.popup:received(title, function() self.open_id = id end) -- 7.29: abre a última que chegou
end

function Session:tell()
    if self.kind == Receive.calendar then return Safe.call("receber do celular", self.on_change, self.accepted) end
    if not self.changed then return end
    self.changed = false
    local id = self.open_id -- 7.29: "Abrir a receita"
    self.open_id = nil
    if self.on_change then Safe.call("receitas", self.on_change, id) end
end

--- Um envio do celular. Devolve o número dele, para a página perguntar depois.
function Session:post(text, n)
    if self.last and self.last.text == text and self.last.s ~= "no" then return self.last.n end -- o mesmo, outra vez
    if self.last then self.last.text = nil end
    local job = { n = #self.jobs + 1, text = text }
    self.jobs[job.n], self.last = job, job
    pcall(function() UIManager.event_hook:execute("InputEvent") end) -- conta como uso: o Kindle não dorme no meio
    if self.kind.take then self.kind.take(self, job, text) else self:recipe(job, text, n and self.jobs[n]) end
    return job.n
end

--- Uma receita: o texto entra agora; o link é baixado depois. `before`: o envio que não deu certo.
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
    self.changed = true -- o link já está na lista
    -- depois de responder à página: abrir o outro processo leva um instante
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

--- Fecha a janela, a porta e o firewall; e solta o Wi-Fi que só ela usava.
function Session:close(why)
    if self.closed then return end
    self.closed = true
    if Receive.active == self then Receive.active = nil end
    if self.server then self.server:stop(why) end
    if self.popup and not self.popup.gone then UIManager:close(self.popup) end
    local D = main()
    D._downloads = math.max(0, (D._downloads or 1) - 1)
    if D.saverWifiOff then pcall(D.saverWifiOff, D, self.was_on) end
    -- (na próxima volta: esta pode ser o fechamento da própria janela)
    UIManager:nextTick(function() self:tell() end)
    if why == "rede" then Popup.brief(T("O Wi-Fi caiu.")) end
    if why == "erro" then Popup.brief(T("Algo deu errado. Abra de novo.")) end
end

---------------------------------------------------------------------------
-- A janela
---------------------------------------------------------------------------
-- o código com a margem branca que a câmera precisa (4 quadradinhos), já na imagem: assim ele
-- fica preto no branco também no tema escuro e no modo noturno do KOReader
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
    local low = hint:getSize().h -- a janela não muda de tamanho quando chega uma receita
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
        -- o × e o toque fora só fecham
        self.buttons[1] = { text = T(session.kind.button), callback = function()
            accept()
            session:close("botão")
        end }
        self:build()
        UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
    end
    -- bloquear, desligar o Wi-Fi ou sair do KOReader: fecha antes
    for ev, why in pairs({ onSuspend = "bloqueio", onNetworkDisconnecting = "rede", onNetworkDisconnected = "rede",
        onPowerOff = "saída", onReboot = "saída", onExit = "saída", onRestart = "saída" }) do
        popup[ev] = function() session:close(why) end
    end
    return popup
end

--- Dá para receber aqui?
function Receive.available()
    return (pcall(require, "socket")) and (pcall(require, "ui/network/manager"))
end

--- Abre a janela; pede o Wi-Fi, se estiver desligado (recusou: nada acontece).
--- `on_change(id)`: a lista mudou; `id`: a receita a abrir (ao fechar a janela, ou quando um download acaba depois).
--- `kind` (7.31): Receive.calendar: on_change(endereço), ou sem ele, se nada foi aceito. Sem `kind`, receitas.
function Receive.open(plugin, on_change, kind)
    if Receive.active then return end
    local Recipes, D = require("repouso_recipes"), main()
    kind = kind or Receive.recipes
    if kind == Receive.recipes and #Recipes.files() >= Recipes.MAX then return Popup.brief(inbox().reason("cheio")) end
    local was_on = D.wifiOn and D.wifiOn()
    local function go()
        if Receive.active or D._suspended then return end -- (o Wi-Fi demorou, e o Kindle já foi bloqueado)
        local s = setmetatable({ plugin = plugin, on_change = on_change, kind = kind, jobs = {}, was_on = was_on }, Session)
        local ok, srv = pcall(require("repouso_recipe_server").start, {
            page = function(nonce) return Receive.page(nonce, kind) end, post = function(text, n) return s:post(text, n) end,
            status = function(n) return s:status(n) end,
            -- fora da vez do servidor: fechar uma janela ali mexeria na lista que o KOReader está percorrendo
            on_stop = function(why) UIManager:nextTick(function() s:close(why) end) end,
        })
        if not ok or not srv then
            if not ok then Safe.background("receber do celular", error, srv, 0) end
            if D.saverWifiOff then pcall(D.saverWifiOff, D, was_on) end
            if kind == Receive.calendar then Safe.call("receber do celular", on_change) end
            return Popup.brief(T("Não deu para abrir. Veja se o Kindle está ligado ao Wi-Fi de casa."))
        end
        s.server, Receive.active = srv, s
        D._downloads = (D._downloads or 0) + 1 -- (o saverWifiOff espera)
        local okw, popup = pcall(window, s, srv.url)
        if not okw then
            s:close("erro")
            return Safe.background("receber do celular", error, popup, 0)
        end
        s.popup = popup
        UIManager:show(popup)
    end
    local ok, NM = pcall(require, "ui/network/manager")
    local wait = ok and (NM.runWhenConnected or NM.runWhenOnline) -- basta a rede de casa
    if wait then wait(NM, Safe.wrap("receber do celular", go)) else go() end
end

return Receive
