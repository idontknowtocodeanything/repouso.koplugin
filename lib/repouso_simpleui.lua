--[[--
Integração com as Ações rápidas do SimpleUI.

O SimpleUI tem uma API pública para plugins externos
(`features/sui_quickactions`: QA.register{ id, label, icon, kind, execute }).
As ações registradas aparecem na lista de ações rápidas do SimpleUI e podem
ser colocadas na home, na barra inferior ou nos atalhos.

O registro fica só na memória do SimpleUI, então é refeito a cada início.
O Repouso carrega antes do SimpleUI (ordem alfabética); por isso o registro
acontece depois que todos os plugins carregaram.
]]

local SimpleUI = {}

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/lib/[^/]*$")) or "."

--- Ações oferecidas. `run(plugin)` recebe a instância viva do Repouso.
--- 6.5: `glyph` é o símbolo da fonte de ícones do KOReader (nerdfonts/symbols.ttf)
--- que o SimpleUI 3.x usa nos próprios atalhos: mesmo traço e tamanho dos ícones
--- dele (tablet, calendário, nuvem, RSS, lista, +, barras, óculos). O SVG fica
--- para as versões do SimpleUI que ainda não aceitam "nerd:XXXX".
SimpleUI.ACTIONS = {
    { id = "repouso_standby", label = "Repouso", icon = "repouso", glyph = "F10A",
      run = function(p) p:showStandby("ação rápida") end },
    { id = "repouso_agenda", label = "Agenda", icon = "qa_agenda", glyph = "E7ED",
      run = function(p) p:showAgendaPopup() end },
    { id = "repouso_weather", label = "Clima", icon = "qa_clima", glyph = "EC94",
      run = function(p) p:showWeatherPopup() end },
    { id = "repouso_news", label = "Notícias", icon = "qa_noticias", glyph = "F428",
      run = function(p) require("repouso_panels").showNews(p) end },
    { id = "repouso_tasks", label = "Tarefas", icon = "qa_tarefas", glyph = "EE54",
      run = function(p) p:openTasks() end },
    -- 6.0.2: um toque e o teclado já abre (vai para a Caixa de entrada)
    { id = "repouso_new_task", label = "Nova tarefa", icon = "qa_nova_tarefa", glyph = "EE02",
      run = function(p) p:newTask() end },
    -- 6.1: a leitura da semana e o livro em leitura (detalhes, personagens, resumo)
    { id = "repouso_reading", label = "Leitura", icon = "qa_leitura", glyph = "F080",
      run = function(p) require("repouso_panels").showReadingWeek(p) end },
    { id = "repouso_book", label = "Livro atual", icon = "qa_livro", glyph = "E9A9",
      run = function(p) p:showCurrentBook() end },
    -- 7.28: as mesmas dos gestos, com o nome no idioma do Repouso
    { id = "repouso_notes", label = "Notas", tr = true, icon = "nav_notas", glyph = "EA9A",
      run = function(p) p:openPage("notes") end },
    { id = "repouso_handnote", label = "Nota à mão", tr = true, icon = "hn_caneta", glyph = "F040",
      run = function(p) p:openHandnote() end },
    { id = "repouso_stand", label = "Relógio de mesa", tr = true, icon = "qa_relogio", glyph = "F017",
      run = function(p) p:openStand() end },
}

--- Módulo de ações rápidas do SimpleUI, se ele estiver carregado.
function SimpleUI.module()
    local QA = package.loaded["features/sui_quickactions"]
    if type(QA) == "table" and type(QA.register) == "function" then return QA end
    return nil
end

--- Ícone de uma ação: o símbolo do SimpleUI quando ele aceita, senão o SVG.
function SimpleUI.iconFor(a)
    local Config = package.loaded["infra/sui_config"]
    if a.glyph and type(Config) == "table" and type(Config.isNerdIcon) == "function" then
        local ref = "nerd:" .. a.glyph
        local ok, yes = pcall(Config.isNerdIcon, ref)
        if ok and yes then return ref end
    end
    return PLUGIN_DIR .. "/icons/" .. a.icon .. ".svg"
end

--- Registra as ações. `getPlugin()` devolve a instância atual do Repouso.
--- Retorna o número de ações registradas (0 se o SimpleUI não está presente).
function SimpleUI.register(getPlugin)
    local QA = SimpleUI.module()
    if not QA then return 0 end
    local n = 0
    for _, a in ipairs(SimpleUI.ACTIONS) do
        local ok = pcall(QA.register, {
            id = a.id,
            label = a.tr and require("repouso_i18n").T(a.label) or a.label,
            icon = SimpleUI.iconFor(a),
            kind = "dialog", -- abre uma tela/janela por cima e deixa aberta
            execute = function()
                -- roda depois que o toque do SimpleUI terminou de ser tratado,
                -- com a memória já recolhida (a tela inicial dele ainda está aberta)
                local UIManager = require("ui/uimanager")
                UIManager:nextTick(function()
                    local plugin = getPlugin()
                    if not plugin then return end
                    collectgarbage("collect")
                    require("repouso_safe").call("ação rápida " .. a.id, a.run, plugin)
                end)
            end,
        })
        if ok then n = n + 1 end
    end
    -- a barra inferior do SimpleUI guarda a lista de abas válidas em cache;
    -- invalida para que uma aba "Repouso" salva não seja descartada
    local Config = package.loaded["infra/sui_config"]
    if n > 0 and type(Config) == "table" and type(Config.invalidateTabsCache) == "function" then
        pcall(Config.invalidateTabsCache)
    end
    SimpleUI.registered = n
    return n
end

return SimpleUI
