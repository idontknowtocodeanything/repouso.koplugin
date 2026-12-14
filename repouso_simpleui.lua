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

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")) or "."

--- Ações oferecidas. `run(plugin)` recebe a instância viva do Repouso.
SimpleUI.ACTIONS = {
    { id = "repouso_standby", label = "Repouso", icon = "repouso",
      run = function(p) p:showStandby("ação rápida") end },
    { id = "repouso_agenda", label = "Agenda", icon = "qa_agenda",
      run = function(p) p:showAgendaPopup() end },
    { id = "repouso_weather", label = "Clima", icon = "qa_clima",
      run = function(p) p:showWeatherPopup() end },
    { id = "repouso_news", label = "Notícias", icon = "qa_noticias",
      run = function(p) require("repouso_panels").showNews(p) end },
    { id = "repouso_tasks", label = "Tarefas", icon = "qa_tarefas",
      run = function(p) require("repouso_panels").showTasks(p) end },
    -- 6.0.2: um toque e o teclado já abre (vai para a Caixa de entrada)
    { id = "repouso_new_task", label = "Nova tarefa", icon = "qa_nova_tarefa",
      run = function(p) require("repouso_panels").newTask(p) end },
    -- 6.1: a leitura da semana e o livro em leitura (detalhes, personagens, resumo)
    { id = "repouso_reading", label = "Leitura", icon = "qa_leitura",
      run = function(p) require("repouso_panels").showReadingWeek(p) end },
    { id = "repouso_book", label = "Livro atual", icon = "qa_livro",
      run = function(p) p:showCurrentBook() end },
}

--- Módulo de ações rápidas do SimpleUI, se ele estiver carregado.
function SimpleUI.module()
    local QA = package.loaded["features/sui_quickactions"]
    if type(QA) == "table" and type(QA.register) == "function" then return QA end
    return nil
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
            label = a.label,
            icon = PLUGIN_DIR .. "/icons/" .. a.icon .. ".svg",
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
