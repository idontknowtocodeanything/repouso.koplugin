--[[--
Configuração guiada e a fonte do clima (Pirate Weather / Open-Meteo).
Carregado por main.lua: require("repouso_wizard")(Dashboard, shared).
]]
return function(Dashboard, shared)
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
local T = require("repouso_i18n").T
local UIManager = shared.UIManager
local Weather = shared.Weather

--- Chave do Pirate Weather a usar agora (menu ou arquivo), ou nil (Open-Meteo).
function Dashboard:pirateKey()
    if self:getSetting("weather_provider") == "openmeteo" then return nil end
    local k = Weather.cleanKey(self:getSetting("pirate_key"))
    if k then return k end
    local ok, fk = pcall(Weather.keyFromFile, self:icsDir())
    return ok and fk or nil
end

---------------------------------------------------------------------------
-- Configuração guiada: uma janela com os 3 passos e o estado de cada um.
-- Cada passo abre o diálogo de sempre; ao terminar, a janela volta.
---------------------------------------------------------------------------

--- 7.25: os três passos com o estado ("✓ 1. Cidade do clima: Vila"), escritos
--- nos próprios botões (antes, uma lista em cima repetia os botões de baixo).
function Dashboard:wizardSteps()
    local mark = function(ok) return ok and "✓" or "○" end
    local city = self:getSetting("weather_city")
    local n_cal = #self:calendarUrls()
    local ref = self:mindwtrCloudRef()
    return {
        string.format("%s %s: %s", mark(city), T("1. Cidade do clima"), city or T("não definida")),
        string.format("%s %s: %s", mark(n_cal > 0), T("2. Calendário do Google"), n_cal > 0 and n_cal or T("nenhum")),
        string.format(
            "%s %s: %s",
            mark(self:mindwtrConfigured()),
            T("3. Tarefas do Mindwtr"),
            ref and tostring(ref.name or ref.address)
                or T(self:mindwtrConfigured() and "configuração manual" or "não configuradas")
        ),
    }
end

-- A janela só volta depois de um passo começado nela (e por até 10 min):
-- fechada por fora, ela não reaparece quando você mexe no menu.
local WIZARD_RETURN_SECS = 600

function Dashboard:startWizard()
    local ButtonDialog = require("ui/widget/buttondialog")
    self._wizard_active = true
    self._wizard_step_at = nil
    local dialog
    local function step(fn)
        return function()
            UIManager:close(dialog)
            self._wizard_step_at = os.time()
            Safe.call("configuração guiada", fn)
        end
    end
    local steps = self:wizardSteps()
    dialog = ButtonDialog:new{
        title = T("Configuração guiada") .. "\n\n" .. T("Toque num passo para configurar. Dá para pular qualquer um."),
        title_align = "left",
        info_face = require("ui/font"):getFace((require("repouso_view").resolveFonts()), require("repouso_style").fsize(0.030)),
        -- tocar fora ou voltar: encerra
        tap_close_callback = function() self._wizard_active = false; self._wizard_step_at = nil end,
        buttons = require("repouso_popup").tall(Safe.buttons({
            { { text = steps[1], align = "left", callback = step(function() self:cityDialog() end) } },
            { { text = steps[2], align = "left", callback = step(function() self:addUrlDialog() end) } },
            { { text = steps[3], align = "left", callback = step(function() self:chooseMindwtrServer() end) } },
            -- 7.31: fora do painel, o último botão leva a ele
            { { text = self.standby_screen and T("Pronto") or T("Abrir o painel"), callback = function()
                self._wizard_active, self._wizard_step_at = false, nil
                UIManager:close(dialog)
                if not self.standby_screen then self:showStandby() end
            end } },
        }, "Configuração guiada")),
    }
    UIManager:show(dialog)
end

--- Volta para a configuração guiada depois de um passo (se ela estava aberta).
function Dashboard:wizardNext()
    local at = self._wizard_step_at
    if not (self._wizard_active and at and os.time() - at <= WIZARD_RETURN_SECS) then
        self._wizard_active, self._wizard_step_at = false, nil
        return
    end
    self._wizard_step_at = nil
    UIManager:scheduleIn(0.6, function()
        if self._wizard_active and not self._closed then
            Safe.call("configuração guiada", function() self:startWizard() end)
        end
    end)
end

--- Diálogo da chave do Pirate Weather (nunca mostra a chave salva).
function Dashboard:pirateKeyDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = T("Chave do Pirate Weather"),
        input = "",
        input_hint = self:getSetting("pirate_key") and T("chave salva (digite para trocar)")
            or T("chave gratuita de pirateweather.net"),
        text_type = "password",
        buttons = require("repouso_popup").tall(Safe.buttons({{
            { text = T("Cancelar"), id = "close", callback = function() UIManager:close(dialog); self:wizardNext() end },
            { text = T("Apagar"), callback = function()
                UIManager:close(dialog)
                self:setSetting("pirate_key", nil)
                if touchmenu then touchmenu:updateItems() end
            end },
            { text = T("Salvar"), is_enter_default = true, callback = function()
                local k = Weather.cleanKey(dialog:getInputText())
                if not k then -- 7.28: a janela fica, com o que foi digitado
                    UIManager:show(InfoMessage:new{ text = T("Chave inválida: use só letras, números, - e _.") })
                    return
                end
                UIManager:close(dialog)
                self:setSetting("pirate_key", k)
                Log.info("clima: chave do Pirate Weather salva")
                if touchmenu then touchmenu:updateItems() end
                self:wizardNext()
            end },
        }}, "Janela chave do Pirate Weather")),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Dashboard:weatherSourceText()
    local p = self:getSetting("weather_provider")
    if p == "openmeteo" then return "Open-Meteo" end
    if self:pirateKey() then return "Pirate Weather" end
    return p == "pirate" and T("Pirate Weather (sem chave: Open-Meteo)") or "Open-Meteo"
end

function Dashboard:weatherConfigured()
    return self:getSetting("show_weather") and self:getSetting("weather_lat") ~= nil
end

end
