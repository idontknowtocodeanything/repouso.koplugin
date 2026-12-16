--[[--
Menu do Repouso (Ferramentas › Repouso). Fica fora do main.lua para que
mudanças no menu não mexam no resto do plugin. Usa só métodos do plugin.
]]
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local BookAdvisor = require("repouso_bookadvisor")
local TbrList = require("repouso_tbr")
local Weather = require("repouso_weather")
local Safe = require("repouso_safe")
local Log = require("repouso_log")

local function withText(item, text, extra)
    item.text = text
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

--- Tira da árvore do menu o item com `field == value` e devolve o item.
local function takeItem(items, field, value, depth)
    depth = depth or 0
    if depth > 8 or type(items) ~= "table" then return nil end
    for i, it in ipairs(items) do
        if type(it) == "table" then
            if it[field] == value then
                table.remove(items, i)
                it.separator = nil
                return it
            end
            local sub = takeItem(it.sub_item_table, field, value, depth + 1)
            if sub then return sub end
        end
    end
end

return function(Dashboard)

--[==[ 7.3: tabela de caminhos. Toda dica que cita um ajuste monta o caminho
     daqui (Dashboard.menuPath), e um teste confere que cada caminho existe
     no menu montado. Cada parte é o rótulo do item (sem o ": valor"). ]==]
Dashboard.MENU_PATH = {
    mindwtr = { "Avançado", "Agenda e tarefas", "Tarefas (Mindwtr)" },
    calendar = { "Avançado", "Agenda e tarefas", "Calendário" },
    city = { "Avançado", "Clima", "Cidade" },
    vault = { "Avançado", "Cofre do Obsidian" },
    theme = { "Tema" },
    battery = { "Economia de bateria" },
}

--- 7.3: "Repouso › Avançado › Clima › Cidade", no idioma escolhido.
--- `plain`: sem traduzir (frases que continuam em português).
function Dashboard.menuPath(key, plain)
    local parts = Dashboard.MENU_PATH[key]
    if not parts then return "Repouso" end
    local ok, I18n = pcall(require, "repouso_i18n")
    local T = (not plain) and ok and type(I18n) == "table" and I18n.T or function(s) return s end
    local out = { "Repouso" }
    for _, p in ipairs(parts) do out[#out + 1] = T(p) end
    return table.concat(out, " › ")
end

--- 5.0: o essencial na frente (abrir, ver, configuração guiada, tela de
--- descanso, economia de bateria, modo viagem, tema) e o resto em Avançado.
--- As opções de notícias saem de "Ver agora" para Avançado › Notícias.
function Dashboard.organizeMenu(self, list)
    local by = {}
    for _, it in ipairs(list) do
        local key = type(it) == "table" and it.text
        if key then by[key] = it end
    end
    local view = by["Ver agora"]
    local news = {}
    if view and view.sub_item_table then
        local keep = {}
        for _, it in ipairs(view.sub_item_table) do
            if it.repouso_news then news[#news + 1] = it else keep[#keep + 1] = it end
        end
        view.sub_item_table = keep
    end
    -- 7.0: tela de descanso, bateria e painel aberto vêm prontos (antes eram
    -- tirados de dentro de Tela e aparência)
    local essentials = {}
    local okE, ess = pcall(self._menuEssentials, self)
    for _, it in ipairs(okE and ess or {}) do essentials[#essentials + 1] = it end
    if by["Modo viagem"] then
        local mv = by["Modo viagem"]
        mv.separator = nil
        essentials[#essentials + 1] = mv
    end
    essentials[#essentials + 1] = {
        text_func = function()
            local names = { auto = "seguir o modo noturno", light = "claro", dark = "escuro", sun = "pôr do sol", night_hours = "horário fixo" }
            return "Tema: " .. (names[self:getSetting("theme")] or "seguir o modo noturno")
        end,
        help_text = "Claro, escuro ou automático (o modo noturno do KOReader, o pôr do sol ou um horário fixo).",
        sub_item_table = {
            self:radio("theme", "auto", "Seguir o modo noturno"),
            self:radio("theme", "light", "Sempre claro"),
            self:radio("theme", "dark", "Sempre escuro"),
            withText(self:radio("theme", "sun", "Escuro do pôr ao nascer do sol"), "Escuro do pôr ao nascer do sol", {
                help_text = "Usa os horários do sol da previsão do tempo (precisa da cidade em Clima). Sem previsão, escurece das 18h às 6h.",
            }),
            self:radio("theme", "night_hours", "Escuro em horário fixo"),
            {
                text_func = function()
                    return string.format("Horário escuro: %02d h às %02d h",
                        tonumber(self:getSetting("night_from")) or 21, tonumber(self:getSetting("night_to")) or 7)
                end,
                enabled_func = function() return self:getSetting("theme") == "night_hours" end,
                sub_item_table = {
                    self:radio("night_from", 19, "Começa às 19 h"),
                    self:radio("night_from", 20, "Começa às 20 h"),
                    self:radio("night_from", 21, "Começa às 21 h"),
                    withText(self:radio("night_from", 22, "Começa às 22 h"), "Começa às 22 h", { separator = true }),
                    self:radio("night_to", 6, "Termina às 6 h"),
                    self:radio("night_to", 7, "Termina às 7 h"),
                    self:radio("night_to", 8, "Termina às 8 h"),
                },
            },
        },
        separator = true,
    }
    local advanced = {}
    for _, name in ipairs({ "Agenda e tarefas", "Clima", "Livros e leitura" }) do
        if by[name] then advanced[#advanced + 1] = by[name] end
    end
    if #news > 0 then
        advanced[#advanced + 1] = { text = "Notícias", help_text = "Por quanto tempo guardar, texto completo, letra e espaço da leitura, e a pasta das notícias salvas.", sub_item_table = news }
    end
    -- 6.6: o cofre do Obsidian é um ajuste: sai de "Ver agora" para Avançado
    local vault = takeItem(list, "repouso_vault", true)
    if vault then advanced[#advanced + 1] = vault end
    if by["Tela e aparência"] then
        by["Tela e aparência"].separator = nil
        advanced[#advanced + 1] = by["Tela e aparência"]
    end
    local out = {}
    local used = { ["Ver agora"] = true, ["Modo viagem"] = true, ["Agenda e tarefas"] = true, ["Clima"] = true,
        ["Livros e leitura"] = true, ["Tela e aparência"] = true, ["Abrir o painel"] = true,
        ["Configuração guiada…"] = true, ["Atualização e ajuda"] = true }
    -- 7.0: o modo na frente (é a escolha principal), depois ver, os
    -- essenciais e os ajustes de cada assunto
    if by["Abrir o painel"] then out[#out + 1] = by["Abrir o painel"] end
    -- 7.0.2: um modo para cada tela
    for _, scr in ipairs({ "panel", "lock" }) do
        local okM, mode_item = pcall(self.modeMenu, self, scr)
        if okM and mode_item then out[#out + 1] = mode_item end
    end
    if view then
        view.separator = true
        out[#out + 1] = view
    end
    for _, it in ipairs(essentials) do out[#out + 1] = it end
    if #essentials > 0 then essentials[#essentials].separator = true end
    if by["Configuração guiada…"] then
        by["Configuração guiada…"].separator = nil
        out[#out + 1] = by["Configuração guiada…"]
    end
    out[#out + 1] = { text = "Avançado", help_text = "Agenda e tarefas, clima, livros, notícias, cofre do Obsidian, tela e aparência.", sub_item_table = advanced }
    -- o que não foi reconhecido (versões futuras) continua no menu
    for _, it in ipairs(list) do
        if type(it) == "table" and not used[it.text or ""] then out[#out + 1] = it end
    end
    if by["Atualização e ajuda"] then out[#out + 1] = by["Atualização e ajuda"] end
    return out
end

-- 5.4: as seções grandes do menu ficam em repouso_menu_main (Ver agora,
-- Agenda e tarefas, Clima), repouso_menu_looks (Livros, Tela e aparência)
-- e repouso_menu_help (Atualização e ajuda). Se uma faltar, a seção vira
-- um aviso e o resto do menu continua.
do
    local P = { BookAdvisor = BookAdvisor, InfoMessage = InfoMessage, Log = Log, Safe = Safe, TbrList = TbrList,
        UIManager = UIManager, Weather = Weather, withText = withText }
    for _, part in ipairs({
        { "repouso_menu_main", { "_menuSeeNow", "_menuAgenda", "_menuWeather" } },
        { "repouso_menu_looks", { "_menuBooks", "_menuLooks" } },
        { "repouso_menu_help", { "_menuHelp" } },
    }) do
        local ok, err = pcall(function() require(part[1])(Dashboard, P) end)
        if not ok then
            require("logger").warn("Repouso:", part[1], "não carregou:", err)
            for _, m in ipairs(part[2]) do
                Dashboard[m] = function()
                    return { text = "Parte do menu faltando: reinstale o plugin", keep_menu_open = true, callback = function()
                        UIManager:show(InfoMessage:new{ text = part[1] .. ".lua não carregou.\n\n" .. tostring(err) })
                    end }
                end
            end
        end
    end
end

--[[ 6.6.7: a aba Ajustes abre uma janela flutuante (repouso_panels_settings)
com o que aparece no painel; "Mais ajustes…" abre o menu completo. ]]
function Dashboard:showPanelSettings(screen)
    local ok, r = pcall(function() return require("repouso_panels").showPanelSettings(self, screen) end)
    if ok and r then return r end
    return self:showFullSettings(screen)
end

--[[ 6.6.6: o menu de Ferramentas › Repouso por cima do painel, sem fechá-lo.
Ao fechar, o painel é redesenhado com o que mudou. ]]
function Dashboard:showFullSettings(screen)
    local t = {}
    self:addToMainMenu(t)
    local items = { icon = "appbar.settings" }
    for _, it in ipairs(t.repouso and t.repouso.sub_item_table or {}) do
        if not it.repouso_open_panel then items[#items + 1] = it end
    end
    local Screen = require("device").screen
    local CenterContainer = require("ui/widget/container/centercontainer")
    local TouchMenu = require("ui/widget/touchmenu")
    local Geom = require("ui/geometry")
    local container = CenterContainer:new{ ignore = "height",
        dimen = Geom:new{ w = Screen:getWidth(), h = Screen:getHeight() } }
    local menu
    menu = TouchMenu:new{
        width = Screen:getWidth(),
        tab_item_table = { items },
        show_parent = container,
        close_callback = function()
            UIManager:close(container)
            pcall(function() require("repouso_popup").markClosed("ajustes do painel") end)
            -- o painel volta com as mudanças (se ainda estiver aberto)
            if screen and self.standby_screen == screen and screen.render then
                pcall(screen.render, screen)
                UIManager:setDirty(screen, "ui")
            end
        end,
    }
    container[1] = menu
    UIManager:show(container)
    return container
end

function Dashboard:addToMainMenu(menu_items)
    menu_items.repouso = {
        text = "Repouso (dashboard)",
        sorting_hint = "tools",
        sub_item_table = {
            {
                text = "Abrir o painel",
                repouso_open_panel = true,
                callback = function(touchmenu)
                    if touchmenu then touchmenu:closeMenu() end
                    self:showStandby()
                end,
            },
            self:_menuSeeNow(),
            withText(self:toggle("travel_mode"), "Modo viagem", {
                help_text = "Sem clima e sem downloads automáticos (calendários, tarefas, atualização do plugin): a tela mostra relógio, agenda e livros com o que já está guardado, e a bateria dura mais longe do Wi-Fi. Um toque longo no painel ainda atualiza tudo.",
                separator = true,
            }),
            self:_menuAgenda(),
            self:_menuWeather(),
            self:_menuBooks(),
            self:_menuLooks(),
            {
                text = "Configuração guiada…",
                help_text = "Cidade, calendários, tarefas do Mindwtr e fonte do clima, um passo de cada vez.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:startWizard()
                end,
            },
            self:_menuHelp(),
        },
    }
    menu_items.repouso.sub_item_table = Dashboard.organizeMenu(self, menu_items.repouso.sub_item_table)
    -- inglês/espanhol: traduz os itens que estão no dicionário (o resto fica em português)
    pcall(function()
        local I18n = require("repouso_i18n")
        if I18n.lang == "pt" then return end
        local function tr(items, depth)
            for _, item in ipairs(items or {}) do
                if type(item) == "table" and depth < 8 then
                    if type(item.text) == "string" then item.text = I18n.dynamic(item.text) end
                    if type(item.text_func) == "function" then
                        local f = item.text_func
                        item.text_func = function(...) return I18n.dynamic(f(...)) end
                    end
                    if type(item.sub_item_table) == "table" then tr(item.sub_item_table, depth + 1) end
                    if type(item.sub_item_table_func) == "function" then
                        local g = item.sub_item_table_func
                        item.sub_item_table_func = function(...)
                            local t = g(...)
                            if type(t) == "table" then pcall(tr, t, depth + 1) end
                            return t
                        end
                    end
                end
            end
        end
        tr(menu_items.repouso.sub_item_table, 0)
    end)
    Safe.menu(menu_items.repouso.sub_item_table, "Menu Repouso")
end

end
