--[[--
Configuração guiada e a fonte do clima (Pirate Weather / Open-Meteo).
Carregado por main.lua: require("repouso_wizard")(Dashboard, shared).
]]
return function(Dashboard, shared)
local InfoMessage = shared.InfoMessage
local Log = shared.Log
local Safe = shared.Safe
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
-- Configuração guiada: uma janela com os 4 passos e o estado de cada um.
-- Cada passo abre o diálogo de sempre; ao terminar, a janela volta.
---------------------------------------------------------------------------

function Dashboard:wizardText()
    local mark = function(ok) return ok and "✓" or "○" end
    local city = self:getSetting("weather_city")
    local n_cal = #self:calendarUrls()
    local ref = self:mindwtrCloudRef()
    local lines = {
        "Toque num passo para configurar. Dá para pular qualquer um.",
        "",
        string.format("%s 1. Cidade do clima: %s", mark(city), city or "não definida"),
        string.format(
            "%s 2. Calendários: %s",
            mark(n_cal > 0),
            n_cal > 0 and (n_cal == 1 and "1 calendário" or (n_cal .. " calendários")) or "nenhum"
        ),
        string.format(
            "%s 3. Tarefas do Mindwtr: %s",
            mark(self:mindwtrConfigured()),
            ref and tostring(ref.name or ref.address)
                or (self:mindwtrConfigured() and "configuração manual" or "não configuradas")
        ),
        string.format("%s 4. Fonte do clima: %s", mark(true), self:weatherSourceText()),
    }
    return table.concat(lines, "\n")
end

-- A janela só volta depois de um passo começado nela (e por até 10 min):
-- fechada sem "Pronto", ela não reaparece quando você mexe no menu.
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
    dialog = ButtonDialog:new{
        title = "Configuração guiada\n\n" .. self:wizardText(),
        title_align = "left",
        -- tocar fora ou voltar: encerra
        tap_close_callback = function() self._wizard_active = false; self._wizard_step_at = nil end,
        buttons = require("repouso_popup").tall(Safe.buttons({
            { { text = "1. Cidade do clima", callback = step(function() self:cityDialog() end) } },
            { { text = "2. Calendário do Google (URL)", callback = step(function() self:addUrlDialog() end) } },
            { { text = "3. Tarefas do Mindwtr", callback = step(function() self:chooseMindwtrServer() end) } },
            { { text = "4. Fonte do clima", callback = step(function() self:wizardWeatherSource() end) } },
            { { text = "Pronto", callback = function()
                self._wizard_active, self._wizard_step_at = false, nil
                self:setSetting("wizard_done", true)
                UIManager:close(dialog)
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

function Dashboard:wizardWeatherSource()
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    local function pick(value)
        return function()
            UIManager:close(dialog)
            self:setSetting("weather_provider", value)
            self:wizardNext()
        end
    end
    dialog = ButtonDialog:new{
        title = "Fonte do clima\n\nOpen-Meteo funciona sem chave. Pirate Weather precisa de uma chave gratuita "
            .. "(pirateweather.net); se ele falhar, o clima vem do Open-Meteo.",
        title_align = "left",
        tap_close_callback = function() self._wizard_active = false; self._wizard_step_at = nil end,
        buttons = require("repouso_popup").tall(Safe.buttons({
            { { text = "Automática (Pirate Weather se houver chave)", callback = pick("auto") } },
            { { text = "Open-Meteo", callback = pick("openmeteo") } },
            { { text = "Pirate Weather", callback = pick("pirate") } },
            { { text = "Digitar chave do Pirate Weather…", callback = function()
                UIManager:close(dialog)
                self:pirateKeyDialog()
            end } },
            { { text = "‹ Voltar", callback = function()
                UIManager:close(dialog)
                self:wizardNext()
            end } },
        }, "Fonte do clima")),
    }
    UIManager:show(dialog)
end

--- Diálogo da chave do Pirate Weather (nunca mostra a chave salva).
function Dashboard:pirateKeyDialog(touchmenu)
    local InputDialog = require("ui/widget/inputdialog")
    local dialog
    dialog = InputDialog:new{
        title = "Chave do Pirate Weather",
        input = "",
        input_hint = self:getSetting("pirate_key") and "chave salva (digite para trocar)"
            or "chave gratuita de pirateweather.net",
        text_type = "password",
        buttons = Safe.buttons({{
            { text = "Cancelar", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Apagar", callback = function()
                UIManager:close(dialog)
                self:setSetting("pirate_key", nil)
                if touchmenu then touchmenu:updateItems() end
            end },
            { text = "Salvar", is_enter_default = true, callback = function()
                local k = Weather.cleanKey(dialog:getInputText())
                UIManager:close(dialog)
                if not k then
                    UIManager:show(InfoMessage:new{ text = "Chave inválida: use só letras, números, - e _." })
                    return
                end
                self:setSetting("pirate_key", k)
                Log.info("clima: chave do Pirate Weather salva")
                if touchmenu then touchmenu:updateItems() end
                self:wizardNext()
            end },
        }}, "Janela chave do Pirate Weather"),
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Dashboard:weatherSourceText()
    local p = self:getSetting("weather_provider")
    if p == "openmeteo" then return "Open-Meteo" end
    if self:pirateKey() then return "Pirate Weather" end
    return p == "pirate" and "Pirate Weather (sem chave: Open-Meteo)" or "Open-Meteo"
end

function Dashboard:weatherConfigured()
    return self:getSetting("show_weather") and self:getSetting("weather_lat") ~= nil
end

end
