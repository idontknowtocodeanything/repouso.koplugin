-- 4.8: painel e tela de descanso diferentes à primeira vista.
local T = require("testlib")
local S = require("stubs")
local V = require("repouso_view")

local Main = require("main")
local plug = Main:new{ ui = { menu = { registerToMainMenu = function() end } } }
pcall(function() plug:init() end)

local function find(view, pred)
    local hit
    local function walk(w, depth)
        if hit or type(w) ~= "table" or depth > 40 then return end
        if pred(w) then hit = w return end
        for _, ch in ipairs(w) do walk(ch, depth + 1) end
    end
    walk(view, 0)
    return hit
end
local function hasText(view, needle)
    return find(view, function(w) return type(w.text) == "string" and w.text:find(needle, 1, true) end) ~= nil
end
local function hasLockIcon(view)
    return find(view, function(w) return type(w.file) == "string" and w.file:find("cadeado", 1, true) end) ~= nil
end

T.suite("4.8: como sair da tela de descanso")
S.settings.screensaver_delay = nil
T.ok(Main.unlockHint():find("botão de ligar", 1, true), "padrão do Kindle: o botão de ligar")
S.settings.screensaver_delay = "tap"
T.ok(Main.unlockHint():find("toque na tela", 1, true), "até um toque: toque na tela")
S.settings.screensaver_delay = "gesture"
T.ok(Main.unlockHint():find("gesto", 1, true), "até o gesto: o gesto de saída")
S.settings.screensaver_delay = "5"
T.ok(Main.unlockHint():find("botão de ligar", 1, true), "fecha sozinha ao acordar: o botão")
S.settings.screensaver_delay = nil

T.suite("4.8: rodapé só na tela de descanso")
for _, tpl in ipairs({ "full", "cover", "minimal" }) do
    plug:setSetting("lock_template", tpl)
    local okv, lock = pcall(plug.buildView, plug, "screensaver")
    T.ok(okv, "monta a tela de descanso (" .. tpl .. ")" .. (okv and "" or (": " .. tostring(lock))))
    if okv then
        T.ok(hasText(lock, "Bloqueado"), "tela de descanso (" .. tpl .. "): rodapé Bloqueado")
        T.ok(hasLockIcon(lock), "tela de descanso (" .. tpl .. "): cadeado")
        T.ok(lock:getSize().h <= 800, "cabe na tela (" .. tpl .. ")")
        T.ok(pcall(lock.paintTo, lock, {}, 0, 0), "pinta (" .. tpl .. ")")
    end
end
plug:setSetting("lock_template", "full")
local panel = plug:buildView("standby")
T.ok(not hasText(panel, "Bloqueado"), "painel: sem o rodapé do bloqueio")
T.ok(not hasLockIcon(panel), "painel: sem cadeado")
T.ok(find(panel, function(w) return w.mark_id == "pages" end) ~= nil, "painel: com as abas das páginas")
plug:setSetting("lock_hint", false)
local plain = plug:buildView("screensaver")
T.ok(not hasText(plain, "Bloqueado"), "rodapé desligado no menu: some")
plug:setSetting("lock_hint", true)

T.suite("4.8: o rodapé não tira os livros da tela")
local ctx = plug:buildContext("screensaver")
ctx.current_book = { file = "/b/1.epub", title = "Livro A", author_text = "Autora A", percent = 0.3 }
ctx.books = { { file = "/b/2.epub", title = "Livro B", author_text = "Autor B", reason = "Quero ler" } }
ctx.show_covers = true
ctx.getCover = function() return nil end
local v = V.build(ctx)
T.ok(hasText(v, "Livro A") and hasText(v, "Bloqueado"), "livros e rodapé juntos")
T.ok(v:getSize().h <= 800, "tudo cabe")
