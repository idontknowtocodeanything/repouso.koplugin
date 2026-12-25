--[[--
Ajudantes do menu: números, opções, pastas, cidade e palavras escondidas.
Carregado por main.lua: require("repouso_settings")(Dashboard, shared).
]]
return function(Dashboard, shared)
local BookAdvisor = shared.BookAdvisor
local CalendarStore = shared.CalendarStore
local DEFAULTS = shared.DEFAULTS
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Mindwtr = shared.Mindwtr
local Safe = shared.Safe
local T = require("repouso_i18n").T
local UIManager = shared.UIManager
local Weather = shared.Weather

---------------------------------------------------------------------------
-- Menu
---------------------------------------------------------------------------
function Dashboard:spin(touchmenu, key, title, min, max, step, info)
    local SpinWidget = require("ui/widget/spinwidget")
    UIManager:show(SpinWidget:new{
        title_text = T(title),
        info_text = info and T(info),
        value = self:getSetting(key),
        value_min = min,
        value_max = max,
        value_step = step or 1,
        value_hold_step = (step or 1) * 5,
        default_value = DEFAULTS[key],
        ok_text = T("Salvar"),
        callback = function(spin)
            self:setSetting(key, spin.value)
            BookAdvisor.invalidate()
            if touchmenu then touchmenu:updateItems() end
        end,
    })
end

--[[ 7.16: uma linha por ajuste, no lugar de uma lista de opções:
     spinRow abre a janela de número; cycleRow troca de valor a cada toque. ]]
function Dashboard:spinRow(key, fmt, title, min, max, step, info, extra)
    local item = {
        text_func = function()
            local v = tonumber(self:getSetting(key)) or min
            return type(fmt) == "function" and fmt(v) or string.format(fmt, v)
        end,
        help_text = info,
        keep_menu_open = true,
        callback = function(tm) self:spin(tm, key, title, min, max, step, info) end,
    }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

--- `values`: { { valor, nome }, ... }; `after`: o que fazer depois de trocar.
function Dashboard:cycleRow(key, label, values, help, after, extra)
    local function index()
        local cur = self:getSetting(key)
        for i, o in ipairs(values) do if o[1] == cur then return i end end
        return nil
    end
    local item = {
        text_func = function() return label .. ": " .. values[index() or 1][2] end,
        help_text = help,
        keep_menu_open = true,
        callback = function(tm)
            local v = values[(index() or 1) % #values + 1][1]
            self:setSetting(key, v)
            if after then after(v) end
            if tm and tm.updateItems then tm:updateItems() end
        end,
    }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

--- 7.24: as linhas de um submenu, sem as que não valem agora (false ou nil).
function Dashboard.rows(...)
    local out = {}
    for i = 1, select("#", ...) do
        local it = select(i, ...)
        if it then out[#out + 1] = it end
    end
    return out
end

--- 7.24: um submenu cujas linhas dependem dos ajustes. `build(live)` monta as
--- linhas; `live(tm)` é o menu `tm` que, ao atualizar, as monta de novo: a que
--- passou a valer aparece na hora, sem sair e voltar.
--- 7.30: `rare(key, def)`: vale mostrar esta linha, que quase ninguém muda? Só
--- com o ajuste fora do padrão; de volta a ele, ela some na próxima abertura.
function Dashboard:liveMenu(item, build)
    local kept, again = {}, false
    local function rare(key, def)
        local v = self:getSetting(key)
        if v ~= nil and v ~= def then kept[key] = true end
        return kept[key]
    end
    local function live(tm)
        if type(tm) ~= "table" or type(tm.item_table) ~= "table" then return tm end
        local at = tm.item_table
        return setmetatable({ updateItems = function()
            -- (se você já saiu desta lista, só redesenha)
            if tm.item_table == at then
                again = true
                at = item.sub_item_table_func()
                tm.item_table = at
            end
            return tm:updateItems()
        end }, { __index = tm })
    end
    item.sub_item_table_func = function()
        if not again then kept = {} end
        again = false
        return Safe.menu(build(live, rare), "Menu " .. tostring(item.text or "Repouso"))
    end
    return item
end

--- Um liga e desliga que muda as linhas do submenu dele.
function Dashboard:liveToggle(live, key, text, extra)
    local item = self:toggle(key)
    local flip = item.callback
    item.text = text
    for k, v in pairs(extra or {}) do item[k] = v end
    item.callback = function(tm) flip(); tm = live(tm); if tm and tm.updateItems then tm:updateItems() end end
    return item
end

--- Uma janela com as opções de um ajuste (`cols` por linha; `wide`: sozinha).
function Dashboard:choose(touchmenu, key, title, options, cols, after)
    local ButtonDialog = require("ui/widget/buttondialog")
    local cur, dlg, rows, row = self:getSetting(key), nil, {}, {}
    local function close() UIManager:close(dlg) end
    for _, o in ipairs(options) do
        if #row > 0 and (o.wide or row.wide or #row == (cols or 1)) then rows[#rows + 1] = row; row = {} end
        row.wide = o.wide
        row[#row + 1] = { text = (cur == o[1] and "● " or "") .. T(o[2]), callback = function()
            close()
            self:setSetting(key, o[1])
            if after then after(o[1]) end
            if touchmenu and touchmenu.updateItems then touchmenu:updateItems() end
        end }
    end
    if #row > 0 then rows[#rows + 1] = row end
    rows[#rows + 1] = { { text = T("Cancelar"), callback = close } }
    dlg = ButtonDialog:new{ title = T(title), title_align = "center", info_face = require("repouso_popup").titleFace(),
        buttons = require("repouso_popup").tall(rows) }
    UIManager:show(dlg)
    return dlg
end

--- 6.3: liga ou desliga a seção numa tela. A opção geral segue as duas
--- listas: ligada se alguma tela mostra (só então o Repouso baixa e
--- prepara os dados dela). Ligar numa tela não muda a outra.
function Dashboard:setSectionShown(mode, key, on)
    local s
    for _, it in ipairs(Dashboard.SECTIONS) do if it.key == key then s = it end end
    if not s then return end
    local other = mode == "screensaver" and "standby" or "screensaver"
    local only_here = s.panel_only or s.lock_only
    if on then
        if s.master and not self:getSetting(s.master) then
            self:setSetting(s.master, true)
            -- a opção geral estava desligada: a outra tela continua sem
            if not only_here then self:setHiddenIn(other, key, true) end
        end
        self:setHiddenIn(mode, key, false)
    else
        self:setHiddenIn(mode, key, true)
        -- nenhuma tela mostra mais: a opção geral desliga (nada a preparar)
        if s.master and (only_here or self:hiddenIn(other, key)) then
            self:setSetting(s.master, false)
            self:setHiddenIn(mode, key, false)
            if not only_here then self:setHiddenIn(other, key, false) end
        end
    end
end

function Dashboard:toggle(key)
    return {
        checked_func = function() return self:getSetting(key) and true or false end,
        callback = function()
            self:setSetting(key, not self:getSetting(key))
            BookAdvisor.invalidate()
            Dashboard._year_cache = nil -- meta/contagem do ano podem mudar de origem
        end,
    }
end


--- Um calendário novo, digitado ou vindo do celular: guarda e já baixa.
function Dashboard:addCalendarUrl(url, touchmenu)
    local CalDav = require("repouso_caldav")
    if CalDav.isCalDav(url) and not CalDav.findServer(url, Mindwtr.cloudServers()) then
        UIManager:show(InfoMessage:new{
            text = T("Adicionado. Falta cadastrar o servidor (endereço, usuário e senha) em Armazenamento "
                .. "em nuvem do KOReader, como WebDAV, com o mesmo endereço do calendário."),
        })
    end
    local urls, there = self:getSetting("ics_urls"), false
    for _, u in ipairs(urls) do there = there or u == url end
    if not there then
        table.insert(urls, url)
        self:setSetting("ics_urls", urls)
    end
    self:setSetting("last_fetch", 0)
    if touchmenu then touchmenu:updateItems() end
    self:refreshAll(false)
    self:wizardNext()
end

function Dashboard:addUrlDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    -- 7.31: o endereço longo vem do celular, pela janela do código QR
    local okr, Receive = pcall(require, "repouso_recipe_receive")
    local phone = okr and Receive.available() and { text = T("Pelo celular ›"), callback = function()
        UIManager:close(dialog)
        Receive.open(self, function(url)
            if url then return self:addCalendarUrl(url, touchmenu) end
            if not Dashboard._suspended then self:wizardNext() end
        end, Receive.calendar)
    end } or nil
    local row = {
        { text = T("Cancelar"), id = "close", callback = function()
            UIManager:close(dialog)
            self:wizardNext()
        end },
        { text = T("Adicionar"), is_enter_default = true, callback = function()
            local url = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local CalDav = require("repouso_caldav")
            url = CalDav.normalize(url) or url
            if not url:match("^https?://") and not url:match("^webcal://") and not CalDav.isCalDav(url) then
                -- 7.28: a janela fica, com o que foi digitado
                UIManager:show(InfoMessage:new{ text = T("O endereço deve começar com https://.") })
                return
            end
            UIManager:close(dialog)
            self:addCalendarUrl(url, touchmenu)
        end },
    }
    if phone then table.insert(row, 2, phone) end
    dialog = InputDialog:new{
        title = T("Endereço do calendário (.ics)"),
        input = "",
        input_hint = "https://calendar.google.com/…/basic.ics",
        description = T("Google Agenda: Configurações › a agenda › Endereço secreto no formato iCal."),
        buttons = require("repouso_popup").tall(Safe.buttons({ row }, "Janela ".."Endereço do calendário (.ics)")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- 7.31: o nome do calendário e o servidor; o endereço inteiro é uma senha e não aparece
local function urlName(dir, url, labels)
    url = tostring(url)
    local name = labels and labels[url]
    local f = not name and io.open(CalendarStore.cacheFileFor(dir, url), "rb")
    if f then
        name = ("\n" .. (f:read(4096) or "")):match("\nX%-WR%-CALNAME:([^\r\n]+)\r?\n")
        f:close()
    end
    return (name and name .. " · " or "") .. CalendarStore.describeUrl(url)
end

function Dashboard:urlItems()
    local items = {}
    local dir = self:icsDir()
    for i, url in ipairs(self:getSetting("ics_urls")) do
        table.insert(items, {
            text = urlName(dir, url),
            keep_menu_open = true,
            callback = function(touchmenu)
                require("repouso_popup").confirm({
                    text = T("Remover este calendário?") .. "\n\n" .. urlName(dir, url),
                    ok_text = T("Remover"),
                    ok_callback = function()
                        local urls = self:getSetting("ics_urls")
                        table.remove(urls, i)
                        self:setSetting("ics_urls", urls)
                        CalendarStore.removeCache(self:icsDir(), url)
                        if touchmenu then touchmenu:backToUpperMenu() end
                    end,
                })
            end,
        })
    end
    local ok, file_urls, labels = pcall(CalendarStore.fileUrls, self:icsDir())
    local in_menu = {}
    for _, u in ipairs(self:getSetting("ics_urls")) do in_menu[u] = true end
    for _, url in ipairs(ok and file_urls or {}) do
        if not in_menu[url] then
            table.insert(items, { text = "(calendarios.txt) " .. urlName(dir, url, labels), enabled = false })
        end
    end
    if #items == 0 then
        table.insert(items, { text = "Nenhum endereço cadastrado", enabled = false })
    end
    return items
end

--- 7.6.1/7.12: os cartões do Repouso no Bookshelf (só se ele está instalado):
--- quais ficam na primeira prateleira e quais o seletor de módulos oferece.
function Dashboard:bookshelfCardItem()
    local BS = require("repouso_bookshelf")
    local Data = require("repouso_cards_data")
    local function shelf(key)
        return {
            text = Data[key].title, help_text = Data[key].summary,
            checked_func = function() return BS.onHomeShelf("repouso_" .. key) end,
            keep_menu_open = true,
            callback = function(tm)
                -- 7.7: se o Bookshelf recusar, diz o motivo (antes nada acontecia)
                local ok, why, err = BS.setOnHomeShelf(not BS.onHomeShelf("repouso_" .. key), "repouso_" .. key)
                if not ok then
                    if err then require("logger").warn("Repouso: cartão do Bookshelf:", err) end
                    if err and Dashboard.diag then Dashboard.diag.bookshelf_error = err end
                    UIManager:show(InfoMessage:new{ text = BS.WHY[why] or BS.WHY.refused })
                end
                if tm and tm.updateItems then tm:updateItems() end
            end,
        }
    end
    local function cardsOff()
        local t = self:getSetting("bookshelf_cards_off")
        return type(t) == "table" and t or {}
    end
    local function offer(key)
        return {
            text = Data[key].title, keep_menu_open = true,
            checked_func = function() return not cardsOff()[key] end,
            callback = function()
                local t = {}
                for k, v in pairs(cardsOff()) do t[k] = v end
                t[key] = not t[key] and true or nil
                self:setSetting("bookshelf_cards_off", next(t) and t or nil)
            end,
        }
    end
    local items = {}
    for i, key in ipairs(Data.ORDER) do items[i] = shelf(key) end
    items[#items].separator = true
    items[#items + 1] = { text = "Preencher a largura no Bookshelf", keep_menu_open = true,
        help_text = "Os cartões do painel de cima do Bookshelf, também os de outros, ocupam a largura toda e "
            .. "ficam numa página só quando cabem. A arrumação guardada só muda no editor dele.",
        checked_func = function() return self:getSetting("bookshelf_fill") == true end,
        callback = function(tm)
            local Fill = require("repouso_shelffill")
            local on = self:getSetting("bookshelf_fill") ~= true
            self:setSetting("bookshelf_fill", on or nil)
            if on and not Fill.install(self) then
                self:setSetting("bookshelf_fill", nil)
                UIManager:show(InfoMessage:new{
                    text = T("Esta versão do Bookshelf não deixa o Repouso esticar os cartões. No Bookshelf, toque e "
                        .. "segure um cartão para mudar o tamanho dele."),
                })
            end
            Fill.redraw()
            if tm and tm.updateItems then tm:updateItems() end
        end,
    }
    -- 7.25: só para quem escondeu algum da lista
    local offers = {}
    if next(cardsOff()) then for i, key in ipairs(Data.ORDER) do offers[i] = offer(key) end end
    items[#items + 1] = offers[1] and {
        text = "Quais oferecer no Bookshelf",
        sub_item_table = offers,
        help_text = "Os cartões marcados aparecem na lista de módulos do Bookshelf. Desmarcar não tira os que você "
            .. "já pôs.",
    } or nil
    return {
        text = "Cartões do Repouso no Bookshelf",
        help_text = "Os que ficam na primeira prateleira. Todos também estão na lista de módulos do "
            .. "Bookshelf. Para os ajustes de um, toque e segure o cartão › Ajustes do módulo.",
        sub_item_table = items,
    }
end

--- 7.6.5: contagem regressiva ("Viagem · faltam 8 dias") e o calendário do mês.
function Dashboard:countdownMenu()
    local Countdown = require("repouso_countdown")
    local function list()
        local l = {}
        for _, it in ipairs(self:getSetting("countdown_list") or {}) do if type(it) == "table" then l[#l + 1] = it end end
        return l
    end
    local function edit(idx, tm)
        local InputDialog = require("ui/widget/inputdialog")
        local cur = idx and list()[idx]
        local dlg
        local function save(item)
            local l = {}
            for i, it in ipairs(list()) do if i ~= idx then l[#l + 1] = it end end
            if item then l[#l + 1] = item end
            self:setSetting("countdown_list", #l > 0 and l or nil)
            if tm and tm.backToUpperMenu then pcall(tm.backToUpperMenu, tm) end
        end
        dlg = InputDialog:new{
            title = T("Data e nome (25/12/2026 Viagem, ou 25/12 Natal para todo ano)"),
            input = cur and Countdown.entryText(cur) or "",
            input_type = "string",
            buttons = require("repouso_popup").tall{
                {
                    {
                        text = cur and T("Apagar") or T("Cancelar"),
                        callback = function()
                            UIManager:close(dlg)
                            if cur then save(nil) end
                        end,
                    },
                    {
                        text = T("Salvar"),
                        is_enter_default = true,
                        callback = function()
                            local item = Countdown.parseEntry(dlg:getInputText())
                            if not item then
                                UIManager:show(require("ui/widget/infomessage"):new{
                                    text = T("Use a data e depois o nome: 25/12/2026 Viagem (ou 25/12 Natal)."),
                                    timeout = 8,
                                })
                                return
                            end
                            if not cur and #list() >= Countdown.MAX then
                                UIManager:show(require("ui/widget/infomessage"):new{
                                    text = string.format(T("No máximo %d datas."), Countdown.MAX),
                                    timeout = 3,
                                })
                                return
                            end
                    UIManager:close(dlg); save(item)
                end },
            } },
        }
        UIManager:show(dlg)
        dlg:onShowKeyboard()
    end
    return {
        text = "Contagem regressiva",
        help_text = "Até 8 datas, como \"Viagem · faltam 8 dias\". As 3 mais perto aparecem no Dia em faixas; a mais "
            .. "perto, no Calendário. Com só dia e mês (25/12), a data volta todo ano.",
        sub_item_table_func = function()
            local items = {
                {
                    text = "Adicionar data…",
                    keep_menu_open = true,
                    callback = function(tm) edit(nil, tm) end,
                    separator = true,
                },
            }
            for i, it in ipairs(list()) do
                local n = Countdown.days(it, os.time())
                items[#items + 1] = {
                    text = Countdown.entryText(it) .. (n and (" · " .. Countdown.phrase(n)) or " · já passou"),
                    keep_menu_open = true,
                    callback = function(tm) edit(i, tm) end,
                }
            end
            return items
        end,
    }
end

function Dashboard:radio(key, value, text)
    return {
        text = text,
        radio = true,
        checked_func = function() return self:getSetting(key) == value end,
        callback = function() self:setSetting(key, value) end,
    }
end

function Dashboard:setCity(result, touchmenu)
    self:setSetting("weather_city", result.name)
    self:setSetting("weather_lat", result.lat)
    self:setSetting("weather_lon", result.lon)
    Weather.invalidate()
    os.remove(Weather.cachePath(self:icsDir()))
    if touchmenu then touchmenu:updateItems() end
    self:download(false, false, true)
    self:wizardNext()
end

--- `typed`: o que foi digitado antes, se a busca não achou (a janela volta com ele).
function Dashboard:cityDialog(touchmenu, typed)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    -- 7.24: cancelar ou não achar também volta à configuração guiada
    local function next_step() self:wizardNext() end
    dialog = InputDialog:new{
        title = T("Cidade para o clima"),
        input = typed or self:getSetting("weather_city") or "",
        input_hint = "São Paulo",
        buttons = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog); next_step() end },
            { text = T("Buscar"), is_enter_default = true, callback = function()
                local name = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                if name == "" then return next_step() end
                local function again() self:cityDialog(touchmenu, name) end
                local function search()
                    local results, err = Weather.geocode(name)
                    if not results then
                        UIManager:show(InfoMessage:new{ text = T("A busca não deu certo.") .. " "
                            .. require("repouso_neterror").text(err), dismiss_callback = again })
                        return
                    end
                    if #results == 0 then
                        UIManager:show(InfoMessage:new{ text = string.format(T("Nenhuma cidade encontrada para \"%s\"."), name),
                            dismiss_callback = again })
                        return
                    end
                    local ButtonDialog = require("ui/widget/buttondialog")
                    local chooser
                    local buttons = {}
                    for _, r in ipairs(results) do
                        table.insert(buttons, {{ text = r.label, callback = function()
                            UIManager:close(chooser)
                            self:setCity(r, touchmenu)
                        end }})
                    end
                    table.insert(buttons, {{ text = T("Cancelar"), callback = function()
                        UIManager:close(chooser)
                        next_step()
                    end }})
                    chooser = ButtonDialog:new{ title = T("Escolha a cidade"), info_face = require("repouso_popup").titleFace(),
                        buttons = require("repouso_popup").tall(buttons) }
                    UIManager:show(chooser)
                end
                local ok, NetworkMgr = pcall(require, "ui/network/manager")
                if ok and NetworkMgr.runWhenOnline then
                    NetworkMgr:runWhenOnline(Safe.wrap("busca da cidade", search))
                else
                    search()
                end
            end },
        }}, "Janela ".."Cidade para o clima")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Janela de texto para uma configuração (endereço, usuário, senha).
function Dashboard:textSettingDialog(key, title, hint, is_password, touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    local current = self:getSetting(key)
    dialog = InputDialog:new{
        title = T(title),
        input = (not is_password and type(current) == "string") and current or "",
        input_hint = hint,
        text_type = is_password and "password" or nil,
        buttons = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Apagar"), callback = function()
                UIManager:close(dialog)
                self:setSetting(key, nil)
                Mindwtr.invalidate()
                if touchmenu then touchmenu:updateItems() end
            end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local v = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                if key == "mindwtr_url" and v ~= "" and not v:match("^https?://") then
                    UIManager:show(InfoMessage:new{ text = T("O endereço deve começar com https://.") })
                    return
                end
                UIManager:close(dialog)
                self:setSetting(key, v ~= "" and v or nil)
                self:setSetting("mindwtr_last", 0) -- baixa de novo na próxima atualização
                if touchmenu then touchmenu:updateItems() end
            end },
        }}, "Janela " .. title)),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

--- Liga o Mindwtr a um servidor do Armazenamento em nuvem e a uma pasta dele.
function Dashboard:useMindwtrCloud(srv, folder, touchmenu)
    self:setSetting("mindwtr_cloud", { name = srv.name, address = srv.address })
    self:setSetting("mindwtr_folder", Mindwtr.normFolder(folder))
    self:setSetting("mindwtr_last", 0) -- baixa de novo na próxima atualização
    Dashboard.diag.mindwtr_error = nil
    Mindwtr.invalidate()
    Log.info("Mindwtr: servidor do Armazenamento em nuvem escolhido")
    if touchmenu then touchmenu:updateItems() end
    UIManager:show(InfoMessage:new{
        text = string.format(T("Tarefas ligadas a %s."), srv.name .. " · " .. Mindwtr.normFolder(folder)),
        timeout = 4,
    })
    self:refreshAll(false) -- 7.31: já baixa, como o calendário e a cidade
    self:wizardNext()
end

--- Digitar o caminho da pasta (quando a listagem do servidor não funciona).
function Dashboard:mindwtrFolderDialog(srv, folder, touchmenu, note, use)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = string.format(use and T("Pasta ou nota do cofre em %s") or T("Pasta do Mindwtr em %s"), srv.name),
        description = note,
        input = Mindwtr.normFolder(folder),
        input_hint = use and T("/Obsidian ou /Obsidian/Kindle.md") or "/mindwtr",
        buttons = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog); self:wizardNext() end },
            { text = T("Usar"), is_enter_default = true, callback = function()
                local v = dialog:getInputText() or ""
                UIManager:close(dialog)
                -- 6.6.1: no cofre, um caminho terminado em .md é uma nota só
                local f, n = v:gsub("/+$", ""):match("^(.*)/([^/]+%.[mM][dD])$")
                if use and n then use(f ~= "" and f or "/", n)
                elseif use then use(v)
                else self:useMindwtrCloud(srv, v, touchmenu) end
            end },
        }}, "Janela pasta do Mindwtr")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local FOLDERS_PER_PAGE = 8

--- Navega pelas pastas do servidor (PROPFIND, só leitura). 6.6: `use`
--- (opcional) recebe a pasta escolhida no lugar do Mindwtr (ex.: o cofre).
function Dashboard:browseMindwtrFolder(srv, folder, touchmenu, page, use)
    folder = Mindwtr.normFolder(folder)
    page = page or 1
    local Tls = require("repouso_tls")
    Tls.waiting = {}
    local folders, has_data, has_enc, notes = Mindwtr.listFolder(srv.address, srv.username, srv.password, folder)
    if not folders then
        Log.warn("WebDAV: listagem de pastas falhou: " .. tostring(has_data))
        if Tls.ask(self, { force = true, no = function() self:wizardNext() end, -- 7.31
            again = function() self:browseMindwtrFolder(srv, folder, touchmenu, page, use) end }) then return end
        local NetError = require("repouso_neterror")
        if NetError.notPath(has_data) then -- 7.28: senha ou conexão: outro caminho não resolve
            UIManager:show(InfoMessage:new{ text = NetError.text(has_data),
                dismiss_callback = function() self:wizardNext() end })
            return
        end
        self:mindwtrFolderDialog(srv, folder, touchmenu, T("Não deu para listar as pastas. Digite o caminho."), use)
        return
    end
    if use then has_data, has_enc = false, false end
    -- 6.6.1: no cofre, as notas da pasta também (escolher uma nota só)
    local entries = {}
    for _, name in ipairs(folders) do entries[#entries + 1] = { name = name } end
    if use then
        -- só as que o Kindle aceita no nome (as outras nem sincronizariam)
        local Vault = require("repouso_vault")
        for _, name in ipairs(notes or {}) do
            if Vault.wanted(name) then entries[#entries + 1] = { name = name, note = true } end
        end
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local chooser
    local function go(fn) return function() UIManager:close(chooser); fn() end end
    local buttons = {}
    table.insert(buttons, {
        {
            text = (has_data and "✓ " or "") .. (use and T("Usar a pasta inteira") or T("Usar esta pasta")),
            callback = go(function()
                if use then
                    use(folder)
                else
                    self:useMindwtrCloud(srv, folder, touchmenu)
                end
            end),
        },
    })
    if folder ~= "/" then
        local parent = folder:match("^(.*)/[^/]+$")
        table.insert(buttons, {{ text = T("‹ Pasta acima"), callback = go(function()
            self:browseMindwtrFolder(srv, parent, touchmenu, nil, use)
        end) }})
    end
    local pages = math.max(1, math.ceil(#entries / FOLDERS_PER_PAGE))
    if page > pages then page = pages end
    for i = (page - 1) * FOLDERS_PER_PAGE + 1, math.min(#entries, page * FOLDERS_PER_PAGE) do
        local e = entries[i]
        if e.note then
            table.insert(
                buttons,
                { { text = T("Só a nota: ") .. e.name, callback = go(function() use(folder, e.name) end) } }
            )
        else
            table.insert(buttons, {{ text = e.name .. "/", callback = go(function()
                self:browseMindwtrFolder(srv, (folder == "/" and "" or folder) .. "/" .. e.name, touchmenu, nil, use)
            end) }})
        end
    end
    if pages > 1 then
        local row = {}
        if page > 1 then
            table.insert(row, { text = T("‹ Anteriores"), callback = go(function()
                self:browseMindwtrFolder(srv, folder, touchmenu, page - 1, use)
            end) })
        end
        if page < pages then
            table.insert(row, { text = T("Próximas ›"), callback = go(function()
                self:browseMindwtrFolder(srv, folder, touchmenu, page + 1, use)
            end) })
        end
        table.insert(buttons, row)
    end
    table.insert(buttons, {
        {
            text = T("Digitar caminho…"),
            callback = go(function() self:mindwtrFolderDialog(srv, folder, touchmenu, nil, use) end),
        },
        { text = T("Cancelar"), callback = function() UIManager:close(chooser); self:wizardNext() end },
    })
    local status = use and T("a pasta inteira do cofre, uma subpasta ou uma nota só")
        or has_data and T("data.json do Mindwtr encontrado aqui")
        or (has_enc and T("aqui há data.enc.json: desligue a criptografia da sincronização no Mindwtr"))
        or T("sem data.json nesta pasta")
    chooser = ButtonDialog:new{
        info_face = require("repouso_popup").titleFace(),
        title = srv.name .. " · " .. folder
            .. (pages > 1 and string.format(" (%d/%d)", page, pages) or "") .. "\n" .. status,
        buttons = require("repouso_popup").tall(Safe.buttons(buttons, "Pastas do WebDAV")),
    }
    UIManager:show(chooser)
end

--- Escolhe um servidor WebDAV já cadastrado no Armazenamento em nuvem do KOReader.
function Dashboard:chooseMindwtrServer(touchmenu)
    local servers = Mindwtr.cloudServers()
    local ref = self:mindwtrCloudRef()
    if #servers == 0 and not ref then
        UIManager:show(InfoMessage:new{
            text = T("Nenhum servidor WebDAV no Armazenamento em nuvem do KOReader.") .. "\n\n"
                .. T("Cadastre em Ferramentas › Armazenamento em nuvem › + › WebDAV.") .. " "
                .. string.format(T("Depois, escolha-o em %s."), Dashboard.menuPath("mindwtr")),
            dismiss_callback = function() self:wizardNext() end,
        })
        return
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local chooser
    local buttons = {}
    for _, srv in ipairs(servers) do
        local host = srv.address:match("^%a+://([^/]+)") or srv.address
        local mark = (ref and Mindwtr.findCloud(ref, { srv })) and "✓ " or ""
        table.insert(buttons, {{ text = mark .. srv.name .. " (" .. host .. ")", callback = function()
            UIManager:close(chooser)
            local start = (ref and Mindwtr.findCloud(ref, { srv }) and self:getSetting("mindwtr_folder")) or srv.folder
            local browse = Safe.wrap("pastas do WebDAV", function() self:browseMindwtrFolder(srv, start, touchmenu) end)
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(browse) else browse() end
        end }})
    end
    if ref then
        table.insert(buttons, {{ text = T("Parar de usar este servidor"), callback = function()
            UIManager:close(chooser)
            self:setSetting("mindwtr_cloud", nil)
            self:setSetting("mindwtr_folder", nil)
            self:setSetting("mindwtr_last", 0)
            Mindwtr.invalidate()
            if touchmenu then touchmenu:updateItems() end
        end }})
    end
    table.insert(buttons, {{ text = T("Cancelar"), callback = function()
        UIManager:close(chooser)
        self:wizardNext()
    end }})
    chooser = ButtonDialog:new{
        info_face = require("repouso_popup").titleFace(),
        title = T("Servidor WebDAV do Mindwtr") .. "\n" .. T("(Armazenamento em nuvem do KOReader)"),
        buttons = require("repouso_popup").tall(Safe.buttons(buttons, "Servidores WebDAV")),
    }
    UIManager:show(chooser)
end

function Dashboard:editHideWords(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = T("Esconder eventos com estas palavras"),
        description = T("Separe com vírgulas. Maiúsculas e acentos não importam."),
        input = self:getSetting("hide_words") or "",
        input_hint = T("aniversário, folga"),
        buttons = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local txt = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                UIManager:close(dialog)
                self:setSetting("hide_words", txt ~= "" and txt:sub(1, 1000) or nil)
                if touchmenu then touchmenu:updateItems() end
            end },
        }}, "Janela esconder eventos")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end


---------------------------------------------------------------------------
-- 6.6: cofre do Obsidian (pasta no Kindle e sincronização por WebDAV)
---------------------------------------------------------------------------
--- Pasta sugerida para a cópia do cofre: a pasta inicial do KOReader + /Obsidian.
function Dashboard:defaultVaultDir()
    local home = G_reader_settings and G_reader_settings:readSetting("home_dir")
    if type(home) ~= "string" or home == "" then
        local ok, DataStorage = pcall(require, "datastorage")
        home = ok and DataStorage:getDataDir() or "."
    end
    return (home:gsub("/+$", "")) .. "/Obsidian"
end

function Dashboard:chooseVaultDir(touchmenu)
    local PathChooser = require("ui/widget/pathchooser")
    local lfs = require("libs/libkoreader-lfs")
    local start = self:getSetting("obsidian_vault")
    if type(start) ~= "string" or lfs.attributes(start, "mode") ~= "directory" then
        start = require("repouso_saved").dir(self)
        while start:find("/", 2, true) and lfs.attributes(start, "mode") ~= "directory" do
            start = start:match("^(.*)/[^/]*$")
        end
    end
    UIManager:show(PathChooser:new{
        select_directory = true,
        select_file = false,
        path = start,
        onConfirm = function(path)
            self:setSetting("obsidian_vault", path)
            require("repouso_plugins").invalidate()
            if touchmenu then touchmenu:updateItems() end
        end,
    })
end

--- Liga a sincronização do cofre a um servidor e a uma pasta dele (6.6.1:
--- ou a uma nota só dessa pasta, `note`).
function Dashboard:useVaultCloud(srv, folder, touchmenu, note)
    if type(note) ~= "string" or not note:lower():match("%.md$") then note = nil end
    self:setSetting("obsidian_cloud", { name = srv.name, address = srv.address })
    self:setSetting("obsidian_remote", Mindwtr.normFolder(folder))
    self:setSetting("obsidian_note", note)
    self:setSetting("vault_last", nil)
    self:setSetting("vault_text", nil)
    local dir = self:getSetting("obsidian_vault")
    if type(dir) ~= "string" or dir == "" then
        dir = self:defaultVaultDir()
        self:setSetting("obsidian_vault", dir)
    end
    require("repouso_plugins").invalidate()
    Log.info("cofre do Obsidian: servidor do Armazenamento em nuvem escolhido")
    if touchmenu then touchmenu:updateItems() end
    -- 7.31: a primeira cópia, a um toque daqui
    require("repouso_popup").confirm({
        text = string.format(T("Cofre ligado a %s.\nCópia no Kindle: %s\n\nAs notas aparecem na página Notas do painel."),
            srv.name .. " · " .. self:vaultRemoteText(), dir),
        ok_text = T("Sincronizar agora"),
        cancel_text = T("Depois"),
        ok_callback = Safe.later("cofre", function() self:syncVaultNow() end),
    })
end

--- "/Obsidian" ou "/Obsidian/Kindle.md" (6.6.1)
function Dashboard:vaultRemoteText()
    local folder = Mindwtr.normFolder(self:getSetting("obsidian_remote") or "/")
    local note = self:getSetting("obsidian_note")
    if type(note) == "string" and note ~= "" then
        return (folder == "/" and "" or folder) .. "/" .. note
    end
    return folder
end

--- Escolhe o servidor do cofre (o mesmo cadastro do Armazenamento em nuvem).
function Dashboard:chooseVaultServer(touchmenu)
    local servers = Mindwtr.cloudServers()
    local ref = self:vaultCloudRef()
    if #servers == 0 and not ref then
        UIManager:show(InfoMessage:new{
            text = T("Nenhum servidor WebDAV no Armazenamento em nuvem do KOReader.") .. "\n\n"
                .. T("Cadastre em Ferramentas › Armazenamento em nuvem › + › WebDAV.") .. "\n"
                .. T("Koofr: endereço https://app.koofr.net/dav/Koofr, o e-mail da conta e uma senha de app "
                .. "(Koofr › Preferências › Senhas)."),
        })
        return
    end
    local ButtonDialog = require("ui/widget/buttondialog")
    local chooser
    local buttons = {}
    local function use(srv) return function(folder, note) self:useVaultCloud(srv, folder, touchmenu, note) end end
    for _, srv in ipairs(servers) do
        local host = srv.address:match("^%a+://([^/]+)") or srv.address
        local mine = ref and Mindwtr.findCloud(ref, { srv })
        table.insert(buttons, {{ text = (mine and "✓ " or "") .. srv.name .. " (" .. host .. ")", callback = function()
            UIManager:close(chooser)
            local start = (mine and self:getSetting("obsidian_remote")) or srv.folder
            local browse = Safe.wrap("pastas do WebDAV", function()
                self:browseMindwtrFolder(srv, start, touchmenu, nil, use(srv))
            end)
            local ok, NetworkMgr = pcall(require, "ui/network/manager")
            if ok and NetworkMgr.runWhenOnline then NetworkMgr:runWhenOnline(browse) else browse() end
        end }})
    end
    if ref then
        table.insert(buttons, {{ text = T("Parar de sincronizar (a cópia fica no Kindle)"), callback = function()
            UIManager:close(chooser)
            self:stopVaultSync(touchmenu)
        end }})
    end
    table.insert(buttons, {{ text = T("Cancelar"), callback = function() UIManager:close(chooser) end }})
    chooser = ButtonDialog:new{
        info_face = require("repouso_popup").titleFace(),
        title = T("Servidor do cofre do Obsidian") .. "\n" .. T("(Armazenamento em nuvem do KOReader)"),
        buttons = require("repouso_popup").tall(Safe.buttons(buttons, "Servidores do cofre")),
    }
    UIManager:show(chooser)
end

--- 7.3: toque longo num item do menu. O KOReader dá o toque longo ao
--- hold_callback antes da ajuda: quem segurava para ler a ajuda zerava o
--- ajuste sem aviso. Agora mostra a ajuda e pergunta antes.
function Dashboard:confirmHold(help, label, fn)
    return function(tm)
        require("repouso_popup").confirm({
            text = T(help) .. "\n\n" .. T(label) .. "?",
            ok_text = T(label),
            cancel_text = T("Cancelar"),
            ok_callback = function() fn(tm) end,
        })
    end
end

function Dashboard:stopVaultSync(touchmenu)
    for _, k in ipairs({ "obsidian_cloud", "obsidian_remote", "obsidian_note", "vault_last", "vault_text" }) do
        self:setSetting(k, nil)
    end
    require("repouso_plugins").invalidate()
    if touchmenu then touchmenu:updateItems() end
end

--- "hoje 10:32 · 2 notas baixadas" (ou nil, nunca sincronizou).
function Dashboard:vaultStatus(now)
    local t = tonumber(self:getSetting("vault_last"))
    local text = self:getSetting("vault_text")
    if not t and not text then return nil end
    now = now or os.time()
    local bits = {}
    if t then
        bits[1] = os.date("%Y%m%d", t) == os.date("%Y%m%d", now) and ("hoje " .. os.date("%H:%M", t))
            or os.date("%d/%m %H:%M", t)
    end
    if type(text) == "string" and text ~= "" then bits[#bits + 1] = text end
    return #bits > 0 and table.concat(bits, " · ") or nil
end

--- 7.5.1: liga ou desliga a integração com o Obsidian. Desligada, o
--- Repouso age como se não houvesse cofre nem servidor (a escolha fica
--- guardada para quando ligar de novo).
function Dashboard:setObsidianEnabled(on)
    self:setSetting("obsidian_off", (not on) or nil)
    pcall(function() require("repouso_plugins").invalidate() end)
    pcall(function() require("repouso_vaultnotes").view = {} end)
end

--- 7.26: Ajustes · Notas › Esquecer a pasta (era o toque longo do submenu do cofre).
function Dashboard:forgetVaultDir(touchmenu)
    self:confirmHold("O Repouso deixa de ler esta cópia do cofre. As notas continuam na pasta.", "Esquecer a pasta",
        function(tm)
            self:setSetting("obsidian_vault", nil)
            require("repouso_plugins").invalidate()
            pcall(self.refreshPanel, self)
            if tm then tm:updateItems() end
        end)(touchmenu)
end

end
