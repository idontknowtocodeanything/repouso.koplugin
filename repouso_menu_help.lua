--[[--
Menu: Atualização e ajuda.
Carregado por repouso_menu.lua: require("repouso_menu_help")(Dashboard, P).
]]
return function(Dashboard, P)
local InfoMessage = P.InfoMessage
local T = require("repouso_i18n").T
local Log = P.Log
local UIManager = P.UIManager
local withText = P.withText

function Dashboard:_menuHelp()
    return {
        text = "Atualização e ajuda",
        sub_item_table = {
            {
                text_func = function()
                    local v = self:pendingUpdate()
                    return v and string.format("Atualizar plugin (%s disponível)", v) or "Atualizar plugin"
                end,
                sub_item_table = {
                    {
                        text_func = function()
                            local v = self:pendingUpdate()
                            return v and string.format("Instalar versão %s agora", v) or "Procurar atualização agora"
                        end,
                        callback = function(tm)
                            if tm then tm:closeMenu() end
                            if self:pendingUpdate() then self:installUpdate() else self:checkUpdate(true) end
                        end,
                    },
                    {
                        text_func = function()
                            local ok, v = pcall(require("repouso_updater").backupVersion)
                            return (ok and v) and string.format("Voltar à versão anterior (%s)", v) or "Voltar à versão anterior"
                        end,
                        help_text = "A cada atualização, o Repouso guarda a versão que estava instalada. Se a nova der problema, volte a ela aqui, sem internet. Configurações, calendários e notícias salvas não mudam.",
                        enabled_func = function()
                            local ok, v = pcall(require("repouso_updater").backupVersion)
                            return ok and v ~= nil
                        end,
                        callback = function(tm)
                            if tm then tm:closeMenu() end
                            self:restorePrevious()
                        end,
                    },
                    withText(self:toggle("auto_restart"), "Reiniciar sozinho depois de atualizar", {
                        help_text = "Se a atualização terminar com o painel aberto, o KOReader reinicia sozinho em 60 segundos (toque em Depois para cancelar). Com um livro aberto, só pergunta.",
                    }),
                    withText(self:toggle("update_check"), "Avisar quando houver nova versão", {
                        help_text = "Uma vez por dia, com o Wi-Fi já conectado, o plugin verifica se há versão nova no GitHub e mostra um aviso com o botão Atualizar.",
                    }),
                    {
                        text_func = function()
                            local last = self:getSetting("last_update_check")
                            return string.format(T("Instalada: %s"), self:installedVersion())
                                .. (last and (T(" · verificado ") .. os.date("%d-%m-%Y %H:%M", last)) or "")
                        end,
                        enabled_func = function() return false end,
                        callback = function() end,
                    },
                },
            },
            {
                text = "Novidades desta versão",
                keep_menu_open = true,
                callback = function() self:showNews() end,
                separator = true,
            },
            {
                text = "Pré-visualizar tela de descanso",
                callback = function(touchmenu)
                    if touchmenu then touchmenu:closeMenu() end
                    local ok, err = pcall(function()
                        local DashboardScreen = require("repouso_screen")
                        self.standby_screen = DashboardScreen:new{ plugin = self, mode = "screensaver", static = true }
                        UIManager:show(self.standby_screen, "full")
                    end)
                    if not ok then
                        UIManager:show(InfoMessage:new{ text = "Erro ao montar a tela:\n\n" .. tostring(err) })
                    end
                end,
            },
            {
                text = "Testar configuração",
                keep_menu_open = true,
                help_text = "Liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima, dizendo o que funciona (✓) e o que precisa de ajuste (✗). Não muda os dados da tela.",
                callback = function() self:testSetupInteractive() end,
            },
            {
                text = "Registro do Repouso",
                keep_menu_open = true,
                help_text = "Últimos eventos do plugin (início, bloqueios, atualizações e erros). Fica em koreader/repouso/.cache/repouso.log: mande esse arquivo junto com o crash.log se algo der errado.",
                callback = function() self:showLog() end,
            },
            {
                text = "Salvar relatório para enviar",
                keep_menu_open = true,
                help_text = "Grava versão, aparelho, memória, configurações, diagnóstico e registro em koreader/repouso/repouso-relatorio.txt. Endereços de calendário e do WebDAV aparecem só com o nome do servidor; senhas e a cidade não entram.",
                callback = function() self:saveReport() end,
            },
            {
                text = "Testes e diagnóstico",
                help_text = "Para quando a tela de descanso demora ou não aparece: diagnóstico, medições e modo seguro.",
                sub_item_table = {
                {
                    text = "Diagnóstico da tela de descanso",
                    keep_menu_open = true,
                    callback = function()
                        Dashboard.patchScreensaver()
                        UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
                    end,
                },
                {
                    text = "Ver a tela de descanso agora",
                    keep_menu_open = true,
                    help_text = "Mostra a tela de descanso como ela sairia ao bloquear agora (com um livro aberto, do jeito leve do bloqueio), sem bloquear o aparelho. Toque para fechar.",
                    callback = function() self:previewLock() end,
                },
                {
                    text = "Testar a velocidade do bloqueio",
                    keep_menu_open = true,
                    help_text = "Monta a tela de descanso fora da tela e mostra quanto tempo cada etapa levou, sem bloquear o aparelho.",
                    callback = function() self:lockTestInteractive() end,
                },
                {
                    text = "Medir o desempenho (10 vezes)",
                    keep_menu_open = true,
                    help_text = "Monta a tela de descanso 10 vezes com os seus dados reais e mostra a média, o melhor e o pior caso e a memória livre. Leva alguns segundos; nada muda na tela.",
                    callback = function() self:lockBenchmarkInteractive() end,
                },
                {
                    text = "Pausar a tela do Repouso até reiniciar o KOReader",
                    checked_func = function() return Dashboard.paused_session and true or false end,
                    help_text = "Para descobrir se um fechamento do KOReader vem do Repouso: enquanto pausada, o Kindle bloqueia com a tela de descanso do próprio KOReader (ou de outro plugin). Volta sozinha ao reiniciar o KOReader. Se o KOReader continuar fechando com ela pausada, a causa está em outro lugar (outro plugin ou o livro aberto).",
                    callback = function()
                        Dashboard.paused_session = not Dashboard.paused_session or nil
                        Log.add("info", Dashboard.paused_session and "tela do Repouso pausada até reiniciar o KOReader"
                            or "tela do Repouso de volta")
                    end,
                },
                {
                    -- 5.6: preparos em segundo plano (estatísticas, capas, agenda)
                    text = "Pausar os preparos em segundo plano até reiniciar o KOReader",
                    checked_func = function() return Dashboard.quiet_session and true or false end,
                    help_text = "O Repouso deixa a tela de descanso pronta enquanto você lê ou mexe no Kindle. Pausado, ele monta tudo na hora de bloquear (um pouco mais lento). Liga sozinho se o KOReader fechar no meio de um preparo; volta ao reiniciar o KOReader.",
                    callback = function()
                        Dashboard.quiet_session = (not Dashboard.quiet_session) and "manual" or nil
                        Log.add("info", Dashboard.quiet_session and "preparos pausados até reiniciar o KOReader"
                            or "preparos de volta")
                    end,
                },
                {
                    text = "Pausar os preparos sozinho depois de uma queda",
                    checked_func = function() return self:getSetting("auto_quiet") ~= false end,
                    help_text = "Se o KOReader fechar enquanto o Repouso prepara a tela de descanso, a próxima abertura fica sem preparos em segundo plano, para não repetir a queda.",
                    callback = function() self:setSetting("auto_quiet", self:getSetting("auto_quiet") == false) end,
                },
                {
                    text = "Baixar em um processo separado",
                    checked_func = function() return self:getSetting("bg_downloads") ~= false end,
                    help_text = "Calendários, clima e tarefas são baixados num processo à parte, como o KOReader faz em outras buscas: a tela continua respondendo enquanto a rede demora, e um bloqueio no meio não espera o download. Desligue só se as atualizações pararem de funcionar.",
                    callback = function() self:setSetting("bg_downloads", self:getSetting("bg_downloads") == false) end,
                },
                {
                    text_func = function()
                        local s = self:getSetting("safe_screensaver")
                        return s and (T("Modo seguro da tela de descanso (parou em: ") .. tostring(s) .. ")")
                            or "Modo seguro da tela de descanso"
                    end,
                    checked_func = function() return self:getSetting("safe_screensaver") and true or false end,
                    help_text = "Mostra a tela de descanso sem ícones e sem capas. Liga sozinho se o aparelho reiniciar durante o bloqueio.",
                    callback = function()
                        self:setSetting("safe_screensaver", (not self:getSetting("safe_screensaver")) and "manual" or nil)
                    end,
                },
                },
            },
            {
                text = "Cópia das configurações",
                help_text = "Exportar e importar as configurações (repouso/repouso-config.lua), para reinstalar ou trocar de Kindle.",
                sub_item_table = {
                {
                    text = "Exportar configurações",
                    keep_menu_open = true,
                    help_text = "Salva as configurações em repouso/repouso-config.lua, para reinstalar ou trocar de Kindle. Senhas não vão para o arquivo.",
                    callback = function() self:exportInteractive() end,
                },
                {
                    text = "Importar configurações",
                    keep_menu_open = true,
                    help_text = "Lê repouso/repouso-config.lua (gerado por Exportar) e troca as configurações atuais pelas do arquivo.",
                    callback = function() self:importInteractive() end,
                },
                },
            },
        },
    }
end

end
