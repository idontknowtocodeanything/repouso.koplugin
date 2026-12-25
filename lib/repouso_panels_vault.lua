--[[--
7.0.2: o navegador do cofre do Obsidian no servidor WebDAV (ex.: Koofr), como
o navegador de pastas do Armazenamento em nuvem: o cofre inteiro, pasta por
pasta, e as notas para ler. A nota que já tem cópia no Kindle pode ir para
a página Notas. 7.1: e uma nota pode ser excluída (no servidor e no Kindle).
Precisa do Wi-Fi; nunca roda no bloqueio.
Carregado por repouso_panels.lua: require("repouso_panels_vault")(Panels, P).
]]
return function(Panels, P)
local FrameContainer = P.FrameContainer
local Geom = P.Geom
local HorizontalGroup = P.HorizontalGroup
local LeftContainer = P.LeftContainer
local Popup = P.Popup
local Size = P.Size
local T = P.T
local TextBoxWidget = P.TextBoxWidget
local UIManager = P.UIManager
local VerticalGroup = P.VerticalGroup
local VerticalSpan = P.VerticalSpan
local bold = P.bold
local colors = P.colors
local regular = P.regular
local text = P.text
local Safe = require("repouso_safe")

local function failed(msg)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok then UIManager:show(InfoMessage:new{ text = msg, timeout = 6 }) end
end

--- O servidor e a pasta do cofre (usuário e senha vêm do Armazenamento em
--- nuvem do KOReader, na hora), ou nil, erro.
function Panels.vaultServer(plugin)
    local ref = plugin.vaultCloudRef and plugin:vaultCloudRef()
    if not ref then return nil, T("Escolha antes o servidor do cofre (Ajustes da página Notas › Servidor WebDAV).") end
    local Mindwtr = require("repouso_mindwtr")
    local srv = Mindwtr.findCloud(ref, Mindwtr.cloudServers())
    if not srv then
        return nil, string.format(T("O servidor \"%s\" não está mais no Armazenamento em nuvem do KOReader."),
            tostring(ref.name or ref.address))
    end
    return { name = srv.name, address = srv.address, user = srv.username, pass = srv.password,
        folder = plugin:getSetting("obsidian_remote") or srv.folder, timeout = { 6, 20 } }
end

--- "Pasta/Sub" → "Pasta"; "Pasta" → ""
local function parentOf(rel)
    return rel:match("^(.*)/[^/]+$") or ""
end

--- Itens da lista: as pastas primeiro, depois as notas (o toque abre).
function Panels.vaultItems(w, c, list, on_dir, on_note)
    local items = {}
    local name_face, meta_face, mark_face = regular(0.029), regular(0.022), bold(0.028)
    local mark_w = text("▸", mark_face, c.text):getSize().w + Size.span.horizontal_default * 2
    local name_w = w - mark_w
    local function row(mark, name, meta, cb)
        local right = VerticalGroup:new{ align = "left",
            TextBoxWidget:new{ bgcolor = c.bg, text = name, face = name_face, width = name_w, fgcolor = c.text } }
        if meta then table.insert(right, text(meta, meta_face, c.muted, name_w)) end
        local rh = right:getSize().h + Size.span.vertical_default * 2
        local line = HorizontalGroup:new{
            align = "top",
            LeftContainer:new{
                dimen = Geom:new{ w = mark_w, h = math.floor(name_face.size * 1.35) },
                text(mark, mark_face, c.text),
            },
            VerticalGroup:new{ align = "left", right, VerticalSpan:new{ width = rh - right:getSize().h } },
        }
        local box = FrameContainer:new{ bordersize = 0, margin = 0, padding = 0, background = c.bg, line }
        box.tap_callback = cb
        items[#items + 1] = box
    end
    for _, name in ipairs(list.dirs or {}) do
        row("▸", name .. "/", nil, function() on_dir(name) end)
    end
    for _, n in ipairs(list.notes or {}) do
        local meta
        local kb = tonumber(n.size)
        if kb then meta = kb < 1024 and string.format(T("%d bytes"), kb) or string.format("%.0f KB", kb / 1024) end
        row("·", (n.name:gsub("%.[mM][dD]$", "")), meta, function() on_note(n) end)
    end
    if #items == 0 then
        items[1] = text(T("Pasta vazia (sem notas nem pastas)."), regular(0.026), c.muted, w)
    end
    if (list.others or 0) > 0 then
        items[#items + 1] = VerticalSpan:new{ width = Size.span.vertical_large }
        items[#items + 1] =
            text(string.format(T("+ %d arquivo(s) que não são notas"), list.others), meta_face, c.muted, w)
    end
    return items
end

local function online(fn)
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(fn) else fn() end
end

-- 7.2: a página de cada pasta, para "‹ Acima" voltar aonde você estava
local positions = {}

--- A janela de uma pasta do cofre ("" = a raiz). `page` (7.2): a página da lista.
function Panels.showVault(plugin, rel_dir, page)
    -- 7.4: abrir o cofre é estar na seção Obsidian da página Notas
    if plugin:getSetting("notes_space") == "local" then plugin:setSetting("notes_space", "vault") end
    local c_srv, err = Panels.vaultServer(plugin)
    if not c_srv then failed(err); return nil end
    rel_dir = rel_dir or ""
    -- 7.4: a pasta vista há pouco volta sem rede (voltar é instantâneo no
    -- e-ink); 5 minutos na memória, esquecida ao excluir uma nota
    local hit = Panels._vault_lists[rel_dir]
    if hit and os.time() - hit.t < 300 then
        return Panels._showVaultList(plugin, c_srv, rel_dir, page, hit.list)
    end
    online(function()
        local Vault, Tls = require("repouso_vault"), require("repouso_tls")
        Tls.waiting = {}
        local ok, list, lerr = pcall(Vault.listDir, c_srv, rel_dir, require("repouso_http"))
        if not ok or not list then
            if Tls.ask(plugin, { force = true, again = function() Panels.showVault(plugin, rel_dir, page) end }) then return end
            failed(T("Não deu para abrir o cofre: ") .. tostring(ok and lerr or list))
            return
        end
        Panels._vault_lists[rel_dir] = { list = list, t = os.time() }
        Panels._showVaultList(plugin, c_srv, rel_dir, page, list)
    end)
end

Panels._vault_lists = {}

function Panels._showVaultList(plugin, c_srv, rel_dir, page, list)
    do
        local c = colors(plugin)
        local w = Popup.contentWidth()
        local popup
        local function go(fn) return function()
            positions[rel_dir] = popup and popup.page or 1
            UIManager:close(popup); fn()
        end end
        local items = Panels.vaultItems(w, c, list,
            function(name)
                local sub = rel_dir == "" and name or (rel_dir .. "/" .. name)
                go(function() Panels.showVault(plugin, sub, positions[sub]) end)()
            end,
            function(n) go(function() Panels.showVaultNote(plugin, n.rel) end)() end)
        local folder = require("repouso_mindwtr").normFolder(c_srv.folder or "/")
        local where = rel_dir == "" and folder or ((folder == "/" and "" or folder) .. "/" .. rel_dir)
        local buttons = {}
        if rel_dir ~= "" then
            buttons[#buttons + 1] = { text = T("‹ Pasta acima"), close = true, callback = function()
                local up = parentOf(rel_dir)
                Panels.showVault(plugin, up, positions[up])
            end }
        end
        local pages = Popup.paginate(items, Popup.fixedBodyHeight(), w, true)
        popup = Popup:new{
            title = rel_dir == "" and T("Cofre no servidor") or (rel_dir:match("([^/]+)$")),
            subtitle = c_srv.name .. " · " .. where .. " · "
                .. Panels.folderCount(#list.dirs, #list.notes),
            colors = c,
            fixed = true,
            pages = pages,
            page = math.max(1, math.min(#pages, tonumber(page) or 1)),
            buttons = buttons,
        }
        UIManager:show(popup)
    end
end

--- 7.1: exclui uma nota do cofre no servidor agora (pergunta antes). Com
--- cópia no Kindle, ela sai também. `done`: depois de excluir (volta à
--- pasta); `cancel`: se desistir (volta à nota).
function Panels.vaultDelete(plugin, rel, done, cancel)
    Panels._vault_lists = {}
    local c_srv, err = Panels.vaultServer(plugin)
    if not c_srv then failed(err); return end
    local VN = require("repouso_vaultnotes")
    local sc = VN.scope(plugin, { vault = true })
    local lfs = require("libs/libkoreader-lfs")
    local copy = sc and lfs.attributes(sc.dir .. "/" .. rel, "mode") == "file"
    local msg = string.format(T("Excluir a nota \"%s\"?"), VN.title(rel)) .. "\n\n"
        .. (copy and T("Ela sai do servidor agora e também do Kindle. No Obsidian, some na próxima sincronização dele.")
            or T("Ela sai do servidor agora. No Obsidian, some na próxima sincronização dele."))
    Popup.confirm({
        text = msg,
        ok_text = T("Excluir"),
        cancel_text = T("Cancelar"),
        -- 7.3: depois que a caixa fecha, com um aviso na tela enquanto o
        -- servidor responde (antes a caixa ficava parada, sem retorno)
        ok_callback = Safe.later("excluir no servidor", function()
            pcall(Popup.markClosed, "confirmação")
            online(function()
                local InfoMessage = require("ui/widget/infomessage")
                local wait = InfoMessage:new{ text = T("Excluindo no servidor…") }
                UIManager:show(wait)
                UIManager:forceRePaint()
                local Vault = require("repouso_vault")
                local ok, res, rerr = pcall(Vault.remove, c_srv, rel, require("repouso_http"),
                    copy and sc.dir or nil, plugin:icsDir() .. "/obsidian-sync.lua")
                UIManager:close(wait)
                if not ok or not res then
                    failed(T("Não deu para excluir a nota: ") .. tostring(ok and rerr or res))
                    return
                end
                pcall(function() require("repouso_plugins").invalidate() end)
                pcall(Panels.forgetNote, plugin, rel)
                Popup.brief(T("Nota excluída"))
                pcall(plugin.refreshPanel, plugin)
                if done then done() end
            end)
        end),
        cancel_callback = function()
            pcall(Popup.markClosed, "confirmação")
            if cancel then pcall(cancel) end
        end,
    })
end

--- Uma nota do servidor, para ler. Com cópia no Kindle (a pasta da página
--- Notas), dá para mostrá-la na página Notas.
function Panels.showVaultNote(plugin, rel)
    local c_srv, err = Panels.vaultServer(plugin)
    if not c_srv then failed(err); return nil end
    online(function()
        local Vault = require("repouso_vault")
        local Http = require("repouso_http")
        local ok, body, ferr = pcall(Vault.fetch, c_srv, rel, Http)
        -- 7.3.6: "wantread"/"timeout" é o servidor demorando (nota grande,
        -- Wi-Fi fraco): tenta de novo uma vez, com mais tempo
        local function slow(e)
            e = tostring(e or ""):lower()
            return e:find("wantread", 1, true) or e:find("timeout", 1, true) or e:find("closed", 1, true)
        end
        if ok and not body and slow(ferr) then
            local c2 = {}
            for k, v in pairs(c_srv) do c2[k] = v end
            c2.timeout = { 20, 90 }
            ok, body, ferr = pcall(Vault.fetch, c2, rel, Http)
        end
        local VN = require("repouso_vaultnotes")
        if not ok or not body then
            local e = tostring(ok and ferr or body)
            -- com cópia no Kindle, abre a cópia (sem rede)
            local sc0 = VN.scope(plugin, { vault = true })
            local lfs0 = require("libs/libkoreader-lfs")
            if sc0 and lfs0.attributes(sc0.dir .. "/" .. rel, "mode") == "file" then
                Panels.showNote(plugin, rel, {
                    back = function() Panels.showVault(plugin, parentOf(rel), positions[parentOf(rel)]) end,
                    after_delete = function() Panels.showVaultLocal(plugin, parentOf(rel)) end,
                })
                return
            end
            if slow(e) then e = T("o servidor demorou a responder; tente de novo com Wi-Fi mais forte") end
            failed(T("Não deu para abrir a nota: ") .. e)
            return
        end
        local c = colors(plugin)
        local w = Popup.contentWidth(true) -- 7.4: leitura em tela cheia
        local back = function() Panels.showVault(plugin, parentOf(rel), positions[parentOf(rel)]) end
        -- 7.3: uma linha: ‹ Pasta · No Kindle · Mais… (Mostrar na aba Notas e,
        -- por último, Excluir do servidor…, que pede confirmação)
        local row = { { text = T("‹ Pasta"), close = true, callback = back } }
        local more = {}
        local sc = VN.scope(plugin, { vault = true })
        local lfs = require("libs/libkoreader-lfs")
        local has_copy = sc and lfs.attributes(sc.dir .. "/" .. rel, "mode") == "file"
        -- 7.2: com cópia no Kindle, abre a nota de lá (anotar, editar, títulos, ligações)
        if has_copy then
            row[#row + 1] = { text = T("No Kindle"), close = true, callback = function()
                -- 7.3: excluída lá, não reabre a do servidor (que ainda existe
                -- até a sincronização e parecia não ter sido excluída)
                Panels.showNote(plugin, rel, { back = function() Panels.showVaultNote(plugin, rel) end,
                    after_delete = function() Panels.showVaultLocal(plugin, parentOf(rel)) end })
            end }
        end
        if has_copy and not sc.note then
            more[#more + 1] = { text = T("Mostrar na aba Notas"), callback = function()
                VN.setView(rel)
                plugin:refreshPanel()
            end }
        end
        -- 7.1: excluir a nota no servidor (e a cópia no Kindle), com confirmação
        more[#more + 1] = { text = T("Excluir do servidor…"), callback = function()
            Panels.vaultDelete(plugin, rel, back, function() Panels.showVaultNote(plugin, rel) end)
        end }
        row[#row + 1] = Popup.moreButton(more, VN.title(rel))
        local buttons = row
        local page_h = Popup.fixedBodyHeight(0, true)
        local pages = Popup.paginate(Panels.markdownItems(w, c, VN.body(body), { max_h = page_h }), page_h, w, true)
        UIManager:show(Popup:new{
            title = VN.title(rel),
            subtitle = (parentOf(rel) ~= "" and (parentOf(rel) .. " · ") or "")
                .. (has_copy and T("também no Kindle") or T("só no servidor")),
            colors = c,
            fixed = true,
            fullscreen = true,
            tap_pages = true,
            text_select = true,
            pages = pages,
            buttons = buttons,
        })
    end)
end

end
