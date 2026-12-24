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
    return self:liveMenu({ text = "Atualização e ajuda" }, function()
        local okb, before = pcall(require("repouso_updater").backupVersion)
        return Dashboard.rows(
            {
                text_func = function()
                    local v = self:pendingUpdate()
                    return v and string.format("Instalar versão %s agora", v)
                        or string.format("Procurar atualização (instalada: %s)", self:installedVersion())
                end,
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    if self:pendingUpdate() then self:installUpdate() else self:checkUpdate(true) end
                end,
            },
            withText(self:toggle("update_check"), "Avisar quando houver nova versão", {
                help_text = "Uma vez por dia, com o Wi-Fi já ligado, verifica se há versão nova e mostra um aviso "
                    .. "com o botão Atualizar.",
            }),
            {
                text = "Novidades desta versão",
                keep_menu_open = true,
                callback = function() self:showNews() end,
                separator = true,
            },
            self:hasSources() and { -- (sem nada configurado, ela está no menu principal)
                text = "Configuração guiada…",
                help_text = "Cidade, calendários e tarefas do Mindwtr, um passo de cada vez.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:startWizard()
                end,
            },
            {
                text = "Testar configuração",
                keep_menu_open = true,
                help_text = "Liga o Wi-Fi e consulta cada calendário, o Mindwtr e o clima: ✓ funciona, ✗ precisa de "
                    .. "ajuste. Não muda os dados da tela.",
                callback = function() self:testSetupInteractive() end,
            },
            {
                text = "Exportar configurações e notas",
                keep_menu_open = true,
                help_text = "Salva as configurações em repouso/repouso-config.lua, para reinstalar ou trocar de "
                    .. "Kindle, e as notas locais e as páginas à mão num zip ao lado. Senhas não vão.",
                callback = function() self:exportInteractive() end,
            },
            {
                text = "Importar configurações",
                keep_menu_open = true,
                help_text = "Lê repouso/repouso-config.lua (gerado por Exportar) e troca as configurações atuais "
                    .. "pelas do arquivo.",
                callback = function() self:importInteractive() end,
            },
            {
                text = "Testes e diagnóstico",
                help_text = "Para quando a tela de descanso demora ou não aparece: diagnóstico, medições, registro e "
                    .. "modo seguro.",
                sub_item_table = Dashboard.rows(
                {
                    text = "Registro do Repouso",
                    keep_menu_open = true,
                    help_text = "Os últimos eventos do plugin: início, bloqueios, atualizações e erros. Se algo der "
                        .. "errado, mande o arquivo koreader/repouso/.cache/repouso.log junto com o crash.log.",
                    callback = function() self:showLog() end,
                },
                {
                    text = "Salvar relatório para enviar",
                    keep_menu_open = true,
                    help_text = "Grava versão, aparelho, memória, configurações, diagnóstico e registro em "
                        .. "koreader/repouso/repouso-relatorio.txt. Dos endereços de calendário e do WebDAV, só o "
                        .. "nome do servidor; senhas e a cidade não entram.",
                    callback = function() self:saveReport() end,
                },
                {
                    text = "Diagnóstico da tela de descanso",
                    keep_menu_open = true,
                    callback = function()
                        Dashboard.patchScreensaver()
                        UIManager:show(InfoMessage:new{ text = self:diagnosticText() })
                    end,
                },
                {
                    -- 6.0: o teste de uma vez e a medição de 10 vezes juntos
                    text = "Medir a velocidade do bloqueio",
                    keep_menu_open = true,
                    help_text = "Monta a tela de descanso fora da tela, como no bloqueio, e mede cada etapa. Depois "
                        .. "repete 10 vezes: a média, o melhor e o pior caso e a memória livre. Leva alguns segundos.",
                    callback = function() self:lockBenchmarkInteractive() end,
                },
                {
                    text = "Pausar a tela do Repouso até reiniciar o KOReader",
                    checked_func = function() return Dashboard.paused_session and true or false end,
                    help_text = "Para saber se um fechamento do KOReader vem do Repouso: enquanto pausada, o Kindle "
                        .. "bloqueia com a tela do próprio KOReader (ou de outro plugin). Volta sozinha ao reiniciar "
                        .. "o KOReader. Se ele continuar fechando, a causa é outra (outro plugin ou o livro aberto).",
                    callback = function()
                        Dashboard.paused_session = not Dashboard.paused_session or nil
                        Log.add("info", Dashboard.paused_session and "tela do Repouso pausada até reiniciar o KOReader"
                            or "tela do Repouso de volta")
                    end,
                },
                -- 6.6: saíram do menu "Pausar os preparos" (liga sozinho depois de
                -- uma queda), "Pausar sozinho" e "Baixar em um processo separado"
                -- (os padrões continuam valendo; o Diagnóstico mostra o estado)
                {
                    text_func = function()
                        local s = self:getSetting("safe_screensaver")
                        return s and (T("Modo seguro da tela de descanso (parou em: ") .. tostring(s) .. ")")
                            or "Modo seguro da tela de descanso"
                    end,
                    checked_func = function() return self:getSetting("safe_screensaver") and true or false end,
                    help_text = "Mostra a tela de descanso sem ícones e sem capas. Liga sozinho se o aparelho "
                        .. "reiniciar durante o bloqueio.",
                    callback = function()
                        self:setSetting(
                            "safe_screensaver",
                            (not self:getSetting("safe_screensaver")) and "manual" or nil
                        )
                    end,
                },
                    -- 7.25: só para quem o tinha ligado (acima de 2 segundos, aparece sozinho)
                    self:getSetting("show_lock_time") and withText(self:toggle("show_lock_time"),
                        "Tempo do bloqueio no canto", {
                        help_text = "Mostra no canto de cima quanto o último bloqueio levou. Acima de 2 segundos, "
                            .. "aparece mesmo desligado.",
                    })
                ),
            },
            -- 7.24: por último, e só com uma versão guardada
            okb and before and {
                text_func = function() return string.format("Voltar à versão anterior (%s)", before) end,
                help_text = "A cada atualização, o Repouso guarda a versão anterior. Se a nova der problema, volte a "
                    .. "ela aqui, sem internet. Configurações, calendários e notícias salvas não mudam.",
                callback = function(tm)
                    if tm then tm:closeMenu() end
                    self:restorePrevious()
                end,
            }
        )
    end)
end

end
