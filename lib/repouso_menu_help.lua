--[[--
Menu: Update and help.
Loaded by repouso_menu.lua: require("repouso_menu_help")(Dashboard, P).
]]
return function(Dashboard, P)
local T = require("repouso_i18n").T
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
            self:hasSources() and { -- (with nothing configured, it is in the main menu)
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
                help_text = "Para quando a tela de descanso demora ou não aparece: diagnóstico e relatório.",
                sub_item_table = Dashboard.rows(
                -- 7.31: there were four lines; log and measurement are diagnostics buttons
                {
                    text = "Ver diagnóstico",
                    keep_menu_open = true,
                    help_text = "O estado da tela de descanso e do plugin. Embaixo, o registro do que aconteceu e a "
                        .. "medida da velocidade do bloqueio.",
                    callback = function() self:showDiagnostic() end,
                },
                {
                    text = "Salvar relatório",
                    keep_menu_open = true,
                    help_text = "Grava versão, aparelho, configurações e registro em "
                        .. "koreader/repouso/repouso-relatorio.txt, sem senhas, endereços secretos nem a cidade.",
                    callback = function() self:saveReport() end,
                },
                -- 7.26: "Pause the screen until restart" was removed: turning off "Use as sleep
                -- screen" does the same. Safe mode only shows when on, to turn it off
                -- 6.6: removed from the menu "Pause preparations" (turns on by itself after
                -- a crash), "Pause automatically" and "Download in a separate process"
                -- (the defaults still apply; Diagnostics shows the state)
                self:getSetting("safe_screensaver") and {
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
                    -- 7.25: only for those who had it on (above 2 seconds, shows by itself)
                    self:getSetting("show_lock_time") and withText(self:toggle("show_lock_time"),
                        "Tempo do bloqueio no canto", {
                        help_text = "Mostra no canto de cima quanto o último bloqueio levou. Acima de 2 segundos, "
                            .. "aparece mesmo desligado.",
                    })
                ),
            },
            -- 7.24: last, and only with a saved version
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
